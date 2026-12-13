-- Dungeon Maps · aliados dentro de la instancia
-- Dentro de las instancias el juego no da la posición de nadie, tampoco la del grupo. Cada
-- Dungeon Maps calcula la suya (Locator.lua) y la comparte con el grupo por mensajes de addon;
-- así cada miembro que lo use aparece, con el color de su clase, en el minimapa, el mapa del
-- mundo y el atlas de los demás. Si el juego sí diera UnitPosition de un miembro (fuera de
-- las restricciones), se usa directamente.
--
-- Mensaje: "2:<firma>:<mapa>:<x*10>:<y*10>:<z>:<rumbo*100>" en yardas de pantalla (x este, y sur).
-- La firma es un código al azar de esta sesión: así nunca te dibujas a ti mismo aunque el juego
-- esconda tu nombre (en combate dentro de una instancia UnitName puede llegar como valor secreto).
-- Se envía como mucho una vez por segundo si te mueves o giras, y cada 4 s si estás quieto.

local _, ns = ...
local Call = ns.Call

local A = {}
ns.Allies = A

local PREFIX = "DungeonMaps"
local SEND_MIN, SEND_IDLE, EXPIRE, STALE = 1.0, 4.0, 12, 6
local DOT = { mini = 9, world = 13, paper = 13 }

-- firma de sesión -> { x, y, z, h, t, class, name }. Por la firma y no por el nombre: en combate
-- dentro de una instancia el juego puede esconder el nombre de quien envía (valor secreto), y
-- entonces se sigue con el último nombre conocido en vez de perder al aliado en plena pelea.
local allies = {}
local registered = false
local lastSend, lastX, lastY, lastH = -100, nil, nil, nil
local SELF = ("%06x"):format(math.random(0, 0xffffff))
local pools = {}            -- estilo -> marcas creadas

local function now() return GetTime and GetTime() or 0 end

local function channel()
  if IsInGroup and LE_PARTY_CATEGORY_INSTANCE and Call(IsInGroup, LE_PARTY_CATEGORY_INSTANCE) then return "INSTANCE_CHAT" end
  if IsInRaid and Call(IsInRaid) then return "RAID" end
  if IsInGroup and Call(IsInGroup) then return "PARTY" end
end

-- el juego corta los mensajes de addon en algunos momentos (C_ChatInfo.InChatMessagingLockdown):
-- entonces no se envía y no se borra a nadie, se le deja atenuado donde se le vio por última vez
local function lockedDown()
  local fn = C_ChatInfo and C_ChatInfo.InChatMessagingLockdown
  return fn and Call(fn) == true or false
end

local function groupUnits()
  local units = {}
  if IsInRaid and Call(IsInRaid) then
    for i = 1, 40 do units[#units + 1] = "raid" .. i end
  else
    for i = 1, 4 do units[#units + 1] = "party" .. i end
  end
  return units
end

local function shortName(full)
  full = ns.Plain(full)
  if type(full) ~= "string" then return nil end
  if Ambiguate then
    local ok, n = pcall(Ambiguate, full, "none")
    if ok and type(n) == "string" then return n end
  end
  return full
end

local function classOf(name)
  for _, unit in ipairs(groupUnits()) do
    local n = Call(GetUnitName, unit, true)
    if n and (n == name or shortName(n) == name) then
      local _, class = Call(UnitClass, unit)
      return class
    end
  end
end

local function classColor(class)
  local c = class and RAID_CLASS_COLORS and RAID_CLASS_COLORS[class]
  if c then return c.r, c.g, c.b end
  return 0.35, 0.85, 1
end

---------------------------------------------------------------------------
-- Envío y recepción
---------------------------------------------------------------------------
local function send(id, x, y, z, h)
  local ch = channel()
  if not ch or not (C_ChatInfo and C_ChatInfo.SendAddonMessage) then return end
  local msg = ("2:%s:%d:%d:%d:%d:%d"):format(SELF, id, math.floor(x * 10 + 0.5), math.floor(y * 10 + 0.5),
    math.floor((z or 0) + 0.5), math.floor((h or 0) * 100 + 0.5))
  pcall(C_ChatInfo.SendAddonMessage, PREFIX, msg, ch)
end

local function onMessage(prefix, text, _, sender)
  if ns.Plain(prefix) ~= PREFIX or not ns.db or ns.db.allies == false then return end
  text = ns.Plain(text)
  if type(text) ~= "string" then return end
  local v, sig, id, x, y, z, h = text:match("^(%d+):(%x+):(%d+):(%-?%d+):(%-?%d+):(%-?%d+):(%-?%d+)$")
  if v ~= "2" or sig == SELF then return end
  local name = shortName(sender)          -- nil si el juego lo esconde
  local me = Call(UnitName, "player")
  if name and me and name == me then return end
  -- si el juego ya da su posición, esa manda
  if name and allies["unit:" .. name] then return end
  local here = ns.CurrentInstance()
  if tonumber(id) ~= here then allies[sig] = nil return end
  local a = allies[sig]
  if not a then
    a = {}
    allies[sig] = a
    -- el mismo jugador con otra firma (hizo /reload): fuera su marca vieja
    if name then
      for s, o in pairs(allies) do if s ~= sig and o.name == name then allies[s] = nil end end
    end
  end
  if name then
    if a.name ~= name then a.class = nil end
    a.name = name
  end
  a.x, a.y, a.z, a.h = tonumber(x) / 10, tonumber(y) / 10, tonumber(z), tonumber(h) / 100
  a.t = now()
  a.class = a.class or (a.name and classOf(a.name))
end

-- posiciones que el juego sí dé (fuera de las restricciones de las instancias)
local function readUnitPositions(id)
  for _, unit in ipairs(groupUnits()) do
    local X, Y, Z, inst = Call(UnitPosition, unit)
    if X and Y and inst == id then
      local name = shortName(Call(GetUnitName, unit, true))
      if name then
        local key = "unit:" .. name
        local a = allies[key] or { name = name }
        a.x, a.y = ns.WorldToScreen(X, Y)
        a.z, a.t = Z or a.z or 0, now()
        local _, class = Call(UnitClass, unit)
        a.class = class or a.class
        allies[key] = a
        -- si también llegan sus mensajes, la posición del juego manda
        for s, o in pairs(allies) do if s ~= key and o.name == name then allies[s] = nil end end
      end
    end
  end
end

local ticker
local waitLeft = 0
local function tick(_, elapsed)
  waitLeft = waitLeft - elapsed
  if waitLeft > 0 then return end
  waitLeft = 0.25
  local id = ns.CurrentInstance()
  if not id or not channel() then
    if next(allies) then wipe(allies) end
    return
  end
  local t = now()
  local locked = lockedDown()
  if not locked then
    for key, a in pairs(allies) do if t - a.t > EXPIRE then allies[key] = nil end end
  end
  if ns.db.allies ~= false then readUnitPositions(id) end
  -- compartir la mía
  if locked or ns.db.shareMe == false or not ns.Locator.IsRunning() then return end
  local x, y, z, h, _, fixed = ns.Locator.Get()
  if not fixed then return end
  local moved = not lastX or (x - lastX) ^ 2 + (y - lastY) ^ 2 > 2.25 or math.abs((h or 0) - (lastH or 0)) > 0.35
  if (moved and t - lastSend >= SEND_MIN) or t - lastSend >= SEND_IDLE then
    send(id, x, y, z, h)
    lastSend, lastX, lastY, lastH = t, x, y, h
  end
end

function A.Init()
  if not registered and C_ChatInfo and C_ChatInfo.RegisterAddonMessagePrefix then
    pcall(C_ChatInfo.RegisterAddonMessagePrefix, PREFIX)
    registered = true
  end
  if not ticker then
    ticker = CreateFrame("Frame")
    ticker:RegisterEvent("CHAT_MSG_ADDON")
    ticker:RegisterEvent("GROUP_ROSTER_UPDATE")
    ticker:RegisterEvent("PLAYER_ENTERING_WORLD")
    ticker:RegisterEvent("ZONE_CHANGED_NEW_AREA")
    -- fuera de las instancias no hay nada que hacer en cada fotograma: el frame se esconde (los
    -- eventos le siguen llegando) y se vuelve a mirar al cambiar de zona
    local function placeTicker()
      local inside = ns.CurrentInstance() ~= nil
      if not inside and next(allies) then wipe(allies) end
      ticker:SetShown(inside)
    end
    ticker:SetScript("OnEvent", function(_, event, ...)
      if event == "PLAYER_ENTERING_WORLD" or event == "ZONE_CHANGED_NEW_AREA" then
        placeTicker()
        -- (al entrar, la instancia a veces se sabe un momento después)
        if C_Timer and C_Timer.After then C_Timer.After(1, placeTicker) end
        return
      end
      if ns.Asleep() then return end   -- campo de batalla o arena
      if event == "CHAT_MSG_ADDON" then
        onMessage(...)
      elseif event == "GROUP_ROSTER_UPDATE" then
        for _, a in pairs(allies) do a.class = (a.name and classOf(a.name)) or a.class end
      end
    end)
    ticker:SetScript("OnUpdate", tick)
    placeTicker()
  end
end

-- aliados por nombre (los que aún no tienen nombre conocido, por su firma)
function A.List()
  local out = {}
  for key, a in pairs(allies) do out[a.name or key] = a end
  return out
end

---------------------------------------------------------------------------
-- Dibujo: un punto del color de la clase con borde oscuro; en el mapa del mundo y el atlas,
-- además el nombre y un tooltip
---------------------------------------------------------------------------
local function circle(parent, layer, sub, size)
  local t = parent:CreateTexture(nil, layer, nil, sub)
  t:SetTexture("Interface\\Buttons\\WHITE8X8")
  t:SetSize(size, size)
  t:SetPoint("CENTER")
  local m = parent:CreateMaskTexture()
  m:SetTexture("Interface\\CharacterFrame\\TempPortraitAlphaMask", "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
  m:SetAllPoints(t)
  t:AddMaskTexture(m)
  return t
end

local function newMarker(style, parent)
  local size = DOT[style] or 12
  local f = CreateFrame("Frame", nil, parent)
  f:SetSize(size + 4, size + 4)
  f.ring = circle(f, "OVERLAY", 1, size + 3)
  f.ring:SetVertexColor(0.05, 0.04, 0.03, 0.95)
  f.dot = circle(f, "OVERLAY", 2, size)
  f.shine = circle(f, "OVERLAY", 3, math.max(3, size * 0.35))
  f.shine:ClearAllPoints()
  f.shine:SetPoint("CENTER", -size * 0.15, size * 0.15)
  f.shine:SetVertexColor(1, 1, 1, 0.55)
  f.nameText = false
  if style ~= "mini" then
    f.nameText = f:CreateFontString(nil, "OVERLAY")
    f.nameText:SetFont(ns.FONT_TEXT, 10, "OUTLINE")
    f.nameText:SetPoint("TOP", f, "BOTTOM", 0, -1)
    f:EnableMouse(true)
    f:SetScript("OnEnter", function(self)
      if not (GameTooltip and self.ally) then return end
      GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
      GameTooltip:SetText(self.ally.name or "?", classColor(self.ally.class))
      GameTooltip:Show()
    end)
    f:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)
  end
  return f
end

-- Coloca las marcas de los aliados sobre un lienzo (Canvas.lua). style: "mini", "world" o
-- "paper"; parent: marco donde van (por encima del lienzo); mask: máscara del minimapa redondo.
function A.Draw(style, parent, canvas, mask)
  local pool = pools[style]
  if not pool then pool = {}; pools[style] = pool end
  local n = 0
  if ns.db and ns.db.allies ~= false and canvas and canvas.map then
    local f = canvas.frame
    local hw, hh = (f:GetWidth() or 0) / 2, (f:GetHeight() or 0) / 2
    local round = style == "mini" and mask
    for _, a in pairs(allies) do
      local dx, dy = canvas:Project(a.x, a.y, a.z)
      local wgt = canvas:FloorWeight((a.z or 0) - 4, (a.z or 0) + 4)
      local inside = math.abs(dx) <= hw and math.abs(dy) <= hh
      if round then inside = dx * dx + dy * dy <= (hw - 4) ^ 2 end
      if wgt > 0 and inside then
        n = n + 1
        local m = pool[n]
        if not m then m = newMarker(style, parent); pool[n] = m end
        m:SetParent(parent)
        m:SetFrameLevel(parent:GetFrameLevel() + 6)
        m:ClearAllPoints()
        m:SetPoint("CENTER", f, "CENTER", dx, -dy)
        local r, g, b = classColor(a.class)
        m.dot:SetVertexColor(r, g, b, 1)
        if m.nameText then
          m.nameText:SetText(a.name or "")
          m.nameText:SetTextColor(r, g, b)
        end
        m.ally = a
        local stale = now() - (a.t or 0) > STALE
        m:SetAlpha((wgt < 1 or stale) and 0.45 or 1)
        m:Show()
      end
    end
  end
  for i = n + 1, #pool do pool[i]:Hide() end
end

function A.HideAll(style)
  for _, m in ipairs(pools[style] or {}) do m:Hide() end
end
