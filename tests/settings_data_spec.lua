-- SettingsData (spec 038 T2): the pages and rows, and reading, writing and resetting their values.
local wow = require("tests.wow_stubs")
local deepcopy = require("pl.tablex").deepcopy

-- id, label, kind, default, parent, description (bold marks removed), per page, as in the spec.
local GENERAL = {
  { "minimapButton.enabled", "Minimap Button", "checkbox", true, nil,
    "Show the Sofabound button on the minimap. Click it to open the ring editor, or right-click it to open "
    .. "these settings." },
  { "whatsNew.enabled", "Show What's New", "checkbox", true, nil,
    "Open the What's New window by itself, once after an update." },
  { "whatsNew", "What's New", "button", nil, nil,
    "See what's new in Sofabound. You can also type /sofa new." },
}
local RINGS = {
  { "rings.enabled", "Controller Item Rings", "checkbox", true, nil,
    "Tap a ring's macro on an action bar to open it, and again to close it." },
  { "rings.style", "Default Ring Style", "select", "ring", "rings.enabled",
    "How rings open when their Style is Default.\nRing: a large ring in the middle of the screen.\n"
    .. "Flyout: icons around the ring's action bar button.\nYou can change each ring's Style in the ring editor." },
  { "ringFlick", "Use Slices With", "select", true, "rings.enabled",
    "Flick: push the right stick toward a slice and let go to use it.\n"
    .. "Press A: push the right stick toward a slice, then press A to use it. B closes the ring.\n"
    .. "Both change a game controller setting while a ring is open." },
  { "ringFlyoutHints", "Flyout Button Hints", "checkbox", true, "ringFlick",
    "Show what A and B do beside an open flyout. The Ring style always shows it.\n"
    .. "Only used when Use Slices With is set to Press A." },
  { "ringEditor", "Ring Editor", "button", nil, "rings.enabled",
    "Add rings, fill them with slices and place them on your action bars." },
}
local WINDOWS = {
  { "tabSwitch.enabled", "Bumper Tab Switching", "checkbox", true, nil,
    "While using a controller, LB and RB switch tabs in the windows below." },
  { "tabSwitch.windows.AuctionHouse", "Auction House", "checkbox", true, "tabSwitch.enabled",
    "Switch between Buy, Sell and Auctions." },
  { "tabSwitch.windows.Communities", "Communities", "checkbox", true, "tabSwitch.enabled",
    "Switch between Chat, Roster and the guild tabs." },
  { "tabSwitch.windows.Options", "Options", "checkbox", true, "tabSwitch.enabled",
    "Switch between the game's options and AddOns." },
  { "stickScroll.enabled", "Right Stick Scrolling", "checkbox", true, nil,
    "While using a controller, the right stick scrolls the list your cursor is in, or the main list, in the "
    .. "windows below." },
  { "stickScroll.windows.AuctionHouse", "Auction House", "checkbox", true, "stickScroll.enabled",
    "Scroll search results, sell lists and your auctions." },
  { "stickScroll.windows.Communities", "Communities", "checkbox", true, "stickScroll.enabled",
    "Scroll chat, the roster and guild pages." },
  { "flightList.enabled", "Flight List", "checkbox", true, nil,
    "While using a controller, show a list of flights beside the flight map. Press LB or RB to move between the "
    .. "map and the list." },
}
local AUCTION = {
  { "ahBuyConfirm.enabled", "Buy Confirmation", "checkbox", true, nil,
    "While using a controller, A buys and B cancels in the Buy dialog." },
  { "ahXShortcuts.enabled", "X Button Shortcuts", "checkbox", true, nil,
    "While using a controller, tap X to go to the quantity. Hold X until the circle fills, then release it to "
    .. "buy, buy out or post." },
  { "ahSearchShortcuts.enabled", "Search Shortcuts", "checkbox", true, nil,
    "While using a controller on the Buy tab, Select goes to the search box and Start goes to Filter." },
  { "ahSellPlace.enabled", "Sell Slot Jump", "checkbox", true, nil,
    "While using a controller, opening the Sell tab with an item on your cursor takes you to the Sell slot. "
    .. "Press A to place the item and go to its price." },
}
local SOCIAL = {
  { "buffThanks.who", "Thank Players for Buffs", "select", "off", nil,
    "Your character uses the /thank emote when another player gives you a buff that lasts 5 minutes or more.\n"
    .. "My Group: players in your party or raid.\nNot in My Group: all other players.\n"
    .. "Each player is thanked at most once every 5 minutes. Buffs you get in combat are skipped." },
  { "buffThanks.delay", "Thank-You Delay", "select", "2", "buffThanks.who",
    "How long your character waits after the buff before using the /thank emote.\n"
    .. "Random: 1 to 3 seconds, different each time.\n"
    .. "If combat starts during the wait, the thank-you is skipped." },
}

-- Each setting: the module function it calls, and a value that isn't its default.
local CALLS = {
  ["rings.enabled"] = { "Rings", "SettingsChanged", false },
  ["rings.style"] = { "Rings", "StyleChanged", "flyout" },
  ["ringFlick"] = { "RingFlick", "SettingsChanged", false },
  ["ringFlyoutHints"] = { "RingHint", "SettingsChanged", false },
  ["minimapButton.enabled"] = { "MinimapButton", "SettingsChanged", false },
  ["whatsNew.enabled"] = { "WhatsNew", "SettingsChanged", false },
  ["tabSwitch.enabled"] = { "TabSwitch", "SettingsChanged", false },
  ["tabSwitch.windows.AuctionHouse"] = { "TabSwitch", "SettingsChanged", false },
  ["tabSwitch.windows.Communities"] = { "TabSwitch", "SettingsChanged", false },
  ["tabSwitch.windows.Options"] = { "TabSwitch", "SettingsChanged", false },
  ["stickScroll.enabled"] = { "StickScroll", "SettingsChanged", false },
  ["stickScroll.windows.AuctionHouse"] = { "StickScroll", "SettingsChanged", false },
  ["stickScroll.windows.Communities"] = { "StickScroll", "SettingsChanged", false },
  ["ahBuyConfirm.enabled"] = { "AHBuyConfirm", "SettingsChanged", false },
  ["ahXShortcuts.enabled"] = { "AHXShortcuts", "SettingsChanged", false },
  ["ahSearchShortcuts.enabled"] = { "AHSearchShortcuts", "SettingsChanged", false },
  ["ahSellPlace.enabled"] = { "AHSellPlace", "SettingsChanged", false },
  ["flightList.enabled"] = { "FlightList", "SettingsChanged", false },
  ["buffThanks.who"] = { "BuffThanks", "SettingsChanged", "notGroup" },
  ["buffThanks.delay"] = { "BuffThanks", "SettingsChanged", "random" },
}

describe("SettingsData (spec 038 T2)", function()
  local ns, Data, calls

  -- Replaces every module function a setting calls with one that logs the call and what was saved.
  local function Record()
    calls = {}
    for _, call in pairs(CALLS) do
      local name = call[1] .. "." .. call[2]
      ns[call[1]][call[2]] = function()
        calls[#calls + 1] = { name = name, saved = deepcopy(_G.SofaboundDB) }
      end
    end
  end

  local function Names()
    local names = {}
    for i, call in ipairs(calls) do names[i] = call.name end
    table.sort(names)
    return names
  end

  local function Rows()
    local rows = {}
    for _, page in ipairs(Data.Pages()) do
      for _, row in ipairs(page.rows) do rows[row.id] = row end
    end
    return rows
  end

  local function Path(id)
    local keys = {}
    for key in id:gmatch("[^%.]+") do keys[#keys + 1] = key end
    return keys
  end

  local function Saved(db, id)
    local keys = Path(id)
    for i = 1, #keys do db = db[keys[i]] end
    return db
  end

  local function Put(db, id, value)
    local keys = Path(id)
    for i = 1, #keys - 1 do db = db[keys[i]] end
    db[keys[#keys]] = value
  end

  -- Gives the parents of `id` the values that enable it, and the others their defaults.
  local function Ungrey(id)
    _G.SofaboundDB.ringFlick = id ~= "ringFlyoutHints"
    _G.SofaboundDB.buffThanks.who = id == "buffThanks.delay" and "everyone" or "off"
  end

  before_each(function()
    ns = wow.LoadAndInit()
    Data = ns.SettingsData
    Record()
  end)

  it("has the spec's pages, rows, order, kinds, defaults, parents and descriptions (AC1)", function()
    local pages = Data.Pages()
    local ids, labels = {}, {}
    for i, page in ipairs(pages) do ids[i], labels[i] = page.id, page.label end
    assert.same({ "general", "rings", "windows", "auctionHouse", "social" }, ids)
    assert.same({ "General", "Rings", "Windows", "Auction House", "Social" }, labels)
    for i, expected in ipairs({ GENERAL, RINGS, WINDOWS, AUCTION, SOCIAL }) do
      assert.equal(#expected, #pages[i].rows)
      for j, want in ipairs(expected) do
        local row = pages[i].rows[j]
        local plain = row.description:gsub("|cffffffff", ""):gsub("|r", "")
        assert.same({ want[1], want[2], want[3], want[4], want[5], want[6] },
          { row.id, row.label, row.kind, row.default, row.parent, plain })
      end
    end
    local rows = Rows()
    assert.same({ { value = "ring", text = "Ring" }, { value = "flyout", text = "Flyout" } },
      rows["rings.style"].choices)
    assert.same({ { value = true, text = "Flick" }, { value = false, text = "Press A" } },
      rows.ringFlick.choices)
    assert.same({ { value = "off", text = "Off" }, { value = "everyone", text = "Everyone" },
      { value = "group", text = "My Group" }, { value = "notGroup", text = "Not in My Group" } },
      rows["buffThanks.who"].choices)
    assert.same({ { value = "none", text = "No Delay" }, { value = "1", text = "1 Second" },
      { value = "2", text = "2 Seconds" }, { value = "3", text = "3 Seconds" },
      { value = "random", text = "Random" } }, rows["buffThanks.delay"].choices)
    assert.equal("Edit Rings", rows.ringEditor.button)
    assert.equal("Open What's New", rows.whatsNew.button)
    for _, bold in ipairs({ "Ring:", "Flyout:" }) do
      assert.truthy(rows["rings.style"].description:find("|cffffffff" .. bold .. "|r", 1, true), bold)
    end
    for _, bold in ipairs({ "Flick:", "Press A:" }) do
      assert.truthy(rows.ringFlick.description:find("|cffffffff" .. bold .. "|r", 1, true), bold)
    end
    for _, bold in ipairs({ "My Group:", "Not in My Group:" }) do
      assert.truthy(rows["buffThanks.who"].description:find("|cffffffff" .. bold .. "|r", 1, true), bold)
    end
    assert.truthy(rows["buffThanks.delay"].description:find("|cffffffffRandom:|r", 1, true))
  end)

  it("finds a row by its id, on any page, and gives nil without its module", function()
    for id in pairs(CALLS) do assert.equal(id, Data.Row(id).id) end
    assert.is_nil(Data.Row("nothing"))
    ns.WhatsNew.SettingsChanged = nil
    assert.is_nil(Data.Row("whatsNew.enabled"))
  end)

  it("lists the window children in GetWindows() order, an extra window included (AC1)", function()
    local extra = { key = "Extra", displayName = "Extra Window" }
    for _, module in ipairs({ "TabSwitch", "StickScroll" }) do
      local windows = ns[module].GetWindows()
      table.insert(windows, 1, extra)
      ns[module].GetWindows = function() return windows end
    end
    local ids = {}
    for i, row in ipairs(Data.Pages()[3].rows) do ids[i] = row.id end
    assert.same({
      "tabSwitch.enabled", "tabSwitch.windows.Extra", "tabSwitch.windows.AuctionHouse",
      "tabSwitch.windows.Communities", "tabSwitch.windows.Options", "stickScroll.enabled",
      "stickScroll.windows.Extra", "stickScroll.windows.AuctionHouse", "stickScroll.windows.Communities",
      "flightList.enabled",
    }, ids)
    assert.equal("Extra Window", Rows()["tabSwitch.windows.Extra"].label)
  end)

  it("leaves out the rows of a missing module or function, and an empty page", function()
    local function Ids()
      local ids = {}
      for _, page in ipairs(Data.Pages()) do
        ids[#ids + 1] = "page:" .. page.id
        for _, row in ipairs(page.rows) do ids[#ids + 1] = row.id end
      end
      return table.concat(ids, " ") .. " "
    end
    local all = Ids()
    local function Without(module, func, gone)
      local saved = ns[module]
      if func then
        local copy = {}
        for key, value in pairs(saved) do copy[key] = value end
        copy[func] = nil
        ns[module] = copy
      else
        ns[module] = nil
      end
      local expected = all
      for _, id in ipairs(gone) do
        local found
        expected, found = expected:gsub(id:gsub("%.", "%%.") .. " ", "")
        assert.equal(1, found, id)
      end
      assert.equal(expected, Ids(), module .. " " .. tostring(func))
      ns[module] = saved
    end
    local rings = { "page:rings", "rings.enabled", "rings.style", "ringFlick", "ringFlyoutHints", "ringEditor" }
    local tabs = { "tabSwitch.enabled", "tabSwitch.windows.AuctionHouse", "tabSwitch.windows.Communities",
      "tabSwitch.windows.Options" }
    local sticks = { "stickScroll.enabled", "stickScroll.windows.AuctionHouse", "stickScroll.windows.Communities" }
    Without("Rings", nil, rings)
    Without("Rings", "SettingsChanged", rings)
    Without("Rings", "StyleChanged", { "rings.style" })
    Without("RingFlick", nil, { "ringFlick", "ringFlyoutHints" })
    Without("RingHint", nil, { "ringFlyoutHints" })
    Without("RingEditor", "Open", { "ringEditor" })
    Without("MinimapButton", "SettingsChanged", { "minimapButton.enabled" })
    Without("WhatsNew", nil, { "whatsNew.enabled", "whatsNew" })
    Without("WhatsNew", "SettingsChanged", { "whatsNew.enabled" })
    Without("WhatsNew", "OpenFromSettings", { "whatsNew" })
    Without("TabSwitch", nil, tabs)
    Without("TabSwitch", "GetWindows", { tabs[2], tabs[3], tabs[4] })
    Without("StickScroll", "SettingsChanged", sticks)
    Without("FlightList", nil, { "flightList.enabled" })
    Without("FlightList", "SettingsChanged", { "flightList.enabled" })
    Without("BuffThanks", nil, { "page:social", "buffThanks.who", "buffThanks.delay" })
    Without("BuffThanks", "SettingsChanged", { "page:social", "buffThanks.who", "buffThanks.delay" })
    for _, row in ipairs(AUCTION) do
      local module = CALLS[row[1]][1]
      Without(module, "SettingsChanged", { row[1] })
    end
    ns.AHBuyConfirm, ns.AHXShortcuts, ns.AHSearchShortcuts, ns.AHSellPlace = nil, nil, nil, nil
    assert.equal(4, #Data.Pages())
  end)

  it("reads and writes each setting's key, then calls its module once (AC2)", function()
    for id, call in pairs(CALLS) do
      local row = Rows()[id]
      local default, other = row.default, call[3]
      Ungrey(id)
      assert.equal(default, Data.Get(row), id)
      for _, value in ipairs({ other, default }) do
        local expected = deepcopy(_G.SofaboundDB)
        Put(expected, id, value)
        calls = {}
        assert.is_true(Data.Set(row, value), id)
        assert.same(expected, _G.SofaboundDB, id)
        assert.same({ call[1] .. "." .. call[2] }, Names(), id)
        assert.same(expected, calls[1].saved, id) -- written before the call
        assert.equal(value, Data.Get(row), id)
      end
      calls = {}
      assert.is_false(Data.Set(row, default), id)
      assert.same({}, calls, id)
    end
  end)

  it("treats a missing or invalid value as the default and writes nothing", function()
    local invalid = { "junk", 1, {}, "false" }
    for id in pairs(CALLS) do
      local row = Rows()[id]
      Ungrey(id)
      for i = 0, #invalid do
        Put(_G.SofaboundDB, id, invalid[i]) -- invalid[0] is nil: missing
        local before = deepcopy(_G.SofaboundDB)
        assert.equal(row.default, Data.Get(row), id)
        assert.is_false(Data.Set(row, row.default), id)
        assert.is_false(Data.Set(row, "other"), id)
        assert.is_false(Data.Set(row, nil), id)
        assert.same(before, _G.SofaboundDB, id)
      end
      Put(_G.SofaboundDB, id, row.default)
    end
    assert.same({}, calls)
  end)

  it("reads SofaboundDB when called and never replaces an unusable table", function()
    local row = Rows()["rings.enabled"]
    _G.SofaboundDB.rings = 5
    assert.is_true(Data.Get(row))
    assert.is_false(Data.Set(row, false))
    assert.equal(5, _G.SofaboundDB.rings)
    _G.SofaboundDB.rings = { enabled = false }
    assert.is_false(Data.Get(row))
    assert.same({}, calls)
  end)

  it("greys a master's children, which keep their values and refuse Set (AC3)", function()
    Ungrey("buffThanks.delay")
    for _, master in ipairs({ "rings.enabled", "tabSwitch.enabled", "stickScroll.enabled" }) do
      local rows = Rows()
      Data.Set(rows[master], false)
      calls = {}
      for id, row in pairs(rows) do
        local child = row.parent == master
        if child then
          assert.is_false(Data.IsEnabled(row), id)
          if CALLS[id] then
            assert.is_false(Data.Set(row, CALLS[id][3]), id)
            assert.equal(row.default, Saved(_G.SofaboundDB, id), id)
          end
        elseif id ~= "ringFlyoutHints" then -- greyed by Flick too: see the next test
          assert.is_true(Data.IsEnabled(row), id)
        end
      end
      assert.same({}, calls)
      Data.Set(rows[master], true)
    end
  end)

  it("Flyout Button Hints is greyed by Flick or rings off, keeps its value, refuses Set (spec 043 AC12)", function()
    local db, rows = _G.SofaboundDB, Rows()
    local row = rows.ringFlyoutHints
    assert.is_true(Data.Get(row))
    for _, value in ipairs({ true, false }) do
      db.ringFlyoutHints = value
      for _, case in ipairs({ { true, true }, { true, false }, { false, true }, { false, false } }) do
        db.rings.enabled, db.ringFlick = case[1], case[2]
        local enabled = case[1] and not case[2]
        assert.equal(enabled, Data.IsEnabled(row))
        assert.equal(value, Data.Get(row))
        if not enabled then
          assert.is_false(Data.Set(row, not value))
          assert.equal(value, db.ringFlyoutHints)
        end
      end
    end
    -- At once after the choice changes.
    db.rings.enabled, db.ringFlick = true, true
    assert.is_true(Data.Set(rows.ringFlick, false))
    assert.is_true(Data.IsEnabled(row))
    assert.is_true(Data.Set(row, true))
    assert.is_true(Data.Set(row, false))
    assert.is_true(Data.Set(rows.ringFlick, true))
    assert.is_false(Data.IsEnabled(row))
    calls = {}
    assert.is_true(Data.Reset("rings")) -- while it's greyed
    assert.is_true(db.ringFlyoutHints)
    assert.same({ "RingHint.SettingsChanged" }, Names())
  end)

  it("Thank-You Delay is greyed only while thanking is Off or invalid, and keeps its value (spec 046 AC13)", function()
    local db, rows = _G.SofaboundDB, Rows()
    local row = rows["buffThanks.delay"]
    for _, who in ipairs({ "off", "junk", 5, "everyone", "group", "notGroup" }) do
      db.buffThanks.who, db.buffThanks.delay = who, "3"
      local enabled = who == "everyone" or who == "group" or who == "notGroup"
      assert.equal(enabled, Data.IsEnabled(row), who)
      assert.equal("3", Data.Get(row), who)
      assert.equal(enabled, Data.Set(row, "none"), who)
      assert.equal(enabled and "none" or "3", db.buffThanks.delay, who)
    end
    assert.is_true(Data.Set(rows["buffThanks.who"], "off"))
    assert.is_false(Data.IsEnabled(row))
    calls = {}
    assert.is_true(Data.Reset("social")) -- while it's greyed
    assert.equal("2", db.buffThanks.delay)
    assert.same({ "BuffThanks.SettingsChanged" }, Names())
  end)

  describe("Reset (AC10)", function()
    local function ChangeAll()
      for id, call in pairs(CALLS) do Put(_G.SofaboundDB, id, call[3]) end
      _G.SofaboundDB.minimapButton.angle = 12
      _G.SofaboundDB.whatsNew.seen = "0.1.0"
      _G.SofaboundDB.rings.list = { "account" }
      _G.SofaboundCharDB.rings.list = { { id = "x", style = "flyout" } }
    end

    local function AssertPages(reset)
      for i, expected in ipairs({ GENERAL, RINGS, WINDOWS, AUCTION, SOCIAL }) do
        for _, want in ipairs(expected) do
          local id = want[1]
          if CALLS[id] then
            local value = want[4]
            if not reset[i] then value = CALLS[id][3] end
            assert.equal(value, Saved(_G.SofaboundDB, id), id)
          end
        end
      end
      assert.equal(12, _G.SofaboundDB.minimapButton.angle)
      assert.equal("0.1.0", _G.SofaboundDB.whatsNew.seen) -- so the window isn't brought back (spec 041 AC5)
      assert.same({ "account" }, _G.SofaboundDB.rings.list)
      assert.same({ { id = "x", style = "flyout" } }, _G.SofaboundCharDB.rings.list)
    end

    local GENERAL_CALLS = { "MinimapButton.SettingsChanged", "WhatsNew.SettingsChanged" }
    local RINGS_CALLS = { "RingFlick.SettingsChanged", "RingHint.SettingsChanged", "Rings.SettingsChanged",
      "Rings.StyleChanged" }

    it("resets every setting, greyed ones too, calling each function once after the writes", function()
      ChangeAll()
      assert.is_true(Data.Reset())
      AssertPages({ true, true, true, true, true })
      assert.same({
        "AHBuyConfirm.SettingsChanged", "AHSearchShortcuts.SettingsChanged", "AHSellPlace.SettingsChanged",
        "AHXShortcuts.SettingsChanged", "BuffThanks.SettingsChanged", "FlightList.SettingsChanged",
        "MinimapButton.SettingsChanged", "RingFlick.SettingsChanged", "RingHint.SettingsChanged",
        "Rings.SettingsChanged", "Rings.StyleChanged",
        "StickScroll.SettingsChanged", "TabSwitch.SettingsChanged", "WhatsNew.SettingsChanged",
      }, Names())
      for _, call in ipairs(calls) do assert.same(_G.SofaboundDB, call.saved, call.name) end
    end)

    it("resets one page only", function()
      for i, page in ipairs({ "general", "rings", "windows", "auctionHouse", "social" }) do
        ChangeAll()
        calls = {}
        assert.is_true(Data.Reset(page))
        AssertPages({ [i] = true })
        if page == "general" then assert.same(GENERAL_CALLS, Names()) end
        if page == "rings" then assert.same(RINGS_CALLS, Names()) end
        if page == "windows" then
          assert.same({
            "FlightList.SettingsChanged", "StickScroll.SettingsChanged", "TabSwitch.SettingsChanged",
          }, Names())
        end
        if page == "social" then assert.same({ "BuffThanks.SettingsChanged" }, Names()) end
      end
    end)

    it("an error in one module is reported and doesn't stop the others", function()
      ChangeAll()
      ns.Rings.SettingsChanged = function() error("broken module") end
      assert.is_true(Data.Reset())
      AssertPages({ true, true, true, true, true })
      assert.equal(13, #calls)
      assert.equal(1, #wow.errors)
      assert.matches("broken module", tostring(wow.errors[1]))
    end)

    it("calls nothing when nothing changed", function()
      local before = deepcopy(_G.SofaboundDB)
      assert.is_false(Data.Reset())
      assert.is_false(Data.Reset("rings"))
      assert.same(before, _G.SofaboundDB)
      assert.same({}, calls)
    end)
  end)
end)
