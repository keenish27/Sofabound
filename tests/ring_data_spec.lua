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
      assert.same({ button = "SofaboundRing1", frame = "SofaboundRing1_Frame",
        close = "SofaboundRing1_Close", macro = "SB Ring 1", display = "Ring 1" }, RD.Names("1"))
      assert.same({ button = "SofaboundRingFood", frame = "SofaboundRingFood_Frame",
        close = "SofaboundRingFood_Close", macro = "SB Ring Food", display = "Ring Food" },
        RD.Names("Food"))
    end)

    it("keeps macro names within 16 characters (spec 019 AC6)", function()
      assert.equal("SB Ring ABCDEFGH", RD.Names("ABCDEFGH").macro)
      assert.equal(16, #RD.Names("ABCDEFGH").macro)
      assert.equal("SB Ring Food", RD.Names("Food").macro)
      assert.equal("SofaboundRingFood", RD.Names("Food").button)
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
      assert.equal(1, #usable) -- Food only: no ring 1 is added (spec 011)
      assert.equal("Food", usable[1].id)
      assert.equal(5, #rings.list)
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

    it("no longer adds ring 1 when absent (spec 011)", function()
      local rings, usable = RD.Normalize({ list = { { id = "Food", slices = {} } } })
      assert.same({ list = { { id = "Food", slices = {} } } }, rings)
      assert.equal(1, #usable)
      local empty, none = RD.Normalize({ list = {} })
      assert.same({ list = {} }, empty)
      assert.same({}, none)
      local fresh, nothing = RD.Normalize(nil)
      assert.same({ list = {} }, fresh)
      assert.same({}, nothing)
    end)

    it("keeps a v0.6.x ring 1 and its slices, wherever it is in the list", function()
      local one = { id = "1", slices = { { kind = "item", id = 5 } }, macroIcon = 77 }
      local rings, usable = RD.Normalize({ list = { { id = "Food", slices = {} }, one } })
      assert.equal(2, #rings.list)
      assert.equal(one, usable[2])
      assert.same({ id = "1", slices = { { kind = "item", id = 5 } }, macroIcon = 77 }, one)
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

  describe("collection kinds (spec 015 AC7)", function()
    it("lists every slice kind", function()
      assert.same({ "item", "spell", "mount", "pet", "toy", "emote", "macro" }, RD.KINDS)
      for _, kind in ipairs(RD.KINDS) do assert.is_true(RD.IsValidKind(kind), kind) end
      for _, kind in ipairs({ "Macro", "equipset", "Mount", "", 5, {} }) do
        assert.is_false(RD.IsValidKind(kind), tostring(kind))
      end
      assert.is_false(RD.IsValidKind(nil))
    end)

    it("Normalize keeps mount, pet and toy slices with positive integer IDs", function()
      local rings = { list = { { id = "1", slices = {
        { kind = "mount", id = 7 }, { kind = "pet", id = 40 }, { kind = "toy", id = 54452 },
        { kind = "mount", id = 0 }, { kind = "pet", id = -2 }, { kind = "toy", id = 1.5 },
        { kind = "mount", id = "7" }, { kind = "macro", id = 3 }, { kind = "equipset", id = 4 },
        { kind = "item", id = 5 },
      } } } }
      local _, usable = RD.Normalize(rings)
      assert.same({
        { kind = "mount", id = 7 }, { kind = "pet", id = 40 }, { kind = "toy", id = 54452 },
        { kind = "item", id = 5 },
      }, usable[1].slices)
    end)

    it("an existing item/spell save loads unchanged", function()
      local saved = { list = { { id = "1", macroIcon = 77, slices = {
        { kind = "item", id = 5 }, { kind = "spell", id = 9 },
      } } } }
      local expected = { list = { { id = "1", macroIcon = 77, slices = {
        { kind = "item", id = 5 }, { kind = "spell", id = 9 },
      } } } }
      RD.Normalize(saved)
      assert.same(expected, saved)
    end)

    it("AddSlice takes the new kinds, refuses duplicates by kind and ID", function()
      local rec = { id = "1", slices = {} }
      assert.is_true(RD.AddSlice(rec, "mount", 7))
      assert.is_true(RD.AddSlice(rec, "toy", 7)) -- same number, other kind: not a duplicate
      assert.is_true(RD.AddSlice(rec, "pet", 7))
      assert.same({ false, "duplicate" }, { RD.AddSlice(rec, "mount", 7) })
      assert.same({ false, "duplicate" }, { RD.AddSlice(rec, "toy", 7) })
      assert.same({ false, "badentry" }, { RD.AddSlice(rec, "pet", 0) })
      assert.same({ false, "badentry" }, { RD.AddSlice(rec, "macro", 1) })
      assert.same({ { kind = "mount", id = 7 }, { kind = "toy", id = 7 }, { kind = "pet", id = 7 } },
        rec.slices)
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

  describe("IsGearEquipLoc (spec 031 AC2a)", function()
    it("is true for equip locations that are gear", function()
      for _, loc in ipairs({ "INVTYPE_TRINKET", "INVTYPE_FINGER", "INVTYPE_HEAD", "INVTYPE_WEAPON",
        "INVTYPE_FOO" }) do
        assert.is_true(RD.IsGearEquipLoc(loc), loc)
      end
    end)

    it("is false for empty, non-equip, bag, quiver, ammo and non-strings", function()
      for _, loc in ipairs({ "", "INVTYPE_NON_EQUIP_IGNORE", "INVTYPE_BAG", "INVTYPE_QUIVER", "INVTYPE_AMMO",
        5, {}, true }) do
        assert.is_false(RD.IsGearEquipLoc(loc), tostring(loc))
      end
      assert.is_false(RD.IsGearEquipLoc(nil))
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

    it("greys a mount, pet or toy that isn't known or usable, or is on cooldown (spec 015 AC10)", function()
      for _, kind in ipairs({ "mount", "pet", "toy", "macro" }) do
        assert.is_true(RD.IsGreyed({ kind = kind, known = false, usable = true }), kind)
        assert.is_true(RD.IsGreyed({ kind = kind, known = true, usable = false }), kind)
        assert.is_true(RD.IsGreyed({ kind = kind }), kind)
        assert.is_true(RD.IsGreyed({ kind = kind, known = true, usable = true, onCooldown = true }), kind)
        assert.is_false(RD.IsGreyed({ kind = kind, known = true, usable = true }), kind)
        -- No count rule for these kinds.
        assert.is_false(RD.IsGreyed({ kind = kind, known = true, usable = true, count = 0 }), kind)
      end
      -- Only the active mount is never greyed for being unusable (in combat, for example).
      assert.is_false(RD.IsGreyed({ kind = "mount", known = true, usable = false, active = true }))
      assert.is_true(RD.IsGreyed({ kind = "mount", known = true, usable = false, active = false }))
      assert.is_true(RD.IsGreyed({ kind = "mount", known = true, usable = false, active = 1 }))
      assert.is_true(RD.IsGreyed({ kind = "spell", known = true, usable = false, active = true }))
      assert.is_true(RD.IsGreyed({ kind = "equipset", known = true, usable = true }))
    end)

    it("doesn't grey a usable, in-stock entry", function()
      assert.is_false(RD.IsGreyed({ kind = "item", count = 2 }))
      assert.is_false(RD.IsGreyed({ kind = "spell", known = true, usable = true }))
    end)
  end)

  describe("macro icon rules (spec 009)", function()
    it("has the question mark constants", function()
      assert.equal(134400, RD.QUESTION_MARK_ICON)
      assert.equal("Interface\\Icons\\INV_Misc_QuestionMark", RD.QUESTION_MARK_PATH)
    end)

    it("validates icons", function()
      assert.is_true(RD.IsValidMacroIcon(135432))
      assert.is_true(RD.IsValidMacroIcon("Interface\\Icons\\Foo"))
      for _, bad in ipairs({ 0, -5, 1.5, "", true, {}, function() end }) do
        assert.is_false(RD.IsValidMacroIcon(bad))
      end
      assert.is_false(RD.IsValidMacroIcon(nil))
    end)

    it("recognizes the question mark", function()
      assert.is_true(RD.IsQuestionMark(134400))
      assert.is_true(RD.IsQuestionMark("interface\\icons\\inv_misc_questionmark"))
      assert.is_false(RD.IsQuestionMark(135432))
      assert.is_false(RD.IsQuestionMark("134400"))
      assert.is_false(RD.IsQuestionMark(nil))
      assert.is_false(RD.IsQuestionMark({}))
    end)

    it("decides ownership", function()
      assert.is_true(RD.IsSofaboundIcon(134400, nil))
      assert.is_true(RD.IsSofaboundIcon("interface\\icons\\inv_misc_questionmark", nil))
      assert.is_true(RD.IsSofaboundIcon(5001, 5001))
      assert.is_true(RD.IsSofaboundIcon("Interface\\Icons\\Foo", "Interface\\Icons\\Foo"))
      assert.is_false(RD.IsSofaboundIcon(999, 5001))
      assert.is_false(RD.IsSofaboundIcon("a", "b"))
      assert.is_false(RD.IsSofaboundIcon(nil, nil))
      assert.is_false(RD.IsSofaboundIcon(nil, 5001))
      assert.is_false(RD.IsSofaboundIcon(5001, nil))
      assert.is_false(RD.IsSofaboundIcon(0, 0))
      assert.is_false(RD.IsSofaboundIcon(5001, "5001"))
      assert.is_false(RD.IsSofaboundIcon("5001", 5001))
    end)

    it("never raises on odd input", function()
      assert.has_no.errors(function()
        RD.IsSofaboundIcon({}, {})
        RD.IsQuestionMark(function() end)
        RD.IsValidMacroIcon(0 / 0)
      end)
    end)

    describe("Normalize macroIcon", function()
      it("keeps valid icons", function()
        local rings = { list = { { id = "1", slices = {}, macroIcon = 135432 },
          { id = "2", slices = {}, macroIcon = "Interface\\Icons\\Foo" } } }
        local _, usable = RD.Normalize(rings)
        assert.equal(135432, usable[1].macroIcon)
        assert.equal("Interface\\Icons\\Foo", usable[2].macroIcon)
      end)

      it("drops invalid icons and leaves other fields alone", function()
        local bads = { {}, 0, -5, 1.5, "", true, function() end }
        for _, bad in ipairs(bads) do
          local rings = { list = { { id = "1", extra = "x",
            slices = { { kind = "item", id = 5 } }, macroIcon = bad } } }
          local _, usable = RD.Normalize(rings)
          assert.is_nil(usable[1].macroIcon)
          assert.equal("x", usable[1].extra)
          assert.same({ { kind = "item", id = 5 } }, usable[1].slices)
        end
      end)

      it("leaves an ignored duplicate's bad icon in place", function()
        local rings = { list = { { id = "1", slices = {} },
          { id = "1", slices = {}, macroIcon = 0 } } }
        RD.Normalize(rings)
        assert.equal(0, rings.list[2].macroIcon)
      end)

      it("leaves a missing icon absent on load (upgrade from 0.6.0)", function()
        wow.LoadAndInit({ savedVariables = { SofaboundCharDB = { rings = { list = {
          { id = "1", slices = { { kind = "item", id = 5 } } } } } } } })
        local record = SofaboundCharDB.rings.list[1]
        assert.is_nil(record.macroIcon)
        assert.same({ { kind = "item", id = 5 } }, record.slices)
      end)

      it("keeps a saved valid icon on load", function()
        wow.LoadAndInit({ savedVariables = { SofaboundCharDB = { rings = { list = {
          { id = "1", slices = {}, macroIcon = 135432 } } } } } })
        assert.equal(135432, SofaboundCharDB.rings.list[1].macroIcon)
      end)
    end)
  end)

  describe("multi-ring rules", function()
    local function recs(...)
      local out = {}
      for i, id in ipairs({ ... }) do
        out[i] = { id = id, slices = {} }
      end
      return out
    end
    local function slices(ids)
      local out = {}
      for i, n in ipairs(ids) do
        out[i] = { kind = "item", id = n }
      end
      return { id = "1", slices = out }
    end
    local function ids(record)
      local out = {}
      for i, s in ipairs(record.slices) do
        out[i] = s.id
      end
      return out
    end

    it("caps rings at 8 and reserves the new words", function()
      assert.equal(8, RD.MAX_RINGS)
      for _, w in ipairs({ "new", "delete", "rename", "move" }) do
        assert.is_true(RD.RESERVED[w])
        assert.is_false(RD.IsValidID(w))
      end
    end)

    it("NextFreeID gives the lowest free number", function()
      assert.equal("1", RD.NextFreeID({}))
      assert.equal("2", RD.NextFreeID(recs("1")))
      assert.equal("1", RD.NextFreeID(recs("2", "Food")))
      assert.equal("3", RD.NextFreeID(recs("1", "2", "4")))
      assert.is_nil(RD.NextFreeID(recs("1", "2", "3", "4", "5", "6", "7", "8")))
      assert.is_nil(RD.NextFreeID(recs("a", "b", "c", "d", "e", "f", "g", "h")))
    end)

    it("NextFreeID never raises on garbage", function()
      assert.equal("1", RD.NextFreeID({ 5, "x", { id = 3 } }))
      assert.is_nil(RD.NextFreeID(nil))
      assert.is_nil(RD.NextFreeID("x"))
    end)

    it("IsIDFree checks validity and other records", function()
      local usable = recs("1", "Food")
      assert.is_true(RD.IsIDFree(usable, "Pots"))
      assert.is_false(RD.IsIDFree(usable, "food"))
      assert.is_false(RD.IsIDFree(usable, "FOOD"))
      assert.is_false(RD.IsIDFree(usable, "1"))
      assert.is_false(RD.IsIDFree(usable, "bad id"))
      assert.is_false(RD.IsIDFree(usable, "Breakfast"))
      for _, w in ipairs({ "new", "Delete", "RENAME", "move", "add" }) do
        assert.is_false(RD.IsIDFree(usable, w), w)
      end
    end)

    it("IsIDFree allows a case change of except's own ID", function()
      local usable = recs("1", "food")
      assert.is_true(RD.IsIDFree(usable, "Food", usable[2]))
      assert.is_true(RD.IsIDFree(usable, "food", usable[2]))
      assert.is_false(RD.IsIDFree(usable, "1", usable[2]))
    end)

    it("IsIDFree never raises on garbage", function()
      assert.is_false(RD.IsIDFree(nil, "a"))
      assert.is_false(RD.IsIDFree({}, nil))
      assert.is_true(RD.IsIDFree({ 5, "x", {} }, "a"))
    end)

    it("MoveSlice moves and shifts", function()
      local r = slices({ 1, 2, 3, 4 })
      assert.is_true(RD.MoveSlice(r, 1, 3))
      assert.same({ 2, 3, 1, 4 }, ids(r))
      r = slices({ 1, 2, 3, 4 })
      assert.is_true(RD.MoveSlice(r, 4, 1))
      assert.same({ 4, 1, 2, 3 }, ids(r))
      assert.is_true(RD.MoveSlice(r, 2, 2))
      assert.same({ 4, 1, 2, 3 }, ids(r))
    end)

    it("MoveSlice and SwapSlices refuse bad indexes and change nothing", function()
      local bad = { 0, 5, -1, 1.5, "2", nil, {}, 0 / 0, math.huge }
      for _, fn in ipairs({ RD.MoveSlice, RD.SwapSlices }) do
        for i = 1, 9 do
          local r = slices({ 1, 2, 3, 4 })
          local ok, reason = fn(r, 1, bad[i])
          assert.is_false(ok)
          assert.equal("badslice", reason)
          ok = fn(r, bad[i], 1)
          assert.is_false(ok)
          assert.same({ 1, 2, 3, 4 }, ids(r))
        end
        local empty = slices({})
        local ok, reason = fn(empty, 1, 1)
        assert.is_false(ok)
        assert.equal("badslice", reason)
        ok, reason = fn(nil, 1, 2)
        assert.is_false(ok)
        assert.equal("badentry", reason)
        ok = fn({ slices = "x" }, 1, 2)
        assert.is_false(ok)
      end
    end)

    it("SwapSlices swaps two slots", function()
      local r = slices({ 1, 2, 3 })
      assert.is_true(RD.SwapSlices(r, 1, 3))
      assert.same({ 3, 2, 1 }, ids(r))
      assert.is_true(RD.SwapSlices(r, 2, 2))
      assert.same({ 3, 2, 1 }, ids(r))
    end)

    it("RemoveRecord removes that exact table and keeps the rest in order", function()
      local a, dup, b = { id = "1" }, { id = "1" }, { id = "2" }
      local rings = { list = { a, dup, b } }
      assert.is_true(RD.RemoveRecord(rings, a))
      assert.same({ dup, b }, rings.list)
      assert.equal(dup, rings.list[1])
      assert.is_false(RD.RemoveRecord(rings, a))
      assert.is_false(RD.RemoveRecord(rings, { id = "2" }))
      assert.is_false(RD.RemoveRecord(nil, a))
      assert.is_false(RD.RemoveRecord({}, a))
      assert.is_false(RD.RemoveRecord(rings, nil))
      assert.equal(2, #rings.list)
    end)

    it("Visible caps at 8 and returns a new list", function()
      local usable = recs("1", "2", "3", "4", "5", "6", "7", "8", "9", "10")
      local v = RD.Visible(usable)
      assert.equal(8, #v)
      assert.equal(usable[8], v[8])
      assert.are_not.equal(usable, v)
      local few = recs("1", "2")
      assert.same(few, RD.Visible(few))
      assert.same({}, RD.Visible(nil))
    end)
  end)

  describe("spell ranks (spec 014 AC1)", function()
    local realSecret

    before_each(function() realSecret = _G.issecretvalue end)
    after_each(function() _G.issecretvalue = realSecret end)

    it("adds a rank subtext in brackets", function()
      assert.equal("Fireball (Rank 3)", RD.SpellDisplayName("Fireball", "Rank 3"))
      assert.equal("Fireball (Rang 3)", RD.SpellDisplayName("Fireball", "Rang 3"))
    end)

    it("leaves the plain name for empty, non-rank, nil and odd subtext", function()
      for _, subtext in ipairs({ "", "Racial", "Passive", "Shapeshift" }) do
        assert.equal("Fireball", RD.SpellDisplayName("Fireball", subtext))
      end
      assert.equal("Fireball", RD.SpellDisplayName("Fireball", nil))
      assert.equal("Fireball", RD.SpellDisplayName("Fireball", 3))
      assert.equal("Fireball", RD.SpellDisplayName("Fireball", {}))
      assert.is_nil(RD.SpellDisplayName(nil, "Rank 3"))
    end)

    it("returns a secret name or subtext's name unchanged, never touching the secret", function()
      local secretName, secretText = setmetatable({}, { __concat = error }), "Rank 3"
      _G.issecretvalue = function(v) return v == secretName or v == secretText end
      assert.equal(secretName, RD.SpellDisplayName(secretName, "Rank 3"))
      assert.equal("Fireball", RD.SpellDisplayName("Fireball", secretText))
      assert.is_nil(RD.RankNumber(secretText))
    end)

    it("RankNumber reads the first run of digits", function()
      assert.is_nil(RD.RankNumber(nil))
      assert.is_nil(RD.RankNumber(""))
      assert.is_nil(RD.RankNumber("Racial"))
      assert.is_nil(RD.RankNumber(7))
      assert.equal(12, RD.RankNumber("Rank 12"))
      assert.equal(3, RD.RankNumber("Rang 3 (4)"))
    end)
  end)

  describe("styles (spec 023 AC1, AC2)", function()
    -- Values that aren't a style (nil is tested on its own).
    local BAD = { "default", "Ring", "FLYOUT", "", "ring ", 1, 0, true, false, {}, function() end }

    it("only ring and flyout are valid", function()
      assert.is_true(RD.IsValidStyle("ring"))
      assert.is_true(RD.IsValidStyle("flyout"))
      assert.is_false(RD.IsValidStyle(nil))
      for _, bad in ipairs(BAD) do assert.is_false(RD.IsValidStyle(bad), tostring(bad)) end
    end)

    it("EffectiveStyle gives the right style for all six mixes", function()
      assert.equal("ring", RD.EffectiveStyle(nil, "ring"))
      assert.equal("ring", RD.EffectiveStyle("ring", "ring"))
      assert.equal("flyout", RD.EffectiveStyle("flyout", "ring"))
      assert.equal("flyout", RD.EffectiveStyle(nil, "flyout"))
      assert.equal("ring", RD.EffectiveStyle("ring", "flyout"))
      assert.equal("flyout", RD.EffectiveStyle("flyout", "flyout"))
    end)

    it("EffectiveStyle treats bad values as missing", function()
      assert.equal("ring", RD.EffectiveStyle())
      for _, bad in ipairs(BAD) do
        assert.equal("flyout", RD.EffectiveStyle(bad, "flyout"))
        assert.equal("flyout", RD.EffectiveStyle("flyout", bad))
        assert.equal("ring", RD.EffectiveStyle(nil, bad))
        assert.equal("ring", RD.EffectiveStyle(bad, bad))
      end
    end)

    -- select("#") proves the value comes back separately, even when it's nil.
    local function Step(own, step)
      assert.equal(2, select("#", RD.StepStyle(own, step)))
      local moved, style = RD.StepStyle(own, step)
      assert.equal(moved, RD.CanStepStyle(own, step))
      return { moved, style }
    end

    it("StepStyle goes Default, ring, flyout and back, with no wrap", function()
      assert.same({ true, "ring" }, Step(nil, 1))
      assert.same({ true, "flyout" }, Step("ring", 1))
      assert.same({ false, "flyout" }, Step("flyout", 1))
      assert.same({ true, "ring" }, Step("flyout", -1))
      assert.same({ true, nil }, Step("ring", -1))
      assert.same({ false, nil }, Step(nil, -1))
    end)

    it("StepStyle: a bad style counts as Default and a bad step doesn't move", function()
      for _, bad in ipairs(BAD) do
        assert.same({ true, "ring" }, Step(bad, 1))
        assert.same({ false, nil }, Step(bad, -1))
      end
      for _, step in ipairs({ 0, 2, -2, 0.5, 0 / 0, math.huge, "1", true, {} }) do
        assert.same({ false, "ring" }, Step("ring", step))
      end
      assert.same({ false, "ring" }, Step("ring", nil))
    end)

    it("NormalizeAccount fixes only a bad style, in the same table", function()
      for _, style in ipairs({ "ring", "flyout" }) do
        local rings = { enabled = false, style = style, other = 5 }
        assert.equal(rings, RD.NormalizeAccount(rings))
        assert.same({ enabled = false, style = style, other = 5 }, rings)
      end
      for _, bad in ipairs(BAD) do
        local rings = { enabled = false, style = bad, other = 5 }
        assert.equal(rings, RD.NormalizeAccount(rings))
        assert.same({ enabled = false, style = "ring", other = 5 }, rings)
      end
      assert.same({ style = "ring" }, RD.NormalizeAccount({}))
    end)

    it("NormalizeAccount never raises on garbage", function()
      for _, junk in ipairs({ 5, "x", true, false }) do
        assert.has_no.errors(function() RD.NormalizeAccount(junk) end)
      end
      assert.has_no.errors(function() RD.NormalizeAccount(nil) end)
    end)

    it("Normalize keeps good styles, removes bad ones and leaves other fields alone", function()
      local rings = { list = {
        { id = "A", slices = {}, style = "ring" }, { id = "B", slices = {}, style = "flyout" },
        { id = "C", slices = {} },
      } }
      RD.Normalize(rings)
      RD.Normalize(rings)
      assert.same({ list = {
        { id = "A", slices = {}, style = "ring" }, { id = "B", slices = {}, style = "flyout" },
        { id = "C", slices = {} },
      } }, rings)
      for _, bad in ipairs(BAD) do
        local record = { id = "1", slices = { { kind = "item", id = 5 } }, macroIcon = 7, extra = "x", style = bad }
        RD.Normalize({ list = { record } })
        assert.same({ id = "1", slices = { { kind = "item", id = 5 } }, macroIcon = 7, extra = "x" }, record)
      end
    end)

    it("Normalize cleans hidden records but not those with a bad or duplicate ID", function()
      local list = {}
      for i = 1, 9 do list[i] = { id = "R" .. i, slices = {}, style = "default" } end
      list[10] = { id = "r1", slices = {}, style = "default" }
      list[11] = { id = "Bad!", slices = {}, style = 5 }
      RD.Normalize({ list = list })
      for i = 1, 9 do assert.is_nil(list[i].style) end
      assert.equal("default", list[10].style)
      assert.equal(5, list[11].style)
    end)

    it("on load: the main style defaults to ring, and a good saved one is kept", function()
      wow.LoadAndInit()
      assert.same({ enabled = true, style = "ring" }, SofaboundDB.rings)
      local saved = { enabled = false, style = "flyout" }
      wow.LoadAndInit({ savedVariables = { SofaboundDB = { rings = saved } } })
      assert.equal(saved, SofaboundDB.rings)
      assert.same({ enabled = false, style = "flyout" }, saved)
    end)

    it("on load: an upgrade adds only the account style", function()
      local char = { rings = { list = { { id = "1", slices = { { kind = "item", id = 5 } }, macroIcon = 9 } } } }
      wow.LoadAndInit({ savedVariables = { SofaboundDB = { rings = { enabled = false } }, SofaboundCharDB = char } })
      assert.same({ enabled = false, style = "ring" }, SofaboundDB.rings)
      assert.same({ rings = { list = { { id = "1", slices = { { kind = "item", id = 5 } }, macroIcon = 9 } } } },
        SofaboundCharDB)
    end)

    it("on load: a bad account style is fixed, in the same table", function()
      for _, bad in ipairs(BAD) do
        local saved = { enabled = false, style = bad }
        wow.LoadAndInit({ savedVariables = { SofaboundDB = { rings = saved } } })
        assert.equal(saved, SofaboundDB.rings)
        assert.same({ enabled = false, style = "ring" }, saved)
      end
    end)

    it("on load: the account style is fixed even when cleaning the character data raises", function()
      local loaded = wow.LoadAddon({ savedVariables = { SofaboundDB = { rings = { style = "junk" } } } })
      loaded.RingData.Normalize = function() error("boom") end
      -- FireEvent raises reported errors again once every callback has run.
      assert.has_error(function() wow.FireEvent("ADDON_LOADED", wow.ADDON_NAME) end)
      assert.equal("ring", SofaboundDB.rings.style)
    end)
  end)

  describe("saved data on load", function()
    it("gives defaults and no ring (spec 011 AC3)", function()
      wow.LoadAndInit()
      assert.is_true(SofaboundDB.rings.enabled)
      assert.same({ list = {} }, SofaboundCharDB.rings)
    end)

    it("keeps a saved ring 1 on load (spec 011 AC4)", function()
      wow.LoadAndInit({ savedVariables = { SofaboundCharDB = { rings = { list = {
        { id = "1", slices = { { kind = "spell", id = 9 } } },
      } } } } })
      assert.same({ list = { { id = "1", slices = { { kind = "spell", id = 9 } } } } },
        SofaboundCharDB.rings)
    end)
  end)
  describe("emote slices (spec 030)", function()
    it("IsValidEmoteToken checks length and characters and never raises", function()
      for _, ok in ipairs({ "A", "DANCE", "B2", "0", string.rep("Z", 32) }) do
        assert.is_true(RD.IsValidEmoteToken(ok), ok)
      end
      for _, bad in ipairs({ "", string.rep("Z", 33), "dance", "Dance", "A B", "A_B", "A-B", "\195\169" }) do
        assert.is_false(RD.IsValidEmoteToken(bad), bad)
      end
      for _, bad in ipairs({ 5, true, {}, function() end }) do
        assert.is_false(RD.IsValidEmoteToken(bad))
      end
      assert.is_false(RD.IsValidEmoteToken(nil))
      assert.equal(32, RD.MAX_EMOTE_TOKEN_LENGTH)
    end)

    it("IsValidSliceID takes a token for emote and a whole number for every other kind", function()
      assert.is_true(RD.IsValidSliceID("emote", "DANCE"))
      assert.is_false(RD.IsValidSliceID("emote", 5))
      assert.is_false(RD.IsValidSliceID("emote", "dance"))
      for _, kind in ipairs({ "item", "spell", "mount", "pet", "toy" }) do
        assert.is_true(RD.IsValidSliceID(kind, 5), kind)
        assert.is_false(RD.IsValidSliceID(kind, "DANCE"), kind)
        assert.is_false(RD.IsValidSliceID(kind, "5"), kind)
        assert.is_false(RD.IsValidSliceID(kind, 0), kind)
        assert.is_false(RD.IsValidSliceID(kind, 1.5), kind)
      end
      assert.is_false(RD.IsValidSliceID("bogus", 5))
      assert.is_false(RD.IsValidSliceID(nil, "DANCE"))
      assert.is_true(RD.IsValidKind("emote"))
    end)

    it("Normalize keeps emote slices in order and drops junk IDs (AC5)", function()
      local rings = { list = { { id = "1", slices = {
        { kind = "item", id = 5 }, { kind = "emote", id = "DANCE" }, { kind = "emote", id = 7 },
        { kind = "emote", id = "dance" }, { kind = "emote", id = "" },
        { kind = "emote", id = string.rep("A", 33) }, { kind = "spell", id = "DANCE" },
        { kind = "item", id = "5" }, { kind = "emote", id = "WAVE" },
      } } } }
      local _, usable = RD.Normalize(rings)
      assert.same({ { kind = "item", id = 5 }, { kind = "emote", id = "DANCE" },
        { kind = "emote", id = "WAVE" } }, usable[1].slices)
    end)

    it("AddSlice accepts a token, refuses junk, a duplicate and a full ring", function()
      local record = { slices = {} }
      assert.is_true(RD.AddSlice(record, "emote", "DANCE"))
      assert.same({ { kind = "emote", id = "DANCE" } }, record.slices)
      for _, bad in ipairs({ "dance", "", 5, string.rep("A", 33) }) do
        local ok, why = RD.AddSlice(record, "emote", bad)
        assert.is_false(ok)
        assert.equal("badentry", why)
      end
      local ok, why = RD.AddSlice(record, "item", "DANCE")
      assert.is_false(ok)
      assert.equal("badentry", why)
      ok, why = RD.AddSlice(record, "emote", "DANCE")
      assert.is_false(ok)
      assert.equal("duplicate", why)
      -- Kind and ID are compared together: the number 5 and an item 5 don't collide with a token.
      assert.is_true(RD.AddSlice(record, "item", 5))
      for i = 1, 6 do assert.is_true(RD.AddSlice(record, "emote", "E" .. i)) end
      ok, why = RD.AddSlice(record, "emote", "LAST")
      assert.is_false(ok)
      assert.equal("full", why)
      assert.equal(8, #record.slices)
    end)

    it("IsGreyed is false for an emote whatever the other fields say", function()
      assert.is_false(RD.IsGreyed({ kind = "emote" }))
      assert.is_false(RD.IsGreyed({ kind = "emote", known = false, usable = false, onCooldown = true }))
      assert.is_false(RD.IsGreyed({ kind = "emote", count = 0 }))
    end)
  end)

  describe("macro slices (spec 042)", function()
    local LONGEST = "account:" .. string.rep("x", 120)
    local BAD = { 5, "", "account:", ":Heal", "guild:Heal", "Heal", "Account:Heal", LONGEST .. "x", {}, true }

    it("SplitMacroID splits at the first colon and never raises", function()
      assert.same({ "account", "a:b" }, { RD.SplitMacroID("account:a:b") })
      assert.same({ "character", " \195\169\n" }, { RD.SplitMacroID("character: \195\169\n") })
      for _, bad in ipairs(BAD) do assert.is_nil(RD.SplitMacroID(bad), tostring(bad)) end
      assert.is_nil(RD.SplitMacroID(nil))
    end)

    it("Normalize keeps valid macro slices unchanged and drops malformed IDs (AC11)", function()
      local slices = { { kind = "macro", id = "account:Heal" } }
      for _, bad in ipairs(BAD) do slices[#slices + 1] = { kind = "macro", id = bad } end
      slices[#slices + 1] = { kind = "macro" }
      slices[#slices + 1] = { kind = "item", id = "account:Heal" }
      slices[#slices + 1] = { kind = "macro", id = "character:a:b" }
      slices[#slices + 1] = { kind = "macro", id = LONGEST }
      local _, usable = RD.Normalize({ list = { { id = "1", slices = slices } } })
      assert.same({ { kind = "macro", id = "account:Heal" }, { kind = "macro", id = "character:a:b" },
        { kind = "macro", id = LONGEST } }, usable[1].slices)
    end)

    it("AddSlice refuses a bad ID and the same ID twice", function()
      local record = { slices = {} }
      assert.is_true(RD.AddSlice(record, "macro", "account:Heal"))
      assert.is_true(RD.AddSlice(record, "macro", "character:Heal"))
      assert.same({ false, "duplicate" }, { RD.AddSlice(record, "macro", "account:Heal") })
      assert.same({ false, "badentry" }, { RD.AddSlice(record, "macro", "Heal") })
    end)
  end)
end)
