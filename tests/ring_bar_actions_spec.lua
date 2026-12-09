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

  local function Kinds()
    local out = {}
    for i, call in ipairs(wow.actionCalls) do out[i] = call.kind end
    return out
  end

  -- AC1: every PickupMacro is directly preceded by ClearCursor and followed by PlaceAction then
  -- ClearCursor.
  local function AssertPlaceSequence()
    local calls = wow.actionCalls
    for i, call in ipairs(calls) do
      if call.kind == "PickupMacro" then
        assert.equal("ClearCursor", calls[i - 1] and calls[i - 1].kind)
        assert.equal("PlaceAction", calls[i + 1] and calls[i + 1].kind)
        assert.equal("ClearCursor", calls[i + 2] and calls[i + 2].kind)
      end
    end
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

  describe("StorageSlot and IsPlaceable", function()
    it("use the client's first slot and Blizzard's math for every bindable slot", function()
      for page = 1, 3 do
        for id = 1, 32 do
          if id < 5 or id > 8 then
            assert.equal(Slot(page, id), A.StorageSlot(page, id))
            assert.is_true(A.IsPlaceable(page, id))
          end
        end
      end
      wow.gamepadFirstSlot = 1
      assert.equal(1, A.StorageSlot(1, 1))
      assert.equal(84, A.StorageSlot(3, 32))
    end)

    it("reserved IDs, page 4 and bad input have no slot and aren't placeable", function()
      for _, args in ipairs({ { 1, 5 }, { 1, 8 }, { 2, 6 }, { 4, 1 }, { 0, 1 }, { 1, 0 }, { 1, 33 },
        { 1.5, 1 }, { 1, "1" } }) do
        assert.is_nil(A.StorageSlot(args[1], args[2]))
        assert.is_false(A.IsPlaceable(args[1], args[2]))
      end
    end)

    it("AC2a: a storage slot the client rejects makes a bindable slot locked", function()
      wow.invalidActionSlots[Slot(2, 10)] = true
      assert.is_false(A.IsPlaceable(2, 10))
      assert.is_true(A.IsPlaceable(1, 10))
      assert.equal(Slot(2, 10), A.StorageSlot(2, 10))
    end)

    it("reads Constants.GamepadActionBarConstants, with the known values when it's missing", function()
      _G.Constants.GamepadActionBarConstants.NUM_RESERVED_SLOTS_PER_GAMEPAD_ACTION_BAR_PAGE_UNIT = 0
      -- 0 isn't a positive integer: the known value 4 stays.
      assert.equal(Slot(2, 9), A.StorageSlot(2, 9))
      _G.Constants = nil
      assert.equal(Slot(3, 25), A.StorageSlot(3, 25))
    end)

    it("is nil / false when C_GamepadUI is missing, raises or answers a secret", function()
      _G.C_GamepadUI = nil
      assert.is_nil(A.StorageSlot(1, 1))
      assert.is_false(A.IsPlaceable(1, 1))
      wow.InstallActionBar()
      _G.C_GamepadUI.GetFirstGamepadActionStorageSlotIndex = function() error("boom") end
      assert.is_nil(A.StorageSlot(1, 1))
      assert.is_false(A.IsPlaceable(1, 1))
      wow.InstallActionBar()
      local secret = setmetatable({}, {})
      _G.issecretvalue = function(v) return v == secret end
      _G.C_GamepadUI.IsValidGamepadActionStorageSlotIndex = function() return secret end
      assert.is_false(A.IsPlaceable(1, 1))
      _G.C_GamepadUI.IsValidGamepadActionStorageSlotIndex = function() error("boom") end
      assert.is_false(A.IsPlaceable(1, 1))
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

  describe("SlotInfo (AC3 data)", function()
    it("an empty slot", function()
      local info = A.SlotInfo(1, 1, ringIndex)
      assert.is_true(info.empty)
      assert.is_nil(info.name)
      assert.is_nil(info.icon)
      assert.is_false(info.isThisRing)
      assert.equal(Slot(1, 1), info.storageSlot)
    end)

    it("a spell, an item and a plain macro: icon and name, no ring", function()
      wow.spells[100] = { name = "Fireball", icon = 500 }
      wow.items[200] = { name = "Bread", icon = 600 }
      wow.actions[Slot(1, 1)] = { type = "spell", id = 100, texture = 500 }
      wow.actions[Slot(1, 2)] = { type = "item", id = 200, texture = 600 }
      wow.actions[Slot(1, 3)] = { type = "macro", id = plainIndex }
      local spell, item, macro = A.SlotInfo(1, 1, ringIndex), A.SlotInfo(1, 2, ringIndex), A.SlotInfo(1, 3, ringIndex)
      assert.same({ false, "spell", 100, 500, "Fireball" }, { spell.empty, spell.actionType, spell.actionID, spell.icon,
        spell.name })
      assert.same({ false, "item", 200, 600, "Bread" }, { item.empty, item.actionType, item.actionID, item.icon,
        item.name })
      assert.equal("Mount up", macro.name)
      assert.equal(33, macro.icon)
      for _, info in ipairs({ spell, item, macro }) do
        assert.is_nil(info.ringID)
        assert.is_false(info.isThisRing)
      end
    end)

    it("marks this ring's macro and other ring macros", function()
      wow.actions[Slot(2, 9)] = { type = "macro", id = ringIndex }
      wow.actions[Slot(2, 10)] = { type = "macro", id = otherIndex }
      local this, other = A.SlotInfo(2, 9, ringIndex), A.SlotInfo(2, 10, ringIndex)
      assert.is_true(this.isThisRing)
      assert.equal("Food", this.ringID)
      assert.equal(names.macro, this.name)
      assert.is_false(other.isThisRing)
      assert.equal("2", other.ringID)
      -- Without a ring index nothing is "this ring", ring IDs still show.
      assert.is_false(A.SlotInfo(2, 9).isThisRing)
      assert.equal("Food", A.SlotInfo(2, 9).ringID)
    end)

    it("a macro showing a spell: the second value is the spell ID, never read as a macro index", function()
      -- The player's own macro shows a spell whose ID happens to equal the ring macro's index.
      wow.actions[Slot(1, 1)] = { type = "macro", id = plainIndex, subType = "spell", spellID = ringIndex }
      local info = A.SlotInfo(1, 1, ringIndex)
      assert.equal("Mount up", info.name)
      assert.equal(ringIndex, info.actionID)
      assert.equal("spell", info.subType)
      assert.is_nil(info.macroIndex)
      assert.is_nil(info.ringID)
      assert.is_false(info.isThisRing)
      assert.same({ false, nil, A.NOT_A_RING_SLOT_TEXT }, { A.Remove(1, 1) })
      assert.same({}, wow.actionCalls)
      assert.is_not_nil(wow.actions[Slot(1, 1)])
      assert.equal(1, A.FirstPageWithRing(ringIndex))
    end)

    it("a ring macro showing a spell is still known by its name, and can be removed", function()
      wow.actions[Slot(1, 1)] = { type = "macro", id = ringIndex, subType = "spell", spellID = 4242 }
      local info = A.SlotInfo(1, 1, ringIndex)
      assert.equal(names.macro, info.name)
      assert.equal("Food", info.ringID)
      assert.is_true(info.isThisRing)
      assert.is_false(A.SlotInfo(1, 1, otherIndex).isThisRing)
      assert.same({ true, "Food" }, { A.Remove(1, 1) })
    end)

    it("without GetActionText a macro name comes from a trusted index only", function()
      _G.C_ActionBar.GetActionText = nil
      wow.actions[Slot(1, 1)] = { type = "macro", id = ringIndex }
      wow.actions[Slot(1, 2)] = { type = "macro", id = ringIndex, subType = "spell", spellID = plainIndex }
      local trusted, untrusted = A.SlotInfo(1, 1, ringIndex), A.SlotInfo(1, 2, ringIndex)
      assert.equal(names.macro, trusted.name)
      assert.is_true(trusted.isThisRing)
      assert.equal("Unknown", untrusted.name)
      assert.is_nil(untrusted.ringID)
      assert.is_false(untrusted.isThisRing)
      assert.is_true(A.Place(ringIndex, 1, 3))
    end)

    it("a GetActionText that raises, answers a secret or an empty string falls back", function()
      local secret = setmetatable({}, {})
      _G.issecretvalue = function(v) return v == secret end
      wow.actions[Slot(1, 1)] = { type = "macro", id = ringIndex }
      for _, answer in ipairs({ function() error("boom") end, function() return secret end,
        function() return "" end }) do
        _G.C_ActionBar.GetActionText = answer
        assert.equal(names.macro, A.SlotInfo(1, 1, ringIndex).name)
      end
    end)

    it("the slot name wins over the index: a macro index that now names another macro isn't this ring", function()
      wow.actions[Slot(1, 1)] = { type = "macro", id = ringIndex }
      _G.C_ActionBar.GetActionText = function() return "Mount up" end
      local info = A.SlotInfo(1, 1, ringIndex)
      assert.equal("Mount up", info.name)
      assert.is_nil(info.ringID)
      assert.is_false(info.isThisRing)
    end)

    it("a deleted macro (index 0) shows the placeholder", function()
      wow.actions[Slot(1, 1)] = { type = "macro", id = 0 }
      local info = A.SlotInfo(1, 1, ringIndex)
      assert.equal("Unknown", info.name)
      assert.is_nil(info.macroIndex)
      assert.is_nil(info.ringID)
    end)

    it("uncached names show a placeholder (Blizzard's UNKNOWN when it is a string)", function()
      wow.items[200] = { name = "Bread", icon = 600, cached = false }
      wow.actions[Slot(1, 1)] = { type = "item", id = 200 }
      wow.actions[Slot(1, 2)] = { type = "spell", id = 999 }
      wow.actions[Slot(1, 3)] = { type = "flyout", id = 3 }
      wow.actions[Slot(1, 4)] = { type = "macro", id = 140 } -- no macro there any more
      for id = 1, 4 do
        assert.equal("Unknown", A.SlotInfo(1, id).name)
        assert.is_false(A.SlotInfo(1, id).empty)
      end
      _G.UNKNOWN = "Inconnu"
      assert.equal("Inconnu", A.SlotInfo(1, 1).name)
    end)

    it("a secret action counts as occupied and unknown, never compared", function()
      local secret = setmetatable({}, {})
      _G.issecretvalue = function(v) return v == secret end
      _G.GetActionInfo = function() return secret, secret end
      local info = A.SlotInfo(1, 1, ringIndex)
      assert.is_false(info.empty)
      assert.equal("Unknown", info.name)
      assert.is_nil(info.ringID)
      assert.is_false(info.isThisRing)
    end)

    it("a GetActionInfo that raises reads as empty", function()
      _G.GetActionInfo = function() error("boom") end
      assert.is_true(A.SlotInfo(1, 1).empty)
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
          assert.equal(name, A.SlotInfo(1, id).name, id)
        end
        assert.equal("flyout", A.SlotInfo(1, 1).actionType)
        assert.equal(84, A.SlotInfo(1, 1).actionID)
      end)

      it("a flyout falls back to C_Flyout.GetFlyoutInfo, a pet to GetPetInfoTableByPetID", function()
        _G.GetFlyoutInfo = nil
        assert.equal("Blessings", A.SlotInfo(1, 1).name)
        _G.GetFlyoutInfo = function() error("boom") end
        assert.equal("Blessings", A.SlotInfo(1, 1).name)
        _G.GetFlyoutInfo = function() return "" end
        assert.equal("Blessings", A.SlotInfo(1, 1).name)
        rawset(_G.C_PetJournal, "GetPetInfoByPetID", nil)
        assert.equal("Cat", A.SlotInfo(1, 3).name)
        assert.equal("Whiskers", A.SlotInfo(1, 4).name)
      end)

      it("a missing API, an unknown ID or a raising lookup shows Unknown", function()
        _G.GetFlyoutInfo, _G.C_Flyout, _G.C_MountJournal, _G.C_PetJournal = nil, nil, nil, nil
        _G.C_TransmogOutfitInfo, _G.C_EquipmentSet = {}, nil
        for _, id in ipairs({ 1, 2, 3, 4, 9, 10 }) do
          assert.equal("Unknown", A.SlotInfo(1, id).name, id)
          assert.is_false(A.SlotInfo(1, id).empty)
        end
        wow.InstallActionBar()
        wow.actions[Slot(1, 11)] = { type = "flyout", id = 85 }
        assert.equal("Unknown", A.SlotInfo(1, 11).name)
        _G.GetFlyoutInfo = function() error("boom") end
        _G.C_Flyout.GetFlyoutInfo = function() error("boom") end
        _G.C_TransmogOutfitInfo.GetOutfitInfo = function() return "not a table" end
        assert.equal("Unknown", A.SlotInfo(1, 1).name)
        assert.equal("Unknown", A.SlotInfo(1, 9).name)
      end)

      it("an equipment set's string ID is its name (not looked up); an empty one is Unknown", function()
        local calls = 0
        _G.C_EquipmentSet.GetEquipmentSetInfo = function() calls = calls + 1 return "Other" end
        wow.actions[Slot(1, 10)] = { type = "equipmentset", id = "Tank" }
        assert.equal("Tank", A.SlotInfo(1, 10).name)
        wow.actions[Slot(1, 10)] = { type = "equipmentset", id = "" }
        assert.equal("Unknown", A.SlotInfo(1, 10).name)
        assert.equal(0, calls)
      end)

      it("outfit ID 0 is named by the clear transmog spell; Unknown without the constant or the spell", function()
        local outfitCalls = 0
        _G.C_TransmogOutfitInfo.GetOutfitInfo = function() outfitCalls = outfitCalls + 1 return { name = "X" } end
        wow.actions[Slot(1, 9)] = { type = "outfit", id = 0 }
        assert.equal("Unknown", A.SlotInfo(1, 9).name)
        _G.Constants.TransmogOutfitDataConsts = { CLEAR_TRANSMOG_OUTFIT_MANUAL_SPELL_ID = 1247917 }
        assert.equal("Unknown", A.SlotInfo(1, 9).name)
        wow.spells[1247917] = { name = "Clear Transmog" }
        assert.equal("Clear Transmog", A.SlotInfo(1, 9).name)
        _G.Constants.TransmogOutfitDataConsts = { CLEAR_TRANSMOG_OUTFIT_MANUAL_SPELL_ID = "1247917" }
        assert.equal("Unknown", A.SlotInfo(1, 9).name)
        _G.Constants.TransmogOutfitDataConsts = "bad"
        assert.equal("Unknown", A.SlotInfo(1, 9).name)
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
        assert.equal("Unknown", A.SlotInfo(1, 11).name)
        for _, id in ipairs({ 1, 2, 3, 4, 9, 10 }) do
          assert.equal("Unknown", A.SlotInfo(1, id).name, id)
        end
      end)
    end)

    it("locked slots return their action and button and read nothing", function()
      local reads = 0
      local get = _G.GetActionInfo
      _G.GetActionInfo = function(...) reads = reads + 1 return get(...) end
      local expected = { [5] = { "Interact", "X" }, [6] = { "Inspect", "Y" }, [7] = { "Back", "B" },
        [8] = { "Jump", "A" } }
      for id, want in pairs(expected) do
        assert.same({ locked = true, lockedName = want[1], button = want[2] }, A.SlotInfo(1, id, ringIndex))
      end
      _G.BINDING_NAME_JUMP = "Saut"
      assert.equal("Saut", A.SlotInfo(2, 8).lockedName)
      wow.invalidActionSlots[Slot(3, 12)] = true
      assert.same({ locked = true, lockedName = "Locked", button = "D-pad Down" }, A.SlotInfo(3, 12))
      assert.equal(0, reads)
    end)

    it("every slot is locked when C_GamepadUI is missing; nil for an ID outside 1-32", function()
      _G.C_GamepadUI = nil
      assert.is_true(A.SlotInfo(1, 1).locked)
      assert.is_nil(A.SlotInfo(1, 33))
      assert.is_nil(A.SlotInfo(1, "1"))
    end)
  end)

  describe("FirstPageWithRing (AC10 data)", function()
    it("is 1 when the ring isn't on the bar", function()
      wow.actions[Slot(2, 1)] = { type = "macro", id = otherIndex }
      assert.equal(1, A.FirstPageWithRing(ringIndex))
    end)

    it("is the first page holding this ring's macro", function()
      wow.actions[Slot(3, 2)] = { type = "macro", id = ringIndex }
      assert.equal(3, A.FirstPageWithRing(ringIndex))
      wow.actions[Slot(2, 30)] = { type = "macro", id = ringIndex }
      assert.equal(2, A.FirstPageWithRing(ringIndex))
    end)

    it("skips a ring macro on a slot the client rejects; 1 for a non-number index", function()
      wow.actions[Slot(2, 1)] = { type = "macro", id = ringIndex }
      wow.invalidActionSlots[Slot(2, 1)] = true
      assert.equal(1, A.FirstPageWithRing(ringIndex))
      assert.equal(1, A.FirstPageWithRing("x"))
      assert.equal(1, A.FirstPageWithRing(nil))
    end)
  end)

  describe("Place", function()
    local changed

    before_each(function()
      changed = {}
      local frame = CreateFrame("Frame")
      frame:RegisterEvent("ACTIONBAR_SLOT_CHANGED")
      frame:SetScript("OnEvent", function(_, _, slot) changed[#changed + 1] = slot end)
    end)

    it("AC1/AC6: an empty slot gets the macro with exactly clear, pick up, place, clear", function()
      assert.same({ true }, { A.Place(ringIndex, 2, 9) })
      assert.same({ "ClearCursor", "PickupMacro", "PlaceAction", "ClearCursor" }, Kinds())
      assert.equal(ringIndex, wow.actionCalls[2].arg)
      assert.equal(Slot(2, 9), wow.actionCalls[3].arg)
      assert.same({ type = "macro", id = ringIndex }, wow.actions[Slot(2, 9)])
      assert.is_nil(wow.cursor)
      assert.same({ Slot(2, 9) }, changed)
      AssertPlaceSequence()
      assert.same({}, wow.chat)
    end)

    it("AC1: a cursor the player held is dropped first", function()
      PickupMacro(plainIndex)
      wow.actionCalls = {}
      assert.is_true(A.Place(ringIndex, 1, 1))
      assert.is_nil(wow.cursor)
      AssertPlaceSequence()
    end)

    it("AC7: an occupied slot is replaced; the spell, item and macro themselves stay", function()
      wow.spells[100] = { name = "Fireball", icon = 500 }
      wow.items[200] = { name = "Bread", icon = 600 }
      wow.actions[Slot(1, 1)] = { type = "spell", id = 100, texture = 500 }
      wow.actions[Slot(1, 2)] = { type = "item", id = 200, texture = 600 }
      wow.actions[Slot(1, 3)] = { type = "macro", id = plainIndex }
      local macrosBefore = #wow.macros.character
      for id = 1, 3 do
        assert.is_true(A.Place(ringIndex, 1, id))
        assert.same({ type = "macro", id = ringIndex }, wow.actions[Slot(1, id)])
        assert.is_nil(wow.cursor)
      end
      assert.equal("Fireball", wow.spells[100].name)
      assert.equal("Bread", wow.items[200].name)
      assert.equal(macrosBefore, #wow.macros.character)
      assert.equal("Mount up", (GetMacroInfo(plainIndex)))
      assert.same({}, wow.macroCalls)
      AssertPlaceSequence()
    end)

    it("AC6/AC7: a failed place returns Blizzard's failure text, else Sofabound's, and clears the cursor", function()
      wow.placeActionFails = true
      local ok, text = A.Place(ringIndex, 1, 1)
      assert.is_false(ok)
      assert.equal("Couldn't place Ring Food on that slot.", text)
      assert.is_nil(wow.cursor)
      assert.is_nil(wow.actions[Slot(1, 1)])
      AssertPlaceSequence()
      assert.equal("ClearCursor", wow.actionCalls[#wow.actionCalls].kind)
      _G.GAMEPAD_BIND_FAILURE_GENERIC_FAIL = "Unable to bind action."
      assert.same({ false, "Unable to bind action." }, { A.Place(ringIndex, 1, 1) })
      _G.GAMEPAD_BIND_FAILURE_GENERIC_FAIL = 5
      assert.same({ false, "Couldn't place Ring Food on that slot." }, { A.Place(ringIndex, 1, 1) })
    end)

    it("a PlaceAction that raises fails with the cursor cleared", function()
      _G.PlaceAction = function() error("blocked") end
      local ok, text = A.Place(ringIndex, 1, 1)
      assert.is_false(ok)
      assert.equal("Couldn't place Ring Food on that slot.", text)
      assert.is_nil(wow.cursor)
    end)

    it("a slot left holding a macro of another name counts as a failure", function()
      local real = _G.PlaceAction
      _G.PlaceAction = function(slot)
        real(slot)
        wow.actions[slot] = { type = "macro", id = plainIndex, subType = "spell", spellID = ringIndex }
      end
      assert.is_false((A.Place(ringIndex, 1, 1)))
    end)

    it("a slot left holding something else counts as a failure", function()
      local real = _G.PlaceAction
      _G.PlaceAction = function(slot)
        real(slot)
        wow.actions[slot] = { type = "spell", id = 1 }
      end
      assert.is_false((A.Place(ringIndex, 1, 1)))
      assert.is_nil(wow.cursor)
    end)

    it("AC2a: locked slots make no action, cursor or macro call", function()
      for id = 5, 8 do
        local ok, text = A.Place(ringIndex, 1, id)
        assert.is_false(ok)
        assert.equal(ns.RingBarLayout.LockedText(id, _G), text)
      end
      wow.invalidActionSlots[Slot(2, 9)] = true
      local ok, text = A.Place(ringIndex, 2, 9)
      assert.is_false(ok)
      assert.equal("That slot can't be changed.", text)
      _G.GAMEPAD_BIND_FAILURE_INVALID_STANDARD_SLOT = "Invalid slot."
      assert.same({ false, "Invalid slot." }, { A.Place(ringIndex, 2, 9) })
      assert.is_false((A.Place(ringIndex, 4, 1)))
      assert.is_false((A.Place(ringIndex, 1, 33)))
      NoActionCalls()
      assert.same({}, wow.blocked)
    end)

    it("in combat changes nothing and calls nothing", function()
      wow.inCombat = true
      local ok, text = A.Place(ringIndex, 1, 1)
      assert.is_false(ok)
      assert.equal("You can't do that while in combat.", text)
      _G.ERR_NOT_IN_COMBAT = "Pas en combat."
      assert.same({ false, "Pas en combat." }, { A.Place(ringIndex, 1, 1) })
      NoActionCalls()
      assert.same({}, wow.blocked)
      assert.same({}, wow.actions)
    end)

    it("refuses when unavailable, without the macro pickup, or for a non-ring or non-number macro", function()
      _G.C_GamepadUI = nil
      assert.same({ false, A.UNAVAILABLE_TEXT }, { A.Place(ringIndex, 1, 1) })
      wow.InstallActionBar()
      local pickup = _G.PickupMacro
      _G.PickupMacro = nil
      assert.same({ false, A.UNAVAILABLE_TEXT }, { A.Place(ringIndex, 1, 1) })
      _G.PickupMacro = pickup
      assert.same({ false, A.NOT_RING_MACRO_TEXT }, { A.Place(plainIndex, 1, 1) })
      assert.same({ false, A.NOT_RING_MACRO_TEXT }, { A.Place("1", 1, 1) })
      assert.same({ false, A.NOT_RING_MACRO_TEXT }, { A.Place(nil, 1, 1) })
      assert.same({ false, A.NOT_RING_MACRO_TEXT }, { A.Place(140, 1, 1) })
      NoActionCalls()
    end)
  end)

  describe("Remove (AC8 data)", function()
    it("clears a ring macro slot with clear, pick up, clear", function()
      wow.actions[Slot(2, 9)] = { type = "macro", id = ringIndex }
      assert.same({ true, "Food" }, { A.Remove(2, 9) })
      assert.same({ "ClearCursor", "PickupAction", "ClearCursor" }, Kinds())
      assert.equal(Slot(2, 9), wow.actionCalls[2].arg)
      assert.is_nil(wow.actions[Slot(2, 9)])
      assert.is_nil(wow.cursor)
      assert.equal(names.macro, (GetMacroInfo(ringIndex)))
    end)

    it("removes any ring's macro", function()
      wow.actions[Slot(1, 1)] = { type = "macro", id = otherIndex }
      assert.same({ true, "2" }, { A.Remove(1, 1) })
    end)

    it("refuses spells, items, other macros and empty slots without touching the slot", function()
      wow.spells[100] = { name = "Fireball" }
      wow.actions[Slot(1, 1)] = { type = "spell", id = 100 }
      wow.actions[Slot(1, 2)] = { type = "item", id = 200 }
      wow.actions[Slot(1, 3)] = { type = "macro", id = plainIndex }
      for id = 1, 4 do
        local ok, ringID, text = A.Remove(1, id)
        assert.is_false(ok)
        assert.is_nil(ringID)
        assert.equal(A.NOT_A_RING_SLOT_TEXT, text)
      end
      NoActionCalls()
      assert.equal("spell", wow.actions[Slot(1, 1)].type)
    end)

    it("AC2a: locked slots make no call", function()
      wow.invalidActionSlots[Slot(1, 9)] = true
      wow.actions[Slot(1, 9)] = { type = "macro", id = ringIndex }
      for _, id in ipairs({ 5, 6, 7, 8, 9 }) do
        assert.is_false((A.Remove(1, id)))
      end
      NoActionCalls()
      assert.is_not_nil(wow.actions[Slot(1, 9)])
    end)

    it("in combat or unavailable changes nothing", function()
      wow.actions[Slot(1, 1)] = { type = "macro", id = ringIndex }
      wow.inCombat = true
      local ok, _, text = A.Remove(1, 1)
      assert.is_false(ok)
      assert.equal("You can't do that while in combat.", text)
      wow.inCombat = false
      _G.C_GamepadUI = nil
      assert.same({ false, nil, A.UNAVAILABLE_TEXT }, { A.Remove(1, 1) })
      NoActionCalls()
      assert.is_not_nil(wow.actions[Slot(1, 1)])
    end)

    it("fails with the ring ID when the slot keeps the macro", function()
      wow.actions[Slot(1, 1)] = { type = "macro", id = ringIndex }
      _G.PickupAction = function() end
      assert.same({ false, "Food", A.REMOVE_FAILED_TEXT }, { A.Remove(1, 1) })
      _G.PickupAction = function() error("blocked") end
      assert.same({ false, "Food", A.REMOVE_FAILED_TEXT }, { A.Remove(1, 1) })
      assert.is_nil(wow.cursor)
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
