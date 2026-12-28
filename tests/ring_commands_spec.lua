local wow = require("tests.wow_stubs")

describe("RingCommands", function()
  local RC

  before_each(function()
    RC = wow.LoadAddon().RingCommands
  end)

  describe("Parse", function()
    it("leaves the ID nil when the first word is a subcommand", function()
      local r = RC.Parse("add Hearthstone")
      assert.same({ ok = true, sub = "add", rest = "Hearthstone" }, r)
      assert.is_nil(r.id)
    end)

    it("empty input means open, with no ID", function()
      assert.same({ ok = true, sub = "open", rest = "" }, RC.Parse(""))
      assert.same({ ok = true, sub = "open", rest = "" }, RC.Parse("   "))
    end)

    it("new takes no ID or text", function()
      assert.same({ ok = true, sub = "new", rest = "" }, RC.Parse("new"))
      assert.same({ ok = false, reason = "usage", id = "Food" }, RC.Parse("Food new"))
      assert.equal("usage", RC.Parse("new Food").reason)
    end)

    it("delete, rename and move parse, keeping their rest", function()
      assert.same({ ok = true, id = "1", sub = "rename", rest = "Food" }, RC.Parse("1 rename Food"))
      assert.same({ ok = true, id = "2", sub = "move", rest = "1 3" }, RC.Parse("2 move 1 3"))
      assert.same({ ok = true, id = "Food", sub = "delete", rest = "" }, RC.Parse("Food delete"))
    end)

    it("takes an explicit ID, case-insensitively for the subcommand", function()
      assert.same({ ok = true, id = "1", sub = "add", rest = "bread" }, RC.Parse("1 add bread"))
      assert.same({ ok = true, id = "1", sub = "add", rest = "bread" }, RC.Parse("1 ADD bread"))
      assert.same({ ok = true, id = "Food", sub = "list", rest = "" }, RC.Parse("Food list"))
    end)

    it("keeps the rest's inner spacing and accepts any subcommand case", function()
      assert.equal("Linen   Bandage", RC.Parse("add  Linen   Bandage  ").rest)
      assert.equal("add", RC.Parse("Add x").sub)
    end)

    it("never treats a reserved word as an ID", function()
      local r = RC.Parse("LIST")
      assert.is_true(r.ok)
      assert.is_nil(r.id)
      assert.equal("list", r.sub)
    end)

    it("gives usage for empty input, a lone unknown word and help", function()
      assert.equal("usage", RC.Parse(nil).reason)
      assert.equal("usage", RC.Parse("Food").reason)
      assert.equal("usage", RC.Parse("help").reason)
      assert.equal("usage", RC.Parse("Food help").reason)
      assert.equal("Food", RC.Parse("Food help").id)
    end)

    it("gives badid for invalid IDs", function()
      local r = RC.Parse("Food! list")
      assert.is_false(r.ok)
      assert.equal("badid", r.reason)
      assert.equal("Food!", r.id)
      assert.equal("badid", RC.Parse("Breakfast list").reason)
    end)

    it("gives spaces for an ID followed by a non-subcommand, never joining words", function()
      local r = RC.Parse("Food Yum add bread")
      assert.is_false(r.ok)
      assert.equal("spaces", r.reason)
      assert.equal("Food", r.id)
    end)
  end)

  describe("ParseEntry", function()
    it("reads item links, item:N and bare numbers", function()
      assert.same({ kind = "item", id = 6948 }, RC.ParseEntry("|cffffffff|Hitem:6948::::|h[Hearthstone]|h|r"))
      assert.same({ kind = "item", id = 123 }, RC.ParseEntry("item:123"))
      assert.same({ kind = "item", id = 123 }, RC.ParseEntry(" 123 "))
    end)

    it("reads spell links", function()
      assert.same({ kind = "spell", id = 8936 }, RC.ParseEntry("|cff71d5ff|Hspell:8936|h[Regrowth]|h|r"))
    end)

    it("treats partial numbers and embedded item: text as names", function()
      assert.same({ kind = "name", name = "123abc" }, RC.ParseEntry("123abc"))
      assert.same({ kind = "name", name = "Potion item:5" }, RC.ParseEntry("Potion item:5"))
    end)

    it("falls back to a trimmed name and nil for empty", function()
      assert.same({ kind = "name", name = "Linen Bandage" }, RC.ParseEntry("  Linen Bandage "))
      assert.is_nil(RC.ParseEntry(""))
      assert.is_nil(RC.ParseEntry("   "))
      assert.is_nil(RC.ParseEntry(nil))
    end)
  end)

  describe("ParseEntry keywords (spec 015)", function()
    it("mount: spell link or name, keyword in any case", function()
      assert.same({ kind = "mount", spellID = 23227 }, RC.ParseEntry("mount |cff71d5ff|Hspell:23227|h[Swift]|h|r"))
      assert.same({ kind = "mount", name = "Swift Palomino" }, RC.ParseEntry("MOUNT  Swift Palomino "))
      assert.same({ kind = "mount", name = "Swift Palomino" }, RC.ParseEntry("Mount Swift Palomino"))
    end)

    it("mount: a Mount Journal link gives the spell ID", function()
      assert.same({ kind = "mount", spellID = 23227 },
        RC.ParseEntry("mount |cff71d5ff|Hmount:23227:1234|h[Swift Palomino]|h|r"))
    end)

    it("pet: battlepet link or name", function()
      assert.same({ kind = "pet", id = 40 }, RC.ParseEntry("pet |cff0070dd|Hbattlepet:40:1:3:100:10:10:0|h[Cat]|h|r"))
      assert.same({ kind = "pet", name = "Bombay Cat" }, RC.ParseEntry("pEt Bombay Cat"))
    end)

    it("toy: item link, item:N, a bare ID or a name", function()
      assert.same({ kind = "toy", id = 54452 }, RC.ParseEntry("toy |cff0070dd|Hitem:54452::::|h[Train]|h|r"))
      assert.same({ kind = "toy", id = 5 }, RC.ParseEntry("toy item:5"))
      assert.same({ kind = "toy", id = 5 }, RC.ParseEntry("TOY 5"))
      assert.same({ kind = "toy", name = "Toy Train Set" }, RC.ParseEntry("toy Toy Train Set"))
    end)

    it("the keyword alone is a usage result", function()
      assert.same({ kind = "usage", word = "mount" }, RC.ParseEntry("mount"))
      assert.same({ kind = "usage", word = "pet" }, RC.ParseEntry(" Pet "))
      assert.same({ kind = "usage", word = "toy" }, RC.ParseEntry("TOY"))
    end)

    it("text without a keyword, or a longer first word, is classified as before", function()
      assert.same({ kind = "name", name = "Mountain Dew" }, RC.ParseEntry("Mountain Dew"))
      assert.same({ kind = "name", name = "Petal" }, RC.ParseEntry("Petal"))
      assert.same({ kind = "item", id = 123 }, RC.ParseEntry("123"))
      assert.same({ kind = "spell", id = 8936 }, RC.ParseEntry("|Hspell:8936|h[R]|h"))
    end)

    it("mount, pet and toy are not reserved: they can be ring IDs", function()
      assert.same({ ok = true, id = "mount", sub = "add", rest = "mount Horse" }, RC.Parse("mount add mount Horse"))
      assert.same({ ok = true, id = "pet", sub = "list", rest = "" }, RC.Parse("pet list"))
      assert.same({ ok = true, sub = "add", rest = "toy 5" }, RC.Parse("add toy 5"))
    end)

    it("UsageLines lists the three forms", function()
      local text = table.concat(RC.UsageLines(), "\n")
      for _, form in ipairs({ "add mount <", "add pet <", "add toy <" }) do
        assert.truthy(text:find(form, 1, true), form)
      end
    end)
  end)

  it("UsageLines uses the /sofa ring form", function()
    local lines = RC.UsageLines()
    assert.is_true(#lines > 0)
    assert.truthy(lines[1]:find("/sofa ring", 1, true))
    local text = table.concat(lines, "\n")
    assert.truthy(text:find("remove <slice", 1, true))
    for _, word in ipairs({ "new", "delete", "rename <NewID>", "move <from> <to>", "/sofa rings",
      "first ring" }) do
      assert.truthy(text:find(word, 1, true), word)
    end
    assert.truthy(text:find(wow.LoadAddon().RingData.ID_RULES_TEXT, 1, true))
    assert.truthy(RC.SPACES_NOTE:find("spaces", 1, true))
  end)
end)

-- The `/sofa ring` command (spec 008 T8): wiring, add/remove/list/clear, the macro and refusals.
describe("/sofa ring commands (spec 008 T8)", function()
  local UNKNOWN = function(id) return "No ring named " .. id .. ". /sofa ring list shows your rings." end
  local COMBAT = "Can't change rings in combat."
  local EMPTY = "Ring 1 is empty. Add slices with /sofa rings." -- spec 011: points at the editor
  local ns, loaded

  local function Copy(value)
    if type(value) ~= "table" then return value end
    local copy = {}
    for k, v in pairs(value) do copy[k] = Copy(v) end
    return copy
  end

  local function Init(slices)
    local saved = { SofaboundCharDB = { rings = { list = { { id = "1", slices = slices or {} } } } } }
    ns = wow.LoadAndInit({ savedVariables = saved })
    loaded = SofaboundCharDB.rings.list[1]
    wow.InstallMacros()
    return ns
  end

  local function Run(text)
    local mark = #wow.chat
    SlashCmdList.SOFABOUND("ring " .. text)
    local out = {}
    for i = mark + 1, #wow.chat do out[#out + 1] = wow.chat[i] end
    return table.concat(out, "\n")
  end

  local function Has(text, needle)
    assert.truthy(text:find(needle, 1, true), "expected '" .. needle .. "' in:\n" .. text)
  end

  local function Button() return _G.SofaboundRing1 end

  local function Attrs()
    local b = Button()
    local list = { count = b:GetAttribute("slice-count") }
    for i = 1, 8 do
      list[i] = { b:GetAttribute("slice-" .. i .. "-type"), b:GetAttribute("slice-" .. i .. "-value") }
    end
    return list
  end

  local function Slices() return SofaboundCharDB.rings.list[1].slices end

  before_each(function()
    Init()
    wow.items[111] = { spell = true, name = "Conjured Bread", icon = 1, count = 5 }
    wow.items[222] = { spell = true, name = "Healing Potion", icon = 2, count = 3 }
    wow.items[333] = { spell = true, name = "Hearthstone", icon = 3, count = 1 }
    wow.spells[900] = { name = "Renew", icon = 9, known = true, usable = true }
    wow.spells[901] = { name = "Hearthstone", icon = 10, known = true, usable = true }
    wow.spells[902] = { name = "Smite", icon = 11, known = false, usable = false }
    wow.bags[0] = { size = 16, [3] = 111 }
    wow.bags[2] = { size = 8, [8] = 333 }
  end)

  describe("wiring (AC19)", function()
    it("is a /sofa command listed in /sofa help", function()
      local mark = #wow.chat
      SlashCmdList.SOFABOUND("help")
      local text = table.concat(wow.chat, "\n", mark + 1)
      Has(text, "/sofa ring - ")
    end)

    it("SlashCmdList.SOFABOUND(\"ring list\") runs the ring command", function()
      Has(Run("1 list"), EMPTY)
      assert.same({}, wow.uiErrors)
    end)

    it("ring alone (without an editor), ring help and an unknown subcommand print the usage", function()
      ns.RingEditor = nil -- spec 011: with the editor, ring alone opens it (tested below)
      for _, text in ipairs({ "", "help", "1 help", "Food" }) do
        Has(Run(text), "/sofa ring [id] add")
      end
    end)
  end)

  describe("add (AC9)", function()
    it("adds by item link, item:ID, number, spell link, bag item name and spell name", function()
      Has(Run("add |cffffffff|Hitem:111::::|h[Conjured Bread]|h|r"), "Added Conjured Bread to Ring 1 (slice 1).")
      Has(Run("add item:222"), "Added Healing Potion to Ring 1 (slice 2).")
      wow.items[444] = { spell = true, name = "Linen Bandage", icon = 4, count = 2 }
      Has(Run("add 444"), "(slice 3)")
      Has(Run("add |cff71d5ff|Hspell:900|h[Renew]|h|r"), "Added Renew to Ring 1 (slice 4).")
      wow.items[555] = { spell = true, name = "Flask", icon = 5, count = 1 }
      wow.bags[1] = { size = 4, [2] = 555 }
      Has(Run("add flask"), "Added Flask to Ring 1 (slice 5).")
      wow.spells[903] = { name = "Power Word: Fortitude", icon = 12, known = true, usable = true }
      Has(Run("add power word: fortitude"), "(slice 6)")
      assert.same({
        { kind = "item", id = 111 }, { kind = "item", id = 222 }, { kind = "item", id = 444 },
        { kind = "spell", id = 900 }, { kind = "item", id = 555 }, { kind = "spell", id = 903 },
      }, Slices())
    end)

    it("a bag item wins over a spell with the same name", function()
      Has(Run("add Hearthstone"), "Added Hearthstone")
      assert.same({ { kind = "item", id = 333 } }, Slices())
    end)

    it("a spell found by name is used when no bag item matches", function()
      wow.bags[2] = nil
      Run("add hearthstone")
      assert.same({ { kind = "spell", id = 901 } }, Slices())
    end)

    it("an uncached item by ID requests its data and is added once it loads (032 F1)", function()
      wow.items[666] = { spell = true, name = "Mystery", icon = 6, count = 1, cached = false }
      assert.equal("", Run("add 666"))
      assert.same({}, Slices())
      assert.truthy(table.concat(wow.itemLoadRequests, ","):find("666", 1, true))
      wow.items[666].cached = true
      local mark = #wow.chat
      wow.FireEvent("GET_ITEM_INFO_RECEIVED", 666, true)
      wow.FireEvent("ITEM_DATA_LOAD_RESULT", 666, true)
      assert.equal(mark + 1, #wow.chat) -- one line for the two load events
      Has(wow.chat[#wow.chat], "Added Mystery to Ring 1 (slice 1).")
      assert.same({ { kind = "item", id = 666 } }, Slices())
    end)

    it("every change updates the button attributes", function()
      Run("add 111")
      Run("add |cff71d5ff|Hspell:900|h[Renew]|h|r")
      local attrs = Attrs()
      assert.equal(2, attrs.count)
      assert.same({ "item", "item:111" }, attrs[1])
      assert.same({ "spell", 900 }, attrs[2])
      assert.same({}, attrs[3])
    end)

    local function AssertRefused(command, needle)
      Run("add 111")
      local before = Copy(SofaboundCharDB)
      local attrs = Attrs()
      Has(Run(command), needle)
      assert.same(before, SofaboundCharDB)
      assert.same(attrs, Attrs())
    end

    it("refuses a duplicate", function()
      AssertRefused("add Conjured Bread", "Conjured Bread is already in Ring 1.")
    end)

    it("refuses a 9th entry", function()
      for id = 1001, 1008 do wow.items[id] = { spell = true, name = "Thing" .. id, icon = 1, count = 1 } end
      for id = 1001, 1008 do Run("add " .. id) end
      assert.equal(8, #Slices())
      wow.items[1009] = { spell = true, name = "Ninth", icon = 1, count = 1 }
      local before = Copy(SofaboundCharDB)
      Has(Run("add 1009"), "Ring 1 is full (8 slices). Remove one first.")
      Has(Run("add 1001"), "already in Ring 1") -- a duplicate is reported before full
      assert.same(before, SofaboundCharDB)
      assert.same({}, wow.uiErrors) -- spec 032 AC9: slash refusals stay in chat, nothing red
    end)

    it("refuses an unknown name, suggesting a retry while bag items load", function()
      AssertRefused("add Moonberry Juice", "Nothing called \"Moonberry Juice\" is in your bags or spellbook.")
      wow.items[777] = { spell = true, name = "Moonberry Juice", icon = 7, count = 1, cached = false }
      wow.bags[3] = { size = 4, [1] = 777 }
      local before = Copy(SofaboundCharDB)
      Has(Run("add Moonberry Juice"), "try again in a moment")
      assert.same(before, SofaboundCharDB)
      assert.truthy(table.concat(wow.itemLoadRequests, ","):find("777", 1, true))
      wow.items[777].cached = true
      Has(Run("add Moonberry Juice"), "Added Moonberry Juice")
    end)

    it("doubles | in echoed player text so it can't start an escape sequence", function()
      AssertRefused("add Bad|cffff0000Red", "Nothing called \"Bad||cffff0000Red\"")
    end)

    it("refuses an unknown spell (by link and by name)", function()
      AssertRefused("add |cff71d5ff|Hspell:902|h[Smite]|h|r", "You don't know Smite.")
      AssertRefused("add Smite", "You don't know Smite.")
    end)

    it("refuses an item ID that doesn't exist and empty text", function()
      AssertRefused("add 424242", "No item with ID 424242 exists.")
      AssertRefused("add", "Add what?")
    end)

    it("refuses in combat", function()
      Run("add 111")
      wow.inCombat = true
      local before = Copy(SofaboundCharDB)
      Has(Run("add 222"), COMBAT)
      Has(Run("remove 1"), COMBAT)
      Has(Run("clear"), COMBAT)
      Has(Run("macro"), COMBAT)
      assert.same(before, SofaboundCharDB)
      assert.same({}, wow.blocked)
      assert.same({}, wow.macroCalls)
    end)
  end)

  -- 032 F1 (spec 018 Behavior 1.6): items with no use are refused; an unloaded item waits for its data.
  describe("items with no use (032 F1)", function()
    local LINEN = 2589
    local function Events(id, success)
      local mark = #wow.chat
      wow.FireEvent("GET_ITEM_INFO_RECEIVED", id, success)
      wow.FireEvent("ITEM_DATA_LOAD_RESULT", id, success)
      local out = {}
      for i = mark + 1, #wow.chat do out[#out + 1] = wow.chat[i] end
      return out
    end

    before_each(function()
      wow.items[LINEN] = { name = "Linen Cloth", icon = 7, count = 20 }
      wow.bags[1] = { size = 4, [1] = LINEN }
    end)

    it("refuses a loaded no-use item by ID, link, item:ID and bag name, in chat, ring unchanged", function()
      Run("add 111")
      local before = Copy(SofaboundCharDB)
      local attrs = Attrs()
      for _, text in ipairs({ "add 2589", "add item:2589", "add |cffffffff|Hitem:2589::::|h[Linen Cloth]|h|r",
        "add linen cloth" }) do
        Has(Run(text), "Rings can't hold Linen Cloth.")
      end
      assert.same(before, SofaboundCharDB)
      assert.same(attrs, Attrs())
      assert.same({}, wow.uiErrors) -- slash refusals stay in chat (spec 032 AC9)
    end)

    it("adds an on-use item and an owned toy with no item spell", function()
      Has(Run("add 222"), "Added Healing Potion to Ring 1 (slice 1).")
      wow.toys[LINEN] = { name = "Linen Cloth", icon = 7, owned = true }
      Has(Run("add toy 2589"), "(slice 2)")
      Has(Run("add 2589"), "Added Linen Cloth to Ring 1 (slice 3).") -- an owned toy isn't "no use"
    end)

    it("ring refusals still win over the no-use check (combat)", function()
      wow.inCombat = true
      Has(Run("add 2589"), COMBAT)
      Has(Run("add linen cloth"), COMBAT)
      assert.same({}, Slices())
    end)

    it("ring refusals win over waiting for an unloaded item (nothing pending)", function()
      wow.items[LINEN].cached = false
      wow.inCombat = true
      Has(Run("add 2589"), COMBAT)
      wow.inCombat = false
      wow.items[LINEN].cached = true
      assert.same({}, Events(LINEN, true))
    end)

    it("an unloaded no-use item is refused once it loads, ring unchanged", function()
      wow.items[LINEN].cached = false
      assert.equal("", Run("add 2589"))
      wow.items[LINEN].cached = true
      local out = Events(LINEN, true)
      assert.equal(1, #out)
      Has(out[1], "Rings can't hold Linen Cloth.")
      assert.same({}, Slices())
    end)

    it("a load event for a different item does nothing", function()
      wow.items[666] = { spell = true, name = "Mystery", icon = 6, count = 1, cached = false }
      Run("add 666")
      assert.same({}, Events(LINEN, true))
      assert.same({}, Slices())
      wow.items[666].cached = true
      assert.equal(1, #Events(666, true))
      assert.same({ { kind = "item", id = 666 } }, Slices())
    end)

    it("a failed load prints the unknown-item text and adds nothing", function()
      wow.items[666] = { spell = true, name = "Mystery", icon = 6, count = 1, cached = false }
      Run("add 666")
      local out = Events(666, false)
      assert.equal(1, #out)
      Has(out[1], "No item with ID 666 exists.")
      assert.same({}, Slices())
    end)

    it("the ring deleted while waiting gives the normal refusal", function()
      wow.items[666] = { spell = true, name = "Mystery", icon = 6, count = 1, cached = false }
      Run("add 666")
      assert.is_true((ns.Rings.Delete("1")))
      wow.items[666].cached = true
      local out = Events(666, true)
      assert.equal(1, #out)
      Has(out[1], "That ring no longer exists.")
    end)

    it("combat when the item loads gives the combat refusal", function()
      wow.items[666] = { spell = true, name = "Mystery", icon = 6, count = 1, cached = false }
      Run("add 666")
      wow.inCombat = true
      wow.items[666].cached = true
      local out = Events(666, true)
      assert.equal(1, #out)
      Has(out[1], COMBAT)
      assert.same({}, Slices())
    end)

    it("the same command twice while waiting gives one result line", function()
      wow.items[666] = { spell = true, name = "Mystery", icon = 6, count = 1, cached = false }
      assert.equal("", Run("add 666"))
      assert.equal("", Run("add item:666"))
      wow.items[666].cached = true
      local out = Events(666, true)
      assert.equal(1, #out)
      Has(out[1], "Added Mystery")
      assert.same({ { kind = "item", id = 666 } }, Slices())
    end)

    -- 032 F1 round 2 (Do 3a): C_Timer polls finish a waiting add even if no load event ever fires.
    describe("polls while waiting (Do 3a)", function()
      local function Advance(seconds)
        local mark = #wow.chat
        wow.AdvanceTime(seconds)
        local out = {}
        for i = mark + 1, #wow.chat do out[#out + 1] = wow.chat[i] end
        return out
      end

      before_each(function()
        wow.items[666] = { spell = true, name = "Mystery", icon = 6, count = 1, cached = false }
      end)

      it("a poll that sees the name adds an on-use item with no event, then the polls stop", function()
        assert.equal("", Run("add 666"))
        assert.same({}, Advance(1)) -- still unloaded: nothing yet
        assert.same({}, Slices())
        wow.items[666].cached = true
        local out = Advance(1)
        assert.equal(1, #out)
        Has(out[1], "Added Mystery to Ring 1 (slice 1).")
        assert.same({ { kind = "item", id = 666 } }, Slices())
        assert.equal(0, #wow.timers) -- nothing left queued
        assert.same({}, Advance(20))
        assert.same({}, Events(666, true)) -- a late event finds nothing
      end)

      it("a poll that sees the name refuses a no-use item", function()
        wow.items[LINEN].cached = false
        assert.equal("", Run("add 2589"))
        wow.items[LINEN].cached = true
        local out = Advance(1)
        assert.equal(1, #out)
        Has(out[1], "Rings can't hold Linen Cloth.")
        assert.same({}, Slices())
        assert.equal(0, #wow.timers)
      end)

      it("event first, then polls: one line, and the queued poll ends the chain", function()
        Run("add 666")
        wow.items[666].cached = true
        assert.equal(1, #Events(666, true))
        assert.same({}, Advance(15))
        assert.same({ { kind = "item", id = 666 } }, Slices())
        assert.equal(0, #wow.timers)
      end)

      it("poll first, then the events: one line", function()
        Run("add 666")
        wow.items[666].cached = true
        assert.equal(1, #Advance(1))
        assert.same({}, Events(666, true))
        assert.same({ { kind = "item", id = 666 } }, Slices())
      end)

      it("polls running out with the item still unloaded add it unchecked, with its message", function()
        assert.equal("", Run("add 666"))
        local seconds = ns.RingCommandHandler.ITEM_POLL_SECONDS * ns.RingCommandHandler.ITEM_POLL_COUNT
        assert.is_true(seconds >= 5 and seconds <= 15) -- about 10 s
        assert.same({}, Advance(seconds - ns.RingCommandHandler.ITEM_POLL_SECONDS))
        assert.same({}, Slices())
        local out = Advance(ns.RingCommandHandler.ITEM_POLL_SECONDS)
        assert.equal(1, #out)
        Has(out[1], "Added item:666 to Ring 1 (slice 1).")
        assert.same({ { kind = "item", id = 666 } }, Slices())
        assert.equal(0, #wow.timers)
      end)

      it("an unloaded no-use item is added when the polls run out (it can't be checked)", function()
        wow.items[LINEN].cached = false
        Run("add 2589")
        local out = Advance(ns.RingCommandHandler.ITEM_POLL_SECONDS * ns.RingCommandHandler.ITEM_POLL_COUNT)
        assert.equal(1, #out)
        Has(out[1], "Added item:2589")
        assert.same({ { kind = "item", id = LINEN } }, Slices())
      end)

      it("one poll chain for several waiting adds, each finished once", function()
        wow.items[777] = { spell = true, name = "Riddle", icon = 8, count = 1, cached = false }
        Run("add 666")
        Run("add 666")
        assert.equal(1, #wow.timers)
        wow.AdvanceTime(0.5)
        Run("add 777")
        assert.equal(1, #wow.timers)
        wow.items[777].cached = true
        local out = Advance(0.5)
        assert.equal(1, #out)
        Has(out[1], "Added Riddle")
        out = Advance(30)
        assert.equal(1, #out)
        Has(out[1], "Added item:666")
        assert.equal(2, #Slices())
        assert.equal(0, #wow.timers)
      end)

      it("ring refusals at the poll still print (ring deleted)", function()
        Run("add 666")
        assert.is_true((ns.Rings.Delete("1")))
        wow.items[666].cached = true
        local out = Advance(1)
        assert.equal(1, #out)
        Has(out[1], "That ring no longer exists.")
      end)

      it("without C_Timer, nothing is polled and the events still finish the add", function()
        _G.C_Timer = nil
        assert.equal("", Run("add 666"))
        assert.equal(0, #wow.timers)
        wow.items[666].cached = true
        local out = Events(666, true)
        assert.equal(1, #out)
        Has(out[1], "Added Mystery")
        assert.same({ { kind = "item", id = 666 } }, Slices())
      end)
    end)

    it("no-use item slices already saved load and stay", function()
      Init({ { kind = "item", id = 111 }, { kind = "item", id = LINEN } })
      wow.items[LINEN] = { name = "Linen Cloth", icon = 7, count = 20 }
      wow.items[222] = { spell = true, name = "Healing Potion", icon = 2, count = 3 }
      assert.same({ { kind = "item", id = 111 }, { kind = "item", id = LINEN } }, Slices())
      Has(Run("1 list"), "  2. Linen Cloth (item)")
      assert.same({ "item", "item:" .. LINEN }, Attrs()[2])
      Has(Run("add 222"), "(slice 3)")
      assert.equal(LINEN, Slices()[2].id)
    end)
  end)

  -- 032 F2 (C1, K1): a key has a hidden use spell ("Opening") but is refused like a no-use item.
  describe("keys (032 F2)", function()
    local KEY = 267089
    local function Events(id, success)
      local mark = #wow.chat
      wow.FireEvent("GET_ITEM_INFO_RECEIVED", id, success)
      wow.FireEvent("ITEM_DATA_LOAD_RESULT", id, success)
      local out = {}
      for i = mark + 1, #wow.chat do out[#out + 1] = wow.chat[i] end
      return out
    end

    before_each(function()
      wow.items[KEY] = { name = "Krol'dok Compound Key", icon = 7, count = 1, spell = "Opening", classID = 13 }
      wow.bags[1] = { size = 4, [1] = KEY }
    end)

    it("refuses a loaded key by ID, link, item:ID and bag name, in chat, ring unchanged", function()
      Run("add 111")
      local before = Copy(SofaboundCharDB)
      local attrs = Attrs()
      for _, text in ipairs({ "add 267089", "add item:267089",
        "add |cffffffff|Hitem:267089::::|h[Krol'dok Compound Key]|h|r", "add krol'dok compound key" }) do
        Has(Run(text), "Rings can't hold Krol'dok Compound Key.")
      end
      assert.same(before, SofaboundCharDB)
      assert.same(attrs, Attrs())
      assert.same({}, wow.uiErrors)
    end)

    it("an unloaded key by ID waits silently, then is refused once it loads (event)", function()
      wow.items[KEY].cached = false
      assert.equal("", Run("add 267089"))
      wow.items[KEY].cached = true
      local out = Events(KEY, true)
      assert.equal(1, #out)
      Has(out[1], "Rings can't hold Krol'dok Compound Key.")
      assert.same({}, Slices())
    end)

    it("an unloaded key by ID is refused by a poll once it loads", function()
      wow.items[KEY].cached = false
      assert.equal("", Run("add 267089"))
      wow.items[KEY].cached = true
      local mark = #wow.chat
      wow.AdvanceTime(ns.RingCommandHandler.ITEM_POLL_SECONDS)
      assert.equal(mark + 1, #wow.chat)
      Has(wow.chat[mark + 1], "Rings can't hold Krol'dok Compound Key.")
      assert.same({}, Slices())
    end)

    it("an on-use class 0 item is still added", function()
      wow.items[KEY].classID = 0
      Has(Run("add 267089"), "Added Krol'dok Compound Key to Ring 1 (slice 1).")
    end)
  end)

  describe("remove, clear and list (AC9, AC16)", function()
    before_each(function()
      Run("add 111")
      Run("add 222")
      Run("add |cff71d5ff|Hspell:900|h[Renew]|h|r")
    end)

    it("remove 2 moves the later slices up and rebuilds the button", function()
      Has(Run("remove 2"), "Removed Healing Potion from Ring 1.")
      assert.same({ { kind = "item", id = 111 }, { kind = "spell", id = 900 } }, Slices())
      local attrs = Attrs()
      assert.equal(2, attrs.count)
      assert.same({ "spell", 900 }, attrs[2])
      assert.same({}, attrs[3])
    end)

    it("remove x, remove 9, remove 0 and remove with nothing are refused", function()
      local before = Copy(SofaboundCharDB)
      for _, text in ipairs({ "remove x", "remove 9", "remove 0", "remove", "remove 1.5", "remove -1" }) do
        Has(Run(text), "Ring 1 has no such slice. Pick 1 to 3")
      end
      assert.same(before, SofaboundCharDB)
    end)

    it("clear empties the ring and its button", function()
      Has(Run("clear"), "Ring 1 is now empty.")
      assert.same({}, Slices())
      assert.equal(0, Attrs().count)
      assert.same({}, Attrs()[1])
      Has(Run("remove 1"), EMPTY)
      assert.same({}, wow.uiErrors)
    end)

    it("list prints each slice's number, name and kind, in and out of combat", function()
      local text = Run("1 list")
      Has(text, "Ring 1:")
      Has(text, "  1. Conjured Bread (item)")
      Has(text, "  2. Healing Potion (item)")
      Has(text, "  3. Renew (spell)")
      wow.inCombat = true
      assert.equal(text, Run("1 list"))
      assert.same({}, wow.blocked)
    end)

    it("list shows an emote slice by its display name and kind (spec 030)", function()
      wow.InstallEmotes()
      ns.RingEmotes.ResetCache()
      Slices()[#Slices() + 1] = { kind = "emote", id = "DANCE" }
      Has(Run("1 list"), "  4. Dance (emote)")
      ns.RingEmotes.ResetCache()
    end)

    it("list on an empty ring prints the empty message (AC16)", function()
      Run("clear")
      assert.equal(ns.NAME_COLORED .. ": " .. EMPTY, Run("1 list"))
    end)

    it("list shows item:<id> for an uncached item", function()
      wow.items[111].cached = false
      Has(Run("1 list"), "  1. item:111 (item)")
    end)

    it("edits are saved in place in the loaded record (AC10)", function()
      Run("remove 1")
      assert.equal(loaded, SofaboundCharDB.rings.list[1])
      assert.equal(loaded, ns.Rings.Get("1").record)
      assert.same({ { kind = "item", id = 222 }, { kind = "spell", id = 900 } }, loaded.slices)
    end)

    it("editing while the ring is open closes it and rebuilds", function()
      wow.SetStick(2, 0, 0)
      wow.RunClickCommand("SofaboundRing1")
      assert.is_true(ns.Rings.Get("1"):IsOpen())
      Run("add 333")
      assert.is_false(ns.Rings.Get("1"):IsOpen())
      assert.equal(4, Attrs().count)
      assert.same({ "item", "item:333" }, Attrs()[4])
    end)

    it("a rebuild SetSlices refuses is marked for PLAYER_REGEN_ENABLED", function()
      local ring = ns.Rings.Get("1")
      local original = ring.SetSlices
      ring.SetSlices = function() return false end
      Run("add 333")
      assert.equal(3, Attrs().count)
      ring.SetSlices = original
      wow.FireEvent("PLAYER_REGEN_ENABLED")
      assert.equal(4, Attrs().count)
    end)
  end)

  describe("ring IDs (AC23)", function()
    it("ring add, ring 1 add and ring 1 ADD all change ring 1", function()
      Run("add 111")
      Run("1 add 222")
      Run("1 ADD |cff71d5ff|Hspell:900|h[Renew]|h|r")
      assert.equal(3, #Slices())
      assert.equal(3, Attrs().count)
    end)

    it("refusals print the right message and save nothing", function()
      Run("add 111")
      local before = Copy(SofaboundCharDB)
      Has(Run("Food list"), UNKNOWN("Food"))
      Has(Run("food add 123"), UNKNOWN("food"))
      Has(Run("FOOD macro"), UNKNOWN("FOOD"))
      local rules = ns.RingData.ID_RULES_TEXT
      Has(Run("Food! list"), rules)
      Has(Run("Breakfast list"), rules)
      Has(Run("Caf\195\169 list"), rules)
      local spaces = Run("Food Yum add bread")
      Has(spaces, "/sofa ring [id] add")
      Has(spaces, ns.RingCommands.SPACES_NOTE)
      assert.same(before, SofaboundCharDB)
      assert.same({}, wow.macroCalls)
    end)

    it("a Food ring that isn't saved is still refused, with nothing saved", function()
      local before = Copy(SofaboundCharDB)
      Has(Run("Food list"), UNKNOWN("Food"))
      Has(Run("food add 222"), UNKNOWN("food"))
      assert.same(before, SofaboundCharDB)
    end)

    it("a saved Food ring is created at load and its commands work (spec 011 T4)", function()
      local saved = { SofaboundCharDB = { rings = { list = {
        { id = "1", slices = {} }, { id = "Food", slices = { { kind = "item", id = 111 } } },
      } } } }
      ns = wow.LoadAndInit({ savedVariables = saved })
      wow.items[111] = { spell = true, name = "Conjured Bread", icon = 1, count = 5 }
      wow.items[222] = { spell = true, name = "Healing Potion", icon = 2, count = 3 }
      Has(Run("Food list"), "  1. Conjured Bread (item)")
      Has(Run("food add 222"), "Added Healing Potion to Ring Food (slice 2).")
      assert.same({ { kind = "item", id = 111 }, { kind = "item", id = 222 } },
        SofaboundCharDB.rings.list[2].slices)
      assert.equal(2, _G.SofaboundRingFood:GetAttribute("slice-count"))
    end)
  end)

  describe("macro (AC1, made a character macro by spec 009 AC1-AC3)", function()
    local BODY = "/click SofaboundRing1"
    local OLD = "An older account macro named SB Ring 1 also exists. It still works, but you can delete it in /macro."
    local FULL = "All character macro slots are full. Delete one and try again."

    local function Count(text, needle)
      local n, from = 0, 1
      while true do
        local at = text:find(needle, from, true)
        if not at then return n end
        n, from = n + 1, at + 1
      end
    end

    local function NoAccountWrites()
      for _, call in ipairs(wow.macroCalls) do
        assert.is_false((call.kind == "edit" or call.kind == "delete") and call.index <= 120,
          "account macro written: " .. call.kind .. " " .. tostring(call.index))
      end
    end

    -- Spec 011 T10: `/sofa ring macro` = Rings.EnsureMacro + PickupMacro + the cursor line; the editor's
    -- Place uses EnsureMacro too. Its own results, with nothing printed and nothing on the cursor:
    describe("Rings.EnsureMacro (spec 011 T10)", function()
      it("creates the macro and returns its index, printing nothing, cursor untouched", function()
        local mark = #wow.chat
        local index, message, note = ns.Rings.EnsureMacro(ns.Rings.Get("1"))
        assert.equal(121, index)
        assert.is_nil(message)
        assert.is_nil(note)
        assert.equal(mark, #wow.chat)
        assert.is_nil(wow.cursor)
        assert.equal(BODY, wow.macros.character[1].body)
      end)

      it("slots full: nil and the full text", function()
        wow.FillCharacterMacros(30)
        local index, message = ns.Rings.EnsureMacro(ns.Rings.Get("1"))
        assert.is_nil(index)
        assert.equal(FULL, message)
      end)

      it("an old account macro: the note, and the account macro untouched", function()
        wow.macros.account[1] = { name = "SB Ring 1", icon = 1, body = "", perCharacter = false }
        local index, _, note = ns.Rings.EnsureMacro(ns.Rings.Get("1"))
        assert.equal(121, index)
        assert.equal(OLD, note)
        NoAccountWrites()
      end)

      it("in combat: nil and the combat text, no macro call", function()
        wow.inCombat = true
        local index, message = ns.Rings.EnsureMacro(ns.Rings.Get("1"))
        assert.is_nil(index)
        assert.equal(COMBAT, message)
        assert.same({}, wow.macroCalls)
      end)

      it("without the macro API: nil and the no-macros text", function()
        _G.CreateMacro = nil
        local index, message = ns.Rings.EnsureMacro(ns.Rings.Get("1"))
        assert.is_nil(index)
        assert.equal(ns.Rings.NO_MACROS_TEXT, message)
      end)
    end)

    it("creates a character macro SB Ring 1 that clicks the ring button and picks it up", function()
      local text = Run("macro")
      Has(text, "The SB Ring 1 macro is on your cursor. Drop it on an action bar slot.")
      assert.is_nil(text:find("older account macro", 1, true))
      assert.same({ { kind = "create", name = "SB Ring 1", icon = 134400, body = BODY } }, wow.macroCalls)
      assert.same({}, wow.macros.account)
      assert.equal(1, #wow.macros.character)
      local macro = wow.macros.character[1]
      assert.equal("SB Ring 1", macro.name)
      assert.equal(BODY, macro.body)
      assert.equal(134400, macro.icon)
      assert.is_true(macro.perCharacter)
      assert.equal(134400, loaded.macroIcon)
      assert.same({ kind = "macro", index = 121, name = "SB Ring 1" }, wow.cursor)
    end)

    it("creates it with slice 1's item icon", function()
      wow.items[111].icon = 5001
      Run("add 111")
      assert.same({}, wow.macroCalls) -- no macro yet: the add writes nothing
      Run("macro")
      assert.same({ { kind = "create", name = "SB Ring 1", icon = 5001, body = BODY } }, wow.macroCalls)
      assert.equal(5001, wow.macros.character[1].icon)
      assert.equal(5001, loaded.macroIcon)
    end)

    it("the macro body works: running it opens the ring, for A to use, and running it again closes it", function()
      Run("add 111")
      Run("macro")
      wow.SetStick(2, 0, 1)
      assert.is_true(ns.Ring.SetPressEnabled(true))
      local click = wow.macros.character[1].body:match("^/click (.+)$")
      wow.RunClickCommand(click)
      assert.is_true(ns.Rings.Get("1"):IsOpen())
      wow.PressKey("PAD1")
      assert.equal("item:111", wow.secureActions[1].value)
      wow.RunClickCommand(click)
      assert.is_true(ns.Rings.Get("1"):IsOpen())
      wow.RunClickCommand(click)
      assert.is_false(ns.Rings.Get("1"):IsOpen())
      assert.equal(1, #wow.secureActions)
    end)

    it("a second run reuses the macro and leaves a current body alone", function()
      Run("macro")
      wow.cursor = nil
      Run("macro")
      assert.equal(1, #wow.macros.character)
      assert.equal(1, #wow.macroCalls)
      assert.same({ kind = "macro", index = 121, name = "SB Ring 1" }, wow.cursor)
    end)

    it("rewrites a stale body and picks up the macro at its new index", function()
      wow.macros.character[1] = { name = "Aaa", icon = 1, body = "", perCharacter = true }
      wow.macros.character[2] = { name = "SB Ring 1", icon = 5, body = "/click Old", perCharacter = true }
      Run("macro")
      assert.equal(2, #wow.macros.character)
      assert.equal(BODY, wow.macros.character[2].body)
      assert.equal(5, wow.macros.character[2].icon)
      assert.same({ { kind = "edit", index = 122, body = BODY } }, wow.macroCalls)
      assert.same({ kind = "macro", index = 122, name = "SB Ring 1" }, wow.cursor)
    end)

    it("leaves an account SB Ring 1 alone, creates the character macro and mentions it once (AC2)", function()
      wow.macros.account[1] = { name = "SB Ring 1", icon = 7, body = "/click Old", perCharacter = false }
      local text = Run("macro")
      assert.equal(1, #wow.macros.character)
      assert.same({ { kind = "create", name = "SB Ring 1", icon = 134400, body = BODY } }, wow.macroCalls)
      assert.same({ name = "SB Ring 1", icon = 7, body = "/click Old", perCharacter = false }, wow.macros.account[1])
      assert.same({ kind = "macro", index = 121, name = "SB Ring 1" }, wow.cursor)
      assert.equal(1, Count(text, OLD))
      -- The outcome line comes first (decision 9).
      assert.truthy(text:find("on your cursor", 1, true) < text:find(OLD, 1, true))
      -- Rerun with both: GetMacroIndexByName answers with the account macro first, the scan finds
      -- the character one, so nothing is created or written.
      assert.equal(1, GetMacroIndexByName("SB Ring 1"))
      wow.macroCalls = {}
      text = Run("macro")
      assert.same({}, wow.macroCalls)
      assert.equal(1, #wow.macros.character)
      assert.equal(121, wow.cursor.index)
      assert.equal(1, Count(text, OLD))
      NoAccountWrites()
    end)

    it("ring edits never touch the account macro (AC2)", function()
      wow.items[111].icon = 5001
      wow.macros.account[1] = { name = "SB Ring 1", icon = 134400, body = BODY, perCharacter = false }
      Run("add 111")
      Run("remove 1")
      Run("clear")
      assert.same({}, wow.macroCalls)
      Run("macro")
      Run("add 111")
      NoAccountWrites()
      assert.same({ name = "SB Ring 1", icon = 134400, body = BODY, perCharacter = false }, wow.macros.account[1])
    end)

    it("with every character slot full it prints why and creates nothing (AC3)", function()
      wow.FillCharacterMacros(30)
      local text = Run("macro")
      Has(text, FULL)
      assert.equal(30, #wow.macros.character)
      assert.same({}, wow.macroCalls)
      assert.is_nil(wow.cursor)
      assert.is_nil(loaded.macroIcon)
    end)

    it("a full account list doesn't stop the character macro", function()
      wow.FillAccountMacros(120)
      Run("macro")
      assert.equal(1, #wow.macros.character)
      assert.equal(121, wow.cursor.index)
    end)

    it("slots full, with an old account macro: the full line, then the old-macro line", function()
      wow.macros.account[1] = { name = "SB Ring 1", icon = 7, body = BODY, perCharacter = false }
      wow.FillCharacterMacros(30)
      local text = Run("macro")
      assert.equal(1, Count(text, OLD))
      assert.truthy(text:find(FULL, 1, true) < text:find(OLD, 1, true))
    end)

    it("with every character slot full it still reuses an existing macro", function()
      wow.FillCharacterMacros(29)
      _G.CreateMacro("SB Ring 1", 134400, BODY, true)
      wow.macroCalls = {}
      Run("macro")
      assert.equal("SB Ring 1", wow.cursor.name)
      assert.same({}, wow.macroCalls)
    end)

    it("falls back to 120 and 30 when Constants is missing", function()
      _G.Constants = nil
      wow.FillCharacterMacros(30)
      Has(Run("macro"), FULL)
      wow.macros.character = {}
      Run("macro")
      assert.equal(121, wow.cursor.index)
    end)

    it("a CreateMacro that raises prints a failure, no error", function()
      _G.CreateMacro = function() error("boom") end
      local text
      assert.has_no.errors(function() text = Run("macro") end)
      Has(text, "Couldn't create the macro.")
      assert.is_nil(wow.cursor)
      assert.is_nil(loaded.macroIcon)
    end)

    it("a CreateMacro that returns no index prints a failure and saves no icon", function()
      _G.CreateMacro = function() end
      Has(Run("macro"), "Couldn't create the macro.")
      assert.is_nil(wow.cursor)
      assert.is_nil(loaded.macroIcon)
    end)

    it("works without GetMacroInfo (always rewrites the body)", function()
      Run("macro")
      _G.GetMacroInfo = nil
      Run("macro")
      assert.equal(2, #wow.macroCalls)
      assert.same({ kind = "edit", index = 121, body = BODY }, wow.macroCalls[2])
    end)

    it("prints the unavailable message when a required macro API is missing", function()
      local missing = { { "CreateMacro" }, { "EditMacro" }, { "GetNumMacros" }, { "PickupMacro" },
        { "GetMacroIndexByName", "GetMacroInfo" } }
      for _, names in ipairs(missing) do
        wow.InstallMacros()
        for _, name in ipairs(names) do _G[name] = nil end
        local text = Run("macro")
        Has(text, "Macros aren't available on this client.")
        assert.same({}, wow.macros.character)
      end
    end)

    describe("without GetMacroIndexByName (not in the export)", function()
      before_each(function() _G.GetMacroIndexByName = nil end)

      it("creates the character macro", function()
        Has(Run("macro"), "Drop it on an action bar slot")
        assert.equal(1, #wow.macros.character)
        assert.equal(BODY, wow.macros.character[1].body)
        assert.same({ kind = "macro", index = 121, name = "SB Ring 1" }, wow.cursor)
      end)

      it("finds and reuses an existing character macro, rewriting a stale body", function()
        wow.macros.character[1] = { name = "Aaa", icon = 1, body = "", perCharacter = true }
        wow.macros.character[2] = { name = "SB Ring 1", icon = 5, body = "/click Old", perCharacter = true }
        Run("macro")
        assert.equal(2, #wow.macros.character)
        assert.equal(BODY, wow.macros.character[2].body)
        assert.same({ kind = "macro", index = 122, name = "SB Ring 1" }, wow.cursor)
        Run("macro")
        assert.equal(1, #wow.macroCalls) -- the second run found a current body: no edit
      end)

      it("ignores a same-name account macro, mentioning it", function()
        wow.macros.account[1] = { name = "SB Ring 1", icon = 1, body = BODY, perCharacter = false }
        Has(Run("macro"), OLD)
        assert.equal(1, #wow.macros.character)
        assert.equal(121, wow.cursor.index)
        NoAccountWrites()
      end)

      it("still reuses the macro when every character slot is full", function()
        wow.FillCharacterMacros(29)
        _G.CreateMacro("SB Ring 1", 134400, BODY, true)
        wow.macroCalls = {}
        Run("macro")
        assert.equal("SB Ring 1", wow.cursor.name)
        assert.same({}, wow.macroCalls)
      end)
    end)

    it("works with GetMacroIndexByName but no GetMacroInfo", function()
      _G.GetMacroInfo = nil
      Run("macro")
      assert.equal(1, #wow.macros.character)
      assert.equal("SB Ring 1", wow.cursor.name)
    end)

    it("without GetMacroInfo, an account-first GetMacroIndexByName means no character macro is found", function()
      _G.GetMacroInfo = nil
      wow.macros.account[1] = { name = "SB Ring 1", icon = 1, body = BODY, perCharacter = false }
      Run("macro")
      assert.equal(1, #wow.macros.character)
      NoAccountWrites()
    end)

    it("is refused in combat", function()
      wow.inCombat = true
      Has(Run("macro"), COMBAT)
      assert.same({}, wow.macros.character)
      assert.same({}, wow.macroCalls)
      assert.same({}, wow.blocked)
    end)
  end)

  describe("macro icon (spec 009 AC4-AC8)", function()
    local BODY = "/click SofaboundRing1"
    local PATH = "Interface\\Icons\\INV_Misc_QuestionMark"

    before_each(function()
      wow.items[111].icon = 5001
      wow.items[222].icon = 5002
    end)

    local function Macro() return wow.macros.character[1] end

    local function Place(icon, body)
      wow.macros.character[1] = { name = "SB Ring 1", icon = icon, body = body or BODY, perCharacter = true }
    end

    local function Lines(text)
      local n = 0
      for _ in (text .. "\n"):gmatch("[^\n]*\n") do n = n + 1 end
      return n
    end

    local function IconEdits()
      local list = {}
      for _, call in ipairs(wow.macroCalls) do
        if call.kind == "edit" and call.icon ~= nil then list[#list + 1] = call end
      end
      return list
    end

    describe("rerunning macro on an existing character macro (AC4)", function()
      before_each(function() Run("add 111") end)

      it("a question-mark icon (file ID or path, any case) gets slice 1's icon", function()
        for _, icon in ipairs({ 134400, PATH, PATH:lower() }) do
          Place(icon)
          wow.macroCalls = {}
          Run("macro")
          assert.equal(5001, Macro().icon)
          assert.equal(5001, loaded.macroIcon)
          assert.same({ { kind = "edit", index = 121, icon = 5001 } }, wow.macroCalls)
          loaded.macroIcon = nil
        end
      end)

      it("the icon Sofabound last set gets slice 1's icon", function()
        loaded.macroIcon = 4000
        Place(4000)
        Run("macro")
        assert.equal(5001, Macro().icon)
        assert.equal(5001, loaded.macroIcon)
      end)

      it("the player's icon stays; a stale body is still fixed with EditMacro(index, nil, nil, body)", function()
        loaded.macroIcon = 4000
        Place(999, "/click Old")
        Run("macro")
        assert.equal(999, Macro().icon)
        assert.equal(BODY, Macro().body)
        assert.equal(4000, loaded.macroIcon)
        assert.same({ { kind = "edit", index = 121, body = BODY } }, wow.macroCalls)
      end)

      it("a stale body and a Sofabound icon are fixed by one EditMacro", function()
        Place(134400, "/click Old")
        Run("macro")
        assert.same({ { kind = "edit", index = 121, icon = 5001, body = BODY } }, wow.macroCalls)
        assert.equal(5001, Macro().icon)
        assert.equal(BODY, Macro().body)
      end)

      it("nothing differs: no macro call", function()
        loaded.macroIcon = 5001
        Place(5001)
        Run("macro")
        assert.same({}, wow.macroCalls)
        assert.equal(121, wow.cursor.index)
      end)

      it("an icon a number vs. a string of the same digits isn't the saved one", function()
        loaded.macroIcon = 4000
        Place("4000")
        Run("macro")
        assert.equal("4000", Macro().icon)
        assert.same({}, wow.macroCalls)
      end)
    end)

    it("follows slice 1 through add, remove and clear with no extra chat line (AC5)", function()
      Run("macro")
      assert.equal(134400, Macro().icon)
      wow.macroCalls = {}

      local text = Run("add 111")
      assert.equal(1, Lines(text))
      Has(text, "Added Conjured Bread to Ring 1 (slice 1).")
      assert.equal(5001, Macro().icon)
      assert.equal(5001, loaded.macroIcon)
      assert.same({ { kind = "edit", index = 121, icon = 5001 } }, wow.macroCalls)

      wow.macroCalls = {}
      text = Run("add 222")
      assert.equal(1, Lines(text))
      Has(text, "Added Healing Potion to Ring 1 (slice 2).")
      assert.same({}, wow.macroCalls)

      text = Run("remove 1")
      assert.equal(1, Lines(text))
      Has(text, "Removed Conjured Bread from Ring 1.")
      assert.equal(5002, Macro().icon)
      assert.equal(5002, loaded.macroIcon)

      text = Run("clear")
      assert.equal(1, Lines(text))
      Has(text, "Ring 1 is now empty.")
      assert.equal(134400, Macro().icon)
      assert.equal(134400, loaded.macroIcon)
    end)

    it("removing the last slice puts the question mark back", function()
      Run("add 111")
      Run("macro")
      Run("remove 1")
      assert.equal(134400, Macro().icon)
    end)

    it("refused edits never touch the macro", function()
      Run("macro")
      wow.macroCalls = {}
      Run("add 111")
      wow.macroCalls = {}
      Macro().icon = 134400 -- so any sync would write
      Run("add 111")        -- duplicate
      Run("add 999999")     -- no such item
      Run("remove 9")
      Run("Food add 222")   -- not ring 1
      assert.same({}, wow.macroCalls)
    end)

    describe("the player's icon (AC6)", function()
      it("add, remove, clear and macro never change it", function()
        Run("macro")
        Macro().icon = 999
        wow.macroCalls = {}
        Run("add 111")
        Run("add 222")
        Run("remove 1")
        Run("macro")
        Run("clear")
        Run("macro")
        assert.equal(999, Macro().icon)
        assert.same({}, IconEdits())
        assert.equal(134400, loaded.macroIcon)
      end)

      for _, icon in ipairs({ 134400, PATH }) do
        it("setting it back to the question mark (" .. tostring(icon) .. ") hands it back", function()
          Run("macro")
          Macro().icon = 999
          Run("add 111")
          assert.equal(999, Macro().icon)
          Macro().icon = icon
          Run("add 222")
          assert.equal(5001, Macro().icon)
          assert.equal(5001, loaded.macroIcon)
        end)
      end
    end)

    describe("a spell in slice 1 (AC7)", function()
      before_each(function() wow.spells[900].icon = 7009 end)

      it("uses C_Spell.GetSpellTexture at macro", function()
        Run("add Renew")
        Run("macro")
        assert.equal(7009, Macro().icon)
        assert.equal(7009, loaded.macroIcon)
      end)

      it("uses C_Spell.GetSpellTexture after add", function()
        Run("macro")
        Run("add Renew")
        assert.equal(7009, Macro().icon)
        assert.equal(7009, loaded.macroIcon)
      end)
    end)

    describe("edge cases (AC8)", function()
      it("no character macro: edits make no macro calls and print only their own line", function()
        for _, text in ipairs({ Run("add 111"), Run("add 222"), Run("remove 1"), Run("clear") }) do
          assert.equal(1, Lines(text))
        end
        assert.same({}, wow.macroCalls)
      end)

      it("macro APIs missing: edits still work, no error", function()
        Run("macro")
        for _, name in ipairs({ "CreateMacro", "EditMacro", "GetNumMacros", "PickupMacro",
          "GetMacroIndexByName", "GetMacroInfo", "C_Macro", "Constants" }) do
          _G[name] = nil
        end
        assert.has_no.errors(function()
          Has(Run("add 111"), "Added Conjured Bread")
          Has(Run("remove 1"), "Removed Conjured Bread")
          Has(Run("clear"), "is now empty")
        end)
        Run("add 111")
        assert.same({ { kind = "item", id = 111 } }, Slices())
        assert.same({ "item", "item:111" }, Attrs()[1])
        assert.equal(134400, Macro().icon)
      end)

      for _, case in ipairs({ { "nil", function() _G.C_Macro = nil end },
        { "{}", function() _G.C_Macro = {} end } }) do
        it("C_Macro = " .. case[1] .. ": GetMacroInfo's icon decides", function()
          Run("macro")
          case[2]()
          Macro().icon = 999
          Run("add 111")
          assert.equal(999, Macro().icon)
          Macro().icon = 134400
          Run("remove 1")
          Run("add 222")
          assert.equal(5002, Macro().icon)
        end)
      end

      it("C_Macro.GetSelectedMacroIcon wins over GetMacroInfo's icon", function()
        Run("macro")
        C_Macro.GetSelectedMacroIcon = function() return 999 end
        Run("add 111")
        assert.equal(134400, Macro().icon)
        assert.same({}, IconEdits())
      end)

      it("an icon that can't be read (raises, secret, or no way to read it) is the player's", function()
        Run("macro")
        C_Macro.GetSelectedMacroIcon = function() error("boom") end
        Run("add 111")
        assert.same({}, IconEdits())
        Run("clear")
        C_Macro.GetSelectedMacroIcon = function() return 134400 end
        _G.issecretvalue = function(v) return v == 134400 end
        Run("add 111")
        assert.same({}, IconEdits())
        Run("clear")
        _G.issecretvalue = function() return false end
        _G.C_Macro, _G.GetMacroInfo = nil, nil
        Run("add 111")
        assert.same({}, IconEdits())
        assert.equal(134400, Macro().icon)
      end)

      it("a raising EditMacro during add: icon kept, slice saved, button updated, Added printed", function()
        Run("macro")
        _G.EditMacro = function() error("boom") end
        local text
        assert.has_no.errors(function() text = Run("add 111") end)
        Has(text, "Added Conjured Bread to Ring 1 (slice 1).")
        assert.equal(1, Lines(text))
        assert.equal(134400, loaded.macroIcon)
        assert.same({ { kind = "item", id = 111 } }, Slices())
        assert.equal(1, Attrs().count)
        assert.same({ "item", "item:111" }, Attrs()[1])
      end)

      it("an EditMacro returning nil leaves macroIcon unchanged", function()
        Run("macro")
        _G.EditMacro = function() end
        Run("add 111")
        assert.equal(134400, loaded.macroIcon)
      end)

      it("an icon lookup giving nil or a secret means the question mark", function()
        wow.items[111].icon = nil
        Run("add 111")
        Run("macro")
        assert.equal(134400, Macro().icon)
        wow.Reset()
        Init()
        wow.items[111] = { spell = true, name = "Conjured Bread", icon = 5001, count = 5 }
        _G.issecretvalue = function(v) return v == 5001 end
        Run("add 111")
        Run("macro")
        assert.equal(134400, Macro().icon)
        assert.equal(134400, loaded.macroIcon)
      end)
    end)
  end)

  describe("several rings (spec 011 T6)", function()
    local function InitRings(ids, extra)
      local list = {}
      for i, id in ipairs(ids) do list[i] = { id = id, slices = (extra and extra[id]) or {} } end
      ns = wow.LoadAndInit({ savedVariables = { SofaboundCharDB = { rings = { list = list } } } })
      wow.InstallMacros()
      wow.items[111] = { spell = true, name = "Conjured Bread", icon = 1, count = 5 }
      wow.items[222] = { spell = true, name = "Healing Potion", icon = 2, count = 3 }
      wow.items[333] = { spell = true, name = "Linen Bandage", icon = 3, count = 3 }
    end

    local function Saved() return SofaboundCharDB.rings.list end

    it("ring alone calls the editor's Open; without an editor it prints the usage", function()
      InitRings({ "1" })
      local real = ns.RingEditor
      ns.RingEditor = nil
      Has(Run(""), "/sofa ring [id] add")
      assert.is_table(real) -- the real editor is loaded (spec 011 T7)
      local opened = 0
      ns.RingEditor = { Open = function() opened = opened + 1 end }
      assert.equal("", Run(""))
      assert.equal(1, opened)
      ns.RingEditor = nil
    end)

    it("ring help and an unknown subcommand print the usage", function()
      InitRings({ "1" })
      Has(Run("help"), "/sofa ring [id] add")
      Has(Run("1 help"), "/sofa ring [id] add")
      Has(Run("1 frobnicate"), "/sofa ring [id] add")
    end)

    it("only the usage's first line has the prefix (spec 045 AC11)", function()
      InitRings({ "1" })
      for _, case in ipairs({ { "help" }, { "Food Yum add bread", ns.RingCommands.SPACES_NOTE } }) do
        local lines, note = {}, case[2]
        for line in Run(case[1]):gmatch("[^\n]+") do lines[#lines + 1] = line end
        assert.equal(#ns.RingCommands.UsageLines() + (note and 1 or 0), #lines)
        for i, line in ipairs(lines) do
          local plain = line:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")
          if i == 1 then
            assert.equal("Sofabound: /sofa ring - Open the ring editor", plain)
          elseif line == note then
            assert.equal(#lines, i)
          elseif plain:find("^%[id%] ") then
            assert.is_nil(plain:find("Sofabound", 1, true))
          else
            assert.is_truthy(plain:find("^/sofa .- %- %u%l+"), plain)
          end
        end
      end
    end)

    it("without an ID, edits use the first ring in list order", function()
      InitRings({ "Food", "1" })
      Has(Run("add 111"), "Added Conjured Bread to Ring Food (slice 1).")
      assert.equal(1, #Saved()[1].slices)
      assert.equal(0, #Saved()[2].slices)
      Has(Run("1 add 222"), "Added Healing Potion to Ring 1 (slice 1).")
    end)

    it("with no rings, ID-less commands print the no-rings text and save nothing", function()
      InitRings({})
      for _, text in ipairs({ "add 111", "remove 1", "clear", "macro", "delete", "rename Food", "move 1 2", "list" }) do
        Has(Run(text), ns.RingCommandHandler.NO_RINGS_TEXT)
      end
      assert.same({}, Saved())
      assert.same({}, wow.macroCalls)
    end)

    it("an unknown ID prints the unknown-ring text (escaped) and saves nothing", function()
      InitRings({ "1" })
      Run("1 add 111")
      for _, text in ipairs({ "Food list", "Food add 123", "Food delete", "Food rename X", "Food move 1 2" }) do
        local before = Copy(SofaboundCharDB)
        Has(Run(text), UNKNOWN("Food"))
        assert.same(before, SofaboundCharDB)
      end
      assert.equal("", ns.RingCommandHandler.UNKNOWN_RING_TEXT("a"):gsub("[^|]", ""))
      assert.truthy(ns.RingCommandHandler.UNKNOWN_RING_TEXT("a|b"):find("a||b", 1, true))
    end)

    it("list without an ID shows every ring with its slice count, in combat too", function()
      InitRings({ "1", "Food", "B" }, { ["1"] = { { kind = "item", id = 111 } },
        Food = { { kind = "item", id = 111 }, { kind = "item", id = 222 } } })
      local text = Run("list")
      Has(text, "Ring 1: 1 slice")
      Has(text, "Ring Food: 2 slices")
      Has(text, "Ring B: 0 slices")
      assert.truthy(text:find("Ring 1", 1, true) < text:find("Ring Food", 1, true))
      wow.inCombat = true
      Has(Run("list"), "Ring Food: 2 slices")
      Has(Run("Food list"), "  2. Healing Potion (item)")
    end)

    it("list with an ID shows that ring's slices", function()
      InitRings({ "1", "Food" }, { Food = { { kind = "item", id = 222 } } })
      Has(Run("food list"), "  1. Healing Potion (item)")
    end)

    it("new creates 1, 2, ... and refuses the 9th", function()
      InitRings({})
      Has(Run("new"), "Created Ring 1.")
      Has(Run("new"), "Created Ring 2.")
      assert.equal("1", Saved()[1].id)
      assert.equal("2", Saved()[2].id)
      assert.is_table(_G.SofaboundRing2)
      for _ = 3, 8 do Run("new") end
      assert.equal(8, #Saved())
      local before = Copy(SofaboundCharDB)
      Has(Run("new"), ns.Rings.MAX_RINGS_TEXT)
      assert.same(before, SofaboundCharDB)
    end)

    it("new with an ID or text prints the usage", function()
      InitRings({ "1" })
      Has(Run("Food new"), "/sofa ring [id] add")
      Has(Run("new Food"), "/sofa ring [id] add")
      assert.equal(1, #Saved())
    end)

    it("new is refused in combat", function()
      InitRings({})
      wow.inCombat = true
      Has(Run("new"), COMBAT)
      assert.same({}, Saved())
    end)

    it("move shifts slices and rebuilds the attributes", function()
      InitRings({ "1" }, { ["1"] = { { kind = "item", id = 111 }, { kind = "item", id = 222 },
        { kind = "item", id = 333 } } })
      Has(Run("1 move 1 3"), "Moved Conjured Bread to slot 3 of Ring 1.")
      assert.same({ 222, 333, 111 }, { Saved()[1].slices[1].id, Saved()[1].slices[2].id, Saved()[1].slices[3].id })
      assert.equal("item:222", _G.SofaboundRing1:GetAttribute("slice-1-value"))
      assert.equal("item:111", _G.SofaboundRing1:GetAttribute("slice-3-value"))
    end)

    it("move with bad slots is refused with the range named and nothing changed", function()
      InitRings({ "1" }, { ["1"] = { { kind = "item", id = 111 }, { kind = "item", id = 222 },
        { kind = "item", id = 333 } } })
      for _, text in ipairs({ "1 move 0 3", "1 move 1 9", "1 move a b", "1 move 1", "1 move", "1 move 1 2 3" }) do
        local before = Copy(SofaboundCharDB)
        Has(Run(text), "Pick 1 to 3")
        assert.same(before, SofaboundCharDB)
      end
    end)

    it("move on an empty ring prints the empty text", function()
      InitRings({ "1" })
      Has(Run("1 move 1 2"), EMPTY)
      assert.same({}, wow.uiErrors)
    end)

    it("delete drives Rings.Delete and prints its message", function()
      InitRings({ "Food", "1" })
      Run("Food macro")
      local text = Run("Food delete")
      Has(text, "Deleted Ring Food")
      assert.equal(1, #Saved())
      assert.equal("1", Saved()[1].id)
      Has(Run("Food list"), UNKNOWN("Food"))
    end)

    it("rename drives Rings.Rename and prints its message", function()
      InitRings({ "1" }, { ["1"] = { { kind = "item", id = 111 } } })
      Has(Run("1 rename Food"), "Renamed Ring 1 to Ring Food.")
      assert.equal("Food", Saved()[1].id)
      Has(Run("food list"), "  1. Conjured Bread (item)")
    end)

    it("rename without a NewID prints the rename usage line", function()
      InitRings({ "1" })
      Has(Run("1 rename"), ns.RingCommands.RENAME_USAGE)
      assert.equal("1", Saved()[1].id)
    end)

    it("rename refuses a taken ring ID and a bad ID, saving nothing", function()
      InitRings({ "1", "Food" })
      local before = Copy(SofaboundCharDB)
      Has(Run("1 rename FOOD"), ns.Rings.RING_EXISTS_TEXT("FOOD"))
      Has(Run("1 rename Bad!"), ns.RingData.ID_RULES_TEXT)
      Has(Run("1 rename A B"), ns.RingData.ID_RULES_TEXT)
      assert.same(before, SofaboundCharDB)
    end)

    it("rename refuses when the macro name is taken, with T5's exact line and no change", function()
      InitRings({ "1" })
      CreateMacro("SB Ring Food", 1, "/say hi", true)
      local before = Copy(SofaboundCharDB)
      local calls = #wow.macroCalls
      local text = Run("1 rename Food")
      Has(text, ns.Rings.RENAME_MACRO_TAKEN_TEXT("Food"))
      Has(text, "You already have a macro named SB Ring Food. Delete or rename it in /macro, then try again.")
      assert.same(before, SofaboundCharDB)
      assert.equal(calls, #wow.macroCalls)
    end)

    it("a ring past the first 8 prints the hidden-ring text for every edit, list still works", function()
      local ids = { "1", "2", "3", "4", "5", "6", "7", "8", "R9" }
      InitRings(ids, { R9 = { { kind = "item", id = 111 } } })
      local text = ns.RingCommandHandler.HIDDEN_RING_TEXT("R9")
      Has(text, "Ring R9 isn't shown (only the first 8 rings are). Delete a ring to show it.")
      for _, cmd in ipairs({ "add 222", "remove 1", "clear", "macro", "delete", "rename X", "move 1 2" }) do
        local before = Copy(SofaboundCharDB)
        local out = Run("R9 " .. cmd)
        Has(out, text)
        assert.is_nil(out:find(ns.Rings.UNAVAILABLE_TEXT, 1, true))
        assert.same(before, SofaboundCharDB)
      end
      Has(Run("R9 list"), "  1. Conjured Bread (item)")
    end)

    it("every edit is refused in combat with nothing saved", function()
      InitRings({ "1", "Food" }, { ["1"] = { { kind = "item", id = 111 }, { kind = "item", id = 222 } } })
      wow.inCombat = true
      for _, cmd in ipairs({ "1 add 333", "1 remove 1", "1 clear", "1 macro", "1 delete", "1 rename X",
        "1 move 1 2", "add 333", "new" }) do
        local before = Copy(SofaboundCharDB)
        Has(Run(cmd), COMBAT)
        assert.same(before, SofaboundCharDB)
      end
      assert.same({}, wow.macroCalls)
    end)

    it("help text for /sofa help is plural", function()
      InitRings({ "1" })
      local mark = #wow.chat
      SlashCmdList.SOFABOUND("help")
      Has(table.concat(wow.chat, "\n", mark + 1), "Manage your rings from chat (see /sofa ring help)")
    end)
  end)

  describe("rings unavailable on this client", function()
    it("edits print the unavailable message; list still shows the saved ring", function()
      local slices = { { kind = "item", id = 111 } }
      local saved = { SofaboundCharDB = { rings = { list = { { id = "1", slices = slices } } } } }
      ns = wow.LoadAndInit({ savedVariables = saved, beforeLoad = function() _G.SecureHandlerWrapScript = nil end })
      wow.items[111] = { spell = true, name = "Conjured Bread", icon = 1, count = 5 }
      local before = Copy(SofaboundCharDB)
      Has(Run("add 222"), ns.Rings.UNAVAILABLE_TEXT)
      Has(Run("list"), "Ring 1: 1 slice")
      Has(Run("1 list"), "  1. Conjured Bread (item)")
      Has(Run("Food list"), UNKNOWN("Food"))
      assert.same(before, SofaboundCharDB)
    end)
  end)
end)
