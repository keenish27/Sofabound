-- The picker's row lists (spec 011 T8): usable bag items and active spells.
local wow = require("tests.wow_stubs")

local ns, Picker

local function Init()
  ns = wow.LoadAndInit()
  Picker = ns.RingPicker
end

local function Names(rows)
  local out = {}
  for i, row in ipairs(rows) do out[i] = row.name end
  return out
end

describe("RingPicker (spec 011 T8)", function()
  describe("Items (AC8)", function()
    it("keeps usable items, adds stacks up, marks uncached ones as placeholders sorted last", function()
      Init()
      wow.items[10] = { name = "Potion", icon = 501, spell = "Heal" }
      wow.items[11] = { name = "Rock", icon = 502 }                  -- no use effect
      wow.items[12] = { name = "Aardvark Meat", icon = 503, spell = true }
      wow.items[13] = { name = "Mystery", icon = 504, spell = true, cached = false }
      wow.bags[0] = { size = 4, 10, 11, 13, stacks = { 3 } }
      wow.bags[1] = { size = 2, 10, 12, stacks = { 3 } }
      local rows = Picker.Items({})
      assert.same({ "Aardvark Meat", "Potion", "item:13" }, Names(rows))
      assert.equal(6, rows[2].count)
      assert.equal(501, rows[2].icon)
      assert.is_true(rows[3].loading)
      assert.equal(ns.RingDisplay.QUESTION_MARK, rows[3].icon)
      assert.same({ 13 }, wow.itemLoadRequests)
      assert.is_false(rows[2].disabled)
    end)

    it("fills the placeholder after the item data loads", function()
      Init()
      wow.items[13] = { name = "Mystery", icon = 504, spell = true, cached = false }
      wow.bags[0] = { size = 1, 13 }
      assert.is_true(Picker.Items({})[1].loading)
      wow.items[13].cached = true
      local row = Picker.Items({})[1]
      assert.is_false(row.loading)
      assert.equal("Mystery", row.name)
      assert.equal(504, row.icon)
    end)

    it("an uncached item that turns out to have no use effect drops out", function()
      Init()
      wow.items[13] = { name = "Mystery", icon = 504, cached = false }
      wow.bags[0] = { size = 1, 13 }
      assert.equal(1, #Picker.Items({}))
      wow.items[13].cached = true
      assert.same({}, Picker.Items({}))
    end)

    it("scans bags 0 to NUM_BAG_SLOTS and no further", function()
      Init()
      wow.items[10] = { name = "A", icon = 1, spell = true }
      wow.items[11] = { name = "B", icon = 1, spell = true }
      wow.bags[4] = { size = 1, 10 }
      wow.bags[5] = { size = 1, 11 }
      assert.same({ "A" }, Names(Picker.Items({})))
    end)

    it("disables an item already in the ring (same kind and id)", function()
      Init()
      wow.items[10] = { name = "A", icon = 1, spell = true }
      wow.items[11] = { name = "B", icon = 1, spell = true }
      wow.bags[0] = { size = 2, 10, 11 }
      local rows = Picker.Items({ { kind = "item", id = 10 }, { kind = "spell", id = 11 } })
      assert.is_true(rows[1].disabled)
      assert.is_false(rows[2].disabled)
    end)

    it("an empty list without bags, and no error when C_Container or C_Item is missing", function()
      Init()
      assert.same({}, Picker.Items())
      wow.bags[0] = { size = 1, 10 }
      wow.items[10] = { name = "A", icon = 1, spell = true }
      _G.C_Container = nil
      assert.same({}, Picker.Items({}))
      wow.Reset()
      Init()
      wow.bags[0] = { size = 1, 10 }
      _G.C_Item = nil
      assert.has_no.errors(function() Picker.Items({}) end)
    end)

    it("skips a secret stack count's row data without comparing it", function()
      Init()
      wow.items[10] = { name = "A", icon = 1, spell = true }
      wow.bags[0] = { size = 1, 10 }
      _G.issecretvalue = function(v) return v == 1 end
      local rows = Picker.Items({})
      _G.issecretvalue = nil
      assert.equal(1, #rows)
    end)
  end)

  describe("Spells (AC8)", function()
    before_each(function()
      wow.Reset()
      Init()
      wow.InstallGamepadUI() -- installs Enum
    end)

    local function Book()
      wow.spellbook.lines = {
        { name = "General", items = {
          { spellID = 1, name = "Smite", icon = 11 },
          { spellID = 2, name = "Fortitude", icon = 12, isPassive = true },
          { spellID = 3, name = "Old Spec Spell", icon = 13, isOffSpec = true },
          { spellID = 4, name = "Mount Flyout", icon = 14, itemType = "flyout" },
          { spellID = 5, name = "Future", icon = 15, itemType = "futurespell" },
        } },
        { name = "Hidden", shouldHide = true, items = { { spellID = 6, name = "Hidden Spell", icon = 16 } } },
        { name = "Other Spec", offSpecID = 99, items = { { spellID = 7, name = "Other", icon = 17 } } },
        { name = "Class", items = {
          { spellID = 8, name = "Heal", icon = 18 },
          { spellID = 1, name = "Smite", icon = 11 },
        } },
      }
    end

    it("lists one row per active, non-passive spell, by name", function()
      Book()
      local rows = Picker.Spells({})
      assert.same({ "Heal", "Smite" }, Names(rows))
      assert.equal("spell", rows[1].kind)
      assert.equal(8, rows[1].id)
      assert.equal(18, rows[1].icon)
      assert.is_nil(rows[1].count)
    end)

    it("disables a spell already in the ring", function()
      Book()
      local rows = Picker.Spells({ { kind = "spell", id = 1 } })
      assert.is_false(rows[1].disabled)
      assert.is_true(rows[2].disabled)
    end)

    it("works with the documented values when Enum lacks the names", function()
      Book()
      _G.Enum = {}
      assert.same({ "Heal", "Smite" }, Names(Picker.Spells({})))
    end)

    it("gives an empty list, with no error, when C_SpellBook is missing", function()
      Book()
      _G.C_SpellBook = nil
      assert.same({}, Picker.Spells({}))
    end)

    it("ignores the pet bank (only the player bank is read)", function()
      Book()
      local seen = {}
      local real = _G.C_SpellBook.GetSpellBookItemInfo
      _G.C_SpellBook.GetSpellBookItemInfo = function(slot, bank)
        seen[bank] = true
        return real(slot, bank)
      end
      Picker.Spells({})
      assert.same({ [0] = true }, seen)
    end)
  end)

  describe("spell ranks (spec 014 AC2, AC4)", function()
    before_each(function()
      wow.Reset()
      Init()
      wow.InstallGamepadUI()
    end)

    it("shows the rank and sorts unranked, 1, 2, 3 whatever the book or ID order", function()
      wow.spellbook.lines = { { items = {
        { spellID = 30, name = "Fireball", subName = "Rank 3" },
        { spellID = 10, name = "Fireball", subName = "Rank 10" },
        { spellID = 20, name = "Fireball", subName = "Rank 2" },
        { spellID = 99, name = "Fireball", subName = "" },
        { spellID = 15, name = "Fireball", subName = "Rank 1" },
        { spellID = 5, name = "Frost Nova", subName = "Rank 1" },
        { spellID = 6, name = "Arcane Intellect", subName = "Racial" },
      } } }
      local rows = Picker.Spells({})
      assert.same({ "Arcane Intellect", "Fireball", "Fireball (Rank 1)", "Fireball (Rank 2)",
        "Fireball (Rank 3)", "Fireball (Rank 10)", "Frost Nova (Rank 1)" }, Names(rows))
      assert.equal("Fireball", rows[3].baseName)
      assert.equal(1, rows[3].rank)
    end)

    it("still lists spells the spellbook would hide as low rank", function()
      wow.spellbook.lines = { { items = { { spellID = 1, name = "Smite", subName = "Rank 1", isLowRank = true } } } }
      assert.same({ "Smite (Rank 1)" }, Names(Picker.Spells({})))
    end)

    it("keeps a row with the plain name when subName is secret", function()
      local secret = "Rank 9"
      local real = _G.issecretvalue
      _G.issecretvalue = function(v) return v == secret end
      wow.spellbook.lines = { { items = { { spellID = 1, name = "Smite", subName = secret } } } }
      local rows = Picker.Spells({})
      _G.issecretvalue = real
      assert.same({ "Smite" }, Names(rows))
    end)

    it("an empty subName requests the load once per spell, a filled one doesn't", function()
      wow.spellbook.lines = { { items = {
        { spellID = 1, name = "Smite", subName = "" }, { spellID = 2, name = "Heal", subName = "Rank 1" },
      } } }
      Picker.Spells({})
      Picker.Spells({})
      assert.same({ 1 }, wow.spellLoadRequests)
    end)
  end)

  it("Rows picks the list by tab name", function()
    Init()
    wow.items[10] = { name = "Potion", icon = 1, spell = true }
    wow.bags[0] = { size = 1, 10 }
    wow.spellbook.lines = { { items = { { spellID = 1, name = "Smite" } } } }
    assert.same({ "Potion" }, Names(Picker.Rows("items", {})))
    assert.same({ "Smite" }, Names(Picker.Rows("spells", {})))
    assert.same({ "Potion" }, Names(Picker.Rows("whatever", {})))
  end)
end)
