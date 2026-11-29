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
      for _, range in ipairs({ 0, 0.01, 0.005, -5, "100", 0 / 0, math.huge, secret, false }) do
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

---------------------------------------------------------------------------
-- T3: activation, the stick, release paths and the hint
---------------------------------------------------------------------------
describe("StickScroll wiring (spec 021 T3)", function()
  local ns, StickScroll, ah, lists
  local HINT_ATLAS = "gamepad-xbox1-stick-updown-flat-normal"

  local function Init() wow.FireEvent("ADDON_LOADED", wow.ADDON_NAME) end

  --- The first AH visit: AUCTION_HOUSE_SHOW, then the load-on-demand addon loads.
  local function LoadAuctionHouse(prepare)
    ah = wow.MakeAuctionHouse()
    lists = wow.MakeAuctionHouseLists(ah)
    if prepare then prepare(ah, lists) end
    wow.loadedAddOns.Blizzard_AuctionHouseUI = true
    wow.FireEvent("AUCTION_HOUSE_SHOW")
    wow.FireEvent("ADDON_LOADED", "Blizzard_AuctionHouseUI")
  end

  local function ShowOnly(...)
    for _, name in ipairs(wow.AUCTION_HOUSE_LIST_NAMES) do
      local list = lists[name]
      list:Hide()
      if list:GetParent() ~= ah then list:GetParent():Hide() end
    end
    for _, name in ipairs({ ... }) do wow.SetAuctionHouseListShown(lists[name], true) end
  end

  local function Focus() wow.SetGamepadFocus(ah, true) end
  local function Frame() return StickScroll.GetStickFrame("AuctionHouse") end
  local function Hint() return StickScroll.GetHint("AuctionHouse") end
  local function Active() return StickScroll.IsActive("AuctionHouse") end
  local function Calls(name) return lists[name].ScrollBox.percentageCalls end

  local function EnterCombat()
    wow.FireEvent("PLAYER_REGEN_DISABLED")
    wow.inCombat = true
  end

  local function LeaveCombat()
    wow.inCombat = false
    wow.FireEvent("PLAYER_REGEN_ENABLED")
  end

  local function Poll() wow.AdvanceTime(StickScroll.POLL_INTERVAL + 0.01) end

  local function AssertReleased(message)
    local frame = Frame()
    assert.is_false(Active(), message)
    assert.is_false(frame:IsGamePadStickEnabled(), message)
    assert.is_nil(frame.scripts.OnUpdate, message)
    assert.is_nil(frame.scripts.OnGamePadStick, message)
    assert.is_false(frame:IsShown(), message)
    assert.is_false(Hint():IsVisible(), message)
    assert.is_true(wow.FireGamePadStick("Camera", 0, 1), message) -- the camera turns again
  end

  local function AssertActive(message)
    local frame = Frame()
    assert.is_true(Active(), message)
    assert.is_true(frame:IsShown(), message)
    assert.is_true(frame:IsGamePadStickEnabled(), message)
    assert.is_function(frame.scripts.OnGamePadStick, message)
  end

  before_each(function()
    ns = wow.LoadAddon()
    StickScroll = ns.StickScroll
    wow.InstallGamepadUI()
    wow.SetInputStyle("Gamepad")
    wow.MakeSmartNavigation()
    wow.knownAtlases[HINT_ATLAS] = true
    Init()
    LoadAuctionHouse()
    ShowOnly("browse", "categories")
    wow.SetListScroll(lists.browse, 1000, 500)
    wow.SetListScroll(lists.categories, 400, 200)
  end)

  describe("setup", function()
    it("sets up when Blizzard_AuctionHouseUI loads: hidden, unnamed, unprotected stick frame on UIParent", function()
      assert.equal("done", StickScroll.GetStatus("AuctionHouse"))
      local frame = Frame()
      assert.is_nil(frame.name)
      assert.equal(_G.UIParent, frame:GetParent())
      assert.is_false(frame.protected == true)
      assert.is_false(frame:IsShown())
      assert.is_false(frame:IsMouseEnabled())
      assert.is_false(frame:IsGamePadStickEnabled())
      local hint = Hint()
      assert.is_nil(hint.name)
      assert.equal(frame, hint:GetParent())
      assert.is_false(hint:IsMouseEnabled())
      assert.equal(ns.ScrollList.HINT_SIZE, hint:GetWidth())
      assert.is_false(hint:IsShown())
    end)

    it("is not set up before the AH addon loads; calls are harmless", function()
      ns = wow.LoadAddon()
      ns.StickScroll.SettingsChanged()
      Init()
      assert.is_nil(ns.StickScroll.GetStatus("AuctionHouse"))
      ns.StickScroll.SettingsChanged()
      wow.FireEvent("PLAYER_REGEN_DISABLED")
      wow.FireEvent("PLAYER_REGEN_ENABLED")
      wow.FireEvent("AUCTION_HOUSE_SHOW")
      wow.FireEvent("AUCTION_HOUSE_CLOSED")
      assert.is_nil(ns.StickScroll.GetStickFrame("AuctionHouse"))
      assert.is_false(ns.StickScroll.IsPolling())
    end)

    it("sets up from initialization when the AH addon is already loaded (the entry's addon field)", function()
      ns = wow.LoadAddon()
      wow.InstallGamepadUI()
      ah = wow.MakeAuctionHouse()
      wow.loadedAddOns.Blizzard_AuctionHouseUI = true
      Init()
      assert.equal("done", ns.StickScroll.GetStatus("AuctionHouse"))
    end)

    it("ignores other addons loading; sets up only once", function()
      local frame = Frame()
      wow.FireEvent("ADDON_LOADED", "Blizzard_AuctionHouseUI")
      assert.equal(frame, Frame())
      ns = wow.LoadAddon()
      Init()
      wow.MakeAuctionHouse()
      wow.FireEvent("ADDON_LOADED", "Blizzard_Collections")
      assert.is_nil(ns.StickScroll.GetStatus("AuctionHouse"))
    end)

    it("waits for the end of combat to set up", function()
      ns = wow.LoadAddon()
      wow.InstallGamepadUI()
      Init()
      ah = wow.MakeAuctionHouse()
      EnterCombat()
      wow.FireEvent("ADDON_LOADED", "Blizzard_AuctionHouseUI")
      assert.is_nil(ns.StickScroll.GetStatus("AuctionHouse"))
      LeaveCombat()
      assert.equal("done", ns.StickScroll.GetStatus("AuctionHouse"))
    end)

    it("is skipped quietly when the AH frame or a shared piece is missing (AC12)", function()
      ns = wow.LoadAddon()
      Init()
      wow.FireEvent("ADDON_LOADED", "Blizzard_AuctionHouseUI") -- no AuctionHouseFrame
      assert.equal("skipped", ns.StickScroll.GetStatus("AuctionHouse"))
      assert.is_nil(ns.StickScroll.GetStickFrame("AuctionHouse"))
      ns.StickScroll.SettingsChanged()
      wow.FireEvent("AUCTION_HOUSE_SHOW")
      Poll()

      ns = wow.LoadAddon()
      ns.ScrollList.NewStickDriver = nil
      Init()
      wow.MakeAuctionHouse()
      wow.FireEvent("ADDON_LOADED", "Blizzard_AuctionHouseUI")
      assert.equal("skipped", ns.StickScroll.GetStatus("AuctionHouse"))

      ns = wow.LoadAddon()
      Init()
      wow.MakeAuctionHouse()
      local createFrame = _G.CreateFrame
      _G.CreateFrame = function() error("boom") end
      wow.FireEvent("ADDON_LOADED", "Blizzard_AuctionHouseUI")
      _G.CreateFrame = createFrame
      assert.equal("skipped", ns.StickScroll.GetStatus("AuctionHouse"))
    end)
  end)

  describe("Evaluate conditions (AC5, AC8)", function()
    it("active only when every condition holds", function()
      assert.is_false(Active()) -- no focus yet
      Focus()
      AssertActive()
    end)

    local cases = {
      { "AH hidden", function() ah:Hide() end, function() ah:Show() end },
      { "focus lost", function() wow.SetGamepadFocus(ah, false) end, function() Focus() end },
      { "mouse mode", function()
        wow.SetInputStyle("Mkb")
        wow.FireEvent("INPUT_DEVICE_INTERFACE_TRANSITION")
      end, function()
        wow.SetInputStyle("Gamepad")
        wow.FireEvent("INPUT_DEVICE_INTERFACE_TRANSITION")
        Focus()
      end },
      { "setting off", function()
        ns.db.ahStickScroll.enabled = false
        StickScroll.SettingsChanged()
      end, function()
        ns.db.ahStickScroll.enabled = true
        StickScroll.SettingsChanged()
      end },
      { "Buy dialog visible", function() ah.BuyDialog:Show() end, function() ah.BuyDialog:Hide() end },
      { "Buy dialog visible with spec 006 switched off", function()
        ns.db.ahBuyConfirm.enabled = false
        ah.BuyDialog:Show()
      end, function() ah.BuyDialog:Hide() end },
      { "quantity picker open", function()
        ns.AHQuantityPicker.IsOpen = function() return true end
      end, function()
        ns.AHQuantityPicker.IsOpen = function() return false end
      end },
      { "Blizzard's stick scrolling running (AC8)", function() wow.SetSmartNavigationScrolling(true) end,
        function() wow.SetSmartNavigationScrolling(false) end },
    }
    for _, case in ipairs(cases) do
      it("releases on " .. case[1] .. " (by the next poll at the latest) and re-attaches once it clears", function()
        Focus()
        AssertActive()
        case[2]()
        Poll()
        AssertReleased(case[1])
        case[3]()
        Poll()
        AssertActive(case[1] .. " cleared")
      end)
    end

    it("focus loss, mouse mode and the setting release at once, without waiting for the poll", function()
      Focus()
      wow.SetGamepadFocus(ah, false)
      AssertReleased("focus")
      Focus()
      AssertActive()
      wow.SetInputStyle("Mkb")
      wow.FireEvent("INPUT_DEVICE_INTERFACE_TRANSITION")
      AssertReleased("mouse")
      wow.SetInputStyle("Gamepad")
      wow.FireEvent("GAME_PAD_ACTIVE_CHANGED", true)
      Focus()
      AssertActive()
      ns.db.ahStickScroll.enabled = false
      StickScroll.SettingsChanged()
      AssertReleased("setting")
    end)

    it("combat releases at once and nothing re-attaches until it ends", function()
      Focus()
      EnterCombat()
      AssertReleased("combat")
      Poll()
      StickScroll.SettingsChanged()
      Focus()
      assert.is_false(Active())
      LeaveCombat()
      AssertActive()
    end)

    it("PLAYER_REGEN_DISABLED releases even when lockdown has already started", function()
      Focus()
      wow.inCombat = true
      wow.FireEvent("PLAYER_REGEN_DISABLED")
      AssertReleased("lockdown")
      wow.inCombat = false
      wow.FireEvent("PLAYER_REGEN_ENABLED")
      AssertActive()
    end)

    it("AUCTION_HOUSE_CLOSED releases at once even while the frame still reads visible; SHOW re-arms", function()
      Focus()
      wow.FireEvent("AUCTION_HOUSE_CLOSED")
      AssertReleased("closed")
      Poll()
      assert.is_false(Active())
      wow.FireEvent("AUCTION_HOUSE_SHOW")
      AssertActive()
    end)

    it("an IsBlocked or IsEnabled that raises counts as inactive", function()
      local entry = StickScroll.GetWindows()[1]
      Focus()
      local saved = entry.IsBlocked
      entry.IsBlocked = function() error("boom") end
      Poll()
      assert.is_false(Active())
      entry.IsBlocked = saved
      Poll()
      AssertActive()
      saved = entry.IsEnabled
      entry.IsEnabled = function() error("boom") end
      Poll()
      assert.is_false(Active())
      entry.IsEnabled = saved
    end)

    it("missing AHBuyConfirm / AHQuantityPicker modules or getters count as not shown (AC12)", function()
      Focus()
      ns.AHBuyConfirm = nil
      ns.AHQuantityPicker = nil
      Poll()
      AssertActive()
      ns.AHBuyConfirm = { IsDialogVisible = "no" }
      ns.AHQuantityPicker = { IsOpen = function() error("boom") end }
      Poll()
      AssertActive()
    end)

    it("missing TabSwitch or ControllerUI pieces count as inactive", function()
      Focus()
      local isFocused = ns.TabSwitch.IsControllerFocused
      ns.TabSwitch.IsControllerFocused = nil
      Poll()
      assert.is_false(Active())
      ns.TabSwitch.IsControllerFocused = isFocused
      Poll()
      AssertActive()
      _G.C_InputInterfaceStyle = nil
      Poll()
      assert.is_false(Active())
    end)

    it("without smart navigation it assumes Blizzard's scrolling isn't running (AC12)", function()
      _G.SmartNavigation = nil
      Focus()
      AssertActive()
      wow.FireGamePadStick("Camera", 0, 0.5)
      wow.RunOnUpdate(0.1)
      assert.equal(1, #Calls("browse"))
    end)
  end)

  describe("the stick (AC1, AC2, AC4)", function()
    before_each(function() Focus() end)

    it("scrolls the main list per the rule; stick up scrolls up", function()
      assert.is_false(wow.FireGamePadStick("Camera", 0, 0.5))
      wow.RunOnUpdate(0.1)
      assert.equal(1, #Calls("browse"))
      assert.near(0.46, Calls("browse")[1].percentage, 1e-9)
      assert.is_nil(Calls("browse")[1].noInterpolation)
      wow.FireGamePadStick("Camera", 0, -0.5)
      wow.RunOnUpdate(0.1)
      assert.near(0.5, Calls("browse")[2].percentage, 1e-9)
      assert.same({}, Calls("categories"))
    end)

    it("uses the CVar speed read on attach", function()
      wow.SetGamepadFocus(ah, false)
      wow.cvars.SmartNavigationScrollSpeed = "400"
      Focus()
      wow.FireGamePadStick("Camera", 0, 0.5)
      wow.RunOnUpdate(0.1)
      assert.near(0.48, Calls("browse")[1].percentage, 1e-9)
    end)

    it("nothing steps while the stick is centred", function()
      wow.FireGamePadStick("Camera", 0, 0)
      wow.RunOnUpdate(0.1)
      assert.same({}, Calls("browse"))
      assert.is_nil(Frame().scripts.OnUpdate)
    end)

    it("re-picks the target every step: cursor into the categories and back (AC2)", function()
      wow.FireGamePadStick("Camera", 0, 0.5)
      wow.RunOnUpdate(0.1)
      wow.SetSmartNavigationButton(lists.categories.rows[1])
      wow.RunOnUpdate(0.1)
      assert.equal(1, #Calls("categories"))
      assert.near((200 - 40) / 400, Calls("categories")[1].percentage, 1e-9)
      wow.SetSmartNavigationButton(lists.browse.rows[2])
      wow.RunOnUpdate(0.1)
      assert.equal(2, #Calls("browse"))
      assert.equal(1, #Calls("categories"))
    end)

    it("a list with range 0 (or below the 0.01 threshold) isn't scrolled; no visible list → nothing (AC3)", function()
      wow.SetListScroll(lists.browse, 0, 0)
      wow.FireGamePadStick("Camera", 0, 1)
      wow.RunOnUpdate(0.1)
      wow.SetListScroll(lists.browse, 0.005, 0)
      wow.RunOnUpdate(0.1)
      assert.same({}, Calls("browse"))
      ShowOnly()
      wow.RunOnUpdate(0.1)
      AssertActive()
    end)

    it("consumes Camera and Right even with no scrollable list; Left and others pass (AC4)", function()
      for _, setup in ipairs({ function() end, function() ShowOnly() end,
        function() ShowOnly("browse") wow.SetListScroll(lists.browse, 0, 0) end }) do
        setup()
        assert.is_false(wow.FireGamePadStick("Camera", 0, 0.3))
        assert.is_false(wow.FireGamePadStick("Right", 0, 0.3))
        assert.is_true(wow.FireGamePadStick("Left", 0.3, 0))
        assert.is_true(wow.FireGamePadStick("Movement", 0.3, 0))
        assert.is_true(wow.FireGamePadStick("Other", 0, 1))
      end
    end)

    it("inactive → stick input off and the camera turns (AC4)", function()
      wow.SetGamepadFocus(ah, false)
      assert.is_false(Frame():IsGamePadStickEnabled())
      assert.is_true(wow.FireGamePadStick("Camera", 0, 0.3))
    end)

    it("a modal opening mid-scroll stops it in the same frame, before any scroll", function()
      wow.FireGamePadStick("Camera", 0, 0.5)
      wow.RunOnUpdate(0.05)
      assert.equal(1, #Calls("browse"))
      ah.BuyDialog:Show()
      wow.RunOnUpdate(0.05)
      assert.equal(1, #Calls("browse"))
      AssertReleased("dialog mid-scroll")
      ah.BuyDialog:Hide()
      Poll()
      AssertActive()
      wow.RunOnUpdate(0.05)
      assert.equal(1, #Calls("browse")) -- the held y was forgotten on release
    end)

    it("the quantity picker opening mid-scroll stops it too", function()
      wow.FireGamePadStick("Camera", 0, 0.5)
      ns.AHQuantityPicker.IsOpen = function() return true end
      wow.RunOnUpdate(0.05)
      assert.same({}, Calls("browse"))
      AssertReleased("picker mid-scroll")
    end)

    it("the AH closing while the stick is held releases at once; no further steps", function()
      wow.FireGamePadStick("Camera", 0, 0.5)
      wow.RunOnUpdate(0.05)
      wow.FireEvent("AUCTION_HOUSE_CLOSED")
      ah:Hide()
      AssertReleased("closed while held")
      wow.RunOnUpdate(0.05)
      wow.AdvanceTime(1)
      assert.equal(1, #Calls("browse"))
    end)

    it("the AH hiding while the stick is held releases by the next step or poll", function()
      wow.FireGamePadStick("Camera", 0, 0.5)
      ah:Hide()
      Poll()
      AssertReleased("hidden while held")
      assert.same({}, Calls("browse"))
    end)

    it("no step in combat lockdown even before PLAYER_REGEN_DISABLED arrives", function()
      wow.FireGamePadStick("Camera", 0, 0.5)
      wow.inCombat = true
      wow.RunOnUpdate(0.05)
      assert.same({}, Calls("browse"))
    end)

    it("reads only GetCurrentButton and rightStickScrolling from smart navigation; never writes", function()
      wow.FireGamePadStick("Camera", 0, 0.5)
      wow.RunOnUpdate(0.05)
      Poll()
      for _, key in ipairs(wow.smartNavigationReads) do
        assert.truthy(key == "GetCurrentButton" or key == "rightStickScrolling", key)
      end
      assert.same({}, wow.smartNavigationCalls)
      assert.same({}, wow.smartNavigationWrites)
    end)

    it("no Auction House API read, no binding, no blocked call", function()
      wow.FireGamePadStick("Camera", 0, 0.5)
      wow.RunOnUpdate(0.05)
      Poll()
      EnterCombat()
      LeaveCombat()
      assert.same({}, wow.auctionHouseAPIReads)
      assert.same({}, wow.blocked)
      for owner in pairs(wow.overrideBindings) do
        assert.are_not.equal(Frame(), owner)
      end
    end)
  end)

  describe("the hint (AC6)", function()
    local function Thumb(name) return lists[name].ScrollBar.Track.Thumb end

    it("shows centred on the target's thumb, anchored (not parented), one strata step above it", function()
      Thumb("browse"):SetFrameStrata("MEDIUM")
      Thumb("browse"):SetFrameLevel(40)
      Focus()
      local hint = Hint()
      assert.is_true(hint:IsVisible())
      assert.same({ { "CENTER", Thumb("browse"), "CENTER", 0, 0 } }, hint.points)
      assert.equal(Frame(), hint:GetParent())
      assert.equal("HIGH", hint:GetFrameStrata())
      assert.equal(41, hint:GetFrameLevel())
      assert.equal(HINT_ATLAS, hint.tex:GetAtlas())
      assert.equal(0, #Thumb("browse").children)
    end)

    it("falls back to HIGH strata and level 1 when the thumb's can't be read", function()
      Thumb("browse").GetFrameStrata = function() error("boom") end
      Thumb("browse").GetFrameLevel = function() return "high" end
      Focus()
      assert.equal("HIGH", Hint():GetFrameStrata())
      assert.equal(1, Hint():GetFrameLevel())
    end)

    it("goes one strata step above each thumb strata, capped at TOOLTIP", function()
      local expected = {
        BACKGROUND = "LOW", LOW = "MEDIUM", MEDIUM = "HIGH", HIGH = "DIALOG", DIALOG = "FULLSCREEN",
        FULLSCREEN = "FULLSCREEN_DIALOG", FULLSCREEN_DIALOG = "TOOLTIP", TOOLTIP = "TOOLTIP",
      }
      Focus()
      for thumbStrata, hintStrata in pairs(expected) do
        Thumb("browse"):SetFrameStrata(thumbStrata)
        Poll()
        assert.equal(hintStrata, Hint():GetFrameStrata(), thumbStrata)
        assert.equal(hintStrata, ns.StickScroll.StrataAbove(thumbStrata), thumbStrata)
      end
    end)

    it("uses HIGH when the thumb's strata is unknown, empty, nil or not a string", function()
      Focus()
      for _, value in ipairs({ "PARENT", "medium", "", 7, false }) do
        Thumb("browse"):SetFrameStrata("TOOLTIP")
        Poll()
        Thumb("browse"):SetFrameStrata(value)
        Poll()
        assert.equal("HIGH", Hint():GetFrameStrata(), tostring(value))
      end
      Thumb("browse"):SetFrameStrata("TOOLTIP")
      Poll()
      Thumb("browse").GetFrameStrata = function() return nil end
      Poll()
      assert.equal("HIGH", Hint():GetFrameStrata())
      Thumb("browse").GetFrameStrata = nil -- back to the stub's method
      Thumb("browse"):SetFrameStrata("TOOLTIP")
      Poll()
      assert.equal("TOOLTIP", Hint():GetFrameStrata())
      Thumb("browse").GetFrameStrata = "MEDIUM" -- not a function: unreadable
      Poll()
      assert.equal("HIGH", Hint():GetFrameStrata())
    end)

    it("follows the thumb's level when it changes (e.g. the AH is raised); caps at 10000", function()
      Focus()
      Thumb("browse"):SetFrameLevel(70)
      Poll()
      assert.equal(71, Hint():GetFrameLevel())
      Thumb("browse"):SetFrameLevel(10000)
      Poll()
      assert.equal(10000, Hint():GetFrameLevel())
    end)

    it("moves to the new target's thumb when the cursor switches lists (poll and step)", function()
      Focus()
      wow.SetSmartNavigationButton(lists.categories.rows[1])
      Poll()
      assert.same({ { "CENTER", Thumb("categories"), "CENTER", 0, 0 } }, Hint().points)
      wow.SetSmartNavigationButton(nil)
      wow.FireGamePadStick("Camera", 0, 0.2)
      wow.RunOnUpdate(0.01)
      assert.same({ { "CENTER", Thumb("browse"), "CENTER", 0, 0 } }, Hint().points)
      assert.is_true(Hint():IsVisible())
    end)

    it("isn't re-anchored while the target stays the same", function()
      Focus()
      local points = Hint().points
      Poll()
      wow.FireGamePadStick("Camera", 0, 0.2)
      wow.RunOnUpdate(0.01)
      assert.equal(points, Hint().points)
    end)

    it("hides for range 0 or a sub-0.01 range, no target, no atlas, a hidden or missing thumb, or inactive", function()
      Focus()
      wow.SetListScroll(lists.browse, 0, 0)
      Poll()
      assert.is_false(Hint():IsShown())
      assert.same({}, Hint().points) -- nothing left pointing at Blizzard's thumb
      wow.SetListScroll(lists.browse, 0.005, 0)
      Poll()
      assert.is_false(Hint():IsShown())
      wow.SetListScroll(lists.browse, 1000, 0)
      Poll()
      assert.is_true(Hint():IsShown())
      ShowOnly("categories")
      Poll()
      assert.is_false(Hint():IsShown())
      ShowOnly("browse")
      Thumb("browse"):Hide()
      Poll()
      assert.is_false(Hint():IsShown())
      Thumb("browse"):Show()
      lists.browse.ScrollBar.Track = nil
      Poll()
      assert.is_false(Hint():IsShown())
      lists.browse.ScrollBar = nil
      Poll()
      assert.is_false(Hint():IsShown())
      AssertActive() -- the stick stays taken
    end)

    it("hides with no atlas; re-reads the atlas on the next event-driven evaluate", function()
      wow.knownAtlases[HINT_ATLAS] = nil
      Focus()
      assert.is_false(Hint():IsShown())
      wow.knownAtlases[HINT_ATLAS] = true
      Poll()
      assert.is_false(Hint():IsShown()) -- the poll doesn't re-read it
      wow.FireEvent("GAME_PAD_ACTIVE_CHANGED", true)
      assert.is_true(Hint():IsShown())
    end)

    it("hides when inactive and comes back on re-attach", function()
      Focus()
      assert.is_true(Hint():IsVisible())
      wow.SetGamepadFocus(ah, false)
      assert.is_false(Hint():IsVisible())
      assert.same({}, Hint().points)
      Focus()
      assert.is_true(Hint():IsVisible())
    end)
  end)

  describe("the poll", function()
    it("runs only while the AH is open or visible", function()
      assert.is_true(StickScroll.IsPolling())
      wow.FireEvent("AUCTION_HOUSE_CLOSED")
      ah:Hide()
      Poll()
      assert.is_false(StickScroll.IsPolling())
      wow.FireEvent("AUCTION_HOUSE_SHOW")
      assert.is_true(StickScroll.IsPolling())
    end)

    it("runs on its own frame, not the stick frame", function()
      Focus()
      local frame = Frame()
      assert.is_nil(frame.scripts.OnUpdate)
      assert.is_true(StickScroll.IsPolling())
    end)

    it("picks up cursor moves and Blizzard's signal without any event", function()
      Focus()
      wow.SetSmartNavigationButton(lists.categories.rows[1])
      Poll()
      assert.same({ { "CENTER", lists.categories.ScrollBar.Track.Thumb, "CENTER", 0, 0 } }, Hint().points)
      wow.SetSmartNavigationScrolling(true)
      wow.AdvanceTime(0.05)
      assert.is_true(Active()) -- throttled
      Poll()
      assert.is_false(Active())
    end)
  end)
end)
