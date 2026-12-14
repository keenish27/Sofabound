local wow = require("tests.wow_stubs")

describe("RingBarLayout (spec 016 T1)", function()
  local L

  before_each(function()
    L = wow.LoadAddon().RingBarLayout
  end)

  -- Blizzard's formula (ActionBindingUtil.lua), retyped from its documented math for the check.
  local function Expected(page, id, first)
    local slot = first + 32 * (page - 1) + (id - 1) - 4 * (page - 1)
    if id >= 5 then slot = slot - 4 end
    return slot
  end

  local function Bindable()
    local ids = {}
    for id = 1, 32 do
      if id < 5 or id > 8 then ids[#ids + 1] = id end
    end
    return ids
  end

  describe("Constants", function()
    it("uses the export values when the source is missing", function()
      for _, source in ipairs({ false, "x", 5 }) do
        local c = L.Constants(source or nil)
        assert.equal(4, c.pageableBars)
        assert.equal(8, c.slotsPerBar)
        assert.equal(4, c.reserved)
        assert.equal(3, c.standardPages)
        assert.equal(32, c.pageableSlots)
      end
      assert.equal(32, L.Constants(nil).pageableSlots)
    end)

    it("takes a source value only when it is a positive integer", function()
      local c = L.Constants({
        NUM_PAGEABLE_BARS_IN_GAMEPAD_ACTION_BAR_PAGE_UNIT = 6,
        NUM_SLOTS_PER_GAMEPAD_ACTION_BAR = "8",
        NUM_RESERVED_SLOTS_PER_GAMEPAD_ACTION_BAR_PAGE_UNIT = 0,
        NUM_STANDARD_PAGES_PER_GAMEPAD_ACTION_BAR_PAGE_UNIT = 2.5,
      })
      assert.equal(6, c.pageableBars)
      assert.equal(8, c.slotsPerBar)
      assert.equal(4, c.reserved)
      assert.equal(3, c.standardPages)
      assert.equal(48, c.pageableSlots)
    end)

    it("reads the export's table (GamepadUIDocumentation.lua values)", function()
      local c = L.Constants({
        NUM_SLOTS_PER_GAMEPAD_ACTION_BAR_GROUP = 4, NUM_GROUPS_PER_GAMEPAD_ACTION_BAR = 2,
        NUM_SLOTS_PER_GAMEPAD_ACTION_BAR = 8, NUM_PAGEABLE_BARS_IN_GAMEPAD_ACTION_BAR_PAGE_UNIT = 4,
        NUM_RESERVED_SLOTS_PER_GAMEPAD_ACTION_BAR_PAGE_UNIT = 4,
        NUM_PAGES_PER_GAMEPAD_ACTION_BAR_PAGE_UNIT = 4,
        NUM_STANDARD_PAGES_PER_GAMEPAD_ACTION_BAR_PAGE_UNIT = 3,
      })
      assert.same({ pageableBars = 4, slotsPerBar = 8, reserved = 4, standardPages = 3,
        pageableSlots = 32 }, c)
    end)
  end)

  describe("StorageSlot (AC4)", function()
    it("matches Blizzard's formula for 3 pages x 28 bindable IDs", function()
      for _, first in ipairs({ 1, 157 }) do
        local seen, count = {}, 0
        for page = 1, 3 do
          for _, id in ipairs(Bindable()) do
            local slot = L.StorageSlot(page, id, first)
            assert.equal(Expected(page, id, first), slot)
            assert.is_nil(seen[slot])
            seen[slot] = true
            count = count + 1
          end
        end
        assert.equal(84, count)
        for slot = first, first + 83 do assert.is_true(seen[slot], tostring(slot)) end
      end
    end)

    it("is nil for reserved IDs, bad pages and bad input", function()
      for id = 5, 8 do assert.is_nil(L.StorageSlot(1, id, 1)) end
      assert.is_nil(L.StorageSlot(4, 1, 1))
      assert.is_nil(L.StorageSlot(0, 1, 1))
      assert.is_nil(L.StorageSlot(1, 0, 1))
      assert.is_nil(L.StorageSlot(1, 33, 1))
      assert.is_nil(L.StorageSlot(1.5, 1, 1))
      assert.is_nil(L.StorageSlot(1, 1.5, 1))
      assert.is_nil(L.StorageSlot("1", 1, 1))
      assert.is_nil(L.StorageSlot(1, "1", 1))
      assert.is_nil(L.StorageSlot(1, 1, "1"))
      assert.is_nil(L.StorageSlot(1, 1, nil))
      assert.is_nil(L.StorageSlot(nil, nil, 1))
    end)

    it("takes constants from the caller", function()
      local c = L.Constants({ NUM_STANDARD_PAGES_PER_GAMEPAD_ACTION_BAR_PAGE_UNIT = 4 })
      assert.equal(Expected(4, 1, 1), L.StorageSlot(4, 1, 1, c))
    end)
  end)

  describe("FromStorageSlot (spec 033)", function()
    it("undoes StorageSlot for every bindable ID on every page", function()
      for _, first in ipairs({ 1, 157 }) do
        for page = 1, 3 do
          for _, id in ipairs(Bindable()) do
            assert.same({ page, id }, { L.FromStorageSlot(L.StorageSlot(page, id, first), first) })
          end
        end
      end
    end)

    it("is nil for 0, slots outside the standard pages and bad input", function()
      for _, slot in ipairs({ 0, -1, 156, 241, 1000, 157.5, "157", 0 / 0, math.huge }) do
        assert.is_nil(L.FromStorageSlot(slot, 157), tostring(slot))
      end
      assert.is_nil(L.FromStorageSlot(nil, 157))
      assert.is_nil(L.FromStorageSlot(157, nil))
      assert.is_nil(L.FromStorageSlot(157, "157"))
    end)

    it("never answers a reserved ID", function()
      for slot = 157, 240 do
        local _, id = L.FromStorageSlot(slot, 157)
        assert.is_true(L.IsBindableID(id))
      end
    end)

    it("takes constants from the caller", function()
      local c = L.Constants({ NUM_STANDARD_PAGES_PER_GAMEPAD_ACTION_BAR_PAGE_UNIT = 4 })
      assert.same({ 4, 1 }, { L.FromStorageSlot(241, 157, c) })
    end)
  end)

  describe("IDFromTriggers (spec 033)", function()
    it("picks the bar from the held triggers, for all 8 buttons", function()
      for index = 1, 8 do
        assert.equal(index, L.IDFromTriggers(index, false, false))
        assert.equal(index, L.IDFromTriggers(index)) -- IsKeyDown can answer nil
        assert.equal(index + 8, L.IDFromTriggers(index, true, false))
        assert.equal(index + 16, L.IDFromTriggers(index, false, true))
        assert.equal(index + 24, L.IDFromTriggers(index, true, true))
      end
    end)

    it("is nil for a bad index", function()
      for _, index in ipairs({ 0, 9, 1.5, "1", -1 }) do assert.is_nil(L.IDFromTriggers(index, true, true)) end
      assert.is_nil(L.IDFromTriggers(nil))
    end)
  end)

  describe("IsBindableID (AC2a)", function()
    it("allows 1-32 except 5-8", function()
      for id = 1, 32 do
        assert.equal(id < 5 or id > 8, L.IsBindableID(id), tostring(id))
      end
      assert.is_false(L.IsBindableID(0))
      assert.is_false(L.IsBindableID(33))
      assert.is_false(L.IsBindableID(1.5))
      assert.is_false(L.IsBindableID("1"))
      assert.is_false(L.IsBindableID(nil))
    end)
  end)

  describe("layout data (AC2)", function()
    it("has four bars in Blizzard's order with their first IDs", function()
      local names, firsts = {}, {}
      for i, bar in ipairs(L.BARS) do
        names[i], firsts[i] = bar.fallback, bar.first
      end
      assert.same({ "Top", "LT", "RT", "LT+RT" }, names)
      assert.same({ 1, 9, 17, 25 }, firsts)
      assert.equal("GAMEPAD_ACTION_BAR_TOP_DISPLAY_NAME", L.BARS[1].global)
      assert.equal("GAMEPAD_ACTION_BAR_LEFT_DISPLAY_NAME", L.BARS[2].global)
      assert.equal("GAMEPAD_ACTION_BAR_RIGHT_DISPLAY_NAME", L.BARS[3].global)
      assert.equal("GAMEPAD_ACTION_BAR_BOTTOM_DISPLAY_NAME", L.BARS[4].global)
    end)

    it("describes every ID 1-32 and nothing else", function()
      local buttons = { "D-pad Left", "D-pad Up", "D-pad Right", "D-pad Down", "X", "Y", "B", "A" }
      for id = 1, 32 do
        assert.same({ bar = math.floor((id - 1) / 8) + 1, buttonText = buttons[(id - 1) % 8 + 1] }, L.Describe(id))
      end
      for _, bad in ipairs({ 0, 33, 1.5, "1" }) do assert.is_nil(L.Describe(bad)) end
    end)

    it("lists the four locked actions", function()
      assert.equal("Interact", L.LockedName(5, {}))
      assert.equal("Inspect", L.LockedName(6, {}))
      assert.equal("Back", L.LockedName(7, {}))
      assert.equal("Jump", L.LockedName(8, {}))
      assert.equal("Locked", L.LockedName(9, {}))
      assert.equal("Locked", L.LockedName(nil, {}))
    end)
  end)

  describe("wording (AC16)", function()
    it("Text uses the global when it is a string, else the fallback", function()
      assert.equal("Gesprungen", L.Text({ X = "Gesprungen" }, "X", "Jump"))
      assert.equal("Jump", L.Text({}, "X", "Jump"))
      assert.equal("Jump", L.Text({ X = 5 }, "X", "Jump"))
      assert.equal("Jump", L.Text({ X = {} }, "X", "Jump"))
      assert.equal("Jump", L.Text({ X = "" }, "X", "Jump"))
      assert.equal("Jump", L.Text(nil, "X", "Jump"))
    end)

    it("bar names use Blizzard's global or the fallback", function()
      assert.equal("Top", L.BarName(1, {}))
      assert.equal("LT+RT", L.BarName(4, {}))
      assert.equal("Linke Leiste", L.BarName(2, { GAMEPAD_ACTION_BAR_LEFT_DISPLAY_NAME = "Linke Leiste" }))
      assert.equal("LT", L.BarName(2, { GAMEPAD_ACTION_BAR_LEFT_DISPLAY_NAME = 3 }))
      assert.is_nil(L.BarName(5, {}))
    end)

    it("the Jump name uses BINDING_NAME_JUMP when it is a string", function()
      assert.equal("Springen", L.LockedName(8, { BINDING_NAME_JUMP = "Springen" }))
      assert.equal("Jump", L.LockedName(8, { BINDING_NAME_JUMP = false }))
    end)

    it("bind failure lines use the global or the fallback", function()
      assert.equal("Nope", L.FailureText("1", { GAMEPAD_BIND_FAILURE_GENERIC_FAIL = "Nope" }))
      assert.equal("Couldn't place Ring 1 on that slot.", L.FailureText("1", {}))
      assert.equal("Couldn't place Ring 1 on that slot.",
        L.FailureText("1", { GAMEPAD_BIND_FAILURE_GENERIC_FAIL = 1 }))
      assert.equal("Bad slot", L.InvalidSlotText({ GAMEPAD_BIND_FAILURE_INVALID_STANDARD_SLOT = "Bad slot" }))
      assert.equal("That slot can't be changed.", L.InvalidSlotText({}))
    end)

    it("builds the slot label", function()
      assert.equal("Page 1 \194\183 LT \194\183 D-pad Up", L.SlotLabel(1, 10, {}))
      assert.equal("Page 3 \194\183 LT+RT \194\183 A", L.SlotLabel(3, 32, {}))
      assert.equal("Page 2 \194\183 Top \194\183 Y", L.SlotLabel(2, 6, {}))
      assert.is_nil(L.SlotLabel(1, 40, {}))
      assert.is_nil(L.SlotLabel("1", 10, {}))
    end)

    it("builds the player-facing lines exactly as the spec words them", function()
      assert.equal("Blizzard doesn't allow changing Jump (A).", L.LockedText(8, {}))
      assert.equal("Blizzard doesn't allow changing Interact (X).", L.LockedText(5, {}))
      assert.equal("Blizzard doesn't allow changing Inspect (Y).", L.LockedText(6, {}))
      assert.equal("Blizzard doesn't allow changing Back (B).", L.LockedText(7, {}))
      assert.equal("Blizzard doesn't allow changing Locked (D-pad Up).", L.LockedText(2, {}))
      assert.is_nil(L.LockedText(99, {}))
      assert.equal("Ring 3 placed on Page 1 \194\183 LT \194\183 D-pad Up.", L.PlacedText("3", 1, 10, {}))
      assert.equal("Removed Ring 3 from Page 1 \194\183 LT \194\183 D-pad Up.", L.RemovedText("3", 1, 10, {}))
      assert.equal("Ring 3 placed on that slot.", L.PlacedText("3", nil, nil, {}))
      assert.equal("Removed Ring 3 from that slot.", L.RemovedText("3", nil, nil, {}))
    end)
  end)

  describe("held action lines (spec 033)", function()
    it("name each action, with | doubled", function()
      assert.equal("Couldn't put Bite back on your action bar.", L.NotPutBackText({ "Bite" }))
      assert.equal("Couldn't put Bite, a||cb back on your action bar.", L.NotPutBackText({ "Bite", "a|cb" }))
      assert.equal("Couldn't put 100%s back on your action bar.", L.NotPutBackText({ "100%s" }))
    end)

    it("a ring is called by its ID, not its macro's name", function()
      assert.equal("Ring Food", L.ThingName({ name = "SB Ring Food", ringID = "Food" }))
      assert.equal("a|cb", L.ThingName({ name = "a|cb" }))
      assert.equal("Unbound Ring Food.", L.UnboundText({ name = "SB Ring Food", ringID = "Food" }))
      assert.equal("Unbound a||cb.", L.UnboundText({ name = "a|cb" }))
    end)

    it("the failure line uses Blizzard's, else names the action", function()
      assert.equal("Couldn't place a||cb on that slot.", L.ActionFailureText("a|cb", {}))
      assert.equal("No.", L.ActionFailureText("Bite", { GAMEPAD_BIND_FAILURE_GENERIC_FAIL = "No." }))
    end)
  end)

  it("is pure: the file calls no WoW API", function()
    local f = assert(io.open("Sofabound/RingBarLayout.lua", "r"))
    local text = f:read("*a")
    f:close()
    for _, word in ipairs({ "CreateFrame", "C_GamepadUI", "GetActionInfo", "PlaceAction",
      "GamepadMode" }) do
      assert.is_nil(text:find(word, 1, true), word)
    end
    assert.is_nil(text:find("[^%w_]_G[%.%[]"))
  end)
end)
