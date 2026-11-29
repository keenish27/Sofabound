-- Spec 018: mouse drag and drop in the ring editor. T1: the pure cursor-to-slice mapping.
-- Unconfirmed from the Blizzard export (noted for the in-game test): a toy from the toy box arrives
-- as "item", and a profession skill as "spell" with the spellID in the 4th return.
local wow = require("tests.wow_stubs")

describe("RingEditorDrag.SliceFromCursor (spec 018 T1)", function()
  local ns, Drag, lookups

  before_each(function()
    ns = wow.LoadAddon()
    Drag = ns.RingEditorDrag
    lookups = {
      hasToy = function(id) return id == 100 end,
      petSpecies = function(guid) if guid == "BattlePet-0-A" then return 42 end end,
    }
  end)

  it("exposes the can't-hold text", function()
    assert.equal("Rings can't hold that.", Drag.CANT_HOLD_TEXT)
  end)

  it("maps an item to item, an owned toy to toy", function()
    assert.same({ "item", 5512 }, { Drag.SliceFromCursor(lookups, "item", 5512) })
    assert.same({ "toy", 100 }, { Drag.SliceFromCursor(lookups, "item", 100) })
  end)

  it("maps a spell by the 4th return, not the slot number", function()
    assert.same({ "spell", 2061 }, { Drag.SliceFromCursor(lookups, "spell", 7, "spell", 2061) })
    assert.is_nil(Drag.SliceFromCursor(lookups, "spell", 7, "spell", nil))
  end)

  it("maps a mount by the 2nd return", function()
    assert.same({ "mount", 280 }, { Drag.SliceFromCursor(lookups, "mount", 280, 12345) })
  end)

  it("maps a battle pet to its species", function()
    assert.same({ "pet", 42 }, { Drag.SliceFromCursor(lookups, "battlepet", "BattlePet-0-A") })
    assert.is_nil(Drag.SliceFromCursor(lookups, "battlepet", "BattlePet-0-unknown"))
  end)

  it("returns nil for types a ring can't hold", function()
    for _, t in ipairs({ "macro", "equipmentset", "flyout", "petaction", "money", "merchant", "companion" }) do
      assert.is_nil(Drag.SliceFromCursor(lookups, t, 1, 2, 3), t)
    end
    assert.is_nil(Drag.SliceFromCursor(lookups, nil))
  end)

  it("returns nil for missing or non-number ids and missing lookups", function()
    assert.is_nil(Drag.SliceFromCursor(lookups, "item", nil))
    assert.is_nil(Drag.SliceFromCursor(lookups, "item", "5512"))
    assert.is_nil(Drag.SliceFromCursor(lookups, "mount", "280"))
    assert.is_nil(Drag.SliceFromCursor(lookups, "battlepet", 7))
    assert.is_nil(Drag.SliceFromCursor(nil, "item", 5512))
    assert.same({ "item", 100 }, { Drag.SliceFromCursor({}, "item", 100) })
    assert.is_nil(Drag.SliceFromCursor({}, "battlepet", "BattlePet-0-A"))
  end)

  it("only returns kinds in RingData.KINDS", function()
    local valid = {}
    for _, k in ipairs(ns.RingData.KINDS) do valid[k] = true end
    local cases = {
      { "item", 1 }, { "item", 100 }, { "spell", 1, 1, 9 }, { "mount", 3 }, { "battlepet", "BattlePet-0-A" },
    }
    for _, c in ipairs(cases) do
      local kind = Drag.SliceFromCursor(lookups, c[1], c[2], c[3], c[4])
      assert.is_true(valid[kind], c[1])
    end
  end)
end)

-- Spec 018 T2: drops from the game's cursor onto slots, the slot area and ring tabs.
describe("RingEditorDrag drops (spec 018 T2)", function()
  local MOUNT, PET, TOY, SPELL = 7, 40, 54452, 900
  local CANT = "Rings can't hold that."
  local ns, Editor

  local function Copy(value)
    if type(value) ~= "table" then return value end
    local copy = {}
    for k, v in pairs(value) do copy[k] = Copy(v) end
    return copy
  end

  -- Saved rings `ids` with slices from `contents[id]`, then login and open the editor.
  local function Init(ids, contents)
    local list = {}
    for i, id in ipairs(ids) do list[i] = { id = id, slices = Copy((contents or {})[id] or {}) } end
    ns = wow.LoadAndInit({ savedVariables = { CouchcraftCharDB = { rings = { list = list } } } })
    for id, name in pairs({ [111] = "Conjured Bread", [222] = "Healing Potion", [333] = "Linen Bandage",
        [444] = "Wool Cloth", [555] = "Silk Cloth", [666] = "Mageweave", [777] = "Runecloth",
        [888] = "Felcloth", [999] = "Mooncloth" }) do
      wow.items[id] = { name = name, icon = id, count = 1 }
    end
    wow.spells[SPELL] = { name = "Renew", icon = 9, known = true, usable = true }
    wow.mounts[MOUNT] = { name = "Swift Palomino", spellID = 23227, icon = 3001, isUsable = true,
      isCollected = true }
    wow.petSpecies[PET] = { name = "Bombay Cat", icon = 3002 }
    wow.pets = { { guid = "BattlePet-0-A", speciesID = PET } }
    wow.toys[TOY] = { name = "Toy Train Set", icon = 3003, owned = true }
    wow.items[TOY] = { name = "Toy Train Set", icon = 3003 }
    Editor = ns.RingEditor
    assert.is_true(Editor.Open())
    wow.chat, wow.actionCalls = {}, {}
  end

  local function W() return Editor.GetWidgets() end
  local function State() return Editor.GetState() end
  local function Slices(i)
    local out = {}
    for n, slice in ipairs(CouchcraftCharDB.rings.list[i].slices) do out[n] = { slice.kind, slice.id } end
    return out
  end
  local function Cleared()
    local n = 0
    for _, call in ipairs(wow.actionCalls) do
      if call.kind == "ClearCursor" then n = n + 1 end
    end
    return n
  end
  local function ChatCount(text)
    local n = 0
    for _, line in ipairs(wow.chat) do
      if line:find(text, 1, true) then n = n + 1 end
    end
    return n
  end
  -- The next release happens a frame later (the one-drop-per-release guard keys on GetTime).
  local function NextFrame() wow.AdvanceTime(0.02) end

  describe("onto the slots", function()
    before_each(function() Init({ "1", "2" }, { ["1"] = { { kind = "item", id = 111 } } }) end)

    it("AC1: an item dropped on a filled slot is added at the end; the slot keeps its slice", function()
      wow.SetCursor("item", 222)
      assert.is_true(wow.ReceiveDrag(W().slots[1]))
      assert.same({ { "item", 111 }, { "item", 222 } }, Slices(1))
      assert.equal(1, Cleared())
      assert.is_nil(GetCursorInfo())
      assert.equal("slots", State().area)
      assert.equal(2, State().slot)
      assert.equal(0, #wow.chat) -- no chat line on success, as the Add picker
    end)

    it("AC1: an item dropped on an empty slot is added at the end, not in that slot", function()
      wow.SetCursor("item", 222)
      wow.ReceiveDrag(W().slots[6])
      assert.same({ { "item", 111 }, { "item", 222 } }, Slices(1))
      assert.equal(1, Cleared())
      assert.equal(2, State().slot)
    end)

    it("AC2: a spell, an owned toy, a mount and a battle pet arrive as the right kind and id", function()
      wow.SetCursor("spell", 12, "spell", SPELL)
      wow.ReceiveDrag(W().slots[2])
      NextFrame()
      wow.SetCursor("item", TOY)
      wow.ReceiveDrag(W().slots[3])
      NextFrame()
      wow.SetCursor("mount", MOUNT)
      wow.ReceiveDrag(W().slots[4])
      NextFrame()
      wow.SetCursor("battlepet", "BattlePet-0-A")
      wow.ReceiveDrag(W().slots[5])
      assert.same({ { "item", 111 }, { "spell", SPELL }, { "toy", TOY }, { "mount", MOUNT }, { "pet", PET } },
        Slices(1))
      assert.equal(4, Cleared())
    end)

    it("AC3: a macro on the cursor prints the can't-hold text and stays on the cursor", function()
      wow.SetCursor("macro", 3)
      assert.is_true(wow.ReceiveDrag(W().slots[1]))
      assert.equal(1, ChatCount(CANT))
      assert.equal(0, Cleared())
      assert.same({ "macro", 3 }, { GetCursorInfo() })
      assert.same({ { "item", 111 } }, Slices(1))
    end)

    it("AC3: other types a ring can't hold are refused the same way", function()
      for _, t in ipairs({ "equipmentset", "flyout", "petaction", "money", "merchant", "companion" }) do
        NextFrame()
        wow.SetCursor(t, 1)
        W().slots[2]:Click()
      end
      assert.equal(6, ChatCount(CANT))
      assert.equal(0, Cleared())
      assert.equal("browse", State().mode) -- no Add picker
    end)

    it("AC4: a duplicate prints AddEntry's message and leaves the cursor alone", function()
      wow.SetCursor("item", 111)
      wow.ReceiveDrag(W().slots[1])
      assert.equal(1, ChatCount("Conjured Bread is already in Ring 1."))
      assert.equal(0, Cleared())
      assert.same({ "item", 111 }, { GetCursorInfo() })
    end)

    it("AC4: a full ring prints AddEntry's message and leaves the cursor alone", function()
      for _, id in ipairs({ 222, 333, 444, 555, 666, 777, 888 }) do
        NextFrame()
        wow.SetCursor("item", id)
        wow.ReceiveDrag(W().slots[1])
      end
      assert.equal(8, #Slices(1))
      NextFrame()
      wow.SetCursor("item", 999)
      wow.ReceiveDrag(W().slots[8])
      assert.equal(1, ChatCount("Ring 1 is full (8 slices). Remove one first."))
      assert.same({ "item", 999 }, { GetCursorInfo() })
      assert.equal(7, Cleared())
    end)

    it("an uncached item is added by its id; the redraw after its data arrives shows its name", function()
      wow.items[123] = { name = "Mystery", icon = 1234, count = 1, cached = false }
      wow.SetCursor("item", 123)
      wow.ReceiveDrag(W().slots[1])
      assert.same({ { "item", 111 }, { "item", 123 } }, Slices(1))
      wow.items[123].cached = true
      wow.FireEvent("GET_ITEM_INFO_RECEIVED", 123, true)
      wow.AdvanceTime(0)
      assert.equal("Mystery", W().slots[2].name:GetText())
    end)

    it("a raising PlayerHasToy counts as not a toy (added as an item)", function()
      _G.PlayerHasToy = function() error("boom") end
      wow.SetCursor("item", TOY)
      wow.ReceiveDrag(W().slots[1])
      assert.same({ { "item", 111 }, { "item", TOY } }, Slices(1))
    end)

    it("a secret PlayerHasToy answer counts as not a toy", function()
      _G.issecretvalue = function(v) return v == true end
      wow.SetCursor("item", TOY)
      wow.ReceiveDrag(W().slots[1])
      _G.issecretvalue = function() return false end
      assert.same({ { "item", 111 }, { "item", TOY } }, Slices(1))
    end)

    it("a missing C_PetJournal or a raising lookup makes a battle pet unholdable", function()
      _G.C_PetJournal = nil
      wow.SetCursor("battlepet", "BattlePet-0-A")
      wow.ReceiveDrag(W().slots[1])
      assert.equal(1, ChatCount(CANT))
      assert.equal(0, Cleared())
      NextFrame()
      _G.C_PetJournal = { GetPetInfoByPetID = function() error("boom") end }
      wow.ReceiveDrag(W().slots[1])
      assert.equal(2, ChatCount(CANT))
      assert.same({ { "item", 111 } }, Slices(1))
    end)

    it("AC6: a click with an item held does what a drag-release does", function()
      wow.SetCursor("item", 222)
      W().slots[1]:Click()
      assert.same({ { "item", 111 }, { "item", 222 } }, Slices(1))
      assert.equal(1, Cleared())
      assert.equal(2, State().slot)
    end)

    it("AC6: a cursor-held click on an empty slot never opens the Add picker", function()
      wow.SetCursor("macro", 3)
      W().slots[5]:Click()
      assert.equal("browse", State().mode)
      assert.equal(1, ChatCount(CANT))
      NextFrame()
      wow.SetCursor("item", 222)
      W().slots[5]:Click()
      assert.equal("browse", State().mode)
      assert.same({ { "item", 111 }, { "item", 222 } }, Slices(1))
    end)

    it("a plain click without a cursor still opens the Add picker", function()
      W().slots[5]:Click()
      assert.equal("picker", State().mode)
    end)

    it("one release firing both OnReceiveDrag and OnClick: a refused drop prints once", function()
      wow.SetCursor("macro", 3)
      wow.ReceiveDrag(W().slots[1])
      W().slots[1]:Click()
      assert.equal(1, ChatCount(CANT))
      NextFrame()
      W().slots[1]:Click() -- the next release prints again
      assert.equal(2, ChatCount(CANT))
    end)

    it("one release firing both scripts, the other order: a refused add prints once", function()
      wow.SetCursor("item", 111)
      W().slots[1]:Click()
      wow.ReceiveDrag(W().slots[1])
      assert.equal(1, ChatCount("is already in Ring 1."))
    end)

    it("one release firing both scripts after an accepted drop: no Add picker, one add", function()
      wow.SetCursor("item", 222)
      wow.ReceiveDrag(W().slots[5])
      W().slots[5]:Click() -- the cursor is empty now
      assert.equal("browse", State().mode)
      assert.same({ { "item", 111 }, { "item", 222 } }, Slices(1))
      NextFrame()
      W().slots[5]:Click() -- a later plain click opens the picker as before
      assert.equal("picker", State().mode)
    end)
  end)

  describe("onto the slot area", function()
    before_each(function() Init({ "1" }, { ["1"] = { { kind = "item", id = 111 } } }) end)

    it("is an unnamed mouse frame behind the slots, shown with the grid", function()
      local area = ns.RingEditorDrag.DropArea()
      assert.is_table(area)
      assert.is_nil(area:GetName())
      assert.is_true(area:IsVisible())
      assert.is_true(area:GetFrameLevel() < W().slots[1]:GetFrameLevel())
    end)

    it("OnReceiveDrag and a held-cursor OnMouseUp add at the end", function()
      local area = ns.RingEditorDrag.DropArea()
      wow.SetCursor("item", 222)
      assert.is_true(wow.ReceiveDrag(area))
      NextFrame()
      wow.SetCursor("item", 333)
      assert.is_true(wow.MouseUp(area))
      assert.same({ { "item", 111 }, { "item", 222 }, { "item", 333 } }, Slices(1))
      assert.equal(2, Cleared())
    end)

    it("a right-button release, or one with an empty cursor, does nothing", function()
      local area = ns.RingEditorDrag.DropArea()
      wow.SetCursor("item", 222)
      wow.MouseUp(area, "RightButton")
      wow.SetCursor(nil)
      wow.MouseUp(area)
      assert.same({ { "item", 111 } }, Slices(1))
      assert.equal(0, #wow.chat)
    end)

    it("both scripts on one release: a refused drop prints once", function()
      local area = ns.RingEditorDrag.DropArea()
      wow.SetCursor("money", 100)
      wow.ReceiveDrag(area)
      wow.MouseUp(area)
      assert.equal(1, ChatCount(CANT))
    end)

    it("hides while the Add picker covers the grid", function()
      W().slots[5]:Click()
      assert.equal("picker", State().mode)
      assert.is_false(ns.RingEditorDrag.DropArea():IsVisible())
    end)
  end)

  describe("onto the ring tabs", function()
    before_each(function()
      Init({ "1", "2" }, { ["1"] = { { kind = "item", id = 111 } }, ["2"] = { { kind = "item", id = 333 } } })
    end)

    it("AC5: adds to that ring's end and selects it", function()
      wow.SetCursor("item", 222)
      wow.ReceiveDrag(W().tabs[2])
      assert.same({ { "item", 333 }, { "item", 222 } }, Slices(2))
      assert.same({ { "item", 111 } }, Slices(1))
      assert.equal(2, State().selected)
      assert.equal(1, Cleared())
      assert.equal("Healing Potion", W().slots[2].name:GetText()) -- ring 2 drawn
    end)

    it("AC5: a duplicate still moves the selection and prints the message", function()
      wow.SetCursor("item", 333)
      wow.ReceiveDrag(W().tabs[2])
      assert.equal(2, State().selected)
      assert.equal(1, ChatCount("Linen Bandage is already in Ring 2."))
      assert.equal(0, Cleared())
    end)

    it("AC5: a full ring still moves the selection and prints the message", function()
      CouchcraftCharDB.rings.list[2].slices = {}
      for i, id in ipairs({ 333, 444, 555, 666, 777, 888, 999, 123 }) do
        wow.items[123] = wow.items[123] or { name = "Extra", icon = 123, count = 1 }
        CouchcraftCharDB.rings.list[2].slices[i] = { kind = "item", id = id }
      end
      wow.SetCursor("item", 222)
      W().tabs[2]:Click()
      assert.equal(2, State().selected)
      assert.equal(1, ChatCount("Ring 2 is full (8 slices). Remove one first."))
      assert.same({ "item", 222 }, { GetCursorInfo() })
    end)

    it("AC6: a held-cursor tab click is a drop", function()
      wow.SetCursor("item", 222)
      W().tabs[2]:Click()
      assert.same({ { "item", 333 }, { "item", 222 } }, Slices(2))
      assert.equal(2, State().selected)
    end)

    it("AC5: Add ring ignores drops and held-cursor clicks; the cursor stays", function()
      local addTab = W().tabs[3]
      assert.equal(Editor.ADD_RING_TEXT, addTab.label:GetText())
      wow.SetCursor("item", 222)
      wow.ReceiveDrag(addTab)
      addTab:Click()
      assert.equal(2, #CouchcraftCharDB.rings.list)
      assert.equal(0, #wow.chat)
      assert.equal(0, Cleared())
      assert.same({ "item", 222 }, { GetCursorInfo() })
      assert.equal(1, State().selected)
    end)

    it("a plain tab click without a cursor selects as before", function()
      W().tabs[2]:Click()
      assert.equal(2, State().selected)
      assert.same({ { "item", 333 } }, Slices(2))
    end)
  end)

  describe("ignored outside browse (AC12)", function()
    before_each(function() Init({ "1" }, { ["1"] = { { kind = "item", id = 111 } } }) end)

    local function AssertIgnored(targets)
      wow.SetCursor("item", 222)
      wow.chat, wow.actionCalls = {}, {}
      for _, target in ipairs(targets) do
        wow.ReceiveDrag(target)
        NextFrame()
      end
      assert.is_false(ns.RingEditorDrag.Drop("slots", 1))
      assert.is_false(ns.RingEditorDrag.Drop("tabs", 1))
      assert.is_false(ns.RingEditorDrag.Drop("area"))
      assert.same({ { "item", 111 } }, Slices(1))
      assert.equal(0, #wow.chat)
      assert.equal(0, Cleared())
      assert.same({ "item", 222 }, { GetCursorInfo() })
    end

    it("in the Add picker", function()
      W().slots[5]:Click()
      assert.equal("picker", State().mode)
      AssertIgnored({ W().tabs[1] })
    end)

    it("in the place picker and its replace confirm", function()
      wow.InstallGamepadUI()
      wow.InstallMacros()
      wow.InstallActionBar()
      wow.actions[ns.RingBarActions.StorageSlot(1, 1)] = { type = "spell", id = SPELL, texture = 9 }
      wow.PressKey("PAD4") -- Y: Place on action bar
      assert.equal("place", State().mode)
      AssertIgnored({ W().tabs[1] })
      wow.PressKey("PAD1") -- A on a slot holding a spell asks first
      assert.equal("placeConfirm", State().mode)
      AssertIgnored({ W().tabs[1] })
    end)

    it("in the Clear and Delete confirms", function()
      W().buttons[1]:Click() -- Clear ring
      assert.equal("confirm", State().mode)
      AssertIgnored({ W().tabs[1] })
      W().confirm.cancel:Click()
      W().buttons[2]:Click() -- Delete ring
      assert.equal("confirm", State().mode)
      AssertIgnored({ W().tabs[1] })
    end)

    it("during a controller move", function()
      State().area, State().slot = "slots", 1
      wow.PressKey("PAD1")
      assert.equal("move", State().mode)
      AssertIgnored({ W().tabs[1], W().slots[1], W().slots[3], ns.RingEditorDrag.DropArea() })
      -- A held-cursor click in move mode keeps the move rules (a slot click places, no drop).
      W().slots[1]:Click()
      assert.same({ { "item", 111 } }, Slices(1))
      assert.equal(0, Cleared())
    end)

    it("while renaming", function()
      W().buttons[3]:Click() -- Rename
      assert.is_true(Editor.IsRenaming())
      AssertIgnored({ W().tabs[1], W().slots[1], ns.RingEditorDrag.DropArea() })
    end)

    it("in combat and with the editor hidden", function()
      wow.inCombat = true
      AssertIgnored({ W().tabs[1], W().slots[1], ns.RingEditorDrag.DropArea() })
      wow.inCombat = false
      Editor.Close()
      AssertIgnored({})
    end)
  end)
end)
