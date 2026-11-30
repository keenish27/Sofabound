-- RingFlyout: drawing the flyout and its selection (spec 023 T5: AC10, AC11, AC16, AC17). The
-- style switch is in ring_display_spec.lua, and the picks in both styles are in ring_spec.lua.
local wow = require("tests.wow_stubs")

describe("RingFlyout (spec 023 T5)", function()
  local ns, Ring, RingDisplay, RingFlyout
  local STICK = 2 -- the stubs' camera stick
  local PI = math.pi
  local BREAD, WATER, HEAL, MOUNT, PET, TOY = 111, 444, 222, 7, 40, 54452
  local QUESTION_MARK = "Interface\\Icons\\INV_Misc_QuestionMark"
  local SWIPE = "Interface\\CharacterFrame\\TempPortraitAlphaMask"
  local WRAP = "CLAMPTOBLACKADDITIVE"
  local SHARED = { "gamepad-flyout-selection-indicator", "gamepad-largecursor" }
  local PARTS = { "base", "slot-backdrop", "slot-normal", "slot-over-border", "slot-mask" }
  -- Whole-pixel offsets of slots 1 to 8 (clockwise from the top): icons, arrows and flat markers.
  local function Around(straight, diagonal)
    local s, d = straight, diagonal
    return { { 0, s }, { d, d }, { s, 0 }, { d, -d }, { 0, -s }, { -d, -d }, { -s, 0 }, { -d, d } }
  end
  local ICONS, MARKERS = Around(60, 42), Around(30, 21)
  local ARROWS = { circular = Around(38, 27), square = Around(40, 25) }

  local function Atlas(shape, part) return "gamepad-flyout-" .. shape .. "-" .. part end
  local function Know(...)
    for _, atlas in ipairs(SHARED) do wow.knownAtlases[atlas] = true end
    for _, shape in ipairs({ ... }) do
      for _, part in ipairs(PARTS) do wow.knownAtlases[Atlas(shape, part)] = true end
    end
  end

  local function AimAt(slot, len)
    local a = (slot - 1) * PI / 4
    wow.SetStick(STICK, (len or 1) * math.sin(a), (len or 1) * math.cos(a))
  end
  local function Center() wow.SetStick(STICK, 0, 0) end
  local function Poll() wow.RunOnUpdate(RingDisplay.HIGHLIGHT_POLL) end
  local function Tap(id) return wow.RunClickCommand("SofaboundRing" .. (id or "1")) end

  local function Entries(n)
    local slices = {}
    for i = 1, n do slices[i] = { kind = "item", id = 1000 + i } end
    return slices
  end

  -- A Flyout-style ring and its flyout.
  local function NewRing(slices, id)
    local record = { id = id or "1", slices = slices or {} }
    local ring = Ring.New(record)
    assert.is_true(ring:SetSlices(record.slices))
    assert.is_true(RingDisplay.SetStyle(ring, "flyout"))
    assert.equal("flyout", ring.display.style)
    return ring, ring.display.flyout
  end

  local function Offset(region, flyout)
    assert.equal(1, region:GetNumPoints())
    local point, relative, relativePoint, x, y = region:GetPoint(1)
    assert.equal("CENTER", point)
    assert.equal(flyout.root, relative)
    assert.equal("CENTER", relativePoint)
    return { x, y }
  end

  local function ShownOf(list)
    local out = {}
    for i, region in ipairs(list) do
      if region:IsShown() then out[#out + 1] = i end
    end
    return out
  end
  local function Highlighted(flyout)
    local list = {}
    for i, entry in ipairs(flyout.entries) do list[i] = entry.highlight end
    return ShownOf(list)
  end
  local function Range(first, last)
    local out = {}
    for i = first, last do out[#out + 1] = i end
    return out
  end
  local function near(a, b) return math.abs(a - b) < 1e-9 end

  -- No highlight, arrow or indicator.
  local function CheckNothing(flyout, label)
    assert.same({}, Highlighted(flyout), label)
    assert.is_false(flyout.indicator:IsShown(), label)
    assert.is_false(flyout.arrow:IsShown(), label)
    assert.is_nil(flyout.aimed, label)
    assert.is_nil(flyout.selected, label)
  end

  -- The selection as drawn for `slot`, an entry or an empty slot.
  local function CheckAimed(flyout, look, slot, isEntry)
    local label = look .. " slot " .. slot
    local angle = (slot - 1) * PI / 4
    assert.same(isEntry and { slot } or {}, Highlighted(flyout), label)
    assert.is_true(flyout.indicator:IsShown(), label)
    if look == "flat" then
      assert.is_false(flyout.arrow:IsShown(), label)
      assert.same(MARKERS[slot], Offset(flyout.indicator, flyout), label)
      assert.same(isEntry and { 1, 0.82, 0, 1 } or { 0.5, 0.5, 0.5, 1 }, flyout.indicator.colorTexture, label)
      assert.equal(0, flyout.indicator:GetRotation(), label)
      assert.is_false(flyout.indicator:IsDesaturated(), label)
      return
    end
    assert.same({ 0, 0 }, Offset(flyout.indicator, flyout), label)
    assert.is_true(near(flyout.indicator:GetRotation(), PI - angle), label)
    assert.equal(not isEntry, flyout.indicator:IsDesaturated(), label)
    assert.equal(isEntry, flyout.arrow:IsShown(), label)
    if isEntry then
      assert.same(ARROWS[look][slot], Offset(flyout.arrow, flyout), label)
      assert.is_true(near(flyout.arrow.texture:GetRotation(), PI / 2 - angle), label)
    end
  end

  local function CheckMask(widget, shape)
    assert.equal(Atlas(shape, "slot-mask"), widget.mask:GetAtlas())
    assert.is_true(widget.mask.useAtlasSize)
    assert.same({ WRAP, WRAP }, { widget.mask.wrapHorizontal, widget.mask.wrapVertical })
    assert.same({ widget.mask }, widget.icon.masks)
    assert.equal(Atlas(shape, "slot-normal"), widget.frame:GetAtlas())
    assert.is_true(widget.frame.useAtlasSize)
    assert.is_true(widget.frame:IsShown())
  end

  -- Every widget has `shape`'s art and nothing left from another look.
  local function CheckArt(flyout, shape)
    assert.equal(shape, flyout.look)
    assert.equal(Atlas(shape, "base"), flyout.background:GetAtlas())
    assert.is_true(flyout.background.useAtlasSize)
    for i = 1, 8 do
      local entry, empty = flyout.entries[i], flyout.empties[i]
      assert.equal(Atlas(shape, "slot-backdrop"), empty:GetAtlas())
      assert.is_true(empty.useAtlasSize)
      CheckMask(entry, shape)
      assert.equal(Atlas(shape, "slot-over-border"), entry.highlight:GetAtlas())
      assert.is_true(entry.highlight.useAtlasSize)
      assert.equal("ARTWORK", entry.highlight.layer)
      assert.equal(shape == "circular" and SWIPE or nil, entry.cooldown.swipeTexture)
      assert.is_true(entry.cooldown.swipeCalls >= 1)
    end
    CheckMask(flyout.center, shape)
    assert.equal(SHARED[1], flyout.indicator:GetAtlas())
    assert.is_true(flyout.indicator.useAtlasSize)
    assert.equal(36, flyout.indicator.width)
    assert.same({ 0, 0 }, Offset(flyout.indicator, flyout))
    assert.equal(SHARED[2], flyout.arrow.texture:GetAtlas())
    assert.same({ 21, 35 }, { flyout.arrow:GetSize() })
  end

  local function CheckFlat(flyout)
    assert.equal("flat", flyout.look)
    assert.same({ 0, 0, 0, 0.6 }, flyout.background.colorTexture)
    assert.same({ 200, 200 }, { flyout.background:GetSize() })
    for i = 1, 8 do
      local entry, empty = flyout.entries[i], flyout.empties[i]
      assert.same({ 1, 1, 1, 0.15 }, empty.colorTexture)
      assert.same({ 36, 36 }, { empty:GetSize() })
      assert.same({}, entry.icon.masks)
      assert.is_false(entry.frame:IsShown())
      -- A bright border around the icon: bigger than it, and behind it.
      assert.same({ 1, 0.82, 0, 1 }, entry.highlight.colorTexture)
      assert.same({ 40, 40 }, { entry.highlight:GetSize() })
      assert.equal("BACKGROUND", entry.highlight.layer)
      assert.equal("BORDER", entry.icon.layer)
      assert.is_nil(entry.cooldown.swipeTexture)
    end
    assert.same({}, flyout.center.icon.masks)
    assert.is_false(flyout.center.frame:IsShown())
    assert.same({ 8, 8 }, { flyout.indicator:GetSize() })
    assert.equal(0, flyout.indicator:GetRotation())
    assert.is_false(flyout.arrow:IsShown())
  end

  -- Every frame under `frame`, itself included.
  local function Tree(frame, list)
    list = list or {}
    list[#list + 1] = frame
    for _, child in ipairs(frame.children) do Tree(child, list) end
    return list
  end

  before_each(function()
    ns = wow.LoadAddon()
    Ring, RingDisplay, RingFlyout = ns.Ring, ns.RingDisplay, ns.RingFlyout
    Ring.RefreshStickIndex()
    Center()
    for i = 1, 8 do wow.items[1000 + i] = { name = "Item" .. i, icon = 7000 + i, count = i } end
    wow.items[BREAD] = { name = "Bread", icon = 1001, count = 5 }
    wow.items[WATER] = { name = "Water", icon = 1004, count = 0 }
    wow.spells[HEAL] = { name = "Heal", icon = 2002, known = true, usable = true }
    wow.mounts[MOUNT] = { name = "Swift Palomino", spellID = 23227, icon = 3001, isUsable = true,
      isCollected = true }
    wow.petSpecies[PET] = { name = "Bombay Cat", icon = 3002 }
    wow.pets = { { guid = "BattlePet-0-A", speciesID = PET } }
    wow.toys[TOY] = { name = "Toy Train Set", icon = 3003, owned = true }
  end)

  after_each(function()
    assert.same({}, wow.errors)
    assert.same({}, wow.blocked)
    assert.same({}, wow.collectionWrites)
  end)

  -- Checks an error the test raised on purpose, and clears it for after_each.
  local function TakeErrors(count)
    assert.equal(count, #wow.errors)
    for _, err in ipairs(wow.errors) do assert.is_truthy(tostring(err):find("boom", 1, true)) end
    wow.errors = {}
  end

  it("loads right after RingDisplay.lua and right before Ring.lua", function()
    local pos = {}
    for i, file in ipairs(wow.TocFiles()) do pos[file] = i end
    assert.equal(pos["RingDisplay.lua"] + 1, pos["RingFlyout.lua"])
    assert.equal(pos["RingFlyout.lua"] + 1, pos["Ring.lua"])
  end)

  describe("the frames", function()
    it("are built for a Ring-style ring too, hidden, at the center of UIParent", function()
      local ring = Ring.New({ id = "1", slices = {} })
      local root = ring.display.flyout.root
      assert.equal("ring", ring.display.style)
      assert.equal(ring.frame, root:GetParent())
      assert.is_false(root:IsShown())
      assert.same({ 200, 200 }, { root:GetSize() })
      assert.equal(1, root:GetNumPoints())
      assert.same({ "CENTER", _G.UIParent, "CENTER", 0, 0 }, { root:GetPoint(1) })
    end)

    it("are plain, unnamed and unprotected, with no mouse, clicks or attributes", function()
      local _, flyout = NewRing(Entries(8))
      local tree = Tree(flyout.root)
      assert.equal(27, #tree) -- root, 8 x (entry, cooldown, count frame), center icon, arrow
      for _, frame in ipairs(tree) do
        assert.same({ false, false }, { frame:IsProtected() })
        assert.is_false(frame:IsMouseEnabled())
        assert.is_nil(frame:GetName())
        assert.same({}, frame.attributes)
        for _, script in ipairs({ "OnClick", "PreClick", "PostClick", "OnMouseDown", "OnEnter" }) do
          assert.is_nil(frame:GetScript(script))
        end
        assert.equal(frame.frameType == "Cooldown" and "CooldownFrameTemplate" or nil, frame.template)
      end
    end)

    it("nothing outside the flyout is parented or anchored to it", function()
      Know("circular", "square")
      local _, flyout = NewRing(Entries(3))
      NewRing(Entries(8), "2")
      local inside, regions = {}, {}
      for _, frame in ipairs(Tree(flyout.root)) do
        inside[frame] = true
        for _, texture in ipairs(frame.textures or {}) do inside[texture] = true end
      end
      for _, frame in ipairs(wow.frames) do
        if not inside[frame] then
          assert.is_nil(inside[frame.parent])
          regions[#regions + 1] = frame
          for _, texture in ipairs(frame.textures or {}) do regions[#regions + 1] = texture end
          for _, text in ipairs(frame.fontStrings) do regions[#regions + 1] = text end
        end
      end
      for _, region in ipairs(regions) do
        assert.is_nil(inside[region.allPoints])
        for _, point in ipairs(region.points) do assert.is_nil(inside[point[2]]) end
      end
    end)

    it("draws the base, empty slots, indicator, icons, swipes, counts and arrow in that order", function()
      local _, flyout = NewRing(Entries(8))
      local root = flyout.root
      assert.same({ "BACKGROUND", 0 }, { flyout.background.layer, flyout.background.sublevel })
      assert.same({ "BACKGROUND", 2 }, { flyout.indicator.layer, flyout.indicator.sublevel })
      assert.equal(root, flyout.indicator:GetParent())
      assert.is_true(flyout.center:GetFrameLevel() > root:GetFrameLevel())
      for i = 1, 8 do
        local entry, empty = flyout.entries[i], flyout.empties[i]
        assert.same({ "BACKGROUND", 1 }, { empty.layer, empty.sublevel })
        assert.equal(root, empty:GetParent())
        assert.is_true(entry:GetFrameLevel() > root:GetFrameLevel())
        assert.is_true(entry.cooldown:GetFrameLevel() > entry:GetFrameLevel())
        assert.is_true(entry.text:GetFrameLevel() > entry.cooldown:GetFrameLevel())
        assert.is_true(flyout.arrow:GetFrameLevel() > entry.text:GetFrameLevel())
        assert.equal(entry.text, entry.count:GetParent())
        assert.same({ "BACKGROUND", "BORDER" }, { entry.frame.layer, entry.icon.layer })
        assert.is_false(entry.cooldown.drawEdge)
        assert.is_false(entry.cooldown.drawBling)
        -- Blizzard's small buttons: the swipe's inset and the count's place.
        assert.equal(2, entry.cooldown:GetNumPoints())
        assert.same({ "TOPLEFT", entry.icon, "TOPLEFT", 1.7, -1.7 }, { entry.cooldown:GetPoint(1) })
        assert.same({ "BOTTOMRIGHT", entry.icon, "BOTTOMRIGHT", -1, 1 }, { entry.cooldown:GetPoint(2) })
        assert.same({ "BOTTOMRIGHT", entry, "BOTTOMRIGHT", -3, 1 }, { entry.count:GetPoint(1) })
      end
    end)

    it("puts each 36 px icon and empty slot 60 px out, in whole pixels, and the ring's icon in the middle", function()
      local _, flyout = NewRing(Entries(8))
      for i = 1, 8 do
        assert.same(ICONS[i], Offset(flyout.entries[i], flyout))
        assert.same(ICONS[i], Offset(flyout.empties[i], flyout))
        assert.same({ 36, 36 }, { flyout.entries[i].icon:GetSize() })
      end
      assert.same({ 0, 0 }, Offset(flyout.center, flyout))
      assert.same({ 36, 36 }, { flyout.center.icon:GetSize() })
    end)
  end)

  describe("what it shows (AC10)", function()
    it("0, 1, 3 and 8 entries: the others are empty slots, and there are no labels or title", function()
      local ring, flyout = NewRing({})
      for _, n in ipairs({ 0, 1, 3, 8, 0 }) do
        assert.is_true(ring:SetSlices(Entries(n)))
        assert.same(Range(1, n), ShownOf(flyout.entries))
        assert.same(Range(n + 1, 8), ShownOf(flyout.empties))
      end
      local texts = 0
      for _, frame in ipairs(Tree(flyout.root)) do
        for _, text in ipairs(frame.fontStrings) do
          assert.equal("NumberFontNormal", text.template)
          texts = texts + 1
        end
      end
      assert.equal(8, texts) -- one count per entry, nothing else
    end)

    it("every entry type has its icon, and only items have a count", function()
      local _, flyout = NewRing({
        { kind = "item", id = BREAD }, { kind = "spell", id = HEAL }, { kind = "mount", id = MOUNT },
        { kind = "pet", id = PET }, { kind = "toy", id = TOY },
      })
      Tap()
      local icons, counts = {}, {}
      for i = 1, 5 do
        local entry = flyout.entries[i]
        icons[i] = entry.icon:GetTexture()
        counts[i] = entry.count:IsShown() and entry.count:GetText() or "none"
        assert.is_false(entry.greyed)
        assert.is_false(entry.icon:IsDesaturated())
      end
      assert.same({ 1001, 2002, 3001, 3002, 3003 }, icons)
      assert.same({ "5", "none", "none", "none", "none" }, counts)
    end)

    it("greys an entry that can't be used and shows its cooldown", function()
      wow.spells[HEAL].cooldown = { startTime = 50, duration = 8, isEnabled = true, isActive = true,
        modRate = 1, isOnGCD = false }
      local _, flyout = NewRing({ { kind = "item", id = WATER }, { kind = "spell", id = HEAL },
        { kind = "item", id = BREAD } })
      Tap()
      local water, heal, bread = flyout.entries[1], flyout.entries[2], flyout.entries[3]
      assert.same({ true, true, false }, { water.greyed, heal.greyed, bread.greyed })
      assert.same({ true, true, false },
        { water.icon:IsDesaturated(), heal.icon:IsDesaturated(), bread.icon:IsDesaturated() })
      assert.same({ 0.5, 0.5, 0.5, 1 }, { water.icon:GetVertexColor() })
      assert.same({ start = 50, duration = 8 }, heal.cooldown.cooldown)
      assert.is_true(heal.cooldown:IsShown())
      assert.is_false(bread.cooldown:IsShown())
    end)

    it("shows a secret count as it is, and a secret cooldown draws no swipe and doesn't grey", function()
      -- Ordinary values marked as secret: without the guards, 0 and this cooldown would both grey.
      local secrets = { [0] = true, [777] = true }
      wow.items[WATER].cooldown = { start = 777, duration = 60, enable = true }
      _G.issecretvalue = function(value) return secrets[value] == true end
      local _, flyout = NewRing({ { kind = "item", id = WATER } })
      Tap()
      assert.equal(0, flyout.entries[1].count:GetText()) -- not turned into a string
      assert.is_true(flyout.entries[1].count:IsShown())
      assert.is_false(flyout.entries[1].greyed)
      assert.is_nil(flyout.entries[1].cooldown.cooldown)
    end)

    it("redraws an open flyout on the existing update events, in combat too", function()
      ns = wow.LoadAndInit({ savedVariables = {
        SofaboundCharDB = { rings = { list = { { id = "1", style = "flyout",
          slices = { { kind = "item", id = BREAD } } } } } },
      } })
      RingDisplay = ns.RingDisplay
      local flyout = ns.Rings.Get("1").display.flyout
      wow.items[BREAD] = { name = "Bread", icon = 1001, count = 5 }
      Tap()
      wow.inCombat = true
      local count = 5
      for _, event in ipairs({ "BAG_UPDATE_DELAYED", "SPELL_UPDATE_COOLDOWN", "BAG_UPDATE_COOLDOWN",
        "SPELLS_CHANGED", "GET_ITEM_INFO_RECEIVED", "ITEM_DATA_LOAD_RESULT", "SPELL_DATA_LOAD_RESULT",
        "SPELL_TEXT_UPDATE", "NEW_MOUNT_ADDED", "PET_JOURNAL_LIST_UPDATE", "TOYS_UPDATED" }) do
        count = count + 1
        wow.items[BREAD].count = count
        wow.FireEvent(event)
        assert.equal(tostring(count), flyout.entries[1].count:GetText(), event)
      end
    end)

    it("reads each entry's data once per update", function()
      local ring = NewRing(Entries(3))
      ns.Rings = nil -- the center icon's own lookup isn't counted here
      local reads = 0
      local real = RingDisplay.EntryInfo
      RingDisplay.EntryInfo = function(slice)
        reads = reads + 1
        return real(slice)
      end
      RingDisplay.Update(ring)
      assert.equal(3, reads)
    end)

    it("a hidden flyout follows edits and ring reuse, and is redrawn when it opens", function()
      local ring, flyout = NewRing(Entries(5))
      Tap()
      wow.PressKey("PAD2")
      assert.is_true(RingDisplay.SetStyle(ring, "ring"))
      assert.is_true(ring:SetSlices({ { kind = "item", id = BREAD }, { kind = "spell", id = HEAL } }))
      assert.same({ 1, 2 }, ShownOf(flyout.entries))
      assert.same(Range(3, 8), ShownOf(flyout.empties))
      assert.is_true(ring:Retire())
      assert.same({}, ShownOf(flyout.entries))
      local record = { id = "1", slices = { { kind = "spell", id = HEAL } } }
      assert.equal(ring, Ring.New(record))
      assert.is_true(ring:SetSlices(record.slices))
      assert.same({ 1 }, ShownOf(flyout.entries))
      assert.is_true(RingDisplay.SetStyle(ring, "flyout"))
      Tap()
      assert.equal(2002, flyout.entries[1].icon:GetTexture())
      assert.is_false(flyout.entries[1].count:IsShown())
      assert.equal(2002, flyout.center.icon:GetTexture())
    end)

    it("an entry that can't be read is a greyed question mark, with nothing left from before", function()
      wow.items[BREAD].cooldown = { start = 100, duration = 60, enable = true }
      local ring, flyout = NewRing({ { kind = "item", id = BREAD } })
      Tap()
      assert.is_true(flyout.entries[1].cooldown:IsShown())
      ring.display.entries[1] = {}
      RingDisplay.Update(ring)
      local entry = flyout.entries[1]
      assert.equal(QUESTION_MARK, entry.icon:GetTexture())
      assert.is_false(entry.count:IsShown())
      assert.is_false(entry.cooldown:IsShown())
      assert.is_true(entry.greyed)
    end)
  end)

  describe("the center icon", function()
    it("is slot 1's icon for every entry type, and leaves the macros alone", function()
      wow.InstallMacros()
      wow.macroCalls = {}
      for i, case in ipairs({ { "item", BREAD, 1001 }, { "spell", HEAL, 2002 }, { "mount", MOUNT, 3001 },
        { "pet", PET, 3002 }, { "toy", TOY, 3003 } }) do
        local _, flyout = NewRing({ { kind = case[1], id = case[2] }, { kind = "item", id = 1001 } }, "R" .. i)
        Tap("R" .. i)
        assert.equal(case[3], flyout.center.icon:GetTexture(), case[1])
      end
      assert.same({}, wow.macroCalls)
    end)

    it("follows WantedIcon for the ring's record, looked up at each update", function()
      local ring, flyout = NewRing({ { kind = "item", id = BREAD } })
      local seen
      ns.Rings.WantedIcon = function(record)
        seen = record
        return 4321
      end
      RingDisplay.Update(ring)
      assert.equal(ring.record, seen)
      assert.equal(4321, flyout.center.icon:GetTexture())
      assert.is_false(flyout.center.icon:IsDesaturated())
    end)

    it("is the question mark when it's missing, nil, secret or raises (which is reported)", function()
      local ring, flyout = NewRing({ { kind = "item", id = BREAD } })
      local rings = ns.Rings
      local function Check(label)
        flyout.center.icon:SetTexture(1)
        RingDisplay.Update(ring)
        assert.equal(QUESTION_MARK, flyout.center.icon:GetTexture(), label)
      end
      rings.WantedIcon = function() return nil end
      Check("nil")
      rings.WantedIcon = function() return 4321 end -- would be used if it weren't secret
      _G.issecretvalue = function(value) return value == 4321 end
      Check("secret")
      _G.issecretvalue = nil
      rings.WantedIcon = nil
      Check("no function")
      ns.Rings = nil
      Check("no Rings")
      ns.Rings = { WantedIcon = function() error("boom") end }
      Check("raises")
      TakeErrors(1)
    end)
  end)

  describe("the selection (AC11)", function()
    for _, look in ipairs({ "circular", "square", "flat" }) do
      for _, combat in ipairs({ false, true }) do
        it(look .. ": each direction lights the entry a tap uses, or marks the empty slot, combat = "
          .. tostring(combat), function()
          if look ~= "flat" then Know(look) end
          local ring, flyout = NewRing({})
          RingFlyout.SetShape(ring, look)
          assert.equal(look, flyout.look)
          for _, n in ipairs({ 8, 3 }) do
            wow.inCombat = false
            assert.is_true(ring:SetSlices(Entries(n)))
            wow.inCombat = combat
            for slot = 1, 8 do
              Center()
              Tap()
              assert.is_true(flyout.root:IsVisible())
              Poll()
              CheckNothing(flyout, look .. " centered")
              AimAt(slot)
              Poll()
              CheckAimed(flyout, look, slot, slot <= n)
              -- The icon or empty-slot art there is drawn where the stick points.
              local at = slot <= n and flyout.entries[slot] or flyout.empties[slot]
              assert.is_true(at:IsShown())
              assert.same(ICONS[slot], Offset(at, flyout))
              wow.secureActions = {}
              Tap()
              local used = {}
              for i, action in ipairs(wow.secureActions) do used[i] = action.value end
              assert.same(slot <= n and { "item:" .. (1000 + slot) } or {}, used, look .. " slot " .. slot)
              CheckNothing(flyout, look .. " closed")
            end
          end
        end)
      end
    end

    it("matches the tap all the way around, and the drawn direction is the nearest one", function()
      Know("circular")
      local ring, flyout = NewRing(Entries(5))
      for step = 0, 47 do
        local angle = step * 2 * PI / 48 + 0.01
        Center()
        Tap()
        wow.SetStick(STICK, math.sin(angle), math.cos(angle))
        Poll()
        local slot = flyout.aimed
        local at = ICONS[slot]
        -- The angle between the stick and the drawn icon, at most half of a 45 degree slot (plus rounding).
        local dot = (at[1] * math.sin(angle) + at[2] * math.cos(angle)) / math.sqrt(at[1] ^ 2 + at[2] ^ 2)
        assert.is_true(math.acos(math.min(1, dot)) <= PI / 8 + 0.02, "step " .. step)
        CheckAimed(flyout, "circular", slot, slot <= 5)
        wow.secureActions = {}
        Tap()
        assert.equal(flyout.aimed, nil)
        assert.equal(slot <= 5 and "item:" .. (1000 + slot) or nil,
          wow.secureActions[1] and wow.secureActions[1].value, "step " .. step)
        assert.is_false(ring:IsOpen())
      end
    end)

    it("clears everything in the dead zone and with no readable stick, from an entry and an empty slot", function()
      Know("circular")
      local _, flyout = NewRing(Entries(3))
      local pad = _G.C_GamePad
      local losses = {
        ["dead zone"] = function() AimAt(1, 0.49) end,
        centered = Center,
        disconnected = function() wow.gamepadState = nil end,
        ["no API"] = function() _G.C_GamePad = nil end,
        ["raising API"] = function() _G.C_GamePad = { GetDeviceMappedState = function() error("x") end } end,
        -- A full push to the right, which would select slot 3 if it weren't secret.
        secret = function()
          wow.SetStick(STICK, 0.875, 0)
          _G.issecretvalue = function(value) return value == 0.875 end
        end,
      }
      Tap()
      for name, lose in pairs(losses) do
        for _, slot in ipairs({ 2, 6 }) do
          AimAt(slot)
          Poll()
          CheckAimed(flyout, "circular", slot, slot == 2)
          lose()
          Poll()
          CheckNothing(flyout, name)
          _G.C_GamePad, _G.issecretvalue = pad, nil
        end
      end
    end)

    it("selects at exactly the dead zone's edge, as the tap does", function()
      local _, flyout = NewRing(Entries(3))
      Tap()
      wow.SetStick(STICK, 0, 0.5)
      Poll()
      assert.equal(1, flyout.selected)
    end)

    it("reads the stick on the first frame, then at most every HIGHLIGHT_POLL seconds", function()
      local _, flyout = NewRing(Entries(3))
      AimAt(3)
      Tap()
      CheckNothing(flyout, "before the first frame")
      wow.RunOnUpdate(0.001)
      assert.equal(3, flyout.selected)
      AimAt(2)
      wow.RunOnUpdate(RingDisplay.HIGHLIGHT_POLL * 0.6)
      assert.equal(3, flyout.selected)
      wow.RunOnUpdate(RingDisplay.HIGHLIGHT_POLL * 0.6)
      assert.equal(2, flyout.selected)
    end)

    it("starts clear each time it opens, and an edit while it's open clears it", function()
      local ring, flyout = NewRing(Entries(3))
      Tap()
      AimAt(2)
      Poll()
      wow.PressKey("PAD2")
      CheckNothing(flyout, "closed with B")
      Tap()
      CheckNothing(flyout, "open again")
      Poll()
      assert.equal(2, flyout.selected)
      assert.is_true(RingDisplay.Layout(ring))
      CheckNothing(flyout, "laid out again")
    end)
  end)

  describe("the art (AC16)", function()
    it("uses the shape it's given, and circular for anything else", function()
      Know("circular", "square")
      local ring, flyout = NewRing(Entries(3))
      CheckArt(flyout, "circular") -- as built
      for _, case in ipairs({ { "square", "square" }, { "circular", "circular" }, { "square", "square" },
        { "Square", "circular" }, { "square", "square" }, { "flat", "circular" }, { "square", "square" } }) do
        RingFlyout.SetShape(ring, case[1])
        CheckArt(flyout, case[2])
      end
      RingFlyout.SetShape(ring, nil)
      CheckArt(flyout, "circular")
    end)

    for _, part in ipairs(PARTS) do
      it("without the square " .. part .. ", square uses circular", function()
        Know("circular", "square")
        wow.knownAtlases[Atlas("square", part)] = nil
        local ring, flyout = NewRing(Entries(3))
        RingFlyout.SetShape(ring, "square")
        CheckArt(flyout, "circular")
        Tap()
        assert.is_true(flyout.root:IsVisible())
      end)

      it("without the circular " .. part .. ", circular is flat and square still has its art", function()
        Know("circular", "square")
        wow.knownAtlases[Atlas("circular", part)] = nil
        local ring, flyout = NewRing(Entries(3))
        CheckFlat(flyout)
        -- Art and flat, back and forth: nothing is left from the other one.
        for _ = 1, 2 do
          RingFlyout.SetShape(ring, "square")
          CheckArt(flyout, "square")
          RingFlyout.SetShape(ring, "circular")
          CheckFlat(flyout)
        end
        Tap()
        assert.is_true(flyout.root:IsVisible())
      end)

      it("without both shapes' " .. part .. ", both shapes are flat", function()
        Know("circular", "square")
        wow.knownAtlases[Atlas("square", part)] = nil
        wow.knownAtlases[Atlas("circular", part)] = nil
        local ring, flyout = NewRing(Entries(3))
        RingFlyout.SetShape(ring, "square")
        CheckFlat(flyout)
      end)
    end

    for _, atlas in ipairs(SHARED) do
      it("without " .. atlas .. ", both shapes are flat", function()
        Know("circular", "square")
        wow.knownAtlases[atlas] = nil
        local ring, flyout = NewRing(Entries(3))
        for _, shape in ipairs({ "square", "circular" }) do
          RingFlyout.SetShape(ring, shape)
          CheckFlat(flyout)
        end
        Tap()
        assert.is_true(flyout.root:IsVisible())
      end)
    end

    it("needs exactly the seven atlases it draws for a shape", function()
      for _, shape in ipairs({ "circular", "square" }) do
        ns = wow.LoadAddon()
        Ring, RingDisplay, RingFlyout = ns.Ring, ns.RingDisplay, ns.RingFlyout
        local asked = {}
        local real = C_Texture.GetAtlasInfo
        C_Texture.GetAtlasInfo = function(atlas)
          asked[atlas] = true
          return real(atlas)
        end
        Know(shape)
        local ring, flyout = NewRing(Entries(3))
        RingFlyout.SetShape(ring, shape)
        CheckArt(flyout, shape)
        local drawn = {}
        for _, frame in ipairs(Tree(flyout.root)) do
          for _, texture in ipairs(frame.textures or {}) do
            if texture:GetAtlas() then drawn[texture:GetAtlas()] = true end
          end
        end
        local needed = { [SHARED[1]] = true, [SHARED[2]] = true }
        for _, part in ipairs(PARTS) do needed[Atlas(shape, part)] = true end
        assert.same(needed, drawn)
        for atlas in pairs(asked) do
          if atlas:find("^gamepad%-flyout%-" .. shape) then assert.is_true(needed[atlas], atlas) end
        end
      end
    end)

    it("is flat without C_Texture or ControllerUI, and the ring still opens", function()
      _G.C_Texture = nil
      local _, flyout = NewRing(Entries(3))
      CheckFlat(flyout)
      ns = wow.LoadAddon()
      Ring, RingDisplay, RingFlyout = ns.Ring, ns.RingDisplay, ns.RingFlyout
      Ring.RefreshStickIndex()
      Know("circular", "square")
      ns.ControllerUI = nil
      _, flyout = NewRing(Entries(3))
      CheckFlat(flyout)
      Tap()
      assert.is_true(flyout.root:IsVisible())
    end)

    it("checks the atlases once, when it's built", function()
      local ring, flyout = NewRing(Entries(3))
      Know("circular", "square")
      RingFlyout.SetShape(ring, "square")
      CheckFlat(flyout)
    end)

    it("works without SetSwipeTexture", function()
      Know("circular", "square")
      local create = _G.CreateFrame
      ns = wow.LoadAddon({ beforeLoad = function()
        _G.CreateFrame = function(...)
          local frame = create(...)
          if frame.frameType == "Cooldown" then frame.SetSwipeTexture = false end
          return frame
        end
      end })
      Ring, RingDisplay, RingFlyout = ns.Ring, ns.RingDisplay, ns.RingFlyout
      Know("circular", "square")
      local ring, flyout = NewRing(Entries(3))
      RingFlyout.SetShape(ring, "square")
      assert.equal("square", flyout.look)
      assert.is_nil(flyout.entries[1].cooldown.swipeCalls)
    end)

    for _, slot in ipairs({ 2, 6 }) do
      it("changing shape while open in combat keeps the selection (slot " .. slot .. " of 3 entries)", function()
        Know("square") -- circular is flat, so this goes from art to flat and back
        local ring, flyout = NewRing(Entries(3))
        RingFlyout.SetShape(ring, "square")
        wow.inCombat = true
        Tap()
        AimAt(slot)
        Poll()
        CheckAimed(flyout, "square", slot, slot == 2)
        for _ = 1, 2 do
          RingFlyout.SetShape(ring, "circular")
          CheckFlat(flyout)
          CheckAimed(flyout, "flat", slot, slot == 2)
          RingFlyout.SetShape(ring, "square")
          CheckArt(flyout, "square")
          CheckAimed(flyout, "square", slot, slot == 2)
        end
        assert.is_true(flyout.root:IsVisible())
      end)
    end

    it("changing shape while open moves the arrow from its square to its circular place", function()
      Know("circular", "square")
      local ring, flyout = NewRing(Entries(8))
      RingFlyout.SetShape(ring, "square")
      Tap()
      AimAt(3)
      Poll()
      CheckAimed(flyout, "square", 3, true)
      RingFlyout.SetShape(ring, "circular")
      CheckAimed(flyout, "circular", 3, true)
    end)

    it("setting the same shape again redraws nothing", function()
      Know("circular", "square")
      local ring, flyout = NewRing(Entries(3))
      RingFlyout.SetShape(ring, "square")
      local swipes = flyout.entries[1].cooldown.swipeCalls
      RingFlyout.SetShape(ring, "square")
      assert.equal(swipes, flyout.entries[1].cooldown.swipeCalls)
    end)

    it("a shape change that failed partway is done again next time", function()
      Know("circular", "square")
      local ring, flyout = NewRing(Entries(3))
      flyout.center.mask.SetAtlas = function() error("boom") end
      assert.has_error(function() RingFlyout.SetShape(ring, "square") end)
      flyout.center.mask.SetAtlas = nil
      RingFlyout.SetShape(ring, "square")
      CheckArt(flyout, "square")
    end)
  end)

  describe("combat (AC17)", function()
    it("opening, updating, aiming, changing shape and closing only change what's already built", function()
      Know("square") -- circular is flat, so each shape change goes between art and flat
      local ring, flyout = NewRing(Entries(3))
      local tree, created, writes, calls = Tree(ring.frame), {}, {}, {}
      assert.is_true(#tree > 27)
      local frames = #wow.frames
      -- The calls are recorded and checked afterwards, outside any pcall.
      for _, frame in ipairs(wow.frames) do
        for _, name in ipairs({ "CreateTexture", "CreateFontString", "CreateMaskTexture", "CreateAnimationGroup" }) do
          frame[name] = function() created[#created + 1] = name end
        end
      end
      for _, frame in ipairs(tree) do
        local real = frame.SetAttribute
        frame.SetAttribute = function(self, ...)
          -- The secure handle's own Show and Hide write this one on the ring frame.
          if self ~= ring.frame or (...) ~= "statehidden" then writes[#writes + 1] = tostring((...)) end
          return real(self, ...)
        end
      end
      for _, name in ipairs({ "SetPoint", "ClearAllPoints", "SetSize", "SetParent", "SetAllPoints",
        "SetFrameLevel" }) do
        for _, frame in ipairs({ ring.frame, flyout.root, ring.display.overlay }) do
          frame[name] = function() calls[#calls + 1] = name end
        end
      end
      local realCreate, newFrames = _G.CreateFrame, 0
      _G.CreateFrame = function(...)
        newFrames = newFrames + 1
        return realCreate(...)
      end
      wow.inCombat = true
      for _ = 1, 2 do
        Center()
        Tap()
        assert.is_true(flyout.root:IsVisible())
        for _, slot in ipairs({ 2, 6, 3 }) do
          AimAt(slot)
          Poll()
          RingDisplay.Update(ring)
          RingFlyout.SetShape(ring, "square")
          assert.equal("square", flyout.look)
          RingFlyout.SetShape(ring, "circular")
          assert.equal("flat", flyout.look)
        end
        wow.PressKey("PAD2")
        assert.is_false(flyout.root:IsVisible())
      end
      assert.same({}, created)
      assert.same({}, writes)
      assert.same({}, calls)
      assert.equal(0, newFrames)
      assert.equal(frames, #wow.frames)
      assert.equal(#tree, #Tree(ring.frame))
      assert.same({}, wow.blocked)
      assert.same({}, wow.errors)
    end)

    it("the ring frame is still protected, and its place never changes", function()
      local ring = NewRing(Entries(3))
      wow.inCombat = true
      Tap()
      assert.is_true((ring.frame:IsProtected()))
      assert.same({ "CENTER", _G.UIParent, "CENTER", 0, 0 }, { ring.frame:GetPoint(1) })
      assert.equal(1, ring.frame:GetNumPoints())
    end)
  end)

  describe("what the tooltip module is told (for T6)", function()
    local log, ring, flyout

    -- Each call as a line. The state when it's made is part of it, so the order is checked too.
    local function Fake()
      log = {}
      local function Record(name)
        return function(root, info, ...)
          assert(select("#", ...) == 0)
          log[#log + 1] = name .. " " .. (info and info.name or "nil") .. " selected="
            .. tostring(flyout.selected) .. " lit=" .. table.concat(Highlighted(flyout), ",")
            .. (root == flyout.root and "" or " WRONG ROOT") .. (root:IsVisible() and "" or " hidden")
        end
      end
      ns.RingFlyoutTooltip = { SelectionChanged = Record("selection"), DataUpdated = Record("data"),
        Hidden = Record("hidden") }
    end
    local function Took()
      local lines = log
      log = {}
      return lines
    end

    before_each(function()
      ring, flyout = NewRing(Entries(3))
      Fake()
    end)

    it("a whole session: each call once, in order, after the drawing", function()
      Tap()
      Poll()
      assert.same({}, Took()) -- opening with the stick centered
      AimAt(2)
      Poll()
      assert.same({ "selection Item2 selected=2 lit=2" }, Took())
      Poll()
      Poll()
      assert.same({}, Took()) -- still on slot 2
      RingDisplay.Update(ring)
      assert.same({ "data Item2 selected=2 lit=2" }, Took())
      AimAt(3)
      Poll()
      assert.same({ "selection Item3 selected=3 lit=3" }, Took())
      AimAt(6)
      Poll()
      assert.same({ "selection nil selected=nil lit=" }, Took())
      AimAt(7)
      Poll()
      Center()
      Poll()
      RingDisplay.Update(ring)
      assert.same({}, Took()) -- empty slots and the dead zone: still nothing selected
      AimAt(1)
      Poll()
      wow.PressKey("PAD2")
      assert.same({ "selection Item1 selected=1 lit=1", "hidden nil selected=nil lit= hidden" }, Took())
    end)

    it("DataUpdated passes the data just read", function()
      Tap()
      AimAt(2)
      Poll()
      Took()
      wow.items[1002].name = "Renamed"
      RingDisplay.Update(ring)
      assert.same({ "data Renamed selected=2 lit=2" }, Took())
    end)

    it("Hidden comes once for each close, even with nothing selected", function()
      for _, close in ipairs({ Tap, function() wow.PressKey("PAD2") end, function() ring:Close() end }) do
        Tap()
        close()
        assert.same({ "hidden nil selected=nil lit= hidden" }, Took())
      end
      AimAt(2)
      Tap()
      Poll()
      Took()
      Tap() -- uses the entry
      assert.same({ "hidden nil selected=nil lit= hidden" }, Took())
      assert.is_true(ring:SetSlices(Entries(2))) -- closed: there's nothing to tell
      RingDisplay.Update(ring)
      assert.same({}, Took())
    end)

    it("an edit or a style change while it's open clears the selection first", function()
      Tap()
      AimAt(2)
      Poll()
      Took()
      assert.is_true(RingDisplay.Layout(ring))
      assert.same({ "selection nil selected=nil lit=" }, Took())
      Poll()
      Took()
      assert.is_true(RingDisplay.SetStyle(ring, "ring"))
      assert.same({ "selection nil selected=nil lit=", "hidden nil selected=nil lit= hidden" }, Took())
    end)

    it("changing shape, the same style again and Ring style tell it nothing", function()
      Know("square")
      Tap()
      AimAt(2)
      Poll()
      Took()
      RingFlyout.SetShape(ring, "square")
      assert.is_true(RingDisplay.SetStyle(ring, "flyout"))
      assert.same({}, Took())
      wow.PressKey("PAD2")
      assert.is_true(RingDisplay.SetStyle(ring, "ring"))
      Took()
      Tap()
      Poll()
      RingDisplay.Update(ring)
      wow.PressKey("PAD2")
      assert.same({}, Took())
    end)

    it("a missing module, or one without the functions, is fine", function()
      for _, module in ipairs({ false, "x", {}, { Hidden = 1, SelectionChanged = {} } }) do
        ns.RingFlyoutTooltip = module or nil
        Tap()
        AimAt(2)
        Poll()
        assert.equal(2, flyout.selected)
        RingDisplay.Update(ring)
        wow.PressKey("PAD2")
        CheckNothing(flyout, "closed")
      end
    end)

    it("an error in it is reported, and the flyout carries on", function()
      local function Boom() error("boom") end
      ns.RingFlyoutTooltip = { SelectionChanged = Boom, DataUpdated = Boom, Hidden = Boom }
      Tap()
      AimAt(2)
      Poll()
      TakeErrors(1)
      assert.same({ 2 }, Highlighted(flyout))
      RingDisplay.Update(ring)
      TakeErrors(1)
      wow.PressKey("PAD2")
      TakeErrors(1)
      CheckNothing(flyout, "closed")
      assert.is_false(ring:IsOpen())
    end)
  end)

  it("every function does nothing for a ring without a flyout", function()
    for _, ring in ipairs({ {}, { display = {} } }) do
      assert.has_no.errors(function()
        RingFlyout.Clear(ring)
        RingFlyout.UpdateSelection(ring)
        RingFlyout.SetShape(ring, "square")
        RingFlyout.Layout(ring)
        RingFlyout.Update(ring)
      end)
    end
  end)
end)
