-- Right-stick scrolling for Blizzard windows that don't opt in to it themselves (spec 021, revision
-- 2). The engine: a registry of windows (StickScrollWindows.lua holds the entries, for now only the
-- Auction House), picking which list should scroll, registering that list's ScrollBox with
-- Blizzard's smart navigation so Blizzard's own right-stick scrolling runs for the window, and
-- ScrollList's shared hint on the registered list's scroll bar thumb.
--
-- The desired target (DesiredTarget) is a list, or nil. It is a list when: the window is set up, its
-- frame is visible (and its close event hasn't fired since its open event), the client is in the
-- gamepad interface style, its setting is on, its IsBlocked() is false (for the Auction House:
-- Blizzard's Buy dialog is visible or Sofabound's quantity picker is open; an error counts as
-- blocked) and PickTarget finds a list. Controller focus isn't needed: Blizzard only scrolls its
-- active frame. Sync compares it with the list last sent (sentList) on the open/close events, the
-- TabSwitch focus callback, controller and interface-style changes, the end of combat,
-- SettingsChanged and a throttled poll (POLL_INTERVAL) that runs while a window is open or visible,
-- while something is registered, or while a clear is pending.
--
-- Rules for this file (spec 021 "Combat & taint"):
--  * Blizzard's smart navigation is used in exactly four ways, and this is the only Sofabound file
--    allowed to name the object (tests/static_spec.lua):
--     - read: its GetCurrentButton method under pcall (the cursor's button, no side effects);
--     - read: its GetActiveFrame method under pcall (its active window, no side effects, not
--       wrapped);
--     - read: its plain boolean field rightStickScrolling (only exactly true counts as on);
--     - the one setter, inside Register, under pcall, alone on its line:
--       SmartNavigation:SetScrollFrameForFrame(window, box)
--    The setter is wrapped by Blizzard's SecureHelper (WrapFunction in
--    Blizzard_GamepadSmartNavigation/SecureHelper.lua): an insecure call is handed to a secure attribute handler that
--    runs it securely, but only while its validator allows it (not in the Combat addon restriction).
--    Only two things are passed: the window frame (the registry's global, read through _G at call
--    time) and a list's ScrollBox field read at call time, or nil. Never a function or a table of
--    ours. Nothing on the object is written, no other method is called, the cursor is never moved,
--    and Blizzard's stick toggle (SetRightStickScrollingEnabled) is never called.
--  * A refused setter call is not a Lua error (Blizzard shows "Interface action failed"), so pcall
--    can't catch it. The combat gate before the call (CallBlocked) is the protection: no call while
--    PLAYER_REGEN_DISABLED has fired, while InCombatLockdown() is true, or while
--    C_RestrictedActions.IsAddOnRestrictionActive(Enum.AddOnRestrictionType.Combat) answers exactly
--    true (read under pcall right before a call, only when the function and the enum value exist;
--    otherwise only the combat check decides). Send itself checks it, so no path can call in combat.
--    ADDON_RESTRICTION_STATE_CHANGED isn't used (the read always answers false while it dispatches);
--    the poll catches up when only the restriction blocked a call.
--  * Combat freezes the registration: nothing is sent or cleared, Blizzard keeps scrolling the last
--    list, and the hint keeps following it. PLAYER_REGEN_ENABLED runs pending setup and a pending
--    clear, then syncs every window. A close in combat leaves a pending clear (pendingClear): the
--    nil call goes out once the gate opens, only if the window hasn't reopened.
--  * Sofabound takes no stick input, scrolls no ScrollBox and leaves the camera alone; Blizzard's
--    smart navigation does all three once the list is registered. On a ScrollBox only
--    GetDerivedScrollRange is read, and only for the hint (range above MIN_RANGE, Blizzard's own
--    threshold).
--  * Blizzard guard: once per visit (reset on the open event and at setup), before the first non-nil
--    call while nothing of ours is registered, Sync checks whether Blizzard already owns the
--    window's scrolling: the window is the active frame and rightStickScrolling is already true. If
--    so (guard "blizzard"), no call is made for the rest of the visit and the hint stays hidden. An
--    unreadable signal counts as not owned.
--  * Re-send: Blizzard drops a window's panel when it closes and may create it after the open
--    event, so a call can land on no panel and do nothing. From the poll only (never from events),
--    at most once per tick, the current target is sent again when the window is Blizzard's active
--    frame and rightStickScrolling is false. A pcall that fails (missing object or method) still
--    counts as sent, so it isn't retried every poll.
--  * Reopen edge (accepted): if the window reopens in combat after a close left a pending clear, and
--    Blizzard had somehow kept the old panel with our box, the guard could take our stale
--    registration for Blizzard's. Blizzard drops the panel on close (RemovePanelInfo in
--    Blizzard_GamepadSmartNavigation/SmartNavigation.lua), so this shouldn't happen.
--  * The hint is Sofabound's own unnamed, mouse-disabled frame (parent UIParent), anchored with one
--    SetPoint relative to the registered list's thumb (set again only when the thumb changes;
--    cleared when the hint hides), never parented to it. It shows when a list is registered, the
--    guard isn't "blizzard", the window has controller focus (TabSwitch.IsControllerFocused), the
--    list can scroll, an atlas was found and the thumb is visible. The scroll bar is only read: its
--    Track.Thumb field, and on the thumb IsVisible, GetFrameStrata and GetFrameLevel. Its strata is
--    one step above the thumb's (MEDIUM -> HIGH, capped at TOOLTIP; HIGH when the thumb's is
--    unreadable or unknown) and its level the thumb's + 1. The thumb (MinimalScrollBar's EventButton,
--    Blizzard_SharedXML/Shared/Scroll/MinimalScrollBar.xml) isn't protected, so moving our own frame
--    relative to it is allowed in combat. The atlas is re-read on event-driven syncs and when a list
--    gets registered, not on every poll.
--  * No hooks on Blizzard frames or functions, no bindings of any kind, never Blizzard's shared
--    scroll bar hint frame, never the binding manager or Blizzard's gamepad binding groups, no
--    Auction House API. Window show/hide comes from events and the poll; focus from TabSwitch.
--  * Manual checks in game (AC8, AC13): after scrolling the results with the stick, the D-pad moves
--    onto result rows and categories normally. Then buy an item auction, buy a commodity through
--    spec 006's dialog, post an auction, cancel an auction and close the Auction House with Escape:
--    no "Interface action failed", no ADDON_ACTION_BLOCKED and no Lua error. Note how long the stick
--    takes to work after the first open, and whether the Buy dialog becomes Blizzard's active frame.
--
-- Blizzard frame names are registry data, resolved through _G at call time.
local _, ns = ...

local error, ipairs, pcall, type = error, ipairs, pcall, type
local math_huge, math_min = math.huge, math.min
local InCombatLockdown = InCombatLockdown
-- CreateFrame, UIParent, C_AddOns, C_RestrictedActions, Enum and EventRegistry are read at call
-- time, so a missing one skips quietly and tests can swap them.

local ScrollList = ns.ScrollList -- loaded before this file (TOC order)

local StickScroll = {}
ns.StickScroll = StickScroll

-- How many parents of the cursor's button are checked for a known list.
StickScroll.MAX_PARENT_DEPTH = 30
-- A list shows the hint only when its range is above this many pixels: Blizzard's smart navigation
-- uses the same threshold (`scrollRange > 0.01`), so a sub-pixel range that comes from rounding
-- counts as "everything fits".
StickScroll.MIN_RANGE = 0.01
-- Seconds between polls.
StickScroll.POLL_INTERVAL = 0.15
-- The hint's strata when the thumb's can't be read or isn't a known strata.
StickScroll.HINT_FALLBACK_STRATA = "HIGH"
-- Frame strata from lowest to highest; the hint goes one step above the thumb's.
StickScroll.STRATA_ORDER = {
  "BACKGROUND", "LOW", "MEDIUM", "HIGH", "DIALOG", "FULLSCREEN", "FULLSCREEN_DIALOG", "TOOLTIP",
}
local MAX_FRAME_LEVEL = 10000 -- the client's highest frame level
local FOCUS_EVENT = "Gamepad.RefreshFrameFocus"
local GUARD_BLIZZARD, GUARD_CHECKED = "blizzard", "checked"

local entries = {} -- registered entries, in registration order
local keys = {}    -- key -> true
-- One per entry, in registration order: { entry, status (nil, "done", "skipped"), pending, open
-- (nil unknown, true after the open event, false after the close event), sentList (the list last
-- sent, nil after a nil call or a close), guard (nil, "checked", "blizzard"; per visit),
-- pendingClear, hint, hintAtlas, hintThumb, hintStrata, hintLevel }.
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
-- Smart navigation (the three reads and the one setter allowed)
---------------------------------------------------------------------------
local function ReadScrollingFlag()
  return SmartNavigation.rightStickScrolling == true
end

local function ReadCurrentButton()
  return SmartNavigation:GetCurrentButton()
end

local function ReadActiveFrame()
  return SmartNavigation:GetActiveFrame()
end

--- The setter, run only through pcall in Send, and only out of combat (CallBlocked).
local function Register(window, box)
  SmartNavigation:SetScrollFrameForFrame(window, box)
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

--- Blizzard's active window (a table), or nil when there is none or it can't be read.
local function ActiveFrame()
  local ok, frame = pcall(ReadActiveFrame)
  if ok and type(frame) == "table" then return frame end
  return nil
end

--- True when Blizzard's SecureHelper would refuse an insecure call: the Combat addon restriction is
--  exactly true. False when the API or the enum value is missing, or the read raises.
local function ReadCombatRestriction()
  local api = C_RestrictedActions
  local types = type(Enum) == "table" and Enum.AddOnRestrictionType
  local combatType = type(types) == "table" and types.Combat
  if type(api) ~= "table" or not IsFunction(api.IsAddOnRestrictionActive) or combatType == nil
    or combatType == false then
    return false
  end
  return api.IsAddOnRestrictionActive(combatType) == true
end

--- No smart-navigation call may be made now: combat (PLAYER_REGEN_DISABLED or lockdown) or the
--  Combat addon restriction (read only when the combat check passes).
local function CallBlocked()
  if InCombat() then return true end
  local ok, active = pcall(ReadCombatRestriction)
  return ok and active == true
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

--- `list`'s ScrollBox when it has the one method the hint reads, else nil.
local function ScrollBoxOf(list)
  if type(list) ~= "table" then return nil end
  local box = list.ScrollBox
  if type(box) ~= "table" or type(box.GetDerivedScrollRange) ~= "function" then return nil end
  return box
end

--- True when `list` is a frame that's visible and has a ScrollBox (ScrollBoxOf).
local function IsUsable(list)
  if not ScrollBoxOf(list) or type(list.IsVisible) ~= "function" then return false end
  local ok, visible = pcall(list.IsVisible, list)
  return ok and visible == true
end

--- True when `list`'s ScrollBox can scroll: its range is a plain number above MIN_RANGE.
function StickScroll.CanScroll(list)
  local box = ScrollBoxOf(list)
  if not box then return false end
  local ok, range = pcall(box.GetDerivedScrollRange, box)
  return ok and IsPlainNumber(range) and range > StickScroll.MIN_RANGE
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

--- The list that should scroll for `entry`: the visible known list holding Blizzard's cursor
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

--- What module[method](...) returns under pcall, or nil when it is missing or raises.
local function Ask(module, method, ...)
  if type(module) ~= "table" or not IsFunction(module[method]) then return nil end
  local ok, answer = pcall(module[method], ...)
  if ok then return answer end
  return nil
end

--- Shows the hint centred on the registered list's thumb when the guard isn't "blizzard", the
--  window has controller focus, the list can scroll, an atlas was found and the thumb is visible;
--  hides it otherwise.
local function UpdateHint(rec)
  local hint = rec.hint
  if not hint then return end
  local list = rec.sentList
  local thumb = list and rec.guard ~= GUARD_BLIZZARD and rec.hintAtlas
    and Ask(ns.TabSwitch, "IsControllerFocused", rec.entry.focusKey) == true
    and StickScroll.CanScroll(list) and ThumbOf(list)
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
-- Registration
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

--- true, false, or "error" (raised) from the entry's optional function `field`.
local function EntrySays(entry, field)
  local fn = entry[field]
  if not IsFunction(fn) then return false end
  local ok, answer = pcall(fn)
  if not ok then return "error" end
  return answer == true
end

--- The list `rec`'s window should have registered right now, or nil (read only).
local function DesiredTarget(rec)
  local entry = rec.entry
  if rec.status ~= "done" or rec.open == false then return nil end
  if not IsWindowVisible(rec) then return nil end
  if Ask(ns.ControllerUI, "IsGamepadStyle") ~= true then return nil end
  if EntrySays(entry, "IsEnabled") ~= true then return nil end
  if EntrySays(entry, "IsBlocked") ~= false then return nil end -- an error counts as blocked
  return StickScroll.PickTarget(entry)
end

--- Registers `list`'s ScrollBox (nil: clears) for the window. Returns false at once when a call
--  isn't allowed now (CallBlocked); otherwise calls under pcall, records `list` as sent (also when
--  the pcall fails, so a missing object or method isn't retried every poll) and returns true.
local function Send(rec, list)
  if CallBlocked() then return false end
  local window = WindowOf(rec)
  local box = list and list.ScrollBox
  if window then pcall(Register, window, box) end
  rec.sentList = list
  return true
end

--- True when the window is Blizzard's active frame.
local function IsActiveFrame(rec)
  local window = WindowOf(rec)
  return window ~= nil and ActiveFrame() == window
end

--- The once-per-visit Blizzard guard, run right before a non-nil call until it has been decided.
--  Returns true (and remembers it for the visit) when nothing of ours is registered and Blizzard
--  already owns the window's scrolling; otherwise the visit is marked checked.
local function BlizzardOwns(rec)
  if rec.guard ~= nil then return false end
  if rec.sentList == nil and IsActiveFrame(rec) and StickScroll.BlizzardScrolling() then
    rec.guard = GUARD_BLIZZARD
    return true
  end
  rec.guard = GUARD_CHECKED
  return false
end

--- Brings the registration in line with DesiredTarget: a call when the target changed, or (poll
--  only) the re-send when the window is active and Blizzard's flag is off. Frozen while CallBlocked.
--  Then updates the hint (re-reading its atlas on event-driven syncs and when a list gets
--  registered).
local function Sync(rec, fromPoll)
  if rec.status ~= "done" then return end
  local desired = DesiredTarget(rec)
  if rec.guard == GUARD_BLIZZARD then
    HideHint(rec)
    return
  end
  local wasRegistered = rec.sentList ~= nil
  local wantsCall = desired ~= rec.sentList
  if not wantsCall and fromPoll and desired ~= nil then
    wantsCall = IsActiveFrame(rec) and not StickScroll.BlizzardScrolling()
  end
  if wantsCall and not CallBlocked() then
    if desired ~= nil and BlizzardOwns(rec) then
      HideHint(rec)
      return
    end
    Send(rec, desired)
  end
  if not fromPoll or (not wasRegistered and rec.sentList ~= nil) then
    rec.hintAtlas = ScrollList.ApplyStickHintAtlas(rec.hint)
  end
  UpdateHint(rec)
end

--- Sends the nil call a close in combat left pending, once nothing blocks it, unless the window has
--  reopened (then the flag is dropped).
local function FlushPendingClear(rec)
  if not rec.pendingClear then return end
  if rec.open == true then
    rec.pendingClear = nil
    return
  end
  if Send(rec, nil) then rec.pendingClear = nil end
end

local UpdatePoll -- defined with the poll below

local function SyncAll(fromPoll)
  for _, rec in ipairs(records) do
    if rec.status == "done" then
      FlushPendingClear(rec)
      Sync(rec, fromPoll)
    end
  end
  UpdatePoll()
end

---------------------------------------------------------------------------
-- Poll (its own frame)
---------------------------------------------------------------------------
local function NeedsPoll(rec)
  if rec.status ~= "done" then return false end
  return rec.open == true or rec.sentList ~= nil or rec.pendingClear == true or IsWindowVisible(rec)
end

local function Poll(_, elapsed)
  sincePoll = sincePoll + (type(elapsed) == "number" and elapsed or 0)
  if sincePoll < StickScroll.POLL_INTERVAL then return end
  sincePoll = 0
  SyncAll(true)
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

--- The list last sent for the window `key` (what Blizzard should be scrolling), or nil.
function StickScroll.GetRegisteredList(key)
  local rec = recordsByKey[key]
  return rec and rec.sentList or nil
end

--- The window's hint (Sofabound's own; nil before setup).
function StickScroll.GetHint(key)
  local rec = recordsByKey[key]
  return rec and rec.hint or nil
end

--- True while the poll runs.
function StickScroll.IsPolling() return polling end

--- Called after a setting changed (the value is already saved). Out of combat it applies at once;
--  in combat nothing is sent and PLAYER_REGEN_ENABLED catches up. Safe before setup.
function StickScroll.SettingsChanged()
  if InCombat() then return end
  SyncAll(false)
end

---------------------------------------------------------------------------
-- Setup (once per window, out of combat)
---------------------------------------------------------------------------
--- Event-driven sync, out of combat only; in combat only the poll is started or stopped.
local function OnChange()
  if InCombat() then
    UpdatePoll()
    return
  end
  SyncAll(false)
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
--  shared hint pieces and the window frame.
local function CanSetUp(rec)
  if not (IsFunction(CreateFrame) and type(UIParent) == "table") then return false end
  if type(ScrollList) ~= "table" or not (IsFunction(ScrollList.NewStickHint)
    and IsFunction(ScrollList.ApplyStickHintAtlas)) then
    return false
  end
  return WindowOf(rec) ~= nil
end

--- Returns true when set up, false when something is missing. May raise; the caller treats that
--  as missing too. Creates the window's hint (hidden, on UIParent) and the shared poll frame.
local function SetUp(rec)
  if not CanSetUp(rec) then return false end
  local hint = ScrollList.NewStickHint(UIParent)
  if not pollFrame then pollFrame = CreateFrame("Frame", nil, UIParent) end
  rec.hint = hint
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
    rec.hint = nil
    return
  end
  rec.status = "done"
  rec.guard = nil -- a visit starts
  RegisterListeners()
  SyncAll(false)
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
--- The window closed: hint hidden, then the nil call (out of combat) or a pending clear (in
--  combat), but only when something of ours is registered. The last-sent list and the guard are
--  forgotten either way.
local function OnClose(rec)
  rec.open = false
  HideHint(rec)
  if rec.sentList ~= nil and not Send(rec, nil) then rec.pendingClear = true end
  rec.sentList, rec.guard = nil, nil
end

--- The window's open/close events (each pcall-registered; the close event only once the open event
--  registered, so `open` can't get stuck at false). The open event comes before a load-on-demand
--  window's addon loads, so it is recorded even before setup.
RegisterWindowEvents = function(rec)
  local entry = rec.entry
  if not entry.openEvent then return end
  local opened = pcall(ns.RegisterEvent, entry.openEvent, function()
    rec.open = true
    rec.guard, rec.pendingClear = nil, nil -- a visit starts
    OnChange()
  end)
  if not (opened and entry.closeEvent) then return end
  pcall(ns.RegisterEvent, entry.closeEvent, function()
    OnClose(rec)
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

-- Combat freezes the registration: nothing is sent or cleared until it ends.
ns.RegisterEvent("PLAYER_REGEN_DISABLED", function()
  combat = true
end)

ns.RegisterEvent("PLAYER_REGEN_ENABLED", function()
  combat = false
  if InCombatLockdown() then return end
  for _, rec in ipairs(records) do
    if rec.pending then TrySetup(rec) end
  end
  SyncAll(false)
end)
