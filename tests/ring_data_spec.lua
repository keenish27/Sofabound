local wow = require("tests.wow_stubs")

describe("RingData", function()
  local RD

  before_each(function()
    RD = wow.LoadAddon().RingData
  end)

  describe("IsValidID", function()
    it("accepts valid IDs", function()
      for _, id in ipairs({ "1", "Food", "Pots2", "ABCDEFGH" }) do
        assert.is_true(RD.IsValidID(id), id)
      end
    end)

    it("rejects bad IDs", function()
      local bad = { "Food Yum", " Food", "Food!", "Breakfast", "", "Caf\195\169", 1, nil, {}, true }
      for i = 1, 10 do
        assert.is_false(RD.IsValidID(bad[i]), tostring(bad[i]))
      end
    end)

    it("rejects every reserved name in any case", function()
      for name in pairs(RD.RESERVED) do
        assert.is_false(RD.IsValidID(name))
        assert.is_false(RD.IsValidID(name:upper()))
        assert.is_false(RD.IsValidID(name:sub(1, 1):upper() .. name:sub(2)))
      end
    end)

    it("describes the rules", function()
      assert.truthy(RD.ID_RULES_TEXT:find("1-8"))
      assert.truthy(RD.ID_RULES_TEXT:find("letters or digits"))
      assert.truthy(RD.ID_RULES_TEXT:find("no spaces"))
    end)
  end)

  describe("Names", function()
    it("matches the spec for 1 and Food", function()
      assert.same({ button = "CouchcraftRing1", frame = "CouchcraftRing1_Frame",
        close = "CouchcraftRing1_Close", macro = "CC Ring 1", display = "Ring 1" }, RD.Names("1"))
      assert.same({ button = "CouchcraftRingFood", frame = "CouchcraftRingFood_Frame",
        close = "CouchcraftRingFood_Close", macro = "CC Ring Food", display = "Ring Food" },
        RD.Names("Food"))
    end)

    it("keeps macro names within 16 characters", function()
      assert.is_true(#RD.Names("ABCDEFGH").macro <= 16)
    end)

    it("raises on an invalid ID", function()
      assert.has_error(function() RD.Names("bad id") end)
      assert.has_error(function() RD.Names("add") end)
    end)

    it("has the single default ID", function()
      assert.equal("1", RD.DEFAULT_ID)
    end)
  end)

  describe("Normalize", function()
    it("keeps valid slices and drops invalid ones", function()
      local rings = { list = { { id = "1", slices = {
        { kind = "item", id = 5 }, { kind = "bogus", id = 6 }, { kind = "spell", id = "x" },
        { kind = "spell", id = 7 }, { kind = "item", id = 1.5 }, { kind = "item", id = -1 },
        "junk", { kind = "item", id = 8 },
      } } } }
      local _, usable = RD.Normalize(rings)
      assert.same({ { kind = "item", id = 5 }, { kind = "spell", id = 7 }, { kind = "item", id = 8 } },
        usable[1].slices)
    end)

    it("drops slices past 8", function()
      local slices = {}
      for i = 1, 12 do slices[i] = { kind = "item", id = i } end
      local rings = RD.Normalize({ list = { { id = "1", slices = slices } } })
      assert.equal(8, #rings.list[1].slices)
      assert.equal(8, rings.list[1].slices[8].id)
    end)

    it("ignores invalid and duplicate records but leaves them saved", function()
      local bad1, bad2 = { slices = {} }, { id = 5, slices = {} }
      local dup = { id = "FOOD", slices = { { kind = "item", id = 1 } } }
      local rings, usable = RD.Normalize({ list = {
        bad1, { id = "Food", slices = {} }, dup, bad2, { id = "Food Yum" },
      } })
      assert.equal(2, #usable) -- Food and the added ring 1
      assert.equal("Food", usable[1].id)
      assert.equal("1", usable[2].id)
      assert.equal(bad1, rings.list[1])
      assert.equal(dup, rings.list[3])
      assert.same({ { kind = "item", id = 1 } }, dup.slices)
    end)

    it("keeps a valid Food record and its slices", function()
      local food = { id = "Food", slices = { { kind = "item", id = 10 }, { kind = "spell", id = 20 } } }
      local rings = { list = { { id = "1", slices = {} }, food } }
      local expected = { id = "Food", slices = { { kind = "item", id = 10 }, { kind = "spell", id = 20 } } }
      local _, usable = RD.Normalize(rings)
      assert.same(expected, food)
      assert.equal(food, usable[2])
      assert.equal(2, #rings.list)
    end)

    it("adds ring 1 when absent", function()
      local rings, usable = RD.Normalize({ list = { { id = "Food", slices = {} } } })
      assert.equal(2, #rings.list)
      assert.same({ id = "1", slices = {} }, rings.list[2])
      assert.equal(2, #usable)
    end)

    it("repairs a non-table slices field", function()
      local _, usable = RD.Normalize({ list = { { id = "1", slices = 5 } } })
      assert.same({}, usable[1].slices)
    end)

    it("never raises on garbage", function()
      local garbage = {
        nil, 5, "x", {}, { list = 5 }, { list = { 1, "a", true, {}, { id = {} },
          { id = "1", slices = { 1, "a", {}, { kind = {}, id = {} } } }, { id = 7 } } },
        { list = { { id = "1", slices = { [1e9] = { kind = "item", id = 1 }, [-3] = 1, x = 2 } } } },
      }
      for i = 1, 7 do
        assert.has_no.errors(function() RD.Normalize(garbage[i]) end, "case " .. i)
      end
    end)
  end)

  describe("Find", function()
    it("is case-insensitive and skips unusable records", function()
      local food = { id = "Food", slices = {} }
      local rings = { list = { { id = "bad id" }, food } }
      assert.equal(food, RD.Find(rings, "FOOD"))
      assert.equal(food, RD.Find(rings, "food"))
      assert.is_nil(RD.Find(rings, "bad id"))
      assert.is_nil(RD.Find(rings, "other"))
      assert.is_nil(RD.Find(nil, "Food"))
      assert.is_nil(RD.Find(rings, 5))
    end)
  end)

  describe("edits", function()
    local rec
    before_each(function() rec = { id = "1", slices = {} } end)

    it("adds slices", function()
      assert.is_true(RD.AddSlice(rec, "item", 5))
      assert.is_true(RD.AddSlice(rec, "spell", 5))
      assert.same({ { kind = "item", id = 5 }, { kind = "spell", id = 5 } }, rec.slices)
    end)

    it("refuses duplicates, a 9th entry and bad entries without changing anything", function()
      RD.AddSlice(rec, "item", 5)
      local ok, reason = RD.AddSlice(rec, "item", 5)
      assert.is_false(ok); assert.equal("duplicate", reason)
      for i = 1, 7 do RD.AddSlice(rec, "item", 100 + i) end
      assert.equal(8, #rec.slices)
      ok, reason = RD.AddSlice(rec, "item", 999)
      assert.is_false(ok); assert.equal("full", reason)
      assert.equal(8, #rec.slices)
      ok, reason = RD.AddSlice({ id = "1", slices = {} }, "food", 1)
      assert.is_false(ok); assert.equal("badentry", reason)
      ok, reason = RD.AddSlice(rec, "item", "x")
      assert.is_false(ok); assert.equal("badentry", reason)
      ok, reason = RD.AddSlice(nil, "item", 1)
      assert.is_false(ok); assert.equal("badentry", reason)
    end)

    it("removes a slice and moves later ones up", function()
      RD.AddSlice(rec, "item", 1); RD.AddSlice(rec, "item", 2); RD.AddSlice(rec, "item", 3)
      assert.is_true(RD.RemoveSlice(rec, 2))
      assert.same({ { kind = "item", id = 1 }, { kind = "item", id = 3 } }, rec.slices)
    end)

    it("refuses a bad slice number and changes nothing", function()
      RD.AddSlice(rec, "item", 1)
      for _, bad in ipairs({ 0, 2, -1, 1.5, "1" }) do
        local ok, reason = RD.RemoveSlice(rec, bad)
        assert.is_false(ok); assert.equal("badslice", reason)
      end
      assert.equal(1, #rec.slices)
    end)

    it("clears", function()
      RD.AddSlice(rec, "item", 1)
      assert.is_true(RD.Clear(rec))
      assert.same({}, rec.slices)
    end)
  end)

  describe("IsGreyed", function()
    it("greys items with no count, unknown or unusable spells, and cooldowns", function()
      assert.is_true(RD.IsGreyed({ kind = "item", count = 0 }))
      assert.is_true(RD.IsGreyed({ kind = "item" }))
      assert.is_true(RD.IsGreyed({ kind = "spell", known = false, usable = true }))
      assert.is_true(RD.IsGreyed({ kind = "spell", known = true, usable = false }))
      assert.is_true(RD.IsGreyed({ kind = "item", count = 3, onCooldown = true }))
      assert.is_true(RD.IsGreyed({ kind = "spell", known = true, usable = true, onCooldown = true }))
    end)

    it("doesn't grey a usable, in-stock entry", function()
      assert.is_false(RD.IsGreyed({ kind = "item", count = 2 }))
      assert.is_false(RD.IsGreyed({ kind = "spell", known = true, usable = true }))
    end)
  end)

  describe("saved data on load", function()
    it("gives defaults and ring 1", function()
      wow.LoadAndInit()
      assert.is_true(CouchcraftDB.rings.enabled)
      assert.is_table(CouchcraftCharDB.rings.list)
      assert.equal("1", CouchcraftCharDB.rings.list[1].id)
    end)
  end)
end)
