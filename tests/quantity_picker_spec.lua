local wow = require("tests.wow_stubs")

-- Spec 027 T1: the reusable quantity picker (QuantityPicker.lua). Modelled on spec 020's picker tests in
-- ah_quantity_picker_spec.lua; the anchor here is a plain frame, and the callbacks are the test's own.
describe("QuantityPicker (spec 027 T1)", function()
  local ns, Q, anchor, log
  local NONE = {} -- stands for nil in Opts overrides
  local ACTION = {
    A = "CLICK SofaboundQuantityPicker_A:LeftButton", B = "CLICK SofaboundQuantityPicker_B:LeftButton",
    Left = "CLICK SofaboundQuantityPicker_Left:LeftButton", Right = "CLICK SofaboundQuantityPicker_Right:LeftButton",
    LB = "CLICK SofaboundQuantityPicker_LB:LeftButton", RB = "CLICK SofaboundQuantityPicker_RB:LeftButton",
    -- Spec 027 F1: D-pad up/down go to buttons that do nothing.
    Up = "CLICK SofaboundQuantityPicker_Up:LeftButton", Down = "CLICK SofaboundQuantityPicker_Down:LeftButton",
  }
  local KEY_OF = { A = "PAD1", B = "PAD2", Left = "PADDLEFT", Right = "PADDRIGHT", LB = "PADLSHOULDER",
    RB = "PADRSHOULDER", Up = "PADDUP", Down = "PADDDOWN" }
  local PLUS_MINUS_10 = "\194\177" .. "10"

  local function Action(key) return _G.GetBindingAction(key, true) end
  local function Poll() wow.RunOnUpdate(0.25) end
  --- Advances time in 0.1 s client frames.
  local function Frames(n)
    for _ = 1, n do wow.AdvanceTime(0.1) end
  end

  --- Whether every picker key runs our button.
  local function AllBound()
    for suffix, action in pairs(ACTION) do
      if Action(KEY_OF[suffix]) ~= action then return false end
    end
    return true
  end

  --- Whether no picker key runs our button.
  local function NoneBound()
    for suffix, action in pairs(ACTION) do
      if Action(KEY_OF[suffix]) == action then return false end
    end
    return true
  end

  --- The callbacks record what ran, whether the picker was open then and whether A was still ours.
  local function Record(name)
    return function(n)
      log[#log + 1] = n and (name .. " " .. n) or name
      log.open = log.open or {}
      log.open[#log.open + 1] = Q.IsOpen()
      log.bound = log.bound or {}
      log.bound[#log.bound + 1] = Action("PAD1") == ACTION.A
    end
  end

  local function Opts(over)
    local o = {
      anchor = anchor, value = 1, max = 20,
      onConfirm = Record("confirm"), onCancel = Record("cancel"), onOpen = Record("open"), onClose = Record("close"),
    }
    for k, v in pairs(over or {}) do
      if v == NONE then o[k] = nil else o[k] = v end
    end
    return o
  end

  local function Open(over)
    assert.is_true(Q.Open(Opts(over)))
  end

  local function Point(region, index)
    return { region:GetPoint(index) }
  end

  local function Click(button)
    button.scripts.OnClick(button, "LeftButton", false)
  end

  local function Footer() return _G.SofaboundQuantityPickerFooter end

  before_each(function()
    ns = wow.LoadAndInit()
    Q = ns.QuantityPicker
    anchor = _G.CreateFrame("Frame", nil, _G.UIParent)
    log = {}
  end)

  after_each(function()
    if not wow.expectErrors then assert.same({}, wow.errors) end
    assert.same({}, wow.blocked)
  end)

  it("loads after ControllerUI and before AHQuantityPicker, right after ChoiceBox", function()
    local pos = {}
    for i, file in ipairs(wow.TocFiles()) do pos[file] = i end
    assert.is_truthy(pos["QuantityPicker.lua"])
    assert.is_true(pos["ControllerUI.lua"] < pos["QuantityPicker.lua"])
    assert.equal(pos["ChoiceBox.lua"] + 1, pos["QuantityPicker.lua"])
    assert.is_true(pos["QuantityPicker.lua"] < pos["AHQuantityPicker.lua"])
  end)

  it("makes no frames and binds nothing until the first Open", function()
    local before, calls = #wow.frames, #wow.overrideCalls
    local fresh = { ControllerUI = ns.ControllerUI, RegisterEvent = function() end }
    assert(loadfile("Sofabound/QuantityPicker.lua"))("Sofabound", fresh)
    assert.is_table(fresh.QuantityPicker)
    assert.equal(before, #wow.frames)
    assert.is_nil(Q.GetFrame())
    assert.is_nil(_G.SofaboundQuantityPicker_A)
    assert.equal(calls, #wow.overrideCalls)
  end)

  -------------------------------------------------------------------------
  -- Pure maths (spec 020's cases, now on the module)
  -------------------------------------------------------------------------
  describe("pure maths", function()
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

    it("StartValue is the value clamped to 1...max (0 or nil gives 1, above max gives max)", function()
      assert.equal(1, Q.StartValue(0, 20))
      assert.equal(1, Q.StartValue(nil, 20))
      assert.equal(7, Q.StartValue(7, 20))
      assert.equal(20, Q.StartValue(25, 20))
      assert.equal(1, Q.StartValue(25, 1))
      assert.equal(2, Q.StartValue(5, 2))
    end)

    it("ArrowStates: left off at 1, right off at max, both off at max 1", function()
      assert.same({ false, true }, { Q.ArrowStates(1, 10) })
      assert.same({ true, true }, { Q.ArrowStates(5, 10) })
      assert.same({ true, false }, { Q.ArrowStates(10, 10) })
      assert.same({ false, false }, { Q.ArrowStates(1, 1) })
      assert.same({ true, false }, { Q.ArrowStates(99, 10) })
      assert.same({ false, true }, { Q.ArrowStates(1, 2) })
      assert.same({ true, false }, { Q.ArrowStates(2, 2) })
    end)

    it("NormalizeMax: whole numbers from 1, capped at 8 digits; nil otherwise", function()
      assert.equal(99999999, Q.MAX_QUANTITY)
      assert.equal(5, Q.NormalizeMax(5.5))
      assert.equal(1, Q.NormalizeMax(1))
      assert.equal(99999999, Q.NormalizeMax(1e12))
      assert.is_nil(Q.NormalizeMax(0))
      assert.is_nil(Q.NormalizeMax(0.5))
      assert.is_nil(Q.NormalizeMax(-3))
      assert.is_nil(Q.NormalizeMax("5"))
      assert.is_nil(Q.NormalizeMax(nil))
      assert.is_nil(Q.NormalizeMax(0 / 0))
      local secret = 12
      _G.issecretvalue = function(v) return v == secret end
      assert.is_nil(Q.NormalizeMax(secret))
    end)

    it("IsValidQuantity: plain whole numbers from 1 to the cap; a secret never counts", function()
      for _, good in ipairs({ 1, 2, 20, 99999999 }) do assert.is_true(Q.IsValidQuantity(good), tostring(good)) end
      for _, bad in ipairs({ 0, -1, 1.5, 100000000, "3", 0 / 0, math.huge }) do
        assert.is_false(Q.IsValidQuantity(bad), tostring(bad))
      end
      assert.is_false(Q.IsValidQuantity(nil))
      assert.is_false(Q.IsValidQuantity({}))
      local secret = 7
      _G.issecretvalue = function(v) return v == secret end
      assert.is_false(Q.IsValidQuantity(secret))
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
          if since then since = since + 0.01 end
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
        assert.same({ 0, 1, nil }, { Q.HoldStep("1", nil) })
        assert.equal(1, (Q.HoldStep(0.45, "x"))) -- junk since counts as "no repeat yet"
        assert.equal(100, (Q.HoldStep(1000, 999)))
      end)
    end)
  end)

  -------------------------------------------------------------------------
  -- Look
  -------------------------------------------------------------------------
  describe("look", function()
    it("matches the stack split popup's layout, anchored to the given frame", function()
      Open()
      local f = Q.GetFrame()
      assert.same({ 172, 96 }, { f:GetSize() })
      assert.equal("HIGH", f:GetFrameStrata())
      assert.is_true(f:IsClampedToScreen())
      assert.is_true(f:IsToplevel())
      assert.is_true(f:IsMouseEnabled())
      assert.is_false(f:IsProtected())
      assert.equal(_G.UIParent, f:GetParent())
      assert.is_nil(f:GetName())
      assert.same({ "BOTTOMLEFT", anchor, "TOPLEFT", 0, 0 }, Point(f))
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
      assert.equal("Cancel", cancel:GetText())
    end)

    it("re-anchors to each Open's anchor", function()
      Open()
      Q.Close()
      local other = _G.CreateFrame("Frame", nil, _G.UIParent)
      Open({ anchor = other })
      assert.same({ "BOTTOMLEFT", other, "TOPLEFT", 0, 0 }, Point(Q.GetFrame()))
      assert.equal(1, Q.GetFrame():GetNumPoints())
    end)

    it("labels Okay and Cancel from Blizzard's strings, with English fallbacks", function()
      _G.OKAY, _G.CANCEL = "D'accord", "Annuler"
      Open()
      assert.equal("D'accord", Q.GetFrame().okayButton:GetText())
      assert.equal("Annuler", Q.GetFrame().cancelButton:GetText())
      ns = wow.LoadAndInit()
      Q = ns.QuantityPicker
      _G.OKAY, _G.CANCEL = nil, ""
      Open()
      assert.equal("Okay", Q.GetFrame().okayButton:GetText())
      assert.equal("Cancel", Q.GetFrame().cancelButton:GetText())
    end)

    it("falls back to plain labelled buttons without UIPanelButtonTemplate; they still work", function()
      wow.missingTemplates.UIPanelButtonTemplate = true
      Open()
      local f = Q.GetFrame()
      for _, b in ipairs({ f.okayButton, f.cancelButton }) do
        assert.is_nil(b.template)
        assert.is_false(b.templated)
        assert.same({ 64, 24 }, { b:GetSize() })
        assert.equal("GameFontNormal", b.label.template)
      end
      assert.equal("Okay", f.okayButton.label:GetText())
      assert.equal("Cancel", f.cancelButton.label:GetText())
      Click(f.rightArrow)
      Click(f.okayButton)
      assert.is_false(Q.IsOpen())
      assert.same({ "open", "confirm 2", "close" }, { log[1], log[2], log[3] })
    end)

    it("builds the frame and the key buttons once and reuses them", function()
      Open()
      local f, a = Q.GetFrame(), _G.SofaboundQuantityPicker_A
      local frames = #wow.frames
      Q.Close()
      Open()
      assert.equal(f, Q.GetFrame())
      assert.equal(a, _G.SofaboundQuantityPicker_A)
      assert.equal(frames, #wow.frames)
    end)
  end)

  -------------------------------------------------------------------------
  -- AC3: values, steps, callbacks, SetMax, refusals, combat
  -------------------------------------------------------------------------
  describe("start value (AC3)", function()
    local cases = {
      { "box 0", 0, 20, 1 }, { "nil", NONE, 20, 1 }, { "above max", 25, 20, 20 }, { "inside", 7, 20, 7 },
      { "max 2", 5, 2, 2 }, { "max 1", 3, 1, 1 }, { "a fraction", 3.7, 20, 3 }, { "junk", "5", 20, 1 },
    }
    for _, c in ipairs(cases) do
      it("starts clamped: " .. c[1], function()
        Open({ value = c[2], max = c[3] })
        assert.equal(c[4], Q.GetValue())
        assert.equal(tostring(c[4]), Q.GetFrame().amount:GetText())
      end)
    end

    it("a secret start value counts as 1; the max is normalized", function()
      local secret = 9
      _G.issecretvalue = function(v) return v == secret end
      Open({ value = secret, max = 30.8 })
      assert.equal(1, Q.GetValue())
      assert.equal(30, Q.GetMax())
    end)

    it("GetValue and GetMax are nil while closed", function()
      assert.is_nil(Q.GetValue())
      Open({ value = 4 })
      Q.Close()
      assert.is_nil(Q.GetValue())
      assert.is_nil(Q.GetMax())
    end)
  end)

  describe("mouse (AC3)", function()
    it("the arrows step by 1 and disable at the ends (max 2)", function()
      Open({ max = 2 })
      local f = Q.GetFrame()
      assert.is_false(f.leftArrow:IsEnabled())
      assert.is_true(f.rightArrow:IsEnabled())
      Click(f.rightArrow)
      assert.equal(2, Q.GetValue())
      assert.equal("2", f.amount:GetText())
      assert.is_true(f.leftArrow:IsEnabled())
      assert.is_false(f.rightArrow:IsEnabled())
      Click(f.rightArrow) -- a disabled button never runs its script; still clamps if it did
      assert.equal(2, Q.GetValue())
      Click(f.leftArrow)
      Click(f.leftArrow)
      assert.equal(1, Q.GetValue())
      assert.is_false(f.leftArrow:IsEnabled())
    end)

    it("with max 1 both arrows are disabled and Okay confirms 1", function()
      Open({ max = 1, value = 1 })
      local f = Q.GetFrame()
      assert.is_false(f.leftArrow:IsEnabled())
      assert.is_false(f.rightArrow:IsEnabled())
      Click(f.okayButton)
      assert.is_false(Q.IsOpen())
      assert.same({ "open", "confirm 1", "close" }, { log[1], log[2], log[3] })
    end)

    it("Okay calls onConfirm with the value, then onClose; Cancel calls onCancel, then onClose", function()
      Open({ value = 4 })
      Click(Q.GetFrame().rightArrow)
      Click(Q.GetFrame().rightArrow)
      Click(Q.GetFrame().okayButton)
      assert.same({ "open", "confirm 6", "close" }, { log[1], log[2], log[3], log[4] })
      log = {}
      Open({ value = 4 })
      Click(Q.GetFrame().rightArrow)
      Click(Q.GetFrame().cancelButton)
      assert.is_false(Q.IsOpen())
      assert.same({ "open", "cancel", "close" }, { log[1], log[2], log[3], log[4] })
    end)
  end)

  describe("Open, Close, Confirm, SetMax and StepBy (AC3)", function()
    it("Open is refused in combat (flag or lockdown), without an anchor, without opts and for an unusable max",
      function()
        wow.FireEvent("PLAYER_REGEN_DISABLED")
        assert.is_false(Q.Open(Opts()))
        wow.FireEvent("PLAYER_REGEN_ENABLED")
        wow.inCombat = true
        assert.is_false(Q.Open(Opts()))
        wow.inCombat = false
        local secret = 33
        _G.issecretvalue = function(v) return v == secret end
        for _, bad in ipairs({ 0, -3, 0.5, "20", 0 / 0, NONE, secret }) do
          assert.is_false(Q.Open(Opts({ max = bad })), tostring(bad))
        end
        assert.is_false(Q.Open(Opts({ anchor = NONE })))
        assert.is_false(Q.Open(Opts({ anchor = "UIParent" })))
        assert.is_false(Q.Open(nil))
        assert.is_false(Q.Open("x"))
        assert.is_false(Q.IsOpen())
        assert.same({}, log)
        assert.same({}, wow.overrideCalls)
        Open()
      end)

    it("Open is refused without the binding functions", function()
      _G.SetOverrideBindingClick = nil
      assert.is_false(Q.Open(Opts()))
      assert.is_false(Q.IsOpen())
    end)

    it("Open survives a frame build that raises, and a bad anchor", function()
      local original = _G.CreateFrame
      _G.CreateFrame = function() error("boom") end
      assert.has_no.errors(function() assert.is_false(Q.Open(Opts())) end)
      _G.CreateFrame = original
      assert.has_no.errors(function() assert.is_false(Q.Open(Opts({ anchor = { "not a frame" } }))) end)
      assert.is_false(Q.IsOpen())
      assert.is_true(NoneBound())
      Open()
      assert.is_true(AllBound())
      assert.same({ "open" }, { log[1], log[2] })
    end)

    it("a second Open while open returns false and changes nothing; the first caller's callbacks stay", function()
      Open({ value = 4 })
      local second = {}
      local function Mark(name) return function() second[#second + 1] = name end end
      assert.is_false(Q.Open({ anchor = _G.CreateFrame("Frame"), value = 9, max = 5, onConfirm = Mark("confirm"),
        onCancel = Mark("cancel"), onOpen = Mark("open"), onClose = Mark("close") }))
      assert.equal(4, Q.GetValue())
      assert.equal(20, Q.GetMax())
      assert.same({ "BOTTOMLEFT", anchor, "TOPLEFT", 0, 0 }, Point(Q.GetFrame()))
      wow.PressKey("PAD1")
      assert.same({}, second)
      assert.same({ "open", "confirm 4", "close" }, { log[1], log[2], log[3] })
    end)

    it("Close closes as Cancel, works in combat, and is false while closed", function()
      Open()
      wow.inCombat = true -- lockdown without the event
      assert.is_true(Q.Close())
      assert.is_false(Q.IsOpen())
      assert.is_false(Q.Close())
      assert.same({ "open", "cancel", "close" }, { log[1], log[2], log[3], log[4] })
      wow.inCombat = false
      wow.FireEvent("PLAYER_REGEN_ENABLED")
      assert.is_true(NoneBound())
    end)

    it("Confirm is refused in combat and leaves the picker open", function()
      Open()
      Q.StepBy(2)
      wow.inCombat = true -- lockdown without the event
      assert.is_false(Q.Confirm())
      assert.is_true(Q.IsOpen())
      wow.inCombat = false
      assert.is_true(Q.Confirm())
      assert.same({ "open", "confirm 3", "close" }, { log[1], log[2], log[3] })
      assert.is_false(Q.Confirm())
    end)

    it("onConfirm returning false leaves it open (value, max, keys, footer); no onClose", function()
      local answer = false
      Open({ value = 3, max = 9, onConfirm = function(n)
        log[#log + 1] = "confirm " .. n
        return answer
      end })
      Q.StepBy(1)
      wow.PressKey("PAD1")
      assert.is_true(Q.IsOpen())
      assert.equal(4, Q.GetValue())
      assert.equal(9, Q.GetMax())
      assert.equal("4", Q.GetFrame().amount:GetText())
      assert.is_true(AllBound())
      assert.is_true(Footer():IsShown())
      assert.same({ "open", "confirm 4" }, { log[1], log[2], log[3] })
      wow.PressKey("PAD1") -- still ours, still refused
      assert.same({ "open", "confirm 4", "confirm 4" }, { log[1], log[2], log[3], log[4] })
      answer = nil -- anything but false counts as done
      wow.PressKey("PAD1")
      assert.is_false(Q.IsOpen())
      assert.same({ "confirm 4", "close" }, { log[4], log[5] })
      assert.is_true(NoneBound())
    end)

    it("onConfirm runs while the picker is still open, with its keys bound", function()
      Open({ value = 5, onConfirm = Record("confirm") })
      wow.PressKey("PAD1")
      assert.same({ "open", "confirm 5", "close" }, { log[1], log[2], log[3], log[4] })
      assert.same({ true, true, false }, log.open)
      assert.same({ true, true, false }, log.bound)
    end)

    it("a Close() inside an onConfirm that returns false leaves it closed: one onCancel, one onClose", function()
      Open({ onConfirm = function(n)
        log[#log + 1] = "confirm " .. n
        assert.is_true(Q.Close())
        return false
      end })
      assert.is_false(Q.Confirm())
      assert.is_false(Q.IsOpen())
      assert.is_false(Q.GetFrame():IsShown())
      assert.is_true(NoneBound())
      assert.same({ "open", "confirm 1", "cancel", "close" }, { log[1], log[2], log[3], log[4], log[5] })
      Poll()
      assert.is_true(NoneBound())
      assert.equal(4, #log)
    end)

    it("an onConfirm that closes it and opens another picker: the new picker stays, untouched", function()
      local second = {}
      Open({ onConfirm = function()
        Q.Close()
        assert.is_true(Q.Open({ anchor = anchor, max = 3, onCancel = function() second[#second + 1] = "cancel" end,
          onClose = function() second[#second + 1] = "close" end }))
        return true
      end })
      assert.is_false(Q.Confirm())
      assert.same({ "open", "cancel", "close" }, { log[1], log[2], log[3], log[4] })
      assert.is_true(Q.IsOpen()) -- the second caller's picker
      assert.equal(3, Q.GetMax())
      assert.is_true(AllBound())
      assert.same({}, second)
      Q.Close()
      assert.same({ "cancel", "close" }, second)
      assert.equal(3, #log)
    end)

    it("an Open from inside onConfirm is refused (the picker is still open)", function()
      local opened
      Open({ onConfirm = function()
        opened = Q.Open({ anchor = anchor, max = 3 })
      end })
      assert.is_true(Q.Confirm())
      assert.is_false(opened)
      assert.is_false(Q.IsOpen())
    end)

    it("a re-entrant Okay from inside onConfirm is refused", function()
      local inner
      local calls = 0
      Open({ onConfirm = function()
        calls = calls + 1
        inner = Q.Confirm()
      end })
      assert.is_true(Q.Confirm())
      assert.is_false(inner)
      assert.equal(1, calls)
      assert.same({ "open", "close" }, { log[1], log[2], log[3] })
    end)

    it("a refused Okay keeps a held D-pad repeating and sets no bindings again", function()
      Open({ max = 1000, onConfirm = function() return false end })
      wow.KeyDown("PADDRIGHT")
      assert.equal(2, Q.GetValue())
      local mark = #wow.overrideCalls
      wow.PressKey("PAD1")
      assert.is_true(Q.IsOpen())
      assert.equal(mark, #wow.overrideCalls)
      Frames(4) -- 0.4 s: the first repeat
      assert.equal(3, Q.GetValue())
      wow.ReleaseKey("PADDRIGHT")
      assert.equal(mark, #wow.overrideCalls)
      assert.is_true(AllBound())
      assert.same({ "open" }, { log[1], log[2] })
    end)

    it("SetMax lower clamps, higher keeps; unchanged or closed is false", function()
      assert.is_false(Q.SetMax(5))
      Open()
      Q.StepBy(9)
      assert.equal(10, Q.GetValue())
      assert.is_true(Q.SetMax(30))
      assert.equal(10, Q.GetValue())
      assert.equal(30, Q.GetMax())
      assert.is_false(Q.SetMax(30))
      assert.is_true(Q.SetMax(6.5))
      assert.equal(6, Q.GetValue())
      assert.equal(6, Q.GetMax())
      assert.equal("6", Q.GetFrame().amount:GetText())
      assert.is_false(Q.GetFrame().rightArrow:IsEnabled())
      assert.is_true(Q.IsOpen())
      assert.same({ "open" }, { log[1], log[2] })
    end)

    local secretMax = {}
    for what, bad in pairs({ ["0"] = 0, ["0.5"] = 0.5, ["-1"] = -1, ["nil"] = NONE, ["a secret"] = secretMax,
      ["a string"] = "5" }) do
      it("SetMax " .. what .. " closes as Cancel", function()
        _G.issecretvalue = function(v) return v == secretMax end
        Open()
        if bad == NONE then bad = nil end
        assert.is_true(Q.SetMax(bad))
        assert.is_false(Q.IsOpen())
        assert.same({ "open", "cancel", "close" }, { log[1], log[2], log[3], log[4] })
        assert.is_true(NoneBound())
      end)
    end

    it("SetMax does nothing in combat", function()
      Open()
      Q.StepBy(5)
      wow.inCombat = true -- lockdown without the event
      assert.is_false(Q.SetMax(2))
      assert.is_false(Q.SetMax(0))
      assert.equal(6, Q.GetValue())
      assert.is_true(Q.IsOpen())
      wow.inCombat = false
    end)

    it("StepBy steps within the range and is nil while closed", function()
      assert.is_nil(Q.StepBy(1))
      Open({ max = 25 })
      assert.equal(11, Q.StepBy(10))
      assert.equal(21, Q.StepBy(10))
      assert.equal(25, Q.StepBy(10))
      assert.equal(24, Q.StepBy(-1))
      assert.equal(14, Q.StepBy(-10))
      assert.equal(1, Q.StepBy(-100))
    end)
  end)

  describe("A and B (AC3)", function()
    it("A calls onConfirm(value) once, then closes and calls onClose", function()
      Open({ value = 5 })
      assert.is_true(wow.PressKey("PAD1"))
      assert.is_false(Q.IsOpen())
      assert.same({ "open", "confirm 5", "close" }, { log[1], log[2], log[3], log[4] })
      assert.is_true(NoneBound())
    end)

    it("B calls onCancel then onClose, and nothing else", function()
      Open({ value = 5 })
      Q.StepBy(3)
      wow.PressKey("PAD2")
      assert.is_false(Q.IsOpen())
      assert.same({ "open", "cancel", "close" }, { log[1], log[2], log[3], log[4] })
      assert.is_true(NoneBound())
    end)

    it("a key acts only on a release whose press it got", function()
      Open()
      wow.ReleaseKey("PAD1")
      assert.is_true(Q.IsOpen())
      wow.ReleaseKey("PAD2")
      assert.is_true(Q.IsOpen())
      wow.KeyDown("PAD2")
      assert.is_true(Q.IsOpen()) -- acts on the release
      wow.ReleaseKey("PAD2")
      assert.is_false(Q.IsOpen())
    end)
  end)

  describe("stepping keys (AC3)", function()
    it("binds A, B, D-pad left/right and LB/RB while open, as named 1x1 AnyDown/AnyUp buttons; none while closed",
      function()
        assert.is_true(NoneBound())
        Open()
        assert.is_true(AllBound())
        for suffix in pairs(ACTION) do
          local button = _G["SofaboundQuantityPicker_" .. suffix]
          assert.same({ 1, 1 }, { button:GetSize() })
          assert.equal(0, button:GetAlpha())
          assert.is_false(button:IsMouseEnabled())
          assert.same({ "AnyDown", "AnyUp" }, button.registeredClicks)
          assert.is_false(button:IsProtected())
          assert.is_nil(button.template)
        end
        wow.PressKey("PAD2")
        assert.is_true(NoneBound())
      end)

    it("a D-pad tap steps by 1 on the press, clamped to 1...max with no wrap", function()
      Open({ max = 3 })
      assert.is_true(wow.KeyDown("PADDRIGHT"))
      assert.equal(2, Q.GetValue())
      wow.ReleaseKey("PADDRIGHT")
      wow.PressKey("PADDRIGHT")
      wow.PressKey("PADDRIGHT")
      assert.equal(3, Q.GetValue())
      wow.PressKey("PADDLEFT")
      assert.equal(2, Q.GetValue())
      wow.PressKey("PADDLEFT")
      wow.PressKey("PADDLEFT")
      assert.equal(1, Q.GetValue())
      assert.is_false(Q.GetFrame().leftArrow:IsEnabled())
      assert.is_true(Q.GetFrame().rightArrow:IsEnabled())
    end)

    it("holding repeats: first at 0.4 s, then every 0.1 s, by 10 once held 1.5 s; release stops", function()
      Open({ max = 1000 })
      wow.KeyDown("PADDRIGHT")
      assert.equal(2, Q.GetValue())
      Frames(3) -- 0.3 s
      assert.equal(2, Q.GetValue())
      Frames(1) -- 0.4 s: the first repeat
      assert.equal(3, Q.GetValue())
      Frames(1) -- 0.5 s
      assert.equal(4, Q.GetValue())
      Frames(9) -- 1.4 s
      assert.equal(13, Q.GetValue())
      Frames(1) -- 1.5 s: steps of 10 from now on
      assert.equal(23, Q.GetValue())
      Frames(2)
      assert.equal(43, Q.GetValue())
      wow.ReleaseKey("PADDRIGHT")
      Frames(10)
      assert.equal(43, Q.GetValue())
    end)

    it("a long frame catches up on the repeats it missed", function()
      Open({ max = 1000 })
      wow.KeyDown("PADDRIGHT")
      wow.AdvanceTime(0.7) -- repeats due at 0.4, 0.5, 0.6 and 0.7
      assert.equal(6, Q.GetValue())
    end)

    it("holding left counts down and stops at 1", function()
      Open({ max = 1000, value = 5 })
      wow.KeyDown("PADDLEFT")
      assert.equal(4, Q.GetValue())
      Frames(20)
      assert.equal(1, Q.GetValue())
      wow.ReleaseKey("PADDLEFT")
    end)

    it("pressing the other direction while holding takes over; the first release then changes nothing", function()
      Open({ max = 1000, value = 50 })
      wow.KeyDown("PADDRIGHT")
      Frames(2)
      wow.KeyDown("PADDLEFT")
      assert.equal(50, Q.GetValue())
      wow.ReleaseKey("PADDRIGHT")
      Frames(4) -- left's first repeat at 0.4 s
      assert.equal(49, Q.GetValue())
      wow.ReleaseKey("PADDLEFT")
      Frames(5)
      assert.equal(49, Q.GetValue())
    end)

    it("a release without a press does nothing", function()
      Open()
      wow.ReleaseKey("PADDRIGHT")
      wow.ReleaseKey("PADRSHOULDER")
      Frames(10)
      assert.equal(1, Q.GetValue())
    end)

    it("LB/RB step by 10 per press, clamped with no wrap; the arrows disable at the ends", function()
      Open({ max = 25 })
      wow.PressKey("PADRSHOULDER")
      assert.equal(11, Q.GetValue())
      wow.PressKey("PADRSHOULDER")
      assert.equal(21, Q.GetValue())
      wow.PressKey("PADRSHOULDER")
      assert.equal(25, Q.GetValue())
      assert.is_false(Q.GetFrame().rightArrow:IsEnabled())
      assert.equal("25", Q.GetFrame().amount:GetText())
      wow.PressKey("PADLSHOULDER")
      assert.equal(15, Q.GetValue())
      wow.PressKey("PADLSHOULDER")
      wow.PressKey("PADLSHOULDER")
      assert.equal(1, Q.GetValue())
      assert.is_false(Q.GetFrame().leftArrow:IsEnabled())
      assert.is_true(Q.GetFrame().rightArrow:IsEnabled())
    end)

    it("max 2: each direction works once, A confirms", function()
      Open({ max = 2 })
      wow.PressKey("PADDRIGHT")
      wow.PressKey("PADDRIGHT")
      assert.equal(2, Q.GetValue())
      wow.PressKey("PADLSHOULDER")
      assert.equal(1, Q.GetValue())
      wow.PressKey("PADRSHOULDER")
      assert.equal(2, Q.GetValue())
      wow.PressKey("PAD1")
      assert.same({ "confirm 2", "close" }, { log[2], log[3] })
    end)

    it("max 1: every step stays at 1 and A confirms 1", function()
      Open({ max = 1 })
      wow.PressKey("PADDRIGHT")
      wow.PressKey("PADRSHOULDER")
      wow.PressKey("PADLSHOULDER")
      wow.PressKey("PADDLEFT")
      assert.equal(1, Q.GetValue())
      wow.PressKey("PAD1")
      assert.same({ "confirm 1", "close" }, { log[2], log[3] })
    end)

    describe("a held D-pad stops", function()
      --- Holds D-pad right (amount 2), runs `stop`, opens again if closed and checks no repeat follows.
      local function AssertStopsOn(stop)
        Open({ max = 1000 })
        wow.KeyDown("PADDRIGHT")
        Frames(1)
        stop()
        wow.inCombat = false
        wow.FireEvent("PLAYER_REGEN_ENABLED")
        if not Q.IsOpen() then Open({ max = 1000 }) end
        local before = Q.GetValue()
        Frames(10)
        assert.equal(before, Q.GetValue())
      end

      local paths = {
        ["B cancels"] = function() wow.PressKey("PAD2") end,
        ["A confirms"] = function() wow.PressKey("PAD1") end,
        ["Close is called"] = function() Q.Close() end,
        ["SetMax closes it"] = function() Q.SetMax(0) end,
        ["combat starts"] = function() wow.FireEvent("PLAYER_REGEN_DISABLED") end,
        ["combat starts in lockdown"] = function()
          wow.inCombat = true
          wow.FireEvent("PLAYER_REGEN_DISABLED")
        end,
      }
      for what, stop in pairs(paths) do
        it("when " .. what, function()
          AssertStopsOn(stop)
        end)
      end

      it("when another owner takes the key while it's held", function()
        Open({ max = 1000 })
        wow.KeyDown("PADDRIGHT")
        local other = _G.CreateFrame("Frame")
        _G.SetOverrideBindingClick(other, true, "PADDRIGHT", "SomeoneElse_Right", "LeftButton")
        Frames(10)
        assert.equal(2, Q.GetValue())
        assert.is_true(Q.IsOpen())
      end)

      it("when holdKeys starts holding the keys", function()
        local held = false
        Open({ max = 1000, holdKeys = function() return held end })
        wow.KeyDown("PADDRIGHT")
        held = true
        Q.Refresh()
        Frames(10)
        assert.equal(2, Q.GetValue())
      end)
    end)
  end)

  describe("keys and owner", function()
    --- The owner frame whose override binds `key` to `button`, or nil.
    local function OwnerOf(key, button)
      for owner, keys in pairs(wow.overrideBindings) do
        if keys[key] and keys[key].button == button then return owner end
      end
      return nil
    end

    it("binds on its own owner, which holds only its eight keys; closing leaves other owners' keys alone", function()
      local other = _G.CreateFrame("Frame")
      _G.SetOverrideBindingClick(other, true, "PAD3", "SomeoneElse_X", "LeftButton")
      _G.SetOverrideBindingClick(other, true, "PAD1", "SomeoneElse_A", "LeftButton")
      Open()
      local mine = OwnerOf("PAD1", "SofaboundQuantityPicker_A")
      assert.is_not_nil(mine)
      assert.not_equal(other, mine)
      local count = 0
      for key, binding in pairs(wow.overrideBindings[mine]) do
        count = count + 1
        assert.truthy(binding.button:find("^SofaboundQuantityPicker_"), key)
        assert.is_true(binding.priority)
      end
      assert.equal(8, count)
      for suffix in pairs(ACTION) do
        assert.equal(mine, OwnerOf(KEY_OF[suffix], "SofaboundQuantityPicker_" .. suffix))
      end
      wow.PressKey("PAD2")
      assert.is_nil(wow.overrideBindings[mine])
      assert.equal("CLICK SomeoneElse_X:LeftButton", Action("PAD3"))
      assert.equal("CLICK SomeoneElse_A:LeftButton", Action("PAD1"))
      for _, call in ipairs(wow.overrideCalls) do
        if call.kind == "clear" then assert.equal(mine, call.owner) end
      end
    end)

    it("the poll re-takes a key another owner took; an unchanged poll sets nothing", function()
      Open()
      local mark = #wow.overrideCalls
      Poll()
      Poll()
      assert.equal(mark, #wow.overrideCalls)
      local other = _G.CreateFrame("Frame")
      _G.SetOverrideBindingClick(other, true, "PAD2", "SomeoneElse", "LeftButton")
      assert.not_equal(ACTION.B, Action("PAD2"))
      Poll()
      assert.equal(ACTION.B, Action("PAD2"))
    end)

    it("an event-driven Refresh re-sets the keys; Refresh does nothing while closed", function()
      assert.is_false(Q.Refresh())
      Open()
      local mark = #wow.overrideCalls
      assert.is_true(Q.Refresh())
      assert.is_true(#wow.overrideCalls > mark)
      assert.is_true(AllBound())
    end)

    it("stops polling once closed", function()
      Open()
      Q.Close()
      local mark = #wow.overrideCalls
      local other = _G.CreateFrame("Frame")
      _G.SetOverrideBindingClick(other, true, "PAD1", "SomeoneElse", "LeftButton")
      Poll()
      Poll()
      assert.equal(mark + 1, #wow.overrideCalls)
      assert.equal("CLICK SomeoneElse:LeftButton", Action("PAD1"))
    end)

    it("holdKeys true drops the keys and hides the footer; false brings both back", function()
      local held = true
      Open({ holdKeys = function() return held end })
      assert.is_true(Q.IsOpen())
      assert.is_true(NoneBound())
      assert.is_false(Footer() ~= nil and Footer():IsShown())
      held = false
      Poll()
      assert.is_true(AllBound())
      assert.is_true(Footer():IsVisible())
      held = true
      Poll()
      assert.is_true(NoneBound())
      assert.is_false(Footer():IsShown())
      local mark = #wow.overrideCalls
      Poll()
      assert.equal(mark, #wow.overrideCalls) -- nothing to clear twice
      held = false
      Q.Refresh()
      assert.is_true(AllBound())
      assert.is_true(Footer():IsVisible())
      assert.same({ "open" }, { log[1], log[2] })
    end)

    it("a press made before holdKeys dropped the keys doesn't act on its release afterwards", function()
      local held = false
      Open({ holdKeys = function() return held end })
      wow.KeyDown("PAD2")
      held = true
      Poll()
      held = false
      Poll()
      wow.ReleaseKey("PAD2")
      assert.is_true(Q.IsOpen())
    end)

    it("a holdKeys that calls Close() while the picker opens leaves nothing bound and sends no onOpen", function()
      assert.is_false(Q.Open(Opts({ holdKeys = function()
        Q.Close()
        return false
      end })))
      assert.is_false(Q.IsOpen())
      assert.is_true(NoneBound())
      assert.is_false(Footer() ~= nil and Footer():IsShown())
      assert.same({ "cancel", "close" }, { log[1], log[2], log[3] })
      Poll()
      assert.is_true(NoneBound())
      wow.FireEvent("PLAYER_REGEN_DISABLED")
      wow.inCombat = true
      assert.is_true(NoneBound()) -- nothing carried into combat
      wow.inCombat = false
      wow.FireEvent("PLAYER_REGEN_ENABLED")
    end)

    for _, from in ipairs({ "poll", "event" }) do
      it("a holdKeys that calls Close() on a later Refresh (" .. from .. ") leaves nothing bound", function()
        local closeNow = false
        Open({ holdKeys = function()
          if closeNow then Q.Close() end
          return false
        end })
        assert.is_true(AllBound())
        closeNow = true
        if from == "poll" then
          Poll()
        else
          assert.is_false(Q.Refresh())
        end
        assert.is_false(Q.IsOpen())
        assert.is_true(NoneBound())
        assert.is_false(Footer():IsShown())
        assert.same({ "open", "cancel", "close" }, { log[1], log[2], log[3], log[4] })
        wow.PressKey("PAD1")
        assert.equal(3, #log)
      end)
    end

    it("a holdKeys that raises or returns junk counts as not holding", function()
      Open({ holdKeys = function() error("boom") end })
      assert.is_true(AllBound())
      Q.Close()
      Open({ holdKeys = function() return "yes" end })
      assert.is_true(AllBound())
    end)
  end)

  describe("combat (AC3)", function()
    it("PLAYER_REGEN_DISABLED closes as Cancel and clears the keys; nothing binds in combat", function()
      Open()
      Q.StepBy(4)
      wow.FireEvent("PLAYER_REGEN_DISABLED")
      assert.is_false(Q.IsOpen())
      assert.same({ "open", "cancel", "close" }, { log[1], log[2], log[3], log[4] })
      assert.is_true(NoneBound())
      assert.is_false(Footer():IsShown())
      wow.inCombat = true
      local mark = #wow.overrideCalls
      assert.is_false(Q.Open(Opts()))
      assert.is_false(Q.Refresh())
      Poll()
      wow.PressKey("PAD1")
      assert.equal(mark, #wow.overrideCalls)
      wow.inCombat = false
      wow.FireEvent("PLAYER_REGEN_ENABLED")
      assert.equal(mark, #wow.overrideCalls)
      Open()
    end)

    it("in lockdown the keys stay until PLAYER_REGEN_ENABLED, do nothing, and nothing is blocked", function()
      Open()
      Q.StepBy(4)
      wow.inCombat = true
      wow.FireEvent("PLAYER_REGEN_DISABLED")
      assert.is_false(Q.IsOpen())
      assert.same({ "open", "cancel", "close" }, { log[1], log[2], log[3], log[4] })
      assert.is_true(AllBound()) -- still ours
      assert.same({}, wow.blocked)
      wow.PressKey("PAD1")
      wow.PressKey("PADRSHOULDER")
      wow.KeyDown("PADDRIGHT")
      Frames(5)
      wow.ReleaseKey("PADDRIGHT")
      wow.PressKey("PAD2")
      assert.is_false(Q.IsOpen())
      assert.equal(3, #log)
      assert.same({}, wow.blocked)
      wow.FireEvent("PLAYER_REGEN_ENABLED") -- lockdown still on: wait
      assert.is_true(AllBound())
      wow.inCombat = false
      wow.FireEvent("PLAYER_REGEN_ENABLED")
      assert.is_true(NoneBound())
      assert.same({}, wow.blocked)
    end)
  end)

  describe("callbacks", function()
    it("onCancel and onClose run after IsOpen() is false and the keys are gone (Okay, B, Close, SetMax, combat)",
      function()
      Open()
      wow.PressKey("PAD1")
      Open()
      wow.PressKey("PAD2")
      Open()
      Q.Close()
      Open()
      Q.SetMax(0)
      Open()
      wow.FireEvent("PLAYER_REGEN_DISABLED")
      -- Every callback but onOpen and onConfirm (which run while the picker is open and bound).
      for i, entry in ipairs(log) do
        if entry == "open" or entry:find("^confirm") then
          assert.is_true(log.open[i], i)
          assert.is_true(log.bound[i], i)
        else
          assert.is_false(log.open[i], entry .. " " .. i)
          assert.is_false(log.bound[i], entry .. " " .. i)
        end
      end
      assert.equal(15, #log) -- five opens, three callbacks each
    end)

    it("onOpen runs once per open, after the frame shows and the keys are bound", function()
      Open()
      assert.same({ "open" }, { log[1], log[2] })
      assert.is_true(log.open[1])
      assert.is_true(log.bound[1])
    end)

    for _, name in ipairs({ "onConfirm", "onCancel", "onClose", "onOpen" }) do
      it("a raising " .. name .. " doesn't leave keys bound or the frame shown, and is reported", function()
        wow.expectErrors = true
        Open({ [name] = function() error(name .. " boom") end })
        if name == "onOpen" then
          assert.is_true(Q.IsOpen()) -- a notification; the picker stays usable
          wow.PressKey("PAD2")
        elseif name == "onConfirm" then
          wow.PressKey("PAD1")
          -- A raising onConfirm didn't confirm: closed with onCancel, then onClose.
          assert.same({ "open", "cancel", "close" }, { log[1], log[2], log[3], log[4] })
          assert.same({ true, false, false }, log.open)
        else
          wow.PressKey("PAD2")
        end
        assert.is_false(Q.IsOpen())
        assert.is_false(Q.GetFrame():IsShown())
        assert.is_true(NoneBound())
        assert.is_false(Footer():IsShown())
        assert.equal(1, #wow.errors)
        assert.truthy(tostring(wow.errors[1]):find(name .. " boom", 1, true))
        Open() -- and it opens again
        assert.is_true(AllBound())
      end)
    end

    it("a raising onCancel at PLAYER_REGEN_DISABLED still clears the keys", function()
      wow.expectErrors = true
      Open({ onCancel = function() error("boom") end })
      wow.FireEvent("PLAYER_REGEN_DISABLED")
      assert.is_false(Q.IsOpen())
      assert.is_true(NoneBound())
      assert.equal(1, #wow.errors)
    end)

    it("the closed call's callbacks are dropped: a new Open uses only its own", function()
      Open()
      Q.Close()
      local second = {}
      assert.is_true(Q.Open({ anchor = anchor, max = 5, onCancel = function() second[#second + 1] = "cancel" end }))
      Q.Close()
      assert.same({ "cancel" }, second)
      assert.same({ "open", "cancel", "close" }, { log[1], log[2], log[3], log[4] })
    end)

    it("a callback may open the picker again", function()
      local reopened = false
      Open({ onClose = function()
        if not reopened then
          reopened = true
          assert.is_true(Q.Open(Opts({ value = 7 })))
        end
      end })
      wow.PressKey("PAD2")
      assert.is_true(Q.IsOpen())
      assert.equal(7, Q.GetValue())
      assert.is_true(AllBound())
    end)

    it("hiding the popup directly closes it as Cancel and unbinds; it opens again", function()
      Open()
      wow.KeyDown("PADDRIGHT")
      Q.GetFrame():Hide()
      assert.is_false(Q.IsOpen())
      assert.is_true(NoneBound())
      assert.is_false(Footer():IsShown())
      assert.same({ "open", "cancel", "close" }, { log[1], log[2], log[3], log[4] })
      assert.same({ false, false }, { log.open[2], log.open[3] })
      Frames(10)
      assert.is_nil(Q.GetValue())
      wow.ReleaseKey("PADDRIGHT")
      Open()
      assert.is_true(AllBound())
      assert.equal(4, #log)
    end)

    it("hiding UIParent (the popup's parent) closes it as Cancel and unbinds", function()
      Open()
      _G.UIParent:Hide()
      assert.is_false(Q.IsOpen())
      assert.is_true(NoneBound())
      assert.same({ "open", "cancel", "close" }, { log[1], log[2], log[3], log[4] })
      _G.UIParent:Show()
      assert.is_false(Q.GetFrame():IsShown())
    end)

    it("the normal close paths send their callbacks once (no second close from OnHide)", function()
      Open()
      Q.Close()
      Open()
      wow.PressKey("PAD1")
      Open()
      wow.PressKey("PAD2")
      assert.same({ "open", "cancel", "close", "open", "confirm 1", "close", "open", "cancel", "close" },
        { unpack(log, 1, 10) })
    end)

    it("callbacks that aren't functions are ignored", function()
      assert.is_true(Q.Open({ anchor = anchor, max = 5, onConfirm = "x", onCancel = 1, onOpen = {}, onClose = true,
        holdKeys = "yes" }))
      assert.is_true(AllBound())
      wow.PressKey("PAD1")
      assert.is_false(Q.IsOpen())
    end)
  end)

  -------------------------------------------------------------------------
  -- Spec 027 F1: the focus glow, Blizzard's gamepad cursor, and D-pad up/down
  -------------------------------------------------------------------------
  --- The controller UI fakes (no export needed) in `style` ("Gamepad" by default).
  local function Style(style)
    wow.InstallGamepadUI()
    wow.SetInputStyle(style or "Gamepad")
  end

  describe("focus glow (027 F1)", function()
    local GOLD, BLACK, BLUE, WHITE = { 1, 0.9, 0.4, 1 }, { 0, 0, 0, 1 }, { 0.3, 0.5, 1, 1 }, { 1, 1, 1, 1 }

    local function Glow() return Q.GetFrame().glow end

    it("is hidden in mouse-and-keyboard style", function()
      Style("Mkb")
      Open()
      assert.is_false(Glow():IsShown())
    end)

    it("in gamepad style shows Blizzard's stack split glow over the whole picker, above its buttons", function()
      Style()
      Open()
      local f, glow = Q.GetFrame(), Glow()
      assert.is_true(glow:IsVisible())
      assert.equal(f, glow:GetParent())
      assert.equal(f, glow.allPoints)
      assert.is_false(glow:IsMouseEnabled())
      assert.is_nil(glow:GetName())
      for _, child in ipairs({ f.okayButton, f.cancelButton, f.leftArrow, f.rightArrow }) do
        assert.is_true(glow:GetFrameLevel() > child:GetFrameLevel())
      end
      local texture = glow.texture
      assert.equal("gamepad-uiframemetal-focus", texture:GetAtlas())
      assert.equal("BACKGROUND", texture.layer)
      assert.equal(glow, texture.allPoints)
      assert.equal(0.5, texture:GetScale())
      Q.Close()
      assert.is_false(glow:IsShown())
    end)

    it("follows the style at each open", function()
      Style()
      Open()
      Q.Close()
      Style("Mkb")
      Open()
      assert.is_false(Glow():IsShown())
      Q.Close()
      Style()
      Open()
      assert.is_true(Glow():IsShown())
    end)

    it("is tinted from GamepadFocusStateColor at each open: 1 gold, 2 black, 3 blue, else untinted", function()
      Style()
      for _, case in ipairs({
        { "1", GOLD }, { "2", BLACK }, { "3", BLUE }, { "0", WHITE }, { "4", WHITE }, { "1.5", WHITE },
        { "gold", WHITE }, { "", WHITE }, { "1", GOLD }, { NONE, WHITE },
      }) do
        wow.cvars.GamepadFocusStateColor = case[1] ~= NONE and case[1] or nil
        Open()
        assert.same(case[2], { Glow().texture:GetVertexColor() }, tostring(case[1]))
        Q.Close()
      end
    end)

    it("takes its alpha from GamepadFocusStateOpacity at each open, within 0...1; junk gives 1", function()
      Style()
      for _, case in ipairs({
        { "0.5", 0.5 }, { "1", 1 }, { "0", 0 }, { "2", 1 }, { "-1", 0 }, { "abc", 1 }, { "nan", 1 },
        { NONE, 1 }, { "0.25", 0.25 },
      }) do
        wow.cvars.GamepadFocusStateOpacity = case[1] ~= NONE and case[1] or nil
        Open()
        assert.equal(case[2], Glow():GetAlpha(), tostring(case[1]))
        Q.Close()
      end
    end)

    it("a GetCVar that raises, is missing or returns a secret gives an untinted, opaque glow", function()
      Style()
      wow.cvars.GamepadFocusStateColor, wow.cvars.GamepadFocusStateOpacity = "2", "0.5"
      local real = _G.GetCVar
      _G.GetCVar = function() error("boom") end
      Open()
      assert.same(WHITE, { Glow().texture:GetVertexColor() })
      assert.equal(1, Glow():GetAlpha())
      Q.Close()
      _G.GetCVar = nil
      Open()
      assert.same(WHITE, { Glow().texture:GetVertexColor() })
      Q.Close()
      _G.GetCVar = real
      _G.issecretvalue = function(v) return v == "2" or v == "0.5" end
      Open()
      assert.same(WHITE, { Glow().texture:GetVertexColor() })
      assert.equal(1, Glow():GetAlpha())
    end)

    it("GlowColor and GlowAlpha (pure)", function()
      assert.same({ 1, 0.9, 0.4 }, { Q.GlowColor(1) })
      assert.same({ 0, 0, 0 }, { Q.GlowColor(2) })
      assert.same({ 0.3, 0.5, 1 }, { Q.GlowColor(3) })
      for _, junk in ipairs({ 0, 4, 1.5, -1, "1", true, {}, 0 / 0 }) do
        assert.same({ 1, 1, 1 }, { Q.GlowColor(junk) }, tostring(junk))
      end
      assert.same({ 1, 1, 1 }, { Q.GlowColor(nil) })
      assert.equal(0.3, Q.GlowAlpha(0.3))
      assert.equal(0, Q.GlowAlpha(-0.1))
      assert.equal(1, Q.GlowAlpha(1.1))
      assert.equal(1, Q.GlowAlpha(math.huge))
      for _, junk in ipairs({ "0.5", true, {}, 0 / 0 }) do assert.equal(1, Q.GlowAlpha(junk), tostring(junk)) end
      assert.equal(1, Q.GlowAlpha(nil))
    end)
  end)

  describe("Blizzard's gamepad cursor (027 F1)", function()
    local button, window -- the cursor's button, and Blizzard's active frame (e.g. the AH)

    --- The cursor calls so far, as "HideCursor true" / "ShowCursor false".
    local function Calls()
      local out = {}
      for i, call in ipairs(wow.smartNavigationCursorCalls) do
        out[i] = call.method .. " " .. tostring(call.arg)
        assert.is_false(call.inCombat == true, out[i] .. " in combat")
        assert.is_nil(call.refused, out[i] .. " refused")
      end
      return out
    end

    before_each(function()
      wow.MakeSmartNavigation()
      window = _G.CreateFrame("Frame", nil, _G.UIParent)
      wow.SetSmartNavigationActiveFrame(window)
      button = _G.CreateFrame("Button", nil, _G.UIParent)
      wow.SetSmartNavigationButton(button)
      Style()
    end)

    it("hides the cursor once at open in gamepad style, keeping its button", function()
      Open()
      assert.same({ "HideCursor true" }, Calls())
      assert.is_true(wow.IsSmartNavigationCursorHidden())
      assert.equal(button, _G.SmartNavigation:GetCurrentButton())
      Poll()
      Q.StepBy(3)
      Q.Refresh()
      assert.same({ "HideCursor true" }, Calls())
      assert.same({}, wow.smartNavigationCalls)
      assert.same({}, wow.smartNavigationWrites)
    end)

    it("doesn't touch the cursor in mouse-and-keyboard style, at open or close", function()
      Style("Mkb")
      Open()
      Q.Close()
      assert.same({}, Calls())
      assert.is_false(wow.IsSmartNavigationCursorHidden())
    end)

    for _, way in ipairs({ "A", "B", "Close()", "mouse Okay", "mouse Cancel", "hidden", "SetMax(0)" }) do
      it("brings the cursor back once at a close out of combat (" .. way .. ")", function()
        Open()
        if way == "A" then
          wow.PressKey("PAD1")
        elseif way == "B" then
          wow.PressKey("PAD2")
        elseif way == "Close()" then
          Q.Close()
        elseif way == "mouse Okay" then
          Click(Q.GetFrame().okayButton)
        elseif way == "mouse Cancel" then
          Click(Q.GetFrame().cancelButton)
        elseif way == "hidden" then
          Q.GetFrame():Hide()
        else
          Q.SetMax(0)
        end
        assert.is_false(Q.IsOpen())
        assert.same({ "HideCursor true", "ShowCursor false" }, Calls())
        assert.is_false(wow.IsSmartNavigationCursorHidden())
        assert.equal(button, _G.SmartNavigation:GetCurrentButton())
        Q.Close()
        assert.equal(2, #Calls())
      end)
    end

    it("restores before the close's callbacks run", function()
      local seen
      Open({ onClose = function() seen = #wow.smartNavigationCursorCalls end })
      Q.Close()
      assert.equal(2, seen)
    end)

    it("hides again on the next open and restores again at its close", function()
      Open()
      Q.Close()
      Open()
      Q.Confirm()
      assert.same({ "HideCursor true", "ShowCursor false", "HideCursor true", "ShowCursor false" }, Calls())
    end)

    for _, lockdown in ipairs({ false, true }) do
      it("a close for combat doesn't restore (lockdown " .. tostring(lockdown) .. "); the next open works", function()
        Open()
        wow.inCombat = lockdown
        wow.FireEvent("PLAYER_REGEN_DISABLED")
        assert.is_false(Q.IsOpen())
        assert.same({ "HideCursor true" }, Calls())
        wow.inCombat = true
        assert.is_false(Q.Open(Opts()))
        Q.Close()
        assert.same({ "HideCursor true" }, Calls())
        wow.inCombat = false
        wow.FireEvent("PLAYER_REGEN_ENABLED")
        assert.same({ "HideCursor true" }, Calls()) -- the flag was cleared: nothing later restores it
        Open()
        Q.Close()
        assert.same({ "HideCursor true", "HideCursor true", "ShowCursor false" }, Calls())
      end)
    end

    it("a close while in lockdown (not from the combat event) doesn't restore", function()
      Open()
      wow.inCombat = true
      Q.Close()
      assert.same({ "HideCursor true" }, Calls())
      wow.inCombat = false
      Open()
      assert.same({ "HideCursor true", "HideCursor true" }, Calls())
    end)

    it("a holdKeys that closes the picker while it opens neither hides nor restores", function()
      assert.is_false(Q.Open(Opts({ holdKeys = function()
        Q.Close()
        return false
      end })))
      assert.same({}, Calls())
    end)

    it("without the smart-navigation object the picker still opens and closes", function()
      _G.SmartNavigation = nil
      Open()
      assert.is_true(AllBound())
      Q.Close()
      assert.is_true(NoneBound())
      assert.same({ "open", "cancel", "close" }, { log[1], log[2], log[3], log[4] })
    end)

    it("with no active frame at open, hides nothing and restores nothing", function()
      wow.SetSmartNavigationActiveFrame(nil)
      Open()
      assert.is_true(Q.IsOpen())
      wow.SetSmartNavigationActiveFrame(window)
      Q.Close()
      assert.same({}, Calls())
    end)

    for _, junk in ipairs({ "frame", 7, true }) do
      it("an active frame that isn't a table (" .. tostring(junk) .. ") counts as none", function()
        local real = _G.SmartNavigation
        _G.SmartNavigation = setmetatable({ GetActiveFrame = function() return junk end }, { __index = real })
        Open()
        Q.Close()
        assert.same({}, Calls())
      end)
    end

    it("an active-frame read that raises hides nothing", function()
      local real = _G.SmartNavigation
      _G.SmartNavigation = setmetatable({ GetActiveFrame = function() error("read failed") end }, { __index = real })
      Open()
      assert.is_true(Q.IsOpen())
      Q.Close()
      assert.same({}, Calls())
    end)

    -- A popup taking focus (EnableNavigation -> SmartNavigation:Hide() -> OnHide -> SetActiveFrame(nil),
    -- FrameControlsManager.lua:16-19, SmartNavigation.lua:329-335) or the AH closing (RemovePanelInfo)
    -- before the picker's close: Blizzard brings the cursor back itself when focus returns.
    for _, change in ipairs({ "cleared", "another frame", "cleared, then back" }) do
      it("doesn't restore when the active frame changed before the close (" .. change .. ")", function()
        Open()
        if change == "another frame" then
          wow.SetSmartNavigationActiveFrame(_G.CreateFrame("Frame", nil, _G.UIParent))
        else
          wow.SetSmartNavigationActiveFrame(nil)
        end
        Q.Close()
        assert.same({ "HideCursor true" }, Calls())
        if change == "cleared" then
          assert.is_false(wow.IsSmartNavigationShown()) -- our call didn't re-show it with no active frame
        end
        if change == "cleared, then back" then
          wow.SetSmartNavigationActiveFrame(window) -- Blizzard's own SetActiveFrame shows the cursor
          assert.is_false(wow.IsSmartNavigationCursorHidden())
          Poll()
          assert.same({ "HideCursor true" }, Calls())
        end
        Open()
        Q.Close()
        assert.equal(change == "cleared" and 1 or 3, #Calls())
      end)
    end

    it("restores when the active frame is unchanged at the close", function()
      Open()
      wow.SetSmartNavigationActiveFrame(window) -- the same frame again changes nothing
      Q.Close()
      assert.same({ "HideCursor true", "ShowCursor false" }, Calls())
      assert.is_true(wow.IsSmartNavigationShown())
      assert.is_false(wow.IsSmartNavigationCursorHidden())
    end)

    describe("the Combat addon restriction", function()
      before_each(function() wow.InstallRestrictedActions() end)

      it("active at open: no HideCursor (so no restore later)", function()
        wow.SetAddOnRestriction(0, true)
        Open()
        assert.is_true(Q.IsOpen())
        wow.SetAddOnRestriction(0, false)
        Q.Close()
        assert.same({}, Calls())
        assert.is_false(wow.IsSmartNavigationCursorHidden())
      end)

      it("active at close: no ShowCursor; the next open works", function()
        Open()
        wow.SetAddOnRestriction(0, true)
        Q.Close()
        assert.same({ "HideCursor true" }, Calls())
        wow.SetAddOnRestriction(0, false)
        Poll()
        assert.same({ "HideCursor true" }, Calls())
        Open()
        Q.Close()
        assert.same({ "HideCursor true", "HideCursor true", "ShowCursor false" }, Calls())
      end)

      it("is read before each call, and a read that raises skips the call", function()
        Open()
        assert.is_true(#wow.restrictionReads >= 1)
        assert.equal(0, wow.restrictionReads[1].type)
        wow.restrictionRaises = true
        Q.Close()
        assert.same({ "HideCursor true" }, Calls())
        Open()
        Q.Close()
        assert.same({ "HideCursor true" }, Calls())
        wow.restrictionRaises = false
        Open()
        Q.Close()
        assert.same({ "HideCursor true", "HideCursor true", "ShowCursor false" }, Calls())
      end)
    end)

    it("restores only after a hide that ran: no HideCursor method means no ShowCursor", function()
      local shown = 0
      _G.SmartNavigation = { ShowCursor = function() shown = shown + 1 end }
      Open()
      assert.is_true(Q.IsOpen())
      Q.Close()
      assert.equal(0, shown)
    end)
  end)

  describe("D-pad up/down (027 F1)", function()
    it("are bound to our do-nothing buttons while open, and cleared at close", function()
      assert.not_equal(ACTION.Up, Action("PADDUP"))
      Open({ value = 5 })
      assert.equal(ACTION.Up, Action("PADDUP"))
      assert.equal(ACTION.Down, Action("PADDDOWN"))
      for _, key in ipairs({ "PADDUP", "PADDDOWN" }) do
        wow.PressKey(key)
        wow.KeyDown(key)
        Frames(10)
        wow.ReleaseKey(key)
      end
      assert.is_true(Q.IsOpen())
      assert.equal(5, Q.GetValue())
      assert.same({ "open" }, { log[1], log[2] })
      Q.Close()
      assert.equal("", Action("PADDUP"))
      assert.equal("", Action("PADDDOWN"))
    end)

    it("the poll takes them back from another owner", function()
      Open()
      local other = _G.CreateFrame("Frame")
      _G.SetOverrideBindingClick(other, true, "PADDDOWN", "SomeoneElse", "LeftButton")
      Poll()
      assert.equal(ACTION.Down, Action("PADDDOWN"))
    end)
  end)

  describe("footer", function()
    local function Labels()
      local labels = {}
      for i, prompt in ipairs(Footer().prompts) do labels[i] = prompt.text:GetText() end
      return labels
    end

    it("shows Amount, +-10, Okay and Cancel below the picker while open, with fallbacks", function()
      assert.is_nil(Footer())
      Open()
      local footer = Footer()
      assert.equal(Q.GetFrame(), footer.parent)
      assert.same({ "TOP", Q.GetFrame(), "BOTTOM", 0, 0 }, { footer:GetPoint(1) })
      assert.is_true(footer:IsVisible())
      assert.same({ "Amount", PLUS_MINUS_10, "Okay", "Cancel" }, Labels())
      for _, prompt in ipairs(footer.prompts) do assert.is_true(prompt.icon.lookEnabled) end
      wow.PressKey("PAD2")
      assert.is_false(footer:IsVisible())
    end)

    it("takes Blizzard's FRAME_ACTION_AMOUNT, OKAY and CANCEL when they exist", function()
      _G.FRAME_ACTION_AMOUNT, _G.OKAY, _G.CANCEL = "Menge", "OK", "Abbrechen"
      Open()
      assert.same({ "Menge", PLUS_MINUS_10, "OK", "Abbrechen" }, Labels())
    end)

    it("uses the combined D-pad left/right icon and an LB / RB pair when the icon lookup has them", function()
      wow.InstallInputIcons()
      Open()
      local prompts = Footer().prompts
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
      _G.InputIconTextureSetUtility = nil
      Open()
      local prompts = Footer().prompts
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

    it("is a plain, mouse-off frame, made once", function()
      Open()
      local footer = Footer()
      assert.is_false(footer:IsMouseEnabled())
      assert.is_nil(footer.protected)
      Q.Close()
      Open()
      assert.equal(footer, Footer())
    end)
  end)
end)
