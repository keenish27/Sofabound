-- The flight list connected to the flight map (spec 039 T3: AC1, AC3-AC11, AC13, AC14).
local wow = require("tests.wow_stubs")

local COMBAT = 0 -- Enum.AddOnRestrictionType.Combat
local DPAD = { "PADDUP", "PADDDOWN", "PADDLEFT", "PADDRIGHT" }
local BUMPERS = { "PADLSHOULDER", "PADRSHOULDER" }
local FRAME = 0.01

describe("flight list (spec 039 T3)", function()
  local ns, Panel, map, bags

  local function Point(name, kind, hops) return { name = name, type = kind or "REACHABLE", cost = 100, hops = hops } end

  -- Listed as: Mulgore, Thunder Bluff (3), The Barrens, Camp Taurajo (4), Crossroads (1, current), Ratchet (2).
  local function POINTS()
    return { Point("Crossroads, The Barrens", "CURRENT"), Point("Ratchet, The Barrens"),
      Point("Thunder Bluff, Mulgore"), Point("Camp Taurajo, The Barrens"), Point("Gadgetzan, Tanaris", "UNREACHABLE") }
  end

  local function Tick(seconds) wow.RunOnUpdate(seconds or FRAME) end
  local function Button(index) return _G["TaxiButton" .. index] end
  local function Cursor() return _G.SmartNavigation:GetCurrentButton() end

  -- Blizzard's window switching and its navigation follow each other.
  local function Focus(frame)
    wow.SetGamepadFocus(frame, true)
    wow.SetSmartNavigationActiveFrame(frame)
  end

  local function Ours(key)
    return (_G.GetBindingAction(key, true) or ""):find("SofaboundFlightList_Key", 1, true) ~= nil
  end

  -- "none", "bumpers", "all", or the odd set of keys held.
  local function Keys()
    local held = {}
    for _, list in ipairs({ BUMPERS, DPAD }) do
      for _, key in ipairs(list) do held[#held + 1] = Ours(key) and key or nil end
    end
    local text = table.concat(held, " ")
    if text == "" then return "none" end
    if text == table.concat(BUMPERS, " ") then return "bumpers" end
    if text == table.concat(BUMPERS, " ") .. " " .. table.concat(DPAD, " ") then return "all" end
    return text
  end

  -- No key set of ours is left at all, also under another owner's.
  local function NothingBound()
    for _, keys in pairs(wow.overrideBindings) do
      for _, binding in pairs(keys) do
        if tostring(binding.button):find("SofaboundFlightList_Key", 1, true) then return false end
      end
    end
    return true
  end

  local function Shown() return Panel.IsShown() end

  --- The name on the row with the bar, or nil.
  local function Selected()
    for _, row in ipairs(Panel.Widgets().rows or {}) do
      if row:IsShown() and row.bar:IsShown() then return row.name:GetText() end
    end
    return nil
  end

  -- What the States table lists: area looks and prompts.
  local function Looks()
    local w = Panel.Widgets()
    local prompts = {}
    if w.footer:IsShown() then
      for _, prompt in ipairs(w.footer.prompts) do
        if prompt.text:IsShown() then prompts[#prompts + 1] = prompt.text:GetText() end
      end
    end
    return { arrow = w.arrow:IsShown() and true or false, prompts = table.concat(prompts, ", ") }
  end
  local LIST = { arrow = true, prompts = "Select, Flight Map, Close" }
  local MAP = { arrow = false, prompts = "Select, Flight List, Close" }
  local UNFOCUSED = { arrow = false, prompts = "" }

  local function Press(key) -- held until Release
    wow.SetKeyDown(key, true)
    wow.KeyDown(key)
  end
  local function Release(key)
    wow.SetKeyDown(key, false)
    wow.ReleaseKey(key)
  end
  local function Tap(key)
    Press(key)
    Tick()
    Release(key)
    Tick()
  end

  -- The points aimed at since the last call, each followed by its nil.
  local function Aims()
    local out, calls = {}, wow.smartNavigationTargetCalls
    for i = 1, #calls, 2 do
      assert.equal(map, calls[i].frame)
      assert.equal(map, calls[i + 1].frame)
      assert.is_nil(calls[i + 1].button)
      out[#out + 1] = calls[i].button:GetID()
    end
    for i = #calls, 1, -1 do calls[i] = nil end
    return out
  end

  local function Load(points, saved)
    ns = wow.LoadAddon({ savedVariables = { SofaboundDB = saved } })
    wow.InstallGamepadUI()
    wow.SetInputStyle("Gamepad")
    wow.InstallRestrictedActions()
    wow.InstallMacros()
    wow.InstallActionBar()
    wow.FireEvent("ADDON_LOADED", wow.ADDON_NAME)
    wow.MakeSmartNavigation()
    map = wow.MakeTaxiMap(points or POINTS())
    bags = _G.CreateFrame("Frame", nil, _G.UIParent)
    Panel = ns.FlightListPanel
    wow.navigationBinds = true
  end

  -- The map opens with focus, as Blizzard does. In combat Blizzard's secure navigation still sets and frees its own
  -- keys, which the stub can't do.
  local function Open(eventFirst)
    wow.navigationBinds = not wow.inCombat
    wow.OpenTaxiMap(eventFirst)
    Focus(map)
    Tick()
  end

  local function Close()
    wow.navigationBinds = not wow.inCombat
    wow.CloseTaxiMap()
    wow.SetSmartNavigationActiveFrame(nil)
    wow.SetGamepadFocus(nil, false)
  end

  local function EnterCombat()
    wow.FireEvent("PLAYER_REGEN_DISABLED")
    wow.inCombat = true
    wow.SetAddOnRestriction(COMBAT, true)
  end
  local function LeaveCombat()
    wow.inCombat = false
    wow.SetAddOnRestriction(COMBAT, false)
    wow.FireEvent("PLAYER_REGEN_ENABLED")
  end

  before_each(function() Load() end)

  after_each(function()
    assert.same({}, wow.blocked)
    assert.same({}, wow.errors)
    assert.same({}, wow.takenTaxiNodes) -- AC5: never by us, whatever happened
    assert.same({}, wow.taxiClicks)
    assert.same({}, wow.smartNavigationWrites)
    for _, key in ipairs({ "PAD1", "PAD2" }) do assert.is_false(Ours(key)) end
  end)

  describe("opening", function()
    for name, eventFirst in pairs({ ["before the map shows"] = true, ["after the map shows"] = false }) do
      it("with the event " .. name .. ": the current point is selected and aimed at, with no press (AC1)", function()
        Open(eventFirst)
        assert.is_true(Shown())
        assert.equal("Crossroads", Selected())
        assert.same({ 1 }, Aims())
        assert.equal(Button(1), Cursor())
        assert.equal("all", Keys())
        assert.same(LIST, Looks())
        Tick(1)
        assert.same({}, Aims()) -- only once
      end)
    end

    it("waits for a map that shows later than its event", function()
      wow.FireEvent("TAXIMAP_OPENED", 1)
      Tick(1)
      assert.is_false(Shown())
      map:Show()
      Focus(map)
      Tick()
      assert.is_true(Shown())
    end)

    it("reads each price after its routes, and scrolls to a current point far down", function()
      local points = {}
      for i = 1, 60 do points[i] = Point(string.format("P%02d", i), nil, 2) end
      points[50].type = "CURRENT"
      Load(points)
      _G.GetMoneyString = function(cost) return cost .. "c" end
      Open()
      assert.equal("P50", Selected())
      assert.is_true(Panel.Widgets().list:GetOffset() > 0)
      assert.is_true(Looks().arrow)
      assert.equal("100c", Panel.Widgets().rows[1].price:GetText())
    end)

    it("each opening starts again in the List at the current point", function()
      Open()
      Tap("PADDDOWN")
      Tap("PADLSHOULDER")
      Close()
      assert.is_false(Shown())
      assert.is_true(NothingBound())
      Aims()
      Open()
      assert.equal("Crossroads", Selected())
      assert.same(LIST, Looks())
      assert.same({ 1 }, Aims())
    end)

    -- AC9 and the edge cases: each leaves no panel and no key. Run before opening.
    local MISSING = {
      ["the setting off"] = function() ns.db.flightList.enabled = false end,
      ["Gamepad UI off"] = function() wow.SetInputStyle("Mkb") end,
      ["no reachable points"] = function() wow.SetTaxiPoints({ Point("Here, Zone", "CURRENT") }) end,
      ["no SmartNavigation"] = function() _G.SmartNavigation = nil end,
      ["no cursor call"] = function() _G.SmartNavigation = {} end,
      ["no IsKeyDown"] = function() _G.IsKeyDown = nil end,
      ["no SetOverrideBindingClick"] = function() _G.SetOverrideBindingClick = nil end,
      ["no ClearOverrideBindings"] = function() _G.ClearOverrideBindings = nil end,
      ["no TaxiFrame"] = function() _G.TaxiFrame = nil end,
      ["Blizzard's other flight map"] = function() map.Show = function() end end,
    }
    for name, remove in pairs(MISSING) do
      it("shows no panel and binds nothing with " .. name, function()
        wow.navigationBinds = false
        remove()
        wow.OpenTaxiMap()
        wow.SetGamepadFocus(map, true)
        Tick()
        Tick(1)
        assert.is_false(Shown())
        assert.is_true(NothingBound())
        assert.same({}, wow.smartNavigationTargetCalls)
      end)
    end

    it("does nothing with the map closed", function()
      Tick(1)
      Open()
      Close()
      Tick()
      local reads, calls = #wow.keyReads, #wow.overrideCalls
      Tick(1)
      assert.equal(reads, #wow.keyReads)
      assert.equal(calls, #wow.overrideCalls)
    end)
  end)

  describe("the List", function()
    before_each(function()
      Open()
      Aims()
    end)

    it("Up and Down move one point, skip headings and stop at the ends, each aiming once (AC3, AC4)", function()
      Tap("PADDDOWN")
      assert.equal("Ratchet", Selected())
      assert.same({ 2 }, Aims())
      Tap("PADDDOWN") -- the end
      assert.equal("Ratchet", Selected())
      assert.same({}, Aims())
      Tap("PADDUP")
      Tap("PADDUP")
      Tap("PADDUP") -- over the heading
      assert.equal("Thunder Bluff", Selected())
      assert.same({ 1, 4, 3 }, Aims())
      Tap("PADDUP")
      assert.same({}, Aims())
      assert.equal(Button(3), Cursor())
    end)

    it("a held direction repeats after 0.4 s, then every 0.2 s, until let go", function()
      Tap("PADDUP")
      Tap("PADDUP")
      Aims()
      Press("PADDDOWN")
      assert.same({ 4 }, Aims())
      Tick(0.39)
      assert.same({}, Aims())
      Tick(0.02)
      assert.same({ 1 }, Aims())
      Tick(0.18)
      assert.same({}, Aims())
      Tick(0.02)
      assert.same({ 2 }, Aims())
      Release("PADDDOWN")
      Tap("PADDUP")
      Aims()
      Tick(1)
      assert.same({}, Aims())
      assert.equal("Crossroads", Selected())
    end)

    it("a key that can't be read doesn't repeat", function()
      Press("PADDUP")
      _G.IsKeyDown = function() error("no") end
      Aims()
      Tick(1)
      Tick(1)
      assert.same({}, Aims())
    end)

    it("Left and Right are held but do nothing", function()
      Tap("PADDLEFT")
      Tap("PADDRIGHT")
      assert.equal("Crossroads", Selected())
      assert.same({}, Aims())
      assert.equal("all", Keys())
    end)

    it("a cursor moved by something else is brought back, at most every 0.2 s", function()
      Tap("PADDDOWN")
      Aims()
      wow.SetSmartNavigationButton(Button(3))
      Tick(0.1)
      assert.same({}, Aims())
      Tick(0.1)
      assert.same({ 2 }, Aims())
      assert.equal(Button(2), Cursor())
      wow.SetSmartNavigationButton(nil)
      Tick(0.1)
      assert.same({}, Aims())
      Tick(0.1)
      assert.same({ 2 }, Aims())
    end)

    it("the next press scrolls back to a row the wheel took out of view, also at the end", function()
      local points = {}
      for i = 1, 60 do points[i] = Point(string.format("P%02d", i), i == 1 and "CURRENT" or nil) end
      Close()
      Load(points)
      Open()
      local list = Panel.Widgets().list
      list:SetOffset(list:GetMaxOffset())
      Tick(1)
      assert.equal(list:GetMaxOffset(), list:GetOffset()) -- the wheel's scroll stays
      assert.is_false(Looks().arrow)
      Tap("PADDUP")
      assert.equal(0, list:GetOffset())
      assert.is_true(Looks().arrow)
    end)
  end)

  describe("the areas (AC6, AC13)", function()
    before_each(function()
      Open()
      Aims()
    end)

    it("LB goes to the Map and RB to the List, without wrapping", function()
      Tap("PADRSHOULDER")
      assert.same(LIST, Looks())
      Tap("PADLSHOULDER")
      assert.same(MAP, Looks())
      assert.equal("bumpers", Keys())
      Tap("PADLSHOULDER")
      assert.same(MAP, Looks())
      assert.same({}, Aims())
      Tap("PADRSHOULDER")
      assert.same(LIST, Looks())
      assert.equal("all", Keys())
      assert.same({ 1 }, Aims())
    end)

    it("in the Map the list follows the cursor and never moves it; RB goes back to the last row", function()
      Tap("PADLSHOULDER")
      wow.SetSmartNavigationButton(Button(3))
      Tick(1)
      assert.equal("Thunder Bluff", Selected())
      for _, other in ipairs({ Button(5), _G.CreateFrame("Button", nil, map), false }) do
        wow.SetSmartNavigationButton(other or nil) -- unreachable, the close X, no cursor
        Tick(1)
        assert.is_nil(Selected())
      end
      assert.same({}, Aims())
      Tap("PADRSHOULDER")
      assert.equal("Thunder Bluff", Selected())
      assert.same({ 3 }, Aims())
      assert.equal(Button(3), Cursor())
    end)

    it("a press for the area you're in cancels a waiting switch", function()
      Press("PADDDOWN")
      Tap("PADLSHOULDER")
      Tap("PADRSHOULDER")
      Release("PADDDOWN")
      Tick()
      assert.same(LIST, Looks())
      assert.equal("all", Keys())
    end)

    it("losing the focus drops a waiting switch", function()
      Press("PADDDOWN")
      Tap("PADLSHOULDER")
      Focus(bags)
      Tick()
      Focus(map)
      Release("PADDDOWN")
      Tick()
      assert.same(LIST, Looks())
    end)
  end)

  describe("the D-pad is never taken or freed with a direction held (AC14):", function()
    for _, key in ipairs(DPAD) do
      describe(key, function()
        it("opening", function()
          wow.SetKeyDown(key, true)
          Open()
          Tick(1)
          assert.is_true(Shown())
          assert.equal("bumpers", Keys())
          assert.same({}, Aims()) -- not ours, so no cursor call either
          wow.SetKeyDown(key, false)
          Tick()
          assert.equal("all", Keys())
          assert.same({ 1 }, Aims())
        end)

        it("LB, then RB", function()
          Open()
          Press(key)
          Tap("PADLSHOULDER")
          assert.equal("all", Keys())
          assert.same(LIST, Looks())
          Release(key)
          Tick()
          assert.equal("bumpers", Keys())
          assert.same(MAP, Looks())
          wow.SetKeyDown(key, true)
          Tap("PADRSHOULDER")
          wow.SetSmartNavigationButton(Button(3)) -- Blizzard keeps stepping, and the list follows
          Tick(1)
          assert.equal("Thunder Bluff", Selected())
          assert.equal("bumpers", Keys())
          assert.same(MAP, Looks())
          wow.SetKeyDown(key, false)
          Tick()
          assert.equal("all", Keys())
          assert.same(LIST, Looks())
        end)

        -- The bumpers go at once, and the keys still held do nothing.
        local LOSSES = {
          ["losing the focus"] = function() Focus(bags) end,
          ["the setting off"] = function()
            ns.db.flightList.enabled = false
            ns.FlightList.SettingsChanged()
          end,
          ["Gamepad UI off"] = function()
            wow.SetInputStyle("Mkb")
            wow.FireEvent("INPUT_DEVICE_INTERFACE_TRANSITION")
          end,
          ["the map closing"] = function() Close() end,
        }
        for name, lose in pairs(LOSSES) do
          it(name, function()
            Open()
            Press(key)
            lose()
            Tick()
            assert.equal(table.concat(DPAD, " "), Keys())
            Aims()
            local before = Selected()
            wow.KeyDown("PADDUP")
            Tick(1)
            assert.same({}, Aims())
            assert.equal(before, Selected())
            Release(key)
            Tick()
            assert.is_true(NothingBound())
          end)
        end

        it("the poll, when another owner takes a key meanwhile", function()
          Open()
          Press(key)
          _G.SetOverrideBindingClick(_G.CreateFrame("Frame"), true, "PADDUP", "Other", "LeftButton")
          Tick(1)
          Tick(1)
          assert.is_false(Ours("PADDUP"))
          Release(key)
          Tick(1)
          assert.equal("all", Keys())
        end)
      end)
    end

    it("a read that raises counts as held", function()
      Open()
      local isDown = _G.IsKeyDown
      _G.IsKeyDown = function() error("no") end
      Focus(bags)
      Tick(1)
      assert.equal(table.concat(DPAD, " "), Keys())
      _G.IsKeyDown = isDown
      Tick()
      assert.is_true(NothingBound())
    end)
  end)

  describe("the bumpers are never taken with either held (AC14):", function()
    local DPAD_ONLY = table.concat(DPAD, " ")

    for i, key in ipairs(BUMPERS) do
      local other = BUMPERS[3 - i]

      describe(key, function()
        -- Held before we take the keys, so Blizzard has the press and must get the release.
        local function HeldUntilRelease(whileHeld, after)
          Tick(1)
          assert.equal(whileHeld, Keys())
          wow.SetKeyDown(key, false)
          Tick()
          assert.equal(after, Keys())
        end

        it("opening", function()
          wow.SetKeyDown(key, true)
          Open()
          assert.same(LIST, Looks())
          HeldUntilRelease(DPAD_ONLY, "all")
        end)

        it("the focus coming back from the bags, in the List", function()
          Open()
          Focus(bags)
          Tick()
          wow.SetKeyDown(key, true)
          Focus(map)
          HeldUntilRelease(DPAD_ONLY, "all")
        end)

        it("the focus coming back from the bags, in the Map", function()
          Open()
          Tap("PADLSHOULDER")
          Focus(bags)
          Tick()
          wow.SetKeyDown(key, true)
          Focus(map)
          HeldUntilRelease("none", "bumpers")
          assert.same(MAP, Looks())
        end)

        it("pressed during combat", function()
          Open()
          EnterCombat()
          wow.SetKeyDown(key, true)
          Tick()
          LeaveCombat()
          HeldUntilRelease(DPAD_ONLY, "all")
        end)

        it("then the other before the first is let go", function()
          wow.SetKeyDown(key, true)
          Open()
          wow.SetKeyDown(other, true)
          Tick()
          HeldUntilRelease(DPAD_ONLY, DPAD_ONLY)
          wow.SetKeyDown(other, false)
          Tick()
          assert.equal("all", Keys())
        end)

        for _, taken in ipairs(BUMPERS) do
          it("the poll, when another owner takes " .. taken .. " meanwhile", function()
            Open()
            wow.SetKeyDown(key, true)
            _G.SetOverrideBindingClick(_G.CreateFrame("Frame"), true, taken, "Other", "LeftButton")
            Tick(1)
            Tick(1)
            assert.is_false(Ours(taken))
            wow.SetKeyDown(key, false)
            Tick(1)
            assert.equal("all", Keys())
          end)
        end

        it("losing the focus still gives both back at once", function()
          Open()
          Press(key)
          Focus(bags)
          Tick()
          assert.is_true(NothingBound())
        end)
      end)
    end

    it("a held direction doesn't delay them", function()
      wow.SetKeyDown("PADDDOWN", true)
      Open()
      assert.equal("bumpers", Keys())
    end)

    it("a read that raises counts as held", function()
      Open()
      Focus(bags)
      Tick()
      local isDown = _G.IsKeyDown
      _G.IsKeyDown = function() error("no") end
      Focus(map)
      Tick(1)
      assert.is_true(NothingBound())
      _G.IsKeyDown = isDown
      Tick()
      assert.equal("all", Keys())
    end)
  end)

  describe("the focus (AC7)", function()
    local function Layer()
      local panel = _G.SofaboundFlightListPanel
      return { panel:GetFrameStrata(), panel:GetFrameLevel() }
    end
    local FRONT = { "HIGH", 2000 }
    local function Own() return { "MEDIUM", _G.UIParent:GetFrameLevel() + 1 } end

    for area, key in pairs({ List = false, Map = "PADLSHOULDER" }) do
      it("the panel is in front only while the map has the focus, in the " .. area .. " (F2)", function()
        Open()
        if key then Tap(key) end
        assert.same(FRONT, Layer())
        Focus(bags)
        Tick()
        assert.same(Own(), Layer())
        Focus(map)
        Tick()
        assert.same(FRONT, Layer())
      end)
    end

    it("the panel's layer is right on reopening the map and after combat (F2)", function()
      local function ReopenUnfocused()
        Close()
        Tick()
        wow.OpenTaxiMap()
        Focus(bags)
        Tick()
        assert.is_true(Shown())
        assert.same(Own(), Layer())
      end
      local function ReopenFocused()
        Close()
        Tick()
        Open()
        assert.same(FRONT, Layer())
      end
      Open()
      ReopenFocused() -- closed while in front
      ReopenUnfocused()
      ReopenFocused()
      for _, case in ipairs({ { bags, false }, { map, true } }) do
        EnterCombat()
        Focus(case[1])
        LeaveCombat()
        Tick()
        assert.same(case[2] and FRONT or Own(), Layer())
      end
      Focus(bags)
      Tick()
      assert.same(Own(), Layer())
    end)

    it("to the bags and back, in the List: the keys go and come back, and the cursor is aimed again", function()
      Open()
      Tap("PADDDOWN")
      Aims()
      Focus(bags)
      Tick()
      assert.is_true(Shown())
      assert.equal("Ratchet", Selected()) -- the bar stays
      assert.same(UNFOCUSED, Looks())
      assert.is_true(NothingBound())
      Tick(1)
      assert.same({}, Aims())
      Focus(map)
      Tick()
      assert.same(LIST, Looks())
      assert.equal("all", Keys())
      assert.same({ 2 }, Aims())
    end)

    it("to the bags and back, in the Map: the area and the row stay", function()
      Open()
      Tap("PADLSHOULDER")
      Aims()
      Focus(bags)
      Tick(1)
      assert.equal("Crossroads", Selected())
      assert.is_true(NothingBound())
      Focus(map)
      wow.SetSmartNavigationButton(Button(2))
      Tick()
      assert.same(MAP, Looks())
      assert.equal("Ratchet", Selected())
      assert.equal("bumpers", Keys())
      assert.same({}, Aims())
    end)

    for _, name in ipairs({ "RingEditor", "SettingsWindow", "WhatsNew" }) do
      it(name .. " opened over the map takes the keys, and gives them back when it closes", function()
        Open()
        ns[name].Open()
        assert.is_true(ns[name].IsShown())
        Tick()
        assert.same(UNFOCUSED, Looks())
        assert.is_true(NothingBound())
        ns[name].Close()
        Tick()
        assert.same(LIST, Looks())
        assert.equal("all", Keys())
      end)

      it(name .. " saying it holds the keys, or raising, counts as no focus", function()
        Open()
        for _, answer in ipairs({ function() return true end, function() error("no") end }) do
          ns[name].HoldsKeys = answer
          Tick()
          assert.is_true(NothingBound())
          ns[name].HoldsKeys = function() return false end
          Tick()
          assert.equal("all", Keys())
        end
      end)
    end

    it("Alt-Z hides the panel and frees the keys; it comes back in its area", function()
      Open()
      Tap("PADLSHOULDER")
      _G.UIParent:Hide()
      Tick()
      assert.is_false(Shown())
      assert.is_true(NothingBound())
      _G.UIParent:Show()
      Tick()
      assert.is_true(Shown())
      assert.same(MAP, Looks())
      assert.equal("bumpers", Keys())
    end)
  end)

  describe("combat (AC8)", function()
    local STARTS = {
      ["PLAYER_REGEN_DISABLED"] = { start = EnterCombat, stop = LeaveCombat },
      ["PLAYER_REGEN_DISABLED with lockdown already on"] = { locked = true, stop = LeaveCombat, start = function()
        wow.inCombat = true
        wow.SetAddOnRestriction(COMBAT, true)
        wow.FireEvent("PLAYER_REGEN_DISABLED")
      end },
      ["the restriction's event alone"] = { start = function() wow.ChangeCombatRestriction(true) end,
        stop = function() wow.ChangeCombatRestriction(false) end },
      ["the restriction with no event"] = { start = function()
        wow.SetAddOnRestriction(COMBAT, true)
        Tick()
      end, stop = function() wow.SetAddOnRestriction(COMBAT, false) end },
    }

    for name, combat in pairs(STARTS) do
      it("at " .. name .. ", with Down held: hidden and free, no cursor call, and back in the List after", function()
        Open()
        Press("PADDDOWN")
        Aims()
        combat.start()
        assert.is_false(Shown())
        assert.equal(not combat.locked, NothingBound())
        wow.KeyDown("PADDUP") -- keys that lockdown keeps do nothing
        wow.KeyDown("PADLSHOULDER")
        for _ = 1, 5 do Tick(0.5) end
        assert.is_false(Shown())
        assert.same({}, Aims())
        combat.stop()
        Tick()
        assert.is_true(Shown())
        assert.same(LIST, Looks())
        assert.equal("Ratchet", Selected())
        if not combat.locked then assert.equal("bumpers", Keys()) end -- Down is still held
        Release("PADDDOWN")
        wow.SetSmartNavigationButton(Button(3))
        Tick(1)
        assert.equal("all", Keys())
        assert.equal(Button(2), Cursor())
      end)

      it("at " .. name .. " in the Map: back in the Map, without the D-pad", function()
        Open()
        Tap("PADLSHOULDER")
        Aims()
        for _ = 1, 2 do -- a second fight in the same opening
          combat.start()
          Tick(1)
          assert.is_false(Shown())
          assert.equal(not combat.locked, NothingBound()) -- lockdown keeps the bumpers
          combat.stop()
          Tick(1)
          assert.same(MAP, Looks())
          assert.equal("bumpers", Keys())
          assert.same({}, Aims())
        end
      end)

      it("at " .. name .. ": a map closed during it leaves no key bound afterwards", function()
        Open()
        combat.start()
        Close()
        Tick(1)
        combat.stop()
        Tick()
        assert.is_false(Shown())
        assert.is_true(NothingBound())
        local reads = #wow.keyReads
        Tick(1)
        assert.equal(reads, #wow.keyReads) -- and nothing runs any more
      end)
    end

    it("drops a waiting switch", function()
      Open()
      Press("PADDDOWN")
      Tap("PADLSHOULDER")
      EnterCombat()
      LeaveCombat()
      Release("PADDDOWN")
      Tick()
      assert.same(LIST, Looks())
    end)

    it("keys kept by lockdown are freed only once no direction is held after it", function()
      Open()
      Press("PADDDOWN")
      STARTS["PLAYER_REGEN_DISABLED with lockdown already on"].start()
      Close()
      LeaveCombat()
      Tick()
      assert.equal(table.concat(DPAD, " "), Keys())
      Release("PADDDOWN")
      Tick()
      assert.is_true(NothingBound())
    end)

    it("stays hidden from PLAYER_REGEN_DISABLED on, before lockdown and the restriction", function()
      Open()
      Aims()
      wow.FireEvent("PLAYER_REGEN_DISABLED")
      Tick(1)
      assert.is_false(Shown())
      assert.is_true(NothingBound())
      assert.same({}, Aims())
    end)

    it("keys kept by lockdown also wait for the release while the restriction outlasts it", function()
      Open()
      Press("PADDDOWN")
      STARTS["PLAYER_REGEN_DISABLED with lockdown already on"].start()
      Tick()
      wow.inCombat = false
      wow.FireEvent("PLAYER_REGEN_ENABLED")
      Tick(1)
      assert.equal(table.concat(DPAD, " "), Keys())
      Release("PADDDOWN")
      Tick()
      assert.is_true(NothingBound())
    end)

    it("a map opened in combat gets its panel after it", function()
      EnterCombat()
      Open()
      Tick(1)
      assert.is_false(Shown())
      assert.is_true(NothingBound())
      LeaveCombat()
      Tick()
      assert.is_true(Shown())
      assert.same({ 1 }, Aims())
    end)
  end)

  describe("changes while open", function()
    before_each(function()
      Open()
      Tap("PADDDOWN")
      Aims()
    end)

    it("new points are read again within 0.2 s and keep the selected one", function()
      local points = POINTS()
      points[6] = Point("Orgrimmar, Durotar")
      wow.SetTaxiPoints(points)
      Tick(0.21)
      assert.equal("Ratchet", Selected())
      assert.equal("Orgrimmar", Panel.Widgets().rows[2].name:GetText())
      assert.same({}, Aims())
      points[2] = Point("Ratchet, The Barrens", "UNREACHABLE")
      wow.SetTaxiPoints(points)
      Tick(0.21)
      Tick(0.21)
      assert.equal("Crossroads", Selected())
      assert.same({ 1 }, Aims())
    end)

    it("doesn't count routes again while the points are the same", function()
      local calls = #wow.taxiCalls
      Tick(1)
      assert.equal(calls, #wow.taxiCalls)
    end)

    it("no flights left hides the panel and frees the keys, until there are some", function()
      wow.SetTaxiPoints({ Point("Crossroads, The Barrens", "CURRENT") })
      Tick(0.21)
      Tick()
      assert.is_false(Shown())
      assert.is_true(NothingBound())
      wow.SetTaxiPoints(POINTS())
      Tick()
      assert.is_true(Shown())
      assert.equal("all", Keys())
    end)

    it("the setting applies at once, off and on (AC10)", function()
      ns.db.flightList.enabled = false
      ns.FlightList.SettingsChanged()
      assert.is_false(Shown())
      assert.is_true(NothingBound())
      Tick(1)
      ns.db.flightList.enabled = true
      ns.FlightList.SettingsChanged()
      assert.is_true(Shown())
      assert.equal("all", Keys())
      assert.same({ 2 }, Aims())
    end)

    for _, event in ipairs({ "GAME_PAD_ACTIVE_CHANGED", "INPUT_DEVICE_INTERFACE_TRANSITION" }) do
      it(event .. " redraws the key icons, once", function()
        local looks, draw = {}, Panel.Draw
        Panel.Draw = function(state, focused, refreshLook)
          looks[#looks + 1] = refreshLook == true
          draw(state, focused, refreshLook)
        end
        wow.FireEvent(event)
        Tick()
        Tick()
        assert.same({ true }, looks)
      end)
    end
  end)

  it("the setting is saved as on, also into an older save, and a saved off stays off (AC10)", function()
    assert.is_true(ns.db.flightList.enabled)
    Load(nil, { schemaVersion = 1 })
    assert.is_true(ns.FlightList.IsEnabled())
    Load(nil, { flightList = { enabled = false } })
    assert.is_false(ns.FlightList.IsEnabled())
    Load(nil, { flightList = "junk" })
    assert.is_true(ns.FlightList.IsEnabled())
  end)
end)
