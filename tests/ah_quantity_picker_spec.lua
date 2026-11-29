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

describe("AHQuantityPicker picker (spec 020 T5)", function()
  local ns, Q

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

  local function Point(region, index)
    return { region:GetPoint(index) }
  end

  before_each(function()
    ns = wow.LoadAndInit()
    Q = ns.AHQuantityPicker
  end)

  describe("pure maths (AC11)", function()
    it("Clamp keeps whole numbers in 1...max", function()
      local cases = {
        { 5, 10, 5 }, { 0, 10, 1 }, { -4, 10, 1 }, { 11, 10, 10 }, { 10, 10, 10 }, { 1, 1, 1 },
        { 7, 1, 1 }, { 2.7, 10, 2 }, { nil, 10, 1 }, { "5", 10, 1 }, { 0 / 0, 10, 1 },
        { math.huge, 10, 10 }, { 5, 0, 1 }, { 5, nil, 1 }, { 5, 7.9, 5 }, { 9, 7.9, 7 },
        { 5, 0 / 0, 1 }, { 123456789, math.huge, 99999999 },
      }
      for _, c in ipairs(cases) do
        assert.equal(c[3], Q.Clamp(c[1], c[2]), tostring(c[1]) .. ", " .. tostring(c[2]))
      end
    end)

    it("Step moves by delta and clamps with no wrap", function()
      local cases = {
        { 5, 1, 10, 6 }, { 5, -1, 10, 4 }, { 1, -1, 10, 1 }, { 10, 1, 10, 10 }, { 5, 10, 10, 10 },
        { 5, -10, 10, 1 }, { 3, 10, 20, 13 }, { 15, -10, 20, 5 }, { 1, 1, 1, 1 }, { 1, -1, 1, 1 },
        { 5, nil, 10, 5 }, { 5, "x", 10, 5 }, { 12, -1, 10, 9 }, { 0, 1, 10, 2 },
      }
      for _, c in ipairs(cases) do
        assert.equal(c[4], Q.Step(c[1], c[2], c[3]), table.concat({ tostring(c[1]), tostring(c[2]), c[3] }, ","))
      end
    end)

    it("StartValue is the box clamped to 1...max (box 0 or nil gives 1, above max gives max)", function()
      assert.equal(1, Q.StartValue(0, 20))
      assert.equal(1, Q.StartValue(nil, 20))
      assert.equal(7, Q.StartValue(7, 20))
      assert.equal(20, Q.StartValue(25, 20))
      assert.equal(1, Q.StartValue(25, 1))
    end)

    it("ArrowStates: left off at 1, right off at max, both off at max 1", function()
      assert.same({ false, true }, { Q.ArrowStates(1, 10) })
      assert.same({ true, true }, { Q.ArrowStates(5, 10) })
      assert.same({ true, false }, { Q.ArrowStates(10, 10) })
      assert.same({ false, false }, { Q.ArrowStates(1, 1) })
      assert.same({ true, false }, { Q.ArrowStates(99, 10) })
    end)

    it("NormalizeMax: whole numbers from 1, capped at 8 digits; nil otherwise", function()
      assert.equal(5, Q.NormalizeMax(5.5))
      assert.equal(99999999, Q.NormalizeMax(1e12))
      assert.is_nil(Q.NormalizeMax(0))
      assert.is_nil(Q.NormalizeMax(0.5))
      assert.is_nil(Q.NormalizeMax("5"))
      assert.is_nil(Q.NormalizeMax(0 / 0))
      local secret = {}
      _G.issecretvalue = function(v) return v == secret end
      assert.is_nil(Q.NormalizeMax(secret))
    end)

    describe("HoldStep", function()
      it("no repeat before 0.4 s, the first at 0.4 s", function()
        assert.same({ 0, 1, nil }, { Q.HoldStep(0, nil) })
        assert.same({ 0, 1, nil }, { Q.HoldStep(0.39, nil) })
        local count, step, since = Q.HoldStep(0.4, nil)
        assert.equal(1, count)
        assert.equal(1, step)
        assert.is_true(math.abs(since) < 1e-9)
      end)

      it("then one every 0.1 s", function()
        assert.same({ 0, 1, 0.05 }, { Q.HoldStep(0.45, 0.05) })
        local count, _, since = Q.HoldStep(0.5, 0.1)
        assert.equal(1, count)
        assert.is_true(math.abs(since) < 1e-9)
        count, _, since = Q.HoldStep(0.75, 0.35)
        assert.equal(3, count)
        assert.is_true(math.abs(since - 0.05) < 1e-9)
      end)

      it("a late first update catches up on every repeat due", function()
        local count, _, since = Q.HoldStep(0.65, nil)
        assert.equal(3, count) -- 0.4, 0.5, 0.6
        assert.is_true(math.abs(since - 0.05) < 1e-9)
      end)

      it("steps by 10 once held 1.5 s", function()
        assert.equal(1, select(2, Q.HoldStep(1.49, 0.1)))
        assert.equal(10, select(2, Q.HoldStep(1.5, 0.1)))
        assert.equal(10, select(2, Q.HoldStep(3, 0.1)))
      end)

      it("follows the schedule when driven frame by frame", function()
        local held, since, times, steps = 0, nil, {}, {}
        for _ = 1, 200 do -- 2 s at 100 fps
          held = held + 0.01
          if since then since = since + 0.01 end -- the caller adds each frame's time to both
          local count, step
          count, step, since = Q.HoldStep(held, since)
          for _ = 1, count do
            times[#times + 1] = held
            steps[#steps + 1] = step
          end
        end
        assert.is_true(math.abs(times[1] - 0.4) < 1e-6)
        assert.is_true(math.abs(times[2] - 0.5) < 1e-6)
        assert.is_true(math.abs(times[12] - 1.5) < 1e-6)
        assert.equal(17, #times) -- 0.4, 0.5, ..., 2.0
        assert.equal(1, steps[11])
        assert.equal(10, steps[12])
      end)

      it("ignores junk input and caps the repeats per call", function()
        assert.same({ 0, 1, nil }, { Q.HoldStep(nil, nil) })
        assert.same({ 0, 1, nil }, { Q.HoldStep(-1, nil) })
        assert.equal(1, (Q.HoldStep(0.45, "x"))) -- junk since counts as "no repeat yet"
        assert.equal(100, (Q.HoldStep(1000, 999)))
      end)
    end)
  end)

  describe("look (AC10)", function()
    it("matches the stack split popup's layout", function()
      local _, panel = Panel()
      assert.is_true(Q.Open(20))
      local f = Q.GetFrame()
      assert.same({ 172, 96 }, { f:GetSize() })
      assert.equal("HIGH", f:GetFrameStrata())
      assert.is_true(f:IsClampedToScreen())
      assert.is_true(f:IsToplevel())
      assert.is_true(f:IsMouseEnabled())
      assert.equal(_G.UIParent, f:GetParent())
      assert.is_nil(f:GetName())
      assert.same({ "BOTTOMLEFT", panel.BuyDisplay.QuantityInput.InputBox, "TOPLEFT", 0, 0 }, Point(f))
      assert.equal(1, f:GetNumPoints())

      local bg = f.background
      assert.equal("BACKGROUND", bg.layer)
      assert.equal("Interface\\MoneyFrame\\UI-MoneyFrame", bg:GetTexture())
      assert.same({ 0, 0.671875, 0, 0.75 }, bg.texCoord)
      assert.equal(f, bg.allPoints)

      local amount = f.amount
      assert.equal("GameFontHighlight", amount.template)
      assert.equal("RIGHT", amount:GetJustifyH())
      assert.same({ "RIGHT", f, "RIGHT", -50, 18 }, Point(amount))

      for side, spec in pairs({ left = { "leftArrow", "RIGHT", -59, "Left" },
        right = { "rightArrow", "LEFT", 64, "Right" } }) do
        local arrow = f[spec[1]]
        assert.same({ 16, 16 }, { arrow:GetSize() }, side)
        assert.same({ spec[2], f, "CENTER", spec[3], 18 }, Point(arrow), side)
        local art = "Interface\\MoneyFrame\\Arrow-" .. spec[4] .. "-"
        assert.equal(art .. "Up", arrow:GetNormalTexture():GetTexture())
        assert.equal(art .. "Down", arrow:GetPushedTexture():GetTexture())
        assert.equal(art .. "Disabled", arrow:GetDisabledTexture():GetTexture())
      end

      local okay, cancel = f.okayButton, f.cancelButton
      for _, b in ipairs({ okay, cancel }) do
        assert.equal("UIPanelButtonTemplate", b.template)
        assert.same({ 64, 24 }, { b:GetSize() })
      end
      assert.same({ "RIGHT", f, "BOTTOM", -3, 32 }, Point(okay))
      assert.same({ "LEFT", f, "BOTTOM", 5, 32 }, Point(cancel))
      assert.equal("Okay", okay:GetText())
      assert.equal("Okay", okay.Text:GetText())
      assert.equal("Cancel", cancel:GetText())
    end)

    it("labels Okay and Cancel from Blizzard's strings, with English fallbacks", function()
      _G.OKAY, _G.CANCEL = "D'accord", "Annuler"
      Panel()
      Q.Open(20)
      assert.equal("D'accord", Q.GetFrame().okayButton:GetText())
      assert.equal("Annuler", Q.GetFrame().cancelButton:GetText())
      ns = wow.LoadAndInit()
      Q = ns.AHQuantityPicker
      _G.OKAY, _G.CANCEL = nil, ""
      Panel()
      Q.Open(20)
      assert.equal("Okay", Q.GetFrame().okayButton:GetText())
      assert.equal("Cancel", Q.GetFrame().cancelButton:GetText())
    end)

    it("falls back to plain labelled buttons without UIPanelButtonTemplate; they still work", function()
      wow.missingTemplates.UIPanelButtonTemplate = true
      local _, panel = Panel()
      Q.Open(20)
      local f = Q.GetFrame()
      for _, b in ipairs({ f.okayButton, f.cancelButton }) do
        assert.is_nil(b.template)
        assert.is_false(b.templated)
        assert.same({ 64, 24 }, { b:GetSize() })
        assert.equal("GameFontNormal", b.label.template)
      end
      assert.equal("Okay", f.okayButton.label:GetText())
      assert.equal("Cancel", f.cancelButton.label:GetText())
      f.rightArrow.scripts.OnClick(f.rightArrow, "LeftButton", false)
      f.okayButton.scripts.OnClick(f.okayButton, "LeftButton", false)
      assert.is_false(Q.IsOpen())
      assert.equal(2, panel.BuyDisplay.QuantityInput:GetQuantity())
    end)

    it("starts at the box's amount clamped to 1...max", function()
      local ah, panel = Panel(50)
      wow.TypeCommodityQuantity(ah, 7)
      assert.is_true(Q.Open(20))
      assert.equal(7, Q.GetValue())
      assert.equal(20, Q.GetMax())
      assert.equal("7", Q.GetFrame().amount:GetText())
      Q.Close()
      Q.Open(5)
      assert.equal(5, Q.GetValue())
      Q.Close()
      panel.BuyDisplay.QuantityInput.InputBox:SetText("")
      assert.equal(0, panel.BuyDisplay.QuantityInput:GetQuantity())
      Q.Open(20)
      assert.equal(1, Q.GetValue())
      Q.Close()
      local secret = 3
      _G.issecretvalue = function(v) return v == secret end
      wow.TypeCommodityQuantity(ah, 3)
      Q.Open(20)
      assert.equal(1, Q.GetValue()) -- an unreadable box counts as empty
    end)

    it("builds the frame once and reuses it", function()
      Panel()
      Q.Open(20)
      local f = Q.GetFrame()
      Q.Close()
      Q.Open(20)
      assert.equal(f, Q.GetFrame())
    end)
  end)

  describe("mouse (AC11, AC12)", function()
    local function Click(button)
      button.scripts.OnClick(button, "LeftButton", false)
    end

    it("the arrows step by 1 and disable at the ends", function()
      Panel()
      Q.Open(3)
      local f = Q.GetFrame()
      assert.is_false(f.leftArrow:IsEnabled())
      assert.is_true(f.rightArrow:IsEnabled())
      Click(f.rightArrow)
      assert.equal(2, Q.GetValue())
      assert.equal("2", f.amount:GetText())
      assert.is_true(f.leftArrow:IsEnabled())
      Click(f.rightArrow)
      assert.equal(3, Q.GetValue())
      assert.is_false(f.rightArrow:IsEnabled())
      Click(f.rightArrow) -- the script is never reached by a disabled button; still clamps if it were
      assert.equal(3, Q.GetValue())
      Click(f.leftArrow)
      Click(f.leftArrow)
      Click(f.leftArrow)
      assert.equal(1, Q.GetValue())
      assert.is_false(f.leftArrow:IsEnabled())
    end)

    it("with max 1 both arrows are disabled and Okay applies 1", function()
      local ah, panel = Panel(1)
      wow.TypeCommodityQuantity(ah, 1)
      Q.Open(1)
      local f = Q.GetFrame()
      assert.is_false(f.leftArrow:IsEnabled())
      assert.is_false(f.rightArrow:IsEnabled())
      Click(f.okayButton)
      assert.is_false(Q.IsOpen())
      assert.equal(1, panel.BuyDisplay.QuantityInput:GetQuantity())
    end)

    it("Okay applies the amount as typed (box, price, total, list) and closes", function()
      local ah, panel = Panel()
      wow.TypeCommodityQuantity(ah, 6)
      local typed = State(panel)
      wow.TypeCommodityQuantity(ah, 4)
      Q.Open(20)
      Click(Q.GetFrame().rightArrow)
      Click(Q.GetFrame().rightArrow)
      Click(Q.GetFrame().okayButton)
      assert.is_false(Q.IsOpen())
      assert.is_false(Q.GetFrame():IsShown())
      assert.same(typed, State(panel))
      assert.same({ 6, 30, 180, 6, true }, typed)
    end)

    it("Cancel closes and leaves the box unchanged", function()
      local ah, panel = Panel()
      wow.TypeCommodityQuantity(ah, 4)
      local before = State(panel)
      Q.Open(20)
      Click(Q.GetFrame().rightArrow)
      Click(Q.GetFrame().cancelButton)
      assert.is_false(Q.IsOpen())
      assert.same(before, State(panel))
      assert.is_nil(Q.GetValue())
    end)

    it("there is no mouse way to open it: nothing opens until Open is called", function()
      Panel()
      assert.is_nil(Q.GetFrame())
      assert.is_false(Q.IsOpen())
    end)
  end)

  describe("Open, Close, Confirm, SetMax and StepBy", function()
    it("Open does nothing and raises nothing without a buy panel (AC17)", function()
      assert.has_no.errors(function() assert.is_false(Q.Open(20)) end)
      assert.is_nil(Q.GetFrame())
      local ah = wow.MakeAuctionHouse()
      assert.is_false(Q.Open(20))
      local panel = wow.MakeCommoditiesBuyFrame(ah)
      panel:Hide()
      assert.is_false(Q.Open(20))
      panel:Show()
      panel.BuyDisplay.QuantityInput.InputBox = nil
      assert.is_false(Q.Open(20))
      assert.is_false(Q.IsOpen())
      _G.AuctionHouseFrame = setmetatable({}, { __index = function() error("boom") end })
      assert.has_no.errors(function() assert.is_false(Q.Open(20)) end)
      assert.same({}, wow.auctionHouseAPIReads)
    end)

    it("Open is refused in combat (flag or lockdown) and for an unusable max", function()
      Panel()
      wow.FireEvent("PLAYER_REGEN_DISABLED")
      assert.is_false(Q.Open(20))
      wow.FireEvent("PLAYER_REGEN_ENABLED")
      wow.inCombat = true
      assert.is_false(Q.Open(20))
      wow.inCombat = false
      for _, bad in ipairs({ 0, -3, 0.5, "20", 0 / 0 }) do
        assert.is_false(Q.Open(bad))
      end
      assert.is_false(Q.Open(nil))
      assert.is_false(Q.IsOpen())
      assert.is_true(Q.Open(20))
    end)

    it("Open does nothing while already open", function()
      local ah = Panel()
      Q.Open(20)
      Q.StepBy(3)
      wow.TypeCommodityQuantity(ah, 9)
      assert.is_false(Q.Open(5))
      assert.equal(4, Q.GetValue())
      assert.equal(20, Q.GetMax())
    end)

    it("Open survives a frame build that raises", function()
      Panel()
      local original = _G.CreateFrame
      _G.CreateFrame = function() error("boom") end
      assert.has_no.errors(function() assert.is_false(Q.Open(20)) end)
      _G.CreateFrame = original
      assert.is_true(Q.Open(20))
    end)

    it("Close works in combat and never touches the box", function()
      local _, panel = Panel()
      Q.Open(20)
      Q.StepBy(5)
      -- Lockdown without the event: PLAYER_REGEN_DISABLED itself closes the picker (T6).
      wow.inCombat = true
      assert.is_true(Q.Close())
      assert.is_false(Q.IsOpen())
      assert.equal(1, panel.BuyDisplay.QuantityInput:GetQuantity())
      assert.is_false(Q.Close())
    end)

    it("Confirm is refused in combat and leaves the picker open", function()
      local _, panel = Panel()
      Q.Open(20)
      Q.StepBy(2)
      -- Lockdown without the event: PLAYER_REGEN_DISABLED itself closes the picker (T6).
      wow.inCombat = true
      assert.is_false(Q.Confirm())
      assert.is_true(Q.IsOpen())
      assert.equal(1, panel.BuyDisplay.QuantityInput:GetQuantity())
      wow.inCombat = false
      assert.is_true(Q.Confirm())
      assert.equal(3, panel.BuyDisplay.QuantityInput:GetQuantity())
    end)

    it("Confirm does nothing when the panel went away (the picker stays for the caller to close)", function()
      local ah = Panel()
      Q.Open(20)
      ah.Tabs[1]:Click()
      assert.is_false(Q.Confirm())
      assert.is_true(Q.IsOpen())
      Q.Close()
      assert.is_false(Q.Confirm())
    end)

    it("SetMax clamps the amount down and updates the arrows; out of combat, while open", function()
      Panel()
      assert.is_false(Q.SetMax(5))
      Q.Open(20)
      Q.StepBy(9)
      assert.equal(10, Q.GetValue())
      assert.is_true(Q.SetMax(30))
      assert.equal(10, Q.GetValue())
      assert.is_true(Q.SetMax(6))
      assert.equal(6, Q.GetValue())
      assert.equal("6", Q.GetFrame().amount:GetText())
      assert.is_false(Q.GetFrame().rightArrow:IsEnabled())
      assert.is_false(Q.SetMax(0))
      assert.equal(6, Q.GetMax())
      -- Lockdown without the event: PLAYER_REGEN_DISABLED itself closes the picker (T6).
      wow.inCombat = true
      assert.is_false(Q.SetMax(2))
      assert.equal(6, Q.GetValue())
    end)

    it("StepBy steps ±1 and ±10 within the range and is nil while closed", function()
      Panel()
      assert.is_nil(Q.StepBy(1))
      Q.Open(25)
      assert.equal(11, Q.StepBy(10))
      assert.equal(21, Q.StepBy(10))
      assert.equal(25, Q.StepBy(10))
      assert.equal(24, Q.StepBy(-1))
      assert.equal(14, Q.StepBy(-10))
      assert.equal(1, Q.StepBy(-100))
    end)

    it("the picker reads no C_AuctionHouse key", function()
      Panel()
      Q.Open(20)
      Q.StepBy(1)
      Q.SetMax(10)
      Q.Confirm()
      assert.same({}, wow.auctionHouseAPIReads)
    end)
  end)
end)

---------------------------------------------------------------------------
-- Spec 020 T6: the setting, the (X) Quantity prompt, X/A/B and the auto-close paths
---------------------------------------------------------------------------
describe("AHQuantityPicker prompt and bindings (spec 020 T6)", function()
  local ns, Q, ah, panel
  local PROMPT_FOOTER = "SofaboundAHQuantityPromptFooter"
  local ACTION = {
    X = "CLICK SofaboundAHQuantity_X:LeftButton",
    A = "CLICK SofaboundAHQuantity_A:LeftButton",
    B = "CLICK SofaboundAHQuantity_B:LeftButton",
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
    Q = ns.AHQuantityPicker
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
    it("sets up on ADDON_LOADED: named 1x1 key buttons, the hidden prompt footer under the panel, nothing bound",
      function()
      Init()
      assert.is_nil(Q.GetStatus())
      LoadAH()
      assert.equal("done", Q.GetStatus())
      for _, suffix in ipairs({ "X", "A", "B" }) do
        local button = _G["SofaboundAHQuantity_" .. suffix]
        assert.is_table(button, suffix)
        assert.equal("Button", button.frameType)
        assert.same({ 1, 1 }, { button:GetSize() })
        assert.equal(0, button:GetAlpha())
        assert.is_false(button:IsMouseEnabled())
        assert.same({ "AnyDown", "AnyUp" }, button.registeredClicks)
        assert.is_false(button:IsProtected())
      end
      local footer = Footer()
      assert.equal(panel, footer.parent)
      assert.same({ "TOPLEFT", panel, "BOTTOMLEFT", 0, 0 }, { footer:GetPoint(1) })
      assert.is_false(footer:IsShown())
      AssertIdle()
      assert.same({}, wow.blocked)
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
      Q.StepBy(4)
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

  describe("X opens, A applies, B cancels (AC10, AC12)", function()
    it("X opens the picker above the box at the box's amount; A/B bound, X and the prompt gone", function()
      Ready()
      wow.TypeCommodityQuantity(ah, 7)
      OpenWithX()
      assert.equal(7, Q.GetValue())
      assert.equal(20, Q.GetMax())
      assert.same({ "BOTTOMLEFT", Box().InputBox, "TOPLEFT", 0, 0 }, { Q.GetFrame():GetPoint(1) })
      AssertPickerBound()
      assert.is_false(wow.PressKey("PAD3")) -- a second X: nothing bound
      assert.is_true(Q.IsOpen())
    end)

    it("X starts at 1 for an empty box and the supply is the maximum", function()
      Ready(5)
      Box().InputBox:SetText("")
      OpenWithX()
      assert.equal(1, Q.GetValue())
      assert.equal(5, Q.GetMax())
    end)

    it("A applies the amount as typed and closes; the prompt and X come back", function()
      Ready()
      OpenWithX()
      Q.StepBy(3)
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
      Q.StepBy(5)
      assert.is_true(wow.PressKey("PAD2"))
      assert.is_false(Q.IsOpen())
      assert.equal(2, Box():GetQuantity())
      AssertReady()
    end)

    it("the mouse Cancel and Okay buttons also bring the prompt back", function()
      Ready()
      OpenWithX()
      Q.GetFrame().cancelButton:Click()
      AssertReady()
      OpenWithX()
      Q.GetFrame().okayButton:Click()
      AssertReady()
    end)

    it("a key acts only on a release whose press it got", function()
      Ready()
      wow.ReleaseKey("PAD3")
      assert.is_false(Q.IsOpen())
      OpenWithX()
      Q.StepBy(2)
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
      Q.StepBy(6)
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
      assert.equal(mine, OwnerOf("PAD1", "SofaboundAHQuantity_A"))
      Q.Close()
      panel.BuyDisplay.BuyButton:Click()
      local buy = OwnerOf("PAD1", "SofaboundAHBuyConfirmA")
      assert.is_not_nil(buy)
      assert.not_equal(mine, buy)
      assert.not_equal(tabs, buy)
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

    it("a mode change while the editor is shown drops the old keys", function()
      Ready()
      OpenWithX()
      ns.RingEditor.IsShown = function() return true end
      wow.SetGamepadFocus(nil, false)
      assert.is_false(Q.IsOpen())
      assert.not_equal(ACTION.A, Action("PAD1"))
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
end)
