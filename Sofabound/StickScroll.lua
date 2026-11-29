-- Right-stick scrolling for Blizzard windows that don't support it themselves (spec 021). The
-- engine: a registry of windows (StickScrollWindows.lua holds the entries, for now only the
-- Auction House), the read-only check for Blizzard's own stick scrolling, picking which list to
-- scroll, and the ScrollBox step. The stick driver and the hint come from ScrollList (spec 020) and
-- are wired up in a later task; nothing here takes the stick yet.
--
-- Rules for this file (spec 021 "Combat & taint"):
--  * Blizzard's smart navigation is only read, and only in two ways: its GetCurrentButton method
--    (returns the cursor's button, no side effects) under pcall, and its plain boolean field
--    rightStickScrolling (set only by Blizzard's SetRightStickScrollingEnabled; only exactly true
--    counts as "Blizzard's stick scrolling is running"). No other method is called and nothing is
--    written; the cursor is never moved. This is the only Sofabound file allowed to name
--    the object (tests/static_spec.lua). A missing object or method reads as "no cursor button" and
--    "Blizzard's isn't running".
--  * A Blizzard list is scrolled only through three ScrollBox methods: GetDerivedScrollRange,
--    GetDerivedScrollOffset and SetScrollPercentage(offset / range), the way Blizzard's smart
--    navigation scrolls a ScrollBox (Blizzard_GamepadSmartNavigation/SmartNavigation.lua, the
--    right-stick block of its OnUpdate, which passes one argument). Nothing else on the ScrollBox or
--    its ScrollBar is called or written, and nothing is cached between steps.
--  * No hooks on Blizzard frames or functions, no bindings, never Blizzard's shared scroll bar hint,
--    never the binding manager or Blizzard's gamepad binding groups, no Auction House API.
--  * Out of combat only (enforced when the stick is wired up).
--  * Known risk, not spiked (user decision 2026-11-29): SetScrollPercentage from addon code lays out
--    the ScrollBox's rows during tainted execution, which might taint what Blizzard reads later when
--    the player buys, posts or cancels. The final in-game test checks those flows after a stick
--    scroll; the setting is the workaround if it fails.
--
-- Blizzard frame names are registry data, resolved through _G at call time.
local _, ns = ...

local error, ipairs, pcall, type = error, ipairs, pcall, type
local math_huge = math.huge

local ScrollList = ns.ScrollList -- loaded before this file (TOC order)

local StickScroll = {}
ns.StickScroll = StickScroll

-- How many parents of the cursor's button are checked for a known list.
StickScroll.MAX_PARENT_DEPTH = 30

local entries = {} -- registered entries, in registration order
local keys = {}    -- key -> true

---------------------------------------------------------------------------
-- Registry
---------------------------------------------------------------------------
local function ValidateEntry(entry)
  if type(entry) ~= "table" then return "entry must be a table" end
  if type(entry.key) ~= "string" or not entry.key:match("^[%w_]+$") then return "bad key" end
  if keys[entry.key] then return "duplicate key " .. entry.key end
  if type(entry.frameName) ~= "string" or entry.frameName == "" then return "frameName must be a string" end
  if type(entry.focusKey) ~= "string" or entry.focusKey == "" then return "focusKey must be a string" end
  if type(entry.dbKey) ~= "string" or entry.dbKey == "" then return "dbKey must be a string" end
  if entry.addon ~= nil and type(entry.addon) ~= "string" then return "addon must be a string" end
  if type(entry.IsEnabled) ~= "function" then return "IsEnabled must be a function" end
  if type(entry.Lists) ~= "function" then return "Lists must be a function" end
  if entry.IsBlocked ~= nil and type(entry.IsBlocked) ~= "function" then return "IsBlocked must be a function" end
  return nil
end

--- Adds a window. Entries are Sofabound's own constants, so a bad one raises at load time.
--  Fields: key, frameName (Blizzard's global frame name), focusKey (its TabSwitch focus key), dbKey
--  (its SofaboundDB table), optional addon (the Blizzard addon that creates it), IsEnabled(),
--  Lists(window) -> { main = { list, ... }, extra = { list, ... } }, and optional IsBlocked().
function StickScroll.RegisterWindow(entry)
  local problem = ValidateEntry(entry)
  if problem then error("StickScroll.RegisterWindow: " .. problem, 2) end
  keys[entry.key] = true
  entries[#entries + 1] = entry
end

--- The registered entries as a new array, in registration order.
function StickScroll.GetWindows()
  local list = {}
  for i, entry in ipairs(entries) do list[i] = entry end
  return list
end

---------------------------------------------------------------------------
-- Smart navigation (read only; the only two reads allowed)
---------------------------------------------------------------------------
local function ReadScrollingFlag()
  return SmartNavigation.rightStickScrolling == true
end

local function ReadCurrentButton()
  return SmartNavigation:GetCurrentButton()
end

--- True only when Blizzard's own right-stick scrolling flag is exactly true. A missing object, a
--  missing field or any other value counts as not running.
function StickScroll.BlizzardScrolling()
  local ok, running = pcall(ReadScrollingFlag)
  return ok and running == true
end

--- Blizzard's controller cursor button (a table), or nil when there is none or it can't be read.
function StickScroll.CurrentButton()
  local ok, button = pcall(ReadCurrentButton)
  if ok and type(button) == "table" then return button end
  return nil
end

---------------------------------------------------------------------------
-- Lists
---------------------------------------------------------------------------
local function IsSecret(value)
  local check = _G.issecretvalue
  return type(check) == "function" and check(value) and true or false
end

--- A plain finite number (not a secret, NaN or infinite).
local function IsPlainNumber(value)
  if IsSecret(value) or type(value) ~= "number" then return false end
  return value == value and value ~= math_huge and value ~= -math_huge
end

--- `list`'s ScrollBox when it has the three methods the step uses, else nil.
local function ScrollBoxOf(list)
  if type(list) ~= "table" then return nil end
  local box = list.ScrollBox
  if type(box) ~= "table" then return nil end
  if type(box.GetDerivedScrollRange) ~= "function" or type(box.GetDerivedScrollOffset) ~= "function"
    or type(box.SetScrollPercentage) ~= "function" then
    return nil
  end
  return box
end

--- True when `list` is a frame that's visible and its ScrollBox has the three methods.
local function IsUsable(list)
  if not ScrollBoxOf(list) or type(list.IsVisible) ~= "function" then return false end
  local ok, visible = pcall(list.IsVisible, list)
  return ok and visible == true
end
StickScroll.IsUsable = IsUsable

--- `frame`'s parent, or nil.
local function ParentOf(frame)
  if type(frame) ~= "table" or type(frame.GetParent) ~= "function" then return nil end
  local ok, parent = pcall(frame.GetParent, frame)
  if ok and type(parent) == "table" then return parent end
  return nil
end

--- The entry's lists for its window as two arrays (main, extra), or nil.
local function ListsOf(entry)
  if type(entry) ~= "table" or type(entry.Lists) ~= "function" then return nil end
  local window = _G[entry.frameName]
  if type(window) ~= "table" then return nil end
  local ok, lists = pcall(entry.Lists, window)
  if not ok or type(lists) ~= "table" then return nil end
  local main = type(lists.main) == "table" and lists.main or {}
  local extra = type(lists.extra) == "table" and lists.extra or {}
  return main, extra
end

--- The visible known list `frame` belongs to (it or one of its ancestors is the list or its
--  ScrollBox), or nil. Stops at the depth cap or the top.
local function ListContaining(frame, groups)
  for _ = 1, StickScroll.MAX_PARENT_DEPTH do
    if frame == nil then return nil end
    for _, group in ipairs(groups) do
      for _, list in ipairs(group) do
        if type(list) == "table" and (frame == list or frame == list.ScrollBox) and IsUsable(list) then
          return list
        end
      end
    end
    frame = ParentOf(frame)
  end
  return nil
end

--- The list the stick should scroll for `entry`: the visible known list holding Blizzard's cursor
--  button, else the first visible main list, else nil. Re-read on every call.
function StickScroll.PickTarget(entry)
  local main, extra = ListsOf(entry)
  if not main then return nil end
  local button = StickScroll.CurrentButton()
  if button then
    local list = ListContaining(button, { main, extra })
    if list then return list end
  end
  for _, list in ipairs(main) do
    if IsUsable(list) then return list end
  end
  return nil
end

--- One scroll step on `list`'s ScrollBox: offset change = y * speed * elapsed (ScrollList.StickStep),
--  clamped to 0..range, applied as SetScrollPercentage(new / range) only when the offset changes.
--  Returns true when it scrolled. A missing ScrollBox or method, a range that isn't a plain number
--  above 0, an offset that isn't a plain number, or an error → false, quietly.
function StickScroll.StepList(list, y, speed, elapsed)
  local box = ScrollBoxOf(list)
  if not box then return false end
  local ok, range = pcall(box.GetDerivedScrollRange, box)
  if not ok or not IsPlainNumber(range) or range <= 0 then return false end
  local offset
  ok, offset = pcall(box.GetDerivedScrollOffset, box)
  if not ok or not IsPlainNumber(offset) then return false end
  local new = ScrollList.StickStep(offset, y, speed, elapsed, range)
  if new == offset then return false end
  return (pcall(box.SetScrollPercentage, box, new / range))
end
