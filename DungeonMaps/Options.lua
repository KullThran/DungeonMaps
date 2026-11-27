-- Dungeon Maps · ventana de opciones propia, diseño "Piedra rúnica"
-- Granito oscuro con borde de bronce, el título en una placa de piedra, pestañas de piedra
-- arriba (la abierta con filo de ámbar), casillas en rombo y deslizadores de ámbar. El arte
-- está en Media/Rune.tga, diseñado con PhotoCraft (tools/make_rune_ui.py).
--
-- Tamaño de la ventana: un zoom del 50 al 150 % en pasos del 5 %, nunca más del 95 % de la
-- pantalla. Se cambia con el deslizador de la barra de abajo (arrastrando, con la rueda o
-- escribiendo el porcentaje) o con Ctrl + rueda en cualquier parte de la ventana; el cambio
-- se desliza 0,15 s y el punto bajo el ratón (o el centro) se queda quieto.
--
-- La primera pestaña es el atlas (Atlas.lua): listado de instancias con miniaturas, galería y
-- el mapa de cada una. El fondo es Media/Background.tga (tools/make_background.py).
--
-- Se abre con el icono del minimapa, con /dmaps opciones, con el engranaje del mapa M, desde el
-- compartimento de addons y desde Opciones > AddOns > Dungeon Maps.

local ADDON, ns = ...
local T = ns.T

local O = {}
ns.Options = O

local ART = "Interface\\AddOns\\DungeonMaps\\Media\\Rune"
local BACKGROUND = "Interface\\AddOns\\DungeonMaps\\Media\\Background"
local LOGO = "Interface\\AddOns\\DungeonMaps\\Media\\IconTitled"
local ICON = "Interface\\AddOns\\DungeonMaps\\Media\\Icon"
local WIDTH, HEIGHT = 1080, 700
local AMBER = { 0.95, 0.78, 0.40 }
local INK = { 0.91, 0.87, 0.80 }
local INK_SOFT = { 0.63, 0.59, 0.53 }
local SCALE_MIN, SCALE_MAX, SCALE_STEP = 0.5, 1.5, 0.05
local LATIN_FONT = "Fonts\\FRIZQT__.TTF"
local SCREEN_FIT, GLIDE = 0.95, 0.15

local frame, panel, category, current
local pages, tabs, controls = {}, {}, {}
local fill = {}   -- pestaña -> { alto usado por la columna más larga, alto de la página }

---------------------------------------------------------------------------
-- Aplicar cambios
---------------------------------------------------------------------------
local function apply(key)
  if key == "minimap" or key == "miniAlpha" or key == "miniLabel" then ns.MinimapLayer.Refresh()
  elseif key == "worldMap" or key == "floors" then ns.WorldMapLayer.Update()
  elseif key == "portals" or key == "exteriorAlpha" or key == "zoneBorders" then
    ns.MinimapLayer.Refresh(); ns.WorldMapLayer.Update()
  elseif key == "locate" then ns.Refresh()
  elseif key == "bosses" then ns.WorldMapLayer.RefreshLabels()
  elseif key == "minimapButton" then ns.MinimapButton.Refresh()
  end
  if ns.Atlas.IsShown() then ns.Atlas.Redraw() end
end

local function click()
  if PlaySound then pcall(PlaySound, SOUNDKIT and SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON or 856) end
end

---------------------------------------------------------------------------
-- Piezas de arte
---------------------------------------------------------------------------
local function cell(t, x, y, w, h)
  t:SetTexture(ART)
  t:SetTexCoord(x / 256, (x + w) / 256, y / 256, (y + h) / 256)
end

local function art(parent, layer, x, y, w, h, sub)
  local t = parent:CreateTexture(nil, layer or "ARTWORK", nil, sub or 0)
  cell(t, x, y, w, h)
  return t
end

local function label(parent, size, color, font)
  local fs = parent:CreateFontString(nil, "OVERLAY")
  fs:SetFont(font or ns.FONT_TEXT, size, "")
  fs:SetTextColor(unpack(color or INK))
  fs:SetShadowColor(0, 0, 0, 0.95)
  fs:SetShadowOffset(2, -2)
  fs:SetJustifyH("LEFT")
  return fs
end

local function tooltip(owner, title, body)
  owner:HookScript("OnEnter", function(self)
    if not (GameTooltip and title) then return end
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    GameTooltip:SetText(title, AMBER[1], AMBER[2], AMBER[3])
    if body then GameTooltip:AddLine(body, 1, 1, 1, true) end
    GameTooltip:Show()
  end)
  owner:HookScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)
end

-- Marco de 9 piezas a partir de la región cuadrada (x, y, s) de la hoja; esquinas de c píxeles
-- en la hoja y de d en pantalla; sin centro si noCenter
local function nineSlice(f, x, y, s, c, d, noCenter)
  local function piece(u0, v0, u1, v1)
    local t = f:CreateTexture(nil, "BACKGROUND")
    t:SetTexture(ART)
    t:SetTexCoord((x + u0) / 256, (x + u1) / 256, (y + v0) / 256, (y + v1) / 256)
    return t
  end
  local tl = piece(0, 0, c, c); tl:SetSize(d, d); tl:SetPoint("TOPLEFT")
  local tr = piece(s - c, 0, s, c); tr:SetSize(d, d); tr:SetPoint("TOPRIGHT")
  local bl = piece(0, s - c, c, s); bl:SetSize(d, d); bl:SetPoint("BOTTOMLEFT")
  local br = piece(s - c, s - c, s, s); br:SetSize(d, d); br:SetPoint("BOTTOMRIGHT")
  local function span(t, a, pa, b, pb) t:SetPoint("TOPLEFT", a, pa); t:SetPoint("BOTTOMRIGHT", b, pb) end
  span(piece(c, 0, s - c, c), tl, "TOPRIGHT", tr, "BOTTOMLEFT")
  span(piece(c, s - c, s - c, s), bl, "TOPRIGHT", br, "BOTTOMLEFT")
  span(piece(0, c, c, s - c), tl, "BOTTOMLEFT", bl, "TOPRIGHT")
  span(piece(s - c, c, s, s - c), tr, "BOTTOMLEFT", br, "TOPRIGHT")
  if not noCenter then span(piece(c, c, s - c, s - c), tl, "BOTTOMRIGHT", br, "TOPLEFT") end
end

-- Placa de 3 piezas (extremos fijos, centro estirado) sobre una fila de 128x32 de la hoja
local function threeSlice(f, x, cap, capD, layer)
  local L = f:CreateTexture(nil, layer or "BACKGROUND")
  local M = f:CreateTexture(nil, layer or "BACKGROUND")
  local R = f:CreateTexture(nil, layer or "BACKGROUND")
  L:SetPoint("TOPLEFT"); L:SetPoint("BOTTOMLEFT"); L:SetWidth(capD)
  R:SetPoint("TOPRIGHT"); R:SetPoint("BOTTOMRIGHT"); R:SetWidth(capD)
  M:SetPoint("TOPLEFT", L, "TOPRIGHT"); M:SetPoint("BOTTOMRIGHT", R, "BOTTOMLEFT")
  local o = {}
  function o.Row(y)
    cell(L, x, y, cap, 32)
    cell(M, x + cap, y, 128 - 2 * cap, 32)
    cell(R, x + 128 - cap, y, cap, 32)
  end
  return o
end

---------------------------------------------------------------------------
-- Controles
---------------------------------------------------------------------------
-- casilla en rombo con su texto
local function check(parent, text, tip, get, set, key, width)
  local b = CreateFrame("Button", nil, parent)
  b:SetSize(width or 300, 28)
  local box = b:CreateTexture(nil, "ARTWORK")
  box:SetSize(26, 26)
  box:SetPoint("LEFT", -2, 0)
  local fs = label(b, 14, INK)
  fs:SetPoint("LEFT", box, "RIGHT", 6, 0)
  fs:SetPoint("RIGHT")
  fs:SetText(text)
  local hover = false
  local function paint()
    local on = get() and true or false
    if on then cell(box, 96, 128, 32, 32) else cell(box, 64, 128, 32, 32) end
    if hover then fs:SetTextColor(unpack(AMBER))
    elseif on then fs:SetTextColor(unpack(INK))
    else fs:SetTextColor(unpack(INK_SOFT)) end
  end
  b:SetScript("OnClick", function()
    set(not get())
    click()
    paint()
    apply(key)
  end)
  b:SetScript("OnEnter", function() hover = true; paint() end)
  b:SetScript("OnLeave", function() hover = false; paint() end)
  tooltip(b, tip and text, tip)
  b.refresh = paint
  function b:GetChecked() return get() and true or false end
  controls[#controls + 1] = b
  paint()
  return b
end

-- deslizador de ámbar: ranura, relleno y pomo en rombo; onSet(v) aplica el valor
local function slider(parent, width, lo, hi, step, onSet)
  local s = CreateFrame("Slider", nil, parent)
  s:SetOrientation("HORIZONTAL")
  s:SetSize(width, 16)
  local track = art(s, "BACKGROUND", 128, 96, 128, 16)
  track:SetAllPoints()
  local fill = art(s, "BORDER", 128, 112, 128, 16)
  fill:SetPoint("TOPLEFT")
  fill:SetPoint("BOTTOMLEFT")
  local knob = s:CreateTexture(nil, "OVERLAY")
  cell(knob, 64, 160, 32, 32)
  knob:SetSize(22, 22)
  s:SetThumbTexture(knob)
  s:SetMinMaxValues(lo, hi)
  s:SetValueStep(step)
  if s.SetObeyStepOnDrag then s:SetObeyStepOnDrag(true) end
  s:EnableMouseWheel(true)
  function s.Paint(v)
    local k = math.max(0, math.min(1, ((v or lo) - lo) / (hi - lo)))
    fill:SetWidth(math.max(1, width * k))
    fill:SetTexCoord(0.5, 0.5 + 0.5 * math.max(k, 0.01), 112 / 256, 128 / 256)
  end
  s:SetScript("OnMouseWheel", function(self, delta)
    local v = (self:GetValue() or lo) + (delta > 0 and step or -step)
    self:SetValue(math.max(lo, math.min(hi, v)))
  end)
  s:SetScript("OnValueChanged", function(self, v)
    v = math.floor(v / step + 0.5) * step
    s.Paint(v)
    if not s.syncing then onSet(v) end
  end)
  function s.Sync(v)
    s.syncing = true
    s:SetValue(v)
    s.syncing = false
    s.Paint(v)
  end
  return s
end

-- opción numérica: nombre, valor y deslizador
local function numeric(parent, text, key, lo, hi, step, fmt, width)
  local show = type(fmt) == "function" and fmt or function(v) return fmt:format(v) end
  local f = CreateFrame("Frame", nil, parent)
  f:SetSize(width or 300, 46)
  local name = label(f, 14, INK)
  name:SetPoint("TOPLEFT")
  name:SetText(text)
  local value = label(f, 14, AMBER)
  value:SetPoint("TOPRIGHT")
  local s = slider(f, (width or 300) - 8, lo, hi, step, function(v)
    ns.db[key] = math.max(lo, math.min(hi, v))
    value:SetText(show(ns.db[key]))
    apply(key)
  end)
  s:SetPoint("BOTTOMLEFT", 4, 2)
  f.refresh = function()
    local v = ns.db[key] or lo
    s.Sync(v)
    value:SetText(show(v))
  end
  controls[#controls + 1] = f
  return f
end

-- botón de piedra con filo de bronce (ámbar al pasar el ratón)
local function button(parent, text, onClick, width)
  local b = CreateFrame("Button", nil, parent)
  b:SetSize(width or 180, 32)
  local plate = threeSlice(b, 128, 12, 10)
  plate.Row(192)
  local fs = label(b, 14, INK)
  fs:SetPoint("CENTER")
  fs:SetText(text)
  if not width then b:SetWidth(math.max(160, (fs:GetStringWidth() or 100) + 40)) end
  b:SetScript("OnEnter", function() plate.Row(224); fs:SetTextColor(unpack(AMBER)) end)
  b:SetScript("OnLeave", function() plate.Row(192); fs:SetTextColor(unpack(INK)) end)
  b:SetScript("OnMouseDown", function() fs:SetPoint("CENTER", 1, -1) end)
  b:SetScript("OnMouseUp", function() fs:SetPoint("CENTER", 0, 0) end)
  b:SetScript("OnClick", function() click(); onClick() end)
  b.textLabel = fs
  return b
end

-- Atajo de teclado: botón que muestra la tecla de una acción de Bindings.xml. Clic: espera
-- la tecla (con Mayús, Ctrl o Alt); Esc cancela; clic derecho la quita. Se guarda en los
-- atajos de la cuenta o del personaje, igual que en el menú Teclado del juego.
local MODIFIER_KEYS = { LSHIFT = true, RSHIFT = true, LCTRL = true, RCTRL = true, LALT = true, RALT = true,
  LMETA = true, RMETA = true, UNKNOWN = true }

local function saveBindings()
  if SaveBindings and GetCurrentBindingSet then pcall(SaveBindings, GetCurrentBindingSet()) end
end

local function keybind(parent, action, width)
  local b = button(parent, "", function() end, width or 220)
  local waiting = false
  local function refresh()
    local key = GetBindingKey and GetBindingKey(action)
    if waiting then
      b.textLabel:SetText(T("keybind_press"))
    elseif key then
      b.textLabel:SetText((GetBindingText and GetBindingText(key, "KEY_")) or key)
    else
      b.textLabel:SetText(T("keybind_none"))
    end
  end
  local function stop()
    waiting = false
    b:EnableKeyboard(false)
    refresh()
  end
  local function assign(key)
    if InCombatLockdown and InCombatLockdown() then ns.Print(T("keybind_combat")) return end
    local old = GetBindingAction and GetBindingAction(key)
    if old and old ~= "" and old ~= action then
      ns.Print(T("keybind_replaced", (GetBindingText and GetBindingText(key, "KEY_")) or key, _G["BINDING_NAME_" .. old] or old))
    end
    -- una sola tecla por acción
    local prev = { GetBindingKey(action) }
    for _, k in ipairs(prev) do SetBinding(k) end
    SetBinding(key, action)
    saveBindings()
  end
  b:RegisterForClicks("LeftButtonUp", "RightButtonUp")
  b:SetScript("OnClick", function(_, mouse)
    click()
    if mouse == "RightButton" then
      if InCombatLockdown and InCombatLockdown() then ns.Print(T("keybind_combat")) return end
      for _, k in ipairs({ GetBindingKey(action) }) do SetBinding(k) end
      saveBindings()
      stop()
      return
    end
    waiting = not waiting
    b:EnableKeyboard(waiting)
    if b.SetPropagateKeyboardInput then pcall(b.SetPropagateKeyboardInput, b, false) end
    refresh()
  end)
  b:SetScript("OnKeyDown", function(_, key)
    if not waiting or MODIFIER_KEYS[key] then return end
    if key ~= "ESCAPE" then
      local combo = (IsAltKeyDown and IsAltKeyDown() and "ALT-" or "") .. (IsControlKeyDown and IsControlKeyDown() and "CTRL-" or "")
        .. (IsShiftKeyDown and IsShiftKeyDown() and "SHIFT-" or "") .. key
      assign(combo)
    end
    stop()
  end)
  b:SetScript("OnHide", stop)
  b:RegisterEvent("UPDATE_BINDINGS")
  b:SetScript("OnEvent", refresh)
  tooltip(b, T("keybind_label"), T("keybind_tip"))
  b.Refresh = refresh
  refresh()
  return b
end

-- Desplegable de piedra: items = { { valor, texto, fuente? }, ... }
local function dropdown(parent, width, items, get, set)
  local b = CreateFrame("Button", nil, parent)
  b:SetSize(width, 32)
  local plate = threeSlice(b, 0, 12, 10)
  plate.Row(192)
  local fs = label(b, 14, INK)
  fs:SetPoint("LEFT", 12, 0)
  fs:SetPoint("RIGHT", -30, 0)
  local knob = art(b, "OVERLAY", 64, 160, 32, 32)
  knob:SetSize(18, 18)
  knob:SetPoint("RIGHT", -8, 0)
  local list = CreateFrame("Frame", nil, b)
  list:SetFrameStrata("FULLSCREEN_DIALOG")
  list:SetPoint("TOPLEFT", b, "BOTTOMLEFT", 0, -2)
  list:SetWidth(width)
  list:EnableMouse(true)
  local back = list:CreateTexture(nil, "BACKGROUND")
  back:SetAllPoints()
  back:SetColorTexture(0.05, 0.04, 0.035, 0.97)
  local edges = {}
  for i, pts in ipairs({ { "TOPLEFT", "TOPRIGHT" }, { "BOTTOMLEFT", "BOTTOMRIGHT" }, { "TOPLEFT", "BOTTOMLEFT" }, { "TOPRIGHT", "BOTTOMRIGHT" } }) do
    local e = list:CreateTexture(nil, "BORDER")
    e:SetColorTexture(0.54, 0.42, 0.18, 0.95)
    e:SetPoint(pts[1]); e:SetPoint(pts[2])
    if i <= 2 then e:SetHeight(1) else e:SetWidth(1) end
    edges[i] = e
  end
  local function textOf(v)
    for _, it in ipairs(items) do if it[1] == v then return it[2], it[3] end end
    return items[1][2], items[1][3]
  end
  local function paint()
    local t, font = textOf(get())
    fs:SetFont(font or ns.FONT_TEXT, 14, "")
    fs:SetText(t)
  end
  local ROW = 24
  for i, it in ipairs(items) do
    local r = CreateFrame("Button", nil, list)
    r:SetHeight(ROW)
    r:SetPoint("TOPLEFT", 4, -4 - (i - 1) * ROW)
    r:SetPoint("TOPRIGHT", -4, -4 - (i - 1) * ROW)
    local hl = r:CreateTexture(nil, "HIGHLIGHT")
    hl:SetAllPoints()
    hl:SetColorTexture(0.95, 0.78, 0.40, 0.15)
    local t = label(r, 13, INK)
    t:SetFont(it[3] or ns.FONT_TEXT, 13, "")
    t:SetPoint("LEFT", 8, 0)
    t:SetText(it[2])
    r:SetScript("OnShow", function() t:SetTextColor(unpack(get() == it[1] and AMBER or INK)) end)
    r:SetScript("OnClick", function()
      click()
      list:Hide()
      set(it[1])
      paint()
    end)
  end
  list:SetHeight(#items * ROW + 8)
  list:Hide()
  b:SetScript("OnEnter", function() plate.Row(192); fs:SetTextColor(unpack(AMBER)) end)
  b:SetScript("OnLeave", function() fs:SetTextColor(unpack(INK)) end)
  b:SetScript("OnClick", function()
    click()
    if list:IsShown() then list:Hide() return end
    -- se abre hacia arriba si por debajo no cabe dentro de la página
    list:ClearAllPoints()
    local bottom, floor = b:GetBottom(), parent:GetBottom()
    if bottom and floor and bottom - list:GetHeight() < floor then
      list:SetPoint("BOTTOMLEFT", b, "TOPLEFT", 0, 2)
    else
      list:SetPoint("TOPLEFT", b, "BOTTOMLEFT", 0, -2)
    end
    list:Show()
  end)
  b:SetScript("OnHide", function() list:Hide() end)
  b.refresh = paint
  controls[#controls + 1] = b
  paint()
  return b
end

-- Enlace que se puede copiar (el juego no abre páginas web): caja de texto de solo lectura
local function linkBox(parent, url, width)
  local box = CreateFrame("EditBox", nil, parent)
  box:SetSize(width, 30)
  box:SetAutoFocus(false)
  box:SetFont(ns.FONT_TEXT, 12, "")
  box:SetTextColor(unpack(AMBER))
  box:SetTextInsets(10, 10, 0, 0)
  local plate = threeSlice(box, 0, 12, 10)
  plate.Row(192)
  box:SetText(url)
  box:SetCursorPosition(0)
  box:SetScript("OnEditFocusGained", function(self) self:HighlightText() end)
  box:SetScript("OnMouseUp", function(self) self:SetFocus(); self:HighlightText() end)
  box.url = url
  box:SetScript("OnTextChanged", function(self, user) if user then self:SetText(self.url); self:HighlightText() end end)
  box:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
  box:SetScript("OnEnterPressed", function(self) self:ClearFocus() end)
  return box
end

-- Fondo pintado (basalto con vetas de ámbar), velo satinado y marco de bronce encima
local function dress(f)
  local bg = f:CreateTexture(nil, "BACKGROUND", nil, -1)
  bg:SetTexture(BACKGROUND)
  bg:SetPoint("TOPLEFT", 6, -6)
  bg:SetPoint("BOTTOMRIGHT", -6, 6)
  bg:SetTexCoord(0, 1, 0, 660 / 1024)   -- solo la parte pintada, con la proporción de la ventana
  -- acabado satinado: oscurece el fondo (más abajo que arriba) para que no compita con el texto
  local satin = f:CreateTexture(nil, "BACKGROUND", nil, 0)
  satin:SetPoint("TOPLEFT", 6, -6)
  satin:SetPoint("BOTTOMRIGHT", -6, 6)
  satin:SetColorTexture(1, 1, 1, 1)
  if CreateColor and satin.SetGradient then
    satin:SetGradient("VERTICAL", CreateColor(0.015, 0.012, 0.01, 0.82), CreateColor(0.05, 0.038, 0.028, 0.62))
  else
    satin:SetColorTexture(0.02, 0.015, 0.012, 0.72)
  end
  nineSlice(f, 0, 0, 128, 24, 26, true)
end

-- Columna de una página: va colocando cabeceras y controles de arriba abajo
local function column(page, x, width)
  local col = { y = 0, width = width }
  local function place(w, h, gap)
    w:SetPoint("TOPLEFT", page, "TOPLEFT", x, -col.y)
    col.y = col.y + h + (gap or 6)
    return w
  end
  function col:Header(text)
    if self.y > 0 then self.y = self.y + 14 end
    local fs = label(page, 18, AMBER, ns.FONT_TITLE)
    fs:SetPoint("TOPLEFT", page, "TOPLEFT", x, -self.y)
    fs:SetText(text)
    local rule = art(page, "ARTWORK", 128, 176, 128, 16)
    rule:SetSize(width, 12)
    rule:SetPoint("TOPLEFT", fs, "BOTTOMLEFT", -4, -1)
    self.y = self.y + 38
  end
  function col:Check(text, tip, get, set, key) return place(check(page, text, tip, get, set, key, width), 28) end
  function col:Number(text, key, lo, hi, step, fmt) return place(numeric(page, text, key, lo, hi, step, fmt, width), 46, 8) end
  function col:Dropdown(items, get, set) return place(dropdown(page, math.min(width, 240), items, get, set), 32, 8) end
  function col:Link(url) return place(linkBox(page, url, width), 30, 4) end
  -- botones de dos en dos: list = { { texto, alPulsar }, ... }
  function col:Buttons(list)
    self.y = self.y + 4
    local bw = math.floor((width - 10) / 2)
    local made = {}
    for i, it in ipairs(list) do
      local b = button(page, it[1], it[2], bw)
      b:SetPoint("TOPLEFT", page, "TOPLEFT", x + ((i - 1) % 2) * (bw + 10), -self.y)
      if i % 2 == 0 or i == #list then self.y = self.y + 40 end
      made[i] = b
    end
    self.y = self.y + 2
    return made
  end
  function col:Button(text, onClick) self.y = self.y + 4; return place(button(page, text, onClick), 32, 10) end
  function col:KeyBind(text, action)
    local fs = label(page, 14, INK)
    fs:SetPoint("TOPLEFT", page, "TOPLEFT", x, -self.y - 9)
    fs:SetText(text)
    local b = keybind(page, action, math.max(150, width - (fs:GetStringWidth() or 120) - 16))
    b:SetPoint("TOPLEFT", page, "TOPLEFT", x + width - b:GetWidth(), -self.y)
    self.y = self.y + 42
    return b
  end
  function col:Text(text, color)
    local fs = label(page, 13, color or INK_SOFT)
    fs:SetWidth(width)
    fs:SetSpacing(3)
    fs:SetText(text)
    place(fs, (fs:GetStringHeight() or 14), 10)
    return fs
  end
  return col
end


-- piezas compartidas con el atlas y la bienvenida
ns.UI = { ART = ART, AMBER = AMBER, INK = INK, INK_SOFT = INK_SOFT, cell = cell, art = art, label = label,
  dress = dress, column = column, ICON = ICON,
  tooltip = tooltip, threeSlice = threeSlice, button = button, click = click }

---------------------------------------------------------------------------
-- Páginas
---------------------------------------------------------------------------
local db = function() return ns.db end
local function mmButtonDB()
  ns.db.minimapButton = ns.db.minimapButton or {}
  return ns.db.minimapButton
end

local BUILD = {}

function BUILD.general(page, L, R)
  L:Header(T("opt_maps"))
  L:Check(T("opt_worldmap"), T("opt_worldmap_tip"),
    function() return db().worldMap ~= false end, function(v) db().worldMap = v end, "worldMap")
  L:Check(T("opt_minimap"), T("opt_minimap_tip"),
    function() return db().minimap ~= false end, function(v) db().minimap = v end, "minimap")
  L:Check(T("opt_portals"), T("opt_portals_tip"),
    function() return db().portals ~= false end, function(v) db().portals = v end, "portals")
  L:Header(T("bosses_title"))
  L:Check(T("opt_bosses"), T("opt_bosses_tip"),
    function() return db().bosses ~= false end, function(v) db().bosses = v end, "bosses")
  L:Check(T("opt_rares"), T("opt_rares_tip"),
    function() return db().rares ~= false end, function(v) db().rares = v end, "rares")
  L:Check(T("opt_patrols"), T("opt_patrols_tip"),
    function() return db().patrols ~= false end, function(v) db().patrols = v end, "patrols")
  L:Check(T("share_check"), T("share_note"),
    function() return db().shareBosses ~= false end, function(v) ns.Contribute.SetSharing(v) end, "shareBosses")
  L:Header(T("allies_title"))
  L:Check(T("opt_allies"), T("opt_allies_tip"),
    function() return db().allies ~= false end, function(v) db().allies = v end, "allies")
  L:Check(T("opt_share"), T("opt_share_tip"),
    function() return db().shareMe ~= false end, function(v) db().shareMe = v end, "shareMe")

  R:Header(ns.NAME)
  R:Text(T("opt_subtitle"), INK)
  R:Check(T("opt_minimap_button"), T("opt_minimap_button_tip"),
    function() return not mmButtonDB().hide end, function(v) mmButtonDB().hide = not v end, "minimapButton")
  R:Check(T("opt_trail"), nil,
    function() return db().trail ~= false end, function(v) db().trail = v end, "trail")
  R:Button(T("opt_open_atlas"), function() O.Open("atlas") end)
  R:Text(T("atlas_help"))

  R:Header(T("keybind_title"))
  R:KeyBind(T("keybind_label"), "DUNGEONMAPS_OPTIONS")
  R:Text(T("keybind_help"))

  -- idioma: cada nombre con una fuente que tenga sus letras
  R:Header(T("language"))
  local items = { { "auto", T("language_auto") } }
  for _, l in ipairs(ns.LANGUAGES) do
    items[#items + 1] = { l[1], l[2], ns.SCRIPT_FONT[l[1]] or STANDARD_TEXT_FONT or LATIN_FONT }
  end
  local loaded = db().language or "auto"
  local reload
  local dd = R:Dropdown(items, function() return db().language or "auto" end, function(v)
    db().language = v
    reload:SetShown(v ~= loaded)
  end)
  tooltip(dd, T("language"), T("language_tip"))
  -- el botón de recargar aparece al lado del desplegable cuando el idioma cambia
  reload = button(page, T("reload_now"), function() if ReloadUI then ReloadUI() end end)
  reload:SetPoint("LEFT", dd, "RIGHT", 12, 0)
  tooltip(reload, T("reload_now"), T("reload_needed"))
  reload:Hide()
end

function BUILD.worldmap(page, L, R)
  L:Header(T("tab_worldmap"))
  L:Check(T("opt_worldmap"), T("opt_worldmap_tip"),
    function() return db().worldMap ~= false end, function(v) db().worldMap = v end, "worldMap")
  L:Check(T("my_floor"), T("opt_floors_tip"),
    function() return db().floors ~= "all" end, function(v) db().floors = v and "mine" or "all" end, "floors")
  L:Check(T("opt_portals"), T("opt_portals_tip"),
    function() return db().portals ~= false end, function(v) db().portals = v end, "portals")
  L:Check(T("opt_bosses"), T("opt_bosses_tip"),
    function() return db().bosses ~= false end, function(v) db().bosses = v end, "bosses")
  L:Check(T("opt_zone_borders"), T("opt_zone_borders_tip"),
    function() return db().zoneBorders ~= false end, function(v) db().zoneBorders = v end, "zoneBorders")
  local ext = L:Number(T("opt_exterior"), "exteriorAlpha", 0.1, 1, 0.05,
    function(v) return ("%d %%"):format(math.floor(v * 100 + 0.5)) end)
  if ext then tooltip(ext, T("opt_exterior"), T("opt_exterior_tip")) end
  R:Header(T("hint_title"))
  R:Text(T("worldmap_help"))
end

function BUILD.minimap(page, L, R)
  L:Header(T("tab_minimap"))
  L:Check(T("opt_minimap"), T("opt_minimap_tip"),
    function() return db().minimap ~= false end, function(v) db().minimap = v end, "minimap")
  L:Check(T("opt_minilabel"), nil,
    function() return db().miniLabel and true or false end, function(v) db().miniLabel = v end, "miniLabel")
  L:Number(T("opt_minialpha"), "miniAlpha", 0.3, 1, 0.05, "%.2f")
  L:Check(T("opt_zone_borders"), T("opt_zone_borders_tip"),
    function() return db().zoneBorders ~= false end, function(v) db().zoneBorders = v end, "zoneBorders")
  R:Header(T("opt_minimap_button"))
  R:Check(T("opt_minimap_button"), T("opt_minimap_button_tip"),
    function() return not mmButtonDB().hide end, function(v) mmButtonDB().hide = not v end, "minimapButton")
  R:Text(T("mm_left") .. "\n" .. T("mm_right") .. "\n" .. T("mm_drag"))
end

function BUILD.locator(page, L, R)
  L:Header(T("opt_locator"))
  L:Check(T("opt_locate"), T("opt_locate_tip"),
    function() return db().locate ~= false end, function(v) db().locate = v end, "locate")
  L:Text(T("locator_help"))
  R:Header(T("locator_state"))
  local live = R:Text("", INK)
  page:HookScript("OnShow", function() page.wait = 0 end)
  page:SetScript("OnUpdate", function(self, elapsed)
    self.wait = (self.wait or 0) - elapsed
    if self.wait > 0 then return end
    self.wait = 0.5
    local _, map = ns.CurrentInstance()
    local where = map and ns.MapName(map) or T("other_instance")
    local state = ns.Locator.IsRunning() and ns.Locator.Status() or T("locator_off")
    live:SetText(T("instance") .. ": |cfff2c66a" .. where .. "|r\n" .. T("locator_state") .. ": |cfff2c66a" .. state .. "|r")
  end)
end

function BUILD.about(page, L, R)
  L:Header(ns.NAME)
  local version = (C_AddOns and C_AddOns.GetAddOnMetadata and C_AddOns.GetAddOnMetadata(ADDON, "Version"))
    or (GetAddOnMetadata and GetAddOnMetadata(ADDON, "Version")) or "?"
  L:Text(T("about_text"), INK)
  L:Text(T("version", version))
  L:Button(T("welcome_again"), function() ns.Welcome.Show() end)
  L:Text(T("bosses_credit"))
  R:Header(T("recommend_title"))
  R:Text(T("recommend_text"), INK)
  -- el juego no abre páginas web: cada botón pone su enlace en la caja, listo para Ctrl+C
  local link = R:Link(ns.KUI_URL)
  local function show(url)
    link.url = url
    link:SetText(url)
    link:SetFocus()
    link:HighlightText()
  end
  R:Buttons({
    { "CurseForge", function() show(ns.KUI_URL) end },
    { "Wago", function() show(ns.KUI_WAGO) end },
    { "kullthranui.com", function() show(ns.KUI_WEB) end },
    { T("kui_discord"), function() show(ns.KUI_DISCORD) end },
  })
  R:Text(T("copy_hint"))
  R:Header(T("commands_title"))
  R:Text(T("opt_commands"))
end

local TAB_ORDER = { "atlas", "general", "worldmap", "minimap", "locator", "about" }

local function selectTab(id)
  current = id
  ns.db.lastTab = id
  for tid, page in pairs(pages) do page:SetShown(tid == id) end
  for _, tab in pairs(tabs) do tab.Paint() end
  for _, c in ipairs(controls) do c.refresh() end
end

---------------------------------------------------------------------------
-- Tamaño de la ventana
---------------------------------------------------------------------------
local function snapScale(v)
  v = tonumber(v) or 1
  v = math.floor(v / SCALE_STEP + 0.5) * SCALE_STEP
  return math.max(SCALE_MIN, math.min(SCALE_MAX, v))
end

local function targetScale(user)
  local scale = snapScale(user)
  local sw, sh = UIParent:GetWidth(), UIParent:GetHeight()
  if type(sw) == "number" and type(sh) == "number" and sw > 0 and sh > 0 then
    scale = math.min(scale, sw * SCREEN_FIT / WIDTH, sh * SCREEN_FIT / HEIGHT)
  end
  return scale
end

local function savePosition(f)
  local point, _, rel, x, y = f:GetPoint(1)
  if point then ns.db.window = { point = point, rel = rel, x = x, y = y } end
end

local function placeAtScale(f, scale, sx, sy)
  f:SetScale(scale)
  if sx and sy then
    f:ClearAllPoints()
    f:SetPoint("CENTER", UIParent, "BOTTOMLEFT", sx / scale, sy / scale)
  end
end

-- centro de la ventana tras pasar de la escala `from` a `to` alrededor del punto px, py
local function scaledCenter(cx, cy, from, to, px, py)
  if not (cx and cy and px and py) or not from or from <= 0 then return cx, cy end
  local k = to / from
  return px + (cx - px) * k, py + (cy - py) * k
end

local function cursorPoint()
  if not GetCursorPosition then return nil end
  local x, y = GetCursorPosition()
  local s = UIParent:GetEffectiveScale()
  if type(x) ~= "number" or type(y) ~= "number" or not s or s <= 0 then return nil end
  return x / s, y / s
end

local glider
function O.SetScale(user, animate, px, py)
  user = snapScale(user)
  ns.db.windowScale = user
  if not frame then return end
  local f = frame
  local target = targetScale(user)
  local from = f:GetScale() or target
  local cx, cy = f:GetCenter()
  local sx, sy = cx and cx * from, cy and cy * from
  if glider then glider:SetScript("OnUpdate", nil) end
  if not animate or math.abs(from - target) < 0.0005 then
    placeAtScale(f, target, scaledCenter(sx, sy, from, target, px, py))
    if sx then savePosition(f) end
    return
  end
  glider = glider or CreateFrame("Frame", nil, f)
  local total = 0
  glider:SetScript("OnUpdate", function(self, elapsed)
    total = total + elapsed
    local t = math.min(1, total / GLIDE)
    local eased = 1 - (1 - t) * (1 - t)
    local scale = from + (target - from) * eased
    placeAtScale(f, scale, scaledCenter(sx, sy, from, scale, px, py))
    if t >= 1 then
      self:SetScript("OnUpdate", nil)
      if sx then savePosition(f) end
    end
  end)
end

-- "Tamaño de ventana [ranura] [100%]" en la barra de abajo
local function buildScaleControl(f)
  local minP, maxP, stepP = SCALE_MIN * 100, SCALE_MAX * 100, SCALE_STEP * 100
  local caption = label(f, 12, INK_SOFT)
  caption:SetPoint("BOTTOMLEFT", 30, 26)
  caption:SetText(T("window_scale"))

  local value = CreateFrame("EditBox", nil, f)
  value:SetSize(54, 22)
  value:SetFont(ns.FONT_TEXT, 12, "")
  value:SetTextColor(unpack(AMBER))
  value:SetJustifyH("CENTER")
  value:SetAutoFocus(false)
  value:SetMaxLetters(5)
  local box = art(value, "BACKGROUND", 0, 192, 128, 32)
  box:SetAllPoints()

  local dragging, wheeling
  local s
  s = slider(f, 150, minP, maxP, stepP, function(v)
    local held = not wheeling and IsMouseButtonDown and IsMouseButtonDown("LeftButton")
    if dragging or held then
      O.SetScale(v / 100, false, cursorPoint())
    elseif wheeling then
      O.SetScale(v / 100, true, cursorPoint())
    else
      O.SetScale(v / 100, true)
    end
    if not value:HasFocus() then value:SetText(("%d%%"):format(v)) end
  end)
  s:SetPoint("LEFT", caption, "RIGHT", 12, 0)
  value:SetPoint("LEFT", s, "RIGHT", 10, 0)

  local function sync()
    local v = math.floor(snapScale(ns.db.windowScale) * 100 + 0.5)
    s.Sync(v)
    if not value:HasFocus() then value:SetText(("%d%%"):format(v)) end
  end
  s:SetScript("OnMouseDown", function() dragging = true; f:SetClampedToScreen(false) end)
  s:SetScript("OnMouseUp", function()
    dragging = false
    f:SetClampedToScreen(true)
    savePosition(f)
    sync()
  end)
  s:SetScript("OnMouseWheel", function(self, delta)
    wheeling = true
    self:SetValue(math.max(minP, math.min(maxP, (self:GetValue() or 100) + (delta > 0 and stepP or -stepP))))
    wheeling = false
  end)
  value:SetScript("OnEditFocusGained", function(self)
    self:SetText(tostring(math.floor((s:GetValue() or 100) + 0.5)))
    self:HighlightText()
  end)
  value:SetScript("OnEditFocusLost", function() sync() end)
  value:SetScript("OnEnterPressed", function(self)
    local typed = tonumber((self:GetText() or ""):match("%d+"))
    self:ClearFocus()
    if typed then s:SetValue(math.max(minP, math.min(maxP, typed))) end
    sync()
  end)
  value:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
  tooltip(s, T("window_scale"), T("window_scale_tip"))
  tooltip(value, T("window_scale"), T("window_scale_tip"))

  -- Ctrl + rueda en cualquier parte de la ventana (también sobre el atlas, que la reenvía)
  function O.WheelScale(delta)
    O.SetScale(ns.db.windowScale + (delta > 0 and SCALE_STEP or -SCALE_STEP), true, cursorPoint())
    sync()
  end
  f:EnableMouseWheel(true)
  f:SetScript("OnMouseWheel", function(_, delta)
    if IsControlKeyDown and IsControlKeyDown() then O.WheelScale(delta) end
  end)
  f.SyncScale = sync
end

---------------------------------------------------------------------------
-- Ventana
---------------------------------------------------------------------------
local function buildTab(parent, id)
  local b = CreateFrame("Button", nil, parent)
  b:SetHeight(30)
  local plate = threeSlice(b, 128, 12, 10)
  local fs = label(b, 14, INK_SOFT)
  fs:SetPoint("CENTER")
  fs:SetText(T("tab_" .. id))
  b:SetWidth(math.max(96, (fs:GetStringWidth() or 60) + 32))
  local hover = false
  function b.Paint()
    local on = current == id
    plate.Row(on and 64 or (hover and 32 or 0))
    fs:SetTextColor(unpack((on or hover) and AMBER or INK_SOFT))
  end
  b:SetScript("OnEnter", function() hover = true; b.Paint() end)
  b:SetScript("OnLeave", function() hover = false; b.Paint() end)
  b:SetScript("OnClick", function()
    if current ~= id then
      if PlaySound then pcall(PlaySound, SOUNDKIT and SOUNDKIT.IG_CHARACTER_INFO_TAB or 841) end
      selectTab(id)
    end
  end)
  tabs[id] = b
  return b
end

local function build()
  local f = CreateFrame("Frame", "DungeonMapsWindow", UIParent)
  frame = f
  f:SetSize(WIDTH, HEIGHT)
  f:SetScale(targetScale(ns.db.windowScale or 1))
  f:SetFrameStrata("DIALOG")
  f:SetToplevel(true)
  f:SetClampedToScreen(true)
  f:EnableMouse(true)
  f:SetMovable(true)
  f:RegisterForDrag("LeftButton")
  f:SetScript("OnDragStart", function(self) self:StartMoving() end)
  f:SetScript("OnDragStop", function(self) self:StopMovingOrSizing(); savePosition(self) end)
  local pos = ns.db.window
  if pos and pos.point then
    f:SetPoint(pos.point, UIParent, pos.rel or pos.point, pos.x or 0, pos.y or 0)
  else
    f:SetPoint("CENTER")
  end
  f:Hide()
  if UISpecialFrames then table.insert(UISpecialFrames, "DungeonMapsWindow") end

  dress(f)

  -- logo de Dungeon Maps (brújula con portal y cinta, tools/make_addon_icon.py) en el centro,
  -- a caballo del borde superior; las pestañas se reparten a sus lados
  local LOGO_SIZE = 172
  local logo = f:CreateTexture(nil, "OVERLAY", nil, 3)
  logo:SetTexture(LOGO)
  logo:SetSize(LOGO_SIZE, LOGO_SIZE)
  logo:SetPoint("TOP", 0, 64)

  local close = CreateFrame("Button", nil, f)
  close:SetSize(26, 26)
  close:SetPoint("TOPRIGHT", -14, -14)
  local closeArt = art(close, "ARTWORK", 96, 160, 32, 32)
  closeArt:SetAllPoints()
  close:SetScript("OnEnter", function() closeArt:SetVertexColor(1, 0.85, 0.6) end)
  close:SetScript("OnLeave", function() closeArt:SetVertexColor(1, 1, 1) end)
  close:SetScript("OnClick", function() f:Hide() end)

  -- pestañas: la mitad a la izquierda del logo y la otra mitad a la derecha
  local half = math.ceil(#TAB_ORDER / 2)
  local left = CreateFrame("Frame", nil, f)
  left:SetHeight(28)
  left:SetPoint("TOPRIGHT", f, "TOP", -LOGO_SIZE / 2 - 8, -66)
  local right = CreateFrame("Frame", nil, f)
  right:SetHeight(28)
  right:SetPoint("TOPLEFT", f, "TOP", LOGO_SIZE / 2 + 8, -66)
  local widths, prev = { 0, 0 }, nil
  for i, id in ipairs(TAB_ORDER) do
    local side = i <= half and 1 or 2
    local row = side == 1 and left or right
    local b = buildTab(row, id)
    if i == 1 or i == half + 1 then
      b:SetPoint("LEFT", row, "LEFT", 0, 0)
    else
      b:SetPoint("LEFT", prev, "RIGHT", 4, 0)
      widths[side] = widths[side] + 4
    end
    widths[side] = widths[side] + b:GetWidth()
    prev = b
  end
  left:SetWidth(widths[1])
  right:SetWidth(widths[2])
  local rule = art(f, "ARTWORK", 128, 176, 128, 16)
  rule:SetHeight(12)
  rule:SetPoint("TOPLEFT", 30, -100)
  rule:SetPoint("TOPRIGHT", -30, -100)

  -- páginas: el atlas ocupa todo; las demás, dos columnas con aire a los lados y entre ellas
  local MARGIN, GAP = 66, 70
  local colW = (WIDTH - 2 * MARGIN - GAP) / 2
  for _, id in ipairs(TAB_ORDER) do
    local page = CreateFrame("Frame", nil, f)
    page:Hide()
    if id == "atlas" then
      page:SetPoint("TOPLEFT", 30, -122)
      page:SetPoint("BOTTOMRIGHT", -30, 58)
      ns.Atlas.Build(page)
    else
      page:SetPoint("TOPLEFT", MARGIN, -136)
      page:SetPoint("BOTTOMRIGHT", -MARGIN, 58)
      local L, R = column(page, 0, colW), column(page, colW + GAP, colW)
      BUILD[id](page, L, R)
      fill[id] = { math.max(L.y, R.y), HEIGHT - 136 - 58 }
    end
    pages[id] = page
  end

  -- barra de abajo: tamaño de la ventana
  local bottom = art(f, "ARTWORK", 128, 176, 128, 16)
  bottom:SetHeight(12)
  bottom:SetPoint("BOTTOMLEFT", 30, 46)
  bottom:SetPoint("BOTTOMRIGHT", -30, 46)
  buildScaleControl(f)
  local hint = label(f, 11, INK_SOFT)
  hint:SetPoint("BOTTOMRIGHT", -32, 28)
  hint:SetText(T("window_scale_hint"))

  f:SetScript("OnShow", function(self)
    self:SetScale(targetScale(ns.db.windowScale or 1))
    if self.SyncScale then self.SyncScale() end
    selectTab(current or (pages[ns.db.lastTab or ""] and ns.db.lastTab) or "atlas")
  end)
end

---------------------------------------------------------------------------
-- Entrada en Opciones > AddOns (una página con un botón que abre la ventana)
---------------------------------------------------------------------------
local function buildSettingsPanel()
  panel = CreateFrame("Frame", "DungeonMapsOptions")
  panel.name = ns.NAME
  local title = panel:CreateFontString(nil, "ARTWORK", "GameFontNormalLarge")
  title:SetPoint("TOPLEFT", 16, -16)
  title:SetText(ns.NAME)
  local sub = panel:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
  sub:SetPoint("TOPLEFT", title, "BOTTOMLEFT", 0, -6)
  sub:SetText(T("opt_subtitle"))
  local open = button(panel, T("open_window"), function()
    if SettingsPanel and SettingsPanel.Close then pcall(SettingsPanel.Close, SettingsPanel) end
    O.Open()
  end)
  open:SetPoint("TOPLEFT", sub, "BOTTOMLEFT", 0, -16)
  panel:SetScript("OnShow", function() end)
  if Settings and Settings.RegisterCanvasLayoutCategory and Settings.RegisterAddOnCategory then
    category = Settings.RegisterCanvasLayoutCategory(panel, ns.NAME)
    Settings.RegisterAddOnCategory(category)
  elseif InterfaceOptions_AddCategory then
    InterfaceOptions_AddCategory(panel)
  end
end

function O.Init()
  -- nombres del menú Teclado del juego (AddOns → Dungeon Maps), ya en el idioma elegido
  BINDING_HEADER_DUNGEONMAPS = ns.NAME
  BINDING_NAME_DUNGEONMAPS_OPTIONS = T("binding_options")
  if not panel then buildSettingsPanel() end
end

function O.Open(tab)
  if not frame then build() end
  if tab and pages[tab] then current = tab end
  frame:Show()
  if tab and pages[tab] then selectTab(tab) end
end

function O.Toggle()
  if frame and frame:IsShown() then frame:Hide() else O.Open() end
end

function O.Close() if frame then frame:Hide() end end

function O.CurrentTab() return frame and frame:IsShown() and current or nil end

function O.IsShown() return frame and frame:IsShown() or false end

-- atajo de teclado (Bindings.xml)
function DungeonMaps_ToggleOptions()
  if frame and frame:IsShown() and current ~= "atlas" then frame:Hide() return end
  O.Open(current ~= "atlas" and current or "general")
end

-- compartimento de addons (botón de addons junto al minimapa)
function DungeonMaps_OnAddonCompartmentClick(_, btn)
  if btn == "RightButton" then ns.Atlas.Toggle() else O.Toggle() end
end

-- alto usado por la columna más larga de una pestaña y alto disponible (para las pruebas)
function O.PageFill(id)
  local f = fill[id]
  if f then return f[1], f[2] end
end
