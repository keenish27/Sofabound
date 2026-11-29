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
