-- The windows that get controller bumper tab switching (spec 004). Each entry tells TabSwitch
-- how to find the window's tabs, which one is selected, and which Blizzard button selects a tab
-- (clickTarget). Blizzard names here are data, resolved at setup or call time; Blizzard's UI
-- code is never copied here.
--
-- Rule for every entry: only read the window's tab list and its selected tab, and name the
-- button whose own click handler selects a tab. Couchcraft never calls that button, a Blizzard
-- tab function or any other Blizzard method: the tab is clicked by Blizzard's secure action code
-- from the bumper press (TabSwitch, spec 004 AC15). No field is written on a Blizzard frame
-- (Couchcraft only adds its own icon frames under the window).
local _, ns = ...

local ipairs, type = ipairs, type

local RegisterWindow = ns.TabSwitch.RegisterWindow

--- The window's selected PanelTemplates tab (an index or ID, as the window stores it), or nil.
--  Uses PanelTemplates_GetSelectedTab when it exists, else the selectedTab field it reads.
local function SelectedTab(window)
  local getSelected = _G.PanelTemplates_GetSelectedTab
  if type(getSelected) == "function" then return getSelected(window) end
  return window.selectedTab
end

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
-- The tabs are Buttons (AuctionHouseFrameTabTemplate inherits PanelTabButtonTemplate in the
-- Mainline family Forever loads), so each tab is its own click target: the secure click runs
-- exactly what a mouse click on the tab runs.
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
    local selected = SelectedTab(window)
    return selected ~= nil and IndexOf(window.Tabs, tab) == selected
  end,
  clickTarget = function(_, tab)
    return tab
  end,
})
