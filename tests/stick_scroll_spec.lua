local wow = require("tests.wow_stubs")

describe("StickScroll registry and list picking (spec 021 T2)", function()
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
      assert.equal("stickScroll", entry.dbKey) -- spec 022 T1
      assert.equal("Auction House", entry.displayName)
      assert.equal("Blizzard_AuctionHouseUI", entry.addon)
      assert.is_function(entry.IsEnabled)
      assert.is_function(entry.Lists)
    end)

    it("a further window registers without changes to StickScroll, in registration order", function()
      local fake = FakeEntry("FakeWindow")
      StickScroll.RegisterWindow(fake)
      local windows = StickScroll.GetWindows()
      assert.equal(3, #windows) -- spec 022 T3: Auction House, then Communities
      assert.equal("AuctionHouse", windows[1].key)
      assert.equal("Communities", windows[2].key)
      assert.equal(fake, windows[3])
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
      assert.equal(2, #StickScroll.GetWindows())
      StickScroll.RegisterWindow(FakeEntry("H", { IsBlocked = function() return false end }))
      assert.equal(3, #StickScroll.GetWindows())
    end)
  end)

  describe("defaults and IsEnabled (AC11 defaults part; spec 022 T1 settings shape)", function()
    it("merges the stickScroll defaults for a new user and keeps an existing choice and tables", function()
      assert.same({ enabled = true, windows = { AuctionHouse = true, Communities = true } }, ns.db.stickScroll)
      local windows = { AuctionHouse = false }
      local saved = { enabled = true, windows = windows }
      ns = wow.LoadAndInit({ savedVariables = { SofaboundDB = { stickScroll = saved } } })
      assert.equal(saved, ns.db.stickScroll)
      assert.equal(windows, ns.db.stickScroll.windows)
      assert.is_false(windows.AuctionHouse)
      assert.is_false(ns.StickScroll.GetWindows()[1].IsEnabled())
    end)

    it("is true before init and when the table is missing or wrong; read at call time", function()
      ns = wow.LoadAddon()
      local entry = ns.StickScroll.GetWindows()[1]
      assert.is_true(entry.IsEnabled())
      ns = wow.LoadAndInit()
      entry = ns.StickScroll.GetWindows()[1]
      ns.db.stickScroll.windows.AuctionHouse = false
      assert.is_false(entry.IsEnabled())
      ns.db.stickScroll.windows.AuctionHouse = true
      assert.is_true(entry.IsEnabled())
      ns.db.stickScroll.enabled = false
      assert.is_false(entry.IsEnabled())
      ns.db.stickScroll.enabled = true
      ns.db.stickScroll = "nonsense"
      assert.is_true(entry.IsEnabled())
      ns.db.stickScroll = nil
      assert.is_true(entry.IsEnabled())
    end)
  end)

  describe("the Auction House lists", function()
    -- Spec 022 T2: each list is now a ScrollBox target built at call time.
    local function AssertBoxTarget(list, target, message)
      assert.equal(list, target.container, message)
      assert.equal(list.ScrollBox, target.scroll, message)
      assert.equal(list.ScrollBar, target.bar, message)
      assert.equal("ScrollBox", target.kind, message)
    end

    it("main lists in spec order, the categories as the extra list", function()
      local ah = wow.MakeAuctionHouse()
      local lists = wow.MakeAuctionHouseLists(ah)
      local resolved = AHEntry().Lists(ah)
      local names = { "browse", "commoditiesBuy", "itemBuy", "commoditiesSell", "itemSell",
        "allAuctions", "auctionsItem", "auctionsCommodities", "bids" }
      assert.equal(#names, #resolved.main)
      for i, name in ipairs(names) do AssertBoxTarget(lists[name], resolved.main[i], name) end
      assert.equal(1, #resolved.extra)
      AssertBoxTarget(lists.categories, resolved.extra[1], "categories")
    end)

    it("builds new target tables on every call (spec 022 T2)", function()
      local ah = wow.MakeAuctionHouse()
      wow.MakeAuctionHouseLists(ah)
      local a, b = AHEntry().Lists(ah), AHEntry().Lists(ah)
      assert.are_not.equal(a.main[1], b.main[1])
      assert.same(a.main[1], b.main[1])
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
      assert.equal(lists.itemSell, resolved.main[5].container)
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

    -- PickTarget returns a scroll target (spec 022 T2); these spec 021 cases compare its container.
    local function Picked()
      local target = StickScroll.PickTarget(entry)
      return target and target.container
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
      assert.equal(lists.categories, Picked())
    end)

    it("the cursor in the browse results picks the results", function()
      wow.SetSmartNavigationButton(lists.browse.rows[1])
      assert.equal(lists.browse, Picked())
    end)

    it("the cursor on a list's ScrollBox or on the list frame itself picks that list", function()
      wow.SetSmartNavigationButton(lists.categories.ScrollBox)
      assert.equal(lists.categories, Picked())
      wow.SetSmartNavigationButton(CreateFrame("Button", nil, lists.categories))
      assert.equal(lists.categories, Picked())
    end)

    it("no cursor, no smart navigation, or a cursor in an unknown frame falls back to the main list", function()
      assert.equal(lists.browse, Picked())
      wow.SetSmartNavigationButton(CreateFrame("Button", nil, ah))
      assert.equal(lists.browse, Picked())
      wow.SetSmartNavigationButton(CreateFrame("Button"))
      assert.equal(lists.browse, Picked())
      _G.SmartNavigation = nil
      assert.equal(lists.browse, Picked())
    end)

    it("a hidden known list holding the cursor falls back to the main list", function()
      wow.SetSmartNavigationButton(lists.categories.rows[1])
      lists.categories:Hide()
      assert.equal(lists.browse, Picked())
    end)

    it("the fallback is the first visible main list, each position in spec order", function()
      for i, name in ipairs(MAIN) do
        local shown = {}
        for j = i, #MAIN do shown[#shown + 1] = MAIN[j] end
        ShowOnly(unpack(shown))
        assert.equal(lists[name], Picked(), name)
        ShowOnly(name)
        assert.equal(lists[name], Picked(), name .. " alone")
      end
    end)

    it("the categories are never the fallback; no visible list → nil, no error (AC3)", function()
      ShowOnly("categories")
      assert.is_nil(Picked())
      HideAll()
      assert.is_nil(Picked())
    end)

    it("is nil when the Auction House is hidden or missing", function()
      ah:Hide()
      assert.is_nil(Picked())
      ah:Show()
      _G.AuctionHouseFrame = nil
      assert.is_nil(Picked())
    end)

    it("skips a list whose ScrollBox is missing or lacks GetDerivedScrollRange (AC12)", function()
      ShowOnly("browse", "itemSell")
      lists.browse.ScrollBox.GetDerivedScrollRange = nil
      assert.equal(lists.itemSell, Picked())
      lists.itemSell.ScrollBox = nil
      assert.is_nil(Picked())
    end)

    it("stops at the depth cap and on a parent loop or a failing GetParent", function()
      local frame = lists.categories.ScrollBox
      for _ = 1, StickScroll.MAX_PARENT_DEPTH do frame = CreateFrame("Button", nil, frame) end
      wow.SetSmartNavigationButton(frame) -- the ScrollBox is 31 steps up: past the cap
      assert.equal(lists.browse, Picked())
      wow.SetSmartNavigationButton(frame:GetParent()) -- exactly at the cap
      assert.equal(lists.categories, Picked())
      local loop = { GetParent = function(self) return self end }
      wow.SetSmartNavigationButton(loop)
      assert.equal(lists.browse, Picked())
      wow.SetSmartNavigationButton({ GetParent = function() error("boom") end })
      assert.equal(lists.browse, Picked())
      wow.SetSmartNavigationButton({ GetParent = "no" })
      assert.equal(lists.browse, Picked())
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
      Picked()
      assert.same({ "GetCurrentButton" }, wow.smartNavigationReads)
      assert.same({}, wow.smartNavigationCalls)
      assert.same({}, wow.smartNavigationWrites)
    end)
  end)
end)

describe("StickScroll.CanScroll (spec 021 rev 2: the hint's one range read; spec 022 T2: per kind)", function()
  local StickScroll, list, target

  local function BoxTargetOf(l)
    return { container = l, scroll = l.ScrollBox, bar = l.ScrollBar, kind = "ScrollBox" }
  end

  before_each(function()
    StickScroll = wow.LoadAndInit().StickScroll
    list = wow.MakeAuctionHouseLists(wow.MakeAuctionHouse()).browse
    target = BoxTargetOf(list)
  end)

  it("is true only for a plain range above 0.01", function()
    local secret = {}
    _G.issecretvalue = function(v) return v == secret end
    wow.SetListScroll(list, 1000, 0)
    assert.is_true(StickScroll.CanScroll(target))
    for _, range in ipairs({ 0, 0.01, 0.005, -5, "100", 0 / 0, math.huge, secret, false }) do
      list.ScrollBox.range = range
      assert.is_false(StickScroll.CanScroll(target), tostring(range))
    end
  end)

  it("is false for a missing target, scroll object or method, or one that raises (AC12)", function()
    assert.is_false(StickScroll.CanScroll(nil))
    assert.is_false(StickScroll.CanScroll({}))
    assert.is_false(StickScroll.CanScroll({ container = list, scroll = "box", kind = "ScrollBox" }))
    wow.SetListScroll(list, 1000, 0)
    list.ScrollBox.GetDerivedScrollRange = function() error("boom") end
    assert.is_false(StickScroll.CanScroll(target))
  end)

  it("reads nothing on the ScrollBox but the dispatch check and GetDerivedScrollRange, and writes nothing",
    function()
    local reads = {}
    local proxyBox = setmetatable({}, {
      __index = function(_, k)
        reads[#reads + 1] = k
        if k == "GetDerivedScrollRange" then return function() return 1000 end end
        if k == "IsObjectType" then return function() return false end end
      end,
      __newindex = function(_, k) error("wrote box." .. k) end,
    })
    assert.is_true(StickScroll.CanScroll({ scroll = proxyBox, kind = "ScrollBox" }))
    local allowed = { GetDerivedScrollRange = true, IsObjectType = true, isScrollingMessageFrame = true }
    for _, key in ipairs(reads) do assert.is_true(allowed[key], key) end
  end)
end)

---------------------------------------------------------------------------
-- Spec 022 T2: scroll targets of three kinds (AC1 engine part, AC3, AC7 per kind, AC13 part)
---------------------------------------------------------------------------
describe("StickScroll scroll targets of three kinds (spec 022 T2)", function()
  local ns, StickScroll, window, boxList, box, boxBar, sf, holder, smf, smfBar
  local KEY = "FakeScroll"
  local HINT_ATLAS = "gamepad-xbox1-stick-updown-flat-normal"
  local mainOrder, extraOrder, overrides, focused

  local function Poll() wow.AdvanceTime(StickScroll.POLL_INTERVAL + 0.01) end
  local function Calls() return wow.smartNavigationScrollCalls end
  local function ClearCalls() wow.smartNavigationScrollCalls = {} end
  local function Hint() return StickScroll.GetHint(KEY) end

  local function AssertOneCall(scroll, message)
    assert.equal(1, #Calls(), message)
    assert.equal(window, Calls()[1].frame, message)
    assert.equal(scroll, Calls()[1].box, message)
    assert.is_nil(Calls()[1].refused, message)
    ClearCalls()
  end

  --- A WowScrollBoxList-like box (range only; SetScrollPercentage recorded) and a list holding it.
  local function NewBoxList(parent)
    local l = CreateFrame("Frame", nil, parent)
    local b = CreateFrame("Frame", nil, l)
    b.range, b.percentageCalls = 0, {}
    function b:GetDerivedScrollRange() return self.range end
    function b:SetScrollPercentage(p) self.percentageCalls[#self.percentageCalls + 1] = p end
    local bar = CreateFrame("Frame", nil, l)
    bar.Track = CreateFrame("Frame", nil, bar)
    bar.Track.Thumb = CreateFrame("Button", nil, bar.Track)
    return l, b, bar
  end

  --- The targets by name, built fresh on every call (as a real resolver does). `overrides[name]`
  --  replaces fields of that target.
  local function Build(name)
    local t
    if name == "box" then
      t = { container = boxList, scroll = box, bar = boxBar, kind = "ScrollBox" }
    elseif name == "sf" then
      t = { container = sf, scroll = sf, bar = sf.ScrollBar, kind = "ScrollFrame" }
    elseif name == "smf" then
      t = { container = holder, scroll = smf, bar = smfBar, kind = "ScrollingMessageFrame" }
    end
    for k, v in pairs(overrides[name] or {}) do t[k] = v end
    return t
  end

  local function BuildAll(names)
    local out = {}
    for i, name in ipairs(names) do out[i] = Build(name) end
    return out
  end

  local function ShowOnly(...)
    boxList:Hide()
    sf:Hide()
    holder:Hide()
    for _, frame in ipairs({ ... }) do frame:Show() end
  end

  before_each(function()
    mainOrder, extraOrder, overrides, focused = { "box", "sf", "smf" }, {}, {}, true
    ns = wow.LoadAddon()
    StickScroll = ns.StickScroll
    wow.InstallGamepadUI()
    wow.SetInputStyle("Gamepad")
    wow.MakeSmartNavigation()
    wow.knownAtlases[HINT_ATLAS] = true
    window = CreateFrame("Frame", "FakeScrollWindow", UIParent)
    boxList, box, boxBar = NewBoxList(window)
    sf = wow.MakeScrollFrameTarget(window)
    holder = CreateFrame("Frame", nil, window)
    smf, smfBar = wow.MakeMessageFrameTarget(holder)
    box.range = 100
    wow.SetScrollFrameRange(sf, 100)
    wow.SetMessageFrameRange(smf, 10)
    wow.SetSmartNavigationPanel(window, true)
    StickScroll.RegisterWindow({ key = KEY, frameName = "FakeScrollWindow", focusKey = KEY, dbKey = "fake",
      IsEnabled = function() return true end,
      Lists = function() return { main = BuildAll(mainOrder), extra = BuildAll(extraOrder) } end })
    ShowOnly(boxList)
    wow.FireEvent("ADDON_LOADED", wow.ADDON_NAME) -- no addon field: set up at init
    ns.TabSwitch.IsControllerFocused = function(key) return focused and key == KEY end
  end)

  after_each(function()
    assert.same({}, wow.blocked)
    assert.same({}, wow.smartNavigationCalls)
    assert.same({}, wow.smartNavigationWrites)
    -- Sofabound never scrolls or reads an offset on any kind (AC3).
    assert.same({}, box.percentageCalls)
    assert.same({}, sf.scrollCalls)
    assert.same({}, smf.scrollCalls)
  end)

  describe("the stubs' kinds match Blizzard's dispatch (SmartNavigation.lua:490, :502)", function()
    it("ScrollFrame, ScrollingMessageFrame and a ScrollBox frame", function()
      assert.is_true(sf:IsObjectType("ScrollFrame"))
      assert.is_true(sf:IsObjectType("Frame"))
      assert.is_false(smf:IsObjectType("ScrollFrame"))
      assert.is_true(smf.isScrollingMessageFrame)
      assert.is_false(box:IsObjectType("ScrollFrame"))
      assert.is_nil(box.isScrollingMessageFrame)
    end)
  end)

  describe("the registered object per kind (AC3)", function()
    local cases = {
      { "ScrollBox", function() return boxList end, function() return box end },
      { "ScrollFrame", function() return sf end, function() return sf end },
      { "ScrollingMessageFrame", function() return holder end, function() return smf end },
    }
    for _, case in ipairs(cases) do
      it(case[1] .. ": the window and its scroll object", function()
        ClearCalls()
        ShowOnly(case[2]())
        Poll()
        if case[1] == "ScrollBox" then
          assert.same({}, Calls()) -- already registered at setup
        else
          AssertOneCall(case[3]())
        end
        local registered = StickScroll.GetRegisteredTarget(KEY)
        assert.equal(case[3](), registered.scroll)
        assert.equal(case[2](), registered.container)
        assert.equal(case[1], registered.kind)
        assert.equal(case[2](), StickScroll.GetRegisteredList(KEY))
        assert.equal(case[3](), wow.GetSmartNavigationPanel(window).currentScrollFrame)
      end)
    end

    it("GetRegisteredTarget returns a copy", function()
      local a = StickScroll.GetRegisteredTarget(KEY)
      a.scroll = "changed"
      assert.equal(box, StickScroll.GetRegisteredTarget(KEY).scroll)
      assert.is_nil(StickScroll.GetRegisteredTarget("Nope"))
    end)

    it("the cursor inside a target's container or on its scroll object picks it", function()
      ShowOnly(boxList, sf, holder)
      ClearCalls()
      wow.SetSmartNavigationButton(CreateFrame("Button", nil, smf))
      Poll()
      AssertOneCall(smf)
      wow.SetSmartNavigationButton(sf)
      Poll()
      AssertOneCall(sf)
      mainOrder, extraOrder = { "box" }, { "smf" }
      wow.SetSmartNavigationButton(CreateFrame("Button", nil, holder))
      Poll()
      AssertOneCall(smf)
    end)
  end)

  describe("CanScroll per kind (AC3)", function()
    it("ScrollBox and ScrollFrame: above 0.01; ScrollingMessageFrame: above 0", function()
      box.range = 0.01
      assert.is_false(StickScroll.CanScroll(Build("box")))
      box.range = 0.02
      assert.is_true(StickScroll.CanScroll(Build("box")))
      wow.SetScrollFrameRange(sf, 0.01)
      assert.is_false(StickScroll.CanScroll(Build("sf")))
      wow.SetScrollFrameRange(sf, 0.02)
      assert.is_true(StickScroll.CanScroll(Build("sf")))
      wow.SetMessageFrameRange(smf, 0)
      assert.is_false(StickScroll.CanScroll(Build("smf")))
      wow.SetMessageFrameRange(smf, 1)
      assert.is_true(StickScroll.CanScroll(Build("smf")))
    end)

    it("each kind uses only its own read", function()
      sf.GetVerticalScrollRange = function() error("boom") end
      assert.is_false(StickScroll.CanScroll(Build("sf")))
      smf.GetMaxScrollRange = function() return "10" end
      assert.is_false(StickScroll.CanScroll(Build("smf")))
      box.GetDerivedScrollRange = function() return 0 / 0 end
      assert.is_false(StickScroll.CanScroll(Build("box")))
    end)
  end)

  describe("a declared kind that doesn't match Blizzard's dispatch is skipped (AC3, AC13)", function()
    local mismatches = {
      { "ScrollFrame declared ScrollBox", "sf", "ScrollBox" },
      { "ScrollFrame declared ScrollingMessageFrame", "sf", "ScrollingMessageFrame" },
      { "message frame declared ScrollBox", "smf", "ScrollBox" },
      { "message frame declared ScrollFrame", "smf", "ScrollFrame" },
      { "ScrollBox declared ScrollFrame", "box", "ScrollFrame" },
      { "ScrollBox declared ScrollingMessageFrame", "box", "ScrollingMessageFrame" },
      { "unknown kind", "box", "Slider" },
      { "no kind", "box", false },
    }
    for _, case in ipairs(mismatches) do
      it(case[1], function()
        overrides[case[2]] = { kind = case[3] }
        assert.is_false(StickScroll.CanScroll(Build(case[2])))
        ShowOnly(boxList, sf, holder)
        mainOrder = { case[2] }
        ClearCalls()
        Poll()
        AssertOneCall(nil) -- the box registered at setup is cleared; nothing else is usable
        assert.is_nil(StickScroll.GetRegisteredList(KEY))
        Poll()
        assert.same({}, Calls())
      end)
    end

    it("a skipped target falls through to the next main target", function()
      overrides.box = { kind = "ScrollFrame" }
      ShowOnly(boxList, sf)
      ClearCalls()
      Poll()
      AssertOneCall(sf)
    end)

    it("a truthy non-true isScrollingMessageFrame, a missing, raising or secret IsObjectType: skipped", function()
      local secret = {}
      _G.issecretvalue = function(v) return v == secret end
      for _, spoil in ipairs({
        function() box.isScrollingMessageFrame = "yes" end,
        function() box.IsObjectType = false end, -- hides the frame method
        function() box.IsObjectType = function() error("boom") end end,
        function() box.IsObjectType = function() return secret end end,
      }) do
        local before = box.IsObjectType
        spoil()
        assert.is_false(StickScroll.CanScroll(Build("box")))
        -- The fake entry is the last one registered (after Auction House and Communities).
        local windows = StickScroll.GetWindows()
        assert.equal(KEY, windows[#windows].key)
        assert.is_nil(StickScroll.PickTarget(windows[#windows]))
        box.IsObjectType, box.isScrollingMessageFrame = before, nil
      end
      smf.isScrollingMessageFrame = "yes"
      assert.is_false(StickScroll.CanScroll(Build("smf")))
      ClearCalls()
    end)
  end)

  describe("missing pieces skip quietly (AC13)", function()
    it("missing container, scroll object or range method: not usable", function()
      ShowOnly(boxList, sf, holder)
      overrides.box = { container = false }
      overrides.sf = { scroll = false }
      mainOrder = { "box", "sf", "smf" }
      ClearCalls()
      Poll()
      AssertOneCall(smf)
      smf.GetMaxScrollRange = nil
      Poll()
      AssertOneCall(nil)
      Poll()
      assert.same({}, Calls())
    end)

    it("a missing bar keeps the registration and hides the hint", function()
      Poll()
      assert.is_true(Hint():IsShown())
      overrides.box = { bar = false }
      ClearCalls()
      Poll()
      assert.same({}, Calls())
      assert.is_false(Hint():IsShown())
      assert.equal(boxList, StickScroll.GetRegisteredList(KEY))
    end)

    it("a raising range read: registered once, no hint, no retry storm", function()
      wow.SetSmartNavigationActiveFrame(window) -- turns Blizzard's flag on: no re-send
      box.GetDerivedScrollRange = function() error("boom") end
      ClearCalls()
      for _ = 1, 5 do Poll() end
      assert.same({}, Calls())
      assert.is_false(Hint():IsShown())
      assert.equal(boxList, StickScroll.GetRegisteredList(KEY))
    end)
  end)

  describe("same-target equality (AC1 engine part)", function()
    it("fresh but equal targets on every poll make no further call", function()
      ClearCalls()
      for _ = 1, 5 do Poll() end
      StickScroll.SettingsChanged()
      assert.same({}, Calls())
    end)

    it("a new container with the same scroll object makes one call", function()
      local other = CreateFrame("Frame", nil, window)
      overrides.box = { container = other }
      ClearCalls()
      Poll()
      AssertOneCall(box)
      assert.equal(other, StickScroll.GetRegisteredList(KEY))
      Poll()
      assert.same({}, Calls())
    end)

    it("a new scroll object in the same container makes one call", function()
      local _, otherBox = NewBoxList(window)
      overrides.box = { scroll = otherBox }
      ClearCalls()
      Poll()
      AssertOneCall(otherBox)
      Poll()
      assert.same({}, Calls())
      assert.same({}, otherBox.percentageCalls)
    end)

    it("the re-send still runs once per poll when the window is active with the flag off", function()
      wow.SetSmartNavigationActiveFrame(window)
      wow.SetSmartNavigationScrolling(false)
      ClearCalls()
      Poll()
      AssertOneCall(box)
      Poll()
      AssertOneCall(box)
      wow.SetSmartNavigationScrolling(true)
      Poll()
      assert.same({}, Calls())
    end)
  end)

  describe("the hint per kind (AC7 engine part)", function()
    local cases = {
      { "ScrollBox", function() return boxList end, function() return boxBar end,
        function(r) box.range = r end, 0.01, 0.02 },
      { "ScrollFrame", function() return sf end, function() return sf.ScrollBar end,
        function(r) wow.SetScrollFrameRange(sf, r) end, 0.01, 0.02 },
      { "ScrollingMessageFrame", function() return holder end, function() return smfBar end,
        function(r) wow.SetMessageFrameRange(smf, r) end, 0, 1 },
    }
    for _, case in ipairs(cases) do
      it(case[1] .. ": centred on bar.Track.Thumb; hidden at the threshold or for a hidden thumb", function()
        ShowOnly(case[2]())
        case[4](case[6])
        Poll()
        local thumb = case[3]().Track.Thumb
        assert.is_true(Hint():IsShown())
        assert.same({ { "CENTER", thumb, "CENTER", 0, 0 } }, Hint().points)
        case[4](case[5])
        Poll()
        assert.is_false(Hint():IsShown())
        case[4](case[6])
        Poll()
        assert.is_true(Hint():IsShown())
        thumb:Hide()
        Poll()
        assert.is_false(Hint():IsShown())
        thumb:Show()
        focused = false
        Poll()
        assert.is_false(Hint():IsShown())
        ClearCalls()
      end)
    end
  end)
end)

---------------------------------------------------------------------------
-- Rev 2 T6: registering the target with Blizzard, combat, the guard, the hint
---------------------------------------------------------------------------
describe("StickScroll registration (spec 021 rev 2 T6)", function()
  local ns, StickScroll, ah, lists
  local HINT_ATLAS = "gamepad-xbox1-stick-updown-flat-normal"
  local KEY = "AuctionHouse"

  local function Init() wow.FireEvent("ADDON_LOADED", wow.ADDON_NAME) end

  local function ShowOnly(...)
    for _, name in ipairs(wow.AUCTION_HOUSE_LIST_NAMES) do
      local list = lists[name]
      list:Hide()
      if list:GetParent() ~= ah then list:GetParent():Hide() end
    end
    for _, name in ipairs({ ... }) do wow.SetAuctionHouseListShown(lists[name], true) end
  end

  --- Fresh addon, gamepad style, smart navigation with a panel for the AH, browse results and
  --  categories shown and scrollable; `prepare(ah, lists)` runs before the first visit's events
  --  (AUCTION_HOUSE_SHOW, then the load-on-demand addon loads and setup syncs).
  local function Start(prepare)
    ns = wow.LoadAddon()
    StickScroll = ns.StickScroll
    wow.InstallGamepadUI()
    wow.SetInputStyle("Gamepad")
    wow.MakeSmartNavigation()
    wow.knownAtlases[HINT_ATLAS] = true
    Init()
    ah = wow.MakeAuctionHouse()
    lists = wow.MakeAuctionHouseLists(ah)
    ShowOnly("browse", "categories")
    wow.SetListScroll(lists.browse, 1000, 500)
    wow.SetListScroll(lists.categories, 400, 200)
    wow.SetSmartNavigationPanel(ah, true)
    if prepare then prepare(ah, lists) end
    wow.loadedAddOns.Blizzard_AuctionHouseUI = true
    wow.FireEvent("AUCTION_HOUSE_SHOW")
    wow.FireEvent("ADDON_LOADED", "Blizzard_AuctionHouseUI")
  end

  local function Calls() return wow.smartNavigationScrollCalls end
  local function ClearCalls() wow.smartNavigationScrollCalls = {} end
  local function Box(name) return lists[name].ScrollBox end
  local function Registered() return StickScroll.GetRegisteredList(KEY) end
  local function Hint() return StickScroll.GetHint(KEY) end
  local function Thumb(name) return lists[name].ScrollBar.Track.Thumb end
  local function Focus() wow.SetGamepadFocus(ah, true) end
  local function Poll() wow.AdvanceTime(StickScroll.POLL_INTERVAL + 0.01) end

  --- Exactly one new call since the last ClearCalls, with the AH and `box` (nil: a clear), allowed.
  local function AssertOneCall(box, message)
    assert.equal(1, #Calls(), message)
    local call = Calls()[1]
    assert.equal(ah, call.frame, message)
    assert.equal(box, call.box, message)
    assert.is_nil(call.refused, message)
    ClearCalls()
  end

  local function AssertNoCall(message)
    assert.same({}, Calls(), message)
  end

  local function EnterCombat()
    wow.FireEvent("PLAYER_REGEN_DISABLED")
    wow.inCombat = true
  end

  local function LeaveCombat()
    wow.inCombat = false
    wow.FireEvent("PLAYER_REGEN_ENABLED")
  end

  local function SetMouse(mouse)
    wow.SetInputStyle(mouse and "Mkb" or "Gamepad")
    wow.FireEvent("INPUT_DEVICE_INTERFACE_TRANSITION")
  end

  local function SetEnabled(on)
    ns.db.stickScroll.windows.AuctionHouse = on -- spec 022 T1: the AH child
    StickScroll.SettingsChanged()
  end

  before_each(function() Start() end)

  after_each(function()
    assert.same({}, wow.blocked) -- no call was ever refused (made in combat)
    assert.same({}, wow.smartNavigationCalls)
    assert.same({}, wow.smartNavigationWrites)
  end)

  describe("setup", function()
    it("sets up when Blizzard_AuctionHouseUI loads: an unnamed, mouse-disabled hint on UIParent", function()
      assert.equal("done", StickScroll.GetStatus(KEY))
      local hint = Hint()
      assert.is_nil(hint.name)
      assert.equal(_G.UIParent, hint:GetParent())
      assert.is_false(hint:IsMouseEnabled())
      assert.equal(ns.ScrollList.HINT_SIZE, hint:GetWidth())
      assert.is_false(hint:IsShown()) -- no controller focus yet
      assert.is_nil(StickScroll.GetStickFrame)
      assert.is_nil(StickScroll.IsActive)
    end)

    it("is not set up before the AH addon loads; nothing is sent and calls are harmless", function()
      ns = wow.LoadAddon()
      wow.MakeSmartNavigation()
      ns.StickScroll.SettingsChanged()
      Init()
      assert.is_nil(ns.StickScroll.GetStatus(KEY))
      ns.StickScroll.SettingsChanged()
      wow.FireEvent("PLAYER_REGEN_DISABLED")
      wow.FireEvent("PLAYER_REGEN_ENABLED")
      wow.FireEvent("AUCTION_HOUSE_SHOW")
      wow.FireEvent("AUCTION_HOUSE_CLOSED")
      assert.is_nil(ns.StickScroll.GetHint(KEY))
      assert.is_false(ns.StickScroll.IsPolling())
      assert.same({}, wow.smartNavigationScrollCalls)
    end)

    it("sets up from initialization when the AH addon is already loaded (the entry's addon field)", function()
      ns = wow.LoadAddon()
      wow.InstallGamepadUI()
      wow.MakeAuctionHouse()
      wow.loadedAddOns.Blizzard_AuctionHouseUI = true
      Init()
      assert.equal("done", ns.StickScroll.GetStatus(KEY))
    end)

    it("ignores other addons loading; sets up only once", function()
      local hint = Hint()
      wow.FireEvent("ADDON_LOADED", "Blizzard_AuctionHouseUI")
      assert.equal(hint, Hint())
      AssertOneCall(Box("browse"))
      ns = wow.LoadAddon()
      Init()
      wow.MakeAuctionHouse()
      wow.FireEvent("ADDON_LOADED", "Blizzard_Collections")
      assert.is_nil(ns.StickScroll.GetStatus(KEY))
    end)

    it("waits for the end of combat to set up, then registers", function()
      ns = wow.LoadAddon()
      wow.InstallGamepadUI()
      wow.SetInputStyle("Gamepad")
      wow.MakeSmartNavigation()
      Init()
      ah = wow.MakeAuctionHouse()
      lists = wow.MakeAuctionHouseLists(ah)
      ShowOnly("browse")
      EnterCombat()
      wow.FireEvent("AUCTION_HOUSE_SHOW")
      wow.FireEvent("ADDON_LOADED", "Blizzard_AuctionHouseUI")
      assert.is_nil(ns.StickScroll.GetStatus(KEY))
      LeaveCombat()
      assert.equal("done", ns.StickScroll.GetStatus(KEY))
      AssertOneCall(Box("browse"))
    end)

    it("doesn't need ScrollList's stick driver (AC9)", function()
      ns = wow.LoadAddon()
      ns.ScrollList.NewStickDriver = nil
      Init()
      wow.MakeAuctionHouse()
      wow.FireEvent("ADDON_LOADED", "Blizzard_AuctionHouseUI")
      assert.equal("done", ns.StickScroll.GetStatus(KEY))
    end)

    it("is skipped quietly when the AH frame, the hint factory or CreateFrame is missing (AC12)", function()
      ns = wow.LoadAddon()
      Init()
      wow.FireEvent("ADDON_LOADED", "Blizzard_AuctionHouseUI") -- no AuctionHouseFrame
      assert.equal("skipped", ns.StickScroll.GetStatus(KEY))
      assert.is_nil(ns.StickScroll.GetHint(KEY))
      ns.StickScroll.SettingsChanged()
      wow.FireEvent("AUCTION_HOUSE_SHOW")
      Poll()

      ns = wow.LoadAddon()
      ns.ScrollList.NewStickHint = nil
      Init()
      wow.MakeAuctionHouse()
      wow.FireEvent("ADDON_LOADED", "Blizzard_AuctionHouseUI")
      assert.equal("skipped", ns.StickScroll.GetStatus(KEY))

      ns = wow.LoadAddon()
      Init()
      wow.MakeAuctionHouse()
      local createFrame = _G.CreateFrame
      _G.CreateFrame = function() error("boom") end
      wow.FireEvent("ADDON_LOADED", "Blizzard_AuctionHouseUI")
      _G.CreateFrame = createFrame
      assert.equal("skipped", ns.StickScroll.GetStatus(KEY))
    end)
  end)

  describe("the call (AC1, AC2)", function()
    it("registers the main list once: (AuctionHouseFrame, browse ScrollBox)", function()
      AssertOneCall(Box("browse"))
      assert.equal(lists.browse, Registered())
      assert.equal(Box("browse"), wow.GetSmartNavigationPanel(ah).currentScrollFrame)
      assert.is_false(StickScroll.BlizzardScrolling()) -- the AH isn't the active frame yet
    end)

    it("makes no further call while nothing changes (polls and events)", function()
      ClearCalls()
      for _ = 1, 5 do Poll() end
      Focus()
      wow.FireEvent("GAME_PAD_ACTIVE_CHANGED", true)
      StickScroll.SettingsChanged()
      AssertNoCall()
    end)

    it("Blizzard turns its stick scrolling on when the AH becomes its active frame", function()
      wow.SetSmartNavigationActiveFrame(ah)
      assert.is_true(StickScroll.BlizzardScrolling())
      ClearCalls()
      Poll()
      AssertNoCall()
    end)

    it("the cursor moving into the categories switches the target on the next poll, and back (AC2)", function()
      ClearCalls()
      wow.SetSmartNavigationButton(lists.categories.rows[2])
      wow.AdvanceTime(0.05)
      AssertNoCall("throttled")
      Poll()
      AssertOneCall(Box("categories"))
      assert.equal(lists.categories, Registered())
      Poll()
      AssertNoCall()
      wow.SetSmartNavigationButton(lists.browse.rows[1])
      Poll()
      AssertOneCall(Box("browse"))
    end)

    it("a page change switches to the new main list", function()
      ClearCalls()
      ShowOnly("itemSell")
      Poll()
      AssertOneCall(Box("itemSell"))
    end)

    it("the box is read at call time from the list", function()
      ClearCalls()
      local newBox = lists.categories.ScrollBox
      lists.itemSell.ScrollBox = newBox
      ShowOnly("itemSell")
      Poll()
      AssertOneCall(newBox)
    end)
  end)

  describe("clearing and restoring (AC3, AC11)", function()
    local cases = {
      { "setting off", true, function() SetEnabled(false) end, function() SetEnabled(true) end },
      { "mouse mode", true, function() SetMouse(true) end, function() SetMouse(false) end },
      { "Buy dialog visible", false, function() ah.BuyDialog:Show() end, function() ah.BuyDialog:Hide() end },
      { "Buy dialog visible with spec 006 switched off", false, function()
        ns.db.ahBuyConfirm.enabled = false
        ah.BuyDialog:Show()
      end, function() ah.BuyDialog:Hide() end },
      { "quantity picker open", false, function()
        ns.AHQuantityPicker.IsOpen = function() return true end
      end, function()
        ns.AHQuantityPicker.IsOpen = function() return false end
      end },
      { "no visible list", false, function() ShowOnly("categories") end, function() ShowOnly("browse") end },
      { "AH hidden without the close event", false, function() ah:Hide() end, function() ah:Show() end },
      { "IsBlocked raising", false, function()
        StickScroll.GetWindows()[1].IsBlocked = function() error("boom") end
      end, function()
        StickScroll.GetWindows()[1].IsBlocked = function() return false end
      end },
    }
    for _, case in ipairs(cases) do
      local name, immediate, apply, undo = case[1], case[2], case[3], case[4]
      it(name .. ": one nil call" .. (immediate and " at once" or " on the next poll") .. ", then the box again",
        function()
        ClearCalls()
        apply()
        if not immediate then
          AssertNoCall(name .. " before the poll")
          Poll()
        end
        AssertOneCall(nil, name)
        assert.is_nil(Registered())
        Poll()
        AssertNoCall(name .. " stays cleared")
        undo()
        if not immediate then Poll() end
        AssertOneCall(Box("browse"), name .. " restored")
        assert.equal(lists.browse, Registered())
      end)
    end

    it("AUCTION_HOUSE_CLOSED sends nil and forgets the list; AUCTION_HOUSE_SHOW registers again", function()
      ClearCalls()
      wow.FireEvent("AUCTION_HOUSE_CLOSED")
      AssertOneCall(nil)
      assert.is_nil(Registered())
      Poll() -- the frame still reads visible, but the close event counts
      AssertNoCall()
      wow.SetSmartNavigationPanel(ah, false) -- Blizzard drops the panel on close
      ah:Hide()
      wow.FireEvent("AUCTION_HOUSE_SHOW")
      ah:Show()
      wow.SetSmartNavigationPanel(ah, true)
      Poll()
      AssertOneCall(Box("browse"))
      assert.equal(Box("browse"), wow.GetSmartNavigationPanel(ah).currentScrollFrame)
    end)

    it("a close with nothing registered makes no call", function()
      SetMouse(true)
      ClearCalls()
      wow.FireEvent("AUCTION_HOUSE_CLOSED")
      AssertNoCall()
    end)

    it("IsEnabled raising counts as off", function()
      ClearCalls()
      StickScroll.GetWindows()[1].IsEnabled = function() error("boom") end
      Poll()
      AssertOneCall(nil)
    end)
  end)

  describe("combat (AC4, AC11)", function()
    it("nothing is sent in combat; PLAYER_REGEN_ENABLED applies the latest state in one call", function()
      ClearCalls()
      EnterCombat()
      wow.SetSmartNavigationButton(lists.categories.rows[1])
      Poll()
      ah.BuyDialog:Show()
      Poll()
      ah.BuyDialog:Hide()
      wow.SetSmartNavigationButton(lists.browse.rows[1])
      Poll()
      wow.SetSmartNavigationButton(lists.categories.rows[1])
      Poll()
      AssertNoCall()
      assert.equal(lists.browse, Registered()) -- frozen
      LeaveCombat()
      AssertOneCall(Box("categories"))
    end)

    it("setting off and mouse mode in combat wait for the end of combat", function()
      ClearCalls()
      EnterCombat()
      SetEnabled(false)
      SetMouse(true)
      Poll()
      AssertNoCall()
      SetMouse(false)
      LeaveCombat()
      AssertOneCall(nil)
      SetEnabled(true)
      AssertOneCall(Box("browse"))
    end)

    it("combat lockdown alone (no PLAYER_REGEN_DISABLED yet) blocks the call too", function()
      ClearCalls()
      wow.inCombat = true
      wow.SetSmartNavigationButton(lists.categories.rows[1])
      Poll()
      StickScroll.SettingsChanged()
      wow.FireEvent("AUCTION_HOUSE_CLOSED")
      AssertNoCall()
      wow.inCombat = false
      wow.FireEvent("PLAYER_REGEN_ENABLED")
      AssertOneCall(nil) -- the pending clear
    end)

    it("a close in combat sends nil after combat when the AH hasn't reopened", function()
      ClearCalls()
      EnterCombat()
      wow.FireEvent("AUCTION_HOUSE_CLOSED")
      ah:Hide()
      AssertNoCall()
      assert.is_nil(Registered())
      assert.is_true(StickScroll.IsPolling()) -- keeps polling for the pending clear
      LeaveCombat()
      AssertOneCall(nil)
      Poll()
      LeaveCombat()
      AssertNoCall("sent once")
      assert.is_false(StickScroll.IsPolling())
    end)

    it("a close in combat and a reopen in combat: no clear after combat, the list registers instead", function()
      ClearCalls()
      EnterCombat()
      wow.FireEvent("AUCTION_HOUSE_CLOSED")
      wow.FireEvent("AUCTION_HOUSE_SHOW")
      Poll()
      AssertNoCall()
      LeaveCombat()
      AssertOneCall(Box("browse"))
    end)

    it("the hint keeps following the frozen registration in combat", function()
      Focus()
      assert.is_true(Hint():IsShown())
      EnterCombat()
      wow.SetSmartNavigationButton(lists.categories.rows[1])
      Poll()
      assert.same({ { "CENTER", Thumb("browse"), "CENTER", 0, 0 } }, Hint().points)
      wow.SetListScroll(lists.browse, 0, 0)
      Poll()
      assert.is_false(Hint():IsShown())
      wow.SetListScroll(lists.browse, 1000, 0)
      Poll()
      assert.is_true(Hint():IsShown())
      wow.SetGamepadFocus(ah, false)
      Poll()
      assert.is_false(Hint():IsShown())
      LeaveCombat()
      Focus()
      assert.same({ { "CENTER", Thumb("categories"), "CENTER", 0, 0 } }, Hint().points)
    end)
  end)

  describe("the Combat addon restriction (AC4, user decision)", function()
    local COMBAT, ENCOUNTER = 0, 1

    before_each(function() wow.InstallRestrictedActions() end)

    it("blocks every call while active, with no lockdown; the next poll catches up in one call", function()
      ClearCalls()
      wow.SetAddOnRestriction(COMBAT, true)
      wow.SetSmartNavigationButton(lists.categories.rows[1])
      Poll()
      ah.BuyDialog:Show()
      Poll()
      ah.BuyDialog:Hide()
      SetEnabled(false)
      SetEnabled(true)
      Poll()
      AssertNoCall()
      assert.equal(lists.browse, Registered())
      wow.SetAddOnRestriction(COMBAT, false)
      Poll()
      AssertOneCall(Box("categories"))
    end)

    it("a close while restricted leaves a pending clear that the poll sends once it lifts", function()
      ClearCalls()
      wow.SetAddOnRestriction(COMBAT, true)
      wow.FireEvent("AUCTION_HOUSE_CLOSED")
      ah:Hide()
      Poll()
      AssertNoCall()
      assert.is_true(StickScroll.IsPolling())
      wow.SetAddOnRestriction(COMBAT, false)
      Poll()
      AssertOneCall(nil)
      Poll()
      AssertNoCall()
      assert.is_false(StickScroll.IsPolling())
    end)

    it("other restriction types alone don't block", function()
      ClearCalls()
      wow.SetAddOnRestriction(ENCOUNTER, true)
      wow.SetSmartNavigationButton(lists.categories.rows[1])
      Poll()
      AssertOneCall(Box("categories"))
    end)

    it("is read with the Combat value, and only when a call is due", function()
      local before = #wow.restrictionReads
      for _ = 1, 3 do Poll() end
      assert.equal(before, #wow.restrictionReads)
      wow.SetSmartNavigationButton(lists.categories.rows[1])
      Poll()
      assert.is_true(#wow.restrictionReads > before)
      for _, read in ipairs(wow.restrictionReads) do assert.equal(COMBAT, read.type) end
    end)

    it("is ignored when it raises or answers something other than true", function()
      ClearCalls()
      wow.restrictionRaises = true
      wow.SetSmartNavigationButton(lists.categories.rows[1])
      Poll()
      AssertOneCall(Box("categories"))
      wow.restrictionRaises = false
      wow.SetAddOnRestriction(COMBAT, false)
      wow.SetSmartNavigationButton(lists.browse.rows[1])
      Poll()
      AssertOneCall(Box("browse"), "false")
      wow.SetSmartNavigationButton(lists.categories.rows[1])
      Poll()
      AssertOneCall(Box("categories"), "false")
      wow.SetAddOnRestriction(COMBAT, nil)
      wow.SetSmartNavigationButton(lists.browse.rows[1])
      Poll()
      AssertOneCall(Box("browse"), "nil")
    end)

    it("is ignored when C_RestrictedActions, its function or the enum value is missing", function()
      ClearCalls()
      local api = _G.C_RestrictedActions
      for i, breakIt in ipairs({
        function() _G.C_RestrictedActions = nil end,
        function() _G.C_RestrictedActions = { IsAddOnRestrictionActive = "no" } end,
        function() _G.C_RestrictedActions = api; _G.Enum.AddOnRestrictionType = nil end,
        function() _G.Enum.AddOnRestrictionType = {} end,
      }) do
        breakIt()
        local target = (i % 2 == 1) and "categories" or "browse"
        wow.SetSmartNavigationButton(lists[target].rows[1])
        Poll()
        AssertOneCall(Box(target), "case " .. i)
      end
    end)
  end)

  describe("re-send (AC5)", function()
    it("the AH becomes active on a fresh empty panel: the next poll sends again once and the flag turns on", function()
      ClearCalls()
      wow.SetSmartNavigationPanel(ah, false)
      wow.SetSmartNavigationActiveFrame(ah) -- a new, empty panel: flag off
      assert.is_false(StickScroll.BlizzardScrolling())
      assert.equal(lists.browse, Registered())
      Poll()
      AssertOneCall(Box("browse"))
      assert.is_true(StickScroll.BlizzardScrolling())
      Poll()
      AssertNoCall()
    end)

    it("events never re-send", function()
      wow.SetSmartNavigationPanel(ah, false)
      wow.SetSmartNavigationActiveFrame(ah)
      ClearCalls()
      Focus()
      wow.FireEvent("GAME_PAD_ACTIVE_CHANGED", true)
      wow.FireEvent("INPUT_DEVICE_INTERFACE_TRANSITION")
      StickScroll.SettingsChanged()
      AssertNoCall()
    end)

    it("at most once per poll tick", function()
      wow.SetSmartNavigationActiveFrame(ah)
      ClearCalls()
      for _ = 1, 3 do
        wow.SetSmartNavigationScrolling(false) -- the flag keeps reading off
        for _ = 1, 5 do wow.AdvanceTime(StickScroll.POLL_INTERVAL / 5 + 0.001) end
      end
      assert.equal(3, #Calls())
      for _, call in ipairs(Calls()) do assert.equal(Box("browse"), call.box) end
      ClearCalls()
    end)

    it("no re-send while the AH isn't the active frame, or with no target", function()
      wow.SetSmartNavigationActiveFrame(CreateFrame("Frame"))
      ClearCalls()
      Poll()
      AssertNoCall()
      wow.SetSmartNavigationActiveFrame(ah)
      SetMouse(true)
      AssertOneCall(nil)
      Poll()
      AssertNoCall()
    end)
  end)

  describe("the Blizzard guard (AC6)", function()
    local function StartOwned()
      Start(function(frame)
        wow.SetSmartNavigationActiveFrame(frame)
        wow.SetSmartNavigationScrolling(true) -- Blizzard opted the AH in itself
      end)
    end

    it("no call for the whole visit, even as the target changes, and no hint", function()
      StartOwned()
      Focus()
      Poll()
      wow.SetSmartNavigationButton(lists.categories.rows[1])
      Poll()
      SetEnabled(false)
      SetEnabled(true)
      wow.SetSmartNavigationScrolling(false)
      Poll()
      AssertNoCall()
      assert.is_nil(Registered())
      assert.is_false(Hint():IsShown())
      wow.FireEvent("AUCTION_HOUSE_CLOSED")
      AssertNoCall("no clear either")
    end)

    it("re-checks on the next visit: registers when Blizzard's flag is off", function()
      StartOwned()
      wow.FireEvent("AUCTION_HOUSE_CLOSED")
      wow.SetSmartNavigationScrolling(false)
      wow.FireEvent("AUCTION_HOUSE_SHOW")
      AssertOneCall(Box("browse"))
    end)

    it("the AH active with the flag off isn't Blizzard owning it", function()
      Start(function(frame) wow.SetSmartNavigationActiveFrame(frame) end)
      AssertOneCall(Box("browse"))
      assert.is_true(StickScroll.BlizzardScrolling())
    end)

    it("the flag on for another active frame isn't Blizzard owning the AH", function()
      Start(function()
        wow.SetSmartNavigationActiveFrame(CreateFrame("Frame"))
        wow.SetSmartNavigationScrolling(true)
      end)
      AssertOneCall(Box("browse"))
    end)

    it("our own registration isn't taken for Blizzard's later in the visit", function()
      wow.SetSmartNavigationActiveFrame(ah)
      assert.is_true(StickScroll.BlizzardScrolling()) -- from our box
      ClearCalls()
      wow.SetSmartNavigationButton(lists.categories.rows[1])
      Poll()
      AssertOneCall(Box("categories"))
      wow.FireEvent("AUCTION_HOUSE_SHOW") -- a second open event without a close
      wow.SetSmartNavigationButton(lists.browse.rows[1])
      Poll()
      AssertOneCall(Box("browse"))
    end)

    it("an unreadable active frame counts as not owned", function()
      local calls = {}
      Start(function()
        _G.SmartNavigation = {
          rightStickScrolling = true,
          GetCurrentButton = function() return nil end,
          GetActiveFrame = function() error("boom") end,
          SetScrollFrameForFrame = function(_, frame, box) calls[#calls + 1] = { frame = frame, box = box } end,
        }
      end)
      assert.equal(1, #calls)
      assert.equal(ah, calls[1].frame)
      assert.equal(Box("browse"), calls[1].box)
    end)
  end)

  describe("the hint (AC7)", function()
    it("shows centred on the registered list's thumb, anchored (not parented), one strata step above", function()
      Thumb("browse"):SetFrameStrata("MEDIUM")
      Thumb("browse"):SetFrameLevel(40)
      Focus()
      local hint = Hint()
      assert.is_true(hint:IsVisible())
      assert.same({ { "CENTER", Thumb("browse"), "CENTER", 0, 0 } }, hint.points)
      assert.equal(_G.UIParent, hint:GetParent())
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
        assert.equal(hintStrata, StickScroll.StrataAbove(thumbStrata), thumbStrata)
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

    it("follows the thumb's level when it changes; caps at 10000", function()
      Focus()
      Thumb("browse"):SetFrameLevel(70)
      Poll()
      assert.equal(71, Hint():GetFrameLevel())
      Thumb("browse"):SetFrameLevel(10000)
      Poll()
      assert.equal(10000, Hint():GetFrameLevel())
    end)

    it("moves to the new registered list's thumb; isn't re-anchored while it stays the same", function()
      Focus()
      local points = Hint().points
      Poll()
      assert.equal(points, Hint().points)
      wow.SetSmartNavigationButton(lists.categories.rows[1])
      Poll()
      assert.same({ { "CENTER", Thumb("categories"), "CENTER", 0, 0 } }, Hint().points)
      assert.is_true(Hint():IsVisible())
    end)

    it("hides for range 0 or below 0.01, a hidden or missing thumb; the registration stays", function()
      Focus()
      ClearCalls()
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
      AssertNoCall()
      assert.equal(lists.browse, Registered())
    end)

    it("hides while nothing is registered", function()
      Focus()
      SetMouse(true)
      assert.is_false(Hint():IsShown())
      SetMouse(false)
      Focus()
      assert.is_true(Hint():IsShown())
      ShowOnly("categories")
      Poll()
      assert.is_false(Hint():IsShown())
    end)

    it("focus lost hides it at once and keeps the registration (no nil call)", function()
      Focus()
      ClearCalls()
      wow.SetGamepadFocus(ah, false)
      assert.is_false(Hint():IsVisible())
      assert.same({}, Hint().points)
      AssertNoCall()
      assert.equal(lists.browse, Registered())
      Focus()
      assert.is_true(Hint():IsVisible())
    end)

    it("hides with no atlas; re-reads the atlas on the next event-driven sync, not on polls", function()
      wow.knownAtlases[HINT_ATLAS] = nil
      Focus()
      assert.is_false(Hint():IsShown())
      wow.knownAtlases[HINT_ATLAS] = true
      Poll()
      assert.is_false(Hint():IsShown())
      wow.FireEvent("GAME_PAD_ACTIVE_CHANGED", true)
      assert.is_true(Hint():IsShown())
    end)

    it("re-reads the atlas when a list gets registered from the poll", function()
      Focus()
      ah.BuyDialog:Show()
      Poll()
      assert.is_false(Hint():IsShown())
      wow.knownAtlases[HINT_ATLAS] = nil
      ah.BuyDialog:Hide()
      Poll()
      assert.is_false(Hint():IsShown())
      wow.knownAtlases[HINT_ATLAS] = true
      ah.BuyDialog:Show()
      Poll()
      ah.BuyDialog:Hide()
      Poll()
      assert.is_true(Hint():IsShown())
    end)

    it("missing TabSwitch focus getter hides it; the registration stays (AC12)", function()
      Focus()
      ClearCalls()
      ns.TabSwitch.IsControllerFocused = nil
      Poll()
      assert.is_false(Hint():IsShown())
      AssertNoCall()
    end)
  end)

  describe("no stick, no scrolling, no camera (AC9, AC10)", function()
    it("no ScrollBox is scrolled and the camera stick isn't taken", function()
      Focus()
      wow.SetSmartNavigationButton(lists.categories.rows[1])
      Poll()
      assert.is_true(wow.FireGamePadStick("Camera", 0, 1))
      assert.is_true(wow.FireGamePadStick("Right", 0, 1))
      wow.RunOnUpdate(0.1)
      wow.SetSmartNavigationButton(lists.browse.rows[1])
      Poll()
      for _, name in ipairs(wow.AUCTION_HOUSE_LIST_NAMES) do
        assert.same({}, Box(name).percentageCalls, name)
      end
      ClearCalls()
    end)

    it("reads only the allowed smart-navigation keys; no other call, no write", function()
      Focus()
      wow.SetSmartNavigationActiveFrame(ah)
      wow.SetSmartNavigationButton(lists.categories.rows[1])
      Poll()
      SetMouse(true)
      wow.FireEvent("AUCTION_HOUSE_CLOSED")
      local allowed = { GetCurrentButton = true, GetActiveFrame = true, rightStickScrolling = true,
        SetScrollFrameForFrame = true }
      for _, key in ipairs(wow.smartNavigationReads) do assert.is_true(allowed[key] == true, key) end
      ClearCalls()
    end)

    it("no Auction House API read and no binding", function()
      Focus()
      Poll()
      EnterCombat()
      LeaveCombat()
      assert.same({}, wow.auctionHouseAPIReads)
      for owner in pairs(wow.overrideBindings) do assert.are_not.equal(Hint(), owner) end
      ClearCalls()
    end)
  end)

  describe("missing pieces (AC12)", function()
    it("without smart navigation: no error, one attempt per target change, the hint still works", function()
      Start(function() _G.SmartNavigation = nil end)
      assert.equal("done", StickScroll.GetStatus(KEY))
      assert.equal(lists.browse, Registered())
      Focus()
      assert.is_true(Hint():IsShown())
      Poll()
      ShowOnly("itemSell")
      Poll()
      assert.equal(lists.itemSell, Registered())
    end)

    it("a missing or raising setter is tried once per target change, not every poll", function()
      local attempts = 0
      Start(function()
        _G.SmartNavigation = {
          GetCurrentButton = function() return nil end,
          GetActiveFrame = function() return ah end,
          rightStickScrolling = false,
          SetScrollFrameForFrame = function()
            attempts = attempts + 1
            error("boom")
          end,
        }
      end)
      assert.equal(1, attempts)
      ShowOnly("itemSell")
      Poll()
      assert.equal(2, attempts)
      -- The AH is active and the flag reads off, so the poll re-sends: once per tick at most.
      Poll()
      assert.equal(3, attempts)
      _G.SmartNavigation.SetScrollFrameForFrame = nil
      ShowOnly("browse")
      Poll()
      Poll()
      assert.equal(lists.browse, Registered())
    end)

    it("a missing GetActiveFrame: no re-send, no error", function()
      local calls = 0
      Start(function()
        _G.SmartNavigation = {
          GetCurrentButton = function() return nil end,
          rightStickScrolling = false,
          SetScrollFrameForFrame = function() calls = calls + 1 end,
        }
      end)
      for _ = 1, 3 do Poll() end
      assert.equal(1, calls)
    end)

    it("missing lists or ScrollBox: nothing to register", function()
      ClearCalls()
      lists.browse.ScrollBox = nil
      lists.categories.ScrollBox = nil
      Poll()
      AssertOneCall(nil)
      ah.BrowseResultsFrame = nil
      Poll()
      AssertNoCall()
    end)

    it("missing AHBuyConfirm / AHQuantityPicker modules or getters count as not shown", function()
      ClearCalls()
      ns.AHBuyConfirm = nil
      ns.AHQuantityPicker = nil
      Poll()
      ns.AHBuyConfirm = { IsDialogVisible = "no" }
      ns.AHQuantityPicker = { IsOpen = function() error("boom") end }
      Poll()
      AssertNoCall()
      assert.equal(lists.browse, Registered())
    end)

    it("missing ControllerUI style check clears the registration", function()
      ClearCalls()
      _G.C_InputInterfaceStyle = nil
      Poll()
      AssertOneCall(nil)
    end)

    it("the AH frame removed after setup: cleared without a call on a missing window", function()
      ClearCalls()
      _G.AuctionHouseFrame = nil
      Poll()
      AssertNoCall()
      assert.is_nil(Registered())
    end)
  end)

  describe("the poll", function()
    it("runs while the AH is open or visible, or something is registered; stops after a close", function()
      assert.is_true(StickScroll.IsPolling())
      wow.FireEvent("AUCTION_HOUSE_CLOSED")
      ah:Hide()
      Poll()
      assert.is_false(StickScroll.IsPolling())
      wow.FireEvent("AUCTION_HOUSE_SHOW")
      assert.is_true(StickScroll.IsPolling())
      ClearCalls()
    end)

    it("doesn't run on the hint", function()
      assert.is_nil(Hint().scripts.OnUpdate)
    end)
  end)
end)
