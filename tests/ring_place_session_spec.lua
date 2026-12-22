-- RingPlaceSession: presses, holding, Unbind and the endings (spec 033 T1, spec 035). The first part uses
-- a table as the bar, the second the real RingBarActions on the client stubs.
local wow = require("tests.wow_stubs")

describe("RingPlaceSession (spec 033 T1)", function()
  local ns

  before_each(function() ns = wow.LoadAndInit() end)

  describe("with fake bar calls", function()
    local bar, ops, ring, session, gone, stuck, refuse, calls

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
        UnbindRefusal = function(thing) return thing.locked and "can't unbind" or nil end,
      }
      calls = 0
      for name, fn in pairs(ops) do
        ops[name] = function(...)
          calls = calls + 1
          return fn(...)
        end
      end
      session = ns.RingPlaceSession.New(ops, ring)
    end)

    -- `start` is the bar, `slots` the presses. The session is new each time.
    local function Run(start, slots)
      bar = start
      session = ns.RingPlaceSession.New(ops, ring)
      for _, slot in ipairs(slots) do assert.not_equal("refused", (session:Press(slot))) end
      calls = 0
    end

    local function AssertOver()
      assert.is_true(session:IsOver())
      assert.is_false(session:IsMoving())
      assert.is_nil(session:Held())
    end

    local function RingThing() return Thing("SB Ring Food", "Food") end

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

    it("GoBack while placing keeps every placement and calls nothing (035 AC1-AC3)", function()
      local function ABC() return { [1] = Thing("A"), [2] = Thing("B"), [3] = Thing("C") } end
      for _, case in ipairs({
        { {}, { "A", "B", "C" } }, -- nothing pressed
        { { 1 }, { "SB Ring Food", "B", "C" } },
        { { 1, 2 }, { "SB Ring Food", "A", "C" } },
        { { 1, 2, 1, 3, 2 }, { "B", "C", "SB Ring Food" } },
        { { 1, 1 }, { "A", "B", "C" } }, -- swapped back: the ring is held, but it wasn't picked up first
      }) do
        Run(ABC(), case[1])
        assert.is_false(session:IsMoving())
        for _ = 1, 2 do -- a second one does nothing
          assert.is_nil(session:GoBack())
          assert.equal(0, calls)
          assert.same(case[2], Names())
          AssertOver()
        end
      end
    end)

    it("GoBack after an ending placement leaves it", function()
      Run({}, { 1 })
      assert.is_nil(session:GoBack())
      assert.equal(0, calls)
      assert.same({ "SB Ring Food" }, Names())
    end)

    it("GoBack while moving puts the held thing on the ring's old slot (035 AC4)", function()
      for _, case in ipairs({
        { { 1 }, { "SB Ring Food", "A", "B" } },
        { { 1, 2 }, { "A", "SB Ring Food", "B" } },
        { { 1, 2, 3 }, { "B", "SB Ring Food", "A" } },
      }) do
        Run({ [1] = RingThing(), [2] = Thing("A"), [3] = Thing("B") }, case[1])
        assert.is_true(session:IsMoving())
        assert.is_nil(session:GoBack())
        assert.same(case[2], Names())
        AssertOver()
      end
    end)

    it("GoBack while moving names what can't go back, and leaves a filled slot alone (035 AC5)", function()
      for _, case in ipairs({ { { 1 }, "SB Ring Food", "Ring Food" }, { { 1, 2 }, "A", "A" } }) do
        for _, broken in ipairs({ gone, stuck }) do
          Run({ [1] = RingThing(), [2] = Thing("A") }, case[1])
          broken[case[2]] = true
          assert.equal(case[3], session:GoBack())
          broken[case[2]] = nil
          assert.is_nil(bar[1])
          AssertOver()
        end
        Run({ [1] = RingThing(), [2] = Thing("A") }, case[1])
        bar[1] = Thing("later")
        assert.equal(case[3], session:GoBack())
        assert.equal("later", bar[1].name)
        AssertOver()
      end
    end)

    it("End keeps every placement and calls nothing, placing or moving (035 AC7)", function()
      for _, case in ipairs({
        { Thing("A"), {}, { "A", "B" } },
        { Thing("A"), { 1 }, { "SB Ring Food", "B" } },
        { Thing("A"), { 1, 2 }, { "SB Ring Food", "A" } },
        { RingThing(), { 1 }, { [2] = "B" } },
        { RingThing(), { 1, 2 }, { [2] = "SB Ring Food" } },
      }) do
        Run({ [1] = case[1], [2] = Thing("B") }, case[2])
        session:End()
        assert.is_nil(session:GoBack()) -- too late to put anything back
        assert.equal(0, calls)
        assert.same(case[3], Names())
        AssertOver()
      end
    end)

    it("this ring's slot: picked up, then moved or unbound", function()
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
      AssertOver()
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
      assert.is_false(session:IsMoving())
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
      assert.same({ "SB Ring Food", "A" }, Names())
    end)

    it("names the old action when neither goes on, and placing goes on", function()
      bar = { [1] = Thing("A") }
      stuck["SB Ring Food"], stuck.A = 1, 1
      assert.same({ "refused", "Couldn't put A back on your action bar." }, { session:Press(1) })
      assert.same({}, Names())
      assert.is_false(session:IsOver())
      assert.is_nil(session:Held())
      assert.equal("placedRing", session:Press(1))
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
      end
    end)

    it("names both when the old action can't go back either", function()
      bar = { [1] = Thing("A"), [2] = Thing("B") }
      session:Press(1)
      gone.A, stuck.B = true, true
      assert.same({ "refused", "Couldn't put A, B back on your action bar." }, { session:Press(2) })
      assert.is_true(session:IsOver())
    end)

    it("a ring whose macro is gone isn't unbound: the press is refused and the session goes on", function()
      bar = { [1] = Thing("A") }
      gone["SB Ring Food"] = true
      assert.same({ "refused", "failed text" }, { session:Press(1) })
      assert.same({ "refused", "failed text" }, { session:Press(2) })
      assert.is_false(session:IsOver())
      assert.same({ "A" }, Names())
      bar, gone = { [1] = RingThing() }, {}
      session:Press(1)
      gone["SB Ring Food"] = true
      assert.same({ "refused", "failed text" }, { session:Press(2) })
      assert.is_false(session:IsOver())
      assert.is_true(session:IsMoving())
    end)

    it("another ring that's lost while held is named by its ID", function()
      bar = { [1] = Thing("SB Ring Two", "Two") }
      assert.equal("holding", session:Press(1))
      gone["SB Ring Two"] = true
      assert.same({ "refused", "Couldn't put Ring Two back on your action bar." }, { session:Press(2) })
      assert.is_true(session:IsOver())
    end)

    it("Unbind drops the held action; GoBack afterwards doesn't bring it back", function()
      assert.is_nil(session:Unbind()) -- nothing held
      assert.is_false(session:IsOver())
      bar = { [1] = Thing("A") }
      session:Press(1)
      local thing, from = session:Unbind()
      assert.equal("A", thing.name)
      assert.equal(1, from)
      assert.is_true(session:IsOver())
      assert.is_nil(session:Unbind())
      assert.is_nil(session:GoBack())
      assert.same({ "SB Ring Food" }, Names())
    end)

    it("a refused Unbind keeps it held, and it can still be cancelled or placed", function()
      for _, finish in ipairs({ "GoBack", "Press" }) do
        bar = { [1] = RingThing(), [2] = Thing("A") }
        bar[2].locked = true
        session = ns.RingPlaceSession.New(ops, ring)
        session:Press(1)
        session:Press(2)
        local thing, text = session:Unbind()
        assert.is_nil(thing)
        assert.equal("can't unbind", text)
        assert.equal("A", session:Held().name)
        assert.is_false(session:IsOver())
        if finish == "GoBack" then
          assert.is_nil(session:GoBack())
          assert.same({ "A", "SB Ring Food" }, Names())
        else
          assert.equal("placedAction", session:Press(3))
          assert.same({ [2] = "SB Ring Food", [3] = "A" }, Names())
        end
      end
    end)
  end)

  describe("on RingBarActions and the client stubs", function()
    local A, session, start, pet, flyout, set, spell, origin = nil, nil, nil, 157, 158, 159, 160, 161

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

    -- Moving: the ring starts on `origin` and is picked up first.
    local function PickUpRing()
      wow.actions[origin] = { type = "macro", id = GetMacroIndexByName(ns.RingData.Names("Food").macro) }
      assert.equal("pickedUpRing", session:Press(origin))
      assert.is_nil(wow.actions[origin])
    end

    local function Chain()
      for _, slot in ipairs({ pet, flyout, set, spell }) do
        assert.equal("holding", session:Press(slot))
        assert.is_nil(wow.cursor)
      end
      assert.equal("Fireball", session:Held().name)
    end

    it("moving through a pet action, a flyout, a set and a spell, then GoBack: the spell is on the origin", function()
      PickUpRing()
      Chain()
      assert.is_nil(session:GoBack())
      local bar = Bar()
      assert.is_truthy(bar[pet]:find("^macro "))
      assert.same({ start[pet], start[flyout], start[set], start[spell] },
        { bar[flyout], bar[set], bar[spell], bar[origin] })
      assert.is_nil(wow.cursor)
    end)

    it("moving, then GoBack after one swap puts back each type", function()
      for _, slot in ipairs({ pet, flyout, set, spell }) do
        session = ns.RingPlaceSession.New(A, A.RingThing(121))
        PickUpRing()
        assert.equal("holding", session:Press(slot))
        assert.is_nil(session:GoBack())
        assert.equal(start[slot], Bar()[origin])
      end
    end)

    it("the same chain ends on an empty slot with every action on the bar", function()
      Chain()
      assert.equal("placedAction", session:Press(161))
      assert.equal("spell 100 ", Bar()[161])
    end)

    it("GoBack while moving names a held thing that's gone; the bar stays as it is", function()
      PickUpRing()
      session:Press(pet)
      wow.spellbook.pet = {}
      local before = Bar()
      assert.equal("Bite", session:GoBack())
      assert.same(before, Bar())
      assert.is_nil(wow.cursor)
    end)

    it("GoBack while moving leaves an origin alone that's filled, or can't be read", function()
      PickUpRing()
      session:Press(spell)
      wow.actions[origin] = { type = "item", id = 200 }
      wow.actionCalls = {}
      assert.equal("Fireball", session:GoBack())
      assert.same({ type = "item", id = 200 }, wow.actions[origin])

      session = ns.RingPlaceSession.New(A, A.RingThing(121))
      PickUpRing()
      wow.actionCalls = {}
      _G.GetActionInfo = function() error("boom") end
      assert.equal("Ring Food", session:GoBack())
      assert.same({}, wow.actionCalls)
    end)

    it("the pet dismissed while its action is held: named, over, the slot unchanged", function()
      session:Press(pet)
      wow.spellbook.pet = {}
      assert.same({ "refused", "Couldn't put Bite back on your action bar." }, { session:Press(spell) })
      assert.equal(start[spell], Bar()[spell])
      assert.is_true(session:IsOver())
    end)

    it("GoBack while moving names an action whose placement silently fails", function()
      PickUpRing()
      session:Press(spell)
      wow.placeActionFails = true
      assert.equal("Fireball", session:GoBack())
    end)

    it("combat: a press and every ending make no cursor or action call", function()
      for _, moving in ipairs({ false, true }) do
        for _, ending in ipairs({ "GoBack", "End" }) do
          wow.inCombat = false
          wow.actions[spell] = { type = "spell", id = 100, texture = 500 }
          session = ns.RingPlaceSession.New(A, A.RingThing(121))
          if moving then PickUpRing() end
          assert.equal("holding", session:Press(spell))
          wow.actionCalls, wow.inCombat = {}, true
          assert.same({ "refused", A.COMBAT_FALLBACK }, { session:Press(pet) })
          assert.same({ "refused", A.COMBAT_FALLBACK }, { session:Press(162) })
          assert.equal("Fireball", session:Held().name)
          local name = session[ending](session)
          assert.equal(moving and ending == "GoBack" and "Fireball" or nil, name)
          assert.same({}, wow.actionCalls)
          assert.same({}, wow.blocked)
        end
      end
    end)

    it("Unbind: refused for a pet action with the pet bar up and for flyout 253", function()
      wow.petHasActionBar = true
      session:Press(pet)
      assert.same({ nil, "That action can't be unbound." }, { session:Unbind() })
      assert.equal("Bite", session:Held().name)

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
