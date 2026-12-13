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

  describe("IsBindableID / IsPlaceable (AC2a)", function()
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

    it("is false for 5-8 and for a slot the client rejects, true otherwise", function()
      local yes = function() return true end
      for id = 1, 32 do
        assert.equal(id < 5 or id > 8, L.IsPlaceable(1, id, 1, yes), tostring(id))
      end
      local reject = Expected(2, 10, 1)
      local picky = function(slot) return slot ~= reject end
      assert.is_false(L.IsPlaceable(2, 10, 1, picky))
      assert.is_true(L.IsPlaceable(1, 10, 1, picky))
      assert.is_true(L.IsPlaceable(2, 11, 1, picky))
    end)

    it("needs a callback that returns exactly true", function()
      assert.is_false(L.IsPlaceable(1, 1, 1, nil))
      assert.is_false(L.IsPlaceable(1, 1, 1, function() return 1 end))
      assert.is_false(L.IsPlaceable(1, 1, 1, function() return nil end))
      assert.is_false(L.IsPlaceable(4, 1, 1, function() return true end))
      assert.is_false(L.IsPlaceable(1, 1, nil, function() return true end))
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
      assert.same({}, L.BARS[1].modifiers)
      assert.same({ "PADLTRIGGER" }, L.BARS[2].modifiers)
      assert.same({ "PADRTRIGGER" }, L.BARS[3].modifiers)
      assert.same({ "PADLTRIGGER", "PADRTRIGGER" }, L.BARS[4].modifiers)
      assert.equal("GAMEPAD_ACTION_BAR_TOP_DISPLAY_NAME", L.BARS[1].global)
      assert.equal("GAMEPAD_ACTION_BAR_LEFT_DISPLAY_NAME", L.BARS[2].global)
      assert.equal("GAMEPAD_ACTION_BAR_RIGHT_DISPLAY_NAME", L.BARS[3].global)
      assert.equal("GAMEPAD_ACTION_BAR_BOTTOM_DISPLAY_NAME", L.BARS[4].global)
    end)

    it("has a D-pad and a face diamond of four per bar", function()
      assert.equal(2, #L.DIAMONDS)
      assert.equal("dpad", L.DIAMONDS[1].name)
      assert.equal("face", L.DIAMONDS[2].name)
      for _, d in ipairs(L.DIAMONDS) do assert.equal(4, #d.slots) end
      local keys = {}
      for i, s in ipairs(L.DIAMONDS[1].slots) do keys[i] = s.key end
      assert.same({ "PADDLEFT", "PADDUP", "PADDRIGHT", "PADDDOWN" }, keys)
      for i, s in ipairs(L.DIAMONDS[2].slots) do keys[i] = s.key end
      assert.same({ "PAD3", "PAD4", "PAD2", "PAD1" }, keys)
      assert.equal("square", L.DIAMONDS[1].shape)
      assert.equal("circle", L.DIAMONDS[2].shape)
    end)

    it("describes every ID 1-32 and nothing else", function()
      local cells = {}
      for id = 1, 32 do
        local d = L.Describe(id)
        assert.truthy(d, tostring(id))
        assert.equal(math.floor((id - 1) / 8) + 1, d.bar)
        assert.is_nil(cells[d.x .. "," .. d.y])
        cells[d.x .. "," .. d.y] = true
      end
      assert.equal("dpad", L.Describe(9).diamond)
      assert.equal("D-pad Left", L.Describe(9).buttonText)
      assert.equal("D-pad Up", L.Describe(10).buttonText)
      assert.equal("face", L.Describe(13).diamond)
      assert.equal("X", L.Describe(13).buttonText)
      assert.equal("A", L.Describe(16).buttonText)
      assert.equal("circle", L.Describe(16).shape)
      assert.equal("square", L.Describe(12).shape)
      assert.is_nil(L.Describe(0))
      assert.is_nil(L.Describe(33))
      assert.is_nil(L.Describe("1"))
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

    it("builds the slot label and info line", function()
      assert.equal("Page 1 \194\183 LT \194\183 D-pad Up", L.SlotLabel(1, 10, {}))
      assert.equal("Page 3 \194\183 LT+RT \194\183 A", L.SlotLabel(3, 32, {}))
      assert.equal("Page 2 \194\183 Top \194\183 Y", L.SlotLabel(2, 6, {}))
      assert.is_nil(L.SlotLabel(1, 40, {}))
      assert.is_nil(L.SlotLabel("1", 10, {}))
      assert.equal("Page 1 \194\183 LT \194\183 D-pad Up \226\128\148 Heal",
        L.InfoLine(1, 10, "Heal", {}))
      assert.equal("Page 1 \194\183 LT \194\183 D-pad Up \226\128\148 Empty", L.InfoLine(1, 10, nil, {}))
      assert.equal("Page 1 \194\183 LT \194\183 D-pad Up \226\128\148 Empty", L.InfoLine(1, 10, "", {}))
    end)

    it("builds the player-facing lines exactly as the spec words them", function()
      assert.equal("Place Ring 2", L.TitleText("2"))
      assert.equal("Blizzard doesn't allow changing Jump (A).", L.LockedText(8, {}))
      assert.equal("Blizzard doesn't allow changing Interact (X).", L.LockedText(5, {}))
      assert.equal("Blizzard doesn't allow changing Inspect (Y).", L.LockedText(6, {}))
      assert.equal("Blizzard doesn't allow changing Back (B).", L.LockedText(7, {}))
      assert.equal("Blizzard doesn't allow changing Locked (D-pad Up).", L.LockedText(2, {}))
      assert.is_nil(L.LockedText(99, {}))
      assert.equal("Replace Fireball with Ring 3?", L.ReplaceText("Fireball", "3"))
      assert.equal("Ring 3 is already on that slot.", L.AlreadyText("3"))
      assert.equal("Ring 3 placed on Page 1 \194\183 LT \194\183 D-pad Up.", L.PlacedText("3", 1, 10, {}))
      assert.equal("Removed Ring 3 from Page 1 \194\183 LT \194\183 D-pad Up.", L.RemovedText("3", 1, 10, {}))
    end)
  end)

  describe("held action lines (spec 033)", function()
    it("name each action, with | doubled", function()
      assert.equal("Couldn't put Bite back on your action bar.", L.NotPutBackText({ "Bite" }))
      assert.equal("Couldn't put Bite, a||cb back on your action bar.", L.NotPutBackText({ "Bite", "a|cb" }))
      assert.equal("Couldn't put 100%s back on your action bar.", L.NotPutBackText({ "100%s" }))
    end)

    it("the failure line uses Blizzard's, else names the action", function()
      assert.equal("Couldn't place a||cb on that slot.", L.ActionFailureText("a|cb", {}))
      assert.equal("No.", L.ActionFailureText("Bite", { GAMEPAD_BIND_FAILURE_GENERIC_FAIL = "No." }))
    end)
  end)

  describe("Move (AC5)", function()
    local function all() return true end

    local function placeableSet(locked)
      return function(id) return not locked[id] and L.IsBindableID(id) end
    end

    local function reachable(placeable)
      local start = L.FirstPlaceable(placeable)
      local seen, queue = { [start] = true }, { start }
      local n = 0
      while #queue > 0 do
        local id = table.remove(queue)
        n = n + 1
        for _, dir in ipairs({ "UP", "DOWN", "LEFT", "RIGHT" }) do
          local nxt = L.Move(id, dir, placeable)
          assert.is_true(placeable(nxt), "landed on a locked slot: " .. nxt)
          if not seen[nxt] then seen[nxt] = true; queue[#queue + 1] = nxt end
        end
      end
      return n
    end

    it("reaches every placeable slot and never lands on a locked one", function()
      assert.equal(32, reachable(all))
      assert.equal(28, reachable(placeableSet({})))
    end)

    it("still reaches everything with a rejected slot in the middle of a diamond", function()
      for _, rejected in ipairs({ 10, 11, 12, 9, 14, 15 }) do
        local p = placeableSet({ [rejected] = true })
        assert.equal(27, reachable(p), "rejected " .. rejected)
      end
      local many = placeableSet({ [10] = true, [11] = true, [17] = true, [22] = true })
      assert.equal(24, reachable(many))
    end)

    it("moves inside a diamond like the diagram", function()
      local p = placeableSet({})
      assert.equal(10, L.Move(12, "UP", p))
      assert.equal(12, L.Move(10, "DOWN", p))
      assert.equal(11, L.Move(9, "RIGHT", p))
      assert.equal(9, L.Move(11, "LEFT", p))
    end)

    it("crosses from the D-pad diamond to the face diamond and between rows", function()
      local p = placeableSet({})
      assert.equal(13, L.Move(11, "RIGHT", p))
      assert.equal(11, L.Move(13, "LEFT", p))
      assert.equal(18, L.Move(12, "DOWN", p))
      assert.equal(22, L.Move(16, "DOWN", p))
    end)

    it("returns the same ID at an edge", function()
      local p = placeableSet({})
      assert.equal(1, L.Move(1, "LEFT", p))
      assert.equal(2, L.Move(2, "UP", p))
      assert.equal(32, L.Move(32, "DOWN", p))
      assert.equal(31, L.Move(31, "RIGHT", p))
    end)

    it("skips locked slots: Top face is never a candidate", function()
      local p = placeableSet({})
      for _, dir in ipairs({ "UP", "DOWN", "LEFT", "RIGHT" }) do
        for id = 1, 32 do
          if p(id) then
            local n = L.Move(id, dir, p)
            assert.is_false(n >= 5 and n <= 8, id .. " " .. dir)
          end
        end
      end
    end)

    it("returns the same ID for a bad direction, ID or callback", function()
      assert.equal(10, L.Move(10, "NORTH", all))
      assert.equal(10, L.Move(10, nil, all))
      assert.equal(10, L.Move(10, "UP", nil))
      assert.equal(99, L.Move(99, "UP", all))
    end)

    it("is deterministic: ties go to the lowest ID", function()
      assert.equal(L.Move(12, "UP", all), L.Move(12, "UP", all))
    end)
  end)

  describe("FirstPlaceable / Nearest", function()
    it("finds the lowest placeable ID, or nil", function()
      assert.equal(1, L.FirstPlaceable(function(id) return L.IsBindableID(id) end))
      assert.equal(9, L.FirstPlaceable(function(id) return id >= 9 end))
      assert.is_nil(L.FirstPlaceable(function() return false end))
      assert.is_nil(L.FirstPlaceable(nil))
    end)

    it("keeps a placeable ID and otherwise lands on the nearest one", function()
      local p = function(id) return id ~= 10 and L.IsBindableID(id) end
      assert.equal(11, L.Nearest(11, p))
      local near = L.Nearest(10, p)
      -- 4 (the row above), 9, 11 and 12 are all two cells away: the lowest ID wins.
      assert.equal(4, near)
      assert.equal(9, L.Nearest(10, function(id) return id == 9 or id == 20 end))
      assert.is_nil(L.Nearest(10, function() return false end))
      assert.is_nil(L.Nearest(10, nil))
      assert.equal(1, L.Nearest(99, function(id) return id == 1 end))
    end)
  end)

  describe("FirstPageWith (AC10)", function()
    it("returns the first matching page", function()
      assert.equal(2, L.FirstPageWith(3, function(page, id) return page >= 2 and id == 10 end))
      assert.equal(3, L.FirstPageWith(3, function(page) return page == 3 end))
      assert.equal(1, L.FirstPageWith(3, function(page, id) return page == 1 and id == 1 end))
    end)

    it("returns 1 when nothing matches or the input is bad", function()
      assert.equal(1, L.FirstPageWith(3, function() return false end))
      assert.equal(1, L.FirstPageWith(3, nil))
      assert.equal(3, L.FirstPageWith(nil, function(page) return page == 3 end))
    end)

    it("ignores reserved IDs", function()
      assert.equal(1, L.FirstPageWith(3, function(page, id) return page == 2 and id == 5 end))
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
