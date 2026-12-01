local wow = require("tests.wow_stubs")

describe("Ring (spec 008 T5)", function()
  local ns, Ring, RingMath
  local STICK = 2 -- the stubs' camera stick (StickIndexToConfigName(1) == "Camera")

  local THREE = {
    { kind = "item", id = 111 },
    { kind = "spell", id = 222 },
    { kind = "item", id = 333 },
  }

  -- Stick at clockwise-from-top angle `a` (radians), length `len` (default 1).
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

  -- Spec 011 T3: the header owns B/LB/RB for the whole session, not the ring frame. `frame` is
  -- kept for the old call sites; any owner holding PAD2 counts.
  local function PAD2Bound(_)
    for _, keys in pairs(wow.overrideBindings) do
      if keys.PAD2 ~= nil then return true end
    end
    return false
  end
  local function HeaderBinding(key)
    local keys = wow.overrideBindings[Ring.GetHeader()]
    return keys and keys[key]
  end

  local function ChatContains(text)
    local n = 0
    for _, line in ipairs(wow.chat) do
      if line:find(text, 1, true) then n = n + 1 end
    end
    return n
  end

  before_each(function()
    -- Loaded without ADDON_LOADED: Rings.lua (T7) creates ring 1 at init, and these tests build
    -- their rings by hand with Ring.New.
    ns = wow.LoadAddon()
    Ring, RingMath = ns.Ring, ns.RingMath
    Ring.RefreshStickIndex()
  end)

  describe("New", function()
    it("creates the button, close button and a hidden protected frame", function()
      local ring = NewRing("1")
      assert.equal(_G.SofaboundRing1, ring.button)
      assert.equal(_G.SofaboundRing1_Close, ring.closeButton)
      assert.is_true(ring.button.protected)
      assert.is_true(ring.closeButton.protected)
      assert.is_true(ring.frame.protected)
      assert.is_false(ring.frame:IsShown())
      assert.is_nil(ring.frame:GetName())
      assert.equal("DIALOG", ring.frame:GetFrameStrata())
      assert.same({ "CENTER", _G.UIParent, "CENTER", 0, 0 }, ring.frame.points[1])
      assert.equal(0, #ring.button.points) -- never anchored
      assert.same({ 1, 1 }, { ring.button:GetSize() })
      assert.equal(0, ring.button:GetAlpha())
      assert.is_false(ring.button:IsMouseEnabled())
      assert.is_false(ring.button:GetAttribute("useOnKeyDown"))
      assert.same({ "AnyUp" }, ring.button.registeredClicks)
      assert.same({ "AnyDown" }, ring.closeButton.registeredClicks)
      assert.is_nil(ring.closeButton:GetAttribute("type"))
      assert.equal("1", ring.id)
      assert.equal("1", ring.key)
      assert.equal("Ring 1", ring.names.display)
      assert.is_false(ring:IsOpen())
    end)

    it("keeps the saved record table, not a copy", function()
      local record = { id = "Food", slices = {} }
      local ring = Ring.New(record)
      assert.equal(record, ring.record)
      assert.equal("food", ring.key)
    end)

    it("registers with one shared header and a state driver", function()
      local a, b = NewRing("1"), NewRing("Food")
      local header = Ring.GetHeader()
      assert.is_true(header.protected)
      assert.equal(2, header:GetAttribute("ring-count"))
      assert.equal(a.button, header:GetAttribute("frameref-ring-1"))
      assert.equal(b.button, header:GetAttribute("frameref-ring-2"))
      assert.equal(a.frame, a.button:GetAttribute("frameref-ring-frame"))
      assert.equal(a.closeButton, a.button:GetAttribute("frameref-ring-close"))
      assert.equal(a.button, a.closeButton:GetAttribute("frameref-ring-button"))
      assert.equal(1, #wow.drivers)
      assert.equal(header, wow.drivers[1].frame)
      assert.equal("ringblock", wow.drivers[1].state)
      assert.equal("[dead][vehicleui][petbattle] block; open", wow.drivers[1].values)
      assert.equal("open", header:GetAttribute("state-ringblock"))
      assert.equal(6, #wow.wraps) -- 2 per ring + the 2 page buttons (spec 011)
    end)

    it("returns nil in combat with nothing blocked", function()
      wow.inCombat = true
      assert.is_nil(Ring.New({ id = "1", slices = {} }))
      assert.same({}, wow.blocked)
      assert.is_nil(_G.SofaboundRing1)
    end)

    it("a second New for the same ID returns nil and registers nothing", function()
      local ring = NewRing("1", THREE)
      local frames, wraps = #wow.frames, #wow.wraps
      assert.is_nil(Ring.New({ id = "1", slices = {} }))
      assert.is_nil(Ring.New({ id = "1", slices = THREE }))
      assert.equal(ring.button, _G.SofaboundRing1)
      assert.equal(ring.closeButton, _G.SofaboundRing1_Close)
      assert.equal(1, Ring.GetHeader():GetAttribute("ring-count"))
      assert.is_nil(Ring.GetHeader():GetAttribute("frameref-ring-2"))
      assert.equal(frames, #wow.frames)
      assert.equal(wraps, #wow.wraps)
      assert.same({}, wow.blocked)
    end)

    it("refuses when only the close-button name is taken", function()
      _G.CreateFrame("Button", "SofaboundRingFood_Close", _G.UIParent)
      assert.is_nil(Ring.New({ id = "Food", slices = {} }))
      assert.is_nil(_G.SofaboundRingFood)
    end)

    it("rings 1 and 1Close don't collide; B on ring 1 clicks ring 1's close button", function()
      local one = NewRing("1", THREE)
      local other = NewRing("1Close", { { kind = "spell", id = 777 } })
      assert.equal(one.button, _G.SofaboundRing1)
      assert.equal(one.closeButton, _G.SofaboundRing1_Close)
      assert.equal(other.button, _G.SofaboundRing1Close)
      assert.equal(other.closeButton, _G.SofaboundRing1Close_Close)
      assert.are_not.equal(one.closeButton, other.button)
      Tap("SofaboundRing1")
      assert.equal("SofaboundRing1_Close", HeaderBinding("PAD2").button)
      AimAt(1)
      wow.PressKey("PAD2")
      assert.is_false(one:IsOpen())
      assert.is_false(other:IsOpen())
      assert.same({}, wow.secureActions)
    end)

    it("returns nil for an invalid record", function()
      assert.is_nil(Ring.New(nil))
      assert.is_nil(Ring.New({ id = "Food Yum" }))
      assert.is_nil(Ring.New({ id = "add" }))
    end)
  end)

  describe("SetSlices", function()
    it("writes slice-count and each slice's type and value", function()
      local ring = NewRing("1", THREE)
      local b = ring.button
      assert.equal(3, b:GetAttribute("slice-count"))
      assert.equal("item", b:GetAttribute("slice-1-type"))
      assert.equal("item:111", b:GetAttribute("slice-1-value"))
      assert.equal("spell", b:GetAttribute("slice-2-type"))
      assert.equal(222, b:GetAttribute("slice-2-value"))
      assert.equal("item:333", b:GetAttribute("slice-3-value"))
      assert.is_nil(b:GetAttribute("slice-4-type"))
    end)

    it("clears slices past the new count", function()
      local ring = NewRing("1", THREE)
      ring:SetSlices({ { kind = "spell", id = 9 } })
      assert.equal(1, ring.button:GetAttribute("slice-count"))
      assert.equal(9, ring.button:GetAttribute("slice-1-value"))
      assert.is_nil(ring.button:GetAttribute("slice-2-type"))
      assert.is_nil(ring.button:GetAttribute("slice-3-value"))
    end)

    it("skips invalid entries and stops at 8", function()
      local slices = { { kind = "equipset", id = 1 }, { kind = "item", id = -1 }, "x" }
      for i = 1, 10 do slices[#slices + 1] = { kind = "item", id = i } end
      local ring = NewRing("1", slices)
      assert.equal(8, ring.button:GetAttribute("slice-count"))
      assert.equal("item:1", ring.button:GetAttribute("slice-1-value"))
      assert.equal("item:8", ring.button:GetAttribute("slice-8-value"))
    end)

    it("calls the OnSlicesChanged hook", function()
      local ring = NewRing("1")
      local calls = 0
      ring.OnSlicesChanged = function() calls = calls + 1 end
      ring:SetSlices(THREE)
      assert.equal(1, calls)
    end)

    it("closes the ring when it's open", function()
      local ring = NewRing("1", THREE)
      Tap()
      assert.is_true(ring:IsOpen())
      assert.is_true(ring:SetSlices({ { kind = "item", id = 5 } }))
      assert.is_false(ring:IsOpen())
      assert.is_false(ring.button:GetAttribute("open"))
      assert.is_false(PAD2Bound(ring.frame))
    end)

    it("returns false in combat and changes nothing", function()
      local ring = NewRing("1", THREE)
      wow.inCombat = true
      assert.is_false(ring:SetSlices({}))
      assert.equal(3, ring.button:GetAttribute("slice-count"))
      assert.same({}, wow.blocked)
    end)
  end)

  describe("open and use (AC2, AC4)", function()
    it("a first tap opens the ring, binds B and uses nothing", function()
      local ring = NewRing("1", THREE)
      Tap()
      assert.is_true(ring:IsOpen())
      assert.is_true(ring.button:GetAttribute("open"))
      assert.is_true(ring.frame:IsGamePadStickEnabled())
      assert.equal("SofaboundRing1_Close", HeaderBinding("PAD2").button)
      assert.is_true(HeaderBinding("PAD2").priority)
      assert.is_nil(wow.overrideBindings[ring.frame])
      assert.same({}, wow.secureActions)
    end)

    it("a second tap at slice 2 casts slice 2 and closes", function()
      local ring = NewRing("1", THREE)
      Tap()
      AimAt(2)
      Tap()
      assert.equal(1, #wow.secureActions)
      assert.equal("spell", wow.secureActions[1].type)
      assert.equal(222, wow.secureActions[1].value)
      assert.is_false(ring:IsOpen())
      assert.is_false(ring.frame:IsGamePadStickEnabled())
      assert.is_false(PAD2Bound(ring.frame))
    end)

    it("a second tap at an item slice uses that item", function()
      NewRing("1", THREE)
      Tap()
      AimAt(3)
      Tap()
      assert.same({ "item", "item:333" }, { wow.secureActions[1].type, wow.secureActions[1].value })
    end)

    it("a second tap with the stick centered closes and uses nothing", function()
      local ring = NewRing("1", THREE)
      Tap()
      Center()
      Tap()
      assert.same({}, wow.secureActions)
      assert.is_false(ring:IsOpen())
    end)

    it("no controller at all counts as centered", function()
      local ring = NewRing("1", THREE)
      Tap()
      wow.gamepadState = nil
      Tap()
      assert.same({}, wow.secureActions)
      assert.is_false(ring:IsOpen())
    end)

    it("the opening tap never uses a slice left from the last use", function()
      local ring = NewRing("1", THREE)
      Tap()
      AimAt(1)
      Tap()
      assert.equal(1, #wow.secureActions)
      Tap() -- opens again with the stick still on slice 1
      assert.equal(1, #wow.secureActions)
      assert.is_true(ring:IsOpen())
      assert.is_nil(ring.button:GetAttribute("type"))
    end)

    it("uses the stick the header's stick-index names", function()
      wow.stickConfigNames = { [0] = "Camera", [1] = "Movement" }
      assert.equal(1, Ring.RefreshStickIndex())
      NewRing("1", THREE)
      Tap()
      wow.SetStick(1, 0.7, 0.7) -- up-right: slot 2
      wow.SetStick(2, 1, 0)     -- right: slot 3 (ignored)
      Tap()
      assert.equal(222, wow.secureActions[1].value)
    end)
  end)

  describe("combat (AC5)", function()
    it("opens and uses in combat with nothing blocked", function()
      local ring = NewRing("1", THREE)
      wow.inCombat = true
      Tap()
      assert.is_true(ring:IsOpen())
      AimAt(2)
      Tap()
      assert.equal(1, #wow.secureActions)
      assert.is_true(wow.secureActions[1].inCombat)
      assert.is_false(ring:IsOpen())
      assert.same({}, wow.blocked)
    end)

    it("combat starting while open keeps it usable", function()
      local ring = NewRing("1", THREE)
      Tap()
      wow.inCombat = true
      AimAt(1)
      Tap()
      assert.equal("item:111", wow.secureActions[1].value)
      assert.is_false(ring:IsOpen())
      assert.same({}, wow.blocked)
    end)
  end)

  describe("B closes (AC6)", function()
    for _, combat in ipairs({ false, true }) do
      it("B closes without using anything, combat = " .. tostring(combat), function()
        local ring = NewRing("1", THREE)
        wow.inCombat = combat
        Tap()
        AimAt(2)
        assert.is_true(wow.PressKey("PAD2"))
        assert.is_false(ring:IsOpen())
        assert.same({}, wow.secureActions)
        assert.is_false(PAD2Bound(ring.frame))
        assert.is_false(wow.PressKey("PAD2")) -- B is free again
        assert.same({}, wow.blocked)
      end)
    end
  end)

  describe("snippet fingerprints (spec 023 AC9)", function()
    -- Length and rolling checksum of each snippet. A mismatch means the secure code changed. Spec 023
    -- item 7 added the two BAR snippets and changed PRE_CLICK_SNIPPET, which no longer always binds B
    -- and now numbers each session. The mount summon fix (2026-11-30) added `mount-id` to
    -- PRE_CLICK_SNIPPET. The others are as they were before spec 023.
    local FINGERPRINTS = {
      HIDE_SNIPPET = { 280, 682066349 },
      CLOSE_ALL_SNIPPET = { 220, 844903271 },
      CLOSE_SNIPPET = { 267, 969364390 },
      STATE_SNIPPET = { 70, 810292874 },
      PRE_CLICK_SNIPPET = { 2727, 197118771 },
      BAR_PRE_SNIPPET = { 158, 633202665 },
      BAR_POST_SNIPPET = { 131, 621954591 },
      CLOSE_CLICK_SNIPPET = { 80, 60310876 },
      PAGE_SNIPPET = { 1167, 472288506 },
    }

    local function Fingerprint(text)
      local sum = 0
      for i = 1, #text do sum = (sum * 31 + text:byte(i)) % 1000000007 end
      return { #text, sum }
    end

    it("every Ring.*_SNIPPET is as reviewed, and none was added or removed", function()
      local found = {}
      for key, text in pairs(Ring) do
        if type(key) == "string" and key:find("_SNIPPET$") then found[key] = Fingerprint(text) end
      end
      assert.same(FINGERPRINTS, found)
    end)

    it("PRE_CLICK_SNIPPET only changed in mounts, how it binds B and numbering the session", function()
      local text = Ring.PRE_CLICK_SNIPPET
      local function Replace(new, old)
        local at, stop = text:find(new, 1, true)
        assert.is_truthy(at, new)
        text = text:sub(1, at - 1) .. old .. text:sub(stop + 1)
      end
      -- The mount summon fix: both paths clear `mount-id`, and a mount slice sets it.
      local clear = 'self:SetAttribute("mount-id", nil)\n'
      Replace("  " .. clear, "")
      Replace(clear, "")
      Replace('elseif kind == "mount" then\n  self:SetAttribute("type", nil)\n'
        .. '  self:SetAttribute("mount-id", value)\n', "")
      assert.same({ 2555, 917299575 }, Fingerprint(text)) -- before the mount summon fix
      local bind = 'owner:SetBindingClick(true, "PAD2", self:GetFrameRef("ring-close"))\n'
      Replace('  if not owner:GetAttribute("bars-watched") then\n    ' .. bind .. "  end\n", "  " .. bind)
      Replace('  owner:SetAttribute("session", (tonumber(owner:GetAttribute("session")) or 0) + 1)\n', "")
      assert.same({ 2414, 279778884 }, Fingerprint(text)) -- before item 7
    end)

    -- Loads the addon as at a login, next to Blizzard's bars, and calls `check` after each step until
    -- the buttons are wrapped. The order is the client's: files, ADDON_LOADED, the login events, then
    -- the next frame, which wraps the buttons. `events` are the login events and the events fired with
    -- them. After each one, `frame` also runs a frame.
    local function LogIn(events, frame, check)
      local bar
      ns = wow.LoadAddon({
        savedVariables = { SofaboundCharDB = { rings = { list = { { id = "1", slices = THREE } } } } },
        beforeLoad = function()
          bar = wow.MakeGamepadActionBar()
          wow.AddGamepadClicks() -- Blizzard's handlers come before ours
        end,
      })
      Ring = ns.Ring
      check("files", bar)
      wow.FireEvent("ADDON_LOADED", wow.ADDON_NAME)
      check("ADDON_LOADED", bar)
      for _, event in ipairs(events) do
        if event == "PLAYER_ENTERING_WORLD" then
          wow.FireEvent(event, true, false)
        else
          wow.FireEvent(event)
        end
        if frame then wow.AdvanceTime(0) end
        check(event, bar)
      end
      wow.AdvanceTime(0)
      check("next frame", bar)
      return bar
    end

    -- Every snippet in use: the header's own "_" attributes, and each wrap, by what it's on.
    local function Installed(bar)
      local header, attributes, wraps = Ring.GetHeader(), {}, {}
      for name, value in pairs(header.attributes) do
        if name:find("^_") then attributes[name] = Fingerprint(value) end
      end
      for _, wrap in ipairs(wow.wraps) do
        local on = bar.proxies[wrap.frame] and "bar button" or wrap.frame:GetName()
        assert.same({ "OnClick", header }, { wrap.script, wrap.header })
        local bodies = { Fingerprint(wrap.pre), wrap.post and Fingerprint(wrap.post) or "none" }
        wraps[on] = wraps[on] or { count = 0, bodies = bodies }
        wraps[on].count = wraps[on].count + 1
        assert.same(wraps[on].bodies, bodies)
      end
      return attributes, wraps
    end

    local ATTRIBUTES = {
      ["_ring-hide"] = FINGERPRINTS.HIDE_SNIPPET,
      ["_ring-close"] = FINGERPRINTS.CLOSE_SNIPPET,
      ["_ring-closeall"] = FINGERPRINTS.CLOSE_ALL_SNIPPET,
      ["_onstate-ringblock"] = FINGERPRINTS.STATE_SNIPPET,
    }
    local function Wraps(barButtons)
      local page = { count = 1, bodies = { FINGERPRINTS.PAGE_SNIPPET, "none" } }
      return {
        SofaboundRing_PagePrev = page,
        SofaboundRing_PageNext = page,
        SofaboundRing1 = { count = 1, bodies = { FINGERPRINTS.PRE_CLICK_SNIPPET, "none" } },
        SofaboundRing1_Close = { count = 1, bodies = { FINGERPRINTS.CLOSE_CLICK_SNIPPET, "none" } },
        ["bar button"] = barButtons and { count = 32,
          bodies = { FINGERPRINTS.BAR_PRE_SNIPPET, FINGERPRINTS.BAR_POST_SNIPPET } } or nil,
      }
    end
    local function Snippets()
      local found = {}
      for key, text in pairs(Ring) do
        if type(key) == "string" and key:find("_SNIPPET$") then found[key] = Fingerprint(text) end
      end
      return found
    end

    it("they're all still as reviewed after ADDON_LOADED, at login and once the buttons are wrapped (AC30)", function()
      for _, frame in ipairs({ false, true }) do
        for _, events in ipairs({
          { "PLAYER_LOGIN", "PLAYER_ENTERING_WORLD", "VARIABLES_LOADED", "SETTINGS_LOADED" },
          { "VARIABLES_LOADED", "PLAYER_LOGIN", "PLAYER_ENTERING_WORLD", "SETTINGS_LOADED" },
        }) do
          local watched
          local function Check(step, bar)
            assert.same(FINGERPRINTS, Snippets(), step)
            if step == "files" then return assert.same({}, wow.wraps) end
            local attributes, wraps = Installed(bar)
            assert.same(ATTRIBUTES, attributes, step)
            watched = Ring.GetHeader():GetAttribute("bars-watched") == true
            assert.same(Wraps(watched), wraps, step)
          end
          local bar = LogIn(events, frame, Check)
          assert.is_true(watched)
          -- Nor does anything change them a little later, when combat starts and ends, or for a ring.
          for _ = 1, 3 do wow.AdvanceTime(5) end
          Check("later", bar)
          wow.FireEvent("PLAYER_REGEN_DISABLED")
          wow.FireEvent("PLAYER_REGEN_ENABLED")
          wow.AdvanceTime(0)
          Tap()
          Check("ring opened", bar)
          Tap()
          Check("ring closed", bar)
          assert.same({}, wow.errors)
          assert.same({}, wow.blocked)
        end
      end
    end)

    -- A change made by any other event before the wrapping.
    it("no event that any file listens for changes them before the buttons are wrapped (AC30)", function()
      local LOGIN = { VARIABLES_LOADED = true, SETTINGS_LOADED = true, PLAYER_LOGIN = true,
        PLAYER_ENTERING_WORLD = true, ADDON_LOADED = true }
      wow.LoadAndInit()
      local seen, events = {}, {}
      for _, frame in ipairs(wow.frames) do
        for event in pairs(frame.events) do
          if not LOGIN[event] and not seen[event] then
            seen[event] = true
            events[#events + 1] = event
          end
        end
      end
      table.sort(events)
      assert.is_true(#events > 5)
      for _, event in ipairs({ "PLAYER_LOGIN", "PLAYER_ENTERING_WORLD", "VARIABLES_LOADED" }) do
        events[#events + 1] = event
      end
      local bar = LogIn(events, false, function(step) assert.same(FINGERPRINTS, Snippets(), step) end)
      local attributes, wraps = Installed(bar)
      assert.same(ATTRIBUTES, attributes)
      assert.same(Wraps(true), wraps)
      assert.same({}, wow.errors)
    end)

    it("the checksum notices a one-character change of the same length", function()
      local text = Ring.PAGE_SNIPPET
      local changed = text:gsub("total = 0", "total = 1", 1):gsub("i = pos", "i = poz", 1)
      assert.equal(#text, #changed)
      assert.are_not.same(Fingerprint(text), Fingerprint(changed))
    end)
  end)

  -- The display doesn't change what a tap uses. Every tap goes through the ring's real button.
  describe("picks in both styles (spec 023 AC9)", function()
    local KINDS = {
      { kind = "item", id = 111 }, { kind = "spell", id = 222 }, { kind = "mount", id = 7 },
      { kind = "pet", id = 40 }, { kind = "toy", id = 54452 }, { kind = "item", id = 333 },
      { kind = "spell", id = 444 }, { kind = "item", id = 555 },
    }
    -- What each slot's tap leaves on the button: its type, and the attribute holding the value.
    local USED = {
      { "item", "item", "item:111" }, { "spell", "spell", 222 }, { nil, "mount-id", 7 },
      { nil, "pet-guid", "BattlePet-0-A" }, { "toy", "toy", 54452 }, { "item", "item", "item:333" },
      { "spell", "spell", 444 }, { "item", "item", "item:555" },
    }
    local ATTRS = { "item", "spell", "toy", "macro", "macrotext", "pet-guid", "mount-id" }

    before_each(function()
      wow.mounts[7] = { name = "Swift Palomino", spellID = 23227, icon = 3001, isUsable = true, isCollected = true }
      wow.petSpecies[40] = { name = "Bombay Cat", icon = 3002 }
      wow.pets = { { guid = "BattlePet-0-A", speciesID = 40 } }
      wow.toys[54452] = { name = "Toy Train Set", icon = 3003, owned = true }
    end)

    after_each(function()
      assert.same({}, wow.errors)
      assert.same({}, wow.blocked)
    end)

    -- Opens the ring, points the stick (`aim`), taps again and checks what the tap used (nil: nothing).
    local function Use(ring, style, aim, want, label)
      local button, display = ring.button, ring.display
      Center()
      Tap()
      assert.is_true(ring:IsOpen(), label)
      assert.equal(style == "ring", display.overlay:IsVisible(), label)
      assert.equal(style == "flyout", display.flyout.root:IsVisible(), label)
      aim()
      wow.RunOnUpdate(0.1)
      wow.secureActions, wow.petSummons, wow.mountSummons = {}, {}, {}
      Tap()
      want = want or {}
      assert.equal(want[1], button:GetAttribute("type"), label)
      for _, name in ipairs(ATTRS) do
        local value = nil
        if name == want[2] then value = want[3] end
        assert.equal(value, button:GetAttribute(name), label .. " " .. name)
      end
      -- The stub runs item and spell actions. PostClick summons pets and mounts, out of combat only.
      local ran = (want[1] == "item" or want[1] == "spell") and 1 or 0
      assert.equal(ran, #wow.secureActions, label)
      if ran == 1 then assert.equal(want[3], wow.secureActions[1].value, label) end
      assert.equal(want[2] == "pet-guid" and not wow.inCombat and 1 or 0, #wow.petSummons, label)
      assert.equal(want[2] == "mount-id" and not wow.inCombat and 1 or 0, #wow.mountSummons, label)
      assert.is_false(ring:IsOpen(), label)
      assert.is_false(PAD2Bound(), label)
    end

    for _, style in ipairs({ "ring", "flyout" }) do
      for _, combat in ipairs({ false, true }) do
        it(style .. ": each direction uses its entry, and nothing else is used, combat = " .. tostring(combat),
          function()
          local ring = NewRing("1", KINDS)
          assert.is_true(ns.RingDisplay.SetStyle(ring, style))
          wow.inCombat = combat
          for slot = 1, 8 do
            Use(ring, style, function() AimAt(slot) end, USED[slot], style .. " slot " .. slot)
          end
          Use(ring, style, Center, nil, style .. " centered")
          Use(ring, style, function() Aim(0, 0.49) end, nil, style .. " dead zone")
          Use(ring, style, function() wow.gamepadState = nil end, nil, style .. " no stick")
          wow.inCombat = false
          assert.is_true(ring:SetSlices({ KINDS[1], KINDS[4], KINDS[5] }))
          wow.inCombat = combat
          local three = { USED[1], USED[4], USED[5] }
          for slot = 1, 8 do
            Use(ring, style, function() AimAt(slot) end, three[slot], style .. " 3 entries, slot " .. slot)
          end
        end)
      end
    end
  end)

  describe("angle wiring (AC7)", function()
    it("the snippet embeds RingMath.SnippetFragment() verbatim", function()
      assert.is_truthy(Ring.PRE_CLICK_SNIPPET:find(RingMath.SnippetFragment(), 1, true))
    end)

    it("no snippet contains the closure keyword or braces", function()
      for _, key in ipairs({ "PRE_CLICK_SNIPPET", "CLOSE_SNIPPET", "CLOSE_ALL_SNIPPET",
        "STATE_SNIPPET", "CLOSE_CLICK_SNIPPET", "HIDE_SNIPPET", "PAGE_SNIPPET" }) do
        local text = Ring[key]
        assert.is_nil(text:find("function", 1, true), key)
        assert.is_nil(text:find("[{}]"), key)
      end
    end)

    it("the slice used equals RingMath.PickSlice (empty slots: nothing) for a sweep, N = 1..8", function()
      for n = 1, 8 do
        local slices = {}
        for i = 1, n do slices[i] = { kind = "spell", id = i } end
        local ring = NewRing("1", slices)
        for step = 0, 47 do
          for _, len in ipairs({ 0.3, 0.9 }) do
            local a = step * 2 * math.pi / 48 + 0.01
            Tap()
            Aim(a, len)
            local stick = wow.gamepadState.sticks[STICK]
            local expected = RingMath.PickSlice(stick.x, stick.y, RingMath.DEAD_ZONE)
            if expected and expected > n then
              expected = nil -- empty slot
            end
            wow.secureActions = {}
            Tap()
            local used = wow.secureActions[1] and wow.secureActions[1].value
            assert.equal(expected, used, "n=" .. n .. " step=" .. step .. " len=" .. len)
            assert.is_false(ring:IsOpen())
          end
        end
        wow.Reset()
        ns = wow.LoadAddon()
        Ring, RingMath = ns.Ring, ns.RingMath
        Ring.RefreshStickIndex()
      end
    end)
  end)

  describe("empty slots (spec 010 AC4)", function()
    for _, combat in ipairs({ false, true }) do
      it("3 entries: each empty slot 4..8 uses nothing and closes, combat = " .. tostring(combat), function()
        local ring = NewRing("1", THREE)
        wow.inCombat = combat
        for slot = 4, 8 do
          Tap()
          assert.is_true(ring:IsOpen())
          AimAt(slot)
          Tap()
          assert.same({}, wow.secureActions, "slot " .. slot)
          assert.is_nil(ring.button:GetAttribute("type"), "slot " .. slot)
          assert.is_nil(ring.button:GetAttribute("item"))
          assert.is_nil(ring.button:GetAttribute("spell"))
          assert.is_false(ring:IsOpen())
          assert.is_false(PAD2Bound(ring.frame))
        end
        assert.same({}, wow.blocked)
      end)

      it("3 entries: slot 2 uses slice 2, combat = " .. tostring(combat), function()
        local ring = NewRing("1", THREE)
        wow.inCombat = combat
        Tap()
        AimAt(2)
        Tap()
        assert.equal(1, #wow.secureActions)
        assert.same({ "spell", 222 }, { wow.secureActions[1].type, wow.secureActions[1].value })
        assert.is_false(ring:IsOpen())
        assert.same({}, wow.blocked)
      end)
    end

    it("the snippet guards slots past slice-count after the shared fragment", function()
      local text = Ring.PRE_CLICK_SNIPPET
      local fragmentEnd = select(2, text:find(RingMath.SnippetFragment(), 1, true))
      local guard = text:find("if slice and slice > n then slice = nil end", 1, true)
      assert.is_truthy(guard)
      assert.is_true(guard > fragmentEnd)
      assert.is_true(guard < text:find('local kind = slice and', 1, true))
    end)

    it("a stale slice attribute past slice-count is never used", function()
      -- Defence in depth: even if slice-5-type were left set, slot 5 of a 3-entry ring is empty.
      local ring = NewRing("1", THREE)
      ring.button:SetAttribute("slice-5-type", "spell")
      ring.button:SetAttribute("slice-5-value", 555)
      Tap()
      AimAt(5)
      Tap()
      assert.same({}, wow.secureActions)
      assert.is_nil(ring.button:GetAttribute("type"))
      assert.is_false(ring:IsOpen())
    end)
  end)

  describe("collection slices (spec 015 T2, AC8)", function()
    local MOUNT, PET, TOY = 7, 40, 54452
    local ACTION_ATTRS = { "item", "spell", "toy", "macro", "macrotext", "pet-guid", "mount-id" }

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

    local function Slot(button, n)
      local p = "slice-" .. n .. "-"
      return { button:GetAttribute(p .. "type"), button:GetAttribute(p .. "value"),
        button:GetAttribute(p .. "kind"), button:GetAttribute(p .. "id") }
    end

    it("SliceAction maps each kind to its secure type and value", function()
      assert.same({ "item", "item:5" }, { Ring.SliceAction({ kind = "item", id = 5 }) })
      assert.same({ "spell", 6 }, { Ring.SliceAction({ kind = "spell", id = 6 }) })
      assert.same({ "mount", MOUNT }, { Ring.SliceAction({ kind = "mount", id = MOUNT }) })
      assert.same({ "toy", TOY }, { Ring.SliceAction({ kind = "toy", id = TOY }) })
      assert.same({ "pet", "BattlePet-0-B" }, { Ring.SliceAction({ kind = "pet", id = PET }) })
      for _, bad in ipairs({ { kind = "macro", id = 1 }, { kind = "pet", id = 0 }, { kind = "toy", id = "5" },
        { kind = 5, id = 5 }, "x", nil }) do
        assert.is_nil(Ring.SliceAction(bad))
      end
      assert.same({}, wow.collectionWrites)
    end)

    it("SetSlices writes type/value per the spec table plus the saved kind/id", function()
      local ring = NewRing("1", {
        { kind = "mount", id = MOUNT }, { kind = "toy", id = TOY }, { kind = "pet", id = PET },
        { kind = "item", id = 111 }, { kind = "spell", id = 222 },
      })
      local b = ring.button
      assert.equal(5, b:GetAttribute("slice-count"))
      assert.same({ "mount", MOUNT, "mount", MOUNT }, Slot(b, 1))
      assert.same({ "toy", TOY, "toy", TOY }, Slot(b, 2))
      assert.same({ "pet", "BattlePet-0-B", "pet", PET }, Slot(b, 3))
      assert.same({ "item", "item:111", "item", 111 }, Slot(b, 4))
      assert.same({ "spell", 222, "spell", 222 }, Slot(b, 5))
      assert.same({}, Slot(b, 6))
    end)

    it("a pet with no favourite uses the first owned pet of the species", function()
      wow.pets[2].favorite = nil
      local ring = NewRing("1", { { kind = "pet", id = PET } })
      assert.equal("BattlePet-0-A", ring.button:GetAttribute("slice-1-value"))
    end)

    it("an unowned pet keeps its slot with no value; an uncached mount keeps its ID", function()
      local ring = NewRing("1", {
        { kind = "item", id = 111 }, { kind = "pet", id = 41 }, { kind = "spell", id = 222 },
      })
      local b = ring.button
      assert.equal(3, b:GetAttribute("slice-count"))
      assert.same({ "pet", nil, "pet", 41 }, Slot(b, 2))
      assert.same({ "spell", 222, "spell", 222 }, Slot(b, 3))
      wow.mounts[MOUNT].cached = false
      ring:SetSlices({ { kind = "mount", id = MOUNT }, { kind = "toy", id = TOY } })
      assert.same({ "mount", MOUNT, "mount", MOUNT }, Slot(b, 1))
      assert.same({ "toy", TOY, "toy", TOY }, Slot(b, 2))
    end)

    it("without RingDisplay a mount keeps its ID, and a pet takes its slot with no value", function()
      ns.RingDisplay = nil
      local ring = NewRing("1", { { kind = "mount", id = MOUNT }, { kind = "pet", id = PET } })
      assert.equal(2, ring.button:GetAttribute("slice-count"))
      assert.same({ "mount", MOUNT, "mount", MOUNT }, Slot(ring.button, 1))
      assert.same({ "pet", nil, "pet", PET }, Slot(ring.button, 2))
    end)

    it("a GUID that isn't letters, digits and hyphens never reaches the button", function()
      for _, guid in ipairs({ "BattlePet-0-A\n/run x", "BattlePet 0", "a/b", string.rep("A", 65) }) do
        wow.pets = { { guid = guid, speciesID = PET } }
        ns.RingDisplay.ResetPetCache()
        assert.same({ "pet", nil }, { Ring.SliceAction({ kind = "pet", id = PET }) }, guid)
      end
      wow.pets = { { guid = string.rep("A", 64), speciesID = PET } }
      ns.RingDisplay.ResetPetCache()
      assert.equal(string.rep("A", 64), select(2, Ring.SliceAction({ kind = "pet", id = PET })))
    end)

    it("clears kind/id for slots past the new count", function()
      local ring = NewRing("1", { { kind = "mount", id = MOUNT }, { kind = "toy", id = TOY } })
      ring:SetSlices({ { kind = "toy", id = TOY } })
      assert.same({ "toy", TOY, "toy", TOY }, Slot(ring.button, 1))
      assert.same({}, Slot(ring.button, 2))
    end)

    for _, combat in ipairs({ false, true }) do
      it("the snippet sets each kind's type and attribute, clears the rest, combat = " .. tostring(combat), function()
        local ring = NewRing("1", {
          { kind = "item", id = 111 }, { kind = "mount", id = MOUNT }, { kind = "toy", id = TOY },
          { kind = "pet", id = PET }, { kind = "pet", id = 41 }, { kind = "spell", id = 222 },
        })
        local b = ring.button
        local expected = {
          { "item", "item", "item:111" }, { nil, "mount-id", MOUNT }, { "toy", "toy", TOY },
          { nil, "pet-guid", "BattlePet-0-B" }, { nil, nil, nil },
          { "spell", "spell", 222 },
        }
        for slot, want in ipairs(expected) do
          wow.inCombat = false
          Tap()
          assert.is_true(ring:IsOpen())
          -- Leftovers from every kind, set after the open tap, must not leak into this slot.
          for _, name in ipairs(ACTION_ATTRS) do b:SetAttribute(name, "stale") end
          wow.inCombat = combat
          AimAt(slot)
          Tap()
          assert.equal(want[1], b:GetAttribute("type"), "slot " .. slot)
          for _, name in ipairs(ACTION_ATTRS) do
            if name == want[2] then
              assert.equal(want[3], b:GetAttribute(name), "slot " .. slot .. " " .. name)
            else
              assert.is_nil(b:GetAttribute(name), "slot " .. slot .. " " .. name)
            end
          end
          assert.is_false(ring:IsOpen())
        end
        -- The stub's secure actions fire for item/spell only; a mount never casts.
        local used = {}
        for i, action in ipairs(wow.secureActions) do used[i] = { action.type, action.value } end
        assert.same({ { "item", "item:111" }, { "spell", 222 } }, used)
        -- The owned pet is summoned by PostClick out of combat only; the unowned one never.
        local summoned = {}
        for i, call in ipairs(wow.petSummons) do summoned[i] = call.guid end
        assert.same(combat and {} or { "BattlePet-0-B" }, summoned)
        assert.same(combat and {} or { { mountID = MOUNT, inCombat = false, secure = false } }, wow.mountSummons)
        assert.same({}, wow.blocked)
        assert.same({}, wow.collectionWrites)
      end)
    end

    it("an empty slot clears every action attribute too", function()
      local ring = NewRing("1", { { kind = "toy", id = TOY } })
      Tap()
      for _, name in ipairs(ACTION_ATTRS) do ring.button:SetAttribute(name, "stale") end
      AimAt(5)
      Tap()
      assert.is_nil(ring.button:GetAttribute("type"))
      for _, name in ipairs(ACTION_ATTRS) do assert.is_nil(ring.button:GetAttribute(name), name) end
    end)

    it("the snippet clears every action attribute, pet-guid and mount-id included", function()
      local text = Ring.PRE_CLICK_SNIPPET
      for _, name in ipairs(ACTION_ATTRS) do
        assert.is_truthy(text:find('self:SetAttribute("' .. name .. '", nil)', 1, true), name)
      end
    end)

    it("ActionsDiffer is false right after SetSlices and true when a pet pick or the list changes", function()
      local slices = { { kind = "pet", id = PET }, { kind = "mount", id = MOUNT } }
      local ring = NewRing("1", slices)
      assert.is_false(ring:ActionsDiffer(slices))
      wow.pets[2].favorite, wow.pets[1].favorite = nil, true
      assert.is_false(ring:ActionsDiffer(slices)) -- the cached pick is unchanged until a reset
      ns.RingDisplay.ResetPetCache()
      wow.inCombat = true
      assert.is_true(ring:ActionsDiffer(slices))
      assert.same({}, wow.blocked)
      wow.inCombat = false
      ring:SetSlices(slices)
      assert.is_false(ring:ActionsDiffer(slices))
      assert.is_true(ring:ActionsDiffer({ slices[1] }))
      assert.is_true(ring:ActionsDiffer({ slices[2], slices[1] }))
      assert.is_true(ring:ActionsDiffer({}))
      assert.is_false(NewRing("2", {}):ActionsDiffer({}))
    end)

    -- Spec 015 T6: pets are summoned by the ring button's insecure PostClick through
    -- C_PetJournal.SummonPetByGUID, not by macro text.
    local function Summoned()
      local list = {}
      for i, call in ipairs(wow.petSummons) do list[i] = call.guid end
      return list
    end
    local function PickSlot(slot, name)
      Tap(name)
      AimAt(slot)
      Tap(name)
    end

    it("T6: a pet slice has type pet and the GUID; the snippet clears type and sets pet-guid", function()
      local ring = NewRing("1", { { kind = "pet", id = PET }, { kind = "spell", id = 222 } })
      local b = ring.button
      assert.same({ "pet", "BattlePet-0-B", "pet", PET }, Slot(b, 1))
      Tap()
      b:SetAttribute("type", "spell")
      AimAt(1)
      Tap()
      assert.is_nil(b:GetAttribute("type"))
      assert.equal("BattlePet-0-B", b:GetAttribute("pet-guid"))
      assert.same({}, wow.secureActions)
    end)

    it("T6: PostClick summons once on the picking up click, never on the open tap", function()
      NewRing("1", { { kind = "pet", id = PET } })
      Tap()
      assert.same({}, Summoned())
      AimAt(1)
      Tap()
      assert.same({ "BattlePet-0-B" }, Summoned())
      assert.is_false(wow.petSummons[1].inCombat)
      assert.is_false(wow.petSummons[1].secure) -- from insecure PostClick, not a snippet
      Tap() -- opens again: clears pet-guid, no second summon
      assert.same({ "BattlePet-0-B" }, Summoned())
      assert.same({}, wow.blocked)
      assert.same({}, wow.collectionWrites)
    end)

    it("T6: PostClick runs after a cancelled click, so the open tap clears pet-guid first", function()
      local ring = NewRing("1", { { kind = "pet", id = PET } })
      ring.button:SetAttribute("pet-guid", "BattlePet-0-B")
      Tap()
      assert.is_true(ring:IsOpen())
      assert.is_nil(ring.button:GetAttribute("pet-guid"))
      assert.same({}, Summoned())
    end)

    it("T6: a refused open tap (disabled, retired, blocked or empty) clears pet-guid and summons nothing", function()
      local ring = NewRing("1", { { kind = "pet", id = PET } })
      local b = ring.button
      local cases = {
        function() Ring.SetEnabled(false) end,
        function() b:SetAttribute("retired", true) end,
        function() b:SetAttribute("slice-count", 0) end,
      }
      for i, setup in ipairs(cases) do
        Ring.SetEnabled(true)
        b:SetAttribute("retired", nil)
        b:SetAttribute("slice-count", 1)
        setup()
        b:SetAttribute("pet-guid", "BattlePet-0-B")
        Tap()
        assert.is_false(ring:IsOpen(), "case " .. i)
        assert.is_nil(b:GetAttribute("pet-guid"), "case " .. i)
      end
      Ring.SetEnabled(true)
      b:SetAttribute("retired", nil)
      b:SetAttribute("slice-count", 1)
      wow.SetMacroConditions({ dead = true })
      b:SetAttribute("pet-guid", "BattlePet-0-B")
      Tap()
      assert.is_false(ring:IsOpen())
      assert.is_nil(b:GetAttribute("pet-guid"))
      assert.same({}, Summoned())
    end)

    it("T6: a down click never summons", function()
      local ring = NewRing("1", { { kind = "pet", id = PET } })
      ring.button:SetAttribute("pet-guid", "BattlePet-0-B")
      assert.is_true(wow.RunClickCommand("SofaboundRing1 LeftButton true"))
      assert.is_false(Ring.SummonPickedPet(ring.button, true))
      assert.same({}, Summoned())
    end)

    it("T6: never summons in combat; the pick still sets pet-guid and writes nothing insecurely", function()
      local ring = NewRing("1", { { kind = "pet", id = PET } })
      Tap()
      wow.inCombat = true
      AimAt(1)
      Tap()
      assert.equal("BattlePet-0-B", ring.button:GetAttribute("pet-guid"))
      assert.is_false(Ring.SummonPickedPet(ring.button, false))
      assert.same({}, Summoned())
      assert.same({}, wow.blocked)
      wow.inCombat = false
      Tap() -- the next tap opens and clears the leftover GUID without summoning
      assert.is_nil(ring.button:GetAttribute("pet-guid"))
      assert.same({}, Summoned())
    end)

    it("T6: an unowned pet, the dead zone or a later non-pet slice never summons", function()
      NewRing("1", { { kind = "pet", id = 41 }, { kind = "pet", id = PET }, { kind = "spell", id = 222 } })
      PickSlot(1)
      assert.same({}, Summoned())
      PickSlot(2)
      assert.same({ "BattlePet-0-B" }, Summoned())
      PickSlot(3)
      Tap()
      Center()
      Tap()
      PickSlot(5) -- past slice-count
      assert.same({ "BattlePet-0-B" }, Summoned())
      assert.same({ { "spell", 222 } }, (function()
        local used = {}
        for i, action in ipairs(wow.secureActions) do used[i] = { action.type, action.value } end
        return used
      end)())
    end)

    it("T6: a bad or missing pet-guid is never passed to the API", function()
      local ring = NewRing("1", {})
      local b = ring.button
      for _, guid in ipairs({ "BattlePet-0-A\n/run x", "BattlePet 0", "a/b", string.rep("A", 65), "", 5, true }) do
        b:SetAttribute("pet-guid", guid)
        assert.is_false(Ring.SummonPickedPet(b, false), tostring(guid))
      end
      b:SetAttribute("pet-guid", nil)
      assert.is_false(Ring.SummonPickedPet(b, false))
      assert.same({}, Summoned())
      b:SetAttribute("pet-guid", string.rep("A", 64))
      assert.is_true(Ring.SummonPickedPet(b, false))
      assert.same({ string.rep("A", 64) }, Summoned())
    end)

    it("T6: a missing or raising SummonPetByGUID (or C_PetJournal) gives no Lua error", function()
      NewRing("1", { { kind = "pet", id = PET } })
      local journal = _G.C_PetJournal
      rawset(journal, "SummonPetByGUID", nil)
      PickSlot(1)
      rawset(journal, "SummonPetByGUID", function() error("boom") end)
      PickSlot(1)
      _G.C_PetJournal = nil
      PickSlot(1)
      _G.C_PetJournal = journal
      assert.same({}, Summoned())
      assert.same({}, wow.collectionWrites)
    end)

    it("T6: a pet on a paged-to ring is summoned through the opener's button", function()
      local a = NewRing("A", { { kind = "spell", id = 222 } })
      local c = NewRing("C", { { kind = "pet", id = PET } })
      Ring.SetPageOrder({ a, c })
      Tap("SofaboundRingA")
      assert.is_true(wow.RunClickCommand("SofaboundRing_PageNext LeftButton true"))
      assert.is_true(c:IsOpen())
      AimAt(1)
      Tap("SofaboundRingA")
      assert.same({ "BattlePet-0-B" }, Summoned())
      assert.is_nil(c.button:GetAttribute("pet-guid"))
    end)

    -- Mounts are summoned by the same PostClick, through C_MountJournal.SummonByID, never by a cast.
    local function Mounted()
      local list = {}
      for i, call in ipairs(wow.mountSummons) do list[i] = call.mountID end
      return list
    end

    it("mount: summons once on the picking up click with no cast, and again on the next pick", function()
      local ring = NewRing("1", { { kind = "mount", id = MOUNT } })
      local b = ring.button
      Tap()
      assert.same({}, Mounted())
      b:SetAttribute("type", "spell")
      AimAt(1)
      Tap()
      assert.is_nil(b:GetAttribute("type"))
      assert.equal(MOUNT, b:GetAttribute("mount-id"))
      assert.same({ { mountID = MOUNT, inCombat = false, secure = false } }, wow.mountSummons)
      Tap() -- opens again: clears mount-id and summons nothing
      assert.is_nil(b:GetAttribute("mount-id"))
      assert.same({ MOUNT }, Mounted())
      AimAt(1)
      Tap() -- the same call while mounted; whether it dismounts is checked in game
      assert.same({ MOUNT, MOUNT }, Mounted())
      assert.same({}, wow.secureActions)
      assert.same({}, Summoned())
      assert.same({}, wow.blocked)
      assert.same({}, wow.collectionWrites)
    end)

    it("mount: a refused open tap (disabled, retired, empty or blocked) clears mount-id, no summon", function()
      local ring = NewRing("1", { { kind = "mount", id = MOUNT } })
      local b = ring.button
      for i, setup in ipairs({
        function() Ring.SetEnabled(false) end,
        function() b:SetAttribute("retired", true) end,
        function() b:SetAttribute("slice-count", 0) end,
        function() wow.SetMacroConditions({ dead = true }) end,
      }) do
        Ring.SetEnabled(true)
        b:SetAttribute("retired", nil)
        b:SetAttribute("slice-count", 1)
        setup()
        b:SetAttribute("mount-id", MOUNT)
        Tap()
        assert.is_false(ring:IsOpen(), "case " .. i)
        assert.is_nil(b:GetAttribute("mount-id"), "case " .. i)
      end
      assert.same({}, Mounted())
    end)

    it("mount: a down click never summons", function()
      local ring = NewRing("1", { { kind = "mount", id = MOUNT } })
      ring.button:SetAttribute("mount-id", MOUNT)
      assert.is_true(wow.RunClickCommand("SofaboundRing1 LeftButton true"))
      assert.is_false(Ring.SummonPickedMount(ring.button, true))
      assert.same({}, Mounted())
    end)

    it("mount: a pick in combat summons nothing, and leaving combat doesn't summon it later", function()
      local ring = NewRing("1", { { kind = "mount", id = MOUNT } })
      Tap()
      wow.inCombat = true
      AimAt(1)
      Tap()
      assert.equal(MOUNT, ring.button:GetAttribute("mount-id"))
      assert.is_false(Ring.SummonPickedMount(ring.button, false))
      wow.inCombat = false
      wow.FireEvent("PLAYER_REGEN_ENABLED")
      assert.same({}, Mounted())
      Tap()
      assert.is_nil(ring.button:GetAttribute("mount-id"))
      assert.same({}, Mounted())
      assert.same({}, wow.secureActions)
      assert.same({}, wow.blocked)
    end)

    it("mount: a later pet, spell, dead-zone or empty pick never summons the last mount", function()
      NewRing("1", { { kind = "mount", id = MOUNT }, { kind = "pet", id = PET }, { kind = "spell", id = 222 } })
      PickSlot(1)
      PickSlot(2)
      PickSlot(3)
      Tap()
      Center()
      Tap()
      PickSlot(5) -- past slice-count
      assert.same({ MOUNT }, Mounted())
      assert.same({ "BattlePet-0-B" }, Summoned())
      assert.equal(1, #wow.secureActions)
      assert.equal(222, wow.secureActions[1].value)
    end)

    it("mount: a bad ID is never passed to the API, 0 (a random favorite) included", function()
      local b = NewRing("1", {}).button
      for _, id in ipairs({ 0, -1, 1.5, "7", "", true, 0 / 0, math.huge, 2 ^ 31, 2 ^ 32 }) do
        b:SetAttribute("mount-id", id)
        assert.is_false(Ring.SummonPickedMount(b, false), tostring(id))
      end
      b:SetAttribute("mount-id", nil)
      assert.is_false(Ring.SummonPickedMount(b, false))
      assert.same({}, Mounted())
      assert.same({}, wow.collectionWrites)
      b:SetAttribute("mount-id", MOUNT)
      assert.is_true(Ring.SummonPickedMount(b, false))
      assert.same({ MOUNT }, Mounted())
    end)

    it("mount: a missing or raising SummonByID (or C_MountJournal) gives no Lua error", function()
      NewRing("1", { { kind = "mount", id = MOUNT } })
      local journal = _G.C_MountJournal
      rawset(journal, "SummonByID", false)
      PickSlot(1)
      local raised = 0
      rawset(journal, "SummonByID", function() raised = raised + 1 error("boom") end)
      PickSlot(1)
      assert.equal(1, raised)
      _G.C_MountJournal = nil
      PickSlot(1)
      _G.C_MountJournal = journal
      assert.same({}, Mounted())
      assert.same({}, wow.secureActions)
      assert.same({}, wow.errors)
    end)

    it("mount: in combat, picking the active mount dismounts once and never summons", function()
      NewRing("1", { { kind = "mount", id = MOUNT }, { kind = "spell", id = 222 } })
      wow.mounts[MOUNT].isActive, wow.mounts[MOUNT].isUsable = true, false
      wow.inCombat = true
      Tap()
      assert.same({}, wow.dismounts)
      AimAt(1)
      Tap()
      assert.same({ { inCombat = true, secure = false } }, wow.dismounts)
      wow.mounts[MOUNT].isActive = false -- now on foot: picking it again does nothing, then or later
      PickSlot(1)
      wow.inCombat = false
      wow.FireEvent("PLAYER_REGEN_ENABLED")
      assert.equal(1, #wow.dismounts)
      wow.inCombat = true
      wow.mounts[MOUNT].isActive = true
      PickSlot(2) -- another slice never dismounts through the addon
      Tap()
      Center()
      Tap()
      assert.equal(1, #wow.dismounts)
      assert.same({}, Mounted())
      assert.same({}, wow.blocked)
      assert.same({}, wow.collectionWrites)
    end)

    it("mount: in combat, another mount, an uncached or secret one, or no RingDisplay never dismounts", function()
      wow.mounts[8] = { name = "Other", spellID = 5, icon = 1, isCollected = true, isActive = true }
      local ring = NewRing("1", { { kind = "mount", id = MOUNT } })
      local b, mount = ring.button, wow.mounts[MOUNT]
      wow.inCombat = true
      PickSlot(1) -- mount 8 is the one being ridden
      assert.equal(MOUNT, b:GetAttribute("mount-id"))
      mount.isActive, mount.cached = true, false
      assert.is_false(Ring.DismountPickedMount(b, false))
      mount.cached = nil
      local secret, isSecret = {}, _G.issecretvalue
      local original = C_MountJournal.GetMountInfoByID
      _G.issecretvalue = function(v) return v == secret end
      rawset(C_MountJournal, "GetMountInfoByID", function(id)
        local r = { original(id) }
        r[4] = secret -- isActive
        return unpack(r, 1, 13)
      end)
      assert.is_false(Ring.DismountPickedMount(b, false))
      rawset(C_MountJournal, "GetMountInfoByID", original)
      _G.issecretvalue = isSecret
      local info = ns.RingDisplay.MountInfo
      ns.RingDisplay.MountInfo = function() error("boom") end
      assert.is_false(Ring.DismountPickedMount(b, false))
      ns.RingDisplay.MountInfo = info
      local display = ns.RingDisplay
      ns.RingDisplay = nil
      assert.is_false(Ring.DismountPickedMount(b, false))
      ns.RingDisplay = display
      assert.same({}, wow.dismounts)
      assert.is_true(Ring.DismountPickedMount(b, false)) -- the check itself works
      assert.equal(1, #wow.dismounts)
    end)

    it("mount: no Dismount() on a down click, out of combat, or with a bad ID; API errors are contained", function()
      local b = NewRing("1", {}).button
      wow.mounts[MOUNT].isActive = true
      b:SetAttribute("mount-id", MOUNT)
      assert.is_false(Ring.DismountPickedMount(b, false)) -- out of combat SummonByID handles it
      wow.inCombat = true
      assert.is_false(Ring.DismountPickedMount(b, true))
      wow.inCombat = false
      for _, id in ipairs({ 0, -1, 1.5, "7", true, 2 ^ 31 }) do
        b:SetAttribute("mount-id", id)
        wow.inCombat = true
        assert.is_false(Ring.DismountPickedMount(b, false), tostring(id))
        wow.inCombat = false
      end
      b:SetAttribute("mount-id", MOUNT)
      wow.inCombat = true
      assert.same({}, wow.dismounts)
      local original, raised = _G.Dismount, 0
      _G.Dismount = nil
      assert.is_false(Ring.DismountPickedMount(b, false))
      _G.Dismount = function() raised = raised + 1 error("boom") end
      assert.is_true(Ring.DismountPickedMount(b, false))
      _G.Dismount = original
      assert.equal(1, raised)
      assert.same({}, Mounted())
      assert.same({}, wow.errors)
    end)

    it("mount: out of combat, picking the active mount uses SummonByID, not Dismount()", function()
      NewRing("1", { { kind = "mount", id = MOUNT } })
      wow.mounts[MOUNT].isActive = true
      PickSlot(1)
      assert.same({ MOUNT }, Mounted())
      assert.same({}, wow.dismounts)
    end)

    it("mount: one on a paged-to ring is summoned through the opener's button", function()
      local a = NewRing("A", { { kind = "spell", id = 222 } })
      local c = NewRing("C", { { kind = "mount", id = MOUNT } })
      Ring.SetPageOrder({ a, c })
      Tap("SofaboundRingA")
      assert.is_true(wow.RunClickCommand("SofaboundRing_PageNext LeftButton true"))
      AimAt(1)
      Tap("SofaboundRingA")
      assert.same({ MOUNT }, Mounted())
      assert.is_nil(c.button:GetAttribute("mount-id"))
      assert.same({}, wow.secureActions)
    end)
  end)

  describe("state driver (AC11)", function()
    for _, condition in ipairs({ "dead", "vehicleui", "petbattle" }) do
      it(condition .. " closes an open ring in combat and blocks opening", function()
        local ring = NewRing("1", THREE)
        Tap()
        wow.inCombat = true
        wow.SetMacroConditions({ [condition] = true })
        assert.is_false(ring:IsOpen())
        assert.is_false(PAD2Bound(ring.frame))
        Tap()
        assert.is_false(ring:IsOpen())
        assert.same({}, wow.secureActions)
        wow.SetMacroConditions({})
        Tap()
        assert.is_true(ring:IsOpen())
        assert.same({}, wow.blocked)
      end)
    end
  end)

  describe("enabled switch (AC12)", function()
    it("disabled: a tap opens nothing and prints nothing", function()
      local ring = NewRing("1", THREE)
      assert.is_true(Ring.SetEnabled(false))
      local before = #wow.chat
      Tap()
      assert.is_false(ring:IsOpen())
      assert.equal(before, #wow.chat)
      Ring.SetEnabled(true)
      Tap()
      assert.is_true(ring:IsOpen())
    end)

    it("disabled empty ring prints nothing either", function()
      NewRing("1")
      Ring.SetEnabled(false)
      local before = #wow.chat
      Tap()
      assert.equal(before, #wow.chat)
    end)

    it("set before the first ring, it applies to the new header", function()
      Ring.SetEnabled(false)
      local ring = NewRing("1", THREE)
      Tap()
      assert.is_false(ring:IsOpen())
    end)

    it("SetEnabled returns false in combat and changes nothing", function()
      NewRing("1", THREE)
      wow.inCombat = true
      assert.is_false(Ring.SetEnabled(false))
      assert.is_true(Ring.GetHeader():GetAttribute("rings-enabled"))
      assert.same({}, wow.blocked)
    end)
  end)

  describe("key down/up (AC13)", function()
    for _, cvar in ipairs({ true, false }) do
      it("open/use works with ActionButtonUseKeyDown = " .. tostring(cvar), function()
        wow.actionButtonUseKeyDown = cvar
        local ring = NewRing("1", THREE)
        Tap()
        assert.is_true(ring:IsOpen())
        AimAt(2)
        Tap()
        assert.equal(1, #wow.secureActions)
        assert.is_false(ring:IsOpen())
      end)

      it("a down click neither toggles nor acts, CVar = " .. tostring(cvar), function()
        wow.actionButtonUseKeyDown = cvar
        local ring = NewRing("1", THREE)
        Tap("SofaboundRing1 LeftButton true")
        assert.is_false(ring:IsOpen())
        Tap()
        AimAt(2)
        Tap("SofaboundRing1 LeftButton true")
        assert.is_true(ring:IsOpen())
        assert.same({}, wow.secureActions)
      end)
    end
  end)

  describe("empty ring (AC16)", function()
    -- These cover the message path; the editor path (spec 011) is tested below with a fake Open.
    before_each(function() ns.RingEditor = nil end)

    it("doesn't open, and one tap prints the message once", function()
      local ring = NewRing("1")
      Tap()
      assert.is_false(ring:IsOpen())
      assert.equal(1, ChatContains("Ring 1 is empty. Add items with /sofa rings."))
      Tap("SofaboundRing1 LeftButton true") -- down click: no message
      assert.equal(1, ChatContains("is empty"))
      Tap()
      assert.equal(2, ChatContains("is empty"))
    end)

    it("uses the ring's own display name", function()
      NewRing("Food")
      Tap("SofaboundRingFood")
      assert.equal(1, ChatContains("Ring Food is empty."))
    end)

    it("prints nothing while the state driver blocks rings", function()
      NewRing("1")
      wow.SetMacroConditions({ dead = true })
      Tap()
      assert.equal(0, ChatContains("is empty"))
    end)

    it("a ring with slices prints nothing on open or use", function()
      NewRing("1", THREE)
      Tap()
      Tap()
      assert.equal(0, ChatContains("is empty"))
    end)
  end)

  describe("two rings (AC18)", function()
    local one, food
    before_each(function()
      one = NewRing("1", THREE)
      food = NewRing("Food", { { kind = "spell", id = 900 }, { kind = "item", id = 901 } })
    end)

    it("have their own globals and attributes", function()
      assert.equal(one.button, _G.SofaboundRing1)
      assert.equal(food.button, _G.SofaboundRingFood)
      assert.equal(food.closeButton, _G.SofaboundRingFood_Close)
      assert.are_not.equal(one.frame, food.frame)
      assert.equal(3, one.button:GetAttribute("slice-count"))
      assert.equal(2, food.button:GetAttribute("slice-count"))
      assert.equal(900, food.button:GetAttribute("slice-1-value"))
      assert.equal("item:111", one.button:GetAttribute("slice-1-value"))
      assert.is_nil(food.button:GetAttribute("slice-3-type"))
    end)

    it("opening one closes the other, both ways", function()
      Tap("SofaboundRing1")
      assert.is_true(one:IsOpen())
      Tap("SofaboundRingFood")
      assert.is_true(food:IsOpen())
      assert.is_false(one:IsOpen())
      assert.is_false(one.button:GetAttribute("open"))
      -- one owner (the header): B now closes Food, not ring 1
      assert.equal("SofaboundRingFood_Close", HeaderBinding("PAD2").button)
      Tap("SofaboundRing1")
      assert.is_true(one:IsOpen())
      assert.is_false(food:IsOpen())
      assert.same({}, wow.secureActions)
    end)

    it("B closes only the open one", function()
      Tap("SofaboundRingFood")
      assert.equal("SofaboundRingFood_Close", HeaderBinding("PAD2").button)
      wow.PressKey("PAD2")
      assert.is_false(food:IsOpen())
      assert.is_false(one:IsOpen())
      assert.same({}, wow.secureActions)
    end)

    it("each uses its own slices", function()
      Tap("SofaboundRingFood")
      AimAt(2)
      Tap("SofaboundRingFood")
      assert.equal("item:901", wow.secureActions[1].value)
    end)
  end)

  -- In game, the client scrubs every snippet argument after self, so a ring handle passed into
  -- _ring-close arrived as nil and nothing ever closed the ring. The stubs scrub the same way.
  describe("closing survives argument scrubbing (in-game regression)", function()
    local function AssertClosed(ring)
      assert.is_false(ring:IsOpen())
      assert.is_false(ring.button:GetAttribute("open"))
      assert.is_false(ring.frame:IsGamePadStickEnabled())
      assert.is_false(PAD2Bound(ring.frame))
    end

    it("stores the ring's index on its button and close button", function()
      local a, b = NewRing("1"), NewRing("Food")
      assert.equal(1, a.button:GetAttribute("ring-index"))
      assert.equal(1, a.closeButton:GetAttribute("ring-index"))
      assert.equal(2, b.button:GetAttribute("ring-index"))
      assert.equal(2, b.closeButton:GetAttribute("ring-index"))
    end)

    it("the close snippet ignores a frame handle argument (scrubbed to nil) and a bad index", function()
      local ring = NewRing("1", THREE)
      Tap()
      _G.SecureHandlerExecute(Ring.GetHeader(), [[
        self:RunAttribute("_ring-close", self:GetFrameRef("ring-1"))
        self:RunAttribute("_ring-close", 99)
        self:RunAttribute("_ring-close", "x")
      ]])
      assert.is_true(ring:IsOpen())
      assert.is_true(ring.button:GetAttribute("open"))
    end)

    it("second tap with the stick centered closes and sets open false", function()
      local ring = NewRing("1", THREE)
      Tap()
      assert.is_true(ring.button:GetAttribute("open"))
      Center()
      Tap()
      AssertClosed(ring)
      assert.same({}, wow.secureActions)
    end)

    it("second tap aimed at a slice uses it and closes", function()
      local ring = NewRing("1", THREE)
      Tap()
      AimAt(2)
      Tap()
      assert.equal(222, wow.secureActions[1].value)
      AssertClosed(ring)
    end)

    it("B (close button) closes", function()
      local ring = NewRing("1", THREE)
      Tap()
      assert.is_true(wow.PressKey("PAD2"))
      AssertClosed(ring)
    end)

    it("ring:Close and Ring.CloseAll close out of combat", function()
      local one = NewRing("1", THREE)
      local food = NewRing("Food", THREE)
      Tap()
      assert.is_true(one:Close())
      AssertClosed(one)
      Tap("SofaboundRingFood")
      assert.is_true(Ring.CloseAll())
      AssertClosed(food)
    end)

    it("the state driver's block closes it", function()
      local ring = NewRing("1", THREE)
      Tap()
      wow.SetMacroConditions({ dead = true })
      AssertClosed(ring)
    end)
  end)

  describe("camera stick while open (AC17)", function()
    -- The rules for each stick are in wow.SticksReachGame; tests/camera_hold_spec.lua has the rest.
    it("no ring frame has a stick handler, and only the camera hold frame has Blizzard's", function()
      local ring = NewRing("1", THREE)
      Tap()
      Tap()
      ring:SetSlices(THREE)
      assert.is_nil(ring.frame:GetScript("OnGamePadStick"))
      local with = {}
      for _, frame in ipairs(wow.frames) do
        if frame.scripts.OnGamePadStick then with[#with + 1] = frame end
      end
      local hold = Ring.GetCameraHoldFrame()
      assert.equal(1, #with)
      assert.equal(hold, with[1])
      assert.equal(hold.blizzardStickHandler, hold.scripts.OnGamePadStick)
    end)

    it("keeps the camera and passes movement while open", function()
      NewRing("1", THREE)
      Tap()
      assert.same({ true, false }, { wow.SticksReachGame(0.5, 0.5) })
      assert.is_false(wow.FireGamePadStick("Camera", 0.5, 0.5))
      assert.is_false(wow.FireGamePadStick("Right", 0.5, 0.5))
      assert.is_true(wow.FireGamePadStick("Movement", 0.5, 0.5))
      assert.is_true(wow.FireGamePadStick("Left", 0.5, 0.5))
    end)

    it("leaves the camera alone once closed, and works in combat with nothing blocked", function()
      local ring = NewRing("1", THREE)
      assert.same({ true, true }, { wow.SticksReachGame() }) -- closed: stick input not enabled
      wow.inCombat = true
      Tap()
      assert.same({ true, false }, { wow.SticksReachGame() })
      Center()
      Tap()
      assert.is_false(ring:IsOpen())
      assert.same({ true, true }, { wow.SticksReachGame() })
      assert.same({}, wow.blocked)
    end)

    it("stick input changes no attributes or shown state", function()
      local ring = NewRing("1", THREE)
      Tap()
      local before = {}
      for k, v in pairs(ring.button.attributes) do before[k] = v end
      wow.SticksReachGame()
      assert.same(before, ring.button.attributes)
      assert.is_true(ring:IsOpen())
      assert.same({}, wow.secureActions)
    end)
  end)

  describe("camera hold after a close", function()
    local function Held()
      return Ring.IsCameraHeld()
    end

    it("one shared, unnamed, unprotected, parentless hold frame, hidden with stick input off", function()
      NewRing("1", THREE)
      NewRing("Food", THREE)
      local hold = Ring.GetCameraHoldFrame()
      assert.is_not_nil(hold)
      assert.is_nil(hold:GetName())
      assert.is_falsy(hold.protected)
      assert.is_nil(hold:GetParent())
      assert.is_false(hold:IsShown())
      assert.is_false(hold:IsGamePadStickEnabled())
      local holds = 0
      for _, frame in ipairs(wow.frames) do
        if frame.scripts.OnUpdate == hold.scripts.OnUpdate then holds = holds + 1 end
      end
      assert.equal(1, holds)
    end)

    it("starts when a second tap uses a slice with the stick still pushed", function()
      local ring = NewRing("1", THREE)
      Tap()
      assert.is_true(Held()) -- an open ring holds the camera too
      AimAt(2)
      Tap()
      assert.equal(222, wow.secureActions[1].value)
      assert.is_false(ring:IsOpen())
      assert.is_true(Held())
      assert.is_true(Ring.GetCameraHoldFrame():IsGamePadStickEnabled())
      assert.is_false(wow.FireGamePadStick("Camera", 1, 0))
      assert.is_false(wow.FireGamePadStick("Right", 1, 0))
      assert.is_true(wow.FireGamePadStick("Movement", 1, 0))
      assert.is_true(wow.FireGamePadStick("Left", 1, 0))
    end)

    it("ends once the stick is back inside the dead zone", function()
      NewRing("1", THREE)
      Tap()
      AimAt(1)
      Tap()
      assert.is_true(Held())
      Aim(0, RingMath.DEAD_ZONE + 0.05)
      wow.RunOnUpdate(0.016)
      assert.is_true(Held())
      Aim(0, RingMath.DEAD_ZONE - 0.05)
      wow.RunOnUpdate(0.016)
      assert.is_false(Held())
      assert.is_false(Ring.GetCameraHoldFrame():IsGamePadStickEnabled())
      assert.is_true(wow.FireGamePadStick("Camera", 1, 0))
    end)

    it("ends at CAMERA_HOLD_MAX even with the stick still pushed", function()
      NewRing("1", THREE)
      Tap()
      AimAt(1)
      Tap()
      wow.RunOnUpdate(Ring.CAMERA_HOLD_MAX * 0.6)
      assert.is_true(Held())
      wow.RunOnUpdate(Ring.CAMERA_HOLD_MAX * 0.5)
      assert.is_false(Held())
      assert.is_true(wow.FireGamePadStick("Camera", 1, 0))
    end)

    it("a new close restarts the cap", function()
      NewRing("1", THREE)
      Tap()
      AimAt(1)
      Tap()
      wow.RunOnUpdate(Ring.CAMERA_HOLD_MAX * 0.8)
      Tap()
      wow.RunOnUpdate(Ring.CAMERA_HOLD_MAX) -- an open ring holds the camera, with no cap
      assert.is_true(Held())
      Tap()
      assert.is_true(Held())
      wow.RunOnUpdate(Ring.CAMERA_HOLD_MAX * 0.8)
      assert.is_true(Held())
    end)

    it("a ring that opens during the hold takes it over, with no cap", function()
      local ring = NewRing("1", THREE)
      Tap()
      AimAt(1)
      Tap()
      assert.is_true(Held())
      Tap()
      assert.is_true(ring:IsOpen())
      wow.RunOnUpdate(Ring.CAMERA_HOLD_MAX * 2)
      assert.is_true(Held())
      assert.same({ true, false }, { wow.SticksReachGame() })
    end)

    it("switching rings replaces the closed ring's hold with the open ring's", function()
      NewRing("1", THREE)
      local food = NewRing("Food", THREE)
      Tap("SofaboundRing1")
      AimAt(1)
      Tap("SofaboundRingFood")
      assert.is_true(food:IsOpen())
      wow.RunOnUpdate(Ring.CAMERA_HOLD_MAX * 2)
      assert.is_true(Held())
    end)

    it("starts on B, Close, CloseAll and the state driver too", function()
      local ring = NewRing("1", THREE)
      local closers = {
        function() wow.PressKey("PAD2") end,
        function() ring:Close() end,
        function() Ring.CloseAll() end,
        function() wow.SetMacroConditions({ dead = true }) end,
      }
      for _, close in ipairs(closers) do
        wow.SetMacroConditions({})
        Ring.EndCameraHold()
        Center()
        Tap()
        assert.is_true(ring:IsOpen())
        AimAt(2)
        close()
        assert.is_false(ring:IsOpen())
        assert.is_true(Held())
      end
    end)

    it("works in combat with nothing blocked", function()
      local ring = NewRing("1", THREE)
      wow.inCombat = true
      Tap()
      AimAt(2)
      Tap()
      assert.is_false(ring:IsOpen())
      assert.is_true(Held())
      assert.is_false(wow.FireGamePadStick("Camera", 1, 0))
      Center()
      wow.RunOnUpdate(0.016)
      assert.is_false(Held())
      assert.same({}, wow.blocked)
    end)

    it("no hold when the stick is centered at close, or with no controller", function()
      local ring = NewRing("1", THREE)
      Tap()
      Center()
      Tap()
      assert.is_false(ring:IsOpen())
      assert.is_false(Held())
      Tap()
      wow.gamepadState = nil
      Tap()
      assert.is_false(Held())
    end)

    it("no hold when the ring never opened", function()
      local ring = NewRing("1", THREE)
      AimAt(1)
      ring:SetSlices(THREE)
      ring:Close()
      Ring.CloseAll()
      wow.SetMacroConditions({ dead = true })
      assert.is_false(Held())
      assert.is_true(wow.FireGamePadStick("Camera", 1, 0))
    end)

    it("changes no attributes, actions or bindings", function()
      local ring = NewRing("1", THREE)
      Tap()
      AimAt(2)
      Tap()
      local before = {}
      for k, v in pairs(ring.button.attributes) do before[k] = v end
      local actions = #wow.secureActions
      wow.FireGamePadStick("Camera", 1, 0)
      wow.FireGamePadStick("Movement", 1, 0)
      wow.RunOnUpdate(Ring.CAMERA_HOLD_MAX)
      assert.same(before, ring.button.attributes)
      assert.equal(actions, #wow.secureActions)
      assert.is_false(PAD2Bound(ring.frame))
      assert.is_nil(wow.overrideBindings[Ring.GetCameraHoldFrame()])
    end)
  end)

  describe("Close and CloseAll", function()
    it("Close hides an open ring out of combat", function()
      local ring = NewRing("1", THREE)
      Tap()
      assert.is_true(ring:Close())
      assert.is_false(ring:IsOpen())
      assert.is_false(PAD2Bound(ring.frame))
    end)

    it("Close returns false in combat and changes nothing", function()
      local ring = NewRing("1", THREE)
      Tap()
      wow.inCombat = true
      assert.is_false(ring:Close())
      assert.is_true(ring:IsOpen())
      assert.same({}, wow.blocked)
    end)

    it("CloseAll closes every ring; false in combat", function()
      local one = NewRing("1", THREE)
      NewRing("Food", THREE)
      Tap()
      wow.inCombat = true
      assert.is_false(Ring.CloseAll())
      assert.is_true(one:IsOpen())
      wow.inCombat = false
      assert.is_true(Ring.CloseAll())
      assert.is_false(one:IsOpen())
      assert.same({}, wow.blocked)
    end)

    it("CloseAll before any ring is harmless", function()
      assert.is_true(Ring.CloseAll())
    end)
  end)

  describe("RefreshStickIndex", function()
    it("finds the Camera stick, else falls back to 2", function()
      assert.equal(2, Ring.RefreshStickIndex())
      wow.stickConfigNames = { [0] = "Movement", [1] = "Gyro", [2] = "Camera" }
      assert.equal(3, Ring.RefreshStickIndex())
      wow.stickConfigNames = {}
      assert.equal(2, Ring.RefreshStickIndex())
    end)

    it("stores the index on the header", function()
      NewRing("1")
      wow.stickConfigNames = { [0] = "Camera" }
      Ring.RefreshStickIndex()
      assert.equal(1, Ring.GetHeader():GetAttribute("stick-index"))
    end)

    it("survives a raising or missing C_GamePad", function()
      _G.C_GamePad = { StickIndexToConfigName = function() error("boom") end }
      assert.equal(2, Ring.RefreshStickIndex())
      _G.C_GamePad = nil
      assert.equal(2, Ring.RefreshStickIndex())
    end)

    it("looks only as far as stickCount when there's a controller", function()
      wow.SetStick(1, 0, 0) -- stickCount 2
      wow.stickConfigNames = { [0] = "Movement", [1] = "Movement", [2] = "Camera" }
      assert.equal(2, Ring.RefreshStickIndex()) -- not found within 2: fallback
    end)

    it("returns false in combat", function()
      wow.inCombat = true
      assert.is_false(Ring.RefreshStickIndex())
    end)
  end)

  -------------------------------------------------------------------------
  -- Spec 011 T3: paging, the shown ring's slot, one binding owner, retire/reuse, empty-ring tap
  -------------------------------------------------------------------------
  local PAGE_KEYS = { "PAD2", "PADLSHOULDER", "PADRSHOULDER" }

  local function NoSessionBindings()
    for owner, keys in pairs(wow.overrideBindings) do
      for _, key in ipairs(PAGE_KEYS) do
        assert.is_nil(keys[key], key .. " still bound on " .. tostring(owner))
      end
    end
  end

  local function NoRingShown(rings)
    for _, ring in ipairs(rings) do
      assert.is_false(ring.frame:IsShown(), ring.id)
      assert.is_false(ring.button:GetAttribute("open"), ring.id)
    end
  end

  local function Entries(n, base)
    local list = {}
    for i = 1, n do list[i] = { kind = "spell", id = (base or 0) + i } end
    return list
  end

  local function RB() return wow.PressBumper("RIGHT") end
  local function LB() return wow.PressBumper("LEFT") end

  describe("page buttons (spec 011 T3)", function()
    it("are made with the header: named, protected, down clicks, a step, wrapped by the header", function()
      NewRing("1", THREE)
      local buttons = Ring.GetPageButtons()
      assert.equal(_G.SofaboundRing_PagePrev, buttons.prev)
      assert.equal(_G.SofaboundRing_PageNext, buttons.next)
      for _, button in ipairs({ buttons.prev, buttons.next }) do
        assert.is_true(button.protected)
        assert.same({ "AnyDown" }, button.registeredClicks)
        assert.is_false(button:IsMouseEnabled())
        assert.equal(0, #button.points)
      end
      assert.equal(-1, buttons.prev:GetAttribute("page-step"))
      assert.equal(1, buttons.next:GetAttribute("page-step"))
      local wrapped = {}
      for _, wrap in ipairs(wow.wraps) do
        if wrap.pre == Ring.PAGE_SNIPPET then
          assert.equal(Ring.GetHeader(), wrap.header)
          wrapped[wrap.frame] = true
        end
      end
      assert.is_true(wrapped[buttons.prev])
      assert.is_true(wrapped[buttons.next])
    end)

    it("only once, for every ring", function()
      NewRing("1", THREE)
      NewRing("Food", THREE)
      local count = 0
      for _, wrap in ipairs(wow.wraps) do
        if wrap.pre == Ring.PAGE_SNIPPET then count = count + 1 end
      end
      assert.equal(2, count)
    end)

    it("the first New refuses when a page-button name is already taken", function()
      _G.CreateFrame("Button", "SofaboundRing_PageNext", _G.UIParent)
      assert.is_nil(Ring.New({ id = "1", slices = {} }))
      assert.is_nil(_G.SofaboundRing1)
      assert.is_nil(Ring.GetHeader())
    end)

    it("opening binds LB/RB to the page buttons and B to the opener's close, all on the header", function()
      local ring = NewRing("1", THREE)
      Tap()
      local header = Ring.GetHeader()
      assert.equal("SofaboundRing_PagePrev", HeaderBinding("PADLSHOULDER").button)
      assert.equal("SofaboundRing_PageNext", HeaderBinding("PADRSHOULDER").button)
      assert.is_true(HeaderBinding("PADLSHOULDER").priority)
      assert.is_true(HeaderBinding("PADRSHOULDER").priority)
      assert.equal("SofaboundRing1_Close", HeaderBinding("PAD2").button)
      for owner in pairs(wow.overrideBindings) do
        assert.equal(header, owner) -- one owner
      end
      assert.equal(ring.index, header:GetAttribute("opener-index"))
      assert.equal(ring.index, header:GetAttribute("shown-index"))
    end)

    it("a page click with no session does nothing", function()
      local a = NewRing("1", THREE)
      local c = NewRing("C", THREE)
      Ring.SetPageOrder({ a, c })
      assert.is_true(wow.RunClickCommand("SofaboundRing_PageNext LeftButton true"))
      assert.is_false(a:IsOpen())
      assert.is_false(c:IsOpen())
      assert.is_nil(Ring.GetHeader():GetAttribute("shown-index"))
    end)
  end)

  describe("SetPageOrder (spec 011 T3)", function()
    it("writes the non-empty, non-retired rings in list order", function()
      local a = NewRing("A", Entries(2))
      local b = NewRing("B")
      local c = NewRing("C", Entries(3))
      assert.is_true(Ring.SetPageOrder({ a, b, c }))
      local header = Ring.GetHeader()
      assert.equal(2, header:GetAttribute("page-count"))
      assert.equal(a.index, header:GetAttribute("page-1"))
      assert.equal(c.index, header:GetAttribute("page-2"))
      assert.is_nil(header:GetAttribute("page-3"))
    end)

    it("SetSlices refreshes it: filling adds a ring, emptying removes it", function()
      local a = NewRing("A", Entries(2))
      local b = NewRing("B")
      Ring.SetPageOrder({ a, b })
      local header = Ring.GetHeader()
      assert.equal(1, header:GetAttribute("page-count"))
      b:SetSlices(Entries(1))
      assert.equal(2, header:GetAttribute("page-count"))
      assert.equal(b.index, header:GetAttribute("page-2"))
      a:SetSlices({})
      assert.equal(1, header:GetAttribute("page-count"))
      assert.equal(b.index, header:GetAttribute("page-1"))
      assert.is_nil(header:GetAttribute("page-2"))
    end)

    it("an empty list clears the order and is the list SetSlices rewrites from (spec 023)", function()
      local a = NewRing("A", Entries(2))
      local b = NewRing("B", Entries(2))
      assert.is_true(Ring.SetPageOrder({ a, b }))
      assert.is_true(Ring.SetPageOrder({}))
      local header = Ring.GetHeader()
      for _ = 1, 2 do
        assert.equal(0, header:GetAttribute("page-count"))
        assert.is_nil(header:GetAttribute("page-1"))
        assert.is_nil(header:GetAttribute("page-2"))
        assert.is_true(a:SetSlices(Entries(3)))
      end
    end)

    it("skips duplicates and things that aren't rings", function()
      local a = NewRing("A", Entries(2))
      assert.is_true(Ring.SetPageOrder({ a, a, "x", {} }))
      assert.equal(1, Ring.GetHeader():GetAttribute("page-count"))
    end)

    it("returns false in combat (or for a non-table) and changes nothing", function()
      local a = NewRing("A", Entries(2))
      local c = NewRing("C", Entries(2))
      Ring.SetPageOrder({ a })
      wow.inCombat = true
      assert.is_false(Ring.SetPageOrder({ a, c }))
      assert.equal(1, Ring.GetHeader():GetAttribute("page-count"))
      assert.same({}, wow.blocked)
      wow.inCombat = false
      assert.is_false(Ring.SetPageOrder(nil))
      assert.equal(1, Ring.GetHeader():GetAttribute("page-count"))
    end)
  end)

  describe("paging (spec 011 AC18, unit part)", function()
    local a, b, c, all
    before_each(function()
      a = NewRing("A", Entries(2, 100))
      b = NewRing("B")
      c = NewRing("C", Entries(3, 300))
      all = { a, b, c }
      assert.is_true(Ring.SetPageOrder(all))
    end)

    local function Shown()
      return Ring.GetHeader():GetAttribute("shown-index")
    end

    for _, combat in ipairs({ false, true }) do
      it("RB skips the empty ring and stops at the end; LB comes back and stops, combat = "
          .. tostring(combat), function()
        wow.inCombat = combat
        Tap("SofaboundRingA")
        assert.is_true(a:IsOpen())
        assert.is_true(RB())
        assert.is_true(c:IsOpen())
        assert.is_false(a:IsOpen())
        assert.is_false(b:IsOpen())
        assert.equal(c.index, Shown())
        assert.is_true(c.frame:IsGamePadStickEnabled())
        assert.is_false(a.frame:IsGamePadStickEnabled())
        assert.is_true(a.button:GetAttribute("open")) -- the opener stays open
        assert.is_false(c.button:GetAttribute("open"))
        RB() -- no wrap
        assert.is_true(c:IsOpen())
        assert.is_false(a:IsOpen())
        LB()
        assert.is_true(a:IsOpen())
        assert.is_false(c:IsOpen())
        assert.equal(a.index, Shown())
        LB() -- no wrap
        assert.is_true(a:IsOpen())
        assert.is_false(c:IsOpen())
        assert.same({}, wow.secureActions)
        assert.same({}, wow.blocked)
      end)

      it("with C shown, A's second tap uses C's slot 3 and closes, combat = " .. tostring(combat), function()
        wow.inCombat = combat
        Tap("SofaboundRingA")
        RB()
        AimAt(3)
        Tap("SofaboundRingA")
        assert.equal(1, #wow.secureActions)
        assert.same({ "spell", 303 }, { wow.secureActions[1].type, wow.secureActions[1].value })
        assert.equal(303, a.button:GetAttribute("spell")) -- copied into the opener's own button
        assert.is_nil(c.button:GetAttribute("type"))
        NoRingShown(all)
        NoSessionBindings()
        assert.same({}, wow.blocked)
      end)
    end

    it("paging changes no binding: B, LB and RB stay on the header", function()
      Tap("SofaboundRingA")
      local calls = #wow.overrideCalls
      RB()
      assert.equal(calls, #wow.overrideCalls)
      assert.equal("SofaboundRingA_Close", HeaderBinding("PAD2").button)
      assert.equal("SofaboundRing_PageNext", HeaderBinding("PADRSHOULDER").button)
    end)

    it("B after paging closes the whole session", function()
      Tap("SofaboundRingA")
      RB()
      assert.is_true(wow.PressKey("PAD2"))
      NoRingShown(all)
      NoSessionBindings()
      assert.same({}, wow.secureActions)
      assert.is_false(RB()) -- the bumpers are free again
    end)

    it("tapping the paged-to ring closes the session and opens it fresh", function()
      Tap("SofaboundRingA")
      RB()
      Tap("SofaboundRingC")
      assert.is_true(c:IsOpen())
      assert.is_false(a:IsOpen())
      assert.is_false(a.button:GetAttribute("open"))
      assert.is_true(c.button:GetAttribute("open"))
      assert.equal(c.index, Ring.GetHeader():GetAttribute("opener-index"))
      assert.equal("SofaboundRingC_Close", HeaderBinding("PAD2").button)
      assert.same({}, wow.secureActions)
      AimAt(1)
      Tap("SofaboundRingC")
      assert.equal(301, wow.secureActions[1].value)
    end)

    it("a ring outside the page order can't page", function()
      local d = NewRing("D", Entries(2, 400)) -- not in the order given above
      Tap("SofaboundRingD")
      RB()
      LB()
      assert.is_true(d:IsOpen())
      assert.is_false(a:IsOpen())
      assert.is_false(c:IsOpen())
    end)

    it("paging back to the opener and using works", function()
      Tap("SofaboundRingA")
      RB()
      LB()
      AimAt(2)
      Tap("SofaboundRingA")
      assert.equal(102, wow.secureActions[1].value)
    end)

    it("a flip with the stick pushed keeps the camera held and starts no hold after closing", function()
      AimAt(2)
      Tap("SofaboundRingA")
      for _, Page in ipairs({ RB, LB }) do
        Page()
        assert.is_true(Ring.IsCameraHeld())
        wow.RunOnUpdate(Ring.CAMERA_HOLD_MAX * 2) -- past the limit of a hold after closing
        assert.same({ true, false }, { wow.SticksReachGame() })
      end
      wow.PressKey("PAD2")
      assert.is_true(Ring.IsCameraHeld()) -- a real close starts one
      wow.RunOnUpdate(Ring.CAMERA_HOLD_MAX)
      assert.is_false(Ring.IsCameraHeld())
    end)

    it("the shown ring's display redraws on a flip", function()
      Tap("SofaboundRingA")
      assert.is_not_nil(c.display)
      RB()
      assert.equal(3, c.display.count)
      assert.equal("Ring C", c.display.title:GetText())
      assert.is_true(c.display.overlay:IsVisible())
    end)
  end)

  describe("the shown ring's slice count guards the second tap (spec 011)", function()
    for _, combat in ipairs({ false, true }) do
      it("C shown (3 entries), A has 5: slot 4 uses nothing, combat = " .. tostring(combat), function()
        local a = NewRing("A", Entries(5, 100))
        local c = NewRing("C", Entries(3, 300))
        Ring.SetPageOrder({ a, c })
        wow.inCombat = combat
        Tap("SofaboundRingA")
        RB()
        AimAt(4)
        Tap("SofaboundRingA")
        assert.same({}, wow.secureActions)
        assert.is_nil(a.button:GetAttribute("type"))
        NoRingShown({ a, c })
        NoSessionBindings()
        assert.same({}, wow.blocked)
      end)
    end
  end)

  describe("every close path clears B/LB/RB (spec 011 AC19)", function()
    local a, c, other, all
    before_each(function()
      a = NewRing("A", Entries(2, 100))
      c = NewRing("C", Entries(3, 300))
      other = NewRing("Other", Entries(1, 500))
      all = { a, c, other }
      Ring.SetPageOrder({ a, c })
    end)

    local paths = {
      { "use", function() AimAt(1); Tap("SofaboundRingA") end },
      { "B", function() wow.PressKey("PAD2") end },
      { "centered tap", function() Center(); Tap("SofaboundRingA") end },
      { "state driver dead", function() wow.SetMacroConditions({ dead = true }) end },
      { "CloseAll", function() assert.is_true(Ring.CloseAll()) end },
      { "SetSlices on the shown ring", function() assert.is_true(c:SetSlices(Entries(2, 300))) end },
      { "SetSlices on the paged-away opener", function() assert.is_true(a:SetSlices(Entries(2, 100))) end },
      { "Close on the opener", function() assert.is_true(a:Close()) end },
      { "Retire the shown ring", function() assert.is_true(c:Retire()) end },
    }
    for _, path in ipairs(paths) do
      for _, paged in ipairs({ false, true }) do
        it(path[1] .. ", paged = " .. tostring(paged), function()
          Tap("SofaboundRingA")
          if paged then RB() end
          if not paged and path[1]:find("shown ring", 1, true) then
            Tap("SofaboundRingC") -- C opened directly is the shown ring
          end
          path[2]()
          NoRingShown(all)
          NoSessionBindings()
          assert.is_nil(Ring.GetHeader():GetAttribute("shown-index"))
          assert.is_nil(Ring.GetHeader():GetAttribute("opener-index"))
          assert.same({}, wow.blocked)
        end)
      end
    end

    it("opening another ring leaves only that ring's bindings, on the header", function()
      Tap("SofaboundRingA")
      RB()
      Tap("SofaboundRingOther")
      assert.is_true(other:IsOpen())
      assert.is_false(a:IsOpen())
      assert.is_false(c:IsOpen())
      assert.is_false(a.button:GetAttribute("open"))
      local header = Ring.GetHeader()
      for owner in pairs(wow.overrideBindings) do assert.equal(header, owner) end
      assert.equal("SofaboundRingOther_Close", HeaderBinding("PAD2").button)
      assert.equal(other.index, header:GetAttribute("opener-index"))
      assert.equal(other.index, header:GetAttribute("shown-index"))
    end)

    it("closing a ring outside the session leaves the session alone", function()
      Tap("SofaboundRingA")
      RB()
      assert.is_true(other:Close())
      assert.is_true(c:IsOpen())
      assert.equal("SofaboundRingA_Close", HeaderBinding("PAD2").button)
    end)
  end)

  describe("empty-ring tap opens the editor (spec 011 AC17, tap part)", function()
    local calls
    before_each(function()
      calls = {}
      ns.RingEditor = { Open = function(id) calls[#calls + 1] = id end }
    end)
    after_each(function() ns.RingEditor = nil end)

    it("out of combat: calls RingEditor.Open with the ID once per tap, prints nothing", function()
      local ring = NewRing("Food")
      local chat = #wow.chat
      Tap("SofaboundRingFood")
      assert.same({ "Food" }, calls)
      Tap("SofaboundRingFood LeftButton true") -- down click: nothing
      assert.same({ "Food" }, calls)
      Tap("SofaboundRingFood")
      assert.same({ "Food", "Food" }, calls)
      assert.equal(chat, #wow.chat)
      assert.is_false(ring:IsOpen())
    end)

    it("in combat: prints the message once and doesn't call Open", function()
      NewRing("Food")
      wow.inCombat = true
      Tap("SofaboundRingFood")
      assert.same({}, calls)
      assert.equal(1, ChatContains("Ring Food is empty. Add items with /sofa rings."))
      assert.same({}, wow.blocked)
    end)

    it("looks the editor up at call time; without one it prints the message", function()
      NewRing("Food")
      ns.RingEditor = nil
      Tap("SofaboundRingFood")
      assert.equal(1, ChatContains("Ring Food is empty. Add items with /sofa rings."))
      ns.RingEditor = { Open = function(id) calls[#calls + 1] = id end }
      Tap("SofaboundRingFood")
      assert.same({ "Food" }, calls)
    end)

    it("disabled, blocked, or a ring with slices: no Open", function()
      NewRing("Food")
      NewRing("1", THREE)
      Ring.SetEnabled(false)
      Tap("SofaboundRingFood")
      Ring.SetEnabled(true)
      wow.SetMacroConditions({ dead = true })
      Tap("SofaboundRingFood")
      wow.SetMacroConditions({})
      Tap()
      Tap()
      assert.same({}, calls)
    end)
  end)

  describe("Retire and reuse (spec 011 T3)", function()
    it("a retired ring's tap opens nothing, prints nothing and doesn't call Open", function()
      local calls = 0
      ns.RingEditor = { Open = function() calls = calls + 1 end }
      local ring = NewRing("Food", THREE)
      assert.is_true(ring:Retire())
      assert.is_true(Ring.IsRetired(ring))
      assert.is_true(ring.button:GetAttribute("retired"))
      assert.equal(0, ring.button:GetAttribute("slice-count"))
      local chat = #wow.chat
      Tap("SofaboundRingFood")
      assert.is_false(ring:IsOpen())
      assert.equal(chat, #wow.chat)
      assert.equal(0, calls)
      -- a retired button that somehow still had slices refuses too
      ring.button:SetAttribute("slice-count", 3)
      Tap("SofaboundRingFood")
      assert.is_false(ring:IsOpen())
      ns.RingEditor = nil
    end)

    it("leaves the page order and paging skips it", function()
      local a = NewRing("A", Entries(2))
      local c = NewRing("C", Entries(3))
      Ring.SetPageOrder({ a, c })
      assert.is_true(c:Retire())
      local header = Ring.GetHeader()
      assert.equal(1, header:GetAttribute("page-count"))
      assert.equal(a.index, header:GetAttribute("page-1"))
      Tap("SofaboundRingA")
      RB()
      assert.is_true(a:IsOpen())
      assert.is_false(c:IsOpen())
    end)

    it("the page snippet also skips a retired ring still listed in the order", function()
      local a = NewRing("A", Entries(2))
      local c = NewRing("C", Entries(3))
      local d = NewRing("D", Entries(1))
      Ring.SetPageOrder({ a, c, d })
      c.button:SetAttribute("retired", true) -- order not rewritten
      Tap("SofaboundRingA")
      RB()
      assert.is_true(d:IsOpen())
      assert.is_false(c:IsOpen())
    end)

    it("closes an open ring and clears the session's bindings", function()
      local ring = NewRing("Food", THREE)
      Tap("SofaboundRingFood")
      assert.is_true(ring:Retire())
      assert.is_false(ring:IsOpen())
      NoSessionBindings()
    end)

    it("returns false in combat and changes nothing", function()
      local ring = NewRing("Food", THREE)
      wow.inCombat = true
      assert.is_false(ring:Retire())
      assert.is_false(Ring.IsRetired(ring))
      assert.is_nil(ring.button:GetAttribute("retired"))
      assert.equal(3, ring.button:GetAttribute("slice-count"))
      assert.same({}, wow.blocked)
    end)

    it("New with exactly the same ID reuses the instance: no new frames or registration", function()
      local ring = NewRing("Food", THREE)
      local index = ring.index
      ring:Retire()
      local frames, wraps = #wow.frames, #wow.wraps
      local count = Ring.GetHeader():GetAttribute("ring-count")
      local record = { id = "Food", slices = {} }
      local again = Ring.New(record)
      assert.equal(ring, again)
      assert.equal(ring.button, again.button)
      assert.equal(_G.SofaboundRingFood, again.button)
      assert.equal(index, again.button:GetAttribute("ring-index"))
      assert.equal(index, again.index)
      assert.equal(count, Ring.GetHeader():GetAttribute("ring-count"))
      assert.equal(frames, #wow.frames)
      assert.equal(wraps, #wow.wraps)
      assert.equal(record, again.record)
      assert.equal("food", again.key)
      assert.is_false(Ring.IsRetired(again))
      assert.is_nil(again.button:GetAttribute("retired"))
      assert.equal(0, again.button:GetAttribute("slice-count")) -- slices are the caller's job
      assert.is_true(again:SetSlices(THREE))
      Tap("SofaboundRingFood")
      assert.is_true(again:IsOpen())
      AimAt(2)
      Tap("SofaboundRingFood")
      assert.equal(222, wow.secureActions[1].value)
    end)

    it("a different-case ID makes new frames", function()
      local ring = NewRing("food", THREE)
      ring:Retire()
      local other = Ring.New({ id = "Food", slices = {} })
      assert.is_not_nil(other)
      assert.are_not.equal(ring, other)
      assert.are_not.equal(ring.button, other.button)
      assert.equal(ring.index + 1, other.index)
      assert.equal(ring.button, _G.SofaboundRingfood)
      assert.equal(other.button, _G.SofaboundRingFood)
    end)

    it("a ring that isn't retired still makes New refuse", function()
      NewRing("Food", THREE)
      assert.is_nil(Ring.New({ id = "Food", slices = {} }))
    end)

    it("a foreign global with a ring's name still makes New refuse", function()
      _G.CreateFrame("Button", "SofaboundRingFood", _G.UIParent)
      assert.is_nil(Ring.New({ id = "Food", slices = {} }))
      local ring = NewRing("Snack", THREE)
      ring:Retire()
      _G.SofaboundRingSnack_Close = _G.CreateFrame("Button", nil, _G.UIParent) -- close name taken over
      assert.is_nil(Ring.New({ id = "Snack", slices = {} }))
      _G.SofaboundRingSnack_Close = nil
    end)

    it("New in combat refuses even a reuse", function()
      local ring = NewRing("Food", THREE)
      ring:Retire()
      wow.inCombat = true
      assert.is_nil(Ring.New({ id = "Food", slices = {} }))
      assert.is_true(Ring.IsRetired(ring))
      assert.same({}, wow.blocked)
    end)
  end)

  it("the file never names the old feature words", function()
    local file = assert(io.open("Sofabound/Ring.lua", "r"))
    local text = file:read("*a")
    file:close()
    assert.is_nil(text:find("[Ww]heel"))
    assert.is_nil(text:find("[Rr]adial"))
    assert.is_nil(text:find("GamepadMode", 1, true))
  end)
end)
