-- Controller Buy confirmation in the Auction House (spec 006): while Blizzard's commodity Buy
-- dialog (AuctionHouseFrame.BuyDialog) is up and the Auction House has controller focus, A (PAD1)
-- presses the dialog's confirm button and B (PAD2) its cancel button, with A/B prompts beside them.
--
-- Rules for this file (the purchase must stay untainted):
--  * Couchcraft never calls the dialog's own methods (buy, cancel, state changes, ...), any
--    Auction House API function, or Click on a Blizzard frame. A purchase happens only through
--    Blizzard's secure click on Blizzard's own button: a PAD1/PAD2 press is bound to a Couchcraft
--    secure click button whose "clickbutton" attribute names that Blizzard button, so the
--    button's own handler runs untainted.
--  * Blizzard frames are only read and post-hooked (HookScript, hooksecurefunc). Nothing is
--    assigned on them. The only Couchcraft frames under the dialog are the two prompts (plain,
--    unprotected frames). The secure buttons follow ControllerUI's rules (UIParent, never
--    anchored, created once).
--  * Override bindings and secure attributes change only out of combat. In combat nothing binds,
--    shows or retargets; PLAYER_REGEN_DISABLED unbinds and PLAYER_REGEN_ENABLED catches up.
--  * The bindings use a private owner frame, separate from TabSwitch's, so neither feature can
--    clear the other's keys. Blizzard's shared controller state (the gamepad frame
--    manager, the binding manager) is never read or written here; focus is read through
--    TabSwitch.IsControllerFocused.
--  * While the dialog is up and the setting is on, the Auction House bumper switching is paused
--    through TabSwitch.SetPaused (a tab change would close the dialog). TabSwitch does the
--    unbinding and rebinding with its own combat rules.
--
-- Settings: CouchcraftDB.ahBuyConfirm = { enabled = <bool> }, read from ns.db at call time and
-- never cached or replaced (the Settings page holds a reference to it).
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
local NAME_A, NAME_B = "CouchcraftAHBuyConfirmA", "CouchcraftAHBuyConfirmB"
local PROMPT_A, PROMPT_B = "CouchcraftAHBuyConfirmAPrompt", "CouchcraftAHBuyConfirmBPrompt"
local PROMPT_GAP = 4
-- Seconds between re-reads of the dialog's buttons while bound: their shown/enabled state can
-- change without a hook firing.
local POLL_INTERVAL = 0.2
-- ChooseTargets key -> the dialog's button field.
local BUTTON_FIELDS = { buyNow = "BuyNowButton", cancel = "CancelButton", okay = "OkayButton" }

local status = nil         -- nil (not tried yet), "done" or "skipped"
local pending = false      -- setup was asked for in combat; PLAYER_REGEN_ENABLED runs it
local combat = false       -- between PLAYER_REGEN_DISABLED and PLAYER_REGEN_ENABLED
local paused = false       -- what this module last told TabSwitch.SetPaused
local bound = false        -- PAD1/PAD2 are bound on bindingOwner
local dialog, buttons      -- the Blizzard dialog and its three buttons (read only)
local clickA, clickB       -- Couchcraft secure click buttons
local promptA, promptB     -- Couchcraft prompts under the dialog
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

local function HidePrompts()
  if promptA then promptA:Hide() end
  if promptB then promptB:Hide() end
end

--- Shows `prompt` beside `target` (re-anchoring only when the target changed), or hides it when
--  there's no target. `refreshLook` re-reads the icon look (a controller change is picked up).
local function UpdatePrompt(prompt, target, point, relativePoint, x, refreshLook)
  if not target then
    prompt:Hide()
    return
  end
  local changed = prompt.anchorTarget ~= target
  if changed then
    prompt:ClearAllPoints()
    prompt:SetPoint(point, target, relativePoint, x, 0)
    prompt.anchorTarget = target
  end
  if changed or refreshLook or not prompt:IsShown() then ControllerUI.SetIconLook(prompt, true) end
  prompt:Show()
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
--  Without GetBindingAction, assume yes: the keys are then only re-set on events.
local function OwnsKeys()
  local getAction = GetBindingAction
  if type(getAction) ~= "function" then return true end
  return getAction(KEY_A, true) == ACTION_A and getAction(KEY_B, true) == ACTION_B
end

--- Points A and B at the current targets, updates the prompts and (re)binds the keys. From the
--  poll, an existing binding is re-set only when another owner has taken a key, so the poll
--  doesn't churn the bindings.
local function Bind(fromPoll)
  local aKey, bKey = AHBuyConfirm.ChooseTargets(ReadButtons())
  local aTarget = aKey and buttons[aKey] or nil
  local bTarget = bKey and buttons[bKey] or nil
  ControllerUI.SetClickTarget(clickA, aTarget)
  ControllerUI.SetClickTarget(clickB, bTarget)
  UpdatePrompt(promptA, aTarget, "RIGHT", "LEFT", -PROMPT_GAP, not fromPoll)
  UpdatePrompt(promptB, bTarget, "LEFT", "RIGHT", PROMPT_GAP, not fromPoll)
  if not (fromPoll and bound and OwnsKeys()) then
    -- Re-set on every event-driven evaluate, and from the poll when a key was taken: other UI can
    -- set the same keys on its own owner while the dialog stays up. Both keys stay bound even
    -- without a target, so a press then does nothing instead of reaching the cursor behind the
    -- dialog.
    ClearOverrideBindings(bindingOwner)
    SetOverrideBindingClick(bindingOwner, true, KEY_A, NAME_A, "LeftButton")
    SetOverrideBindingClick(bindingOwner, true, KEY_B, NAME_B, "LeftButton")
  end
  if not bound then
    sincePoll = 0
    pollFrame:SetScript("OnUpdate", Poll)
  end
  bound = true
end

--- Removes the bindings, clears both targets (so a /click on an unbound button does nothing),
--  hides the prompts and stops the poll.
local function Unbind()
  ClearOverrideBindings(bindingOwner)
  ControllerUI.SetClickTarget(clickA, nil)
  ControllerUI.SetClickTarget(clickB, nil)
  HidePrompts()
  pollFrame:SetScript("OnUpdate", nil)
  bound = false
end

--- The dialog is up (IsVisible: closing the Auction House leaves the child dialog's IsShown true)
--  and the feature is set up and switched on.
local function IsDialogUp()
  return status == "done" and AHBuyConfirm.IsEnabled() and dialog:IsVisible() and true or false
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

local function NewPrompt(name, bindingKey, label)
  local prompt = ControllerUI.NewKeyIcon(name, dialog, bindingKey, label)
  prompt:Hide()
  return prompt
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
  promptA = NewPrompt(PROMPT_A, KEY_A, "A")
  promptB = NewPrompt(PROMPT_B, KEY_B, "B")
  -- Post-hooks only: each just re-evaluates; the originals run first and untouched.
  d:HookScript("OnShow", OnChange)
  d:HookScript("OnHide", OnChange)
  hooksecurefunc(d, "SetState", OnChange)
  return true
end

local function RegisterListeners()
  -- Unverified on Forever; an unknown event must not break the rest of the module.
  pcall(ns.RegisterEvent, "INPUT_DEVICE_INTERFACE_TRANSITION", OnChange)
  local registry = EventRegistry
  if type(registry) == "table" and IsFunction(registry.RegisterCallback) then
    pcall(registry.RegisterCallback, registry, FOCUS_EVENT, OnChange, callbackOwner)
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
    HidePrompts()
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

-- Protected calls are still allowed in this handler: unbind (which also hides the prompts) before
-- lockdown starts. If lockdown has already started, the bindings and prompts stay as they are
-- until PLAYER_REGEN_ENABLED, so a prompt never hides while its key is still live.
ns.RegisterEvent("PLAYER_REGEN_DISABLED", function()
  combat = true
  if InCombatLockdown() then return end
  if bound then Unbind() end
end)

ns.RegisterEvent("PLAYER_REGEN_ENABLED", function()
  combat = false
  if InCombatLockdown() then return end
  if pending then TrySetup() end
  Evaluate()
end)
