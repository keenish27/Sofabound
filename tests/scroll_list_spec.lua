local wow = require("tests.wow_stubs")

describe("ScrollList pure maths (spec 020 T2)", function()
  local S

  before_each(function()
    S = wow.LoadAndInit().ScrollList
  end)

  describe("MaxOffset and Clamp", function()
    it("is the content beyond the view, never below 0", function()
      assert.equal(0, S.MaxOffset(100, 200))   -- shorter than the view
      assert.equal(0, S.MaxOffset(200, 200))   -- exactly equal
      assert.equal(1, S.MaxOffset(201, 200))   -- one pixel over
      assert.equal(160, S.MaxOffset(360, 200))
    end)

    it("treats bad input as 0", function()
      assert.equal(0, S.MaxOffset(nil, 200))
      assert.equal(0, S.MaxOffset(0 / 0, 200))
      assert.equal(0, S.MaxOffset(math.huge, 200))
      assert.equal(300, S.MaxOffset(300, nil)) -- no view height counts as 0
    end)

    it("limits an offset to 0..max", function()
      assert.equal(0, S.Clamp(-5, 100))
      assert.equal(40, S.Clamp(40, 100))
      assert.equal(100, S.Clamp(140, 100))
      assert.equal(0, S.Clamp(40, 0))      -- maxOffset 0
      assert.equal(0, S.Clamp(40, -10))    -- negative max
      assert.equal(0, S.Clamp(nil, 100))
      assert.equal(0, S.Clamp(0 / 0, 100)) -- NaN
      assert.equal(0, S.Clamp("x", 100))
      assert.equal(0, S.Clamp(40, nil))
    end)
  end)

  describe("Thumb", function()
    it("shows the visible share of the track", function()
      -- view 200 of content 400: half the track; track 100 -> thumb 50.
      local size, pos = S.Thumb(0, 400, 200, 100, 10)
      assert.equal(50, size)
      assert.equal(0, pos)
      size, pos = S.Thumb(100, 400, 200, 100, 10) -- halfway through a max of 200
      assert.equal(50, size)
      assert.equal(25, pos)
      size, pos = S.Thumb(200, 400, 200, 100, 10) -- at the end
      assert.equal(50, size)
      assert.equal(50, pos)
    end)

    it("scales the size with the content size", function()
      local a = S.Thumb(0, 300, 200, 100, 1)
      local b = S.Thumb(0, 800, 200, 100, 1)
      local c = S.Thumb(0, 4000, 200, 100, 1)
      assert.is_true(a > b and b > c)
      assert.near(66.667, a, 0.001)
      assert.equal(25, b)
      assert.equal(5, c)
    end)

    it("keeps the thumb at the minimum size and inside the track", function()
      local size, pos = S.Thumb(0, 4000, 200, 100, 23)
      assert.equal(23, size)
      assert.equal(0, pos)
      size, pos = S.Thumb(3800, 4000, 200, 100, 23)
      assert.equal(23, size)
      assert.equal(77, pos)
      size = S.Thumb(0, 4000, 200, 20, 23) -- minimum larger than the track
      assert.equal(20, size)
    end)

    it("fills the track when everything fits", function()
      local size, pos = S.Thumb(50, 100, 200, 120, 23)
      assert.equal(120, size)
      assert.equal(0, pos)
      size, pos = S.Thumb(0, 200, 200, 120, 23) -- exactly equal
      assert.equal(120, size)
      assert.equal(0, pos)
    end)

    it("clamps an offset past the end and survives bad input", function()
      local _, pos = S.Thumb(9999, 400, 200, 100, 10)
      assert.equal(50, pos)
      _, pos = S.Thumb(-9999, 400, 200, 100, 10)
      assert.equal(0, pos)
      local size
      size, pos = S.Thumb(nil, nil, nil, nil, nil)
      assert.equal(0, size)
      assert.equal(0, pos)
      size, pos = S.Thumb(0 / 0, 400, 200, 100, 10)
      assert.equal(50, size)
      assert.equal(0, pos)
    end)
  end)

  describe("OffsetFromThumb", function()
    it("inverts the thumb position", function()
      assert.equal(0, S.OffsetFromThumb(0, 100, 50, 200))
      assert.equal(100, S.OffsetFromThumb(25, 100, 50, 200))
      assert.equal(200, S.OffsetFromThumb(50, 100, 50, 200))
    end)

    it("clamps and ignores a thumb as long as the track", function()
      assert.equal(200, S.OffsetFromThumb(80, 100, 50, 200))
      assert.equal(0, S.OffsetFromThumb(-10, 100, 50, 200))
      assert.equal(0, S.OffsetFromThumb(10, 100, 100, 200)) -- no room to move
      assert.equal(0, S.OffsetFromThumb(10, 100, 50, 0))    -- maxOffset 0
      assert.equal(0, S.OffsetFromThumb(nil, nil, nil, nil))
    end)

    it("round-trips with Thumb", function()
      for _, offset in ipairs({ 0, 13, 80, 160, 190 }) do
        local size, pos = S.Thumb(offset, 400, 200, 100, 10)
        assert.near(offset, S.OffsetFromThumb(pos, 100, size, 200), 1e-9)
      end
    end)
  end)

  describe("StickStep", function()
    it("moves by y x speed x elapsed: up for a positive y, down for a negative one", function()
      -- Blizzard: newOffset = offset - speed * dt, speed = y * max. Stick up (y > 0) scrolls up.
      assert.equal(60, S.StickStep(100, 0.5, 800, 0.1, 500))  -- 100 - 40
      assert.equal(140, S.StickStep(100, -0.5, 800, 0.1, 500)) -- stick down: +40
    end)

    it("clamps at both ends", function()
      assert.equal(0, S.StickStep(10, 1, 800, 0.1, 500))
      assert.equal(500, S.StickStep(490, -1, 800, 0.1, 500))
      assert.equal(0, S.StickStep(10, 1, 800, 0.1, 0))   -- cannot scroll
    end)

    it("does nothing at y 0 or on bad input", function()
      assert.equal(70, S.StickStep(70, 0, 800, 0.1, 500))
      assert.equal(70, S.StickStep(70, nil, 800, 0.1, 500))
      assert.equal(70, S.StickStep(70, 0 / 0, 800, 0.1, 500))
      assert.equal(0, S.StickStep(nil, 0, 800, 0.1, 500))
    end)
  end)

  describe("ScrollSpeed", function()
    it("uses the value when it is a number above 0", function()
      assert.equal(800, S.ScrollSpeed(800, 300))
      assert.equal(0.5, S.ScrollSpeed(0.5, 300))
    end)

    it("falls back to the default when missing, zero, negative or not a number", function()
      assert.equal(300, S.ScrollSpeed(nil, 300))
      assert.equal(300, S.ScrollSpeed(0, 300))
      assert.equal(300, S.ScrollSpeed(-5, 300))
      assert.equal(300, S.ScrollSpeed("800", 300))
      assert.equal(300, S.ScrollSpeed(0 / 0, 300))
      assert.equal(300, S.ScrollSpeed(math.huge, 300))
    end)
  end)

  describe("ClosestToCentre", function()
    -- 20 px rows in a 100 px view (5 rows fit), content 40 rows.
    it("picks the fully visible row nearest the middle", function()
      assert.equal(3, S.ClosestToCentre(40, 20, 0, 100))    -- rows 1-5 visible, centre 50 -> row 3
      assert.equal(8, S.ClosestToCentre(40, 20, 100, 100))  -- rows 6-10 -> row 8
    end)

    it("never returns a partly visible row", function()
      -- offset 10: rows 2..5 are fully visible (rows 1 and 6 are cut off).
      local row = S.ClosestToCentre(40, 20, 10, 100)
      assert.is_true(row >= 2 and row <= 5)
      for offset = 0, 300, 3 do
        local r = S.ClosestToCentre(40, 20, offset, 100)
        assert.is_true((r - 1) * 20 >= offset - 1e-6, "top cut off at offset " .. offset)
        assert.is_true(r * 20 <= offset + 100 + 1e-6, "bottom cut off at offset " .. offset)
      end
    end)

    it("breaks a tie towards the upper row", function()
      -- offset 10: centre 60, row 3 mid 50 and row 4 mid 70 are both 10 away -> row 3.
      assert.equal(3, S.ClosestToCentre(40, 20, 10, 100))
      -- 2 rows fully visible, view 40, offset 0: centre 20, rows 1 and 2 mids 10 and 30 -> row 1.
      assert.equal(1, S.ClosestToCentre(40, 20, 0, 40))
    end)

    it("returns nil when no row is fully visible", function()
      assert.is_nil(S.ClosestToCentre(40, 20, 0, 10))   -- view shorter than a row
      assert.is_nil(S.ClosestToCentre(0, 20, 0, 100))   -- no rows
      assert.is_nil(S.ClosestToCentre(40, 0, 0, 100))   -- bad row height
      assert.is_nil(S.ClosestToCentre(nil, 20, 0, 100))
      assert.is_nil(S.ClosestToCentre(40, 20, 0, nil))
      assert.is_nil(S.ClosestToCentre(40, 20, 5, 15))   -- 15 px at offset 5 holds no whole row
    end)

    it("handles fewer rows than the view holds", function()
      assert.equal(3, S.ClosestToCentre(3, 20, 0, 100)) -- rows 1-3, centre 50 is row 3's middle
    end)
  end)

  describe("OffsetToShow", function()
    it("leaves the offset when the row is already fully visible", function()
      assert.equal(0, S.OffsetToShow(3, 20, 0, 100, 700))
      assert.equal(100, S.OffsetToShow(8, 20, 100, 100, 700))
    end)

    it("scrolls just enough up or down", function()
      assert.equal(40, S.OffsetToShow(3, 20, 100, 100, 700))  -- above: top of row 3 is 40
      assert.equal(20, S.OffsetToShow(6, 20, 0, 100, 700))    -- below: bottom of row 6 is 120
      assert.equal(120, S.OffsetToShow(11, 20, 100, 100, 700)) -- bottom 220 is 20 past the view's end
    end)

    it("shows a half-cut row fully", function()
      assert.equal(0, S.OffsetToShow(1, 20, 10, 100, 700))   -- row 1 cut at the top by 10
      assert.equal(20, S.OffsetToShow(6, 20, 10, 100, 700))  -- row 6 cut at the bottom: 120 - 100
    end)

    it("clamps to the range and handles a row taller than the view", function()
      assert.equal(50, S.OffsetToShow(40, 20, 0, 100, 50))
      assert.equal(360, S.OffsetToShow(4, 120, 0, 100, 700)) -- shows the top of the tall row
      assert.equal(0, S.OffsetToShow(nil, 20, 40, 100, 0))
    end)
  end)

  describe("StepOffset", function()
    it("moves whole rows and clamps", function()
      assert.equal(20, S.StepOffset(0, 1, 20, 100))
      assert.equal(40, S.StepOffset(60, -1, 20, 100))
      assert.equal(100, S.StepOffset(90, 1, 20, 100))
      assert.equal(0, S.StepOffset(10, -1, 20, 100))
      assert.equal(0, S.StepOffset(0, 1, 20, 0))
      assert.equal(60, S.StepOffset(0, 3, 20, 100))
      assert.equal(0, S.StepOffset(nil, nil, nil, 100))
    end)
  end)

  it("is Lua 5.1 and free of WoW API in the pure part (the file loads without the client)", function()
    for _, name in ipairs({ "MaxOffset", "Clamp", "Thumb", "OffsetFromThumb", "StickStep", "ScrollSpeed",
      "ClosestToCentre", "OffsetToShow", "StepOffset" }) do
      assert.is_function(S[name], name)
    end
  end)
end)

describe("ScrollList widget (spec 020 T2)", function()
  local ns, S, parent, list, calls

  local function Atlases(on)
    for _, atlas in ipairs(S.AtlasNames()) do wow.knownAtlases[atlas] = on or nil end
  end

  -- 20 px rows in a 100 px area: 5 rows show.
  local function New(opts)
    list = S.New(parent, opts or { x = 8, y = -30, width = 213, height = 100, rowHeight = 20 })
    calls = {}
    list:SetOnScroll(function(offset, source) calls[#calls + 1] = { offset, source } end)
    return list
  end

  before_each(function()
    ns = wow.LoadAndInit()
    S = ns.ScrollList
    parent = CreateFrame("Frame", nil, UIParent)
    parent:Show()
    Atlases(true)
  end)

  it("creates no frame at load", function()
    for _, frame in ipairs(wow.frames) do
      assert.is_false(frame:GetClipsChildren())
      assert.is_false(frame:IsMouseWheelEnabled())
    end
  end)

  describe("layout", function()
    it("makes an unnamed, insecure clip frame that clips and takes the mouse wheel", function()
      New()
      local clip = list:GetClip()
      assert.is_nil(clip:GetName())
      assert.is_false(clip:IsProtected())
      assert.is_true(clip:GetClipsChildren())
      assert.is_true(clip:IsMouseWheelEnabled())
      assert.equal(parent, clip:GetParent())
    end)

    it("anchors the clip to the parent and keeps room for the bar", function()
      New()
      local clip = list:GetClip()
      local point, rel, relPoint, x, y = clip:GetPoint(1)
      assert.same({ "TOPLEFT", parent, "TOPLEFT", 8, -30 }, { point, rel, relPoint, x, y })
      assert.same({ 213 - S.RESERVED, 100 }, { clip:GetSize() })
      assert.equal(213 - S.RESERVED, list:GetRowWidth())
      assert.equal(100, list:GetViewHeight())
    end)

    it("puts the bar on the clip's right edge, top to bottom, with the bar's width", function()
      New()
      local bar = list.bar
      local point, rel, relPoint, x, y = bar:GetPoint(1)
      assert.same({ "TOPLEFT", list:GetClip(), "TOPRIGHT", S.BAR_GAP, 0 }, { point, rel, relPoint, x, y })
      assert.equal(S.BAR_WIDTH, bar:GetWidth())
      assert.equal(100, bar:GetHeight())
      assert.equal(8, S.BAR_WIDTH) -- MinimalScrollBar.xml: Size x="8"
    end)

    it("starts the view lower and shorter with a top inset (the note row)", function()
      New()
      list:SetTopInset(20)
      local _, _, _, x, y = list:GetClip():GetPoint(1)
      assert.same({ 8, -50 }, { x, y })
      assert.equal(80, list:GetViewHeight())
      assert.equal(80, list.bar:GetHeight())
      list:SetTopInset(0)
      assert.equal(100, list:GetViewHeight())
    end)

    it("resizes", function()
      New()
      list:SetSize(300, 160)
      assert.equal(160, list:GetViewHeight())
      assert.same({ 300 - S.RESERVED, 160 }, { list:GetClip():GetSize() })
    end)
  end)

  describe("the bar", function()
    it("is hidden when everything fits", function()
      New()
      list:SetContentHeight(0)
      assert.is_false(list:IsBarShown())
      list:SetContentHeight(60)
      assert.is_false(list:IsBarShown())
      list:SetContentHeight(100) -- exactly equal
      assert.is_false(list:IsBarShown())
    end)

    it("shows one pixel over", function()
      New()
      list:SetContentHeight(101)
      assert.is_true(list:IsBarShown())
      assert.is_true(list.bar:IsVisible())
    end)

    it("hides again when the content shrinks, and the offset follows", function()
      New()
      list:SetContentHeight(400)
      list:SetOffset(300)
      list:SetContentHeight(100)
      assert.equal(0, list:GetOffset())
      assert.is_false(list:IsBarShown())
    end)

    it("sizes and places the thumb from the visible share", function()
      New()
      list:SetContentHeight(400) -- view 100 of 400; track = 100 - 2 * 19 = 62
      local size, pos = S.Thumb(0, 400, 100, 62, S.MIN_THUMB)
      assert.equal(size, list.thumb:GetHeight())
      local _, rel, _, _, y = list.thumb:GetPoint(1)
      assert.equal(list.track, rel)
      assert.equal(-pos, y)
      list:SetOffset(300)
      size, pos = S.Thumb(300, 400, 100, 62, S.MIN_THUMB)
      assert.equal(size, list.thumb:GetHeight())
      _, _, _, _, y = list.thumb:GetPoint(1)
      assert.equal(-pos, y)
      assert.is_true(size >= S.MIN_THUMB)
    end)

    it("sizes the track like MinimalScrollBar (19 px in from each end)", function()
      New()
      list:SetContentHeight(400)
      local _, _, _, _, topY = list.track:GetPoint(1)
      local _, _, _, _, bottomY = list.track:GetPoint(2)
      assert.same({ -19, 19 }, { topY, bottomY })
    end)

    it("disables the arrows at the ends", function()
      New()
      list:SetContentHeight(400)
      assert.is_false(list.backArrow:IsEnabled())
      assert.is_true(list.forwardArrow:IsEnabled())
      list:SetOffset(150)
      assert.is_true(list.backArrow:IsEnabled())
      assert.is_true(list.forwardArrow:IsEnabled())
      list:SetOffset(300)
      assert.is_true(list.backArrow:IsEnabled())
      assert.is_false(list.forwardArrow:IsEnabled())
    end)

    it("hides with the list and comes back with it", function()
      New()
      list:SetContentHeight(400)
      list:SetShown(false)
      assert.is_false(list.bar:IsVisible())
      list:SetContentHeight(500) -- a refresh while hidden keeps the bar hidden
      assert.is_false(list.bar:IsVisible())
      list:SetShown(true)
      assert.is_true(list.bar:IsVisible())
    end)
  end)

  describe("atlases", function()
    local function Pieces(frame) return frame.textures end

    it("draws the track, thumb and arrows with MinimalScrollBar's atlases", function()
      New()
      list:SetContentHeight(400)
      local track = Pieces(list.track)
      local names = {}
      for _, t in ipairs(track) do names[t:GetAtlas()] = true end
      assert.is_true(names["minimal-scrollbar-track-top"])
      assert.is_true(names["minimal-scrollbar-track-bottom"])
      assert.is_true(names["!minimal-scrollbar-track-middle"])
      names = {}
      for _, t in ipairs(Pieces(list.thumb)) do names[t:GetAtlas()] = true end
      assert.is_true(names["minimal-scrollbar-small-thumb-top"])
      assert.is_true(names["minimal-scrollbar-small-thumb-middle"])
      assert.is_true(names["minimal-scrollbar-small-thumb-bottom"])
      assert.equal("minimal-scrollbar-arrow-top", list.backArrow.tex:GetAtlas())
      assert.equal("minimal-scrollbar-arrow-bottom", list.forwardArrow.tex:GetAtlas())
      assert.is_false(list:UsesColourFallback())
    end)

    it("switches the thumb and arrows to the over and down atlases", function()
      New()
      list:SetContentHeight(400)
      local thumb = list.thumb
      thumb.scripts.OnEnter(thumb)
      assert.equal("minimal-scrollbar-small-thumb-top-over", thumb.textures[1]:GetAtlas())
      wow.SetMouseButtonDown("LeftButton", true)
      wow.MouseDown(thumb)
      assert.equal("minimal-scrollbar-small-thumb-middle-down", list.thumbParts.middle:GetAtlas())
      wow.MouseUp(thumb)
      thumb.scripts.OnLeave(thumb)
      assert.equal("minimal-scrollbar-small-thumb-top", thumb.textures[1]:GetAtlas())
      local arrow = list.forwardArrow
      arrow.scripts.OnEnter(arrow)
      assert.equal("minimal-scrollbar-arrow-bottom-over", arrow.tex:GetAtlas())
      arrow.scripts.OnMouseDown(arrow)
      assert.equal("minimal-scrollbar-arrow-bottom-down", arrow.tex:GetAtlas())
      arrow.scripts.OnLeave(arrow)
      assert.equal("minimal-scrollbar-arrow-bottom", arrow.tex:GetAtlas())
    end)

    it("greys a disabled arrow", function()
      New()
      list:SetContentHeight(400)
      assert.is_true(list.backArrow.tex:IsDesaturated())
      assert.is_false(list.forwardArrow.tex:IsDesaturated())
    end)

    it("falls back to plain colours when any atlas is unknown", function()
      wow.knownAtlases["minimal-scrollbar-arrow-top-down"] = nil
      New()
      list:SetContentHeight(400)
      assert.is_true(list:UsesColourFallback())
      for _, frame in ipairs({ list.track, list.thumb, list.backArrow }) do
        for _, t in ipairs(frame.textures) do
          assert.is_nil(t:GetAtlas())
          assert.is_table(t.colorTexture)
        end
      end
      assert.is_true(list:IsBarShown()) -- still works
    end)

    it("falls back when ControllerUI is missing", function()
      local saved = ns.ControllerUI
      ns.ControllerUI = nil
      New()
      assert.is_true(list:UsesColourFallback())
      ns.ControllerUI = saved
    end)

    it("lists atlas names that all exist in Blizzard's MinimalScrollBar.xml", function()
      local path = wow.BlizzardUIPath()
      local file = path and io.open(path .. "/Blizzard_SharedXML/Shared/Scroll/MinimalScrollBar.xml", "r")
      if not file then return pending("Blizzard UI export not available") end
      local text = file:read("*a")
      file:close()
      for _, atlas in ipairs(S.AtlasNames()) do
        assert.is_truthy(text:find('"' .. atlas .. '"', 1, true), "not in the export: " .. atlas)
      end
    end)
  end)

  describe("offset", function()
    it("clamps and reports changes with the source", function()
      New()
      list:SetContentHeight(400)
      list:SetOffset(150)
      assert.equal(150, list:GetOffset())
      assert.same({ { 150, "code" } }, calls)
      list:SetOffset(9999, "stick")
      assert.equal(300, list:GetOffset())
      list:SetOffset(-5, "mouse")
      assert.equal(0, list:GetOffset())
      assert.same({ 0, "mouse" }, calls[#calls])
    end)

    it("does not call back when nothing changed", function()
      New()
      list:SetContentHeight(400)
      list:SetOffset(0)
      list:SetOffset(9999)
      list:SetOffset(9999)
      assert.equal(1, #calls)
    end)

    it("clamps when the content shrinks, telling the owner", function()
      New()
      list:SetContentHeight(400)
      list:SetOffset(300)
      calls = {}
      list:SetContentHeight(200)
      assert.equal(100, list:GetOffset())
      assert.same({ { 100, "code" } }, calls)
    end)

    it("stays at 0 when everything fits", function()
      New()
      list:SetContentHeight(60)
      list:SetOffset(40)
      assert.equal(0, list:GetOffset())
      assert.equal(0, #calls)
    end)

    it("steps whole rows", function()
      New()
      list:SetContentHeight(400)
      list:StepRows(2, "mouse")
      assert.equal(40, list:GetOffset())
      list:StepRows(-5, "mouse")
      assert.equal(0, list:GetOffset())
    end)

    it("ignores a bad row height", function()
      New()
      list:SetRowHeight(0)
      list:SetRowHeight("x")
      assert.equal(20, list:GetRowHeight())
      list:SetRowHeight(30)
      assert.equal(30, list:GetRowHeight())
    end)
  end)

  describe("mouse", function()
    it("steps one row per wheel notch and clamps", function()
      New()
      list:SetContentHeight(400)
      assert.is_true(wow.MouseWheel(list:GetClip(), -1)) -- a notch down
      assert.equal(20, list:GetOffset())
      assert.same({ 20, "mouse" }, calls[#calls])
      wow.MouseWheel(list:GetClip(), -1)
      assert.equal(40, list:GetOffset())
      wow.MouseWheel(list:GetClip(), 1)
      assert.equal(20, list:GetOffset())
      wow.MouseWheel(list:GetClip(), 1)
      wow.MouseWheel(list:GetClip(), 1)
      assert.equal(0, list:GetOffset()) -- clamped at the top
      for _ = 1, 40 do wow.MouseWheel(list:GetClip(), -1) end
      assert.equal(300, list:GetOffset()) -- clamped at the end
    end)

    it("scrolls over the bar too", function()
      New()
      list:SetContentHeight(400)
      assert.is_true(list.bar:IsMouseWheelEnabled())
      wow.MouseWheel(list.bar, -1)
      assert.equal(20, list:GetOffset())
    end)

    it("ignores a zero or bad delta and a list that fits", function()
      New()
      list:SetContentHeight(400)
      list:GetClip().scripts.OnMouseWheel(list:GetClip(), 0)
      list:GetClip().scripts.OnMouseWheel(list:GetClip(), nil)
      assert.equal(0, list:GetOffset())
      list:SetContentHeight(60)
      wow.MouseWheel(list:GetClip(), -1)
      assert.equal(0, list:GetOffset())
    end)

    it("steps one row from the arrow buttons", function()
      New()
      list:SetContentHeight(400)
      list.forwardArrow.scripts.OnClick(list.forwardArrow)
      assert.equal(20, list:GetOffset())
      list.backArrow.scripts.OnClick(list.backArrow)
      assert.equal(0, list:GetOffset())
      assert.same({ 0, "mouse" }, calls[#calls])
    end)

    it("sets the offset from a thumb drag", function()
      New()
      list:SetContentHeight(400) -- track 62, thumb 23 (min), room 39, max offset 300
      local thumb = list.thumb
      assert.is_true(thumb:IsMouseEnabled())
      wow.SetCursorPosition(100, 500)
      wow.SetMouseButtonDown("LeftButton", true)
      assert.is_true(wow.MouseDown(thumb))
      assert.is_not_nil(thumb.scripts.OnUpdate)
      wow.SetCursorPosition(100, 500 - 39 / 2) -- down by half the room
      wow.RunOnUpdate(0.016)
      assert.near(150, list:GetOffset(), 1e-6)
      assert.same("mouse", calls[#calls][2])
      wow.SetCursorPosition(100, 0) -- far past the bottom
      wow.RunOnUpdate(0.016)
      assert.equal(300, list:GetOffset())
      wow.SetCursorPosition(100, 9999) -- far above the top
      wow.RunOnUpdate(0.016)
      assert.equal(0, list:GetOffset())
    end)

    it("divides the pointer movement by the frame's scale", function()
      New()
      list:SetContentHeight(400)
      list.thumb.effectiveScale = 2
      wow.SetCursorPosition(100, 500)
      wow.SetMouseButtonDown("LeftButton", true)
      wow.MouseDown(list.thumb)
      wow.SetCursorPosition(100, 500 - 39) -- 39 screen px = 19.5 UI px: half of the room
      wow.RunOnUpdate(0.016)
      assert.near(150, list:GetOffset(), 1e-6)
    end)

    it("stops on release (also when the release was outside the thumb)", function()
      New()
      list:SetContentHeight(400)
      wow.SetMouseButtonDown("LeftButton", true)
      wow.MouseDown(list.thumb)
      wow.MouseUp(list.thumb)
      assert.is_nil(list.thumb.scripts.OnUpdate)
      wow.MouseDown(list.thumb)
      wow.SetMouseButtonDown("LeftButton", false) -- released away from the thumb
      wow.SetCursorPosition(100, -500)
      wow.RunOnUpdate(0.016)
      assert.equal(0, list:GetOffset())
      assert.is_nil(list.thumb.scripts.OnUpdate)
    end)

    it("only drags with the left button", function()
      New()
      list:SetContentHeight(400)
      wow.MouseDown(list.thumb, "RightButton")
      assert.is_nil(list.thumb.scripts.OnUpdate)
    end)

    it("stops the drag when the bar hides", function()
      New()
      list:SetContentHeight(400)
      wow.SetMouseButtonDown("LeftButton", true)
      wow.MouseDown(list.thumb)
      list:SetContentHeight(50)
      assert.is_nil(list.thumb.scripts.OnUpdate)
    end)
  end)

  describe("what it never touches", function()
    it("builds only unnamed, unprotected frames and registers no events", function()
      local before = #wow.frames
      New()
      list:SetContentHeight(400)
      for i = before + 1, #wow.frames do
        local frame = wow.frames[i]
        assert.is_nil(frame:GetName())
        assert.is_false(frame:IsProtected())
        assert.same({}, frame.events)
        assert.is_nil(frame.template)
      end
      assert.is_true(#wow.frames > before)
    end)
  end)
end)

describe("ScrollList right stick (spec 020 T4)", function()
  local ns, S, parent, owner, list, calls

  -- 20 px rows in a 100 px area, 400 px of content: max offset 300.
  local function New(content)
    list = S.New(parent, { x = 0, y = 0, width = 213, height = 100, rowHeight = 20 })
    list:SetContentHeight(content or 400)
    calls = {}
    list:SetOnScroll(function(offset, source) calls[#calls + 1] = { offset, source } end)
    return list
  end

  before_each(function()
    ns = wow.LoadAndInit()
    S = ns.ScrollList
    parent = CreateFrame("Frame", nil, UIParent)
    parent:Show()
    owner = CreateFrame("Frame", nil, UIParent)
    owner:Show()
  end)

  describe("ReadStickSpeed", function()
    it("reads the CVar through GetCVarNumberOrDefault", function()
      wow.cvars.SmartNavigationScrollSpeed = "1200"
      assert.equal(1200, S.ReadStickSpeed())
    end)

    it("uses the CVar's default when the value isn't a number", function()
      wow.cvars.SmartNavigationScrollSpeed = "fast"
      wow.cvarDefaults.SmartNavigationScrollSpeed = "650"
      assert.equal(650, S.ReadStickSpeed())
    end)

    it("falls back to the built-in default when the CVar is unknown (GetCVarDefault raises)", function()
      assert.equal(S.DEFAULT_STICK_SPEED, S.ReadStickSpeed())
      assert.equal(800, S.DEFAULT_STICK_SPEED)
    end)

    it("falls back to GetCVar + tonumber when GetCVarNumberOrDefault is missing", function()
      _G.GetCVarNumberOrDefault = nil
      wow.cvars.SmartNavigationScrollSpeed = "900"
      assert.equal(900, S.ReadStickSpeed())
    end)

    it("falls back to the default when both readers are missing or raise", function()
      _G.GetCVarNumberOrDefault = function() error("boom") end
      _G.GetCVar = function() error("boom") end
      assert.equal(800, S.ReadStickSpeed())
      _G.GetCVarNumberOrDefault, _G.GetCVar = nil, nil
      assert.equal(800, S.ReadStickSpeed())
    end)

    it("ignores zero, negative and non-number values", function()
      for _, value in ipairs({ "0", "-50", "nan" }) do
        wow.cvars.SmartNavigationScrollSpeed = value
        assert.equal(800, S.ReadStickSpeed(), value)
      end
    end)
  end)

  describe("attach and detach", function()
    it("turns stick input on with a handler, and detach turns it all off", function()
      New()
      assert.is_false(list:IsStickAttached())
      list:AttachStick(owner)
      assert.is_true(list:IsStickAttached())
      assert.is_true(owner:IsGamePadStickEnabled())
      assert.is_function(owner:GetScript("OnGamePadStick"))
      wow.FireGamePadStick("Camera", 0, 0.5)
      assert.is_function(list:GetClip():GetScript("OnUpdate"))
      list:DetachStick()
      assert.is_false(list:IsStickAttached())
      assert.is_false(owner:IsGamePadStickEnabled())
      assert.is_nil(owner:GetScript("OnGamePadStick"))
      assert.is_nil(list:GetClip():GetScript("OnUpdate"))
      wow.RunOnUpdate(0.1)
      assert.same({}, calls)
    end)

    it("detach without attach does nothing", function()
      New()
      list:DetachStick()
      assert.is_false(owner:IsGamePadStickEnabled())
    end)

    it("attaching to another frame releases the first", function()
      New()
      list:AttachStick(parent)
      list:AttachStick(owner)
      assert.is_false(parent:IsGamePadStickEnabled())
      assert.is_nil(parent:GetScript("OnGamePadStick"))
      assert.is_true(owner:IsGamePadStickEnabled())
    end)

    it("attaching again to the same frame keeps the held stick", function()
      New()
      list:AttachStick(owner)
      wow.FireGamePadStick("Camera", 0, -0.5)
      list:AttachStick(owner)
      wow.RunOnUpdate(0.1)
      assert.equal(40, list:GetOffset())
    end)

    it("ignores a frame that isn't a table", function()
      New()
      list:AttachStick(nil)
      assert.is_false(list:IsStickAttached())
    end)
  end)

  describe("the handler's return per stick", function()
    it("consumes the camera stick and the raw right stick, passes the rest", function()
      New()
      list:AttachStick(owner)
      local handler = owner:GetScript("OnGamePadStick")
      assert.is_false(handler(owner, "Camera", 0, 0))
      assert.is_false(handler(owner, "Right", 0, 1))
      assert.is_true(handler(owner, "Movement", 0, 1))
      assert.is_true(handler(owner, "Left", 0, 1))
      assert.is_true(handler(owner, nil, 0, 0))
    end)

    it("consumes exactly the camera stick and the raw right stick (spec 008 AC17)", function()
      assert.same({ Camera = true, Right = true }, S.CONSUMED_STICKS)
    end)

    it("keeps the camera from the game even when the list can't scroll", function()
      New(50)
      list:AttachStick(owner)
      assert.is_false(wow.FireGamePadStick("Camera", 0, 1))
      wow.RunOnUpdate(0.1)
      assert.equal(0, list:GetOffset())
      assert.same({}, calls)
      assert.is_true(wow.FireGamePadStick("Movement", 0, 1)) -- the left stick still moves
    end)

    it("only the camera stick's y scrolls", function()
      New()
      list:AttachStick(owner)
      wow.FireGamePadStick("Right", 0, -1)
      wow.FireGamePadStick("Movement", 0, -1)
      assert.is_nil(list:GetClip():GetScript("OnUpdate"))
      wow.RunOnUpdate(0.1)
      assert.equal(0, list:GetOffset())
    end)
  end)

  describe("OnUpdate", function()
    it("moves y x speed x elapsed: y -0.5 (down), speed 800, 0.1 s -> 40 px down", function()
      wow.cvars.SmartNavigationScrollSpeed = "800"
      New()
      list:AttachStick(owner)
      wow.FireGamePadStick("Camera", 0, -0.5)
      wow.RunOnUpdate(0.1)
      assert.equal(40, list:GetOffset())
      assert.same({ { 40, "stick" } }, calls)
    end)

    it("stick up (y > 0) scrolls towards the top", function()
      New()
      list:SetOffset(200)
      calls = {}
      list:AttachStick(owner)
      wow.FireGamePadStick("Camera", 0, 0.5)
      wow.RunOnUpdate(0.1)
      assert.equal(160, list:GetOffset())
    end)

    it("uses the default speed when the CVar is missing", function()
      New()
      list:AttachStick(owner)
      wow.FireGamePadStick("Camera", 0, -1)
      wow.RunOnUpdate(0.05)
      assert.equal(40, list:GetOffset()) -- 1 x 800 x 0.05
    end)

    it("opts.maxSpeed overrides the CVar", function()
      wow.cvars.SmartNavigationScrollSpeed = "800"
      New()
      list:AttachStick(owner, { maxSpeed = 100 })
      wow.FireGamePadStick("Camera", 0, -1)
      wow.RunOnUpdate(0.1)
      assert.equal(10, list:GetOffset())
    end)

    it("clamps at the end and stops reporting there", function()
      New()
      list:AttachStick(owner)
      wow.FireGamePadStick("Camera", 0, -1)
      wow.RunOnUpdate(1) -- 800 px wanted, 300 available
      assert.equal(300, list:GetOffset())
      wow.RunOnUpdate(0.1)
      assert.equal(300, list:GetOffset())
      assert.same({ { 300, "stick" } }, calls)
    end)

    it("clamps at the top and stops reporting there", function()
      New()
      list:SetOffset(30)
      calls = {}
      list:AttachStick(owner)
      wow.FireGamePadStick("Camera", 0, 1)
      wow.RunOnUpdate(1)
      assert.equal(0, list:GetOffset())
      wow.RunOnUpdate(0.1)
      assert.same({ { 0, "stick" } }, calls)
    end)

    it("repeated off-centre stick events keep the same OnUpdate script", function()
      New()
      list:AttachStick(owner)
      wow.FireGamePadStick("Camera", 0, -0.2)
      local script = list:GetClip():GetScript("OnUpdate")
      assert.is_function(script)
      wow.FireGamePadStick("Camera", 0, -0.6)
      assert.equal(script, list:GetClip():GetScript("OnUpdate"))
      wow.FireGamePadStick("Camera", 0, -1)
      assert.equal(script, list:GetClip():GetScript("OnUpdate"))
      wow.RunOnUpdate(0.1)
      assert.equal(80, list:GetOffset()) -- the latest y (-1) is used
      wow.FireGamePadStick("Camera", 0, 0)
      wow.FireGamePadStick("Camera", 0, 0.5)
      assert.equal(script, list:GetClip():GetScript("OnUpdate")) -- the closure is made once
    end)

    it("detach clears the OnUpdate even if it was set some other way", function()
      New()
      list:AttachStick(owner)
      list:GetClip():SetScript("OnUpdate", function() end)
      list:DetachStick()
      assert.is_nil(list:GetClip():GetScript("OnUpdate"))
    end)

    it("the stick back at centre clears the OnUpdate", function()
      New()
      list:AttachStick(owner)
      wow.FireGamePadStick("Camera", 0, -1)
      wow.FireGamePadStick("Camera", 0, 0)
      assert.is_nil(list:GetClip():GetScript("OnUpdate"))
      wow.RunOnUpdate(0.1)
      assert.equal(0, list:GetOffset())
    end)

    it("does nothing in combat lockdown", function()
      New()
      list:AttachStick(owner)
      wow.FireGamePadStick("Camera", 0, -1)
      wow.inCombat = true
      wow.RunOnUpdate(0.1)
      wow.inCombat = false
      assert.equal(0, list:GetOffset())
    end)

    it("moves the thumb with the offset", function()
      New()
      list:AttachStick(owner)
      local before = list.thumbPos
      wow.FireGamePadStick("Camera", 0, -1)
      wow.RunOnUpdate(0.1)
      assert.is_true(list.thumbPos > before)
    end)
  end)
end)

describe("ScrollList right-stick hint (spec 020 follow-up)", function()
  local ns, S, parent, owner, list
  local FLAT = "test-<right-stick-vertical>-flat-normal"
  local FALLBACK = "gamepad-xbox1-stick-updown-flat-normal"

  -- 20 px rows in a 100 px area; 400 px of content overflows (the bar shows).
  local function New(content)
    list = S.New(parent, { x = 0, y = 0, width = 213, height = 100, rowHeight = 20 })
    list:SetContentHeight(content or 400)
    return list
  end
  local function Hint() return list:GetStickHint() end

  before_each(function()
    ns = wow.LoadAndInit()
    S = ns.ScrollList
    parent = CreateFrame("Frame", nil, UIParent)
    parent:Show()
    owner = CreateFrame("Frame", nil, UIParent)
    owner:Show()
    wow.InstallInputIcons()
    wow.knownAtlases[FLAT] = true
    wow.knownAtlases[FALLBACK] = true
  end)

  describe("the frame", function()
    it("is unnamed, template-free, parented to the thumb and centred on it", function()
      New()
      local hint = Hint()
      assert.is_nil(hint:GetName())
      assert.is_nil(hint.template)
      assert.is_false(hint:IsProtected())
      assert.same({}, hint.events)
      assert.equal(list.thumb, hint:GetParent())
      assert.equal(1, #hint.points)
      assert.same({ "CENTER", list.thumb, "CENTER", 0, 0 }, { hint:GetPoint(1) })
    end)

    it("is 32 x 32 with an ARTWORK sublevel 1 texture reaching 8 px past each edge (48 x 48)", function()
      New()
      local hint = Hint()
      assert.same({ 32, 32 }, { hint:GetSize() })
      assert.equal("ARTWORK", hint.tex.layer)
      assert.equal(1, hint.tex.sublevel)
      assert.same({ "TOPLEFT", hint, "TOPLEFT", -8, 8 }, { hint.tex:GetPoint(1) })
      assert.same({ "BOTTOMRIGHT", hint, "BOTTOMRIGHT", 8, -8 }, { hint.tex:GetPoint(2) })
    end)

    it("draws above the thumb and never takes the mouse (thumb drags go through)", function()
      New()
      assert.is_true(Hint():GetFrameLevel() > list.thumb:GetFrameLevel())
      assert.is_false(Hint():IsMouseEnabled())
      assert.is_false(Hint():IsMouseWheelEnabled())
      assert.is_true(list.thumb:IsMouseEnabled())
    end)

    it("starts hidden", function()
      New()
      assert.is_false(Hint():IsShown())
    end)
  end)

  describe("when it shows", function()
    it("shows with the stick attached and the bar shown, with the icon set's flat atlas", function()
      New()
      list:AttachStick(owner)
      assert.is_true(list:IsBarShown())
      assert.is_true(Hint():IsShown())
      assert.is_true(Hint():IsVisible())
      assert.equal(FLAT, Hint().tex:GetAtlas())
    end)

    it("stays hidden with the bar but no stick", function()
      New()
      assert.is_true(list:IsBarShown())
      assert.is_false(Hint():IsShown())
    end)

    it("hides on detach and comes back on attach", function()
      New()
      list:AttachStick(owner)
      list:DetachStick()
      assert.is_false(Hint():IsShown())
      list:AttachStick(owner)
      assert.is_true(Hint():IsShown())
    end)

    it("stays hidden while everything fits, and shows once the content overflows", function()
      New(50)
      list:AttachStick(owner)
      assert.is_false(list:IsBarShown())
      assert.is_false(Hint():IsShown())
      list:SetContentHeight(400)
      assert.is_true(Hint():IsShown())
      list:SetContentHeight(100) -- exactly fits
      assert.is_false(Hint():IsShown())
    end)

    it("hides with the list and comes back with it", function()
      New()
      list:AttachStick(owner)
      list:SetShown(false)
      assert.is_false(Hint():IsShown())
      list:SetShown(true)
      assert.is_true(Hint():IsShown())
    end)

    it("follows the thumb as it moves (it is anchored to the thumb, not the track)", function()
      New()
      list:AttachStick(owner)
      wow.FireGamePadStick("Camera", 0, -1)
      wow.RunOnUpdate(0.1)
      assert.is_true(list.thumbPos > 0)
      assert.equal(list.thumb, select(2, Hint():GetPoint(1)))
      assert.is_true(Hint():IsShown())
    end)
  end)

  describe("the atlas", function()
    it("looks up the right stick's vertical key in the NoShadow (flat) variant, enabled", function()
      local seen = {}
      local lookup = ns.ControllerUI.LookupAtlas
      ns.ControllerUI.LookupAtlas = function(key, enabled, variant)
        seen = { key, enabled, variant }
        return lookup(key, enabled, variant)
      end
      assert.equal(FLAT, S.ResolveHintAtlas())
      ns.ControllerUI.LookupAtlas = lookup
      assert.same({ "<right-stick-vertical>", true, 2 }, seen)
    end)

    it("uses the built-in key and variant when Blizzard's globals are missing", function()
      _G.GAMEPAD_STICK_RIGHT_VERTICAL = nil
      _G.InputDeviceIconVariant = nil
      assert.equal(FLAT, S.ResolveHintAtlas())
    end)

    it("falls back to the xbox1 flat atlas without the icon lookup", function()
      _G.InputIconTextureSetUtility = nil
      assert.equal(FALLBACK, S.ResolveHintAtlas())
      New()
      list:AttachStick(owner)
      assert.equal(FALLBACK, Hint().tex:GetAtlas())
      assert.is_true(Hint():IsShown())
    end)

    it("falls back when the client doesn't know the looked-up atlas", function()
      wow.knownAtlases[FLAT] = nil
      assert.equal(FALLBACK, S.ResolveHintAtlas())
    end)

    it("falls back when the lookup raises", function()
      _G.InputIconTextureSetUtility.GetActiveInputIconButtonTextures = function() error("assert") end
      assert.equal(FALLBACK, S.ResolveHintAtlas())
    end)

    it("shows no hint when neither atlas exists (the colour-fallback bar)", function()
      wow.knownAtlases[FLAT], wow.knownAtlases[FALLBACK] = nil, nil
      assert.is_nil(S.ResolveHintAtlas())
      New()
      assert.is_true(list:UsesColourFallback())
      list:AttachStick(owner)
      assert.is_true(list:IsBarShown())
      assert.is_false(Hint():IsShown())
    end)

    it("shows no hint without ControllerUI", function()
      ns.ControllerUI = nil
      assert.is_nil(S.ResolveHintAtlas())
    end)

    it("is read again on every attach (the controller may have changed)", function()
      New()
      list:AttachStick(owner)
      assert.equal(FLAT, Hint().tex:GetAtlas())
      wow.knownAtlases[FLAT] = nil
      list:AttachStick(owner) -- the same frame again
      assert.equal(FALLBACK, Hint().tex:GetAtlas())
      wow.knownAtlases[FALLBACK] = nil
      list:AttachStick(owner)
      assert.is_false(Hint():IsShown())
    end)
  end)

  it("never names Blizzard's shared scroll bar hint frame or template", function()
    local source = assert(io.open("Sofabound/ScrollList.lua")):read("*a")
    assert.is_nil(source:find("GamepadScrollBarHint", 1, true))
  end)
end)

describe("ScrollList shared stick driver (spec 021 T1)", function()
  local ns, S, frame, other, steps, driver

  local function New(opts)
    opts = opts or {}
    steps = {}
    opts.onStep = function(y, speed, elapsed) steps[#steps + 1] = { y, speed, elapsed } end
    driver = S.NewStickDriver(opts)
    return driver
  end

  before_each(function()
    ns = wow.LoadAndInit()
    S = ns.ScrollList
    frame = CreateFrame("Frame", nil, UIParent)
    frame:Show()
    other = CreateFrame("Frame", nil, UIParent)
    other:Show()
  end)

  it("creates no frame", function()
    local before = #wow.frames
    New()
    assert.equal(before, #wow.frames)
  end)

  describe("attach and detach", function()
    it("turns stick input on with a handler, and detach turns it all off", function()
      New()
      assert.is_false(driver:IsAttached())
      assert.is_true(driver:Attach(frame))
      assert.is_true(driver:IsAttached())
      assert.is_true(frame:IsGamePadStickEnabled())
      assert.is_function(frame:GetScript("OnGamePadStick"))
      wow.FireGamePadStick("Camera", 0, -0.5)
      assert.equal(-0.5, driver:GetY())
      assert.is_function(frame:GetScript("OnUpdate")) -- no updateFrame: the attached frame's
      driver:Detach()
      assert.is_false(driver:IsAttached())
      assert.is_false(frame:IsGamePadStickEnabled())
      assert.is_nil(frame:GetScript("OnGamePadStick"))
      assert.is_nil(frame:GetScript("OnUpdate"))
      assert.equal(0, driver:GetY())
      wow.RunOnUpdate(0.1)
      assert.same({}, steps)
    end)

    it("ignores a frame that isn't a table", function()
      New()
      assert.is_false(driver:Attach(nil))
      assert.is_false(driver:Attach("frame"))
      assert.is_false(driver:IsAttached())
    end)

    it("detach without attach does nothing", function()
      New()
      driver:Detach()
      assert.is_false(driver:IsAttached())
      assert.is_false(frame:IsGamePadStickEnabled())
    end)

    it("re-attaching to another frame releases the first, and forgets its y", function()
      New()
      driver:Attach(frame)
      wow.FireGamePadStick("Camera", 0, -1)
      driver:Attach(other)
      assert.is_false(frame:IsGamePadStickEnabled())
      assert.is_nil(frame:GetScript("OnGamePadStick"))
      assert.is_nil(frame:GetScript("OnUpdate"))
      assert.is_true(other:IsGamePadStickEnabled())
      assert.is_function(other:GetScript("OnGamePadStick"))
      assert.equal(0, driver:GetY())
      assert.is_nil(other:GetScript("OnUpdate"))
      wow.RunOnUpdate(0.1)
      assert.same({}, steps)
    end)

    it("re-attaching to the same frame keeps the held y", function()
      New()
      driver:Attach(frame)
      wow.FireGamePadStick("Camera", 0, -0.5)
      driver:Attach(frame)
      assert.equal(-0.5, driver:GetY())
      wow.RunOnUpdate(0.1)
      assert.equal(1, #steps)
    end)

    it("runs its OnUpdate on opts.updateFrame and always clears it on detach", function()
      local clip = CreateFrame("Frame", nil, UIParent)
      clip:Show()
      New({ updateFrame = clip })
      driver:Attach(frame)
      wow.FireGamePadStick("Camera", 0, 1)
      assert.is_function(clip:GetScript("OnUpdate"))
      assert.is_nil(frame:GetScript("OnUpdate"))
      clip:SetScript("OnUpdate", function() end)
      driver:Detach()
      assert.is_nil(clip:GetScript("OnUpdate"))
    end)

    it("two drivers don't share state", function()
      New()
      local first = driver
      local otherSteps = {}
      local second = S.NewStickDriver({ onStep = function(y) otherSteps[#otherSteps + 1] = y end })
      first:Attach(frame)
      second:Attach(other)
      assert.are_not.equal(frame:GetScript("OnGamePadStick"), other:GetScript("OnGamePadStick"))
      first:Detach()
      assert.is_true(second:IsAttached())
      assert.is_true(other:IsGamePadStickEnabled())
    end)
  end)

  describe("the handler (AC4)", function()
    it("consumes the camera stick and the raw right stick, passes the rest", function()
      New()
      driver:Attach(frame)
      local handler = frame:GetScript("OnGamePadStick")
      assert.is_false(handler(frame, "Camera", 0, 0))
      assert.is_false(handler(frame, "Right", 0, 1))
      assert.is_true(handler(frame, "Movement", 0, 1))
      assert.is_true(handler(frame, "Left", 0, 1))
      assert.is_true(handler(frame, nil, 0, 0))
    end)

    it("keeps the camera from the game even when onStep scrolls nothing", function()
      New()
      driver:Attach(frame)
      assert.is_false(wow.FireGamePadStick("Camera", 0, 1))
      assert.is_false(wow.FireGamePadStick("Right", 0, 1))
      assert.is_true(wow.FireGamePadStick("Movement", 0, 1))
    end)

    it("only the camera stick's y drives onStep", function()
      New()
      driver:Attach(frame)
      wow.FireGamePadStick("Right", 0, -1)
      wow.FireGamePadStick("Movement", 0, -1)
      assert.equal(0, driver:GetY())
      assert.is_nil(frame:GetScript("OnUpdate"))
      wow.RunOnUpdate(0.1)
      assert.same({}, steps)
    end)

    it("treats a non-number y as centred", function()
      New()
      driver:Attach(frame)
      wow.FireGamePadStick("Camera", 0, -1)
      frame:GetScript("OnGamePadStick")(frame, "Camera", 0, 0 / 0)
      assert.equal(0, driver:GetY())
      assert.is_nil(frame:GetScript("OnUpdate"))
    end)
  end)

  describe("onStep", function()
    it("gets y, speed and elapsed each frame while the stick is off centre", function()
      wow.cvars.SmartNavigationScrollSpeed = "1200"
      New()
      driver:Attach(frame)
      wow.FireGamePadStick("Camera", 0, -0.5)
      wow.RunOnUpdate(0.1)
      wow.FireGamePadStick("Camera", 0, 0.25)
      wow.RunOnUpdate(0.05)
      assert.same({ { -0.5, 1200, 0.1 }, { 0.25, 1200, 0.05 } }, steps)
    end)

    it("has no OnUpdate at y 0, and none after the stick returns to centre", function()
      New()
      driver:Attach(frame)
      assert.is_nil(frame:GetScript("OnUpdate"))
      wow.FireGamePadStick("Camera", 0, 0)
      assert.is_nil(frame:GetScript("OnUpdate"))
      wow.FireGamePadStick("Camera", 0, -1)
      local script = frame:GetScript("OnUpdate")
      assert.is_function(script)
      wow.FireGamePadStick("Camera", 0, -0.3)
      assert.equal(script, frame:GetScript("OnUpdate"))
      wow.FireGamePadStick("Camera", 0, 0)
      assert.is_nil(frame:GetScript("OnUpdate"))
      wow.FireGamePadStick("Camera", 0, 1)
      assert.equal(script, frame:GetScript("OnUpdate")) -- one closure per driver
      wow.FireGamePadStick("Camera", 0, 0)
      wow.RunOnUpdate(0.1)
      assert.same({}, steps)
    end)

    it("is not called after detach", function()
      New()
      driver:Attach(frame)
      wow.FireGamePadStick("Camera", 0, -1)
      driver:Detach()
      wow.RunOnUpdate(0.1)
      assert.same({}, steps)
    end)

    it("is not called in combat lockdown", function()
      New()
      driver:Attach(frame)
      wow.FireGamePadStick("Camera", 0, -1)
      wow.inCombat = true
      wow.RunOnUpdate(0.1)
      wow.inCombat = false
      assert.same({}, steps)
      wow.RunOnUpdate(0.1)
      assert.equal(1, #steps)
    end)

    it("survives a driver without onStep", function()
      driver = S.NewStickDriver()
      driver:Attach(frame)
      wow.FireGamePadStick("Camera", 0, -1)
      wow.RunOnUpdate(0.1)
      driver:Detach()
    end)
  end)

  describe("speed", function()
    it("reads the CVar on attach", function()
      wow.cvars.SmartNavigationScrollSpeed = "900"
      New()
      assert.is_nil(driver:GetSpeed())
      driver:Attach(frame)
      assert.equal(900, driver:GetSpeed())
      wow.cvars.SmartNavigationScrollSpeed = "500"
      assert.equal(900, driver:GetSpeed())
      driver:Attach(frame) -- read again on every attach
      assert.equal(500, driver:GetSpeed())
    end)

    it("uses the default when the CVar is missing", function()
      New()
      driver:Attach(frame)
      assert.equal(S.DEFAULT_STICK_SPEED, driver:GetSpeed())
    end)

    it("opts.maxSpeed overrides the CVar, and an Attach argument overrides both", function()
      wow.cvars.SmartNavigationScrollSpeed = "900"
      New({ maxSpeed = 300 })
      driver:Attach(frame)
      assert.equal(300, driver:GetSpeed())
      driver:Attach(frame, 150)
      assert.equal(150, driver:GetSpeed())
      driver:Attach(frame, 0) -- not above 0: ignored
      assert.equal(300, driver:GetSpeed())
    end)

    it("ignores a bad opts.maxSpeed", function()
      wow.cvars.SmartNavigationScrollSpeed = "900"
      New({ maxSpeed = -5 })
      driver:Attach(frame)
      assert.equal(900, driver:GetSpeed())
    end)
  end)
end)

describe("ScrollList shared stick hint (spec 021 T1)", function()
  local ns, S, parent
  local FLAT = "test-<right-stick-vertical>-flat-normal"
  local FALLBACK = "gamepad-xbox1-stick-updown-flat-normal"

  before_each(function()
    ns = wow.LoadAndInit()
    S = ns.ScrollList
    parent = CreateFrame("Frame", nil, UIParent)
    parent:Show()
    wow.InstallInputIcons()
    wow.knownAtlases[FLAT] = true
    wow.knownAtlases[FALLBACK] = true
  end)

  describe("NewStickHint (AC6)", function()
    it("is an unnamed, template-free, unprotected frame under the parent, with no anchor", function()
      local hint = S.NewStickHint(parent)
      assert.is_nil(hint:GetName())
      assert.is_nil(hint.template)
      assert.is_false(hint:IsProtected())
      assert.same({}, hint.events)
      assert.equal(parent, hint:GetParent())
      assert.equal(0, #hint.points)
    end)

    it("is 32 x 32 with an ARTWORK sublevel 1 texture reaching 8 px past each edge", function()
      local hint = S.NewStickHint(parent)
      assert.same({ S.HINT_SIZE, S.HINT_SIZE }, { hint:GetSize() })
      assert.same({ 32, 32 }, { hint:GetSize() })
      assert.equal("ARTWORK", hint.tex.layer)
      assert.equal(1, hint.tex.sublevel)
      assert.same({ "TOPLEFT", hint, "TOPLEFT", -8, 8 }, { hint.tex:GetPoint(1) })
      assert.same({ "BOTTOMRIGHT", hint, "BOTTOMRIGHT", 8, -8 }, { hint.tex:GetPoint(2) })
    end)

    it("never takes the mouse and starts hidden", function()
      local hint = S.NewStickHint(parent)
      assert.is_false(hint:IsMouseEnabled())
      assert.is_false(hint:IsMouseWheelEnabled())
      assert.is_false(hint:IsShown())
    end)
  end)

  describe("ApplyStickHintAtlas", function()
    it("puts the icon set's flat atlas on the texture and returns it", function()
      local hint = S.NewStickHint(parent)
      assert.equal(FLAT, S.ApplyStickHintAtlas(hint))
      assert.equal(FLAT, hint.tex:GetAtlas())
      assert.is_false(hint:IsShown()) -- showing is the caller's
    end)

    it("uses the fallback atlas when the lookup has nothing the client knows", function()
      wow.knownAtlases[FLAT] = nil
      local hint = S.NewStickHint(parent)
      assert.equal(FALLBACK, S.ApplyStickHintAtlas(hint))
      assert.equal(FALLBACK, hint.tex:GetAtlas())
    end)

    it("returns nil and leaves the texture when there is no atlas", function()
      local hint = S.NewStickHint(parent)
      S.ApplyStickHintAtlas(hint)
      wow.knownAtlases[FLAT], wow.knownAtlases[FALLBACK] = nil, nil
      assert.is_nil(S.ApplyStickHintAtlas(hint))
      assert.equal(FLAT, hint.tex:GetAtlas())
    end)

    it("survives a missing hint", function()
      assert.equal(FLAT, S.ApplyStickHintAtlas(nil))
    end)
  end)
end)

describe("ScrollList keeps one copy of the stick pieces (spec 021 AC9)", function()
  local source = assert(io.open("Sofabound/ScrollList.lua")):read("*a")
  local function Count(plain)
    local n, at = 0, 1
    while true do
      local s, e = source:find(plain, at, true)
      if not s then return n end
      n, at = n + 1, e + 1
    end
  end

  it("sets OnGamePadStick, turns stick input on and reads the speed in one place each", function()
    assert.equal(1, Count('SetScript("OnGamePadStick", self.handler)'))
    assert.equal(2, Count('"OnGamePadStick"')) -- the set above and the clear in Detach
    assert.equal(1, Count("EnableGamePadStick(true)"))
    assert.equal(1, Count("EnableGamePadStick(false)"))
    assert.equal(1, Count("CONSUMED_STICKS[stick]"))
    assert.equal(2, Count("ScrollList.ReadStickSpeed()")) -- its definition and one call
  end)

  it("builds the hint frame and resolves its atlas in one place each", function()
    assert.equal(1, Count('CreateTexture(nil, "ARTWORK", nil, 1)'))
    assert.equal(1, Count("ScrollList.HINT_SIZE, ScrollList.HINT_SIZE"))
    assert.equal(2, Count("ScrollList.ResolveHintAtlas()")) -- its definition and one call
  end)

  it("lets the List use the shared pieces", function()
    assert.is_truthy(source:find("ScrollList.NewStickDriver({", 1, true))
    assert.is_truthy(source:find("ScrollList.NewStickHint(list.thumb)", 1, true))
    assert.is_truthy(source:find("ScrollList.ApplyStickHintAtlas(list.hint)", 1, true))
  end)
end)
