-- RingPlaceSession: presses, holding, Unbind and Cancel (spec 033 T1: AC7 d-h). The first part uses a
-- table as the bar, the second the real RingBarActions on the client stubs.
local wow = require("tests.wow_stubs")

describe("RingPlaceSession (spec 033 T1)", function()
  local ns

  before_each(function() ns = wow.LoadAndInit() end)

  describe("with fake bar calls", function()
    local bar, ops, ring, session, gone, stuck, refuse

    local function Thing(name, ringID) return { kind = "spell", arg = 1, name = name, ringID = ringID } end

    local function Names()
      local out = {}
      for slot, thing in pairs(bar) do out[slot] = thing.name end
      return out
    end

    before_each(function()
      bar, gone, stuck, refuse = {}, {}, {}, {}
      ring = Thing("SB Ring Food", "Food")
      ops = {
        ThingAt = function(slot) return bar[slot] end,
        TakeOff = function(slot)
          if refuse[slot] then return nil, "can't move" end
          local thing = bar[slot]
          bar[slot] = nil
          return thing
        end,
        -- gone[name]: can't be picked up. stuck[name]: can't be placed. A number counts down.
        PutOn = function(thing, slot)
          if gone[thing.name] then return false, "gone", "failed text" end
          local left = stuck[thing.name]
          if left then
            stuck[thing.name] = left ~= true and left > 1 and left - 1 or left == true or nil
            return false, "failed", "failed text"
          end
          bar[slot] = thing
          return true
        end,
        Empty = function(slot) bar[slot] = nil return true end,
        UnbindRefusal = function(thing) return thing.locked and "can't unbind" or nil end,
      }
      session = ns.RingPlaceSession.New(ops, ring)
    end)

    it("empty slot: the ring is placed and placing is over", function()
      assert.is_nil(session:Held())
      assert.is_false(session:IsOver())
      assert.equal("placedRing", session:Press(1))
      assert.same({ [1] = "SB Ring Food" }, Names())
      assert.is_true(session:IsOver())
      assert.equal("refused", session:Press(2))
      assert.same({ [1] = "SB Ring Food" }, Names())
    end)

    it("a chain of three holds each old action in turn, then ends on an empty slot", function()
      bar = { [1] = Thing("A"), [2] = Thing("B"), [3] = Thing("C") }
      for slot, name in ipairs({ "A", "B", "C" }) do
        assert.equal("holding", session:Press(slot))
        local held, from = session:Held()
        assert.equal(name, held.name)
        assert.equal(slot, from)
      end
      assert.equal("placedAction", session:Press(4))
      assert.same({ "SB Ring Food", "A", "B", "C" }, Names())
      assert.is_true(session:IsOver())
    end)

    it("Cancel after a chain puts the bar back, also when a slot changed twice; a second does nothing", function()
      bar = { [1] = Thing("A"), [2] = Thing("B"), [3] = Thing("C") }
      for _, slot in ipairs({ 1, 2, 1, 3, 2 }) do assert.equal("holding", session:Press(slot)) end
      assert.same({}, session:Undo())
      assert.same({ "A", "B", "C" }, Names())
      assert.is_true(session:IsOver())
      assert.is_nil(session:Held())
      bar[1] = Thing("later")
      assert.same({}, session:Undo())
      assert.equal("later", bar[1].name)
    end)

    it("Cancel empties a slot that was empty", function()
      session:Press(1)
      assert.same({}, session:Undo())
      assert.same({}, Names())
    end)

    it("Cancel with nothing pressed changes nothing", function()
      bar = { [1] = Thing("A") }
      assert.same({}, session:Undo())
      assert.same({ "A" }, Names())
    end)

    it("this ring's slot: picked up, then moved, unbound or cancelled", function()
      bar = { [1] = Thing("SB Ring Food", "Food") }
      assert.equal("pickedUpRing", session:Press(1))
      assert.same({}, Names())
      assert.equal("placedRing", session:Press(2))
      assert.same({ [2] = "SB Ring Food" }, Names())

      session = ns.RingPlaceSession.New(ops, ring)
      assert.equal("pickedUpRing", session:Press(2))
      local thing, from = session:Unbind()
      assert.equal("Food", thing.ringID)
      assert.equal(2, from)
      assert.same({}, Names())

      bar = { [1] = Thing("SB Ring Food", "Food") }
      session = ns.RingPlaceSession.New(ops, ring)
      session:Press(1)
      assert.same({}, session:Undo())
      assert.same({ "SB Ring Food" }, Names())
    end)

    it("another ring's slot is replaced like any action", function()
      bar = { [1] = Thing("SB Ring 2", "2") }
      assert.equal("holding", session:Press(1))
      assert.equal("placedAction", session:Press(2))
      assert.same({ "SB Ring Food", "SB Ring 2" }, Names())
    end)

    it("a held ring pressed onto another copy of it loses neither", function()
      bar = { [1] = Thing("SB Ring Food", "Food"), [2] = Thing("SB Ring Food", "Food") }
      session:Press(1)
      assert.equal("holding", session:Press(2))
      assert.same({ [2] = "SB Ring Food" }, Names())
      assert.equal("Food", session:Held().ringID)
      assert.equal("placedRing", session:Press(3))
    end)

    it("an action that can't be taken off is refused and nothing changes", function()
      bar, refuse[1], refuse[2] = { [1] = Thing("Mount"), [2] = Thing("SB Ring Food", "Food") }, true, true
      assert.same({ "refused", "can't move" }, { session:Press(1) })
      assert.same({ "refused", "can't move" }, { session:Press(2) })
      assert.is_nil(session:Held())
      assert.is_false(session:IsOver())
      assert.same({}, session:Undo())
      assert.same({ "Mount", "SB Ring Food" }, Names())
    end)

    it("a failed placement puts the old action back and keeps what's held", function()
      bar = { [1] = Thing("A"), [2] = Thing("B") }
      session:Press(1)
      stuck.A = 1
      assert.same({ "refused", "failed text" }, { session:Press(2) })
      assert.same({ "SB Ring Food", "B" }, Names())
      assert.equal("A", session:Held().name)
      stuck.A = 1
      assert.same({ "refused", "failed text" }, { session:Press(3) })
      assert.equal("A", session:Held().name)
      assert.equal("holding", session:Press(2))
      assert.same({}, session:Undo())
      assert.same({ "A", "B" }, Names())
    end)

    it("names the old action when neither goes on, and Cancel tries it again", function()
      bar = { [1] = Thing("A") }
      stuck["SB Ring Food"], stuck.A = 1, 1
      assert.same({ "refused", "Couldn't put A back on your action bar." }, { session:Press(1) })
      assert.same({}, Names())
      assert.is_false(session:IsOver())
      assert.same({}, session:Undo())
      assert.same({ "A" }, Names())
    end)

    it("a held action that's gone: named, the slot unchanged, and placing is over", function()
      for _, slot in ipairs({ 2, 3 }) do -- occupied, then empty
        bar = { [1] = Thing("A"), [2] = Thing("B") }
        gone = {}
        session = ns.RingPlaceSession.New(ops, ring)
        session:Press(1)
        gone.A = true
        assert.same({ "refused", "Couldn't put A back on your action bar." }, { session:Press(slot) })
        assert.same({ "SB Ring Food", "B" }, Names())
        assert.is_true(session:IsOver())
        assert.is_nil(session:Held())
        assert.same({}, session:Undo()) -- it counts as unbound: the ring stays
        assert.same({ "SB Ring Food", "B" }, Names())
      end
    end)

    it("names both when the old action can't go back either", function()
      bar = { [1] = Thing("A"), [2] = Thing("B") }
      session:Press(1)
      gone.A, stuck.B = true, true
      assert.same({ "refused", "Couldn't put A, B back on your action bar." }, { session:Press(2) })
      assert.is_true(session:IsOver())
    end)

    it("a ring whose macro is gone isn't unbound: Cancel still restores the bar", function()
      bar = { [1] = Thing("A") }
      gone["SB Ring Food"] = true
      assert.same({ "refused", "failed text" }, { session:Press(1) })
      assert.same({ "refused", "failed text" }, { session:Press(2) })
      assert.is_false(session:IsOver())
      assert.same({ "A" }, Names())
      bar, gone = { [1] = Thing("SB Ring Food", "Food") }, {}
      session:Press(1)
      gone["SB Ring Food"] = true
      assert.same({ "refused", "failed text" }, { session:Press(2) })
      assert.is_false(session:IsOver())
      assert.same({ "Ring Food" }, session:Undo())
    end)

    it("another ring that's lost while held is named by its ID", function()
      bar = { [1] = Thing("SB Ring Two", "Two") }
      assert.equal("holding", session:Press(1))
      gone["SB Ring Two"] = true
      assert.same({ "refused", "Couldn't put Ring Two back on your action bar." }, { session:Press(2) })
      assert.is_true(session:IsOver())
    end)

    it("Cancel names every action that can't go back, once each", function()
      bar = { [1] = Thing("A"), [2] = Thing("B"), [3] = Thing("C") }
      for _, slot in ipairs({ 1, 2, 3, 1 }) do session:Press(slot) end
      gone.A, gone.C, gone["SB Ring Food"] = true, true, true
      local names = session:Undo()
      table.sort(names)
      assert.same({ "A", "C" }, names) -- the ring wasn't on the bar before
      assert.equal("B", bar[2].name)
    end)

    it("Unbind drops the held action; Cancel afterwards doesn't bring it back", function()
      assert.is_nil(session:Unbind()) -- nothing held
      assert.is_false(session:IsOver())
      bar = { [1] = Thing("A") }
      session:Press(1)
      local thing, from = session:Unbind()
      assert.equal("A", thing.name)
      assert.equal(1, from)
      assert.is_true(session:IsOver())
      assert.is_nil(session:Unbind())
      assert.same({}, session:Undo())
      assert.same({ "SB Ring Food" }, Names())
    end)

    it("a refused Unbind keeps it held, and it can still be cancelled or placed", function()
      for _, finish in ipairs({ "Cancel", "Press" }) do
        bar = { [1] = Thing("A") }
        bar[1].locked = true
        session = ns.RingPlaceSession.New(ops, ring)
        session:Press(1)
        local thing, text = session:Unbind()
        assert.is_nil(thing)
        assert.equal("can't unbind", text)
        assert.equal("A", session:Held().name)
        assert.is_false(session:IsOver())
        if finish == "Cancel" then
          assert.same({}, session:Undo())
          assert.same({ "A" }, Names())
        else
          assert.equal("placedAction", session:Press(2))
          assert.same({ "SB Ring Food", "A" }, Names())
        end
      end
    end)
  end)

  describe("on RingBarActions and the client stubs", function()
    local A, session, start, pet, flyout, set, spell = nil, nil, nil, 157, 158, 159, 160

    local function Bar()
      local out = {}
      for slot, action in pairs(wow.actions) do
        out[slot] = table.concat({ action.type, tostring(action.id), action.subType or "" }, " ")
      end
      return out
    end

    before_each(function()
      wow.InstallMacros()
      wow.InstallActionBar()
      A = ns.RingBarActions
      local names = ns.RingData.Names("Food")
      CreateMacro(names.macro, 11, "", true)
      wow.spells[100] = { name = "Fireball", icon = 500 }
      wow.spellbook = { lines = { { items = { { spellID = 84, name = "Blessings", icon = 7, itemType = "flyout" } } } },
        pet = { { spellID = 900, name = "Bite", icon = 8 } } }
      wow.flyouts[84] = { name = "Blessings" }
      wow.equipmentSets[3] = { name = "Tank", icon = 9 }
      wow.actions = {
        [pet] = { type = "spell", id = 900, subType = "pet", texture = 8 },
        [flyout] = { type = "flyout", id = 84, texture = 7 },
        [set] = { type = "equipmentset", id = "Tank", texture = 9 },
        [spell] = { type = "spell", id = 100, texture = 500 },
      }
      start = Bar()
      wow.actionCalls = {}
      session = ns.RingPlaceSession.New(A, A.RingThing(GetMacroIndexByName(names.macro)))
    end)

    local function Chain()
      for _, slot in ipairs({ pet, flyout, set, spell }) do
        assert.equal("holding", session:Press(slot))
        assert.is_nil(wow.cursor)
      end
      assert.equal("Fireball", session:Held().name)
    end

    it("a chain through a pet action, a flyout, a set and a spell, then Cancel: the bar equals the start", function()
      Chain()
      assert.equal("spell 900 pet", Bar()[flyout])
      assert.equal("flyout 84 ", Bar()[set])
      assert.equal("equipmentset Tank ", Bar()[spell])
      assert.same({}, session:Undo())
      assert.same(start, Bar())
      assert.is_nil(wow.cursor)
    end)

    it("the same chain ends on an empty slot with every action on the bar", function()
      Chain()
      assert.equal("placedAction", session:Press(161))
      assert.equal("spell 100 ", Bar()[161])
    end)

    it("Cancel names each action that's gone, and puts the others back", function()
      Chain()
      wow.spellbook.pet, wow.equipmentSets = {}, {}
      assert.same({ "Tank", "Bite" }, session:Undo())
      assert.equal(start[flyout], Bar()[flyout])
      assert.equal(start[spell], Bar()[spell])
    end)

    it("the pet dismissed while its action is held: named, over, the slot unchanged", function()
      session:Press(pet)
      wow.spellbook.pet = {}
      assert.same({ "refused", "Couldn't put Bite back on your action bar." }, { session:Press(spell) })
      assert.equal(start[spell], Bar()[spell])
      assert.is_true(session:IsOver())
    end)

    it("Cancel names an action whose placement silently fails over another one", function()
      session:Press(spell)
      wow.placeActionFails = true
      assert.same({ "Fireball" }, session:Undo())
    end)

    it("combat before a press or Cancel: no cursor or action call, every held action named", function()
      session:Press(spell)
      wow.actionCalls, wow.inCombat = {}, true
      assert.same({ "refused", A.COMBAT_FALLBACK }, { session:Press(pet) })
      assert.same({ "refused", A.COMBAT_FALLBACK }, { session:Press(161) })
      assert.equal("Fireball", session:Held().name)
      assert.same({ "Fireball" }, session:Undo())
      assert.same({}, wow.actionCalls)
      assert.same({}, wow.blocked)
    end)

    it("Unbind: refused for a pet action with the pet bar up and for flyout 253", function()
      wow.petHasActionBar = true
      session:Press(pet)
      assert.same({ nil, "That action can't be unbound." }, { session:Unbind() })
      assert.equal("Bite", session:Held().name)
      assert.same({}, session:Undo())
      assert.same(start, Bar())

      wow.spellbook.lines[1].items[2] = { spellID = 253, name = "Aspects", itemType = "flyout" }
      wow.actions[flyout] = { type = "flyout", id = 253 }
      session = ns.RingPlaceSession.New(A, A.RingThing(121))
      assert.equal("holding", session:Press(flyout))
      assert.same({ nil, "That action can't be unbound." }, { session:Unbind() })
      assert.equal("placedAction", session:Press(161))
      assert.equal(253, wow.actions[161].id)
    end)
  end)
end)
