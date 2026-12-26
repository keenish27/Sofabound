-- The camera hold (spec 023 AC28): CameraHold.lua, CameraHold.xml and the timing in Ring.lua.
-- wow.SticksReachGame has the stick rules found in game. The stubs can't show taint.
local wow = require("tests.wow_stubs")

local STICK = 2 -- the stubs' camera stick
local TEMPLATE, PARENT = "SofaboundCameraHoldTemplate", "RadialWheelFrameTemplate"

local function Sticks() return { wow.SticksReachGame(0.8, 0.6) } end
local FREE, HELD = { true, true }, { true, false } -- movement, camera

for _, style in ipairs({ "ring", "flyout" }) do
  for _, combat in ipairs({ false, true }) do
    describe("camera hold, " .. style .. " style, " .. (combat and "in" or "out of") .. " combat", function()
      local ns, Ring, one, two, hold, frames, attributes

      local function Frame(elapsed) wow.RunOnUpdate(elapsed or 0.01) end
      local function Aim() wow.SetStick(STICK, 0.6, 0.8) end
      local function Center() wow.SetStick(STICK, 0, 0) end
      local function Tap(ring) wow.RunClickCommand((ring or one).names.button) end

      local function AssertOn()
        assert.is_true(Ring.IsCameraHeld())
        assert.is_true(hold:IsVisible())
        assert.is_true(hold:IsGamePadStickEnabled())
        assert.same(HELD, Sticks())
      end
      local function AssertOff()
        assert.is_false(Ring.IsCameraHeld())
        assert.is_false(hold:IsShown())
        assert.is_false(hold:IsGamePadStickEnabled())
        assert.same(FREE, Sticks())
      end
      -- On for the rest of the hold's limit, then off.
      local function AssertHoldsThenEnds()
        AssertOn()
        Frame(Ring.CAMERA_HOLD_MAX * 0.6)
        AssertOn()
        Frame(Ring.CAMERA_HOLD_MAX * 0.6)
        AssertOff()
      end

      before_each(function()
        local slices = { { kind = "item", id = 111 }, { kind = "spell", id = 222 } }
        ns = wow.LoadAndInit({ savedVariables = {
          SofaboundDB = { rings = { style = style } },
          SofaboundCharDB = { rings = { list = { { id = "1", slices = slices }, { id = "2", slices = slices } } } },
        } })
        Ring = ns.Ring
        one, two = ns.Rings.Get("1"), ns.Rings.Get("2")
        assert.equal(style, one.style)
        hold = Ring.GetCameraHoldFrame()
        Center()
        frames, attributes = #wow.frames, next(hold.attributes)
        if combat then
          wow.FireEvent("PLAYER_REGEN_DISABLED")
          wow.inCombat = true
        end
      end)

      after_each(function()
        assert.same({}, wow.blocked)
        assert.same({}, wow.errors)
        assert.same({}, wow.inputTransitions)
        assert.equal(0, wow.radialButtonHides)
        assert.equal(frames, #wow.frames) -- nothing was created
        assert.is_nil(attributes)
        assert.is_nil(next(hold.attributes))
        assert.is_nil(wow.overrideBindings[hold])
        assert.is_false(hold:IsGamePadButtonEnabled())
        assert.equal(hold.blizzardStickHandler, hold:GetScript("OnGamePadStick"))
        for _, frame in ipairs(wow.frames) do
          if frame ~= hold then assert.is_nil(frame.scripts.OnGamePadStick) end
        end
      end)

      it("regression: with a ring open, the left stick moves the character and the camera stays still", function()
        Tap()
        assert.is_true(one:IsOpen())
        assert.same(HELD, Sticks())
      end)

      it("is off until a ring opens, then passes movement and keeps the camera with no limit", function()
        AssertOff()
        Tap()
        AssertOn()
        for _ = 1, 5 do
          Frame(Ring.CAMERA_HOLD_MAX) -- the stick is centered, which doesn't matter while it's open
          AssertOn()
        end
      end)

      it("a centered tap turns it off at once", function()
        Tap()
        Tap()
        assert.is_false(one:IsOpen())
        AssertOff()
      end)

      it("a second tap, B and the state driver start the hold after closing", function()
        for _, close in ipairs({ Tap, function() wow.PressKey("PAD2") end,
          function() wow.SetMacroConditions({ ["@player"] = { dead = true } }) end }) do
          wow.SetMacroConditions({})
          Center()
          Tap()
          Aim()
          close()
          assert.is_false(one:IsOpen())
          AssertHoldsThenEnds()
        end
      end)

      it("the hold after closing ends as soon as the stick is centered", function()
        Tap()
        Aim()
        wow.PressKey("PAD2")
        Frame()
        AssertOn()
        Center()
        Frame()
        AssertOff()
      end)

      it("reopening during the hold keeps the camera held, also for the same ring in one frame", function()
        Tap()
        Aim()
        for _ = 1, 3 do
          wow.PressKey("PAD2")
          Frame(Ring.CAMERA_HOLD_MAX * 0.8)
          AssertOn()
          Tap()
          Frame(Ring.CAMERA_HOLD_MAX * 0.8)
          AssertOn()
        end
        wow.PressKey("PAD2")
        Tap()
        Frame(Ring.CAMERA_HOLD_MAX * 2)
        AssertOn()
        Center()
        wow.PressKey("PAD2")
        Tap()
        AssertOn()
      end)

      it("opening another ring keeps the camera held, with the stick centered or pushed", function()
        for _, stick in ipairs({ Center, Aim }) do
          stick()
          Tap(one)
          Tap(two)
          assert.is_true(two:IsOpen())
          assert.is_false(one:IsOpen())
          Frame(Ring.CAMERA_HOLD_MAX * 2)
          AssertOn()
          Center()
          Tap(two)
          AssertOff()
        end
      end)

      it("an unreadable stick doesn't stop the open ring's hold, and closing then turns it off", function()
        for _, value in ipairs({ "none", "nil", "raises" }) do
          local read = ns.RingDisplay.ReadStick
          Aim()
          if value == "none" then wow.gamepadState = nil end
          if value == "nil" then ns.RingDisplay.ReadStick = function() return nil end end
          if value == "raises" then ns.RingDisplay.ReadStick = function() error("bad stick") end end
          Tap()
          Frame()
          AssertOn()
          wow.PressKey("PAD2")
          AssertOff()
          ns.RingDisplay.ReadStick = read
          Center()
        end
      end)

      it("a stick read that starts raising during the hold ends it", function()
        Tap()
        Aim()
        wow.PressKey("PAD2")
        AssertOn()
        local read = ns.RingDisplay.ReadStick
        ns.RingDisplay.ReadStick = function() error("bad stick") end
        Frame()
        AssertOff()
        ns.RingDisplay.ReadStick = read
      end)

      it("hiding and showing the UI with a ring open keeps the camera held until it closes", function()
        Tap()
        Aim()
        UIParent:Hide()
        Frame(Ring.CAMERA_HOLD_MAX * 2)
        assert.is_true(one:IsOpen())
        AssertOn()
        UIParent:Show()
        Frame(Ring.CAMERA_HOLD_MAX * 2)
        AssertOn()
        wow.PressKey("PAD2")
        AssertHoldsThenEnds()
      end)

      it("hiding the UI during the hold after closing doesn't change when it ends", function()
        Tap()
        Aim()
        wow.PressKey("PAD2")
        UIParent:Hide()
        AssertHoldsThenEnds()
        UIParent:Show()
        AssertOff()
      end)

      it("a ring that closes while the UI is hidden (no OnHide) doesn't leave the camera held", function()
        for _, stick in ipairs({ Aim, Center }) do
          Center()
          Tap()
          UIParent:Hide()
          local hides = 0
          one.frame:HookScript("OnHide", function() hides = hides + 1 end)
          stick()
          wow.PressKey("PAD2")
          assert.is_false(one:IsOpen())
          assert.equal(0, hides)
          if stick == Aim then
            AssertHoldsThenEnds()
          else
            Frame()
            AssertOff()
          end
          UIParent:Show()
          Frame()
          AssertOff()
        end
      end)

      it("a ring opened while the UI is hidden (no OnShow) holds the camera once the UI is shown", function()
        UIParent:Hide()
        Tap()
        assert.is_true(one:IsOpen())
        AssertOff() -- documented in Ring.lua
        UIParent:Show()
        AssertOn()
        Tap()
        AssertOff()
      end)

      it("a reopened ring that closes with the UI hidden gets the full hold, even if OnShow didn't run", function()
        for _, missed in ipairs({ "OnShow and OnHide", "OnHide" }) do
          Center()
          Tap()
          Aim()
          wow.PressKey("PAD2")
          Frame(Ring.CAMERA_HOLD_MAX * 0.8)
          if missed == "OnHide" then
            Tap()
            UIParent:Hide() -- before the first OnUpdate after it opened
          else
            UIParent:Hide()
            Tap()
            Frame()
          end
          assert.is_true(one:IsOpen())
          wow.PressKey("PAD2")
          assert.is_false(one:IsOpen())
          AssertHoldsThenEnds()
          UIParent:Show()
        end
      end)

      it("an OnShow without an OnHide, or the other way round, can't leave the camera held", function()
        local show, hide = one.frame:GetScript("OnShow"), one.frame:GetScript("OnHide")
        Aim()
        show(one.frame) -- with no ring shown
        AssertHoldsThenEnds()
        hide(one.frame)
        AssertHoldsThenEnds()
        Center()
        show(one.frame)
        Frame()
        AssertOff()
        Tap()
        hide(one.frame) -- with the ring still shown
        Frame(Ring.CAMERA_HOLD_MAX * 2)
        AssertOn()
        Tap()
        AssertOff()
      end)

      it("an error while checking the rings lets the camera go", function()
        Tap()
        Aim()
        local real = one.frame.IsShown
        one.frame.IsShown = function() error("bad frame") end
        Frame()
        AssertOff()
        one.frame:GetScript("OnHide")(one.frame) -- falls back to the hold after closing
        AssertOn()
        Frame()
        AssertOff()
        one.frame.IsShown = real
      end)

      it("combat starting or ending while it's open or during the hold changes nothing", function()
        local function Toggle()
          wow.inCombat = not wow.inCombat
          wow.FireEvent(wow.inCombat and "PLAYER_REGEN_DISABLED" or "PLAYER_REGEN_ENABLED")
        end
        Tap()
        for _ = 1, 2 do
          Toggle()
          Frame()
          AssertOn()
        end
        Aim()
        wow.PressKey("PAD2")
        Toggle()
        AssertHoldsThenEnds()
      end)

      it("LB and RB neither turn it off nor show another ring (spec 025)", function()
        Tap()
        Aim()
        local drops = 0
        local realHide, realStick = hold.Hide, hold.EnableGamePadStick
        hold.Hide = function(...) drops = drops + 1 return realHide(...) end
        hold.EnableGamePadStick = function(self, on)
          if not on then drops = drops + 1 end
          return realStick(self, on)
        end
        for _, key in ipairs({ "PADRSHOULDER", "PADLSHOULDER", "PADRSHOULDER" }) do
          assert.is_false(wow.PressKey(key)) -- nothing bound to it
          AssertOn()
          Frame(Ring.CAMERA_HOLD_MAX * 2)
          AssertOn()
        end
        assert.equal(0, drops)
        assert.is_true(one:IsOpen())
        assert.is_false(two:IsOpen())
        hold.Hide, hold.EnableGamePadStick = nil, nil
        Center()
        wow.PressKey("PAD2")
        AssertOff()
      end)

      if not combat then
        it("CloseAll, an automatic close, another button, SetSlices and retiring end it like any close", function()
          local function PressA()
            Frame()
            wow.SetKeyDown("PAD1", true)
            Frame()
            wow.SetKeyDown("PAD1", false)
            Frame()
            Frame()
          end
          -- Spec 025: the ring editor check is the automatic close that replaced the window check.
          local function EditorShown()
            local real = ns.RingEditor.HoldsKeys
            ns.RingEditor.HoldsKeys = function() return true end
            Frame(0.3)
            ns.RingEditor.HoldsKeys = real
          end
          for _, close in ipairs({ function() Ring.CloseAll() end, EditorShown, PressA,
            function() one:SetSlices({ { kind = "item", id = 111 } }) end, function() one:Retire() end }) do
            Center()
            Tap()
            AssertOn()
            Aim()
            close()
            assert.is_false(one:IsOpen())
            AssertOn()
            Frame(Ring.CAMERA_HOLD_MAX)
            AssertOff()
          end
          local reused = assert(Ring.New({ id = "1" }))
          assert.equal(one, reused)
          reused:SetSlices({ { kind = "item", id = 111 } })
          Center()
          Tap()
          AssertOn()
          Tap()
          AssertOff()
        end)
      end
    end)
  end
end

describe("the camera hold frame (spec 023 AC28)", function()
  local function Load(opts) return wow.LoadAddon(opts) end

  it("is one shared, unnamed, unprotected frame with no parent or anchors, all off", function()
    local ns = Load()
    assert.is_nil(ns.Ring.GetCameraHoldFrame())
    ns.Ring.New({ id = "1" })
    local hold, count = ns.CameraHold.GetFrame(), #wow.frames
    assert.equal(hold, ns.Ring.GetCameraHoldFrame())
    assert.is_true(ns.CameraHold.Create(function() end)) -- already made
    assert.equal(hold, ns.CameraHold.GetFrame())
    assert.equal(count, #wow.frames)
    ns.Ring.New({ id = "2" })
    local made = 0
    for _, frame in ipairs(wow.frames) do
      if frame.template == TEMPLATE or frame.template == PARENT then made = made + 1 end
    end
    assert.equal(1, made)
    assert.is_nil(hold:GetName())
    assert.is_nil(hold:GetParent())
    assert.equal(0, hold:GetNumPoints())
    assert.is_nil(hold.allPoints)
    assert.is_false((hold:IsProtected()))
    for _, on in ipairs({ hold:IsShown(), hold:IsMouseEnabled(), hold:IsGamePadButtonEnabled(),
      hold:IsGamePadStickEnabled() }) do
      assert.is_false(on)
    end
    assert.is_false(hold:IsGamePadStickEnabled())
  end)

  it("draws nothing at any time, and no mouse reaches its children", function()
    local ns = Load()
    local ring = ns.Ring.New({ id = "1" })
    local hold = ns.Ring.GetCameraHoldFrame()
    ns.CameraHold.TurnOn()
    wow.SticksReachGame(1, 0)
    local parts = { hold:GetRegions() }
    assert.equal(3, #parts)
    for _, child in ipairs({ hold:GetChildren() }) do parts[#parts + 1] = child end
    assert.equal(5, #parts)
    for _, part in ipairs(parts) do assert.is_false(part:IsShown()) end
    assert.is_false(hold.CancelButton.SelectedTexture:IsVisible())
    assert.is_false(ring:IsOpen())
  end)

  it("never runs Blizzard's OnLoad, and sets no field but cooldownInfo", function()
    local ns = Load()
    ns.Ring.New({ id = "1" })
    local hold = ns.Ring.GetCameraHoldFrame()
    assert.same({}, wow.inputTransitions)
    assert.is_nil(hold.wedgeAngleOffsetInitial)
    assert.is_nil(hold.processStickInputStarted)
    assert.same({ endTimeMs = math.huge }, hold.cooldownInfo)
    assert.equal(hold.ProcessGamepadStickInput, hold:GetScript("OnGamePadStick"))
    assert.equal(hold.blizzardStickHandler, hold:GetScript("OnGamePadStick"))
    local plain = CreateFrame("Frame", nil, nil, TEMPLATE)
    local added = {}
    for key in pairs(hold) do
      if plain[key] == nil then added[key] = true end
    end
    assert.same({ cooldownInfo = true }, added)
  end)

  it("turns button input off first, and never turns it on", function()
    local calls = {}
    local ns = Load({ beforeLoad = function()
      local real = CreateFrame
      _G.CreateFrame = function(...)
        local made = real(...)
        if select(4, ...) == TEMPLATE then
          for _, name in ipairs({ "EnableGamePadButton", "EnableGamePadStick", "Show", "Hide" }) do
            local method = made[name]
            made[name] = function(self, ...)
              calls[#calls + 1] = { name, ... }
              return method(self, ...)
            end
          end
        end
        return made
      end
    end })
    ns.Ring.New({ id = "1" })
    assert.same({ "EnableGamePadButton", false }, calls[1])
    for i = 2, #calls do assert.is_true(calls[i][1] ~= "Show" and not calls[i][2]) end
    ns.CameraHold.TurnOn()
    ns.CameraHold.TurnOff()
    local buttons = 0
    for _, call in ipairs(calls) do
      if call[1] == "EnableGamePadButton" then buttons = buttons + 1 end
    end
    assert.equal(1, buttons)
  end)

  it("is hidden at setup even if the client makes it shown", function()
    local ns = Load({ beforeLoad = function()
      local real = CreateFrame
      _G.CreateFrame = function(...)
        local made = real(...)
        if select(4, ...) == TEMPLATE then made:Show() end
        return made
      end
    end })
    ns.Ring.New({ id = "1" })
    assert.is_false(ns.CameraHold.GetFrame():IsShown())
  end)

  it("isn't made in combat, and a later try out of combat works", function()
    local ns = Load()
    wow.inCombat = true
    local count = #wow.frames
    assert.is_nil(ns.Ring.New({ id = "1" }))
    assert.is_false(ns.CameraHold.Create(function() end))
    assert.is_false(ns.CameraHold.TurnOn())
    ns.CameraHold.TurnOff()
    assert.is_false(ns.CameraHold.IsOn())
    assert.equal(count, #wow.frames)
    wow.inCombat = false
    assert.is_true(ns.CameraHold.Create(function() end))
  end)

  it("a login in combat makes the rings and the frame after combat, with nothing blocked", function()
    local ns = wow.LoadAndInit({
      savedVariables = { SofaboundCharDB = { rings = { list = {
        { id = "1", slices = { { kind = "item", id = 111 } } },
      } } } },
      beforeLoad = function() wow.inCombat = true end,
    })
    assert.is_nil(ns.Ring.GetCameraHoldFrame())
    assert.same({}, wow.inputTransitions)
    wow.inCombat = false
    wow.FireEvent("PLAYER_REGEN_ENABLED")
    assert.is_not_nil(ns.Ring.GetCameraHoldFrame())
    assert.same({}, wow.blocked)
  end)

  it("turning it on and off never raises, and a failed turn-on leaves it off", function()
    local ns = Load()
    ns.Ring.New({ id = "1" })
    local hold, Hold = ns.CameraHold.GetFrame(), ns.CameraHold
    for _, name in ipairs({ "Show", "EnableGamePadStick" }) do
      hold[name] = function(self, on)
        if name == "Show" or on then error("refused") end
        self.gamePadStickEnabled = false
      end
      assert.is_false(Hold.TurnOn())
      assert.is_false(Hold.IsOn())
      assert.same(FREE, Sticks())
      hold[name] = nil
    end
    -- Turning off still does one half when the other fails. Either half alone frees the camera.
    for _, name in ipairs({ "Hide", "EnableGamePadStick" }) do
      assert.is_true(Hold.TurnOn())
      hold[name] = function() error("refused") end
      Hold.TurnOff()
      assert.same(FREE, Sticks())
      hold[name] = nil
    end
  end)
end)

describe("when the camera hold frame can't be made (spec 023 AC28)", function()
  local function ReplaceCreateFrame(change)
    return function()
      local real = CreateFrame
      _G.CreateFrame = function(frameType, name, parent, template)
        if template == TEMPLATE then return change(real, frameType, name, parent, template) end
        return real(frameType, name, parent, template)
      end
    end
  end
  local function Missing() wow.missingTemplates[PARENT] = true end
  local function Omit(...)
    local keys = {}
    for _, key in ipairs({ ... }) do keys[key] = true end
    return function() wow.templateOmits[PARENT] = keys end
  end
  -- The made frame with one method or field changed.
  local function Change(key, value)
    return ReplaceCreateFrame(function(real, ...)
      local made = real(...)
      made[key] = value
      return made
    end)
  end
  local function Raise() error("refused") end

  -- calls: whether CreateFrame should be tried with our template.
  local cases = {
    { "no Blizzard template", before = Missing, calls = 0 },
    { "no Blizzard template and no C_XMLUtil", before = function() Missing() _G.C_XMLUtil = nil end, calls = 1 },
    { "a plain frame from a missing Blizzard template", calls = 1, before = function()
      Missing()
      wow.missingInheritedMakesPlain, _G.C_XMLUtil = true, nil
    end },
    { "GetTemplateInfo raising with the template missing", calls = 1, before = function()
      Missing()
      _G.C_XMLUtil.GetTemplateInfo = Raise
    end },
    { "GetTemplateInfo giving no parent with the template missing", calls = 1, before = function()
      Missing()
      _G.C_XMLUtil.GetTemplateInfo = function() return { type = "Frame" } end
    end },
    { "no XML file", skip = { ["CameraHold.xml"] = true }, calls = 0 },
    { "no XML file and no C_XMLUtil", skip = { ["CameraHold.xml"] = true }, calls = 1,
      before = function() _G.C_XMLUtil = nil end },
    { "CreateFrame raising", before = ReplaceCreateFrame(Raise), calls = 1 },
    { "CreateFrame returning nil", before = ReplaceCreateFrame(function() end), calls = 1 },
    { "no CancelButton", before = Omit("CancelButton"), calls = 1 },
    { "no Pointer", before = Omit("Pointer"), calls = 1 },
    { "no IsOnCooldown", before = Omit("IsOnCooldown"), calls = 1 },
    { "a CancelButton without SetSelected", before = Change("CancelButton", { SelectedTexture = {} }), calls = 1 },
    { "a CancelButton without its texture", before = Change("CancelButton", { SetSelected = Raise }), calls = 1 },
    { "a Pointer that can't hide", before = Change("Pointer", {}), calls = 1 },
    { "no Square", before = function() _G.Square = nil end, calls = 1 },
    { "a protected frame", before = Change("protected", true), calls = 1 },
    { "Blizzard's OnLoad having run", before = Change("wedgeAngleOffsetInitial", 1), calls = 1 },
    { "EnableGamePadButton raising", before = Change("EnableGamePadButton", Raise), calls = 1 },
    { "EnableMouse raising", before = Change("EnableMouse", Raise), calls = 1 },
    { "SetScript raising", before = Change("SetScript", Raise), calls = 1 },
    { "GetRegions raising", before = Change("GetRegions", Raise), calls = 1 },
  }
  for _, case in ipairs(cases) do
    for _, style in ipairs({ "ring", "flyout" }) do
      it(case[1] .. ": rings (" .. style .. ") still open, work and close, with no stick handler or error", function()
        local tries, made = 0, nil
        local ns = wow.LoadAndInit({ skipFiles = case.skip,
          savedVariables = {
            SofaboundDB = { ringFlick = false, rings = { style = style } }, -- Press A
            SofaboundCharDB = { rings = { list = { { id = "1", slices = { { kind = "item", id = 111 } } } } } },
          },
          beforeLoad = function()
            if case.before then case.before() end
            local real = CreateFrame
            _G.CreateFrame = function(frameType, name, parent, template)
              if template == TEMPLATE then
                tries = tries + 1
                made = real(frameType, name, parent, template)
                return made
              end
              return real(frameType, name, parent, template)
            end
          end })
        local ring = ns.Rings.Get("1")
        local function AssertNoHold()
          assert.is_nil(ns.Ring.GetCameraHoldFrame())
          assert.is_false(ns.Ring.IsCameraHeld())
          assert.same(FREE, Sticks())
          if made then
            assert.is_false(made:IsShown())
            assert.is_false(made:IsGamePadStickEnabled())
          end
          for _, frame in ipairs(wow.frames) do
            if frame ~= made then assert.is_nil(frame.scripts.OnGamePadStick) end
          end
        end
        assert.equal(case.calls, tries)
        assert.is_false(ns.CameraHold.Create(function() end)) -- no second try
        assert.equal(case.calls, tries)
        for _, combat in ipairs({ false, true }) do
          wow.inCombat = combat
          wow.SetStick(STICK, 0, 1) -- slot 1
          wow.RunClickCommand("SofaboundRing1")
          assert.is_true(ring:IsOpen())
          wow.RunOnUpdate(0.01)
          AssertNoHold()
          wow.PressKey("PAD1")
          assert.is_false(ring:IsOpen())
          assert.equal("item:111", wow.secureActions[#wow.secureActions].value)
          AssertNoHold()
          wow.RunClickCommand("SofaboundRing1")
          wow.PressKey("PAD2")
          assert.is_false(ring:IsOpen())
          AssertNoHold()
        end
        assert.same({}, wow.blocked)
        assert.same({}, wow.errors)
        assert.same({}, wow.chat)
      end)
    end
  end

  it("a template check that can't tell doesn't stop a good frame", function()
    for _, replace in ipairs({ function() _G.C_XMLUtil = nil end, function() _G.C_XMLUtil = {} end,
      function() _G.C_XMLUtil.GetTemplateInfo = Raise end,
      function()
        _G.C_XMLUtil.GetTemplateInfo = function(name)
          if name == TEMPLATE then return { inherits = "One, Two" } end
        end
      end,
      function() _G.C_XMLUtil.GetTemplateInfo = function() return {} end end }) do
      local ns = wow.LoadAddon({ beforeLoad = replace })
      ns.Ring.New({ id = "1" })
      assert.is_not_nil(ns.Ring.GetCameraHoldFrame())
    end
  end)
end)

describe("Ring.lua's secure snippets (spec 023)", function()
  -- Each snippet's length and checksum. The camera hold doesn't change them. Except for the three lines
  -- marked below, they're as they were before it (commit 6c538e3). The mount summon fix (2026-11-30) also
  -- changed PRE_CLICK_SNIPPET, and spec 025 removed PAGE_SNIPPET and paging's parts of PRE_CLICK_SNIPPET,
  -- CLOSE_SNIPPET and CLOSE_ALL_SNIPPET. Spec 026 added FLICK_SNIPPET and changed CLOSE_ALL_SNIPPET and
  -- PRE_CLICK_SNIPPET (its F1 changed FLICK_SNIPPET again, and F4/F5 both). Spec 030 T2 added `emote-token` to
  -- PRE_CLICK_SNIPPET and FLICK_SNIPPET, and spec 042 T2 the macro lines. Spec 043 T1 added USE_SNIPPET
  -- and changed CLOSE_ALL_SNIPPET, PRE_CLICK_SNIPPET and FLICK_SNIPPET, and its T3 left PRE_CLICK_SNIPPET
  -- only its open path and a plain close. Spec 044 T2 added the macro text action to FLICK_SNIPPET and
  -- USE_SNIPPET. ring_spec.lua checks exactly how.
  local SNIPPETS = {
    HIDE_SNIPPET = { 280, 4158425973 },
    CLOSE_ALL_SNIPPET = { 430, 366020934 }, -- spec 043 T1 (spec 026: { 393, 3518999013 })
    CLOSE_SNIPPET = { 208, 2323997937 }, -- spec 025
    STATE_SNIPPET = { 70, 3910961196 },
    -- Spec 043 T3 (T1: { 3599, 2326405605 }; 042 T2: { 3341, 3268654477 }; 030 T2: { 3222, 2028594098 };
    -- 026 F5: { 3041, 1319619108 }; 026 T2: { 2759, 992953080 }; item 7, which also added the
    -- next two: { 2383, 2102705690 }).
    PRE_CLICK_SNIPPET = { 1844, 272059156 },
    BAR_PRE_SNIPPET = { 158, 2256433630 },
    BAR_POST_SNIPPET = { 131, 724658305 },
    CLOSE_CLICK_SNIPPET = { 80, 1225317359 },
    -- Spec 044 T2 (043 T1: { 4574, 1940887098 }; 042 T2: { 4255, 1681592805 }; 030 T2: { 4144, 3475655586 };
    -- 026 F4/F5: { 4003, 263099617 }; F1: { 2837, 1695609357 }; T2: { 2176, 1020354895 }).
    FLICK_SNIPPET = { 4771, 446002242 },
    USE_SNIPPET = { 2129, 1756549956 }, -- spec 044 T2 (043 T1: { 1932, 2756150045 })
  }

  it("haven't changed, and there are no others", function()
    local Ring = wow.LoadAddon().Ring
    local found = {}
    for key, text in pairs(Ring) do
      if type(key) == "string" and key:find("SNIPPET$") then
        local sum = 0
        for i = 1, #text do sum = (sum * 31 + text:byte(i)) % 4294967291 end
        found[key] = { #text, sum }
      end
    end
    assert.same(SNIPPETS, found)
  end)
end)

describe("Blizzard's template in the export (spec 023 AC28)", function()
  local function Read(path)
    local handle = assert(io.open(wow.BlizzardUIPath() .. "/" .. path, "r"))
    local text = handle:read("*a")
    handle:close()
    return (text:gsub("\r\n", "\n"))
  end

  -- The real mixins, loaded in their own environment. Reading any other global raises.
  local function LoadWheel()
    local env = setmetatable({
      math = math, string = string, ipairs = ipairs,
      Square = function(value) return value * value end,
      GetTime = function() return wow.time end,
    }, { __index = function(_, key) error("global read: " .. key) end })
    local chunk = assert(loadfile(wow.BlizzardUIPath() .. "/Blizzard_SharedXML/Blizzard_RadialWheel.lua"))
    setfenv(chunk, env)()
    return env
  end

  it("the real stick handler passes only the left stick and never raises or reaches its wheel code", function()
    if not wow.HasBlizzardUI() then return pending(wow.BLIZZARD_UI_MISSING) end
    local wheel = LoadWheel()
    local ns = wow.LoadAddon()
    ns.Ring.New({ id = "1" })
    local hold = ns.Ring.GetCameraHoldFrame()

    -- A frame with our frame's fields and Blizzard's real methods. It records every field read and
    -- write, and calling a method Blizzard's file doesn't have (EndGamepadStickSelection) raises.
    local reads, writes, calls = {}, {}, {}
    local shown = {}
    local cancel = setmetatable({
      ignoreScaleChangesOnSelect = true, enabledOverride = true, -- the XML's key values, checked below
      SelectedTexture = { SetShown = function(_, value) shown[#shown + 1] = value end },
    }, { __index = wheel.RadialWheelButtonMixin })
    local fields = {
      CancelButton = cancel, Pointer = { Hide = function() calls.hide = true end },
      cooldownInfo = hold.cooldownInfo,
    }
    local frame = setmetatable({}, {
      __index = function(_, key)
        reads[key] = true
        local value = fields[key]
        if value == nil then value = wheel.RadialWheelFrameMixin[key] end
        return value
      end,
      __newindex = function(_, key) writes[key] = true end,
    })
    local handler = wheel.RadialWheelFrameMixin.ProcessGamepadStickInput

    for _, time in ipairs({ 0, 1e6, 1e12 }) do
      wow.time = time
      for _, stick in ipairs({ "Left", "Movement" }) do
        for x = -1, 1, 0.25 do
          for y = -1, 1, 0.25 do assert.is_true(handler(frame, stick, x, y)) end
        end
      end
      if time == 0 then assert.is_nil(next(reads)) end -- it returns before it reads the frame
      for _, stick in ipairs({ "Camera", "Right", "Look", "Cursor", "Gyro", "" }) do
        for x = -1, 1, 0.125 do
          for y = -1, 1, 0.125 do
            assert.equal(0, select("#", handler(frame, stick, x, y)), stick) -- returns nothing
          end
        end
        assert.equal(0, select("#", handler(frame, stick, 0.5, 0)))
        assert.equal(0, select("#", handler(frame, stick, 0.5001, 0)))
      end
    end
    assert.is_true(calls.hide)
    assert.same({ processStickInputStarted = true, CancelButton = true, IsOnCooldown = true,
      cooldownInfo = true, Pointer = true }, reads)
    assert.same({}, writes)
    for _, value in ipairs(shown) do assert.is_false(value) end
    -- Without cooldownInfo it would reach the wheel code and raise.
    fields.cooldownInfo = nil
    assert.has_error(function() handler(frame, "Camera", 1, 0) end)
  end)

  it("the fake handler returns what the real one does", function()
    if not wow.HasBlizzardUI() then return pending(wow.BLIZZARD_UI_MISSING) end
    local wheel = LoadWheel()
    local ns = wow.LoadAddon()
    ns.Ring.New({ id = "1" })
    local hold = ns.Ring.GetCameraHoldFrame()
    local real = setmetatable({ CancelButton = hold.CancelButton, Pointer = hold.Pointer,
      cooldownInfo = hold.cooldownInfo }, { __index = wheel.RadialWheelFrameMixin })
    for _, stick in ipairs({ "Left", "Movement", "Camera", "Right", "Other" }) do
      for x = -1, 1, 0.25 do
        local expected = real:ProcessGamepadStickInput(stick, x, 0.25)
        local got = hold.blizzardStickHandler(hold, stick, x, 0.25)
        assert.equal(expected, got)
      end
    end
  end)

  it("the template, its children and the OnLoad rule are what the stubs assume", function()
    if not wow.HasBlizzardUI() then return pending(wow.BLIZZARD_UI_MISSING) end
    local xml = Read("Blizzard_SharedXML/Blizzard_RadialWheel.xml")
    local template = assert(xml:match('<Frame name="' .. PARENT .. '" (.-)\n\t</Frame>'))
    assert.equal('mixin="RadialWheelFrameMixin" virtual="true">', template:match("^[^\n]*"))
    -- The template's own scripts are the last block.
    local scripts = assert(template:match(".*<Scripts>(.-)</Scripts>"))
    local names = {}
    for name, method in scripts:gmatch('<(On%a+) method="(%a+)"/>') do names[name] = method end
    assert.same({ OnLoad = "OnLoad", OnGamePadButtonDown = "ProcessGamepadButtonDown",
      OnGamePadStick = "ProcessGamepadStickInput" }, names)
    local children = {}
    for child in template:gmatch('<(%a+) parentKey="%a+"') do children[child] = (children[child] or 0) + 1 end
    assert.equal(1, children.Frame)
    assert.equal(1, children.Cooldown)
    assert.truthy(template:find('parentKey="CancelButton" inherits="RadialWheelButtonTemplate"', 1, true))
    for _, key in ipairs({ "ignoreScaleChangesOnSelect", "enabledOverride" }) do
      assert.truthy(template:find('key="' .. key .. '" value="true"', 1, true), key)
    end
    for _, key in ipairs({ "Background", "Frame", "Pointer" }) do
      assert.truthy(template:find('<Texture parentKey="' .. key .. '"', 1, true), key)
    end
    assert.truthy(template:find('<Cooldown parentKey="Cooldown"[^>]*hidden="true">'))

    -- OnLoad sets wedgeAngleOffsetInitial first, and its last call joins InputUtil's list.
    local lua = Read("Blizzard_SharedXML/Blizzard_RadialWheel.lua")
    local load = assert(lua:match("function RadialWheelFrameMixin:OnLoad%(%)(.-)\nend"))
    assert.truthy(load:find("^%s*self%.wedgeAngleOffsetInitial ="))
    assert.truthy(load:find("self:RegisterForTransitions%(%);%s*$"))
    assert.truthy(lua:find("InputUtil.RegisterForInterfaceTransitions(self", 1, true))
    assert.is_nil(lua:find("function RadialWheelFrameMixin:EndGamepadStickSelection", 1, true))

    -- A script replaces the inherited one by default, and turns its input on by default.
    local xsd = Read("Blizzard_SharedXML/UI.xsd")
    assert.truthy(xsd:find('name="inherit" type="SCRIPTINHERITTYPE" use="optional" default="none"', 1, true))
    assert.truthy(xsd:find('name="autoEnableInput" type="xs:boolean" default="true"', 1, true))
    -- A Blizzard template that replaces an inherited OnLoad and calls the old function itself.
    local secure = Read("Blizzard_RestrictedAddOnEnvironment/SecureHandlerTemplates.xml")
    assert.truthy(secure:find('name="SecureHandlerMouseWheelTemplate" inherits="SecureHandlerBaseTemplate"', 1, true))
    assert.truthy(Read("Blizzard_SharedXMLBase/MathUtil.lua"):find("function Square(value)", 1, true))
    assert.truthy(Read("Blizzard_APIDocumentationGenerated/XMLUtilDocumentation.lua")
      :find('Name = "inherits", Type = "cstring", Nilable = true', 1, true))
  end)
end)

describe("the stubs' XML loader and stick rules (spec 023)", function()
  before_each(function() wow.Reset() end)

  local function Xml(onLoad)
    return '<Ui>\n<!-- a comment -->\n<Frame name="TestHold" inherits="' .. PARENT
      .. '" hidden="true" virtual="true"><Scripts>' .. onLoad .. "</Scripts></Frame></Ui>\n"
  end

  it("an XML script replaces the inherited one unless it says prepend or append", function()
    for options, count in pairs({ [""] = 0, [' inherit="none"'] = 0, [' inherit="prepend"'] = 1,
      [' inherit="append"'] = 1 }) do
      wow.Reset()
      wow.LoadXML(Xml("<OnLoad" .. options .. ">self.mine = true</OnLoad>"))
      local frame = CreateFrame("Frame", nil, nil, "TestHold")
      assert.is_true(frame.mine)
      assert.is_false(frame:IsShown())
      assert.equal(count, #wow.inputTransitions, options)
    end
    wow.Reset()
    CreateFrame("Frame", nil, nil, PARENT)
    assert.equal(1, #wow.inputTransitions) -- made directly, it runs Blizzard's OnLoad
  end)

  it("the loader raises on anything it doesn't model", function()
    for _, bad in ipairs({ "<Ui><Script file=\"x.lua\"/></Ui>", "no xml", Xml('<OnLoad method="OnLoad"/>'),
      (Xml("<OnLoad>x()</OnLoad>"):gsub('hidden="true"', 'mixin="Mine"')),
      (Xml("<OnLoad>x()</OnLoad>"):gsub(' virtual="true"', "")),
      (Xml("<OnLoad>x()</OnLoad>"):gsub("<Scripts>", "<KeyValues/><Scripts>")) }) do
      assert.has_error(function() wow.LoadXML(bad) end)
    end
  end)

  it("no handler blocks nothing, an addon's blocks both sticks, Blizzard's blocks only the camera", function()
    local frame = CreateFrame("Frame")
    frame:EnableGamePadStick(true)
    assert.same(FREE, Sticks())
    for _, value in ipairs({ true, false, "nothing" }) do
      frame:SetScript("OnGamePadStick", function() if value ~= "nothing" then return value end end)
      assert.same({ false, false }, Sticks())
    end
    frame:EnableGamePadStick(false)
    assert.same(FREE, Sticks())
    local wheel = CreateFrame("Frame", nil, nil, PARENT)
    wheel.cooldownInfo = { endTimeMs = math.huge }
    assert.same(HELD, Sticks())
    wheel:Hide()
    assert.same(FREE, Sticks())
    wheel:Show()
    wheel:HookScript("OnGamePadStick", function() end)
    assert.same({ false, false }, Sticks())
    wheel:SetScript("OnGamePadStick", function(self, ...) return self:ProcessGamepadStickInput(...) end)
    assert.same({ false, false }, Sticks())
  end)
end)
