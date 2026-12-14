-- Spec 020 T3: the Add slice picker's scroll bar, pixel offset and clipped rows (ScrollList.lua does
-- the scroll maths; the picker only places rows and applies the focus rules).
local wow = require("tests.wow_stubs")

local ns, Editor
local ROW_H = 46
local VIEW = 348 -- the list inset's 354 less the 3 px margin above and below (no note)

local function W() return Editor.GetWidgets() end
local function State() return Editor.GetState() end
local function Press(...)
  for _, key in ipairs({ ... }) do wow.PressKey(key) end
end

-- Opens the picker on the first empty slot of an empty ring, with `items` bag items.
-- `pad`: the gamepad style is on before the editor opens (T4).
local function OpenPicker(items, slices, pad)
  slices = slices or {}
  ns = wow.LoadAndInit({ savedVariables = { SofaboundCharDB = { rings = { list = { { id = "1",
    slices = slices } } } } } })
  Editor = ns.RingEditor
  wow.InstallGamepadUI()
  local bag = { size = items }
  for i = 1, items do
    wow.items[500 + i] = { name = string.format("Item %02d", i), icon = i, spell = true }
    bag[i] = 500 + i
  end
  wow.bags[0] = bag
  if pad then wow.SetInputStyle("Gamepad") end
  assert.is_true(Editor.Open())
  Press("PADDRIGHT")
  for _ = 1, #slices do Press("PADDRIGHT") end
  Press("PAD1")
  assert.equal("picker", State().mode)
end

local function Clip() return W().picker.rows[1]:GetParent() end

-- The scroll bar frame: the list inset's wheel-enabled child that is not the clip frame.
local function Bar()
  for _, child in ipairs(W().picker.inset.children) do
    if child ~= Clip() and child:IsMouseWheelEnabled() then return child end
  end
end
local function Thumb() return Bar().children[1].children[1] end

local function ShownRows()
  local out = {}
  for _, widget in ipairs(W().picker.rows) do
    if widget:IsShown() then out[#out + 1] = widget.name:GetText() end
  end
  return out
end

local function RowY(widget) return select(5, widget:GetPoint(1)) end

-- The name on the shown widget that holds the focused row (the focus, not its look: spec 024 draws
-- that only in controller mode).
local function FocusedName()
  for _, widget in ipairs(W().picker.rows) do
    if widget:IsShown() and widget.rowIndex == State().row then return widget.name:GetText() end
  end
end

describe("Add slice picker scrolling (spec 020 T3)", function()
  it("has nine row widgets (seven whole rows, two for a half-scrolled list), children of the clip frame", function()
    OpenPicker(3)
    assert.equal(9, #W().picker.rows)
    assert.equal(W().picker.inset, Clip():GetParent())
    assert.is_true(Clip():GetClipsChildren())
    for _, widget in ipairs(W().picker.rows) do assert.equal(Clip(), widget:GetParent()) end
    assert.is_table(ns.ScrollList)
  end)

  it("shrinks the rows for the bar and keeps names inside", function()
    OpenPicker(3)
    local row = W().picker.rows[1]
    assert.equal(330 - ns.ScrollList.RESERVED, row:GetWidth()) -- the inset less 6 px of margin and the bar's room
    assert.is_true(row.name:GetWidth() < row:GetWidth())
  end)

  describe("bar visibility", function()
    for _, count in ipairs({ 0, 7 }) do
      it("no bar with " .. count .. " rows", function()
        OpenPicker(count)
        assert.is_false(Bar():IsShown())
      end)
    end

    for _, count in ipairs({ 8, 40 }) do
      it("a bar with " .. count .. " rows, from the first row to the last", function()
        OpenPicker(count)
        assert.is_true(Bar():IsShown())
        assert.equal(VIEW, Bar():GetHeight())
        local _, rel, _, _, y = Bar():GetPoint(1)
        assert.equal(Clip(), rel)
        assert.equal(0, y)
        local _, inset, _, cx, cy = Clip():GetPoint(1)
        assert.equal(W().picker.inset, inset)
        assert.same({ 3, -3 }, { cx, cy })
      end)
    end

    it("shows seven rows and a part of the eighth at offset 0 with a long list", function()
      OpenPicker(40)
      assert.equal(8, #ShownRows())
      assert.equal(0, RowY(W().picker.rows[1]))
      assert.is_false(W().picker.rows[9]:IsShown())
    end)
  end)

  describe("D-pad", function()
    it("moves one row and scrolls just enough to show it fully", function()
      OpenPicker(20)
      for _ = 1, 6 do Press("PADDDOWN") end
      assert.equal(7, State().row)
      assert.equal("Item 01", ShownRows()[1]) -- row 7 ends at 322 of the 348 px view: no scroll
      assert.equal(0, RowY(W().picker.rows[1]))
      Press("PADDDOWN")
      assert.equal(8, State().row)
      assert.equal("Item 08", FocusedName())
      assert.equal(20, RowY(W().picker.rows[1])) -- offset 20: row 8 ends at 368, the view at 348
    end)

    it("scrolls back up to the top row", function()
      OpenPicker(20)
      for _ = 1, 19 do Press("PADDDOWN") end
      for _ = 1, 19 do Press("PADDUP") end
      assert.equal(1, State().row)
      assert.equal("Item 01", ShownRows()[1])
      assert.equal(0, RowY(W().picker.rows[1]))
    end)
  end)

  describe("mouse scroll", function()
    it("steps half-visible rows and clips them (a row at a time, one pixel offset)", function()
      OpenPicker(20)
      wow.MouseWheel(Clip(), -1)
      -- offset 46: widget 1 shows row 2 at the very top of the view
      assert.equal("Item 02", ShownRows()[1])
      assert.equal(0, RowY(W().picker.rows[1]))
    end)

    it("leaves the focus alone while it stays fully visible", function()
      OpenPicker(40)
      for _ = 1, 4 do Press("PADDDOWN") end
      assert.equal(5, State().row)
      wow.MouseWheel(Clip(), -1) -- offset 46: rows 2..9 show, row 5 still fully visible
      assert.equal(5, State().row)
      assert.equal("Item 05", FocusedName())
    end)

    it("a disabled row picked by the centre rule is focused, stays dimmed and A does nothing", function()
      OpenPicker(40, { { kind = "item", id = 509 } })
      for _ = 1, 4 do Press("PADDDOWN") end
      assert.equal(5, State().row)
      for _ = 1, 5 do wow.MouseWheel(Clip(), -1) end -- offset 230: rows 6..12 whole, the centre (404) in row 9
      assert.equal(9, State().row)
      local widget
      for _, w in ipairs(W().picker.rows) do
        if w:IsShown() and w.rowIndex == 9 then widget = w end
      end
      assert.equal("Item 09", widget.name:GetText())
      assert.equal("GameFontDisable", widget.name.fontObject)
      assert.equal(0.25, widget.icon:GetAlpha())
      Press("PAD1")
      assert.equal("picker", State().mode)
      assert.equal(1, #SofaboundCharDB.rings.list[1].slices)
    end)

    it("moves the focus to the visible row nearest the centre when it is cut off", function()
      OpenPicker(40)
      for _ = 1, 4 do Press("PADDDOWN") end -- row 5
      for _ = 1, 4 do wow.MouseWheel(Clip(), -1) end -- offset 184: row 5 is still fully visible
      assert.equal(5, State().row)
      wow.MouseWheel(Clip(), -1) -- offset 230: row 5 is cut off; rows 6..12 are fully visible
      assert.equal(9, State().row) -- the centre (offset 404) is in row 9
      assert.equal("Item 09", FocusedName())
      assert.equal("Item 06", ShownRows()[1]) -- row 5 (46 px above) is gone; row 6 sits at the top
    end)

    it("the focus moves to the row nearest the centre at the end and stays there while scrolling back", function()
      OpenPicker(9)
      for _ = 1, 20 do wow.MouseWheel(Clip(), -1) end -- max offset 66
      assert.equal(5, State().row) -- it left row 1 on the first step (centre of rows 2..8) and stayed
      for _ = 1, 20 do wow.MouseWheel(Clip(), 1) end
      assert.equal(5, State().row)
      assert.equal("Item 01", ShownRows()[1])
    end)

    it("a thumb drag scrolls and applies the same focus rule", function()
      OpenPicker(40)
      wow.SetCursorPosition(100, 500)
      wow.SetMouseButtonDown("LeftButton", true)
      wow.MouseDown(Thumb())
      wow.SetCursorPosition(100, 0) -- far down: the end of the list
      wow.RunOnUpdate(0.016)
      assert.equal("Item 33", ShownRows()[1]) -- offset 1492 of 1840 less the 348 view
      -- row 1 was cut off; rows 34..40 are whole and the centre (1666) is in row 37
      assert.equal(37, State().row)
    end)
  end)

  describe("partly visible rows", function()
    it("a row cut off by a thumb-dragged offset is drawn, clipped, and clicking it adds its own row", function()
      OpenPicker(40)
      wow.SetCursorPosition(100, 500)
      wow.SetMouseButtonDown("LeftButton", true)
      wow.MouseDown(Thumb())
      wow.SetCursorPosition(100, 500 - 10) -- a few pixels down: an offset that is not a whole row
      wow.RunOnUpdate(0.016)
      local widget = W().picker.rows[1]
      assert.is_true(widget:IsShown())
      local y = RowY(widget)
      assert.is_true(y > 0 and y < ROW_H, "row 1 is part way up out of the view")
      local last
      for _, w in ipairs(W().picker.rows) do if w:IsShown() then last = w end end
      local index = last.rowIndex -- the row that peeks in at the bottom
      wow.SetMouseButtonDown("LeftButton", false)
      wow.MouseUp(Thumb())
      assert.is_true(last:IsShown())
      last:Click()
      assert.equal(500 + index, SofaboundCharDB.rings.list[1].slices[1].id)
    end)
  end)

  describe("clicking rows", function()
    it("a click maps the widget to its row at a scrolled offset", function()
      OpenPicker(20)
      for _ = 1, 13 do Press("PADDDOWN") end
      wow.MouseWheel(Clip(), -1)
      wow.MouseWheel(Clip(), 1)
      -- offset is back to 296 after scrolling the focused row (14) into view: widget 1 is row 7
      local widget = W().picker.rows[2]
      assert.equal(8, widget.rowIndex)
      widget:Click()
      assert.same({ 508 }, (function()
        local out = {}
        for i, slice in ipairs(SofaboundCharDB.rings.list[1].slices) do out[i] = slice.id end
        return out
      end)())
    end)
  end)

  describe("note (Toys tab)", function()
    local function ToysWithNote(count)
      OpenPicker(0)
      wow.toyDefaultFilters = false
      wow.toyFilter = {}
      for i = 1, count do
        wow.toys[200 + i] = { name = string.format("Toy%02d", i), icon = i, owned = true }
        wow.toyFilter[i] = 200 + i
      end
      wow.FireEvent("TOYS_UPDATED")
      wow.AdvanceTime(0)
      W().picker.toys:Click()
      assert.is_true(W().picker.note:IsShown())
    end

    it("starts the list inset below the note and the bar with it", function()
      ToysWithNote(12)
      assert.equal(-58 - 26, select(5, W().picker.inset:GetPoint(1)))
      assert.equal(VIEW - 26, Bar():GetHeight())
      assert.equal(VIEW - 26, Clip():GetHeight())
      assert.is_true(Bar():IsShown())
      assert.equal(7, #ShownRows()) -- the eighth row's top is at the end of the 322 px view
    end)

    it("no bar with 7 rows (322 px, the view), a bar with 8 (368 px)", function()
      ToysWithNote(7)
      assert.is_false(Bar():IsShown())
      ToysWithNote(8)
      assert.is_true(Bar():IsShown())
    end)
  end)

  describe("note (Gear tab)", function()
    it("starts the list inset below the note, like Toys", function()
      OpenPicker(0)
      for i = 1, 12 do
        wow.items[600 + i] = { name = string.format("Gear%02d", i), icon = i, spell = true,
          equipLoc = "INVTYPE_TRINKET", count = 1 }
      end
      wow.inventory[13] = 601
      wow.bags[0] = { size = 11 }
      for i = 2, 12 do wow.bags[0][i - 1] = 600 + i end
      wow.FireEvent("BAG_UPDATE_DELAYED")
      wow.AdvanceTime(0)
      W().picker.gear:Click()
      assert.is_true(W().picker.note:IsShown())
      assert.equal(-58 - 26, select(5, W().picker.inset:GetPoint(1)))
      assert.equal(7, #ShownRows())
      assert.is_true(Bar():IsShown())
    end)
  end)

  describe("every tab", function()
    local function Setup()
      OpenPicker(14)
      for i = 1, 14 do
        wow.spells[100 + i] = { name = "Spell" .. i, icon = i, known = true }
        wow.mounts[i] = { name = "Mount" .. i, spellID = 300 + i, icon = i, isCollected = true }
        wow.toys[400 + i] = { name = "Toy" .. i, icon = i, owned = true }
        wow.petSpecies[i] = { name = "Pet" .. i, icon = i }
      end
      local spells, pets, toys, profs = {}, {}, {}, {}
      for i = 1, 14 do
        spells[i] = { spellID = 100 + i, name = "Spell" .. i, icon = i }
        pets[i] = { guid = "BattlePet-0-" .. i, speciesID = i }
        toys[i] = 400 + i
        profs[i] = { spellID = 100 + i, name = "Spell" .. i, icon = i }
      end
      wow.spellbook.lines = { { name = "General", items = spells }, { name = "Professions", items = profs } }
      wow.pets, wow.toyFilter = pets, toys
      wow.professions = { 7 }
      wow.professionInfo[7] = { name = "Mining", numSpells = 14, spellOffset = 0 }
      wow.FireEvent("SPELLS_CHANGED")
      wow.AdvanceTime(0)
    end

    for _, tab in ipairs({ "items", "spells", "mounts", "pets", "toys", "professions" }) do
      it(tab .. ": a bar when the rows overflow", function()
        Setup()
        W().picker[tab]:Click()
        assert.is_true(#ShownRows() >= 1, tab)
        assert.is_true(Bar():IsShown(), tab)
      end)
    end
  end)

  describe("rebuilds and resets", function()
    it("clamps the offset when the list shrinks and never goes past the end", function()
      OpenPicker(40)
      for _ = 1, 40 do wow.MouseWheel(Clip(), -1) end -- to the end of the list
      local name = FocusedName()
      local n = tonumber(name:match("%d+"))
      assert.is_true(n > 20)
      -- Thirteen items and the focused one remain: 14 rows, so the old offset is far past the end.
      wow.bags[0] = { size = 14, 501, 502, 503, 504, 505, 506, 507, 508, 509, 510, 511, 512, 513, 500 + n }
      wow.FireEvent("BAG_UPDATE_DELAYED")
      wow.AdvanceTime(0)
      local shown = ShownRows()
      assert.equal(8, #shown) -- offset 296 (the end): rows 7..14
      assert.equal(name, shown[#shown]) -- the focused (last) row sits at the bottom, not past the end
      assert.equal(14, State().row)
      assert.is_true(Bar():IsShown())
    end)

    local function DragTo(offsetY)
      wow.SetCursorPosition(100, 500)
      wow.SetMouseButtonDown("LeftButton", true)
      wow.MouseDown(Thumb())
      wow.SetCursorPosition(100, 500 - offsetY)
      wow.RunOnUpdate(0.016)
      wow.SetMouseButtonDown("LeftButton", false)
      wow.MouseUp(Thumb())
    end

    it("a rebuild from a part-row offset clamps, keeping the focused row by id", function()
      OpenPicker(40)
      DragTo(150) -- to the end: offset 766, not a whole number of rows
      local name = FocusedName()
      local n = tonumber(name:match("%d+"))
      assert.is_true(n > 20)
      assert.is_true(RowY(W().picker.rows[1]) ~= 0, "the offset is not a whole number of rows")
      wow.bags[0] = { size = 14, 501, 502, 503, 504, 505, 506, 507, 508, 509, 510, 511, 512, 513, 500 + n }
      wow.FireEvent("BAG_UPDATE_DELAYED")
      wow.AdvanceTime(0)
      assert.equal(14, State().row)
      assert.equal(name, FocusedName())
      local last
      for _, w in ipairs(W().picker.rows) do if w:IsShown() then last = w end end
      assert.equal(name, last.name:GetText())
      assert.is_true(RowY(last) - (ROW_H - 2) >= -VIEW, "not past the end of the list")
    end)

    it("a rebuild that drops the focused row goes back to row 1 and offset 0", function()
      OpenPicker(40)
      DragTo(100)
      assert.is_true(State().row > 10)
      wow.bags[0] = { size = 10, 501, 502, 503, 504, 505, 506, 507, 508, 509, 510 }
      wow.FireEvent("BAG_UPDATE_DELAYED")
      wow.AdvanceTime(0)
      assert.equal(1, State().row)
      assert.equal("Item 01", ShownRows()[1])
      assert.equal(0, RowY(W().picker.rows[1]))
    end)

    it("a rebuild keeps the focused row by id", function()
      OpenPicker(20)
      for _ = 1, 12 do Press("PADDDOWN") end
      assert.equal("Item 13", FocusedName())
      wow.FireEvent("BAG_UPDATE_DELAYED")
      wow.AdvanceTime(0)
      assert.equal(13, State().row)
      assert.equal("Item 13", FocusedName())
    end)

    it("a tab switch starts at the top", function()
      OpenPicker(20)
      for _ = 1, 12 do Press("PADDDOWN") end
      W().picker.spells:Click() -- Gear (next tab) has a note, which moves the inset down
      assert.equal(1, State().row)
      assert.equal(0, RowY(W().picker.rows[1]))
    end)

    it("closing and reopening the picker starts at offset 0", function()
      OpenPicker(20)
      for _ = 1, 12 do Press("PADDDOWN") end
      Press("PAD2") -- B: back to the slots
      assert.equal("browse", State().mode)
      Press("PAD1")
      assert.equal("picker", State().mode)
      assert.equal(1, State().row)
      assert.equal("Item 01", ShownRows()[1])
      assert.equal(0, RowY(W().picker.rows[1]))
    end)
  end)

  describe("static (AC8, AC18)", function()
    local function Source()
      local f = assert(io.open("Sofabound/RingEditorAddPicker.lua", "r"))
      local text = f:read("*a")
      f:close()
      return text
    end

    it("has no scroll maths of its own: no math.min / max / floor, no clamp or thumb calls", function()
      local text = Source()
      assert.is_nil(text:find("math%.%a"))
      assert.is_nil(text:find("Thumb%a*%("))
      assert.is_nil(text:find("Clamp%("))
      assert.is_nil(text:find("StickStep"))
      assert.is_nil(text:find("pickerTop", 1, true))
      assert.is_truthy(text:find("ns.ScrollList", 1, true))
    end)

    it("says nothing about a wheel", function()
      local text = Source()
      assert.is_nil(text:find("[Ww]heel"))
    end)
  end)
end)

describe("Add slice picker right stick (spec 020 T4)", function()
  local function Frame() return Editor.GetFrame() end
  local function Attached()
    return Frame():IsGamePadStickEnabled() and Frame():GetScript("OnGamePadStick") ~= nil
  end
  local function Released()
    return not Frame():IsGamePadStickEnabled() and Frame():GetScript("OnGamePadStick") == nil
      and Clip():GetScript("OnUpdate") == nil
  end
  local function Offset() return select(5, W().picker.rows[1]:GetPoint(1)) end

  -- Holds the stick down (y -1) and lets `seconds` pass at speed 560 px/s.
  local function HoldDown(seconds, y)
    wow.FireGamePadStick("Camera", 0, y or -1)
    wow.RunOnUpdate(seconds)
  end

  local function OpenPad(items, slices)
    OpenPicker(items, slices, true)
    wow.cvars.SmartNavigationScrollSpeed = "560"
    Editor.Refresh() -- re-reads the speed on the next attach check
  end

  describe("attaching", function()
    it("attaches to the editor frame in picker mode with the gamepad style", function()
      OpenPad(40)
      assert.is_true(Attached())
    end)

    it("doesn't attach in mouse mode", function()
      OpenPicker(40)
      assert.is_true(Released())
    end)

    it("doesn't attach in browse mode", function()
      wow.SetInputStyle("Gamepad")
      ns = wow.LoadAndInit({ savedVariables = { SofaboundCharDB = { rings = { list = { { id = "1",
        slices = {} } } } } } })
      Editor = ns.RingEditor
      wow.InstallGamepadUI()
      wow.SetInputStyle("Gamepad")
      assert.is_true(Editor.Open())
      assert.equal("browse", State().mode)
      assert.is_false(Editor.GetFrame():IsGamePadStickEnabled())
    end)

    it("attaches when the gamepad becomes active while the picker is open", function()
      OpenPicker(40)
      wow.SetInputStyle("Gamepad")
      wow.FireEvent("GAME_PAD_ACTIVE_CHANGED", true)
      assert.is_true(Attached())
    end)

    it("names no frame and leaves the editor's other scripts alone", function()
      OpenPicker(40)
      local onShow, onHide = Frame():GetScript("OnShow"), Frame():GetScript("OnHide")
      wow.SetInputStyle("Gamepad")
      wow.FireEvent("GAME_PAD_ACTIVE_CHANGED", true)
      assert.equal(onShow, Frame():GetScript("OnShow"))
      assert.equal(onHide, Frame():GetScript("OnHide"))
      assert.is_nil(Frame():GetScript("OnUpdate"))
    end)
  end)

  describe("scrolling (AC3, AC4)", function()
    it("scrolls by y x speed x elapsed and keeps the camera still", function()
      OpenPad(40)
      assert.is_false(wow.FireGamePadStick("Camera", 0, -0.5))
      wow.RunOnUpdate(0.5) -- 0.5 x 560 x 0.5 = 140 px
      assert.equal("Item 04", ShownRows()[1])
      assert.equal(2, Offset()) -- the top row's part above the view: 140 less three rows
    end)

    it("the focus becomes the fully visible row nearest the centre after a step", function()
      OpenPad(40)
      HoldDown(0.25) -- 140 px: rows 5..10 fully visible, the centre (314) in row 7
      assert.equal(7, State().row)
      assert.equal("Item 07", FocusedName())
    end)

    it("never focuses a cut-off row (part-row offset)", function()
      OpenPad(40)
      wow.cvars.SmartNavigationScrollSpeed = "600"
      Editor.Refresh()
      HoldDown(0.25) -- 150 px: row 4 (138-184) is cut off; rows 5..10 are whole; centre 324 -> row 8
      assert.equal(8, State().row)
      assert.equal("Item 04", ShownRows()[1]) -- the cut-off row is drawn
      assert.not_equal(4, State().row)
    end)

    it("stick up scrolls back towards the top and the focus follows", function()
      OpenPad(40)
      HoldDown(1) -- 560 px
      HoldDown(1, 1) -- back to the top
      assert.equal("Item 01", ShownRows()[1])
      assert.equal(4, State().row) -- the row nearest the centre (174) of rows 1..7
    end)

    it("stops at the end of the list", function()
      OpenPad(16) -- max offset 388 px
      HoldDown(1)
      assert.equal("Item 09", ShownRows()[1])
      local row = State().row
      HoldDown(1)
      assert.equal("Item 09", ShownRows()[1])
      assert.equal(row, State().row)
    end)

    it("a list that can't scroll still keeps the camera, and nothing moves", function()
      OpenPad(5)
      assert.is_false(wow.FireGamePadStick("Camera", 0, -1))
      wow.RunOnUpdate(1)
      assert.equal(1, State().row)
      assert.equal("Item 01", ShownRows()[1])
      assert.is_true(wow.FireGamePadStick("Movement", 0, 1)) -- the left stick isn't used
    end)

    it("an empty list keeps the camera too", function()
      OpenPad(0)
      assert.is_true(Attached())
      assert.is_false(wow.FireGamePadStick("Camera", 0, -1))
    end)

    it("D-pad still moves one row after a stick scroll", function()
      OpenPad(40)
      HoldDown(0.25)
      wow.FireGamePadStick("Camera", 0, 0)
      Press("PADDDOWN")
      assert.equal(8, State().row)
    end)
  end)

  describe("releasing (AC5)", function()
    it("B closes the picker and releases the stick", function()
      OpenPad(40)
      HoldDown(0.1)
      Press("PAD2")
      assert.equal("browse", State().mode)
      assert.is_true(Released())
      assert.is_true(wow.FireGamePadStick("Camera", 0, -1)) -- the camera turns again
    end)

    it("A (add) closes the picker and releases the stick", function()
      OpenPad(40)
      Press("PAD1")
      assert.equal("browse", State().mode)
      assert.is_true(Released())
    end)

    it("the Cancel button releases the stick", function()
      OpenPad(40)
      W().picker.cancel:Click()
      assert.equal("browse", State().mode)
      assert.is_true(Released())
    end)

    it("Escape (the editor hides) releases the stick while it is held", function()
      OpenPad(40)
      HoldDown(0.1)
      local offset = Offset()
      Frame():Hide()
      assert.is_true(Released())
      wow.RunOnUpdate(1)
      assert.equal(offset, Offset())
    end)

    it("combat closes the editor and releases the stick", function()
      OpenPad(40)
      HoldDown(0.1)
      wow.FireEvent("PLAYER_REGEN_DISABLED")
      wow.inCombat = true
      assert.is_false(Editor.IsShown())
      assert.is_true(Released())
      wow.inCombat = false
    end)

    it("a loading screen releases the stick", function()
      OpenPad(40)
      wow.FireEvent("LOADING_SCREEN_ENABLED")
      assert.is_true(Released())
    end)

    it("mouse mode releases the stick and the editor stays in the picker", function()
      OpenPad(40)
      HoldDown(0.1)
      wow.SetInputStyle("Mkb")
      wow.FireEvent("GAME_PAD_ACTIVE_CHANGED", false)
      assert.equal("picker", State().mode)
      assert.is_true(Released())
    end)

    it("the ring deleted underneath (Sync to browse) releases the stick", function()
      OpenPad(40)
      SlashCmdList.SOFABOUND("ring 1 delete")
      assert.is_true(Released())
    end)

    it("reopening the picker attaches again", function()
      OpenPad(40)
      Press("PAD2")
      Press("PAD1")
      assert.equal("picker", State().mode)
      assert.is_true(Attached())
    end)

    it("a refused add keeps the picker and the stick", function()
      OpenPad(3)
      wow.items[501] = nil -- the row's item vanished from the game data: AddEntry refuses it
      Press("PAD1")
      assert.equal("picker", State().mode)
      assert.equal(0, #SofaboundCharDB.rings.list[1].slices)
      assert.is_true(Attached())
    end)
  end)
end)

describe("Add slice picker right-stick hint (spec 020 follow-up)", function()
  local FALLBACK = "gamepad-xbox1-stick-updown-flat-normal"
  local function Hint() return Thumb().children[1] end

  -- Opens the picker in the gamepad style with the hint atlas known (read again on the next attach).
  local function OpenPad(items)
    OpenPicker(items, nil, true)
    wow.knownAtlases[FALLBACK] = true
    Editor.Refresh()
  end

  it("is the list's hint, centred on the thumb and mouse-disabled", function()
    OpenPad(40)
    assert.is_table(Hint().tex) -- the thumb's only child: the hint frame and its texture
    assert.equal("CENTER", (Hint():GetPoint(1)))
    assert.equal(Thumb(), select(2, Hint():GetPoint(1)))
    assert.is_false(Hint():IsMouseEnabled())
  end)

  it("shows on the thumb with the gamepad style and a long list", function()
    OpenPad(40)
    assert.is_true(Bar():IsShown())
    assert.is_true(Hint():IsVisible())
    assert.equal(FALLBACK, Hint().tex:GetAtlas())
  end)

  it("uses the active icon set's flat right-stick atlas when the lookup has it", function()
    OpenPicker(40, nil, true)
    wow.InstallInputIcons()
    wow.knownAtlases["test-<right-stick-vertical>-flat-normal"] = true
    Editor.Refresh()
    assert.equal("test-<right-stick-vertical>-flat-normal", Hint().tex:GetAtlas())
    assert.is_true(Hint():IsVisible())
  end)

  it("is hidden when the list fits (no bar)", function()
    OpenPad(5)
    assert.is_false(Bar():IsShown())
    assert.is_false(Hint():IsShown())
  end)

  it("is hidden in mouse mode", function()
    OpenPicker(40)
    wow.knownAtlases[FALLBACK] = true
    Editor.Refresh()
    assert.is_true(Bar():IsShown())
    assert.is_false(Hint():IsShown())
  end)

  it("hides when the gamepad style ends while the picker is open", function()
    OpenPad(40)
    wow.SetInputStyle("Mkb")
    wow.FireEvent("GAME_PAD_ACTIVE_CHANGED", false)
    assert.equal("picker", State().mode)
    assert.is_false(Hint():IsShown())
  end)

  it("hides when combat closes the editor", function()
    OpenPad(40)
    wow.FireEvent("PLAYER_REGEN_DISABLED")
    wow.inCombat = true
    assert.is_false(Editor.IsShown())
    assert.is_false(Hint():IsShown())
    wow.inCombat = false
  end)

  it("hides when B closes the picker", function()
    OpenPad(40)
    Press("PAD2")
    assert.equal("browse", State().mode)
    assert.is_false(Hint():IsShown())
  end)

  it("is hidden when no atlas exists", function()
    OpenPicker(40, nil, true)
    assert.is_true(Bar():IsShown())
    assert.is_false(Hint():IsShown())
  end)
end)

describe("Add slice arrow and band while scrolling (spec 024 T2)", function()
  -- The widget the arrow points at, or nil. It must be moving exactly when it's visible, and when it's
  -- visible it's 27 left of a shown widget holding the focused row, the only row with a band.
  local function ArrowOn()
    local arrow = W().pickerArrow
    local visible = arrow:IsVisible() and true or false
    assert.equal(visible, arrow.move:IsPlaying())
    local banded = {}
    for _, widget in ipairs(W().picker.rows) do
      if widget.band:IsShown() then banded[#banded + 1] = widget end
    end
    if not visible then
      assert.same({}, banded)
      return nil
    end
    assert.equal(1, arrow:GetNumPoints())
    local point, target, relative, x, y = arrow:GetPoint(1)
    assert.same({ "LEFT", "LEFT", -27, 0 }, { point, relative, x, y })
    assert.is_true(target:IsVisible())
    assert.equal(State().row, target.rowIndex)
    assert.same({ target }, banded)
    return target
  end
  local function CountMoves()
    local arrow = W().pickerArrow
    local counts = { play = 0, stop = 0 }
    local play, stop = arrow.move.Play, arrow.move.Stop
    arrow.move.Play = function(self) counts.play = counts.play + 1; return play(self) end
    arrow.move.Stop = function(self) counts.stop = counts.stop + 1; return stop(self) end
    return counts
  end
  local function OpenPad(items, slices)
    OpenPicker(items, slices, true)
    wow.cvars.SmartNavigationScrollSpeed = "560"
    Editor.Refresh()
  end
  local function DragBy(dy)
    wow.SetCursorPosition(100, 500)
    wow.SetMouseButtonDown("LeftButton", true)
    wow.MouseDown(Thumb())
    wow.SetCursorPosition(100, 500 - dy)
    wow.RunOnUpdate(0.016)
    wow.SetMouseButtonDown("LeftButton", false)
    wow.MouseUp(Thumb())
  end

  it("D-pad: the arrow is on the focused row as the list scrolls, with no restart", function()
    OpenPad(40)
    assert.equal(W().picker.rows[1], ArrowOn())
    local moves = CountMoves()
    for i = 2, 15 do
      Press("PADDDOWN")
      assert.equal(i, State().row)
      assert.is_not_nil(ArrowOn())
    end
    for _ = 1, 14 do
      Press("PADDUP")
      assert.is_not_nil(ArrowOn())
    end
    assert.equal(1, State().row)
    assert.same({ play = 0, stop = 0 }, moves)
  end)

  it("mouse scroll that keeps the focus redraws only the rows: the arrow follows its entry to another widget",
    function()
    OpenPad(40)
    for _ = 1, 4 do Press("PADDDOWN") end
    local before = ArrowOn()
    local refreshes = 0
    local refresh = Editor.Refresh
    Editor.Refresh = function(...) refreshes = refreshes + 1; return refresh(...) end
    local moves = CountMoves()
    wow.MouseWheel(Clip(), -1) -- offset 46: row 5 is still fully shown, now by another widget
    Editor.Refresh = refresh
    assert.equal(0, refreshes)
    assert.equal(5, State().row)
    local after = ArrowOn()
    assert.not_equal(before, after)
    assert.equal("Item 05", after.name:GetText())
    assert.same({ play = 0, stop = 0 }, moves)
  end)

  it("mouse scroll that moves the focus: the arrow goes to the new row", function()
    OpenPad(40)
    for _ = 1, 5 do wow.MouseWheel(Clip(), -1) end -- row 1 left on the first step: offset 230, centre row 9
    assert.equal(9, State().row)
    assert.equal("Item 09", ArrowOn().name:GetText())
  end)

  it("right stick: the arrow is on the row the focus moves to", function()
    OpenPad(40)
    wow.FireGamePadStick("Camera", 0, -1)
    wow.RunOnUpdate(0.25)
    assert.equal(7, State().row)
    assert.equal("Item 07", ArrowOn().name:GetText())
    wow.cvars.SmartNavigationScrollSpeed = "600"
    Editor.Refresh()
    wow.RunOnUpdate(0.25) -- a part-row offset
    assert.is_true(RowY(W().picker.rows[1]) ~= 0)
    assert.is_not_nil(ArrowOn())
    wow.FireGamePadStick("Camera", 0, 0)
  end)

  it("scroll bar: the arrow is on the focused row after a thumb drag to a part-row offset", function()
    OpenPad(40)
    DragBy(10)
    assert.is_true(RowY(W().picker.rows[1]) ~= 0)
    assert.is_not_nil(ArrowOn())
    DragBy(400)
    assert.is_not_nil(ArrowOn())
  end)

  it("a partly shown row and hidden widgets never get the arrow", function()
    OpenPad(40)
    DragBy(10) -- row 1 is cut off at the top, an eighth row peeks in at the bottom
    local target = ArrowOn()
    for _, widget in ipairs(W().picker.rows) do
      if widget ~= target then assert.is_false(widget.band:IsShown()) end
    end
    -- A short list: the widgets past its end are hidden, and none of them has the arrow or a band.
    OpenPad(3)
    assert.is_false(W().picker.rows[4]:IsShown())
    assert.equal(W().picker.rows[1], ArrowOn())
  end)

  it("with the note: the arrow is on the focused row, in the shorter list", function()
    OpenPad(0)
    wow.toyDefaultFilters = false
    wow.toyFilter = {}
    for i = 1, 12 do
      wow.toys[200 + i] = { name = string.format("Toy%02d", i), icon = i, owned = true }
      wow.toyFilter[i] = 200 + i
    end
    wow.FireEvent("TOYS_UPDATED")
    wow.AdvanceTime(0)
    W().picker.toys:Click()
    assert.is_true(W().picker.note:IsShown())
    assert.equal(0, RowY(ArrowOn()))
    for _ = 1, 9 do Press("PADDDOWN") end
    assert.equal("Toy10", ArrowOn().name:GetText())
    wow.MouseWheel(Clip(), 1)
    assert.is_not_nil(ArrowOn())
    wow.FireGamePadStick("Camera", 0, 1)
    wow.RunOnUpdate(0.1)
    wow.FireGamePadStick("Camera", 0, 0)
    assert.is_not_nil(ArrowOn())
  end)

  it("every tab, empty tabs and tab changes", function()
    OpenPad(12, { { kind = "item", id = 503 } }) -- one item is already in the ring: a disabled row
    for i = 1, 12 do wow.mounts[i] = { name = "Mount" .. i, spellID = 300 + i, icon = i, isCollected = true } end
    wow.FireEvent("NEW_MOUNT_ADDED")
    wow.AdvanceTime(0)
    for _, tab in ipairs({ "items", "gear", "spells", "professions", "mounts", "pets", "toys" }) do
      W().picker[tab]:Click()
      assert.equal(tab, State().pickerTab)
      local target = ArrowOn()
      if tab == "items" or tab == "mounts" then
        assert.equal(W().picker.rows[1], target, tab)
        Press("PADDDOWN", "PADDDOWN")
        assert.equal(W().picker.rows[3], ArrowOn(), tab)
      else
        assert.is_nil(target, tab) -- an empty tab: no arrow, no band
        assert.is_true(W().picker.empty:IsShown(), tab)
      end
    end
    -- A disabled row gets the same arrow and band, and stays dimmed.
    W().picker.items:Click()
    Press("PADDDOWN", "PADDDOWN")
    local row = ArrowOn()
    assert.equal("Item 03", row.name:GetText())
    assert.equal("GameFontDisable", row.name.fontObject)
    assert.equal(0.25, row.icon:GetAlpha())
    assert.is_true(row.band:IsShown())
    -- LB/RB change the tab the same way.
    Press("PADRSHOULDER")
    assert.equal("gear", State().pickerTab)
    assert.is_nil(ArrowOn())
    Press("PADLSHOULDER")
    assert.equal(W().picker.rows[1], ArrowOn())
  end)

  it("rebuilds: the same entry keeps the arrow with no restart; a vanished entry moves it to row 1", function()
    OpenPad(20)
    for _ = 1, 12 do Press("PADDDOWN") end
    local moves = CountMoves()
    wow.FireEvent("BAG_UPDATE_DELAYED")
    wow.AdvanceTime(0)
    assert.equal("Item 13", ArrowOn().name:GetText())
    assert.same({ play = 0, stop = 0 }, moves)
    wow.bags[0] = { size = 3, 501, 502, 503 }
    wow.FireEvent("BAG_UPDATE_DELAYED")
    wow.AdvanceTime(0)
    assert.equal(1, State().row)
    assert.equal(W().picker.rows[1], ArrowOn())
    wow.bags[0] = { size = 0 }
    wow.FireEvent("BAG_UPDATE_DELAYED")
    wow.AdvanceTime(0)
    assert.is_nil(ArrowOn())
  end)

  it("with Gamepad UI off: no arrow or focus band after any scroll", function()
    OpenPicker(40)
    for _, step in ipairs({
      function() Press("PADDDOWN") end,
      function() wow.MouseWheel(Clip(), -1) end,
      function() DragBy(30) end,
      function() wow.FireEvent("BAG_UPDATE_DELAYED"); wow.AdvanceTime(0) end,
    }) do
      step()
      assert.is_nil(ArrowOn())
    end
  end)

  it("hidden and stopped when the picker closes or resets, even with no OnHide", function()
    for _, scripts in ipairs({ true, false }) do
      OpenPad(40)
      if not scripts then
        W().picker.scripts.OnHide, W().pickerArrow.scripts.OnHide = nil, nil
      end
      Press("PAD2")
      assert.equal("browse", State().mode)
      assert.is_false(W().pickerArrow:IsShown())
      assert.is_false(W().pickerArrow.move:IsPlaying())
      Press("PAD1")
      assert.equal(W().picker.rows[1], ArrowOn())
      ns.RingEditorInternal.ResetAddPicker()
      assert.is_false(W().pickerArrow:IsShown())
      assert.is_false(W().pickerArrow.move:IsPlaying())
    end
  end)

  it("each of the three clears it on its own: the picker's OnHide, ResetAddPicker, the window's OnHide", function()
    local function Hovered()
      W().picker.rows[2].scripts.OnEnter(W().picker.rows[2])
      assert.is_true(W().picker.rows[2].band:IsShown())
    end
    local function Clear()
      assert.is_false(W().pickerArrow:IsShown())
      assert.is_false(W().pickerArrow.move:IsPlaying())
      for _, widget in ipairs(W().picker.rows) do
        assert.is_false(widget.band:IsShown())
        assert.is_nil(widget.hovered)
      end
    end
    -- The panel's OnHide alone (the stick is released too).
    OpenPad(40)
    Hovered()
    W().picker:Hide()
    Clear()
    assert.is_false(Editor.GetFrame():IsGamePadStickEnabled())
    -- The window's OnHide alone: no ResetAddPicker and no panel OnHide.
    OpenPad(40)
    Hovered()
    ns.RingEditorInternal.ResetAddPicker = function() end
    W().picker.scripts.OnHide, W().pickerArrow.scripts.OnHide = nil, nil
    for _, widget in ipairs(W().picker.rows) do widget.scripts.OnHide = nil end
    Editor.Close()
    Clear()
  end)
end)
