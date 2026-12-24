-- WindowKeys.lua (spec 038 T1): a window's controller keys, and that two key sets never affect each other.
local wow = require("tests.wow_stubs")

local BINDINGS = {
  { key = "PAD1", input = "A", suffix = "A" },
  { key = "PAD2", input = "B", suffix = "B" },
}

describe("WindowKeys (spec 038 T1)", function()
  local WindowKeys, first, second

  -- A window with its own owner and key set. `inputs` collects what onInput got.
  local function NewWindow(prefix, bindings)
    local window = { inputs = {}, prefix = prefix }
    window.frame = _G.CreateFrame("Frame", nil, _G.UIParent)
    window.owner = _G.CreateFrame("Frame", nil, window.frame)
    window.keys = WindowKeys.New({
      owner = window.owner, prefix = prefix, bindings = bindings or BINDINGS, release = { B = true },
      onInput = function(input) window.inputs[#window.inputs + 1] = input end,
    })
    return window
  end

  local function ActionOf(window, suffix) return "CLICK " .. window.prefix .. suffix .. ":LeftButton" end
  local function OwnerOf(key) return _G.GetBindingAction(key, true) end

  local function LeaveCombat()
    wow.inCombat = false
    wow.FireEvent("PLAYER_REGEN_ENABLED")
  end

  before_each(function()
    WindowKeys = wow.LoadAndInit().WindowKeys
    first, second = NewWindow("SofaboundTest_One"), NewWindow("SofaboundTest_Two")
  end)

  after_each(function() assert.same({}, wow.blocked) end)

  describe("two key sets", function()
    it("binding and freeing one leaves the other's bindings", function()
      first.keys.Bind()
      assert.is_nil(wow.overrideBindings[second.owner])
      second.keys.Bind()
      assert.equal(ActionOf(second, "A"), OwnerOf("PAD1"))
      second.keys.Unbind()
      assert.is_nil(wow.overrideBindings[second.owner])
      assert.equal(ActionOf(first, "A"), OwnerOf("PAD1"))
      wow.PressKey("PAD1")
      assert.same({ { "A" }, {} }, { first.inputs, second.inputs })
    end)

    it("each polls and re-takes only its own keys, also with one bindings table", function()
      first.keys.Bind()
      second.keys.Bind()
      second.keys.Unbind()
      local calls = #wow.overrideCalls
      wow.RunOnUpdate(1)
      assert.equal(calls, #wow.overrideCalls) -- the first still owns its keys, and the second doesn't poll
      _G.SetOverrideBindingClick(_G.CreateFrame("Frame"), true, "PAD1", "Other", "LeftButton")
      wow.RunOnUpdate(1)
      assert.equal(ActionOf(first, "A"), OwnerOf("PAD1"))
      assert.is_nil(wow.overrideBindings[second.owner])
    end)

    it("a press in one doesn't count in the other, and clearing one keeps the other's press", function()
      first.keys.Bind()
      wow.KeyDown("PAD2")
      second.keys.Bind()
      wow.ReleaseKey("PAD2") -- reaches the second, which never got the press
      assert.same({}, second.inputs)
      second.keys.ClearPressed()
      second.keys.Unbind()
      wow.ReleaseKey("PAD2")
      assert.same({ { "B" }, {} }, { first.inputs, second.inputs })
    end)

    it("combat frees only the one that was waiting", function()
      first.keys.Bind()
      second.keys.Bind()
      wow.inCombat = true
      second.frame:Hide()
      second.keys.Unbind()
      LeaveCombat()
      assert.is_nil(wow.overrideBindings[second.owner])
      assert.is_truthy(wow.overrideBindings[first.owner])
    end)

    it("refuses an owner that already has a key set", function()
      assert.has_error(function()
        WindowKeys.New({ owner = first.owner, prefix = "SofaboundTest_Three", bindings = BINDINGS,
          onInput = function() end })
      end, "WindowKeys.New: this owner already has a key set")
    end)
  end)

  describe("press and release", function()
    before_each(function() first.keys.Bind() end)

    it("A acts once on the press, B once on the release", function()
      wow.KeyDown("PAD1")
      assert.same({ "A" }, first.inputs)
      wow.ReleaseKey("PAD1")
      wow.KeyDown("PAD2")
      assert.same({ "A" }, first.inputs)
      wow.ReleaseKey("PAD2")
      assert.same({ "A", "B" }, first.inputs)
    end)

    it("a release without its press does nothing, nor a second one", function()
      wow.ReleaseKey("PAD2")
      assert.same({}, first.inputs)
      wow.PressKey("PAD2")
      wow.ReleaseKey("PAD2")
      assert.same({ "B" }, first.inputs)
    end)

    it("a release after ClearPressed does nothing", function()
      wow.KeyDown("PAD2")
      first.keys.ClearPressed()
      wow.ReleaseKey("PAD2")
      assert.same({}, first.inputs)
    end)
  end)

  describe("onTouch", function()
    local log, keys

    before_each(function()
      log = {}
      keys = WindowKeys.New({ owner = _G.CreateFrame("Frame"), prefix = "SofaboundTest_Touch", bindings = BINDINGS,
        release = { B = true }, onInput = function(input) log[#log + 1] = input end,
        onTouch = function() log[#log + 1] = keys.IsPressed("B") and "down" or "up" end })
      keys.Bind()
    end)

    it("reports each press and release of a release input only, before onInput", function()
      wow.PressKey("PAD1")
      wow.PressKey("PAD2")
      assert.same({ "A", "down", "up", "B" }, log)
    end)

    it("reports a release whose press went elsewhere, without an input", function()
      wow.ReleaseKey("PAD2")
      assert.same({ "up" }, log)
    end)

    it("reports ClearPressed only when it forgets a press", function()
      keys.ClearPressed()
      assert.same({}, log)
      wow.KeyDown("PAD2")
      keys.ClearPressed()
      assert.same({ "down", "up" }, log)
    end)
  end)

  describe("combat", function()
    it("Unbind in lockdown makes no override call; the keys are freed once after combat", function()
      first.keys.Bind()
      wow.inCombat = true
      first.frame:Hide()
      local calls = #wow.overrideCalls
      first.keys.Unbind()
      assert.equal(calls, #wow.overrideCalls)
      assert.is_truthy(wow.overrideBindings[first.owner])
      LeaveCombat()
      assert.is_nil(wow.overrideBindings[first.owner])
      assert.equal(calls + 1, #wow.overrideCalls)
      wow.FireEvent("PLAYER_REGEN_ENABLED")
      assert.equal(calls + 1, #wow.overrideCalls)
    end)

    it("keys bound again before PLAYER_REGEN_ENABLED aren't freed", function()
      first.keys.Bind()
      wow.inCombat = true
      first.frame:Hide()
      first.keys.Unbind()
      wow.inCombat = false
      -- Bound while still hidden, so only the new Bind can stop the freeing.
      first.keys.Bind()
      wow.FireEvent("PLAYER_REGEN_ENABLED")
      assert.is_truthy(wow.overrideBindings[first.owner])
      -- Unbind stopped the poll in lockdown; the new Bind started it again.
      first.frame:Show()
      _G.SetOverrideBindingClick(_G.CreateFrame("Frame"), true, "PAD1", "Other", "LeftButton")
      wow.RunOnUpdate(1)
      assert.equal(ActionOf(first, "A"), OwnerOf("PAD1"))
    end)

    it("Bind in lockdown does nothing", function()
      wow.inCombat = true
      first.keys.Bind()
      assert.same({}, wow.overrideCalls)
    end)
  end)

  describe("the poll", function()
    local calls

    before_each(function()
      first.keys.Bind()
      calls = #wow.overrideCalls
    end)

    local function Steal() -- one override call of its own
      _G.SetOverrideBindingClick(_G.CreateFrame("Frame"), true, "PAD2", "Other", "LeftButton")
    end

    it("re-takes a stolen key, no sooner than 0.2 s", function()
      Steal()
      wow.RunOnUpdate(0.1)
      assert.equal("CLICK Other:LeftButton", OwnerOf("PAD2"))
      wow.RunOnUpdate(0.11)
      assert.equal(ActionOf(first, "B"), OwnerOf("PAD2"))
    end)

    it("makes no call while every key is owned", function()
      wow.RunOnUpdate(1)
      assert.equal(calls, #wow.overrideCalls)
    end)

    it("makes no call in combat", function()
      Steal()
      wow.inCombat = true
      wow.RunOnUpdate(1)
      assert.equal(calls + 1, #wow.overrideCalls)
    end)
  end)

  it("mayTake false stops Bind and the poll, but not Unbind; a set without it isn't affected", function()
    local may, owner = false, _G.CreateFrame("Frame")
    local keys = WindowKeys.New({ owner = owner, prefix = "SofaboundTest_Gated", bindings = BINDINGS,
      onInput = function() end, mayTake = function() return may end })
    keys.Bind()
    assert.same({}, wow.overrideCalls)
    may = true
    keys.Bind()
    assert.equal("CLICK SofaboundTest_GatedA:LeftButton", OwnerOf("PAD1"))
    may = false
    first.keys.Bind()
    wow.RunOnUpdate(1)
    assert.equal(ActionOf(first, "A"), OwnerOf("PAD1"))
    may = true
    first.keys.Unbind()
    _G.SetOverrideBindingClick(_G.CreateFrame("Frame"), true, "PAD1", "Other", "LeftButton")
    wow.RunOnUpdate(1)
    assert.equal("CLICK SofaboundTest_GatedA:LeftButton", OwnerOf("PAD1"))
    may = false
    keys.Unbind()
    assert.is_nil(wow.overrideBindings[owner])
  end)

  it("the key buttons are plain, unprotected, transparent and take no mouse", function()
    for _, binding in ipairs(BINDINGS) do
      local button = _G["SofaboundTest_One" .. binding.suffix]
      assert.equal("Button", button:GetObjectType())
      assert.is_nil(button.template)
      assert.is_false(button:IsProtected() == true)
      assert.equal(0, button:GetAlpha())
      assert.is_false(button:IsMouseEnabled())
    end
  end)
end)
