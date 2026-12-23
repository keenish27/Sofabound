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
local LIST, BAND = "common-dropdown-c-bg", "common-dropdown-customize-mouseover"
local OUTLINE = "gamepad-menuproxy-focus-prototype"
local POINTER, POINTER_GOLD = "gamepad-largecursor-white", "gamepad-largecursor"
local LIST_ATLASES = { LIST, BAND, OUTLINE, POINTER, POINTER_GOLD }
local COLOR_CVAR, OPACITY_CVAR = "GamepadFocusStateColor", "GamepadFocusStateOpacity"
-- The text colors used when Blizzard's are missing. The stubs' NORMAL_FONT_COLOR is the same gold.
local GOLD, WHITE, GRAY = { 1, 0.82, 0 }, { 1, 1, 1 }, { 0.9, 0.9, 0.9 }
-- The pointer's tint. Made up for these tests: the real value isn't in the export.
local TINT = { 0.2, 0.4, 0.6 }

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

  it("a row's text is the current value's, even when highlighted, then highlighted, then other", function()
    assert.equal("current", B.TextLook(true, false))
    assert.equal("current", B.TextLook(true, true))
    assert.equal("highlighted", B.TextLook(false, true))
    assert.equal("other", B.TextLook(false, false))
  end)

  it("the outline is gold, black or blue, and gold for anything else", function()
    assert.same({ 1, 0.9, 0.4 }, { B.OutlineColor(1) })
    assert.same({ 0, 0, 0 }, { B.OutlineColor(2) })
    assert.same({ 0.3, 0.5, 1 }, { B.OutlineColor(3) })
    for _, bad in ipairs({ 0, 4, -1, 1.5, 0 / 0, math.huge, "2", false, {} }) do
      assert.same({ 1, 0.9, 0.4 }, { B.OutlineColor(bad) }, tostring(bad))
    end
    assert.same({ 1, 0.9, 0.4 }, { B.OutlineColor(nil) })
  end)

end)

describe("ChoiceBox widget", function()
  local ns, window, calls

  -- opts.missing: atlases this client doesn't have.
  local function Load(missing)
    ns = wow.LoadAndInit()
    local gone = {}
    for _, atlas in ipairs(missing or {}) do gone[atlas] = true end
    for _, list in ipairs({ BOX_ATLASES, BOX_STATE_ATLASES, LIST_ATLASES }) do
      for _, atlas in ipairs(list) do wow.knownAtlases[atlas] = (not gone[atlas]) or nil end
    end
    _G.GAMEPAD_SMARTNAV_CURSOR_COLOR = { GetRGB = function() return unpack(TINT) end }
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
      onStep = Callback("onStep"), onChoose = Callback("onChoose"),
      onBoxClick = Callback("onBoxClick"), onBlockedStep = Callback("onBlockedStep"),
      showFocus = opts.showFocus,
    }), area
  end

  local function Text(control) return control.box.text:GetText() end
  local function Fire(frame, script) frame.scripts[script](frame) end
  local function Arrows(control) return control.back:IsEnabled(), control.next:IsEnabled() end
  local function TextColor(row)
    local r, g, b = row.text:GetTextColor()
    return { r, g, b }
  end
  -- The rows with gold text ("current") or the band ("highlight").
  local function Rows(control, look)
    local out = {}
    for i, row in ipairs(control.list.rows) do
      local is = row.band:IsShown()
      if look == "current" then
        local color = TextColor(row)
        is = color[1] == GOLD[1] and color[2] == GOLD[2] and color[3] == GOLD[3]
      end
      if is then out[#out + 1] = i end
    end
    return out
  end
  -- Checks the pointer is moving and points at row `index`, or with nil, that it's hidden and still.
  local function CheckPointer(control, index)
    local pointer = control.list.pointer
    assert.equal(index ~= nil, pointer:IsVisible())
    assert.equal(index ~= nil, pointer:IsShown())
    assert.equal(index ~= nil, pointer.move:IsPlaying())
    if index then
      assert.equal(1, pointer:GetNumPoints())
      assert.same({ "LEFT", control.list.rows[index], "LEFT", -22, 0 }, { pointer:GetPoint(1) })
    end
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
    -- The area, box, two arrows, two covers, list, three rows, outline and pointer.
    assert.equal(12, made - before)
    local allowed = { OnClick = true, OnEnter = true, OnLeave = true, OnMouseDown = true, OnMouseUp = true,
      OnHide = true }
    local pointer = control.list.pointer
    assert.is_function(pointer.scripts.OnShow)
    assert.is_function(pointer.scripts.OnHide)
    for i = before + 1, made do
      local frame = wow.frames[i]
      assert.is_nil(frame:GetName())
      assert.is_false(frame:IsProtected())
      assert.is_nil(frame.template)
      assert.is_nil(frame.templates)
      assert.same({}, frame.events)
      assert.same({}, frame.attributes)
      assert.is_nil(frame.dragButtons)
      for script in pairs(frame.scripts) do
        local ok = allowed[script]
        if frame == pointer then ok = script == "OnShow" or script == "OnHide" end
        assert.is_true(ok, script)
      end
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

    it("an unknown value shows no text, can't step and is no row's current value", function()
      local control = New({ value = "fig" })
      assert.equal("", Text(control))
      assert.same({ false, false }, { Arrows(control) })
      assert.same({}, Rows(control, "current"))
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
      assert.same({ 2 }, Rows(control, "current"))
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
    it("starts hidden and only Open opens it, with the current value gold and highlighted", function()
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
      assert.same({ 3 }, Rows(control, "current"))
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
      assert.same({ 2 }, Rows(control, "current"))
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

    it("a new value moves the gold text, not the highlight", function()
      local control = New()
      control:Open()
      control:SetValue("apple")
      assert.same({ 1 }, Rows(control, "current"))
      assert.same({ 2 }, Rows(control, "highlight"))
      CheckPointer(control, 2)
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

    it("keeps each text on one line, 14 from the row's left, to its right edge and as tall as it", function()
      for _, missing in ipairs({ {}, LIST_ATLASES }) do
        Load(missing)
        for _, row in ipairs(New().list.rows) do
          assert.equal("GameFontNormal", row.text.template)
          assert.equal(2, row.text:GetNumPoints())
          assert.same({ "TOPLEFT", row, "TOPLEFT", 14, 0 }, { row.text:GetPoint(1) })
          assert.same({ "BOTTOMRIGHT", row, "BOTTOMRIGHT", 0, 0 }, { row.text:GetPoint(2) })
          assert.equal(1, row.text:GetMaxLines())
          assert.equal("LEFT", row.text:GetJustifyH())
        end
      end
    end)
  end)

  it("stays closed, with no cover, if drawing the open list raises, and reports the error", function()
    local control = New({ value = "apple" })
    local row, pointer = control.list.rows[2], control.list.pointer
    for _, broken in ipairs({ { row.text, "SetTextColor" }, { row.band, "SetShown" }, { pointer, "SetPoint" } }) do
      local region, method = broken[1], broken[2]
      region[method] = function() error("can't draw it") end
      local ok, message = pcall(control.Open, control)
      assert.is_false(ok)
      assert.is_truthy(tostring(message):find("can't draw it", 1, true), method)
      assert.is_false(control:IsOpen(), method)
      assert.is_false(control.list:IsShown(), method)
      assert.is_nil(control:GetHighlighted(), method)
      assert.is_false(control.back.cover:IsShown(), method)
      assert.is_false(pointer:IsVisible(), method)
      assert.is_false(pointer.move:IsPlaying(), method)
      region[method] = nil
      assert.is_true(control:Open())
      CheckPointer(control, 1)
      control:Close()
      CheckPointer(control, nil)
    end
  end)

  describe("the list's text colors", function()
    local function Colors(control)
      local out = {}
      for i, row in ipairs(control.list.rows) do out[i] = TextColor(row) end
      return out
    end

    it("are read on every draw, and the current value keeps its color while highlighted", function()
      local function Color(...)
        local rgb = { ... }
        return { GetRGB = function() return unpack(rgb) end }
      end
      local control = New()
      control:Open()
      assert.same({ GRAY, GOLD, GRAY }, Colors(control)) -- the current value is highlighted
      control:MoveHighlight(1)
      assert.same({ GRAY, GOLD, WHITE }, Colors(control))
      _G.NORMAL_FONT_COLOR = Color(0.1, 0.2, 0.3)
      _G.HIGHLIGHT_FONT_COLOR = Color(0.4, 0.5, 0.6)
      _G.VERY_LIGHT_GRAY_COLOR = Color(0.7, 0.8, 0.9)
      control:SetValue("pear")
      assert.same({ { 0.7, 0.8, 0.9 }, { 0.1, 0.2, 0.3 }, { 0.4, 0.5, 0.6 } }, Colors(control))
      control:MoveHighlight(-1)
      assert.same({ { 0.7, 0.8, 0.9 }, { 0.1, 0.2, 0.3 }, { 0.7, 0.8, 0.9 } }, Colors(control))
    end)

    it("fall back for a color that's missing, invalid or secret, without using a secret", function()
      -- Comparing or reading this raises, as it would for a secret.
      local secret = setmetatable({}, {
        __lt = function() error("used a secret") end, __le = function() error("used a secret") end,
        __index = function() error("used a secret") end,
      })
      _G.issecretvalue = function(value) return rawequal(value, secret) or value == 0.123 end
      local bad = { false, 5, "red", {}, { GetRGB = true }, secret,
        { GetRGB = function() error("no color") end },
        { GetRGB = function() end },
        { GetRGB = function() return 1, "1", 1 end },
        { GetRGB = function() return 0 / 0, 1, 1 end },
        { GetRGB = function() return 1, 2, 1 end },
        { GetRGB = function() return 1, 1, -1 end },
        { GetRGB = function() return 1, secret, 1 end },
        { GetRGB = function() return 1, 1, 0.123 end }, -- a number, so only the secret check stops it
      }
      for i = 0, #bad do
        local color = bad[i] or nil
        _G.NORMAL_FONT_COLOR, _G.HIGHLIGHT_FONT_COLOR, _G.VERY_LIGHT_GRAY_COLOR = color, color, color
        local control = New()
        control:Open()
        control:MoveHighlight(1)
        assert.same({ GRAY, GOLD, WHITE }, Colors(control), i)
      end
    end)
  end)

  describe("the pointer", function()
    local function CheckMove(pointer)
      assert.equal(pointer, pointer.move:GetParent())
      assert.equal("REPEAT", pointer.move:GetLooping())
      local steps = { pointer.move:GetAnimations() }
      assert.equal(2, #steps)
      for i, x in ipairs({ 4, -4 }) do
        assert.equal("Translation", steps[i]:GetObjectType())
        assert.equal(i, steps[i]:GetOrder())
        assert.equal(1, steps[i]:GetDuration())
        assert.equal("IN_OUT", steps[i]:GetSmoothing())
        assert.same({ x, 0 }, { steps[i]:GetOffset() })
      end
    end

    it("starts hidden and still, attached by the edge the caller asks for, with the mouse off", function()
      for _, missing in ipairs({ {}, { POINTER, POINTER_GOLD } }) do
        Load(missing)
        for _, edge in ipairs({ "LEFT", "RIGHT" }) do
          local pointer = ns.ChoiceBox.NewPointer(window, edge)
          assert.equal(window, pointer:GetParent())
          assert.equal("Frame", pointer.frameType)
          assert.is_nil(pointer:GetName())
          assert.is_false(pointer:IsMouseEnabled())
          assert.is_false(pointer:IsShown())
          assert.is_false(pointer.move:IsPlaying())
          assert.equal(1, pointer.art:GetNumPoints())
          assert.same({ edge, pointer, edge, 0, 0 }, { pointer.art:GetPoint(1) })
          CheckMove(pointer)
        end
      end
    end)

    it("is tinted white art, else plain gold art, else gold text, and each one moves", function()
      local function Art()
        local pointer = ns.ChoiceBox.NewPointer(window, "LEFT")
        CheckMove(pointer)
        return pointer.art
      end
      local function CheckGold(label)
        local art = Art()
        assert.equal(POINTER_GOLD, art:GetAtlas(), label)
        assert.same({ 1, 1, 1, 1 }, { art:GetVertexColor() }, label)
        assert.is_true(art.useAtlasSize, label)
        assert.equal(0.8, art:GetScale(), label)
      end
      local function CheckText()
        local art = Art()
        assert.equal("FontString", art:GetObjectType())
        assert.equal(">", art:GetText())
        assert.same(GOLD, { art:GetTextColor() })
      end
      local art = Art()
      assert.equal(POINTER, art:GetAtlas())
      assert.same({ 0.2, 0.4, 0.6, 1 }, { art:GetVertexColor() })
      assert.is_true(art.useAtlasSize) -- its own size, never the flyout's 21 x 35
      assert.is_nil(art:GetWidth())
      assert.equal(0.8, art:GetScale())
      Load({ POINTER })
      CheckGold("no white art")
      Load()
      for i, bad in ipairs({ false, 5, {}, { GetRGB = function() return 1, 1 end },
        { GetRGB = function() error("no color") end } }) do
        _G.GAMEPAD_SMARTNAV_CURSOR_COLOR = bad or nil
        CheckGold(i)
      end
      local color = { GetRGB = function() return 1, 0.5, 1 end }
      _G.GAMEPAD_SMARTNAV_CURSOR_COLOR = color
      for _, secret in ipairs({ color, 0.5 }) do
        _G.issecretvalue = function(value) return value == secret end
        CheckGold("secret")
      end
      Load({ POINTER_GOLD })
      assert.equal(POINTER, Art():GetAtlas())
      _G.GAMEPAD_SMARTNAV_CURSOR_COLOR = nil
      CheckText() -- white art with no color to tint it isn't used
      Load({ POINTER, POINTER_GOLD })
      CheckText()
    end)

    it("only moves while it's visible, and showing it again doesn't restart the movement", function()
      local Show = ns.ChoiceBox.ShowPointer
      local area = CreateFrame("Frame", nil, window)
      local pointer = ns.ChoiceBox.NewPointer(area, "RIGHT")
      local plays = 0
      pointer.move:SetScript("OnPlay", function() plays = plays + 1 end)
      Show(pointer, true)
      Show(pointer, true)
      assert.is_true(pointer.move:IsPlaying())
      assert.equal(1, plays)
      wow.AdvanceTime(60)
      assert.is_true(pointer.move:IsPlaying())
      for _, frame in ipairs({ area, window, UIParent }) do
        frame:Hide()
        assert.is_false(pointer.move:IsPlaying())
        Show(pointer, true) -- still in a hidden parent
        assert.is_false(pointer.move:IsPlaying())
        frame:Show()
        assert.is_true(pointer.move:IsPlaying())
      end
      Show(pointer, false)
      assert.is_false(pointer:IsShown())
      assert.is_false(pointer.move:IsPlaying())
    end)

    it("starts and stops with ShowPointer even if the client runs neither script", function()
      local Show = ns.ChoiceBox.ShowPointer
      local area = CreateFrame("Frame", nil, window)
      local pointer = ns.ChoiceBox.NewPointer(area, "LEFT")
      pointer.scripts.OnShow, pointer.scripts.OnHide = nil, nil
      Show(pointer, true)
      assert.is_true(pointer.move:IsPlaying())
      Show(pointer, false)
      assert.is_false(pointer.move:IsPlaying())
      Show(pointer, true)
      area:Hide()
      Show(pointer, true)
      assert.is_false(pointer.move:IsPlaying())
    end)

    it("in the list, follows the highlight above the rows and outline", function()
      local control = New()
      local list = control.list
      CheckPointer(control, nil)
      control:Open()
      CheckPointer(control, 2)
      control:MoveHighlight(1)
      CheckPointer(control, 3)
      control:MoveHighlight(1) -- no wrap
      CheckPointer(control, 3)
      control:MoveHighlight(-1)
      control:MoveHighlight(-1)
      CheckPointer(control, 1)
      control:SetChoices({ { value = "pear", text = "Pear" }, { value = 3, text = "Plum" },
        { value = "apple", text = "Apple" } })
      CheckPointer(control, 3) -- still on "apple"
      assert.equal("LEFT", (list.pointer.art:GetPoint(1)))
      assert.equal(list, list.pointer:GetParent())
      assert.equal(list, list.outline:GetParent())
      for _, row in ipairs(list.rows) do assert.is_true(list.outline:GetFrameLevel() > row:GetFrameLevel()) end
      assert.is_true(list.pointer:GetFrameLevel() > list.outline:GetFrameLevel())
      for _, art in ipairs({ list.outline, list.pointer }) do assert.is_false(art:IsMouseEnabled()) end
      assert.same({}, list.outline.scripts)
    end)

    it("stops and hides however the list closes, and starts again when it reopens", function()
      local control, area
      local CLOSES = {
        Close = function() control:Close() end,
        Reset = function() control:Reset() end,
        ["a hidden control"] = function() area:Hide() end,
        ["a hidden window"] = function() window:Hide() end,
        ["a hidden UI"] = function() UIParent:Hide() end,
      }
      for label, Close in pairs(CLOSES) do
        Load()
        control, area = New()
        for _ = 1, 2 do
          control:Open()
          control:MoveHighlight(1)
          CheckPointer(control, 3)
          Close()
          assert.is_false(control:IsOpen(), label)
          CheckPointer(control, nil)
          assert.same({}, Rows(control, "highlight"), label)
          for _, frame in ipairs({ area, window, UIParent }) do frame:Show() end
          CheckPointer(control, nil)
          control:Open()
          CheckPointer(control, 2)
          control:Close()
        end
      end
    end)

    it("stops with Close and Reset even if the client runs no OnHide", function()
      for _, how in ipairs({ "Close", "Reset" }) do
        for _, hideFirst in ipairs({ false, true }) do
          local control, area = New()
          control.list.scripts.OnHide, control.list.pointer.scripts.OnHide = nil, nil
          control:Open()
          CheckPointer(control, 2)
          if hideFirst then area:Hide() end
          control[how](control)
          area:Show()
          CheckPointer(control, nil)
          control:Open()
          CheckPointer(control, 2)
        end
      end
    end)
  end)

  -- 024 F1: the outline follows the color setting but is always solid, whatever the opacity setting.
  describe("the outline's color, always solid", function()
    local reads

    local function Look(control)
      local outline = control.list.outline
      local r, g, b = outline.art:GetVertexColor()
      return { r, g, b, outline:GetAlpha() }
    end

    -- GetCVar returns these values, and records each read. The opacity is offered so that reading it
    -- would show, both in `reads` and in the outline's alpha.
    local function Fake(color, opacity)
      _G.GetCVar = function(name)
        reads[#reads + 1] = name
        if name == COLOR_CVAR then return color end
        if name == OPACITY_CVAR then return opacity end
        error("read another CVar: " .. tostring(name))
      end
    end

    -- Opacity settings that must all leave the outline solid: the user's 0.5, the extremes, bad
    -- values and unset.
    local OPACITIES = { "0.5", "0", "0.0", "1", "abc", "2", "-0.1", "", "nan", "inf", 0.5, 0, true, false }

    before_each(function() reads = {} end)

    it("reads only the color, each time the list opens and only then", function()
      Fake("3", "0.5")
      local control = New()
      assert.same({}, reads)
      local function CheckRead()
        assert.same({ COLOR_CVAR }, reads) -- never the opacity
        reads = {}
      end
      control:Open()
      CheckRead()
      assert.same({ 0.3, 0.5, 1, 1 }, Look(control))
      Fake("2", "0")
      control:Open() -- open already
      control:MoveHighlight(1)
      control:SetValue("apple")
      control:SetChoices(Fruit())
      control:Close()
      control:Reset()
      assert.same({}, reads)
      assert.same({ 0.3, 0.5, 1, 1 }, Look(control))
      control.list.outline:SetAlpha(0.2) -- opening makes it solid again
      control:Open()
      CheckRead()
      assert.same({ 0, 0, 0, 1 }, Look(control))
      control:Close()
      window:Hide()
      assert.is_false(control:Open())
      assert.same({}, reads)
    end)

    it("FocusColor reads the player's color at each call, gold when it can't", function()
      local B = wow.LoadAddon().ChoiceBox
      for value, color in pairs({ ["1"] = { 1, 0.9, 0.4 }, ["2"] = { 0, 0, 0 }, ["3"] = { 0.3, 0.5, 1 },
        x = { 1, 0.9, 0.4 } }) do
        Fake(value, "0.5")
        assert.same(color, { B.FocusColor() }, value)
      end
      assert.same({ COLOR_CVAR, COLOR_CVAR, COLOR_CVAR, COLOR_CVAR }, reads)
      Fake("3")
      _G.issecretvalue = function(value) return value == "3" end
      assert.same({ 1, 0.9, 0.4 }, { B.FocusColor() })
      _G.GetCVar = nil
      assert.same({ 1, 0.9, 0.4 }, { B.FocusColor() })
    end)

    it("uses the stored color or its default, and stays solid whatever the stored opacity", function()
      wow.cvarDefaults[COLOR_CVAR], wow.cvarDefaults[OPACITY_CVAR] = "1", "0.8"
      local control = New()
      control:Open()
      assert.same({ 1, 0.9, 0.4, 1 }, Look(control))
      control:Close()
      wow.cvars[COLOR_CVAR], wow.cvars[OPACITY_CVAR] = "2", "0"
      control:Open()
      assert.same({ 0, 0, 0, 1 }, Look(control))
    end)

    it("is gold when the color is missing or invalid, and solid for any opacity", function()
      local control = New()
      local function Check(expected, label)
        assert.is_true(control:Open())
        assert.same(expected, Look(control), label)
        control:Close()
      end
      for _, good in ipairs({ { "1", { 1, 0.9, 0.4 } }, { "2", { 0, 0, 0 } }, { "3", { 0.3, 0.5, 1 } } }) do
        Fake(good[1], "0.5")
        local r, g, b = unpack(good[2])
        Check({ r, g, b, 1 }, good[1])
      end
      for _, bad in ipairs({ "", "gold", "0", "4", "1.5", "nan", "inf", 2, true }) do
        Fake(bad, "0.5")
        Check({ 1, 0.9, 0.4, 1 }, tostring(bad))
      end
      for _, opacity in ipairs(OPACITIES) do
        Fake("3", opacity)
        Check({ 0.3, 0.5, 1, 1 }, tostring(opacity))
      end
      Fake("3", nil)
      Check({ 0.3, 0.5, 1, 1 }, "opacity unset")
      Fake(nil, nil)
      Check({ 1, 0.9, 0.4, 1 }, "unknown")
      for _, name in ipairs(reads) do assert.equal(COLOR_CVAR, name) end
      _G.GetCVar = function() error("no setting") end
      Check({ 1, 0.9, 0.4, 1 }, "error")
      for _, bad in ipairs({ false, 5 }) do
        _G.GetCVar = bad
        Check({ 1, 0.9, 0.4, 1 }, "no GetCVar")
      end
    end)

    it("the flat edges follow the color and are solid for any opacity", function()
      Load({ OUTLINE })
      local control = New()
      local outline = control.list.outline
      assert.is_nil(outline.art)
      local function Check(rgb, label)
        assert.is_true(control:Open())
        assert.equal(1, outline:GetAlpha(), label)
        for _, edge in ipairs(outline.edges) do
          local alpha = edge:GetAlpha()
          assert.is_true(alpha == nil or alpha == 1, label) -- never dimmed on its own
          assert.same({ rgb[1], rgb[2], rgb[3], 1 }, edge.colorTexture, label)
        end
        control:Close()
      end
      for _, opacity in ipairs(OPACITIES) do
        Fake("2", opacity)
        Check({ 0, 0, 0 }, tostring(opacity))
      end
      Fake("3", nil)
      Check({ 0.3, 0.5, 1 }, "opacity unset")
      Fake("9", "0.5")
      Check({ 1, 0.9, 0.4 }, "unknown color")
      outline:SetAlpha(0.2) -- opening makes it solid again
      Fake("1", "0.5")
      Check({ 1, 0.9, 0.4 }, "after being dimmed")
      for _, name in ipairs(reads) do assert.equal(COLOR_CVAR, name) end
    end)

    it("ignores a secret color without using it, and stays solid", function()
      local control = New()
      local secrets = { ["3"] = true, ["0.5"] = true } -- valid values, so only the secret check stops them
      _G.issecretvalue = function(value) return secrets[value] == true end
      Fake("3", "0.5")
      assert.is_true(control:Open())
      assert.same({ 1, 0.9, 0.4, 1 }, Look(control))
      control:Close()
      _G.issecretvalue = nil
      assert.is_true(control:Open())
      assert.same({ 0.3, 0.5, 1, 1 }, Look(control))
    end)

    it("stay closed if coloring the outline raises, and the list opens once it can be colored", function()
      for _, missing in ipairs({ {}, { OUTLINE } }) do
        Load(missing)
        local control = New({ value = "apple" })
        local outline = control.list.outline
        local part = outline.art or outline.edges[4]
        for _, broken in ipairs({ { outline, "SetAlpha" },
          { part, outline.art and "SetVertexColor" or "SetColorTexture" } }) do
          local frame, method = broken[1], broken[2]
          frame[method] = function() error("can't color it") end
          local ok = pcall(control.Open, control)
          assert.is_false(ok)
          assert.is_false(control:IsOpen())
          assert.is_false(control.list:IsShown())
          assert.is_nil(control:GetHighlighted())
          assert.is_false(control.back.cover:IsShown())
          CheckPointer(control, nil)
          frame[method] = nil
        end
        assert.is_true(control:Open())
        CheckPointer(control, 1)
      end
    end)
  end)

  describe("the gray band", function()
    it("is the art at 0.15, else white at 0.15, filling its parent, hidden and in the layer asked for", function()
      for _, missing in ipairs({ false, true }) do
        Load(missing and { BAND } or nil)
        local parent = CreateFrame("Frame", nil, window)
        local band = ns.ChoiceBox.NewBand(parent, "BORDER", 2)
        assert.equal("Texture", band:GetObjectType())
        assert.equal(parent, band:GetParent())
        assert.equal(parent, band.allPoints)
        assert.same({ "BORDER", 2 }, { band.layer, band.sublevel })
        assert.is_nil(band.blendMode)
        assert.is_false(band:IsShown())
        assert.equal(0.15, band:GetAlpha())
        if missing then
          assert.is_nil(band:GetAtlas())
          assert.same({ 1, 1, 1, 1 }, band.colorTexture) -- not 0.15 twice
        else
          assert.equal(BAND, band:GetAtlas())
          assert.is_nil(band.colorTexture)
        end
      end
    end)
  end)

  describe("the controller look and hover (spec 024)", function()
    local focus, asked

    local function NewWith(opts)
      focus, asked = false, 0
      opts = opts or {}
      opts.showFocus = function()
        asked = asked + 1
        return focus
      end
      return New(opts)
    end

    local function Enter(control, i) Fire(control.list.rows[i], "OnEnter") end
    local function Leave(control, i) Fire(control.list.rows[i], "OnLeave") end

    -- Checks the bands, the text colors and the rest of the open list's looks. `banded` is the row
    -- with the band, or nil.
    local function CheckLook(control, controller, banded, current, label)
      local list = control.list
      assert.is_true(list:IsVisible(), label)
      assert.same({ banded }, Rows(control, "highlight"), label)
      for i, row in ipairs(list.rows) do
        local color = i == current and GOLD or i == banded and WHITE or GRAY
        assert.same(color, TextColor(row), label)
        assert.equal(controller, row.hover:IsShown(), label)
      end
      assert.equal(controller, list.outline:IsVisible(), label)
      for _, part in ipairs(list.outline.edges or { list.outline.art }) do
        assert.equal(controller, part:IsVisible(), label)
      end
      CheckPointer(control, controller and banded or nil)
    end
    local function CheckMouse(control, hovered, current, label)
      CheckLook(control, false, hovered, current or 2, label)
    end

    -- Nothing is left of the open list's looks, whatever its parents show.
    local function CheckClean(control, label)
      local list = control.list
      assert.is_false(control:IsOpen(), label)
      assert.is_false(list:IsShown(), label)
      assert.same({}, Rows(control, "highlight"), label)
      for i, row in ipairs(list.rows) do
        assert.same(control.choices[i].value == control.value and GOLD or GRAY, TextColor(row), label)
        assert.is_false(row.hover:IsShown(), label)
      end
      assert.is_false(list.outline:IsShown(), label)
      assert.is_false(control.back.cover:IsShown(), label)
      assert.is_false(control.next.cover:IsShown(), label)
      CheckPointer(control, nil)
    end

    it("with the controller look or no option, hovering changes nothing", function()
      for _, with in ipairs({ false, true }) do
        local control = with and NewWith() or New()
        focus = true
        control:Open()
        CheckLook(control, true, 2, 2)
        local plays = 0
        control.list.pointer.move:SetScript("OnPlay", function() plays = plays + 1 end)
        for i = 1, 3 do
          Enter(control, i)
          CheckLook(control, true, 2, 2, i)
          control:MoveHighlight(1)
          CheckLook(control, true, 3, 2, i)
          Leave(control, i)
          CheckLook(control, true, 3, 2, i)
          control:MoveHighlight(-1)
        end
        for _, row in ipairs(control.list.rows) do
          assert.equal("HIGHLIGHT", row.hover.layer)
          assert.same({ 1, 1, 1, 0.08 }, row.hover.colorTexture)
        end
        assert.equal(0, plays)
      end
    end)

    local MISSING = { none = {}, all = LIST_ATLASES }
    for _, atlas in ipairs(LIST_ATLASES) do MISSING[atlas] = { atlas } end
    for label, missing in pairs(MISSING) do
      it("without it, only the hovered row has a look. Missing art: " .. label, function()
        Load(missing)
        local plain = New() -- always the controller look
        local control = NewWith()
        plain:Open()
        control:Open()
        CheckMouse(control, nil)
        for i = 1, 3 do
          Enter(control, i)
          CheckMouse(control, i, 2, i)
          assert.equal(0.15, control.list.rows[i].band:GetAlpha())
          Leave(control, i)
          CheckMouse(control, nil, 2, i)
        end
        local a, b = control.list.bg, plain.list.bg
        assert.is_true(a:IsVisible())
        assert.same({ b:GetAtlas(), b.colorTexture, b:GetAlpha() }, { a:GetAtlas(), a.colorTexture, a:GetAlpha() })
        assert.equal(b:GetNumPoints(), a:GetNumPoints())
        for i = 1, a:GetNumPoints() do
          local point, relative, relativePoint, x, y = a:GetPoint(i)
          local point2, _, relativePoint2, x2, y2 = b:GetPoint(i)
          assert.equal(control.list, relative)
          assert.same({ point2, relativePoint2, x2, y2 }, { point, relativePoint, x, y })
        end
        assert.equal(b.allPoints and control.list, a.allPoints)
      end)
    end

    it("the hovered text color falls back to white, and the current value's to gold", function()
      local control = NewWith()
      control:Open()
      _G.HIGHLIGHT_FONT_COLOR = { GetRGB = function() return 0.4, 0.5, 0.6 end }
      Enter(control, 1)
      assert.same({ 0.4, 0.5, 0.6 }, TextColor(control.list.rows[1]))
      for _, bad in ipairs({ false, { GetRGB = function() error("no color") end } }) do
        _G.HIGHLIGHT_FONT_COLOR, _G.NORMAL_FONT_COLOR = bad, bad
        Enter(control, 1)
        CheckMouse(control, 1)
        Enter(control, 2)
        CheckMouse(control, 2)
      end
    end)

    it("moving between rows gives only the new one a look, with OnEnter and OnLeave in either order", function()
      local control = NewWith()
      control:Open()
      for from = 1, 3 do
        for to = 1, 3 do
          if from ~= to then
            Enter(control, from)
            Leave(control, from)
            CheckMouse(control, nil)
            Enter(control, to)
            CheckMouse(control, to)
            Enter(control, from)
            CheckMouse(control, from)
            Enter(control, to)
            CheckMouse(control, to)
            Leave(control, from) -- late
            CheckMouse(control, to)
            Leave(control, to)
            CheckMouse(control, nil)
          end
        end
      end
    end)

    it("asks on every redraw of the open list, and follows the answer", function()
      local control = NewWith()
      assert.equal(0, asked) -- a closed list has no look to ask about
      focus = true
      control:Open()
      assert.equal(1, asked)
      CheckLook(control, true, 2, 2)
      for _, Redraw in ipairs({
        function() control:SetValue("pear") end,
        function() control:SetChoices(Fruit()) end,
        function() Enter(control, 1) end,
      }) do
        for _, answer in ipairs({ false, true }) do
          focus = answer
          local before = asked
          Redraw()
          assert.equal(before + 1, asked)
          if answer then
            CheckLook(control, true, 2, 2)
          else
            CheckMouse(control, control.hovered)
          end
        end
      end
      focus = false
      local before = asked
      control:MoveHighlight(1)
      assert.equal(before + 1, asked)
      CheckMouse(control, 1)
      Leave(control, 1)
      assert.equal(before + 2, asked)
      CheckMouse(control, nil)
      focus = nil -- counts as no
      control:SetValue("pear")
      CheckMouse(control, nil)
      focus = true
      control:SetValue("pear")
      CheckLook(control, true, 3, 2) -- the highlight was kept
    end)

    it("an error in showFocus while opening leaves it closed and clean, and is reported", function()
      local control, broken
      control = New({ value = "apple", showFocus = function()
        if broken then error("no look") end
        return false
      end })
      for _ = 1, 2 do
        broken = true
        local ok, message = pcall(control.Open, control)
        assert.is_false(ok)
        assert.is_truthy(tostring(message):find("no look", 1, true))
        assert.is_nil(control:GetHighlighted())
        CheckClean(control)
        Enter(control, 1) -- closed, so this is ignored
        control:SetValue("apple")
        CheckClean(control)
        broken = false
        assert.is_true(control:Open())
        CheckMouse(control, nil, 1)
        Enter(control, 3)
        broken = true -- and it can still close
        control:Close()
        CheckClean(control)
        broken = false
        control:Open()
        Enter(control, 3)
        broken = true
        control:Reset()
        CheckClean(control)
      end
    end)

    it("an error while opening leaves no hover", function()
      local control = NewWith()
      for _, broken in ipairs({ { control.box, "GetRect" }, { control.list.outline, "SetAlpha" },
        { control.list.rows[1].text, "SetText" } }) do
        local region, method = broken[1], broken[2]
        region[method] = function() error("can't") end
        -- The client wouldn't run this now. If anything did, it mustn't last.
        control.hovered = 3
        assert.is_false((pcall(control.Open, control)))
        assert.is_false(control.list:IsShown())
        region[method] = nil
        assert.is_true(control:Open())
        CheckMouse(control, nil)
        control:Close()
        CheckClean(control, method)
      end
    end)

    it("the highlight, its keys and GetHighlighted work the same, and hovering doesn't move it", function()
      local control = NewWith()
      control:Open()
      assert.equal("pear", control:GetHighlighted())
      Enter(control, 1)
      assert.equal("pear", control:GetHighlighted())
      assert.is_true(control:MoveHighlight(1))
      assert.equal(3, control:GetHighlighted())
      assert.is_false(control:MoveHighlight(1))
      CheckMouse(control, 1)
      Leave(control, 1)
      CheckMouse(control, nil)
      assert.equal(3, control:GetHighlighted())
      assert.same({}, calls)
      assert.equal("pear", control.value)
    end)

    it("clicking a hovered row chooses it once, and can close the list", function()
      for _, answer in ipairs({ false, true }) do
        local control
        control = NewWith({ onChoose = function(value)
          calls[#calls + 1] = value
          control:Close()
        end })
        focus, calls = answer, {}
        control:Open()
        control:MoveHighlight(-1)
        Enter(control, 3)
        control.list.rows[3]:Click()
        assert.same({ 3 }, calls)
        CheckClean(control)
        Leave(control, 3)
        control.list.rows[3]:Click()
        assert.same({ 3 }, calls)
        CheckClean(control)
      end
    end)

    it("hovering changes no box, arrow, cover or layout, and calls nothing", function()
      local control = NewWith({ value = "apple" })
      control:Open()
      local frames = { control.box, control.back, control.next, control.back.cover, control.next.cover,
        control.list, control.list.outline }
      for _, row in ipairs(control.list.rows) do frames[#frames + 1] = row end
      local function Snap()
        local out = { control.box.bg:GetAtlas(), control.back.bg:GetAtlas(), control.next.bg:GetAtlas() }
        for _, frame in ipairs(frames) do
          local _, _, _, x, y = frame:GetPoint(1)
          local enabled = frame.frameType ~= "Button" or frame:IsEnabled()
          out[#out + 1] = { frame:IsShown(), frame:IsMouseEnabled(), enabled,
            frame:GetFrameLevel(), x or false, y or false, { frame:GetSize() } }
        end
        return out
      end
      for _, answer in ipairs({ false, true }) do
        focus = answer
        control:SetValue("apple")
        local before = Snap()
        for i = 1, 3 do
          Enter(control, i)
          assert.same(before, Snap())
          Leave(control, i)
          assert.same(before, Snap())
        end
      end
      assert.same({}, calls)
      assert.same({}, wow.sounds)
    end)

    it("a redraw keeps the hover on its row", function()
      local control = NewWith()
      control:Open()
      Enter(control, 1)
      control:SetValue(3)
      CheckMouse(control, 1, 3)
      control:SetValue("apple")
      CheckMouse(control, 1, 1) -- gold
      control:SetChoices({ { value = "pear", text = "Pear" }, { value = 3, text = "Plum" },
        { value = "apple", text = "Apple" } })
      CheckMouse(control, 1, 3)
      assert.is_true(control:Open()) -- open already
      CheckMouse(control, 1, 3)
      Leave(control, 1)
      CheckMouse(control, nil, 3)
    end)

    it("OnEnter counts while the list is being shown, and is ignored while it's closed", function()
      for _, answer in ipairs({ false, true }) do
        local control = NewWith()
        focus = answer
        for i = 1, 3 do
          Enter(control, i)
          CheckClean(control, i)
          Leave(control, i)
          CheckClean(control, i)
          local row = control.list.rows[i]
          local entered = 0
          row:SetScript("OnShow", function(self) -- the mouse is over this row as the list opens
            entered = entered + 1
            assert.is_true(control:IsOpen())
            Fire(self, "OnEnter")
          end)
          control:Open()
          assert.equal(1, entered)
          if answer then CheckLook(control, true, 2, 2, i) else CheckMouse(control, i, 2, i) end
          row:SetScript("OnShow", nil)
          control:Close()
          CheckClean(control, i)
          control:Open()
          CheckLook(control, answer, answer and 2 or nil, 2, i)
          control:Close()
        end
      end
    end)

    -- Every way it closes. `runs`: whether the client runs OnLeave and OnHide.
    for _, runs in ipairs({ true, false }) do
      it("closing in any way forgets the hover" .. (runs and "" or ", with no OnLeave or OnHide"), function()
        local control, area
        local CLOSES = {
          Close = function() control:Close() end,
          Reset = function() control:Reset() end,
          ["a hidden list"] = runs and function() control.list:Hide() end or nil,
        }
        for label, Frame in pairs({
          ["a hidden control"] = function() return area end,
          ["a hidden window"] = function() return window end,
          ["a hidden UI"] = function() return UIParent end,
        }) do
          CLOSES[label] = function()
            Frame():Hide()
            if not runs then control:Reset() end -- what the window does when it hides it
          end
        end
        for label, Close in pairs(CLOSES) do
          for _, answer in ipairs({ false, true }) do
            for row = 1, 3 do
              Load()
              control, area = NewWith()
              focus = answer
              if not runs then
                control.list.scripts.OnHide, control.list.pointer.scripts.OnHide = nil, nil
              end
              control:Open()
              Enter(control, row)
              Close()
              CheckClean(control, label)
              if runs then Leave(control, row) end
              CheckClean(control, label)
              for _, frame in ipairs({ area, window, UIParent }) do frame:Show() end
              CheckClean(control, label)
              control:Open()
              CheckLook(control, answer, answer and 2 or nil, 2, label)
              Leave(control, row) -- very late
              CheckLook(control, answer, answer and 2 or nil, 2, label)
            end
          end
        end
      end)
    end

    it("if OnLeave runs while the list is being hidden, nothing comes back", function()
      local control = NewWith()
      control:Open()
      Enter(control, 1)
      local row = control.list.rows[1]
      row:SetScript("OnHide", function(self)
        Fire(self, "OnLeave")
        Fire(self, "OnEnter")
      end)
      control:Close()
      CheckClean(control)
    end)

    it("two controls have their own look and hovered row", function()
      local a, b = NewWith(), New()
      a:Open()
      b:Open()
      Enter(a, 1)
      Enter(b, 3)
      CheckMouse(a, 1)
      CheckLook(b, true, 2, 2)
      b:Close()
      CheckMouse(a, 1)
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

  describe("greyed (SetEnabled, spec 038)", function()
    local function Look(control)
      return { control.back.bg:GetAtlas(), control.back.icon:GetAtlas(), control.box.bg:GetAtlas(),
        control.next.bg:GetAtlas(), control.next.icon:GetAtlas(), control.box.text.fontObject }
    end
    local OFF = { C .. "-disabled", "common-dropdown-icon-back-disabled", C .. "-disabled", C .. "-disabled",
      "common-dropdown-icon-next-disabled", "GameFontDisable" }
    local ON = { C, "common-dropdown-icon-back", C, C, "common-dropdown-icon-next", "GameFontNormal" }

    it("shows the disabled art and its value, takes no click, and is normal again when enabled", function()
      local control = New()
      Fire(control.box, "OnEnter")
      control:SetEnabled(false)
      for _, value in ipairs({ "pear", "apple" }) do -- also after a redraw with another value
        control:SetValue(value)
        assert.same(OFF, Look(control))
        assert.equal(value == "pear" and "Pear" or "Apple", Text(control))
      end
      for _, part in ipairs({ control.back, control.box, control.next }) do
        Fire(part, "OnEnter")
        Fire(part, "OnMouseDown")
        part:Click()
      end
      assert.same(OFF, Look(control))
      assert.is_false(control:Open())
      assert.same({}, calls)
      control:SetValue("pear")
      control:SetEnabled(true)
      assert.same(ON, Look(control))
      control.back:Click()
      control.box:Click()
      assert.same({ { "onStep", -1, "apple" }, { "onBoxClick" } }, calls)
      assert.is_true(control:Open())
    end)

    it("greying closes an open list, covers included", function()
      local control = New({ value = "apple" })
      control:Open()
      control:SetEnabled(false)
      assert.is_false(control:IsOpen())
      assert.is_false(control.list:IsShown())
      assert.is_false(control.back.cover:IsShown())
      assert.same({}, calls)
    end)

    it("without the art it's drawn at 0.4 alpha", function()
      Load({ C .. "-disabled" })
      local control = New()
      for _, enabled in ipairs({ false, true }) do
        control:SetEnabled(enabled)
        local alpha = enabled and 1 or 0.4
        assert.same({ alpha, alpha, alpha },
          { control.back.label:GetAlpha(), control.box.text:GetAlpha(), control.next.label:GetAlpha() })
      end
    end)

    it("a box without states or clicks is greyed too", function()
      Load({ C .. "-open" })
      for _, onBoxClick in ipairs({ Record("onBoxClick"), false }) do
        local control = New({ onBoxClick = onBoxClick })
        control:SetEnabled(false)
        assert.same(OFF, Look(control))
        control:SetEnabled(true)
        assert.same(ON, Look(control))
      end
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

    -- `missing`: the list atlases this client doesn't have, by name. Each piece is on its own.
    local function CheckList(control, missing)
      local list, outline, pointer = control.list, control.list.outline, control.list.pointer
      assert.is_true(control:Open())
      control:MoveHighlight(1)
      -- The current value and the highlight are on different rows, each with its own look.
      assert.same({ { 2 }, { 3 } }, { Rows(control, "current"), Rows(control, "highlight") })
      assert.same({ GRAY, GOLD, WHITE },
        { TextColor(list.rows[1]), TextColor(list.rows[2]), TextColor(list.rows[3]) })
      CheckPointer(control, 3)

      if missing[LIST] then
        assert.is_nil(list.bg:GetAtlas())
        assert.equal(1, list.bg.colorTexture[4]) -- what it covers doesn't show through
        assert.equal(list, list.bg.allPoints)
      else
        assert.equal(LIST, list.bg:GetAtlas())
        assert.same({ "TOPLEFT", list, "TOPLEFT", -17, 12 }, { list.bg:GetPoint(1) })
        assert.same({ "BOTTOMRIGHT", list, "BOTTOMRIGHT", 17, -22 }, { list.bg:GetPoint(2) })
      end

      for _, row in ipairs(list.rows) do
        assert.equal(row, row.band.allPoints)
        assert.equal(0.15, row.band:GetAlpha())
        assert.is_nil(row.band.blendMode) -- the normal one
        assert.same({ "BACKGROUND", "ARTWORK" }, { row.band.layer, row.text.layer }) -- under the text
        assert.equal("HIGHLIGHT", row.hover.layer)
        assert.equal(2, #row.textures) -- the band and the mouse-over, with no radio mark
        if missing[BAND] then
          assert.is_nil(row.band:GetAtlas())
          assert.same({ 1, 1, 1, 1 }, row.band.colorTexture)
        else
          assert.equal(BAND, row.band:GetAtlas())
        end
      end

      assert.same({ "TOPLEFT", list, "TOPLEFT", -18, 13 }, { outline:GetPoint(1) })
      assert.same({ "BOTTOMRIGHT", list, "BOTTOMRIGHT", 17, -7 }, { outline:GetPoint(2) })
      assert.equal(1, outline:GetAlpha()) -- solid, though the opacity setting is 0.5 (024 F1)
      if missing[OUTLINE] then
        assert.is_nil(outline.art)
        local sides = {}
        for i, edge in ipairs(outline.edges) do
          assert.same({ 0.3, 0.5, 1, 1 }, edge.colorTexture)
          local from, fromList, fromPoint, x1, y1 = edge:GetPoint(1)
          local to, toList, toPoint, x2, y2 = edge:GetPoint(2)
          assert.same({ list, list, 0, 0, 0, 0 }, { fromList, toList, x1, y1, x2, y2 })
          assert.same({ from, to }, { fromPoint, toPoint })
          sides[i] = from .. " " .. to
          assert.equal(2, edge:GetWidth() or edge:GetHeight()) -- thinner than the rows' 3 inset
          assert.is_true((edge:GetWidth() == nil) ~= (edge:GetHeight() == nil))
        end
        assert.same({ "TOPLEFT TOPRIGHT", "BOTTOMLEFT BOTTOMRIGHT", "TOPLEFT BOTTOMLEFT",
          "TOPRIGHT BOTTOMRIGHT" }, sides)
      else
        assert.is_nil(outline.edges)
        assert.equal(OUTLINE, outline.art:GetAtlas())
        assert.equal(outline, outline.art.allPoints)
        assert.equal(0.5, outline.art:GetScale())
        assert.same({ 0.3, 0.5, 1, 1 }, { outline.art:GetVertexColor() })
      end

      local art = not missing[POINTER] and POINTER or not missing[POINTER_GOLD] and POINTER_GOLD or nil
      if art then
        assert.equal(art, pointer.art:GetAtlas())
      else
        assert.equal(">", pointer.art:GetText())
      end
      control:Close()
    end

    before_each(function() wow.cvars[COLOR_CVAR], wow.cvars[OPACITY_CVAR] = "3", "0.5" end)

    -- Load resets the settings too.
    local function LoadMissing(missing)
      Load(missing)
      wow.cvars[COLOR_CVAR], wow.cvars[OPACITY_CVAR] = "3", "0.5"
    end

    it("uses Blizzard's art when it's all there", function()
      local control = New()
      CheckBox(control, false)
      CheckList(control, {})
    end)

    for _, atlas in ipairs(BOX_ATLASES) do
      it("with " .. atlas .. " missing, only the box and arrows are flat", function()
        LoadMissing({ atlas })
        local control = New()
        CheckBox(control, true)
        CheckList(control, {})
      end)
    end

    for _, atlas in ipairs(BOX_STATE_ATLASES) do
      it("with " .. atlas .. " missing, nothing is flat and the box always looks normal", function()
        LoadMissing({ atlas })
        local control = New()
        assert.is_false(control.boxStates)
        CheckBox(control, false)
        CheckList(control, {})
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
      it("with " .. atlas .. " missing, only that piece of the list changes", function()
        LoadMissing({ atlas })
        local control = New()
        CheckBox(control, false)
        CheckList(control, { [atlas] = true })
      end)
    end

    it("with all the list's art missing, it still shows the current value and the highlight", function()
      LoadMissing(LIST_ATLASES)
      local control = New()
      local missing = {}
      for _, atlas in ipairs(LIST_ATLASES) do missing[atlas] = true end
      CheckBox(control, false)
      CheckList(control, missing)
    end)

    it("with C_Texture missing everything is flat and still works", function()
      _G.C_Texture = nil
      local control = New()
      CheckBox(control, true)
      local missing = {}
      for _, atlas in ipairs(LIST_ATLASES) do missing[atlas] = true end
      CheckList(control, missing)
      for _, script in ipairs({ "OnEnter", "OnMouseDown", "OnMouseUp", "OnLeave", "OnHide" }) do
        Fire(control.next, script)
      end
      control.next:Click()
      assert.same({ { "onStep", 1, 3 } }, calls)
    end)
  end)

  it("the box's states and the list's art, sizes and offsets match the export", function()
    if not wow.HasBlizzardUI() then pending(wow.BLIZZARD_UI_MISSING) end
    local function hasIn(path, needle)
      local file = assert(io.open(wow.BlizzardUIPath() .. "/" .. path, "r"))
      local text = file:read("*a"):gsub("\r\n", "\n")
      file:close()
      assert.is_truthy(text:find(needle, 1, true), path .. " doesn't have: " .. needle)
    end
    local function has(path, needle) hasIn("Blizzard_Menu/" .. path, needle) end
    has("MenuTemplates.lua", "function WowStyle2DropdownMixin:GetBackgroundAtlas()\n\tif self:IsEnabled() then\n"
      .. '\t\tif self:IsDownOver() then\n\t\t\treturn "' .. C .. '-pressedhover-1";\n'
      .. '\t\telseif self:IsOver() then\n\t\t\treturn "' .. C .. '-hover-1";\n'
      .. '\t\telseif self:IsDown() then\n\t\t\treturn "' .. C .. '-pressed-1";\n'
      .. '\t\telseif self:IsMenuOpen() then\n\t\t\treturn "' .. C .. '-open";')
    has("MenuTemplates.lua", "local x, y = 2, -1;\n\tself:SetDisplacedRegions(x, y, self.Text);")
    has("MenuTemplates.lua", 'background:SetAtlas("common-dropdown-c-bg");\n'
      .. '\tbackground:SetPoint("TOPLEFT", -17, 12);\n\tbackground:SetPoint("BOTTOMRIGHT", 17, -22);')
    has("MenuTemplates.lua", "left = 3,\n\t\ttop = 6,\n\t\tright = 3,\n\t\tbottom = 7,")
    -- The rows: Settings lists use these, with no radio marks.
    hasIn("Blizzard_Settings_Shared/Blizzard_Settings.lua", "rootDescription:CreateHighlightRadio(optionData.label,")
    has("MenuTemplates.lua", 'fontString:SetPoint("TOPLEFT", 14, 0);\n\tfontString:SetSize(200, 20);\n'
      .. '\tfontString:SetFontObject("GameFontNormal");\n\tfontString:SetJustifyH("LEFT");\n'
      .. "\tfontString:SetMaxLines(1);")
    has("MenuTemplates.lua", "\t\tbutton.HighlightBGTex:SetAlpha(0.15);\n\n"
      .. "\t\tlocal description = button:GetElementDescription();\n"
      .. "\t\tif description:IsEnabled() and not description:IsSelected() then\n"
      .. "\t\t\tbutton.Text:SetTextColor(HIGHLIGHT_FONT_COLOR:GetRGB());")
    has("MenuTemplates.lua", "if description:IsSelected() then\n"
      .. "\t\t\tbutton.Text:SetTextColor(NORMAL_FONT_COLOR:GetRGBA());\n"
      .. "\t\telseif description:IsEnabled() then\n"
      .. "\t\t\tbutton.Text:SetTextColor(VERY_LIGHT_GRAY_COLOR:GetRGB());")
    -- Blizzard's OnLeave takes both away again, and its rows start with no band.
    has("MenuTemplates.lua", "\tlocal function OnLeave(button)\n\t\tbutton.HighlightBGTex:SetAlpha(0);\n\n"
      .. "\t\tlocal description = button:GetElementDescription();\n"
      .. "\t\tif description:IsEnabled() and not description:IsSelected() then\n"
      .. "\t\t\tbutton.Text:SetTextColor(VERY_LIGHT_GRAY_COLOR:GetRGB());")
    has("MenuTemplates.lua", "\t\tbutton.HighlightBGTex:SetAlpha(0);\n\n\t\tif description:IsSelected() then\n")
    has("MenuTemplates.xml", '"WowMenuDropdownHighlightButtonTemplate" inherits="DarkMenuElementTemplate"')
    hasIn("Blizzard_SharedXML/Mainline/SharedUIPanelTemplates.xml",
      '<Texture atlas="common-dropdown-customize-mouseover" useAtlasSize="true"/>')
    -- The outline, and the two settings it follows.
    local effects = "Blizzard_SharedXMLBase/FocusEffects.lua"
    hasIn(effects, 'MenuProxyTemplate = { atlas = "gamepad-menuproxy-focus-prototype", '
      .. "x = -18, y = 13, x1 = 17, y1 = -7, }")
    hasIn(effects, 'tonumber(C_CVar.GetCVar("GamepadFocusStateColor"));')
    hasIn(effects, "if value == 1 then\n\t\t\tr, g, b = 1, 0.9, 0.4; -- Gold.\n"
      .. "\t\telseif value == 2 then\n\t\t\tr, g, b = 0, 0, 0; -- Black.\n"
      .. "\t\telseif value == 3 then\n\t\t\tr, g, b = 0.3, 0.5, 1; -- Blue.")
    -- Blizzard sets the outline's opacity only in its setting-changed callback, never when the menu
    -- opens, so in game its open menu stays solid (024 F1): the callback is only defined and registered.
    hasIn(effects, 'tonumber(C_CVar.GetCVar("GamepadFocusStateOpacity"));\n\t\tself:SetAlpha(alpha);')
    do
      local file = assert(io.open(wow.BlizzardUIPath() .. "/" .. effects, "r"))
      local text = file:read("*a")
      file:close()
      local _, uses = text:gsub("OnGamepadFocusStateOpacityChanged", "")
      assert.equal(2, uses)
      assert.is_truthy(text:find('RegisterCallback("GamepadFocusStateOpacity", '
        .. "OnGamepadFocusStateOpacityChanged, self);", 1, true))
    end
    hasIn("Blizzard_SharedXMLBase/FocusEffectTemplates.xml", '<Texture parentKey="GlowTexture" scale="0.5"/>')
    has("Camelot/Menu.xml", 'inherits="FrameGlowTemplate" hidden="true" frameLevel="505"')
    hasIn("Blizzard_SettingsDefinitions_Shared/Gamepad.lua", "local minValue, maxValue, step = 0.0, 1.0, .1;")
    -- The pointer: its art, color, movement and place. The zero offset is only for other menu rows.
    local nav = "Blizzard_GamepadSmartNavigation/SmartNavigation"
    hasIn(nav .. ".xml", '<AnimationGroup looping="REPEAT" autoplay="true">\n\t\t\t\t<Translation childKey="Icon" '
      .. 'duration="1" order="1" smoothing="IN_OUT" offsetX="4" offsetY="0"/>\n\t\t\t\t<Translation childKey="Icon" '
      .. 'duration="1" order="2" smoothing="IN_OUT" offsetX="-4" offsetY="0"/>')
    hasIn(nav .. ".xml", 'atlas="gamepad-largecursor-white" useAtlasSize="true" scale="0.8">')
    hasIn(nav .. ".xml", '<Anchor point="LEFT"/>\n\t\t\t\t\t\t\t</Anchors>\n'
      .. '\t\t\t\t\t\t\t<Color color="GAMEPAD_SMARTNAV_CURSOR_COLOR"/>')
    hasIn(nav .. ".xml", '<Size x="32" y="32" />\n\t\t<KeyValues>\n'
      .. '\t\t\t<KeyValue key="cursorOffsetX" value="10" type="number" />')
    hasIn(nav .. ".lua", 'self:SetPoint("RIGHT", self.currentButton, "LEFT", xOffset, yOffset);')
    hasIn(nav .. ".lua", 'self.Pointer.Icon.Cursor:SetAtlas("gamepad-largecursor", true);')
    has("MenuTemplates.lua", "function MenuTemplates.CreateHighlightRadio(text, isSelected, onSelect, data, onEnter)\n"
      .. '\tlocal optionDescription = CreateMenuElementDescription("WowMenuDropdownHighlightButtonTemplate");')
    has("DropdownButton.xml", '<KeyValue key="menuRelativePoint" type="string" value="BOTTOMLEFT"/>')
    has("Menu.lua", "return menuDescription.padding or 0;")
  end)
end)
