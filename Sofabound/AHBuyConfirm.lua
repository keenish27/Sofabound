-- Controller Buy confirmation in the Auction House (spec 006): while Blizzard's commodity Buy
-- dialog (AuctionHouseFrame.BuyDialog) is up and the Auction House has controller focus, A (PAD1)
-- presses the dialog's confirm button and B (PAD2) its cancel button. While A/B are bound, a footer
-- below the dialog shows what they do (spec 007), e.g. "(A) Buy Now  (B) Cancel".
--
-- Rules for this file (the purchase must stay untainted):
--  * Sofabound never calls the dialog's own methods (buy, cancel, state changes, ...), any
--    Auction House API function, or Click on a Blizzard frame. A purchase happens only through
--    Blizzard's secure click on Blizzard's own button: a PAD1/PAD2 press is bound to a Sofabound
--    secure click button whose "clickbutton" attribute names that Blizzard button, so the
--    button's own handler runs untainted.
--  * Blizzard frames are only read and post-hooked (HookScript, hooksecurefunc). Nothing is
--    assigned on them. The only Sofabound frame under the dialog is the footer: a plain,
--    unprotected, mouse-disabled frame from ControllerUI.NewFooter, with no click handling and no
--    Blizzard footer or prompt code. Its labels are read from the buttons' text (read only). The
--    secure buttons follow ControllerUI's rules (UIParent, never anchored, created once).
--  * Override bindings and secure attributes change only out of combat. In combat nothing binds,
--    shows or retargets; PLAYER_REGEN_DISABLED unbinds and PLAYER_REGEN_ENABLED catches up. The
--    footer shows only from Bind and hides in Unbind, so it's up exactly while A/B are bound.
--  * The bindings use a private owner frame, separate from TabSwitch's, so neither feature can
--    clear the other's keys. Blizzard's shared controller state (the gamepad frame
--    manager, the binding manager) is never read or written here; focus is read through
--    TabSwitch.IsControllerFocused.
--  * While the dialog is up and the setting is on, the Auction House bumper switching is paused
--    through TabSwitch.SetPaused (a tab change would close the dialog). TabSwitch does the
--    unbinding and rebinding with its own combat rules.
--
-- Settings: SofaboundDB.ahBuyConfirm = { enabled = <bool> }, read from ns.db at call time and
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
local NAME_A, NAME_B = "SofaboundAHBuyConfirmA", "SofaboundAHBuyConfirmB"
local FOOTER_NAME = "SofaboundAHBuyConfirmFooter"
local FOOTER_KEYS = { { bindingKey = KEY_A, fallbackText = "A" }, { bindingKey = KEY_B, fallbackText = "B" } }
-- The footer's TOPLEFT offset from the dialog's BOTTOMLEFT. Start values; tuned in game.
local FOOTER_X, FOOTER_Y = 0, 0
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
local clickA, clickB       -- Sofabound secure click buttons
local footer               -- Sofabound footer under the dialog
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

local function Shown(state)
  return type(state) == "table" and state.shown == true
end

local function Enabled(state)
  return state.enabled == true
end

-- Reused by ChooseFooter, so the poll doesn't allocate. Callers must read them before the next call.
local footerA = { button = nil, enabled = false }
local footerB = { button = nil, enabled = false }

local function FooterResult(result, button, state)
  result.button, result.enabled = button, Enabled(state)
  return result
end

--- What the footer shows, from the same `s` as ChooseTargets. Returns a, b: each nil (no prompt)
--  or { button = "buyNow" | "cancel" | "okay", enabled = <bool> }. A: okay when Okay is shown,
--  else buyNow when Buy Now is shown. B: cancel when Cancel is shown and Okay isn't.
--  The two result tables are reused across calls (the poll calls this every 0.2 s).
function AHBuyConfirm.ChooseFooter(s)
  if type(s) ~= "table" then return nil, nil end
  local a, b
  local okayShown = Shown(s.okay)
  if okayShown then
    a = FooterResult(footerA, "okay", s.okay)
  elseif Shown(s.buyNow) then
    a = FooterResult(footerA, "buyNow", s.buyNow)
  end
  if Shown(s.cancel) and not okayShown then
    b = FooterResult(footerB, "cancel", s.cancel)
  end
  return a, b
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

local function HideFooter()
  if footer then ControllerUI.HideFooter(footer) end
end

--- A plain, non-empty, non-secret string, else false. The secret check comes first: a secret
--  can't be compared.
local function IsUsableText(text)
  local isSecret = issecretvalue
  if IsFunction(isSecret) and isSecret(text) then return false end
  return type(text) == "string" and text ~= ""
end

--- Blizzard's global for the button's XML text (read at call time).
local function GlobalLabel(key)
  if key == "buyNow" then return AUCTION_HOUSE_DIALOG_BUY_NOW end
  if key == "cancel" then return CANCEL end
  return OKAY
end

--- The label for `key`'s button: its own text, else Blizzard's global for it, else nil (icon only).
local function LabelFor(key)
  local button = buttons[key]
  if IsFunction(button.GetText) then
    local ok, text = pcall(button.GetText, button)
    if ok and IsUsableText(text) then return text end
  end
  local text = GlobalLabel(key)
  if IsUsableText(text) then return text end
  return nil
end

-- Reused by UpdateFooter, so the poll doesn't allocate.
local itemA, itemB = { label = nil, enabled = false }, { label = nil, enabled = false }
local footerItems = {}

local function FooterItem(item, choice)
  if not choice then return nil end
  item.label, item.enabled = LabelFor(choice.button), choice.enabled
  return item
end

--- Draws the footer for `state`. ControllerUI skips it when nothing changed and `refreshLook` is
--  falsy (the poll); event-driven updates redraw, so a controller change is picked up.
local function UpdateFooter(state, refreshLook)
  local a, b = AHBuyConfirm.ChooseFooter(state)
  footerItems[1] = FooterItem(itemA, a)
  footerItems[2] = FooterItem(itemB, b)
  ControllerUI.SetFooterPrompts(footer, footerItems, refreshLook)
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

--- Points A and B at the current targets, updates the footer and (re)binds the keys. From the
--  poll, an existing binding is re-set only when another owner has taken a key, so the poll
--  doesn't churn the bindings.
local function Bind(fromPoll)
  local state = ReadButtons()
  local aKey, bKey = AHBuyConfirm.ChooseTargets(state)
  local aTarget = aKey and buttons[aKey] or nil
  local bTarget = bKey and buttons[bKey] or nil
  ControllerUI.SetClickTarget(clickA, aTarget)
  ControllerUI.SetClickTarget(clickB, bTarget)
  UpdateFooter(state, not fromPoll)
  -- The poll doesn't re-take PAD1/PAD2 while Sofabound's ring editor is up over the dialog (spec 011),
  -- so the two polls don't trade the keys every 0.2 s.
  local editor = ns.RingEditor
  local editorUp = fromPoll and type(editor) == "table" and IsFunction(editor.IsShown) and editor.IsShown() == true
  if not (fromPoll and bound and (editorUp or OwnsKeys())) then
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
--  hides the footer and stops the poll.
local function Unbind()
  ClearOverrideBindings(bindingOwner)
  ControllerUI.SetClickTarget(clickA, nil)
  ControllerUI.SetClickTarget(clickB, nil)
  HideFooter()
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

local function NewFooter()
  local f = ControllerUI.NewFooter(FOOTER_NAME, dialog, FOOTER_KEYS)
  f:ClearAllPoints()
  f:SetPoint("TOPLEFT", dialog, "BOTTOMLEFT", FOOTER_X, FOOTER_Y)
  return f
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
  footer = NewFooter()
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
    HideFooter()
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

-- Protected calls are still allowed in this handler: unbind (which also hides the footer) before
-- lockdown starts. If lockdown has already started, the bindings and the footer stay as they are
-- until PLAYER_REGEN_ENABLED, so the footer never hides while its keys are still live.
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
