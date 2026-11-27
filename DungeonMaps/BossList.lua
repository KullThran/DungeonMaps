-- Dungeon Maps · Lista de jefes
-- Columna con los jefes de la instancia en orden: derrotados en gris, sin localizar atenuados
-- y marcados. Un clic en un jefe con sitio centra el mapa en él.

local _, ns = ...
local L = {}
ns.BossList = L

local T = function(...) return ns.T(...) end
local target = setmetatable({}, { __mode = "k" })   -- botón -> { x, y } del jefe
local WIDTH, ROW = 220, 17

local function name(m)
  return (m.lname and m.lname[ns.LOCALE]) or m.name or "?"
end

-- parent: el área del mapa; style: "paper" (atlas) o "world" (mapa del mundo)
function L.Attach(parent, style)
  local list = CreateFrame("Frame", nil, parent)
  list:SetWidth(WIDTH)
  -- en el mapa del mundo, debajo del nombre de la instancia y del estado del localizador
  list:SetPoint("TOPLEFT", parent, "TOPLEFT", 6, style == "world" and -54 or -6)
  list:SetFrameLevel(parent:GetFrameLevel() + 10)
  local bg = list:CreateTexture(nil, "BACKGROUND")
  bg:SetAllPoints()
  bg:SetColorTexture(0.03, 0.025, 0.02, 0.72)
  list.title = list:CreateFontString(nil, "OVERLAY")
  list.title:SetFont(ns.FONT_TITLE or "Fonts\\MORPHEUS.TTF", 13, "")
  list.title:SetPoint("TOPLEFT", 8, -6)
  list.title:SetTextColor(0.95, 0.78, 0.40)
  list.title:SetText(T("bosses_list_title"))
  list.style = style
  list.buttons, list.rows = {}, {}
  list:SetHeight(28)
  return list
end

local function button(list, i)
  local b = list.buttons[i]
  if b then return b end
  b = CreateFrame("Button", nil, list)
  b:SetSize(WIDTH - 12, ROW)
  b:SetPoint("TOPLEFT", list, "TOPLEFT", 8, -24 - (i - 1) * ROW)
  b.text = b:CreateFontString(nil, "OVERLAY")
  b.text:SetPoint("LEFT")
  b.text:SetWidth(WIDTH - 14)
  b.text:SetJustifyH("LEFT")
  local hl = b:CreateTexture(nil, "HIGHLIGHT")
  hl:SetAllPoints()
  hl:SetColorTexture(0.95, 0.78, 0.40, 0.12)
  b:SetScript("OnClick", function(self)
    local t = target[self]
    if t and list.onPick then list.onPick(t[1], t[2]) end
  end)
  list.buttons[i] = b
  return b
end

-- vuelve a pintar la lista del mapa; onPick(x, y) al pulsar un jefe con sitio
function L.Update(list, mapID, onPick)
  if not list then return end
  wipe(list.rows)
  if not mapID or (ns.db and ns.db.bosses == false) then list:Hide() return end
  local bosses = {}
  for _, m in ipairs(ns.Bosses.List(mapID)) do
    if m.kind == "boss" then bosses[#bosses + 1] = m end
  end
  if #bosses == 0 then list:Hide() return end
  table.sort(bosses, function(a, b) return (a.order or 999) < (b.order or 999) end)
  list.onPick = onPick
  for i, m in ipairs(bosses) do
    local b = button(list, i)
    local located = m.at and #m.at > 0
    local text = ("%d. %s"):format(m.order or i, name(m))
    if not located then text = text .. "  |cff8a8070(" .. T("boss_unlocated") .. ")|r" end
    b.text:SetFont(ns.FONT_TEXT or "Fonts\\FRIZQT__.TTF", 11, "")
    b.text:SetText(text)
    if ns.Bosses.IsKilled(m.enc) then
      b.text:SetTextColor(0.5, 0.5, 0.5)
    elseif not located then
      b.text:SetTextColor(0.62, 0.58, 0.52)
    else
      b.text:SetTextColor(0.91, 0.87, 0.80)
    end
    target[b] = located and { m.at[1][1], m.at[1][2] } or nil
    b:Show()
    list.rows[i] = { enc = m.enc, text = text, located = located and true or false, button = b }
  end
  for i = #bosses + 1, #list.buttons do list.buttons[i]:Hide() end
  list:SetHeight(30 + #bosses * ROW)
  list:Show()
end
