-- Watching Blizzard's gamepad bar buttons (spec 023 item 7, AC30). These tests use the real Ring,
-- Rings and RingBarWatch modules, the keys' bindings and the wrapped clicks. Most run twice: with the
-- stub's SecureHandlerWrapScript, and with the one in the export's SecureHandlers.lua. Taint isn't
-- modeled, so only an in-game test can rule it out.
local wow = require("tests.wow_stubs")

local STICK = 2
local BARS = { "Top", "Left", "Right", "Bottom" }
local KEYS = { "PADDLEFT", "PADDUP", "PADDRIGHT", "PADDDOWN", "PAD3", "PAD4", "PAD2", "PAD1" }
local METHODS = { GetScript = true, IsProtected = true, HasAccessConstraints = true, HasAnyForbiddenAspects = true }
-- The four top bar clicks that Blizzard replaces, by key.
local SPECIAL = { PAD3 = "interact", PAD4 = "inspect", PAD2 = "back", PAD1 = "jump" }

local ns, Ring, Rings, bar

-- The reviewed code for Blizzard's buttons, written out so a change to Ring.BAR_PRE_SNIPPET or
-- Ring.BAR_POST_SNIPPET can't change what the wraps are compared with. Review any change against spec
-- 023, then update these copies.
local PRE_BODY = [=[
if down ~= true or not owner:GetAttribute("bars-watched") or not owner:GetAttribute("opener-index") then return end
return nil, owner:GetAttribute("session")
]=]
local POST_BODY = [=[
if owner:GetAttribute("opener-index") and owner:GetAttribute("session") == message then
  owner:RunAttribute("_ring-closeall")
end
]=]

local function Slices(first) return { { kind = "item", id = first }, { kind = "spell", id = first + 1 } } end
local function Watched() return Ring.GetHeader():GetAttribute("bars-watched") == true end
local function InSession() return Ring.GetHeader():GetAttribute("opener-index") ~= nil end
local function Bound(key)
  local keys = wow.overrideBindings[Ring.GetHeader()]
  return keys ~= nil and keys[key] ~= nil
end
local function Macro(id) return "/click SofaboundRing" .. id end
local function Frame(n) for _ = 1, n or 1 do wow.AdvanceTime(0.01) end end
local function EnterCombat()
  wow.FireEvent("PLAYER_REGEN_DISABLED")
  wow.inCombat = true
end
local function LeaveCombat()
  wow.inCombat = false
  wow.FireEvent("PLAYER_REGEN_ENABLED")
end
local function SetCombat(inCombat)
  if inCombat then EnterCombat() end
end

-- The 32 real buttons, in order, with their bar and key.
local function Buttons()
  local list = {}
  for _, name in ipairs(BARS) do
    for index, key in ipairs(KEYS) do
      local side = index > 4 and "Right" or "Left"
      list[#list + 1] = { raw = bar.buttons[name][side][(index - 1) % 4 + 1], bar = name, key = key,
        special = name == "Top" and SPECIAL[key] or nil }
    end
  end
  return list
end
local function Button(barName, key)
  for _, entry in ipairs(Buttons()) do
    if entry.bar == barName and entry.key == key then return entry.raw end
  end
end

-- Wraps made on Blizzard's buttons, by button. Each must have exactly the reviewed code.
local function BarWraps()
  local wraps, total = {}, 0
  for _, wrap in ipairs(wow.wraps) do
    if bar.proxies[wrap.frame] then
      wraps[wrap.frame] = (wraps[wrap.frame] or 0) + 1
      total = total + 1
      assert.same({ "OnClick", PRE_BODY, POST_BODY }, { wrap.script, wrap.pre, wrap.post })
      assert.equal(Ring.GetHeader(), wrap.header)
    end
  end
  return wraps, total
end

-- Loads the addon next to Blizzard's bars. `o`: style, real, enabled, rings (default: 1, 2 and an
-- empty 3), cvarsLoaded, first (Blizzard's VARIABLES_LOADED handler runs before ours), before (runs
-- before the files load), noBars and combat (in combat at ADDON_LOADED).
local function Load(o)
  o = o or {}
  local list = o.rings or { { id = "1", slices = Slices(111) }, { id = "2", slices = Slices(221) },
    { id = "Empty", slices = {} } }
  ns = wow.LoadAddon({
    savedVariables = {
      SofaboundDB = { rings = { style = o.style or "ring", enabled = o.enabled } },
      SofaboundCharDB = { rings = { list = list } },
    },
    beforeLoad = function()
      wow.cvarsLoaded = o.cvarsLoaded or false
      if not o.noBars then bar = wow.MakeGamepadActionBar() end
      if o.first and not o.noBars then wow.AddGamepadClicks() end
      if o.real then assert(wow.UseRealSecureHandlers()) end
      if o.before then o.before() end
    end,
  })
  Ring, Rings = ns.Ring, ns.Rings
  if not o.first and not o.noBars then wow.AddGamepadClicks() end
  if o.combat then wow.inCombat = true end
  wow.FireEvent("ADDON_LOADED", "Sofabound")
  wow.SetStick(STICK, 0, 0)
end

local function FinishLoading()
  wow.FireEvent("VARIABLES_LOADED")
  wow.FireEvent("PLAYER_ENTERING_WORLD", true, false)
  wow.FireEvent("SETTINGS_LOADED")
  wow.AdvanceTime(0)
end

local function Start(o)
  Load(o)
  FinishLoading()
  bar.isOpen = InSession
  wow.chat = {} -- without the login message
end

-- Presses or releases `key` with the triggers for `barName` held.
local function Key(barName, key, down)
  wow.SetGamepadActiveBar(barName)
  wow.SetGamepadKey(key, down)
end
local function Press(barName, key)
  Key(barName, key, true)
  Key(barName, key, false)
end
local function Names()
  local names = {}
  for i, action in ipairs(bar.actions) do names[i] = action.name end
  return names
end

-- The macros stay on these buttons: rings 1, 2 and the empty ring, on the LT bar.
local function PlaceMacros()
  Button("Left", "PADDUP").macro = { Macro("1") }
  Button("Left", "PADDDOWN").macro = { Macro("2") }
  Button("Left", "PADDLEFT").macro = { Macro("Empty") }
end
local function Open(id, barName)
  local button = Button(barName or "Left", id == "2" and "PADDDOWN" or "PADDUP")
  button.macro = { Macro(id or "1") }
  Press(barName or "Left", id == "2" and "PADDDOWN" or "PADDUP")
  assert.is_true(Rings.Get(id or "1"):IsOpen())
  bar.actions, bar.clicks = {}, {}
end
local function Closed()
  assert.is_false(InSession())
  for _, ring in ipairs(Rings.All()) do
    assert.is_false(ring:IsOpen())
    assert.is_false(ring.button:GetAttribute("open") == true)
  end
  for _, key in ipairs({ "PAD2", "PADLSHOULDER", "PADRSHOULDER" }) do assert.is_false(Bound(key), key) end
end

-- Nothing that insecure code must not do to Blizzard's bars, or in combat, happened.
local function CheckClean(allowErrors)
  assert.same({}, wow.blocked)
  if not allowErrors then assert.same({}, wow.errors) end
  if bar then
    assert.same({}, wow.GamepadActionBarProblems())
    for _, call in ipairs(bar.widgetCalls) do
      assert.is_true(METHODS[call.method], call.method)
      assert.is_false(call.inCombat)
    end
  end
  for _, call in ipairs(wow.overrideCalls) do assert.is_true(call.secure) end
end

for _, real in ipairs({ false, true }) do
  local using = real and " (Blizzard's SecureHandlers.lua)" or ""
  -- it(), except that with the real file it needs the export.
  local function test(name, fn)
    it(name, function()
      if real and not wow.HasBlizzardUI() then return pending(wow.BLIZZARD_UI_MISSING) end
      fn()
      CheckClean()
    end)
  end

  for _, style in ipairs({ "ring", "flyout" }) do
    for _, inCombat in ipairs({ false, true }) do
      describe("watched buttons, " .. style .. " style, " .. (inCombat and "in" or "out of") .. " combat"
        .. using .. " (spec 023 AC30)", function()
        local function Begin(o)
          o = o or {}
          o.style, o.real = style, real
          Start(o)
          if not o.regression then assert.is_true(Watched()) end
          PlaceMacros()
          SetCombat(inCombat)
        end

        -- Regression tests, which also run on the old code. There, B went to the close button, so its
        -- first press was lost.
        test("LT+B uses its skill once on the first press, and the ring closes after it", function()
          Begin({ regression = true })
          Open()
          Key("Left", "PAD2", true)
          assert.equal(1, #bar.actions)
          assert.same({ "action", true, inCombat, true },
            { bar.actions[1].name, bar.actions[1].down, bar.actions[1].inCombat, bar.actions[1].isOpen })
          assert.equal(Button("Left", "PAD2"), bar.actions[1].frame)
          Closed()
          Key("Left", "PAD2", false)
          Frame(5)
          assert.equal(1, #bar.actions)
          assert.equal(2, #bar.clicks)
          Closed()
        end)

        test("B without a trigger runs Back once, on the press, and closes the ring after it", function()
          Begin({ regression = true })
          Open()
          Key("Top", "PAD2", true)
          Closed()
          Key("Top", "PAD2", false)
          assert.same({ "back" }, Names())
          assert.is_true(bar.actions[1].isOpen)
        end)

        test("a press on each of the 32 closes the ring once, after Blizzard's click; a release doesn't", function()
          Begin()
          for _, entry in ipairs(Buttons()) do entry.raw.macro = nil end
          local header = Ring.GetHeader()
          local ring = Rings.Get("1")
          local hides = 0
          ring.frame:HookScript("OnHide", function() hides = hides + 1 end)
          for i, entry in ipairs(Buttons()) do
            local label = entry.bar .. " " .. entry.key
            wow.RunClickCommand(ring.names.button)
            assert.is_true(ring:IsOpen(), label)
            bar.actions, bar.clicks = {}, {}
            local session, clears = header:GetAttribute("session"), 0
            entry.raw:Click("LeftButton", false) -- a release on its own
            assert.is_true(ring:IsOpen(), label)
            bar.actions, bar.clicks = {}, {}
            wow.overrideCalls = {}
            Key(entry.bar, entry.key, true)
            Closed()
            Key(entry.bar, entry.key, false)
            for _, call in ipairs(wow.overrideCalls) do
              if call.kind == "clear" then clears = clears + 1 end
            end
            assert.same({ i, 1, session }, { hides, clears, header:GetAttribute("session") }, label)
            -- Blizzard's click got the press and the release, unchanged, while the ring was still open.
            assert.same({ { frame = entry.raw, n = 2, "LeftButton", true },
              { frame = entry.raw, n = 2, "LeftButton", false } }, bar.clicks, label)
            local expected = ({ jump = { true, false }, interact = { false }, inspect = { false } })[entry.special]
              or { true }
            assert.equal(#expected, #bar.actions, label)
            for n, down in ipairs(expected) do
              assert.same({ entry.special or "action", down, down },
                { bar.actions[n].name, bar.actions[n].down, bar.actions[n].isOpen }, label)
            end
          end
        end)

        test("with no ring open, every press and release only runs Blizzard's click", function()
          Begin()
          local runs = 0
          local header = Ring.GetHeader()
          local set = header.SetAttribute
          header.SetAttribute = function(...)
            runs = runs + 1
            return set(...)
          end
          for _, entry in ipairs(Buttons()) do
            entry.raw.macro = nil
            bar.clicks = {}
            Press(entry.bar, entry.key)
            assert.equal(2, #bar.clicks)
            -- Any button and extra arguments, as the client might pass them.
            entry.raw.scripts.OnClick(entry.raw, "Button4", true, "extra", nil, 5)
            entry.raw.scripts.OnClick(entry.raw, "RightButton", false, nil)
            assert.same({ frame = entry.raw, n = 5, "Button4", true, "extra", nil, 5 }, bar.clicks[3])
            assert.same({ frame = entry.raw, n = 3, "RightButton", false }, bar.clicks[4])
            assert.equal(0, select("#", entry.raw.scripts.OnClick(entry.raw, "LeftButton", true)))
          end
          assert.equal(0, runs) -- the snippets write nothing
          assert.same({}, wow.overrideCalls)
          Closed()
        end)

        test("with a ring open, the click's button and extra arguments reach Blizzard unchanged", function()
          Begin()
          for _, mouse in ipairs({ "LeftButton", "RightButton", "Button4" }) do
            Open()
            local raw = Button("Right", "PAD3")
            raw.scripts.OnClick(raw, mouse, true, "extra", nil, 5)
            assert.same({ { frame = raw, n = 5, mouse, true, "extra", nil, 5 } }, bar.clicks)
            Closed()
          end
        end)

        test("the opening press and its release leave the ring open, on every bar", function()
          Begin()
          for _, name in ipairs(BARS) do
            local button = Button(name, "PADDUP")
            button.macro = { Macro("1") }
            Press(name, "PADDUP")
            Frame(3)
            assert.is_true(Rings.Get("1"):IsOpen(), name)
            Press(name, "PADDUP") -- centered: closes it
            Closed()
          end
        end)

        for _, name in ipairs(BARS) do
          test("the second tap works once from the " .. name .. " bar: aimed, centered and on an empty slot", function()
            Begin()
            local button = Rings.Get("1").button
            local opens = 0
            Rings.Get("1").frame:HookScript("OnShow", function() opens = opens + 1 end)
            for n, case in ipairs({
              { 0, 1, "item", "item:111" }, { 0.7, 0.7, "spell", 112 }, { 0, 0 }, { 0, -1 }, { -1, 0 },
            }) do
              Open("1", name)
              -- The triggers are let go and pressed again between the taps.
              wow.SetGamepadActiveBar("Top")
              Frame(3)
              assert.is_true(Rings.Get("1"):IsOpen())
              wow.secureActions = {}
              wow.SetStick(STICK, case[1], case[2])
              Key(name, "PADDUP", true)
              Closed()
              Key(name, "PADDUP", false)
              Frame(5)
              Closed()
              assert.equal(case[3] and 1 or 0, #wow.secureActions)
              if case[3] then
                local used = wow.secureActions[1]
                assert.same({ case[3], case[4], inCombat }, { used.type, used.value, used.inCombat })
              end
              assert.same({ case[3], case[4] }, { button:GetAttribute("type"),
                case[3] and button:GetAttribute(case[3]) or nil })
              assert.same({ "macro" }, Names())
              assert.equal(n, opens)
              wow.SetStick(STICK, 0, 0)
            end
          end)
        end

        test("with B as a ring's own button, B opens it, and its second tap uses the entry", function()
          Begin()
          Button("Left", "PAD2").macro = { Macro("1") }
          Press("Left", "PAD2")
          Frame(3)
          assert.is_true(Rings.Get("1"):IsOpen())
          wow.SetStick(STICK, 0, 1)
          wow.secureActions = {}
          Key("Left", "PAD2", true)
          Closed()
          Key("Left", "PAD2", false)
          Frame(5)
          Closed()
          assert.equal(1, #wow.secureActions)
        end)

        test("a press that opens another ring leaves it open, and the next press closes it", function()
          Begin()
          Open("1")
          Key("Left", "PADDDOWN", true)
          Frame(3)
          assert.same({ false, true }, { Rings.Get("1"):IsOpen(), Rings.Get("2"):IsOpen() })
          Key("Left", "PADDDOWN", false)
          Frame(3)
          assert.is_true(Rings.Get("2"):IsOpen())
          assert.is_false(Bound("PAD2"))
          assert.is_false(Bound("PADLSHOULDER")) -- spec 025: a ring never binds the bumpers
          assert.is_false(Bound("PADRSHOULDER"))
          Press("Right", "PAD2")
          Closed()
        end)

        test("a click that closes and reopens the same ring leaves the new session open", function()
          Begin()
          local button = Button("Right", "PAD1")
          -- Two taps; the close button, then a tap; and another ring, then this one.
          for _, macro in ipairs({ { Macro("1"), Macro("1") }, { Macro("1") .. "_Close", Macro("1") },
            { Macro("2"), Macro("1") } }) do
            Open("1")
            local session = Ring.GetHeader():GetAttribute("session")
            local opener = Ring.GetHeader():GetAttribute("opener-index")
            button.macro = macro
            Press("Right", "PAD1")
            assert.is_true(Rings.Get("1"):IsOpen())
            assert.equal(opener, Ring.GetHeader():GetAttribute("opener-index"))
            assert.is_true(session < Ring.GetHeader():GetAttribute("session"))
            Press("Bottom", "PAD3")
            Closed()
          end
        end)

        test("a click that opens and closes a ring leaves it closed", function()
          Begin()
          Button("Right", "PAD1").macro = { Macro("1"), Macro("1") }
          Press("Right", "PAD1")
          Closed()
        end)

        test("the macro of a missing or retired ring closes the open one", function()
          Begin()
          if not inCombat then
            local ring = Rings.Get("2")
            ring:Retire()
            Press("Left", "PADDDOWN")
            Closed()
          end
          Open("1")
          local button = Button("Right", "PAD1")
          button.macro = { Macro("None") }
          if inCombat then button.macro = { Macro("Empty") } end
          Press("Right", "PAD1")
          Closed()
          assert.equal(inCombat and 1 or 0, #wow.chat) -- the empty ring's message
          if not inCombat then
            Open("1")
            Press("Left", "PADDDOWN")
            Closed()
          end
        end)

        test("an empty ring's macro closes the open ring and still does its own job", function()
          local edited = {}
          Begin()
          ns.RingEditor.Open = function(id) edited[#edited + 1] = id end
          Open("1")
          Press("Left", "PADDLEFT")
          Closed()
          assert.same(inCombat and {} or { "Empty" }, edited)
          assert.equal(inCombat and 1 or 0, #wow.chat)
        end)

        test("the session closing inside the click for another reason isn't closed again", function()
          Begin()
          local button = Button("Right", "PAD4")
          local clears
          button.macro = { function()
            wow.SetMacroConditions({ ["@player"] = { dead = true } })
            wow.overrideCalls = {}
          end }
          Open("1")
          Press("Right", "PAD4")
          clears = #wow.overrideCalls
          assert.equal(0, clears)
          Closed()
          wow.SetMacroConditions({})
          if not inCombat then
            button.macro = { function()
              Ring.CloseAll()
              wow.overrideCalls = {}
            end }
            Open("1")
            Press("Right", "PAD4")
            assert.same({}, wow.overrideCalls)
            Closed()
          end
        end)

        test("a watched button's macro that presses another one runs both clicks and closes once", function()
          Begin()
          local inner, outer = Button("Right", "PAD3"), Button("Right", "PAD4")
          local hides = 0
          Rings.Get("1").frame:HookScript("OnHide", function() hides = hides + 1 end)
          outer.macro = { function() inner:Click("LeftButton", true) end }
          Open("1")
          Press("Right", "PAD4")
          Closed()
          assert.same({ "macro", "action" }, Names())
          assert.same({ true, true }, { bar.actions[1].isOpen, bar.actions[2].isOpen })
          assert.equal(1, hides)
          -- The inner click opens another ring: neither post-body closes it.
          inner.macro = { Macro("2") }
          Open("1")
          Press("Right", "PAD4")
          assert.is_true(Rings.Get("2"):IsOpen())
          Press("Right", "PAD1")
          Closed()
          -- The inner press closes the ring, then the outer macro opens a new session.
          inner.macro = nil
          outer.macro = { outer.macro[1], Macro("1") }
          Open("1")
          Press("Right", "PAD4")
          assert.is_true(Rings.Get("1"):IsOpen())
          Press("Right", "PAD1")
          Closed()
        end)

        test("an error in Blizzard's click is reported once, and the ring still closes", function()
          Begin()
          Open("1")
          wow.expectErrors = true
          Button("Left", "PAD3").clickError = "Blizzard's error"
          Key("Left", "PAD3", true)
          assert.same({ "Blizzard's error" }, wow.errors)
          assert.same({ "action" }, Names())
          Closed()
          Button("Left", "PAD3").clickError = nil
          wow.errors = {}
          Open("1")
          Press("Left", "PAD3")
          Closed()
        end)

        test("every other way of closing still works, and clears the bindings", function()
          Begin()
          local one = Rings.Get("1")
          for _, close in ipairs({
            function() wow.RunClickCommand(one.names.close) end, -- the close button is still there
            function() wow.RunClickCommand(one.names.close .. " LeftButton 1") end,
            function() wow.SetMacroConditions({ vehicleui = true }) wow.SetMacroConditions({}) end,
            not inCombat and function() Ring.CloseAll() end or nil,
            not inCombat and function() wow.FireEvent("CINEMATIC_START") end or nil,
          }) do
            Open("1")
            close()
            Closed()
            Press("Left", "PAD3")
            assert.equal("action", bar.actions[1].name)
          end
        end)

        test("the camera hold and the flyout's tooltip follow a close from a watched press", function()
          Begin({ before = function()
            wow.MakeGameTooltip()
            wow.items[111] = { name = "Bread", icon = 1, count = 5 }
          end })
          Open("1")
          assert.is_true(Ring.IsCameraHeld())
          wow.SetStick(STICK, 0, 1)
          Frame(3)
          assert.equal(style == "flyout", _G.GameTooltip:IsShown())
          Press("Left", "PAD2")
          Closed()
          assert.is_false(_G.GameTooltip:IsShown())
          assert.is_true(Ring.IsCameraHeld()) -- the stick is still pushed
          wow.SetStick(STICK, 0, 0)
          Frame(2)
          assert.is_false(Ring.IsCameraHeld())
          assert.same({}, wow.GameTooltipProblems())
        end)

        test("LB and RB change neither the ring nor the session, and a press still closes it (spec 025)",
          function()
          Begin()
          for _, id in ipairs({ "1", "2" }) do
            Open(id)
            local session = Ring.GetHeader():GetAttribute("session")
            local opener = Ring.GetHeader():GetAttribute("opener-index")
            for _, key in ipairs({ "PADRSHOULDER", "PADLSHOULDER" }) do
              assert.is_false(wow.PressKey(key)) -- nothing bound to it
              assert.same({ id == "1", id == "2" }, { Rings.Get("1"):IsOpen(), Rings.Get("2"):IsOpen() })
            end
            assert.equal(session, Ring.GetHeader():GetAttribute("session"))
            assert.equal(opener, Ring.GetHeader():GetAttribute("opener-index"))
            Press("Right", "PAD2")
            Closed()
          end
        end)

        test("a ring opened while a button is still held isn't closed by that button's release", function()
          Begin()
          for _, held in ipairs({ "PAD2", "PAD3" }) do
            Open("1")
            Key("Right", held, true)
            Closed()
            Press("Left", "PADDUP") -- opened again, with the first button still down
            Frame(3)
            Key("Right", held, false)
            Frame(5)
            assert.is_true(Rings.Get("1"):IsOpen(), held)
            Press("Right", "PAD1")
            Closed()
          end
        end)

        test("with bars-watched off, the snippets do nothing and B only closes the ring", function()
          Begin()
          LeaveCombat()
          Ring.GetHeader():SetAttribute("bars-watched", nil)
          -- In reality it's never cleared. This just tests it off, with the wraps still there.
          SetCombat(inCombat)
          Open("1")
          assert.is_true(Bound("PAD2"))
          for _, entry in ipairs(Buttons()) do
            if not entry.raw.macro and entry.key ~= "PAD2" then
              entry.raw:Click("LeftButton", true)
              entry.raw:Click("LeftButton", false)
              assert.is_true(Rings.Get("1"):IsOpen())
            end
          end
          bar.actions, bar.clicks = {}, {}
          Key("Left", "PAD2", true)
          Closed()
          Key("Left", "PAD2", false)
          assert.same({}, bar.clicks)
          Press("Left", "PAD2") -- B is free again
          assert.same({ "action" }, Names())
        end)
      end)
    end

    describe("watched buttons and other states, " .. style .. " style" .. using .. " (spec 023 AC30)", function()
      test("rings turned off: no ring opens, B isn't bound and presses only run Blizzard's click", function()
        Start({ style = style, real = real })
        PlaceMacros()
        Open("1")
        ns.db.rings.enabled = false
        Rings.SettingsChanged()
        Closed()
        Press("Left", "PADDUP")
        Closed()
        wow.overrideCalls, bar.clicks = {}, {}
        for _, entry in ipairs(Buttons()) do Press(entry.bar, entry.key) end
        assert.equal(64, #bar.clicks)
        assert.same({}, wow.overrideCalls)
        Closed()
        ns.db.rings.enabled = true
        Rings.SettingsChanged()
        assert.equal(32, select(2, BarWraps()))
        Open("1")
        Press("Right", "PAD2")
        Closed()
      end)

      test("a disabled ring's macro closes the ring that was already open", function()
        Start({ style = style, real = real })
        PlaceMacros()
        Open("1")
        Ring.SetEnabled(false) -- on its own, this doesn't close a ring
        Press("Left", "PADDDOWN")
        Closed()
      end)

      test("a pet's second tap summons it once, and the ring closes", function()
        Start({ style = style, real = real, rings = { { id = "1", slices = { { kind = "pet", id = 40 } } } },
          before = function()
            wow.petSpecies[40] = { name = "Cat", icon = 4 }
            wow.pets = { { guid = "BattlePet-0-A", speciesID = 40 } }
          end })
        Open("1")
        wow.SetStick(STICK, 0, 1)
        Press("Left", "PADDUP")
        Closed()
        assert.equal(1, #wow.petSummons)
        assert.equal("BattlePet-0-A", wow.petSummons[1].guid)
        Press("Left", "PAD3")
        assert.equal(1, #wow.petSummons)
      end)

      test("a mount's second tap summons it once, and the ring closes", function()
        Start({ style = style, real = real, rings = { { id = "1", slices = { { kind = "mount", id = 7 } } } },
          before = function()
            wow.mounts[7] = { name = "Horse", spellID = 23227, icon = 4, isUsable = true, isCollected = true }
          end })
        Open("1")
        wow.SetStick(STICK, 0, 1)
        Press("Left", "PADDUP")
        Closed()
        assert.same({ { mountID = 7, inCombat = false, secure = false } }, wow.mountSummons)
        Press("Left", "PAD3")
        assert.equal(1, #wow.mountSummons)
      end)

      test("set while a ring is open: B stays bound to the close button until that session ends", function()
        for _, close in ipairs({
          function() Press("Left", "PAD2") end,   -- the close button, as before
          function() Press("Left", "PAD3") end,   -- a watched button
          function() Press("Left", "PADDUP") end, -- the second tap
          function() Press("Left", "PADDDOWN") end, -- another ring
          function() wow.SetMacroConditions({ ["@player"] = { dead = true } }) wow.SetMacroConditions({}) end,
          function() Ring.CloseAll() end,
        }) do
          Load({ style = style, real = real })
          Open("1")
          assert.is_true(Bound("PAD2"))
          FinishLoading()
          assert.is_true(Watched())
          assert.is_true(Rings.Get("1"):IsOpen())
          assert.is_true(Bound("PAD2"))
          PlaceMacros()
          close()
          assert.is_false(Bound("PAD2"))
          if InSession() then Ring.CloseAll() end
          Closed()
          Open("1")
          assert.is_false(Bound("PAD2"))
          Press("Left", "PAD2")
          assert.same({ "action" }, Names())
          Closed()
          CheckClean()
        end
      end)

      test("a press that ends on an unwatched bar: B out of combat closes the ring one check after release", function()
        Start({ style = style, real = real })
        Open("1")
        Frame() -- a button first seen down at the first check doesn't count
        -- A temporary bar's button, where the click isn't watched.
        wow.SetKeyDown("PAD2", true)
        Frame(3)
        assert.is_true(Rings.Get("1"):IsOpen())
        wow.SetKeyDown("PAD2", false)
        Frame()
        assert.is_true(Rings.Get("1"):IsOpen())
        Frame()
        Closed()
        -- In combat it stays open, and nothing closes it when combat ends. A second tap does.
        Open("1")
        Frame()
        EnterCombat()
        wow.SetKeyDown("PAD2", true)
        Frame(2)
        wow.SetKeyDown("PAD2", false)
        Frame(3)
        LeaveCombat()
        Frame(3)
        assert.is_true(Rings.Get("1"):IsOpen())
        Press("Left", "PADDUP")
        Closed()
      end)

      test("B with the override: its press closes the ring, and its release closes nothing else", function()
        local closes = 0
        local function Unwatched()
          Load({ style = style, real = real })
          bar.isOpen = InSession
          local closeAll = Ring.CloseAll
          Ring.CloseAll = function()
            closes = closes + 1
            return closeAll()
          end
        end
        Unwatched()
        Open("1")
        Frame(2)
        Key("Left", "PAD2", true)
        Closed()
        Frame(2)
        Key("Left", "PAD2", false)
        Frame(5)
        assert.equal(0, closes)
        -- The same ring, or another, opened while B is still held, or after it's released.
        for _, id in ipairs({ "1", "2" }) do
          for _, heldFrames in ipairs({ 0, 3 }) do
            Open("1")
            Frame(2)
            Key("Left", "PAD2", true)
            Open(id)
            Frame(heldFrames)
            Key("Left", "PAD2", false)
            Frame(5)
            assert.is_true(Rings.Get(id):IsOpen())
            Press("Left", "PAD2")
            Closed()
            Frame(2)
          end
        end
        assert.equal(0, closes)
      end)
    end)
  end

  describe("wrapping the buttons" .. using .. " (spec 023 AC30)", function()
    test("happens once, after Blizzard's setup, whether its handler runs before or after ours", function()
      for _, first in ipairs({ false, true }) do
        for _, events in ipairs({ { "VARIABLES_LOADED" }, { "VARIABLES_LOADED", "SETTINGS_LOADED" },
          { "PLAYER_LOGIN", "PLAYER_ENTERING_WORLD", "VARIABLES_LOADED", "SETTINGS_LOADED" },
          { "VARIABLES_LOADED", "PLAYER_LOGIN", "PLAYER_ENTERING_WORLD", "SETTINGS_LOADED" } }) do
          Load({ real = real, first = first })
          assert.equal(0, select(2, BarWraps()))
          for _, event in ipairs(events) do
            wow.FireEvent(event)
            assert.equal(0, select(2, BarWraps()), event)
            assert.is_false(Watched())
          end
          assert.same({}, bar.widgetCalls)
          wow.AdvanceTime(0)
          local wraps, total = BarWraps()
          assert.equal(32, total)
          for _, entry in ipairs(Buttons()) do assert.equal(1, wraps[entry.raw], entry.bar .. entry.key) end
          assert.is_true(Watched())
          -- Blizzard's own clicks for the four special buttons are inside the wraps.
          bar.isOpen = InSession
          for _, key in ipairs({ "PAD1", "PAD2", "PAD3", "PAD4" }) do
            Open("1")
            Press("Top", key)
            assert.equal(SPECIAL[key], bar.actions[1].name)
            Closed()
          end
          CheckClean()
        end
      end
    end)

    test("isn't done before VARIABLES_LOADED or SETTINGS_LOADED, however long it takes", function()
      Load({ real = real })
      for _, event in ipairs({ "PLAYER_LOGIN", "PLAYER_ENTERING_WORLD", "PLAYER_REGEN_ENABLED" }) do
        wow.FireEvent(event)
        Frame(5)
      end
      Rings.SettingsChanged()
      assert.is_true((Rings.Create()))
      assert.same({}, bar.widgetCalls)
      assert.equal(0, select(2, BarWraps()))
      FinishLoading()
      assert.equal(32, select(2, BarWraps()))
    end)

    test("if VARIABLES_LOADED fired before our files loaded, SETTINGS_LOADED is enough", function()
      for _, cvarsLoaded in ipairs({ true, false }) do
        Load({ real = real, first = true, cvarsLoaded = cvarsLoaded,
          before = function() if not cvarsLoaded then wow.FireEvent("VARIABLES_LOADED") end end })
        wow.FireEvent("PLAYER_ENTERING_WORLD", false, true)
        wow.AdvanceTime(0)
        assert.equal(0, select(2, BarWraps()))
        wow.FireEvent("SETTINGS_LOADED")
        assert.equal(0, select(2, BarWraps()))
        wow.AdvanceTime(0)
        assert.equal(32, select(2, BarWraps()))
        assert.is_true(Watched())
        CheckClean()
      end
    end)

    test("after a login or reload in combat, it waits until combat ends", function()
      -- Combat at ADDON_LOADED; only once loading has finished; or between the event and the next frame.
      for _, case in ipairs({ "load", "loaded", "frame" }) do
        Load({ real = real, combat = case == "load" })
        if case == "frame" then
          wow.FireEvent("VARIABLES_LOADED")
          EnterCombat()
          wow.AdvanceTime(0)
        else
          if case == "loaded" then EnterCombat() end
          FinishLoading()
        end
        Frame(5)
        assert.same({}, bar.widgetCalls)
        assert.equal(0, select(2, BarWraps()))
        assert.same({}, wow.blocked)
        if case ~= "load" then
          Open("1")
          assert.is_true(Bound("PAD2"))
          Press("Left", "PAD2")
          assert.same({}, bar.clicks)
          Closed()
        end
        LeaveCombat()
        assert.equal(32, select(2, BarWraps()))
        assert.is_true(Watched())
        EnterCombat()
        Open("1")
        Press("Left", "PAD2")
        assert.same({ "action" }, Names())
        Closed()
        CheckClean()
      end
    end)

    test("rings turned off at login: nothing is wrapped until they're turned on", function()
      for _, inCombat in ipairs({ false, true }) do
        Start({ real = real, enabled = false })
        assert.same({}, bar.widgetCalls)
        assert.equal(0, select(2, BarWraps()))
        LeaveCombat()
        assert.equal(0, select(2, BarWraps()))
        SetCombat(inCombat)
        ns.db.rings.enabled = true
        Rings.SettingsChanged()
        if inCombat then
          assert.equal(0, select(2, BarWraps()))
          LeaveCombat()
        end
        assert.equal(32, select(2, BarWraps()))
        Open("1")
        Press("Left", "PAD2")
        assert.same({ "action" }, Names())
        Closed()
        CheckClean()
      end
    end)

    test("without rings, nothing is wrapped until the first one is created", function()
      Start({ real = real, rings = {} })
      assert.is_nil(Ring.GetHeader())
      LeaveCombat()
      Rings.SettingsChanged()
      assert.same({}, bar.widgetCalls)
      assert.equal(0, select(2, BarWraps()))
      local ok, ring = Rings.Create()
      assert.is_true(ok)
      assert.equal(32, select(2, BarWraps()))
      assert.is_true(Watched())
      assert.is_true((Rings.Create()))
      assert.is_true((Rings.Delete(ring.id)))
      assert.is_true((Rings.Create()))
      assert.equal(32, select(2, BarWraps()))
    end)

    test("without any rings left, a header on its own isn't enough", function()
      Load({ real = real, rings = { { id = "1", slices = Slices(111) } } })
      assert.is_true((Rings.Delete("1")))
      assert.is_not_nil(Ring.GetHeader())
      FinishLoading()
      LeaveCombat()
      assert.same({}, bar.widgetCalls)
      assert.is_true((Rings.Create()))
      assert.equal(32, select(2, BarWraps()))
      -- Before the first ring, there's no header.
      Load({ real = real, rings = {} })
      assert.is_false(Ring.WatchBars())
      assert.same({}, bar.widgetCalls)
    end)

    test("nothing is ever wrapped or checked again", function()
      Start({ real = real })
      bar.widgetCalls = {}
      for _ = 1, 3 do
        FinishLoading()
        EnterCombat()
        Frame()
        LeaveCombat()
        Rings.SettingsChanged()
        assert.is_true((Rings.Create()))
        assert.is_true(Ring.WatchBars())
        assert.is_false(ns.RingBarWatch.Wrap(Ring.GetHeader()))
      end
      assert.same({}, bar.widgetCalls)
      assert.equal(32, select(2, BarWraps()))
    end)

    test("in combat, Wrap and WatchBars read, wrap and write nothing", function()
      Load({ real = real })
      EnterCombat()
      bar.reads = {}
      assert.is_false(ns.RingBarWatch.Wrap(Ring.GetHeader()))
      assert.is_false(Ring.WatchBars())
      assert.same({}, bar.reads)
      assert.same({}, bar.widgetCalls)
      assert.is_nil(Ring.GetHeader():GetAttribute("bars-watched"))
    end)

    test("Wrap returns exactly true once it has wrapped all 32, and exactly false after that", function()
      Load({ real = real })
      local header = Ring.GetHeader()
      assert.is_true(ns.RingBarWatch.Wrap(header))
      assert.equal(32, select(2, BarWraps()))
      assert.is_false(ns.RingBarWatch.Wrap(header))
      assert.is_nil(header:GetAttribute("bars-watched")) -- only Ring.WatchBars sets it
    end)
  end)

  describe("a button that can't be watched" .. using .. " (spec 023 AC30)", function()
    local function Secret() return "secret" end
    local function Boom() error("boom") end
    local function UseSecrets() _G.issecretvalue = function(value) return value == "secret" end end

    -- B must work as it did before item 7: it closes the ring, and its own click doesn't run. Other presses
    -- only run their own click. Both are checked in and out of combat, over several sessions.
    local function CheckFallback(label)
      assert.is_false(Watched(), label)
      for _, inCombat in ipairs({ false, true }) do
        SetCombat(inCombat)
        for _ = 1, 2 do
          wow.RunClickCommand("SofaboundRing1")
          assert.is_true(Rings.Get("1"):IsOpen(), label)
          assert.is_true(Bound("PAD2"), label)
          for _, entry in ipairs(Buttons()) do
            if entry.key ~= "PAD2" then
              bar.clicks = {}
              Press(entry.bar, entry.key)
              assert.equal(2, #bar.clicks, label)
              assert.is_true(InSession(), label)
            end
          end
          bar.clicks = {}
          Press("Left", "PAD2")
          assert.same({}, bar.clicks, label)
          Closed()
        end
        Press("Left", "PAD2")
        assert.equal(2, #bar.clicks, label)
        LeaveCombat()
      end
    end

    -- Breaks something with `fix` (run with every part ready, before wrapping), then checks the fallback.
    -- `total`: how many wraps may be made.
    local function CheckFailure(label, fix, total, errors, before)
      wow.expectErrors = false
      Load({ real = real, before = before })
      if errors then wow.expectErrors = true end
      wow.FireEvent("VARIABLES_LOADED")
      fix()
      wow.AdvanceTime(0)
      assert.equal(total or 0, select(2, BarWraps()), label)
      assert.equal(errors or 0, #wow.errors, label)
      local made = #wow.wraps
      CheckFallback(label)
      assert.equal(made, #wow.wraps, label)
      local wraps = BarWraps()
      for _, count in pairs(wraps) do assert.equal(1, count, label) end
      assert.same({}, wow.chat, label)
      CheckClean(errors)
    end

    test("a missing, secret or unreadable frame, page unit, anchor, bar or side", function()
      local function Break(owner, key, value)
        owner.faults[key] = value
      end
      local None = function() end
      for _, fault in ipairs({ None, Secret, Boom, function() return 5 end, function() return {} end }) do
        CheckFailure("PageUnit", function()
          UseSecrets()
          Break(bar.root, "PageUnit", fault)
        end)
        for _, name in ipairs(BARS) do
          CheckFailure(name .. " anchor", function()
            UseSecrets()
            Break(bar.unit, name .. "CenteredAnchor", fault)
          end)
        end
        CheckFailure("bar", function()
          UseSecrets()
          Break(bar.bars.Right.parent, "Bar", fault)
        end)
        CheckFailure("side", function()
          UseSecrets()
          Break(bar.bars.Left, "Right", fault)
        end)
      end
      for _, value in ipairs({ "secret", 5, {}, false }) do
        local root
        CheckFailure("the frame", function()
          UseSecrets()
          root = _G.GamepadMainActionBarFrame
          _G.GamepadMainActionBarFrame = value or nil
        end)
        assert.is_not_nil(root)
      end
    end)

    for position = 1, 32 do
      test("button " .. position .. " missing, secret, a plain table or the same as another one", function()
        local other = position == 1 and 2 or position - 1
        local function Fault(fn)
          UseSecrets()
          local entries = Buttons()
          local raw = entries[position].raw
          raw.parent.faults["ActionButton" .. (position - 1) % 4 + 1] = fn
          return bar.proxies[entries[other].raw]
        end
        CheckFailure("missing", function() Fault(function() end) end)
        CheckFailure("secret", function() Fault(Secret) end)
        CheckFailure("raises", function() Fault(Boom) end)
        CheckFailure("plain table", function() Fault(function() return {} end) end)
        CheckFailure("repeated", function()
          local same
          same = Fault(function() return same end)
        end)
      end)

      test("button " .. position .. ": the wrap raises, fails silently or fails in Blizzard's handler", function()
        local function Nth(fn)
          local wrap, calls = _G.SecureHandlerWrapScript, 0
          _G.SecureHandlerWrapScript = function(...)
            calls = calls + 1 -- an error here would be hidden by RingBarWatch's pcall
            if calls == position then return fn(wrap, ...) end
            return wrap(...)
          end
        end
        CheckFailure("raises", function() Nth(Boom) end, position - 1)
        CheckFailure("does nothing", function() Nth(function() end) end, position - 1)
        CheckFailure("only its handler fails", function()
          Nth(function(wrap, ...)
            wow.wrapTainted = true
            wrap(...)
            wow.wrapTainted = false
          end)
        end, position - 1, 1)
        -- It worked, but then it raised, or the result can't be read.
        CheckFailure("works and raises", function()
          Nth(function(wrap, ...)
            wrap(...)
            error("boom")
          end)
        end, position)
        CheckFailure("works but can't be confirmed", function()
          Nth(function(wrap, ...)
            wrap(...)
            Buttons()[position].raw.widgetFaults = { GetScript = Boom }
          end)
        end, position)
      end)
    end

    test("a forbidden, restricted, unprotected or implicitly protected button, or one with no OnClick", function()
      for _, position in ipairs({ 1, 7, 18, 32 }) do
        local function Raw() return Buttons()[position].raw end
        CheckFailure("forbidden", function() Raw().accessConstraints = true end)
        CheckFailure("forbidden aspects", function() Raw().forbiddenAspects = true end)
        CheckFailure("implicitly protected", function() Raw().protected, Raw().implicitlyProtected = false, true end)
        CheckFailure("unprotected", function() Raw().protected = false end)
        CheckFailure("no OnClick", function()
          Raw().noOnClick = true
        end)
      end
    end)

    test("each check that's missing, raises, or returns a secret or the wrong type", function()
      for method in pairs(METHODS) do
        for _, position in ipairs({ 1, 32 }) do
          for label, fault in pairs({ raises = Boom, nothing = function() end, secret = Secret,
            number = function() return 1 end, secondSecret = function() return true, "secret" end }) do
            CheckFailure(method .. " " .. label, function()
              UseSecrets()
              Buttons()[position].raw.widgetFaults = { [method] = fault }
            end)
          end
        end
        -- The header's method, missing only while the buttons are checked.
        Load({ real = real })
        wow.FireEvent("VARIABLES_LOADED")
        Ring.GetHeader()[method] = false
        wow.AdvanceTime(0)
        Ring.GetHeader()[method] = nil
        assert.equal(0, select(2, BarWraps()), "no " .. method)
        assert.is_false(Watched())
        Open("1")
        assert.is_true(Bound("PAD2"))
        Press("Left", "PAD2")
        Closed()
        LeaveCombat() -- nothing was wrapped, so it's tried again
        assert.equal(32, select(2, BarWraps()), method)
        CheckClean()
      end
      CheckFailure("GetScript changes between reads", function()
        Buttons()[9].raw.widgetFaults = { GetScript = function() return function() end end }
      end)
    end)

    test("a button that can't be checked any more when its turn comes", function()
      for method, fault in pairs({ HasAccessConstraints = function() return true end, GetScript = Boom,
        HasAnyForbiddenAspects = function() return true end, IsProtected = function() return true, false end }) do
        CheckFailure(method, function()
          local wrap, calls = _G.SecureHandlerWrapScript, 0
          _G.SecureHandlerWrapScript = function(...)
            wrap(...)
            calls = calls + 1
            if calls == 5 then Buttons()[6].raw.widgetFaults = { [method] = fault } end
          end
        end, 5)
      end
    end)

    test("a header that's forbidden or not explicitly protected never reaches the wrap", function()
      for _, key in ipairs({ "accessConstraints", "forbiddenAspects", "unprotected" }) do
        for _, after in ipairs({ 0, 3 }) do
          Load({ real = real })
          wow.FireEvent("VARIABLES_LOADED")
          local header = Ring.GetHeader()
          local function Spoil()
            if key == "unprotected" then header.protected = false else header[key] = true end
          end
          if after == 0 then Spoil() end
          local wrap, calls = _G.SecureHandlerWrapScript, 0
          _G.SecureHandlerWrapScript = function(...)
            wrap(...)
            calls = calls + 1
            if calls == after then Spoil() end
          end
          wow.AdvanceTime(0)
          assert.equal(after, calls)
          assert.is_false(Watched())
          -- A wrap with a forbidden header would make Blizzard's button forbidden.
          for _, entry in ipairs(Buttons()) do assert.is_nil(entry.raw.accessConstraints) end
          CheckClean()
        end
      end
    end)

    test("a failure before the first wrap can be tried again when combat ends; a later one can't", function()
      Load({ real = real })
      wow.FireEvent("VARIABLES_LOADED")
      bar.unit.faults.LeftCenteredAnchor = function() end
      wow.AdvanceTime(0)
      assert.is_false(Watched())
      LeaveCombat()
      assert.equal(0, select(2, BarWraps()))
      bar.unit.faults.LeftCenteredAnchor = nil
      LeaveCombat()
      assert.equal(32, select(2, BarWraps()))
      assert.is_true(Watched())
      -- CheckFailure covers failures after wrapping starts: no more wraps, and it stays off.
    end)

    test("a missing API or a bad header can also be tried again, because nothing was wrapped", function()
      for _, case in ipairs({ "API", "header" }) do
        Load({ real = real })
        wow.FireEvent("VARIABLES_LOADED")
        local wrap = _G.SecureHandlerWrapScript
        if case == "API" then _G.SecureHandlerWrapScript = nil else Ring.GetHeader().forbiddenAspects = true end
        wow.AdvanceTime(0)
        assert.is_false(Watched())
        _G.SecureHandlerWrapScript, Ring.GetHeader().forbiddenAspects = wrap, nil
        LeaveCombat()
        assert.equal(32, select(2, BarWraps()), case)
        assert.is_true(Watched())
        CheckClean()
      end
    end)

    test("a secret value is refused even if it would pass every other check", function()
      local function Mark(fn) _G.issecretvalue = function(value) return rawequal(value, fn()) end end
      CheckFailure("the frame", function() Mark(function() return bar.proxies[bar.root] end) end)
      CheckFailure("a button", function() Mark(function() return bar.proxies[Buttons()[20].raw] end) end)
      CheckFailure("an OnClick", function()
        local click = Buttons()[20].raw.scripts.OnClick
        Mark(function() return click end)
      end)
      CheckFailure("the second result", function()
        Mark(function() return true end)
        for _, entry in ipairs(Buttons()) do
          entry.raw.widgetFaults = { IsProtected = function() return 0, true end }
        end
        -- The header's own first result would be refused too.
        Ring.GetHeader().IsProtected = function(frame)
          if frame == Ring.GetHeader() then return 0, true end
          return CreateFrame("Frame").IsProtected(frame)
        end
      end)
    end)

    test("no SecureHandlerWrapScript, C_Timer, bars or RingBarWatch.lua", function()
      CheckFailure("no API", function() _G.SecureHandlerWrapScript = nil end)
      CheckFailure("not a function", function() _G.SecureHandlerWrapScript = {} end)
      CheckFailure("no module", function() ns.RingBarWatch = nil end)
      for _, timer in ipairs({ false, {} }) do
        Load({ real = real, before = function() _G.C_Timer = timer or nil end })
        wow.FireEvent("VARIABLES_LOADED")
        wow.FireEvent("SETTINGS_LOADED")
        Frame(3)
        assert.equal(0, select(2, BarWraps()))
        CheckFallback("no timer")
        CheckClean()
      end
    end)

    test("an unknown event or a missing issecretvalue isn't an error", function()
      Start({ real = real, before = function() _G.issecretvalue = nil end })
      assert.equal(32, select(2, BarWraps()))
      assert.is_true(Watched())
      for _, missing in ipairs({ "VARIABLES_LOADED", "SETTINGS_LOADED" }) do
        Load({ real = real, before = function()
          local create = _G.CreateFrame
          _G.CreateFrame = function(...)
            local frame = create(...)
            local register = frame.RegisterEvent
            frame.RegisterEvent = function(self, event)
              if event == missing then error("unknown event") end
              return register(self, event)
            end
            return frame
          end
        end })
        FinishLoading()
        assert.is_true(Watched(), missing)
        CheckClean()
      end
    end)
  end)
end

describe("the header (spec 023 AC30)", function()
  it("isn't in any of the addon's tables, or a field of a frame in them", function()
    Start()
    Open("1")
    local header, seen, count = Ring.GetHeader(), {}, 0
    local function Check(value, path)
      assert.is_false(rawequal(value, header), path)
      if type(value) ~= "table" or seen[value] then return end
      seen[value], count = true, count + 1
      local isFrame = value.frameType ~= nil -- only its own fields, because the rest are the stub's
      for key, field in next, value do
        if isFrame then
          assert.is_false(rawequal(field, header), path .. "." .. tostring(key))
        else
          Check(key, path .. " (key)")
          Check(field, path .. "." .. tostring(key))
        end
      end
    end
    Check(ns, "ns")
    for _, ring in ipairs(Rings.All()) do Check(ring, "ring " .. ring.id) end
    assert.is_true(count > 50)
    assert.is_true(seen[Rings.Get("1").button])
    Press("Left", "PAD2")
    CheckClean()
  end)
end)

describe("Ring.WatchBars with a fake Wrap (spec 023 AC30)", function()
  local calls, writes

  -- Loads the addon with a Wrap that returns `result`. Counts its calls and records every attribute
  -- written to the header.
  local function Fake(result)
    Load()
    calls, writes = 0, {}
    local header = Ring.GetHeader()
    ns.RingBarWatch.Wrap = function(got)
      calls = calls + 1
      assert.equal(header, got)
      return result
    end
    local set = header.SetAttribute
    header.SetAttribute = function(self, name, value)
      writes[#writes + 1] = { name, value }
      return set(self, name, value)
    end
  end

  after_each(function() CheckClean() end)

  it("in combat it doesn't call Wrap or write anything, even if Wrap would return true", function()
    Fake(true)
    EnterCombat()
    for _ = 1, 2 do assert.is_false(Ring.WatchBars()) end
    assert.equal(0, calls)
    assert.same({}, writes)
    assert.is_false(Watched())
    wow.inCombat = false
    assert.is_true(Ring.WatchBars())
    assert.equal(1, calls)
    assert.same({ { "bars-watched", true } }, writes)
    -- Once it's set, Wrap isn't called and nothing is written again, in combat or out.
    wow.inCombat = true
    assert.is_false(Ring.WatchBars())
    wow.inCombat = false
    assert.is_true(Ring.WatchBars())
    assert.equal(1, calls)
    assert.equal(1, #writes)
  end)

  it("if Wrap returns false or nothing, it never sets the flag, and B still closes rings", function()
    for _, result in ipairs({ { false }, {} }) do
      Fake(result[1])
      for n = 1, 3 do
        assert.is_false(Ring.WatchBars())
        assert.equal(n, calls)
      end
      assert.same({}, writes)
      assert.is_false(Watched())
      Open("1")
      assert.is_true(Bound("PAD2"))
      Press("Left", "PAD2")
      Closed()
      assert.same({}, bar.clicks)
      CheckClean()
    end
  end)

  -- The real Wrap only returns true or false (see above, and WATCHER_COPY in static_spec.lua). If that
  -- changed, the flag must still only ever be true or not set, and match what WatchBars returns.
  it("any other value from Wrap is never stored in the flag", function()
    for _, value in ipairs({ 1, 0, "true", "", {} }) do
      Fake(value)
      local watched = Ring.WatchBars()
      assert.equal("boolean", type(watched))
      assert.equal(watched or nil, Ring.GetHeader():GetAttribute("bars-watched"))
      assert.same(watched and { { "bars-watched", true } } or {}, writes)
      assert.equal(1, calls)
      CheckClean()
    end
  end)
end)

describe("if something replaces a watched button's OnClick later (spec 023 AC30)", function()
  it("presses on it no longer close the ring, but its click, the other buttons and the second tap work", function()
    for _, inCombat in ipairs({ false, true }) do
      Start()
      Button("Left", "PAD2"):SetScript("OnClick", function(self, mouse, down)
        bar.clicks[#bar.clicks + 1] = { frame = self, n = 2, mouse, down }
      end)
      SetCombat(inCombat)
      Open("1")
      Press("Left", "PAD2")
      assert.equal(2, #bar.clicks)
      assert.is_true(Rings.Get("1"):IsOpen())
      Press("Left", "PADDUP")
      Closed()
      Open("1")
      Press("Left", "PAD3")
      Closed()
      LeaveCombat()
    end
    CheckClean()
  end)
end)

describe("the wrapped click stub against Blizzard's SecureHandlers.lua (spec 023 AC30)", function()
  local PRE = { "", "return", "return nil", "return false", "return true", 'return "RightButton"', "return 4",
    "return nil, 1", 'return nil, "text"', "return nil, false", "return nil, nil", "return false, 1",
    'return "RightButton", 2', "return true, 3", "if down then return nil, 5 end", "return nil, down" }

  -- Every result of one click, with either implementation.
  local function Run(real, pre, post, o)
    wow.Reset()
    if real then assert(wow.UseRealSecureHandlers()) end
    wow.expectErrors = true
    local header = CreateFrame("Frame", nil, UIParent, "SecureHandlerBaseTemplate")
    local button = CreateFrame("Button", nil, UIParent, "SecureActionButtonTemplate")
    local log = {}
    button:SetScript("OnClick", o.handler and function(...)
      log[#log + 1] = { "handler", select("#", ...), select(2, ...) }
      log[#log + 1] = { "pre ran", button:GetAttribute("pre"), button:GetAttribute("post") }
      if o.raises then error("handler error", 0) end
      return false, "result"
    end or nil)
    button.protected = o.protected
    button.implicitlyProtected = o.implicit
    _G.SecureHandlerWrapScript(button, "OnClick", header,
      'self:SetAttribute("pre", tostring(button) .. tostring(down)) ' .. pre,
      post and 'self:SetAttribute("post", tostring(message) .. tostring(button) .. tostring(down))' or nil)
    wow.inCombat = o.inCombat
    log[#log + 1] = { "results", select("#", button.scripts.OnClick(button, "LeftButton", o.down, "extra", nil, 7)) }
    log[#log + 1] = { "after", button:GetAttribute("pre"), button:GetAttribute("post") }
    log[#log + 1] = { "errors", #wow.errors, wow.errors[1] }
    log[#log + 1] = { "wraps", #wow.wraps, #wow.blocked }
    return log
  end

  it("gives the same result for every pre-body result, message, frame, combat state and error", function()
    if not wow.HasBlizzardUI() then return pending(wow.BLIZZARD_UI_MISSING) end
    local count = 0
    for _, pre in ipairs(PRE) do
      for _, post in ipairs({ true, false }) do
        for _, protection in ipairs({ { true, false }, { false, true }, { false, false } }) do
          for _, flags in ipairs({ {}, { inCombat = true }, { down = true }, { inCombat = true, down = true },
            { down = true, raises = true }, { down = true, raises = true, inCombat = true },
            { down = true, noHandler = true } }) do
            local o = { down = flags.down or false, inCombat = flags.inCombat or false, raises = flags.raises,
              handler = not flags.noHandler, protected = protection[1], implicit = protection[2] }
            local label = pre .. (post and " post" or "") .. (o.protected and " protected" or "")
              .. (o.down and " down" or "") .. (o.inCombat and " combat" or "") .. (o.raises and " raises" or "")
            local stub, real = Run(false, pre, post, o), Run(true, pre, post, o)
            assert.same(real, stub, label)
            count = count + 1
          end
        end
      end
    end
    assert.equal(#PRE * 2 * 3 * 7, count)
  end)

  it("gives the same result for each error, whether it's raised or goes to the error handler", function()
    if not wow.HasBlizzardUI() then return pending(wow.BLIZZARD_UI_MISSING) end
    local function Try(real, case)
      wow.Reset()
      if real then assert(wow.UseRealSecureHandlers()) end
      local header = CreateFrame("Frame", nil, UIParent, "SecureHandlerBaseTemplate")
      local button = CreateFrame("Button", nil, UIParent, "SecureActionButtonTemplate")
      local before = button:GetScript("OnClick")
      local args = { button, "OnClick", header, "return", "return" }
      case(args, button, header)
      local ok, err = pcall(_G.SecureHandlerWrapScript, unpack(args, 1, 5))
      wow.inCombat = false
      local after = button.scripts.OnClick
      return { ok, not ok and err:gsub("^.-: ", "") or nil, #wow.errors, after ~= before, #wow.blocked,
        button.accessConstraints, #wow.wraps }
    end
    for name, case in pairs({
      works = function() end,
      ["no post-body"] = function(args) args[5] = nil end,
      combat = function() wow.inCombat = true end,
      ["not a frame"] = function(args) args[1] = {} end,
      ["forbidden frame"] = function(_, button) button.accessConstraints = true end,
      ["forbidden aspects"] = function(_, button) button.forbiddenAspects = true end,
      ["bad script ID"] = function(args) args[2] = 5 end,
      ["header isn't a frame"] = function(args) args[3] = {} end,
      ["forbidden header"] = function(_, _, header) header.accessConstraints = true end,
      ["forbidden header aspects"] = function(_, _, header) header.forbiddenAspects = true end,
      ["unprotected header"] = function(_, _, header) header.protected = false end,
      ["bad pre-body"] = function(args) args[4] = 5 end,
      ["bad post-body"] = function(args) args[5] = 5 end,
      ["no OnClick"] = function(_, button) button.noOnClick = true end,
      tainted = function() wow.wrapTainted = true end,
    }) do
      local real = Try(true, case)
      assert.same(real, Try(false, case), name)
      -- These two can't be caught: the call succeeds, but the error handler gets an error.
      if name == "no OnClick" or name == "tainted" then
        assert.same({ true, 1, false }, { real[1], real[3], real[4] }, name)
      end
      if name:find("forbidden header") then assert.is_true(real[6], name) end
    end
  end)
end)

describe("Blizzard's bar buttons in the export (spec 023 AC30)", function()
  local function Read(file)
    local handle = assert(io.open(wow.BlizzardUIPath() .. "/" .. file, "r"))
    local text = handle:read("*a")
    handle:close()
    return (text:gsub("\r\n", "\n"))
  end
  local function Has(text, needle) assert.is_truthy(text:find(needle, 1, true), "missing in export: " .. needle) end
  local G = "Blizzard_GamepadActionBars/"

  it("the real EventUtil runs a setup at once if the CVars are loaded, else once when they load", function()
    if not wow.HasBlizzardUI() then return pending(wow.BLIZZARD_UI_MISSING) end
    for _, loaded in ipairs({ false, true }) do
      local env = setmetatable({
        InGlue = function() return false end,
        C_CVar = { AreCVarsLoaded = function() return loaded end },
        secureexecuterange = function(list, fn) for i, value in ipairs(list) do fn(i, value) end end,
      }, { __index = _G })
      setfenv(assert(loadfile(wow.BlizzardUIPath() .. "/Blizzard_SharedXML/EventUtil.lua")), env)()
      local runs = 0
      env.EventUtil.ContinueOnVariablesLoaded(function() runs = runs + 1 end)
      assert.equal(loaded and 1 or 0, runs)
      env.EventUtil.TriggerOnVariablesLoaded()
      env.EventUtil.TriggerOnVariablesLoaded()
      assert.equal(1, runs)
    end
  end)

  it("the setup is triggered only by VARIABLES_LOADED, and SETTINGS_LOADED needs that event", function()
    if not wow.HasBlizzardUI() then return pending(wow.BLIZZARD_UI_MISSING) end
    local main = Read(G .. "MainActionBarFrame.lua")
    local _, setups = main:gsub("PostVariableSetUp", "")
    assert.equal(2, setups) -- its definition, and the one call through ContinueOnVariablesLoaded
    Has(main, "EventUtil.ContinueOnVariablesLoaded(GenerateClosure(self.PostVariableSetUp, self));")
    local _, calls = main:gsub("SetupNonbindableActions", "")
    assert.equal(2, calls)
    local game = Read("Blizzard_Game/Mainline/EventImplementation.lua")
    local handler = game:find("function GameEvent.HandleVariablesLoaded", 1, true)
    assert.is_truthy(handler)
    Has(game:sub(handler), "EventUtil.TriggerOnVariablesLoaded();")
    Has(Read("Blizzard_Game/Mainline/EventRouting.lua"),
      '["VARIABLES_LOADED"] = function(...) GameEvent.HandleVariablesLoaded(...) end,')
    local registrar = Read("Blizzard_Settings_Shared/Blizzard_SettingsRegistrar.lua")
    Has(registrar, "C_SettingsUtil.NotifySettingsLoaded();")
    Has(registrar, 'EventUtil.ContinueAfterAllEvents(Callback, "VARIABLES_LOADED", "PLAYER_ENTERING_WORLD");')
  end)

  it("the 32 buttons' OnClick is set only there and in the template, and they act on the press", function()
    if not wow.HasBlizzardUI() then return pending(wow.BLIZZARD_UI_MISSING) end
    local main = Read(G .. "MainActionBarFrame.lua")
    local _, scripts = main:gsub('SetScript%(%s*"OnClick"', "")
    assert.equal(4, scripts)
    for _, line in ipairs({ 'topBarJumpButton:SetScript("OnClick"', 'topBarBackButton:SetScript("OnClick"',
      'inspectButton:SetScript("OnClick"', "local interactButton = actionBars.topBar.Right.ActionButton1;",
      "local inspectButton = gamepadActionBarFrame.PageUnit.actionBars.topBar.Right.ActionButton2;",
      "local topBarBackButton = gamepadActionBarFrame.PageUnit.actionBars.topBar.Right.ActionButton3;",
      "local topBarJumpButton = gamepadActionBarFrame.PageUnit.actionBars.topBar.Right.ActionButton4;",
      "actionButton:Click(button, down);", "currOwner:Click(button, down);" }) do Has(main, line) end
    -- No other code for these buttons sets OnClick. PageUnit.lua's is the page button's.
    for _, file in ipairs({ "ActionBar.lua", "ActionBarButton.lua", "ActionBarEditFrame.lua", "ActionBarStyles.lua",
      "ActionBarFocusFX.lua", "IconIntro.lua", "PossessBar.lua", "StanceBar.lua", "GamepadOverrideBarMixin.lua",
      "ActionBindingUtil.lua" }) do
      assert.is_nil(Read(G .. file):find('SetScript%(%s*"OnClick"'), file)
    end
    local unit, sets = Read(G .. "PageUnit.lua"), 0
    for line in unit:gmatch('[^\n]*SetScript%("OnClick"[^\n]*') do
      sets = sets + 1
      assert.is_truthy(line:find("pageButton:", 1, true), line)
    end
    assert.equal(1, sets)
    -- The targeting bars change their own buttons: each bar is its own frame with its own Left and Right.
    local static = Read(G .. "TargetActionBars/StaticOverrideActionBar.lua")
    Has(static, "local leftParent = self.Left;")
    Has(static, "for _, actionButton in ipairs(self.actionButtons) do")
    for _, name in ipairs({ "FriendlyTargetingActionBar", "HostileTargetingActionBar", "ShortcutsActionBar" }) do
      Has(Read(G .. "MainActionBarFrame.xml"), 'parentKey="' .. name .. '"')
    end
    Has(Read(G .. "ActionBarButton.lua"), 'self:SetAttribute("useOnKeyDown", true);')
    Has(Read("Blizzard_ActionBar/Shared/ActionButton.lua"),
      'self:RegisterForClicks("AnyUp", "LeftButtonDown", "RightButtonDown");')
    local template = Read("Blizzard_ActionBar/Mainline/ActionButtonTemplate.xml")
    Has(template, '<CheckButton name="ActionBarButtonCodeTemplate" inherits="SecureActionButtonTemplate,')
    Has(template, '<OnClick method="ActionBarActionButtonDerivedMixin_OnClick"/>')
    Has(Read("Blizzard_FrameXML/SecureTemplates.xml"),
      '<Button name="SecureActionButtonTemplate" inherits="SecureFrameTemplate"')
  end)

  it("the fake's keys match Blizzard's bindings and button order", function()
    if not wow.HasBlizzardUI() then return pending(wow.BLIZZARD_UI_MISSING) end
    local templates, pos = Read(G .. "ActionBarTemplates.xml"), 1
    for index, icon in ipairs({ "DPAD_LEFT", "DPAD_TOP", "DPAD_RIGHT", "DPAD_BOTTOM", "FACE_LEFT", "FACE_TOP",
      "FACE_RIGHT", "FACE_BOTTOM" }) do
      pos = templates:find('name="$parentActionButton' .. index .. '"', pos, true)
      assert.is_truthy(pos, index)
      assert.equal("GAMEPAD_" .. icon, templates:match('key="mappedButtonKey" value="([%w_]+)"', pos))
      assert.equal(index, wow.GAMEPAD_BAR.keys[KEYS[index]])
      Has(Read(G .. "Bindings.xml"),
        "GamepadMainActionBarFrame:PressActionButton(" .. index .. ', "LeftButton", keystate == "down");')
    end
  end)

  it("the read-only methods exist, and no bar button code replaces them", function()
    if not wow.HasBlizzardUI() then return pending(wow.BLIZZARD_UI_MISSING) end
    local D = "Blizzard_APIDocumentationGenerated/"
    local object, region = Read(D .. "SimpleFrameScriptObjectAPIDocumentation.lua"),
      Read(D .. "SimpleScriptRegionAPIDocumentation.lua")
    Has(object, 'Name = "HasAccessConstraints"')
    Has(object, 'Name = "HasAnyForbiddenAspects"')
    Has(region, 'Name = "IsProtected"')
    Has(region, 'Name = "isProtectedExplicitly"')
    Has(region, 'Name = "GetScript"')
    for _, file in ipairs({ G .. "ActionBarButton.lua", G .. "MainActionBarFrame.lua",
      "Blizzard_ActionBar/Shared/ActionButton.lua" }) do
      for name in pairs(METHODS) do
        assert.is_nil(Read(file):find("[:%.]" .. name .. "%s*[%(=][^=]*\n%s*function"), file .. " " .. name)
        assert.is_nil(Read(file):find("function [%w_]+:" .. name .. "%("), file .. " " .. name)
      end
    end
  end)
end)
