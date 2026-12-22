-- The Sofabound settings page (spec 005 T3, spec 006 T5): registration through the fake
-- Settings API (wow.InstallSettings), the settings driving TabSwitch and AHBuyConfirm, and
-- /sofabound settings.
local wow = require("tests.wow_stubs")

local PREFIX = "SofaboundTabIndicators_"
local MASTER = "SOFABOUND_TABSWITCH_ENABLED"
local AH = "SOFABOUND_TABSWITCH_WINDOW_AuctionHouse"
local COMM = "SOFABOUND_TABSWITCH_WINDOW_Communities"
local BUY = "SOFABOUND_AHBUYCONFIRM_ENABLED"
local BUY_NAME = "Auction House buy confirmation"
local BUY_TOOLTIP = "A buys and B cancels in the Auction House Buy dialog while using a controller."
local XS = "SOFABOUND_AHXSHORTCUTS_ENABLED" -- spec 034 T4
local XS_NAME = "Auction House X shortcuts"
local XS_TOOLTIP = "With a controller in the Auction House, tap X to go to the quantity. Hold X until the ring "
  .. "fills, then release it to buy, buy out or post."
local SEARCH = "SOFABOUND_AHSEARCHSHORTCUTS_ENABLED" -- spec 028 T2
local SEARCH_NAME = "Search and Filter shortcuts"
local SEARCH_TOOLTIP = "With a controller on the Auction House Buy tab, Select jumps to the search box and Start "
  .. "goes to Filter."
local SELL = "SOFABOUND_AHSELLPLACE_ENABLED" -- spec 029 T2
local SELL_NAME = "Auction House Sell slot jump" -- spec 034 A4
local SELL_TOOLTIP = "With a controller, going to the Auction House Sell tab with an item on your cursor takes you "
  .. "to the Sell slot. Press A to place the item and go to its price."
local MAP = "SOFABOUND_MINIMAPBUTTON_ENABLED" -- spec 037
local MAP_NAME = "Minimap button"
local MAP_TOOLTIP = "Show the Sofabound button on the minimap. Click it to open the ring editor."
local STICK = "SOFABOUND_STICKSCROLL_ENABLED" -- spec 022: the master of the stick scrolling group
local STICK_NAME = "Right-stick scrolling"
local STICK_TOOLTIP = "While using a controller, the right stick scrolls the list under the cursor (or the main "
  .. "list) in supported windows."
local STICK_AH = "SOFABOUND_STICKSCROLL_WINDOW_AuctionHouse"
local STICK_COMM = "SOFABOUND_STICKSCROLL_WINDOW_Communities" -- spec 022 T3
local RINGS = "SOFABOUND_RINGS_ENABLED"
local RINGS_NAME = "Controller item rings"
local RINGS_TOOLTIP = "Tap an SB Ring macro on an action bar to open that ring."
local FLYOUT = "SOFABOUND_RINGS_FLYOUT_DEFAULT" -- spec 023 T3
local FLICK = "SOFABOUND_RINGS_FLICK" -- spec 026 T1
local FLICK_NAME = "Use ring entries by flicking the right stick"
local FLICK_TOOLTIP = "Push the right stick toward an entry in an open ring or flyout and let go to use it. "
  .. "You can still tap the ring's button again instead. Turns on the game's GamePadStickAxisButtons setting "
  .. "while a ring or flyout is open."
local COMBAT_MESSAGE = "Settings can be opened after combat."
local MISSING_MESSAGE = "The settings page isn't available on this client."

--- Loads the addon; `before(ns)` runs after the stubs are reset and before ADDON_LOADED.
--  The Settings API is installed unless opts.noSettings.
local function Init(opts)
  opts = opts or {}
  local ns = wow.LoadAddon({ savedVariables = opts.savedVariables })
  wow.InstallGamepadUI()
  wow.SetInputStyle("Gamepad")
  if not opts.noSettings then wow.InstallSettings() end
  if opts.before then opts.before(ns) end
  wow.FireEvent("ADDON_LOADED", wow.ADDON_NAME)
  return ns
end

local function Setting(variable) return wow.settingsUI.settings[variable] end

local function Layout()
  return wow.settingsUI.addOnCategories[1].layout.initializers
end

local function Bound()
  local result = {}
  for _, bindings in pairs(wow.overrideBindings) do
    for key, binding in pairs(bindings) do result[key] = binding.button end
  end
  return result
end

local function AssertBoundTo(key)
  local bound = Bound()
  assert.equal(PREFIX .. key .. "Left", bound.PADLSHOULDER)
  assert.equal(PREFIX .. key .. "Right", bound.PADRSHOULDER)
end

local function AssertUnbound() assert.same({}, Bound()) end

local function IsShowing(key)
  local container = _G[PREFIX .. key]
  return container ~= nil and container:IsVisible() == true
end

local function ChatContains(text)
  for _, line in ipairs(wow.chat) do
    if line:find(text, 1, true) then return true end
  end
  return false
end

--- Minimal Auction House fake: three tabs in .Tabs, selection by index in selectedTab.
local function MakeAuctionHouse()
  local frame = _G.CreateFrame("Frame", "AuctionHouseFrame", _G.UIParent)
  frame.Tabs = {}
  for i = 1, 3 do
    local tab = _G.CreateFrame("Button", nil, frame)
    tab:SetScript("OnClick", function() frame.selectedTab = i end)
    frame.Tabs[i] = tab
  end
  frame.selectedTab = 1
  return frame
end

--- Minimal Communities fake: Chat and Roster CheckButtons and the focus methods.
local function MakeCommunities()
  local frame = _G.CreateFrame("Frame", "CommunitiesFrame", _G.UIParent)
  function frame.FocusGamepad() end
  function frame.UnfocusGamepad() end
  for _, key in ipairs({ "ChatTab", "RosterTab" }) do
    local tab = _G.CreateFrame("CheckButton", nil, frame)
    tab:SetScript("OnClick", function(self)
      frame.ChatTab:SetChecked(false)
      frame.RosterTab:SetChecked(false)
      self:SetChecked(true)
    end)
    frame[key] = tab
  end
  frame.ChatTab:SetChecked(true)
  return frame
end

local function LoadWindows()
  local ah, comm = MakeAuctionHouse(), MakeCommunities()
  wow.loadedAddOns.Blizzard_AuctionHouseUI = true
  wow.loadedAddOns.Blizzard_Communities = true
  wow.FireEvent("ADDON_LOADED", "Blizzard_AuctionHouseUI")
  wow.FireEvent("ADDON_LOADED", "Blizzard_Communities")
  return ah, comm
end

describe("Settings page", function()
  it("loads in TOC order after TabSwitchWindows", function()
    local pos = {}
    for i, f in ipairs(wow.TocFiles()) do pos[f] = i end
    assert.is_number(pos["Settings.lua"])
    assert.is_true(pos["Settings.lua"] > pos["TabSwitchWindows.lua"])
  end)

  describe("registration (AC1)", function()
    it("registers one add-on category: a QoL header, thirteen checkboxes and the Edit rings button", function()
      Init()
      assert.equal(1, #wow.settingsUI.categories)
      assert.equal(1, #wow.settingsUI.addOnCategories)
      local category = wow.settingsUI.addOnCategories[1]
      assert.equal("Sofabound", category:GetName())
      local inits = Layout()
      assert.equal(16, #inits)
      assert.equal("header", inits[1].kind)
      assert.equal("QoL", inits[1]:GetName())
      for i = 2, 15 do assert.equal("checkbox", inits[i].kind) end
      assert.equal("Controller bumper tab switching", inits[2]:GetName())
      assert.equal("LB/RB switch tabs in supported windows while using a controller.", inits[2]:GetTooltip())
      assert.equal("Auction House", inits[3]:GetName())
      assert.equal("Communities", inits[4]:GetName())
      assert.equal(Setting(MASTER), inits[2]:GetSetting())
      assert.equal(Setting(AH), inits[3]:GetSetting())
      assert.equal(Setting(COMM), inits[4]:GetSetting())
      assert.equal(BUY_NAME, inits[5]:GetName())
      assert.equal(BUY_TOOLTIP, inits[5]:GetTooltip())
      assert.equal(Setting(BUY), inits[5]:GetSetting())
      assert.equal(XS_NAME, inits[6]:GetName()) -- spec 034 T4
      assert.equal(XS_TOOLTIP, inits[6]:GetTooltip())
      assert.equal(Setting(XS), inits[6]:GetSetting())
      assert.equal(SEARCH_NAME, inits[7]:GetName()) -- spec 028 T2
      assert.equal(SEARCH_TOOLTIP, inits[7]:GetTooltip())
      assert.equal(Setting(SEARCH), inits[7]:GetSetting())
      assert.equal(SELL_NAME, inits[8]:GetName()) -- spec 029 T2
      assert.equal(SELL_TOOLTIP, inits[8]:GetTooltip())
      assert.equal(Setting(SELL), inits[8]:GetSetting())
      assert.equal(MAP_NAME, inits[9]:GetName()) -- spec 037
      assert.equal(MAP_TOOLTIP, inits[9]:GetTooltip())
      assert.equal(Setting(MAP), inits[9]:GetSetting())
      assert.equal(STICK_NAME, inits[10]:GetName()) -- spec 022 T1 (spec 021 T4 before)
      assert.equal(STICK_TOOLTIP, inits[10]:GetTooltip())
      assert.equal(Setting(STICK), inits[10]:GetSetting())
      assert.equal("Auction House", inits[11]:GetName())
      assert.equal(Setting(STICK_AH), inits[11]:GetSetting())
      assert.equal("Communities", inits[12]:GetName()) -- spec 022 T3
      assert.equal(Setting(STICK_COMM), inits[12]:GetSetting())
      assert.equal(RINGS_NAME, inits[13]:GetName())
      assert.equal(RINGS_TOOLTIP, inits[13]:GetTooltip())
      assert.equal(Setting(RINGS), inits[13]:GetSetting())
      assert.equal(Setting(FLYOUT), inits[14]:GetSetting()) -- spec 023 T3
      assert.equal(Setting(FLICK), inits[15]:GetSetting()) -- spec 026 T1
      assert.equal("button", inits[16].kind) -- spec 011 T10
    end)

    it("all but the flyout checkbox read true on a fresh DB", function()
      Init()
      for _, variable in ipairs({ MASTER, AH, COMM, BUY, XS, SEARCH, SELL, STICK, STICK_AH, STICK_COMM, RINGS,
        FLICK }) do
        assert.is_true(Setting(variable):GetValue())
        assert.equal("boolean", Setting(variable):GetVariableType())
      end
    end)

    it("registers only SOFABOUND_-prefixed variables", function()
      Init()
      local n = 0
      for variable in pairs(wow.settingsUI.settings) do
        n = n + 1
        assert.truthy(variable:match("^SOFABOUND_[%w_]+$"), variable)
      end
      assert.equal(14, n)
    end)

    it("binds to the same SofaboundDB tables, never replacing them", function()
      local ns = Init()
      local tabSwitch, windows = SofaboundDB.tabSwitch, SofaboundDB.tabSwitch.windows
      assert.equal(ns.db, SofaboundDB)
      Setting(MASTER):SetValue(false)
      Setting(AH):SetValue(false)
      assert.equal(false, SofaboundDB.tabSwitch.enabled)
      assert.equal(false, SofaboundDB.tabSwitch.windows.AuctionHouse)
      assert.equal(tabSwitch, SofaboundDB.tabSwitch)
      assert.equal(windows, SofaboundDB.tabSwitch.windows)
      SofaboundDB.tabSwitch.windows.Communities = false
      assert.is_false(Setting(COMM):GetValue())
    end)

    it("builds the window checkboxes from the registry, not from stale saved keys", function()
      Init({ savedVariables = { SofaboundDB = { tabSwitch = { enabled = true,
        windows = { AuctionHouse = true, Communities = true, OldWindow = false } } } } })
      assert.equal(16, #Layout())
      assert.is_nil(Setting("SOFABOUND_TABSWITCH_WINDOW_OldWindow"))
      assert.equal(false, SofaboundDB.tabSwitch.windows.OldWindow)
    end)

    it("a second ADDON_LOADED registers nothing again", function()
      Init()
      wow.FireEvent("ADDON_LOADED", wow.ADDON_NAME)
      assert.equal(1, #wow.settingsUI.categories)
      assert.equal(1, #wow.settingsUI.addOnCategories)
    end)

    it("prints nothing while registering", function()
      Init()
      assert.is_false(ChatContains("settings page"))
      assert.is_false(ChatContains(COMBAT_MESSAGE))
    end)
  end)

  describe("persistence (AC7)", function()
    it("saved false values survive registration", function()
      Init({ savedVariables = { SofaboundDB = { schemaVersion = 1,
        tabSwitch = { enabled = false, windows = { AuctionHouse = false, Communities = true } } } } })
      assert.is_false(Setting(MASTER):GetValue())
      assert.is_false(Setting(AH):GetValue())
      assert.is_true(Setting(COMM):GetValue())
    end)

    it("the 0.9 ahQuantityPicker is removed at load; the X shortcuts row starts on (spec 034 AC8)", function()
      Init({ savedVariables = { SofaboundDB = { schemaVersion = 1, ahQuantityPicker = { enabled = false } } } })
      assert.same({}, wow.errors)
      assert.is_nil(SofaboundDB.ahQuantityPicker)
      assert.equal(1, #wow.settingsUI.addOnCategories)
      assert.equal(16, #Layout())
      assert.is_true(Setting(XS):GetValue())
    end)

    it("a 0.3.0 DB starts with everything on", function()
      Init({ savedVariables = { SofaboundDB = { schemaVersion = 1 } } })
      assert.is_true(Setting(MASTER):GetValue())
      assert.is_true(Setting(AH):GetValue())
      assert.is_true(Setting(COMM):GetValue())
    end)
  end)

  describe("greying out (AC3)", function()
    it("window checkboxes hang off the master; the predicate follows the master only", function()
      Init()
      local inits = Layout()
      local masterInit = inits[2]
      assert.is_nil(masterInit:GetParentInitializer())
      assert.equal(masterInit, inits[3]:GetParentInitializer())
      assert.equal(masterInit, inits[4]:GetParentInitializer())
      assert.is_true(inits[3]:EvaluateModifyPredicates())
      Setting(MASTER):SetValue(false)
      assert.is_false(inits[3]:EvaluateModifyPredicates())
      assert.is_false(inits[4]:EvaluateModifyPredicates())
      assert.same({ AuctionHouse = true, Communities = true }, SofaboundDB.tabSwitch.windows)
      Setting(MASTER):SetValue(true)
      assert.is_true(inits[3]:EvaluateModifyPredicates())
      assert.is_true(inits[4]:EvaluateModifyPredicates())
      -- A window's own value doesn't grey its checkbox.
      Setting(AH):SetValue(false)
      assert.is_true(inits[3]:EvaluateModifyPredicates())
    end)

    it("the predicate only reads: no DB change, no binding call, no output", function()
      Init()
      LoadWindows()
      local function Snapshot()
        return { enabled = SofaboundDB.tabSwitch.enabled, windows = {
          AuctionHouse = SofaboundDB.tabSwitch.windows.AuctionHouse,
          Communities = SofaboundDB.tabSwitch.windows.Communities } }
      end
      local before = Snapshot()
      local calls, chat = #wow.overrideCalls, #wow.chat
      for _ = 1, 3 do Layout()[3]:EvaluateModifyPredicates() end
      assert.same(before, Snapshot())
      assert.equal(calls, #wow.overrideCalls)
      assert.equal(chat, #wow.chat)
    end)
  end)

  describe("value changes drive TabSwitch", function()
    it("each setting's callback calls SettingsChanged once and nothing else", function()
      local calls = 0
      Init({ before = function(ns)
        local original = ns.TabSwitch.SettingsChanged
        ns.TabSwitch.SettingsChanged = function() calls = calls + 1 return original() end
      end })
      calls = 0
      Setting(MASTER):SetValue(false)
      assert.equal(1, calls)
      Setting(AH):SetValue(false)
      Setting(COMM):SetValue(false)
      assert.equal(3, calls)
    end)

    it("master off unbinds a focused window and hides its icons; on again rebinds (AC3)", function()
      Init()
      local ah = LoadWindows()
      wow.SetGamepadFocus(ah, true)
      AssertBoundTo("AuctionHouse")
      assert.is_true(IsShowing("AuctionHouse"))
      Setting(MASTER):SetValue(false)
      AssertUnbound()
      assert.is_false(IsShowing("AuctionHouse"))
      assert.is_false(wow.PressBumper("RIGHT"))
      Setting(MASTER):SetValue(true)
      AssertBoundTo("AuctionHouse")
      assert.is_true(IsShowing("AuctionHouse"))
    end)

    it("Auction House off while focused unbinds at once; Communities still works; on rebinds (AC4, AC5)", function()
      Init()
      local ah, comm = LoadWindows()
      wow.SetGamepadFocus(ah, true)
      AssertBoundTo("AuctionHouse")
      Setting(AH):SetValue(false)
      AssertUnbound()
      assert.is_false(IsShowing("AuctionHouse"))
      wow.SetGamepadFocus(comm, true)
      AssertBoundTo("Communities")
      wow.PressBumper("RIGHT")
      assert.is_true(comm.RosterTab:GetChecked())
      wow.SetGamepadFocus(ah, true)
      AssertUnbound()
      Setting(AH):SetValue(true)
      AssertBoundTo("AuctionHouse")
      assert.is_true(IsShowing("AuctionHouse"))
      wow.PressBumper("RIGHT")
      assert.equal(2, ah.selectedTab)
    end)

    it("Communities off: AH still works (AC4, the other way round)", function()
      Init()
      local ah, comm = LoadWindows()
      Setting(COMM):SetValue(false)
      wow.SetGamepadFocus(comm, true)
      AssertUnbound()
      assert.is_false(IsShowing("Communities"))
      wow.SetGamepadFocus(ah, true)
      AssertBoundTo("AuctionHouse")
    end)

    it("a change in combat is saved at once and applied after combat, nothing blocked (AC6)", function()
      Init()
      local ah = LoadWindows()
      wow.SetGamepadFocus(ah, true)
      AssertBoundTo("AuctionHouse")
      wow.FireEvent("PLAYER_REGEN_DISABLED")
      wow.inCombat = true
      local mark = #wow.overrideCalls
      Setting(AH):SetValue(false)
      assert.equal(false, SofaboundDB.tabSwitch.windows.AuctionHouse)
      Setting(AH):SetValue(true)
      Setting(MASTER):SetValue(false)
      assert.equal(false, SofaboundDB.tabSwitch.enabled)
      assert.equal(mark, #wow.overrideCalls)
      assert.same({}, wow.blocked)
      wow.inCombat = false
      wow.FireEvent("PLAYER_REGEN_ENABLED")
      AssertUnbound()
      wow.FireEvent("PLAYER_REGEN_DISABLED")
      wow.inCombat = true
      Setting(MASTER):SetValue(true)
      wow.inCombat = false
      wow.FireEvent("PLAYER_REGEN_ENABLED")
      AssertBoundTo("AuctionHouse")
      for _, call in ipairs(wow.overrideCalls) do assert.is_false(call.inCombat) end
      assert.same({}, wow.blocked)
    end)
  end)

  describe("initialization applies the saved values (T1 nit)", function()
    it("calls SettingsChanged once at the end of init, with or without the Settings API", function()
      for _, noSettings in ipairs({ false, true }) do
        local calls = 0
        Init({ noSettings = noSettings, before = function(ns)
          local original = ns.TabSwitch.SettingsChanged
          ns.TabSwitch.SettingsChanged = function() calls = calls + 1 return original() end
        end })
        assert.equal(1, calls)
      end
    end)

    it("a window already loaded at init follows a saved off value", function()
      local ns = wow.LoadAddon({ savedVariables = { SofaboundDB = {
        tabSwitch = { enabled = true, windows = { AuctionHouse = false } } } } })
      wow.InstallGamepadUI()
      wow.SetInputStyle("Gamepad")
      wow.InstallSettings()
      local ah = MakeAuctionHouse()
      wow.loadedAddOns.Blizzard_AuctionHouseUI = true
      _G.GamepadMode.FrameControlsManager.focusedFrame = ah
      _G.GamepadMode.FrameControlsManager.isUIFocused = true
      wow.FireEvent("ADDON_LOADED", wow.ADDON_NAME)
      assert.equal("done", ns.TabSwitch.GetStatus("AuctionHouse"))
      AssertUnbound()
      assert.is_false(IsShowing("AuctionHouse"))
    end)
  end)

  describe("/sofabound settings (AC8)", function()
    it("opens the Sofabound category", function()
      local ns = Init()
      ns.HandleSlashCommand("settings")
      assert.equal(1, #wow.settingsUI.opened)
      assert.equal(wow.settingsUI.addOnCategories[1]:GetID(), wow.settingsUI.opened[1].id)
      assert.is_nil(wow.settingsUI.opened[1].scrollTo)
    end)

    it("is listed in /sofa help", function()
      local ns = Init()
      ns.HandleSlashCommand("help")
      assert.is_true(ChatContains("/sofa settings - Open the Sofabound settings page"))
    end)

    it("in combat prints the combat message and opens nothing", function()
      local ns = Init()
      wow.inCombat = true
      ns.HandleSlashCommand("settings")
      assert.same({}, wow.settingsUI.opened)
      assert.is_true(ChatContains(COMBAT_MESSAGE))
      wow.inCombat = false
      ns.HandleSlashCommand("settings")
      assert.equal(1, #wow.settingsUI.opened)
      assert.is_false(wow.settingsUI.opened[1].inCombat)
    end)

    it("with the Settings API missing prints the not-available message", function()
      local ns = Init({ noSettings = true })
      ns.HandleSlashCommand("settings")
      assert.is_true(ChatContains(MISSING_MESSAGE))
    end)

    it("with registration failed prints the not-available message and opens nothing", function()
      local ns = Init({ before = function()
        _G.Settings.CreateCheckbox = function() error("boom") end
      end })
      ns.HandleSlashCommand("settings")
      assert.is_true(ChatContains(MISSING_MESSAGE))
      assert.same({}, wow.settingsUI.opened)
    end)
  end)

  describe("missing or misbehaving Settings API (AC11)", function()
    local function AssertNoPage()
      assert.same({}, wow.settingsUI.addOnCategories)
    end

    it("without the API: no error, no category, and switching follows the saved values", function()
      local ns
      assert.has_no.errors(function()
        ns = Init({ noSettings = true, savedVariables = { SofaboundDB = {
          tabSwitch = { enabled = true, windows = { AuctionHouse = false } } } } })
      end)
      AssertNoPage()
      assert.is_nil(_G.Settings)
      local ah, comm = LoadWindows()
      wow.SetGamepadFocus(ah, true)
      AssertUnbound()
      wow.SetGamepadFocus(comm, true)
      AssertBoundTo("Communities")
      ns.db.tabSwitch.enabled = false
      ns.TabSwitch.SettingsChanged()
      AssertUnbound()
    end)

    for _, name in ipairs({ "RegisterVerticalLayoutCategory", "RegisterAddOnCategory", "RegisterAddOnSetting",
      "CreateCheckbox" }) do
      it("Settings." .. name .. " missing: no page, no error", function()
        assert.has_no.errors(function()
          Init({ before = function() _G.Settings[name] = nil end })
        end)
        AssertNoPage()
        assert.same({}, wow.settingsUI.settings)
      end)
    end

    it("the section header function missing: no page, no error", function()
      assert.has_no.errors(function()
        Init({ before = function() _G.CreateSettingsListSectionHeaderInitializer = nil end })
      end)
      AssertNoPage()
    end)

    it("Settings.VarType missing or different: no page, no error", function()
      Init({ before = function() _G.Settings.VarType = nil end })
      AssertNoPage()
      Init({ before = function() _G.Settings.VarType = { Boolean = 1 } end })
      AssertNoPage()
    end)

    it("Settings that isn't a table: no page, no error", function()
      assert.has_no.errors(function()
        Init({ before = function() _G.Settings = "nope" end })
      end)
      assert.same({}, wow.settingsUI.categories)
    end)

    it("CreateCheckbox that errors: no page, no error", function()
      assert.has_no.errors(function()
        Init({ before = function() _G.Settings.CreateCheckbox = function() error("boom") end end })
      end)
      AssertNoPage()
    end)

    it("a window checkbox that errors part way: no page, and no callbacks attached", function()
      local calls = 0
      Init({ before = function(ns)
        local original = _G.Settings.CreateCheckbox
        _G.Settings.CreateCheckbox = function(category, setting, tooltip)
          if setting:GetVariable() == COMM then error("boom") end
          return original(category, setting, tooltip)
        end
        local changed = ns.TabSwitch.SettingsChanged
        ns.TabSwitch.SettingsChanged = function() calls = calls + 1 return changed() end
      end })
      AssertNoPage()
      calls = 0
      Setting(MASTER):SetValue(false)
      assert.equal(0, calls)
    end)

    it("RegisterAddOnSetting handing back the previous call's setting: no page", function()
      local calls = 0
      Init({ before = function()
        local original, last = _G.Settings.RegisterAddOnSetting, nil
        _G.Settings.RegisterAddOnSetting = function(...)
          calls = calls + 1
          if last then return last end -- the client's stale secure-attribute result
          last = original(...)
          return last
        end
      end })
      AssertNoPage()
      -- Stopped at the first stale result, so RegisterBoolean's check caught it.
      assert.equal(2, calls)
    end)

    it("RegisterAddOnSetting returning nil: no page", function()
      Init({ before = function() _G.Settings.RegisterAddOnSetting = function() return nil end end })
      AssertNoPage()
    end)

    it("RegisterVerticalLayoutCategory returning someone else's category: no page", function()
      Init({ before = function()
        local original = _G.Settings.RegisterVerticalLayoutCategory
        _G.Settings.RegisterVerticalLayoutCategory = function() return original("Other AddOn") end
      end })
      AssertNoPage()
      assert.same({}, wow.settingsUI.settings)
    end)

    it("passes no function values and an explicit boolean type to RegisterAddOnSetting", function()
      local seen, types, defaults = {}, {}, {}
      Init({ before = function()
        local original = _G.Settings.RegisterAddOnSetting
        _G.Settings.RegisterAddOnSetting = function(...)
          local args = { ... }
          for i = 1, 7 do assert.not_equal("function", type(args[i])) end
          assert.equal("table", type(args[4]))
          seen[#seen + 1], types[#types + 1], defaults[#defaults + 1] = args[2], args[5], args[7]
          return original(...)
        end
      end })
      assert.same({ MASTER, AH, COMM, BUY, XS, SEARCH, SELL, MAP, STICK, STICK_AH, STICK_COMM, RINGS, FLICK },
        seen)
      assert.same({ "boolean", "boolean", "boolean", "boolean", "boolean", "boolean", "boolean", "boolean",
        "boolean", "boolean", "boolean", "boolean", "boolean" }, types)
      assert.same({ true, true, true, true, true, true, true, true, true, true, true, true, true }, defaults)
      assert.equal(1, #wow.settingsUI.addOnCategories)
    end)

    it("registers the add-on category last", function()
      local order = {}
      Init({ before = function()
        local api = _G.Settings
        for _, name in ipairs({ "RegisterVerticalLayoutCategory", "RegisterAddOnCategory", "RegisterAddOnSetting",
          "CreateCheckbox" }) do
          local original = api[name]
          api[name] = function(...)
            order[#order + 1] = name
            return original(...)
          end
        end
      end })
      assert.equal("RegisterAddOnCategory", order[#order])
      local count = 0
      for _, name in ipairs(order) do if name == "RegisterAddOnCategory" then count = count + 1 end end
      assert.equal(1, count)
    end)
  end)

  describe("Auction House buy confirmation checkbox (spec 006 AC9)", function()
    local ACTION_A = "CLICK SofaboundAHBuyConfirmA:LeftButton"
    local ACTION_B = "CLICK SofaboundAHBuyConfirmB:LeftButton"

    --- The full fake Auction House (with the Buy dialog) loads, takes focus and opens the dialog
    --  at a confirmed price.
    local function OpenBuyDialog()
      local ah = wow.MakeAuctionHouse()
      wow.loadedAddOns.Blizzard_AuctionHouseUI = true
      wow.FireEvent("ADDON_LOADED", "Blizzard_AuctionHouseUI")
      wow.SetGamepadFocus(ah, true)
      ah.BuyDialog:StartPurchase()
      ah.BuyDialog:SetState("PriceConfirmed")
      return ah, ah.BuyDialog
    end

    local function AssertBuyBound()
      assert.equal(ACTION_A, _G.GetBindingAction("PAD1", true))
      assert.equal(ACTION_B, _G.GetBindingAction("PAD2", true))
    end

    local function AssertBuyUnbound()
      assert.equal("", _G.GetBindingAction("PAD1", true))
      assert.equal("", _G.GetBindingAction("PAD2", true))
    end

    it("sits below the bumper checkboxes with no parent and stays modifiable when the master is off", function()
      local parentCalls, predicateCalls = 0, 0
      Init({ before = function()
        local original = _G.Settings.CreateCheckbox
        _G.Settings.CreateCheckbox = function(category, setting, tooltip)
          local init = original(category, setting, tooltip)
          if setting:GetVariable() == BUY then
            local setParent, addPredicate = init.SetParentInitializer, init.AddModifyPredicate
            init.SetParentInitializer = function(...) parentCalls = parentCalls + 1 return setParent(...) end
            init.AddModifyPredicate = function(...) predicateCalls = predicateCalls + 1 return addPredicate(...) end
          end
          return init
        end
      end })
      local inits = Layout()
      assert.equal(BUY_NAME, inits[5]:GetName())
      local buyInit = inits[5]
      assert.is_nil(buyInit:GetParentInitializer())
      assert.equal(0, parentCalls)
      assert.equal(0, predicateCalls)
      Setting(MASTER):SetValue(false)
      assert.is_true(buyInit:EvaluateModifyPredicates())
      assert.is_false(inits[3]:EvaluateModifyPredicates())
    end)

    it("reads true on a fresh DB, boolean, bound to the same SofaboundDB.ahBuyConfirm table", function()
      local ns = Init()
      local tbl = SofaboundDB.ahBuyConfirm
      assert.equal(ns.db.ahBuyConfirm, tbl)
      assert.is_true(Setting(BUY):GetValue())
      assert.equal("boolean", Setting(BUY):GetVariableType())
      Setting(BUY):SetValue(false)
      assert.equal(false, SofaboundDB.ahBuyConfirm.enabled)
      assert.equal(tbl, SofaboundDB.ahBuyConfirm)
      assert.is_false(ns.AHBuyConfirm.IsEnabled())
      SofaboundDB.ahBuyConfirm.enabled = true
      assert.is_true(Setting(BUY):GetValue())
    end)

    it("a saved false reads false after load; a 0.4.0 DB starts on", function()
      Init({ savedVariables = { SofaboundDB = { schemaVersion = 1, ahBuyConfirm = { enabled = false } } } })
      assert.is_false(Setting(BUY):GetValue())
      Init({ savedVariables = { SofaboundDB = { schemaVersion = 1,
        tabSwitch = { enabled = true, windows = { AuctionHouse = true, Communities = true } } } } })
      assert.is_true(Setting(BUY):GetValue())
    end)

    it("its callback calls AHBuyConfirm.SettingsChanged once and not TabSwitch's", function()
      local buyCalls, tabCalls = 0, 0
      Init({ before = function(ns)
        local buy, tab = ns.AHBuyConfirm.SettingsChanged, ns.TabSwitch.SettingsChanged
        ns.AHBuyConfirm.SettingsChanged = function() buyCalls = buyCalls + 1 return buy() end
        ns.TabSwitch.SettingsChanged = function() tabCalls = tabCalls + 1 return tab() end
      end })
      buyCalls, tabCalls = 0, 0
      Setting(BUY):SetValue(false)
      assert.equal(1, buyCalls)
      assert.equal(0, tabCalls)
      -- The bumper settings don't notify the buy confirmation module.
      Setting(MASTER):SetValue(false)
      Setting(AH):SetValue(false)
      assert.equal(1, buyCalls)
      assert.equal(2, tabCalls)
    end)

    it("off while the dialog is open and focused unbinds A/B at once; on rebinds", function()
      Init()
      OpenBuyDialog()
      AssertBuyBound()
      Setting(BUY):SetValue(false)
      AssertBuyUnbound()
      -- With the feature off, AH bumper switching is no longer paused.
      AssertBoundTo("AuctionHouse")
      Setting(BUY):SetValue(true)
      AssertBuyBound()
      assert.same({}, wow.blocked)
    end)

    it("in combat: writes the value, no override call, nothing blocked; applies after combat", function()
      Init()
      OpenBuyDialog()
      AssertBuyBound()
      wow.FireEvent("PLAYER_REGEN_DISABLED")
      wow.inCombat = true
      AssertBuyUnbound()
      local mark = #wow.overrideCalls
      Setting(BUY):SetValue(false)
      assert.equal(false, SofaboundDB.ahBuyConfirm.enabled)
      assert.equal(mark, #wow.overrideCalls)
      assert.same({}, wow.blocked)
      wow.inCombat = false
      wow.FireEvent("PLAYER_REGEN_ENABLED")
      AssertBuyUnbound()
      wow.FireEvent("PLAYER_REGEN_DISABLED")
      wow.inCombat = true
      mark = #wow.overrideCalls
      Setting(BUY):SetValue(true)
      assert.is_true(SofaboundDB.ahBuyConfirm.enabled)
      assert.equal(mark, #wow.overrideCalls)
      wow.inCombat = false
      wow.FireEvent("PLAYER_REGEN_ENABLED")
      AssertBuyBound()
      for _, call in ipairs(wow.overrideCalls) do assert.is_false(call.inCombat) end
      assert.same({}, wow.blocked)
    end)

    it("without the AHBuyConfirm module the bumper checkboxes still register", function()
      Init({ before = function(ns) ns.AHBuyConfirm = nil end })
      assert.equal(1, #wow.settingsUI.addOnCategories)
      -- incl. the X shortcuts, search shortcuts, sell placement, stick scrolling, rings, flyout and flick
      -- checkboxes and the Edit rings button
      assert.equal(15, #Layout())
      assert.is_nil(Setting(BUY))
      assert.is_not_nil(Setting(MASTER))
      assert.is_not_nil(Setting(COMM))
    end)

    --- Loads the addon with SofaboundDB.ahBuyConfirm broken by `breakIt(db)` right after the
    --  defaults merge (the merge itself always repairs it), then initializes.
    local function InitWithBrokenBuyConfirm(breakIt)
      local ns = wow.LoadAddon()
      wow.InstallGamepadUI()
      wow.InstallSettings()
      local merge = ns.Util.MergeDefaults
      ns.Util.MergeDefaults = function(saved, defaults)
        local result = merge(saved, defaults)
        if defaults == ns.DB_DEFAULTS then breakIt(result) end
        return result
      end
      assert.has_no.errors(function() wow.FireEvent("ADDON_LOADED", wow.ADDON_NAME) end)
      return ns
    end

    it("a saved ahBuyConfirm that isn't a table at registration: no page, no error, not replaced", function()
      InitWithBrokenBuyConfirm(function(db) db.ahBuyConfirm = "broken" end)
      assert.same({}, wow.settingsUI.addOnCategories)
      assert.equal("broken", SofaboundDB.ahBuyConfirm)
    end)

    it("a saved non-boolean value at registration: no page, no error", function()
      InitWithBrokenBuyConfirm(function(db) db.ahBuyConfirm.enabled = "yes" end)
      assert.same({}, wow.settingsUI.addOnCategories)
    end)

    it("its checkbox failing: no page, and no callbacks attached", function()
      local buyCalls = 0
      Init({ before = function(ns)
        local original = _G.Settings.CreateCheckbox
        _G.Settings.CreateCheckbox = function(category, setting, tooltip)
          if setting:GetVariable() == BUY then return nil end
          return original(category, setting, tooltip)
        end
        local changed = ns.AHBuyConfirm.SettingsChanged
        ns.AHBuyConfirm.SettingsChanged = function() buyCalls = buyCalls + 1 return changed() end
      end })
      assert.same({}, wow.settingsUI.addOnCategories)
      buyCalls = 0
      Setting(BUY):SetValue(false)
      assert.equal(0, buyCalls)
    end)

    it("without the Settings API the buy confirmation still follows SofaboundDB.ahBuyConfirm (005 AC11)", function()
      local ns
      assert.has_no.errors(function()
        ns = Init({ noSettings = true, savedVariables = { SofaboundDB = { ahBuyConfirm = { enabled = false } } } })
      end)
      assert.same({}, wow.settingsUI.addOnCategories)
      OpenBuyDialog()
      AssertBuyUnbound()
      ns.db.ahBuyConfirm.enabled = true
      ns.AHBuyConfirm.SettingsChanged()
      AssertBuyBound()
    end)
  end)

  describe("Auction House X shortcuts checkbox (spec 034 T4, AC9)", function()
    local function Index(variable)
      for i, init in ipairs(Layout()) do
        if init.GetSetting and init:GetSetting() and init:GetSetting():GetVariable() == variable then return i end
      end
      return nil
    end

    it("sits right after the buy confirmation, no parent, never greyed by the master or buy confirmation", function()
      local parentCalls, predicateCalls = 0, 0
      Init({ before = function()
        local original = _G.Settings.CreateCheckbox
        _G.Settings.CreateCheckbox = function(category, setting, tooltip)
          local init = original(category, setting, tooltip)
          if setting:GetVariable() == XS then
            local setParent, addPredicate = init.SetParentInitializer, init.AddModifyPredicate
            init.SetParentInitializer = function(...) parentCalls = parentCalls + 1 return setParent(...) end
            init.AddModifyPredicate = function(...) predicateCalls = predicateCalls + 1 return addPredicate(...) end
          end
          return init
        end
      end })
      assert.equal(Index(BUY) + 1, Index(XS))
      local init = Layout()[Index(XS)]
      assert.equal("checkbox", init.kind)
      assert.equal(XS_NAME, init:GetName())
      assert.equal(XS_TOOLTIP, init:GetTooltip())
      assert.is_nil(init:GetParentInitializer())
      assert.equal(0, parentCalls)
      assert.equal(0, predicateCalls)
      Setting(MASTER):SetValue(false)
      Setting(BUY):SetValue(false)
      assert.is_true(init:EvaluateModifyPredicates())
    end)

    it("reads true on a fresh DB, boolean, bound to the same SofaboundDB.ahXShortcuts table", function()
      local ns = Init()
      local tbl = SofaboundDB.ahXShortcuts
      assert.equal(ns.db.ahXShortcuts, tbl)
      assert.is_true(Setting(XS):GetValue())
      assert.equal("boolean", Setting(XS):GetVariableType())
      Setting(XS):SetValue(false)
      assert.equal(false, SofaboundDB.ahXShortcuts.enabled)
      assert.equal(tbl, SofaboundDB.ahXShortcuts)
      assert.is_false(ns.AHXShortcuts.IsEnabled())
    end)

    it("a saved false loads unticked; an older DB starts ticked and keeps its ahSellPlace", function()
      Init({ savedVariables = { SofaboundDB = { schemaVersion = 1, ahXShortcuts = { enabled = false } } } })
      assert.is_false(Setting(XS):GetValue())
      Init({ savedVariables = { SofaboundDB = { schemaVersion = 1, ahSellPlace = { enabled = false } } } })
      assert.is_true(Setting(XS):GetValue())
      assert.is_false(Setting(SELL):GetValue())
    end)

    it("its callback calls only AHXShortcuts.SettingsChanged", function()
      local counts = { xs = 0, buy = 0, tab = 0, search = 0, sell = 0 }
      Init({ before = function(ns)
        local function Wrap(module, key)
          local original = module.SettingsChanged
          module.SettingsChanged = function(...) counts[key] = counts[key] + 1 return original(...) end
        end
        Wrap(ns.AHXShortcuts, "xs")
        Wrap(ns.AHBuyConfirm, "buy")
        Wrap(ns.TabSwitch, "tab")
        Wrap(ns.AHSearchShortcuts, "search")
        Wrap(ns.AHSellPlace, "sell")
      end })
      for key in pairs(counts) do counts[key] = 0 end
      Setting(XS):SetValue(false)
      assert.same({ xs = 1, buy = 0, tab = 0, search = 0, sell = 0 }, counts)
      Setting(BUY):SetValue(false)
      Setting(MASTER):SetValue(false)
      assert.equal(1, counts.xs)
    end)

    it("off unbinds X at once; on binds it again at once", function()
      local ns = Init()
      local ah = wow.MakeAuctionHouse()
      wow.MakeCommoditiesBuyFrame(ah)
      wow.MakeSellFrames(ah)
      wow.loadedAddOns.Blizzard_AuctionHouseUI = true
      wow.FireEvent("ADDON_LOADED", "Blizzard_AuctionHouseUI")
      wow.SetGamepadFocus(ah, true)
      wow.SelectCommodity(ah, 2589, 30)
      wow.RunOnUpdate(0)
      local X = "CLICK SofaboundAHX:LeftButton"
      assert.equal(X, _G.GetBindingAction("PAD3", true))
      Setting(XS):SetValue(false)
      assert.equal("", _G.GetBindingAction("PAD3", true))
      assert.is_false(ns.AHXShortcuts.IsLive())
      Setting(XS):SetValue(true)
      assert.equal(X, _G.GetBindingAction("PAD3", true))
      assert.same({}, wow.blocked)
    end)

    it("without the AHXShortcuts module the rest of the page still registers", function()
      Init({ before = function(ns) ns.AHXShortcuts = nil end })
      assert.equal(1, #wow.settingsUI.addOnCategories)
      assert.equal(15, #Layout())
      assert.is_nil(Setting(XS))
      assert.equal(Index(BUY) + 1, Index(SEARCH))
      assert.is_not_nil(Setting(RINGS))
    end)

    it("a saved ahXShortcuts that isn't a table at registration: no page, no error, not replaced", function()
      local ns = wow.LoadAddon()
      wow.InstallGamepadUI()
      wow.InstallSettings()
      local merge = ns.Util.MergeDefaults
      ns.Util.MergeDefaults = function(saved, defaults)
        local result = merge(saved, defaults)
        if defaults == ns.DB_DEFAULTS then result.ahXShortcuts = "broken" end
        return result
      end
      assert.has_no.errors(function() wow.FireEvent("ADDON_LOADED", wow.ADDON_NAME) end)
      assert.same({}, wow.settingsUI.addOnCategories)
      assert.equal("broken", SofaboundDB.ahXShortcuts)
    end)
  end)

  describe("Search and Filter shortcuts checkbox (spec 028 T2, AC5)", function()
    local SELECT = "CLICK SofaboundAHSearch_Select:LeftButton"
    local START = "CLICK SofaboundAHSearch_Start:LeftButton"

    local function Index(variable)
      for i, init in ipairs(Layout()) do
        if init.GetSetting and init:GetSetting() and init:GetSetting():GetVariable() == variable then return i end
      end
      return nil
    end

    --- Sofabound with the page, the fake smart navigation and restriction API, and the fake AH on the
    --  Buy tab with controller focus: every shortcut condition holds.
    local function InitWithAH(before)
      local ns = Init({ before = function(loaded)
        wow.InstallRestrictedActions()
        wow.MakeSmartNavigation()
        if before then before(loaded) end
      end })
      local ah = wow.MakeAuctionHouse()
      wow.MakeSellFrames(ah)
      wow.MakeSearchBar(ah)
      wow.loadedAddOns.Blizzard_AuctionHouseUI = true
      wow.FireEvent("ADDON_LOADED", "Blizzard_AuctionHouseUI")
      wow.SetSmartNavigationActiveFrame(ah)
      wow.SetGamepadFocus(ah, true)
      return ns
    end

    local function AssertShortcutsLive(ns)
      assert.equal(SELECT, _G.GetBindingAction("PADBACK", true))
      assert.equal(START, _G.GetBindingAction("PADFORWARD", true))
      local select, start = ns.AHSearchShortcuts.GetIcons()
      assert.is_true(select:IsVisible())
      assert.is_true(start:IsVisible())
    end

    local function AssertIconsHidden(ns)
      local select, start = ns.AHSearchShortcuts.GetIcons()
      assert.is_false(select:IsShown())
      assert.is_false(start:IsShown())
    end

    it("sits right after the X shortcuts and right before the Sell slot row, no parent, never greyed",
      function()
      local parentCalls, predicateCalls = 0, 0
      Init({ before = function()
        local original = _G.Settings.CreateCheckbox
        _G.Settings.CreateCheckbox = function(category, setting, tooltip)
          local init = original(category, setting, tooltip)
          if setting:GetVariable() == SEARCH then
            local setParent, addPredicate = init.SetParentInitializer, init.AddModifyPredicate
            init.SetParentInitializer = function(...) parentCalls = parentCalls + 1 return setParent(...) end
            init.AddModifyPredicate = function(...) predicateCalls = predicateCalls + 1 return addPredicate(...) end
          end
          return init
        end
      end })
      assert.equal(Index(XS) + 1, Index(SEARCH))
      assert.equal(Index(SEARCH) + 1, Index(SELL)) -- spec 029 T2 (the stick master follows that row)
      local init = Layout()[Index(SEARCH)]
      assert.equal("checkbox", init.kind)
      assert.equal(SEARCH_NAME, init:GetName())
      assert.equal(SEARCH_TOOLTIP, init:GetTooltip())
      assert.equal(Setting(SEARCH), init:GetSetting())
      assert.is_nil(init:GetParentInitializer())
      assert.equal(0, parentCalls)
      assert.equal(0, predicateCalls)
      Setting(MASTER):SetValue(false)
      Setting(BUY):SetValue(false)
      Setting(XS):SetValue(false)
      Setting(STICK):SetValue(false)
      assert.is_true(init:EvaluateModifyPredicates())
    end)

    it("registers a boolean, default on, bound to SofaboundDB.ahSearchShortcuts key \"enabled\"", function()
      local args = nil
      Init({ before = function()
        local original = _G.Settings.RegisterAddOnSetting
        _G.Settings.RegisterAddOnSetting = function(...)
          local a = { ... }
          if a[2] == SEARCH then args = a end
          return original(...)
        end
      end })
      assert.is_table(args)
      assert.equal("enabled", args[3])
      assert.equal(SofaboundDB.ahSearchShortcuts, args[4])
      assert.equal("boolean", args[5])
      assert.equal(SEARCH_NAME, args[6])
      assert.is_true(args[7])
    end)

    it("reads true on a fresh DB, bound to the same table as ns.db's; unticking saves false there", function()
      local ns = Init()
      local tbl = SofaboundDB.ahSearchShortcuts
      assert.equal(ns.db.ahSearchShortcuts, tbl)
      assert.is_true(Setting(SEARCH):GetValue())
      assert.equal("boolean", Setting(SEARCH):GetVariableType())
      Setting(SEARCH):SetValue(false)
      assert.equal(false, SofaboundDB.ahSearchShortcuts.enabled)
      assert.equal(tbl, SofaboundDB.ahSearchShortcuts)
      assert.equal(tbl, ns.db.ahSearchShortcuts)
      assert.is_false(ns.AHSearchShortcuts.IsEnabled())
      Setting(SEARCH):SetValue(true)
      assert.equal(true, tbl.enabled)
      assert.is_true(ns.AHSearchShortcuts.IsEnabled())
    end)

    it("a saved false loads unticked; a DB from before 028 starts ticked", function()
      Init({ savedVariables = { SofaboundDB = { schemaVersion = 1, ahSearchShortcuts = { enabled = false } } } })
      assert.is_false(Setting(SEARCH):GetValue())
      Init({ savedVariables = { SofaboundDB = { schemaVersion = 1, ahBuyConfirm = { enabled = true } } } })
      assert.is_true(Setting(SEARCH):GetValue())
    end)

    it("its callback calls only AHSearchShortcuts.SettingsChanged, once per change", function()
      local counts = { search = 0, xs = 0, buy = 0, tab = 0, stick = 0 }
      Init({ before = function(ns)
        local function Wrap(module, key)
          local original = module.SettingsChanged
          module.SettingsChanged = function(...) counts[key] = counts[key] + 1 return original(...) end
        end
        Wrap(ns.AHSearchShortcuts, "search")
        Wrap(ns.AHXShortcuts, "xs")
        Wrap(ns.AHBuyConfirm, "buy")
        Wrap(ns.TabSwitch, "tab")
        Wrap(ns.StickScroll, "stick")
      end })
      for key in pairs(counts) do counts[key] = 0 end
      Setting(SEARCH):SetValue(false)
      assert.same({ search = 1, xs = 0, buy = 0, tab = 0, stick = 0 }, counts)
      Setting(SEARCH):SetValue(true)
      assert.same({ search = 2, xs = 0, buy = 0, tab = 0, stick = 0 }, counts)
      Setting(XS):SetValue(false)
      Setting(BUY):SetValue(false)
      Setting(MASTER):SetValue(false)
      Setting(STICK):SetValue(false)
      assert.equal(2, counts.search)
    end)

    it("off clears PADBACK and PADFORWARD and hides both icons at once; on brings them back", function()
      local ns = InitWithAH()
      AssertShortcutsLive(ns)
      Setting(SEARCH):SetValue(false)
      assert.equal("", _G.GetBindingAction("PADBACK", true))
      assert.equal("", _G.GetBindingAction("PADFORWARD", true))
      AssertIconsHidden(ns)
      assert.is_false(ns.AHSearchShortcuts.IsLive())
      wow.RunOnUpdate(0.25) -- the poll doesn't bring them back while off
      assert.equal("", _G.GetBindingAction("PADBACK", true))
      AssertIconsHidden(ns)
      Setting(SEARCH):SetValue(true)
      AssertShortcutsLive(ns)
      assert.same({}, wow.blocked)
    end)

    it("off in combat only hides the icons; PLAYER_REGEN_ENABLED clears the bindings", function()
      local ns = InitWithAH()
      AssertShortcutsLive(ns)
      wow.inCombat = true -- lockdown already started: the bindings stay until combat ends
      wow.FireEvent("PLAYER_REGEN_DISABLED")
      assert.equal(SELECT, _G.GetBindingAction("PADBACK", true))
      assert.has_no.errors(function() Setting(SEARCH):SetValue(false) end)
      AssertIconsHidden(ns)
      assert.equal(SELECT, _G.GetBindingAction("PADBACK", true)) -- nothing protected touched in combat
      assert.has_no.errors(function() Setting(SEARCH):SetValue(true) end)
      AssertIconsHidden(ns) -- nothing shows in combat
      Setting(SEARCH):SetValue(false)
      wow.inCombat = false
      wow.FireEvent("PLAYER_REGEN_ENABLED")
      assert.equal("", _G.GetBindingAction("PADBACK", true))
      assert.equal("", _G.GetBindingAction("PADFORWARD", true))
      AssertIconsHidden(ns)
      assert.same({}, wow.blocked)
    end)

    it("without the AHSearchShortcuts module (or its SettingsChanged) the row is left out, the rest registers",
      function()
      for _, remove in ipairs({ function(ns) ns.AHSearchShortcuts = nil end,
        function(ns) ns.AHSearchShortcuts.SettingsChanged = nil end,
        function(ns) ns.AHSearchShortcuts.SettingsChanged = 1 end }) do
        local ns = Init({ before = remove })
        assert.equal(1, #wow.settingsUI.addOnCategories)
        assert.equal(15, #Layout())
        assert.is_nil(Setting(SEARCH))
        assert.equal(Index(XS) + 1, Index(SELL)) -- spec 029 T2: the Sell slot row follows
        assert.equal(Index(MAP) + 1, Index(STICK))
        assert.is_not_nil(Setting(RINGS))
        Setting(XS):SetValue(false)
        assert.is_false(ns.AHXShortcuts.IsEnabled()) -- the other callbacks are set
      end
    end)

    it("loaded with AHSearchShortcuts.lua skipped: the row is left out, the rest registers", function()
      local ns = wow.LoadAddon({ skipFiles = { ["AHSearchShortcuts.lua"] = true } })
      assert.is_nil(ns.AHSearchShortcuts)
      wow.InstallGamepadUI()
      wow.SetInputStyle("Gamepad")
      wow.InstallSettings()
      assert.has_no.errors(function() wow.FireEvent("ADDON_LOADED", wow.ADDON_NAME) end)
      assert.equal(1, #wow.settingsUI.addOnCategories)
      assert.equal(15, #Layout())
      assert.is_nil(Setting(SEARCH))
    end)

    for label, bad in pairs({ ["a string"] = "broken", ["a boolean"] = false, ["a number"] = 1 }) do
      it("a saved ahSearchShortcuts that is " .. label .. " at registration: no page, no error, not replaced",
        function()
        local ns = wow.LoadAddon()
        wow.InstallGamepadUI()
        wow.InstallSettings()
        local merge = ns.Util.MergeDefaults
        ns.Util.MergeDefaults = function(saved, defaults)
          local result = merge(saved, defaults)
          if defaults == ns.DB_DEFAULTS then result.ahSearchShortcuts = bad end
          return result
        end
        assert.has_no.errors(function() wow.FireEvent("ADDON_LOADED", wow.ADDON_NAME) end)
        assert.same({}, wow.settingsUI.addOnCategories)
        assert.equal(bad, SofaboundDB.ahSearchShortcuts)
      end)
    end

    it("a saved non-boolean enabled at registration: no page, no error", function()
      Init({ before = function(ns)
        local merge = ns.Util.MergeDefaults
        ns.Util.MergeDefaults = function(saved, defaults)
          local result = merge(saved, defaults)
          if defaults == ns.DB_DEFAULTS then result.ahSearchShortcuts.enabled = "yes" end
          return result
        end
      end })
      assert.same({}, wow.settingsUI.addOnCategories)
      assert.equal("yes", SofaboundDB.ahSearchShortcuts.enabled)
    end)
  end)

  describe("Auction House Sell slot jump checkbox (specs 029, 034)", function()
    local function Index(variable)
      for i, init in ipairs(Layout()) do
        if init.GetSetting and init:GetSetting() and init:GetSetting():GetVariable() == variable then return i end
      end
      return nil
    end

    local function Count(method)
      local n = 0
      for _, call in ipairs(wow.ahSearchCalls) do
        if call.method == method then n = n + 1 end
      end
      return n
    end

    --- Sofabound with the page, the fake smart navigation and restriction API, and the fake AH (with the
    --  sell panels and placement pieces) on the Sell tab, controller focus in the bags. Every condition
    --  of the jump holds except the transition itself. The shared log is empty.
    local function InitOnSellInBags()
      local ns = Init({ before = function()
        wow.InstallRestrictedActions()
        wow.MakeSmartNavigation()
      end })
      local ah = wow.MakeAuctionHouse()
      wow.MakeSellFrames(ah)
      wow.MakeSellPlacement(ah)
      wow.loadedAddOns.Blizzard_AuctionHouseUI = true
      wow.FireEvent("ADDON_LOADED", "Blizzard_AuctionHouseUI")
      local bags = _G.CreateFrame("Frame", nil, _G.UIParent)
      wow.SetSmartNavigationActiveFrame(ah)
      wow.SetGamepadFocus(ah, true)
      wow.RunOnUpdate(0)
      ah.Tabs[2]:Click()
      wow.SetGamepadFocus(bags, true)
      wow.RunOnUpdate(0)
      wow.ahSearchCalls = {}
      return ns, ah, bags
    end

    --- One transition: RT from the bags back to the AH with `loc` on the cursor, then the next frame
    --  and a poll.
    local function Transition(ah, bags, loc)
      wow.SetGamepadFocus(bags, true)
      wow.RunOnUpdate(0)
      wow.SetCursorItem(loc)
      wow.SetGamepadFocus(ah, true)
      wow.RunOnUpdate(0)
      wow.RunOnUpdate(0.25)
    end

    local function Commodity() return wow.NewItemLocation(2589, 5, nil, { kind = "commodity" }) end

    it("sits right after the search shortcuts and right before the minimap button, no parent, never greyed",
      function()
      local parentCalls, predicateCalls = 0, 0
      Init({ before = function()
        local original = _G.Settings.CreateCheckbox
        _G.Settings.CreateCheckbox = function(category, setting, tooltip)
          local init = original(category, setting, tooltip)
          if setting:GetVariable() == SELL then
            local setParent, addPredicate = init.SetParentInitializer, init.AddModifyPredicate
            init.SetParentInitializer = function(...) parentCalls = parentCalls + 1 return setParent(...) end
            init.AddModifyPredicate = function(...) predicateCalls = predicateCalls + 1 return addPredicate(...) end
          end
          return init
        end
      end })
      assert.equal(Index(SEARCH) + 1, Index(SELL))
      assert.equal(Index(SELL) + 1, Index(MAP))
      local init = Layout()[Index(SELL)]
      assert.equal("checkbox", init.kind)
      assert.equal(SELL_NAME, init:GetName())
      assert.equal(SELL_TOOLTIP, init:GetTooltip())
      assert.equal(Setting(SELL), init:GetSetting())
      assert.is_nil(init:GetParentInitializer())
      assert.equal(0, parentCalls)
      assert.equal(0, predicateCalls)
      Setting(MASTER):SetValue(false)
      Setting(BUY):SetValue(false)
      Setting(XS):SetValue(false)
      Setting(SEARCH):SetValue(false)
      Setting(STICK):SetValue(false)
      assert.is_true(init:EvaluateModifyPredicates())
    end)

    it("registers a boolean, default on, bound to SofaboundDB.ahSellPlace key \"enabled\"", function()
      local args = nil
      Init({ before = function()
        local original = _G.Settings.RegisterAddOnSetting
        _G.Settings.RegisterAddOnSetting = function(...)
          local a = { ... }
          if a[2] == SELL then args = a end
          return original(...)
        end
      end })
      assert.is_table(args)
      assert.equal("enabled", args[3])
      assert.equal(SofaboundDB.ahSellPlace, args[4])
      assert.equal("boolean", args[5])
      assert.equal(SELL_NAME, args[6])
      assert.is_true(args[7])
    end)

    it("reads true on a fresh DB, bound to the same table as ns.db's; unticking saves false there", function()
      local ns = Init()
      local tbl = SofaboundDB.ahSellPlace
      assert.equal(ns.db.ahSellPlace, tbl)
      assert.is_true(Setting(SELL):GetValue())
      assert.equal("boolean", Setting(SELL):GetVariableType())
      Setting(SELL):SetValue(false)
      assert.equal(false, SofaboundDB.ahSellPlace.enabled)
      assert.equal(tbl, SofaboundDB.ahSellPlace)
      assert.equal(tbl, ns.db.ahSellPlace)
      assert.is_false(ns.AHSellPlace.IsEnabled())
      Setting(SELL):SetValue(true)
      assert.equal(true, tbl.enabled)
      assert.is_true(ns.AHSellPlace.IsEnabled())
    end)

    it("a saved false loads unticked; a DB from before 029 starts ticked", function()
      Init({ savedVariables = { SofaboundDB = { schemaVersion = 1, ahSellPlace = { enabled = false } } } })
      assert.is_false(Setting(SELL):GetValue())
      Init({ savedVariables = { SofaboundDB = { schemaVersion = 1, ahSearchShortcuts = { enabled = true } } } })
      assert.is_true(Setting(SELL):GetValue())
    end)

    it("its callback calls only AHSellPlace.SettingsChanged, once per change", function()
      local counts = { sell = 0, search = 0, xs = 0, buy = 0, tab = 0, stick = 0 }
      Init({ before = function(ns)
        local function Wrap(module, key)
          local original = module.SettingsChanged
          module.SettingsChanged = function(...) counts[key] = counts[key] + 1 return original(...) end
        end
        Wrap(ns.AHSellPlace, "sell")
        Wrap(ns.AHSearchShortcuts, "search")
        Wrap(ns.AHXShortcuts, "xs")
        Wrap(ns.AHBuyConfirm, "buy")
        Wrap(ns.TabSwitch, "tab")
        Wrap(ns.StickScroll, "stick")
      end })
      for key in pairs(counts) do counts[key] = 0 end
      Setting(SELL):SetValue(false)
      assert.same({ sell = 1, search = 0, xs = 0, buy = 0, tab = 0, stick = 0 }, counts)
      Setting(SELL):SetValue(true)
      assert.same({ sell = 2, search = 0, xs = 0, buy = 0, tab = 0, stick = 0 }, counts)
      Setting(SEARCH):SetValue(false)
      Setting(XS):SetValue(false)
      Setting(BUY):SetValue(false)
      Setting(MASTER):SetValue(false)
      Setting(STICK):SetValue(false)
      assert.equal(2, counts.sell)
    end)

    it("ticked off, a transition with an item on the cursor does nothing; ticked on, the next one jumps",
      function()
      local _, ah, bags = InitOnSellInBags()
      Setting(SELL):SetValue(false)
      local loc = Commodity()
      Transition(ah, bags, loc)
      assert.equal(0, Count("SetTargetButtonForFrame"))
      Setting(SELL):SetValue(true)
      wow.RunOnUpdate(0)
      wow.RunOnUpdate(0.25)
      assert.equal(0, Count("SetTargetButtonForFrame")) -- ticking it on isn't a transition
      Transition(ah, bags, loc)
      assert.equal(2, Count("SetTargetButtonForFrame")) -- the slot, then nil
      assert.equal(ah.ItemSellFrame.ItemDisplay, _G.SmartNavigation:GetCurrentButton())
      assert.equal(0, Count("SetPostItem"))
      assert.equal(loc, wow.cursorItem) -- the item stays on the cursor
      assert.same({}, wow.errors)
      assert.same({}, wow.blocked)
    end)

    it("ticked off in combat: no error, and no jump after combat either", function()
      local _, ah, bags = InitOnSellInBags()
      wow.inCombat = true
      wow.FireEvent("PLAYER_REGEN_DISABLED")
      assert.has_no.errors(function() Setting(SELL):SetValue(false) end)
      wow.inCombat = false
      wow.FireEvent("PLAYER_REGEN_ENABLED")
      Transition(ah, bags, Commodity())
      assert.equal(0, Count("SetTargetButtonForFrame"))
      assert.same({}, wow.blocked)
    end)

    it("without the AHSellPlace module (or its SettingsChanged) the row is left out, the rest registers",
      function()
      for _, remove in ipairs({ function(ns) ns.AHSellPlace = nil end,
        function(ns) ns.AHSellPlace.SettingsChanged = nil end,
        function(ns) ns.AHSellPlace.SettingsChanged = 1 end }) do
        local ns = Init({ before = remove })
        assert.equal(1, #wow.settingsUI.addOnCategories)
        assert.equal(15, #Layout())
        assert.is_nil(Setting(SELL))
        assert.equal(Index(SEARCH) + 1, Index(MAP))
        assert.is_not_nil(Setting(RINGS))
        Setting(SEARCH):SetValue(false)
        assert.is_false(ns.AHSearchShortcuts.IsEnabled()) -- the other callbacks are set
      end
    end)

    it("loaded with AHSellPlace.lua skipped: the row is left out, the rest registers", function()
      local ns = wow.LoadAddon({ skipFiles = { ["AHSellPlace.lua"] = true } })
      assert.is_nil(ns.AHSellPlace)
      wow.InstallGamepadUI()
      wow.SetInputStyle("Gamepad")
      wow.InstallSettings()
      assert.has_no.errors(function() wow.FireEvent("ADDON_LOADED", wow.ADDON_NAME) end)
      assert.equal(1, #wow.settingsUI.addOnCategories)
      assert.equal(15, #Layout())
      assert.is_nil(Setting(SELL))
      assert.equal(Index(SEARCH) + 1, Index(MAP))
    end)

    for label, bad in pairs({ ["a string"] = "broken", ["a boolean"] = false, ["a number"] = 1 }) do
      it("a saved ahSellPlace that is " .. label .. " at registration: no page, no error, not replaced",
        function()
        local ns = wow.LoadAddon()
        wow.InstallGamepadUI()
        wow.InstallSettings()
        local merge = ns.Util.MergeDefaults
        ns.Util.MergeDefaults = function(saved, defaults)
          local result = merge(saved, defaults)
          if defaults == ns.DB_DEFAULTS then result.ahSellPlace = bad end
          return result
        end
        assert.has_no.errors(function() wow.FireEvent("ADDON_LOADED", wow.ADDON_NAME) end)
        assert.same({}, wow.settingsUI.addOnCategories)
        assert.same({}, wow.settingsUI.settings)
        assert.equal(bad, SofaboundDB.ahSellPlace)
      end)
    end

    it("a saved non-boolean enabled at registration: no page, no error", function()
      Init({ before = function(ns)
        local merge = ns.Util.MergeDefaults
        ns.Util.MergeDefaults = function(saved, defaults)
          local result = merge(saved, defaults)
          if defaults == ns.DB_DEFAULTS then result.ahSellPlace.enabled = "yes" end
          return result
        end
      end })
      assert.same({}, wow.settingsUI.addOnCategories)
      assert.equal("yes", SofaboundDB.ahSellPlace.enabled)
    end)
  end)

  describe("right-stick scrolling group (spec 022 AC8, AC13; spec 021 AC11/AC12 before)", function()
    local function Index(variable)
      for i, init in ipairs(Layout()) do
        if init.GetSetting and init:GetSetting() and init:GetSetting():GetVariable() == variable then return i end
      end
      return nil
    end

    --- Registers a further StickScroll window before ADDON_LOADED (after Auction House and Communities).
    local function FakeWindow(ns, key, displayName)
      ns.StickScroll.RegisterWindow({ key = key, displayName = displayName, frameName = "FakeFrame" .. key,
        focusKey = key, dbKey = "stickScroll", IsEnabled = function() return true end,
        Lists = function() return { main = {} } end })
    end

    it("the master, then \"Auction House\", then \"Communities\", right after the minimap button row (AC8)",
      function()
      Init()
      assert.equal(Index(XS) + 1, Index(SEARCH)) -- spec 028 T2: the search shortcuts row sits between
      assert.equal(Index(SEARCH) + 1, Index(SELL)) -- spec 029 T2: then the Sell slot row
      assert.equal(Index(SELL) + 1, Index(MAP)) -- spec 037: then the minimap button
      assert.equal(Index(MAP) + 1, Index(STICK))
      assert.equal(Index(STICK) + 1, Index(STICK_AH))
      assert.equal(Index(STICK_AH) + 1, Index(STICK_COMM)) -- spec 022 T3
      assert.equal(Index(STICK_COMM) + 1, Index(RINGS))
      local init = Layout()[Index(STICK)]
      assert.equal(STICK_NAME, init:GetName())
      assert.equal(STICK_TOOLTIP, init:GetTooltip())
      assert.is_nil(init:GetParentInitializer())
      for variable, name in pairs({ [STICK_AH] = "Auction House", [STICK_COMM] = "Communities" }) do
        local child = Layout()[Index(variable)]
        assert.equal(name, child:GetName())
        assert.is_nil(child:GetTooltip())
        assert.equal(init, child:GetParentInitializer())
      end
    end)

    it("children follow the windows' registration order, each named by its displayName", function()
      Init({ before = function(ns) FakeWindow(ns, "Second", "Second window") end })
      local second = "SOFABOUND_STICKSCROLL_WINDOW_Second"
      assert.equal(Index(STICK_COMM) + 1, Index(second))
      assert.equal(Index(second) + 1, Index(RINGS))
      local init = Layout()[Index(second)]
      assert.equal("Second window", init:GetName())
      assert.equal(Layout()[Index(STICK)], init:GetParentInitializer())
      assert.is_true(Setting(second):GetValue()) -- no saved key: the default reads on
    end)

    it("the master is never greyed by the other switches; children follow only the stick master", function()
      Init()
      local master = Layout()[Index(STICK)]
      local child, comm = Layout()[Index(STICK_AH)], Layout()[Index(STICK_COMM)]
      Setting(MASTER):SetValue(false)
      Setting(BUY):SetValue(false)
      Setting(XS):SetValue(false)
      assert.is_true(master:EvaluateModifyPredicates())
      assert.is_true(child:EvaluateModifyPredicates())
      assert.is_true(comm:EvaluateModifyPredicates())
      Setting(STICK_AH):SetValue(false) -- a sibling child doesn't grey the other
      assert.is_true(comm:EvaluateModifyPredicates())
      Setting(STICK):SetValue(false)
      assert.is_true(master:EvaluateModifyPredicates())
      assert.is_false(child:EvaluateModifyPredicates())
      assert.is_false(comm:EvaluateModifyPredicates())
      Setting(STICK):SetValue(true)
      assert.is_true(child:EvaluateModifyPredicates())
      assert.is_true(comm:EvaluateModifyPredicates())
    end)

    it("the child predicate only reads, and reads a missing table as on", function()
      local ns = Init()
      local child = Layout()[Index(STICK_AH)]
      local before = ns.db.stickScroll
      ns.db.stickScroll = nil
      assert.is_true(child:EvaluateModifyPredicates())
      assert.is_nil(ns.db.stickScroll)
      ns.db.stickScroll = before
      assert.same({ enabled = true, windows = { AuctionHouse = true, Communities = true } }, before)
    end)

    it("all read true on a fresh DB, boolean, bound to the same stickScroll tables", function()
      local ns = Init()
      local tbl, windows = SofaboundDB.stickScroll, SofaboundDB.stickScroll.windows
      assert.equal(ns.db.stickScroll, tbl)
      for _, variable in ipairs({ STICK, STICK_AH, STICK_COMM }) do
        assert.is_true(Setting(variable):GetValue())
        assert.equal("boolean", Setting(variable):GetVariableType())
      end
      Setting(STICK):SetValue(false)
      Setting(STICK_AH):SetValue(false)
      Setting(STICK_COMM):SetValue(false)
      assert.equal(false, SofaboundDB.stickScroll.enabled)
      assert.equal(false, SofaboundDB.stickScroll.windows.AuctionHouse)
      assert.equal(false, SofaboundDB.stickScroll.windows.Communities)
      assert.equal(tbl, SofaboundDB.stickScroll)
      assert.equal(windows, SofaboundDB.stickScroll.windows)
      windows.AuctionHouse = true
      windows.Communities = true
      assert.is_true(Setting(STICK_AH):GetValue())
      assert.is_true(Setting(STICK_COMM):GetValue())
    end)

    it("saved false values read false after load", function()
      Init({ savedVariables = { SofaboundDB = { schemaVersion = 1,
        stickScroll = { enabled = false, windows = { AuctionHouse = false, Communities = false } } } } })
      assert.is_false(Setting(STICK):GetValue())
      assert.is_false(Setting(STICK_AH):GetValue())
      assert.is_false(Setting(STICK_COMM):GetValue())
    end)

    it("an upgraded 0.8.2 DB with AH scrolling off reads master on, AH child off, Communities on", function()
      Init({ savedVariables = { SofaboundDB = { schemaVersion = 1, ahStickScroll = { enabled = false } } } })
      assert.is_true(Setting(STICK):GetValue())
      assert.is_false(Setting(STICK_AH):GetValue())
      assert.is_true(Setting(STICK_COMM):GetValue())
      assert.is_nil(Setting("SOFABOUND_AHSTICKSCROLL_ENABLED"))
    end)

    it("each callback calls only StickScroll.SettingsChanged", function()
      local counts = { stick = 0, xs = 0, buy = 0, tab = 0, rings = 0 }
      Init({ before = function(ns)
        local function Wrap(mod, name, key)
          local original = mod[name]
          mod[name] = function(...) counts[key] = counts[key] + 1 return original(...) end
        end
        Wrap(ns.StickScroll, "SettingsChanged", "stick")
        Wrap(ns.AHXShortcuts, "SettingsChanged", "xs")
        Wrap(ns.AHBuyConfirm, "SettingsChanged", "buy")
        Wrap(ns.TabSwitch, "SettingsChanged", "tab")
        Wrap(ns.Rings, "SettingsChanged", "rings")
      end })
      for key in pairs(counts) do counts[key] = 0 end
      Setting(STICK):SetValue(false)
      assert.same({ stick = 1, xs = 0, buy = 0, tab = 0, rings = 0 }, counts)
      Setting(STICK_AH):SetValue(false)
      assert.same({ stick = 2, xs = 0, buy = 0, tab = 0, rings = 0 }, counts)
      Setting(STICK_COMM):SetValue(false)
      assert.same({ stick = 3, xs = 0, buy = 0, tab = 0, rings = 0 }, counts)
      Setting(XS):SetValue(false)
      Setting(MASTER):SetValue(false)
      assert.equal(3, counts.stick)
    end)

    it("without the StickScroll module the rest of the page still registers", function()
      Init({ before = function(ns) ns.StickScroll = nil end })
      assert.equal(1, #wow.settingsUI.addOnCategories)
      assert.equal(13, #Layout())
      assert.is_nil(Setting(STICK))
      assert.is_nil(Setting(STICK_AH))
      assert.is_nil(Setting(STICK_COMM))
      assert.is_not_nil(Setting(XS))
      assert.is_not_nil(Setting(RINGS))
    end)

    it("a window without a string displayName: no page, no error", function()
      assert.has_no.errors(function()
        Init({ before = function(ns) FakeWindow(ns, "Nameless", nil) end })
      end)
      assert.same({}, wow.settingsUI.addOnCategories)
    end)

    --- Loads with SofaboundDB.stickScroll broken by `breakIt(db)` right after the defaults merge.
    local function InitWithBrokenStick(breakIt)
      local ns = wow.LoadAddon()
      wow.InstallGamepadUI()
      wow.InstallSettings()
      local merge = ns.Util.MergeDefaults
      ns.Util.MergeDefaults = function(saved, defaults)
        local result = merge(saved, defaults)
        if defaults == ns.DB_DEFAULTS then breakIt(result) end
        return result
      end
      assert.has_no.errors(function() wow.FireEvent("ADDON_LOADED", wow.ADDON_NAME) end)
      return ns
    end

    it("a saved stickScroll that isn't a table at registration: no page, no error, not replaced", function()
      InitWithBrokenStick(function(db) db.stickScroll = "broken" end)
      assert.same({}, wow.settingsUI.addOnCategories)
      assert.equal("broken", SofaboundDB.stickScroll)
    end)

    it("a saved stickScroll.windows that isn't a table: no page, no error, not replaced", function()
      InitWithBrokenStick(function(db) db.stickScroll.windows = 7 end)
      assert.same({}, wow.settingsUI.addOnCategories)
      assert.equal(7, SofaboundDB.stickScroll.windows)
    end)

    it("a non-boolean saved window value: no page, no error", function()
      InitWithBrokenStick(function(db) db.stickScroll.windows.AuctionHouse = "yes" end)
      assert.same({}, wow.settingsUI.addOnCategories)
      assert.equal("yes", SofaboundDB.stickScroll.windows.AuctionHouse)
    end)
  end)

  describe("game menu and Options window are left alone (AC10)", function()
    -- Spec 011 T10 (user decision): Settings.lua's "Edit rings" button hides SettingsPanel, so that
    -- one name is allowed in Settings.lua only; every other file still may not name it.
    it("no addon file names the game menu, its button pool or the Options panel (but Edit rings)", function()
      local forbidden = { "GameMenuFrame", "MainMenuFrameMixin", "AddButton", "SettingsPanel", "C_SettingsUtil" }
      for _, file in ipairs(wow.TocFiles()) do
        local handle = assert(io.open("Sofabound/" .. file, "r"))
        local text = handle:read("*a")
        handle:close()
        for _, word in ipairs(forbidden) do
          if not (word == "SettingsPanel" and file == "Settings.lua") then
            assert.is_nil(text:find(word, 1, true), file .. " contains " .. word)
          end
        end
      end
    end)
  end)
end)

describe("Controller item rings checkbox (spec 008 AC12)", function()
  local THREE = { { kind = "item", id = 111 }, { kind = "spell", id = 222 }, { kind = "item", id = 333 } }

  local function RingInit(opts)
    opts = opts or {}
    opts.savedVariables = opts.savedVariables or {
      SofaboundCharDB = { rings = { list = { { id = "1", slices = THREE } } } },
    }
    local ns = Init(opts)
    wow.SetStick(2, 0, 0)
    return ns
  end

  local function Tap() wow.RunClickCommand("SofaboundRing1") end

  it("registers after the other checkboxes (before the flyout and flick ones): variable, texts, default, no parent",
    function()
    local parentCalls = 0
    RingInit({ before = function()
      local original = _G.Settings.CreateCheckbox
      _G.Settings.CreateCheckbox = function(category, setting, tooltip)
        local init = original(category, setting, tooltip)
        if setting:GetVariable() == RINGS then
          local setParent = init.SetParentInitializer
          init.SetParentInitializer = function(...) parentCalls = parentCalls + 1 return setParent(...) end
        end
        return init
      end
    end })
    local inits = Layout()
    local init = inits[#inits - 3]
    assert.equal(Setting(FLYOUT), inits[#inits - 2]:GetSetting()) -- spec 023 T3
    assert.equal(Setting(FLICK), inits[#inits - 1]:GetSetting()) -- spec 026 T1
    assert.equal("button", inits[#inits].kind)
    assert.equal("Controller item rings", init:GetName())
    assert.equal("Tap an SB Ring macro on an action bar to open that ring.", init:GetTooltip())
    assert.equal(Setting(RINGS), init:GetSetting())
    assert.is_nil(init:GetParentInitializer())
    assert.equal(0, parentCalls)
    assert.is_true(Setting(RINGS):GetValue())
    assert.equal("boolean", Setting(RINGS):GetVariableType())
    Setting(MASTER):SetValue(false)
    assert.is_true(init:EvaluateModifyPredicates())
  end)

  it("is bound to the same SofaboundDB.rings table", function()
    local ns = RingInit()
    local tbl = SofaboundDB.rings
    assert.equal(ns.db.rings, tbl)
    Setting(RINGS):SetValue(false)
    assert.equal(false, SofaboundDB.rings.enabled)
    assert.equal(tbl, SofaboundDB.rings)
    assert.is_false(ns.Rings.IsEnabled())
  end)

  it("its callback calls only Rings.SettingsChanged", function()
    local ringCalls, tabCalls, buyCalls = 0, 0, 0
    RingInit({ before = function(ns)
      local rings, tab, buy = ns.Rings.SettingsChanged, ns.TabSwitch.SettingsChanged, ns.AHBuyConfirm.SettingsChanged
      ns.Rings.SettingsChanged = function() ringCalls = ringCalls + 1 return rings() end
      ns.TabSwitch.SettingsChanged = function() tabCalls = tabCalls + 1 return tab() end
      ns.AHBuyConfirm.SettingsChanged = function() buyCalls = buyCalls + 1 return buy() end
    end })
    ringCalls, tabCalls, buyCalls = 0, 0, 0
    Setting(RINGS):SetValue(false)
    assert.same({ 1, 0, 0 }, { ringCalls, tabCalls, buyCalls })
    Setting(BUY):SetValue(false)
    Setting(MASTER):SetValue(false)
    assert.equal(1, ringCalls)
  end)

  it("off closes an open ring and a tap opens nothing; on again opens", function()
    local ns = RingInit()
    local ring = ns.Rings.Get("1")
    Tap()
    assert.is_true(ring:IsOpen())
    Setting(RINGS):SetValue(false)
    assert.is_false(ring:IsOpen())
    Tap()
    assert.is_false(ring:IsOpen())
    Setting(RINGS):SetValue(true)
    Tap()
    assert.is_true(ring:IsOpen())
    assert.same({}, wow.blocked)
  end)

  it("off in combat closes the ring at PLAYER_REGEN_ENABLED", function()
    local ns = RingInit()
    local ring = ns.Rings.Get("1")
    Tap()
    wow.FireEvent("PLAYER_REGEN_DISABLED")
    wow.inCombat = true
    Setting(RINGS):SetValue(false)
    assert.equal(false, SofaboundDB.rings.enabled)
    assert.is_true(ring:IsOpen())
    assert.same({}, wow.blocked)
    wow.inCombat = false
    wow.FireEvent("PLAYER_REGEN_ENABLED")
    assert.is_false(ring:IsOpen())
    Tap()
    assert.is_false(ring:IsOpen())
    assert.same({}, wow.blocked)
  end)

  it("without the Rings module the page still registers without the checkbox", function()
    Init({ before = function(ns) ns.Rings = nil end })
    assert.equal(1, #wow.settingsUI.addOnCategories)
    assert.equal(12, #Layout())
    assert.is_nil(Setting(RINGS))
    assert.is_not_nil(Setting(MASTER))
    assert.is_not_nil(Setting(BUY))
  end)

  it("a saved non-boolean rings value at registration: no page, no error", function()
    local ns = wow.LoadAddon()
    wow.InstallGamepadUI()
    wow.InstallSettings()
    local merge = ns.Util.MergeDefaults
    ns.Util.MergeDefaults = function(saved, defaults)
      local result = merge(saved, defaults)
      if defaults == ns.DB_DEFAULTS then result.rings.enabled = "yes" end
      return result
    end
    assert.has_no.errors(function() wow.FireEvent("ADDON_LOADED", wow.ADDON_NAME) end)
    assert.same({}, wow.settingsUI.addOnCategories)
  end)
end)

describe("Edit rings button (spec 011 T10, AC1)", function()
  local COMBAT = "Can't change rings in combat."

  local function EditInit(opts)
    opts = opts or {}
    opts.savedVariables = opts.savedVariables or {
      SofaboundCharDB = { rings = { list = { { id = "1", slices = {} } } } },
    }
    return Init(opts)
  end

  local function Button()
    for _, init in ipairs(Layout()) do
      if init.kind == "button" then return init end
    end
  end

  it("sits right after the flick checkbox with its texts, no search tags and a plain function click", function()
    EditInit()
    local inits = Layout()
    local button = inits[#inits]
    assert.equal("button", button.kind)
    assert.equal(Setting(FLICK), inits[#inits - 1]:GetSetting()) -- spec 026 T1
    assert.equal(Setting(FLYOUT), inits[#inits - 2]:GetSetting()) -- spec 023 T3
    assert.equal(RINGS_NAME, inits[#inits - 3]:GetName())
    assert.equal("Ring editor", button:GetName())
    assert.equal("Edit rings", button.data.buttonText)
    assert.equal("function", type(button.data.buttonClick))
    assert.is_string(button:GetTooltip())
    assert.same({}, button.searchTags)
  end)

  it("a click opens the ring editor", function()
    local ns = EditInit()
    Button().Click()
    assert.is_true(ns.RingEditor.IsShown())
    assert.same({}, wow.uiPanelCalls)
  end)

  it("hides a shown Options window first (HideUIPanel), then opens the editor", function()
    local ns = EditInit()
    local opened
    local open = ns.RingEditor.Open
    ns.RingEditor.Open = function(...)
      opened = { panelShown = _G.SettingsPanel:IsShown() }
      return open(...)
    end
    _G.SettingsPanel:Show()
    Button().Click()
    assert.is_false(_G.SettingsPanel:IsShown())
    assert.equal(1, wow.settingsPanelHides)
    assert.equal(1, #wow.uiPanelCalls)
    assert.equal(_G.SettingsPanel, wow.uiPanelCalls[1].frame)
    assert.is_true(wow.uiPanelCalls[1].hidden)
    assert.same({ panelShown = false }, opened)
    assert.is_true(ns.RingEditor.IsShown())
  end)

  -- Spec 032 AC7: one red line (AddExternalErrorMessage) with `text`, nothing in chat, nothing opened,
  -- and a shown Options window left shown.
  local function AssertRefused(ns, text)
    assert.same({ { text = text, r = 1, g = 0.125, b = 0.125, a = 1, external = true } }, wow.uiErrors)
    assert.same({}, wow.chat)
    assert.is_false(ns.RingEditor.IsShown())
    assert.is_true(_G.SettingsPanel:IsShown())
    assert.same({}, wow.uiPanelCalls)
    assert.equal(0, wow.settingsPanelHides)
  end

  it("with unapplied Options changes: asks to apply or cancel in red, hides nothing, opens nothing", function()
    local ns = EditInit()
    _G.SettingsPanel:Show()
    _G.SettingsPanel.unapplied = true
    Button().Click()
    AssertRefused(ns, "Apply or cancel your Options changes first.")
  end)

  it("unapplied changes don't matter when the Options window is hidden", function()
    local ns = EditInit()
    _G.SettingsPanel.unapplied = true
    Button().Click()
    assert.is_true(ns.RingEditor.IsShown())
  end)

  it("in combat shows the combat text red, leaves the Options window and opens nothing", function()
    local ns = EditInit()
    _G.SettingsPanel:Show()
    wow.inCombat = true
    Button().Click()
    AssertRefused(ns, COMBAT)
    assert.same({}, wow.blocked)
  end)

  it("in combat calls nothing but ShowError: no Options window, Refusal or Open calls (spec 032)", function()
    local ns = EditInit()
    _G.SettingsPanel:Show()
    wow.inCombat = true
    local touched = {}
    local function Trap(name) return function() touched[#touched + 1] = name end end
    _G.SettingsPanel.IsShown = Trap("IsShown")
    _G.SettingsPanel.HasUnappliedSettings = Trap("HasUnappliedSettings")
    ns.RingEditor.Refusal = Trap("Refusal")
    ns.RingEditor.Open = Trap("Open")
    local shown = {}
    local show = ns.RingBarActions.ShowError
    ns.RingBarActions.ShowError = function(text)
      shown[#shown + 1] = text
      return show(text)
    end
    Button().Click()
    assert.same({}, touched)
    assert.same({ COMBAT }, shown)
    assert.same({}, wow.chat)
  end)

  it("in combat without RingBarActions, the combat text falls back to chat", function()
    local ns = EditInit()
    _G.SettingsPanel:Show()
    wow.inCombat = true
    ns.RingBarActions = nil
    Button().Click()
    assert.is_true(ChatContains(COMBAT))
    assert.same({}, wow.uiErrors)
    assert.is_false(ns.RingEditor.IsShown())
    assert.is_true(_G.SettingsPanel:IsShown())
  end)

  it("with rings off, the click says why in red, leaves Options open and opens nothing (spec 032)", function()
    local ns = EditInit({ savedVariables = { SofaboundDB = { rings = { enabled = false } } } })
    _G.SettingsPanel:Show()
    Button().Click()
    AssertRefused(ns, ns.Rings.OFF_TEXT)
  end)

  it("with rings unavailable, the click says why in red, leaves Options open and opens nothing", function()
    local ns = EditInit()
    _G.SettingsPanel:Show()
    ns.Rings.IsAvailable = function() return false end
    Button().Click()
    AssertRefused(ns, ns.Rings.UNAVAILABLE_TEXT)
  end)

  it("a successful open shows nothing red and prints nothing", function()
    local ns = EditInit()
    _G.SettingsPanel:Show()
    Button().Click()
    assert.is_true(ns.RingEditor.IsShown())
    assert.same({}, wow.uiErrors)
    assert.same({}, wow.chat)
  end)

  it("without CreateSettingsButtonInitializer: no button, the page still registers", function()
    EditInit({ before = function() _G.CreateSettingsButtonInitializer = nil end })
    assert.equal(1, #wow.settingsUI.addOnCategories)
    assert.equal(15, #Layout())
    assert.is_nil(Button())
    assert.is_not_nil(Setting(RINGS))
  end)

  it("a button initializer that raises: no button, the page still registers", function()
    EditInit({ before = function() _G.CreateSettingsButtonInitializer = function() error("boom") end end })
    assert.equal(1, #wow.settingsUI.addOnCategories)
    assert.equal(15, #Layout())
  end)

  it("without the ring editor module: no button, the page still registers", function()
    EditInit({ before = function(ns) ns.RingEditor = nil end })
    assert.equal(1, #wow.settingsUI.addOnCategories)
    assert.equal(15, #Layout())
    assert.is_nil(Button())
  end)

  it("passes addSearchTags as an explicit boolean (Blizzard asserts it's not nil)", function()
    local seen = {}
    EditInit({ before = function()
      local original = _G.CreateSettingsButtonInitializer
      _G.CreateSettingsButtonInitializer = function(...)
        seen = { n = select("#", ...), ... }
        return original(...)
      end
    end })
    assert.equal(false, seen[5])
    assert.is_true(seen.n >= 5)
  end)
end)

describe("flyout by default checkbox (spec 023 T3, the dropdown's replacement)", function()
  local NAME = "Open rings as flyouts by default"
  local TOOLTIP = "Rings whose Style is Default open as flyouts: icons around the ring's action bar button. "
    .. "When this is off, they open as a large ring in the middle of the screen. Each ring's Style setting in "
    .. "the ring editor can override this."
  local ns, log

  -- Also run before each load, because loading clears the stub's lists.
  local function CheckClean()
    assert.same({}, wow.errors)
    assert.same({}, wow.blocked)
  end

  -- "A" is on Default; "B" and "C" have their own styles.
  local function Rings()
    local function Slices() return { { kind = "item", id = 111 }, { kind = "spell", id = 222 } } end
    return { { id = "A", slices = Slices() }, { id = "B", slices = Slices(), style = "ring" },
      { id = "C", slices = Slices(), style = "flyout" } }
  end

  --- Loads with the rings above and `rings` as SofaboundDB.rings. `before(ns)` runs before
  --  ADDON_LOADED.
  local function Load(rings, before)
    CheckClean()
    ns = Init({ savedVariables = { SofaboundDB = { rings = rings }, SofaboundCharDB = { rings = { list = Rings() } } },
      before = before })
    wow.SetStick(2, 0, 0)
    return ns
  end

  local function Row()
    for i, init in ipairs(Layout()) do
      if init:GetSetting() == Setting(FLYOUT) and init:GetSetting() then return init, i end
    end
  end

  --- What Blizzard's checkbox does when it's clicked to `checked`.
  local function Check(checked) Row():GetSetting():SetValue(checked) end

  --- Loads and returns what RegisterProxySetting was given for the checkbox.
  local function LoadArgs(rings)
    local seen, count = nil, 0
    Load(rings, function()
      local register = _G.Settings.RegisterProxySetting
      _G.Settings.RegisterProxySetting = function(...)
        seen, count = { n = select("#", ...), ... }, count + 1
        return register(...)
      end
    end)
    assert.equal(1, count)
    return seen
  end

  local function InUse()
    local out = {}
    for i, ring in ipairs(ns.Rings.All()) do out[i] = ring.id .. ":" .. tostring(ring.style) end
    return table.concat(out, " ")
  end

  --- Logs the closes from here on (spec 025 removed the page order). The real function still runs.
  local function Spy()
    log = {}
    local closeAll = ns.Ring.CloseAll
    ns.Ring.CloseAll = function()
      log[#log + 1] = "close"
      return closeAll()
    end
  end

  local function EnterCombat()
    wow.FireEvent("PLAYER_REGEN_DISABLED")
    wow.inCombat = true
  end

  local function LeaveCombat()
    wow.inCombat = false
    wow.FireEvent("PLAYER_REGEN_ENABLED")
  end

  --- Checks that the whole page is there with only the flyout row left out.
  local function AssertOnlyFlyoutRowMissing()
    assert.equal(1, #wow.settingsUI.addOnCategories)
    local inits = Layout()
    assert.equal(15, #inits)
    for i = 2, 14 do assert.equal("checkbox", inits[i].kind) end
    assert.equal(Setting(RINGS), inits[13]:GetSetting())
    assert.equal(Setting(FLICK), inits[14]:GetSetting()) -- spec 026 T1
    assert.equal("button", inits[15].kind)
    Setting(RINGS):SetValue(false)
    assert.is_false(ns.Rings.IsEnabled()) -- the rest of the page still has its callbacks
  end

  local function AssertNoPage()
    assert.same({}, wow.settingsUI.addOnCategories)
  end

  before_each(function() wow.Reset() end)

  after_each(CheckClean)

  -- Opening the old "Ring style" dropdown's list gave blocked-action messages in game. These stubs
  -- can't show taint, so this only checks that the page builds no dropdown. The checkbox itself is
  -- checked in game.
  it("the page builds no dropdown, even when the client has the dropdown functions", function()
    local calls = {}
    Load(nil, function()
      _G.Settings.ControlType = { Radio = 1, Checkbox = 2 }
      for _, name in ipairs({ "CreateDropdown", "CreateDropdownInitializer", "CreateControlTextContainer" }) do
        _G.Settings[name] = function(_, setting)
          calls[#calls + 1] = name
          local data = {}
          return {
            kind = "dropdown",
            GetSetting = function() return setting end,
            Add = function(_, value, label) data[#data + 1] = { value = value, label = label } end,
            GetData = function() return data end,
          }
        end
      end
    end)
    Check(true)
    Check(false)
    assert.same({}, calls)
    assert.equal(16, #Layout())
    for i, init in ipairs(Layout()) do
      assert.equal(i == 1 and "header" or i == 16 and "button" or "checkbox", init.kind)
    end
    assert.is_nil(Setting("SOFABOUND_RINGS_STYLE"))
  end)

  describe("registration (AC3)", function()
    it("between the rings and flick checkboxes, before Edit rings: label, tooltip, variable, type and default",
      function()
      Load()
      local row, index = Row()
      assert.equal("checkbox", row.kind)
      assert.equal(Setting(RINGS), Layout()[index - 1]:GetSetting())
      assert.equal(Setting(FLICK), Layout()[index + 1]:GetSetting()) -- spec 026 T1
      assert.equal("button", Layout()[index + 2].kind)
      assert.equal("Ring editor", Layout()[index + 2]:GetName())
      assert.equal(NAME, row:GetName())
      assert.equal(TOOLTIP, row:GetTooltip())
      assert.equal("SOFABOUND_RINGS_FLYOUT_DEFAULT", row:GetSetting():GetVariable())
      assert.equal("boolean", row:GetSetting():GetVariableType())
      assert.is_false(row:GetSetting():GetDefaultValue())
      assert.is_false(row:GetSetting():GetValue())
      assert.equal("ring", ns.RingData.DEFAULT_STYLE) -- what the default stands for
    end)

    it("RegisterProxySetting gets seven arguments; only the last two are functions", function()
      local args = LoadArgs()
      assert.equal(7, args.n)
      assert.equal(wow.settingsUI.addOnCategories[1], args[1])
      assert.same({ FLYOUT, "boolean", NAME, false }, { args[2], args[3], args[4], args[5] })
      assert.equal("function", type(args[6]))
      assert.equal("function", type(args[7]))
    end)

    it("CreateCheckbox gets the category, the setting and the tooltip", function()
      local seen
      Load(nil, function()
        local create = _G.Settings.CreateCheckbox
        _G.Settings.CreateCheckbox = function(...)
          if select(2, ...) == Setting(FLYOUT) then seen = { n = select("#", ...), ... } end
          return create(...)
        end
      end)
      assert.equal(3, seen.n)
      assert.equal(wow.settingsUI.addOnCategories[1], seen[1])
      assert.equal(Setting(FLYOUT), seen[2])
      assert.equal(TOOLTIP, seen[3])
    end)

    it("has no parent or predicate, and turning rings or the bumper master off doesn't grey it", function()
      local parents, predicates = 0, 0
      Load(nil, function()
        local create = _G.Settings.CreateCheckbox
        _G.Settings.CreateCheckbox = function(category, setting, ...)
          local init = create(category, setting, ...)
          if setting:GetVariable() == FLYOUT then
            local setParent, addPredicate = init.SetParentInitializer, init.AddModifyPredicate
            init.SetParentInitializer = function(...) parents = parents + 1 return setParent(...) end
            init.AddModifyPredicate = function(...) predicates = predicates + 1 return addPredicate(...) end
          end
          return init
        end
      end)
      assert.is_nil(Row():GetParentInitializer())
      assert.equal(0, parents)
      assert.equal(0, predicates)
      Setting(RINGS):SetValue(false)
      Setting(MASTER):SetValue(false)
      assert.is_true(Row():EvaluateModifyPredicates())
      Check(true)
      assert.equal("flyout", SofaboundDB.rings.style)
    end)

    it("changing it calls only Rings.StyleChanged, once, with the string already saved", function()
      local calls = {}
      Load(nil, function(loaded)
        local function Wrap(name, key)
          local module = loaded[name]
          local original = module[key]
          module[key] = function(...)
            calls[#calls + 1] = name .. "." .. key .. " " .. tostring(SofaboundDB.rings.style) .. " "
              .. select("#", ...)
            return original(...)
          end
        end
        Wrap("Rings", "StyleChanged")
        for _, name in ipairs({ "Rings", "TabSwitch", "AHBuyConfirm", "AHXShortcuts", "StickScroll" }) do
          Wrap(name, "SettingsChanged")
        end
      end)
      calls = {}
      Check(true)
      assert.same({ "Rings.StyleChanged flyout 0" }, calls)
      calls = {}
      Check(false)
      assert.same({ "Rings.StyleChanged ring 0" }, calls)
      calls = {}
      Setting(RINGS):SetValue(false)
      assert.same({ "Rings.SettingsChanged ring 0" }, calls)
    end)

    it("its callback is set once, after its row is added, and the category is registered last", function()
      local order = {}
      Load(nil, function()
        local api = _G.Settings
        for _, name in ipairs({ "RegisterAddOnSetting", "RegisterProxySetting" }) do
          local register = api[name]
          api[name] = function(...)
            local setting = register(...)
            local setCallback = setting.SetValueChangedCallback
            setting.SetValueChangedCallback = function(...)
              order[#order + 1] = "callback " .. setting:GetVariable()
              return setCallback(...)
            end
            return setting
          end
        end
        local checkbox, category = api.CreateCheckbox, api.RegisterAddOnCategory
        api.CreateCheckbox = function(cat, setting, ...)
          order[#order + 1] = "checkbox " .. setting:GetVariable()
          return checkbox(cat, setting, ...)
        end
        api.RegisterAddOnCategory = function(...)
          order[#order + 1] = "category"
          return category(...)
        end
      end)
      local checkboxes, flyoutCallbacks = 0, 0
      for i, step in ipairs(order) do
        if step:find("^checkbox ") then
          checkboxes = checkboxes + 1
          assert.equal(i, checkboxes) -- every checkbox comes before any callback
        end
        if step == "callback " .. FLYOUT then flyoutCallbacks = flyoutCallbacks + 1 end
      end
      assert.equal(14, checkboxes)
      assert.equal("checkbox " .. FLYOUT, order[13])
      assert.equal("checkbox " .. FLICK, order[14]) -- spec 026 T1
      assert.equal(1, flyoutCallbacks)
      assert.equal(29, #order) -- 14 checkboxes, 14 callbacks and the category
      assert.equal("category", order[29])
    end)
  end)

  describe("the saved value (AC1)", function()
    it("toggling saves only \"flyout\" or \"ring\", into the same table", function()
      local rings = { enabled = true, style = "ring" }
      Load(rings)
      assert.equal(rings, SofaboundDB.rings)
      for _, checked in ipairs({ true, false, true, true, false, false }) do
        Check(checked)
        assert.same({ enabled = true, style = checked and "flyout" or "ring" }, rings)
        assert.equal(rings, SofaboundDB.rings)
        assert.equal(rings, ns.db.rings)
        assert.equal(checked, Setting(FLYOUT):GetValue())
      end
    end)

    it("a saved \"flyout\" shows as checked, and loading writes nothing", function()
      local rings = { enabled = true, style = "flyout" }
      Load(rings)
      assert.is_true(Setting(FLYOUT):GetValue())
      assert.is_false(Setting(FLYOUT):GetDefaultValue())
      assert.same({ enabled = true, style = "flyout" }, rings)
      assert.equal("A:flyout B:ring C:flyout", InUse())
    end)

    it("a saved choice survives a reload", function()
      Load()
      Check(true)
      Load(SofaboundDB.rings)
      assert.is_true(Setting(FLYOUT):GetValue())
      assert.equal("A:flyout B:ring C:flyout", InUse())
    end)

    it("the getter returns true only for \"flyout\", else false, and changes nothing, also in combat", function()
      local get = LoadArgs()[6]
      local rings = SofaboundDB.rings
      Spy()
      local chat, overrides = #wow.chat, #wow.overrideCalls
      for _, combat in ipairs({ false, true }) do
        wow.inCombat = combat
        rings.style = "flyout"
        assert.is_true(get())
        for _, style in ipairs({ "ring", "Flyout", "", "wheel", 1, true, false, {} }) do
          rings.style = style
          assert.is_false(get())
          assert.equal(style, rings.style)
        end
        rings.style = nil
        assert.is_false(get())
        assert.is_nil(rings.style)
      end
      assert.same({}, log)
      assert.equal(chat, #wow.chat)
      assert.equal(overrides, #wow.overrideCalls)
    end)

    it("the setter ignores anything but true and false", function()
      local set = LoadArgs({ enabled = true, style = "flyout" })[7]
      for _, style in ipairs({ "flyout", "ring" }) do
        SofaboundDB.rings.style = style
        for _, value in ipairs({ "flyout", "ring", "true", "", 0, 1, {}, function() end }) do
          set(value)
          assert.same({ enabled = true, style = style }, SofaboundDB.rings)
        end
        set(nil)
        set()
        assert.same({ enabled = true, style = style }, SofaboundDB.rings)
      end
    end)

    it("without a usable rings table the getter returns false, and the setter writes nothing", function()
      local args = LoadArgs({ enabled = true, style = "flyout" })
      local get, set = args[6], args[7]
      local db, rings = ns.db, ns.db.rings
      local function Try()
        assert.is_false(get())
        set(true)
        set(false)
        assert.is_false(get())
      end
      for _, bad in ipairs({ "none", "flyout", 5, true, false }) do
        local value = bad
        if bad == "none" then value = nil end
        ns.db = value
        Try()
        assert.equal(value, ns.db)
        ns.db = db
        db.rings = value
        Try()
        assert.equal(value, db.rings)
        db.rings = rings
      end
      assert.same({ enabled = true, style = "flyout" }, rings)
    end)

    it("both functions use the table that's live when they're called", function()
      local args = LoadArgs({ enabled = true, style = "ring" })
      local old = ns.db.rings
      ns.db.rings = { style = "flyout" }
      assert.is_true(args[6]())
      args[7](false)
      assert.same({ style = "ring" }, ns.db.rings)
      args[7](true)
      assert.same({ style = "flyout" }, ns.db.rings)
      assert.equal("ring", old.style)
      ns.db.rings = old
    end)

    it("\"Defaults\" saves \"ring\" and applies it; when it's already \"ring\" nothing changes", function()
      Load({ enabled = true, style = "flyout" })
      Spy()
      assert.is_true(Setting(FLYOUT):SetValueToDefault())
      assert.equal("ring", SofaboundDB.rings.style)
      assert.is_false(Setting(FLYOUT):GetValue())
      assert.equal("A:ring B:ring C:flyout", InUse())
      assert.same({ "close" }, log)
      Setting(FLYOUT):SetValueToDefault()
      assert.equal("ring", SofaboundDB.rings.style)
      assert.same({ "close" }, log)
    end)

    for label, bad in pairs({ ["an unknown string"] = "wheel", ["\"default\""] = "default", ["an empty string"] = "",
      ["a number"] = 1, ["a boolean"] = true, ["false"] = false, ["a table"] = { "flyout" } }) do
      it("a saved style that is " .. label .. " is fixed first, and the whole page registers", function()
        local seen
        local rings = { enabled = false, style = bad }
        Load(rings, function()
          local register = _G.Settings.RegisterProxySetting
          _G.Settings.RegisterProxySetting = function(...)
            seen = rings.style
            return register(...)
          end
        end)
        assert.equal("ring", seen)
        assert.equal(1, #wow.settingsUI.addOnCategories)
        assert.equal(16, #Layout())
        assert.is_false(Setting(FLYOUT):GetValue())
        assert.equal(rings, SofaboundDB.rings)
        assert.same({ enabled = false, style = "ring" }, rings)
      end)
    end
  end)

  describe("only the row is left out (AC3)", function()
    -- Each of these fails a check that runs before the setting is registered.
    local CASES = {
      ["RegisterProxySetting is missing"] = function() _G.Settings.RegisterProxySetting = nil end,
      ["RegisterProxySetting isn't a function"] = function() _G.Settings.RegisterProxySetting = {} end,
      ["Rings.StyleChanged is missing"] = function(loaded) loaded.Rings.StyleChanged = nil end,
      ["Rings.StyleChanged isn't a function"] = function(loaded) loaded.Rings.StyleChanged = true end,
    }

    for label, breakIt in pairs(CASES) do
      it("when " .. label .. ": the setting isn't registered, and its saved value is kept", function()
        Load({ enabled = true, style = "flyout" }, breakIt)
        assert.is_nil(Setting(FLYOUT))
        AssertOnlyFlyoutRowMissing()
        assert.equal("flyout", SofaboundDB.rings.style)
      end)
    end

    for _, bad in ipairs({ "wheel", 1, true, false, "missing" }) do
      it("when the cleanup missed a bad or missing style: nothing is written (" .. tostring(bad) .. ")", function()
        local value = bad
        if bad == "missing" then value = nil end
        Load({ enabled = true, style = "ring" }, function(loaded)
          loaded.RingData.NormalizeAccount = function(rings) rings.style = value end
        end)
        assert.is_nil(Setting(FLYOUT))
        AssertOnlyFlyoutRowMissing()
        assert.equal(value, SofaboundDB.rings.style)
      end)
    end

    it("without the Rings module there's no flyout setting either", function()
      Load(nil, function(loaded) loaded.Rings = nil end)
      assert.equal(1, #wow.settingsUI.addOnCategories)
      assert.is_nil(Setting(RINGS))
      assert.is_nil(Setting(FLYOUT))
    end)

    it("without the ring editor the row stays, last but the flick checkbox (spec 026)", function()
      Load(nil, function(loaded) loaded.RingEditor = nil end)
      local _, index = Row()
      assert.equal(#Layout() - 1, index)
      assert.equal(Setting(FLICK), Layout()[#Layout()]:GetSetting())
    end)
  end)

  describe("a problem with the setting or its checkbox: no page, no error, no callbacks", function()
    --- Counts the calls that must not happen: Rings.StyleChanged, and any callback being set.
    --  Returns a function that checks the count, once the page has failed.
    local function Guard(loaded)
      local calls = 0
      local function Count() calls = calls + 1 end
      loaded.Rings.StyleChanged = Count
      local register = _G.Settings.RegisterAddOnSetting
      _G.Settings.RegisterAddOnSetting = function(...)
        local setting = register(...)
        setting.SetValueChangedCallback = Count
        return setting
      end
      return function()
        AssertNoPage()
        if Setting(FLYOUT) then Setting(FLYOUT):SetValue(true) end
        assert.equal(0, calls)
      end
    end

    --- Loads with RegisterProxySetting returning `result(real, last)`. `real` registers and returns
    --  the real setting, and `last` is what the previous call returned: the rings checkbox's row, since
    --  in the client CreateCheckbox replaces the setting as the stored result. The result must be
    --  refused before its checkbox is added.
    local function LoadWithSetting(result)
      local check, last
      local registered, added = 0, 0
      Load({ enabled = true, style = "ring" }, function(loaded)
        check = Guard(loaded)
        local create = _G.Settings.CreateCheckbox
        _G.Settings.CreateCheckbox = function(...)
          if registered > 0 then added = added + 1 end
          last = create(...)
          return last
        end
        local register = _G.Settings.RegisterProxySetting
        _G.Settings.RegisterProxySetting = function(...)
          registered = registered + 1
          local args = { ... }
          return result(function() return register(unpack(args, 1, 7)) end, last)
        end
      end)
      assert.equal(1, registered)
      assert.equal(0, added)
      assert.equal("ring", SofaboundDB.rings.style)
      check()
    end

    it("RegisterProxySetting raises", function()
      LoadWithSetting(function() error("boom") end)
    end)

    it("RegisterProxySetting raises after registering the setting", function()
      LoadWithSetting(function(real)
        real()
        error("boom")
      end)
    end)

    it("RegisterProxySetting returns nil or something that isn't a setting", function()
      LoadWithSetting(function() return nil end)
      LoadWithSetting(function() return "setting" end)
      LoadWithSetting(function() return {} end)
    end)

    it("RegisterProxySetting returns the previous call's result (the rings checkbox's row)", function()
      local stale
      LoadWithSetting(function(_, last)
        stale = last
        return last
      end)
      assert.equal(Setting(RINGS), stale:GetSetting())
      assert.is_nil(stale.GetVariable)
    end)

    it("the returned setting reports another variable", function()
      LoadWithSetting(function(real)
        local setting = real()
        setting.GetVariable = function() return "SOFABOUND_RINGS_STYLE" end
        return setting
      end)
    end)

    it("the returned setting has no SetValueChangedCallback", function()
      LoadWithSetting(function(real)
        local setting = real()
        setting.SetValueChangedCallback = nil
        return setting
      end)
    end)

    --- Loads with CreateCheckbox replaced by `create(original, category, setting)` for this row only.
    local function LoadWithCheckbox(create)
      local check
      local created = 0
      Load(nil, function(loaded)
        check = Guard(loaded)
        local original = _G.Settings.CreateCheckbox
        _G.Settings.CreateCheckbox = function(category, setting, tooltip)
          if setting:GetVariable() ~= FLYOUT then return original(category, setting, tooltip) end
          created = created + 1
          return create(original, category, setting)
        end
      end)
      assert.equal(1, created)
      assert.is_not_nil(Setting(FLYOUT))
      check()
    end

    it("CreateCheckbox raises", function()
      LoadWithCheckbox(function() error("boom") end)
    end)

    it("CreateCheckbox returns nil, or a table that can't report its setting", function()
      LoadWithCheckbox(function() return nil end)
      LoadWithCheckbox(function() return {} end)
    end)

    it("CreateCheckbox returns the previous call's result (the new setting) and adds it to the layout", function()
      LoadWithCheckbox(function(_, category, setting)
        category.layout:AddInitializer(setting)
        return setting
      end)
    end)

    it("CreateCheckbox returns another setting's row", function()
      LoadWithCheckbox(function(_, category)
        return category.layout.initializers[2]
      end)
    end)
  end)

  describe("changing it (AC7)", function()
    local function Open(id) wow.RunClickCommand("SofaboundRing" .. id) end

    it("out of combat: one close, then only Default rings change", function()
      Load()
      assert.equal("A:ring B:ring C:flyout", InUse())
      Open("B")
      local ring = ns.Rings.Get("B")
      assert.is_true(ring:IsOpen())
      Spy()
      Check(true)
      assert.same({ "close" }, log)
      assert.is_false(ring:IsOpen())
      assert.equal("A:flyout B:ring C:flyout", InUse())
      Check(true) -- Blizzard runs the callback again for the same value
      assert.same({ "close" }, log)
      Check(false)
      assert.same({ "close", "close" }, log)
      assert.equal("A:ring B:ring C:flyout", InUse())
    end)

    it("in combat: each change is saved, and only the last is applied, once, after combat", function()
      Load()
      Open("A")
      local ring = ns.Rings.Get("A")
      Spy()
      EnterCombat()
      for _, checked in ipairs({ true, false, true }) do
        Check(checked)
        assert.equal(checked and "flyout" or "ring", SofaboundDB.rings.style)
        assert.same({}, log)
        assert.equal("A:ring B:ring C:flyout", InUse())
        assert.equal("ring", ns.Rings.MainStyle())
        assert.is_true(ring:IsOpen())
      end
      LeaveCombat()
      assert.same({ "close" }, log)
      assert.is_false(ring:IsOpen())
      assert.equal("A:flyout B:ring C:flyout", InUse())
      assert.equal("flyout", ns.Rings.MainStyle())
      EnterCombat()
      LeaveCombat()
      assert.same({ "close" }, log)
    end)

    it("in combat: changing it back closes and changes nothing, then or after combat", function()
      Load({ enabled = true, style = "flyout" })
      Open("A")
      local ring = ns.Rings.Get("A")
      Spy()
      EnterCombat()
      Check(false)
      Check(true)
      LeaveCombat()
      assert.same({}, log)
      assert.is_true(ring:IsOpen())
      assert.equal("flyout", SofaboundDB.rings.style)
      assert.equal("A:flyout B:ring C:flyout", InUse())
    end)

    it("the ring editor's Default text follows it, and a ring's own style doesn't", function()
      Load()
      assert.is_true(ns.RingEditor.Open())
      local function Text() return ns.RingEditor.GetWidgets().style.box.text:GetText() end
      assert.equal("Default (Ring)", Text())
      Check(true)
      assert.equal("Default (Flyout)", Text())
      wow.PressKey("PADRSHOULDER") -- ring B
      assert.equal("Ring", Text())
      wow.PressKey("PADRSHOULDER") -- ring C
      assert.equal("Flyout", Text())
      Check(false)
      assert.equal("Flyout", Text())
      wow.PressKey("PADLSHOULDER")
      wow.PressKey("PADLSHOULDER")
      assert.equal("Default (Ring)", Text())
    end)
  end)
end)

describe("flick checkbox (spec 026 T1, AC1)", function()
  local function Row()
    for i, init in ipairs(Layout()) do
      if Setting(FLICK) and init:GetSetting() == Setting(FLICK) then return init, i end
    end
  end

  local function AssertNoPage() assert.same({}, wow.settingsUI.addOnCategories) end

  before_each(function() wow.Reset() end)

  after_each(function()
    assert.same({}, wow.errors)
    assert.same({}, wow.blocked)
  end)

  it("sits after the flyout row and before Edit rings: name, tooltip, variable, key, default on, no parent", function()
    local parentCalls, seen = 0, nil
    local ns = Init({ before = function()
      local register, create = _G.Settings.RegisterAddOnSetting, _G.Settings.CreateCheckbox
      _G.Settings.RegisterAddOnSetting = function(...)
        local args = { ... }
        if args[2] == FLICK then seen = args end
        return register(...)
      end
      _G.Settings.CreateCheckbox = function(category, setting, tooltip)
        local init = create(category, setting, tooltip)
        if setting:GetVariable() == FLICK then
          local setParent = init.SetParentInitializer
          init.SetParentInitializer = function(...) parentCalls = parentCalls + 1 return setParent(...) end
        end
        return init
      end
    end })
    local row, index = Row()
    assert.equal("checkbox", row.kind)
    assert.equal(Setting(FLYOUT), Layout()[index - 1]:GetSetting())
    assert.equal("button", Layout()[index + 1].kind)
    assert.equal("Ring editor", Layout()[index + 1]:GetName())
    assert.equal(FLICK_NAME, row:GetName())
    assert.equal(FLICK_TOOLTIP, row:GetTooltip())
    assert.equal("SOFABOUND_RINGS_FLICK", row:GetSetting():GetVariable())
    assert.equal("boolean", row:GetSetting():GetVariableType())
    assert.is_true(row:GetSetting():GetDefaultValue())
    assert.is_true(row:GetSetting():GetValue())
    assert.is_nil(row:GetParentInitializer())
    assert.equal(0, parentCalls)
    -- Bound to SofaboundDB itself, key ringFlick.
    assert.equal("ringFlick", seen[3])
    assert.equal(SofaboundDB, seen[4])
    assert.equal(ns.db, seen[4])
    assert.equal(FLICK_NAME, seen[6])
    assert.is_true(seen[7])
    Setting(FLICK):SetValue(false)
    assert.equal(false, SofaboundDB.ringFlick)
    assert.equal(ns.db, SofaboundDB)
    -- Turning rings off doesn't grey it.
    Setting(RINGS):SetValue(false)
    assert.is_true(row:EvaluateModifyPredicates())
  end)

  it("a missing key loads as true; a saved false stays false", function()
    Init()
    assert.is_true(SofaboundDB.ringFlick)
    assert.is_true(Setting(FLICK):GetValue())
    Init({ savedVariables = { SofaboundDB = { ringFlick = false } } })
    assert.equal(false, SofaboundDB.ringFlick)
    assert.is_false(Setting(FLICK):GetValue())
  end)

  local BADS = { ["a string"] = "yes", ["a number"] = 0, ["a table"] = {}, ["true as a string"] = "true" }
  for label, bad in pairs(BADS) do
    it("a saved non-boolean (" .. label .. ") becomes true and the whole page registers", function()
      Init({ savedVariables = { SofaboundDB = { ringFlick = bad } } })
      assert.is_true(SofaboundDB.ringFlick)
      assert.equal(1, #wow.settingsUI.addOnCategories)
      assert.equal(16, #Layout())
      assert.is_true(Setting(FLICK):GetValue())
    end)
  end

  it("without the RingFlick module (or its SettingsChanged) the row is left out and the rest registers", function()
    for _, remove in ipairs({ function(ns) ns.RingFlick = nil end,
      function(ns) ns.RingFlick.SettingsChanged = nil end, function(ns) ns.RingFlick.SettingsChanged = 1 end }) do
      local ns = Init({ before = remove })
      assert.equal(1, #wow.settingsUI.addOnCategories)
      assert.equal(15, #Layout())
      assert.is_nil(Setting(FLICK))
      assert.equal(Setting(FLYOUT), Layout()[14]:GetSetting())
      assert.equal("button", Layout()[15].kind)
      Setting(RINGS):SetValue(false)
      assert.is_false(ns.Rings.IsEnabled()) -- the other callbacks are set
    end
  end)

  it("without the Rings module the row is left out with the other ring rows", function()
    Init({ before = function(ns) ns.Rings = nil end })
    assert.equal(1, #wow.settingsUI.addOnCategories)
    assert.is_nil(Setting(FLICK))
  end)

  it("with the flyout row left out it follows the rings checkbox", function()
    Init({ before = function() _G.Settings.RegisterProxySetting = nil end })
    local _, index = Row()
    assert.equal(Setting(RINGS), Layout()[index - 1]:GetSetting())
    assert.equal("button", Layout()[index + 1].kind)
  end)

  it("changing it calls only RingFlick.SettingsChanged, once", function()
    local flickCalls, ringCalls, styleCalls = 0, 0, 0
    Init({ before = function(ns)
      local flick, rings, style = ns.RingFlick.SettingsChanged, ns.Rings.SettingsChanged, ns.Rings.StyleChanged
      ns.RingFlick.SettingsChanged = function() flickCalls = flickCalls + 1 return flick() end
      ns.Rings.SettingsChanged = function() ringCalls = ringCalls + 1 return rings() end
      ns.Rings.StyleChanged = function() styleCalls = styleCalls + 1 return style() end
    end })
    flickCalls, ringCalls, styleCalls = 0, 0, 0
    Setting(FLICK):SetValue(false)
    assert.same({ 1, 0, 0 }, { flickCalls, ringCalls, styleCalls })
    Setting(FLICK):SetValue(false) -- Blizzard calls it again with the same value (e.g. "Defaults")
    assert.same({ 2, 0, 0 }, { flickCalls, ringCalls, styleCalls })
    Setting(RINGS):SetValue(false)
    assert.equal(2, flickCalls)
  end)

  it("its callback is set after every row is added", function()
    local order = {}
    Init({ before = function()
      local api = _G.Settings
      local register, create = api.RegisterAddOnSetting, api.CreateCheckbox
      api.RegisterAddOnSetting = function(...)
        local setting = register(...)
        local setCallback = setting.SetValueChangedCallback
        setting.SetValueChangedCallback = function(...)
          order[#order + 1] = "callback " .. setting:GetVariable()
          return setCallback(...)
        end
        return setting
      end
      api.CreateCheckbox = function(cat, setting, ...)
        order[#order + 1] = "checkbox " .. setting:GetVariable()
        return create(cat, setting, ...)
      end
    end })
    local lastCheckbox, flickCallback = 0, nil
    for i, step in ipairs(order) do
      if step:find("^checkbox ") then lastCheckbox = i end
      if step == "callback " .. FLICK then
        assert.is_nil(flickCallback)
        flickCallback = i
      end
    end
    assert.is_true(flickCallback > lastCheckbox)
  end)

  it("RegisterAddOnSetting handing back another setting for this row: no page, no callbacks", function()
    local flickCalls = 0
    Init({ before = function(ns)
      local register = _G.Settings.RegisterAddOnSetting
      _G.Settings.RegisterAddOnSetting = function(...)
        local variable = select(2, ...)
        if variable == FLICK then return Setting(RINGS) end -- the client's stale result
        return register(...)
      end
      ns.RingFlick.SettingsChanged = function() flickCalls = flickCalls + 1 end
    end })
    AssertNoPage()
    Setting(RINGS):SetValue(false)
    assert.equal(0, flickCalls)
  end)

  it("RegisterAddOnSetting returning nil or CreateCheckbox returning nil for this row: no page", function()
    Init({ before = function()
      local register = _G.Settings.RegisterAddOnSetting
      _G.Settings.RegisterAddOnSetting = function(...)
        if select(2, ...) == FLICK then return nil end
        return register(...)
      end
    end })
    AssertNoPage()
    Init({ before = function()
      local create = _G.Settings.CreateCheckbox
      _G.Settings.CreateCheckbox = function(cat, setting, ...)
        if setting:GetVariable() == FLICK then return nil end
        return create(cat, setting, ...)
      end
    end })
    AssertNoPage()
  end)

  it("CreateCheckbox handing back another row, or one that can't report its setting, for this row: no page",
    function()
      for _, stale in ipairs({ "previous", "no GetSetting" }) do
        Init({ before = function()
          local create = _G.Settings.CreateCheckbox
          local last
          _G.Settings.CreateCheckbox = function(cat, setting, ...)
            if setting:GetVariable() == FLICK then
              if stale == "previous" then return last end -- the client's stale result (the row before)
              return {}
            end
            last = create(cat, setting, ...)
            return last
          end
        end })
        AssertNoPage()
      end
    end)

  it("a saved non-boolean that turns up after the cleanup: no page, no error", function()
    local ns = wow.LoadAddon()
    wow.InstallGamepadUI()
    wow.InstallSettings()
    local merge = ns.Util.MergeDefaults
    ns.Util.MergeDefaults = function(saved, defaults)
      local result = merge(saved, defaults)
      if defaults == ns.DB_DEFAULTS then result.ringFlick = "yes" end
      return result
    end
    assert.has_no.errors(function() wow.FireEvent("ADDON_LOADED", wow.ADDON_NAME) end)
    AssertNoPage()
  end)
end)

-- Refactor (settings rows as data): Lua 5.1, the WoW client and LuaJIT allow 60 upvalues per function;
-- over that, Settings.lua doesn't load at all. Simple on/off rows are data in SIMPLE_ROWS so adding one
-- doesn't grow Build. This fails while there's still room, so the next feature isn't the one that breaks.
describe("Settings.lua upvalues", function()
  local LIMIT, HEADROOM = 60, 10

  it("compiles, and every function in it stays at least " .. HEADROOM .. " under the upvalue limit", function()
    local chunk, err = loadfile("Sofabound/Settings.lua")
    assert(chunk, "Settings.lua doesn't compile (over " .. LIMIT .. " upvalues?): " .. tostring(err))
    local util = require("jit.util")
    local checked = 0
    local function Walk(fn)
      local info = util.funcinfo(fn)
      checked = checked + 1
      assert(info.upvalues <= LIMIT - HEADROOM, "the function at Settings.lua:" .. tostring(info.linedefined)
        .. " has " .. info.upvalues .. " upvalues (limit " .. LIMIT .. "): move rows into SIMPLE_ROWS or "
        .. "lookups into a helper")
      local index = -1
      local constant = util.funck(fn, index)
      while constant ~= nil do
        if type(constant) == "proto" then Walk(constant) end
        index = index - 1
        constant = util.funck(fn, index)
      end
    end
    Walk(chunk)
    assert.is_true(checked > 20) -- it really walked the nested functions
  end)
end)
