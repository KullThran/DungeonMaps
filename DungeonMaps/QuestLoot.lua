-- Dungeon Maps · Misiones y botín de cada instancia
-- Un panel que se despliega sobre el lado derecho del mapa del atlas, con dos vistas:
--  · Misiones: un diario. A la izquierda, las de la mazmorra en tarjetas (de tu bando y tu clase);
--    a la derecha, la elegida en un pergamino: nivel, objetivo, previas, dónde empieza y dónde se
--    entrega (dentro: icono de la mazmorra que centra el plano; fuera: "Mostrar en el mapa", que
--    abre el mapa del juego con la marca y el punto de ruta), premios y el botón de compartir.
--    La elegida y las que llevas en el registro se marcan en los mapas (se puede quitar en opciones).
--  · Botín: lo que suelta cada jefe, en el orden de los encuentros, y lo mejor de los enemigos.
--    Nombre, icono y calidad los da el juego; Mayús+clic enlaza el objeto en el chat.
--
-- Datos: Data/Dungeons.lua (tools/find_quests_loot.py: cMaNGOS y Wowhead) para las
-- clásicas y las de Forever; lo que el addon aprende en el juego (QuestLearn.lua) se suma aquí.

local _, ns = ...
local Call, T = ns.Call, ns.T

local QL = {}
ns.QuestLoot = QL

-- ancho del panel: las misiones, una lista amplia; el botín, el diario entero sobre el mapa
local WIDTH = { quests = 690, loot = 640 }
local DONE = "Interface\\RaidFrame\\ReadyCheck-Ready"
-- hexágono de misión (PhotoCraft, Media/QuestHex.tga): fondo oscuro, filo amarillo con brillo azul
-- y el "!" (se coge) o el "?" (se entrega) de Blizzard; el "?" gris es el de una misión a medias
local HEX = "Interface\\AddOns\\DungeonMaps\\Media\\QuestHex"
local HEX_BANG, HEX_ASK = { 0, 0.5, 0, 1 }, { 0.5, 1, 0, 1 }
local FACTION_ICON = { "Interface\\FriendsFrame\\PlusManz-Alliance", "Interface\\FriendsFrame\\PlusManz-Horde" }
-- tono de las misiones y cadenas propias de Forever (las clásicas, sin tocar)
local FOREVER = { 0.45, 0.72, 1 }
local FOREVER_MIX = 0.38
local DISC = "Interface\\CHARACTERFRAME\\TempPortraitAlphaMask"
local AMBER = { 1, 0.74, 0.30 }
local GOLD = { 1, 0.82, 0.0 }
local QUALITY = {
  [0] = { 0.62, 0.62, 0.62 }, [1] = { 1, 1, 1 }, [2] = { 0.12, 1, 0 }, [3] = { 0, 0.44, 0.87 },
  [4] = { 0.64, 0.21, 0.93 }, [5] = { 1, 0.5, 0 },
}
local MARK = { world = 16, paper = 15, mini = 11 }
local HEX_MARK = { world = 26, paper = 24, mini = 16 }

QL.focus = {}           -- mapa -> misión elegida en el panel (se marca en todos los mapas)
local logSet = {}       -- misión -> true (en tu registro)
local logComplete = {}  -- misión -> true (lista para entregar)
local doneSet = {}      -- misión -> true/false (cache de completadas)
local drawers = {}      -- paneles abiertos (para repintar con los eventos)
local pools = {}        -- estilo -> { layer, pins }

---------------------------------------------------------------------------
-- Datos
---------------------------------------------------------------------------
-- Data/Dungeons.lua (tools/find_quests_loot.py) trae cada mazmorra con el esquema fijo
--   { name, mapID, levelRange, bosses = {{id, name, loot}}, quests = {{id, name, giverNPC, giverZone,
--     minLevel, prereqQuests, nextQuests}} } y sus campos de más; aquí se pasa una vez a las listas
-- cortas que usa el panel (las mismas que da QuestLearn con lo aprendido en el juego).
local EMPTY_LIST = {}
local function fromDungeons()
  if ns.QuestData or not ns.Dungeons then return end
  ns.QuestData, ns.LootData = {}, {}
  for mid, d in pairs(ns.Dungeons) do
    local qs = {}
    for i, q in ipairs(d.quests or EMPTY_LIST) do
      qs[i] = { q.id, q.level or q.minLevel or 0, q.minLevel or 0, q.side or 0, q.kind or "d",
        q.prereqQuests or EMPTY_LIST, q.name, q.lname or EMPTY_LIST,
        start = q.start, finish = q.finish, obj = q.obj, rew = q.rew, rewc = q.rewc, money = q.money, xp = q.xp,
        cls = q.cls, nextQuests = q.nextQuests,
        fv = q.fv }
    end
    if #qs > 0 then ns.QuestData[mid] = qs end
    local lo = { bosses = {}, trash = d.trash or {}, names = d.names or {} }
    local any = #lo.trash > 0
    for _, b in ipairs(d.bosses or EMPTY_LIST) do
      local rows = {}
      for k, item in ipairs(b.loot or EMPTY_LIST) do
        local pct = b.chance and b.chance[k] or nil
        rows[k] = { item, pct or nil, b.count and b.count[k] ~= 0 and b.count[k] or nil }
      end
      if #rows > 0 then lo.bosses[b.id] = rows; any = true end
    end
    if any then ns.LootData[mid] = lo end
  end
end
-- lista de misiones de un mapa: { id, nivel, mínimo, bando, "d"/"p", {previas}, título, {títulos},
--   start = {...}, finish = {...}, obj = {{x,y,z}...}, rew = {...}, learned = true? }
-- (los mapas se dibujan en cada fotograma: la mezcla se guarda hasta que algo cambie)
local merged = {}
local EMPTY = {}
fromDungeons()

function QL.Quests(mid)
  local m = merged[mid]
  if m then return m end
  local base = ns.QuestData and ns.QuestData[mid]
  local extra = ns.QuestLearn and ns.QuestLearn.Quests(mid)
  if not extra or #extra == 0 then
    m = base or EMPTY
  else
    local seen = {}
    m = {}
    for _, q in ipairs(base or EMPTY) do m[#m + 1] = q; seen[q[1]] = true end
    for _, q in ipairs(extra) do if not seen[q[1]] then m[#m + 1] = q end end
  end
  merged[mid] = m
  return m
end

-- botín: { bosses = { [enc] = {{objeto, %|nil, veces}...} }, trash = {{objeto, %|nil, criatura, veces}...}, names }
function QL.Loot(mid)
  local base = ns.LootData and ns.LootData[mid]
  local extra = ns.QuestLearn and ns.QuestLearn.Loot(mid)
  if not extra then return base end
  if not base then return extra end
  local out = { bosses = {}, trash = {}, names = {} }
  for enc, items in pairs(base.bosses or {}) do out.bosses[enc] = items end
  for enc, items in pairs(extra.bosses or {}) do
    if not out.bosses[enc] then out.bosses[enc] = items
    else
      -- lo de Wowhead viene sin probabilidad: la del juego, si ya la hay, y lo que Wowhead no tenga
      local learned, list = {}, {}
      for _, it in ipairs(items) do learned[it[1]] = it end
      for _, it in ipairs(out.bosses[enc]) do
        list[#list + 1] = (learned[it[1]] and learned[it[1]][2]) and learned[it[1]] or it
        learned[it[1]] = nil
      end
      for _, it in ipairs(items) do if learned[it[1]] then list[#list + 1] = it end end
      out.bosses[enc] = list
    end
  end
  local have = {}
  for _, src in ipairs({ base, extra }) do
    for _, it in ipairs(src.trash or {}) do
      if not have[it[1]] then have[it[1]] = true; out.trash[#out.trash + 1] = it end
    end
    for npc, n in pairs(src.names or {}) do out.names[npc] = out.names[npc] or n end
  end
  return out
end

local function faction()
  local f = Call(UnitFactionGroup, "player")
  return f == "Alliance" and 1 or f == "Horde" and 2 or 0
end

-- clases del juego como las guarda la misión en cls (sin cls, la hacen todas)
local CLASS_BIT = { WARRIOR = 1, PALADIN = 2, HUNTER = 4, ROGUE = 8, PRIEST = 16, DEATHKNIGHT = 32,
  SHAMAN = 64, MAGE = 128, WARLOCK = 256, MONK = 512, DRUID = 1024 }

local function myClass()
  local name, file = Call(UnitClass, "player")
  return file and CLASS_BIT[file], name, file
end

function QL.ClassName(file)
  local names = LOCALIZED_CLASS_NAMES_MALE
  return (type(names) == "table" and names[file]) or (file and (file:sub(1, 1) .. file:sub(2):lower())) or "?"
end
QL.CLASSES = { "WARRIOR", "PALADIN", "HUNTER", "ROGUE", "PRIEST", "SHAMAN", "MAGE", "WARLOCK", "DRUID" }

-- clase adicional elegida en las opciones (db.extraClass): sus misiones de clase también se ven
local function extraClass()
  local file = ns.db and ns.db.extraClass
  if not (file and CLASS_BIT[file]) then return nil end
  local _, _, mine = myClass()
  if file == mine then return nil end
  return CLASS_BIT[file], QL.ClassName(file), file
end

local function hasBit(mask, b) return math.floor(mask / b) % 2 == 1 end

-- iconos de clase del juego (la hoja de la creación de personaje); las coordenadas, del cliente si las da
local CLASS_TEX = "Interface\\GLUES\\CHARACTERCREATE\\UI-CHARACTERCREATE-CLASSES"
local CLASS_COORDS = {
  WARRIOR = { 0, 0.25, 0, 0.25 }, MAGE = { 0.25, 0.49609375, 0, 0.25 }, ROGUE = { 0.49609375, 0.7421875, 0, 0.25 },
  DRUID = { 0.7421875, 0.98828125, 0, 0.25 }, HUNTER = { 0, 0.25, 0.25, 0.5 }, SHAMAN = { 0.25, 0.49609375, 0.25, 0.5 },
  PRIEST = { 0.49609375, 0.7421875, 0.25, 0.5 }, WARLOCK = { 0.7421875, 0.98828125, 0.25, 0.5 },
  PALADIN = { 0, 0.25, 0.5, 0.75 },
}
local function classCoords(file)
  local c = file and CLASS_ICON_TCOORDS and CLASS_ICON_TCOORDS[file]
  return (type(c) == "table" and c[4]) and c or CLASS_COORDS[file or ""]
end

-- ¿es de una clase? (la del jugador: las de las demás no se enseñan)
local function classQuest(q) return q.cls and q.cls > 0 and q.cls % 2048 ~= 2047 end

QL.ClassCoords = classCoords

-- clase con la que se enseña una misión de clase: la tuya, o la adicional de las opciones
-- (devuelve archivo, nombre y si es la tuya; nil si no es para ninguna de las dos)
local function questClass(q)
  if not classQuest(q) then return nil end
  local b, name, file = myClass()
  if not b then return nil end   -- clase aún desconocida: se enseña con las demás, sin sección
  if hasBit(q.cls, b) then return file, name, true end
  local eb, ename, efile = extraClass()
  if eb and hasBit(q.cls, eb) then return efile, ename, false end
  return nil
end
QL.QuestClass = questClass

local function forMe(q)
  local side, me = q[4] or 0, faction()
  if not (side == 0 or me == 0 or side == me) then return false end
  if not classQuest(q) or not myClass() then return true end
  return questClass(q) ~= nil
end
QL._forMe = forMe

-- ¿es de Forever? (no está en cMaNGOS; lo aprendido en el juego también lo es)
function QL.IsForever(q) return (q.fv or q.learned) and true or false end

-- color de una misión con el toque azul de Forever
function QL.Tint(q, r, g, b)
  if not QL.IsForever(q) then return r, g, b end
  local k = FOREVER_MIX
  return r + (FOREVER[1] - r) * k, g + (FOREVER[2] - g) * k, b + (FOREVER[3] - b) * k
end
QL.FOREVER = FOREVER

function QL.Count(mid)
  local n = 0
  for _, q in ipairs(QL.Quests(mid)) do if q[5] == "d" and forMe(q) then n = n + 1 end end
  return n
end

function QL.HasLoot(mid)
  local lo = QL.Loot(mid)
  return lo and (next(lo.bosses or {}) ~= nil or #(lo.trash or {}) > 0) or false
end

local function refreshLog()
  wipe(logSet); wipe(logComplete)
  local CQ = C_QuestLog
  if CQ and CQ.GetNumQuestLogEntries and CQ.GetInfo then
    local n = Call(CQ.GetNumQuestLogEntries) or 0
    for i = 1, n do
      local info = Call(CQ.GetInfo, i)
      if info and not info.isHeader and info.questID then
        logSet[info.questID] = true
        if info.isComplete == 1 or info.isComplete == true then logComplete[info.questID] = true end
      end
    end
  elseif GetNumQuestLogEntries and GetQuestLogTitle then
    local n = Call(GetNumQuestLogEntries) or 0
    for i = 1, n do
      local _, _, _, isHeader, _, isComplete, _, qid = Call(GetQuestLogTitle, i)
      if not isHeader and qid then
        logSet[qid] = true
        if isComplete == 1 then logComplete[qid] = true end
      end
    end
  end
end

local function isDone(id)
  local d = doneSet[id]
  if d == nil then
    local CQ = C_QuestLog
    d = (CQ and Call(CQ.IsQuestFlaggedCompleted, id)) or Call(IsQuestFlaggedCompleted, id) or false
    doneSet[id] = d and true or false
  end
  return d
end

-- "done", "ready" (lista para entregar), "log" o nil
function QL.Status(id)
  if logSet[id] then return logComplete[id] and "ready" or "log" end
  if isDone(id) then return "done" end
  return nil
end

-- sitio que importa ahora de una misión: dónde se coge si no la llevas, dónde se entrega si la
-- llevas o está lista; { role = "start"|"finish", place = {...} } o nil (hecha o sin dato)
function QL.Spot(q)
  local st = QL.Status(q[1])
  if st == "done" then return nil end
  if not st then return q.start and { role = "start", place = q.start } or nil end
  return q.finish and { role = "finish", place = q.finish } or nil
end

local requested = {}
function QL.Title(q)
  local id = q[1]
  local CQ = C_QuestLog
  local t = CQ and (Call(CQ.GetTitleForQuestID, id) or Call(CQ.GetQuestInfo, id))
  if (not t or t == "") and CQ and CQ.RequestLoadQuestByID and not requested[id] then
    requested[id] = true
    Call(CQ.RequestLoadQuestByID, id)
  end
  if t and t ~= "" then return t end
  -- las que solo traen el id: el nombre lo pone el juego en cuanto lo carga
  local own = (q[8] and q[8][ns.LOCALE]) or q[7]
  return (own and own ~= "") and own or ("#" .. id)
end

local function levelColor(level)
  local c = level and Call(GetQuestDifficultyColor, level)
  if type(c) == "table" and c.r then return c.r, c.g, c.b end
  local me = Call(UnitLevel, "player") or 60
  local d = (level or me) - me
  if d >= 5 then return 1, 0.1, 0.1 elseif d >= 3 then return 1, 0.5, 0.25
  elseif d >= -2 then return 1, 0.82, 0 elseif d >= -8 then return 0.25, 0.75, 0.25 end
  return 0.5, 0.5, 0.5
end
QL.LevelColor = levelColor

local function itemInfo(id)
  local GI = (C_Item and C_Item.GetItemInfo) or GetItemInfo
  local name, link, quality, _, _, _, subType, _, equipLoc = Call(GI, id)
  local icon = Call(C_Item and C_Item.GetItemIconByID, id) or Call(GetItemIcon, id)
  return name, link, quality, icon or 134400, equipLoc, subType
end

-- objetos que el servidor no conoce: GET_ITEM_INFO_RECEIVED con success = false, o sin respuesta en
-- ITEM_WAIT segundos. Sus casillas no se pintan, para no dejar huecos con solo el número
local ITEM_WAIT = 8
local itemAsked, itemGone = {}, {}
local function itemKnown(id)
  if itemGone[id] then return false end
  if itemInfo(id) then return true end
  local now = Call(GetTime) or 0
  if not itemAsked[id] then
    itemAsked[id] = now
    Call(C_Item and C_Item.RequestLoadItemDataByID, id)
    if C_Timer and C_Timer.After then C_Timer.After(ITEM_WAIT + 0.5, function() QL.Refresh() end) end
    return true
  end
  return now - itemAsked[id] < ITEM_WAIT
end
local function knownItems(list)
  local out = {}
  for _, id in ipairs(list or {}) do if itemKnown(id) then out[#out + 1] = id end end
  return out
end
QL._itemGone = itemGone

local function pct(p)
  if not p then return "" end
  if p >= 10 then return ("%d %%"):format(math.floor(p + 0.5)) end
  if p >= 1 then return ("%.0f %%"):format(p) end
  return ("%.1f %%"):format(p)
end

local function placeName(p)
  if not p then return nil end
  if p.kind == "item" then
    local name = itemInfo(p.id)
    return name or ("#" .. p.id)
  end
  return (p.lname and p.lname[ns.LOCALE]) or p.name
end
QL.PlaceName = function(p) return placeName(p) end

local function zoneName(uiMap)
  local info = C_Map and Call(C_Map.GetMapInfo, uiMap)
  return info and info.name or nil
end

-- punto de ruta del juego (y de TomTom si está); siempre deja una línea en el chat
function QL.Waypoint(w, who)
  if not (w and w[1] and w[2] and w[3]) then return end
  local zone = zoneName(w[1]) or "?"
  local set = false
  if C_Map and C_Map.SetUserWaypoint and UiMapPoint and UiMapPoint.CreateFromCoordinates
    and (not C_Map.CanSetUserWaypointOnMap or Call(C_Map.CanSetUserWaypointOnMap, w[1])) then
    local point = Call(UiMapPoint.CreateFromCoordinates, w[1], w[2], w[3])
    if point and pcall(C_Map.SetUserWaypoint, point) then
      set = true
      -- dentro de una instancia no se sigue: el localizador necesita el seguimiento para sus anclas
      if not ns.CurrentInstance() and C_SuperTrack and C_SuperTrack.SetSuperTrackedUserWaypoint then
        pcall(C_SuperTrack.SetSuperTrackedUserWaypoint, true)
      end
    end
  end
  if TomTom and TomTom.AddWaypoint then
    set = pcall(TomTom.AddWaypoint, TomTom, w[1], w[2], w[3], { title = who, from = "Dungeon Maps" }) or set
  end
  ns.Print(T(set and "ql_waypoint_set" or "ql_waypoint_chat", who or "?", zone, w[2] * 100, w[3] * 100))
  return set
end

---------------------------------------------------------------------------
-- Marcas en los mapas
---------------------------------------------------------------------------
local markedList = {}
local function marked(mid)
  local out = markedList
  wipe(out)
  local focus = QL.focus[mid]
  local auto = not (ns.db and ns.db.questMarks == false)
  for _, q in ipairs(QL.Quests(mid)) do
    if q[1] == focus or (auto and logSet[q[1]]) then out[#out + 1] = q end
  end
  return out
end

local function markTip(self)
  local m = self.mark
  if not (GameTooltip and m) then return end
  GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
  GameTooltip:SetText(QL.Title(m.q), GOLD[1], GOLD[2], GOLD[3])
  local role = m.role == "obj" and T("ql_objective")
    or m.role == "start" and T("ql_giver", m.who or "?")
    or m.role == "finish" and T("ql_ender", m.who or "?")
    or T("ql_item_drops", m.who or "?")
  GameTooltip:AddLine(role, 0.9, 0.86, 0.78, true)
  local st = QL.Status(m.q[1])
  if st == "ready" then GameTooltip:AddLine(T("ql_ready"), 0.3, 0.9, 0.3)
  elseif st == "log" then GameTooltip:AddLine(T("ql_inlog"), 0.9, 0.82, 0.5) end
  GameTooltip:Show()
end

local function newMark(layer)
  local f = CreateFrame("Frame", nil, layer)
  f.disc = f:CreateTexture(nil, "ARTWORK", nil, 0)
  f.disc:SetTexture(DISC)
  f.ring = f:CreateTexture(nil, "ARTWORK", nil, 1)
  f.ring:SetTexture(DISC)
  f.icon = f:CreateTexture(nil, "ARTWORK", nil, 2)
  f.mark = {}
  f:EnableMouse(true)
  f:SetScript("OnEnter", markTip)
  f:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)
  return f
end

local function styleMark(f, role, size, style)
  f:SetSize(size, size)
  if role == "start" or role == "finish" then
    -- hexágono: "!" donde se coge, "?" donde se entrega (gris si aún no está lista)
    local hs = HEX_MARK[style] or 24
    f:SetSize(hs, hs)
    f.disc:Hide(); f.ring:Hide()
    f.icon:Show()
    f.icon:SetTexture(HEX)
    f.icon:SetTexCoord(unpack(role == "start" and HEX_BANG or HEX_ASK))
    f.icon:ClearAllPoints(); f.icon:SetAllPoints()
  else
    -- objetivo: disco ámbar suave con el centro claro; sitio del objeto que la empieza, más pequeño
    local s = role == "obj" and 1 or 0.75
    f.disc:Show(); f.ring:Show(); f.icon:Hide()
    f.disc:ClearAllPoints(); f.disc:SetPoint("CENTER"); f.disc:SetSize(size * 1.5 * s, size * 1.5 * s)
    f.disc:SetVertexColor(AMBER[1], AMBER[2], AMBER[3], 0.28)
    f.ring:ClearAllPoints(); f.ring:SetPoint("CENTER"); f.ring:SetSize(size * 0.55 * s, size * 0.55 * s)
    f.ring:SetVertexColor(1, 0.9, 0.55, 0.95)
  end
end

function QL.HideAll(style)
  local p = pools[style]
  if p then for _, f in ipairs(p.pins) do f:Hide() end end
end

-- mismas reglas que Bosses.Draw: style "mini"/"world"/"paper", canvas con Project y FloorWeight
function QL.Draw(style, parent, canvas, level, round, mid)
  mid = mid or (canvas and ns.Bosses.MapID(canvas.map))
  local list = mid and canvas and canvas.map and marked(mid)
  if not list or #list == 0 then QL.HideAll(style) return end
  local p = pools[style]
  if not p then
    p = { pins = {} }
    p.layer = CreateFrame("Frame", nil, parent)
    pools[style] = p
  end
  if p.layer:GetParent() ~= parent then p.layer:SetParent(parent) end
  local f = canvas.frame
  p.layer:ClearAllPoints()
  p.layer:SetAllPoints(f)
  p.layer:SetFrameLevel(level)
  p.layer:Show()
  local hw, hh = (f:GetWidth() or 0) / 2, (f:GetHeight() or 0) / 2
  local r2 = (hw - 3) ^ 2
  local size = MARK[style] or 15
  local n = 0
  local function put(q, role, pt, who)
    if not pt or not pt[1] then return end
    local wgt = canvas:FloorWeight((pt[3] or 0) - 4, (pt[3] or 0) + 4)
    if wgt <= 0 then return end
    local dx, dy = canvas:Project(pt[1], pt[2], pt[3] or 0)
    if round then
      if dx * dx + dy * dy > r2 then return end
    elseif math.abs(dx) > hw + 8 or math.abs(dy) > hh + 8 then return end
    n = n + 1
    local m = p.pins[n]
    if not m then m = newMark(p.layer); p.pins[n] = m end
    if m.role ~= role or m.size ~= size then styleMark(m, role, size, style); m.role, m.size = role, size end
    m.mark.q, m.mark.role, m.mark.who = q, role, who
    m:ClearAllPoints()
    m:SetPoint("CENTER", p.layer, "CENTER", dx, -dy)
    m:SetAlpha(wgt < 1 and 0.4 or 1)
    -- "?" de una misión a medias: gris, como el del juego
    if role == "finish" then m.icon:SetDesaturated(QL.Status(q[1]) ~= "ready") end
    m:Show()
  end
  for _, q in ipairs(list) do
    local st = QL.Status(q[1])
    -- según su estado: sin coger, dónde se coge; cogida o lista, dónde se entrega
    local spot = QL.Spot(q)
    local exact = spot and spot.place.i
    if st == "log" or (not exact and st ~= "ready") then
      for _, pt in ipairs(q.obj or {}) do put(q, "obj", pt) end
      if not st and q.start and q.start.pts then
        for _, pt in ipairs(q.start.pts) do put(q, "item", pt, placeName(q.start)) end
      end
    end
    if exact then put(q, spot.role, exact, placeName(spot.place)) end
  end
  for i = n + 1, #p.pins do p.pins[i]:Hide() end
end

---------------------------------------------------------------------------
-- Panel
---------------------------------------------------------------------------
-- objeto: tooltip y Mayús+clic
local function itemTip(owner, id, extra)
  if not GameTooltip then return end
  GameTooltip:SetOwner(owner, "ANCHOR_RIGHT")
  if not pcall(GameTooltip.SetItemByID, GameTooltip, id) then
    GameTooltip:SetHyperlink("item:" .. id)
  end
  if extra then for _, l in ipairs(extra) do GameTooltip:AddLine(l, 0.85, 0.82, 0.75, true) end end
  GameTooltip:AddLine(T("ql_shift_link"), 0.55, 0.55, 0.55)
  GameTooltip:Show()
end

local function itemClick(id)
  local _, link = itemInfo(id)
  if link and HandleModifiedItemClick then HandleModifiedItemClick(link) end
end

-- cadena de previas de una misión, de la primera a la última (sin repetir)
local function chain(byID, q)
  local out, seen = {}, {}
  local function visit(x, depth)
    if depth > 12 then return end
    for _, pid in ipairs(x[6] or {}) do
      local p = byID[pid]
      -- las previas de otra clase o del otro bando no son camino para ti
      if p and not seen[pid] and forMe(p) then
        seen[pid] = true
        visit(p, depth + 1)
        out[#out + 1] = p
      end
    end
  end
  visit(q, 0)
  return out
end

-- icono de misión según su estado: textura, coordenadas, gris (hecha), apagado (a medias)
local function statusIcon(id)
  local st = QL.Status(id)
  if st == "done" then return DONE, nil, true end
  if st == "ready" then return HEX, HEX_ASK end
  if st == "log" then return HEX, HEX_ASK, nil, true end
  return HEX, HEX_BANG
end
QL.StatusIcon = statusIcon

-- el punto en el que se centra el mapa al elegir una misión: quien la da o la recoge si está
-- dentro (sin llevarla), o su primer objetivo
function QL.FocusPoint(q)
  local spot = QL.Spot(q)
  local exact = spot and spot.place.i
  if exact and QL.Status(q[1]) ~= "log" then return exact end
  if q.obj and q.obj[1] then return q.obj[1] end
  if q.start and q.start.pts and q.start.pts[1] then return q.start.pts[1] end
  return exact
end
QL.HEX, QL.HEX_BANG, QL.HEX_ASK, QL.FACTION_ICON = HEX, HEX_BANG, HEX_ASK, FACTION_ICON

local function questTip(q)
  return function(self)
    if not GameTooltip then return end
    GameTooltip:SetOwner(self, "ANCHOR_LEFT")
    GameTooltip:SetText(QL.Title(q), GOLD[1], GOLD[2], GOLD[3])
    if (q[2] or 0) > 0 then GameTooltip:AddLine(T("ql_level", q[2], q[3] or 0), 0.85, 0.82, 0.75) end
    if q[4] == 1 then GameTooltip:AddLine(T("ql_alliance"), 0.45, 0.6, 1)
    elseif q[4] == 2 then GameTooltip:AddLine(T("ql_horde"), 1, 0.35, 0.3) end
    if QL.IsForever(q) then GameTooltip:AddLine(T("ql_forever"), FOREVER[1], FOREVER[2], FOREVER[3]) end
    local cfile, cname, mine = questClass(q)
    if cfile then
      local cc = RAID_CLASS_COLORS and RAID_CLASS_COLORS[cfile]
      if mine or not cc then GameTooltip:AddLine(T("ql_class_quest", cname or "?"), ns.PlayerClassColor())
      else GameTooltip:AddLine(T("ql_class_quest", cname or "?"), cc.r, cc.g, cc.b) end
    end
    local spot = QL.Spot(q)
    if spot then
      local where = spot.place.i and T("ql_inside") or (spot.place.w and zoneName(spot.place.w[1])) or nil
      local line = T(spot.role == "start" and "ql_giver" or "ql_ender", placeName(spot.place) or "?")
      GameTooltip:AddLine(where and (line .. "  ·  " .. where) or line, 0.85, 0.82, 0.75, true)
    end
    if q[5] == "p" then GameTooltip:AddLine(T("ql_is_prereq"), 0.7, 0.7, 0.7, true) end
    local st = QL.Status(q[1])
    if st == "done" then GameTooltip:AddLine(T("ql_done"), 0.5, 0.9, 0.5)
    elseif st == "ready" then GameTooltip:AddLine(T("ql_ready"), 0.3, 0.9, 0.3)
    elseif st == "log" then GameTooltip:AddLine(T("ql_inlog"), 0.9, 0.82, 0.5) end
    if q.learned then GameTooltip:AddLine(T("ql_learned"), 0.6, 0.6, 0.6, true) end
    GameTooltip:AddLine(T("ql_click_mark"), 0.55, 0.55, 0.55)
    GameTooltip:Show()
  end
end

local function bossName(m)
  return (m.lname and m.lname[ns.LOCALE]) or m.name or "?"
end

-- hueco y tipo del objeto ("Mano derecha · Espada"), como lo nombra el juego
local function itemKind(id)
  local _, _, _, _, loc, sub = itemInfo(id)
  local slot = loc and loc ~= "" and _G[loc] or nil
  if type(slot) ~= "string" then slot = nil end
  if type(sub) ~= "string" or sub == "" then sub = nil end
  if slot and sub and sub ~= slot then return slot .. "  ·  " .. sub end
  return slot or sub or ""
end

-- Diario de botín: a la izquierda los jefes en orden (y los enemigos de la instancia), a la
-- derecha el elegido con sus objetos en tarjetas
local function lootEntries(mid)
  local out = {}
  local lo = QL.Loot(mid)
  if not lo then return out end
  local bosses = {}
  for _, m in ipairs(ns.Bosses.List(mid)) do
    if m.kind == "boss" and m.enc and lo.bosses and lo.bosses[m.enc] then bosses[#bosses + 1] = m end
  end
  table.sort(bosses, function(a, b) return (a.order or 999) < (b.order or 999) end)
  for _, m in ipairs(bosses) do
    local items = {}
    for _, it in ipairs(lo.bosses[m.enc]) do items[#items + 1] = { it[1], it[2], it[3] } end
    out[#out + 1] = { key = "b" .. m.enc, name = bossName(m), order = m.order, display = m.display,
      dead = ns.Bosses.IsKilled and ns.Bosses.IsKilled(m.enc), items = items }
  end
  if lo.trash and #lo.trash > 0 then
    local items = {}
    for _, it in ipairs(lo.trash) do
      local c = lo.names and lo.names[it[3]]
      local who = c and ((c[2] and c[2][ns.LOCALE]) or c[1])
      items[#items + 1] = { it[1], it[2], it[4], who and { T("ql_dropped_by", who) } or nil }
    end
    out[#out + 1] = { key = "trash", name = T("ql_trash"), trash = true, items = items }
  end
  return out
end

local BOSS_H, CARD_H, CARD_GAP = 50, 46, 4
local TRASH_ICON = "Interface\\Icons\\INV_Misc_Bag_10"
local SKULL = { "Interface\\AddOns\\DungeonMaps\\Media\\Icons", { 0.75, 1, 0.5, 0.75 } }
local RING = "talents-main-ring-c60"

-- pieza de Forever: de las hojas del addon (Data/ForeverArt.lua); si no está, el atlas del juego
local function useAtlas(t, name)
  if ns.SetForeverArt(t, name) then return true end
  if not (t and t.SetAtlas) then return false end
  if C_Texture and C_Texture.GetAtlasInfo and not C_Texture.GetAtlasInfo(name) then return false end
  return pcall(t.SetAtlas, t, name, false) and true or false
end

-- retrato redondo con aro de bronce de Forever (o un canto liso si falta el atlas)
local function medallion(parent, size)
  local m = CreateFrame("Frame", nil, parent)
  m:SetSize(size, size)
  m.back = m:CreateTexture(nil, "BACKGROUND")
  m.back:SetAllPoints()
  m.back:SetTexture(DISC)
  m.back:SetVertexColor(0.05, 0.04, 0.03, 1)
  -- tres texturas: el retrato (ya redondo), la bolsa de los enemigos recortada en círculo (la
  -- máscara se pone una vez: con máscara el cliente ya no deja tocar las coordenadas) y la calavera
  m.pic = m:CreateTexture(nil, "ARTWORK")
  m.pic:SetPoint("TOPLEFT", 1, -1); m.pic:SetPoint("BOTTOMRIGHT", -1, 1)
  m.icon = m:CreateTexture(nil, "ARTWORK")
  m.icon:SetAllPoints(m.pic)
  m.icon:SetTexture(TRASH_ICON)
  if not (m.icon.SetMask and pcall(m.icon.SetMask, m.icon, DISC)) then
    m.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
  end
  m.skull = m:CreateTexture(nil, "ARTWORK")
  m.skull:SetPoint("TOPLEFT", size * 0.14, -size * 0.14)
  m.skull:SetPoint("BOTTOMRIGHT", -size * 0.14, size * 0.14)
  m.skull:SetTexture(SKULL[1])
  m.skull:SetTexCoord(unpack(SKULL[2]))
  m.ring = m:CreateTexture(nil, "OVERLAY")
  m.ring:SetPoint("CENTER")
  if useAtlas(m.ring, RING) then
    m.ring:SetSize(size * 1.62, size * 1.62)
  else
    m.ring:SetSize(size + 4, size + 4)
    m.ring:SetTexture(DISC)
    m.ring:SetVertexColor(0.80, 0.60, 0.30, 1)
    m.ring:SetDrawLayer("BORDER")
  end
  function m:SetEntry(e)
    local has = not e.trash and e.display and e.display > 0 and SetPortraitTextureFromCreatureDisplayID
      and pcall(SetPortraitTextureFromCreatureDisplayID, self.pic, e.display) and true or false
    self.pic:SetShown(has)
    self.icon:SetShown(e.trash and true or false)
    self.skull:SetShown(not has and not e.trash)
    local dead = e.dead and true or false
    self.pic:SetDesaturated(dead); self.skull:SetDesaturated(dead)
  end
  return m
end

local function bossTip(self)
  local e = self.entry
  if not (GameTooltip and e) then return end
  GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
  GameTooltip:SetText(e.name, AMBER[1], AMBER[2], AMBER[3])
  if e.order then GameTooltip:AddLine(T("boss_n", e.order), 0.85, 0.82, 0.75) end
  GameTooltip:AddLine(T("ql_items_n", #e.items), 0.85, 0.82, 0.75)
  if e.dead then GameTooltip:AddLine(T("boss_defeated"), 0.6, 0.6, 0.6) end
  GameTooltip:Show()
  if e.display and ns.BossModel then ns.BossModel.Show(self, e.display, "boss") end
end

local function bossButton(d, i)
  local J = d.journal
  local b = J.bossBtns[i]
  if b then return b end
  local UI = ns.UI
  b = CreateFrame("Button", nil, J.bosses.child)
  b:SetHeight(BOSS_H)
  b.sel = b:CreateTexture(nil, "BACKGROUND")
  b.sel:SetAllPoints()
  if not useAtlas(b.sel, "options_list_hover-c60") then b.sel:SetColorTexture(1, 0.8, 0.4, 0.16) end
  b.hl = b:CreateTexture(nil, "HIGHLIGHT")
  b.hl:SetAllPoints()
  b.hl:SetColorTexture(1, 0.85, 0.45, 0.08)
  b.medal = medallion(b, 34)
  b.medal:SetPoint("LEFT", 12, 0)
  b.num = b:CreateFontString(nil, "OVERLAY")
  b.num:SetFont(ns.FONT_TEXT or "Fonts\\FRIZQT__.TTF", 11, "OUTLINE")
  b.num:SetPoint("BOTTOMRIGHT", b.medal, "BOTTOMRIGHT", 4, -3)
  b.num:SetTextColor(1, 0.92, 0.7)
  b.done = b:CreateTexture(nil, "OVERLAY")
  b.done:SetSize(14, 14)
  b.done:SetPoint("TOPRIGHT", b.medal, "TOPRIGHT", 4, 4)
  b.done:SetTexture(DONE)
  b.name = UI.label(b, 13, UI.INK)
  b.name:SetPoint("LEFT", b.medal, "RIGHT", 12, 0)
  b.name:SetPoint("RIGHT", -6, 0)
  b.name:SetJustifyH("LEFT")
  b.name:SetWordWrap(true)
  b:SetScript("OnEnter", bossTip)
  b:SetScript("OnLeave", function(self)
    if GameTooltip then GameTooltip:Hide() end
    if ns.BossModel then ns.BossModel.Hide(self) end
  end)
  b:SetScript("OnClick", function(self)
    if not self.entry then return end
    ns.UI.click()
    d.lootSel[d.mid] = self.entry.key
    d.journal.items.SetScroll(0)
    d.dirty = true
  end)
  J.bossBtns[i] = b
  return b
end

local function itemCard(d, i)
  local J = d.journal
  local c = J.cards[i]
  if c then return c end
  local UI = ns.UI
  c = CreateFrame("Button", nil, J.items.child)
  c:SetHeight(CARD_H)
  c:RegisterForClicks("LeftButtonUp", "RightButtonUp")
  c.bg = c:CreateTexture(nil, "BACKGROUND")
  c.bg:SetAllPoints()
  c.bg:SetColorTexture(1, 0.85, 0.5, 0.045)
  c.hl = c:CreateTexture(nil, "HIGHLIGHT")
  c.hl:SetAllPoints()
  c.hl:SetColorTexture(1, 0.85, 0.45, 0.10)
  -- casilla: canto del color de la calidad, el icono dentro
  c.edge = c:CreateTexture(nil, "BORDER")
  c.edge:SetSize(38, 38)
  c.edge:SetPoint("LEFT", 5, 0)
  c.icon = c:CreateTexture(nil, "ARTWORK")
  c.icon:SetPoint("TOPLEFT", c.edge, "TOPLEFT", 2, -2)
  c.icon:SetPoint("BOTTOMRIGHT", c.edge, "BOTTOMRIGHT", -2, 2)
  c.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
  c.pct = UI.label(c, 13, UI.INK_SOFT)
  c.pct:SetPoint("RIGHT", -10, 0)
  c.pct:SetJustifyH("RIGHT")
  c.text = UI.label(c, 14, UI.INK)
  c.text:SetPoint("TOPLEFT", c.edge, "TOPRIGHT", 10, -3)
  c.text:SetPoint("RIGHT", c.pct, "LEFT", -8, 0)
  c.text:SetJustifyH("LEFT")
  c.text:SetWordWrap(false)
  c.kind = UI.label(c, 12, UI.INK_SOFT)
  c.kind:SetPoint("BOTTOMLEFT", c.edge, "BOTTOMRIGHT", 10, 3)
  c.kind:SetPoint("RIGHT", c.pct, "LEFT", -8, 0)
  c.kind:SetJustifyH("LEFT")
  c.kind:SetWordWrap(false)
  c:SetScript("OnEnter", function(self) if self.item then itemTip(self, self.item, self.extra) end end)
  c:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)
  c:SetScript("OnClick", function(self) if self.item then itemClick(self.item) end end)
  J.cards[i] = c
  return c
end

local function paintLoot(d)
  local J = d.journal
  local entries = lootEntries(d.mid)
  J.empty:SetText(T("ql_none_loot"))
  J.empty:SetShown(#entries == 0)
  J.left:SetShown(#entries > 0)
  J.head:SetShown(#entries > 0)
  J.items.frame:SetShown(#entries > 0)
  if #entries == 0 then
    for _, b in ipairs(J.bossBtns) do b:Hide() end
    for _, c in ipairs(J.cards) do c:Hide() end
    J.bosses.SetContentHeight(0); J.items.SetContentHeight(0)
    return
  end
  local selKey, sel = d.lootSel[d.mid], nil
  for _, e in ipairs(entries) do if e.key == selKey then sel = e end end
  sel = sel or entries[1]
  d.lootSel[d.mid] = sel.key

  local bw = math.max(80, (J.bosses.frame:GetWidth() or 180) - 2)
  local y = 0
  for i, e in ipairs(entries) do
    local b = bossButton(d, i)
    b.entry = e
    b:ClearAllPoints()
    b:SetPoint("TOPLEFT", J.bosses.child, "TOPLEFT", 0, -y)
    b:SetWidth(bw)
    b.medal:SetEntry(e)
    b.num:SetText(e.order or "")
    b.done:SetShown(e.dead and true or false)
    b.name:SetText(e.name)
    local on = e == sel
    b.sel:SetShown(on)
    if on then b.name:SetTextColor(1, 0.92, 0.7) else b.name:SetTextColor(unpack(ns.UI.INK)) end
    b:SetAlpha(e.dead and not on and 0.7 or 1)
    b:Show()
    y = y + BOSS_H + 2
  end
  for i = #entries + 1, #J.bossBtns do J.bossBtns[i]:Hide() end
  J.bosses.SetContentHeight(y)

  J.head.medal:SetEntry(sel)
  J.head.name:SetText(sel.name)
  local sub = T("ql_items_n", #sel.items)
  if sel.order then sub = T("boss_n", sel.order) .. "  ·  " .. sub end
  J.head.sub:SetText(sub)

  local cw = math.max(120, (J.items.frame:GetWidth() or 300) - 2)
  y = 0
  for i, it in ipairs(sel.items) do
    local c = itemCard(d, i)
    local id, p, times = it[1], it[2], it[3]
    local name, _, quality, icon = itemInfo(id)
    local q = QUALITY[quality or 1] or QUALITY[1]
    c.item, c.extra = id, it[4]
    c:ClearAllPoints()
    c:SetPoint("TOPLEFT", J.items.child, "TOPLEFT", 0, -y)
    c:SetWidth(cw)
    c.edge:SetColorTexture(q[1] * 0.85, q[2] * 0.85, q[3] * 0.85, 1)
    c.icon:SetTexture(icon)
    c.text:SetText(name or ("… #" .. id))
    c.text:SetTextColor(q[1], q[2], q[3])
    c.kind:SetText(name and itemKind(id) or "")
    c.pct:SetText(p and pct(p) or (times and T("ql_seen", times)) or "")
    c:Show()
    y = y + CARD_H + CARD_GAP
  end
  for i = #sel.items + 1, #J.cards do J.cards[i]:Hide() end
  J.items.SetContentHeight(y)
end

---------------------------------------------------------------------------
-- Diario de misiones: tarjetas a la izquierda, la ficha en pergamino a la derecha
---------------------------------------------------------------------------
-- Todo con piezas de la interfaz de Forever (Media/ForeverQuest.tga): el pergamino de las misiones,
-- el botón rojo, las tarjetas con su brillo, el "!" y el "?", los escudos de bando, el marco de la
-- columna y la casilla de premio. Cada sitio de la ficha dice si está dentro (icono de la mazmorra:
-- cierra el panel y centra el plano en él) o fuera (botón "Mostrar en el mapa": el mapa del juego
-- en esa zona, con la marca y el punto de ruta); las previas salen con el sitio donde se cogen.
local QCARD_H, QCARD_GAP, QHEAD_H, QLEFT_W = 52, 5, 30, 246
local INK = { 0.20, 0.12, 0.05 }          -- tinta sobre el pergamino
local INK_SOFT = { 0.40, 0.29, 0.16 }
local INK_TITLE = { 0.46, 0.24, 0.02 }
local INK_LINK = { 0.52, 0.10, 0.03 }
local CREST = { "alliancesymbol", "hordesymbol" }

-- pieza de Forever o, si falta en la hoja, el respaldo que se pase
local function art(t, name, fallback)
  if ns.SetForeverArt(t, name) then return true end
  if fallback then fallback(t) end
  return false
end

local function num(v, default)
  return type(v) == "number" and v or default
end

-- alto de un texto ya puesto con su ancho (el cliente lo mide; si no, una línea)
local function textH(fs, size)
  return math.max(size + 3, num(fs.GetStringHeight and fs:GetStringHeight(), 0))
end

-- botón rojo de Forever en tres piezas: el principio, el centro que se estira y el final del
-- de la derecha; al pulsarlo, las piezas hundidas
local function redButton(parent, h)
  local b = CreateFrame("Button", nil, parent)
  b:SetHeight(h)
  local cap = math.floor(114 * h / 128 + 0.5)
  b.l = b:CreateTexture(nil, "BACKGROUND")
  b.r = b:CreateTexture(nil, "BACKGROUND")
  b.c = b:CreateTexture(nil, "BACKGROUND")
  b.l:SetPoint("TOPLEFT"); b.l:SetPoint("BOTTOMLEFT"); b.l:SetWidth(cap)
  b.r:SetPoint("TOPRIGHT"); b.r:SetPoint("BOTTOMRIGHT"); b.r:SetWidth(cap)
  b.c:SetPoint("TOPLEFT", b.l, "TOPRIGHT"); b.c:SetPoint("BOTTOMRIGHT", b.r, "BOTTOMLEFT")
  function b:Paint(down)
    local s = down and "-pressed" or ""
    if not (ns.SetForeverArt(self.l, "128-redbutton-left" .. s .. "-c60")
        and ns.SetForeverArt(self.c, "_128-redbutton-center" .. s .. "-c60")
        and ns.SetForeverArtPart(self.r, "128-redbutton-right" .. s .. "-c60", 178 / 292, 0, 1, 1)) then
      for _, t in ipairs({ self.l, self.c, self.r }) do t:SetColorTexture(0.42, 0.06, 0.03, 1) end
    end
  end
  b:Paint(false)
  b.hl = b:CreateTexture(nil, "HIGHLIGHT")
  b.hl:SetPoint("TOPLEFT", cap * 0.2, -h * 0.22)
  b.hl:SetPoint("BOTTOMRIGHT", -cap * 0.2, h * 0.22)
  b.hl:SetColorTexture(1, 0.75, 0.45, 0.14)
  b.fs = b:CreateFontString(nil, "OVERLAY")
  b.fs:SetFont(ns.FONT_TEXT, math.floor(h * 0.5 + 0.5), "")
  b.fs:SetShadowOffset(1, -1)
  b.fs:SetShadowColor(0, 0, 0, 1)
  b.fs:SetTextColor(1, 0.85, 0.55)
  local function at(dx, dy) b.fs:ClearAllPoints(); b.fs:SetPoint("CENTER", dx, dy) end
  at(0, 1)
  b:SetScript("OnMouseDown", function(self) self:Paint(true); at(1, 0) end)
  b:SetScript("OnMouseUp", function(self) self:Paint(false); at(0, 1) end)
  function b:SetLabel(text)
    self.fs:SetText(text)
    self:SetWidth(math.max(cap * 2 + 10, num(self.fs:GetStringWidth(), 60) + cap * 1.3))
  end
  return b
end
QL.RedButton = redButton

-- marco en nueve piezas (esquinas fijas, bordes y centro estirados) de una pieza de Forever
local function nineSlice(f, name, frac, px)
  if not (ns.ForeverArt and ns.ForeverArt[name]) then return false end
  local a, z = frac, 1 - frac
  local function piece(x0, y0, x1, y1, layer)
    local t = f:CreateTexture(nil, layer or "BORDER")
    ns.SetForeverArtPart(t, name, x0, y0, x1, y1)
    return t
  end
  local tl, tr = piece(0, 0, a, a), piece(z, 0, 1, a)
  local bl, br = piece(0, z, a, 1), piece(z, z, 1, 1)
  for _, t in ipairs({ tl, tr, bl, br }) do t:SetSize(px, px) end
  tl:SetPoint("TOPLEFT"); tr:SetPoint("TOPRIGHT"); bl:SetPoint("BOTTOMLEFT"); br:SetPoint("BOTTOMRIGHT")
  local t = piece(a, 0, z, a)
  t:SetPoint("TOPLEFT", tl, "TOPRIGHT"); t:SetPoint("BOTTOMRIGHT", tr, "BOTTOMLEFT")
  t = piece(a, z, z, 1)
  t:SetPoint("TOPLEFT", bl, "TOPRIGHT"); t:SetPoint("BOTTOMRIGHT", br, "BOTTOMLEFT")
  t = piece(0, a, a, z)
  t:SetPoint("TOPLEFT", tl, "BOTTOMLEFT"); t:SetPoint("BOTTOMRIGHT", bl, "TOPRIGHT")
  t = piece(z, a, 1, z)
  t:SetPoint("TOPLEFT", tr, "BOTTOMLEFT"); t:SetPoint("BOTTOMRIGHT", br, "TOPRIGHT")
  t = piece(a, a, z, z, "BACKGROUND")
  t:SetPoint("TOPLEFT", tl, "BOTTOMRIGHT"); t:SetPoint("BOTTOMRIGHT", br, "TOPLEFT")
  return true
end

-- "!" sin coger, "?" lista para entregar (gris si va a medias), marca dorada si está hecha
local function questIcon(t, id)
  local st = QL.Status(id)
  local name = (st == "done" and "questlog-icon-checkmark-yellow")
    or ((st == "ready" or st == "log") and "questturnin") or "questnormal"
  if ns.SetForeverArt(t, name) then
    t:SetDesaturated(st == "log")
  else
    local tex, coords, _, faint = statusIcon(id)
    t:SetTexture(tex)
    t:SetTexCoord(unpack(coords or { 0, 1, 0, 1 }))
    t:SetDesaturated(faint and true or false)
  end
  return st
end

local function availableFrom(q)
  local lv = (q[3] or 0) > 0 and q[3] or q[2]
  return (lv and lv > 0) and T("ql_available_from", lv) or ""
end

-- debajo del título de la tarjeta: cómo va, o desde qué nivel se puede coger
local function cardStatus(q, st)
  if st == "done" then return T("ql_done"), { 0.55, 0.85, 0.45 } end
  if st == "ready" then return T("ql_ready"), { 0.45, 0.95, 0.35 } end
  if st == "log" then return T("ql_inlog"), { 0.95, 0.82, 0.5 } end
  return availableFrom(q), nil
end

-- el escudo del bando marca las misiones exclusivas de una facción solo en las mazmorras que
-- tienen misiones exclusivas de las dos (Uldaman, Gnomeregan...); en las de un solo bando, como
-- Sima Ígnea (todas de la Horda), no se pone en ninguna. Cuentan los datos del addon, no lo
-- aprendido en el juego, que llega sin bando
local function crestOf(mid, q)
  local alliance, horde = false, false
  for _, x in ipairs(ns.QuestData and ns.QuestData[mid] or EMPTY_LIST) do
    if x[5] == "d" then
      if x[4] == 1 then alliance = true elseif x[4] == 2 then horde = true end
    end
  end
  if not (alliance and horde) then return nil end
  return (q[4] == 1 or q[4] == 2) and q[4] or nil
end

-- tarjetas de la izquierda: las de la mazmorra que son para ti; las de tu clase (y las de la clase
-- adicional), aparte, cada clase con su cabecera y el nombre de la mazmorra
local function questEntries(mid)
  local out = {}
  local shown, done = 0, 0
  local byClass, order = {}, {}
  local function card(q)
    local st = QL.Status(q[1])
    local r, g, b = levelColor((q[2] or 0) > 0 and q[2] or nil)
    if st == "done" then r, g, b = 0.6, 0.6, 0.6 end
    r, g, b = QL.Tint(q, r, g, b)
    local sub, subColor = cardStatus(q, st)
    local cfile = questClass(q)
    out[#out + 1] = { h = QCARD_H, q = q, qid = q[1], text = QL.Title(q), color = { r, g, b },
      sub = sub, subColor = subColor, inside = (q.start and q.start.i) and true or false,
      faction = crestOf(mid, q), classIcon = cfile and classCoords(cfile) or nil, tip = questTip(q) }
  end
  for _, q in ipairs(QL.Quests(mid)) do
    if q[5] == "d" and forMe(q) then
      shown = shown + 1
      if QL.Status(q[1]) == "done" then done = done + 1 end
      local cfile, _, mine = questClass(q)
      if cfile then
        if not byClass[cfile] then byClass[cfile] = { mine = mine }; order[#order + 1] = cfile end
        local t = byClass[cfile]
        t[#t + 1] = q
      else
        card(q)
      end
    end
  end
  table.sort(order, function(a, b) return byClass[a].mine and not byClass[b].mine end)
  if #order > 0 then
    local map = ns.Maps and ns.Maps[mid]
    local where = (map and ns.MapName and ns.MapName(map)) or (ns.Dungeons and ns.Dungeons[mid] and ns.Dungeons[mid].name) or ""
    for _, cfile in ipairs(order) do
      local cc = RAID_CLASS_COLORS and RAID_CLASS_COLORS[cfile]
      out[#out + 1] = { h = QHEAD_H, head = true, text = T("ql_class_section", where),
        classIcon = classCoords(cfile), right = QL.ClassName(cfile),
        rightColor = cc and { cc.r, cc.g, cc.b } or AMBER }
      for _, q in ipairs(byClass[cfile]) do card(q) end
    end
  end
  if shown == 0 then
    out[#out + 1] = { h = 90, note = true,
      text = T(ns.QuestData and ns.QuestData[mid] and "ql_none_side" or "ql_none_quests") }
  end
  return out, shown, done
end

local function questCard(d, i)
  local Q = d.qj
  local c = Q.cards[i]
  if c then return c end
  local UI = ns.UI
  c = CreateFrame("Button", nil, Q.list.child)
  c:RegisterForClicks("LeftButtonUp", "RightButtonUp")
  c.bg = c:CreateTexture(nil, "BACKGROUND")
  c.bg:SetAllPoints()
  art(c.bg, "evergreen-scenario-trackerheader", function(t) t:SetColorTexture(0.13, 0.11, 0.09, 0.92) end)
  c.glow = c:CreateTexture(nil, "BORDER")
  c.glow:SetPoint("TOPLEFT", 2, -2); c.glow:SetPoint("BOTTOMRIGHT", -2, 2)
  art(c.glow, "questlog-quest-glow-yellow", function(t) t:SetColorTexture(1, 0.8, 0.3, 0.18) end)
  c.glow:SetBlendMode("ADD")
  c.hl = c:CreateTexture(nil, "HIGHLIGHT")
  c.hl:SetPoint("TOPLEFT", 2, -2); c.hl:SetPoint("BOTTOMRIGHT", -2, 2)
  art(c.hl, "campaignheader_selectedglow", function(t) t:SetColorTexture(1, 0.85, 0.45, 0.08) end)
  c.hl:SetBlendMode("ADD")
  c.icon = c:CreateTexture(nil, "ARTWORK")
  c.icon:SetSize(30, 30)
  c.icon:SetPoint("LEFT", 6, 0)
  c.fac = c:CreateTexture(nil, "ARTWORK")
  c.fac:SetSize(22, 22)
  c.fac:SetPoint("RIGHT", -9, 0)
  c.cls = c:CreateTexture(nil, "ARTWORK")
  c.title = UI.label(c, 13, UI.INK)
  c.title:SetJustifyH("LEFT")
  c.title:SetShadowOffset(1, -1)
  c.title:SetShadowColor(0, 0, 0, 1)
  c.sub = UI.label(c, 11, UI.INK_SOFT)
  c.sub:SetJustifyH("LEFT")
  c.sub:SetWordWrap(false)
  c.sub:SetShadowOffset(1, -1)
  c.sub:SetShadowColor(0, 0, 0, 1)
  c.inside = c:CreateTexture(nil, "ARTWORK")
  c.inside:SetSize(16, 16)
  c.inside:SetPoint("LEFT", c.sub, "RIGHT", 4, 0)
  art(c.inside, "dungeon", function(t) t:SetTexture("Interface\\Minimap\\Dungeon") end)
  c.right = UI.label(c, 12, UI.INK_SOFT)
  c.right:SetJustifyH("RIGHT")
  c.right:SetShadowOffset(1, -1)
  c.right:SetShadowColor(0, 0, 0, 1)
  c.right:SetPoint("RIGHT", -6, 0)
  c:SetScript("OnEnter", function(self) if self.spec and self.spec.tip then self.spec.tip(self) end end)
  c:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)
  c:SetScript("OnClick", function(self, button)
    if self.spec and self.spec.click then self.spec.click(self, button) end
  end)
  Q.cards[i] = c
  return c
end

local function paintCard(Q, c, s, y, w)
  c.spec = s
  c:ClearAllPoints()
  c:SetPoint("TOPLEFT", Q.list.child, "TOPLEFT", 0, -y)
  c:SetSize(w, s.h)
  local quest = s.q ~= nil
  c.bg:SetShown(quest)
  c.glow:SetShown(quest and s.selected or false)
  c.hl:SetShown(quest)
  c.icon:SetShown(quest)
  c.sub:SetShown(quest)
  c.inside:SetShown(quest and s.inside or false)
  c:EnableMouse(quest)
  c.right:SetText(s.right or "")
  c.right:SetTextColor(unpack(s.rightColor or ns.UI.INK_SOFT))
  local tx = 4
  if quest then
    questIcon(c.icon, s.qid)
    tx = 42
  end
  c.cls:ClearAllPoints()
  if s.classIcon then
    local sz = s.head and 18 or 15
    c.cls:SetTexture(CLASS_TEX)
    c.cls:SetTexCoord(unpack(s.classIcon))
    c.cls:SetSize(sz, sz)
    if quest then c.cls:SetPoint("TOPLEFT", tx, -9) else c.cls:SetPoint("LEFT", tx, 0) end
    c.cls:Show()
    tx = tx + sz + 4
  else
    c.cls:Hide()
  end
  if s.faction then
    art(c.fac, CREST[s.faction], function(t) t:SetTexture(FACTION_ICON[s.faction]); t:SetTexCoord(0, 1, 0, 1) end)
    c.fac:Show()
  else
    c.fac:Hide()
  end
  local rightW = (s.faction and 34) or (s.right and (num(c.right:GetStringWidth(), 40) + 12)) or 8
  c.title:ClearAllPoints()
  c.title:SetFont(s.head and ns.FONT_TITLE or ns.FONT_TEXT, s.head and 15 or 13, "")
  c.title:SetWordWrap(s.note and true or false)
  if s.note then
    c.title:SetPoint("TOPLEFT", 6, -6)
    c.title:SetWidth(w - 12)
  elseif quest then
    c.title:SetPoint("TOPLEFT", tx, -9)
    c.title:SetWidth(math.max(20, w - tx - rightW))
  else
    c.title:SetPoint("LEFT", tx, 0)
    c.title:SetWidth(math.max(20, w - tx - rightW))
  end
  c.title:SetText(s.text or "")
  c.title:SetTextColor(unpack(s.color or (s.head and AMBER) or ns.UI.INK_SOFT))
  if quest then
    c.sub:ClearAllPoints()
    c.sub:SetPoint("BOTTOMLEFT", 42, 10)
    c.sub:SetText(s.sub or "")
    c.sub:SetTextColor(unpack(s.subColor or ns.UI.INK_SOFT))
  end
  c:Show()
end

-- objetivos del juego, si la llevas en el registro
local function logObjectives(id)
  local CQ = C_QuestLog
  local t = CQ and Call(CQ.GetQuestObjectives, id)
  local out = {}
  if type(t) == "table" then
    for _, o in ipairs(t) do
      if type(o) == "table" and type(o.text) == "string" and o.text ~= "" then out[#out + 1] = o end
    end
  end
  return out
end

-- compartir: si la llevas y vas en grupo, se la ofrece a tu grupo; si no, pone su enlace en el chat
function QL.Share(q)
  if type(q) ~= "table" then return nil end
  local id = q[1]
  local CQ = C_QuestLog
  local idx = CQ and Call(CQ.GetLogIndexForQuestID, id)
  if not idx and GetQuestLogIndexByID then idx = Call(GetQuestLogIndexByID, id) end
  local grouped = (IsInGroup and Call(IsInGroup)) or ((num(GetNumGroupMembers and Call(GetNumGroupMembers), 0)) > 0)
  if idx and idx > 0 and grouped and QuestLogPushQuest then
    if SelectQuestLogEntry then pcall(SelectQuestLogEntry, idx) end
    local pushable = Call(CQ and CQ.IsPushableQuest, id)
    if pushable == nil and GetQuestLogPushable then pushable = Call(GetQuestLogPushable) end
    if pushable ~= false and pcall(QuestLogPushQuest) then
      ns.Print(T("ql_shared", QL.Title(q)))
      return "party"
    end
  end
  local link = Call(GetQuestLink, id)
  if type(link) ~= "string" or link == "" then
    local lv = (q[2] or 0) > 0 and q[2] or -1
    link = ("|cffffff00|Hquest:%d:%d|h[%s]|h|r"):format(id, lv, QL.Title(q))
  end
  if ChatEdit_InsertLink and Call(ChatEdit_InsertLink, link) then return "link" end
  if ChatFrame_OpenChat then pcall(ChatFrame_OpenChat, link) return "link" end
  return nil
end

-- piezas de la ficha, de usar y tirar en cada repintado
local function take(Q, kind, make)
  local pool = Q.pool[kind]
  if not pool then pool = { n = 0 }; Q.pool[kind] = pool end
  pool.n = pool.n + 1
  local o = pool[pool.n]
  if not o then o = make(); pool[pool.n] = o end
  o:Show()
  return o
end

local function tipLines(owner, title, lines)
  if not GameTooltip then return end
  GameTooltip:SetOwner(owner, "ANCHOR_RIGHT")
  GameTooltip:SetText(title, 1, 0.82, 0)
  for _, l in ipairs(lines or EMPTY_LIST) do GameTooltip:AddLine(l, 0.85, 0.82, 0.75, true) end
  GameTooltip:Show()
end
local function hideTip() if GameTooltip then GameTooltip:Hide() end end

local maker = {}
function maker.text(Q) return Q.child:CreateFontString(nil, "ARTWORK") end
function maker.tex(Q) return Q.child:CreateTexture(nil, "ARTWORK") end
function maker.red(Q)
  local b = redButton(Q.child, 24)
  b:SetScript("OnEnter", function(self)
    tipLines(self, T("ql_show_map"), { T("ql_show_map_tip", self.who or "?") })
  end)
  b:SetScript("OnLeave", hideTip)
  b:SetScript("OnClick", function(self)
    ns.UI.click()
    if Q.d.onWorld then Q.d.onWorld(self.q, self.place, self.role) end
  end)
  return b
end
-- icono de la mazmorra: el sitio está dentro; al pulsarlo, el plano se centra en él
function maker.dun(Q)
  local b = CreateFrame("Button", nil, Q.child)
  b:SetSize(20, 20)
  b.tex = b:CreateTexture(nil, "ARTWORK")
  b.tex:SetAllPoints()
  art(b.tex, "dungeon", function(t) t:SetTexture("Interface\\Minimap\\Dungeon") end)
  b.hl = b:CreateTexture(nil, "HIGHLIGHT")
  b.hl:SetAllPoints()
  art(b.hl, "dungeon", function(t) t:SetTexture("Interface\\Minimap\\Dungeon") end)
  b.hl:SetBlendMode("ADD")
  b:SetScript("OnEnter", function(self) tipLines(self, T("ql_inside_title"), { T("ql_show_inside") }) end)
  b:SetScript("OnLeave", hideTip)
  b:SetScript("OnClick", function(self)
    ns.UI.click()
    if Q.d.onCenter then Q.d.onCenter(self.pt, self.q) end
  end)
  return b
end
-- previa: su icono y su nombre; al pulsarla, su ficha
function maker.link(Q)
  local b = CreateFrame("Button", nil, Q.child)
  b:SetHeight(20)
  b.icon = b:CreateTexture(nil, "ARTWORK")
  b.icon:SetSize(18, 18)
  b.icon:SetPoint("LEFT", 0, 0)
  b.fs = b:CreateFontString(nil, "ARTWORK")
  b.fs:SetFont(ns.FONT_TEXT, 12, "")
  b.fs:SetPoint("LEFT", b.icon, "RIGHT", 4, 0)
  b.fs:SetPoint("RIGHT", 0, 0)
  b.fs:SetJustifyH("LEFT")
  b.fs:SetWordWrap(false)
  b.fs:SetShadowOffset(1, -1)
  b.fs:SetShadowColor(0, 0, 0, 0.45)
  b.hl = b:CreateTexture(nil, "HIGHLIGHT")
  b.hl:SetAllPoints()
  b.hl:SetColorTexture(0.55, 0.3, 0.05, 0.12)
  b:SetScript("OnEnter", function(self) if self.tip then self.tip(self) end end)
  b:SetScript("OnLeave", hideTip)
  b:SetScript("OnClick", function(self)
    ns.UI.click()
    local d = Q.d
    d.qsel[d.mid] = self.qid
    QL.focus[d.mid] = self.qid
    Q.detail.SetScroll(0)
    QL.Refresh()
    if d.onChange then d.onChange() end
  end)
  return b
end
-- premio: casilla oscura de Forever con el icono, el canto de su calidad y el nombre
function maker.item(Q)
  local c = CreateFrame("Button", nil, Q.child)
  c:SetHeight(36)
  -- la casilla de Forever es translúcida: sobre el pergamino lleva un fondo oscuro debajo
  c.back = c:CreateTexture(nil, "BACKGROUND", nil, -1)
  c.back:SetPoint("TOPLEFT", 2, -2); c.back:SetPoint("BOTTOMRIGHT", -2, 2)
  c.back:SetColorTexture(0.07, 0.05, 0.04, 0.85)
  c.bg = c:CreateTexture(nil, "BACKGROUND")
  c.bg:SetAllPoints()
  art(c.bg, "questitemborder", function(t) t:SetColorTexture(0.1, 0.08, 0.06, 0.9) end)
  c.edge = c:CreateTexture(nil, "BORDER")
  c.edge:SetSize(28, 28)
  c.edge:SetPoint("LEFT", 4, 0)
  c.icon = c:CreateTexture(nil, "ARTWORK")
  c.icon:SetPoint("TOPLEFT", c.edge, "TOPLEFT", 1, -1)
  c.icon:SetPoint("BOTTOMRIGHT", c.edge, "BOTTOMRIGHT", -1, 1)
  c.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
  c.name = c:CreateFontString(nil, "ARTWORK")
  c.name:SetFont(ns.FONT_TEXT, 11, "")
  c.name:SetShadowOffset(1, -1)
  c.name:SetShadowColor(0, 0, 0, 1)
  c.name:SetPoint("LEFT", c.edge, "RIGHT", 6, 0)
  c.name:SetPoint("RIGHT", -4, 0)
  c.name:SetJustifyH("LEFT")
  c.hl = c:CreateTexture(nil, "HIGHLIGHT")
  c.hl:SetAllPoints()
  c.hl:SetColorTexture(1, 0.85, 0.45, 0.10)
  c:SetScript("OnEnter", function(self) itemTip(self, self.item) end)
  c:SetScript("OnLeave", hideTip)
  c:SetScript("OnClick", function(self) itemClick(self.item) end)
  return c
end

-- premios de una misión: lo aprendido en el juego (ventana del PNJ o registro, que separa los de
-- elegir de los de siempre) o los datos del addon (rewc: cuántos de la lista son de elegir; las de
-- Forever, de las listas de misiones de Wowhead Forever, con su experiencia)
local function rewardsOf(q)
  local QN = ns.QuestLearn
  local got = QN and QN.Rewards and QN.Rewards(q[1])
  local st = QL.Status(q[1])
  if not got and QN and QN.LearnFromLog and (st == "log" or st == "ready") then
    QN.LearnFromLog(q[1])
    got = QN.Rewards(q[1])
  end
  local out = { choice = {}, fixed = {} }
  if got then
    for _, id in ipairs(got.c or EMPTY_LIST) do out.choice[#out.choice + 1] = id end
    for _, id in ipairs(got.r or EMPTY_LIST) do out.fixed[#out.fixed + 1] = id end
    out.money, out.xp = got.m, got.x
  else
    for k, id in ipairs(q.rew or EMPTY_LIST) do
      if k <= (q.rewc or 0) then out.choice[#out.choice + 1] = id else out.fixed[#out.fixed + 1] = id end
    end
    out.money, out.xp = q.money, q.xp
  end
  -- uno solo de elegir es uno que se da
  if #out.choice == 1 then table.insert(out.fixed, 1, out.choice[1]); out.choice = {} end
  return out
end

-- dinero como lo pinta el juego (con sus monedas) o en texto
local function coins(c)
  local s = Call(GetCoinTextureString, c)
  if type(s) == "string" and s ~= "" then return s end
  local g, si, co = math.floor(c / 10000), math.floor(c / 100) % 100, c % 100
  local out = {}
  if g > 0 then out[#out + 1] = g .. "g" end
  if si > 0 then out[#out + 1] = si .. "s" end
  if co > 0 or #out == 0 then out[#out + 1] = co .. "c" end
  return table.concat(out, " ")
end

local function paintDetail(d, q, byID)
  local Q = d.qj
  local child = Q.child
  local W = math.max(160, num(Q.detail.frame:GetWidth(), 300) - 4)
  for _, pool in pairs(Q.pool) do pool.n = 0 end
  Q.places, Q.links = {}, {}
  Q.shown = q
  local y = 0
  local function text(s, size, color, font, x, w)
    local fs = take(Q, "text", function() return maker.text(Q) end)
    fs:SetFont(font or ns.FONT_TEXT, size, "")
    -- sombra suave: la tinta se despega del pergamino sin emborronarse
    fs:SetShadowOffset(1, -1)
    fs:SetShadowColor(0, 0, 0, 0.45)
    fs:SetTextColor(color[1], color[2], color[3])
    fs:SetJustifyH("LEFT")
    fs:SetWordWrap(true)
    fs:ClearAllPoints()
    fs:SetPoint("TOPLEFT", child, "TOPLEFT", x or 0, -y)
    fs:SetWidth(w or (W - (x or 0)))
    fs:SetText(s)
    return fs, textH(fs, size)
  end
  local function para(s, color, x)
    local _, h = text(s, 12, color or INK, nil, x)
    y = y + h + 3
  end
  local function heading(s)
    y = y + 6
    local _, h = text(s, 15, INK_TITLE, ns.FONT_TITLE)
    y = y + h + 2
  end
  local function tex(name, w, h, x, yy, fallback)
    local t = take(Q, "tex", function() return maker.tex(Q) end)
    t:SetDesaturated(false)
    t:SetVertexColor(1, 1, 1, 1)
    t:SetTexCoord(0, 1, 0, 1)
    art(t, name, fallback)
    t:SetSize(w, h)
    t:ClearAllPoints()
    t:SetPoint("TOPLEFT", child, "TOPLEFT", x, -yy)
    return t
  end
  -- un sitio: dentro (icono de la mazmorra) o fuera (zona y "Mostrar en el mapa")
  local function place(p, role, x, owner)
    x = x or 0
    if not p then para("?", INK_SOFT, x) return end
    local who = placeName(p) or "?"
    if p.kind == "item" and role == "start" and not (p.i or p.w) then
      para(T("ql_starts_item", who), INK, x)
      return
    end
    if p.i then
      local b = take(Q, "dun", function() return maker.dun(Q) end)
      b:ClearAllPoints()
      b:SetPoint("TOPLEFT", child, "TOPLEFT", x, -(y - 2))
      b.pt, b.q = p.i, owner or q
      Q.places[#Q.places + 1] = { kind = "inside", btn = b, place = p, role = role }
      local _, h = text(who .. "  ·  " .. T("ql_inside"), 12, INK, nil, x + 24)
      y = y + math.max(h, 18) + 4
    elseif p.w then
      local zone = zoneName(p.w[1])
      para(who .. (zone and ("  ·  " .. zone) or ""), INK, x)
      if p.w[2] and p.w[3] then
        local b = take(Q, "red", function() return maker.red(Q) end)
        b:SetLabel(T("ql_show_map"))
        b:ClearAllPoints()
        b:SetPoint("TOPLEFT", child, "TOPLEFT", x, -y)
        b.q, b.place, b.role, b.who, b.zone = owner or q, p, role, who, zone
        Q.places[#Q.places + 1] = { kind = "world", btn = b, place = p, role = role }
        y = y + 30
      end
    else
      para(who, INK, x)
    end
  end

  -- cabecera: título, Compartir, nivel y escudo
  local share = Q.share
  share.q = q
  share:SetLabel(T("ql_share"))
  share:ClearAllPoints()
  share:SetPoint("TOPRIGHT", child, "TOPRIGHT", -2, 0)
  share:Show()
  local _, h = text(QL.Title(q), 19, INK_TITLE, ns.FONT_TITLE, 0, W - num(share:GetWidth(), 90) - 10)
  y = y + math.max(h, 24) + 2
  local fs
  fs, h = text(availableFrom(q), 12, INK_SOFT)
  local crest = crestOf(d.mid, q)
  if crest then
    tex(CREST[crest], 20, 20, num(fs:GetStringWidth(), 140) + 8, y - 4,
      function(t) t:SetTexture(FACTION_ICON[crest]) end)
  end
  y = y + math.max(h, 16) + 2
  local st = QL.Status(q[1])
  if st == "done" then para(T("ql_done"), { 0.12, 0.42, 0.08 })
  elseif st == "ready" then para(T("ql_ready"), { 0.10, 0.46, 0.05 })
  elseif st == "log" then para(T("ql_inlog"), { 0.52, 0.32, 0.04 }) end
  local cfile, cname = questClass(q)
  if cfile then
    tex(nil, 14, 14, 0, y, function(t) t:SetTexture(CLASS_TEX); t:SetTexCoord(unpack(classCoords(cfile))) end)
    local _, hh = text(T("ql_class_quest", cname or "?"), 12, INK_SOFT, nil, 18)
    y = y + hh + 3
  end
  if QL.IsForever(q) then para(T("ql_forever"), { 0.08, 0.28, 0.58 }) end
  if q.learned then para(T("ql_learned"), INK_SOFT) end
  tex("questlog-frame-devider", math.min(W, 186), 15, math.floor((W - math.min(W, 186)) / 2), y + 2,
    function(t) t:SetColorTexture(0.45, 0.3, 0.12, 0.5); t:SetHeight(1) end)
  y = y + 20

  -- objetivo: el del registro si la llevas; si no, los sitios marcados en el plano
  local objs = logObjectives(q[1])
  if #objs > 0 or (q.obj and #q.obj > 0) then
    heading(T("ql_objective"))
    for _, o in ipairs(objs) do para("·  " .. o.text, o.finished and INK_SOFT or INK) end
    if q.obj and #q.obj > 0 then
      local b = take(Q, "dun", function() return maker.dun(Q) end)
      b:ClearAllPoints()
      b:SetPoint("TOPLEFT", child, "TOPLEFT", 0, -(y - 2))
      b.pt, b.q = q.obj[1], q
      Q.places[#Q.places + 1] = { kind = "inside", btn = b, obj = true }
      local _, hh = text(T("ql_obj_marked", #q.obj), 12, INK, nil, 24)
      y = y + math.max(hh, 18) + 4
    end
  end
  -- antes hay que hacer: las previas, cada una con el sitio donde se coge
  local pre = chain(byID, q)
  if #pre > 0 then
    heading(T("ql_requires"))
    for _, p in ipairs(pre) do
      local l = take(Q, "link", function() return maker.link(Q) end)
      l:ClearAllPoints()
      l:SetPoint("TOPLEFT", child, "TOPLEFT", 0, -y)
      l:SetWidth(W)
      local pst = questIcon(l.icon, p[1])
      l.fs:SetText(QL.Title(p))
      if pst == "done" then l.fs:SetTextColor(unpack(INK_SOFT)) else l.fs:SetTextColor(unpack(INK_LINK)) end
      l.qid, l.tip = p[1], questTip(p)
      Q.links[#Q.links + 1] = l
      y = y + 22
      if pst ~= "done" then place(p.start, "start", 22, p) end
    end
  end
  heading(T("ql_starts_at"))
  place(q.start, "start")
  heading(T("ql_turn_in"))
  place(q.finish, "finish")
  -- premios, como en la ventana del PNJ: los de elegir uno y los que se dan siempre, de dos en dos,
  -- con el dinero y la experiencia
  local rw = rewardsOf(q)
  rw = { choice = knownItems(rw.choice), fixed = knownItems(rw.fixed), money = rw.money, xp = rw.xp }
  local function grid(list)
    local cw = math.floor((W - 6) / 2)
    for k, id in ipairs(list) do
      local c = take(Q, "item", function() return maker.item(Q) end)
      local col = (k - 1) % 2
      if col == 0 and k > 1 then y = y + 40 end
      c:ClearAllPoints()
      c:SetPoint("TOPLEFT", child, "TOPLEFT", col * (cw + 6), -y)
      c:SetWidth(cw)
      local name, _, quality, icon = itemInfo(id)
      local qc = QUALITY[quality or 1] or QUALITY[1]
      c.item = id
      c.icon:SetTexture(icon)
      c.edge:SetColorTexture(qc[1] * 0.85, qc[2] * 0.85, qc[3] * 0.85, 1)
      c.name:SetText(name or ("… #" .. id))
      c.name:SetTextColor(qc[1], qc[2], qc[3])
    end
    if #list > 0 then y = y + 40 end
  end
  if #rw.choice > 0 then
    heading(T("ql_choose_reward"))
    grid(rw.choice)
  end
  if #rw.fixed > 0 or rw.money or rw.xp then
    heading(T(#rw.choice > 0 and "ql_also_receive" or "ql_you_receive"))
    grid(rw.fixed)
    local extra = {}
    if rw.money then extra[#extra + 1] = coins(rw.money) end
    if rw.xp then extra[#extra + 1] = T("ql_xp", rw.xp) end
    if #extra > 0 then para(table.concat(extra, "    "), INK) end
  end
  if #rw.choice == 0 and #rw.fixed == 0 and not (rw.money or rw.xp) and (QL.IsForever(q) or q.learned) then
    heading(T("ql_rewards_head"))
    para(T("ql_rewards_unknown"), INK_SOFT)
  end
  for _, pool in pairs(Q.pool) do
    for i = pool.n + 1, #pool do pool[i]:Hide() end
  end
  Q.detail.SetContentHeight(y + 12)
end

local function paintQuests(d)
  local Q = d.qj
  local mid = d.mid
  local entries, shown, done = questEntries(mid)
  local byID = {}
  for _, q in ipairs(QL.Quests(mid)) do byID[q[1]] = q end
  -- la ficha: la elegida (o la marcada en el mapa); si no hay, la primera de la lista
  local sel = byID[d.qsel[mid] or QL.focus[mid] or 0]
  if sel and not forMe(sel) then sel = nil end
  if not sel then
    for _, s in ipairs(entries) do if s.q then sel = s.q break end end
  end
  d.qsel[mid] = sel and sel[1] or nil
  local w = math.max(100, num(Q.list.frame:GetWidth(), QLEFT_W - 22) - 2)
  local y = 0
  for i, s in ipairs(entries) do
    if s.q then
      local q = s.q
      s.selected = sel and q[1] == sel[1]
      s.click = function(_, button)
        if button == "RightButton" then return end
        ns.UI.click()
        if d.qsel[mid] == q[1] and QL.focus[mid] == q[1] then
          -- otra vez la misma: deja de marcarse en los mapas (la ficha sigue)
          QL.focus[mid] = nil
          if ns.QuestPin then ns.QuestPin.Clear(q[1]) end
        else
          d.qsel[mid] = q[1]
          QL.focus[mid] = q[1]
          Q.detail.SetScroll(0)
        end
        QL.Refresh()
        if d.onChange then d.onChange() end
      end
    end
    paintCard(Q, questCard(d, i), s, y, w)
    y = y + s.h + (s.q and QCARD_GAP or 2)
  end
  for i = #entries + 1, #Q.cards do Q.cards[i]:Hide() end
  Q.list.SetContentHeight(y + 4)
  Q.paper:SetShown(sel ~= nil)
  if sel then paintDetail(d, sel, byID) else Q.share:Hide() end
  d.title:SetText(shown > 0 and (T("ql_quests") .. "  |  " .. done .. "/" .. shown) or T("ql_quests"))
end
QL._paintQuests = paintQuests

-- ancho del panel según lo que enseña, sin pasar del área del mapa
local function fitWidth(d)
  local want = WIDTH[d.mode or "quests"] or WIDTH.quests
  local pw = d:GetParent() and d:GetParent():GetWidth() or 0
  if pw and pw > 0 then
    want = math.min(want, pw)
  end
  want = math.max(300, want)
  if math.abs((d:GetWidth() or 0) - want) > 0.5 then d:SetWidth(want) end
end

local function paint(d)
  d.dirty = false
  if not (d.mid and d.mode and d:IsShown()) then return end
  fitWidth(d)
  local loot = d.mode == "loot"
  d.qj:SetShown(not loot)
  d.journal:SetShown(loot)
  if loot then
    paintLoot(d)
    d.title:SetText(T("ql_loot"))
  else
    paintQuests(d)
  end
  d.foot:SetText(loot and T("ql_foot_loot") or T("ql_foot_quests"))
end

-- parent: el área del mapa; scroll: fábrica de paneles con desplazamiento (la del atlas)
function QL.AttachDrawer(parent, scroll, level)
  local UI = ns.UI
  local d = CreateFrame("Frame", nil, parent)
  d:SetPoint("TOPRIGHT", parent, "TOPRIGHT", 0, 0)
  d:SetPoint("BOTTOMRIGHT", parent, "BOTTOMRIGHT", 0, 0)
  d:SetWidth(WIDTH.quests)
  d:SetFrameLevel(level)
  d:EnableMouse(true)
  d:EnableMouseWheel(true)
  d:SetScript("OnMouseWheel", function() end)
  -- fondo oscuro que se funde hacia el mapa por la izquierda
  local bg = d:CreateTexture(nil, "BACKGROUND")
  bg:SetPoint("TOPLEFT", 24, 0); bg:SetPoint("BOTTOMRIGHT")
  bg:SetColorTexture(0.035, 0.03, 0.028, 0.94)
  local fade = d:CreateTexture(nil, "BACKGROUND")
  fade:SetPoint("TOPLEFT"); fade:SetPoint("BOTTOMRIGHT", bg, "BOTTOMLEFT")
  fade:SetColorTexture(1, 1, 1, 1)
  if not (fade.SetGradient and CreateColor and pcall(fade.SetGradient, fade, "HORIZONTAL",
      CreateColor(0.035, 0.03, 0.028, 0), CreateColor(0.035, 0.03, 0.028, 0.94))) then
    fade:SetColorTexture(0.035, 0.03, 0.028, 0.5)
  end
  local line = d:CreateTexture(nil, "BORDER")
  line:SetWidth(1)
  line:SetPoint("TOPLEFT", bg, "TOPLEFT"); line:SetPoint("BOTTOMLEFT", bg, "BOTTOMLEFT")
  line:SetColorTexture(0.54, 0.42, 0.18, 0.55)
  d.title = UI.label(d, 17, UI.AMBER, ns.FONT_TITLE)
  d.title:SetPoint("TOPLEFT", bg, "TOPLEFT", 14, -10)
  d.foot = UI.label(d, 11, UI.INK_SOFT)
  d.foot:SetPoint("BOTTOMLEFT", bg, "BOTTOMLEFT", 14, 8)
  d.foot:SetPoint("BOTTOMRIGHT", bg, "BOTTOMRIGHT", -14, 8)
  d.foot:SetWordWrap(true)
  d.foot:SetAlpha(0.8)
  -- diario de misiones: columna de tarjetas en el marco de Forever y la ficha en su pergamino
  local Q = CreateFrame("Frame", nil, d)
  Q:SetPoint("TOPLEFT", bg, "TOPLEFT", 10, -38)
  Q:SetPoint("BOTTOMRIGHT", bg, "BOTTOMRIGHT", -10, 40)
  Q.d, Q.cards, Q.pool, Q.places, Q.links = d, {}, {}, {}, {}
  Q.left = CreateFrame("Frame", nil, Q)
  Q.left:SetPoint("TOPLEFT"); Q.left:SetPoint("BOTTOMLEFT")
  Q.left:SetWidth(QLEFT_W)
  if not nineSlice(Q.left, "questlog-frame", 0.16, 26) then
    local t = Q.left:CreateTexture(nil, "BACKGROUND")
    t:SetAllPoints()
    t:SetColorTexture(0, 0, 0, 0.3)
  end
  Q.list = scroll(Q.left)
  Q.list.frame:SetPoint("TOPLEFT", 9, -9)
  Q.list.frame:SetPoint("BOTTOMRIGHT", -17, 9)
  Q.paper = CreateFrame("Frame", nil, Q)
  Q.paper:SetPoint("TOPLEFT", Q.left, "TOPRIGHT", 10, 0)
  Q.paper:SetPoint("BOTTOMRIGHT")
  local pbg = Q.paper:CreateTexture(nil, "BACKGROUND")
  pbg:SetAllPoints()
  art(pbg, "questbg-parchment", function(t) t:SetTexture("Interface\\AddOns\\DungeonMaps\\Media\\QuestParchment") end)
  Q.detail = scroll(Q.paper)
  Q.detail.frame:SetPoint("TOPLEFT", 22, -20)
  Q.detail.frame:SetPoint("BOTTOMRIGHT", -26, 18)
  Q.child = Q.detail.child
  Q.share = redButton(Q.child, 24)
  Q.share:SetScript("OnEnter", function(self) tipLines(self, T("ql_share"), { T("ql_share_tip") }) end)
  Q.share:SetScript("OnLeave", hideTip)
  Q.share:SetScript("OnClick", function(self) ns.UI.click(); QL.Share(self.q) end)
  d.qj = Q
  d.qsel = {}

  -- diario de botín: columna de jefes y, a su derecha, el elegido con sus objetos
  local J = CreateFrame("Frame", nil, d)
  J:SetPoint("TOPLEFT", bg, "TOPLEFT", 10, -38)
  J:SetPoint("BOTTOMRIGHT", bg, "BOTTOMRIGHT", -10, 40)
  J.bossBtns, J.cards = {}, {}
  J.left = CreateFrame("Frame", nil, J)
  J.left:SetPoint("TOPLEFT"); J.left:SetPoint("BOTTOMLEFT")
  J.left:SetWidth(210)
  local lbg = J.left:CreateTexture(nil, "BACKGROUND")
  lbg:SetAllPoints()
  if useAtlas(lbg, "heavybronze-frame-background-c60") then
    lbg:SetVertexColor(0.55, 0.5, 0.45, 0.9)
  else
    lbg:SetColorTexture(0, 0, 0, 0.3)
  end
  local div = J.left:CreateTexture(nil, "BORDER")
  div:SetWidth(2)
  div:SetPoint("TOPLEFT", J.left, "TOPRIGHT", 0, 0); div:SetPoint("BOTTOMLEFT", J.left, "BOTTOMRIGHT", 0, 0)
  div:SetColorTexture(0.54, 0.42, 0.18, 0.7)
  J.bosses = scroll(J.left)
  J.bosses.frame:SetPoint("TOPLEFT", 4, -6)
  J.bosses.frame:SetPoint("BOTTOMRIGHT", -12, 6)

  J.head = CreateFrame("Frame", nil, J)
  J.head:SetPoint("TOPLEFT", J.left, "TOPRIGHT", 18, 0)
  J.head:SetPoint("RIGHT", J, "RIGHT", 0, 0)
  J.head:SetHeight(74)
  J.head.medal = medallion(J.head, 54)
  J.head.medal:SetPoint("LEFT", 12, 0)
  J.head.name = UI.label(J.head, 19, UI.AMBER, ns.FONT_TITLE)
  J.head.name:SetPoint("BOTTOMLEFT", J.head.medal, "RIGHT", 16, 2)
  J.head.name:SetPoint("RIGHT", J.head, "RIGHT", -8, 0)
  J.head.name:SetJustifyH("LEFT")
  J.head.name:SetWordWrap(false)
  J.head.sub = UI.label(J.head, 12, UI.INK_SOFT)
  J.head.sub:SetPoint("TOPLEFT", J.head.medal, "RIGHT", 16, -4)
  local rule = J.head:CreateTexture(nil, "ARTWORK")
  rule:SetHeight(2)
  rule:SetPoint("BOTTOMLEFT", 0, 0); rule:SetPoint("BOTTOMRIGHT", 0, 0)
  if not useAtlas(rule, "common-framedivider-c60") then rule:SetColorTexture(0.54, 0.42, 0.18, 0.6) end
  J.head.medal:EnableMouse(true)
  J.head.medal:SetScript("OnEnter", function(self)
    local e
    for _, b in ipairs(J.bossBtns) do if b:IsShown() and b.sel:IsShown() then e = b.entry end end
    if e and e.display and ns.BossModel then ns.BossModel.Show(self, e.display, "boss") end
  end)
  J.head.medal:SetScript("OnLeave", function(self) if ns.BossModel then ns.BossModel.Hide(self) end end)

  J.items = scroll(J)
  J.items.frame:SetPoint("TOPLEFT", J.head, "BOTTOMLEFT", 0, -10)
  J.items.frame:SetPoint("BOTTOMRIGHT", J, "BOTTOMRIGHT", -12, 0)
  J.empty = UI.label(J, 13, UI.INK_SOFT)
  J.empty:SetPoint("TOPLEFT", 6, -6); J.empty:SetPoint("RIGHT", -6, 0)
  J.empty:SetJustifyH("LEFT")
  J.empty:SetWordWrap(true)
  J:Hide()
  d.journal = J
  d.lootSel = {}

  d:SetScript("OnUpdate", function(self) if self.dirty then paint(self) end end)
  d:SetScript("OnShow", function(self) self.dirty = true end)
  d:Hide()
  drawers[#drawers + 1] = d

  function d:SetMap(mid)
    if self.mid ~= mid then
      self.mid = mid
      Q.list.SetScroll(0); Q.detail.SetScroll(0); J.bosses.SetScroll(0); J.items.SetScroll(0)
      self.dirty = true
    end
  end
  -- "quests", "loot" o nil (cerrado)
  function d:SetMode(mode)
    if self.mode ~= mode then Q.list.SetScroll(0) end
    self.mode = mode
    if mode then fitWidth(self) end
    self:SetShown(mode ~= nil)
    self.dirty = true
  end
  return d
end

function QL.Refresh()
  wipe(merged)
  if ns.QuestTracker then ns.QuestTracker.Refresh() end
  for _, d in ipairs(drawers) do d.dirty = true end
end

---------------------------------------------------------------------------
-- Eventos
---------------------------------------------------------------------------
local ev = CreateFrame("Frame")
for _, e in ipairs({ "PLAYER_LOGIN", "QUEST_LOG_UPDATE", "QUEST_TURNED_IN", "QUEST_ACCEPTED",
  "GET_ITEM_INFO_RECEIVED", "QUEST_DATA_LOAD_RESULT", "PLAYER_LEVEL_UP" }) do
  pcall(ev.RegisterEvent, ev, e)
end
ev:SetScript("OnEvent", function(_, event, a, b)
  -- la misión elegida deja de marcarse al cogerla (desde ahí la marca el registro) o al entregarla
  if (event == "QUEST_ACCEPTED" or event == "QUEST_TURNED_IN") and (a or b) then
    for mid, qid in pairs(QL.focus) do
      if qid == a or (event == "QUEST_ACCEPTED" and qid == b) then QL.focus[mid] = nil end
    end
    if ns.QuestPin then
      ns.QuestPin.Clear(a)
      if event == "QUEST_ACCEPTED" and b then ns.QuestPin.Clear(b) end
    end
    if ns.Atlas and ns.Atlas.Redraw then ns.Atlas.Redraw() end
  end
  if event == "PLAYER_LOGIN" or event == "QUEST_LOG_UPDATE" or event == "QUEST_TURNED_IN"
    or event == "QUEST_ACCEPTED" then
    refreshLog()
    if event ~= "QUEST_LOG_UPDATE" then wipe(doneSet) end
  end
  if event == "QUEST_TURNED_IN" and a then doneSet[a] = true end
  if event == "GET_ITEM_INFO_RECEIVED" and a and b == false then itemGone[a] = true end
  QL.Refresh()
end)

-- para pruebas
QL._pools = pools
QL._refreshLog = refreshLog
QL._paint = paint
