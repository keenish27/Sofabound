-- Auction House X shortcuts (spec 034): tap X for the quantity box, hold it to press Blizzard's own button.
-- Never write into Blizzard's AH panels (docs/client-facts.md, "Auction house"): read, post-hook, move the
-- cursor (only out of combat with the Combat restriction off) and arm SofaboundAHX's secure click.
local _, ns = ...

local format, ipairs, pcall, rawequal, type = string.format, ipairs, pcall, rawequal, type
local InCombatLockdown = InCombatLockdown
-- Blizzard-side APIs are read at call time, not cached, so a missing one skips quietly and tests can swap them.

local AHXShortcuts = {}
ns.AHXShortcuts = AHXShortcuts

ns.DB_DEFAULTS.ahXShortcuts = { enabled = true }

-- The old AH number picker's saved setting does something else: drop it, whatever its type.
ns.OnBeforeMerge(function(db)
  db.ahQuantityPicker = nil
end)

local AH_FRAME_NAME = "AuctionHouseFrame"
local BLIZZARD_ADDON = "Blizzard_AuctionHouseUI"
local TABSWITCH_KEY = "AuctionHouse" -- the Auction House entry in TabSwitchWindows.lua
local FOCUS_EVENT = "Gamepad.RefreshFrameFocus"
local X_KEY, BUTTON_NAME = "PAD3", "SofaboundAHX"
local X_ACTION = "CLICK " .. BUTTON_NAME .. ":LeftButton"
-- Shown by Blizzard's gear buyout and not in its AH popup list (Blizzard_AuctionHouseFrame.lua:59, 131-137).
local UNIQUE_POPUP = "PURCHASE_AUCTION_UNIQUE"
local SECURE_TEMPLATE = "SecureActionButtonTemplate"
local NAV_IGNORED_TEMPLATE = "SmartNavigationIgnoredTemplate"
local TAP_TIME = 0.5
local POLL_INTERVAL = 0.2
local FOOTER_NAME = "SofaboundAHXFooter"
local FOOTER_KEYS = {
  { bindingKey = X_KEY, fallbackText = "X" },
  { bindingKey = X_KEY, fallbackText = "X", hold = true },
}
local HOLD_PROMPT = 2
-- The footer's TOPRIGHT offset from the AH window's BOTTOMRIGHT. Start values; tuned in game.
local FOOTER_X, FOOTER_Y = 0, 0

local combat = false   -- between PLAYER_REGEN_DISABLED and PLAYER_REGEN_ENABLED
local status = nil     -- setup: nil (not tried yet), "done" or "skipped"
local pending = false  -- setup was asked for in combat; PLAYER_REGEN_ENABLED runs it
local bound = false    -- X is meant to be bound on bindingOwner
local dirty = false    -- something changed: evaluate on the next frame
local running = false  -- the OnUpdate is set
local sincePoll = 0
-- The X press we saw go down: { panel, start = <GetTime()>, button, subject, canHold, armed }. canHold: it may
-- still become a hold; armed: SofaboundAHX's click was ever armed for it (it's then never a tap).
local press = nil
local auctionHouse, buyDialog -- Blizzard's frames (read only)
local panels = {}      -- { frame, readButton, input, sell, gear } per usable panel
local bindingOwner, updateFrame, xButton
local footer = nil          -- SofaboundAHXFooter, nil when it couldn't be made (X still works)
local livePanel = nil       -- the panel X was bound for at the last Evaluate
local progressShown = false -- the hold prompt was given a progress that hasn't been set back to nil
local callbackOwner = {} -- private owner for the EventRegistry callback

local function InCombat()
  return combat or InCombatLockdown()
end

local function IsFunction(value) return type(value) == "function" end

local function HasMethods(object, a, b)
  return type(object) == "table" and IsFunction(object[a]) and (b == nil or IsFunction(object[b]))
end

---------------------------------------------------------------------------
-- Settings (read at call time)
---------------------------------------------------------------------------
--- The setting. True before SavedVariables are loaded or when the table is missing.
function AHXShortcuts.IsEnabled()
  local db = ns.db
  local settings = type(db) == "table" and db.ahXShortcuts
  if type(settings) ~= "table" then return true end
  return settings.enabled ~= false
end

---------------------------------------------------------------------------
-- Reading the state (read only, at call time)
---------------------------------------------------------------------------
local function IsVisibleFrame(frame)
  if not HasMethods(frame, "IsVisible") then return false end
  local ok, visible = pcall(frame.IsVisible, frame)
  return ok and visible == true
end

--- module.<fnName>(...) is exactly true, read under pcall. A missing module or function counts as false.
local function ModuleSays(module, fnName, ...)
  if type(module) ~= "table" or not IsFunction(module[fnName]) then return false end
  local ok, answer = pcall(module[fnName], ...)
  return ok and answer == true
end

--- Whether module.<fnName>() reports something blocking: a missing module or function counts as not
--  blocking, a read that raises as blocking.
local function ModuleBlocks(module, fnName)
  if type(module) ~= "table" or not IsFunction(module[fnName]) then return false end
  local ok, answer = pcall(module[fnName])
  return not ok or answer == true
end

-- Other modules are looked up through ns at call time.
local function IsGamepadStyle() return ModuleSays(ns.ControllerUI, "IsGamepadStyle") end
local function IsFocused() return ModuleSays(ns.TabSwitch, "IsControllerFocused", TABSWITCH_KEY) end
local function OwnWindowShown()
  return ModuleBlocks(ns.RingEditor, "IsShown") or ModuleBlocks(ns.SettingsWindow, "IsShown")
end

--- Whether one popup is shown. A failing read counts as shown.
local function PopupVisible(visible, name)
  local ok, shown = pcall(visible, name)
  if not ok or shown then return true end
  return false
end

--- One of Blizzard's AH popups, the unique-item popup or the multisell progress frame is shown. A
--  missing or failing read counts as shown.
local function PopupShown()
  local names, visible = AUCTION_HOUSE_STATIC_POPUPS, StaticPopup_Visible
  if type(names) ~= "table" or not IsFunction(visible) then return true end
  for _, name in ipairs(names) do
    if type(name) == "string" and PopupVisible(visible, name) then return true end
  end
  if PopupVisible(visible, UNIQUE_POPUP) then return true end
  local multisell = AuctionHouseMultisellProgressFrame
  if not HasMethods(multisell, "IsShown") then return true end
  local ok, shown = pcall(multisell.IsShown, multisell)
  return not ok or shown == true
end

--- Something that takes the window or X is up (the popup reads run last).
local function Blocked()
  return IsVisibleFrame(buyDialog) or OwnWindowShown() or PopupShown()
end

--- The only visible panel's record, or nil when none or more than one is visible.
local function OnlyPanel()
  local found
  for _, panel in ipairs(panels) do
    if IsVisibleFrame(panel.frame) then
      if found then return nil end
      found = panel
    end
  end
  return found
end

local function ReadAuctionID(frame) return frame.auctionID end

--- ok, the panel's subject: a sell panel's item, the gear panel's auctionID, nil for commodity buy.
local function ReadSubject(panel)
  if panel.sell then return pcall(panel.frame.GetItem, panel.frame) end
  if panel.gear then return pcall(ReadAuctionID, panel.frame) end
  return true, nil
end

--- A sell panel's slot holds an item. A failing read counts as empty.
local function HasItem(panel)
  local ok, item = ReadSubject(panel)
  return ok and item ~= nil
end

--- The panel X is for now, or nil when X shouldn't be ours. Stops at the first condition that fails.
local function LivePanel()
  if status ~= "done" or not AHXShortcuts.IsEnabled() or not IsGamepadStyle() or InCombat() then return nil end
  if not IsVisibleFrame(auctionHouse) or not IsFocused() then return nil end
  local panel = OnlyPanel()
  if not panel or (panel.sell and not HasItem(panel)) or Blocked() then return nil end
  return panel
end

--- True when the Combat addon restriction (the check SecureHelper's validator makes) is exactly true.
--  False when the API or the enum value is missing. May raise; the caller pcalls.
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

--- No cursor call may be made now: combat, lockdown, the Combat restriction, or a restriction read
--  that raised (skipping is always safe).
local function CombatBlocked()
  if InCombat() then return true end
  local ok, active = pcall(ReadCombatRestriction)
  return not ok or active == true
end

--- GetTime(), or nil when it's missing or fails.
local function Now()
  local getTime = GetTime
  if not IsFunction(getTime) then return nil end
  local ok, now = pcall(getTime)
  if ok and type(now) == "number" then return now end
  return nil
end

---------------------------------------------------------------------------
-- The cursor calls (each run under pcall, out of combat only)
---------------------------------------------------------------------------
local function TargetBox(ah, input)
  SmartNavigation:SetTargetButtonForFrame(ah, input.InputBox)
end

-- Always after a target, or Blizzard keeps pulling the cursor back to it.
local function ClearTarget(ah)
  SmartNavigation:SetTargetButtonForFrame(ah, nil)
end

---------------------------------------------------------------------------
-- The binding
---------------------------------------------------------------------------
--- Whether X still runs our button. Without GetBindingAction, assume yes; a read that raises means no.
local function OwnsKey()
  local getAction = GetBindingAction
  if not IsFunction(getAction) then return true end
  local ok, action = pcall(getAction, X_KEY, true)
  return ok and action == X_ACTION
end

--- X is down now: our own press, or IsKeyDown (a missing or failing read counts as up).
local function KeyHeld()
  if press then return true end
  local isKeyDown = IsKeyDown
  if not IsFunction(isKeyDown) then return false end
  local ok, down = pcall(isKeyDown, X_KEY)
  return ok and down == true
end

---------------------------------------------------------------------------
-- The hold: Arm and Disarm are the only writes of SofaboundAHX's type and clickbutton
---------------------------------------------------------------------------
--- The panel's Blizzard button now, or nil when the read fails.
local function ReadButton(panel)
  local ok, button = pcall(panel.readButton, panel.frame)
  if ok then return button end
  return nil
end

--- A missing or failing read counts as disabled.
local function IsEnabledButton(button)
  if not HasMethods(button, "IsEnabled") then return false end
  local ok, enabled = pcall(button.IsEnabled, button)
  return ok and enabled == true
end

--- "ok" while `held`'s button and subject are as at the press and the button is usable, "disabled" when only
--  the button's enabled state differs, else "lost". The live conditions are checked elsewhere.
local function ButtonState(held)
  local button = ReadButton(held.panel)
  if button == nil or not rawequal(button, held.button) or not IsVisibleFrame(button) then return "lost" end
  local ok, subject = ReadSubject(held.panel)
  if not ok or not rawequal(subject, held.subject) or (held.panel.gear and subject == nil) then return "lost" end
  if not IsEnabledButton(button) then return "disabled" end
  return "ok"
end

--- Fills `held` with `panel`'s button and subject now; canHold: a press now could become a hold. The press and
--  the hold prompt's look both use this check.
local function ReadHold(panel, held)
  local ok, subject = ReadSubject(panel)
  held.panel, held.button, held.subject = panel, ReadButton(panel), subject
  held.canHold = ok and ButtonState(held) == "ok"
  return held
end

--- The whole check: the live conditions, X still ours, and the same usable button and subject.
local function HoldValid(held)
  return LivePanel() == held.panel and OwnsKey() and ButtonState(held) == "ok"
end

-- Never in lockdown (PLAYER_REGEN_DISABLED disarms before it). type goes first: without it nothing is pressed.
local function Disarm()
  if not xButton or InCombatLockdown() then return end
  if xButton:GetAttribute("type") ~= nil then xButton:SetAttribute("type", nil) end
  if xButton:GetAttribute("clickbutton") ~= nil then xButton:SetAttribute("clickbutton", nil) end
end

-- type goes last, so the click is never armed without its target.
local function Arm(held)
  if not xButton or InCombat() then return end
  xButton:SetAttribute("clickbutton", held.button)
  xButton:SetAttribute("type", "click")
  held.armed = true
end

local function DropPress()
  press = nil
  Disarm()
end

--- Each frame of a press, after the live check: a changed button or subject ends the hold (only a disabled
--  button leaves the press a possible tap), and a valid hold arms at TAP_TIME.
local function UpdateHold(held)
  if not held.canHold then return end
  local state = ButtonState(held)
  if state ~= "ok" then
    held.canHold = false
    if state == "disabled" then Disarm() else DropPress() end
    return
  end
  local now = Now()
  if not held.armed and now and now - held.start >= TAP_TIME then Arm(held) end
end

---------------------------------------------------------------------------
-- The footer: drawn only after the binding and the hold are settled, always under pcall
---------------------------------------------------------------------------
--- A plain, non-empty, non-secret string. The secret check comes first: a secret can't be compared.
local function IsUsableText(text)
  local isSecret = issecretvalue
  if IsFunction(isSecret) and isSecret(text) then return false end
  return type(text) == "string" and text ~= ""
end

--- Blizzard's global for the panel's button text (read at call time), and the plain English fallback.
local function ActionGlobal(panel)
  if panel.sell then return AUCTION_HOUSE_POST_BUTTON, "Create Auction" end
  if panel.gear then return AUCTION_HOUSE_BUYOUT_BUTTON, "Buyout" end
  return AUCTION_HOUSE_BUY_BUTTON, "Buy"
end

--- The name of the panel's action: its button's own text, else Blizzard's global, else plain English.
local function ActionName(panel, button)
  if HasMethods(button, "GetText") then
    local ok, text = pcall(button.GetText, button)
    if ok and IsUsableText(text) then return text end
  end
  local text, fallback = ActionGlobal(panel)
  if IsUsableText(text) then return text end
  return fallback
end

local function QuantityLabel()
  local text = AUCTION_HOUSE_QUANTITY_LABEL
  if IsUsableText(text) then return text end
  return "Quantity"
end

-- Reused on every draw, so the poll doesn't allocate tables.
local quantityItem = { label = nil, enabled = true }
local holdItem = { label = nil, armedLabel = nil, enabled = false, armed = false }
local footerItems = {}
local scratchHold = {}

--- The two prompts for `panel`: Quantity only with a visible box; the hold prompt greyed unless a press now
--  could become a hold, and armed from the hold's own state.
local function FooterItems(panel, state)
  local input = panel.input
  footerItems[1] = nil
  if type(input) == "table" and IsVisibleFrame(input.InputBox) then
    quantityItem.label = QuantityLabel()
    footerItems[1] = quantityItem
  end
  local held = ReadHold(panel, scratchHold)
  local name = ActionName(panel, held.button)
  held.button, held.subject = nil, nil
  holdItem.label, holdItem.armedLabel = format("Hold: %s", name), format("Release: %s", name)
  holdItem.enabled, holdItem.armed = held.canHold, state == "armed"
  footerItems[HOLD_PROMPT] = holdItem
  return footerItems
end

--- Shown only while X is bound out of combat. The progress is set only while a hold runs, and back to nil
--  in the same draw it ends, or the filling ring would stay instead of the idle one.
local function DrawFooter(refreshLook)
  local ui = ns.ControllerUI
  if not (bound and livePanel) or InCombat() then
    progressShown = false
    if footer:IsShown() then ui.HideFooter(footer) end
    return
  end
  local state, start = AHXShortcuts.GetHoldState()
  ui.SetFooterPrompts(footer, FooterItems(livePanel, state), refreshLook)
  if state == "holding" then
    local now = Now()
    progressShown = true
    ui.SetHoldProgress(footer, HOLD_PROMPT, now and (now - start) / TAP_TIME or 0)
  elseif progressShown then
    progressShown = false
    ui.SetHoldProgress(footer, HOLD_PROMPT, nil)
  end
end

--- Never lets a drawing error reach the binding or the secure click.
local function Draw(refreshLook)
  if footer then pcall(DrawFooter, refreshLook) end
end

--- Binds X, or takes it back from another owner, but never between a press and its release: that
--  release would reach the wrong button.
local function Bind()
  if bound and OwnsKey() then return end
  if KeyHeld() then return end
  ClearOverrideBindings(bindingOwner)
  SetOverrideBindingClick(bindingOwner, true, X_KEY, BUTTON_NAME, "LeftButton")
  bound = true
end

local function Unbind()
  DropPress()
  if bound then ClearOverrideBindings(bindingOwner) end
  bound = false
end

--- The only function that binds or unbinds; never in combat (PLAYER_REGEN_DISABLED unbinds before
--  lockdown). A press is dropped when its panel stops being live or another owner has X. Draws last;
--  `refreshLook` redraws unchanged prompts (events, so a controller change shows).
local function Evaluate(refreshLook)
  if status ~= "done" or InCombat() then return end
  local panel = LivePanel()
  if press and (press.panel ~= panel or not OwnsKey()) then DropPress() end
  if press then UpdateHold(press) end
  if panel then Bind() else Unbind() end
  livePanel = bound and panel or nil
  Draw(refreshLook)
end

local function OnUpdate(_, elapsed)
  sincePoll = sincePoll + (type(elapsed) == "number" and elapsed or 0)
  if not dirty and not press and sincePoll < POLL_INTERVAL then return end
  local refreshLook = dirty
  dirty, sincePoll = false, 0
  Evaluate(refreshLook)
end

local function SetRunning(on)
  if on == running then return end
  running = on
  sincePoll = 0
  updateFrame:SetScript("OnUpdate", on and OnUpdate or nil)
end

local function MarkDirty()
  dirty = true
end

local function OnAuctionHouseShow()
  dirty = true
  SetRunning(true)
end

-- Acts at once. In lockdown the binding stays until PLAYER_REGEN_ENABLED re-evaluates.
local function OnAuctionHouseHide()
  dirty = false
  SetRunning(false)
  DropPress()
  if not InCombat() then Unbind() end
  livePanel = nil
  Draw(false)
end

---------------------------------------------------------------------------
-- The press (both edges reach PreClick and PostClick; the secure click acts only on the release, when armed)
---------------------------------------------------------------------------
local function OnPress()
  DropPress()
  if InCombat() then return end
  local panel, start = LivePanel(), Now()
  if not (panel and start) then return end
  press = ReadHold(panel, { start = start })
end

--- Armed: the whole check again, disarming before the secure click when it fails. Otherwise a tap: the cursor
--  to the quantity box, if it's visible. Never gives the box keyboard focus. PostClick ends the press.
local function OnRelease()
  local held = press
  if not held then return end
  if held.armed then
    if not (held.canHold and not InCombat() and HoldValid(held)) then Disarm() end
    return
  end
  if InCombat() then return end
  local now = Now()
  if not now or now - held.start >= TAP_TIME then return end
  if LivePanel() ~= held.panel or CombatBlocked() then return end
  local input = held.panel.input
  if type(input) ~= "table" or not IsVisibleFrame(input.InputBox) then return end
  pcall(TargetBox, auctionHouse, input)
  pcall(ClearTarget, auctionHouse)
end

local function OnPreClick(_, _, down)
  if status ~= "done" then return end
  if down then OnPress() else OnRelease() end
end

-- Draws after both edges, so a hold shows at once and the release (or its cancel) ends it in the same frame.
local function OnPostClick(_, _, down)
  if status ~= "done" then return end
  if not down then DropPress() end
  Draw(false)
end

--- Called after the setting changed (the value is already saved). Acts at once out of combat; in combat
--  PLAYER_REGEN_ENABLED catches up. Safe before setup.
function AHXShortcuts.SettingsChanged()
  if status ~= "done" or InCombat() then return end
  Evaluate(true)
end

--- nil (not tried yet), "done" or "skipped".
function AHXShortcuts.GetStatus() return status end

--- Whether X is meant to be bound now.
function AHXShortcuts.IsLive() return bound end

--- Test helpers.
function AHXShortcuts.GetOwner() return bindingOwner end
function AHXShortcuts.GetUpdateFrame() return updateFrame end
function AHXShortcuts.IsPressed() return press ~= nil end
function AHXShortcuts.GetFooter() return footer end

--- "idle", "holding" and the press's GetTime() start, or "armed". The hold prompt draws from this.
function AHXShortcuts.GetHoldState()
  if not press or not press.canHold then return "idle" end
  if press.armed then return "armed" end
  return "holding", press.start
end

---------------------------------------------------------------------------
-- Setup (once, out of combat)
---------------------------------------------------------------------------
--- A panel record when `frame` and its pieces are usable, else nil. `input` may be nil (gear buy). `kind` is
--  "sell", "gear" or nil. May raise.
local function NewPanel(frame, readButton, input, kind)
  local sell = kind == "sell"
  if not HasMethods(frame, "IsVisible", "HookScript") or (sell and not HasMethods(frame, "GetItem")) then
    return nil
  end
  if input ~= nil and (type(input) ~= "table" or not HasMethods(input.InputBox, "IsVisible")) then return nil end
  local panel = { frame = frame, readButton = readButton, input = input, sell = sell, gear = kind == "gear" }
  if not HasMethods(ReadButton(panel), "IsVisible", "IsEnabled") then return nil end
  return panel
end

-- Each panel's button, re-read on every check of a hold (C1: never Bid).
local function BuyButton(frame) return frame.BuyDisplay.BuyButton end
local function BuyoutButton(frame) return frame.BuyoutFrame.BuyoutButton end
local function SellButton(frame) return frame.PostButton end

local function CommodityBuyPanel(ah)
  local frame = ah.CommoditiesBuyFrame
  local display = type(frame) == "table" and frame.BuyDisplay
  if type(display) ~= "table" then return nil end
  return NewPanel(frame, BuyButton, display.QuantityInput or false, nil)
end

local function GearBuyPanel(ah)
  return NewPanel(ah.ItemBuyFrame, BuyoutButton, nil, "gear")
end

local function SellPanel(ah, key)
  local frame = ah[key]
  if type(frame) ~= "table" then return nil end
  return NewPanel(frame, SellButton, frame.QuantityInput or false, "sell")
end

--- Everything Blizzard-side this file needs, checked before anything is created or hooked. Returns the
--  AH frame, its usable panels and its Buy dialog, or nil. May raise.
local function ResolveSetup()
  if not (IsFunction(SetOverrideBindingClick) and IsFunction(ClearOverrideBindings) and IsFunction(CreateFrame)) then
    return nil
  end
  if not HasMethods(ns.ControllerUI, "TryCreateFrame") then return nil end
  local ah = _G[AH_FRAME_NAME]
  if not HasMethods(ah, "IsVisible", "HookScript") then return nil end
  local dialog = ah.BuyDialog
  if not HasMethods(dialog, "IsVisible", "HookScript") then return nil end
  local found = {}
  for _, panel in ipairs({ CommodityBuyPanel(ah) or false, GearBuyPanel(ah) or false,
    SellPanel(ah, "CommoditiesSellFrame") or false, SellPanel(ah, "ItemSellFrame") or false }) do
    if panel then found[#found + 1] = panel end
  end
  if #found == 0 then return nil end
  return ah, found, dialog
end

--- SofaboundAHX: parented to UIParent, never anchored, 1x1, transparent, mouse-disabled and shown. Both
--  edges are registered; with useOnKeyDown false the secure action would act on the release.
local function NewXButton()
  local parent = type(UIParent) == "table" and UIParent or nil
  local button = ns.ControllerUI.TryCreateFrame("Button", BUTTON_NAME, parent,
    SECURE_TEMPLATE .. ", " .. NAV_IGNORED_TEMPLATE, SECURE_TEMPLATE)
  button:SetSize(1, 1)
  button:SetAlpha(0)
  button:EnableMouse(false)
  button:SetAttribute("useOnKeyDown", false)
  button:RegisterForClicks("AnyDown", "AnyUp")
  button:SetScript("PreClick", OnPreClick)
  button:SetScript("PostClick", OnPostClick)
  button:Show()
  return button
end

--- SofaboundAHXFooter below the AH window, or nil when it can't be made: the footer is never needed for X.
local function NewFooter(ah)
  local ui = ns.ControllerUI
  local f = ui.NewFooter(FOOTER_NAME, ah, FOOTER_KEYS)
  f:ClearAllPoints()
  f:SetPoint("TOPRIGHT", ah, "BOTTOMRIGHT", FOOTER_X, FOOTER_Y)
  return f
end

--- Returns true when set up, false when something Blizzard-side is missing. May raise; the caller treats
--  that as missing too. Frames are created before any hook is installed.
local function SetUp()
  local ah, found, dialog = ResolveSetup()
  if not ah then return false end
  auctionHouse, panels, buyDialog = ah, found, dialog
  bindingOwner = CreateFrame("Frame")
  bindingOwner:EnableMouse(false)
  updateFrame = CreateFrame("Frame")
  xButton = NewXButton()
  local made, f = pcall(NewFooter, ah)
  footer = made and f or nil
  -- Post-hooks only: each just marks dirty (the AH's also starts or stops the OnUpdate).
  ah:HookScript("OnShow", OnAuctionHouseShow)
  ah:HookScript("OnHide", OnAuctionHouseHide)
  dialog:HookScript("OnShow", MarkDirty)
  dialog:HookScript("OnHide", MarkDirty)
  for _, panel in ipairs(found) do
    panel.frame:HookScript("OnShow", MarkDirty)
    panel.frame:HookScript("OnHide", MarkDirty)
  end
  return true
end

local function RegisterListeners()
  ns.RegisterEvent("GAME_PAD_ACTIVE_CHANGED", MarkDirty)
  pcall(ns.RegisterEvent, "INPUT_DEVICE_INTERFACE_TRANSITION", MarkDirty)
  local registry = EventRegistry
  local register = type(registry) == "table" and registry.RegisterCallback
  if IsFunction(register) then
    pcall(register, registry, FOCUS_EVENT, MarkDirty, callbackOwner)
  end
end

local function Forget()
  auctionHouse, buyDialog, panels, xButton, footer = nil, nil, {}, nil, nil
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
    Forget()
    return
  end
  status = "done"
  RegisterListeners()
  SetRunning(IsVisibleFrame(auctionHouse))
  Evaluate(true)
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

-- Protected calls are still allowed in this handler (docs/client-facts.md): disarm and unbind before lockdown.
-- Were it already on, the binding and any armed click would stay until PLAYER_REGEN_ENABLED.
ns.RegisterEvent("PLAYER_REGEN_DISABLED", function()
  combat = true
  DropPress()
  if status ~= "done" then return end
  if not InCombatLockdown() then Unbind() end
  Draw(false)
end)

ns.RegisterEvent("PLAYER_REGEN_ENABLED", function()
  combat = false
  if InCombatLockdown() then return end
  if pending then TrySetup() end
  Evaluate(true)
end)
