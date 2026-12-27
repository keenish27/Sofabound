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
    return wow.RunClickCommand(name or "SofaboundRing1")
  end

  -- Opens the ring in Press A mode (spec 043), so A can use what's aimed. The setting only changes out of
  -- combat.
  local function OpenPressA()
    local combat = wow.inCombat
    wow.inCombat = false
    assert.is_true(Ring.SetPressEnabled(true))
    wow.inCombat = combat
    Tap()
    assert.is_true(Ring.IsPressOpen())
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
        local hint = ring.display.hint
        local isHint = frame == hint or frame:GetParent() == hint
        assert.equal(isHint and "SmartNavigationIgnoredTemplate"
          or frame.frameType == "Cooldown" and "CooldownFrameTemplate" or nil, frame.template)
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

    it("highlights the same slice A uses (or none for both), sweep, N = 1..8", function()
      local ring = NewRing("1")
      for n = 1, 8 do
        local slices = {}
        for i = 1, n do slices[i] = { kind = "item", id = 1000 + i } end
        assert.is_true(ring:SetSlices(slices))
        for step = 0, 47 do
          Center()
          OpenPressA()
          Aim(step * 2 * math.pi / 48 + 0.01)
          wow.AdvanceTime(0.02)
          local lit = Highlighted(ring.display)
          assert.is_true(#lit <= 1)
          wow.secureActions = {}
          wow.PressKey("PAD1")
          if lit[1] then
            assert.equal(1, #wow.secureActions)
            assert.equal("item:" .. (1000 + lit[1]), wow.secureActions[1].value)
          else
            -- An empty slot (past n): no highlight, and A uses nothing (spec 010).
            assert.same({}, wow.secureActions, "n=" .. n .. " step=" .. step)
            Tap()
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

  -- Spec 026 T3 (AC10): while a flick holds a stick direction, the highlight shows the slot the
  -- release will use (the header's flick-aim, through Ring.GetFlickAim); otherwise the live stick.
  describe("sounds and the grey highlight (spec 045)", function()
    local NAMES = { [370991] = "open", [370996] = "highlight", [371001] = "close" }

    -- The sounds played since the last call, by name.
    local function Heard()
      local list = {}
      for i, sound in ipairs(wow.sounds) do list[i] = NAMES[sound.id] or sound.id end
      wow.sounds = {}
      return list
    end
    local function Poll() wow.RunOnUpdate(RingDisplay.HIGHLIGHT_POLL) end
    local function PointAt(slot)
      AimAt(slot)
      Poll()
    end

    before_each(function() Center() end)
    after_each(function()
      assert.same({}, wow.errors)
      assert.same({}, wow.blocked)
    end)

    for _, combat in ipairs({ false, true }) do
      it("opening and closing play one sound each, combat = " .. tostring(combat), function()
        local ring = NewRing("1", THREE)
        local ways = {
          ["a used slice"] = function()
            PointAt(2)
            assert.same({ "highlight" }, Heard())
            wow.PressKey("PAD1")
            assert.equal(1, #wow.secureActions)
          end,
          B = function() wow.PressKey("PAD2") end,
          ["a second tap"] = function() Tap() end,
        }
        if not combat then -- both refuse in combat
          ways.CloseAll = function() Ring.CloseAll() end
          ways.SetSlices = function() ring:SetSlices(THREE) end
        end
        assert.same({}, Heard())
        for way, Close in pairs(ways) do
          Center()
          wow.inCombat = combat
          OpenPressA()
          Poll()
          assert.same({ "open" }, Heard(), way)
          Close()
          assert.is_false(ring:IsOpen(), way)
          assert.same({ "close" }, Heard(), way)
          wow.inCombat = false
        end
      end)
    end

    it("opening another ring plays the close and the open sound once each", function()
      NewRing("1", THREE)
      NewRing("Food", THREE)
      Tap()
      Heard()
      Tap("SofaboundRingFood")
      local heard = Heard()
      table.sort(heard)
      assert.same({ "close", "open" }, heard)
    end)

    it("a slice plays once each time it lights up, greyed or not; an empty slot and the center don't", function()
      wow.items[POTION].count = 0 -- slot 3 is greyed
      local ring = NewRing("1", THREE)
      Tap()
      Heard()
      for _, slot in ipairs({ 1, 3, 1 }) do
        PointAt(slot)
        Poll()
        Poll()
        assert.same({ slot }, Highlighted(ring.display))
        assert.same({ "highlight" }, Heard())
      end
      PointAt(6)
      assert.same({}, Heard())
      Center()
      Poll()
      assert.same({}, Heard())
      PointAt(1)
      assert.same({ "highlight" }, Heard())
    end)

    it("in Press A, a slice that stays lit after the stick is let go plays nothing more", function()
      local ring = NewRing("1", THREE)
      OpenPressA()
      Heard()
      AimAt(3)
      wow.KeyDown("PADRSTICKRIGHT")
      Poll()
      assert.same({ "highlight" }, Heard())
      Center()
      wow.ReleaseKey("PADRSTICKRIGHT")
      Poll()
      Poll()
      assert.same({ 3 }, Highlighted(ring.display))
      assert.same({}, Heard())
    end)

    it("a flyout opened, aimed and closed is silent", function()
      local ring = NewRing("1", THREE)
      RingDisplay.SetStyle(ring, "flyout")
      Tap()
      PointAt(2)
      assert.equal(2, ring.display.flyout.selected)
      wow.PressKey("PAD2")
      assert.is_false(ring:IsOpen())
      assert.same({}, Heard())
    end)

    it("a style change is silent, closed or open", function()
      local ring = NewRing("1", THREE)
      for _, open in ipairs({ false, true }) do
        if open then
          Tap()
          assert.same({ "open" }, Heard())
        end
        for _, style in ipairs({ "flyout", "ring" }) do
          assert.is_true(RingDisplay.SetStyle(ring, style))
          assert.same({}, Heard())
        end
      end
      Tap()
      assert.same({ "close" }, Heard())
      Tap()
      assert.same({ "open" }, Heard())
    end)

    for _, from in ipairs({ "ring", "flyout" }) do
      it("a failed change from an open " .. from .. " is silent, and later sounds still play", function()
        local ring = NewRing("1", THREE)
        RingDisplay.SetStyle(ring, from)
        Tap()
        Heard()
        local display = ring.display
        local new = from == "ring" and display.flyout.root or display.overlay
        local show = new.Show
        new.Show = function(self) -- raises after its work, so both displays' scripts run
          new.Show = nil
          show(self)
          error("boom")
        end
        assert.is_false((pcall(RingDisplay.SetStyle, ring, from == "ring" and "flyout" or "ring")))
        assert.equal(from, display.style)
        assert.same({}, Heard())
        wow.PressKey("PAD2")
        RingDisplay.SetStyle(ring, "ring")
        Heard()
        Tap()
        Tap()
        assert.same({ "open", "close" }, Heard())
      end)
    end

    it("loading with rings in both styles is silent", function()
      ns = wow.LoadAndInit({ savedVariables = {
        SofaboundCharDB = { rings = { list = {
          { id = "1", slices = THREE, style = "ring" }, { id = "2", slices = THREE, style = "flyout" },
        } } },
      } })
      assert.equal("ring", ns.Rings.Get("1").display.style)
      assert.equal("flyout", ns.Rings.Get("2").display.style)
      assert.same({}, wow.sounds)
    end)

    local BROKEN = {
      ["no PlaySound"] = function() _G.PlaySound = nil end,
      ["PlaySound not a function"] = function() _G.PlaySound = "x" end,
      ["PlaySound raising"] = function() _G.PlaySound = function() error("no sound") end end,
      ["no SOUNDKIT"] = function() _G.SOUNDKIT = nil end,
      ["an empty SOUNDKIT"] = function() _G.SOUNDKIT = {} end,
      ["no open sound"] = function() SOUNDKIT.GAMEPAD_RADIAL_MENU_OPEN = nil end,
      ["no highlight sound"] = function() SOUNDKIT.GAMEPAD_RADIAL_MENU_HIGHLIGHT = nil end,
      ["no close sound"] = function() SOUNDKIT.GAMEPAD_RADIAL_MENU_CLOSE = nil end,
    }
    for name, Break in pairs(BROKEN) do
      for _, combat in ipairs({ false, true }) do
        it("a ring works with " .. name .. ", combat = " .. tostring(combat), function()
          local ring = NewRing("1", THREE)
          Break()
          wow.inCombat = combat
          OpenPressA()
          PointAt(2)
          assert.same({ 2 }, Highlighted(ring.display))
          wow.PressKey("PAD1")
          assert.equal(HEAL, wow.secureActions[1].value)
          assert.is_false(ring:IsOpen())
        end)
      end
    end

    it("with the art, the lit highlight is grey exactly while its slice is", function()
      KnowAll()
      wow.items[POTION].count = 0
      local ring = NewRing("1", THREE)
      local slices = ring.display.slices
      wow.inCombat = true
      Tap()
      PointAt(3)
      assert.is_true(slices[3].highlight:IsDesaturated())
      PointAt(1)
      assert.is_false(slices[1].highlight:IsDesaturated())
      Heard()
      for _, count in ipairs({ 0, 5 }) do
        wow.items[BREAD].count = count
        RingDisplay.Update(ring)
        assert.same({ 1 }, Highlighted(ring.display))
        assert.equal(count == 0, slices[1].highlight:IsDesaturated())
      end
      assert.same({}, Heard())
    end)

    it("without the art, the highlight is never desaturated", function()
      wow.items[POTION].count = 0
      local ring = NewRing("1", THREE)
      local highlight = ring.display.slices[3].highlight
      highlight.SetDesaturated = function() error("called") end
      Tap()
      PointAt(3)
      RingDisplay.Update(ring)
      assert.is_true(ring.display.slices[3].greyed)
      assert.is_true(highlight:IsShown())
    end)
  end)

  describe("flick aim (spec 026 AC10)", function()
    local function Push(key) assert.is_true(wow.KeyDown(key)) end
    local function Release(key) assert.is_true(wow.ReleaseKey(key)) end
    local function Poll() wow.RunOnUpdate(RingDisplay.HIGHLIGHT_POLL) end

    before_each(function()
      assert.is_true(Ring.SetFlickEnabled(true))
    end)
    after_each(function()
      assert.same({}, wow.blocked)
      assert.same({}, wow.errors)
    end)

    for _, combat in ipairs({ false, true }) do
      it("a held direction keeps the highlight on flick-aim while the stick moves, combat = "
        .. tostring(combat), function()
        local ring = NewRing("1", THREE)
        wow.inCombat = combat
        Center()
        Tap()
        local display = ring.display
        AimAt(3)
        Push("PADRSTICKRIGHT") -- marks the key and remembers slot 3
        assert.equal(3, Ring.GetFlickAim())
        Poll()
        assert.same({ 3 }, Highlighted(display))
        AimAt(2) -- no key event: flick-aim stays 3
        Poll()
        assert.same({ 3 }, Highlighted(display))
        assert.equal(3, RingDisplay.AimedSlot())
        Center() -- a lost release: the key stays marked
        Poll()
        assert.same({ 3 }, Highlighted(display))
        assert.is_true(ring:IsOpen())
      end)
    end

    it("follows the live stick with no key marked, and again once the key is released", function()
      local ring = NewRing("1", THREE)
      Center()
      Tap()
      local display = ring.display
      AimAt(1)
      Poll()
      assert.same({ 1 }, Highlighted(display))
      AimAt(2)
      Poll()
      assert.same({ 2 }, Highlighted(display))
      -- Push toward slot 2, then a repeated DOWN (diagonal from the second key) moves the aim.
      Push("PADRSTICKUP")
      AimAt(3)
      Push("PADRSTICKRIGHT")
      Poll()
      assert.same({ 3 }, Highlighted(display))
      -- Releases with the stick still out cancel and unmark: the live stick again.
      Release("PADRSTICKUP")
      Release("PADRSTICKRIGHT")
      assert.is_nil(Ring.GetFlickAim())
      AimAt(1)
      Poll()
      assert.same({ 1 }, Highlighted(display))
      assert.is_true(ring:IsOpen())
    end)

    it("a remembered empty slot shows no highlight, even with the live stick on an entry", function()
      local ring = NewRing("1", THREE)
      Center()
      Tap()
      AimAt(6)
      Push("PADRSTICKLEFT")
      assert.equal(6, Ring.GetFlickAim())
      AimAt(2)
      Poll()
      assert.same({}, Highlighted(ring.display))
      assert.is_nil(ring.display.selected)
    end)

    it("after the ring closes, the next opening follows the live stick", function()
      local ring = NewRing("1", THREE)
      Center()
      Tap()
      AimAt(3)
      Push("PADRSTICKRIGHT")
      Poll()
      assert.same({ 3 }, Highlighted(ring.display))
      wow.PressKey("PAD2")
      assert.is_false(ring:IsOpen())
      AimAt(1)
      Tap()
      assert.is_true(ring:IsOpen())
      assert.is_nil(Ring.GetFlickAim())
      Poll()
      assert.same({ 1 }, Highlighted(ring.display))
    end)

    it("the highlight is what the release uses", function()
      local ring = NewRing("1", THREE)
      Center()
      Tap()
      AimAt(3)
      Push("PADRSTICKRIGHT")
      AimAt(2)
      Poll()
      assert.same({ 3 }, Highlighted(ring.display))
      wow.secureActions = {}
      Center()
      Release("PADRSTICKRIGHT")
      assert.equal(1, #wow.secureActions)
      assert.equal("item:" .. POTION, wow.secureActions[1].value)
      assert.is_false(ring:IsOpen())
    end)

    for _, combat in ipairs({ false, true }) do
      it("display updates write no attribute, combat = " .. tostring(combat), function()
        local ring = NewRing("1", THREE)
        wow.inCombat = combat
        Center()
        Tap()
        AimAt(3)
        Push("PADRSTICKRIGHT")
        local header = Ring.GetHeader()
        local before = {
          CopyAttributes(ring.button), CopyAttributes(ring.frame), CopyAttributes(header),
          CopyAttributes(_G[Ring.FLICK_NAMES.KeyUp]), CopyAttributes(_G[Ring.FLICK_NAMES.KeyDown]),
          CopyAttributes(_G[Ring.FLICK_NAMES.KeyLeft]), CopyAttributes(_G[Ring.FLICK_NAMES.KeyRight]),
        }
        for s = 1, 8 do
          AimAt(s)
          Poll()
          RingDisplay.Update(ring)
        end
        Center()
        Poll()
        assert.same(before, {
          CopyAttributes(ring.button), CopyAttributes(ring.frame), CopyAttributes(header),
          CopyAttributes(_G[Ring.FLICK_NAMES.KeyUp]), CopyAttributes(_G[Ring.FLICK_NAMES.KeyDown]),
          CopyAttributes(_G[Ring.FLICK_NAMES.KeyLeft]), CopyAttributes(_G[Ring.FLICK_NAMES.KeyRight]),
        })
        assert.same({ 3 }, Highlighted(ring.display))
      end)
    end

    describe("AimedSlot's fallback to the live stick", function()
      local real
      before_each(function() real = Ring.GetFlickAim end)
      after_each(function() Ring.GetFlickAim = real end)

      local cases = {
        missing = false,
        ["not a function"] = "3",
        raising = function() error("boom") end,
        string = function() return "3" end,
        zero = function() return 0 end,
        nine = function() return 9 end,
        fraction = function() return 2.5 end,
        negative = function() return -1 end,
        nan = function() return 0 / 0 end,
        huge = function() return math.huge end,
        table = function() return { 3 } end,
        boolean = function() return true end,
      }
      for name, fake in pairs(cases) do
        it(name .. ": the live stick, nothing raised", function()
          local ring = NewRing("1", THREE)
          Center()
          Tap()
          AimAt(3)
          Push("PADRSTICKRIGHT") -- a real flick-aim of 3, which the fake hides
          Ring.GetFlickAim = fake or nil
          AimAt(2)
          assert.equal(2, RingDisplay.AimedSlot())
          Poll()
          assert.same({ 2 }, Highlighted(ring.display))
          Center()
          assert.is_nil(RingDisplay.AimedSlot())
        end)
      end

      it("a secret result: the live stick, never compared", function()
        NewRing("1", THREE)
        Center()
        Tap()
        Ring.GetFlickAim = function() return 4 end
        _G.issecretvalue = function(value) return value == 4 end
        AimAt(2)
        assert.equal(2, RingDisplay.AimedSlot())
        _G.issecretvalue = nil
      end)

      it("is looked up at call time: a function set after loading is used", function()
        local ring = NewRing("1", THREE)
        Center()
        Tap()
        Ring.GetFlickAim = function() return 1 end
        AimAt(2)
        Poll()
        assert.same({ 1 }, Highlighted(ring.display))
      end)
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

    it("a worn item (client count 1, none in bags) shows 1 and isn't greyed (spec 031 AC5)", function()
      wow.items[777] = { name = "Charm", icon = 9, spell = true, equipLoc = "INVTYPE_TRINKET", count = 1 }
      wow.inventory[13] = 777
      local info = RingDisplay.EntryInfo({ kind = "item", id = 777 })
      assert.equal(1, info.count)
      assert.is_false(RingDisplay.IsGreyed(info))
      greyRings = greyRings + 1
      local ring = NewRing("G" .. greyRings, { { kind = "item", id = 777 } })
      assert.is_false(ring.display.slices[1].greyed)
      assert.equal("1", ring.display.slices[1].count:GetText())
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

    it("a secret cooldown with no duration object doesn't raise and clears the swipe; only the spell greys", function()
      local SECRET = setmetatable({}, { __tostring = function() return "<secret>" end })
      _G.issecretvalue = function(value) return value == SECRET end
      wow.spells[HEAL].cooldown = { startTime = SECRET, duration = SECRET, isEnabled = true, isActive = true,
        modRate = SECRET, isOnGCD = false }
      wow.items[POTION].cooldown = { start = SECRET, duration = SECRET, enable = true }
      local ring = NewRing("1", THREE)
      wow.inCombat = true
      assert.has_no.errors(function() RingDisplay.Update(ring) end)
      local slices = ring.display.slices
      assert.is_true(slices[2].greyed)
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
        assert.same({ "Swift Palomino", 23227, 3001, true, true, false, false },
          { RingDisplay.MountInfo(MOUNT) })
        wow.mounts[MOUNT].isActive = true
        assert.is_true((select(7, RingDisplay.MountInfo(MOUNT))))
        -- A secret flag isn't active: it must never decide to dismount.
        local secret = {}
        wow.mounts[MOUNT].isActive = nil
        _G.issecretvalue = function(v) return v == secret end
        local original = C_MountJournal.GetMountInfoByID
        rawset(C_MountJournal, "GetMountInfoByID", function(id)
          local r = { original(id) }
          r[4] = secret
          return unpack(r, 1, 13)
        end)
        assert.is_false((select(7, RingDisplay.MountInfo(MOUNT))))
        rawset(C_MountJournal, "GetMountInfoByID", original)
        _G.issecretvalue = nil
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

  describe("emote slices (spec 030 T1, AC8)", function()
    before_each(function()
      wow.InstallEmotes()
      ns.RingEmotes.ResetCache()
    end)

    after_each(function()
      ns.RingEmotes.ResetCache()
    end)

    it("EntryInfo gives the name, the emote icon and never-greyed fields", function()
      local info = RingDisplay.EntryInfo({ kind = "emote", id = "DANCE" })
      assert.same({
        kind = "emote", id = "DANCE", name = "Dance", displayName = "Dance", icon = 3750314,
        known = true, usable = true, onCooldown = false, cooldownSecret = false,
      }, info)
      assert.is_false(RingDisplay.IsGreyed(info))
    end)

    it("EntryInfo uses the fallback name for a token Blizzard doesn't list", function()
      assert.equal("Gone", RingDisplay.EntryInfo({ kind = "emote", id = "GONE" }).name)
    end)

    it("EntryInfo is nil for an invalid token and without RingEmotes", function()
      for _, id in ipairs({ "dance", "", 5, string.rep("A", 33), true }) do
        assert.is_nil(RingDisplay.EntryInfo({ kind = "emote", id = id }), tostring(id))
      end
      assert.is_nil(RingDisplay.EntryInfo({ kind = "emote" }))
      local saved = ns.RingEmotes
      ns.RingEmotes = nil
      assert.is_nil(RingDisplay.EntryInfo({ kind = "emote", id = "DANCE" }))
      ns.RingEmotes = saved
      assert.is_nil(RingDisplay.EntryInfo({ kind = "item", id = "DANCE" }))
    end)

    it("a ring built from attributes keeps the string ID and draws the emote like any entry", function()
      local ring = NewRing("1", { { kind = "item", id = BREAD } })
      local b = ring.button
      b:SetAttribute("slice-count", 2)
      b:SetAttribute("slice-1-kind", "emote")
      b:SetAttribute("slice-1-id", "DANCE")
      b:SetAttribute("slice-2-kind", "item")
      b:SetAttribute("slice-2-id", BREAD)
      assert.is_true(RingDisplay.Layout(ring))
      assert.same({ { kind = "emote", id = "DANCE" }, { kind = "item", id = BREAD } },
        ring.display.entries)
      RingDisplay.Update(ring)
      local d = ring.display
      assert.equal("Dance", d.infos[1].name)
      assert.equal(3750314, d.slices[1].icon:GetTexture())
      assert.is_false(d.slices[1].greyed)
    end)

    -- Spec 030 T2: Ring.SetSlices now writes emote slices to the button.
    it("a ring built by SetSlices shows the emote's icon and name, never greyed, in and out of combat (T2)",
      function()
      local ring = NewRing("1", { { kind = "emote", id = "DANCE" }, { kind = "item", id = BREAD },
        { kind = "emote", id = "GONE" } })
      assert.same({ { kind = "emote", id = "DANCE" }, { kind = "item", id = BREAD }, { kind = "emote", id = "GONE" } },
        ring.display.entries)
      for _, combat in ipairs({ false, true }) do
        wow.inCombat = combat
        RingDisplay.Update(ring)
        local d = ring.display
        assert.same({ "Dance", "Gone" }, { d.infos[1].name, d.infos[3].name })
        local labels = LabelTexts(d)
        assert.same({ "Dance", "Gone" }, { labels[1], labels[3] })
        for _, i in ipairs({ 1, 3 }) do
          assert.equal(3750314, d.slices[i].icon:GetTexture())
          assert.is_false(d.slices[i].greyed)
        end
      end
      assert.same({}, wow.errors)
    end)
  end)

  describe("macro slices (spec 042 T1, AC9)", function()
    local QUESTION = 134400

    before_each(function()
      wow.InstallMacros()
      wow.macros.account = {
        { name = "Heal", icon = 11, body = "/heal" },
        { name = "Mystery", icon = QUESTION, body = "/dance" },
        { name = "Open", icon = 12, body = "/click SofaboundRing1" },
      }
      wow.macros.character = { { name = "Heal", icon = 13, body = "/heal" } }
    end)

    it("EntryInfo gives a working macro's names and icon", function()
      local info = RingDisplay.EntryInfo({ kind = "macro", id = "account:Heal" })
      assert.same({
        kind = "macro", id = "account:Heal", name = "Heal", displayName = "Heal (General)", icon = 11,
        known = true, usable = true, missing = false, onCooldown = false, cooldownSecret = false,
      }, info)
      assert.is_false(RingDisplay.IsGreyed(info))
      local mystery = RingDisplay.EntryInfo({ kind = "macro", id = "account:Mystery" })
      assert.equal(QUESTION, mystery.icon)
      assert.is_false(RingDisplay.IsGreyed(mystery))
    end)

    it("EntryInfo gives a missing macro, or one that now opens a ring, its plain name, greyed", function()
      for _, name in ipairs({ "Gone", "Open" }) do
        local info = RingDisplay.EntryInfo({ kind = "macro", id = "account:" .. name })
        assert.same({
          kind = "macro", id = "account:" .. name, name = name, displayName = name,
          icon = RingDisplay.QUESTION_MARK, known = false, usable = false, missing = true,
          onCooldown = false, cooldownSecret = false,
        }, info)
        assert.is_true(RingDisplay.IsGreyed(info))
      end
      ns.RingMacros = nil
      assert.is_true(RingDisplay.EntryInfo({ kind = "macro", id = "account:Heal" }).missing)
    end)

    it("EntryInfo is nil for a malformed ID", function()
      for _, id in ipairs({ "Heal", "account:", 5, "" }) do
        assert.is_nil(RingDisplay.EntryInfo({ kind = "macro", id = id }), tostring(id))
      end
      assert.is_nil(RingDisplay.EntryInfo({ kind = "macro" }))
    end)

    it("a ring built from attributes keeps the string ID and draws the macro, in combat too", function()
      local ring = NewRing("1", { { kind = "item", id = BREAD } })
      local b = ring.button
      b:SetAttribute("slice-count", 2)
      for i, id in ipairs({ "account:Heal", "account:Gone" }) do
        b:SetAttribute("slice-" .. i .. "-kind", "macro")
        b:SetAttribute("slice-" .. i .. "-id", id)
      end
      assert.is_true(RingDisplay.Layout(ring))
      assert.same({ { kind = "macro", id = "account:Heal" }, { kind = "macro", id = "account:Gone" } },
        ring.display.entries)
      for _, combat in ipairs({ false, true }) do
        wow.inCombat = combat
        RingDisplay.Update(ring)
        local d = ring.display
        local labels = LabelTexts(d)
        assert.same({ "Heal (General)", "Gone" }, { labels[1], labels[2] })
        assert.same({ 11, RingDisplay.QUESTION_MARK },
          { d.slices[1].icon:GetTexture(), d.slices[2].icon:GetTexture() })
        assert.same({ false, true }, { d.slices[1].greyed, d.slices[2].greyed })
        assert.is_false(d.slices[1].count:IsShown())
      end
      assert.same({}, wow.errors)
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

  describe("spell cooldowns with secret times (spec 044)", function()
    local MOUSE, TRAIN = 40, 54452 -- a pet species and a toy
    local STYLES = { "ring", "flyout" }

    -- A value that raises if it's compared with its like, ordered, calculated with, joined or read.
    local guard = {}
    for _, event in ipairs({ "__eq", "__lt", "__le", "__add", "__sub", "__mul", "__div", "__mod", "__unm",
      "__concat", "__index", "__newindex", "__call" }) do
      guard[event] = function() error("a guarded value was used: " .. event) end
    end
    local function Guarded() return setmetatable({}, guard) end
    local START, DURATION, RATE, OBJECT

    -- `flag` (a boolean) reads as secret too, so an unguarded comparison would still match it.
    local function MakeSecret(flag)
      _G.issecretvalue = function(value)
        return rawequal(value, START) or rawequal(value, DURATION) or rawequal(value, RATE)
          or (flag ~= nil and rawequal(value, flag))
      end
    end
    local function SecretCooldown(isActive, isOnGCD)
      return { startTime = START, duration = DURATION, modRate = RATE, isEnabled = true, isActive = isActive,
        isOnGCD = isOnGCD }
    end
    local function PlainCooldown(isActive, isOnGCD)
      return { startTime = 50, duration = 8, modRate = 1, isEnabled = true, isActive = isActive, isOnGCD = isOnGCD }
    end

    local made = 0
    -- A ring in `style`, and its drawn entries.
    local function StyledRing(style, slices)
      made = made + 1
      local ring = NewRing("S" .. made, slices)
      assert.is_true(RingDisplay.SetStyle(ring, style))
      assert.equal(style, ring.display.style)
      RingDisplay.Update(ring) -- a closed flyout isn't drawn by SetStyle
      return ring, style == "flyout" and ring.display.flyout.entries or ring.display.slices
    end
    local function Open() Tap("SofaboundRingS" .. made) end
    local function CountCalls(name)
      local calls, real = {}, _G.C_Spell[name]
      _G.C_Spell[name] = function(...)
        calls[#calls + 1] = { ... }
        return real(...)
      end
      return calls
    end

    before_each(function()
      START, DURATION, RATE, OBJECT = Guarded(), Guarded(), Guarded(), Guarded()
      MakeSecret()
      wow.spells[HEAL].cooldownObject = OBJECT
      Center()
    end)
    after_each(function()
      assert.same({}, wow.errors)
      assert.same({}, wow.blocked)
    end)

    it("hands the spell's own duration object to the cooldown frame, in combat (AC1)", function()
      wow.spells[HEAL].cooldown = SecretCooldown(true, false)
      for _, style in ipairs(STYLES) do
        wow.inCombat = false
        local _, slices = StyledRing(style, { { kind = "spell", id = HEAL } })
        wow.inCombat = true
        local calls = CountCalls("GetSpellCooldownDuration")
        Open()
        local cooldown = slices[1].cooldown
        assert.is_true(rawequal(OBJECT, cooldown.cooldown.object), style)
        assert.is_true(cooldown:IsShown(), style)
        assert.is_true(slices[1].greyed, style)
        assert.equal(2, #cooldown.cooldownCalls[#cooldown.cooldownCalls], style) -- the object only
        assert.is_true(#calls >= 1)
        for _, args in ipairs(calls) do assert.same({ HEAL }, args) end -- ignoreGCD left at its default
      end
    end)

    it("greys only for a plain isActive true with a plain isOnGCD false (AC2)", function()
      local secret = "secret"
      local FLAGS = { true, false, "missing", secret }
      for _, style in ipairs(STYLES) do
        for _, active in ipairs(FLAGS) do
          for _, gcd in ipairs(FLAGS) do
            local label = style .. " " .. tostring(active) .. " " .. tostring(gcd)
            -- The secret flags hold the values that would grey if they were read.
            local isActive, isOnGCD = active, gcd
            if active == "missing" then isActive = nil elseif active == secret then isActive = true end
            if gcd == "missing" then isOnGCD = nil elseif gcd == secret then isOnGCD = false end
            local hidden
            if active == secret then hidden = true elseif gcd == secret then hidden = false end
            MakeSecret(hidden)
            wow.spells[HEAL].cooldown = SecretCooldown(isActive, isOnGCD)
            local _, slices = StyledRing(style, { { kind = "spell", id = HEAL } })
            assert.equal(active == true and gcd == false, slices[1].greyed, label)
            if active == false and gcd ~= secret then
              assert.is_nil(slices[1].cooldown.cooldown, label)
            else
              assert.is_true(rawequal(OBJECT, slices[1].cooldown.cooldown.object), label)
            end
          end
        end
      end
    end)

    it("clears an earlier swipe quietly when the object can't be had or shown, and still greys (AC3)", function()
      local BREAKS = {
        ["no API"] = function() _G.C_Spell.GetSpellCooldownDuration = nil end,
        ["the API raises"] = function() _G.C_Spell.GetSpellCooldownDuration = function() error("boom") end end,
        ["no object"] = function() _G.C_Spell.GetSpellCooldownDuration = function() end end,
        ["no method"] = function(cooldown) cooldown.SetCooldownFromDurationObject = false end,
        ["the method raises"] = function(cooldown)
          cooldown.SetCooldownFromDurationObject = function() error("boom") end
        end,
      }
      local realAPI = _G.C_Spell.GetSpellCooldownDuration
      for _, style in ipairs(STYLES) do
        for label, Break in pairs(BREAKS) do
          _G.C_Spell.GetSpellCooldownDuration = realAPI
          wow.inCombat = false
          wow.spells[HEAL].cooldown = SecretCooldown(true, false)
          local ring, slices = StyledRing(style, { { kind = "spell", id = HEAL } })
          assert.is_table(slices[1].cooldown.cooldown, label)
          wow.inCombat = true
          Break(slices[1].cooldown)
          assert.has_no.errors(function() RingDisplay.Update(ring) end)
          assert.is_nil(slices[1].cooldown.cooldown, label)
          assert.is_false(slices[1].cooldown:IsShown(), label)
          assert.is_true(slices[1].greyed, label)
          wow.spells[HEAL].cooldown = SecretCooldown(true, true)
          RingDisplay.Update(ring)
          assert.is_false(slices[1].greyed, label)
        end
      end
    end)

    it("items, toys and pets show no swipe and no grey, and ask for no duration object (AC4)", function()
      wow.items[POTION].cooldown = { start = START, duration = DURATION, enable = true }
      wow.items[TRAIN] = { cooldown = { start = START, duration = DURATION, enable = true } }
      wow.toys[TRAIN] = { name = "Toy Train Set", icon = 3003, owned = true }
      wow.petSpecies[MOUSE] = { name = "Mouse", icon = 3002 }
      wow.pets = { { guid = "BattlePet-0-A", speciesID = MOUSE,
        cooldown = { start = START, duration = DURATION, enable = 1 } } }
      RingDisplay.ResetPetCache()
      local calls = CountCalls("GetSpellCooldownDuration")
      for _, style in ipairs(STYLES) do
        local _, slices = StyledRing(style, { { kind = "item", id = POTION }, { kind = "toy", id = TRAIN },
          { kind = "pet", id = MOUSE } })
        Open()
        for i = 1, 3 do
          assert.is_nil(slices[i].cooldown.cooldown, style .. i)
          assert.is_false(slices[i].greyed, style .. i)
        end
      end
      assert.same({}, calls)
    end)

    for _, style in ipairs(STYLES) do
      for _, combat in ipairs({ false, true }) do
        for times, Cooldown in pairs({ readable = PlainCooldown, secret = SecretCooldown }) do
          it("with no event, a cooldown's end clears the open " .. style .. ", combat = " .. tostring(combat)
            .. ", " .. times .. " times (AC5)", function()
            wow.spells[HEAL].cooldown = Cooldown(true, false)
            local _, slices = StyledRing(style, { { kind = "item", id = BREAD }, { kind = "spell", id = HEAL } })
            wow.inCombat = combat
            Open()
            local heal = slices[2]
            local drawn = #heal.cooldown.cooldownCalls
            wow.RunOnUpdate(RingDisplay.CHANGE_POLL)
            wow.spells[HEAL].cooldown = Cooldown(nil, false)
            wow.RunOnUpdate(RingDisplay.CHANGE_POLL)
            wow.spells[HEAL].cooldown = Cooldown(false, false)
            MakeSecret(false) -- a secret false isn't an answer
            wow.RunOnUpdate(RingDisplay.CHANGE_POLL)
            assert.equal(drawn, #heal.cooldown.cooldownCalls)
            assert.is_true(heal.cooldown:IsShown())
            assert.is_true(heal.greyed)
            MakeSecret()
            wow.RunOnUpdate(0.1)
            assert.is_true(heal.greyed)
            wow.RunOnUpdate(0.1)
            assert.is_false(heal.greyed)
            assert.is_false(heal.cooldown:IsShown())
            assert.is_nil(heal.cooldown.cooldown)
            assert.equal(drawn + 1, #heal.cooldown.cooldownCalls)
            wow.RunOnUpdate(RingDisplay.CHANGE_POLL)
            assert.equal(drawn + 1, #heal.cooldown.cooldownCalls) -- redrawn once
          end)
        end
      end

      it("a " .. style .. " asks only while it's open and shows a spell's cooldown, on a timer from its opening (AC5)",
        function()
          wow.items[POTION].cooldown = { start = 100, duration = 60, enable = true }
          local ring = StyledRing(style, THREE)
          local calls = CountCalls("GetSpellCooldown")
          local function Polled(elapsed)
            local before = #calls
            wow.RunOnUpdate(elapsed)
            return #calls - before
          end
          Open()
          assert.equal(0, Polled(1)) -- only an item is on cooldown
          wow.spells[HEAL].cooldown = SecretCooldown(true, true)
          RingDisplay.Update(ring)
          assert.equal(1, Polled(0.2)) -- a global cooldown's swipe ends this way too
          assert.equal(0, Polled(0.15))
          wow.PressKey("PAD2")
          assert.is_false(ring:IsOpen())
          assert.equal(0, Polled(1))
          Open()
          assert.is_true(ring:IsOpen())
          assert.equal(0, Polled(0.15))
          assert.equal(1, Polled(0.05))
        end)
    end
  end)

  describe("a mount's state in an open ring, with no event (spec 044 F1)", function()
    local MOUNT = 7
    local mount

    before_each(function()
      wow.mounts[MOUNT] = { name = "Swift Palomino", spellID = 23227, icon = 3001, isUsable = true,
        isCollected = true }
      mount = wow.mounts[MOUNT]
      Center()
    end)
    after_each(function()
      assert.same({}, wow.errors)
      assert.same({}, wow.blocked)
    end)

    for _, style in ipairs({ "ring", "flyout" }) do
      -- An open ring in `style`: its mount slice, and Poll, which runs one check and returns how
      -- often it redrew.
      local function OpenStyled(combat)
        local ring = NewRing("1", { { kind = "item", id = BREAD }, { kind = "mount", id = MOUNT } })
        assert.is_true(RingDisplay.SetStyle(ring, style))
        assert.equal(style, ring.display.style)
        wow.inCombat = combat
        Tap()
        assert.is_true(ring:IsOpen())
        local slices = style == "flyout" and ring.display.flyout.entries or ring.display.slices
        local updates, real = 0, RingDisplay.Update
        RingDisplay.Update = function(...)
          updates = updates + 1
          return real(...)
        end
        local function Poll(elapsed)
          local before = updates
          wow.RunOnUpdate(elapsed or RingDisplay.CHANGE_POLL)
          return updates - before
        end
        return slices[2], Poll, ring
      end

      it("the " .. style .. " lights up a mount that becomes usable after combat, redrawn once", function()
        mount.isUsable = false
        local slice, Poll = OpenStyled(true)
        assert.is_true(slice.greyed)
        wow.inCombat = false
        assert.equal(0, Poll()) -- combat is over, but the game doesn't call it usable yet
        assert.is_true(slice.greyed)
        mount.isUsable = true
        assert.equal(0, Poll(0.1))
        assert.equal(1, Poll(0.1))
        assert.is_false(slice.greyed)
        assert.equal(0, Poll())
      end)

      it("the " .. style .. " greys a mount that becomes unusable in combat, writing no attribute", function()
        local slice, Poll, ring = OpenStyled(false)
        assert.is_false(slice.greyed)
        wow.inCombat, mount.isUsable = true, false
        local writes = 0
        for _, frame in ipairs(Tree(ring.frame, { ring.button })) do
          local real = frame.SetAttribute
          frame.SetAttribute = function(...)
            writes = writes + 1
            return real(...)
          end
        end
        assert.equal(1, Poll())
        assert.is_true(slice.greyed)
        assert.equal(0, Poll())
        assert.equal(0, writes)
      end)

      it("the " .. style .. " doesn't grey the ridden mount in combat, and greys it after a dismount", function()
        mount.isActive = true
        local slice, Poll = OpenStyled(false)
        wow.inCombat, mount.isUsable = true, false
        assert.equal(1, Poll())
        assert.is_false(slice.greyed)
        assert.equal(RingDisplay.ACTIVE_MOUNT_ICON, slice.icon:GetTexture())
        mount.isActive = false
        assert.equal(1, Poll())
        assert.is_true(slice.greyed)
        assert.equal(3001, slice.icon:GetTexture())
        assert.equal(0, Poll())
      end)

      it("the " .. style .. " keeps its look while a mount has no data", function()
        local slice, Poll = OpenStyled(true)
        mount.cached = false
        assert.equal(0, Poll())
        assert.is_false(slice.greyed)
        mount.cached, mount.isUsable = nil, false
        assert.equal(1, Poll())
        assert.is_true(slice.greyed)
      end)

      it("the " .. style .. " redraws at most once when a mount's flags turn secret", function()
        mount.isUsable = false
        local slice, Poll = OpenStyled(true)
        -- Raises if it's compared with its like, ordered or read.
        local function Raise() error("a secret was used") end
        local secret = setmetatable({}, { __eq = Raise, __lt = Raise, __le = Raise, __index = Raise })
        _G.issecretvalue = function(value) return rawequal(value, secret) end
        rawset(C_MountJournal, "GetMountInfoByID", function()
          return "Swift Palomino", 23227, 3001, secret, secret, 0, false, false, nil, false, true, MOUNT, false
        end)
        assert.equal(1, Poll())
        assert.is_false(slice.greyed) -- a secret flag never greys
        assert.equal(0, Poll())
        assert.equal(0, Poll())
      end)
    end
  end)

  -- Spec 023 T5. The flyout's own drawing is in ring_flyout_spec.lua.
  describe("switching between the ring and the flyout (spec 023 AC10)", function()
    local errorsAllowed

    local function InUse(ring)
      local display = ring.display
      local overlay, root = display.overlay:IsShown(), display.flyout and display.flyout.root:IsShown()
      if overlay and root then return "both" end
      return overlay and "ring" or root and "flyout" or "neither"
    end
    local function Poll() wow.RunOnUpdate(RingDisplay.HIGHLIGHT_POLL) end
    -- Aims at an entry and returns the one the display in use highlights.
    local function Lit(ring, slot)
      AimAt(slot)
      Poll()
      if ring.display.style == "flyout" then return ring.display.flyout.selected end
      return ring.display.selected
    end
    local function TakeErrors(count)
      assert.equal(count, #wow.errors)
      for _, err in ipairs(wow.errors) do assert.is_truthy(tostring(err):find("boom", 1, true)) end
      wow.errors = {}
    end
    local function LoadRings(main, style)
      ns = wow.LoadAndInit({ savedVariables = {
        SofaboundDB = { rings = { style = main } },
        SofaboundCharDB = { rings = { list = { { id = "1", slices = THREE, style = style } } } },
      } })
      Ring, RingMath, RingDisplay = ns.Ring, ns.RingMath, ns.RingDisplay
      Center()
      return ns.Rings.Get("1")
    end
    local function SetMain(style)
      SofaboundDB.rings.style = style
      ns.Rings.StyleChanged()
    end

    before_each(function()
      errorsAllowed = false
      Center()
    end)

    after_each(function()
      assert.same({}, wow.blocked)
      if not errorsAllowed then assert.same({}, wow.errors) end
    end)

    it("a new ring uses the ring display until SetStyle, and switches each way", function()
      local ring = NewRing("1", THREE)
      assert.equal("ring", InUse(ring))
      for _, style in ipairs({ "flyout", "ring", "flyout", "ring" }) do
        assert.is_true(RingDisplay.SetStyle(ring, style))
        assert.equal(style, InUse(ring))
        assert.equal(style, ring.display.style)
        Tap()
        assert.is_true(ring:IsOpen())
        assert.equal(style == "ring", ring.display.overlay:IsVisible())
        assert.equal(style == "flyout", ring.display.flyout.root:IsVisible())
        assert.equal(2, Lit(ring, 2))
        wow.PressKey("PAD2")
      end
    end)

    it("anything but flyout means ring", function()
      local ring = NewRing("1", THREE)
      for _, style in ipairs({ "Flyout", "default", 5, true, false }) do
        assert.is_true(RingDisplay.SetStyle(ring, "flyout"))
        assert.is_true(RingDisplay.SetStyle(ring, style))
        assert.equal("ring", InUse(ring))
      end
      assert.is_true(RingDisplay.SetStyle(ring, "flyout"))
      assert.is_true(RingDisplay.SetStyle(ring))
      assert.equal("ring", InUse(ring))
    end)

    for _, style in ipairs({ "ring", "flyout" }) do
      it("the same style again while open changes nothing: " .. style, function()
        local ring = NewRing("1", THREE)
        RingDisplay.SetStyle(ring, style)
        OpenPressA()
        assert.equal(2, Lit(ring, 2))
        -- Every frame's show and hide scripts, recorded and checked afterwards.
        local ran = {}
        for _, frame in ipairs({ ring.frame, ring.display.overlay, ring.display.flyout.root }) do
          for _, script in ipairs({ "OnShow", "OnHide" }) do
            frame:HookScript(script, function() ran[#ran + 1] = script end)
          end
        end
        local draws, real = 0, RingDisplay.Update
        RingDisplay.Update = function(...)
          draws = draws + 1
          return real(...)
        end
        local selected = style == "flyout" and ring.display.flyout.entries[2] or ring.display.slices[2]
        assert.is_true(RingDisplay.SetStyle(ring, style))
        assert.same({}, ran)
        assert.equal(0, draws)
        assert.is_true(selected.highlight:IsShown())
        assert.equal(style, InUse(ring))
        assert.is_true(ring:IsOpen())
        assert.equal(2, Lit(ring, 2))
        wow.secureActions = {}
        wow.PressKey("PAD1")
        assert.equal(222, wow.secureActions[1].value)
      end)
    end

    it("Default to the same style through Rings leaves the open ring alone", function()
      for _, style in ipairs({ "ring", "flyout" }) do
        local ring = LoadRings(style)
        Tap()
        assert.equal(2, Lit(ring, 2))
        assert.is_true((ns.Rings.SetStyle(ring, style)))
        assert.is_true((ns.Rings.SetStyle(ring, nil)))
        assert.is_true(ring:IsOpen())
        assert.equal(style, InUse(ring))
        local display = ring.display
        assert.equal(2, style == "flyout" and display.flyout.selected or display.selected)
      end
    end)

    it("follows the saved style, Rings.SetStyle and the main setting", function()
      for _, case in ipairs({ { "ring", nil, "ring" }, { "flyout", nil, "flyout" }, { "ring", "flyout", "flyout" },
        { "flyout", "ring", "ring" } }) do
        assert.equal(case[3], InUse(LoadRings(case[1], case[2])))
      end
      local ring = LoadRings("ring")
      assert.is_true((ns.Rings.SetStyle(ring, "flyout")))
      assert.equal("flyout", InUse(ring))
      assert.is_true((ns.Rings.SetStyle(ring, nil)))
      assert.equal("ring", InUse(ring))
      SetMain("flyout")
      assert.equal("flyout", InUse(ring))
      SetMain("ring")
      assert.equal("ring", InUse(ring))
    end)

    it("a main change in combat waits, so the open ring keeps its display", function()
      local ring = LoadRings("ring")
      wow.inCombat = true
      Tap()
      SetMain("flyout")
      assert.equal("ring", InUse(ring))
      assert.is_true(ring.display.overlay:IsVisible())
      wow.inCombat = false
      wow.FireEvent("PLAYER_REGEN_ENABLED")
      assert.equal("flyout", InUse(ring))
      assert.is_false(ring:IsOpen())
    end)

    it("SetStyle in combat, or without a display, returns false and does nothing", function()
      local ring = NewRing("1", THREE)
      for _, style in ipairs({ "ring", "flyout" }) do
        wow.inCombat = false
        assert.is_true(RingDisplay.SetStyle(ring, style))
        wow.inCombat = true
        Tap()
        assert.equal(2, Lit(ring, 2))
        for _, new in ipairs({ "ring", "flyout", "junk" }) do
          assert.is_false(RingDisplay.SetStyle(ring, new))
          assert.equal(style, InUse(ring))
          assert.equal(style, ring.display.style)
          local display = ring.display
          assert.equal(2, style == "flyout" and display.flyout.selected or display.selected)
        end
        wow.PressKey("PAD2")
      end
      wow.inCombat = false
      assert.is_false(RingDisplay.SetStyle({}, "flyout"))
    end)

    it("only the display in use reads the stick or redraws, and the ring style clears its highlight", function()
      local ring = NewRing("1", THREE)
      local reads, real = 0, C_GamePad.GetDeviceMappedState
      C_GamePad.GetDeviceMappedState = function()
        reads = reads + 1
        return real()
      end
      for _, style in ipairs({ "ring", "flyout" }) do
        RingDisplay.SetStyle(ring, style)
        reads = 0
        Poll()
        assert.equal(0, reads) -- closed
        Tap()
        reads = 0
        Poll()
        assert.equal(1, reads)
        wow.items[BREAD].count = wow.items[BREAD].count + 1
        local idle = style == "ring" and ring.display.flyout.entries[1] or ring.display.slices[1]
        idle.count:SetText("not drawn")
        RingDisplay.Update(ring)
        assert.equal("not drawn", idle.count:GetText())
        wow.PressKey("PAD2")
      end
    end)

    it("switching while open draws the new display, not the old one", function()
      local ring = NewRing("1", THREE)
      Tap()
      for count, style in ipairs({ "flyout", "ring", "flyout" }) do
        wow.items[BREAD].count = 100 + count
        local display = ring.display
        local new, old = display.flyout.entries[1], display.slices[1]
        if style == "ring" then new, old = old, new end
        old.count:SetText("not drawn")
        assert.is_true(RingDisplay.SetStyle(ring, style))
        assert.equal(tostring(100 + count), new.count:GetText())
        assert.equal("not drawn", old.count:GetText())
      end
    end)

    it("switching clears both selections, and a reused ring starts clear in either style", function()
      local ring = NewRing("1", THREE)
      Tap()
      assert.equal(2, Lit(ring, 2))
      RingDisplay.SetStyle(ring, "flyout") -- while open, which Rings never does
      assert.is_nil(ring.display.selected)
      assert.same({}, Highlighted(ring.display))
      assert.equal(2, Lit(ring, 2))
      RingDisplay.SetStyle(ring, "ring")
      assert.is_nil(ring.display.flyout.selected)
      assert.is_false(ring.display.flyout.entries[2].highlight:IsShown())
      assert.equal(2, Lit(ring, 2))
      assert.is_true(ring:Retire())
      assert.equal(ring, Ring.New({ id = "1", slices = THREE }))
      RingDisplay.SetStyle(ring, "flyout")
      assert.is_true(ring:SetSlices(THREE))
      assert.same({}, Highlighted(ring.display))
      assert.is_nil(ring.display.flyout.aimed)
      assert.equal("flyout", InUse(ring))
    end)

    -- Every step of SetStyle raises once in turn, before or after doing its work. Putting the old
    -- child back then works, so one display is shown, it's the one in use, the ring opens with it,
    -- and trying again works. If putting it back fails too, both children or neither can be left
    -- shown, and the next open doesn't repair that. That case is accepted and not tested.
    local STEPS = {
      ["the ring highlight clear"] = function() return RingDisplay, "ResetHighlight" end,
      ["the flyout clear"] = function() return ns.RingFlyout, "Clear" end,
      ["the old child's Hide"] = function(old) return old, "Hide" end,
      ["the new child's Show"] = function(_, new) return new, "Show" end,
    }
    for step, Target in pairs(STEPS) do
      for _, after in ipairs({ false, true }) do
        for _, to in ipairs({ "flyout", "ring" }) do
          for _, open in ipairs({ false, true }) do
            it(("a switch to %s survives %s raising %s its work, open = %s"):format(to, step,
              after and "after" or "before", tostring(open)), function()
              local ring = NewRing("1", THREE)
              local from = to == "flyout" and "ring" or "flyout"
              RingDisplay.SetStyle(ring, from)
              if open then OpenPressA() end
              local frames = { ring = ring.display.overlay, flyout = ring.display.flyout.root }
              local object, name = Target(frames[from], frames[to])
              local original, ran = object[name], false
              object[name] = function(...)
                object[name] = original -- raises once, so putting the old child back can work
                ran = true
                if after then original(...) end
                error("boom")
              end
              local ok, err = pcall(RingDisplay.SetStyle, ring, to)
              assert.is_true(ran)
              assert.is_false(ok)
              assert.is_truthy(tostring(err):find("boom", 1, true))
              assert.equal(from, InUse(ring))
              assert.equal(from, ring.display.style)
              if not open then OpenPressA() end
              assert.is_true(frames[from]:IsVisible())
              assert.is_false(frames[to]:IsVisible())
              assert.equal(2, Lit(ring, 2))
              wow.secureActions = {}
              wow.PressKey("PAD1")
              assert.equal(222, wow.secureActions[1].value)
              assert.is_true(RingDisplay.SetStyle(ring, to))
              assert.equal(to, InUse(ring))
            end)
          end
        end
      end
    end

    it("putting the old display back while open draws it, not the new one", function()
      local ring = NewRing("1", THREE)
      for count, to in ipairs({ "flyout", "ring" }) do
        local from = to == "flyout" and "ring" or "flyout"
        assert.is_true(RingDisplay.SetStyle(ring, from))
        Tap()
        wow.items[BREAD].count = 200 + count -- nothing has drawn this count yet
        local display = ring.display
        local new = to == "flyout" and display.flyout.root or display.overlay
        local old = to == "flyout" and display.slices[1] or display.flyout.entries[1]
        new.Show = function() error("boom") end
        local ok = pcall(RingDisplay.SetStyle, ring, to)
        new.Show = nil
        assert.is_false(ok)
        assert.equal(tostring(200 + count), old.count:GetText())
        assert.equal(from, InUse(ring))
        wow.PressKey("PAD2")
      end
    end)

    -- This is stub behaviour: the stub's Show() passes an OnShow error on to its caller. The client
    -- is understood to report the error and return from Show() normally. SetStyle would then
    -- finish, with only the new display shown and in use, which is fine too.
    it("an error in the new display's OnShow puts the old one back (in the stub)", function()
      local ring = NewRing("1", THREE)
      Tap()
      local root = ring.display.flyout.root
      local onShow = root:GetScript("OnShow")
      root:SetScript("OnShow", function() error("boom") end)
      assert.has_error(function() RingDisplay.SetStyle(ring, "flyout") end)
      root:SetScript("OnShow", onShow)
      assert.equal("ring", InUse(ring))
      assert.equal("ring", ring.display.style)
      assert.equal(2, Lit(ring, 2))
    end)

    it("Rings reports a failed switch, and the ring opens as before", function()
      errorsAllowed = true
      local ring = LoadRings("ring")
      local root = ring.display.flyout.root
      root.Show = function() error("boom") end
      assert.is_true((ns.Rings.SetStyle(ring, "flyout")))
      TakeErrors(1)
      root.Show = nil
      assert.equal("ring", InUse(ring))
      Tap()
      assert.is_true(ring.display.overlay:IsVisible())
      assert.equal(2, Lit(ring, 2))
    end)

    describe("without a flyout", function()
      local function CheckWorks(ring)
        assert.is_nil(ring.display.flyout)
        assert.is_true(RingDisplay.SetStyle(ring, "flyout"))
        assert.equal("ring", ring.display.style)
        assert.is_true(ring.display.overlay:IsShown())
        assert.same({ 1, 2, 3 }, Shown(ring.display))
        for _, combat in ipairs({ false, true }) do
          wow.inCombat = combat
          Center()
          OpenPressA()
          assert.is_true(ring:IsOpen())
          assert.is_true(ring.display.overlay:IsVisible())
          assert.equal("5", ring.display.slices[1].count:GetText())
          assert.equal("Ring 1", ring.display.title:GetText())
          assert.equal(2, Lit(ring, 2))
          assert.same({ 2 }, Highlighted(ring.display))
          wow.secureActions = {}
          wow.PressKey("PAD1")
          assert.equal(222, wow.secureActions[1].value)
        end
        wow.inCombat = false
        assert.is_true(RingDisplay.SetStyle(ring, "ring"))
        assert.equal("ring", ring.display.style)
      end

      it("the ring works with the module missing, or not a flyout module", function()
        local modules = { false, "x", {}, { Attach = function() end }, { Attach = function() return 1 end } }
        for i, module in ipairs(modules) do
          if i > 1 then
            wow.Reset()
            ns = wow.LoadAddon()
            Ring, RingDisplay = ns.Ring, ns.RingDisplay
            Ring.RefreshStickIndex()
            wow.items[BREAD] = { name = "Bread", icon = 1001, count = 5 }
          end
          ns.RingFlyout = module or nil
          CheckWorks(NewRing("1", THREE))
        end
      end)

      -- Makes the n-th widget or frame-building call inside RingFlyout.Attach raise.
      local function FailAt(n)
        local calls, real = 0, ns.RingFlyout.Attach
        local METHODS = { "EnableMouse", "SetSize", "SetPoint", "SetFrameLevel", "CreateTexture",
          "CreateMaskTexture", "CreateFontString", "SetScript" }
        ns.RingFlyout.Attach = function(ring)
          local class = getmetatable(ring.frame)
          local saved = {}
          for _, name in ipairs(METHODS) do
            local method = ring.frame[name]
            saved[name] = rawget(class, name) or false
            class[name] = function(...)
              calls = calls + 1
              if calls == n then error("boom") end
              return method(...)
            end
          end
          local ok, result = pcall(real, ring)
          for name, method in pairs(saved) do class[name] = method or nil end
          if not ok then error(result, 0) end
          return result
        end
        return function() return calls end
      end

      it("a build that fails at any step is hidden and reported, and the ring works", function()
        errorsAllowed = true
        local total = FailAt(0) -- counts the calls without failing any
        NewRing("1", THREE)
        local steps = total()
        assert.is_true(steps > 50)
        local hintSteps = 0
        for n = 1, steps do
          wow.Reset()
          ns = wow.LoadAddon()
          Ring, RingDisplay = ns.Ring, ns.RingDisplay
          Ring.RefreshStickIndex()
          wow.items[BREAD] = { name = "Bread", icon = 1001, count = 5 }
          FailAt(n)
          local ring = NewRing("1", THREE)
          TakeErrors(1)
          local flyout = ring.display.flyout
          if flyout then
            -- The step was the button hint's: only that is missing (spec 043).
            hintSteps = hintSteps + 1
            assert.is_nil(flyout.hint, "step " .. n)
            assert.is_function(flyout.root:GetScript("OnUpdate"))
          end
          local partial = 0
          for _, child in ipairs(ring.frame.children) do
            if child ~= ring.display.overlay then
              partial = partial + 1
              assert.is_false(child:IsShown(), "step " .. n)
              if not flyout then assert.is_nil(child:GetScript("OnUpdate"), "step " .. n) end
            end
          end
          assert.equal(1, partial)
          if flyout then ring.display.flyout = nil end -- CheckWorks is for a ring without one
          CheckWorks(ring)
          assert.same({}, wow.errors)
          assert.same({}, wow.blocked)
        end
        assert.is_true(hintSteps > 5 and hintSteps < steps - 50)
      end)

      it("a failure to create the first frame is reported too", function()
        errorsAllowed = true
        ns.RingFlyout.Attach = function() error("boom") end
        local ring = NewRing("1", THREE)
        TakeErrors(1)
        assert.equal(1, #ring.frame.children)
        CheckWorks(ring)
      end)
    end)
  end)

  describe("the code both displays share (spec 023 T5)", function()
    it("both displays draw entries through RingDisplay.DrawEntry and aim through AimedSlot", function()
      local ring = NewRing("1", THREE)
      local drawn, aimed = {}, 0
      local draw, aim = RingDisplay.DrawEntry, RingDisplay.AimedSlot
      RingDisplay.DrawEntry = function(slice, info)
        drawn[#drawn + 1] = { slice, info }
        return draw(slice, info)
      end
      RingDisplay.AimedSlot = function()
        aimed = aimed + 1
        return aim()
      end
      for _, style in ipairs({ "ring", "flyout" }) do
        RingDisplay.SetStyle(ring, style)
        Tap()
        drawn, aimed = {}, 0
        RingDisplay.Update(ring)
        local slices = style == "ring" and ring.display.slices or ring.display.flyout.entries
        assert.equal(3, #drawn)
        for i = 1, 3 do
          assert.equal(slices[i], drawn[i][1])
          assert.equal(ring.display.infos[i], drawn[i][2])
        end
        wow.RunOnUpdate(RingDisplay.HIGHLIGHT_POLL)
        assert.equal(1, aimed)
        wow.PressKey("PAD2")
      end
    end)

    it("the icon: a value as it is, the question mark for a missing one, a secret one untested", function()
      local ring = NewRing("1", THREE)
      for _, slice in ipairs({ ring.display.slices[1], ring.display.flyout.entries[1] }) do
        local function Icon(info)
          slice.icon:SetTexture(1)
          RingDisplay.DrawEntry(slice, info)
          return slice.icon:GetTexture()
        end
        assert.equal(4321, Icon({ kind = "spell", icon = 4321 }))
        assert.equal("Interface\\Icons\\X", Icon({ kind = "spell", icon = "Interface\\Icons\\X" }))
        assert.equal(RingDisplay.QUESTION_MARK, Icon({ kind = "spell" }))
        assert.equal(RingDisplay.QUESTION_MARK, Icon({ kind = "spell", icon = false }))
        assert.equal(RingDisplay.QUESTION_MARK, Icon(nil))
        -- A truth test would swap this one for the question mark.
        _G.issecretvalue = function(value) return value == false end
        assert.is_false(Icon({ kind = "spell", icon = false }))
        _G.issecretvalue = nil
      end
    end)

    it("the label: the display name, else the name, else empty, with a secret one untested", function()
      local ring = NewRing("1", THREE)
      local info
      RingDisplay.EntryInfo = function() return info end
      local function Label(displayName, name)
        info = { kind = "spell", displayName = displayName, name = name }
        ring.display.labels[1]:SetText("stale")
        RingDisplay.Update(ring)
        return ring.display.labels[1]:GetText()
      end
      assert.equal("Heal (Rank 2)", Label("Heal (Rank 2)", "Heal"))
      assert.equal("Heal", Label(nil, "Heal"))
      assert.equal("Heal", Label(false, "Heal"))
      assert.equal("", Label(false, false))
      assert.equal("", Label(nil, nil))
      info = nil
      RingDisplay.Update(ring)
      assert.equal("", ring.display.labels[1]:GetText())
      -- A truth test would replace each of these.
      _G.issecretvalue = function(value) return value == false end
      assert.is_false(Label(false, "Heal"))
      assert.is_false(Label(nil, false))
    end)

    it("infos has no leftovers when the list gets shorter or has a gap", function()
      local ring = NewRing("1", Entries(5))
      ring.display.entries[2] = {}
      RingDisplay.Update(ring)
      assert.is_nil(ring.display.infos[2])
      assert.is_table(ring.display.infos[5])
      assert.is_true(ring:SetSlices(Entries(1)))
      for i = 2, 8 do assert.is_nil(ring.display.infos[i], "slot " .. i) end
    end)
  end)

  -- Plain Lua can't make a comparison with a secret raise. So these mark nil itself as secret (the
  -- export has secretwrap(nil): Blizzard_AuraContainer/Blizzard_CustomAuraButton.lua:515). A guard
  -- that checks for a secret first doesn't treat it as missing, but a bare `== nil` does. Each test
  -- covers one guard, and everything the other guards see is a plain value where possible.
  describe("secret values are checked before they're compared (spec 023 T5)", function()
    local MOUNT, TOY = 7, 54452

    local function SecretNil(value) return value == nil end
    -- Replaces api[name] with one that returns nothing. Returns a function giving its call count.
    local function Nothing(api, name)
      local calls = 0
      api[name] = function() calls = calls + 1 end
      return function() return calls end
    end

    before_each(function()
      wow.toys[TOY] = { name = "Toy Train Set", icon = 3003, owned = true }
    end)

    after_each(function()
      assert.same({}, wow.errors)
    end)

    it("an item's name", function()
      wow.items[BREAD].name = nil
      _G.issecretvalue = SecretNil
      assert.equal(1001, RingDisplay.EntryInfo({ kind = "item", id = BREAD }).icon)
      assert.same({}, wow.itemLoadRequests)
    end)

    it("an item's icon", function()
      wow.items[BREAD].icon = nil
      _G.issecretvalue = SecretNil
      assert.equal("Bread", RingDisplay.EntryInfo({ kind = "item", id = BREAD }).name)
      assert.same({}, wow.itemLoadRequests)
    end)

    it("a spell's name, before its rank is added", function()
      wow.spells[HEAL].name = nil
      local asked, real = 0, ns.RingData.SpellDisplayName
      ns.RingData.SpellDisplayName = function(...)
        asked = asked + 1
        return real(...)
      end
      RingDisplay.EntryInfo({ kind = "spell", id = HEAL })
      assert.equal(0, asked) -- a plain nil has no name to add a rank to
      _G.issecretvalue = SecretNil
      RingDisplay.EntryInfo({ kind = "spell", id = HEAL })
      assert.equal(1, asked)
    end)

    it("a spell's subtext", function()
      local asked = Nothing(C_Spell, "GetSpellSubtext")
      _G.issecretvalue = SecretNil
      RingDisplay.EntryInfo({ kind = "spell", id = HEAL })
      assert.equal(1, asked())
      assert.same({}, wow.spellLoadRequests)
      _G.issecretvalue = nil
      RingDisplay.EntryInfo({ kind = "spell", id = HEAL })
      assert.same({ HEAL }, wow.spellLoadRequests)
    end)

    it("whether a spell is known or usable: a secret answer doesn't grey it", function()
      for _, field in ipairs({ "known", "usable" }) do
        _G.issecretvalue = nil
        wow.spells[HEAL].known, wow.spells[HEAL].usable = true, true
        wow.spells[HEAL][field] = false
        local info = RingDisplay.EntryInfo({ kind = "spell", id = HEAL })
        assert.is_false(info[field])
        assert.is_true(RingDisplay.IsGreyed(info))
        _G.issecretvalue = function(value) return value == false end
        info = RingDisplay.EntryInfo({ kind = "spell", id = HEAL })
        assert.is_true(info[field], field)
        assert.is_false(RingDisplay.IsGreyed(info), field)
      end
    end)

    -- The four values are all nil here, so only the n-th check says it's secret. Each value needs
    -- its own check, or the fourth one never happens.
    it("each of a mount's name, spell ID, icon and collected flag", function()
      Nothing(C_MountJournal, "GetMountInfoByID")
      assert.equal(1, select("#", RingDisplay.MountInfo(MOUNT))) -- all plain nil: no mount
      for n = 1, 4 do
        local checks = 0
        _G.issecretvalue = function()
          checks = checks + 1
          return checks == n
        end
        assert.equal(7, select("#", RingDisplay.MountInfo(MOUNT)), "check " .. n)
      end
      _G.issecretvalue = SecretNil
      assert.equal(7, select("#", RingDisplay.MountInfo(MOUNT)))
    end)

    it("a toy's name, before the item name is looked up", function()
      wow.toys[TOY].name = nil
      local lookups = Nothing(C_Item, "GetItemNameByID")
      _G.issecretvalue = SecretNil
      RingDisplay.EntryInfo({ kind = "toy", id = TOY })
      assert.equal(0, lookups())
    end)

    it("a toy's name, before its data is requested", function()
      wow.toys[TOY].name = nil
      _G.issecretvalue = SecretNil
      RingDisplay.EntryInfo({ kind = "toy", id = TOY })
      assert.same({}, wow.itemLoadRequests)
    end)

    it("a toy's icon, before the item icon is looked up", function()
      wow.toys[TOY].icon = nil
      local lookups = Nothing(C_Item, "GetItemIconByID")
      _G.issecretvalue = SecretNil
      RingDisplay.EntryInfo({ kind = "toy", id = TOY })
      assert.equal(0, lookups())
    end)

    it("a toy's icon, before its data is requested", function()
      wow.toys[TOY].icon = nil
      _G.issecretvalue = SecretNil
      RingDisplay.EntryInfo({ kind = "toy", id = TOY })
      assert.same({}, wow.itemLoadRequests)
    end)

    it("EntryInfo's name, display name and icon aren't replaced", function()
      _G.issecretvalue = SecretNil
      wow.items[BREAD].name = nil
      assert.is_nil(RingDisplay.EntryInfo({ kind = "item", id = BREAD }).name)
      -- An item has no display name of its own. A bare check would copy the name.
      local potion = RingDisplay.EntryInfo({ kind = "item", id = POTION })
      assert.equal("Potion", potion.name)
      assert.is_nil(potion.displayName)
      wow.items[POTION].icon = nil
      assert.is_nil(RingDisplay.EntryInfo({ kind = "item", id = POTION }).icon)
    end)

    it("secret names of every type reach infos unchanged, and both displays still draw", function()
      local SECRET = setmetatable({}, { __concat = function() error("joined a secret") end })
      _G.issecretvalue = function(value) return value == SECRET end
      wow.items[BREAD].name, wow.spells[HEAL].name, wow.toys[TOY].name = SECRET, SECRET, SECRET
      wow.spells[HEAL].subtext = "Rank 2"
      wow.petSpecies[40] = { name = SECRET, icon = 3002 }
      local ring = NewRing("1", { { kind = "item", id = BREAD }, { kind = "spell", id = HEAL },
        { kind = "toy", id = TOY }, { kind = "pet", id = 40 } })
      for _, style in ipairs({ "ring", "flyout" }) do
        assert.is_true(RingDisplay.SetStyle(ring, style))
        RingDisplay.Update(ring)
        for i = 1, 4 do
          assert.equal(SECRET, ring.display.infos[i].name)
          assert.equal(SECRET, ring.display.infos[i].displayName)
          assert.equal(SECRET, ring.display.labels[i]:GetText())
        end
        local slices = style == "ring" and ring.display.slices or ring.display.flyout.entries
        assert.same({ 1001, 2002, 3003, 3002 }, { slices[1].icon:GetTexture(), slices[2].icon:GetTexture(),
          slices[3].icon:GetTexture(), slices[4].icon:GetTexture() })
      end
    end)
  end)

  describe("Ring without RingDisplay", function()
    it("still opens and uses", function()
      ns.RingDisplay = nil
      local ring = Ring.New({ id = "1", slices = {} })
      assert.is_nil(ring.display)
      assert.is_true(ring:SetSlices(THREE))
      OpenPressA()
      assert.is_true(ring:IsOpen())
      AimAt(2)
      wow.PressKey("PAD1")
      assert.same("spell", wow.secureActions[1].type)
      assert.is_false(ring:IsOpen())
    end)
  end)
end)
