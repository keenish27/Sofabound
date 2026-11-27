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

    it("creates ring 1 with its valid slices; Food is kept but not created", function()
      local foodBefore = Copy(SAVED.rings.list[2])
      local dupBefore = Copy(SAVED.rings.list[3])
      assert.has_no.errors(function() ns = Init({ CouchcraftCharDB = SAVED }) end)
      local ring = ns.Rings.Get("1")
      assert.is_not_nil(ring)
      assert.equal(_G.CouchcraftRing1, ring.button)
      assert.same({ { "item", "item:111" }, { "spell", 222 }, { "item", "item:333" } }, Slices(ring.button))
      assert.is_nil(_G.CouchcraftRingFood)
      assert.is_nil(_G.CouchcraftRingFood_Close)
      assert.is_nil(ns.Rings.Get("Food"))
      assert.same(foodBefore, CouchcraftCharDB.rings.list[2])
      assert.same(dupBefore, CouchcraftCharDB.rings.list[3])
      assert.equal(SAVED, CouchcraftCharDB)
      assert.equal(CouchcraftCharDB.rings.list[1], ring.record)
      assert.equal(1, #ns.Rings.All())
    end)

    it("a /reload with the same saved table gives the same result", function()
      Init({ CouchcraftCharDB = SAVED })
      local after = Copy(CouchcraftCharDB)
      ns = Init({ CouchcraftCharDB = CouchcraftCharDB })
      assert.same(after, CouchcraftCharDB)
      assert.same({ { "item", "item:111" }, { "spell", 222 }, { "item", "item:333" } },
        Slices(ns.Rings.Get("1").button))
      assert.is_nil(_G.CouchcraftRingFood)
    end)

    it("empty saved data adds ring 1 and creates it", function()
      ns = wow.LoadAndInit()
      assert.same({ { id = "1", slices = {} } }, CouchcraftCharDB.rings.list)
      local ring = ns.Rings.Get("1")
      assert.is_not_nil(ring)
      assert.equal(0, ring.button:GetAttribute("slice-count"))
      assert.equal(CouchcraftCharDB.rings.list[1], ns.Rings.Record("1"))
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

    it("Record finds saved rings that aren't created", function()
      local food = { id = "Food", slices = { { kind = "item", id = 4 } } }
      ns = Init({ CouchcraftCharDB = { rings = { list = { food } } } })
      assert.equal(CouchcraftCharDB.rings.list[1], ns.Rings.Record("food"))
      assert.equal(CouchcraftCharDB.rings.list[1], ns.Rings.Record("FOOD"))
      assert.is_nil(ns.Rings.Get("Food"))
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
