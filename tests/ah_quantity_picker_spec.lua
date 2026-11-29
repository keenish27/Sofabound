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

  describe("temporary spike command /sofa ahqty", function()
    it("is listed in the help as temporary", function()
      wow.chat = {}
      _G.SlashCmdList.SOFABOUND("help")
      local help = "/sofa ahqty - Set the Auction House buy quantity (temporary, spec 020 spike, removed in T7)"
      assert.truthy(Chat():find(help, 1, true))
    end)

    it("applies the amount and says what the box shows", function()
      local _, panel = Panel(5)
      wow.chat = {}
      _G.SlashCmdList.SOFABOUND("ahqty 3")
      assert.equal(3, panel.BuyDisplay.QuantityInput:GetQuantity())
      assert.equal(1, #wow.chat)
      assert.truthy(Chat():find("Quantity set to 3; the box shows 3.", 1, true))
      wow.chat = {}
      _G.SlashCmdList.SOFABOUND("ahqty 9")
      assert.truthy(Chat():find("Quantity set to 9; the box shows 5.", 1, true))
    end)

    it("refuses a bad number with the usage line", function()
      local _, panel = Panel()
      for _, args in ipairs({ "", "0", "-2", "2.5", "abc", "3 4", "123456789", "99999999999999999999" }) do
        wow.chat = {}
        _G.SlashCmdList.SOFABOUND("ahqty " .. args)
        assert.equal(1, #wow.chat)
        assert.truthy(Chat():find("Usage: /sofa ahqty <n>, a whole number from 1 to 99999999.", 1, true), args)
      end
      assert.equal(1, panel.BuyDisplay.QuantityInput:GetQuantity())
    end)

    it("refuses in combat", function()
      local _, panel = Panel()
      wow.FireEvent("PLAYER_REGEN_DISABLED")
      wow.chat = {}
      _G.SlashCmdList.SOFABOUND("ahqty 3")
      assert.truthy(Chat():find("Not in combat", 1, true))
      assert.equal(1, panel.BuyDisplay.QuantityInput:GetQuantity())
    end)

    it("refuses without a visible buy panel and reads no C_AuctionHouse", function()
      local ah = wow.MakeAuctionHouse()
      wow.chat = {}
      _G.SlashCmdList.SOFABOUND("ahqty 3")
      assert.truthy(Chat():find("Open a commodity's buy panel in the Auction House first.", 1, true))
      wow.MakeCommoditiesBuyFrame(ah)
      wow.chat = {}
      _G.SlashCmdList.SOFABOUND("ahqty 3")
      assert.truthy(Chat():find("Open a commodity's buy panel", 1, true))
      assert.same({}, wow.auctionHouseAPIReads)
    end)

    it("says so when the quantity box is missing", function()
      local _, panel = Panel()
      panel.BuyDisplay.QuantityInput.InputBox:SetInputChangedCallback(nil)
      wow.chat = {}
      _G.SlashCmdList.SOFABOUND("ahqty 3")
      assert.truthy(Chat():find("Couldn't set the quantity", 1, true))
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
