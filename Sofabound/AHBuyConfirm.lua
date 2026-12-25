-- Controller Buy confirmation in the Auction House (spec 006): while Blizzard's commodity Buy
-- dialog (AuctionHouseFrame.BuyDialog) is up and the Auction House has controller focus, A (PAD1)
-- presses the dialog's confirm button and B (PAD2) its cancel button. While A/B are bound, their
-- icons show on the buttons, left of the text (spec 036).
--
-- Rules for this file (the purchase must stay untainted):
--  * Sofabound never calls the dialog's own methods (buy, cancel, state changes, ...), any
--    Auction House API function, or Click on a Blizzard frame. A purchase happens only through
--    Blizzard's secure click on Blizzard's own button: a PAD1/PAD2 press is bound to a Sofabound
--    secure click button whose "clickbutton" attribute names that Blizzard button, so the
--    button's own handler runs untainted.
--  * The dialog is only read and post-hooked (HookScript, hooksecurefunc). Its buttons and their
--    text are only read: no setter, script, hook or new field, so Blizzard's text never moves to
--    make room for an icon.
--  * The only Sofabound frames under the dialog are the icons: plain, unprotected, mouse-disabled
--    frames from ControllerUI.NewKeyIcon, children of the buttons and anchored to their text, with
--    no click handling and no Blizzard icon or prompt code. The secure buttons follow ControllerUI's
--    rules (UIParent, never anchored, created once).
--  * Override bindings and secure attributes change only out of combat. In combat nothing binds,
--    shows or retargets; PLAYER_REGEN_DISABLED unbinds and PLAYER_REGEN_ENABLED catches up. The
--    icons show only from Bind and hide in Unbind. While a Sofabound window or an open Press A ring
--    holds the keys, they can show although A/B aren't the dialog's.
--  * The bindings use a private owner frame, separate from TabSwitch's, so neither feature can
--    clear the other's keys. Blizzard's shared controller state (the gamepad frame
--    manager, the binding manager) is never read or written here; focus is read through
--    TabSwitch.IsControllerFocused.
--  * While the dialog is up and the setting is on, the Auction House bumper switching is paused
--    through TabSwitch.SetPaused (a tab change would close the dialog). TabSwitch does the
--    unbinding and rebinding with its own combat rules.
--
-- Settings: SofaboundDB.ahBuyConfirm = { enabled = <bool> }, read from ns.db at call time and
-- never cached or replaced.
local _, ns = ...

local pairs, pcall, type = pairs, pcall, type
local InCombatLockdown = InCombatLockdown
-- Blizzard-side APIs (CreateFrame, hooksecurefunc, C_AddOns, EventRegistry, the binding
-- functions, GetBindingAction) are read at call time, not cached, so a missing one skips quietly
-- and tests can swap them.
local ControllerUI = ns.ControllerUI -- stateless; loaded before this file (TOC order)

local AHBuyConfirm = {}
ns.AHBuyConfirm = AHBuyConfirm

ns.DB_DEFAULTS.ahBuyConfirm = { enabled = true }

local BLIZZARD_ADDON = "Blizzard_AuctionHouseUI"
local AH_FRAME_NAME = "AuctionHouseFrame"
local TABSWITCH_KEY = "AuctionHouse"   -- the Auction House entry in TabSwitchWindows.lua
local PAUSE_SOURCE = "AHBuyConfirm"
local FOCUS_EVENT = "Gamepad.RefreshFrameFocus"
local KEY_A, KEY_B = "PAD1", "PAD2"
local NAME_A, NAME_B = "SofaboundAHBuyConfirmA", "SofaboundAHBuyConfirmB"
-- Seconds between re-reads of the dialog's buttons while bound: their shown/enabled state can
-- change without a hook firing.
local POLL_INTERVAL = 0.2
-- ChooseTargets key -> the dialog's button field.
local BUTTON_FIELDS = { buyNow = "BuyNowButton", cancel = "CancelButton", okay = "OkayButton" }
-- The same keys -> the icon on that button. B presses Okay too, but Okay shows only A.
local ICON_KEYS = { buyNow = KEY_A, cancel = KEY_B, okay = KEY_A }
local ICON_LABELS = { [KEY_A] = "A", [KEY_B] = "B" }

local status = nil         -- nil (not tried yet), "done" or "skipped"
local pending = false      -- setup was asked for in combat; PLAYER_REGEN_ENABLED runs it
local combat = false       -- between ns.OnCombatStart and ns.OnCombatEnd
local paused = false       -- what this module last told TabSwitch.SetPaused
local bound = false        -- between Bind and Unbind
local keysSet = false      -- PAD1/PAD2 are set on bindingOwner; false if a Sofabound window or ring held them
local dialog, buttons      -- the Blizzard dialog and its three buttons (read only)
local clickA, clickB       -- Sofabound secure click buttons
local icons = {}           -- Sofabound's icon on each button, by the same keys; one may be missing
local bindingOwner, pollFrame
local callbackOwner = {}   -- private owner for the EventRegistry callback

local function InCombat()
  return combat or InCombatLockdown()
end

local function IsFunction(value) return type(value) == "function" end

---------------------------------------------------------------------------
-- Settings and status (read at call time)
---------------------------------------------------------------------------
--- The setting. True before SavedVariables are loaded or when the table is missing.
function AHBuyConfirm.IsEnabled()
  local db = ns.db
  local settings = type(db) == "table" and db.ahBuyConfirm
  if type(settings) ~= "table" then return true end
  return settings.enabled ~= false
end

--- nil (not tried yet), "done" or "skipped".
function AHBuyConfirm.GetStatus()
  return status
end

---------------------------------------------------------------------------
-- Target choice (pure)
---------------------------------------------------------------------------
local function Usable(state)
  return type(state) == "table" and state.shown == true and state.enabled == true
end

--- `s` = { buyNow = { shown, enabled }, cancel = {...}, okay = {...} } (named boolean fields).
--  Returns aKey, bKey, each "buyNow", "cancel", "okay" or nil. A button counts only when it's
--  shown and enabled. A: buyNow, else okay. B: cancel, else okay.
function AHBuyConfirm.ChooseTargets(s)
  if type(s) ~= "table" then return nil, nil end
  local okay = Usable(s.okay) and "okay" or nil
  local aKey = Usable(s.buyNow) and "buyNow" or okay
  local bKey = Usable(s.cancel) and "cancel" or okay
  return aKey, bKey
end

--- Which buttons show their icon, from the same `s` as ChooseTargets. Returns three booleans: buyNow,
--  cancel, okay. While Okay is shown, only its icon can show. A disabled button has no icon.
function AHBuyConfirm.ChooseIcons(s)
  if type(s) ~= "table" then return false, false, false end
  if type(s.okay) == "table" and s.okay.shown == true then return false, false, Usable(s.okay) end
  return Usable(s.buyNow), Usable(s.cancel), false
end

-- Reused by ReadButtons, so the poll doesn't allocate (ChooseTargets only reads it).
local buttonState = {
  buyNow = { shown = false, enabled = false },
  cancel = { shown = false, enabled = false },
  okay = { shown = false, enabled = false },
}

--- The three buttons' shown/enabled state as plain booleans (in the reused buttonState table).
local function ReadButtons()
  for key, button in pairs(buttons) do
    local state = buttonState[key]
    state.shown = button:IsShown() and true or false
    state.enabled = button:IsEnabled() and true or false
  end
  return buttonState
end

---------------------------------------------------------------------------
-- Binding (out of combat only)
---------------------------------------------------------------------------
local Evaluate -- forward declaration (the poll and the hooks call it)

--- Touches the icon only when its shown state changed, or to refresh the look of a shown one.
local function DrawIcon(icon, shown, refreshLook)
  if not icon then return end
  local changed = icon.wanted ~= shown
  if shown and (changed or refreshLook) then ControllerUI.SetIconLook(icon, true) end
  if changed then
    icon.wanted = shown
    icon:SetShown(shown)
  end
end

--- Shows the icons for `state` (nil hides them all). Event-driven updates pass `refreshLook`, so a
--  controller change is picked up; the poll doesn't.
local function UpdateIcons(state, refreshLook)
  local buyNow, cancel, okay = AHBuyConfirm.ChooseIcons(state)
  DrawIcon(icons.buyNow, buyNow, refreshLook)
  DrawIcon(icons.cancel, cancel, refreshLook)
  DrawIcon(icons.okay, okay, refreshLook)
end

local sincePoll = 0
local function Poll(_, elapsed)
  sincePoll = sincePoll + (type(elapsed) == "number" and elapsed or 0)
  if sincePoll < POLL_INTERVAL then return end
  sincePoll = 0
  Evaluate(true)
end

local ACTION_A = "CLICK " .. NAME_A .. ":LeftButton"
local ACTION_B = "CLICK " .. NAME_B .. ":LeftButton"

--- Whether PAD1/PAD2 still run our buttons. Other UI (smart navigation, popups, Blizzard's binding
--  manager) sets the same keys at the same priority on its own owners, and the last one set wins.
--  Without GetBindingAction, assume yes: once set, the keys are then only re-set on events.
local function OwnsKeys()
  local getAction = GetBindingAction
  if type(getAction) ~= "function" then return true end
  return getAction(KEY_A, true) == ACTION_A and getAction(KEY_B, true) == ACTION_B
end

--- Whether one of Sofabound's own windows holds the keys (open and focused, or placing). A missing module
--  counts as no, a read that raises as yes (the keys are then left alone).
local function WindowHoldsKeys(module)
  if type(module) ~= "table" or not IsFunction(module.HoldsKeys) then return false end
  local ok, holds = pcall(module.HoldsKeys)
  return not ok or holds == true
end

--- Whether an open Press A ring has the keys (spec 043). Missing and raising count as for a window.
local function RingHoldsKeys()
  if type(ns.Ring) ~= "table" or not IsFunction(ns.Ring.IsPressOpen) then return false end
  local ok, open = pcall(ns.Ring.IsPressOpen)
  return not ok or open == true
end

--- Points A and B at the current targets, updates the icons and (re)binds the keys, unless a Sofabound
--  window or ring holds them. From the poll, keys already set are re-set only when another owner has taken
--  one, so the poll doesn't churn the bindings.
local function Bind(fromPoll)
  local state = ReadButtons()
  local aKey, bKey = AHBuyConfirm.ChooseTargets(state)
  local aTarget = aKey and buttons[aKey] or nil
  local bTarget = bKey and buttons[bKey] or nil
  ControllerUI.SetClickTarget(clickA, aTarget)
  ControllerUI.SetClickTarget(clickB, bTarget)
  UpdateIcons(state, not fromPoll)
  -- Never take PAD1/PAD2 from a Sofabound window or ring over the dialog: A there would buy. The poll
  -- takes them once it closes or loses focus.
  local held = WindowHoldsKeys(ns.RingEditor) or WindowHoldsKeys(ns.SettingsWindow)
    or WindowHoldsKeys(ns.WhatsNew) or RingHoldsKeys()
  if not (held or (fromPoll and keysSet and OwnsKeys())) then
    -- Other UI can set the same keys on its own owner while the dialog stays up. Both keys stay bound
    -- even without a target, so a press then does nothing instead of reaching the cursor behind the
    -- dialog.
    ClearOverrideBindings(bindingOwner)
    SetOverrideBindingClick(bindingOwner, true, KEY_A, NAME_A, "LeftButton")
    SetOverrideBindingClick(bindingOwner, true, KEY_B, NAME_B, "LeftButton")
    keysSet = true
  end
  if not bound then
    sincePoll = 0
    pollFrame:SetScript("OnUpdate", Poll)
  end
  bound = true
end

--- Removes the bindings, clears both targets (so a /click on an unbound button does nothing),
--  hides the icons and stops the poll.
local function Unbind()
  ClearOverrideBindings(bindingOwner)
  keysSet = false
  ControllerUI.SetClickTarget(clickA, nil)
  ControllerUI.SetClickTarget(clickB, nil)
  UpdateIcons(nil)
  pollFrame:SetScript("OnUpdate", nil)
  bound = false
end

--- The dialog is up (IsVisible: closing the Auction House leaves the child dialog's IsShown true)
--  and the feature is set up and switched on.
local function IsDialogUp()
  return status == "done" and AHBuyConfirm.IsEnabled() and dialog:IsVisible() and true or false
end

--- Read only, for other modules (spec 021's stick scrolling): true when the module is set up and
--  Blizzard's Buy dialog is visible, whatever this module's own setting says. False before setup,
--  after a skipped setup, or when the read fails. Changes nothing.
function AHBuyConfirm.IsDialogVisible()
  if status ~= "done" or type(dialog) ~= "table" then return false end
  local ok, visible = pcall(dialog.IsVisible, dialog)
  return ok and visible == true
end

--- The only function that binds. Tells TabSwitch about a pause change (also in combat, where
--  TabSwitch only records it), then, out of combat, binds while the dialog is up and the Auction
--  House has controller focus, and unbinds otherwise.
Evaluate = function(fromPoll)
  local up = IsDialogUp()
  if up ~= paused then
    paused = up
    ns.TabSwitch.SetPaused(TABSWITCH_KEY, PAUSE_SOURCE, up)
  end
  if InCombat() then return end
  if up and ns.TabSwitch.IsControllerFocused(TABSWITCH_KEY) then
    Bind(fromPoll)
  elseif bound then
    Unbind()
  end
end

local function OnChange()
  Evaluate()
end

--- Called after the setting changed (the value is already saved). Out of combat it applies at
--  once; in combat it does nothing and PLAYER_REGEN_ENABLED catches up. Safe before setup.
function AHBuyConfirm.SettingsChanged()
  if InCombat() then return end
  Evaluate()
end

---------------------------------------------------------------------------
-- Setup (once, out of combat)
---------------------------------------------------------------------------
local function IsButton(button)
  return type(button) == "table" and IsFunction(button.Click) and IsFunction(button.IsShown)
    and IsFunction(button.IsEnabled) and IsFunction(button.GetObjectType)
end

--- Everything Blizzard-side the module needs, checked before anything is created or hooked.
--  Returns the dialog and its buttons, or nil when something is missing.
local function Resolve()
  if not (IsFunction(SetOverrideBindingClick) and IsFunction(ClearOverrideBindings)
    and IsFunction(hooksecurefunc) and IsFunction(CreateFrame)) then
    return nil
  end
  local ah = _G[AH_FRAME_NAME]
  if type(ah) ~= "table" then return nil end
  local d = ah.BuyDialog
  if type(d) ~= "table" or not (IsFunction(d.HookScript) and IsFunction(d.IsVisible) and IsFunction(d.SetState)) then
    return nil
  end
  local found = {}
  for key, field in pairs(BUTTON_FIELDS) do
    local button = d[field]
    if not IsButton(button) then return nil end
    found[key] = button
  end
  return d, found
end

--- The icon on a Blizzard button, hidden. May raise. The button and its text are only read.
local function NewIcon(button, key)
  local text = button:GetFontString()
  if type(text) ~= "table" then return nil end
  local icon = ControllerUI.NewKeyIcon(nil, button, key, ICON_LABELS[key], ControllerUI.BUTTON_ICON_SIZE, true)
  icon.wanted = false
  icon:Hide()
  icon:SetPoint("RIGHT", text, "LEFT", -ControllerUI.BUTTON_ICON_GAP, 0)
  return icon
end

--- A and B work without the icons, so one that can't be made is only left out.
local function NewIcons()
  for name, button in pairs(buttons) do
    local ok, icon = pcall(NewIcon, button, ICON_KEYS[name])
    icons[name] = ok and icon or nil
  end
end

--- Returns true when set up, false when something Blizzard-side is missing. May raise; the
--  caller treats that as missing too. Frames are created before any hook is installed.
local function SetUp()
  local d, found = Resolve()
  if not d then return false end
  dialog, buttons = d, found
  bindingOwner = CreateFrame("Frame")
  pollFrame = CreateFrame("Frame")
  clickA = ControllerUI.NewSecureClickButton(NAME_A, OnChange)
  clickB = ControllerUI.NewSecureClickButton(NAME_B, OnChange)
  NewIcons()
  -- Post-hooks only: each just re-evaluates; the originals run first and untouched.
  d:HookScript("OnShow", OnChange)
  d:HookScript("OnHide", OnChange)
  hooksecurefunc(d, "SetState", OnChange)
  return true
end

local function RegisterListeners()
  -- Unverified on Forever; an unknown event must not break the rest of the module.
  pcall(ns.RegisterEvent, "INPUT_DEVICE_INTERFACE_TRANSITION", OnChange)
  -- The module's only EventRegistry use: the focus change callback, on a private owner.
  local registry = EventRegistry
  local register = type(registry) == "table" and registry.RegisterCallback
  if IsFunction(register) then
    pcall(register, registry, FOCUS_EVENT, OnChange, callbackOwner)
  end
end

local function TrySetup()
  if status then return end
  if InCombat() then
    pending = true
    return
  end
  pending = false
  local ok, result = pcall(SetUp)
  if not (ok and result) then
    status = "skipped"
    dialog, buttons = nil, nil
    return
  end
  status = "done"
  RegisterListeners()
  Evaluate()
end

local function IsAddOnLoaded(name)
  local api = C_AddOns
  if type(api) ~= "table" or not IsFunction(api.IsAddOnLoaded) then return false end
  return api.IsAddOnLoaded(name) and true or false
end

---------------------------------------------------------------------------
-- Events
---------------------------------------------------------------------------
ns.OnInitialize(function()
  if status == nil and IsAddOnLoaded(BLIZZARD_ADDON) then TrySetup() end
end)

ns.RegisterEvent("ADDON_LOADED", function(name)
  if name == BLIZZARD_ADDON and status == nil then TrySetup() end
end)

-- Protected calls are still allowed in this handler: unbind (which also hides the icons) before
-- lockdown starts. If lockdown has already started, the bindings and the icons stay as they are
-- until PLAYER_REGEN_ENABLED, so the icons never hide while their keys are still live.
ns.OnCombatStart(function()
  combat = true
  if InCombatLockdown() then return end
  if bound then Unbind() end
end)

ns.OnCombatEnd(function()
  combat = false
  if InCombatLockdown() then return end
  if pending then TrySetup() end
  Evaluate()
end)
