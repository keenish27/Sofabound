local wow = require("tests.wow_stubs")

-- RingMacros: reading the player's macros for ring slices (spec 042 T1; AC3, AC4, AC9).
describe("RingMacros (spec 042 T1)", function()
  local M, scans

  -- Fills one list as given: the order is the game's, so a test can put two of one name in it.
  local function Fill(scope, ...)
    local list = {}
    for i, macro in ipairs({ ... }) do
      list[i] = { name = macro[1], body = macro[2] or "/dance", icon = macro[3] or 100 + i,
        perCharacter = scope == "character" }
    end
    wow.macros[scope] = list
    M.Reset()
  end

  local function Rows(field)
    local out = {}
    for i, macro in ipairs(M.List()) do out[i] = macro[field] end
    return out
  end

  before_each(function()
    M = wow.LoadAddon().RingMacros
    wow.InstallMacros()
    scans = 0
    local count = _G.GetNumMacros
    _G.GetNumMacros = function()
      scans = scans + 1
      return count()
    end
  end)

  after_each(function()
    assert.same({}, wow.macroCalls)
    assert.same({}, wow.errors)
  end)

  it("OpensRing finds SofaboundRing in any case, anywhere in the text (AC3)", function()
    for _, text in ipairs({ "/click SofaboundRing1", "/CLICK SOFABOUNDRING1", "/click sofaboundringFood",
      "#showtooltip\n/cast Heal\n/click [nocombat] SofaboundRing2\n/dance", "# not SofaboundRing", "SofaboundRing" }) do
      assert.is_true(M.OpensRing(text), text)
    end
    for _, text in ipairs({ "/cast Heal", "Sofabound", "/click Sofabound Ring1", "" }) do
      assert.is_false(M.OpensRing(text), text)
    end
    for _, other in ipairs({ 5, true, {} }) do assert.is_false(M.OpensRing(other)) end
    assert.is_false(M.OpensRing(nil))
  end)

  describe("Limits, Counts and Read", function()
    it("Limits gives the game's numbers, or 120 and 30 for one that's missing, secret or unusable", function()
      _G.Constants.MacroConsts = { MAX_ACCOUNT_MACROS = 3, MAX_CHARACTER_MACROS = 1 }
      assert.same({ 3, 1 }, { M.Limits() })
      for _, bad in ipairs({ "5", 0, -1, 2.5, math.huge, 0 / 0 }) do
        _G.Constants.MacroConsts = { MAX_ACCOUNT_MACROS = bad, MAX_CHARACTER_MACROS = bad }
        assert.same({ 120, 30 }, { M.Limits() }, tostring(bad))
      end
      _G.Constants.MacroConsts = { MAX_ACCOUNT_MACROS = 7, MAX_CHARACTER_MACROS = 8 }
      _G.issecretvalue = function(value) return value == 7 end
      assert.same({ 120, 8 }, { M.Limits() })
      _G.Constants = nil
      assert.same({ 120, 30 }, { M.Limits() })
    end)

    it("Counts gives both counts, and nil for one that can't be read", function()
      Fill("account", { "Heal" }, { "Bow" })
      Fill("character", { "Wave" })
      assert.same({ 2, 1 }, { M.Counts() })
      _G.issecretvalue = function(value) return value == 2 end
      local account, character = M.Counts()
      assert.is_nil(account)
      assert.equal(1, character)
      _G.GetNumMacros = function() error("boom") end
      assert.is_nil((M.Counts()))
      _G.GetNumMacros = nil
      assert.is_nil((M.Counts()))
    end)

    it("Read sees a change at once, with no Reset", function()
      Fill("account", { "Heal", "/heal", 11 })
      assert.equal("Heal", M.List()[1].name)
      wow.macros.account[1].name, wow.macros.account[1].body = "Bow", "/bow"
      assert.same({ "Bow", 11, "/bow" }, { M.Read(1) })
    end)

    it("Read is nil for a missing macro, a bad or secret index, and an API that's missing or raises", function()
      Fill("account", { "Heal" })
      for _, index in ipairs({ 2, "1", {} }) do assert.is_nil((M.Read(index))) end
      assert.is_nil((M.Read(nil)))
      _G.issecretvalue = function(value) return value == 1 end
      assert.is_nil((M.Read(1)))
      _G.issecretvalue = nil
      _G.GetMacroInfo = function() error("boom") end
      assert.is_nil((M.Read(1)))
      _G.GetMacroInfo = nil
      assert.is_nil((M.Read(1)))
    end)
  end)

  describe("List", function()
    it("gives both lists' macros with ID, names, icon and index", function()
      Fill("account", { "Dance", "/dance", 11 })
      Fill("character", { "Wave", "/wave", 22 })
      assert.same({
        { id = "account:Dance", scope = "account", name = "Dance", displayName = "Dance", icon = 11,
          text = "/dance", index = 1 },
        { id = "character:Wave", scope = "character", name = "Wave", displayName = "Wave", icon = 22,
          text = "/wave", index = 121 },
      }, M.List())
    end)

    it("goes by the text, not the name, to leave out ring macros (AC4)", function()
      Fill("account", { "Heal", "/click sofaboundring1" }, { "SofaboundRing" })
      Fill("character", { "SB Ring 1", "/click SofaboundRing1" })
      assert.same({ "SofaboundRing" }, Rows("name"))
    end)

    it("gives one row for two of a name in one list: the first that doesn't open a ring", function()
      Fill("account", { "Heal", "/dance" }, { "Heal", "/wave" })
      assert.same({ 1 }, Rows("index"))
      Fill("account", { "Heal", "/click SofaboundRing1" }, { "Heal", "/wave" })
      assert.same({ 2 }, Rows("index"))
      assert.equal(2, M.Resolve("account:Heal").index)
    end)

    it("adds General and Character only when both lists have a listed macro of that name", function()
      Fill("account", { "Heal" }, { "heal2" })
      Fill("character", { "Heal" }, { "Heal2" })
      assert.same({ "Heal (General)", "heal2", "Heal (Character)", "Heal2" }, Rows("displayName"))
      assert.same({ "Heal", "heal2", "Heal", "Heal2" }, Rows("name"))
      Fill("character", { "Heal", "/click SofaboundRing1" })
      assert.same({ "Heal", "heal2" }, Rows("displayName"))
    end)

    it("leaves out a macro whose name can't make a valid ID", function()
      Fill("account", { "" }, { string.rep("x", 200) }, { "Heal" })
      assert.same({ "Heal" }, Rows("name"))
    end)

    it("starts the character list where the constants say, or at 121 without them", function()
      _G.Constants.MacroConsts = { MAX_ACCOUNT_MACROS = 3, MAX_CHARACTER_MACROS = 1 }
      _G.GetNumMacros = function() return 0, 2 end
      _G.GetMacroInfo = function(index) return "M" .. index, 1, "" end
      assert.same({ 4 }, Rows("index"))
      _G.Constants = nil
      M.Reset()
      assert.same({ 121, 122 }, Rows("index"))
    end)
  end)

  describe("Resolve", function()
    it("matches the exact name, colons and case included", function()
      Fill("account", { "Heal" }, { "a:b" }, { "heal" })
      assert.equal(2, M.Resolve("account:a:b").index)
      assert.equal(1, M.Resolve("account:Heal").index)
      assert.equal(3, M.Resolve("account:heal").index)
      for _, id in ipairs({ "character:Heal", "account:HEAL", "Heal", "guild:Heal", 1 }) do
        assert.is_nil(M.Resolve(id), tostring(id))
      end
      assert.is_nil(M.Resolve(nil))
    end)

    it("follows its macro when others are added or deleted (AC9)", function()
      Fill("account", { "Dance" }, { "Heal", "/heal" })
      Fill("account", { "Bow" }, { "Dance" }, { "Heal", "/heal" })
      assert.equal(3, M.Resolve("account:Heal").index)
      Fill("account", { "Heal", "/heal" })
      assert.equal(1, M.Resolve("account:Heal").index)
    end)

    it("is nil once the macro is gone or opens a ring, and works again after (AC9)", function()
      Fill("account", { "Heal" })
      assert.is_not_nil(M.Resolve("account:Heal"))
      for _, now in ipairs({ { "Heals" }, { "Heal", "/click SofaboundRing1" } }) do
        Fill("account", now)
        assert.is_nil(M.Resolve("account:Heal"))
        assert.is_nil(M.ActionValue("account:Heal"))
        Fill("account", { "Heal" })
        assert.is_not_nil(M.Resolve("account:Heal"))
      end
    end)
  end)

  it("IsRingMacro is true only for an ID that's missing because its macro opens a ring", function()
    Fill("account", { "Open", "/click SofaboundRing1" }, { "Heal", "/click SofaboundRing1" }, { "Heal" })
    assert.is_true(M.IsRingMacro("account:Open"))
    for _, id in ipairs({ "account:Heal", "character:Open", "account:Gone", "bad" }) do
      assert.is_false(M.IsRingMacro(id), id)
    end
  end)

  it("AtIndex gives the macro at an index, and Resolve tells if its slice would be that one", function()
    Fill("account", { "Heal", "/dance" }, { "Heal", "/wave" }, { "Open", "/click SofaboundRing1" })
    Fill("character", { "Bow", "/bow" })
    local first, second, ring, own = M.AtIndex(1), M.AtIndex(2), M.AtIndex(3), M.AtIndex(121)
    assert.same({ "account", "Heal", "/wave" }, { second.scope, second.name, second.text })
    assert.equal(first.index, M.Resolve(first.id).index)
    assert.are_not.equal(second.index, M.Resolve(second.id).index)
    assert.is_true(M.OpensRing(ring.text))
    assert.is_nil(M.Resolve(ring.id))
    assert.equal("character:Bow", own.id)
    for _, bad in ipairs({ 0, 4, 122, "1" }) do assert.is_nil(M.AtIndex(bad)) end
    assert.is_nil(M.AtIndex(nil))
  end)

  describe("ActionValue", function()
    it("is the name when only one macro has it", function()
      Fill("account", { "Dance" }, { "Heal" })
      Fill("character", { "Wave" }, { "\195\137t\195\169" })
      assert.equal("Heal", M.ActionValue("account:Heal"))
      assert.equal("Wave", M.ActionValue("character:Wave"))
      assert.equal("\195\137t\195\169", M.ActionValue("character:\195\137t\195\169"))
    end)

    it("is the index when another macro has the name in any case, a ring macro included", function()
      for _, other in ipairs({ { "Heal" }, { "HEAL" }, { "heal", "/click SofaboundRing1" } }) do
        Fill("account", { "Dance" }, { "Heal" })
        Fill("character", other)
        assert.equal(2, M.ActionValue("account:Heal"), other[1])
      end
      Fill("character")
      Fill("account", { "Heal", "/click SofaboundRing1" }, { "Heal" })
      assert.equal(2, M.ActionValue("account:Heal"))
    end)

    it("is the index for accented names that differ only in case", function()
      Fill("account", { "\195\137t\195\169" }, { "\195\169t\195\169" })
      assert.equal(1, M.ActionValue("account:\195\137t\195\169"))
      assert.equal(2, M.ActionValue("account:\195\169t\195\169"))
    end)

    it("is the index for a name that reads as a number", function()
      Fill("account", { "Dance" }, { "123" }, { "0x10" }, { "1e3" })
      assert.same({ 2, 3, 4 },
        { M.ActionValue("account:123"), M.ActionValue("account:0x10"), M.ActionValue("account:1e3") })
    end)

    it("is the index when another macro's name can't be read, and nil when the macro is missing", function()
      Fill("account", { "Dance" }, { "Heal" })
      local info = _G.GetMacroInfo
      _G.GetMacroInfo = function(index)
        if index ~= 1 then return info(index) end
      end
      assert.equal(2, M.ActionValue("account:Heal"))
      assert.is_nil(M.ActionValue("account:Dance"))
      assert.is_nil(M.ActionValue("bad"))
    end)

    it("is the index when only one of the two counts can be read", function()
      Fill("account", { "Dance" }, { "Heal" })
      Fill("character", { "Heal" })
      _G.GetNumMacros = function() return 2, nil end
      M.Reset()
      assert.equal(2, M.ActionValue("account:Heal"))
      _G.GetNumMacros = function() return nil, 1 end
      M.Reset()
      assert.equal(121, M.ActionValue("character:Heal"))
    end)
  end)

  describe("the snapshot", function()
    it("is kept until Reset, whatever is read", function()
      Fill("account", { "Dance" }, { "Heal" })
      M.List()
      M.Resolve("account:Heal")
      M.ActionValue("account:Heal")
      M.AtIndex(1)
      M.Resolve("account:Gone")
      assert.equal(1, scans)
      M.Reset()
      M.Resolve("account:Heal")
      assert.equal(2, scans)
    end)

    it("isn't kept while there are no macros", function()
      assert.same({}, M.List())
      wow.macros.account = { { name = "Heal", icon = 1, body = "" } }
      assert.is_not_nil(M.Resolve("account:Heal"))
    end)

    it("reads the icon fresh without scanning again", function()
      Fill("account", { "Heal", "/heal", 11 })
      assert.equal(11, M.Resolve("account:Heal").icon)
      wow.macros.account[1].icon = 12
      assert.equal(12, M.Resolve("account:Heal").icon)
      assert.same({ 12 }, Rows("icon"))
      assert.equal(1, scans)
    end)

    it("scans again when the index holds another macro, one of the same name included", function()
      Fill("account", { "Dance" }, { "Heal" })
      M.Resolve("account:Heal")
      table.insert(wow.macros.account, 1, { name = "Bow", icon = 1, body = "/bow" })
      assert.equal(3, M.Resolve("account:Heal").index)
      assert.equal(2, scans)
      Fill("account", { "Heal", "/dance" }, { "Heal", "/click SofaboundRing1" })
      M.Resolve("account:Heal")
      table.remove(wow.macros.account, 1)
      assert.is_nil(M.Resolve("account:Heal"))
    end)
  end)

  describe("a client that doesn't answer", function()
    local function CheckNothing()
      M.Reset()
      assert.same({}, M.List())
      assert.is_nil(M.Resolve("account:Heal"))
      assert.is_nil(M.ActionValue("account:Heal"))
      assert.is_nil(M.AtIndex(1))
    end

    before_each(function() Fill("account", { "Heal" }) end)

    it("gives no macros when either API is missing, raises or returns nothing", function()
      for _, name in ipairs({ "GetNumMacros", "GetMacroInfo" }) do
        local real = _G[name]
        for _, fake in ipairs({ false, function() error("boom") end, function() end }) do
          _G[name] = fake or nil
          CheckNothing()
        end
        _G[name] = real
      end
      M.Reset()
      assert.equal(1, #M.List())
    end)

    it("gives no macros when the counts or names are secret", function()
      for _, secret in ipairs({ 1, "Heal" }) do
        _G.issecretvalue = function(value) return value == secret end
        CheckNothing()
      end
    end)

    it("doesn't list a macro whose text is secret or nil, since it might open a ring", function()
      _G.issecretvalue = function(value) return value == "/dance" end
      M.Reset()
      assert.same({}, M.List())
      _G.issecretvalue = function() return false end
      wow.macros.account[1].body = nil
      M.Reset()
      assert.same({}, M.List())
      assert.is_nil(M.AtIndex(1).text)
    end)

    it("leaves out a secret icon", function()
      _G.issecretvalue = function(value) return value == 101 end
      M.Reset()
      assert.is_nil(M.Resolve("account:Heal").icon)
    end)
  end)
end)
