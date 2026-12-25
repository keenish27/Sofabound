-- RingFlyout: drawing the flyout and its selection (spec 023 T5: AC10, AC11, AC16, AC17), and, with
-- real flyouts opened at real (fake) buttons, its placement, tooltip and combat tests (T6: AC12 to
-- AC17). The style switch is in ring_display_spec.lua, the picks in both styles are in
-- ring_spec.lua, and the tooltip's own rules are in ring_flyout_tooltip_spec.lua.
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

  -- The gamepad action bars, with a 1000 x 800 UIParent and scales of 1 unless a test changes them.
  local function MakeBars()
    wow.InstallMacros()
    wow.InstallActionBar()
    _G.UIParent.stubRect = { 0, 0, 1000, 800 }
    return wow.MakeGamepadActionBar()
  end

  -- Puts ring `id`'s macro in the slot `button` shows, with the button's center at x, y.
  local function Hold(button, id, x, y)
    local names = ns.RingData.Names(id)
    if GetMacroIndexByName(names.macro) == 0 then CreateMacro(names.macro, 11, "/click " .. names.button, true) end
    wow.actions[button.action] = { type = "macro", id = GetMacroIndexByName(names.macro) }
    button.stubCenter = { x, y }
  end

  -- The root's only point, whole: at x, y from UIParent's bottom left, or the center of the screen.
  local function CheckAt(flyout, x, y, label)
    assert.equal(1, flyout.root:GetNumPoints(), label)
    local point, relative, relativePoint, px, py = flyout.root:GetPoint(1)
    assert.equal(_G.UIParent, relative, label)
    assert.same({ "CENTER", "BOTTOMLEFT" }, { point, relativePoint }, label)
    assert.is_true(near(px, x) and near(py, y), (label or "") .. " at " .. px .. ", " .. py)
  end
  local function CheckCentered(flyout, label)
    assert.equal(1, flyout.root:GetNumPoints(), label)
    assert.same({ "CENTER", _G.UIParent, "CENTER", 0, 0 }, { flyout.root:GetPoint(1) }, label)
    assert.equal("circular", flyout.look, label)
  end

  -- Every frame under `frame`, itself included.
  local function Tree(frame, list)
    list = list or {}
    list[#list + 1] = frame
    for _, child in ipairs(frame.children) do Tree(child, list) end
    return list
  end

  -- The button hint (spec 043) or one of its icons.
  local function InHint(flyout, frame) return frame == flyout.hint or frame:GetParent() == flyout.hint end

  before_each(function()
    ns = wow.LoadAddon()
    Ring, RingDisplay, RingFlyout = ns.Ring, ns.RingDisplay, ns.RingFlyout
    Ring.RefreshStickIndex()
    Center()
    for i = 1, 8 do wow.items[1000 + i] = { spell = true, name = "Item" .. i, icon = 7000 + i, count = i } end
    wow.items[BREAD] = { spell = true, name = "Bread", icon = 1001, count = 5 }
    wow.items[WATER] = { spell = true, name = "Water", icon = 1004, count = 0 }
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

  it("loads after RingDisplay.lua, right after RingFlyoutTooltip.lua and right before Ring.lua", function()
    local pos = {}
    for i, file in ipairs(wow.TocFiles()) do pos[file] = i end
    assert.equal(pos["RingDisplay.lua"] + 1, pos["RingFlyoutTooltip.lua"])
    assert.equal(pos["RingFlyoutTooltip.lua"] + 1, pos["RingFlyout.lua"])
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
      assert.equal(30, #tree) -- root, 8 x (entry, cooldown, count frame), center icon, arrow, hint and its two icons
      for _, frame in ipairs(tree) do
        assert.same({ false, false }, { frame:IsProtected() })
        assert.is_false(frame:IsMouseEnabled())
        assert.is_nil(frame:GetName())
        assert.same({}, frame.attributes)
        for _, script in ipairs({ "OnClick", "PreClick", "PostClick", "OnMouseDown", "OnEnter" }) do
          assert.is_nil(frame:GetScript(script))
        end
        assert.equal(InHint(flyout, frame) and "SmartNavigationIgnoredTemplate"
          or frame.frameType == "Cooldown" and "CooldownFrameTemplate" or nil, frame.template)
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
        for _, text in ipairs(InHint(flyout, frame) and {} or frame.fontStrings) do
          assert.equal("NumberFontNormal", text.template)
          texts = texts + 1
        end
      end
      assert.equal(8, texts) -- one count per entry, nothing else
    end)

    it("the mount being ridden shows the active icon, not greyed, until it isn't active", function()
      for _, style in ipairs({ "flyout", "ring" }) do
        local slices = { { kind = "mount", id = MOUNT }, { kind = "item", id = BREAD } }
        local ring = Ring.New({ id = style == "flyout" and "F" or "R", slices = slices })
        ring:SetSlices(slices)
        assert.is_true(RingDisplay.SetStyle(ring, style))
        local function Draw()
          RingDisplay.Update(ring)
          local list = style == "flyout" and ring.display.flyout.entries or ring.display.slices
          return list[1], list[2]
        end
        local mount = wow.mounts[MOUNT]
        mount.isActive, mount.isUsable = true, false
        wow.inCombat = true
        local one, two = Draw()
        assert.equal("Interface\\Icons\\Spell_Nature_WispSplode", one.icon:GetTexture(), style)
        assert.is_false(one.icon:IsDesaturated(), style)
        assert.is_false(one.greyed, style)
        assert.equal(1001, two.icon:GetTexture(), style)
        if style == "flyout" then -- the center shows slice 1's own icon
          assert.equal(3001, ring.display.flyout.center.icon:GetTexture())
        end
        -- The data keeps the mount's own icon.
        assert.equal(3001, RingDisplay.EntryInfo({ kind = "mount", id = MOUNT }).icon)
        mount.isActive = false
        one = Draw()
        assert.equal(3001, one.icon:GetTexture(), style)
        assert.is_true(one.greyed, style)
        mount.isUsable = true
        wow.inCombat = false
      end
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

    -- Spec 030 T2: Ring.SetSlices now writes emote slices to the button.
    it("an emote slice built by SetSlices shows the emote icon, no count, never greyed, and its name to the "
      .. "tooltip (spec 030 T2)", function()
      wow.InstallEmotes()
      ns.RingEmotes.ResetCache()
      local names = {}
      ns.RingFlyoutTooltip = {
        SelectionChanged = function(_, info) names[#names + 1] = info and info.name or "nil" end,
        DataUpdated = function() end, Hidden = function() end,
      }
      local ring, flyout = NewRing({ { kind = "emote", id = "DANCE" }, { kind = "item", id = BREAD } })
      for _, combat in ipairs({ false, true }) do
        wow.inCombat = combat
        Tap()
        RingDisplay.Update(ring)
        local entry = flyout.entries[1]
        assert.equal(3750314, entry.icon:GetTexture())
        assert.is_false(entry.count:IsShown())
        assert.is_false(entry.greyed)
        assert.is_false(entry.icon:IsDesaturated())
        assert.equal(3750314, flyout.center.icon:GetTexture())
        AimAt(1)
        Poll()
        wow.PressKey("PAD2")
        Center()
      end
      assert.same({ "Dance", "Dance" }, names) -- once per session (a close tells Hidden)
      ns.RingEmotes.ResetCache()
      assert.same({}, wow.errors)
      assert.same({}, wow.blocked)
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

    it("shows a secret count as it is; a secret cooldown shows and greys for a spell, but not an item", function()
      -- Ordinary values marked as secret: without the guards, 0 and this cooldown would both grey.
      local secrets = { [0] = true, [777] = true }
      wow.items[WATER].cooldown = { start = 777, duration = 60, enable = true }
      local object = {}
      wow.spells[HEAL].cooldown = { startTime = 777, duration = 60, isEnabled = true, isActive = true,
        modRate = 1, isOnGCD = false }
      wow.spells[HEAL].cooldownObject = object
      _G.issecretvalue = function(value) return secrets[value] == true end
      local _, flyout = NewRing({ { kind = "item", id = WATER }, { kind = "spell", id = HEAL } })
      Tap()
      assert.equal(0, flyout.entries[1].count:GetText()) -- not turned into a string
      assert.is_true(flyout.entries[1].count:IsShown())
      assert.is_false(flyout.entries[1].greyed)
      assert.is_nil(flyout.entries[1].cooldown.cooldown)
      assert.is_true(flyout.entries[2].greyed)
      assert.equal(object, flyout.entries[2].cooldown.cooldown.object)
    end)

    it("redraws an open flyout on the existing update events, in combat too", function()
      ns = wow.LoadAndInit({ savedVariables = {
        SofaboundCharDB = { rings = { list = { { id = "1", style = "flyout",
          slices = { { kind = "item", id = BREAD } } } } } },
      } })
      RingDisplay = ns.RingDisplay
      local flyout = ns.Rings.Get("1").display.flyout
      wow.items[BREAD] = { spell = true, name = "Bread", icon = 1001, count = 5 }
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
      for mode = 1, 4 do
        local combat, moved = mode % 2 == 0, mode > 2
        it(look .. ": each direction lights the entry A uses, or marks the empty slot, combat = "
          .. tostring(combat) .. ", at a button = " .. tostring(moved), function()
          if look ~= "flat" then Know(look) end
          local ring, flyout = NewRing({})
          if moved then
            Hold(MakeBars().buttons.Right[look == "circular" and "Right" or "Left"][2], "1", 400, 300)
          end
          for _, n in ipairs({ 8, 3 }) do
            wow.inCombat = false
            assert.is_true(ring:SetSlices(Entries(n)))
            wow.inCombat = combat
            for slot = 1, 8 do
              Center()
              OpenPressA()
              assert.is_true(flyout.root:IsVisible())
              if moved then CheckAt(flyout, 400, 300) else RingFlyout.SetShape(ring, look) end
              assert.equal(look, flyout.look)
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
              wow.PressKey("PAD1")
              if slot > n then Tap() end -- A left it open
              local used = {}
              for i, action in ipairs(wow.secureActions) do used[i] = action.value end
              assert.same(slot <= n and { "item:" .. (1000 + slot) } or {}, used, look .. " slot " .. slot)
              CheckNothing(flyout, look .. " closed")
            end
          end
          if moved then assert.same({}, wow.GamepadActionBarProblems()) end
        end)
      end
    end

    it("matches A all the way around, and the drawn direction is the nearest one", function()
      Know("circular")
      local ring, flyout = NewRing(Entries(5))
      for step = 0, 47 do
        local angle = step * 2 * PI / 48 + 0.01
        Center()
        OpenPressA()
        wow.SetStick(STICK, math.sin(angle), math.cos(angle))
        Poll()
        local slot = flyout.aimed
        local at = ICONS[slot]
        -- The angle between the stick and the drawn icon, at most half of a 45 degree slot (plus rounding).
        local dot = (at[1] * math.sin(angle) + at[2] * math.cos(angle)) / math.sqrt(at[1] ^ 2 + at[2] ^ 2)
        assert.is_true(math.acos(math.min(1, dot)) <= PI / 8 + 0.02, "step " .. step)
        CheckAimed(flyout, "circular", slot, slot <= 5)
        wow.secureActions = {}
        wow.PressKey("PAD1")
        if slot > 5 then Tap() end -- A left it open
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

    it("redraws nothing while the stick is held still, on an entry, an empty slot or in the dead zone", function()
      Know("circular")
      local _, flyout = NewRing(Entries(3))
      Tap()
      local points, draws = 0, 0
      local function Count(region, name, add)
        local real = region[name]
        region[name] = function(...)
          add()
          return real(...)
        end
      end
      Count(flyout.arrow, "SetPoint", function() points = points + 1 end)
      Count(flyout.arrow, "SetShown", function() draws = draws + 1 end)
      for _, case in ipairs({ { 2, 1 }, { 6, 0 }, { false, 0 } }) do
        if case[1] then AimAt(case[1]) else Center() end
        points, draws = 0, 0
        Poll()
        assert.same({ case[2], 1 }, { points, draws }) -- the change itself is drawn once
        points, draws = 0, 0
        for _ = 1, 4 do Poll() end
        assert.same({ 0, 0 }, { points, draws })
      end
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

  -- Spec 026 T3 (AC10): while a flick holds a stick direction, the flyout's highlight, direction
  -- indicator and tooltip show the slot the release will use (Ring.GetFlickAim); otherwise the live stick.
  describe("the flick's remembered aim (spec 026 AC10)", function()
    local log
    local function Push(key) assert.is_true(wow.KeyDown(key)) end
    local function Release(key) assert.is_true(wow.ReleaseKey(key)) end
    local function CopyAttributes(frame)
      local copy = {}
      for k, v in pairs(frame.attributes) do copy[k] = v end
      return copy
    end
    local function Fake(flyout)
      log = {}
      local function Record(name)
        return function(_, info)
          log[#log + 1] = name .. " " .. (info and info.name or "nil") .. " selected=" .. tostring(flyout.selected)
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
      assert.is_true(Ring.SetFlickEnabled(true))
    end)

    for _, combat in ipairs({ false, true }) do
      it("a held direction keeps the selection on flick-aim, told once; a lost release keeps it, combat = "
        .. tostring(combat), function()
        Know("circular")
        local ring, flyout = NewRing(Entries(3))
        Fake(flyout)
        wow.inCombat = combat
        Tap()
        Poll()
        CheckNothing(flyout, "opened centered")
        AimAt(3)
        Push("PADRSTICKRIGHT")
        Poll()
        CheckAimed(flyout, "circular", 3, true)
        assert.same({ "selection Item3 selected=3" }, Took())
        AimAt(2) -- no key event: the remembered slot stays
        Poll()
        Poll()
        CheckAimed(flyout, "circular", 3, true)
        assert.same({}, Took())
        Center() -- a lost release
        Poll()
        CheckAimed(flyout, "circular", 3, true)
        assert.same({}, Took())
        assert.is_true(ring:IsOpen())
        -- A DOWN for another key moves the remembered aim: told once more.
        AimAt(1)
        Push("PADRSTICKUP")
        Poll()
        CheckAimed(flyout, "circular", 1, true)
        assert.same({ "selection Item1 selected=1" }, Took())
      end)
    end

    it("a remembered empty slot shows the greyed indicator and no highlight", function()
      Know("circular")
      local _, flyout = NewRing(Entries(3))
      Fake(flyout)
      Tap()
      AimAt(2)
      Poll()
      Took()
      AimAt(6)
      Push("PADRSTICKLEFT")
      AimAt(2)
      Poll()
      CheckAimed(flyout, "circular", 6, false)
      assert.same({ "selection nil selected=nil" }, Took())
    end)

    it("with no key marked it follows the live stick; after a close the next opening does too", function()
      Know("circular")
      local ring, flyout = NewRing(Entries(3))
      Tap()
      AimAt(2)
      Poll()
      CheckAimed(flyout, "circular", 2, true)
      AimAt(3)
      Push("PADRSTICKRIGHT")
      Release("PADRSTICKRIGHT") -- an UP with the stick out: cancelled, unmarked
      AimAt(1)
      Poll()
      CheckAimed(flyout, "circular", 1, true)
      AimAt(3)
      Push("PADRSTICKRIGHT")
      wow.PressKey("PAD2")
      assert.is_false(ring:IsOpen())
      AimAt(2)
      Tap()
      Poll()
      CheckAimed(flyout, "circular", 2, true)
    end)

    it("the selection is what the release uses", function()
      local ring, flyout = NewRing(Entries(3))
      Tap()
      AimAt(3)
      Push("PADRSTICKRIGHT")
      AimAt(2)
      Poll()
      assert.equal(3, flyout.selected)
      wow.secureActions = {}
      Center()
      Release("PADRSTICKRIGHT")
      assert.equal(1, #wow.secureActions)
      assert.equal("item:1003", wow.secureActions[1].value)
      assert.is_false(ring:IsOpen())
    end)

    for _, combat in ipairs({ false, true }) do
      it("selection updates write no attribute, combat = " .. tostring(combat), function()
        local ring, flyout = NewRing(Entries(3))
        Fake(flyout)
        wow.inCombat = combat
        Tap()
        AimAt(3)
        Push("PADRSTICKRIGHT")
        local frames = { ring.button, ring.frame, Ring.GetHeader(), _G[Ring.FLICK_NAMES.KeyUp],
          _G[Ring.FLICK_NAMES.KeyDown], _G[Ring.FLICK_NAMES.KeyLeft], _G[Ring.FLICK_NAMES.KeyRight] }
        local before = {}
        for i, frame in ipairs(frames) do before[i] = CopyAttributes(frame) end
        for slot = 1, 8 do
          AimAt(slot)
          Poll()
          RingDisplay.Update(ring)
        end
        local after = {}
        for i, frame in ipairs(frames) do after[i] = CopyAttributes(frame) end
        assert.same(before, after)
        assert.equal(3, flyout.selected)
      end)
    end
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
          for _, texture in ipairs(not InHint(flyout, frame) and frame.textures or {}) do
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
        wow.inCombat = true
        Tap()
        RingFlyout.SetShape(ring, "square") -- opening set the circular shape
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
      Tap()
      RingFlyout.SetShape(ring, "square")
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
          frame[name] = function() calls[#calls + 1] = (frame == flyout.root and "root " or "") .. name end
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
      -- Only the root moves: once each time it opens.
      assert.same({ "root ClearAllPoints", "root SetPoint", "root ClearAllPoints", "root SetPoint" }, calls)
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

  describe("what the tooltip module is told", function()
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

    for _, part in ipairs({ "highlight", "indicator", "arrow" }) do
      it("a drawing error (" .. part .. ") while it hides is reported, and Hidden still comes", function()
        Know("circular")
        Tap()
        AimAt(2)
        Poll()
        Took()
        local region = part == "highlight" and flyout.entries[2].highlight or flyout[part]
        region.SetShown = function() error("boom") end
        wow.PressKey("PAD2")
        assert.equal(1, #log)
        assert.equal(1, (log[1]:find("hidden nil selected=nil", 1, true)))
        assert.is_false(ring:IsOpen())
        TakeErrors(1)
        -- Once drawing works again, the next open is clean.
        region.SetShown = nil
        Center()
        Tap()
        Poll()
        CheckNothing(flyout, "open again")
      end)
    end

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

  describe("where it opens (T6: AC14, AC15, AC16)", function()
    local bar, buttons, ring, flyout
    local NAN, INF = 0 / 0, math.huge

    local function Open()
      Center()
      Tap()
      assert.is_true(flyout.root:IsVisible())
    end
    local function Close()
      wow.PressKey("PAD2")
      assert.is_false(flyout.root:IsVisible())
    end

    before_each(function()
      Know("circular", "square")
      ring, flyout = NewRing(Entries(3))
      bar = MakeBars()
      buttons = bar.buttons
      wow.chat, wow.macroCalls, wow.actionCalls = {}, {}, {}
    end)

    after_each(function()
      assert.same({}, wow.GamepadActionBarProblems())
      assert.same({}, wow.chat)
      assert.same({}, wow.uiErrors)
      assert.same({ "CENTER", _G.UIParent, "CENTER", 0, 0 }, { ring.frame:GetPoint(1) })
      assert.equal(1, ring.frame:GetNumPoints())
    end)

    it("at every button that can hold the macro, with its shape, in and out of combat", function()
      local opened = 0
      for _, name in ipairs({ "Top", "Left", "Right", "Bottom" }) do
        for side, list in pairs(buttons[name]) do
          for i, button in ipairs(list) do
            if button.action > 0 then
              opened = opened + 1
              wow.inCombat = false
              Hold(button, "1", 300 + opened, 400 + i)
              wow.inCombat = opened % 2 == 0
              button:SetButtonState("PUSHED")
              Open()
              CheckAt(flyout, 300 + opened, 400 + i, name .. " " .. side .. i)
              CheckArt(flyout, side == "Left" and "square" or "circular")
              button:SetButtonState("NORMAL")
              Close()
              wow.actions[button.action] = nil
            end
          end
        end
      end
      assert.equal(28, opened)
    end)

    it("with several visible buttons, at the pushed one, else one on the active bar, else the first", function()
      Hold(buttons.Top.Left[1], "1", 200, 300)
      Hold(buttons.Left.Right[2], "1", 250, 350)
      Hold(buttons.Bottom.Left[3], "1", 300, 400)
      wow.SetGamepadActiveBar("Left")
      buttons.Bottom.Left[3]:SetButtonState("PUSHED")
      Open()
      CheckAt(flyout, 300, 400)
      Close()
      buttons.Bottom.Left[3]:SetButtonState("NORMAL")
      Open()
      CheckAt(flyout, 250, 350)
      Close()
      wow.SetGamepadActiveBar("Right")
      Open()
      CheckAt(flyout, 200, 300)
    end)

    it("at different button, UI and flyout scales, with a UIParent that doesn't start at 0, 0", function()
      local button = buttons.Left.Left[1]
      for _, case in ipairs({
        -- button, UIParent and flyout scale, UIParent's rectangle, button's center, expected x and y
        { 1, 1, 1, { 0, 0, 1000, 800 }, { 400, 300 }, 400, 300 },
        { 0.5, 1, 1, { 0, 0, 1000, 800 }, { 800, 600 }, 400, 300 },
        { 2, 1, 1, { 0, 0, 1000, 800 }, { 200, 150 }, 400, 300 },
        { 1, 0.5, 0.5, { 0, 0, 2000, 1600 }, { 400, 300 }, 800, 600 },
        { 1, 1, 2, { 0, 0, 1000, 800 }, { 400, 300 }, 200, 150 },
        { 1, 1, 1, { 50, 20, 1000, 700 }, { 400, 300 }, 350, 280 },
        { 0.8, 0.64, 1.28, { 100, 50, 1600, 1200 }, { 600, 500 }, 325, 287.5 },
      }) do
        button.effectiveScale, _G.UIParent.effectiveScale, flyout.root.effectiveScale = case[1], case[2], case[3]
        _G.UIParent.stubRect = case[4]
        Hold(button, "1", case[5][1], case[5][2])
        Open()
        CheckAt(flyout, case[6], case[7])
        assert.equal("square", flyout.look)
        Close()
      end
    end)

    it("near each edge and corner, moves only as far as needed to stay on screen", function()
      -- 1000 x 800, and 200 x 200 for the flyout: its center stays within 100 to 900 and 100 to 700.
      for _, x in ipairs({ { 5, 100 }, { 99, 100 }, { 100, 100 }, { 450, 450 }, { 900, 900 }, { 901, 900 },
        { 995, 900 } }) do
        for _, y in ipairs({ { 5, 100 }, { 99, 100 }, { 100, 100 }, { 350, 350 }, { 700, 700 }, { 701, 700 },
          { 795, 700 } }) do
          Hold(buttons.Right.Right[1], "1", x[1], y[1])
          Open()
          CheckAt(flyout, x[2], y[2], x[1] .. ", " .. y[1])
          Close()
        end
      end
      _G.UIParent.stubRect = { 0, 0, 150, 120 } -- smaller than the flyout
      Open()
      CheckAt(flyout, 75, 60)
    end)

    it("the edges use the root's real size", function()
      Hold(buttons.Right.Right[1], "1", 5, 5)
      flyout.root.width, flyout.root.height = 300, 260
      Open()
      CheckAt(flyout, 150, 130)
    end)

    it("moves only the root, and its center icon, slots and arrow move with it", function()
      local function Layout()
        local list = {}
        for i, frame in ipairs(Tree(flyout.root)) do
          if i > 1 then
            local points = frame ~= flyout.hint and frame.points or nil -- the hint can change sides (spec 043)
            list[#list + 1] = { frame, frame.parent, points, frame.allPoints, frame.frameLevel, frame.strata }
          end
        end
        for _, texture in ipairs(flyout.root.textures) do list[#list + 1] = { texture, texture.points } end
        return list
      end
      Open()
      local before = Layout()
      local parent, level, strata = flyout.root:GetParent(), flyout.root:GetFrameLevel(), flyout.root:GetFrameStrata()
      local size = { flyout.root:GetSize() }
      Close()
      Hold(buttons.Top.Right[1], "1", 0, 0)
      Hold(buttons.Left.Right[1], "1", 5, 795)
      Open()
      CheckAt(flyout, 100, 700)
      local after = Layout()
      assert.equal(#before, #after)
      for i, row in ipairs(before) do
        for j = 1, 6 do
          if type(row[j]) == "table" and j > 2 then assert.same(row[j], after[i][j])
          else assert.equal(row[j], after[i][j]) end
        end
      end
      assert.same({ 0, 0 }, Offset(flyout.center, flyout))
      for i = 1, 8 do
        assert.same(ICONS[i], Offset(flyout.entries[i], flyout))
        assert.same(ICONS[i], Offset(flyout.empties[i], flyout))
      end
      assert.equal(parent, flyout.root:GetParent())
      assert.equal(ring.frame, parent)
      assert.equal(level, flyout.root:GetFrameLevel())
      assert.equal(strata, flyout.root:GetFrameStrata())
      assert.same(size, { flyout.root:GetSize() })
    end)

    it("stays there while it's open, whatever changes, and is placed again the next time", function()
      local button = buttons.Left.Left[1]
      Hold(button, "1", 400, 300)
      local finds = 0
      local real = ns.RingFlyoutButton.Find
      ns.RingFlyoutButton.Find = function(...)
        finds = finds + 1
        return real(...)
      end
      local moves = {}
      for _, name in ipairs({ "ClearAllPoints", "SetPoint" }) do
        local method = flyout.root[name]
        flyout.root[name] = function(...)
          moves[#moves + 1] = name
          return method(...)
        end
      end
      Open()
      assert.equal(1, finds)
      assert.same({ "ClearAllPoints", "SetPoint" }, moves)
      local action = button.action
      for _, change in ipairs({
        function() button.stubCenter = { 600, 500 } end,
        function() button.effectiveScale = 0.5 end,
        function() wow.SetGamepadActiveBar("Right") end,
        function() button.action = action + 28 end,
        function() button:Hide() end,
        function() bar.bars.Left:Hide() end,
        function() _G.UIParent.stubRect, _G.UIParent.effectiveScale = { 0, 0, 500, 400 }, 2 end,
        function() RingDisplay.Update(ring) end,
        function() RingDisplay.Layout(ring) end,
        function() RingDisplay.SetStyle(ring, "flyout") end,
        function() AimAt(2) end,
        function() AimAt(6) end,
      }) do
        change()
        for _, event in ipairs({ "SPELL_UPDATE_COOLDOWN", "BAG_UPDATE_DELAYED", "ACTIONBAR_SLOT_CHANGED" }) do
          wow.FireEvent(event)
        end
        wow.AdvanceTime(0.3)
        Poll()
        assert.is_true(flyout.root:IsVisible())
        CheckAt(flyout, 400, 300)
        assert.equal("square", flyout.look)
      end
      assert.equal(1, finds)
      assert.equal(2, #moves)
      Close()
      button.action, button.effectiveScale = action, 1
      button:Show()
      bar.bars.Left:Show()
      _G.UIParent.stubRect, _G.UIParent.effectiveScale = { 0, 0, 1000, 800 }, 1
      Open()
      CheckAt(flyout, 600, 500)
      assert.equal(2, finds)
      assert.equal(4, #moves)
    end)

    it("hiding and showing the whole UI while it's open places it again", function()
      Hold(buttons.Left.Left[1], "1", 400, 300)
      Open()
      buttons.Left.Left[1].stubCenter = { 500, 350 }
      _G.UIParent:Hide()
      CheckAt(flyout, 400, 300)
      _G.UIParent:Show()
      CheckAt(flyout, 500, 350)
    end)

    it("a square button, then a circular one, then none: the right shape each time", function()
      for _ = 1, 2 do
        Hold(buttons.Left.Left[1], "1", 400, 300)
        Open()
        CheckArt(flyout, "square")
        Close()
        buttons.Left.Left[1]:Hide()
        Hold(buttons.Right.Right[1], "1", 500, 300)
        Open()
        CheckArt(flyout, "circular")
        CheckAt(flyout, 500, 300)
        Close()
        buttons.Left.Left[1]:Show()
        buttons.Right.Right[1]:Hide()
        Open()
        CheckArt(flyout, "square")
        Close()
        buttons.Left.Left[1]:Hide()
        Open()
        CheckArt(flyout, "circular")
        CheckCentered(flyout)
        Close()
        buttons.Left.Left[1]:Show()
        buttons.Right.Right[1]:Show()
        wow.actions[buttons.Right.Right[1].action] = nil
      end
    end)

    it("places it once, before clearing the selection and drawing, with the ring's own ID", function()
      local log = {}
      local function Log(owner, name, label)
        local real = owner[name]
        owner[name] = function(...)
          log[#log + 1] = label or name
          return real(...)
        end
      end
      local searched
      local find = ns.RingFlyoutButton.Find
      ns.RingFlyoutButton.Find = function(id, ...)
        searched = { n = select("#", ...), id }
        return find(id, ...)
      end
      Hold(buttons.Left.Left[1], "1", 400, 300)
      Log(flyout.root, "ClearAllPoints")
      Log(flyout.root, "SetPoint")
      Log(RingFlyout, "SetShape")
      Log(RingFlyout, "Clear")
      Log(RingDisplay, "Update")
      Open()
      assert.same({ "ClearAllPoints", "SetPoint", "SetShape", "Clear", "Update" }, log)
      assert.same({ n = 0, "1" }, searched)
    end)

    describe("at the center of the screen, circular, with no error or message", function()
      local button

      -- Opens it at the square button, breaks something, and opens it again. `undo` puts it back.
      local function Check(label, break_, undo)
        Open()
        CheckAt(flyout, 400, 300, label)
        assert.equal("square", flyout.look, label)
        Close()
        local secrets = {}
        break_(function(value) secrets[value] = true end)
        if next(secrets) then _G.issecretvalue = function(value) return secrets[value] == true end end
        local opened = pcall(Tap)
        _G.issecretvalue = function() return false end
        assert.is_true(opened, label)
        assert.is_true(flyout.root:IsVisible(), label)
        CheckCentered(flyout, label)
        assert.same({}, wow.errors, label)
        -- It still works.
        assert.equal(7001, flyout.entries[1].icon:GetTexture(), label)
        undo()
        AimAt(2)
        Poll()
        assert.equal(2, flyout.selected, label)
        Close()
      end

      -- The same for a value of owner[key].
      local function CheckField(label, owner, key, values)
        local real = rawget(owner, key)
        for i = 1, values.n or #values do
          Check(label .. " " .. i, function() owner[key] = values[i] end, function() owner[key] = real end)
        end
      end

      before_each(function()
        button = buttons.Left.Left[1]
        Hold(button, "1", 400, 300)
        wow.macroCalls, wow.actionCalls = {}, {}
      end)

      it("no macro, another ring's macro, or a hidden button, side, bar or frame", function()
        local slot = wow.actions[button.action]
        Check("no macro", function() wow.actions[button.action] = nil end,
          function() wow.actions[button.action] = slot end)
        Check("another ring", function() Hold(button, "10", 400, 300) end,
          function() wow.actions[button.action] = slot end)
        for _, frame in ipairs({ button, bar.sides.Left.Left, bar.bars.Left, bar.unit, bar.root }) do
          Check("hidden", function() frame:Hide() end, function() frame:Show() end)
        end
      end)

      it("missing bars, frames, fields or methods, and ones that raise, are invalid or are secret", function()
        local frame = _G.GamepadMainActionBarFrame
        for _, value in ipairs({ 5, false }) do
          Check("bar frame", function() _G.GamepadMainActionBarFrame = value or nil end,
            function() _G.GamepadMainActionBarFrame = frame end)
        end
        button.effectiveScale = 0.875
        button.stubCenter = { 400 / 0.875, 300 / 0.875 }
        for _, case in ipairs({ { bar.unit, "LeftCenteredAnchor" }, { bar.bars.Left, "Left" },
          { bar.bars.Left.parent, "Bar" }, { bar.sides.Left.Left, "ActionButton1" }, { bar.root, "PageUnit" },
          { button, "action" }, { button, "IsVisible" }, { button, "GetCenter" }, { button, "GetEffectiveScale" },
        }) do
          local owner, key = case[1], case[2]
          local function Restore() owner.faults[key] = nil end
          for _, fault in ipairs({ function() return nil end, function() return "x" end,
            function() error("boom") end, function() return function() error("boom") end end,
            function() return function() end end }) do
            Check(key, function() owner.faults[key] = fault end, Restore)
          end
        end
        Check("visible", function(Secret) Secret(true) end, function() end)
        Check("action secret", function(Secret) Secret(button.action) end, function() end)
        Check("center x", function(Secret) Secret(400 / 0.875) end, function() end)
        Check("center y", function(Secret) Secret(300 / 0.875) end, function() end)
        Check("scale", function(Secret) Secret(0.875) end, function() end)
        for _, center in ipairs({ { NAN, 300 }, { 400, INF }, { "x", 300 }, { 400 } }) do
          local good = button.stubCenter
          Check("center", function() button.stubCenter = center end, function() button.stubCenter = good end)
        end
      end)

      it("missing action APIs, or ones that raise", function()
        -- The macro's name comes from C_ActionBar, and from GetMacroInfo only without it.
        local getAction, actionBar, macroInfo = _G.GetActionInfo, _G.C_ActionBar, _G.GetMacroInfo
        local function Restore() _G.GetActionInfo, _G.C_ActionBar, _G.GetMacroInfo = getAction, actionBar, macroInfo end
        for _, value in ipairs({ false, function() error("boom") end }) do
          value = value or nil
          Check("GetActionInfo", function() _G.GetActionInfo = value end, Restore)
          Check("no name", function() _G.C_ActionBar, _G.GetMacroInfo = nil, value end, Restore)
        end
        Check("GetActionText", function()
          _G.C_ActionBar, _G.GetMacroInfo = { GetActionText = function() error("boom") end }, nil
        end, Restore)
      end)

      it("a search that raises or returns something else", function()
        CheckField("Find", ns.RingFlyoutButton, "Find", { n = 8,
          function() error("boom") end, function() error({}) end, function() return nil end,
          function() return 5 end, function() return true end, function() return {} end,
          function() return { x = 400, y = 300, scale = 0, shape = "square" } end,
          function() return { x = 400, y = NAN, scale = 1, shape = "square" } end,
        })
        CheckField("no Find", ns.RingFlyoutButton, "Find", { n = 1 })
      end)

      it("a missing module, or position math that raises or gives nothing", function()
        CheckField("button module", ns, "RingFlyoutButton", { n = 2, nil, 5 })
        CheckField("layout module", ns, "RingFlyoutLayout", { n = 2, nil, 5 })
        CheckField("position", ns.RingFlyoutLayout, "Position", { n = 3, nil,
          function() error("boom") end, function() return nil end })
      end)

      it("readings of UIParent and the root that are missing, invalid or raise", function()
        local function Returns(...)
          local values, n = { ... }, select("#", ...)
          return function() return unpack(values, 1, n) end
        end
        local function Boom() error("boom") end
        CheckField("GetRect", _G.UIParent, "GetRect", { n = 9, false, Boom, Returns(), Returns(0, 0, 1000),
          Returns(NAN, 0, 1000, 800), Returns(0, "x", 1000, 800), Returns(0, 0, 0, 800), Returns(0, 0, 1000, INF),
          Returns(nil, 0, 1000, 800) })
        for _, frame in ipairs({ _G.UIParent, flyout.root }) do
          CheckField("scale", frame, "GetEffectiveScale", { n = 7, false, Boom, Returns(), Returns(0), Returns(-1),
            Returns(NAN), Returns("1") })
        end
        CheckField("GetSize", flyout.root, "GetSize", { n = 7, false, Boom, Returns(), Returns(200), Returns(0, 200),
          Returns(200, INF), Returns(nil, 200) })
      end)

      it("each reading of UIParent and the root that's secret, even a good one", function()
        local rect = { 1, 2, 998, 797 } -- each different, so each can be secret on its own
        _G.UIParent.stubRect = rect
        _G.UIParent.effectiveScale, flyout.root.effectiveScale = 1.25, 1.25
        flyout.root.width, flyout.root.height = 201, 202
        button.effectiveScale = 0.5
        button.stubCenter = { 401 * 1.25 / 0.5, 302 * 1.25 / 0.5 }
        for _, value in ipairs({ 1, 2, 998, 797, 201, 202, 1.25 }) do
          Check("secret " .. value, function(Secret) Secret(value) end, function() end)
        end
        -- One scale at a time.
        _G.UIParent.effectiveScale = 1.5
        button.stubCenter = { (400 * 1.25 + 1 * 1.5) / 0.5, (300 * 1.25 + 2 * 1.5) / 0.5 }
        for _, value in ipairs({ 1.25, 1.5 }) do
          Check("secret scale " .. value, function(Secret) Secret(value) end, function() end)
        end
      end)
    end)

    describe("an error in our own drawing is reported, and the flyout still works at the center", function()
      local button

      before_each(function()
        button = buttons.Left.Left[1]
        Hold(button, "1", 400, 300)
        assert.is_true(Ring.SetPressEnabled(true)) -- so A can use an entry
      end)

      local function CheckWorks()
        assert.is_true(flyout.root:IsVisible())
        assert.equal(7001, flyout.entries[1].icon:GetTexture())
        AimAt(2)
        Poll()
        assert.equal(2, flyout.selected)
        wow.secureActions = {}
        wow.PressKey("PAD1")
        assert.equal("item:1002", wow.secureActions[1].value)
        assert.is_false(flyout.root:IsVisible())
      end

      it("moving to the button raises: reported once, centered and circular", function()
        for _, failing in ipairs({ "SetPoint", "ClearAllPoints" }) do
          Open()
          assert.equal("square", flyout.look)
          Close()
          local real, calls = flyout.root[failing], 0
          flyout.root[failing] = function(...)
            calls = calls + 1
            if calls == 1 then error("boom") end
            return real(...)
          end
          Center()
          Tap()
          TakeErrors(1)
          CheckCentered(flyout)
          CheckWorks()
          flyout.root[failing] = nil
        end
      end)

      it("the button's shape raises: reported once, centered and circular", function()
        local real = RingFlyout.SetShape
        RingFlyout.SetShape = function(target, shape)
          if shape == "square" then error("boom") end
          return real(target, shape)
        end
        Open()
        TakeErrors(1)
        CheckCentered(flyout)
        CheckWorks()
        -- A real failure partway through, too.
        RingFlyout.SetShape = real
        flyout.center.mask.SetAtlas = function(self, atlas, ...)
          if atlas:find("square", 1, true) then error("boom") end
          getmetatable(self).__index.SetAtlas(self, atlas, ...)
        end
        Open()
        TakeErrors(1)
        CheckCentered(flyout)
        CheckArt(flyout, "circular")
        CheckWorks()
      end)

      it("every shape raises: centered, and both errors are reported", function()
        RingFlyout.SetShape = function() error("boom") end
        Open()
        TakeErrors(2)
        CheckCentered(flyout)
        CheckWorks()
      end)

      it("every move raises: both errors are reported, and it's still circular", function()
        Open()
        Close()
        flyout.root.SetPoint = function() error("boom") end
        Open()
        TakeErrors(2)
        assert.equal("circular", flyout.look)
        CheckWorks()
      end)

      it("with no button, centering or the circular shape raises: reported once each, and the other is done",
        function()
        Open()
        assert.equal("square", flyout.look)
        Close()
        button:Hide()
        flyout.root.SetPoint = function() error("boom") end
        Open()
        TakeErrors(1)
        assert.equal("circular", flyout.look)
        CheckWorks()
        flyout.root.SetPoint = nil
        RingFlyout.SetShape = function() error("boom") end
        Open()
        TakeErrors(1)
        CheckCentered(flyout)
        CheckWorks()
      end)
    end)
  end)

  describe("the tooltip, with real flyouts (T6: AC12, AC13)", function()
    local Rings, tip, ring, root

    local function SetUp(rings, mainStyle)
      ns = wow.LoadAndInit({ savedVariables = {
        SofaboundDB = { rings = { enabled = true, style = mainStyle or "ring" } },
        SofaboundCharDB = { rings = { list = rings } },
      }, beforeLoad = function()
        Know("circular", "square")
        wow.items[BREAD] = { spell = true, name = "Bread", icon = 1001, count = 5 }
        wow.items[WATER] = { spell = true, name = "Water", icon = 1004, count = 1 }
        wow.spells[HEAL] = { name = "Heal", icon = 2002, known = true, usable = true }
        wow.mounts[MOUNT] = { name = "Swift Palomino", spellID = 23227, icon = 3001, isUsable = true,
          isCollected = true }
        wow.petSpecies[PET] = { name = "Bombay Cat", icon = 3002 }
        wow.pets = { { guid = "BattlePet-0-A", speciesID = PET } }
        wow.toys[TOY] = { name = "Toy Train Set", icon = 3003, owned = true }
      end })
      Ring, RingDisplay, RingFlyout, Rings = ns.Ring, ns.RingDisplay, ns.RingFlyout, ns.Rings
      MakeBars()
      tip = wow.MakeGameTooltip()
      ring = Rings.Get("1")
      root = ring.display.flyout.root
      Center()
    end

    local function FiveEntries()
      return { { kind = "item", id = BREAD }, { kind = "spell", id = HEAL }, { kind = "mount", id = MOUNT },
        { kind = "pet", id = PET }, { kind = "toy", id = TOY } }
    end
    local function TwoRings()
      return { { id = "1", style = "flyout", slices = FiveEntries() },
        { id = "2", style = "flyout", slices = { { kind = "item", id = WATER } } },
        { id = "3", slices = FiveEntries() } }
    end

    local function TakeCalls()
      local calls = tip.calls
      tip.calls = {}
      return calls
    end
    local function Aim(slot)
      if slot then AimAt(slot) else Center() end
      Poll()
    end
    local function OpenAt(slot)
      Center()
      assert.is_true(Tap())
      assert.is_true(ring:IsOpen())
      Aim(slot)
    end
    local function CheckShown(text, label)
      assert.is_true(tip.raw:IsVisible(), label)
      assert.equal(root, tip.owner, label)
      assert.equal(text, tip.text, label)
    end
    local function CheckHidden(label)
      assert.is_false(tip.raw:IsVisible(), label)
      assert.is_nil(tip.owner, label)
    end

    after_each(function()
      assert.same({}, wow.GameTooltipProblems())
      assert.same({}, wow.GamepadActionBarProblems())
    end)

    for _, combat in ipairs({ false, true }) do
      it("each entry type's call, hidden by an empty slot, the dead zone or a lost stick, combat = "
        .. tostring(combat), function()
        SetUp(TwoRings())
        wow.inCombat = combat
        OpenAt(nil)
        assert.same({}, TakeCalls())
        local pad = _G.C_GamePad
        local losses = { function() Aim(7) end, function() Aim(nil) end, function()
          _G.C_GamePad = nil
          Poll()
          _G.C_GamePad = pad
        end, function()
          wow.gamepadState = nil
          Poll()
        end }
        for _, lose in ipairs(losses) do
          for slot, call in ipairs({ { "SetItemByID", BREAD }, { "SetSpellByID", HEAL, false, true },
            { "SetMountBySpellID", 23227 }, { "SetCompanionPet", "BattlePet-0-A" },
            { "SetToyByItemID", TOY } }) do
            Aim(slot)
            assert.same({ { "anchor", root }, call }, TakeCalls())
            assert.is_true(tip.raw:IsVisible())
            lose()
            assert.same({ { "Hide" } }, TakeCalls())
            CheckHidden()
          end
        end
      end)
    end

    it("stick checks and unrelated updates rebuild nothing, and each piece of loaded data rebuilds it once",
      function()
      SetUp(TwoRings())
      wow.items[BREAD].cached = false
      wow.mounts[MOUNT], wow.pets = nil, {}
      OpenAt(nil)
      wow.inCombat = true
      local function Quiet(label)
        for count = 1, 3 do
          Poll()
          wow.items[BREAD].count = count
          wow.spells[HEAL].cooldown = { startTime = count, duration = 8, isEnabled = true, isActive = true,
            modRate = 1, isOnGCD = false }
          for _, event in ipairs({ "SPELL_UPDATE_COOLDOWN", "BAG_UPDATE_COOLDOWN", "BAG_UPDATE_DELAYED",
            "SPELL_TEXT_UPDATE", "GET_ITEM_INFO_RECEIVED", "NEW_MOUNT_ADDED", "PET_JOURNAL_LIST_UPDATE" }) do
            wow.FireEvent(event)
          end
          wow.AdvanceTime(0.1)
        end
        assert.same({}, TakeCalls(), label)
      end
      for _, case in ipairs({
        { 1, function() wow.items[BREAD].cached = true end, "GET_ITEM_INFO_RECEIVED", { "SetItemByID", BREAD } },
        { 2, function() wow.spells[HEAL].subtext = "Rank 2" end, "SPELL_TEXT_UPDATE",
          { "SetSpellByID", HEAL, false, true } },
        { 3, function() wow.mounts[MOUNT] = { name = "Swift Palomino", spellID = 23227, icon = 3001 } end,
          "NEW_MOUNT_ADDED", { "SetMountBySpellID", 23227 } },
        { 4, function() wow.pets = { { guid = "BattlePet-0-A", speciesID = PET } } end, "PET_JOURNAL_LIST_UPDATE",
          { "SetCompanionPet", "BattlePet-0-A" } },
      }) do
        Aim(case[1])
        TakeCalls()
        Quiet("before " .. case[3])
        case[2]()
        wow.FireEvent(case[3])
        assert.same({ { "anchor", root }, case[4] }, TakeCalls())
        Quiet("after " .. case[3])
      end
    end)

    it("shows the name until a mount's spell or a pet's GUID is known", function()
      SetUp(TwoRings())
      wow.mounts[MOUNT].spellID, wow.pets = nil, {}
      wow.FireEvent("PET_JOURNAL_LIST_UPDATE")
      OpenAt(3)
      CheckShown("Swift Palomino")
      Aim(4)
      CheckShown("Bombay Cat")
      for _, call in ipairs(TakeCalls()) do
        assert.is_nil(wow.GAME_TOOLTIP.entries[call[1]])
      end
    end)

    it("two slots with the same entry: moving between them is a new selection", function()
      SetUp({ { id = "1", style = "flyout", slices = { { kind = "item", id = BREAD } } } })
      ring.button:SetAttribute("slice-count", 2)
      for _, name in ipairs({ "kind", "id" }) do
        ring.button:SetAttribute("slice-2-" .. name, ring.button:GetAttribute("slice-1-" .. name))
      end
      assert.is_true(RingDisplay.Layout(ring))
      RingDisplay.Update(ring)
      OpenAt(1)
      tip.Take({}, "Other")
      TakeCalls()
      Aim(2)
      assert.same({ { "anchor", root }, { "SetItemByID", BREAD } }, TakeCalls())
      CheckShown("SetItemByID " .. BREAD)
    end)

    it("a secret name is shown, and nothing raises", function()
      SetUp(TwoRings())
      _G.issecretvalue = function(value) return value == "Heal" end
      tip.answers.SetSpellByID = "none"
      OpenAt(2)
      CheckShown("Heal")
      Aim(nil)
      CheckHidden()
      tip.refusesSecretText = true
      Aim(2)
      CheckHidden()
    end)

    it("an entry that can't be read has no tooltip, and hides ours", function()
      SetUp(TwoRings())
      OpenAt(1)
      CheckShown("SetItemByID " .. BREAD)
      ring.display.entries[1] = {}
      RingDisplay.Update(ring)
      CheckHidden()
      Aim(2)
      CheckShown("SetSpellByID " .. HEAL .. " false true")
      ring.display.infos[1] = nil
      Aim(1)
      CheckHidden()
    end)

    -- Every way of closing it. Each runs out of combat, and those with `combat` also run in combat.
    local CLOSES = {
      { "using an entry", function()
        wow.secureActions = {}
        wow.PressKey("PAD1")
        assert.equal("item:" .. BREAD, wow.secureActions[1].value)
      end, combat = true },
      { "a tap on an empty slot", function()
        AimAt(7)
        Tap()
      end, combat = true },
      { "a tap with the stick centered", function()
        Center()
        Tap()
      end, combat = true },
      { "B", function() wow.PressKey("PAD2") end, combat = true },
      -- Spec 025: the ring editor check replaced the window check.
      { "the ring editor check", function()
        ns.RingEditor.HoldsKeys = function() return true end
        wow.AdvanceTime(0.5)
      end },
      { "another button", function()
        wow.SetKeyDown("PAD3", true)
        wow.RunOnUpdate(0.01)
        wow.SetKeyDown("PAD3", false)
        wow.RunOnUpdate(0.01)
        wow.RunOnUpdate(0.01)
      end },
      { "a cinematic", function() wow.FireEvent("CINEMATIC_START") end },
      { "a movie", function() wow.FireEvent("PLAY_MOVIE") end },
      { "death", function() wow.SetMacroConditions({ ["@player"] = { dead = true } }) end, combat = true },
      { "a vehicle", function() wow.SetMacroConditions({ vehicleui = true }) end, combat = true },
      { "a pet battle", function() wow.SetMacroConditions({ petbattle = true }) end, combat = true },
      { "rings turned off", function()
        _G.SofaboundDB.rings.enabled = false
        Rings.SettingsChanged()
      end },
      { "a change of the ring's style", function() assert.is_true((Rings.SetStyle(ring, "ring"))) end },
      { "a change of the main style", function()
        _G.SofaboundDB.rings.style = "flyout"
        Rings.StyleChanged()
      end },
      { "opening another flyout", function()
        Center()
        Tap("2")
        assert.is_true(Rings.Get("2"):IsOpen())
      end, combat = true },
      { "opening a Ring-style ring", function()
        Center()
        Tap("3")
        assert.is_true(Rings.Get("3"):IsOpen())
      end, combat = true },
      { "adding an entry", function() assert.is_true((Rings.AddEntry(ring, "item", WATER))) end },
      { "removing an entry", function() assert.is_true((Rings.RemoveSlot(ring, 1))) end },
      { "clearing it", function() assert.is_true((Rings.ClearRing(ring))) end },
      { "renaming it", function() assert.is_true((Rings.Rename("1", "Food"))) end },
      { "deleting it", function() assert.is_true((Rings.Delete("1"))) end },
      { "a hidden UI", function() _G.UIParent:Hide() end, combat = true, stays = true },
    }
    for _, case in ipairs(CLOSES) do
      for _, combat in ipairs(case.combat and { false, true } or { false }) do
        for _, owned in ipairs({ true, false }) do
          it(case[1] .. (owned and " hides it" or " leaves it when something else has it")
            .. ", combat = " .. tostring(combat), function()
            SetUp(TwoRings())
            assert.is_true(Ring.SetPressEnabled(true)) -- so A can use an entry
            wow.inCombat = combat
            OpenAt(1)
            CheckShown("SetItemByID " .. BREAD)
            local other = {}
            if not owned then tip.Take(other, "Other") end
            TakeCalls()
            case[2]()
            assert.is_false(root:IsVisible())
            if not case.stays then assert.is_false(ring:IsOpen()) end
            if owned then
              assert.same({ { "Hide" } }, TakeCalls())
              CheckHidden()
            else
              assert.same({}, TakeCalls())
              assert.equal(other, tip.owner)
              assert.equal("Other", tip.text)
              assert.equal(not case.stays, tip.raw:IsVisible()) -- its parent, UIParent, is hidden too
            end
            -- Later updates and checks don't bring it back.
            Center()
            Poll()
            wow.FireEvent("BAG_UPDATE_DELAYED")
            assert.same({}, TakeCalls())
          end)
        end
      end
    end

    it("closes marked in combat hide it once combat ends and the ring closes", function()
      for _, change in ipairs({
        function() wow.FireEvent("CINEMATIC_START") end,
        function()
          _G.SofaboundDB.rings.enabled = false
          Rings.SettingsChanged()
        end,
        function()
          _G.SofaboundDB.rings.style = "flyout"
          Rings.StyleChanged()
        end,
      }) do
        SetUp(TwoRings())
        wow.inCombat = true
        OpenAt(1)
        change()
        wow.inCombat = false
        wow.FireEvent("PLAYER_REGEN_ENABLED")
        assert.is_false(ring:IsOpen())
        CheckHidden()
      end
    end)

    it("something else taking or hiding it: updates don't take it back, but a new selection does", function()
      SetUp(TwoRings())
      for _, lose in ipairs({ function() tip.Take({}, "Other") end, function() tip.Vanish() end }) do
        OpenAt(1)
        lose()
        TakeCalls()
        wow.items[BREAD].name = wow.items[BREAD].name .. "!"
        wow.FireEvent("GET_ITEM_INFO_RECEIVED")
        Poll()
        assert.same({}, TakeCalls())
        Aim(2)
        CheckShown("SetSpellByID " .. HEAL .. " false true")
        wow.PressKey("PAD2")
      end
    end)

    it("an error while drawing the closed flyout still hides it, and is reported", function()
      SetUp(TwoRings())
      OpenAt(1)
      ring.display.flyout.indicator.SetShown = function() error("boom") end
      wow.PressKey("PAD2")
      assert.is_false(ring:IsOpen())
      CheckHidden()
      TakeErrors(1)
    end)

    -- Spec 025: no window closes a ring any more, so neither showing the tooltip nor a real window does.
    it("showing it doesn't close the flyout, and neither does a real window", function()
      SetUp(TwoRings())
      _G.SofaboundTestTip = _G.GameTooltip -- and a name that doesn't end in Tooltip
      table.insert(_G.UISpecialFrames, "GameTooltip")
      table.insert(_G.UISpecialFrames, "SofaboundTestTip")
      OpenAt(1)
      CheckShown("SetItemByID " .. BREAD)
      wow.AdvanceTime(0.5)
      wow.AdvanceTime(0.5)
      local stillOpen = ring:IsOpen()
      _G.SofaboundTestTip = _G.CreateFrame("Frame", nil, _G.UIParent)
      wow.AdvanceTime(0.5)
      local afterWindow = ring:IsOpen()
      _G.SofaboundTestTip = nil
      assert.is_nil(Rings.IsWindowOpen)
      assert.is_true(stillOpen)
      assert.is_true(afterWindow)
    end)

    it("Ring style never uses it", function()
      SetUp({ { id = "1", slices = FiveEntries() } })
      tip.Take(nil, "Other")
      local reads = 0
      tip.answers.GetOwner = function() reads = reads + 1 end
      OpenAt(1)
      assert.equal(1, ring.display.selected)
      for _, slot in ipairs({ 2, 7, 3 }) do
        Aim(slot)
        wow.FireEvent("BAG_UPDATE_DELAYED")
      end
      wow.PressKey("PAD2")
      OpenAt(1)
      Tap()
      assert.same({}, tip.calls)
      assert.equal(0, reads)
    end)

    it("a missing GameTooltip or anchor function doesn't affect the flyout", function()
      for _, name in ipairs({ "GameTooltip", "GameTooltip_SetDefaultAnchor" }) do
        SetUp(TwoRings())
        _G[name] = nil
        OpenAt(1)
        assert.equal(1, ring.display.flyout.selected)
        wow.FireEvent("BAG_UPDATE_DELAYED")
        Aim(2)
        assert.same({ 2 }, Highlighted(ring.display.flyout))
        wow.PressKey("PAD2")
        assert.is_false(ring:IsOpen())
        assert.same({}, tip.calls)
      end
    end)

    it("a whole fight (AC17): only unprotected art changes, and nothing is created or blocked", function()
      SetUp(TwoRings())
      local buttons = wow.gamepadBar.buttons
      Hold(buttons.Left.Left[1], "1", 400, 300)
      Hold(buttons.Right.Right[2], "2", 5, 795)
      Hold(buttons.Top.Left[2], "3", 600, 500)
      assert.is_true(Ring.SetPressEnabled(true)) -- so A can use an entry
      wow.macroCalls, wow.actionCalls = {}, {}
      local two, three = Rings.Get("2"), Rings.Get("3")
      local flyout1, flyout2 = ring.display.flyout, two.display.flyout

      local function Count()
        local frames, textures, texts, masks = #wow.frames, 0, 0, 0
        for _, frame in ipairs(wow.frames) do
          texts = texts + #frame.fontStrings
          for _, texture in ipairs(frame.textures or {}) do
            textures = textures + 1
            if texture.objectType == "MaskTexture" then masks = masks + 1 end
          end
        end
        return { frames, textures, texts, masks }
      end
      -- Every protected frame's points, size, parent, level, strata and alpha. Changes to its
      -- attributes, scripts and shown state are watched below instead.
      local function Protected()
        local list = {}
        for _, frame in ipairs(wow.frames) do
          if frame:IsProtected() then
            local points = {}
            for i, point in ipairs(frame.points) do
              points[i] = { point[1], tostring(point[2]), point[3], point[4], point[5] }
            end
            list[#list + 1] = { tostring(frame), points, frame.width or 0, frame.height or 0,
              tostring(frame.parent), frame.frameLevel, frame.strata, frame.alpha }
          end
        end
        return list
      end
      -- The listed changes to protected frames, and to the flyout roots.
      local moved, protectedCalls = {}, {}
      for _, frame in ipairs(wow.frames) do
        for _, name in ipairs({ "SetPoint", "ClearAllPoints", "SetAllPoints", "SetParent", "SetSize",
          "SetFrameLevel", "SetFrameStrata", "SetAlpha", "SetScript", "EnableMouse", "SetClampedToScreen",
          "SetID", "RegisterEvent" }) do
          local real = frame[name]
          frame[name] = function(self, ...)
            if self:IsProtected() then protectedCalls[#protectedCalls + 1] = name end
            if self == flyout1.root or self == flyout2.root or self == three.display.flyout.root then
              moved[#moved + 1] = name
            end
            return real(self, ...)
          end
        end
      end
      -- Attribute writes on unprotected frames are ours. On protected ones, the stub allows only
      -- secure code to write in combat, and puts any others in wow.blocked.
      local writes = {}
      for _, frame in ipairs(wow.frames) do
        if not frame:IsProtected() then
          frame.SetAttribute = function(_, name) writes[#writes + 1] = tostring(name) end
        end
      end

      wow.inCombat = true
      local counts, protected = Count(), Protected()
      assert.is_true(#protected > 5)

      -- Flyout 1 at its button.
      OpenAt(1)
      CheckAt(flyout1, 400, 300)
      CheckArt(flyout1, "square")
      CheckShown("SetItemByID " .. BREAD)
      wow.items[BREAD].count = 1
      wow.FireEvent("BAG_UPDATE_DELAYED")
      wow.FireEvent("SPELL_UPDATE_COOLDOWN")
      Aim(7)
      Aim(4)
      CheckShown("SetCompanionPet BattlePet-0-A")
      -- Flyout 2 over it, at its own button near a corner.
      Center()
      Tap("2")
      CheckHidden()
      assert.is_false(flyout1.root:IsVisible())
      CheckAt(flyout2, 100, 700)
      CheckArt(flyout2, "circular")
      Aim(1)
      assert.equal(flyout2.root, tip.owner)
      assert.equal("SetItemByID " .. WATER, tip.text)
      -- Ring 3, which is Ring style: no tooltip, and its flyout isn't placed or shown.
      Center()
      Tap("3")
      CheckHidden()
      assert.is_true(three.display.overlay:IsVisible())
      TakeCalls()
      Aim(1)
      assert.same({}, TakeCalls())
      -- Flyout 1 again, at the same button (moved), then use an entry.
      Center()
      buttons.Left.Left[1].stubCenter = { 450, 350 }
      OpenAt(2)
      assert.is_false(three.display.overlay:IsVisible())
      CheckAt(flyout1, 450, 350)
      CheckShown("SetSpellByID " .. HEAL .. " false true")
      wow.secureActions = {}
      wow.PressKey("PAD1")
      assert.equal("spell", wow.secureActions[1].type)
      CheckHidden()
      -- And at the center of the screen, closed with B.
      buttons.Left.Left[1].shown = false -- Blizzard's secure code hides it
      OpenAt(1)
      CheckCentered(flyout1)
      wow.PressKey("PAD2")
      CheckHidden()
      assert.is_false(ring:IsOpen() or two:IsOpen() or three:IsOpen())

      assert.same(counts, Count())
      assert.same(protected, Protected())
      assert.same({}, protectedCalls)
      assert.same({}, writes)
      assert.same({}, wow.blocked)
      local expected = {}
      for i = 1, 4 do expected[2 * i - 1], expected[2 * i] = "ClearAllPoints", "SetPoint" end
      assert.same(expected, moved) -- three opens of flyout 1 and one of flyout 2
      for _, each in ipairs({ ring, two, three }) do
        assert.same({ "CENTER", _G.UIParent, "CENTER", 0, 0 }, { each.frame:GetPoint(1) })
        assert.is_true((each.frame:IsProtected()))
      end
      for _, frame in ipairs(Tree(root)) do assert.is_false((frame:IsProtected())) end
      assert.same({}, wow.macroCalls)
      assert.same({}, wow.actionCalls)
      assert.same({}, wow.chat)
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
