-- Dungeon Maps · utilidades comunes
local ADDON, ns = ...

ns.NAME = "Dungeon Maps"
ns.VERSION = "1.2.0"

-- Los datos (Data/*.lua) se cargan antes; si faltan, el addon sigue funcionando sin mapas
ns.Maps = ns.Maps or {}
ns.Anchors = ns.Anchors or {}
ns.BossData = ns.BossData or {}

-- Paleta del cartógrafo
ns.INK       = { 0.24, 0.16, 0.09 }   -- tinta sepia oscura
ns.INK_SOFT  = { 0.42, 0.31, 0.19 }
ns.INK_RED   = { 0.62, 0.09, 0.06 }   -- tinta roja "estás aquí"
ns.PAPER     = { 0.93, 0.86, 0.70 }
ns.PAPER_DK  = { 0.80, 0.70, 0.52 }
ns.SEPIA     = { 0.92, 0.80, 0.58 }   -- tinte para las teselas del juego
ns.FONT_TITLE = ns.FONT_OVERRIDE or "Fonts\\MORPHEUS.TTF"
ns.FONT_TEXT  = ns.FONT_OVERRIDE or "Fonts\\FRIZQT__.TTF"

local issecretvalue = issecretvalue

function ns.IsSecret(v)
  if not issecretvalue then return false end
  local ok, r = pcall(issecretvalue, v)
  return (not ok) or (r and true or false)
end

-- Devuelve v solo si es legible (no secreto)
function ns.Plain(v)
  if ns.IsSecret(v) then return nil end
  return v
end

-- Llama a fn de forma protegida y devuelve solo valores legibles
function ns.Call(fn, ...)
  if type(fn) ~= "function" then return nil end
  local ok, a, b, c, d, e, f, g, h = pcall(fn, ...)
  if not ok then return nil end
  local P = ns.Plain
  return P(a), P(b), P(c), P(d), P(e), P(f), P(g), P(h)
end

function ns.Print(msg, ...)
  if select("#", ...) > 0 then msg = msg:format(...) end
  DEFAULT_CHAT_FRAME:AddMessage("|cffc8a46e[Dungeon Maps]|r " .. msg)
end

-- Mundo (X norte, Y oeste) <-> pantalla del mapa (x este, y sur), en yardas
function ns.WorldToScreen(X, Y) return -Y, -X end
function ns.ScreenToWorld(x, y) return -y, -x end

-- ¿Cae el punto sobre la geometría del mapa? Sobre una pieza (en planta y altura) o sobre una
-- tesela de terreno: la misma regla que inside() de tools/find_bosses.py
function ns.MapContains(map, x, y, z)
  if not (map and x and y) then return false end
  z = z or 0
  for _, t in ipairs(map.terrain or {}) do
    if math.abs(x - t[2]) <= 267 and math.abs(y - t[3]) <= 267 then return true end
  end
  for _, q in ipairs(map.quads or {}) do
    local r = math.max(q[4], q[5]) * 0.75
    if math.abs(x - q[2]) <= r and math.abs(y - q[3]) <= r and z >= q[7] - 12 and z <= q[8] + 12 then return true end
  end
  return false
end

-- Instancia actual con datos de mapa
function ns.CurrentInstance()
  local name, instanceType, _, _, _, _, _, instanceID = ns.Call(GetInstanceInfo)
  if not instanceID or instanceType == "none" or not instanceType then return nil end
  if ns.Maps and ns.Maps[instanceID] then return instanceID, ns.Maps[instanceID], instanceType end
  return nil, nil, instanceType
end

-- Pequeña cola de eventos interna
ns.callbacks = {}
function ns.On(event, fn)
  ns.callbacks[event] = ns.callbacks[event] or {}
  table.insert(ns.callbacks[event], fn)
end
function ns.Fire(event, ...)
  for _, fn in ipairs(ns.callbacks[event] or {}) do
    local ok, err = pcall(fn, ...)
    if not ok and ns.db and ns.db.debug then ns.Print("%s: %s", event, tostring(err)) end
  end
end

-- Flecha del jugador al estilo de la del juego (plateada, contorno oscuro y gema azul),
-- dibujada con líneas y un círculo enmascarado: no depende de ninguna textura del cliente.
-- Rotación: rumbo en radianes (0 = norte, antihorario), igual que GetPlayerFacing.
-- Devuelve un objeto con SetRotation, Show y Hide.
local ARROW_SHAPE = {                  -- puntas en unidades del tamaño (y hacia arriba)
  tip = { 0, 0.50 }, left = { -0.34, -0.40 }, notch = { 0, -0.18 }, right = { 0.34, -0.40 },
}
local function buildPlayerArrow(parent, kind, size)
  local f = CreateFrame("Frame", nil, parent)
  f:SetSize(size, size)
  f:SetPoint("CENTER")
  local sh = ARROW_SHAPE
  local INSET = 0.86                   -- el relleno algo hacia dentro: el contorno lo cubre
  local tipX, tipY = sh.tip[1] * size * INSET, sh.tip[2] * size * INSET
  -- relleno: abanico de líneas desde la punta hasta la base (izquierda -> muesca -> derecha)
  local base = {}
  local N = 7
  for i = 0, N do
    local k = i / N
    base[#base + 1] = { sh.left[1] + (sh.notch[1] - sh.left[1]) * k, sh.left[2] + (sh.notch[2] - sh.left[2]) * k }
  end
  for i = 1, N do
    local k = i / N
    base[#base + 1] = { sh.notch[1] + (sh.right[1] - sh.notch[1]) * k, sh.notch[2] + (sh.right[2] - sh.notch[2]) * k }
  end
  local fill = {}
  for i, b in ipairs(base) do
    local l = f:CreateLine(nil, "OVERLAY", nil, 2)
    -- sombreado: el lado izquierdo un poco más claro, como el arte del juego
    local shade = (b[1] < 0) and 0.95 or 0.78
    l:SetColorTexture(shade, shade, shade * 1.03, 1)
    l:SetThickness(math.max(2, size * 0.075))
    fill[i] = { line = l, x = b[1] * size * INSET, y = b[2] * size * INSET }
  end
  -- contorno
  local outlinePts = { sh.tip, sh.left, sh.notch, sh.right }
  local outline = {}
  for i = 1, 4 do
    local a, b = outlinePts[i], outlinePts[i % 4 + 1]
    local l = f:CreateLine(nil, "OVERLAY", nil, 4)
    l:SetColorTexture(0.08, 0.08, 0.1, 0.95)
    l:SetThickness(math.max(1.5, size * 0.06))
    outline[i] = { line = l, x1 = a[1] * size, y1 = a[2] * size, x2 = b[1] * size, y2 = b[2] * size }
  end
  -- gema azul
  local gem = f:CreateTexture(nil, "OVERLAY", nil, 6)
  gem:SetTexture("Interface\\Buttons\\WHITE8X8")
  gem:SetVertexColor(0.25, 0.45, 0.95, 1)
  gem:SetSize(size * 0.16, size * 0.16)
  local gm = f:CreateMaskTexture()
  gm:SetTexture("Interface\\CharacterFrame\\TempPortraitAlphaMask", "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
  gm:SetAllPoints(gem)
  gem:AddMaskTexture(gm)
  local gemX, gemY = 0, -0.05 * size

  local arrow = { root = f }
  function arrow:SetRotation(r)
    local c, s = math.cos(r), math.sin(r)
    local function rot(x, y) return x * c - y * s, x * s + y * c end
    local tx, ty = rot(tipX, tipY)
    for _, p in ipairs(fill) do
      local bx, by = rot(p.x, p.y)
      p.line:SetStartPoint("CENTER", f, tx, ty)
      p.line:SetEndPoint("CENTER", f, bx, by)
    end
    for _, o in ipairs(outline) do
      local x1, y1 = rot(o.x1, o.y1)
      local x2, y2 = rot(o.x2, o.y2)
      o.line:SetStartPoint("CENTER", f, x1, y1)
      o.line:SetEndPoint("CENTER", f, x2, y2)
    end
    local gx, gy = rot(gemX, gemY)
    gem:ClearAllPoints()
    gem:SetPoint("CENTER", f, "CENTER", gx, gy)
  end
  function arrow:Show() f:Show() end
  function arrow:Hide() f:Hide() end
  arrow:SetRotation(0)
  return arrow
end

-- Versión protegida: si la flecha falla al construirse, el mapa se dibuja igual (sin flecha)
-- y el error sale una vez en el chat, solo con /dmaps debug
local arrowErrorShown = false
function ns.NewPlayerArrow(parent, kind, size)
  local ok, arrow = pcall(buildPlayerArrow, parent, kind, size)
  if ok and arrow then return arrow end
  if not arrowErrorShown and ns.db and ns.db.debug then
    arrowErrorShown = true
    ns.Print("arrow error: %s", tostring(arrow))
  end
  local root = CreateFrame("Frame", nil, parent)
  return { root = root, SetRotation = function() end, Show = function() end, Hide = function() end }
end
