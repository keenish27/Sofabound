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
    ns = wow.LoadAndInit({ savedVariables = { SofaboundCharDB = { rings = { list = list } } } })
    for id, name in pairs({ [111] = "Conjured Bread", [222] = "Healing Potion", [333] = "Linen Bandage",
        [444] = "Wool Cloth", [555] = "Silk Cloth", [666] = "Mageweave", [777] = "Runecloth",
        [888] = "Felcloth", [999] = "Mooncloth" }) do
      wow.items[id] = { spell = true, name = name, icon = id, count = 1 }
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
    for n, slice in ipairs(SofaboundCharDB.rings.list[i].slices) do out[n] = { slice.kind, slice.id } end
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
  -- Red refusals (spec 032): how many red lines hold `text`; also checks none of them is in chat.
  local function ErrCount(text)
    assert.equal(0, ChatCount(text))
    local n = 0
    for _, e in ipairs(wow.uiErrors) do
      if e.external and e.text:find(text, 1, true) then n = n + 1 end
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

    it("AC3: a macro on the cursor shows the can't-hold text in red and stays on the cursor", function()
      wow.SetCursor("macro", 3)
      assert.is_true(wow.ReceiveDrag(W().slots[1]))
      assert.equal(1, ErrCount(CANT))
      assert.equal(0, #wow.chat)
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
      assert.equal(6, ErrCount(CANT))
      assert.equal(0, Cleared())
      assert.equal("browse", State().mode) -- no Add picker
    end)

    it("AC4: a duplicate prints AddEntry's message and leaves the cursor alone", function()
      wow.SetCursor("item", 111)
      wow.ReceiveDrag(W().slots[1])
      assert.equal(1, ErrCount("Conjured Bread is already in Ring 1."))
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
      assert.equal(1, ErrCount("Ring 1 is full (8 slices). Remove one first."))
      assert.equal(0, #wow.chat)
      assert.same({ "item", 999 }, { GetCursorInfo() })
      assert.equal(7, Cleared())
    end)

    it("an uncached item is added by its id; the redraw after its data arrives shows its name", function()
      wow.items[123] = { spell = true, name = "Mystery", icon = 1234, count = 1, cached = false }
      wow.SetCursor("item", 123)
      wow.ReceiveDrag(W().slots[1])
      assert.same({ { "item", 111 }, { "item", 123 } }, Slices(1))
      wow.items[123].cached = true
      wow.FireEvent("GET_ITEM_INFO_RECEIVED", 123, true)
      wow.AdvanceTime(0)
      assert.equal("Mystery", W().slots[2].name:GetText())
    end)

    -- 032 F1 (spec 018 Behavior 1.6): an item with no use is refused like anything a ring can't hold.
    it("a loaded item with no use shows the can't-hold text in red, stays on the cursor, ring unchanged",
      function()
      wow.items[2589] = { name = "Linen Cloth", icon = 2589, count = 20 }
      local before = Copy(SofaboundCharDB)
      wow.SetCursor("item", 2589)
      assert.is_true(wow.ReceiveDrag(W().slots[1]))
      assert.equal(1, ErrCount(CANT))
      assert.equal(0, #wow.chat)
      assert.equal(0, Cleared())
      assert.same({ "item", 2589 }, { GetCursorInfo() })
      assert.same(before, SofaboundCharDB)
      NextFrame()
      W().slots[3]:Click() -- a click drop is refused the same way
      assert.equal(2, ErrCount(CANT))
      assert.same({ { "item", 111 } }, Slices(1))
      assert.equal("browse", State().mode) -- no Add picker
    end)

    it("an owned toy with no item spell is still added as a toy (toys aren't checked)", function()
      assert.is_nil(wow.items[TOY].spell)
      wow.SetCursor("item", TOY)
      wow.ReceiveDrag(W().slots[1])
      assert.same({ { "item", 111 }, { "toy", TOY } }, Slices(1))
      assert.equal(0, #wow.uiErrors)
    end)

    it("a dropped item with no use whose data isn't loaded (no name) is added", function()
      wow.items[2589] = { name = "Linen Cloth", icon = 2589, count = 20, cached = false }
      wow.SetCursor("item", 2589)
      wow.ReceiveDrag(W().slots[1])
      assert.same({ { "item", 111 }, { "item", 2589 } }, Slices(1))
      assert.equal(1, Cleared())
    end)

    it("an on-use item is added (the item spell decides)", function()
      wow.items[2589] = { name = "Linen Cloth", icon = 2589, count = 20, spell = "Use" }
      wow.SetCursor("item", 2589)
      wow.ReceiveDrag(W().slots[1])
      assert.same({ { "item", 111 }, { "item", 2589 } }, Slices(1))
    end)

    -- 032 F2 (C1, K1): a key carries a hidden use spell ("Opening") but rings refuse it.
    it("a loaded key with a hidden use spell is refused in red, stays on the cursor, ring unchanged",
      function()
      wow.items[267089] = { name = "Krol'dok Compound Key", icon = 1, count = 1, spell = "Opening",
        classID = 13 }
      local before = Copy(SofaboundCharDB)
      wow.SetCursor("item", 267089)
      assert.is_true(wow.ReceiveDrag(W().slots[1]))
      assert.equal(1, ErrCount(CANT))
      assert.equal(0, #wow.chat)
      assert.equal(0, Cleared())
      assert.same({ "item", 267089 }, { GetCursorInfo() })
      assert.same(before, SofaboundCharDB)
      NextFrame()
      wow.ReceiveDrag(W().tabs[2]) -- a ring tab refuses it the same way
      assert.equal(2, ErrCount(CANT))
      assert.same({}, Slices(2))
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
      assert.equal(1, ErrCount(CANT))
      assert.equal(0, Cleared())
      NextFrame()
      _G.C_PetJournal = { GetPetInfoByPetID = function() error("boom") end }
      wow.ReceiveDrag(W().slots[1])
      assert.equal(2, ErrCount(CANT))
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
      assert.equal(1, ErrCount(CANT))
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
      assert.equal(1, ErrCount(CANT))
      NextFrame()
      W().slots[1]:Click() -- the next release prints again
      assert.equal(2, ErrCount(CANT))
    end)

    it("one release firing both scripts, the other order: a refused add prints once", function()
      wow.SetCursor("item", 111)
      W().slots[1]:Click()
      wow.ReceiveDrag(W().slots[1])
      assert.equal(1, ErrCount("is already in Ring 1."))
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
      assert.equal(1, ErrCount(CANT))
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
      assert.equal(1, ErrCount("Linen Bandage is already in Ring 2."))
      assert.equal(0, Cleared())
    end)

    it("AC5: a full ring still moves the selection and prints the message", function()
      SofaboundCharDB.rings.list[2].slices = {}
      for i, id in ipairs({ 333, 444, 555, 666, 777, 888, 999, 123 }) do
        wow.items[123] = wow.items[123] or { name = "Extra", icon = 123, count = 1 }
        SofaboundCharDB.rings.list[2].slices[i] = { kind = "item", id = id }
      end
      wow.SetCursor("item", 222)
      W().tabs[2]:Click()
      assert.equal(2, State().selected)
      assert.equal(1, ErrCount("Ring 2 is full (8 slices). Remove one first."))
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
      assert.equal(2, #SofaboundCharDB.rings.list)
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

-- Spec 018 T3: slice drags inside the editor (swap, move to the end, remove off the window, cancel).
describe("RingEditorDrag slice drags (spec 018 T3)", function()
  local ns, Editor, Drag

  -- Saved ring "1" with items 111, 222, 333 (and an empty ring "2"), editor open on ring 1.
  local function Init(slices)
    local list = { { id = "1", slices = slices or {
      { kind = "item", id = 111 }, { kind = "item", id = 222 }, { kind = "item", id = 333 } } },
      { id = "2", slices = {} } }
    ns = wow.LoadAndInit({ savedVariables = { SofaboundCharDB = { rings = { list = list } } } })
    for id, name in pairs({ [111] = "Conjured Bread", [222] = "Healing Potion", [333] = "Linen Bandage",
        [444] = "Wool Cloth" }) do
      wow.items[id] = { spell = true, name = name, icon = id, count = 1 }
    end
    Editor, Drag = ns.RingEditor, ns.RingEditorDrag
    assert.is_true(Editor.Open())
    wow.chat, wow.actionCalls = {}, {}
  end

  local function W() return Editor.GetWidgets() end
  local function State() return Editor.GetState() end
  local function Slot(n) return W().slots[n] end
  local function Ids(i)
    local out = {}
    for n, slice in ipairs(SofaboundCharDB.rings.list[i or 1].slices) do out[n] = slice.id end
    return out
  end
  local function Pointer() return Drag.Pointer() end
  local function PointerShown() return Pointer() ~= nil and Pointer():IsShown() end
  local function Run(text) SlashCmdList.SOFABOUND(text) end
  local function NextFrame() wow.AdvanceTime(0.02) end
  -- The chat lines without the addon's prefix.
  local function Chat()
    local out = {}
    for n, line in ipairs(wow.chat) do out[n] = (line:gsub("^.-|r: ", "")) end
    return out
  end

  -- Starts a drag on slot `n` (asserting it started; the left button held, as the client only
  -- starts a drag while it is) and leaves the pointer over nothing.
  local function Start(n)
    wow.SetMouseButtonDown("LeftButton", true)
    assert.is_true(wow.DragStart(Slot(n)))
    assert.is_true(Drag.IsDraggingSlice())
  end

  -- Ends the drag on the source slot `from` with the pointer over `...`.
  local function EndOver(from, ...)
    wow.SetMouseOver(...)
    wow.DragStop(Slot(from))
  end

  before_each(function() Init() end)

  it("slots are registered for left-button drags", function()
    for n = 1, 8 do assert.is_true(Slot(n).dragButtons.LeftButton == true, n) end
  end)

  describe("where the drag ends (AC7, AC8)", function()
    it("AC7: onto a filled slot swaps; focus as the controller move", function()
      Start(1)
      EndOver(1, Slot(3), Editor.GetFrame())
      assert.same({ 333, 222, 111 }, Ids())
      assert.equal("browse", State().mode)
      assert.equal("slots", State().area)
      assert.equal(3, State().slot)
      assert.equal(0, #wow.chat)
      assert.is_false(Drag.IsDraggingSlice())
      assert.is_false(PointerShown())
    end)

    it("AC7: onto an empty slot moves it to the end (packed)", function()
      Start(1)
      EndOver(1, Slot(6), Editor.GetFrame())
      assert.same({ 222, 333, 111 }, Ids())
      assert.equal(3, State().slot)
      assert.equal(0, #wow.chat)
    end)

    it("AC7: the last slice onto an empty slot stays put", function()
      Start(3)
      EndOver(3, Slot(5), Editor.GetFrame())
      assert.same({ 111, 222, 333 }, Ids())
      assert.equal(3, State().slot)
    end)

    it("AC7: onto its own slot, a tab, a panel button or the background changes nothing", function()
      for _, over in ipairs({ { Slot(2) }, { W().tabs[2] }, { W().buttons[1] }, {} }) do
        over[#over + 1] = Editor.GetFrame()
        Start(2)
        EndOver(2, unpack(over))
        assert.same({ 111, 222, 333 }, Ids())
        assert.equal(0, #wow.chat)
        assert.equal(1, State().selected)
        NextFrame()
      end
    end)

    it("AC8: outside the window removes it, later slices shift down, prints RemoveSlot's text", function()
      Start(1)
      EndOver(1) -- over nothing of the editor
      assert.same({ 222, 333 }, Ids())
      assert.same({ "Removed Conjured Bread from Ring 1." }, Chat())
      assert.same({}, wow.uiErrors) -- a success is chat only (spec 032 AC4)
      assert.equal("Healing Potion", Slot(1).name:GetText())
      assert.is_false(PointerShown())
    end)

    it("AC4 (spec 032): outside the window with RemoveSlot refusing is red with no chat line", function()
      ns.Rings.RemoveSlot = function() return false, "No remove." end
      Start(1)
      EndOver(1) -- over nothing of the editor
      assert.same({}, Chat())
      assert.equal(1, #wow.uiErrors)
      assert.equal("No remove.", wow.uiErrors[1].text)
      assert.is_true(wow.uiErrors[1].external)
      assert.same({ 111, 222, 333 }, Ids())
    end)

    it("AC8: over the footer counts as outside", function()
      Start(2)
      EndOver(2, W().footer)
      assert.same({ 111, 333 }, Ids())
      assert.same({ "Removed Healing Potion from Ring 1." }, Chat())
    end)

    it("AC8: the only slice of a 1-slice ring dragged off the window", function()
      Init({ { kind = "item", id = 444 } })
      Start(1)
      EndOver(1)
      assert.same({}, Ids())
      assert.same({ "Removed Wool Cloth from Ring 1." }, Chat())
      assert.equal("browse", State().mode)
    end)

    it("a click on the release that ended the drag is swallowed", function()
      Start(1)
      EndOver(1, Slot(1), Editor.GetFrame())
      Slot(1):Click() -- the client may send it on the same release
      assert.equal("browse", State().mode) -- no controller-style pick-up
      assert.same({ 111, 222, 333 }, Ids())
      NextFrame()
      Slot(1):Click() -- a later click acts as before (picks the slice up)
      assert.equal("move", State().mode)
    end)
  end)

  describe("while dragging", function()
    it("the source slot draws as held and the pointer icon shows the slice", function()
      Start(2)
      assert.equal("browse", State().mode)
      assert.is_true(Slot(2).held:IsShown())
      assert.equal(0.5, Slot(2).icon:GetAlpha())
      assert.is_false(Slot(1).held:IsShown())
      assert.equal(1, Slot(1).icon:GetAlpha())
      assert.is_true(PointerShown())
      assert.equal(222, Pointer().icon:GetTexture())
      assert.equal("TOOLTIP", Pointer():GetFrameStrata())
      assert.is_false(Pointer():IsMouseEnabled())
      assert.is_nil(Pointer():GetName())
      EndOver(2, Slot(2), Editor.GetFrame())
      assert.is_false(Slot(2).held:IsShown())
      assert.equal(1, Slot(2).icon:GetAlpha())
    end)

    it("the pointer icon follows GetCursorPosition, divided by UIParent's scale", function()
      UIParent.effectiveScale = 2
      wow.SetCursorPosition(300, 200)
      Start(1)
      local _, rel, relPoint, x, y = Pointer():GetPoint(1)
      assert.equal(UIParent, rel)
      assert.equal("BOTTOMLEFT", relPoint)
      assert.same({ 150, 100 }, { x, y })
      wow.SetCursorPosition(500, 80)
      wow.RunOnUpdate(0.02)
      _, _, _, x, y = Pointer():GetPoint(1)
      assert.same({ 250, 40 }, { x, y })
    end)

    it("AC10: nothing goes on the game cursor for the whole drag", function()
      Start(1)
      wow.RunOnUpdate(0.02)
      EndOver(1, Slot(3), Editor.GetFrame())
      NextFrame()
      Start(2)
      EndOver(2)
      assert.same({}, wow.actionCalls)
      assert.is_nil(wow.cursor)
      assert.is_nil(GetCursorInfo())
    end)
  end)

  describe("cancel (AC9)", function()
    local function AssertCancelled()
      assert.is_false(Drag.IsDraggingSlice())
      assert.is_false(PointerShown())
      -- A later OnDragStop (the left button comes up) does nothing, even off the window.
      if Slot(1):IsVisible() then EndOver(1) end
      assert.same({ 111, 222, 333 }, Ids())
      assert.equal(0, #wow.chat)
      assert.same({}, wow.actionCalls)
    end

    it("a right-click", function()
      Start(1)
      wow.SetMouseButtonDown("RightButton", true)
      wow.RunOnUpdate(0.02)
      assert.is_false(Slot(1).held:IsShown())
      AssertCancelled()
    end)

    it("a right button already down at the start doesn't cancel; a new press does", function()
      wow.SetMouseButtonDown("RightButton", true)
      Start(1)
      wow.RunOnUpdate(0.02)
      assert.is_true(Drag.IsDraggingSlice())
      wow.SetMouseButtonDown("RightButton", false)
      wow.RunOnUpdate(0.02)
      assert.is_true(Drag.IsDraggingSlice())
      wow.SetMouseButtonDown("RightButton", true)
      wow.RunOnUpdate(0.02)
      AssertCancelled()
    end)

    it("the close button / Escape (Hide)", function()
      Start(1)
      Editor.GetFrame():Hide() -- what UISpecialFrames does on Escape
      AssertCancelled()
      assert.is_false(Editor.IsShown())
    end)

    it("Close()", function()
      Start(1)
      Editor.Close()
      AssertCancelled()
    end)

    it("entering combat", function()
      Start(1)
      wow.inCombat = true
      wow.FireEvent("PLAYER_REGEN_DISABLED")
      assert.is_false(Editor.IsShown())
      AssertCancelled()
      wow.inCombat = false
    end)

    it("a controller press cancels first, then acts as today", function()
      Start(1)
      wow.chat = {}
      wow.PressKey("PADDRIGHT")
      AssertCancelled()
      assert.is_false(Slot(1).held:IsShown())
      assert.equal("browse", State().mode)
    end)

    it("a controller A press cancels and then picks up as today", function()
      State().area, State().slot = "slots", 2
      Start(1)
      wow.PressKey("PAD1")
      assert.is_false(Drag.IsDraggingSlice())
      assert.is_false(PointerShown())
      assert.equal("move", State().mode)
      assert.equal(2, State().held)
      EndOver(1) -- the left button comes up off the window: nothing
      assert.same({ 111, 222, 333 }, Ids())
    end)

    it("the ring changed by a slash edit mid-drag: stop right away, no edit", function()
      Start(3)
      Run("ring 1 remove 1")
      wow.chat = {}
      assert.is_false(Slot(3).held:IsShown()) -- the held look follows the slice, not the slot
      assert.is_false(PointerShown())
      assert.is_false(Drag.IsDraggingSlice())
      assert.is_true(Drag.StartSliceDrag(1)) -- a new drag can start
      Drag.StopSliceDrag()
      EndOver(3)
      assert.same({ 222, 333 }, Ids())
      assert.equal(0, #wow.chat)
      assert.is_false(PointerShown())
    end)

    it("a different ring selected mid-drag (slash delete): stop, no edit", function()
      Start(1)
      Run("ring 1 delete")
      assert.is_false(PointerShown())
      assert.is_false(Drag.IsDraggingSlice())
      wow.chat = {}
      EndOver(1)
      assert.equal(0, #wow.chat)
      assert.same({}, Ids(1)) -- ring 2 (now first) untouched
    end)
  end)

  describe("a lost OnDragStop", function()
    it("the left button up with no OnDragStop finishes next frame (swap); a late DragStop: nothing", function()
      Start(1)
      wow.RunOnUpdate(0.02)
      assert.is_true(Drag.IsDraggingSlice()) -- still held: keeps going
      wow.SetMouseOver(Slot(3), Editor.GetFrame())
      wow.SetMouseButtonDown("LeftButton", false)
      wow.RunOnUpdate(0.02)
      assert.is_false(Drag.IsDraggingSlice())
      assert.is_false(PointerShown())
      assert.is_false(Slot(1).held:IsShown())
      assert.same({ 333, 222, 111 }, Ids())
      assert.equal(3, State().slot)
      assert.equal(0, #wow.chat)
      wow.DragStop(Slot(1)) -- the release's OnDragStop, after the icon's update: nothing
      assert.same({ 333, 222, 111 }, Ids())
      assert.equal(0, #wow.chat)
      NextFrame()
      Start(2)
      EndOver(2, Slot(3), Editor.GetFrame())
      assert.same({ 333, 111, 222 }, Ids())
    end)

    it("the left button up with no OnDragStop outside the window removes the slice once", function()
      Start(1)
      wow.SetMouseOver() -- over nothing of the editor
      wow.SetMouseButtonDown("LeftButton", false)
      wow.RunOnUpdate(0.02)
      assert.is_false(Drag.IsDraggingSlice())
      assert.is_false(PointerShown())
      assert.same({ 222, 333 }, Ids())
      assert.same({ "Removed Conjured Bread from Ring 1." }, Chat())
      wow.DragStop(Slot(1)) -- a late OnDragStop: no second remove, no second message
      wow.RunOnUpdate(0.02)
      assert.same({ 222, 333 }, Ids())
      assert.same({ "Removed Conjured Bread from Ring 1." }, Chat())
    end)

    it("the slot's slice changed without a redraw: the icon's update stops the drag", function()
      Start(2)
      local slices = SofaboundCharDB.rings.list[1].slices
      slices[2], slices[3] = slices[3], slices[2] -- changed behind the editor's back
      wow.RunOnUpdate(0.02)
      assert.is_false(Drag.IsDraggingSlice())
      assert.is_false(PointerShown())
    end)
  end)

  describe("a click after a cancel", function()
    it("a click on the release after a right-click cancel is swallowed", function()
      Start(1)
      wow.SetMouseButtonDown("RightButton", true)
      wow.RunOnUpdate(0.02)
      assert.is_false(Drag.IsDraggingSlice())
      wow.SetMouseButtonDown("RightButton", false)
      NextFrame()
      EndOver(1, Slot(1), Editor.GetFrame()) -- the release: OnDragStop, then maybe OnClick
      Slot(1):Click()
      assert.equal("browse", State().mode)
      assert.same({ 111, 222, 333 }, Ids())
      NextFrame()
      Slot(1):Click()
      assert.equal("move", State().mode)
    end)
  end)

  describe("ignored starts (AC12)", function()
    local function AssertNoStart(n)
      wow.DragStart(Slot(n))
      assert.is_false(Drag.IsDraggingSlice())
      assert.is_true(Pointer() == nil or not Pointer():IsShown())
    end

    it("on an empty slot", function()
      AssertNoStart(5)
    end)

    it("with something on the game cursor", function()
      wow.SetCursor("item", 444)
      AssertNoStart(1)
      assert.same({ "item", 444 }, { GetCursorInfo() })
      assert.same({}, wow.actionCalls)
    end)

    it("in the Add picker", function()
      Slot(5):Click()
      assert.equal("picker", State().mode)
      assert.is_false(Drag.StartSliceDrag(1))
    end)

    it("in the Clear and Delete confirms", function()
      W().buttons[1]:Click()
      assert.equal("confirm", State().mode)
      AssertNoStart(1)
      W().confirm.cancel:Click()
      W().buttons[2]:Click()
      AssertNoStart(1)
    end)

    it("in the place picker and its replace confirm", function()
      wow.InstallGamepadUI()
      wow.InstallMacros()
      wow.InstallActionBar()
      wow.actions[ns.RingBarActions.StorageSlot(1, 1)] = { type = "item", id = 111, texture = 111 }
      wow.PressKey("PAD4")
      assert.equal("place", State().mode)
      assert.is_false(Drag.StartSliceDrag(1))
      wow.PressKey("PAD1")
      assert.equal("placeConfirm", State().mode)
      assert.is_false(Drag.StartSliceDrag(1))
      assert.is_false(Drag.IsDraggingSlice())
    end)

    it("during a controller move", function()
      State().area, State().slot = "slots", 1
      wow.PressKey("PAD1")
      assert.equal("move", State().mode)
      AssertNoStart(2)
    end)

    it("while renaming", function()
      W().buttons[3]:Click()
      assert.is_true(Editor.IsRenaming())
      AssertNoStart(1)
    end)

    it("in combat", function()
      wow.inCombat = true
      AssertNoStart(1)
      wow.inCombat = false
    end)
  end)
end)

-- Spec 018 T4: a ring tab drag puts the ring's macro on the game cursor (PickUpRingMacro).
describe("RingEditorDrag ring tab drags (spec 018 T4)", function()
  local ns, Editor, Drag

  -- Saved rings "1" (one item) and "2" (empty), the macro API installed, editor open on ring 1.
  local function Init(withMacros)
    local list = { { id = "1", slices = { { kind = "item", id = 111 } } }, { id = "2", slices = {} } }
    ns = wow.LoadAndInit({ savedVariables = { SofaboundCharDB = { rings = { list = list } } } })
    if withMacros ~= false then wow.InstallMacros() end
    wow.items[111] = { spell = true, name = "Conjured Bread", icon = 111, count = 1 }
    Editor, Drag = ns.RingEditor, ns.RingEditorDrag
    assert.is_true(Editor.Open())
    wow.chat, wow.actionCalls = {}, {}
  end

  local function W() return Editor.GetWidgets() end
  local function State() return Editor.GetState() end
  local function Tab(i) return W().tabs[i] end
  local function MacroName(id) return ns.RingData.Names(id).macro end
  local function MacroIndex(id) return _G.GetMacroIndexByName(MacroName(id)) end
  local function NextFrame() wow.AdvanceTime(0.02) end
  local function Calls(kind)
    local n = 0
    for _, call in ipairs(wow.actionCalls) do
      if call.kind == kind then n = n + 1 end
    end
    return n
  end
  local function Chat()
    local out = {}
    for n, line in ipairs(wow.chat) do out[n] = (line:gsub("^.-|r: ", "")) end
    return out
  end
  local function Focus()
    local s = State()
    return { s.selected, s.area, s.tab, s.slot }
  end
  -- The red refusals (spec 032), as texts.
  local function Errors()
    local out = {}
    for n, e in ipairs(wow.uiErrors) do
      assert.is_true(e.external)
      out[n] = e.text
    end
    return out
  end
  -- Runs `fn` with ShowError and ns.Print logged in call order; returns the log.
  local function CallLog(fn)
    local log, showError, print = {}, ns.RingBarActions.ShowError, ns.Print
    ns.RingBarActions.ShowError = function(text) log[#log + 1] = "red:" .. text end
    ns.Print = function(text) log[#log + 1] = "chat:" .. text end
    fn()
    ns.RingBarActions.ShowError, ns.Print = showError, print
    return log
  end

  before_each(function() Init() end)

  it("ring tabs are registered for left-button drags", function()
    for i = 1, 2 do assert.is_true(Tab(i).dragButtons.LeftButton == true, i) end
  end)

  it("AC11: creates the ring's macro and puts it on the cursor; no chat line", function()
    local before = Focus()
    assert.is_true(wow.DragStart(Tab(2)))
    local index = MacroIndex("2")
    assert.is_true(index > 0)
    assert.equal("/click " .. ns.RingData.Names("2").button, wow.macros.character[1].body)
    assert.same({ { kind = "PickupMacro", arg = index, inCombat = false } }, wow.actionCalls)
    assert.same({ "macro", index }, { GetCursorInfo() })
    assert.same({}, Chat())
    assert.same(before, Focus()) -- the selected ring and the focus don't change
    assert.equal("browse", State().mode)
    assert.same({ 111 }, { SofaboundCharDB.rings.list[1].slices[1].id })
  end)

  it("AC11: a second drag reuses the macro", function()
    wow.DragStart(Tab(1))
    local index = MacroIndex("1")
    wow.DragStop(Tab(1))
    ClearCursor()
    NextFrame()
    wow.actionCalls = {}
    assert.is_true(wow.DragStart(Tab(1)))
    assert.equal(1, #wow.macros.character)
    assert.equal(index, MacroIndex("1"))
    assert.same({ "macro", index }, { GetCursorInfo() })
  end)

  it("AC11: character macro slots full prints the message and picks up nothing", function()
    wow.FillCharacterMacros(30)
    local before = Focus()
    wow.DragStart(Tab(2)) -- runs the script; nothing starts
    assert.same({}, Chat())
    assert.same({ ns.Rings.CHAR_MACROS_FULL_TEXT }, Errors())
    assert.equal(0, Calls("PickupMacro"))
    assert.is_nil(GetCursorInfo())
    assert.same(before, Focus())
  end)

  it("AC11: an older account macro's note is printed, as Place on action bar does", function()
    wow.macros.account[1] = { name = MacroName("1"), icon = 1, body = "", perCharacter = false }
    assert.is_true(wow.DragStart(Tab(1)))
    assert.same({ ns.Rings.OldAccountMacroText(MacroName("1")) }, Chat())
    assert.same({}, wow.uiErrors)
    assert.equal(1, Calls("PickupMacro"))
  end)

  it("AC6 (spec 032): a refusal with a note shows the red refusal first, then the chat note", function()
    ns.Rings.EnsureMacro = function() return nil, "Macros full.", "Old note." end
    local log = CallLog(function() wow.DragStart(Tab(1)) end)
    assert.same({ "red:Macros full.", "chat:Old note." }, log)
    assert.equal(0, Calls("PickupMacro"))
    assert.is_nil(GetCursorInfo())
  end)

  it("AC6 (spec 032): a success with a note puts the note in chat and nothing red", function()
    ns.Rings.EnsureMacro = function() return 5, nil, "Old note." end
    local log = CallLog(function() wow.DragStart(Tab(1)) end)
    assert.same({ "chat:Old note." }, log)
  end)

  it("AC11: without the macro API, prints the refusal and picks up nothing", function()
    Init(false)
    wow.DragStart(Tab(1)) -- runs the script; nothing starts
    assert.same({}, Chat())
    assert.same({ ns.Rings.NO_MACROS_TEXT }, Errors())
    assert.equal(0, Calls("PickupMacro"))
    assert.is_nil(GetCursorInfo())
  end)

  it("AC12: \"Add ring\" never starts a tab drag", function()
    local add = Tab(3)
    assert.truthy(add)
    wow.DragStart(add)
    assert.is_false(Drag.StartTabDrag(3))
    assert.is_false(Drag.StartTabDrag(0))
    assert.is_false(Drag.StartTabDrag(nil))
    assert.same({}, wow.actionCalls)
    assert.same({}, wow.macros.character)
  end)

  it("AC12: doesn't start with something on the game cursor or during a slice drag", function()
    wow.SetCursor("item", 222)
    wow.DragStart(Tab(1)) -- runs the script; nothing starts
    assert.same({ "item", 222 }, { GetCursorInfo() })
    ClearCursor()
    wow.actionCalls = {}
    wow.SetMouseButtonDown("LeftButton", true)
    assert.is_true(wow.DragStart(W().slots[1]))
    assert.is_false(Drag.StartTabDrag(2))
    assert.same({}, wow.actionCalls)
  end)

  describe("ignored outside browse (AC12)", function()
    local function AssertNoStart()
      wow.chat, wow.actionCalls = {}, {}
      wow.DragStart(Tab(1)) -- runs the script; nothing starts
      assert.is_false(Drag.StartTabDrag(2))
      assert.same({}, wow.actionCalls)
      assert.same({}, wow.chat)
      assert.same({}, wow.macros.character)
    end

    it("in the Add picker", function()
      W().slots[5]:Click()
      assert.equal("picker", State().mode)
      AssertNoStart()
    end)

    it("in the Clear and Delete confirms", function()
      W().buttons[1]:Click()
      assert.equal("confirm", State().mode)
      AssertNoStart()
      W().confirm.cancel:Click()
      W().buttons[2]:Click()
      assert.equal("confirm", State().mode)
      AssertNoStart()
    end)

    it("in the place picker and its replace confirm", function()
      wow.InstallGamepadUI()
      wow.InstallActionBar()
      wow.actions[ns.RingBarActions.StorageSlot(1, 1)] = { type = "item", id = 111, texture = 111 }
      wow.PressKey("PAD4")
      assert.equal("place", State().mode)
      -- The place picker made ring 1's macro; a tab drag must not pick it up.
      wow.chat, wow.actionCalls = {}, {}
      assert.is_false(Drag.StartTabDrag(1))
      wow.PressKey("PAD1")
      assert.equal("placeConfirm", State().mode)
      wow.actionCalls = {}
      assert.is_false(Drag.StartTabDrag(1))
      assert.equal(0, Calls("PickupMacro"))
    end)

    it("during a controller move", function()
      State().area, State().slot = "slots", 1
      wow.PressKey("PAD1")
      assert.equal("move", State().mode)
      AssertNoStart()
    end)

    it("while renaming", function()
      W().buttons[3]:Click()
      assert.is_true(Editor.IsRenaming())
      AssertNoStart()
    end)

    it("in combat and with the editor hidden", function()
      wow.inCombat = true
      AssertNoStart()
      wow.inCombat = false
      Editor.Close()
      AssertNoStart()
    end)
  end)

  describe("the release of a tab drag", function()
    it("a click on the same tab before or with OnDragStop is swallowed (no select, no message)", function()
      local before = Focus()
      wow.DragStart(Tab(2))
      local index = MacroIndex("2")
      Tab(2):Click() -- the client may send OnClick before OnDragStop
      wow.DragStop(Tab(2))
      Tab(2):Click() -- or after it, in the same frame
      wow.ReceiveDrag(Tab(2))
      assert.same(before, Focus())
      assert.same({}, Chat())
      assert.same({ "macro", index }, { GetCursorInfo() })
      assert.equal(0, Calls("ClearCursor"))
    end)

    it("dropping the macro on the editor later is a normal drop: the can't-hold text", function()
      wow.DragStart(Tab(2))
      local index = MacroIndex("2")
      wow.DragStop(Tab(2))
      NextFrame()
      wow.ReceiveDrag(Tab(2))
      assert.same({ "Rings can't hold that." }, Errors())
      assert.same({}, Chat())
      assert.equal(2, State().selected) -- a drop on a tab selects it (T2 rule)
      NextFrame()
      wow.ReceiveDrag(W().slots[1])
      assert.same({ "Rings can't hold that.", "Rings can't hold that." }, Errors())
      assert.same({ "macro", index }, { GetCursorInfo() })
      assert.equal(0, Calls("ClearCursor"))
    end)

    it("released over another tab: a normal drop there", function()
      wow.DragStart(Tab(1))
      wow.ReceiveDrag(Tab(2))
      assert.same({ "Rings can't hold that." }, Errors())
      assert.equal(2, State().selected)
    end)

    it("a macro from elsewhere on the same tab is not swallowed", function()
      wow.DragStart(Tab(2))
      ClearCursor()
      wow.macros.character[#wow.macros.character + 1] = { name = "Other", icon = 1, body = "", perCharacter = true }
      wow.SetCursor("macro", MacroIndex("2") + 1)
      wow.ReceiveDrag(Tab(2))
      assert.same({ "Rings can't hold that." }, Errors())
    end)
  end)

  it("AC13: a plain click on a ring tab still selects it; Y still opens the slot picker", function()
    Tab(2):Click()
    assert.equal(2, State().selected)
    assert.same({}, wow.actionCalls)
    wow.InstallGamepadUI()
    wow.InstallActionBar()
    wow.PressKey("PAD4")
    assert.equal("place", State().mode)
  end)
end)

-- Spec 018 T5: the Back button of the two pickers, and the window height that makes room for it.
describe("RingEditor Back button (spec 018 T5)", function()
  local ns, Editor
  local TALL, NORMAL = 352 + 26 + 10, 352

  local function Init(opts)
    opts = opts or {}
    local list = opts.list or { { id = "1", slices = { { kind = "item", id = 111 } } }, { id = "2", slices = {} } }
    ns = wow.LoadAndInit({ savedVariables = { SofaboundCharDB = { rings = { list = list } } } })
    wow.items[111] = { spell = true, name = "Conjured Bread", icon = 111, count = 1 }
    wow.items[222] = { name = "Healing Potion", icon = 222, count = 1, spell = "Heal" }
    wow.items[111].spell = true
    wow.bags[0] = { size = 2, 111, 222 }
    wow.InstallGamepadUI()
    wow.InstallMacros()
    wow.InstallActionBar()
    if opts.setup then opts.setup() end
    Editor = ns.RingEditor
    if opts.open ~= false then assert.is_true(Editor.Open()) end
  end

  local function W() return Editor.GetWidgets() end
  local function State() return Editor.GetState() end
  local function Frame() return _G.SofaboundRing_Editor end
  local function Run(text) SlashCmdList.SOFABOUND(text) end
  local function Top(widget) return select(5, widget:GetPoint(1)) end
  local function ButtonIndex(name)
    for i, b in ipairs(W().buttons) do if b.buttonName == name then return i end end
  end
  local function Snapshot()
    local st = State()
    local back = st.placeReturn
    return {
      area = st.area, tab = st.tab, slot = st.slot, button = st.button, selected = st.selected,
      mode = st.mode, back = back and { back.area, back.tab, back.slot, back.button } or false,
    }
  end
  local function AssertBrowseAndNormal()
    assert.equal("browse", State().mode)
    assert.equal(NORMAL, Frame():GetHeight())
    assert.equal(600, Frame():GetWidth())
    assert.same({ "TOP", _G.UIParent, "CENTER", 0, 176 }, { Frame():GetPoint(1) })
    assert.is_false(W().back:IsShown())
  end

  after_each(function() _G.BACK = nil end)

  it("browse: normal height, Back hidden, unnamed and not a panel button", function()
    Init()
    assert.equal(NORMAL, Frame():GetHeight())
    assert.is_false(W().back:IsShown())
    assert.is_nil(W().back:GetName())
    for _, b in ipairs(W().buttons) do assert.not_equal(W().back, b) end
    assert.same({ "TOP", _G.UIParent, "CENTER", 0, 176 }, { Frame():GetPoint(1) })
    assert.equal(1, Frame():GetNumPoints())
    assert.equal(600, Frame():GetWidth())
  end)

  describe("Add slice picker", function()
    it("taller and 96 px wider, anchor moved 48 px right (one point), Back below the picker", function()
      Init()
      local normalInset = Frame().tabInset:GetHeight()
      W().slots[2]:Click()
      assert.equal("picker", State().mode)
      assert.equal(TALL, Frame():GetHeight())
      assert.is_true(W().back:IsShown())
      local point, rel, relPoint, x, y = W().back:GetPoint(1)
      assert.same({ "BOTTOMLEFT", Frame(), "BOTTOMLEFT", 200 }, { point, rel, relPoint, x })
      local pickerBottom = Top(W().picker) - W().picker:GetHeight()
      assert.is_true(-(TALL - y - 26) < pickerBottom)
      assert.equal(200, select(4, W().picker:GetPoint(1)))
      assert.equal(480, W().picker:GetWidth())
      assert.equal(696, Frame():GetWidth())
      assert.same({ "TOP", _G.UIParent, "CENTER", 48, 176 }, { Frame():GetPoint(1) })
      assert.equal(1, Frame():GetNumPoints())
      -- the tab inset follows the window's height
      local inset = Frame().tabInset
      assert.equal(36, inset:GetHeight() - normalInset)
      W().back:Click()
      assert.equal(normalInset, inset:GetHeight())
      AssertBrowseAndNormal()
    end)

    it("Back and B return the window to 600 wide at x 0; closing with the picker open does too", function()
      Init()
      W().slots[2]:Click()
      assert.equal(696, Frame():GetWidth())
      W().back:Click()
      AssertBrowseAndNormal()
      W().slots[2]:Click()
      wow.PressKey("PAD2")
      AssertBrowseAndNormal()
      W().slots[2]:Click()
      Frame():Hide()
      assert.is_true(Editor.Open())
      AssertBrowseAndNormal()
    end)

    it("Back restores the focus exactly as PAD2 does", function()
      local function Run1(useBack)
        Init()
        State().area, State().slot = "slots", 2
        wow.PressKey("PAD1")
        assert.equal("picker", State().mode)
        if useBack then W().back:Click() else wow.PressKey("PAD2") end
        return Snapshot()
      end
      local viaPad = Run1(false)
      local viaBack = Run1(true)
      assert.same(viaPad, viaBack)
      assert.equal("slots", viaBack.area)
      assert.equal(2, viaBack.slot)
    end)

    it("Back restores the focus after a mouse click on the empty slot", function()
      local function Run1(useBack)
        Init()
        W().slots[2]:Click()
        if useBack then W().back:Click() else wow.PressKey("PAD2") end
        return Snapshot()
      end
      assert.same(Run1(false), Run1(true))
    end)
  end)

  describe("slot picker", function()
    -- Opens it from: "tab" (Y on a tab), "slot" (Y on a slot), "button" (the Place button).
    local function Open(from)
      Init()
      if from == "tab" then
        State().area = "tabs"
        wow.PressKey("PAD4")
      elseif from == "slot" then
        State().area, State().slot = "slots", 3
        wow.PressKey("PAD4")
      else
        W().buttons[ButtonIndex("place")]:Click()
      end
      assert.equal("place", State().mode)
    end

    local function Copy(t)
      local out = {}
      for k, v in pairs(t) do out[k] = type(v) == "table" and Copy(v) or v end
      return out
    end

    for _, from in ipairs({ "tab", "slot", "button" }) do
      it("taller with Back shown; Back restores the focus like PAD2 (opened from " .. from .. ")", function()
        local function Run1(useBack)
          Open(from)
          assert.equal(TALL, Frame():GetHeight())
          assert.equal(600, Frame():GetWidth()) -- taller, but not wider (spec 030)
          assert.same({ "TOP", _G.UIParent, "CENTER", 0, 176 }, { Frame():GetPoint(1) })
          assert.is_true(W().back:IsShown())
          local pickerBottom = Top(W().barPicker) - W().barPicker:GetHeight()
          assert.is_true(-(TALL - select(5, W().back:GetPoint(1)) - 26) < pickerBottom)
          local actions, calls = Copy(wow.actions), Copy(wow.actionCalls)
          if useBack then W().back:Click() else wow.PressKey("PAD2") end
          assert.same(actions, wow.actions)
          assert.same(calls, wow.actionCalls)
          assert.is_nil(State().placeReturn)
          return Snapshot()
        end
        local viaPad = Run1(false)
        local viaBack = Run1(true)
        assert.same(viaPad, viaBack)
        AssertBrowseAndNormal()
      end)
    end

    it("Back stays hidden in the replace confirm, and a click there does nothing", function()
      Open("tab")
      wow.actions[ns.RingBarActions.StorageSlot(1, 1)] = { type = "spell", id = 1, texture = 9 }
      wow.PressKey("PAD1")
      assert.equal("placeConfirm", State().mode)
      assert.is_false(W().back:IsShown())
      assert.equal(TALL, Frame():GetHeight())
      W().back:Click()
      assert.equal("placeConfirm", State().mode)
      wow.PressKey("PAD2")
      assert.equal("place", State().mode)
      assert.is_true(W().back:IsShown())
    end)

    it("a successful place ends at normal height with Back hidden", function()
      Open("tab")
      wow.PressKey("PAD1") -- an empty slot: places the ring's macro
      AssertBrowseAndNormal()
    end)

    it("Escape (the window hiding) from the picker: browse, and the next Open is normal", function()
      Open("tab")
      Frame():Hide()
      assert.equal("browse", State().mode)
      assert.is_true(Editor.Open())
      AssertBrowseAndNormal()
    end)
  end)

  it("Escape from the Add picker: browse, and the next Open is normal", function()
    Init()
    W().slots[2]:Click()
    Frame():Hide()
    assert.equal("browse", State().mode)
    assert.is_true(Editor.Open())
    AssertBrowseAndNormal()
  end)

  it("hidden with no rings (the hint shows)", function()
    Init({ list = {} })
    AssertBrowseAndNormal()
    assert.is_true(W().hint:IsShown())
  end)

  it("hidden in the Clear and Delete confirms", function()
    Init()
    for _, name in ipairs({ "clear", "delete" }) do
      W().buttons[ButtonIndex(name)]:Click()
      assert.equal("confirm", State().mode)
      assert.equal(NORMAL, Frame():GetHeight())
      assert.is_false(W().back:IsShown())
      wow.PressKey("PAD2")
    end
  end)

  it("hidden during rename", function()
    Init()
    W().buttons[ButtonIndex("rename")]:Click()
    assert.is_true(Editor.IsRenaming())
    assert.equal(NORMAL, Frame():GetHeight())
    assert.is_false(W().back:IsShown())
  end)

  it("hidden during a controller move", function()
    Init()
    State().area, State().slot = "slots", 1
    wow.PressKey("PAD1")
    assert.equal("move", State().mode)
    assert.equal(NORMAL, Frame():GetHeight())
    assert.is_false(W().back:IsShown())
  end)

  it("a successful add ends at normal height with Back hidden", function()
    Init()
    W().slots[2]:Click()
    assert.equal("picker", State().mode)
    wow.PressKey("PADDDOWN") -- the first row is already in the ring (dimmed)
    wow.PressKey("PAD1")
    AssertBrowseAndNormal()
    assert.equal(2, ns.Rings.Get("1") and #ns.Rings.Get("1").record.slices)
  end)

  it("a slash edit that drops the picker ends at normal height with Back hidden", function()
    Init()
    W().slots[2]:Click()
    assert.equal(TALL, Frame():GetHeight())
    Run("ring 1 clear")
    AssertBrowseAndNormal()
  end)

  it("a click while the editor is hidden is ignored", function()
    Init()
    W().slots[2]:Click()
    local back = W().back
    Frame():Hide()
    State().mode = "picker" -- as if a stale state were left behind
    back:Click()
    assert.equal("picker", State().mode)
  end)

  it("a click is ignored in combat", function()
    Init()
    W().slots[2]:Click()
    wow.inCombat = true
    W().back:Click()
    wow.inCombat = false
    assert.equal("picker", State().mode)
  end)

  describe("label", function()
    it("is Blizzard's BACK string, read when the window is made", function()
      _G.BACK = "Retour"
      Init()
      assert.equal("Retour", W().back:GetText())
    end)

    it("falls back to Back when BACK is missing or empty", function()
      Init()
      assert.equal("Back", W().back:GetText())
      _G.BACK = ""
      Init()
      assert.equal("Back", W().back:GetText())
    end)

    it("the flat fallback (no UIPanelButtonTemplate) shows the label and a click still works", function()
      Init({ setup = function() wow.missingTemplates.UIPanelButtonTemplate = true end })
      assert.is_false(W().back.templated)
      assert.equal("Back", W().back.label:GetText())
      W().slots[2]:Click()
      assert.is_true(W().back:IsShown())
      W().back:Click()
      AssertBrowseAndNormal()
    end)
  end)
end)

-- Spec 023 T4: the Style row is not a drop target and takes no drag.
describe("RingEditorDrag and the Style row (spec 023 T4)", function()
  local ns, Editor, Drag

  local function Init()
    local list = { { id = "1", slices = { { kind = "item", id = 111 }, { kind = "item", id = 222 } } },
      { id = "2", slices = {} } }
    ns = wow.LoadAndInit({ savedVariables = { SofaboundCharDB = { rings = { list = list } } } })
    for id, name in pairs({ [111] = "Conjured Bread", [222] = "Healing Potion", [333] = "Linen Bandage" }) do
      wow.items[id] = { spell = true, name = name, icon = id, count = 1 }
    end
    Editor, Drag = ns.RingEditor, ns.RingEditorDrag
    assert.is_true(Editor.Open())
    wow.chat, wow.actionCalls = {}, {}
  end

  local function W() return Editor.GetWidgets() end
  local function Saved() return SofaboundCharDB.rings.list[1] end

  after_each(function()
    local errors, blocked = wow.errors, wow.blocked
    assert.same({}, errors)
    assert.same({}, blocked)
  end)

  it("a slice drag that ends over the row changes nothing and ends the drag", function()
    Init()
    local slices = { Saved().slices[1], Saved().slices[2] }
    wow.SetMouseButtonDown("LeftButton", true)
    assert.is_true(wow.DragStart(W().slots[1]))
    assert.is_true(Drag.IsDraggingSlice())
    wow.SetMouseOver(W().style, W().style.box, Editor.GetFrame())
    wow.DragStop(W().slots[1])
    assert.is_false(Drag.IsDraggingSlice())
    assert.same(slices, { Saved().slices[1], Saved().slices[2] })
    assert.is_nil(Saved().style)
    assert.same({}, wow.chat)
    assert.same({}, wow.actionCalls)
  end)

  it("a drop on the row, its box or its arrows is not a drop: no add, no message, cursor left alone", function()
    Init()
    wow.SetCursor("item", 333)
    local cursor = wow.cursor
    local row = W().style
    for _, part in ipairs({ row, row.box, row.pointer, row.back, row.next }) do
      assert.is_false(wow.ReceiveDrag(part))
    end
    assert.equal(cursor, wow.cursor)
    assert.equal(2, #Saved().slices)
    assert.same({}, wow.chat)
  end)

  it("a click on an arrow with an item on the cursor steps the style and never runs the drop", function()
    Init()
    wow.SetCursor("item", 333)
    local cursor = wow.cursor
    W().style.next:Click()
    assert.equal("ring", Saved().style)
    assert.equal(cursor, wow.cursor)
    assert.equal(2, #Saved().slices)
    assert.same({}, wow.chat)
    assert.same({}, wow.actionCalls)
  end)

  it("the row starts below the slot area, which still covers the grid", function()
    Init()
    local area = Drag.DropArea()
    local bottom = select(5, area:GetPoint(1)) - area:GetHeight()
    assert.is_true(select(5, W().style:GetPoint(1)) < bottom)
    assert.is_true(area:IsShown())
  end)
end)

-- Spec 024 T3: the focus and mouse-over looks don't change drags or drops. The slots and rows have hover
-- scripts now, and the window's arrow can sit over a slot or row, with the mouse off.
describe("RingEditorDrag with the focus and mouse-over looks (spec 024 T3)", function()
  local ns, Editor, Drag

  local function Init()
    local list = { { id = "1", slices = { { kind = "item", id = 111 }, { kind = "item", id = 222 } } },
      { id = "2", slices = {} } }
    ns = wow.LoadAndInit({ savedVariables = { SofaboundCharDB = { rings = { list = list } } } })
    for id, name in pairs({ [111] = "Conjured Bread", [222] = "Healing Potion", [333] = "Linen Bandage" }) do
      wow.items[id] = { spell = true, name = name, icon = id, count = 1 }
    end
    wow.InstallGamepadUI()
    wow.SetInputStyle("Gamepad")
    Editor, Drag = ns.RingEditor, ns.RingEditorDrag
    assert.is_true(Editor.Open())
    wow.chat, wow.actionCalls = {}, {}
  end

  local function W() return Editor.GetWidgets() end
  local function State() return Editor.GetState() end
  local function Ids(i)
    local out = {}
    for n, slice in ipairs(SofaboundCharDB.rings.list[i].slices) do out[n] = slice.id end
    return out
  end
  local function Fire(frame, script) frame.scripts[script](frame) end
  local function Arrow() return select(2, W().arrow:GetPoint(1)) end

  after_each(function()
    local errors, blocked = wow.errors, wow.blocked
    assert.same({}, errors)
    assert.same({}, blocked)
  end)

  it("a drop on a hovered ring row (also the focused one) adds to that ring", function()
    Init()
    local tab = W().tabs[2]
    State().tab = 2
    Editor.Refresh()
    assert.equal(tab, Arrow())
    Fire(tab, "OnEnter")
    assert.is_true(tab.band:IsShown())
    wow.SetCursor("item", 333)
    assert.is_true(wow.ReceiveDrag(tab))
    assert.same({ 333 }, Ids(2))
    assert.is_nil(GetCursorInfo())
    Fire(tab, "OnLeave")
    -- The band stays only if the row still has the focus (the drop may move it, as it did before).
    assert.equal(State().area == "tabs" and State().tab == 2, tab.band:IsShown())
    assert.is_false(W().arrow:IsMouseEnabled())
  end)

  it("a drop on a hovered, focused slot adds at the end, and the glow follows the focus", function()
    Init()
    local slot = W().slots[5]
    State().area, State().slot = "slots", 5
    Editor.Refresh()
    assert.equal(slot.icon, Arrow())
    Fire(slot, "OnEnter")
    wow.SetCursor("item", 333)
    assert.is_true(wow.ReceiveDrag(slot))
    assert.same({ 111, 222, 333 }, Ids(1))
    assert.equal(3, State().slot)
    assert.is_true(W().slots[3].focus:IsShown()) -- focus
    assert.is_true(slot.focus:IsShown()) -- still hovered
    Fire(slot, "OnLeave")
    assert.is_false(slot.focus:IsShown())
  end)

  it("a slice drag from a focused, hovered slot onto another swaps, and one off the window removes", function()
    Init()
    local slots = W().slots
    State().area, State().slot = "slots", 1
    Editor.Refresh()
    Fire(slots[1], "OnEnter")
    wow.SetMouseButtonDown("LeftButton", true)
    assert.is_true(wow.DragStart(slots[1]))
    Fire(slots[1], "OnLeave")
    Fire(slots[2], "OnEnter")
    wow.SetMouseOver(slots[2], Editor.GetFrame())
    wow.DragStop(slots[1])
    assert.same({ 222, 111 }, Ids(1))
    assert.is_false(Drag.IsDraggingSlice())
    Fire(slots[2], "OnLeave")
    wow.AdvanceTime(0.5)
    assert.is_true(wow.DragStart(slots[2]))
    wow.SetMouseOver()
    wow.DragStop(slots[2])
    wow.SetMouseButtonDown("LeftButton", false)
    assert.same({ 222 }, Ids(1))
    assert.is_false(Drag.IsDraggingSlice())
  end)
end)
