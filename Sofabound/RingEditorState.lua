-- Ring editor focus model (no WoW API calls, no frames). The editor frame (RingEditor.lua)
-- only draws this state and runs the actions it returns.
--
-- State fields: area ("tabs"|"slots"|"style"|"buttons"|"settings"), tab (focused tab index), selected
-- (selected ring index or nil), slot (focused slot 1..8; the move target in move mode), button (1..3),
-- styleColumn (1..4, spec 023),
-- mode ("browse"|"move"|"picker"|"confirm"|"styleList"), held (slot being moved),
-- pickerTab ("items"|"gear"|"spells"|"professions"|"mounts"|"pets"|"toys"|"emotes"|"macros"),
-- row (focused picker row).
-- Placing a ring isn't a mode: the editor is hidden meanwhile (RingEditorPlace.lua).
--
-- The area "tabs" is the ring list (cards, then New Ring). The Style row (spec 023) sits between the
-- slot grid and the bottom strip (Delete, Clear, Change Name): area "style".
-- Down from a bottom-row slot enters it with styleColumn = slot - 4, and Up leaves to slot
-- 4 + styleColumn. Down from the row goes to Change Name and Up from Change Name comes back, with
-- the column kept. Left and Right always return `{ name = "stepStyle", step = -1 or 1 }` and never leave
-- the row (the frame decides whether the step can move and saves it). A returns openStyleList, X does
-- nothing, B goes back to the tabs, Y and LB/RB work as in the rest of browse. Move mode keeps its
-- own two-row grid and can't reach the row. FocusStyle is the mouse's way in.
-- The list: Down from its last entry goes to Delete (a ring selected), Right goes to the remembered
-- column in row 1. Up from Delete or Clear goes to the list's last entry.
--
-- Area "settings" is the Settings button (spec 038), above the grid's top row; the slot is kept for Down.
-- With no rings, Right from New Ring reaches it, and Left goes back.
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
-- Prompts(state, ctx, globals) returns an array of five entries in footer order: A, X, Y, the LB/RB pair
-- (key "LB"), B. An entry is `{ key, label, enabled }`, or nil when the key can't act (so iterate 1..5,
-- don't use #). Only A is greyed instead. `globals` is `_G`, for Blizzard's button words.
local _, ns = ...

local type, floor, ipairs = type, math.floor, ipairs

local RingEditorState = {}
ns.RingEditorState = RingEditorState

local SLOTS = 8
local COLS = 4
local BUTTONS = { "delete", "clear", "rename" }
RingEditorState.SLOTS = SLOTS
RingEditorState.COLUMNS = COLS
RingEditorState.BUTTONS = BUTTONS

-- Blizzard's footer order, B last.
local KEYS = { "A", "X", "Y", "LB", "B" }
RingEditorState.PROMPT_KEYS = KEYS

-- The picker's tabs, in order (the same list as RingPicker.TABS; RingPicker loads after this file,
-- and a test checks they match). LB/RB step through them without wrap.
local PICKER_TABS = { "items", "gear", "spells", "professions", "mounts", "pets", "toys", "emotes", "macros" }
RingEditorState.PICKER_TABS = PICKER_TABS

local function PickerTabIndex(name)
  for i, tab in ipairs(PICKER_TABS) do
    if tab == name then return i end
  end
  return nil
end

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
  -- pickerTab stays: the picker opens on the last category used since the editor opened.
  if mode == "picker" then state.row = 1 end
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

-- The New Ring tab is the last tab, and only below the ring limit (spec 012).
local function HasAddTab(c)
  return c.ringCount < c.maxRings
end

--- Number of tabs shown: the rings, plus New Ring below the limit; at least 1.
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
    if state.area ~= "settings" then state.area = "tabs" end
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
    if state.tab >= last and state.selected then
      state.area = "buttons"
      state.button = 1
    else
      state.tab = Clamp(state.tab + 1, 1, last)
    end
  elseif key == "RIGHT" then
    if state.selected then
      state.area = "slots"
      state.slot = (state.slot - 1) % COLS + 1
    elseif c.ringCount <= 0 then
      state.area = "settings"
    end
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
    if key == "UP" and state.slot <= COLS then
      state.area = "settings"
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
    state.button = #BUTTONS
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

--- Mouse focus on the Style row (a click on its box or one of its arrows). The column comes from the
-- slot's column when a slot has the focus, else the stored column.
function RingEditorState.FocusStyle(state)
  if type(state) ~= "table" then return end
  if state.area == "slots" then
    state.styleColumn = Clamp(floor(Num(state.slot, 1) - 1) % COLS + 1, 1, COLS)
  else
    state.styleColumn = Clamp(floor(Num(state.styleColumn, 1)), 1, COLS)
  end
  state.area = "style"
end

local function ButtonsKey(state, key, c)
  if key == "UP" then
    if state.button == #BUTTONS then
      state.area = "style"
    else
      state.area = "tabs"
      state.tab = RingEditorState.TabCount(c)
    end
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

local function SettingsKey(state, key)
  if key == "DOWN" then
    if state.selected then state.area = "slots" end
  elseif key == "LEFT" then
    if not state.selected then BackToTabs(state) end
  elseif key == "A" then
    return { name = "openSettings" }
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
  if state.area == "settings" then return SettingsKey(state, key) end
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
    if c.rowCount < 1 or state.row > c.rowCount then return end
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

local MODES = {
  browse = BrowseKey, move = MoveKey, picker = PickerKey, confirm = ConfirmKey,
  styleList = StyleListKey,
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

local PLACE_LABEL = "Place on Action Bar"

local function Word(globals, word)
  return ns.Util.ButtonText(globals, word)
end

local function PlacePrompt(canPlace, out)
  if canPlace then out[3] = Item("Y", PLACE_LABEL, true) end
end

local function BumperPrompts(state, c, out)
  local sel = state.selected
  if sel and (sel > 1 or sel < c.ringCount) then out[4] = Item("LB", "Ring", true) end
end

local function BrowsePrompts(state, c, out, globals)
  out[5] = Item("B", Word(globals, state.area == "tabs" and "Close" or "Back"), true)
  BumperPrompts(state, c, out)
  local select = Word(globals, "Select")
  if state.area == "tabs" then
    local onRing = not (HasAddTab(c) and state.tab > c.ringCount)
    out[1] = Item("A", onRing and select or "New Ring", true)
    PlacePrompt(state.tab <= c.ringCount, out)
    return
  end
  PlacePrompt(state.selected, out)
  if state.area == "slots" then
    local filled = state.slot <= c.filled
    out[1] = Item("A", filled and "Move" or "Add", filled or c.filled < SLOTS)
    if filled then out[2] = Item("X", "Remove", true) end
  elseif state.area == "buttons" then
    out[1] = Item("A", select, not (BUTTONS[state.button] == "clear" and c.filled == 0))
  else
    out[1] = Item("A", select, true)
  end
end

local function MovePrompts(state, c, out, globals)
  local cancel = Word(globals, "Cancel")
  local label = "Move to End"
  if state.slot == state.held then
    label = cancel
  elseif state.slot <= c.filled then
    label = "Swap"
  end
  out[1] = Item("A", label, true)
  out[5] = Item("B", cancel, true)
end

local function PickerPrompts(state, c, out, globals)
  out[1] = Item("A", "Add", c.rowCount > 0 and state.row <= c.rowCount)
  out[4] = Item("LB", "Category", true) -- with several categories, one direction can always move
  out[5] = Item("B", Word(globals, "Back"), true)
end

local function StyleListPrompts(_, _, out, globals)
  out[1] = Item("A", Word(globals, "Select"), true)
  out[5] = Item("B", Word(globals, "Cancel"), true)
end

-- No confirm here: the editor labels it with the popup buttons' words.
local PROMPTS = {
  browse = BrowsePrompts, move = MovePrompts, picker = PickerPrompts, styleList = StyleListPrompts,
}

function RingEditorState.Prompts(state, ctx, globals)
  local out = {}
  local builder = type(state) == "table" and PROMPTS[state.mode]
  if builder then builder(state, Context(ctx), out, globals) end
  return out
end
