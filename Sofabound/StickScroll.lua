-- Right-stick scrolling for Blizzard windows that don't support it themselves (spec 021). The
-- engine: a registry of windows (StickScrollWindows.lua holds the entries, for now only the
-- Auction House), the read-only check for Blizzard's own stick scrolling, picking which list to
-- scroll, the ScrollBox step, and the wiring: when a window is active, the right stick drives its
-- list through ScrollList's shared stick driver (spec 020), and ScrollList's shared hint sits on the
-- target list's scroll bar thumb.
--
-- When a window is active (Evaluate, the only function that attaches): its frame is visible (and
-- its close event hasn't fired since its open event), it has controller focus
-- (TabSwitch.IsControllerFocused), the client is in the gamepad interface style, its setting is on,
-- we're out of combat, its IsBlocked() is false (for the Auction House: Blizzard's Buy dialog is
-- visible or Sofabound's quantity picker is open) and Blizzard's own stick scrolling isn't running.
-- Evaluate runs on the window's open/close events, the TabSwitch focus callback, controller and
-- interface-style changes, the end of combat, SettingsChanged and a throttled poll (POLL_INTERVAL)
-- that runs only while a window is open or visible. Every stick step re-checks the conditions
-- before it scrolls, so a modal opening mid-scroll releases the stick in the same frame. When any
-- condition fails the stick is released at once: stick input off, no OnUpdate, hint hidden.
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
--    right-stick block of its OnUpdate, which passes one argument and scrolls only when the range is
--    above 0.01, MIN_RANGE here). Nothing else on the ScrollBox is called or written, and nothing is
--    cached between steps.
--  * The scroll bar is only read: its Track.Thumb field, and on the thumb IsVisible,
--    GetFrameStrata and GetFrameLevel. The hint is Sofabound's own unnamed, mouse-disabled frame,
--    parented to Sofabound's stick frame and anchored with one SetPoint relative to the thumb (set
--    again only when the thumb changes; cleared when the hint hides). Nothing on the thumb is set.
--    Its strata is one step above the thumb's (MEDIUM -> HIGH, capped at TOOLTIP; HIGH when the
--    thumb's is unreadable or unknown) and its level the thumb's + 1: in game (2026-11-29) the
--    Auction House's own art drew over a hint at the thumb's strata.
--  * The stick is taken only through Sofabound's own unnamed, unprotected frame (parented to
--    UIParent, shown only while active, never a Blizzard frame) via ScrollList.NewStickDriver: the
--    camera stick and the raw right stick are consumed (even with no list to scroll), every other
--    stick passes. The driver's OnUpdate runs on that frame; the poll has a frame of its own.
--  * No hooks on Blizzard frames or functions, no bindings of any kind, never Blizzard's shared
--    scroll bar hint frame, never the binding manager or Blizzard's gamepad binding groups, no
--    Auction House API. Window show/hide comes from events and the poll; focus from TabSwitch.
--  * Out of combat only. PLAYER_REGEN_DISABLED releases the stick (insecure frames, so allowed even
--    in lockdown) and nothing attaches until PLAYER_REGEN_ENABLED. Setup waits for the end of combat.
--  * Known risk, not spiked (user decision 2026-11-29): SetScrollPercentage from addon code lays out
--    the ScrollBox's rows during tainted execution, which might taint what Blizzard reads later when
--    the player buys, posts or cancels. The final in-game test (AC13) checks, after a stick scroll:
--    buying an item auction, buying a commodity through spec 006's dialog, posting an auction and
--    cancelling one, each with no "Interface action failed", no ADDON_ACTION_BLOCKED and no Lua
--    error, and notes what Blizzard's cursor does when its row scrolls out of view. The setting is
--    the workaround if it fails.
--
-- Blizzard frame names are registry data, resolved through _G at call time.
local _, ns = ...

local error, ipairs, pcall, type = error, ipairs, pcall, type
local math_huge, math_min = math.huge, math.min
local InCombatLockdown = InCombatLockdown
-- CreateFrame, UIParent, C_AddOns and EventRegistry are read at call time, so a missing one skips
-- quietly and tests can swap them.

local ScrollList = ns.ScrollList -- loaded before this file (TOC order)

local StickScroll = {}
ns.StickScroll = StickScroll

-- How many parents of the cursor's button are checked for a known list.
StickScroll.MAX_PARENT_DEPTH = 30
-- A list scrolls (and shows the hint) only when its range is above this many pixels: Blizzard's
-- smart navigation uses the same threshold (`scrollRange > 0.01`), so a sub-pixel range that comes
-- from rounding counts as "everything fits".
StickScroll.MIN_RANGE = 0.01
-- Seconds between polls while a window is open or visible.
StickScroll.POLL_INTERVAL = 0.15
-- The hint's strata when the thumb's can't be read or isn't a known strata.
StickScroll.HINT_FALLBACK_STRATA = "HIGH"
-- Frame strata from lowest to highest; the hint goes one step above the thumb's.
StickScroll.STRATA_ORDER = {
  "BACKGROUND", "LOW", "MEDIUM", "HIGH", "DIALOG", "FULLSCREEN", "FULLSCREEN_DIALOG", "TOOLTIP",
}
local MAX_FRAME_LEVEL = 10000 -- the client's highest frame level
local FOCUS_EVENT = "Gamepad.RefreshFrameFocus"

local entries = {} -- registered entries, in registration order
local keys = {}    -- key -> true
-- One per entry, in registration order: { entry, status (nil, "done", "skipped"), pending, open
-- (nil unknown, true after the open event, false after the close event), active, frame, driver,
-- hint, hintAtlas, hintThumb, hintStrata, hintLevel }.
local records = {}
local recordsByKey = {}
local combat = false       -- between PLAYER_REGEN_DISABLED and PLAYER_REGEN_ENABLED
local pollFrame, polling, sincePoll = nil, false, 0
local listenersRegistered = false
local callbackOwner = {}   -- private owner for the EventRegistry callback

local function IsFunction(value) return type(value) == "function" end

local function InCombat()
  return combat or InCombatLockdown()
end

---------------------------------------------------------------------------
-- Registry
---------------------------------------------------------------------------
local function IsOptionalString(value)
  return value == nil or (type(value) == "string" and value ~= "")
end

local function ValidateEntry(entry)
  if type(entry) ~= "table" then return "entry must be a table" end
  if type(entry.key) ~= "string" or not entry.key:match("^[%w_]+$") then return "bad key" end
  if keys[entry.key] then return "duplicate key " .. entry.key end
  if type(entry.frameName) ~= "string" or entry.frameName == "" then return "frameName must be a string" end
  if type(entry.focusKey) ~= "string" or entry.focusKey == "" then return "focusKey must be a string" end
  if type(entry.dbKey) ~= "string" or entry.dbKey == "" then return "dbKey must be a string" end
  if entry.addon ~= nil and type(entry.addon) ~= "string" then return "addon must be a string" end
  if not IsOptionalString(entry.openEvent) then return "openEvent must be a string" end
  if not IsOptionalString(entry.closeEvent) then return "closeEvent must be a string" end
  if type(entry.IsEnabled) ~= "function" then return "IsEnabled must be a function" end
  if type(entry.Lists) ~= "function" then return "Lists must be a function" end
  if entry.IsBlocked ~= nil and type(entry.IsBlocked) ~= "function" then return "IsBlocked must be a function" end
  return nil
end

local RegisterWindowEvents -- defined with the events below

--- Adds a window. Entries are Sofabound's own constants, so a bad one raises at load time.
--  Fields: key, frameName (Blizzard's global frame name), focusKey (its TabSwitch focus key), dbKey
--  (its SofaboundDB table), optional addon (the load-on-demand Blizzard addon that creates the
--  frame; setup waits for it), optional openEvent / closeEvent (game events for the window opening
--  and closing), IsEnabled(), Lists(window) -> { main = { list, ... }, extra = { list, ... } }, and
--  optional IsBlocked() (true while a modal is up).
function StickScroll.RegisterWindow(entry)
  local problem = ValidateEntry(entry)
  if problem then error("StickScroll.RegisterWindow: " .. problem, 2) end
  keys[entry.key] = true
  entries[#entries + 1] = entry
  local rec = { entry = entry }
  records[#records + 1] = rec
  recordsByKey[entry.key] = rec
  RegisterWindowEvents(rec)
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

--- The ScrollBox's range when it is a plain number above MIN_RANGE, else nil.
local function ScrollableRange(box)
  local ok, range = pcall(box.GetDerivedScrollRange, box)
  if not ok or not IsPlainNumber(range) or range <= StickScroll.MIN_RANGE then return nil end
  return range
end

--- True when `list` is a frame that's visible and its ScrollBox has the three methods.
local function IsUsable(list)
  if not ScrollBoxOf(list) or type(list.IsVisible) ~= "function" then return false end
  local ok, visible = pcall(list.IsVisible, list)
  return ok and visible == true
end
StickScroll.IsUsable = IsUsable

--- True when `list`'s ScrollBox can scroll (range above MIN_RANGE).
function StickScroll.CanScroll(list)
  local box = ScrollBoxOf(list)
  return box ~= nil and ScrollableRange(box) ~= nil
end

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
--  above MIN_RANGE, an offset that isn't a plain number, or an error → false, quietly.
function StickScroll.StepList(list, y, speed, elapsed)
  local box = ScrollBoxOf(list)
  if not box then return false end
  local range = ScrollableRange(box)
  if not range then return false end
  local ok, offset = pcall(box.GetDerivedScrollOffset, box)
  if not ok or not IsPlainNumber(offset) then return false end
  local new = ScrollList.StickStep(offset, y, speed, elapsed, range)
  if new == offset then return false end
  return (pcall(box.SetScrollPercentage, box, new / range))
end

---------------------------------------------------------------------------
-- The hint on Blizzard's thumb (read only on the scroll bar)
---------------------------------------------------------------------------
--- `list`'s scroll bar thumb (list.ScrollBar.Track.Thumb), or nil.
local function ThumbOf(list)
  local bar = type(list) == "table" and list.ScrollBar
  if type(bar) ~= "table" then return nil end
  local track = bar.Track
  if type(track) ~= "table" then return nil end
  local thumb = track.Thumb
  if type(thumb) ~= "table" then return nil end
  return thumb
end

--- What `method` (one of the thumb's read-only methods, read by the caller as a named field so the
--  static check sees it) returns for the thumb, or nil when it is missing or raises.
local function ReadThumb(thumb, method)
  if not IsFunction(method) then return nil end
  local ok, value = pcall(method, thumb)
  if ok then return value end
  return nil
end

local function HideHint(rec)
  local hint = rec.hint
  if not hint then return end
  hint:Hide()
  if rec.hintThumb then
    hint:ClearAllPoints()
    rec.hintThumb = nil
  end
end

--- The strata one step above `strata` (TOOLTIP stays TOOLTIP); HINT_FALLBACK_STRATA when `strata`
--  isn't one of STRATA_ORDER. Pure.
function StickScroll.StrataAbove(strata)
  local order = StickScroll.STRATA_ORDER
  for i, name in ipairs(order) do
    if name == strata then return order[math_min(i + 1, #order)] end
  end
  return StickScroll.HINT_FALLBACK_STRATA
end

--- Strata one step above the thumb's (see StrataAbove) and a level one above the thumb's; set only
--  when they change.
local function LayerHint(rec, thumb)
  local strata = StickScroll.StrataAbove(ReadThumb(thumb, thumb.GetFrameStrata))
  local level = ReadThumb(thumb, thumb.GetFrameLevel)
  level = IsPlainNumber(level) and math_min(level + 1, MAX_FRAME_LEVEL) or 1
  if strata ~= rec.hintStrata then
    rec.hint:SetFrameStrata(strata)
    rec.hintStrata = strata
  end
  if level ~= rec.hintLevel then
    rec.hint:SetFrameLevel(level)
    rec.hintLevel = level
  end
end

--- Shows the hint centred on `target`'s thumb when the window is active, `target` can scroll, an
--  atlas was found and the thumb is visible; hides it otherwise.
local function UpdateHint(rec, target)
  local hint = rec.hint
  if not hint then return end
  local thumb = rec.active and rec.hintAtlas and target and StickScroll.CanScroll(target) and ThumbOf(target)
  if not thumb or ReadThumb(thumb, thumb.IsVisible) ~= true then
    HideHint(rec)
    return
  end
  if thumb ~= rec.hintThumb then
    hint:ClearAllPoints()
    hint:SetPoint("CENTER", thumb, "CENTER")
    rec.hintThumb = thumb
  end
  LayerHint(rec, thumb)
  hint:Show()
end

---------------------------------------------------------------------------
-- Activation
---------------------------------------------------------------------------
local function WindowOf(rec)
  local window = _G[rec.entry.frameName]
  if type(window) == "table" then return window end
  return nil
end

local function IsWindowVisible(rec)
  local window = WindowOf(rec)
  if not window or not IsFunction(window.IsVisible) then return false end
  local ok, visible = pcall(window.IsVisible, window)
  return ok and visible == true
end

--- What module[method](...) returns under pcall, or nil when it is missing or raises.
local function Ask(module, method, ...)
  if type(module) ~= "table" or not IsFunction(module[method]) then return nil end
  local ok, answer = pcall(module[method], ...)
  if ok then return answer end
  return nil
end

--- true, false, or "error" (raised) from the entry's optional function `field`.
local function EntrySays(entry, field)
  local fn = entry[field]
  if not IsFunction(fn) then return false end
  local ok, answer = pcall(fn)
  if not ok then return "error" end
  return answer == true
end

--- Whether every condition for `rec`'s window holds right now (read only).
local function ShouldBeActive(rec)
  local entry = rec.entry
  if rec.status ~= "done" or InCombat() or rec.open == false then return false end
  if not IsWindowVisible(rec) then return false end
  if Ask(ns.TabSwitch, "IsControllerFocused", entry.focusKey) ~= true then return false end
  if Ask(ns.ControllerUI, "IsGamepadStyle") ~= true then return false end
  if EntrySays(entry, "IsEnabled") ~= true then return false end
  if EntrySays(entry, "IsBlocked") ~= false then return false end -- an error counts as blocked
  return not StickScroll.BlizzardScrolling()
end

--- Releases the stick at once: stick input off, no OnUpdate, hint hidden, frame hidden.
local function Release(rec)
  rec.active = false
  if rec.driver then rec.driver:Detach() end
  HideHint(rec)
  if rec.frame then rec.frame:Hide() end
end

--- Shows the stick frame and takes the stick (once), then points the hint at the current target.
--  The hint atlas is re-read on attach and when `refreshLook` is set (event-driven evaluates: the
--  controller may have changed), not on every poll.
local function Activate(rec, refreshLook)
  if not rec.driver:IsAttached() then
    rec.frame:Show()
    rec.driver:Attach(rec.frame)
    refreshLook = true
  end
  if refreshLook then rec.hintAtlas = ScrollList.ApplyStickHintAtlas(rec.hint) end
  rec.active = true
  UpdateHint(rec, StickScroll.PickTarget(rec.entry))
end

local UpdatePoll -- defined with the poll below

--- The only function that attaches: active when ShouldBeActive, else released (when it was active).
local function EvaluateRecord(rec, refreshLook)
  if rec.status ~= "done" then return end
  if ShouldBeActive(rec) then
    Activate(rec, refreshLook)
  elseif rec.active then
    Release(rec)
  end
end

local function EvaluateAll(refreshLook)
  for _, rec in ipairs(records) do EvaluateRecord(rec, refreshLook) end
  UpdatePoll()
end

--- One stick step (the driver's onStep): re-checks every condition first, so a modal or a lost
--  focus releases the stick before anything scrolls; then re-picks the target, moves the hint and
--  scrolls.
local function Step(rec, y, speed, elapsed)
  if not ShouldBeActive(rec) then
    Release(rec)
    UpdatePoll()
    return
  end
  local target = StickScroll.PickTarget(rec.entry)
  UpdateHint(rec, target)
  if target then StickScroll.StepList(target, y, speed, elapsed) end
end

---------------------------------------------------------------------------
-- Poll (its own frame; only while a window is open, visible or active)
---------------------------------------------------------------------------
local function NeedsPoll(rec)
  return rec.status == "done" and (rec.active or rec.open == true or IsWindowVisible(rec))
end

local function Poll(_, elapsed)
  sincePoll = sincePoll + (type(elapsed) == "number" and elapsed or 0)
  if sincePoll < StickScroll.POLL_INTERVAL then return end
  sincePoll = 0
  EvaluateAll(false)
end

UpdatePoll = function()
  if not pollFrame then return end
  local need = false
  for _, rec in ipairs(records) do
    if NeedsPoll(rec) then
      need = true
      break
    end
  end
  if need == polling then return end
  polling, sincePoll = need, 0
  pollFrame:SetScript("OnUpdate", need and Poll or nil)
end

---------------------------------------------------------------------------
-- Status (read only; for tests and other modules)
---------------------------------------------------------------------------
--- nil (not tried yet), "done" or "skipped" for the window `key`.
function StickScroll.GetStatus(key)
  local rec = recordsByKey[key]
  return rec and rec.status or nil
end

--- True while the window `key` has the stick.
function StickScroll.IsActive(key)
  local rec = recordsByKey[key]
  return rec ~= nil and rec.active == true
end

--- The window's stick frame and hint (Sofabound's own; nil before setup).
function StickScroll.GetStickFrame(key)
  local rec = recordsByKey[key]
  return rec and rec.frame or nil
end

function StickScroll.GetHint(key)
  local rec = recordsByKey[key]
  return rec and rec.hint or nil
end

--- True while the poll runs.
function StickScroll.IsPolling() return polling end

--- Called after a setting changed (the value is already saved). Out of combat it applies at once;
--  in combat nothing attaches and PLAYER_REGEN_ENABLED catches up. Safe before setup.
function StickScroll.SettingsChanged()
  if InCombat() then return end
  EvaluateAll(true)
end

---------------------------------------------------------------------------
-- Setup (once per window, out of combat)
---------------------------------------------------------------------------
local function OnChange()
  if InCombat() then return end
  EvaluateAll(true)
end

local function RegisterListeners()
  if listenersRegistered then return end
  listenersRegistered = true
  -- Unverified on Forever; an unknown event must not break the rest of the module.
  pcall(ns.RegisterEvent, "GAME_PAD_ACTIVE_CHANGED", OnChange)
  pcall(ns.RegisterEvent, "INPUT_DEVICE_INTERFACE_TRANSITION", OnChange)
  -- The module's only EventRegistry use: TabSwitch's focus change callback, on a private owner.
  local registry = EventRegistry
  local register = type(registry) == "table" and registry.RegisterCallback
  if IsFunction(register) then
    pcall(register, registry, FOCUS_EVENT, OnChange, callbackOwner)
  end
end

--- Everything the window needs before anything is created: CreateFrame, UIParent, ScrollList's
--  shared stick pieces and the window frame.
local function CanSetUp(rec)
  if not (IsFunction(CreateFrame) and type(UIParent) == "table") then return false end
  if type(ScrollList) ~= "table" or not (IsFunction(ScrollList.NewStickDriver)
    and IsFunction(ScrollList.NewStickHint) and IsFunction(ScrollList.ApplyStickHintAtlas)) then
    return false
  end
  return WindowOf(rec) ~= nil
end

--- Returns true when set up, false when something is missing. May raise; the caller treats that
--  as missing too. Creates the window's stick frame (hidden), its driver and hint, and the shared
--  poll frame.
local function SetUp(rec)
  if not CanSetUp(rec) then return false end
  local frame = CreateFrame("Frame", nil, UIParent)
  frame:Hide()
  frame:EnableMouse(false)
  local hint = ScrollList.NewStickHint(frame)
  local driver = ScrollList.NewStickDriver({
    onStep = function(y, speed, elapsed) Step(rec, y, speed, elapsed) end,
  })
  if not pollFrame then pollFrame = CreateFrame("Frame", nil, UIParent) end
  rec.frame, rec.hint, rec.driver = frame, hint, driver
  return true
end

local function TrySetup(rec)
  if rec.status then return end
  if InCombat() then
    rec.pending = true
    return
  end
  rec.pending = nil
  local ok, result = pcall(SetUp, rec)
  if not (ok and result) then
    rec.status = "skipped"
    rec.frame, rec.hint, rec.driver = nil, nil, nil
    return
  end
  rec.status = "done"
  RegisterListeners()
  EvaluateAll(true)
end

local function IsAddOnLoaded(name)
  local api = C_AddOns
  if type(api) ~= "table" or not IsFunction(api.IsAddOnLoaded) then return false end
  local ok, loaded = pcall(api.IsAddOnLoaded, name)
  return ok and loaded and true or false
end

---------------------------------------------------------------------------
-- Events
---------------------------------------------------------------------------
--- The window's open/close events (each pcall-registered; the close event only once the open event
--  registered, so `open` can't get stuck at false). The open event comes before a load-on-demand
--  window's addon loads, so it is recorded even before setup.
RegisterWindowEvents = function(rec)
  local entry = rec.entry
  if not entry.openEvent then return end
  local opened = pcall(ns.RegisterEvent, entry.openEvent, function()
    rec.open = true
    OnChange()
  end)
  if not (opened and entry.closeEvent) then return end
  pcall(ns.RegisterEvent, entry.closeEvent, function()
    rec.open = false
    if rec.active then Release(rec) end -- at once, also in combat
    OnChange()
  end)
end

ns.OnInitialize(function()
  for _, rec in ipairs(records) do
    local addon = rec.entry.addon
    if rec.status == nil and (addon == nil or IsAddOnLoaded(addon)) then TrySetup(rec) end
  end
end)

ns.RegisterEvent("ADDON_LOADED", function(name)
  for _, rec in ipairs(records) do
    if rec.status == nil and rec.entry.addon ~= nil and name == rec.entry.addon then TrySetup(rec) end
  end
end)

-- Releasing is always allowed (insecure, unprotected frames), also once lockdown has started.
ns.RegisterEvent("PLAYER_REGEN_DISABLED", function()
  combat = true
  for _, rec in ipairs(records) do
    if rec.active then Release(rec) end
  end
end)

ns.RegisterEvent("PLAYER_REGEN_ENABLED", function()
  combat = false
  if InCombatLockdown() then return end
  for _, rec in ipairs(records) do
    if rec.pending then TrySetup(rec) end
  end
  EvaluateAll(true)
end)
