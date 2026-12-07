-- Dungeon Maps · Brújula
--
-- Dentro de las mazmorras el juego no da ni tu posición ni hacia dónde miras, pero el marcador de
-- navegación (el que señala lo que sigues) sí se dibuja: el juego lo pone en pantalla justo encima
-- de su objetivo, visto desde tu cámara. Si el objetivo es un punto de vuelo de posición conocida
-- (Data\Anchors.lua), dónde sale en pantalla dice hacia dónde mira la cámara con menos de un grado.
-- Con eso:
--   · rumbo: con el botón derecho del ratón tu personaje mira a donde la cámara; con tu velocidad
--     (GetUnitSpeed) y las teclas de andar, el motor sabe el dibujo exacto de tu camino;
--   · situarte: dos puntos de vuelo leídos casi a la vez, uno lejano y otro cercano, dicen en qué
--     línea estás (el cercano cambia de dirección al moverte; el lejano casi no);
--   · barrido: parado y con la cámara quieta, se recorren todos los puntos de vuelo que salen en
--     pantalla, uno tras otro; con cinco o más, Ajuste.lua saca dónde está la cámara y, con el zoom,
--     dónde estás tú (al motor: Motor.Fix). Se vuelve al primero para comprobar que la cámara no
--     se movió entre medias.
-- Solo se miran el marcador y las teclas que pulsas; el marcador sigue oculto.

local ADDON, ns = ...
local B = {}
ns.Brujula = B

local Call = ns.Call
local sqrt, atan2, cos, sin, tan, abs, min, max, pi = math.sqrt, math.atan2, math.cos, math.sin, math.tan,
  math.abs, math.min, math.max, math.pi
local rad = math.rad

local PIN = (Enum and Enum.SuperTrackingMapPinType and Enum.SuperTrackingMapPinType.TaxiNode) or 2
local TOP_PIN = (Enum and Enum.SuperTrackingType and Enum.SuperTrackingType.MapPin) or 6
local MIN_DIST = 300        -- yd: más cerca, lo que no se sabe de tu posición tuerce el rumbo
local FAR = 2500            -- yd: a partir de aquí el ancla casi no depende de dónde estés
local NEAR = 2500           -- yd: anclas que sirven para situarte
local SETTLE = 0.1          -- s tras cambiar de ancla (en el juego el marcador tarda hasta 50 ms)
local STALE_MAX = 0.4       -- s: si aún parece el marcador del ancla anterior, se espera hasta esto
local FRESH = 0.4           -- s: lectura de la cámara que aún vale
local CENTER = rad(28)      -- más lejos del centro que esto, se busca otra ancla en cada lectura
local VIEW = rad(38)        -- anclas que deberían verse en pantalla (la mitad del campo de visión)
local EDGE = 20             -- px: el juego deja el marcador a 15 del borde cuando se sale
local TURN_RATE = pi        -- rad/s de giro con el teclado
local FOLLOW = 0.8          -- s: al andar sin ratón la cámara vuelve detrás de ti
local PAIR_EVERY = 2        -- s entre lecturas para situarte (más a menudo no ayuda en la simulación)
local STILL = rad(1.5)      -- la cámara casi no se ha movido entre dos lecturas del ancla lejana
local STILL_RATE = rad(3)   -- rad/s: por debajo, la cámara está quieta (entre fotogramas no se ve: a 150 fps
                            -- un giro de 200°/s son 1,3° por lectura)
local SEEK_REST = 0.5       -- s de descanso tras una vuelta de búsqueda sin suerte
local RUN = 7               -- yd/s si el juego no da la velocidad (en combate es secreta)
local SWEEP_EVERY = 3       -- s entre barridos
local SWEEP_MAX = 12        -- puntos de vuelo por barrido (con el de rumbo)
local SWEEP_FAR = 6000      -- yd: más lejos, el marcador apenas cambia con tu posición
local SWEEP_MARGIN = 60     -- px: los que se esperan tan cerca del borde no se miran
local SWEEP_MOVE = 2        -- px: si el ancla de rumbo se ha movido más al volver, la cámara se movió

local on = false
local cx, cy, cz             -- centro de la instancia (mundo) para cuando el motor aún no sabe
local list = {}              -- anclas { id, x (norte), y (oeste), z }
local cur, curAt, curFrames  -- ancla seguida, desde cuándo, fotogramas desde el cambio
local prevA, curOk           -- ancla anterior; si ya se ha visto el marcador en la nueva
local yawRate = 0            -- rad/s a los que gira la cámara
local yaw, yawAt, pitch      -- rumbo de la cámara (rad, 0 = norte, antihorario) y su inclinación
local facing                 -- rumbo del personaje
local lastNow                -- último paso
local mode = "seek"          -- seek (buscar un ancla en pantalla) / track / probe (lectura para situarte)
local seekList, seekI, seekRest = {}, 0, 0
local main, mainRead         -- ancla de rumbo y su última lectura { a, t }
local probe, probeRead       -- ancla para situarte y su lectura
local nextPair, nextLog, nextBetter = 0, 0, 0
local blocked = false        -- el juego no deja cambiar de objetivo: no se insiste
local pausedUntil = 0
local stats = { reads = 0, pairs = 0, seeks = 0, fixes = 0 }
local lastRun = RUN
-- el barrido en curso: lista, por cuál va, lecturas, la lectura del ancla de rumbo al empezar
local SW = { next = 0, list = nil, i = 0, reads = nil, ref = nil, closing = false }
-- puntos de vuelo que el juego suelta nada más seguirlos (veces, y los que ya no se intentan)
local strikes, bad = {}, {}
-- Lo que tarda el marcador en ir al punto nuevo (s): en cada cambio con la cámara quieta se mira en
-- qué fotograma se mueve. Se espera lo más lento de los últimos cambios; mientras no se sabe, SETTLE.
local LAT = { t = nil, samples = {}, open = false, x = 0, y = 0, at = 0 }
local LAT_KEEP, LAT_MIN = 12, 3
local pressed               -- botón que pulsaste sobre la interfaz (no sobre el mundo): no se cambia de punto

-- teclas de andar (solo se miran, no se tocan)
local keys = {}
local KEYMAP = {
  MoveForwardStart = { "fwd", true }, MoveForwardStop = { "fwd", false },
  MoveBackwardStart = { "back", true }, MoveBackwardStop = { "back", false },
  StrafeLeftStart = { "sl", true }, StrafeLeftStop = { "sl", false },
  StrafeRightStart = { "sr", true }, StrafeRightStop = { "sr", false },
  TurnLeftStart = { "tl", true }, TurnLeftStop = { "tl", false },
  TurnRightStart = { "tr", true }, TurnRightStop = { "tr", false },
  MoveAndSteerStart = { "steer", true }, MoveAndSteerStop = { "steer", false },
}
local hooked = false
local function hookKeys()
  if hooked or not hooksecurefunc then return end
  hooked = true
  for name, kv in pairs(KEYMAP) do
    if type(_G[name]) == "function" then
      pcall(hooksecurefunc, name, function()
        keys[kv[1]] = kv[2]
        if kv[2] and (kv[1] == "fwd" or kv[1] == "back") then keys.auto = false end
      end)
    end
  end
  if type(_G.ToggleAutoRun) == "function" then
    pcall(hooksecurefunc, "ToggleAutoRun", function() keys.auto = not keys.auto end)
  end
end

local function button(b) return Call(IsMouseButtonDown, b) and true or false end

local function wrap(a) return (a + pi) % (2 * pi) - pi end

-- dónde estás (mundo: X norte, Y oeste): lo que dice el motor, o el centro de la instancia
local function where()
  local Mo = ns.Motor
  if Mo and Mo._Estimate then
    local x, y, z, spread = Mo._Estimate()
    if x then return -y, -x, z, spread end
  end
  return cx, cy, cz, nil
end

-- la cámara está detrás de ti, a la distancia del zoom (el marcador se ve desde ella)
local function camera(X, Y)
  local zoom = tonumber(Call(GetCameraZoom)) or 0
  if not yaw or zoom <= 0 then return X, Y, 0, 0 end
  local h = zoom * cos(pitch or 0.4)
  local oN, oW = -h * cos(yaw), -h * sin(yaw)
  return X + oN, Y + oW, oN, oW
end

local function bearing(a, X, Y) return atan2(a.y - Y, a.x - X) end

-- una línea en el registro del motor (para estudiar luego qué pasó en el juego)
local function log(fmt, ...)
  local Mo = ns.Motor
  if Mo and Mo.LogLine then Mo.LogLine(fmt:format(...)) end
end

-- distancia focal de la cámara en puntos de pantalla. El campo de visión vertical del juego es 0,6
-- veces cameraFov (con 90, 27° hacia arriba y otros tantos hacia abajo), sea cual sea la forma de
-- la pantalla (lo usa así DungeonNav; antes se tomaba cameraFov como horizontal, un 10 % de error).
local function focal(W, H)
  local fov = tonumber(Call(C_CVar and C_CVar.GetCVar, "cameraFov")) or 90
  if fov < 4 then fov = fov * 180 / pi end
  if fov < 30 or fov > 150 then fov = 90 end
  return (H / 2) / tan(0.3 * rad(fov))
end

local function navFrame()
  if not (C_Navigation and C_Navigation.GetFrame) then return nil end
  local ok, f = pcall(C_Navigation.GetFrame)
  if ok and type(f) == "table" then return f end
  return nil
end

-- dónde sale el marcador: x, y, ancho, alto (puntos de UIParent) y si el juego lo ha pegado al borde
local function screen()
  local nav = navFrame()
  if not nav then return nil end
  local shown = Call(nav.IsShown, nav)
  if shown == false then return nil end
  local x, y = Call(nav.GetCenter, nav)
  if type(x) ~= "number" or type(y) ~= "number" then return nil end
  local W, H = Call(GetScreenWidth), Call(GetScreenHeight)
  if type(W) ~= "number" or type(H) ~= "number" or W <= 0 or H <= 0 then return nil end
  local s1 = Call(nav.GetEffectiveScale, nav)
  local s2 = UIParent and Call(UIParent.GetEffectiveScale, UIParent)
  if type(s1) == "number" and type(s2) == "number" and s2 > 0 then x, y = x * s1 / s2, y * s1 / s2 end
  local clamped = Call(C_Navigation.WasClampedToScreen)
  return x, y, W, H, clamped and true or false
end

-- ángulo del ancla a la derecha del centro de la cámara (rad), o nil si no se puede saber
local lastXr, lastYr       -- dónde salió el marcador en la última lectura (px desde el centro)
local function offAxis(a, X, Y, Z)
  local x, y, W, H, clamped = screen()
  if not x then return nil end
  local xr, yr = x - W / 2, y - H / 2
  lastXr, lastYr = xr, yr
  local f = focal(W, H)
  if not clamped then
    local d = sqrt((a.x - X) ^ 2 + (a.y - Y) ^ 2)
    local e = (Z and a.z and d > 0) and atan2(a.z - Z, d) or 0
    pitch = atan2(yr, f) - e
    return atan2(xr, yr * sin(pitch) + f * cos(pitch)), xr, yr
  end
  -- pegado arriba: el horizonte queda por encima de la pantalla y el juego lleva el marcador al
  -- borde por la línea que va del centro al punto. Esa línea, con la inclinación de la cámara (la
  -- última leída, o la justa para que el punto quede fuera), da hacia dónde está.
  if y >= H - EDGE and x > EDGE and x < W - EDGE and yr > 0 then
    local d = sqrt((a.x - X) ^ 2 + (a.y - Y) ^ 2)
    local e = (Z and a.z and d > 0) and atan2(a.z - Z, d) or 0
    local p = max(pitch or 0, atan2(yr, f) - e)
    local ce = cos(e)
    local u, v, w = ce * yr, xr * ce * sin(p), xr * sin(e) * cos(p)
    local R = sqrt(u * u + v * v)
    if R <= 0 then return nil end
    return atan2(v, u) + math.asin(max(-1, min(1, w / R))), xr, yr
  end
  return nil
end

-- lo que el juego pone por encima de todo lo seguido (el marcador enseña eso), o nil
local function topType()
  local f = C_SuperTrack.GetHighestPrioritySuperTrackingType
  if not f then return nil end
  return Call(f)
end

local ours

-- El juego ya no sigue nuestro punto de vuelo. Si sigue otra cosa (una misión, un punto tuyo...),
-- se te deja unos segundos. Si no sigue nada, lo ha soltado él: se pasa a otro sin esperar, y el
-- que suelta dos veces no se vuelve a intentar. Queda en el registro (BX) qué seguía el juego.
local function dropped(now)
  local T = C_SuperTrack
  local kind, id = Call(T.GetSuperTrackedMapPin)
  local quest = T.GetSuperTrackedQuestID and Call(T.GetSuperTrackedQuestID)
  local wp = T.IsSuperTrackingUserWaypoint and Call(T.IsSuperTrackingUserWaypoint)
  local top = topType()
  local mine = kind == PIN and cur and id == cur.id
  local other = (kind ~= nil and id ~= nil and not mine) or (quest and quest ~= 0) or wp and true or false
  local above = mine and top ~= nil and top ~= TOP_PIN
  log("BX;%s;%s;%s;%s;%s;%s", cur and cur.id or "-", tostring(kind), tostring(id), tostring(quest), tostring(wp), tostring(top))
  if above then
    pausedUntil = now + 1     -- otra cosa manda por encima: se mira otra vez enseguida
  elseif other then
    pausedUntil = now + 3
  elseif cur then
    strikes[cur.id] = (strikes[cur.id] or 0) + 1
    if strikes[cur.id] >= 2 then bad[cur.id] = true end
  end
  cur, mode, seekList, seekI = nil, "seek", {}, 0
  SW.list = nil
end

local function track(a, now)
  if blocked then return false end
  -- mientras tienes pulsado un botón de la interfaz (una misión, el mapa...), el clic es tuyo
  if pressed then
    if button(pressed) then return false end
    pressed = nil
  end
  -- si mientras tanto has elegido seguir otra cosa, no se te quita
  if cur and not ours() then
    dropped(now)
    if now < pausedUntil then return false end
  end
  local ox, oy = screen()
  LAT.open, LAT.x, LAT.y, LAT.at = ox ~= nil and cur ~= nil and abs(yawRate) < STILL_RATE, ox, oy, now
  if not pcall(C_SuperTrack.SetSuperTrackedMapPin, PIN, a.id) then
    blocked = true
    return false
  end
  prevA = cur
  cur, curAt, curFrames, curOk = a, now, 0, false
  return true
end

-- el ancla más centrada en la vista (lejana para el rumbo; cercana para situarte)
local function pick(lookYaw, X, Y, near, except, posErr)
  local best, bs
  posErr = max(posErr or 200, 15)
  for _, a in ipairs(list) do
    if a ~= except and not bad[a.id] then
      local d = sqrt((a.x - X) ^ 2 + (a.y - Y) ^ 2)
      if d >= MIN_DIST and (not near or d <= NEAR) then
        local off = abs(wrap(bearing(a, X, Y) - lookYaw))
        if off < VIEW then
          -- para el rumbo: centrada y lejana; para situarte: cercana y no muy torcida
          -- (lo que no se sabe de tu posición tuerce el rumbo de un ancla cercana: posErr / d rad)
          -- (el desvío del centro solo cuenta por lo que no se sabe de la lente, un 10 %)
          local s = near and (d / NEAR + off / VIEW) or (0.1 * off + posErr / d)
          if not bs or s < bs then best, bs = a, s end
        end
      end
    end
  end
  return best
end

-- una vuelta de búsqueda: anclas repartidas alrededor (la que salga en pantalla dice el rumbo)
local function buildSeek(X, Y)
  seekList = {}
  for k = 0, 7 do
    local target = -pi + (k + 0.5) * pi / 4
    local best, bs
    for _, a in ipairs(list) do
      local d = sqrt((a.x - X) ^ 2 + (a.y - Y) ^ 2)
      if d >= MIN_DIST and not bad[a.id] then
        local off = abs(wrap(bearing(a, X, Y) - target))
        local s = off + (d < FAR and 0.2 or 0)
        if off < pi / 6 and (not bs or s < bs) then best, bs = a, s end
      end
    end
    if best then seekList[#seekList + 1] = best end
  end
  seekI = 0
end

-- ¿el juego sigue nuestro ancla, y es lo que enseña el marcador? (una misión puede ir por encima
-- aunque el punto de vuelo siga puesto; si sigues otra cosa, se cede un rato)
function ours()
  local kind, id = Call(C_SuperTrack.GetSuperTrackedMapPin)
  if not (kind == PIN and cur and id == cur.id) then return false end
  local top = topType()
  return top == nil or top == TOP_PIN
end

local function readCur(now)
  local X, Y, Z = where()
  local CX, CY = camera(X, Y)
  local a = offAxis(cur, CX, CY, Z)
  if not a then return nil end
  stats.reads = stats.reads + 1
  local y = bearing(cur, CX, CY) + a
  -- lo rápido que gira la cámara (entre lecturas seguidas de la misma ancla)
  if yaw and curOk and now > yawAt and now - yawAt < 0.3 then
    yawRate = yawRate + (wrap(y - yaw) / (now - yawAt) - yawRate) * 0.5
  end
  return a, y
end

-- Tras cambiar de ancla, el marcador puede seguir un momento sobre la anterior: si lo que se ve
-- cuadra mejor con la anterior (contando lo que gira la cámara), aún no ha cambiado.
local function stale(now)
  if curOk then return false end
  if prevA and prevA ~= cur and yaw and now - yawAt < 0.5 and now - curAt < STALE_MAX then
    local X, Y, Z = where()
    local CX, CY = camera(X, Y)
    local p0 = pitch
    local aOld = offAxis(prevA, CX, CY, Z)
    local aNew = offAxis(cur, CX, CY, Z)
    if not aNew then pitch = p0 end
    if aOld and aNew then
      local want = yaw + yawRate * (now - yawAt)
      local eOld = abs(wrap(bearing(prevA, CX, CY) + aOld - want))
      local eNew = abs(wrap(bearing(cur, CX, CY) + aNew - want))
      if eOld + rad(2) < eNew then return true end
    end
  end
  curOk = true
  return false
end

-- con el ratón y las teclas, hacia dónde mira el personaje
-- rumbo de la cámara ahora: la última lectura más lo que ha girado desde entonces
local function yawNow(now)
  if not yaw then return nil end
  return wrap(yaw + yawRate * min(now - yawAt, 0.25))
end

local function updateFacing(now, dt)
  local R, L = button("RightButton"), button("LeftButton")
  local fresh = yaw and now - yawAt < FRESH
  local yaw = yawNow(now)
  if R then
    -- con el botón derecho el personaje gira con la cámara
    facing = fresh and yaw or nil
    return
  end
  if facing then
    local turn = (keys.tl and 1 or 0) - (keys.tr and 1 or 0)
    facing = wrap(facing + turn * TURN_RATE * dt)
    -- andando sin ratón la cámara vuelve detrás del personaje
    local sp = tonumber(Call(GetUnitSpeed, "player")) or 0
    if not L and turn == 0 and sp > 0.1 and fresh then
      facing = wrap(facing + wrap(yaw - facing) * min(1, dt / FOLLOW))
    end
  elseif fresh and not L then
    facing = yaw
  end
end

-- dónde sale el marcador (px desde el centro); pegado arriba: y = nil y la altura del borde aparte
local function rawRead()
  local x, y, W, H, clamped = screen()
  if not x then return nil end
  if not clamped then return x - W / 2, y - H / 2, W, H end
  if y >= H - EDGE and x > EDGE and x < W - EDGE then return x - W / 2, nil, W, H, y - H / 2 end
  return nil
end

-- inclinación de la cámara para los barridos: la leída; con los puntos pegados arriba, al menos
-- lo justo para que el horizonte quede por encima de la pantalla
local function sweepPitch(W, H, topOnly)
  local p = pitch or 0.4
  if topOnly then p = max(p, atan2(H / 2, focal(W, H)) + rad(5)) end
  return p
end

-- ¿la cámara no gira? (sin ratón ni teclas de girar). Andando, además hace falta saber hacia
-- dónde (el odómetro corrige cada lectura con lo que has andado desde el principio del barrido)
local function steady()
  if button("RightButton") or button("LeftButton") or keys.tl or keys.tr then return false end
  local sp = tonumber(Call(GetUnitSpeed, "player"))
  local moving
  if sp then moving = sp > 0.05 else moving = keys.fwd or keys.back or keys.sl or keys.sr or keys.auto or keys.steer end
  return not moving or facing ~= nil
end

-- la lente aprendida de barridos buenos (por campo de visión y forma de la pantalla)
local function lensKey(W, H)
  local fov = tonumber(Call(C_CVar and C_CVar.GetCVar, "cameraFov")) or 90
  return ("%.0f:%.2f"):format(fov, W / H)
end
local function lensPrior(W, H)
  local L = ns.db and ns.db.lens and ns.db.lens[lensKey(W, H)]
  if not L then return { 1, 0.02 } end
  return { L.s, max(0.01, 0.02 / sqrt(1 + L.n / 2)) }
end
local function learnLens(r, W, H)
  if not ns.db or r.n < 7 or r.rms > 3 then return end
  ns.db.lens = ns.db.lens or {}
  local k = lensKey(W, H)
  local L = ns.db.lens[k] or { s = 1, n = 0 }
  L.n = min(L.n + 1, 40)
  L.s = L.s + (r.scale - L.s) / L.n
  ns.db.lens[k] = L
end

-- los puntos de vuelo que deberían salir en pantalla con la cámara como está (de cerca a lejos)
local function sweepList(X, Y, Z, W, H, p)
  local A = ns.Ajuste
  if not (A and yaw) then return nil end
  local f = focal(W, H)
  local zoom = tonumber(Call(GetCameraZoom)) or 0
  local CX, CY = camera(X, Y)
  local cam = { CX, CY, (Z or cz or 0) + A.HEAD + zoom * sin(p), yaw, p, 1 }
  local out = {}
  for _, a in ipairs(list) do
    if a ~= main and not bad[a.id] then
      local d = sqrt((a.x - CX) ^ 2 + (a.y - CY) ^ 2)
      if d >= MIN_DIST and d <= SWEEP_FAR then
        local x, y = A.Project(cam, f, a.x, a.y, a.z)
        -- (por encima de la pantalla también: sale pegado arriba con la x buena)
        if x and abs(x) < W / 2 - SWEEP_MARGIN and y > -H / 2 + SWEEP_MARGIN then
          out[#out + 1] = { a = a, d = d }
        end
      end
    end
  end
  table.sort(out, function(p, q) return p.d < q.d end)
  local res = {}
  for k = 1, min(#out, SWEEP_MAX - 1) do res[k] = out[k].a end
  return res
end

-- con todas las lecturas: dónde está la cámara, y tú
local function sweepSolve(W, H)
  local A, Mo = ns.Ajuste, ns.Motor
  -- cada lectura, vista desde donde estás ahora: el punto se corre lo que has andado desde ella
  local reads = {}
  for k, o in ipairs(SW.reads) do
    local cN, cW = SW.dN - (o.dN or 0), SW.dW - (o.dW or 0)
    reads[k] = { o[1] + cN, o[2] + cW, o[3], o[4], o[5], id = o.id, edge = o.edge }
  end
  local t = {}
  local ny = 0
  for _, o in ipairs(reads) do
    t[#t + 1] = o[5] and ("%d,%.1f,%.1f"):format(o.id, o[4], o[5]) or ("%d,%.1f,^"):format(o.id, o[4])
    if o[5] then ny = ny + 1 end
  end
  local zoom = tonumber(Call(GetCameraZoom)) or 0
  log("BW;%.0f;%.0f;%.1f;%.1f;%.1f;%s", W, H, zoom, SW.dN or 0, SW.dW or 0, table.concat(t, ";"))
  if #reads < A.MIN_N then return end
  local X, Y, Z = where()
  local CX, CY = camera(X, Y)
  local p0 = SW.pitch
  local Zc = (Z or cz or 0) + A.HEAD + zoom * sin(p0)
  local starts = { { CX, CY, Zc, yaw, p0 } }
  if cx then starts[2] = { cx, cy, cz + A.HEAD } end
  -- casi todas pegadas arriba (solo x): la altura y la inclinación, más o menos, de lo que se sabe
  local prior = ny < 3 and { z = { Zc, 25 }, pitch = { p0, 0.3 } } or nil
  local r, why, rr = A.Solve(reads, focal(W, H), starts, lensPrior(W, H), prior)
  if not r then
    log("BF;-;%s;%s", why or "?", rr and ("%d;%.1f;%.1f"):format(rr.n, rr.rms, rr.sig) or "")
    return
  end
  learnLens(r, W, H)
  local px, py, pz = A.Player(r, zoom)
  -- la cámara puede estar más cerca que el zoom (choca con las paredes): un poco más de error
  local sig = sqrt(r.sig * r.sig + (0.25 * zoom) ^ 2)
  stats.fixes = stats.fixes + 1
  log("BF;%d;%.1f;%.1f;%.1f;%.1f;%.1f;%.3f", r.n, r.rms, sig, -py, -px, pz, r.scale)
  if Mo and Mo.Fix then Mo.Fix(-py, -px, pz, sig, r.sigZ + 3) end
end

-- empieza un barrido (justo tras leer el ancla de rumbo, con la cámara quieta)
local function sweepStart(now, X, Y, Z)
  -- (sabiendo lo que tarda el marcador, un barrido dura décimas: se barre cada segundo)
  SW.next = now + (LAT.t and 1 or SWEEP_EVERY)
  local A = ns.Ajuste
  local xr, yr, W, H, edge = rawRead()
  if not (A and xr) then return false end
  local p = sweepPitch(W, H, yr == nil)
  local L = sweepList(X, Y, Z, W, H, p)
  if not L or #L + 1 < A.MIN_N then return false end
  SW.list, SW.i, SW.closing, SW.pitch = L, 1, false, p
  SW.dN, SW.dW = 0, 0
  SW.reads = { { main.x, main.y, main.z, xr, yr, id = main.id, edge = edge, dN = 0, dW = 0 } }
  SW.ref = { xr, yr }
  if not track(L[1], now) then SW.list = nil return false end
  mode = "sweep"
  return true
end

-- un paso del barrido
local function sweepStep(now, settled)
  if not steady() then
    log("BW;-;movida")
    SW.list = nil
    mode, mainRead = "track", nil
    if not track(main, now) then mode = "seek" end
    return
  end
  if not settled then return end
  local xr, yr, W, H, edge = rawRead()
  if SW.closing then
    -- de vuelta en el ancla de rumbo: ¿sigue donde estaba?
    SW.list, mode = nil, "track"
    if xr and cur == main and SW.dN * SW.dN + SW.dW * SW.dW > 0.25 then
      -- andando: el marcador del primero se ha movido por fuerza; vale como una lectura más, y si la
      -- cámara giró, el ajuste no cuadrará
      SW.reads[#SW.reads + 1] = { cur.x, cur.y, cur.z, xr, yr, id = cur.id, edge = edge, dN = SW.dN, dW = SW.dW }
      sweepSolve(W, H)
    elseif xr and cur == main then
      local dy = (yr and SW.ref[2]) and yr - SW.ref[2] or 0
      if abs(xr - SW.ref[1]) <= SWEEP_MOVE and abs(dy) <= SWEEP_MOVE and (yr == nil) == (SW.ref[2] == nil) then
        sweepSolve(W, H)
      else
        log("BW;-;camara;%.1f;%.1f", xr - SW.ref[1], dy)
      end
    end
    return
  end
  if xr then
    SW.reads[#SW.reads + 1] = { cur.x, cur.y, cur.z, xr, yr, id = cur.id, edge = edge, dN = SW.dN, dW = SW.dW }
  end
  SW.i = SW.i + 1
  local nxt = SW.list[SW.i]
  if not nxt then SW.closing, nxt = true, main end
  if not track(nxt, now) then
    SW.list = nil
    if mode == "sweep" then mode = "seek" end
  end
end

-- un paso (cada fotograma, desde el localizador cuando manda el motor propio)
function B.Step(now)
  if not on then return end
  -- sin pasos un rato (mandaban las distancias, o el mapa del juego): el seguimiento ya no es nuestro
  if lastNow and now - lastNow > 0.3 then cur, mode, seekList, seekI = nil, "seek", {}, 0 end
  local dt = lastNow and min(now - lastNow, 0.5) or 0
  lastNow = now
  if now >= nextLog then
    nextLog = now + 0.5
    local Mo = ns.Motor
    if Mo and Mo.LogLine then
      Mo.LogLine(("B;%s;%s;%s;%s"):format(mode, yaw and ("%.3f"):format(yaw) or "-",
        facing and ("%.3f"):format(facing) or "-", cur and cur.id or "-"))
    end
  end
  if now < pausedUntil then updateFacing(now, dt); return end
  if cur then curFrames = curFrames + 1 end
  if LAT.open and cur then
    local x, y = screen()
    if x and (abs(x - LAT.x) > 4 or abs(y - LAT.y) > 4) then
      LAT.open = false
      local S = LAT.samples
      S[#S + 1] = now - LAT.at
      if #S > LAT_KEEP then table.remove(S, 1) end
      if #S >= LAT_MIN then
        local worst = 0
        for _, v in ipairs(S) do worst = max(worst, v) end
        LAT.t = min(worst, SETTLE)
      end
    elseif now - LAT.at > 0.25 then
      LAT.open = false
    end
  end
  if cur and now - curAt > 0.3 and not ours() then
    -- sigues otra cosa (una misión...): se deja unos segundos y luego se vuelve; si el juego lo soltó, a otro
    dropped(now)
    if now < pausedUntil then return end
  end
  local X, Y, Z, posErr = where()
  local wait = LAT.t and LAT.t + 0.002 or SETTLE
  local settled = cur and now - curAt >= wait and curFrames >= 2 and ours() and not stale(now)
  if mode == "seek" then
    if settled then
      local a, y = readCur(now)
      if a then
        yaw, yawAt = y, now
        main, mainRead = cur, { a = a, t = now }
        mode = "track"
      end
    end
    if mode == "seek" and (not cur or settled) and now >= seekRest then
      if seekI >= #seekList then
        -- una vuelta entera sin suerte (miras al suelo, al cielo, o no hay anclas por ahí): descanso
        if seekI > 0 then seekRest = now + SEEK_REST end
        buildSeek(X, Y)
        stats.seeks = stats.seeks + 1
      end
      if now >= seekRest then
        seekI = seekI + 1
        if seekList[seekI] then track(seekList[seekI], now) end
      end
    end
  elseif mode == "track" then
    if settled then
      local a, y = readCur(now)
      if not a then
        mode, seekList, seekI = "seek", {}, 0
      else
        local prev = mainRead
        yaw, yawAt = y, now
        mainRead = { a = a, t = now }
        -- ¿hay un ancla más centrada?
        local b
        if abs(a) > CENTER or now >= nextBetter then
          nextBetter = now + 1
          b = pick(yaw, X, Y, false, nil, posErr)
        end
        if b and b ~= cur then
          -- más centrada, o (cada poco) una que dependa menos de dónde estás
          log("BM;%d;%.4f;%d", cur.id, a, b.id)
          track(b, now); main = b; mainRead = nil
        elseif now >= SW.next and abs(yawRate) < STILL_RATE and steady() and sweepStart(now, X, Y, Z) then
          -- (barrido en marcha)
        elseif now >= nextPair and prev and abs(yawRate) < STILL_RATE then
          -- la cámara está quieta: una lectura de un ancla cercana para situarte
          nextPair = now + PAIR_EVERY
          local p = pick(yaw, X, Y, true, main, posErr)
          if p then
            probe, probeRead = p, nil
            if track(p, now) then mode = "probe" end
          end
        end
      end
    end
  elseif mode == "sweep" then
    sweepStep(now, settled)
  elseif mode == "probe" then
    if settled then
      if cur == probe and not probeRead then
        local a = readCur(now)
        probeRead = a and { a = a, t = now, xr = lastXr, yr = lastYr } or false
        if not a then log("BP;%d;-", probe.id) end
        track(main, now)
      elseif cur == main then
        local a, y = readCur(now)
        if a then
          local before = mainRead
          yaw, yawAt = y, now
          mainRead = { a = a, t = now, xr = lastXr, yr = lastYr }
          if probeRead and before and abs(before.a - a) < STILL then
            B.EmitPair(main, (before.a + a) / 2, probe, probeRead.a, abs(before.a - a) / 2,
              { lastXr, lastYr, probeRead.xr, probeRead.yr })
          elseif probeRead then
            log("BP;%d;%.4f;%.4f;%.4f", probe.id, probeRead.a, before and before.a or 0, a)
          end
          mode = "track"
        else
          mode, seekList, seekI = "seek", {}, 0
        end
      else
        mode, seekList, seekI = "seek", {}, 0   -- no se pudo volver al ancla de rumbo
      end
    end
  end
  updateFacing(now, dt)
end

-- dos anclas leídas con la cámara quieta: el motor sabe en qué línea estás
function B.EmitPair(m, am, p, ap, extra, raw)
  local Mo = ns.Motor
  if not (Mo and Mo.Bearings) then return end
  local X, Y = where()
  local _, _, oN, oW = camera(X, Y)
  local dP = sqrt((p.x - X) ^ 2 + (p.y - Y) ^ 2)
  -- error: el píxel casi no cuenta; sí lo que no se sabe de la lente y de dónde está la cámara
  -- (contado con holgura: en la simulación, más estrecho tira de hipótesis buenas)
  local sig = rad(0.75) + 0.18 * (abs(am) + abs(ap)) + 18 / max(dP, 100) + (extra or 0)
  stats.pairs = stats.pairs + 1
  Mo.Bearings({ m.x, m.y, am, p.x, p.y, ap, oN, oW, sig })
  if Mo.LogLine then
    -- y dónde salió cada marcador en pantalla (px desde el centro), para estudiar la distancia por
    -- la altura del marcador (lo que intenta Forever Dungeon Routes 1.6.1) con datos de verdad
    local px = raw and ("%.1f;%.1f;%.1f;%.1f;%.3f"):format(raw[1] or 0, raw[2] or 0, raw[3] or 0, raw[4] or 0, pitch or 0) or ""
    Mo.LogLine(("B2;%d;%.4f;%d;%.4f;%.4f;%.2f;%.2f;%s"):format(m.id, am, p.id, ap, sig, oN, oW, px))
  end
end

-- cuánto te has movido (yd del motor: x este, y sur), o nil si no se sabe hacia dónde
function B.Odometer(speed, dt)
  if not on or not dt or dt <= 0 then return nil end
  if speed and speed > 0.1 then lastRun = speed end
  if speed == 0 or (speed and speed <= 0.1) then return 0, 0 end
  local R, L = button("RightButton"), button("LeftButton")
  local fwd = keys.fwd or keys.auto or keys.steer or (R and L)
  local sl, sr = keys.sl or (R and keys.tl), keys.sr or (R and keys.tr)
  local fx = (fwd and 1 or 0) - (keys.back and 1 or 0)
  local sx = (sl and 1 or 0) - (sr and 1 or 0)
  if not speed then
    if fx == 0 and sx == 0 then return nil end
    speed = lastRun
  end
  if not facing then return nil end
  local rel = (fx == 0 and sx == 0) and 0 or atan2(sx, fx)
  local d = facing + rel
  local l = speed * dt
  local dx, dy = -sin(d) * l, -cos(d) * l
  if SW.list then SW.dN, SW.dW = SW.dN - dy, SW.dW - dx end   -- (lo andado durante el barrido)
  return dx, dy
end

function B.Facing() if on then return facing end end
function B.Yaw() if on and yaw then return yawNow(GetTime()), GetTime() - yawAt end end

-- (el marcador no existe hasta que se sigue algo: basta con que el juego tenga las funciones)
function B.Usable()
  return not blocked and C_SuperTrack and C_SuperTrack.SetSuperTrackedMapPin and C_Navigation
    and C_Navigation.GetFrame and ns.Anchors and #ns.Anchors >= 4 and true or false
end

-- ¿da rumbo ahora mismo? (para el estado del mapa)
function B.Working() return on and yaw ~= nil and GetTime() - yawAt < 3 end

function B.Start(wx, wy, wz)
  hookKeys()
  cx, cy, cz = wx or 0, wy or 0, wz or 0
  list = {}
  for _, n in ipairs(ns.Anchors or {}) do list[#list + 1] = { id = n[1], x = n[2], y = n[3], z = n[4] } end
  on = true
  cur, yaw, yawAt, pitch, facing, lastNow = nil, nil, nil, nil, nil, nil
  prevA, curOk, yawRate = nil, false, 0
  mode, seekList, seekI, seekRest, pausedUntil, nextPair = "seek", {}, 0, 0, 0, 0
  main, mainRead, probe, probeRead = nil, nil, nil, nil
  stats = { reads = 0, pairs = 0, seeks = 0, fixes = 0 }
  SW.next, SW.list = 0, nil
  strikes, bad = {}, {}
  LAT.t, LAT.samples, LAT.open = nil, {}, false
end

function B.Stop() on = false; cur = nil end

-- el localizador dejó el seguimiento (mapa del juego a la vista): hay que volver a apuntar
function B.Lost() cur, mode, seekList, seekI, SW.list = nil, "seek", {}, 0, nil end

function B.Debug()
  if not on then return "brújula: parada" end
  return ("brújula: %s, rumbo %s, cámara %s, %d lecturas, %d pares, %d posiciones por barrido, %d búsquedas%s"):format(mode,
    facing and ("%.0f°"):format(math.deg(facing) % 360) or "-",
    yaw and ("%.0f° hace %.1f s"):format(math.deg(yaw) % 360, GetTime() - yawAt) or "-",
    stats.reads, stats.pairs, stats.fixes, stats.seeks, blocked and " (bloqueada)" or "")
end

-- si el juego no deja cambiar de objetivo (acción bloqueada), no se vuelve a intentar
local ev = CreateFrame("Frame")
pcall(ev.RegisterEvent, ev, "ADDON_ACTION_BLOCKED")
pcall(ev.RegisterEvent, ev, "ADDON_ACTION_FORBIDDEN")
pcall(ev.RegisterEvent, ev, "GLOBAL_MOUSE_DOWN")
ev:SetScript("OnEvent", function(_, event, who, what)
  if event == "GLOBAL_MOUSE_DOWN" then
    -- ¿sobre la interfaz? (sobre el mundo es mover la cámara: ahí se sigue)
    local over
    if GetMouseFoci then
      local ok, list = pcall(GetMouseFoci)
      over = ok and type(list) == "table" and list[1] or nil
    elseif GetMouseFocus then
      local ok, f = pcall(GetMouseFocus)
      over = ok and f or nil
    end
    pressed = (over ~= nil and over ~= WorldFrame) and who or nil
    return
  end
  if who == ADDON and type(what) == "string" and what:find("SuperTrack") then blocked = true end
end)

-- odómetro del motor: la brújula si sabe; si no, el ping del minimapa (siempre se le pregunta,
-- para que no se le acumule el camino)
if ns.Motor and ns.Motor.SetOdometer then
  local ping = ns.Odometro and ns.Odometro.Step
  ns.Motor.SetOdometer(function(speed, dt)
    local pdx, pdy
    if ping then pdx, pdy = ping(speed, dt) end
    local dx, dy = B.Odometer(speed, dt)
    if dx then return dx, dy end
    return pdx, pdy
  end)
end
