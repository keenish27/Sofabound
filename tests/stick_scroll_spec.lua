local wow = require("tests.wow_stubs")

describe("StickScroll registry, list picking and the ScrollBox step (spec 021 T2)", function()
  local ns, StickScroll

  local function AHEntry()
    for _, entry in ipairs(StickScroll.GetWindows()) do
      if entry.key == "AuctionHouse" then return entry end
    end
    return nil
  end

  local function FakeEntry(key, overrides)
    local entry = { key = key, frameName = "FakeFrame", focusKey = key, dbKey = "fake",
      IsEnabled = function() return true end, Lists = function() return { main = {} } end }
    for k, v in pairs(overrides or {}) do entry[k] = v end
    return entry
  end

  before_each(function()
    ns = wow.LoadAndInit()
    StickScroll = ns.StickScroll
  end)

  it("loads right after AHQuantityPicker (StickScroll first) and before Settings", function()
    local pos = {}
    for i, f in ipairs(wow.TocFiles()) do pos[f] = i end
    assert.equal(pos["AHBuyConfirm.lua"] + 1, pos["AHQuantityPicker.lua"])
    assert.equal(pos["AHQuantityPicker.lua"] + 1, pos["StickScroll.lua"])
    assert.equal(pos["StickScroll.lua"] + 1, pos["StickScrollWindows.lua"])
    assert.is_true(pos["ScrollList.lua"] < pos["StickScroll.lua"])
    assert.is_true(pos["StickScrollWindows.lua"] < pos["Settings.lua"])
  end)

  describe("registry (AC9)", function()
    it("has the Auction House entry", function()
      local entry = AHEntry()
      assert.truthy(entry)
      assert.equal("AuctionHouseFrame", entry.frameName)
      assert.equal("AuctionHouse", entry.focusKey)
      assert.equal("ahStickScroll", entry.dbKey)
      assert.equal("Blizzard_AuctionHouseUI", entry.addon)
      assert.is_function(entry.IsEnabled)
      assert.is_function(entry.Lists)
    end)

    it("a second window registers without changes to StickScroll, in registration order", function()
      local fake = FakeEntry("FakeWindow")
      StickScroll.RegisterWindow(fake)
      local windows = StickScroll.GetWindows()
      assert.equal(2, #windows)
      assert.equal("AuctionHouse", windows[1].key)
      assert.equal(fake, windows[2])
    end)

    it("GetWindows returns a new array each time", function()
      local a = StickScroll.GetWindows()
      a[1] = nil
      assert.truthy(StickScroll.GetWindows()[1])
      assert.are_not.equal(a, StickScroll.GetWindows())
    end)

    it("rejects bad entries at load time", function()
      local bad = {
        "not a table",
        FakeEntry("bad key"),
        FakeEntry("AuctionHouse"), -- duplicate
        FakeEntry("A", { frameName = 5 }),
        FakeEntry("B", { focusKey = "" }),
        FakeEntry("C", { dbKey = false }),
        FakeEntry("D", { addon = 1 }),
        FakeEntry("E", { IsEnabled = true }),
        FakeEntry("F", { Lists = "lists" }),
        FakeEntry("G", { IsBlocked = 1 }),
      }
      for _, entry in ipairs(bad) do
        assert.has_error(function() StickScroll.RegisterWindow(entry) end)
      end
      assert.equal(1, #StickScroll.GetWindows())
      StickScroll.RegisterWindow(FakeEntry("H", { IsBlocked = function() return false end }))
      assert.equal(2, #StickScroll.GetWindows())
    end)
  end)

  describe("defaults and IsEnabled (AC11 defaults part)", function()
    it("merges { enabled = true } for a new user and keeps an existing choice and table", function()
      assert.same({ enabled = true }, ns.db.ahStickScroll)
      local saved = { enabled = false }
      ns = wow.LoadAndInit({ savedVariables = { SofaboundDB = { ahStickScroll = saved } } })
      assert.equal(saved, ns.db.ahStickScroll)
      assert.is_false(saved.enabled)
      assert.is_false(ns.StickScroll.GetWindows()[1].IsEnabled())
    end)

    it("is true before init and when the table is missing or wrong; read at call time", function()
      ns = wow.LoadAddon()
      local entry = ns.StickScroll.GetWindows()[1]
      assert.is_true(entry.IsEnabled())
      ns = wow.LoadAndInit()
      entry = ns.StickScroll.GetWindows()[1]
      ns.db.ahStickScroll.enabled = false
      assert.is_false(entry.IsEnabled())
      ns.db.ahStickScroll.enabled = true
      assert.is_true(entry.IsEnabled())
      ns.db.ahStickScroll = "nonsense"
      assert.is_true(entry.IsEnabled())
      ns.db.ahStickScroll = nil
      assert.is_true(entry.IsEnabled())
    end)
  end)

  describe("the Auction House lists", function()
    it("main lists in spec order, the categories as the extra list", function()
      local ah = wow.MakeAuctionHouse()
      local lists = wow.MakeAuctionHouseLists(ah)
      local resolved = AHEntry().Lists(ah)
      local main = {}
      for i, name in ipairs({ "browse", "commoditiesBuy", "itemBuy", "commoditiesSell", "itemSell",
        "allAuctions", "auctionsItem", "auctionsCommodities", "bids" }) do
        main[i] = lists[name]
      end
      assert.same(main, resolved.main)
      for i, list in ipairs(main) do assert.equal(list, resolved.main[i]) end
      assert.equal(1, #resolved.extra)
      assert.equal(lists.categories, resolved.extra[1])
    end)

    it("skips missing paths quietly (AC12)", function()
      local ah = wow.MakeAuctionHouse()
      local resolved = AHEntry().Lists(ah)
      assert.same({ main = {}, extra = {} }, resolved)
      local lists = wow.MakeAuctionHouseLists(ah)
      ah.AuctionsFrame = "not a table"
      ah.CategoriesList = nil
      resolved = AHEntry().Lists(ah)
      assert.equal(5, #resolved.main)
      assert.equal(lists.itemSell, resolved.main[5])
      assert.same({}, resolved.extra)
    end)
  end)

  describe("BlizzardScrolling (AC8 signal part)", function()
    it("is false without the smart-navigation object", function()
      assert.is_nil(_G.SmartNavigation)
      assert.is_false(StickScroll.BlizzardScrolling())
    end)

    it("is true only for rightStickScrolling == true", function()
      wow.MakeSmartNavigation()
      assert.is_false(StickScroll.BlizzardScrolling()) -- Blizzard's start value is false
      wow.SetSmartNavigationScrolling(true)
      assert.is_true(StickScroll.BlizzardScrolling())
      for _, value in ipairs({ false, "true", 1, {} }) do
        wow.SetSmartNavigationScrolling(value)
        assert.is_false(StickScroll.BlizzardScrolling(), tostring(value))
      end
      wow.SetSmartNavigationScrolling(nil)
      assert.is_false(StickScroll.BlizzardScrolling())
    end)

    it("is false for an object without the field, a non-table, or one that errors", function()
      _G.SmartNavigation = {}
      assert.is_false(StickScroll.BlizzardScrolling())
      _G.SmartNavigation = 5
      assert.is_false(StickScroll.BlizzardScrolling())
      _G.SmartNavigation = setmetatable({}, { __index = function() error("boom") end })
      assert.is_false(StickScroll.BlizzardScrolling())
    end)

    it("reads only the field: no call, no write", function()
      wow.MakeSmartNavigation()
      wow.SetSmartNavigationScrolling(true)
      StickScroll.BlizzardScrolling()
      assert.same({ "rightStickScrolling" }, wow.smartNavigationReads)
      assert.same({}, wow.smartNavigationCalls)
      assert.same({}, wow.smartNavigationWrites)
    end)
  end)

  describe("CurrentButton", function()
    it("returns Blizzard's cursor button through GetCurrentButton only", function()
      wow.MakeSmartNavigation()
      assert.is_nil(StickScroll.CurrentButton())
      local button = CreateFrame("Button")
      wow.SetSmartNavigationButton(button)
      assert.equal(button, StickScroll.CurrentButton())
      for _, key in ipairs(wow.smartNavigationReads) do assert.equal("GetCurrentButton", key) end
      assert.same({}, wow.smartNavigationCalls)
      assert.same({}, wow.smartNavigationWrites)
    end)

    it("is nil when the object or method is missing, the call errors, or the answer isn't a table", function()
      assert.is_nil(StickScroll.CurrentButton())
      _G.SmartNavigation = {}
      assert.is_nil(StickScroll.CurrentButton())
      _G.SmartNavigation = { GetCurrentButton = function() error("boom") end }
      assert.is_nil(StickScroll.CurrentButton())
      _G.SmartNavigation = { GetCurrentButton = function() return "button" end }
      assert.is_nil(StickScroll.CurrentButton())
    end)
  end)

  describe("PickTarget (AC2 pick part, AC3, AC12)", function()
    local ah, lists, entry

    local MAIN = { "browse", "commoditiesBuy", "itemBuy", "commoditiesSell", "itemSell", "allAuctions",
      "auctionsItem", "auctionsCommodities", "bids" }

    local function HideAll()
      for _, name in ipairs(wow.AUCTION_HOUSE_LIST_NAMES) do
        local list = lists[name]
        list:Hide()
        if list:GetParent() ~= ah then list:GetParent():Hide() end
      end
    end

    local function ShowOnly(...)
      HideAll()
      for _, name in ipairs({ ... }) do wow.SetAuctionHouseListShown(lists[name], true) end
    end

    before_each(function()
      ah = wow.MakeAuctionHouse()
      lists = wow.MakeAuctionHouseLists(ah)
      wow.MakeSmartNavigation()
      entry = AHEntry()
      ShowOnly("browse", "categories")
    end)

    it("the cursor in the categories list picks the categories", function()
      wow.SetSmartNavigationButton(lists.categories.rows[2])
      assert.equal(lists.categories, StickScroll.PickTarget(entry))
    end)

    it("the cursor in the browse results picks the results", function()
      wow.SetSmartNavigationButton(lists.browse.rows[1])
      assert.equal(lists.browse, StickScroll.PickTarget(entry))
    end)

    it("the cursor on a list's ScrollBox or on the list frame itself picks that list", function()
      wow.SetSmartNavigationButton(lists.categories.ScrollBox)
      assert.equal(lists.categories, StickScroll.PickTarget(entry))
      wow.SetSmartNavigationButton(CreateFrame("Button", nil, lists.categories))
      assert.equal(lists.categories, StickScroll.PickTarget(entry))
    end)

    it("no cursor, no smart navigation, or a cursor in an unknown frame falls back to the main list", function()
      assert.equal(lists.browse, StickScroll.PickTarget(entry))
      wow.SetSmartNavigationButton(CreateFrame("Button", nil, ah))
      assert.equal(lists.browse, StickScroll.PickTarget(entry))
      wow.SetSmartNavigationButton(CreateFrame("Button"))
      assert.equal(lists.browse, StickScroll.PickTarget(entry))
      _G.SmartNavigation = nil
      assert.equal(lists.browse, StickScroll.PickTarget(entry))
    end)

    it("a hidden known list holding the cursor falls back to the main list", function()
      wow.SetSmartNavigationButton(lists.categories.rows[1])
      lists.categories:Hide()
      assert.equal(lists.browse, StickScroll.PickTarget(entry))
    end)

    it("the fallback is the first visible main list, each position in spec order", function()
      for i, name in ipairs(MAIN) do
        local shown = {}
        for j = i, #MAIN do shown[#shown + 1] = MAIN[j] end
        ShowOnly(unpack(shown))
        assert.equal(lists[name], StickScroll.PickTarget(entry), name)
        ShowOnly(name)
        assert.equal(lists[name], StickScroll.PickTarget(entry), name .. " alone")
      end
    end)

    it("the categories are never the fallback; no visible list → nil, no error (AC3)", function()
      ShowOnly("categories")
      assert.is_nil(StickScroll.PickTarget(entry))
      HideAll()
      assert.is_nil(StickScroll.PickTarget(entry))
    end)

    it("is nil when the Auction House is hidden or missing", function()
      ah:Hide()
      assert.is_nil(StickScroll.PickTarget(entry))
      ah:Show()
      _G.AuctionHouseFrame = nil
      assert.is_nil(StickScroll.PickTarget(entry))
    end)

    it("skips a list whose ScrollBox is missing or lacks a method (AC12)", function()
      ShowOnly("browse", "itemSell")
      lists.browse.ScrollBox.SetScrollPercentage = nil
      assert.equal(lists.itemSell, StickScroll.PickTarget(entry))
      lists.itemSell.ScrollBox = nil
      assert.is_nil(StickScroll.PickTarget(entry))
    end)

    it("stops at the depth cap and on a parent loop or a failing GetParent", function()
      local frame = lists.categories.ScrollBox
      for _ = 1, StickScroll.MAX_PARENT_DEPTH do frame = CreateFrame("Button", nil, frame) end
      wow.SetSmartNavigationButton(frame) -- the ScrollBox is 31 steps up: past the cap
      assert.equal(lists.browse, StickScroll.PickTarget(entry))
      wow.SetSmartNavigationButton(frame:GetParent()) -- exactly at the cap
      assert.equal(lists.categories, StickScroll.PickTarget(entry))
      local loop = { GetParent = function(self) return self end }
      wow.SetSmartNavigationButton(loop)
      assert.equal(lists.browse, StickScroll.PickTarget(entry))
      wow.SetSmartNavigationButton({ GetParent = function() error("boom") end })
      assert.equal(lists.browse, StickScroll.PickTarget(entry))
      wow.SetSmartNavigationButton({ GetParent = "no" })
      assert.equal(lists.browse, StickScroll.PickTarget(entry))
    end)

    it("is nil for a bad entry or a Lists that errors or returns junk", function()
      assert.is_nil(StickScroll.PickTarget(nil))
      assert.is_nil(StickScroll.PickTarget(FakeEntry("X", { frameName = "AuctionHouseFrame",
        Lists = function() error("boom") end })))
      assert.is_nil(StickScroll.PickTarget(FakeEntry("Y", { frameName = "AuctionHouseFrame",
        Lists = function() return "junk" end })))
      assert.is_nil(StickScroll.PickTarget(FakeEntry("Z", { frameName = "AuctionHouseFrame",
        Lists = function() return { main = { 1, "two" } } end })))
    end)

    it("only ever reads GetCurrentButton from smart navigation", function()
      wow.SetSmartNavigationButton(lists.categories.rows[1])
      StickScroll.PickTarget(entry)
      assert.same({ "GetCurrentButton" }, wow.smartNavigationReads)
      assert.same({}, wow.smartNavigationCalls)
      assert.same({}, wow.smartNavigationWrites)
    end)
  end)

  describe("StepList (AC1 step part, AC3, AC12)", function()
    local list, box

    before_each(function()
      local ah = wow.MakeAuctionHouse()
      list = wow.MakeAuctionHouseLists(ah).browse
      box = list.ScrollBox
      wow.SetListScroll(list, 1000, 500)
    end)

    it("range 1000, offset 500, y 0.5, speed 800, elapsed 0.1 → SetScrollPercentage(0.46)", function()
      assert.is_true(StickScroll.StepList(list, 0.5, 800, 0.1))
      assert.equal(1, #box.percentageCalls)
      assert.near(0.46, box.percentageCalls[1].percentage, 1e-9)
      assert.is_nil(box.percentageCalls[1].noInterpolation) -- one argument, as Blizzard's smart navigation
      assert.near(460, box:GetDerivedScrollOffset(), 1e-6)
    end)

    it("stick up (y > 0) moves towards 0, stick down away from it", function()
      StickScroll.StepList(list, -0.5, 800, 0.1)
      assert.near(0.54, box.percentageCalls[1].percentage, 1e-9)
    end)

    it("clamps at 0 and 1", function()
      wow.SetListScroll(list, 1000, 10)
      assert.is_true(StickScroll.StepList(list, 1, 800, 0.1))
      assert.equal(0, box.percentageCalls[1].percentage)
      wow.SetListScroll(list, 1000, 990)
      assert.is_true(StickScroll.StepList(list, -1, 800, 0.1))
      assert.equal(1, box.percentageCalls[2].percentage)
    end)

    it("no call when the offset wouldn't change (at an end, or y = 0)", function()
      wow.SetListScroll(list, 1000, 0)
      assert.is_false(StickScroll.StepList(list, 1, 800, 0.1))
      wow.SetListScroll(list, 1000, 1000)
      assert.is_false(StickScroll.StepList(list, -1, 800, 0.1))
      wow.SetListScroll(list, 1000, 500)
      assert.is_false(StickScroll.StepList(list, 0, 800, 0.1))
      assert.same({}, box.percentageCalls)
    end)

    it("no call for range 0 or a range that isn't a plain number above 0 (AC3)", function()
      local secret = {}
      _G.issecretvalue = function(v) return v == secret end
      for _, range in ipairs({ 0, -5, "100", 0 / 0, math.huge, secret, false }) do
        box.range = range
        box.offsetOverride = 0
        assert.is_false(StickScroll.StepList(list, 1, 800, 0.1), tostring(range))
      end
      box.range = nil
      assert.is_false(StickScroll.StepList(list, 1, 800, 0.1))
      assert.same({}, box.percentageCalls)
    end)

    it("no call for an offset that isn't a plain number", function()
      local secret = {}
      _G.issecretvalue = function(v) return v == secret end
      for _, offset in ipairs({ "5", 0 / 0, math.huge, secret, false }) do
        box.offsetOverride = offset
        assert.is_false(StickScroll.StepList(list, 1, 800, 0.1))
      end
      assert.same({}, box.percentageCalls)
    end)

    it("missing list, ScrollBox or method, or a method that errors → false, no error (AC12)", function()
      assert.is_false(StickScroll.StepList(nil, 1, 800, 0.1))
      assert.is_false(StickScroll.StepList({}, 1, 800, 0.1))
      assert.is_false(StickScroll.StepList({ ScrollBox = "box" }, 1, 800, 0.1))
      for _, method in ipairs({ "GetDerivedScrollRange", "GetDerivedScrollOffset", "SetScrollPercentage" }) do
        local saved = box[method]
        box[method] = nil
        assert.is_false(StickScroll.StepList(list, 1, 800, 0.1), method)
        box[method] = function() error("boom") end
        assert.is_false(StickScroll.StepList(list, 1, 800, 0.1), method .. " errors")
        box[method] = saved
      end
    end)

    it("reads nothing on the ScrollBox but the three methods, and nothing on the list but ScrollBox", function()
      local reads = {}
      local methods = {
        GetDerivedScrollRange = function() return 1000 end,
        GetDerivedScrollOffset = function() return 500 end,
        SetScrollPercentage = function() end,
      }
      local proxyBox = setmetatable({}, {
        __index = function(_, k)
          reads[#reads + 1] = "box." .. k
          return methods[k]
        end,
        __newindex = function(_, k) error("wrote box." .. k) end,
      })
      local proxyList = setmetatable({}, { __index = function(_, k)
        reads[#reads + 1] = "list." .. k
        if k == "ScrollBox" then return proxyBox end
      end, __newindex = function(_, k) error("wrote list." .. k) end })
      assert.is_true(StickScroll.StepList(proxyList, 0.5, 800, 0.1))
      for _, key in ipairs(reads) do
        assert.truthy(key == "list.ScrollBox" or key == "box.GetDerivedScrollRange"
          or key == "box.GetDerivedScrollOffset" or key == "box.SetScrollPercentage", key)
      end
    end)

    it("nothing is cached between steps: the next step reads the new range and offset", function()
      StickScroll.StepList(list, 0.5, 800, 0.1)
      wow.SetListScroll(list, 2000, 1000)
      StickScroll.StepList(list, 0.5, 800, 0.1)
      assert.near(960 / 2000, box.percentageCalls[2].percentage, 1e-9)
    end)
  end)
end)
