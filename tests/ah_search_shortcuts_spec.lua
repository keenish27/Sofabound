local wow = require("tests.wow_stubs")

-- Spec 028 T1: Select and Start jump to the AH search box and Filter button.
describe("AHSearchShortcuts (spec 028 T1)", function()
  local ns, S, ah, bar
  local SELECT = "CLICK SofaboundAHSearch_Select:LeftButton"
  local START = "CLICK SofaboundAHSearch_Start:LeftButton"

  local function Action(key) return _G.GetBindingAction(key, true) end
  local function Poll() wow.RunOnUpdate(0.25) end

  --- The owner frame whose override binds `key` to `button`, or nil.
  local function OwnerOf(key, button)
    for owner, keys in pairs(wow.overrideBindings) do
      if keys[key] and keys[key].button == button then return owner end
    end
    return nil
  end

  local function Icons() return S.GetIcons() end

  --- Sofabound initialized in gamepad style, with the fake smart navigation and restriction API.
  local function Init(opts)
    ns = wow.LoadAddon(opts)
    wow.InstallGamepadUI()
    wow.InstallRestrictedActions()
    wow.MakeSmartNavigation()
    wow.SetInputStyle("Gamepad")
    wow.FireEvent("ADDON_LOADED", wow.ADDON_NAME)
    S = ns.AHSearchShortcuts
  end

  --- The fake AH (Buy tab, search bar shown) with the popup reads; `prepare(ah, bar)` runs before
  --  Blizzard_AuctionHouseUI's ADDON_LOADED.
  local function MakeAH(prepare)
    ah = wow.MakeAuctionHouse()
    wow.MakeSellFrames(ah)
    bar = wow.MakeSearchBar(ah)
    if prepare then prepare(ah, bar) end
  end

  local function LoadAH(prepare)
    MakeAH(prepare)
    wow.loadedAddOns.Blizzard_AuctionHouseUI = true
    wow.FireEvent("ADDON_LOADED", "Blizzard_AuctionHouseUI")
  end

  local function Focus() wow.SetGamepadFocus(ah, true) end

  --- Every condition holds; the AH is smart navigation's active frame with no cursor button.
  local function Ready(opts)
    Init(opts)
    LoadAH()
    wow.SetSmartNavigationActiveFrame(ah)
    Focus()
  end

  local function AssertLive()
    assert.equal(SELECT, Action("PADBACK"))
    assert.equal(START, Action("PADFORWARD"))
    local owner = S.GetOwner()
    assert.equal(owner, OwnerOf("PADBACK", "SofaboundAHSearch_Select"))
    assert.equal(owner, OwnerOf("PADFORWARD", "SofaboundAHSearch_Start"))
    assert.is_true(S.IsLive())
    local select, start = Icons()
    assert.is_true(select:IsVisible())
    assert.is_true(start:IsVisible())
  end

  local function AssertIdle()
    assert.not_equal(SELECT, Action("PADBACK"))
    assert.not_equal(START, Action("PADFORWARD"))
    assert.is_false(S.IsLive())
    local select, start = Icons()
    if select then
      assert.is_false(select:IsShown())
      assert.is_false(start:IsShown())
    end
  end

  it("loads right after StickScrollWindows.lua and before AHSellPlace.lua (spec 029)", function()
    local pos = {}
    for i, f in ipairs(wow.TocFiles()) do pos[f] = i end
    assert.equal(pos["StickScrollWindows.lua"] + 1, pos["AHSearchShortcuts.lua"])
    assert.equal(pos["AHSearchShortcuts.lua"] + 1, pos["AHSellPlace.lua"])
  end)

  describe("defaults and IsEnabled", function()
    it("merges { enabled = true }, keeps a saved false, and reads a missing table as on", function()
      ns = wow.LoadAndInit()
      assert.same({ enabled = true }, ns.db.ahSearchShortcuts)
      assert.is_true(ns.AHSearchShortcuts.IsEnabled())
      ns = wow.LoadAndInit({ savedVariables = { SofaboundDB = { ahSearchShortcuts = { enabled = false } } } })
      assert.is_false(ns.db.ahSearchShortcuts.enabled)
      assert.is_false(ns.AHSearchShortcuts.IsEnabled())
      ns.db.ahSearchShortcuts = nil
      assert.is_true(ns.AHSearchShortcuts.IsEnabled())
      ns = wow.LoadAddon()
      assert.is_true(ns.AHSearchShortcuts.IsEnabled())
    end)
  end)

  describe("setup", function()
    it("sets up on ADDON_LOADED: two named insecure 1x1 press buttons on AnyDown, two hidden icons", function()
      Init()
      assert.is_nil(S.GetStatus())
      LoadAH(function(a) a:Hide() end)
      assert.equal("done", S.GetStatus())
      for _, name in ipairs({ "SofaboundAHSearch_Select", "SofaboundAHSearch_Start" }) do
        local button = _G[name]
        assert.is_table(button, name)
        assert.equal("Button", button.frameType)
        assert.same({ 1, 1 }, { button:GetSize() })
        assert.equal(0, button:GetAlpha())
        assert.is_false(button:IsMouseEnabled())
        assert.same({ "AnyDown" }, button.registeredClicks)
        assert.is_false(button:IsProtected())
      end
      local select, start = Icons()
      assert.equal(_G.SofaboundAHSearch_SelectIcon, select)
      assert.equal(_G.SofaboundAHSearch_StartIcon, start)
      assert.is_false(select:IsShown())
      assert.is_false(start:IsShown())
      -- Login with the AH closed binds nothing.
      AssertIdle()
      assert.same({}, wow.blocked)
      assert.same({}, wow.errors)
    end)

    it("sets up at init when the AH addon was already loaded", function()
      ns = wow.LoadAddon()
      wow.InstallGamepadUI()
      wow.InstallRestrictedActions()
      wow.MakeSmartNavigation()
      wow.SetInputStyle("Gamepad")
      MakeAH()
      wow.loadedAddOns.Blizzard_AuctionHouseUI = true
      wow.FireEvent("ADDON_LOADED", wow.ADDON_NAME)
      S = ns.AHSearchShortcuts
      assert.equal("done", S.GetStatus())
      Focus()
      AssertLive()
    end)

    it("asked for in combat, it waits for PLAYER_REGEN_ENABLED", function()
      Init()
      wow.inCombat = true
      LoadAH()
      assert.is_nil(S.GetStatus())
      assert.is_nil(_G.SofaboundAHSearch_Select)
      wow.inCombat = false
      wow.FireEvent("PLAYER_REGEN_ENABLED")
      assert.equal("done", S.GetStatus())
      Focus()
      AssertLive()
      assert.same({}, wow.blocked)
    end)

    local missing = {
      ["the search bar"] = function(a) a.SearchBar = nil end,
      ["the search box"] = function(_, b) b.SearchBox = nil end,
      ["the search box's SetFocus"] = function(_, b) b.SearchBox.SetFocus = false end,
      ["the Filter button"] = function(_, b) b.FilterButton = nil end,
      ["the Buy dialog"] = function(a) a.BuyDialog = nil end,
    }
    for what, prepare in pairs(missing) do
      it("is skipped quietly without " .. what, function()
        Init()
        LoadAH(prepare)
        assert.equal("skipped", S.GetStatus())
        assert.is_nil(_G.SofaboundAHSearch_Select)
        assert.is_nil(_G.SofaboundAHSearch_Start)
        assert.is_nil(_G.SofaboundAHSearch_SelectIcon)
        assert.is_nil(bar.scripts.OnShow)
        assert.is_nil(bar.scripts.OnHide)
        assert.is_nil(S.GetOwner())
        Focus()
        assert.not_equal(SELECT, Action("PADBACK"))
        assert.same({}, wow.errors)
        assert.has_no.errors(function() S.SettingsChanged() end)
      end)
    end

    it("is skipped quietly without the AH frame", function()
      Init()
      wow.loadedAddOns.Blizzard_AuctionHouseUI = true
      wow.FireEvent("ADDON_LOADED", "Blizzard_AuctionHouseUI")
      assert.equal("skipped", S.GetStatus())
      assert.is_nil(_G.SofaboundAHSearch_Select)
      assert.same({}, wow.errors)
    end)
  end)

  describe("AC1: when it's live", function()
    it("binds PADBACK and PADFORWARD on its own owner with every condition met", function()
      Ready()
      AssertLive()
      local owner = S.GetOwner()
      for _, other in ipairs({ "PAD1", "PAD2", "PAD3", "PADLSHOULDER", "PADRSHOULDER" }) do
        assert.is_nil(wow.overrideBindings[owner][other], other)
      end
      local tabs = OwnerOf("PADLSHOULDER", "SofaboundTabIndicators_AuctionHouseLeft")
      assert.is_not_nil(tabs)
      assert.not_equal(owner, tabs)
      assert.same({}, wow.blocked)
    end)

    -- Each condition: { break it, restore it }. Restoring goes through its event or the poll.
    local cases = {
      { "the setting off",
        function() ns.db.ahSearchShortcuts.enabled = false; Poll() end,
        function() ns.db.ahSearchShortcuts.enabled = true; S.SettingsChanged() end },
      { "mouse style",
        function() wow.SetInputStyle("Mkb"); Poll() end,
        function() wow.SetInputStyle("Gamepad"); wow.FireEvent("GAME_PAD_ACTIVE_CHANGED", true) end },
      { "no AH focus",
        function() wow.SetGamepadFocus(ah, false) end,
        function() Focus() end },
      { "the search bar hidden (Sell tab)",
        function() ah.Tabs[2]:Click() end,
        function() ah.Tabs[1]:Click() end },
      { "the search bar hidden (helper)",
        function() wow.SetSearchBarShown(ah, false) end,
        function() wow.SetSearchBarShown(ah, true) end },
      { "the AH closed",
        function() ah:Hide() end,
        function() ah:Show() end },
      { "combat",
        function() wow.FireEvent("PLAYER_REGEN_DISABLED"); wow.inCombat = true end,
        function() wow.inCombat = false; wow.FireEvent("PLAYER_REGEN_ENABLED") end },
      { "the Buy dialog shown",
        function() ah.BuyDialog:Show() end,
        function() ah.BuyDialog:Hide() end },
      { "an AH popup shown",
        function() wow.SetStaticPopupShown("BUYOUT_AUCTION", true); Poll() end,
        function() wow.SetStaticPopupShown("BUYOUT_AUCTION", false); Poll() end },
      { "the unique-item popup shown",
        function() wow.SetStaticPopupShown("PURCHASE_AUCTION_UNIQUE", true); Poll() end,
        function() wow.SetStaticPopupShown("PURCHASE_AUCTION_UNIQUE", false); Poll() end },
      { "the multisell frame shown",
        function() _G.AuctionHouseMultisellProgressFrame:Show(); Poll() end,
        function() _G.AuctionHouseMultisellProgressFrame:Hide(); Poll() end },
      { "a failing popup read",
        function()
          local original = _G.StaticPopup_Visible
          _G.StaticPopup_Visible = function() error("read failed") end
          Poll()
          _G.StaticPopup_Visible = original
        end,
        function() Poll() end },
      { "the popup reader missing",
        function() _G.StaticPopup_Visible = nil; Poll() end,
        function() _G.StaticPopup_Visible = function() return nil end; Poll() end },
      { "the ring editor holding the keys",
        function() ns.RingEditor.HoldsKeys = function() return true end; Poll() end,
        function() ns.RingEditor.HoldsKeys = function() return false end; Poll() end },
      { "a raising ring editor read",
        function() ns.RingEditor.HoldsKeys = function() error("x") end; Poll() end,
        function() ns.RingEditor.HoldsKeys = function() return false end; Poll() end },
      { "the Settings window holding the keys",
        function() ns.SettingsWindow.HoldsKeys = function() return true end; Poll() end,
        function() ns.SettingsWindow.HoldsKeys = function() return false end; Poll() end },
      { "a raising Settings window read",
        function() ns.SettingsWindow.HoldsKeys = function() error("x") end; Poll() end,
        function() ns.SettingsWindow = nil; Poll() end }, -- a missing module counts as closed
      { "the What's New window holding the keys",
        function() ns.WhatsNew.HoldsKeys = function() return true end; Poll() end,
        function() ns.WhatsNew.HoldsKeys = function() return false end; Poll() end },
    }
    for _, case in ipairs(cases) do
      it("clears both bindings and icons with " .. case[1] .. ", and they come back", function()
        Ready()
        AssertLive()
        case[2]()
        AssertIdle()
        case[3]()
        AssertLive()
        assert.same({}, wow.blocked)
        assert.same({}, wow.errors)
      end)
    end

    it("the poll takes PADBACK back when another owner took it; other owners are untouched", function()
      Ready()
      local other = _G.CreateFrame("Frame")
      _G.SetOverrideBindingClick(other, true, "PADBACK", "SomeoneElse", "LeftButton")
      _G.SetOverrideBindingClick(other, true, "PAD4", "SomeoneElse", "LeftButton")
      assert.not_equal(SELECT, Action("PADBACK"))
      Poll()
      AssertLive()
      assert.equal("SomeoneElse", wow.overrideBindings[other].PAD4.button)
      ah.Tabs[2]:Click()
      AssertIdle()
      assert.equal("SomeoneElse", wow.overrideBindings[other].PAD4.button)
      assert.is_not_nil(OwnerOf("PADLSHOULDER", "SofaboundTabIndicators_AuctionHouseLeft"))
    end)

    it("the poll doesn't re-set the keys while they're still ours", function()
      Ready()
      local mark = #wow.overrideCalls
      Poll()
      Poll()
      assert.equal(mark, #wow.overrideCalls)
    end)

    it("the poll runs while the search bar is visible with the setting on, and stops otherwise", function()
      Init()
      LoadAH()
      -- The poll frame is created right before the Select button (SetUp's order).
      local pollFrame
      for i, frame in ipairs(wow.frames) do
        if frame == _G.SofaboundAHSearch_Select then pollFrame = wow.frames[i - 1] end
      end
      local function Polling() return pollFrame.scripts.OnUpdate ~= nil end
      assert.is_true(Polling()) -- without AH focus: not live, but polling
      ah.Tabs[2]:Click()
      assert.is_false(Polling())
      ah.Tabs[1]:Click()
      assert.is_true(Polling())
      ns.db.ahSearchShortcuts.enabled = false
      S.SettingsChanged()
      assert.is_false(Polling())
      ns.db.ahSearchShortcuts.enabled = true
      S.SettingsChanged()
      assert.is_true(Polling())
      wow.FireEvent("PLAYER_REGEN_DISABLED")
      assert.is_false(Polling())
    end)
  end)

  describe("AC2: Select", function()
    it("moves the cursor to the search box, clears the target, then focuses the box, in that order", function()
      Ready()
      wow.ahSearchCalls = {}
      assert.is_true(wow.PressKey("PADBACK"))
      local calls = wow.ahSearchCalls
      assert.equal(3, #calls)
      assert.same({ "SetTargetButtonForFrame", ah, bar.SearchBox },
        { calls[1].method, calls[1].frame, calls[1].button })
      assert.same({ "SetTargetButtonForFrame", ah }, { calls[2].method, calls[2].frame })
      assert.is_nil(calls[2].button)
      assert.same({ "SetFocus", bar.SearchBox }, { calls[3].method, calls[3].frame })
      assert.is_nil(calls[1].refused)
      assert.is_true(bar.SearchBox:HasFocus())
      assert.equal(bar.SearchBox, _G.SmartNavigation:GetCurrentButton())
      assert.is_nil(wow.GetSmartNavigationPanel(ah).targetButton)
      assert.same({}, wow.blocked)
    end)

    it("does nothing with the cursor already on the search box", function()
      Ready()
      wow.SetSmartNavigationButton(bar.SearchBox)
      wow.ahSearchCalls = {}
      assert.is_true(wow.PressKey("PADBACK"))
      assert.same({}, wow.ahSearchCalls)
      assert.is_false(bar.SearchBox:HasFocus())
    end)

    it("does nothing when not live, e.g. a binding left over from lockdown", function()
      Ready()
      wow.inCombat = true
      wow.FireEvent("PLAYER_REGEN_DISABLED")
      assert.equal(SELECT, Action("PADBACK"))
      wow.ahSearchCalls = {}
      wow.PressKey("PADBACK")
      wow.PressKey("PADFORWARD")
      assert.same({}, wow.ahSearchCalls)
      assert.same({}, wow.blocked)
      assert.is_false(bar.SearchBox:HasFocus())
    end)

    it("does nothing under the Combat restriction", function()
      Ready()
      wow.SetAddOnRestriction(0, true)
      wow.ahSearchCalls = {}
      wow.PressKey("PADBACK")
      wow.PressKey("PADFORWARD")
      assert.same({}, wow.ahSearchCalls)
      assert.same({}, wow.blocked)
    end)

    it("a press while something blocks (the Buy dialog) does nothing", function()
      Ready()
      ah.BuyDialog:Show() -- unbinds; the button's OnClick is driven directly
      wow.ahSearchCalls = {}
      _G.SofaboundAHSearch_Select.scripts.OnClick(_G.SofaboundAHSearch_Select, "LeftButton", true)
      assert.same({}, wow.ahSearchCalls)
    end)
  end)

  describe("AC3: Start", function()
    it("moves the cursor to the Filter button and clears the target, and nothing else", function()
      Ready()
      wow.ahSearchCalls = {}
      assert.is_true(wow.PressKey("PADFORWARD"))
      local calls = wow.ahSearchCalls
      assert.equal(2, #calls)
      assert.same({ "SetTargetButtonForFrame", ah, bar.FilterButton },
        { calls[1].method, calls[1].frame, calls[1].button })
      assert.same({ "SetTargetButtonForFrame", ah }, { calls[2].method, calls[2].frame })
      assert.is_nil(calls[2].button)
      assert.equal(bar.FilterButton, _G.SmartNavigation:GetCurrentButton())
      assert.is_false(bar.SearchBox:HasFocus())
      assert.same({}, wow.blocked)
    end)

    it("never opens the menu or clicks any search bar frame, through both presses", function()
      Ready()
      wow.ahSearchCalls = {}
      wow.PressKey("PADBACK")
      wow.SetSmartNavigationButton(nil)
      wow.PressKey("PADFORWARD")
      for _, call in ipairs(wow.ahSearchCalls) do
        assert.is_true(call.method == "SetTargetButtonForFrame" or call.method == "SetFocus", call.method)
        if call.method == "SetFocus" then assert.equal(bar.SearchBox, call.frame) end
      end
    end)

    it("does neither call with the cursor already on the Filter button", function()
      Ready()
      wow.SetSmartNavigationButton(bar.FilterButton)
      wow.ahSearchCalls = {}
      wow.PressKey("PADFORWARD")
      assert.same({}, wow.ahSearchCalls)
    end)

    it("both presses raise nothing without SmartNavigation", function()
      Ready()
      _G.SmartNavigation = nil
      assert.has_no.errors(function()
        wow.PressKey("PADBACK")
        wow.PressKey("PADFORWARD")
      end)
      assert.same({}, wow.errors)
      assert.is_true(bar.SearchBox:HasFocus())
    end)

    it("both presses raise nothing without StickScroll (the cursor counts as on neither)", function()
      Ready()
      ns.StickScroll = nil
      wow.ahSearchCalls = {}
      assert.has_no.errors(function()
        wow.PressKey("PADBACK")
        wow.PressKey("PADFORWARD")
      end)
      assert.equal(5, #wow.ahSearchCalls)
      Poll()
      local select, start = Icons()
      assert.is_true(select:IsShown())
      assert.is_true(start:IsShown())
    end)
  end)

  describe("AC4: icons", function()
    it("are children of the search bar, mouse-disabled, 28x28, anchored beside the box and Filter", function()
      Ready()
      local select, start = Icons()
      assert.equal(bar, select.parent)
      assert.equal(bar, start.parent)
      assert.is_false(select:IsMouseEnabled())
      assert.is_false(start:IsMouseEnabled())
      assert.same({ 28, 28 }, { select:GetSize() })
      assert.same({ 28, 28 }, { start:GetSize() })
      assert.same({ "LEFT", bar.SearchBox, "RIGHT", 4, 0 }, { select:GetPoint(1) })
      assert.is_nil(select:GetPoint(2))
      assert.same({ "RIGHT", bar.FilterButton, "LEFT", -2, 0 }, { start:GetPoint(1) })
      assert.is_nil(start:GetPoint(2))
      assert.equal("PADBACK", select.bindingKey)
      assert.equal("PADFORWARD", start.bindingKey)
      assert.is_true(select.lookEnabled)
      assert.is_true(start.lookEnabled)
      assert.is_false(select:IsProtected())
    end)

    it("each hides while the cursor is on its control; the bindings stay", function()
      Ready()
      local select, start = Icons()
      wow.SetSmartNavigationButton(bar.SearchBox)
      Poll()
      assert.is_false(select:IsShown())
      assert.is_true(start:IsShown())
      assert.equal(SELECT, Action("PADBACK"))
      wow.SetSmartNavigationButton(bar.FilterButton)
      Poll()
      assert.is_true(select:IsShown())
      assert.is_false(start:IsShown())
      assert.equal(START, Action("PADFORWARD"))
      wow.SetSmartNavigationButton(nil)
      Poll()
      assert.is_true(select:IsShown())
      assert.is_true(start:IsShown())
    end)

    it("after Select the Select icon hides at the next poll", function()
      Ready()
      wow.PressKey("PADBACK")
      Poll()
      local select, start = Icons()
      assert.is_false(select:IsShown())
      assert.is_true(start:IsShown())
    end)
  end)

  describe("AC5 (module part): SettingsChanged", function()
    it("off clears the bindings and hides the icons at once; on brings them back at once", function()
      Ready()
      ns.db.ahSearchShortcuts.enabled = false
      S.SettingsChanged()
      AssertIdle()
      ns.db.ahSearchShortcuts.enabled = true
      S.SettingsChanged()
      AssertLive()
    end)

    it("raises nothing before setup", function()
      Init()
      assert.has_no.errors(function() S.SettingsChanged() end)
      ns = wow.LoadAddon()
      assert.has_no.errors(function() ns.AHSearchShortcuts.SettingsChanged() end)
    end)

    it("in combat, off only hides the icons; PLAYER_REGEN_ENABLED catches up", function()
      Ready()
      wow.inCombat = true
      wow.FireEvent("PLAYER_REGEN_DISABLED")
      local mark = #wow.overrideCalls
      ns.db.ahSearchShortcuts.enabled = false
      S.SettingsChanged()
      assert.equal(mark, #wow.overrideCalls)
      local select, start = Icons()
      assert.is_false(select:IsShown())
      assert.is_false(start:IsShown())
      wow.inCombat = false
      wow.FireEvent("PLAYER_REGEN_ENABLED")
      AssertIdle()
      assert.same({}, wow.blocked)
    end)
  end)

  describe("AC6: combat", function()
    it("PLAYER_REGEN_DISABLED clears and hides; nothing binds or moves the cursor in combat", function()
      Ready()
      wow.FireEvent("PLAYER_REGEN_DISABLED")
      wow.inCombat = true
      AssertIdle()
      local mark = #wow.overrideCalls
      Focus()
      wow.FireEvent("GAME_PAD_ACTIVE_CHANGED", true)
      ah.BuyDialog:Show()
      ah.BuyDialog:Hide()
      ah.Tabs[2]:Click()
      ah.Tabs[1]:Click()
      S.SettingsChanged()
      Poll()
      wow.PressKey("PADBACK")
      wow.PressKey("PADFORWARD")
      assert.equal(mark, #wow.overrideCalls)
      assert.same({}, wow.smartNavigationTargetCalls)
      assert.same({}, wow.blocked)
      wow.inCombat = false
      wow.FireEvent("PLAYER_REGEN_ENABLED")
      AssertLive()
    end)

    it("with lockdown already on, hides the icons and leaves the bindings; presses do nothing", function()
      Ready()
      wow.inCombat = true
      local mark = #wow.overrideCalls
      wow.FireEvent("PLAYER_REGEN_DISABLED")
      assert.equal(mark, #wow.overrideCalls)
      assert.equal(SELECT, Action("PADBACK"))
      assert.equal(START, Action("PADFORWARD"))
      local select, start = Icons()
      assert.is_false(select:IsShown())
      assert.is_false(start:IsShown())
      Poll()
      wow.PressKey("PADBACK")
      wow.PressKey("PADFORWARD")
      assert.same({}, wow.smartNavigationTargetCalls)
      assert.is_false(bar.SearchBox:HasFocus())
      assert.equal(mark, #wow.overrideCalls)
      assert.same({}, wow.blocked)
      wow.inCombat = false
      wow.FireEvent("PLAYER_REGEN_ENABLED")
      AssertLive()
    end)

    it("PLAYER_REGEN_ENABLED leaves it off when a condition no longer holds", function()
      Ready()
      wow.FireEvent("PLAYER_REGEN_DISABLED")
      wow.inCombat = true
      ah.Tabs[2]:Click()
      wow.inCombat = false
      wow.FireEvent("PLAYER_REGEN_ENABLED")
      AssertIdle()
    end)
  end)
end)

describe("wow stubs: the AH search bar and SetTargetButtonForFrame (spec 028)", function()
  before_each(function() wow.LoadAndInit() end)

  it("the search bar is hidden at creation outside the buy modes and follows the display mode", function()
    local ah = wow.MakeAuctionHouse()
    ah:SetDisplayMode("Auctions")
    local bar = wow.MakeSearchBar(ah)
    assert.is_false(bar:IsShown())
    ah:SetDisplayMode("Buy")
    assert.is_true(bar:IsShown())
    for _, mode in ipairs({ "CommoditiesBuy", "ItemBuy", "WoWTokenBuy" }) do
      ah:SetDisplayMode(mode)
      assert.is_true(bar:IsShown(), mode)
    end
    ah:SetDisplayMode("ItemSell")
    assert.is_false(bar:IsShown())
    assert.equal("EditBox", bar.SearchBox.frameType)
    assert.same({ 618, 40 }, { bar:GetSize() })
    assert.same({ 241, 22 }, { bar.SearchBox:GetSize() })
    assert.same({ 93, 18 }, { bar.FilterButton:GetSize() })
    assert.same({ "RIGHT", bar.SearchButton, "LEFT", -10, 0 }, { bar.FilterButton:GetPoint(1) })
    assert.is_table(bar.FilterButton.ClearFiltersButton)
    assert.has_no.errors(function() bar.SearchBox:SetText("x") end)
  end)

  it("records menu, mouse and click calls in order", function()
    local ah = wow.MakeAuctionHouse()
    local bar = wow.MakeSearchBar(ah)
    bar.FilterButton:OpenMenu()
    bar.FilterButton:MouseDown()
    bar.SearchButton:Click()
    bar.SearchBox:SetFocus()
    local methods = {}
    for i, call in ipairs(wow.ahSearchCalls) do methods[i] = call.method end
    assert.same({ "OpenMenu", "MouseDown", "Click", "SetFocus" }, methods)
    assert.is_true(bar.SearchBox:HasFocus())
  end)

  it("SetTargetButtonForFrame: no panel no change, a nil target selects nothing, refused in combat", function()
    local nav = wow.MakeSmartNavigation()
    local frame, button = _G.CreateFrame("Frame"), _G.CreateFrame("Button")
    nav:SetTargetButtonForFrame(frame, button)
    assert.is_nil(wow.GetSmartNavigationPanel(frame))
    assert.is_nil(nav:GetCurrentButton())
    wow.SetSmartNavigationPanel(frame, true)
    nav:SetTargetButtonForFrame(frame, button)
    assert.equal(button, wow.GetSmartNavigationPanel(frame).targetButton)
    assert.is_nil(nav:GetCurrentButton()) -- not the active panel
    wow.SetSmartNavigationActiveFrame(frame)
    nav:SetTargetButtonForFrame(frame, button)
    assert.equal(button, nav:GetCurrentButton())
    nav:SetTargetButtonForFrame(frame, nil)
    assert.is_nil(wow.GetSmartNavigationPanel(frame).targetButton)
    assert.equal(button, nav:GetCurrentButton())
    wow.inCombat = true
    nav:SetTargetButtonForFrame(frame, _G.CreateFrame("Button"))
    assert.equal(button, nav:GetCurrentButton())
    assert.is_true(wow.smartNavigationTargetCalls[5].refused)
    assert.equal("SetTargetButtonForFrame", wow.blocked[1].kind)
    assert.equal(5, #wow.smartNavigationTargetCalls)
    assert.has_error(function() nav.SetTargetButtonForFrame(frame, button) end)
  end)
end)
