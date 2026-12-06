-- Spec 027 T3: the (X) Quantity prompt and the shared picker on the Auction House Sell tab (both sell
-- panels), with the stub sell panels from tests/wow_stubs.lua (M.MakeSellFrames).
local wow = require("tests.wow_stubs")

describe("AHQuantityPicker on the Sell tab (spec 027 T3)", function()
  local ns, Q, P, ah, buy, panels
  local FOOTERS = {
    commodity = "SofaboundAHQuantityCommoditiesSellPromptFooter",
    item = "SofaboundAHQuantityItemSellPromptFooter",
  }
  local BUY_FOOTER = "SofaboundAHQuantityPromptFooter"
  local ACTION = {
    X = "CLICK SofaboundAHQuantity_X:LeftButton",
    A = "CLICK SofaboundQuantityPicker_A:LeftButton",
    B = "CLICK SofaboundQuantityPicker_B:LeftButton",
  }
  local KINDS = { "commodity", "item" }

  local function Action(key) return _G.GetBindingAction(key, true) end
  local function Footer(kind) return _G[FOOTERS[kind]] end
  local function Poll() wow.RunOnUpdate(0.25) end
  local function Focus() wow.SetGamepadFocus(ah, true) end

  --- Sofabound initialized in gamepad style; `opts.savedVariables` as LoadAddon's.
  local function Init(opts)
    ns = wow.LoadAddon(opts)
    wow.InstallGamepadUI()
    wow.SetInputStyle("Gamepad")
    wow.FireEvent("ADDON_LOADED", wow.ADDON_NAME)
    Q, P = ns.AHQuantityPicker, ns.QuantityPicker
  end

  --- Blizzard_AuctionHouseUI loads with the buy panel and both sell panels; `prepare(ah)` runs first.
  local function LoadAH(prepare)
    ah = wow.MakeAuctionHouse()
    buy = wow.MakeCommoditiesBuyFrame(ah)
    local commodities, items = wow.MakeSellFrames(ah)
    panels = { commodity = commodities, item = items }
    if prepare then prepare(ah) end
    wow.loadedAddOns.Blizzard_AuctionHouseUI = true
    wow.FireEvent("ADDON_LOADED", "Blizzard_AuctionHouseUI")
  end

  --- The player puts `count` (posting `stackCount`) of an item of `kind` on the Sell tab. Blizzard
  --  shows the panel before it sets the item, so the panel's OnShow sees no item yet: the poll then
  --  notices it (run once here).
  local function Sell(kind, count, stackCount)
    local item = wow.SetSellItem(ah, kind, count or 20, nil, stackCount)
    Poll()
    return item
  end

  --- Every prompt condition holds on `kind`'s panel.
  local function Ready(kind, count, stackCount, opts)
    Init(opts)
    LoadAH()
    Focus()
    Sell(kind, count, stackCount)
  end

  local function Box(kind) return panels[kind].QuantityInput end

  local function AssertNoClicks()
    for _, kind in ipairs(KINDS) do
      assert.same({}, panels[kind].postClicks, kind)
      assert.same({}, panels[kind].maxClicks, kind)
    end
  end

  --- `kind`'s prompt is up: enabled, X bound, the other footers hidden.
  local function AssertReady(kind)
    assert.equal(ACTION.X, Action("PAD3"))
    assert.is_true(Footer(kind):IsVisible())
    assert.is_true(Footer(kind).prompts[1].icon.lookEnabled)
    assert.equal(1, Footer(kind).prompts[1].text:GetAlpha())
    for _, other in ipairs(KINDS) do
      if other ~= kind and Footer(other) then assert.is_false(Footer(other):IsShown()) end
    end
    assert.is_false(_G[BUY_FOOTER]:IsShown())
  end

  --- Nothing of this module is bound or shown (the picker included).
  local function AssertIdle()
    for _, action in pairs(ACTION) do
      for _, key in ipairs({ "PAD1", "PAD2", "PAD3" }) do assert.not_equal(action, Action(key)) end
    end
    for _, kind in ipairs(KINDS) do
      if Footer(kind) then assert.is_false(Footer(kind):IsShown(), kind) end
    end
    if _G[BUY_FOOTER] then assert.is_false(_G[BUY_FOOTER]:IsShown()) end
    assert.is_false(Q.IsOpen())
  end

  local function OpenWithX()
    assert.is_true(wow.PressKey("PAD3"))
    assert.is_true(Q.IsOpen())
  end

  local function RecordPauses()
    local calls = {}
    local original = ns.TabSwitch.SetPaused
    ns.TabSwitch.SetPaused = function(key, source, paused)
      calls[#calls + 1] = { key, source, paused }
      return original(key, source, paused)
    end
    return calls
  end

  -------------------------------------------------------------------------
  describe("SellPromptState (pure)", function()
    local function All(overrides)
      local t = { panelVisible = true, hasItem = true, inputShown = true, enabled = true, focused = true,
        inCombat = false, popupShown = false, pickerOpen = false, max = 5 }
      for k, v in pairs(overrides or {}) do t[k] = v end
      return t
    end

    it("is ready only when every condition holds, and never grey", function()
      Init()
      assert.equal("ready", Q.SellPromptState(All()))
      assert.equal("ready", Q.SellPromptState(All({ max = 2 })))
      for key, value in pairs({ panelVisible = false, hasItem = false, inputShown = false, enabled = false,
        focused = false, inCombat = true, popupShown = true, pickerOpen = true, max = 1 }) do
        assert.equal("hidden", Q.SellPromptState(All({ [key] = value })), key)
      end
      for _, max in ipairs({ 0, -3, "5", 0 / 0, true }) do
        assert.equal("hidden", Q.SellPromptState(All({ max = max })), tostring(max))
      end
      assert.equal("hidden", Q.SellPromptState(All({ max = false })))
      assert.equal("hidden", Q.SellPromptState(nil))
      local secret = {}
      _G.issecretvalue = function(v) return v == secret end
      assert.equal("hidden", Q.SellPromptState(All({ max = secret })))
    end)
  end)

  -------------------------------------------------------------------------
  describe("the stub sell panels (checked against the export)", function()
    before_each(function()
      Init()
      LoadAH()
    end)

    it("start hidden; the Sell tab shows the item panel, an item picks its panel", function()
      assert.is_false(panels.commodity:IsShown())
      assert.is_false(panels.item:IsShown())
      ah.Tabs[2]:Click()
      assert.is_true(panels.item:IsVisible())
      assert.is_false(panels.commodity:IsShown())
      Sell("commodity", 5)
      assert.is_true(panels.commodity:IsVisible())
      assert.is_false(panels.item:IsShown())
      assert.equal(2, ah.selectedTab)
      ah.Tabs[1]:Click()
      assert.is_false(panels.commodity:IsVisible())
      ah.Tabs[2]:Click() -- back to the panel with the item
      assert.is_true(panels.commodity:IsVisible())
    end)

    it("SetItem stores a new location, resets the box and shows the input only for a max above 1", function()
      local first = Sell("item", 5)
      assert.equal(first, panels.item:GetItem())
      assert.equal(1, Box("item"):GetQuantity())
      assert.is_true(Box("item"):IsShown())
      local second = Sell("item", 1)
      assert.not_equal(first, second)
      assert.is_false(Box("item"):IsShown())
      Sell("commodity", 8, 3) -- the commodity panel puts the stack's count in the box
      assert.equal(3, Box("commodity"):GetQuantity())
    end)

    it("the input callback clamps to the max and updates deposit, total, Post and Max", function()
      wow.auctionHouseAPIReads = {}
      wow.SetSellItem(ah, "commodity", 10) -- no focus: Sofabound reads nothing either
      wow.TypeSellQuantity(panels.commodity, 25)
      local panel = panels.commodity
      assert.equal(10, Box("commodity"):GetQuantity())
      assert.equal(50, panel.Deposit:GetAmount())
      assert.equal(1000, panel.TotalPrice:GetAmount())
      assert.is_true(panel.PostButton:IsEnabled())
      assert.is_false(Box("commodity").MaxButton:IsEnabled())
      wow.TypeSellQuantity(panel, 4)
      assert.is_true(Box("commodity").MaxButton:IsEnabled())
      panel.money = 0
      wow.TypeSellQuantity(panel, 3)
      assert.is_false(panel.PostButton:IsEnabled())
      assert.same({}, wow.auctionHouseAPIReads)
    end)

    it("Max and Post record their clicks; Max sets the maximum", function()
      Sell("item", 6)
      Box("item").MaxButton:Click()
      assert.equal(6, Box("item"):GetQuantity())
      panels.item.PostButton:Click()
      assert.equal(1, #panels.item.maxClicks)
      assert.equal(1, #panels.item.postClicks)
    end)

    it("popups, the multisell frame and closing the AH", function()
      assert.is_nil(_G.StaticPopup_Visible("AUCTION_HOUSE_POST_WARNING"))
      wow.SetStaticPopupShown("AUCTION_HOUSE_POST_WARNING", true)
      assert.equal("StaticPopup1", _G.StaticPopup_Visible("AUCTION_HOUSE_POST_WARNING"))
      assert.same({ "BUYOUT_AUCTION", "BID_AUCTION", "CANCEL_AUCTION", "AUCTION_HOUSE_POST_WARNING",
        "AUCTION_HOUSE_POST_ERROR" }, _G.AUCTION_HOUSE_STATIC_POPUPS)
      assert.is_false(_G.AuctionHouseMultisellProgressFrame:IsShown())
      _G.AuctionHouseMultisellProgressFrame:Show()
      assert.is_nil(Sell("item", 3)) -- SetPostItem refuses during a multisell
      Sell("commodity", 3)
      _G.AuctionHouseMultisellProgressFrame:Hide()
      Sell("commodity", 3)
      ah:Hide()
      assert.is_nil(panels.commodity:GetItem())
      assert.is_nil(_G.StaticPopup_Visible("AUCTION_HOUSE_POST_WARNING"))
    end)
  end)

  -------------------------------------------------------------------------
  describe("setup", function()
    it("builds one hidden footer per sell panel, inside it, below Post, above the panel and the button", function()
      Init()
      LoadAH()
      assert.equal("done", Q.GetStatus())
      for _, kind in ipairs(KINDS) do
        local footer, panel = Footer(kind), panels[kind]
        assert.is_table(footer, kind)
        assert.equal(panel, footer.parent)
        assert.same({ "TOP", panel.PostButton, "BOTTOM", 0, -16 }, { footer:GetPoint(1) })
        assert.is_nil(footer:GetPoint(2))
        assert.is_true(footer:GetFrameLevel() > panel:GetFrameLevel())
        assert.is_true(footer:GetFrameLevel() > panel.PostButton:GetFrameLevel())
        assert.is_false(footer:IsShown())
        assert.is_false(footer:IsMouseEnabled())
      end
      AssertIdle()
      AssertNoClicks()
    end)

    it("hooks only OnShow and OnHide on the sell panels", function()
      local hooked = {}
      Init()
      LoadAH(function(frame)
        for _, key in ipairs({ "CommoditiesSellFrame", "ItemSellFrame" }) do
          local panel = frame[key]
          local original = panel.HookScript
          panel.HookScript = function(self, name, fn)
            hooked[#hooked + 1] = key .. ":" .. name
            return original(self, name, fn)
          end
        end
      end)
      table.sort(hooked)
      assert.same({ "CommoditiesSellFrame:OnHide", "CommoditiesSellFrame:OnShow", "ItemSellFrame:OnHide",
        "ItemSellFrame:OnShow" }, hooked)
    end)

    --- The buy panel still works: X opens, A applies.
    local function AssertBuyWorks()
      wow.SelectCommodity(ah, 2589, 30)
      wow.SetCommoditySupply(ah, 20, 30)
      wow.FireCommodityResults(ah, "received")
      Poll()
      assert.equal(ACTION.X, Action("PAD3"))
      assert.is_true(_G[BUY_FOOTER]:IsVisible())
      OpenWithX()
      P.StepBy(2)
      wow.PressKey("PAD1")
      assert.equal(3, buy.BuyDisplay.QuantityInput:GetQuantity())
    end

    --- Sets `object[key]` to `value` and returns a function that puts the old value back. The stub's
    --  own helpers need the pieces, so tests break them only while Sofabound sets up.
    local function Break(object, key, value)
      local old = rawget(object, key)
      object[key] = value
      return function() object[key] = old end
    end

    local wholeSellOff = {
      ["no GetAvailablePostCount"] = function()
        local fns = wow.auctionHouseFunctions
        return Break(_G, "C_AuctionHouse", { MakeItemKey = fns.MakeItemKey, HasSearchResults = fns.HasSearchResults,
          GetCommoditySearchResultsQuantity = fns.GetCommoditySearchResultsQuantity })
      end,
      ["no popup list"] = function() return Break(_G, "AUCTION_HOUSE_STATIC_POPUPS", nil) end,
      ["a popup list that isn't a table"] = function()
        return Break(_G, "AUCTION_HOUSE_STATIC_POPUPS", "BID_AUCTION")
      end,
      ["no StaticPopup_Visible"] = function() return Break(_G, "StaticPopup_Visible", nil) end,
      ["no multisell frame"] = function() return Break(_G, "AuctionHouseMultisellProgressFrame", nil) end,
      ["a multisell frame without IsShown"] = function()
        return Break(_G.AuctionHouseMultisellProgressFrame, "IsShown", "no")
      end,
      ["no sell panels"] = function(frame)
        local a, b = Break(frame, "CommoditiesSellFrame", nil), Break(frame, "ItemSellFrame", nil)
        return function() a() b() end
      end,
    }
    for what, breakIt in pairs(wholeSellOff) do
      it("with " .. what .. " the sell part stays off quietly and the buy part works", function()
        Init()
        local restore
        assert.has_no.errors(function() LoadAH(function(frame) restore = breakIt(frame) end) end)
        restore()
        assert.equal("done", Q.GetStatus())
        for _, kind in ipairs(KINDS) do assert.is_nil(Footer(kind), kind) end
        Focus()
        assert.has_no.errors(function()
          Sell("commodity", 20)
          Poll()
          wow.FireEvent("BAG_UPDATE_DELAYED")
          wow.PressKey("PAD3")
        end)
        assert.is_false(Q.IsOpen())
        AssertIdle()
        ah.Tabs[1]:Click()
        AssertBuyWorks()
        assert.same({}, wow.errors)
      end)
    end

    local onePanelOff = {
      ["no QuantityInput"] = function(panel) return Break(panel, "QuantityInput", nil) end,
      ["a QuantityInput without IsShown"] = function(panel) return Break(panel.QuantityInput, "IsShown", 1) end,
      ["no input box"] = function(panel) return Break(panel.QuantityInput, "InputBox", nil) end,
      ["no input box callback getter"] = function(panel)
        return Break(panel.QuantityInput.InputBox, "GetInputChangedCallback", nil)
      end,
      ["no Post button"] = function(panel) return Break(panel, "PostButton", nil) end,
      ["a Post button that isn't a frame"] = function(panel) return Break(panel, "PostButton", {}) end,
      ["no GetItem"] = function(panel) return Break(panel, "GetItem", nil) end,
      ["no HookScript"] = function(panel) return Break(panel, "HookScript", "none") end,
      ["a raising frame level"] = function(panel)
        return Break(panel, "GetFrameLevel", function() error("boom") end)
      end,
      ["a raising HookScript"] = function(panel)
        return Break(panel, "HookScript", function() error("boom") end)
      end,
    }
    for what, breakIt in pairs(onePanelOff) do
      for _, broken in ipairs(KINDS) do
        local working = broken == "commodity" and "item" or "commodity"
        it("with " .. what .. " on the " .. broken .. " panel, that panel is skipped and the other works", function()
          Init()
          local key = broken == "commodity" and "CommoditiesSellFrame" or "ItemSellFrame"
          local restore
          assert.has_no.errors(function() LoadAH(function(frame) restore = breakIt(frame[key]) end) end)
          restore()
          assert.equal("done", Q.GetStatus())
          Focus()
          Sell(broken, 20)
          assert.not_equal(ACTION.X, Action("PAD3"))
          assert.is_false(wow.PressKey("PAD3"))
          assert.is_false(Q.IsOpen())
          if Footer(broken) then assert.is_false(Footer(broken):IsVisible()) end
          Sell(working, 20)
          AssertReady(working)
          OpenWithX()
          wow.PressKey("PADRSHOULDER")
          wow.PressKey("PAD1")
          assert.equal(working == "commodity" and 20 or 11, Box(working):GetQuantity())
          assert.same({}, wow.errors)
        end)
      end
    end

    it("the sell reads disappearing after setup hide the prompt and close the picker, quietly", function()
      for _, gone in ipairs({ "AUCTION_HOUSE_STATIC_POPUPS", "StaticPopup_Visible",
        "AuctionHouseMultisellProgressFrame", "C_AuctionHouse" }) do
        Ready("item", 20)
        OpenWithX()
        _G[gone] = nil
        Poll()
        assert.is_false(Q.IsOpen(), gone)
        AssertIdle()
        assert.same({}, wow.errors)
      end
    end)
  end)

  -------------------------------------------------------------------------
  describe("the (X) Quantity prompt (AC5)", function()
    for _, kind in ipairs(KINDS) do
      it("shows on the " .. kind .. " panel when every condition holds, below Post, X bound", function()
        Ready(kind)
        AssertReady(kind)
        assert.equal("Quantity", Footer(kind).prompts[1].text:GetText())
        assert.is_true(Footer(kind):IsVisible())
        AssertNoClicks()
        assert.same({}, wow.blocked)
      end)
    end

    it("uses Blizzard's quantity label", function()
      Init()
      _G.AUCTION_HOUSE_QUANTITY_LABEL = "Menge"
      LoadAH()
      Focus()
      Sell("item", 5)
      assert.equal("Menge", Footer("item").prompts[1].text:GetText())
    end)

    it("is hidden on the Sell tab with no item, and shows once an item is put there (the poll)", function()
      Init()
      LoadAH()
      Focus()
      ah.Tabs[2]:Click()
      assert.is_true(panels.item:IsVisible())
      Poll()
      AssertIdle()
      -- An item set on the shown panel without a show or hide: the poll notices it.
      panels.item:SetItem(wow.NewItemLocation(1, 9))
      Poll()
      AssertReady("item")
    end)

    it("is hidden when the item can be posted only once (Blizzard hides the quantity input)", function()
      for _, kind in ipairs(KINDS) do
        Ready(kind, 1)
        assert.is_false(Box(kind):IsShown())
        AssertIdle()
      end
    end)

    local secret = {}
    local badMax = {
      ["1"] = function() return 1 end,
      ["0"] = function() return 0 end,
      ["nil"] = function() return nil end,
      ["a secret"] = function() return secret end,
      ["a string"] = function() return "20" end,
      ["NaN"] = function() return 0 / 0 end,
      ["a raising read"] = function() error("boom") end,
    }
    for what, answer in pairs(badMax) do
      it("is hidden when the maximum is " .. what .. ", and back once it's a number of 2 or more", function()
        for _, kind in ipairs(KINDS) do
          Ready(kind)
          AssertReady(kind)
          _G.issecretvalue = function(v) return v == secret end
          wow.auctionHouseFunctions.GetAvailablePostCount = answer
          Poll()
          AssertIdle()
          wow.PressKey("PAD3")
          assert.is_false(Q.IsOpen(), kind)
          wow.auctionHouseFunctions.GetAvailablePostCount = function() return 2 end
          Poll()
          AssertReady(kind)
          assert.same({}, wow.errors)
        end
      end)
    end

    for _, popup in ipairs({ "BUYOUT_AUCTION", "BID_AUCTION", "CANCEL_AUCTION", "AUCTION_HOUSE_POST_WARNING",
      "AUCTION_HOUSE_POST_ERROR" }) do
      it("is hidden while the AH popup " .. popup .. " is shown, and back after", function()
        Ready("commodity")
        wow.SetStaticPopupShown(popup, true)
        Poll()
        AssertIdle()
        wow.SetStaticPopupShown(popup, false)
        Poll()
        AssertReady("commodity")
      end)
    end

    it("is hidden while the multisell progress frame is shown, and back after", function()
      Ready("item")
      _G.AuctionHouseMultisellProgressFrame:Show()
      Poll()
      AssertIdle()
      _G.AuctionHouseMultisellProgressFrame:Hide()
      Poll()
      AssertReady("item")
    end)

    it("counts a raising popup reader as a popup shown", function()
      Ready("item")
      _G.StaticPopup_Visible = function() error("boom") end
      Poll()
      AssertIdle()
      assert.same({}, wow.errors)
    end)

    it("is hidden without focus, and back with it (an event)", function()
      Ready("item")
      wow.SetGamepadFocus(nil, false)
      AssertIdle()
      Focus()
      AssertReady("item")
    end)

    it("is hidden in mouse mode, and back with the controller", function()
      Ready("commodity")
      wow.SetInputStyle("Mkb")
      wow.FireEvent("GAME_PAD_ACTIVE_CHANGED", false)
      AssertIdle()
      wow.SetInputStyle("Gamepad")
      wow.FireEvent("GAME_PAD_ACTIVE_CHANGED", true)
      AssertReady("commodity")
    end)

    it("is hidden with the setting off, also when saved off", function()
      Ready("item")
      ns.db.ahQuantityPicker.enabled = false
      Q.SettingsChanged()
      AssertIdle()
      Ready("item", 20, nil, { savedVariables = { SofaboundDB = { ahQuantityPicker = { enabled = false } } } })
      Poll()
      AssertIdle()
    end)

    it("binds and shows nothing in combat, and catches up after", function()
      Init()
      LoadAH()
      Focus()
      wow.FireEvent("PLAYER_REGEN_DISABLED")
      wow.inCombat = true
      local mark = #wow.overrideCalls
      Sell("commodity", 20)
      Poll()
      Q.SettingsChanged()
      wow.FireEvent("BAG_UPDATE_DELAYED")
      wow.PressKey("PAD3")
      assert.equal(mark, #wow.overrideCalls)
      AssertIdle()
      wow.inCombat = false
      wow.FireEvent("PLAYER_REGEN_ENABLED")
      AssertReady("commodity")
      assert.same({}, wow.blocked)
    end)

    it("is hidden while the ring editor is shown, and back once it closes", function()
      Ready("item")
      local editorUp = true
      ns.RingEditor.IsShown = function() return editorUp end
      Poll()
      assert.is_false(Footer("item"):IsShown())
      wow.PressKey("PAD3")
      assert.is_false(Q.IsOpen())
      editorUp = false
      Poll()
      AssertReady("item")
    end)

    it("is hidden while the picker is open", function()
      Ready("commodity")
      OpenWithX()
      assert.is_false(Footer("commodity"):IsShown())
      assert.not_equal(ACTION.X, Action("PAD3"))
    end)

    it("is hidden while a buy panel and a sell panel are both shown (none preferred)", function()
      Ready("commodity")
      buy:Show()
      assert.is_true(buy:IsVisible())
      AssertIdle()
      buy:Hide()
      AssertReady("commodity")
    end)

    it("reads GetAvailablePostCount only when every other condition holds", function()
      Init()
      LoadAH()
      wow.auctionHouseAPIReads = {}
      local function Reads()
        local n = 0
        for _, key in ipairs(wow.auctionHouseAPIReads) do
          if key == "GetAvailablePostCount" then n = n + 1 end
        end
        return n
      end
      Sell("item", 20) -- no focus
      Poll()
      Focus()
      assert.is_true(Reads() > 0)
      local steps = {
        function() wow.SetGamepadFocus(nil, false) end,
        function() wow.SetInputStyle("Mkb") wow.FireEvent("GAME_PAD_ACTIVE_CHANGED", false) end,
        function() ns.db.ahQuantityPicker.enabled = false Q.SettingsChanged() end,
        function() wow.SetStaticPopupShown("AUCTION_HOUSE_POST_ERROR", true) end,
        function() _G.AuctionHouseMultisellProgressFrame:Show() end,
        function() ns.RingEditor.IsShown = function() return true end end,
        function() panels.item:SetItem(nil) end,
        function() Box("item"):Hide() end,
        function() buy:Show() end,
        function() wow.FireEvent("PLAYER_REGEN_DISABLED") end,
      }
      for i, step in ipairs(steps) do
        Ready("item")
        step()
        wow.auctionHouseAPIReads = {}
        Poll()
        wow.FireEvent("BAG_UPDATE_DELAYED")
        Q.SettingsChanged()
        assert.equal(0, Reads(), "step " .. i)
      end
      for _, key in ipairs(wow.auctionHouseAPIReads) do assert.equal("GetAvailablePostCount", key) end
    end)
  end)

  -------------------------------------------------------------------------
  describe("X opens the picker (AC6)", function()
    for _, kind in ipairs(KINDS) do
      it("on the " .. kind .. " panel: above the box, at the box's value, max = the post count", function()
        Ready(kind, 30)
        wow.TypeSellQuantity(panels[kind], 7)
        OpenWithX()
        assert.equal(7, P.GetValue())
        assert.equal(30, P.GetMax())
        assert.same({ "BOTTOMLEFT", Box(kind).InputBox, "TOPLEFT", 0, 0 }, { P.GetFrame():GetPoint(1) })
        assert.equal(ACTION.A, Action("PAD1"))
        assert.equal(ACTION.B, Action("PAD2"))
        assert.not_equal(ACTION.X, Action("PAD3"))
        assert.is_false(Footer(kind):IsShown())
        assert.is_false(wow.PressKey("PAD3"))
        AssertNoClicks()
      end)
    end

    it("starts at 1 for an empty box (0)", function()
      Ready("item", 9)
      Box("item").InputBox:SetText("")
      assert.equal(0, Box("item"):GetQuantity())
      OpenWithX()
      assert.equal(1, P.GetValue())
    end)

    it("starts at the maximum when the box shows more (the bags changed)", function()
      Ready("commodity", 20)
      wow.TypeSellQuantity(panels.commodity, 15)
      wow.SetSellCount(panels.commodity, 6)
      OpenWithX()
      assert.equal(6, P.GetMax())
      assert.equal(6, P.GetValue())
      assert.equal(15, Box("commodity"):GetQuantity())
    end)

    it("with a maximum of 2 steps once each way and the arrows disable at the ends", function()
      Ready("item", 2)
      OpenWithX()
      assert.equal(1, P.GetValue())
      wow.PressKey("PADDRIGHT")
      assert.equal(2, P.GetValue())
      wow.PressKey("PADDRIGHT")
      assert.equal(2, P.GetValue())
      assert.is_false(P.GetFrame().rightArrow:IsEnabled())
      wow.PressKey("PADDLEFT")
      wow.PressKey("PADDLEFT")
      assert.equal(1, P.GetValue())
      assert.is_false(P.GetFrame().leftArrow:IsEnabled())
      wow.PressKey("PADDRIGHT")
      wow.PressKey("PAD1")
      assert.equal(2, Box("item"):GetQuantity())
    end)

    it("a key acts only on a release whose press it got", function()
      Ready("item")
      wow.ReleaseKey("PAD3")
      assert.is_false(Q.IsOpen())
    end)
  end)

  -------------------------------------------------------------------------
  describe("A applies, B cancels (AC7)", function()
    for _, kind in ipairs(KINDS) do
      it("A on the " .. kind .. " panel applies as typed and closes; Post and Max are never clicked", function()
        Ready(kind, 12, 12)
        local panel = panels[kind]
        wow.TypeSellQuantity(panel, 3)
        OpenWithX()
        P.StepBy(4)
        assert.is_true(wow.PressKey("PAD1"))
        assert.is_false(Q.IsOpen())
        assert.equal(7, Box(kind):GetQuantity())
        assert.equal(35, panel.Deposit:GetAmount())
        assert.equal(700, panel.TotalPrice:GetAmount())
        assert.is_true(panel.PostButton:IsEnabled())
        assert.is_true(Box(kind).MaxButton:IsEnabled())
        AssertReady(kind)
        -- Up to the maximum: Blizzard's Max button disables, as typing would.
        OpenWithX()
        wow.PressKey("PADRSHOULDER")
        wow.PressKey("PAD1")
        assert.equal(12, Box(kind):GetQuantity())
        assert.is_false(Box(kind).MaxButton:IsEnabled())
        AssertNoClicks()
        assert.same({}, wow.blocked)
        assert.same({}, wow.errors)
      end)

      it("B and the mouse Cancel on the " .. kind .. " panel change nothing", function()
        Ready(kind, 12)
        local panel = panels[kind]
        wow.TypeSellQuantity(panel, 2)
        local before = { Box(kind):GetQuantity(), panel.Deposit:GetAmount(), panel.TotalPrice:GetAmount() }
        OpenWithX()
        P.StepBy(5)
        assert.is_true(wow.PressKey("PAD2"))
        assert.is_false(Q.IsOpen())
        OpenWithX()
        P.StepBy(3)
        P.GetFrame().cancelButton:Click()
        assert.is_false(Q.IsOpen())
        assert.same(before, { Box(kind):GetQuantity(), panel.Deposit:GetAmount(), panel.TotalPrice:GetAmount() })
        AssertReady(kind)
        AssertNoClicks()
      end)
    end

    it("the mouse Okay applies too", function()
      Ready("item", 10)
      OpenWithX()
      P.StepBy(2)
      P.GetFrame().okayButton:Click()
      assert.equal(3, Box("item"):GetQuantity())
      AssertReady("item")
    end)

    it("Okay in combat lockdown applies nothing", function()
      Ready("commodity", 10, 4)
      OpenWithX()
      P.StepBy(3)
      wow.inCombat = true
      P.GetFrame().okayButton:Click()
      wow.PressKey("PAD1")
      assert.equal(4, Box("commodity"):GetQuantity())
      assert.same({}, wow.blocked)
    end)

    it("an Okay that can't apply leaves the picker open until a close path runs", function()
      Ready("item", 10)
      OpenWithX()
      Box("item").InputBox:SetInputChangedCallback(nil)
      wow.PressKey("PAD1")
      assert.is_true(Q.IsOpen())
      assert.equal(1, Box("item"):GetQuantity())
      ah.Tabs[1]:Click()
      assert.is_false(Q.IsOpen())
    end)

    it("an Okay right after the item changed, before any re-check, applies nothing", function()
      Ready("item", 10)
      OpenWithX()
      P.StepBy(4)
      -- A different item put straight on the shown panel (no show/hide, no poll yet).
      panels.item:SetItem(wow.NewItemLocation(5, 10))
      wow.PressKey("PAD1")
      assert.equal(1, Box("item"):GetQuantity())
      Poll()
      assert.is_false(Q.IsOpen())
    end)
  end)

  -------------------------------------------------------------------------
  describe("closes as Cancel (AC9)", function()
    local openedItem

    local function OpenStepped(kind)
      Ready(kind, 20, 3)
      wow.TypeSellQuantity(panels[kind], 3)
      openedItem = panels[kind]:GetItem()
      OpenWithX()
      P.StepBy(6)
    end

    --- Closed with nothing applied: the box still shows 3 while the panel holds the same item (a new
    --  item resets the box itself, as Blizzard's SetItem does). In lockdown QuantityPicker's keys stay
    --  until combat ends, doing nothing.
    local function AssertClosedUnchanged(kind)
      assert.is_false(Q.IsOpen())
      assert.is_false(P.IsOpen())
      if panels[kind]:GetItem() == openedItem then assert.equal(3, Box(kind):GetQuantity()) end
      if not wow.inCombat then
        assert.not_equal(ACTION.A, Action("PAD1"))
        assert.not_equal(ACTION.B, Action("PAD2"))
      end
      wow.PressKey("PAD1")
      if panels[kind]:GetItem() == openedItem then assert.equal(3, Box(kind):GetQuantity()) end
      assert.is_false(ns.TabSwitch.IsPaused("AuctionHouse"))
      AssertNoClicks()
    end

    local paths = {
      ["the tab changes to Buy"] = function() ah.Tabs[1]:Click() end,
      ["the AH closes"] = function() ah:Hide() end,
      ["the item is removed"] = function(kind) panels[kind]:SetItem(nil) Poll() end,
      ["a different item is set"] = function(kind) Sell(kind, 20, 3) end,
      ["the same item is put back (a new location)"] = function(kind)
        panels[kind]:SetItem(wow.NewItemLocation(2589, 20, 3))
        Poll()
      end,
      ["the maximum drops below 1 (poll)"] = function(kind) wow.SetSellCount(panels[kind], 0) Poll() end,
      ["the maximum drops below 1 (BAG_UPDATE_DELAYED)"] = function(kind)
        wow.SetSellCount(panels[kind], 0)
        wow.FireEvent("BAG_UPDATE_DELAYED")
      end,
      ["the maximum becomes unreadable"] = function()
        wow.auctionHouseFunctions.GetAvailablePostCount = function() error("boom") end
        Poll()
      end,
      ["the post warning shows"] = function()
        wow.SetStaticPopupShown("AUCTION_HOUSE_POST_WARNING", true)
        Poll()
      end,
      ["the multisell frame shows"] = function() _G.AuctionHouseMultisellProgressFrame:Show() Poll() end,
      ["the quantity input hides"] = function(kind) Box(kind):Hide() Poll() end,
      ["focus is lost"] = function() wow.SetGamepadFocus(nil, false) end,
      ["mouse mode starts"] = function()
        wow.SetInputStyle("Mkb")
        wow.FireEvent("GAME_PAD_ACTIVE_CHANGED", false)
      end,
      ["combat starts"] = function() wow.FireEvent("PLAYER_REGEN_DISABLED") end,
      ["combat starts in lockdown"] = function()
        wow.inCombat = true
        wow.FireEvent("PLAYER_REGEN_DISABLED")
      end,
      ["the setting is turned off"] = function()
        ns.db.ahQuantityPicker.enabled = false
        Q.SettingsChanged()
      end,
      ["the ring editor opens"] = function()
        ns.RingEditor.IsShown = function() return true end
        Poll()
      end,
      ["a buy panel shows too"] = function() buy:Show() end,
      ["the other sell panel shows too"] = function(kind)
        panels[kind == "item" and "commodity" or "item"]:Show()
      end,
    }
    for what, closeIt in pairs(paths) do
      for _, kind in ipairs(KINDS) do
        it("on the " .. kind .. " panel when " .. what, function()
          OpenStepped(kind)
          local calls = RecordPauses()
          closeIt(kind)
          AssertClosedUnchanged(kind)
          assert.same({ { "AuctionHouse", "AHQuantityPicker", false } }, calls)
          assert.same({}, wow.blocked)
          assert.same({}, wow.errors)
        end)
      end
    end

    it("switching to Buy and back: the picker stays closed and each panel's prompt follows", function()
      Init()
      LoadAH()
      Focus()
      wow.SelectCommodity(ah, 2589, 30)
      wow.SetCommoditySupply(ah, 20, 30)
      wow.FireCommodityResults(ah, "received")
      Poll()
      assert.is_true(_G[BUY_FOOTER]:IsVisible())
      Sell("commodity", 20)
      AssertReady("commodity")
      OpenWithX()
      ah.Tabs[1]:Click()
      assert.is_false(Q.IsOpen())
      ah.Tabs[2]:Click()
      assert.is_false(Q.IsOpen())
      AssertReady("commodity")
    end)

    it("a maximum that drops but stays at 1 or more clamps (poll and BAG_UPDATE_DELAYED)", function()
      for _, kind in ipairs(KINDS) do
        Ready(kind, 20)
        wow.TypeSellQuantity(panels[kind], 15)
        OpenWithX()
        wow.SetSellCount(panels[kind], 10)
        Poll()
        assert.is_true(Q.IsOpen())
        assert.equal(10, P.GetMax())
        assert.equal(10, P.GetValue())
        wow.SetSellCount(panels[kind], 1)
        wow.FireEvent("BAG_UPDATE_DELAYED")
        assert.is_true(Q.IsOpen())
        assert.equal(1, P.GetMax())
        assert.equal(1, P.GetValue())
        wow.SetSellCount(panels[kind], 30)
        Poll()
        assert.equal(30, P.GetMax())
        assert.equal(1, P.GetValue())
        assert.equal(15, Box(kind):GetQuantity())
      end
    end)

    it("pauses the bumpers once per open and lifts them once per close", function()
      Ready("item", 20)
      local calls = RecordPauses()
      OpenWithX()
      Poll()
      wow.PressKey("PADRSHOULDER")
      wow.PressKey("PAD1")
      OpenWithX()
      wow.PressKey("PAD2")
      local on, off = { "AuctionHouse", "AHQuantityPicker", true }, { "AuctionHouse", "AHQuantityPicker", false }
      assert.same({ on, off, on, off }, calls)
    end)

    it("IsOpen stays true for the sell panel's picker (StickScrollWindows asks it)", function()
      Ready("commodity")
      OpenWithX()
      assert.is_true(ns.AHQuantityPicker.IsOpen())
      wow.PressKey("PAD2")
      assert.is_false(ns.AHQuantityPicker.IsOpen())
    end)
  end)

  -------------------------------------------------------------------------
  describe("the setting (AC11)", function()
    it("off closes an open sell picker and hides both panels' prompts; on brings the shown one back", function()
      Ready("item", 20)
      wow.TypeSellQuantity(panels.item, 2)
      OpenWithX()
      P.StepBy(5)
      ns.db.ahQuantityPicker.enabled = false
      Q.SettingsChanged()
      assert.is_false(Q.IsOpen())
      assert.equal(2, Box("item"):GetQuantity())
      AssertIdle()
      Sell("commodity", 20)
      Poll()
      AssertIdle()
      ns.db.ahQuantityPicker.enabled = true
      Q.SettingsChanged()
      AssertReady("commodity")
    end)

    it("off in combat lockdown still closes the sell picker", function()
      Ready("commodity")
      OpenWithX()
      wow.inCombat = true
      ns.db.ahQuantityPicker.enabled = false
      Q.SettingsChanged()
      assert.is_false(Q.IsOpen())
      assert.same({}, wow.blocked)
    end)
  end)

  -------------------------------------------------------------------------
  describe("another caller's picker (spec 027 T2 nit N2)", function()
    it("hides the sell prompt and X while it's open, never closes or follows it, and comes back after", function()
      Ready("item", 20)
      local anchor = _G.CreateFrame("Frame", nil, _G.UIParent)
      local closes = 0
      assert.is_true(P.Open({ anchor = anchor, value = 2, max = 5, onClose = function() closes = closes + 1 end }))
      Poll()
      assert.is_false(Q.IsOpen())
      assert.is_false(Footer("item"):IsShown())
      assert.not_equal(ACTION.X, Action("PAD3"))
      wow.SetSellCount(panels.item, 3)
      wow.SetStaticPopupShown("AUCTION_HOUSE_POST_WARNING", true)
      Poll()
      assert.is_true(P.IsOpen())
      assert.equal(5, P.GetMax())
      assert.equal(0, closes)
      wow.SetStaticPopupShown("AUCTION_HOUSE_POST_WARNING", false)
      P.Close()
      assert.equal(1, closes)
      Poll()
      AssertReady("item")
    end)
  end)
end)
