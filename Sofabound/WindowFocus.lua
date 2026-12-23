-- Joins Sofabound's windows to Blizzard's LT/RT window switching (spec 038, "Focus with other windows"). The only
-- file that may call the frame controls manager: HandlePopupShown and HandlePopupHide, which SecureHelper runs
-- securely out of combat. Never its other methods, and never write a field it reads unguarded: that would taint it.
local _, ns = ...

local type, pairs, pcall = type, pairs, pcall
local InCombatLockdown = InCombatLockdown
-- GamepadMode, EventRegistry, C_RestrictedActions, Enum and C_Timer are read at call time.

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

local function ManagerFocuses(window)
  local manager = Manager()
  return manager ~= nil and manager.isUIFocused == true and manager:GetActiveFrame() == window
end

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

local function CheckAll()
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
  if not Locked() then Add(window, entry) end
end

local function FinishLeaving()
  if InCombatLockdown() then return end -- PLAYER_REGEN_ENABLED comes again
  local locked, waiting = Locked(), false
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

ns.RegisterEvent("PLAYER_REGEN_ENABLED", FinishLeaving)
-- The manager drops every window without its event when the client leaves the gamepad style. Unverified on Forever:
-- an unknown event must not break the rest of the file.
pcall(ns.RegisterEvent, "INPUT_DEVICE_INTERFACE_TRANSITION", function()
  if ns.ControllerUI.IsGamepadStyle() then return end
  for window, entry in pairs(entries) do
    Check(window, entry)
    entry.joined, entry.stale, entry.tracked = false, false, false
  end
end)
