local wow = require("tests.wow_stubs")

-- Spec 034 T4: X is bound while one AH buy or sell panel is shown, and a tap moves to the quantity box.
describe("AHXShortcuts (spec 034 T4)", function()
  local ns, X, ah, buy, gear, commSell, itemSell, token
  local X_ACTION = "CLICK SofaboundAHX:LeftButton"

  local function Action() return _G.GetBindingAction("PAD3", true) end
  local function Footer() return _G.SofaboundAHXFooter end
  local RING_ATLASES = {
    "gamepad-press&hold-indicator-BG", "gamepad-press&hold-indicator", "gamepad-press&hold-loadBar-BG",
    "gamepad-press&hold-loadBar-glw-BG", "gamepad-press&hold-loadBar", "gamepad-press&hold-spinnerTip",
  }
  local function Frame() wow.RunOnUpdate(0) end
  local function Poll() wow.RunOnUpdate(0.25) end

  --- The owner frame whose override binds PAD3 to `button`, or nil.
  local function OwnerOf(button)
    for owner, keys in pairs(wow.overrideBindings) do
      if keys.PAD3 and keys.PAD3.button == button then return owner end
    end
    return nil
  end

  local function Targets()
    local list = {}
    for _, call in ipairs(wow.smartNavigationTargetCalls) do list[#list + 1] = call.button or "nil" end
    return list
  end

  --- Sofabound initialized in gamepad style, with the fake smart navigation and restriction API.
  local function Init(opts)
    ns = wow.LoadAddon(opts)
    for _, atlas in ipairs(RING_ATLASES) do wow.knownAtlases[atlas] = true end
    wow.InstallGamepadUI()
    wow.InstallRestrictedActions()
    wow.MakeSmartNavigation()
    wow.SetInputStyle("Gamepad")
    wow.FireEvent("ADDON_LOADED", wow.ADDON_NAME)
    X = ns.AHXShortcuts
  end

  --- The fake AH (Buy tab) with all four panels and the token panel; `prepare(ah)` runs before
  --  Blizzard_AuctionHouseUI's ADDON_LOADED.
  local function MakeAH(prepare)
    ah = wow.MakeAuctionHouse()
    buy = wow.MakeCommoditiesBuyFrame(ah)
    gear = wow.MakeItemBuyFrame(ah)
    commSell, itemSell = wow.MakeSellFrames(ah)
    token = wow.MakeSellPlacement(ah)
    if prepare then prepare(ah) end
  end

  local function LoadAH(prepare)
    MakeAH(prepare)
    wow.loadedAddOns.Blizzard_AuctionHouseUI = true
    wow.FireEvent("ADDON_LOADED", "Blizzard_AuctionHouseUI")
  end

  local function Focus() wow.SetGamepadFocus(ah, true) end

  --- Every condition but a panel holds: the AH is open on Buy with controller focus.
  local function Ready(opts)
    Init(opts)
    LoadAH()
    wow.SetSmartNavigationActiveFrame(ah)
    Focus()
    Frame()
  end

  local open = {
    ["commodity buy"] = function() wow.SelectCommodity(ah, 2589, 30) end,
    ["gear buy"] = function()
      ah:SetDisplayMode("ItemBuy")
      gear:OnAuctionSelected({ auctionID = 7, minBid = 10, buyoutAmount = 50 })
    end,
    ["commodity sell"] = function() wow.SetSellItem(ah, "commodity", 20) end,
    ["item sell"] = function() wow.SetSellItem(ah, "item", 3) end,
  }
  local function Open(name)
    open[name]()
    Frame()
  end

  local function Box(name)
    if name == "commodity buy" then return buy.BuyDisplay.QuantityInput.InputBox end
    if name == "commodity sell" then return commSell.QuantityInput.InputBox end
    if name == "item sell" then return itemSell.QuantityInput.InputBox end
    return nil
  end

  --- X is bound, and its footer (AC11) is shown.
  local function AssertLive()
    assert.equal(X_ACTION, Action())
    assert.equal(X.GetOwner(), OwnerOf("SofaboundAHX"))
    assert.is_true(X.IsLive())
    assert.is_true(Footer():IsShown())
  end

  --- X isn't bound, and its footer (when set up) is hidden.
  local function AssertIdle()
    assert.not_equal(X_ACTION, Action())
    assert.is_false(X.IsLive())
    if Footer() then assert.is_false(Footer():IsShown()) end
  end

  local function Tap(seconds)
    wow.KeyDown("PAD3")
    wow.AdvanceTime(seconds or 0.1)
    wow.ReleaseKey("PAD3")
  end

  --- Nothing was written into a panel, focused or pressed.
  local function AssertUntouched(name)
    local box = Box(name)
    if box then assert.is_false(box:HasFocus()) end
    assert.same({}, wow.secureClicks)
    assert.same({}, buy.purchaseStarts)
    assert.same({}, commSell.postClicks)
    assert.same({}, itemSell.postClicks)
    assert.same({}, commSell.maxClicks)
    assert.same({}, gear.buyoutClicks)
    assert.same({}, gear.bidClicks)
    assert.same({}, wow.blocked)
    assert.same({}, wow.errors)
  end

  it("loads right after AHBuyConfirm.lua and before StickScroll.lua", function()
    local pos = {}
    for i, f in ipairs(wow.TocFiles()) do pos[f] = i end
    assert.equal(pos["AHBuyConfirm.lua"] + 1, pos["AHXShortcuts.lua"])
    assert.equal(pos["AHXShortcuts.lua"] + 1, pos["StickScroll.lua"])
  end)

  describe("AC9: the setting", function()
    it("merges { enabled = true }, keeps a saved false, and reads a missing table as on", function()
      ns = wow.LoadAndInit()
      assert.same({ enabled = true }, ns.db.ahXShortcuts)
      assert.is_true(ns.AHXShortcuts.IsEnabled())
      ns = wow.LoadAndInit({ savedVariables = { SofaboundDB = { ahXShortcuts = { enabled = false } } } })
      assert.is_false(ns.AHXShortcuts.IsEnabled())
      ns.db.ahXShortcuts = nil
      assert.is_true(ns.AHXShortcuts.IsEnabled())
    end)

    it("off unbinds X at once, on binds it at once", function()
      Ready()
      Open("commodity buy")
      AssertLive()
      ns.db.ahXShortcuts.enabled = false
      X.SettingsChanged()
      AssertIdle()
      ns.db.ahXShortcuts.enabled = true
      X.SettingsChanged()
      AssertLive()
      assert.same({}, wow.blocked)
    end)

    it("in combat it waits for PLAYER_REGEN_ENABLED; before setup it raises nothing", function()
      Init()
      assert.has_no.errors(function() X.SettingsChanged() end)
      LoadAH()
      Focus()
      Open("commodity buy")
      wow.FireEvent("PLAYER_REGEN_DISABLED")
      wow.inCombat = true
      ns.db.ahXShortcuts.enabled = false
      X.SettingsChanged()
      AssertIdle()
      ns.db.ahXShortcuts.enabled = true
      X.SettingsChanged()
      AssertIdle()
      wow.inCombat = false
      wow.FireEvent("PLAYER_REGEN_ENABLED")
      AssertLive()
      assert.same({}, wow.blocked)
    end)
  end)

  describe("AC8: the old saved key", function()
    for label, value in pairs({ table = { enabled = false }, string = "yes", number = 3, boolean = true }) do
      it("removes ahQuantityPicker saved as a " .. label .. " and keeps ahSellPlace", function()
        ns = wow.LoadAndInit({ savedVariables = { SofaboundDB = { schemaVersion = 1, ahQuantityPicker = value,
          ahSellPlace = { enabled = false } } } })
        assert.is_nil(_G.SofaboundDB.ahQuantityPicker)
        assert.same({ enabled = false }, _G.SofaboundDB.ahSellPlace)
        assert.is_false(ns.AHSellPlace.IsEnabled())
        assert.same({ enabled = true }, ns.db.ahXShortcuts)
        assert.same({}, wow.errors)
      end)
    end
  end)

  describe("setup", function()
    it("creates SofaboundAHX: secure, on UIParent, unanchored, 1x1, hidden from mouse, both edges, no type",
      function()
      Init()
      assert.is_nil(X.GetStatus())
      LoadAH(function(a) a:Hide() end)
      assert.equal("done", X.GetStatus())
      local button = _G.SofaboundAHX
      assert.equal("Button", button.frameType)
      assert.is_true(button:IsProtected())
      assert.is_true(button.smartNavigationIgnored)
      assert.equal(_G.UIParent, button:GetParent())
      assert.equal(0, button:GetNumPoints())
      assert.same({ 1, 1 }, { button:GetSize() })
      assert.equal(0, button:GetAlpha())
      assert.is_false(button:IsMouseEnabled())
      assert.is_true(button:IsShown())
      assert.is_false(button:GetAttribute("useOnKeyDown"))
      assert.same({ "AnyDown", "AnyUp" }, button.registeredClicks)
      assert.is_nil(button:GetAttribute("type"))
      assert.is_nil(button:GetAttribute("clickbutton"))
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
      X = ns.AHXShortcuts
      assert.equal("done", X.GetStatus())
      Focus()
      Open("commodity buy")
      AssertLive()
    end)

    it("asked for in combat, it waits for PLAYER_REGEN_ENABLED", function()
      Init()
      wow.inCombat = true
      LoadAH()
      assert.is_nil(X.GetStatus())
      assert.is_nil(_G.SofaboundAHX)
      Focus()
      open["commodity buy"]()
      wow.inCombat = false
      wow.FireEvent("PLAYER_REGEN_ENABLED")
      assert.equal("done", X.GetStatus())
      AssertLive()
      assert.same({}, wow.blocked)
    end)

    -- Each missing piece skips its own panel only: { panel, piece, its parent, its key[, its stand-in] }. The
    -- piece is gone at setup and put back afterwards, so the fake panel still works.
    local pieces = {
      { "commodity buy", "the panel", function(a) return a end, "CommoditiesBuyFrame" },
      { "commodity buy", "BuyDisplay", function(a) return a.CommoditiesBuyFrame end, "BuyDisplay" },
      { "commodity buy", "BuyButton", function(a) return a.CommoditiesBuyFrame.BuyDisplay end, "BuyButton" },
      { "commodity buy", "QuantityInput", function(a) return a.CommoditiesBuyFrame.BuyDisplay end, "QuantityInput" },
      { "commodity buy", "InputBox", function(a) return a.CommoditiesBuyFrame.BuyDisplay.QuantityInput end,
        "InputBox" },
      { "gear buy", "the panel", function(a) return a end, "ItemBuyFrame" },
      { "gear buy", "BuyoutFrame", function(a) return a.ItemBuyFrame end, "BuyoutFrame" },
      { "gear buy", "BuyoutButton", function(a) return a.ItemBuyFrame.BuyoutFrame end, "BuyoutButton" },
      { "commodity sell", "the panel", function(a) return a end, "CommoditiesSellFrame" },
      { "commodity sell", "GetItem", function(a) return a.CommoditiesSellFrame end, "GetItem" },
      { "commodity sell", "PostButton", function(a) return a.CommoditiesSellFrame end, "PostButton" },
      { "commodity sell", "QuantityInput", function(a) return a.CommoditiesSellFrame end, "QuantityInput" },
      { "item sell", "InputBox", function(a) return a.ItemSellFrame.QuantityInput end, "InputBox" },
      { "item sell", "PostButton's IsEnabled", function(a) return a.ItemSellFrame.PostButton end, "IsEnabled", false },
    }
    for _, case in ipairs(pieces) do
      it("skips the " .. case[1] .. " panel quietly without " .. case[2], function()
        Init()
        local parent, saved
        LoadAH(function(a)
          parent = case[3](a)
          saved = parent[case[4]]
          parent[case[4]] = case[5]
        end)
        parent[case[4]] = saved
        assert.equal("done", X.GetStatus())
        wow.SetSmartNavigationActiveFrame(ah)
        Focus()
        Open(case[1])
        Poll()
        AssertIdle()
        Tap()
        assert.same({}, Targets())
        ah.Tabs[1]:Click()
        local other = case[1] == "gear buy" and "commodity buy" or "gear buy"
        Open(other)
        AssertLive()
        assert.same({}, wow.errors)
      end)
    end

    local whole = {
      ["the AH frame"] = function() _G.AuctionHouseFrame = nil end,
      ["the Buy dialog"] = function(a) a.BuyDialog = nil end,
      ["the Buy dialog's HookScript"] = function(a) a.BuyDialog.HookScript = false end,
      ["every panel"] = function(a)
        a.CommoditiesBuyFrame, a.ItemBuyFrame = nil, nil
        a.CommoditiesSellFrame.PostButton, a.ItemSellFrame.PostButton = nil, nil
      end,
    }
    for what, prepare in pairs(whole) do
      it("is skipped quietly without " .. what, function()
        Init()
        LoadAH(prepare)
        assert.equal("skipped", X.GetStatus())
        assert.is_nil(_G.SofaboundAHX)
        assert.is_nil(X.GetOwner())
        assert.same({}, wow.errors)
        assert.has_no.errors(function() X.SettingsChanged() end)
        wow.FireEvent("PLAYER_REGEN_DISABLED")
        wow.FireEvent("PLAYER_REGEN_ENABLED")
        assert.same({}, wow.errors)
      end)
    end
  end)

  describe("AC6: when X is ours", function()
    for name in pairs(open) do
      it("binds PAD3 on its own owner on the " .. name .. " panel, and nothing else", function()
        Ready()
        AssertIdle() -- the Buy tab's browse list
        Open(name)
        AssertLive()
        local owner = X.GetOwner()
        local keys = 0
        for _ in pairs(wow.overrideBindings[owner]) do keys = keys + 1 end
        assert.equal(1, keys)
        assert.same({}, wow.blocked)
      end)
    end

    -- Each condition: { break it, restore it }. Restoring goes through its event, the poll or the frame.
    local cases = {
      { "the setting off (poll)",
        function() ns.db.ahXShortcuts.enabled = false; Poll() end,
        function() ns.db.ahXShortcuts.enabled = true; Poll() end },
      { "mouse style",
        function() wow.SetInputStyle("Mkb"); Poll() end,
        function() wow.SetInputStyle("Gamepad"); wow.FireEvent("GAME_PAD_ACTIVE_CHANGED", true); Frame() end },
      { "no AH focus",
        function() wow.SetGamepadFocus(ah, false); Frame() end,
        function() Focus(); Frame() end },
      { "the AH closed",
        function() ah:Hide() end,
        function() ah:Show(); open["commodity sell"](); Frame() end },
      { "combat",
        function() wow.FireEvent("PLAYER_REGEN_DISABLED"); wow.inCombat = true end,
        function() wow.inCombat = false; wow.FireEvent("PLAYER_REGEN_ENABLED") end },
      { "the Buy tab's browse list (no panel)",
        function() ah.Tabs[1]:Click(); Frame() end,
        function() open["commodity sell"](); Frame() end },
      { "two panels at once",
        function() buy:Show(); Frame() end,
        function() buy:Hide(); Frame() end },
      { "the token panel",
        function()
          commSell:SetItem(nil)
          token:SetItem({})
          ah:SetDisplayMode("WoWTokenSell")
          Frame()
        end,
        function() token:SetItem(nil); open["commodity sell"](); Frame() end },
      { "an empty Sell slot",
        function() commSell:SetItem(nil); Poll() end,
        function() open["commodity sell"](); Poll() end },
      { "the Buy dialog shown",
        function() ah.BuyDialog:Show(); Poll() end,
        function() ah.BuyDialog:Hide(); Poll() end },
      { "an AH popup shown",
        function() wow.SetStaticPopupShown("AUCTION_HOUSE_POST_WARNING", true); Poll() end,
        function() wow.SetStaticPopupShown("AUCTION_HOUSE_POST_WARNING", false); Poll() end },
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
      { "the popup list missing",
        function() _G.AUCTION_HOUSE_STATIC_POPUPS = nil; Poll() end,
        function() _G.AUCTION_HOUSE_STATIC_POPUPS = {}; Poll() end },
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
      it("unbinds X with " .. case[1] .. ", and it comes back", function()
        Ready()
        Open("commodity sell")
        AssertLive()
        case[2]()
        AssertIdle()
        case[3]()
        AssertLive()
        assert.same({}, wow.blocked)
        assert.same({}, wow.errors)
      end)
    end

    it("with lockdown already on at PLAYER_REGEN_DISABLED, X stays bound until combat ends, and does nothing",
      function()
      Ready()
      Open("commodity buy")
      wow.KeyDown("PAD3")
      assert.is_true(X.IsPressed())
      wow.inCombat = true
      wow.FireEvent("PLAYER_REGEN_DISABLED")
      assert.is_false(X.IsPressed())
      wow.ReleaseKey("PAD3")
      assert.equal(X_ACTION, Action())
      assert.is_false(Footer():IsShown()) -- "PLAYER_REGEN_DISABLED disarms, unbinds and hides"
      Tap()
      assert.same({}, Targets())
      assert.is_false(X.IsPressed())
      ah.Tabs[1]:Click()
      Poll()
      wow.inCombat = false
      wow.FireEvent("PLAYER_REGEN_ENABLED")
      AssertIdle()
      AssertUntouched("commodity buy")
    end)

    it("the poll takes X back from another owner; other owners' keys are untouched", function()
      Ready()
      Open("commodity buy")
      local other = _G.CreateFrame("Frame")
      _G.SetOverrideBindingClick(other, true, "PAD3", "SomeoneElse", "LeftButton")
      _G.SetOverrideBindingClick(other, true, "PAD4", "SomeoneElse", "LeftButton")
      assert.not_equal(X_ACTION, Action())
      Poll()
      AssertLive()
      assert.equal("SomeoneElse", wow.overrideBindings[other].PAD4.button)
    end)

    it("the poll doesn't re-set X while it's still ours", function()
      Ready()
      Open("commodity buy")
      local mark = #wow.overrideCalls
      Poll()
      Poll()
      assert.equal(mark, #wow.overrideCalls)
    end)

    it("X taken while held: the press is dropped, and X isn't taken back until it's let go", function()
      Ready()
      Open("commodity buy")
      wow.KeyDown("PAD3")
      wow.SetKeyDown("PAD3", true)
      assert.is_true(X.IsPressed())
      local other = _G.CreateFrame("Frame")
      _G.SetOverrideBindingClick(other, true, "PAD3", "SomeoneElse", "LeftButton")
      Frame()
      assert.is_false(X.IsPressed())
      for _ = 1, 5 do Poll() end
      assert.equal("CLICK SomeoneElse:LeftButton", Action())
      wow.SetKeyDown("PAD3", false)
      Poll()
      AssertLive()
      assert.same({}, Targets())
    end)

    it("doesn't bind while X is held for something else, and binds once it's let go", function()
      Ready()
      wow.SetKeyDown("PAD3", true)
      Open("commodity buy")
      Poll()
      AssertIdle()
      wow.SetKeyDown("PAD3", false)
      Poll()
      AssertLive()
    end)

    it("the OnUpdate runs only while the AH is shown", function()
      Ready()
      local frame = X.GetUpdateFrame()
      assert.is_function(frame.scripts.OnUpdate)
      ah:Hide()
      assert.is_nil(frame.scripts.OnUpdate)
      ah:Show()
      assert.is_function(frame.scripts.OnUpdate)
    end)
  end)

  describe("AC3: tap X", function()
    for _, name in ipairs({ "commodity buy", "commodity sell", "item sell" }) do
      it("on the " .. name .. " panel moves the cursor to the quantity box once, then clears the target",
        function()
        Ready()
        Open(name)
        local box = Box(name)
        local text = box:GetText()
        Tap()
        assert.same({ box, "nil" }, Targets())
        for _, call in ipairs(wow.smartNavigationTargetCalls) do
          assert.equal(ah, call.frame)
          assert.is_false(call.inCombat)
        end
        assert.equal(box, _G.SmartNavigation:GetCurrentButton())
        assert.equal(text, box:GetText())
        assert.is_false(X.IsPressed())
        AssertUntouched(name)
      end)
    end

    it("does nothing on the gear buy panel", function()
      Ready()
      Open("gear buy")
      AssertLive()
      Tap()
      assert.same({}, Targets())
      AssertUntouched("gear buy")
    end)

    it("does nothing while the quantity box is hidden (an item that can be posted once)", function()
      Ready()
      wow.SetSellItem(ah, "item", 1)
      Frame()
      AssertLive()
      assert.is_false(itemSell.QuantityInput.InputBox:IsVisible())
      Tap()
      assert.same({}, Targets())
      AssertUntouched("item sell")
    end)

    it("does nothing for a press of 0.5 s or more; 0.45 s is still a tap", function()
      Ready()
      Open("commodity buy")
      buy.BuyDisplay.BuyButton:Disable() -- so a hold presses nothing either
      Tap(0.5)
      Tap(0.8)
      assert.same({}, Targets())
      Tap(0.45)
      assert.equal(2, #Targets())
      AssertUntouched("commodity buy")
    end)

    it("an up edge without its own down edge does nothing", function()
      Ready()
      Open("commodity buy")
      wow.ReleaseKey("PAD3")
      assert.same({}, Targets())
      AssertUntouched("commodity buy")
    end)

    it("does nothing under the Combat restriction", function()
      Ready()
      Open("commodity buy")
      wow.SetAddOnRestriction(_G.Enum.AddOnRestrictionType.Combat, true)
      Tap()
      assert.same({}, Targets())
      wow.SetAddOnRestriction(_G.Enum.AddOnRestrictionType.Combat, false)
      Tap()
      assert.equal(2, #Targets())
      assert.same({}, wow.blocked)
    end)

    it("raises nothing without SmartNavigation", function()
      Ready()
      Open("commodity buy")
      _G.SmartNavigation = nil
      assert.has_no.errors(function() Tap() end)
      assert.same({}, wow.errors)
    end)

    -- Each way a press is dropped; it's let go after things are back, and still does nothing.
    local drops = {
      { "a popup", function() wow.SetStaticPopupShown("BUYOUT_AUCTION", true) end,
        function() wow.SetStaticPopupShown("BUYOUT_AUCTION", false) end },
      { "focus loss", function() wow.SetGamepadFocus(ah, false) end, function() Focus() end },
      { "the setting off", function() ns.db.ahXShortcuts.enabled = false; X.SettingsChanged() end,
        function() ns.db.ahXShortcuts.enabled = true; X.SettingsChanged() end },
      { "another panel", function() wow.SetSellItem(ah, "item", 3) end,
        function() itemSell:SetItem(nil); open["commodity sell"]() end },
      { "combat", function() wow.FireEvent("PLAYER_REGEN_DISABLED"); wow.inCombat = true end,
        function() wow.inCombat = false; wow.FireEvent("PLAYER_REGEN_ENABLED") end },
      { "another owner taking X", function()
          _G.SetOverrideBindingClick(_G.CreateFrame("Frame"), true, "PAD3", "SomeoneElse", "LeftButton")
        end, function() end },
    }
    for _, case in ipairs(drops) do
      it("a press dropped by " .. case[1] .. " does nothing on its release, even if X is ours again", function()
        Ready()
        Open("commodity sell")
        wow.KeyDown("PAD3")
        assert.is_true(X.IsPressed())
        case[2]()
        Frame()
        assert.is_false(X.IsPressed())
        case[3]()
        Frame()
        Poll()
        AssertLive()
        wow.ReleaseKey("PAD3")
        assert.same({}, Targets())
        AssertUntouched("commodity sell")
      end)
    end

    it("let go in the same frame as a popup opens or the panel changes, before the next check: nothing",
      function()
      Ready()
      Open("commodity sell")
      wow.KeyDown("PAD3")
      wow.SetStaticPopupShown("AUCTION_HOUSE_POST_WARNING", true)
      wow.ReleaseKey("PAD3")
      wow.SetStaticPopupShown("AUCTION_HOUSE_POST_WARNING", false)
      wow.KeyDown("PAD3")
      wow.SetSellItem(ah, "item", 3)
      wow.ReleaseKey("PAD3")
      assert.same({}, Targets())
      AssertUntouched("item sell")
    end)

    it("a press is dropped when the AH closes", function()
      Ready()
      Open("commodity buy")
      wow.KeyDown("PAD3")
      ah:Hide()
      assert.is_false(X.IsPressed())
      AssertIdle()
      ah:Show()
      wow.SelectCommodity(ah, 2589, 30)
      Frame()
      wow.ReleaseKey("PAD3")
      assert.same({}, Targets())
    end)
  end)
  describe("hold X (spec 034 T5)", function()
    local PANELS = { "commodity buy", "gear buy", "commodity sell", "item sell" }

    --- The C1 button on each panel.
    local function Target(name)
      if name == "commodity buy" then return buy.BuyDisplay.BuyButton end
      if name == "gear buy" then return gear.BuyoutFrame.BuyoutButton end
      if name == "commodity sell" then return commSell.PostButton end
      return itemSell.PostButton
    end

    --- What each Blizzard button recorded: { commodity buy, gear buy, commodity sell, item sell, bid }.
    local function Pressed()
      return { #buy.purchaseStarts, #gear.buyoutClicks, #commSell.postClicks, #itemSell.postClicks, #gear.bidClicks }
    end

    local function Attr(key) return _G.SofaboundAHX:GetAttribute(key) end

    local function AssertDisarmed()
      assert.is_nil(Attr("type"))
      assert.is_nil(Attr("clickbutton"))
    end

    local function AssertArmed(name)
      assert.equal("armed", X.GetHoldState())
      assert.equal("click", Attr("type"))
      assert.equal(Target(name), Attr("clickbutton"))
    end

    --- Nothing pressed, no message, no blocked call, and the secure button disarmed.
    local function AssertNothing()
      assert.same({}, wow.secureClicks)
      assert.same({ 0, 0, 0, 0, 0 }, Pressed())
      AssertDisarmed()
      assert.same({}, wow.chat)
      assert.same({}, wow.uiErrors)
      assert.same({}, wow.blocked)
      assert.same({}, wow.errors)
    end

    local function Down()
      wow.KeyDown("PAD3")
      wow.SetKeyDown("PAD3", true)
    end

    local function Up()
      wow.SetKeyDown("PAD3", false)
      wow.ReleaseKey("PAD3")
    end

    for i, name in ipairs(PANELS) do
      it("AC4: on the " .. name .. " panel, a 0.5 s hold presses only its button, once, on the release", function()
        Ready()
        Open(name)
        Down()
        wow.AdvanceTime(0.3)
        local state, start = X.GetHoldState()
        assert.equal("holding", state)
        assert.equal(wow.time - 0.3, start)
        AssertDisarmed()
        wow.AdvanceTime(0.2)
        AssertArmed(name)
        assert.same({}, wow.secureClicks)
        Up()
        assert.equal(1, #wow.secureClicks)
        assert.equal(Target(name), wow.secureClicks[1].target)
        assert.is_false(wow.secureClicks[1].inCombat)
        local expected = { 0, 0, 0, 0, 0 }
        expected[i] = 1
        assert.same(expected, Pressed())
        AssertDisarmed()
        assert.equal("idle", X.GetHoldState())
        assert.is_false(X.IsPressed())
        -- A second release and a tap press nothing.
        wow.ReleaseKey("PAD3")
        Frame()
        Tap()
        Poll()
        Tap()
        assert.equal(1, #wow.secureClicks)
        assert.same(expected, Pressed())
        AssertDisarmed()
        assert.same({}, wow.blocked)
        assert.same({}, wow.errors)
      end)
    end

    it("AC4: the secure click reaches Blizzard's buttons as a secure click (Buyout with its auction)", function()
      Ready()
      Open("gear buy")
      Down()
      wow.AdvanceTime(0.5)
      Up()
      assert.is_true(gear.buyoutClicks[1].secure)
      assert.same({ 7 }, gear.buyouts)
      assert.same({}, gear.bids)
    end)

    it("just under 0.5 s is a tap; a much longer hold presses once, only on the release", function()
      Ready()
      Open("commodity sell")
      Tap(0.49)
      assert.equal(2, #Targets())
      AssertNothing()
      Down()
      wow.AdvanceTime(0.6)
      for _ = 1, 5 do
        wow.AdvanceTime(1)
        Poll()
      end
      AssertArmed("commodity sell")
      assert.same({}, wow.secureClicks)
      Up()
      assert.same({ 0, 0, 1, 0, 0 }, Pressed())
      assert.equal(2, #Targets())
      AssertDisarmed()
    end)

    it("with no frame between 0.5 s and the release, nothing happens: no click and no tap", function()
      Ready()
      Open("commodity sell")
      Down()
      wow.AdvanceTime(0.4)
      wow.time = wow.time + 0.2
      Up()
      assert.same({}, Targets())
      AssertNothing()
    end)

    -- C4: { name, panel, break it, put it back (optional) }. Each is tried before arming and after arming.
    local NEW_BUTTON = function(panel) return _G.CreateFrame("Button", nil, panel) end
    local savedGetItem
    local conditions = {
      { "another panel", "commodity sell", function() wow.SetSellItem(ah, "item", 3) end },
      { "the button replaced", "commodity sell", function()
          commSell.PostButton = NEW_BUTTON(commSell)
        end },
      { "the gear buy button replaced", "gear buy", function()
          gear.BuyoutFrame.BuyoutButton = NEW_BUTTON(gear.BuyoutFrame)
        end },
      { "another auction selected", "gear buy", function()
          gear:OnAuctionSelected({ auctionID = 8, minBid = 10, buyoutAmount = 50 })
        end },
      { "the auction deselected", "gear buy", function() gear.auctionID = nil end },
      { "another item of the same kind", "commodity sell", function() wow.SetSellItem(ah, "commodity", 20) end },
      { "another gear item", "item sell", function() wow.SetSellItem(ah, "item", 3) end },
      { "the button disabled", "commodity sell", function() commSell.PostButton:Disable() end,
        function() commSell.PostButton:Enable() end },
      { "the button hidden", "item sell", function() itemSell.PostButton:Hide() end,
        function() itemSell.PostButton:Show() end },
      { "the Buy dialog shown", "commodity buy", function() ah.BuyDialog:Show() end,
        function() ah.BuyDialog:Hide() end },
      { "an AH popup shown", "commodity sell",
        function() wow.SetStaticPopupShown("AUCTION_HOUSE_POST_WARNING", true) end,
        function() wow.SetStaticPopupShown("AUCTION_HOUSE_POST_WARNING", false) end },
      { "PURCHASE_AUCTION_UNIQUE shown", "gear buy",
        function() wow.SetStaticPopupShown("PURCHASE_AUCTION_UNIQUE", true) end,
        function() wow.SetStaticPopupShown("PURCHASE_AUCTION_UNIQUE", false) end },
      { "the multisell frame shown", "item sell", function() _G.AuctionHouseMultisellProgressFrame:Show() end,
        function() _G.AuctionHouseMultisellProgressFrame:Hide() end },
      { "the ring editor holding the keys", "commodity buy",
        function() ns.RingEditor.HoldsKeys = function() return true end end,
        function() ns.RingEditor.HoldsKeys = function() return false end end },
      { "AH focus lost", "commodity sell", function() wow.SetGamepadFocus(ah, false) end, function() Focus() end },
      { "combat", "gear buy", function() wow.FireEvent("PLAYER_REGEN_DISABLED"); wow.inCombat = true end,
        function() wow.inCombat = false; wow.FireEvent("PLAYER_REGEN_ENABLED") end },
      { "a raising IsEnabled", "commodity sell",
        function() commSell.PostButton.IsEnabled = function() error("read failed") end end,
        function() commSell.PostButton.IsEnabled = nil end },
      { "a raising IsVisible", "commodity buy",
        function() buy.BuyDisplay.BuyButton.IsVisible = function() error("read failed") end end,
        function() buy.BuyDisplay.BuyButton.IsVisible = nil end },
      { "a raising GetItem", "item sell",
        function()
          savedGetItem = itemSell.GetItem
          itemSell.GetItem = function() error("read failed") end
        end,
        function() itemSell.GetItem = savedGetItem end },
    }
    for _, case in ipairs(conditions) do
      local name, panelName, breakIt, putBack = case[1], case[2], case[3], case[4]

      it("AC5: " .. name .. " during the hold, before arming: never armed, nothing pressed", function()
        Ready()
        Open(panelName)
        Down()
        wow.AdvanceTime(0.2)
        breakIt()
        Frame()
        AssertDisarmed()
        if putBack then
          putBack()
          Frame()
        end
        wow.AdvanceTime(0.5)
        Frame()
        AssertDisarmed()
        assert.not_equal("armed", X.GetHoldState())
        Up()
        Frame()
        AssertNothing()
      end)

      it("AC5: " .. name .. " after arming, with no frame before the release: PreClick disarms", function()
        Ready()
        Open(panelName)
        Down()
        wow.AdvanceTime(0.5)
        AssertArmed(panelName)
        local hold = Footer().prompts[2]
        assert.matches("^Release: ", hold.text:GetText())
        breakIt()
        Up()
        -- AC11: "Release:" and the full ring are gone in the same frame, or the footer is hidden.
        if Footer():IsShown() then
          assert.matches("^Hold: ", hold.text:GetText())
          assert.is_false(hold.ring.bar:IsShown() and not hold.ring.tip:IsShown())
        end
        if putBack then putBack() end
        Frame()
        AssertNothing()
        assert.equal("idle", X.GetHoldState())
      end)
    end

    local unusable = {
      { "disabled", "commodity sell", function() commSell.PostButton:Disable() end,
        function() commSell.PostButton:Enable() end },
      { "hidden", "commodity sell", function() commSell.PostButton:Hide() end,
        function() commSell.PostButton:Show() end },
      { "no auction selected", "gear buy", function() gear:OnAuctionSelected(nil); gear.auctionID = nil end,
        function() gear:OnAuctionSelected({ auctionID = 7, minBid = 10, buyoutAmount = 50 }) end },
    }
    for _, case in ipairs(unusable) do
      it("a press begun with " .. case[1] .. " never arms after the button becomes usable", function()
        Ready()
        Open(case[2])
        case[3]()
        Frame()
        AssertLive()
        Down()
        assert.equal("idle", X.GetHoldState())
        wow.AdvanceTime(0.2)
        case[4]()
        assert.is_true(Target(case[2]):IsEnabled())
        wow.AdvanceTime(0.5)
        Frame()
        assert.equal("idle", X.GetHoldState())
        Up()
        AssertNothing()
        -- The next press can hold.
        Down()
        wow.AdvanceTime(0.5)
        AssertArmed(case[2])
        Up()
        assert.equal(1, #wow.secureClicks)
      end)
    end

    it("disabled mid-hold, then enabled again with X still down: no arming", function()
      Ready()
      Open("commodity sell")
      Down()
      wow.AdvanceTime(0.2)
      commSell.PostButton:Disable()
      Frame()
      commSell.PostButton:Enable()
      Frame()
      wow.AdvanceTime(0.6)
      Frame()
      assert.equal("idle", X.GetHoldState())
      Up()
      assert.same({}, Targets())
      AssertNothing()
    end)

    it("a hold ended only by a disabled button can still end as a tap; one disarmed after arming can't", function()
      Ready()
      Open("commodity sell")
      Down()
      wow.AdvanceTime(0.1)
      commSell.PostButton:Disable()
      Frame()
      wow.AdvanceTime(0.2)
      Up()
      assert.equal(2, #Targets())
      commSell.PostButton:Enable()
      Down()
      wow.AdvanceTime(0.5)
      AssertArmed("commodity sell")
      commSell.PostButton:Disable()
      Frame()
      AssertDisarmed()
      Up()
      assert.equal(2, #Targets())
      AssertNothing()
    end)

    it("a hold ended by anything else is over: a quick release after another item is placed is no tap", function()
      Ready()
      Open("commodity sell")
      Down()
      wow.AdvanceTime(0.1)
      wow.SetSellItem(ah, "commodity", 20)
      Frame()
      assert.is_false(X.IsPressed())
      wow.AdvanceTime(0.1)
      Up()
      assert.same({}, Targets())
      AssertNothing()
    end)

    -- { name, break it, put it back }: each disarms and unbinds at once, out of lockdown.
    local stops = {
      { "combat", function() wow.FireEvent("PLAYER_REGEN_DISABLED"); wow.inCombat = true end,
        function() wow.inCombat = false; wow.FireEvent("PLAYER_REGEN_ENABLED") end },
      { "the AH closed", function() ah:Hide() end, function() ah:Show(); open["commodity sell"](); Frame() end },
      { "the setting off", function() ns.db.ahXShortcuts.enabled = false; X.SettingsChanged() end,
        function() ns.db.ahXShortcuts.enabled = true; X.SettingsChanged() end },
      { "gamepad style off", function()
          wow.SetInputStyle("Mkb")
          wow.FireEvent("GAME_PAD_ACTIVE_CHANGED", false)
          Frame()
        end, function()
          wow.SetInputStyle("Gamepad")
          wow.FireEvent("GAME_PAD_ACTIVE_CHANGED", true)
          Frame()
        end },
    }
    for _, case in ipairs(stops) do
      for _, armed in ipairs({ false, true }) do
        it(case[1] .. (armed and " while armed" or " during a hold") .. ": disarmed, unbound, nothing blocked",
          function()
          Ready()
          Open("commodity sell")
          Down()
          wow.AdvanceTime(armed and 0.5 or 0.2)
          if armed then AssertArmed("commodity sell") end
          case[2]()
          AssertDisarmed()
          AssertIdle()
          assert.equal("idle", X.GetHoldState())
          Up()
          case[3]()
          Poll()
          AssertLive()
          AssertNothing()
        end)
      end
    end

    it("the Buy dialog's hooks only mark dirty: X unbinds on the next frame, and comes back after it hides",
      function()
      Ready()
      Open("commodity buy")
      ah.BuyDialog:Show()
      AssertLive()
      Frame()
      AssertIdle()
      ah.BuyDialog:Hide()
      Frame()
      AssertLive()
    end)

    it("the commodity Buy click opens the Buy dialog: X unbinds, and spec 006's A and B work", function()
      Ready()
      Open("commodity buy")
      Down()
      wow.AdvanceTime(0.5)
      Up()
      assert.equal(1, #buy.purchaseStarts)
      assert.is_true(buy.purchaseStarts[1].secure)
      local dialog = ah.BuyDialog
      assert.is_true(dialog:IsShown())
      Frame()
      AssertIdle()
      dialog:SetState("PriceConfirmed")
      Poll()
      assert.is_true(wow.PressKey("PAD1"))
      assert.equal(1, dialog.purchases)
      dialog:Hide()
      Poll()
      AssertLive()
      Down()
      wow.AdvanceTime(0.5)
      Up()
      Frame()
      dialog:SetState("PriceConfirmed")
      Poll()
      assert.is_true(wow.PressKey("PAD2"))
      assert.is_false(dialog:IsShown())
      assert.equal(1, dialog.purchases)
      Poll()
      AssertLive()
      assert.same({}, wow.blocked)
      assert.same({}, wow.errors)
    end)

    describe("the X footer (spec 034 T6)", function()
      local GOLD, WHITE = { 1, 0.82, 0, 1 }, { 1, 1, 1, 1 }
      local PIECES = { "idleBG", "idle", "barBG", "glow", "bar", "tip" }
      local IDLE, FILLING, ARMED = { "idleBG", "idle" }, { "barBG", "glow", "bar", "tip" }, { "barBG", "glow", "bar" }
      local ENGLISH = { ["commodity buy"] = "Buy", ["gear buy"] = "Buyout", ["commodity sell"] = "Create Auction",
        ["item sell"] = "Create Auction" }
      local GLOBAL = { ["commodity buy"] = "AUCTION_HOUSE_BUY_BUTTON", ["gear buy"] = "AUCTION_HOUSE_BUYOUT_BUTTON",
        ["commodity sell"] = "AUCTION_HOUSE_POST_BUTTON", ["item sell"] = "AUCTION_HOUSE_POST_BUTTON" }

      local function Prompt(i) return Footer().prompts[i] end
      local function HoldText() return Prompt(2).text:GetText() end

      --- The hold ring's shown pieces, in PIECES order.
      local function Ring()
        local ring, shown = Prompt(2).ring, {}
        for _, piece in ipairs(PIECES) do
          if ring[piece]:IsShown() then shown[#shown + 1] = piece end
        end
        return shown
      end

      --- The hold prompt: its label, look (enabled or greyed) and ring pieces.
      local function AssertHold(label, enabled, ring)
        local prompt = Prompt(2)
        assert.is_true(prompt.icon:IsShown())
        assert.equal(enabled, prompt.icon.lookEnabled)
        assert.is_true(prompt.text:IsShown())
        assert.equal(label, prompt.text:GetText())
        assert.equal(enabled and 1 or 0.5, prompt.text:GetAlpha())
        assert.same(label:find("^Release: ") and WHITE or GOLD, prompt.text.textColor)
        assert.same(ring, Ring())
      end

      --- The Quantity prompt: shown normal with `label`, or (nil) left out.
      local function AssertQuantity(label)
        local prompt = Prompt(1)
        if not label then
          assert.is_false(prompt.icon:IsShown())
          assert.is_false(prompt.text:IsShown())
          return
        end
        assert.is_true(prompt.icon:IsShown())
        assert.is_true(prompt.icon.lookEnabled)
        assert.equal(label, prompt.text:GetText())
        assert.equal(1, prompt.text:GetAlpha())
      end

      it("is SofaboundAHXFooter on the AH window, TOPRIGHT at its BOTTOMRIGHT, unprotected and mouse-disabled",
        function()
        Ready()
        local footer = Footer()
        assert.equal(footer, X.GetFooter())
        assert.equal(ah, footer:GetParent())
        assert.same({ { "TOPRIGHT", ah, "BOTTOMRIGHT", 0, 0 } }, footer.points)
        assert.is_false((footer:IsProtected()))
        assert.is_false(footer:IsMouseEnabled())
        assert.equal(44, footer:GetHeight())
        assert.equal(2, #footer.prompts)
        assert.is_nil(Prompt(1).ring)
        assert.is_table(Prompt(2).ring)
        assert.equal("PAD3", Prompt(1).icon.bindingKey)
        assert.equal("PAD3", Prompt(2).icon.bindingKey)
        assert.is_false(footer:IsShown()) -- the browse list: X isn't bound
      end)

      for _, name in ipairs(PANELS) do
        it("on the " .. name .. " panel, names the action from the button, then the global, then English",
          function()
          Ready()
          Open(name)
          local button, global = Target(name), GLOBAL[name]
          AssertQuantity(name ~= "gear buy" and "Quantity" or nil)
          AssertHold("Hold: " .. button:GetText(), true, IDLE)
          button:SetText("Kaufen")
          Poll()
          AssertHold("Hold: Kaufen", true, IDLE)
          button:SetText(nil)
          _G[global] = "Global"
          Poll()
          AssertHold("Hold: Global", true, IDLE)
          _G[global] = nil
          Poll()
          AssertHold("Hold: " .. ENGLISH[name], true, IDLE)
          -- A secret or raising GetText falls back too; a secret global is skipped.
          button:SetText("Secret")
          _G[global] = "Secret global"
          _G.issecretvalue = function(value) return value == "Secret" or value == "Secret global" end
          Poll()
          AssertHold("Hold: " .. ENGLISH[name], true, IDLE)
          _G[global] = "Global"
          button.GetText = function() error("read failed") end
          Poll()
          AssertHold("Hold: Global", true, IDLE)
          if name ~= "gear buy" then
            _G.AUCTION_HOUSE_QUANTITY_LABEL = "Menge"
            Poll()
            AssertQuantity("Menge")
            _G.AUCTION_HOUSE_QUANTITY_LABEL = "Secret"
            Poll()
            AssertQuantity("Quantity")
          end
          Down()
          wow.AdvanceTime(0.5)
          AssertArmed(name)
          AssertHold("Release: Global", true, ARMED)
          Up()
          AssertHold("Hold: Global", true, IDLE)
          assert.equal(1, #wow.secureClicks)
          assert.same({}, wow.errors)
        end)
      end

      it("Ready, holding, armed and released: the idle, filling and full rings, then idle in the same frame",
        function()
        Ready()
        Open("commodity sell")
        AssertQuantity("Quantity")
        AssertHold("Hold: Create Auction", true, IDLE)
        Down()
        AssertHold("Hold: Create Auction", true, FILLING) -- from the press itself
        assert.equal(0, Prompt(2).ring.bar.radialPercent)
        wow.AdvanceTime(0.25)
        AssertHold("Hold: Create Auction", true, FILLING)
        assert.near(0.5, Prompt(2).ring.bar.radialPercent, 1e-9)
        wow.AdvanceTime(0.25)
        AssertArmed("commodity sell")
        AssertHold("Release: Create Auction", true, ARMED)
        assert.equal(1, Prompt(2).ring.bar.radialPercent)
        wow.AdvanceTime(1)
        Poll()
        AssertHold("Release: Create Auction", true, ARMED)
        AssertQuantity("Quantity")
        Up()
        AssertHold("Hold: Create Auction", true, IDLE)
        assert.same({ 0, 0, 1, 0, 0 }, Pressed())
        Frame()
        AssertHold("Hold: Create Auction", true, IDLE)
      end)

      it("a tap, and a hold dropped before arming, go back to the idle ring in the same frame", function()
        Ready()
        Open("commodity sell")
        Down()
        wow.AdvanceTime(0.2)
        AssertHold("Hold: Create Auction", true, FILLING)
        Up()
        AssertHold("Hold: Create Auction", true, IDLE)
        Down()
        wow.AdvanceTime(0.2)
        commSell.PostButton:SetText("Post it") -- another item: the press is dropped, the label redrawn
        wow.SetSellItem(ah, "commodity", 20)
        Frame()
        assert.is_false(X.IsPressed())
        AssertHold("Hold: Post it", true, IDLE)
        Up()
        AssertHold("Hold: Post it", true, IDLE)
      end)

      -- The States table's greyed rows: { name, panel, make the button unusable }.
      local greyed = {
        { "disabled", "commodity sell", function() commSell.PostButton:Disable() end },
        { "hidden", "item sell", function() itemSell.PostButton:Hide() end },
        { "with no auction selected (gear buy)", "gear buy",
          function() gear:OnAuctionSelected(nil); gear.auctionID = nil end },
      }
      for _, case in ipairs(greyed) do
        it("greys the hold prompt with no ring while its button is " .. case[1] .. "; holding draws nothing",
          function()
          Ready()
          Open(case[2])
          case[3]()
          Poll()
          local label = "Hold: " .. ENGLISH[case[2]]
          AssertHold(label, false, {})
          AssertQuantity(case[2] ~= "gear buy" and "Quantity" or nil)
          Down()
          wow.AdvanceTime(0.3)
          AssertHold(label, false, {})
          wow.AdvanceTime(0.3)
          AssertHold(label, false, {})
          Up()
          AssertHold(label, false, {})
          AssertNothing()
        end)
      end

      it("a press begun greyed draws nothing after the button is enabled", function()
        Ready()
        Open("commodity sell")
        commSell.PostButton:Disable()
        Poll()
        Down()
        wow.AdvanceTime(0.2)
        commSell.PostButton:Enable()
        Frame()
        AssertHold("Hold: Create Auction", true, IDLE)
        wow.AdvanceTime(0.5)
        AssertHold("Hold: Create Auction", true, IDLE)
        Up()
        AssertNothing()
      end)

      it("disabled mid-hold: the ring stops and the prompt greys, with no restart until X is pressed again",
        function()
        Ready()
        Open("commodity sell")
        Down()
        wow.AdvanceTime(0.2)
        AssertHold("Hold: Create Auction", true, FILLING)
        commSell.PostButton:Disable()
        Frame()
        AssertHold("Hold: Create Auction", false, {})
        commSell.PostButton:Enable()
        Frame()
        AssertHold("Hold: Create Auction", true, IDLE)
        wow.AdvanceTime(0.6)
        AssertHold("Hold: Create Auction", true, IDLE)
        Up()
        AssertNothing()
        Down()
        AssertHold("Hold: Create Auction", true, FILLING)
        -- Disabled after arming: Release goes in the same frame.
        wow.AdvanceTime(0.5)
        AssertHold("Release: Create Auction", true, ARMED)
        commSell.PostButton:Disable()
        Frame()
        AssertDisarmed()
        AssertHold("Hold: Create Auction", false, {})
        Up()
        AssertNothing()
      end)

      it("leaves Quantity out without a visible box, and the poll adds it when the box shows", function()
        Ready()
        wow.SetSellItem(ah, "item", 1)
        Frame()
        AssertQuantity(nil)
        AssertHold("Hold: Create Auction", true, IDLE)
        assert.same({ "TOPLEFT", Footer(), "TOPLEFT", 10, -10 }, Prompt(2).icon.points[1])
        wow.SetSellItem(ah, "item", 3) -- no hook fires: the poll picks up the box
        Poll()
        AssertQuantity("Quantity")
      end)

      it("redraws unchanged prompts only for an event, not for the poll", function()
        Ready()
        Open("commodity buy")
        local draws = 0
        local setPrompts = ns.ControllerUI.SetFooterPrompts
        ns.ControllerUI.SetFooterPrompts = function(...)
          local changed = setPrompts(...)
          if changed then draws = draws + 1 end
          return changed
        end
        Poll()
        Poll()
        assert.equal(0, draws)
        wow.FireEvent("GAME_PAD_ACTIVE_CHANGED", true)
        Frame()
        assert.equal(1, draws)
      end)

      it("hides at combat start and shows again when it ends; X down in combat draws nothing", function()
        Ready()
        Open("commodity buy")
        assert.is_true(Footer():IsShown())
        wow.FireEvent("PLAYER_REGEN_DISABLED")
        wow.inCombat = true
        assert.is_false(Footer():IsShown())
        Poll()
        assert.is_false(Footer():IsShown())
        wow.inCombat = false
        wow.FireEvent("PLAYER_REGEN_ENABLED")
        AssertHold("Hold: Buy", true, IDLE)
        assert.is_true(Footer():IsShown())
      end)

      it("with ControllerUI's drawing raising, a hold still presses once and disarms, and X still unbinds",
        function()
        Ready()
        for _, fn in ipairs({ "SetFooterPrompts", "SetHoldProgress", "HideFooter" }) do
          ns.ControllerUI[fn] = function() error("draw failed") end
        end
        Open("commodity sell")
        assert.equal(X_ACTION, Action())
        Down()
        wow.AdvanceTime(0.5)
        AssertArmed("commodity sell")
        Up()
        assert.equal(1, #wow.secureClicks)
        assert.same({ 0, 0, 1, 0, 0 }, Pressed())
        AssertDisarmed()
        ns.db.ahXShortcuts.enabled = false
        X.SettingsChanged()
        assert.not_equal(X_ACTION, Action())
        assert.same({}, wow.blocked)
        assert.same({}, wow.errors)
      end)

      it("without a footer (NewFooter raising), X is still set up and a hold still presses", function()
        Init()
        ns.ControllerUI.NewFooter = function() error("no footer") end
        LoadAH()
        wow.SetSmartNavigationActiveFrame(ah)
        Focus()
        Open("commodity sell")
        assert.equal("done", X.GetStatus())
        assert.is_nil(X.GetFooter())
        assert.equal(X_ACTION, Action())
        Down()
        wow.AdvanceTime(0.5)
        Up()
        assert.same({ 0, 0, 1, 0, 0 }, Pressed())
        AssertDisarmed()
        assert.same({}, wow.errors)
      end)

      it("without the ring atlases, the words still show and a hold still works", function()
        Init()
        for _, atlas in ipairs(RING_ATLASES) do wow.knownAtlases[atlas] = nil end
        LoadAH()
        wow.SetSmartNavigationActiveFrame(ah)
        Focus()
        Open("commodity buy")
        assert.is_nil(Prompt(2).ring)
        assert.equal("Hold: Buy", HoldText())
        Down()
        wow.AdvanceTime(0.25)
        assert.equal("Hold: Buy", HoldText())
        wow.AdvanceTime(0.25)
        assert.equal("Release: Buy", HoldText())
        Up()
        assert.equal(1, #buy.purchaseStarts)
        assert.same({}, wow.errors)
      end)
    end)
  end)

end)

describe("wow stubs: the gear buy panel (spec 034 T4)", function()
  local ah, gear
  before_each(function()
    wow.LoadAndInit()
    ah = wow.MakeAuctionHouse()
    gear = wow.MakeItemBuyFrame(ah)
  end)

  it("shows only in ItemBuy mode", function()
    assert.is_false(gear:IsShown())
    ah:SetDisplayMode("ItemBuy")
    assert.is_true(gear:IsShown())
    ah:SetDisplayMode("Buy")
    assert.is_false(gear:IsShown())
  end)

  it("sets auctionID on a selection, keeps it on a nil selection, and clears it on hide", function()
    ah:SetDisplayMode("ItemBuy")
    assert.is_nil(gear.auctionID)
    gear:OnAuctionSelected({ auctionID = 7, minBid = 10, buyoutAmount = 50 })
    assert.equal(7, gear.auctionID)
    assert.is_true(gear:HasAuctionSelected())
    gear:OnAuctionSelected(nil)
    assert.equal(7, gear.auctionID)
    assert.is_false(gear:HasAuctionSelected())
    assert.is_false(gear.BuyoutFrame.BuyoutButton:IsEnabled())
    ah:SetDisplayMode("Buy")
    assert.is_nil(gear.auctionID)
  end)

  it("disables Buyout with no price, for the player's own auction, or with too little gold", function()
    local buyout = gear.BuyoutFrame.BuyoutButton
    assert.is_false(buyout:IsEnabled()) -- OnLoad resets the price
    gear:SetAuction(7, 10, 50)
    assert.is_true(buyout:IsEnabled())
    gear:SetAuction(7, 10, 0) -- bid only
    assert.is_false(buyout:IsEnabled())
    gear:SetAuction(7, 10, 50, true)
    assert.is_false(buyout:IsEnabled())
    gear.money = 49
    gear:SetAuction(7, 10, 50)
    assert.is_false(buyout:IsEnabled())
    gear.money = 50
    gear:SetAuction(7, 10, 50)
    assert.is_true(buyout:IsEnabled())
  end)

  it("Buyout and Bid record their clicks; with an auction, also the buyout or bid", function()
    ah:SetDisplayMode("ItemBuy")
    gear:SetAuction(7, 10, 50)
    gear.BuyoutFrame.BuyoutButton:Click()
    gear.BidFrame.BidButton:Click()
    assert.equal(1, #gear.buyoutClicks)
    assert.equal(1, #gear.bidClicks)
    assert.same({ 7 }, gear.buyouts)
    assert.same({ 7 }, gear.bids)
    assert.is_false(gear.buyoutClicks[1].secure)
    assert.equal(_G.AUCTION_HOUSE_BUYOUT_BUTTON or "Buyout", gear.BuyoutFrame.BuyoutButton:GetText())
  end)
end)

describe("wow stubs: the sell panels' quantity box, Post and Max (spec 027 rules)", function()
  local ah, commSell, itemSell
  before_each(function()
    wow.LoadAndInit()
    ah = wow.MakeAuctionHouse()
    commSell, itemSell = wow.MakeSellFrames(ah)
  end)

  it("the quantity box shows only for a maximum above 1", function()
    wow.SetSellItem(ah, "item", 1)
    assert.is_false(itemSell.QuantityInput:IsShown())
    wow.SetSellItem(ah, "item", 2)
    assert.is_true(itemSell.QuantityInput:IsShown())
    wow.SetSellItem(ah, "commodity", 20)
    assert.is_true(commSell.QuantityInput:IsShown())
  end)

  it("a typed amount is clamped to the maximum", function()
    wow.SetSellItem(ah, "commodity", 20)
    wow.TypeSellQuantity(commSell, 50)
    assert.equal(20, commSell:GetQuantity())
    wow.TypeSellQuantity(commSell, 7)
    assert.equal(7, commSell:GetQuantity())
  end)

  it("Post and Max record their clicks; Max sets the maximum", function()
    wow.SetSellItem(ah, "item", 4)
    itemSell.QuantityInput.MaxButton:Click()
    assert.equal(4, itemSell:GetQuantity())
    assert.equal(1, #itemSell.maxClicks)
    itemSell.PostButton:Click()
    assert.equal(1, #itemSell.postClicks)
    assert.is_false(itemSell.postClicks[1].secure)
  end)
end)
