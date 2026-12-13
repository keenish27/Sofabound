-- Gamepad action bar layout (no WoW API calls): which slots exist, which are placeable, the storage
-- slot math, the labels and wording, and D-pad navigation for the ring slot picker (spec 016).
-- Everything from the client (the first storage slot, Blizzard strings, constants, the "is this
-- storage slot valid" check) is passed in, so this file is unit-testable.
--
-- Where each rule comes from (Blizzard UI export, file names only; nothing is copied):
--   * Storage slot formula, bindable IDs, reserved IDs 5-8: Blizzard_GamepadActionBars/
--     ActionBindingUtil.lua. Sofabound only reuses the documented math and never calls Blizzard's
--     binding utility (it is Blizzard code and can taint if driven from an addon).
--   * Constants (4 pageable bars, 8 slots per bar, 4 reserved, 3 standard pages): the
--     Constants.GamepadActionBarConstants table in Blizzard_APIDocumentationGenerated/
--     GamepadUIDocumentation.lua. Used only when a value is a positive integer, else the known value.
--   * Bar order Top, LT, RT, LT+RT and slot IDs 1-8, 9-16, 17-24, 25-32 (D-pad group first, then the
--     face group): PageUnit.lua (pageableActionBarsIndexOrder = top, left, right, bottom; offset
--     (bar - 1) * 8) and ActionBar.lua (left group = buttons 1-4, right group = 5-8).
--   * Bar names GAMEPAD_ACTION_BAR_TOP / LEFT / RIGHT / BOTTOM _DISPLAY_NAME and the modifier icons
--     (left bar = left trigger, right bar = right trigger, bottom bar = both): ActionBarTemplates.xml.
--   * Within a diamond: left, top, right, bottom (D-pad PADDLEFT, PADDUP, PADDRIGHT, PADDDOWN; face
--     PAD3 X, PAD4 Y, PAD2 B, PAD1 A): ActionBarTemplates.xml and Shared/GamepadConstants.lua.
--   * Shapes: the D-pad (left) group is square, the face (right) group is circle:
--     ActionBarStyles.lua (leftSquareRightCircleStyleInfo).
--   * Locked slots 5-8 (Interact, Inspect, Back, Jump on the Top bar's face buttons):
--     ActionBarEditFrame.lua (SetupNonBindableActionArt).
local _, ns = ...

local type, pairs, ipairs, tostring = type, pairs, ipairs, tostring
local floor, abs, concat = math.floor, math.abs, table.concat

local RingBarLayout = {}
ns.RingBarLayout = RingBarLayout

local DEFAULTS = { pageableBars = 4, slotsPerBar = 8, reserved = 4, standardPages = 3 }
-- The first reserved page-unit slot ID. Blizzard keeps this as a local, not in the constants table.
local FIRST_RESERVED = 5
RingBarLayout.FIRST_RESERVED = FIRST_RESERVED
RingBarLayout.PAGES = 3
RingBarLayout.NUM_BARS = 4
RingBarLayout.MAX_ID = 32

local SOURCE_KEYS = {
  pageableBars = "NUM_PAGEABLE_BARS_IN_GAMEPAD_ACTION_BAR_PAGE_UNIT",
  slotsPerBar = "NUM_SLOTS_PER_GAMEPAD_ACTION_BAR",
  reserved = "NUM_RESERVED_SLOTS_PER_GAMEPAD_ACTION_BAR_PAGE_UNIT",
  standardPages = "NUM_STANDARD_PAGES_PER_GAMEPAD_ACTION_BAR_PAGE_UNIT",
}

local function IsInt(n)
  return type(n) == "number" and n == floor(n) and n > -math.huge and n < math.huge
end

local function IsPositiveInt(n) return IsInt(n) and n > 0 end

--- The layout constants from a `Constants.GamepadActionBarConstants`-shaped table (or nil). A source
--  value is used only when it is a positive integer, else the known value.
function RingBarLayout.Constants(source)
  local out = {}
  for name, default in pairs(DEFAULTS) do
    local value = type(source) == "table" and source[SOURCE_KEYS[name]] or nil
    out[name] = IsPositiveInt(value) and value or default
  end
  out.pageableSlots = out.pageableBars * out.slotsPerBar
  return out
end

local function Consts(consts)
  if type(consts) == "table" and consts.pageableSlots then return consts end
  return RingBarLayout.Constants(nil)
end

--- A page-unit slot ID that user actions can be put on: 1 to the last slot, not a reserved ID.
function RingBarLayout.IsBindableID(id, consts)
  consts = Consts(consts)
  if not IsInt(id) or id < 1 or id > consts.pageableSlots then return false end
  return not (id >= FIRST_RESERVED and id < FIRST_RESERVED + consts.reserved)
end

--- Blizzard's storage slot for a standard page and page-unit slot ID (see the header), or nil for a
--  reserved ID, a page outside 1..standard pages, an ID out of range, or non-integer input.
function RingBarLayout.StorageSlot(page, id, first, consts)
  consts = Consts(consts)
  if type(first) ~= "number" or not IsInt(page) or not IsInt(id) then return nil end
  if page < 1 or page > consts.standardPages then return nil end
  if not RingBarLayout.IsBindableID(id, consts) then return nil end
  local slot = first + consts.pageableSlots * (page - 1) + (id - 1) - consts.reserved * (page - 1)
  if id >= FIRST_RESERVED then slot = slot - consts.reserved end
  return slot
end

--- The page and page-unit slot ID of a storage slot, or nil for one outside the standard pages (a
--  stance bar's, say). Undoes StorageSlot.
function RingBarLayout.FromStorageSlot(slot, first, consts)
  consts = Consts(consts)
  if not IsInt(slot) or not IsInt(first) then return nil end
  local perPage = consts.pageableSlots - consts.reserved
  local offset = slot - first
  local page = floor(offset / perPage) + 1
  if page < 1 or page > consts.standardPages then return nil end
  local id = offset % perPage + 1
  if id >= FIRST_RESERVED then id = id + consts.reserved end
  return page, id
end

--- Bindable, has a storage slot, and the client accepts that storage slot (callback). No callback
--  means not placeable.
function RingBarLayout.IsPlaceable(page, id, first, isValid, consts)
  if type(isValid) ~= "function" then return false end
  local slot = RingBarLayout.StorageSlot(page, id, first, consts)
  if slot == nil then return false end
  return isValid(slot) == true
end

---------------------------------------------------------------------------------------------------
-- Layout tables

-- Bars in Blizzard's order. `modifiers` are the binding keys whose glyphs go next to the bar name.
RingBarLayout.BARS = {
  { first = 1, modifiers = {}, global = "GAMEPAD_ACTION_BAR_TOP_DISPLAY_NAME", fallback = "Top" },
  { first = 9, modifiers = { "PADLTRIGGER" }, global = "GAMEPAD_ACTION_BAR_LEFT_DISPLAY_NAME",
    fallback = "LT" },
  { first = 17, modifiers = { "PADRTRIGGER" }, global = "GAMEPAD_ACTION_BAR_RIGHT_DISPLAY_NAME",
    fallback = "RT" },
  { first = 25, modifiers = { "PADLTRIGGER", "PADRTRIGGER" },
    global = "GAMEPAD_ACTION_BAR_BOTTOM_DISPLAY_NAME", fallback = "LT+RT" },
}

-- Diamonds: offset 0 = D-pad group (square slots), offset 4 = face group (circle slots). Each lists
-- positions +0 left, +1 up, +2 right, +3 down. `x`/`y` place the slot in a 3x3 cell diamond.
RingBarLayout.DIAMONDS = {
  { name = "dpad", offset = 0, shape = "square", slots = {
    { key = "PADDLEFT", text = "D-pad Left", x = 0, y = 1 },
    { key = "PADDUP", text = "D-pad Up", x = 1, y = 0 },
    { key = "PADDRIGHT", text = "D-pad Right", x = 2, y = 1 },
    { key = "PADDDOWN", text = "D-pad Down", x = 1, y = 2 },
  } },
  { name = "face", offset = 4, shape = "circle", slots = {
    { key = "PAD3", text = "X", x = 0, y = 1 },
    { key = "PAD4", text = "Y", x = 1, y = 0 },
    { key = "PAD2", text = "B", x = 2, y = 1 },
    { key = "PAD1", text = "A", x = 1, y = 2 },
  } },
}

-- Locked actions on the Top bar's face buttons (reserved IDs 5-8).
RingBarLayout.LOCKED = {
  [5] = { name = "Interact" },
  [6] = { name = "Inspect" },
  [7] = { name = "Back" },
  [8] = { name = "Jump", global = "BINDING_NAME_JUMP" },
}
RingBarLayout.LOCKED_FALLBACK = "Locked"

--- Position of a slot ID: `{ bar, diamond, pos, key, buttonText, shape, x, y }` or nil. `x`/`y` are
--  grid cells over the whole 4 bar by 2 diamond layout (diamonds side by side, a one cell gap).
function RingBarLayout.Describe(id)
  if not IsInt(id) or id < 1 or id > RingBarLayout.MAX_ID then return nil end
  local bar = floor((id - 1) / 8) + 1
  local within = (id - 1) % 8
  local d = RingBarLayout.DIAMONDS[floor(within / 4) + 1]
  local pos = within % 4 + 1
  local slot = d.slots[pos]
  return { bar = bar, diamond = d.name, pos = pos, key = slot.key, buttonText = slot.text,
    shape = d.shape, x = floor(within / 4) * 4 + slot.x, y = (bar - 1) * 4 + slot.y }
end

--- The page-unit slot ID of button `index` (1-8) on the bar the held triggers pick, or nil for a bad
--  index.
function RingBarLayout.IDFromTriggers(index, left, right)
  if not IsInt(index) or index < 1 or index > 8 then return nil end
  local bar = 1
  if left and right then bar = 4 elseif left then bar = 2 elseif right then bar = 3 end
  return RingBarLayout.BARS[bar].first + index - 1
end

---------------------------------------------------------------------------------------------------
-- Wording

--- `globals[name]` when it is a string, else `fallback`. The caller passes `_G`.
function RingBarLayout.Text(globals, name, fallback)
  local value = type(globals) == "table" and globals[name] or nil
  if type(value) == "string" and value ~= "" then return value end
  return fallback
end

RingBarLayout.TEXT = {
  EMPTY = "Empty",
  TITLE = "Place Ring %s",
  REPLACE = "Replace %s with Ring %s?",
  PLACED = "Ring %s placed on %s.",
  REMOVED = "Removed Ring %s from %s.",
  ALREADY = "Ring %s is already on that slot.",
  FAILURE = "Couldn't place Ring %s on that slot.",
  ACTION_FAILURE = "Couldn't place %s on that slot.",
  NOT_PUT_BACK = "Couldn't put %s back on your action bar.",
  INVALID_SLOT = "That slot can't be changed.",
  LOCKED = "Blizzard doesn't allow changing %s (%s).",
  SEPARATOR = " \194\183 ", -- middle dot
  DASH = " \226\128\148 ", -- em dash
}

--- A bar's display name: Blizzard's global when it is a string, else Top / LT / RT / LT+RT.
function RingBarLayout.BarName(bar, globals)
  local entry = RingBarLayout.BARS[bar]
  if not entry then return nil end
  return RingBarLayout.Text(globals, entry.global, entry.fallback)
end

--- `Page 1 · LT · D-pad Up`, or nil for an unknown slot.
function RingBarLayout.SlotLabel(page, id, globals)
  local info = RingBarLayout.Describe(id)
  if not info or not IsInt(page) then return nil end
  local sep = RingBarLayout.TEXT.SEPARATOR
  return "Page " .. tostring(page) .. sep .. RingBarLayout.BarName(info.bar, globals) .. sep
    .. info.buttonText
end

--- The locked action's name for a reserved ID (Interact / Inspect / Back / Jump), or "Locked".
function RingBarLayout.LockedName(id, globals)
  local locked = RingBarLayout.LOCKED[id]
  if not locked then return RingBarLayout.LOCKED_FALLBACK end
  if locked.global then return RingBarLayout.Text(globals, locked.global, locked.name) end
  return locked.name
end

--- `Page N · <bar> · <button> — <name or Empty>`.
function RingBarLayout.InfoLine(page, id, name, globals)
  local label = RingBarLayout.SlotLabel(page, id, globals)
  if not label then return nil end
  if type(name) ~= "string" or name == "" then name = RingBarLayout.TEXT.EMPTY end
  return label .. RingBarLayout.TEXT.DASH .. name
end

--- `Blizzard doesn't allow changing Jump (A).`
function RingBarLayout.LockedText(id, globals)
  local info = RingBarLayout.Describe(id)
  if not info then return nil end
  return RingBarLayout.TEXT.LOCKED:format(RingBarLayout.LockedName(id, globals), info.buttonText)
end

function RingBarLayout.TitleText(ringID) return RingBarLayout.TEXT.TITLE:format(tostring(ringID)) end

function RingBarLayout.ReplaceText(name, ringID)
  if type(name) ~= "string" or name == "" then name = RingBarLayout.TEXT.EMPTY end
  return RingBarLayout.TEXT.REPLACE:format(name, tostring(ringID))
end

function RingBarLayout.PlacedText(ringID, page, id, globals)
  return RingBarLayout.TEXT.PLACED:format(tostring(ringID),
    RingBarLayout.SlotLabel(page, id, globals) or "that slot")
end

function RingBarLayout.RemovedText(ringID, page, id, globals)
  return RingBarLayout.TEXT.REMOVED:format(tostring(ringID),
    RingBarLayout.SlotLabel(page, id, globals) or "that slot")
end

function RingBarLayout.AlreadyText(ringID) return RingBarLayout.TEXT.ALREADY:format(tostring(ringID)) end

--- Blizzard's generic bind failure when it is a string, else Sofabound's line.
function RingBarLayout.FailureText(ringID, globals)
  return RingBarLayout.Text(globals, "GAMEPAD_BIND_FAILURE_GENERIC_FAIL",
    RingBarLayout.TEXT.FAILURE:format(tostring(ringID)))
end

--- An action's name for a message: "|" doubled, so it can't start a colour or link code.
function RingBarLayout.EscapeName(name)
  return (tostring(name):gsub("|", "||"))
end

--- FailureText for an action that isn't a ring.
function RingBarLayout.ActionFailureText(name, globals)
  return RingBarLayout.Text(globals, "GAMEPAD_BIND_FAILURE_GENERIC_FAIL",
    RingBarLayout.TEXT.ACTION_FAILURE:format(RingBarLayout.EscapeName(name)))
end

--- The line for actions that are off the bar now, by name: `{ "Bite", "Growl" }`.
function RingBarLayout.NotPutBackText(names)
  local shown = {}
  for i, name in ipairs(names) do shown[i] = RingBarLayout.EscapeName(name) end
  return RingBarLayout.TEXT.NOT_PUT_BACK:format(concat(shown, ", "))
end

function RingBarLayout.InvalidSlotText(globals)
  return RingBarLayout.Text(globals, "GAMEPAD_BIND_FAILURE_INVALID_STANDARD_SLOT",
    RingBarLayout.TEXT.INVALID_SLOT)
end

---------------------------------------------------------------------------------------------------
-- Navigation
--
-- Rule: lay the slots on one grid (Describe's x/y: two diamonds side by side per row, four rows).
-- A candidate must lie strictly in the pressed direction. Score = distance along that axis plus
-- twice the distance across it (so Up from a diamond's bottom slot goes to its top slot, not to
-- the side slot). Lowest score wins, ties go to the lowest ID. Non-placeable slots are never
-- candidates. No candidate: the same ID (no wrap).

local DIRECTIONS = {
  UP = { 0, -1 }, DOWN = { 0, 1 }, LEFT = { -1, 0 }, RIGHT = { 1, 0 },
}

--- The next placeable ID from `id` in `direction` ("UP", "DOWN", "LEFT", "RIGHT"), else `id`.
function RingBarLayout.Move(id, direction, placeable)
  local dir = DIRECTIONS[direction]
  local from = RingBarLayout.Describe(id)
  if not dir or not from or type(placeable) ~= "function" then return id end
  local best, bestScore
  for candidate = 1, RingBarLayout.MAX_ID do
    if candidate ~= id and placeable(candidate) then
      local to = RingBarLayout.Describe(candidate)
      local dx, dy = to.x - from.x, to.y - from.y
      local primary = dx * dir[1] + dy * dir[2]
      if primary > 0 then
        local cross = dir[1] ~= 0 and abs(dy) or abs(dx)
        local score = primary + 2 * cross
        if not bestScore or score < bestScore then best, bestScore = candidate, score end
      end
    end
  end
  return best or id
end

--- The lowest placeable ID, or nil when there is none.
function RingBarLayout.FirstPlaceable(placeable)
  if type(placeable) ~= "function" then return nil end
  for id = 1, RingBarLayout.MAX_ID do
    if placeable(id) then return id end
  end
  return nil
end

--- The ID to land on when `id` isn't placeable on the page being entered: `id` itself when it is,
--  else the nearest placeable ID by grid distance (ties to the lowest ID), else nil.
function RingBarLayout.Nearest(id, placeable)
  if type(placeable) ~= "function" then return nil end
  if placeable(id) then return id end
  local from = RingBarLayout.Describe(id)
  if not from then return RingBarLayout.FirstPlaceable(placeable) end
  local best, bestDist
  for candidate = 1, RingBarLayout.MAX_ID do
    if placeable(candidate) then
      local to = RingBarLayout.Describe(candidate)
      local dist = abs(to.x - from.x) + abs(to.y - from.y)
      if not bestDist or dist < bestDist then best, bestDist = candidate, dist end
    end
  end
  return best
end

--- The first standard page (1..pages) where `predicate(page, id)` holds for some bindable ID, else 1.
function RingBarLayout.FirstPageWith(pages, predicate)
  if type(predicate) ~= "function" then return 1 end
  if not IsPositiveInt(pages) then pages = RingBarLayout.PAGES end
  for page = 1, pages do
    for id = 1, RingBarLayout.MAX_ID do
      if RingBarLayout.IsBindableID(id) and predicate(page, id) then return page end
    end
  end
  return 1
end
