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
    return wow.RunClickCommand(name or "CouchcraftRing1")
  end

  local function PAD2Bound(frame)
    return wow.overrideBindings[frame] ~= nil and wow.overrideBindings[frame].PAD2 ~= nil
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
      assert.equal(_G.CouchcraftRing1, ring.button)
      assert.equal(_G.CouchcraftRing1_Close, ring.closeButton)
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
      assert.equal(4, #wow.wraps)
    end)

    it("returns nil in combat with nothing blocked", function()
      wow.inCombat = true
      assert.is_nil(Ring.New({ id = "1", slices = {} }))
      assert.same({}, wow.blocked)
      assert.is_nil(_G.CouchcraftRing1)
    end)

    it("a second New for the same ID returns nil and registers nothing", function()
      local ring = NewRing("1", THREE)
      local frames, wraps = #wow.frames, #wow.wraps
      assert.is_nil(Ring.New({ id = "1", slices = {} }))
      assert.is_nil(Ring.New({ id = "1", slices = THREE }))
      assert.equal(ring.button, _G.CouchcraftRing1)
      assert.equal(ring.closeButton, _G.CouchcraftRing1_Close)
      assert.equal(1, Ring.GetHeader():GetAttribute("ring-count"))
      assert.is_nil(Ring.GetHeader():GetAttribute("frameref-ring-2"))
      assert.equal(frames, #wow.frames)
      assert.equal(wraps, #wow.wraps)
      assert.same({}, wow.blocked)
    end)

    it("refuses when only the close-button name is taken", function()
      _G.CreateFrame("Button", "CouchcraftRingFood_Close", _G.UIParent)
      assert.is_nil(Ring.New({ id = "Food", slices = {} }))
      assert.is_nil(_G.CouchcraftRingFood)
    end)

    it("rings 1 and 1Close don't collide; B on ring 1 clicks ring 1's close button", function()
      local one = NewRing("1", THREE)
      local other = NewRing("1Close", { { kind = "spell", id = 777 } })
      assert.equal(one.button, _G.CouchcraftRing1)
      assert.equal(one.closeButton, _G.CouchcraftRing1_Close)
      assert.equal(other.button, _G.CouchcraftRing1Close)
      assert.equal(other.closeButton, _G.CouchcraftRing1Close_Close)
      assert.are_not.equal(one.closeButton, other.button)
      Tap("CouchcraftRing1")
      assert.equal("CouchcraftRing1_Close", wow.overrideBindings[one.frame].PAD2.button)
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
      local slices = { { kind = "mount", id = 1 }, { kind = "item", id = -1 }, "x" }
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
      assert.equal("CouchcraftRing1_Close", wow.overrideBindings[ring.frame].PAD2.button)
      assert.is_true(wow.overrideBindings[ring.frame].PAD2.priority)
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

  describe("angle wiring (AC7)", function()
    it("the snippet embeds RingMath.SnippetFragment() verbatim", function()
      assert.is_truthy(Ring.PRE_CLICK_SNIPPET:find(RingMath.SnippetFragment(), 1, true))
    end)

    it("no snippet contains the closure keyword or braces", function()
      for _, key in ipairs({ "PRE_CLICK_SNIPPET", "CLOSE_SNIPPET", "CLOSE_ALL_SNIPPET",
        "STATE_SNIPPET", "CLOSE_CLICK_SNIPPET" }) do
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
        Tap("CouchcraftRing1 LeftButton true")
        assert.is_false(ring:IsOpen())
        Tap()
        AimAt(2)
        Tap("CouchcraftRing1 LeftButton true")
        assert.is_true(ring:IsOpen())
        assert.same({}, wow.secureActions)
      end)
    end
  end)

  describe("empty ring (AC16)", function()
    it("doesn't open, and one tap prints the message once", function()
      local ring = NewRing("1")
      Tap()
      assert.is_false(ring:IsOpen())
      assert.equal(1, ChatContains("Ring 1 is empty. Add items with /cc ring add."))
      Tap("CouchcraftRing1 LeftButton true") -- down click: no message
      assert.equal(1, ChatContains("is empty"))
      Tap()
      assert.equal(2, ChatContains("is empty"))
    end)

    it("uses the ring's own display name", function()
      NewRing("Food")
      Tap("CouchcraftRingFood")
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
      assert.equal(one.button, _G.CouchcraftRing1)
      assert.equal(food.button, _G.CouchcraftRingFood)
      assert.equal(food.closeButton, _G.CouchcraftRingFood_Close)
      assert.are_not.equal(one.frame, food.frame)
      assert.equal(3, one.button:GetAttribute("slice-count"))
      assert.equal(2, food.button:GetAttribute("slice-count"))
      assert.equal(900, food.button:GetAttribute("slice-1-value"))
      assert.equal("item:111", one.button:GetAttribute("slice-1-value"))
      assert.is_nil(food.button:GetAttribute("slice-3-type"))
    end)

    it("opening one closes the other, both ways", function()
      Tap("CouchcraftRing1")
      assert.is_true(one:IsOpen())
      Tap("CouchcraftRingFood")
      assert.is_true(food:IsOpen())
      assert.is_false(one:IsOpen())
      assert.is_false(one.button:GetAttribute("open"))
      assert.is_false(PAD2Bound(one.frame))
      Tap("CouchcraftRing1")
      assert.is_true(one:IsOpen())
      assert.is_false(food:IsOpen())
      assert.same({}, wow.secureActions)
    end)

    it("B closes only the open one", function()
      Tap("CouchcraftRingFood")
      assert.equal("CouchcraftRingFood_Close", wow.overrideBindings[food.frame].PAD2.button)
      wow.PressKey("PAD2")
      assert.is_false(food:IsOpen())
      assert.is_false(one:IsOpen())
      assert.same({}, wow.secureActions)
    end)

    it("each uses its own slices", function()
      Tap("CouchcraftRingFood")
      AimAt(2)
      Tap("CouchcraftRingFood")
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
      Tap("CouchcraftRingFood")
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
    it("sets the ring frame's OnGamePadStick once, at creation", function()
      local ring = NewRing("1", THREE)
      assert.equal(Ring.OnGamePadStick, ring.frame:GetScript("OnGamePadStick"))
      Tap()
      Tap()
      ring:SetSlices(THREE)
      assert.equal(Ring.OnGamePadStick, ring.frame:GetScript("OnGamePadStick"))
      -- only the ring frame and the shared camera-hold frame have one
      local count = 0
      for _, frame in ipairs(wow.frames) do
        if frame.scripts.OnGamePadStick then count = count + 1 end
      end
      assert.equal(2, count)
      assert.equal(Ring.OnGamePadStick, Ring.GetCameraHoldFrame():GetScript("OnGamePadStick"))
    end)

    it("consumes the camera stick and passes the movement stick while open", function()
      NewRing("1", THREE)
      Tap()
      assert.is_false(wow.FireGamePadStick("Camera", 0.5, 0.5))
      assert.is_false(wow.FireGamePadStick("Right", 0.5, 0.5))
      assert.is_true(wow.FireGamePadStick("Movement", 0.5, 0.5))
      assert.is_true(wow.FireGamePadStick("Left", 0.5, 0.5))
    end)

    it("passes unknown stick names", function()
      NewRing("1", THREE)
      Tap()
      assert.is_true(wow.FireGamePadStick("Cursor", 1, 0))
      assert.is_true(wow.FireGamePadStick("", 1, 0))
      assert.is_true(Ring.OnGamePadStick(nil, nil, 0, 0))
      assert.is_true(Ring.OnGamePadStick(nil, 5, 0, 0))
    end)

    it("leaves the camera alone once closed, and works in combat with nothing blocked", function()
      local ring = NewRing("1", THREE)
      assert.is_true(wow.FireGamePadStick("Camera", 1, 0)) -- closed: stick input not enabled
      wow.inCombat = true
      Tap()
      assert.is_false(wow.FireGamePadStick("Camera", 1, 0))
      Center()
      Tap()
      assert.is_false(ring:IsOpen())
      assert.is_true(wow.FireGamePadStick("Camera", 1, 0))
      assert.same({}, wow.blocked)
    end)

    it("the handler only returns a value: no attributes or shown state change", function()
      local ring = NewRing("1", THREE)
      Tap()
      local before = {}
      for k, v in pairs(ring.button.attributes) do before[k] = v end
      wow.FireGamePadStick("Camera", 1, 0)
      wow.FireGamePadStick("Movement", 1, 0)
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
      assert.is_false(Held())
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
      assert.is_false(Held()) -- opening ends it
      Tap()
      assert.is_true(Held())
      wow.RunOnUpdate(Ring.CAMERA_HOLD_MAX * 0.8)
      assert.is_true(Held())
    end)

    it("ends when a ring opens again (the open ring holds the camera itself)", function()
      local ring = NewRing("1", THREE)
      Tap()
      AimAt(1)
      Tap()
      assert.is_true(Held())
      Tap()
      assert.is_true(ring:IsOpen())
      assert.is_false(Held())
      assert.is_false(wow.FireGamePadStick("Camera", 1, 0)) -- the ring frame's own handler
    end)

    it("switching rings ends the hold the closed one started", function()
      NewRing("1", THREE)
      local food = NewRing("Food", THREE)
      Tap("CouchcraftRing1")
      AimAt(1)
      Tap("CouchcraftRingFood")
      assert.is_true(food:IsOpen())
      assert.is_false(Held())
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

  it("the file never names the old feature words", function()
    local file = assert(io.open("Couchcraft/Ring.lua", "r"))
    local text = file:read("*a")
    file:close()
    assert.is_nil(text:find("[Ww]heel"))
    assert.is_nil(text:find("[Rr]adial"))
    assert.is_nil(text:find("GamepadMode", 1, true))
  end)
end)
