local wow = require("tests.wow_stubs")

local function DeepCopy(v)
  if type(v) ~= "table" then return v end
  local out = {}
  for k, x in pairs(v) do out[k] = DeepCopy(x) end
  return out
end

describe("RingEmotes (spec 030 T1)", function()
  local E

  before_each(function()
    E = wow.LoadAddon().RingEmotes
    E.ResetCache()
  end)

  after_each(function()
    E.ResetCache()
  end)

  describe("DisplayName", function()
    it("takes the name from the slash command", function()
      wow.InstallEmotes()
      assert.equal("Dance", E.DisplayName("DANCE"))
      assert.equal("Wave", E.DisplayName("WAVE"))
    end)

    it("falls back to the token with its first letter capitalized", function()
      wow.InstallEmotes({ commands = false })
      assert.equal("Dance", E.DisplayName("DANCE"))
      E.ResetCache()
      wow.InstallEmotes({ commands = { [10] = "/" } })
      assert.equal("Dance", E.DisplayName("DANCE"))
    end)

    it("uses the fallback for an unknown token and for one at or past MAXEMOTEINDEX", function()
      wow.InstallEmotes({ max = 40, tokens = { [10] = "DANCE", [40] = "LATE" },
        commands = { [10] = "/dance", [40] = "/lateness" } })
      assert.equal("Cheerful", E.DisplayName("CHEERFUL"))
      assert.equal("Late", E.DisplayName("LATE"))
      E.ResetCache()
      assert.equal("Dance", E.DisplayName("DANCE"))
    end)

    it("caches nothing while MAXEMOTEINDEX isn't a number, then finds the command", function()
      wow.InstallEmotes({ max = "x" })
      assert.equal("Dance", E.DisplayName("DANCE"))
      _G.EMOTE10_CMD1 = "/dancing"
      _G.MAXEMOTEINDEX = 628
      assert.equal("Dancing", E.DisplayName("DANCE"))
    end)

    it("keeps the first built map until ResetCache, walking the globals once", function()
      wow.InstallEmotes()
      local reads = 0
      local old = getmetatable(_G)
      setmetatable(_G, { __index = function(_, key)
        if type(key) == "string" and key:match("^EMOTE%d+_TOKEN$") then reads = reads + 1 end
      end })
      local ok, err = pcall(function()
        assert.equal("Dance", E.DisplayName("DANCE"))
        local first = reads
        assert.is_true(first > 0)
        _G.EMOTE10_CMD1 = "/boogie"
        assert.equal("Dance", E.DisplayName("DANCE"))
        assert.equal("Wave", E.DisplayName("WAVE"))
        assert.equal(first, reads)
        E.ResetCache()
        assert.equal("Boogie", E.DisplayName("DANCE"))
      end)
      setmetatable(_G, old)
      assert.is_true(ok, err)
    end)

    it("skips secret and non-string commands, and keeps the first match", function()
      wow.InstallEmotes({ tokens = { [1] = "DANCE", [2] = "DANCE", [3] = "WAVE", [4] = "BOW" },
        commands = { [1] = 5, [2] = "/dance", [3] = "/wave", [4] = "/bow" } })
      local secret = "/bow"
      _G.issecretvalue = function(v) return v == secret end
      assert.equal("Dance", E.DisplayName("DANCE"))
      assert.equal("Wave", E.DisplayName("WAVE"))
      assert.equal("Bow", E.DisplayName("BOW")) -- fallback
    end)

    it("never raises on a non-token argument", function()
      wow.InstallEmotes()
      assert.equal("nil", E.DisplayName(nil))
      assert.equal("5", E.DisplayName(5))
      assert.equal("dance", E.DisplayName("dance"))
      assert.is_string(E.DisplayName({}))
    end)
  end)

  describe("Tokens", function()
    it("joins the two lists in order without duplicates", function()
      wow.InstallEmotes()
      assert.same({ "WAVE", "DANCE", "BOW", "CHEER", "CHARGE", "FORTHEALLIANCE" }, E.Tokens())
    end)

    it("drops invalid entries", function()
      wow.InstallEmotes({ emoteList = { "WAVE", "dance", string.rep("A", 33), 5, {}, "OK" },
        speechList = { "", "B2" } })
      assert.same({ "WAVE", "OK", "B2" }, E.Tokens())
    end)

    it("returns a new table each call and leaves Blizzard's tables unchanged", function()
      wow.InstallEmotes()
      local listA, listB = _G.EmoteList, _G.TextEmoteSpeechList
      local copyA, copyB = DeepCopy(listA), DeepCopy(listB)
      local one, two = E.Tokens(), E.Tokens()
      assert.are_not.equal(one, two)
      assert.are_not.equal(listA, one)
      assert.are_not.equal(listB, one)
      table.sort(one)
      one[#one + 1] = "ZZZ"
      assert.same(copyA, listA)
      assert.same(copyB, listB)
      assert.equal(listA, _G.EmoteList)
    end)

    it("uses the other list when one isn't a table, and {} when neither is", function()
      wow.InstallEmotes({ emoteList = "x" })
      assert.same({ "CHEER", "CHARGE", "DANCE", "FORTHEALLIANCE" }, E.Tokens())
      wow.InstallEmotes({ speechList = 3 })
      assert.same({ "WAVE", "DANCE", "BOW" }, E.Tokens())
      wow.InstallEmotes({ emoteList = false, speechList = false })
      assert.same({}, E.Tokens())
    end)
  end)

  describe("PlayerToken", function()
    it("swaps the faction cheer to the player's faction", function()
      wow.playerFaction = "Horde"
      assert.equal("FORTHEHORDE", E.PlayerToken("FORTHEALLIANCE"))
      assert.equal("FORTHEHORDE", E.PlayerToken("FORTHEHORDE"))
      wow.playerFaction = "Alliance"
      assert.equal("FORTHEALLIANCE", E.PlayerToken("FORTHEHORDE"))
      assert.equal("FORTHEALLIANCE", E.PlayerToken("FORTHEALLIANCE"))
    end)

    it("leaves other tokens and unreadable factions unchanged", function()
      assert.equal("DANCE", E.PlayerToken("DANCE"))
      wow.playerFaction = "Neutral"
      assert.equal("FORTHEHORDE", E.PlayerToken("FORTHEHORDE"))
      wow.playerFaction = nil
      assert.equal("FORTHEHORDE", E.PlayerToken("FORTHEHORDE"))
      wow.playerFaction = "Horde"
      _G.issecretvalue = function() return true end
      assert.equal("FORTHEALLIANCE", E.PlayerToken("FORTHEALLIANCE"))
      _G.issecretvalue = function() return false end
      _G.UnitFactionGroup = function() error("boom") end
      assert.equal("FORTHEALLIANCE", E.PlayerToken("FORTHEALLIANCE"))
      _G.UnitFactionGroup = nil
      assert.equal("FORTHEALLIANCE", E.PlayerToken("FORTHEALLIANCE"))
    end)
  end)
end)
