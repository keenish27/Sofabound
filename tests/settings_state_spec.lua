-- SettingsState (spec 038 T2): the Settings window's focus, actions and footer prompts.
local wow = require("tests.wow_stubs")

describe("SettingsState (spec 038 T2)", function()
  local State, state

  local function Row(id, kind, enabled)
    return { id = id, kind = kind or "checkbox", enabled = enabled }
  end

  local function Pages()
    return {
      { id = "rings", rows = { Row("a"), Row("b", "select"), Row("c", "button"), Row("d") } },
      { id = "windows", rows = { Row("e"), Row("f"), Row("g") } },
      { id = "ah", rows = { Row("h") } },
    }
  end

  local function Press(...)
    local action
    for _, input in ipairs({ ... }) do action = State.Handle(state, input) end
    return action
  end

  local function At(page, area, row)
    assert.same({ page, area, row }, { state.page, state.area, state.row })
  end

  before_each(function()
    State = wow.LoadAddon().SettingsState
    state = State.New(Pages())
  end)

  it("starts on the first page with focus in the category list", function()
    At(1, "list", nil)
    assert.equal("browse", state.mode)
  end)

  -- The spec's "Controller" table.
  describe("category list", function()
    it("Up and Down select and show the page, without wrapping", function()
      assert.is_nil(Press("UP"))
      assert.same({ name = "page" }, Press("DOWN"))
      At(2, "list", nil)
      Press("DOWN")
      assert.is_nil(Press("DOWN"))
      At(3, "list", nil)
      assert.same({ name = "page" }, Press("UP"))
      At(2, "list", nil)
    end)

    it("LB and RB change the page and stay in the list, without wrapping", function()
      assert.is_nil(Press("LB"))
      assert.same({ name = "page" }, Press("RB"))
      At(2, "list", nil)
      Press("RB")
      assert.is_nil(Press("RB"))
      At(3, "list", nil)
      Press("LB")
      At(2, "list", nil)
    end)

    it("Right and A enter the page; B leaves; Left and X do nothing", function()
      for _, input in ipairs({ "RIGHT", "A" }) do
        state = State.New(Pages())
        assert.same({ name = "focus" }, Press(input))
        At(1, "rows", "a")
      end
      state = State.New(Pages())
      assert.same({ name = "leave" }, Press("B"))
      assert.is_nil(Press("LEFT"))
      assert.is_nil(Press("X"))
      At(1, "list", nil)
    end)
  end)

  describe("rows", function()
    before_each(function() Press("A") end)

    it("Up and Down move; Up from the first row reaches Defaults; Down stops at the last", function()
      Press("DOWN", "DOWN", "DOWN")
      At(1, "rows", "d")
      assert.is_nil(Press("DOWN"))
      At(1, "rows", "d")
      Press("UP", "UP", "UP")
      At(1, "rows", "a")
      assert.same({ name = "focus" }, Press("UP"))
      At(1, "defaults", nil)
    end)

    it("a checkbox row: A toggles, Left goes to the list, Right and X do nothing", function()
      assert.same({ name = "toggle", row = "a" }, Press("A"))
      assert.is_nil(Press("RIGHT"))
      assert.is_nil(Press("X"))
      At(1, "rows", "a")
      Press("LEFT")
      At(1, "list", nil)
    end)

    it("a select row: Left and Right step, A opens the list", function()
      Press("DOWN")
      assert.same({ name = "step", row = "b", step = -1 }, Press("LEFT"))
      assert.same({ name = "step", row = "b", step = 1 }, Press("RIGHT"))
      assert.same({ name = "openChoices", row = "b" }, Press("A"))
      At(1, "rows", "b")
      assert.equal("browse", state.mode) -- the window sets the mode once the list is open
    end)

    it("a button row: A presses it, Left goes to the list, Right does nothing", function()
      Press("DOWN", "DOWN")
      assert.same({ name = "press", row = "c" }, Press("A"))
      assert.is_nil(Press("RIGHT"))
      Press("LEFT")
      At(1, "list", nil)
    end)

    it("B goes to the list from every kind of row", function()
      for _, id in ipairs({ "a", "b", "c" }) do
        assert.is_true(State.FocusRow(state, id))
        assert.same({ name = "focus" }, Press("B"))
        At(1, "list", nil)
      end
    end)

    it("LB and RB land on the new page's first row, not its last focused one", function()
      Press("DOWN")
      assert.same({ name = "page" }, Press("RB"))
      At(2, "rows", "e")
      Press("DOWN", "LB")
      At(1, "rows", "a")
      assert.is_nil(Press("LB"))
      At(1, "rows", "a")
      Press("RB", "RB")
      assert.is_nil(Press("RB"))
      At(3, "rows", "h")
    end)

    it("entering a page goes back to its last focused row", function()
      Press("DOWN", "DOWN", "B", "DOWN", "A", "DOWN", "B", "UP", "A")
      At(1, "rows", "c")
      Press("B", "DOWN", "RIGHT")
      At(2, "rows", "f")
      Press("B", "DOWN", "A")
      At(3, "rows", "h")
    end)
  end)

  describe("the Defaults button", function()
    before_each(function() Press("A", "UP") end)

    it("Down goes to the first row, Left and B to the list, A opens the dialog", function()
      assert.same({ name = "openDialog" }, Press("A"))
      assert.is_nil(Press("UP"))
      assert.is_nil(Press("RIGHT"))
      assert.is_nil(Press("X"))
      At(1, "defaults", nil)
      Press("DOWN")
      At(1, "rows", "a")
      for _, input in ipairs({ "LEFT", "B" }) do
        State.FocusDefaults(state)
        Press(input)
        At(1, "list", nil)
      end
    end)

    it("LB and RB change the page and focus its first row", function()
      Press("RB")
      At(2, "rows", "e")
      State.FocusDefaults(state)
      Press("LB")
      At(1, "rows", "a")
    end)
  end)

  describe("greyed rows (AC3)", function()
    local function Grey(...)
      local pages, grey = Pages(), {}
      for _, id in ipairs({ ... }) do grey[id] = true end
      for _, page in ipairs(pages) do
        for _, row in ipairs(page.rows) do row.enabled = not grey[row.id] end
      end
      return pages
    end

    it("are skipped, the first and last row too", function()
      state = State.New(Grey("a", "c", "d"))
      Press("A")
      At(1, "rows", "b")
      assert.is_nil(Press("DOWN"))
      Press("UP")
      At(1, "defaults", nil)
      Press("DOWN")
      At(1, "rows", "b")
      state = State.New(Grey("b", "c"))
      Press("A", "DOWN")
      At(1, "rows", "d")
      Press("UP")
      At(1, "rows", "a")
      assert.is_false(State.FocusRow(state, "b"))
      assert.is_false(State.FocusRow(state, "nothing"))
    end)

    it("GoToRow finds a row on any page; a greyed or unknown one changes nothing (spec 041)", function()
      state = State.New(Grey("f"))
      assert.is_true(State.GoToRow(state, "g"))
      At(2, "rows", "g")
      for _, id in ipairs({ "f", "nothing" }) do
        assert.is_false(State.GoToRow(state, id))
        At(2, "rows", "g")
      end
      assert.is_true(State.GoToRow(state, "b"))
      At(1, "rows", "b")
      Press("DOWN", "B")
      At(1, "list", nil)
      Press("A")
      At(1, "rows", "c") -- the page's last focused row, as after any other move
    end)

    it("with no enabled row, entering goes to Defaults", function()
      state = State.New(Grey("a", "b", "c", "d"))
      Press("A")
      At(1, "defaults", nil)
      assert.is_nil(Press("DOWN"))
      Press("RB", "LB")
      At(1, "defaults", nil)
    end)

    it("a focused row that turns grey or goes: the one before, else after, else Defaults", function()
      local function After(focus, pages)
        state = State.New(Pages())
        Press("A")
        State.FocusRow(state, focus)
        State.SetPages(state, pages)
        return state.row or state.area
      end
      assert.equal("c", After("c", Pages()))
      assert.equal("a", After("c", Grey("b", "c")))
      assert.equal("c", After("b", Grey("a", "b")))
      assert.equal("defaults", After("b", Grey("a", "b", "c", "d")))
      local gone = Pages()
      table.remove(gone[1].rows, 2)
      assert.equal("a", After("b", gone))
      table.remove(gone[1].rows, 1) -- only c and d are left
      assert.equal("c", After("a", gone))
      gone[1].rows = { Row("z", "checkbox", false) }
      assert.equal("defaults", After("d", gone))
    end)

    it("the remembered row gets the same rule on entering", function()
      Press("A", "DOWN", "DOWN", "B")
      State.SetPages(state, Grey("c"))
      Press("A")
      At(1, "rows", "b")
    end)
  end)

  it("SetPages keeps the shown page when pages change", function()
    Press("RB", "RB")
    local pages = Pages()
    table.remove(pages, 2)
    State.SetPages(state, pages)
    At(2, "list", nil)
  end)

  it("the mouse selects a category", function()
    Press("A")
    assert.is_true(State.SelectPage(state, 2))
    At(2, "list", nil)
    assert.is_false(State.SelectPage(state, 4))
    At(2, "list", nil)
  end)

  it("in the open list only Up, Down, A and B act", function()
    Press("A", "DOWN")
    State.SetMode(state, "choices")
    assert.same({ name = "moveHighlight", step = -1 }, Press("UP"))
    assert.same({ name = "moveHighlight", step = 1 }, Press("DOWN"))
    assert.same({ name = "choose" }, Press("A"))
    assert.same({ name = "closeChoices" }, Press("B"))
    for _, input in ipairs({ "LEFT", "RIGHT", "LB", "RB", "X" }) do assert.is_nil(Press(input), input) end
    At(1, "rows", "b")
  end)

  it("in the dialog only A, X and B act", function()
    Press("RB", "A", "UP")
    State.SetMode(state, "dialog")
    assert.same({ name = "resetAll" }, Press("A"))
    assert.same({ name = "resetPage", page = "windows" }, Press("X"))
    assert.same({ name = "closeDialog" }, Press("B"))
    for _, input in ipairs({ "UP", "DOWN", "LEFT", "RIGHT", "LB", "RB" }) do assert.is_nil(Press(input), input) end
    At(2, "defaults", nil)
  end)

  it("gives the footer for each state, in PROMPT_KEYS order (AC9)", function()
    assert.same({ "A", "LB", "B" }, State.PROMPT_KEYS)
    local function Footer(canGoBack)
      local prompts, out = State.Prompts(state, canGoBack), {}
      for i, key in ipairs(State.PROMPT_KEYS) do
        local item = prompts[i]
        if item then
          assert.equal(key, item.key)
          assert.is_true(item.enabled)
          out[#out + 1] = item.key .. " " .. item.label
        end
      end
      return table.concat(out, ", ")
    end
    assert.equal("A Select, LB Category, B Close", Footer(false))
    assert.equal("A Select, LB Category, B Close", Footer(nil))
    assert.equal("A Select, LB Category, B Back", Footer(true))
    for _, input in ipairs({ "A", "DOWN", "DOWN", "UP", "UP", "UP" }) do
      Press(input) -- a checkbox, select and button row, then Defaults
      assert.equal("A Select, LB Category, B Back", Footer(false))
      assert.equal("A Select, LB Category, B Back", Footer(true))
    end
    At(1, "defaults", nil)
    for _, canGoBack in ipairs({ false, true }) do
      State.SetMode(state, "choices")
      assert.equal("A Select, B Cancel", Footer(canGoBack))
      State.SetMode(state, "dialog")
      assert.equal("", Footer(canGoBack))
    end
  end)

  it("LB/RB is there only when it can change the page; A and B stay (spec 045 AC8)", function()
    for _, pages in ipairs({ { Pages()[1] }, Pages() }) do
      for index = 1, #pages do
        for _, area in ipairs({ "list", "rows", "defaults" }) do
          for _, mode in ipairs({ "browse", "choices", "dialog" }) do
            local function Make()
              local s = State.New(pages)
              State.SelectPage(s, index)
              if area == "rows" then State.FocusRow(s, pages[index].rows[1].id) end
              if area == "defaults" then State.FocusDefaults(s) end
              State.SetMode(s, mode)
              return s
            end
            local p = State.Prompts(Make(), false)
            local where = table.concat({ #pages, index, area, mode }, " ")
            if mode == "dialog" then
              assert.same({}, p, where) -- the dialog's buttons show its keys
            else
              local acts = State.Handle(Make(), "LB") ~= nil or State.Handle(Make(), "RB") ~= nil
              assert.equal(acts, p[2] ~= nil, where)
              assert.is_true(p[1].enabled, where)
              assert.is_true(p[3].enabled, where)
              if p[2] then assert.is_true(p[2].enabled, where) end
            end
          end
        end
      end
    end
  end)

  it("uses Blizzard's Select, Back, Close and Cancel, else the English words (spec 045 AC9)", function()
    local ALL = { ACTION_LABEL_SELECT = "Wahl", FRAME_ACTION_BACK = "Zur", FRAME_ACTION_CLOSE = "Zu",
      FRAME_ACTION_CANCEL = "Abbruch" }
    local function Words(globals)
      local out = {}
      local function Add(canGoBack)
        local p = State.Prompts(state, canGoBack, globals)
        out[#out + 1] = p[1].label .. "/" .. p[3].label
      end
      State.SetMode(state, "browse")
      Add(false)
      Add(true)
      State.SetMode(state, "choices")
      Add(false)
      return out
    end
    local english = { "Select/Close", "Select/Back", "Select/Cancel" }
    assert.same({ "Wahl/Zu", "Wahl/Zur", "Wahl/Abbruch" }, Words(ALL))
    assert.same(english, Words(nil))
    assert.same(english, Words({}))
    assert.same(english, Words({ ACTION_LABEL_SELECT = 5, FRAME_ACTION_BACK = {}, FRAME_ACTION_CLOSE = false,
      FRAME_ACTION_CANCEL = "" }))
    ALL.FRAME_ACTION_CLOSE = nil
    assert.same({ "Wahl/Close", "Wahl/Zur", "Wahl/Abbruch" }, Words(ALL))
  end)
end)
