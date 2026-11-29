-- The windows that get right-stick scrolling (specs 021, 022). Each entry tells StickScroll which
-- Blizzard frame it is, its TabSwitch focus key, its setting, and which of its scroll targets can
-- scroll. Blizzard names here are data, resolved at call time; Blizzard's UI code is never copied
-- here.
--
-- Rules for every entry:
--  * The resolver (Lists) only reads frame fields to build the scroll targets, new tables on every
--    call: { container = <frame>, scroll = <scroll object>, bar = <scroll bar>, kind = "ScrollBox" |
--    "ScrollFrame" | "ScrollingMessageFrame" } (StickScroll.lua's header explains the kinds). It
--    calls no Blizzard method and writes nothing; StickScroll does the kind and visibility checks,
--    registers the picked target's scroll object with Blizzard's smart navigation (Blizzard then
--    scrolls it) and draws the hint. A ScrollBox and its bar are read only as list.ScrollBox and
--    list.ScrollBar (tests/static_spec.lua).
--  * The modal check (IsBlocked) asks Sofabound's own modules only, through their read-only getters,
--    each guarded when the module or getter is missing (missing counts as "not shown"). It never
--    reads Blizzard's modal frames itself.
--  * No hooks, no bindings, no Auction House API, no Blizzard controller state here. Show/close comes
--    from the game events named in the entry (registered by StickScroll under pcall).
--  * The combat and taint rules and the manual checks (AC8, AC13) are in StickScroll.lua's header.
local _, ns = ...

local ipairs, pcall, type = ipairs, pcall, type

local RegisterWindow = ns.StickScroll.RegisterWindow

---------------------------------------------------------------------------
-- Settings, shared by every window
---------------------------------------------------------------------------
-- Spec 022: SofaboundDB.stickScroll = { enabled = <bool>, windows = { <key> = <bool> } }.
-- `enabled` is the master switch and windows[key] is each window's own switch; a window scrolls only
-- when both are on. Read from ns.db at call time and never cached or replaced (the Settings page
-- holds references to both tables).
ns.DB_DEFAULTS.stickScroll = { enabled = true, windows = { AuctionHouse = true, Communities = true } }

--- One-time upgrade of spec 021's SofaboundDB.ahStickScroll = { enabled = <bool> } (spec 022 AC11).
--  Runs on the raw saved table before the defaults are merged (ns.OnBeforeMerge), so a missing
--  stickScroll really means the player never had one. Only an explicit `enabled == false` carries
--  over, as the Auction House child; anything else (true, missing, junk) leaves the default on, and
--  an existing stickScroll is never touched. ahStickScroll is always removed, so a second run does
--  nothing. Pure: touches only `db`.
local function MigrateStickScroll(db)
  if type(db) ~= "table" then return end
  local old = db.ahStickScroll
  if db.stickScroll == nil and type(old) == "table" and old.enabled == false then
    -- The merge fills in `enabled` and the other windows.
    db.stickScroll = { windows = { AuctionHouse = false } }
  end
  db.ahStickScroll = nil
end

ns.OnBeforeMerge(MigrateStickScroll)

--- True when the master switch and window `key`'s switch are both on. A missing ns.db, a missing
--  or broken stickScroll or windows table counts as on (as before SavedVariables load).
local function WindowEnabled(key)
  local db = ns.db
  local settings = type(db) == "table" and db.stickScroll
  if type(settings) ~= "table" then return true end
  if settings.enabled == false then return false end
  local windows = settings.windows
  if type(windows) ~= "table" then return true end
  return windows[key] ~= false
end

-- Exposed for tests. Named without "Scroll": the static checks reserve capitalised Scroll names here.
ns.StickSettings = { MigrateSaved = MigrateStickScroll, WindowEnabled = WindowEnabled }

---------------------------------------------------------------------------
-- Auction House (Blizzard_AuctionHouseUI, load-on-demand)
---------------------------------------------------------------------------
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
-- Mainline/Blizzard_AuctionHouseCategoriesList.xml:68/74), so each becomes a "ScrollBox" target
-- whose container is the list frame itself.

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

--- A new "ScrollBox" target for `list`: the list is the container, its ScrollBox the scroll object
--  and its ScrollBar the bar (both read here, at call time; StickScroll checks them).
local function BoxTarget(list)
  return { container = list, scroll = list.ScrollBox, bar = list.ScrollBar, kind = "ScrollBox" }
end

--- The ScrollBox targets of the lists found under `window` for `paths`, in order; missing lists are
--  skipped.
local function ResolveAll(window, paths)
  local found = {}
  for _, path in ipairs(paths) do
    local list = Resolve(window, path)
    if list then found[#found + 1] = BoxTarget(list) end
  end
  return found
end

--- True when module[getter]() answers exactly true. A missing module or getter, or one that raises,
--  counts as false ("not shown").
local function ModuleSays(module, getter)
  if type(module) ~= "table" or type(module[getter]) ~= "function" then return false end
  local ok, answer = pcall(module[getter])
  return ok and answer == true
end

RegisterWindow({
  key = "AuctionHouse",
  -- Load-on-demand: StickScroll sets the window up when this addon loads (or at init if it already
  -- has).
  addon = "Blizzard_AuctionHouseUI",
  -- The AH open/close events (Blizzard_Game/Mainline/EventRouting.lua:12/14,
  -- Blizzard_APIDocumentationGenerated/AuctionHouseDocumentation.lua). AUCTION_HOUSE_SHOW comes
  -- before the load-on-demand addon loads on the first visit.
  openEvent = "AUCTION_HOUSE_SHOW",
  closeEvent = "AUCTION_HOUSE_CLOSED",
  frameName = "AuctionHouseFrame",
  focusKey = "AuctionHouse", -- the Auction House entry in TabSwitchWindows.lua
  displayName = "Auction House", -- its child checkbox on the Settings page (spec 022)
  -- The SofaboundDB table holding the setting; this window's own switch is stickScroll.windows[key]
  -- under the master stickScroll.enabled.
  dbKey = "stickScroll",
  --- The setting: master and this window's switch both on. True before SavedVariables are loaded or
  --  when the tables are missing.
  IsEnabled = function()
    return WindowEnabled("AuctionHouse")
  end,
  Lists = function(window)
    return { main = ResolveAll(window, AH_MAIN_LISTS), extra = ResolveAll(window, AH_EXTRA_LISTS) }
  end,
  --- Modal: Blizzard's Buy dialog is visible (whatever spec 006's setting says; user decision, spec
  --  021) or Sofabound's quantity picker (spec 020) is open. Read at call time through the modules.
  IsBlocked = function()
    return ModuleSays(ns.AHBuyConfirm, "IsDialogVisible") or ModuleSays(ns.AHQuantityPicker, "IsOpen")
  end,
})
