-- Right-stick scrolling for Blizzard windows that don't opt in to it themselves (spec 021, revision
-- 2; generalised to scroll targets by spec 022). The engine: a registry of windows
-- (StickScrollWindows.lua holds the entries), picking which scroll target should scroll,
-- registering that target's scroll object with Blizzard's smart navigation so Blizzard's own
-- right-stick scrolling runs for the window, and ScrollList's shared hint on the registered target's
-- scroll bar thumb.
--
-- A scroll target is a plain table an entry's Lists(window) builds at call time:
--   { container = <frame>, scroll = <scroll object>, bar = <scroll bar>, kind = <kind> }
-- The container is what the cursor rule and the visibility check look at, the scroll object is what
-- Blizzard is given, and the bar's Track.Thumb carries the hint. Targets are new tables on every
-- call, so two targets are the same when their container and scroll object are equal (SameTarget);
-- they are never compared by identity. There are three kinds, each with one read-only range read,
-- used only for the hint ("can scroll"), with Blizzard's own thresholds:
--   * "ScrollBox" (WowScrollBoxList): GetDerivedScrollRange() above MIN_RANGE;
--   * "ScrollFrame": GetVerticalScrollRange() above MIN_RANGE;
--   * "ScrollingMessageFrame": GetMaxScrollRange() above 0.
-- Blizzard's right-stick handler (the OnUpdate in
-- Blizzard_GamepadSmartNavigation/SmartNavigation.lua) picks how to scroll an object in this order:
-- IsObjectType("ScrollFrame") true -> ScrollFrame; else a truthy isScrollingMessageFrame field ->
-- ScrollingMessageFrame; else ScrollBox. Handing it an object it would treat as another kind would
-- make Blizzard's OnUpdate raise, so a target counts as usable only when that same order (read only:
-- IsObjectType("ScrollFrame") under pcall and the isScrollingMessageFrame field) agrees with its
-- declared kind and the object has the kind's range read (KindRead). A mismatch, an unknown kind, or
-- a missing container, scroll object or method skips the target quietly. A missing bar only hides
-- the hint.
--
-- The desired target (DesiredTarget) is a target, or nil. It is a target when: the window is set up,
-- its frame is visible (and its close event hasn't fired since its open event), the client is in the
-- gamepad interface style, its setting is on, its IsBlocked() is false (for the Auction House:
-- Blizzard's Buy dialog is visible or Sofabound's quantity picker is open; an error counts as
-- blocked) and PickTarget finds a target. Controller focus isn't needed: Blizzard only scrolls its
-- active frame. Sync compares it with the target last sent (sentTarget) on the open/close events,
-- the TabSwitch focus callback, controller and interface-style changes, the end of combat,
-- SettingsChanged and a throttled poll (POLL_INTERVAL) that runs while a window is open or visible,
-- while something is registered, or while a clear is pending.
--
-- Windows without game events (spec 022: Communities has no open or close event). Such an entry has
-- no openEvent, and its frame's visibility stands in for the events (WatchVisibility, at the top of
-- every sync, in combat too): hidden -> visible starts a visit exactly as an open event does (open,
-- guard reset, a pending clear dropped), and visible -> hidden runs the same close path as a close
-- event (OnClose: hint hidden, nil out of combat or a pending clear in combat, the last-sent target
-- and the guard forgotten). To notice the window opening, the poll keeps running for such an entry
-- while it is set up and the client is in the gamepad interface style: one IsVisible read every
-- POLL_INTERVAL. The TabSwitch focus callback syncs at once, so focus on the window registers without
-- waiting for the poll. In the mouse style the poll may stop; the next sync catches up.
--
-- Rules for this file (spec 021 "Combat & taint", spec 022):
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
--    time) and the scroll field of the target just resolved at call time, or nil. Never a function
--    or a table of ours. Nothing on the object is written, no other method is called, the cursor is
--    never moved, and Blizzard's stick toggle (SetRightStickScrollingEnabled) is never called.
--  * A refused setter call is not a Lua error (Blizzard shows "Interface action failed"), so pcall
--    can't catch it. The combat gate before the call (CallBlocked) is the protection: no call while
--    PLAYER_REGEN_DISABLED has fired, while InCombatLockdown() is true, or while
--    C_RestrictedActions.IsAddOnRestrictionActive(Enum.AddOnRestrictionType.Combat) answers exactly
--    true (read under pcall right before a call, only when the function and the enum value exist;
--    otherwise only the combat check decides). Send itself checks it, so no path can call in combat.
--    ADDON_RESTRICTION_STATE_CHANGED isn't used (the read always answers false while it dispatches);
--    the poll catches up when only the restriction blocked a call.
--  * Combat freezes the registration: nothing is sent or cleared, Blizzard keeps scrolling the last
--    target, and the hint keeps following it. PLAYER_REGEN_ENABLED runs pending setup and a pending
--    clear, then syncs every window. A close in combat leaves a pending clear (pendingClear): the
--    nil call goes out once the gate opens, only if the window hasn't reopened.
--  * Sofabound takes no stick input, scrolls nothing and leaves the camera alone; Blizzard's smart
--    navigation does all three once the target is registered. Sofabound never calls
--    SetScrollPercentage, SetVerticalScroll, ScrollByAmount, ScrollUp, ScrollDown or SetScrollOffset
--    on anything (tests/static_spec.lua bans them in the code of both stick files). On a scroll
--    object only IsObjectType("ScrollFrame"), the isScrollingMessageFrame field and its kind's one
--    range read are used, and the range only for the hint.
--  * Blizzard guard: once per visit (reset on the open event and at setup), before the first non-nil
--    call while nothing of ours is registered, Sync checks whether Blizzard already owns the
--    window's scrolling: the window is the active frame and rightStickScrolling is already true. If
--    so (guard "blizzard"), no call is made for the rest of the visit and the hint stays hidden. An
--    unreadable signal counts as not owned.
--  * Re-send: Blizzard drops a window's panel when it closes and may create it after the open
--    event, so a call can land on no panel and do nothing. From the poll only (never from events),
--    at most once per tick, the current target is sent again when the window is Blizzard's active
--    frame and rightStickScrolling is false. A pcall that fails (missing object or method) still
--    counts as sent, so a target change makes one attempt; after that only the re-send rule tries
--    again, which is at most once per poll tick and only while the window is the active frame with
--    the flag off.
--  * Reopen edge (accepted): if the window reopens in combat after a close left a pending clear, and
--    Blizzard had somehow kept the old panel with our scroll object, the guard could take our stale
--    registration for Blizzard's. Blizzard drops the panel on close: when it creates a panel it
--    watches that frame's OnHide, which calls HandlePanelClose -> RemovePanelInfo
--    (Blizzard_GamepadSmartNavigation/SmartNavigation.lua:816-817, :869-898). That holds for every
--    panel, the Auction House and CommunitiesFrame alike, so this shouldn't happen.
--  * The hint is Sofabound's own unnamed, mouse-disabled frame (parent UIParent), anchored with one
--    SetPoint relative to the registered target's thumb (set again only when the thumb changes;
--    cleared when the hint hides), never parented to it. It shows when a target is registered, the
--    guard isn't "blizzard", the window has controller focus (TabSwitch.IsControllerFocused), the
--    target can scroll, an atlas was found and the thumb is visible. The scroll bar is only read: its
--    Track.Thumb field, and on the thumb IsVisible, GetFrameStrata and GetFrameLevel. Its strata is
--    one step above the thumb's (MEDIUM -> HIGH, capped at TOOLTIP; HIGH when the thumb's is
--    unreadable or unknown) and its level the thumb's + 1. The thumb (MinimalScrollBar's EventButton,
--    Blizzard_SharedXML/Shared/Scroll/MinimalScrollBar.xml) isn't protected, so moving our own frame
--    relative to it is allowed in combat. The atlas is re-read on event-driven syncs and when a target
--    gets registered, not on every poll.
--  * No hooks on Blizzard frames or functions, no bindings of any kind, never Blizzard's shared
--    scroll bar hint frame, never the binding manager or Blizzard's gamepad binding groups, no
--    Auction House API. Window show/hide comes from events and the poll; focus from TabSwitch.
--  * Communities (spec 022): no hooks on the Communities window or its children, no Club, Club
--    Finder or guild API, never its display-mode setter, and nothing on any Communities frame is
--    called or written. The window is read only as _G[entry.frameName] with frameName the string
--    "CommunitiesFrame", plus IsVisible on it and on each target's container. TabSwitch's own
--    Communities hooks (spec 004) are TabSwitch's, untouched here. tests/static_spec.lua checks it.
--  * Manual checks in game (AC8, AC13): after scrolling the results with the stick, the D-pad moves
--    onto result rows and categories normally. Then buy an item auction, buy a commodity through
--    spec 006's dialog, post an auction, cancel an auction and close the Auction House with Escape:
--    no "Interface action failed", no ADDON_ACTION_BLOCKED and no Lua error. Note how long the stick
--    takes to work after the first open, and whether the Buy dialog becomes Blizzard's active frame.
--  * Manual checks in game for Communities (spec 022 AC9, AC10):
--     - each target scrolls with the right stick: the member list (Roster, and beside Chat with the
--       cursor in it), chat messages, guild perks, guild rewards, guild news, the guild info text, the
--       message of the day (if long enough), the guild/community list on the left, and applicants if
--       available;
--     - registering a ScrollFrame (guild info text, MOTD) and a ScrollingMessageFrame (chat) from
--       addon code works: they scroll, and nothing is reported;
--     - after scrolling the roster with the stick, the D-pad moves onto member rows normally and the
--       cursor stays in step;
--     - a member's detail popup, the Y "more actions" menu, switching tabs with the bumpers, typing
--       in chat and closing with Escape all work;
--     - throughout: no "Interface action failed", no ADDON_ACTION_BLOCKED and no Lua error.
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

-- How many parents of the cursor's button are checked for a known target.
StickScroll.MAX_PARENT_DEPTH = 30
-- A ScrollBox or ScrollFrame target shows the hint only when its range is above this many pixels:
-- Blizzard's smart navigation uses the same threshold (`> 0.01`), so a sub-pixel range that comes
-- from rounding counts as "everything fits". A ScrollingMessageFrame uses `> 0` (Blizzard's).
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
-- (nil unknown, true after the open event, false after the close event; for a window without events
-- the same from its visibility), wasVisible (event-less windows only: the visibility last seen),
-- sentTarget (the target last sent, refreshed with an equal one on each sync; nil after a nil call or
-- a close), guard (nil, "checked", "blizzard"; per visit), pendingClear, hint, hintAtlas, hintThumb,
-- hintStrata, hintLevel }.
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
--  and closing; without an openEvent the window's visibility is watched instead), IsEnabled(),
--  Lists(window) -> { main = { target, ... }, extra = { target, ... } } (scroll targets, see the
--  header; new tables each call), and optional IsBlocked() (true while a modal is up).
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
-- Scroll targets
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

-- The three kinds a target may declare (spec 022).
local KINDS = { ScrollBox = true, ScrollFrame = true, ScrollingMessageFrame = true }

--- How Blizzard's right-stick handler would treat `scroll`, in its order (read only): "ScrollFrame"
--  when IsObjectType("ScrollFrame") answers true, else "ScrollingMessageFrame" when the
--  isScrollingMessageFrame field is exactly true (the intrinsic's KeyValue), else "ScrollBox" when
--  that field is nil or false. nil (no kind) when IsObjectType is missing or answers a secret, or
--  the field holds any other truthy value (Blizzard would take it for a message frame, but it isn't
--  a real one). May raise; the caller uses pcall.
local function BlizzardKind(scroll)
  if not IsFunction(scroll.IsObjectType) then return nil end
  local isFrame = scroll:IsObjectType("ScrollFrame")
  if IsSecret(isFrame) then return nil end
  if isFrame == true then return "ScrollFrame" end
  local flag = scroll.isScrollingMessageFrame
  if flag == true then return "ScrollingMessageFrame" end
  if flag then return nil end
  return "ScrollBox"
end

--- `target`'s scroll object and its kind's range read, when the declared kind is known, matches
--  BlizzardKind and the object has that read; else nil. May raise (the caller uses pcall).
local function KindReadUnsafe(target)
  if type(target) ~= "table" then return nil end
  local kind, scroll = target.kind, target.scroll
  if not KINDS[kind] or type(scroll) ~= "table" then return nil end
  if BlizzardKind(scroll) ~= kind then return nil end
  local read
  if kind == "ScrollBox" then
    read = scroll.GetDerivedScrollRange
  elseif kind == "ScrollFrame" then
    read = scroll.GetVerticalScrollRange
  else
    read = scroll.GetMaxScrollRange
  end
  if not IsFunction(read) then return nil end
  return scroll, read
end

--- KindReadUnsafe under pcall: (scroll, read) or nil.
local function KindRead(target)
  local ok, scroll, read = pcall(KindReadUnsafe, target)
  if ok and scroll then return scroll, read end
  return nil
end

--- True when `target` is usable: its container is a frame that's visible and its scroll object
--  passes KindRead.
local function IsUsable(target)
  if not KindRead(target) then return false end
  local container = target.container
  if type(container) ~= "table" or not IsFunction(container.IsVisible) then return false end
  local ok, visible = pcall(container.IsVisible, container)
  return ok and visible == true
end

--- True when `a` and `b` are the same target: both nil, or equal container and scroll object.
local function SameTarget(a, b)
  if a == nil or b == nil then return a == b end
  return a.container == b.container and a.scroll == b.scroll
end

--- True when `target` can scroll: its kind's range read gives a plain number above the kind's
--  threshold (MIN_RANGE, or 0 for a ScrollingMessageFrame).
function StickScroll.CanScroll(target)
  local scroll, read = KindRead(target)
  if not scroll then return false end
  local ok, range = pcall(read, scroll)
  if not ok or not IsPlainNumber(range) then return false end
  -- Blizzard's own thresholds: `> 0` for a ScrollingMessageFrame, `> 0.01` for the other two.
  if target.kind == "ScrollingMessageFrame" then return range > 0 end
  return range > StickScroll.MIN_RANGE
end

--- `frame`'s parent, or nil.
local function ParentOf(frame)
  if type(frame) ~= "table" or type(frame.GetParent) ~= "function" then return nil end
  local ok, parent = pcall(frame.GetParent, frame)
  if ok and type(parent) == "table" then return parent end
  return nil
end

--- The entry's targets for its window as two arrays (main, extra), or nil.
local function TargetsOf(entry)
  if type(entry) ~= "table" or type(entry.Lists) ~= "function" then return nil end
  local window = _G[entry.frameName]
  if type(window) ~= "table" then return nil end
  local ok, targets = pcall(entry.Lists, window)
  if not ok or type(targets) ~= "table" then return nil end
  local main = type(targets.main) == "table" and targets.main or {}
  local extra = type(targets.extra) == "table" and targets.extra or {}
  return main, extra
end

--- The visible known target `frame` belongs to (it or one of its ancestors is the target's container
--  or scroll object), or nil. Stops at the depth cap or the top.
local function TargetContaining(frame, groups)
  for _ = 1, StickScroll.MAX_PARENT_DEPTH do
    if frame == nil then return nil end
    for _, group in ipairs(groups) do
      for _, target in ipairs(group) do
        if type(target) == "table" and (frame == target.container or frame == target.scroll)
          and IsUsable(target) then
          return target
        end
      end
    end
    frame = ParentOf(frame)
  end
  return nil
end

--- The target that should scroll for `entry`: the visible known target holding Blizzard's cursor
--  button, else the first visible main target, else nil. Re-read on every call.
function StickScroll.PickTarget(entry)
  local main, extra = TargetsOf(entry)
  if not main then return nil end
  local button = StickScroll.CurrentButton()
  if button then
    local target = TargetContaining(button, { main, extra })
    if target then return target end
  end
  for _, target in ipairs(main) do
    if IsUsable(target) then return target end
  end
  return nil
end

---------------------------------------------------------------------------
-- The hint on Blizzard's thumb (read only on the scroll bar)
---------------------------------------------------------------------------
--- `target`'s scroll bar thumb (target.bar.Track.Thumb), or nil.
local function ThumbOf(target)
  local bar = type(target) == "table" and target.bar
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

--- Shows the hint centred on the registered target's thumb when the guard isn't "blizzard", the
--  window has controller focus, the target can scroll, an atlas was found and the thumb is visible;
--  hides it otherwise.
local function UpdateHint(rec)
  local hint = rec.hint
  if not hint then return end
  local target = rec.sentTarget
  local thumb = target and rec.guard ~= GUARD_BLIZZARD and rec.hintAtlas
    and Ask(ns.TabSwitch, "IsControllerFocused", rec.entry.focusKey) == true
    and StickScroll.CanScroll(target) and ThumbOf(target)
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

--- The target `rec`'s window should have registered right now, or nil (read only).
local function DesiredTarget(rec)
  local entry = rec.entry
  if rec.status ~= "done" or rec.open == false then return nil end
  if not IsWindowVisible(rec) then return nil end
  if Ask(ns.ControllerUI, "IsGamepadStyle") ~= true then return nil end
  if EntrySays(entry, "IsEnabled") ~= true then return nil end
  if EntrySays(entry, "IsBlocked") ~= false then return nil end -- an error counts as blocked
  return StickScroll.PickTarget(entry)
end

--- Registers `target`'s scroll object (nil: clears) for the window. `target` is the one just
--  resolved, so its scroll field was read at call time. Returns false at once when a call isn't
--  allowed now (CallBlocked); otherwise calls under pcall, records `target` as sent (also when the
--  pcall fails, so a target change makes one attempt; see the re-send rule) and returns true.
local function Send(rec, target)
  if CallBlocked() then return false end
  local window = WindowOf(rec)
  local scroll = target and target.scroll
  if window then pcall(Register, window, scroll) end
  rec.sentTarget = target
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
  if rec.sentTarget == nil and IsActiveFrame(rec) and StickScroll.BlizzardScrolling() then
    rec.guard = GUARD_BLIZZARD
    return true
  end
  rec.guard = GUARD_CHECKED
  return false
end

--- Brings the registration in line with DesiredTarget: a call when the target changed, or (poll
--  only) the re-send when the window is active and Blizzard's flag is off. Frozen while CallBlocked.
--  Desired and sent are compared with SameTarget; an equal desired target replaces the sent one
--  without a call (same scroll object), so the hint reads the current bar. Then updates the hint
--  (re-reading its atlas on event-driven syncs and when a target gets registered).
local function Sync(rec, fromPoll)
  if rec.status ~= "done" then return end
  local desired = DesiredTarget(rec)
  if rec.guard == GUARD_BLIZZARD then
    HideHint(rec)
    return
  end
  local wasRegistered = rec.sentTarget ~= nil
  local wantsCall = not SameTarget(desired, rec.sentTarget)
  if not wantsCall then rec.sentTarget = desired end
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
  if not fromPoll or (not wasRegistered and rec.sentTarget ~= nil) then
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

--- A visit starts (the open event, or an event-less window becoming visible): open, the guard is
--  reset and a pending clear from the last visit is dropped.
local function StartVisit(rec)
  rec.open = true
  rec.guard, rec.pendingClear = nil, nil
end

--- The window closed: hint hidden, then the nil call (out of combat) or a pending clear (in
--  combat), but only when something of ours is registered. The last-sent target and the guard are
--  forgotten either way.
local function OnClose(rec)
  rec.open = false
  HideHint(rec)
  if rec.sentTarget ~= nil and not Send(rec, nil) then rec.pendingClear = true end
  rec.sentTarget, rec.guard = nil, nil
end

--- For a window without an open event (spec 022: Communities), its visibility stands in for the
--  open and close events: hidden -> visible starts a visit, visible -> hidden runs OnClose. The
--  last seen state is rec.wasVisible (nil before the first look). Runs on every sync, in combat
--  too (OnClose then leaves a pending clear). Read only on the window (IsVisible).
local function WatchVisibility(rec)
  if rec.entry.openEvent then return end
  local visible = IsWindowVisible(rec)
  local was = rec.wasVisible
  if visible == was then return end
  rec.wasVisible = visible
  if visible then
    StartVisit(rec)
  elseif was == true then
    OnClose(rec)
  end
end

local UpdatePoll -- defined with the poll below

local function SyncAll(fromPoll)
  for _, rec in ipairs(records) do
    if rec.status == "done" then
      WatchVisibility(rec)
      FlushPendingClear(rec)
      Sync(rec, fromPoll)
    end
  end
  UpdatePoll()
end

---------------------------------------------------------------------------
-- Poll (its own frame)
---------------------------------------------------------------------------
--- The poll runs for a set-up window while it is open or visible, something is registered or a
--  clear is pending, and (spec 022) for a window without an open event all the time in the gamepad
--  interface style: its visibility is the only way to notice it opening.
local function NeedsPoll(rec)
  if rec.status ~= "done" then return false end
  if not rec.entry.openEvent and Ask(ns.ControllerUI, "IsGamepadStyle") == true then return true end
  return rec.open == true or rec.sentTarget ~= nil or rec.pendingClear == true or IsWindowVisible(rec)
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

--- The container of the target last sent for the window `key` (for the Auction House, the list
--  frame Blizzard should be scrolling), or nil.
function StickScroll.GetRegisteredList(key)
  local rec = recordsByKey[key]
  local target = rec and rec.sentTarget
  return target and target.container or nil
end

--- A copy of the target last sent for the window `key` ({ container, scroll, bar, kind }), or nil.
function StickScroll.GetRegisteredTarget(key)
  local rec = recordsByKey[key]
  local target = rec and rec.sentTarget
  if not target then return nil end
  return { container = target.container, scroll = target.scroll, bar = target.bar, kind = target.kind }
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
--- The window's open/close events (each pcall-registered; the close event only once the open event
--  registered, so `open` can't get stuck at false). The open event comes before a load-on-demand
--  window's addon loads, so it is recorded even before setup. An entry without an openEvent
--  registers nothing here (WatchVisibility).
RegisterWindowEvents = function(rec)
  local entry = rec.entry
  if not entry.openEvent then return end
  local opened = pcall(ns.RegisterEvent, entry.openEvent, function()
    StartVisit(rec)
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
