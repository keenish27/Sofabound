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

    it("leaves gear out, with no load request for it (spec 031 AC2b)", function()
      Init()
      wow.items[10] = { name = "Potion", icon = 1, spell = true }
      wow.items[11] = { name = "Trinket", icon = 1, spell = true, equipLoc = "INVTYPE_TRINKET" }
      wow.items[12] = { name = "Hearthstone", icon = 1, spell = true, equipLoc = "INVTYPE_NON_EQUIP_IGNORE" }
      wow.items[13] = { name = "Bag", icon = 1, spell = true, equipLoc = "INVTYPE_BAG" }
      wow.items[14] = { name = "Unseen", icon = 1, spell = true, cached = false, equipLoc = "INVTYPE_HEAD" }
      wow.bags[0] = { size = 5, 10, 11, 12, 13, 14 }
      assert.same({ "Bag", "Hearthstone", "Potion" }, Names(Picker.Items({})))
      assert.same({}, wow.itemLoadRequests)
    end)

    -- 032 F2: a key has a hidden use spell ("Opening") but rings refuse it, so the picker leaves it out.
    it("leaves a loaded key in bags out; an on-use potion and an unloaded key's placeholder stay", function()
      Init()
      wow.items[10] = { name = "Potion", icon = 1, spell = true }
      wow.items[11] = { name = "Krol'dok Compound Key", icon = 1, spell = "Opening", classID = 13 }
      wow.items[12] = { name = "Other Key", icon = 1, spell = "Opening", classID = 13, cached = false }
      wow.bags[0] = { size = 3, 10, 11, 12 }
      assert.same({ "Potion", "item:12" }, Names(Picker.Items({})))
      wow.items[12].cached = true -- once loaded it drops out like a no-use item
      assert.same({ "Potion" }, Names(Picker.Items({})))
    end)

    it("lists a key-class item when the class can't be read, and without Rings", function()
      Init()
      wow.items[11] = { name = "Krol'dok Compound Key", icon = 1, spell = "Opening", classID = 13 }
      wow.bags[0] = { size = 1, 11 }
      local real = C_Item.GetItemInfoInstant
      C_Item.GetItemInfoInstant = function() error("boom") end
      assert.same({ "Krol'dok Compound Key" }, Names(Picker.Items({})))
      C_Item.GetItemInfoInstant = real
      ns.Rings = nil
      assert.same({ "Krol'dok Compound Key" }, Names(Picker.Items({})))
    end)
  end)

  describe("Gear (spec 031)", function()
    before_each(function()
      wow.Reset()
      Init()
    end)

    local function Trinket(id, name, extra)
      local item = { name = name, icon = 600 + id, spell = true, equipLoc = "INVTYPE_TRINKET" }
      for k, v in pairs(extra or {}) do item[k] = v end
      wow.items[id] = item
    end

    it("a worn on-use trinket is one item row", function()
      Trinket(20, "Charm", { count = 1 })
      wow.inventory[13] = 20
      local rows = Picker.Gear({})
      assert.equal(1, #rows)
      assert.equal("item", rows[1].kind)
      assert.equal(20, rows[1].id)
      assert.equal("Charm", rows[1].name)
      assert.equal(620, rows[1].icon)
      assert.equal(1, rows[1].count)
      assert.is_false(rows[1].disabled)
    end)

    it("worn passive gear and empty slots aren't listed", function()
      wow.items[21] = { name = "Helm", icon = 1, equipLoc = "INVTYPE_HEAD" }
      wow.inventory[1] = 21
      assert.same({}, Picker.Gear({}))
    end)

    it("lists on-use bag gear, not potions, Hearthstone-like items or on-use bags", function()
      Trinket(20, "Charm")
      wow.items[10] = { name = "Potion", icon = 1, spell = true }
      wow.items[12] = { name = "Hearthstone", icon = 1, spell = true, equipLoc = "INVTYPE_NON_EQUIP_IGNORE" }
      wow.items[13] = { name = "Bag", icon = 1, spell = true, equipLoc = "INVTYPE_BAG" }
      wow.items[14] = { name = "Plain Boots", icon = 1, equipLoc = "INVTYPE_FEET" }
      wow.bags[0] = { size = 5, 20, 10, 12, 13, 14 }
      assert.same({ "Charm" }, Names(Picker.Gear({})))
    end)

    it("one row per ID: worn in two slots plus two stacked in bags counts 4", function()
      Trinket(20, "Band")
      wow.inventory[11], wow.inventory[12] = 20, 20
      wow.bags[0] = { size = 1, 20, stacks = { 2 } }
      local rows = Picker.Gear({})
      assert.equal(1, #rows)
      assert.equal(4, rows[1].count)
    end)

    it("sorts by name; uncached worn and bag items are placeholders sorted last, one request each", function()
      Trinket(20, "Zed")
      Trinket(21, "Alpha")
      Trinket(22, "Unknown worn", { cached = false })
      Trinket(23, "Unknown bag", { cached = false })
      wow.inventory[13], wow.inventory[14] = 20, 22
      wow.bags[0] = { size = 2, 21, 23 }
      local rows = Picker.Gear({})
      assert.same({ "Alpha", "Zed", "item:22", "item:23" }, Names(rows))
      assert.is_true(rows[3].loading)
      assert.is_true(rows[4].loading)
      assert.equal(ns.RingDisplay.QUESTION_MARK, rows[3].icon)
      assert.same({ 23, 22 }, wow.itemLoadRequests)
    end)

    it("an item already in the ring as kind item is disabled; a spell with that number isn't", function()
      Trinket(20, "Charm")
      Trinket(21, "Idol")
      wow.inventory[13], wow.inventory[14] = 20, 21
      local rows = Picker.Gear({ { kind = "item", id = 20 }, { kind = "spell", id = 21 } })
      assert.is_true(rows[1].disabled)
      assert.is_false(rows[2].disabled)
    end)

    it("INVSLOT_* missing or junk falls back to slots 1..19", function()
      Trinket(20, "In nineteen")
      Trinket(21, "In twenty")
      wow.inventory[19], wow.inventory[20] = 20, 21
      local cases = { { nil, nil }, { "1", "19" }, { 19, 1 }, { 1, 99 }, { 0.5, 19 }, { -1, 19 } }
      for _, case in ipairs(cases) do
        _G.INVSLOT_FIRST_EQUIPPED, _G.INVSLOT_LAST_EQUIPPED = case[1], case[2]
        assert.same({ "In nineteen" }, Names(Picker.Gear({})))
      end
      _G.INVSLOT_FIRST_EQUIPPED, _G.INVSLOT_LAST_EQUIPPED = 1, 25
      assert.same({ "In nineteen", "In twenty" }, Names(Picker.Gear({})))
    end)

    it("a missing or raising GetInventoryItemID gives the bag gear only, no error", function()
      Trinket(20, "Charm")
      Trinket(21, "Idol")
      wow.inventory[13] = 20
      wow.bags[0] = { size = 1, 21 }
      _G.GetInventoryItemID = nil
      assert.same({ "Idol" }, Names(Picker.Gear({})))
      _G.GetInventoryItemID = function() error("boom") end
      assert.same({ "Idol" }, Names(Picker.Gear({})))
    end)

    it("a missing GetItemInfoInstant gives no bag gear; worn items are still listed", function()
      Trinket(20, "Charm")
      Trinket(21, "Idol")
      wow.inventory[13] = 20
      wow.bags[0] = { size = 1, 21 }
      _G.C_Item.GetItemInfoInstant = nil
      assert.same({ "Charm" }, Names(Picker.Gear({})))
    end)

    it("a secret equip location counts as not gear", function()
      Trinket(21, "Idol")
      wow.bags[0] = { size = 1, 21 }
      _G.issecretvalue = function(v) return v == "INVTYPE_TRINKET" end
      assert.same({}, Picker.Gear({}))
      assert.same({ "Idol" }, Names(Picker.Items({})))
    end)

    it("Rows('gear') routes to Gear and Gear is the second tab", function()
      Trinket(20, "Charm")
      wow.inventory[13] = 20
      assert.same({ "Charm" }, Names(Picker.Rows("gear", {})))
      assert.same({ "items", "gear", "spells", "professions", "mounts", "pets", "toys", "emotes", "macros" },
        Picker.TABS)
    end)

    it("Note('gear') is always GEAR_NOTE; other tabs but Macros have no note without a filter", function()
      assert.equal("Only gear with a Use: effect is listed. Using gear you aren't wearing equips it.",
        Picker.GEAR_NOTE)
      assert.equal(Picker.GEAR_NOTE, Picker.Note("gear"))
      Trinket(20, "Charm")
      wow.inventory[13] = 20
      assert.equal(Picker.GEAR_NOTE, Picker.Note("gear"))
      for _, tab in ipairs({ "items", "spells", "professions", "mounts", "pets", "emotes" }) do
        assert.is_nil(Picker.Note(tab))
      end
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

  describe("Professions (spec 015 AC2)", function()
    local function SetUp()
      Init()
      wow.spellbook.lines = {
        { name = "General", items = { { spellID = 1, name = "Attack" }, { spellID = 2, name = "Hearthstone" } } },
        { name = "Professions", items = {
          { spellID = 10, name = "Find Minerals" }, { spellID = 11, name = "Smelting" },
          { spellID = 12, name = "Mining Skill", isPassive = true },
          { spellID = 20, name = "Cooking" }, { spellID = 30, name = "First Aid" },
          { spellID = 31, name = "Recipe", itemType = "flyout" },
        } },
      }
      wow.professions = { 7, nil, 9, nil, 8 } -- prof1, none, first aid, none, cooking
      wow.professionInfo[7] = { name = "Mining", numSpells = 3, spellOffset = 2 }
      wow.professionInfo[8] = { name = "Cooking", numSpells = 1, spellOffset = 5 }
      wow.professionInfo[9] = { name = "First Aid", numSpells = 2, spellOffset = 6 }
    end

    it("lists non-passive book spells in profession order then book order, as kind spell", function()
      SetUp()
      local rows = Picker.Professions({})
      assert.same({ "Find Minerals", "Smelting", "First Aid", "Cooking" }, Names(rows))
      assert.equal("spell", rows[1].kind)
      assert.equal(10, rows[1].id)
    end)

    it("reads secondary professions in return order (first aid before cooking)", function()
      SetUp()
      wow.professionInfo[9] = { name = "First Aid", numSpells = 1, spellOffset = 5 }
      wow.professionInfo[8] = { name = "Cooking", numSpells = 1, spellOffset = 6 }
      assert.same({ "Find Minerals", "Smelting", "Cooking", "First Aid" }, Names(Picker.Professions({})))
    end)

    it("lists a spell once and marks one already in the ring as disabled (here and in Spells)", function()
      SetUp()
      wow.professionInfo[8] = { name = "Cooking", numSpells = 1, spellOffset = 2 }
      local slices = { { kind = "spell", id = 10 } }
      local rows = Picker.Professions(slices)
      assert.same({ "Find Minerals", "Smelting", "First Aid" }, Names(rows))
      assert.is_true(rows[1].disabled)
      assert.is_false(rows[2].disabled)
      local found
      for _, row in ipairs(Picker.Spells(slices)) do if row.id == 10 then found = row end end
      assert.is_true(found.disabled)
    end)

    it("gives rank names and is empty, without error, when the APIs are missing", function()
      SetUp()
      wow.spellbook.lines[2].items[1].subName = "Rank 2"
      assert.equal("Find Minerals (Rank 2)", Picker.Professions({})[1].name)
      _G.GetProfessions = nil
      assert.same({}, Picker.Professions({}))
      _G.GetProfessions = function() return 7 end
      _G.GetProfessionInfo = nil
      assert.same({}, Picker.Professions({}))
      _G.GetProfessionInfo = function() error("boom") end
      assert.same({}, Picker.Professions({}))
      _G.GetProfessions = function() error("boom") end
      assert.same({}, Picker.Professions({}))
      _G.C_SpellBook = nil
      assert.same({}, Picker.Professions({}))
    end)

    it("skips a secret profession index", function()
      SetUp()
      local real = _G.issecretvalue
      _G.issecretvalue = function(v) return v == 7 end
      local rows = Picker.Professions({})
      _G.issecretvalue = real
      assert.same({ "First Aid", "Cooking" }, Names(rows))
    end)
  end)

  describe("Mounts (spec 015 AC3)", function()
    it("lists collected, not hidden mounts by name as kind mount", function()
      Init()
      wow.mounts[3] = { name = "Zebra", spellID = 30, icon = 3, isCollected = true }
      wow.mounts[1] = { name = "Horse", spellID = 10, icon = 1, isCollected = true }
      wow.mounts[2] = { name = "Wolf", spellID = 20, icon = 2, isCollected = false }
      wow.mounts[4] = { name = "Alliance Ram", spellID = 40, icon = 4, isCollected = true, shouldHideOnChar = true }
      local rows = Picker.Mounts({ { kind = "mount", id = 3 } })
      assert.same({ "Horse", "Zebra" }, Names(rows))
      assert.equal("mount", rows[1].kind)
      assert.equal(1, rows[1].id)
      assert.equal(1, rows[1].icon)
      assert.is_false(rows[1].disabled)
      assert.is_true(rows[2].disabled)
    end)

    it("shows a placeholder, sorted last, for a collected mount whose name isn't plain", function()
      Init()
      wow.mounts[1] = { name = "Horse", icon = 1, isCollected = true }
      wow.mounts[2] = { name = "SECRET", icon = 2, isCollected = true }
      wow.mounts[3] = { icon = 3, isCollected = true }
      local real = _G.issecretvalue
      _G.issecretvalue = function(v) return v == "SECRET" end
      local rows = Picker.Mounts({})
      _G.issecretvalue = real
      assert.same({ "Horse", "mount:2", "mount:3" }, Names(rows))
      assert.is_true(rows[2].loading)
    end)

    it("gives no row for a mount with no data or an uncollected one with a secret name", function()
      Init()
      wow.mounts[1] = { name = "Horse", icon = 1, isCollected = true }
      wow.mounts[2] = { name = "X", cached = false }
      wow.mounts[3] = { name = "SECRET", icon = 3, isCollected = false }
      local real = _G.issecretvalue
      _G.issecretvalue = function(v) return v == "SECRET" end
      local rows = Picker.Mounts({})
      _G.issecretvalue = real
      assert.same({ "Horse" }, Names(rows))
    end)

    it("is empty, with no error, when C_MountJournal is missing or raises", function()
      Init()
      _G.C_MountJournal = nil
      assert.same({}, Picker.Mounts({}))
      _G.C_MountJournal = { GetMountIDs = function() error("boom") end }
      assert.same({}, Picker.Mounts({}))
    end)
  end)

  describe("Pets (spec 015 AC4)", function()
    it("lists one row per species by species name, not the custom name", function()
      Init()
      wow.petSpecies[5] = { name = "Cat", icon = 50 }
      wow.petSpecies[6] = { name = "Bat", icon = 60 }
      wow.pets = {
        { guid = "BattlePet-0-A", speciesID = 5, customName = "Rex" },
        { guid = "BattlePet-0-B", speciesID = 5 },
        { guid = "BattlePet-0-C", speciesID = 6 },
      }
      local rows = Picker.Pets({ { kind = "pet", id = 6 } })
      assert.same({ "Bat", "Cat" }, Names(rows))
      assert.equal("pet", rows[2].kind)
      assert.equal(5, rows[2].id)
      assert.equal(50, rows[2].icon)
      assert.is_true(rows[1].disabled)
    end)

    it("skips revoked and unsummonable species, but keeps one with a good pet", function()
      Init()
      wow.petSpecies[5] = { name = "Cat", icon = 50 }
      wow.petSpecies[6] = { name = "Bat", icon = 60 }
      wow.petSpecies[7] = { name = "Owl", icon = 70 }
      wow.pets = {
        { guid = "A", speciesID = 5, revoked = true },
        { guid = "B", speciesID = 6, summonable = false },
        { guid = "C", speciesID = 7, summonable = false },
        { guid = "D", speciesID = 7 },
      }
      assert.same({ "Owl" }, Names(Picker.Pets({})))
    end)

    it("skips secret GUIDs and species, and a placeholder stands in for an unnamed species", function()
      Init()
      wow.petSpecies[5] = { name = "Cat", icon = 50 }
      wow.petSpecies[6] = { cached = false }
      wow.pets = {
        { guid = "SECRET", speciesID = 5 }, { guid = "B", speciesID = 6 }, { guid = "C", speciesID = 5 },
      }
      local real = _G.issecretvalue
      _G.issecretvalue = function(v) return v == "SECRET" end
      local rows = Picker.Pets({})
      _G.issecretvalue = real
      assert.same({ "Cat", "pet:6" }, Names(rows))
      assert.is_true(rows[2].loading)
    end)

    it("is empty, with no error, when C_PetJournal is missing", function()
      Init()
      _G.C_PetJournal = nil
      assert.same({}, Picker.Pets({}))
    end)
  end)

  describe("Toys (spec 015 AC5, AC5b)", function()
    local function SetUp()
      Init()
      wow.toys[100] = { name = "Whistle", icon = 1, owned = true }
      wow.toys[101] = { name = "Ball", icon = 2, owned = true }
      wow.toys[102] = { name = "Unowned", icon = 3, owned = false }
      wow.toyFilter = { 100, 101, 102 }
    end

    it("lists only owned toys of the filtered list, by name, with no setter called", function()
      SetUp()
      local rows = Picker.Toys({ { kind = "toy", id = 100 } })
      assert.same({ "Ball", "Whistle" }, Names(rows))
      assert.equal("toy", rows[1].kind)
      assert.equal(101, rows[1].id)
      assert.is_true(rows[2].disabled)
      Picker.Note("toys")
      assert.same({}, wow.collectionWrites)
    end)

    it("falls back to the item name, else a placeholder with a load request", function()
      SetUp()
      wow.toys[100].cached = false
      wow.items[100] = { name = "Whistle Item", icon = 9 }
      wow.toys[101].cached = false
      local rows = Picker.Toys({})
      assert.same({ "Whistle Item", "toy:101" }, Names(rows))
      assert.is_true(rows[2].loading)
      assert.same({ 101 }, wow.itemLoadRequests)
    end)

    it("is empty when the toy APIs are missing", function()
      SetUp()
      _G.C_ToyBox = nil
      assert.same({}, Picker.Toys({}))
      _G.C_ToyBox = { GetNumFilteredToys = function() error("boom") end }
      assert.same({}, Picker.Toys({}))
    end)

    it("Note is set for non-default filters", function()
      SetUp()
      assert.equal("Some toys are hidden by your Toy Box filters (Collections > Toys).", Picker.TOY_FILTER_NOTE)
      wow.toyDefaultFilters = false
      assert.equal(Picker.TOY_FILTER_NOTE, Picker.Note("toys"))
      assert.is_true(Picker.ToyFilterHiding())
    end)

    it("Note is set when fewer owned toys show than are learned", function()
      SetUp()
      local real = _G.C_ToyBox.GetNumLearnedDisplayedToys
      _G.C_ToyBox.GetNumLearnedDisplayedToys = function() return 5 end
      assert.equal(Picker.TOY_FILTER_NOTE, Picker.Note("toys"))
      _G.C_ToyBox.GetNumLearnedDisplayedToys = real
    end)

    it("Note is nil for default filters with everything shown", function()
      SetUp()
      assert.is_nil(Picker.Note("toys"))
    end)

    it("Note is set from the learned count when C_ToyBoxInfo is missing", function()
      SetUp()
      _G.C_ToyBoxInfo = nil
      _G.C_ToyBox.GetNumLearnedDisplayedToys = function() return 5 end
      assert.equal(Picker.TOY_FILTER_NOTE, Picker.Note("toys"))
    end)

    it("Note is nil when no toys are owned, even with non-default filters", function()
      Init()
      wow.toyDefaultFilters = false
      assert.is_nil(Picker.Note("toys"))
    end)

    it("Note is nil when neither check can be made, and for other tabs", function()
      SetUp()
      _G.C_ToyBoxInfo = nil
      _G.C_ToyBox.GetNumLearnedDisplayedToys = nil
      assert.is_nil(Picker.Note("toys"))
      wow.toyDefaultFilters = false
      _G.C_ToyBoxInfo = { IsUsingDefaultFilters = function() return false end }
      for _, tab in ipairs({ "items", "spells", "professions", "mounts", "pets", "nonsense" }) do
        assert.is_nil(Picker.Note(tab))
      end
      assert.is_nil(Picker.Note(nil))
    end)

    it("a secret answer is not compared", function()
      SetUp()
      wow.toyDefaultFilters = false
      local real = _G.issecretvalue
      _G.issecretvalue = function(v) return v == false end
      local hiding = Picker.ToyFilterHiding()
      _G.issecretvalue = real
      assert.is_false(hiding)
    end)
  end)

  describe("Emotes (spec 030)", function()
    local function SetUp(opts)
      Init()
      wow.InstallEmotes(opts)
    end

    it("one row per token of both lists, duplicates dropped, sorted by display name, with the emote icon",
      function()
      SetUp()
      local rows = Picker.Emotes({})
      -- Display names come from the CMD1 globals or the capitalised token: Bow, Charge, Cheer, Dance,
      -- Forthealliance, Wave.
      assert.same({ "Bow", "Charge", "Cheer", "Dance", "Forthealliance", "Wave" }, Names(rows))
      for _, row in ipairs(rows) do
        assert.equal("emote", row.kind)
        assert.equal(3750314, row.icon)
        assert.is_false(row.disabled)
      end
      assert.same({ "BOW", "CHARGE", "CHEER", "DANCE", "FORTHEALLIANCE", "WAVE" },
        (function() local t = {} for i, r in ipairs(rows) do t[i] = r.id end return t end)())
    end)

    it("sorts by the display name, not the token, ignoring case", function()
      SetUp({ emoteList = { "AAA", "BBB" }, speechList = { "CCC" }, tokens = { [1] = "AAA", [2] = "BBB", [3] = "CCC" },
        commands = { [1] = "/zulu", [2] = "/alpha", [3] = "/Mike" }, max = 10 })
      assert.same({ "Alpha", "Mike", "Zulu" }, Names(Picker.Emotes({})))
    end)

    it("a token already in the ring is disabled", function()
      SetUp()
      local rows = Picker.Emotes({ { kind = "emote", id = "DANCE" }, { kind = "item", id = 1 } })
      for _, row in ipairs(rows) do assert.equal(row.id == "DANCE", row.disabled, row.id) end
    end)

    it("gives no rows when neither list is a table, or RingEmotes is missing", function()
      SetUp({ emoteList = "no", speechList = 5 })
      assert.same({}, Picker.Emotes({}))
      SetUp()
      ns.RingEmotes = nil
      assert.same({}, Picker.Emotes({}))
    end)

    it("leaves Blizzard's tables unchanged and Rows routes to it", function()
      SetUp()
      local list, speech = { unpack(_G.EmoteList) }, { unpack(_G.TextEmoteSpeechList) }
      assert.same({ "Bow", "Charge", "Cheer", "Dance", "Forthealliance", "Wave" }, Names(Picker.Rows("emotes", {})))
      assert.same(list, _G.EmoteList)
      assert.same(speech, _G.TextEmoteSpeechList)
    end)

    it("TABS has emotes last but one, before macros", function()
      Init()
      assert.equal("emotes", Picker.TABS[#Picker.TABS - 1])
      assert.equal("macros", Picker.TABS[#Picker.TABS])
    end)
  end)

  describe("Macros (spec 042)", function()
    local function Macro(name, body, icon) return { name = name, icon = icon or 1, body = body or "/say hi" } end

    local function SetUp(account, character)
      Init()
      wow.InstallMacros()
      wow.macros.account, wow.macros.character = account or {}, character or {}
    end

    local function IDs(rows)
      local out = {}
      for i, row in ipairs(rows) do out[i] = row.id end
      return out
    end

    it("lists both lists by name, any case, with the macro's icon and text ID", function()
      SetUp({ Macro("Zap", nil, 11), Macro("mount up", nil, 12) }, { Macro("Alpha", nil, 13) })
      local rows = Picker.Rows("macros", {})
      assert.same({ "Alpha", "mount up", "Zap" }, Names(rows))
      assert.same({ "character:Alpha", "account:mount up", "account:Zap" }, IDs(rows))
      assert.same({ 13, 12, 11 }, { rows[1].icon, rows[2].icon, rows[3].icon })
      for _, row in ipairs(rows) do
        assert.equal("macro", row.kind)
        assert.is_false(row.disabled)
      end
    end)

    it("a name in both lists shows where each comes from, General first", function()
      SetUp({ Macro("Heal") }, { Macro("Heal"), Macro("Heal 2") })
      local rows = Picker.Macros({})
      assert.same({ "Heal (General)", "Heal (Character)", "Heal 2" }, Names(rows))
      assert.same({ "account:Heal", "character:Heal", "character:Heal 2" }, IDs(rows))
    end)

    it("a name twice in one list is one row", function()
      SetUp({ Macro("Heal", "/say 1", 11), Macro("Heal", "/say 2", 12) })
      local rows = Picker.Macros({})
      assert.same({ "Heal" }, Names(rows))
      assert.equal(11, rows[1].icon)
    end)

    it("hides macros that open a ring, whatever their name (AC4)", function()
      SetUp({ Macro("Copy", "/say hi\n/click sofaboundRING2"), Macro("Heal") },
        { Macro("Heal", "/click SofaboundRing1") })
      assert.same({ "Heal" }, Names(Picker.Macros({})))
      wow.macros.account = {}
      assert.same({}, Picker.Macros({}))
    end)

    it("disables only the macro already in the ring", function()
      SetUp({ Macro("Heal") }, { Macro("Heal") })
      local rows = Picker.Macros({ { kind = "macro", id = "character:Heal" }, { kind = "item", id = 1 } })
      assert.same({ false, true }, { rows[1].disabled, rows[2].disabled })
    end)

    it("a macro whose icon can't be read has the question mark", function()
      SetUp({ Macro("Heal") })
      wow.macros.account[1].icon = nil
      assert.equal(ns.RingDisplay.QUESTION_MARK, Picker.Macros({})[1].icon)
    end)

    it("notices an added macro without an event, and gives no rows without the macro API", function()
      SetUp({ Macro("Heal") })
      assert.equal(1, #Picker.Macros({}))
      wow.macros.account[2] = Macro("Zap")
      assert.same({ "Heal", "Zap" }, Names(Picker.Macros({})))
      _G.GetNumMacros = nil
      assert.same({}, Picker.Macros({}))
    end)

    it("always has the note for the Use Slices With setting (AC5)", function()
      Init()
      assert.equal("Macros that open a ring aren't listed. To use a macro, flick the right stick toward it.",
        Picker.Note("macros"))
      ns.db.ringFlick = false
      assert.equal("Macros that open a ring aren't listed. To use macros, set Use Slices With to Flick or Tap.",
        Picker.Note("macros"))
    end)
  end)

  it("TABS lists the nine tabs and Rows dispatches every one", function()
    Init()
    assert.same({ "items", "gear", "spells", "professions", "mounts", "pets", "toys", "emotes", "macros" }, Picker.TABS)
    wow.items[10] = { name = "Potion", icon = 1, spell = true }
    wow.bags[0] = { size = 1, 10 }
    wow.spellbook.lines = { { items = { { spellID = 1, name = "Smite" } } } }
    wow.professions = { 7 }
    wow.professionInfo[7] = { name = "Mining", numSpells = 1, spellOffset = 0 }
    wow.mounts[1] = { name = "Horse", icon = 1, isCollected = true }
    wow.petSpecies[5] = { name = "Cat", icon = 5 }
    wow.pets = { { guid = "A", speciesID = 5 } }
    wow.toys[100] = { name = "Whistle", icon = 1, owned = true }
    wow.toyFilter = { 100 }
    assert.same({ "Potion" }, Names(Picker.Rows("items", {})))
    assert.same({ "Smite" }, Names(Picker.Rows("spells", {})))
    assert.same({ "Smite" }, Names(Picker.Rows("professions", {})))
    assert.same({ "Horse" }, Names(Picker.Rows("mounts", {})))
    assert.same({ "Cat" }, Names(Picker.Rows("pets", {})))
    assert.same({ "Whistle" }, Names(Picker.Rows("toys", {})))
    assert.same({}, Names(Picker.Rows("emotes", {})))
    assert.same({}, Names(Picker.Rows("macros", {})))
    assert.same({ "Potion" }, Names(Picker.Rows("whatever", {})))
    assert.same({}, wow.collectionWrites)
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
