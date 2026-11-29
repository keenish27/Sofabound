-- The windows that get right-stick scrolling (spec 021). Each entry tells StickScroll which
-- Blizzard frame it is, its TabSwitch focus key, its setting, and which of its lists can scroll.
-- Blizzard names here are data, resolved at call time; Blizzard's UI code is never copied here.
--
-- Rule for every entry: the list resolver only reads frame fields to find the lists. It calls no
-- Blizzard method and writes nothing; StickScroll does the visibility check and the scrolling
-- (through the three ScrollBox methods it allows).
local _, ns = ...

local ipairs, type = ipairs, type

local RegisterWindow = ns.StickScroll.RegisterWindow

---------------------------------------------------------------------------
-- Auction House (Blizzard_AuctionHouseUI, load-on-demand)
---------------------------------------------------------------------------
-- Settings: SofaboundDB.ahStickScroll = { enabled = <bool> }, read from ns.db at call time and
-- never cached or replaced (the Settings page will hold a reference to it).
ns.DB_DEFAULTS.ahStickScroll = { enabled = true }

-- The main lists, in the order the spec picks them when the cursor isn't in a known list. Each is a
-- path of keys from AuctionHouseFrame (Blizzard_AuctionHouseUI, the export):
--  * BrowseResultsFrame.ItemList: Shared/Blizzard_AuctionHouseBrowseResultsFrame.xml:6
--  * CommoditiesBuyFrame.ItemList: Shared/Blizzard_AuctionHouseCommoditiesBuyFrame.xml:98
--  * ItemBuyFrame.ItemList: Shared/Blizzard_AuctionHouseItemBuyFrame.xml:44
--  * CommoditiesSellList, ItemSellList: Shared/Blizzard_AuctionHouseFrame.xml:147, :126
--  * AuctionsFrame.AllAuctionsList / ItemList / CommoditiesList / BidsList:
--    Mainline/Blizzard_AuctionHouseAuctionsFrame.xml:129, :155, :169, :143
-- The Auctions tab's SummaryList is left out (user decision, spec 021).
local AH_MAIN_LISTS = {
  { "BrowseResultsFrame", "ItemList" },
  { "CommoditiesBuyFrame", "ItemList" },
  { "ItemBuyFrame", "ItemList" },
  { "CommoditiesSellList" },
  { "ItemSellList" },
  { "AuctionsFrame", "AllAuctionsList" },
  { "AuctionsFrame", "ItemList" },
  { "AuctionsFrame", "CommoditiesList" },
  { "AuctionsFrame", "BidsList" },
}
-- Known, never a main list: the categories on the left (Shared/Blizzard_AuctionHouseFrame.xml:76).
local AH_EXTRA_LISTS = {
  { "CategoriesList" },
}
-- Each list has .ScrollBox (WowScrollBoxList) and .ScrollBar (MinimalScrollBar in the Mainline
-- family Forever loads: Mainline/Blizzard_AuctionHouseItemList.xml:61/68,
-- Mainline/Blizzard_AuctionHouseCategoriesList.xml:68/74).

--- The table at `path` under `root`, or nil when a step is missing or not a table.
local function Resolve(root, path)
  local node = root
  for _, key in ipairs(path) do
    if type(node) ~= "table" then return nil end
    node = node[key]
  end
  if type(node) ~= "table" then return nil end
  return node
end

--- The lists found under `window` for `paths`, in order; missing ones are skipped.
local function ResolveAll(window, paths)
  local found = {}
  for _, path in ipairs(paths) do
    local list = Resolve(window, path)
    if list then found[#found + 1] = list end
  end
  return found
end

RegisterWindow({
  key = "AuctionHouse",
  addon = "Blizzard_AuctionHouseUI",
  frameName = "AuctionHouseFrame",
  focusKey = "AuctionHouse", -- the Auction House entry in TabSwitchWindows.lua
  dbKey = "ahStickScroll",
  --- The setting. True before SavedVariables are loaded or when the table is missing.
  IsEnabled = function()
    local db = ns.db
    local settings = type(db) == "table" and db.ahStickScroll
    if type(settings) ~= "table" then return true end
    return settings.enabled ~= false
  end,
  Lists = function(window)
    return { main = ResolveAll(window, AH_MAIN_LISTS), extra = ResolveAll(window, AH_EXTRA_LISTS) }
  end,
})
