-- Dungeon Maps · la ruta de misiones dibujada en el mapa del juego
-- Con una ruta en marcha (Route.lua) y el mapa del juego abierto fuera de la mazmorra, cada parada
-- que cae en el mapa a la vista (la zona, la ciudad o el continente) lleva su icono (el "!" para
-- coger, el "?" para entregar, el pergamino para hacer, la espiral para la entrada) con su número de
-- la ruta, y una línea dorada une las paradas seguidas en el orden de la ruta; otra, más tenue, va
-- de ti a la siguiente, que va resaltada con un aro que late. Clic en una parada: punto de ruta hasta
-- ella; clic derecho: saltarla. Las marcas miden lo mismo en pantalla con cualquier zoom.

local _, ns = ...
local T = ns.T

local RM = {}
ns.RouteMap = RM

local SIZE, NEXT_SIZE = 20, 28           -- lado del icono en pantalla
local LINE_W, SHADOW_W = 3, 6            -- grosor de la línea en pantalla
local GOLD = { 1, 0.78, 0.25 }
local ICON_WORK = "Interface\\GossipFrame\\IncompleteQuestIcon"
local PORTAL = "Interface\\AddOns\\DungeonMaps\\Media\\Icons"
local RING = "Interface\\CHARACTERFRAME\\TempPortraitAlphaMask"
local PULSE = 1.4

local holder
local pins, lines, shadows = {}, {}, {}
local meLine, meShadow
local version, drawnSig = 0, nil

local function QP() return ns.QuestPin end
local function QL() return ns.QuestLoot end

---------------------------------------------------------------------------
-- Llevar un sitio de un mapa a otro
---------------------------------------------------------------------------
local function inside(x, y) return x and y and x >= 0 and x <= 1 and y >= 0 and y <= 1 end

-- el sitio w = { mapa, x, y } en el mapa ui; nil si no cae en él
function RM.Project(w, ui)
  if not (w and w[1] and w[2] and w[3] and ui) then return nil end
  if w[1] == ui then return w[2], w[3] end
  -- con el juego: al mundo y del mundo a ese mapa (sirve para continentes y ciudades)
  local CM = C_Map
  if CM and CM.GetWorldPosFromMapPos and CM.GetMapPosFromWorldPos and CreateVector2D then
    local ok, cont, pos = pcall(CM.GetWorldPosFromMapPos, w[1], CreateVector2D(w[2], w[3]))
    if ok and cont and pos then
      local ok2, _, mp = pcall(CM.GetMapPosFromWorldPos, cont, pos, ui)
      if ok2 and type(mp) == "table" then
        local x, y = mp.x, mp.y
        if mp.GetXY then
          local ok3, gx, gy = pcall(mp.GetXY, mp)
          if ok3 then x, y = gx, gy end
        end
        if inside(x, y) then return x, y end
        return nil
      end
    end
  end
  -- sin el juego: con los límites de la build
  local a, b = ns.WorldBounds and ns.WorldBounds[w[1]], ns.WorldBounds and ns.WorldBounds[ui]
  if not (a and b) or a[1] ~= b[1] or b[5] == b[3] or b[4] == b[2] then return nil end
  local _, wx, wy = ns.Route.World(w)
  local x, y = (wy - b[3]) / (b[5] - b[3]), (wx - b[2]) / (b[4] - b[2])
  if inside(x, y) then return x, y end
  return nil
end

---------------------------------------------------------------------------
-- Marcas
---------------------------------------------------------------------------
local function tip(self)
  local stop = self.stop
  if not (stop and GameTooltip) then return end
  GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
  GameTooltip:SetText(self.n .. ". " .. ns.Route.StopText(stop), 1, 0.82, 0)
  if stop.kind == "work" and stop.q and QL().LogObjectives then
    for _, o in ipairs(QL().LogObjectives(stop.q[1]) or {}) do
      GameTooltip:AddLine("·  " .. o.text, 0.85, 0.82, 0.75, true)
    end
  end
  GameTooltip:AddLine(T("rt_map_tip"), 0.55, 0.55, 0.55, true)
  GameTooltip:Show()
end

local function hideTip() if GameTooltip then GameTooltip:Hide() end end

local function pinAt(i)
  local p = pins[i]
  if p then return p end
  p = CreateFrame("Button", nil, holder)
  p:RegisterForClicks("LeftButtonUp", "RightButtonUp")
  p.ring = p:CreateTexture(nil, "BACKGROUND")
  p.ring:SetTexture(RING)
  p.ring:SetVertexColor(GOLD[1], GOLD[2], GOLD[3])
  p.ring:SetPoint("CENTER")
  p.shadow = p:CreateTexture(nil, "BORDER")
  p.shadow:SetTexture(RING)
  p.shadow:SetVertexColor(0, 0, 0, 0.6)
  p.shadow:SetPoint("CENTER", 1, -1)
  p.icon = p:CreateTexture(nil, "ARTWORK")
  p.icon:SetAllPoints()
  p.badge = p:CreateTexture(nil, "OVERLAY")
  p.badge:SetTexture(RING)
  p.badge:SetVertexColor(0.08, 0.06, 0.04, 0.9)
  p.badge:SetSize(15, 15)
  p.badge:SetPoint("CENTER", p, "BOTTOMRIGHT", -1, 2)
  p.num = p:CreateFontString(nil, "OVERLAY")
  p.num:SetFont(STANDARD_TEXT_FONT or "Fonts\\FRIZQT__.TTF", 9, "OUTLINE")
  p.num:SetPoint("CENTER", p.badge, "CENTER", 0, 0)
  p.num:SetTextColor(1, 0.92, 0.7)
  p.t = 0
  p:SetScript("OnUpdate", function(self, elapsed)
    if not self.cur then return end
    self.t = (self.t + elapsed) % PULSE
    local k = self.t / PULSE
    local s = NEXT_SIZE * (1.1 + 0.9 * k)
    self.ring:SetSize(s, s)
    self.ring:SetAlpha(0.75 * (1 - k))
  end)
  p:SetScript("OnEnter", tip)
  p:SetScript("OnLeave", hideTip)
  p:SetScript("OnClick", function(self, button)
    local stop = self.stop
    if not stop then return end
    if ns.UI and ns.UI.click then ns.UI.click() end
    if button == "RightButton" then
      ns.Route.Skip(stop.key)
      hideTip()
    elseif stop.w and QL().Waypoint then
      QL().Waypoint(stop.w, ns.Route.StopText(stop))
    end
  end)
  pins[i] = p
  return p
end

local function paintIcon(p, stop)
  local t = p.icon
  t:SetDesaturated(false)
  t:SetTexCoord(0, 1, 0, 1)
  if stop.kind == "door" then
    t:SetTexture(PORTAL); t:SetTexCoord(0.25, 0.5, 0.5, 0.75)
  elseif stop.kind == "work" then
    t:SetTexture(ICON_WORK)
  elseif stop.q and QL().QuestIcon then
    QL().QuestIcon(t, stop.q[1])
  else
    t:SetTexture(ICON_WORK)
  end
end

local function lineAt(list, i, layer, sub)
  local l = list[i]
  if l then return l end
  l = holder:CreateLine(nil, layer, nil, sub)
  list[i] = l
  return l
end

local function placeLine(l, ax, ay, bx, by, w, color, a)
  l:ClearAllPoints()
  l:SetStartPoint("TOPLEFT", holder, ax, ay)
  l:SetEndPoint("TOPLEFT", holder, bx, by)
  l:SetThickness(w)
  l:SetColorTexture(color[1], color[2], color[3], a)
  l:Show()
end

local function hideAll()
  for _, p in ipairs(pins) do p:Hide(); p.cur = false end
  for _, l in ipairs(lines) do l:Hide() end
  for _, l in ipairs(shadows) do l:Hide() end
  if meLine then meLine:Hide(); meShadow:Hide() end
end

local function ensure()
  if holder then return holder end
  local c = QP() and QP().Canvas and QP().Canvas()
  if not c then return nil end
  holder = CreateFrame("Frame", "DungeonMapsRouteMap", c)
  holder:SetAllPoints(c)
  holder:SetFrameLevel(QP().AboveMapPins(c, holder))
  holder:SetScript("OnUpdate", function() RM.Update() end)
  return holder
end

-- lo que se dibujó depende del mapa a la vista, su tamaño, su zoom y la ruta
local function signature(c, ui)
  return table.concat({ ui or 0, c:GetWidth() or 0, c:GetHeight() or 0, c:GetScale() or 1, version }, ":")
end

function RM.Draw()
  if not ensure() then return end
  local R = ns.Route
  local c = QP().Canvas()
  local ui = QP().ShownMap()
  drawnSig = c and signature(c, ui) or nil
  hideAll()
  if not (R and c and ui and R.Active() and not R.Paused()) then return end
  local W, H = c:GetWidth() or 0, c:GetHeight() or 0
  local s = c:GetScale() or 1
  if s <= 0 then s = 1 end
  if W <= 0 or H <= 0 then return end
  local stops = R.Stops()
  local done = R.DoneCount()
  local spots = {}
  for i, stop in ipairs(stops) do
    local x, y
    if stop.w then x, y = RM.Project(stop.w, ui) end
    spots[i] = x and { x = x * W, y = -y * H } or false
  end
  -- líneas: entre paradas seguidas que caen las dos en este mapa
  local canLine = holder.CreateLine ~= nil
  local nl = 0
  if canLine then
    for i = 2, #spots do
      local a, b = spots[i - 1], spots[i]
      if a and b then
        nl = nl + 1
        placeLine(lineAt(shadows, nl, "BACKGROUND", 0), a.x, a.y, b.x, b.y, SHADOW_W / s, { 0, 0, 0 }, 0.45)
        placeLine(lineAt(lines, nl, "BACKGROUND", 1), a.x, a.y, b.x, b.y, LINE_W / s, GOLD, 0.9)
      end
    end
    -- de ti a la siguiente
    local me = spots[1] and R.PlayerSpot()
    local mx, my
    if me then mx, my = RM.Project(me, ui) end
    if mx then
      meShadow = meShadow or holder:CreateLine(nil, "BACKGROUND", nil, 0)
      meLine = meLine or holder:CreateLine(nil, "BACKGROUND", nil, 1)
      placeLine(meShadow, mx * W, -my * H, spots[1].x, spots[1].y, SHADOW_W / s, { 0, 0, 0 }, 0.3)
      placeLine(meLine, mx * W, -my * H, spots[1].x, spots[1].y, LINE_W / s, GOLD, 0.45)
    end
  end
  -- marcas, de la última a la primera para que la siguiente quede encima
  local np = 0
  local base = holder:GetFrameLevel() or 0
  for i = #stops, 1, -1 do
    local at = spots[i]
    if at then
      np = np + 1
      local p = pinAt(np)
      local stop = stops[i]
      p.stop, p.n, p.cur = stop, done + i, (i == 1)
      local size = p.cur and NEXT_SIZE or SIZE
      p:SetSize(size, size)
      p.shadow:SetSize(size * 0.95, size * 0.95)
      p.ring:SetShown(p.cur)
      p:SetFrameLevel(math.min(9999, base + 1 + (#stops - i)))
      paintIcon(p, stop)
      p.num:SetText(tostring(p.n))
      p:SetScale(1 / s)
      p:ClearAllPoints()
      p:SetPoint("CENTER", holder, "TOPLEFT", at.x * s, at.y * s)
      p:Show()
    end
  end
end

-- cada fotograma con el mapa abierto: solo vuelve a dibujar si algo cambió
function RM.Update()
  local c = QP() and QP().Canvas and QP().Canvas()
  if not c then return end
  local sig = signature(c, QP().ShownMap())
  if sig ~= drawnSig then RM.Draw() end
end

function RM.Pins() return pins end
function RM.Lines() return lines end

ns.On("ROUTE_CHANGED", function()
  version = version + 1
  if ensure() and WorldMapFrame and WorldMapFrame:IsShown() then RM.Draw() end
end)

-- al abrir el mapa: crear la capa (el lienzo del mapa ya existe) y subirla sobre las marcas del juego
local hooked = false
local function hook()
  if hooked or not WorldMapFrame then return end
  hooked = true
  WorldMapFrame:HookScript("OnShow", function()
    if ensure() then
      local c = QP().Canvas()
      if c then holder:SetFrameLevel(QP().AboveMapPins(c, holder)) end
      drawnSig = nil
    end
  end)
end
hook()
if not hooked then
  local ev = CreateFrame("Frame")
  ev:RegisterEvent("PLAYER_LOGIN")
  ev:SetScript("OnEvent", hook)
end
