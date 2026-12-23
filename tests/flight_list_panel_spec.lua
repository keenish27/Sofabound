-- The flight list's panel (spec 039 T2: AC12, AC3's scrolling, AC13's drawing).
local wow = require("tests.wow_stubs")

local GLOW, FALLBACK_GLOW = "gamepad-uiframemetal-focus", "gamepad-uiframediamondmetal-focus-small"
local BAR = "Options_List_Active"
local BORDER = { "UI-Frame-DiamondMetal-CornerTopLeft", "UI-Frame-DiamondMetal-CornerTopRight",
  "UI-Frame-DiamondMetal-CornerBottomLeft", "UI-Frame-DiamondMetal-CornerBottomRight",
  "_UI-Frame-DiamondMetal-EdgeTop", "_UI-Frame-DiamondMetal-EdgeBottom",
  "!UI-Frame-DiamondMetal-EdgeLeft", "!UI-Frame-DiamondMetal-EdgeRight" }

describe("flight list panel (spec 039 T2)", function()
  local ns, Panel, Model, map

  local function Point(name, kind, cost) return { name = name, type = kind or "REACHABLE", cost = cost or 100 } end

  -- `count` points with no zone, so `count` slots; the first is the current one.
  local function Flat(count)
    local points = { Point("P01", "CURRENT") }
    for i = 2, count do points[i] = Point(string.format("P%02d", i)) end
    return points
  end

  local function ZONED()
    return { Point("Crossroads, The Barrens", "CURRENT"), Point("Ratchet, The Barrens", "REACHABLE", 1234),
      Point("Thunder Bluff, Mulgore", "REACHABLE", 0), Point("Nowhere") }
  end

  local function Load(points, opts)
    opts = opts or {}
    ns = wow.LoadAddon()
    for _, atlas in ipairs(opts.atlases or { GLOW, BAR, FALLBACK_GLOW }) do wow.knownAtlases[atlas] = true end
    if opts.missingTemplate then wow.missingTemplates.DefaultPanelTemplate = true end
    map = wow.MakeTaxiMap(points)
    wow.OpenTaxiMap()
    Panel, Model = ns.FlightListPanel, ns.FlightListState
  end

  local function State() return Model.New(ns.FlightListData.Read(), Panel.OtherText()) end

  local function Open(points, opts)
    Load(points, opts)
    local state = State()
    Panel.Draw(state, true)
    Panel.Reveal(state)
    return state
  end

  local function W() return Panel.Widgets() end
  local function Row(i) return W().rows[i] end
  local function Offset() return W().list:GetOffset() end
  local function Anchor(region) return { region:GetPoint(1) } end

  -- The footer's prompts as shown: "label" or "label(off)", in key order.
  local function Prompts()
    local out = {}
    if not W().footer:IsShown() then return out end
    for _, prompt in ipairs(W().footer.prompts) do
      if prompt.text:IsShown() then
        out[#out + 1] = prompt.text:GetText() .. (prompt.icon.lookEnabled and "" or "(off)")
      end
    end
    return out
  end

  local function Select(state, name)
    for _, slot in ipairs(state.slots) do
      if slot.point and slot.point.name == name then
        Model.Follow(state, slot.point.index)
        return
      end
    end
    error("no point " .. name)
  end

  it("makes nothing before the first Draw, and only unprotected frames of its own", function()
    Load(ZONED())
    local frames = #wow.frames
    assert.is_false(Panel.IsShown())
    Panel.Hide()
    assert.equal(frames, #wow.frames)
    assert.is_nil(_G.SofaboundFlightListPanel)

    Panel.Draw(State(), true)
    assert.is_true(Panel.IsShown())
    for i = frames + 1, #wow.frames do
      local frame = wow.frames[i]
      assert.is_false(frame:IsProtected() and true or false)
      assert.is_nil(frame:GetScript("OnGamePadStick"))
    end
    for _, name in ipairs(_G.UISpecialFrames or {}) do
      assert.are_not.equal("SofaboundFlightListPanel", name)
    end
    assert.is_nil(next(map.scripts))
    assert.same({}, wow.takenTaxiNodes)
    local made = #wow.frames
    Panel.Draw(State(), true)
    assert.equal(made, #wow.frames) -- reused
    Panel.Hide()
    assert.is_false(Panel.IsShown())
    assert.is_false(W().footer:IsShown())
    assert.is_false(W().arrow:IsShown())
  end)

  it("sits beside the map, under UIParent, at the Design's sizes", function()
    Open(ZONED())
    local panel = _G.SofaboundFlightListPanel
    assert.equal(_G.UIParent, panel:GetParent())
    assert.same({ "HIGH", 2000 }, { panel:GetFrameStrata(), panel:GetFrameLevel() })
    assert.is_true(panel:IsClampedToScreen())
    assert.is_true(panel:IsMouseEnabled())
    assert.same({ "TOPLEFT", map, "TOPRIGHT", 8, 0 }, Anchor(panel))
    assert.same({ "TOPLEFT", panel, "TOPLEFT", 8, -26 }, Anchor(panel.inset))
    local clip = W().list:GetClip()
    assert.same({ "TOPLEFT", panel, "TOPLEFT", 32, -30 }, Anchor(clip))
    assert.equal(223, clip:GetWidth())
    assert.equal(clip, Row(1):GetParent())
    assert.same({ 223, 20 }, { Row(1):GetSize() })
    assert.same({ "TOPLEFT", clip, "TOPLEFT", 0, -44 }, Anchor(Row(3)))
    assert.is_false(Row(1):IsMouseEnabled())

    -- slots, list height, whether the bar shows
    for _, case in ipairs({ { 1, 88, false }, { 4, 88, false }, { 25, 550, false }, { 40, 568, true } }) do
      local count, height, bar = case[1], case[2], case[3]
      if count == 1 then
        Open({ Point("Alone") }) -- a lone reachable point: one slot
      else
        Open(Flat(count))
      end
      local p = _G.SofaboundFlightListPanel
      assert.same({ 280, height + 40 }, { p:GetSize() }, count)
      assert.same({ 266, height + 8 }, { p.inset:GetSize() }, count)
      assert.equal(height, W().list:GetViewHeight(), count)
      assert.equal(bar, W().list:IsBarShown(), count)
    end
  end)

  it("resizes together when the number of slots changes, and hides spare rows", function()
    local state = Open(Flat(25))
    wow.SetTaxiPoints(Flat(2))
    Model.SetPoints(state, ns.FlightListData.Read())
    Panel.Draw(state, true)
    assert.equal(128, _G.SofaboundFlightListPanel:GetHeight())
    assert.equal(96, _G.SofaboundFlightListPanel.inset:GetHeight())
    assert.equal(88, W().list:GetViewHeight())
    assert.is_true(Row(2):IsShown())
    assert.is_false(Row(3):IsShown())
  end)

  it("uses the template's frame and title, and the Design's glow and row bar", function()
    Open(ZONED())
    local panel = _G.SofaboundFlightListPanel
    assert.is_true(panel.templated)
    assert.equal("Flight List", panel:GetTitleText():GetText())
    assert.is_nil(panel.border)
    assert.equal(505, panel.glow:GetFrameLevel())
    assert.equal(GLOW, panel.glow.texture:GetAtlas())
    assert.same({ "TOPLEFT", panel, "TOPLEFT", -10, 14 }, Anchor(panel.glow))
    assert.same({ "BOTTOMRIGHT", panel, "BOTTOMRIGHT", 14, -14 }, { panel.glow:GetPoint(2) })
    assert.equal(0.5, panel.glow.texture:GetScale())
    assert.equal(BAR, Row(2).bar:GetAtlas())
    assert.equal(506, W().arrow:GetFrameLevel()) -- over the border and glow
  end)

  it("is HIGH at level 2000 only while focused, set only on a change, on the panel alone (F2)", function()
    Load(ZONED())
    map:SetFrameStrata("LOW")
    map:SetFrameLevel(3)
    local state = State()
    Panel.Draw(state, false)
    local panel = _G.SofaboundFlightListPanel
    assert.equal("MEDIUM", panel:GetFrameStrata())
    panel:SetFrameLevel(7) -- its own level, to be put back exactly

    local log = {}
    local function Record(frame, method, name)
      local original = frame[method]
      frame[method] = function(self, value)
        log[#log + 1] = name .. " " .. value
        original(self, value)
      end
    end
    Record(panel, "SetFrameStrata", "strata")
    Record(panel, "SetFrameLevel", "level")
    Record(W().arrow, "SetFrameLevel", "arrow")
    local function Layer() return { panel:GetFrameStrata(), panel:GetFrameLevel() } end
    local FRONT, OWN = { "HIGH", 2000 }, { "MEDIUM", 7 }

    for _, area in ipairs({ "list", "map" }) do
      Model.SetArea(state, area)
      for _, focused in ipairs({ true, true, false, false, true, false }) do
        Panel.Draw(state, focused)
        assert.same(focused and FRONT or OWN, Layer(), area)
      end
    end
    local changes = {}
    for _, line in ipairs(log) do
      if not line:find("^arrow") then changes[#changes + 1] = line end
    end
    local up, down = { "strata HIGH", "level 2000" }, { "strata MEDIUM", "level 7" }
    local expected = {}
    for _ = 1, 4 do
      for _, line in ipairs(up) do expected[#expected + 1] = line end
      for _, line in ipairs(down) do expected[#expected + 1] = line end
    end
    assert.same(expected, changes)

    -- The arrow takes its level from the border, so it's placed after the panel has moved.
    Model.SetArea(state, "list")
    for i = #log, 1, -1 do log[i] = nil end
    Panel.Draw(state, true)
    assert.same({ "strata HIGH", "level 2000", "arrow 506" }, log)

    -- Hidden while in front, then drawn again, focused or not.
    for _, focused in ipairs({ true, false }) do
      Panel.Draw(state, true)
      Panel.Hide()
      Panel.Draw(state, focused)
      assert.same(focused and FRONT or OWN, Layer())
      Panel.Draw(state, false)
      assert.same(OWN, Layer())
    end
    assert.same({ "LOW", 3 }, { map:GetFrameStrata(), map:GetFrameLevel() })
  end)

  it("falls back to the dialog art without the template, and to flat art without the atlases", function()
    Open(ZONED(), { missingTemplate = true, atlases = { FALLBACK_GLOW, unpack(BORDER) } })
    local panel = _G.SofaboundFlightListPanel
    assert.is_false(panel.templated)
    assert.is_truthy(panel.border)
    assert.equal(FALLBACK_GLOW, panel.glow.texture:GetAtlas())
    assert.equal("Flight List", panel.title:GetText())
    assert.same({ "TOP", panel, "TOP", 0, -8 }, Anchor(panel.title))
    assert.same({ 1, 1, 1, 0.12 }, { unpack(Row(2).bar.colorTexture) })

    Open(ZONED(), { atlases = {} })
    assert.is_nil(_G.SofaboundFlightListPanel.glow.texture)
    assert.is_false(_G.SofaboundFlightListPanel.glow:IsShown())
  end)

  it("shows headings, names, prices, where you are and Other", function()
    Load(ZONED())
    local formatted = {}
    _G.GameTooltipMoneyFormat = {}
    _G.MoneyFormatterUtil = { FormatMoney = function(cost, config)
      assert.equal(_G.GameTooltipMoneyFormat, config)
      formatted[#formatted + 1] = cost
      return cost .. "c"
    end }
    _G.GREEN_FONT_COLOR = { GetRGB = function() return 0.2, 0.9, 0.3 end }
    Panel.Draw(State(), true)
    local drawn = {}
    for i = 1, 7 do
      local row = Row(i)
      drawn[i] = { row.heading:GetText(), row.name:GetText(), row.price:GetText() }
    end
    assert.same({
      { "Mulgore", "", "" },
      { "", "Thunder Bluff", "" }, -- a price of 0 is blank
      { "The Barrens", "", "" },
      { "", "Crossroads", "You are here" },
      { "", "Ratchet", "1234c" },
      { "Other", "", "" },
      { "", "Nowhere", "100c" },
    }, drawn)
    assert.same({ 1234, 100 }, formatted)
    assert.same({ 0.2, 0.9, 0.3, 1 }, { Row(4).price:GetTextColor() })
    assert.same({ 1, 1, 1, 1 }, { Row(5).price:GetTextColor() })
    assert.same({ "LEFT", Row(5), "LEFT", 14, 0 }, Anchor(Row(5).name))
    assert.same({ "LEFT", Row(3), "LEFT", 4, 0 }, Anchor(Row(3).heading))
    assert.same({ "RIGHT", Row(5), "RIGHT", -6, 0 }, Anchor(Row(5).price))
    -- 223 - 14 - 6, then less the price and the gap of 8
    assert.equal(203 - 8 - Row(5).price:GetStringWidth(), Row(5).name:GetWidth())
    assert.equal(203, Row(2).name:GetWidth())
    assert.equal(1, Row(5).name:GetMaxLines())
    assert.is_false(Row(5).name:CanWordWrap())
    assert.same({ "GameFontNormal", "GameFontHighlight", "GameFontHighlight" },
      { Row(5).heading.template, Row(5).name.template, Row(5).price.template })
  end)

  it("prices with GetMoneyString when the formatter is missing or raises, else leaves them blank", function()
    for _, util in ipairs({ false, { FormatMoney = function() error("no") end } }) do
      Load(ZONED())
      _G.MoneyFormatterUtil = util or nil
      _G.GetMoneyString = function(cost) return "money " .. cost end
      Panel.Draw(State(), true)
      assert.equal("money 1234", Row(5).price:GetText())
      _G.GetMoneyString = function() error("no") end
      Panel.Draw(State(), true)
      assert.equal("", Row(5).price:GetText())
    end
    Load(ZONED())
    Panel.Draw(State(), true)
    assert.equal("", Row(5).price:GetText())
  end)

  it("keeps nothing in a reused row from the slot it had before", function()
    local state = Open(ZONED())
    -- Row 4 was the current point (green, selected) and row 3 a heading.
    wow.SetTaxiPoints(Flat(4))
    Model.SetPoints(state, ns.FlightListData.Read())
    Model.Follow(state, 2)
    Panel.Draw(state, true)
    for i = 1, 4 do assert.equal("", Row(i).heading:GetText(), i) end
    assert.equal("P03", Row(3).name:GetText())
    assert.equal("", Row(4).price:GetText())
    assert.same({ 1, 1, 1, 1 }, { Row(4).price:GetTextColor() })
    assert.equal(203, Row(4).name:GetWidth())
    assert.is_false(Row(4).bar:IsShown())
    assert.is_true(Row(2).bar:IsShown())
    wow.SetTaxiPoints(ZONED())
    Model.SetPoints(state, ns.FlightListData.Read())
    Panel.Draw(state, true)
    assert.equal("", Row(3).name:GetText())
  end)

  -- Spec 039 Design, "States".
  it("draws the bar, arrow, glow, prompts and footer place of each state", function()
    local state = Open(ZONED())
    local panel = _G.SofaboundFlightListPanel
    local function Check(label, bar, arrow, glow, prompts, anchor)
      for i = 1, #state.slots do assert.equal(i == bar, Row(i).bar:IsShown(), label .. " bar " .. i) end
      assert.equal(arrow ~= nil, W().arrow:IsShown(), label)
      if arrow then assert.same({ "RIGHT", Row(arrow), "LEFT", 7, 0 }, Anchor(W().arrow), label) end
      assert.equal(glow, panel.glow:IsShown(), label)
      assert.same(prompts, Prompts(), label)
      if anchor then
        assert.same(anchor, Anchor(W().footer), label)
        assert.equal(1, W().footer:GetNumPoints(), label)
      end
      assert.is_true(Panel.IsShown(), label)
    end
    local under = { "TOP", panel, "BOTTOM", 0, -4 }
    local underMap = { "TOPLEFT", map, "BOTTOMLEFT", 0, -8 }

    Check("list, current", 4, 4, true, { "Select(off)", "Flight Map", "Close" }, under)
    assert.equal(panel, W().footer:GetParent())
    Select(state, "Ratchet, The Barrens")
    Panel.Draw(state, true)
    Check("list", 5, 5, true, { "Select", "Flight Map", "Close" }, under)

    Model.SetArea(state, "map")
    Panel.Draw(state, true)
    Check("map", 5, nil, false, { "Select", "Flight List", "Close" }, underMap)
    Model.Follow(state, nil)
    Panel.Draw(state, true)
    Check("map, unlisted", nil, nil, false, { "Select(off)", "Flight List", "Close" }, underMap)
    Panel.Draw(state, false)
    Check("map, no focus", nil, nil, false, {})

    Model.SetArea(state, "list")
    Panel.Draw(state, false)
    Check("list, no focus", 5, nil, false, {})
    Panel.Draw(state, true)
    Check("list again", 5, 5, true, { "Select", "Flight Map", "Close" }, under)
  end)

  it("takes its texts from Blizzard's strings and redraws the key icons on refreshLook", function()
    Load(ZONED())
    _G.ACTION_LABEL_SELECT, _G.FLIGHT_MAP, _G.FRAME_ACTION_CLOSE = "Wahl", "Karte", "Zu"
    _G.TAXINODEYOUAREHERE, _G.OTHER = "Hier", "Sonst"
    local state = State()
    Panel.Draw(state, true)
    assert.same({ "Wahl(off)", "Karte", "Zu" }, Prompts())
    assert.equal("Hier", Row(4).price:GetText())
    assert.equal("Sonst", Row(6).heading:GetText())
    local icon = W().footer.prompts[1].icon
    icon.lookEnabled = nil
    Panel.Draw(state, true)
    assert.is_nil(icon.lookEnabled)
    Panel.Draw(state, true, true)
    assert.is_false(icon.lookEnabled)
    _G.ACTION_LABEL_SELECT, _G.FLIGHT_MAP, _G.FRAME_ACTION_CLOSE = nil, nil, nil
    _G.TAXINODEYOUAREHERE, _G.OTHER = nil, nil
  end)

  it("Reveal scrolls only as far as needed, keeping the heading above in view", function()
    -- Slots: heading A, 2 points, heading B (slot 4), then 38 points.
    local points = { Point("Start, A", "CURRENT"), Point("Two, A") }
    for i = 1, 38 do points[#points + 1] = Point(string.format("P%02d, B", i)) end
    local state = Open(points)
    local view = W().list:GetViewHeight()
    local function Go(slot)
      state.selected = slot
      Panel.Draw(state, true)
      Panel.Reveal(state)
    end
    assert.equal(0, Offset())
    Go(20)
    assert.equal(0, Offset()) -- already in view
    Go(30) -- down: only until the row's slot shows
    assert.equal(30 * 22 - view, Offset())
    assert.is_true(W().arrow:IsShown())
    Go(42)
    assert.equal(42 * 22 - view, Offset())
    Go(6) -- up: its heading isn't the slot above
    assert.equal(5 * 22, Offset())
    Go(42)
    Go(5) -- up, the first point of zone B: its heading comes too
    assert.equal(3 * 22, Offset())
    Go(2)
    assert.equal(0, Offset())
    state.selected = nil
    W().list:SetOffset(44)
    Panel.Reveal(state)
    assert.equal(44, Offset())
  end)

  it("the mouse wheel moves the rows and hides the arrow when the row is cut off, never selecting", function()
    local state = Open(Flat(40))
    local clip = W().list:GetClip()
    assert.is_true(W().arrow:IsShown())
    wow.MouseWheel(clip, -1)
    assert.equal(22, Offset())
    assert.same({ "TOPLEFT", clip, "TOPLEFT", 0, 22 }, Anchor(Row(1)))
    assert.is_false(W().arrow:IsShown())
    assert.equal(1, state.selected)
    assert.is_true(Row(1).bar:IsShown())
    wow.MouseWheel(clip, 1)
    assert.is_true(W().arrow:IsShown())

    -- A row cut off at the bottom (568 / 22 leaves 18 of row 26).
    state.selected = 26
    Panel.Draw(state, true)
    assert.is_false(W().arrow:IsShown())
    Panel.Reveal(state)
    assert.is_true(W().arrow:IsShown())
    wow.MouseWheel(clip, 1)
    assert.is_false(W().arrow:IsShown())
  end)
end)
