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

    it("with no rings only Add ring exists", function()
      local c = { ringCount = 0 }
      S.Handle(st, "DOWN", c)
      assert.equal(1, st.tab)
      assert.same({ name = "createRing" }, S.Handle(st, "A", c))
      assert.is_nil(S.Handle(st, "Y", c))
    end)

    it("RIGHT goes to the slots of the selected ring, in row 1 at the remembered column", function()
      S.SetSelected(st, 2)
      press("RIGHT")
      assert.same({ "slots", 1 }, { st.area, st.slot })
      for slot = 1, 8 do
        st.area, st.slot = "tabs", slot
        press("RIGHT")
        assert.same({ "slots", (slot - 1) % 4 + 1 }, { st.area, st.slot }, slot)
      end
    end)

    it("RIGHT from New Ring does the same while a ring is selected, and nothing without one", function()
      st.tab = 4
      press("RIGHT")
      assert.equal("tabs", st.area)
      S.SetSelected(st, 2)
      st.tab, st.slot = 4, 7
      press("RIGHT")
      assert.same({ "slots", 3 }, { st.area, st.slot })
    end)

    it("DOWN from the last entry goes to Delete, only with a ring selected", function()
      st.tab = 4
      press("DOWN")
      assert.same({ "tabs", 4 }, { st.area, st.tab })
      S.SetSelected(st, 2)
      st.tab = 4
      assert.is_nil(press("DOWN"))
      assert.same({ "buttons", 1 }, { st.area, st.button })
      -- at 8 rings the last card is the last entry
      st.area, st.tab = "tabs", 8
      S.Handle(st, "DOWN", { ringCount = 8, maxRings = 8 })
      assert.same({ "buttons", 1 }, { st.area, st.button })
      -- with the list's last entry not reached, DOWN steps
      st.area, st.tab = "tabs", 2
      press("DOWN")
      assert.same({ "tabs", 3 }, { st.area, st.tab })
    end)

    it("with 1 ring: Down from the card goes to New Ring, then Delete; Up comes back", function()
      local one = { ringCount = 1, filled = 1, maxRings = 8 }
      S.SetSelected(st, 1)
      S.Handle(st, "DOWN", one)
      assert.equal(2, st.tab)
      S.Handle(st, "DOWN", one)
      assert.same({ "buttons", 1 }, { st.area, st.button })
      S.Handle(st, "UP", one)
      assert.same({ "tabs", 2 }, { st.area, st.tab })
    end)

    it("with 0 rings Down stays on New Ring and nothing reaches the strip", function()
      local none = { ringCount = 0, maxRings = 8 }
      S.Handle(st, "DOWN", none)
      assert.same({ "tabs", 1 }, { st.area, st.tab })
    end)

    it("an unselected card focused: Down from the last entry does nothing, Right does nothing", function()
      st.tab = 2
      press("RIGHT")
      assert.same({ "tabs", 2 }, { st.area, st.tab })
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

    it("LB/RB from New Ring step the selected ring and move the focus to its card", function()
      S.SetSelected(st, 2)
      st.tab = 4
      assert.same({ name = "selectTab", index = 1 }, press("LB"))
      assert.equal(1, st.tab)
      S.SetSelected(st, 2)
      st.tab = 4
      assert.same({ name = "selectTab", index = 3 }, press("RB"))
      assert.equal(3, st.tab)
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

    it("Down from the last ring at the limit stays on it (no ring selected)", function()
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
      press("DOWN")
      assert.equal(8, st.slot)
      press("DOWN")
      assert.equal("style", st.area) -- spec 023: the Style row sits between the grid and the buttons
      assert.equal(4, st.styleColumn)
      press("DOWN")
      assert.equal("buttons", st.area)
      assert.equal(3, st.button) -- Change Name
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
      assert.equal(3, st.button)
      press("UP")
      assert.equal("style", st.area)
      assert.equal(2, st.styleColumn)
      press("UP")
      assert.equal("slots", st.area)
      assert.equal(6, st.slot)
      press("UP")
      assert.equal(2, st.slot)
      press("LEFT")
      assert.equal(1, st.slot)
    end)

    it("LEFT from column 1 goes to the selected card, either row", function()
      S.SetSelected(st, 2)
      st.tab = 3
      S.FocusSlot(st, 5)
      press("LEFT")
      assert.same({ "tabs", 2 }, { st.area, st.tab })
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

  describe("the Settings button (spec 038)", function()
    local NONE = { ringCount = 0 }

    it("UP from each top slot reaches it, and DOWN returns to that slot", function()
      S.SetSelected(st, 2)
      for slot = 1, 4 do
        S.FocusSlot(st, slot)
        assert.is_nil(press("UP"))
        assert.equal("settings", st.area)
        for _, key in ipairs({ "UP", "LEFT", "RIGHT", "X" }) do
          assert.is_nil(press(key))
          assert.equal("settings", st.area, key)
        end
        assert.is_nil(press("DOWN"))
        assert.same({ "slots", slot }, { st.area, st.slot })
      end
      S.FocusSlot(st, 6)
      press("UP")
      assert.same({ "slots", 2 }, { st.area, st.slot })
    end)

    it("A opens Settings, B goes to the selected card, Y places, LB and RB change the ring", function()
      S.SetSelected(st, 2)
      st.area = "settings"
      assert.same({ name = "openSettings" }, press("A"))
      assert.same({ name = "selectTab", index = 3 }, press("RB"))
      assert.equal("settings", st.area)
      assert.same({ name = "place", ringIndex = 3 }, press("Y"))
      assert.is_nil(press("B"))
      assert.same({ "tabs", 3 }, { st.area, st.tab })
    end)

    it("with no rings RIGHT from New Ring reaches it and LEFT or B goes back; Clamp allows it", function()
      for _, back in ipairs({ "LEFT", "B" }) do
        S.Handle(st, "RIGHT", NONE)
        S.Clamp(st, NONE)
        assert.equal("settings", st.area)
        for _, key in ipairs({ "UP", "DOWN", "RIGHT", "Y", "LB" }) do
          assert.is_nil(S.Handle(st, key, NONE))
          assert.equal("settings", st.area, key)
        end
        assert.same({ name = "openSettings" }, S.Handle(st, "A", NONE))
        S.Handle(st, back, NONE)
        assert.same({ "tabs", 1 }, { st.area, st.tab })
      end
    end)

    it("no key reaches it in the modes with keys of their own", function()
      S.SetSelected(st, 1)
      for _, mode in ipairs({ "move", "picker", "confirm", "styleList" }) do
        S.FocusSlot(st, 1)
        st.mode, st.held = mode, 1
        press("UP")
        press("UP")
        assert.are_not.equal("settings", st.area, mode)
      end
    end)

    it("prompts: A Select, B Back, and Y only with a ring", function()
      st.area = "settings"
      local p = S.Prompts(st, NONE)
      assert.same({ "Select", true, "Back" }, { p[1].label, p[1].enabled, p[5].label })
      assert.is_nil(p[2])
      assert.is_nil(p[3])
      S.SetSelected(st, 1)
      st.button = 2 -- Clear was focused before
      p = S.Prompts(st, ctx({ filled = 0 }))
      assert.same({ "Select", true, "Place on Action Bar" }, { p[1].label, p[1].enabled, p[3].label })
    end)
  end)

  describe("buttons", function()
    before_each(function()
      S.SetSelected(st, 1)
      st.area = "buttons"
    end)

    it("moves Delete, Clear, Change Name with no wrap; LEFT from Delete goes to the selected card", function()
      press("RIGHT") press("RIGHT") press("RIGHT")
      assert.equal(3, st.button)
      press("LEFT")
      assert.equal(2, st.button)
      st.button = 1
      press("LEFT")
      assert.equal("tabs", st.area)
      assert.is_nil(press("LEFT"))
      assert.equal("tabs", st.area)
    end)

    it("A on Clear with an empty ring does nothing and its prompt is disabled; Delete still works", function()
      st.button = 2
      assert.is_nil(press("A", { filled = 0 }))
      assert.equal("browse", st.mode)
      st.button = 1
      local p = S.Prompts(st, ctx({ filled = 0 }))
      assert.same({ key = "A", label = "Select", enabled = true }, p[1])
      st.button = 2
      assert.same({ key = "A", label = "Select", enabled = false }, S.Prompts(st, ctx({ filled = 0 }))[1])
      assert.is_nil(press("A", { filled = 0 }))
      st.button = 1
      assert.equal("pressButton", press("A", { filled = 0 }).name)
    end)

    it("DOWN does nothing; UP from Change Name goes to Style, from Delete or Clear to the list's last entry", function()
      assert.is_nil(press("DOWN"))
      assert.equal("buttons", st.area)
      st.button, st.styleColumn = 3, 3
      press("UP")
      assert.same({ "style", 3 }, { st.area, st.styleColumn })
      press("UP")
      assert.same({ "slots", 7 }, { st.area, st.slot })
      for button = 1, 2 do
        st.area, st.button, st.tab = "buttons", button, 1
        press("UP") -- 3 rings: the last entry is New Ring (tab 4)
        assert.same({ "tabs", 4 }, { st.area, st.tab })
      end
      st.area, st.button = "buttons", 1
      S.Handle(st, "UP", { ringCount = 8, maxRings = 8, filled = 3 })
      assert.same({ "tabs", 8 }, { st.area, st.tab })
    end)

    it("A presses the focused button", function()
      st.button = 3
      assert.same({ name = "pressButton", button = "rename" }, press("A"))
      assert.equal("browse", st.mode)
    end)

    it("the buttons are Delete, Clear, Change Name and there is no Place button", function()
      assert.same({ "delete", "clear", "rename" }, S.BUTTONS)
    end)

    it("Clear and Delete go to confirm mode", function()
      st.button = 2
      assert.same({ name = "pressButton", button = "clear" }, press("A"))
      assert.equal("confirm", st.mode)
      st.mode = "browse"
      st.button = 1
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

    -- rowDisabled is a guard: the state must not read it.
    it("A on a row that's greyed in the frame still returns pickerAdd (the refusal comes from Rings)", function()
      press("DOWN", { rowDisabled = function() return true end })
      assert.equal(2, st.row)
      assert.same({ name = "pickerAdd", row = 2 }, press("A", { rowDisabled = function() return true end }))
      assert.equal("browse", st.mode)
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

    it("RB steps through the nine tabs, LB steps back, neither wraps", function()
      local order = { "gear", "spells", "professions", "mounts", "pets", "toys", "emotes", "macros" }
      for _, tab in ipairs(order) do
        assert.same({ name = "pickerTab", tab = tab }, press("RB"))
        assert.equal(tab, st.pickerTab)
      end
      assert.is_nil(press("RB"))
      assert.equal("macros", st.pickerTab)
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

    it("SetPickerTab accepts macros", function()
      assert.same({ name = "pickerTab", tab = "macros" }, S.SetPickerTab(st, "macros"))
      assert.equal("macros", st.pickerTab)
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

    it("a new state starts on items, and reopening the picker keeps the last category (spec 033 T8)", function()
      assert.equal("items", S.New().pickerTab)
      press("RB")
      press("B")
      st.row = 5
      S.SetMode(st, "picker")
      assert.equal("gear", st.pickerTab)
      assert.equal(1, st.row)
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
      local i = ({ A = 1, X = 2, Y = 3, LB = 4, B = 5 })[key]
      if label == nil then
        assert.is_nil(p[i], key)
        return
      end
      assert.is_table(p[i], key)
      assert.equal(key, p[i].key)
      assert.equal(label, p[i].label)
      assert.equal(enabled, p[i].enabled, key)
    end

    it("every prompt sits at its key's place in the footer order A, X, Y, LB/RB, B", function()
      assert.same({ "A", "X", "Y", "LB", "B" }, S.PROMPT_KEYS)
      S.SetSelected(st, 2)
      S.FocusSlot(st, 2)
      local p = prompts()
      for i = 1, 5 do assert.equal(S.PROMPT_KEYS[i], p[i].key) end
    end)

    it("tabs with a ring focused", function()
      S.SetSelected(st, 1)
      local p = prompts()
      check(p, "A", "Select", true)
      check(p, "B", "Close", true)
      check(p, "X")
      check(p, "Y", "Place on Action Bar", true)
      check(p, "LB", "Ring", true)
    end)

    it("tabs on New Ring: A New Ring, B Close, no X or Y, LB/RB Ring", function()
      S.SetSelected(st, 3)
      st.tab = 4
      local p = prompts()
      check(p, "A", "New Ring", true)
      check(p, "B", "Close", true)
      check(p, "X")
      check(p, "Y")
      check(p, "LB", "Ring", true)
    end)

    it("at the ring limit no tab prompts Add ring (including a stale tab past the last ring)", function()
      local full = { ringCount = 8, maxRings = 8 }
      S.SetSelected(st, 8)
      for tab = 1, 9 do
        st.tab = tab
        local p = S.Prompts(st, full)
        check(p, "A", "Select", true)
        if tab <= 8 then check(p, "Y", "Place on Action Bar", true) else check(p, "Y") end
        for n = 1, 5 do
          if p[n] then assert.not_equal("New Ring", p[n].label) end
        end
      end
    end)

    it("no rings: A New Ring, no Y or LB/RB", function()
      local p = S.Prompts(st, { ringCount = 0 })
      check(p, "A", "New Ring", true)
      check(p, "Y")
      check(p, "LB")
    end)

    it("LB/RB is left out with one ring and shown with two", function()
      S.SetSelected(st, 1)
      check(S.Prompts(st, { ringCount = 1, maxRings = 8 }), "LB")
      check(S.Prompts(st, { ringCount = 2, maxRings = 8 }), "LB", "Ring", true)
      S.SetSelected(st, 2)
      check(S.Prompts(st, { ringCount = 2, maxRings = 8 }), "LB", "Ring", true)
    end)

    it("slots: empty slot has no X at all", function()
      S.SetSelected(st, 1)
      S.FocusSlot(st, 5)
      local p = prompts()
      check(p, "A", "Add", true)
      check(p, "B", "Back", true)
      check(p, "X")
      check(p, "Y", "Place on Action Bar", true)
    end)

    it("slots: filled slot", function()
      S.SetSelected(st, 2)
      S.FocusSlot(st, 2)
      local p = prompts()
      check(p, "A", "Move", true)
      check(p, "X", "Remove", true)
      check(p, "Y", "Place on Action Bar", true)
      check(p, "B", "Back", true)
      check(p, "LB", "Ring", true)
    end)

    it("buttons", function()
      S.SetSelected(st, 1)
      st.area = "buttons"
      local p = prompts()
      check(p, "A", "Select", true)
      check(p, "B", "Back", true)
      check(p, "X")
      check(p, "Y", "Place on Action Bar", true)
      check(p, "LB", "Ring", true)
    end)

    it("move mode", function()
      S.SetSelected(st, 1)
      S.FocusSlot(st, 2)
      press("A")
      local p = prompts()
      check(p, "A", "Cancel", true)
      check(p, "B", "Cancel", true)
      check(p, "X")
      check(p, "Y")
      check(p, "LB")
      press("RIGHT")
      check(prompts(), "A", "Swap", true)
      press("DOWN")
      check(prompts(), "A", "Move to End", true)
    end)

    -- rowDisabled is a guard: the state must not read it.
    it("picker", function()
      S.SetSelected(st, 1)
      S.FocusSlot(st, 4)
      press("A")
      local p = prompts({ rowDisabled = function() return true end })
      check(p, "A", "Add", true) -- greyed rows take A too
      check(p, "B", "Back", true)
      check(p, "X")
      check(p, "Y")
      check(p, "LB", "Category", true)
      check(S.Prompts(st, { rowCount = 0 }), "A", "Add", false)
      check(prompts(), "A", "Add", true)
      for _ = 1, 8 do press("RB") end
      assert.equal("macros", st.pickerTab)
      check(prompts(), "LB", "Category", true)
    end)

    local function Copy(extra)
      local c = {}
      for k, v in pairs(st) do c[k] = v end
      for k, v in pairs(extra) do c[k] = v end
      return c
    end

    -- Every mode, area, selection, tab and slot the ring count allows.
    local function EachState(count, visit)
      local base = Copy({})
      local selections = count == 0 and { false }
        or { 1, math.ceil(count / 2), count }
      local areas = count == 0 and { "tabs", "settings" } or { "tabs", "slots", "style", "buttons", "settings" }
      local function With(t)
        local s = {}
        for k, v in pairs(base) do s[k] = v end
        for k, v in pairs(t) do s[k] = v end
        visit(s)
      end
      for _, selected in ipairs(selections) do
        local sel = selected or nil
        for _, area in ipairs(areas) do
          for tab = 1, math.max(count + 1, 1) do
            for _, slot in ipairs({ 2, 7 }) do
              for button = 1, 3 do
                With({ selected = sel, area = area, tab = tab, slot = slot, button = button })
              end
            end
          end
        end
        if sel then
          for _, slot in ipairs({ 1, 2, 7 }) do
            With({ selected = sel, area = "slots", mode = "move", held = 1, slot = slot })
          end
          for _, name in ipairs({ "items", "mounts", "macros" }) do
            With({ selected = sel, area = "slots", mode = "picker", pickerTab = name })
          end
          With({ selected = sel, area = "style", mode = "styleList" })
          With({ selected = sel, area = "buttons", mode = "confirm" })
        end
      end
    end

    it("X, Y and LB/RB are there only when pressing them does something; A and B stay (spec 045 AC8)", function()
      for _, count in ipairs({ 0, 1, 2, 8 }) do
        for _, contents in ipairs({ { filled = 0, rowCount = 0 }, { filled = 3, rowCount = 3 } }) do
          local c = { ringCount = count, maxRings = 8, filled = contents.filled, rowCount = contents.rowCount }
          EachState(count, function(s)
            local function Acts(key)
              local copy = {}
              for k, v in pairs(s) do copy[k] = v end
              return S.Handle(copy, key, c) ~= nil
            end
            local p = S.Prompts(s, c)
            local where = table.concat({ s.mode, s.area, count, tostring(s.selected), s.tab, s.slot,
              s.button, c.filled }, " ")
            if s.mode == "confirm" then
              assert.same({}, p, where)
              return
            end
            for i, acts in pairs({ [2] = Acts("X"), [3] = Acts("Y"), [4] = Acts("LB") or Acts("RB") }) do
              assert.equal(acts, p[i] ~= nil, where .. " prompt " .. i)
              if acts then assert.is_true(p[i].enabled, where) end
            end
            assert.is_table(p[1], where)
            assert.is_table(p[5], where)
            local greyed = (s.mode == "picker" and c.rowCount == 0)
              or (s.mode == "browse" and s.area == "buttons" and s.button == 2 and c.filled == 0)
            assert.equal(not greyed, p[1].enabled, where)
            assert.is_true(p[5].enabled, where)
          end)
        end
      end
    end)

    it("uses Blizzard's Select, Back, Close and Cancel, else the English words (spec 045 AC9)", function()
      local ALL = { ACTION_LABEL_SELECT = "Wahl", FRAME_ACTION_BACK = "Zur", FRAME_ACTION_CLOSE = "Zu",
        FRAME_ACTION_CANCEL = "Abbruch" }
      local function Words(globals)
        local function Pair(s)
          local p = S.Prompts(s, ctx(), globals)
          return p[1].label .. "/" .. p[5].label
        end
        S.SetSelected(st, 1)
        return {
          Pair(Copy({ area = "tabs" })),
          Pair(Copy({ area = "buttons" })),
          Pair(Copy({ area = "style", mode = "styleList" })),
          Pair(Copy({ area = "slots", slot = 2, held = 2, mode = "move" })),
          Pair(Copy({ area = "slots", mode = "picker" })),
        }
      end
      local english = { "Select/Close", "Select/Back", "Select/Cancel", "Cancel/Cancel", "Add/Back" }
      assert.same({ "Wahl/Zu", "Wahl/Zur", "Wahl/Abbruch", "Abbruch/Abbruch", "Add/Zur" }, Words(ALL))
      assert.same(english, Words(nil))
      assert.same(english, Words({}))
      assert.same(english, Words({ ACTION_LABEL_SELECT = 5, FRAME_ACTION_BACK = {}, FRAME_ACTION_CLOSE = false,
        FRAME_ACTION_CANCEL = "" }))
      ALL.FRAME_ACTION_BACK = nil
      assert.same({ "Wahl/Zu", "Wahl/Back", "Wahl/Abbruch", "Abbruch/Abbruch", "Add/Back" }, Words(ALL))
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

    it("Down from each bottom-row slot enters the row at that column; Down again reaches Change Name", function()
      for slot = 5, 8 do
        S.SetSelected(st, 1)
        S.FocusSlot(st, slot)
        assert.is_nil(press("DOWN"))
        assert.same({ "style", slot - 4, slot }, { st.area, st.styleColumn, st.slot })
        assert.is_nil(press("DOWN"))
        assert.same({ "buttons", 3, slot - 4 }, { st.area, st.button, st.styleColumn })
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

    it("Up from Change Name enters the row at the kept column; Up again reaches the slot above it", function()
      for column = 1, 4 do
        S.SetSelected(st, 1)
        st.area, st.button, st.styleColumn = "buttons", 3, column
        assert.is_nil(press("UP"))
        assert.same({ "style", column }, { st.area, st.styleColumn })
        assert.is_nil(press("UP"))
        assert.same({ "slots", 4 + column }, { st.area, st.slot })
      end
    end)

    it("turning back on the row returns to where the player came from", function()
      for slot = 5, 8 do
        S.SetSelected(st, 1)
        S.FocusSlot(st, slot)
        press("DOWN") press("UP")
        assert.same({ "slots", slot }, { st.area, st.slot })
      end
      st.area, st.button = "buttons", 3
      press("UP") press("DOWN")
      assert.same({ "buttons", 3 }, { st.area, st.button })
      -- the list's last entry and Delete round-trip too
      st.area, st.button, st.tab = "buttons", 1, 1
      press("UP") press("DOWN")
      assert.same({ "buttons", 1 }, { st.area, st.button })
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

    it("FocusStyle takes the column from a slot, else the stored one (never from a button)", function()
      S.FocusSlot(st, 7)
      S.FocusStyle(st)
      assert.same({ "style", 3 }, { st.area, st.styleColumn })
      st.area, st.button, st.styleColumn = "buttons", 2, 4
      S.FocusStyle(st)
      assert.same({ "style", 4 }, { st.area, st.styleColumn })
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
      assert.same({ [1] = { key = "A", label = "Select", enabled = true },
        [5] = { key = "B", label = "Cancel", enabled = true } }, S.Prompts(st, ctx()))
    end)

    it("Clamp keeps the open list's mode with a ring selected, and leaves it with none", function()
      onRow(1)
      S.SetMode(st, "styleList")
      S.Clamp(st, ctx({ ringCount = 1, filled = 0 }))
      assert.same({ "style", "styleList" }, { st.area, st.mode })
      S.Clamp(st, ctx({ ringCount = 0, filled = 0 }))
      assert.same({ "tabs", "browse" }, { st.area, st.mode })
    end)

    it("prompts: A Select, no X, B Back, Y Place on Action Bar, one LB/RB Ring prompt", function()
      onRow(1)
      local p = S.Prompts(st, ctx())
      assert.same({ key = "A", label = "Select", enabled = true }, p[1])
      assert.is_nil(p[2])
      assert.same({ key = "B", label = "Back", enabled = true }, p[5])
      assert.same({ key = "Y", label = "Place on Action Bar", enabled = true }, p[3])
      assert.same({ key = "LB", label = "Ring", enabled = true }, p[4])
      assert.is_nil(p[6])
    end)
  end)
end)
