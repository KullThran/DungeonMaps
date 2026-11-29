-- Dungeon Maps · Atlas (pestaña de la ventana principal)
-- A la izquierda, el listado de instancias con buscador, filtros y una miniatura de cada mapa;
-- a la derecha, la galería de miniaturas grandes o el mapa elegido con tu posición (flecha del
-- juego), el rastro de tus pasos, rosa de los vientos, escala gráfica y las espirales de entrada.
-- Las miniaturas están en Media/PreviewsN.tga (tools/make_previews.py, texturas reales del juego).

local _, ns = ...
local Call, T = ns.Call, ns.T

local A = {}
ns.Atlas = A

local SIDE = 250            -- ancho del índice
local GAP = 16              -- separación entre índice y panel derecho
local CARD_H, CARD_GAP = 30, 2   -- filas del índice: solo el nombre (las imágenes van en la galería)
local HEAD_H = 26
local GCARD_W, GCARD_IMG, GCARD_H, GCARD_GAP = 218, 112, 142, 12
local LOCK_ART = "groupfinder-icon-lock"
local LOCK_FILE = "Interface\\LFGFrame\\UI-LFG-ICON-LOCK"
local BRONZE = { 0.54, 0.42, 0.18 }
local KIND_KEY = { [1] = "dungeons", [2] = "raids", [3] = "battlegrounds" }
local FILTERS = { { id = "all", key = "filter_all" }, { id = 1, key = "dungeons" }, { id = 2, key = "raids" },
                  { id = 3, key = "filter_bg" } }

local UI                    -- piezas de arte de Options.lua (ns.UI)
local page, built
local list, gallery, viewer
local entries = {}          -- { id, map, name, kind, search, card, gcard }
local filter, query = "all", ""
local selected
local canvas, mapArea, marker, arrow, scaleBar, scaleText, mapTitle, mapSub
local maq, compass, hintText -- maqueta 3D (Maqueta.lua), rosa de los vientos y ayuda del ratón
local bossList
local drawer, drawerMode    -- panel de misiones y botín (QuestLoot.lua): "quests", "loot" o nil
local foot = {}
local trail, trailDots = {}, {}
local follow = true
local dragging
-- capas por encima del mapa: la maqueta ocupa varios niveles de marco (ns.Maqueta.LEVELS)
local OVER = 20

-- lienzo activo: la maqueta en 3D, el plano en 2D
local function is3D() return ns.db and ns.db.atlas3d and true or false end
local function view() return is3D() and maq or canvas end

---------------------------------------------------------------------------
-- Piezas
---------------------------------------------------------------------------
local function kindOf(map) return (map.kind == 1 or map.kind == 2) and map.kind or 3 end

local function solid(parent, layer, r, g, b, a, sub)
  local t = parent:CreateTexture(nil, layer, nil, sub or 0)
  t:SetColorTexture(r, g, b, a or 1)
  return t
end

-- filete de 1 px alrededor de un marco
local function outline(f, r, g, b, a, layer)
  local lines = {}
  local function edge(p1, p2, horizontal)
    local t = solid(f, layer or "BORDER", r, g, b, a)
    t:SetPoint(p1); t:SetPoint(p2)
    if horizontal then t:SetHeight(1) else t:SetWidth(1) end
    lines[#lines + 1] = t
  end
  edge("TOPLEFT", "TOPRIGHT", true)
  edge("BOTTOMLEFT", "BOTTOMRIGHT", true)
  edge("TOPLEFT", "BOTTOMLEFT", false)
  edge("TOPRIGHT", "BOTTOMRIGHT", false)
  return function(r2, g2, b2, a2) for _, t in ipairs(lines) do t:SetColorTexture(r2, g2, b2, a2) end end
end

local function circle(parent, layer, size, r, g, b, a)
  local t = parent:CreateTexture(nil, layer)
  t:SetTexture("Interface\\Buttons\\WHITE8X8")
  t:SetVertexColor(r, g, b, a or 1)
  t:SetSize(size, size)
  local m = parent:CreateMaskTexture()
  m:SetTexture("Interface\\CharacterFrame\\TempPortraitAlphaMask", "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
  m:SetAllPoints(t)
  t:AddMaskTexture(m)
  return t
end

-- miniatura de la instancia (o un fondo liso si no hay)
local function setPreview(tex, id)
  local p = ns.Previews and ns.Previews[id]
  local s = ns.PreviewSheet
  if p and s then
    tex:SetTexture("Interface\\AddOns\\DungeonMaps\\Media\\Previews" .. p[1])
    tex:SetTexCoord(p[2] * s.cw / s.w, (p[2] + 1) * s.cw / s.w, p[3] * s.ch / s.h, (p[3] + 1) * s.ch / s.h)
    tex:SetVertexColor(1, 1, 1)
  else
    tex:SetColorTexture(0.08, 0.065, 0.05, 1)
  end
end

-- pantalla de carga de la instancia (Data/LoadScreens.lua), recortada por el centro para llenar
-- w x h sin deformarla; false si no tiene
local function setLoadScreen(tex, id, w, h)
  local ls = ns.LoadScreens and ns.LoadScreens[id]
  if not ls then return false end
  tex:SetTexture(ls[1])
  local img, box = ls[2] or 16 / 9, w / h
  if box > img then
    local f = img / box
    tex:SetTexCoord(0, 1, (1 - f) / 2, (1 + f) / 2)
  else
    local f = box / img
    tex:SetTexCoord((1 - f) / 2, (1 + f) / 2, 0, 1)
  end
  tex:SetVertexColor(1, 1, 1)
  return true
end

-- velo en degradado (oscuro a un lado) para que el texto se lea sobre la imagen
local function fade(parent, layer, orient, a1, a2)
  local t = parent:CreateTexture(nil, layer)
  t:SetColorTexture(1, 1, 1, 1)
  if CreateColor and t.SetGradient then
    t:SetGradient(orient, CreateColor(0, 0, 0, a1), CreateColor(0, 0, 0, a2))
  else
    t:SetColorTexture(0, 0, 0, (a1 + a2) / 2)
  end
  return t
end

-- botón de piedra con texto cambiable
local function plateButton(parent, onClick)
  local b = CreateFrame("Button", nil, parent)
  b:SetHeight(28)
  local plate = UI.threeSlice(b, 128, 12, 10)
  plate.Row(192)
  local fs = UI.label(b, 12, UI.INK)
  fs:SetPoint("CENTER")
  function b:SetLabel(text)
    fs:SetText(text)
    self:SetWidth(math.max(96, (fs:GetStringWidth() or 60) + 32))
  end
  -- encendido: queda en ámbar (pestañas de misiones y botín)
  function b:SetActive(on)
    self.active = on and true or false
    plate.Row(on and 224 or 192)
    fs:SetTextColor(unpack(on and UI.AMBER or UI.INK))
  end
  b:SetScript("OnEnter", function() plate.Row(224); fs:SetTextColor(unpack(UI.AMBER)) end)
  b:SetScript("OnLeave", function(self) if not self.active then plate.Row(192); fs:SetTextColor(unpack(UI.INK)) end end)
  b:SetScript("OnClick", function() UI.click(); onClick() end)
  return b
end

-- Botón de Forever (common-button-tertiary-*-c60, partido en tres para estirarlo) con un icono del
-- micromenú a la izquierda y el texto en Friz Quadrata con sombra. Misiones y botín.
local TERTIARY = { normal = "common-button-tertiary-normal-c60", hover = "common-button-tertiary-hover-c60",
  pressed = "common-button-tertiary-pressed-c60", selected = "common-button-tertiary-selected-c60" }
local function sliceAtlas(tex, name, part)
  local info = ns.ForeverArtInfo(name) or (C_Texture and C_Texture.GetAtlasInfo and C_Texture.GetAtlasInfo(name))
  local file = info and (info.file or info.filename)
  if not file then return false end
  local l, r = info.leftTexCoord, info.rightTexCoord
  local cap = (r - l) * 0.34
  if part == "L" then r = l + cap elseif part == "R" then l = r - cap else l, r = l + cap, r - cap end
  tex:SetTexture(file)
  tex:SetTexCoord(l, r, info.topTexCoord, info.bottomTexCoord)
  return true
end

-- icono: un atlas, o { atlas, {x0, y0, x1, y1} recorte en fracciones, archivo de respaldo }
local function setIcon(tex, spec)
  if type(spec) == "string" then spec = { spec } end
  local info = ns.ForeverArtInfo(spec[1]) or (C_Texture and C_Texture.GetAtlasInfo and C_Texture.GetAtlasInfo(spec[1]))
  local file = info and (info.file or info.filename)
  if file then
    local l, r, t, b = info.leftTexCoord, info.rightTexCoord, info.topTexCoord, info.bottomTexCoord
    local c = spec[2] or { 0, 0, 1, 1 }
    tex:SetTexture(file)
    tex:SetTexCoord(l + (r - l) * c[1], l + (r - l) * c[3], t + (b - t) * c[2], t + (b - t) * c[4])
    return true
  end
  if spec[3] then tex:SetTexture(spec[3]); return true end
  return false
end

-- la bolsita del cursor al despojar (sin la punta de la flecha) y el libro de misiones del micromenú
local LOOT_ICON = { "cursor_lootall_128", { 0.19, 0.19, 0.97, 0.97 }, "Interface\\CURSOR\\LootAll" }
local QUEST_ICON = "questlog-up-c60"

local function foreverButton(parent, iconAtlas, onClick)
  local H = 36
  local b = CreateFrame("Button", nil, parent)
  b:SetHeight(H)
  local L = b:CreateTexture(nil, "BACKGROUND")
  local C = b:CreateTexture(nil, "BACKGROUND")
  local R = b:CreateTexture(nil, "BACKGROUND")
  local cap = math.floor(H * 46 / 34 * 0.34 + 0.5)
  L:SetPoint("TOPLEFT"); L:SetPoint("BOTTOMLEFT"); L:SetWidth(cap)
  R:SetPoint("TOPRIGHT"); R:SetPoint("BOTTOMRIGHT"); R:SetWidth(cap)
  C:SetPoint("TOPLEFT", L, "TOPRIGHT"); C:SetPoint("BOTTOMRIGHT", R, "BOTTOMLEFT")
  local forever = sliceAtlas(L, TERTIARY.normal, "L")
  local plate
  if not forever then                       -- sin los atlas de Forever, la placa de siempre
    L:Hide(); C:Hide(); R:Hide()
    plate = UI.threeSlice(b, 128, 12, 10)
    plate.Row(192)
  end
  local function look(state)
    if forever then
      local n = TERTIARY[state] or TERTIARY.normal
      sliceAtlas(L, n, "L"); sliceAtlas(C, n, "C"); sliceAtlas(R, n, "R")
    else
      plate.Row((state == "normal") and 192 or 224)
    end
  end
  local icon = b:CreateTexture(nil, "ARTWORK")
  icon:SetSize(26, 26)
  icon:SetPoint("LEFT", 10, 0)
  local hasIcon = setIcon(icon, iconAtlas)
  icon:SetShown(hasIcon and true or false)
  local fs = b:CreateFontString(nil, "OVERLAY")
  fs:SetFont(ns.FONT_TEXT or "Fonts\\FRIZQT__.TTF", 15, "")
  fs:SetShadowOffset(1, -1)
  fs:SetShadowColor(0, 0, 0, 1)
  fs:SetPoint("LEFT", hasIcon and icon or b, hasIcon and "RIGHT" or "LEFT", hasIcon and 6 or 14, 0)
  fs:SetTextColor(unpack(UI.GOLD or { 1, 0.82, 0 }))
  function b:SetLabel(text)
    fs:SetText(text)
    self:SetWidth(math.max(110, (fs:GetStringWidth() or 60) + (hasIcon and 54 or 28) + 12))
  end
  function b:SetActive(on)
    self.active = on and true or false
    look(on and "selected" or "normal")
    if on then fs:SetTextColor(1, 1, 1) else fs:SetTextColor(unpack(UI.GOLD or { 1, 0.82, 0 })) end
  end
  b:SetScript("OnEnter", function(self) if not self.active then look("hover") end end)
  b:SetScript("OnLeave", function(self) look(self.active and "selected" or "normal") end)
  b:SetScript("OnMouseDown", function() look("pressed") end)
  b:SetScript("OnMouseUp", function(self) look(self.active and "selected" or "normal") end)
  b:SetScript("OnClick", function() UI.click(); onClick() end)
  look("normal")
  return b
end

-- Panel con desplazamiento vertical: rueda, barra fina de ámbar que se puede arrastrar.
local function scrollPanel(parent)
  local sf = CreateFrame("ScrollFrame", nil, parent)
  local child = CreateFrame("Frame", nil, sf)
  child:SetSize(1, 1)
  sf:SetScrollChild(child)
  sf:EnableMouseWheel(true)
  local track = solid(parent, "ARTWORK", 0, 0, 0, 0.45)
  track:SetWidth(4)
  track:SetPoint("TOPRIGHT", sf, "TOPRIGHT", 8, 0)
  track:SetPoint("BOTTOMRIGHT", sf, "BOTTOMRIGHT", 8, 0)
  local thumb = CreateFrame("Button", nil, parent)
  thumb:SetWidth(8)
  local tt = solid(thumb, "OVERLAY", UI.AMBER[1], UI.AMBER[2], UI.AMBER[3], 0.75)
  tt:SetPoint("TOPLEFT", 2, 0); tt:SetPoint("BOTTOMRIGHT", -2, 0)
  local o = { frame = sf, child = child, height = 0 }

  local function maxScroll() return math.max(0, o.height - (sf:GetHeight() or 0)) end
  local function paint()
    local h = sf:GetHeight() or 0
    local m = maxScroll()
    if m <= 0 or h <= 0 then thumb:Hide(); track:Hide() return end
    thumb:Show(); track:Show()
    local th = math.max(24, h * h / o.height)
    thumb:SetHeight(th)
    thumb:ClearAllPoints()
    thumb:SetPoint("TOP", track, "TOP", 0, -((sf:GetVerticalScroll() or 0) / m) * (h - th))
  end
  function o.SetScroll(v)
    sf:SetVerticalScroll(math.max(0, math.min(maxScroll(), v)))
    paint()
  end
  function o.SetContentHeight(hh)
    o.height = hh
    child:SetHeight(math.max(1, hh))
    o.SetScroll(sf:GetVerticalScroll() or 0)
  end
  sf:SetScript("OnMouseWheel", function(_, delta)
    if IsControlKeyDown and IsControlKeyDown() and ns.Options.WheelScale then
      ns.Options.WheelScale(delta) return
    end
    o.SetScroll((sf:GetVerticalScroll() or 0) - delta * 64)
  end)
  sf:SetScript("OnSizeChanged", function(self, w) child:SetWidth(w or self:GetWidth() or 1); paint() end)
  thumb:SetScript("OnMouseDown", function(self)
    local _, cy = GetCursorPosition()
    local start = sf:GetVerticalScroll() or 0
    self:SetScript("OnUpdate", function()
      local _, y = GetCursorPosition()
      local s = self:GetEffectiveScale()
      local h = sf:GetHeight() or 1
      local room = math.max(1, h - self:GetHeight())
      o.SetScroll(start + (cy - y) / s * maxScroll() / room)
    end)
  end)
  thumb:SetScript("OnMouseUp", function(self) self:SetScript("OnUpdate", nil) end)
  thumb:SetScript("OnHide", function(self) self:SetScript("OnUpdate", nil) end)
  o.Paint = paint
  return o
end

-- instancia que no consta en Forever (Data/LoadScreens.lua, ns.ForeverConfirmed)
local function unconfirmed(id) return ns.ForeverConfirmed and not ns.ForeverConfirmed[id] or false end

-- candado de Forever (o el del buscador de grupos)
local function lockIcon(parent, layer, size)
  local t = parent:CreateTexture(nil, layer or "OVERLAY")
  t:SetSize(size * 63 / 76, size)
  if not ns.SetForeverArt(t, LOCK_ART) then t:SetTexture(LOCK_FILE) end
  return t
end

local function lockTooltip(owner)
  UI.tooltip(owner, T("unconfirmed"), T("unconfirmed_tip"))
end

---------------------------------------------------------------------------
-- Datos
---------------------------------------------------------------------------
local function collect()
  wipe(entries)
  for id, m in pairs(ns.Maps or {}) do
    local name = ns.MapName(m)
    entries[#entries + 1] = { id = id, map = m, name = name, kind = kindOf(m), locked = unconfirmed(id),
      search = (name .. " " .. (m.name or "")):lower() }
  end
  table.sort(entries, function(a, b)
    if a.kind ~= b.kind then return a.kind < b.kind end
    return a.name < b.name
  end)
end

local function visible(e)
  if filter ~= "all" and e.kind ~= filter then return false end
  if query ~= "" and not e.search:find(query, 1, true) then return false end
  return true
end

---------------------------------------------------------------------------
-- Listado (izquierda)
---------------------------------------------------------------------------
local hereID


local function paintCard(e)
  local c = e.card
  if not c then return end
  local on, here = selected == e.id, hereID == e.id
  c.bar:SetShown(on or c.hover)
  c.bar:SetAlpha(on and 1 or 0.5)
  local soft = e.locked and not (on or c.hover)
  c.name:SetTextColor(unpack((on or c.hover) and UI.AMBER or (soft and UI.INK_SOFT or UI.INK)))
  c.here:SetShown(here)
  if e.gcard then
    local g = e.gcard
    g.edge(UI.AMBER[1], UI.AMBER[2], UI.AMBER[3], (g.hover or here) and 0.9 or 0)
    g.name:SetTextColor(unpack((g.hover or here) and UI.AMBER or UI.INK))
    g.here:SetShown(here)
  end
end

-- fila del índice: solo el nombre (las imágenes están en la galería), la franja de selección de
-- las opciones de Forever, "aquí" si estás dentro y el candado si no consta en Forever
local function buildCard(parent, e)
  local c = CreateFrame("Button", nil, parent)
  c:SetSize(SIDE - 12, CARD_H)
  c.bar = c:CreateTexture(nil, "BACKGROUND")
  c.bar:SetAllPoints()
  if not ns.SetForeverArt(c.bar, "options_list_hover-c60") then c.bar:SetColorTexture(0.95, 0.78, 0.4, 0.16) end
  c.bar:Hide()
  local right = -8
  if e.locked then
    local lock = lockIcon(c, "OVERLAY", 16)
    lock:SetPoint("RIGHT", right, 0)
    right = right - 20
  end
  c.here = UI.label(c, 11, UI.AMBER)
  c.here:SetPoint("RIGHT", right, 0)
  c.here:SetJustifyH("RIGHT")
  c.here:SetText(T("here_now"))
  c.here:Hide()
  c.name = UI.label(c, 13, UI.INK)
  c.name:SetPoint("LEFT", 10, 0)
  c.name:SetPoint("RIGHT", right - 4, 0)
  c.name:SetJustifyH("LEFT")
  if c.name.SetWordWrap then c.name:SetWordWrap(false) end
  c.name:SetText(e.name)
  c:SetScript("OnEnter", function() c.hover = true; paintCard(e) end)
  c:SetScript("OnLeave", function() c.hover = false; paintCard(e) end)
  c:SetScript("OnClick", function() UI.click(); A.Select(e.id) end)
  if e.locked then lockTooltip(c) end
  e.card = c
end

local function buildGalleryCard(parent, e)
  local g = CreateFrame("Button", nil, parent)
  g:SetSize(GCARD_W, GCARD_H)
  local img = g:CreateTexture(nil, "ARTWORK")
  img:SetSize(GCARD_W, GCARD_IMG)
  img:SetPoint("TOP")
  -- la pantalla de carga y, en la esquina, la planta
  if setLoadScreen(img, e.id, GCARD_W, GCARD_IMG) then
    local inset = g:CreateTexture(nil, "ARTWORK", nil, 2)
    inset:SetSize(84, 42)
    inset:SetPoint("BOTTOMRIGHT", img, "BOTTOMRIGHT", -6, 6)
    setPreview(inset, e.id)
    local insetF = CreateFrame("Frame", nil, g)
    insetF:SetAllPoints(inset)
    outline(insetF, BRONZE[1], BRONZE[2], BRONZE[3], 0.95, "OVERLAY")
  else
    setPreview(img, e.id)
  end
  local frameF = CreateFrame("Frame", nil, g)
  frameF:SetAllPoints(img)
  outline(frameF, BRONZE[1], BRONZE[2], BRONZE[3], 0.9, "OVERLAY")
  local glowF = CreateFrame("Frame", nil, g)
  glowF:SetPoint("TOPLEFT", img, "TOPLEFT", -2, 2)
  glowF:SetPoint("BOTTOMRIGHT", img, "BOTTOMRIGHT", 2, -2)
  g.edge = outline(glowF, UI.AMBER[1], UI.AMBER[2], UI.AMBER[3], 0, "OVERLAY")
  local shine = g:CreateTexture(nil, "HIGHLIGHT")
  shine:SetAllPoints(img)
  shine:SetColorTexture(1, 0.85, 0.5, 0.08)
  g.name = UI.label(g, 12, UI.INK)
  g.name:SetPoint("TOPLEFT", img, "BOTTOMLEFT", 2, -6)
  g.name:SetPoint("TOPRIGHT", img, "BOTTOMRIGHT", -2, -6)
  g.name:SetJustifyH("CENTER")
  g.name:SetText(e.name)
  g.here = UI.label(g, 10, UI.AMBER)
  g.here:SetPoint("TOPRIGHT", img, "TOPRIGHT", -6, -5)
  g.here:SetText(T("here_now"))
  g.here:Hide()
  if e.locked then
    -- sin confirmar en Forever: la imagen apagada y el candado en la esquina
    img:SetDesaturated(true)
    img:SetVertexColor(0.6, 0.6, 0.6)
    local badge = lockIcon(frameF, "OVERLAY", 30)
    badge:SetPoint("TOPLEFT", img, "TOPLEFT", 6, -6)
    lockTooltip(g)
  end
  g:SetScript("OnEnter", function() g.hover = true; paintCard(e) end)
  g:SetScript("OnLeave", function() g.hover = false; paintCard(e) end)
  g:SetScript("OnClick", function() UI.click(); A.Select(e.id) end)
  e.gcard = g
end

local headers = { list = {}, gallery = {} }
local function header(kind, where, parent)
  local h = headers[where][kind]
  if not h then
    h = CreateFrame("Frame", nil, parent)
    h:SetHeight(HEAD_H)
    local fs = UI.label(h, 14, UI.AMBER, ns.FONT_TITLE)
    fs:SetPoint("BOTTOMLEFT", 2, 8)
    fs:SetText(T(KIND_KEY[kind]))
    h.count = UI.label(h, 10, UI.INK_SOFT)
    h.count:SetPoint("BOTTOMRIGHT", -4, 9)
    local rule = UI.art(h, "ARTWORK", 128, 176, 128, 16)
    rule:SetHeight(10)
    rule:SetPoint("BOTTOMLEFT", -2, 0)
    rule:SetPoint("BOTTOMRIGHT", 0, 0)
    headers[where][kind] = h
  end
  return h
end

local function layoutList()
  local y = 0
  local counts = {}
  for _, e in ipairs(entries) do if visible(e) then counts[e.kind] = (counts[e.kind] or 0) + 1 end end
  local lastKind
  for _, h in pairs(headers.list) do h:Hide() end
  for _, h in pairs(headers.gallery) do h:Hide() end
  -- listado
  for _, e in ipairs(entries) do
    if visible(e) then
      if e.kind ~= lastKind then
        local h = header(e.kind, "list", list.child)
        h:ClearAllPoints()
        h:SetPoint("TOPLEFT", list.child, "TOPLEFT", 0, -y)
        h:SetPoint("RIGHT", list.child, "LEFT", SIDE - 12, 0)
        h.count:SetText(counts[e.kind])
        h:Show()
        y = y + HEAD_H + 6
        lastKind = e.kind
      end
      e.card:ClearAllPoints()
      e.card:SetPoint("TOPLEFT", list.child, "TOPLEFT", 0, -y)
      e.card:Show()
      y = y + CARD_H + CARD_GAP
    else
      e.card:Hide()
    end
    paintCard(e)
  end
  list.SetContentHeight(y)
  list.empty:SetShown(y == 0)

  -- galería
  local cols = 3
  local gy, col = 0, 0
  lastKind = nil
  for _, e in ipairs(entries) do
    if visible(e) then
      if e.kind ~= lastKind then
        if col > 0 then gy = gy + GCARD_H + GCARD_GAP; col = 0 end
        local h = header(e.kind, "gallery", gallery.child)
        h:ClearAllPoints()
        h:SetPoint("TOPLEFT", gallery.child, "TOPLEFT", 0, -gy)
        h:SetPoint("RIGHT", gallery.child, "LEFT", cols * GCARD_W + (cols - 1) * GCARD_GAP, 0)
        h.count:SetText(counts[e.kind])
        h:Show()
        gy = gy + HEAD_H + 10
        lastKind = e.kind
      end
      e.gcard:ClearAllPoints()
      e.gcard:SetPoint("TOPLEFT", gallery.child, "TOPLEFT", col * (GCARD_W + GCARD_GAP), -gy)
      e.gcard:Show()
      col = col + 1
      if col >= cols then col = 0; gy = gy + GCARD_H + GCARD_GAP end
    else
      e.gcard:Hide()
    end
  end
  if col > 0 then gy = gy + GCARD_H end
  gallery.SetContentHeight(gy)
end

local function buildSearch(parent)
  local box = CreateFrame("EditBox", "DungeonMapsAtlasSearch", parent)
  box:SetSize(SIDE, 28)
  box:SetPoint("TOPLEFT")
  box:SetAutoFocus(false)
  box:SetFont(ns.FONT_TEXT, 12, "")
  box:SetTextColor(unpack(UI.INK))
  box:SetTextInsets(28, 10, 0, 0)
  box:SetMaxLetters(40)
  local plate = UI.threeSlice(box, 0, 12, 10)
  plate.Row(192)
  -- lupa dibujada: aro y mango
  local lens = circle(box, "OVERLAY", 11, UI.AMBER[1], UI.AMBER[2], UI.AMBER[3], 0.9)
  lens:SetPoint("LEFT", 9, 1)
  local hole = circle(box, "OVERLAY", 7, 0.07, 0.065, 0.06, 1)
  hole:SetPoint("CENTER", lens, "CENTER")
  local handle = box:CreateLine(nil, "OVERLAY")
  handle:SetColorTexture(UI.AMBER[1], UI.AMBER[2], UI.AMBER[3], 0.9)
  handle:SetThickness(2)
  handle:SetStartPoint("CENTER", lens, 4, -4)
  handle:SetEndPoint("CENTER", lens, 8, -8)
  local hint = UI.label(box, 12, UI.INK_SOFT)
  hint:SetPoint("LEFT", 28, 0)
  hint:SetText(T("search"))
  local clear = CreateFrame("Button", nil, box)
  clear:SetSize(18, 18)
  clear:SetPoint("RIGHT", -6, 0)
  local x = UI.label(clear, 14, UI.INK_SOFT)
  x:SetPoint("CENTER")
  x:SetText("×")
  clear:SetScript("OnClick", function() box:SetText(""); box:ClearFocus() end)
  clear:SetScript("OnEnter", function() x:SetTextColor(unpack(UI.AMBER)) end)
  clear:SetScript("OnLeave", function() x:SetTextColor(unpack(UI.INK_SOFT)) end)
  local function sync()
    local t = box:GetText() or ""
    hint:SetShown(t == "" and not box:HasFocus())
    clear:SetShown(t ~= "")
  end
  box:SetScript("OnTextChanged", function(self)
    query = (self:GetText() or ""):lower():match("^%s*(.-)%s*$") or ""
    sync()
    list.SetScroll(0); gallery.SetScroll(0)
    layoutList()
  end)
  box:SetScript("OnEditFocusGained", sync)
  box:SetScript("OnEditFocusLost", sync)
  box:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
  box:SetScript("OnEnterPressed", function(self)
    self:ClearFocus()
    -- Intro abre la primera instancia que coincida
    for _, e in ipairs(entries) do if visible(e) then A.Select(e.id) break end end
  end)
  sync()
  return box
end

local chips = {}
local function buildChips(parent, below)
  local prev
  local total = 0
  for _, f in ipairs(FILTERS) do
    local b = CreateFrame("Button", nil, parent)
    b:SetHeight(24)
    local plate = UI.threeSlice(b, 128, 12, 8)
    local fs = UI.label(b, 11, UI.INK_SOFT)
    fs:SetPoint("CENTER")
    fs:SetText(T(f.key))
    b:SetWidth((fs:GetStringWidth() or 40) + 22)
    function b.Paint()
      local on = filter == f.id
      plate.Row(on and 64 or (b.hover and 32 or 0))
      fs:SetTextColor(unpack((on or b.hover) and UI.AMBER or UI.INK_SOFT))
    end
    b:SetScript("OnEnter", function() b.hover = true; b.Paint() end)
    b:SetScript("OnLeave", function() b.hover = false; b.Paint() end)
    b:SetScript("OnClick", function()
      UI.click()
      filter = f.id
      for _, c in ipairs(chips) do c.Paint() end
      list.SetScroll(0); gallery.SetScroll(0)
      layoutList()
    end)
    if prev then b:SetPoint("LEFT", prev, "RIGHT", 4, 0) else b:SetPoint("TOPLEFT", below, "BOTTOMLEFT", 0, -6) end
    total = total + b:GetWidth() + (prev and 4 or 0)
    prev = b
    chips[#chips + 1] = b
    b.Paint()
  end
  -- si no caben, se estrechan por igual
  if total > SIDE then
    local k = (SIDE - 4 * (#chips - 1)) / (total - 4 * (#chips - 1))
    for _, c in ipairs(chips) do c:SetWidth(c:GetWidth() * k) end
  end
  return chips[1]
end

---------------------------------------------------------------------------
-- Visor del mapa (derecha)
---------------------------------------------------------------------------
local function buildCompass(parent)
  local c = CreateFrame("Frame", nil, parent)
  c:SetSize(64, 64)
  c:SetPoint("BOTTOMRIGHT", parent, "BOTTOMRIGHT", -14, 14)
  c:SetFrameLevel(parent:GetFrameLevel() + OVER + 6)
  local function spoke(ang, len, thick, red)
    local l = c:CreateLine(nil, "OVERLAY")
    local col = red and { 0.9, 0.2, 0.15 } or ns.PAPER
    l:SetColorTexture(col[1], col[2], col[3], 0.9)
    l:SetThickness(thick)
    l:SetStartPoint("CENTER", c, 0, 0)
    l:SetEndPoint("CENTER", c, math.sin(ang) * len, math.cos(ang) * len)
  end
  for k = 0, 7 do
    local ang = k * math.pi / 4
    local cardinal = k % 2 == 0
    spoke(ang, cardinal and 26 or 14, cardinal and 2 or 1, k == 0)
  end
  local hub = circle(c, "OVERLAY", 7, ns.PAPER[1], ns.PAPER[2], ns.PAPER[3], 1)
  hub:SetPoint("CENTER")
  local n = UI.label(c, 13, ns.PAPER, ns.FONT_TITLE)
  n:SetPoint("BOTTOM", c, "TOP", 0, -2)
  n:SetText("N")
  return c
end

local function buildScaleBar(parent)
  local bar = CreateFrame("Frame", nil, parent)
  bar:SetSize(120, 20)
  bar:SetPoint("BOTTOMLEFT", parent, "BOTTOMLEFT", 16, 14)
  bar:SetFrameLevel(parent:GetFrameLevel() + OVER + 6)
  bar.segments = {}
  for i = 1, 4 do
    local seg = solid(bar, "OVERLAY", ns.PAPER[1], ns.PAPER[2], ns.PAPER[3], i % 2 == 1 and 0.9 or 0.3)
    seg:SetHeight(5)
    bar.segments[i] = seg
  end
  scaleText = UI.label(bar, 11, ns.PAPER)
  scaleText:SetPoint("BOTTOMLEFT", bar, "BOTTOMLEFT", 0, 8)
  return bar
end

local NICE = { 5, 10, 20, 25, 50, 100, 200, 250, 500, 1000 }
local function updateScaleBar()
  local target = 110 / canvas.scale
  local yd = NICE[#NICE]
  for _, v in ipairs(NICE) do if v >= target * 0.6 then yd = v break end end
  local segW = yd * canvas.scale / 4
  for i, seg in ipairs(scaleBar.segments) do
    seg:ClearAllPoints()
    seg:SetPoint("BOTTOMLEFT", scaleBar, "BOTTOMLEFT", (i - 1) * segW, 0)
    seg:SetWidth(segW)
  end
  scaleText:SetText(T("yards", yd))
end

local function trailDot(i)
  local d = trailDots[i]
  if not d then
    d = circle(mapArea.dots, "OVERLAY", 4, 1, 0.86, 0.45, 0.8)
    trailDots[i] = d
  end
  return d
end

local function fitMap()
  local map = canvas.map
  if not map then return end
  if maq and maq.map == map then
    maq:SetView(ns.Maqueta.DEFAULT_YAW, ns.Maqueta.DEFAULT_PITCH)
    maq:Fit()
  end
  local b = map.focus or map.bounds   -- la parte propia de la instancia, sin el exterior
  local aw, ah = mapArea:GetWidth() or 600, mapArea:GetHeight() or 400
  canvas.ox, canvas.oy = (b[1] + b[3]) / 2, (b[2] + b[4]) / 2
  canvas.scale = math.min(aw / math.max(10, b[3] - b[1]), ah / math.max(10, b[4] - b[2])) * 0.92
end

local function updateFooter()
  foot.floors:SetLabel(ns.db.floors == "all" and T("all_floors") or T("my_floor"))
  foot.follow:SetLabel(follow and T("following") or T("follow_me"))
  foot.trail:SetLabel(ns.db.trail ~= false and T("trail_on") or T("trail_off"))
  foot.follow:SetShown(hereID ~= nil and hereID == selected)
  foot.view:SetLabel(is3D() and T("view_2d") or T("view_3d"))
  if hintText then
    hintText:SetText(is3D() and T("hint_3d") or T("hint"))
    -- con el panel de misiones o de botín encima, la ayuda del mapa no asoma bajo su pie
    hintText:SetShown(not drawerMode)
  end
  local nq = selected and ns.QuestLoot.Count(selected) or 0
  foot.quests:SetLabel(nq > 0 and T("ql_quests_n", nq) or T("ql_quests"))
  foot.loot:SetLabel(T("ql_loot"))
  foot.quests:SetActive(drawerMode == "quests")
  foot.loot:SetActive(drawerMode == "loot")
  -- con el panel abierto, la rosa de los vientos se aparta a su izquierda
  if compass then
    compass:ClearAllPoints()
    compass:SetPoint("BOTTOMRIGHT", mapArea, "BOTTOMRIGHT", drawerMode and -(drawer:GetWidth() + 4) or -14, 14)
  end
  if compass then compass:SetShown(not is3D()) end
  if scaleBar then scaleBar:SetShown(not is3D()) end
end

-- abre o cierra el panel de misiones o de botín ("quests"/"loot"); el mismo otra vez lo cierra
local function toggleDrawer(mode)
  drawerMode = (drawerMode ~= mode) and mode or nil
  drawer:SetMap(selected)
  drawer:SetMode(drawerMode)
  updateFooter(); A.Redraw()
end

local function buildViewer(parent)
  viewer = CreateFrame("Frame", nil, parent)
  viewer:SetAllPoints()
  mapTitle = UI.label(viewer, 20, UI.AMBER, ns.FONT_TITLE)
  mapTitle:SetPoint("TOPLEFT", 2, -2)
  mapSub = UI.label(viewer, 11, UI.INK_SOFT)
  mapSub:SetPoint("TOPLEFT", mapTitle, "BOTTOMLEFT", 0, -3)

  mapArea = CreateFrame("Frame", "DungeonMapsAtlasMap", viewer)
  mapArea:SetPoint("TOPLEFT", 0, -48)
  mapArea:SetPoint("BOTTOMRIGHT", 0, 38)
  mapArea:SetClipsChildren(true)
  mapArea:EnableMouse(true)
  mapArea:EnableMouseWheel(true)
  local dark = mapArea:CreateTexture(nil, "BACKGROUND", nil, -8)
  dark:SetAllPoints()
  dark:SetColorTexture(0.035, 0.03, 0.028, 0.92)
  local edgeF = CreateFrame("Frame", nil, viewer)
  edgeF:SetAllPoints(mapArea)
  edgeF:SetFrameLevel(mapArea:GetFrameLevel() + OVER + 9)
  outline(edgeF, BRONZE[1], BRONZE[2], BRONZE[3], 0.9, "OVERLAY")
  canvas = ns.Canvas.New(mapArea, "paper")
  canvas.frame:SetAllPoints(mapArea)
  maq = ns.Maqueta.New(mapArea)
  maq.frame:SetAllPoints(mapArea)
  maq.frame:SetFrameLevel(mapArea:GetFrameLevel() + 1)
  maq.frame:Hide()
  bossList = ns.BossList.Attach(mapArea, "paper")
  bossList:SetFrameLevel(mapArea:GetFrameLevel() + OVER + 10)
  mapArea.dots = CreateFrame("Frame", nil, mapArea)
  mapArea.dots:SetAllPoints(mapArea)
  mapArea.dots:SetFrameLevel(mapArea:GetFrameLevel() + OVER + 3)
  marker = CreateFrame("Frame", nil, mapArea)
  marker:SetSize(1, 1)
  marker:SetFrameLevel(mapArea:GetFrameLevel() + OVER + 8)
  arrow = ns.NewPlayerArrow(marker, "map", 30)
  compass = buildCompass(mapArea)
  scaleBar = buildScaleBar(mapArea)
  local hintHolder = CreateFrame("Frame", nil, mapArea)
  hintHolder:SetAllPoints(mapArea)
  hintHolder:SetFrameLevel(mapArea:GetFrameLevel() + OVER + 7)
  local hint = UI.label(hintHolder, 10, ns.PAPER)
  hint:SetPoint("BOTTOM", mapArea, "BOTTOM", 0, 8)
  hint:SetAlpha(0.7)
  hint:SetText(T("hint"))
  hintText = hint

  mapArea:SetScript("OnMouseWheel", function(_, delta)
    if IsControlKeyDown and IsControlKeyDown() and ns.Options.WheelScale then
      ns.Options.WheelScale(delta) return
    end
    local cx, cy = GetCursorPosition()
    local s = mapArea:GetEffectiveScale()
    local mx, my = mapArea:GetCenter()
    local dx, dy = cx / s - mx, my - cy / s
    local v = view()
    local wx, wy = v:Unproject(dx, dy)
    v.scale = math.max(0.15, math.min(12, v.scale * (delta > 0 and 1.25 or 0.8)))
    if v == maq then
      local nx, ny = v:Unproject(dx, dy)
      v.ox, v.oy = v.ox + wx - nx, v.oy + wy - ny
    else
      v.ox, v.oy = wx - dx / v.scale, wy - dy / v.scale
    end
    if follow then follow = false; updateFooter() end
    A.Redraw()
  end)
  mapArea:SetScript("OnMouseDown", function(_, button)
    if button == "LeftButton" then
      local cx, cy = GetCursorPosition()
      local v = view()
      local pan = v ~= maq or (IsShiftKeyDown and IsShiftKeyDown())
      dragging = { cx, cy, v.ox, v.oy, v.yaw, v.pitch, pan = pan }
    elseif button == "RightButton" then
      fitMap(); A.Redraw()
    end
  end)
  mapArea:SetScript("OnMouseUp", function() dragging = nil end)
  mapArea:SetScript("OnHide", function() dragging = nil end)

  foot.back = plateButton(viewer, function() A.Select(nil) end)
  foot.back:SetLabel("« " .. T("gallery"))
  foot.back:SetPoint("BOTTOMLEFT", 0, 0)
  foot.view = plateButton(viewer, function() A.Set3D(not is3D()) end)
  foot.view:SetPoint("LEFT", foot.back, "RIGHT", 6, 0)
  foot.floors = plateButton(viewer, function()
    ns.db.floors = (ns.db.floors == "all") and "mine" or "all"
    updateFooter(); A.Redraw()
    if ns.WorldMapLayer and ns.WorldMapLayer.Update then ns.WorldMapLayer.Update() end
  end)
  foot.trail = plateButton(viewer, function()
    ns.db.trail = not (ns.db.trail ~= false)
    if ns.db.trail == false then wipe(trail) end
    updateFooter(); A.Redraw()
  end)
  foot.follow = plateButton(viewer, function() follow = true; updateFooter(); A.Redraw() end)
  -- misiones y botín: arriba a la derecha, abren el panel sobre el lado derecho del mapa
  drawer = ns.QuestLoot.AttachDrawer(mapArea, scrollPanel, mapArea:GetFrameLevel() + OVER + 12)
  drawer.onChange = function() A.Redraw() end
  -- en la ficha de una misión, el icono de la mazmorra de un sitio de dentro cierra el panel y
  -- centra el plano en él (ya marcado); "Mostrar en el mapa" de un sitio de fuera abre el mapa del
  -- juego en su zona, con la marca y el punto de ruta
  drawer.onCenter = function(pt)
    if drawerMode then toggleDrawer(drawerMode) end
    if type(pt) == "table" and pt[1] then
      canvas.ox, canvas.oy = pt[1], pt[2]
      if maq then maq.ox, maq.oy = pt[1], pt[2] end
      follow = false
    end
    updateFooter(); A.Redraw()
  end
  drawer.onWorld = function(q, place, role)
    if ns.QuestPin and ns.QuestPin.Show(q, place, role) then
      if ns.Options and ns.Options.Close then ns.Options.Close() end
    end
  end
  foot.loot = foreverButton(viewer, LOOT_ICON, function() toggleDrawer("loot") end)
  foot.loot:SetPoint("TOPRIGHT", viewer, "TOPRIGHT", 0, -7)
  foot.quests = foreverButton(viewer, QUEST_ICON, function() toggleDrawer("quests") end)
  foot.quests:SetPoint("RIGHT", foot.loot, "LEFT", -8, 0)
  mapTitle:SetPoint("TOPRIGHT", foot.quests, "TOPLEFT", -12, 8)
  mapTitle:SetWordWrap(false)
  mapSub:SetPoint("TOPRIGHT", mapTitle, "BOTTOMRIGHT", 0, -3)
  mapSub:SetWordWrap(false)
  foot.trail:SetPoint("BOTTOMRIGHT", 0, 0)
  foot.floors:SetPoint("RIGHT", foot.trail, "LEFT", -6, 0)
  foot.follow:SetPoint("RIGHT", foot.floors, "LEFT", -6, 0)

  viewer:SetScript("OnUpdate", function()
    if dragging then
      local cx, cy = GetCursorPosition()
      local s = mapArea:GetEffectiveScale()
      local v = view()
      local mx, my = (cx - dragging[1]) / s, (cy - dragging[2]) / s
      if not dragging.pan and v == maq then
        v:SetView(dragging[5] - mx * 0.01, dragging[6] - my * 0.008)
      elseif v == maq then
        -- desplazar en el plano: el movimiento de pantalla vuelto a yardas del suelo
        local u, w = -mx / v.scale, my / v.scale / math.max(0.05, math.cos(v.pitch))
        local c, sn = math.cos(v.yaw), math.sin(v.yaw)
        v.ox = dragging[3] + u * c + w * sn
        v.oy = dragging[4] - u * sn + w * c
        if follow then follow = false; updateFooter() end
      else
        v.ox = dragging[3] - mx / v.scale
        v.oy = dragging[4] + my / v.scale
        if follow then follow = false; updateFooter() end
      end
    end
    A.Redraw()
  end)
  viewer:Hide()
end

---------------------------------------------------------------------------
-- Construcción dentro de la pestaña "Atlas" de la ventana (Options.lua)
---------------------------------------------------------------------------
function A.Build(p)
  if built then return end
  built = true
  page = p
  UI = ns.UI
  collect()

  local side = CreateFrame("Frame", nil, page)
  side:SetPoint("TOPLEFT")
  side:SetPoint("BOTTOMLEFT")
  side:SetWidth(SIDE)
  local search = buildSearch(side)
  local firstChip = buildChips(side, search)
  local listArea = CreateFrame("Frame", nil, side)
  listArea:SetPoint("TOPLEFT", firstChip, "BOTTOMLEFT", 0, -8)
  listArea:SetPoint("BOTTOMRIGHT", side, "BOTTOMRIGHT", -10, 0)
  list = scrollPanel(side)
  list.frame:SetAllPoints(listArea)
  list.empty = UI.label(side, 12, UI.INK_SOFT)
  list.empty:SetPoint("TOP", listArea, "TOP", 0, -20)
  list.empty:SetText(T("no_results"))
  list.empty:Hide()

  -- separador vertical de bronce
  local sep = solid(page, "ARTWORK", BRONZE[1], BRONZE[2], BRONZE[3], 0.45)
  sep:SetWidth(1)
  sep:SetPoint("TOPLEFT", side, "TOPRIGHT", GAP / 2, 0)
  sep:SetPoint("BOTTOMLEFT", side, "BOTTOMRIGHT", GAP / 2, 0)

  local right = CreateFrame("Frame", nil, page)
  right:SetPoint("TOPLEFT", side, "TOPRIGHT", GAP, 0)
  right:SetPoint("BOTTOMRIGHT", page, "BOTTOMRIGHT", 0, 0)

  gallery = { root = CreateFrame("Frame", nil, right) }
  gallery.root:SetAllPoints()
  local gTitle = UI.label(gallery.root, 20, UI.AMBER, ns.FONT_TITLE)
  gTitle:SetPoint("TOPLEFT", 2, -2)
  gTitle:SetText(T("atlas_title"))
  gallery.sub = UI.label(gallery.root, 11, UI.INK_SOFT)
  gallery.sub:SetPoint("TOPLEFT", gTitle, "BOTTOMLEFT", 0, -3)
  local gArea = CreateFrame("Frame", nil, gallery.root)
  gArea:SetPoint("TOPLEFT", 0, -48)
  gArea:SetPoint("BOTTOMRIGHT", -10, 0)
  local gs = scrollPanel(gallery.root)
  gs.frame:SetAllPoints(gArea)
  gallery.child, gallery.SetScroll, gallery.SetContentHeight = gs.child, gs.SetScroll, gs.SetContentHeight

  buildViewer(right)
  for _, e in ipairs(entries) do
    buildCard(list.child, e)
    buildGalleryCard(gallery.child, e)
  end
  layoutList()
  page:HookScript("OnShow", function() A.Refresh() end)
end

---------------------------------------------------------------------------
-- Actualización
---------------------------------------------------------------------------
local function pointInQuad(px, py, r)
  local inside = false
  local j = 4
  for i = 1, 4 do
    local xi, yi = r[i * 2 - 1], r[i * 2]
    local xj, yj = r[j * 2 - 1], r[j * 2]
    if ((yi > py) ~= (yj > py)) and (px < (xj - xi) * (py - yi) / (yj - yi) + xi) then inside = not inside end
    j = i
  end
  return inside
end

local function roomName(map, x, y, z)
  -- subzona de los datos del cliente (Data/Zones.lua), en tu idioma
  local area = ns.ZoneLayer.Current(selected, x, y, z)
  if area then return ns.ZoneLayer.Name(selected, area) end
  -- si no, los nombres internos de las salas, que solo están en inglés
  if ns.LOCALE ~= "enUS" then return nil end
  local best, bestVol
  for _, r in ipairs(map.rooms or {}) do
    if z >= r[9] - 4 and z <= r[10] + 4 and pointInQuad(x, y, r) then
      local name = map.names[r[11]]
      if name and name ~= "" then
        local vol = (r[10] - r[9])
        if not bestVol or vol < bestVol then best, bestVol = name, vol end
      end
    end
  end
  return best
end

local lastTrailX, lastTrailY
-- lienzo y lista de jefes del atlas (para las pruebas)
function A.Canvas() return canvas end
function A.Drawer() return drawer end
function A.ToggleDrawer(mode) if built and drawer then toggleDrawer(mode) end end
function A.BossList() return bossList end

-- clic en un jefe de la lista: el mapa se centra en él y deja de seguirte
local function pickBoss(x, y)
  canvas.ox, canvas.oy = x, y
  if maq then maq.ox, maq.oy = x, y end
  follow = false
  A.Redraw()
end

function A.Redraw()
  if not (viewer and viewer:IsVisible() and canvas.map) then return end
  local live = hereID and hereID == selected
  local x, y, z, heading, _, fixed
  if live then x, y, z, heading, _, fixed = ns.Locator.Get() end

  local v = view()
  if v == maq and maq.map ~= canvas.map then
    maq:SetMap(canvas.map)
    maq:SetView(ns.Maqueta.DEFAULT_YAW, ns.Maqueta.DEFAULT_PITCH)
    maq:Fit()
  end
  canvas.frame:SetShown(v == canvas)
  maq.frame:SetShown(v == maq)

  if live and fixed then
    if follow then canvas.ox, canvas.oy = x, y; maq.ox, maq.oy, maq.oz = x, y, z end
    canvas.zFilter = (ns.db.floors ~= "all") and z or nil
    maq.zFilter = canvas.zFilter
    if ns.db.trail ~= false then
      if not lastTrailX or (x - lastTrailX) ^ 2 + (y - lastTrailY) ^ 2 > 9 then
        trail[#trail + 1] = { x, y, z }
        if #trail > 400 then table.remove(trail, 1) end
        lastTrailX, lastTrailY = x, y
      end
    end
    local sub = Call(GetSubZoneText)
    local name = (sub and sub ~= "") and sub or roomName(canvas.map, x, y, z)
    mapSub:SetText(((name and name ~= "") and (name .. "  ·  ") or "") .. ns.Locator.Status())
  else
    canvas.zFilter = nil
    maq.zFilter = nil
    if live then
      mapSub:SetText(ns.Locator.IsRunning() and ns.Locator.Status() or T("locator_off"))
    else
      mapSub:SetText(T(KIND_KEY[kindOf(canvas.map)]) .. "  ·  " .. (hereID and T("other_instance") or T("browsing")))
    end
  end
  v:Layout()
  -- los bordes de subzona son del plano: en la maqueta no se dibujan
  if v ~= canvas then ns.ZoneLayer.HideAll("paper")
  elseif live and fixed then ns.ZoneLayer.Draw("paper", canvas, x, y, z) else ns.ZoneLayer.Draw("paper", canvas) end
  ns.Bosses.Draw("paper", mapArea, v, mapArea:GetFrameLevel() + OVER)
  ns.QuestLoot.Draw("paper", mapArea, v, mapArea:GetFrameLevel() + OVER + 2, nil, selected)
  ns.BossList.Update(bossList, selected, pickBoss)
  if drawer then drawer:SetMap(selected) end
  if live then ns.Allies.Draw("paper", mapArea.dots, v) else ns.Allies.HideAll("paper") end

  local n = 0
  if live and ns.db.trail ~= false then
    for i, p in ipairs(trail) do
      local dx, dy = v:Project(p[1], p[2], p[3])
      n = n + 1
      local d = trailDot(n)
      d:ClearAllPoints()
      d:SetPoint("CENTER", mapArea.dots, "CENTER", dx, -dy)
      d:SetAlpha(0.15 + 0.6 * i / #trail)
      d:Show()
    end
  end
  for i = n + 1, #trailDots do trailDots[i]:Hide() end

  if live and fixed then
    local dx, dy = v:Project(x, y, z)
    marker:ClearAllPoints()
    marker:SetPoint("CENTER", mapArea, "CENTER", dx, -dy)
    -- en la maqueta el mapa está girado: la flecha gira con él
    arrow:SetRotation((heading or 0) - (v == maq and maq.yaw or 0))
    marker:Show()
  else
    marker:Hide()
  end
  if v == canvas then updateScaleBar() end
end

-- vuelve a pintar el listado (instancia actual) y la vista abierta
function A.Refresh()
  if not built then return end
  hereID = ns.CurrentInstance()
  for _, e in ipairs(entries) do paintCard(e) end
  gallery.sub:SetText(hereID and ns.Maps[hereID] and (T("here_now") .. ": " .. ns.MapName(ns.Maps[hereID]))
    or T("choose_place"))
  if selected then updateFooter() end
end

-- abre un mapa en el visor (nil = galería)
function A.Select(id)
  if not built then return end
  local map = id and ns.Maps[id]
  hereID = ns.CurrentInstance()
  if not map then
    selected = nil
    viewer:Hide()
    gallery.root:Show()
    canvas:SetMap(nil)
    if maq then maq:SetMap(nil) end
    A.Refresh()
    return
  end
  gallery.root:Hide()
  viewer:Show()
  if selected ~= id then
    selected = id
    canvas:SetMap(map)
    if is3D() then maq:SetMap(map); maq:SetView(ns.Maqueta.DEFAULT_YAW, ns.Maqueta.DEFAULT_PITCH) end
    wipe(trail); lastTrailX = nil
    follow = true
    fitMap()
    if hereID == id then canvas.scale = math.max(canvas.scale, 2.2) end
    if is3D() then maq:Fit() end
  end
  mapTitle:SetText(ns.MapName(map))
  A.Refresh()
  updateFooter()
  -- que la tarjeta elegida quede a la vista en el listado
  for _, e in ipairs(entries) do
    if e.id == id and e.card:IsShown() then
      local top = -(select(5, e.card:GetPoint(1)) or 0)
      local h = list.frame:GetHeight() or 0
      local cur = list.frame:GetVerticalScroll() or 0
      if top < cur or top + CARD_H > cur + h then list.SetScroll(top - 40) end
      break
    end
  end
  A.Redraw()
end

---------------------------------------------------------------------------
-- API (el atlas vive en la pestaña "atlas" de la ventana)
---------------------------------------------------------------------------
function A.Show(id)
  ns.Options.Open("atlas")
  A.Select(id)
end

function A.ShowIndex()
  ns.Options.Open("atlas")
  A.Select(nil)
end

-- vista 3D (maqueta) o plano; se guarda en db.atlas3d
function A.Set3D(on)
  ns.db.atlas3d = on and true or false
  if not built then return end
  if not on and maq then maq:SetMap(nil) end   -- libera las texturas de la maqueta
  dragging = nil
  updateFooter()
  A.Redraw()
end
function A.Is3D() return is3D() end
function A.Maqueta() return maq end

function A.IsShown()
  return built and ns.Options.CurrentTab() == "atlas" or false
end

function A.Toggle()
  if A.IsShown() then ns.Options.Close() return end
  ns.Options.Open("atlas")
  local id = ns.CurrentInstance()
  if id then A.Select(id) elseif selected then A.Select(selected) else A.Select(nil) end
end

function A.OnInstanceChanged()
  wipe(trail); lastTrailX = nil
  if not built then return end
  local id = ns.CurrentInstance()
  if A.IsShown() and id and id ~= selected then A.Select(id) else A.Refresh() end
end
