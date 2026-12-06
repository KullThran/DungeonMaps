-- Dungeon Maps · minimapa del juego dentro del mapa M
-- El minimapa lo dibuja el juego centrado en ti, y un addon no puede leer lo que pinta. Aquí se
-- lleva el propio minimapa al centro del plano de la instancia, a la misma escala (yardas por
-- píxel) que el plano: si la posición es buena, los dos dibujos coinciden; si no, arrastras el
-- plano hasta que encajen y lo que queda bajo el centro es tu sitio (WorldMapLayer lo pasa al
-- localizador). La rueda cambia el zoom del minimapa y el plano lo sigue. Al cerrar el mapa, el
-- minimapa vuelve a su sitio tal como estaba (padre, anclas, tamaño, zoom, clics, opacidad y giro).
local _, ns = ...
local Call = ns.Call

local MM = {}
ns.MiniOnMap = MM

local SIZE = 260            -- lado del minimapa en el mapa (unidades del mapa), como mucho
local ALPHA, DRAG_ALPHA = 0.92, 0.55   -- al arrastrar deja ver el plano debajo para encajarlo
local saved                 -- cómo estaba el minimapa antes de traerlo

function MM.Active() return saved ~= nil end

local function grab(overlay)
  if saved or not Minimap then return end
  local pts = {}
  for i = 1, (Minimap:GetNumPoints() or 0) do pts[i] = { Minimap:GetPoint(i) } end
  saved = {
    parent = Minimap:GetParent(), points = pts, w = Minimap:GetWidth(), h = Minimap:GetHeight(),
    scale = Minimap:GetScale(), zoom = Minimap:GetZoom(), mouse = Minimap:IsMouseEnabled(),
    wheel = Minimap:IsMouseWheelEnabled(), alpha = Minimap:GetAlpha(), strata = Minimap:GetFrameStrata(),
    level = Minimap:GetFrameLevel(), rotate = Call(GetCVar, "rotateMinimap"),
  }
  Minimap:SetParent(overlay)
  Minimap:SetScale(1)
  Minimap:ClearAllPoints()
  Minimap:SetPoint("CENTER", overlay, "CENTER", 0, 0)
  -- los clics en el minimapa avisan al grupo (el "ping"); aquí el ratón es para arrastrar el plano
  Minimap:EnableMouse(false)
  Minimap:EnableMouseWheel(false)
  -- el plano va con el norte arriba: el minimapa no puede girar mientras está encima
  if saved.rotate == "1" then Call(SetCVar, "rotateMinimap", "0") end
  MM.Raise(overlay)
end

-- nivel: encima del plano (2) y por debajo de los adornos y la flecha (4 en adelante)
function MM.Raise(overlay)
  if not saved then return end
  local strata = overlay:GetFrameStrata()
  if Minimap:GetFrameStrata() ~= strata then Minimap:SetFrameStrata(strata) end
  Minimap:SetFrameLevel(3)
end

-- Cada fotograma con el modo puesto: el minimapa en el centro y el plano a su misma escala
function MM.Show(overlay, canvas, dragging)
  grab(overlay)
  if not saved then return end
  local size = math.floor(math.min(SIZE, (overlay:GetHeight() or SIZE) * 0.6))
  if math.abs((Minimap:GetWidth() or 0) - size) > 0.5 then Minimap:SetSize(size, size) end
  Minimap:SetAlpha(dragging and DRAG_ALPHA or ALPHA)
  local r = Call(C_Minimap and C_Minimap.GetViewRadius) or 150
  canvas.scale = (Minimap:GetWidth() / 2) / r
end

-- La rueda: un paso de zoom del minimapa (el plano lo sigue en el siguiente fotograma)
function MM.Zoom(delta)
  if not saved then return end
  local levels = Minimap:GetZoomLevels() or 6
  local z = (Minimap:GetZoom() or 0) + (delta > 0 and 1 or -1)
  z = math.max(0, math.min(levels - 1, z))
  if z ~= Minimap:GetZoom() then Minimap:SetZoom(z) end
end

-- Todo como estaba
function MM.Release()
  if not saved then return end
  local s = saved
  saved = nil
  Minimap:SetParent(s.parent)
  Minimap:SetScale(s.scale or 1)
  Minimap:SetFrameStrata(s.strata or "LOW")
  Minimap:SetFrameLevel(s.level or 1)
  Minimap:ClearAllPoints()
  for _, p in ipairs(s.points) do Minimap:SetPoint(unpack(p)) end
  Minimap:SetSize(s.w, s.h)
  if s.zoom then Minimap:SetZoom(s.zoom) end
  Minimap:EnableMouse(s.mouse and true or false)
  Minimap:EnableMouseWheel(s.wheel and true or false)
  Minimap:SetAlpha(s.alpha or 1)
  if s.rotate == "1" then Call(SetCVar, "rotateMinimap", "1") end
end
