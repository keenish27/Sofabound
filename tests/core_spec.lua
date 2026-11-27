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

describe("Core", function()
  it("TOC lists every addon .lua file", function()
    local listed = {}
    for _, f in ipairs(wow.TocFiles()) do listed[f] = true end
    local handle = io.popen('ls "Couchcraft"')
    for f in handle:lines() do
      if f:match("%.lua$") then
        assert.is_true(listed[f] == true, f .. " is missing from Couchcraft.toc")
      end
    end
    handle:close()
  end)

  it("every TOC entry exists on disk; Util and Core load first", function()
    local files = wow.TocFiles()
    local seen = {}
    for _, f in ipairs(files) do
      assert.is_nil(seen[f], f .. " is listed twice in Couchcraft.toc")
      seen[f] = true
      local handle = io.open("Couchcraft/" .. f, "r")
      assert.is_truthy(handle, f .. " is listed in Couchcraft.toc but missing on disk")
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
    assert.same({ "|cff33ccffCouchcraft|r v" .. wow.TocMetadata("Version") .. " loaded." }, wow.chat)
    for _, frame in ipairs(wow.frames) do
      for _, fontString in ipairs(frame.fontStrings or {}) do
        assert.not_equal("Welcome to Couchcraft!", fontString:GetText())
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
    assert.equal(_G.CouchcraftDB, ns.db)
    assert.is_table(ns.charDB)
  end)

  it("keeps existing saved data on load", function()
    local ns = wow.LoadAndInit({ savedVariables = { CouchcraftDB = { schemaVersion = 1, custom = "kept" } } })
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
    _G.SlashCmdList.COUCHCRAFT("  echo   hello world  ")
    assert.equal("hello world", received)

    wow.chat = {}
    _G.SlashCmdList.COUCHCRAFT("nonsense")
    assert.truthy(table.concat(wow.chat, "\n"):find("/cc echo", 1, true))
  end)

  it("registers /cc beside /couchcraft and the help says so (AC19)", function()
    local ns = wow.LoadAndInit()
    assert.equal("/couchcraft", _G.SLASH_COUCHCRAFT1)
    assert.equal("/cc", _G.SLASH_COUCHCRAFT2)
    assert.equal(ns.HandleSlashCommand, _G.SlashCmdList.COUCHCRAFT)
    wow.chat = {}
    _G.SlashCmdList.COUCHCRAFT("help")
    local text = table.concat(wow.chat, "\n")
    assert.truthy(text:find("/cc help", 1, true))
    assert.truthy(text:find("/cc settings", 1, true))
    assert.truthy(text:find("/cc version", 1, true))
    assert.truthy(text:find("/couchcraft works too.", 1, true))
  end)
end)
