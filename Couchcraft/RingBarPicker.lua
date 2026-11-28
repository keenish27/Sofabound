-- The ring slot picker's frames and drawing (spec 016): a small copy of Blizzard's gamepad action
-- bar layout. Page tabs 1-3, four rows (Top, LT, RT, LT+RT) each with a D-pad diamond and a face
-- button diamond of four slots, and an info line under the grid. RingEditor.lua parents the widget
-- into its window, feeds it a view and handles the clicks; this file decides nothing about placing.
--
-- Rules for this file:
--  * Plain, unprotected frames only: Frame and Button with no template and no secure template. No
--    Blizzard frame is named, hooked, inherited or driven; Blizzard's art is reused by atlas name
--    only, set on Couchcraft's own textures (the names are in ART below, each with the export file
--    it was read in). Nothing is copied from Blizzard code.
--  * Every atlas is checked with ControllerUI.HasAtlas when it is applied. A missing atlas gives a
--    plain colour (or nothing, for pure decoration) and never an error.
--  * Icons from the client (the slot icon) may be secret values: they are only passed on to a
--    texture, never compared. Slot and action names are escaped for "|" before they are shown.
--  * Fonts are Blizzard's font objects (GameFontNormal gold labels, GameFontHighlight for the info
--    line). Locked slots are desaturated, as Blizzard's own edit mode draws them.
--
-- Size: WIDTH x HEIGHT (384 x 230) is the editor's right panel under the window's title. Slots are
-- 22 px; each diamond is 78 x 44 (left/right 28 px apart, up/down 11 px, so the four slots touch
-- but don't overlap). RingEditor (T5) may change the window size if it needs more room.
local _, ns = ...

local type, ipairs, pairs, tostring = type, ipairs, pairs, tostring
local floor = math.floor
local CreateFrame = CreateFrame

local RingBarPicker = {}
ns.RingBarPicker = RingBarPicker

local Layout = ns.RingBarLayout
local ControllerUI = ns.ControllerUI

-- Every atlas the picker uses. Where each was read in the Blizzard UI export (file names only, under
-- Blizzard_GamepadActionBars):
local ART = {
  ROW_FOCUS = "gamepad-actionbar-focus-bg-section", -- ActionBarTemplates.xml (BackgroundFocus)
  SLOT_EMPTY = "gamepad-actionbar-slot-bg-empty", -- ActionBarTemplates.xml
  SLOT_SELECT = "gamepad-actionbar-slot-frame-select", -- ActionBarTemplates.xml (ActiveHighlight)
  SHADOW = { -- ActionBarButton.xml (CircleShadow / SquareShadow)
    circle = "gamepad-actionbar-circleslot-dropshadow",
    square = "gamepad-actionbar-squareslot-dropshadow",
  },
  FOCUS = { -- ActionBarButton.xml (CircleShadowFocus / SquareShadowFocus)
    circle = "gamepad-actionbar-focus-bg-circ",
    square = "gamepad-actionbar-focus-bg-square",
  },
  GLOW = { -- ActionBarButton.xml (CircleGlowFocus / SquareGlowFocus)
    circle = "gamepad-actionbar-fx-circglw",
    square = "gamepad-actionbar-fx-squareglw",
  },
  MASK = { circle = "CircleMask", square = "SquareMask" }, -- ActionBarButton.xml
  PERMABOUND = "gamepad-actionbar-circleslot-permabound", -- ActionBarButton.xml, ActionBarEditFrame.lua
  -- The special icons of the locked Top bar face slots (ActionBarEditFrame.lua SetupNonBindableActionArt,
  -- ActionBarButton.xml). Interact is a file, not an atlas (SpecialActionIcon).
  LOCKED = {
    [5] = { file = "Interface\\Cursor\\Interact" },
    [6] = { atlas = "crosshair_inspect_32" },
    [7] = { atlas = "128-redbutton-exit" },
    [8] = { atlas = "gamepad-ability-icon-jump" },
  },
  -- Page tabs: "<prefix><page>-<state>" (PageUnit.lua builds the names; ActionBarTemplates.xml has
  -- page 1). The disabled state isn't used: every page can be picked.
  PAGE_PREFIX = "gamepad-actionbar-numericalpage-",
  PAGE_STATES = { "normal", "selected", "disabled" },
}
RingBarPicker.ART = ART

-- Sizes (see the header).
local WIDTH, HEIGHT = 384, 230
local SLOT, PX, PY = 22, 28, 11
local HEADER_H, ROW_H, ROW_STEP = 26, 44, 46
local LABEL_X = 6
local DIAMOND_X = { 110, 232 }
local TAB_SIZE, TAB_GAP = 24, 4
local GLYPH_SIZE = 18
RingBarPicker.WIDTH, RingBarPicker.HEIGHT = WIDTH, HEIGHT

local QUESTION_MARK_ICON = 134400

-- Plain-colour fallbacks for when an atlas is missing.
local ROW_COLOR = { 0, 0, 0, 0.25 }
local SLOT_COLOR = { 0.1, 0.1, 0.1, 0.8 }
local FOCUS_COLOR = { 1, 0.82, 0, 0.45 }
local GLOW_COLOR = { 0.2, 0.8, 0.4, 0.45 }
local LOCK_COLOR = { 0, 0, 0, 0.5 }
local TAB_COLOR, TAB_SELECTED_COLOR = { 0.15, 0.15, 0.15, 0.9 }, { 0.6, 0.48, 0, 0.9 }
local HOVER_COLOR = { 1, 1, 1, 0.15 }

local MODIFIER_TEXT = { PADLTRIGGER = "LT", PADRTRIGGER = "RT" }

local function SetColor(texture, color)
  texture:SetColorTexture(color[1], color[2], color[3], color[4])
end

--- A texture on `parent`: the atlas when this client knows it, else `color`, else it stays off
--  (`unavailable`). Created hidden; Toggle shows it.
local function NewArt(parent, layer, sublevel, atlas, color)
  local texture = parent:CreateTexture(nil, layer, nil, sublevel)
  if type(atlas) == "string" and ControllerUI.HasAtlas(atlas) then
    texture:SetAtlas(atlas)
  elseif color then
    SetColor(texture, color)
  else
    texture.unavailable = true
  end
  texture:Hide()
  return texture
end

local function Toggle(texture, on)
  if texture then texture:SetShown(on and not texture.unavailable and true or false) end
end

local function Pad(texture, parent, pad)
  texture:SetPoint("TOPLEFT", parent, "TOPLEFT", -pad, pad)
  texture:SetPoint("BOTTOMRIGHT", parent, "BOTTOMRIGHT", pad, -pad)
end

--- `name` with "|" doubled, so a player's macro or action name can't inject colour or texture codes
--  into a font string.
function RingBarPicker.EscapeName(name)
  if type(name) ~= "string" then return nil end
  return (name:gsub("|", "||"))
end

---------------------------------------------------------------------------------------------------
-- Building

local function NewMask(button, shape, icon)
  if type(button.CreateMaskTexture) ~= "function" or type(icon.AddMaskTexture) ~= "function" then return nil end
  local atlas = ART.MASK[shape]
  if not ControllerUI.HasAtlas(atlas) then return nil end
  local mask = button:CreateMaskTexture()
  mask:SetAllPoints(icon)
  mask:SetAtlas(atlas)
  icon:AddMaskTexture(mask)
  return mask
end

local function NewLockedArt(button, id, icon)
  local entry = ART.LOCKED[id]
  if not entry then return nil end
  local special = button:CreateTexture(nil, "ARTWORK", nil, 1)
  special:SetAllPoints(icon)
  if entry.file then
    special:SetTexture(entry.file)
  elseif type(entry.atlas) == "string" and ControllerUI.HasAtlas(entry.atlas) then
    special:SetAtlas(entry.atlas)
  else
    special.unavailable = true
  end
  special:SetDesaturated(true)
  special:Hide()
  return special
end

local function NewSlot(row, id, shape, x, y, callbacksOwner)
  local button = CreateFrame("Button", nil, row)
  button:SetSize(SLOT, SLOT)
  button:SetPoint("TOPLEFT", row, "TOPLEFT", x, -y)
  button:RegisterForClicks("LeftButtonUp")
  button.id, button.shape = id, shape
  button.shadow = NewArt(button, "BACKGROUND", -3, ART.SHADOW[shape])
  Pad(button.shadow, button, 3)
  button.halo = NewArt(button, "BACKGROUND", -2, ART.FOCUS[shape], FOCUS_COLOR)
  Pad(button.halo, button, 3)
  button.bg = NewArt(button, "BACKGROUND", -1, ART.SLOT_EMPTY, SLOT_COLOR)
  button.bg:SetAllPoints()
  button.icon = button:CreateTexture(nil, "ARTWORK")
  button.icon:SetPoint("TOPLEFT", button, "TOPLEFT", 2, -2)
  button.icon:SetPoint("BOTTOMRIGHT", button, "BOTTOMRIGHT", -2, 2)
  button.icon:Hide()
  button.mask = NewMask(button, shape, button.icon)
  button.special = NewLockedArt(button, id, button.icon)
  if button.special and button.mask then button.special:AddMaskTexture(button.mask) end
  button.lock = NewArt(button, "OVERLAY", 0, ART.PERMABOUND, LOCK_COLOR)
  button.lock:SetAllPoints()
  button.glow = NewArt(button, "OVERLAY", 1, ART.GLOW[shape], GLOW_COLOR)
  Pad(button.glow, button, 4)
  button.select = NewArt(button, "OVERLAY", 2, ART.SLOT_SELECT)
  button.select:SetAllPoints()
  local hover = button:CreateTexture(nil, "HIGHLIGHT")
  hover:SetAllPoints()
  SetColor(hover, HOVER_COLOR)
  button:SetScript("OnClick", function()
    local callbacks = callbacksOwner.callbacks
    if type(callbacks) == "table" and type(callbacks.onSlotClick) == "function" then
      callbacks.onSlotClick(callbacksOwner.page, id)
    end
  end)
  return button
end

local function NewGlyphs(row, bar)
  local glyphs = {}
  for i, key in ipairs(Layout.BARS[bar].modifiers) do
    local glyph = ControllerUI.NewKeyIcon(nil, row, key, MODIFIER_TEXT[key] or key, GLYPH_SIZE)
    glyph:SetPoint("TOPLEFT", row, "TOPLEFT", LABEL_X + (i - 1) * (GLYPH_SIZE + 2), -(ROW_H - GLYPH_SIZE - 4))
    glyphs[i] = glyph
  end
  return glyphs
end

local function NewRow(widget, bar)
  local row = CreateFrame("Frame", nil, widget)
  row:SetSize(WIDTH, ROW_H)
  row:SetPoint("TOPLEFT", widget, "TOPLEFT", 0, -(HEADER_H + (bar - 1) * ROW_STEP))
  row.bg = row:CreateTexture(nil, "BACKGROUND")
  row.bg:SetAllPoints()
  SetColor(row.bg, ROW_COLOR)
  row.focusBg = NewArt(row, "BACKGROUND", 1, ART.ROW_FOCUS, FOCUS_COLOR)
  row.focusBg:SetAllPoints()
  row.name = row:CreateFontString(nil, "ARTWORK", "GameFontNormal")
  row.name:SetPoint("TOPLEFT", row, "TOPLEFT", LABEL_X, -5)
  row.name:SetWidth(DIAMOND_X[1] - LABEL_X - 6)
  row.name:SetJustifyH("LEFT")
  row.name:SetWordWrap(false)
  row.glyphs = NewGlyphs(row, bar)
  row.slots = {}
  for d, diamond in ipairs(Layout.DIAMONDS) do
    for pos, spot in ipairs(diamond.slots) do
      local id = Layout.BARS[bar].first + diamond.offset + pos - 1
      row.slots[id] = NewSlot(row, id, diamond.shape, DIAMOND_X[d] + spot.x * PX, spot.y * PY, widget)
      widget.slots[id] = row.slots[id]
    end
  end
  return row
end

local function NewTab(widget, page)
  local tab = CreateFrame("Button", nil, widget)
  tab:SetSize(TAB_SIZE, TAB_SIZE)
  tab:SetPoint("TOPRIGHT", widget, "TOPRIGHT", -((Layout.PAGES - page) * (TAB_SIZE + TAB_GAP)) - 4, -1)
  tab:RegisterForClicks("LeftButtonUp")
  tab.page = page
  tab.art = tab:CreateTexture(nil, "BACKGROUND")
  tab.art:SetAllPoints()
  tab.text = tab:CreateFontString(nil, "ARTWORK", "GameFontNormal")
  tab.text:SetPoint("CENTER")
  tab.text:SetText(tostring(page))
  tab.text:Hide()
  local hover = tab:CreateTexture(nil, "HIGHLIGHT")
  hover:SetAllPoints()
  SetColor(hover, HOVER_COLOR)
  tab:SetScript("OnClick", function()
    local callbacks = widget.callbacks
    if type(callbacks) == "table" and type(callbacks.onTabClick) == "function" then
      callbacks.onTabClick(page)
    end
  end)
  return tab
end

--- The picker widget under `parent` (hidden; the caller anchors and shows it). `callbacks`:
--  `onSlotClick(page, id)` (every slot, locked ones too) and `onTabClick(page)`.
function RingBarPicker.New(parent, callbacks)
  local widget = CreateFrame("Frame", nil, parent)
  widget:SetSize(WIDTH, HEIGHT)
  widget.callbacks = callbacks
  widget.page = 1
  widget.slots, widget.rows, widget.tabs = {}, {}, {}
  widget.title = widget:CreateFontString(nil, "ARTWORK", "GameFontNormal")
  widget.title:SetPoint("TOPLEFT", widget, "TOPLEFT", 4, -4)
  for page = 1, Layout.PAGES do widget.tabs[page] = NewTab(widget, page) end
  for bar = 1, Layout.NUM_BARS do widget.rows[bar] = NewRow(widget, bar) end
  widget.info = widget:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
  widget.info:SetPoint("BOTTOMLEFT", widget, "BOTTOMLEFT", 4, 3)
  widget.info:SetWidth(WIDTH - 8)
  widget.info:SetJustifyH("LEFT")
  widget.info:SetMaxLines(1)
  widget:Hide()
  return widget
end

---------------------------------------------------------------------------------------------------
-- Drawing

local function ClampPage(page)
  if type(page) == "number" and page == floor(page) and page >= 1 and page <= Layout.PAGES then return page end
  return 1
end

local function DrawTab(tab, selected)
  local atlas = ART.PAGE_PREFIX .. tab.page .. "-" .. (selected and "selected" or "normal")
  if ControllerUI.HasAtlas(atlas) then
    tab.art:SetAtlas(atlas)
    tab.text:Hide()
  else
    SetColor(tab.art, selected and TAB_SELECTED_COLOR or TAB_COLOR)
    tab.text:Show()
  end
end

-- What a slot holds as drawn: the view's info, or for a missing entry an empty bindable slot or the
-- locked look of a reserved one.
local function SlotView(info, id)
  if type(info) == "table" then return info end
  if Layout.IsBindableID(id) then return { empty = true } end
  return { locked = true, lockedName = Layout.LockedName(id, _G) }
end

local function DrawLocked(button)
  button.icon:Hide()
  Toggle(button.bg, not button.special or button.special.unavailable)
  button.bg:SetDesaturated(true)
  Toggle(button.special, true)
  Toggle(button.lock, true)
end

local function DrawHeld(button, info)
  Toggle(button.special, false)
  Toggle(button.lock, false)
  button.bg:SetDesaturated(false)
  if info.empty then
    button.icon:Hide()
    Toggle(button.bg, true)
    return
  end
  Toggle(button.bg, false)
  button.icon:SetTexture(info.icon or QUESTION_MARK_ICON) -- may be secret: passed on, never compared
  button.icon:Show()
end

local function DrawSlot(button, info, focused)
  local locked = info.locked == true
  if locked then DrawLocked(button) else DrawHeld(button, info) end
  Toggle(button.glow, not locked and info.isThisRing == true)
  Toggle(button.halo, focused)
  Toggle(button.select, focused)
  Toggle(button.shadow, true)
end

local function DrawGlyphs(row)
  for _, glyph in ipairs(row.glyphs) do ControllerUI.SetIconLook(glyph, true) end
end

local function InfoText(page, focus, info)
  if not focus then return "" end
  local name = info.locked and info.lockedName or info.name
  return Layout.InfoLine(page, focus, RingBarPicker.EscapeName(name), _G) or ""
end

--- Draws the widget. `view = { ringID, page, focus, slots = { [id] = RingBarActions.SlotInfo }, gamepad }`.
--  The focus art shows only in gamepad style (`view.gamepad`); the info line follows `focus` either way.
function RingBarPicker.Draw(widget, view)
  if type(widget) ~= "table" or type(view) ~= "table" then return end
  local page = ClampPage(view.page)
  widget.page = page
  widget.title:SetText(Layout.TitleText(view.ringID))
  for number, tab in ipairs(widget.tabs) do DrawTab(tab, number == page) end
  local slots = type(view.slots) == "table" and view.slots or {}
  local focus = type(view.focus) == "number" and widget.slots[view.focus] and view.focus or nil
  local focusBar = focus and Layout.Describe(focus).bar
  for bar, row in ipairs(widget.rows) do
    row.name:SetText(Layout.BarName(bar, _G))
    Toggle(row.focusBg, view.gamepad == true and focusBar == bar)
    DrawGlyphs(row)
    for id, button in pairs(row.slots) do
      DrawSlot(button, SlotView(slots[id], id), view.gamepad == true and focus == id)
    end
  end
  widget.info:SetText(InfoText(page, focus, focus and SlotView(slots[focus], focus) or {}))
end
