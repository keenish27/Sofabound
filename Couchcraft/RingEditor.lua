-- The ring editor window (spec 011): one tab per ring on the left (then "Add ring"), the selected
-- ring's 8 slots as a 4x2 grid on the right (slot 1 top left, numbers shown), four panel buttons
-- under the grid, and a controller footer. The focus model and the controller map live in
-- RingEditorState.lua (pure); this file only draws that state and runs the actions it returns.
-- Every edit goes through the Rings edit API (Rings.lua), which holds the combat and macro rules.
--
-- Names (spec 011 design decision 1): every global here is "CouchcraftRing_" + a name, so no
-- ring ID (letters and digits only) can collide with it:
--  * CouchcraftRing_Editor: the window, a plain unprotected frame (no template), strata DIALOG.
--  * CouchcraftRing_Editor_A, _B, _X, _Y, _LB, _RB, _Up, _Down, _Left, _Right: plain (insecure,
--    unprotected) buttons that the controller keys click; 1x1, transparent, mouse-disabled.
--  * CouchcraftRing_EditorFooter: the footer (ControllerUI.NewFooter).
--
-- Rules for this file (combat and taint):
--  * Controller keys are bound only with SetOverrideBindingClick on a private owner frame, to the
--    buttons above, only while the window is shown and out of combat; ClearOverrideBindings(owner)
--    runs in the window's OnHide. While bound, a 0.2 s poll re-takes the keys when another owner
--    took one (GetBindingAction), as AHBuyConfirm does. Nothing here touches Blizzard's gamepad frame manager, binding
--    manager or binding groups, SetBinding, SetBindingClick or SaveBindings.
--  * The editor works out of combat only. Open refuses in combat; PLAYER_REGEN_DISABLED hides the
--    window at once (an unprotected frame; the handler runs before lockdown starts, so the clear is
--    still allowed). If lockdown has already started, the clear waits for PLAYER_REGEN_ENABLED and
--    the bound buttons do nothing meanwhile. Every close drops move/picker/confirm state; edits only
--    happen in a completed action, so nothing half-done is saved.
--  * Escape: the window's name is added once to UISpecialFrames, so Blizzard's Escape handling
--    hides it. That's fine for an unprotected frame (the protected ring frames are never added).
--  * Open can run from a ring button's insecure PostClick, possibly during a macro /click from
--    Blizzard's gamepad action bar. On that path it only closes open rings (Ring.CloseAll), shows
--    this frame and sets its own override bindings: no UI panel calls, no Settings panel, no
--    Blizzard binding state.
--  * Rings are read from Rings.All() each time (never kept across a change) and retired instances
--    are skipped. The selection follows the saved record table, so a rename keeps it.
local _, ns = ...

local type, ipairs, pcall, tostring = type, ipairs, pcall, tostring
local InCombatLockdown, CreateFrame = InCombatLockdown, CreateFrame
-- UIParent and UISpecialFrames are read at call time.

local RingEditorState = ns.RingEditorState
local ControllerUI = ns.ControllerUI

local RingEditor = {}
ns.RingEditor = RingEditor

local EDITOR_NAME = "CouchcraftRing_Editor"
local FOOTER_NAME = "CouchcraftRing_EditorFooter"
RingEditor.NAME = EDITOR_NAME
RingEditor.HINT_TEXT = "Add a ring to get started."
RingEditor.ADD_RING_TEXT = "Add ring"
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

-- Layout (pixels). Start values; tuned in game.
local WIDTH, HEIGHT = 600, 400
local TAB_X, TAB_Y, TAB_W, TAB_H, TAB_GAP = 16, -48, 164, 30, 4
local GRID_X, GRID_Y, SLOT_SIZE, SLOT_GAP = 200, -48, 88, 8
local ICON_SIZE = 40
local BUTTON_Y, BUTTON_W, BUTTON_H = -250, 92, 26
-- Seconds between checks that the editor still owns its keys while bound.
local POLL_INTERVAL = 0.2
RingEditor.POLL_INTERVAL = POLL_INTERVAL
local TAB_COUNT = 9 -- MAX_RINGS ring tabs + the Add ring tab

local FOCUS_COLOR = { 1, 0.82, 0, 0.35 }
local SELECTED_COLOR = { 1, 1, 1, 0.12 }
local HELD_COLOR = { 0.2, 0.8, 0.2, 0.45 }
local CELL_COLOR = { 0, 0, 0, 0.5 }

local state = RingEditorState.New()
local frame, owner, pollFrame, footer, hint
local tabs, slots, panelButtons = {}, {}, {}
local bound = false          -- the keys are bound on `owner`
local unbindPending = false  -- the window hid in lockdown; clear the keys at PLAYER_REGEN_ENABLED
local selectedRecord = nil   -- the saved record of the selected ring (survives a rename)
local modeRecord, modeKey = nil, nil -- the ring a move/picker/confirm is for (record and key)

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
  return {
    ringCount = #rings,
    filled = SliceCount(SelectedRing(rings)),
    maxRings = ns.RingData.MAX_RINGS,
    rowCount = 0,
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
end

local function Print(message)
  if message ~= nil then ns.Print(message) end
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

local function DrawTabs(rings)
  local browsing = state.mode == "browse" and state.area == "tabs"
  local count = #rings
  local wanted = Rings().WantedIcon
  for i, tab in ipairs(tabs) do
    if i <= count then
      tab.label:SetText(rings[i].names.display)
      tab.icon:SetTexture(wanted(rings[i].record))
      tab.icon:Show()
      tab.plus:Hide()
      tab:Show()
    elseif i == count + 1 then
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
    slot.name:SetText(info.name)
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

local function DrawButtons()
  local focusButtons = state.mode == "browse" and state.area == "buttons"
  for i, button in ipairs(panelButtons) do
    button.focus:SetShown(focusButtons and state.button == i)
    button:Show()
  end
end

local function HideRightPanel()
  for _, slot in ipairs(slots) do slot:Hide() end
  for _, button in ipairs(panelButtons) do button:Hide() end
end

local function DrawFooter(rings, refreshLook)
  if not ControllerUI.IsGamepadStyle() then
    ControllerUI.HideFooter(footer)
    return
  end
  ControllerUI.SetFooterPrompts(footer, RingEditorState.Prompts(state, Context(rings)), refreshLook)
end

local function Draw(rings, refreshLook)
  DrawTabs(rings)
  local ring = SelectedRing(rings)
  if ring then
    hint:Hide()
    DrawSlots(ring)
    DrawButtons()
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
  if state.mode == "browse" then
    SetModeTarget(nil)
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

-- Wired by later tasks (T8 picker, T9 confirm/rename, T10 place). For now they only record which
-- ring a picker or confirm is for, so a change to that ring drops back to browse.
function ACTIONS.openPicker(_, rings)
  SetModeTarget(SelectedRing(rings))
end

function ACTIONS.pressButton(action, rings)
  if action.button == "clear" or action.button == "delete" then
    SetModeTarget(SelectedRing(rings))
  end
end

function ACTIONS.place() end
function ACTIONS.pickerAdd() end
function ACTIONS.pickerTab() end
function ACTIONS.confirm() SetModeTarget(nil) end
function ACTIONS.closePicker() SetModeTarget(nil) end
function ACTIONS.cancelConfirm() SetModeTarget(nil) end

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
  local action = RingEditorState.Handle(state, input, Context(rings))
  -- The state may have moved the selection (LB/RB, A or Y on a tab): follow it before any edit.
  local selected = SelectedRing(rings)
  selectedRecord = selected and selected.record or nil
  if action then RunAction(action, rings) end
  RingEditor.Refresh()
end

--- A mouse click on a tab, slot or panel button: focus it and act like A. During a move, a slot
-- click drops there and any other click cancels the move first.
local function OnMouseClick(area, index)
  if not frame or not frame:IsShown() or InCombatLockdown() then return end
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

---------------------------------------------------------------------------
-- Frames (created once, on the first Open, out of combat)
---------------------------------------------------------------------------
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

local function NewTab(i)
  local tab = NewCell(frame, TAB_W, TAB_H)
  tab:SetPoint("TOPLEFT", frame, "TOPLEFT", TAB_X, TAB_Y - (i - 1) * (TAB_H + TAB_GAP))
  tab.selected = tab:CreateTexture(nil, "BORDER")
  tab.selected:SetAllPoints()
  SetColor(tab.selected, SELECTED_COLOR)
  tab.selected:Hide()
  tab.icon = tab:CreateTexture(nil, "ARTWORK")
  tab.icon:SetSize(TAB_H - 6, TAB_H - 6)
  tab.icon:SetPoint("LEFT", tab, "LEFT", 3, 0)
  tab.plus = tab:CreateFontString(nil, "ARTWORK", "GameFontNormalLarge")
  tab.plus:SetPoint("CENTER", tab.icon, "CENTER", 0, 0)
  tab.plus:SetText("+")
  tab.label = tab:CreateFontString(nil, "ARTWORK", "GameFontNormal")
  tab.label:SetPoint("LEFT", tab, "LEFT", TAB_H + 4, 0)
  tab.label:SetJustifyH("LEFT")
  tab:SetScript("OnClick", function() OnMouseClick("tabs", i) end)
  return tab
end

local function NewSlot(n)
  local slot = NewCell(frame, SLOT_SIZE, SLOT_SIZE)
  local col, row = (n - 1) % RingEditorState.COLUMNS, math.floor((n - 1) / RingEditorState.COLUMNS)
  slot:SetPoint("TOPLEFT", frame, "TOPLEFT", GRID_X + col * (SLOT_SIZE + SLOT_GAP),
    GRID_Y - row * (SLOT_SIZE + SLOT_GAP))
  slot.held = slot:CreateTexture(nil, "BORDER")
  slot.held:SetAllPoints()
  SetColor(slot.held, HELD_COLOR)
  slot.held:Hide()
  slot.icon = slot:CreateTexture(nil, "ARTWORK")
  slot.icon:SetSize(ICON_SIZE, ICON_SIZE)
  slot.icon:SetPoint("TOP", slot, "TOP", 0, -14)
  slot.number = slot:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  slot.number:SetPoint("TOPLEFT", slot, "TOPLEFT", 4, -4)
  slot.plus = slot:CreateFontString(nil, "ARTWORK", "GameFontNormalHuge")
  slot.plus:SetPoint("CENTER", slot, "CENTER", 0, 4)
  slot.plus:SetText("+")
  slot.name = slot:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
  slot.name:SetPoint("BOTTOM", slot, "BOTTOM", 0, 6)
  slot.name:SetWidth(SLOT_SIZE - 6)
  slot:SetScript("OnClick", function() OnMouseClick("slots", n) end)
  return slot
end

local function NewPanelButton(i, name)
  local button = NewCell(frame, BUTTON_W, BUTTON_H)
  button:SetPoint("TOPLEFT", frame, "TOPLEFT", GRID_X + (i - 1) * (BUTTON_W + SLOT_GAP / 2), BUTTON_Y)
  button.label = button:CreateFontString(nil, "ARTWORK", "GameFontNormalSmall")
  button.label:SetPoint("CENTER", button, "CENTER", 0, 0)
  button.label:SetWidth(BUTTON_W - 4)
  button.label:SetText(RingEditor.BUTTON_LABELS[name])
  button.buttonName = name
  button:SetScript("OnClick", function() OnMouseClick("buttons", i) end)
  return button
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
    -- Act once: on the press, except B on the release, so a B that closes the editor doesn't
    -- leave its release to Blizzard's own PAD2 handling.
    button:RegisterForClicks(binding.input == "B" and "AnyUp" or "AnyDown")
    local input = binding.input
    button:SetScript("OnClick", function() RingEditor.Handle(input) end)
  end
end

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
  title:SetText("Couchcraft rings")
  hint = frame:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
  hint:SetPoint("CENTER", frame, "TOPLEFT", GRID_X + 2 * (SLOT_SIZE + SLOT_GAP), GRID_Y - SLOT_SIZE)
  hint:SetText(RingEditor.HINT_TEXT)
  hint:Hide()
  local close = CreateFrame("Button", nil, frame)
  close:SetSize(24, 24)
  close:SetPoint("TOPRIGHT", frame, "TOPRIGHT", -6, -6)
  close.label = close:CreateFontString(nil, "ARTWORK", "GameFontNormal")
  close.label:SetPoint("CENTER", close, "CENTER", 0, 0)
  close.label:SetText("X")
  close:SetScript("OnClick", function() RingEditor.Close() end)
  frame.closeButton = close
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

local function OnShow()
  Bind()
end

local function OnHide()
  Unbind()
  ToBrowse()
  if footer then ControllerUI.HideFooter(footer) end
end

local function CreateWindow()
  local parent = type(UIParent) == "table" and UIParent or nil
  frame = CreateFrame("Frame", EDITOR_NAME, parent)
  frame:Hide()
  frame:SetSize(WIDTH, HEIGHT)
  frame:SetPoint("CENTER", parent, "CENTER", 0, 0)
  frame:SetFrameStrata("DIALOG")
  frame:SetClampedToScreen(true)
  frame:EnableMouse(true)
  NewWindowArt()
  for i = 1, TAB_COUNT do tabs[i] = NewTab(i) end
  for n = 1, RingEditorState.SLOTS do slots[n] = NewSlot(n) end
  for i, name in ipairs(RingEditorState.BUTTONS) do panelButtons[i] = NewPanelButton(i, name) end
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

function RingEditor.IsShown()
  return frame ~= nil and frame:IsShown() and true or false
end

--- Test and T8-T10 helpers: the window, the binding owner and the focus state (read only).
function RingEditor.GetFrame() return frame end
function RingEditor.GetOwner() return owner end
function RingEditor.GetState() return state end
function RingEditor.GetWidgets()
  return { tabs = tabs, slots = slots, buttons = panelButtons, hint = hint, footer = footer }
end

---------------------------------------------------------------------------
-- Events
---------------------------------------------------------------------------
local function OnRegenDisabled()
  RingEditor.Close()
end

local function OnRegenEnabled()
  if unbindPending and not InCombatLockdown() and not RingEditor.IsShown() then Unbind() end
end

local function RefreshLook()
  RingEditor.Refresh(true)
end

local function RefreshShown()
  RingEditor.Refresh()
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
-- In the export's generated docs (LoadingScreenDocumentation.lua, InputDocumentation.lua);
-- unverified on Forever, so an unknown event must not break the rest of the file.
pcall(ns.RegisterEvent, "LOADING_SCREEN_ENABLED", RingEditor.Close)
pcall(ns.RegisterEvent, "INPUT_DEVICE_INTERFACE_TRANSITION", RefreshLook)

ns.RegisterSlashCommand("rings", function() RingEditor.Open() end, "Open the ring editor")
