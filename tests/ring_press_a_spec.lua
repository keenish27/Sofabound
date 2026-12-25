-- Spec 043: Press A mode. The stick lights a slice, A (PAD1, bound to SofaboundRing_Use) uses it and B
-- (PAD2) only closes. Everything runs through Rings.lua, with SofaboundDB.ringFlick saved as false. A second
-- tap only closes, in both modes (T3).
-- wow.KeyDown is a key's DOWN through the ring's binding, wow.ReleaseKey its UP.
local wow = require("tests.wow_stubs")

local STICK = 2 -- the stubs' camera stick
local CVAR = "GamePadStickAxisButtons"
local MOUNT, PET, TOY = 7, 40, 54452
local FLICK_NAMES = { "SofaboundRing_FlickUp", "SofaboundRing_FlickDown", "SofaboundRing_FlickLeft",
  "SofaboundRing_FlickRight" }
local ACTION_ATTRS = { "type", "item", "spell", "toy", "macro", "macrotext", "pet-guid", "mount-id",
  "emote-token" }
-- Five spells whose ID is their slot, so the value used is the slot. Slots 6 to 8 are empty.
local FIVE = {}
for slot = 1, 5 do FIVE[slot] = { kind = "spell", id = slot } end

local ns, Ring, ring, bar

local function Stick(x, y) wow.SetStick(STICK, x, y) end
-- Points at slot `s` (1 = up, clockwise; fractions are between slots), at length `len` (default 1).
local function AimAt(s, len)
  local a = (s - 1) * 2 * math.pi / 8
  Stick((len or 1) * math.sin(a), (len or 1) * math.cos(a))
end
local function Center() Stick(0, 0) end
local function Down(dir) return wow.KeyDown("PADRSTICK" .. dir) end
local function Up(dir) return wow.ReleaseKey("PADRSTICK" .. dir) end
local function Push(slot, dir)
  AimAt(slot)
  Down(dir)
end
local function LetGo(dir)
  Center()
  Up(dir)
end
local function Tap(name) return wow.RunClickCommand(name or "SofaboundRing1") end
local function Header() return Ring.GetHeader() end
local function Use() return _G.SofaboundRing_Use end
local function Frames(n) for _ = 1, n or 10 do wow.RunOnUpdate(0.05) end end

-- A press or release as the client gives it: the key state, then the binding's click, then a frame.
local function Key(key, down)
  wow.SetKeyDown(key, down)
  local bound
  if down then bound = wow.KeyDown(key) else bound = wow.ReleaseKey(key) end
  wow.RunOnUpdate(0.05)
  return bound
end
local function Press(key)
  local bound = Key(key, true)
  Key(key, false)
  Frames(3)
  return bound
end

local function Used()
  local list = {}
  for i, action in ipairs(wow.secureActions) do list[i] = { action.type, action.value, action.down } end
  return list
end

local function Bound()
  local keys = {}
  for key, binding in pairs(wow.overrideBindings[Header()] or {}) do keys[key] = binding.button end
  return keys
end

-- Logs in with ring 1 (`o.slices`, else FIVE) and ring 2. `o`: flick (the saved option, default false),
-- style, bars (Blizzard's bars, watched), taken (names another addon owns), real (Blizzard's SecureHandlers).
local function Load(o)
  o = o or {}
  ns = wow.LoadAddon({
    savedVariables = {
      SofaboundDB = { ringFlick = o.flick or false, rings = { style = o.style } },
      SofaboundCharDB = { rings = { list = { { id = "1", slices = o.slices or FIVE },
        { id = "2", slices = { { kind = "spell", id = 301 } } } } } },
    },
    beforeLoad = function()
      bar = o.bars and wow.MakeGamepadActionBar()
      if o.real then assert(wow.UseRealSecureHandlers()) end
      for _, name in ipairs(o.taken or {}) do _G.CreateFrame("Button", name, _G.UIParent) end
    end,
  })
  Ring = ns.Ring
  if o.bars then wow.AddGamepadClicks() end
  wow.InstallMacros()
  wow.macros.account = { { name = "Bow", icon = 1, body = "/bow" }, { name = "Heal", icon = 2, body = "/cast Heal" } }
  wow.macros.character = { { name = "Bow", icon = 3, body = "/bow" } }
  wow.mounts[MOUNT] = { name = "Swift Palomino", spellID = 23227, icon = 3001, isUsable = true, isCollected = true }
  wow.petSpecies[PET] = { name = "Bombay Cat", icon = 3002 }
  wow.pets = { { guid = "BattlePet-0-B", speciesID = PET } }
  wow.FireEvent("ADDON_LOADED", "Sofabound")
  wow.FireEvent("VARIABLES_LOADED")
  wow.FireEvent("PLAYER_ENTERING_WORLD", true, false)
  wow.AdvanceTime(0)
  Center()
  ring = ns.Rings.Get("1")
  assert.equal(o.bars, Header():GetAttribute("bars-watched"))
end

-- No action on `button` (default the A button).
local function AssertNoAction(button)
  for _, name in ipairs(ACTION_ATTRS) do assert.is_nil((button or Use()):GetAttribute(name), name) end
end

-- Closed, with nothing left on the header and the game setting back.
local function AssertEnded()
  assert.is_false(ring:IsOpen())
  assert.same({}, Bound())
  for _, name in ipairs({ "press-open", "flick-aim", "opener-index", "flick-key-KeyUp", "flick-key-KeyDown",
    "flick-key-KeyLeft", "flick-key-KeyRight" }) do
    assert.is_nil(Header():GetAttribute(name), name)
  end
  assert.is_false(Ring.IsPressOpen())
  assert.equal("0", wow.cvars[CVAR])
end

local STICK_KEYS = { PADRSTICKUP = FLICK_NAMES[1], PADRSTICKDOWN = FLICK_NAMES[2], PADRSTICKLEFT = FLICK_NAMES[3],
  PADRSTICKRIGHT = FLICK_NAMES[4] }
local function Keys(extra)
  local keys = {}
  for key, name in pairs(STICK_KEYS) do keys[key] = name end
  for key, name in pairs(extra) do keys[key] = name end
  return keys
end

local function InAndOutOfCombat(name, fn)
  for _, combat in ipairs({ false, true }) do
    it(name .. ", combat = " .. tostring(combat), function() fn(combat) end)
  end
end

describe("Press A (spec 043 T1)", function()
  after_each(function()
    wow.actionButtonUseKeyDown = true
    assert.same({}, wow.blocked)
    assert.same({}, wow.errors)
  end)

  describe("the A button", function()
    it("is made and wrapped once with the header: secure, both edges, always on the press, hidden", function()
      Load()
      assert.equal("SofaboundRing_Use", Ring.USE_NAME)
      assert.is_true(Use().protected)
      assert.same({ "AnyDown", "AnyUp" }, Use().registeredClicks)
      assert.is_true(Use():GetAttribute("useOnKeyDown"))
      assert.equal(0, Use():GetAlpha())
      assert.is_false(Use():IsMouseEnabled())
      assert.is_nil(Use().scripts.OnGamePadStick)
      assert.is_nil(Use().scripts.OnGamePadButtonDown)
      local wraps = 0
      for _, wrap in ipairs(wow.wraps) do
        if wrap.frame == Use() then
          wraps = wraps + 1
          assert.same({ "OnClick", Header(), Ring.USE_SNIPPET }, { wrap.script, wrap.header, wrap.pre })
        end
      end
      assert.equal(1, wraps)
    end)

    it("does nothing without a Press A session, whoever clicks it", function()
      Load({ flick = true })
      AimAt(2)
      Use():Click("LeftButton", true)
      Tap()
      Use():Click("LeftButton", true)
      Use():Click("LeftButton", false)
      assert.is_true(ring:IsOpen())
      assert.same({}, Used())
      AssertNoAction()
    end)

    InAndOutOfCombat("its name taken: nothing is wrapped and the session works as Flick", function(combat)
      Load({ taken = { "SofaboundRing_Use" }, bars = true })
      for _, wrap in ipairs(wow.wraps) do assert.are_not.equal(Use(), wrap.frame) end
      assert.is_nil(Use().scripts.PostClick)
      wow.inCombat = combat
      Tap()
      assert.is_false(Ring.IsPressOpen())
      assert.same(Keys({}), Bound())
      assert.equal("1", wow.cvars[CVAR])
      Push(2, "RIGHT")
      LetGo("RIGHT")
      assert.same({ { "spell", 2, false } }, Used())
      AssertEnded()
    end)
  end)

  describe("bindings (AC3, AC8)", function()
    for _, watched in ipairs({ false, true }) do
      local bars = watched or nil
      InAndOutOfCombat("Press A binds A, B and the stick, bars watched = " .. tostring(watched), function(combat)
        Load({ bars = bars })
        wow.inCombat = combat
        Tap()
        assert.is_true(Ring.IsPressOpen())
        assert.same(Keys({ PAD1 = "SofaboundRing_Use", PAD2 = "SofaboundRing1_Close" }), Bound())
        Push(2, "RIGHT")
        assert.is_true(Press("PAD2"))
        assert.same({}, Used())
        AssertEnded()
      end)

      InAndOutOfCombat("Flick never binds A, and B only while the bars aren't watched, watched = "
        .. tostring(watched), function(combat)
        Load({ flick = true, bars = bars })
        wow.inCombat = combat
        Tap()
        assert.is_false(Ring.IsPressOpen())
        assert.same(Keys({ PAD2 = not watched and "SofaboundRing1_Close" or nil }), Bound())
        Push(2, "RIGHT")
        LetGo("RIGHT")
        assert.same({ { "spell", 2, false } }, Used())
      end)
    end

    it("the display's OnShow already sees the mode", function()
      Load()
      local seen
      ring.frame:HookScript("OnShow", function() seen = Ring.IsPressOpen() end)
      Tap()
      assert.is_true(seen)
    end)
  end)

  describe("using the lit slice (AC5)", function()
    -- { slice, the attribute and value set, what the secure action recorded (nil: PostClick's kinds) }
    local KINDS = {
      { { kind = "item", id = 111 }, "item", "item:111", "item" },
      { { kind = "spell", id = 222 }, "spell", 222, "spell" },
      { { kind = "toy", id = TOY }, "toy", TOY, "toy" },
      { { kind = "macro", id = "account:Heal" }, "macro", "Heal", "macro" }, -- by name
      { { kind = "macro", id = "account:Bow" }, "macro", 1, "macro" }, -- by index: the name is in both lists
      { { kind = "pet", id = PET }, "pet-guid", "BattlePet-0-B" },
      { { kind = "mount", id = MOUNT }, "mount-id", MOUNT },
      { { kind = "emote", id = "DANCE" }, "emote-token", "DANCE" },
    }
    local SLICES = {}
    for i, kind in ipairs(KINDS) do SLICES[i] = kind[1] end
    local DIRS = { "UP", "UP", "RIGHT", "RIGHT", "DOWN", "DOWN", "LEFT", "LEFT" }

    for _, onPress in ipairs({ true, false }) do
      InAndOutOfCombat("each kind once, on the press only, ActionButtonUseKeyDown = " .. tostring(onPress),
        function(combat)
        Load({ slices = SLICES })
        wow.actionButtonUseKeyDown = onPress
        wow.inCombat = combat
        local want = {}
        for slot, kind in ipairs(KINDS) do
          Tap()
          Push(slot, DIRS[slot])
          LetGo(DIRS[slot])
          assert.is_true(ring:IsOpen())
          assert.is_true(Key("PAD1", true))
          if kind[4] then want[#want + 1] = { kind[4], kind[3], true } end
          assert.same(want, Used())
          AssertEnded()
          -- Only this slice's value is on the button.
          for _, name in ipairs(ACTION_ATTRS) do
            local value
            if name == kind[2] then value = kind[3] elseif name == "type" then value = kind[4] end
            assert.equal(value, Use():GetAttribute(name), kind[1].kind .. " " .. name)
          end
          -- The release: unbound, and nothing even if the client sent it to the button.
          assert.is_false(Key("PAD1", false))
          Use():Click("LeftButton", false)
          AssertNoAction()
          assert.same(want, Used())
        end
        -- Nor does PostClick act on a release with a pet still picked: that would dismiss it.
        Tap()
        Push(6, DIRS[6])
        Key("PAD1", true)
        assert.equal("BattlePet-0-B", Use():GetAttribute("pet-guid"))
        Use().scripts.PostClick(Use(), "LeftButton", false)
        assert.equal(combat and 0 or 2, #wow.petSummons)
        assert.equal(combat and 0 or 1, #wow.mountSummons)
        assert.equal(0, #wow.dismounts)
        assert.equal(1, #wow.emotePerforms)
      end)
    end

    it("in combat, the mount being ridden is dismounted", function()
      Load({ slices = { { kind = "mount", id = MOUNT } } })
      wow.mounts[MOUNT].isActive = true
      wow.inCombat = true
      Tap()
      Push(1, "UP")
      Press("PAD1")
      assert.equal(1, #wow.dismounts)
      assert.same({}, wow.mountSummons)
    end)

    InAndOutOfCombat("a cancelled press leaves no value from an earlier slice", function(combat)
      Load({ slices = SLICES })
      wow.inCombat = combat
      for slot in ipairs(KINDS) do
        Tap()
        Push(slot, DIRS[slot])
        Press("PAD1")
        local used, emotes = #wow.secureActions, #wow.emotePerforms
        Center()
        Tap()
        Key("PAD1", true)
        AssertNoAction()
        assert.equal(used, #wow.secureActions)
        assert.equal(emotes, #wow.emotePerforms)
        Press("PAD2")
      end
    end)

    InAndOutOfCombat("a missing macro and an unowned pet close the ring and run nothing", function(combat)
      Load({ slices = { { kind = "macro", id = "account:Gone" }, { kind = "pet", id = 41 } } })
      wow.inCombat = combat
      for slot, dir in ipairs({ "UP", "RIGHT" }) do
        Tap()
        Push(slot, dir)
        assert.is_true(Press("PAD1"))
        AssertEnded()
        AssertNoAction()
      end
      assert.same({}, Used())
      assert.same({}, wow.petSummons)
    end)
  end)

  describe("what's lit is what A uses (AC4, AC6)", function()
    local function Lit()
      local display = ring.display
      return (display.style == "flyout" and display.flyout or display).selected
    end
    local STATES = {
      { "nothing pushed", nil, function() end, nil },
      { "held", nil, function() Push(3, "RIGHT") end, 3 },
      { "let go", nil, function() Push(3, "RIGHT") LetGo("RIGHT") end, 3 },
      { "a weak reading at the push, let go", nil, function()
        Stick(0.2, 0)
        Down("RIGHT")
        LetGo("RIGHT")
      end, 3 },
      { "moved by a second push, held", nil, function() Push(3, "RIGHT") LetGo("RIGHT") Push(1, "UP") end, 1 },
      { "moved by a second push, let go", nil, function()
        Push(3, "RIGHT")
        LetGo("RIGHT")
        Push(1, "UP")
        LetGo("UP")
      end, 1 },
      { "lit, then the stick moved without a stick key", nil, function()
        Push(3, "RIGHT")
        LetGo("RIGHT")
        AimAt(1, 0.6)
      end, 3 },
      { "a diagonal, one key let go", nil, function()
        Push(2, "UP")
        Down("RIGHT")
        Stick(0.43, 0.43)
        Up("UP")
      end, 2 },
      { "a diagonal, let go", nil, function()
        Push(2, "UP")
        Down("RIGHT")
        Stick(0.43, 0.43)
        Up("UP")
        LetGo("RIGHT")
      end, 2 },
      { "a roll from up to right, let go", nil, function()
        Push(1, "UP")
        Push(1.7, "RIGHT")
        AimAt(2.4)
        Up("UP")
        LetGo("RIGHT")
      end, 3 },
      { "a release sent as a DOWN", nil, function()
        Push(3, "RIGHT")
        Center()
        Down("RIGHT")
      end, 3 },
      { "an empty slot, held", nil, function() Push(7, "LEFT") end, nil },
      { "an empty slot, let go", nil, function() Push(7, "LEFT") LetGo("LEFT") end, nil },
      { "lit, then an empty slot held", nil, function() Push(3, "RIGHT") LetGo("RIGHT") Push(7, "LEFT") end, nil },
      { "lit, then an empty slot let go", nil, function()
        Push(3, "RIGHT")
        LetGo("RIGHT")
        Push(7, "LEFT")
        LetGo("LEFT")
      end, nil },
      { "pushed before opening, held", function() AimAt(3) end, function() end, 3 },
      { "pushed before opening, let go", function() AimAt(3) end, function() LetGo("RIGHT") end, nil },
      { "a diagonal pushed before opening, let go one key at a time", function() AimAt(2) end, function()
        Stick(0.43, 0.43)
        Up("UP")
        LetGo("RIGHT")
      end, nil },
      { "pushed before opening, rolled and let go", function() AimAt(1) end, function()
        Push(2, "RIGHT")
        AimAt(3)
        Up("UP")
        LetGo("RIGHT")
      end, 3 },
      { "the flick names taken, held", nil, function() AimAt(3) end, 3, FLICK_NAMES },
      { "the flick names taken, let go", nil, function() AimAt(3) Center() end, nil, FLICK_NAMES },
    }
    for _, style in ipairs({ "ring", "flyout" }) do
      for _, state in ipairs(STATES) do
        InAndOutOfCombat(style .. ": " .. state[1], function(combat)
          Load({ style = style, taken = state[5] })
          assert.equal(style, ring.display.style)
          wow.inCombat = combat
          if state[2] then state[2]() end
          Tap()
          state[3]()
          Frames()
          assert.is_true(ring:IsOpen())
          assert.same({}, Used()) -- letting go uses nothing
          assert.equal(state[4], Lit())
          local aimed = ns.RingDisplay.AimedSlot()
          if aimed and aimed > #FIVE then aimed = nil end
          assert.equal(state[4], aimed)
          assert.is_true(Key("PAD1", true))
          assert.same(state[4] and { { "spell", state[4], true } } or {}, Used())
          assert.equal(state[4] == nil, ring:IsOpen())
        end)
      end
    end

    it("a flyout's tooltip stays up after the stick is let go, until the flyout closes", function()
      Load({ style = "flyout", slices = { { kind = "emote", id = "DANCE" } } })
      local tip = wow.MakeGameTooltip()
      Tap()
      Push(1, "UP")
      Frames()
      assert.is_true(tip.raw:IsVisible())
      local text = tip.text
      assert.is_string(text)
      LetGo("UP")
      Frames()
      assert.is_true(tip.raw:IsVisible())
      assert.equal(text, tip.text)
      Press("PAD2")
      assert.is_false(tip.raw:IsVisible())
    end)

    it("combat starting and ending keeps the lit slice", function()
      Load()
      Tap()
      Push(3, "RIGHT")
      LetGo("RIGHT")
      wow.FireEvent("PLAYER_REGEN_DISABLED")
      wow.inCombat = true
      Frames()
      assert.equal(3, Lit())
      wow.inCombat = false
      wow.FireEvent("PLAYER_REGEN_ENABLED")
      Frames()
      assert.equal(3, Lit())
    end)
  end)

  describe("A with nothing to use leaves the ring open (AC7)", function()
    for _, slot in ipairs({ 0, 7 }) do
      InAndOutOfCombat(slot == 0 and "nothing lit" or "an empty slot", function(combat)
        Load()
        wow.inCombat = combat
        Tap()
        Frames()
        if slot == 7 then Push(7, "LEFT") end
        for _ = 1, 3 do assert.is_true(Press("PAD1")) end
        Frames(60)
        assert.is_true(ring:IsOpen())
        assert.same({}, Used())
        Center()
        if not combat then
          Press("PAD3") -- X still closes it (spec 023)
          AssertEnded()
        end
      end)
    end
  end)

  describe("the press that opened the ring (AC10)", function()
    for _, watched in ipairs({ false, true }) do
      InAndOutOfCombat("from A and from B, bars watched = " .. tostring(watched), function(combat)
        Load({ bars = watched or nil })
        wow.inCombat = combat
        for _, key in ipairs({ "PAD1", "PAD2" }) do
          wow.secureActions = {}
          AimAt(3) -- a use would show
          wow.SetKeyDown(key, true)
          Tap()
          Frames()
          Key(key, false)
          Frames()
          assert.is_true(ring:IsOpen(), key)
          assert.same({}, Used())
          assert.is_true(Press(key))
          assert.same(key == "PAD1" and { { "spell", 3, true } } or {}, Used())
          AssertEnded()
        end
      end)
    end
  end)

  describe("every close path clears A, B, the stick keys and the lit slot (AC9)", function()
    local paths = {
      { "use by A", function() Press("PAD1") end, true },
      { "B", function() Press("PAD2") end, true },
      { "close button", function() wow.RunClickCommand("SofaboundRing1_Close LeftButton true") end, true },
      { "second tap, centered", function() Center() Tap() end, true },
      { "second tap, aimed", function() Tap() end, true },
      { "state driver", function() wow.SetMacroConditions({ ["@player"] = { dead = true } }) end, true },
      { "a watched press", function()
        wow.SetGamepadActiveBar("Right")
        wow.SetGamepadKey("PAD3", true)
        wow.SetGamepadKey("PAD3", false)
      end, true, true },
      { "X", function() Press("PAD3") end },
      { "CloseAll", function() assert.is_true(Ring.CloseAll()) end },
      { "SetSlices", function() assert.is_true(ring:SetSlices(FIVE)) end },
      { "Close", function() assert.is_true(ring:Close()) end },
      { "Retire", function() assert.is_true(ring:Retire()) end },
      { "rings turned off", function() assert.is_true(wow.SetSetting(ns, "rings.enabled", false)) end },
    }
    for _, path in ipairs(paths) do
      for _, combat in ipairs(path[3] and { false, true } or { false }) do
        it(path[1] .. ", combat = " .. tostring(combat), function()
          Load({ bars = path[4] })
          wow.inCombat = combat
          Tap()
          Frames(1)
          Push(3, "RIGHT") -- marked and aimed
          assert.equal(3, Ring.GetFlickAim())
          assert.equal("1", wow.cvars[CVAR])
          path[2]()
          AssertEnded()
          assert.is_nil(Ring.GetFlickAim())
        end)
      end
    end

    InAndOutOfCombat("opening another ring starts it with nothing lit", function(combat)
      Load()
      wow.inCombat = combat
      Tap()
      Push(1, "UP")
      LetGo("UP")
      Tap("SofaboundRing2")
      assert.is_false(ring:IsOpen())
      assert.is_true(Ring.IsPressOpen())
      assert.is_nil(Ring.GetFlickAim())
      assert.equal("SofaboundRing2_Close", Bound().PAD2)
      Press("PAD1")
      assert.same({}, Used())
      Push(1, "UP")
      Press("PAD1")
      assert.same({ { "spell", 301, true } }, Used())
      AssertEnded()
    end)
  end)

  describe("a second tap only closes the ring (AC2)", function()
    -- The seven kinds; slot 8 is empty.
    local SLICES = { { kind = "item", id = 111 }, { kind = "spell", id = 222 }, { kind = "toy", id = TOY },
      { kind = "macro", id = "account:Heal" }, { kind = "pet", id = PET }, { kind = "mount", id = MOUNT },
      { kind = "emote", id = "DANCE" } }
    local DIRS = { "UP", "UP", "RIGHT", "RIGHT", "DOWN", "DOWN", "LEFT", "LEFT" }

    -- One tap of the ring's macro, by /click or through a watched bar button.
    local function TapVia(watched, fn)
      if not watched then
        Tap()
        if fn then fn() end
        return
      end
      wow.SetGamepadActiveBar("Left")
      wow.SetGamepadKey("PADDUP", true)
      if fn then fn() end -- the press alone did it
      wow.SetGamepadKey("PADDUP", false)
      Frames(5)
    end

    for _, flick in ipairs({ true, false }) do
      for _, style in ipairs({ "ring", "flyout" }) do
        for _, watched in ipairs({ false, true }) do
          InAndOutOfCombat(("%s, %s, bars watched = %s"):format(flick and "Flick" or "Press A", style,
            tostring(watched)), function(combat)
            Load({ flick = flick, style = style, bars = watched or nil, slices = SLICES })
            assert.equal(style, ring.display.style)
            wow.mounts[MOUNT].isActive = true -- a use in combat would dismount
            if watched then bar.buttons.Left.Left[2].macro = { "/click SofaboundRing1" } end
            local opens, reds = 0, {}
            ring.frame:HookScript("OnShow", function() opens = opens + 1 end)
            ns.RingBarActions.ShowError = function(text) reds[#reds + 1] = text end
            wow.inCombat = combat
            local expected = 0
            local function Check(label, aim)
              Center()
              TapVia(watched)
              expected = expected + 1
              assert.is_true(ring:IsOpen(), label)
              assert.equal(not flick, Ring.IsPressOpen())
              aim()
              Frames(1)
              assert.is_true(ring:IsOpen(), label)
              TapVia(watched, AssertEnded)
              AssertEnded()
              assert.equal(expected, opens, label) -- nor did the press reopen it
              AssertNoAction(ring.button)
              AssertNoAction()
              for _, name in ipairs(FLICK_NAMES) do AssertNoAction(_G[name]) end
              for _, dir in ipairs({ "UP", "RIGHT", "DOWN", "LEFT" }) do assert.is_false(Up(dir)) end
            end
            Check("centered", function() end)
            for slot, dir in ipairs(DIRS) do
              Check("held " .. slot, function() AimAt(slot) end)
              Check("pushed " .. slot, function() Push(slot, dir) end)
              if not flick then
                Check("let go " .. slot, function()
                  Push(slot, dir)
                  LetGo(dir)
                  assert.equal(SLICES[slot] and slot, Ring.GetFlickAim())
                end)
              end
            end
            assert.same({}, Used())
            assert.same({}, wow.petSummons)
            assert.same({}, wow.mountSummons)
            assert.same({}, wow.dismounts)
            assert.same({}, wow.emotePerforms)
            assert.same({}, reds)
          end)
        end
      end

      InAndOutOfCombat("another ring's button still switches, and the next tap on the first opens it again, flick = "
        .. tostring(flick), function(combat)
        Load({ flick = flick })
        wow.inCombat = combat
        for _ = 1, 2 do
          Tap()
          Push(1, "UP")
          assert.same({ true, false }, { ring:IsOpen(), ns.Rings.Get("2"):IsOpen() })
          Tap("SofaboundRing2")
          assert.same({ false, true }, { ring:IsOpen(), ns.Rings.Get("2"):IsOpen() })
        end
        Tap("SofaboundRing2")
        AssertEnded()
        assert.same({}, Used())
      end)
    end
  end)

  describe("the mode changed while a ring is open", function()
    it("Press A to Flick, and back: the open ring keeps its mode, the next one has the new mode", function()
      Load()
      Tap()
      assert.is_true(wow.SetSetting(ns, "ringFlick", true))
      assert.is_true(Ring.IsPressOpen())
      Push(2, "RIGHT")
      LetGo("RIGHT")
      assert.is_true(ring:IsOpen())
      Press("PAD1")
      assert.same({ { "spell", 2, true } }, Used())
      Tap()
      assert.is_false(Ring.IsPressOpen())
      assert.is_nil(Bound().PAD1)
      assert.is_true(wow.SetSetting(ns, "ringFlick", false))
      assert.is_false(Ring.IsPressOpen())
      Push(3, "RIGHT")
      LetGo("RIGHT")
      assert.same({ { "spell", 2, true }, { "spell", 3, false } }, Used())
      Tap()
      assert.is_true(Ring.IsPressOpen())
    end)

    it("Ring.SetPressEnabled does nothing in combat; the reads are false with no header", function()
      local fresh = wow.LoadAddon().Ring
      assert.is_false(fresh.IsPressEnabled())
      assert.is_false(fresh.IsPressOpen())
      Load()
      wow.inCombat = true
      assert.is_false(Ring.SetPressEnabled(false))
      assert.is_true(Ring.IsPressEnabled())
    end)
  end)

  InAndOutOfCombat("with Blizzard's SecureHandlers.lua: lit, used, cancelled and closed", function(combat)
    if not wow.HasBlizzardUI() then return pending(wow.BLIZZARD_UI_MISSING) end
    Load({ real = true, slices = { { kind = "spell", id = 1 }, { kind = "macro", id = "account:Heal" },
      { kind = "emote", id = "DANCE" } } })
    wow.inCombat = combat
    wow.SetKeyDown("PAD1", true)
    Tap()
    Key("PAD1", false) -- the opening press's release
    Press("PAD1") -- nothing lit
    assert.is_true(ring:IsOpen())
    for slot, dir in ipairs({ "UP", "RIGHT", "RIGHT" }) do
      if not ring:IsOpen() then Tap() end
      Push(slot, dir)
      LetGo(dir)
      Press("PAD1")
      AssertEnded()
    end
    assert.same({ { "spell", 1, true }, { "macro", "Heal", true } }, Used())
    assert.equal(1, #wow.emotePerforms)
    Tap()
    Push(1, "UP")
    Press("PAD2")
    AssertEnded()
    assert.equal(2, #wow.secureActions)
  end)
end)
