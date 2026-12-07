-- Auction House: place the cursor item on the Sell tab (spec 029). With a controller, when the AH's Sell
-- tab gets controller focus with an item on the cursor (RT back from the bags with Sell showing, LB/RB
-- onto Sell while the AH has focus, or focus reaching the AH by any other route with Sell showing),
-- Sofabound puts that item in the Sell slot and moves Blizzard's controller cursor to the price's gold
-- box. The player presses A on the box to type, as on any box.
--
-- The transition: this file tracks one boolean, onSell = the AH is visible, it has controller focus
-- (TabSwitch.IsControllerFocused) and its Sell tab is showing (the AH's IsListingAuctions read). Placing
-- is tried only when onSell goes from false to true, and only then. Everything else (the setting, gamepad
-- style, combat, the blockers, the cursor item) is checked at that moment, not tracked: so turning the
-- setting on, leaving combat, a blocker closing or picking an item up while already on Sell never places
-- anything. onSell is re-read on every check whatever the setting or combat state, so it never goes stale.
--
-- Where the check runs: never inside a hook or Blizzard's focus code. The post-hooks (the AH's and the
-- sell panels' OnShow/OnHide) and the focus callback only mark the module dirty; its own OnUpdate, which
-- runs while the AH is shown, checks on the next frame, and otherwise every 0.2 s for focus changes with
-- no event. Placing changes the AH's display and shows and hides its panels, so doing it from a panel's
-- OnShow would re-enter Blizzard's display update half way through; from our OnUpdate it runs in a plain
-- addon handler after Blizzard has finished (probe P1 ran the same calls from an insecure OnClick).
--
-- Rules for this file (posting, and buying afterwards, must stay Blizzard's and untainted):
--  * Placing, in this order: the client's sellability check, called exactly once per transition with only
--    the item location, so its default shows the client's own red error for an unsellable item (no
--    message of ours); then the AH's SetPostItem(loc); then it counts as placed only if a sell panel's
--    GetItem() is that very object (Blizzard stores the location it was given, so an older item left in
--    the slot by a bail-out doesn't count); only then ClearCursor (the item never left its bag slot: this
--    drops the pickup). Not placed: the item stays on the cursor and nothing else happens.
--  * The cursor move: only after a placement in the commodity or item panel, with the cursor clear
--    afterwards. Exactly two calls of Blizzard's smart-navigation target setter, each a bare statement
--    alone on its line in a small wrapper run under pcall: the placed panel's gold box, then nil, so
--    Blizzard doesn't keep pulling the cursor back later. The setter is SecureHelper-wrapped
--    (Blizzard_GamepadSmartNavigation/SmartNavigation.lua:1004-1015, SecureHelper.lua WrapFunction): out
--    of combat an insecure call runs securely, in combat it's refused. Called only out of combat with the
--    Combat addon restriction off. Probe P2 (2026-12-07) passed in game. The token panel has no price box:
--    no move. Keyboard focus is never given to any box.
--  * Blizzard frames are otherwise only read (IsVisible, IsShown, GetItem, the listing read) and
--    post-hooked (HookScript, OnShow/OnHide, each only marking dirty). Nothing is assigned on them, no
--    Blizzard button is pressed, no menu is opened, no post or confirm function is called. No bindings,
--    no icons, no prints. Nothing is written into Blizzard's shared controller state (the gamepad mode's
--    binding groups, the binding manager); focus is read through TabSwitch.IsControllerFocused.
--  * Combat: nothing is placed and no cursor call is made in combat; a transition seen in combat isn't
--    replayed afterwards (leaving combat isn't a transition). Setup waits for the end of combat.
--
-- Settings: SofaboundDB.ahSellPlace = { enabled = <bool> }, read from ns.db at call time and never cached
-- or replaced (the Settings page holds a reference to it).
local _, ns = ...

local ipairs, pcall, rawequal, type = ipairs, pcall, rawequal, type
local InCombatLockdown = InCombatLockdown
-- Blizzard-side APIs (CreateFrame, C_AddOns, EventRegistry, the cursor reads and ClearCursor, the AH's
-- API, the popup reader and list, the multisell frame, the restriction read, the smart-navigation frame)
-- are read at call time, not cached, so a missing one skips quietly and tests can swap them.

local AHSellPlace = {}
ns.AHSellPlace = AHSellPlace

ns.DB_DEFAULTS.ahSellPlace = { enabled = true }

local AH_FRAME_NAME = "AuctionHouseFrame"
local BLIZZARD_ADDON = "Blizzard_AuctionHouseUI"
local TABSWITCH_KEY = "AuctionHouse" -- the Auction House entry in TabSwitchWindows.lua
local FOCUS_EVENT = "Gamepad.RefreshFrameFocus"
-- The two sell panels with a price box (Blizzard_AuctionHouseFrame.xml), and the optional token panel.
local PRICE_PANEL_KEYS = { "CommoditiesSellFrame", "ItemSellFrame" }
local TOKEN_PANEL_KEY = "WoWTokenSellFrame"
local POLL_INTERVAL = 0.2

local combat = false   -- between PLAYER_REGEN_DISABLED and PLAYER_REGEN_ENABLED
local status = nil     -- setup: nil (not tried yet), "done" or "skipped"
local pending = false  -- setup was asked for in combat; PLAYER_REGEN_ENABLED runs it
local onSell = false   -- the AH is visible, controller-focused and on the Sell tab (last check)
local dirty = false    -- something changed: check on the next frame
local running = false  -- the OnUpdate is set
local sincePoll = 0
local auctionHouse, buyDialog, tokenPanel -- Blizzard's frames (read only)
local pricePanels = {}
local updateFrame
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
function AHSellPlace.IsEnabled()
  local db = ns.db
  local settings = type(db) == "table" and db.ahSellPlace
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
--  blocking, a read that raises as blocking (nothing is placed).
local function ModuleBlocks(module, fnName)
  if type(module) ~= "table" or not IsFunction(module[fnName]) then return false end
  local ok, answer = pcall(module[fnName])
  return not ok or answer == true
end

-- Other modules are looked up through ns at call time.
local function IsGamepadStyle() return ModuleSays(ns.ControllerUI, "IsGamepadStyle") end
local function IsFocused() return ModuleSays(ns.TabSwitch, "IsControllerFocused", TABSWITCH_KEY) end
local function PickerOpen() return ModuleBlocks(ns.QuantityPicker, "IsOpen") end
local function EditorShown() return ModuleBlocks(ns.RingEditor, "IsShown") end

--- The AH's Sell tab is showing (its listing read is exactly true). A failing read counts as false.
local function IsListing(ah)
  if not HasMethods(ah, "IsListingAuctions") then return false end
  local ok, listing = pcall(ah.IsListingAuctions, ah)
  return ok and listing == true
end

--- Whether one of Blizzard's AH popups or the multisell progress frame is shown. Read only. A
--  missing or failing read counts as shown (nothing is placed).
local function PopupShown()
  local names, visible = AUCTION_HOUSE_STATIC_POPUPS, StaticPopup_Visible
  if type(names) ~= "table" or not IsFunction(visible) then return true end
  for _, name in ipairs(names) do
    if type(name) == "string" then
      local ok, shown = pcall(visible, name)
      if not ok or shown then return true end
    end
  end
  local multisell = AuctionHouseMultisellProgressFrame
  if not HasMethods(multisell, "IsShown") then return true end
  local ok, shown = pcall(multisell.IsShown, multisell)
  return not ok or shown == true
end

--- Something that takes the window is up: Blizzard's Buy dialog (which also carries Sofabound's buy
--  confirmation), the quantity picker (any caller), the ring editor, an AH popup or the multisell frame.
local function Blocked()
  return IsVisibleFrame(buyDialog) or PickerOpen() or EditorShown() or PopupShown()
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

--- Nothing may be placed and no cursor call made now: combat, lockdown, the Combat restriction, or a
--  restriction read that raised (skipping is always safe).
local function CombatBlocked()
  if InCombat() then return true end
  local ok, active = pcall(ReadCombatRestriction)
  return not ok or active == true
end

--- The cursor's item location. Raises when the API is missing; the callers pcall.
local function ReadCursorItem()
  return C_Cursor.GetCursorItem()
end

--- The cursor's item location, or nil (nothing, not an item, or an unreadable cursor).
local function CursorItem()
  local ok, loc = pcall(ReadCursorItem)
  if ok then return loc end
  return nil
end

--- The cursor reads as holding no item (a failing read doesn't count as clear).
local function CursorClear()
  local ok, loc = pcall(ReadCursorItem)
  return ok and loc == nil
end

--- The client's sellability check, with only the item: its default shows the client's own error.
local function CheckSellable(loc)
  return C_AuctionHouse.IsSellItemValid(loc)
end

---------------------------------------------------------------------------
-- The two cursor moves (each run under pcall, out of combat only)
---------------------------------------------------------------------------
local function TargetGoldBox(ah, panel)
  SmartNavigation:SetTargetButtonForFrame(ah, panel.PriceInput.MoneyInputFrame.GoldBox)
end

local function ClearTarget(ah)
  SmartNavigation:SetTargetButtonForFrame(ah, nil)
end

---------------------------------------------------------------------------
-- Placing
---------------------------------------------------------------------------
--- Whether `panel` holds exactly `loc` (the very object passed). A failing read counts as no.
local function Holds(panel, loc)
  if not HasMethods(panel, "GetItem") then return false end
  local ok, item = pcall(panel.GetItem, panel)
  return ok and item ~= nil and rawequal(item, loc)
end

--- The sell panel holding `loc` and whether it has a price box, or nil.
local function HolderOf(loc)
  for _, panel in ipairs(pricePanels) do
    if Holds(panel, loc) then return panel, true end
  end
  if Holds(tokenPanel, loc) then return tokenPanel, false end
  return nil
end

--- Every condition but the transition itself, cheapest first, stopping at the first that fails.
local function MayPlace()
  if not AHSellPlace.IsEnabled() or not IsGamepadStyle() then return false end
  if CombatBlocked() then return false end
  return not Blocked()
end

--- Places the cursor item (see the header for the order). Runs only at a transition.
local function TryPlace()
  if not MayPlace() then return end
  local loc = CursorItem()
  if loc == nil then return end
  local ok, sellable = pcall(CheckSellable, loc)
  if not ok or sellable ~= true then return end
  local ah = auctionHouse
  pcall(ah.SetPostItem, ah, loc)
  local panel, hasPrice = HolderOf(loc)
  if not panel then return end
  local clear = ClearCursor
  if not IsFunction(clear) then return end
  pcall(clear)
  if not hasPrice or not CursorClear() then return end
  pcall(TargetGoldBox, ah, panel)
  pcall(ClearTarget, ah)
end

--- Re-reads onSell; a false -> true change is a transition and tries to place, once.
local function Check()
  local was = onSell
  onSell = IsVisibleFrame(auctionHouse) and IsFocused() and IsListing(auctionHouse)
  if onSell and not was then TryPlace() end
end

local function OnUpdate(_, elapsed)
  sincePoll = sincePoll + (type(elapsed) == "number" and elapsed or 0)
  if not dirty and sincePoll < POLL_INTERVAL then return end
  dirty, sincePoll = false, 0
  Check()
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

local function OnAuctionHouseHide()
  onSell, dirty = false, false
  SetRunning(false)
end

--- Called after the setting changed (the value is already saved). Places nothing: the next check
--  re-reads onSell, and the setting is read at every transition. Safe before setup and in combat.
function AHSellPlace.SettingsChanged()
  dirty = true
end

--- nil (not tried yet), "done" or "skipped".
function AHSellPlace.GetStatus() return status end

--- Test helper: whether the last check found the AH visible, focused and on the Sell tab.
function AHSellPlace.IsOnSell() return onSell end

--- Test helper: the private frame whose OnUpdate runs the check (nil before setup).
function AHSellPlace.GetUpdateFrame() return updateFrame end

---------------------------------------------------------------------------
-- Setup (once, out of combat)
---------------------------------------------------------------------------
--- A sell panel with a price box: GetItem, IsShown, HookScript and a PriceInput.MoneyInputFrame.GoldBox
--  table, or nil. May raise.
local function ResolvePricePanel(ah, key)
  local panel = ah[key]
  if not HasMethods(panel, "GetItem", "IsShown") or not HasMethods(panel, "HookScript") then return nil end
  local input = panel.PriceInput
  local money = type(input) == "table" and input.MoneyInputFrame
  if type(money) ~= "table" or type(money.GoldBox) ~= "table" then return nil end
  return panel
end

--- Everything Blizzard-side this file needs, checked before anything is created or hooked. Returns
--  the AH frame, its two price panels and its Buy dialog, or nil. May raise.
local function ResolveSetup()
  if not IsFunction(CreateFrame) then return nil end
  local ah = _G[AH_FRAME_NAME]
  if not HasMethods(ah, "IsVisible", "HookScript") or not HasMethods(ah, "IsListingAuctions", "SetPostItem") then
    return nil
  end
  local panels = {}
  for i, key in ipairs(PRICE_PANEL_KEYS) do
    panels[i] = ResolvePricePanel(ah, key)
    if not panels[i] then return nil end
  end
  local dialog = ah.BuyDialog
  if not HasMethods(dialog, "IsVisible") then return nil end
  return ah, panels, dialog
end

--- Returns true when set up, false when something Blizzard-side is missing. May raise; the caller
--  treats that as missing too. The frame is created before any hook is installed.
local function SetUp()
  local ah, panels, dialog = ResolveSetup()
  if not ah then return false end
  local token = ah[TOKEN_PANEL_KEY]
  if not HasMethods(token, "GetItem", "HookScript") then token = nil end
  auctionHouse, pricePanels, buyDialog, tokenPanel = ah, panels, dialog, token
  updateFrame = CreateFrame("Frame")
  -- Post-hooks only: each just marks dirty (the AH's also starts or stops the OnUpdate); the
  -- originals run first and untouched.
  ah:HookScript("OnShow", OnAuctionHouseShow)
  ah:HookScript("OnHide", OnAuctionHouseHide)
  for _, panel in ipairs(panels) do
    panel:HookScript("OnShow", MarkDirty)
    panel:HookScript("OnHide", MarkDirty)
  end
  if token then
    token:HookScript("OnShow", MarkDirty)
    token:HookScript("OnHide", MarkDirty)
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
  auctionHouse, buyDialog, tokenPanel, pricePanels = nil, nil, nil, {}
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
  -- The starting state is read without placing: being set up isn't a transition.
  onSell = IsVisibleFrame(auctionHouse) and IsFocused() and IsListing(auctionHouse)
  SetRunning(IsVisibleFrame(auctionHouse))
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

-- Nothing is placed in combat (MayPlace); onSell keeps being tracked, so a transition seen in combat
-- isn't replayed afterwards.
ns.RegisterEvent("PLAYER_REGEN_DISABLED", function()
  combat = true
end)

ns.RegisterEvent("PLAYER_REGEN_ENABLED", function()
  combat = false
  if InCombatLockdown() then return end
  if pending then TrySetup() end
  dirty = true
end)
