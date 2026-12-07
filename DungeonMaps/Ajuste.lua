-- Dungeon Maps · ajuste de cámara
--
-- La brújula (Brujula.lua) va siguiendo varios puntos de vuelo, uno tras otro, con la cámara
-- quieta, y apunta dónde sale el marcador de navegación de cada uno en pantalla. Cada marcador es
-- su punto de vuelo visto desde la cámara: con cinco o más a la vez sale dónde está la cámara (tres
-- coordenadas), hacia dónde mira, cuánto se inclina y lo que no se sabe de la lente, buscando lo
-- que mejor explica todos los marcadores (mínimos cuadrados, Levenberg-Marquardt).
--
-- Coordenadas del mundo como el juego: X norte, Y oeste, Z arriba. Rumbo 0 = norte, antihorario.
-- Inclinación positiva = la cámara mira hacia abajo (como en la brújula). En pantalla, px desde el
-- centro: x a la derecha, y arriba.

local _, ns = ...
local A = {}
ns.Ajuste = A

local sqrt, sin, cos, atan2, abs, max, min, pi = math.sqrt, math.sin, math.cos, math.atan2, math.abs, math.max,
  math.min, math.pi

A.MIN_N = 5           -- lecturas que hacen falta (6 incógnitas, 2 números por lectura)
A.RMS_MAX = 6         -- px: si lo que queda sin explicar es más, la cámara se movió o algo leyó mal
A.SIG_MAX = 45        -- yd: más incierto que esto no sirve (el motor lo pesa con su error)
local lensC, lensS = 1, 0.05   -- la lente que se cree (escala de la focal) y lo que no se sabe de ella
local priorZ, priorP           -- { valor, error } de la altura de la cámara y de su inclinación, si se saben
local PX_SIG = 1.5    -- px: lo que se da por error de cada lectura como mínimo (la lente, el redondeo)
local CLEAN = 3       -- px: con más error medio que esto se busca una lectura mala que quitar
local NP = 6          -- incógnitas: X, Y, Z, rumbo, inclinación, escala de la lente
local STEP = { 0.5, 0.5, 0.5, 1e-4, 1e-4, 1e-4 }

local function wrap(a) return (a + pi) % (2 * pi) - pi end

-- dónde sale en pantalla el punto (ax, ay, az) desde la cámara p (o nil si queda detrás)
local function project(p, f, ax, ay, az)
  local dn, dw, du = ax - p[1], ay - p[2], az - p[3]
  local cy, sy, cp, sp = cos(p[4]), sin(p[4]), cos(p[5]), sin(p[5])
  local right = dn * sy - dw * cy
  local fh = dn * cy + dw * sy
  local zc = fh * cp - du * sp
  if zc < 1 then return nil end
  local yc = fh * sp + du * cp
  local k = f * p[6] / zc
  return right * k, yc * k
end

-- residuos (px) de las lecturas en uso (las pegadas arriba o abajo: o[5] = nil y o.edge), y los de lo
-- que ya se sabe (la lente; la altura y la inclinación si se dan). Devuelve cuántos hay y cuántos
-- son de lecturas.
local function residuals(p, f, obs, use, out)
  local m = 0
  for i = 1, #obs do
    if use[i] then
      local o = obs[i]
      local x, y = project(p, f, o[1], o[2], o[3])
      if not x then x, y = 1e4, 1e4 end
      m = m + 1
      if o[5] then
        out[m] = x - o[4]
        m = m + 1; out[m] = y - o[5]
      else
        -- pegada al borde (o.edge: su altura, px desde el centro): el juego la lleva allí por la
        -- línea del centro al punto; si el punto cae dentro de la pantalla, no estaría pegada
        local e = o.edge
        local out_ = y * e > 0 and abs(y) >= abs(e)
        out[m] = (out_ and x * e / y or x) - o[4]
        m = m + 1; out[m] = out_ and 0 or (y - e)
      end
    end
  end
  local mo = m
  m = m + 1
  out[m] = (p[6] - lensC) / lensS * PX_SIG
  if priorZ then m = m + 1; out[m] = (p[3] - priorZ[1]) / priorZ[2] * PX_SIG end
  if priorP then m = m + 1; out[m] = (p[5] - priorP[1]) / priorP[2] * PX_SIG end
  for k = m + 1, #out do out[k] = nil end
  return m, mo
end

local function sumsq(r, m)
  local s = 0
  for k = 1, m do s = s + r[k] * r[k] end
  return s
end

-- resuelve a x = b (n x n) por eliminación con pivote; nil si es singular
local function solve(a, b, n)
  local M = {}
  for i = 1, n do
    M[i] = {}
    for j = 1, n do M[i][j] = a[i][j] end
    M[i][n + 1] = b[i]
  end
  for c = 1, n do
    local piv, pv = c, abs(M[c][c])
    for r = c + 1, n do if abs(M[r][c]) > pv then piv, pv = r, abs(M[r][c]) end end
    if pv < 1e-15 then return nil end
    M[c], M[piv] = M[piv], M[c]
    for r = c + 1, n do
      local k = M[r][c] / M[c][c]
      if k ~= 0 then for j = c, n + 1 do M[r][j] = M[r][j] - k * M[c][j] end end
    end
  end
  local x = {}
  for i = n, 1, -1 do
    local s = M[i][n + 1]
    for j = i + 1, n do s = s - M[i][j] * x[j] end
    x[i] = s / M[i][i]
  end
  return x
end

-- JᵀJ y Jᵀr con derivadas numéricas
local function normal(p, f, obs, use, r, m)
  local J = {}
  local r2 = {}
  for j = 1, NP do
    local keep = p[j]
    p[j] = keep + STEP[j]
    residuals(p, f, obs, use, r2)
    p[j] = keep
    local col = {}
    for k = 1, m do col[k] = (r2[k] - r[k]) / STEP[j] end
    J[j] = col
  end
  local JtJ, Jtr = {}, {}
  for a = 1, NP do
    JtJ[a] = {}
    local s = 0
    for k = 1, m do s = s + J[a][k] * r[k] end
    Jtr[a] = s
    for b = 1, NP do
      local t = 0
      for k = 1, m do t = t + J[a][k] * J[b][k] end
      JtJ[a][b] = t
    end
  end
  return JtJ, Jtr
end

-- Levenberg-Marquardt desde p (se modifica): devuelve el coste final
local function fit(p, f, obs, use)
  local r, rt = {}, {}
  local m, mo = residuals(p, f, obs, use, r)
  local c = sumsq(r, m)
  local lambda = 1e-3
  for _ = 1, 60 do
    local JtJ, Jtr = normal(p, f, obs, use, r, m)
    local better = false
    for _ = 1, 12 do
      local Aa = {}
      for a = 1, NP do
        Aa[a] = {}
        for b = 1, NP do Aa[a][b] = JtJ[a][b] end
        Aa[a][a] = JtJ[a][a] * (1 + lambda) + 1e-9
      end
      local nb = {}
      for a = 1, NP do nb[a] = -Jtr[a] end
      local d = solve(Aa, nb, NP)
      if not d then break end
      local q = {}
      for a = 1, NP do q[a] = p[a] + d[a] end
      q[4], q[5] = wrap(q[4]), max(-1.4, min(1.4, q[5]))
      local mt = residuals(q, f, obs, use, rt)
      local ct = sumsq(rt, mt)
      if ct < c then
        local gain = c - ct
        for a = 1, NP do p[a] = q[a] end
        r, rt = rt, r
        c = ct
        lambda = max(lambda / 4, 1e-9)
        better = gain > 1e-7 * (c + 1)
        break
      end
      lambda = lambda * 6
    end
    if not better then break end
  end
  return c, r, m, mo
end

-- rumbo e inclinación que explican la lectura más lejana desde la posición (X, Y, Z)
-- (para la brújula) dónde saldría un punto desde la cámara p = { X, Y, Z, rumbo, inclinación, escala }
function A.Project(p, f, ax, ay, az) return project(p, f, ax, ay, az) end

local function aimFrom(obs, f, X, Y, Z)
  local best, bd
  for _, o in ipairs(obs) do
    local d = sqrt((o[1] - X) ^ 2 + (o[2] - Y) ^ 2)
    if not bd or d > bd then best, bd = o, d end
  end
  local b = atan2(best[2] - Y, best[1] - X)
  local e = atan2(best[3] - Z, bd)
  local pitch = best[5] and atan2(best[5], f) - e or (priorP and priorP[1] or 0.6)
  local x = best[4]
  if not best[5] and best.edge then
    -- pegada: el punto está más allá en la misma línea, a la altura que da la inclinación
    local yp = f * math.tan(pitch + e)
    if yp * best.edge > 0 and abs(yp) > abs(best.edge) then x = x * yp / best.edge end
  end
  return wrap(b + atan2(x, f * cos(pitch))), pitch
end

-- obs: { { X, Y, Z del ancla, x, y en px desde el centro (y = nil y edge = su altura: pegada al borde) }, ... };
-- f: focal en px (lo que se cree); starts: { { X, Y, Z [, rumbo, inclinación] }, ... } sitios de donde
-- partir; lens: { escala, error } de la lente aprendida (si no, 1 ± 5 %); prior: { z = { v, err },
-- pitch = { v, err } } lo que se sabe de la cámara (hace falta si casi todas solo dan la x).
-- Devuelve { x, y, z (cámara), yaw, pitch, scale, rms (px), sig (yd), n, used = { índices } }
-- o nil y el porqué.
function A.Solve(obs, f, starts, lens, prior)
  lensC, lensS = lens and lens[1] or 1, lens and lens[2] or 0.05
  priorZ, priorP = prior and prior.z, prior and prior.pitch
  if not obs or #obs < A.MIN_N then return nil, "pocas" end
  local bestP, bestC
  local use = {}
  for i = 1, #obs do use[i] = true end
  for _, s in ipairs(starts or {}) do
    local tries = {}
    local yaw0, pitch0 = aimFrom(obs, f, s[1], s[2], s[3])
    tries[1] = { s[1], s[2], s[3], yaw0, pitch0, lensC }
    if s[4] then tries[2] = { s[1], s[2], s[3], s[4], s[5] or pitch0, lensC } end
    for _, p in ipairs(tries) do
      local c = fit(p, f, obs, use)
      if not bestC or c < bestC then bestP, bestC = p, c end
    end
  end
  if not bestP then return nil, "sin inicio" end
  local p = bestP
  -- si no cuadra todo, fuera la lectura sin la que mejor cuadra lo demás (una cada vez, mientras
  -- queden bastantes y quitarla arregle de verdad)
  local n = #obs
  local c, r, m, mo = fit(p, f, obs, use)
  local function rmsOf(cost, k) return sqrt(cost / max(k, 1)) end
  while n > A.MIN_N and rmsOf(c, mo) > CLEAN do
    local bi, bp, bc, bmo
    for i = 1, #obs do
      if use[i] then
        use[i] = false
        local q = {}
        for k = 1, NP do q[k] = p[k] end
        local ci, _, _, moi = fit(q, f, obs, use)
        use[i] = true
        if not bc or ci < bc then bi, bp, bc, bmo = i, q, ci, moi end
      end
    end
    if not bi or rmsOf(bc, bmo) > 0.6 * rmsOf(c, mo) then break end
    use[bi] = false
    n = n - 1
    p = bp
    c, r, m, mo = fit(p, f, obs, use)
  end
  local resid = 0
  for k = 1, mo do resid = resid + r[k] * r[k] end
  local rms = sqrt(resid / max(mo, 1))
  if n < A.MIN_N then return nil, "pocas" end
  -- lo incierto de la posición: el error de las lecturas por (JᵀJ)⁻¹
  local JtJ = normal(p, f, obs, use, r, m)
  local dof = max(mo - NP + (m - mo), 1)
  local s2 = max(resid / dof, PX_SIG * PX_SIG)
  local e1 = solve(JtJ, { 1, 0, 0, 0, 0, 0 }, NP)
  local e2 = solve(JtJ, { 0, 1, 0, 0, 0, 0 }, NP)
  local e3 = solve(JtJ, { 0, 0, 1, 0, 0, 0 }, NP)
  if not (e1 and e2 and e3) then return nil, "singular" end
  local sig = sqrt(max(s2 * (e1[1] + e2[2]), 0))
  local sigZ = sqrt(max(s2 * e3[3], 0))
  local used = {}
  for i = 1, #obs do if use[i] then used[#used + 1] = i end end
  local res = { x = p[1], y = p[2], z = p[3], yaw = p[4], pitch = p[5], scale = p[6], rms = rms, sig = sig,
    sigZ = sigZ, n = n, used = used }
  if rms > A.RMS_MAX then return nil, "rms", res end
  if sig > A.SIG_MAX or sig ~= sig then return nil, "sigma", res end
  return res
end

A.HEAD = 1.8   -- yd de los pies al punto que mira la cámara

-- de la cámara a tus pies: estás delante de ella, a la distancia del zoom, y por debajo
function A.Player(r, zoom)
  zoom = zoom or 0
  local h = zoom * cos(r.pitch)
  return r.x + h * cos(r.yaw), r.y + h * sin(r.yaw), r.z - zoom * sin(r.pitch) - A.HEAD
end
