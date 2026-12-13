-- The ring editor window (spec 011, 033): one tab per ring on the left (then "Add ring", only below
-- the ring limit), a header (the ring's icon, name and slot count) over the selected ring's 8 slots as
-- a 4x2 grid on the right, the Style row, a bottom strip (Delete, Clear, Change Name) and a controller
-- footer. The focus model and the controller map live in
-- RingEditorState.lua (pure); this file only draws that state and runs the actions it returns.
-- Every edit goes through the Rings edit API (Rings.lua), which holds the combat and macro rules.
--
-- Names (spec 011 design decision 1): every global here is "SofaboundRing_" + a name, so no
-- ring ID (letters and digits only) can collide with it:
--  * SofaboundRing_Editor: the window, an unprotected frame on Blizzard's ButtonFrameTemplate
--    (spec 013; see "Window art" below), strata DIALOG.
--  * SofaboundRing_EditorCloseButton, SofaboundRing_EditorInset, SofaboundRing_EditorBg,
--    SofaboundRing_EditorTitleText, SofaboundRing_EditorPortrait: made by the template from the
--    window's name ("$parent..." in the XML). They contain "_" like every name here, so they can't
--    collide with a ring button (SofaboundRing<ID>, letters and digits only) either.
--  * SofaboundRing_Editor_A, _B, _X, _Y, _LB, _RB, _Up, _Down, _Left, _Right: plain (insecure,
--    unprotected) buttons that the controller keys click; 1x1, transparent, mouse-disabled.
--  * SofaboundRing_EditorFooter: the footer (ControllerUI.NewFooter).
--
-- The Style row (spec 023: Default, Ring or Flyout for the selected ring) lives in
-- RingEditorStyle.lua. It sits under the slot grid, is hidden by HideRightPanel like the grid, and
-- sends its mouse clicks through OnMouseClick: "style" (an arrow, with the step) and "styleBox", and
-- "styleChoice" (a list row, with its value) and "styleBlocked" (a disabled arrow), which only come while
-- its list is open. Mode "styleList" means the list is open. ToBrowse and MatchStyleList keep the two in
-- step. SetModeTarget holds its ring, so the list closes when that ring changes, as a picker does.
-- The Add slice picker (spec 011 T8, spec 015) lives in RingEditorAddPicker.lua.
-- It's drawn over the slot grid and loads right after this file. While it's open the window is PICKER_EXTRA_W
-- wider (its right edge moves; the left edge is the anchor), and a red Back button (frame.backButton,
-- unnamed) sits bottom-left of the right pane: a click does what B does there. Both go in spec 033 T8.
-- Placing a ring on the action bar (spec 033) lives in RingEditorPlace.lua. It hides this window, which
-- keeps its ring and focus (HideForPlacing, ShowAfterPlacing).
-- Mouse drag and drop (spec 018) lives in RingEditorDrag.lua (loads after RingEditorPlace.lua); this
-- file only calls out to it from the slot and tab scripts (drops, slice drags, ring tab drags),
-- OnMouseClick, the drawing, CreateWindow, RingEditor.Handle and OnHide (both stop a mouse slice
-- drag first).
-- ns.RingEditorInternal (made below) is the private table the editor files share: it is not part of
-- the public RingEditor API, and only RingEditor.lua, RingEditorAddPicker.lua, RingEditorPlace.lua,
-- RingEditorDrag.lua and RingEditorStyle.lua use it (plus the spec 017 tests).
--
-- The confirm panel (spec 011 T9) is Sofabound's own (no StaticPopup), drawn over the slot grid
-- while the state's mode is "confirm" (Clear ring, Delete ring): text, A = confirm, B = cancel, and
-- two mouse buttons that do the same. Clear on an empty ring does nothing. The rename box is the
-- same panel with an EditBox (max 8 letters, prefilled with the ID): A or Enter renames through
-- Rings.Rename, B or Escape closes it. A refusal shows in the panel and keeps the box open. Rename is
-- a flag here, not a state mode (RingEditorState stays unchanged); while it is open the keys only
-- mean A and B. Any change to the ring a confirm or rename is for (by record and key) closes it.
-- The PAD override bindings are not touched while the box has focus.
--
-- Messages (spec 032): a refusal from an edit (a false from a Rings.* call) goes to ShowError, red text
-- through RingBarActions.ShowError; successes and notes go to chat through Print. The rename box's
-- refusal stays in the panel, and Open's refusal stays in chat (it also serves the slash commands).
--
-- Focus and mouse-over looks (spec 024): in controller mode (ControllerUI.IsGamepadStyle, asked at every
-- draw), the window's one focus arrow (ChoiceBox's pointer, a child of the window) points at the
-- focused control: a ring row or "Add ring" (over the window's border, with the gray band from
-- ChoiceBox.NewBand), a slot's icon (with the slot's gold glow; in move mode, the target slot) or a
-- panel button (with its own mouse-over look, through LockHighlight; the flat button shows the band).
-- With Gamepad UI off there's no focus look, but the focus and the keys work the same. The mouse shows
-- the same band on the row it's over, and the same glow on the slot it's over, in both modes. The Add
-- slice picker has its own arrow (RingEditorAddPicker.lua), and the Style row has its own
-- (RingEditorStyle.lua). The Confirm, Cancel and Back buttons and the picker tabs have no focus look.
-- No Blizzard cursor, smart navigation or focus code is used, and only the arrows' frame levels are set.
--
-- Window art (spec 013): the window inherits ButtonFrameTemplate (Blizzard_SharedXML/Mainline/
-- SharedUIPanelTemplates.xml), an insecure display template: metal border, title bar ("Sofabound
-- Rings" through the template's SetTitle), a round portrait showing the selected ring's icon, and
-- the template's close button. The ring tabs sit on an InsetFrameTemplate panel of our own; the
-- template's full-size Inset is hidden. Checked in the export (the whole OnLoad chain of the
-- template and its children): PortraitFrameMixin and TitledPanelMixin (PortraitFrame.lua) have no
-- OnLoad; FocusFramesInterfaceMixin (Blizzard_SharedXMLBase/FocusEffects.lua) only shows and hides
-- its own FrameGlow and jump-hint children when someone calls StartFocus/EndFocus; the NineSlice
-- children's OnLoad (NineSlicePanelMixin, NineSlice.lua) applies border art by layoutType; the
-- FrameGlow OnLoad (FrameGlowMixin) sets its atlas and listens to two focus-colour CVars through
-- CVarCallbackRegistry; the jump hints' OnLoad (InputIconTextureMixin, Shared/InputIcons/
-- InputIconTexture.lua) listens to the input icon set manager for icon changes; the close button's
-- OnLoad (UIPanelCloseButtonDefaultAnchorsMixin, Camelot override) only sizes and anchors it.
-- None of it registers with Blizzard's gamepad frame manager (Blizzard_GamepadSharedUtility/
-- FrameControlsManager.lua learns about frames only from the UI panel manager's show/hide events or
-- an explicit FrameShown call, and this file makes neither), the binding manager, binding groups or
-- the UI panel manager.
--  * Close button: the template's CloseButton keeps its Blizzard art, but its OnClick (which hands
--    the window to the UI panel manager) is replaced with SetScript to run RingEditor.Close(). The
--    window is never put in the UI panel manager's window table and its show/hide functions are
--    never called; Escape stays the UISpecialFrames entry below.
--  * Fallback: every templated frame is made by NewFromTemplate (pcall around CreateFrame). If a
--    template is missing on this client, a plain frame with the flat colours from spec 011 is used
--    instead (flat window art and a text "X" close button; flat inset), and the editor works the same.
--  * No secure or action-button template is used anywhere in this file.
--
-- Rules for this file (combat and taint):
--  * Controller keys are bound only with SetOverrideBindingClick on a private owner frame, to the
--    buttons above, only while the window is shown and out of combat; ClearOverrideBindings(owner)
--    runs in the window's OnHide. While bound, a 0.2 s poll re-takes the keys when another owner
--    took one (GetBindingAction), as AHBuyConfirm does. Nothing here touches Blizzard's gamepad frame
--    manager, binding manager or binding groups, and nothing here sets, clicks-binds or saves key
--    bindings through the binding API (only the override calls above). B and Y act on the key's
--    release, so the release of a key that closed the editor isn't left to Blizzard, and only when
--    the editor also got that key's press (a release whose press went elsewhere, e.g. to whatever
--    window was shown before the editor opened, does nothing).
--  * The editor works out of combat only. Open refuses in combat; PLAYER_REGEN_DISABLED hides the
--    window at once (an unprotected frame; the handler runs before lockdown starts, so the clear is
--    still allowed). If lockdown has already started, the clear waits for PLAYER_REGEN_ENABLED and
--    the bound buttons do nothing meanwhile. Every close drops move/picker/confirm/list state; edits
--    only happen in a completed action, so nothing half-done is saved.
--  * Escape: the window's name is added once to UISpecialFrames, so Blizzard's Escape handling
--    hides it. That's fine for an unprotected frame (the protected ring frames are never added).
--  * Open can run from a ring button's insecure PostClick, possibly during a macro /click from
--    Blizzard's gamepad action bar. On that path it only closes open rings (Ring.CloseAll), shows
--    this frame and sets its own override bindings: no UI panel calls, no Settings panel, no
--    Blizzard binding state.
--  * Rings are read from Rings.All() each time (never kept across a change) and retired instances
--    are skipped. The selection follows the saved record table, so a rename keeps it.
local _, ns = ...

local type, ipairs, pcall, tostring, error = type, ipairs, pcall, tostring, error
local InCombatLockdown, CreateFrame = InCombatLockdown, CreateFrame
-- UIParent and UISpecialFrames are read at call time.

local RingEditorState = ns.RingEditorState
local ControllerUI = ns.ControllerUI
local ChoiceBox = ns.ChoiceBox
local RingEditorArt = ns.RingEditorArt

local RingEditor = {}
ns.RingEditor = RingEditor
local Internal = {}
ns.RingEditorInternal = Internal

local EDITOR_NAME = "SofaboundRing_Editor"
local FOOTER_NAME = "SofaboundRing_EditorFooter"
RingEditor.NAME = EDITOR_NAME
RingEditor.HINT_TEXT = "You have no rings. Choose New Ring to make one."
RingEditor.ADD_RING_TEXT = "Add ring"
RingEditor.CONFIRM_LABEL = "Confirm"
RingEditor.CANCEL_LABEL = "Cancel"
RingEditor.RENAME_LABEL = "Rename"
-- The bottom strip's labels; delete is Blizzard's DELETE where the client has it (see ButtonLabel).
RingEditor.BUTTON_LABELS = {
  clear = "Clear", delete = "Delete", rename = "Change Name",
}

-- Controller key -> the state key it sends, and the bound button's name suffix.
local BINDINGS = {
  { key = "PAD1", input = "A", suffix = "A" },
  { key = "PAD2", input = "B", suffix = "B" },
  { key = "PAD3", input = "X", suffix = "X" },
  { key = "PAD4", input = "Y", suffix = "Y" },
  { key = "PADLSHOULDER", input = "LB", suffix = "LB" },
  { key = "PADRSHOULDER", input = "RB", suffix = "RB" },
  { key = "PADDUP", input = "UP", suffix = "Up" },
  { key = "PADDDOWN", input = "DOWN", suffix = "Down" },
  { key = "PADDLEFT", input = "LEFT", suffix = "Left" },
  { key = "PADDRIGHT", input = "RIGHT", suffix = "Right" },
}
RingEditor.BINDINGS = BINDINGS

-- Footer keys, in RingEditorState.PROMPT_KEYS order (A, B, X, Y, LB/RB as one prompt).
local FOOTER_KEYS = {
  { bindingKey = "PAD1", fallbackText = "A" },
  { bindingKey = "PAD2", fallbackText = "B" },
  { bindingKey = "PAD3", fallbackText = "X" },
  { bindingKey = "PAD4", fallbackText = "Y" },
  { bindingKey = "PADLSHOULDER", fallbackText = "LB", bindingKey2 = "PADRSHOULDER", fallbackText2 = "RB" },
}

-- Blizzard art (spec 013). Every template, atlas and texture this file uses, with where it was
-- found in the Blizzard UI export (BlizzardInterfaceCode/Interface/AddOns/).
-- The window: Blizzard_SharedXML/Mainline/SharedUIPanelTemplates.xml (ButtonFrameTemplate ->
-- ButtonFrameBaseTemplate -> PortraitFrameBaseTemplate; CloseButton, Inset, Bg, TitleContainer,
-- PortraitContainer).
local WINDOW_TEMPLATE = "ButtonFrameTemplate"
-- The panel behind the ring tabs: same file (InsetFrameTemplate, the marble inner panel).
local INSET_TEMPLATE = "InsetFrameTemplate"
-- Portrait with no ring selected: the question-mark icon Blizzard uses for a missing icon
-- (Blizzard_MailFrame/MailFrame.lua, "Interface/Icons/INV_Misc_QuestionMark"; RingData has the same
-- path as QUESTION_MARK_PATH).
local FALLBACK_PORTRAIT_ICON = "Interface\\Icons\\INV_Misc_QuestionMark"
RingEditor.WINDOW_TEMPLATE = WINDOW_TEMPLATE
RingEditor.INSET_TEMPLATE = INSET_TEMPLATE
RingEditor.FALLBACK_PORTRAIT_ICON = FALLBACK_PORTRAIT_ICON
RingEditor.TITLE = "Sofabound Rings"
-- The bottom strip's buttons (Delete, Clear, Change Name) and the Back button: the red Blizzard button.
-- Blizzard_SharedXML/Mainline/SharedUIPanelTemplates.xml (UIPanelButtonTemplate, an insecure
-- Button: UIPanelButtonNoTooltipTemplate in Blizzard_SharedXML/SecureUIPanelTemplates.xml plus
-- UIPanelButtonMixin, whose only scripts are OnEnter/OnLeave tooltips).
local BUTTON_TEMPLATE = "UIPanelButtonTemplate"
-- The template's own fonts (GameFontNormal, GameFontHighlight, GameFontDisable) are kept.
-- List-row art (ring tabs): the selected row of Blizzard's list buttons.
-- Blizzard_ProfessionsCustomerOrders/Blizzard_ProfessionsCustomerOrdersRecipeCategoryList.xml
-- (SelectedTexture; drawn with alphaMode ADD).
local ROW_SELECTED_ATLAS = "auctionhouse-nav-button-select"
-- Focus and mouse-over on the list rows (ring tabs, "Add ring" and Add slice rows, spec 024): one gray
-- band (ChoiceBox.NewBand: "common-dropdown-customize-mouseover" at 0.15, Blizzard_Menu/
-- MenuTemplates.lua:422, :489) and, in controller mode, the focus arrow (ChoiceBox.NewPointer, the art
-- of Blizzard_GamepadSmartNavigation/SmartNavigation.xml). See "Focus and mouse-over looks" below.
-- Focus on the red panel buttons (spec 024): the arrow and the button's own mouse-over art, locked on
-- with LockHighlight (SimpleFrameAPIDocumentation.lua; the template's HighlightTexture,
-- UIPanelButtonHighlightTexture in Blizzard_SharedXML/SecureUIPanelTemplates.xml). The flat button
-- (no template) shows the gray band instead.
-- Slot art (plain textures, never ActionButtonTemplate): the action button's empty slot background
-- (Blizzard_ActionBar/Mainline/ActionButtonTemplate.xml, SlotBackground), the icon frame drawn over
-- the icon (Blizzard_ProfessionsTemplates/Blizzard_ProfessionsTemplates.xml, NormalTexture), and the
-- frame's mouse-over glow, used for a slot's focus and mouse-over (same file, HighlightTexture; ADD).
local SLOT_BACKGROUND_ATLAS = "UI-HUD-ActionBar-IconFrame-Background"
local SLOT_BORDER_ATLAS = "UI-HUD-ActionBar-IconFrame"
local FOCUS_SLOT_ATLAS = "UI-HUD-ActionBar-IconFrame-Mouseover"
-- The rename box: the standard Blizzard edit box, Blizzard_SharedXML/Shared/InputBox/
-- InputBoxTemplates.xml (InputBoxTemplate = InputBoxScriptTemplate + InputBoxVisualTemplate: border
-- atlases Left/Middle/Right, ChatFontNormal, scripts for Tab, Escape and the focus highlight).
local INPUT_TEMPLATE = "InputBoxTemplate"
-- The held look in move mode stays the flat green tint (HELD_COLOR below, no Blizzard atlas): it
-- must differ from the gold focus glow and the white selected row, and a green tint over the slot
-- does that on any client.
RingEditor.BUTTON_TEMPLATE = BUTTON_TEMPLATE
RingEditor.INPUT_TEMPLATE = INPUT_TEMPLATE
RingEditor.ROW_SELECTED_ATLAS = ROW_SELECTED_ATLAS
RingEditor.SLOT_BACKGROUND_ATLAS = SLOT_BACKGROUND_ATLAS
RingEditor.SLOT_BORDER_ATLAS = SLOT_BORDER_ATLAS
RingEditor.FOCUS_SLOT_ATLAS = FOCUS_SLOT_ATLAS

-- Layout (pixels, from the window's top left). ButtonFrameTemplate's title bar and portrait take the top
-- 58 pixels; the right pane starts at GRID_X.
local WIDTH, HEIGHT = 640, 456
local INSET_X, INSET_Y, INSET_W, INSET_H = 8, -58, 200, 358
local TAB_W, TAB_H, TAB_GAP = 164, 30, 4
local TAB_X, TAB_Y = INSET_X + 4, INSET_Y - 4 -- the rows sit 4 px inside the list inset
-- The slot grid's inset corner, for panels and the Style row; the cells start inside it at CELL_X, CELL_Y.
local GRID_X, GRID_Y, GRID_W = 216, -120, 416
local CELL_X, CELL_Y, SLOT_SIZE, SLOT_GAP = 224, -128, 88, 8
local ICON_SIZE = 40
-- The old Add slice picker is this much wider than the right pane, so the window widens while it's open.
-- Temporary: spec 033 T8 moves the picker into the popup.
local PICKER_EXTRA_W = 72
Internal.STYLE_ROW_Y = -312
local BUTTON_H = 22 -- the bottom strip's buttons
local WINDOW = {
  -- Icon in slot art, name and slot count.
  header = { iconX = 216, iconY = -64, iconSize = 44, nameX = 274, nameY = -68, nameW = 340, countGap = 4,
    countFormat = "%d/%d Slots Used", nameFont = "GameFontNormalLarge", countFont = "GameFontHighlightSmall" },
  -- Delete and Clear from the left, Change Name from the right.
  strip = { bottom = 10, gap = 2, left = 10, right = -11 },
  -- The Macro window's (Blizzard_MacroUI.lua:113, 123); the frame's own OnShow and OnHide run only when
  -- its shown state changes.
  sounds = { open = "IG_CHARACTER_INFO_OPEN", close = "IG_CHARACTER_INFO_CLOSE" },
  -- Around the border: level 505 against the border's 500.
  hintFont = "GameFontHighlight",
  glow = { atlas = "gamepad-uiframemetal-largeportrait-focus", scale = 0.5,
    left = -20, top = 24, right = 14, bottom = -14, level = 505 },
}
-- Seconds between checks that the editor still owns its keys while bound.
local POLL_INTERVAL = 0.2
RingEditor.POLL_INTERVAL = POLL_INTERVAL
local TAB_COUNT = 9 -- MAX_RINGS ring tabs + the Add ring tab (shown only below the limit)
-- At most MAX_RINGS (8) tabs show at once (8 rings, or up to 7 and Add ring): the inset fits 8 rows.
local CONFIRM_PAD = 8  -- the confirm panel's content sits this far inside its Blizzard border
-- The focus arrow (spec 024): its art's left edge at rest is ROW_ARROW_X from a row's left edge (ring
-- rows, "Add ring" and Add slice rows), SLOT_ARROW_X from a slot's icon, and BUTTON_ARROW_X from a panel
-- button's left edge (Blizzard's default), centered on its target. On ring rows and buttons it's above
-- the window's border (NineSlice) and focus glow, so it shows over them at the window's edge; it only
-- targets them in browse mode, so no popup is open under it. On slots, and with no usable border, it's
-- ARROW_LEVEL_OFFSET above the window: above the controls (+1) and the Clear ring cover (+2), below the
-- confirm panel's art (+5), the panel (+6) and the Style list (+21).
local ROW_ARROW_X = -27
local SLOT_ARROW_X = -29
local BUTTON_ARROW_X = -22
local ARROW_LEVEL_OFFSET = 4

local FOCUS_COLOR = { 1, 0.82, 0, 0.35 }
local SELECTED_COLOR = { 1, 1, 1, 0.12 }
local HELD_COLOR = { 0.2, 0.8, 0.2, 0.45 }
local CELL_COLOR = { 0, 0, 0, 0.5 }
local CLEAR_COLOR = { 0, 0, 0, 0 } -- a missing border atlas draws nothing
local SLOT_ART_PAD = 2 -- slot background and border extend this far past the icon

local state = RingEditorState.New()
local frame, owner, pollFrame, footer, hint, confirmPanel
local refreshQueued = false  -- an event-driven redraw is waiting for the next frame
local tabs, slots, panelButtons = {}, {}, {}
local bound = false          -- the keys are bound on `owner`
local unbindPending = false  -- the window hid in lockdown; clear the keys at PLAYER_REGEN_ENABLED
local selectedRecord = nil   -- the saved record of the selected ring (survives a rename)
local modeRecord, modeKey = nil, nil -- the ring a move/picker/confirm/Style list is for (record and key)
local confirmKind = nil      -- "clear" or "delete" while the confirm panel is open
local renaming = false       -- the rename box is open
local renameRecord, renameKey = nil, nil -- the ring it is for
local pressed = {}           -- B/Y pressed while the editor was shown (they act on that release)

local function Rings() return ns.Rings end

---------------------------------------------------------------------------
-- Rings (read fresh every time)
---------------------------------------------------------------------------
--- The live (non-retired) rings in list order.
local function LiveRings()
  local list = {}
  local rings = Rings()
  if not rings then return list end
  for _, ring in ipairs(rings.All()) do
    if type(ring) == "table" and not ns.Ring.IsRetired(ring) and type(ring.record) == "table" then
      list[#list + 1] = ring
    end
  end
  return list
end

local function IndexOfRecord(rings, record)
  if not record then return nil end
  for i, ring in ipairs(rings) do
    if ring.record == record then return i end
  end
  return nil
end

local function SelectedRing(rings)
  return state.selected and rings[state.selected] or nil
end

local function SliceCount(ring)
  local slices = ring and ring.record.slices
  return type(slices) == "table" and #slices or 0
end

local function Context(rings)
  local picking = state.mode == "picker"
  return {
    ringCount = #rings,
    filled = SliceCount(SelectedRing(rings)),
    maxRings = ns.RingData.MAX_RINGS,
    rowCount = picking and Internal.AddPickerRowCount() or 0,
  }
end

local function Select(rings, index)
  RingEditorState.SetSelected(state, index)
  selectedRecord = index and rings[index] and rings[index].record or nil
end

local function SetModeTarget(ring)
  modeRecord = ring and ring.record or nil
  modeKey = ring and ring.key or nil
end

local function ToBrowse()
  if state.mode ~= "browse" then RingEditorState.SetMode(state, "browse") end
  SetModeTarget(nil)
  confirmKind = nil
  Internal.CloseStyleList()
  Internal.ResetAddPicker()
end

local function Print(message)
  if message ~= nil then ns.Print(message) end
end

--- A refusal from the editor (spec 032): red text through RingBarActions.ShowError (read at call
-- time), else chat. A nil message does nothing, as with Print.
local function ShowError(message)
  if message == nil then return end
  local actions = ns.RingBarActions
  if type(actions) == "table" and type(actions.ShowError) == "function" then
    actions.ShowError(message)
  else
    Print(message)
  end
end

--- Closes the rename box (no change). Safe when it isn't open.
local function CloseRename()
  if confirmPanel and confirmPanel.editBox then confirmPanel.editBox:ClearFocus() end
  renaming, renameRecord, renameKey = false, nil, nil
end

---------------------------------------------------------------------------
-- Bindings (out of combat only)
---------------------------------------------------------------------------
local function KeyButtonName(suffix)
  return EDITOR_NAME .. "_" .. suffix
end

-- The action each key has while the editor owns it ("CLICK <button>:LeftButton"), built once so
-- the poll allocates nothing.
for _, binding in ipairs(BINDINGS) do
  binding.action = "CLICK " .. KeyButtonName(binding.suffix) .. ":LeftButton"
end

--- Whether every key still runs the editor's button. Other UI (Blizzard's binding manager on a
-- focus change, TabSwitch, popups) sets the same keys on its own owner while the editor stays up,
-- and the last one set wins. Without GetBindingAction, assume yes.
local function OwnsKeys()
  local getAction = GetBindingAction
  if type(getAction) ~= "function" then return true end
  for _, binding in ipairs(BINDINGS) do
    if getAction(binding.key, true) ~= binding.action then return false end
  end
  return true
end

local Poll -- forward declaration (Bind starts it)

local function Bind()
  if InCombatLockdown() or not owner then return end
  ClearOverrideBindings(owner)
  for _, binding in ipairs(BINDINGS) do
    SetOverrideBindingClick(owner, true, binding.key, KeyButtonName(binding.suffix), "LeftButton")
  end
  if not bound then
    pollFrame.since = 0
    pollFrame:SetScript("OnUpdate", Poll)
  end
  bound = true
  unbindPending = false
end

local function Unbind()
  if not owner then return end
  pollFrame:SetScript("OnUpdate", nil)
  if InCombatLockdown() then
    unbindPending = bound
    return
  end
  ClearOverrideBindings(owner)
  bound = false
  unbindPending = false
end

--- While bound, every POLL_INTERVAL seconds: re-take the keys when another owner took one. Skipped
-- in lockdown (the editor closes at PLAYER_REGEN_DISABLED anyway).
Poll = function(self, elapsed)
  self.since = self.since + (type(elapsed) == "number" and elapsed or 0)
  if self.since < POLL_INTERVAL then return end
  self.since = 0
  if not bound or InCombatLockdown() or not frame:IsShown() then return end
  if not OwnsKeys() then Bind() end
end

---------------------------------------------------------------------------
-- Drawing
---------------------------------------------------------------------------
local function SetColor(texture, color)
  texture:SetColorTexture(color[1], color[2], color[3], color[4])
end

--- `atlas` on `texture` when this client knows it (C_Texture.GetAtlasInfo, guarded like the
-- footer's check), otherwise the flat `color`. Returns true when the atlas was used.
local function SetArt(texture, atlas, color)
  if type(atlas) == "string" and ControllerUI.HasAtlas(atlas) then
    texture:SetAtlas(atlas)
    return true
  end
  SetColor(texture, color)
  return false
end
RingEditor.SetArt = SetArt -- for tests (and T2/T3 drawing)

--- A texture on `parent` for `layer` with Blizzard `atlas` (flat `color` when the atlas is
-- missing). `add` draws it additively, like Blizzard's glow and highlight art.
local function NewArt(parent, layer, atlas, color, add)
  local texture = parent:CreateTexture(nil, layer)
  SetArt(texture, atlas, color)
  if add and texture.SetBlendMode then texture:SetBlendMode("ADD") end
  return texture
end

---------------------------------------------------------------------------
-- Focus and mouse-over looks (spec 024)
---------------------------------------------------------------------------
-- A row or slot has one texture for both focus and mouse-over (a band on rows, the gold glow on slots),
-- shown while `control.focusLook` or `control.hovered` is set, so the two never stack:
--  * focusLook: set only by the draw that owns the control (DrawFocusLooks below for the ring rows,
--    slots and panel buttons, RingEditorAddPicker.lua's for its rows). It's on only in controller mode
--    (ControllerUI.IsGamepadStyle, asked at every draw), on the focused control, while it's visible.
--  * hovered: set only by the control's own OnEnter, and cleared by its OnLeave and OnHide. Code that
--    hides the control clears it too, as does the window's OnHide, so nothing depends on the client
--    running OnLeave or OnHide. A redraw never clears it.
-- These scripts only change how our own unprotected frames look. They never touch focus, the state or
-- another control. Bands and glows are textures, so they take no mouse; the arrows have the mouse off.
-- The panel buttons keep their template's own mouse-over (we add no hover scripts to them). Their focus
-- look locks that mouse-over art on with LockHighlight (DrawButtonLook); the flat ones show a band.

--- Shows a row's band for its focus look or its hover.
local function DrawBand(row)
  row.band:SetShown((row.focusLook or row.hovered) and true or false)
end

--- Shows a slot's gold glow for its focus look or its hover.
local function DrawGlow(slot)
  slot.focus:SetShown((slot.focusLook or slot.hovered) and true or false)
end

--- A panel button's focus look: locked on while it has the focus look and is enabled (a disabled Clear
-- ring gets only the arrow). The template's button locks its own mouse-over art; LockHighlight and
-- UnlockHighlight are called only when the lock changes (`lockedLook` holds it), so a redraw never
-- unlocks a button the mouse is over. The flat button shows its band instead. Call after SetEnabled.
local function DrawButtonLook(button)
  local locked = (button.focusLook and button:IsEnabled()) and true or false
  if not button.templated then
    button.band:SetShown(locked)
    return
  end
  if (button.lockedLook or false) == locked then return end
  button.lockedLook = locked
  if locked then button:LockHighlight() else button:UnlockHighlight() end
end

--- Sets or clears a control's hover flag and redraws its look with `drawLook`.
local function SetHovered(control, hovered, drawLook)
  control.hovered = hovered and true or nil
  drawLook(control)
end

--- Gives `control` its mouse-over: OnEnter, OnLeave and OnHide only set or clear its hover flag and
-- redraw its look with `drawLook`. Call once, when the control is made (it has none of these scripts).
local function AddHover(control, drawLook)
  control:SetScript("OnEnter", function() SetHovered(control, true, drawLook) end)
  control:SetScript("OnLeave", function() SetHovered(control, false, drawLook) end)
  control:SetScript("OnHide", function() SetHovered(control, false, drawLook) end)
end

--- Forgets a control's hover and redraws its look. For code that hides it.
local function ClearHover(control, drawLook)
  SetHovered(control, false, drawLook)
end

--- Forgets a control's focus look and hover, and redraws it. For when the window or a panel hides.
local function ClearLook(control, drawLook)
  control.focusLook = nil
  SetHovered(control, false, drawLook)
end

--- The selected ring's icon in the window's portrait, or the fallback icon with no ring selected.
-- Only on the templated window (the flat fallback has no portrait).
local function DrawPortrait(rings)
  if not frame.templated or type(frame.SetPortraitToAsset) ~= "function" then return end
  local ring = SelectedRing(rings)
  frame:SetPortraitToAsset(ring and Rings().WantedIcon(ring.record) or FALLBACK_PORTRAIT_ICON)
end

--- The tabs' text, icons and selected border. Their focus look is drawn by DrawFocusLooks.
local function DrawTabs(rings)
  local count = #rings
  local shown = RingEditorState.TabCount(Context(rings))
  local wanted = Rings().WantedIcon
  for i, tab in ipairs(tabs) do
    if i <= count then
      tab.label:SetText(rings[i].names.display)
      tab.icon:SetTexture(wanted(rings[i].record))
      tab.icon:Show()
      tab.plus:Hide()
      tab:Show()
    elseif i == count + 1 and i <= shown then
      tab.label:SetText(RingEditor.ADD_RING_TEXT)
      tab.icon:Hide()
      tab.plus:Show()
      tab:Show()
    else
      tab:Hide()
      ClearHover(tab, DrawBand) -- whether or not the client runs its OnHide (e.g. fewer rings)
    end
    tab.selected:SetShown(i <= count and i == state.selected)
  end
end

local function DrawSlot(slot, n, slice)
  slot.number:SetText(tostring(n))
  local info = slice and ns.RingDisplay.EntryInfo(slice)
  if info then
    slot.icon:SetTexture(info.icon)
    slot.icon:Show()
    slot.name:SetText(info.displayName or info.name)
    slot.name:Show()
    slot.plus:Hide()
  else
    slot.icon:Hide()
    slot.name:SetText("")
    slot.name:Hide()
    slot.plus:Show()
  end
end

--- The slots' content and held tint. Their glow is drawn by DrawFocusLooks (and their hover).
local function DrawSlots(ring)
  local slices = ring.record.slices
  local moving = state.mode == "move"
  local dragged = ns.RingEditorDrag.HeldSlot(ring) -- a mouse slice drag (spec 018)
  for n, slot in ipairs(slots) do
    DrawSlot(slot, n, slices[n])
    local held = (moving and state.held == n) or dragged == n
    slot.held:SetShown(held)
    slot.icon:SetAlpha(held and 0.5 or 1)
    slot:Show()
  end
  ns.RingEditorDrag.ShowDropArea(true)
end

--- The panel buttons' enabled state. Their focus look is drawn by DrawFocusLooks, after this.
local function DrawButtons(ring)
  for _, button in ipairs(panelButtons) do
    -- Clear on an empty ring does nothing: disabled (the Blizzard look; a disabled button gets no
    -- click). The flat fallback also dims its label.
    local enabled = not (button.buttonName == "clear" and SliceCount(ring) == 0)
    button:SetEnabled(enabled)
    if not button.templated then button.label:SetAlpha(enabled and 1 or 0.4) end
    button:Show()
    if button.cover then button.cover:SetShown(state.mode == "styleList" and not enabled) end
  end
end

--- Hides the slots, panel buttons and Style row (a picker, confirm panel or the rename box replaces
-- them, or no ring is selected). Their focus looks and the slots' hover go with them, whether or not the
-- client runs their OnHide.
local function HideRightPanel()
  ns.RingEditorDrag.ShowDropArea(false)
  for _, slot in ipairs(slots) do
    slot:Hide()
    ClearLook(slot, DrawGlow)
  end
  for _, button in ipairs(panelButtons) do
    button:Hide()
    if button.cover then button.cover:Hide() end
    ClearLook(button, DrawButtonLook)
  end
  ns.RingEditorStyle.Hide()
end

--- The confirm text for the kind of confirm open, for `ring`.
function RingEditor.ConfirmText(kind, ring)
  local names = ring.names
  if kind == "delete" then
    return "Delete " .. names.display .. "? Its macro " .. names.macro .. " will be deleted too,"
      .. " which empties any action bar slots holding it."
  end
  return "Remove every slice from " .. names.display .. "?"
end

--- Sets a red button's text: SetText on the template's button, the label of the flat fallback.
local function SetButtonText(button, text)
  if button.templated then button:SetText(text) else button.label:SetText(text) end
end

local function DrawConfirm(ring)
  HideRightPanel()
  if renaming then
    confirmPanel.text:SetText("Rename " .. ring.names.display .. " to (1-8 letters or digits):")
    SetButtonText(confirmPanel.ok, RingEditor.RENAME_LABEL)
    confirmPanel.editBox:Show()
  else
    confirmPanel.text:SetText(RingEditor.ConfirmText(confirmKind, ring))
    confirmPanel.message:SetText("")
    SetButtonText(confirmPanel.ok, RingEditor.CONFIRM_LABEL)
    confirmPanel.editBox:Hide()
  end
  confirmPanel:Show()
end

local function RenamePrompts()
  return {
    { key = "A", label = RingEditor.RENAME_LABEL, enabled = true },
    { key = "B", label = RingEditor.CANCEL_LABEL, enabled = true },
  }
end

local function DrawFooter(rings, refreshLook)
  if not ControllerUI.IsGamepadStyle() then
    ControllerUI.HideFooter(footer)
    return
  end
  local prompts = renaming and RenamePrompts() or RingEditorState.Prompts(state, Context(rings))
  ControllerUI.SetFooterPrompts(footer, prompts, refreshLook)
end

-- The window is PICKER_EXTRA_W wider while the old Add slice picker is open. Its TOPLEFT is the anchor, so
-- only the right edge moves. Temporary: spec 033 T8 removes this and the Back button.
local function DrawWindowSize(backShown, wide)
  wide = wide and true or false
  if frame.wide ~= wide then
    frame.wide = wide
    frame:SetWidth(wide and (WIDTH + PICKER_EXTRA_W) or WIDTH)
  end
  frame.backButton:SetShown(backShown)
end

--- The header: the selected ring's icon in slot art, its name on one line and "n/8 Slots Used". Hidden
-- with no ring.
local function DrawHeader(ring)
  local header = frame.header
  header:SetShown(ring ~= nil)
  if not ring then return end
  header.icon:SetTexture(Rings().WantedIcon(ring.record))
  header.name:SetText(ring.names.display)
  header.count:SetText(string.format(WINDOW.header.countFormat, SliceCount(ring), RingEditorState.SLOTS))
end

--- The window control the focus arrow points at, from the state alone, or nil: the control, the arrow's
-- x from its anchor's left edge, whether the arrow goes over the window's border, and the region it's
-- anchored to. Ring rows and "Add ring" (browse mode, area "tabs"), slots (browse mode, area "slots",
-- and the target slot in move mode; anchored to the icon, which an empty slot hides, so the caller
-- checks the slot is visible), and panel buttons (browse mode, area "buttons").
local function FocusedControl()
  local browse = state.mode == "browse"
  if browse and state.area == "tabs" then
    local tab = tabs[state.tab]
    return tab, ROW_ARROW_X, true, tab
  elseif state.mode == "move" or (browse and state.area == "slots") then
    local slot = slots[state.slot]
    return slot, SLOT_ARROW_X, false, slot and slot.icon
  elseif browse and state.area == "buttons" then
    local button = panelButtons[state.button]
    return button, BUTTON_ARROW_X, true, button
  end
  return nil
end

--- The window arrow's frame level: over the border, one above the higher of the border's level (500 in
-- Blizzard's XML) and the focus glow's when the glow has art; else the level above the controls. The
-- border is read, never changed. A template that wasn't usable can still have left its border, so this
-- checks the border itself, not frame.templated.
local function ArrowLevel(overBorder)
  local border = overBorder and frame.NineSlice
  if type(border) == "table" and type(border.GetFrameLevel) == "function" then
    local level = border:GetFrameLevel()
    local glow = frame.glow
    if type(level) == "number" and glow and glow.texture then
      local glowLevel = glow:GetFrameLevel()
      if type(glowLevel) == "number" and glowLevel > level then level = glowLevel end
    end
    if type(level) == "number" then return level + 1 end
  end
  return (frame:GetFrameLevel() or 0) + ARROW_LEVEL_OFFSET
end

--- Draws the window's focus looks: the arrow and the focused control's band, glow or button lock. They
-- show only with the window visible, in controller mode, with the rename box closed, on the control
-- FocusedControl gives, and only while that control is visible. Otherwise the arrow is hidden and
-- stopped. Moving it to another control doesn't restart its movement, and neither does a redraw with
-- the same focus. Runs after the buttons' SetEnabled, so a lock follows Clear ring turning on or off.
local function DrawFocusLooks()
  local target, x, overBorder, anchor
  if frame:IsVisible() and not renaming and ControllerUI.IsGamepadStyle() then
    target, x, overBorder, anchor = FocusedControl()
    if target and not target:IsVisible() then target = nil end
  end
  for _, tab in ipairs(tabs) do
    tab.focusLook = tab == target or nil
    DrawBand(tab)
  end
  for _, slot in ipairs(slots) do
    slot.focusLook = slot == target or nil
    DrawGlow(slot)
  end
  for _, button in ipairs(panelButtons) do
    button.focusLook = button == target or nil
    DrawButtonLook(button)
  end
  local arrow = frame.focusArrow
  if target then
    arrow:ClearAllPoints()
    arrow:SetPoint("LEFT", anchor, "LEFT", x, 0)
    arrow:SetFrameLevel(ArrowLevel(overBorder))
  end
  ChoiceBox.ShowPointer(arrow, target ~= nil)
  if frame.glow then
    RingEditorArt.ShowGlow(frame.glow, frame:IsVisible() and ControllerUI.IsGamepadStyle())
  end
end

--- Clears every focus and mouse-over look in the window and the Add slice picker (arrows, bands, glows,
-- hovers and button locks), and stops the arrows. For the window's OnHide: it relies on no child's
-- OnHide or OnLeave.
local function ClearLooks()
  ChoiceBox.ShowPointer(frame.focusArrow, false)
  if frame.glow then frame.glow:Hide() end
  for _, tab in ipairs(tabs) do ClearLook(tab, DrawBand) end
  for _, slot in ipairs(slots) do ClearLook(slot, DrawGlow) end
  for _, button in ipairs(panelButtons) do ClearLook(button, DrawButtonLook) end
  Internal.ClearAddPickerLooks()
  ns.RingEditorStyle.StopPointer()
end

local function Draw(rings, refreshLook)
  DrawTabs(rings)
  DrawPortrait(rings)
  local ring = SelectedRing(rings)
  local addPicker = Internal.AddPickerFrame()
  if addPicker and (state.mode ~= "picker" or not ring) then addPicker:Hide() end
  local confirming = ring and (renaming or (state.mode == "confirm" and confirmKind))
  if confirmPanel and not confirming then confirmPanel:Hide() end
  if ring and state.mode == "picker" then
    hint:Hide()
    Internal.DrawAddPicker()
  elseif confirming then
    hint:Hide()
    DrawConfirm(ring)
  elseif ring then
    hint:Hide()
    DrawSlots(ring)
    DrawButtons(ring)
    ns.RingEditorStyle.Draw(ring)
  else
    HideRightPanel()
    hint:SetShown(#rings == 0)
  end
  DrawHeader(ring)
  local pickerOpen = ring ~= nil and state.mode == "picker"
  DrawWindowSize(pickerOpen and not renaming, pickerOpen)
  DrawFooter(rings, refreshLook)
  DrawFocusLooks() -- last: every control has been shown or hidden
end

---------------------------------------------------------------------------
-- Keeping the state valid after a change (slash edits, deletes, renames)
---------------------------------------------------------------------------
--- If only one of mode "styleList" and the Style row's list is on (the list closes itself when it's
-- hidden), closes it too, so the keys never go to a hidden list.
local function MatchStyleList()
  if state.mode ~= "styleList" then
    Internal.CloseStyleList()
  elseif not Internal.IsStyleListOpen() then
    ToBrowse()
  end
end

--- Follows the selected record to its new index (a rename keeps the record), clamps the focus,
-- and drops a move/picker/confirm/Style list whose ring changed, went away or (picker) filled up.
local function Sync(rings)
  local index = IndexOfRecord(rings, selectedRecord)
  if index and index ~= state.selected then
    -- Focus on the selected tab moves with it (else a delete above could leave it on Add ring).
    if state.area ~= "tabs" or state.tab == state.selected then state.tab = index end
    state.selected = index
  end
  RingEditorState.Clamp(state, Context(rings))
  MatchStyleList()
  local ring = SelectedRing(rings)
  selectedRecord = ring and ring.record or nil
  if renaming and (not ring or ring.record ~= renameRecord or ring.key ~= renameKey) then
    CloseRename()
  end
  if state.mode == "browse" then
    SetModeTarget(nil)
    confirmKind = nil
    return
  end
  if not ring or ring.record ~= modeRecord or ring.key ~= modeKey
      or (state.mode == "picker" and SliceCount(ring) >= RingEditorState.SLOTS) then
    ToBrowse()
  end
end

--- Redraws the window from the current rings (no-op while hidden). `refreshLook` redraws the
-- footer's key icons even when its prompts didn't change (a controller change).
function RingEditor.Refresh(refreshLook)
  if not frame or not frame:IsShown() then return end
  local rings = LiveRings()
  Sync(rings)
  Draw(rings, refreshLook)
end

-- Rings.OnChange listener: must never raise (a raise would cut the slash command's message).
local function OnRingsChanged(ring)
  if not frame or not frame:IsShown() then return end
  if state.mode ~= "browse" and type(ring) == "table"
      and (ns.Ring.IsRetired(ring) or ring.record == modeRecord or ring.key == modeKey) then
    ToBrowse()
  end
  RingEditor.Refresh()
end

---------------------------------------------------------------------------
-- Actions (from RingEditorState.Handle)
---------------------------------------------------------------------------
local ACTIONS = {}

function ACTIONS.selectTab(action, rings)
  Select(rings, action.index)
end

function ACTIONS.createRing()
  local ok, result = Rings().Create()
  if not ok then
    ShowError(result)
    return
  end
  local rings = LiveRings()
  for i, ring in ipairs(rings) do
    if ring == result then
      Select(rings, i)
      state.area, state.tab = "tabs", i
      return
    end
  end
end

function ACTIONS.pickUp(_, rings)
  SetModeTarget(SelectedRing(rings))
end

function ACTIONS.swap(action, rings)
  local ok, message = Rings().SwapSlots(SelectedRing(rings), action.a, action.b)
  if ok then
    RingEditorState.FocusSlot(state, action.b)
  else
    ShowError(message)
  end
end

function ACTIONS.moveToEnd(action, rings)
  local ring = SelectedRing(rings)
  local last = SliceCount(ring)
  if action.from ~= last then
    local ok, message = Rings().MoveSlot(ring, action.from, last)
    if not ok then
      ShowError(message)
      return
    end
  end
  RingEditorState.FocusSlot(state, last)
end

function ACTIONS.cancelMove()
  SetModeTarget(nil)
end

function ACTIONS.remove(action, rings)
  local ok, message = Rings().RemoveSlot(SelectedRing(rings), action.slot)
  if not ok then ShowError(message) end
end

function ACTIONS.close()
  RingEditor.Close()
end

-- Clear, Delete and Rename (T9). The state has already switched to confirm mode for clear and
-- delete (the state ignores Clear on an empty ring).
local function OpenRename(ring)
  renaming, renameRecord, renameKey = true, ring.record, ring.key
  confirmPanel.message:SetText("")
  confirmPanel.editBox:SetText(ring.id)
  confirmPanel:Show()
  confirmPanel.editBox:Show()
  confirmPanel.editBox:SetFocus()
end

function ACTIONS.pressButton(action, rings)
  local ring = SelectedRing(rings)
  local button = action.button
  if not ring then
    ToBrowse()
  elseif button == "clear" or button == "delete" then
    confirmKind = button
    SetModeTarget(ring)
  elseif button == "rename" then
    OpenRename(ring)
  end
end


function ACTIONS.confirm(_, rings)
  local ring, kind = SelectedRing(rings), confirmKind
  ToBrowse()
  if not ring then return end
  if kind == "clear" then
    local ok, message = Rings().ClearRing(ring)
    if not ok then ShowError(message) end
  elseif kind == "delete" then
    -- The ring's tab goes; Sync then selects the next ring, or the previous, or none.
    local ok, message = Rings().Delete(ring.id)
    if ok then
      Print(message)
      state.area, state.tab = "tabs", state.selected or 1
    else
      ShowError(message)
    end
  end
end

function ACTIONS.cancelConfirm() ToBrowse() end

-- The rename box: A and Enter rename, B and Escape close it.
local function Trim(text)
  return (text:gsub("^%s+", ""):gsub("%s+$", ""))
end

local function SubmitRename(rings)
  local ring = SelectedRing(rings)
  if not ring or ring.record ~= renameRecord or ring.key ~= renameKey then
    CloseRename()
    return
  end
  local ok, message = Rings().Rename(ring.id, Trim(confirmPanel.editBox:GetText()))
  if ok then
    CloseRename()
    Print(message)
  else
    confirmPanel.message:SetText(message or "")
  end
end

local function RenameInput(input, rings)
  if input == "A" then
    SubmitRename(rings)
  elseif input == "B" then
    CloseRename()
  end
end

local function RunAction(action, rings)
  local fn = type(action) == "table" and ACTIONS[action.name]
  if fn then fn(action, rings) end
end

--- One controller input ("A", "B", "X", "Y", "LB", "RB", "UP", "DOWN", "LEFT", "RIGHT"). Ignored
-- while hidden or in combat.
function RingEditor.Handle(input)
  ns.RingEditorDrag.StopSliceDrag() -- any controller press cancels a mouse slice drag (spec 018)
  if not frame or not frame:IsShown() or InCombatLockdown() then return end
  local rings = LiveRings()
  Sync(rings)
  if renaming then
    RenameInput(input, rings)
    RingEditor.Refresh()
    return
  end
  local action = RingEditorState.Handle(state, input, Context(rings))
  -- The state may have moved the selection (LB/RB, A or Y on a tab): follow it before any edit.
  local selected = SelectedRing(rings)
  selectedRecord = selected and selected.record or nil
  if action then RunAction(action, rings) end
  RingEditor.Refresh()
end

--- A mouse click on a tab, slot or panel button: focus it and act like A. During a move, a slot
-- click drops there and any other click cancels the move first. In browse, a slot or tab click
-- with something on the game cursor is a drop (spec 018, RingEditorDrag.lua), never "select / open
-- the Add picker". With the Style row's list open, every click goes to RingEditorStyle.ListClick
-- first, so none is a drop.
local function OnMouseClick(area, index)
  if not frame or not frame:IsShown() or InCombatLockdown() or renaming then return end
  if state.mode == "styleList" then
    ns.RingEditorStyle.ListClick(area, index)
    return
  end
  if area == "styleChoice" or area == "styleBlocked" then return end -- only with the list open
  if state.mode == "browse" and (area == "slots" or area == "tabs")
      and ns.RingEditorDrag.Drop(area, index) then return end
  if state.mode == "move" then
    if area == "slots" then
      state.slot = index
      RingEditor.Handle("A")
      return
    end
    RingEditor.Handle("B")
  elseif state.mode ~= "browse" then
    return
  end
  if area == "style" then
    ns.RingEditorStyle.Click(index) -- index is the step (-1 or 1)
    return
  elseif area == "styleBox" then
    ns.RingEditorStyle.BoxClick()
    return
  end
  if area == "tabs" and index > RingEditorState.TabCount(Context(LiveRings())) then return end
  state.area = area
  if area == "tabs" then
    state.tab = index
  elseif area == "slots" then
    state.slot = index
  else
    state.button = index
  end
  RingEditor.Handle("A")
end

--- A mouse click on the confirm panel's buttons, or Enter in the rename box: acts like A or B.
local function OnConfirmClick(input)
  if not frame or not frame:IsShown() or InCombatLockdown() then return end
  if state.mode == "confirm" or renaming then RingEditor.Handle(input) end
end

---------------------------------------------------------------------------
-- Frames (created once, on the first Open, out of combat)
---------------------------------------------------------------------------
--- CreateFrame with a Blizzard `template`; if that raises (the template is missing on this
-- client), a plain frame of the same type and name instead (ControllerUI.TryCreateFrame).
-- `templated` on the result says which one it is, so drawing code can use the template's art or
-- the flat fallback.
local function NewFromTemplate(frameType, name, parent, template)
  local made, templated = ControllerUI.TryCreateFrame(frameType, name, parent, template, nil)
  made.templated = templated == true
  return made
end
RingEditor.NewFromTemplate = NewFromTemplate -- for tests (and T2/T3)

--- The flat cell of spec 011: a dark background, with no focus art. The fallback builder for the red
-- buttons (panel, confirm and Back buttons) when the button template is missing, and for the Add slice
-- tabs when theirs is.
local function NewCell(parent, width, height)
  local cell = CreateFrame("Button", nil, parent)
  cell:SetSize(width, height)
  cell.bg = cell:CreateTexture(nil, "BACKGROUND")
  cell.bg:SetAllPoints()
  SetColor(cell.bg, CELL_COLOR)
  return cell
end

---------------------------------------------------------------------------
-- The private table shared with RingEditorAddPicker.lua, RingEditorPlace.lua, RingEditorDrag.lua and
-- RingEditorStyle.lua (loaded right after this file)
---------------------------------------------------------------------------
-- Changing values (the state is replaced on Open, the window is made on the first Open, the mode
-- target changes all the time) are read through functions, never copied by the other files. The
-- other files add their own entries to this table at load time and read these at call time.
Internal.State = function() return state end
Internal.Frame = function() return frame end
Internal.Slots = function() return slots end
Internal.Context = Context
Internal.OnMouseClick = OnMouseClick
Internal.GRID_WIDTH = GRID_W
Internal.Rings = Rings
Internal.LiveRings = LiveRings
Internal.SelectedRing = SelectedRing
Internal.SliceCount = SliceCount
Internal.Sync = Sync
Internal.ToBrowse = ToBrowse
Internal.SetModeTarget = SetModeTarget
Internal.ModeTarget = function() return modeRecord, modeKey end -- for tests
Internal.Print = Print
Internal.ShowError = ShowError
Internal.RunAction = RunAction
Internal.HideRightPanel = HideRightPanel
Internal.NewArt = NewArt
Internal.NewCell = NewCell
Internal.SetColor = SetColor
Internal.ACTIONS = ACTIONS
Internal.WIDTH, Internal.GRID_X, Internal.GRID_Y = WIDTH, GRID_X, GRID_Y
Internal.CELL_X, Internal.CELL_Y = CELL_X, CELL_Y
Internal.PICKER_WIDTH = WIDTH - GRID_X - 16 + PICKER_EXTRA_W
Internal.SLOT_SIZE, Internal.SLOT_GAP = SLOT_SIZE, SLOT_GAP
Internal.CELL_COLOR, Internal.SELECTED_COLOR = CELL_COLOR, SELECTED_COLOR
-- Focus and mouse-over looks (spec 024, see "Focus and mouse-over looks" above).
Internal.ROW_ARROW_X = ROW_ARROW_X
Internal.DrawBand = DrawBand
Internal.AddHover = AddHover
Internal.ClearHover = ClearHover
Internal.ClearLook = ClearLook

-- A ring tab is a list row on the tab inset (which supplies the background): the gray band for focus
-- and mouse-over (BACKGROUND, so under the selected border, icon, plus sign and text), and the
-- selected-row border, which shows with the band. The label is one line, as wide as the row's text
-- area (the name is cut, not wrapped).
local function NewTab(i)
  local tab = CreateFrame("Button", nil, frame)
  tab:SetSize(TAB_W, TAB_H)
  tab:SetPoint("TOPLEFT", frame, "TOPLEFT", TAB_X, TAB_Y - (i - 1) * (TAB_H + TAB_GAP))
  tab.band = ChoiceBox.NewBand(tab, "BACKGROUND")
  tab.selected = NewArt(tab, "BORDER", ROW_SELECTED_ATLAS, SELECTED_COLOR, true)
  tab.selected:SetAllPoints()
  tab.selected:Hide()
  AddHover(tab, DrawBand)
  tab.icon = tab:CreateTexture(nil, "ARTWORK")
  tab.icon:SetSize(TAB_H - 6, TAB_H - 6)
  tab.icon:SetPoint("LEFT", tab, "LEFT", 3, 0)
  tab.plus = tab:CreateFontString(nil, "ARTWORK", "GameFontNormalLarge")
  tab.plus:SetPoint("CENTER", tab.icon, "CENTER", 0, 0)
  tab.plus:SetText("+")
  tab.label = tab:CreateFontString(nil, "ARTWORK", "GameFontNormal")
  tab.label:SetPoint("LEFT", tab, "LEFT", TAB_H + 4, 0)
  tab.label:SetWidth(TAB_W - TAB_H - 8)
  tab.label:SetMaxLines(1)
  tab.label:SetJustifyH("LEFT")
  tab:SetScript("OnClick", function() OnMouseClick("tabs", i) end)
  tab:SetScript("OnReceiveDrag", function() ns.RingEditorDrag.Drop("tabs", i) end)
  tab:RegisterForDrag("LeftButton") -- a ring tab drag puts its macro on the cursor (spec 018)
  tab:SetScript("OnDragStart", function() ns.RingEditorDrag.StartTabDrag(i) end)
  tab:SetScript("OnDragStop", function() ns.RingEditorDrag.EndTabDrag(i) end)
  return tab
end

--- A slot's gold glow (`slot.focus`), for its focus and its mouse-over: the icon frame's mouse-over
-- art, drawn ADD, hugging the icon like the border (flat FOCUS_COLOR when the atlas is missing).
local function NewSlotGlow(slot)
  slot.focus = NewArt(slot, "OVERLAY", FOCUS_SLOT_ATLAS, FOCUS_COLOR, true)
  slot.focus:SetPoint("TOPLEFT", slot.icon, "TOPLEFT", -SLOT_ART_PAD, SLOT_ART_PAD)
  slot.focus:SetPoint("BOTTOMRIGHT", slot.icon, "BOTTOMRIGHT", SLOT_ART_PAD, -SLOT_ART_PAD)
  slot.focus:Hide()
end

-- A slot is a plain Button (no action-button template) with Blizzard slot art around its icon: the
-- empty-slot background under it and the icon frame over it, plus a dim backdrop for the whole cell
-- so the name reads. Focus and mouse-over are the frame's glow around the icon only (one texture, so
-- they never stack; the whole slot is the hover area); held stays the green tint.
local function NewSlot(n)
  local slot = CreateFrame("Button", nil, frame)
  slot:SetSize(SLOT_SIZE, SLOT_SIZE)
  local col, row = (n - 1) % RingEditorState.COLUMNS, math.floor((n - 1) / RingEditorState.COLUMNS)
  slot:SetPoint("TOPLEFT", frame, "TOPLEFT", CELL_X + col * (SLOT_SIZE + SLOT_GAP),
    CELL_Y - row * (SLOT_SIZE + SLOT_GAP))
  slot.bg = slot:CreateTexture(nil, "BACKGROUND")
  slot.bg:SetAllPoints()
  SetColor(slot.bg, CELL_COLOR)
  slot.held = slot:CreateTexture(nil, "BORDER", nil, 1) -- above the slot art
  slot.held:SetAllPoints()
  SetColor(slot.held, HELD_COLOR)
  slot.held:Hide()
  slot.icon = slot:CreateTexture(nil, "ARTWORK")
  slot.icon:SetSize(ICON_SIZE, ICON_SIZE)
  slot.icon:SetPoint("TOP", slot, "TOP", 0, -14)
  slot.artBackground = NewArt(slot, "BORDER", SLOT_BACKGROUND_ATLAS, CELL_COLOR)
  slot.artBorder = NewArt(slot, "OVERLAY", SLOT_BORDER_ATLAS, CLEAR_COLOR)
  for _, art in ipairs({ slot.artBackground, slot.artBorder }) do
    art:SetPoint("TOPLEFT", slot.icon, "TOPLEFT", -SLOT_ART_PAD, SLOT_ART_PAD)
    art:SetPoint("BOTTOMRIGHT", slot.icon, "BOTTOMRIGHT", SLOT_ART_PAD, -SLOT_ART_PAD)
  end
  NewSlotGlow(slot)
  AddHover(slot, DrawGlow)
  slot.number = slot:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  slot.number:SetPoint("TOPLEFT", slot, "TOPLEFT", 4, -4)
  slot.plus = slot:CreateFontString(nil, "ARTWORK", "GameFontNormalHuge")
  slot.plus:SetPoint("CENTER", slot.icon, "CENTER", 0, 0)
  slot.plus:SetText("+")
  slot.name = slot:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
  slot.name:SetPoint("BOTTOM", slot, "BOTTOM", 0, 6)
  slot.name:SetWidth(SLOT_SIZE - 6)
  slot.name:SetMaxLines(1)
  slot:SetScript("OnClick", function() OnMouseClick("slots", n) end)
  slot:SetScript("OnReceiveDrag", function() ns.RingEditorDrag.Drop("slots", n) end)
  slot:RegisterForDrag("LeftButton")
  slot:SetScript("OnDragStart", function() ns.RingEditorDrag.StartSliceDrag(n) end)
  slot:SetScript("OnDragStop", function() ns.RingEditorDrag.EndSliceDrag() end)
  return slot
end

-- A red button is a UIPanelButtonTemplate button (its own fonts, mouse-over and disabled art, and its own
-- scripts, which are never replaced or run from here); `label` is its text. With the template missing
-- it is the flat cell. A nil `width` fits the text (RingEditorArt.ButtonWidth). Used by the panel buttons,
-- the confirm panel's buttons and the Back button. It has no focus art: NewPanelButton adds the panel
-- buttons' focus look.
local function NewRedButton(parent, width, height, text)
  local button = NewFromTemplate("Button", nil, parent, BUTTON_TEMPLATE)
  local label = button.templated and type(button.GetFontString) == "function" and button:GetFontString()
  if label then
    button:SetText(text)
    width = width or RingEditorArt.ButtonWidth(label:GetStringWidth())
    button:SetSize(width, height)
    button.label = label
    -- The template's ButtonText has no width limit: keep long labels inside the button.
    label:SetWidth(width - 8)
    label:SetMaxLines(2)
  else
    -- Not usable: drop it (it may have applied some art) for today's flat cell.
    button:Hide()
    button = NewCell(parent, width or 0, height)
    button.label = button:CreateFontString(nil, "ARTWORK", "GameFontNormal")
    button.label:SetPoint("CENTER", button, "CENTER", 0, 0)
    button.label:SetText(text)
    width = width or RingEditorArt.ButtonWidth(button.label:GetStringWidth())
    button:SetWidth(width)
    button.label:SetWidth(width - 4)
    button.templated = false
  end
  return button
end

local function NewPanelButton(i, name)
  local label = name == "delete" and ns.RingBarLayout.Text(_G, "DELETE", RingEditor.BUTTON_LABELS.delete)
    or RingEditor.BUTTON_LABELS[name]
  local button = NewRedButton(frame, nil, BUTTON_H, label)
  local strip = WINDOW.strip
  if i == #RingEditorState.BUTTONS then
    button:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", strip.right, strip.bottom)
  elseif panelButtons[i - 1] then
    button:SetPoint("BOTTOMLEFT", panelButtons[i - 1], "BOTTOMRIGHT", strip.gap, 0)
  else
    button:SetPoint("BOTTOMLEFT", frame, "BOTTOMLEFT", strip.left, strip.bottom)
  end
  button.buttonName = name
  -- The flat button's focus look (DrawButtonLook): the gray band, over its background and under its
  -- label. The template's button uses its own mouse-over art instead.
  if not button.templated then button.band = ChoiceBox.NewBand(button, "BACKGROUND", 1) end
  button:SetScript("OnClick", function() OnMouseClick("buttons", i) end)
  if name == "clear" then
    -- Clear is disabled on an empty ring, and a disabled button gets no click. So with the Style
    -- row's list open, this invisible button over it takes the click that closes the list.
    local cover = CreateFrame("Button", nil, frame)
    cover:SetAllPoints(button)
    cover:SetFrameLevel(button:GetFrameLevel() + 1)
    cover:EnableMouse(true)
    cover:SetScript("OnClick", function()
      if state.mode == "styleList" then OnMouseClick("buttons", i) end
    end)
    cover:Hide()
    button.cover = cover
  end
  return button
end

local CONFIRM_W, CONFIRM_BUTTON_W = WIDTH - GRID_X - 16, 120
local CONFIRM_TEXT_W = CONFIRM_W - 2 * CONFIRM_PAD
local EDIT_H, EDIT_H_FLAT = 20, 26 -- the template's border art is 20 high

local function NewConfirmButton(x, input, text)
  local button = NewRedButton(confirmPanel, CONFIRM_BUTTON_W, 28, text)
  button:SetPoint("TOPLEFT", confirmPanel, "TOPLEFT", x, -150)
  button:SetScript("OnClick", function() OnConfirmClick(input) end)
  return button
end

-- The rename box. The Blizzard template keeps its own Tab, focus-highlight scripts and Escape (clear
-- focus), but Escape, Enter and text changes are replaced with ours (SetScript replaces; the
-- Escape one also clears the focus, through CloseRename). Without the template: a plain EditBox
-- with a font (it can't hold text without one) and a flat background.
local function NewEditBox()
  local box = NewFromTemplate("EditBox", nil, confirmPanel, INPUT_TEMPLATE)
  box:SetAutoFocus(false)
  box:SetMultiLine(false)
  box:SetMaxLetters(ns.RingData.MAX_ID_LENGTH)
  if box.templated then
    -- The border art's left edge sticks out 5 pixels to the left of the box.
    box:SetSize(160, EDIT_H)
    box:SetPoint("TOPLEFT", confirmPanel, "TOPLEFT", CONFIRM_PAD + 5, -64)
  else
    box:SetSize(160, EDIT_H_FLAT)
    box:SetPoint("TOPLEFT", confirmPanel, "TOPLEFT", CONFIRM_PAD, -64)
    box:SetFontObject("GameFontHighlight")
    local bg = box:CreateTexture(nil, "BACKGROUND")
    bg:SetAllPoints()
    SetColor(bg, CELL_COLOR)
  end
  box:SetScript("OnTextChanged", function(_, userInput)
    if userInput then confirmPanel.message:SetText("") end
  end)
  box:SetScript("OnEnterPressed", function() OnConfirmClick("A") end)
  box:SetScript("OnEscapePressed", function() OnConfirmClick("B") end)
  box:Hide()
  return box
end

--- The panel art behind the confirm text: InsetFrameTemplate, or a flat background. One frame level
-- below the panel, so the panel's own text (drawn at its level) shows above it.
local function NewConfirmArt()
  local art = NewFromTemplate("Frame", nil, confirmPanel, INSET_TEMPLATE)
  art:SetAllPoints()
  art:SetFrameLevel(math.max(0, confirmPanel:GetFrameLevel() - 1))
  if not art.templated then
    art.bg = art:CreateTexture(nil, "BACKGROUND")
    art.bg:SetAllPoints()
    SetColor(art.bg, CELL_COLOR)
  end
  confirmPanel.art = art
end

-- The confirm panel sits this many levels above the window: over the window's controls and focus arrow.
local CONFIRM_LEVEL_OFFSET = 6

-- The Clear/Delete confirm and the rename box: one panel over the grid.
local function NewConfirmPanel()
  confirmPanel = CreateFrame("Frame", nil, frame)
  -- Set before its children exist, so they are made above it (parent + 1).
  confirmPanel:SetFrameLevel((frame:GetFrameLevel() or 0) + CONFIRM_LEVEL_OFFSET)
  confirmPanel:SetPoint("TOPLEFT", frame, "TOPLEFT", GRID_X, GRID_Y)
  confirmPanel:SetSize(CONFIRM_W, 200)
  confirmPanel:EnableMouse(true)
  NewConfirmArt()
  confirmPanel.text = confirmPanel:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
  confirmPanel.text:SetPoint("TOPLEFT", confirmPanel, "TOPLEFT", CONFIRM_PAD, -CONFIRM_PAD)
  confirmPanel.text:SetWidth(CONFIRM_TEXT_W)
  confirmPanel.text:SetJustifyH("LEFT")
  confirmPanel.message = confirmPanel:CreateFontString(nil, "ARTWORK", "GameFontNormalSmall")
  confirmPanel.message:SetPoint("TOPLEFT", confirmPanel, "TOPLEFT", CONFIRM_PAD, -98)
  confirmPanel.message:SetWidth(CONFIRM_TEXT_W)
  confirmPanel.message:SetJustifyH("LEFT")
  confirmPanel.editBox = NewEditBox()
  confirmPanel.ok = NewConfirmButton(CONFIRM_PAD, "A", RingEditor.CONFIRM_LABEL)
  confirmPanel.cancel = NewConfirmButton(CONFIRM_PAD + CONFIRM_BUTTON_W + 8, "B", RingEditor.CANCEL_LABEL)
  confirmPanel:Hide()
end

local function NewKeyButtons()
  owner = CreateFrame("Frame", nil, frame)
  owner:EnableMouse(false)
  pollFrame = CreateFrame("Frame", nil, frame)
  pollFrame:EnableMouse(false)
  pollFrame.since = 0
  for _, binding in ipairs(BINDINGS) do
    local button = CreateFrame("Button", KeyButtonName(binding.suffix), owner)
    button:SetSize(1, 1)
    button:SetAlpha(0)
    button:EnableMouse(false)
    -- Act once: on the press, except B and Y on the release, so a B that closes the editor doesn't
    -- leave its release to Blizzard. B and Y act only on a release whose press the editor also got:
    -- a release whose press went to another window (the editor opened in between) must not close
    -- the editor (B) or place (Y).
    local input = binding.input
    if input == "B" or input == "Y" then
      button:RegisterForClicks("AnyDown", "AnyUp")
      button:SetScript("OnClick", function(_, _, down)
        if down then
          pressed[input] = true
        elseif pressed[input] then
          pressed[input] = nil
          RingEditor.Handle(input)
        end
      end)
    else
      button:RegisterForClicks("AnyDown")
      button:SetScript("OnClick", function() RingEditor.Handle(input) end)
    end
  end
end

local function CloseClicked() RingEditor.Close() end

--- The flat window art from spec 011 (the fallback when the window template is missing): dark
-- background, gold top edge, a title font string and a text "X" close button.
local function NewWindowArt()
  local bg = frame:CreateTexture(nil, "BACKGROUND")
  bg:SetAllPoints()
  bg:SetColorTexture(0.05, 0.05, 0.07, 0.94)
  local edge = frame:CreateTexture(nil, "BORDER")
  edge:SetPoint("TOPLEFT", frame, "TOPLEFT", 0, 0)
  edge:SetPoint("TOPRIGHT", frame, "TOPRIGHT", 0, 0)
  edge:SetHeight(2)
  edge:SetColorTexture(1, 0.82, 0, 0.6)
  local title = frame:CreateFontString(nil, "ARTWORK", "GameFontNormalLarge")
  title:SetPoint("TOP", frame, "TOP", 0, -14)
  title:SetText(RingEditor.TITLE)
  local close = CreateFrame("Button", nil, frame)
  close:SetSize(24, 24)
  close:SetPoint("TOPRIGHT", frame, "TOPRIGHT", -6, -6)
  close.label = close:CreateFontString(nil, "ARTWORK", "GameFontNormal")
  close.label:SetPoint("CENTER", close, "CENTER", 0, 0)
  close.label:SetText("X")
  close:SetScript("OnClick", CloseClicked)
  frame.closeButton = close
end

--- The template's title, close button and portrait. Its close button's own OnClick would hand the
-- window to the UI panel manager: it is replaced (SetScript, not HookScript) so a click only runs
-- RingEditor.Close(). The template's full-size Inset is hidden (the tabs get their own inset).
local function UseTemplateArt()
  frame:SetTitle(RingEditor.TITLE)
  frame.CloseButton:SetScript("OnClick", CloseClicked)
  frame.closeButton = frame.CloseButton
  if frame.Inset then frame.Inset:Hide() end
end

--- Whether the template gave the window everything this file uses. A client whose template lacks
-- one of them gets the flat art instead (the template's own art then stays under it).
local function TemplateArtUsable()
  return frame.templated and type(frame.SetTitle) == "function"
    and type(frame.SetPortraitToAsset) == "function" and type(frame.CloseButton) == "table"
    and type(frame.CloseButton.SetScript) == "function"
end

--- A template that applied but lacks something this file uses: its leftover pieces must not act.
-- Its close button (if any) gets our OnClick, so it can never hand the window to the UI panel
-- manager, and is hidden with the template's Inset; the flat art is drawn instead.
local function DisarmTemplate()
  local close, inset = frame.CloseButton, frame.Inset
  if type(close) == "table" then
    if type(close.SetScript) == "function" then close:SetScript("OnClick", CloseClicked) end
    if type(close.Hide) == "function" then close:Hide() end
  end
  if type(inset) == "table" and type(inset.Hide) == "function" then inset:Hide() end
  frame.templated = false
end

--- The ring list's panel: InsetFrameTemplate, or a plain frame with a flat background. At the
-- window's own frame level, so the tabs (children of the window) draw above it.
local function NewTabInset()
  local inset = NewFromTemplate("Frame", nil, frame, INSET_TEMPLATE)
  inset:SetPoint("TOPLEFT", frame, "TOPLEFT", INSET_X, INSET_Y)
  inset:SetSize(INSET_W, INSET_H)
  inset:SetFrameLevel(frame:GetFrameLevel())
  if not inset.templated then
    inset.bg = inset:CreateTexture(nil, "BACKGROUND")
    inset.bg:SetAllPoints()
    SetColor(inset.bg, CELL_COLOR)
  end
  frame.tabInset = inset
end

--- The header's frame: a mouse-off child holding the icon in slot art, the name and the slot count.
local function NewHeader()
  local at = WINDOW.header
  local header = CreateFrame("Frame", nil, frame)
  header:EnableMouse(false)
  header:SetSize(at.nameX - at.iconX + at.nameW, at.iconSize)
  header:SetPoint("TOPLEFT", frame, "TOPLEFT", at.iconX, at.iconY)
  header.background = NewArt(header, "BACKGROUND", SLOT_BACKGROUND_ATLAS, CELL_COLOR)
  header.icon = header:CreateTexture(nil, "ARTWORK")
  header.icon:SetSize(at.iconSize, at.iconSize)
  header.icon:SetPoint("TOPLEFT", header, "TOPLEFT", 0, 0)
  header.border = NewArt(header, "OVERLAY", SLOT_BORDER_ATLAS, CLEAR_COLOR)
  for _, art in ipairs({ header.background, header.border }) do
    art:SetPoint("TOPLEFT", header.icon, "TOPLEFT", -SLOT_ART_PAD, SLOT_ART_PAD)
    art:SetPoint("BOTTOMRIGHT", header.icon, "BOTTOMRIGHT", SLOT_ART_PAD, -SLOT_ART_PAD)
  end
  header.name = header:CreateFontString(nil, "ARTWORK", at.nameFont)
  header.name:SetPoint("TOPLEFT", frame, "TOPLEFT", at.nameX, at.nameY)
  header.name:SetWidth(at.nameW)
  header.name:SetMaxLines(1)
  header.name:SetJustifyH("LEFT")
  header.count = header:CreateFontString(nil, "ARTWORK", at.countFont)
  header.count:SetPoint("TOPLEFT", header.name, "BOTTOMLEFT", 0, -at.countGap)
  header.count:SetJustifyH("LEFT")
  header:Hide()
  frame.header = header
end

local function NewHint()
  hint = frame:CreateFontString(nil, "ARTWORK", WINDOW.hintFont)
  -- The right pane's centre: the grid inset's width, the list inset's height.
  hint:SetPoint("CENTER", frame, "TOPLEFT", GRID_X + GRID_W / 2, INSET_Y - INSET_H / 2)
  hint:SetWidth(GRID_W - 16)
  hint:SetText(RingEditor.HINT_TEXT)
  hint:Hide()
end

-- Escape: Blizzard's CloseSpecialWindows hides every shown frame named in UISpecialFrames. Adds `name`
-- once. Only for unprotected frames.
local function AddToSpecialFrames(name)
  local list = UISpecialFrames
  if type(list) ~= "table" then return end
  for _, listed in ipairs(list) do
    if listed == name then return end
  end
  -- The one write into a Blizzard table in the editor files (the documented way to get Escape).
  list[#list + 1] = name -- luacheck: ignore 122
end
Internal.AddToSpecialFrames = AddToSpecialFrames

-- Not made when the window has no border (the flat fallback).
local function NewFocusGlow()
  local border = frame.NineSlice
  if frame.templated and type(border) == "table" and type(border.GetFrameLevel) == "function" then
    frame.glow = RingEditorArt.NewFocusGlow(frame, border, WINDOW.glow)
  end
end

local function ClearPressed()
  pressed.B, pressed.Y = nil, nil
end

--- Also after Alt-Z, when the window comes back with no redraw: the focus look comes back only on a
-- visible control that still has the focus.
local function OnShow()
  RingEditorArt.PlaySound(WINDOW.sounds.open)
  ClearPressed()
  Bind()
  DrawFocusLooks()
  ns.RingEditorStyle.DrawPointer()
end

--- Also runs when only a parent hides (Alt-Z). Every look is cleared last, even if ToBrowse raises (it
-- closes the Style list, which redraws its pointer): then the Add picker is still reset too, and the
-- error is raised again at the end. The state keeps its area, tab, slot, button and selected ring:
-- ShowAfterPlacing relies on that.
local function OnHide()
  RingEditorArt.PlaySound(WINDOW.sounds.close)
  ns.RingEditorDrag.StopSliceDrag() -- no change (spec 018)
  ClearPressed()
  Unbind()
  CloseRename()
  local ok, message = pcall(ToBrowse)
  if not ok then pcall(Internal.ResetAddPicker) end
  if footer then ControllerUI.HideFooter(footer) end
  ClearLooks()
  if not ok then error(message, 0) end
end

-- The mouse way out of the Add picker: a click does what B does there (RingEditor.Handle("B")).
-- Unnamed, not in panelButtons, never focused; shown by Draw. Label read once, here.
local function NewBackButton()
  local back = NewRedButton(frame, nil, BUTTON_H, ns.RingBarLayout.Text(_G, "BACK", "Back"))
  back:SetPoint("BOTTOMLEFT", frame, "BOTTOMLEFT", GRID_X, WINDOW.strip.bottom)
  back:SetScript("OnClick", function()
    if frame:IsShown() and not InCombatLockdown() and not renaming and state.mode == "picker" then
      RingEditor.Handle("B")
    end
  end)
  back:Hide()
  frame.backButton = back
end

--- Puts the window's top left left of the screen's centre, or at the screen's left edge on a narrower
-- screen. Worked out from the parent's width at each open.
local function PlaceWindow()
  local parent = frame.anchorParent
  local width = parent and parent:GetWidth()
  local offset = (WIDTH + 410) / 2 -- the 410 px popup fits beside the window
  if type(width) == "number" and width > 0 and width / 2 < offset then offset = width / 2 end
  frame:ClearAllPoints()
  frame:SetPoint("TOPLEFT", parent, "CENTER", -offset, HEIGHT / 2)
end

local function CreateWindow()
  local parent = type(UIParent) == "table" and UIParent or nil
  frame = NewFromTemplate("Frame", EDITOR_NAME, parent, WINDOW_TEMPLATE)
  frame:Hide()
  frame:SetSize(WIDTH, HEIGHT)
  frame.anchorParent = parent
  PlaceWindow()
  frame:SetFrameStrata("DIALOG")
  frame:SetClampedToScreen(true)
  frame:EnableMouse(true)
  if TemplateArtUsable() then
    UseTemplateArt()
  else
    DisarmTemplate()
    NewWindowArt()
  end
  NewFocusGlow()
  NewTabInset()
  NewHeader()
  NewHint()
  ns.RingEditorDrag.NewDropArea() -- behind the slots (spec 018)
  for i = 1, TAB_COUNT do tabs[i] = NewTab(i) end
  for n = 1, RingEditorState.SLOTS do slots[n] = NewSlot(n) end
  for i, name in ipairs(RingEditorState.BUTTONS) do panelButtons[i] = NewPanelButton(i, name) end
  Internal.NewAddPicker()
  ns.RingEditorStyle.Create()
  NewConfirmPanel()
  NewBackButton()
  NewKeyButtons()
  footer = ControllerUI.NewFooter(FOOTER_NAME, frame, FOOTER_KEYS)
  footer:ClearAllPoints()
  footer:SetPoint("TOP", frame, "BOTTOM", 0, -4)
  -- The window's focus arrow (spec 024): one, made last, mouse off. DrawFocusLooks places it and sets
  -- its level each time it's shown.
  frame.focusArrow = ChoiceBox.NewPointer(frame, "LEFT")
  frame:SetScript("OnShow", OnShow)
  frame:SetScript("OnHide", OnHide)
  AddToSpecialFrames(EDITOR_NAME)
end

---------------------------------------------------------------------------
-- Open / close
---------------------------------------------------------------------------
--- Why the editor can't open now, or nil.
local function Refusal()
  local rings = Rings()
  if InCombatLockdown() then return rings.COMBAT_TEXT end
  if not rings.IsEnabled() then return rings.OFF_TEXT end
  if not rings.IsAvailable() then return rings.UNAVAILABLE_TEXT end
  return nil
end

--- Why the editor can't open now (combat, rings off, rings unavailable), or nil. The Options "Edit
-- rings" button checks it first, so it can show the reason red and leave Options open (spec 032).
RingEditor.Refusal = Refusal

--- Opens the editor on ring `id` (case-insensitive; the first ring when nil or unknown). Out of
-- combat only, with rings on and available; otherwise prints why to chat (slash commands and an empty
-- ring's click; spec 032 keeps them in chat). Closes any open ring first, and cancels placing.
-- Returns true when the editor is shown.
function RingEditor.Open(id)
  local why = Refusal()
  if why then
    Print(why)
    return false
  end
  Internal.ClosePlacing()
  ns.Ring.CloseAll()
  if not frame then CreateWindow() end
  if not frame:IsShown() then state = RingEditorState.New() end
  PlaceWindow()
  CloseRename()
  ToBrowse()
  local rings = LiveRings()
  local wanted = type(id) == "string" and Rings().Get(id)
  local index = IndexOfRecord(rings, wanted and wanted.record) or (#rings > 0 and 1 or nil)
  Select(rings, index)
  state.area, state.tab = "tabs", index or 1
  frame:Show()
  RingEditor.Refresh(true)
  return true
end

--- Hides the editor (its OnHide clears the bindings and drops any move/picker/confirm/Style list). While
-- a ring is being placed, cancels that instead. Combat, a loading screen and turning rings off come here.
function RingEditor.Close()
  Internal.ClosePlacing()
  if frame and frame:IsShown() then frame:Hide() end
end

--- Hides the editor while a ring is being placed. Not a close: the ring and the focus are kept.
function Internal.HideForPlacing()
  frame:Hide()
end

--- Shows the editor again as HideForPlacing left it. Open would start over on a new state.
function Internal.ShowAfterPlacing()
  if InCombatLockdown() then return end
  frame:Show()
  RingEditor.Refresh(true)
end

function RingEditor.IsRenaming() return renaming end

function Internal.IsWindowShown()
  return frame ~= nil and frame:IsShown() and true or false
end

--- Also true while placing a ring, when the window is hidden: other modules leave the controller keys
-- alone while this is true.
function RingEditor.IsShown()
  return Internal.IsWindowShown() or Internal.IsPlacing()
end

--- Test and T8-T10 helpers: the window, the binding owner and the focus state (read only).
function RingEditor.GetFrame() return frame end
function RingEditor.GetOwner() return owner end
function RingEditor.GetState() return state end
function RingEditor.GetWidgets()
  return {
    tabs = tabs, slots = slots, buttons = panelButtons, hint = hint, footer = footer,
    picker = Internal.AddPickerFrame(), confirm = confirmPanel,
    back = frame and frame.backButton, style = ns.RingEditorStyle.Row(),
    arrow = frame and frame.focusArrow, pickerArrow = Internal.AddPickerArrow(),
  }
end

---------------------------------------------------------------------------
-- Events
---------------------------------------------------------------------------
local function OnRegenDisabled()
  RingEditor.Close()
end

local function OnLoadingScreen()
  RingEditor.Close()
end

local function OnRegenEnabled()
  if unbindPending and not InCombatLockdown() and not Internal.IsWindowShown() then Unbind() end
end

local function RefreshLook()
  RingEditor.Refresh(true)
end

-- Bag, spell and item-data events can arrive in bursts (one GET_ITEM_INFO_RECEIVED per item), and
-- each would redraw everything. They only queue a redraw for the next frame; one redraw runs.
local function FlushQueued()
  refreshQueued = false
  if not Internal.IsWindowShown() then return end
  if state.mode == "picker" then
    local rings = LiveRings()
    Sync(rings)
    if state.mode == "picker" then Internal.RebuildAddPickerRows(SelectedRing(rings)) end
  end
  RingEditor.Refresh()
end

local function RefreshShown()
  if refreshQueued or not Internal.IsWindowShown() then return end
  local after = C_Timer and C_Timer.After
  if type(after) ~= "function" then
    FlushQueued()
    return
  end
  refreshQueued = true
  after(0, FlushQueued)
end

ns.OnInitialize(function()
  local rings = Rings()
  if rings then
    rings.OnChange(function(ring) pcall(OnRingsChanged, ring) end)
  end
end)

ns.RegisterEvent("PLAYER_REGEN_DISABLED", OnRegenDisabled)
ns.RegisterEvent("PLAYER_REGEN_ENABLED", OnRegenEnabled)
ns.RegisterEvent("BAG_UPDATE_DELAYED", RefreshShown)
ns.RegisterEvent("GET_ITEM_INFO_RECEIVED", RefreshShown)
ns.RegisterEvent("GAME_PAD_ACTIVE_CHANGED", RefreshLook)
-- Both are in the export's generated docs (SpellBookDocumentation.lua, ItemDocumentation.lua).
pcall(ns.RegisterEvent, "SPELLS_CHANGED", RefreshShown)
-- Collections and professions (spec 015); each unverified on Forever, so a missing one must not
-- break the rest of the file.
for _, event in ipairs({ "NEW_MOUNT_ADDED", "MOUNT_JOURNAL_USABILITY_CHANGED", "COMPANION_UPDATE",
    "PET_JOURNAL_LIST_UPDATE", "TOYS_UPDATED", "NEW_TOY_ADDED", "SKILL_LINES_CHANGED" }) do
  pcall(ns.RegisterEvent, event, RefreshShown)
end
pcall(ns.RegisterEvent, "ITEM_DATA_LOAD_RESULT", RefreshShown)
-- Worn gear changed (PaperDollInfoDocumentation.lua in the export): rebuilds an open Gear tab's rows
-- (spec 031).
pcall(ns.RegisterEvent, "PLAYER_EQUIPMENT_CHANGED", RefreshShown)
-- Spell rank text arriving after a load request (SpellDocumentation.lua); unverified on Forever.
pcall(ns.RegisterEvent, "SPELL_DATA_LOAD_RESULT", RefreshShown)
pcall(ns.RegisterEvent, "SPELL_TEXT_UPDATE", RefreshShown)
-- In the export's generated docs (LoadingScreenDocumentation.lua, InputDocumentation.lua);
-- unverified on Forever, so an unknown event must not break the rest of the file.
pcall(ns.RegisterEvent, "LOADING_SCREEN_ENABLED", OnLoadingScreen)
pcall(ns.RegisterEvent, "INPUT_DEVICE_INTERFACE_TRANSITION", RefreshLook)

ns.RegisterSlashCommand("rings", function() RingEditor.Open() end, "Open the ring editor")
