-- Joins Sofabound's windows to Blizzard's LT/RT switching and parks Blizzard's while a ring is placed (spec 038, F2).
-- The only file that may call the frame controls manager, and only its four SecureHelper-wrapped calls, out of combat.
-- Never its other methods, and never write a field on it or on a Blizzard frame: that would taint it.
local _, ns = ...

local type, pairs, ipairs, pcall, tremove = type, pairs, ipairs, pcall, table.remove
local InCombatLockdown = InCombatLockdown
-- GamepadMode, EventRegistry, C_RestrictedActions, Enum, C_Timer and UIParent are read at call time.

local WindowFocus = {}
ns.WindowFocus = WindowFocus

local FOCUS_EVENT = "Gamepad.RefreshFrameFocus"
local RETRY = 0.2 -- seconds; the restriction can outlast lockdown

-- window -> { onChange, open, joined, stale, tracked, focused, ignored }:
--  * open: between Join and Leave. joined: in the manager's list. stale: it left while the calls were refused.
--  * tracked: it had the manager's focus since joining. Until then it counts as focused.
--  * focused: what onChange was last told. ignored: marked for smart navigation.
local entries = {}
local callbackOwner = {} -- private owner for the EventRegistry callback
local listening = false
-- Blizzard's windows taken off the list, in the order they go back: the first had focus. waiting: Unpark was refused.
local parked

--- Whether the Combat addon restriction is on, which isn't the same as lockdown. False when it's missing, nil when
-- it can't be read.
local function CombatRestriction()
  local api, types = C_RestrictedActions, type(Enum) == "table" and Enum.AddOnRestrictionType
  local combat = type(types) == "table" and types.Combat
  if type(api) ~= "table" or type(api.IsAddOnRestrictionActive) ~= "function" or not combat then return false end
  local ok, active = pcall(api.IsAddOnRestrictionActive, combat)
  if not ok then return nil end
  return active and true or false
end

--- Whether Blizzard would refuse the calls, which shows "Interface action failed". Unreadable counts as refused.
local function Locked()
  return InCombatLockdown() or CombatRestriction() ~= false
end
WindowFocus.Locked = Locked

--- Whether a Sofabound window must stay closed: in lockdown, or while the Combat restriction is on. Joining makes
-- Blizzard hook the window's OnHide for good, and closing it then would show "Interface action failed". Unreadable
-- doesn't count: it would keep the windows closed for good.
function WindowFocus.InCombat()
  return InCombatLockdown() or CombatRestriction() == true
end

local function Manager()
  local manager = type(GamepadMode) == "table" and GamepadMode.FrameControlsManager
  return type(manager) == "table" and manager or nil
end

local function CanJoin()
  local manager = Manager()
  return manager ~= nil and type(manager.HandlePopupShown) == "function" and type(manager.HandlePopupHide) == "function"
    and type(manager.GetActiveFrame) == "function" and ns.ControllerUI.IsGamepadStyle()
end

--- Whether Blizzard's switching has focus on any window. Its LT/RT then switch windows, not the action bar.
function WindowFocus.IsUIFocused()
  local manager = Manager()
  return manager ~= nil and manager.isUIFocused == true and ns.ControllerUI.IsGamepadStyle()
end

local function ManagerFocuses(window)
  local manager = Manager()
  return manager ~= nil and manager.isUIFocused == true and manager:GetActiveFrame() == window
end
WindowFocus.ManagerFocuses = ManagerFocuses

--- Whether `window` may hold the controller keys and show its focus looks. Read live. True for a window that isn't
-- in the switching: Gamepad UI off, the calls missing or refused, or never focused by the manager.
function WindowFocus.HasFocus(window)
  local entry = entries[window]
  if not (entry and entry.tracked and ns.ControllerUI.IsGamepadStyle()) then return true end
  return ManagerFocuses(window)
end

--- Tells the window when its focus changed. The event also comes for every other window.
local function Check(window, entry)
  if not entry.open then return end
  if not entry.tracked then
    if not (entry.joined and ManagerFocuses(window)) then return end
    entry.tracked = true
    return entry.onChange(true) -- it kept its keys, but Blizzard's navigation has just set A and B over them
  end
  local focused = WindowFocus.HasFocus(window)
  if focused == entry.focused then return end
  entry.focused = focused
  entry.onChange(focused)
end

-- A parked window that Blizzard lists again is Blizzard's to manage: its later close must count.
local function ForgetListed()
  local manager = Manager()
  if not (parked and manager and type(manager.shownFrames) == "table") then return end
  for _, frame in ipairs(manager.shownFrames) do
    for i = #parked, 1, -1 do
      if parked[i] == frame then tremove(parked, i) end
    end
  end
end

local function CheckAll()
  ForgetListed()
  for window, entry in pairs(entries) do Check(window, entry) end
end

local function Listen()
  if listening then return true end
  local registry = EventRegistry
  if type(registry) ~= "table" or type(registry.RegisterCallback) ~= "function" then return false end
  listening = pcall(registry.RegisterCallback, registry, FOCUS_EVENT, CheckAll, callbackOwner)
  return listening
end

--- Marked, Blizzard's navigation has nothing to select on the window, so its yellow arrow stays hidden.
local function MarkIgnored(window)
  return (pcall(SmartNavigation_MarkFrameIgnored, window))
end

local function Remove(window, entry)
  entry.joined, entry.stale = false, false -- first: the call below can run CheckAll
  local manager = Manager()
  if manager then pcall(manager.HandlePopupHide, manager, window) end
end

local function Add(window, entry)
  if entry.stale then Remove(window, entry) end -- the manager ignores a window already in its list
  if entry.joined or not (CanJoin() and Listen()) then return end
  entry.ignored = entry.ignored or MarkIgnored(window)
  if not entry.ignored then return end
  local manager = Manager()
  pcall(manager.HandlePopupShown, manager, window)
  entry.joined = true -- after the call: its events must not reach the window half joined
  entry.tracked = ManagerFocuses(window)
end

-- nil when it can't be read: a forbidden frame.
local function ReadShown(frame)
  local ok, shown = pcall(function()
    if frame:IsForbidden() then return nil end
    return frame:IsShown() and true or false
  end)
  if not ok then return nil end
  return shown
end

-- Whether a parked window is still open: it and every parent say so. Not IsVisible, which Alt-Z turns off by hiding
-- UIParent. Never an edit box: Blizzard lists one only while it's typed in.
local function CanGoBack(frame)
  local ok, open = pcall(function()
    if not ReadShown(frame) or frame:IsObjectType("EditBox") then return false end
    local parent = frame:GetParent()
    while parent and parent ~= UIParent do
      if not ReadShown(parent) then return false end
      parent = parent:GetParent()
    end
    return true
  end)
  return ok and open
end

local function CanPark()
  local manager = Manager()
  return manager ~= nil and type(manager.FrameShown) == "function" and type(manager.FrameHidden) == "function"
    and type(manager.GetActiveFrame) == "function" and type(manager.shownFrames) == "table"
    and type(manager.isPopupFrame) == "table" and ns.ControllerUI.IsGamepadStyle()
end

--- Whether a shown pop-up that isn't Sofabound's is in the switching, with or without focus. Parking the windows
-- would give it the focus. One that can't be read counts.
function WindowFocus.HasPopup()
  if not CanPark() then return false end
  local manager = Manager()
  for _, frame in ipairs(manager.shownFrames) do
    if manager.isPopupFrame[frame] and not entries[frame] and ReadShown(frame) ~= false then return true end
  end
  return false
end

-- The window with focus, else any that's left, or nil. Never a pop-up: Blizzard needs a visible one in the list, and
-- losing focus can dismiss it.
local function NextToPark(tried)
  local manager = Manager()
  local focused, other = manager.isUIFocused == true and manager:GetActiveFrame() or nil, nil
  for _, frame in ipairs(manager.shownFrames) do
    if not tried[frame] and not manager.isPopupFrame[frame] and ReadShown(frame) ~= nil then
      if frame == focused then return frame end
      other = other or frame
    end
  end
  return other
end

local function PutBack()
  local frames, manager = parked, Manager()
  parked = nil -- first: the calls below can run other code
  if not (manager and ns.ControllerUI.IsGamepadStyle()) then return end
  for _, frame in ipairs(frames) do
    if CanGoBack(frame) then pcall(manager.FrameShown, manager, frame, false, not WindowFocus.IsUIFocused()) end
  end
end

--- Takes every window but pop-ups off the switching, until Unpark. Always the focused one next: the others may show an
-- LT or RT icon, which Blizzard never hides on a window off the list. Does nothing when Blizzard would refuse it.
function WindowFocus.Park()
  if Locked() then return end
  if parked then PutBack() end
  if not (CanPark() and Listen()) then return end
  local manager, tried, run = Manager(), {}, {}
  parked = run
  local frame = NextToPark(tried)
  while frame and parked == run do -- other code can end it during a call
    tried[frame] = true -- once each, also when the call fails
    run[#run + 1] = frame
    pcall(manager.FrameHidden, manager, frame)
    frame = NextToPark(tried)
  end
end

--- Registers a window, once. `onChange(focused)` runs when it gains or loses focus while joined, never from Join
-- or Leave.
function WindowFocus.Register(window, onChange)
  entries[window] = { onChange = onChange }
end

--- Joins the switching and takes focus. Call first in OnShow, then bind the keys: Blizzard's navigation sets A and
-- B during this call. When it can't join, the window counts as focused.
function WindowFocus.Join(window)
  local entry = entries[window]
  entry.open, entry.tracked, entry.focused = true, false, true
  if Locked() then return end
  if parked and parked.waiting then PutBack() end -- first, so this window ends up with the focus
  Add(window, entry)
end

local function FinishLeaving()
  if InCombatLockdown() then return end -- PLAYER_REGEN_ENABLED comes again
  local locked, waiting = Locked(), false
  if parked and parked.waiting then
    if locked then waiting = true else PutBack() end
  end
  for window, entry in pairs(entries) do
    if entry.stale and locked then
      waiting = true
    elseif entry.stale and entry.open then -- shown again meanwhile
      Add(window, entry)
      entry.onChange(WindowFocus.HasFocus(window))
    elseif entry.stale then
      Remove(window, entry)
    end
  end
  if waiting then C_Timer.After(RETRY, FinishLeaving) end
end

--- Leaves the switching, which gives focus back to the window it came from. Call in OnHide, after freeing the keys.
-- While the calls are refused, it leaves after combat.
function WindowFocus.Leave(window)
  local entry = entries[window]
  entry.open, entry.tracked = false, false
  if not entry.joined then return end
  if not Locked() then return Remove(window, entry) end
  entry.stale = true
  if not InCombatLockdown() then C_Timer.After(RETRY, FinishLeaving) end
end

--- Puts the parked windows that are still open back. One takes focus if no window has it. While the calls are
-- refused, it waits until after combat.
function WindowFocus.Unpark()
  if not parked then return end
  if not Locked() then return PutBack() end
  parked.waiting = true
  if not InCombatLockdown() then C_Timer.After(RETRY, FinishLeaving) end
end

ns.RegisterEvent("PLAYER_REGEN_ENABLED", FinishLeaving)
-- The manager drops every window without its event when the client leaves the gamepad style. Unverified on Forever:
-- an unknown event must not break the rest of the file.
pcall(ns.RegisterEvent, "INPUT_DEVICE_INTERFACE_TRANSITION", function()
  if ns.ControllerUI.IsGamepadStyle() then return end
  parked = nil
  for window, entry in pairs(entries) do
    Check(window, entry)
    entry.joined, entry.stale, entry.tracked = false, false, false
  end
end)
