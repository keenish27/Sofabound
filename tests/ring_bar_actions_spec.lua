local wow = require("tests.wow_stubs")

describe("RingBarActions (spec 016 T2)", function()
  local ns, A, names, otherNames, ringIndex, otherIndex, plainIndex

  local FIRST = 157

  -- Storage slot for (page, id) by Blizzard's documented math, retyped for the check.
  local function Slot(page, id)
    local slot = FIRST + 32 * (page - 1) + (id - 1) - 4 * (page - 1)
    if id >= 5 then slot = slot - 4 end
    return slot
  end

  local function NoActionCalls()
    assert.same({}, wow.actionCalls)
  end

  before_each(function()
    ns = wow.LoadAndInit()
    wow.InstallMacros()
    wow.InstallActionBar()
    A = ns.RingBarActions
    names, otherNames = ns.RingData.Names("Food"), ns.RingData.Names("2")
    CreateMacro(names.macro, 11, "/click " .. names.button, true)
    CreateMacro(otherNames.macro, 22, "/click " .. otherNames.button, true)
    CreateMacro("Mount up", 33, "/cast Horse", true)
    ringIndex = GetMacroIndexByName(names.macro)
    otherIndex = GetMacroIndexByName(otherNames.macro)
    plainIndex = GetMacroIndexByName("Mount up")
    wow.macroCalls = {}
  end)

  after_each(function()
    _G.GAMEPAD_BIND_FAILURE_GENERIC_FAIL, _G.GAMEPAD_BIND_FAILURE_INVALID_STANDARD_SLOT = nil, nil
    _G.UNKNOWN, _G.ERR_NOT_IN_COMBAT, _G.BINDING_NAME_JUMP = nil, nil, nil
  end)

  describe("HoldsRing (spec 023 T2)", function()
    local SLOT = 160

    it("is true only for that ring's macro, compared exactly", function()
      wow.actions[SLOT] = { type = "macro", id = ringIndex }
      wow.actions[SLOT + 1] = { type = "macro", id = plainIndex }
      wow.actions[SLOT + 2] = { type = "spell", id = ringIndex }
      assert.is_true(A.HoldsRing(SLOT, "Food"))
      for _, id in ipairs({ "food", "Foo", "Food1", "2", "", names.macro }) do
        assert.is_false(A.HoldsRing(SLOT, id), id)
      end
      for offset = 1, 3 do assert.is_false(A.HoldsRing(SLOT + offset, "Food")) end
    end)

    it("tells ring 1 from ring 10", function()
      for _, id in ipairs({ "1", "10" }) do CreateMacro(ns.RingData.Names(id).macro, 1, "/m", true) end
      wow.actions[SLOT] = { type = "macro", id = GetMacroIndexByName(ns.RingData.Names("10").macro) }
      assert.is_false(A.HoldsRing(SLOT, "1"))
      assert.is_true(A.HoldsRing(SLOT, "10"))
    end)

    it("never takes a spell or item ID for a macro index, even with no slot text", function()
      for _, action in ipairs({ { subType = "spell", spellID = otherIndex },
        { subType = "item", itemID = otherIndex } }) do
        action.type, action.id = "macro", ringIndex
        wow.actions[SLOT] = action
        _G.C_ActionBar.GetActionText = nil
        assert.is_false(A.HoldsRing(SLOT, "2"))
        assert.is_false(A.HoldsRing(SLOT, "Food"))
        wow.InstallActionBar()
        assert.is_true(A.HoldsRing(SLOT, "Food"))
        assert.is_false(A.HoldsRing(SLOT, "2"))
      end
    end)

    it("uses the slot's text first, then the macro's name when the index can be trusted", function()
      wow.actions[SLOT] = { type = "macro", id = ringIndex }
      _G.C_ActionBar.GetActionText = function() return otherNames.macro end
      assert.is_true(A.HoldsRing(SLOT, "2"))
      assert.is_false(A.HoldsRing(SLOT, "Food"))
      _G.C_ActionBar.GetActionText = function() error("boom") end
      assert.is_true(A.HoldsRing(SLOT, "Food"))
      _G.GetMacroInfo = nil
      assert.is_false(A.HoldsRing(SLOT, "Food"))
    end)

    it("a slot that isn't a plain positive integer, or a bad ring ID, is false and reads nothing", function()
      local reads = 0
      _G.GetActionInfo = function()
        reads = reads + 1
        return "macro", ringIndex
      end
      _G.issecretvalue = function(v) return v == 161 or v == "2" end
      for _, slot in ipairs({ 0, -1, 1.5, 0 / 0, math.huge, -math.huge, "160", true, {}, 161 }) do
        assert.is_false(A.HoldsRing(slot, "Food"))
      end
      assert.is_false(A.HoldsRing(nil, "Food"))
      for _, id in ipairs({ 1, true, {}, "2" }) do assert.is_false(A.HoldsRing(SLOT, id)) end
      assert.is_false(A.HoldsRing(SLOT, nil))
      assert.equal(0, reads)
      assert.is_true(A.HoldsRing(SLOT, "Food"))
    end)

    it("secret, missing or raising action info, or a secret name, is false", function()
      wow.actions[SLOT] = { type = "macro", id = ringIndex }
      local secret = setmetatable({}, {})
      _G.issecretvalue = function(v) return v == secret or v == names.macro end
      assert.is_false(A.HoldsRing(SLOT, "Food"))
      _G.issecretvalue = function(v) return v == secret end
      assert.is_true(A.HoldsRing(SLOT, "Food"))
      for _, info in ipairs({ function() return secret end, function() return "macro", secret end,
        function() return "macro", ringIndex, secret end, function() end, function() error("boom") end, false }) do
        _G.GetActionInfo = info or nil
        assert.is_false(A.HoldsRing(SLOT, "Food"))
      end
    end)

    it("works in combat with reads only", function()
      wow.actions[SLOT] = { type = "macro", id = ringIndex }
      wow.inCombat = true
      assert.is_true(A.HoldsRing(SLOT, "Food"))
      NoActionCalls()
      assert.same({}, wow.blocked)
      assert.same({}, wow.macroCalls)
    end)
  end)

  describe("Available", function()
    it("is true with the action bar API", function()
      assert.is_true(A.Available())
    end)

    it("is false without C_GamepadUI or one of its functions", function()
      local gui = _G.C_GamepadUI
      _G.C_GamepadUI = nil
      assert.is_false(A.Available())
      _G.C_GamepadUI = { GetFirstGamepadActionStorageSlotIndex = gui.GetFirstGamepadActionStorageSlotIndex }
      assert.is_false(A.Available())
      _G.C_GamepadUI = { IsValidGamepadActionStorageSlotIndex = gui.IsValidGamepadActionStorageSlotIndex }
      assert.is_false(A.Available())
    end)

    it("is false without PlaceAction, PickupAction, ClearCursor or GetActionInfo", function()
      for _, name in ipairs({ "PlaceAction", "PickupAction", "ClearCursor", "GetActionInfo" }) do
        local saved = _G[name]
        _G[name] = nil
        assert.is_false(A.Available(), name)
        _G[name] = saved
      end
      assert.is_true(A.Available())
    end)

    it("has the spec's text", function()
      assert.equal("The gamepad action bar isn't available.", A.UNAVAILABLE_TEXT)
    end)
  end)

  describe("StorageSlot and PageAndID", function()
    it("use the client's first slot and Blizzard's math for every bindable slot", function()
      for page = 1, 3 do
        for id = 1, 32 do
          if id < 5 or id > 8 then
            assert.equal(Slot(page, id), A.StorageSlot(page, id))
            assert.same({ page, id }, { A.PageAndID(Slot(page, id)) })
          end
        end
      end
      wow.gamepadFirstSlot = 1
      assert.equal(1, A.StorageSlot(1, 1))
      assert.equal(84, A.StorageSlot(3, 32))
    end)

    it("reserved IDs, page 4 and bad input have no slot, and other slots no page", function()
      for _, args in ipairs({ { 1, 5 }, { 1, 8 }, { 2, 6 }, { 4, 1 }, { 0, 1 }, { 1, 0 }, { 1, 33 },
        { 1.5, 1 }, { 1, "1" } }) do
        assert.is_nil(A.StorageSlot(args[1], args[2]))
      end
      for _, slot in ipairs({ FIRST - 1, Slot(3, 32) + 1, 0, 1.5, "157" }) do assert.is_nil(A.PageAndID(slot)) end
    end)

    it("reads Constants.GamepadActionBarConstants, with the known values when it's missing", function()
      _G.Constants.GamepadActionBarConstants.NUM_RESERVED_SLOTS_PER_GAMEPAD_ACTION_BAR_PAGE_UNIT = 0
      -- 0 isn't a positive integer: the known value 4 stays.
      assert.equal(Slot(2, 9), A.StorageSlot(2, 9))
      _G.Constants = nil
      assert.equal(Slot(3, 25), A.StorageSlot(3, 25))
    end)

    it("is nil when C_GamepadUI is missing, raises or answers a secret", function()
      local secret = setmetatable({}, {})
      _G.issecretvalue = function(v) return v == secret end
      for _, Answer in ipairs({ false, function() error("boom") end, function() return secret end }) do
        wow.InstallActionBar()
        if Answer then _G.C_GamepadUI.GetFirstGamepadActionStorageSlotIndex = Answer else _G.C_GamepadUI = nil end
        assert.is_nil(A.StorageSlot(1, 1))
        assert.is_nil(A.PageAndID(FIRST))
      end
    end)
  end)

  describe("RingIDFromMacroName", function()
    it("matches ring macro names with a valid ring ID only", function()
      assert.equal("Food", A.RingIDFromMacroName(names.macro))
      assert.equal("2", A.RingIDFromMacroName(otherNames.macro))
      for _, bad in ipairs({ "Mount up", "SB Ring ", "SB Ring a b", "SB Ring toolongid", "SB Ring add",
        "sb ring 2", 5, false }) do
        assert.is_nil(A.RingIDFromMacroName(bad), tostring(bad))
      end
      assert.is_nil(A.RingIDFromMacroName(nil))
    end)

    it("recognizes only the SB prefix, not the old one (spec 019 AC6)", function()
      assert.equal("Food", A.RingIDFromMacroName("SB Ring Food"))
      assert.is_nil(A.RingIDFromMacroName("C" .. "C Ring Food"))
    end)

    it("the macro body Rings.EnsureMacro writes is /click SofaboundRing<ID> (spec 019 AC6)", function()
      ns.Rings.Create()
      local ring = ns.Rings.Get("1")
      assert.is_table(ring)
      local index = ns.Rings.EnsureMacro(ring)
      assert.is_number(index)
      local _, _, body = GetMacroInfo(index)
      assert.equal("/click SofaboundRing1", body)
    end)

    it("never touches a secret name", function()
      _G.issecretvalue = function(v) return v == names.macro end
      assert.is_nil(A.RingIDFromMacroName(names.macro))
    end)
  end)

  describe("what ThingAt calls a slot's action", function()
    local function At(id) return A.ThingAt(Slot(1, id)) end
    local function Name(id) return At(id).name end

    it("a macro showing a spell: the second value is the spell ID, never read as a macro index", function()
      wow.actions[Slot(1, 1)] = { type = "macro", id = plainIndex, subType = "spell", spellID = ringIndex }
      wow.actions[Slot(1, 2)] = { type = "macro", id = ringIndex, subType = "spell", spellID = 4242 }
      assert.equal("Mount up", Name(1))
      assert.is_nil(At(1).ringID)
      assert.equal(names.macro, Name(2))
      assert.equal("Food", At(2).ringID)
    end)

    it("without GetActionText a macro name comes from a trusted index only", function()
      _G.C_ActionBar.GetActionText = nil
      wow.actions[Slot(1, 1)] = { type = "macro", id = ringIndex }
      wow.actions[Slot(1, 2)] = { type = "macro", id = ringIndex, subType = "spell", spellID = plainIndex }
      assert.equal(names.macro, Name(1))
      assert.equal("Food", At(1).ringID)
      assert.equal("Unknown", Name(2))
      assert.is_nil(At(2).ringID)
    end)

    it("a GetActionText that raises, answers a secret or an empty string falls back; a name wins", function()
      local secret = setmetatable({}, {})
      _G.issecretvalue = function(v) return v == secret end
      wow.actions[Slot(1, 1)] = { type = "macro", id = ringIndex }
      for _, answer in ipairs({ function() error("boom") end, function() return secret end,
        function() return "" end }) do
        _G.C_ActionBar.GetActionText = answer
        assert.equal(names.macro, Name(1))
      end
      _G.C_ActionBar.GetActionText = function() return "Mount up" end
      assert.equal("Mount up", Name(1))
      assert.is_nil(At(1).ringID)
    end)

    it("uncached names and deleted macros show a placeholder (Blizzard's UNKNOWN when it is a string)", function()
      wow.items[200] = { name = "Bread", icon = 600, cached = false }
      wow.actions[Slot(1, 1)] = { type = "item", id = 200 }
      wow.actions[Slot(1, 2)] = { type = "spell", id = 999 }
      wow.actions[Slot(1, 3)] = { type = "macro", id = 0 }
      wow.actions[Slot(1, 4)] = { type = "macro", id = 140 } -- no macro there any more
      for id = 1, 4 do assert.equal("Unknown", Name(id)) end
      _G.UNKNOWN = "Inconnu"
      assert.equal("Inconnu", Name(1))
    end)

    describe("names for flyout, mount, pet, outfit and equipment set slots", function()
      local secret

      before_each(function()
        secret = setmetatable({}, {})
        wow.flyouts[84] = { name = "Blessings", numSlots = 3 }
        wow.mounts[7] = { name = "Swift Palomino", spellID = 23227, isCollected = true }
        wow.pets[1] = { guid = "BattlePet-0-1", speciesID = 40 }
        wow.pets[2] = { guid = "BattlePet-0-2", speciesID = 40, customName = "Whiskers" }
        wow.petSpecies[40] = { name = "Cat", icon = 4 }
        wow.outfits[12] = { name = "Raid Gear" }
        wow.equipmentSets[3] = { name = "Tank" }
        wow.actions[Slot(1, 1)] = { type = "flyout", id = 84 }
        wow.actions[Slot(1, 2)] = { type = "summonmount", id = 7 }
        wow.actions[Slot(1, 3)] = { type = "summonpet", id = "BattlePet-0-1" }
        wow.actions[Slot(1, 4)] = { type = "summonpet", id = "BattlePet-0-2" }
        wow.actions[Slot(1, 9)] = { type = "outfit", id = 12 }
        wow.actions[Slot(1, 10)] = { type = "equipmentset", id = 3 }
      end)

      it("name each type through its lookup (a pet's custom name wins)", function()
        local want = { [1] = "Blessings", [2] = "Swift Palomino", [3] = "Cat", [4] = "Whiskers",
          [9] = "Raid Gear", [10] = "Tank" }
        for id, name in pairs(want) do
          assert.equal(name, Name(id), id)
        end
      end)

      it("a flyout falls back to C_Flyout.GetFlyoutInfo, a pet to GetPetInfoTableByPetID", function()
        _G.GetFlyoutInfo = nil
        assert.equal("Blessings", Name(1))
        _G.GetFlyoutInfo = function() error("boom") end
        assert.equal("Blessings", Name(1))
        _G.GetFlyoutInfo = function() return "" end
        assert.equal("Blessings", Name(1))
        rawset(_G.C_PetJournal, "GetPetInfoByPetID", nil)
        assert.equal("Cat", Name(3))
        assert.equal("Whiskers", Name(4))
      end)

      it("a missing API, an unknown ID or a raising lookup shows Unknown", function()
        _G.GetFlyoutInfo, _G.C_Flyout, _G.C_MountJournal, _G.C_PetJournal = nil, nil, nil, nil
        _G.C_TransmogOutfitInfo, _G.C_EquipmentSet = {}, nil
        for _, id in ipairs({ 1, 2, 3, 4, 9, 10 }) do
          assert.equal("Unknown", Name(id), id)
        end
        wow.InstallActionBar()
        wow.actions[Slot(1, 11)] = { type = "flyout", id = 85 }
        assert.equal("Unknown", Name(11))
        _G.GetFlyoutInfo = function() error("boom") end
        _G.C_Flyout.GetFlyoutInfo = function() error("boom") end
        _G.C_TransmogOutfitInfo.GetOutfitInfo = function() return "not a table" end
        assert.equal("Unknown", Name(1))
        assert.equal("Unknown", Name(9))
      end)

      it("an equipment set's string ID is its name (not looked up); an empty one is Unknown", function()
        local calls = 0
        _G.C_EquipmentSet.GetEquipmentSetInfo = function() calls = calls + 1 return "Other" end
        wow.actions[Slot(1, 10)] = { type = "equipmentset", id = "Tank" }
        assert.equal("Tank", Name(10))
        wow.actions[Slot(1, 10)] = { type = "equipmentset", id = "" }
        assert.equal("Unknown", Name(10))
        assert.equal(0, calls)
      end)

      it("outfit ID 0 is named by the clear transmog spell; Unknown without the constant or the spell", function()
        local outfitCalls = 0
        _G.C_TransmogOutfitInfo.GetOutfitInfo = function() outfitCalls = outfitCalls + 1 return { name = "X" } end
        wow.actions[Slot(1, 9)] = { type = "outfit", id = 0 }
        assert.equal("Unknown", Name(9))
        _G.Constants.TransmogOutfitDataConsts = { CLEAR_TRANSMOG_OUTFIT_MANUAL_SPELL_ID = 1247917 }
        assert.equal("Unknown", Name(9))
        wow.spells[1247917] = { name = "Clear Transmog" }
        assert.equal("Clear Transmog", Name(9))
        _G.Constants.TransmogOutfitDataConsts = { CLEAR_TRANSMOG_OUTFIT_MANUAL_SPELL_ID = "1247917" }
        assert.equal("Unknown", Name(9))
        _G.Constants.TransmogOutfitDataConsts = "bad"
        assert.equal("Unknown", Name(9))
        assert.equal(0, outfitCalls)
      end)

      it("secret names (or a secret info table) show Unknown, never compared", function()
        _G.issecretvalue = function(v) return v == secret end
        _G.GetFlyoutInfo = function() return secret end
        _G.C_Flyout.GetFlyoutInfo = function() return { name = secret } end
        rawset(_G.C_MountJournal, "GetMountInfoByID", function() return secret end)
        rawset(_G.C_PetJournal, "GetPetInfoByPetID", function() return 40, secret, 1, 0, 0, 0, false, secret end)
        rawset(_G.C_PetJournal, "GetPetInfoTableByPetID", function() return secret end)
        _G.C_TransmogOutfitInfo.GetOutfitInfo = function() return secret end
        _G.C_EquipmentSet.GetEquipmentSetInfo = function() return secret end
        wow.actions[Slot(1, 11)] = { type = "equipmentset", id = secret }
        assert.equal("Unknown", Name(11))
        for _, id in ipairs({ 1, 2, 3, 4, 9, 10 }) do
          assert.equal("Unknown", Name(id), id)
        end
      end)
    end)
  end)

  describe("holding and moving actions (spec 033 T1: AC7 c-g)", function()
    local CANT_MOVE = "That action can't be moved. Nothing changed."
    local GONE = "Couldn't put %s back on your action bar."
    local SECRET = { "secret" }
    local FROM, TO = Slot(1, 1), Slot(2, 9)
    -- Each type: its slot, the calls that take it off and pick it up again, and its name and icon.
    local CASES = {
      spell = { action = { type = "spell", id = 100, texture = 500 }, name = "Fireball", icon = 500,
        pick = { kind = "PickupSpell", arg = 100 } },
      item = { action = { type = "item", id = 200, texture = 600 }, name = "Bread", icon = 600,
        pick = { kind = "PickupItem", arg = 200 } },
      macro = { name = "Mount up", icon = 33, pick = { kind = "PickupMacro" } },
      petaction = { action = { type = "spell", id = 900, subType = "pet", texture = 800 }, name = "Bite", icon = 800,
        pick = { kind = "PickupSpellBookItem", arg = 2, bank = 1 }, tried = true },
      flyout = { action = { type = "flyout", id = 84, texture = 700 }, name = "Blessings", icon = 700,
        pick = { kind = "PickupSpellBookItem", arg = 3, bank = 0 }, tried = true },
      equipmentset = { action = { type = "equipmentset", id = "Tank", texture = 750 }, name = "Tank", icon = 750,
        pick = { kind = "PickupEquipmentSet", arg = 3 }, tried = true },
    }
    local TRIED = { "petaction", "flyout", "equipmentset" }

    local function Copy(t)
      local out = {}
      for k, v in pairs(t) do out[k] = v end
      return out
    end

    local function Calls()
      local out = {}
      for i, call in ipairs(wow.actionCalls) do
        out[i] = call.kind .. (call.arg ~= nil and " " .. tostring(call.arg) or "")
          .. (call.bank and " bank " .. call.bank or "")
      end
      wow.actionCalls = {}
      return out
    end

    -- Puts the type on FROM and takes it off.
    local function Take(kind)
      wow.actions[FROM] = Copy(CASES[kind].action)
      local thing, text = A.TakeOff(FROM)
      assert.is_table(thing, kind .. ": " .. tostring(text))
      wow.actionCalls = {}
      return thing
    end

    -- TakeOff refuses `kind`, and its slot and the cursor are as they should be.
    local function AssertRefused(kind, what)
      wow.actions[FROM] = Copy(CASES[kind].action)
      local thing, text = A.TakeOff(FROM)
      assert.is_nil(thing, kind .. " " .. what)
      assert.equal(CANT_MOVE, text)
      assert.same(CASES[kind].action, wow.actions[FROM])
      assert.is_nil(wow.cursor)
    end

    before_each(function()
      wow.spells[100] = { name = "Fireball", icon = 500 }
      wow.items[200] = { name = "Bread", icon = 600 }
      wow.spellbook = {
        lines = { { items = { { spellID = 100, name = "Fireball", icon = 500 }, { spellID = 101, name = "Frost" },
          { spellID = 84, name = "Blessings", icon = 700, itemType = "flyout" },
          { spellID = 253, name = "Aspects", icon = 701, itemType = "flyout" } } } },
        pet = { { spellID = 901, name = "Growl", icon = 801 }, { spellID = 900, name = "Bite", icon = 800 } },
      }
      wow.flyouts[84] = { name = "Blessings" }
      wow.equipmentSets[3] = { name = "Tank", icon = 750 }
      CASES.macro.action = { type = "macro", id = plainIndex }
      CASES.macro.pick.arg = plainIndex
      wow.actionCalls = {}
    end)

    it("TakeOff and PutOn make exactly the listed calls for each type, and the cursor is empty between", function()
      for kind, case in pairs(CASES) do
        wow.actions = { [FROM] = Copy(case.action) }
        local pick = case.pick.kind .. " " .. case.pick.arg .. (case.pick.bank and " bank " .. case.pick.bank or "")
        local off = { "ClearCursor", "PickupAction " .. FROM }
        if case.tried then -- put back, tried, and only then taken off
          for _, call in ipairs({ "PlaceAction " .. FROM, "ClearCursor", pick, "ClearCursor",
            "PickupAction " .. FROM }) do
            off[#off + 1] = call
          end
        end
        off[#off + 1] = "ClearCursor"
        local thing = A.TakeOff(FROM)
        assert.same(off, Calls(), kind)
        assert.equal(kind, thing.kind)
        assert.equal(case.name, thing.name)
        assert.equal(case.icon, thing.icon)
        assert.is_nil(thing.ringID)
        assert.is_nil(wow.cursor)
        assert.is_nil(wow.actions[FROM])
        for key, value in pairs(thing) do assert.is_true(type(value) ~= "table", key) end
        assert.is_true(A.PutOn(thing, TO))
        assert.same({ "ClearCursor", pick, "PlaceAction " .. TO, "ClearCursor" }, Calls(), kind)
        assert.same(case.action.id, wow.actions[TO].id)
        assert.equal(case.action.type, wow.actions[TO].type)
        assert.equal(case.action.subType, wow.actions[TO].subType)
        assert.is_nil(wow.cursor)
      end
      assert.same({}, wow.blocked)
      assert.same({}, wow.chat)
    end)

    it("a ring: RingThing places it, TakeOff knows it", function()
      local ring = A.RingThing(ringIndex)
      assert.same({ kind = "macro", arg = ringIndex, name = names.macro, body = "/click " .. names.button, icon = 11,
        ringID = "Food" }, ring)
      assert.is_true(A.PutOn(ring, TO))
      assert.same({ "ClearCursor", "PickupMacro " .. ringIndex, "PlaceAction " .. TO, "ClearCursor" }, Calls())
      assert.same(ring, A.ThingAt(TO) and A.TakeOff(TO))
      assert.is_nil(A.RingThing(plainIndex))
      assert.is_nil(A.RingThing(nil))
      assert.is_nil(A.RingThing("1"))
      assert.is_nil(A.RingThing(140))
    end)

    it("ThingAt: nil when empty, else the name, icon and ring; an unreadable slot isn't empty", function()
      assert.is_nil(A.ThingAt(FROM))
      wow.actions[FROM] = { type = "spell", id = 100, texture = 500 }
      assert.same({ name = "Fireball", icon = 500 }, A.ThingAt(FROM))
      wow.actions[FROM] = { type = "macro", id = ringIndex }
      assert.same({ name = names.macro, icon = 11, ringID = "Food" }, A.ThingAt(FROM))
      wow.actions[FROM] = { type = "summonmount", id = 12345 }
      assert.equal("Unknown", A.ThingAt(FROM).name)
      _G.issecretvalue = function(value) return value == SECRET end
      _G.GetActionInfo = function() return SECRET end
      assert.equal("Unknown", A.ThingAt(TO).name)
      _G.GetActionInfo = function() error("boom") end
      assert.equal("Unknown", A.ThingAt(TO).name)
      NoActionCalls()
    end)

    it("a mount, an outfit and an unknown type are put straight back", function()
      for _, kind in ipairs({ "mount", "outfit", "battlepet", "anything" }) do
        local action = { type = kind, id = 280, texture = 1 }
        wow.actions[FROM] = action
        assert.same({ nil, CANT_MOVE }, { A.TakeOff(FROM) })
        assert.same({ "ClearCursor", "PickupAction " .. FROM, "PlaceAction " .. FROM, "ClearCursor" }, Calls())
        assert.same(action, wow.actions[FROM])
        assert.is_nil(wow.cursor)
      end
    end)

    it("a put-back that fails names the action", function()
      for kind, case in pairs({ petaction = "Bite", flyout = "Blessings", equipmentset = "Tank" }) do
        wow.actions[FROM] = Copy(CASES[kind].action)
        wow.placeActionFails = true
        assert.same({ nil, GONE:format(case) }, { A.TakeOff(FROM) })
        assert.is_nil(wow.cursor)
      end
      wow.actions[FROM] = { type = "outfit", id = 12 }
      wow.outfits[12] = { name = "Raid Gear" }
      assert.same({ nil, GONE:format("Raid Gear") }, { A.TakeOff(FROM) })
    end)

    it("missing, wrong and secret cursor values are refused with the action put back", function()
      _G.issecretvalue = function(value) return value == SECRET end
      local real = _G.GetCursorInfo
      local bad = {
        spell = { { "spell", 0, "spell" }, { "spell", 0, "spell", SECRET }, { "spell", 0, "spell", "100" },
          { SECRET } },
        item = { { "item" }, { "item", SECRET }, { "item", 0 } },
        macro = { { "macro" }, { "macro", 0 }, { "macro", SECRET } },
        petaction = { { "petaction", 900 }, { "petaction", 900, 0 }, { "petaction", 900, SECRET },
          { "petaction", SECRET, 2 }, { "petaction", nil, 2 } },
        flyout = { { "flyout", 84 }, { "flyout", 84, nil, SECRET }, { "flyout", SECRET, nil, 3 },
          { "flyout", "84", nil, 3 } },
        equipmentset = { { "equipmentset" }, { "equipmentset", 3 }, { "equipmentset", "" },
          { "equipmentset", SECRET } },
      }
      for kind, list in pairs(bad) do
        for i = 1, #list do
          _G.GetCursorInfo = function()
            if wow.cursor then return unpack(list[i], 1, 4) end
          end
          AssertRefused(kind, "bad values " .. i)
        end
      end
      _G.GetCursorInfo = function() error("boom") end
      AssertRefused("spell", "raising")
      _G.GetCursorInfo = real
    end)

    it("a pet action the pet doesn't know (slot 0) is refused", function()
      wow.spellbook.pet = {}
      AssertRefused("petaction", "slot 0")
    end)

    it("the three untried types: refused, slot unchanged, when the re-pick doesn't work", function()
      local function Wrong() wow.cursor = { kind = "spell", id = 100 } end
      local space = { petaction = "C_SpellBook", flyout = "C_SpellBook", equipmentset = "C_EquipmentSet" }
      for _, kind in ipairs(TRIED) do
        local api, key = _G[space[kind]], CASES[kind].pick.kind
        local real = api[key]
        for what, fake in pairs({ missing = false, raising = function() error("boom") end,
          nothing = function() end, wrong = Wrong }) do
          api[key] = fake or nil
          AssertRefused(kind, what)
        end
        api[key] = real
      end
      local bank = _G.Enum.SpellBookSpellBank
      _G.Enum.SpellBookSpellBank = nil
      AssertRefused("petaction", "no bank")
      AssertRefused("flyout", "no bank")
      _G.Enum.SpellBookSpellBank = bank
      _G.C_EquipmentSet.GetEquipmentSetID = function() end
      AssertRefused("equipmentset", "no set ID")
      _G.C_EquipmentSet.GetEquipmentSetID = nil
      AssertRefused("equipmentset", "no ID function")
    end)

    it("the right type with another ID isn't the held thing", function()
      _G.C_SpellBook.PickupSpellBookItem = function() wow.cursor = { kind = "petaction", id = 901, bookSlot = 2 } end
      AssertRefused("petaction", "another pet action")
      _G.C_EquipmentSet.PickupEquipmentSet = function() wow.cursor = { kind = "equipmentset", id = "Heal" } end
      AssertRefused("equipmentset", "another set")
    end)

    it("PutOn: gone with the target unchanged when the thing isn't there any more", function()
      local target = { type = "spell", id = 100, texture = 500 }
      local function AssertGone(thing, what)
        wow.actions[TO] = Copy(target)
        local ok, why, text = A.PutOn(thing, TO)
        assert.is_false(ok, what)
        assert.equal("gone", why, what)
        assert.is_string(text)
        assert.same(target, wow.actions[TO])
        assert.is_nil(wow.cursor)
        for _, call in ipairs(wow.actionCalls) do assert.not_equal("PlaceAction", call.kind) end
      end
      local thing = Take("petaction")
      local pets = wow.spellbook.pet
      wow.spellbook.pet = {}
      AssertGone(thing, "pet dismissed")
      wow.spellbook.pet = { pets[2], pets[1] }
      AssertGone(thing, "pet book moved")
      thing = Take("flyout")
      table.insert(wow.spellbook.lines[1].items, 1, { spellID = 102, name = "New" })
      AssertGone(thing, "book moved")
      thing = Take("equipmentset")
      wow.equipmentSets[3].name = "Tank 2"
      AssertGone(thing, "set renamed")
      wow.equipmentSets = {}
      AssertGone(thing, "set deleted")
      thing = Take("spell")
      wow.spells[100] = nil
      AssertGone(thing, "spell unlearned")
      wow.macros.character = {}
      AssertGone(A.RingThing(ringIndex) or { kind = "macro", arg = ringIndex, name = names.macro, ringID = "Food" },
        "macro deleted")
    end)

    it("a macro whose index moved is found, and an account macro like it isn't used", function()
      local thing = Take("macro")
      CreateMacro("A first one", 1, "", true)
      wow.actionCalls = {}
      local index = GetMacroIndexByName("Mount up")
      assert.not_equal(plainIndex, index)
      assert.is_true(A.PutOn(thing, TO))
      assert.equal(index, wow.actionCalls[2].arg)
      assert.equal("Mount up", (GetMacroInfo(wow.actions[TO].id)))
      CreateMacro("Mount up", 1, "/cast Horse", false)
      assert.is_true(A.PutOn(thing, FROM))
      assert.equal(index, wow.actions[FROM].id)
    end)

    describe("macros that share a name", function()
      local function Macro(name, body) return { name = name, icon = 1, body = body, perCharacter = true } end

      -- The list is set directly: the stub's sort doesn't keep the order of equal names.
      local function SetMacros(...) wow.macros.character = { ... } end

      -- Takes "Same" /second off, from index 122.
      local function TakeSecond()
        SetMacros(Macro("Same", "/first"), Macro("Same", "/second"))
        wow.actions[FROM] = { type = "macro", id = 122 }
        local thing = A.TakeOff(FROM)
        assert.equal(122, thing.arg)
        assert.equal("/second", thing.body)
        return thing
      end

      it("the held one is placed after the list shifts, not its twin at the saved index", function()
        local thing = TakeSecond()
        SetMacros(Macro("A new one", "/new"), Macro("Same", "/first"), Macro("Same", "/second"))
        assert.is_true(A.PutOn(thing, TO))
        assert.equal(123, wow.actions[TO].id)
        assert.equal("/second", (select(3, GetMacroInfo(wow.actions[TO].id))))
      end)

      it("gone when the held one is deleted, also with its twin at the saved index", function()
        local thing = TakeSecond()
        for _, shifted in ipairs({ false, true }) do
          if shifted then
            SetMacros(Macro("A new one", "/new"), Macro("Same", "/first"))
          else
            SetMacros(Macro("Same", "/first"))
          end
          wow.actions[TO] = { type = "spell", id = 100 }
          local ok, why = A.PutOn(thing, TO)
          assert.is_false(ok)
          assert.equal("gone", why)
          assert.same({ type = "spell", id = 100 }, wow.actions[TO])
          assert.is_nil(wow.cursor)
        end
      end)

      it("with the same body too, the saved index is kept if it's one of them, else nothing is placed", function()
        local thing = TakeSecond()
        SetMacros(Macro("Same", "/second"), Macro("Same", "/second"), Macro("Same", "/second"))
        assert.is_true(A.PutOn(thing, TO))
        assert.equal(122, wow.actions[TO].id)
        SetMacros(Macro("Same", "/second"), Macro("Same", "/first"), Macro("Same", "/second"))
        local ok, why = A.PutOn(thing, FROM)
        assert.is_false(ok)
        assert.equal("gone", why)
      end)

      it("a macro whose body can't be read isn't held", function()
        _G.GetMacroInfo = function() return "Same", 1 end
        wow.actions[FROM] = { type = "macro", id = plainIndex }
        assert.same({ nil, CANT_MOVE }, { A.TakeOff(FROM) })
        assert.same({ type = "macro", id = plainIndex }, wow.actions[FROM])
        _G.GetMacroInfo = function() return names.macro, 1 end
        assert.is_nil(A.RingThing(ringIndex))
      end)
    end)

    it("PutOn: failed when nothing was placed, also over another action", function()
      local thing = Take("spell")
      wow.placeActionFails = true
      local text = "Couldn't place Fireball on that slot."
      assert.same({ false, "failed", text }, { A.PutOn(thing, TO) })
      wow.actions[TO] = { type = "item", id = 200 }
      assert.same({ false, "failed", text }, { A.PutOn(thing, TO) })
      assert.equal("item", wow.actions[TO].type)
      assert.is_nil(wow.cursor)
      assert.same({ false, "failed", "Couldn't place Ring Food on that slot." },
        { A.PutOn(A.RingThing(ringIndex), TO) })
      _G.PlaceAction = function() error("blocked") end
      assert.same({ false, "failed", text }, { A.PutOn(thing, TO) })
      assert.is_nil(wow.cursor)
    end)

    it("PutOn onto the same action succeeds", function()
      local thing = Take("spell")
      wow.actions[TO] = { type = "spell", id = 100, texture = 500 }
      assert.is_true(A.PutOn(thing, TO))
      assert.equal(100, wow.actions[TO].id)
    end)

    it("names and icons: the slot's, else Blizzard's source, else Unknown and no icon", function()
      local function Shown(kind)
        local thing = Take(kind)
        return { thing.name, thing.icon }
      end
      wow.spells[900] = { name = "Another spell" } -- a pet action's ID isn't a spell's: the book wins
      assert.same({ "Bite", 800 }, Shown("petaction"))
      _G.C_ActionBar.GetActionTexture = nil
      _G.GetFlyoutInfo, _G.C_Flyout = nil, nil
      assert.same({ "Bite", 800 }, Shown("petaction"))
      assert.same({ "Blessings", 700 }, Shown("flyout"))
      assert.same({ "Tank", 750 }, Shown("equipmentset"))
      for _, fake in ipairs({ function() end, function() error("boom") end, function() return "text" end }) do
        _G.C_SpellBook.GetSpellBookItemInfo = fake
        _G.C_EquipmentSet.GetEquipmentSetInfo = fake
        -- The stub's cursor and pickups read the book too, so these answer by hand.
        _G.GetCursorInfo = function()
          local cursor = wow.cursor
          if not cursor then return end
          if cursor.kind == "petaction" then return "petaction", 900, 2 end
          if cursor.kind == "flyout" then return "flyout", 84, nil, 3 end
          return cursor.kind, cursor.id
        end
        _G.C_SpellBook.PickupSpellBookItem = function(_, bank)
          wow.cursor = bank == 1 and { kind = "petaction", id = 900 } or { kind = "flyout", id = 84 }
        end
        local pet, flyout, set = Shown("petaction"), Shown("flyout"), Shown("equipmentset")
        assert.same({ "Another spell" }, pet)
        assert.same({ "Unknown" }, flyout)
        assert.equal("Tank", set[1]) -- the set's name is what's held, so it's always known
      end
    end)

    it("a secret icon is left out", function()
      _G.issecretvalue = function(value) return value == SECRET end
      _G.C_ActionBar.GetActionTexture = function() return SECRET end
      assert.is_nil(Take("spell").icon)
      wow.actions[FROM] = Copy(CASES.spell.action)
      assert.is_nil(A.ThingAt(FROM).icon)
    end)

    it("Empty clears the slot, and says when it stays", function()
      wow.actions[FROM] = { type = "spell", id = 100 }
      assert.is_true(A.Empty(FROM))
      assert.same({ "ClearCursor", "PickupAction " .. FROM, "ClearCursor" }, Calls())
      assert.is_nil(wow.actions[FROM])
      assert.is_nil(wow.cursor)
      wow.actions[FROM] = { type = "spell", id = 100 }
      _G.PickupAction = function() error("blocked") end
      assert.is_false((A.Empty(FROM)))
    end)

    it("combat, an invalid slot or a missing API: no cursor or action call", function()
      local thing = Take("spell")
      local function AssertAll(slot, text)
        assert.same({ nil, text }, { A.TakeOff(slot) })
        assert.same({ false, "failed", text }, { A.PutOn(thing, slot) })
        assert.same({ false, text }, { A.Empty(slot) })
        NoActionCalls()
        assert.same({}, wow.blocked)
      end
      for _, slot in ipairs({ 0, 1, 156, 241, 157.5, "157", -1 }) do AssertAll(slot, "That slot can't be changed.") end
      AssertAll(nil, "That slot can't be changed.")
      wow.actions[FROM] = Copy(CASES.spell.action)
      wow.inCombat = true
      AssertAll(FROM, "You can't do that while in combat.")
      wow.inCombat = false
      for _, name in ipairs({ "GetCursorInfo", "PlaceAction", "PickupAction", "GetActionInfo", "C_GamepadUI" }) do
        local real = _G[name]
        _G[name] = nil
        AssertAll(FROM, A.UNAVAILABLE_TEXT)
        _G[name] = real
      end
      assert.same(CASES.spell.action, wow.actions[FROM])
    end)

    it("pet and keyboard slots are refused even when the client's check accepts them", function()
      local thing = Take("spell")
      _G.C_GamepadUI.IsValidGamepadActionStorageSlotIndex = function() return true end
      local INVALID = "That slot can't be changed."
      local function AssertNoChange(slot)
        wow.actions[slot] = Copy(CASES.spell.action)
        assert.same({ nil, INVALID }, { A.TakeOff(slot) })
        assert.same({ false, "failed", INVALID }, { A.PutOn(thing, slot) })
        assert.same({ false, INVALID }, { A.Empty(slot) })
        assert.same(CASES.spell.action, wow.actions[slot])
        NoActionCalls()
      end
      for _, slot in ipairs({ 1, 11, 18, 19, 156 }) do AssertNoChange(slot) end
      wow.gamepadFirstPetSlot = 500
      for slot = 500, 507 do AssertNoChange(slot) end
      _G.Constants.GamepadActionBarConstants = nil -- the known size is used
      AssertNoChange(507)
      for _, slot in ipairs({ FIRST, 300, 499, 508 }) do -- 300: a stance bar's
        assert.is_true(A.PutOn(thing, slot))
        assert.is_true(A.Empty(slot))
      end
      wow.actionCalls = {}

      -- Unknown numbers can't rule a slot out, so nothing is changed.
      _G.issecretvalue = function(value) return value == SECRET end
      for _, key in ipairs({ "GetFirstGamepadPetActionStorageSlotIndex", "GetFirstGamepadActionStorageSlotIndex" }) do
        local real = _G.C_GamepadUI[key]
        for _, fake in ipairs({ function() end, function() error("boom") end, function() return SECRET end,
          function() return "11" end, function() return 0 end }) do
          _G.C_GamepadUI[key] = fake
          AssertNoChange(300)
        end
        _G.C_GamepadUI[key] = real
      end
      _G.C_GamepadUI.GetFirstGamepadPetActionStorageSlotIndex = nil
      AssertNoChange(300)
    end)

    it("UnbindRefusal: a pet action with the pet bar up, and flyout 253", function()
      local pet, flyout = Take("petaction"), Take("flyout")
      local text = "That action can't be unbound."
      assert.is_nil(A.UnbindRefusal(pet))
      assert.is_nil(A.UnbindRefusal(flyout))
      assert.is_nil(A.UnbindRefusal(A.RingThing(ringIndex)))
      wow.petHasActionBar = true
      assert.equal(text, A.UnbindRefusal(pet))
      assert.is_nil(A.UnbindRefusal(flyout))
      wow.actions[FROM] = { type = "flyout", id = 253 }
      assert.equal(text, A.UnbindRefusal(A.TakeOff(FROM)))
      _G.ERR_GAMEPAD_CANNOT_CLEAR_ACTION = "Blizzard's line."
      assert.equal("Blizzard's line.", A.UnbindRefusal(pet))
      _G.ERR_GAMEPAD_CANNOT_CLEAR_ACTION = nil
      _G.PetHasActionBar = function() error("boom") end
      assert.is_nil(A.UnbindRefusal(pet))
      _G.PetHasActionBar = nil
      assert.is_nil(A.UnbindRefusal(pet))
    end)

    describe("ResolvePress", function()
      local bar

      before_each(function()
        bar = wow.MakeGamepadActionBar()
        wow.AllowBarReads()
      end)

      it("uses the active bar's slot, whatever the triggers say", function()
        assert.equal(Slot(1, 2), A.ResolvePress(2, false, false))
        wow.SetGamepadActiveBar("Right")
        wow.SetGamepadPage(3)
        assert.equal(Slot(3, 24), A.ResolvePress(8, false, false))
        NoActionCalls()
      end)

      it("takes a stance bar's slot when the client accepts it", function()
        bar.buttons.Stance.Right[1]:SetID(300)
        wow.SetGamepadActiveBar("Stance")
        assert.same({ nil, "Blizzard doesn't allow changing Interact (X)." }, { A.ResolvePress(5) })
        _G.C_GamepadUI.IsValidGamepadActionStorageSlotIndex = function(slot) return slot == 300 end
        assert.equal(300, A.ResolvePress(5))
      end)

      it("falls back to the triggers and page when the slot can't be read", function()
        bar.unit.faults.GetActiveBar = function() return nil end
        wow.SetGamepadPage(2)
        for index = 1, 8 do
          assert.equal(Slot(2, index + 8), A.ResolvePress(index, true, false))
          assert.equal(Slot(2, index + 16), A.ResolvePress(index, false, true))
          assert.equal(Slot(2, index + 24), A.ResolvePress(index, true, true))
        end
        assert.equal(Slot(2, 4), A.ResolvePress(4))
        assert.same({ nil, "Blizzard doesn't allow changing Jump (A)." }, { A.ResolvePress(8) })
        wow.SetGamepadPage(4)
        assert.same({ nil, "That slot can't be changed." }, { A.ResolvePress(1) })
        _G.GamepadMainActionBarFrame = nil
        assert.same({ nil, "That slot can't be changed." }, { A.ResolvePress(1) })
      end)

      it("a slot read as 0 is locked, not worked out from the triggers", function()
        for i, name in ipairs({ "Interact (X)", "Inspect (Y)", "Back (B)", "Jump (A)" }) do
          assert.same({ nil, "Blizzard doesn't allow changing " .. name .. "." }, { A.ResolvePress(i + 4) })
        end
      end)

      it("the possess bar's pet slot numbers are refused, whatever the client's check says", function()
        for _, accepts in ipairs({ false, true }) do
          if accepts then _G.C_GamepadUI.IsValidGamepadActionStorageSlotIndex = function() return true end end
          for _, firstPet in ipairs({ 11, 500 }) do -- below and above the gamepad's own slots
            wow.gamepadFirstPetSlot = firstPet
            wow.AllowBarReads()
            wow.SetGamepadActiveBar("Possess")
            for index = 1, 8 do
              local slot, text = A.ResolvePress(index, true)
              assert.is_nil(slot)
              assert.equal("That slot can't be changed.", text)
            end
          end
        end
        NoActionCalls()
      end)

      it("a slot the client rejects and a bad index are refused", function()
        wow.invalidActionSlots[Slot(1, 1)] = true
        assert.same({ nil, "That slot can't be changed." }, { A.ResolvePress(1) })
        assert.same({ nil, "That slot can't be changed." }, { A.ResolvePress(9) })
        assert.same({ nil, "That slot can't be changed." }, { A.ResolvePress(nil) })
      end)
    end)
  end)

  describe("ShowError (spec 016 AC16, spec 032 AC1)", function()
    local RED = { text = "Nope.", r = 1, g = 0.125, b = 0.125, a = 1, external = true }

    it("adds red text through AddExternalErrorMessage", function()
      A.ShowError("Nope.")
      assert.same({ RED }, wow.uiErrors)
      assert.same({}, wow.chat)
    end)

    it("falls back to red AddMessage without AddExternalErrorMessage", function()
      _G.UIErrorsFrame.AddExternalErrorMessage = nil
      A.ShowError("Nope.")
      assert.same({ { text = "Nope.", r = 1, g = 0.125, b = 0.125 } }, wow.uiErrors)
      assert.same({}, wow.chat)
    end)

    it("falls back to red AddMessage when AddExternalErrorMessage raises", function()
      _G.UIErrorsFrame.AddExternalErrorMessage = function() error("boom") end
      A.ShowError("Nope.")
      assert.same({ { text = "Nope.", r = 1, g = 0.125, b = 0.125 } }, wow.uiErrors)
      assert.same({}, wow.chat)
    end)

    it("falls back to chat when both methods raise", function()
      _G.UIErrorsFrame = {
        AddExternalErrorMessage = function() error("boom") end,
        AddMessage = function() error("boom") end,
      }
      A.ShowError("Both.")
      assert.equal(1, #wow.chat)
      assert.truthy(wow.chat[1]:find("Both.", 1, true))
    end)

    it("falls back to chat without the frame, with a non-table frame, or with no colour for AddMessage", function()
      _G.UIErrorsFrame = nil
      A.ShowError("One.")
      _G.UIErrorsFrame = "frame"
      A.ShowError("Two.")
      _G.UIErrorsFrame = { AddMessage = function() error("not reached") end }
      _G.RED_FONT_COLOR = nil
      A.ShowError("Three.")
      assert.equal(3, #wow.chat)
      assert.truthy(wow.chat[1]:find("One.", 1, true))
      assert.truthy(wow.chat[2]:find("Two.", 1, true))
      assert.truthy(wow.chat[3]:find("Three.", 1, true))
      assert.same({}, wow.uiErrors)
    end)

    it("ignores a non-string, also with no UIErrorsFrame", function()
      A.ShowError(nil)
      A.ShowError(5)
      A.ShowError({ "x" })
      _G.UIErrorsFrame = nil
      A.ShowError(nil)
      A.ShowError(5)
      A.ShowError({ "x" })
      assert.same({}, wow.uiErrors)
      assert.same({}, wow.chat)
    end)
  end)
end)
