-- Closing a ring after another controller button is released (spec 023 AC26; every button in spec 025's
-- table since spec 025 AC4/AC5): RingPress, then the check through the real Rings and Ring modules.
local wow = require("tests.wow_stubs")

local STICK = 2 -- the stubs' camera stick
-- Spec 025's table, in order.
local KEYS = { "PAD1", "PAD2", "PAD3", "PAD4", "PADDUP", "PADDDOWN", "PADDLEFT", "PADDRIGHT",
  "PADLSHOULDER", "PADRSHOULDER", "PADLTRIGGER", "PADRTRIGGER", "PADLSTICK", "PADRSTICK",
  "PADFORWARD", "PADBACK" }
-- Buttons in Blizzard's export that still never close it (Blizzard_SharedXML/SharedConstants.lua).
local OTHER_KEYS = { "PAD5", "PAD6", "PADSYSTEM", "PADSOCIAL", "PADPADDLE1", "PADPADDLE2", "PADPADDLE3",
  "PADPADDLE4" }
-- The buttons that can open a ring or reach a trigger bar, so they can be down when a ring opens.
local HELD_KEYS = { "PADLSHOULDER", "PADRSHOULDER", "PADLTRIGGER", "PADRTRIGGER", "PADLSTICK", "PADRSTICK" }

describe("RingPress (spec 023)", function()
  local RingPress, press, down

  before_each(function()
    RingPress = wow.LoadAddon().RingPress
    press, down = {}, {}
  end)

  -- A key that isn't in `down` is up; "bad" can't be read.
  local function Read(key)
    if down[key] == "bad" then return nil end
    return down[key] == true
  end

  local function Start(opening) RingPress.Start(press, Read, opening) end
  local function Step(value, key)
    down[key or "PAD1"] = value
    return RingPress.Step(press, Read)
  end

  it("loads right after RingFlyoutLayout.lua, lists spec 025's keys and reads no globals but ipairs", function()
    local pos = {}
    for i, file in ipairs(wow.TocFiles()) do pos[file] = i end
    assert.equal(pos["RingFlyoutLayout.lua"] + 1, pos["RingPress.lua"])
    assert.is_true(pos["RingPress.lua"] < pos["Rings.lua"])
    assert.same(KEYS, RingPress.KEYS)
    assert.equal(16, #RingPress.KEYS)
    local chunk = assert(loadfile("Sofabound/RingPress.lua"))
    setfenv(chunk, setmetatable({ ipairs = ipairs }, {
      __index = function(_, key) error("global read: " .. key) end,
      __newindex = function(_, key) error("global write: " .. key) end,
    }))
    local ns = {}
    chunk("Sofabound", ns)
    ns.RingPress.Start({}, Read, true)
    assert.is_false(ns.RingPress.Step({}, Read))
  end)

  it("closes once, one check after the release", function()
    Start(false)
    assert.is_false(Step(false))
    assert.is_false(Step(true))
    assert.is_false(Step(true))
    assert.is_false(Step(false))
    assert.is_true(Step(false))
    assert.is_false(Step(false))
  end)

  it("a key that's down at the start doesn't count until it's pressed again", function()
    down.PAD1 = true
    Start(false)
    for _, value in ipairs({ true, false, false, true, false }) do assert.is_false(Step(value)) end
    assert.is_true(Step(false))
  end)

  it("a press before the first check counts, unless the ring is opening", function()
    Start(false)
    assert.is_false(Step(true))
    assert.is_false(Step(false))
    assert.is_true(Step(false))
    Start(true)
    for _, value in ipairs({ true, false, false, true, false }) do assert.is_false(Step(value)) end
    assert.is_true(Step(false))
  end)

  it("an unreadable key is forgotten at any point, and then starts over", function()
    for _, before in ipairs({ {}, { true }, { true, false } }) do
      down.PAD1 = nil
      Start(false)
      for _, value in ipairs(before) do assert.is_false(Step(value)) end
      for _, value in ipairs({ "bad", true, false, false, "bad", false, true, false }) do
        assert.is_false(Step(value))
      end
      assert.is_true(Step(false))
    end
    down.PAD1 = "bad"
    Start(false)
    for _, value in ipairs({ true, false, false }) do assert.is_false(Step(value)) end
  end)

  it("Start drops a press and a waiting close", function()
    for _, values in ipairs({ { true }, { true, false } }) do
      down.PAD1 = nil
      Start(false)
      for _, value in ipairs(values) do assert.is_false(Step(value)) end
      Start(false)
      assert.is_false(Step(false))
      assert.is_false(Step(false))
    end
  end)

  it("follows each key separately", function()
    down.PAD4 = true -- held
    Start(false)
    assert.is_false(Step(true, "PAD1"))
    assert.is_false(Step(true, "PAD3"))
    assert.is_false(Step(false, "PAD4"))
    assert.is_false(Step("bad", "PAD1"))
    assert.is_false(Step(false, "PAD1"))
    assert.is_false(Step(false, "PAD3"))
    assert.is_true(Step(true, "PAD3")) -- pressing it again doesn't cancel the close
  end)
end)

for _, style in ipairs({ "ring", "flyout" }) do
  describe("closing on another button, " .. style .. " style (spec 023 AC26)", function()
    local ns, Rings, one, two, closes, realCloseAll, action

    local function Slices(first) return { { kind = "item", id = first }, { kind = "spell", id = first + 1 } } end

    before_each(function()
      ns = wow.LoadAndInit({ savedVariables = {
        SofaboundDB = { rings = { style = style } },
        SofaboundCharDB = { rings = { list = {
          { id = "1", slices = Slices(111) }, { id = "2", slices = Slices(221) },
        } } },
      } })
      Rings = ns.Rings
      one, two = Rings.Get("1"), Rings.Get("2")
      assert.equal(style, one.style)
      wow.SetStick(STICK, 0, 0)
      closes = 0
      realCloseAll = ns.Ring.CloseAll
      ns.Ring.CloseAll = function()
        closes = closes + 1
        return realCloseAll()
      end
      -- A generic secure button that clicks ring 1. It doesn't set useOnKeyDown, so it follows
      -- wow.actionButtonUseKeyDown (ActionButtonUseKeyDown), and both timings get tested. Blizzard's
      -- standard gamepad buttons always act on the press: they set useOnKeyDown = true
      -- (Blizzard_GamepadActionBars/ActionBarButton.lua:1059), and SecureTemplates.lua reads the
      -- CVar only when that attribute is nil.
      action = CreateFrame("Button", "TestActionButton", UIParent, "SecureActionButtonTemplate")
      action:RegisterForClicks("AnyDown", "AnyUp")
      action:SetAttribute("type", "click")
      action:SetAttribute("clickbutton", one.button)
    end)

    after_each(function()
      assert.same({}, wow.blocked)
      assert.same({}, wow.errors)
      assert.same({}, wow.chat)
      for _, read in ipairs(wow.keyReads) do assert.is_false(read.inCombat) end
    end)

    local function Frame() wow.RunOnUpdate(0.01) end
    local function Frames(n) for _ = 1, n or 3 do Frame() end end
    local function Tap(ring) wow.RunClickCommand((ring or one).names.button) end
    local function Open(ring)
      Tap(ring)
      Frame()
      assert.is_true((ring or one):IsOpen())
    end
    local function Set(key, down)
      wow.SetKeyDown(key, down)
      Frame()
    end
    local function PressAndRelease(key)
      Set(key, true)
      Set(key, false)
      Frame()
    end
    local function EnterCombat()
      wow.FireEvent("PLAYER_REGEN_DISABLED")
      wow.inCombat = true
    end
    local function LeaveCombat()
      wow.inCombat = false
      wow.FireEvent("PLAYER_REGEN_ENABLED")
    end
    -- One half of a tap on the macro's button, with the click before or after the frame's OnUpdate.
    -- The key state changes before either.
    local function Half(key, down, clickFirst)
      wow.SetKeyDown(key, down)
      if clickFirst then action:Click("LeftButton", down) end
      Frame()
      if not clickFirst then action:Click("LeftButton", down) end
    end

    it("each listed button closes it once, one frame after its release and not on the press", function()
      for i, key in ipairs(KEYS) do
        Open()
        Set(key, true)
        Frames(30) -- held longer than an editor check
        assert.is_true(one:IsOpen(), key)
        Set(key, false)
        assert.is_true(one:IsOpen(), key)
        assert.equal(i - 1, closes)
        Frame()
        assert.is_false(one:IsOpen(), key)
        Frames()
        assert.equal(i, closes)
      end
      assert.same({}, wow.secureActions)
      assert.is_nil(next(wow.overrideBindings[ns.Ring.GetHeader()] or {}))
    end)

    it("no other button closes it, and only the listed keys are read, as IsKeyDown(key)", function()
      local args = {}
      _G.IsKeyDown = function(...)
        args[#args + 1] = select("#", ...)
        return wow.IsKeyDown(...)
      end
      Open()
      for _, key in ipairs(OTHER_KEYS) do PressAndRelease(key) end
      Frames()
      assert.is_true(one:IsOpen())
      assert.equal(0, closes)
      local allowed, seen = {}, {}
      for _, key in ipairs(KEYS) do allowed[key] = true end
      for _, read in ipairs(wow.keyReads) do
        assert.is_true(allowed[read.key], read.key)
        seen[read.key] = true
      end
      assert.same(allowed, seen)
      for _, count in ipairs(args) do assert.equal(1, count) end
      wow.PressKey("PAD2") -- B still closes it through its own binding
      assert.is_false(one:IsOpen())
      assert.equal(0, closes)
    end)

    it("a button held at open counts only after it's released and pressed again", function()
      wow.SetKeyDown("PAD3", true)
      Tap()
      assert.equal(#KEYS, #wow.keyReads) -- read when the frame is shown
      Frames()
      Set("PAD3", false)
      Frames()
      assert.is_true(one:IsOpen())
      PressAndRelease("PAD3")
      assert.is_false(one:IsOpen())
    end)

    it("a button released between the opening and the first check doesn't count", function()
      wow.SetKeyDown("PAD3", true)
      Tap()
      wow.SetKeyDown("PAD3", false)
      Frames()
      assert.is_true(one:IsOpen())
    end)

    for _, key in ipairs(HELD_KEYS) do
      it(key .. " held when the ring opens doesn't close it on release, only after a new press", function()
        wow.SetKeyDown(key, true)
        Open()
        Frames()
        Set(key, false)
        Frames()
        assert.is_true(one:IsOpen())
        assert.equal(0, closes)
        PressAndRelease(key)
        assert.is_false(one:IsOpen())
        assert.equal(1, closes)
      end)
    end

    -- LT held to reach a trigger bar, and X on that bar opens the ring (the click on the press).
    local function OpenFromTriggerBar()
      wow.actionButtonUseKeyDown = true
      wow.SetKeyDown("PADLTRIGGER", true)
      Frame()
      Half("PAD3", true, true)
      Frame()
      assert.is_true(one:IsOpen())
      Half("PAD3", false, true)
      Frames()
    end

    it("LT held while X opens it from a trigger bar: releasing LT doesn't close it, a new LT tap does", function()
      OpenFromTriggerBar()
      Set("PADLTRIGGER", false)
      Frames()
      assert.is_true(one:IsOpen())
      assert.equal(0, closes)
      PressAndRelease("PADLTRIGGER")
      assert.is_false(one:IsOpen())
      assert.equal(1, closes)
    end)

    it("LT and X again from the trigger bar: the second tap closes it first, with no extra close", function()
      OpenFromTriggerBar()
      Set("PADLTRIGGER", false)
      Frames()
      Set("PADLTRIGGER", true) -- a new LT press that would count
      Half("PAD3", true, true) -- the second tap: closes it
      assert.is_false(one:IsOpen())
      Frame()
      Half("PAD3", false, true)
      Set("PADLTRIGGER", false)
      Frames(30)
      assert.is_false(one:IsOpen())
      assert.equal(0, closes)
      Open() -- a later opening isn't closed by anything left over
      Frames(30)
      assert.is_true(one:IsOpen())
      assert.equal(0, closes)
    end)

    it("a quick tap between editor checks closes it once, and the editor check keeps its timing", function()
      local editorChecks = 0
      ns.RingEditor.HoldsKeys = function()
        editorChecks = editorChecks + 1
        return false
      end
      Open()
      Frames(8)
      assert.equal(0, editorChecks)
      PressAndRelease("PADDLEFT") -- 3 frames: down, up, close
      assert.is_false(one:IsOpen())
      assert.equal(1, closes)
      editorChecks = 0
      Tap()
      wow.RunOnUpdate(0.15)
      assert.equal(0, editorChecks)
      wow.RunOnUpdate(0.06)
      assert.equal(1, editorChecks)
      assert.is_true(one:IsOpen())
    end)

    it("several buttons are followed separately and close it once", function()
      wow.SetKeyDown("PAD4", true)
      Open()
      Set("PAD1", true)
      Set("PADDUP", true)
      Set("PAD4", false) -- it was held at open
      Frames()
      assert.is_true(one:IsOpen())
      wow.SetKeyDown("PAD1", false)
      Set("PADDUP", false)
      Frames()
      assert.is_false(one:IsOpen())
      assert.equal(1, closes)
      -- Releasing the second button a frame after the first doesn't close a new session.
      Open()
      Set("PAD1", true)
      Set("PADDUP", true)
      Set("PAD1", false)
      Set("PADDUP", false)
      assert.is_false(one:IsOpen())
      Open()
      Frames()
      assert.is_true(one:IsOpen())
      assert.equal(2, closes)
    end)

    it("a close that fails isn't tried again in that session", function()
      local tries = 0
      ns.Ring.CloseAll = function()
        tries = tries + 1
        return false
      end
      Open()
      PressAndRelease("PAD1")
      PressAndRelease("PAD3")
      assert.equal(1, tries)
      wow.PressKey("PAD2")
      Open()
      PressAndRelease("PAD3")
      assert.equal(2, tries)
    end)

    it("the editor check closing it first doesn't make the press check close it again", function()
      Open()
      Set("PAD1", true)
      Set("PAD1", false) -- the press check closes at the next check
      ns.RingEditor.HoldsKeys = function() return true end
      wow.RunOnUpdate(0.25) -- the editor check comes due in the same OnUpdate, and runs first
      assert.is_false(one:IsOpen())
      assert.equal(1, closes)
    end)

    it("reads no keys and creates nothing while no ring is open", function()
      PressAndRelease("PAD1")
      assert.equal(0, #wow.keyReads)
      local frames = #wow.frames
      Open()
      PressAndRelease("PAD1")
      local reads = #wow.keyReads
      PressAndRelease("PAD1")
      wow.AdvanceTime(1)
      assert.equal(reads, #wow.keyReads)
      assert.equal(frames, #wow.frames)
      LeaveCombat()
      assert.equal(reads, #wow.keyReads)
    end)

    describe("sessions", function()
      it("a press in one session doesn't count when it's released in another", function()
        Open()
        Set("PAD3", true)
        wow.PressKey("PAD2")
        Open()
        Set("PAD3", false)
        Frames()
        assert.is_true(one:IsOpen())
        assert.equal(0, closes)
      end)

      it("a waiting close never closes the same ring reopened in the same frame, or another ring", function()
        for _, ring in ipairs({ one, two }) do
          Open()
          Set("PAD3", true)
          Set("PAD3", false) -- the close is now waiting
          if ring == one then Tap() end -- closes ring 1; a tap on ring 2 does that itself
          Tap(ring)
          assert.is_true(ring:IsOpen()) -- no OnUpdate ever saw it hidden
          Frames()
          assert.is_true(ring:IsOpen())
          assert.equal(0, closes)
          wow.PressKey("PAD2")
        end
      end)

      it("closing and reopening within one frame during a press drops the press", function()
        Open()
        Set("PAD3", true)
        Tap()
        Tap()
        Set("PAD3", false)
        Frames()
        assert.is_true(one:IsOpen())
      end)

      it("hiding and showing the UI starts over", function()
        Open()
        Set("PAD3", true)
        UIParent:Hide()
        UIParent:Show()
        Set("PAD3", false)
        Frames()
        assert.is_true(one:IsOpen())
        PressAndRelease("PAD3")
        assert.is_false(one:IsOpen())
      end)

      -- Spec 025: one ring is shown at a time, so every OnShow is an opening.
      for _, case in ipairs({ "reopened", "opened after another ring" }) do
        it(case .. ": still starts with the opening exception, then a new press closes it", function()
          Open()
          local ring = one
          if case == "reopened" then
            wow.PressKey("PAD2")
            Tap() -- no check in between
          else
            Tap(two)
            ring = two
          end
          assert.is_true(ring:IsOpen())
          assert.is_false(one:IsOpen() and two:IsOpen())
          wow.SetKeyDown("PAD4", true) -- before the first check: could be the press that opened it
          Frame()
          Set("PAD4", false)
          Frames()
          assert.is_true(ring:IsOpen())
          assert.equal(0, closes)
          PressAndRelease("PAD4")
          assert.is_false(ring:IsOpen())
          assert.equal(1, closes)
        end)
      end
    end)

    for _, useKeyDown in ipairs({ true, false }) do
      for _, clickFirst in ipairs({ true, false }) do
        describe("ActionButtonUseKeyDown " .. (useKeyDown and "on" or "off") .. ", "
          .. (clickFirst and "click before OnUpdate" or "OnUpdate before click"), function()
          before_each(function()
            wow.actionButtonUseKeyDown = useKeyDown
          end)

          local function TapAction()
            Half("PAD1", true, clickFirst)
            Frame()
            Half("PAD1", false, clickFirst)
            Frames()
          end

          it("the opening tap doesn't close it, and the second tap uses its entry once", function()
            TapAction()
            assert.is_true(one:IsOpen())
            wow.SetStick(STICK, 0, 1) -- slice 1
            local used
            one.button:HookScript("PostClick", function(button)
              used = { button:GetAttribute("type"), button:GetAttribute("item") }
            end)
            TapAction()
            assert.is_false(one:IsOpen())
            assert.same({ "item", "item:111" }, used)
            assert.equal(1, #wow.secureActions)
            assert.equal("item:111", wow.secureActions[1].value)
            assert.equal(2, #wow.secureClicks)
            assert.equal(0, closes)
          end)

          it("the second tap with the stick centered only closes it", function()
            TapAction()
            TapAction()
            assert.is_false(one:IsOpen())
            assert.same({}, wow.secureActions)
            assert.equal(2, #wow.secureClicks)
            assert.equal(0, closes)
          end)

          it("opening another ring leaves the new one open", function()
            Open(two)
            TapAction()
            assert.is_true(one:IsOpen())
            assert.is_false(two:IsOpen())
            assert.equal(0, closes)
          end)

          it("another button closes it, and that button can then open another ring", function()
            TapAction()
            PressAndRelease("PAD3")
            assert.is_false(one:IsOpen())
            assert.equal(1, closes)
            TapAction()
            assert.is_true(one:IsOpen())
          end)
        end)
      end
    end

    it("the opening press doesn't count if IsKeyDown only shows it after OnShow", function()
      action:Click("LeftButton", true) -- opens; the key still reads as up
      wow.SetKeyDown("PAD1", true)
      Frames()
      Set("PAD1", false)
      Frames()
      assert.is_true(one:IsOpen())
      PressAndRelease("PAD1")
      assert.is_false(one:IsOpen())
    end)

    it("an opening release doesn't count if IsKeyDown only shows it after OnShow", function()
      wow.actionButtonUseKeyDown = false
      wow.SetKeyDown("PAD1", true)
      action:Click("LeftButton", true)
      action:Click("LeftButton", false) -- opens; the key still reads as down
      Set("PAD1", false)
      Frames()
      assert.is_true(one:IsOpen())
    end)

    describe("combat", function()
      it("never closes it in combat or afterwards, reads no keys and changes nothing protected", function()
        EnterCombat()
        Tap()
        local frames, reads, execute = #wow.frames, #wow.keyReads, _G.SecureHandlerExecute
        local calls, writes = 0, 0
        _G.SecureHandlerExecute = function(...)
          calls = calls + 1
          return execute(...)
        end
        for _, frame in ipairs(wow.frames) do
          if frame.attributes then
            frame.SetAttribute = function() writes = writes + 1 end
          end
        end
        for _, key in ipairs(KEYS) do PressAndRelease(key) end
        Frames()
        assert.is_true(one:IsOpen())
        assert.same({ 0, 0, 0, frames, reads }, { calls, writes, closes, #wow.frames, #wow.keyReads })
        for _, frame in ipairs(wow.frames) do frame.SetAttribute = nil end
        LeaveCombat()
        Frames()
        assert.is_true(one:IsOpen())
        assert.equal(0, closes)
      end)

      -- Each step runs while ring 1 is open. `frame` runs an OnUpdate between steps.
      for _, frame in ipairs({ true, false }) do
        local label = frame and "" or ", with no check in between"
        local function Between() if frame then Frame() end end

        it("combat starting during a press drops it" .. label, function()
          Open()
          Set("PAD3", true)
          EnterCombat()
          Between()
          wow.SetKeyDown("PAD3", false)
          Between()
          LeaveCombat()
          Frames()
          assert.is_true(one:IsOpen())
          assert.equal(0, closes)
        end)

        it("combat that starts and ends during a press drops it" .. label, function()
          Open()
          Set("PAD3", true)
          EnterCombat()
          Between()
          LeaveCombat()
          Between()
          Set("PAD3", false)
          Frames()
          assert.is_true(one:IsOpen())
        end)

        it("a press that started in combat doesn't count after it" .. label, function()
          Open()
          EnterCombat()
          Between()
          wow.SetKeyDown("PAD3", true)
          Between()
          LeaveCombat()
          Between()
          Set("PAD3", false)
          Frames()
          assert.is_true(one:IsOpen())
        end)

        it("combat drops a waiting close" .. label, function()
          Open()
          Set("PAD3", true)
          Set("PAD3", false)
          EnterCombat()
          Between()
          LeaveCombat()
          Frames()
          assert.is_true(one:IsOpen())
          assert.equal(0, closes)
        end)
      end

      it("a press made entirely after combat counts, even before the next check", function()
        Open()
        EnterCombat()
        Frame()
        LeaveCombat()
        wow.SetKeyDown("PAD3", true)
        Frame()
        Set("PAD3", false)
        Frame()
        assert.is_false(one:IsOpen())
        assert.equal(1, closes)
      end)

      it("the opening press still doesn't count if combat ends before the first check", function()
        EnterCombat()
        action:Click("LeftButton", true) -- opens; the key still reads as up
        LeaveCombat()
        wow.SetKeyDown("PAD1", true)
        Frames()
        Set("PAD1", false)
        Frames()
        assert.is_true(one:IsOpen())
      end)

      it("a cinematic's pending close still works, and presses don't clear it", function()
        Open()
        EnterCombat()
        wow.FireEvent("CINEMATIC_START")
        PressAndRelease("PAD3")
        assert.is_true(one:IsOpen())
        LeaveCombat()
        assert.is_false(one:IsOpen())
      end)

      it("B and the second tap still close it, while no button is read", function()
        EnterCombat()
        Tap()
        local reads = #wow.keyReads
        for _, key in ipairs(KEYS) do PressAndRelease(key) end
        assert.is_true(one:IsOpen())
        wow.PressKey("PAD2")
        assert.is_false(one:IsOpen())
        Tap()
        assert.is_true(one:IsOpen())
        Tap()
        assert.is_false(one:IsOpen())
        assert.same({ reads, 0 }, { #wow.keyReads, closes })
      end)
    end)

    describe("IsKeyDown can't be used", function()
      local SECRET = setmetatable({}, { __eq = function() error("compared a secret") end })
      -- A secret can also be a plain boolean, so only issecretvalue shows that it's secret.
      local secretBoolean = false
      local BROKEN = {
        { "missing", function() _G.IsKeyDown = nil end },
        { "not a function", function() _G.IsKeyDown = {} end },
        { "a callable table", function()
          _G.IsKeyDown = setmetatable({}, { __call = function(_, key) return wow.IsKeyDown(key) end })
        end },
        { "raising", function() _G.IsKeyDown = function() error("broken") end end },
        { "raising a boolean", function()
          _G.IsKeyDown = function(key) error(wow.IsKeyDown(key), 0) end
        end },
        { "returning nil", function() _G.IsKeyDown = function() return nil end end },
        { "returning nothing", function() _G.IsKeyDown = function() end end },
        { "returning a number", function() _G.IsKeyDown = function() return 0 end end },
        { "returning a string", function() _G.IsKeyDown = function() return "down" end end },
        { "returning a secret value", function()
          _G.issecretvalue = function(value) return rawequal(value, SECRET) end
          _G.IsKeyDown = function() return SECRET end
        end },
        { "returning a secret boolean", function()
          _G.issecretvalue = function(value) return secretBoolean and type(value) == "boolean" end
          secretBoolean = true
        end },
      }

      local function Repair()
        secretBoolean = false
        _G.issecretvalue = function() return false end
        _G.IsKeyDown = wow.IsKeyDown
      end

      after_each(Repair)

      for _, case in ipairs(BROKEN) do
        it(case[1] .. " at open: nothing closes, and it starts over once it works again", function()
          case[2]()
          Open()
          PressAndRelease("PAD3")
          Set("PAD3", true)
          assert.is_true(one:IsOpen())
          Repair()
          Frame()
          Set("PAD3", false) -- it was already down when it became readable
          Frames()
          assert.is_true(one:IsOpen())
          assert.equal(0, closes)
          PressAndRelease("PAD3")
          assert.is_false(one:IsOpen())
        end)

        it(case[1] .. " during a press or before the close: the press is forgotten", function()
          for _, released in ipairs({ false, true }) do
            Open()
            Set("PAD3", true)
            if released then Set("PAD3", false) end
            case[2]()
            Frames()
            Repair()
            Set("PAD3", false)
            Frames()
            assert.is_true(one:IsOpen())
            wow.PressKey("PAD2")
          end
          assert.equal(0, closes)
        end)
      end

      it("only the key that can't be read is affected", function()
        _G.IsKeyDown = function(key)
          if key == "PAD1" then error("broken") end
          return wow.IsKeyDown(key)
        end
        Open()
        PressAndRelease("PAD1")
        Frames()
        assert.is_true(one:IsOpen())
        PressAndRelease("PAD3")
        assert.is_false(one:IsOpen())
      end)

      it("a missing issecretvalue isn't an error", function()
        _G.issecretvalue = nil
        Open()
        PressAndRelease("PAD3")
        assert.is_false(one:IsOpen())
      end)
    end)

    describe("an error in the check", function()
      for _, name in ipairs({ "Start", "Step" }) do
        it("in RingPress." .. name .. " is reported once per opening, and the editor check still runs", function()
          local real = ns.RingPress[name]
          ns.RingPress[name] = function() error("boom") end
          for i = 1, 2 do
            Open()
            PressAndRelease("PAD3")
            Frames()
            assert.is_true(one:IsOpen())
            assert.equal(i, #wow.errors)
            ns.RingEditor.HoldsKeys = function() return true end
            wow.RunOnUpdate(0.25)
            assert.is_false(one:IsOpen())
            ns.RingEditor.HoldsKeys = function() return false end
          end
          ns.RingPress[name] = real
          Open()
          PressAndRelease("PAD3")
          assert.is_false(one:IsOpen())
          for _, err in ipairs(wow.errors) do assert.truthy(tostring(err):find("boom", 1, true)) end
          wow.errors = {}
        end)
      end

      it("in Ring.CloseAll is reported once and not retried, and both checks still close it later", function()
        local countingCloseAll, tries = ns.Ring.CloseAll, 0
        ns.Ring.CloseAll = function()
          tries = tries + 1
          error("boom")
        end
        Open()
        PressAndRelease("PAD3")
        assert.same({ 1, 1 }, { tries, #wow.errors })
        PressAndRelease("PAD4") -- another press that would count
        Frames()
        assert.is_true(one:IsOpen())
        assert.same({ 1, 1 }, { tries, #wow.errors })
        ns.Ring.CloseAll = countingCloseAll
        PressAndRelease("PAD1") -- still off in this session
        Frames()
        assert.is_true(one:IsOpen())
        assert.equal(0, closes)
        ns.RingEditor.HoldsKeys = function() return true end
        wow.RunOnUpdate(0.25)
        assert.is_false(one:IsOpen())
        assert.equal(1, closes)
        ns.RingEditor.HoldsKeys = function() return false end
        Open()
        PressAndRelease("PAD3")
        assert.is_false(one:IsOpen())
        assert.equal(2, closes)
        assert.equal(1, #wow.errors)
        assert.truthy(tostring(wow.errors[1]):find("boom", 1, true))
        wow.errors = {}
      end)

      it("when combat ends is reported and doesn't stop the other work", function()
        Open()
        EnterCombat()
        wow.FireEvent("CINEMATIC_START") -- marks a pending close
        ns.RingPress.Start = function() error("boom") end
        wow.expectErrors = true
        LeaveCombat()
        assert.is_false(one:IsOpen())
        assert.equal(1, #wow.errors)
        wow.errors = {}
      end)
    end)
  end)
end
