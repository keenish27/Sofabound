local wow = require("tests.wow_stubs")

describe("Util.MergeDefaults", function()
  local ns
  before_each(function() ns = wow.LoadAddon() end)

  it("creates a table from nil", function()
    assert.same({ a = 1, nested = { b = 2 } }, ns.Util.MergeDefaults(nil, { a = 1, nested = { b = 2 } }))
  end)

  it("keeps existing values and adds missing keys", function()
    local saved = { a = 5 }
    ns.Util.MergeDefaults(saved, { a = 1, b = 2 })
    assert.same({ a = 5, b = 2 }, saved)
  end)

  it("replaces values whose type doesn't match the default", function()
    local saved = ns.Util.MergeDefaults({ a = "oops", nested = 7 }, { a = 1, nested = { b = 2 } })
    assert.same({ a = 1, nested = { b = 2 } }, saved)
  end)

  it("doesn't share default tables with saved data", function()
    local defaults = { nested = { b = 2 } }
    local saved = ns.Util.MergeDefaults(nil, defaults)
    saved.nested.b = 99
    assert.equal(2, defaults.nested.b)
  end)
end)

describe("Util.Text", function()
  it("uses the global when it is a string, else the fallback", function()
    local Text = wow.LoadAddon().Util.Text
    assert.equal("Gesprungen", Text({ X = "Gesprungen" }, "X", "Jump"))
    assert.equal("Jump", Text({}, "X", "Jump"))
    assert.equal("Jump", Text({ X = 5 }, "X", "Jump"))
    assert.equal("Jump", Text({ X = {} }, "X", "Jump"))
    assert.equal("Jump", Text({ X = "" }, "X", "Jump"))
    assert.equal("Jump", Text(nil, "X", "Jump"))
  end)
end)

describe("Util.ButtonText", function()
  it("reads each word's Blizzard global, else gives the word", function()
    local ButtonText = wow.LoadAddon().Util.ButtonText
    local names = { Select = "ACTION_LABEL_SELECT", Back = "FRAME_ACTION_BACK", Close = "FRAME_ACTION_CLOSE",
      Cancel = "FRAME_ACTION_CANCEL" }
    for word, name in pairs(names) do
      assert.equal("x", ButtonText({ [name] = "x" }, word))
      assert.equal(word, ButtonText({}, word))
    end
  end)
end)

describe("Core", function()
  it("TOC lists every addon .lua file", function()
    local listed = {}
    for _, f in ipairs(wow.TocFiles()) do listed[f] = true end
    local handle = io.popen('ls "Sofabound"')
    for f in handle:lines() do
      if f:match("%.lua$") then
        assert.is_true(listed[f] == true, f .. " is missing from Sofabound.toc")
      end
    end
    handle:close()
  end)

  it("every TOC entry exists on disk; Util and Core load first", function()
    local files = wow.TocFiles()
    local seen = {}
    for _, f in ipairs(files) do
      assert.is_nil(seen[f], f .. " is listed twice in Sofabound.toc")
      seen[f] = true
      local handle = io.open("Sofabound/" .. f, "r")
      assert.is_truthy(handle, f .. " is listed in Sofabound.toc but missing on disk")
      if handle then handle:close() end
    end
    -- Core depends on ns.Util; every later module depends on Core.
    assert.equal("Util.lua", files[1])
    assert.equal("Core.lua", files[2])
  end)

  it("shows no welcome text on initial login, only the version line", function()
    -- LoadAddon resets wow.chat, so this also catches output during ADDON_LOADED.
    local ns = wow.LoadAndInit()
    wow.FireEvent("PLAYER_ENTERING_WORLD", true, false)
    assert.same({ "|cff33ccffSofabound|r v" .. wow.TocMetadata("Version") .. " loaded." }, wow.chat)
    for _, frame in ipairs(wow.frames) do
      for _, fontString in ipairs(frame.fontStrings or {}) do
        assert.not_equal("Welcome to Sofabound!", fontString:GetText())
      end
    end
    assert.is_nil(ns.Welcome)
  end)

  it("initializes SavedVariables on its own ADDON_LOADED only", function()
    local ns = wow.LoadAddon()
    wow.FireEvent("ADDON_LOADED", "SomeOtherAddon")
    assert.is_nil(ns.db)
    wow.FireEvent("ADDON_LOADED", wow.ADDON_NAME)
    assert.equal(1, ns.db.schemaVersion)
    assert.equal(_G.SofaboundDB, ns.db)
    assert.is_table(ns.charDB)
  end)

  it("keeps existing saved data on load", function()
    local ns = wow.LoadAndInit({ savedVariables = { SofaboundDB = { schemaVersion = 1, custom = "kept" } } })
    assert.equal("kept", ns.db.custom)
  end)

  it("runs OnInitialize callbacks once, after SavedVariables load", function()
    local ns = wow.LoadAddon()
    local calls = 0
    ns.OnInitialize(function()
      calls = calls + 1
      assert.is_table(ns.db)
    end)
    wow.FireEvent("ADDON_LOADED", wow.ADDON_NAME)
    wow.FireEvent("ADDON_LOADED", wow.ADDON_NAME)
    assert.equal(1, calls)
  end)

  it("an OnInitialize callback that raises doesn't stop the later ones", function()
    local ns = wow.LoadAddon()
    wow.expectErrors = true
    local got = {}
    ns.OnInitialize(function() got[#got + 1] = "first" end)
    ns.OnInitialize(function() error("init boom", 0) end)
    ns.OnInitialize(function() got[#got + 1] = "last" end)
    wow.FireEvent("ADDON_LOADED", wow.ADDON_NAME)
    assert.same({ "first", "last" }, got)
    assert.same({ "init boom" }, wow.errors)
  end)

  describe("OnBeforeMerge (spec 022 T1)", function()
    it("runs before the defaults merge and init, with the raw saved table", function()
      local saved = { custom = "kept" }
      local ns = wow.LoadAddon({ savedVariables = { SofaboundDB = saved } })
      local order = {}
      ns.OnBeforeMerge(function(db)
        order[#order + 1] = "before"
        assert.equal(saved, db)
        assert.is_nil(db.schemaVersion) -- not merged yet
        assert.is_nil(ns.db)
      end)
      ns.OnInitialize(function() order[#order + 1] = "init" end)
      wow.FireEvent("ADDON_LOADED", wow.ADDON_NAME)
      assert.same({ "before", "init" }, order)
      assert.equal(saved, ns.db)
      assert.equal(1, ns.db.schemaVersion)
    end)

    it("runs hooks in registration order and keeps their changes through the merge", function()
      local ns = wow.LoadAddon({ savedVariables = { SofaboundDB = { schemaVersion = 1 } } })
      local order = {}
      ns.OnBeforeMerge(function(db) order[#order + 1] = 1 db.upgraded = true end)
      ns.OnBeforeMerge(function() order[#order + 1] = 2 end)
      wow.FireEvent("ADDON_LOADED", wow.ADDON_NAME)
      assert.same({ 1, 2 }, order)
      assert.is_true(ns.db.upgraded)
    end)

    it("is skipped when SofaboundDB is nil or not a table; the merge still runs", function()
      for _, value in ipairs({ "junk", 5, true }) do
        local ns = wow.LoadAddon({ savedVariables = { SofaboundDB = value } })
        local calls = 0
        ns.OnBeforeMerge(function() calls = calls + 1 end)
        wow.FireEvent("ADDON_LOADED", wow.ADDON_NAME)
        assert.equal(0, calls)
        assert.equal(1, ns.db.schemaVersion)
      end
      local ns = wow.LoadAddon()
      assert.is_nil(_G.SofaboundDB)
      local calls = 0
      ns.OnBeforeMerge(function() calls = calls + 1 end)
      wow.FireEvent("ADDON_LOADED", wow.ADDON_NAME)
      assert.equal(0, calls)
      assert.equal(1, ns.db.schemaVersion)
    end)

    it("doesn't run for another addon's ADDON_LOADED or a second load", function()
      local ns = wow.LoadAddon({ savedVariables = { SofaboundDB = {} } })
      local calls = 0
      ns.OnBeforeMerge(function() calls = calls + 1 end)
      wow.FireEvent("ADDON_LOADED", "SomeOtherAddon")
      assert.equal(0, calls)
      wow.FireEvent("ADDON_LOADED", wow.ADDON_NAME)
      wow.FireEvent("ADDON_LOADED", wow.ADDON_NAME)
      assert.equal(1, calls)
    end)

    it("a hook that raises is reported; later hooks, the merge and init still run", function()
      local ns = wow.LoadAddon({ savedVariables = { SofaboundDB = {} } })
      wow.expectErrors = true
      local got = {}
      ns.OnBeforeMerge(function() got[#got + 1] = "first" end)
      ns.OnBeforeMerge(function() error("upgrade boom", 0) end)
      ns.OnBeforeMerge(function() got[#got + 1] = "last" end)
      ns.OnInitialize(function() got[#got + 1] = "init" end)
      wow.FireEvent("ADDON_LOADED", wow.ADDON_NAME)
      assert.same({ "first", "last", "init" }, got)
      assert.same({ "upgrade boom" }, wow.errors)
      assert.equal(1, ns.db.schemaVersion)
      assert.is_true(ns.initialized)
    end)

    it("the shipped StickScroll upgrade runs through it", function()
      local saved = { schemaVersion = 1, ahStickScroll = { enabled = false } }
      wow.LoadAndInit({ savedVariables = { SofaboundDB = saved } })
      assert.is_nil(saved.ahStickScroll)
      assert.is_false(saved.stickScroll.windows.AuctionHouse)
    end)
  end)

  it("dispatches events to every listener", function()
    local ns = wow.LoadAndInit()
    local got = {}
    ns.RegisterEvent("PLAYER_LOGIN", function() got[#got + 1] = "a" end)
    ns.RegisterEvent("PLAYER_LOGIN", function() got[#got + 1] = "b" end)
    wow.FireEvent("PLAYER_LOGIN")
    assert.same({ "a", "b" }, got)
  end)

  it("a listener that raises doesn't stop the later ones, and the error reaches the error handler", function()
    local ns = wow.LoadAndInit()
    wow.expectErrors = true
    local got = {}
    ns.RegisterEvent("PLAYER_REGEN_DISABLED", function(...) got[#got + 1] = { "first", ... } end)
    ns.RegisterEvent("PLAYER_REGEN_DISABLED", function() error("boom", 0) end)
    ns.RegisterEvent("PLAYER_REGEN_DISABLED", function(...) got[#got + 1] = { "last", ... } end)
    wow.FireEvent("PLAYER_REGEN_DISABLED", "arg1", 2)
    assert.same({ { "first", "arg1", 2 }, { "last", "arg1", 2 } }, got)
    assert.same({ "boom" }, wow.errors)
  end)

  it("uses the error handler current when the error happens", function()
    local ns = wow.LoadAndInit()
    local caught = {}
    -- Installed after load, as seterrorhandler would (e.g. by an error-catching addon).
    wow.errorHandler = function(err) caught[#caught + 1] = err end
    ns.RegisterEvent("PLAYER_REGEN_DISABLED", function() error("late", 0) end)
    wow.FireEvent("PLAYER_REGEN_DISABLED")
    assert.same({ "late" }, caught)
  end)

  it("an unexpected listener error still fails the spec", function()
    local ns = wow.LoadAndInit()
    ns.RegisterEvent("PLAYER_LOGIN", function() error("unexpected", 0) end)
    assert.has_error(function() wow.FireEvent("PLAYER_LOGIN") end, "unexpected")
  end)

  it("routes slash commands and shows help for unknown ones", function()
    local ns = wow.LoadAndInit()
    local received
    ns.RegisterSlashCommand("Echo", function(args) received = args end, "Echo args")
    _G.SlashCmdList.SOFABOUND("  echo   hello world  ")
    assert.equal("hello world", received)

    wow.chat = {}
    _G.SlashCmdList.SOFABOUND("nonsense")
    assert.truthy(table.concat(wow.chat, "\n"):find("/sofa echo", 1, true))
  end)

  it("old slash names are gone and only the help's first line has the prefix (spec 019 AC4, 045 AC11)", function()
    local OLD = "Couch" .. "craft"
    wow.LoadAndInit()
    assert.is_nil(_G["SLASH_" .. OLD:upper() .. "1"])
    assert.is_nil(_G["SLASH_" .. OLD:upper() .. "2"])
    assert.is_nil(_G.SlashCmdList[OLD:upper()])
    assert.is_nil(_G["SLASH_" .. OLD:upper() .. "3"])
    wow.chat = {}
    _G.SlashCmdList.SOFABOUND("help")
    assert.is_true(#wow.chat > 2)
    for i, line in ipairs(wow.chat) do
      local plain = line:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")
      if i == 1 then
        assert.equal("Sofabound: Commands:", plain)
      elseif i == #wow.chat then
        assert.equal("/sofabound works too.", plain)
      else
        assert.is_truthy(plain:find("^/sofa .- %- %u%l+"), plain)
      end
      assert.is_nil(plain:find("/" .. "cc[^%a]"), plain)
      assert.is_nil(plain:find("/" .. "cc$"), plain)
    end
    assert.is_truthy(table.concat(wow.chat, "\n"):find("/sofabound works too.", 1, true))
  end)

  it("doesn't read or write the old SavedVariables (spec 019 AC5)", function()
    local OLD = "Couch" .. "craft"
    local sentinelDB, sentinelChar = { sentinel = "db" }, { sentinel = "char" }
    local ns = wow.LoadAndInit({ savedVariables = { [OLD .. "DB"] = sentinelDB, [OLD .. "CharDB"] = sentinelChar } })
    assert.same({ sentinel = "db" }, sentinelDB)
    assert.same({ sentinel = "char" }, sentinelChar)
    assert.equal(sentinelDB, _G[OLD .. "DB"])
    assert.equal(sentinelChar, _G[OLD .. "CharDB"])
    assert.is_nil(ns.db.sentinel)
    assert.is_nil(ns.charDB.sentinel)
    assert.equal(_G.SofaboundDB, ns.db)
    assert.equal(_G.SofaboundCharDB, ns.charDB)
    assert.equal(1, ns.db.schemaVersion)
  end)

  it("registers /sofa beside /sofabound and the help says so (AC19)", function()
    local ns = wow.LoadAndInit()
    assert.equal("/sofabound", _G.SLASH_SOFABOUND1)
    assert.equal("/sofa", _G.SLASH_SOFABOUND2)
    assert.equal(ns.HandleSlashCommand, _G.SlashCmdList.SOFABOUND)
    wow.chat = {}
    _G.SlashCmdList.SOFABOUND("help")
    local text = table.concat(wow.chat, "\n")
    assert.truthy(text:find("/sofa help", 1, true))
    assert.truthy(text:find("/sofa settings", 1, true))
    assert.truthy(text:find("/sofa version", 1, true))
    assert.truthy(text:find("/sofabound works too.", 1, true))
  end)
end)

describe("ns.CombatRestriction", function()
  local COMBAT = 0
  local ns
  before_each(function()
    ns = wow.LoadAddon()
    wow.InstallRestrictedActions()
  end)

  it("says whether the Combat restriction is on", function()
    wow.SetAddOnRestriction(COMBAT, false)
    assert.is_false(ns.CombatRestriction())
    wow.SetAddOnRestriction(COMBAT, true)
    assert.is_true(ns.CombatRestriction())
  end)

  it("is nil when the read raises", function()
    wow.restrictionRaises = true
    assert.is_nil(ns.CombatRestriction())
  end)

  it("is false when the API, its function or the enum is missing", function()
    wow.SetAddOnRestriction(COMBAT, true)
    local api = _G.C_RestrictedActions
    _G.C_RestrictedActions = nil
    assert.is_false(ns.CombatRestriction())
    _G.C_RestrictedActions = { IsAddOnRestrictionActive = "no" }
    assert.is_false(ns.CombatRestriction())
    _G.C_RestrictedActions = api
    _G.Enum.AddOnRestrictionType = nil
    assert.is_false(ns.CombatRestriction())
  end)
end)

describe("ns.IsSecret and ns.CallAPI", function()
  local ns
  before_each(function() ns = wow.LoadAddon() end)
  after_each(function() _G.C_SofaboundTest = nil end)

  it("IsSecret is true only when the client says so", function()
    _G.issecretvalue = nil
    assert.is_false(ns.IsSecret(5))
    _G.issecretvalue = function(value) return value == 5 end
    assert.is_true(ns.IsSecret(5))
    assert.is_false(ns.IsSecret(6))
  end)

  it("CallAPI passes arguments and every result, nils included", function()
    _G.C_SofaboundTest = { Get = function(a, b) return b, nil, a end }
    assert.equal(3, select("#", ns.CallAPI("C_SofaboundTest", "Get", 1, 2)))
    local first, second, third = ns.CallAPI("C_SofaboundTest", "Get", 1, 2)
    assert.equal(2, first)
    assert.is_nil(second)
    assert.equal(1, third)
  end)

  it("CallAPI gives nil when the table or function is missing, or it raises", function()
    assert.is_nil((ns.CallAPI("C_SofaboundTest", "Get")))
    for _, bad in ipairs({ 5, {}, { Get = 5 }, { Get = function() error("boom") end } }) do
      _G.C_SofaboundTest = bad
      assert.is_nil((ns.CallAPI("C_SofaboundTest", "Get")))
    end
  end)
end)

describe("ns.PlaySound (spec 045)", function()
  it("plays the named sound, and does nothing for a missing one", function()
    local ns = wow.LoadAddon()
    ns.PlaySound("IG_MAINMENU_OPEN")
    ns.PlaySound("NO_SUCH_SOUND")
    assert.same({ { id = 850, inCombat = false } }, wow.sounds)
    assert.equal(ns.PlaySound, ns.RingEditorArt.PlaySound)
  end)
end)

describe("ns.ShowError (spec 016 AC16, spec 032 AC1)", function()
  local ns
  before_each(function() ns = wow.LoadAddon() end)

  local RED = { text = "Nope.", r = 1, g = 0.125, b = 0.125, a = 1, external = true }

  it("adds red text through AddExternalErrorMessage", function()
    ns.ShowError("Nope.")
    assert.same({ RED }, wow.uiErrors)
    assert.same({}, wow.chat)
  end)

  it("falls back to red AddMessage without AddExternalErrorMessage", function()
    _G.UIErrorsFrame.AddExternalErrorMessage = nil
    ns.ShowError("Nope.")
    assert.same({ { text = "Nope.", r = 1, g = 0.125, b = 0.125 } }, wow.uiErrors)
    assert.same({}, wow.chat)
  end)

  it("falls back to red AddMessage when AddExternalErrorMessage raises", function()
    _G.UIErrorsFrame.AddExternalErrorMessage = function() error("boom") end
    ns.ShowError("Nope.")
    assert.same({ { text = "Nope.", r = 1, g = 0.125, b = 0.125 } }, wow.uiErrors)
    assert.same({}, wow.chat)
  end)

  it("falls back to chat when both methods raise", function()
    _G.UIErrorsFrame = {
      AddExternalErrorMessage = function() error("boom") end,
      AddMessage = function() error("boom") end,
    }
    ns.ShowError("Both.")
    assert.equal(1, #wow.chat)
    assert.truthy(wow.chat[1]:find("Both.", 1, true))
  end)

  it("falls back to chat without the frame, with a non-table frame, or with no colour for AddMessage", function()
    _G.UIErrorsFrame = nil
    ns.ShowError("One.")
    _G.UIErrorsFrame = "frame"
    ns.ShowError("Two.")
    _G.UIErrorsFrame = { AddMessage = function() error("not reached") end }
    _G.RED_FONT_COLOR = nil
    ns.ShowError("Three.")
    assert.equal(3, #wow.chat)
    assert.truthy(wow.chat[1]:find("One.", 1, true))
    assert.truthy(wow.chat[2]:find("Two.", 1, true))
    assert.truthy(wow.chat[3]:find("Three.", 1, true))
    assert.same({}, wow.uiErrors)
  end)

  it("ignores a non-string, also with no UIErrorsFrame", function()
    ns.ShowError(nil)
    ns.ShowError(5)
    ns.ShowError({ "x" })
    _G.UIErrorsFrame = nil
    ns.ShowError(nil)
    ns.ShowError(5)
    ns.ShowError({ "x" })
    assert.same({}, wow.uiErrors)
    assert.same({}, wow.chat)
  end)
end)
