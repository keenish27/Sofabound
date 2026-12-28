-- BuffThanks (specs 040 and 046): who is thanked for a long buff, and when.
local wow = require("tests.wow_stubs")

local FRIEND, STRANGER, PET = "Player-1-0000000A", "Player-2-0000000B", "Pet-0-1-2-3-4-C"
local START = 1000 -- when the world loads; tests begin 100 seconds later

describe("BuffThanks (spec 040)", function()
  local ns, nextID

  -- opts: beforeLoad, delay ("none" when missing), saved (the whole SofaboundDB, without `who`).
  local function Load(who, opts)
    opts = opts or {}
    ns = wow.LoadAndInit({ beforeLoad = opts.beforeLoad, savedVariables = {
      SofaboundDB = who and { buffThanks = { who = who, delay = opts.delay or "none" } } or opts.saved } })
    nextID = 0
    wow.players[FRIEND], wow.players[STRANGER] = { "Aldis", "" }, { "Brenna", "ArgentDawn" }
    wow.groupGUIDs[FRIEND] = true
    wow.time = START
    wow.FireEvent("PLAYER_ENTERING_WORLD", false, false)
    wow.AdvanceTime(100)
  end

  -- A buff cast now by `guid`, known to the client but not announced. `changes` replaces fields.
  local function Aura(guid, changes)
    nextID = nextID + 1
    local aura = { auraInstanceID = nextID, isHelpful = true, isHarmful = false, duration = 1800, applications = 1 }
    for key, value in pairs(changes or {}) do aura[key] = value end
    aura.expirationTime = aura.expirationTime or (aura.duration == 0 and 0 or wow.time + aura.duration)
    wow.auras[aura.auraInstanceID], wow.auraCasters[aura.auraInstanceID] = aura, guid
    return aura
  end

  local function Fire(info) wow.FireEvent("UNIT_AURA", "player", info) end
  local function Add(...) Fire({ isFullUpdate = false, addedAuras = { ... } }) end
  local function Update(aura) Fire({ isFullUpdate = false, updatedAuraInstanceIDs = { aura.auraInstanceID } }) end
  local function Buff(guid, changes) Add(Aura(guid, changes)) end

  local function Thanked()
    local names = {}
    for i, call in ipairs(wow.emotePerforms) do names[i] = call.args[2] end
    return names
  end

  local function EnterCombat()
    wow.FireEvent("PLAYER_REGEN_DISABLED")
    wow.inCombat = true
  end
  local function LeaveCombat()
    wow.inCombat = false
    wow.FireEvent("PLAYER_REGEN_ENABLED")
  end

  local function Listening()
    for _, frame in ipairs(wow.frames) do
      if frame:IsEventRegistered("UNIT_AURA") then return true end
    end
    return false
  end

  after_each(function()
    assert.same({}, wow.errors)
    assert.same({}, wow.chat)
    assert.same({}, wow.uiErrors)
  end)

  it("thanks the caster by name, with the realm of another one, whatever is targeted (AC1)", function()
    Load("everyone")
    local unitGUID = _G.UnitGUID
    _G.UnitGUID = function(unit) return unit == "target" and PET or unitGUID(unit) end
    Buff(FRIEND)
    Buff(STRANGER)
    assert.equal(2, #wow.emotePerforms)
    assert.same({ "THANK", "Aldis", true }, wow.emotePerforms[1].args)
    assert.same({ "THANK", "Brenna-ArgentDawn", true }, wow.emotePerforms[2].args)
    wow.FireEvent("UNIT_AURA", "target", { isFullUpdate = false, addedAuras = { Aura("Player-1-0000000D") } })
    assert.equal(2, #wow.emotePerforms)
  end)

  it("is Off for a new save, an existing one and an unknown value (AC2)", function()
    for _, saved in ipairs({ false, { schemaVersion = 1 }, { buffThanks = "junk" }, { buffThanks = { who = 5 } } }) do
      Load(nil, { saved = saved or nil })
      assert.equal("off", SofaboundDB.buffThanks.who)
      assert.is_false(Listening())
    end
    Load("junk")
    assert.is_false(Listening())
    Buff(FRIEND)
    assert.same({}, wow.auraCalls)
    assert.same({}, wow.emotePerforms)
  end)

  it("each choice thanks its own players; an unreadable group answer thanks nobody (AC3)", function()
    for who, names in pairs({ off = {}, everyone = { "Aldis", "Brenna-ArgentDawn" }, group = { "Aldis" },
      notGroup = { "Brenna-ArgentDawn" } }) do
      Load(who)
      Buff(FRIEND)
      Buff(STRANGER)
      assert.same(names, Thanked(), who)
    end
    for _, who in ipairs({ "group", "notGroup" }) do
      for _, answer in ipairs({ function() end, function() return 1 end, function() error("refused") end }) do
        Load(who, { beforeLoad = function() _G.C_PartyInfo.IsGUIDInGroup = answer end })
        Buff(FRIEND)
        Buff(STRANGER)
        assert.same({}, wow.emotePerforms)
      end
    end
  end)

  it("counts only buffs of 5 minutes or more, not debuffs (AC4)", function()
    Load("everyone")
    Buff(FRIEND, { duration = 299 })
    Buff(FRIEND, { duration = 0 })
    Buff(FRIEND, { isHelpful = false, isHarmful = true })
    assert.same({}, wow.emotePerforms)
    Buff(FRIEND, { duration = 300 })
    assert.same({ "Aldis" }, Thanked())
  end)

  it("thanks each player once per 5 minutes (AC5)", function()
    Load("everyone")
    Add(Aura(FRIEND), Aura(FRIEND), Aura(STRANGER))
    assert.same({ "Aldis", "Brenna-ArgentDawn" }, Thanked())
    wow.AdvanceTime(299)
    Buff(FRIEND)
    assert.equal(2, #wow.emotePerforms)
    wow.AdvanceTime(1)
    Buff(FRIEND)
    assert.equal(3, #wow.emotePerforms)
  end)

  it("doesn't try a refused or raising emote again (AC5)", function()
    local tries
    local function Refuse() tries = tries + 1 return false end
    local function Raise() tries = tries + 1 error("refused") end
    for _, perform in ipairs({ Refuse, Raise }) do
      tries = 0
      Load("everyone", { beforeLoad = function() _G.C_ChatInfo.PerformEmote = perform end })
      Buff(FRIEND)
      Buff(FRIEND)
      assert.equal(1, tries)
    end
  end)

  it("a renewal counts through either list; a stack change or an old buff doesn't (AC6, AC9)", function()
    Load("everyone")
    local aura = Aura(FRIEND)
    wow.AdvanceTime(10)
    aura.applications = 2
    Update(aura)
    Add(aura)
    assert.same({}, wow.emotePerforms)
    aura.expirationTime = wow.time + aura.duration
    wow.AdvanceTime(3) -- a late event
    Update(aura)
    assert.same({ "Aldis" }, Thanked())
    wow.AdvanceTime(300)
    aura.expirationTime = wow.time + aura.duration
    Add(aura)
    assert.same({ "Aldis", "Aldis" }, Thanked())
  end)

  it("never thanks for your own buffs, or a pet's, an NPC's or nobody's (AC7)", function()
    Load("everyone")
    wow.players[wow.playerGUID] = { "Tester", "" }
    Buff(wow.playerGUID)
    Buff(PET)
    Buff(nil)
    Update({ auraInstanceID = 99 }) -- gone already
    assert.same({}, wow.emotePerforms)
    wow.playerGUID = nil -- it can't be told from the player's own
    Buff(FRIEND)
    assert.same({}, wow.emotePerforms)
  end)

  it("needs a name and a realm answer", function()
    Load("everyone")
    for _, player in ipairs({ { nil, "" }, { "", "" }, { "", "ArgentDawn" }, { "Aldis", nil } }) do
      wow.players[FRIEND] = player
      Buff(FRIEND)
      assert.same({}, wow.emotePerforms)
    end
    wow.players[FRIEND] = { "Aldis", "" }
    Buff(FRIEND) -- the skipped ones weren't remembered
    assert.same({ "Aldis" }, Thanked())
  end)

  it("reads nothing in combat, and never thanks for a buff received there (AC8)", function()
    Load("everyone")
    local aura
    local function Received()
      aura = Aura(FRIEND)
      local read = 0
      Fire(setmetatable({}, { __index = function() read = read + 1 end }))
      Update(aura)
      Add(aura)
      assert.same({ 0, {} }, { read, wow.auraCalls })
    end
    wow.FireEvent("PLAYER_REGEN_DISABLED") -- before lockdown
    Received()
    wow.inCombat = true
    Received()
    wow.FireEvent("PLAYER_REGEN_ENABLED") -- still in lockdown
    wow.inCombat = false
    Received()
    LeaveCombat()
    Update(aura)
    Add(aura)
    assert.same({}, wow.emotePerforms)
    wow.AdvanceTime(1)
    Buff(STRANGER)
    Buff(FRIEND)
    assert.same({ "Brenna-ArgentDawn", "Aldis" }, Thanked())
  end)

  it("lockdown alone is enough, as after a reload in combat (AC8)", function()
    Load("everyone")
    wow.inCombat = true
    local aura = Aura(FRIEND)
    Add(aura)
    assert.same({}, wow.auraCalls)
    LeaveCombat()
    Update(aura)
    assert.same({}, wow.emotePerforms)
  end)

  it("a full update, no update info and buffs from before the world loaded thank nobody (AC9)", function()
    Load("everyone")
    Fire({ isFullUpdate = true, addedAuras = { Aura(FRIEND) } })
    Fire(nil)
    Fire({})
    local aura = Aura(FRIEND)
    wow.AdvanceTime(1)
    wow.FireEvent("PLAYER_ENTERING_WORLD", false, false)
    Add(aura)
    Update(aura)
    assert.same({}, wow.emotePerforms)

    ns = wow.LoadAndInit({ savedVariables = { SofaboundDB = { buffThanks = { who = "everyone" } } } })
    wow.players[FRIEND] = { "Aldis", "" }
    wow.time = 50
    Buff(FRIEND) -- before the first PLAYER_ENTERING_WORLD
    assert.same({}, wow.emotePerforms)
  end)

  describe("values that can't be read (AC10)", function()
    local info, aura, hidden

    -- One buff from the stranger, through `list`. Nothing hidden is given to an API.
    local function Event(list)
      aura = Aura(STRANGER)
      info = { isFullUpdate = false }
      info[list] = { list == "addedAuras" and aura or aura.auraInstanceID }
    end

    local function AssertThanks(count, what)
      Fire(info)
      assert.equal(count, #wow.emotePerforms, what)
      for _, call in ipairs(wow.auraCalls) do
        for i = 2, #call do assert.is_nil(hidden[call[i]], tostring(what) .. " given to " .. call[1]) end
      end
    end

    -- Each value the feature reads, by name.
    local VALUES = {
      info = function() return info end,
      isFullUpdate = function() return false end,
      addedAuras = function() return info.addedAuras end,
      updatedAuraInstanceIDs = function() return info.updatedAuraInstanceIDs end,
      aura = function() return aura end,
      auraInstanceID = function() return aura.auraInstanceID end,
      isHelpful = function() return true end,
      duration = function() return aura.duration end,
      expirationTime = function() return aura.expirationTime end,
      casterGUID = function() return STRANGER end,
      playerGUID = function() return wow.playerGUID end,
      name = function() return "Brenna" end,
      realm = function() return "ArgentDawn" end,
    }

    local function EachList(check)
      for _, list in ipairs({ "addedAuras", "updatedAuraInstanceIDs" }) do
        for name, get in pairs(VALUES) do
          hidden = {}
          Load("everyone")
          Event(list)
          local value = get()
          if value ~= nil then check(value, name .. " in " .. list) end
        end
      end
    end

    it("a secret one does nothing and raises nothing", function()
      EachList(function(value, what)
        _G.issecretvalue = function(v) return v == value end
        hidden[value] = true
        AssertThanks(0, what)
        _G.issecretvalue = function() return false end
        hidden = {}
        AssertThanks(1, what) -- so it was the secret that stopped it
      end)
    end)

    it("a secret group answer thanks nobody", function()
      for who, guid in pairs({ group = FRIEND, notGroup = STRANGER }) do
        local answered, answer = false, who == "group"
        Load(who, { beforeLoad = function()
          _G.C_PartyInfo.IsGUIDInGroup = function() answered = true return answer end
        end })
        _G.issecretvalue = function(v) return answered and v == answer end
        Buff(guid)
        assert.is_true(answered)
        assert.same({}, wow.emotePerforms, who)
      end
    end)

    it("a table canaccesstable refuses isn't read", function()
      EachList(function(value, what)
        if type(value) ~= "table" then return end
        _G.canaccesstable = function(tbl) return tbl ~= value end
        AssertThanks(0, what)
        _G.canaccesstable = function() return true end
        AssertThanks(1, what)
      end)
    end)

    it("an API that raises does nothing", function()
      for _, api in ipairs({ { "C_UnitAuras", "GetAuraDataByAuraInstanceID" }, { "C_UnitAuras", "GetAuraCasterGUID" },
        { nil, "GetPlayerInfoByGUID" }, { nil, "UnitGUID" } }) do
        Load("everyone", { beforeLoad = function()
          local owner = api[1] and _G[api[1]] or _G
          owner[api[2]] = function() error("refused") end
        end })
        Update(Aura(FRIEND))
        assert.same({}, wow.emotePerforms, api[2])
      end
    end)
  end)

  it("a changed setting applies to the next buff and never emotes by itself (AC11)", function()
    Load("off")
    local function Set(who) assert.is_true(wow.SetSetting(ns, "buffThanks.who", who)) end
    local aura = Aura(FRIEND)
    Set("notGroup")
    assert.is_true(Listening())
    Add(aura) -- skipped by the setting, so not remembered
    Set("everyone")
    assert.same({}, wow.emotePerforms)
    Buff(FRIEND)
    assert.same({ "Aldis" }, Thanked())
    Set("off")
    assert.is_false(Listening())
    Buff(STRANGER)
    Set("group")
    Buff(FRIEND) -- still thanked less than 5 minutes ago
    assert.same({ "Aldis" }, Thanked())
    assert.is_true(ns.SettingsData.Reset("social"))
    assert.equal("off", SofaboundDB.buffThanks.who)
    assert.is_false(Listening())
  end)

  describe("the wait before thanking (spec 046)", function()
    local function SetWho(who) assert.is_true(wow.SetSetting(ns, "buffThanks.who", who)) end
    local function SetDelay(delay) assert.is_true(wow.SetSetting(ns, "buffThanks.delay", delay)) end

    -- Expects the only emote `seconds` from now, by name.
    local function AssertThanksAt(seconds, what)
      assert.same({}, Thanked(), what)
      wow.AdvanceTime(seconds - 0.01)
      assert.same({}, Thanked(), what)
      wow.AdvanceTime(0.01)
      assert.same({ "Aldis" }, Thanked(), what)
      assert.same({ "THANK", "Aldis", true }, wow.emotePerforms[1].args, what)
      wow.AdvanceTime(10)
      assert.equal(1, #wow.emotePerforms, what)
    end

    it("No Delay thanks at once with no timer; 1, 2 and 3 Seconds once, at that time (AC8)", function()
      Load("everyone", { delay = "none" })
      local timers = #wow.timers
      Buff(FRIEND)
      assert.same({ "Aldis" }, Thanked())
      assert.equal(timers, #wow.timers)
      for seconds = 1, 3 do
        Load("everyone", { delay = tostring(seconds) })
        Buff(FRIEND)
        AssertThanksAt(seconds, seconds)
      end
    end)

    it("Random draws a time from 1 to 3 seconds for each thank-you (AC8)", function()
      local original, draws = math.random, nil
      finally(function() math.random = original end)
      math.random = function(...)
        assert.equal(0, select("#", ...))
        return table.remove(draws, 1)
      end
      for draw, seconds in pairs({ [0] = 1, [0.35] = 1.7, [0.999999] = 3 }) do
        draws = { draw }
        Load("everyone", { delay = "random" })
        Buff(FRIEND)
        AssertThanksAt(seconds, draw)
      end
      draws = { 0.5, 0 }
      Load("everyone", { delay = "random" })
      Add(Aura(FRIEND), Aura(STRANGER))
      wow.AdvanceTime(1)
      assert.same({ "Brenna-ArgentDawn" }, Thanked())
      wow.AdvanceTime(1)
      assert.same({ "Brenna-ArgentDawn", "Aldis" }, Thanked())
    end)

    it("is 2 seconds for a new save, one with only `who`, and an invalid value (AC9)", function()
      Load(nil)
      assert.equal("2", SofaboundDB.buffThanks.delay)
      SetWho("everyone")
      Buff(FRIEND)
      AssertThanksAt(2, "new")
      Load(nil, { saved = { buffThanks = { who = "everyone" } } })
      assert.equal("2", SofaboundDB.buffThanks.delay)
      Buff(FRIEND)
      AssertThanksAt(2, "only who")
      for _, delay in ipairs({ "junk", 5, {} }) do
        Load("everyone", { delay = delay })
        Buff(FRIEND)
        AssertThanksAt(2, tostring(delay))
      end
    end)

    it("combat, a loading screen or Off drops it for good, also when over within the wait (AC10)", function()
      local drops = {
        combat = EnterCombat,
        ["combat that ends"] = function() EnterCombat() LeaveCombat() end,
        ["the Combat restriction"] = function() wow.ChangeCombatRestriction(true) end,
        ["the Combat restriction that ends"] = function()
          wow.ChangeCombatRestriction(true)
          wow.ChangeCombatRestriction(false)
        end,
        ["lockdown alone"] = function() wow.inCombat = true end,
        ["entering the world"] = function() wow.FireEvent("PLAYER_ENTERING_WORLD", false, false) end,
        ["a loading screen"] = function() wow.FireEvent("LOADING_SCREEN_ENABLED") end,
        Off = function() SetWho("off") end,
        ["Off and on again"] = function() SetWho("off") SetWho("everyone") end,
        Defaults = function() assert.is_true(ns.SettingsData.Reset("social")) end,
      }
      for name, drop in pairs(drops) do
        Load("everyone", { delay = "3" })
        wow.InstallRestrictedActions()
        Buff(FRIEND)
        wow.AdvanceTime(1)
        drop()
        wow.AdvanceTime(10)
        assert.same({}, Thanked(), name)
        LeaveCombat()
        if SofaboundDB.buffThanks.who == "off" then SetWho("everyone") end
        SofaboundDB.buffThanks.delay = "3"
        wow.AdvanceTime(1)
        Buff(FRIEND) -- the dropped one still counts for the 5 minutes
        Buff(STRANGER)
        wow.AdvanceTime(10)
        assert.same({ "Brenna-ArgentDawn" }, Thanked(), name)
      end
    end)

    it("each player is thanked at their own time; a second buff adds nothing (AC11)", function()
      Load("everyone", { delay = "2" })
      Buff(FRIEND)
      wow.AdvanceTime(1)
      Buff(STRANGER)
      Buff(FRIEND)
      wow.AdvanceTime(0.99)
      assert.same({}, Thanked())
      wow.AdvanceTime(0.01)
      assert.same({ "Aldis" }, Thanked())
      wow.AdvanceTime(0.99)
      assert.same({ "Aldis" }, Thanked())
      wow.AdvanceTime(0.01)
      assert.same({ "Aldis", "Brenna-ArgentDawn" }, Thanked())
      wow.AdvanceTime(10)
      assert.equal(2, #wow.emotePerforms)
    end)

    it("a changed delay is for the next buff; one that's waiting keeps its time (AC12)", function()
      Load("everyone", { delay = "2" })
      Buff(FRIEND)
      wow.AdvanceTime(1)
      SetDelay("none")
      assert.same({}, Thanked())
      Buff(STRANGER)
      assert.same({ "Brenna-ArgentDawn" }, Thanked())
      wow.AdvanceTime(1)
      assert.same({ "Brenna-ArgentDawn", "Aldis" }, Thanked())

      Load("everyone", { delay = "1" })
      Buff(FRIEND)
      SetDelay("3")
      SetWho("notGroup") -- not Off, so it drops nothing
      Buff(STRANGER)
      wow.AdvanceTime(1)
      assert.same({ "Aldis" }, Thanked())
      wow.AdvanceTime(1.99)
      assert.same({ "Aldis" }, Thanked())
      wow.AdvanceTime(0.01)
      assert.same({ "Aldis", "Brenna-ArgentDawn" }, Thanked())
    end)
  end)

  it("combat and loading screens count with the setting Off too (AC8, AC9)", function()
    Load("off")
    EnterCombat()
    local aura = Aura(FRIEND)
    LeaveCombat()
    wow.SetSetting(ns, "buffThanks.who", "everyone")
    Update(aura)
    wow.SetSetting(ns, "buffThanks.who", "off")
    wow.AdvanceTime(1)
    aura = Aura(FRIEND)
    wow.FireEvent("PLAYER_ENTERING_WORLD", false, false)
    wow.SetSetting(ns, "buffThanks.who", "everyone")
    Update(aura)
    assert.same({}, wow.emotePerforms)
  end)

  it("without an API it needs there's no row, no page and no error (AC12)", function()
    local function HasPage()
      for _, page in ipairs(ns.SettingsData.Pages()) do
        if page.id == "social" then return true end
      end
      return false
    end
    Load("everyone")
    assert.is_true(HasPage())
    for _, path in ipairs({ "C_UnitAuras", "C_UnitAuras.GetAuraDataByAuraInstanceID", "C_UnitAuras.GetAuraCasterGUID",
      "GetPlayerInfoByGUID", "UnitGUID", "C_PartyInfo", "C_PartyInfo.IsGUIDInGroup", "C_ChatInfo",
      "C_ChatInfo.PerformEmote" }) do
      Load("everyone", { beforeLoad = function()
        local owner, key = path:match("^(.+)%.(.+)$")
        if owner then _G[owner][key] = nil else _G[path] = nil end
      end })
      assert.is_false(HasPage(), path)
      assert.is_false(Listening(), path)
      Buff(FRIEND)
      EnterCombat()
      LeaveCombat()
      assert.same({}, wow.emotePerforms, path)
    end
  end)
end)
