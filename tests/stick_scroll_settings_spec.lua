-- Spec 022 T1: the stickScroll settings shape, the one-time upgrade of spec 021's ahStickScroll
-- (AC11), the master x window gate (AC8) and the setting part of AC5 (off sends nil, on sends the box).
local wow = require("tests.wow_stubs")

local DEFAULTS = { enabled = true, windows = { AuctionHouse = true, Communities = true } }

local function AHEntry(ns)
  for _, entry in ipairs(ns.StickScroll.GetWindows()) do
    if entry.key == "AuctionHouse" then return entry end
  end
  return nil
end

describe("StickScroll settings upgrade (spec 022 AC11)", function()
  describe("the pure upgrade function", function()
    local Migrate

    before_each(function()
      Migrate = wow.LoadAddon().StickSettings.MigrateSaved
    end)

    it("ahStickScroll off and no stickScroll: only the AH child carries over", function()
      local db = { ahStickScroll = { enabled = false } }
      Migrate(db)
      assert.same({ stickScroll = { windows = { AuctionHouse = false } } }, db)
    end)

    it("anything other than an explicit false leaves no stickScroll (the default)", function()
      for _, old in ipairs({ { enabled = true }, "junk", { enabled = "no" }, true, false, 0, {} }) do
        local db = { ahStickScroll = old }
        Migrate(db)
        assert.same({}, db)
      end
      local db = {}
      Migrate(db)
      assert.same({}, db)
    end)

    it("an existing stickScroll is untouched (same table, same values)", function()
      local existing = { enabled = true, windows = { AuctionHouse = true } }
      local db = { stickScroll = existing, ahStickScroll = { enabled = false } }
      Migrate(db)
      assert.equal(existing, db.stickScroll)
      assert.same({ enabled = true, windows = { AuctionHouse = true } }, existing)
      assert.is_nil(db.ahStickScroll)
      local junk = { stickScroll = "junk", ahStickScroll = { enabled = false } }
      Migrate(junk)
      assert.same({ stickScroll = "junk" }, junk) -- the merge repairs it later
    end)

    it("a second run changes nothing", function()
      local db = { ahStickScroll = { enabled = false } }
      Migrate(db)
      local after = db.stickScroll
      Migrate(db)
      assert.equal(after, db.stickScroll)
      assert.same({ stickScroll = { windows = { AuctionHouse = false } } }, db)
    end)

    it("a non-table argument is ignored", function()
      for _, value in ipairs({ "x", 1, true }) do
        assert.has_no.errors(function() Migrate(value) end)
      end
      assert.has_no.errors(function() Migrate(nil) end)
    end)
  end)

  describe("through ADDON_LOADED", function()
    local function Load(saved)
      return wow.LoadAndInit({ savedVariables = { SofaboundDB = saved } })
    end

    it("ahStickScroll off: AH child off, Communities and the master on, ahStickScroll gone", function()
      local saved = { schemaVersion = 1, ahStickScroll = { enabled = false } }
      local ns = Load(saved)
      assert.equal(saved, ns.db)
      assert.same({ enabled = true, windows = { AuctionHouse = false, Communities = true } }, saved.stickScroll)
      assert.is_nil(saved.ahStickScroll)
      assert.is_false(AHEntry(ns).IsEnabled())
    end)

    it("true, missing, junk or a non-false enabled: all on, ahStickScroll gone", function()
      local cases = { { enabled = true }, "junk", { enabled = "no" }, 5, nil } -- [5]: a missing value
      for i = 1, 5 do
        local saved = { schemaVersion = 1, ahStickScroll = cases[i] }
        local ns = Load(saved)
        assert.same(DEFAULTS, saved.stickScroll, "case " .. i)
        assert.is_nil(saved.ahStickScroll, "case " .. i)
        assert.is_true(AHEntry(ns).IsEnabled(), "case " .. i)
      end
    end)

    it("an existing stickScroll is kept even when ahStickScroll was off", function()
      local windows = { AuctionHouse = true, Communities = false }
      local existing = { enabled = true, windows = windows }
      local saved = { schemaVersion = 1, stickScroll = existing, ahStickScroll = { enabled = false } }
      local ns = Load(saved)
      assert.equal(existing, ns.db.stickScroll)
      assert.equal(windows, ns.db.stickScroll.windows)
      assert.same({ enabled = true, windows = { AuctionHouse = true, Communities = false } }, existing)
      assert.is_nil(saved.ahStickScroll)
      assert.is_true(AHEntry(ns).IsEnabled())
    end)

    it("a second load of the upgraded data is a no-op", function()
      local saved = { schemaVersion = 1, ahStickScroll = { enabled = false } }
      Load(saved)
      local stickScroll, windows = saved.stickScroll, saved.stickScroll.windows
      Load(saved)
      assert.equal(stickScroll, saved.stickScroll)
      assert.equal(windows, saved.stickScroll.windows)
      assert.same({ enabled = true, windows = { AuctionHouse = false, Communities = true } }, saved.stickScroll)
      assert.is_nil(saved.ahStickScroll)
    end)

    it("a fresh install gets the defaults and no ahStickScroll", function()
      local ns = wow.LoadAndInit()
      assert.same(DEFAULTS, ns.db.stickScroll)
      assert.is_nil(ns.db.ahStickScroll)
      assert.is_nil(ns.DB_DEFAULTS.ahStickScroll)
    end)

    it("a saved stickScroll of the wrong type is repaired by the merge", function()
      local saved = { schemaVersion = 1, stickScroll = "junk", ahStickScroll = { enabled = false } }
      Load(saved)
      assert.same(DEFAULTS, saved.stickScroll)
      assert.is_nil(saved.ahStickScroll)
    end)
  end)
end)

describe("StickScroll window gate (spec 022 AC8)", function()
  it("a window is on only when the master and its switch are both on", function()
    local ns = wow.LoadAndInit()
    local entry, settings = AHEntry(ns), ns.db.stickScroll
    local cases = {
      { true, true, true },
      { true, false, false },
      { false, true, false },
      { false, false, false },
      { nil, nil, true }, -- missing keys count as on
    }
    for _, case in ipairs(cases) do
      settings.enabled, settings.windows.AuctionHouse = case[1], case[2]
      assert.equal(case[3], entry.IsEnabled(), tostring(case[1]) .. " x " .. tostring(case[2]))
    end
  end)

  it("the AH switch doesn't depend on the Communities switch", function()
    local ns = wow.LoadAndInit()
    ns.db.stickScroll.windows.Communities = false
    assert.is_true(AHEntry(ns).IsEnabled())
    assert.is_false(ns.StickSettings.WindowEnabled("Communities"))
    assert.is_true(ns.StickSettings.WindowEnabled("AuctionHouse"))
  end)

  it("missing or broken tables count as on, and the master still gates a broken windows table", function()
    local ns = wow.LoadAndInit()
    local entry = AHEntry(ns)
    ns.db.stickScroll.windows = "junk"
    assert.is_true(entry.IsEnabled())
    ns.db.stickScroll.enabled = false
    assert.is_false(entry.IsEnabled())
    ns.db.stickScroll = 7
    assert.is_true(entry.IsEnabled())
    ns.db = nil
    assert.is_true(entry.IsEnabled())
  end)

  it("reads the tables at call time (replaced tables are seen)", function()
    local ns = wow.LoadAndInit()
    local entry = AHEntry(ns)
    ns.db.stickScroll = { enabled = true, windows = { AuctionHouse = false } }
    assert.is_false(entry.IsEnabled())
  end)
end)

describe("StickScroll settings drive the registration (spec 022 AC5, setting part)", function()
  local ah, lists
  local MASTER = "SOFABOUND_STICKSCROLL_ENABLED"
  local CHILD = "SOFABOUND_STICKSCROLL_WINDOW_AuctionHouse"

  local function Calls() return wow.smartNavigationScrollCalls end
  local function ClearCalls() wow.smartNavigationScrollCalls = {} end
  local function Setting(variable) return wow.settingsUI.settings[variable] end

  local function AssertOneCall(box)
    assert.equal(1, #Calls())
    assert.equal(ah, Calls()[1].frame)
    assert.equal(box, Calls()[1].box)
    assert.is_nil(Calls()[1].refused)
    ClearCalls()
  end

  before_each(function()
    wow.LoadAddon()
    wow.InstallGamepadUI()
    wow.SetInputStyle("Gamepad")
    wow.InstallSettings()
    wow.MakeSmartNavigation()
    wow.FireEvent("ADDON_LOADED", wow.ADDON_NAME)
    ah = wow.MakeAuctionHouse()
    lists = wow.MakeAuctionHouseLists(ah)
    for _, name in ipairs(wow.AUCTION_HOUSE_LIST_NAMES) do
      local list = lists[name]
      list:Hide()
      if list:GetParent() ~= ah then list:GetParent():Hide() end
    end
    wow.SetAuctionHouseListShown(lists.browse, true)
    wow.SetListScroll(lists.browse, 1000, 500)
    wow.SetSmartNavigationPanel(ah, true)
    wow.loadedAddOns.Blizzard_AuctionHouseUI = true
    wow.FireEvent("AUCTION_HOUSE_SHOW")
    wow.FireEvent("ADDON_LOADED", "Blizzard_AuctionHouseUI")
    AssertOneCall(lists.browse.ScrollBox)
  end)

  after_each(function()
    assert.same({}, wow.blocked)
  end)

  it("the master off sends nil, on sends the box again", function()
    Setting(MASTER):SetValue(false)
    AssertOneCall(nil)
    Setting(MASTER):SetValue(true)
    AssertOneCall(lists.browse.ScrollBox)
  end)

  it("the AH child off sends nil, on sends the box again", function()
    Setting(CHILD):SetValue(false)
    AssertOneCall(nil)
    Setting(CHILD):SetValue(true)
    AssertOneCall(lists.browse.ScrollBox)
  end)

  it("the child back on while the master is off sends nothing; the master on then sends the box", function()
    Setting(MASTER):SetValue(false)
    AssertOneCall(nil)
    Setting(CHILD):SetValue(false)
    Setting(CHILD):SetValue(true)
    assert.same({}, Calls())
    Setting(MASTER):SetValue(true)
    AssertOneCall(lists.browse.ScrollBox)
  end)

  it("a change in combat waits for the end of combat", function()
    wow.FireEvent("PLAYER_REGEN_DISABLED")
    wow.inCombat = true
    Setting(MASTER):SetValue(false)
    assert.same({}, Calls())
    wow.inCombat = false
    wow.FireEvent("PLAYER_REGEN_ENABLED")
    AssertOneCall(nil)
  end)
end)
