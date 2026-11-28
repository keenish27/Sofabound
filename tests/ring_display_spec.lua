local wow = require("tests.wow_stubs")

describe("RingDisplay (spec 008 T6)", function()
  local ns, Ring, RingMath, RingDisplay
  local STICK = 2 -- the stubs' camera stick
  local BREAD, POTION, WATER, HEAL, SHIELD = 111, 333, 444, 222, 555

  local THREE = {
    { kind = "item", id = BREAD },
    { kind = "spell", id = HEAL },
    { kind = "item", id = POTION },
  }

  local function Aim(a, len)
    len = len or 1
    wow.SetStick(STICK, len * math.sin(a), len * math.cos(a))
  end
  -- Stick pointing at the center of fixed slot s (of 8; spec 010).
  local function AimAt(s)
    Aim((s - 1) * 2 * math.pi / 8)
  end
  local function Center()
    wow.SetStick(STICK, 0, 0)
  end

  local function NewRing(id, slices)
    local ring = Ring.New({ id = id, slices = slices or {} })
    assert.is_not_nil(ring)
    if slices then assert.is_true(ring:SetSlices(slices)) end
    return ring
  end

  local function Tap(name)
    return wow.RunClickCommand(name or "CouchcraftRing1")
  end

  local function Shown(display)
    local list = {}
    for i, slice in ipairs(display.slices) do
      if slice:IsShown() then list[#list + 1] = i end
    end
    return list
  end

  local function Highlighted(display)
    local list = {}
    for i, slice in ipairs(display.slices) do
      if slice.highlight:IsShown() then list[#list + 1] = i end
    end
    return list
  end

  local ATLASES = {
    "gamepad-radial-menu-wheelbg", "gamepad-radial-menu-selected", "gamepad-radial-menu-disabled",
  }
  local function KnowAll()
    for _, atlas in ipairs(ATLASES) do wow.knownAtlases[atlas] = true end
  end
  local function near(a, b) return math.abs(a - b) < 1e-9 end
  local function Entries(n)
    local slices = {}
    for i = 1, n do slices[i] = { kind = "item", id = 1000 + i } end
    return slices
  end
  local function EmptiesShown(display)
    local list = {}
    for i, empty in ipairs(display.empties) do
      if empty:IsShown() then list[#list + 1] = i end
    end
    return list
  end

  local function LabelTexts(display)
    local list = {}
    for i = 1, 8 do list[i] = display.labels[i]:GetText() end
    return list
  end

  local function CopyAttributes(frame)
    local copy = {}
    for k, v in pairs(frame.attributes) do copy[k] = v end
    return copy
  end

  -- Every frame under `frame` (itself included).
  local function Tree(frame, list)
    list = list or {}
    list[#list + 1] = frame
    for _, child in ipairs(frame.children) do Tree(child, list) end
    return list
  end

  before_each(function()
    -- Loaded without ADDON_LOADED: Rings.lua (T7) creates ring 1 at init, and these tests build
    -- their rings by hand with Ring.New.
    ns = wow.LoadAddon()
    Ring, RingMath, RingDisplay = ns.Ring, ns.RingMath, ns.RingDisplay
    Ring.RefreshStickIndex()
    wow.items[BREAD] = { name = "Bread", icon = 1001, count = 5 }
    wow.items[POTION] = { name = "Potion", icon = 1003, count = 2 }
    wow.items[WATER] = { name = "Water", icon = 1004, count = 0 }
    wow.spells[HEAL] = { name = "Heal", icon = 2002, known = true, usable = true }
    wow.spells[SHIELD] = { name = "Shield", icon = 2005, known = true, usable = true }
  end)

  describe("Attach", function()
    it("gives every ring an unprotected display under its frame", function()
      local ring = NewRing("1")
      local display = ring.display
      assert.is_table(display)
      assert.equal(ring.frame, display.overlay:GetParent())
      assert.equal(RingMath.MAX_SLICES, #display.slices)
      for _, slice in ipairs(display.slices) do
        assert.equal(display.overlay, slice:GetParent())
        assert.is_table(slice.icon)
        assert.is_table(slice.count)
        assert.is_table(slice.highlight)
        assert.equal("Cooldown", slice.cooldown:GetObjectType())
        assert.equal("CooldownFrameTemplate", slice.cooldown.template)
        assert.is_false(slice:IsShown())
      end
      assert.equal(RingMath.MAX_SLICES, #display.labels)
      assert.is_nil(display.center)
    end)

    it("no display child is protected, has a click script or takes the mouse", function()
      local ring = NewRing("1", THREE)
      local tree = Tree(ring.display.overlay)
      assert.is_true(#tree > RingMath.MAX_SLICES)
      for _, frame in ipairs(tree) do
        assert.is_false((frame:IsProtected()))
        assert.is_false(frame:IsMouseEnabled())
        assert.is_nil(frame:GetScript("OnClick"))
        assert.is_nil(frame:GetScript("PreClick"))
        assert.is_nil(frame:GetScript("PostClick"))
        if frame.template ~= nil then assert.equal("CooldownFrameTemplate", frame.template) end
      end
    end)

    it("is called once per ring, and Attach again returns the same display", function()
      local ring = NewRing("1")
      assert.equal(ring.display, RingDisplay.Attach(ring))
    end)

    it("uses Blizzard's atlases when all three exist", function()
      KnowAll()
      local display = NewRing("1", THREE).display
      assert.is_true(display.usesArt)
      assert.equal("gamepad-radial-menu-wheelbg", display.background:GetAtlas())
      assert.equal("gamepad-radial-menu-selected", display.slices[1].highlight:GetAtlas())
      assert.equal("gamepad-radial-menu-disabled", display.empties[8]:GetAtlas())
      assert.is_false(display.border:IsShown())
    end)

    it("keeps the atlas art at its own size, placed and rotated like Blizzard's (art points down unrotated)", function()
      KnowAll()
      local ring = NewRing("1", Entries(8))
      local display = ring.display
      assert.is_true(display.background.useAtlasSize)
      assert.is_nil(display.background.width)
      for i = 1, 8 do
        local h = display.slices[i].highlight
        assert.is_true(h.useAtlasSize)
        assert.is_nil(h.width) -- never squeezed by SetSize
        local hx, hy = RingMath.SlicePosition(i, 8, RingDisplay.HIGHLIGHT_DISTANCE)
        local point, rel, relPoint, x, y = h:GetPoint(1)
        assert.equal(1, h:GetNumPoints())
        assert.same({ "CENTER", display.background, "CENTER" }, { point, rel, relPoint })
        assert.is_true(near(x, hx) and near(y, hy))
      end
      assert.is_true(near(display.slices[1].highlight:GetRotation(), math.pi))      -- top
      assert.is_true(near(display.slices[3].highlight:GetRotation(), math.pi / 2))  -- right
      assert.is_true(near(display.slices[5].highlight:GetRotation(), 0))            -- bottom
      assert.is_true(near(display.slices[7].highlight:GetRotation(), -math.pi / 2)) -- left
      local _, _, _, x1, y1 = display.slices[1].highlight:GetPoint(1)
      assert.is_true(near(x1, 0) and near(y1, RingDisplay.HIGHLIGHT_DISTANCE))
    end)

    it("falls back to a dark colour and a bright border when an atlas is missing, without errors", function()
      wow.knownAtlases["gamepad-radial-menu-wheelbg"] = true -- only one of the three
      local display = NewRing("1", THREE).display
      assert.is_false(display.usesArt)
      assert.is_nil(display.background:GetAtlas())
      assert.same({ 0, 0, 0, 0.6 }, display.background.colorTexture)
      assert.is_table(display.border.colorTexture)
      assert.is_true(display.border:IsShown())
      assert.is_nil(display.slices[1].highlight:GetAtlas())
      assert.is_table(display.slices[1].highlight.colorTexture)
    end)

    it("falls back when C_Texture is missing", function()
      _G.C_Texture = nil
      assert.is_false(NewRing("1", THREE).display.usesArt)
    end)
  end)

  describe("title (spec 011 T3)", function()
    it("shows the ring's display name above the art, set at Attach", function()
      local ring = NewRing("Food", THREE)
      local title = ring.display.title
      assert.equal("FontString", title:GetObjectType())
      assert.equal("Ring Food", title:GetText())
      assert.equal(ring.display.overlay, title:GetParent())
      local point, rel, relPoint, x, y = title:GetPoint(1)
      assert.same({ "BOTTOM", ring.display.background, "CENTER", 0, RingDisplay.TitleHeight() },
        { point, rel, relPoint, x, y }) -- fallback layout (no art known)
      assert.equal("Ring 1", NewRing("1").display.title:GetText())
    end)

    it("is relative to the background when Blizzard's atlases are used", function()
      KnowAll()
      local ring = NewRing("Food", THREE)
      local _, rel = ring.display.title:GetPoint(1)
      assert.equal(ring.display.background, rel)
      assert.equal("Ring Food", ring.display.title:GetText())
    end)

    it("sits above slot 1's label without the art, and on the art's top edge with it", function()
      local top = RingDisplay.ICON_DISTANCE + RingDisplay.LABEL_OFFSETS[1][2]
        + RingDisplay.LABEL_HEIGHT / 2
      assert.equal(210, top)
      local plain = NewRing("Food", THREE).display
      local _, rel, relPoint, _, y = plain.title:GetPoint(1)
      assert.same({ plain.background, "CENTER" }, { rel, relPoint })
      assert.is_true(y >= top + RingDisplay.TITLE_GAP)

      wow.Reset()
      ns = wow.LoadAddon()
      Ring, RingDisplay = ns.Ring, ns.RingDisplay
      KnowAll()
      local art = NewRing("Food", THREE).display
      assert.is_true(art.usesArt)
      assert.same({ "BOTTOM", art.background, "TOP", 0, RingDisplay.TITLE_GAP },
        { art.title:GetPoint(1) })
    end)

    it("highlighting a slice doesn't change the title", function()
      local ring = NewRing("1", THREE)
      Tap()
      AimAt(2)
      wow.RunOnUpdate(RingDisplay.HIGHLIGHT_POLL)
      assert.equal("Ring 1", ring.display.title:GetText())
    end)

    it("updates when Ring.New reuses a retired ring", function()
      local ring = NewRing("Food", THREE)
      ring:Retire()
      ring.display.title:SetText("stale")
      local again = Ring.New({ id = "Food", slices = {} })
      assert.equal(ring, again)
      assert.equal("Ring Food", again.display.title:GetText())
    end)

    it("SetTitle without a display does nothing", function()
      assert.has_no.errors(function() RingDisplay.SetTitle({ names = { display = "Ring X" } }) end)
    end)
  end)

  describe("Layout (AC2)", function()
    it("shows N slices at SlicePosition offsets, slice 1 on top, and hides the rest, for N = 1..8", function()
      local ring = NewRing("1")
      for n = 1, 8 do
        local slices = {}
        for i = 1, n do slices[i] = { kind = "item", id = 1000 + i } end
        assert.is_true(ring:SetSlices(slices))
        local display = ring.display
        assert.equal(n, display.count)
        local shown = Shown(display)
        assert.equal(n, #shown)
        for i = 1, 8 do
          local slice = display.slices[i]
          if i <= n then
            local x, y = RingMath.SlicePosition(i, 8, RingDisplay.ICON_DISTANCE)
            assert.equal(1, slice:GetNumPoints())
            local point, rel, relPoint, px, py = slice:GetPoint(1)
            assert.equal("CENTER", point)
            assert.equal(display.overlay, rel)
            assert.equal("CENTER", relPoint)
            assert.is_true(math.abs(px - x) < 1e-9 and math.abs(py - y) < 1e-9)
          else
            assert.is_false(slice:IsShown())
          end
        end
        local _, _, _, x1, y1 = display.slices[1]:GetPoint(1)
        assert.is_true(math.abs(x1) < 1e-9)
        assert.equal(RingDisplay.ICON_DISTANCE, y1)
      end
    end)

    it("with Blizzard's art, slice i is on display.background at ICON_DISTANCE, N = 1..8", function()
      KnowAll()
      local ring = NewRing("1")
      for n = 1, 8 do
        local slices = {}
        for i = 1, n do slices[i] = { kind = "item", id = 1000 + i } end
        assert.is_true(ring:SetSlices(slices))
        local display = ring.display
        assert.is_true(display.usesArt)
        for i = 1, n do
          local x, y = RingMath.SlicePosition(i, 8, RingDisplay.ICON_DISTANCE)
          assert.equal(1, display.slices[i]:GetNumPoints())
          local point, rel, relPoint, px, py = display.slices[i]:GetPoint(1)
          assert.same({ "CENTER", display.background, "CENTER" }, { point, rel, relPoint })
          assert.is_true(near(px, x) and near(py, y), "slot " .. i)
        end
      end
    end)

    it("icons are 38x38 at 130 px, 20 px inside the segment centre; highlight art stays at 150", function()
      assert.equal(38, RingDisplay.SLICE_SIZE)
      assert.equal(130, RingDisplay.ICON_DISTANCE)
      assert.equal(150, RingDisplay.HIGHLIGHT_DISTANCE)
      KnowAll()
      local display = NewRing("1", Entries(8)).display
      for i = 1, 8 do
        assert.equal(38, display.slices[i].width)
        assert.equal(38, display.slices[i].height)
        local _, _, _, hx, hy = display.slices[i].highlight:GetPoint(1)
        local x, y = RingMath.SlicePosition(i, 8, 150)
        assert.is_true(near(hx, x) and near(hy, y), "slot " .. i)
      end
    end)

    it("follows the button's slice list: invalid saved slices are skipped like SetSlices does", function()
      local ring = NewRing("1", {
        { kind = "item", id = BREAD }, { kind = "equipset", id = 5 }, { kind = "spell", id = HEAL },
      })
      assert.equal(2, ring.display.count)
      assert.same({ kind = "item", id = BREAD }, ring.display.entries[1])
      assert.same({ kind = "spell", id = HEAL }, ring.display.entries[2])
    end)

    it("refuses in combat and changes nothing", function()
      local ring = NewRing("1", THREE)
      wow.inCombat = true
      assert.is_false(RingDisplay.Layout(ring))
      assert.equal(3, ring.display.count)
      assert.same({}, wow.blocked)
    end)

    it("an empty ring shows no slices", function()
      local ring = NewRing("1", {})
      assert.equal(0, ring.display.count)
      assert.same({}, Shown(ring.display))
    end)

    it("3 entries: slices 1-3 at slots 1-3 of 8 (up, up-right, right), 4-8 hidden (spec 010 AC2)", function()
      local display = NewRing("1", THREE).display
      assert.same({ 1, 2, 3 }, Shown(display))
      local r = RingDisplay.ICON_DISTANCE
      local d = r * math.sqrt(0.5)
      local expected = { { 0, r }, { d, d }, { r, 0 } }
      for i = 1, 3 do
        local _, _, _, x, y = display.slices[i]:GetPoint(1)
        assert.is_true(near(x, expected[i][1]) and near(y, expected[i][2]), "slot " .. i)
      end
    end)
  end)

  describe("empty slots with art (spec 010 AC5, AC6)", function()
    before_each(KnowAll)

    it("3 entries: empties 4..8 are shown with the disabled art placed and rotated like the highlight", function()
      local display = NewRing("1", THREE).display
      assert.is_true(display.usesArt)
      assert.same({ 4, 5, 6, 7, 8 }, EmptiesShown(display))
      for i = 4, 8 do
        local e = display.empties[i]
        assert.equal("gamepad-radial-menu-disabled", e:GetAtlas())
        assert.is_true(e.useAtlasSize)
        assert.is_nil(e.width)
        assert.equal(1, e:GetNumPoints())
        local point, rel, relPoint, x, y = e:GetPoint(1)
        assert.same({ "CENTER", display.background, "CENTER" }, { point, rel, relPoint })
        local hx, hy = RingMath.SlicePosition(i, 8, RingDisplay.HIGHLIGHT_DISTANCE)
        assert.is_true(near(x, hx) and near(y, hy), "slot " .. i)
        assert.is_true(near(e:GetRotation(), math.pi - (i - 1) * math.pi / 4), "slot " .. i)
      end
      for i = 1, 3 do assert.is_false(display.empties[i]:IsShown()) end
    end)

    it("8 entries: no empties shown; 0 entries: all eight dimmed and no slices", function()
      local ring = NewRing("1", Entries(8))
      assert.same({}, EmptiesShown(ring.display))
      assert.is_true(ring:SetSlices({}))
      assert.same({}, Shown(ring.display))
      assert.equal(8, #EmptiesShown(ring.display))
    end)

    it("the highlight uses the 8-slot position and rotation for every entry count (AC6)", function()
      local ring = NewRing("1")
      local ref = NewRing("2", Entries(8)).display
      for n = 1, 8 do
        assert.is_true(ring:SetSlices(Entries(n)))
        for i = 1, n do
          local h, r = ring.display.slices[i].highlight, ref.slices[i].highlight
          local _, _, _, x, y = h:GetPoint(1)
          local _, _, _, rx, ry = r:GetPoint(1)
          assert.is_true(near(x, rx) and near(y, ry), "n=" .. n .. " i=" .. i)
          assert.is_true(near(h:GetRotation(), r:GetRotation()))
          assert.is_true(near(h:GetRotation(), math.pi - (i - 1) * math.pi / 4))
        end
      end
    end)
  end)

  describe("empty slots without art (spec 010 AC7)", function()
    local function NoDisabledAtlas(display)
      local seen = {}
      local function Walk(frame)
        for _, region in ipairs(frame.textures or {}) do seen[#seen + 1] = region.atlas end
        for _, child in ipairs(frame.children) do Walk(child) end
      end
      Walk(display.overlay)
      for _, atlas in ipairs(seen) do assert.not_equal("gamepad-radial-menu-disabled", atlas) end
      for _, e in ipairs(display.empties) do assert.is_nil(e:GetAtlas()) end
    end

    local function CheckFallback(display)
      assert.is_false(display.usesArt)
      NoDisabledAtlas(display)
      assert.same({ 4, 5, 6, 7, 8 }, EmptiesShown(display))
      for i = 4, 8 do
        local e = display.empties[i]
        assert.same(RingDisplay.EMPTY_COLOR, e.colorTexture)
        assert.equal(RingDisplay.SLICE_SIZE, e.width)
        assert.equal(RingDisplay.SLICE_SIZE, e.height)
        local point, rel, relPoint, x, y = e:GetPoint(1)
        assert.same({ "CENTER", display.overlay, "CENTER" }, { point, rel, relPoint })
        local sx, sy = RingMath.SlicePosition(i, 8, RingDisplay.ICON_DISTANCE)
        assert.is_true(near(x, sx) and near(y, sy), "slot " .. i)
      end
      for i = 1, 3 do assert.is_false(display.empties[i]:IsShown()) end
    end

    for _, missing in ipairs(ATLASES) do
      it("without " .. missing .. " the whole ring uses the dim boxes", function()
        KnowAll()
        wow.knownAtlases[missing] = nil
        CheckFallback(NewRing("1", THREE).display)
      end)
    end

    it("without C_Texture the whole ring uses the dim boxes", function()
      _G.C_Texture = nil
      CheckFallback(NewRing("1", THREE).display)
    end)
  end)

  describe("changing the entry count (spec 010 AC8)", function()
    local function Points(display, from, to)
      local list = {}
      for i = from, to do
        local _, _, _, x, y = display.slices[i]:GetPoint(1)
        local _, _, _, hx, hy = display.slices[i].highlight:GetPoint(1)
        list[i] = { x, y, hx, hy, display.slices[i].highlight:GetRotation() }
      end
      return list
    end

    it("3 -> 5 out of combat moves no slice and un-dims slots 4-5", function()
      KnowAll()
      local ring = NewRing("1", THREE)
      local before = Points(ring.display, 1, 3)
      assert.is_true(ring:SetSlices(Entries(5)))
      assert.same(before, Points(ring.display, 1, 3))
      assert.same({ 1, 2, 3, 4, 5 }, Shown(ring.display))
      assert.same({ 6, 7, 8 }, EmptiesShown(ring.display))
    end)

    it("in combat the change is refused and nothing moves; it applies once out of combat", function()
      local ring = NewRing("1", THREE)
      local before = Points(ring.display, 1, 3)
      wow.inCombat = true
      assert.is_false(ring:SetSlices(Entries(5)))
      assert.is_false(RingDisplay.Layout(ring))
      assert.same({ 1, 2, 3 }, Shown(ring.display))
      assert.same({ 4, 5, 6, 7, 8 }, EmptiesShown(ring.display))
      assert.same({}, wow.blocked)
      wow.inCombat = false
      assert.is_true(ring:SetSlices(Entries(5)))
      assert.same({ 1, 2, 3, 4, 5 }, Shown(ring.display))
      assert.same({ 6, 7, 8 }, EmptiesShown(ring.display))
      assert.same(before, Points(ring.display, 1, 3))
    end)
  end)

  describe("live highlight (AC3)", function()
    it("moves to the slice the stick points at and leaves the labels alone; centered shows nothing", function()
      local ring = NewRing("1", THREE)
      Center()
      Tap()
      assert.is_true(ring:IsOpen())
      local display = ring.display
      assert.same({}, Highlighted(display))
      local labels = LabelTexts(display)

      AimAt(3)
      wow.AdvanceTime(0.05)
      assert.same({ 3 }, Highlighted(display))
      assert.same(labels, LabelTexts(display))

      AimAt(2)
      wow.RunOnUpdate(RingDisplay.HIGHLIGHT_POLL)
      assert.same({ 2 }, Highlighted(display))
      assert.same(labels, LabelTexts(display))

      Center()
      wow.AdvanceTime(0.05)
      assert.same({}, Highlighted(display))
      assert.same(labels, LabelTexts(display))
      assert.is_nil(display.center)
    end)

    it("3 entries: empty slots 4..8 show no highlight; slot 2 highlights (spec 010)", function()
      local ring = NewRing("1", THREE)
      Tap()
      local display = ring.display
      for slot = 4, 8 do
        AimAt(2)
        wow.AdvanceTime(0.05)
        assert.same({ 2 }, Highlighted(display))
        AimAt(slot)
        wow.AdvanceTime(0.05)
        assert.same({}, Highlighted(display), "slot " .. slot)
        assert.is_nil(display.selected)
      end
      AimAt(2)
      wow.AdvanceTime(0.05)
      assert.same({ 2 }, Highlighted(display))
    end)

    it("an empty slot shows nothing in combat too", function()
      local ring = NewRing("1", THREE)
      wow.inCombat = true
      Tap()
      AimAt(6)
      wow.AdvanceTime(0.05)
      assert.same({}, Highlighted(ring.display))
      assert.same({}, wow.blocked)
    end)

    it("reads the stick at most every HIGHLIGHT_POLL seconds", function()
      local ring = NewRing("1", THREE)
      Tap()
      wow.RunOnUpdate(RingDisplay.HIGHLIGHT_POLL) -- first read
      AimAt(2)
      wow.RunOnUpdate(RingDisplay.HIGHLIGHT_POLL / 3)
      assert.same({}, Highlighted(ring.display))
      wow.RunOnUpdate(RingDisplay.HIGHLIGHT_POLL)
      assert.same({ 2 }, Highlighted(ring.display))
    end)

    it("reads the stick on the first frame after opening", function()
      local ring = NewRing("1", THREE)
      AimAt(3)
      Tap()
      wow.RunOnUpdate(0.001)
      assert.same({ 3 }, Highlighted(ring.display))
    end)

    it("inside the dead zone highlights nothing", function()
      local ring = NewRing("1", THREE)
      Tap()
      Aim(0, RingMath.DEAD_ZONE * 0.9)
      wow.AdvanceTime(0.05)
      assert.same({}, Highlighted(ring.display))
    end)

    it("no controller (no gamepad state) highlights nothing and doesn't raise", function()
      local ring = NewRing("1", THREE)
      Tap()
      wow.gamepadState = nil
      wow.AdvanceTime(0.05)
      assert.same({}, Highlighted(ring.display))
      _G.C_GamePad = nil
      wow.AdvanceTime(0.05)
      assert.same({}, Highlighted(ring.display))
    end)

    it("never changes an attribute", function()
      local ring = NewRing("1", THREE)
      Tap()
      local header = Ring.GetHeader()
      local before = {
        CopyAttributes(ring.button), CopyAttributes(ring.frame), CopyAttributes(header),
        CopyAttributes(ring.closeButton),
      }
      for s = 1, 3 do
        AimAt(s)
        wow.AdvanceTime(0.05)
      end
      Center()
      wow.AdvanceTime(0.05)
      assert.same(before, {
        CopyAttributes(ring.button), CopyAttributes(ring.frame), CopyAttributes(header),
        CopyAttributes(ring.closeButton),
      })
    end)

    it("doesn't run while the ring is closed", function()
      local ring = NewRing("1", THREE)
      AimAt(2)
      wow.AdvanceTime(0.05)
      assert.same({}, Highlighted(ring.display))
    end)

    it("highlights the same slice the second tap uses (or none for both), sweep, N = 1..8", function()
      local ring = NewRing("1")
      for n = 1, 8 do
        local slices = {}
        for i = 1, n do slices[i] = { kind = "item", id = 1000 + i } end
        assert.is_true(ring:SetSlices(slices))
        for step = 0, 47 do
          Center()
          Tap()
          Aim(step * 2 * math.pi / 48 + 0.01)
          wow.AdvanceTime(0.02)
          local lit = Highlighted(ring.display)
          assert.is_true(#lit <= 1)
          wow.secureActions = {}
          Tap()
          if lit[1] then
            assert.equal(1, #wow.secureActions)
            assert.equal("item:" .. (1000 + lit[1]), wow.secureActions[1].value)
          else
            -- An empty slot (past n): no highlight, and the tap uses nothing (spec 010).
            assert.same({}, wow.secureActions, "n=" .. n .. " step=" .. step)
          end
        end
      end
    end)

    it("reads the stick the snippet reads (Ring.GetStickIndex)", function()
      wow.stickConfigNames = { [0] = "Camera", [1] = "Movement" }
      Ring.RefreshStickIndex()
      assert.equal(1, Ring.GetStickIndex())
      local ring = NewRing("1", THREE)
      Tap()
      AimAt(2) -- index 2, which isn't the camera stick now
      wow.AdvanceTime(0.05)
      assert.same({}, Highlighted(ring.display))
      wow.SetStick(1, math.sin(math.pi / 4), math.cos(math.pi / 4)) -- slot 2
      wow.AdvanceTime(0.05)
      assert.same({ 2 }, Highlighted(ring.display))
    end)

    it("reopening starts with no highlight", function()
      local ring = NewRing("1", THREE)
      Tap()
      AimAt(1)
      wow.AdvanceTime(0.05)
      assert.same({ 1 }, Highlighted(ring.display))
      wow.PressKey("PAD2")
      assert.is_false(ring:IsOpen())
      Tap()
      assert.is_true(ring:IsOpen())
      assert.same({}, Highlighted(ring.display))
    end)

    it("works in combat with nothing blocked", function()
      local ring = NewRing("1", THREE)
      wow.inCombat = true
      Tap()
      assert.is_true(ring:IsOpen())
      AimAt(3)
      wow.AdvanceTime(0.05)
      assert.same({ 3 }, Highlighted(ring.display))
      assert.equal("Potion", ring.display.labels[3]:GetText())
      Tap()
      assert.is_false(ring:IsOpen())
      assert.same({}, wow.blocked)
    end)
  end)

  describe("Update (AC8)", function()
    it("shows icons, and counts for items only", function()
      local ring = NewRing("1", THREE)
      local slices = ring.display.slices
      assert.equal(1001, slices[1].icon:GetTexture())
      assert.equal(2002, slices[2].icon:GetTexture())
      assert.equal(1003, slices[3].icon:GetTexture())
      assert.is_true(slices[1].count:IsShown())
      assert.equal("5", slices[1].count:GetText())
      assert.is_false(slices[2].count:IsShown())
      assert.equal("2", slices[3].count:GetText())
    end)

    it("refreshes when the ring opens", function()
      local ring = NewRing("1", THREE)
      wow.items[BREAD].count = 3
      Tap()
      assert.equal("3", ring.display.slices[1].count:GetText())
    end)

    it("gives the cooldown widget start and duration, and clears it with no cooldown", function()
      wow.items[POTION].cooldown = { start = 100, duration = 60, enable = true }
      wow.spells[HEAL].cooldown = { startTime = 50, duration = 8, isEnabled = true, isActive = true, modRate = 1,
        isOnGCD = false }
      local ring = NewRing("1", THREE)
      local slices = ring.display.slices
      assert.same({ 100, 60 }, { slices[3].cooldown.cooldown.start, slices[3].cooldown.cooldown.duration })
      assert.is_true(slices[3].cooldown:IsShown())
      assert.same({ 50, 8 }, { slices[2].cooldown.cooldown.start, slices[2].cooldown.cooldown.duration })
      assert.is_nil(slices[1].cooldown.cooldown)
      assert.is_false(slices[1].cooldown:IsShown())
    end)

    local greyRings = 0
    local function GreyedFor(slices)
      greyRings = greyRings + 1
      local ring = NewRing("G" .. greyRings, slices)
      local list = {}
      for i = 1, ring.display.count do
        list[i] = ring.display.slices[i].greyed
        assert.equal(list[i], ring.display.slices[i].icon:IsDesaturated())
      end
      return list
    end

    it("doesn't grey a usable, in-stock entry", function()
      assert.same({ false, false, false }, GreyedFor(THREE))
    end)

    it("greys an item with no count", function()
      assert.same({ true }, GreyedFor({ { kind = "item", id = WATER } }))
      assert.same({ true }, GreyedFor({ { kind = "item", id = 999 } }))
    end)

    it("greys an unknown spell and an unusable spell", function()
      wow.spells[HEAL].known = false
      wow.spells[SHIELD].usable = false
      assert.same({ true, true }, GreyedFor({ { kind = "spell", id = HEAL }, { kind = "spell", id = SHIELD } }))
    end)

    it("greys a real cooldown", function()
      wow.items[POTION].cooldown = { start = 100, duration = 60, enable = true }
      wow.spells[HEAL].cooldown = { startTime = 50, duration = 1, isEnabled = true, isActive = true, modRate = 1,
        isOnGCD = false } -- short, but the field says it isn't the GCD
      assert.same({ false, true, true }, GreyedFor(THREE))
    end)

    it("doesn't grey on the GCD alone, but still shows its swipe", function()
      wow.spells[HEAL].cooldown = { startTime = 50, duration = 1.5, isEnabled = true, isActive = true,
        modRate = 1, isOnGCD = true }
      wow.spells[SHIELD].cooldown = { startTime = 50, duration = 1.5, isEnabled = true, isActive = true,
        modRate = 1 } -- no isOnGCD field: 1.5 s counts as the GCD
      wow.items[POTION].cooldown = { start = 50, duration = 1, enable = true }
      local ring = NewRing("1", {
        { kind = "spell", id = HEAL }, { kind = "spell", id = SHIELD }, { kind = "item", id = POTION },
      })
      for i = 1, 3 do
        assert.is_false(ring.display.slices[i].greyed)
        assert.is_table(ring.display.slices[i].cooldown.cooldown)
      end
    end)

    it("treats an inactive or disabled cooldown as none", function()
      wow.spells[HEAL].cooldown = { startTime = 50, duration = 30, isEnabled = true, isActive = false, modRate = 1 }
      wow.items[POTION].cooldown = { start = 50, duration = 30, enable = false }
      local ring = NewRing("1", { { kind = "spell", id = HEAL }, { kind = "item", id = POTION } })
      assert.is_false(ring.display.slices[1].greyed)
      assert.is_false(ring.display.slices[2].greyed)
      assert.is_nil(ring.display.slices[1].cooldown.cooldown)
    end)

    it("a secret cooldown doesn't raise, isn't compared, doesn't grey and clears the swipe", function()
      local SECRET = setmetatable({}, { __tostring = function() return "<secret>" end })
      _G.issecretvalue = function(value) return value == SECRET end
      wow.spells[HEAL].cooldown = { startTime = SECRET, duration = SECRET, isEnabled = true, isActive = true,
        modRate = SECRET, isOnGCD = false }
      wow.items[POTION].cooldown = { start = SECRET, duration = SECRET, enable = true }
      local ring = NewRing("1", THREE)
      wow.inCombat = true
      assert.has_no.errors(function() RingDisplay.Update(ring) end)
      local slices = ring.display.slices
      assert.is_false(slices[2].greyed)
      assert.is_false(slices[3].greyed)
      assert.is_nil(slices[2].cooldown.cooldown)
      assert.is_nil(slices[3].cooldown.cooldown)
      assert.same({}, wow.blocked)
    end)

    it("a secret count is shown as is and doesn't grey", function()
      local SECRET = setmetatable({}, {})
      _G.issecretvalue = function(value) return value == SECRET end
      wow.items[BREAD].count = SECRET
      local ring = NewRing("1", { { kind = "item", id = BREAD } })
      assert.equal(SECRET, ring.display.slices[1].count:GetText())
      assert.is_false(ring.display.slices[1].greyed)
    end)

    it("uncached item data shows defaults, requests the data, and fills in after Update", function()
      wow.items[BREAD].cached = false
      local ring = NewRing("1", { { kind = "item", id = BREAD } })
      local slice = ring.display.slices[1]
      assert.equal(RingDisplay.QUESTION_MARK, slice.icon:GetTexture())
      assert.same({ BREAD }, wow.itemLoadRequests)
      assert.equal("item:" .. BREAD, ring.display.infos[1].name)
      wow.items[BREAD].cached = true
      RingDisplay.Update(ring)
      assert.equal(1001, slice.icon:GetTexture())
      assert.equal("Bread", ring.display.infos[1].name)
    end)

    it("in combat adds nothing to wow.blocked", function()
      wow.items[POTION].cooldown = { start = 100, duration = 60, enable = true }
      local ring = NewRing("1", THREE)
      wow.inCombat = true
      Tap()
      wow.items[BREAD].count = 0
      RingDisplay.Update(ring)
      assert.is_true(ring.display.slices[1].greyed)
      assert.same({}, wow.blocked)
    end)

    it("updates a slice's label text once its data is cached", function()
      wow.items[POTION].cached = false
      local ring = NewRing("1", THREE)
      Tap()
      assert.equal("item:" .. POTION, ring.display.labels[3]:GetText())
      wow.items[POTION].cached = true
      RingDisplay.Update(ring)
      assert.equal("Potion", ring.display.labels[3]:GetText())
    end)
  end)

  describe("slice labels (spec 014 T2)", function()
    local function LabelPoint(display, i)
      assert.equal(1, display.labels[i]:GetNumPoints())
      return display.labels[i]:GetPoint(1)
    end

    local function CheckAnchors(display)
      for i = 1, 8 do
        local label = display.labels[i]
        assert.equal("FontString", label:GetObjectType())
        assert.equal("GameFontNormal", label.template)
        assert.equal((i == 3 or i == 7) and 60 or 80, label.width)
        assert.equal(40, label.height)
        assert.equal(2, label:GetMaxLines())
        assert.equal("CENTER", label:GetJustifyH())
        assert.equal("MIDDLE", label:GetJustifyV())
        assert.is_true(label:CanWordWrap())
        local point, rel, relPoint, x, y = LabelPoint(display, i)
        assert.same({ "CENTER", display.slices[i], "CENTER" }, { point, rel, relPoint })
        assert.same(RingDisplay.LABEL_OFFSETS[i], { x, y })
      end
    end

    it("the offsets (Blizzard's y, pulled-in x), slot 1 on top, clockwise", function()
      assert.same({
        { 0, 60 }, { 25, 45 }, { 53, 0 }, { 25, -45 }, { 0, -60 }, { -25, -45 }, { -53, 0 }, { -25, 45 },
      }, RingDisplay.LABEL_OFFSETS)
      -- Deviates from Blizzard's x (30 / 60) so the side labels stay inside the rim (outer edge
      -- <= 215 from the centre) while the diagonals and top/bottom keep their y.
      for i = 1, 8 do
        local dx = RingMath.SlicePosition(i, 8, RingDisplay.ICON_DISTANCE)
        local off = RingDisplay.LABEL_OFFSETS[i]
        local half = ((i == 3 or i == 7) and RingDisplay.SIDE_LABEL_WIDTH or RingDisplay.LABEL_WIDTH) / 2
        assert.is_true(math.abs(dx + off[1]) + half <= 215, "slot " .. i)
      end
      -- The side boxes start clear of their icon (drawn above the labels).
      for _, i in ipairs({ 3, 7 }) do
        local inner = math.abs(RingDisplay.LABEL_OFFSETS[i][1]) - RingDisplay.SIDE_LABEL_WIDTH / 2
        assert.is_true(inner >= RingDisplay.SLICE_SIZE / 2, "slot " .. i)
      end
    end)

    it("no label box overlaps any icon box (8 x 8), with and without the art", function()
      for _, art in ipairs({ true, false }) do
        wow.Reset()
        ns = wow.LoadAddon()
        Ring, RingMath, RingDisplay = ns.Ring, ns.RingMath, ns.RingDisplay
        if art then KnowAll() end
        local display = NewRing("1", Entries(8)).display
        assert.equal(art, display.usesArt)
        for i = 1, 8 do
          local _, _, _, sx, sy = display.slices[i]:GetPoint(1)
          local _, _, _, ox, oy = display.labels[i]:GetPoint(1)
          local lx, ly = sx + ox, sy + oy
          local wl, hl = display.labels[i].width, display.labels[i].height
          for j = 1, 8 do
            local icon = display.slices[j]
            local _, _, _, jx, jy = icon:GetPoint(1)
            local dx, dy = math.abs(lx - jx), math.abs(ly - jy)
            local ok = dx >= (wl + icon.width) / 2 or dy >= (hl + icon.height) / 2
            assert.is_true(ok, (art and "art" or "fallback") .. " label " .. i .. " icon " .. j)
          end
        end
      end
    end)

    it("anchors are the same with 1 and with 8 entries, and in the fallback layout", function()
      KnowAll()
      local ring = NewRing("1", Entries(1))
      CheckAnchors(ring.display)
      assert.is_true(ring:SetSlices(Entries(8)))
      CheckAnchors(ring.display)
      wow.knownAtlases["gamepad-radial-menu-wheelbg"] = nil
      local plain = NewRing("2", Entries(3)).display
      assert.is_false(plain.usesArt)
      CheckAnchors(plain)
    end)

    it("only filled slots show a label; empty slots show none", function()
      local ring = NewRing("1", THREE)
      for i = 1, 8 do assert.equal(i <= 3, ring.display.labels[i]:IsShown(), "slot " .. i) end
      assert.is_true(ring:SetSlices({}))
      for i = 1, 8 do assert.is_false(ring.display.labels[i]:IsShown()) end
    end)

    it("shows the display name, with the spell's rank (AC4 ring label)", function()
      wow.spells[HEAL].subtext = ""
      local ring = NewRing("1", THREE)
      Tap()
      assert.equal("Bread", ring.display.labels[1]:GetText())
      assert.equal("Heal", ring.display.labels[2]:GetText())
      wow.spells[HEAL].subtext = "Rank 2"
      RingDisplay.Update(ring)
      assert.equal("Heal (Rank 2)", ring.display.labels[2]:GetText())
    end)

    it("is gold for a usable slice and grey for a greyed one (NORMAL / DISABLED_FONT_COLOR)", function()
      wow.items[WATER].count = 0
      local ring = NewRing("1", { { kind = "item", id = BREAD }, { kind = "item", id = WATER } })
      Tap()
      assert.same({ 1, 0.82, 0 }, { ring.display.labels[1]:GetTextColor() })
      assert.same({ 0.5, 0.5, 0.5 }, { ring.display.labels[2]:GetTextColor() })
      _G.NORMAL_FONT_COLOR = { GetRGB = function() return 0.1, 0.2, 0.3 end }
      _G.DISABLED_FONT_COLOR = { GetRGB = function() return 0.4, 0.5, 0.6 end }
      RingDisplay.Update(ring)
      assert.same({ 0.1, 0.2, 0.3 }, { ring.display.labels[1]:GetTextColor() })
      assert.same({ 0.4, 0.5, 0.6 }, { ring.display.labels[2]:GetTextColor() })
    end)

    it("uses fixed gold and grey when the colour globals are missing or have no GetRGB", function()
      wow.items[WATER].count = 0
      local ring = NewRing("1", { { kind = "item", id = BREAD }, { kind = "item", id = WATER } })
      _G.NORMAL_FONT_COLOR = nil
      _G.DISABLED_FONT_COLOR = {}
      RingDisplay.Update(ring)
      assert.same({ 1, 0.82, 0 }, { ring.display.labels[1]:GetTextColor() })
      assert.same({ 0.5, 0.5, 0.5 }, { ring.display.labels[2]:GetTextColor() })
    end)

    it("recolours in combat with no layout calls, show/hide or attribute writes", function()
      local ring = NewRing("1", THREE)
      Tap()
      local before = {}
      for i = 1, 3 do
        before[i] = { ring.display.slices[i]:GetPoint(1) }
      end
      local attrs = CopyAttributes(ring.button)
      wow.inCombat = true
      local calls = 0
      local function Spy(obj, name)
        local original = obj[name]
        obj[name] = function(...) calls = calls + 1; return original(...) end
      end
      for i = 1, 3 do
        for _, obj in ipairs({ ring.display.slices[i], ring.display.labels[i] }) do
          for _, name in ipairs({ "SetPoint", "ClearAllPoints", "SetSize", "Show", "Hide" }) do
            Spy(obj, name)
          end
        end
      end
      wow.items[BREAD].count = 0
      RingDisplay.Update(ring)
      assert.same({ 0.5, 0.5, 0.5 }, { ring.display.labels[1]:GetTextColor() })
      wow.items[BREAD].count = 5
      RingDisplay.Update(ring)
      assert.same({ 1, 0.82, 0 }, { ring.display.labels[1]:GetTextColor() })
      assert.equal(0, calls)
      assert.same(attrs, CopyAttributes(ring.button))
      for i = 1, 3 do
        assert.same(before[i], { ring.display.slices[i]:GetPoint(1) })
      end
    end)

    it("a secret name goes straight to SetText", function()
      local secret = {}
      _G.issecretvalue = function(v) return v == secret end
      wow.spells[HEAL].name = secret
      local ring = NewRing("1", { { kind = "spell", id = HEAL } })
      assert.has_no.errors(function() RingDisplay.Update(ring) end)
      assert.equal(secret, ring.display.labels[1]:GetText())
    end)
  end)

  describe("no center name (spec 014 T2)", function()
    it("the overlay has no center font string, and the old constants are gone", function()
      local ring = NewRing("1", THREE)
      assert.is_nil(ring.display.center)
      assert.is_nil(RingDisplay.HINT)
      assert.is_nil(RingDisplay.CenterTextWidth)
      assert.is_nil(RingDisplay.CENTER_PAD)
      assert.is_nil(RingDisplay.RADIUS)
    end)

    it("fallback layout: same 130 px positions around the overlay, 38x38, dim boxes still shown", function()
      local display = NewRing("1", THREE).display
      assert.is_false(display.usesArt)
      for i = 1, 3 do
        local x, y = RingMath.SlicePosition(i, 8, 130)
        local point, rel, relPoint, px, py = display.slices[i]:GetPoint(1)
        assert.same({ "CENTER", display.overlay, "CENTER" }, { point, rel, relPoint })
        assert.is_true(near(px, x) and near(py, y))
        assert.equal(38, display.slices[i].width)
      end
      assert.same({ 4, 5, 6, 7, 8 }, EmptiesShown(display))
    end)
  end)

  describe("EntryInfo", function()
    it("returns item data", function()
      wow.items[POTION].cooldown = { start = 10, duration = 60, enable = true }
      local info = RingDisplay.EntryInfo({ kind = "item", id = POTION })
      assert.equal("item", info.kind)
      assert.equal("Potion", info.name)
      assert.equal(1003, info.icon)
      assert.equal(2, info.count)
      assert.equal(10, info.start)
      assert.equal(60, info.duration)
      assert.is_true(info.onCooldown)
    end)

    it("returns spell data", function()
      local info = RingDisplay.EntryInfo({ kind = "spell", id = HEAL })
      assert.equal("Heal", info.name)
      assert.equal(2002, info.icon)
      assert.is_true(info.known)
      assert.is_true(info.usable)
      assert.is_false(info.onCooldown)
    end)

    it("keeps name plain and adds the rank to displayName (spec 014)", function()
      wow.spells[HEAL].subtext = "Rank 2"
      local info = RingDisplay.EntryInfo({ kind = "spell", id = HEAL })
      assert.equal("Heal", info.name)
      assert.equal("Heal (Rank 2)", info.displayName)
      wow.spells[HEAL].subtext = "Racial"
      assert.equal("Heal", RingDisplay.EntryInfo({ kind = "spell", id = HEAL }).displayName)
      local item = RingDisplay.EntryInfo({ kind = "item", id = POTION })
      assert.equal("Potion", item.displayName)
      assert.equal("spell:777", RingDisplay.EntryInfo({ kind = "spell", id = 777 }).displayName)
    end)

    it("requests empty spell data once per spell, never for ranked or item entries", function()
      RingDisplay.EntryInfo({ kind = "spell", id = HEAL })
      RingDisplay.EntryInfo({ kind = "spell", id = HEAL })
      RingDisplay.EntryInfo({ kind = "item", id = POTION })
      assert.same({ HEAL }, wow.spellLoadRequests)
      wow.spells[SHIELD].subtext = "Rank 1"
      RingDisplay.EntryInfo({ kind = "spell", id = SHIELD })
      assert.same({ HEAL }, wow.spellLoadRequests)
    end)

    it("a secret subtext adds no rank and requests nothing (spec 014)", function()
      local secret = "Rank 5"
      wow.spells[HEAL].subtext = secret
      local real = _G.issecretvalue
      _G.issecretvalue = function(v) return v == secret end
      local ok, info = pcall(RingDisplay.EntryInfo, { kind = "spell", id = HEAL })
      _G.issecretvalue = real
      assert.is_true(ok)
      assert.equal("Heal", info.displayName)
      assert.same({}, wow.spellLoadRequests)
    end)

    it("gives safe defaults for unknown entries", function()
      local item = RingDisplay.EntryInfo({ kind = "item", id = 999 })
      assert.equal("item:999", item.name)
      assert.equal(RingDisplay.QUESTION_MARK, item.icon)
      assert.equal(0, item.count)
      local spell = RingDisplay.EntryInfo({ kind = "spell", id = 998 })
      assert.equal("spell:998", spell.name)
      assert.equal(RingDisplay.QUESTION_MARK, spell.icon)
      assert.is_false(spell.known)
      assert.is_false(spell.usable)
    end)

    it("gives safe defaults when the APIs are missing or raise", function()
      _G.C_Item, _G.C_SpellBook = nil, nil
      _G.C_Spell = { GetSpellName = function() error("boom") end }
      local item = RingDisplay.EntryInfo({ kind = "item", id = BREAD })
      assert.equal("item:" .. BREAD, item.name)
      assert.equal(RingDisplay.QUESTION_MARK, item.icon)
      assert.equal(0, item.count)
      assert.is_false(item.onCooldown)
      local spell = RingDisplay.EntryInfo({ kind = "spell", id = HEAL })
      assert.equal("spell:" .. HEAL, spell.name)
      assert.is_false(spell.known)
      assert.is_true(RingDisplay.IsGreyed(spell))
      _G.issecretvalue = nil
      assert.has_no.errors(function() RingDisplay.EntryInfo({ kind = "item", id = BREAD }) end)
    end)

    it("returns nil for anything that isn't a valid slice", function()
      for _, bad in ipairs({
        "x", 5, {}, { kind = "equipset", id = 1 }, { kind = "mount" }, { kind = "toy", id = 0 },
        { kind = "pet", id = -3 }, { kind = "item" }, { kind = "item", id = "5" },
        { kind = "item", id = 0 }, { kind = "spell", id = 2.5 },
      }) do
        assert.is_nil(RingDisplay.EntryInfo(bad))
      end
    end)
  end)

  describe("collection entries (spec 015 T1)", function()
    local MOUNT, PET, TOY = 7, 40, 54452
    before_each(function()
      wow.mounts[MOUNT] = { name = "Swift Palomino", spellID = 23227, icon = 3001, isUsable = true,
        isCollected = true }
      wow.petSpecies[PET] = { name = "Bombay Cat", icon = 3002 }
      wow.pets = {
        { guid = "BattlePet-0-A", speciesID = PET },
        { guid = "BattlePet-0-B", speciesID = PET, favorite = true },
      }
      wow.toys[TOY] = { name = "Toy Train Set", icon = 3003, owned = true }
    end)

    describe("MountInfo", function()
      it("returns the plain fields in order, or nil", function()
        assert.same({ "Swift Palomino", 23227, 3001, true, true, false },
          { RingDisplay.MountInfo(MOUNT) })
        assert.is_nil(RingDisplay.MountInfo(99))
        wow.mounts[MOUNT].cached = false
        assert.is_nil(RingDisplay.MountInfo(MOUNT))
        _G.C_MountJournal = nil
        assert.is_nil(RingDisplay.MountInfo(MOUNT))
      end)

      it("drops secret values without comparing them", function()
        local secretName, secretFlag = "SecretName", "SecretFlag"
        local real = _G.issecretvalue
        _G.C_MountJournal = { GetMountInfoByID = function()
          return secretName, 23227, 3001, false, secretFlag, 0, false, false, nil, secretFlag, secretFlag, MOUNT
        end }
        _G.issecretvalue = function(v) return v == secretName or v == secretFlag end
        local ok, name, spellID, icon, usable, collected, hidden = pcall(RingDisplay.MountInfo, MOUNT)
        _G.issecretvalue = real
        assert.is_true(ok)
        assert.same({ nil, 23227, 3001, true, true, false }, { name, spellID, icon, usable, collected, hidden })
      end)
    end)

    describe("EntryInfo", function()
      it("mount: name, icon, spell ID, known and usable from GetMountInfoByID", function()
        local info = RingDisplay.EntryInfo({ kind = "mount", id = MOUNT })
        assert.equal("mount", info.kind)
        assert.equal("Swift Palomino", info.name)
        assert.equal("Swift Palomino", info.displayName)
        assert.equal(3001, info.icon)
        assert.equal(23227, info.spellID)
        assert.is_true(info.known)
        assert.is_true(info.usable)
        assert.is_false(info.onCooldown)
        assert.is_nil(info.count)
        assert.is_false(RingDisplay.IsGreyed(info))
      end)

      it("mount: greyed when not collected, hidden for the character or not usable (AC10)", function()
        wow.mounts[MOUNT].isCollected = false
        assert.is_true(RingDisplay.IsGreyed(RingDisplay.EntryInfo({ kind = "mount", id = MOUNT })))
        wow.mounts[MOUNT].isCollected, wow.mounts[MOUNT].shouldHideOnChar = true, true
        assert.is_true(RingDisplay.IsGreyed(RingDisplay.EntryInfo({ kind = "mount", id = MOUNT })))
        wow.mounts[MOUNT].shouldHideOnChar, wow.mounts[MOUNT].isUsable = false, false
        local info = RingDisplay.EntryInfo({ kind = "mount", id = MOUNT })
        assert.is_true(info.known)
        assert.is_false(info.usable)
        assert.is_true(RingDisplay.IsGreyed(info))
      end)

      it("pet: name and icon by species, the picked GUID, and its cooldown", function()
        local info = RingDisplay.EntryInfo({ kind = "pet", id = PET })
        assert.equal("Bombay Cat", info.name)
        assert.equal(3002, info.icon)
        assert.equal("BattlePet-0-B", info.guid)
        assert.is_true(info.known)
        assert.is_true(info.usable)
        assert.is_false(info.onCooldown)
        assert.is_false(RingDisplay.IsGreyed(info))
        RingDisplay.ResetPetCache()
        wow.pets[2].cooldown = { start = 10, duration = 30, enable = 1 }
        info = RingDisplay.EntryInfo({ kind = "pet", id = PET })
        assert.is_true(info.onCooldown)
        assert.equal(10, info.start)
        assert.is_true(RingDisplay.IsGreyed(info))
      end)

      it("pet: greyed with no owned summonable pet, or only revoked ones (AC10)", function()
        wow.pets = {}
        local info = RingDisplay.EntryInfo({ kind = "pet", id = PET })
        assert.is_nil(info.guid)
        assert.is_false(info.known)
        assert.is_true(RingDisplay.IsGreyed(info))
        RingDisplay.ResetPetCache()
        wow.pets = { { guid = "BattlePet-0-C", speciesID = PET, revoked = true } }
        assert.is_true(RingDisplay.IsGreyed(RingDisplay.EntryInfo({ kind = "pet", id = PET })))
        RingDisplay.ResetPetCache()
        wow.pets = { { guid = "BattlePet-0-D", speciesID = PET, summonable = false } }
        assert.is_true(RingDisplay.IsGreyed(RingDisplay.EntryInfo({ kind = "pet", id = PET })))
      end)

      it("toy: name and icon from GetToyInfo, known by PlayerHasToy, item cooldown", function()
        local info = RingDisplay.EntryInfo({ kind = "toy", id = TOY })
        assert.equal("Toy Train Set", info.name)
        assert.equal(3003, info.icon)
        assert.is_true(info.known)
        assert.is_true(info.usable)
        assert.is_nil(info.count)
        assert.is_false(RingDisplay.IsGreyed(info))
        assert.same({}, wow.itemLoadRequests)
        wow.items[TOY] = { cooldown = { start = 5, duration = 3600, enable = true } }
        info = RingDisplay.EntryInfo({ kind = "toy", id = TOY })
        assert.is_true(info.onCooldown)
        assert.is_true(RingDisplay.IsGreyed(info))
      end)

      it("toy: greyed when not owned or IsToyUsable says false; not greyed without IsToyUsable (AC10)", function()
        wow.toys[TOY].owned = false
        assert.is_true(RingDisplay.IsGreyed(RingDisplay.EntryInfo({ kind = "toy", id = TOY })))
        wow.toys[TOY].owned, wow.toys[TOY].usable = true, false
        local info = RingDisplay.EntryInfo({ kind = "toy", id = TOY })
        assert.is_false(info.usable)
        assert.is_true(RingDisplay.IsGreyed(info))
        C_ToyBox.IsToyUsable = nil
        info = RingDisplay.EntryInfo({ kind = "toy", id = TOY })
        assert.is_true(info.usable)
        assert.is_false(RingDisplay.IsGreyed(info))
      end)

      it("toy: falls back to C_Item and requests uncached data", function()
        wow.toys[TOY].cached = false
        wow.items[TOY] = { name = "Train (item)", icon = 4004 }
        local info = RingDisplay.EntryInfo({ kind = "toy", id = TOY })
        assert.equal("Train (item)", info.name)
        assert.equal(4004, info.icon)
        assert.same({}, wow.itemLoadRequests)
        wow.items[TOY].cached = false
        info = RingDisplay.EntryInfo({ kind = "toy", id = TOY })
        assert.equal("toy:" .. TOY, info.name)
        assert.equal(RingDisplay.QUESTION_MARK, info.icon)
        assert.same({ TOY }, wow.itemLoadRequests)
      end)

      it("uncached or unknown data gives a placeholder, no error (AC6)", function()
        wow.mounts[MOUNT].cached = false
        wow.petSpecies[PET].cached = false
        local mount = RingDisplay.EntryInfo({ kind = "mount", id = MOUNT })
        assert.equal("mount:" .. MOUNT, mount.name)
        assert.equal(RingDisplay.QUESTION_MARK, mount.icon)
        assert.is_false(mount.known)
        local pet = RingDisplay.EntryInfo({ kind = "pet", id = PET })
        assert.equal("pet:" .. PET, pet.name)
        assert.equal("pet:" .. PET, pet.displayName)
        assert.equal(RingDisplay.QUESTION_MARK, pet.icon)
        local toy = RingDisplay.EntryInfo({ kind = "toy", id = 123 })
        assert.equal("toy:123", toy.name)
        assert.is_false(toy.known)
        assert.is_true(RingDisplay.IsGreyed(toy))
      end)

      it("never raises with the collections APIs missing or raising", function()
        _G.C_MountJournal, _G.C_PetJournal, _G.C_ToyBox, _G.PlayerHasToy = nil, nil, nil, nil
        _G.C_Item = nil
        for _, slice in ipairs({ { kind = "mount", id = MOUNT }, { kind = "pet", id = PET },
            { kind = "toy", id = TOY } }) do
          local ok, info = pcall(RingDisplay.EntryInfo, slice)
          assert.is_true(ok, slice.kind)
          assert.equal(slice.kind .. ":" .. slice.id, info.name)
          assert.equal(RingDisplay.QUESTION_MARK, info.icon)
          assert.is_true(RingDisplay.IsGreyed(info), slice.kind)
        end
        local boom = function() error("boom") end
        _G.C_MountJournal = { GetMountInfoByID = boom }
        _G.C_PetJournal = { GetOwnedPetIDs = boom, GetPetInfoBySpeciesID = boom }
        _G.C_ToyBox = { GetToyInfo = boom, IsToyUsable = boom }
        _G.PlayerHasToy = boom
        RingDisplay.ResetPetCache()
        for _, slice in ipairs({ { kind = "mount", id = MOUNT }, { kind = "pet", id = PET },
            { kind = "toy", id = TOY } }) do
          assert.has_no.errors(function() RingDisplay.EntryInfo(slice) end, slice.kind)
        end
      end)

      it("calls no collections setter", function()
        for _, slice in ipairs({ { kind = "mount", id = MOUNT }, { kind = "pet", id = PET },
            { kind = "toy", id = TOY } }) do
          RingDisplay.EntryInfo(slice)
        end
        assert.same({}, wow.collectionWrites)
      end)
    end)

    describe("PetForSpecies", function()
      it("picks the favourite, else the first owned, skipping revoked and unsummonable pets", function()
        assert.equal("BattlePet-0-B", RingDisplay.PetForSpecies(PET))
        RingDisplay.ResetPetCache()
        wow.pets[2].favorite = false
        assert.equal("BattlePet-0-A", RingDisplay.PetForSpecies(PET))
        RingDisplay.ResetPetCache()
        wow.pets = {
          { guid = "BattlePet-0-R", speciesID = PET, revoked = true, favorite = true },
          { guid = "BattlePet-0-U", speciesID = PET, summonable = false },
          { guid = "BattlePet-0-OK", speciesID = PET },
          { guid = "BattlePet-0-F", speciesID = PET, favorite = true },
          { guid = "BattlePet-0-F2", speciesID = PET, favorite = true },
        }
        assert.equal("BattlePet-0-F", RingDisplay.PetForSpecies(PET))
        RingDisplay.ResetPetCache()
        wow.pets = { { guid = "BattlePet-0-R", speciesID = PET, revoked = true } }
        assert.is_nil(RingDisplay.PetForSpecies(PET))
        assert.is_nil(RingDisplay.PetForSpecies(999))
        assert.is_nil(RingDisplay.PetForSpecies("40"))
        assert.is_nil(RingDisplay.PetForSpecies(nil))
      end)

      it("skips a secret or non-string GUID", function()
        local secret = "BattlePet-0-S"
        wow.pets = { { guid = secret, speciesID = PET }, { guid = 12, speciesID = PET } }
        local real = _G.issecretvalue
        _G.issecretvalue = function(v) return v == secret end
        local ok, guid = pcall(RingDisplay.PetForSpecies, PET)
        _G.issecretvalue = real
        assert.is_true(ok)
        assert.is_nil(guid)
      end)

      it("builds its map once and keeps it until a pet journal event", function()
        local reads = 0
        local owned = C_PetJournal.GetOwnedPetIDs
        rawset(C_PetJournal, "GetOwnedPetIDs", function() reads = reads + 1; return owned() end)
        assert.equal("BattlePet-0-B", RingDisplay.PetForSpecies(PET))
        RingDisplay.EntryInfo({ kind = "pet", id = PET })
        RingDisplay.PetForSpecies(PET)
        assert.equal(1, reads)
        wow.pets[2].favorite = false
        assert.equal("BattlePet-0-B", RingDisplay.PetForSpecies(PET)) -- still cached
        wow.inCombat = true -- clearing the map is plain Lua: fine in combat
        wow.FireEvent("PET_JOURNAL_LIST_UPDATE")
        assert.equal("BattlePet-0-A", RingDisplay.PetForSpecies(PET))
        assert.equal(2, reads)
        for _, event in ipairs({ "COMPANION_LEARNED", "COMPANION_UNLEARNED", "PET_JOURNAL_PET_DELETED" }) do
          wow.FireEvent(event)
          RingDisplay.PetForSpecies(PET)
        end
        assert.equal(5, reads)
        assert.same({}, wow.blocked)
      end)
    end)
  end)

  describe("collection slices in the ring (spec 015 T2, AC9)", function()
    local MOUNT, PET, TOY = 7, 40, 54452
    before_each(function()
      wow.mounts[MOUNT] = { name = "Swift Palomino", spellID = 23227, icon = 3001, isUsable = true,
        isCollected = true }
      wow.petSpecies[PET] = { name = "Bombay Cat", icon = 3002 }
      wow.pets = { { guid = "BattlePet-0-A", speciesID = PET } }
      wow.toys[TOY] = { name = "Toy Train Set", icon = 3003, owned = true }
    end)

    it("entries hold the saved kind/id for every kind, not the secure action", function()
      local ring = NewRing("1", {
        { kind = "mount", id = MOUNT }, { kind = "pet", id = PET }, { kind = "toy", id = TOY },
        { kind = "item", id = BREAD }, { kind = "spell", id = HEAL }, { kind = "pet", id = 41 },
      })
      assert.same({
        { kind = "mount", id = MOUNT }, { kind = "pet", id = PET }, { kind = "toy", id = TOY },
        { kind = "item", id = BREAD }, { kind = "spell", id = HEAL }, { kind = "pet", id = 41 },
      }, ring.display.entries)
      assert.equal(6, ring.display.count)
    end)

    it("ButtonEntries reads slice-N-kind / slice-N-id, not slice-N-type / value", function()
      local ring = NewRing("1", { { kind = "mount", id = MOUNT } })
      ring.button:SetAttribute("slice-1-type", "item")
      ring.button:SetAttribute("slice-1-value", "item:999")
      assert.is_true(RingDisplay.Layout(ring))
      assert.same({ kind = "mount", id = MOUNT }, ring.display.entries[1])
      ring.button:SetAttribute("slice-1-kind", 5)
      ring.button:SetAttribute("slice-1-id", "x")
      assert.is_true(RingDisplay.Layout(ring))
      assert.same({}, ring.display.entries[1])
      assert.has_no.errors(function() RingDisplay.Update(ring) end)
      assert.is_nil(ring.display.infos[1])
    end)

    it("infos and labels show the mount, pet and toy names and icons", function()
      local ring = NewRing("1", {
        { kind = "mount", id = MOUNT }, { kind = "pet", id = PET }, { kind = "toy", id = TOY },
        { kind = "pet", id = 41 },
      })
      RingDisplay.Update(ring)
      local d = ring.display
      local names = {}
      for i = 1, 4 do names[i] = d.infos[i].name end
      assert.same({ "Swift Palomino", "Bombay Cat", "Toy Train Set", "pet:41" }, names)
      local labels = LabelTexts(d)
      assert.same({ "Swift Palomino", "Bombay Cat", "Toy Train Set", "pet:41" },
        { labels[1], labels[2], labels[3], labels[4] })
      assert.equal(3001, d.slices[1].icon:GetTexture())
      assert.equal(3002, d.slices[2].icon:GetTexture())
      assert.equal(3003, d.slices[3].icon:GetTexture())
      assert.is_false(d.slices[1].greyed)
      assert.is_true(d.slices[4].greyed) -- no owned pet of species 41
      assert.same({}, wow.collectionWrites)
    end)
  end)

  describe("ReadCooldown", function()
    it("applies the GCD rule", function()
      local R = RingDisplay.ReadCooldown
      assert.same({ 5, 30, true, false }, { R(5, 30, true) })
      assert.same({ 5, 1.5, false, false }, { R(5, 1.5, true) })        -- no field: <= 1.5 s is the GCD
      assert.same({ 5, 1.6, true, false }, { R(5, 1.6, true) })
      assert.same({ 5, 1.5, false, false }, { R(5, 1.5, true, true, true) })
      assert.same({ 5, 1, true, false }, { R(5, 1, true, true, false) }) -- the field wins over the length
      assert.same({ 5, 30, false, false }, { R(5, 30, true, true, true) })
      assert.same({ nil, nil, false, false }, { R(0, 0, true) })
      assert.same({ nil, nil, false, false }, { R(5, 30, false) })
      assert.same({ nil, nil, false, false }, { R(5, 30, 0) })
      assert.same({ nil, nil, false, false }, { R(5, 30, true, false) })
      assert.same({ nil, nil, false, false }, { R(nil, nil) })
    end)
  end)

  describe("Ring without RingDisplay", function()
    it("still opens and uses", function()
      ns.RingDisplay = nil
      local ring = Ring.New({ id = "1", slices = {} })
      assert.is_nil(ring.display)
      assert.is_true(ring:SetSlices(THREE))
      Tap()
      assert.is_true(ring:IsOpen())
      AimAt(2)
      Tap()
      assert.same("spell", wow.secureActions[1].type)
      assert.is_false(ring:IsOpen())
    end)
  end)
end)
