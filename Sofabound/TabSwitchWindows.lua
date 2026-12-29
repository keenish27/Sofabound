-- The windows that get controller bumper tab switching (spec 004). Each entry tells TabSwitch
-- how to find the window's tabs, which one is selected, and which Blizzard button selects a tab
-- (clickTarget). displayName labels the window's checkbox in the Settings window.
-- Blizzard names here are data, resolved at setup or call time; Blizzard's UI
-- code is never copied here.
--
-- Rule for every entry: only read the window's tab list and its selected tab, and name the
-- button whose own click handler selects a tab. Sofabound never calls that button, a Blizzard
-- tab function or any other Blizzard method: the tab is clicked by Blizzard's secure action code
-- from the bumper press (TabSwitch, spec 004 AC15). No field is written on a Blizzard frame
-- (Sofabound only adds its own icon frames under the window). To hear about tab changes, an
-- entry's onSetup may hook a Blizzard method with hooksecurefunc; it never replaces one.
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
  displayName = "Auction House",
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

---------------------------------------------------------------------------
-- Communities (Blizzard_Communities)
---------------------------------------------------------------------------
-- The tabs are CheckButtons on the right edge of CommunitiesFrame, top to bottom: Chat, Roster,
-- Guild Benefits, Guild Info, Guild Play Settings. They aren't PanelTemplates tabs: Blizzard
-- shows only the ones that apply (the guild tabs only for a guild) and checks the current one
-- whenever it updates the tabs, so the checked state is the selection.
--
-- Each tab is its own click target: its OnClick script checks the tab and switches the window's
-- display mode, and Chat's keeps its extra rules (Shift opens the social settings; chat that's
-- muted or disabled just stays unchecked). The secure click runs exactly that, as a mouse click
-- would. The selected tab is never a target, so a click never unchecks the current tab.
--
-- Focus: CommunitiesFrame has FocusGamepad/UnfocusGamepad, which TabSwitch hooks with
-- hooksecurefunc ("methods"). onSetup also hooks UpdateCommunitiesTabs (hook only, never
-- replaced), so the icons and click targets follow the tabs when the community or guild
-- changes; the refresh does nothing in combat.
local COMMUNITIES_TABS = { "ChatTab", "RosterTab", "GuildBenefitsTab", "GuildInfoTab", "GuildPreferredPlaySettingsTab" }

RegisterWindow({
  key = "Communities",
  displayName = "Communities",
  addon = "Blizzard_Communities",
  frameName = "CommunitiesFrame",
  focus = "methods",
  vertical = true,
  getTabs = function(window)
    local tabs = {}
    for _, key in ipairs(COMMUNITIES_TABS) do
      local tab = window[key]
      if type(tab) == "table" then tabs[#tabs + 1] = tab end
    end
    return tabs
  end,
  isSelected = function(_, tab)
    return type(tab.GetChecked) == "function" and tab:GetChecked() and true or false
  end,
  clickTarget = function(_, tab)
    return tab
  end,
  onSetup = function(window, refresh)
    if type(window.UpdateCommunitiesTabs) == "function" then
      hooksecurefunc(window, "UpdateCommunitiesTabs", function() refresh() end)
    end
  end,
})

---------------------------------------------------------------------------
-- Options (Blizzard_Settings_Shared, loaded before Sofabound)
---------------------------------------------------------------------------
-- While the window waits for a key to bind, its input blocker is shown and neither side has a click
-- target, so LB and RB can be bound. Without a readable blocker that can't be kept: skip the window.
local function CanRead(frame, method)
  return type(frame) == "table" and type(frame[method]) == "function"
end

RegisterWindow({
  key = "Options",
  displayName = "Options",
  addon = "Blizzard_Settings_Shared",
  frameName = "SettingsPanel",
  focus = "fcm",
  vertical = false,
  getTabs = function(window)
    local game, addOns = window.GameTab, window.AddOnsTab
    if not (CanRead(game, "IsSelected") and CanRead(addOns, "IsSelected")
      and CanRead(window.InputBlocker, "IsShown")) then
      return nil
    end
    return { game, addOns }
  end,
  isSelected = function(_, tab)
    return tab:IsSelected()
  end,
  clickTarget = function(window, tab)
    if window.InputBlocker:IsShown() then return nil end
    return tab
  end,
})
