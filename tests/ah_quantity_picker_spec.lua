local wow = require("tests.wow_stubs")

describe("AHQuantityPicker (spec 020 T1)", function()
  local ns

  local function Chat()
    return table.concat(wow.chat, "\n")
  end

  --- AH with the buy panel showing item 2589, results loaded: `supply` units at 30 copper.
  local function Panel(supply)
    local ah = wow.MakeAuctionHouse()
    local panel = wow.MakeCommoditiesBuyFrame(ah)
    wow.SelectCommodity(ah, 2589, 30)
    wow.SetCommoditySupply(ah, supply or 20, 30)
    wow.FireCommodityResults(ah, "received")
    return ah, panel
  end

  local function State(panel)
    local d = panel.BuyDisplay
    return { d.QuantityInput:GetQuantity(), d.UnitPrice:GetAmount(), d.TotalPrice:GetAmount(),
      panel.ItemList.quantitySelected, d.BuyButton:IsEnabled() }
  end

  before_each(function()
    ns = wow.LoadAndInit()
  end)

  it("loads in TOC order right after AHBuyConfirm and before Settings", function()
    local pos = {}
    for i, f in ipairs(wow.TocFiles()) do pos[f] = i end
    assert.equal(pos["AHBuyConfirm.lua"] + 1, pos["AHQuantityPicker.lua"])
    assert.is_true(pos["AHQuantityPicker.lua"] < pos["Settings.lua"])
  end)

  describe("defaults and IsEnabled", function()
    it("merges { enabled = true } for a new user and keeps an existing choice", function()
      assert.same({ enabled = true }, ns.db.ahQuantityPicker)
      ns = wow.LoadAndInit({ savedVariables = { SofaboundDB = { ahQuantityPicker = { enabled = false } } } })
      assert.is_false(ns.db.ahQuantityPicker.enabled)
      assert.is_false(ns.AHQuantityPicker.IsEnabled())
    end)

    it("is true before init and when the table is missing or wrong", function()
      ns = wow.LoadAddon()
      assert.is_true(ns.AHQuantityPicker.IsEnabled())
      ns = wow.LoadAndInit()
      ns.db.ahQuantityPicker = "nonsense"
      assert.is_true(ns.AHQuantityPicker.IsEnabled())
      ns.db.ahQuantityPicker = nil
      assert.is_true(ns.AHQuantityPicker.IsEnabled())
    end)

    it("reads the setting at call time", function()
      ns.db.ahQuantityPicker.enabled = false
      assert.is_false(ns.AHQuantityPicker.IsEnabled())
      ns.db.ahQuantityPicker.enabled = true
      assert.is_true(ns.AHQuantityPicker.IsEnabled())
    end)
  end)

  describe("Resolve (AC17 part)", function()
    it("returns the panel, display, input and box", function()
      local _, panel = Panel()
      local p, d, i, b = ns.AHQuantityPicker.Resolve()
      assert.equal(panel, p)
      assert.equal(panel.BuyDisplay, d)
      assert.equal(panel.BuyDisplay.QuantityInput, i)
      assert.equal(panel.BuyDisplay.QuantityInput.InputBox, b)
    end)

    it("is nil without the AH, the panel, the display, the input or the box", function()
      assert.is_nil(ns.AHQuantityPicker.Resolve())
      local ah = wow.MakeAuctionHouse()
      assert.is_nil(ns.AHQuantityPicker.Resolve())
      local panel = wow.MakeCommoditiesBuyFrame(ah)
      local input = panel.BuyDisplay.QuantityInput
      input.InputBox.GetInputChangedCallback = nil
      assert.is_nil(ns.AHQuantityPicker.Resolve())
      input.InputBox = nil
      assert.is_nil(ns.AHQuantityPicker.Resolve())
      input.SetQuantity = nil
      assert.is_nil(ns.AHQuantityPicker.Resolve())
      panel.BuyDisplay.QuantityInput = nil
      assert.is_nil(ns.AHQuantityPicker.Resolve())
      panel.BuyDisplay = nil
      assert.is_nil(ns.AHQuantityPicker.Resolve())
      ah.CommoditiesBuyFrame = "nonsense"
      assert.is_nil(ns.AHQuantityPicker.Resolve())
    end)

    it("is nil, not an error, when reading the AH raises", function()
      _G.AuctionHouseFrame = setmetatable({}, { __index = function() error("boom") end })
      assert.has_no.errors(function() assert.is_nil(ns.AHQuantityPicker.Resolve()) end)
    end)
  end)

  describe("ApplyQuantity (AC12 apply part)", function()
    it("leaves the box at 7 with the same display, list and Buy state as typing 7", function()
      local ah, panel = Panel()
      wow.TypeCommodityQuantity(ah, 7)
      local typed = State(panel)
      assert.same({ 7, 30, 210, 7, true }, typed)
      wow.TypeCommodityQuantity(ah, 1)
      assert.is_true(ns.AHQuantityPicker.ApplyQuantity(7))
      assert.same(typed, State(panel))
    end)

    it("is capped at the supply by Blizzard's own path, as typing is", function()
      local _, panel = Panel(5)
      assert.is_true(ns.AHQuantityPicker.ApplyQuantity(9))
      assert.same({ 5, 30, 150, 9, true }, State(panel))
    end)

    it("is false and changes nothing for a bad amount", function()
      local _, panel = Panel()
      local before = State(panel)
      for _, n in ipairs({ 0, -1, 2.5, "3", 100000000, 0 / 0, math.huge, {} }) do
        assert.is_false(ns.AHQuantityPicker.ApplyQuantity(n))
      end
      assert.is_false(ns.AHQuantityPicker.ApplyQuantity(nil))
      assert.same(before, State(panel))
    end)

    it("is false, no error, and changes nothing without ns.QuantityPicker (spec 027 T2)", function()
      local _, panel = Panel()
      local before = State(panel)
      ns.QuantityPicker = nil
      assert.has_no.errors(function() assert.is_false(ns.AHQuantityPicker.ApplyQuantity(7)) end)
      ns.QuantityPicker = { IsValidQuantity = function() error("boom") end }
      assert.has_no.errors(function() assert.is_false(ns.AHQuantityPicker.ApplyQuantity(7)) end)
      assert.same(before, State(panel))
    end)

    it("is false for a secret amount", function()
      Panel()
      local secret = {}
      _G.issecretvalue = function(v) return v == secret end
      assert.is_false(ns.AHQuantityPicker.ApplyQuantity(secret))
    end)

    it("is false and changes nothing in combat (flag or lockdown)", function()
      local _, panel = Panel()
      local before = State(panel)
      wow.FireEvent("PLAYER_REGEN_DISABLED")
      assert.is_false(ns.AHQuantityPicker.ApplyQuantity(7))
      wow.FireEvent("PLAYER_REGEN_ENABLED")
      wow.inCombat = true
      assert.is_false(ns.AHQuantityPicker.ApplyQuantity(7))
      assert.same(before, State(panel))
      wow.inCombat = false
      assert.is_true(ns.AHQuantityPicker.ApplyQuantity(7))
    end)

    it("is false when the panel is hidden", function()
      local ah, panel = Panel()
      ah.Tabs[1]:Click()
      assert.is_false(ns.AHQuantityPicker.ApplyQuantity(7))
      assert.equal(1, panel.BuyDisplay.QuantityInput:GetQuantity())
    end)

    it("is false, no error, without a panel, input or callback; the box isn't touched without a callback", function()
      assert.is_false(ns.AHQuantityPicker.ApplyQuantity(7))
      local _, panel = Panel()
      local box = panel.BuyDisplay.QuantityInput.InputBox
      box:SetInputChangedCallback(nil)
      assert.is_false(ns.AHQuantityPicker.ApplyQuantity(7))
      assert.equal(1, box:GetNumber())
      panel.BuyDisplay.QuantityInput = nil
      assert.is_false(ns.AHQuantityPicker.ApplyQuantity(7))
    end)

    it("is false, not an error, when Blizzard's side raises", function()
      local _, panel = Panel()
      panel.BuyDisplay.QuantityInput.InputBox:SetInputChangedCallback(function() error("boom") end)
      assert.has_no.errors(function() assert.is_false(ns.AHQuantityPicker.ApplyQuantity(7)) end)
    end)

    it("assigns nothing on Blizzard's frames and never calls the AH callback registry itself", function()
      local ah, panel = Panel()
      local function Keys(t)
        local keys = {}
        for k in pairs(t) do keys[#keys + 1] = tostring(k) end
        table.sort(keys)
        return keys
      end
      local input = panel.BuyDisplay.QuantityInput
      local before = { Keys(ah), Keys(panel), Keys(input), Keys(input.InputBox) }
      local triggers, original = 0, ah.TriggerEvent
      ah.TriggerEvent = function(...) triggers = triggers + 1; return original(...) end
      assert.is_true(ns.AHQuantityPicker.ApplyQuantity(4))
      -- One trigger: the box's own callback (Blizzard's closure), not Sofabound.
      assert.equal(1, triggers)
      assert.same(before, { Keys(ah), Keys(panel), Keys(input), Keys(input.InputBox) })
    end)
  end)

  describe("the spec 020 spike command is gone (T7, AC18)", function()
    it("isn't in the help list and does nothing", function()
      local _, panel = Panel()
      wow.chat = {}
      _G.SlashCmdList.SOFABOUND("help")
      assert.is_nil(Chat():find("ahqty", 1, true))
      _G.SlashCmdList.SOFABOUND("ahqty 3")
      assert.equal(1, panel.BuyDisplay.QuantityInput:GetQuantity())
      assert.is_nil(ns.AHQuantityPicker.SpikeCommand)
    end)

    it("isn't named in any addon file (static)", function()
      for _, file in ipairs(wow.TocFiles()) do
        local f = assert(io.open("Sofabound/" .. file, "r"))
        local text = f:read("*a")
        f:close()
        assert.is_nil(text:lower():find("ahqty", 1, true), file)
      end
    end)
  end)

  it("reads no C_AuctionHouse key, with or without the panel", function()
    wow.MakeAuctionHouse()
    ns.AHQuantityPicker.ApplyQuantity(3)
    ns.AHQuantityPicker.Resolve()
    assert.same({}, wow.auctionHouseAPIReads)
    Panel()
    assert.is_true(ns.AHQuantityPicker.ApplyQuantity(3))
    assert.same({}, wow.auctionHouseAPIReads)
  end)
end)

---------------------------------------------------------------------------
-- Spec 020 T6: the setting, the (X) Quantity prompt, X/A/B and the auto-close paths
---------------------------------------------------------------------------
-- Spec 027 T2: the picker is QuantityPicker's (ns.QuantityPicker, here P); its key buttons are
-- SofaboundQuantityPicker_*. Q (ns.AHQuantityPicker) keeps the prompt, X and IsOpen.
describe("AHQuantityPicker prompt and bindings (spec 020 T6)", function()
  local ns, Q, P, ah, panel
  local PROMPT_FOOTER = "SofaboundAHQuantityPromptFooter"
  local ACTION = {
    X = "CLICK SofaboundAHQuantity_X:LeftButton",
    A = "CLICK SofaboundQuantityPicker_A:LeftButton",
    B = "CLICK SofaboundQuantityPicker_B:LeftButton",
  }
  local BUY_A, BUY_B = "CLICK SofaboundAHBuyConfirmA:LeftButton", "CLICK SofaboundAHBuyConfirmB:LeftButton"

  local function Action(key) return _G.GetBindingAction(key, true) end
  local function Footer() return _G[PROMPT_FOOTER] end
  local function PromptIcon() return Footer().prompts[1].icon end
  local function PromptText() return Footer().prompts[1].text end
  local function Box() return panel.BuyDisplay.QuantityInput end
  local function Poll() wow.RunOnUpdate(0.25) end

  --- The owner frame whose override binds `key` to `button`, or nil.
  local function OwnerOf(key, button)
    for owner, keys in pairs(wow.overrideBindings) do
      if keys[key] and keys[key].button == button then return owner end
    end
    return nil
  end

  --- Sofabound initialized in gamepad style; `opts.savedVariables` as LoadAddon's.
  local function Init(opts)
    ns = wow.LoadAddon(opts)
    wow.InstallGamepadUI()
    wow.SetInputStyle("Gamepad")
    wow.FireEvent("ADDON_LOADED", wow.ADDON_NAME)
    Q, P = ns.AHQuantityPicker, ns.QuantityPicker
  end

  --- Blizzard_AuctionHouseUI loads with the commodity buy panel; `prepare(ah, panel)` runs first.
  local function LoadAH(prepare)
    ah = wow.MakeAuctionHouse()
    panel = wow.MakeCommoditiesBuyFrame(ah)
    if prepare then prepare(ah, panel) end
    wow.loadedAddOns.Blizzard_AuctionHouseUI = true
    wow.FireEvent("ADDON_LOADED", "Blizzard_AuctionHouseUI")
  end

  local function Focus() wow.SetGamepadFocus(ah, true) end

  --- The buy panel shows item 2589 and its results arrive (`supply` units at 30 copper). The
  --  results event reaches Sofabound before Blizzard's display sets its field, so the poll runs
  --  once to catch up (see "grey until Blizzard's own results flag is set").
  local function ShowItem(supply)
    wow.SelectCommodity(ah, 2589, 30)
    wow.SetCommoditySupply(ah, supply or 20, 30)
    wow.FireCommodityResults(ah, "received")
    Poll()
  end

  --- Every prompt condition holds.
  local function Ready(supply, opts)
    Init(opts)
    LoadAH()
    Focus()
    ShowItem(supply)
  end

  local function AssertReady()
    assert.equal(ACTION.X, Action("PAD3"))
    assert.is_true(Footer():IsVisible())
    assert.is_true(PromptIcon().lookEnabled)
    assert.equal(1, PromptText():GetAlpha())
  end

  local function AssertGrey()
    assert.equal(ACTION.X, Action("PAD3"))
    assert.is_true(Footer():IsVisible())
    assert.is_false(PromptIcon().lookEnabled)
    assert.equal(0.5, PromptText():GetAlpha())
  end

  --- Nothing of this module is bound or shown (the picker included).
  local function AssertIdle()
    for _, action in pairs(ACTION) do
      for _, key in ipairs({ "PAD1", "PAD2", "PAD3" }) do assert.not_equal(action, Action(key)) end
    end
    if Footer() then assert.is_false(Footer():IsShown()) end
    assert.is_false(Q.IsOpen())
  end

  local function AssertPickerBound()
    assert.is_true(Q.IsOpen())
    assert.equal(ACTION.A, Action("PAD1"))
    assert.equal(ACTION.B, Action("PAD2"))
    assert.not_equal(ACTION.X, Action("PAD3"))
    assert.is_false(Footer():IsShown())
  end

  local function OpenWithX()
    assert.is_true(wow.PressKey("PAD3"))
    assert.is_true(Q.IsOpen())
  end

  describe("PromptState (pure)", function()
    local NONE = {} -- stands for nil in a case table

    local function S(over)
      local s = { panelVisible = true, enabled = true, focused = true, inCombat = false, dialogShown = false,
        pickerOpen = false, loaded = true, supply = 20 }
      for k, v in pairs(over or {}) do
        if v == NONE then s[k] = nil else s[k] = v end
      end
      return s
    end

    it("follows every condition", function()
      local secret = {}
      _G.issecretvalue = function(v) return v == secret end
      local cases = {
        { {}, "ready" },
        { { supply = 1 }, "ready" },
        { { loaded = false }, "grey" },
        { { loaded = false, supply = 0 }, "grey" },
        { { supply = NONE }, "grey" },
        { { loaded = NONE }, "grey" },
        { { supply = "20" }, "grey" },
        { { supply = secret }, "grey" },
        { { supply = 0 / 0 }, "grey" },
        { { supply = 0 }, "hidden" },
        { { supply = -5 }, "hidden" },
        { { supply = 0.5 }, "hidden" },
        { { panelVisible = false }, "hidden" },
        { { enabled = false }, "hidden" },
        { { focused = false }, "hidden" },
        { { inCombat = true }, "hidden" },
        { { dialogShown = true }, "hidden" },
        { { pickerOpen = true }, "hidden" },
        { { loaded = false, dialogShown = true }, "hidden" },
        { { loaded = false, focused = false }, "hidden" },
        { { panelVisible = 1 }, "hidden" },
      }
      for i, case in ipairs(cases) do
        assert.equal(case[2], ns.AHQuantityPicker.PromptState(S(case[1])), "case " .. i)
      end
      assert.equal("hidden", ns.AHQuantityPicker.PromptState(nil))
      assert.equal("hidden", ns.AHQuantityPicker.PromptState({}))
    end)

    before_each(function() ns = wow.LoadAddon() end)
  end)

  describe("setup", function()
    it("sets up on ADDON_LOADED: a named 1x1 X button, the hidden prompt footer below Buy, nothing bound",
      function()
      Init()
      assert.is_nil(Q.GetStatus())
      LoadAH()
      assert.equal("done", Q.GetStatus())
      local x = _G.SofaboundAHQuantity_X
      assert.is_table(x)
      assert.equal("Button", x.frameType)
      assert.same({ 1, 1 }, { x:GetSize() })
      assert.equal(0, x:GetAlpha())
      assert.is_false(x:IsMouseEnabled())
      assert.same({ "AnyDown", "AnyUp" }, x.registeredClicks)
      assert.is_false(x:IsProtected())
      local footer = Footer()
      assert.equal(panel, footer.parent)
      local button = panel.BuyDisplay.BuyButton
      assert.same({ "TOP", button, "BOTTOM", 0, -16 }, { footer:GetPoint(1) })
      assert.is_nil(footer:GetPoint(2))
      assert.is_true(footer:GetFrameLevel() > panel.BuyDisplay:GetFrameLevel())
      assert.is_true(footer:GetFrameLevel() > button:GetFrameLevel())
      assert.is_false(footer:IsShown())
      AssertIdle()
      assert.same({}, wow.blocked)
    end)

    it("makes none of spec 020's old picker buttons or picker footer (spec 027 T2)", function()
      Ready()
      wow.PressKey("PAD3")
      assert.is_true(Q.IsOpen())
      for _, suffix in ipairs({ "A", "B", "Left", "Right", "LB", "RB" }) do
        assert.is_nil(_G["SofaboundAHQuantity_" .. suffix], suffix)
        assert.is_table(_G["SofaboundQuantityPicker_" .. suffix], suffix)
      end
      assert.is_nil(_G.SofaboundAHQuantityFooter)
      assert.is_table(_G.SofaboundQuantityPickerFooter)
      for _, removed in ipairs({ "Open", "Close", "Confirm", "StepBy", "SetMax", "GetValue", "GetMax", "GetFrame",
        "Clamp", "Step", "StartValue", "ArrowStates", "HoldStep", "NormalizeMax", "IsValidQuantity" }) do
        assert.is_nil(Q[removed], removed)
      end
    end)

    it("anchors the prompt footer inside the panel when the Buy button is missing", function()
      Init()
      LoadAH(function(_, p) p.BuyDisplay.BuyButton = nil end)
      assert.equal("done", Q.GetStatus())
      local footer = Footer()
      assert.equal(panel, footer.parent)
      assert.same({ "BOTTOM", panel.BuyDisplay, "BOTTOM", 0, 16 }, { footer:GetPoint(1) })
      assert.is_nil(footer:GetPoint(2))
      assert.is_true(footer:GetFrameLevel() > panel.BuyDisplay:GetFrameLevel())
      assert.same({}, wow.errors)
    end)

    for what, breakIt in pairs({
      ["not a frame"] = function(_, p) p.BuyDisplay.BuyButton = "Buy" end,
      ["without GetFrameLevel"] = function(_, p) p.BuyDisplay.BuyButton = {} end,
    }) do
      it("falls back inside the panel when the Buy button is " .. what, function()
        Init()
        LoadAH(breakIt)
        assert.equal("done", Q.GetStatus())
        assert.same({ "BOTTOM", panel.BuyDisplay, "BOTTOM", 0, 16 }, { Footer():GetPoint(1) })
        assert.same({}, wow.errors)
      end)
    end

    it("raises the prompt footer above a Buy button with a high frame level", function()
      Init()
      LoadAH(function(_, p) p.BuyDisplay.BuyButton:SetFrameLevel(40) end)
      assert.equal(41, Footer():GetFrameLevel())
    end)

    it("still sets up when the Buy button's frame level raises", function()
      Init()
      LoadAH(function(_, p) p.BuyDisplay.BuyButton.GetFrameLevel = function() error("boom") end end)
      assert.equal("done", Q.GetStatus())
      local footer = Footer()
      assert.same({ "TOP", panel.BuyDisplay.BuyButton, "BOTTOM", 0, -16 }, { footer:GetPoint(1) })
      assert.is_true(footer:GetFrameLevel() > panel.BuyDisplay:GetFrameLevel())
    end)

    it("sets up at init when the AH is already loaded", function()
      ns = wow.LoadAddon()
      wow.InstallGamepadUI()
      ah = wow.MakeAuctionHouse()
      panel = wow.MakeCommoditiesBuyFrame(ah)
      wow.loadedAddOns.Blizzard_AuctionHouseUI = true
      wow.FireEvent("ADDON_LOADED", wow.ADDON_NAME)
      assert.equal("done", ns.AHQuantityPicker.GetStatus())
    end)

    it("ADDON_LOADED in combat waits for PLAYER_REGEN_ENABLED", function()
      Init()
      wow.FireEvent("PLAYER_REGEN_DISABLED")
      wow.inCombat = true
      LoadAH()
      assert.is_nil(Q.GetStatus())
      assert.is_nil(_G.SofaboundAHQuantity_X)
      wow.inCombat = false
      wow.FireEvent("PLAYER_REGEN_ENABLED")
      assert.equal("done", Q.GetStatus())
    end)

    local missing = {
      ["no buy panel (spec 006's fake AH)"] = function(frame) frame.CommoditiesBuyFrame = nil end,
      ["no quantity input"] = function(_, p) p.BuyDisplay.QuantityInput = nil end,
      ["no input box callback getter"] = function(_, p)
        p.BuyDisplay.QuantityInput.InputBox.GetInputChangedCallback = nil
      end,
      ["no display item"] = function(_, p) p.BuyDisplay.GetItemID = nil end,
      ["no Buy dialog"] = function(frame) frame.BuyDialog = nil end,
      ["no Auction House API"] = function() _G.C_AuctionHouse = nil end,
      ["an Auction House API without the results read"] = function()
        _G.C_AuctionHouse = { MakeItemKey = function() end, HasSearchResults = function() end }
      end,
      ["no SetOverrideBindingClick"] = function() _G.SetOverrideBindingClick = nil end,
      ["no ClearOverrideBindings"] = function() _G.ClearOverrideBindings = nil end,
      ["an AH frame that raises"] = function(frame)
        setmetatable(frame, { __index = function(_, k) if k == "BuyDialog" then error("boom") end end })
        frame.BuyDialog = nil
      end,
    }
    for what, breakIt in pairs(missing) do
      it("skips quietly with " .. what .. " (AC17)", function()
        Init()
        assert.has_no.errors(function() LoadAH(breakIt) end)
        assert.equal("skipped", Q.GetStatus())
        assert.is_nil(_G.SofaboundAHQuantity_X)
        assert.is_nil(Footer())
        assert.has_no.errors(function()
          Focus()
          Q.SettingsChanged()
          wow.FireEvent("PLAYER_REGEN_DISABLED")
          wow.FireEvent("PLAYER_REGEN_ENABLED")
        end)
        assert.same({}, wow.errors)
      end)
    end

    it("without a buy panel nothing is read from the Auction House API", function()
      Init()
      LoadAH(function(frame) frame.CommoditiesBuyFrame = nil end)
      assert.same({}, wow.auctionHouseAPIReads)
    end)
  end)

  describe("the (X) Quantity prompt (AC9)", function()
    it("shows enabled with X bound when every condition holds, below the panel", function()
      Ready()
      AssertReady()
      assert.equal("Quantity", PromptText():GetText())
      assert.is_false(Q.IsOpen())
    end)

    it("takes its label from Blizzard's quantity label when it exists", function()
      Init()
      _G.AUCTION_HOUSE_QUANTITY_LABEL = "Menge"
      LoadAH()
      Focus()
      ShowItem()
      assert.equal("Menge", PromptText():GetText())
    end)

    it("is grey until Blizzard's own results flag is set, and X then does nothing", function()
      Init()
      LoadAH()
      Focus()
      wow.SelectCommodity(ah, 2589, 30)
      AssertGrey()
      assert.is_true(wow.PressKey("PAD3")) -- swallowed by the no-op
      assert.is_false(Q.IsOpen())
      wow.SetCommoditySupply(ah, 20, 30)
      wow.FireCommodityResults(ah, "received") -- reaches Sofabound before Blizzard's display
      AssertGrey()
      Poll()
      AssertReady()
    end)

    it("is grey while the results aren't for this item (HasSearchResults false)", function()
      Ready()
      panel.searchResults = false
      Poll()
      AssertGrey()
    end)

    it("is grey when the supply is unknown: nil, secret, a string, or a raising read", function()
      local secret = {}
      for _, answer in ipairs({ "nil", "secret", "string", "raise" }) do
        Ready()
        _G.issecretvalue = function(v) return v == secret end
        wow.auctionHouseFunctions.GetCommoditySearchResultsQuantity = function()
          if answer == "raise" then error("boom") end
          if answer == "secret" then return secret end
          if answer == "string" then return "20" end
          return nil
        end
        Poll()
        AssertGrey()
        wow.PressKey("PAD3")
        assert.is_false(Q.IsOpen(), answer)
      end
    end)

    it("is hidden with zero supply, and returns when supply arrives", function()
      Ready(0)
      AssertIdle()
      wow.SetCommoditySupply(ah, 4, 30)
      wow.FireCommodityResults(ah, "updated")
      AssertReady()
    end)

    it("is hidden while the Buy dialog is shown, then returns", function()
      Ready()
      panel.BuyDisplay.BuyButton:Click()
      assert.is_true(ah.BuyDialog:IsShown())
      AssertIdle()
      assert.equal(BUY_A, Action("PAD1"))
      ah.BuyDialog:Hide()
      AssertReady()
    end)

    it("is hidden with the setting off and back when it's on again", function()
      Ready()
      ns.db.ahQuantityPicker.enabled = false
      Q.SettingsChanged()
      AssertIdle()
      ns.db.ahQuantityPicker.enabled = true
      Q.SettingsChanged()
      AssertReady()
    end)

    it("starts hidden with a saved false", function()
      Ready(20, { savedVariables = { SofaboundDB = { ahQuantityPicker = { enabled = false } } } })
      AssertIdle()
    end)

    it("is hidden without controller focus and in mouse mode", function()
      Ready()
      wow.SetGamepadFocus(nil, false)
      AssertIdle()
      Focus()
      AssertReady()
      wow.SetInputStyle("Mkb")
      wow.FireEvent("GAME_PAD_ACTIVE_CHANGED", false)
      AssertIdle()
      wow.SetInputStyle("Gamepad")
      wow.FireEvent("GAME_PAD_ACTIVE_CHANGED", true)
      AssertReady()
    end)

    it("is hidden when the panel hides (back to browse) and the AH closes", function()
      Ready()
      ah.Tabs[1]:Click()
      AssertIdle()
      ShowItem()
      AssertReady()
      ah:Hide()
      AssertIdle()
    end)

    it("reads the Auction House API only when every other condition holds", function()
      Init()
      LoadAH()
      wow.auctionHouseAPIReads = {}
      wow.SelectCommodity(ah, 2589, 30) -- no focus yet
      wow.SetCommoditySupply(ah, 20, 30)
      wow.FireCommodityResults(ah, "received")
      Poll()
      assert.same({}, wow.auctionHouseAPIReads)
      Focus()
      Poll()
      local allowed = { MakeItemKey = true, HasSearchResults = true, GetCommoditySearchResultsQuantity = true }
      assert.is_true(#wow.auctionHouseAPIReads > 0)
      for _, key in ipairs(wow.auctionHouseAPIReads) do assert.is_true(allowed[key], key) end
    end)
  end)

  describe("combat", function()
    it("unbinds and hides at PLAYER_REGEN_DISABLED, binds nothing in combat, catches up after", function()
      Ready()
      wow.FireEvent("PLAYER_REGEN_DISABLED")
      wow.inCombat = true
      AssertIdle()
      local mark = #wow.overrideCalls
      wow.FireCommodityResults(ah, "updated")
      Focus()
      Q.SettingsChanged()
      Poll()
      wow.PressKey("PAD3")
      assert.equal(mark, #wow.overrideCalls)
      assert.is_false(Footer():IsShown())
      assert.is_false(Q.IsOpen())
      wow.inCombat = false
      wow.FireEvent("PLAYER_REGEN_ENABLED")
      AssertReady()
      assert.same({}, wow.blocked)
    end)

    it("combat starting in lockdown: the picker closes, keys stay until after combat, nothing blocked", function()
      Ready()
      OpenWithX()
      P.StepBy(4)
      wow.inCombat = true
      wow.FireEvent("PLAYER_REGEN_DISABLED")
      assert.is_false(Q.IsOpen())
      assert.equal(1, Box():GetQuantity())
      assert.same({}, wow.blocked)
      wow.PressKey("PAD1") -- still ours, does nothing
      assert.equal(1, Box():GetQuantity())
      assert.is_false(Q.IsOpen())
      wow.inCombat = false
      wow.FireEvent("PLAYER_REGEN_ENABLED")
      AssertReady()
      assert.same({}, wow.blocked)
    end)
  end)

  -- Spec 020 T5's buy-panel picker tests, now through X and QuantityPicker (spec 027 T2). The picker's
  -- own maths, look, mouse and API tests are in quantity_picker_spec.lua.
  describe("the buy panel's picker (spec 020 T5, on QuantityPicker)", function()
    local function State()
      local d = panel.BuyDisplay
      return { d.QuantityInput:GetQuantity(), d.UnitPrice:GetAmount(), d.TotalPrice:GetAmount(),
        panel.ItemList.quantitySelected, d.BuyButton:IsEnabled() }
    end

    local function Click(button)
      button.scripts.OnClick(button, "LeftButton", false)
    end

    it("X opens QuantityPicker's popup (stack split look) above the buy panel's quantity box", function()
      Ready()
      OpenWithX()
      assert.is_true(P.IsOpen())
      local f = P.GetFrame()
      assert.same({ 172, 96 }, { f:GetSize() })
      assert.equal("Interface\\MoneyFrame\\UI-MoneyFrame", f.background:GetTexture())
      assert.same({ "BOTTOMLEFT", Box().InputBox, "TOPLEFT", 0, 0 }, { f:GetPoint(1) })
      assert.equal(1, f:GetNumPoints())
    end)

    it("starts at the box's amount clamped to 1...max; an empty or unreadable box gives 1", function()
      Ready(5)
      wow.TypeCommodityQuantity(ah, 3)
      OpenWithX()
      assert.equal(3, P.GetValue())
      assert.equal(5, P.GetMax())
      assert.equal("3", P.GetFrame().amount:GetText())
      P.Close()
      Box().InputBox:SetNumber(9) -- above the supply (Blizzard caps it only for typed input)
      OpenWithX()
      assert.equal(5, P.GetValue())
      P.Close()
      Box().InputBox:SetText("")
      assert.equal(0, Box():GetQuantity())
      OpenWithX()
      assert.equal(1, P.GetValue())
      P.Close()
      local secret = 3
      _G.issecretvalue = function(v) return v == secret end
      wow.TypeCommodityQuantity(ah, 3)
      OpenWithX()
      assert.equal(1, P.GetValue()) -- an unreadable box counts as empty
    end)

    it("the mouse Okay applies the amount as typed (box, price, total, list) and closes", function()
      Ready()
      wow.TypeCommodityQuantity(ah, 6)
      local typed = State()
      wow.TypeCommodityQuantity(ah, 4)
      OpenWithX()
      Click(P.GetFrame().rightArrow)
      Click(P.GetFrame().rightArrow)
      Click(P.GetFrame().okayButton)
      assert.is_false(Q.IsOpen())
      assert.is_false(P.GetFrame():IsShown())
      assert.same(typed, State())
      assert.same({ 6, 30, 180, 6, true }, typed)
    end)

    it("the mouse Cancel closes and leaves the box unchanged", function()
      Ready()
      wow.TypeCommodityQuantity(ah, 4)
      local before = State()
      OpenWithX()
      Click(P.GetFrame().rightArrow)
      Click(P.GetFrame().cancelButton)
      assert.is_false(Q.IsOpen())
      assert.same(before, State())
      assert.is_nil(P.GetValue())
    end)

    it("there is no mouse way to open it: nothing is built until X", function()
      Ready()
      assert.is_nil(P.GetFrame())
      assert.is_false(Q.IsOpen())
    end)

    it("stepping, the arrows and a lower maximum read no C_AuctionHouse key", function()
      Ready()
      OpenWithX()
      wow.auctionHouseAPIReads = {}
      P.StepBy(1)
      Click(P.GetFrame().rightArrow)
      P.SetMax(10)
      assert.same({}, wow.auctionHouseAPIReads)
    end)
  end)

  describe("without QuantityPicker, and with another caller's picker (spec 027 T2)", function()
    it("without ns.QuantityPicker the prompt hides, X does nothing, nothing raises", function()
      Ready()
      AssertReady()
      local picker = ns.QuantityPicker
      ns.QuantityPicker = nil
      assert.has_no.errors(function() wow.PressKey("PAD3") end) -- X still bound until the next evaluate
      assert.is_false(Q.IsOpen())
      assert.is_false(picker.IsOpen())
      Poll()
      AssertIdle()
      assert.has_no.errors(function()
        wow.FireCommodityResults(ah, "updated")
        Q.SettingsChanged()
        wow.FireEvent("PLAYER_REGEN_DISABLED")
        wow.FireEvent("PLAYER_REGEN_ENABLED")
      end)
      AssertIdle()
      ns.QuantityPicker = { Open = function() end } -- incomplete: counts as missing
      Q.SettingsChanged()
      AssertIdle()
      ns.QuantityPicker = picker
      Q.SettingsChanged()
      AssertReady()
      assert.same({}, wow.errors)
      assert.same({}, wow.blocked)
    end)

    it("IsOpen is false while another caller has the picker open; the AH neither closes nor follows it", function()
      Ready()
      local anchor = _G.CreateFrame("Frame", nil, _G.UIParent)
      local closes = 0
      assert.is_true(P.Open({ anchor = anchor, value = 2, max = 5, onClose = function() closes = closes + 1 end }))
      assert.is_true(P.IsOpen())
      assert.is_false(Q.IsOpen())
      assert.is_false(ns.TabSwitch.IsPaused("AuctionHouse"))
      -- Spec 027 T3 (T2's nit N2): the next check hides the prompt and drops X; the poll brings them
      -- back once that picker has closed.
      Poll()
      assert.is_false(Footer():IsShown())
      assert.not_equal(ACTION.X, Action("PAD3"))
      assert.is_false(wow.PressKey("PAD3"))
      assert.is_false(Q.IsOpen())
      assert.same({ "BOTTOMLEFT", anchor, "TOPLEFT", 0, 0 }, { P.GetFrame():GetPoint(1) })
      P.Close()
      assert.equal(1, closes)
      Poll()
      AssertReady()
      closes = 0
      assert.is_true(P.Open({ anchor = anchor, value = 2, max = 5, onClose = function() closes = closes + 1 end }))
      wow.SetCommoditySupply(ah, 3, 30)
      wow.FireCommodityResults(ah, "updated")
      Poll()
      assert.equal(5, P.GetMax())
      ns.RingEditor.IsShown = function() return true end
      wow.SetGamepadFocus(nil, false)
      ns.db.ahQuantityPicker.enabled = false
      Q.SettingsChanged()
      assert.is_true(P.IsOpen())
      assert.equal(0, closes)
      P.Close()
      assert.equal(1, closes)
    end)

    it("IsOpen is true while the buy panel's picker is open, and false once it closed", function()
      Ready()
      assert.is_false(Q.IsOpen())
      OpenWithX()
      assert.is_true(Q.IsOpen())
      assert.is_true(P.IsOpen())
      wow.PressKey("PAD2")
      assert.is_false(Q.IsOpen())
      -- Then another caller's open doesn't count.
      assert.is_true(P.Open({ anchor = _G.CreateFrame("Frame", nil, _G.UIParent), max = 5 }))
      assert.is_false(Q.IsOpen())
    end)
  end)

  describe("X opens, A applies, B cancels (AC10, AC12)", function()
    it("X opens the picker above the box at the box's amount; A/B bound, X and the prompt gone", function()
      Ready()
      wow.TypeCommodityQuantity(ah, 7)
      OpenWithX()
      assert.equal(7, P.GetValue())
      assert.equal(20, P.GetMax())
      assert.same({ "BOTTOMLEFT", Box().InputBox, "TOPLEFT", 0, 0 }, { P.GetFrame():GetPoint(1) })
      AssertPickerBound()
      assert.is_false(wow.PressKey("PAD3")) -- a second X: nothing bound
      assert.is_true(Q.IsOpen())
    end)

    it("X starts at 1 for an empty box and the supply is the maximum", function()
      Ready(5)
      Box().InputBox:SetText("")
      OpenWithX()
      assert.equal(1, P.GetValue())
      assert.equal(5, P.GetMax())
    end)

    it("A applies the amount as typed and closes; the prompt and X come back", function()
      Ready()
      OpenWithX()
      P.StepBy(3)
      assert.is_true(wow.PressKey("PAD1"))
      assert.is_false(Q.IsOpen())
      assert.equal(4, Box():GetQuantity())
      assert.equal(120, panel.BuyDisplay.TotalPrice:GetAmount())
      assert.equal(4, panel.ItemList.quantitySelected)
      AssertReady()
      assert.not_equal(ACTION.A, Action("PAD1"))
    end)

    it("B closes without changing the box", function()
      Ready()
      wow.TypeCommodityQuantity(ah, 2)
      OpenWithX()
      P.StepBy(5)
      assert.is_true(wow.PressKey("PAD2"))
      assert.is_false(Q.IsOpen())
      assert.equal(2, Box():GetQuantity())
      AssertReady()
    end)

    it("the mouse Cancel and Okay buttons also bring the prompt back", function()
      Ready()
      OpenWithX()
      P.GetFrame().cancelButton:Click()
      AssertReady()
      OpenWithX()
      P.GetFrame().okayButton:Click()
      AssertReady()
    end)

    it("a key acts only on a release whose press it got", function()
      Ready()
      wow.ReleaseKey("PAD3")
      assert.is_false(Q.IsOpen())
      OpenWithX()
      P.StepBy(2)
      wow.ReleaseKey("PAD1")
      assert.is_true(Q.IsOpen())
      wow.ReleaseKey("PAD2")
      assert.is_true(Q.IsOpen())
      wow.PressKey("PAD2")
      assert.is_false(Q.IsOpen())
    end)
  end)

  describe("auto-close as Cancel (AC14)", function()
    local function OpenStepped()
      Ready()
      wow.TypeCommodityQuantity(ah, 3)
      OpenWithX()
      P.StepBy(6)
    end

    local function AssertClosedUnchanged()
      assert.is_false(Q.IsOpen())
      assert.equal(3, Box():GetQuantity())
      assert.not_equal(ACTION.A, Action("PAD1"))
      assert.not_equal(ACTION.B, Action("PAD2"))
    end

    it("when the panel hides (back to browse)", function()
      OpenStepped()
      ah.Tabs[1]:Click()
      assert.is_false(Q.IsOpen())
      AssertIdle()
    end)

    it("when the AH closes", function()
      OpenStepped()
      ah:Hide()
      assert.is_false(Q.IsOpen())
      AssertIdle()
    end)

    it("when the AH loses controller focus", function()
      OpenStepped()
      wow.SetGamepadFocus(nil, false)
      AssertClosedUnchanged()
      AssertIdle()
    end)

    it("when mouse mode starts", function()
      OpenStepped()
      wow.SetInputStyle("Mkb")
      wow.FireEvent("GAME_PAD_ACTIVE_CHANGED", false)
      AssertClosedUnchanged()
      AssertIdle()
    end)

    it("when combat starts", function()
      OpenStepped()
      wow.FireEvent("PLAYER_REGEN_DISABLED")
      AssertClosedUnchanged()
      AssertIdle()
    end)

    it("when the setting is turned off (also in combat lockdown)", function()
      OpenStepped()
      ns.db.ahQuantityPicker.enabled = false
      Q.SettingsChanged()
      AssertClosedUnchanged()
      AssertIdle()
      ns.db.ahQuantityPicker.enabled = true
      Q.SettingsChanged()
      OpenWithX()
      wow.inCombat = true
      ns.db.ahQuantityPicker.enabled = false
      Q.SettingsChanged()
      assert.is_false(Q.IsOpen())
      assert.same({}, wow.blocked)
    end)

    it("when the Buy dialog opens; spec 006 then takes A/B and buys", function()
      OpenStepped()
      panel.BuyDisplay.BuyButton:Click() -- a mouse click on Blizzard's Buy
      assert.is_true(ah.BuyDialog:IsShown())
      AssertClosedUnchanged()
      assert.equal(BUY_A, Action("PAD1"))
      assert.equal(BUY_B, Action("PAD2"))
      assert.not_equal(ACTION.X, Action("PAD3"))
      ah.BuyDialog:SetState("PriceConfirmed")
      assert.is_true(wow.PressKey("PAD1"))
      assert.equal(1, ah.BuyDialog.purchases)
      assert.equal(3, panel.purchaseStarts[1].quantity)
      assert.same({}, wow.blocked)
    end)

    it("an Okay that can't apply leaves the picker open until a close path runs", function()
      OpenStepped()
      Box().InputBox:SetInputChangedCallback(nil)
      wow.PressKey("PAD1")
      assert.is_true(Q.IsOpen())
      ah.Tabs[1]:Click()
      assert.is_false(Q.IsOpen())
    end)
  end)

  describe("binding owner (spec 004 pattern)", function()
    it("uses its own owner, separate from TabSwitch's and AHBuyConfirm's; neither clears the other", function()
      Ready()
      local mine = OwnerOf("PAD3", "SofaboundAHQuantity_X")
      local tabs = OwnerOf("PADLSHOULDER", "SofaboundTabIndicators_AuctionHouseLeft")
      assert.is_not_nil(mine)
      assert.is_not_nil(tabs)
      assert.not_equal(mine, tabs)
      OpenWithX()
      -- The open picker's keys are QuantityPicker's, on an owner of its own (spec 027 T2).
      local picker = OwnerOf("PAD1", "SofaboundQuantityPicker_A")
      assert.is_not_nil(picker)
      assert.not_equal(mine, picker)
      assert.not_equal(tabs, picker)
      assert.is_nil(OwnerOf("PAD3", "SofaboundAHQuantity_X"))
      P.Close()
      panel.BuyDisplay.BuyButton:Click()
      local buy = OwnerOf("PAD1", "SofaboundAHBuyConfirmA")
      assert.is_not_nil(buy)
      assert.not_equal(mine, buy)
      assert.not_equal(tabs, buy)
      assert.not_equal(picker, buy)
      ah.BuyDialog:Hide()
      AssertReady()
      assert.is_not_nil(OwnerOf("PADLSHOULDER", "SofaboundTabIndicators_AuctionHouseLeft"))
    end)

    it("the poll takes X back when another owner took it", function()
      Ready()
      local other = _G.CreateFrame("Frame")
      _G.SetOverrideBindingClick(other, true, "PAD3", "SomeoneElse", "LeftButton")
      assert.not_equal(ACTION.X, Action("PAD3"))
      Poll()
      assert.equal(ACTION.X, Action("PAD3"))
    end)

    it("doesn't take keys while the ring editor is shown, and takes them back after", function()
      Ready()
      local editorUp = true
      ns.RingEditor.IsShown = function() return editorUp end
      local editor = _G.CreateFrame("Frame")
      _G.SetOverrideBindingClick(editor, true, "PAD3", "SofaboundRingEditorKey_X", "LeftButton")
      Poll()
      wow.FireCommodityResults(ah, "updated") -- an event-driven evaluate yields too
      assert.equal("CLICK SofaboundRingEditorKey_X:LeftButton", Action("PAD3"))
      editorUp = false
      _G.ClearOverrideBindings(editor)
      _G.SetOverrideBindingClick(editor, true, "PAD3", "SofaboundRingEditorKey_X", "LeftButton")
      Poll()
      assert.equal(ACTION.X, Action("PAD3"))
    end)

    -- Changed on purpose in spec 027 T2 (spec Behavior 4, user decision 2026-12-05): spec 020 kept the
    -- open picker with its keys dropped while the ring editor was shown; now the editor closes it as
    -- Cancel.
    for what, evaluate in pairs({
      poll = function() Poll() end,
      ["an event"] = function() wow.FireCommodityResults(ah, "updated") end,
    }) do
      it("the ring editor shown closes the open picker as Cancel (on " .. what .. "); X comes back after it",
        function()
        Ready()
        wow.TypeCommodityQuantity(ah, 3)
        OpenWithX()
        P.StepBy(5)
        assert.is_true(ns.TabSwitch.IsPaused("AuctionHouse"))
        local editorUp = true
        ns.RingEditor.IsShown = function() return editorUp end
        local editor = _G.CreateFrame("Frame")
        _G.SetOverrideBindingClick(editor, true, "PAD3", "SofaboundRingEditorKey_X", "LeftButton")
        evaluate()
        assert.is_false(Q.IsOpen())
        assert.is_false(P.IsOpen())
        assert.equal(3, Box():GetQuantity())
        for _, key in ipairs({ "PAD1", "PAD2", "PADDLEFT", "PADDRIGHT", "PADLSHOULDER", "PADRSHOULDER" }) do
          assert.is_nil(Action(key):find("SofaboundQuantityPicker_", 1, true), key)
        end
        assert.is_false(ns.TabSwitch.IsPaused("AuctionHouse"))
        assert.is_false(Footer():IsShown())
        assert.equal("CLICK SofaboundRingEditorKey_X:LeftButton", Action("PAD3"))
        Poll()
        assert.is_false(Footer():IsShown())
        editorUp = false
        _G.ClearOverrideBindings(editor)
        Poll()
        AssertReady()
        assert.same({}, wow.blocked)
      end)
    end

    it("X does nothing while the ring editor is shown (X still ours from before it opened)", function()
      Ready()
      ns.RingEditor.IsShown = function() return true end
      wow.PressKey("PAD3")
      assert.is_false(Q.IsOpen())
      assert.is_nil(P.GetFrame())
    end)

    it("stops polling once unbound", function()
      Ready()
      ah.Tabs[1]:Click()
      local mark = #wow.overrideCalls
      Poll()
      Poll()
      assert.equal(mark, #wow.overrideCalls)
    end)
  end)

  -------------------------------------------------------------------------
  -- Spec 020 T7: stepping keys, hold repeat, bumper pause, picker footer, supply updates
  -------------------------------------------------------------------------
  describe("stepping keys (spec 020 T7, AC11)", function()
    local LEFT = "CLICK SofaboundQuantityPicker_Left:LeftButton"
    local RIGHT = "CLICK SofaboundQuantityPicker_Right:LeftButton"
    local LB, RB = "CLICK SofaboundQuantityPicker_LB:LeftButton", "CLICK SofaboundQuantityPicker_RB:LeftButton"

    --- Advances time in 0.1 s client frames.
    local function Frames(n)
      for _ = 1, n do wow.AdvanceTime(0.1) end
    end

    it("binds D-pad left/right and LB/RB while open, as named 1x1 AnyDown/AnyUp buttons; none while closed", function()
      Ready()
      for _, key in ipairs({ "PADDLEFT", "PADDRIGHT" }) do
        assert.not_equal(LEFT, Action(key))
        assert.not_equal(RIGHT, Action(key))
      end
      OpenWithX()
      assert.equal(LEFT, Action("PADDLEFT"))
      assert.equal(RIGHT, Action("PADDRIGHT"))
      assert.equal(LB, Action("PADLSHOULDER"))
      assert.equal(RB, Action("PADRSHOULDER"))
      for _, suffix in ipairs({ "Left", "Right", "LB", "RB" }) do
        local button = _G["SofaboundQuantityPicker_" .. suffix]
        assert.same({ 1, 1 }, { button:GetSize() })
        assert.equal(0, button:GetAlpha())
        assert.is_false(button:IsMouseEnabled())
        assert.same({ "AnyDown", "AnyUp" }, button.registeredClicks)
        assert.is_false(button:IsProtected())
      end
      wow.PressKey("PAD2")
      assert.not_equal(LEFT, Action("PADDLEFT"))
      assert.not_equal(RB, Action("PADRSHOULDER"))
    end)

    it("a D-pad tap steps by 1 on the press, clamped to 1...max with no wrap", function()
      Ready(3)
      OpenWithX()
      assert.equal(1, P.GetValue())
      assert.is_true(wow.KeyDown("PADDRIGHT"))
      assert.equal(2, P.GetValue())
      wow.ReleaseKey("PADDRIGHT")
      wow.PressKey("PADDRIGHT")
      wow.PressKey("PADDRIGHT")
      assert.equal(3, P.GetValue())
      wow.PressKey("PADDLEFT")
      assert.equal(2, P.GetValue())
      wow.PressKey("PADDLEFT")
      wow.PressKey("PADDLEFT")
      assert.equal(1, P.GetValue())
      assert.is_false(P.GetFrame().leftArrow:IsEnabled())
      assert.is_true(P.GetFrame().rightArrow:IsEnabled())
    end)

    it("holding repeats: first at 0.4 s, then every 0.1 s, by 10 once held 1.5 s; release stops", function()
      Ready(1000)
      OpenWithX()
      wow.KeyDown("PADDRIGHT")
      assert.equal(2, P.GetValue())
      Frames(3) -- 0.3 s
      assert.equal(2, P.GetValue())
      Frames(1) -- 0.4 s: the first repeat
      assert.equal(3, P.GetValue())
      Frames(1) -- 0.5 s
      assert.equal(4, P.GetValue())
      Frames(9) -- 1.4 s
      assert.equal(13, P.GetValue())
      Frames(1) -- 1.5 s: steps of 10 from now on
      assert.equal(23, P.GetValue())
      Frames(2)
      assert.equal(43, P.GetValue())
      wow.ReleaseKey("PADDRIGHT")
      Frames(10)
      assert.equal(43, P.GetValue())
    end)

    it("a long frame catches up on the repeats it missed", function()
      Ready(1000)
      OpenWithX()
      wow.KeyDown("PADDRIGHT")
      wow.AdvanceTime(0.7) -- repeats due at 0.4, 0.5, 0.6 and 0.7
      assert.equal(6, P.GetValue())
    end)

    it("holding left counts down and stops at 1", function()
      Ready(1000)
      wow.TypeCommodityQuantity(ah, 5)
      OpenWithX()
      wow.KeyDown("PADDLEFT")
      assert.equal(4, P.GetValue())
      Frames(20)
      assert.equal(1, P.GetValue())
      wow.ReleaseKey("PADDLEFT")
    end)

    it("pressing the other direction while holding takes over; the first release then changes nothing", function()
      Ready(1000)
      wow.TypeCommodityQuantity(ah, 50)
      OpenWithX()
      wow.KeyDown("PADDRIGHT")
      Frames(2)
      wow.KeyDown("PADDLEFT")
      assert.equal(50, P.GetValue())
      wow.ReleaseKey("PADDRIGHT")
      Frames(4) -- left's first repeat at 0.4 s
      assert.equal(49, P.GetValue())
      wow.ReleaseKey("PADDLEFT")
      Frames(5)
      assert.equal(49, P.GetValue())
    end)

    it("a release without a press does nothing", function()
      Ready()
      OpenWithX()
      wow.ReleaseKey("PADDRIGHT")
      wow.ReleaseKey("PADRSHOULDER")
      assert.equal(1, P.GetValue())
    end)

    it("LB/RB step by 10 per press, clamped with no wrap; the arrows disable at the ends", function()
      Ready(25)
      OpenWithX()
      wow.PressKey("PADRSHOULDER")
      assert.equal(11, P.GetValue())
      wow.PressKey("PADRSHOULDER")
      assert.equal(21, P.GetValue())
      wow.PressKey("PADRSHOULDER")
      assert.equal(25, P.GetValue())
      assert.is_false(P.GetFrame().rightArrow:IsEnabled())
      assert.equal("25", P.GetFrame().amount:GetText())
      wow.PressKey("PADLSHOULDER")
      assert.equal(15, P.GetValue())
      wow.PressKey("PADLSHOULDER")
      wow.PressKey("PADLSHOULDER")
      assert.equal(1, P.GetValue())
      assert.is_false(P.GetFrame().leftArrow:IsEnabled())
      assert.is_true(P.GetFrame().rightArrow:IsEnabled())
    end)

    it("max 1: both arrows disabled, every step stays at 1, and A applies 1", function()
      Ready(1)
      wow.TypeCommodityQuantity(ah, 1)
      OpenWithX()
      assert.is_false(P.GetFrame().leftArrow:IsEnabled())
      assert.is_false(P.GetFrame().rightArrow:IsEnabled())
      wow.PressKey("PADDRIGHT")
      wow.PressKey("PADRSHOULDER")
      wow.PressKey("PADLSHOULDER")
      assert.equal(1, P.GetValue())
      assert.is_true(wow.PressKey("PAD1"))
      assert.is_false(Q.IsOpen())
      assert.equal(1, Box():GetQuantity())
    end)

    it("A after stepping applies the stepped amount as typed", function()
      Ready()
      OpenWithX()
      wow.PressKey("PADRSHOULDER")
      wow.PressKey("PADDLEFT")
      wow.PressKey("PAD1")
      assert.equal(10, Box():GetQuantity())
      assert.equal(300, panel.BuyDisplay.TotalPrice:GetAmount())
    end)

    describe("a held D-pad stops (AC14)", function()
      --- Opens with D-pad right held (amount 2), runs `closeIt`, then checks no repeat follows,
      --  even once the picker is open again.
      local function AssertStopsOn(closeIt)
        Ready(1000)
        OpenWithX()
        wow.KeyDown("PADDRIGHT")
        Frames(1)
        closeIt()
        assert.is_false(Q.IsOpen())
        wow.inCombat = false
        wow.FireEvent("PLAYER_REGEN_ENABLED")
        ns.db.ahQuantityPicker.enabled = true
        Q.SettingsChanged()
        if not panel:IsVisible() then ah:Show(); ShowItem(1000) end
        Focus()
        wow.SetInputStyle("Gamepad")
        wow.FireEvent("GAME_PAD_ACTIVE_CHANGED", true)
        if ah.BuyDialog:IsShown() then ah.BuyDialog:Hide() end
        wow.SetCommoditySupply(ah, 1000, 30)
        wow.FireCommodityResults(ah, "updated")
        Poll()
        OpenWithX()
        Frames(10)
        assert.equal(1, P.GetValue())
      end

      local paths = {
        ["the panel hides"] = function() ah.Tabs[1]:Click() end,
        ["the AH closes"] = function() ah:Hide() end,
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
        ["the Buy dialog opens"] = function() panel.BuyDisplay.BuyButton:Click() end,
        ["B cancels"] = function() wow.PressKey("PAD2") end,
        ["A applies"] = function() wow.PressKey("PAD1"); Box().InputBox:SetNumber(1) end,
        ["the mouse Cancel"] = function() P.GetFrame().cancelButton:Click() end,
        ["the supply drops to 0"] = function()
          wow.SetCommoditySupply(ah, 0, 30)
          wow.FireCommodityResults(ah, "updated")
        end,
      }
      for what, closeIt in pairs(paths) do
        it("when " .. what, function()
          AssertStopsOn(closeIt)
          assert.same({}, wow.blocked)
        end)
      end

      it("when another owner takes the key while it's held; the picker stays open", function()
        Ready(1000)
        OpenWithX()
        wow.KeyDown("PADDRIGHT")
        local other = _G.CreateFrame("Frame")
        _G.SetOverrideBindingClick(other, true, "PADDRIGHT", "SomeoneElse", "LeftButton")
        Frames(1)
        assert.equal(2, P.GetValue())
        _G.ClearOverrideBindings(other)
        Frames(10)
        assert.equal(2, P.GetValue())
        assert.is_true(Q.IsOpen())
      end)

      -- Changed on purpose in spec 027 T2 (spec Behavior 4): the ring editor now closes the picker as
      -- Cancel instead of only taking the key.
      it("when the ring editor opens: the picker closes as Cancel and no repeat follows", function()
        Ready(1000)
        wow.TypeCommodityQuantity(ah, 4)
        OpenWithX()
        wow.KeyDown("PADDRIGHT")
        ns.RingEditor.IsShown = function() return true end
        local editor = _G.CreateFrame("Frame")
        _G.SetOverrideBindingClick(editor, true, "PADDRIGHT", "SofaboundRingEditorKey_Right", "LeftButton")
        Frames(10)
        assert.is_false(Q.IsOpen())
        assert.is_nil(P.GetValue())
        assert.equal(4, Box():GetQuantity())
        assert.same({}, wow.blocked)
      end)
    end)
  end)

  describe("bumper pause (spec 020 T7, AC13)", function()
    local TAB_LEFT = "SofaboundTabIndicators_AuctionHouseLeft"
    local AH_ICONS = "SofaboundTabIndicators_AuctionHouse"

    local function RecordPauses()
      local calls = {}
      local original = ns.TabSwitch.SetPaused
      ns.TabSwitch.SetPaused = function(key, source, paused)
        calls[#calls + 1] = { key, source, paused }
        return original(key, source, paused)
      end
      return calls
    end

    it("opening pauses the AH's bumper switching (LB/RB step instead, icons hidden); closing restores it", function()
      Ready()
      assert.is_not_nil(OwnerOf("PADLSHOULDER", TAB_LEFT))
      assert.is_true(_G[AH_ICONS]:IsVisible())
      OpenWithX()
      assert.is_true(ns.TabSwitch.IsPaused("AuctionHouse"))
      assert.is_nil(OwnerOf("PADLSHOULDER", TAB_LEFT))
      assert.is_false(_G[AH_ICONS]:IsVisible())
      local selected = ah.selectedTab
      wow.PressBumper("RIGHT")
      assert.equal(selected, ah.selectedTab)
      assert.equal(11, P.GetValue())
      wow.PressKey("PAD2")
      assert.is_false(ns.TabSwitch.IsPaused("AuctionHouse"))
      assert.equal("CLICK " .. TAB_LEFT .. ":LeftButton", Action("PADLSHOULDER"))
      assert.is_true(_G[AH_ICONS]:IsVisible())
      AssertReady()
    end)

    it("calls SetPaused once per open and once per close, with its own source", function()
      Ready()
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

    local closePaths = {
      ["the panel hides"] = function() ah.Tabs[1]:Click() end,
      ["the AH closes"] = function() ah:Hide() end,
      ["focus is lost"] = function() wow.SetGamepadFocus(nil, false) end,
      ["mouse mode starts"] = function()
        wow.SetInputStyle("Mkb")
        wow.FireEvent("GAME_PAD_ACTIVE_CHANGED", false)
      end,
      ["the setting is turned off"] = function()
        ns.db.ahQuantityPicker.enabled = false
        Q.SettingsChanged()
      end,
      ["the Buy dialog opens"] = function() panel.BuyDisplay.BuyButton:Click() end,
      ["the supply drops to 0"] = function()
        wow.SetCommoditySupply(ah, 0, 30)
        wow.FireCommodityResults(ah, "updated")
      end,
      ["the mouse Okay"] = function() P.GetFrame().okayButton:Click() end,
      ["Close()"] = function() P.Close() end,
      ["the ring editor opens"] = function() -- spec 027 T2: closes as Cancel
        ns.RingEditor.IsShown = function() return true end
        Poll()
      end,
    }
    for what, closeIt in pairs(closePaths) do
      -- (The Buy dialog then pauses the bumpers for spec 006 under its own source.)
      it("is lifted when " .. what, function()
        Ready()
        OpenWithX()
        assert.is_true(ns.TabSwitch.IsPaused("AuctionHouse"))
        local calls = RecordPauses()
        closeIt()
        assert.is_false(Q.IsOpen())
        local mine = {}
        for _, call in ipairs(calls) do
          if call[2] == "AHQuantityPicker" then mine[#mine + 1] = call end
        end
        assert.same({ { "AuctionHouse", "AHQuantityPicker", false } }, mine)
        if what ~= "the Buy dialog opens" then assert.is_false(ns.TabSwitch.IsPaused("AuctionHouse")) end
      end)
    end

    it("combat in lockdown: the lift is recorded, applied after combat, nothing blocked", function()
      Ready()
      OpenWithX()
      local calls = RecordPauses()
      wow.inCombat = true
      wow.FireEvent("PLAYER_REGEN_DISABLED")
      assert.same({ { "AuctionHouse", "AHQuantityPicker", false } }, calls)
      assert.is_false(ns.TabSwitch.IsPaused("AuctionHouse"))
      assert.same({}, wow.blocked)
      wow.inCombat = false
      wow.FireEvent("PLAYER_REGEN_ENABLED")
      assert.equal("CLICK " .. TAB_LEFT .. ":LeftButton", Action("PADLSHOULDER"))
      AssertReady()
    end)

    it("doesn't break when TabSwitch is missing", function()
      Ready()
      local tabSwitch = ns.TabSwitch
      ns.TabSwitch = { IsControllerFocused = tabSwitch.IsControllerFocused }
      assert.has_no.errors(function()
        OpenWithX()
        wow.PressKey("PAD2")
      end)
      assert.is_false(Q.IsOpen())
    end)
  end)

  describe("picker footer (spec 020 T7, AC13)", function()
    local PICKER_FOOTER = "SofaboundQuantityPickerFooter"
    local function PickerFooter() return _G[PICKER_FOOTER] end
    local function Labels()
      local labels = {}
      for i, prompt in ipairs(PickerFooter().prompts) do labels[i] = prompt.text:GetText() end
      return labels
    end
    local PLUS_MINUS_10 = "\194\177" .. "10"

    it("shows Amount, +-10, Okay and Cancel below the picker while open, with fallbacks", function()
      Ready()
      assert.is_nil(PickerFooter())
      OpenWithX()
      local footer = PickerFooter()
      assert.equal(P.GetFrame(), footer.parent)
      assert.same({ "TOP", P.GetFrame(), "BOTTOM", 0, 0 }, { footer:GetPoint(1) })
      assert.is_true(footer:IsVisible())
      assert.same({ "Amount", PLUS_MINUS_10, "Okay", "Cancel" }, Labels())
      for _, prompt in ipairs(footer.prompts) do assert.is_true(prompt.icon.lookEnabled) end
      assert.is_false(Footer():IsShown())
      wow.PressKey("PAD2")
      assert.is_false(footer:IsVisible())
      AssertReady()
    end)

    it("takes Blizzard's FRAME_ACTION_AMOUNT, OKAY and CANCEL when they exist", function()
      Ready()
      _G.FRAME_ACTION_AMOUNT, _G.OKAY, _G.CANCEL = "Menge", "OK", "Abbrechen"
      OpenWithX()
      assert.same({ "Menge", PLUS_MINUS_10, "OK", "Abbrechen" }, Labels())
    end)

    it("uses the combined D-pad left/right icon and an LB / RB pair when the icon lookup has them", function()
      Ready()
      wow.InstallInputIcons()
      OpenWithX()
      local prompts = PickerFooter().prompts
      assert.equal("DIRPADHORIZONTAL", prompts[1].icon.bindingKey)
      assert.equal("test-DIRPADHORIZONTAL-normal", prompts[1].icon.icon:GetAtlas())
      assert.is_nil(prompts[1].icon2)
      assert.equal("PADLSHOULDER", prompts[2].icon.bindingKey)
      assert.equal("PADRSHOULDER", prompts[2].icon2.bindingKey)
      assert.equal("test-SLASH-normal", prompts[2].divider.icon:GetAtlas())
      assert.equal("PAD1", prompts[3].icon.bindingKey)
      assert.equal("PAD2", prompts[4].icon.bindingKey)
    end)

    it("without the icon lookup: D-pad left / right as a text pair, LB / RB, A, B", function()
      Ready()
      _G.InputIconTextureSetUtility = nil
      OpenWithX()
      local prompts = PickerFooter().prompts
      assert.equal("PADDLEFT", prompts[1].icon.bindingKey)
      assert.equal("PADDRIGHT", prompts[1].icon2.bindingKey)
      assert.equal("<", prompts[1].icon.label:GetText())
      assert.equal(">", prompts[1].icon2.label:GetText())
      assert.equal("/", prompts[1].divider.label:GetText())
      assert.equal("LB", prompts[2].icon.label:GetText())
      assert.equal("RB", prompts[2].icon2.label:GetText())
      assert.equal("A", prompts[3].icon.label:GetText())
      assert.equal("B", prompts[4].icon.label:GetText())
    end)

    -- Changed on purpose in spec 027 T2 (spec Behavior 4): the editor closes the picker as Cancel, so
    -- its footer goes with it and the (X) Quantity prompt comes back once the editor has closed.
    it("goes with the picker when the ring editor closes it as Cancel; the prompt is back after", function()
      Ready()
      OpenWithX()
      local editorUp = true
      ns.RingEditor.IsShown = function() return editorUp end
      Poll()
      assert.is_false(Q.IsOpen())
      assert.is_false(PickerFooter():IsShown())
      assert.is_false(Footer():IsShown())
      editorUp = false
      Poll()
      assert.is_false(PickerFooter():IsShown())
      AssertReady()
    end)

    it("is a plain, mouse-off frame", function()
      Ready()
      OpenWithX()
      assert.is_false(PickerFooter():IsMouseEnabled())
      assert.is_nil(PickerFooter().protected)
    end)
  end)

  describe("the (X) Quantity prompt while the ring editor is shown (T6 nit)", function()
    it("is hidden while the editor holds X and back once it closes", function()
      Ready()
      local editorUp = true
      ns.RingEditor.IsShown = function() return editorUp end
      Poll()
      assert.is_false(Footer():IsShown())
      wow.FireCommodityResults(ah, "updated")
      assert.is_false(Footer():IsShown())
      editorUp = false
      Poll()
      AssertReady()
    end)
  end)

  describe("supply updates while open (spec 020 T7)", function()
    it("the maximum follows a lower supply and the amount clamps down", function()
      Ready(20)
      wow.TypeCommodityQuantity(ah, 15)
      OpenWithX()
      assert.equal(15, P.GetValue())
      wow.SetCommoditySupply(ah, 10, 30)
      wow.FireCommodityResults(ah, "updated")
      assert.is_true(Q.IsOpen())
      assert.equal(10, P.GetMax())
      assert.equal(10, P.GetValue())
      assert.is_false(P.GetFrame().rightArrow:IsEnabled())
      assert.equal(15, Box():GetQuantity()) -- Blizzard's box untouched until A
    end)

    it("a higher supply raises the maximum and keeps the amount", function()
      Ready(5)
      OpenWithX()
      wow.PressKey("PADRSHOULDER")
      assert.equal(5, P.GetValue())
      wow.SetCommoditySupply(ah, 50, 30)
      wow.FireCommodityResults(ah, "received")
      Poll()
      assert.equal(50, P.GetMax())
      assert.equal(5, P.GetValue())
      assert.is_true(P.GetFrame().rightArrow:IsEnabled())
    end)

    it("supply 0 closes the picker without applying, and the prompt hides", function()
      Ready(20)
      wow.TypeCommodityQuantity(ah, 3)
      OpenWithX()
      wow.PressKey("PADRSHOULDER")
      wow.SetCommoditySupply(ah, 0, 30)
      wow.FireCommodityResults(ah, "updated")
      assert.is_false(Q.IsOpen())
      assert.equal(3, Box():GetQuantity())
      AssertIdle()
      assert.is_false(ns.TabSwitch.IsPaused("AuctionHouse"))
    end)

    it("an unknown supply (not loaded, secret or unreadable) keeps the picker and its maximum", function()
      local secret = {}
      for _, answer in ipairs({ "not loaded", "secret", "raise" }) do
        Ready(20)
        OpenWithX()
        _G.issecretvalue = function(v) return v == secret end
        if answer == "not loaded" then
          panel.searchResults = false
        else
          wow.auctionHouseFunctions.GetCommoditySearchResultsQuantity = function()
            if answer == "raise" then error("boom") end
            return secret
          end
        end
        Poll()
        assert.is_true(Q.IsOpen(), answer)
        assert.equal(20, P.GetMax(), answer)
      end
    end)

    it("the poll catches a supply change without an event", function()
      Ready(20)
      wow.TypeCommodityQuantity(ah, 12)
      OpenWithX()
      wow.SetCommoditySupply(ah, 7, 30)
      Poll()
      assert.equal(7, P.GetMax())
      assert.equal(7, P.GetValue())
    end)
  end)
end)
