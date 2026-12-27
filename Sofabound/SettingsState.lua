-- Settings window focus model (spec 038; no WoW API calls, no frames). The window draws this state
-- and runs the actions it returns. It gives pages as { id, rows = { { id, kind, enabled } } };
-- a row is greyed when `enabled` is false.
--
-- State fields: page (index), area ("list"|"rows"|"defaults"), row (the focused row's id in "rows"),
-- index (its position), last (per page id), mode ("browse"|"choices"|"dialog"). Only the window
-- changes the mode, with SetMode, so it always matches the list or dialog actually open.
local _, ns = ...

local ipairs, math_min = ipairs, math.min

local SettingsState = {}
ns.SettingsState = SettingsState

-- One footer prompt each, in Blizzard's order.
local KEYS = { "A", "LB", "B" }
SettingsState.PROMPT_KEYS = KEYS

local function Page(state)
  return state.pages[state.page]
end

local function IsEnabled(row)
  return row ~= nil and row.enabled ~= false
end

--- The first enabled row's position from `from` to `to`, or nil.
local function Scan(rows, from, to, step)
  for i = from, to, step do
    if IsEnabled(rows[i]) then return i end
  end
  return nil
end

--- Where focus belongs for a row last seen as `id` at `index`: that row, else the nearest enabled one
--  before it, else after it, else nil.
local function Nearest(rows, id, index)
  local at
  for i, row in ipairs(rows) do
    if row.id == id then at = i end
  end
  if at and IsEnabled(rows[at]) then return at end
  if at then return Scan(rows, at - 1, 1, -1) or Scan(rows, at + 1, #rows, 1) end
  -- The row is gone, so the one now at `index` was after it.
  return Scan(rows, math_min(index - 1, #rows), 1, -1) or Scan(rows, index, #rows, 1)
end

local function ToArea(state, area)
  state.area, state.row, state.index = area, nil, nil
end

--- Focuses the page's row at `position`, or the Defaults button when nil.
local function ToRow(state, position)
  local page = Page(state)
  if not position then return ToArea(state, "defaults") end
  local id = page.rows[position].id
  state.area, state.row, state.index = "rows", id, position
  state.last[page.id] = { id = id, index = position }
end

local function FirstRow(state)
  local rows = Page(state) and Page(state).rows or {}
  return Scan(rows, 1, #rows, 1)
end

function SettingsState.New(pages)
  return { pages = pages, page = 1, area = "list", last = {}, mode = "browse" }
end

--- Takes the pages again after values or rows changed, keeping the shown page and the focus.
function SettingsState.SetPages(state, pages)
  local shown = Page(state) and Page(state).id
  state.pages = pages
  if state.page > #pages then state.page = 1 end
  for i, page in ipairs(pages) do
    if page.id == shown then state.page = i end
  end
  if state.area == "rows" then
    local rows = Page(state) and Page(state).rows or {}
    ToRow(state, Nearest(rows, state.row, state.index))
  end
end

function SettingsState.SetMode(state, mode)
  state.mode = mode
end

--- The mouse's way to a category.
function SettingsState.SelectPage(state, index)
  if not state.pages[index] then return false end
  state.page = index
  ToArea(state, "list")
  return true
end

--- The mouse's way to a row. A greyed or unknown row doesn't take focus.
function SettingsState.FocusRow(state, id)
  for i, row in ipairs(Page(state) and Page(state).rows or {}) do
    if row.id == id and IsEnabled(row) then
      ToRow(state, i)
      return true
    end
  end
  return false
end

--- Shows the page with row `id` and focuses the row. Returns false, changing nothing, for a greyed or unknown one.
function SettingsState.GoToRow(state, id)
  local from = state.page
  for i in ipairs(state.pages) do
    state.page = i
    if SettingsState.FocusRow(state, id) then return true end
  end
  state.page = from
  return false
end

function SettingsState.FocusDefaults(state)
  ToArea(state, "defaults")
end

local FOCUS = { name = "focus" }

local function ToList(state)
  ToArea(state, "list")
  return FOCUS
end

--- Previous or next page, without wrap. From a row or Defaults, focus goes to the first row.
local function ChangePage(state, step)
  if not state.pages[state.page + step] then return nil end
  state.page = state.page + step
  if state.area ~= "list" then ToRow(state, FirstRow(state)) end
  return { name = "page" }
end

local function Enter(state)
  local page = Page(state)
  if not page then return nil end
  local last = state.last[page.id]
  ToRow(state, last and Nearest(page.rows, last.id, last.index) or FirstRow(state))
  return FOCUS
end

local BUMPERS = { LB = -1, RB = 1 }

local LIST = {
  UP = function(state) return ChangePage(state, -1) end,
  DOWN = function(state) return ChangePage(state, 1) end,
  RIGHT = Enter,
  A = Enter,
  B = function() return { name = "leave" } end,
}

local DEFAULTS = {
  DOWN = function(state)
    local first = FirstRow(state)
    if not first then return nil end
    ToRow(state, first)
    return FOCUS
  end,
  LEFT = ToList,
  A = function() return { name = "openDialog" } end,
  B = ToList,
}

local ACTIVATE = { checkbox = "toggle", select = "openChoices", button = "press" }

local function SideStep(state, step)
  local row = Page(state).rows[state.index]
  if row.kind == "select" then return { name = "step", row = row.id, step = step } end
  if step < 0 then return ToList(state) end
  return nil
end

local ROWS = {
  UP = function(state)
    ToRow(state, Scan(Page(state).rows, state.index - 1, 1, -1))
    return FOCUS
  end,
  DOWN = function(state)
    local rows = Page(state).rows
    local next = Scan(rows, state.index + 1, #rows, 1)
    if not next then return nil end
    ToRow(state, next)
    return FOCUS
  end,
  LEFT = function(state) return SideStep(state, -1) end,
  RIGHT = function(state) return SideStep(state, 1) end,
  A = function(state)
    local row = Page(state).rows[state.index]
    return { name = ACTIVATE[row.kind], row = row.id }
  end,
  B = ToList,
}

local AREAS = { list = LIST, rows = ROWS, defaults = DEFAULTS }

local CHOICES = {
  UP = function() return { name = "moveHighlight", step = -1 } end,
  DOWN = function() return { name = "moveHighlight", step = 1 } end,
  A = function() return { name = "choose" } end,
  B = function() return { name = "closeChoices" } end,
}

local DIALOG = {
  A = function() return { name = "resetAll" } end,
  X = function(state)
    local page = Page(state)
    return page and { name = "resetPage", page = page.id }
  end,
  B = function() return { name = "closeDialog" } end,
}

--- Takes "A", "X", "B", "LB", "RB", "UP", "DOWN", "LEFT" or "RIGHT", moves the focus and returns the
--  action for the window to do ({ name, row, step, page }), or nil when nothing happens.
function SettingsState.Handle(state, input)
  local handlers
  if state.mode == "choices" then
    handlers = CHOICES
  elseif state.mode == "dialog" then
    handlers = DIALOG
  elseif BUMPERS[input] then
    return ChangePage(state, BUMPERS[input])
  else
    handlers = AREAS[state.area]
  end
  local handler = handlers[input]
  if handler then return handler(state) end
  return nil
end

local function Item(key, label, enabled)
  return { key = key, label = label, enabled = enabled }
end

--- The footer, one entry per PROMPT_KEYS (nil for no prompt, so don't use #). `canGoBack` is whether
--  B in the category list returns to the ring editor. `globals` is `_G`, for Blizzard's button words.
function SettingsState.Prompts(state, canGoBack, globals)
  if state.mode == "dialog" then return {} end
  local function Word(word) return ns.Util.ButtonText(globals, word) end
  local out = { [1] = Item("A", Word("Select"), true) }
  if state.mode == "choices" then
    out[3] = Item("B", Word("Cancel"), true)
    return out
  end
  if #state.pages > 1 then out[2] = Item("LB", "Category", true) end
  out[3] = Item("B", Word((state.area ~= "list" or canGoBack) and "Back" or "Close"), true)
  return out
end
