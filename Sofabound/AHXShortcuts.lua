-- Auction House X shortcuts (spec 034): with one buy or sell panel shown, X is bound to SofaboundAHX, and
-- a tap moves Blizzard's controller cursor to the quantity box.
--
-- Never write into Blizzard's AH panels (docs/client-facts.md, "Auction house"): only read, post-hook and
-- move the cursor. Hooks and the focus callback only mark dirty; the work runs from our own OnUpdate.
-- The cursor setter is SecureHelper-wrapped: call it only out of combat with the Combat restriction off.
local _, ns = ...

local ipairs, pcall, type = ipairs, pcall, type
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

local combat = false   -- between PLAYER_REGEN_DISABLED and PLAYER_REGEN_ENABLED
local status = nil     -- setup: nil (not tried yet), "done" or "skipped"
local pending = false  -- setup was asked for in combat; PLAYER_REGEN_ENABLED runs it
local bound = false    -- X is meant to be bound on bindingOwner
local dirty = false    -- something changed: evaluate on the next frame
local running = false  -- the OnUpdate is set
local sincePoll = 0
local press = nil      -- the X press we saw go down: { panel = <record>, start = <GetTime()> }
local auctionHouse, buyDialog -- Blizzard's frames (read only)
local panels = {}      -- { frame, button, input, sell } per usable panel
local bindingOwner, updateFrame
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
local function EditorShown() return ModuleBlocks(ns.RingEditor, "IsShown") end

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
  return IsVisibleFrame(buyDialog) or EditorShown() or PopupShown()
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

--- A sell panel's slot holds an item. A failing read counts as empty.
local function HasItem(panel)
  local ok, item = pcall(panel.frame.GetItem, panel.frame)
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
--- Whether X still runs our button. Without GetBindingAction, assume yes.
local function OwnsKey()
  local getAction = GetBindingAction
  if not IsFunction(getAction) then return true end
  return getAction(X_KEY, true) == X_ACTION
end

--- X is down now: our own press, or IsKeyDown (a missing or failing read counts as up).
local function KeyHeld()
  if press then return true end
  local isKeyDown = IsKeyDown
  if not IsFunction(isKeyDown) then return false end
  local ok, down = pcall(isKeyDown, X_KEY)
  return ok and down == true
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
  press = nil
  if bound then ClearOverrideBindings(bindingOwner) end
  bound = false
end

--- The only function that binds or unbinds; never in combat (PLAYER_REGEN_DISABLED unbinds before
--  lockdown). A press is dropped when its panel stops being live or another owner has X.
local function Evaluate()
  if status ~= "done" or InCombat() then return end
  local panel = LivePanel()
  if press and (press.panel ~= panel or not OwnsKey()) then press = nil end
  if panel then Bind() else Unbind() end
end

local function OnUpdate(_, elapsed)
  sincePoll = sincePoll + (type(elapsed) == "number" and elapsed or 0)
  if not dirty and not press and sincePoll < POLL_INTERVAL then return end
  dirty, sincePoll = false, 0
  Evaluate()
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
  if not InCombat() then Unbind() end
end

---------------------------------------------------------------------------
-- The press (both edges reach PreClick; the button has no type, so its secure click does nothing)
---------------------------------------------------------------------------
local function OnPress()
  press = nil
  if InCombat() then return end
  local panel, start = LivePanel(), Now()
  if panel and start then press = { panel = panel, start = start } end
end

--- A tap: the cursor to the quantity box, if it's visible. Never gives the box keyboard focus.
local function OnRelease()
  local held = press
  press = nil
  if not held or InCombat() then return end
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

--- Called after the setting changed (the value is already saved). Acts at once out of combat; in combat
--  PLAYER_REGEN_ENABLED catches up. Safe before setup.
function AHXShortcuts.SettingsChanged()
  if status ~= "done" or InCombat() then return end
  Evaluate()
end

--- nil (not tried yet), "done" or "skipped".
function AHXShortcuts.GetStatus() return status end

--- Whether X is meant to be bound now.
function AHXShortcuts.IsLive() return bound end

--- Test helpers.
function AHXShortcuts.GetOwner() return bindingOwner end
function AHXShortcuts.GetUpdateFrame() return updateFrame end
function AHXShortcuts.IsPressed() return press ~= nil end

---------------------------------------------------------------------------
-- Setup (once, out of combat)
---------------------------------------------------------------------------
--- A panel record when `frame` and its pieces are usable, else nil. `input` may be nil (gear buy). May raise.
local function NewPanel(frame, button, input, sell)
  if not HasMethods(frame, "IsVisible", "HookScript") or (sell and not HasMethods(frame, "GetItem")) then
    return nil
  end
  if not HasMethods(button, "IsVisible", "IsEnabled") then return nil end
  if input ~= nil and (type(input) ~= "table" or not HasMethods(input.InputBox, "IsVisible")) then return nil end
  return { frame = frame, button = button, input = input, sell = sell }
end

local function CommodityBuyPanel(ah)
  local frame = ah.CommoditiesBuyFrame
  local display = type(frame) == "table" and frame.BuyDisplay
  if type(display) ~= "table" then return nil end
  return NewPanel(frame, display.BuyButton, display.QuantityInput or false, false)
end

local function GearBuyPanel(ah)
  local frame = ah.ItemBuyFrame
  local buyout = type(frame) == "table" and frame.BuyoutFrame
  if type(buyout) ~= "table" then return nil end
  return NewPanel(frame, buyout.BuyoutButton, nil, false)
end

local function SellPanel(ah, key)
  local frame = ah[key]
  if type(frame) ~= "table" then return nil end
  return NewPanel(frame, frame.PostButton, frame.QuantityInput or false, true)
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
  if not HasMethods(dialog, "IsVisible") then return nil end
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
  button:Show()
  return button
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
  NewXButton()
  -- Post-hooks only: each just marks dirty (the AH's also starts or stops the OnUpdate).
  ah:HookScript("OnShow", OnAuctionHouseShow)
  ah:HookScript("OnHide", OnAuctionHouseHide)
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
  auctionHouse, buyDialog, panels = nil, nil, {}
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

-- Protected calls are still allowed in this handler: unbind before lockdown starts. If it has already
-- started, the binding stays until PLAYER_REGEN_ENABLED, and presses do nothing in combat.
ns.RegisterEvent("PLAYER_REGEN_DISABLED", function()
  combat, press = true, nil
  if status ~= "done" or InCombatLockdown() then return end
  Unbind()
end)

ns.RegisterEvent("PLAYER_REGEN_ENABLED", function()
  combat = false
  if InCombatLockdown() then return end
  if pending then TrySetup() end
  Evaluate()
end)
