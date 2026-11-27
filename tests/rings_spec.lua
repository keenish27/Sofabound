-- The ring registry (spec 008 T7): rings from saved data, the settings switch, auto-close on
-- windows and cinematics, combat catch-up and the missing-API switch-off.
local wow = require("tests.wow_stubs")

local UNAVAILABLE = "Controller item rings are unavailable on this client."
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
  return { CouchcraftCharDB = { rings = { list = { { id = "1", slices = Copy(slices) } } } } }
end

local function Init(savedVariables)
  return wow.LoadAndInit({ savedVariables = savedVariables or SavedWith(THREE) })
end

local function Tap(name)
  return wow.RunClickCommand(name or "CouchcraftRing1")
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

  it("loads in TOC order after Ring.lua and before Settings.lua", function()
    local pos = {}
    for i, f in ipairs(wow.TocFiles()) do pos[f] = i end
    assert.equal(pos["Ring.lua"] + 1, pos["Rings.lua"])
    assert.is_true(pos["Rings.lua"] < pos["Settings.lua"])
  end)

  describe("saved data (AC10)", function()
    local SAVED
    before_each(function()
      SAVED = { rings = { list = {
        { id = "1", slices = {
          { kind = "item", id = 111 }, { kind = "mount", id = 5 }, { kind = "spell", id = 222 },
          { kind = "item", id = 333 },
        } },
        { id = "Food", slices = { { kind = "item", id = 444 } } },
        { id = "FOOD", slices = { { kind = "item", id = 555 } } },
      } } }
    end)

    it("creates ring 1 and Food with their valid slices; the duplicate is kept, not created", function()
      local foodBefore = Copy(SAVED.rings.list[2])
      local dupBefore = Copy(SAVED.rings.list[3])
      assert.has_no.errors(function() ns = Init({ CouchcraftCharDB = SAVED }) end)
      local ring = ns.Rings.Get("1")
      assert.is_not_nil(ring)
      assert.equal(_G.CouchcraftRing1, ring.button)
      assert.same({ { "item", "item:111" }, { "spell", 222 }, { "item", "item:333" } }, Slices(ring.button))
      local food = ns.Rings.Get("Food")
      assert.is_not_nil(food)
      assert.equal(_G.CouchcraftRingFood, food.button)
      assert.same({ { "item", "item:444" } }, Slices(food.button))
      assert.is_nil(_G.CouchcraftRingFOOD)
      assert.same(foodBefore, CouchcraftCharDB.rings.list[2])
      assert.same(dupBefore, CouchcraftCharDB.rings.list[3])
      assert.equal(SAVED, CouchcraftCharDB)
      assert.equal(CouchcraftCharDB.rings.list[1], ring.record)
      assert.equal(CouchcraftCharDB.rings.list[2], food.record)
      assert.same({ ring, food }, ns.Rings.All())
    end)

    it("a /reload with the same saved table gives the same result", function()
      Init({ CouchcraftCharDB = SAVED })
      local after = Copy(CouchcraftCharDB)
      ns = Init({ CouchcraftCharDB = CouchcraftCharDB })
      assert.same(after, CouchcraftCharDB)
      assert.same({ { "item", "item:111" }, { "spell", 222 }, { "item", "item:333" } },
        Slices(ns.Rings.Get("1").button))
      assert.same({ { "item", "item:444" } }, Slices(ns.Rings.Get("Food").button))
      assert.equal(2, #ns.Rings.All())
    end)

    it("empty saved data stays empty: no ring is added or created (spec 011 AC3)", function()
      ns = wow.LoadAndInit()
      assert.same({}, CouchcraftCharDB.rings.list)
      assert.is_nil(ns.Rings.Get("1"))
      assert.same({}, ns.Rings.All())
      assert.is_nil(ns.Rings.Record("1"))
      assert.is_true(ns.Rings.IsAvailable())
    end)

    it("garbage saved rings don't raise and still give ring 1", function()
      assert.has_no.errors(function()
        ns = Init({ CouchcraftCharDB = { rings = { list = { 5, "x", { id = 7 }, { id = "1", slices = "no" } } } } })
      end)
      assert.is_not_nil(ns.Rings.Get("1"))
      assert.equal(0, ns.Rings.Get("1").button:GetAttribute("slice-count"))
    end)

    it("rings start closed after login or /reload", function()
      assert.is_false(Rings.Get("1"):IsOpen())
      assert.is_false(Rings.Get("1").frame:IsShown())
      ns = Init({ CouchcraftCharDB = CouchcraftCharDB })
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
      ns = Init({ CouchcraftCharDB = { rings = { list = list } } })
      assert.equal(CouchcraftCharDB.rings.list[9], ns.Rings.Record("food"))
      assert.equal(CouchcraftCharDB.rings.list[9], ns.Rings.Record("FOOD"))
      assert.is_nil(ns.Rings.Get("Food")) -- the 9th: kept, not created
      assert.equal(CouchcraftCharDB.rings.list[1], ns.Rings.Record("r1"))
      assert.is_nil(ns.Rings.Record("Other"))
    end)

    it("CreateRing refuses a second ring with the same ID, bad records and combat", function()
      assert.is_nil(Rings.CreateRing({ id = "1", slices = {} }))
      assert.is_nil(Rings.CreateRing({ id = "Food Yum", slices = {} }))
      assert.is_nil(Rings.CreateRing(nil))
      EnterCombat()
      assert.is_nil(Rings.CreateRing({ id = "Food", slices = {} }))
      assert.is_nil(_G.CouchcraftRingFood)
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
      assert.equal(_G.CouchcraftRingFood, food.button)
      assert.same({ { "item", "item:900" }, { "item", "item:901" } }, Slices(food.button))
    end)

    it("Record returns the Food record when it's saved", function()
      CouchcraftCharDB.rings.list[#CouchcraftCharDB.rings.list + 1] = foodRecord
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
      Tap("CouchcraftRingFood")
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
      { "a bag", function() wow.bagsOpen = true end },
      { "the world map", function() _G.CreateFrame("Frame", "WorldMapFrame", _G.UIParent) end },
    }

    for _, signal in ipairs(SIGNALS) do
      it("closes within 0.25 s of " .. signal[1] .. " out of combat", function()
        Tap()
        assert.is_true(ring:IsOpen())
        wow.AdvanceTime(0.25)
        assert.is_true(ring:IsOpen()) -- nothing open yet
        signal[2]()
        wow.AdvanceTime(0.25)
        assert.is_false(ring:IsOpen())
        assert.same({}, wow.blocked)
      end)

      it("stays open in combat on " .. signal[1] .. ", then closes at PLAYER_REGEN_ENABLED", function()
        Tap()
        EnterCombat()
        signal[2]()
        wow.AdvanceTime(1)
        assert.is_true(ring:IsOpen())
        assert.same({}, wow.blocked)
        LeaveCombat()
        assert.is_false(ring:IsOpen())
        assert.same({}, wow.blocked)
      end)
    end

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

    it("a pinned chat-link tooltip (ItemRefTooltip) doesn't close the ring", function()
      local tooltip = _G.CreateFrame("Frame", "ItemRefTooltip", _G.UIParent)
      tooltip:Show()
      Tap()
      wow.AdvanceTime(0.5)
      assert.is_true(ring:IsOpen())
    end)

    it("any special frame that is a GameTooltip is skipped, whatever its name", function()
      local tip = _G.CreateFrame("Frame", "SomeAddonPopup", _G.UIParent)
      function tip.GetObjectType() return "GameTooltip" end
      table.insert(_G.UISpecialFrames, "SomeAddonPopup")
      Tap()
      wow.AdvanceTime(0.5)
      assert.is_true(ring:IsOpen())
    end)

    it("ColorPickerFrame still counts as a window", function()
      _G.CreateFrame("Frame", "ColorPickerFrame", _G.UIParent)
      Tap()
      wow.AdvanceTime(0.25)
      assert.is_false(ring:IsOpen())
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

    it("checks windows only while a ring is open", function()
      local calls = 0
      _G.IsAnyBagOpen = function() calls = calls + 1 return false end
      wow.AdvanceTime(1)
      assert.equal(0, calls)
      Tap()
      wow.AdvanceTime(0.25)
      assert.equal(1, calls)
      Tap()
      wow.AdvanceTime(1)
      assert.equal(1, calls)
    end)

    it("missing or broken window APIs don't raise and close nothing", function()
      _G.GetUIPanel, _G.UISpecialFrames, _G.IsAnyBagOpen = nil, nil, nil
      Tap()
      assert.has_no.errors(function() wow.AdvanceTime(0.5) end)
      assert.is_true(ring:IsOpen())
      _G.GetUIPanel = function() error("broken") end
      _G.UISpecialFrames = { 5, "NoSuchFrame", false }
      assert.has_no.errors(function() wow.AdvanceTime(0.5) end)
      assert.is_true(ring:IsOpen())
    end)

    it("death/vehicle/pet battle still close it through the state driver", function()
      Tap()
      EnterCombat()
      wow.SetMacroConditions({ dead = true })
      assert.is_false(ring:IsOpen())
      assert.same({}, wow.blocked)
    end)
  end)

  describe("settings switch (AC12)", function()
    local ring

    before_each(function()
      wow.SetStick(STICK, 0, 0)
      ring = Rings.Get("1")
    end)

    it("IsEnabled reads CouchcraftDB.rings.enabled, default on", function()
      assert.is_true(CouchcraftDB.rings.enabled)
      assert.is_true(Rings.IsEnabled())
      CouchcraftDB.rings.enabled = false
      assert.is_false(Rings.IsEnabled())
    end)

    it("a saved false starts with taps refused", function()
      ns = wow.LoadAndInit({ savedVariables = {
        CouchcraftDB = { rings = { enabled = false } }, CouchcraftCharDB = SavedWith(THREE).CouchcraftCharDB,
      } })
      Tap()
      assert.is_false(ns.Rings.Get("1"):IsOpen())
      assert.is_false(ns.Ring.GetHeader():GetAttribute("rings-enabled"))
    end)

    it("off closes an open ring and refuses taps; on again works; contents kept", function()
      Tap()
      assert.is_true(ring:IsOpen())
      CouchcraftDB.rings.enabled = false
      Rings.SettingsChanged()
      assert.is_false(ring:IsOpen())
      Tap()
      assert.is_false(ring:IsOpen())
      assert.equal(3, ring.button:GetAttribute("slice-count"))
      assert.equal(3, #CouchcraftCharDB.rings.list[1].slices)
      CouchcraftDB.rings.enabled = true
      Rings.SettingsChanged()
      Tap()
      assert.is_true(ring:IsOpen())
      assert.same({}, wow.blocked)
    end)

    it("off in combat waits for PLAYER_REGEN_ENABLED", function()
      Tap()
      EnterCombat()
      CouchcraftDB.rings.enabled = false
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
      assert.is_nil(_G.CouchcraftRing1)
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
      "GET_ITEM_INFO_RECEIVED", "ITEM_DATA_LOAD_RESULT" }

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
      wow.items[111] = { name = "Bread", icon = 1, count = 5 }
      wow.SetStick(STICK, 0, 0)
      Tap()
      EnterCombat()
      wow.items[111].count = 2
      assert.has_no.errors(function() wow.FireEvent("BAG_UPDATE_DELAYED") end)
      assert.same({}, wow.blocked)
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
        assert.is_nil(_G.CouchcraftRing1)
        assert.is_nil(_G.CouchcraftRing1_Close)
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
        -- The rest of the addon loaded: the settings page with the bumper checkboxes, and
        -- bumper switching's saved state.
        assert.equal(1, #wow.settingsUI.addOnCategories)
        assert.is_not_nil(wow.settingsUI.settings.COUCHCRAFT_TABSWITCH_ENABLED)
        assert.is_not_nil(wow.settingsUI.settings.COUCHCRAFT_AHBUYCONFIRM_ENABLED)
        assert.is_true(ns.TabSwitch.IsEnabled())
        assert.is_true(ns.AHBuyConfirm.IsEnabled())
        -- Saved rings untouched.
        assert.same(THREE, CouchcraftCharDB.rings.list[1].slices)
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
      assert.is_nil(_G.CouchcraftRing1)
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

    it("missing macro APIs don't turn rings off (only /cc ring macro needs them)", function()
      assert.is_nil(_G.CreateMacro)
      assert.is_nil(_G.EditMacro)
      assert.is_nil(_G.GetMacroIndexByName)
      assert.is_true(Rings.IsAvailable())
      assert.is_not_nil(Rings.Get("1"))
      assert.equal(0, Count(UNAVAILABLE))
    end)
  end)

  it("Rings.lua never names Blizzard's controller menu or binding state", function()
    local handle = assert(io.open("Couchcraft/Rings.lua", "r"))
    local text = handle:read("*a")
    handle:close()
    assert.is_nil(text:find("[Ww]heel"))
    assert.is_nil(text:find("[Rr]adial"))
    assert.is_nil(text:find("GamepadMode", 1, true))
  end)
end)

-- Several rings (spec 011 T4): no default ring, the first 8 created, Create and the slot-edit API.
describe("Rings: several rings (spec 011 T4)", function()
  local MAX_TEXT = "You already have 8 rings."
  local COMBAT = "Can't change rings in combat."
  local ns, Rings, changes

  local function Load(list)
    ns = wow.LoadAndInit({ savedVariables = { CouchcraftCharDB = { rings = { list = list } } } })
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

  -- The header's page order as ring IDs.
  local function PageOrder()
    local header = ns.Ring.GetHeader()
    local byIndex = {}
    for _, ring in ipairs(Rings.All()) do byIndex[ring.index] = ring.id end
    local ids = {}
    for i = 1, header:GetAttribute("page-count") or 0 do
      ids[i] = byIndex[header:GetAttribute("page-" .. i)] or "?"
    end
    return ids
  end

  local function RingGlobals()
    local names = {}
    for name in pairs(_G) do
      if type(name) == "string" and name:find("^CouchcraftRing") then names[#names + 1] = name end
    end
    return names
  end

  local function Items()
    for id = 101, 109 do wow.items[id] = { name = "Thing" .. id, icon = 5000 + id, count = 1 } end
    wow.spells[900] = { name = "Renew", icon = 9, known = true, usable = true }
    wow.spells[902] = { name = "Smite", icon = 11, known = false, usable = false }
  end

  describe("load (AC3, AC4)", function()
    it("no saved data: an empty saved list and no CouchcraftRing globals", function()
      ns = wow.LoadAndInit()
      assert.same({ list = {} }, CouchcraftCharDB.rings)
      assert.same({}, RingGlobals())
      assert.same({}, ns.Rings.All())
      assert.is_true(ns.Rings.IsAvailable())
    end)

    it("creates every valid saved ring in saved order; bad and duplicate records stay untouched", function()
      local dup = { id = "FOOD", slices = { { kind = "item", id = 7 } } }
      local bad = { id = "Bad!", slices = { { kind = "item", id = 8 } } }
      Load({ Rec("1", 3), Rec("Food", 2), dup, bad })
      assert.same({ "1", "Food" }, Ids(Rings.All()))
      assert.equal(3, _G.CouchcraftRing1:GetAttribute("slice-count"))
      assert.equal(2, _G.CouchcraftRingFood:GetAttribute("slice-count"))
      assert.same({ id = "FOOD", slices = { { kind = "item", id = 7 } } }, CouchcraftCharDB.rings.list[3])
      assert.same({ id = "Bad!", slices = { { kind = "item", id = 8 } } }, CouchcraftCharDB.rings.list[4])
      assert.equal(dup, CouchcraftCharDB.rings.list[3])
      assert.equal(4, #CouchcraftCharDB.rings.list)
      assert.same({ "1", "Food" }, PageOrder())
    end)

    it("ten valid saved rings: the first 8 created, the last 2 kept and not created", function()
      local list = {}
      for i = 1, 10 do list[i] = Rec("R" .. i, 1) end
      local nine, ten = Rec("R9", 1), Rec("R10", 1)
      Load(list)
      assert.same({ "R1", "R2", "R3", "R4", "R5", "R6", "R7", "R8" }, Ids(Rings.All()))
      assert.is_nil(_G.CouchcraftRingR9)
      assert.is_nil(_G.CouchcraftRingR10)
      assert.is_nil(Rings.Get("R9"))
      assert.same(nine, CouchcraftCharDB.rings.list[9])
      assert.same(ten, CouchcraftCharDB.rings.list[10])
      assert.equal(8, #PageOrder())
    end)

    it("a second load of the same saved data gives the same result", function()
      local list = {}
      for i = 1, 10 do list[i] = Rec("R" .. i, i % 2) end
      Load(list)
      local saved = Copy(CouchcraftCharDB)
      local ids, order = Ids(Rings.All()), PageOrder()
      Load(CouchcraftCharDB.rings.list)
      assert.same(saved, CouchcraftCharDB)
      assert.same(ids, Ids(Rings.All()))
      assert.same(order, PageOrder())
      assert.same({ "R1", "R3", "R5", "R7" }, order) -- empty rings aren't paged
    end)

    it("an upgraded v0.6.x ring 1 keeps its slices and macro icon", function()
      Load({ { id = "1", slices = { { kind = "spell", id = 900 } }, macroIcon = 4242 } })
      assert.same({ { id = "1", slices = { { kind = "spell", id = 900 } }, macroIcon = 4242 } },
        CouchcraftCharDB.rings.list)
      assert.equal(900, _G.CouchcraftRing1:GetAttribute("slice-1-value"))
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
      assert.equal(_G.CouchcraftRing2, ring.button)
      assert.same({ id = "2", slices = {} }, CouchcraftCharDB.rings.list[3])
      assert.equal(CouchcraftCharDB.rings.list[3], ring.record)
      assert.same({ "1", "Food", "2" }, Ids(Rings.All()))
      assert.same({}, wow.macroCalls)
      assert.same({ ring }, changes)
      assert.same({ "1" }, PageOrder()) -- a new ring is empty: not paged yet
    end)

    it("with no rings makes 1; the next is 2", function()
      Load({})
      assert.equal("1", select(2, Rings.Create()).id)
      assert.equal("2", select(2, Rings.Create()).id)
      assert.same({ { id = "1", slices = {} }, { id = "2", slices = {} } }, CouchcraftCharDB.rings.list)
      assert.equal(2, #changes)
    end)

    it("with 8 usable records (hidden ones count) it's refused and nothing is saved", function()
      local list = {}
      for i = 1, 8 do list[i] = Rec("R" .. i) end
      Load(list)
      local before = Copy(CouchcraftCharDB)
      assert.same({ false, MAX_TEXT }, { Rings.Create() })
      assert.same(before, CouchcraftCharDB)
      list = {}
      for i = 1, 9 do list[i] = Rec("R" .. i) end
      Load(list)
      before = Copy(CouchcraftCharDB)
      assert.same({ false, MAX_TEXT }, { Rings.Create() })
      assert.same(before, CouchcraftCharDB)
      assert.same({}, changes)
    end)

    it("in combat it's refused and nothing is saved", function()
      Load({ Rec("1", 1) })
      local before = Copy(CouchcraftCharDB)
      wow.inCombat = true
      assert.same({ false, COMBAT }, { Rings.Create() })
      assert.same(before, CouchcraftCharDB)
      assert.is_nil(_G.CouchcraftRing2)
      assert.same({}, changes)
      assert.same({}, wow.blocked)
    end)

    it("a foreign global with the new ring's name: refused and the record is taken back", function()
      Load({ Rec("1", 1) })
      _G.CouchcraftRing2 = {}
      local before = Copy(CouchcraftCharDB)
      local ok, message = Rings.Create()
      assert.is_false(ok)
      assert.equal("Couldn't create Ring 2.", message)
      assert.same(before, CouchcraftCharDB)
      assert.same({ "1" }, Ids(Rings.All()))
      assert.same({}, changes)
    end)

    it("refused while rings are unavailable", function()
      ns = wow.LoadAndInit({ beforeLoad = function() _G.SecureHandlerWrapScript = nil end })
      local ok, message = ns.Rings.Create()
      assert.is_false(ok)
      assert.equal("Controller item rings are unavailable on this client.", message)
      assert.same({ list = {} }, CouchcraftCharDB.rings)
    end)
  end)

  describe("CreateRing and retired instances", function()
    it("a reused instance gets one watcher and joins the page order at its list place", function()
      Load({ Rec("1", 1) })
      local one = Rings.Get("1")
      local idle = ns.Ring.New(Rec("Food"))
      idle:SetSlices({ { kind = "item", id = 101 } })
      ns.Ring.SetPageOrder({ idle, one })
      assert.same({ "Food", "1" }, (function()
        local h, ids = ns.Ring.GetHeader(), {}
        for i = 1, h:GetAttribute("page-count") do
          ids[i] = h:GetAttribute("page-" .. i) == idle.index and "Food" or "1"
        end
        return ids
      end)())
      assert.is_true(idle:Retire())
      local children = #idle.frame.children
      local ring = Rings.CreateRing(Rec("Food", 1))
      assert.equal(idle, ring)
      assert.is_not_nil(ring.watcher)
      assert.equal(children + 1, #idle.frame.children)
      assert.same({ "1", "Food" }, PageOrder())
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
        name = "CC Ring 1", icon = 134400, body = "/click CouchcraftRing1", perCharacter = true,
      }
      one = Rings.Get("1")
    end)

    it("adds a valid item: saved, attributes rebuilt, macro icon synced, paged, listeners once", function()
      local ok, message = Rings.AddEntry(one, "item", 101)
      assert.is_true(ok)
      assert.equal("Added Thing101 to Ring 1 (slice 1).", message)
      assert.same({ { kind = "item", id = 101 } }, CouchcraftCharDB.rings.list[1].slices)
      assert.equal(1, one.button:GetAttribute("slice-count"))
      assert.equal("item:101", one.button:GetAttribute("slice-1-value"))
      assert.equal(5101, wow.macros.character[1].icon)
      assert.equal(5101, CouchcraftCharDB.rings.list[1].macroIcon)
      assert.same({ { kind = "edit", index = 121, icon = 5101 } }, wow.macroCalls)
      assert.same({ "1" }, PageOrder())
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
        local before = Copy(CouchcraftCharDB)
        assert.same({ false, case[3] }, { Rings.AddEntry(one, case[1], case[2]) })
        assert.same(before, CouchcraftCharDB)
      end
      assert.is_true((Rings.AddEntry(one, "item", 101)))
      local before = Copy(CouchcraftCharDB)
      assert.same({ false, "Thing101 is already in Ring 1." }, { Rings.AddEntry(one, "item", 101) })
      assert.same(before, CouchcraftCharDB)
      for id = 102, 108 do assert.is_true((Rings.AddEntry(one, "item", id))) end
      before = Copy(CouchcraftCharDB)
      local calls = #wow.macroCalls
      assert.same({ false, "Ring 1 is full (8 slices). Remove one first." }, { Rings.AddEntry(one, "item", 109) })
      assert.same(before, CouchcraftCharDB)
      assert.equal(calls, #wow.macroCalls)
      assert.equal(8, #changes)
    end)

    it("refuses garbage, a ring that isn't registered, and combat", function()
      local before = Copy(CouchcraftCharDB)
      local garbage = { { "mount", 1 }, { "item", "101" }, { "item", nil }, { nil, nil }, { "spell", 0 / 0 } }
      for _, args in ipairs(garbage) do
        local ok = Rings.AddEntry(one, args[1], args[2])
        assert.is_false(ok)
      end
      assert.same({ false, "That ring no longer exists." }, { Rings.AddEntry({ key = "1" }, "item", 101) })
      assert.same({ false, "That ring no longer exists." }, { Rings.AddEntry(nil, "item", 101) })
      wow.inCombat = true
      assert.same({ false, COMBAT }, { Rings.AddEntry(one, "item", 101) })
      assert.same(before, CouchcraftCharDB)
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

    it("ClearRing empties the ring and takes it out of the page order", function()
      assert.same({ "1" }, PageOrder())
      local ok, message = Rings.ClearRing(one)
      assert.is_true(ok)
      assert.equal("Ring 1 is now empty.", message)
      assert.same({}, CouchcraftCharDB.rings.list[1].slices)
      assert.equal(0, one.button:GetAttribute("slice-count"))
      assert.same({}, PageOrder())
      assert.same({ one }, changes)
    end)

    it("filling an empty ring adds it to the page order in list order", function()
      assert.is_true((Rings.AddEntry(food, "item", 105)))
      assert.same({ "1", "Food" }, PageOrder())
      assert.is_true((Rings.RemoveSlot(food, 1)))
      assert.same({ "1" }, PageOrder())
      assert.same({ food, food }, changes)
    end)

    it("bad slots, an empty ring, a ring that isn't registered and combat are refused with nothing changed", function()
      local before = Copy(CouchcraftCharDB)
      local NO_SLICE = "Ring 1 has no such slice. Pick 1 to 4 (see /cc ring list)."
      for _, bad in ipairs({ 0, 5, 1.5, -1, "1", false }) do
        assert.same({ false, NO_SLICE }, { Rings.RemoveSlot(one, bad) })
        assert.same({ false, NO_SLICE }, { Rings.MoveSlot(one, bad, 1) })
        assert.same({ false, NO_SLICE }, { Rings.MoveSlot(one, 1, bad) })
        assert.same({ false, NO_SLICE }, { Rings.SwapSlots(one, bad, 1) })
        assert.same({ false, NO_SLICE }, { Rings.SwapSlots(one, 1, bad) })
      end
      local EMPTY = "Ring Food is empty. Add items with /cc rings."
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
      assert.same(before, CouchcraftCharDB)
      assert.same({}, changes)
      assert.same({}, wow.blocked)
    end)

    it("slash add/remove/clear go through the API (listeners run)", function()
      SlashCmdList.COUCHCRAFT("ring 1 remove 1")
      SlashCmdList.COUCHCRAFT("ring Food add 105")
      SlashCmdList.COUCHCRAFT("ring Food clear")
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

    it("OnChange ignores a non-function", function()
      Load({})
      assert.has_no.errors(function() Rings.OnChange(nil); Rings.OnChange("x") end)
      assert.is_true((Rings.Create()))
      assert.equal(1, #changes)
    end)
  end)
end)
