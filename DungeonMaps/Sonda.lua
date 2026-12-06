-- Dungeon Maps · Sonda (/dmaps sonda)
--
-- Herramienta de pruebas: durante 40 s apunta cinco veces por segundo todo lo que el juego deja
-- leer y que podría decir hacia dónde te mueves dentro de una mazmorra: dónde queda el ping que
-- hagas tú en el minimapa (el addon no puede hacerlo), dónde salen en pantalla las barras de
-- nombre, las teclas de andar y girar, la cámara...
-- Se guarda en DungeonMapsDB.sonda; con un /reload queda en el disco para estudiarlo.

local _, ns = ...
local S = {}
ns.Sonda = S

local DUR, EVERY = 40, 0.2
local running, t0, acc, out
local keys = {}

-- un valor cualquiera en pocas letras: - nada, s secreto, x error
local function v(x)
  if x == nil then return "-" end
  if ns.IsSecret(x) then return "s" end
  local t = type(x)
  if t == "number" then
    if x == math.floor(x) and math.abs(x) < 1e6 then return tostring(x) end
    return ("%.3f"):format(x)
  end
  if t == "boolean" then return x and "1" or "0" end
  if t == "string" then return x end
  return t
end
local function try(fn, ...)
  if type(fn) ~= "function" then return "x" end
  local r = { pcall(fn, ...) }
  if not r[1] then return "x" end
  local s = {}
  for i = 2, math.max(2, #r) do s[#s + 1] = v(r[i]) end
  return table.concat(s, "/")
end
local function method(obj, name, ...)
  if not obj then return "x" end
  local ok, f = pcall(function() return obj[name] end)
  if not ok or type(f) ~= "function" then return "x" end
  return try(f, obj, ...)
end

local function add(line)
  if out and #out.lines < 2000 then out.lines[#out.lines + 1] = line end
end

-- las teclas de andar y girar (solo se miran, no se tocan)
local HOOKS = {
  "MoveForwardStart", "MoveForwardStop", "MoveBackwardStart", "MoveBackwardStop",
  "TurnLeftStart", "TurnLeftStop", "TurnRightStart", "TurnRightStop",
  "StrafeLeftStart", "StrafeLeftStop", "StrafeRightStart", "StrafeRightStop",
  "TurnOrActionStart", "TurnOrActionStop", "CameraOrSelectOrMoveStart", "CameraOrSelectOrMoveStop",
  "ToggleAutoRun", "MoveAndSteerStart", "MoveAndSteerStop", "JumpOrAscendStart",
}
local hooked = false
local function hookKeys()
  if hooked or not hooksecurefunc then return end
  hooked = true
  for _, name in ipairs(HOOKS) do
    if type(_G[name]) == "function" then
      pcall(hooksecurefunc, name, function()
        if running then add(("K;%.2f;%s"):format(GetTime() - t0, name)) end
      end)
    end
  end
end

-- barras de nombre: dónde salen en pantalla y a qué franja de yardas
local RING = { 8149, 10645, 835, 18904 }   -- 5, 20, 30, 35 yd
local function plates()
  local s = {}
  local list = (C_NamePlate and C_NamePlate.GetNamePlates) and select(2, pcall(C_NamePlate.GetNamePlates)) or nil
  if type(list) ~= "table" then return "x" end
  for i = 1, math.min(#list, 6) do
    local p = list[i]
    local u = "nameplate" .. i
    local r = ""
    for _, it in ipairs(RING) do r = r .. try(C_Item and C_Item.IsItemInRange, it, u) end
    s[#s + 1] = method(p, "GetCenter") .. "@" .. method(p, "GetEffectiveScale") .. "^" .. method(p, "IsShown")
      .. "#" .. r .. "b" .. try(C_NamePlate.IsNamePlateUnitBehindCamera, u) .. "u" .. try(UnitExists, u)
  end
  return #list .. ":" .. table.concat(s, ",")
end

local function sample()
  local t = GetTime() - t0
  local nav = C_Navigation and select(2, pcall(C_Navigation.GetFrame)) or nil
  add(table.concat({
    ("%.2f"):format(t),
    try(GetUnitSpeed, "player"),
    try(IsMouselooking),
    try(IsMouseButtonDown, "RightButton") .. try(IsMouseButtonDown, "LeftButton"),
    try(GetCursorPosition),
    method(Minimap, "GetPingPosition"),
    method(Minimap, "GetZoom"),
    try(C_Minimap and C_Minimap.GetViewRadius),
    try(GetCameraZoom),
    try(GetPlayerFacing),
    try(C_Map and C_Map.GetBestMapForUnit, "player"),
    try(IsSwimming) .. try(IsFalling) .. try(IsIndoors) .. try(UnitAffectingCombat, "player"),
    method(nav, "IsShown") .. method(nav, "GetCenter"),
    plates(),
  }, ";"))
end

local driver = CreateFrame("Frame")
driver:Hide()
driver:SetScript("OnUpdate", function(_, el)
  if not running then return end
  acc = acc + (el or 0)
  if acc < EVERY then return end
  acc = 0
  pcall(sample)
  if GetTime() - t0 >= DUR then
    running = false
    driver:Hide()
    add(("FIN;%.2f"):format(GetTime() - t0))
    ns.Print("sonda lista (%d líneas): haz /reload para guardarla", #out.lines)
  end
end)

local ev = CreateFrame("Frame")
pcall(ev.RegisterEvent, ev, "MINIMAP_PING")
ev:SetScript("OnEvent", function(_, e, ...)
  if not running then return end
  local a = {}
  for i = 1, select("#", ...) do a[#a + 1] = v((select(i, ...))) end
  add(("E;%.2f;%s;%s"):format(GetTime() - t0, e, table.concat(a, "/")))
end)

function S.Start()
  hookKeys()
  t0, acc = GetTime(), 0
  out = { t0 = t0, lines = {} }
  ns.db.sonda = out
  local w, h = 0, 0
  if GetPhysicalScreenSize then w, h = GetPhysicalScreenSize() end
  -- una vez: lo que se sabe que no da nada, para comprobarlo, y los tamaños de pantalla y minimapa
  add(table.concat({
    "I",
    "map=" .. try(C_Map and C_Map.GetBestMapForUnit, "player"),
    "inst=" .. try(GetInstanceInfo),
    "upos=" .. try(UnitPosition, "player"),
    "ud2=" .. try(UnitDistanceSquared, "target"),
    "cup=" .. try(ClosestUnitPosition, 11318),
    "mmpos=" .. try(C_Map and C_Map.GetPlayerMapPosition, (C_Map and C_Map.GetBestMapForUnit and C_Map.GetBestMapForUnit("player")) or 0, "player"),
    "nav=" .. try(C_Navigation and C_Navigation.GetDistance),
    "rot=" .. try(C_CVar and C_CVar.GetCVar, "rotateMinimap"),
    "mm=" .. method(Minimap, "GetWidth") .. "x" .. method(Minimap, "GetHeight") .. "@" .. method(Minimap, "GetEffectiveScale"),
    "zl=" .. method(Minimap, "GetZoomLevels"),
    "scr=" .. v(w) .. "x" .. v(h) .. "/" .. try(GetScreenWidth) .. "x" .. try(GetScreenHeight) .. "@" .. method(UIParent, "GetEffectiveScale"),
    "fov=" .. try(C_CVar and C_CVar.GetCVar, "cameraFov"),
    "np=" .. try(C_CVar and C_CVar.GetCVar, "nameplateMaxDistance"),
  }, ";"))
  running = true
  driver:Show()
  ns.Print("sonda: 40 s. Haz clic en el centro del minimapa, anda, gira con teclas y con el ratón, y deja enemigos a la vista.")
end

---------------------------------------------------------------------------
-- Sonda brújula (/dmaps sonda brujula): sigue por turnos unos puntos de vuelo de posición conocida
-- y apunta veinte veces por segundo dónde sale en pantalla el marcador de navegación. Si el
-- marcador señala hacia ellos, da hacia dónde mira la cámara (y con varios, dónde estás).
---------------------------------------------------------------------------
local C_DUR, C_EVERY, C_HOLD = 60, 0.05, 1.5
local PIN = (Enum and Enum.SuperTrackingMapPinType and Enum.SuperTrackingMapPinType.TaxiNode) or 2
local cRun, cT0, cAcc, cList, cIdx, cSwitch = false, 0, 0, {}, 0, 0

local function pickAnchors()
  local _, map = ns.CurrentInstance()
  local cx, cy = 0, 0
  if map and map.bounds then
    local b = map.bounds
    cx, cy = ns.ScreenToWorld((b[1] + b[3]) / 2, (b[2] + b[4]) / 2)
  end
  local all = {}
  for _, n in ipairs(ns.Anchors or {}) do
    local d = math.sqrt((n[2] - cx) ^ 2 + (n[3] - cy) ^ 2)
    all[#all + 1] = { id = n[1], x = n[2], y = n[3], z = n[4], d = d, ang = math.atan2(n[3] - cy, n[2] - cx) }
  end
  table.sort(all, function(a, b) return a.d < b.d end)
  -- los cuatro más cercanos y cuatro repartidos en ángulo
  local out, used = {}, {}
  for i = 1, math.min(4, #all) do out[#out + 1] = all[i]; used[all[i]] = true end
  for k = 0, 3 do
    local target, best, bd = -math.pi + (k + 0.5) * math.pi / 2
    for _, a in ipairs(all) do
      if not used[a] then
        local d = math.abs(((a.ang - target + math.pi) % (2 * math.pi)) - math.pi)
        if not bd or d < bd then best, bd = a, d end
      end
    end
    if best then out[#out + 1] = best; used[best] = true end
  end
  return out, cx, cy
end

local cDriver = CreateFrame("Frame")
cDriver:Hide()
cDriver:SetScript("OnUpdate", function(_, el)
  if not cRun then return end
  cAcc = cAcc + (el or 0)
  if cAcc < C_EVERY then return end
  cAcc = 0
  local now = GetTime()
  if now - cSwitch >= C_HOLD then
    cIdx = cIdx % #cList + 1
    cSwitch = now
    local ok = pcall(C_SuperTrack.SetSuperTrackedMapPin, PIN, cList[cIdx].id)
    add(("A;%.2f;%d;%s"):format(now - cT0, cList[cIdx].id, ok and "1" or "0"))
  end
  local nav = C_Navigation and select(2, pcall(C_Navigation.GetFrame)) or nil
  local N = C_Navigation or {}
  local stf = SuperTrackedFrame
  add(table.concat({
    ("%.2f"):format(now - cT0),
    tostring(cList[cIdx].id),
    method(nav, "IsShown"), method(nav, "GetCenter"),
    try(N.WasClampedToScreen), try(N.HasValidScreenPosition), try(N.GetTargetState),
    try(IsMouselooking), try(GetUnitSpeed, "player"),
    stf and stf.Arrow and method(stf.Arrow, "GetRotation") or "x",
    stf and method(stf, "IsShown") or "x",
  }, ";"))
  if now - cT0 >= C_DUR then
    cRun = false
    cDriver:Hide()
    add(("FIN;%.2f"):format(now - cT0))
    running = false
    ns.Print("sonda brújula lista (%d líneas): haz /reload para guardarla", #out.lines)
  end
end)

function S.StartCompass()
  if not (C_SuperTrack and C_SuperTrack.SetSuperTrackedMapPin and C_Navigation and C_Navigation.GetFrame) then
    ns.Print("sonda brújula: este cliente no tiene navegación")
    return
  end
  if ns.Locator and ns.Locator.Stop then pcall(ns.Locator.Stop) end
  hookKeys()
  local cx, cy
  cList, cx, cy = pickAnchors()
  if #cList == 0 then ns.Print("sonda brújula: sin puntos de vuelo"); return end
  cT0, cAcc, cIdx, cSwitch = GetTime(), 0, 0, -100
  out = { t0 = cT0, lines = {}, kind = "brujula" }
  ns.db.sonda = out
  local id = ns.CurrentInstance()
  add(("I;inst=%s;c=%.1f,%.1f;scr=%sx%s;fov=%s;zoom=%s"):format(tostring(id), cx, cy, try(GetScreenWidth),
    try(GetScreenHeight), try(C_CVar and C_CVar.GetCVar, "cameraFov"), try(GetCameraZoom)))
  for _, a in ipairs(cList) do add(("N;%d;%.2f;%.2f;%.2f"):format(a.id, a.x, a.y, a.z)) end
  running = true          -- las teclas también se apuntan
  t0 = cT0
  cRun = true
  cDriver:Show()
  ns.Print("sonda brújula: 60 s. Quieto 10 s; luego gira despacio una vuelta entera con el botón derecho; luego anda recto y gira.")
end
