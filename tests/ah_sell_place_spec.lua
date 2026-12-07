local wow = require("tests.wow_stubs")

-- Spec 029 T1: place the cursor item on the AH Sell tab when the Sell tab gets controller focus.
describe("AHSellPlace (spec 029 T1)", function()
  local ns, P, ah, bags, token, validCalls, validAnswer, prints

  local function Frame() wow.RunOnUpdate(0) end
  local function Poll() wow.RunOnUpdate(0.25) end

  --- The methods in the shared log, in order, without the cursor reads.
  local function Methods()
    local list = {}
    for _, call in ipairs(wow.ahSearchCalls) do
      if call.method ~= "GetCursorItem" then list[#list + 1] = call.method end
    end
    return list
  end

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
    prints = {}
    ns.Print = function(msg) prints[#prints + 1] = msg end
  end

  --- The sellability answer the fake C_AuctionHouse gives; every call is logged with its argument count.
  local function InstallValidCheck()
    validCalls, validAnswer = {}, true
    wow.auctionHouseFunctions.IsSellItemValid = function(...)
      local call = { method = "IsSellItemValid", n = select("#", ...), arg = (...) }
      validCalls[#validCalls + 1] = call
      wow.ahSearchCalls[#wow.ahSearchCalls + 1] = call
      if validAnswer == "raise" then error("IsSellItemValid raised for the test") end
      return validAnswer
    end
  end

  --- The fake AH (Buy tab) with the sell panels and placement pieces; `prepare(ah)` runs before
  --  Blizzard_AuctionHouseUI's ADDON_LOADED.
  local function MakeAH(prepare)
    ah = wow.MakeAuctionHouse()
    wow.MakeSellFrames(ah)
    token = wow.MakeSellPlacement(ah)
    InstallValidCheck()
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

  local function AssertPlacedOnce(loc)
    local posts = CallsOf("SetPostItem")
    assert.equal(1, #posts)
    assert.is_true(rawequal(loc, posts[1].arg))
    assert.equal(1, Count("ClearCursor"))
    assert.equal(1, #validCalls)
  end

  local function AssertNothing(sellCheck)
    assert.equal(0, Count("SetPostItem"))
    assert.equal(0, Count("ClearCursor"))
    assert.equal(0, Count("SetTargetButtonForFrame"))
    if not sellCheck then assert.equal(0, #validCalls) end
    assert.same({}, wow.blocked)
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
      local loc = Item("item")
      wow.SetCursorItem(loc)
      ReturnToAH()
      assert.equal(loc, ah.ItemSellFrame:GetItem())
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

    it("setting up while already on Sell with focus and an item places nothing (not a transition)", function()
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
      ["the AH's SetPostItem"] = function(a) a.SetPostItem = nil end,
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
      local loc = Item("commodity")
      wow.SetCursorItem(loc)
      ReturnToAH()
      assert.equal(loc, ah.CommoditiesSellFrame:GetItem())
      assert.equal(Gold(ah.CommoditiesSellFrame), _G.SmartNavigation:GetCurrentButton())
    end)
  end)

  describe("AC1: each transition places once", function()
    it("RT back to the AH on Sell: placed on the next frame, never inside the focus callback", function()
      local loc = Item("commodity")
      InBagsOnSell(loc)
      FocusAH()
      assert.same({}, wow.ahSearchCalls) -- nothing inside the callback
      Frame()
      assert.same({ "IsSellItemValid", "SetPostItem", "ClearCursor", "SetTargetButtonForFrame",
        "SetTargetButtonForFrame" }, Methods())
      AssertPlacedOnce(loc)
      assert.equal(loc, ah.CommoditiesSellFrame:GetItem())
      assert.is_nil(wow.cursorItem)
      Poll()
      Frame()
      AssertPlacedOnce(loc)
      assert.same({}, wow.errors)
      assert.same({}, wow.blocked)
    end)

    it("the Sell tab shown while the AH has focus: placed on the next frame, not inside the hooks", function()
      Ready()
      local loc = Item("item")
      wow.SetCursorItem(loc)
      wow.ahSearchCalls = {}
      SellTab()
      assert.same({}, wow.ahSearchCalls) -- the panels' OnShow and the tab only marked dirty
      Frame()
      AssertPlacedOnce(loc)
      assert.equal(loc, ah.ItemSellFrame:GetItem())
      Poll()
      AssertPlacedOnce(loc)
    end)

    it("the AH gaining focus by another route with Sell showing", function()
      local loc = Item("commodity")
      InBagsOnSell(loc)
      wow.SetGamepadFocus(ah, false) -- the UI unfocused, then the AH focused
      Frame()
      wow.SetGamepadFocus(ah, true)
      assert.same({}, wow.ahSearchCalls)
      Frame()
      AssertPlacedOnce(loc)
    end)

    it("the poll alone catches a focus change with no event", function()
      local loc = Item("commodity")
      InBagsOnSell(loc)
      local manager = _G.GamepadMode.FrameControlsManager
      manager.focusedFrame, manager.isUIFocused = ah, true
      wow.RunOnUpdate(0.1)
      assert.same({}, wow.ahSearchCalls)
      wow.RunOnUpdate(0.15)
      AssertPlacedOnce(loc)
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
      { "the multisell frame shown", function() _G.AuctionHouseMultisellProgressFrame:Show() end },
      { "a failing popup read", function() _G.StaticPopup_Visible = function() error("read failed") end end },
      { "the popup list missing", function() _G.AUCTION_HOUSE_STATIC_POPUPS = nil end },
      { "the quantity picker open (a non-AH caller)", function()
        assert.is_true(ns.QuantityPicker.Open({ max = 5, value = 1, anchor = _G.UIParent }))
      end },
      { "a raising quantity picker read", function() ns.QuantityPicker.IsOpen = function() error("x") end end },
      { "the ring editor shown", function() ns.RingEditor.IsShown = function() return true end end },
      { "no cursor item", function() wow.SetCursorItem(nil) end },
      { "a failing cursor read", function() wow.cursorItemRaises = true end },
      { "no C_Cursor", function() _G.C_Cursor = nil end },
    }
    for _, case in ipairs(cases) do
      it("places nothing with " .. case[1], function()
        InBagsOnSell()
        case[2]()
        wow.ahSearchCalls = {}
        ReturnToAH()
        AssertNothing()
        if case[1] ~= "no cursor item" then assert.is_not_nil(wow.cursorItem) end -- still on the cursor
        assert.same({}, wow.errors)
      end)
    end

    it("places nothing when the Sell tab shows without AH focus", function()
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

  describe("AC2: no repeats while the conditions stay true", function()
    it("later polls, events, cursor changes and the panels' show/hide call nothing more", function()
      local loc = Item("commodity")
      InBagsOnSell(loc)
      ReturnToAH()
      AssertPlacedOnce(loc)
      wow.SetCursorItem(Item("item"))
      for _ = 1, 3 do Poll() end
      wow.FireEvent("CURSOR_CHANGED")
      wow.FireEvent("GAME_PAD_ACTIVE_CHANGED", true)
      _G.EventRegistry:TriggerEvent("Gamepad.RefreshFrameFocus")
      ah.CommoditiesSellFrame:Hide()
      Frame()
      ah.CommoditiesSellFrame:Show()
      Frame()
      Poll()
      AssertPlacedOnce(loc)
      assert.equal(2, Count("SetTargetButtonForFrame"))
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

    it("focus lost and regained places again", function()
      local first = Item("commodity")
      InBagsOnSell(first)
      ReturnToAH()
      AssertPlacedOnce(first)
      FocusBags()
      Frame()
      assert.is_false(P.IsOnSell())
      local second = Item("item")
      wow.SetCursorItem(second)
      ReturnToAH()
      local posts = CallsOf("SetPostItem")
      assert.equal(2, #posts)
      assert.equal(second, posts[2].arg)
      assert.equal(second, ah.ItemSellFrame:GetItem())
      assert.equal(2, #validCalls)
    end)

    it("tab away and back places again", function()
      local first = Item("commodity")
      InBagsOnSell(first)
      ReturnToAH()
      ah.Tabs[1]:Click()
      Frame()
      local second = Item("commodity")
      wow.SetCursorItem(second)
      SellTab()
      Frame()
      local posts = CallsOf("SetPostItem")
      assert.equal(2, #posts)
      assert.equal(second, posts[2].arg)
      assert.equal(second, ah.CommoditiesSellFrame:GetItem())
    end)
  end)

  describe("AC3: the cursor to the gold box", function()
    for _, case in ipairs({ { "commodity", "CommoditiesSellFrame" }, { "item", "ItemSellFrame" } }) do
      it("after a " .. case[1] .. " placement: the gold box, then nil, after ClearCursor; no SetFocus", function()
        InBagsOnSell(Item(case[1]))
        ReturnToAH()
        local panel = ah[case[2]]
        local targets = CallsOf("SetTargetButtonForFrame")
        assert.equal(2, #targets)
        assert.equal(ah, targets[1].frame)
        assert.equal(Gold(panel), targets[1].button)
        assert.equal(ah, targets[2].frame)
        assert.is_nil(targets[2].button)
        assert.is_nil(targets[1].refused)
        assert.same({ "IsSellItemValid", "SetPostItem", "ClearCursor", "SetTargetButtonForFrame",
          "SetTargetButtonForFrame" }, Methods())
        assert.equal(0, Count("SetFocus"))
        assert.is_false(Gold(panel):HasFocus())
        assert.equal(Gold(panel), _G.SmartNavigation:GetCurrentButton())
        assert.is_nil(wow.GetSmartNavigationPanel(ah).targetButton)
      end)
    end

    it("a WoW Token: placed in the token panel, the cursor isn't moved", function()
      local loc = Item("token")
      InBagsOnSell(loc)
      ReturnToAH()
      AssertPlacedOnce(loc)
      assert.equal(loc, token:GetItem())
      assert.is_true(token:IsShown())
      assert.equal(0, Count("SetTargetButtonForFrame"))
    end)

    it("SetPostItem bailing (no item data): no ClearCursor, no move, the item stays on the cursor", function()
      local loc = Item("commodity", { status = "unknown" })
      InBagsOnSell(loc)
      ReturnToAH()
      assert.equal(1, Count("SetPostItem"))
      assert.equal(0, Count("ClearCursor"))
      assert.equal(0, Count("SetTargetButtonForFrame"))
      assert.equal(loc, wow.cursorItem)
    end)

    it("SetPostItem bailing with an older item still in the slot: not counted as placed", function()
      local first = Item("item")
      InBagsOnSell(first)
      ReturnToAH()
      assert.equal(first, ah.ItemSellFrame:GetItem())
      FocusBags()
      Frame()
      local second = Item("item", { status = "unknown" })
      wow.SetCursorItem(second)
      wow.ahSearchCalls = {}
      ReturnToAH()
      assert.equal(1, Count("SetPostItem"))
      assert.equal(first, ah.ItemSellFrame:GetItem())
      assert.equal(0, Count("ClearCursor"))
      assert.equal(0, Count("SetTargetButtonForFrame"))
      assert.equal(second, wow.cursorItem)
    end)

    it("the cursor not clear after ClearCursor: no move", function()
      local loc = Item("commodity")
      InBagsOnSell(loc)
      wow.clearCursorKeepsItem = true
      ReturnToAH()
      assert.equal(1, Count("ClearCursor"))
      assert.equal(0, Count("SetTargetButtonForFrame"))
    end)

    it("no SmartNavigation: placing still works and nothing raises", function()
      local loc = Item("commodity")
      InBagsOnSell(loc)
      _G.SmartNavigation = nil
      ReturnToAH()
      AssertPlacedOnce(loc)
      assert.equal(loc, ah.CommoditiesSellFrame:GetItem())
      assert.same({}, wow.errors)
    end)
  end)

  describe("AC4: an item that can't be sold", function()
    it("one check with exactly the item, then nothing, no message; a new transition checks again", function()
      local loc = Item("item", { sellable = false })
      InBagsOnSell(loc)
      validAnswer = false
      wow.chat = {}
      ReturnToAH()
      assert.equal(1, #validCalls)
      assert.equal(1, validCalls[1].n)
      assert.is_true(rawequal(loc, validCalls[1].arg))
      AssertNothing(true)
      assert.equal(loc, wow.cursorItem)
      assert.same({}, prints)
      assert.same({}, wow.chat)
      Poll()
      Frame()
      wow.FireEvent("CURSOR_CHANGED")
      Poll()
      assert.equal(1, #validCalls)
      FocusBags()
      Frame()
      ReturnToAH()
      assert.equal(2, #validCalls)
      AssertNothing(true)
    end)

    for _, answer in ipairs({ "raise", "nil" }) do
      it("a sellability check that returns " .. answer .. " counts as false, no error", function()
        InBagsOnSell()
        validAnswer = answer == "raise" and "raise" or nil
        ReturnToAH()
        assert.equal(1, #validCalls)
        AssertNothing(true)
        assert.same({}, wow.errors)
      end)
    end

    it("reads only IsSellItemValid from the AH API, and nothing at all without a cursor item", function()
      InBagsOnSell()
      wow.SetCursorItem(nil)
      wow.auctionHouseAPIReads = {}
      ReturnToAH()
      assert.same({}, wow.auctionHouseAPIReads)
      FocusBags()
      Frame()
      wow.SetCursorItem(Item("commodity"))
      ReturnToAH()
      assert.same({ "IsSellItemValid" }, wow.auctionHouseAPIReads)
    end)
  end)

  describe("AC5 (module part): the setting", function()
    it("off stops placement at once; on again: the next transition places", function()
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
      local loc = Item("commodity")
      wow.SetCursorItem(loc)
      ReturnToAH()
      AssertPlacedOnce(loc)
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
    it("nothing placed and no cursor call in combat, through polls and events; onSell still tracked", function()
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
    it("hiding the AH stops the OnUpdate and resets onSell; reopening on Buy places nothing", function()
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
