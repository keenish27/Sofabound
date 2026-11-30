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
local QTY = "SOFABOUND_AHQUANTITYPICKER_ENABLED"
local QTY_NAME = "Auction House quantity picker"
local QTY_TOOLTIP =
  "While using a controller, X on a commodity's buy panel opens a number picker to set how many to buy."
local STICK = "SOFABOUND_STICKSCROLL_ENABLED" -- spec 022: the master of the stick scrolling group
local STICK_NAME = "Right-stick scrolling"
local STICK_TOOLTIP = "While using a controller, the right stick scrolls the list under the cursor (or the main "
  .. "list) in supported windows."
local STICK_AH = "SOFABOUND_STICKSCROLL_WINDOW_AuctionHouse"
local STICK_COMM = "SOFABOUND_STICKSCROLL_WINDOW_Communities" -- spec 022 T3
local RINGS = "SOFABOUND_RINGS_ENABLED"
local RINGS_NAME = "Controller item rings"
local RINGS_TOOLTIP = "Tap an SB Ring macro on an action bar to open that ring."
local STYLE = "SOFABOUND_RINGS_STYLE" -- spec 023 T3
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
    it("registers one add-on category: a QoL header, nine checkboxes, Ring style, the Edit rings button", function()
      Init()
      assert.equal(1, #wow.settingsUI.categories)
      assert.equal(1, #wow.settingsUI.addOnCategories)
      local category = wow.settingsUI.addOnCategories[1]
      assert.equal("Sofabound", category:GetName())
      local inits = Layout()
      assert.equal(12, #inits)
      assert.equal("header", inits[1].kind)
      assert.equal("QoL", inits[1]:GetName())
      for i = 2, 10 do assert.equal("checkbox", inits[i].kind) end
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
      assert.equal(QTY_NAME, inits[6]:GetName()) -- spec 020 T6
      assert.equal(QTY_TOOLTIP, inits[6]:GetTooltip())
      assert.equal(Setting(QTY), inits[6]:GetSetting())
      assert.equal(STICK_NAME, inits[7]:GetName()) -- spec 022 T1 (spec 021 T4 before)
      assert.equal(STICK_TOOLTIP, inits[7]:GetTooltip())
      assert.equal(Setting(STICK), inits[7]:GetSetting())
      assert.equal("Auction House", inits[8]:GetName())
      assert.equal(Setting(STICK_AH), inits[8]:GetSetting())
      assert.equal("Communities", inits[9]:GetName()) -- spec 022 T3
      assert.equal(Setting(STICK_COMM), inits[9]:GetSetting())
      assert.equal(RINGS_NAME, inits[10]:GetName())
      assert.equal(RINGS_TOOLTIP, inits[10]:GetTooltip())
      assert.equal(Setting(RINGS), inits[10]:GetSetting())
      assert.equal("dropdown", inits[11].kind) -- spec 023 T3
      assert.equal(Setting(STYLE), inits[11]:GetSetting())
      assert.equal("button", inits[12].kind) -- spec 011 T10
    end)

    it("all read true on a fresh DB", function()
      Init()
      for _, variable in ipairs({ MASTER, AH, COMM, BUY, QTY, STICK, STICK_AH, STICK_COMM, RINGS }) do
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
      assert.equal(10, n)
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
      assert.equal(12, #Layout())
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
      -- Stopped at the first stale result, so the boolean check caught it, not the style's.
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

    it("passes no function values and an explicit type to RegisterAddOnSetting (string only for the style)",
      function()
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
      assert.same({ MASTER, AH, COMM, BUY, QTY, STICK, STICK_AH, STICK_COMM, RINGS, STYLE }, seen)
      assert.same({ "boolean", "boolean", "boolean", "boolean", "boolean", "boolean", "boolean", "boolean",
        "boolean", "string" }, types)
      assert.same({ true, true, true, true, true, true, true, true, true, "ring" }, defaults)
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
      -- incl. the quantity picker, stick scrolling and rings checkboxes, Ring style and the Edit
      -- rings button
      assert.equal(11, #Layout())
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

  describe("Auction House quantity picker checkbox (spec 020 AC16)", function()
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
          if setting:GetVariable() == QTY then
            local setParent, addPredicate = init.SetParentInitializer, init.AddModifyPredicate
            init.SetParentInitializer = function(...) parentCalls = parentCalls + 1 return setParent(...) end
            init.AddModifyPredicate = function(...) predicateCalls = predicateCalls + 1 return addPredicate(...) end
          end
          return init
        end
      end })
      assert.equal(Index(BUY) + 1, Index(QTY))
      local init = Layout()[Index(QTY)]
      assert.equal(QTY_NAME, init:GetName())
      assert.equal(QTY_TOOLTIP, init:GetTooltip())
      assert.is_nil(init:GetParentInitializer())
      assert.equal(0, parentCalls)
      assert.equal(0, predicateCalls)
      Setting(MASTER):SetValue(false)
      Setting(BUY):SetValue(false)
      assert.is_true(init:EvaluateModifyPredicates())
    end)

    it("reads true on a fresh DB, boolean, bound to the same SofaboundDB.ahQuantityPicker table", function()
      local ns = Init()
      local tbl = SofaboundDB.ahQuantityPicker
      assert.equal(ns.db.ahQuantityPicker, tbl)
      assert.is_true(Setting(QTY):GetValue())
      assert.equal("boolean", Setting(QTY):GetVariableType())
      Setting(QTY):SetValue(false)
      assert.equal(false, SofaboundDB.ahQuantityPicker.enabled)
      assert.equal(tbl, SofaboundDB.ahQuantityPicker)
      assert.is_false(ns.AHQuantityPicker.IsEnabled())
    end)

    it("a saved false reads false after load; a 0.8.0 DB starts on", function()
      Init({ savedVariables = { SofaboundDB = { schemaVersion = 1, ahQuantityPicker = { enabled = false } } } })
      assert.is_false(Setting(QTY):GetValue())
      Init({ savedVariables = { SofaboundDB = { schemaVersion = 1, ahBuyConfirm = { enabled = true } } } })
      assert.is_true(Setting(QTY):GetValue())
      assert.equal(1, SofaboundDB.schemaVersion)
    end)

    it("its callback calls only AHQuantityPicker.SettingsChanged", function()
      local qtyCalls, buyCalls, tabCalls = 0, 0, 0
      Init({ before = function(ns)
        local qty, buy, tab = ns.AHQuantityPicker.SettingsChanged, ns.AHBuyConfirm.SettingsChanged,
          ns.TabSwitch.SettingsChanged
        ns.AHQuantityPicker.SettingsChanged = function() qtyCalls = qtyCalls + 1 return qty() end
        ns.AHBuyConfirm.SettingsChanged = function() buyCalls = buyCalls + 1 return buy() end
        ns.TabSwitch.SettingsChanged = function() tabCalls = tabCalls + 1 return tab() end
      end })
      qtyCalls, buyCalls, tabCalls = 0, 0, 0
      Setting(QTY):SetValue(false)
      assert.same({ 1, 0, 0 }, { qtyCalls, buyCalls, tabCalls })
      Setting(BUY):SetValue(false)
      Setting(MASTER):SetValue(false)
      assert.equal(1, qtyCalls)
    end)

    it("off closes an open picker and hides the prompt at once; on brings the prompt back", function()
      local ns = Init()
      local ah = wow.MakeAuctionHouse()
      local panel = wow.MakeCommoditiesBuyFrame(ah)
      wow.loadedAddOns.Blizzard_AuctionHouseUI = true
      wow.FireEvent("ADDON_LOADED", "Blizzard_AuctionHouseUI")
      wow.SetGamepadFocus(ah, true)
      wow.SelectCommodity(ah, 2589, 30)
      wow.SetCommoditySupply(ah, 20, 30)
      wow.FireCommodityResults(ah, "received")
      wow.RunOnUpdate(0.25)
      local X = "CLICK SofaboundAHQuantity_X:LeftButton"
      assert.equal(X, _G.GetBindingAction("PAD3", true))
      wow.PressKey("PAD3")
      assert.is_true(ns.AHQuantityPicker.IsOpen())
      ns.AHQuantityPicker.StepBy(4)
      Setting(QTY):SetValue(false)
      assert.is_false(ns.AHQuantityPicker.IsOpen())
      assert.equal(1, panel.BuyDisplay.QuantityInput:GetQuantity())
      assert.equal("", _G.GetBindingAction("PAD3", true))
      assert.equal("", _G.GetBindingAction("PAD1", true))
      assert.is_false(_G.SofaboundAHQuantityPromptFooter:IsShown())
      Setting(QTY):SetValue(true)
      assert.equal(X, _G.GetBindingAction("PAD3", true))
      assert.is_true(_G.SofaboundAHQuantityPromptFooter:IsShown())
      assert.same({}, wow.blocked)
    end)

    it("without the AHQuantityPicker module the rest of the page still registers", function()
      Init({ before = function(ns) ns.AHQuantityPicker = nil end })
      assert.equal(1, #wow.settingsUI.addOnCategories)
      assert.equal(11, #Layout())
      assert.is_nil(Setting(QTY))
      assert.is_not_nil(Setting(BUY))
      assert.is_not_nil(Setting(RINGS))
    end)

    it("a saved ahQuantityPicker that isn't a table at registration: no page, no error, not replaced", function()
      local ns = wow.LoadAddon()
      wow.InstallGamepadUI()
      wow.InstallSettings()
      local merge = ns.Util.MergeDefaults
      ns.Util.MergeDefaults = function(saved, defaults)
        local result = merge(saved, defaults)
        if defaults == ns.DB_DEFAULTS then result.ahQuantityPicker = "broken" end
        return result
      end
      assert.has_no.errors(function() wow.FireEvent("ADDON_LOADED", wow.ADDON_NAME) end)
      assert.same({}, wow.settingsUI.addOnCategories)
      assert.equal("broken", SofaboundDB.ahQuantityPicker)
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

    it("the master, then \"Auction House\", then \"Communities\", right after the quantity picker (AC8)",
      function()
      Init()
      assert.equal(Index(QTY) + 1, Index(STICK))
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
      Setting(QTY):SetValue(false)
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
      local counts = { stick = 0, qty = 0, buy = 0, tab = 0, rings = 0 }
      Init({ before = function(ns)
        local function Wrap(mod, name, key)
          local original = mod[name]
          mod[name] = function(...) counts[key] = counts[key] + 1 return original(...) end
        end
        Wrap(ns.StickScroll, "SettingsChanged", "stick")
        Wrap(ns.AHQuantityPicker, "SettingsChanged", "qty")
        Wrap(ns.AHBuyConfirm, "SettingsChanged", "buy")
        Wrap(ns.TabSwitch, "SettingsChanged", "tab")
        Wrap(ns.Rings, "SettingsChanged", "rings")
      end })
      for key in pairs(counts) do counts[key] = 0 end
      Setting(STICK):SetValue(false)
      assert.same({ stick = 1, qty = 0, buy = 0, tab = 0, rings = 0 }, counts)
      Setting(STICK_AH):SetValue(false)
      assert.same({ stick = 2, qty = 0, buy = 0, tab = 0, rings = 0 }, counts)
      Setting(STICK_COMM):SetValue(false)
      assert.same({ stick = 3, qty = 0, buy = 0, tab = 0, rings = 0 }, counts)
      Setting(QTY):SetValue(false)
      Setting(MASTER):SetValue(false)
      assert.equal(3, counts.stick)
    end)

    it("without the StickScroll module the rest of the page still registers", function()
      Init({ before = function(ns) ns.StickScroll = nil end })
      assert.equal(1, #wow.settingsUI.addOnCategories)
      assert.equal(9, #Layout())
      assert.is_nil(Setting(STICK))
      assert.is_nil(Setting(STICK_AH))
      assert.is_nil(Setting(STICK_COMM))
      assert.is_not_nil(Setting(QTY))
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

  it("registers after the other checkboxes (before Ring style): variable, texts, default, no parent", function()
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
    local init = inits[#inits - 2]
    assert.equal("dropdown", inits[#inits - 1].kind) -- spec 023 T3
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
    assert.equal(9, #Layout())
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

  it("sits right after Ring style with its texts, no search tags and a plain function click", function()
    EditInit()
    local inits = Layout()
    local button = inits[#inits]
    assert.equal("button", button.kind)
    assert.equal(Setting(STYLE), inits[#inits - 1]:GetSetting()) -- spec 023 T3
    assert.equal(RINGS_NAME, inits[#inits - 2]:GetName())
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

  it("with unapplied Options changes: asks to apply or cancel, hides nothing, opens nothing", function()
    local ns = EditInit()
    _G.SettingsPanel:Show()
    _G.SettingsPanel.unapplied = true
    Button().Click()
    assert.is_true(ChatContains("Apply or cancel your Options changes first."))
    assert.is_true(_G.SettingsPanel:IsShown())
    assert.same({}, wow.uiPanelCalls)
    assert.equal(0, wow.settingsPanelHides)
    assert.is_false(ns.RingEditor.IsShown())
  end)

  it("unapplied changes don't matter when the Options window is hidden", function()
    local ns = EditInit()
    _G.SettingsPanel.unapplied = true
    Button().Click()
    assert.is_true(ns.RingEditor.IsShown())
  end)

  it("in combat prints the combat text, leaves the Options window and opens nothing", function()
    local ns = EditInit()
    _G.SettingsPanel:Show()
    wow.inCombat = true
    Button().Click()
    assert.is_true(ChatContains(COMBAT))
    assert.is_true(_G.SettingsPanel:IsShown())
    assert.same({}, wow.uiPanelCalls)
    assert.is_false(ns.RingEditor.IsShown())
    assert.same({}, wow.blocked)
  end)

  it("with rings off, the click says why and opens nothing", function()
    local ns = EditInit({ savedVariables = { SofaboundDB = { rings = { enabled = false } } } })
    Button().Click()
    assert.is_true(ChatContains(ns.Rings.OFF_TEXT))
    assert.is_false(ns.RingEditor.IsShown())
  end)

  it("without CreateSettingsButtonInitializer: no button, the page still registers", function()
    EditInit({ before = function() _G.CreateSettingsButtonInitializer = nil end })
    assert.equal(1, #wow.settingsUI.addOnCategories)
    assert.equal(11, #Layout())
    assert.is_nil(Button())
    assert.is_not_nil(Setting(RINGS))
  end)

  it("a button initializer that raises: no button, the page still registers", function()
    EditInit({ before = function() _G.CreateSettingsButtonInitializer = function() error("boom") end end })
    assert.equal(1, #wow.settingsUI.addOnCategories)
    assert.equal(11, #Layout())
  end)

  it("without the ring editor module: no button, the page still registers", function()
    EditInit({ before = function(ns) ns.RingEditor = nil end })
    assert.equal(1, #wow.settingsUI.addOnCategories)
    assert.equal(11, #Layout())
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

describe("Ring style dropdown (spec 023 T3)", function()
  local NAME = "Ring style"
  local TOOLTIP = "How rings open unless a ring has its own style. Ring: a large ring in the middle of the "
    .. "screen. Flyout: icons around the ring's action bar button."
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
      if init:GetSetting() == Setting(STYLE) and init:GetSetting() then return init, i end
    end
  end

  --- What Blizzard's dropdown does when the option labelled `label` is picked.
  local function Pick(label)
    for _, option in ipairs(Row():GetOptions()()) do
      if option.label == label then return Row():GetSetting():SetValue(option.value) end
    end
    error("no option " .. label)
  end

  local function InUse()
    local out = {}
    for i, ring in ipairs(ns.Rings.All()) do out[i] = ring.id .. ":" .. tostring(ring.style) end
    return table.concat(out, " ")
  end

  --- Logs the closes and page-order writes from here on. The real functions still run.
  local function Spy()
    log = {}
    local closeAll, setPageOrder = ns.Ring.CloseAll, ns.Ring.SetPageOrder
    ns.Ring.CloseAll = function()
      log[#log + 1] = "close"
      return closeAll()
    end
    ns.Ring.SetPageOrder = function(list)
      local ids = {}
      for i, ring in ipairs(list) do ids[i] = ring.id end
      log[#log + 1] = "order " .. table.concat(ids, ",") .. (wow.inCombat and " IN COMBAT" or "")
      return setPageOrder(list)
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

  --- Checks that the whole page is there with only the style row left out.
  local function AssertOnlyStyleRowMissing()
    assert.equal(1, #wow.settingsUI.addOnCategories)
    local inits = Layout()
    assert.equal(11, #inits)
    for i = 2, 10 do assert.equal("checkbox", inits[i].kind) end
    assert.equal(Setting(RINGS), inits[10]:GetSetting())
    assert.equal("button", inits[11].kind)
    Setting(RINGS):SetValue(false)
    assert.is_false(ns.Rings.IsEnabled()) -- the rest of the page still has its callbacks
  end

  local function AssertNoPage()
    assert.same({}, wow.settingsUI.addOnCategories)
  end

  before_each(function() wow.Reset() end)

  after_each(CheckClean)

  describe("registration (AC3)", function()
    it("between the rings checkbox and the Edit rings button: name, variable, tooltip, type and default", function()
      Load()
      local row, index = Row()
      assert.equal("dropdown", row.kind)
      assert.equal(Setting(RINGS), Layout()[index - 1]:GetSetting())
      assert.equal("button", Layout()[index + 1].kind)
      assert.equal("Ring editor", Layout()[index + 1]:GetName())
      assert.equal(NAME, row:GetName())
      assert.equal(TOOLTIP, row:GetTooltip())
      assert.equal(STYLE, row:GetSetting():GetVariable())
      assert.equal("string", row:GetSetting():GetVariableType())
      assert.equal("ring", row:GetSetting():GetDefaultValue())
      assert.equal("ring", row:GetSetting():GetValue())
    end)

    it("the options callback builds a new list each time: Ring then Flyout, as radio options", function()
      local containers = 0
      Load(nil, function()
        local create = _G.Settings.CreateControlTextContainer
        _G.Settings.CreateControlTextContainer = function()
          containers = containers + 1
          return create()
        end
      end)
      local options = Row():GetOptions()
      assert.equal("function", type(options))
      local before, first, second = containers, options(), options()
      assert.equal(before + 2, containers)
      assert.are_not.equal(first, second)
      for _, data in ipairs({ first, second }) do
        assert.equal(2, #data)
        for i, want in ipairs({ { "ring", "Ring" }, { "flyout", "Flyout" } }) do
          assert.same({ value = want[1], text = want[2], label = want[2],
            controlType = _G.Settings.ControlType.Radio }, data[i])
        end
      end
    end)

    it("the options callback changes nothing and prints nothing, also in combat", function()
      Load({ enabled = true, style = "flyout" })
      Spy()
      local options, chat, overrides = Row():GetOptions(), #wow.chat, #wow.overrideCalls
      options()
      EnterCombat()
      options()
      LeaveCombat()
      assert.same({}, log)
      assert.same({ enabled = true, style = "flyout" }, SofaboundDB.rings)
      assert.equal(chat, #wow.chat)
      assert.equal(overrides, #wow.overrideCalls)
    end)

    it("has no parent or predicate, and turning rings or the bumper master off doesn't grey it", function()
      local parents, predicates = 0, 0
      Load(nil, function()
        local create = _G.Settings.CreateDropdown
        _G.Settings.CreateDropdown = function(...)
          local init = create(...)
          local setParent, addPredicate = init.SetParentInitializer, init.AddModifyPredicate
          init.SetParentInitializer = function(...) parents = parents + 1 return setParent(...) end
          init.AddModifyPredicate = function(...) predicates = predicates + 1 return addPredicate(...) end
          return init
        end
      end)
      assert.is_nil(Row():GetParentInitializer())
      assert.equal(0, parents)
      assert.equal(0, predicates)
      Setting(RINGS):SetValue(false)
      Setting(MASTER):SetValue(false)
      assert.is_true(Row():EvaluateModifyPredicates())
    end)

    it("is bound to the SofaboundDB.rings table, which is never replaced", function()
      local rings = { enabled = true, style = "flyout" }
      Load(rings)
      assert.equal(rings, SofaboundDB.rings)
      assert.equal("flyout", Setting(STYLE):GetValue())
      Pick("Ring")
      assert.equal("ring", rings.style)
      Pick("Flyout")
      assert.equal("flyout", rings.style)
      assert.equal("string", type(rings.style))
      assert.equal(rings, SofaboundDB.rings)
      assert.equal(rings, ns.db.rings)
      assert.is_true(rings.enabled)
    end)

    it("a saved choice survives a reload", function()
      Load()
      Pick("Flyout")
      local saved = SofaboundDB.rings
      Load(saved)
      assert.equal("flyout", Setting(STYLE):GetValue())
      assert.equal("A:flyout B:ring C:flyout", InUse())
    end)

    it("CreateDropdown gets the category, the setting, the options callback and the tooltip", function()
      local seen
      Load(nil, function()
        local create = _G.Settings.CreateDropdown
        _G.Settings.CreateDropdown = function(...)
          seen = { n = select("#", ...), ... }
          return create(...)
        end
      end)
      assert.equal(4, seen.n)
      assert.equal(wow.settingsUI.addOnCategories[1], seen[1])
      assert.equal(Setting(STYLE), seen[2])
      assert.equal(Row():GetOptions(), seen[3])
      assert.equal(TOOLTIP, seen[4])
    end)

    it("changing it calls only Rings.StyleChanged, once, with the value already saved", function()
      local calls = {}
      Load(nil, function(loaded)
        local function Wrap(name, key)
          local module = loaded[name]
          local original = module[key]
          module[key] = function(...)
            calls[#calls + 1] = name .. "." .. key .. " " .. SofaboundDB.rings.style .. " " .. select("#", ...)
            return original(...)
          end
        end
        Wrap("Rings", "StyleChanged")
        for _, name in ipairs({ "Rings", "TabSwitch", "AHBuyConfirm", "AHQuantityPicker", "StickScroll" }) do
          Wrap(name, "SettingsChanged")
        end
      end)
      calls = {}
      Pick("Flyout")
      assert.same({ "Rings.StyleChanged flyout 0" }, calls)
      calls = {}
      Setting(RINGS):SetValue(false)
      assert.same({ "Rings.SettingsChanged flyout 0" }, calls)
    end)

    it("the callbacks are set after the dropdown is added, and the category is registered last", function()
      local order = {}
      Load(nil, function()
        local api = _G.Settings
        local register, dropdown, category = api.RegisterAddOnSetting, api.CreateDropdown, api.RegisterAddOnCategory
        api.RegisterAddOnSetting = function(...)
          local setting = register(...)
          local setCallback = setting.SetValueChangedCallback
          setting.SetValueChangedCallback = function(...)
            order[#order + 1] = "callback " .. setting:GetVariable()
            return setCallback(...)
          end
          return setting
        end
        api.CreateDropdown = function(...)
          order[#order + 1] = "dropdown"
          return dropdown(...)
        end
        api.RegisterAddOnCategory = function(...)
          order[#order + 1] = "category"
          return category(...)
        end
      end)
      assert.equal("dropdown", order[1])
      assert.equal("category", order[#order])
      local callbacks = 0
      for i = 2, #order - 1 do
        assert.is_truthy(order[i]:find("^callback "), order[i])
        if order[i] == "callback " .. STYLE then callbacks = callbacks + 1 end
      end
      assert.equal(1, callbacks)
    end)
  end)

  describe("saved values (AC1)", function()
    for label, bad in pairs({ ["an unknown string"] = "wheel", ["\"default\""] = "default", ["an empty string"] = "",
      ["a number"] = 1, ["a boolean"] = true, ["false"] = false, ["a table"] = { "flyout" } }) do
      it("a saved style that is " .. label .. " is fixed first, and the whole page registers", function()
        local seen
        local rings = { enabled = false, style = bad }
        Load(rings, function()
          local register = _G.Settings.RegisterAddOnSetting
          _G.Settings.RegisterAddOnSetting = function(...)
            if select(2, ...) == STYLE then seen = rings.style end
            return register(...)
          end
        end)
        assert.equal("ring", seen)
        assert.equal(1, #wow.settingsUI.addOnCategories)
        assert.equal(12, #Layout())
        assert.equal("ring", Setting(STYLE):GetValue())
        assert.equal(rings, SofaboundDB.rings)
        assert.same({ enabled = false, style = "ring" }, rings)
      end)
    end

    it("a bad or missing value the cleanup missed: no page, no error, nothing written", function()
      for _, bad in ipairs({ "wheel", 1, true, false, "missing" }) do
        local value = bad
        if bad == "missing" then value = nil end
        Load({ enabled = true, style = "ring" }, function(loaded)
          loaded.RingData.NormalizeAccount = function(rings) rings.style = value end
        end)
        AssertNoPage()
        assert.is_nil(Setting(STYLE))
        assert.equal(value, SofaboundDB.rings.style)
      end
    end)
  end)

  describe("only the row is left out (AC3)", function()
    local function Container(fields)
      return function()
        local container = { Add = function() end, GetData = function() return {} end }
        for key, value in pairs(fields) do container[key] = value end
        return container
      end
    end

    local function Boom() error("boom") end

    -- A container whose GetData returns `data`.
    local function Data(data)
      return function()
        _G.Settings.CreateControlTextContainer = Container({ GetData = function() return data end })
      end
    end

    local RING, FLYOUT = { value = "ring", label = "Ring" }, { value = "flyout", label = "Flyout" }

    -- Each of these fails a check that runs before the setting is registered.
    local CASES = {
      ["CreateDropdown is missing"] = function() _G.Settings.CreateDropdown = nil end,
      ["CreateDropdown isn't a function"] = function() _G.Settings.CreateDropdown = {} end,
      ["CreateControlTextContainer is missing"] = function() _G.Settings.CreateControlTextContainer = nil end,
      ["CreateControlTextContainer raises"] = function() _G.Settings.CreateControlTextContainer = Boom end,
      ["CreateControlTextContainer returns nil"] = function()
        _G.Settings.CreateControlTextContainer = function() return nil end
      end,
      ["the container's Add is missing"] = function()
        _G.Settings.CreateControlTextContainer = function() return { GetData = function() return {} end } end
      end,
      ["Add raises"] = function() _G.Settings.CreateControlTextContainer = Container({ Add = Boom }) end,
      ["GetData is missing"] = function()
        _G.Settings.CreateControlTextContainer = function() return { Add = function() end } end
      end,
      ["GetData raises"] = function() _G.Settings.CreateControlTextContainer = Container({ GetData = Boom }) end,
      ["GetData returns nil"] = Data(nil),
      ["GetData returns text"] = Data("xx"),
      ["GetData returns no options"] = Data({}),
      ["GetData returns one option"] = Data({ RING }),
      ["GetData returns an extra option"] = Data({ RING, FLYOUT, RING }),
      ["GetData returns the options in the wrong order"] = Data({ FLYOUT, RING }),
      ["GetData returns an option that isn't a table"] = Data({ RING, "flyout" }),
      ["GetData returns an option without a label"] = Data({ RING, { value = "flyout" } }),
      ["VarType.String is missing"] = function() _G.Settings.VarType.String = nil end,
      ["VarType.String is different"] = function() _G.Settings.VarType.String = "text" end,
      ["Rings.StyleChanged is missing"] = function(loaded) loaded.Rings.StyleChanged = nil end,
    }

    for label, breakIt in pairs(CASES) do
      it("when " .. label .. ": the setting isn't registered, and its saved value is kept", function()
        Load({ enabled = true, style = "flyout" }, breakIt)
        assert.is_nil(Setting(STYLE))
        AssertOnlyStyleRowMissing()
        assert.equal("flyout", SofaboundDB.rings.style)
      end)
    end

    it("when CreateDropdown raises: the registered setting keeps its callback", function()
      Load(nil, function() _G.Settings.CreateDropdown = Boom end)
      assert.equal("A:ring B:ring C:flyout", InUse())
      Setting(STYLE):SetValue("flyout")
      assert.equal("A:flyout B:ring C:flyout", InUse())
      AssertOnlyStyleRowMissing()
    end)

    it("without the Rings module there's no style setting either", function()
      Load(nil, function(loaded) loaded.Rings = nil end)
      assert.equal(1, #wow.settingsUI.addOnCategories)
      assert.is_nil(Setting(RINGS))
      assert.is_nil(Setting(STYLE))
    end)

    it("without the ring editor the row stays, last on the page", function()
      Load(nil, function(loaded) loaded.RingEditor = nil end)
      local _, index = Row()
      assert.equal(#Layout(), index)
    end)
  end)

  describe("failed checks on the setting or the dropdown: no page, no error, no callbacks", function()
    --- Loads with RegisterAddOnSetting returning `result(real)` for the style setting only. `real`
    --  registers and returns the real setting. The setting must be refused before the dropdown is
    --  added (and so before any callback is set).
    local function LoadWithSetting(result)
      local styleCalls, dropdowns = 0, 0
      Load(nil, function(loaded)
        local createDropdown = _G.Settings.CreateDropdown
        _G.Settings.CreateDropdown = function(...)
          dropdowns = dropdowns + 1
          return createDropdown(...)
        end
        local register, last = _G.Settings.RegisterAddOnSetting, nil
        _G.Settings.RegisterAddOnSetting = function(...)
          if select(2, ...) == STYLE then
            local args = { ... }
            return result(function() return register(unpack(args, 1, 7)) end, last)
          end
          last = register(...)
          return last
        end
        loaded.Rings.StyleChanged = function() styleCalls = styleCalls + 1 end
      end)
      AssertNoPage()
      assert.equal(0, dropdowns)
      if Setting(STYLE) then Setting(STYLE):SetValue("flyout") end
      assert.equal(0, styleCalls)
    end

    it("RegisterAddOnSetting raises", function()
      LoadWithSetting(function() error("boom") end)
    end)

    it("RegisterAddOnSetting returns nil", function()
      LoadWithSetting(function() return nil end)
    end)

    it("RegisterAddOnSetting returns the previous call's setting", function()
      LoadWithSetting(function(_, last)
        return assert(last)
      end)
    end)

    it("the returned setting has no SetValueChangedCallback", function()
      LoadWithSetting(function(real)
        local setting = real()
        setting.SetValueChangedCallback = nil
        return setting
      end)
    end)

    --- Loads with CreateDropdown replaced by `create(original, ...)`.
    local function LoadWithDropdown(create)
      local styleCalls, created = 0, 0
      Load(nil, function(loaded)
        local original = _G.Settings.CreateDropdown
        _G.Settings.CreateDropdown = function(...)
          created = created + 1
          return create(original, ...)
        end
        loaded.Rings.StyleChanged = function() styleCalls = styleCalls + 1 end
      end)
      assert.equal(1, created)
      AssertNoPage()
      Setting(STYLE):SetValue("flyout")
      assert.equal(0, styleCalls)
    end

    it("CreateDropdown returns nil", function()
      LoadWithDropdown(function() return nil end)
    end)

    it("CreateDropdown returns the previous call's result (the new setting) and adds it to the layout", function()
      LoadWithDropdown(function(_, category, setting)
        category.layout:AddInitializer(setting)
        return setting
      end)
    end)

    it("CreateDropdown returns another setting's control", function()
      LoadWithDropdown(function(_, category)
        return category.layout.initializers[2]
      end)
    end)
  end)

  describe("changing it (AC7)", function()
    local function Open(id) wow.RunClickCommand("SofaboundRing" .. id) end

    it("out of combat: one close, then only Default rings and the page order change", function()
      Load()
      Open("B")
      local ring = ns.Rings.Get("B")
      assert.is_true(ring:IsOpen())
      Spy()
      Pick("Flyout")
      assert.same({ "close", "order B" }, log)
      assert.is_false(ring:IsOpen())
      assert.equal("A:flyout B:ring C:flyout", InUse())
      Pick("Flyout") -- Blizzard runs the callback again for the same value
      assert.same({ "close", "order B" }, log)
    end)

    it("in combat: each change is saved, and only the last is applied, once, after combat", function()
      Load()
      Open("A")
      local ring = ns.Rings.Get("A")
      Spy()
      EnterCombat()
      for _, pick in ipairs({ { "Flyout", "flyout" }, { "Ring", "ring" }, { "Flyout", "flyout" } }) do
        Pick(pick[1])
        assert.equal(pick[2], SofaboundDB.rings.style)
        assert.same({}, log)
        assert.equal("A:ring B:ring C:flyout", InUse())
        assert.equal("ring", ns.Rings.MainStyle())
        assert.is_true(ring:IsOpen())
      end
      LeaveCombat()
      assert.same({ "close", "order B" }, log)
      assert.is_false(ring:IsOpen())
      assert.equal("A:flyout B:ring C:flyout", InUse())
      assert.equal("flyout", ns.Rings.MainStyle())
      EnterCombat()
      LeaveCombat()
      assert.same({ "close", "order B" }, log)
    end)

    it("in combat: changing it back closes and rewrites nothing, then or after combat", function()
      Load({ enabled = true, style = "flyout" })
      Open("A")
      local ring = ns.Rings.Get("A")
      Spy()
      EnterCombat()
      Pick("Ring")
      Pick("Flyout")
      LeaveCombat()
      assert.same({}, log)
      assert.is_true(ring:IsOpen())
      assert.equal("flyout", SofaboundDB.rings.style)
      assert.equal("A:flyout B:ring C:flyout", InUse())
    end)
  end)
end)
