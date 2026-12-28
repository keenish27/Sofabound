-- The ring registry (spec 008 T7): rings from saved data, the settings switch, auto-close on
-- the ring editor and cinematics (no window check since spec 025), combat catch-up and the missing-API switch-off.
local wow = require("tests.wow_stubs")

local UNAVAILABLE = "Controller Item Rings isn't available on this client."
local STICK = 2 -- the stubs' camera stick (StickIndexToConfigName(1) == "Camera")

local THREE = {
  { kind = "item", id = 111 },
  { kind = "spell", id = 222 },
  { kind = "item", id = 333 },
}

local function Copy(value)
  if type(value) ~= "table" then return value end
  local copy = {}
  for k, v in pairs(value) do copy[k] = Copy(v) end
  return copy
end

local function SavedWith(slices)
  return { SofaboundCharDB = { rings = { list = { { id = "1", slices = Copy(slices) } } } } }
end

local function Init(savedVariables)
  return wow.LoadAndInit({ savedVariables = savedVariables or SavedWith(THREE) })
end

local function Tap(name)
  return wow.RunClickCommand(name or "SofaboundRing1")
end

local function Count(text)
  local n = 0
  for _, line in ipairs(wow.chat) do
    if line:find(text, 1, true) then n = n + 1 end
  end
  return n
end

local function Slices(button)
  local list = {}
  for i = 1, (button:GetAttribute("slice-count") or 0) do
    list[i] = { button:GetAttribute("slice-" .. i .. "-type"), button:GetAttribute("slice-" .. i .. "-value") }
  end
  return list
end

local function EnterCombat()
  wow.FireEvent("PLAYER_REGEN_DISABLED")
  wow.inCombat = true
end

local function LeaveCombat()
  wow.inCombat = false
  wow.FireEvent("PLAYER_REGEN_ENABLED")
end

local function HasSecureHandlerFrame()
  for _, frame in ipairs(wow.frames) do
    if frame.template and frame.template:find("Secure", 1, true) then return true end
  end
  return false
end

describe("Rings (spec 008 T7)", function()
  local ns, Rings

  before_each(function()
    ns = Init()
    Rings = ns.Rings
  end)

  it("loads in TOC order after Ring.lua and RingBarWatch.lua, and before Settings.lua", function()
    local pos = {}
    for i, f in ipairs(wow.TocFiles()) do pos[f] = i end
    assert.equal(pos["Ring.lua"] + 1, pos["RingBarWatch.lua"])
    assert.equal(pos["RingBarWatch.lua"] + 1, pos["Rings.lua"])
    assert.is_true(pos["Rings.lua"] < pos["Settings.lua"])
  end)

  describe("saved data (AC10)", function()
    local SAVED
    before_each(function()
      SAVED = { rings = { list = {
        { id = "1", slices = {
          { kind = "item", id = 111 }, { kind = "equipset", id = 5 }, { kind = "spell", id = 222 },
          { kind = "item", id = 333 },
        } },
        { id = "Food", slices = { { kind = "item", id = 444 } } },
        { id = "FOOD", slices = { { kind = "item", id = 555 } } },
      } } }
    end)

    it("creates ring 1 and Food with their valid slices; the duplicate is kept, not created", function()
      local foodBefore = Copy(SAVED.rings.list[2])
      local dupBefore = Copy(SAVED.rings.list[3])
      assert.has_no.errors(function() ns = Init({ SofaboundCharDB = SAVED }) end)
      local ring = ns.Rings.Get("1")
      assert.is_not_nil(ring)
      assert.equal(_G.SofaboundRing1, ring.button)
      assert.same({ { "item", "item:111" }, { "spell", 222 }, { "item", "item:333" } }, Slices(ring.button))
      local food = ns.Rings.Get("Food")
      assert.is_not_nil(food)
      assert.equal(_G.SofaboundRingFood, food.button)
      assert.same({ { "item", "item:444" } }, Slices(food.button))
      assert.is_nil(_G.SofaboundRingFOOD)
      assert.same(foodBefore, SofaboundCharDB.rings.list[2])
      assert.same(dupBefore, SofaboundCharDB.rings.list[3])
      assert.equal(SAVED, SofaboundCharDB)
      assert.equal(SofaboundCharDB.rings.list[1], ring.record)
      assert.equal(SofaboundCharDB.rings.list[2], food.record)
      assert.same({ ring, food }, ns.Rings.All())
    end)

    it("a /reload with the same saved table gives the same result", function()
      Init({ SofaboundCharDB = SAVED })
      local after = Copy(SofaboundCharDB)
      ns = Init({ SofaboundCharDB = SofaboundCharDB })
      assert.same(after, SofaboundCharDB)
      assert.same({ { "item", "item:111" }, { "spell", 222 }, { "item", "item:333" } },
        Slices(ns.Rings.Get("1").button))
      assert.same({ { "item", "item:444" } }, Slices(ns.Rings.Get("Food").button))
      assert.equal(2, #ns.Rings.All())
    end)

    it("empty saved data stays empty: no ring is added or created (spec 011 AC3)", function()
      ns = wow.LoadAndInit()
      assert.same({}, SofaboundCharDB.rings.list)
      assert.is_nil(ns.Rings.Get("1"))
      assert.same({}, ns.Rings.All())
      assert.is_nil(ns.Rings.Record("1"))
      assert.is_true(ns.Rings.IsAvailable())
    end)

    it("garbage saved rings don't raise and still give ring 1", function()
      assert.has_no.errors(function()
        ns = Init({ SofaboundCharDB = { rings = { list = { 5, "x", { id = 7 }, { id = "1", slices = "no" } } } } })
      end)
      assert.is_not_nil(ns.Rings.Get("1"))
      assert.equal(0, ns.Rings.Get("1").button:GetAttribute("slice-count"))
    end)

    it("rings start closed after login or /reload", function()
      assert.is_false(Rings.Get("1"):IsOpen())
      assert.is_false(Rings.Get("1").frame:IsShown())
      ns = Init({ SofaboundCharDB = SofaboundCharDB })
      assert.is_false(ns.Rings.Get("1"):IsOpen())
    end)

    it("prints nothing at init", function()
      assert.same({}, wow.chat)
    end)
  end)

  describe("registry", function()
    it("Get is case-insensitive and refuses bad IDs", function()
      local ring = Rings.Get("1")
      assert.is_not_nil(ring)
      assert.is_nil(Rings.Get(nil))
      assert.is_nil(Rings.Get(1))
      assert.is_nil(Rings.Get("Food Yum"))
      assert.is_nil(Rings.Get("2"))
    end)

    it("Record finds saved rings, created or not", function()
      local list = {}
      for i = 1, 8 do list[i] = { id = "R" .. i, slices = {} } end
      list[9] = { id = "Food", slices = { { kind = "item", id = 4 } } }
      ns = Init({ SofaboundCharDB = { rings = { list = list } } })
      assert.equal(SofaboundCharDB.rings.list[9], ns.Rings.Record("food"))
      assert.equal(SofaboundCharDB.rings.list[9], ns.Rings.Record("FOOD"))
      assert.is_nil(ns.Rings.Get("Food")) -- the 9th: kept, not created
      assert.equal(SofaboundCharDB.rings.list[1], ns.Rings.Record("r1"))
      assert.is_nil(ns.Rings.Record("Other"))
    end)

    it("CreateRing refuses a second ring with the same ID, bad records and combat", function()
      assert.is_nil(Rings.CreateRing({ id = "1", slices = {} }))
      assert.is_nil(Rings.CreateRing({ id = "Food Yum", slices = {} }))
      assert.is_nil(Rings.CreateRing(nil))
      EnterCombat()
      assert.is_nil(Rings.CreateRing({ id = "Food", slices = {} }))
      assert.is_nil(_G.SofaboundRingFood)
      assert.same({}, wow.blocked)
    end)
  end)

  describe("two rings (AC18)", function()
    local one, food, foodRecord

    before_each(function()
      wow.SetStick(STICK, 0, 0)
      foodRecord = { id = "Food", slices = { { kind = "item", id = 900 }, { kind = "item", id = 901 } } }
      one = Rings.Get("1")
      food = Rings.CreateRing(foodRecord)
      assert.is_not_nil(food)
    end)

    it("are separate registry entries, in order", function()
      assert.equal(food, Rings.Get("food"))
      assert.not_equal(one, food)
      assert.same({ one, food }, Rings.All())
      assert.equal(_G.SofaboundRingFood, food.button)
      assert.same({ { "item", "item:900" }, { "item", "item:901" } }, Slices(food.button))
    end)

    it("Record returns the Food record when it's saved", function()
      SofaboundCharDB.rings.list[#SofaboundCharDB.rings.list + 1] = foodRecord
      assert.equal(foodRecord, Rings.Record("food"))
      assert.equal(one.record, Rings.Record("1"))
    end)

    it("editing one ring's record doesn't change the other", function()
      local foodSlices = Slices(food.button)
      local foodRecordBefore = Copy(foodRecord)
      table.remove(one.record.slices, 1)
      assert.is_true(one:SetSlices(one.record.slices))
      assert.same({ { "spell", 222 }, { "item", "item:333" } }, Slices(one.button))
      assert.same(foodSlices, Slices(food.button))
      assert.same(foodRecordBefore, foodRecord)
    end)

    it("opening one closes the other", function()
      Tap()
      assert.is_true(one:IsOpen())
      Tap("SofaboundRingFood")
      assert.is_true(food:IsOpen())
      assert.is_false(one:IsOpen())
      Tap()
      assert.is_true(one:IsOpen())
      assert.is_false(food:IsOpen())
    end)
  end)

  describe("auto-close (AC11)", function()
    local ring

    before_each(function()
      wow.SetStick(STICK, 0, 0)
      ring = Rings.Get("1")
    end)

    -- Spec 025 removed the window check: none of these closes a ring, in or out of combat, whether it's
    -- already showing when the ring opens (the reported bug) or opens later.
    local SIGNALS = {
      { "a left UI panel", function() wow.uiPanels.left = _G.CreateFrame("Frame", nil, _G.UIParent) end },
      -- The game menu is a "center" panel on Forever.
      { "the game menu (center UI panel)", function()
        wow.uiPanels.center = _G.CreateFrame("Frame", nil, _G.UIParent)
      end },
      { "a fullscreen UI panel", function() wow.uiPanels.fullscreen = _G.CreateFrame("Frame", nil, _G.UIParent) end },
      { "a UISpecialFrames frame", function()
        local frame = _G.CreateFrame("Frame", "TestSpecialFrame", _G.UIParent)
        frame:Hide()
        table.insert(_G.UISpecialFrames, "TestSpecialFrame")
        frame:Show()
      end },
      { "ColorPickerFrame", function() _G.CreateFrame("Frame", "ColorPickerFrame", _G.UIParent) end },
      { "a pinned chat-link tooltip", function() _G.CreateFrame("Frame", "ItemRefTooltip", _G.UIParent) end },
      { "a bag", function() wow.bagsOpen = true end },
      { "the world map", function() _G.CreateFrame("Frame", "WorldMapFrame", _G.UIParent) end },
    }

    -- Runs OnUpdates for `seconds` in 0.05 s steps, so every editor check comes due.
    local function Run(seconds)
      for _ = 1, math.floor(seconds / 0.05 + 0.5) do wow.AdvanceTime(0.05) end
    end

    for _, style in ipairs({ "ring", "flyout" }) do
      for _, signal in ipairs(SIGNALS) do
        for _, already in ipairs({ true, false }) do
          local when = (already and "already showing" or "opening later") .. ", " .. style .. " style"

          it("stays open with " .. signal[1] .. " " .. when .. ", out of combat (spec 025 AC1)", function()
            assert.is_true((Rings.SetStyle(ring, style)))
            assert.equal(style, ring.style)
            if already then signal[2]() end
            Tap()
            assert.is_true(ring:IsOpen())
            Run(0.25)
            if not already then signal[2]() end
            Run(1)
            assert.is_true(ring:IsOpen())
            assert.same({}, wow.blocked)
            assert.same({}, wow.errors)
          end)

          it("stays open with " .. signal[1] .. " " .. when .. ", in combat and after it (spec 025 AC1)", function()
            assert.is_true((Rings.SetStyle(ring, style)))
            if already then signal[2]() end
            Tap()
            EnterCombat()
            if not already then signal[2]() end
            Run(1)
            assert.is_true(ring:IsOpen())
            LeaveCombat()
            assert.is_true(ring:IsOpen())
            Run(1)
            assert.is_true(ring:IsOpen())
            assert.same({}, wow.blocked)
            assert.same({}, wow.errors)
          end)
        end
      end
    end

    it("reads no window API while a ring is open (spec 025 AC1, AC3)", function()
      local calls = 0
      local function Counted() calls = calls + 1 return false end
      _G.GetUIPanel, _G.IsAnyBagOpen = Counted, Counted
      _G.UISpecialFrames = setmetatable({}, { __index = function() calls = calls + 1 end })
      Tap()
      Run(1)
      assert.is_true(ring:IsOpen())
      assert.equal(0, calls)
    end)

    for _, event in ipairs({ "CINEMATIC_START", "PLAY_MOVIE" }) do
      it("closes on " .. event .. " out of combat", function()
        Tap()
        wow.FireEvent(event)
        assert.is_false(ring:IsOpen())
      end)

      it("stays open on " .. event .. " in combat, then closes at PLAYER_REGEN_ENABLED", function()
        Tap()
        EnterCombat()
        wow.FireEvent(event)
        assert.is_true(ring:IsOpen())
        assert.same({}, wow.blocked)
        LeaveCombat()
        assert.is_false(ring:IsOpen())
        assert.same({}, wow.blocked)
      end)
    end

    it("in combat B and a second tap still close it while a window is open", function()
      Tap()
      EnterCombat()
      wow.bagsOpen = true
      wow.AdvanceTime(0.5)
      wow.PressKey("PAD2")
      assert.is_false(ring:IsOpen())
      Tap()
      assert.is_true(ring:IsOpen())
      Tap()
      assert.is_false(ring:IsOpen())
      assert.same({}, wow.blocked)
    end)

    it("a combat close is dropped once no ring is open, so a reopened ring stays open at regen", function()
      Tap()
      EnterCombat()
      wow.FireEvent("CINEMATIC_START") -- marks a pending close
      wow.PressKey("PAD2")
      assert.is_false(ring:IsOpen())
      Tap()
      assert.is_true(ring:IsOpen())
      LeaveCombat()
      assert.is_true(ring:IsOpen())
      assert.same({}, wow.blocked)
    end)

    it("a combat close still applies at regen while the ring stays open", function()
      Tap()
      EnterCombat()
      wow.FireEvent("CINEMATIC_START")
      LeaveCombat()
      assert.is_false(ring:IsOpen())
    end)

    it("death/vehicle/pet battle still close it through the state driver", function()
      Tap()
      EnterCombat()
      wow.SetMacroConditions({ ["@player"] = { dead = true } })
      assert.is_false(ring:IsOpen())
      assert.same({}, wow.blocked)
    end)
  end)

  describe("ring editor check (spec 025 AC2)", function()
    local ring, Editor

    before_each(function()
      wow.SetStick(STICK, 0, 0)
      ring = Rings.Get("1")
      Editor = ns.RingEditor
    end)

    after_each(function()
      assert.same({}, wow.blocked)
      assert.same({}, wow.errors)
    end)

    local function Run(seconds)
      for _ = 1, math.floor(seconds / 0.05 + 0.5) do wow.AdvanceTime(0.05) end
    end

    -- Counts calls to the editor's HoldsKeys, which returns `shown` (or raises when it's "raise").
    local function StubShown(shown)
      local stub = { calls = 0 }
      Editor.HoldsKeys = function()
        stub.calls = stub.calls + 1
        if stub.shown == "raise" then error("boom") end
        return stub.shown
      end
      stub.shown = shown
      return stub
    end

    for _, style in ipairs({ "ring", "flyout" }) do
      describe(style .. " style", function()
        before_each(function()
          assert.is_true((Rings.SetStyle(ring, style)))
          assert.equal(style, ring.style)
        end)

        it("a ring opened while the editor is shown stays open for 0.15 s, then closes within 0.25 s", function()
          assert.is_true(Editor.Open())
          assert.is_true(Editor.IsShown())
          Tap()
          assert.is_true(ring:IsOpen())
          wow.AdvanceTime(0.15)
          assert.is_true(ring:IsOpen())
          wow.AdvanceTime(0.1)
          assert.is_false(ring:IsOpen())
        end)

        for _, name in ipairs({ "SettingsWindow", "WhatsNew" }) do
          it("the same with " .. name .. ": opening it closes a ring, and so does the check", function()
            local Window = ns[name]
            Tap()
            assert.is_true(Window.Open())
            assert.is_false(ring:IsOpen())
            Tap()
            wow.AdvanceTime(0.15)
            assert.is_true(ring:IsOpen())
            wow.AdvanceTime(0.1)
            assert.is_false(ring:IsOpen())
            Window.Close()
            Tap()
            Run(1)
            assert.is_true(ring:IsOpen())
          end)
        end

        it("opening the editor with a ring open closes the ring, and so does the editor check", function()
          Tap()
          assert.is_true(ring:IsOpen())
          assert.is_true(Editor.Open())
          assert.is_false(ring:IsOpen())
          Editor.Close()
          -- The check itself, for an editor shown without Open's own close.
          Tap()
          local stub = StubShown(false)
          Run(0.5)
          assert.is_true(ring:IsOpen())
          stub.shown = true
          wow.AdvanceTime(0.25)
          assert.is_false(ring:IsOpen())
        end)

        it("with the editor hidden again, rings stay open", function()
          assert.is_true(Editor.Open())
          Editor.Close()
          assert.is_false(Editor.IsShown())
          Tap()
          Run(1)
          assert.is_true(ring:IsOpen())
        end)

        it("only true counts as shown", function()
          for _, value in ipairs({ 1, "true", {}, false }) do
            StubShown(value)
            Tap()
            Run(0.5)
            assert.is_true(ring:IsOpen(), tostring(value))
            wow.PressKey("PAD2")
          end
        end)
      end)
    end

    it("in combat it reads nothing and closes nothing, then or at PLAYER_REGEN_ENABLED", function()
      local stub = StubShown(true)
      Tap()
      EnterCombat()
      stub.calls = 0
      Run(1)
      assert.is_true(ring:IsOpen())
      assert.equal(0, stub.calls)
      LeaveCombat()
      assert.is_true(ring:IsOpen()) -- no pending close was set
      stub.shown = false
      Run(1)
      assert.is_true(ring:IsOpen())
    end)

    it("a ring reopened in combat after it stays open at PLAYER_REGEN_ENABLED", function()
      StubShown(true)
      Tap()
      EnterCombat()
      Run(0.5)
      wow.PressKey("PAD2")
      assert.is_false(ring:IsOpen())
      Tap()
      Run(0.5)
      assert.is_true(ring:IsOpen())
      LeaveCombat()
      assert.is_true(ring:IsOpen())
    end)

    it("a check that comes due in combat doesn't close the ring the moment combat ends", function()
      local stub = StubShown(true)
      Tap()
      EnterCombat()
      wow.AdvanceTime(0.25) -- a check comes due and reads nothing
      LeaveCombat()
      assert.is_true(ring:IsOpen())
      stub.calls = 0
      wow.AdvanceTime(0.25) -- the next check, out of combat
      assert.equal(1, stub.calls)
      assert.is_false(ring:IsOpen())
    end)

    for _, case in ipairs({
      { "a missing editor module", function() ns.RingEditor = nil end },
      { "an editor module that isn't a table", function() ns.RingEditor = true end },
      { "a missing HoldsKeys", function() Editor.HoldsKeys = nil end },
      { "a HoldsKeys that isn't a function", function() Editor.HoldsKeys = true end },
      { "a HoldsKeys that raises", function() StubShown("raise") end },
      { "a missing Settings window module", function() ns.SettingsWindow = nil end },
      { "a missing What's New module", function() ns.WhatsNew = nil end },
      { "a Settings window read that raises",
        function() ns.SettingsWindow.HoldsKeys = function() error("boom") end end },
    }) do
      it(case[1] .. " closes nothing and raises nothing", function()
        case[2]()
        Tap()
        assert.has_no.errors(function() Run(1) end)
        assert.is_true(ring:IsOpen())
        ns.RingEditor = Editor
      end)
    end

    it("runs only while a ring is open, every 0.2 s", function()
      local stub = StubShown(false)
      Run(1)
      assert.equal(0, stub.calls)
      Tap()
      wow.AdvanceTime(0.15)
      assert.equal(0, stub.calls)
      wow.AdvanceTime(0.06)
      assert.equal(1, stub.calls)
      wow.AdvanceTime(0.15)
      assert.equal(1, stub.calls)
      wow.AdvanceTime(0.06)
      assert.equal(2, stub.calls)
      wow.PressKey("PAD2")
      Run(1)
      assert.equal(2, stub.calls)
    end)

    it("an error closing from the editor check is reported once and doesn't stop the press check", function()
      local stub = StubShown(true)
      local realCloseAll, tries = ns.Ring.CloseAll, 0
      ns.Ring.CloseAll = function()
        tries = tries + 1
        error("boom")
      end
      Tap()
      wow.AdvanceTime(0.25)
      Run(1)
      assert.same({ 1, 1 }, { tries, #wow.errors })
      assert.truthy(tostring(wow.errors[1]):find("boom", 1, true))
      wow.errors = {}
      ns.Ring.CloseAll = realCloseAll
      stub.shown = false
      assert.is_true(ring:IsOpen())
      local function Frame() wow.RunOnUpdate(0.01) end
      wow.SetKeyDown("PAD3", true)
      Frame()
      wow.SetKeyDown("PAD3", false)
      Frame()
      Frame()
      assert.is_false(ring:IsOpen())
    end)
  end)

  describe("settings switch (AC12)", function()
    local ring

    before_each(function()
      wow.SetStick(STICK, 0, 0)
      ring = Rings.Get("1")
    end)

    it("IsEnabled reads SofaboundDB.rings.enabled, default on", function()
      assert.is_true(SofaboundDB.rings.enabled)
      assert.is_true(Rings.IsEnabled())
      SofaboundDB.rings.enabled = false
      assert.is_false(Rings.IsEnabled())
    end)

    it("a saved false starts with taps refused", function()
      ns = wow.LoadAndInit({ savedVariables = {
        SofaboundDB = { rings = { enabled = false } }, SofaboundCharDB = SavedWith(THREE).SofaboundCharDB,
      } })
      Tap()
      assert.is_false(ns.Rings.Get("1"):IsOpen())
      assert.is_false(ns.Ring.GetHeader():GetAttribute("rings-enabled"))
    end)

    it("off closes an open ring and refuses taps; on again works; contents kept", function()
      Tap()
      assert.is_true(ring:IsOpen())
      SofaboundDB.rings.enabled = false
      Rings.SettingsChanged()
      assert.is_false(ring:IsOpen())
      Tap()
      assert.is_false(ring:IsOpen())
      assert.equal(3, ring.button:GetAttribute("slice-count"))
      assert.equal(3, #SofaboundCharDB.rings.list[1].slices)
      SofaboundDB.rings.enabled = true
      Rings.SettingsChanged()
      Tap()
      assert.is_true(ring:IsOpen())
      assert.same({}, wow.blocked)
    end)

    it("off in combat waits for PLAYER_REGEN_ENABLED", function()
      Tap()
      EnterCombat()
      SofaboundDB.rings.enabled = false
      Rings.SettingsChanged()
      assert.is_true(ring:IsOpen())
      assert.same({}, wow.blocked)
      LeaveCombat()
      assert.is_false(ring:IsOpen())
      assert.is_false(ns.Ring.GetHeader():GetAttribute("rings-enabled"))
      Tap()
      assert.is_false(ring:IsOpen())
      assert.same({}, wow.blocked)
    end)
  end)

  describe("combat catch-up", function()
    it("init in combat (a /reload in combat) waits for PLAYER_REGEN_ENABLED", function()
      ns = wow.LoadAddon({ savedVariables = SavedWith(THREE) })
      wow.inCombat = true
      wow.FireEvent("ADDON_LOADED", wow.ADDON_NAME)
      assert.is_nil(_G.SofaboundRing1)
      assert.is_false(ns.Rings.IsAvailable())
      assert.same({}, wow.blocked)
      wow.FireEvent("BAG_UPDATE_DELAYED")
      wow.FireEvent("CINEMATIC_START")
      ns.Rings.SettingsChanged()
      assert.same({}, wow.blocked)
      LeaveCombat()
      local ring = ns.Rings.Get("1")
      assert.is_not_nil(ring)
      assert.equal(3, ring.button:GetAttribute("slice-count"))
      assert.is_true(ns.Ring.GetHeader():GetAttribute("rings-enabled"))
      assert.equal(STICK, ns.Ring.GetHeader():GetAttribute("stick-index"))
      assert.same({}, wow.blocked)
      assert.same({}, wow.chat)
    end)

    it("a marked rebuild applies the saved slices at PLAYER_REGEN_ENABLED", function()
      local ring = Rings.Get("1")
      EnterCombat()
      table.remove(ring.record.slices, 2)
      Rings.MarkRebuild("1")
      assert.equal(3, ring.button:GetAttribute("slice-count"))
      LeaveCombat()
      assert.same({ { "item", "item:111" }, { "item", "item:333" } }, Slices(ring.button))
      assert.same({}, wow.blocked)
    end)

    it("a marked ring that no longer differs is skipped, and stays open (spec 044)", function()
      local ring = Rings.Get("1")
      wow.SetStick(STICK, 0, 0)
      Tap()
      EnterCombat()
      Rings.MarkRebuild("1")
      LeaveCombat()
      assert.is_true(ring:IsOpen())
      -- The mark is gone: a later change isn't applied without a new one.
      table.remove(ring.record.slices, 2)
      LeaveCombat()
      assert.equal(3, ring.button:GetAttribute("slice-count"))
      assert.is_true(ring:IsOpen())
    end)

    it("refreshes the stick index at PLAYER_REGEN_ENABLED and on controller events out of combat", function()
      local header = ns.Ring.GetHeader()
      wow.stickConfigNames = { [0] = "Movement", [1] = "Other", [2] = "Camera" }
      wow.SetStick(3, 0, 0)
      EnterCombat()
      wow.FireEvent("GAME_PAD_CONNECTED")
      assert.equal(2, header:GetAttribute("stick-index"))
      LeaveCombat()
      assert.equal(3, header:GetAttribute("stick-index"))
      wow.stickConfigNames = { [0] = "Movement", [1] = "Camera" }
      wow.FireEvent("GAME_PAD_ACTIVE_CHANGED")
      assert.equal(2, header:GetAttribute("stick-index"))
      wow.stickConfigNames = { [0] = "Camera" }
      wow.FireEvent("GAME_PAD_CONNECTED")
      assert.equal(1, header:GetAttribute("stick-index"))
      assert.same({}, wow.blocked)
    end)
  end)

  describe("display updates", function()
    local EVENTS = { "BAG_UPDATE_DELAYED", "SPELL_UPDATE_COOLDOWN", "BAG_UPDATE_COOLDOWN", "SPELLS_CHANGED",
      "GET_ITEM_INFO_RECEIVED", "ITEM_DATA_LOAD_RESULT", "PLAYER_EQUIPMENT_CHANGED" }

    for _, event in ipairs(EVENTS) do
      it(event .. " redraws open rings only, in and out of combat", function()
        wow.SetStick(STICK, 0, 0)
        local ring = Rings.Get("1")
        local calls = {}
        ns.RingDisplay.Update = function(r) calls[#calls + 1] = r end
        wow.FireEvent(event)
        assert.equal(0, #calls)
        Tap()
        calls = {}
        wow.FireEvent(event)
        assert.same({ ring }, calls)
        EnterCombat()
        wow.FireEvent(event)
        assert.equal(2, #calls)
        assert.same({}, wow.blocked)
      end)
    end

    it("a real redraw in combat changes the count text with nothing blocked", function()
      wow.items[111] = { spell = true, name = "Bread", icon = 1, count = 5 }
      wow.SetStick(STICK, 0, 0)
      Tap()
      EnterCombat()
      wow.items[111].count = 2
      assert.has_no.errors(function() wow.FireEvent("BAG_UPDATE_DELAYED") end)
      assert.same({}, wow.blocked)
    end)

    for _, event in ipairs({ "SPELL_DATA_LOAD_RESULT", "SPELL_TEXT_UPDATE" }) do
      it(event .. " fills in a spell's rank on an open ring (spec 014 AC4)", function()
        wow.spells[222] = { name = "Heal", icon = 5, known = true, usable = true }
        wow.SetStick(STICK, 0, 0)
        Tap()
        local ring = Rings.Get("1")
        assert.equal("Heal", ring.display.infos[2].displayName)
        assert.same({ 222 }, wow.spellLoadRequests)
        wow.spells[222].subtext = "Rank 4"
        EnterCombat()
        wow.FireEvent(event)
        assert.equal("Heal (Rank 4)", ring.display.infos[2].displayName)
        assert.equal("Heal", ring.display.infos[2].name)
        assert.same({ 222 }, wow.spellLoadRequests)
        assert.same({}, wow.blocked)
      end)
    end

    it("/sofa ring list keeps the plain spell name (spec 014 AC3)", function()
      wow.spells[222] = { name = "Heal", icon = 5, known = true, usable = true, subtext = "Rank 4" }
      SlashCmdList.SOFABOUND("ring 1 list")
      assert.is_true(Count("Heal (spell)") > 0)
      assert.equal(0, Count("Rank 4"))
    end)

    it("without RingDisplay the events do nothing", function()
      ns.RingDisplay = nil
      wow.SetStick(STICK, 0, 0)
      Tap()
      assert.has_no.errors(function() wow.FireEvent("BAG_UPDATE_DELAYED") end)
    end)
  end)

  describe("missing APIs", function()
    -- `remove` runs before the files load (`beforeLoad`), and again just before ADDON_LOADED.
    local function InitWithout(remove, beforeLoad)
      ns = wow.LoadAddon({ savedVariables = SavedWith(THREE), beforeLoad = beforeLoad })
      wow.InstallGamepadUI()
      wow.InstallSettings()
      if remove then remove() end
      assert.has_no.errors(function() wow.FireEvent("ADDON_LOADED", wow.ADDON_NAME) end)
      return ns
    end

    local CASES = {
      { "SecureHandlerWrapScript", function() _G.SecureHandlerWrapScript = nil end },
      { "SecureHandlerExecute", function() _G.SecureHandlerExecute = nil end },
      { "SecureHandlerSetFrameRef", function() _G.SecureHandlerSetFrameRef = nil end },
      { "RegisterStateDriver", function() _G.RegisterStateDriver = nil end },
      { "C_GamePad", function() _G.C_GamePad = nil end },
      { "C_GamePad.GetDeviceMappedState", function() _G.C_GamePad.GetDeviceMappedState = nil end },
    }

    for _, case in ipairs(CASES) do
      it("without " .. case[1] .. ": one message, no ring frames, other features unaffected", function()
        InitWithout(case[2])
        assert.equal(1, Count(UNAVAILABLE))
        assert.is_nil(_G.SofaboundRing1)
        assert.is_nil(_G.SofaboundRing1_Close)
        assert.is_false(HasSecureHandlerFrame())
        assert.is_false(ns.Rings.IsAvailable())
        assert.is_nil(ns.Rings.Get("1"))
        assert.has_no.errors(function()
          ns.Rings.SettingsChanged()
          wow.FireEvent("CINEMATIC_START")
          wow.FireEvent("BAG_UPDATE_DELAYED")
          wow.FireEvent("GAME_PAD_CONNECTED")
          LeaveCombat()
          EnterCombat()
          LeaveCombat()
        end)
        assert.equal(1, Count(UNAVAILABLE))
        -- The rest of the addon loaded: the Options page, the Settings window with every page, and
        -- bumper switching's saved state.
        assert.equal(1, #wow.settingsUI.addOnCategories)
        assert.is_true(ns.SettingsWindow.Open())
        assert.equal(5, #ns.SettingsData.Pages())
        assert.is_true(ns.TabSwitch.IsEnabled())
        assert.is_true(ns.AHBuyConfirm.IsEnabled())
        -- Saved rings untouched.
        assert.same(THREE, SofaboundCharDB.rings.list[1].slices)
      end)
    end

    it("CreateFrame raising on a secure template turns rings off with one message", function()
      -- Files cache CreateFrame at load, so it's replaced before they load.
      InitWithout(nil, function()
        local create = _G.CreateFrame
        _G.CreateFrame = function(frameType, name, parent, template)
          if template == "SecureActionButtonTemplate" then error("Couldn't find inherited node") end
          return create(frameType, name, parent, template)
        end
      end)
      assert.equal(1, Count(UNAVAILABLE))
      assert.is_nil(_G.SofaboundRing1)
      assert.is_false(ns.Rings.IsAvailable())
      assert.is_nil(ns.Rings.Get("1"))
      local header = ns.Ring.GetHeader()
      if header then assert.is_false(header:GetAttribute("rings-enabled")) end
      LeaveCombat()
      assert.equal(1, Count(UNAVAILABLE))
    end)

    it("CreateFrame raising on SecureFrameTemplate: a tap opens nothing, nothing blocked", function()
      InitWithout(nil, function()
        local create = _G.CreateFrame
        _G.CreateFrame = function(frameType, name, parent, template)
          if template == "SecureFrameTemplate" then error("Couldn't find inherited node") end
          return create(frameType, name, parent, template)
        end
      end)
      assert.equal(1, Count(UNAVAILABLE))
      assert.is_false(ns.Rings.IsAvailable())
      assert.is_nil(ns.Rings.Get("1"))
      wow.SetStick(STICK, 0, 1)
      local mark = #wow.chat
      assert.has_no.errors(function()
        Tap()
        Tap()
        EnterCombat()
        Tap()
        Tap()
        LeaveCombat()
      end)
      assert.same({}, wow.secureActions)
      assert.same({}, wow.blocked)
      assert.equal(mark, #wow.chat)
    end)

    it("missing macro APIs don't turn rings off (only /sofa ring macro needs them)", function()
      assert.is_nil(_G.CreateMacro)
      assert.is_nil(_G.EditMacro)
      assert.is_nil(_G.GetMacroIndexByName)
      assert.is_true(Rings.IsAvailable())
      assert.is_not_nil(Rings.Get("1"))
      assert.equal(0, Count(UNAVAILABLE))
    end)
  end)

  it("Rings.lua and RingCommandHandler.lua never name Blizzard's controller menu or binding state", function()
    for _, file in ipairs({ "Rings.lua", "RingCommandHandler.lua" }) do
      local handle = assert(io.open("Sofabound/" .. file, "r"))
      local text = handle:read("*a")
      handle:close()
      assert.is_nil(text:find("[Ww]heel"), file)
      assert.is_nil(text:find("[Rr]adial"), file)
      assert.is_nil(text:find("GamepadMode", 1, true), file)
    end
  end)
end)

-- Several rings (spec 011 T4): no default ring, the first 8 created, Create and the slot-edit API.
describe("Rings: several rings (spec 011 T4)", function()
  local MAX_TEXT = "You already have 8 rings."
  local COMBAT = "Can't change rings in combat."
  local ns, Rings, changes

  local function Load(list)
    ns = wow.LoadAndInit({ savedVariables = { SofaboundCharDB = { rings = { list = list } } } })
    Rings = ns.Rings
    changes = {}
    Rings.OnChange(function(ring) changes[#changes + 1] = ring end)
    return ns
  end

  local function Rec(id, n)
    local slices = {}
    for i = 1, n or 0 do slices[i] = { kind = "item", id = 100 + i } end
    return { id = id, slices = slices }
  end

  local function Ids(rings)
    local ids = {}
    for i, ring in ipairs(rings) do ids[i] = ring.id end
    return ids
  end

  -- Spec 025 removed the page order: the header never has a page attribute.
  local function NoPageAttributes()
    for name in pairs(ns.Ring.GetHeader().attributes) do
      assert.is_nil(name:find("^page%-"), name)
    end
  end

  local function RingGlobals()
    local names = {}
    for name in pairs(_G) do
      if type(name) == "string" and name:find("^SofaboundRing") then names[#names + 1] = name end
    end
    return names
  end

  local function Items()
    for id = 101, 109 do wow.items[id] = { spell = true, name = "Thing" .. id, icon = 5000 + id, count = 1 } end
    wow.spells[900] = { name = "Renew", icon = 9, known = true, usable = true }
    wow.spells[902] = { name = "Smite", icon = 11, known = false, usable = false }
  end

  describe("load (AC3, AC4)", function()
    it("no saved data: an empty saved list and no SofaboundRing globals", function()
      ns = wow.LoadAndInit()
      assert.same({ list = {} }, SofaboundCharDB.rings)
      assert.same({}, RingGlobals())
      assert.same({}, ns.Rings.All())
      assert.is_true(ns.Rings.IsAvailable())
    end)

    it("creates every valid saved ring in saved order; bad and duplicate records stay untouched", function()
      local dup = { id = "FOOD", slices = { { kind = "item", id = 7 } } }
      local bad = { id = "Bad!", slices = { { kind = "item", id = 8 } } }
      Load({ Rec("1", 3), Rec("Food", 2), dup, bad })
      assert.same({ "1", "Food" }, Ids(Rings.All()))
      assert.equal(3, _G.SofaboundRing1:GetAttribute("slice-count"))
      assert.equal(2, _G.SofaboundRingFood:GetAttribute("slice-count"))
      assert.same({ id = "FOOD", slices = { { kind = "item", id = 7 } } }, SofaboundCharDB.rings.list[3])
      assert.same({ id = "Bad!", slices = { { kind = "item", id = 8 } } }, SofaboundCharDB.rings.list[4])
      assert.equal(dup, SofaboundCharDB.rings.list[3])
      assert.equal(4, #SofaboundCharDB.rings.list)
      NoPageAttributes()
      assert.is_nil(_G.SofaboundRing_PagePrev) -- spec 025: the page buttons are never made
      assert.is_nil(_G.SofaboundRing_PageNext)
    end)

    it("ten valid saved rings: the first 8 created, the last 2 kept and not created", function()
      local list = {}
      for i = 1, 10 do list[i] = Rec("R" .. i, 1) end
      local nine, ten = Rec("R9", 1), Rec("R10", 1)
      Load(list)
      assert.same({ "R1", "R2", "R3", "R4", "R5", "R6", "R7", "R8" }, Ids(Rings.All()))
      assert.is_nil(_G.SofaboundRingR9)
      assert.is_nil(_G.SofaboundRingR10)
      assert.is_nil(Rings.Get("R9"))
      assert.same(nine, SofaboundCharDB.rings.list[9])
      assert.same(ten, SofaboundCharDB.rings.list[10])
      NoPageAttributes()
    end)

    it("a second load of the same saved data gives the same result", function()
      local list = {}
      for i = 1, 10 do list[i] = Rec("R" .. i, i % 2) end
      Load(list)
      local saved = Copy(SofaboundCharDB)
      local ids = Ids(Rings.All())
      Load(SofaboundCharDB.rings.list)
      assert.same(saved, SofaboundCharDB)
      assert.same(ids, Ids(Rings.All()))
    end)

    it("an upgraded v0.6.x ring 1 keeps its slices and macro icon", function()
      Load({ { id = "1", slices = { { kind = "spell", id = 900 } }, macroIcon = 4242 } })
      assert.same({ { id = "1", slices = { { kind = "spell", id = 900 } }, macroIcon = 4242 } },
        SofaboundCharDB.rings.list)
      assert.equal(900, _G.SofaboundRing1:GetAttribute("slice-1-value"))
    end)

    it("CREATABLE is gone", function()
      Load({})
      assert.is_nil(Rings.CREATABLE)
    end)
  end)

  describe("Create (AC5)", function()
    it("on {1, Food} makes 2, appended, with its button and no macro calls", function()
      Load({ Rec("1", 1), Rec("Food", 0) })
      wow.InstallMacros()
      local ok, ring = Rings.Create()
      assert.is_true(ok)
      assert.equal("2", ring.id)
      assert.equal(ring, Rings.Get("2"))
      assert.equal(_G.SofaboundRing2, ring.button)
      assert.same({ id = "2", slices = {} }, SofaboundCharDB.rings.list[3])
      assert.equal(SofaboundCharDB.rings.list[3], ring.record)
      assert.same({ "1", "Food", "2" }, Ids(Rings.All()))
      assert.same({}, wow.macroCalls)
      assert.same({ ring }, changes)
      NoPageAttributes()
    end)

    it("with no rings makes 1; the next is 2", function()
      Load({})
      assert.equal("1", select(2, Rings.Create()).id)
      assert.equal("2", select(2, Rings.Create()).id)
      assert.same({ { id = "1", slices = {} }, { id = "2", slices = {} } }, SofaboundCharDB.rings.list)
      assert.equal(2, #changes)
    end)

    it("with 8 usable records (hidden ones count) it's refused and nothing is saved", function()
      local list = {}
      for i = 1, 8 do list[i] = Rec("R" .. i) end
      Load(list)
      local before = Copy(SofaboundCharDB)
      assert.same({ false, MAX_TEXT }, { Rings.Create() })
      assert.same(before, SofaboundCharDB)
      list = {}
      for i = 1, 9 do list[i] = Rec("R" .. i) end
      Load(list)
      before = Copy(SofaboundCharDB)
      assert.same({ false, MAX_TEXT }, { Rings.Create() })
      assert.same(before, SofaboundCharDB)
      assert.same({}, changes)
    end)

    it("in combat it's refused and nothing is saved", function()
      Load({ Rec("1", 1) })
      local before = Copy(SofaboundCharDB)
      wow.inCombat = true
      assert.same({ false, COMBAT }, { Rings.Create() })
      assert.same(before, SofaboundCharDB)
      assert.is_nil(_G.SofaboundRing2)
      assert.same({}, changes)
      assert.same({}, wow.blocked)
    end)

    it("a foreign global with the new ring's name: refused and the record is taken back", function()
      Load({ Rec("1", 1) })
      _G.SofaboundRing2 = {}
      finally(function() _G.SofaboundRing2 = nil end) -- not a stub frame: Reset wouldn't clear it
      local before = Copy(SofaboundCharDB)
      local ok, message = Rings.Create()
      assert.is_false(ok)
      assert.equal("Couldn't create Ring 2.", message)
      assert.same(before, SofaboundCharDB)
      assert.same({ "1" }, Ids(Rings.All()))
      assert.same({}, changes)
    end)

    it("refused while rings are unavailable", function()
      ns = wow.LoadAndInit({ beforeLoad = function() _G.SecureHandlerWrapScript = nil end })
      local ok, message = ns.Rings.Create()
      assert.is_false(ok)
      assert.equal("Controller Item Rings isn't available on this client.", message)
      assert.same({ list = {} }, SofaboundCharDB.rings)
    end)
  end)

  describe("CreateRing and retired instances", function()
    it("a reused instance gets one watcher and takes its list place", function()
      Load({ Rec("1", 1) })
      local idle = ns.Ring.New(Rec("Food"))
      idle:SetSlices({ { kind = "item", id = 101 } })
      assert.is_true(idle:Retire())
      local children = #idle.frame.children
      local ring = Rings.CreateRing(Rec("Food", 1))
      assert.equal(idle, ring)
      assert.is_not_nil(ring.watcher)
      assert.equal(children + 1, #idle.frame.children)
      assert.same({ "1", "Food" }, Ids(Rings.All()))
      assert.equal(1, ring.button:GetAttribute("slice-count"))
    end)

    it("a reused instance that already has a watcher doesn't get a second", function()
      Load({ Rec("1", 1) })
      local idle = ns.Ring.New(Rec("Food"))
      local marker = _G.CreateFrame("Frame", nil, idle.frame)
      idle.watcher = marker
      idle:Retire()
      local children = #idle.frame.children
      assert.equal(idle, Rings.CreateRing(Rec("Food", 1)))
      assert.equal(marker, idle.watcher)
      assert.equal(children, #idle.frame.children)
    end)
  end)

  describe("AddEntry (AC9)", function()
    local one

    before_each(function()
      Load({ Rec("1", 0) })
      Items()
      wow.InstallMacros()
      wow.macros.character[1] = {
        name = "SB Ring 1", icon = 134400, body = "/click SofaboundRing1", perCharacter = true,
      }
      one = Rings.Get("1")
    end)

    it("adds a valid item: saved, attributes rebuilt, macro icon synced, listeners once", function()
      local ok, message = Rings.AddEntry(one, "item", 101)
      assert.is_true(ok)
      assert.equal("Added Thing101 to Ring 1 (slice 1).", message)
      assert.same({ { kind = "item", id = 101 } }, SofaboundCharDB.rings.list[1].slices)
      assert.equal(1, one.button:GetAttribute("slice-count"))
      assert.equal("item:101", one.button:GetAttribute("slice-1-value"))
      assert.equal(5101, wow.macros.character[1].icon)
      assert.equal(5101, SofaboundCharDB.rings.list[1].macroIcon)
      assert.same({ { kind = "edit", index = 121, icon = 5101 } }, wow.macroCalls)
      NoPageAttributes()
      assert.same({ one }, changes)
    end)

    it("adds a known spell", function()
      local ok, message = Rings.AddEntry(one, "spell", 900)
      assert.is_true(ok)
      assert.equal("Added Renew to Ring 1 (slice 1).", message)
      assert.equal(900, one.button:GetAttribute("slice-1-value"))
      assert.equal(9, wow.macros.character[1].icon)
    end)

    it("refuses an unknown item, an unknown spell, a duplicate and a 9th, saving nothing", function()
      local cases = {
        { "item", 999999, "No item with ID 999999 exists." },
        { "spell", 902, "You don't know Smite." },
      }
      for _, case in ipairs(cases) do
        local before = Copy(SofaboundCharDB)
        assert.same({ false, case[3] }, { Rings.AddEntry(one, case[1], case[2]) })
        assert.same(before, SofaboundCharDB)
      end
      assert.is_true((Rings.AddEntry(one, "item", 101)))
      local before = Copy(SofaboundCharDB)
      assert.same({ false, "Thing101 is already in Ring 1." }, { Rings.AddEntry(one, "item", 101) })
      assert.same(before, SofaboundCharDB)
      for id = 102, 108 do assert.is_true((Rings.AddEntry(one, "item", id))) end
      before = Copy(SofaboundCharDB)
      local calls = #wow.macroCalls
      assert.same({ false, "Ring 1 is full (8 slices). Remove one first." }, { Rings.AddEntry(one, "item", 109) })
      assert.same(before, SofaboundCharDB)
      assert.equal(calls, #wow.macroCalls)
      assert.equal(8, #changes)
    end)

    describe("emote slices (spec 030)", function()
      before_each(function()
        wow.InstallEmotes()
        ns.RingEmotes.ResetCache()
      end)

      after_each(function()
        ns.RingEmotes.ResetCache()
      end)

      it("saves { kind = emote, id = token } and says Added Dance", function()
        local ok, message = Rings.AddEntry(one, "emote", "DANCE")
        assert.is_true(ok)
        assert.equal("Added Dance to Ring 1 (slice 1).", message)
        assert.same({ { kind = "emote", id = "DANCE" } }, SofaboundCharDB.rings.list[1].slices)
        assert.same({ one }, changes)
      end)

      it("refuses a duplicate, saving nothing more", function()
        assert.is_true((Rings.AddEntry(one, "emote", "DANCE")))
        local before = Copy(SofaboundCharDB)
        assert.same({ false, "Dance is already in Ring 1." }, { Rings.AddEntry(one, "emote", "DANCE") })
        assert.same(before, SofaboundCharDB)
      end)

      it("refuses junk tokens and a string ID for any other kind", function()
        local before = Copy(SofaboundCharDB)
        for _, id in ipairs({ "dance", "", string.rep("A", 33), "A B", 5, true }) do
          assert.same({ false, "Couldn't add that." }, { Rings.AddEntry(one, "emote", id) }, tostring(id))
        end
        for _, kind in ipairs({ "item", "spell", "mount", "pet", "toy" }) do
          assert.same({ false, "Couldn't add that." }, { Rings.AddEntry(one, kind, "DANCE") }, kind)
        end
        assert.same({ false, "Couldn't add that." }, { Rings.AddEntry(one, "emote", nil) })
        assert.same(before, SofaboundCharDB)
        assert.same({}, changes)
      end)

      it("accepts a token that isn't in Blizzard's lists", function()
        local ok, message = Rings.AddEntry(one, "emote", "GONE")
        assert.is_true(ok)
        assert.equal("Added Gone to Ring 1 (slice 1).", message)
      end)

      it("refuses a ninth slice", function()
        for i = 1, 8 do assert.is_true((Rings.AddEntry(one, "emote", "E" .. i))) end
        local before = Copy(SofaboundCharDB)
        assert.same({ false, "Ring 1 is full (8 slices). Remove one first." },
          { Rings.AddEntry(one, "emote", "DANCE") })
        assert.same(before, SofaboundCharDB)
      end)

      it("gives the ring macro the emote icon when slice 1 is an emote", function()
        assert.is_true((Rings.AddEntry(one, "emote", "DANCE")))
        assert.equal(3750314, Rings.WantedIcon(SofaboundCharDB.rings.list[1]))
        assert.equal(3750314, wow.macros.character[1].icon)
      end)
    end)

    describe("macro slices (spec 042 AC4)", function()
      before_each(function()
        wow.macros.account = {
          { name = "Heal", icon = 77, body = "/cast Heal" },
          { name = "Open", icon = 78, body = "/dance\n/click sofaboundring1" },
        }
      end)

      it("adds one, by its plain name", function()
        wow.macros.character[2] = { name = "Heal", icon = 79, body = "/wave", perCharacter = true }
        assert.same({ true, "Added Heal to Ring 1 (slice 1)." }, { Rings.AddEntry(one, "macro", "account:Heal") })
        assert.same({ { kind = "macro", id = "account:Heal" } }, SofaboundCharDB.rings.list[1].slices)
        assert.same({ { "macro", 1 } }, Slices(one.button))
        assert.equal(77, wow.macros.character[2].icon) -- the ring macro follows slice 1, as for every kind
        assert.same({ one }, changes)
      end)

      it("refuses a ring macro, a missing one, a duplicate and a ninth, saving nothing", function()
        local RING_MACRO = "Rings can't hold a macro that opens a ring."
        assert.is_true((Rings.AddEntry(one, "macro", "account:Heal")))
        local before = Copy(SofaboundCharDB)
        for id, message in pairs({ ["account:Open"] = RING_MACRO, ["character:SB Ring 1"] = RING_MACRO,
          ["account:Gone"] = "Couldn't add that.", ["character:Heal"] = "Couldn't add that.",
          ["Heal"] = "Couldn't add that.", ["account:Heal"] = "Heal is already in Ring 1." }) do
          assert.same({ false, message }, { Rings.AddEntry(one, "macro", id) }, id)
        end
        assert.same(before, SofaboundCharDB)
        for id = 101, 107 do assert.is_true((Rings.AddEntry(one, "item", id))) end
        wow.macros.account[1] = { name = "Wave", icon = 1, body = "/wave" }
        before = Copy(SofaboundCharDB)
        assert.same({ false, "Ring 1 is full (8 slices). Remove one first." },
          { Rings.AddEntry(one, "macro", "account:Wave") })
        assert.same(before, SofaboundCharDB)
      end)

      it("reads the macros again: one edited to open a ring since the last scan is refused", function()
        assert.equal(1, #ns.RingMacros.List())
        wow.macros.account[1].body = "/click SofaboundRing1"
        assert.same({ false, "Rings can't hold a macro that opens a ring." },
          { Rings.AddEntry(one, "macro", "account:Heal") })
        assert.same({}, one.record.slices)
      end)
    end)

    it("refuses garbage, a ring that isn't registered, and combat", function()
      local before = Copy(SofaboundCharDB)
      local garbage = { { "bogus", 1 }, { "mount", 1 }, { "pet", 0 }, { "toy", "5" }, { "item", "101" },
        { "item", nil }, { nil, nil }, { "spell", 0 / 0 } }
      for _, args in ipairs(garbage) do
        local ok = Rings.AddEntry(one, args[1], args[2])
        assert.is_false(ok)
      end
      assert.same({ false, "That ring no longer exists." }, { Rings.AddEntry({ key = "1" }, "item", 101) })
      assert.same({ false, "That ring no longer exists." }, { Rings.AddEntry(nil, "item", 101) })
      wow.inCombat = true
      assert.same({ false, COMBAT }, { Rings.AddEntry(one, "item", 101) })
      assert.same(before, SofaboundCharDB)
      assert.same({}, changes)
      assert.same({}, wow.blocked)
    end)
  end)

  describe("slot edits (AC10, AC11)", function()
    local one, food

    local function Values(ring)
      local list = {}
      for i = 1, ring.button:GetAttribute("slice-count") do
        list[i] = ring.button:GetAttribute("slice-" .. i .. "-value")
      end
      return list
    end

    local function SavedIDs(ring)
      local list = {}
      for i, slice in ipairs(ring.record.slices) do list[i] = slice.id end
      return list
    end

    before_each(function()
      Load({ Rec("1", 4), Rec("Food", 0) })
      Items()
      one, food = Rings.Get("1"), Rings.Get("Food")
    end)

    it("MoveSlot shifts the slices between, saved and on the button", function()
      local ok, message = Rings.MoveSlot(one, 1, 3)
      assert.is_true(ok)
      assert.equal("Moved Thing101 to slot 3 of Ring 1.", message)
      assert.same({ 102, 103, 101, 104 }, SavedIDs(one))
      assert.same({ "item:102", "item:103", "item:101", "item:104" }, Values(one))
      assert.is_true((Rings.MoveSlot(one, 4, 1)))
      assert.same({ 104, 102, 103, 101 }, SavedIDs(one))
      assert.equal(2, #changes)
    end)

    it("SwapSlots swaps two slices, saved and on the button", function()
      local ok, message = Rings.SwapSlots(one, 1, 3)
      assert.is_true(ok)
      assert.equal("Swapped slots 1 and 3 of Ring 1.", message)
      assert.same({ 103, 102, 101, 104 }, SavedIDs(one))
      assert.same({ "item:103", "item:102", "item:101", "item:104" }, Values(one))
      assert.same({ one }, changes)
    end)

    it("RemoveSlot shifts the later slices down", function()
      local ok, message = Rings.RemoveSlot(one, 2)
      assert.is_true(ok)
      assert.equal("Removed Thing102 from Ring 1.", message)
      assert.same({ 101, 103, 104 }, SavedIDs(one))
      assert.same({ "item:101", "item:103", "item:104" }, Values(one))
      assert.same({ one }, changes)
    end)

    it("ClearRing empties the ring", function()
      local ok, message = Rings.ClearRing(one)
      assert.is_true(ok)
      assert.equal("Ring 1 is now empty.", message)
      assert.same({}, SofaboundCharDB.rings.list[1].slices)
      assert.equal(0, one.button:GetAttribute("slice-count"))
      NoPageAttributes()
      assert.same({ one }, changes)
    end)

    it("filling an empty ring and emptying it again rebuilds it, in its list place", function()
      assert.is_true((Rings.AddEntry(food, "item", 105)))
      assert.equal(1, food.button:GetAttribute("slice-count"))
      assert.same({ "1", "Food" }, Ids(Rings.All()))
      assert.is_true((Rings.RemoveSlot(food, 1)))
      assert.equal(0, food.button:GetAttribute("slice-count"))
      NoPageAttributes()
      assert.same({ food, food }, changes)
    end)

    it("bad slots, an empty ring, a ring that isn't registered and combat are refused with nothing changed", function()
      local before = Copy(SofaboundCharDB)
      local NO_SLICE = "Ring 1 has no such slice. Pick 1 to 4 (see /sofa ring list)."
      for _, bad in ipairs({ 0, 5, 1.5, -1, "1", false }) do
        assert.same({ false, NO_SLICE }, { Rings.RemoveSlot(one, bad) })
        assert.same({ false, NO_SLICE }, { Rings.MoveSlot(one, bad, 1) })
        assert.same({ false, NO_SLICE }, { Rings.MoveSlot(one, 1, bad) })
        assert.same({ false, NO_SLICE }, { Rings.SwapSlots(one, bad, 1) })
        assert.same({ false, NO_SLICE }, { Rings.SwapSlots(one, 1, bad) })
      end
      local EMPTY = "Ring Food is empty. Add slices with /sofa rings."
      assert.same({ false, EMPTY }, { Rings.RemoveSlot(food, 1) })
      assert.same({ false, EMPTY }, { Rings.MoveSlot(food, 1, 1) })
      assert.same({ false, EMPTY }, { Rings.SwapSlots(food, 1, 1) })
      local stranger = { key = "1", names = one.names, record = one.record }
      for _, call in ipairs({ Rings.RemoveSlot, Rings.ClearRing }) do
        assert.same({ false, "That ring no longer exists." }, { call(stranger, 1) })
      end
      wow.inCombat = true
      assert.same({ false, COMBAT }, { Rings.RemoveSlot(one, 1) })
      assert.same({ false, COMBAT }, { Rings.MoveSlot(one, 1, 2) })
      assert.same({ false, COMBAT }, { Rings.SwapSlots(one, 1, 2) })
      assert.same({ false, COMBAT }, { Rings.ClearRing(one) })
      assert.same(before, SofaboundCharDB)
      assert.same({}, changes)
      assert.same({}, wow.blocked)
    end)

    it("slash add/remove/clear go through the API (listeners run)", function()
      SlashCmdList.SOFABOUND("ring 1 remove 1")
      SlashCmdList.SOFABOUND("ring Food add 105")
      SlashCmdList.SOFABOUND("ring Food clear")
      assert.same({ one, food, food }, changes)
      assert.same({ 102, 103, 104 }, SavedIDs(one))
      assert.same({}, SavedIDs(food))
    end)
  end)

  describe("WantedIcon and OnChange", function()
    it("WantedIcon gives slice 1's icon, the question mark for an empty ring, and never raises", function()
      Load({ Rec("1", 1) })
      Items()
      assert.equal(5101, Rings.WantedIcon(Rings.Get("1").record))
      assert.equal(134400, Rings.WantedIcon({ slices = {} }))
      assert.equal(134400, Rings.WantedIcon(nil))
      for _, garbage in ipairs({ 5, {}, { slices = 5 }, { slices = { 7 } }, { slices = { { kind = "x" } } } }) do
        assert.equal(134400, Rings.WantedIcon(garbage))
      end
    end)

    it("WantedIcon gives slice 1's icon for a mount, pet or toy, else the question mark ID (spec 015)", function()
      local function Collections()
        wow.mounts[7] = { name = "Swift Palomino", spellID = 23227, icon = 3001, isCollected = true }
        wow.petSpecies[40] = { name = "Bombay Cat", icon = 3002 }
        wow.pets = { { guid = "BattlePet-0-A", speciesID = 40 } }
        wow.toys[54452] = { name = "Toy Train Set", icon = 3003, owned = true }
      end
      Load({ { id = "1", slices = { { kind = "mount", id = 7 } } } })
      Collections()
      assert.equal(3001, Rings.WantedIcon({ slices = { { kind = "mount", id = 7 } } }))
      wow.mounts[7].isActive = true -- riding it never changes the saved macro icon
      assert.equal(3001, Rings.WantedIcon({ slices = { { kind = "mount", id = 7 } } }))
      assert.equal(3002, Rings.WantedIcon({ slices = { { kind = "pet", id = 40 } } }))
      assert.equal(3003, Rings.WantedIcon({ slices = { { kind = "toy", id = 54452 } } }))
      -- Unknown or uncached: the file ID, never EntryInfo's path fallback.
      for _, slice in ipairs({ { kind = "mount", id = 8 }, { kind = "pet", id = 41 }, { kind = "toy", id = 9 } }) do
        assert.equal(134400, Rings.WantedIcon({ slices = { slice } }), slice.kind)
      end
      wow.toys[54452].cached = false
      assert.equal(134400, Rings.WantedIcon({ slices = { { kind = "toy", id = 54452 } } }))
      -- A secret icon is never used.
      local real = _G.issecretvalue
      _G.issecretvalue = function(v) return v == 3001 end
      local ok, icon = pcall(Rings.WantedIcon, { slices = { { kind = "mount", id = 7 } } })
      _G.issecretvalue = real
      assert.is_true(ok)
      assert.equal(134400, icon)
      -- APIs missing: no error.
      _G.C_MountJournal, _G.C_PetJournal, _G.C_ToyBox, _G.C_Item = nil, nil, nil, nil
      for _, kind in ipairs({ "mount", "pet", "toy" }) do
        assert.equal(134400, Rings.WantedIcon({ slices = { { kind = kind, id = 7 } } }))
      end
      assert.same({}, wow.collectionWrites)
    end)

    it("/sofa ring list shows mount, pet and toy names (spec 015)", function()
      Load({ { id = "1", slices = {
        { kind = "mount", id = 7 }, { kind = "pet", id = 40 }, { kind = "toy", id = 54452 },
        { kind = "toy", id = 9 },
      } } })
      wow.mounts[7] = { name = "Swift Palomino", spellID = 23227, icon = 3001, isCollected = true }
      wow.petSpecies[40] = { name = "Bombay Cat", icon = 3002 }
      wow.toys[54452] = { name = "Toy Train Set", icon = 3003, owned = true }
      SlashCmdList.SOFABOUND("ring 1 list")
      assert.equal(1, Count("1. Swift Palomino (mount)"))
      assert.equal(1, Count("2. Bombay Cat (pet)"))
      assert.equal(1, Count("3. Toy Train Set (toy)"))
      assert.equal(1, Count("4. toy:9 (toy)"))
    end)

    it("OnChange ignores a non-function", function()
      Load({})
      assert.has_no.errors(function() Rings.OnChange(nil); Rings.OnChange("x") end)
      assert.is_true((Rings.Create()))
      assert.equal(1, #changes)
    end)
  end)
end)

-- Delete and rename (spec 011 T5): character macros, retired frames, the first hidden ring.
describe("Rings: delete and rename (spec 011 T5)", function()
  local COMBAT = "Can't change rings in combat."
  local NO_SUCH = "That ring no longer exists."
  local ID_RULES = "Ring IDs are 1-8 letters or digits, with no spaces or symbols."
  local BASE = 120 -- the macro fakes' MAX_ACCOUNT_MACROS
  local ns, Rings, changes

  local function Load(list)
    ns = wow.LoadAndInit({ savedVariables = { SofaboundCharDB = { rings = { list = list } } } })
    Rings = ns.Rings
    changes = {}
    Rings.OnChange(function(ring) changes[#changes + 1] = ring end)
    for id = 101, 109 do wow.items[id] = { spell = true, name = "Thing" .. id, icon = 5000 + id, count = 1 } end
    return ns
  end

  local function Rec(id, n, icon)
    local slices = {}
    for i = 1, n or 0 do slices[i] = { kind = "item", id = 100 + i } end
    return { id = id, slices = slices, macroIcon = icon }
  end

  local function Ids(rings)
    local ids = {}
    for i, ring in ipairs(rings) do ids[i] = ring.id end
    return ids
  end

  local function SavedIds()
    local ids = {}
    for i, record in ipairs(SofaboundCharDB.rings.list) do ids[i] = record.id end
    return ids
  end


  local function CharMacro(name, body, icon)
    local list = wow.macros.character
    list[#list + 1] = { name = name, icon = icon or 134400, body = body or "", perCharacter = true }
    table.sort(list, function(a, b) return a.name < b.name end)
  end

  local function AccountMacro(name, body)
    local list = wow.macros.account
    list[#list + 1] = { name = name, icon = 1, body = body or "", perCharacter = false }
    table.sort(list, function(a, b) return a.name < b.name end)
  end

  local function MacroNamed(list, name)
    for _, m in ipairs(wow.macros[list]) do
      if m.name == name then return m end
    end
    return nil
  end

  -- Opens the ring by its button name in Press A mode, aims at slot 1 and presses A; returns the used action.
  local function OpenAndUseSlot1(buttonName)
    wow.SetStick(STICK, 0, 0)
    local before = #wow.secureActions
    assert.is_true(ns.Ring.SetPressEnabled(true))
    wow.RunClickCommand(buttonName)
    wow.SetStick(STICK, 0, 1)
    wow.PressKey("PAD1")
    wow.SetStick(STICK, 0, 0)
    local action = wow.secureActions[before + 1]
    return action and { action.type, action.value } or nil
  end

  local function NoBindingsLeft()
    for _, keys in pairs(wow.overrideBindings) do
      for key in pairs(keys) do
        if key == "PAD1" or key == "PAD2" or key == "PADLSHOULDER" or key == "PADRSHOULDER" then return false end
      end
    end
    return true
  end

  describe("Delete (AC12)", function()
    it("deletes the ring, its saved record and this character's macro, never an account macro", function()
      Load({ Rec("1", 1), Rec("Food", 2, 5101) })
      wow.InstallMacros()
      AccountMacro("SB Ring Food", "/click SofaboundRingFood")
      CharMacro("SB Ring 1", "/click SofaboundRing1")
      CharMacro("SB Ring Food", "/click SofaboundRingFood")
      local food = Rings.Get("Food")
      local charIndex = _G.GetMacroIndexByName("SB Ring Food") -- the account one comes first
      assert.equal(1, charIndex)
      local ok, message = Rings.Delete("food")
      assert.is_true(ok)
      assert.equal("Deleted Ring Food and its macro SB Ring Food.", message)
      assert.same({ "1" }, SavedIds())
      assert.is_nil(Rings.Get("Food"))
      assert.same({ "1" }, Ids(Rings.All()))
      assert.equal(1, #wow.macroCalls)
      assert.same({ kind = "delete", index = BASE + 2 }, wow.macroCalls[1])
      assert.is_nil(MacroNamed("character", "SB Ring Food"))
      assert.is_not_nil(MacroNamed("character", "SB Ring 1"))
      assert.same({ name = "SB Ring Food", icon = 1, body = "/click SofaboundRingFood", perCharacter = false },
        MacroNamed("account", "SB Ring Food"))
      assert.is_true(ns.Ring.IsRetired(food))
      assert.same({ food }, changes)
    end)

    it("an account macro with the ring's name alone isn't touched: no delete call", function()
      Load({ Rec("Food", 1) })
      wow.InstallMacros()
      AccountMacro("SB Ring Food", "/click SofaboundRingFood")
      local ok, message = Rings.Delete("Food")
      assert.is_true(ok)
      assert.equal("Deleted Ring Food. It had no macro.", message)
      assert.same({}, wow.macroCalls)
      assert.is_not_nil(MacroNamed("account", "SB Ring Food"))
    end)

    it("without a character macro: no delete call", function()
      Load({ Rec("1", 1), Rec("Food", 1) })
      wow.InstallMacros()
      CharMacro("SB Ring 1", "/click SofaboundRing1")
      assert.same({ true, "Deleted Ring Food. It had no macro." }, { Rings.Delete("Food") })
      assert.same({}, wow.macroCalls)
    end)

    it("with DeleteMacro missing (or no macro API) the ring is still deleted", function()
      Load({ Rec("1", 1), Rec("Food", 1) })
      wow.InstallMacros()
      CharMacro("SB Ring Food", "/click SofaboundRingFood")
      _G.DeleteMacro = nil
      assert.same({ true, "Deleted Ring Food." }, { Rings.Delete("Food") })
      assert.same({ "1" }, SavedIds())
      assert.same({}, wow.macroCalls)
      Load({ Rec("1", 1), Rec("Food", 1) })
      assert.same({ true, "Deleted Ring Food." }, { Rings.Delete("Food") })
      assert.same({ "1" }, SavedIds())
    end)

    it("DeleteMacro raising: the ring is deleted and the message says the macro wasn't", function()
      Load({ Rec("Food", 1) })
      wow.InstallMacros()
      CharMacro("SB Ring Food", "/click SofaboundRingFood")
      _G.DeleteMacro = function() error("boom") end
      local ok, message
      assert.has_no.errors(function() ok, message = Rings.Delete("Food") end)
      assert.is_true(ok)
      assert.equal("Deleted Ring Food, but couldn't delete its macro SB Ring Food. Delete it in /macro.", message)
      assert.same({}, SavedIds())
    end)

    it("in combat it's refused and nothing changes", function()
      Load({ Rec("1", 1), Rec("Food", 1) })
      wow.InstallMacros()
      CharMacro("SB Ring Food", "/click SofaboundRingFood")
      local before, macros = Copy(SofaboundCharDB), Copy(wow.macros)
      wow.inCombat = true
      assert.same({ false, COMBAT }, { Rings.Delete("Food") })
      assert.same(before, SofaboundCharDB)
      assert.same(macros, wow.macros)
      assert.same({}, wow.macroCalls)
      assert.is_not_nil(Rings.Get("Food"))
      assert.is_false(ns.Ring.IsRetired(Rings.Get("Food")))
      assert.same({}, wow.blocked)
      assert.same({}, changes)
    end)

    it("an unknown, hidden or garbage ID is refused with nothing changed", function()
      local list = {}
      for i = 1, 9 do list[i] = Rec("R" .. i, 1) end
      Load(list)
      local before = Copy(SofaboundCharDB)
      for _, id in ipairs({ "Nope", "R9", 5, {}, "Bad!" }) do
        assert.same({ false, NO_SUCH }, { Rings.Delete(id) })
      end
      assert.same(before, SofaboundCharDB)
      assert.same({}, changes)
    end)

    it("removes the record's saved macro icon with it", function()
      Load({ Rec("1", 1, 5101), Rec("Food", 1, 4242) })
      Rings.Delete("1")
      assert.same({ { id = "Food", slices = { { kind = "item", id = 101 } }, macroIcon = 4242 } },
        SofaboundCharDB.rings.list)
    end)

    it("an open ring is closed with its bindings, and its button opens nothing afterwards", function()
      Load({ Rec("1", 2), Rec("Food", 2) })
      local one = Rings.Get("1")
      wow.SetStick(STICK, 0, 0)
      wow.RunClickCommand("SofaboundRing1")
      assert.is_true(one:IsOpen())
      assert.is_true(Rings.Delete("1"))
      assert.is_false(one:IsOpen())
      assert.is_true(NoBindingsLeft())
      local chat = #wow.chat
      wow.RunClickCommand("SofaboundRing1")
      assert.is_false(one:IsOpen())
      assert.equal(chat, #wow.chat)
      assert.same({ "item", "item:101" }, OpenAndUseSlot1("SofaboundRingFood"))
    end)

    it("with 9 saved rings, deleting one creates the 9th at once, in saved order", function()
      local list = {}
      for i = 1, 9 do list[i] = Rec("R" .. i, 1) end
      Load(list)
      assert.is_nil(Rings.Get("R9"))
      assert.is_true(Rings.Delete("R2"))
      local nine = Rings.Get("R9")
      assert.is_not_nil(nine)
      assert.equal(_G.SofaboundRingR9, nine.button)
      assert.equal(1, nine.button:GetAttribute("slice-count"))
      assert.same({ "R1", "R3", "R4", "R5", "R6", "R7", "R8", "R9" }, Ids(Rings.All()))
      assert.same({ "R1", "R3", "R4", "R5", "R6", "R7", "R8", "R9" }, SavedIds())
      assert.equal(1, #changes)
      assert.same({ "item", "item:101" }, OpenAndUseSlot1("SofaboundRingR9"))
      -- A reload shows the same set.
      Load(SofaboundCharDB.rings.list)
      assert.same({ "R1", "R3", "R4", "R5", "R6", "R7", "R8", "R9" }, Ids(Rings.All()))
    end)

    it("the hidden ring failing to create (or raising) leaves it saved and hidden; the delete stands", function()
      local list = {}
      for i = 1, 9 do list[i] = Rec("R" .. i, 1) end
      Load(list)
      _G.SofaboundRingR9 = {}
      finally(function() _G.SofaboundRingR9 = nil end)
      assert.is_true(Rings.Delete("R1"))
      assert.is_nil(Rings.Get("R9"))
      assert.same({ "R2", "R3", "R4", "R5", "R6", "R7", "R8", "R9" }, SavedIds())
      _G.SofaboundRingR9 = nil
      local new = ns.Ring.New
      ns.Ring.New = function(record)
        if record.id == "R9" then error("boom") end
        return new(record)
      end
      local ok
      assert.has_no.errors(function() ok = Rings.Delete("R2") end)
      ns.Ring.New = new
      assert.is_true(ok)
      assert.is_nil(Rings.Get("R9"))
      assert.same({ "R3", "R4", "R5", "R6", "R7", "R8", "R9" }, SavedIds())
      assert.same({ "R3", "R4", "R5", "R6", "R7", "R8" }, Ids(Rings.All()))
    end)

    it("the remaining rings keep their list order and registration indexes after a delete", function()
      Load({ Rec("A", 1), Rec("B", 1), Rec("C", 1) })
      local a, c = Rings.Get("A").index, Rings.Get("C").index
      Rings.Delete("B")
      assert.same({ "A", "C" }, Ids(Rings.All()))
      assert.same({ a, c }, { Rings.Get("A").index, Rings.Get("C").index })
    end)
  end)

  describe("Create raising (T4 carry)", function()
    it("Ring.New raising: refused, nothing saved, no ring", function()
      Load({ Rec("1", 1) })
      local before = Copy(SofaboundCharDB)
      local new = ns.Ring.New
      ns.Ring.New = function() error("boom") end
      local ok, message
      assert.has_no.errors(function() ok, message = Rings.Create() end)
      ns.Ring.New = new
      assert.is_false(ok)
      assert.equal("Couldn't create Ring 2.", message)
      assert.same(before, SofaboundCharDB)
      assert.same({ "1" }, Ids(Rings.All()))
      assert.same({}, changes)
    end)

    it("a raise after the ring was registered: it's taken back out and retired", function()
      Load({ Rec("1", 1) })
      local before = Copy(SofaboundCharDB)
      -- The new ring's first SetSlices raises once, after Ring.New registered it.
      local new, raised = ns.Ring.New, false
      ns.Ring.New = function(...)
        local ring = new(...)
        if ring and not raised then
          raised = true
          ring.SetSlices = function()
            ring.SetSlices = nil -- back to the real method, for Retire and reuse
            error("boom")
          end
        end
        return ring
      end
      local ok
      assert.has_no.errors(function() ok = Rings.Create() end)
      ns.Ring.New = new
      assert.is_true(raised)
      assert.is_false(ok)
      assert.same(before, SofaboundCharDB)
      assert.is_nil(Rings.Get("2"))
      assert.same({ "1" }, Ids(Rings.All()))
      local chat = #wow.chat
      wow.RunClickCommand("SofaboundRing2")
      assert.equal(chat, #wow.chat) -- retired: a tap does nothing
      -- The idle frames are reused by the next create.
      local button = _G.SofaboundRing2
      local _, ring = Rings.Create()
      assert.equal(button, ring.button)
    end)
  end)

  describe("Rename (AC13)", function()
    it("1 -> Food: the record, the macro (one EditMacro, re-sorted) and the new frames", function()
      Load({ Rec("1", 2, 5101), Rec("Two", 1) })
      wow.InstallMacros()
      CharMacro("SB Ring 1", "/click SofaboundRing1", 5101)
      CharMacro("SB Ring Bread", "/eat")
      local one, record = Rings.Get("1"), SofaboundCharDB.rings.list[1]
      assert.equal(BASE + 1, _G.GetMacroIndexByName("SB Ring 1"))
      local ok, message = Rings.Rename("1", "Food")
      assert.is_true(ok)
      assert.equal("Renamed Ring 1 to Ring Food. Its macro is now SB Ring Food.", message)
      assert.equal("Food", record.id)
      assert.equal(5101, record.macroIcon)
      assert.same({ "Food", "Two" }, SavedIds())
      assert.same({ { kind = "edit", index = BASE + 1, name = "SB Ring Food", body = "/click SofaboundRingFood" } },
        wow.macroCalls)
      assert.equal(BASE + 2, _G.GetMacroIndexByName("SB Ring Food")) -- re-sorted after Bread
      assert.equal(0, _G.GetMacroIndexByName("SB Ring 1"))
      assert.equal(5101, MacroNamed("character", "SB Ring Food").icon)
      local food = Rings.Get("Food")
      assert.is_nil(Rings.Get("1"))
      assert.not_equal(one, food)
      assert.equal(record, food.record)
      assert.equal(_G.SofaboundRingFood, food.button)
      assert.same({ "Food", "Two" }, Ids(Rings.All()))
      assert.same({ food }, changes)
      assert.is_true(ns.Ring.IsRetired(one))
    end)

    it("the renamed ring opens and uses its slices; the old button opens nothing", function()
      Load({ Rec("1", 2) })
      local one = Rings.Get("1")
      assert.is_true(Rings.Rename("1", "Food"))
      assert.same({ "item", "item:101" }, OpenAndUseSlot1("SofaboundRingFood"))
      local chat = #wow.chat
      wow.RunClickCommand("SofaboundRing1")
      assert.is_false(one:IsOpen())
      assert.equal(chat, #wow.chat)
      assert.is_true(NoBindingsLeft())
    end)

    it("renaming an open ring closes it first", function()
      Load({ Rec("1", 2) })
      local one = Rings.Get("1")
      wow.SetStick(STICK, 0, 0)
      wow.RunClickCommand("SofaboundRing1")
      assert.is_true(one:IsOpen())
      assert.is_true(Rings.Rename("1", "Food"))
      assert.is_false(one:IsOpen())
      assert.is_true(NoBindingsLeft())
    end)

    it("renaming back to the old ID reuses the idle frames", function()
      Load({ Rec("1", 2) })
      local one, button = Rings.Get("1"), _G.SofaboundRing1
      local count = ns.Ring.GetHeader():GetAttribute("ring-count")
      assert.is_true(Rings.Rename("1", "Food"))
      assert.is_true(Rings.Rename("Food", "1"))
      assert.equal(one, Rings.Get("1"))
      assert.equal(button, Rings.Get("1").button)
      assert.equal(count + 1, ns.Ring.GetHeader():GetAttribute("ring-count"))
      assert.equal(2, button:GetAttribute("slice-count"))
      assert.same({ "item", "item:101" }, OpenAndUseSlot1("SofaboundRing1"))
    end)

    it("refusals (reserved, bad, taken in any case, hidden ring's ID, garbage, combat) change nothing", function()
      local list = { Rec("1", 1), Rec("Food", 1) }
      for i = 3, 9 do list[i] = Rec("R" .. i, 1) end
      Load(list)
      wow.InstallMacros()
      CharMacro("SB Ring 1", "/click SofaboundRing1")
      local before, macros = Copy(SofaboundCharDB), Copy(wow.macros)
      local cases = {
        { "delete", ID_RULES }, { "rename", ID_RULES }, { "Bad!", ID_RULES }, { "", ID_RULES },
        { "TooLongID", ID_RULES }, { 5, ID_RULES }, { nil, ID_RULES },
        { "FOOD", "There's already a ring named FOOD." },
        { "r9", "There's already a ring named r9." },
      }
      for _, case in ipairs(cases) do
        assert.same({ false, case[2] }, { Rings.Rename("1", case[1]) })
      end
      assert.same({ false, NO_SUCH }, { Rings.Rename("R9", "Ok") })
      assert.same({ false, NO_SUCH }, { Rings.Rename("Nope", "Ok") })
      wow.inCombat = true
      assert.same({ false, COMBAT }, { Rings.Rename("1", "Ok") })
      wow.inCombat = false
      assert.same(before, SofaboundCharDB)
      assert.same(macros, wow.macros)
      assert.same({}, wow.macroCalls)
      assert.same({}, wow.blocked)
      assert.same({}, changes)
      assert.is_nil(_G.SofaboundRingOk)
      assert.is_false(ns.Ring.IsRetired(Rings.Get("1")))
    end)

    it("the same ID exactly is a no-op success", function()
      Load({ Rec("Food", 1) })
      wow.InstallMacros()
      CharMacro("SB Ring Food", "/click SofaboundRingFood")
      local ring, before = Rings.Get("Food"), Copy(SofaboundCharDB)
      assert.same({ true, "Ring Food already has that name." }, { Rings.Rename("Food", "Food") })
      assert.equal(ring, Rings.Get("Food"))
      assert.is_false(ns.Ring.IsRetired(ring))
      assert.same(before, SofaboundCharDB)
      assert.same({}, wow.macroCalls)
    end)

    it("without macro APIs the rename goes ahead with no macro call", function()
      Load({ Rec("1", 1) })
      assert.same({ true, "Renamed Ring 1 to Ring Food." }, { Rings.Rename("1", "Food") })
      assert.equal("Food", SofaboundCharDB.rings.list[1].id)
    end)

    it("with no macro for the ring the rename goes ahead with no macro call", function()
      Load({ Rec("1", 1) })
      wow.InstallMacros()
      assert.same({ true, "Renamed Ring 1 to Ring Food." }, { Rings.Rename("1", "Food") })
      assert.same({}, wow.macroCalls)
    end)

    it("EditMacro raising: the rename stands and the message says how to fix the macro", function()
      Load({ Rec("1", 1) })
      wow.InstallMacros()
      CharMacro("SB Ring 1", "/click SofaboundRing1")
      _G.EditMacro = function() error("boom") end
      local ok, message
      assert.has_no.errors(function() ok, message = Rings.Rename("1", "Food") end)
      assert.is_true(ok)
      assert.equal("Renamed Ring 1 to Ring Food. Couldn't rename its macro SB Ring 1; make a new one with "
        .. "/sofa ring Food macro.", message)
      assert.is_not_nil(Rings.Get("Food"))
    end)

    it("Ring.New failing: refused, the old ID restored and its ring working again", function()
      Load({ Rec("1", 2), Rec("Two", 1) })
      wow.InstallMacros()
      CharMacro("SB Ring 1", "/click SofaboundRing1")
      local one, before = Rings.Get("1"), Copy(SofaboundCharDB)
      for _, failure in ipairs({ "nil", "raise" }) do
        local new = ns.Ring.New
        ns.Ring.New = function(record)
          if record.id == "Food" then
            if failure == "raise" then error("boom") end
            return nil
          end
          return new(record)
        end
        local ok, message
        assert.has_no.errors(function() ok, message = Rings.Rename("1", "Food") end)
        ns.Ring.New = new
        assert.is_false(ok)
        assert.equal("Couldn't rename Ring 1.", message)
        assert.same(before, SofaboundCharDB)
        assert.equal(one, Rings.Get("1"))
        assert.is_false(ns.Ring.IsRetired(one))
        assert.same({ "1", "Two" }, Ids(Rings.All()))
        assert.same({}, wow.macroCalls)
        assert.same({ "item", "item:101" }, OpenAndUseSlot1("SofaboundRing1"))
      end
      assert.same({}, changes)
    end)

    it("keeps the ring's list place among others", function()
      Load({ Rec("A", 1), Rec("B", 1), Rec("C", 1) })
      assert.is_true(Rings.Rename("B", "Mid"))
      assert.same({ "A", "Mid", "C" }, Ids(Rings.All()))
      assert.same({ "A", "Mid", "C" }, SavedIds())
    end)
  end)

  describe("Rename: macro name taken (user decision)", function()
    local before

    local function ExpectRefused()
      local macros = Copy(wow.macros)
      local taken = "You already have a macro named SB Ring Food. Delete or rename it in /macro, then try again."
      assert.same({ false, taken }, { Rings.Rename("1", "Food") })
      assert.equal("1", SofaboundCharDB.rings.list[1].id)
      assert.same(before, SofaboundCharDB)
      assert.same(macros, wow.macros)
      assert.same({}, wow.macroCalls)
      assert.is_nil(_G.SofaboundRingFood)
      assert.is_false(ns.Ring.IsRetired(Rings.Get("1")))
      assert.same({ "item", "item:101" }, OpenAndUseSlot1("SofaboundRing1"))
      assert.same({}, changes)
    end

    it("ring 1 with its macro plus a hand-made character SB Ring Food: refused", function()
      Load({ Rec("1", 1) })
      wow.InstallMacros()
      CharMacro("SB Ring 1", "/click SofaboundRing1")
      CharMacro("SB Ring Food", "/say hi")
      before = Copy(SofaboundCharDB)
      ExpectRefused()
    end)

    it("ring 1 with no macro and a character SB Ring Food: still refused", function()
      Load({ Rec("1", 1) })
      wow.InstallMacros()
      CharMacro("SB Ring Food", "/say hi")
      before = Copy(SofaboundCharDB)
      ExpectRefused()
    end)

    it("only an account SB Ring Food: the rename goes ahead", function()
      Load({ Rec("1", 1) })
      wow.InstallMacros()
      CharMacro("SB Ring 1", "/click SofaboundRing1")
      AccountMacro("SB Ring Food", "/say hi")
      assert.is_true((Rings.Rename("1", "Food")))
      assert.equal(1, #wow.macroCalls)
      assert.equal("edit", wow.macroCalls[1].kind)
      assert.equal(BASE + 1, wow.macroCalls[1].index)
      assert.same({ name = "SB Ring Food", icon = 1, body = "/say hi", perCharacter = false },
        MacroNamed("account", "SB Ring Food"))
      assert.equal("/click SofaboundRingFood", MacroNamed("character", "SB Ring Food").body)
    end)

    it("case-only rename food -> Food where the found macro is the ring's own: goes ahead", function()
      -- If the client's name lookup ignores case, both names find the ring's own macro.
      for _, ignoreCase in ipairs({ false, true }) do
        Load({ Rec("food", 1) })
        wow.InstallMacros()
        CharMacro("SB Ring food", "/click SofaboundRingfood")
        local old = Rings.Get("food")
        if ignoreCase then
          _G.GetMacroIndexByName = function(name)
            for i, m in ipairs(wow.macros.character) do
              if m.name:lower() == name:lower() then return BASE + i end
            end
            return 0
          end
        end
        local ok, message = Rings.Rename("food", "Food")
        assert.is_true(ok)
        assert.equal("Renamed Ring food to Ring Food. Its macro is now SB Ring Food.", message)
        assert.same({ { kind = "edit", index = BASE + 1, name = "SB Ring Food", body = "/click SofaboundRingFood" } },
          wow.macroCalls)
        assert.equal("Food", SofaboundCharDB.rings.list[1].id)
        assert.equal(_G.SofaboundRingFood, Rings.Get("Food").button)
        assert.not_equal(old, Rings.Get("Food")) -- globals are case-sensitive: new frames
        assert.is_true(ns.Ring.IsRetired(old))
      end
    end)

    it("macro APIs not installed: the check is skipped and the rename goes ahead", function()
      Load({ Rec("1", 1) })
      assert.is_true((Rings.Rename("1", "Food")))
      assert.equal("Food", SofaboundCharDB.rings.list[1].id)
    end)
  end)
end)

-- Collection slices in built rings (spec 015 T2): pet GUIDs resolved at rebuild, mount IDs as saved,
-- rebuilt on journal events (only when changed; deferred in combat), and display refresh events.
describe("Rings: collection rebuilds (spec 015 T2)", function()
  local MOUNT, PET, TOY = 7, 40, 54452
  local ns, Rings

  local function Collections()
    wow.mounts[MOUNT] = { name = "Swift Palomino", spellID = 23227, icon = 3001, isUsable = true,
      isCollected = true }
    wow.petSpecies[PET] = { name = "Bombay Cat", icon = 3002 }
    wow.pets = {
      { guid = "BattlePet-0-A", speciesID = PET },
      { guid = "BattlePet-0-B", speciesID = PET },
    }
    wow.toys[TOY] = { name = "Toy Train Set", icon = 3003, owned = true }
  end

  local SLICES = { { kind = "item", id = 111 }, { kind = "pet", id = PET }, { kind = "mount", id = MOUNT },
    { kind = "toy", id = TOY } }

  local function Load(beforeLoad)
    ns = wow.LoadAndInit({
      savedVariables = SavedWith(SLICES),
      beforeLoad = beforeLoad or Collections,
    })
    Rings = ns.Rings
    return Rings.Get("1")
  end

  -- Counts SetSlices calls on one ring (instance field shadows the metatable method).
  local function SpySetSlices(ring)
    local calls = { n = 0 }
    local original = ring.SetSlices
    ring.SetSlices = function(self, slices)
      calls.n = calls.n + 1
      return original(self, slices)
    end
    return calls
  end

  local function PetValue(ring)
    return ring.button:GetAttribute("slice-2-value")
  end

  it("Init writes the resolved actions", function()
    local ring = Load()
    assert.same({ { "item", "item:111" }, { "pet", "BattlePet-0-A" }, { "mount", MOUNT },
      { "toy", TOY } }, Slices(ring.button))
  end)

  it("a favourite change then PET_JOURNAL_LIST_UPDATE rewrites the pet GUID out of combat", function()
    local ring = Load()
    wow.pets[2].favorite = true
    wow.FireEvent("PET_JOURNAL_LIST_UPDATE")
    assert.equal("BattlePet-0-B", PetValue(ring))
    assert.same({}, wow.blocked)
  end)

  for _, event in ipairs({ "PET_JOURNAL_LIST_UPDATE", "COMPANION_LEARNED", "COMPANION_UNLEARNED",
    "PET_JOURNAL_PET_DELETED" }) do
    it(event .. " forgets the pet picks and rebuilds a changed ring", function()
      local ring = Load()
      table.remove(wow.pets, 1) -- the first pet was released
      wow.FireEvent(event)
      assert.equal("BattlePet-0-B", PetValue(ring))
    end)
  end

  it("pet data that arrives after Init fills in the pet GUID (login)", function()
    local ring = Load(function()
      Collections()
      wow.pets = {}
    end)
    assert.equal(4, ring.button:GetAttribute("slice-count"))
    assert.equal("pet", ring.button:GetAttribute("slice-2-type"))
    assert.is_nil(PetValue(ring))
    wow.pets = { { guid = "BattlePet-0-C", speciesID = PET } }
    wow.FireEvent("PET_JOURNAL_LIST_UPDATE")
    assert.equal("BattlePet-0-C", PetValue(ring))
  end)

  for _, event in ipairs({ "NEW_MOUNT_ADDED", "MOUNT_JOURNAL_USABILITY_CHANGED" }) do
    it(event .. " rebuilds nothing: a mount that wasn't cached at Init already has its ID", function()
      local ring = Load(function()
        Collections()
        wow.mounts[MOUNT].cached = false
      end)
      local b, calls = ring.button, SpySetSlices(ring)
      assert.same({ "mount", MOUNT }, { b:GetAttribute("slice-3-type"), b:GetAttribute("slice-3-value") })
      wow.mounts[MOUNT].cached = nil
      wow.FireEvent(event)
      assert.equal(0, calls.n)
      assert.same({ "mount", MOUNT }, { b:GetAttribute("slice-3-type"), b:GetAttribute("slice-3-value") })
    end)
  end

  it("with nothing changed the events call no SetSlices and an open ring stays open", function()
    local ring = Load()
    local calls = SpySetSlices(ring)
    wow.SetStick(STICK, 0, 0)
    Tap()
    assert.is_true(ring:IsOpen())
    for _, event in ipairs({ "PET_JOURNAL_LIST_UPDATE", "COMPANION_LEARNED", "COMPANION_UNLEARNED",
      "PET_JOURNAL_PET_DELETED", "NEW_MOUNT_ADDED", "MOUNT_JOURNAL_USABILITY_CHANGED" }) do
      wow.FireEvent(event)
    end
    assert.equal(0, calls.n)
    assert.is_true(ring:IsOpen())
    assert.equal(0, Rings.RefreshActions())
  end)

  it("in combat nothing is written; the rebuild runs at PLAYER_REGEN_ENABLED", function()
    local ring = Load()
    local calls = SpySetSlices(ring)
    EnterCombat()
    wow.pets[2].favorite = true
    wow.FireEvent("PET_JOURNAL_LIST_UPDATE")
    assert.equal("BattlePet-0-A", PetValue(ring))
    assert.equal(0, calls.n)
    assert.same({}, wow.blocked)
    LeaveCombat()
    assert.equal("BattlePet-0-B", PetValue(ring))
    assert.equal(1, calls.n)
    assert.same({}, wow.blocked)
  end)

  it("RefreshActions rebuilds only the rings that changed", function()
    ns = wow.LoadAndInit({
      savedVariables = { SofaboundCharDB = { rings = { list = {
        { id = "1", slices = { { kind = "pet", id = PET } } },
        { id = "2", slices = { { kind = "item", id = 111 } } },
      } } } },
      beforeLoad = Collections,
    })
    Rings = ns.Rings
    local one, two = SpySetSlices(Rings.Get("1")), SpySetSlices(Rings.Get("2"))
    wow.pets[2].favorite = true
    ns.RingDisplay.ResetPetCache()
    assert.equal(1, Rings.RefreshActions())
    assert.same({ 1, 0 }, { one.n, two.n })
    assert.equal(0, Rings.RefreshActions())
  end)

  it("RefreshActions does nothing before rings are ready", function()
    ns = wow.LoadAddon({ savedVariables = SavedWith(SLICES), beforeLoad = Collections })
    assert.equal(0, ns.Rings.RefreshActions())
    assert.has_no.errors(function() wow.FireEvent("PET_JOURNAL_LIST_UPDATE") end)
  end)

  local DISPLAY_EVENTS = { "NEW_MOUNT_ADDED", "MOUNT_JOURNAL_USABILITY_CHANGED", "COMPANION_UPDATE",
    "PLAYER_MOUNT_DISPLAY_CHANGED", "PET_JOURNAL_LIST_UPDATE", "TOYS_UPDATED", "NEW_TOY_ADDED",
    "SKILL_LINES_CHANGED" }
  for _, event in ipairs(DISPLAY_EVENTS) do
    it(event .. " redraws open rings only, in and out of combat", function()
      local ring = Load()
      wow.SetStick(STICK, 0, 0)
      local calls = {}
      ns.RingDisplay.Update = function(r) calls[#calls + 1] = r end
      wow.FireEvent(event)
      assert.equal(0, #calls)
      Tap()
      calls = {}
      wow.FireEvent(event)
      assert.same({ ring }, calls)
      EnterCombat()
      wow.FireEvent(event)
      assert.equal(2, #calls)
      assert.same({}, wow.blocked)
    end)
  end

  it("greyed looks update on the new events in combat with no attribute writes (AC10)", function()
    local ring = Load()
    wow.SetStick(STICK, 0, 0)
    Tap()
    local d = ring.display
    assert.is_false(d.slices[3].greyed) -- usable mount
    assert.is_false(d.slices[4].greyed) -- owned toy
    EnterCombat()
    local before = {}
    for name, value in pairs(ring.button.attributes) do before[name] = value end
    wow.mounts[MOUNT].isUsable = false
    wow.FireEvent("MOUNT_JOURNAL_USABILITY_CHANGED")
    assert.is_true(d.slices[3].greyed)
    wow.mounts[MOUNT].isActive = true -- the mount being ridden isn't greyed, even when not usable
    wow.FireEvent("PLAYER_MOUNT_DISPLAY_CHANGED")
    assert.is_false(d.slices[3].greyed)
    wow.mounts[MOUNT].isActive = false
    wow.FireEvent("PLAYER_MOUNT_DISPLAY_CHANGED")
    assert.is_true(d.slices[3].greyed)
    wow.toys[TOY].owned = false
    wow.FireEvent("TOYS_UPDATED")
    assert.is_true(d.slices[4].greyed)
    wow.pets = {}
    wow.FireEvent("PET_JOURNAL_LIST_UPDATE")
    assert.is_true(d.slices[2].greyed)
    assert.equal("Bombay Cat", d.labels[2]:GetText())
    -- The pet change is only marked; every button attribute is as before.
    for name, value in pairs(before) do assert.equal(value, ring.button.attributes[name], name) end
    for name, value in pairs(ring.button.attributes) do assert.equal(before[name], value, name) end
    assert.same({}, wow.blocked)
    assert.is_true(ring:IsOpen())
    assert.same({}, wow.collectionWrites)
  end)
end)

describe("Rings: macro slices follow their macros (spec 042 T2)", function()
  local ns, Rings, ring, writes

  local function Macro(name, body, icon) return { name = name, icon = icon or 5, body = body or "/dance" } end
  local function Value(n) return ring.button:GetAttribute("slice-" .. (n or 1) .. "-value") end
  local function Set(...)
    wow.macros.account = { ... }
    wow.FireEvent("UPDATE_MACROS")
  end

  -- Slice 1 is an account macro; slice 2 an item.
  local function Load(...)
    local macros = { ... }
    ns = wow.LoadAndInit({
      savedVariables = SavedWith({ { kind = "macro", id = "account:Heal" }, { kind = "item", id = 111 } }),
      beforeLoad = function()
        wow.InstallMacros()
        wow.macros.account = macros
      end,
    })
    Rings = ns.Rings
    ring = Rings.Get("1")
    wow.SetStick(STICK, 0, 0)
    writes = 0
    for _, frame in ipairs({ ring.button, ns.Ring.GetHeader() }) do
      local original = frame.SetAttribute
      frame.SetAttribute = function(...)
        writes = writes + 1
        return original(...)
      end
    end
  end

  after_each(function()
    assert.same({}, wow.errors)
    assert.same({}, wow.blocked)
  end)

  it("deleting, renaming or making it open a ring clears the value; undoing restores it (AC9)", function()
    Load(Macro("Heal"))
    assert.equal("Heal", Value())
    for i, now in ipairs({ {}, { Macro("Heals") }, { Macro("Heal", "/click SofaboundRing1") } }) do
      Set(unpack(now))
      assert.is_nil(Value(), i)
      assert.equal("macro", ring.button:GetAttribute("slice-1-type"))
      assert.equal(2, ring.button:GetAttribute("slice-count"))
      Set(Macro("Heal"))
      assert.equal("Heal", Value(), i)
    end
  end)

  it("macros that arrive after login fill the value in", function()
    Load()
    assert.is_nil(Value())
    Set(Macro("Heal"))
    assert.equal("Heal", Value())
  end)

  it("other macros move an index and leave a name alone; a second one of the name needs the index (AC9)", function()
    Load(Macro("Heal"))
    writes = 0
    Set(Macro("Bow"), Macro("Heal"))
    assert.equal("Heal", Value())
    assert.equal(0, writes)
    wow.macros.character = { Macro("heal", "/wave") }
    wow.FireEvent("UPDATE_MACROS")
    assert.equal(2, Value())
    Set(Macro("Heal"))
    assert.equal(1, Value())
    wow.macros.character = {}
    wow.FireEvent("UPDATE_MACROS")
    assert.equal("Heal", Value())
  end)

  it("a second macro of the name is noticed by RefreshActions without the event", function()
    Load(Macro("Heal"))
    wow.macros.character = { Macro("Heal", "/wave") }
    assert.equal(1, Rings.RefreshActions())
    assert.equal(1, Value())
  end)

  it("in combat nothing is written until it ends; the open ring's look follows at once (AC9)", function()
    Load(Macro("Heal"))
    Tap()
    assert.is_false(ring.display.slices[1].greyed)
    EnterCombat()
    writes = 0
    Set()
    assert.is_true(ring.display.slices[1].greyed)
    assert.is_true(ring:IsOpen())
    assert.equal(0, writes)
    assert.equal("Heal", Value())
    LeaveCombat()
    assert.is_nil(Value())
  end)

  it("with nothing changed, UPDATE_MACROS writes nothing and leaves an open ring open (AC10)", function()
    Load(Macro("Heal"))
    wow.macros.character = { Macro("SB Ring 1", "/click SofaboundRing1", 134400) }
    Tap()
    writes = 0
    local sets, original = 0, ring.SetSlices
    ring.SetSlices = function(...)
      sets = sets + 1
      return original(...)
    end
    wow.FireEvent("UPDATE_MACROS")
    assert.is_true(ring:IsOpen())
    assert.same({ 0, 0 }, { writes, sets })
    assert.same({}, wow.macroCalls) -- the ring macro's icon isn't synced from here
  end)

  it("Sofabound's own macro edit, which fires the event, writes nothing more (AC10)", function()
    Load(Macro("Heal", nil, 77))
    wow.macros.character = { Macro("SB Ring 1", "/click SofaboundRing1", 134400) }
    local edit, during = _G.EditMacro, nil
    _G.EditMacro = function(...)
      local index = edit(...)
      local before = writes
      wow.FireEvent("UPDATE_MACROS")
      during = writes - before
      return index
    end
    wow.items[111] = { name = "Thing", icon = 88, count = 1 }
    assert.is_true((Rings.MoveSlot(ring, 1, 2)))
    assert.is_true((Rings.MoveSlot(ring, 2, 1)))
    assert.equal(0, during)
    assert.equal(2, #wow.macroCalls)
    assert.equal(77, wow.macros.character[1].icon)
  end)

  it("UPDATE_MACROS before rings are ready does nothing", function()
    ns = wow.LoadAddon()
    assert.has_no.errors(function() wow.FireEvent("UPDATE_MACROS") end)
  end)
end)

describe("Rings: adding mounts, pets and toys (spec 015 T3)", function()
  local MOUNT, PET, TOY = 7, 40, 54452
  local ns, Rings, ring

  local function Say(text)
    wow.chat = {}
    SlashCmdList.SOFABOUND("ring 1 " .. text)
    return (table.concat(wow.chat, "\n"):gsub("|cff33ccffSofabound|r: ", ""))
  end

  local function Saved()
    return SofaboundCharDB.rings.list[1].slices
  end

  before_each(function()
    ns = wow.LoadAndInit({
      savedVariables = SavedWith({}),
      beforeLoad = function()
        wow.mounts[MOUNT] = { name = "Swift Palomino", spellID = 23227, icon = 3001, isCollected = true }
        wow.mounts[8] = { name = "Hidden Ram", spellID = 99, icon = 3, isCollected = true, shouldHideOnChar = true }
        wow.mounts[9] = { name = "Lost Wolf", spellID = 98, icon = 4, isCollected = false }
        wow.petSpecies[PET] = { name = "Bombay Cat", icon = 3002 }
        wow.petSpecies[41] = { name = "Unowned Rat", icon = 3004 }
        wow.pets = { { guid = "BattlePet-0-A", speciesID = PET } }
        wow.toys[TOY] = { name = "Toy Train Set", icon = 3003, owned = true }
        wow.toys[5] = { name = "Lost Ball", icon = 3005, owned = false }
        wow.toyFilter = { TOY, 5 }
      end,
    })
    Rings = ns.Rings
    ring = Rings.Get("1")
  end)

  after_each(function()
    assert.same({}, wow.collectionWrites)
  end)

  it("mount by name (any case) and by spell link saves the mount ID", function()
    assert.equal("Added Swift Palomino to Ring 1 (slice 1).", Say("add mount swIFt palomino"))
    assert.same({ { kind = "mount", id = MOUNT } }, Saved())
    assert.equal("Swift Palomino is already in Ring 1.", Say("add mount |Hspell:23227|h[Swift]|h"))
    assert.same({ { kind = "mount", id = MOUNT } }, Saved())
    assert.equal("mount", ring.button:GetAttribute("slice-1-type"))
    assert.equal(MOUNT, ring.button:GetAttribute("slice-1-value"))
  end)

  it("mount by spell link adds when not in the ring", function()
    assert.equal("Added Swift Palomino to Ring 1 (slice 1).", Say("add mount |Hspell:23227|h[Swift]|h"))
  end)

  it("mount by Mount Journal link adds the mount", function()
    assert.equal("Added Swift Palomino to Ring 1 (slice 1).",
      Say("add mount |Hmount:23227:1234|h[Swift Palomino]|h"))
    assert.same({ { kind = "mount", id = MOUNT } }, Saved())
  end)

  it("refuses an uncollected, hidden or unknown mount", function()
    assert.equal("You haven't collected that mount.", Say("add mount |Hspell:98|h[x]|h"))
    assert.equal("You haven't collected that mount.", Say("add mount |Hspell:99|h[x]|h"))
    assert.equal("That isn't a mount.", Say("add mount |Hspell:5|h[x]|h"))
    assert.equal("No collected mount named Lost Wolf.", Say("add mount Lost Wolf"))
    assert.equal("No collected mount named a||b.", Say("add mount a|b"))
    assert.same({}, Saved())
    assert.equal("You haven't collected that mount.", select(2, Rings.AddEntry(ring, "mount", 9)))
    assert.equal("You haven't collected that mount.", select(2, Rings.AddEntry(ring, "mount", 8)))
  end)

  it("pet by name and by battlepet link saves the species", function()
    assert.equal("Added Bombay Cat to Ring 1 (slice 1).", Say("add pet bombay cat"))
    assert.same({ { kind = "pet", id = PET } }, Saved())
    assert.equal("BattlePet-0-A", ring.button:GetAttribute("slice-1-value"))
    assert.equal("Bombay Cat is already in Ring 1.", Say("add pet |Hbattlepet:40:1:3|h[Cat]|h"))
  end)

  it("refuses an unowned or unsummonable pet", function()
    assert.equal("You don't have that pet.", Say("add pet |Hbattlepet:41:1:3|h[Rat]|h"))
    assert.equal("No pet named Unowned Rat.", Say("add pet Unowned Rat"))
    wow.pets[1].revoked = true
    wow.FireEvent("PET_JOURNAL_LIST_UPDATE")
    assert.equal("You don't have that pet.", Say("add pet |Hbattlepet:40|h[Cat]|h"))
    assert.same({}, Saved())
  end)

  it("toy by name, link, item:N and ID saves the item ID", function()
    assert.equal("Added Toy Train Set to Ring 1 (slice 1).", Say("add toy toy train set"))
    assert.equal("Toy Train Set is already in Ring 1.", Say("add toy |Hitem:54452::|h[T]|h"))
    assert.equal("Toy Train Set is already in Ring 1.", Say("add toy item:54452"))
    assert.equal("Toy Train Set is already in Ring 1.", Say("add toy 54452"))
    assert.same({ { kind = "toy", id = TOY } }, Saved())
    assert.equal("toy", ring.button:GetAttribute("slice-1-type"))
  end)

  it("refuses an unowned toy and a toy name that isn't listed", function()
    assert.equal("You don't own that toy.", Say("add toy 5"))
    assert.equal("No toy named Lost Ball.", Say("add toy Lost Ball"))
    assert.same({}, Saved())
  end)

  it("adds the Toy Box filter note to an unmatched toy name only while filters hide toys", function()
    wow.toyDefaultFilters = false
    assert.truthy(Say("add toy Nope"):find("No toy named Nope. Your Toy Box filters hide some toys", 1, true))
    assert.falsy(Say("add mount Nope"):find("Toy Box", 1, true))
    wow.toyDefaultFilters = true
    assert.equal("No toy named Nope.", Say("add toy Nope"))
  end)

  it("skips lists whose names are secret or still loading", function()
    wow.toys[6] = { icon = 1, owned = true, cached = false }
    wow.toyFilter = { 6 }
    assert.equal("No toy named toy:6.", Say("add toy toy:6"))
    wow.toys[7] = { name = "SECRET", icon = 1, owned = true }
    wow.toyFilter = { 7 }
    _G.issecretvalue = function(v) return v == "SECRET" end
    assert.equal("No toy named SECRET.", Say("add toy SECRET"))
    assert.same({}, Saved())
  end)

  it("the keyword alone prints a usage line and saves nothing", function()
    assert.truthy(Say("add mount"):find("add mount <", 1, true))
    assert.truthy(Say("add PET"):find("add pet <", 1, true))
    assert.truthy(Say("add toy"):find("add toy <", 1, true))
    assert.same({}, Saved())
  end)

  it("refuses in combat before looking anything up, and a full ring", function()
    wow.inCombat = true
    assert.equal(Rings.COMBAT_TEXT, Say("add mount Nope"))
    wow.inCombat = false
    for id = 101, 108 do wow.items[id] = { spell = true, name = "T" .. id, icon = 1, count = 1 } end
    for id = 101, 108 do assert.is_true((Rings.AddEntry(ring, "item", id))) end
    assert.equal("Ring 1 is full (8 slices). Remove one first.", Say("add toy 54452"))
  end)

  it("unprefixed add is unchanged and a missing API gives a message, not an error", function()
    wow.items[101] = { spell = true, name = "Mount Thing", icon = 1, count = 1 }
    assert.equal("Added Mount Thing to Ring 1 (slice 1).", Say("add 101"))
    _G.C_MountJournal = nil
    assert.equal("That isn't a mount.", Say("add mount |Hspell:23227|h[x]|h"))
    assert.equal("No collected mount named X.", Say("add mount X"))
  end)

  it("list, move and remove name the new kinds", function()
    Say("add mount Swift Palomino")
    Say("add pet Bombay Cat")
    Say("add toy 54452")
    local listed = Say("list")
    assert.truthy(listed:find("1. Swift Palomino (mount)", 1, true))
    assert.truthy(listed:find("2. Bombay Cat (pet)", 1, true))
    assert.truthy(listed:find("3. Toy Train Set (toy)", 1, true))
    assert.truthy(Say("move 3 1"):find("Moved Toy Train Set to slot 1", 1, true))
    assert.truthy(Say("remove 1"):find("Toy Train Set", 1, true))
  end)

  it("a ring with the ID mount still takes commands", function()
    local saved = { SofaboundCharDB = { rings = { list = { { id = "mount", slices = {} } } } } }
    ns = wow.LoadAndInit({
      savedVariables = saved,
      beforeLoad = function() wow.toys[TOY] = { name = "Toy Train Set", icon = 3003, owned = true } end,
    })
    assert.is_truthy(ns.Rings.Get("mount"))
    SlashCmdList.SOFABOUND("ring mount add toy 54452")
    assert.same({ { kind = "toy", id = TOY } }, SofaboundCharDB.rings.list[1].slices)
  end)
end)

-- Spec 023 T5. A flyout's center icon uses this on every update.
describe("Rings: a toy or pet icon is checked for a secret before it's compared (spec 023 T5)", function()
  -- Both orders return nil, even for a secret nil, so only the source shows which check is first.
  it("EntryIcon calls IsSecret first, and has no other nil check", function()
    local handle = assert(io.open("Sofabound/Rings.lua", "r"))
    local text = handle:read("*a")
    handle:close()
    local first = assert(text:find("local function EntryIcon(", 1, true))
    local body = text:sub(first, (assert(text:find("\nend\n", first, true))))
    assert.is_truthy(body:find(
      "\n  if IsSecret(icon) or icon == nil or RingData.IsQuestionMark(icon) then\n", 1, true))
    local _, checks = body:gsub("[=~]= nil", "")
    assert.equal(1, checks)
  end)

  it("WantedIcon uses a plain toy icon, and the question mark for a missing or secret one", function()
    local ns = wow.LoadAndInit()
    local record = { id = "X", slices = { { kind = "toy", id = 54452 } } }
    wow.toys[54452] = { name = "Toy Train Set", icon = 3003, owned = true }
    assert.equal(3003, ns.Rings.WantedIcon(record))
    _G.issecretvalue = function(value) return value == 3003 end
    assert.equal(ns.RingData.QUESTION_MARK_ICON, ns.Rings.WantedIcon(record))
    _G.issecretvalue = nil
    wow.toys[54452].icon = nil
    assert.equal(ns.RingData.QUESTION_MARK_ICON, ns.Rings.WantedIcon(record))
    assert.same({}, wow.errors)
  end)
end)

-- Ring and flyout styles (spec 023 T1): the main style and SetStyle. Spec 025 removed the page order.
describe("Rings: styles (spec 023 T1)", function()
  local COMBAT = "Can't change rings in combat."
  local ns, Rings, changes, log
  -- What the display spy saw go wrong. The spy runs inside xpcall, so a failed assertion there
  -- would only be reported, not fail the test; CheckClean checks this list instead.
  local problems

  -- Also run before each Load, because loading clears the stub's lists.
  local function CheckClean()
    assert.same({}, problems)
    assert.same({}, wow.errors)
    assert.same({}, wow.blocked)
  end

  -- Checks the errors a test raised on purpose, then clears them for CheckClean.
  local function TakeErrors(count)
    assert.equal(count, #wow.errors)
    for _, err in ipairs(wow.errors) do assert.is_truthy(tostring(err):find("boom", 1, true)) end
    wow.errors = {}
  end

  local function Rec(id, style, n)
    local slices = {}
    for i = 1, n or 2 do slices[i] = { kind = "item", id = 100 + i } end
    return { id = id, slices = slices, style = style }
  end

  -- Logs each step with the state it ran in: "close", "style <id> <style>", "refresh". A style call
  -- in combat is logged with " IN COMBAT". The real functions still run.
  local function Spy()
    log = {}
    local closeAll = ns.Ring.CloseAll
    local setStyle, refresh = ns.RingDisplay.SetStyle, ns.RingEditor.Refresh
    ns.Ring.CloseAll = function()
      log[#log + 1] = "close"
      return closeAll()
    end
    ns.RingDisplay.SetStyle = function(ring, style)
      local line = "style " .. ring.id .. " " .. tostring(style) .. (wow.inCombat and " IN COMBAT" or "")
      log[#log + 1] = line
      if wow.inCombat or ring.style ~= style then
        problems[#problems + 1] = line .. " (ring.style " .. tostring(ring.style) .. ")"
      end
      return setStyle and setStyle(ring, style)
    end
    ns.RingEditor.Refresh = function(...)
      log[#log + 1] = "refresh"
      return refresh(...)
    end
  end

  local function Prepare()
    Rings = ns.Rings
    changes = {}
    Rings.OnChange(function(ring) changes[#changes + 1] = ring end)
    for id = 101, 109 do wow.items[id] = { spell = true, name = "Thing" .. id, icon = 5000 + id, count = 1 } end
    wow.SetStick(STICK, 0, 0)
  end

  local function Load(list, main, enabled)
    CheckClean()
    ns = wow.LoadAndInit({ savedVariables = {
      SofaboundDB = { rings = { enabled = enabled, style = main } },
      SofaboundCharDB = { rings = { list = list } },
    } })
    Prepare()
    Spy()
    return ns
  end

  local function SetMain(style)
    SofaboundDB.rings.style = style
    Rings.StyleChanged()
  end

  -- "A:ring B:flyout": every ring's style in use, in list order.
  local function InUse()
    local out = {}
    for i, ring in ipairs(Rings.All()) do out[i] = ring.id .. ":" .. tostring(ring.style) end
    return table.concat(out, " ")
  end

  -- Spec 025 removed the page order: the header never has a page attribute.
  local function NoPageAttributes()
    for name in pairs(ns.Ring.GetHeader().attributes) do
      assert.is_nil(name:find("^page%-"), name)
    end
  end

  local function Bound(key)
    local keys = wow.overrideBindings[ns.Ring.GetHeader()]
    return keys and keys[key] and keys[key].button
  end

  before_each(function()
    wow.Reset()
    problems = {}
  end)

  after_each(CheckClean)

  describe("load (AC1)", function()
    it("no saved styles: the main style is Ring and every ring is on Default", function()
      local list = { Rec("A"), Rec("B") }
      local before = Copy(list)
      Load(list)
      assert.equal("ring", SofaboundDB.rings.style)
      assert.equal("ring", Rings.MainStyle())
      assert.equal("A:ring B:ring", InUse())
      assert.same(before, SofaboundCharDB.rings.list)
    end)

    it("loading twice gives the same result, with bad styles cleaned up", function()
      Load({ Rec("A", "default"), Rec("B", "flyout"), Rec("C", "ring"), Rec("a", "junk") }, "junk")
      assert.equal("A:ring B:flyout C:ring", InUse())
      assert.equal("junk", SofaboundCharDB.rings.list[4].style) -- a duplicate ID is left alone
      local db, char = Copy(SofaboundDB), Copy(SofaboundCharDB)
      Load(SofaboundCharDB.rings.list, SofaboundDB.rings.style)
      assert.same(db, SofaboundDB)
      assert.same(char, SofaboundCharDB)
      assert.equal("A:ring B:flyout C:ring", InUse())
    end)

    it("saved styles are in use after a load (AC2)", function()
      Load({ Rec("A"), Rec("B", "ring"), Rec("C", "flyout") }, "flyout")
      assert.equal("flyout", Rings.MainStyle())
      assert.equal("A:flyout B:ring C:flyout", InUse())
      Load({ Rec("A"), Rec("B", "ring"), Rec("C", "flyout") }, "ring")
      assert.equal("A:ring B:ring C:flyout", InUse())
    end)

    it("each ring's style is applied before its slices are written", function()
      ns = wow.LoadAddon({ savedVariables = {
        SofaboundDB = { rings = { style = "flyout" } },
        SofaboundCharDB = { rings = { list = { Rec("A"), Rec("B", "ring") } } },
      } })
      Prepare()
      Spy()
      local layout = ns.RingDisplay.Layout
      ns.RingDisplay.Layout = function(ring)
        log[#log + 1] = "layout " .. ring.id
        return layout(ring)
      end
      wow.FireEvent("ADDON_LOADED", wow.ADDON_NAME)
      assert.same({ "style A flyout", "layout A", "style B ring", "layout B" }, log)
    end)
  end)

  describe("SetStyle (AC2, AC6)", function()
    it("saves each style, applies it, and saves Default as no value", function()
      Load({ Rec("A") })
      local ring, record = Rings.Get("A"), SofaboundCharDB.rings.list[1]
      local slices = record.slices
      for _, case in ipairs({
        { "ring", "ring", "Ring A now uses the Ring style." },
        { "flyout", "flyout", "Ring A now uses the Flyout style." },
        { nil, "ring", "Ring A now uses the default style (Ring)." },
      }) do
        changes = {}
        local ok, message = Rings.SetStyle(ring, case[1])
        assert.is_true(ok)
        assert.equal(case[3], message)
        assert.equal(case[1], rawget(record, "style"))
        assert.equal(case[2], ring.style)
        assert.same({ ring }, changes)
      end
      assert.same(Rec("A"), record) -- the field is gone and nothing else changed
      assert.equal(slices, record.slices)
      SetMain("flyout")
      Rings.SetStyle(ring, "ring")
      assert.same({ true, "Ring A now uses the default style (Flyout)." }, { Rings.SetStyle(ring, nil) })
      assert.equal("flyout", ring.style)
    end)

    it("a style change closes the open ring (another one here) before anything else changes", function()
      Load({ Rec("A"), Rec("B") })
      local a, b = Rings.Get("A"), Rings.Get("B")
      Tap("SofaboundRingB")
      assert.is_true(b:IsOpen())
      local closeAll, styleAtClose, savedAtClose = ns.Ring.CloseAll, nil, "unset"
      ns.Ring.CloseAll = function()
        styleAtClose, savedAtClose = a.style, a.record.style
        return closeAll()
      end
      Rings.OnChange(function(ring) log[#log + 1] = "changed " .. ring.id end)
      assert.is_true((Rings.SetStyle(a, "flyout")))
      assert.equal("ring", styleAtClose)
      assert.is_nil(savedAtClose)
      assert.is_false(b:IsOpen())
      assert.is_nil(Bound("PAD2"))
      assert.same({ "close", "style A flyout", "changed A" }, log)
    end)

    it("when the style in use stays the same, the open ring stays open", function()
      Load({ Rec("A"), Rec("B") })
      local a, b = Rings.Get("A"), Rings.Get("B")
      Tap("SofaboundRingB")
      assert.is_true((Rings.SetStyle(a, "ring")))
      assert.is_true(b:IsOpen())
      assert.equal("ring", a.record.style)
      assert.same({ "style A ring" }, log)
      assert.same({ a }, changes)
      assert.is_true((Rings.SetStyle(a, nil)))
      assert.is_true(b:IsOpen())
      assert.is_nil(a.record.style)
      assert.same({ a, a }, changes)
    end)

    it("the style that's already saved: true, and nothing happens", function()
      Load({ Rec("A"), Rec("B", "flyout") })
      local before = Copy(SofaboundCharDB)
      Tap("SofaboundRingA")
      assert.is_true((Rings.SetStyle(Rings.Get("A"), nil)))
      assert.is_true((Rings.SetStyle(Rings.Get("B"), "flyout")))
      assert.is_true(Rings.Get("A"):IsOpen())
      assert.same(before, SofaboundCharDB)
      assert.same({}, log)
      assert.same({}, changes)
    end)

    it("rejects invalid values, and rings that aren't registered", function()
      Load({ Rec("A", "flyout"), Rec("B") })
      local a, b = Rings.Get("A"), Rings.Get("B")
      Rings.Delete("B")
      log, changes = {}, {}
      local before = Copy(SofaboundCharDB)
      for _, bad in ipairs({ "default", "Ring", "", 1, true, false, {} }) do
        assert.same({ false, Rings.BAD_STYLE_TEXT }, { Rings.SetStyle(a, bad) })
      end
      for _, ring in ipairs({ b, {}, { key = "a" }, "A", 5 }) do
        assert.same({ false, Rings.NO_SUCH_RING_TEXT }, { Rings.SetStyle(ring, "ring") })
      end
      assert.same({ false, Rings.NO_SUCH_RING_TEXT }, { Rings.SetStyle(nil, "ring") })
      assert.same(before, SofaboundCharDB)
      assert.equal("flyout", a.style)
      assert.same({}, log)
      assert.same({}, changes)
    end)

    it("in combat it returns the combat message and changes nothing, now or after combat", function()
      Load({ Rec("A") })
      local a = Rings.Get("A")
      local before = Copy(SofaboundCharDB)
      Tap("SofaboundRingA")
      EnterCombat()
      for _, style in ipairs({ "ring", "flyout", "junk" }) do
        assert.same({ false, COMBAT }, { Rings.SetStyle(a, style) })
      end
      assert.same({ false, COMBAT }, { Rings.SetStyle(a, nil) })
      assert.same({ false, COMBAT }, { Rings.SetStyle(nil, "ring") })
      LeaveCombat()
      assert.is_true(a:IsOpen())
      assert.same(before, SofaboundCharDB)
      assert.equal("ring", a.style)
      assert.same({}, log)
      assert.same({}, changes)
    end)

    it("doesn't rebuild the slices or touch the macro", function()
      Load({ Rec("A") })
      wow.InstallMacros()
      wow.macros.character[1] = {
        name = "SB Ring A", icon = 134400, body = "/click SofaboundRingA", perCharacter = true,
      }
      local a, rebuilt = Rings.Get("A"), 0
      local setSlices = a.SetSlices
      a.SetSlices = function(...)
        rebuilt = rebuilt + 1
        return setSlices(...)
      end
      Rings.SetStyle(a, "flyout")
      Rings.SetStyle(a, nil)
      assert.equal(0, rebuilt)
      assert.same({}, wow.macroCalls)
      assert.equal(134400, wow.macros.character[1].icon)
      assert.is_nil(a.record.macroIcon)
    end)

    it("works without RingDisplay.SetStyle, without RingDisplay, and when it raises", function()
      Load({ Rec("A") })
      local a, display = Rings.Get("A"), ns.RingDisplay
      display.SetStyle = nil
      assert.is_true((Rings.SetStyle(a, "flyout")))
      ns.RingDisplay = nil
      assert.is_true((Rings.SetStyle(a, "ring")))
      ns.RingDisplay = display
      display.SetStyle = function() error("boom") end
      assert.has_no.errors(function() Rings.SetStyle(a, "flyout") end)
      assert.equal("flyout", a.style)
      assert.has_no.errors(function() Rings.SetStyle(a, "ring") end)
      assert.equal(4, #changes) -- one notification each
      TakeErrors(2) -- reported, not hidden
    end)
  end)

  describe("edits, reuse and renames (AC6)", function()
    it("add, remove, move, swap, clear and rename keep the style", function()
      Load({ Rec("A", "flyout", 3), Rec("B") })
      local a = Rings.Get("A")
      local steps = {
        function() return Rings.AddEntry(a, "item", 104) end,
        function() return Rings.RemoveSlot(a, 1) end,
        function() return Rings.MoveSlot(a, 1, 3) end,
        function() return Rings.SwapSlots(a, 1, 2) end,
        function() return Rings.ClearRing(a) end,
        function() return Rings.AddEntry(a, "item", 101) end,
      }
      for i, step in ipairs(steps) do
        assert.is_true((step()), "step " .. i)
        assert.equal("flyout", SofaboundCharDB.rings.list[1].style)
        assert.equal("A:flyout B:ring", InUse())
      end
      local layout = ns.RingDisplay.Layout
      ns.RingDisplay.Layout = function(ring)
        log[#log + 1] = "layout " .. ring.id
        return layout(ring)
      end
      log = {}
      assert.is_true((Rings.Rename("A", "Mid")))
      assert.equal("flyout", SofaboundCharDB.rings.list[1].style)
      assert.equal("Mid:flyout B:ring", InUse())
      -- The first layout is the old ring being retired. The style comes before the new slices.
      assert.same({ "layout A", "style Mid flyout", "layout Mid" }, log)
      log = {}
      assert.is_true((Rings.Rename("Mid", "A"))) -- back to the idle frames
      assert.equal(a, Rings.Get("A"))
      assert.equal("A:flyout B:ring", InUse())
      assert.same({ "layout Mid", "style A flyout", "layout A" }, log)
    end)

    it("a new ring that reuses a deleted flyout ring's ID and frames starts on Default", function()
      Load({ Rec("1", "flyout"), Rec("B") })
      local old = Rings.Get("1")
      assert.is_true((Rings.Delete("1")))
      assert.equal(1, #SofaboundCharDB.rings.list)
      assert.equal("flyout", old.style) -- what the reused frames still have
      log = {}
      local ok, ring = Rings.Create()
      assert.is_true(ok)
      assert.equal(old, ring)
      assert.equal("ring", ring.style)
      assert.same({ id = "1", slices = {} }, ring.record)
      assert.same({ "style 1 ring" }, log)
      Rings.AddEntry(ring, "item", 101)
    end)

    it("a reused ring-style ID starts on Flyout when that's the main style", function()
      Load({ Rec("1", "ring"), Rec("B", "ring") }, "flyout")
      local old = Rings.Get("1")
      Rings.Delete("1")
      local _, ring = Rings.Create()
      assert.equal(old, ring)
      assert.equal("flyout", ring.style)
      assert.is_nil(ring.record.style)
      Rings.AddEntry(ring, "item", 101)
    end)

    it("renaming onto a retired ring's frames uses the renamed ring's style", function()
      Load({ Rec("Food", "flyout"), Rec("A", "ring"), Rec("B") })
      local food = Rings.Get("Food")
      Rings.Delete("Food")
      assert.is_true((Rings.Rename("A", "Food")))
      assert.equal(food, Rings.Get("Food"))
      assert.equal("Food:ring B:ring", InUse())
    end)

    it("a failed rename gives the old ring its style back before its slices are rebuilt", function()
      for _, failure in ipairs({ "nil", "raise" }) do
        Load({ Rec("A", "flyout"), Rec("B") })
        local a, before = Rings.Get("A"), Copy(SofaboundCharDB)
        local new, layout = ns.Ring.New, ns.RingDisplay.Layout
        ns.Ring.New = function(record)
          if record.id == "Food" then
            if failure == "raise" then error("boom") end
            return nil
          end
          local ring = new(record)
          ring.style = "ring" -- a stale value that must not be relied on
          log = {}
          return ring
        end
        ns.RingDisplay.Layout = function(ring)
          log[#log + 1] = "layout " .. ring.id
          return layout(ring)
        end
        assert.is_false((Rings.Rename("A", "Food")))
        assert.equal(a, Rings.Get("A"))
        assert.same(before, SofaboundCharDB)
        assert.same({ "style A flyout", "layout A" }, log)
        assert.equal("A:flyout B:ring", InUse())
        assert.same({}, changes)
      end
    end)

    it("a hidden ring that appears after a delete gets its own or the main style", function()
      for _, case in ipairs({
        { own = "flyout", main = "ring", style = "flyout" },
        { own = nil, main = "ring", style = "ring" },
        { own = nil, main = "flyout", style = "flyout" },
        { own = "ring", main = "flyout", style = "ring" },
      }) do
        local list = {}
        for i = 1, 8 do list[i] = Rec("R" .. i) end
        list[9] = Rec("R9", case.own)
        Load(list, case.main)
        assert.is_nil(Rings.Get("R9"))
        assert.is_true((Rings.Delete("R1")))
        assert.equal(case.style, Rings.Get("R9").style)
      end
    end)
  end)

  describe("the main style (AC7)", function()
    local function LoadMixed(main, enabled)
      Load({ Rec("A"), Rec("B", "ring"), Rec("C", "flyout"), Rec("D") }, main, enabled)
    end

    it("out of combat: closes first, then updates Default rings, then the editor", function()
      LoadMixed("ring")
      local before = Copy(SofaboundCharDB)
      Tap("SofaboundRingA")
      local closeAll, atClose = ns.Ring.CloseAll, nil
      ns.Ring.CloseAll = function()
        atClose = { InUse(), Rings.MainStyle(), Rings.Get("A"):IsOpen() }
        return closeAll()
      end
      SetMain("flyout")
      assert.same({ "A:ring B:ring C:flyout D:ring", "ring", true }, atClose)
      assert.is_false(Rings.Get("A"):IsOpen())
      assert.same({ "close", "style A flyout", "style D flyout", "refresh" }, log)
      assert.equal("A:flyout B:ring C:flyout D:flyout", InUse())
      assert.equal("flyout", Rings.MainStyle())
      assert.same(before, SofaboundCharDB) -- no ring's saved choice changes
      assert.same({}, changes)             -- not a ring edit
      log = {}
      SetMain("ring")
      assert.same({ "close", "style A ring", "style D ring", "refresh" }, log)
      assert.equal("A:ring B:ring C:flyout D:ring", InUse())
    end)

    it("the same value again does nothing, and a bad value counts as Ring", function()
      LoadMixed("ring")
      Tap("SofaboundRingA")
      SetMain("ring")
      SetMain("junk")
      SofaboundDB.rings.style = nil
      Rings.StyleChanged()
      assert.is_true(Rings.Get("A"):IsOpen())
      assert.same({}, log)
    end)

    it("in combat nothing in use changes; the latest value is applied once when combat ends", function()
      LoadMixed("flyout")
      Tap("SofaboundRingB")
      EnterCombat()
      local header = ns.Ring.GetHeader()
      local opener = header:GetAttribute("opener-index")
      SetMain("ring")
      SetMain("flyout")
      SetMain("ring")
      assert.equal("ring", SofaboundDB.rings.style) -- the saved value does change
      assert.equal("flyout", Rings.MainStyle())
      assert.equal("A:flyout B:ring C:flyout D:flyout", InUse())
      assert.equal(opener, header:GetAttribute("opener-index"))
      assert.is_true(Rings.Get("B"):IsOpen())
      assert.same({}, log)
      LeaveCombat()
      assert.same({ "close", "style A ring", "style D ring", "refresh" }, log)
      assert.is_false(Rings.Get("B"):IsOpen())
      assert.equal("ring", Rings.MainStyle())
      assert.equal("A:ring B:ring C:flyout D:ring", InUse())
      log = {}
      EnterCombat()
      LeaveCombat()
      assert.same({}, log) -- only once
      assert.same({}, changes)
    end)

    it("changed and changed back in combat: nothing closes and nothing is applied", function()
      LoadMixed("ring")
      Tap("SofaboundRingA")
      EnterCombat()
      SetMain("flyout")
      SetMain("ring")
      LeaveCombat()
      assert.is_true(Rings.Get("A"):IsOpen())
      assert.same({}, log)
      assert.equal("A:ring B:ring C:flyout D:ring", InUse())
    end)

    it("when combat ends it runs after the pending close and on/off change, before the rebuilds", function()
      LoadMixed("ring")
      Tap("SofaboundRingA")
      EnterCombat()
      wow.FireEvent("CINEMATIC_START") -- a pending close
      SofaboundDB.rings.enabled = false
      Rings.SettingsChanged()
      SetMain("flyout")
      Rings.Get("B").record.slices = { { kind = "item", id = 999 } }
      Rings.MarkRebuild("B")
      local setEnabled, layout = ns.Ring.SetEnabled, ns.RingDisplay.Layout
      ns.Ring.SetEnabled = function(enabled)
        log[#log + 1] = "enabled " .. tostring(enabled)
        return setEnabled(enabled)
      end
      ns.RingDisplay.Layout = function(ring)
        log[#log + 1] = "layout " .. ring.id
        return layout(ring)
      end
      LeaveCombat()
      -- One close each from the pending close, turning rings off, and the style change.
      assert.same({ "close", "enabled false", "close", "close", "style A flyout", "style D flyout",
        "refresh", "layout B" }, log)
    end)

    it("a login in combat uses the value saved by the time rings are created", function()
      ns = wow.LoadAddon({ savedVariables = {
        SofaboundDB = { rings = { style = "ring" } },
        SofaboundCharDB = { rings = { list = { Rec("A"), Rec("B", "ring") } } },
      } })
      Prepare()
      Spy()
      wow.inCombat = true
      wow.FireEvent("ADDON_LOADED", wow.ADDON_NAME)
      SetMain("flyout")
      assert.is_false(Rings.IsAvailable())
      assert.same({}, log)
      LeaveCombat()
      assert.equal("flyout", Rings.MainStyle())
      assert.equal("A:flyout B:ring", InUse())
      for _, entry in ipairs(log) do
        assert.not_equal("close", entry)
        assert.not_equal("refresh", entry)
      end
    end)

    it("still applies while rings are turned off", function()
      LoadMixed("ring", false)
      SetMain("flyout")
      assert.equal("A:flyout B:ring C:flyout D:flyout", InUse())
      assert.is_false(ns.Ring.GetHeader():GetAttribute("rings-enabled"))
      EnterCombat()
      SetMain("ring")
      LeaveCombat()
      assert.equal("A:ring B:ring C:flyout D:ring", InUse())
      Tap("SofaboundRingA")
      assert.is_false(Rings.Get("A"):IsOpen())
    end)

    it("before ADDON_LOADED and while rings are unavailable it does nothing", function()
      ns = wow.LoadAddon({ savedVariables = { SofaboundCharDB = { rings = { list = { Rec("A") } } } } })
      Prepare()
      Spy()
      assert.has_no.errors(Rings.StyleChanged)
      assert.equal("ring", Rings.MainStyle())
      _G.RegisterStateDriver = nil
      wow.FireEvent("ADDON_LOADED", wow.ADDON_NAME)
      assert.is_false(Rings.IsAvailable())
      log = {}
      local chat = #wow.chat
      assert.has_no.errors(function()
        SetMain("flyout")
        EnterCombat()
        SetMain("ring")
        LeaveCombat()
      end)
      assert.same({}, log)
      assert.equal(chat, #wow.chat)
      assert.same({ false, Rings.UNAVAILABLE_TEXT }, { Rings.SetStyle({}, "flyout") })
    end)

    it("a missing or broken editor doesn't stop the change or the pending rebuilds", function()
      LoadMixed("ring")
      local editor = ns.RingEditor
      ns.RingEditor = nil
      assert.has_no.errors(function() SetMain("flyout") end)
      ns.RingEditor = editor
      editor.Refresh = function() error("boom") end
      local a = Rings.Get("A")
      EnterCombat()
      SetMain("ring")
      table.remove(a.record.slices, 1)
      Rings.MarkRebuild("A")
      wow.expectErrors = true -- the error is raised inside FireEvent
      LeaveCombat()
      wow.expectErrors = false
      assert.equal("ring", Rings.MainStyle())
      assert.equal(1, a.button:GetAttribute("slice-count"))
      TakeErrors(1) -- reported, not hidden
    end)
  end)

  describe("no page order, and LB and RB show no other ring (spec 025 AC6, AC7)", function()
    it("All still returns every ring, and the header has no page attributes", function()
      Load({ Rec("A"), Rec("B", "flyout"), Rec("C", "ring", 0), Rec("D", "ring") })
      assert.equal("A:ring B:flyout C:ring D:ring", InUse())
      NoPageAttributes()
    end)

    it("no edit or style change writes a page attribute", function()
      Load({ Rec("A"), Rec("B", "flyout"), Rec("C"), Rec("D", "flyout", 0) })
      local function Check(ok)
        assert.is_true(ok)
        NoPageAttributes()
      end
      Check((Rings.AddEntry(Rings.Get("D"), "item", 101)))
      Check((Rings.SetStyle(Rings.Get("D"), "ring")))
      Check((Rings.SetStyle(Rings.Get("B"), nil)))
      Check((Rings.ClearRing(Rings.Get("C"))))
      Check((Rings.SetStyle(Rings.Get("C"), "flyout")))
      Check((Rings.AddEntry(Rings.Get("C"), "item", 101)))
      Check((Rings.SetStyle(Rings.Get("C"), "ring")))
      Check((Rings.Rename("B", "Mid")))
      Check((Rings.Delete("A")))
      SetMain("flyout")
      NoPageAttributes()
      local ok, new = Rings.Create()
      Check(ok)
      Check((Rings.AddEntry(new, "item", 101)))
      Check((Rings.SetStyle(new, "ring")))
      assert.same({ "Mid", "C", "D", new.id }, (function()
        local ids = {}
        for i, ring in ipairs(Rings.All()) do ids[i] = ring.id end
        return ids
      end)())
    end)

    for _, combat in ipairs({ false, true }) do
      it("Ring/Flyout/Ring: from each ring, LB and RB are unbound and change nothing, combat = "
          .. tostring(combat), function()
        Load({ Rec("A"), Rec("B", "flyout"), Rec("C") })
        local rings = { Rings.Get("A"), Rings.Get("B"), Rings.Get("C") }
        local header = ns.Ring.GetHeader()
        if combat then EnterCombat() end
        for n, ring in ipairs(rings) do
          Tap("SofaboundRing" .. ring.id)
          local want = { n == 1, n == 2, n == 3 }
          for _, key in ipairs({ "PADRSHOULDER", "PADLSHOULDER", "PADRSHOULDER" }) do
            assert.is_nil(Bound("PADLSHOULDER"))
            assert.is_nil(Bound("PADRSHOULDER"))
            assert.is_false(wow.PressKey(key))
            assert.same(want, { rings[1]:IsOpen(), rings[2]:IsOpen(), rings[3]:IsOpen() }, ring.id)
            assert.equal(ring.index, header:GetAttribute("opener-index"))
            assert.is_nil(header:GetAttribute("shown-index"))
          end
        end
        assert.same({}, wow.secureActions)
        wow.PressKey("PAD2")
        assert.same({ false, false, false }, { rings[1]:IsOpen(), rings[2]:IsOpen(), rings[3]:IsOpen() })
        for owner, keys in pairs(wow.overrideBindings) do
          assert.is_nil(keys.PAD2, tostring(owner))
        end
      end)
    end
  end)
end)

-- 032 F1 (spec 018 Behavior 1.6): the shared no-use rule for drops and `add`.
describe("Rings.ItemHasNoUse (032 F1)", function()
  local ns, Rings
  local LINEN, POTION, TOY = 2589, 13446, 54452

  before_each(function()
    ns = wow.LoadAndInit()
    Rings = ns.Rings
    wow.items[LINEN] = { name = "Linen Cloth", icon = 1, count = 20 }
    wow.items[POTION] = { name = "Major Healing Potion", icon = 2, count = 1, spell = "Healing Potion" }
    wow.items[TOY] = { name = "Toy Train Set", icon = 3 }
    wow.toys[TOY] = { name = "Toy Train Set", icon = 3, owned = true }
  end)

  after_each(function() _G.issecretvalue = function() return false end end)

  it("is true only for a loaded, non-toy item with no item spell", function()
    assert.is_true(Rings.ItemHasNoUse(LINEN))
    assert.is_false(Rings.ItemHasNoUse(POTION))
    assert.is_false(Rings.ItemHasNoUse(TOY)) -- an owned toy with no item spell
    wow.toys[TOY].owned = false
    assert.is_true(Rings.ItemHasNoUse(TOY)) -- a toy not owned is just an item
  end)

  it("an unloaded item (no name) is never no-use, and nothing is requested by the check", function()
    wow.items[LINEN].cached = false
    assert.is_false(Rings.ItemHasNoUse(LINEN))
    assert.same({}, wow.itemLoadRequests)
  end)

  it("bad arguments are never no-use", function()
    assert.is_false(Rings.ItemHasNoUse(nil))
    for _, v in ipairs({ "2589", "item:2589", {}, true }) do
      assert.is_false(Rings.ItemHasNoUse(v))
    end
  end)

  it("a missing or raising GetItemSpell or GetItemNameByID means can't tell (not refused)", function()
    local real = C_Item.GetItemSpell
    C_Item.GetItemSpell = nil
    assert.is_false(Rings.ItemHasNoUse(LINEN))
    C_Item.GetItemSpell = function() error("boom") end
    assert.is_false(Rings.ItemHasNoUse(LINEN))
    C_Item.GetItemSpell = real
    local realName = C_Item.GetItemNameByID
    C_Item.GetItemNameByID = function() error("boom") end
    assert.is_false(Rings.ItemHasNoUse(LINEN))
    C_Item.GetItemNameByID = nil
    assert.is_false(Rings.ItemHasNoUse(LINEN))
    C_Item.GetItemNameByID = realName
    assert.is_true(Rings.ItemHasNoUse(LINEN))
  end)

  it("a missing, raising or secret PlayerHasToy means can't tell (not refused)", function()
    _G.PlayerHasToy = nil
    assert.is_false(Rings.ItemHasNoUse(LINEN))
    _G.PlayerHasToy = function() error("boom") end
    assert.is_false(Rings.ItemHasNoUse(LINEN))
    _G.PlayerHasToy = function() return "SECRET" end
    _G.issecretvalue = function(v) return v == "SECRET" end
    assert.is_false(Rings.ItemHasNoUse(LINEN))
  end)

  it("a secret name or item ID means can't tell; a secret spell counts as a use", function()
    wow.items[LINEN].name = "SECRET"
    _G.issecretvalue = function(v) return v == "SECRET" end
    assert.is_false(Rings.ItemHasNoUse(LINEN))
    wow.items[LINEN].name = "Linen Cloth"
    _G.issecretvalue = function(v) return v == LINEN end
    assert.is_false(Rings.ItemHasNoUse(LINEN))
    wow.items[LINEN].spell = "SECRET"
    _G.issecretvalue = function(v) return v == "SECRET" end
    assert.is_false(Rings.ItemHasNoUse(LINEN))
  end)

  it("AddEntry refuses a no-use item with the item's name, after the ring refusals", function()
    local ok, ring = Rings.Create()
    assert.is_true(ok)
    local refused, message = Rings.AddEntry(ring, "item", LINEN)
    assert.is_false(refused)
    assert.equal("Rings can't hold Linen Cloth.", message)
    assert.same({}, ring.record.slices)
    wow.inCombat = true
    assert.equal(Rings.COMBAT_TEXT, select(2, Rings.AddEntry(ring, "item", LINEN)))
    wow.inCombat = false
    assert.equal(Rings.NO_SUCH_RING_TEXT, select(2, Rings.AddEntry({}, "item", LINEN)))
    assert.is_true((Rings.AddEntry(ring, "item", POTION)))
    assert.is_true((Rings.AddEntry(ring, "toy", TOY)))
  end)
end)

-- 032 F2 (C1, user decision K1): keys carry a hidden use spell ("Opening"), so a loaded item of class
-- Key (Enum.ItemClass.Key, 13) counts as no use too.
describe("Rings.ItemHasNoUse keys (032 F2)", function()
  local ns, Rings
  local KEY, POTION, TOY = 267089, 13446, 54452

  before_each(function()
    ns = wow.LoadAndInit()
    Rings = ns.Rings
    wow.items[KEY] = { name = "Krol'dok Compound Key", icon = 1, count = 1, spell = "Opening", classID = 13 }
    wow.items[POTION] = { name = "Major Healing Potion", icon = 2, count = 1, spell = "Healing Potion" }
    wow.items[TOY] = { name = "Toy Train Set", icon = 3, spell = "Use", classID = 13 }
    wow.toys[TOY] = { name = "Toy Train Set", icon = 3, owned = true }
  end)

  after_each(function()
    _G.issecretvalue = function() return false end
    _G.Enum = nil
  end)

  it("a loaded key with a use spell is no use; an on-use class 0 item isn't", function()
    assert.is_true(Rings.IsKeyItem(KEY))
    assert.is_true(Rings.ItemHasNoUse(KEY))
    assert.is_false(Rings.IsKeyItem(POTION))
    assert.is_false(Rings.ItemHasNoUse(POTION))
  end)

  it("an owned toy is never refused, even with class Key", function()
    assert.is_false(Rings.ItemHasNoUse(TOY))
  end)

  it("an unloaded key is never no use (checked only once the name is known)", function()
    wow.items[KEY].cached = false
    assert.is_false(Rings.ItemHasNoUse(KEY))
  end)

  it("uses 13 when Enum.ItemClass is missing, and Enum.ItemClass.Key when it's a plain number", function()
    _G.Enum = nil
    assert.is_true(Rings.ItemHasNoUse(KEY))
    _G.Enum = { ItemClass = { Key = 99 } }
    assert.is_false(Rings.ItemHasNoUse(KEY))
    wow.items[KEY].classID = 99
    assert.is_true(Rings.ItemHasNoUse(KEY))
    _G.Enum = { ItemClass = { Key = "13" } } -- not a number: the fallback
    assert.is_false(Rings.ItemHasNoUse(KEY))
    wow.items[KEY].classID = 13
    assert.is_true(Rings.ItemHasNoUse(KEY))
    _G.Enum = { ItemClass = { Key = "SECRET" } }
    _G.issecretvalue = function(v) return v == "SECRET" end
    assert.is_true(Rings.ItemHasNoUse(KEY))
  end)

  it("a missing, raising, junk or secret class read means not a key (the spell rule decides)", function()
    local real = C_Item.GetItemInfoInstant
    C_Item.GetItemInfoInstant = nil
    assert.is_false(Rings.ItemHasNoUse(KEY))
    C_Item.GetItemInfoInstant = function() error("boom") end
    assert.is_false(Rings.ItemHasNoUse(KEY))
    C_Item.GetItemInfoInstant = function() end -- no answer
    assert.is_false(Rings.ItemHasNoUse(KEY))
    C_Item.GetItemInfoInstant = real
    wow.items[KEY].classID = "13"
    assert.is_false(Rings.ItemHasNoUse(KEY))
    wow.items[KEY].classID = function() return "SECRET" end
    _G.issecretvalue = function(v) return v == "SECRET" end
    assert.is_false(Rings.ItemHasNoUse(KEY))
    wow.items[KEY].spell = nil -- no spell: refused by the spell rule as before
    assert.is_true(Rings.ItemHasNoUse(KEY))
  end)

  it("AddEntry refuses a loaded key with its name and leaves the ring unchanged", function()
    local ok, ring = Rings.Create()
    assert.is_true(ok)
    local added, message = Rings.AddEntry(ring, "item", KEY)
    assert.is_false(added)
    assert.equal("Rings can't hold Krol'dok Compound Key.", message)
    assert.same({}, ring.record.slices)
    assert.is_true((Rings.AddEntry(ring, "item", POTION)))
  end)
end)

-- 032 F2 Do 4: key slices saved before the fix aren't removed or hidden.
describe("existing key slices (032 F2)", function()
  it("load and stay in the ring", function()
    local KEY = 267089
    local ns = wow.LoadAndInit({ savedVariables = { SofaboundCharDB = { rings = { list = {
      { id = "1", slices = { { kind = "item", id = KEY } } } } } } } })
    wow.items[KEY] = { name = "Krol'dok Compound Key", icon = 1, count = 1, spell = "Opening", classID = 13 }
    local ring = ns.Rings.Get("1")
    assert.same({ { kind = "item", id = KEY } }, ring.record.slices)
    assert.same({ { kind = "item", id = KEY } }, SofaboundCharDB.rings.list[1].slices)
  end)
end)
