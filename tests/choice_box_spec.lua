-- ChoiceBox.lua (spec 023 F1, AC32): the shared choice control. The choices here have nothing to do
-- with rings. The ring editor's use of it is in ring_editor_style_spec.lua, and what its code may
-- use is in static_spec.lua.
local wow = require("tests.wow_stubs")

local C = "common-dropdown-c-button"
local BOX_ATLASES = {
  "common-dropdown-icon-back", "common-dropdown-icon-back-disabled",
  "common-dropdown-icon-next", "common-dropdown-icon-next-disabled",
  C, C .. "-disabled", C .. "-hover-2", C .. "-pressed-2", C .. "-pressedhover-2",
}
local BOX_STATE_ATLASES = { C .. "-hover-1", C .. "-pressed-1", C .. "-pressedhover-1", C .. "-open" }
local LIST_ATLASES = { "common-dropdown-c-bg", "common-dropdown-tickradial",
  "common-dropdown-icon-radialtick-yellow" }
local HIGHLIGHT = "search-highlight"

local function Fruit()
  return { { value = "apple", text = "Apple" }, { value = "pear", text = "Pear" }, { value = 3, text = "Plum" } }
end

describe("ChoiceBox pure logic", function()
  local B

  before_each(function()
    B = wow.LoadAddon().ChoiceBox
  end)

  it("IndexOf finds a value of any type, or nothing", function()
    assert.equal(1, B.IndexOf(Fruit(), "apple"))
    assert.equal(3, B.IndexOf(Fruit(), 3))
    assert.equal(2, B.IndexOf({ { value = true }, { value = false } }, false))
    assert.is_nil(B.IndexOf(Fruit(), "3"))
    assert.is_nil(B.IndexOf(Fruit(), nil))
    assert.is_nil(B.IndexOf({}, "apple"))
  end)

  it("StepIndex moves one place and never wraps", function()
    assert.equal(2, B.StepIndex(3, 1, 1))
    assert.equal(3, B.StepIndex(3, 2, 1))
    assert.is_nil(B.StepIndex(3, 3, 1))
    assert.equal(1, B.StepIndex(3, 2, -1))
    assert.is_nil(B.StepIndex(3, 1, -1))
    assert.is_nil(B.StepIndex(1, 1, 1))
    for _, step in ipairs({ 0, 2, -2, "1" }) do assert.is_nil(B.StepIndex(3, 2, step)) end
    assert.is_nil(B.StepIndex(3, 2, nil))
    assert.is_nil(B.StepIndex(3, nil, 1))
    assert.is_nil(B.StepIndex(0, nil, 1))
  end)

  it("StepValue and CanStep follow the choices' order, with no wrap or step from an unknown value", function()
    assert.equal("pear", B.StepValue(Fruit(), "apple", 1))
    assert.equal(3, B.StepValue(Fruit(), "pear", 1))
    assert.is_nil(B.StepValue(Fruit(), 3, 1))
    assert.is_nil(B.StepValue(Fruit(), "apple", -1))
    assert.is_nil(B.StepValue(Fruit(), "fig", 1))
    assert.is_true(B.CanStep(Fruit(), "pear", -1))
    assert.is_true(B.CanStep(Fruit(), "pear", 1))
    assert.is_false(B.CanStep(Fruit(), 3, 1))
    assert.is_false(B.CanStep(Fruit(), "fig", -1))
    -- false is a value like any other.
    local onOff = { { value = false, text = "Off" }, { value = true, text = "On" } }
    assert.is_true(B.CanStep(onOff, true, -1))
    assert.is_false(B.StepValue(onOff, true, -1))
  end)

  it("the highlight starts on the current value, else the first choice", function()
    assert.equal(2, B.StartHighlight(Fruit(), "pear"))
    assert.equal(1, B.StartHighlight(Fruit(), "fig"))
    assert.is_nil(B.StartHighlight({}, "pear"))
  end)

  it("the list is below, unless it would go past the bottom of the bounds", function()
    assert.equal(73, B.ListHeight(3)) -- 6 + 3 x 20 + 7
    assert.equal(33, B.ListHeight(1))
    assert.equal("below", B.ListSide(173, 100, 73)) -- just fits
    assert.equal("above", B.ListSide(172, 100, 73))
    assert.equal("below", B.ListSide(500, 100, 73))
    assert.equal("below", B.ListSide(nil, 100, 73))
    assert.equal("below", B.ListSide(100, nil, 73))
  end)
end)

describe("ChoiceBox widget", function()
  local ns, window, calls

  -- opts.missing: atlases this client doesn't have.
  local function Load(missing)
    ns = wow.LoadAndInit()
    local gone = {}
    for _, atlas in ipairs(missing or {}) do gone[atlas] = true end
    for _, list in ipairs({ BOX_ATLASES, BOX_STATE_ATLASES, LIST_ATLASES, { HIGHLIGHT } }) do
      for _, atlas in ipairs(list) do wow.knownAtlases[atlas] = (not gone[atlas]) or nil end
    end
    window = CreateFrame("Frame", nil, UIParent)
    calls = {}
  end

  local function Record(name)
    return function(...) calls[#calls + 1] = { name, ... } end
  end

  -- A control in its own area of the window, with every callback unless opts changes one (false: none).
  local function New(opts)
    opts = opts or {}
    local area = CreateFrame("Frame", nil, window)
    local function Callback(name)
      if opts[name] == false then return nil end
      return opts[name] or Record(name)
    end
    return ns.ChoiceBox.New(area, {
      choices = opts.choices or Fruit(), value = opts.value or "pear", bounds = window,
      highlightAtlas = HIGHLIGHT, onStep = Callback("onStep"), onChoose = Callback("onChoose"),
      onBoxClick = Callback("onBoxClick"), onBlockedStep = Callback("onBlockedStep"),
    }), area
  end

  local function Text(control) return control.box.text:GetText() end
  local function Fire(frame, script) frame.scripts[script](frame) end
  local function Arrows(control) return control.back:IsEnabled(), control.next:IsEnabled() end
  -- The rows whose `region` ("tick" or "highlight") shows.
  local function Rows(control, region)
    local out = {}
    for i, row in ipairs(control.list.rows) do
      if row[region]:IsShown() then out[#out + 1] = i end
    end
    return out
  end
  local function Place(control)
    assert.equal(1, control.list:GetNumPoints())
    return { control.list:GetPoint(1) }
  end

  before_each(function() Load() end)
  after_each(function()
    assert.same({}, wow.errors)
    assert.same({}, wow.blocked)
  end)

  it("loads after ControllerUI and before the ring files, and makes no frames on load", function()
    local pos, firstRing = {}, nil
    for i, file in ipairs(wow.TocFiles()) do
      pos[file] = i
      if not firstRing and file:find("^Ring") then firstRing = i end
    end
    assert.is_true(pos["ControllerUI.lua"] < pos["ChoiceBox.lua"])
    assert.is_true(pos["ChoiceBox.lua"] < firstRing)
    local fresh, before = { ControllerUI = ns.ControllerUI }, #wow.frames
    assert(loadfile("Sofabound/ChoiceBox.lua"))("Sofabound", fresh)
    assert.is_function(fresh.ChoiceBox.New)
    assert.equal(before, #wow.frames)
  end)

  it("makes only unnamed, unprotected, template-free frames with mouse scripts, and none later", function()
    local before = #wow.frames
    local control, area = New()
    local made = #wow.frames
    assert.equal(10, made - before) -- the area, box, two arrows, two covers, list and three rows
    local allowed = { OnClick = true, OnEnter = true, OnLeave = true, OnMouseDown = true, OnMouseUp = true,
      OnHide = true }
    for i = before + 1, made do
      local frame = wow.frames[i]
      assert.is_nil(frame:GetName())
      assert.is_false(frame:IsProtected())
      assert.is_nil(frame.template)
      assert.is_nil(frame.templates)
      assert.same({}, frame.events)
      assert.same({}, frame.attributes)
      assert.is_nil(frame.dragButtons)
      for script in pairs(frame.scripts) do assert.is_true(allowed[script], script) end
      if frame ~= area then assert.is_true(frame:GetParent() == area or frame:GetParent() == control.list) end
    end
    control:Open()
    control:MoveHighlight(1)
    control:SetValue("apple")
    control:SetChoices(Fruit())
    control:Close()
    control:Open()
    control:Reset()
    assert.equal(made, #wow.frames)
    assert.same({}, wow.sounds)
  end)

  describe("value and choices", function()
    it("shows the value's text, and only enables the arrows that can step", function()
      local control = New({ value = "apple" })
      assert.equal("Apple", Text(control))
      assert.same({ false, true }, { Arrows(control) })
      control:SetValue("pear")
      assert.equal("Pear", Text(control))
      assert.same({ true, true }, { Arrows(control) })
      control:SetValue(3)
      assert.equal("Plum", Text(control))
      assert.same({ true, false }, { Arrows(control) })
      assert.same({}, calls) -- setting it calls nothing
    end)

    it("an unknown value shows no text, can't step and has no mark", function()
      local control = New({ value = "fig" })
      assert.equal("", Text(control))
      assert.same({ false, false }, { Arrows(control) })
      assert.same({}, Rows(control, "tick"))
      assert.is_true(control:Open())
      assert.equal("apple", control:GetHighlighted())
    end)

    it("an arrow click asks for a step and gives the value that way, and a refusal changes nothing", function()
      local control = New()
      control.next:Click()
      control.back:Click()
      assert.same({ { "onStep", 1, 3 }, { "onStep", -1, "apple" } }, calls)
      assert.equal("Pear", Text(control))
      assert.same({ true, true }, { Arrows(control) })
    end)

    it("an arrow can step to false, and a row can choose it", function()
      local control = New({ value = true,
        choices = { { value = false, text = "Off" }, { value = true, text = "On" } } })
      assert.same({ true, false }, { Arrows(control) })
      control.back:Click()
      assert.same({ { "onStep", -1, false } }, calls)
      control:SetValue(false)
      assert.equal("Off", Text(control))
      assert.same({ false, true }, { Arrows(control) })
      control:Open()
      assert.is_false(control:GetHighlighted())
      control.list.rows[1]:Click()
      assert.same({ "onChoose", false }, calls[2])
    end)

    it("a refused row click changes nothing, and doesn't close the list by itself", function()
      local control = New()
      control:Open()
      control.list.rows[3]:Click()
      control.list.rows[2]:Click() -- the current value is reported too
      assert.same({ { "onChoose", 3 }, { "onChoose", "pear" } }, calls)
      assert.equal("Pear", Text(control))
      assert.same({ 2 }, Rows(control, "tick"))
      assert.is_true(control:IsOpen())
    end)

    it("shows the new value when the window accepts the request", function()
      local control
      control = New({
        onStep = function(_, value) control:SetValue(value) end,
        onChoose = function(value)
          control:SetValue(value)
          control:Close()
        end,
      })
      control.next:Click()
      assert.equal("Plum", Text(control))
      assert.same({ true, false }, { Arrows(control) })
      control:Open()
      control.list.rows[1]:Click()
      assert.equal("Apple", Text(control))
      assert.same({ false, true }, { Arrows(control) })
      assert.is_false(control:IsOpen())
    end)

    it("works without onStep and onChoose", function()
      local control = New({ onStep = false, onChoose = false })
      control.next:Click()
      control:Open()
      control.list.rows[1]:Click()
      assert.equal("Pear", Text(control))
    end)

    it("updates the choices' text at any time, in the box and in the open list", function()
      local control = New()
      local choices = Fruit()
      choices[2].text = "Pear (ripe)"
      assert.is_true(control:SetChoices(choices))
      assert.equal("Pear (ripe)", Text(control))
      control:Open()
      control:MoveHighlight(1)
      choices[3].text = "Plum (sour)"
      control:SetValue("pear") -- a redraw
      assert.equal("Plum", control.list.rows[3].text:GetText()) -- it has its own copy
      assert.is_true(control:SetChoices(choices))
      assert.equal("Plum (sour)", control.list.rows[3].text:GetText())
      assert.is_true(control:IsOpen())
      assert.same({ 3 }, Rows(control, "highlight"))
      assert.equal("pear", control.value)
    end)

    it("keeps the highlight on its value in new choices, else starts again from the current one", function()
      local control = New()
      control:Open()
      control:MoveHighlight(1)
      control:SetChoices({ { value = 3, text = "Plum" }, { value = "fig", text = "Fig" },
        { value = "pear", text = "Pear" } })
      assert.equal(3, control:GetHighlighted())
      assert.same({ 1 }, Rows(control, "highlight"))
      control:SetChoices(Fruit())
      control:SetChoices({ { value = "fig", text = "Fig" }, { value = "pear", text = "Pear" },
        { value = "lime", text = "Lime" } })
      assert.equal("pear", control:GetHighlighted())
    end)

    it("refuses a different number of choices and keeps the old ones", function()
      local control = New()
      local more = Fruit()
      more[4] = { value = "fig", text = "Fig" }
      assert.is_false(control:SetChoices(more))
      assert.is_false(control:SetChoices({ { value = "pear", text = "Other" } }))
      assert.equal("Pear", Text(control))
      assert.equal(3, #control.choices)
    end)

    it("doesn't change when the window's own table does", function()
      local choices = Fruit()
      local control = New({ choices = choices })
      choices[2].value, choices[2].text, choices[3] = "fig", "Fig", nil
      control:SetValue("pear")
      assert.equal("Pear", Text(control))
      assert.is_true(control.next:IsEnabled())
    end)
  end)

  describe("the list", function()
    it("starts hidden and only Open opens it, with the current value marked and highlighted", function()
      local control = New({ value = 3 })
      assert.is_false(control:IsOpen())
      assert.is_false(control.list:IsShown())
      assert.is_nil(control:GetHighlighted())
      assert.is_false(control:MoveHighlight(1))
      control.box:Click()
      control.back:Click()
      assert.is_false(control.list:IsShown())
      assert.is_true(control:Open())
      assert.is_true(control:IsOpen())
      assert.is_true(control.list:IsVisible())
      assert.same({ 3 }, Rows(control, "tick"))
      assert.same({ 3 }, Rows(control, "highlight"))
      local texts = {}
      for i, row in ipairs(control.list.rows) do texts[i] = row.text:GetText() end
      assert.same({ "Apple", "Pear", "Plum" }, texts)
    end)

    it("moves the highlight with no wrap, leaves the value alone, and starts over each time", function()
      local control = New()
      control:Open()
      assert.is_true(control:MoveHighlight(1))
      assert.equal(3, control:GetHighlighted())
      assert.is_false(control:MoveHighlight(1))
      assert.equal(3, control:GetHighlighted())
      assert.same({ 3 }, Rows(control, "highlight"))
      assert.same({ 2 }, Rows(control, "tick"))
      assert.is_true(control:Open()) -- already open: nothing changes
      assert.equal(3, control:GetHighlighted())
      assert.is_true(control:MoveHighlight(-1))
      assert.is_true(control:MoveHighlight(-1))
      assert.is_false(control:MoveHighlight(-1))
      assert.equal("apple", control:GetHighlighted())
      assert.equal("pear", control.value)
      assert.same({}, calls)
      control:Close()
      assert.same({}, Rows(control, "highlight"))
      control:Open()
      assert.equal("pear", control:GetHighlighted())
    end)

    it("a new value moves the mark, not the highlight", function()
      local control = New()
      control:Open()
      control:SetValue("apple")
      assert.same({ 1 }, Rows(control, "tick"))
      assert.same({ 2 }, Rows(control, "highlight"))
    end)

    it("closes without a request, and closing twice is fine", function()
      local control = New()
      control:Open()
      control:MoveHighlight(1)
      control:Close()
      control:Close()
      assert.is_false(control:IsOpen())
      assert.is_false(control.list:IsShown())
      assert.is_nil(control:GetHighlighted())
      assert.same({}, calls)
      assert.equal("Pear", Text(control))
    end)

    it("a click on a row of a closed list asks for nothing", function()
      local control = New()
      control.list.rows[1]:Click()
      assert.same({}, calls)
    end)

    it("hiding the control or the window closes it, and showing it again doesn't reopen it", function()
      local control, area = New()
      for _, frame in ipairs({ area, window }) do
        control:Open()
        frame:Hide()
        assert.is_false(control:IsOpen())
        assert.is_false(control.list:IsShown())
        frame:Show()
        assert.is_false(control.list:IsVisible())
        assert.is_false(control.back.cover:IsShown())
      end
    end)

    it("Reset closes it even if the client never runs OnHide", function()
      local control, area = New()
      control.list.scripts.OnHide = nil
      control:Open()
      area:Hide()
      control:Reset()
      area:Show()
      assert.is_false(control:IsOpen())
      assert.is_false(control.list:IsShown())
    end)

    it("doesn't open while the control is hidden, or with no choices", function()
      local control, area = New()
      area:Hide()
      assert.is_false(control:Open())
      area:Show()
      assert.is_false(control.list:IsShown())
      assert.is_false(control:IsOpen())
      assert.is_false(New({ choices = {} }):Open())
    end)

    it("opens below the box, or above it when it would go past the bottom of the bounds", function()
      local control = New()
      window.stubRect = { 100, 100, 600, 352 }
      control.box.stubRect = { 300, 173, 220, 26 } -- 73 above the bottom: the list just fits
      control:Open()
      assert.same({ "TOPLEFT", control.box, "BOTTOMLEFT", 0, 0 }, Place(control))
      control:Close()
      control.box.stubRect = { 300, 172, 220, 26 }
      control:Open()
      assert.same({ "BOTTOMLEFT", control.box, "TOPLEFT", 0, 0 }, Place(control))
      control:Close()
      control.box.stubRect = { 300, 300, 220, 26 } -- worked out again each time
      control:Open()
      assert.same({ "TOPLEFT", control.box, "BOTTOMLEFT", 0, 0 }, Place(control))
    end)

    it("opens below when a position isn't known or there are no bounds", function()
      local control = New()
      control.box.stubRect = { 0, 5, 220, 26 }
      control:Open() -- the window has no position
      assert.same({ "TOPLEFT", control.box, "BOTTOMLEFT", 0, 0 }, Place(control))
      local other = ns.ChoiceBox.New(CreateFrame("Frame", nil, window), { choices = Fruit(), value = 3 })
      other.box.stubRect = { 0, 5, 220, 26 }
      assert.is_true(other:Open())
      assert.same({ "TOPLEFT", other.box, "BOTTOMLEFT", 0, 0 }, Place(other))
    end)

    it("stays closed if placing it raises, and opens once it can be placed", function()
      local control = New({ value = "apple" })
      for _, frame in ipairs({ control.box, window }) do
        frame.GetRect = function() error("no position") end
        local ok = pcall(control.Open, control)
        assert.is_false(ok)
        assert.is_false(control:IsOpen())
        assert.is_false(control.list:IsShown())
        assert.is_nil(control:GetHighlighted())
        assert.is_false(control:MoveHighlight(1))
        assert.same({}, Rows(control, "highlight"))
        assert.is_false(control.back.cover:IsShown())
        frame.GetRect = nil
      end
      assert.is_true(control:Open())
      assert.is_true(control.list:IsVisible())
      assert.equal("apple", control:GetHighlighted())
    end)

    it("treats a secret position as unknown, without using it, and works without issecretvalue", function()
      -- Comparing or doing math on this table raises, as it would on a secret.
      local secret = setmetatable({}, {
        __lt = function() error("compared a secret") end, __le = function() error("compared a secret") end,
        __sub = function() error("did math on a secret") end, __eq = function() error("compared a secret") end,
      })
      local checked = 0
      _G.issecretvalue = function(value)
        if rawequal(value, secret) then
          checked = checked + 1
          return true
        end
        return false
      end
      local control = New()
      -- Opens above when both positions are known, so "below" shows the secret was ignored. The
      -- number is a secret too in the second pair, so a type check can't be what ignores it.
      local function Try(boxBottom, windowBottom)
        control.box.stubRect = { 0, boxBottom, 220, 26 }
        window.stubRect = { 0, windowBottom, 600, 352 }
        assert.is_true(control:Open())
        local point = Place(control)[1]
        control:Close()
        return point
      end
      assert.equal("BOTTOMLEFT", Try(110, 100))
      assert.equal("TOPLEFT", Try(secret, 100))
      assert.equal("TOPLEFT", Try(110, secret))
      assert.equal(2, checked)
      _G.issecretvalue = function(value) return value == 110 end
      assert.equal("TOPLEFT", Try(110, 100))
      _G.issecretvalue = function(value) return value == 100 end
      assert.equal("TOPLEFT", Try(110, 100))
      _G.issecretvalue = nil
      assert.equal("BOTTOMLEFT", Try(110, 100))
    end)

    it("takes the mouse over its whole area, and isn't a drop target", function()
      local control = New()
      local list = control.list
      assert.is_true(list:IsMouseEnabled())
      assert.same({ 220, 73 }, { list:GetSize() })
      assert.same({ 0, 0, 0, 0 }, { list:GetHitRectInsets() })
      for i, row in ipairs(list.rows) do
        assert.equal("Button", row.frameType)
        assert.is_true(row:IsMouseEnabled())
        assert.same({ 214, 20 }, { row:GetSize() })
        assert.same({ "TOPLEFT", list, "TOPLEFT", 3, -6 - (i - 1) * 20 }, { row:GetPoint(1) })
      end
      control:Open()
      for _, frame in ipairs({ list, list.rows[1], control.box, control.back, control.next, control.back.cover }) do
        assert.is_false(wow.ReceiveDrag(frame))
        assert.is_false(wow.DragStart(frame))
      end
    end)

    it("is above its neighbors and what's on them, and its rows are above it", function()
      local control = New()
      local frame = window
      for depth = 1, 10 do -- another control in the window, with more on it
        frame = CreateFrame("Button", nil, frame)
        assert.is_true(control.list:GetFrameLevel() > frame:GetFrameLevel(), depth)
      end
      for _, part in ipairs({ control.box, control.back, control.next, control.next.cover }) do
        assert.is_true(control.list:GetFrameLevel() > part:GetFrameLevel())
      end
      for _, row in ipairs(control.list.rows) do
        assert.is_true(row:GetFrameLevel() > control.list:GetFrameLevel())
      end
    end)

    it("keeps each text on one line, between its mark and the row's right edge", function()
      for _, missing in ipairs({ {}, LIST_ATLASES }) do
        Load(missing)
        for _, row in ipairs(New().list.rows) do
          local point, rel, relPoint = row.text:GetPoint(1)
          assert.same({ "LEFT", row.mark, "RIGHT" }, { point, rel, relPoint })
          assert.same({ "RIGHT", row, "RIGHT", 0, 0 }, { row.text:GetPoint(2) })
          assert.equal(1, row.text:GetMaxLines())
          assert.equal("LEFT", row.text:GetJustifyH())
        end
      end
    end)
  end)

  describe("clicks on the box and disabled arrows", function()
    it("the box takes the mouse only when the window asks for its clicks", function()
      local control = New()
      assert.equal("Button", control.box.frameType)
      assert.is_true(control.box:IsMouseEnabled())
      control.box:Click()
      control:Open()
      control.box:Click()
      assert.same({ { "onBoxClick" }, { "onBoxClick" } }, calls)
      assert.is_true(control:IsOpen()) -- the window decides

      local plain = New({ onBoxClick = false })
      assert.equal("Frame", plain.box.frameType)
      assert.is_false(plain.box:IsMouseEnabled())
      assert.same({}, plain.box.scripts)
      assert.is_false(plain.boxStates)
    end)

    it("a box that takes clicks shows Blizzard's hover, press and open looks, and its text moves with a press",
      function()
        local control = New()
        local box = control.box
        local function Look()
          local _, _, _, x, y = box.text:GetPoint(1)
          assert.equal(1, box.text:GetNumPoints())
          return { box.bg:GetAtlas(), x, y }
        end
        assert.is_true(control.boxStates)
        for _, step in ipairs({
          { "OnEnter", "-hover-1", 0, 0 }, { "OnMouseDown", "-pressedhover-1", 2, -1 },
          { "OnLeave", "-pressed-1", 2, -1 }, { "OnMouseUp", "", 0, 0 },
        }) do
          Fire(box, step[1])
          assert.same({ C .. step[2], step[3], step[4] }, Look(), step[1])
          control:SetValue("pear") -- a redraw keeps it
          assert.same({ C .. step[2], step[3], step[4] }, Look(), step[1])
        end
        control:Open()
        assert.same({ C .. "-open", 0, 0 }, Look())
        Fire(box, "OnEnter") -- hover wins over open
        assert.same({ C .. "-hover-1", 0, 0 }, Look())
        Fire(box, "OnLeave")
        control:Close()
        assert.same({ C, 0, 0 }, Look())
        for _, clear in ipairs({ function() Fire(box, "OnHide") end, function() control:Reset() end }) do
          Fire(box, "OnEnter")
          Fire(box, "OnMouseDown")
          clear()
          assert.same({ C, 0, 0 }, Look())
        end
      end)

    it("with the list closed, a disabled arrow does nothing and has no cover over it", function()
      local control = New({ value = "apple" })
      assert.is_false(control.back.cover:IsShown())
      control.back:Click()
      control.back.scripts.OnClick(control.back)
      assert.same({}, calls)
    end)

    it("with the list open, only a disabled arrow has its cover, which reports the click", function()
      local control = New({ value = "apple" })
      local back, next = control.back, control.next
      assert.equal(back, back.cover.allPoints)
      assert.is_true(back.cover:GetFrameLevel() > back:GetFrameLevel())
      assert.is_true(back.cover:IsMouseEnabled())
      assert.equal(0, #(back.cover.textures or {}))
      control:Open()
      assert.is_true(back.cover:IsVisible())
      assert.is_false(next.cover:IsShown())
      back.cover:Click()
      next:Click()
      assert.same({ { "onBlockedStep", -1 }, { "onStep", 1, "pear" } }, calls)
      -- The covers follow the value.
      control:SetValue("pear")
      assert.is_false(back.cover:IsShown())
      control:SetValue(3)
      assert.is_true(next.cover:IsShown())
      next.cover:Click()
      assert.same({ "onBlockedStep", 1 }, calls[3])
      control:Close()
      assert.is_false(next.cover:IsShown())
      assert.is_false(back.cover:IsShown())
    end)

    it("the cover can close the list from its own click", function()
      local control
      control = New({ value = "apple", onBlockedStep = function() control:Close() end })
      control:Open()
      control.back.cover:Click()
      assert.is_false(control:IsOpen())
      assert.is_false(control.back.cover:IsShown())
      assert.equal("Apple", Text(control))
    end)

    it("without onBlockedStep there are no covers", function()
      local control = New({ value = "apple", onBlockedStep = false })
      control:Open()
      assert.is_nil(control.back.cover)
      assert.is_nil(control.next.cover)
      control.back:Click()
      assert.same({}, calls)
    end)
  end)

  it("two controls share nothing, even when made from the same tables", function()
    local choices = Fruit()
    local a, b = New({ choices = choices }), New({ choices = choices })
    a:SetValue("apple")
    assert.same({ "Apple", "Pear" }, { Text(a), Text(b) })
    assert.same({ true, true }, { Arrows(b) })

    local renamed = Fruit()
    renamed[2].text = "Other"
    a:SetChoices(renamed)
    assert.equal("Pear", b.list.rows[2].text:GetText())
    assert.equal("Pear", Text(b))

    a:Open()
    assert.is_false(b:IsOpen())
    assert.is_false(b.list:IsShown())
    b:Open()
    a:MoveHighlight(1)
    b:MoveHighlight(1)
    assert.same({ "pear", 3 }, { a:GetHighlighted(), b:GetHighlighted() })
    assert.same({ { 2 }, { 3 } }, { Rows(a, "highlight"), Rows(b, "highlight") })
    a:Close()
    assert.is_true(b:IsOpen())
    assert.is_true(b.list:IsVisible())

    Fire(a.next, "OnEnter")
    Fire(b.next, "OnMouseDown")
    assert.equal(C .. "-hover-2", a.next.bg:GetAtlas())
    assert.equal(C .. "-pressed-2", b.next.bg:GetAtlas())
    b:SetValue("pear")
    assert.equal(C .. "-hover-2", a.next.bg:GetAtlas())
    a:Reset()
    assert.equal(C, a.next.bg:GetAtlas())
    assert.equal(C .. "-pressed-2", b.next.bg:GetAtlas())
    assert.is_true(b:IsOpen())
  end)

  it("Reset forgets hover and press, and keeps the value", function()
    local control = New()
    Fire(control.back, "OnEnter")
    Fire(control.next, "OnMouseDown")
    assert.same({ C .. "-hover-2", C .. "-pressed-2" }, { control.back.bg:GetAtlas(), control.next.bg:GetAtlas() })
    control:Reset()
    for _, arrow in ipairs({ control.back, control.next }) do
      assert.equal(C, arrow.bg:GetAtlas())
      assert.same({ "CENTER", arrow, "CENTER", 0, 0 }, { arrow.icon:GetPoint(1) })
    end
    assert.equal("Pear", Text(control))
  end)

  describe("art", function()
    -- With flat art, the box and arrows and the list must still show their states.
    local function CheckBox(control, flat)
      assert.equal(flat, control.flat)
      if flat then
        assert.is_nil(control.box.bg:GetAtlas())
        assert.same({ "<", ">" }, { control.back.label:GetText(), control.next.label:GetText() })
        control:SetValue("apple")
        assert.same({ 0.4, 1 }, { control.back.label:GetAlpha(), control.next.label:GetAlpha() })
      else
        assert.equal(C, control.box.bg:GetAtlas())
        assert.equal("common-dropdown-icon-next", control.next.icon:GetAtlas())
      end
      control:SetValue("pear")
    end

    local function CheckList(control, flat)
      assert.equal(flat, control.listFlat)
      local list = control.list
      assert.is_true(control:Open())
      control:MoveHighlight(1)
      -- The current value and the highlight are on different rows, each with its own look.
      assert.same({ { 2 }, { 3 } }, { Rows(control, "tick"), Rows(control, "highlight") })
      if flat then
        assert.is_nil(list.bg:GetAtlas())
        assert.equal(1, list.bg.colorTexture[4]) -- what it covers doesn't show through
      else
        assert.equal("common-dropdown-c-bg", list.bg:GetAtlas())
        assert.same({ "TOPLEFT", list, "TOPLEFT", -17, 12 }, { list.bg:GetPoint(1) })
        assert.same({ "BOTTOMRIGHT", list, "BOTTOMRIGHT", 17, -22 }, { list.bg:GetPoint(2) })
      end
      for _, row in ipairs(list.rows) do
        assert.is_true(row.mark:IsShown())
        assert.same({ "TOPLEFT", row.mark, "TOPLEFT", 0, 0 }, { row.tick:GetPoint(1) })
        assert.is_true(row.tick.sublevel > (row.mark.sublevel or 0))
        if flat then
          assert.is_nil(row.mark:GetAtlas())
          assert.is_nil(row.tick:GetAtlas())
          assert.is_not.same(row.mark.colorTexture, row.tick.colorTexture)
          assert.same({ 8, 8 }, { row.tick:GetSize() }) -- a small square; the highlight fills the row
        else
          assert.equal("common-dropdown-tickradial", row.mark:GetAtlas())
          assert.equal("common-dropdown-icon-radialtick-yellow", row.tick:GetAtlas())
          assert.is_true(row.mark.useAtlasSize and row.tick.useAtlasSize)
        end
        assert.equal(row, row.highlight.allPoints)
      end
      control:Close()
    end

    it("uses Blizzard's art and the window's highlight when they're all there", function()
      local control = New()
      CheckBox(control, false)
      CheckList(control, false)
      assert.equal(HIGHLIGHT, control.list.rows[1].highlight:GetAtlas())
      assert.equal("ADD", control.list.rows[1].highlight.blendMode)
    end)

    for _, atlas in ipairs(BOX_ATLASES) do
      it("with " .. atlas .. " missing, only the box and arrows are flat", function()
        Load({ atlas })
        local control = New()
        CheckBox(control, true)
        CheckList(control, false)
      end)
    end

    for _, atlas in ipairs(BOX_STATE_ATLASES) do
      it("with " .. atlas .. " missing, nothing is flat and the box always looks normal", function()
        Load({ atlas })
        local control = New()
        assert.is_false(control.boxStates)
        CheckBox(control, false)
        CheckList(control, false)
        control:Open()
        assert.equal(C, control.box.bg:GetAtlas())
        assert.is_nil(control.box.scripts.OnEnter)
        assert.is_nil(control.box.scripts.OnMouseDown)
        control:Reset()
        control.box:Click()
        assert.same({ { "onBoxClick" } }, calls)
        Fire(control.next, "OnEnter") -- the arrows keep theirs
        assert.equal(C .. "-hover-2", control.next.bg:GetAtlas())
      end)
    end

    for _, atlas in ipairs(LIST_ATLASES) do
      it("with " .. atlas .. " missing, only the list is flat", function()
        Load({ atlas })
        local control = New()
        CheckBox(control, false)
        CheckList(control, true)
        assert.equal(HIGHLIGHT, control.list.rows[1].highlight:GetAtlas())
      end)
    end

    it("without the highlight art, only the highlight is flat", function()
      Load({ HIGHLIGHT })
      local control = New()
      CheckBox(control, false)
      CheckList(control, false)
      assert.is_nil(control.list.rows[1].highlight:GetAtlas())
      assert.same({ 1, 0.82, 0, 0.35 }, control.list.rows[1].highlight.colorTexture)
      local none = ns.ChoiceBox.New(CreateFrame("Frame", nil, window), { choices = Fruit(), value = 3 })
      assert.same({ 1, 0.82, 0, 0.35 }, none.list.rows[1].highlight.colorTexture)
    end)

    it("with C_Texture missing everything is flat and still works", function()
      _G.C_Texture = nil
      local control = New()
      CheckBox(control, true)
      CheckList(control, true)
      for _, script in ipairs({ "OnEnter", "OnMouseDown", "OnMouseUp", "OnLeave", "OnHide" }) do
        Fire(control.next, script)
      end
      control.next:Click()
      assert.same({ { "onStep", 1, 3 } }, calls)
    end)
  end)

  it("the box's states and the list's art, sizes and offsets match the export", function()
    if not wow.HasBlizzardUI() then pending(wow.BLIZZARD_UI_MISSING) end
    local function has(path, needle)
      local file = assert(io.open(wow.BlizzardUIPath() .. "/Blizzard_Menu/" .. path, "r"))
      local text = file:read("*a"):gsub("\r\n", "\n")
      file:close()
      assert.is_truthy(text:find(needle, 1, true), path .. " doesn't have: " .. needle)
    end
    has("MenuTemplates.lua", "function WowStyle2DropdownMixin:GetBackgroundAtlas()\n\tif self:IsEnabled() then\n"
      .. '\t\tif self:IsDownOver() then\n\t\t\treturn "' .. C .. '-pressedhover-1";\n'
      .. '\t\telseif self:IsOver() then\n\t\t\treturn "' .. C .. '-hover-1";\n'
      .. '\t\telseif self:IsDown() then\n\t\t\treturn "' .. C .. '-pressed-1";\n'
      .. '\t\telseif self:IsMenuOpen() then\n\t\t\treturn "' .. C .. '-open";')
    has("MenuTemplates.lua", "local x, y = 2, -1;\n\tself:SetDisplacedRegions(x, y, self.Text);")
    has("MenuTemplates.lua", 'background:SetAtlas("common-dropdown-c-bg");\n'
      .. '\tbackground:SetPoint("TOPLEFT", -17, 12);\n\tbackground:SetPoint("BOTTOMRIGHT", 17, -22);')
    has("MenuTemplates.lua", "left = 3,\n\t\ttop = 6,\n\t\tright = 3,\n\t\tbottom = 7,")
    has("Mainline/MenuVariants.lua", '"common-dropdown-tickradial", "common-dropdown-icon-radialtick-yellow"')
    has("Mainline/MenuVariants.lua", 'leftTexture1:SetPoint("LEFT", -3, 0);')
    has("Mainline/MenuVariants.lua", 'fontString:SetPoint("LEFT", leftTexture1, "RIGHT", 1, 0);\n'
      .. "\tfontString:SetHeight(20);")
    has("MenuTemplates.lua", "leftTexture2:SetDrawLayer(layer, drawLevel + 1);")
    has("DropdownButton.xml", '<KeyValue key="menuRelativePoint" type="string" value="BOTTOMLEFT"/>')
    has("Compositor.lua", 'fontString:SetFontObject("GameFontHighlight");')
    has("Menu.lua", "return menuDescription.padding or 0;")
  end)
end)
