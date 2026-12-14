-- Gamepad action bar layout (no WoW API calls): which slots exist, the storage slot math, the labels and
-- the wording. Everything from the client (the first storage slot, Blizzard's strings and constants) is
-- passed in, so this file is unit-testable.
--
-- Where each rule comes from (Blizzard UI export, file names only; nothing is copied):
--   * Storage slot formula, bindable IDs, reserved IDs 5-8: Blizzard_GamepadActionBars/
--     ActionBindingUtil.lua. Never call that utility: it can taint when an addon drives it.
--   * Constants (4 pageable bars, 8 slots per bar, 4 reserved, 3 standard pages): the
--     Constants.GamepadActionBarConstants table in Blizzard_APIDocumentationGenerated/
--     GamepadUIDocumentation.lua. Used only when a value is a positive integer, else the known value.
--   * Bar order Top, LT, RT, LT+RT and slot IDs 1-8, 9-16, 17-24, 25-32 (the D-pad, then the face
--     buttons): PageUnit.lua and ActionBar.lua.
--   * Bar names GAMEPAD_ACTION_BAR_TOP / LEFT / RIGHT / BOTTOM _DISPLAY_NAME, and the buttons' order
--     (left, up, right, down; X, Y, B, A): ActionBarTemplates.xml and Shared/GamepadConstants.lua.
--   * Locked slots 5-8 (Interact, Inspect, Back, Jump on the Top bar's face buttons):
--     ActionBarEditFrame.lua (SetupNonBindableActionArt).
local _, ns = ...

local type, pairs, ipairs, tostring = type, pairs, ipairs, tostring
local floor, concat = math.floor, table.concat

local RingBarLayout = {}
ns.RingBarLayout = RingBarLayout

local DEFAULTS = { pageableBars = 4, slotsPerBar = 8, reserved = 4, standardPages = 3 }
-- The first reserved page-unit slot ID. Blizzard keeps this as a local, not in the constants table.
local FIRST_RESERVED = 5
local MAX_ID = 32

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

---------------------------------------------------------------------------------------------------
-- Layout tables

-- Bars in Blizzard's order: the first slot ID and the name.
RingBarLayout.BARS = {
  { first = 1, global = "GAMEPAD_ACTION_BAR_TOP_DISPLAY_NAME", fallback = "Top" },
  { first = 9, global = "GAMEPAD_ACTION_BAR_LEFT_DISPLAY_NAME", fallback = "LT" },
  { first = 17, global = "GAMEPAD_ACTION_BAR_RIGHT_DISPLAY_NAME", fallback = "RT" },
  { first = 25, global = "GAMEPAD_ACTION_BAR_BOTTOM_DISPLAY_NAME", fallback = "LT+RT" },
}

-- A bar's 8 buttons, in slot order.
local BUTTON_TEXTS = { "D-pad Left", "D-pad Up", "D-pad Right", "D-pad Down", "X", "Y", "B", "A" }

-- Locked actions on the Top bar's face buttons (reserved IDs 5-8).
RingBarLayout.LOCKED = {
  [5] = { name = "Interact" },
  [6] = { name = "Inspect" },
  [7] = { name = "Back" },
  [8] = { name = "Jump", global = "BINDING_NAME_JUMP" },
}
RingBarLayout.LOCKED_FALLBACK = "Locked"

--- A slot ID's `{ bar, buttonText }`, or nil for a bad one.
function RingBarLayout.Describe(id)
  if not IsInt(id) or id < 1 or id > MAX_ID then return nil end
  return { bar = floor((id - 1) / 8) + 1, buttonText = BUTTON_TEXTS[(id - 1) % 8 + 1] }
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
  PLACED = "Ring %s placed on %s.",
  REMOVED = "Removed Ring %s from %s.",
  UNBOUND = "Unbound %s.",
  FAILURE = "Couldn't place Ring %s on that slot.",
  ACTION_FAILURE = "Couldn't place %s on that slot.",
  NOT_PUT_BACK = "Couldn't put %s back on your action bar.",
  INVALID_SLOT = "That slot can't be changed.",
  LOCKED = "Blizzard doesn't allow changing %s (%s).",
  SEPARATOR = " \194\183 ", -- middle dot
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

--- `Blizzard doesn't allow changing Jump (A).`
function RingBarLayout.LockedText(id, globals)
  local info = RingBarLayout.Describe(id)
  if not info then return nil end
  return RingBarLayout.TEXT.LOCKED:format(RingBarLayout.LockedName(id, globals), info.buttonText)
end

function RingBarLayout.PlacedText(ringID, page, id, globals)
  return RingBarLayout.TEXT.PLACED:format(tostring(ringID),
    RingBarLayout.SlotLabel(page, id, globals) or "that slot")
end

function RingBarLayout.RemovedText(ringID, page, id, globals)
  return RingBarLayout.TEXT.REMOVED:format(tostring(ringID),
    RingBarLayout.SlotLabel(page, id, globals) or "that slot")
end

--- Blizzard's generic bind failure when it is a string, else Sofabound's line.
function RingBarLayout.FailureText(ringID, globals)
  return RingBarLayout.Text(globals, "GAMEPAD_BIND_FAILURE_GENERIC_FAIL",
    RingBarLayout.TEXT.FAILURE:format(tostring(ringID)))
end

--- An action's name for a message: "|" doubled, so it can't start a colour or link code.
function RingBarLayout.EscapeName(name)
  return (tostring(name):gsub("|", "||"))
end

--- What to call a held thing, or `{ name, ringID }`: "Ring <ID>" for a ring, not its macro's name. Raw:
--  escape it with EscapeName, except for NotPutBackText, which does that.
function RingBarLayout.ThingName(thing)
  if thing.ringID then return "Ring " .. thing.ringID end
  return thing.name
end

--- The line for a held action (not the ring being placed) that X dropped.
function RingBarLayout.UnboundText(thing)
  return RingBarLayout.TEXT.UNBOUND:format(RingBarLayout.EscapeName(RingBarLayout.ThingName(thing)))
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
