local wow = require("tests.wow_stubs")

-- Spec 034 A: arriving on the AH Sell tab with an item on the cursor jumps to the Sell slot, then to the
-- price once Blizzard has placed the item.
describe("AHSellPlace (specs 029, 034)", function()
  local ns, P, ah, bags, token

  local function Frame() wow.RunOnUpdate(0) end
  local function Poll() wow.RunOnUpdate(0.25) end

  local function Count(method)
    local n = 0
    for _, call in ipairs(wow.ahSearchCalls) do
      if call.method == method then n = n + 1 end
    end
    return n
  end

  local function CallsOf(method)
    local list = {}
    for _, call in ipairs(wow.ahSearchCalls) do
      if call.method == method then list[#list + 1] = call end
    end
    return list
  end

  local function Gold(panel) return panel.PriceInput.MoneyInputFrame.GoldBox end

  local function Item(kind, opts)
    opts = opts or {}
    opts.kind = kind
    return wow.NewItemLocation(2589, 5, nil, opts)
  end

  --- Sofabound initialized in gamepad style, with the fake smart navigation and restriction API.
  local function Init(opts)
    ns = wow.LoadAddon(opts)
    wow.InstallGamepadUI()
    wow.InstallRestrictedActions()
    wow.MakeSmartNavigation()
    wow.SetInputStyle("Gamepad")
    wow.FireEvent("ADDON_LOADED", wow.ADDON_NAME)
    P = ns.AHSellPlace
  end

  --- The fake AH (Buy tab) with the sell panels and placement pieces; `prepare(ah)` runs before
  --  Blizzard_AuctionHouseUI's ADDON_LOADED.
  local function MakeAH(prepare)
    ah = wow.MakeAuctionHouse()
    wow.MakeSellFrames(ah)
    token = wow.MakeSellPlacement(ah)
    if prepare then prepare(ah) end
  end

  --- Wraps HookScript on the AH and its sell panels to count the calls made from AHSellPlace.lua (other
  --  modules hook these frames too). Returns a function giving the count.
  local function CountOurHooks(a)
    local ours = 0
    for _, f in ipairs({ a, a.CommoditiesSellFrame, a.ItemSellFrame, a.WoWTokenSellFrame }) do
      local hook = f.HookScript
      f.HookScript = function(...)
        if debug.getinfo(2, "S").source:find("AHSellPlace.lua", 1, true) then ours = ours + 1 end
        return hook(...)
      end
    end
    return function() return ours end
  end

  local function LoadAH(prepare)
    MakeAH(prepare)
    wow.loadedAddOns.Blizzard_AuctionHouseUI = true
    wow.FireEvent("ADDON_LOADED", "Blizzard_AuctionHouseUI")
  end

  local function FocusAH() wow.SetGamepadFocus(ah, true) end
  local function FocusBags() wow.SetGamepadFocus(bags, true) end
  local function SellTab() ah.Tabs[2]:Click() end

  --- Every condition holds; the AH is open on Buy with controller focus and is smart navigation's
  --  active frame. The log is empty.
  local function Ready(opts)
    Init(opts)
    LoadAH()
    bags = _G.CreateFrame("Frame", nil, _G.UIParent)
    wow.SetSmartNavigationActiveFrame(ah)
    FocusAH()
    Frame()
    wow.ahSearchCalls = {}
  end

  --- Ready, then on the Sell tab with focus in the bags (settled), and `loc` (default a commodity) on
  --  the cursor. The log is empty.
  local function InBagsOnSell(loc)
    Ready()
    SellTab()
    FocusBags()
    Frame()
    wow.SetCursorItem(loc or Item("commodity"))
    wow.ahSearchCalls = {}
  end

  --- RT back to the AH, then the next frame and a poll.
  local function ReturnToAH()
    FocusAH()
    Frame()
    Poll()
  end

  --- The player presses A on the slot: Blizzard's button places the cursor item (SwitchItemWithCursor,
  --  Blizzard_AuctionHouseSharedTemplates.lua:570-578) and picks the slot's old item up. Then the next frame.
  local function PressA(loc)
    local old = token:GetItem() or ah.CommoditiesSellFrame:GetItem() or ah.ItemSellFrame:GetItem()
    ah:SetPostItem(loc or wow.cursorItem)
    wow.SetCursorItem(old)
    Frame()
  end

  --- The cursor calls so far are exactly these targets, each followed by nil, all on the AH and allowed.
  local function AssertMoves(...)
    local targets = { ... }
    local calls = CallsOf("SetTargetButtonForFrame")
    assert.equal(2 * #targets, #calls)
    for i, target in ipairs(targets) do
      local move, clear = calls[2 * i - 1], calls[2 * i]
      assert.is_true(rawequal(target, move.button))
      assert.is_nil(clear.button)
      for _, call in ipairs({ move, clear }) do
        assert.equal(ah, call.frame)
        assert.is_nil(call.refused)
      end
    end
  end

  --- Sofabound wrote nothing: `placed` is how many placements the test itself made.
  local function AssertOnlyMoved(placed)
    assert.equal(placed or 0, Count("SetPostItem"))
    assert.equal(0, Count("ClearCursor"))
    assert.equal(0, Count("SetFocus"))
    assert.same({}, wow.auctionHouseAPIReads)
    assert.same({}, wow.errors)
    assert.same({}, wow.blocked)
  end

  local function AssertNothing()
    AssertMoves()
    AssertOnlyMoved()
  end

  it("loads right after AHSearchShortcuts.lua and before CameraHold.xml", function()
    local pos = {}
    for i, f in ipairs(wow.TocFiles()) do pos[f] = i end
    assert.equal(pos["AHSearchShortcuts.lua"] + 1, pos["AHSellPlace.lua"])
    assert.equal(pos["AHSellPlace.lua"] + 1, pos["CameraHold.xml"])
  end)

  describe("defaults and IsEnabled", function()
    it("merges { enabled = true }, keeps a saved false, and reads a missing table as on", function()
      ns = wow.LoadAndInit()
      assert.same({ enabled = true }, ns.db.ahSellPlace)
      assert.is_true(ns.AHSellPlace.IsEnabled())
      ns = wow.LoadAndInit({ savedVariables = { SofaboundDB = { ahSellPlace = { enabled = false } } } })
      assert.is_false(ns.db.ahSellPlace.enabled)
      assert.is_false(ns.AHSellPlace.IsEnabled())
      ns.db.ahSellPlace = nil
      assert.is_true(ns.AHSellPlace.IsEnabled())
      ns = wow.LoadAddon()
      assert.is_true(ns.AHSellPlace.IsEnabled())
    end)
  end)

  describe("setup", function()
    it("sets up on ADDON_LOADED with one private unnamed frame and post-hooks only", function()
      Init()
      assert.is_nil(P.GetStatus())
      assert.is_nil(P.GetUpdateFrame())
      local ours
      LoadAH(function(a) ours = CountOurHooks(a) end)
      assert.equal("done", P.GetStatus())
      assert.equal(8, ours()) -- OnShow and OnHide on the AH, both price panels and the token panel
      local frame = P.GetUpdateFrame()
      assert.equal("Frame", frame.frameType)
      assert.is_nil(frame:GetName())
      assert.is_function(frame.scripts.OnUpdate) -- the AH is shown
      for _, panel in ipairs({ ah, ah.CommoditiesSellFrame, ah.ItemSellFrame, token }) do
        assert.is_function(panel.scripts.OnShow)
        assert.is_function(panel.scripts.OnHide)
      end
      assert.is_false(P.IsOnSell())
      assert.same({}, wow.errors)
      assert.same({}, wow.blocked)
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
      P = ns.AHSellPlace
      assert.equal("done", P.GetStatus())
      bags = _G.CreateFrame("Frame", nil, _G.UIParent)
      SellTab()
      FocusBags()
      Frame()
      wow.SetCursorItem(Item("item"))
      ReturnToAH()
      AssertMoves(ah.ItemSellFrame.ItemDisplay)
    end)

    it("asked for in combat, it waits for PLAYER_REGEN_ENABLED", function()
      Init()
      wow.inCombat = true
      wow.FireEvent("PLAYER_REGEN_DISABLED")
      LoadAH()
      assert.is_nil(P.GetStatus())
      assert.is_nil(P.GetUpdateFrame())
      wow.inCombat = false
      wow.FireEvent("PLAYER_REGEN_ENABLED")
      assert.equal("done", P.GetStatus())
      assert.same({}, wow.blocked)
    end)

    it("setting up while already on Sell with focus and an item doesn't jump (not a transition)", function()
      Init()
      wow.inCombat = true
      wow.FireEvent("PLAYER_REGEN_DISABLED")
      LoadAH()
      SellTab()
      FocusAH()
      wow.SetCursorItem(Item("commodity"))
      wow.inCombat = false
      wow.FireEvent("PLAYER_REGEN_ENABLED")
      assert.equal("done", P.GetStatus())
      assert.is_true(P.IsOnSell())
      Frame()
      Poll()
      AssertNothing()
    end)

    local missing = {
      ["the AH's IsListingAuctions"] = function(a) a.IsListingAuctions = nil end,
      ["the commodity sell panel"] = function(a) a.CommoditiesSellFrame = nil end,
      ["the item sell panel"] = function(a) a.ItemSellFrame = nil end,
      ["a panel's GetItem"] = function(a) a.ItemSellFrame.GetItem = false end,
      ["a panel's HookScript"] = function(a) a.CommoditiesSellFrame.HookScript = false end,
      ["a panel's PriceInput"] = function(a) a.ItemSellFrame.PriceInput = nil end,
      ["a panel's MoneyInputFrame"] = function(a) a.CommoditiesSellFrame.PriceInput.MoneyInputFrame = nil end,
      ["a panel's GoldBox"] = function(a) a.ItemSellFrame.PriceInput.MoneyInputFrame.GoldBox = nil end,
      ["the Buy dialog"] = function(a) a.BuyDialog = nil end,
      ["CreateFrame"] = function() _G.CreateFrame = nil end,
    }
    for what, prepare in pairs(missing) do
      it("is skipped quietly without " .. what, function()
        Init()
        local create = _G.CreateFrame
        local ours
        LoadAH(function(a)
          ours = CountOurHooks(a)
          prepare(a)
        end)
        _G.CreateFrame = create
        assert.equal("skipped", P.GetStatus())
        assert.is_nil(P.GetUpdateFrame())
        assert.equal(0, ours())
        assert.same({}, wow.errors)
        assert.has_no.errors(function() P.SettingsChanged() end)
      end)
    end

    it("is skipped quietly without the AH frame", function()
      Init()
      wow.loadedAddOns.Blizzard_AuctionHouseUI = true
      wow.FireEvent("ADDON_LOADED", "Blizzard_AuctionHouseUI")
      assert.equal("skipped", P.GetStatus())
      assert.is_nil(P.GetUpdateFrame())
      assert.same({}, wow.errors)
    end)

    it("a missing WoW Token panel doesn't skip", function()
      Init()
      LoadAH(function(a) a.WoWTokenSellFrame = nil end)
      assert.equal("done", P.GetStatus())
      bags = _G.CreateFrame("Frame", nil, _G.UIParent)
      wow.SetSmartNavigationActiveFrame(ah)
      SellTab()
      FocusBags()
      Frame()
      wow.SetCursorItem(Item("commodity"))
      ReturnToAH()
      PressA()
      AssertMoves(ah.ItemSellFrame.ItemDisplay, Gold(ah.CommoditiesSellFrame))
    end)
  end)

  describe("AC1: each transition jumps to the Sell slot once", function()
    it("RT back to the AH on Sell: on the next frame, never inside the focus callback; nothing is placed", function()
      local loc = Item("commodity")
      InBagsOnSell(loc)
      FocusAH()
      assert.same({}, wow.ahSearchCalls) -- nothing inside the callback
      Frame()
      local slot = ah.ItemSellFrame.ItemDisplay
      AssertMoves(slot)
      assert.equal(slot, _G.SmartNavigation:GetCurrentButton())
      assert.is_nil(wow.GetSmartNavigationPanel(ah).targetButton)
      Poll()
      Frame()
      AssertMoves(slot)
      AssertOnlyMoved()
      assert.equal(loc, wow.cursorItem)
      assert.is_nil(ah.ItemSellFrame:GetItem())
    end)

    for kind, key in pairs({ commodity = "CommoditiesSellFrame", item = "ItemSellFrame",
      token = "WoWTokenSellFrame" }) do
      it("targets the slot of the visible panel: " .. key, function()
        InBagsOnSell()
        ah:SetPostItem(Item(kind)) -- the slot already holds an item, so this panel shows
        assert.is_true(ah[key]:IsVisible())
        ReturnToAH()
        AssertMoves(ah[key].ItemDisplay)
        AssertOnlyMoved(1)
      end)
    end

    it("the Sell tab shown while the AH has focus: on the next frame, not inside the hooks", function()
      Ready()
      wow.SetCursorItem(Item("item"))
      wow.ahSearchCalls = {}
      SellTab()
      assert.same({}, wow.ahSearchCalls) -- the panels' OnShow and the tab only marked dirty
      Frame()
      Poll()
      AssertMoves(ah.ItemSellFrame.ItemDisplay)
    end)

    it("the AH gaining focus by another route with Sell showing", function()
      InBagsOnSell()
      wow.SetGamepadFocus(ah, false) -- the UI unfocused, then the AH focused
      Frame()
      wow.SetGamepadFocus(ah, true)
      assert.same({}, wow.ahSearchCalls)
      Frame()
      AssertMoves(ah.ItemSellFrame.ItemDisplay)
    end)

    it("the poll alone catches a focus change with no event", function()
      InBagsOnSell()
      local manager = _G.GamepadMode.FrameControlsManager
      manager.focusedFrame, manager.isUIFocused = ah, true
      wow.RunOnUpdate(0.1)
      assert.same({}, wow.ahSearchCalls)
      wow.RunOnUpdate(0.15)
      AssertMoves(ah.ItemSellFrame.ItemDisplay)
    end)

    local cases = {
      { "the setting off", function() ns.db.ahSellPlace.enabled = false end },
      { "mouse and keyboard style", function() wow.SetInputStyle("Mkb") end },
      { "the Buy tab", function() ah.Tabs[1]:Click() end },
      { "the Auctions tab", function() ah.Tabs[3]:Click() end },
      { "combat (PLAYER_REGEN_DISABLED)", function() wow.FireEvent("PLAYER_REGEN_DISABLED") end },
      { "lockdown (InCombatLockdown)", function() wow.inCombat = true end },
      { "the Combat restriction", function() wow.SetAddOnRestriction(0, true) end },
      { "a failing restriction read", function() wow.restrictionRaises = true end },
      { "the Buy dialog shown", function() ah.BuyDialog:Show() end },
      { "an AH popup shown", function() wow.SetStaticPopupShown("BUYOUT_AUCTION", true) end },
      { "the unique-item popup shown", function() wow.SetStaticPopupShown("PURCHASE_AUCTION_UNIQUE", true) end },
      { "the multisell frame shown", function() _G.AuctionHouseMultisellProgressFrame:Show() end },
      { "a failing popup read", function() _G.StaticPopup_Visible = function() error("read failed") end end },
      { "the popup list missing", function() _G.AUCTION_HOUSE_STATIC_POPUPS = nil end },
      { "the ring editor holding the keys", function() ns.RingEditor.HoldsKeys = function() return true end end },
      { "a raising ring editor read", function() ns.RingEditor.HoldsKeys = function() error("x") end end },
      { "the Settings window holding the keys",
        function() ns.SettingsWindow.HoldsKeys = function() return true end end },
      { "a raising Settings window read", function() ns.SettingsWindow.HoldsKeys = function() error("x") end end },
      { "the What's New window holding the keys",
        function() ns.WhatsNew.HoldsKeys = function() return true end end },
      { "no cursor item", function() wow.SetCursorItem(nil) end },
      { "a failing cursor read", function() wow.cursorItemRaises = true end },
      { "no C_Cursor", function() _G.C_Cursor = nil end },
      { "no visible sell panel", function() ah.ItemSellFrame:Hide() end },
      { "no ItemDisplay", function() ah.ItemSellFrame.ItemDisplay = nil end },
      { "no SmartNavigation", function() _G.SmartNavigation = nil end },
    }
    for _, case in ipairs(cases) do
      it("does nothing with " .. case[1], function()
        InBagsOnSell()
        case[2]()
        wow.ahSearchCalls = {}
        ReturnToAH()
        AssertNothing()
      end)
    end

    it("does nothing when the Sell tab shows without AH focus", function()
      Ready()
      FocusBags()
      Frame()
      wow.SetCursorItem(Item("commodity"))
      wow.ahSearchCalls = {}
      SellTab()
      Frame()
      Poll()
      AssertNothing()
      assert.is_false(P.IsOnSell())
    end)
  end)

  describe("AC1: no repeats while the conditions stay true", function()
    it("later polls, events, cursor changes and the panels' show/hide call nothing more", function()
      InBagsOnSell()
      ReturnToAH()
      wow.SetCursorItem(Item("item"))
      for _ = 1, 3 do Poll() end
      wow.FireEvent("CURSOR_CHANGED")
      wow.FireEvent("GAME_PAD_ACTIVE_CHANGED", true)
      _G.EventRegistry:TriggerEvent("Gamepad.RefreshFrameFocus")
      ah.ItemSellFrame:Hide()
      Frame()
      ah.ItemSellFrame:Show()
      Frame()
      Poll()
      AssertMoves(ah.ItemSellFrame.ItemDisplay)
      AssertOnlyMoved()
    end)

    it("picking an item up while already on Sell with focus does nothing", function()
      Ready()
      SellTab()
      Frame()
      assert.is_true(P.IsOnSell())
      wow.ahSearchCalls = {}
      wow.SetCursorItem(Item("commodity"))
      wow.FireEvent("CURSOR_CHANGED")
      Frame()
      Poll()
      AssertNothing()
    end)

    it("leaving combat isn't a transition, and one seen in combat isn't replayed", function()
      InBagsOnSell()
      wow.FireEvent("PLAYER_REGEN_DISABLED")
      wow.inCombat = true
      ReturnToAH()
      assert.is_true(P.IsOnSell()) -- tracked in combat
      AssertNothing()
      wow.inCombat = false
      wow.FireEvent("PLAYER_REGEN_ENABLED")
      Frame()
      Poll()
      AssertNothing()
      assert.is_not_nil(wow.cursorItem)
    end)

    it("turning the setting on while on Sell with an item isn't a transition", function()
      InBagsOnSell()
      ns.db.ahSellPlace.enabled = false
      P.SettingsChanged()
      ReturnToAH()
      AssertNothing()
      ns.db.ahSellPlace.enabled = true
      P.SettingsChanged()
      Frame()
      Poll()
      AssertNothing()
    end)

    it("a blocker closing while on Sell with an item isn't a transition", function()
      InBagsOnSell()
      wow.SetStaticPopupShown("BUYOUT_AUCTION", true)
      ReturnToAH()
      AssertNothing()
      wow.SetStaticPopupShown("BUYOUT_AUCTION", false)
      Frame()
      Poll()
      AssertNothing()
    end)

    it("focus lost and regained, then the tab left and shown again: one jump each", function()
      InBagsOnSell()
      ReturnToAH()
      local slot = ah.ItemSellFrame.ItemDisplay
      FocusBags()
      Frame()
      assert.is_false(P.IsOnSell())
      ReturnToAH()
      AssertMoves(slot, slot)
      ah.Tabs[1]:Click()
      Frame()
      SellTab()
      Frame()
      AssertMoves(slot, slot, slot)
    end)
  end)

  describe("AC2: to the price once the item is placed", function()
    local GEAR_SLOT = "ItemSellFrame"
    local function Slot() return ah[GEAR_SLOT].ItemDisplay end

    --- Jumped to the empty gear slot (the Sell tab's first panel), `loc` still on the cursor.
    local function Jumped(loc)
      InBagsOnSell(loc)
      ReturnToAH()
      AssertMoves(Slot())
    end

    for kind, key in pairs({ commodity = "CommoditiesSellFrame", item = "ItemSellFrame" }) do
      it("a placed " .. kind .. ": its panel's gold box on the next frame, once; no keyboard focus", function()
        Jumped(Item(kind)) -- a commodity switches panels when it's placed
        PressA()
        AssertMoves(Slot(), Gold(ah[key]))
        assert.equal(Gold(ah[key]), _G.SmartNavigation:GetCurrentButton())
        assert.is_nil(wow.GetSmartNavigationPanel(ah).targetButton)
        assert.is_false(Gold(ah[key]):HasFocus())
        -- A second placement after the price jump moves nothing.
        PressA(Item(kind))
        Poll()
        AssertMoves(Slot(), Gold(ah[key]))
        AssertOnlyMoved(2)
      end)
    end

    it("a slot that already held an item: no price jump until it changes, then one", function()
      InBagsOnSell()
      ah:SetPostItem(Item("commodity"))
      ReturnToAH()
      Frame()
      Poll()
      local panel = ah.CommoditiesSellFrame
      AssertMoves(panel.ItemDisplay)
      PressA(Item("commodity"))
      assert.is_not_nil(wow.cursorItem) -- the old item is on the cursor now
      Poll()
      AssertMoves(panel.ItemDisplay, Gold(panel))
    end)

    it("an item Blizzard refuses: no price jump; placing another one still jumps", function()
      Jumped(Item("item", { sellable = false }))
      ah:SetPostItem(wow.cursorItem)
      Frame()
      AssertMoves(Slot())
      PressA(Item("item"))
      AssertMoves(Slot(), Gold(ah.ItemSellFrame))
    end)

    it("a placed WoW Token: no price jump", function()
      Jumped(Item("token"))
      PressA()
      Poll()
      assert.is_true(token:IsVisible())
      AssertMoves(Slot())
    end)

    it("a new item in a hidden panel: no price jump until that panel shows", function()
      Jumped()
      local panel = ah.CommoditiesSellFrame
      panel:SetItem(Item("commodity"))
      Frame()
      AssertMoves(Slot())
      ah:SetDisplayMode("CommoditiesSell")
      Frame()
      AssertMoves(Slot(), Gold(panel))
    end)

    it("a slot that can't be read at the jump: no price jump", function()
      InBagsOnSell()
      local panel = ah.ItemSellFrame
      ah:SetPostItem(Item("item"))
      local read = panel.GetItem
      panel.GetItem = function() error("read failed") end
      ReturnToAH()
      panel.GetItem = read
      Frame()
      Poll()
      AssertMoves(panel.ItemDisplay)
      assert.same({}, wow.errors)
    end)

    local ends = {
      { "focus lost and back with an empty cursor", function()
        FocusBags()
        Frame()
        wow.SetCursorItem(nil)
        FocusAH()
        Frame()
      end },
      { "focus lost with no event", function() _G.GamepadMode.FrameControlsManager.focusedFrame = bags end },
      { "the Sell tab left and shown again with an empty cursor", function()
        ah.Tabs[1]:Click()
        Frame()
        wow.SetCursorItem(nil)
        SellTab()
        Frame()
      end },
      { "combat, even once it's over", function()
        wow.inCombat = true
        wow.FireEvent("PLAYER_REGEN_DISABLED")
        wow.inCombat = false
        wow.FireEvent("PLAYER_REGEN_ENABLED")
      end },
      { "lockdown with no event", function() wow.inCombat = true end },
      { "the Combat restriction", function() wow.SetAddOnRestriction(0, true) end },
      { "the setting turned off, even once it's on again", function()
        for _, on in ipairs({ false, true }) do
          ns.db.ahSellPlace.enabled = on
          P.SettingsChanged()
        end
      end },
      { "the AH closed and opened again on Sell", function()
        ah:Hide()
        wow.SetCursorItem(nil)
        ah:Show()
        SellTab()
        FocusAH()
        Frame()
        assert.is_true(P.IsOnSell())
      end },
    }
    for _, case in ipairs(ends) do
      it("no price jump after " .. case[1], function()
        Jumped()
        case[2]()
        PressA(Item("item"))
        assert.is_not_nil(ah.ItemSellFrame:GetItem())
        Poll()
        AssertMoves(Slot())
        assert.same({}, wow.blocked)
      end)
    end

    it("a blocker up when the new item is seen ends the watch for good", function()
      Jumped()
      wow.SetStaticPopupShown("BUYOUT_AUCTION", true)
      PressA(Item("item"))
      wow.SetStaticPopupShown("BUYOUT_AUCTION", false)
      Frame()
      Poll()
      AssertMoves(Slot())
    end)

    it("a blocker that closes before the placement doesn't end the watch", function()
      Jumped()
      wow.SetStaticPopupShown("BUYOUT_AUCTION", true)
      Poll()
      wow.SetStaticPopupShown("BUYOUT_AUCTION", false)
      PressA(Item("item"))
      AssertMoves(Slot(), Gold(ah.ItemSellFrame))
    end)

    it("a new arrival starts the watch again", function()
      Jumped()
      PressA(Item("item"))
      FocusBags()
      Frame()
      wow.SetCursorItem(Item("item"))
      ReturnToAH()
      PressA()
      local gold = Gold(ah.ItemSellFrame)
      AssertMoves(Slot(), gold, Slot(), gold)
    end)
  end)

  describe("the setting", function()
    it("off stops the jump at once; on again: the next transition jumps", function()
      InBagsOnSell()
      ns.db.ahSellPlace.enabled = false
      P.SettingsChanged()
      ReturnToAH()
      AssertNothing()
      ns.db.ahSellPlace.enabled = true
      P.SettingsChanged()
      Frame()
      AssertNothing()
      FocusBags()
      Frame()
      ReturnToAH()
      AssertMoves(ah.ItemSellFrame.ItemDisplay)
    end)

    it("SettingsChanged before setup and in combat raises nothing", function()
      Init()
      assert.has_no.errors(function() P.SettingsChanged() end)
      LoadAH()
      wow.inCombat = true
      wow.FireEvent("PLAYER_REGEN_DISABLED")
      assert.has_no.errors(function() P.SettingsChanged() end)
      Frame()
      assert.same({}, wow.blocked)
    end)
  end)

  describe("combat", function()
    it("no cursor call in combat, through polls and events; onSell still tracked", function()
      InBagsOnSell()
      wow.FireEvent("PLAYER_REGEN_DISABLED")
      wow.inCombat = true
      ReturnToAH()
      assert.is_true(P.IsOnSell())
      wow.FireEvent("GAME_PAD_ACTIVE_CHANGED", true)
      wow.FireEvent("CURSOR_CHANGED")
      ah.Tabs[1]:Click()
      Frame()
      assert.is_false(P.IsOnSell())
      SellTab()
      Frame()
      assert.is_true(P.IsOnSell())
      Poll()
      AssertNothing()
      assert.same({}, wow.smartNavigationTargetCalls)
    end)
  end)

  describe("the AH closed", function()
    it("hiding the AH stops the OnUpdate and resets onSell; reopening on Buy does nothing", function()
      Ready()
      SellTab()
      Frame()
      assert.is_true(P.IsOnSell())
      ah:Hide()
      assert.is_false(P.IsOnSell())
      assert.is_nil(P.GetUpdateFrame().scripts.OnUpdate)
      wow.SetCursorItem(Item("commodity"))
      wow.ahSearchCalls = {}
      ah:Show()
      assert.is_function(P.GetUpdateFrame().scripts.OnUpdate)
      FocusAH()
      Frame()
      Poll()
      AssertNothing()
      assert.equal("Buy", ah:GetDisplayMode())
    end)
  end)
end)

describe("wow stubs: Sell placement and the cursor item (spec 029)", function()
  local ah, token

  before_each(function()
    wow.LoadAndInit()
    ah = wow.MakeAuctionHouse()
    wow.MakeSellFrames(ah)
    token = wow.MakeSellPlacement(ah)
  end)

  it("IsListingAuctions is true only in the three sell modes", function()
    for mode, listing in pairs({ Buy = false, ItemSell = true, CommoditiesSell = true, WoWTokenSell = true,
      Auctions = false, CommoditiesBuy = false }) do
      ah.displayMode = nil
      ah:SetDisplayMode(mode)
      assert.equal(listing, ah:IsListingAuctions(), mode)
    end
  end)

  it("the token panel is hidden, has no price box, and shows only in the WoWTokenSell mode", function()
    assert.is_false(token:IsShown())
    assert.is_nil(token.PriceInput)
    assert.equal(token, ah.WoWTokenSellFrame)
    for _, panel in ipairs({ ah.CommoditiesSellFrame, ah.ItemSellFrame }) do
      local money = panel.PriceInput.MoneyInputFrame
      for _, key in ipairs({ "GoldBox", "SilverBox", "CopperBox" }) do
        assert.equal("EditBox", money[key].frameType, key)
      end
    end
    local loc = wow.NewItemLocation(1, 1, nil, { kind = "token" })
    ah:SetPostItem(loc)
    assert.equal("WoWTokenSell", ah:GetDisplayMode())
    assert.is_true(token:IsShown())
    assert.equal(2, ah.selectedTab)
    assert.is_false(ah.ItemSellFrame:IsShown())
    -- A sell mode asked for later goes back to the token panel while it holds the item.
    ah:SetDisplayMode("Buy")
    ah:SetDisplayMode("ItemSell")
    assert.equal("WoWTokenSell", ah:GetDisplayMode())
  end)

  it("SetPostItem places the same object by kind and clears the other panels", function()
    local commodity = wow.NewItemLocation(1, 5, nil, { kind = "commodity" })
    ah:SetPostItem(commodity)
    assert.equal("CommoditiesSell", ah:GetDisplayMode())
    assert.is_true(rawequal(commodity, ah.CommoditiesSellFrame:GetItem()))
    assert.is_true(ah.CommoditiesSellFrame:IsShown())
    local item = wow.NewItemLocation(2, 1)
    assert.equal("item", item.kind)
    ah:SetPostItem(item)
    assert.equal("ItemSell", ah:GetDisplayMode())
    assert.is_true(rawequal(item, ah.ItemSellFrame:GetItem()))
    assert.is_nil(ah.CommoditiesSellFrame:GetItem())
    local log = wow.ahSearchCalls
    assert.same({ "SetPostItem", "SetPostItem" }, { log[1].method, log[2].method })
    assert.is_true(log[1].placed and log[2].placed)
    assert.same({}, wow.auctionHouseAPIReads) -- the fake never reads the recorded API
  end)

  it("SetPostItem refuses invalid, unsellable or during multisell, and bails on unknown data", function()
    local old = wow.NewItemLocation(1, 1)
    ah:SetPostItem(old)
    for _, opts in ipairs({ { valid = false }, { sellable = false }, { status = "unknown" } }) do
      opts.kind = "commodity"
      ah:SetPostItem(wow.NewItemLocation(3, 1, nil, opts))
      assert.equal(old, ah.ItemSellFrame:GetItem())
      assert.is_nil(ah.CommoditiesSellFrame:GetItem())
      assert.is_false(wow.ahSearchCalls[#wow.ahSearchCalls].placed)
    end
    _G.AuctionHouseMultisellProgressFrame:Show()
    ah:SetPostItem(wow.NewItemLocation(3, 1, nil, { kind = "commodity" }))
    assert.equal(old, ah.ItemSellFrame:GetItem())
    assert.has_error(function() ah:SetPostItem(nil) end)
  end)

  it("hiding the AH clears the token panel too", function()
    ah:SetPostItem(wow.NewItemLocation(1, 1, nil, { kind = "token" }))
    ah:Hide()
    assert.is_nil(token:GetItem())
  end)

  it("the gold box's SetFocus is logged and focuses it", function()
    local box = ah.ItemSellFrame.PriceInput.MoneyInputFrame.GoldBox
    ah:SetDisplayMode("ItemSell")
    box:SetFocus()
    assert.equal("SetFocus", wow.ahSearchCalls[1].method)
    assert.equal(box, wow.ahSearchCalls[1].frame)
    assert.is_true(box:HasFocus())
  end)

  it("GetCursorItem reports the set item; ClearCursor clears it unless told to keep it; both logged", function()
    assert.is_nil(_G.C_Cursor.GetCursorItem())
    local loc = wow.NewItemLocation(1, 1)
    wow.SetCursorItem(loc)
    assert.equal(loc, _G.C_Cursor.GetCursorItem())
    _G.ClearCursor()
    assert.is_nil(_G.C_Cursor.GetCursorItem())
    wow.SetCursorItem(loc)
    wow.clearCursorKeepsItem = true
    _G.ClearCursor()
    assert.equal(loc, _G.C_Cursor.GetCursorItem())
    local methods = {}
    for i, call in ipairs(wow.ahSearchCalls) do methods[i] = call.method end
    assert.same({ "GetCursorItem", "GetCursorItem", "ClearCursor", "GetCursorItem", "ClearCursor", "GetCursorItem" },
      methods)
    wow.cursorItemRaises = true
    assert.has_error(function() _G.C_Cursor.GetCursorItem() end)
  end)

  it("Reset clears the cursor item and its switches", function()
    wow.SetCursorItem(wow.NewItemLocation(1, 1))
    wow.clearCursorKeepsItem, wow.cursorItemRaises = true, true
    wow.LoadAndInit()
    assert.is_nil(wow.cursorItem)
    assert.is_false(wow.clearCursorKeepsItem)
    assert.is_false(wow.cursorItemRaises)
    assert.is_nil(_G.C_Cursor.GetCursorItem())
  end)
end)
