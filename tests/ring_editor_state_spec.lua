local wow = require("tests.wow_stubs")

describe("RingEditorState", function()
  local S, st

  local function ctx(extra)
    local c = { ringCount = 3, filled = 3, maxRings = 8, rowCount = 3 }
    for k, v in pairs(extra or {}) do c[k] = v end
    return c
  end

  local function press(key, extra)
    return S.Handle(st, key, ctx(extra))
  end

  before_each(function()
    S = wow.LoadAddon().RingEditorState
    st = S.New()
  end)

  it("starts on the tabs in browse mode", function()
    assert.same({ area = "tabs", tab = 1, slot = 1, button = 1, mode = "browse",
      pickerTab = "items", row = 1, styleColumn = 1 }, st)
  end)

  it("ignores garbage input", function()
    assert.is_nil(S.Handle(nil, "A", ctx()))
    assert.is_nil(S.Handle(st, 5, ctx()))
    assert.is_nil(S.Handle(st, "ZZ", "junk"))
    st.mode = "bogus"
    assert.is_nil(S.Handle(st, "A", ctx()))
    assert.same({}, S.Prompts(st, ctx()))
  end)

  describe("tabs", function()
    it("moves up and down over the rings plus Add ring, no wrap", function()
      assert.is_nil(press("UP"))
      assert.equal(1, st.tab)
      press("DOWN") press("DOWN") press("DOWN") press("DOWN")
      assert.equal(4, st.tab)
    end)

    it("A selects a ring tab", function()
      press("DOWN")
      assert.same({ name = "selectTab", index = 2 }, press("A"))
      assert.equal(2, st.selected)
    end)

    it("A on Add ring creates a ring", function()
      st.tab = 4
      assert.same({ name = "createRing" }, press("A"))
    end)

    it("with no rings only Add ring exists and RIGHT does nothing", function()
      local c = { ringCount = 0 }
      S.Handle(st, "DOWN", c)
      assert.equal(1, st.tab)
      S.Handle(st, "RIGHT", c)
      assert.equal("tabs", st.area)
      assert.same({ name = "createRing" }, S.Handle(st, "A", c))
      assert.is_nil(S.Handle(st, "Y", c))
    end)

    it("RIGHT goes to the slots of the selected ring", function()
      S.SetSelected(st, 2)
      press("RIGHT")
      assert.equal("slots", st.area)
    end)

    it("Y places the focused ring and selects it; not on Add ring", function()
      S.SetSelected(st, 1)
      st.tab = 3
      assert.same({ name = "place", ringIndex = 3 }, press("Y"))
      assert.equal(3, st.selected)
      st.tab = 4
      assert.is_nil(press("Y"))
    end)

    it("B closes the editor and X does nothing", function()
      assert.same({ name = "close" }, press("B"))
      assert.is_nil(press("X"))
    end)

    it("LB/RB step the selected ring without wrapping", function()
      S.SetSelected(st, 1)
      assert.is_nil(press("LB"))
      assert.same({ name = "selectTab", index = 2 }, press("RB"))
      assert.equal(2, st.tab)
      press("RB")
      assert.is_nil(press("RB"))
      assert.equal(3, st.selected)
      assert.same({ name = "selectTab", index = 2 }, press("LB"))
    end)

    it("LB/RB do nothing without a selected ring", function()
      assert.is_nil(press("RB"))
    end)
  end)

  describe("ring limit (spec 012)", function()
    local full = { ringCount = 8, maxRings = 8 }

    it("TabCount is the rings plus Add ring below the limit, at least 1", function()
      assert.equal(1, S.TabCount({ ringCount = 0, maxRings = 8 }))
      assert.equal(4, S.TabCount({ ringCount = 3, maxRings = 8 }))
      assert.equal(8, S.TabCount({ ringCount = 7, maxRings = 8 }))
      assert.equal(8, S.TabCount(full))
      assert.equal(1, S.TabCount("junk"))
      assert.equal(1, S.TabCount(nil))
    end)

    it("Down from the last ring at the limit stays on it", function()
      st.tab = 8
      S.Handle(st, "DOWN", full)
      assert.equal(8, st.tab)
    end)

    it("A on tabs 1 to 8 at the limit selects", function()
      for tab = 1, 8 do
        st.tab = tab
        assert.same({ name = "selectTab", index = tab }, S.Handle(st, "A", full))
        assert.equal(tab, st.selected)
      end
    end)

    it("A on a stale tab 9 at the limit selects ring 8, never creates", function()
      st.tab = 9
      assert.same({ name = "selectTab", index = 8 }, S.Handle(st, "A", full))
      assert.equal(8, st.tab)
      assert.equal(8, st.selected)
    end)

    it("Clamp pulls a tab past the last ring back at the limit", function()
      st.tab = 9
      S.Clamp(st, full)
      assert.equal(8, st.tab)
    end)

    it("with 7 rings Down reaches Add ring on tab 8 and A creates", function()
      local seven = { ringCount = 7, maxRings = 8 }
      st.tab = 7
      S.Handle(st, "DOWN", seven)
      assert.equal(8, st.tab)
      S.Handle(st, "DOWN", seven)
      assert.equal(8, st.tab)
      assert.same({ name = "createRing" }, S.Handle(st, "A", seven))
    end)
  end)

  describe("slots", function()
    before_each(function()
      S.SetSelected(st, 1)
      S.FocusSlot(st, 1)
    end)

    it("moves over the 4x2 grid with no wrap", function()
      press("RIGHT") press("RIGHT") press("RIGHT")
      assert.equal(4, st.slot)
      press("RIGHT")
      assert.equal(4, st.slot)
      press("UP")
      assert.equal(4, st.slot)
      press("DOWN")
      assert.equal(8, st.slot)
      press("DOWN")
      assert.equal("style", st.area) -- spec 023: the Style row sits between the grid and the buttons
      assert.equal(4, st.styleColumn)
      press("DOWN")
      assert.equal("buttons", st.area)
      assert.equal(4, st.button)
    end)

    it("moves between rows", function()
      S.FocusSlot(st, 2)
      press("DOWN")
      assert.equal(6, st.slot)
      press("DOWN")
      assert.equal("style", st.area)
      assert.equal(2, st.styleColumn)
      press("DOWN")
      assert.equal("buttons", st.area)
      assert.equal(2, st.button)
      press("UP")
      assert.equal("style", st.area)
      press("UP")
      assert.equal("slots", st.area)
      assert.equal(6, st.slot)
      press("UP")
      assert.equal(2, st.slot)
      press("LEFT")
      assert.equal(1, st.slot)
    end)

    it("LEFT from column 1 goes to the tabs, either row", function()
      S.FocusSlot(st, 5)
      press("LEFT")
      assert.equal("tabs", st.area)
      assert.equal(1, st.tab)
    end)

    it("A on a filled slot picks it up", function()
      S.FocusSlot(st, 2)
      assert.same({ name = "pickUp", slot = 2 }, press("A"))
      assert.equal("move", st.mode)
      assert.equal(2, st.held)
    end)

    it("A on an empty slot opens the picker at the first empty slot", function()
      S.FocusSlot(st, 7)
      assert.same({ name = "openPicker", slot = 4 }, press("A"))
      assert.equal("picker", st.mode)
      assert.equal(4, st.slot)
      assert.equal(1, st.row)
      assert.equal("items", st.pickerTab)
    end)

    it("a full ring has no openPicker", function()
      S.FocusSlot(st, 8)
      assert.same({ name = "pickUp", slot = 8 }, press("A", { filled = 8 }))
      assert.equal("move", st.mode)
    end)

    it("an empty ring opens the picker at slot 1", function()
      assert.same({ name = "openPicker", slot = 1 }, press("A", { filled = 0 }))
    end)

    it("X removes a filled slot only", function()
      S.FocusSlot(st, 3)
      assert.same({ name = "remove", slot = 3 }, press("X"))
      S.FocusSlot(st, 4)
      assert.is_nil(press("X"))
    end)

    it("Y places the selected ring", function()
      S.SetSelected(st, 2)
      assert.same({ name = "place", ringIndex = 2 }, press("Y"))
    end)

    it("B goes back to the tabs, focusing the selected ring", function()
      S.SetSelected(st, 2)
      st.tab = 3
      assert.is_nil(press("B"))
      assert.equal("tabs", st.area)
      assert.equal(2, st.tab)
    end)

    it("LB/RB change ring and keep the slot", function()
      S.FocusSlot(st, 3)
      assert.same({ name = "selectTab", index = 2 }, press("RB"))
      assert.equal(3, st.slot)
      assert.equal("slots", st.area)
    end)
  end)

  describe("buttons", function()
    before_each(function()
      S.SetSelected(st, 1)
      st.area = "buttons"
    end)

    it("moves left and right with no wrap and LEFT from the first goes to the tabs", function()
      press("RIGHT") press("RIGHT") press("RIGHT") press("RIGHT")
      assert.equal(4, st.button)
      press("LEFT")
      assert.equal(3, st.button)
      st.button = 1
      press("LEFT")
      assert.equal("tabs", st.area)
    end)

    it("A on Clear with an empty ring does nothing and its prompt is disabled; Delete still works", function()
      assert.is_nil(press("A", { filled = 0 }))
      assert.equal("browse", st.mode)
      local p = S.Prompts(st, ctx({ filled = 0 }))
      assert.same({ key = "A", label = "Press", enabled = false }, p[1])
      st.button = 2
      assert.is_true(S.Prompts(st, ctx({ filled = 0 }))[1].enabled)
      assert.equal("pressButton", press("A", { filled = 0 }).name)
    end)

    it("DOWN does nothing and UP returns to the grid", function()
      assert.is_nil(press("DOWN"))
      assert.equal("buttons", st.area)
      st.button = 3
      press("UP")
      assert.equal("style", st.area) -- spec 023: Up from a button goes through the Style row
      assert.equal(3, st.styleColumn)
      press("UP")
      assert.equal("slots", st.area)
      assert.equal(7, st.slot)
    end)

    it("A presses the focused button", function()
      st.button = 3
      assert.same({ name = "pressButton", button = "rename" }, press("A"))
      assert.equal("browse", st.mode)
      st.button = 4
      assert.same({ name = "pressButton", button = "place" }, press("A"))
    end)

    it("Clear and Delete go to confirm mode", function()
      st.button = 1
      assert.same({ name = "pressButton", button = "clear" }, press("A"))
      assert.equal("confirm", st.mode)
      st.mode = "browse"
      st.button = 2
      assert.same({ name = "pressButton", button = "delete" }, press("A"))
      assert.equal("confirm", st.mode)
    end)

    it("X does nothing, B goes back, Y places", function()
      assert.is_nil(press("X"))
      assert.same({ name = "place", ringIndex = 1 }, press("Y"))
      press("B")
      assert.equal("tabs", st.area)
    end)
  end)

  describe("move mode", function()
    before_each(function()
      S.SetSelected(st, 1)
      S.FocusSlot(st, 2)
      press("A")
    end)

    it("moves the target over all 8 slots", function()
      press("DOWN")
      assert.equal(6, st.slot)
      press("RIGHT") press("RIGHT") press("RIGHT")
      assert.equal(8, st.slot)
      press("DOWN")
      assert.equal(8, st.slot)
      press("LEFT") press("LEFT") press("LEFT") press("LEFT")
      assert.equal(5, st.slot)
      assert.equal("slots", st.area)
    end)

    it("A on a filled target swaps", function()
      press("RIGHT")
      assert.same({ name = "swap", a = 2, b = 3 }, press("A"))
      assert.equal("browse", st.mode)
      assert.is_nil(st.held)
      assert.equal(3, st.slot)
    end)

    it("A on an empty target moves to the end", function()
      press("DOWN")
      assert.same({ name = "moveToEnd", from = 2 }, press("A"))
      assert.equal("browse", st.mode)
      assert.equal(3, st.slot)
    end)

    it("A on the held slot cancels", function()
      assert.same({ name = "cancelMove" }, press("A"))
      assert.equal("browse", st.mode)
      assert.equal(2, st.slot)
    end)

    it("B cancels and puts focus back on the held slot", function()
      press("DOWN")
      assert.same({ name = "cancelMove" }, press("B"))
      assert.equal("browse", st.mode)
      assert.equal(2, st.slot)
      assert.is_nil(st.held)
    end)

    it("other keys do nothing", function()
      for _, key in ipairs({ "X", "Y", "LB", "RB" }) do
        assert.is_nil(press(key))
        assert.equal("move", st.mode)
      end
      assert.equal(2, st.held)
    end)
  end)

  describe("picker mode", function()
    before_each(function()
      S.SetSelected(st, 1)
      S.FocusSlot(st, 4)
      press("A")
    end)

    it("moves rows without wrapping", function()
      press("UP")
      assert.equal(1, st.row)
      press("DOWN") press("DOWN") press("DOWN")
      assert.equal(3, st.row)
    end)

    it("A adds the focused row and closes the picker", function()
      press("DOWN")
      assert.same({ name = "pickerAdd", row = 2 }, press("A"))
      assert.equal("browse", st.mode)
    end)

    it("A on a disabled row does nothing, but the row can be focused", function()
      local disabled = function(i) return i == 2 end
      press("DOWN", { rowDisabled = disabled })
      assert.equal(2, st.row)
      assert.is_nil(press("A", { rowDisabled = disabled }))
      assert.equal("picker", st.mode)
    end)

    it("A with no rows does nothing and rows stay at 1", function()
      assert.is_nil(press("A", { rowCount = 0 }))
      press("DOWN", { rowCount = 0 })
      assert.equal(1, st.row)
    end)

    it("opens on items, and LB there does nothing", function()
      assert.equal("items", st.pickerTab)
      assert.is_nil(press("LB"))
      assert.equal("items", st.pickerTab)
    end)

    it("RB steps through the eight tabs, LB steps back, neither wraps", function()
      local order = { "gear", "spells", "professions", "mounts", "pets", "toys", "emotes" }
      for _, tab in ipairs(order) do
        assert.same({ name = "pickerTab", tab = tab }, press("RB"))
        assert.equal(tab, st.pickerTab)
      end
      assert.is_nil(press("RB"))
      assert.equal("emotes", st.pickerTab)
      for i = #order - 1, 1, -1 do
        assert.same({ name = "pickerTab", tab = order[i] }, press("LB"))
      end
      assert.same({ name = "pickerTab", tab = "items" }, press("LB"))
      assert.is_nil(press("LB"))
      assert.equal("items", st.pickerTab)
    end)

    it("a tab change puts the focus back on row 1", function()
      press("DOWN", { rowCount = 3 })
      assert.equal(2, st.row)
      press("RB")
      assert.equal(1, st.row)
    end)

    it("SetPickerTab accepts gear", function()
      assert.same({ name = "pickerTab", tab = "gear" }, S.SetPickerTab(st, "gear"))
      assert.equal("gear", st.pickerTab)
    end)

    it("SetPickerTab accepts emotes", function()
      assert.same({ name = "pickerTab", tab = "emotes" }, S.SetPickerTab(st, "emotes"))
      assert.equal("emotes", st.pickerTab)
    end)

    it("SetPickerTab selects a tab directly, once, and ignores unknown names", function()
      assert.same({ name = "pickerTab", tab = "mounts" }, S.SetPickerTab(st, "mounts"))
      assert.equal("mounts", st.pickerTab)
      assert.is_nil(S.SetPickerTab(st, "mounts"))
      assert.is_nil(S.SetPickerTab(st, "bogus"))
      assert.is_nil(S.SetPickerTab(st, nil))
      assert.equal("mounts", st.pickerTab)
      assert.same({ name = "pickerTab", tab = "items" }, S.SetPickerTab(st, "items"))
    end)

    it("reopening the picker starts on items again", function()
      press("RB")
      press("B")
      S.SetMode(st, "picker")
      assert.equal("items", st.pickerTab)
    end)

    it("X does nothing", function()
      assert.is_nil(press("X"))
      assert.is_nil(press("Y"))
      assert.equal("picker", st.mode)
    end)

    it("B closes the picker", function()
      assert.same({ name = "closePicker" }, press("B"))
      assert.equal("browse", st.mode)
    end)
  end)

  describe("confirm mode", function()
    before_each(function()
      S.SetSelected(st, 1)
      st.area = "buttons"
      st.button = 2
      press("A")
    end)

    it("A confirms", function()
      assert.same({ name = "confirm" }, press("A"))
      assert.equal("browse", st.mode)
    end)

    it("B cancels", function()
      assert.same({ name = "cancelConfirm" }, press("B"))
      assert.equal("browse", st.mode)
    end)

    it("other keys do nothing", function()
      for _, key in ipairs({ "UP", "DOWN", "LEFT", "RIGHT", "X", "Y", "LB", "RB" }) do
        assert.is_nil(press(key))
      end
      assert.equal("confirm", st.mode)
      assert.equal("buttons", st.area)
    end)
  end)

  describe("Clamp", function()
    it("drops the selection when there are no rings", function()
      S.SetSelected(st, 3)
      st.area = "slots"
      S.Clamp(st, { ringCount = 0 })
      assert.is_nil(st.selected)
      assert.equal("tabs", st.area)
      assert.equal(1, st.tab)
    end)

    it("pulls the selection and tab back after a delete", function()
      S.SetSelected(st, 3)
      st.tab = 4
      S.Clamp(st, { ringCount = 2, filled = 0 })
      assert.equal(2, st.selected)
      assert.equal(3, st.tab)
    end)

    it("selects ring 1 when rings appear", function()
      S.Clamp(st, { ringCount = 2 })
      assert.equal(1, st.selected)
    end)

    it("leaves move mode when the held slot is gone", function()
      S.SetSelected(st, 1)
      S.FocusSlot(st, 3)
      press("A")
      S.Clamp(st, ctx({ filled = 2 }))
      assert.equal("browse", st.mode)
      assert.is_nil(st.held)
    end)

    it("keeps the picker row in range", function()
      st.row = 9
      S.SetSelected(st, 1)
      S.Clamp(st, ctx({ rowCount = 4 }))
      assert.equal(4, st.row)
    end)
  end)

  describe("Prompts", function()
    local function prompts(extra) return S.Prompts(st, ctx(extra)) end

    local function check(p, key, label, enabled)
      local i = ({ A = 1, B = 2, X = 3, Y = 4, LB = 5, RB = 6 })[key]
      if label == nil then
        assert.is_nil(p[i], key)
        return
      end
      assert.is_table(p[i], key)
      assert.equal(key, p[i].key)
      assert.equal(label, p[i].label)
      assert.equal(enabled, p[i].enabled, key)
    end

    it("tabs with a ring focused", function()
      S.SetSelected(st, 1)
      local p = prompts()
      check(p, "A", "Select", true)
      check(p, "B", "Close", true)
      check(p, "X")
      check(p, "Y", "Place", true)
      check(p, "LB", "Previous", false)
      check(p, "RB", "Next", true)
    end)

    it("tabs on Add ring", function()
      S.SetSelected(st, 3)
      st.tab = 4
      local p = prompts()
      check(p, "A", "Add ring", true)
      check(p, "Y", "Place", false)
      check(p, "RB", "Next", false)
      check(p, "LB", "Previous", true)
    end)

    it("at the ring limit no tab prompts Add ring (including a stale tab past the last ring)", function()
      local full = { ringCount = 8, maxRings = 8 }
      S.SetSelected(st, 8)
      for tab = 1, 9 do
        st.tab = tab
        local p = S.Prompts(st, full)
        check(p, "A", "Select", true)
        check(p, "Y", "Place", true)
        for n = 1, 6 do
          if p[n] then assert.not_equal("Add ring", p[n][2]) end
        end
      end
    end)

    it("no rings: Y and both bumpers disabled", function()
      local p = S.Prompts(st, { ringCount = 0 })
      check(p, "A", "Add ring", true)
      check(p, "Y", "Place", false)
      check(p, "LB", "Previous", false)
      check(p, "RB", "Next", false)
    end)

    it("slots: empty slot shows Remove disabled", function()
      S.SetSelected(st, 1)
      S.FocusSlot(st, 5)
      local p = prompts()
      check(p, "A", "Add", true)
      check(p, "B", "Back", true)
      check(p, "X", "Remove", false)
      check(p, "Y", "Place", true)
    end)

    it("slots: filled slot", function()
      S.SetSelected(st, 2)
      S.FocusSlot(st, 2)
      local p = prompts()
      check(p, "A", "Move", true)
      check(p, "X", "Remove", true)
      check(p, "LB", "Previous", true)
      check(p, "RB", "Next", true)
    end)

    it("buttons", function()
      S.SetSelected(st, 1)
      st.area = "buttons"
      local p = prompts()
      check(p, "A", "Press", true)
      check(p, "X")
    end)

    it("move mode", function()
      S.SetSelected(st, 1)
      S.FocusSlot(st, 2)
      press("A")
      local p = prompts()
      check(p, "A", "Cancel", true)
      check(p, "B", "Cancel", true)
      check(p, "X")
      check(p, "LB")
      press("RIGHT")
      check(prompts(), "A", "Swap", true)
      press("DOWN")
      check(prompts(), "A", "Move to end", true)
    end)

    it("picker", function()
      S.SetSelected(st, 1)
      S.FocusSlot(st, 4)
      press("A")
      local p = prompts({ rowDisabled = function() return true end })
      check(p, "A", "Add", false)
      check(p, "B", "Back", true)
      check(p, "LB", "Previous tab", false)
      check(p, "RB", "Next tab", true)
      check(S.Prompts(st, { rowCount = 0 }), "A", "Add", false)
      check(prompts(), "A", "Add", true)
      press("RB")
      p = prompts()
      check(p, "LB", "Previous tab", true)
      check(p, "RB", "Next tab", true)
      for _ = 1, 6 do press("RB") end
      assert.equal("emotes", st.pickerTab)
      p = prompts()
      check(p, "LB", "Previous tab", true)
      check(p, "RB", "Next tab", false)
    end)

    it("confirm", function()
      S.SetSelected(st, 1)
      st.area = "buttons"
      st.button = 1
      press("A")
      local p = prompts()
      check(p, "A", "Confirm", true)
      check(p, "B", "Cancel", true)
      check(p, "Y")
    end)
  end)

  describe("place mode (spec 016)", function()
    local states
    -- Page 2 has ID 3 locked; ID 14 is the other action, 15 this ring, 16 another ring.
    local function pctx(extra)
      local c = ctx({
        placeable = function(page, id)
          if id >= 5 and id <= 8 then return false end
          return not (page == 2 and id == 3)
        end,
        slotState = function(page, id)
          if id >= 5 and id <= 8 then return "locked" end
          if page == 2 and id == 3 then return "locked" end
          return states[page .. ":" .. id] or "empty"
        end,
      })
      for k, v in pairs(extra or {}) do c[k] = v end
      return c
    end
    local function key(k, extra) return S.Handle(st, k, pctx(extra)) end

    before_each(function()
      states = { ["1:14"] = "other", ["1:15"] = "thisRing", ["1:16"] = "otherRing" }
      S.SetSelected(st, 2)
      st.area = "buttons"
      st.button = 4
      S.OpenPlace(st, 1, 1)
    end)

    it("OpenPlace sets mode, page, slot and saves the return focus", function()
      assert.equal("place", st.mode)
      assert.equal(1, st.placePage)
      assert.equal(1, st.placeSlot)
      assert.same({ area = "buttons", tab = 2, slot = 1, button = 4 }, st.placeReturn)
    end)

    it("D-pad moves only between placeable slots", function()
      key("RIGHT") -- D-pad Left to D-pad Right (ID 3)
      assert.equal(3, st.placeSlot)
      key("RIGHT") -- the face slots 5-8 are locked, so on to the next bar
      assert.is_false(st.placeSlot >= 5 and st.placeSlot <= 8)
      S.OpenPlace(st, 1, 3)
      key("UP") -- D-pad Right to D-pad Up (ID 2)
      assert.equal(2, st.placeSlot)
      key("UP") -- top edge: stays
      assert.equal(2, st.placeSlot)
      key("DOWN")
      assert.is_true(st.placeSlot ~= 2)
      assert.is_false(st.placeSlot >= 5 and st.placeSlot <= 8)
    end)

    it("D-pad does nothing without a placeable callback", function()
      assert.is_nil(S.Handle(st, "RIGHT", ctx()))
      assert.equal(1, st.placeSlot)
    end)

    it("RB and LB step pages without wrap and keep the ID", function()
      assert.is_nil(key("LB"))
      assert.equal(1, st.placePage)
      st.placeSlot = 2
      assert.same({ name = "placePage", page = 2 }, key("RB"))
      assert.equal(2, st.placeSlot)
      assert.same({ name = "placePage", page = 3 }, key("RB"))
      assert.is_nil(key("RB"))
      assert.equal(3, st.placePage)
      assert.same({ name = "placePage", page = 2 }, key("LB"))
    end)

    it("a kept ID locked on the new page moves to the nearest placeable one", function()
      st.placeSlot = 3
      assert.same({ name = "placePage", page = 2 }, key("RB"))
      assert.is_true(st.placeSlot ~= 3)
      assert.is_true(st.placeSlot == 1 or st.placeSlot == 2 or st.placeSlot == 4)
    end)

    it("stays on the page when it has no placeable slot", function()
      local none = pctx({ placeable = function(page) return page == 1 end })
      assert.is_nil(S.Handle(st, "RB", none))
      assert.equal(1, st.placePage)
    end)

    it("A on an empty slot places", function()
      st.placeSlot = 1
      assert.same({ name = "placeSlot", page = 1, slot = 1 }, key("A"))
      assert.equal("place", st.mode)
    end)

    it("A on another action or ring asks and enters the confirm", function()
      st.placeSlot = 14
      assert.same({ name = "placeAsk", page = 1, slot = 14 }, key("A"))
      assert.equal("placeConfirm", st.mode)
      S.SetMode(st, "place")
      st.placeSlot = 16
      assert.same({ name = "placeAsk", page = 1, slot = 16 }, key("A"))
    end)

    it("A on this ring says already and stays", function()
      st.placeSlot = 15
      assert.same({ name = "placeAlready", page = 1, slot = 15 }, key("A"))
      assert.equal("place", st.mode)
    end)

    it("A on a locked slot or without a callback does nothing", function()
      st.placeSlot = 5
      assert.is_nil(key("A"))
      st.placeSlot = 1
      assert.is_nil(S.Handle(st, "A", ctx()))
      assert.equal("place", st.mode)
    end)

    it("X removes only ring macros", function()
      st.placeSlot = 15
      assert.same({ name = "removeSlot", page = 1, slot = 15 }, key("X"))
      st.placeSlot = 16
      assert.same({ name = "removeSlot", page = 1, slot = 16 }, key("X"))
      st.placeSlot = 14
      assert.is_nil(key("X"))
      st.placeSlot = 1
      assert.is_nil(key("X"))
      st.placeSlot = 5
      assert.is_nil(key("X"))
    end)

    it("Y does nothing", function()
      assert.is_nil(key("Y"))
      assert.equal("place", st.mode)
    end)

    it("B returns to the exact focus Y was pressed from", function()
      st.placeSlot = 20
      assert.same({ name = "closePlace" }, key("B"))
      assert.equal("browse", st.mode)
      assert.equal("buttons", st.area)
      assert.equal(2, st.tab)
      assert.equal(4, st.button)
      assert.is_nil(st.placeReturn)
    end)

    it("B returns to a slot or tab focus", function()
      S.SetMode(st, "browse")
      st.area, st.slot = "slots", 6
      S.OpenPlace(st, 2, 9)
      key("B")
      assert.equal("slots", st.area)
      assert.equal(6, st.slot)
      S.SetMode(st, "browse")
      st.area, st.tab = "tabs", 3
      S.OpenPlace(st, 1, 1)
      key("B")
      assert.equal("tabs", st.area)
      assert.equal(3, st.tab)
    end)

    it("ClosePlace restores the saved focus and goes to browse", function()
      st.placeSlot = 20
      S.ClosePlace(st)
      assert.equal("browse", st.mode)
      assert.equal("buttons", st.area)
      assert.equal(2, st.tab)
      assert.equal(4, st.button)
      assert.is_nil(st.placeReturn)
      S.ClosePlace(st) -- again, and with junk: no error
      S.ClosePlace(nil)
    end)

    describe("confirm", function()
      before_each(function()
        st.placeSlot = 14
        key("A")
      end)

      it("A gives placeConfirmed and returns to place", function()
        assert.same({ name = "placeConfirmed", page = 1, slot = 14 }, key("A"))
        assert.equal("place", st.mode)
      end)

      it("B cancels and keeps page and focus", function()
        assert.same({ name = "placeCancel" }, key("B"))
        assert.equal("place", st.mode)
        assert.equal(1, st.placePage)
        assert.equal(14, st.placeSlot)
      end)

      it("other keys do nothing", function()
        for _, k in ipairs({ "UP", "DOWN", "LEFT", "RIGHT", "X", "Y", "LB", "RB" }) do
          assert.is_nil(key(k))
        end
        assert.equal("placeConfirm", st.mode)
        assert.equal(14, st.placeSlot)
      end)
    end)

    it("mouse helpers set focus and page", function()
      S.SetPlaceSlot(st, 3, 12)
      assert.equal(3, st.placePage)
      assert.equal(12, st.placeSlot)
      S.SetPlaceSlot(st, 9, 99)
      assert.equal(3, st.placePage)
      assert.equal(32, st.placeSlot)
      assert.same({ name = "placePage", page = 1 }, S.SetPlacePage(st, 1, pctx()))
      assert.is_nil(S.SetPlacePage(st, 1, pctx()))
      assert.is_nil(S.SetPlacePage(st, 4, pctx()))
      assert.is_nil(S.SetPlacePage(st, 1.5, pctx()))
      assert.is_nil(S.SetPlacePage(st, "2", pctx()))
    end)

    it("Clamp drops back to browse when no ring is selected", function()
      S.Clamp(st, { ringCount = 0 })
      assert.equal("browse", st.mode)
    end)

    describe("prompts", function()
      local function prompts() return S.Prompts(st, pctx()) end
      local function check(p, k, label, enabled)
        local i = ({ A = 1, B = 2, X = 3, Y = 4, LB = 5, RB = 6 })[k]
        if not label then return assert.is_nil(p[i]) end
        assert.same({ key = k, label = label, enabled = enabled }, p[i])
      end

      it("empty slot on page 1", function()
        st.placeSlot = 1
        local p = prompts()
        check(p, "A", "Place", true)
        check(p, "B", "Back", true)
        check(p, "X", "Remove", false)
        check(p, "Y")
        check(p, "LB", "Previous page", false)
        check(p, "RB", "Next page", true)
      end)

      it("per slot state", function()
        st.placeSlot = 15
        local p = prompts()
        check(p, "A", "Place", false)
        check(p, "X", "Remove", true)
        st.placeSlot = 16
        p = prompts()
        check(p, "A", "Place", true)
        check(p, "X", "Remove", true)
        st.placeSlot = 14
        p = prompts()
        check(p, "A", "Place", true)
        check(p, "X", "Remove", false)
        st.placeSlot = 6
        p = prompts()
        check(p, "A", "Place", false)
        check(p, "X", "Remove", false)
      end)

      it("page 3 disables RB, no callbacks disable everything", function()
        st.placePage = 3
        check(prompts(), "RB", "Next page", false)
        check(prompts(), "LB", "Previous page", true)
        local p = S.Prompts(st, ctx())
        check(p, "A", "Place", false)
        check(p, "X", "Remove", false)
      end)

      it("confirm", function()
        st.mode = "placeConfirm"
        local p = prompts()
        check(p, "A", "Confirm", true)
        check(p, "B", "Cancel", true)
        check(p, "X")
        check(p, "Y")
      end)
    end)
  end)
  -- Spec 023 T4: the Style row between the slot grid and the panel buttons.
  describe("Style row (spec 023)", function()
    local function onRow(column)
      S.SetSelected(st, 1)
      st.area, st.styleColumn = "style", column or 1
    end

    it("starts with styleColumn 1", function()
      assert.equal(1, st.styleColumn)
    end)

    it("Down from each bottom-row slot enters the row at that column; Down again reaches that button", function()
      for slot = 5, 8 do
        S.SetSelected(st, 1)
        S.FocusSlot(st, slot)
        assert.is_nil(press("DOWN"))
        assert.same({ "style", slot - 4, slot }, { st.area, st.styleColumn, st.slot })
        assert.is_nil(press("DOWN"))
        assert.same({ "buttons", slot - 4 }, { st.area, st.button })
      end
    end)

    it("Down from a top-row slot still stays in the grid", function()
      for slot = 1, 4 do
        S.SetSelected(st, 1)
        S.FocusSlot(st, slot)
        press("DOWN")
        assert.same({ "slots", slot + 4 }, { st.area, st.slot })
      end
    end)

    it("Up from each panel button enters the row at that column; Up again reaches the slot above it", function()
      for button = 1, 4 do
        S.SetSelected(st, 1)
        st.area, st.button = "buttons", button
        assert.is_nil(press("UP"))
        assert.same({ "style", button }, { st.area, st.styleColumn })
        assert.is_nil(press("UP"))
        assert.same({ "slots", 4 + button }, { st.area, st.slot })
      end
    end)

    it("turning back on the row returns to where the player came from", function()
      for slot = 5, 8 do
        S.SetSelected(st, 1)
        S.FocusSlot(st, slot)
        press("DOWN") press("UP")
        assert.same({ "slots", slot }, { st.area, st.slot })
      end
      for button = 1, 4 do
        st.area, st.button = "buttons", button
        press("UP") press("DOWN")
        assert.same({ "buttons", button }, { st.area, st.button })
      end
    end)

    it("Left and Right always return stepStyle and never leave the row, in every column", function()
      for column = 1, 4 do
        onRow(column)
        for _ = 1, 3 do
          assert.same({ name = "stepStyle", step = -1 }, press("LEFT"))
          assert.same({ name = "stepStyle", step = 1 }, press("RIGHT"))
          assert.same({ "style", column, "browse" }, { st.area, st.styleColumn, st.mode })
        end
      end
    end)

    it("A asks for the list and changes nothing itself; X does nothing; B goes back to the tab; Y places", function()
      onRow(3)
      st.tab = 2
      local before = { st.area, st.tab, st.slot, st.button, st.styleColumn, st.mode, st.selected }
      assert.same({ name = "openStyleList" }, press("A"))
      assert.is_nil(press("X"))
      assert.same(before, { st.area, st.tab, st.slot, st.button, st.styleColumn, st.mode, st.selected })
      assert.same({ name = "place", ringIndex = 1 }, press("Y"))
      assert.equal("style", st.area)
      assert.is_nil(press("B"))
      assert.same({ "tabs", 1 }, { st.area, st.tab })
    end)

    it("LB and RB change the ring and keep the focus on the row", function()
      onRow(2)
      assert.same({ name = "selectTab", index = 2 }, press("RB"))
      assert.same({ "style", 2, 2 }, { st.area, st.styleColumn, st.selected })
      assert.same({ name = "selectTab", index = 1 }, press("LB"))
      assert.same({ "style", 2, 1 }, { st.area, st.styleColumn, st.selected })
      assert.is_nil(press("LB"))
      assert.same({ "style", 1 }, { st.area, st.selected })
    end)

    it("Y then back from the slot picker returns to the row", function()
      onRow(4)
      S.OpenPlace(st, 1, 1)
      S.ClosePlace(st)
      assert.same({ "style", 4, "browse" }, { st.area, st.styleColumn, st.mode })
    end)

    it("with no rings Clamp puts the focus on the tabs", function()
      onRow(2)
      S.Clamp(st, ctx({ ringCount = 0, filled = 0 }))
      assert.same({ "tabs", nil }, { st.area, st.selected })
    end)

    it("Clamp keeps styleColumn in range and repairs a bad value", function()
      for value, want in pairs({ [0] = 1, [9] = 4, [-3] = 1 }) do
        st.styleColumn = value
        S.Clamp(st, ctx())
        assert.equal(want, st.styleColumn, value)
      end
      for _, bad in ipairs({ "x", false }) do
        st.styleColumn = bad
        S.Clamp(st, ctx())
        assert.equal(1, st.styleColumn)
      end
    end)

    it("move mode can't reach the row", function()
      for slot = 1, 8 do
        S.SetSelected(st, 1)
        S.FocusSlot(st, slot)
        st.held, st.mode = slot <= 3 and slot or 1, "move"
        press("DOWN") press("DOWN") press("DOWN")
        assert.same({ "slots", "move" }, { st.area, st.mode }, slot)
        assert.is_true(st.slot >= 5, slot)
      end
    end)

    it("FocusStyle takes the column from the focus: slot, button, or the stored one", function()
      S.FocusSlot(st, 7)
      S.FocusStyle(st)
      assert.same({ "style", 3 }, { st.area, st.styleColumn })
      st.area, st.button = "buttons", 2
      S.FocusStyle(st)
      assert.same({ "style", 2 }, { st.area, st.styleColumn })
      st.area, st.styleColumn = "tabs", 4
      S.FocusStyle(st)
      assert.same({ "style", 4 }, { st.area, st.styleColumn })
      S.FocusSlot(st, 2)
      S.FocusStyle(st)
      assert.equal(2, st.styleColumn)
      st.area, st.styleColumn = "tabs", "bad"
      S.FocusStyle(st)
      assert.same({ "style", 1 }, { st.area, st.styleColumn })
      assert.has_no.errors(function() S.FocusStyle(nil) end)
    end)

    it("the open list's keys return its actions and change nothing; the other keys do nothing", function()
      onRow(3)
      S.SetMode(st, "styleList")
      local function All()
        return { st.area, st.tab, st.slot, st.button, st.styleColumn, st.mode, st.selected }
      end
      local before = All()
      assert.same({ name = "moveStyleHighlight", step = -1 }, press("UP"))
      assert.same({ name = "moveStyleHighlight", step = 1 }, press("DOWN"))
      assert.same({ name = "chooseStyle" }, press("A"))
      assert.same({ name = "closeStyleList" }, press("B"))
      for _, key in ipairs({ "LEFT", "RIGHT", "X", "Y", "LB", "RB" }) do assert.is_nil(press(key), key) end
      assert.same(before, All())
    end)

    it("the open list's prompts are only A Select and B Cancel", function()
      onRow(1)
      S.SetMode(st, "styleList")
      assert.same({ { key = "A", label = "Select", enabled = true }, { key = "B", label = "Cancel", enabled = true } },
        S.Prompts(st, ctx()))
    end)

    it("Clamp keeps the open list's mode with a ring selected, and leaves it with none", function()
      onRow(1)
      S.SetMode(st, "styleList")
      S.Clamp(st, ctx({ ringCount = 1, filled = 0 }))
      assert.same({ "style", "styleList" }, { st.area, st.mode })
      S.Clamp(st, ctx({ ringCount = 0, filled = 0 }))
      assert.same({ "tabs", "browse" }, { st.area, st.mode })
    end)

    it("prompts: A Select, no X, B Back, Y Place, LB and RB by position", function()
      onRow(1)
      local p = S.Prompts(st, ctx())
      assert.same({ key = "A", label = "Select", enabled = true }, p[1])
      assert.is_nil(p[3])
      assert.same({ key = "B", label = "Back", enabled = true }, p[2])
      assert.same({ key = "Y", label = "Place", enabled = true }, p[4])
      assert.same({ key = "LB", label = "Previous", enabled = false }, p[5])
      assert.same({ key = "RB", label = "Next", enabled = true }, p[6])
      S.SetSelected(st, 3)
      p = S.Prompts(st, ctx())
      assert.is_true(p[5].enabled)
      assert.is_false(p[6].enabled)
    end)
  end)
end)
