-- Spec 026 T2: the flick button. An open ring binds the right stick's four direction keys on the header
-- to SofaboundRing_Flick, whose snippet uses the aimed entry when the stick comes back to the center
-- (AC5 to AC9, the second tap (section 6), Ring.GetFlickAim, section 7 and AC11's runtime part). The
-- presses go through the stubs' override bindings: wow.KeyDown is a push's DOWN, wow.ReleaseKey an UP.
local wow = require("tests.wow_stubs")

local STICK = 2 -- the stubs' camera stick
local FLICK = "SofaboundRing_Flick"
local KEYS = { UP = "PADRSTICKUP", DOWN = "PADRSTICKDOWN", LEFT = "PADRSTICKLEFT", RIGHT = "PADRSTICKRIGHT" }
local MOUSE = { PADRSTICKUP = "KeyUp", PADRSTICKDOWN = "KeyDown", PADRSTICKLEFT = "KeyLeft",
  PADRSTICKRIGHT = "KeyRight" }
local STATE = { "flick-aim", "flick-key-KeyUp", "flick-key-KeyDown", "flick-key-KeyLeft", "flick-key-KeyRight" }
local ACTION_ATTRS = { "type", "item", "spell", "toy", "macro", "macrotext", "pet-guid", "mount-id" }
local THREE = { { kind = "item", id = 111 }, { kind = "spell", id = 222 }, { kind = "item", id = 333 } }
local MOUNT, PET, TOY = 7, 40, 54452

local ns, Ring

local function Stick(x, y) wow.SetStick(STICK, x, y) end
-- The center of fixed slot s (1 = up, clockwise), at length len (default 1).
local function AimAt(s, len)
  local a = (s - 1) * 2 * math.pi / 8
  Stick((len or 1) * math.sin(a), (len or 1) * math.cos(a))
end
local function Center() Stick(0, 0) end
local function Down(dir) return wow.KeyDown(KEYS[dir]) end
local function Up(dir) return wow.ReleaseKey(KEYS[dir]) end
local function Tap(name) return wow.RunClickCommand(name or "SofaboundRing1") end
local function Header() return Ring.GetHeader() end
local function Flick() return _G[FLICK] end
-- A test's own attribute write, made out of combat (insecure writes are blocked in combat).
local function Write(frame, name, value)
  local combat = wow.inCombat
  wow.inCombat = false
  frame:SetAttribute(name, value)
  wow.inCombat = combat
end

local function NewRing(id, slices)
  local ring = Ring.New({ id = id, slices = slices or {} })
  assert.is_not_nil(ring)
  assert.is_true(ring:SetSlices(slices or {}))
  return ring
end

-- The header's bindings of the four stick keys: key -> { button, mouse, priority }.
local function StickBindings()
  local found = {}
  for owner, keys in pairs(wow.overrideBindings) do
    for key, binding in pairs(keys) do
      if MOUSE[key] then
        assert.equal(Header(), owner, key)
        found[key] = { binding.button, binding.mouse, binding.priority }
      end
    end
  end
  return found
end
local ALL_FOUR = {
  PADRSTICKUP = { FLICK, "KeyUp", true }, PADRSTICKDOWN = { FLICK, "KeyDown", true },
  PADRSTICKLEFT = { FLICK, "KeyLeft", true }, PADRSTICKRIGHT = { FLICK, "KeyRight", true },
}

local function FlickState()
  local state = {}
  for _, name in ipairs(STATE) do state[name] = Header():GetAttribute(name) end
  return state
end
local function AssertReset()
  assert.same({}, StickBindings())
  assert.same({}, FlickState())
  for _, key in pairs(KEYS) do assert.is_false(wow.KeyDown(key), key) end
end

local function Used()
  local list = {}
  for i, action in ipairs(wow.secureActions) do list[i] = { action.type, action.value, action.down } end
  return list
end

local function Setup(o)
  o = o or {}
  ns = wow.LoadAddon(o.load)
  Ring = ns.Ring
  Ring.RefreshStickIndex()
  assert.is_true(Ring.SetFlickEnabled(o.flick ~= false))
end

describe("flick button (spec 026 T2)", function()
  before_each(function() Setup() end)
  after_each(function()
    assert.same({}, wow.blocked)
    assert.same({}, wow.errors)
  end)

  describe("the button", function()
    it("is made once with the header: secure, both edges, useOnKeyDown false, hidden and mouse-free", function()
      assert.is_nil(Flick())
      local ring = NewRing("1", THREE)
      local flick = Flick()
      assert.is_not_nil(flick)
      assert.equal("Button", flick.frameType)
      assert.is_true(flick.protected)
      assert.same({ "AnyDown", "AnyUp" }, flick.registeredClicks)
      assert.is_false(flick:GetAttribute("useOnKeyDown"))
      assert.same({ ring.button:GetSize() }, { flick:GetSize() })
      assert.equal(ring.button:GetAlpha(), flick:GetAlpha())
      assert.equal(ring.button:IsMouseEnabled(), flick:IsMouseEnabled())
      assert.equal(flick, Header().attributes["frameref-ring-flick"])
      local wraps = 0
      for _, wrap in ipairs(wow.wraps) do
        if wrap.frame == flick then
          wraps = wraps + 1
          assert.same({ "OnClick", Header(), Ring.FLICK_SNIPPET }, { wrap.script, wrap.header, wrap.pre })
          assert.is_nil(wrap.post)
        end
      end
      assert.equal(1, wraps)
      assert.is_function(flick.scripts.PostClick)
      assert.is_nil(flick.scripts.OnGamePadStick)
      assert.is_false(flick:IsGamePadStickEnabled())
      NewRing("2", THREE)
      assert.equal(flick, Flick())
      assert.equal(1, select(2, (function()
        local n = 0
        for _, wrap in ipairs(wow.wraps) do if wrap.frame == flick then n = n + 1 end end
        return nil, n
      end)()))
    end)

    it("a frame already named SofaboundRing_Flick: nothing made or wrapped, rings work, no stick key bound", function()
      local taken = CreateFrame("Button", FLICK, UIParent)
      local ring = NewRing("1", THREE)
      assert.equal(taken, Flick())
      assert.is_nil(Header().attributes["frameref-ring-flick"])
      assert.is_nil(taken.scripts.PostClick)
      for _, wrap in ipairs(wow.wraps) do assert.are_not.equal(taken, wrap.frame) end
      Tap()
      assert.is_true(ring:IsOpen())
      assert.same({}, StickBindings())
      assert.equal("SofaboundRing1_Close", wow.overrideBindings[Header()].PAD2.button)
      AimAt(2)
      Tap()
      assert.same({ { "spell", 222, false } }, Used())
    end)
  end)

  describe("binding the directions (AC5)", function()
    for _, style in ipairs({ "ring", "flyout" }) do
      for _, watched in ipairs({ false, true }) do
        for _, combat in ipairs({ false, true }) do
          it(("opening binds the four keys, %s style, bars-watched %s, combat %s"):format(style, tostring(watched),
            tostring(combat)), function()
            local ring = NewRing("1", THREE)
            assert.is_true(ns.RingDisplay.SetStyle(ring, style))
            if watched then Header():SetAttribute("bars-watched", true) end
            -- Left over from somewhere: the opening resets it.
            for _, name in ipairs(STATE) do Header():SetAttribute(name, name == "flick-aim" and 3 or true) end
            wow.inCombat = combat
            Tap()
            assert.is_true(ring:IsOpen())
            assert.same(ALL_FOUR, StickBindings())
            local pad2 = wow.overrideBindings[Header()].PAD2
            if watched then assert.is_nil(pad2) else assert.equal("SofaboundRing1_Close", pad2.button) end
            assert.same({}, FlickState())
            assert.is_nil(Ring.GetFlickAim())
            assert.same({}, wow.secureActions)
          end)
        end
      end
    end

    it("without flick-enabled none of the four is bound; B is as before", function()
      Setup({ flick = false })
      local ring = NewRing("1", THREE)
      assert.is_false(Header():GetAttribute("flick-enabled"))
      Tap()
      assert.is_true(ring:IsOpen())
      assert.same({}, StickBindings())
      assert.equal("SofaboundRing1_Close", wow.overrideBindings[Header()].PAD2.button)
      for _, key in pairs(KEYS) do assert.is_false(wow.KeyDown(key)) end
    end)

    it("turning it off with a ring open keeps the bindings until it closes; the next opening binds nothing", function()
      local ring = NewRing("1", THREE)
      Tap()
      assert.is_true(Ring.SetFlickEnabled(false))
      assert.same(ALL_FOUR, StickBindings())
      AimAt(2)
      assert.is_true(Down("UP"))
      Center()
      assert.is_true(Up("UP"))
      assert.same({ { "spell", 222, false } }, Used())
      assert.is_false(ring:IsOpen())
      Tap()
      assert.is_true(ring:IsOpen())
      assert.same({}, StickBindings())
      assert.is_true(Ring.SetFlickEnabled(true))
      assert.same({}, StickBindings()) -- the open ring keeps what it had
      Center()
      Tap()
      Tap()
      assert.same(ALL_FOUR, StickBindings())
    end)

    it("in combat SetFlickEnabled changes nothing", function()
      NewRing("1", THREE)
      wow.inCombat = true
      assert.is_false(Ring.SetFlickEnabled(false))
      assert.is_true(Header():GetAttribute("flick-enabled"))
      Tap()
      assert.same(ALL_FOUR, StickBindings())
    end)
  end)

  describe("every close path unbinds the stick and resets the flick state (AC6)", function()
    local a, c, all
    before_each(function()
      a = NewRing("A", THREE)
      c = NewRing("C", { { kind = "spell", id = 301 } })
      all = { a, c }
    end)

    local paths = {
      { "use by flick", function() AimAt(1); Down("UP"); Center(); Up("UP") end, true },
      { "use by second tap", function() AimAt(2); Tap("SofaboundRingA") end, true },
      { "B", function() assert.is_true(wow.PressKey("PAD2")) end, true },
      { "close button", function() wow.RunClickCommand("SofaboundRingA_Close LeftButton true") end, true },
      { "centered tap", function() Center(); Tap("SofaboundRingA") end, true },
      { "state driver", function() wow.SetMacroConditions({ dead = true }) end, true },
      { "CloseAll", function() assert.is_true(Ring.CloseAll()) end },
      { "SetSlices", function() assert.is_true(a:SetSlices(THREE)) end },
      { "Close", function() assert.is_true(a:Close()) end },
      { "Retire", function() assert.is_true(a:Retire()) end },
      { "opening another ring", function() Center(); Tap("SofaboundRingC") end, true },
    }
    for _, path in ipairs(paths) do
      for _, combat in ipairs(path[3] and { false, true } or { false }) do
        it(path[1] .. ", combat = " .. tostring(combat), function()
          Tap("SofaboundRingA")
          wow.inCombat = combat
          AimAt(3)
          assert.is_true(Down("RIGHT")) -- a direction held: marked, aimed
          assert.equal(3, Ring.GetFlickAim())
          path[2]()
          assert.is_false(a:IsOpen())
          if path[1] == "opening another ring" then
            assert.equal(c.index, Header():GetAttribute("opener-index"))
            assert.is_true(c:IsOpen())
            assert.same(ALL_FOUR, StickBindings())
            assert.same({}, FlickState())
            assert.is_true(Up("RIGHT")) -- its release reaches the new session: centered, no aim, nothing used
            assert.is_true(c:IsOpen())
            assert.same({}, wow.secureActions)
            return
          end
          assert.is_nil(Header():GetAttribute("opener-index"))
          for _, ring in ipairs(all) do assert.is_false(ring:IsOpen()) end
          AssertReset()
          assert.is_nil(Ring.GetFlickAim())
        end)
      end
    end

    it("opening another ring: the held key's release, centered, uses nothing there", function()
      Tap("SofaboundRingA")
      AimAt(3)
      Down("RIGHT")
      Center()
      Tap("SofaboundRingC")
      assert.is_true(Up("RIGHT"))
      assert.is_true(c:IsOpen())
      assert.same({}, wow.secureActions)
    end)
  end)

  describe("the flick snippet's rules (AC7)", function()
    for _, combat in ipairs({ false, true }) do
      describe("combat = " .. tostring(combat), function()
        local ring
        before_each(function()
          ring = NewRing("1", {
            { kind = "spell", id = 201 }, { kind = "spell", id = 202 }, { kind = "spell", id = 203 },
            { kind = "spell", id = 204 }, { kind = "spell", id = 205 }, { kind = "spell", id = 206 },
            { kind = "spell", id = 207 }, { kind = "spell", id = 208 },
          })
          wow.inCombat = combat
          Tap()
        end)

        it("a reading past the dead zone stores its slot; one inside the dead zone keeps the last", function()
          AimAt(2)
          Down("UP")
          assert.equal(2, Header():GetAttribute("flick-aim"))
          Stick(0.3, 0.3) -- inside the dead zone
          Down("RIGHT")
          assert.equal(2, Header():GetAttribute("flick-aim"))
          assert.is_true(Header():GetAttribute("flick-key-KeyUp"))
          assert.is_true(Header():GetAttribute("flick-key-KeyRight"))
          AimAt(7)
          Up("UP") -- still pushed: cancelled, but the reading counts
          assert.equal(7, Header():GetAttribute("flick-aim"))
          assert.same({}, wow.secureActions)
          assert.is_true(ring:IsOpen())
        end)

        it("a DOWN of an unmarked key marks it and uses nothing, even centered with an aim remembered", function()
          AimAt(1)
          Down("UP")
          Stick(0, 0.9)
          Up("UP") -- outside the center box: cancelled, unmarked, the aim stays
          assert.same({ ["flick-aim"] = 1 }, FlickState())
          Center()
          assert.is_true(Down("LEFT")) -- a push whose reading lagged into the center: its key's slot (F1)
          assert.same({ ["flick-aim"] = 7, ["flick-key-KeyLeft"] = true }, FlickState())
          assert.same({}, wow.secureActions)
          assert.is_true(ring:IsOpen())
        end)

        it("an UP unmarks its key", function()
          AimAt(1)
          Down("UP")
          Down("LEFT")
          Stick(0, 0.9)
          Up("LEFT")
          assert.is_nil(Header():GetAttribute("flick-key-KeyLeft"))
          assert.is_true(Header():GetAttribute("flick-key-KeyUp"))
        end)

        it("an UP or a repeated DOWN with either axis beyond 0.5 cancels: up, up-right, right", function()
          AimAt(1)
          Down("UP")
          AimAt(2)
          Down("RIGHT")
          AimAt(3)
          Up("UP") -- x = 1: still pushed
          assert.same({}, wow.secureActions)
          Stick(0.51, -0.1)
          Down("RIGHT") -- a repeated DOWN, x just beyond the box
          Stick(0.1, 0.51)
          Down("RIGHT") -- y just beyond it (and pointing up)
          assert.same({}, wow.secureActions)
          assert.is_true(ring:IsOpen())
          assert.equal(1, Header():GetAttribute("flick-aim"))
          Stick(0.5, 0) -- the edge of the box counts as inside (and is past the dead zone: slot 3)
          Up("RIGHT")
          assert.same({ { "spell", 203, false } }, Used())
          assert.is_false(ring:IsOpen())
        end)

        it("a click with another button name, or with no session's ring, cancels and clears", function()
          AimAt(2)
          Down("UP")
          Center()
          local flick = Flick()
          Write(flick, "type", "spell")
          Write(flick, "spell", 999)
          if not combat then
            flick:Click("LeftButton", false)
            assert.is_nil(flick:GetAttribute("type"))
            assert.is_nil(flick:GetAttribute("spell"))
            assert.is_true(ring:IsOpen())
          end
          Write(Header(), "opener-index", 99) -- no such ring
          Up("UP")
          assert.same({}, wow.secureActions)
          assert.is_nil(flick:GetAttribute("type"))
        end)
      end)
    end
  end)

  describe("a weak reading at a push (AC7, F1)", function()
    local EIGHT = {
      { kind = "spell", id = 201 }, { kind = "spell", id = 202 }, { kind = "spell", id = 203 },
      { kind = "spell", id = 204 }, { kind = "spell", id = 205 }, { kind = "spell", id = 206 },
      { kind = "spell", id = 207 }, { kind = "spell", id = 208 },
    }
    local KEY_SLOT = { UP = 1, RIGHT = 3, DOWN = 5, LEFT = 7 }

    it("the push floor is 0.15", function()
      Setup()
      assert.equal(0.15, Ring.FLICK_PUSH_DEAD)
    end)

    for _, combat in ipairs({ false, true }) do
      describe("combat = " .. tostring(combat), function()
        local ring
        before_each(function()
          ring = NewRing("1", EIGHT)
          wow.inCombat = combat
          Tap()
        end)

        -- The in-game failure (probe Part 3): KeyLeft's DOWN read -0.30, 0 and the UP the center.
        for _, reading in ipairs({ { -0.30, 0 }, { -0.26, 0 } }) do
          it(("push left reading %.2f, %.2f then a centered release uses slot 7 and closes"):format(reading[1],
            reading[2]), function()
            Stick(reading[1], reading[2])
            assert.is_true(Down("LEFT"))
            assert.same({ ["flick-aim"] = 7, ["flick-key-KeyLeft"] = true }, FlickState())
            assert.same({}, wow.secureActions)
            Center()
            assert.is_true(Up("LEFT"))
            assert.same({ { "spell", 207, false } }, Used())
            assert.is_false(ring:IsOpen())
            AssertReset()
          end)
        end

        it("a push reading from 0.15 stores the slot it points at, not the key's", function()
          Stick(0.2, 0.2) -- a lagging diagonal on KeyUp: up-right
          Down("UP")
          assert.equal(2, Header():GetAttribute("flick-aim"))
          Stick(0, -0.16) -- just past the floor, pointing down, on KeyLeft
          Down("LEFT")
          assert.equal(5, Header():GetAttribute("flick-aim"))
          assert.same({}, wow.secureActions)
          assert.is_true(ring:IsOpen())
        end)

        for dir, slot in pairs(KEY_SLOT) do
          it(("a push under 0.15 with no other key marked stores %s's own slot %d; the release uses it"):format(dir,
            slot), function()
            assert.is_nil(Header():GetAttribute("flick-aim"))
            Stick(0.10, 0.05)
            assert.is_true(Down(dir))
            assert.equal(slot, Header():GetAttribute("flick-aim"))
            Center()
            assert.is_true(Up(dir))
            assert.same({ { "spell", 200 + slot, false } }, Used())
            assert.is_false(ring:IsOpen())
          end)
        end

        it("a push just under 0.15 uses the key's slot, not the reading's", function()
          Stick(0, -0.14)
          Down("LEFT")
          assert.equal(7, Header():GetAttribute("flick-aim"))
        end)

        it("a push under 0.15 while another key is marked keeps the previous aim", function()
          AimAt(2)
          Down("UP")
          Stick(0.10, 0.05)
          Down("RIGHT") -- a diagonal's second key
          assert.equal(2, Header():GetAttribute("flick-aim"))
          assert.is_true(Header():GetAttribute("flick-key-KeyRight"))
          Center()
          Up("RIGHT")
          assert.same({ { "spell", 202, false } }, Used())
        end)

        it("a push under 0.15 with another key marked and no aim stores none", function()
          Write(Header(), "flick-key-KeyDown", true) -- e.g. a push seen before the aim was cleared
          Stick(0.10, 0.05)
          Down("UP")
          assert.is_nil(Header():GetAttribute("flick-aim"))
          Center()
          Up("UP")
          assert.same({}, wow.secureActions)
          assert.is_true(ring:IsOpen())
        end)

        it("an UP reading 0.3 keeps the previous aim (the 0.5 rule)", function()
          AimAt(2)
          Down("UP")
          Stick(0.3, 0) -- inside the center box, pointing at slot 3
          Up("UP")
          assert.same({ { "spell", 202, false } }, Used())
        end)

        it("an UP reading under 0.15 keeps the previous aim (no key slot)", function()
          AimAt(2)
          Down("LEFT")
          Stick(-0.1, 0)
          Up("LEFT")
          assert.same({ { "spell", 202, false } }, Used())
        end)

        it("a DOWN of a marked key reading 0.3 keeps the previous aim (the 0.5 rule)", function()
          AimAt(2)
          Down("UP")
          Stick(-0.3, 0) -- a mislabeled release pointing at slot 7
          assert.is_true(Down("UP"))
          assert.same({ { "spell", 202, true } }, Used())
          assert.is_false(ring:IsOpen())
        end)
      end)
    end
  end)

  describe("using the aimed entry (AC8)", function()
    before_each(function()
      wow.mounts[MOUNT] = { name = "Swift Palomino", spellID = 23227, icon = 3001, isUsable = true,
        isCollected = true }
      wow.petSpecies[PET] = { name = "Bombay Cat", icon = 3002 }
      wow.pets = { { guid = "BattlePet-0-B", speciesID = PET } }
      wow.toys[TOY] = { name = "Toy Train Set", icon = 3003, owned = true }
    end)

    for _, combat in ipairs({ false, true }) do
      describe("combat = " .. tostring(combat), function()
        it("a straight flick uses the aimed item, spell or toy once on the release and closes", function()
          local ring = NewRing("1", { { kind = "item", id = 111 }, { kind = "spell", id = 222 },
            { kind = "toy", id = TOY } })
          wow.inCombat = combat
          for slot, expected in ipairs({ { "item", "item:111", false }, { "spell", 222, false },
            { "toy", TOY, false } }) do
            wow.secureActions = {}
            Tap()
            AimAt(slot)
            assert.is_true(Down(({ "UP", "RIGHT", "RIGHT" })[slot]))
            assert.same({}, wow.secureActions)
            Center() -- a straight flick's release already reads 0, 0
            assert.is_true(Up(({ "UP", "RIGHT", "RIGHT" })[slot]))
            assert.same({ expected }, Used())
            assert.equal(combat, wow.secureActions[1].inCombat)
            assert.equal(MOUSE[KEYS[({ "UP", "RIGHT", "RIGHT" })[slot]]], wow.secureActions[1].button)
            assert.is_false(Flick():GetAttribute("useOnKeyDown"))
            assert.is_false(ring:IsOpen())
            AssertReset()
          end
        end)

        it("a diagonal flick uses one entry once: two DOWNs, one UP lost, the other centered", function()
          local ring = NewRing("1", THREE)
          wow.inCombat = combat
          Tap()
          AimAt(2)
          Down("UP")
          Down("RIGHT")
          Stick(0.41, 0.83)
          Up("RIGHT") -- still pushed: nothing
          assert.same({}, wow.secureActions)
          Center()
          Up("UP")
          assert.same({ { "spell", 222, false } }, Used())
          assert.is_false(ring:IsOpen())
          AssertReset()
        end)

        it("a diagonal flick whose first UP is lost uses one entry once", function()
          NewRing("1", THREE)
          wow.inCombat = combat
          Tap()
          AimAt(2)
          Down("UP")
          Down("RIGHT")
          Center()
          Up("UP") -- the release; KeyRight's UP never comes
          assert.is_false(Up("RIGHT"))
          assert.same({ { "spell", 222, false } }, Used())
        end)

        it("a mislabeled release (a DOWN of a marked key, centered) uses the entry on the down edge", function()
          local ring = NewRing("1", THREE)
          wow.inCombat = combat
          Tap()
          AimAt(2)
          Down("UP")
          Down("RIGHT")
          Stick(0.21, 0.41)
          assert.is_true(Down("UP"))
          assert.same({ { "spell", 222, true } }, Used())
          assert.is_true(Flick():GetAttribute("useOnKeyDown"))
          assert.is_false(ring:IsOpen())
          assert.is_false(Up("UP"))
          AssertReset()
          -- The next straight flick acts on the up edge again.
          Tap()
          AimAt(1)
          Down("UP")
          Center()
          Up("UP")
          assert.same({ { "spell", 222, true }, { "item", "item:111", false } }, Used())
          assert.is_false(Flick():GetAttribute("useOnKeyDown"))
        end)

        it("no aim: nothing used and the ring stays open", function()
          -- Every push stores an aim (F1), so no aim means releases whose push was never seen.
          local ring = NewRing("1", THREE)
          wow.inCombat = combat
          Tap()
          Stick(0.3, 0)
          Flick():Click("KeyRight", false)
          Center()
          Flick():Click("KeyRight", false)
          wow.gamepadState = nil -- no controller reads as the center
          Flick():Click("KeyUp", false)
          assert.same({}, wow.secureActions)
          assert.same({}, FlickState())
          assert.is_true(ring:IsOpen())
          assert.same(ALL_FOUR, StickBindings())
        end)

        it("an empty slot: nothing used, the ring stays open, the aim cleared; a flick at a filled one works",
          function()
          local ring = NewRing("1", THREE)
          wow.inCombat = combat
          Tap()
          AimAt(5)
          Down("DOWN")
          Center()
          Up("DOWN")
          assert.same({}, wow.secureActions)
          assert.is_true(ring:IsOpen())
          assert.same({}, FlickState())
          assert.is_nil(Flick():GetAttribute("type"))
          AimAt(3)
          Down("RIGHT")
          Center()
          Up("RIGHT")
          assert.same({ { "item", "item:333", false } }, Used())
          assert.is_false(ring:IsOpen())
        end)

        it("pet and mount slices set pet-guid or mount-id and clear type", function()
          NewRing("1", { { kind = "pet", id = PET }, { kind = "mount", id = MOUNT } })
          wow.inCombat = combat
          local flick = Flick()
          Tap()
          AimAt(1)
          Down("UP")
          Center()
          Write(flick, "type", "spell") -- cleared by the release's own event
          Up("UP")
          assert.is_nil(flick:GetAttribute("type"))
          assert.equal("BattlePet-0-B", flick:GetAttribute("pet-guid"))
          assert.is_nil(flick:GetAttribute("mount-id"))
          Tap()
          AimAt(2)
          Down("RIGHT")
          Center()
          Up("RIGHT")
          assert.is_nil(flick:GetAttribute("type"))
          assert.is_nil(flick:GetAttribute("pet-guid"))
          assert.equal(MOUNT, flick:GetAttribute("mount-id"))
          assert.same({}, wow.secureActions)
        end)

        it("a previous use's attributes never leak into a cancelled click", function()
          NewRing("1", { { kind = "spell", id = 222 }, { kind = "pet", id = PET } })
          wow.inCombat = combat
          local flick = Flick()
          Tap()
          AimAt(1)
          Down("UP")
          Center()
          Up("UP")
          assert.equal("spell", flick:GetAttribute("type"))
          Tap()
          for _, name in ipairs(ACTION_ATTRS) do Write(flick, name, name == "type" and "spell" or 5) end
          AimAt(1)
          Down("UP") -- a push: cancelled
          for _, name in ipairs(ACTION_ATTRS) do assert.is_nil(flick:GetAttribute(name), name) end
          assert.same({ { "spell", 222, false } }, Used())
          assert.same(combat and {} or { }, wow.petSummons)
        end)

        it("a flick with no ring open is never reached", function()
          NewRing("1", THREE)
          wow.inCombat = combat
          for _, key in pairs(KEYS) do
            assert.is_false(wow.KeyDown(key))
            assert.is_false(wow.ReleaseKey(key))
          end
          assert.same({}, FlickState())
        end)
      end)
    end
  end)

  describe("the flick button's PostClick (AC9)", function()
    local editorOpens
    before_each(function()
      wow.mounts[MOUNT] = { name = "Swift Palomino", spellID = 23227, icon = 3001, isUsable = true,
        isCollected = true }
      wow.petSpecies[PET] = { name = "Bombay Cat", icon = 3002 }
      wow.pets = { { guid = "BattlePet-0-B", speciesID = PET } }
      editorOpens = 0
      ns.RingEditor = { Open = function() editorOpens = editorOpens + 1 end }
    end)

    -- Wraps the PostClick to check it writes no attribute on the flick button or the header.
    local function WatchPostClick()
      local flick = Flick()
      local post = flick.scripts.PostClick
      local calls = 0
      flick.scripts.PostClick = function(...)
        local mine, header = {}, {}
        for k, v in pairs(flick.attributes) do mine[k] = v end
        for k, v in pairs(Header().attributes) do header[k] = v end
        post(...)
        calls = calls + 1
        assert.same(mine, flick.attributes)
        assert.same(header, Header().attributes)
      end
      return function() return calls end
    end

    local function FlickAt(slot, mislabeled)
      Tap()
      AimAt(slot)
      Down(slot == 1 and "UP" or "RIGHT")
      Center()
      if mislabeled then Down(slot == 1 and "UP" or "RIGHT") else Up(slot == 1 and "UP" or "RIGHT") end
    end

    for _, mislabeled in ipairs({ false, true }) do
      local edge = mislabeled and "a down use" or "an up use"
      it("summons a picked pet and mount out of combat on " .. edge, function()
        NewRing("1", { { kind = "pet", id = PET }, { kind = "mount", id = MOUNT } })
        local calls = WatchPostClick()
        FlickAt(1, mislabeled)
        assert.same({ { guid = "BattlePet-0-B", inCombat = false, secure = false } }, wow.petSummons)
        FlickAt(2, mislabeled)
        assert.same({ { mountID = MOUNT, inCombat = false, secure = false } }, wow.mountSummons)
        assert.same({}, wow.dismounts)
        assert.equal(4, calls()) -- each push and each release
        assert.equal(0, editorOpens)
        assert.same({}, wow.chat)
      end)

      it("in combat dismounts only from the active picked mount, on " .. edge, function()
        wow.mounts[8] = { name = "Other", spellID = 5, icon = 1, isCollected = true, isUsable = true }
        NewRing("1", { { kind = "mount", id = MOUNT }, { kind = "mount", id = 8 }, { kind = "pet", id = PET } })
        WatchPostClick()
        wow.inCombat = true
        wow.mounts[MOUNT].isActive = true
        FlickAt(2, mislabeled) -- another mount
        FlickAt(3, mislabeled) -- a pet: no summon in combat
        assert.same({}, wow.dismounts)
        FlickAt(1, mislabeled)
        assert.same({ { inCombat = true, secure = false } }, wow.dismounts)
        assert.same({}, wow.mountSummons)
        assert.same({}, wow.petSummons)
        assert.equal(0, editorOpens)
        assert.same({}, wow.chat)
      end)
    end

    it("does nothing after a cancelled click, in or out of combat", function()
      NewRing("1", { { kind = "pet", id = PET }, { kind = "mount", id = MOUNT } })
      local calls = WatchPostClick()
      for _, combat in ipairs({ false, true }) do
        wow.inCombat = combat
        wow.mounts[MOUNT].isActive = combat
        Tap()
        Write(Flick(), "pet-guid", "BattlePet-0-B") -- stale: the next event clears it first
        Write(Flick(), "mount-id", MOUNT)
        AimAt(1)
        Down("UP") -- a push
        AimAt(2)
        Up("UP") -- still pushed
        Center()
        assert.is_true(wow.PressKey("PAD2"))
      end
      assert.equal(4, calls())
      assert.same({}, wow.petSummons)
      assert.same({}, wow.mountSummons)
      assert.same({}, wow.dismounts)
      assert.equal(0, editorOpens)
      assert.same({}, wow.chat)
    end)

    it("an empty ring's flick never opens the editor or prints", function()
      local ring = NewRing("1", THREE)
      Tap()
      assert.is_true(ring:SetSlices({}))
      Flick():Click("KeyUp", true)
      Flick():Click("KeyUp", false)
      assert.equal(0, editorOpens)
      assert.same({}, wow.chat)
    end)
  end)

  describe("the second tap still works (section 6)", function()
    for _, combat in ipairs({ false, true }) do
      it("with a direction held, a tap uses the live stick's slot and closes; the release reaches nothing, combat = "
        .. tostring(combat), function()
        local ring = NewRing("1", THREE)
        wow.inCombat = combat
        Tap()
        AimAt(1)
        Down("UP")
        AimAt(2)
        Tap()
        assert.same({ { "spell", 222, false } }, Used())
        assert.is_false(ring:IsOpen())
        AssertReset()
        assert.is_false(Up("UP"))
        -- Even if the client sent that release to the flick button, nothing is aimed any more.
        Center()
        Flick():Click("KeyUp", false)
        assert.same({ { "spell", 222, false } }, Used())
      end)
    end
  end)

  describe("Ring.GetFlickAim", function()
    it("is the aim only while a key is marked, nil otherwise and for bad values", function()
      assert.is_nil(Ring.GetFlickAim()) -- no header
      local ring = NewRing("1", THREE)
      assert.is_nil(Ring.GetFlickAim())
      Tap()
      assert.is_nil(Ring.GetFlickAim())
      AimAt(3)
      Down("RIGHT")
      assert.equal(3, Ring.GetFlickAim())
      wow.inCombat = true
      assert.equal(3, Ring.GetFlickAim())
      wow.inCombat = false
      local header = Ring.GetHeader()
      for _, bad in ipairs({ 0, 9, 2.5, -1, "3", true, 0 / 0, math.huge }) do
        header:SetAttribute("flick-aim", bad)
        assert.is_nil(Ring.GetFlickAim(), tostring(bad))
      end
      for _, good in ipairs({ 1, 8 }) do
        header:SetAttribute("flick-aim", good)
        assert.equal(good, Ring.GetFlickAim())
      end
      for _, name in ipairs({ "KeyUp", "KeyDown", "KeyLeft" }) do
        header:SetAttribute("flick-key-KeyRight", nil)
        header:SetAttribute("flick-key-" .. name, true)
        assert.equal(8, Ring.GetFlickAim(), name)
        header:SetAttribute("flick-key-" .. name, nil)
      end
      AimAt(3)
      Down("RIGHT")
      Stick(0, 0.9)
      Up("RIGHT")
      assert.is_nil(Ring.GetFlickAim()) -- nothing marked
      Down("UP")
      assert.equal(1, Ring.GetFlickAim())
      assert.is_true(ring:Close())
      assert.is_nil(Ring.GetFlickAim())
    end)
  end)

  describe("not a close button (section 7)", function()
    it("RingPress.KEYS is unchanged: 16 keys, no stick direction", function()
      assert.same({ "PAD1", "PAD2", "PAD3", "PAD4", "PADDUP", "PADDDOWN", "PADDLEFT", "PADDRIGHT",
        "PADLSHOULDER", "PADRSHOULDER", "PADLTRIGGER", "PADRTRIGGER", "PADLSTICK", "PADRSTICK",
        "PADFORWARD", "PADBACK" }, ns.RingPress.KEYS)
      for _, key in ipairs(ns.RingPress.KEYS) do assert.is_nil(key:find("PADRSTICK%u")) end
    end)
  end)

  describe("names and snippet text (AC11)", function()
    it("SofaboundRing_Flick is the only new global, made with the first ring", function()
      local function Globals()
        local set = {}
        for key in pairs(_G) do set[key] = true end
        return set
      end
      local function Added(before)
        local added = {}
        for key in pairs(_G) do if not before[key] then added[#added + 1] = key end end
        table.sort(added)
        return added
      end
      local before = Globals()
      NewRing("1", THREE)
      assert.same({ "SofaboundRing1", "SofaboundRing1_Close", FLICK }, Added(before))
      before = Globals()
      NewRing("2", THREE)
      assert.same({ "SofaboundRing2", "SofaboundRing2_Close" }, Added(before))
    end)

    it("a ring with the ID Flick is still made, and it and the flick button both work", function()
      local ring = NewRing("Flick", THREE)
      assert.equal(_G.SofaboundRingFlick, ring.button)
      assert.equal(_G.SofaboundRingFlick_Close, ring.closeButton)
      assert.are_not.equal(ring.button, Flick())
      Tap("SofaboundRingFlick")
      assert.is_true(ring:IsOpen())
      AimAt(2)
      Down("UP")
      Center()
      Up("UP")
      assert.same({ { "spell", 222, false } }, Used())
      Tap("SofaboundRingFlick")
      AimAt(3)
      Tap("SofaboundRingFlick")
      assert.same({ { "spell", 222, false }, { "item", "item:333", false } }, Used())
    end)

    it("every snippet follows the text rules, and the flick snippet reuses the shared pieces", function()
      local count = 0
      for key, text in pairs(Ring) do
        if type(key) == "string" and key:find("_SNIPPET$") then
          count = count + 1
          assert.is_nil(text:find("function", 1, true), key)
          assert.is_nil(text:find("[{}]"), key)
        end
      end
      assert.equal(9, count)
      local text = Ring.FLICK_SNIPPET
      local fragment = ns.RingMath.SnippetFragment()
      assert.is_truthy(text:find(fragment, 1, true))
      -- Twice: the dead zone, then at a push the F1 floor (rule 4.2); the second tap keeps one copy.
      assert.equal(2, select(2, text:gsub(fragment:gsub("%p", "%%%0"), "")))
      assert.equal(1, select(2, Ring.PRE_CLICK_SNIPPET:gsub(fragment:gsub("%p", "%%%0"), "")))
      assert.is_truthy(text:find("\n  dead = " .. tostring(Ring.FLICK_PUSH_DEAD) .. "\n" .. fragment, 1, true))
      assert.is_truthy(text:find("\nlocal dead = " .. tostring(ns.RingMath.DEAD_ZONE) .. "\n", 1, true))
      assert.is_truthy(text:find("\nlocal box = " .. tostring(Ring.FLICK_CENTER) .. "\n", 1, true))
      assert.equal(0.5, Ring.FLICK_CENTER)
      -- The action and stick text is the second tap's, character for character.
      local pre = Ring.PRE_CLICK_SNIPPET
      local stickAt = pre:find("local x, y = 0, 0\n", 1, true)
      local stickEnd = select(2, pre:find("  y = tonumber(stick.y) or 0\nend\n", 1, true))
      assert.is_truthy(text:find(pre:sub(stickAt, stickEnd), 1, true))
      local actionAt = pre:find('self:SetAttribute("item", nil)\n', 1, true)
      local actionEnd = select(2, pre:find('else\n  self:SetAttribute("type", nil)\nend\n', 1, true))
      local action = pre:sub(actionAt, actionEnd)
      local clear = action:sub(1, select(2, action:find('self:SetAttribute("mount-id", nil)\n', 1, true)))
      local set = action:sub(#clear + 1)
      assert.equal(1, select(2, text:gsub(clear:gsub("%p", "%%%0"), "")))
      assert.equal(1, select(2, text:gsub(set:gsub("%p", "%%%0"), "")))
      assert.is_truthy(text:find('^self:SetAttribute%("type", nil%)\n' .. clear:gsub("%p", "%%%0")))
    end)
  end)
end)

-- The close paths that need the whole addon: a watched action bar press (spec 023) and spec 025's
-- button presses (Rings.lua's check, out of combat).
describe("flick close paths through Rings.lua (spec 026 T2, AC6)", function()
  after_each(function()
    assert.same({}, wow.blocked)
    assert.same({}, wow.errors)
  end)

  local function Load(o)
    o = o or {}
    ns = wow.LoadAddon({
      savedVariables = { SofaboundCharDB = { rings = { list = { { id = "1", slices = THREE } } } } },
      beforeLoad = function() if o.bars then wow.MakeGamepadActionBar() end end,
    })
    Ring = ns.Ring
    if o.bars then wow.AddGamepadClicks() end
    wow.FireEvent("ADDON_LOADED", "Sofabound")
    wow.FireEvent("VARIABLES_LOADED")
    wow.FireEvent("PLAYER_ENTERING_WORLD", true, false)
    wow.AdvanceTime(0)
    Center()
    assert.is_true(Header():GetAttribute("flick-enabled")) -- RingFlick.lua: flick is active
    return ns.Rings.Get("1")
  end

  for _, combat in ipairs({ false, true }) do
    it("a watched action bar press, combat = " .. tostring(combat), function()
      local ring = Load({ bars = true })
      assert.is_true(Header():GetAttribute("bars-watched"))
      wow.inCombat = combat
      Tap(ring.names.button)
      assert.same(ALL_FOUR, StickBindings())
      AimAt(2)
      Down("UP")
      wow.SetGamepadActiveBar("Right")
      wow.SetGamepadKey("PAD1", true)
      wow.SetGamepadKey("PAD1", false)
      assert.is_false(ring:IsOpen())
      AssertReset()
      assert.same({}, wow.secureActions)
    end)
  end

  it("a spec 025 button press (out of combat)", function()
    local ring = Load()
    Tap(ring.names.button)
    wow.RunOnUpdate(0.01)
    assert.same(ALL_FOUR, StickBindings())
    AimAt(2)
    Down("UP")
    for _, down in ipairs({ true, false, false, false }) do
      wow.SetKeyDown("PAD3", down)
      wow.RunOnUpdate(0.01)
    end
    assert.is_false(ring:IsOpen())
    AssertReset()
  end)
end)

-- The same flicks through Blizzard's own SecureHandlers.lua (the export), so the wrapped click and its
-- `button` and `down` are the real ones.
describe("flick with Blizzard's SecureHandlers.lua (spec 026 T2)", function()
  for _, combat in ipairs({ false, true }) do
    it("straight, diagonal and mislabeled flicks each use one entry once, combat = " .. tostring(combat), function()
      if not wow.HasBlizzardUI() then return pending(wow.BLIZZARD_UI_MISSING) end
      Setup({ load = { beforeLoad = function() assert(wow.UseRealSecureHandlers()) end } })
      local ring = NewRing("1", THREE)
      wow.inCombat = combat
      Tap()
      AimAt(1)
      Down("UP")
      Center()
      Up("UP")
      Tap()
      AimAt(2)
      Down("UP")
      Down("RIGHT")
      Center()
      Up("RIGHT")
      assert.is_false(Up("UP"))
      Tap()
      AimAt(3)
      Down("RIGHT")
      Down("DOWN")
      Stick(0.2, -0.1)
      Down("RIGHT")
      assert.same({ { "item", "item:111", false }, { "spell", 222, false }, { "item", "item:333", true } }, Used())
      assert.is_false(ring:IsOpen())
      AssertReset()
      assert.same({}, wow.blocked)
      assert.same({}, wow.errors)
    end)

    it("a push whose reading lags under the dead zone still aims (F1), combat = " .. tostring(combat), function()
      if not wow.HasBlizzardUI() then return pending(wow.BLIZZARD_UI_MISSING) end
      Setup({ load = { beforeLoad = function() assert(wow.UseRealSecureHandlers()) end } })
      local ring = NewRing("1", THREE)
      wow.inCombat = combat
      Tap()
      Stick(0.28, 0)
      Down("RIGHT")
      Center()
      Up("RIGHT")
      Tap()
      Center()
      Down("UP")
      Up("UP")
      assert.same({ { "item", "item:333", false }, { "item", "item:111", false } }, Used())
      assert.is_false(ring:IsOpen())
      AssertReset()
      assert.same({}, wow.blocked)
      assert.same({}, wow.errors)
    end)
  end
end)
