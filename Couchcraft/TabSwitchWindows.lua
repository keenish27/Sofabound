-- The windows that get controller bumper tab switching (spec 004). Each entry tells TabSwitch
-- how to find the window's tabs, which one is selected, and how to select one. Blizzard names
-- here are data, resolved at setup or call time; Blizzard's UI code is never copied here.
--
-- Rule for every entry: touch only the window's tab list, read its selected tab, and select a
-- tab the way a click does. No Blizzard method is hooked, replaced or called beyond that, and
-- no field is written on a Blizzard frame (Couchcraft only adds its own child frames).
local _, ns = ...

local ipairs, type = ipairs, type

local RegisterWindow = ns.TabSwitch.RegisterWindow

--- `tab`'s position in `tabs`, or nil.
local function IndexOf(tabs, tab)
  if type(tabs) ~= "table" then return nil end
  for i, candidate in ipairs(tabs) do
    if candidate == tab then return i end
  end
  return nil
end

---------------------------------------------------------------------------
-- Auction House (Blizzard_AuctionHouseUI, load-on-demand)
---------------------------------------------------------------------------
-- Tabs are PanelTemplates buttons in AuctionHouseFrame.Tabs (Buy, Sell, Auctions). PanelTemplates
-- keeps the selection as an index into that array (frame.selectedTab); the AH tabs have no IDs,
-- so the selected tab is matched by position, not by tab:GetID().
--
-- The AH always reopens on Buy. isSelected is read fresh on every press, so switching starts
-- from whichever tab is showing.
--
-- Selecting is tab:Click(): exactly what a mouse click on the tab runs, and nothing more. It's
-- only reachable from a bumper press, which TabSwitch ignores in combat.
RegisterWindow({
  key = "AuctionHouse",
  addon = "Blizzard_AuctionHouseUI",
  frameName = "AuctionHouseFrame",
  focus = "fcm",
  vertical = false,
  getTabs = function(window)
    return window.Tabs
  end,
  isSelected = function(window, tab)
    local getSelected = _G.PanelTemplates_GetSelectedTab
    if type(getSelected) ~= "function" then return false end
    local selected = getSelected(window)
    return selected ~= nil and IndexOf(window.Tabs, tab) == selected
  end,
  select = function(_, tab)
    if type(tab.Click) == "function" then tab:Click() end
  end,
})
