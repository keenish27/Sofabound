-- The flight list's panel beside Blizzard's flight map (spec 039). Only our own unprotected frames; no keys,
-- cursor calls or events. TaxiFrame is only anchored to.
local _, ns = ...

local type, pcall, ipairs = type, pcall, ipairs
local math_min, math_max = math.min, math.max
local CreateFrame = CreateFrame
-- TaxiFrame, UIParent and Blizzard's texts, color and money formatter are read at call time.

local ControllerUI, ScrollList, ChoiceBox = ns.ControllerUI, ns.ScrollList, ns.ChoiceBox
local Art, WindowParts, FlightListState = ns.RingEditorArt, ns.WindowParts, ns.FlightListState

local FlightListPanel = {}
ns.FlightListPanel = FlightListPanel

local PANEL_NAME, FOOTER_NAME = "SofaboundFlightListPanel", "SofaboundFlightListFooter"
local TEMPLATE = "DefaultPanelTemplate"
local TITLE = "Flight List"

local PANEL_W, MAX_PANEL_H, GAP = 280, 608, 8
local FRONT_LEVEL = 2000 -- within HIGH, while the map has focus
local EXTRA_H = 40 -- the panel's height over the list's
local INSET = { x = 8, y = 26, w = 266, trim = 32 }
local LIST = { x = 32, y = 30, w = 236, minH = 88 }
local ROW_W, ROW_H, PITCH = 223, 20, 22
local HEADING_X, NAME_X, PRICE_PAD, NAME_GAP, ARROW_X = 4, 14, 6, 8, 7

local GLOW = { atlas = "gamepad-uiframemetal-focus", scale = 0.5, left = -10, top = 14, right = 14,
  bottom = -14, level = 505 }
local BAR_ATLAS, BAR_COLOR = "Options_List_Active", { 1, 1, 1, 0.12 }
local WHITE, GREEN = { 1, 1, 1 }, { 0.1, 1, 0.1 }

local KEYS = {
  { bindingKey = "PAD1", fallbackText = "A" },
  { bindingKey = "PADLSHOULDER", fallbackText = "LB" },
  { bindingKey = "PADRSHOULDER", fallbackText = "RB" },
  { bindingKey = "PAD2", fallbackText = "B" },
}

local panel, list, footer, arrow -- made at the first Draw
local rows = {}
local drawn -- { state, focused } of the last Draw, for redraws on scroll
local ownLevel -- the panel's level from before it came to the front; nil while it isn't

local function Text(name, fallback) return ns.RingBarLayout.Text(_G, name, fallback) end

--- The heading for names with no zone, for FlightListState.New.
function FlightListPanel.OtherText() return Text("OTHER", "Other") end

---------------------------------------------------------------------------
-- Rows
---------------------------------------------------------------------------
--- What `fn` returns when it's a string, else nil. Never raises.
local function Formatted(fn, ...)
  local ok, text = pcall(fn, ...)
  if ok and type(text) == "string" then return text end
  return nil
end

local function PriceText(cost)
  if type(cost) ~= "number" then return "" end
  local util = MoneyFormatterUtil
  local text = type(util) == "table" and Formatted(util.FormatMoney, cost, GameTooltipMoneyFormat)
  return text or Formatted(GetMoneyString, cost) or ""
end

local function GetRGB(color) return color:GetRGB() end

local function GreenColor()
  local ok, r, g, b = pcall(GetRGB, GREEN_FONT_COLOR)
  if ok and type(r) == "number" and type(g) == "number" and type(b) == "number" then return r, g, b end
  return GREEN[1], GREEN[2], GREEN[3]
end

local function NewText(row, font, x)
  local text = row:CreateFontString(nil, "ARTWORK", font)
  text:SetPoint("LEFT", row, "LEFT", x, 0)
  text:SetJustifyH("LEFT")
  text:SetWordWrap(false)
  text:SetMaxLines(1)
  return text
end

local function NewRow()
  local row = CreateFrame("Frame", nil, list:GetClip())
  row:SetSize(ROW_W, ROW_H)
  row.bar = row:CreateTexture(nil, "BACKGROUND")
  row.bar:SetAllPoints()
  WindowParts.SetArt(row.bar, BAR_ATLAS, BAR_COLOR)
  row.heading = NewText(row, "GameFontNormal", HEADING_X)
  row.name = NewText(row, "GameFontHighlight", NAME_X)
  row.price = row:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
  row.price:SetPoint("RIGHT", row, "RIGHT", -PRICE_PAD, 0)
  row.price:SetJustifyH("RIGHT")
  return row
end

--- Sets the price (or "You are here") and its color, and returns its drawn width.
local function FillPrice(row, point)
  local r, g, b = WHITE[1], WHITE[2], WHITE[3]
  local text = ""
  if point and point.current then
    text = Text("TAXINODEYOUAREHERE", "You are here")
    r, g, b = GreenColor()
  elseif point then
    text = PriceText(point.cost)
  end
  row.price:SetTextColor(r, g, b, 1)
  row.price:SetText(text)
  if text == "" then return 0 end
  return row.price:GetStringWidth()
end

--- Rows are reused, so everything a slot can set is set each time.
local function FillRow(row, slot)
  local priceW = FillPrice(row, slot.point) -- first: the name's width depends on it
  local nameW = ROW_W - NAME_X - PRICE_PAD
  if priceW > 0 then nameW = math_max(0, nameW - priceW - NAME_GAP) end
  row.heading:SetWidth(ROW_W - HEADING_X - PRICE_PAD)
  row.heading:SetText(slot.heading or "")
  row.name:SetWidth(nameW)
  row.name:SetText(slot.point and slot.label or "")
  row.bar:Hide()
  row:Show()
end

local function FillRows(slots)
  for i, slot in ipairs(slots) do
    rows[i] = rows[i] or NewRow()
    FillRow(rows[i], slot)
  end
  for i = #slots + 1, #rows do rows[i]:Hide() end
end

---------------------------------------------------------------------------
-- Looks
---------------------------------------------------------------------------
--- Whether the whole of row `index` is in view.
local function InView(index)
  local top, offset = (index - 1) * PITCH, list:GetOffset()
  return top >= offset and top + ROW_H <= offset + list:GetViewHeight()
end

local function InList()
  return drawn.focused and drawn.state.area == "list"
end

--- Places the rows at the scroll offset, with the selected row's bar and arrow.
local function Position()
  if not drawn then return end
  local slots, selected = drawn.state.slots, drawn.state.selected
  local offset, clip = list:GetOffset(), list:GetClip()
  for i = 1, #slots do
    local row = rows[i]
    if row then
      row:ClearAllPoints()
      row:SetPoint("TOPLEFT", clip, "TOPLEFT", 0, offset - (i - 1) * PITCH)
      row.bar:SetShown(i == selected)
    end
  end
  local target = InList() and selected and InView(selected) and rows[selected] or nil
  if target then
    arrow:ClearAllPoints()
    arrow:SetPoint("RIGHT", target, "LEFT", ARROW_X, 0)
    arrow:SetFrameLevel(WindowParts.ArrowLevel(panel, true))
  end
  ChoiceBox.ShowPointer(arrow, target ~= nil)
end

local function FooterItems(state)
  local inList = state.area == "list"
  local items = {
    { label = Text("ACTION_LABEL_SELECT", "Select"), enabled = FlightListState.CanFly(state) },
    nil, nil,
    { label = Text("FRAME_ACTION_CLOSE", "Close"), enabled = true },
  }
  if inList then
    items[2] = { label = Text("FLIGHT_MAP", "Flight Map"), enabled = true }
  else
    items[3] = { label = TITLE, enabled = true }
  end
  return items
end

local function DrawFooter(state, focused, refreshLook)
  if not focused then
    ControllerUI.HideFooter(footer)
    return
  end
  footer:ClearAllPoints()
  if state.area == "list" then
    footer:SetPoint("TOP", panel, "BOTTOM", 0, -4)
  else
    footer:SetPoint("TOPLEFT", TaxiFrame, "BOTTOMLEFT", 0, -GAP)
  end
  ControllerUI.SetFooterPrompts(footer, FooterItems(state), refreshLook)
end

---------------------------------------------------------------------------
-- The panel
---------------------------------------------------------------------------
--- The template's title, or the dialog art with our own title when the template is missing.
local function DrawFrameArt()
  if panel.templated and type(panel.SetTitle) == "function" then
    panel:SetTitle(TITLE)
    panel.glow = Art.NewFocusGlow(panel, panel, GLOW)
    return
  end
  Art.DecorateDialog(panel, Art.DIALOG_BACKGROUND_DARK)
  panel.title = panel:CreateFontString(nil, "ARTWORK", "GameFontNormal")
  panel.title:SetPoint("TOP", panel, "TOP", 0, -8)
  panel.title:SetText(TITLE)
end

local function Build()
  panel = WindowParts.NewFromTemplate("Frame", PANEL_NAME, UIParent, TEMPLATE)
  panel:Hide()
  panel:SetFrameStrata("MEDIUM")
  panel:SetClampedToScreen(true)
  panel:SetPoint("TOPLEFT", TaxiFrame, "TOPRIGHT", GAP, 0)
  panel:SetSize(PANEL_W, LIST.minH + EXTRA_H)
  panel:EnableMouse(true) -- clicks mustn't reach what's behind
  DrawFrameArt()
  panel.inset = WindowParts.NewInset(panel, INSET.x, -INSET.y, INSET.w, LIST.minH + EXTRA_H - INSET.trim)
  list = ScrollList.New(panel, { x = LIST.x, y = -LIST.y, width = LIST.w, height = LIST.minH, rowHeight = PITCH })
  list:SetOnScroll(Position)
  arrow = ChoiceBox.NewPointer(panel, "RIGHT")
  footer = ControllerUI.NewFooter(FOOTER_NAME, panel, KEYS)
end

--- Sizes the panel, inset and list for `count` slots.
local function Resize(count)
  local listH = math_min(math_max(count * PITCH, LIST.minH), MAX_PANEL_H - EXTRA_H)
  local panelH = listH + EXTRA_H
  panel:SetSize(PANEL_W, panelH)
  panel.inset:SetSize(INSET.w, panelH - INSET.trim)
  list:SetSize(LIST.w, listH)
  list:SetContentHeight(count * PITCH)
end

-- HIGH at a raised level: parts of Blizzard's windows are HIGH, and DIALOG would cover red error text and pop-ups.
local function SetInFront(front)
  if front == (ownLevel ~= nil) then return end
  if front then
    ownLevel = panel:GetFrameLevel()
    panel:SetFrameStrata("HIGH")
    panel:SetFrameLevel(FRONT_LEVEL)
  else
    panel:SetFrameStrata("MEDIUM")
    panel:SetFrameLevel(ownLevel)
    ownLevel = nil
  end
end

--- Shows the panel and draws FlightListState's `state`. `focused`: the map has controller focus.
--  `refreshLook` also redraws the footer's key icons.
function FlightListPanel.Draw(state, focused, refreshLook)
  if not panel then
    if type(TaxiFrame) ~= "table" then return end
    Build()
  end
  drawn = nil -- resizing scrolls, and the rows aren't filled yet
  panel:Show()
  Resize(#state.slots)
  FillRows(state.slots)
  drawn = { state = state, focused = focused and true or false }
  SetInFront(drawn.focused)
  Position() -- after: the arrow takes its level from the border
  if panel.glow then Art.ShowGlow(panel.glow, InList()) end
  DrawFooter(state, drawn.focused, refreshLook)
end

--- Scrolls to the selected row, and its zone heading when that's the slot above. Call after Draw.
function FlightListPanel.Reveal(state)
  local index = state.selected
  if not panel or not index then return end
  local offset, view, max = list:GetOffset(), list:GetViewHeight(), list:GetMaxOffset()
  local above = state.slots[index - 1]
  if above and above.heading then
    offset = ScrollList.OffsetToShow(index - 1, PITCH, offset, view, max)
  end
  list:SetOffset(ScrollList.OffsetToShow(index, PITCH, offset, view, max))
end

--- Allowed in combat: nothing here is protected.
function FlightListPanel.Hide()
  if not panel then return end
  ControllerUI.HideFooter(footer)
  ChoiceBox.ShowPointer(arrow, false)
  panel:Hide()
end

function FlightListPanel.IsShown()
  return panel ~= nil and panel:IsShown()
end

--- The frames, for tests. Empty before the first Draw.
function FlightListPanel.Widgets()
  return { panel = panel, list = list, arrow = arrow, footer = footer, rows = rows }
end
