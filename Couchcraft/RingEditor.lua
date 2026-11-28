-- The ring editor window (spec 011): one tab per ring on the left (then "Add ring", only below
-- the ring limit), the selected ring's 8 slots as a 4x2 grid on the right (slot 1 top left,
-- numbers shown), four panel buttons
-- under the grid, and a controller footer. The focus model and the controller map live in
-- RingEditorState.lua (pure); this file only draws that state and runs the actions it returns.
-- Every edit goes through the Rings edit API (Rings.lua), which holds the combat and macro rules.
--
-- Names (spec 011 design decision 1): every global here is "CouchcraftRing_" + a name, so no
-- ring ID (letters and digits only) can collide with it:
--  * CouchcraftRing_Editor: the window, an unprotected frame on Blizzard's ButtonFrameTemplate
--    (spec 013; see "Window art" below), strata DIALOG.
--  * CouchcraftRing_EditorCloseButton, CouchcraftRing_EditorInset, CouchcraftRing_EditorBg,
--    CouchcraftRing_EditorTitleText, CouchcraftRing_EditorPortrait: made by the template from the
--    window's name ("$parent..." in the XML). They contain "_" like every name here, so they can't
--    collide with a ring button (CouchcraftRing<ID>, letters and digits only) either.
--  * CouchcraftRing_Editor_A, _B, _X, _Y, _LB, _RB, _Up, _Down, _Left, _Right: plain (insecure,
--    unprotected) buttons that the controller keys click; 1x1, transparent, mouse-disabled.
--  * CouchcraftRing_EditorFooter: the footer (ControllerUI.NewFooter).
--
-- The Add slice picker (spec 011 T8) is a panel over the slot grid, drawn while the state's mode is
-- "picker". It has six tabs (Items, Spells, Professions, Mounts, Pets, Toys; spec 015), opened with
-- LB/RB (no wrap) or a mouse click. Its rows come from RingPicker, are built when the picker opens
-- or its tab changes, and again when a bag, spell, item-data or collection event arrives (those
-- events are coalesced to one redraw per frame). A rebuild keeps the focused row by kind and id.
-- When RingPicker.Note(tab) has text (a list left incomplete on purpose, today the Toys tab under a
-- Toy Box filter), one dim line shows under the tabs and the rows sit one row lower (the last row
-- slot is dropped); it is never a row. Adding goes through Rings.AddEntry; a refusal prints and
-- keeps the picker.
--
-- The confirm panel (spec 011 T9) is Couchcraft's own (no StaticPopup), drawn over the slot grid
-- while the state's mode is "confirm" (Clear ring, Delete ring): text, A = confirm, B = cancel, and
-- two mouse buttons that do the same. Clear on an empty ring does nothing. The rename box is the
-- same panel with an EditBox (max 8 letters, prefilled with the ID): A or Enter renames through
-- Rings.Rename, B or Escape closes it. A refusal shows in the panel and keeps the box open. Rename is
-- a flag here, not a state mode (RingEditorState stays unchanged); while it is open the keys only
-- mean A and B. Any change to the ring a confirm or rename is for (by record and key) closes it.
-- The PAD override bindings are not touched while the box has focus.
--
-- Window art (spec 013): the window inherits ButtonFrameTemplate (Blizzard_SharedXML/Mainline/
-- SharedUIPanelTemplates.xml), an insecure display template: metal border, title bar ("Couchcraft
-- rings" through the template's SetTitle), a round portrait showing the selected ring's icon, and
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
--    the bound buttons do nothing meanwhile. Every close drops move/picker/confirm/place state; edits
--    only happen in a completed action, so nothing half-done is saved.
--  * Escape: the window's name is added once to UISpecialFrames, so Blizzard's Escape handling
--    hides it. That's fine for an unprotected frame (the protected ring frames are never added).
--  * Open can run from a ring button's insecure PostClick, possibly during a macro /click from
--    Blizzard's gamepad action bar. On that path it only closes open rings (Ring.CloseAll), shows
--    this frame and sets its own override bindings: no UI panel calls, no Settings panel, no
--    Blizzard binding state.
--  * Place on action bar (spec 016; Y or the Place button): out of combat, with the gamepad action
--    bar API present (RingBarActions.Available), Rings.EnsureMacro creates or updates the ring's
--    character macro and the slot picker opens in the editor (state modes "place" and
--    "placeConfirm"): RingBarPicker draws Blizzard's gamepad bar layout over the slot grid, the
--    replace confirm reuses the confirm panel (drawn above the picker). Placing and removing go
--    only through RingBarActions.Place / Remove (out of combat, never on a locked slot); this file
--    never puts a macro on the cursor (spec 011's cursor drop is gone; `/cc ring macro` keeps its
--    own, in Rings.lua). Refusals and failures go to UIErrorsFrame in red
--    (RingBarActions.ShowError), successes to chat. ACTIONBAR_SLOT_CHANGED and UPDATE_MACROS
--    redraw the shown page (coalesced like the other events) keeping the focus; when the ring's
--    macro is gone the picker closes with a chat line. A successful place closes the picker and
--    returns the focus to where Y was pressed (RingEditorState.ClosePlace). No code in Couchcraft
--    calls, hooks or reads Blizzard's gamepad action bar edit frame, its binding utility or the
--    gamepad mode manager: calling the edit frame from addon code tainted its exit path (spec 011
--    AC15), so there is no exception to CLAUDE.md's controller-state rule.
--  * Rings are read from Rings.All() each time (never kept across a change) and retired instances
--    are skipped. The selection follows the saved record table, so a rename keeps it.
local _, ns = ...

local type, ipairs, pcall, tostring = type, ipairs, pcall, tostring
local InCombatLockdown, CreateFrame = InCombatLockdown, CreateFrame
-- UIParent, UISpecialFrames, GetMacroInfo, Constants and issecretvalue are read at call time.

local RingEditorState = ns.RingEditorState
local ControllerUI = ns.ControllerUI

local RingEditor = {}
ns.RingEditor = RingEditor

local EDITOR_NAME = "CouchcraftRing_Editor"
local FOOTER_NAME = "CouchcraftRing_EditorFooter"
RingEditor.NAME = EDITOR_NAME
RingEditor.HINT_TEXT = "Add a ring to get started."
RingEditor.ADD_RING_TEXT = "Add ring"
RingEditor.NO_ITEMS_TEXT = "No usable items in your bags."
RingEditor.NO_SPELLS_TEXT = "No spells to add."
-- The empty line for each picker tab (RingPicker.TABS names).
RingEditor.EMPTY_TEXTS = {
  items = RingEditor.NO_ITEMS_TEXT,
  spells = RingEditor.NO_SPELLS_TEXT,
  professions = "No professions learned.",
  mounts = "No mounts collected.",
  pets = "No pets collected.",
  toys = "No toys to show.",
}
RingEditor.PICKER_TAB_LABELS = {
  items = "Items", spells = "Spells", professions = "Professions", mounts = "Mounts",
  pets = "Pets", toys = "Toys",
}
RingEditor.PICKER_TITLE = "Add slice"
RingEditor.CONFIRM_LABEL = "Confirm"
RingEditor.CANCEL_LABEL = "Cancel"
RingEditor.RENAME_LABEL = "Rename"
--- The chat line when the ring's macro went away while the slot picker was open.
function RingEditor.MACRO_GONE_TEXT(ring)
  return "The " .. ring.names.macro .. " macro no longer exists. Press Place on action bar to make it again."
end
RingEditor.BUTTON_LABELS = {
  clear = "Clear ring", delete = "Delete ring", rename = "Rename", place = "Place on action bar",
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

-- Footer keys, in RingEditorState.PROMPT_KEYS order (A, B, X, Y, LB, RB).
local FOOTER_KEYS = {
  { bindingKey = "PAD1", fallbackText = "A" },
  { bindingKey = "PAD2", fallbackText = "B" },
  { bindingKey = "PAD3", fallbackText = "X" },
  { bindingKey = "PAD4", fallbackText = "Y" },
  { bindingKey = "PADLSHOULDER", fallbackText = "LB" },
  { bindingKey = "PADRSHOULDER", fallbackText = "RB" },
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
RingEditor.TITLE = "Couchcraft rings"
-- The panel buttons (Clear ring, Delete ring, Rename, Place on action bar): the red Blizzard button.
-- Blizzard_SharedXML/Mainline/SharedUIPanelTemplates.xml (UIPanelButtonTemplate, an insecure
-- Button: UIPanelButtonNoTooltipTemplate in Blizzard_SharedXML/SecureUIPanelTemplates.xml plus
-- UIPanelButtonMixin, whose only scripts are OnEnter/OnLeave tooltips).
local BUTTON_TEMPLATE = "UIPanelButtonTemplate"
-- Fonts for the panel buttons' normal, mouse-over and disabled states (the buttons are narrow, so the
-- small size): Blizzard_Fonts_Shared/Shared/FontStyles.xml.
local BUTTON_FONT, BUTTON_FONT_HIGHLIGHT, BUTTON_FONT_DISABLED =
  "GameFontNormalSmall", "GameFontHighlightSmall", "GameFontDisableSmall"
-- List-row art (ring tabs): the selected row and the mouse-over row of Blizzard's list buttons.
-- Blizzard_ProfessionsCustomerOrders/Blizzard_ProfessionsCustomerOrdersRecipeCategoryList.xml
-- (SelectedTexture, HighlightTexture; the selected one is drawn with alphaMode ADD).
local ROW_SELECTED_ATLAS = "auctionhouse-nav-button-select"
local ROW_HOVER_ATLAS = "auctionhouse-nav-button-highlight"
-- Controller focus on a row-shaped control (tab, panel button): the gold search-result highlight,
-- drawn ADD like Blizzard does. Blizzard_AutoCompletePopupList/Blizzard_AutoCompletePopupList.xml,
-- Blizzard_SpellSearch/Blizzard_SpellSearchTemplates.xml (HighlightTexture, alphaMode ADD).
-- It differs from the selected row (ROW_SELECTED_ATLAS) and the hover row (ROW_HOVER_ATLAS).
local FOCUS_ROW_ATLAS = "search-highlight"
-- Slot art (plain textures, never ActionButtonTemplate): the action button's empty slot background
-- (Blizzard_ActionBar/Mainline/ActionButtonTemplate.xml, SlotBackground), the icon frame drawn over
-- the icon (Blizzard_ProfessionsTemplates/Blizzard_ProfessionsTemplates.xml, NormalTexture), and the
-- frame's mouse-over glow, used as the controller focus on a slot (same file, HighlightTexture; ADD).
local SLOT_BACKGROUND_ATLAS = "UI-HUD-ActionBar-IconFrame-Background"
local SLOT_BORDER_ATLAS = "UI-HUD-ActionBar-IconFrame"
local FOCUS_SLOT_ATLAS = "UI-HUD-ActionBar-IconFrame-Mouseover"
-- The picker's six tabs: Blizzard's top tab (Blizzard_SharedXML/Mainline/
-- SharedUIPanelTemplates.xml and .lua: PanelTopTabButtonTemplate = PanelTabButtonTemplate +
-- PanelTopTabButtonMixin). It adds itself to picker.Tabs, resizes on show from the picker's
-- tabPadding / minTabWidth / maxTabWidth, shows its own mouse-over highlight, and has an inactive
-- art set (Left/Middle/Right) and an active one (LeftActive/MiddleActive/RightActive). The open tab
-- is drawn by showing the active set by hand (PanelTemplates_SelectTab does the same but also
-- disables the tab and needs a tooltip global; the tab stays clickable here). The text sits higher
-- and in the highlight font when open: the offsets are PanelTemplates_SelectTab / DeselectTab's for
-- a top tab (-selectedTextY - 7 and -deselectedTextY - 6, with Y -3 and 2).
local PICKER_TAB_TEMPLATE = "PanelTopTabButtonTemplate"
local TAB_TEXT_Y_SELECTED, TAB_TEXT_Y_NORMAL = -4, -8
local TAB_FONT_SELECTED, TAB_FONT_NORMAL = "GameFontHighlightSmall", "GameFontNormalSmall"
-- The rename box: the standard Blizzard edit box, Blizzard_SharedXML/Shared/InputBox/
-- InputBoxTemplates.xml (InputBoxTemplate = InputBoxScriptTemplate + InputBoxVisualTemplate: border
-- atlases Left/Middle/Right, ChatFontNormal, scripts for Tab, Escape and the focus highlight).
local INPUT_TEMPLATE = "InputBoxTemplate"
-- The held look in move mode stays the flat green tint (HELD_COLOR below, no Blizzard atlas): it
-- must differ from the gold focus glow and the white selected row, and a green tint over the slot
-- does that on any client.
RingEditor.BUTTON_TEMPLATE = BUTTON_TEMPLATE
RingEditor.PICKER_TAB_TEMPLATE = PICKER_TAB_TEMPLATE
RingEditor.INPUT_TEMPLATE = INPUT_TEMPLATE
RingEditor.ROW_SELECTED_ATLAS = ROW_SELECTED_ATLAS
RingEditor.ROW_HOVER_ATLAS = ROW_HOVER_ATLAS
RingEditor.FOCUS_ROW_ATLAS = FOCUS_ROW_ATLAS
RingEditor.SLOT_BACKGROUND_ATLAS = SLOT_BACKGROUND_ATLAS
RingEditor.SLOT_BORDER_ATLAS = SLOT_BORDER_ATLAS
RingEditor.FOCUS_SLOT_ATLAS = FOCUS_SLOT_ATLAS

-- Layout (pixels). Start values; tuned in game. ButtonFrameTemplate's title bar and portrait take
-- the top 60 pixels (the template's own Inset starts at y -60), so content starts below that.
local WIDTH, HEIGHT = 600, 352
local INSET_X, INSET_Y, INSET_PAD = 6, -60, 4
local TAB_W, TAB_H, TAB_GAP = 164, 30, 4
local TAB_X, TAB_Y = INSET_X + INSET_PAD, INSET_Y - INSET_PAD
local GRID_X, GRID_Y, SLOT_SIZE, SLOT_GAP = 200, INSET_Y - INSET_PAD, 88, 8
local ICON_SIZE = 40
-- Stock red-button height. Widths are per button and add up (with BUTTON_GAP gaps) to the grid's
-- width, so "Place on action bar" fits on one line.
local BUTTON_Y, BUTTON_H, BUTTON_GAP = GRID_Y - 2 * SLOT_SIZE - SLOT_GAP - 12, 26, SLOT_GAP / 2
local BUTTON_WIDTHS = { clear = 82, delete = 82, rename = 72, place = 128 }
RingEditor.BUTTON_WIDTHS = BUTTON_WIDTHS
-- Seconds between checks that the editor still owns its keys while bound.
local POLL_INTERVAL = 0.2
RingEditor.POLL_INTERVAL = POLL_INTERVAL
local TAB_COUNT = 9 -- MAX_RINGS ring tabs + the Add ring tab (shown only below the limit)
-- At most MAX_RINGS (8) tabs show at once (8 rings, or up to 7 and Add ring): the inset fits 8 rows.
local INSET_ROWS = 8
local INSET_W = TAB_W + 2 * INSET_PAD
local INSET_H = INSET_ROWS * TAB_H + (INSET_ROWS - 1) * TAB_GAP + 2 * INSET_PAD
local PICKER_ROWS, PICKER_ROW_H = 8, 28
local PICKER_HEADER_H = 44
local PICKER_ROW_W = WIDTH - GRID_X - 16
local PICKER_TAB_Y = 8 -- the top tabs' distance below the picker's top edge
-- Six tabs share the picker's 384 px beside its title (about 60 px). Each tab is its text plus 20
-- px of border art; tabPadding -6 trims that to 14 and the minimum is 40, so at the stub's sizes
-- the row is 292 px, and with real fonts (Professions is the widest word) about 300 px. The first
-- starts at PICKER_TAB_X; the others hang off the previous tab's right edge, so they can't overlap
-- whatever width the client gives them. The tab font stays GameFontNormalSmall / HighlightSmall.
local PICKER_TAB_X = 64
local PICKER_TAB_PADDING, PICKER_TAB_MIN_W, PICKER_TAB_MAX_W = -6, 40, 96
local PICKER_NOTE_H = PICKER_ROW_H -- the outside-filter note takes the height of one row
local CONFIRM_PAD = 8  -- the confirm panel's content sits this far inside its Blizzard border

local FOCUS_COLOR = { 1, 0.82, 0, 0.35 }
local SELECTED_COLOR = { 1, 1, 1, 0.12 }
local HELD_COLOR = { 0.2, 0.8, 0.2, 0.45 }
local CELL_COLOR = { 0, 0, 0, 0.5 }
local HOVER_COLOR = { 1, 1, 1, 0.08 }
local CLEAR_COLOR = { 0, 0, 0, 0 } -- a missing border atlas draws nothing
local SLOT_ART_PAD = 2 -- slot background and border extend this far past the icon

local state = RingEditorState.New()
local frame, owner, pollFrame, footer, hint, picker, confirmPanel
local pickerRows = {}        -- RingPicker rows for the open picker (empty otherwise)
local pickerRowsTab = nil    -- the picker tab those rows were built for
local pickerTop = 0          -- rows scrolled off the top of the picker list
local pickerNote = nil         -- RingPicker.Note text for the open tab, or nil
local refreshQueued = false  -- an event-driven redraw is waiting for the next frame
local tabs, slots, panelButtons = {}, {}, {}
local bound = false          -- the keys are bound on `owner`
local unbindPending = false  -- the window hid in lockdown; clear the keys at PLAYER_REGEN_ENABLED
local selectedRecord = nil   -- the saved record of the selected ring (survives a rename)
local modeRecord, modeKey = nil, nil -- the ring a move/picker/confirm is for (record and key)
local confirmKind = nil      -- "clear" or "delete" while the confirm panel is open
local renaming = false       -- the rename box is open
local renameRecord, renameKey = nil, nil -- the ring it is for
local pressed = {}           -- B/Y pressed while the editor was shown (they act on that release)
-- The slot picker's helpers (spec 016), in one table to stay under Lua's 200 locals per chunk.
-- Bar.widget: the RingBarPicker widget; Bar.macroIndex: the ring's macro index while the picker is
-- open; Bar.askName: the escaped name of the action a replace confirm is about.
local Bar = {}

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

local function PickerRowDisabled(i)
  local row = pickerRows[i]
  return row ~= nil and row.disabled == true
end

function Bar.IsPlacing()
  return state.mode == "place" or state.mode == "placeConfirm"
end

-- The slot picker's callbacks for RingEditorState (spec 016): whether a slot can take a ring, and
-- what it holds ("empty", "thisRing", "otherRing", "other", "locked").
function Bar.PlaceableSlot(page, id)
  return ns.RingBarActions.IsPlaceable(page, id)
end

function Bar.PlaceSlotState(page, id)
  local info = ns.RingBarActions.SlotInfo(page, id, Bar.macroIndex)
  if type(info) ~= "table" or info.locked then return "locked" end
  if info.empty then return "empty" end
  if info.isThisRing then return "thisRing" end
  if info.ringID then return "otherRing" end
  return "other"
end

local function Context(rings)
  local picking = state.mode == "picker"
  local placing = Bar.IsPlacing()
  return {
    ringCount = #rings,
    filled = SliceCount(SelectedRing(rings)),
    maxRings = ns.RingData.MAX_RINGS,
    rowCount = picking and #pickerRows or 0,
    rowDisabled = picking and PickerRowDisabled or nil,
    placeable = placing and Bar.PlaceableSlot or nil,
    slotState = placing and Bar.PlaceSlotState or nil,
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
  if Bar.IsPlacing() then
    -- Back to where Y was pressed (the slot picker saved it).
    RingEditorState.ClosePlace(state)
  elseif state.mode ~= "browse" then
    RingEditorState.SetMode(state, "browse")
  end
  SetModeTarget(nil)
  confirmKind = nil
  Bar.macroIndex, Bar.askName = nil, nil
  pickerRows, pickerRowsTab, pickerTop, pickerNote = {}, nil, 0, nil
end

local function Print(message)
  if message ~= nil then ns.Print(message) end
end

--- Closes the rename box (no change). Safe when it isn't open.
local function CloseRename()
  if confirmPanel and confirmPanel.editBox then confirmPanel.editBox:ClearFocus() end
  renaming, renameRecord, renameKey = false, nil, nil
end

---------------------------------------------------------------------------
-- Picker rows
---------------------------------------------------------------------------
--- Builds the rows for the picker's current tab for `ring`. The focused row stays on the same
-- kind and id when it still exists; a tab change (or a vanished row) starts at row 1.
local function VisibleRows()
  return pickerNote and PICKER_ROWS - 1 or PICKER_ROWS
end

local function RebuildPickerRows(ring)
  local focused = pickerRowsTab == state.pickerTab and pickerRows[state.row] or nil
  pickerRows = ns.RingPicker.Rows(state.pickerTab, ring and ring.record.slices)
  pickerRowsTab = state.pickerTab
  pickerNote = ns.RingPicker.Note(state.pickerTab)
  state.row = 1
  if focused then
    for i, row in ipairs(pickerRows) do
      if row.kind == focused.kind and row.id == focused.id then
        state.row = i
        break
      end
    end
  end
  local visible = VisibleRows()
  if state.row > visible then pickerTop = state.row - visible else pickerTop = 0 end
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

--- The selected ring's icon in the window's portrait, or the fallback icon with no ring selected.
-- Only on the templated window (the flat fallback has no portrait).
local function DrawPortrait(rings)
  if not frame.templated or type(frame.SetPortraitToAsset) ~= "function" then return end
  local ring = SelectedRing(rings)
  frame:SetPortraitToAsset(ring and Rings().WantedIcon(ring.record) or FALLBACK_PORTRAIT_ICON)
end

local function DrawTabs(rings)
  local browsing = state.mode == "browse" and state.area == "tabs"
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
    end
    tab.selected:SetShown(i <= count and i == state.selected)
    tab.focus:SetShown(browsing and i == state.tab)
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

local function DrawSlots(ring)
  local slices = ring.record.slices
  local moving = state.mode == "move"
  local focusSlots = moving or (state.mode == "browse" and state.area == "slots")
  for n, slot in ipairs(slots) do
    DrawSlot(slot, n, slices[n])
    slot.focus:SetShown(focusSlots and state.slot == n)
    local held = moving and state.held == n
    slot.held:SetShown(held)
    slot.icon:SetAlpha(held and 0.5 or 1)
    slot:Show()
  end
end

local function DrawButtons(ring)
  local focusButtons = state.mode == "browse" and state.area == "buttons"
  for i, button in ipairs(panelButtons) do
    button.focus:SetShown(focusButtons and state.button == i)
    -- Clear on an empty ring does nothing: disabled (the Blizzard look; a disabled button gets no
    -- click). The flat fallback also dims its label.
    local enabled = not (button.buttonName == "clear" and SliceCount(ring) == 0)
    button:SetEnabled(enabled)
    if not button.templated then button.label:SetAlpha(enabled and 1 or 0.4) end
    button:Show()
  end
end

local function HideRightPanel()
  for _, slot in ipairs(slots) do slot:Hide() end
  for _, button in ipairs(panelButtons) do button:Hide() end
end

-- Scrolls so the focused row is inside the visible window.
local function ScrollToFocus()
  local count = #pickerRows
  if state.row <= pickerTop then pickerTop = state.row - 1 end
  local visible = VisibleRows()
  if state.row > pickerTop + visible then pickerTop = state.row - visible end
  if pickerTop > count - visible then pickerTop = count - visible end
  if pickerTop < 0 then pickerTop = 0 end
end

local function DrawPickerRow(widget, row, focused)
  if not row then
    widget:Hide()
    return
  end
  widget.icon:SetTexture(row.icon)
  widget.name:SetText(row.name)
  widget.count:SetText(row.count and row.count > 1 and tostring(row.count) or "")
  local alpha = row.disabled and 0.4 or 1
  widget.icon:SetAlpha(alpha)
  widget.name:SetAlpha(alpha)
  widget.count:SetAlpha(alpha)
  widget.focus:SetShown(focused)
  widget:Show()
end

--- Draws a picker tab open or not. A top tab shows its active art set (and the text raised, in the
-- highlight font); the flat fallback label just shows or hides its `selected` overlay.
local function SetPickerTabSelected(tab, selected)
  if not tab.templated then
    tab.selected:SetShown(selected)
    return
  end
  for _, key in ipairs({ "LeftActive", "MiddleActive", "RightActive" }) do tab[key]:SetShown(selected) end
  for _, key in ipairs({ "Left", "Middle", "Right" }) do tab[key]:SetShown(not selected) end
  -- The mouse-over art is closed-tab art anchored to Left/Middle/Right: hide it on the open tab
  -- (Blizzard never shows it there because SelectTab disables the tab; this one stays enabled).
  for _, key in ipairs({ "LeftHighlight", "MiddleHighlight", "RightHighlight" }) do
    if tab[key] then tab[key]:SetShown(not selected) end
  end
  tab:SetNormalFontObject(selected and TAB_FONT_SELECTED or TAB_FONT_NORMAL)
  tab.Text:SetPoint("CENTER", tab, "CENTER", 0, selected and TAB_TEXT_Y_SELECTED or TAB_TEXT_Y_NORMAL)
end

local function DrawPicker()
  HideRightPanel()
  ScrollToFocus()
  for _, tab in ipairs(picker.tabs) do
    SetPickerTabSelected(tab, state.pickerTab == tab.pickerTab)
  end
  local offset = pickerNote and PICKER_NOTE_H or 0
  picker.note:SetText(pickerNote or "")
  picker.note:SetShown(pickerNote ~= nil)
  local visible = VisibleRows()
  for i, widget in ipairs(picker.rows) do
    widget:SetPoint("TOPLEFT", picker, "TOPLEFT", 0, -PICKER_HEADER_H - offset - (i - 1) * PICKER_ROW_H)
    DrawPickerRow(widget, i <= visible and pickerRows[pickerTop + i] or nil, pickerTop + i == state.row)
  end
  picker.empty:SetPoint("TOP", picker, "TOP", 0, -PICKER_HEADER_H - offset - 20)
  picker.empty:SetShown(#pickerRows == 0)
  picker.empty:SetText(RingEditor.EMPTY_TEXTS[state.pickerTab] or RingEditor.NO_ITEMS_TEXT)
  picker:Show()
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

-- The slot picker (spec 016): what every slot of the shown page holds, for ns.RingBarPicker.Draw.
function Bar.PlaceView(ring)
  local page = state.placePage or 1
  local slotInfo = {}
  for id = 1, ns.RingBarLayout.MAX_ID do
    slotInfo[id] = ns.RingBarActions.SlotInfo(page, id, Bar.macroIndex)
  end
  return { ringID = ring.id, page = page, focus = state.placeSlot, slots = slotInfo,
    gamepad = ControllerUI.IsGamepadStyle() }
end

function Bar.DrawPlace(ring)
  HideRightPanel()
  ns.RingBarPicker.Draw(Bar.widget, Bar.PlaceView(ring))
  Bar.widget:Show()
end

local function DrawConfirm(ring)
  if not Bar.IsPlacing() then HideRightPanel() end
  if renaming then
    confirmPanel.text:SetText("Rename " .. ring.names.display .. " to (1-8 letters or digits):")
    SetButtonText(confirmPanel.ok, RingEditor.RENAME_LABEL)
    confirmPanel.editBox:Show()
  elseif state.mode == "placeConfirm" then
    confirmPanel.text:SetText(ns.RingBarLayout.ReplaceText(Bar.askName, ring.id))
    confirmPanel.message:SetText("")
    SetButtonText(confirmPanel.ok, RingEditor.CONFIRM_LABEL)
    confirmPanel.editBox:Hide()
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

local function Draw(rings, refreshLook)
  DrawTabs(rings)
  DrawPortrait(rings)
  local ring = SelectedRing(rings)
  if picker and (state.mode ~= "picker" or not ring) then picker:Hide() end
  local placing = ring and Bar.IsPlacing()
  if Bar.widget and not placing then Bar.widget:Hide() end
  local confirming = ring and (renaming or (state.mode == "confirm" and confirmKind)
    or state.mode == "placeConfirm")
  if confirmPanel and not confirming then confirmPanel:Hide() end
  if ring and state.mode == "picker" then
    hint:Hide()
    DrawPicker()
  elseif placing then
    hint:Hide()
    Bar.DrawPlace(ring)
    -- The replace confirm sits over the picker (the panel's frame level is above it).
    if confirming then DrawConfirm(ring) end
  elseif confirming then
    hint:Hide()
    DrawConfirm(ring)
  elseif ring then
    hint:Hide()
    DrawSlots(ring)
    DrawButtons(ring)
  else
    HideRightPanel()
    hint:SetShown(#rings == 0)
  end
  DrawFooter(rings, refreshLook)
end

---------------------------------------------------------------------------
-- Keeping the state valid after a change (slash edits, deletes, renames)
---------------------------------------------------------------------------
--- Follows the selected record to its new index (a rename keeps the record), clamps the focus,
-- and drops a move/picker/confirm whose ring changed, went away or (picker) filled up.
local function Sync(rings)
  local index = IndexOfRecord(rings, selectedRecord)
  if index and index ~= state.selected then
    -- Focus on the selected tab moves with it (else a delete above could leave it on Add ring).
    if state.area ~= "tabs" or state.tab == state.selected then state.tab = index end
    state.selected = index
  end
  RingEditorState.Clamp(state, Context(rings))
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
    -- Leaving the slot picker restores the focus saved when it opened: keep it in range.
    RingEditorState.Clamp(state, Context(rings))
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
    Print(result)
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
    Print(message)
  end
end

function ACTIONS.moveToEnd(action, rings)
  local ring = SelectedRing(rings)
  local last = SliceCount(ring)
  if action.from ~= last then
    local ok, message = Rings().MoveSlot(ring, action.from, last)
    if not ok then
      Print(message)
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
  if not ok then Print(message) end
end

function ACTIONS.close()
  RingEditor.Close()
end

-- The picker (T8). The state has already switched to picker mode (row 1, Items tab).
function ACTIONS.openPicker(_, rings)
  local ring = SelectedRing(rings)
  if not ring or SliceCount(ring) >= RingEditorState.SLOTS then
    ToBrowse()
    return
  end
  SetModeTarget(ring)
  pickerRowsTab = nil
  RebuildPickerRows(ring)
end

function ACTIONS.pickerAdd(action, rings)
  local ring, row = SelectedRing(rings), pickerRows[action.row]
  if not ring or not row then
    ToBrowse()
    return
  end
  local ok, message = Rings().AddEntry(ring, row.kind, row.id)
  if ok then
    ToBrowse()
    RingEditorState.FocusSlot(state, SliceCount(ring))
    return
  end
  Print(message)
  -- Stay in the picker, on the same tab and row (the state left it for browse).
  state.mode = "picker"
  RebuildPickerRows(ring)
end

function ACTIONS.pickerTab(_, rings)
  RebuildPickerRows(SelectedRing(rings))
end

function ACTIONS.closePicker()
  ToBrowse()
end

-- Place on action bar (spec 016): see the header comment.
function Bar.MacroNameAt(index)
  local getMacro = GetMacroInfo
  if type(getMacro) ~= "function" or type(index) ~= "number" then return nil end
  local ok, name = pcall(getMacro, index)
  local isSecret = issecretvalue
  if not ok or (type(isSecret) == "function" and isSecret(name)) or type(name) ~= "string" then return nil end
  return name
end

-- The character macro range (spec 009): after the account macros.
function Bar.CharacterMacroRange()
  local consts = type(Constants) == "table" and Constants.MacroConsts or nil
  local function Limit(key, fallback)
    local value = type(consts) == "table" and consts[key] or nil
    return type(value) == "number" and value >= 1 and value or fallback
  end
  local first = Limit("MAX_ACCOUNT_MACROS", Rings().MACRO_FALLBACK_MAX) + 1
  return first, first + Limit("MAX_CHARACTER_MACROS", Rings().MACRO_CHAR_FALLBACK_MAX) - 1
end

--- The ring's macro index now (macro indexes move when other macros are made or deleted: macros
-- are sorted by name), or nil when the macro is gone. EnsureMacro isn't run again.
function Bar.FindPlaceMacro(ring)
  local name = ring.names.macro
  if Bar.MacroNameAt(Bar.macroIndex) == name then return Bar.macroIndex end
  local first, last = Bar.CharacterMacroRange()
  for index = first, last do
    if Bar.MacroNameAt(index) == name then return index end
  end
  return nil
end

--- The ring the slot picker is for, while it is still the selected ring (same record and key), out of
-- combat, and its macro still exists. Otherwise closes the picker (with the macro line when the
-- macro is gone) and returns nil.
local function PlaceTarget(rings)
  local ring = SelectedRing(rings)
  if not Bar.IsPlacing() or InCombatLockdown() or not ring or ring.record ~= modeRecord or ring.key ~= modeKey then
    ToBrowse()
    return nil
  end
  local index = Bar.FindPlaceMacro(ring)
  if not index then
    ToBrowse()
    Print(RingEditor.MACRO_GONE_TEXT(ring))
    return nil
  end
  Bar.macroIndex = index
  return ring
end

-- The slot to focus when the picker opens on `page`: the first slot there holding this ring's
-- macro, else the first placeable one (else slot 1).
function Bar.StartSlot(page)
  for id = 1, ns.RingBarLayout.MAX_ID do
    local info = ns.RingBarActions.SlotInfo(page, id, Bar.macroIndex)
    if type(info) == "table" and info.isThisRing then return id end
  end
  return ns.RingBarLayout.FirstPlaceable(function(id) return ns.RingBarActions.IsPlaceable(page, id) end) or 1
end

local function Place(ring)
  if not ring then return end
  local rings = Rings()
  if InCombatLockdown() then
    Print(rings.COMBAT_TEXT)
    return
  end
  if not ns.RingBarActions.Available() then
    Print(ns.RingBarActions.UNAVAILABLE_TEXT)
    return
  end
  local index, message, note = rings.EnsureMacro(ring)
  if not index then
    Print(message)
    Print(note)
    return
  end
  Print(note)
  SetModeTarget(ring)
  confirmKind, Bar.askName = nil, nil
  Bar.macroIndex = index
  local page = ns.RingBarActions.FirstPageWithRing(index)
  RingEditorState.OpenPlace(state, page, Bar.StartSlot(page))
end

function ACTIONS.place(action, rings)
  Place(rings[action.ringIndex] or SelectedRing(rings))
end

-- Places the ring on (page, slot). Success: a chat line and back to the editor where Y was pressed.
-- Failure: the red error line, the picker stays.
function Bar.PlaceOn(rings, page, slot)
  local ring = PlaceTarget(rings)
  if not ring then return end
  local ok, text = ns.RingBarActions.Place(Bar.macroIndex, page, slot)
  if ok then
    Print(ns.RingBarLayout.PlacedText(ring.id, page, slot, _G))
    ToBrowse()
  else
    state.mode = "place"
    ns.RingBarActions.ShowError(text)
  end
end

function ACTIONS.placeSlot(action, rings)
  Bar.PlaceOn(rings, action.page, action.slot)
end

function ACTIONS.placeConfirmed(action, rings)
  Bar.askName = nil
  Bar.PlaceOn(rings, action.page, action.slot)
end

-- The state has switched to placeConfirm: keep the name for the confirm text.
function ACTIONS.placeAsk(action, rings)
  if not PlaceTarget(rings) then return end
  local info = ns.RingBarActions.SlotInfo(action.page, action.slot, Bar.macroIndex)
  Bar.askName = type(info) == "table" and ns.RingBarPicker.EscapeName(info.name) or nil
end

-- B in the replace confirm (placeCancel): back to the picker, nothing changes. Assigned rather than
-- declared so no file spells the Auction House dialog's method name (ah_buy_confirm_spec AC8).
ACTIONS["placeCancel"] = function()
  Bar.askName = nil
end

function ACTIONS.placeAlready(_, rings)
  local ring = PlaceTarget(rings)
  if ring then Print(ns.RingBarLayout.AlreadyText(ring.id)) end
end

function ACTIONS.removeSlot(action, rings)
  if not PlaceTarget(rings) then return end
  local ok, ringID, text = ns.RingBarActions.Remove(action.page, action.slot)
  if ok then
    Print(ns.RingBarLayout.RemovedText(ringID, action.page, action.slot, _G))
  else
    ns.RingBarActions.ShowError(text)
  end
end

function ACTIONS.placePage(_, rings)
  PlaceTarget(rings)
end

-- B in the picker: the state already restored the editor focus.
function ACTIONS.closePlace()
  ToBrowse()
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
  elseif button == "place" then
    Place(ring)
  end
end


function ACTIONS.confirm(_, rings)
  local ring, kind = SelectedRing(rings), confirmKind
  ToBrowse()
  if not ring then return end
  if kind == "clear" then
    local ok, message = Rings().ClearRing(ring)
    if not ok then Print(message) end
  elseif kind == "delete" then
    -- The ring's tab goes; Sync then selects the next ring, or the previous, or none.
    local ok, message = Rings().Delete(ring.id)
    Print(message)
    if ok then
      state.area, state.tab = "tabs", state.selected or 1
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

--- A mouse click on picker tab `name`: opens it (only while shown, out of combat, in picker mode).
function RingEditor.SelectPickerTab(name)
  if not frame or not frame:IsShown() or InCombatLockdown() or state.mode ~= "picker" then return end
  local rings = LiveRings()
  Sync(rings)
  if state.mode ~= "picker" then return end
  local action = RingEditorState.SetPickerTab(state, name)
  if action then RunAction(action, rings) end
  RingEditor.Refresh()
end

--- A mouse click on a tab, slot or panel button: focus it and act like A. During a move, a slot
-- click drops there and any other click cancels the move first.
local function OnMouseClick(area, index)
  if not frame or not frame:IsShown() or InCombatLockdown() or renaming then return end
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

--- A mouse click on picker row `i` (of the visible window): focus it and act like A.
local function OnPickerRowClick(i)
  if not frame or not frame:IsShown() or InCombatLockdown() or state.mode ~= "picker" then return end
  if not pickerRows[pickerTop + i] then return end
  state.row = pickerTop + i
  RingEditor.Handle("A")
end

--- A mouse click on the confirm panel's buttons, or Enter in the rename box: acts like A or B.
local function OnConfirmClick(input)
  if not frame or not frame:IsShown() or InCombatLockdown() then return end
  if state.mode == "confirm" or state.mode == "placeConfirm" or renaming then RingEditor.Handle(input) end
end

function Bar.CanClickPlace()
  return frame ~= nil and frame:IsShown() and not InCombatLockdown() and not renaming and state.mode == "place"
end

--- A mouse click on a slot of the slot picker (spec 016): focus it and act like A. A locked slot
-- shows Blizzard's refusal in red and does nothing else (no action API call).
function Bar.OnBarSlotClick(page, id)
  if not Bar.CanClickPlace() then return end
  if not ns.RingBarActions.IsPlaceable(page, id) then
    local text
    if ns.RingBarLayout.IsBindableID(id) then
      text = ns.RingBarLayout.InvalidSlotText(_G) -- a slot the client rejects
    else
      text = ns.RingBarLayout.LockedText(id, _G) -- Interact / Inspect / Back / Jump
    end
    ns.RingBarActions.ShowError(text)
    return
  end
  RingEditorState.SetPlaceSlot(state, page, id)
  RingEditor.Handle("A")
end

--- A mouse click on a page tab of the slot picker: show that page.
function Bar.OnBarTabClick(page)
  if not Bar.CanClickPlace() then return end
  local rings = LiveRings()
  Sync(rings)
  if state.mode ~= "place" then return end
  local action = RingEditorState.SetPlacePage(state, page, Context(rings))
  if action then RunAction(action, rings) end
  RingEditor.Refresh()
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

--- The focus overlay of a control: Blizzard glow `atlas`, flat FOCUS_COLOR when missing.
-- With `around` (a region) and `pad`, the glow hugs that region instead of filling the cell.
local function NewFocus(cell, atlas, around, pad)
  cell.focus = NewArt(cell, "OVERLAY", atlas, FOCUS_COLOR, true)
  if around then
    cell.focus:SetPoint("TOPLEFT", around, "TOPLEFT", -pad, pad)
    cell.focus:SetPoint("BOTTOMRIGHT", around, "BOTTOMRIGHT", pad, -pad)
  else
    cell.focus:SetAllPoints()
  end
  cell.focus:Hide()
end

--- The flat cell of spec 011: dark background and flat focus overlay. The fallback builder for the
-- red buttons (panel and confirm buttons) when the button template is missing.
local function NewCell(parent, width, height)
  local cell = CreateFrame("Button", nil, parent)
  cell:SetSize(width, height)
  cell.bg = cell:CreateTexture(nil, "BACKGROUND")
  cell.bg:SetAllPoints()
  SetColor(cell.bg, CELL_COLOR)
  cell.focus = cell:CreateTexture(nil, "OVERLAY")
  cell.focus:SetAllPoints()
  SetColor(cell.focus, FOCUS_COLOR)
  cell.focus:Hide()
  return cell
end

-- A ring tab is a list row on the tab inset (which supplies the background): a selected-row
-- texture, a mouse-over texture (HIGHLIGHT layer: the client shows it on mouse-over), and the focus
-- glow. The label is one line, as wide as the row's text area (the name is cut, not wrapped).
local function NewTab(i)
  local tab = CreateFrame("Button", nil, frame)
  tab:SetSize(TAB_W, TAB_H)
  tab:SetPoint("TOPLEFT", frame, "TOPLEFT", TAB_X, TAB_Y - (i - 1) * (TAB_H + TAB_GAP))
  tab.selected = NewArt(tab, "BORDER", ROW_SELECTED_ATLAS, SELECTED_COLOR, true)
  tab.selected:SetAllPoints()
  tab.selected:Hide()
  tab.hover = NewArt(tab, "HIGHLIGHT", ROW_HOVER_ATLAS, HOVER_COLOR, true)
  tab.hover:SetAllPoints()
  NewFocus(tab, FOCUS_ROW_ATLAS)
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
  return tab
end

-- A slot is a plain Button (no action-button template) with Blizzard slot art around its icon: the
-- empty-slot background under it and the icon frame over it, plus a dim backdrop for the whole cell
-- so the name reads. Focus is the frame's glow around the icon only; held stays the green tint.
local function NewSlot(n)
  local slot = CreateFrame("Button", nil, frame)
  slot:SetSize(SLOT_SIZE, SLOT_SIZE)
  local col, row = (n - 1) % RingEditorState.COLUMNS, math.floor((n - 1) / RingEditorState.COLUMNS)
  slot:SetPoint("TOPLEFT", frame, "TOPLEFT", GRID_X + col * (SLOT_SIZE + SLOT_GAP),
    GRID_Y - row * (SLOT_SIZE + SLOT_GAP))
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
  NewFocus(slot, FOCUS_SLOT_ATLAS, slot.icon, SLOT_ART_PAD)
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
  return slot
end

-- A red button is a UIPanelButtonTemplate button (its own mouse-over and disabled art) with the focus
-- glow over it; `label` is its text. With the template missing it is the flat cell. Used by the
-- panel buttons and the confirm panel's buttons.
local function NewRedButton(parent, width, height, text)
  local button = NewFromTemplate("Button", nil, parent, BUTTON_TEMPLATE)
  local label = button.templated and type(button.GetFontString) == "function" and button:GetFontString()
  if label then
    button:SetSize(width, height)
    button:SetNormalFontObject(BUTTON_FONT)
    button:SetHighlightFontObject(BUTTON_FONT_HIGHLIGHT)
    button:SetDisabledFontObject(BUTTON_FONT_DISABLED)
    button.label = label
    -- The template's ButtonText has no width limit: keep long labels inside the button.
    label:SetWidth(width - 8)
    label:SetMaxLines(2)
    button:SetText(text)
    NewFocus(button, FOCUS_ROW_ATLAS)
  else
    -- Not usable: drop it (it may have applied some art) for today's flat cell.
    button:Hide()
    button = NewCell(parent, width, height)
    button.label = button:CreateFontString(nil, "ARTWORK", "GameFontNormalSmall")
    button.label:SetPoint("CENTER", button, "CENTER", 0, 0)
    button.label:SetWidth(width - 4)
    button.label:SetText(text)
    button.templated = false
  end
  return button
end

local panelButtonX = GRID_X
local function NewPanelButton(i, name)
  if i == 1 then panelButtonX = GRID_X end
  local width = BUTTON_WIDTHS[name]
  local button = NewRedButton(frame, width, BUTTON_H, RingEditor.BUTTON_LABELS[name])
  button:SetPoint("TOPLEFT", frame, "TOPLEFT", panelButtonX, BUTTON_Y)
  panelButtonX = panelButtonX + width + BUTTON_GAP
  button.buttonName = name
  button:SetScript("OnClick", function() OnMouseClick("buttons", i) end)
  return button
end

-- A picker row is a list row: a dark backdrop, Blizzard's mouse-over row art and, for the controller
-- focus, the gold row glow. The icon, name (one line, cut at the count) and count stay.
local PICKER_NAME_W = PICKER_ROW_W - PICKER_ROW_H - 4 - 40
local function NewPickerRow(i)
  local row = CreateFrame("Button", nil, picker)
  row:SetSize(PICKER_ROW_W, PICKER_ROW_H - 2)
  row:SetPoint("TOPLEFT", picker, "TOPLEFT", 0, -PICKER_HEADER_H - (i - 1) * PICKER_ROW_H)
  row.bg = row:CreateTexture(nil, "BACKGROUND")
  row.bg:SetAllPoints()
  SetColor(row.bg, CELL_COLOR)
  row.hover = NewArt(row, "HIGHLIGHT", ROW_HOVER_ATLAS, HOVER_COLOR, true)
  row.hover:SetAllPoints()
  NewFocus(row, FOCUS_ROW_ATLAS)
  row.icon = row:CreateTexture(nil, "ARTWORK")
  row.icon:SetSize(PICKER_ROW_H - 6, PICKER_ROW_H - 6)
  row.icon:SetPoint("LEFT", row, "LEFT", 3, 0)
  row.name = row:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
  row.name:SetPoint("LEFT", row, "LEFT", PICKER_ROW_H + 4, 0)
  row.name:SetWidth(PICKER_NAME_W)
  row.name:SetMaxLines(1)
  row.name:SetJustifyH("LEFT")
  row.count = row:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
  row.count:SetPoint("RIGHT", row, "RIGHT", -6, 0)
  row:SetScript("OnClick", function() OnPickerRowClick(i) end)
  return row
end

--- A picker tab (one of the six): a PanelTopTabButtonTemplate top tab (mouse-over highlight from the
-- template; no controller focus, LB/RB switch tabs), or the flat label when the template is missing
-- or lacks what is drawn here. `selected` is the overlay that shows the open tab (the flat label's
-- own, or the template's MiddleActive art, which SetPickerTabSelected shows with the rest of its set).
local function AnchorPickerTab(tab, previous, flatY)
  if previous then
    tab:SetPoint("TOPLEFT", previous, "TOPRIGHT", 0, 0)
  else
    tab:SetPoint("TOPLEFT", picker, "TOPLEFT", PICKER_TAB_X, flatY or -PICKER_TAB_Y)
  end
end

local function NewPickerTab(text, previous)
  local tab = NewFromTemplate("Button", nil, picker, PICKER_TAB_TEMPLATE)
  if tab.templated and type(tab.LeftActive) == "table" and type(tab.MiddleActive) == "table"
      and type(tab.RightActive) == "table" and type(tab.Left) == "table" and type(tab.Middle) == "table"
      and type(tab.Right) == "table" and type(tab.Text) == "table" then
    AnchorPickerTab(tab, previous)
    tab:SetText(text)
    tab.selected = tab.MiddleActive
    return tab
  end
  tab:Hide() -- may have applied some art
  tab = NewCell(picker, 56, 24)
  AnchorPickerTab(tab, previous, -16)
  tab.templated = false
  tab.selected = tab:CreateTexture(nil, "BORDER")
  tab.selected:SetAllPoints()
  SetColor(tab.selected, SELECTED_COLOR)
  tab.selected:Hide()
  tab.text = tab:CreateFontString(nil, "ARTWORK", "GameFontNormalSmall")
  tab.text:SetPoint("CENTER", tab, "CENTER", 0, 0)
  tab.text:SetText(text)
  return tab
end

-- The Add slice panel over the grid. LB/RB switch its tabs; the open one is drawn selected. Mouse
-- users click a tab.
local function NewPicker()
  picker = CreateFrame("Frame", nil, frame)
  picker:SetPoint("TOPLEFT", frame, "TOPLEFT", GRID_X, GRID_Y)
  picker:SetSize(WIDTH - GRID_X - 16, PICKER_HEADER_H + PICKER_ROWS * PICKER_ROW_H)
  picker.title = picker:CreateFontString(nil, "ARTWORK", "GameFontNormal")
  picker.title:SetPoint("TOPLEFT", picker, "TOPLEFT", 4, -4)
  picker.title:SetText(RingEditor.PICKER_TITLE)
  -- The top tabs read these from their parent (PanelTemplates_TabResize).
  picker.tabPadding, picker.minTabWidth, picker.maxTabWidth =
    PICKER_TAB_PADDING, PICKER_TAB_MIN_W, PICKER_TAB_MAX_W
  picker.tabs = {} -- in RingEditorState.PICKER_TABS order; picker.items / picker.spells are two of them
  for _, name in ipairs(RingEditorState.PICKER_TABS) do
    local tab = NewPickerTab(RingEditor.PICKER_TAB_LABELS[name], picker.tabs[#picker.tabs])
    tab.pickerTab = name
    picker.tabs[#picker.tabs + 1] = tab
    picker[name] = tab
  end
  picker.rows = {}
  for i = 1, PICKER_ROWS do picker.rows[i] = NewPickerRow(i) end
  picker.empty = picker:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
  picker.empty:SetPoint("TOP", picker, "TOP", 0, -PICKER_HEADER_H - 20)
  -- The outside-filter note: the line for any Blizzard-filtered list that hides entries on purpose
  -- (spec 015 rule 6; future filtered lists reuse it through RingPicker.Note). Not a row.
  picker.note = picker:CreateFontString(nil, "ARTWORK", "GameFontDisableSmall")
  picker.note:SetPoint("TOPLEFT", picker, "TOPLEFT", 4, -PICKER_HEADER_H)
  picker.note:SetWidth(PICKER_ROW_W - 8)
  picker.note:SetJustifyH("LEFT")
  picker.note:SetMaxLines(2)
  picker.note:Hide()
  picker:Hide()
  for _, tab in ipairs(picker.tabs) do
    tab:SetScript("OnClick", function() RingEditor.SelectPickerTab(tab.pickerTab) end)
  end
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

-- The slot picker (spec 016): RingBarPicker's widget over the slot grid, the same place as the Add
-- slice picker (384 x 230 fits the right panel above the footer).
function Bar.NewBarPicker()
  Bar.widget = ns.RingBarPicker.New(frame, { onSlotClick = Bar.OnBarSlotClick, onTabClick = Bar.OnBarTabClick })
  Bar.widget:SetPoint("TOPLEFT", frame, "TOPLEFT", GRID_X, GRID_Y)
  Bar.widget:Hide()
end

-- The confirm panel sits this many levels above the window, so it draws over the slot picker
-- (picker +1, its rows +2, its slot buttons +3) when it asks before replacing a slot.
Bar.CONFIRM_LEVEL_OFFSET = 6

-- The Clear/Delete confirm, the replace confirm and the rename box: one panel over the grid.
local function NewConfirmPanel()
  confirmPanel = CreateFrame("Frame", nil, frame)
  -- Set before its children exist, so they are made above it (parent + 1).
  confirmPanel:SetFrameLevel((frame:GetFrameLevel() or 0) + Bar.CONFIRM_LEVEL_OFFSET)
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

--- The panel behind the ring tabs: InsetFrameTemplate, or a plain frame with a flat background.
-- At the window's own frame level, so the tabs (children of the window) draw above it.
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

local function NewHint()
  hint = frame:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
  hint:SetPoint("CENTER", frame, "TOPLEFT", GRID_X + 2 * (SLOT_SIZE + SLOT_GAP), GRID_Y - SLOT_SIZE)
  hint:SetText(RingEditor.HINT_TEXT)
  hint:Hide()
end

-- Escape: Blizzard's CloseSpecialWindows hides every shown frame named in UISpecialFrames.
local function AddToSpecialFrames()
  local list = UISpecialFrames
  if type(list) ~= "table" then return end
  for _, name in ipairs(list) do
    if name == EDITOR_NAME then return end
  end
  -- The one write into a Blizzard table in this file (the documented way to get Escape).
  list[#list + 1] = EDITOR_NAME -- luacheck: ignore 122
end

local function ClearPressed()
  pressed.B, pressed.Y = nil, nil
end

local function OnShow()
  ClearPressed()
  Bind()
end

local function OnHide()
  ClearPressed()
  Unbind()
  CloseRename()
  ToBrowse()
  if footer then ControllerUI.HideFooter(footer) end
end

local function CreateWindow()
  local parent = type(UIParent) == "table" and UIParent or nil
  frame = NewFromTemplate("Frame", EDITOR_NAME, parent, WINDOW_TEMPLATE)
  frame:Hide()
  frame:SetSize(WIDTH, HEIGHT)
  frame:SetPoint("CENTER", parent, "CENTER", 0, 0)
  frame:SetFrameStrata("DIALOG")
  frame:SetClampedToScreen(true)
  frame:EnableMouse(true)
  if TemplateArtUsable() then
    UseTemplateArt()
  else
    DisarmTemplate()
    NewWindowArt()
  end
  NewTabInset()
  NewHint()
  for i = 1, TAB_COUNT do tabs[i] = NewTab(i) end
  for n = 1, RingEditorState.SLOTS do slots[n] = NewSlot(n) end
  for i, name in ipairs(RingEditorState.BUTTONS) do panelButtons[i] = NewPanelButton(i, name) end
  NewPicker()
  Bar.NewBarPicker()
  NewConfirmPanel()
  NewKeyButtons()
  footer = ControllerUI.NewFooter(FOOTER_NAME, frame, FOOTER_KEYS)
  footer:ClearAllPoints()
  footer:SetPoint("TOP", frame, "BOTTOM", 0, -4)
  frame:SetScript("OnShow", OnShow)
  frame:SetScript("OnHide", OnHide)
  AddToSpecialFrames()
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

--- Opens the editor on ring `id` (case-insensitive; the first ring when nil or unknown). Out of
-- combat only, with rings on and available; otherwise prints why. Closes any open ring first.
-- Returns true when the editor is shown.
function RingEditor.Open(id)
  local why = Refusal()
  if why then
    Print(why)
    return false
  end
  ns.Ring.CloseAll()
  if not frame then CreateWindow() end
  if not frame:IsShown() then state = RingEditorState.New() end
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

--- Hides the editor (its OnHide clears the bindings and drops any move/picker/confirm).
function RingEditor.Close()
  if frame and frame:IsShown() then frame:Hide() end
end

function RingEditor.IsRenaming() return renaming end

function RingEditor.IsShown()
  return frame ~= nil and frame:IsShown() and true or false
end

--- Test and T8-T10 helpers: the window, the binding owner and the focus state (read only).
function RingEditor.GetFrame() return frame end
function RingEditor.GetOwner() return owner end
function RingEditor.GetState() return state end
function RingEditor.GetWidgets()
  return {
    tabs = tabs, slots = slots, buttons = panelButtons, hint = hint, footer = footer, picker = picker,
    confirm = confirmPanel, barPicker = Bar.widget,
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
  if unbindPending and not InCombatLockdown() and not RingEditor.IsShown() then Unbind() end
end

local function RefreshLook()
  RingEditor.Refresh(true)
end

-- The slot picker after an action bar or macro event: close it when the ring or its macro is gone,
-- else keep the focus (moved to the nearest placeable slot if the focused one turned locked).
function Bar.RefreshPlace(rings)
  if not PlaceTarget(rings) then return end
  local page = state.placePage or 1
  local function placeable(id) return ns.RingBarActions.IsPlaceable(page, id) end
  if not placeable(state.placeSlot) then
    state.placeSlot = ns.RingBarLayout.Nearest(state.placeSlot, placeable) or state.placeSlot
  end
end

-- Bag, spell and item-data events can arrive in bursts (one GET_ITEM_INFO_RECEIVED per item), and
-- each would redraw everything. They only queue a redraw for the next frame; one redraw runs.
local function FlushQueued()
  refreshQueued = false
  if not RingEditor.IsShown() then return end
  if state.mode == "picker" then
    local rings = LiveRings()
    Sync(rings)
    if state.mode == "picker" then RebuildPickerRows(SelectedRing(rings)) end
  elseif Bar.IsPlacing() then
    local rings = LiveRings()
    Sync(rings)
    if Bar.IsPlacing() then Bar.RefreshPlace(rings) end
  end
  RingEditor.Refresh()
end

local function RefreshShown()
  if refreshQueued or not RingEditor.IsShown() then return end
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
-- Spell rank text arriving after a load request (SpellDocumentation.lua); unverified on Forever.
pcall(ns.RegisterEvent, "SPELL_DATA_LOAD_RESULT", RefreshShown)
pcall(ns.RegisterEvent, "SPELL_TEXT_UPDATE", RefreshShown)
-- The slot picker's page (spec 016): a slot changed, or a macro's name or icon
-- (ActionBarFrameDocumentation.lua, UIMacrosDocumentation.lua in the export's generated docs).
pcall(ns.RegisterEvent, "ACTIONBAR_SLOT_CHANGED", RefreshShown)
pcall(ns.RegisterEvent, "UPDATE_MACROS", RefreshShown)
-- In the export's generated docs (LoadingScreenDocumentation.lua, InputDocumentation.lua);
-- unverified on Forever, so an unknown event must not break the rest of the file.
pcall(ns.RegisterEvent, "LOADING_SCREEN_ENABLED", OnLoadingScreen)
pcall(ns.RegisterEvent, "INPUT_DEVICE_INTERFACE_TRANSITION", RefreshLook)

ns.RegisterSlashCommand("rings", function() RingEditor.Open() end, "Open the ring editor")
