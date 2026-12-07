-- Dungeon Maps · arranque, eventos y comandos

local ADDON, ns = ...
local Call, T = ns.Call, ns.T

local DEFAULTS = {
  minimap = true,      -- capa en el minimapa
  miniAlpha = 0.9,
  miniLabel = false,   -- texto de precisión sobre el minimapa
  floors = "mine",     -- "mine" o "all"
  trail = true,
  portals = true,
  worldMap = true,     -- mapa de la instancia dentro del mapa del mundo (tecla M)
  locate = true,
  allies = true,       -- ver a los aliados que usan Dungeon Maps
  shareMe = true,      -- compartir mi posición con el grupo
  bosses = true,       -- bosses en los mapas (interruptor general de bosses, raros y patrullas)
  rares = true,        -- raros
  patrols = true,      -- rutas de patrulla
  route = true,        -- la ruta de la mazmorra, de la entrada a cada jefe (Camino.lua)
  bossModel = true,    -- modelo 3D ampliado al pasar el ratón por un boss o raro
  questMarks = true,   -- marcas de las misiones que llevas en los mapas
  giverMarks = true,   -- marcadores de banda sobre quien da la misión elegida y los de al lado
  exteriorAlpha = 0.35, -- opacidad de lo que rodea a la instancia (1 = sin atenuar)
  zoneBorders = true,  -- bordes y nombres de las subzonas
  shareBosses = true,  -- compartir las posiciones de jefes aprendidas en mazmorras de Forever
  collector = false,   -- pedir a los demás las posiciones que me faltan (recolector)
  language = "auto",   -- idioma del addon ("auto" = el del juego)
  windowScale = 1,     -- tamaño de la ventana de opciones (50-150 %)
  atlas3d = false,     -- atlas en 3D (maqueta)
  atlasSort = "level", -- orden del atlas: "level" (por nivel de entrada) o "name" (alfabético)
  arrowStyle = "wow",   -- flecha del jugador: wow, wowhd, wowclass, dmaps, class, gold
  arrowScale = 1,      -- tamaño de la flecha (0,5 a 2)
  smoothing = 1,       -- suavidad del movimiento de la flecha (0,5 a 2; más = más suave y con más retraso)
  debug = false,
}

local events = CreateFrame("Frame")
ns.events = events

local function yesno(v) return v and T("yes") or T("no") end

local function refresh()
  local id, map = ns.CurrentInstance()
  if id and map and ns.db.locate then
    ns.Locator.Start(id, map)
  else
    ns.Locator.Stop()
  end
  ns.Bosses.OnInstanceChanged()
  ns.MinimapLayer.Refresh()
  ns.WorldMapLayer.OnInstanceChanged()
  ns.Atlas.OnInstanceChanged()
end
ns.Refresh = refresh

events:RegisterEvent("ADDON_LOADED")
events:RegisterEvent("PLAYER_ENTERING_WORLD")
events:RegisterEvent("ZONE_CHANGED_NEW_AREA")
events:RegisterEvent("PLAYER_LOGOUT")
events:SetScript("OnEvent", function(_, event, arg1)
  if event == "ADDON_LOADED" then
    if arg1 == "Blizzard_WorldMap" then ns.WorldMapLayer.Hook() return end
    if arg1 == "OpenMap" then ns.WorldMapLayer.RegisterOpenMap() return end
    if arg1 ~= ADDON then return end
    DungeonMapsDB = DungeonMapsDB or {}
    for k, v in pairs(DEFAULTS) do
      if DungeonMapsDB[k] == nil then DungeonMapsDB[k] = v end
    end
    DungeonMapsDB.mapKey = nil -- opción antigua: la tecla M ya no se sustituye
    -- la 1.3.0 de pruebas guardaba la flecha dibujada por defecto: pasa a la del juego una vez
    if DungeonMapsDB.arrowDefaults ~= 2 then
      DungeonMapsDB.arrowStyle, DungeonMapsDB.arrowDefaults = "wow", 2
    end
    ns.db = DungeonMapsDB
    ns.SetLanguage(ns.db.language)
    if not next(ns.Maps) then ns.Print(T("no_data")) end
    ns.WorldMapLayer.Hook()
    ns.WorldMapLayer.RegisterOpenMap()
    ns.Options.Init()
    ns.MinimapButton.Init()
    ns.Allies.Init()
    ns.EditorRuta.Init()
    ns.Bosses.Init()
    ns.Contribute.Init()
    ns.Version.Init()
  elseif event == "PLAYER_ENTERING_WORLD" or event == "ZONE_CHANGED_NEW_AREA" then
    C_Timer.After(1, refresh)
    if event == "PLAYER_ENTERING_WORLD" then ns.Version.OnLogin(); ns.Contribute.OnLogin()
      ns.Options.ApplyDefaultKey()
      ns.RebuildClassArrows()
      if ns.db.welcomed then ns.Welcome.OfferShareNotice() else ns.Welcome.Offer() end
    end
  elseif event == "PLAYER_LOGOUT" then
    ns.Locator.Stop() -- devuelve el seguimiento que tuvieras
  end
end)

---------------------------------------------------------------------------
-- Comandos (en español y en inglés)
---------------------------------------------------------------------------
local function findMap(query)
  query = query:lower()
  local n = tonumber(query)
  if n and ns.Maps[n] then return n end
  for id, m in pairs(ns.Maps) do
    if m.name:lower():find(query, 1, true) or ns.MapName(m):lower():find(query, 1, true) then return id end
  end
end

local function help()
  local rows = {
    { "", "help_toggle" },
    { " <…>", "help_name" },
    { " options", "help_options" },
    { " index", "help_index" },
    { " minimap", "help_minimap" },
    { " worldmap", "help_worldmap" },
    { " bosses", "help_bosses" },
    { " tracker", "help_tracker" },
    { " route", "help_route" },
    { " locate", "help_locate" },
    { " scale <50-150>", "help_scale" },
    { " status", "help_status" },
    { " mode", "help_mode" },
    { " welcome", "help_welcome" },
    { " version", "help_version" },
    { " collector", "help_collector" },
    { " 3d", "help_3d" },
  }
  for _, r in ipairs(rows) do ns.Print("|cffe8c890/dmaps%s|r %s", r[1], T(r[2])) end
end

local ALIAS = {
  ayuda = "help", indice = "index", ["índice"] = "index", minimapa = "minimap",
  mapa = "worldmap", mundo = "worldmap", tecla = "worldmap", localizar = "locate",
  escala = "scale", estado = "status", modo = "mode",
  opciones = "options", config = "options", opt = "options", ajustes = "options",
  capas = "layers", bienvenida = "welcome", ["bienvenido"] = "welcome", intro = "welcome",
  jefes = "bosses", boss = "bosses", raros = "bosses",
  rastreador = "tracker", seguidor = "tracker", bt = "tracker",
  ruta = "route",
  version = "version", ["versión"] = "version", ver = "version", v = "version",
  colector = "collector", recolector = "collector",
  maqueta = "3d", ["3D"] = "3d", ["2d"] = "3d",
}

SLASH_DUNGEONMAPS1 = "/dmaps"
SLASH_DUNGEONMAPS2 = "/dungeonmaps"
SLASH_DUNGEONMAPS3 = "/mpoint"
SlashCmdList.DUNGEONMAPS = function(msg)
  msg = (msg or ""):match("^%s*(.-)%s*$")
  local cmd, rest = msg:match("^(%S*)%s*(.-)$")
  cmd = (cmd or ""):lower()
  cmd = ALIAS[cmd] or cmd
  if cmd == "" then
    ns.Atlas.Toggle()
  elseif cmd == "help" then
    help()
  elseif cmd == "layers" then
    ns.WorldMapLayer.Diagnose()
  elseif cmd == "welcome" then
    if rest:lower() == "reset" then
      ns.Welcome.Reset()
      ns.Print(T("welcome_reset"))
    else
      ns.Welcome.Show()
    end
  elseif cmd == "version" then
    ns.Print(T("version_loaded", ns.Version.Display()))
  elseif cmd == "options" then
    ns.Options.Open()
  elseif cmd == "index" then
    ns.Atlas.ShowIndex()
  elseif cmd == "minimap" then
    ns.db.minimap = not ns.db.minimap
    ns.MinimapLayer.Refresh()
    ns.Print(T("minimap_layer", yesno(ns.db.minimap)))
  elseif cmd == "worldmap" then
    ns.db.worldMap = not (ns.db.worldMap ~= false)
    ns.WorldMapLayer.Update()
    ns.Print(T("world_map", yesno(ns.db.worldMap)))
  elseif cmd == "bosses" then
    ns.Bosses.Toggle()
    ns.WorldMapLayer.RefreshLabels()
    if ns.Atlas.IsShown() then ns.Atlas.Redraw() end
    ns.Print(T("bosses_toggle", yesno(ns.db.bosses)))
  elseif cmd == "route" then
    -- la mazmorra abierta en el atlas; si no, la de la ruta que va
    local A, R = ns.Atlas, ns.Route
    local mid = (A.IsShown() and A.Selected and A.Selected()) or (R and R.Active() and R.Active().mid)
    if mid and ns.QuestFloat then ns.QuestFloat.ShowRoute(mid) else ns.Print("|cffe8c890/dmaps route|r %s", T("help_route")) end
  elseif cmd == "tracker" then
    if ns.DungeonTracker then ns.DungeonTracker.Toggle() end
  elseif cmd == "locate" then
    ns.db.locate = not ns.db.locate
    refresh()
    ns.Print(T("locator", yesno(ns.db.locate)))
  elseif cmd == "scale" then
    local v = tonumber(rest)
    -- tamaño de la ventana: 0.5-1.5 o 50-150 (%)
    if v and v > 3 then v = v / 100 end
    if v and v >= 0.5 and v <= 1.5 then ns.Options.SetScale(v, true) end
  elseif cmd == "status" then
    local id, map = ns.CurrentInstance()
    ns.Print(T("instance", tostring(id), map and ns.MapName(map) or T("no_map_data")))
    ns.Print(T("locator_state", ns.Locator.IsRunning() and T("running") or T("not_running"), ns.Locator.Status()))
    ns.Print("%s", ns.Locator.Debug())
    -- dónde estás en la instancia (x, y, z del mapa), para colocar a mano un NPC o un objeto
    local px, py, pz, _, _, fixed = ns.Locator.Get()
    if fixed and px and py then
      ns.Print("pos: %.1f, %.1f, %.1f", px, py, pz or 0)
    end
    local d = Call(C_Navigation and C_Navigation.GetDistance)
    ns.Print(T("nav_distance", tostring(d)))
    ns.Print("GetPlayerFacing: %s", tostring(Call(GetPlayerFacing)))
    -- qué está siguiendo el juego ahora (si otro addon fija un punto de ruta, el localizador se pausa)
    local st = C_SuperTrack
    if st then
      local kind, pin = Call(st.GetSuperTrackedMapPin)
      ns.Print("SuperTrack: top=%s, pin=%s/%s, quest=%s, waypoint=%s",
        tostring(Call(st.GetHighestPrioritySuperTrackingType)), tostring(kind), tostring(pin),
        tostring(Call(st.GetSuperTrackedQuestID)), tostring(Call(st.IsSuperTrackingUserWaypoint)))
    end
  elseif cmd == "mode" then
    -- por si el cliente dibuja mal las teselas giradas: alterna el método de dibujo
    ns.db.rotateMode = (ns.db.rotateMode == "rotation") and "texcoord" or "rotation"
    ns.Print(T("draw_mode", ns.db.rotateMode))
  elseif cmd == "3d" then
    -- abre el atlas en la instancia actual (o el último mapa) y alterna plano / maqueta
    if not ns.Atlas.IsShown() then ns.Atlas.Toggle() end
    ns.Atlas.Set3D(not ns.Atlas.Is3D())
    ns.Print(T("view_3d_toggle", yesno(ns.Atlas.Is3D())))
  elseif cmd == "collector" then
    ns.db.collector = not ns.db.collector
    ns.Print(T(ns.db.collector and "collector_on" or "collector_off"))
  elseif cmd == "sonda" or cmd == "probe" then
    local r = rest:lower()
    if r:find("^br") or r:find("^comp") then ns.Sonda.StartCompass()
    elseif r:find("^pu") or r:find("^way") or r:find("^po") then ns.Sonda.StartWaypoint()
    else ns.Sonda.Start() end
  elseif cmd == "debug" then
    ns.db.debug = not ns.db.debug
    ns.Print(T("debug", yesno(ns.db.debug)))
    local s = ns.Contribute.stats
    ns.Print("aportaciones: enviadas=%d (%d B), recibidas=%d, descartadas=%d, canal=%s",
      s.sent, s.bytes, s.received, s.dropped, ns.Contribute.noChannel and "no" or "sí")
  else
    local id = findMap(msg)
    if id then ns.Atlas.Show(id) else help() end
  end
end
