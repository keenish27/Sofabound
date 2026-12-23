-- ChoiceBox (spec 023): a shared choice control for Sofabound's own windows. A back arrow, the value
-- in a box, a next arrow and a pop-up list, in the look of Blizzard's stepper control. Pure logic (no
-- WoW API) plus a small widget. Each window makes its own with ChoiceBox.New, and all of a control's
-- state is on that object, so controls share nothing.
--
-- Rules for this module:
--   * Plain, unnamed, unprotected frames, made by New. The window calls it out of combat, when the
--     window is made. No Blizzard template or mixin is used, and no Blizzard menu code.
--   * No key, gamepad, stick or update handlers, bindings, smart navigation, secure code or events.
--     The window handles its own keys, focus, footer, modes and combat. It tells the control when to
--     open or close the list and when to move the highlight.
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
-- known yet or is a secret value, the list opens below. The list is placed, and its outline colored,
-- before it counts as open. An error in either, or in drawing it open, leaves it closed.
--
-- The list has two looks (spec 024). With the controller look, the pointer and the outline show, the
-- highlighted row has the gray band, and the mouse adds a faint texture to the row it's over. Without
-- it, there's no pointer, outline or faint texture, and only the hovered row has the band. The
-- highlight still works, but doesn't show. `showFocus`, from the window, says which look to use. It's
-- called every time the open list is drawn, and its answer is never saved. A closed list has neither
-- look and doesn't call it, so an error in it can't stop the list from closing.
--
-- Each control has at most one hovered row. A row's OnEnter makes it the hovered one, also while the
-- list is being shown, and its OnLeave only clears itself, so the two can come in either order. They
-- only redraw the list's looks, and never change the highlight. A closed list ignores OnEnter, and
-- closing forgets the hovered row, whether or not the client runs OnLeave or OnHide.
--
-- The pointer is the selection arrow (not the back and next arrows). The list has one, and a window can
-- make its own with NewPointer, place it, and show or hide it with ShowPointer. The pointer and the
-- list's outline take no mouse. The pointer's movement plays only while it's visible. OnShow starts it
-- and OnHide stops it, and ShowPointer does both itself, whether or not the client runs those scripts.
--
-- Opening the list reads one of the player's settings, the outline's color. Nothing here changes a
-- setting or listens for changes, so a new color shows the next time it opens. The outline is always
-- drawn solid, whatever the opacity setting: in game, Blizzard's open menu shows its outline solid even
-- with that setting at 0.5 (024 F1).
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
--   * List rows, as in Blizzard's Settings list (no radio marks; Blizzard_Settings_Shared/
--     Blizzard_Settings.lua:498): the text is GameFontNormal, 14 from the row's left, 20 high, on one
--     line and left aligned (MenuTemplates.lua:399-407). Sofabound makes each row that high and fills
--     its width. There's no space between rows (Menu.lua:314-316, :1529-1532). The current value's
--     text is NORMAL_FONT_COLOR, even on the row with the band. Other text is HIGHLIGHT_FONT_COLOR on
--     that row, else VERY_LIGHT_GRAY_COLOR (MenuTemplates.lua:488-542).
--   * The band: "common-dropdown-customize-mouseover" at 0.15, under the text (Blizzard_SharedXML/
--     Mainline/SharedUIPanelTemplates.xml:1500, MenuTemplates.lua:489). NewBand is the only place that
--     makes it, and windows can use it for their own rows. With the controller look it's on the
--     highlighted row, else on the hovered one, as Blizzard's is (MenuTemplates.lua:488-517).
--     The faint mouse-over texture is Sofabound's own: white, in the HIGHLIGHT layer, and shown only
--     with the controller look. Otherwise it's hidden, so it isn't added to the band.
--   * Outline (only with the controller look, like the list's pointer):
--     "gamepad-menuproxy-focus-prototype" at scale 0.5, reaching 18 past the list's left, 13 past the
--     top, 17 past the right and 7 past the bottom, above the rows (Blizzard_SharedXMLBase/
--     FocusEffects.lua:13 and FocusEffectTemplates.xml:11-20, Blizzard_Menu/Camelot/Menu.xml:23). Its
--     color setting is 1 for gold, 2 for black or 3 for blue (FocusEffects.lua:68-84). It's always solid:
--     Blizzard sets its opacity only when that setting changes (:86-89), and in game its open menu
--     showed the outline solid with the setting at 0.5 (024 F1).
--   * Pointer: POINTER_ATLAS tinted with GAMEPAD_SMARTNAV_CURSOR_COLOR, at its own size and scale 0.8.
--     It moves 4 right and back, 1 second each way, for as long as it's visible
--     (Blizzard_GamepadSmartNavigation/SmartNavigation.xml:17-40). Blizzard's 32-wide cursor has its right edge 10
--     inside the row's left edge, and the art starts at the cursor's left edge, so the art starts 22
--     left of the row (:59-71, SmartNavigation.lua:772-806). These rows don't change that offset.
--   * Every atlas is checked with ControllerUI.HasAtlas when the control is made. If one of the nine
--     box and arrow atlases is missing, the box and both arrows are flat: dark boxes, with "<" and ">"
--     text that is dimmed on the arrow that can't step. If only one of the four box state atlases is
--     missing, the box always looks normal and nothing is flat. Each piece of the list is checked on
--     its own: without its art, the background is a solid dark box, the band is plain white (also at
--     0.15), and the outline is four thin solid edges in the same color. Without the pointer's
--     art or a usable color, it's the gold POINTER_GOLD_ATLAS, or ">" text if that's missing too, and
--     both move the same way. Never an error.
local _, ns = ...

local error, ipairs, pcall, setmetatable = error, ipairs, pcall, setmetatable
local tonumber, type = tonumber, type
local CreateFrame = CreateFrame
-- GetCVar, issecretvalue and Blizzard's colors are read at call time.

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
local BAND_ATLAS = "common-dropdown-customize-mouseover"
local OUTLINE_ATLAS = "gamepad-menuproxy-focus-prototype"
-- The pointer: white art to tint, and gold art.
local POINTER_ATLAS = "gamepad-largecursor-white"
local POINTER_GOLD_ATLAS = "gamepad-largecursor"
ChoiceBox.BOX_ATLASES = {
  ARROW_BACK, ARROW_BACK_DISABLED, ARROW_NEXT, ARROW_NEXT_DISABLED, BOX_ATLAS, BOX_DISABLED_ATLAS,
  HOVER_ATLAS, PRESSED_ATLAS, PRESSED_HOVER_ATLAS,
}
ChoiceBox.BOX_STATE_ATLASES = {
  BOX_HOVER_ATLAS, BOX_PRESSED_ATLAS, BOX_PRESSED_HOVER_ATLAS, BOX_OPEN_ATLAS,
}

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
local LIST_TEXT_X = 14
local BAND_ALPHA = 0.15
local OUTLINE_SCALE, OUTLINE_EDGE = 0.5, 2 -- OUTLINE_EDGE: how thick the flat version's edges are
-- The pointer's frame only holds the art, so its size doesn't matter. POINTER_X is where the list
-- pointer's left edge is from the row's. It moves POINTER_MOVE pixels right, then back.
local POINTER_SIZE, POINTER_SCALE, POINTER_X = 10, 0.8, -22
local POINTER_MOVE, POINTER_SECONDS = 4, 1
ChoiceBox.BOX_W, ChoiceBox.BOX_H = BOX_W, BOX_H
ChoiceBox.TEXT_WIDTH = BOX_W - 2 * TEXT_PAD
ChoiceBox.LIST_ROW_H = LIST_ROW_H
-- How many frame levels the list is above its parent, so it draws above the window's other controls
-- and their children. The window's own panels that go over everything aren't open with the list.
ChoiceBox.LIST_LEVEL_OFFSET = 20

local FLAT_BOX_COLOR = { 0, 0, 0, 0.5 }
local FLAT_LIST_COLOR = { 0.05, 0.05, 0.07, 1 } -- solid, so what it covers doesn't show through
local FLAT_BAND_COLOR = { 1, 1, 1, 1 } -- solid: BAND_ALPHA, which the art has too, makes it faint
-- When Blizzard's text colors are missing. Gold is also the text pointer's color.
local GOLD, WHITE, LIGHT_GRAY = { 1, 0.82, 0 }, { 1, 1, 1 }, { 0.9, 0.9, 0.9 }
local OUTLINE_COLORS = { { 1, 0.9, 0.4 }, { 0, 0, 0 }, { 0.3, 0.5, 1 } } -- gold, black, blue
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

--- How a list row's text looks: "current" (even when highlighted), "highlighted" (the row with the
--  band) or "other".
function ChoiceBox.TextLook(current, highlighted)
  if current then return "current" end
  return highlighted and "highlighted" or "other"
end

--- The outline's red, green and blue for the player's color setting. Gold for anything unknown.
function ChoiceBox.OutlineColor(setting)
  local color = type(setting) == "number" and OUTLINE_COLORS[setting] or OUTLINE_COLORS[1]
  return color[1], color[2], color[3]
end

local function CopyChoices(choices)
  local copy = {}
  for i, choice in ipairs(choices) do copy[i] = { value = choice.value, text = choice.text } end
  return copy
end

---------------------------------------------------------------------------
-- Reading Blizzard's values (never written)
---------------------------------------------------------------------------
local function IsSecret(value)
  local isSecret = issecretvalue
  return type(isSecret) == "function" and isSecret(value)
end

local function IsColorPart(value)
  return not IsSecret(value) and type(value) == "number" and value >= 0 and value <= 1
end

local function GetRGB(color) return color:GetRGB() end

--- A Blizzard color's red, green and blue, or nothing if any part is missing, invalid or secret.
local function ReadColor(color)
  if IsSecret(color) or type(color) ~= "table" then return nil end
  local ok, r, g, b = pcall(GetRGB, color)
  if ok and IsColorPart(r) and IsColorPart(g) and IsColorPart(b) then return r, g, b end
end

--- One of the player's settings as a number, or nil if it's missing, invalid or secret.
local function ReadSetting(name)
  if type(GetCVar) ~= "function" then return nil end
  local ok, value = pcall(GetCVar, name)
  if not ok or IsSecret(value) or type(value) ~= "string" then return nil end
  return tonumber(value)
end

--- The player's focus color, read now: OutlineColor for the one setting this file reads.
function ChoiceBox.FocusColor()
  return ChoiceBox.OutlineColor(ReadSetting("GamepadFocusStateColor"))
end

---------------------------------------------------------------------------
-- The pointer (see the top of this file)
---------------------------------------------------------------------------
local function StartMove(pointer)
  if not pointer.move:IsPlaying() then pointer.move:Play() end
end

local function StopMove(pointer)
  pointer.move:Stop()
end

local function AddMove(group, order, x)
  local step = group:CreateAnimation("Translation")
  step:SetOrder(order)
  step:SetDuration(POINTER_SECONDS)
  step:SetSmoothing("IN_OUT")
  step:SetOffset(x, 0)
end

--- The pointer's art or text, not placed yet.
local function NewPointerArt(pointer)
  local r, g, b = ReadColor(GAMEPAD_SMARTNAV_CURSOR_COLOR)
  local tinted = r and ControllerUI.HasAtlas(POINTER_ATLAS)
  if not tinted and not ControllerUI.HasAtlas(POINTER_GOLD_ATLAS) then
    local text = pointer:CreateFontString(nil, "ARTWORK", "GameFontNormalLarge")
    text:SetText(">")
    text:SetTextColor(GOLD[1], GOLD[2], GOLD[3])
    return text
  end
  local art = pointer:CreateTexture(nil, "ARTWORK")
  art:SetAtlas(tinted and POINTER_ATLAS or POINTER_GOLD_ATLAS, true)
  art:SetScale(POINTER_SCALE)
  if tinted then art:SetVertexColor(r, g, b) end
  return art
end

--- Makes a hidden pointer, with the mouse off. Place it by `edge`, "LEFT" or "RIGHT": that edge of its
--  art is at the same edge of the frame, and both are centered on the same line, whatever the art's
--  size. Show and hide it only with ShowPointer. Call it out of combat.
function ChoiceBox.NewPointer(parent, edge)
  local pointer = CreateFrame("Frame", nil, parent)
  pointer:Hide()
  pointer:SetSize(POINTER_SIZE, POINTER_SIZE)
  pointer:EnableMouse(false)
  pointer.art = NewPointerArt(pointer)
  pointer.art:SetPoint(edge, pointer, edge, 0, 0)
  pointer.move = pointer:CreateAnimationGroup()
  pointer.move:SetLooping("REPEAT")
  AddMove(pointer.move, 1, POINTER_MOVE)
  AddMove(pointer.move, 2, -POINTER_MOVE)
  pointer:SetScript("OnShow", StartMove)
  pointer:SetScript("OnHide", StopMove)
  return pointer
end

--- Shows or hides a pointer. It only moves while it's visible, so never in a hidden parent. If it's
--  already moving, it doesn't start over.
function ChoiceBox.ShowPointer(pointer, shown)
  pointer:SetShown(shown)
  if pointer:IsVisible() then StartMove(pointer) else StopMove(pointer) end
end

---------------------------------------------------------------------------
-- The gray band
---------------------------------------------------------------------------
local function SetColor(texture, color)
  texture:SetColorTexture(color[1], color[2], color[3], color[4])
end

--- Makes a hidden gray band that fills `parent`, in the given draw layer (and sublevel, 0 if left out).
function ChoiceBox.NewBand(parent, layer, sublevel)
  local band = parent:CreateTexture(nil, layer, nil, sublevel)
  band:Hide()
  band:SetAllPoints()
  band:SetAlpha(BAND_ALPHA)
  if ControllerUI.HasAtlas(BAND_ATLAS) then
    band:SetAtlas(BAND_ATLAS)
  else
    SetColor(band, FLAT_BAND_COLOR)
  end
  return band
end

---------------------------------------------------------------------------
-- Drawing
---------------------------------------------------------------------------
local Control = {}
Control.__index = Control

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
  if not control.boxStates or control.disabled then return end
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

--- Enables the arrow only if the control is enabled and it can step, and redraws it. A hovered or held
--  arrow keeps that look. Its cover, if it has one, shows only while it's disabled and the list is open.
local function DrawArrow(control, button)
  local enabled = not control.disabled and ChoiceBox.CanStep(control.choices, control.value, button.step)
  button:SetEnabled(enabled)
  ApplyArrow(control, button)
  if button.cover then button.cover:SetShown(control.open and not enabled) end
end

--- The red, green and blue of a row's text, for a TextLook.
local function TextColor(look)
  local color, fallback = VERY_LIGHT_GRAY_COLOR, LIGHT_GRAY
  if look == "current" then
    color, fallback = NORMAL_FONT_COLOR, GOLD
  elseif look == "highlighted" then
    color, fallback = HIGHLIGHT_FONT_COLOR, WHITE
  end
  local r, g, b = ReadColor(color)
  if r then return r, g, b end
  return fallback[1], fallback[2], fallback[3]
end

--- Whether to draw the controller look (see the top of this file).
local function ShowsFocus(control)
  if not control.open then return false end
  if not control.showFocus then return true end
  return control.showFocus() and true or false
end

--- Puts the list's pointer at the highlighted row, with the controller look. Otherwise, or if no row
--  is highlighted, hides it and stops its movement.
local function DrawListPointer(control, focus)
  local list = control.list
  local row = focus and list.rows[control.highlight]
  if row then
    list.pointer:ClearAllPoints()
    list.pointer:SetPoint("LEFT", row, "LEFT", POINTER_X, 0)
  end
  ChoiceBox.ShowPointer(list.pointer, row and true or false)
end

--- Redraws the list's rows, outline and pointer. Closed, it has no band, and the rest is hidden.
local function DrawList(control)
  local list = control.list
  local focus = ShowsFocus(control)
  local current = ChoiceBox.IndexOf(control.choices, control.value)
  local banded = control.hovered
  if focus then banded = control.highlight end
  for i, row in ipairs(list.rows) do
    row.text:SetText(control.choices[i].text)
    row.text:SetTextColor(TextColor(ChoiceBox.TextLook(i == current, i == banded)))
    row.band:SetShown(i == banded)
    row.hover:SetShown(focus)
  end
  list.outline:SetShown(focus)
  DrawListPointer(control, focus)
end

--- Redraws everything from the control's choices, value, highlight, hovered row and whether the list
--  is open.
local function Draw(control)
  local current = ChoiceBox.IndexOf(control.choices, control.value)
  control.box.text:SetText(current and control.choices[current].text or "")
  ApplyBox(control, control.box)
  DrawArrow(control, control.back)
  DrawArrow(control, control.next)
  DrawList(control)
end

--- The mouse is over list row `i`. See the top of this file.
local function EnterRow(control, i)
  if not control.open then return end
  control.hovered = i
  DrawList(control)
end

--- The mouse left list row `i`. Does nothing if another row is the hovered one.
local function LeaveRow(control, i)
  if control.hovered ~= i then return end
  control.hovered = nil
  DrawList(control)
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

local function NewListRow(control, list, i)
  local row = CreateFrame("Button", nil, list)
  row:SetSize(BOX_W - 2 * LIST_SIDE, LIST_ROW_H)
  row:SetPoint("TOPLEFT", list, "TOPLEFT", LIST_SIDE, -LIST_TOP - (i - 1) * LIST_ROW_H)
  row:EnableMouse(true)
  row.band = ChoiceBox.NewBand(row, "BACKGROUND")
  row.text = row:CreateFontString(nil, "ARTWORK", "GameFontNormal")
  row.text:SetPoint("TOPLEFT", row, "TOPLEFT", LIST_TEXT_X, 0)
  row.text:SetPoint("BOTTOMRIGHT", row, "BOTTOMRIGHT", 0, 0)
  row.text:SetMaxLines(1)
  row.text:SetJustifyH("LEFT")
  row.hover = row:CreateTexture(nil, "HIGHLIGHT")
  row.hover:SetAllPoints()
  SetColor(row.hover, HOVER_COLOR)
  row:SetScript("OnClick", function()
    if control.open and control.onChoose then control.onChoose(control.choices[i].value) end
  end)
  row:SetScript("OnEnter", function() EnterRow(control, i) end)
  row:SetScript("OnLeave", function() LeaveRow(control, i) end)
  return row
end

--- The flat outline: four edges just inside the list, clear of its rows.
local function NewOutlineEdges(outline, list)
  local edges = {}
  for i, side in ipairs({
    { "TOPLEFT", "TOPRIGHT", "SetHeight" }, { "BOTTOMLEFT", "BOTTOMRIGHT", "SetHeight" },
    { "TOPLEFT", "BOTTOMLEFT", "SetWidth" }, { "TOPRIGHT", "BOTTOMRIGHT", "SetWidth" },
  }) do
    local edge = outline:CreateTexture(nil, "BACKGROUND")
    edge:SetPoint(side[1], list, side[1], 0, 0)
    edge:SetPoint(side[2], list, side[2], 0, 0)
    edge[side[3]](edge, OUTLINE_EDGE)
    edges[i] = edge
  end
  return edges
end

--- The list's outline, above its rows. It has no color until the list opens (ColorOutline).
local function NewOutline(list)
  local outline = CreateFrame("Frame", nil, list)
  outline:SetFrameLevel(list:GetFrameLevel() + 2)
  outline:EnableMouse(false)
  outline:SetPoint("TOPLEFT", list, "TOPLEFT", -18, 13)
  outline:SetPoint("BOTTOMRIGHT", list, "BOTTOMRIGHT", 17, -7)
  if ControllerUI.HasAtlas(OUTLINE_ATLAS) then
    outline.art = outline:CreateTexture(nil, "BACKGROUND")
    outline.art:SetAllPoints()
    outline.art:SetScale(OUTLINE_SCALE)
    outline.art:SetAtlas(OUTLINE_ATLAS)
  else
    outline.edges = NewOutlineEdges(outline, list)
  end
  return outline
end

--- Gives the outline the color the player has set. It's always solid (024 F1).
local function ColorOutline(outline)
  local r, g, b = ChoiceBox.FocusColor()
  outline:SetAlpha(1)
  if outline.art then
    outline.art:SetVertexColor(r, g, b)
  else
    for _, edge in ipairs(outline.edges) do edge:SetColorTexture(r, g, b, 1) end
  end
end

local function NewList(control)
  local list = CreateFrame("Frame", nil, control.parent)
  list:Hide()
  -- Set before its rows exist, so they are made above it (parent + 1).
  list:SetFrameLevel(control.parent:GetFrameLevel() + ChoiceBox.LIST_LEVEL_OFFSET)
  list:SetSize(BOX_W, ChoiceBox.ListHeight(#control.choices))
  list:EnableMouse(true)
  list.bg = list:CreateTexture(nil, "BACKGROUND")
  if ControllerUI.HasAtlas(LIST_ATLAS) then
    list.bg:SetAtlas(LIST_ATLAS)
    list.bg:SetPoint("TOPLEFT", list, "TOPLEFT", -17, 12)
    list.bg:SetPoint("BOTTOMRIGHT", list, "BOTTOMRIGHT", 17, -22)
  else
    list.bg:SetAllPoints()
    SetColor(list.bg, FLAT_LIST_COLOR)
  end
  list.rows = {}
  for i = 1, #control.choices do list.rows[i] = NewListRow(control, list, i) end
  list.outline = NewOutline(list)
  list.pointer = ChoiceBox.NewPointer(list, "LEFT")
  list.pointer:SetFrameLevel(list.outline:GetFrameLevel() + 1)
  list:SetScript("OnHide", function() control:Close() end)
  return list
end

--- The frame's bottom edge, or nil if it's not known or is a secret value.
local function BottomOf(frame)
  local _, bottom = frame:GetRect()
  if IsSecret(bottom) then return nil end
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
--    onStep(step, value)   an arrow that can step was clicked: -1 or 1, and the value that way.
--    onChoose(value)       a list row was clicked (also the current value's).
--    onBoxClick()          the box was clicked. Optional: without it, the box takes no mouse.
--    onBlockedStep(step)   a disabled arrow was clicked while the list was open. Optional.
--    showFocus()           returns whether the open list has the controller look (see the top of this
--                          file). Optional: without it, it always has. It must only return the answer.
--  For drawing around it and for tests, the control has .parent, .box, .back, .next, .list, .flat (box and
--  arrows) and .boxStates. Only its methods may change them, except that the window may hook the box's and
--  arrows' OnEnter and OnLeave, and turn their mouse on and off (EnableMouse).
function ChoiceBox.New(parent, opts)
  local control = setmetatable({
    parent = parent, choices = CopyChoices(opts.choices), value = opts.value, bounds = opts.bounds,
    onStep = opts.onStep, onChoose = opts.onChoose,
    onBoxClick = opts.onBoxClick, onBlockedStep = opts.onBlockedStep, showFocus = opts.showFocus, open = false,
    flat = not AllKnown(ChoiceBox.BOX_ATLASES),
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
--  open, its gold text moves and the highlight stays.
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

--- Opens the list with the highlight on the current value. No row is hovered unless an OnEnter says
--  so. Does nothing if it's open already. Returns whether it's open: it stays closed when the control
--  isn't visible, has no choices or is greyed.
function Control:Open()
  if self.open then return true end
  if self.disabled or #self.choices == 0 or not self.parent:IsVisible() then return false end
  -- First: an error in either of these must not leave a hidden list that counts as open.
  PlaceList(self)
  ColorOutline(self.list.outline)
  self.open, self.hovered = true, nil
  self.highlight = ChoiceBox.StartHighlight(self.choices, self.value)
  local ok, message = pcall(Draw, self)
  if not ok then -- the same for an error here: draw it closed again (covers too), then report it
    self.open, self.highlight, self.hovered = false, nil, nil
    pcall(Draw, self) -- closed, so it doesn't call showFocus
    error(message, 0)
  end
  self.list:Show() -- can run a row's OnEnter, so the list has to count as open by now
  return true
end

--- Greys the control (false), or makes it normal again. Greyed, it closes its list, still shows its value,
--  and takes no click or step. It starts enabled.
function Control:SetEnabled(enabled)
  local disabled = not enabled
  if disabled == (self.disabled == true) then return end
  if disabled then self:Reset() end -- first: a greyed box isn't redrawn
  self.disabled = disabled
  local box = self.box
  if self.onBoxClick then box:SetEnabled(not disabled) end -- else a plain frame
  if self.flat then
    box.text:SetAlpha(disabled and DISABLED_ALPHA or 1)
  else
    box.bg:SetAtlas(disabled and BOX_DISABLED_ATLAS or BOX_ATLAS)
    box.text:SetFontObject(disabled and "GameFontDisable" or "GameFontNormal")
  end
  Draw(self)
end

--- Closes the list. Changes no value and calls nothing.
function Control:Close()
  if not self.open then return end
  self.open, self.highlight, self.hovered = false, nil, nil
  self.list:Hide() -- its OnHide calls this again, which does nothing: the list is already closed
  Draw(self) -- also hides the list's looks and stops the pointer's movement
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
