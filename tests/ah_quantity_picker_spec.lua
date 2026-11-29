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
      wow.FireEvent("PLAYER_REGEN_DISABLED")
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
      wow.FireEvent("PLAYER_REGEN_DISABLED")
      assert.is_false(Q.Confirm())
      assert.is_true(Q.IsOpen())
      assert.equal(1, panel.BuyDisplay.QuantityInput:GetQuantity())
      wow.FireEvent("PLAYER_REGEN_ENABLED")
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
      wow.FireEvent("PLAYER_REGEN_DISABLED")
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
