-- Dungeon Maps · dónde está la Feria de la Luna Negra
-- La Feria pasa una semana en el bosque de Elwynn y, al mes siguiente, una semana a los pies de
-- Cima del Trueno (Mulgore). Quien trabaja en ella (Morja, de "Retoño de Jubjub") solo está allí
-- esos días. Se mira primero el calendario del juego (las fiestas 263 y 264 de Holidays.db2) y, si
-- aún no ha cargado, el calendario de la propia build 1.60.1.71139 que va aquí abajo.

local _, ns = ...

local DM = {}
ns.Darkmoon = DM

local ELWYNN, MULGORE = 263, 264
-- zonas del mapa del mundo donde se monta cada una
DM.ZONES = { [ELWYNN] = { 1429 }, [MULGORE] = { 1412, 1456 } }
local LENGTH = 168 * 60          -- minutos que dura (Holidays.db2: 168 horas)
local START_HOUR = 4             -- empieza a las 04:00, hora del reino

-- comienzos de cada Feria (Holidays.db2 de la build): { año, mes, día, fiesta }
-- La de Elwynn del db2 acaba en 2027-11 y la de Mulgore trae además 2028-02-07: falta la de
-- enero de 2028, y su fecha no se puede deducir (con el primer viernes en día 7, unas veces
-- empieza el lunes 3 y otras el 10). Por eso la lista se corta en 2027-12: más vale no decir
-- nada que anunciar Mulgore en febrero estando la Feria en Elwynn.
local SCHEDULE = {
  { 2024, 12, 9, MULGORE },
  { 2025, 1, 6, ELWYNN }, { 2025, 2, 10, MULGORE }, { 2025, 3, 10, ELWYNN }, { 2025, 4, 7, MULGORE },
  { 2025, 5, 5, ELWYNN }, { 2025, 6, 9, MULGORE }, { 2025, 7, 7, ELWYNN }, { 2025, 8, 4, MULGORE },
  { 2025, 9, 8, ELWYNN }, { 2025, 10, 6, MULGORE }, { 2025, 11, 10, ELWYNN }, { 2025, 12, 8, MULGORE },
  { 2026, 1, 5, ELWYNN }, { 2026, 2, 9, MULGORE }, { 2026, 3, 9, ELWYNN }, { 2026, 4, 6, MULGORE },
  { 2026, 5, 4, ELWYNN }, { 2026, 6, 8, MULGORE }, { 2026, 7, 6, ELWYNN }, { 2026, 8, 3, MULGORE },
  { 2026, 9, 7, ELWYNN }, { 2026, 10, 5, MULGORE }, { 2026, 11, 9, ELWYNN }, { 2026, 12, 7, MULGORE },
  { 2027, 1, 4, ELWYNN }, { 2027, 2, 8, MULGORE }, { 2027, 3, 8, ELWYNN }, { 2027, 4, 5, MULGORE },
  { 2027, 5, 3, ELWYNN }, { 2027, 6, 7, MULGORE }, { 2027, 7, 5, ELWYNN }, { 2027, 8, 9, MULGORE },
  { 2027, 9, 6, ELWYNN }, { 2027, 10, 4, MULGORE }, { 2027, 11, 8, ELWYNN }, { 2027, 12, 6, MULGORE },
}

-- días desde el 1 de enero de 1970 (sin husos: todo va en hora del reino)
local function dayNum(y, m, d)
  if m <= 2 then y = y - 1 end
  local era = math.floor(y / 400)
  local yoe = y - era * 400
  local mp = (m + 9) % 12
  local doy = math.floor((153 * mp + 2) / 5) + d - 1
  local doe = yoe * 365 + math.floor(yoe / 4) - math.floor(yoe / 100) + doy
  return era * 146097 + doe - 719468
end
local function stamp(y, m, d, h, mi)
  return (dayNum(y, m, d) * 24 + (h or 0)) * 60 + (mi or 0)
end
-- y al revés, para escribir la fecha
local function civil(minutes)
  local z = math.floor(minutes / 1440) + 719468
  local era = math.floor(z / 146097)
  local doe = z - era * 146097
  local yoe = math.floor((doe - math.floor(doe / 1460) + math.floor(doe / 36524) - math.floor(doe / 146096)) / 365)
  local doy = doe - (365 * yoe + math.floor(yoe / 4) - math.floor(yoe / 100))
  local mp = math.floor((5 * doy + 2) / 153)
  local d = doy - math.floor((153 * mp + 2) / 5) + 1
  local m = mp < 10 and mp + 3 or mp - 9
  return yoe + era * 400 + (m <= 2 and 1 or 0), m, d
end
DM._stamp, DM._civil = stamp, civil

-- ahora, en hora del reino
local function now()
  if DM._now then return DM._now end
  local t = C_DateAndTime and C_DateAndTime.GetCurrentCalendarTime
    and select(2, pcall(C_DateAndTime.GetCurrentCalendarTime))
  if type(t) == "table" and t.year and t.month and t.monthDay then
    return stamp(t.year, t.month, t.monthDay, t.hour, t.minute)
  end
  if type(date) == "function" then
    local d = date("*t")
    if type(d) == "table" then return stamp(d.year, d.month, d.day, d.hour, d.min) end
  end
  return nil
end

---------------------------------------------------------------------------
-- Calendario del juego
---------------------------------------------------------------------------
local opened = false
local function openCalendar()
  if opened or not (C_Calendar and C_Calendar.OpenCalendar) then return end
  opened = true
  pcall(C_Calendar.OpenCalendar)
end

-- dentro de las instancias el calendario devuelve valores secretos: compararlos o sumarlos da error,
-- así que solo se usa lo legible (ns.Plain) y lo demás cuenta como «sin dato»
local function P(v) return ns.Plain(v) end

local function timeOf(t, endOfDay)
  if type(t) ~= "table" then return nil end
  local y, m, d = P(t.year), P(t.month), P(t.monthDay)
  if not (y and m and d) then return nil end
  return stamp(y, m, d, P(t.hour) or (endOfDay and 24 or 0), P(t.minute))
end

-- las Ferias que trae el calendario (este mes, el anterior y los dos siguientes), o nil
local function fromCalendar()
  local C = C_Calendar
  if not (C and C.GetNumDayEvents and C.GetDayEvent and C.GetMonthInfo) then return nil end
  local found = {}
  for offset = -1, 2 do
    local okInfo, info = pcall(C.GetMonthInfo, offset)
    local year, month, numDays
    if okInfo and type(info) == "table" then year, month, numDays = P(info.year), P(info.month), P(info.numDays) end
    if year and month and tonumber(numDays) then
      for day = 1, tonumber(numDays) do
        local okN, n = pcall(C.GetNumDayEvents, offset, day)
        for i = 1, (okN and tonumber(P(n)) or 0) do
          local okE, e = pcall(C.GetDayEvent, offset, day, i)
          local id = okE and type(e) == "table" and P(e.eventID)
          if id == ELWYNN or id == MULGORE then
            local s = timeOf(e.startTime) or stamp(year, month, day, 0)
            local f = timeOf(e.endTime, true) or stamp(year, month, day, 24)
            local last = found[#found]
            if last and last.id == id and s <= last.stop + 1440 then
              if f > last.stop then last.stop = f end
              if s < last.start then last.start = s end
            else
              found[#found + 1] = { id = id, start = s, stop = f }
            end
          end
        end
      end
    end
  end
  return #found > 0 and found or nil
end

local function fromSchedule()
  local list = {}
  for _, e in ipairs(SCHEDULE) do
    local s = stamp(e[1], e[2], e[3], START_HOUR)
    list[#list + 1] = { id = e[4], start = s, stop = s + LENGTH }
  end
  return list
end

-- { now = id o nil, stop = fin, next = id, start = comienzo de la siguiente }
local cache, cacheAt, lastKey
local function compute()
  local t = now()
  if not t then return {} end
  local st = {}
  for _, list in ipairs({ fromCalendar() or {}, fromSchedule() }) do
    for _, e in ipairs(list) do
      if not st.now and e.start <= t and t < e.stop then st.now, st.stop = e.id, e.stop end
      if e.start > t and (not st.start or e.start < st.start) then st.next, st.start = e.id, e.start end
    end
    if st.now or st.next then break end
  end
  return st
end

function DM.State()
  local t = GetTime and GetTime() or 0
  if not cache or not cacheAt or t - cacheAt > 60 or t < cacheAt then
    openCalendar()
    cache, cacheAt = compute(), t
    local key = tostring(cache.now) .. ":" .. tostring(cache.next)
    -- la Feria ha cambiado de sitio: los sitios de las misiones se vuelven a elegir
    if lastKey and key ~= lastKey and ns.QuestLoot and ns.QuestLoot.Refresh then ns.QuestLoot.Refresh() end
    lastKey = key
  end
  return cache
end

function DM.Invalidate() cacheAt = nil end

-- la fiesta (263/264) a cuyo sitio hay que ir: la que está ahora o, si no hay, la siguiente
function DM.Target()
  local st = DM.State()
  return st.now or st.next
end

local function inZones(id, zone)
  for _, z in ipairs(DM.ZONES[id] or {}) do if z == zone then return true end end
  return false
end
DM.InZones = inZones

-- ¿es un sitio de la Feria? (sale en Elwynn y también en Mulgore o Cima del Trueno)
function DM.IsFairePlace(spots)
  if type(spots) ~= "table" or #spots < 2 then return false end
  local e, m = false, false
  for _, w in ipairs(spots) do
    if type(w) == "table" then
      e = e or inZones(ELWYNN, w[1])
      m = m or inZones(MULGORE, w[1])
    end
  end
  return e and m
end

-- de los sitios, el de la Feria de ahora (o de la siguiente)
function DM.PickSpot(spots)
  local id = DM.Target()
  if not id then return nil end
  for _, w in ipairs(spots) do
    if type(w) == "table" and inZones(id, w[1]) then return w end
  end
end

-- fecha corta en el idioma del cliente: "7 dic", "Dec 7", "12月7日"...
function DM.DateText(minutes)
  local _, m, d = civil(minutes)
  local T = ns.T
  local months = {}
  for name in tostring(T("ql_dmf_months")):gmatch("[^,]+") do months[#months + 1] = name end
  local fmt = T("ql_dmf_date")
  return (fmt:gsub("{d}", tostring(d)):gsub("{n}", tostring(m)):gsub("{M}", months[m] or tostring(m)))
end

-- una línea para la ficha: si la Feria está ahora y dónde, o cuándo y dónde llega
function DM.Note(zoneName)
  local st = DM.State()
  local T = ns.T
  local function where(id)
    local z = DM.ZONES[id] and DM.ZONES[id][1]
    return (z and zoneName and zoneName(z)) or (id == ELWYNN and T("ql_dmf_elwynn") or T("ql_dmf_mulgore"))
  end
  if st.now then
    return T("ql_dmf_now", where(st.now), DM.DateText(st.stop - 1)), true
  elseif st.next then
    return T("ql_dmf_next", DM.DateText(st.start), where(st.next)), false
  end
end

local ev = CreateFrame("Frame")
for _, e in ipairs({ "PLAYER_ENTERING_WORLD", "CALENDAR_UPDATE_EVENT_LIST" }) do
  pcall(ev.RegisterEvent, ev, e)
end
ev:SetScript("OnEvent", function(_, event)
  if event == "PLAYER_ENTERING_WORLD" then openCalendar() end
  DM.Invalidate()
  if event == "CALENDAR_UPDATE_EVENT_LIST" then DM.State() end
end)
