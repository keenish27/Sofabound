-- ChoiceBox (spec 023): a shared choice control for Sofabound's own windows. A back arrow, the value
-- in a box, a next arrow and a pop-up list, in the look of Blizzard's stepper control. Pure logic (no
-- WoW API) plus a small widget. Each window makes its own with ChoiceBox.New, and all of a control's
-- state is on that object, so controls share nothing.
--
-- Rules for this module:
--   * Plain, unnamed, unprotected frames, made by New. The window calls it out of combat, when the
--     window is made. No Blizzard template or mixin is used, and no Blizzard menu code.
--   * No key, gamepad or stick handlers, bindings, smart navigation, secure code or events. The window
--     handles its own keys, focus, footer, modes and combat. It tells the control when to open or
--     close the list and when to move the highlight.
--   * It never saves anything, plays no sound and knows nothing about the window's data. Clicks only
--     call the window's callbacks. The shown value changes only in SetValue, so a refused request
--     can't show a wrong value. The window decides whether a click also closes the list.
--   * It's never a drop target: no frame here has a drag script.
--   * Values can be anything except nil. The choices are copied, so changing the window's table later
--     changes nothing here until SetChoices.
--   * It's not for use in combat, or in Blizzard's windows (that needs an in-game test first).
--
-- The box takes mouse clicks only if the window passes onBoxClick. Without it, the box is a plain
-- frame with the mouse off.
--
-- A disabled button gets no click, and whether it gets other mouse scripts hasn't been tested in
-- game. So with onBlockedStep, each arrow has a cover: our own enabled, invisible button, shown over
-- a disabled arrow only while the list is open. Clicking it calls onBlockedStep. It's hidden at all
-- other times, so a disabled arrow then does nothing. Without onBlockedStep, there are no covers.
--
-- The list starts hidden. It opens only through Open, and closes through Close or Reset, or when it
-- stops being visible because a parent is hidden. It's LIST_LEVEL_OFFSET frame levels above its
-- parent, and takes the mouse over its whole area, so clicks can't reach what it covers. No frame
-- catches clicks outside it. It opens below the box, or above it if it would go past the bottom of the
-- window's `bounds` frame. GetRect gives a position in the frame's own scale, so `bounds` must have
-- the same scale as the control (normally it's the window the control is in). If either position isn't
-- known yet or is a secret value, the list opens below. The list is placed before it counts as open,
-- so an error while placing it leaves it closed.
--
-- Art (Blizzard UI export, BlizzardInterfaceCode/Interface/AddOns/):
--   * Arrow atlases "common-dropdown-icon-back" / "-next" and their "-disabled" versions:
--     Blizzard_SharedXML/Mainline/SharedUIPanelTemplates.xml:1519-1531.
--   * Arrow and box backgrounds "common-dropdown-c-button" and "-disabled": Blizzard_Menu/
--     MenuTemplates.lua:1228 and :1232 (the arrow button's states), MenuTemplates.xml:20 (the
--     dropdown's Background, which overhangs the control by 7 pixels on each side). An arrow button is
--     26 x 25 (MenuTemplates.xml:57), the box's text is the normal gold font (MenuTemplates.xml:33).
--   * Arrow states: an enabled arrow's background is "common-dropdown-c-button-hover-2" while the mouse
--     is over it, "-pressed-2" while held, and "-pressedhover-2" for both (MenuTemplates.lua:1222-1232);
--     its icon moves 2 right and 1 down while held (MenuTemplates.lua:1215-1216; the mixin's own
--     ButtonStateBehavior.lua:41-60 only adds offsets, Sofabound sets the position outright). A
--     disabled arrow has neither state (ButtonStateBehavior.lua:30-47 act only when enabled). The
--     mouse scripts are Sofabound's own.
--   * Box states, only for a box that takes clicks: "common-dropdown-c-button-pressedhover-1",
--     "-hover-1" and "-pressed-1" in the same order, then "-open" while the list is open
--     (MenuTemplates.lua:1077-1093). Its text moves like an arrow's icon (MenuTemplates.lua:1068-1069).
--     Blizzard's small arrow under a hovered box isn't copied, because the list can open above.
--   * List background "common-dropdown-c-bg", reaching 17 past the sides, 12 past the top and 22 past
--     the bottom. Inside, the rows start 3 from the sides, 6 from the top and 7 from the bottom
--     (MenuTemplates.lua:1188-1209). It touches the box, with their left edges lined up
--     (DropdownButton.xml:6-9, the menu's anchor).
--   * List rows: every row has "common-dropdown-tickradial", 3 left of the row's left edge. The current
--     value also has "common-dropdown-icon-radialtick-yellow" at the same top left corner, one
--     sublevel up. The text starts 1 after the mark (Mainline/MenuVariants.lua:26-41,
--     MenuTemplates.lua:351-367). Its font is GameFontHighlight, on one line and left aligned
--     (Compositor.lua:66-75). It's 20 high, and Sofabound makes each row that high. There's no space
--     between rows (Menu.lua:314-316, :1529-1532).
--   * The highlight is the atlas the window passes in, drawn ADD, or a flat gold if it's missing. The
--     mouse-over look is a faint white HIGHLIGHT texture, and it doesn't move the highlight.
--   * Every atlas is checked with ControllerUI.HasAtlas when the control is made. If one of the nine
--     box and arrow atlases is missing, the box and both arrows are flat: dark boxes, with "<" and ">"
--     text that is dimmed on the arrow that can't step. If only one of the four box state atlases is
--     missing, the box always looks normal and nothing is flat. If one of the three list atlases is
--     missing, only the list is flat: a dark box, with a small square in each row that is gold for the
--     current value and grey for the others. Never an error.
local _, ns = ...

local ipairs, setmetatable, type = ipairs, setmetatable, type
local CreateFrame = CreateFrame
-- issecretvalue is read at call time.

local ControllerUI = ns.ControllerUI

local ChoiceBox = {}
ns.ChoiceBox = ChoiceBox

local ARROW_BACK, ARROW_BACK_DISABLED = "common-dropdown-icon-back", "common-dropdown-icon-back-disabled"
local ARROW_NEXT, ARROW_NEXT_DISABLED = "common-dropdown-icon-next", "common-dropdown-icon-next-disabled"
local BOX_ATLAS, BOX_DISABLED_ATLAS = "common-dropdown-c-button", "common-dropdown-c-button-disabled"
-- An enabled arrow's background while the mouse is over it, held down on it, or both.
local HOVER_ATLAS = "common-dropdown-c-button-hover-2"
local PRESSED_ATLAS = "common-dropdown-c-button-pressed-2"
local PRESSED_HOVER_ATLAS = "common-dropdown-c-button-pressedhover-2"
-- The same for a clickable box, and its look while the list is open.
local BOX_HOVER_ATLAS = "common-dropdown-c-button-hover-1"
local BOX_PRESSED_ATLAS = "common-dropdown-c-button-pressed-1"
local BOX_PRESSED_HOVER_ATLAS = "common-dropdown-c-button-pressedhover-1"
local BOX_OPEN_ATLAS = "common-dropdown-c-button-open"
local LIST_ATLAS = "common-dropdown-c-bg"
local MARK_ATLAS, TICK_ATLAS = "common-dropdown-tickradial", "common-dropdown-icon-radialtick-yellow"
ChoiceBox.BOX_ATLASES = {
  ARROW_BACK, ARROW_BACK_DISABLED, ARROW_NEXT, ARROW_NEXT_DISABLED, BOX_ATLAS, BOX_DISABLED_ATLAS,
  HOVER_ATLAS, PRESSED_ATLAS, PRESSED_HOVER_ATLAS,
}
ChoiceBox.BOX_STATE_ATLASES = {
  BOX_HOVER_ATLAS, BOX_PRESSED_ATLAS, BOX_PRESSED_HOVER_ATLAS, BOX_OPEN_ATLAS,
}
ChoiceBox.LIST_ATLASES = { LIST_ATLAS, MARK_ATLAS, TICK_ATLAS }

-- While held down, an arrow's icon or a clickable box's text sits this far right and down from the center.
local PRESS_X, PRESS_Y = 2, -1

-- Layout (pixels). The box is as wide as Blizzard's settings dropdown (220, Blizzard_Settings_Shared/
-- Blizzard_SettingControls.lua:839), with its stepper gaps: 4 to the next arrow and 5 to the back arrow
-- (SharedUIPanelTemplates.lua:1367, :1371). That leaves 194 pixels for the text. The list is as wide
-- as the box.
local BOX_W, BOX_H = 220, 26
local ARROW_W, ARROW_H = 26, 25
local NEXT_GAP, BACK_GAP = 4, 5
local TEXT_PAD = 13
local LIST_ROW_H = 20
local LIST_SIDE, LIST_TOP, LIST_BOTTOM = 3, 6, 7
ChoiceBox.BOX_W, ChoiceBox.BOX_H = BOX_W, BOX_H
ChoiceBox.TEXT_WIDTH = BOX_W - 2 * TEXT_PAD
ChoiceBox.LIST_ROW_H = LIST_ROW_H
-- How many frame levels the list is above its parent, so it draws above the window's other controls
-- and their children. The window's own panels that go over everything aren't open with the list.
ChoiceBox.LIST_LEVEL_OFFSET = 20

local FLAT_BOX_COLOR = { 0, 0, 0, 0.5 }
local FLAT_LIST_COLOR = { 0.05, 0.05, 0.07, 1 } -- solid, so what it covers doesn't show through
local FLAT_MARK_COLOR = { 0.5, 0.5, 0.5, 0.5 }
local FLAT_TICK_COLOR = { 1, 0.82, 0, 1 }
local FLAT_MARK_SIZE, FLAT_MARK_GAP = 8, 6
local HIGHLIGHT_COLOR = { 1, 0.82, 0, 0.35 }
local HOVER_COLOR = { 1, 1, 1, 0.08 }
local DISABLED_ALPHA = 0.4

---------------------------------------------------------------------------
-- Pure logic. `choices` is an array of { value =, text = } in the order shown.
---------------------------------------------------------------------------
--- The position of `value` in `choices`, or nil.
function ChoiceBox.IndexOf(choices, value)
  for i, choice in ipairs(choices) do
    if choice.value == value then return i end
  end
  return nil
end

--- The position one step (-1 or 1) from `index` in a list of `count`, or nil if there's no move: past
--  either end (it never wraps), no position, or any other step.
function ChoiceBox.StepIndex(count, index, step)
  if not index or (step ~= 1 and step ~= -1) then return nil end
  local target = index + step
  if target < 1 or target > count then return nil end
  return target
end

--- The value one step from `value`, or nil if it can't step that way.
function ChoiceBox.StepValue(choices, value, step)
  local target = ChoiceBox.StepIndex(#choices, ChoiceBox.IndexOf(choices, value), step)
  if not target then return nil end
  return choices[target].value
end

function ChoiceBox.CanStep(choices, value, step)
  return ChoiceBox.StepValue(choices, value, step) ~= nil
end

--- Where the highlight starts when the list opens: on the current value, else the first choice. Nil
--  with no choices.
function ChoiceBox.StartHighlight(choices, value)
  return ChoiceBox.IndexOf(choices, value) or (#choices > 0 and 1 or nil)
end

--- How tall the list is with `count` choices.
function ChoiceBox.ListHeight(count)
  return LIST_TOP + count * LIST_ROW_H + LIST_BOTTOM
end

--- "below", or "above" if a list that tall under the box would go past the bottom of the bounds. The
--  positions are the two bottom edges. If either isn't a number, it's "below".
function ChoiceBox.ListSide(boxBottom, boundsBottom, listHeight)
  if type(boxBottom) ~= "number" or type(boundsBottom) ~= "number" then return "below" end
  return boxBottom - listHeight < boundsBottom and "above" or "below"
end

--- The background atlas of an arrow: disabled, else pressed and hovered, hovered, pressed, or normal.
--  The one place that chooses it (the mouse scripts and redraws both go through ApplyArrow).
function ChoiceBox.ArrowBackground(enabled, over, down)
  if not enabled then return BOX_DISABLED_ATLAS end
  if down and over then return PRESSED_HOVER_ATLAS end
  if over then return HOVER_ATLAS end
  if down then return PRESSED_ATLAS end
  return BOX_ATLAS
end

--- The background atlas of a clickable box: pressed and hovered, hovered, pressed, list open, or normal.
function ChoiceBox.BoxBackground(over, down, open)
  if down and over then return BOX_PRESSED_HOVER_ATLAS end
  if over then return BOX_HOVER_ATLAS end
  if down then return BOX_PRESSED_ATLAS end
  return open and BOX_OPEN_ATLAS or BOX_ATLAS
end

local function CopyChoices(choices)
  local copy = {}
  for i, choice in ipairs(choices) do copy[i] = { value = choice.value, text = choice.text } end
  return copy
end

---------------------------------------------------------------------------
-- Drawing
---------------------------------------------------------------------------
local Control = {}
Control.__index = Control

local function SetColor(texture, color)
  texture:SetColorTexture(color[1], color[2], color[3], color[4])
end

local function AllKnown(atlases)
  for _, atlas in ipairs(atlases) do
    if not ControllerUI.HasAtlas(atlas) then return false end
  end
  return true
end

--- Draws an arrow from its enabled, hovered and held state. A disabled arrow has neither: both are
--  cleared first, so a step that ends mid-press leaves nothing behind. The icon's position is set
--  outright (never moved by an offset), so it can't drift.
local function ApplyArrow(control, button)
  local enabled = button:IsEnabled() and true or false
  if not enabled then button.over, button.down = nil, nil end
  if control.flat then
    button.label:SetAlpha(enabled and 1 or DISABLED_ALPHA)
    return
  end
  button.bg:SetAtlas(ChoiceBox.ArrowBackground(enabled, button.over, button.down), true)
  button.icon:SetAtlas(enabled and button.normalAtlas or button.disabledAtlas, true)
  button.icon:ClearAllPoints()
  if button.down then
    button.icon:SetPoint("CENTER", button, "CENTER", PRESS_X, PRESS_Y)
  else
    button.icon:SetPoint("CENTER", button, "CENTER", 0, 0)
  end
end

--- Draws a box with states (see the top of this file) from its hover, its press and the list. Does
--  nothing for any other box.
local function ApplyBox(control, box)
  if not control.boxStates then return end
  box.bg:SetAtlas(ChoiceBox.BoxBackground(box.over, box.down, control.open))
  box.text:ClearAllPoints()
  box.text:SetPoint("CENTER", box, "CENTER", box.down and PRESS_X or 0, box.down and PRESS_Y or 0)
end

--- Forgets hover and press and redraws with `apply` (ApplyArrow or ApplyBox). For when the arrow or
--  box is hidden, or the mouse left in a way we can't see.
local function ClearLook(control, button, apply)
  button.over, button.down = nil, nil
  apply(control, button)
end

--- Enables the arrow only if it can step, and redraws it. A hovered or held arrow keeps that look.
--  Its cover, if it has one, shows only while it's disabled and the list is open.
local function DrawArrow(control, button)
  local enabled = ChoiceBox.CanStep(control.choices, control.value, button.step)
  button:SetEnabled(enabled)
  ApplyArrow(control, button)
  if button.cover then button.cover:SetShown(control.open and not enabled) end
end

--- Redraws everything from the control's choices, value, highlight and whether the list is open.
local function Draw(control)
  local current = ChoiceBox.IndexOf(control.choices, control.value)
  control.box.text:SetText(current and control.choices[current].text or "")
  ApplyBox(control, control.box)
  DrawArrow(control, control.back)
  DrawArrow(control, control.next)
  for i, row in ipairs(control.list.rows) do
    row.text:SetText(control.choices[i].text)
    row.tick:SetShown(i == current)
    row.highlight:SetShown(control.open and i == control.highlight)
  end
end

---------------------------------------------------------------------------
-- Frames (made by New)
---------------------------------------------------------------------------
--- Our own hover and press looks, redrawn with `apply` (Blizzard's mixin isn't used).
local function AddMouseLook(control, button, apply)
  local function MouseEvent(field, value)
    return function()
      if not button:IsEnabled() then return end
      button[field] = value
      apply(control, button)
    end
  end
  button:SetScript("OnEnter", MouseEvent("over", true))
  button:SetScript("OnLeave", MouseEvent("over", nil))
  button:SetScript("OnMouseDown", MouseEvent("down", true))
  button:SetScript("OnMouseUp", MouseEvent("down", nil))
  button:SetScript("OnHide", function() ClearLook(control, button, apply) end)
end

local function NewBox(control)
  local onClick = control.onBoxClick
  local frameType = onClick and "Button" or "Frame"
  local box = CreateFrame(frameType, nil, control.parent)
  box:SetSize(BOX_W, BOX_H)
  box:EnableMouse(onClick ~= nil)
  if onClick then box:SetScript("OnClick", function() onClick() end) end
  box.bg = box:CreateTexture(nil, "BACKGROUND")
  if control.flat then
    box.bg:SetAllPoints()
    SetColor(box.bg, FLAT_BOX_COLOR)
  else
    box.bg:SetAtlas(BOX_ATLAS)
    box.bg:SetPoint("TOPLEFT", box, "TOPLEFT", -7, 7)
    box.bg:SetPoint("BOTTOMRIGHT", box, "BOTTOMRIGHT", 7, -7)
  end
  box.text = box:CreateFontString(nil, "OVERLAY", "GameFontNormal")
  box.text:SetPoint("CENTER", box, "CENTER", 0, 0)
  box.text:SetWidth(ChoiceBox.TEXT_WIDTH)
  box.text:SetMaxLines(1)
  box.text:SetJustifyH("CENTER")
  if control.boxStates then AddMouseLook(control, box, ApplyBox) end
  return box
end

--- An arrow's cover (see the top of this file), hidden.
local function NewCover(control, button)
  local cover = CreateFrame("Button", nil, control.parent)
  cover:SetAllPoints(button)
  cover:SetFrameLevel(button:GetFrameLevel() + 1)
  cover:EnableMouse(true)
  cover:SetScript("OnClick", function() control.onBlockedStep(button.step) end)
  cover:Hide()
  return cover
end

local function NewArrow(control, step)
  local button = CreateFrame("Button", nil, control.parent)
  button:SetSize(ARROW_W, ARROW_H)
  button.step = step
  button.bg = button:CreateTexture(nil, "BACKGROUND")
  if control.flat then
    button.label = button:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    button.label:SetPoint("CENTER", button, "CENTER", 0, 0)
    button.label:SetText(step < 0 and "<" or ">")
    button.bg:SetAllPoints()
    SetColor(button.bg, FLAT_BOX_COLOR)
  else
    button.normalAtlas = step < 0 and ARROW_BACK or ARROW_NEXT
    button.disabledAtlas = step < 0 and ARROW_BACK_DISABLED or ARROW_NEXT_DISABLED
    button.bg:SetPoint("CENTER", button, "CENTER", 0, 0)
    button.icon = button:CreateTexture(nil, "OVERLAY")
    button.icon:SetPoint("CENTER", button, "CENTER", 0, 0)
  end
  button:SetScript("OnClick", function()
    local value = ChoiceBox.StepValue(control.choices, control.value, step)
    if value ~= nil and control.onStep then control.onStep(step, value) end
  end)
  AddMouseLook(control, button, ApplyArrow)
  if control.onBlockedStep then button.cover = NewCover(control, button) end
  return button
end

--- The mark every row has, and the tick only the current value shows. Returns the gap to the text.
local function NewMark(row, flat)
  row.mark = row:CreateTexture(nil, "ARTWORK")
  row.tick = row:CreateTexture(nil, "ARTWORK", nil, 1)
  row.tick:SetPoint("TOPLEFT", row.mark, "TOPLEFT", 0, 0)
  if flat then
    row.mark:SetPoint("LEFT", row, "LEFT", FLAT_MARK_GAP, 0)
    row.mark:SetSize(FLAT_MARK_SIZE, FLAT_MARK_SIZE)
    row.tick:SetSize(FLAT_MARK_SIZE, FLAT_MARK_SIZE)
    SetColor(row.mark, FLAT_MARK_COLOR)
    SetColor(row.tick, FLAT_TICK_COLOR)
    return FLAT_MARK_GAP
  end
  row.mark:SetPoint("LEFT", row, "LEFT", -3, 0)
  row.mark:SetAtlas(MARK_ATLAS, true)
  row.tick:SetAtlas(TICK_ATLAS, true)
  return 1
end

local function NewListRow(control, list, i)
  local row = CreateFrame("Button", nil, list)
  row:SetSize(BOX_W - 2 * LIST_SIDE, LIST_ROW_H)
  row:SetPoint("TOPLEFT", list, "TOPLEFT", LIST_SIDE, -LIST_TOP - (i - 1) * LIST_ROW_H)
  row:EnableMouse(true)
  local gap = NewMark(row, control.listFlat)
  row.text = row:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
  row.text:SetPoint("LEFT", row.mark, "RIGHT", gap, 0)
  row.text:SetPoint("RIGHT", row, "RIGHT", 0, 0)
  row.text:SetMaxLines(1)
  row.text:SetJustifyH("LEFT")
  row.hover = row:CreateTexture(nil, "HIGHLIGHT")
  row.hover:SetAllPoints()
  SetColor(row.hover, HOVER_COLOR)
  row.highlight = row:CreateTexture(nil, "OVERLAY")
  row.highlight:SetAllPoints()
  row.highlight:SetBlendMode("ADD")
  if control.highlightAtlas and ControllerUI.HasAtlas(control.highlightAtlas) then
    row.highlight:SetAtlas(control.highlightAtlas)
  else
    SetColor(row.highlight, HIGHLIGHT_COLOR)
  end
  row:SetScript("OnClick", function()
    if control.open and control.onChoose then control.onChoose(control.choices[i].value) end
  end)
  return row
end

local function NewList(control)
  local list = CreateFrame("Frame", nil, control.parent)
  list:Hide()
  -- Set before its rows exist, so they are made above it (parent + 1).
  list:SetFrameLevel(control.parent:GetFrameLevel() + ChoiceBox.LIST_LEVEL_OFFSET)
  list:SetSize(BOX_W, ChoiceBox.ListHeight(#control.choices))
  list:EnableMouse(true)
  list.bg = list:CreateTexture(nil, "BACKGROUND")
  if control.listFlat then
    list.bg:SetAllPoints()
    SetColor(list.bg, FLAT_LIST_COLOR)
  else
    list.bg:SetAtlas(LIST_ATLAS)
    list.bg:SetPoint("TOPLEFT", list, "TOPLEFT", -17, 12)
    list.bg:SetPoint("BOTTOMRIGHT", list, "BOTTOMRIGHT", 17, -22)
  end
  list.rows = {}
  for i = 1, #control.choices do list.rows[i] = NewListRow(control, list, i) end
  list:SetScript("OnHide", function() control:Close() end)
  return list
end

--- The frame's bottom edge, or nil if it's not known or is a secret value.
local function BottomOf(frame)
  local _, bottom = frame:GetRect()
  local isSecret = issecretvalue
  if type(isSecret) == "function" and isSecret(bottom) then return nil end
  return bottom
end

--- Puts the list under or over the box, from where the box and the bounds are now.
local function PlaceList(control)
  local list, box, bounds = control.list, control.box, control.bounds
  local boxBottom, boundsBottom = BottomOf(box), bounds and BottomOf(bounds)
  list:ClearAllPoints()
  if ChoiceBox.ListSide(boxBottom, boundsBottom, ChoiceBox.ListHeight(#control.choices)) == "above" then
    list:SetPoint("BOTTOMLEFT", box, "TOPLEFT", 0, 0)
  else
    list:SetPoint("TOPLEFT", box, "BOTTOMLEFT", 0, 0)
  end
end

--- Makes a control in `parent`, the window's own frame for it, against its right edge and centered
--  vertically. The window places, shows and hides `parent` (and calls Reset when it hides it). The
--  control is 281 wide and BOX_H high. Call it out of combat. opts:
--    choices         array of { value =, text = }, in order. The number of choices can't change later.
--    value           the current value.
--    bounds          the frame whose bottom edge the list must not go past (see the top of this file).
--                    Without it, the list always opens below.
--    highlightAtlas  the art of the list's highlighted row (optional; flat gold without it).
--    onStep(step, value)   an arrow that can step was clicked: -1 or 1, and the value that way.
--    onChoose(value)       a list row was clicked (also the current value's).
--    onBoxClick()          the box was clicked. Optional: without it, the box takes no mouse.
--    onBlockedStep(step)   a disabled arrow was clicked while the list was open. Optional.
--  For drawing around it and for tests, the control has .box, .back, .next, .list, .flat (box and
--  arrows), .boxStates and .listFlat. Only its methods may change them.
function ChoiceBox.New(parent, opts)
  local control = setmetatable({
    parent = parent, choices = CopyChoices(opts.choices), value = opts.value, bounds = opts.bounds,
    highlightAtlas = opts.highlightAtlas, onStep = opts.onStep, onChoose = opts.onChoose,
    onBoxClick = opts.onBoxClick, onBlockedStep = opts.onBlockedStep, open = false,
    flat = not AllKnown(ChoiceBox.BOX_ATLASES), listFlat = not AllKnown(ChoiceBox.LIST_ATLASES),
  }, Control)
  -- Checked apart from the others, so a missing state never makes the box and arrows flat.
  control.boxStates = control.onBoxClick ~= nil and not control.flat and AllKnown(ChoiceBox.BOX_STATE_ATLASES)
  control.next = NewArrow(control, 1)
  control.next:SetPoint("RIGHT", parent, "RIGHT", 0, 0)
  control.box = NewBox(control)
  control.box:SetPoint("RIGHT", control.next, "LEFT", -NEXT_GAP, 0)
  control.back = NewArrow(control, -1)
  control.back:SetPoint("RIGHT", control.box, "LEFT", -BACK_GAP, 0)
  control.list = NewList(control)
  Draw(control)
  return control
end

---------------------------------------------------------------------------
-- What the window calls
---------------------------------------------------------------------------
--- Sets the shown value. One that isn't in the choices shows no text and can't step. With the list
--  open, the mark moves and the highlight stays.
function Control:SetValue(value)
  self.value = value
  Draw(self)
end

--- Replaces the choices, for example to change their text. The highlight stays on its value if that's
--  still a choice. Returns false and changes nothing if the number of choices is different (new rows
--  would need new frames).
function Control:SetChoices(choices)
  if #choices ~= #self.choices then return false end
  local highlighted = self:GetHighlighted()
  self.choices = CopyChoices(choices)
  if self.open then
    self.highlight = ChoiceBox.IndexOf(self.choices, highlighted)
      or ChoiceBox.StartHighlight(self.choices, self.value)
  end
  Draw(self)
  return true
end

--- Opens the list with the highlight on the current value. Does nothing if it's open already. Returns
--  whether it's open: it stays closed when the control isn't visible or has no choices.
function Control:Open()
  if self.open then return true end
  if #self.choices == 0 or not self.parent:IsVisible() then return false end
  PlaceList(self) -- first: an error here must not leave a hidden list that counts as open
  self.open = true
  self.highlight = ChoiceBox.StartHighlight(self.choices, self.value)
  Draw(self)
  self.list:Show()
  return true
end

--- Closes the list. Changes no value and calls nothing.
function Control:Close()
  if not self.open then return end
  self.open, self.highlight = false, nil
  self.list:Hide() -- its OnHide calls this again, which does nothing: the list is already closed
  Draw(self)
end

function Control:IsOpen() return self.open end

--- Moves the open list's highlight up (-1) or down (1), with no wrap. Returns whether it moved.
function Control:MoveHighlight(step)
  local target = self.open and ChoiceBox.StepIndex(#self.choices, self.highlight, step)
  if not target then return false end
  self.highlight = target
  Draw(self)
  return true
end

--- The highlighted value while the list is open, else nil.
function Control:GetHighlighted()
  if not self.open then return nil end
  return self.choices[self.highlight].value
end

--- For when the window hides the control: closes the list and forgets the box's and arrows' hover and
--  press, whether or not the client runs the frames' OnHide. The value and choices stay.
function Control:Reset()
  self:Close()
  ClearLook(self, self.back, ApplyArrow)
  ClearLook(self, self.next, ApplyArrow)
  ClearLook(self, self.box, ApplyBox)
end
