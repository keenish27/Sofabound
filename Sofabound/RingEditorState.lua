-- Ring editor focus model (no WoW API calls, no frames). The editor frame (RingEditor.lua)
-- only draws this state and runs the actions it returns.
--
-- State fields: area ("tabs"|"slots"|"style"|"buttons"), tab (focused tab index), selected
-- (selected ring index or nil), slot (focused slot 1..8; the move target in move mode), button (1..4),
-- styleColumn (1..4, spec 023),
-- mode ("browse"|"move"|"picker"|"confirm"|"styleList", and the slot picker's two), held (slot being
-- moved), pickerTab ("items"|"gear"|"spells"|"professions"|"mounts"|"pets"|"toys"|"emotes"), row (focused picker row).
-- Slot picker (spec 016): mode "place" (the gamepad bar grid) and "placeConfirm" (Replace X with
-- Ring N?, kept apart from "confirm" so B goes back to the picker). Fields placePage (1..3),
-- placeSlot (page-unit ID 1..32) and placeReturn ({ area, tab, slot, button } where Y was pressed,
-- restored on B). OpenPlace enters it. The context gives placeable(page, id) and
-- slotState(page, id) ("empty"|"thisRing"|"otherRing"|"other"|"locked"); a missing callback means
-- every slot is locked. In "place": D-pad moves between placeable slots (RingBarLayout.Move), LB/RB
-- step the page (no wrap, same ID, nearest placeable if it is locked there), A on empty returns
-- placeSlot, on another action or ring returns placeAsk and switches to placeConfirm, on this ring
-- returns placeAlready; X returns removeSlot on a ring macro; B returns closePlace.
--
-- The Style row (spec 023) sits between the slot grid and the panel buttons: area "style".
-- Down from a bottom-row slot enters it with styleColumn = slot - 4; Up from panel button b enters it
-- with styleColumn = b. From the row, Down focuses button styleColumn and Up focuses slot
-- 4 + styleColumn, so the two ways in and out match and turning back returns to where the player
-- came from. Left and Right always return `{ name = "stepStyle", step = -1 or 1 }` and never leave
-- the row (the frame decides whether the step can move and saves it). A returns openStyleList, X does
-- nothing, B goes back to the tabs, Y and LB/RB work as in the rest of browse. Move mode keeps its
-- own two-row grid and can't reach the row. FocusStyle is the mouse's way in.
--
-- Mode "styleList" is the row's open list. The area stays "style". Up and Down return
-- `{ name = "moveStyleHighlight", step = -1 or 1 }`, A chooseStyle and B closeStyleList. Every other
-- key does nothing. The highlight is the list's own. Only the frame changes to and from this mode,
-- together with opening and closing the list (which can refuse to open), so the two always match.
--
-- Handle(state, key, ctx) mutates the focus and returns an action table `{ name, ... }` or nil.
-- Modes are changed here too: openPicker -> picker, pickUp -> move, pressButton clear/delete ->
-- confirm; every other mode action returns to browse, except the list's (see above). The frame can
-- override with SetMode.
--
-- Prompts(state, ctx) returns an array of six entries for A, B, X, Y, LB, RB. An entry is
-- `{ key, label, enabled }`, or nil when the key means nothing in that mode (so iterate 1..6,
-- don't use #).
local _, ns = ...

local type, floor, ipairs = type, math.floor, ipairs

local RingEditorState = {}
ns.RingEditorState = RingEditorState

local SLOTS = 8
local COLS = 4
local BUTTONS = { "clear", "delete", "rename", "place" }
RingEditorState.SLOTS = SLOTS
RingEditorState.COLUMNS = COLS
RingEditorState.BUTTONS = BUTTONS

local KEYS = { "A", "B", "X", "Y", "LB", "RB" }
RingEditorState.PROMPT_KEYS = KEYS

-- The picker's tabs, in order (the same list as RingPicker.TABS; RingPicker loads after this file,
-- and a test checks they match). LB/RB step through them without wrap.
local PICKER_TABS = { "items", "gear", "spells", "professions", "mounts", "pets", "toys", "emotes" }
RingEditorState.PICKER_TABS = PICKER_TABS

local function PickerTabIndex(name)
  for i, tab in ipairs(PICKER_TABS) do
    if tab == name then return i end
  end
  return nil
end

local PLACE_PAGES = 3

local DPAD = { UP = true, DOWN = true, LEFT = true, RIGHT = true }

local function Num(value, default)
  if type(value) == "number" and value == value then return value end
  return default
end

local function Context(ctx)
  ctx = type(ctx) == "table" and ctx or {}
  return {
    ringCount = floor(Num(ctx.ringCount, 0)),
    filled = floor(Num(ctx.filled, 0)),
    maxRings = floor(Num(ctx.maxRings, 8)),
    rowCount = floor(Num(ctx.rowCount, 0)),
    rowDisabled = type(ctx.rowDisabled) == "function" and ctx.rowDisabled or nil,
    placeable = type(ctx.placeable) == "function" and ctx.placeable or nil,
    slotState = type(ctx.slotState) == "function" and ctx.slotState or nil,
  }
end

local function Clamp(value, low, high)
  if value < low then return low end
  if value > high then return high end
  return value
end

function RingEditorState.New()
  return {
    area = "tabs", tab = 1, selected = nil, slot = 1, button = 1,
    mode = "browse", held = nil, pickerTab = "items", row = 1, styleColumn = 1,
  }
end

function RingEditorState.SetMode(state, mode)
  state.mode = mode
  if mode == "picker" then
    state.row = 1
    state.pickerTab = "items"
  end
  if mode ~= "move" then state.held = nil end
end

function RingEditorState.SetSelected(state, index)
  state.selected = index
  if index then state.tab = index end
end

function RingEditorState.FocusSlot(state, n)
  state.area = "slots"
  state.slot = Clamp(floor(Num(n, 1)), 1, SLOTS)
end

-- The Add ring tab is the last tab, and only below the ring limit (spec 012).
local function HasAddTab(c)
  return c.ringCount < c.maxRings
end

--- Number of tabs shown: the rings, plus Add ring below the limit; at least 1.
function RingEditorState.TabCount(ctx)
  local c = Context(ctx)
  local count = HasAddTab(c) and c.ringCount + 1 or c.ringCount
  return count < 1 and 1 or count
end

--- Pulls the focus back into range after a delete or a change made outside the editor.
function RingEditorState.Clamp(state, ctx)
  local c = Context(ctx)
  if c.ringCount <= 0 then
    state.selected = nil
    state.tab = 1
    state.area = "tabs"
  else
    state.selected = Clamp(state.selected or 1, 1, c.ringCount)
    state.tab = Clamp(state.tab, 1, RingEditorState.TabCount(c))
  end
  state.slot = Clamp(state.slot, 1, SLOTS)
  state.button = Clamp(state.button, 1, #BUTTONS)
  state.styleColumn = Clamp(floor(Num(state.styleColumn, 1)), 1, COLS)
  if not state.selected and state.mode ~= "browse" then
    RingEditorState.SetMode(state, "browse")
  end
  if state.mode == "move" and (not state.held or state.held > c.filled) then
    RingEditorState.SetMode(state, "browse")
  end
  state.row = Clamp(state.row, 1, c.rowCount > 0 and c.rowCount or 1)
end

local function GridMove(slot, key)
  local col, row = (slot - 1) % COLS, floor((slot - 1) / COLS)
  if key == "UP" then
    return row > 0 and slot - COLS or nil
  elseif key == "DOWN" then
    return row < 1 and slot + COLS or nil
  elseif key == "LEFT" then
    return col > 0 and slot - 1 or nil
  end
  return col < COLS - 1 and slot + 1 or nil
end

local function BackToTabs(state)
  state.area = "tabs"
  if state.selected then state.tab = state.selected end
end

local function TabsKey(state, key, c)
  local last = RingEditorState.TabCount(c)
  if key == "UP" then
    state.tab = Clamp(state.tab - 1, 1, last)
  elseif key == "DOWN" then
    state.tab = Clamp(state.tab + 1, 1, last)
  elseif key == "RIGHT" then
    if state.selected then state.area = "slots" end
  elseif key == "A" then
    if c.ringCount <= 0 or (HasAddTab(c) and state.tab == c.ringCount + 1) then
      return { name = "createRing" }
    end
    state.tab = Clamp(state.tab, 1, last)
    RingEditorState.SetSelected(state, state.tab)
    return { name = "selectTab", index = state.tab }
  elseif key == "Y" then
    if state.tab <= c.ringCount then
      RingEditorState.SetSelected(state, state.tab)
      return { name = "place", ringIndex = state.tab }
    end
  elseif key == "B" then
    return { name = "close" }
  end
end

local function SlotsKey(state, key, c)
  if DPAD[key] then
    if key == "DOWN" and state.slot > COLS then
      state.area = "style"
      state.styleColumn = state.slot - COLS
      return
    end
    if key == "LEFT" and (state.slot - 1) % COLS == 0 then
      BackToTabs(state)
      return
    end
    state.slot = GridMove(state.slot, key) or state.slot
  elseif key == "A" then
    if state.slot > c.filled then
      if c.filled >= SLOTS then return end
      state.slot = c.filled + 1
      RingEditorState.SetMode(state, "picker")
      return { name = "openPicker", slot = state.slot }
    end
    state.held = state.slot
    state.mode = "move"
    return { name = "pickUp", slot = state.slot }
  elseif key == "X" then
    if state.slot <= c.filled then return { name = "remove", slot = state.slot } end
  end
end

local function StyleKey(state, key)
  if key == "UP" then
    state.area = "slots"
    state.slot = COLS + state.styleColumn
  elseif key == "DOWN" then
    state.area = "buttons"
    state.button = state.styleColumn
  elseif key == "LEFT" then
    return { name = "stepStyle", step = -1 }
  elseif key == "RIGHT" then
    return { name = "stepStyle", step = 1 }
  elseif key == "A" then
    return { name = "openStyleList" }
  end
end

local function StyleListKey(_, key)
  if key == "UP" then
    return { name = "moveStyleHighlight", step = -1 }
  elseif key == "DOWN" then
    return { name = "moveStyleHighlight", step = 1 }
  elseif key == "A" then
    return { name = "chooseStyle" }
  elseif key == "B" then
    return { name = "closeStyleList" }
  end
end

--- Mouse focus on the Style row (a click on its box or one of its arrows). The column comes from where the
-- focus is now: the slot's column, the button's number, or the stored column from anything else.
function RingEditorState.FocusStyle(state)
  if type(state) ~= "table" then return end
  if state.area == "slots" then
    state.styleColumn = Clamp(floor(Num(state.slot, 1) - 1) % COLS + 1, 1, COLS)
  elseif state.area == "buttons" then
    state.styleColumn = Clamp(floor(Num(state.button, 1)), 1, COLS)
  else
    state.styleColumn = Clamp(floor(Num(state.styleColumn, 1)), 1, COLS)
  end
  state.area = "style"
end

local function ButtonsKey(state, key, c)
  if key == "UP" then
    state.area = "style"
    state.styleColumn = state.button
  elseif key == "LEFT" then
    if state.button == 1 then BackToTabs(state) else state.button = state.button - 1 end
  elseif key == "RIGHT" then
    state.button = Clamp(state.button + 1, 1, #BUTTONS)
  elseif key == "A" then
    local name = BUTTONS[state.button]
    if name == "clear" and c.filled == 0 then return end
    if name == "clear" or name == "delete" then state.mode = "confirm" end
    return { name = "pressButton", button = name }
  end
end

local function BrowseKey(state, key, c)
  if key == "LB" or key == "RB" then
    local target = state.selected and state.selected + (key == "LB" and -1 or 1)
    if target and target >= 1 and target <= c.ringCount then
      RingEditorState.SetSelected(state, target)
      return { name = "selectTab", index = target }
    end
    return
  end
  if state.area == "tabs" then
    return TabsKey(state, key, c)
  end
  if key == "Y" then
    if state.selected then return { name = "place", ringIndex = state.selected } end
    return
  end
  if key == "B" then
    BackToTabs(state)
    return
  end
  if state.area == "slots" then return SlotsKey(state, key, c) end
  if state.area == "style" then return StyleKey(state, key) end
  return ButtonsKey(state, key, c)
end

local function MoveKey(state, key, c)
  local held = state.held
  if DPAD[key] then
    state.slot = GridMove(state.slot, key) or state.slot
  elseif key == "B" then
    state.slot = held or state.slot
    RingEditorState.SetMode(state, "browse")
    return { name = "cancelMove" }
  elseif key == "A" then
    local target = state.slot
    RingEditorState.SetMode(state, "browse")
    if target == held then
      return { name = "cancelMove" }
    elseif target <= c.filled then
      return { name = "swap", a = held, b = target }
    end
    state.slot = Clamp(c.filled, 1, SLOTS)
    return { name = "moveToEnd", from = held }
  end
end

local function RowDisabled(c, row)
  return c.rowDisabled ~= nil and c.rowDisabled(row) and true or false
end

--- Opens picker tab `name` (row back to 1). Returns the pickerTab action, or nil when `name` is not
-- a tab or is already open. The mouse clicks on the tabs use this; LB/RB step through it.
function RingEditorState.SetPickerTab(state, name)
  if type(state) ~= "table" or not PickerTabIndex(name) or state.pickerTab == name then return nil end
  state.pickerTab = name
  state.row = 1
  return { name = "pickerTab", tab = name }
end

local function StepPickerTab(state, step)
  local target = PICKER_TABS[(PickerTabIndex(state.pickerTab) or 1) + step]
  if not target then return nil end
  return RingEditorState.SetPickerTab(state, target)
end

local function PickerKey(state, key, c)
  if key == "UP" then
    state.row = Clamp(state.row - 1, 1, c.rowCount > 0 and c.rowCount or 1)
  elseif key == "DOWN" then
    state.row = Clamp(state.row + 1, 1, c.rowCount > 0 and c.rowCount or 1)
  elseif key == "A" then
    if c.rowCount < 1 or state.row > c.rowCount or RowDisabled(c, state.row) then return end
    local row = state.row
    RingEditorState.SetMode(state, "browse")
    return { name = "pickerAdd", row = row }
  elseif key == "LB" then
    return StepPickerTab(state, -1)
  elseif key == "RB" then
    return StepPickerTab(state, 1)
  elseif key == "B" then
    RingEditorState.SetMode(state, "browse")
    return { name = "closePicker" }
  end
end

local function ConfirmKey(state, key)
  if key == "A" then
    RingEditorState.SetMode(state, "browse")
    return { name = "confirm" }
  elseif key == "B" then
    RingEditorState.SetMode(state, "browse")
    return { name = "cancelConfirm" }
  end
end

---------------------------------------------------------------------------------------------------
-- Slot picker (spec 016)

local function PlaceFocus(state)
  return { area = state.area, tab = state.tab, slot = state.slot, button = state.button }
end

--- Enters the slot picker on `page` (1..3) at page-unit slot `slot`. The editor focus is saved so B
-- can restore it.
function RingEditorState.OpenPlace(state, page, slot)
  if type(state) ~= "table" then return end
  state.placeReturn = PlaceFocus(state)
  state.mode = "place"
  state.held = nil
  state.placePage = Clamp(floor(Num(page, 1)), 1, PLACE_PAGES)
  state.placeSlot = Clamp(floor(Num(slot, 1)), 1, 32)
end

--- Mouse click on a slot: focus it (and its page).
function RingEditorState.SetPlaceSlot(state, page, slot)
  if type(state) ~= "table" then return end
  state.placePage = Clamp(floor(Num(page, state.placePage or 1)), 1, PLACE_PAGES)
  state.placeSlot = Clamp(floor(Num(slot, state.placeSlot or 1)), 1, 32)
end

--- Mouse click on a page tab. Returns the placePage action on change, else nil. The slot ID is kept
-- (nearest placeable one when it is locked on that page) when `c` supplies placeable.
function RingEditorState.SetPlacePage(state, page, ctx)
  if type(state) ~= "table" or type(page) ~= "number" or page ~= floor(page) then return nil end
  if page < 1 or page > PLACE_PAGES or page == state.placePage then return nil end
  local c = Context(ctx)
  local id = state.placeSlot or 1
  if c.placeable then
    local layout = ns.RingBarLayout
    id = layout and layout.Nearest(id, function(i) return c.placeable(page, i) end)
    if not id then return nil end
  end
  state.placePage = page
  state.placeSlot = id
  return { name = "placePage", page = page }
end

--- Leaves the slot picker: restores the editor focus saved by OpenPlace, clears it and goes back to
-- browse. B uses it; the frame calls it after a successful place.
function RingEditorState.ClosePlace(state)
  if type(state) ~= "table" then return end
  local back = state.placeReturn
  if type(back) == "table" then
    state.area, state.tab, state.slot, state.button = back.area, back.tab, back.slot, back.button
  end
  state.placeReturn = nil
  state.mode = "browse"
end

local function StepPlacePage(state, step, c)
  return RingEditorState.SetPlacePage(state, (state.placePage or 1) + step, c)
end

local function SlotState(state, c)
  if not c.slotState then return "locked" end
  return c.slotState(state.placePage, state.placeSlot)
end

local function PlaceKey(state, key, c)
  local page = state.placePage
  if DPAD[key] then
    local layout = ns.RingBarLayout
    if layout and c.placeable then
      state.placeSlot = layout.Move(state.placeSlot, key, function(i) return c.placeable(page, i) end)
    end
  elseif key == "LB" then
    return StepPlacePage(state, -1, c)
  elseif key == "RB" then
    return StepPlacePage(state, 1, c)
  elseif key == "A" then
    local slotState = SlotState(state, c)
    if slotState == "empty" then
      return { name = "placeSlot", page = page, slot = state.placeSlot }
    elseif slotState == "other" or slotState == "otherRing" then
      state.mode = "placeConfirm"
      return { name = "placeAsk", page = page, slot = state.placeSlot }
    elseif slotState == "thisRing" then
      return { name = "placeAlready", page = page, slot = state.placeSlot }
    end
  elseif key == "X" then
    local slotState = SlotState(state, c)
    if slotState == "thisRing" or slotState == "otherRing" then
      return { name = "removeSlot", page = page, slot = state.placeSlot }
    end
  elseif key == "B" then
    RingEditorState.ClosePlace(state)
    return { name = "closePlace" }
  end
end

local function PlaceConfirmKey(state, key)
  if key == "A" then
    state.mode = "place"
    return { name = "placeConfirmed", page = state.placePage, slot = state.placeSlot }
  elseif key == "B" then
    state.mode = "place"
    return { name = "placeCancel" }
  end
end

local MODES = {
  browse = BrowseKey, move = MoveKey, picker = PickerKey, confirm = ConfirmKey,
  place = PlaceKey, placeConfirm = PlaceConfirmKey, styleList = StyleListKey,
}

function RingEditorState.Handle(state, key, ctx)
  if type(state) ~= "table" or type(key) ~= "string" then return nil end
  local handler = MODES[state.mode]
  if not handler then return nil end
  return handler(state, key, Context(ctx))
end

local function Item(key, label, enabled)
  return { key = key, label = label, enabled = enabled and true or false }
end

local function BumperPrompts(state, c, out)
  out[5] = Item("LB", "Previous", state.selected ~= nil and state.selected > 1)
  out[6] = Item("RB", "Next", state.selected ~= nil and state.selected < c.ringCount)
end

local function BrowsePrompts(state, c, out)
  out[2] = Item("B", state.area == "tabs" and "Close" or "Back", true)
  BumperPrompts(state, c, out)
  if state.area == "tabs" then
    local onRing = not (HasAddTab(c) and state.tab > c.ringCount)
    out[1] = Item("A", onRing and "Select" or "Add ring", true)
    out[4] = Item("Y", "Place", onRing)
  elseif state.area == "slots" then
    local filled = state.slot <= c.filled
    out[1] = Item("A", filled and "Move" or "Add", filled or c.filled < SLOTS)
    out[3] = Item("X", "Remove", filled)
    out[4] = Item("Y", "Place", state.selected ~= nil)
  elseif state.area == "style" then
    out[1] = Item("A", "Select", true)
    out[4] = Item("Y", "Place", state.selected ~= nil)
  else
    out[1] = Item("A", "Press", not (BUTTONS[state.button] == "clear" and c.filled == 0))
    out[4] = Item("Y", "Place", state.selected ~= nil)
  end
end

local function MovePrompts(state, c, out)
  local label = "Move to end"
  if state.slot == state.held then
    label = "Cancel"
  elseif state.slot <= c.filled then
    label = "Swap"
  end
  out[1] = Item("A", label, true)
  out[2] = Item("B", "Cancel", true)
end

local function PickerPrompts(state, c, out)
  local canAdd = c.rowCount > 0 and state.row <= c.rowCount and not RowDisabled(c, state.row)
  out[1] = Item("A", "Add", canAdd)
  out[2] = Item("B", "Back", true)
  local index = PickerTabIndex(state.pickerTab) or 1
  out[5] = Item("LB", "Previous tab", index > 1)
  out[6] = Item("RB", "Next tab", index < #PICKER_TABS)
end

local function ConfirmPrompts(_, _, out)
  out[1] = Item("A", "Confirm", true)
  out[2] = Item("B", "Cancel", true)
end

local function StyleListPrompts(_, _, out)
  out[1] = Item("A", "Select", true)
  out[2] = Item("B", "Cancel", true)
end

local function PlacePrompts(state, c, out)
  local slotState = SlotState(state, c)
  local page = state.placePage or 1
  out[1] = Item("A", "Place", slotState == "empty" or slotState == "other" or slotState == "otherRing")
  out[2] = Item("B", "Back", true)
  out[3] = Item("X", "Remove", slotState == "thisRing" or slotState == "otherRing")
  out[5] = Item("LB", "Previous page", page > 1)
  out[6] = Item("RB", "Next page", page < PLACE_PAGES)
end

local PROMPTS = {
  browse = BrowsePrompts, move = MovePrompts, picker = PickerPrompts, confirm = ConfirmPrompts,
  place = PlacePrompts, placeConfirm = ConfirmPrompts, styleList = StyleListPrompts,
}

function RingEditorState.Prompts(state, ctx)
  local out = {}
  local builder = type(state) == "table" and PROMPTS[state.mode]
  if builder then builder(state, Context(ctx), out) end
  return out
end
