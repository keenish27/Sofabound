-- Auction House Sell slot jump (specs 029, 034): arriving on the Sell tab with an item on the cursor moves
-- Blizzard's controller cursor to the Sell slot, and to the gold box once the player has placed the item.
--
-- Never write into Blizzard's AH panels or place the item from here: the addon mark gets the player's
-- mailbox blocked later (docs/client-facts.md, "Auction house"). Only read, post-hook and move the cursor.
-- Hooks and the focus callback only mark dirty; the work runs from our own OnUpdate, after Blizzard's code.
-- The cursor setter is SecureHelper-wrapped: call it only out of combat with the Combat restriction off.
local _, ns = ...

local ipairs, pcall, rawequal, type = ipairs, pcall, rawequal, type
local InCombatLockdown = InCombatLockdown
-- Blizzard-side APIs are read at call time, not cached, so a missing one skips quietly and tests can swap them.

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
local watched = nil    -- after the jump: each price panel's item then, by index, until one has a new item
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
--  blocking, a read that raises as blocking (no cursor move).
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
--  missing or failing read counts as shown (no cursor move).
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

--- No cursor call may be made now: combat, lockdown, the Combat restriction, or a
--  restriction read that raised (skipping is always safe).
local function CombatBlocked()
  if InCombat() then return true end
  local ok, active = pcall(ReadCombatRestriction)
  return not ok or active == true
end

--- C_Cursor.GetCursorItem() gave an item. Raises when the API is missing; the caller pcalls.
local function ReadHasCursorItem()
  return C_Cursor.GetCursorItem() ~= nil
end

local function HasCursorItem()
  local ok, has = pcall(ReadHasCursorItem)
  return ok and has
end

---------------------------------------------------------------------------
-- The cursor calls (each run under pcall, out of combat only)
---------------------------------------------------------------------------
local function TargetSlot(ah, panel)
  SmartNavigation:SetTargetButtonForFrame(ah, panel.ItemDisplay)
end

local function TargetGoldBox(ah, panel)
  SmartNavigation:SetTargetButtonForFrame(ah, panel.PriceInput.MoneyInputFrame.GoldBox)
end

-- Always after a target, or Blizzard keeps pulling the cursor back to it.
local function ClearTarget(ah)
  SmartNavigation:SetTargetButtonForFrame(ah, nil)
end

---------------------------------------------------------------------------
-- The jump and the watch
---------------------------------------------------------------------------
--- Every condition but onSell itself, cheapest first.
local function MayMove()
  if not AHSellPlace.IsEnabled() or not IsGamepadStyle() then return false end
  if CombatBlocked() then return false end
  return not Blocked()
end

--- The sell panel showing (the token panel counts), or nil.
local function VisiblePanel()
  for _, panel in ipairs(pricePanels) do
    if IsVisibleFrame(panel) then return panel end
  end
  return IsVisibleFrame(tokenPanel) and tokenPanel or nil
end

local function ReadItem(panel)
  return pcall(panel.GetItem, panel)
end

--- Remembers each price panel's item. An unreadable one means no watch: its old item would look new later.
local function StartWatch()
  local items = {}
  for i, panel in ipairs(pricePanels) do
    local ok, item = ReadItem(panel)
    if not ok then return end
    items[i] = item
  end
  watched = items
end

--- With an item on the cursor, moves to the Sell slot and starts the watch. Runs only at a transition.
local function JumpToSlot()
  if not MayMove() or not HasCursorItem() then return end
  local panel = VisiblePanel()
  if not panel or type(panel.ItemDisplay) ~= "table" then return end
  StartWatch()
  pcall(TargetSlot, auctionHouse, panel)
  pcall(ClearTarget, auctionHouse)
end

--- Whether `panel` is visible with an item other than `old`. Blizzard stores a new location object at each
--  placement, so the same item placed again counts too.
local function HasNewItem(panel, old)
  if not IsVisibleFrame(panel) then return false end
  local ok, item = ReadItem(panel)
  return ok and item ~= nil and not rawequal(item, old)
end

--- Ends the watch at the first new item, and moves to that panel's gold box if a move is allowed then.
local function CheckWatch()
  for i, panel in ipairs(pricePanels) do
    if HasNewItem(panel, watched[i]) then
      watched = nil
      if not MayMove() then return end
      pcall(TargetGoldBox, auctionHouse, panel)
      pcall(ClearTarget, auctionHouse)
      return
    end
  end
end

--- Re-reads onSell; a false -> true change is a transition and jumps, once.
local function Check()
  local was = onSell
  onSell = IsVisibleFrame(auctionHouse) and IsFocused() and IsListing(auctionHouse)
  if not onSell then
    watched = nil
  elseif not was then
    JumpToSlot()
  elseif watched then
    CheckWatch()
  end
end

local function OnUpdate(_, elapsed)
  sincePoll = sincePoll + (type(elapsed) == "number" and elapsed or 0)
  if not dirty and not watched and sincePoll < POLL_INTERVAL then return end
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
  onSell, dirty, watched = false, false, nil
  SetRunning(false)
end

--- Called after the setting changed (the value is already saved). Turning it on isn't a transition. Safe
--  before setup and in combat.
function AHSellPlace.SettingsChanged()
  if not AHSellPlace.IsEnabled() then watched = nil end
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
--- A sell panel with a price box: GetItem, IsVisible, HookScript and a PriceInput.MoneyInputFrame.GoldBox
--  table, or nil. May raise.
local function ResolvePricePanel(ah, key)
  local panel = ah[key]
  if not HasMethods(panel, "GetItem", "IsVisible") or not HasMethods(panel, "HookScript") then return nil end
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
  if not HasMethods(ah, "IsVisible", "HookScript") or not HasMethods(ah, "IsListingAuctions") then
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
  if not HasMethods(token, "IsVisible", "HookScript") then token = nil end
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
  -- The starting state is read without a jump: being set up isn't a transition.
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

-- onSell keeps being tracked in combat, so a transition seen then isn't replayed afterwards.
ns.RegisterEvent("PLAYER_REGEN_DISABLED", function()
  combat, watched = true, nil
end)

ns.RegisterEvent("PLAYER_REGEN_ENABLED", function()
  combat = false
  if InCombatLockdown() then return end
  if pending then TrySetup() end
  dirty = true
end)
