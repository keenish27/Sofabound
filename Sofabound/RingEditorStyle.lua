-- The ring editor's Style row (spec 023): a per-ring choice of Default, Ring or Flyout, drawn between
-- the 8-slot grid and the panel buttons while a ring is selected. Left: a "Style" label. Right: a
-- back arrow, the value in a box, and a next arrow, which are the shared control (ChoiceBox.lua). The
-- focus model (area "style", styleColumn) is in RingEditorState.lua. This file makes the row, its
-- label, focus glow and control, gives the control its text and value, and runs the stepStyle action.
-- It shares the editor's internals through ns.RingEditorInternal (made by RingEditor.lua, which loads
-- first) and reads changing values through its accessors at call time.
--
-- Rules:
--  * Plain, unnamed, unprotected Sofabound frames made once, with the window (out of combat). No
--    Blizzard template is inherited, and no smart navigation, binding group or binding is used: the
--    row uses the editor's existing D-pad keys. (Blizzard's stepper template calls smart
--    navigation setters in its OnLoad, which Sofabound's rules don't allow here, so only its look is
--    copied.)
--  * Only the two arrows click. The value box takes no mouse clicks, because the row gives the control
--    no onBoxClick. The editor never opens the control's list.
--  * Left and Right (or a click on an arrow) step Default -> Ring -> Flyout with no wrap through
--    RingData.StepStyle and save through Rings.SetStyle for the selected ring. A step that can't
--    move, or a refused one (combat, retired ring), saves nothing and plays no sound. A refusal
--    prints its message. A successful step plays Blizzard's stepper sound if the game has it. The
--    control only shows the saved style: Draw sets it every time.
--  * A ring on Default has no saved style (nil), and the control's values are never nil. So Default is
--    DEFAULT_VALUE in the control. It must never reach RingData or Rings, which use nil.
--  * Default shows the style it resolves to, "Default (Ring)" or "Default (Flyout)", read from
--    Rings.MainStyle() at every draw, so it follows the options page while the editor is open.
--  * The row is hidden by HideRightPanel (pickers, confirm panel, rename box) and is never a drop
--    target: it has no drag scripts, and a slice dropped on it changes nothing.
--
-- Art and sound (Blizzard UI export, BlizzardInterfaceCode/Interface/AddOns/):
--  * The box and arrows: see ChoiceBox.lua, which lists the atlases, sizes and flat version.
--  * Focus: the gold search-result highlight the other row-shaped controls use.
--  * The sound is SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON, the one the stepper plays on a click
--    (SharedUIPanelTemplates.lua:1395-1404; value in Blizzard_SharedXML/Mainline/SoundKitConstants.lua).
--    "Default" is Blizzard's DEFAULT string (used as an option label in Blizzard_SettingsDefinitions_
--    Frame/Mounts.lua:41), with "Default" as the fallback.
local _, ns = ...

local type, pcall = type, pcall
local CreateFrame = CreateFrame
-- PlaySound and SOUNDKIT are read at call time.

local Internal = ns.RingEditorInternal
local RingData = ns.RingData
local ChoiceBox = ns.ChoiceBox

local RingEditorStyle = {}
ns.RingEditorStyle = RingEditorStyle

RingEditorStyle.LABEL = "Style"
RingEditorStyle.SOUND_NAME = "IG_MAINMENU_OPTION_CHECKBOX_ON"

-- What Default is called in the control (see the rules above). No style has this name.
local DEFAULT_VALUE = "default"

-- Layout (pixels). The row sits where the panel buttons were (RingEditor.lua moves them down by the
-- row's height plus 10). It is as wide as the slot grid, and as tall as the control, which is at its
-- right edge.
local ROW_H = ChoiceBox.BOX_H
local ROW_PAD = 8

local row = nil -- the row frame (made with the window); row.control is its ChoiceBox

---------------------------------------------------------------------------------------------------
-- Pure text
---------------------------------------------------------------------------------------------------
--- The value shown for a ring's own style `own` (nil: Default) when the main style is `main`.
-- "Ring", "Flyout", or "Default (Ring)" / "Default (Flyout)". `default` is the word for Default.
function RingEditorStyle.ValueText(own, main, default)
  local names = RingData.STYLE_NAMES
  if RingData.IsValidStyle(own) then return names[own] end
  return (default or "Default") .. " (" .. names[RingData.EffectiveStyle(nil, main)] .. ")"
end

--- The word for Default: Blizzard's DEFAULT string, else "Default". Read at call time.
local function DefaultWord()
  return ns.RingBarLayout.Text(_G, "DEFAULT", "Default")
end

---------------------------------------------------------------------------------------------------
-- Sound
---------------------------------------------------------------------------------------------------
local function PlayStepSound()
  local play, kit = PlaySound, SOUNDKIT
  local id = type(kit) == "table" and kit[RingEditorStyle.SOUND_NAME] or nil
  if type(play) == "function" and id ~= nil then pcall(play, id) end
end

---------------------------------------------------------------------------------------------------
-- Drawing
---------------------------------------------------------------------------------------------------
--- The control's choices, in stepping order, with their text for the main style `main`.
local function Choices(main)
  local choices, own, moved = {}, nil, true
  while moved do
    choices[#choices + 1] = { value = own or DEFAULT_VALUE, text = RingEditorStyle.ValueText(own, main, DefaultWord()) }
    moved, own = RingData.StepStyle(own, 1)
  end
  return choices
end

local function MainStyle()
  local rings = Internal.Rings()
  return rings and rings.MainStyle() or nil
end

--- Makes the row (once, with the window; the window is made out of combat). Unnamed frames only.
function RingEditorStyle.Create()
  local frame = Internal.Frame()
  if row or not frame then return row end
  row = CreateFrame("Frame", nil, frame)
  row:SetSize(Internal.GRID_WIDTH, ROW_H)
  row:SetPoint("TOPLEFT", frame, "TOPLEFT", Internal.GRID_X, Internal.STYLE_ROW_Y)
  row.label = row:CreateFontString(nil, "ARTWORK", "GameFontNormal")
  row.label:SetPoint("LEFT", row, "LEFT", ROW_PAD, 0)
  row.label:SetText(RingEditorStyle.LABEL)
  local control = ChoiceBox.New(row, {
    choices = Choices(MainStyle()), value = DEFAULT_VALUE, bounds = frame,
    highlightAtlas = ns.RingEditor.FOCUS_ROW_ATLAS,
    onStep = function(step) Internal.OnMouseClick("style", step) end,
  })
  row.control = control
  row.back, row.box, row.next, row.flat = control.back, control.box, control.next, control.flat
  -- The focus glow is on its own frame above the arrows and the box (a parent's own textures draw
  -- below its child frames). It takes no mouse.
  row.glow = CreateFrame("Frame", nil, row)
  row.glow:SetAllPoints()
  row.glow:SetFrameLevel(row:GetFrameLevel() + 3)
  row.glow:EnableMouse(false)
  Internal.NewFocus(row.glow, ns.RingEditor.FOCUS_ROW_ATLAS)
  row:Hide()
  return row
end

--- Draws the row for `ring` (the selected ring): its style in the control, and the focus.
function RingEditorStyle.Draw(ring)
  if not row then return end
  local own = ring.record.style
  row.control:SetChoices(Choices(MainStyle()))
  row.control:SetValue(RingData.IsValidStyle(own) and own or DEFAULT_VALUE)
  local state = Internal.State()
  row.glow.focus:SetShown(state.mode == "browse" and state.area == "style")
  row:Show()
end

function RingEditorStyle.Hide()
  if not row then return end
  row:Hide()
  -- Whether or not the client runs the arrows' OnHide, nothing stays hovered or held.
  row.control:Reset()
end

--- The row frame (tests), or nil before the editor's first open.
function RingEditorStyle.Row() return row end

---------------------------------------------------------------------------------------------------
-- Actions and mouse
---------------------------------------------------------------------------------------------------
--- stepStyle (Left/Right on the row, or an arrow click): one step for the selected ring.
function Internal.ACTIONS.stepStyle(action, rings)
  local ring = Internal.SelectedRing(rings)
  if not ring or type(action) ~= "table" then return end
  local moved, style = RingData.StepStyle(ring.record.style, action.step)
  if not moved then return end
  local ok, message = Internal.Rings().SetStyle(ring, style)
  if not ok then
    Internal.Print(message)
    return
  end
  PlayStepSound()
end

--- A click on an arrow (RingEditor.lua's OnMouseClick has already checked the window, combat, the
-- rename box and the mode). An arrow that can't step does nothing at all, focus included. Otherwise
-- the row takes the focus and steps, as Left or Right would.
function RingEditorStyle.Click(step)
  local state = Internal.State()
  local ring = Internal.SelectedRing(Internal.LiveRings())
  if not ring or not RingData.CanStepStyle(ring.record.style, step) then return end
  ns.RingEditorState.FocusStyle(state)
  ns.RingEditor.Handle(step < 0 and "LEFT" or "RIGHT")
end
