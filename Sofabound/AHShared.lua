-- Checks shared by the Auction House files (specs 006, 028, 029, 034). Reads only: cursor calls and bindings stay
-- in each file, where tests/static_spec.lua allows their exact lines.
-- Blizzard's APIs and Sofabound's other modules are looked up at call time, so a missing one is handled quietly.
local _, ns = ...

local ipairs, pcall, type = ipairs, pcall, type

local AHShared = {}
ns.AHShared = AHShared

local TABSWITCH_KEY = "AuctionHouse" -- the Auction House entry in TabSwitchWindows.lua
-- Shown by Blizzard's gear buyout and not in its AH popup list (Blizzard_AuctionHouseFrame.lua:59, 131-137).
local UNIQUE_POPUP = "PURCHASE_AUCTION_UNIQUE"

local function IsFunction(value) return type(value) == "function" end
AHShared.IsFunction = IsFunction

--- `object` is a table with method `a`, and `b` when given.
local function HasMethods(object, a, b)
  return type(object) == "table" and IsFunction(object[a]) and (b == nil or IsFunction(object[b]))
end
AHShared.HasMethods = HasMethods

--- A failing read counts as not visible.
local function IsVisibleFrame(frame)
  if not HasMethods(frame, "IsVisible") then return false end
  local ok, visible = pcall(frame.IsVisible, frame)
  return ok and visible == true
end
AHShared.IsVisibleFrame = IsVisibleFrame

--- May raise.
function AHShared.IsAddOnLoaded(name)
  local api = C_AddOns
  if type(api) ~= "table" or not IsFunction(api.IsAddOnLoaded) then return false end
  return api.IsAddOnLoaded(name) and true or false
end

--- module.<fnName>(...) is exactly true. Missing or raising counts as false.
local function ModuleSays(module, fnName, ...)
  if type(module) ~= "table" or not IsFunction(module[fnName]) then return false end
  local ok, answer = pcall(module[fnName], ...)
  return ok and answer == true
end

--- Whether `module`'s window holds the keys. Missing counts as no, raising as yes (the keys are then left alone).
local function HoldsKeys(module)
  if type(module) ~= "table" or not IsFunction(module.HoldsKeys) then return false end
  local ok, holds = pcall(module.HoldsKeys)
  return not ok or holds == true
end

function AHShared.IsGamepadStyle() return ModuleSays(ns.ControllerUI, "IsGamepadStyle") end

--- The Auction House has controller focus.
function AHShared.IsFocused() return ModuleSays(ns.TabSwitch, "IsControllerFocused", TABSWITCH_KEY) end

--- One of Sofabound's own windows holds the keys (open and focused, or placing).
local function OwnWindowHoldsKeys()
  return HoldsKeys(ns.RingEditor) or HoldsKeys(ns.SettingsWindow) or HoldsKeys(ns.WhatsNew)
end
AHShared.OwnWindowHoldsKeys = OwnWindowHoldsKeys

--- A failing read counts as shown.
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

--- Something that takes the window or its keys is up: Blizzard's Buy dialog (which also carries Sofabound's
--  buy confirmation), a Sofabound window, an AH popup or the multisell frame. The popup reads run last.
function AHShared.Blocked(buyDialog)
  return IsVisibleFrame(buyDialog) or OwnWindowHoldsKeys() or PopupShown()
end
