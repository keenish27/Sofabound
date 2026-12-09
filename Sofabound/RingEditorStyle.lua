-- The ring editor's Style row (spec 023): a per-ring choice of Default, Ring or Flyout, drawn between
-- the 8-slot grid and the panel buttons while a ring is selected. Left: a "Style" label. Right: a
-- back arrow, the value in a box, and a next arrow, which are the shared control (ChoiceBox.lua). The
-- focus model (area "style", styleColumn) and the open list's keys (mode "styleList") are in
-- RingEditorState.lua. This file makes the row, its label, pointer and control, gives the control
-- its text and value, and runs the stepStyle action, the list's actions and the row's clicks.
-- It shares the editor's internals through ns.RingEditorInternal (made by RingEditor.lua, which loads
-- first) and reads changing values through its accessors at call time.
--
-- Rules:
--  * Plain, unnamed, unprotected Sofabound frames made once, with the window (out of combat). No
--    Blizzard template is inherited, and no smart navigation, binding group or binding is used: the
--    row and list use the editor's existing keys. (Blizzard's stepper template calls smart
--    navigation setters in its OnLoad, which Sofabound's rules don't allow here, so only its look is
--    copied.)
--  * The list (changed after release): A on the row, or a click on the box, opens it. The editor is in
--    mode "styleList" while it's open, entered only once the control says it opened. Internal.ToBrowse
--    leaves the mode and closes the list together, and RingEditor.lua's MatchStyleList fixes any
--    mismatch. The ring it's for is saved with SetModeTarget.
--  * Choosing (A, or a click on a list row) reads the value, closes the list and only then saves, so the
--    save's own change notice isn't taken for an edit elsewhere. The current value isn't saved and
--    plays nothing. Focus stays on the row.
--  * With the list open, every editor click comes to ListClick. A click on an arrow that can step
--    closes the list and steps once. Any other click only closes it, except that a click on a list row
--    does nothing with something on the game cursor. It drops nothing, even if the same mouse
--    release also sends a drop. A click that may be the release of a slice drag is ignored. See
--    RingEditorDrag.lua.
--  * With the list closed, Left and Right (or a click on an arrow) step Default -> Ring -> Flyout
--    with no wrap through RingData.StepStyle and save through Rings.SetStyle for the selected ring. A step that can't
--    move, or a refused one (combat, retired ring), saves nothing and plays no sound. A refusal
--    shows its message red (Internal.ShowError, spec 032). A successful step plays Blizzard's stepper
--    sound if the game has it. The control only shows the saved style: Draw sets it every time.
--  * A ring on Default has no saved style (nil), and the control's values are never nil. So Default is
--    DEFAULT_VALUE in the control. It must never reach RingData or Rings, which use nil.
--  * Default shows the style it resolves to, "Default (Ring)" or "Default (Flyout)", read from
--    Rings.MainStyle() at every draw, so it follows the options page while the editor is open.
--  * The row is hidden by HideRightPanel (pickers, confirm panel, rename box) and is never a drop
--    target: it has no drag scripts, and a slice dropped on it changes nothing.
--
-- Art and sound (Blizzard UI export, BlizzardInterfaceCode/Interface/AddOns/):
--  * The box and arrows: see ChoiceBox.lua, which lists the atlases, sizes and flat version.
--  * Focus: ChoiceBox's pointer (Blizzard's selection arrow), just left of the back arrow and pointing
--    at the value box. Blizzard's Settings rows have theirs at the row's far left, where our label is.
--  * Controller mode (spec 024): the row's pointer and the list's controller look (its pointer,
--    outline and highlight band) show only with Gamepad UI on. With it off, the list has only a
--    hovered row's band and text color. ControllerUI.IsGamepadStyle is called at every draw that
--    needs it, and its answer is never saved. The mode changes only looks: the focus, the highlight, the
--    keys and the mouse work the same in both. The back and next arrows show in both.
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
local ControllerUI = ns.ControllerUI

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
-- From the pointer's art to the back arrow. The pointer moves 4 toward it, so it never reaches the arrow
-- or its cover. The rest of the space is for the art, whose size isn't in the export, and the label.
local POINTER_GAP = 5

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
    onStep = function(step) Internal.OnMouseClick("style", step) end,
    onBoxClick = function() Internal.OnMouseClick("styleBox") end,
    onChoose = function(value) Internal.OnMouseClick("styleChoice", value) end,
    onBlockedStep = function(step) Internal.OnMouseClick("styleBlocked", step) end,
    showFocus = function() return ControllerUI.IsGamepadStyle() end,
  })
  row.control = control
  row.back, row.box, row.next, row.flat = control.back, control.box, control.next, control.flat
  -- Above the box, the arrows and their covers, and below the open list. It takes no mouse.
  row.pointer = ChoiceBox.NewPointer(row, "RIGHT")
  row.pointer:SetPoint("RIGHT", control.back, "LEFT", -POINTER_GAP, 0)
  row.pointer:SetFrameLevel(row:GetFrameLevel() + 3)
  row:Hide()
  return row
end

--- The ring's own style, or nil for Default (also when the saved one is bad).
local function OwnStyle(ring)
  local own = ring.record.style
  return RingData.IsValidStyle(own) and own or nil
end

--- Gives the control the choices' text and the ring's saved style. Doesn't open or close the list.
local function SetControl(ring)
  row.control:SetChoices(Choices(MainStyle()))
  row.control:SetValue(OwnStyle(ring) or DEFAULT_VALUE)
end

--- Shows the pointer in controller mode, in browse mode with the focus on the row, and never while
-- the list is open.
local function DrawPointer()
  local state = Internal.State()
  ChoiceBox.ShowPointer(row.pointer, state.mode == "browse" and state.area == "style"
    and not row.control:IsOpen() and ControllerUI.IsGamepadStyle())
end

--- Draws the row for `ring` (the selected ring): its style in the control, and the pointer.
function RingEditorStyle.Draw(ring)
  if not row then return end
  SetControl(ring)
  row:Show()
  DrawPointer()
end

function RingEditorStyle.Hide()
  if not row then return end
  row:Hide()
  -- Whether or not the client runs any OnHide, nothing stays open, hovered, held or moving.
  row.control:Reset()
  ChoiceBox.ShowPointer(row.pointer, false)
end

--- Hides and stops the row's pointer, whatever the mode. For the editor's OnHide, so the pointer stops
-- even if closing the list raised there and the client runs no OnHide on the row's children.
function RingEditorStyle.StopPointer()
  if row then ChoiceBox.ShowPointer(row.pointer, false) end
end

--- Draws the row's pointer again from the state (the editor's OnShow, after Alt-Z, with no redraw).
function RingEditorStyle.DrawPointer()
  if row then DrawPointer() end
end

--- The row frame (tests), or nil before the editor's first open.
function RingEditorStyle.Row() return row end

---------------------------------------------------------------------------------------------------
-- The list and the editor's mode (RingEditor.lua's ToBrowse and MatchStyleList call these)
---------------------------------------------------------------------------------------------------
--- Closes the list and redraws the pointer. Doesn't change the mode. Safe at any time. Hiding the
-- editor also comes here, which stops the pointer even if the client never runs its OnHide.
function Internal.CloseStyleList()
  if not row then return end
  row.control:Close()
  DrawPointer()
end

function Internal.IsStyleListOpen()
  return row ~= nil and row.control:IsOpen()
end

---------------------------------------------------------------------------------------------------
-- Actions and mouse
---------------------------------------------------------------------------------------------------
--- Saves `style` (nil: Default) for `ring`: the sound if it's saved, else the refusal's message.
local function Save(ring, style)
  local ok, message = Internal.Rings().SetStyle(ring, style)
  if not ok then
    Internal.ShowError(message)
    return
  end
  PlayStepSound()
end

--- stepStyle (Left/Right on the row, or an arrow click): one step for the selected ring.
function Internal.ACTIONS.stepStyle(action, rings)
  local ring = Internal.SelectedRing(rings)
  if not ring or type(action) ~= "table" then return end
  local moved, style = RingData.StepStyle(ring.record.style, action.step)
  if moved then Save(ring, style) end
end

--- openStyleList (A on the row, or a click on the box): opens the list on the ring's saved style. If
-- the control refuses, the mode stays browse.
function Internal.ACTIONS.openStyleList(_, rings)
  local ring = Internal.SelectedRing(rings)
  if not row or not ring then return end
  SetControl(ring)
  if not row.control:Open() then return end
  ns.RingEditorState.SetMode(Internal.State(), "styleList")
  Internal.SetModeTarget(ring)
  DrawPointer()
  ns.RingEditorDrag.ForgetLostRelease()
end

function Internal.ACTIONS.moveStyleHighlight(action)
  row.control:MoveHighlight(action.step)
end

--- closeStyleList (B in the list): no change.
function Internal.ACTIONS.closeStyleList() Internal.ToBrowse() end

--- chooseStyle: picks the clicked row's value (action.value), or the highlighted one (A).
function Internal.ACTIONS.chooseStyle(action, rings)
  local value = action.value or row.control:GetHighlighted()
  local ring = Internal.SelectedRing(rings)
  Internal.ToBrowse() -- before saving: see the rules above
  if not ring or value == nil then return end
  local style = value
  if style == DEFAULT_VALUE then style = nil end
  if style ~= OwnStyle(ring) then Save(ring, style) end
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

--- A click on the value box with the list closed (after the same checks): the row takes the focus and
-- its list opens, as A would.
function RingEditorStyle.BoxClick()
  if not Internal.SelectedRing(Internal.LiveRings()) then return end
  ns.RingEditorState.FocusStyle(Internal.State())
  ns.RingEditor.Handle("A")
end

--- A click anywhere in the editor with the list open (after the same checks, see the rules above).
-- `area` and `index` are OnMouseClick's.
function RingEditorStyle.ListClick(area, index)
  local drag = ns.RingEditorDrag
  if drag.TakeDragRelease() or (area == "styleChoice" and drag.HasCursor()) then return end
  drag.BlockRelease()
  local rings = Internal.LiveRings()
  Internal.Sync(rings)
  if Internal.State().mode == "styleList" then -- else the ring had changed, and that closed it
    if area == "styleChoice" then
      Internal.RunAction({ name = "chooseStyle", value = index }, rings)
    else
      Internal.ToBrowse()
      if area == "style" then RingEditorStyle.Click(index) end
    end
  end
  ns.RingEditor.Refresh()
end
