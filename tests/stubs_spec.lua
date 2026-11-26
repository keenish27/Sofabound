local wow = require("tests.wow_stubs")

describe("wow_stubs C_Timer", function()
  before_each(function() wow.Reset() end)

  it("queues callbacks until AdvanceTime reaches their due time", function()
    local fired = 0
    _G.C_Timer.After(5, function() fired = fired + 1 end)
    assert.equal(0, fired)
    wow.AdvanceTime(4.9)
    assert.equal(0, fired)
    wow.AdvanceTime(0.1)
    assert.equal(1, fired)
    wow.AdvanceTime(10)
    assert.equal(1, fired)
  end)

  it("raises GetTime and sets it to each callback's due time while it runs", function()
    local seenAt
    _G.C_Timer.After(2, function() seenAt = _G.GetTime() end)
    wow.AdvanceTime(3)
    assert.equal(2, seenAt)
    assert.equal(3, _G.GetTime())
  end)

  it("runs due callbacks in due-time order, then creation order", function()
    local order = {}
    _G.C_Timer.After(3, function() order[#order + 1] = "c" end)
    _G.C_Timer.After(1, function() order[#order + 1] = "a" end)
    _G.C_Timer.After(1, function() order[#order + 1] = "b" end)
    wow.AdvanceTime(5)
    assert.same({ "a", "b", "c" }, order)
  end)

  it("fires a chained callback when time reaches it, within the same advance", function()
    local order = {}
    _G.C_Timer.After(1, function()
      order[#order + 1] = "outer"
      _G.C_Timer.After(2, function() order[#order + 1] = "inner" end)
    end)
    wow.AdvanceTime(2.9)
    assert.same({ "outer" }, order)
    wow.AdvanceTime(0.1)
    assert.same({ "outer", "inner" }, order)

    order = {}
    _G.C_Timer.After(1, function()
      order[#order + 1] = "outer"
      _G.C_Timer.After(1, function() order[#order + 1] = "inner" end)
    end)
    wow.AdvanceTime(5)
    assert.same({ "outer", "inner" }, order)
  end)

  it("Reset drops pending timers and resets time", function()
    local fired = false
    _G.C_Timer.After(1, function() fired = true end)
    wow.Reset()
    assert.same({}, wow.timers)
    assert.equal(0, wow.time)
    wow.AdvanceTime(10)
    assert.is_false(fired)
  end)

  it("rejects a non-function callback like the client", function()
    assert.has_error(function() _G.C_Timer.After(1, "nope") end)
  end)

  it("rejects negative time steps", function()
    assert.has_error(function() wow.AdvanceTime(-1) end)
  end)

  it("stops a runaway chain of zero-delay timers", function()
    local function again() _G.C_Timer.After(0, again) end
    _G.C_Timer.After(0, again)
    assert.has_error(function() wow.AdvanceTime(1) end)
  end)
end)

describe("wow_stubs frames", function()
  before_each(function() wow.Reset() end)

  it("records anchors, size, strata, alpha, and parent", function()
    local frame = _G.CreateFrame("Frame", nil, _G.UIParent)
    assert.equal(_G.UIParent, frame:GetParent())
    assert.equal(1, frame:GetAlpha())
    frame:SetPoint("TOP", _G.UIParent, "TOP", 0, -120)
    assert.equal(1, frame:GetNumPoints())
    assert.same({ "TOP", _G.UIParent, "TOP", 0, -120 }, { frame:GetPoint(1) })
    frame:SetSize(300, 40)
    assert.same({ 300, 40 }, { frame:GetSize() })
    frame:SetWidth(200)
    frame:SetHeight(20)
    assert.same({ 200, 20 }, { frame:GetSize() })
    frame:SetFrameStrata("HIGH")
    assert.equal("HIGH", frame:GetFrameStrata())
    frame:SetAlpha(0.5)
    assert.equal(0.5, frame:GetAlpha())
    frame:ClearAllPoints()
    assert.equal(0, frame:GetNumPoints())
  end)

  it("normalizes SetPoint arguments like the client", function()
    local frame = _G.CreateFrame("Frame", nil, _G.UIParent)
    local other = _G.CreateFrame("Frame")
    frame:SetPoint("TOP", 0, -120)
    assert.same({ "TOP", _G.UIParent, "TOP", 0, -120 }, { frame:GetPoint(1) })
    frame:SetPoint("LEFT")
    assert.same({ "LEFT", _G.UIParent, "LEFT", 0, 0 }, { frame:GetPoint(2) })
    frame:SetPoint("RIGHT", other)
    assert.same({ "RIGHT", other, "RIGHT", 0, 0 }, { frame:GetPoint(3) })
    frame:SetPoint("BOTTOM", other, "TOP")
    assert.same({ "BOTTOM", other, "TOP", 0, 0 }, { frame:GetPoint(4) })
  end)

  it("Reset clears globals created for named frames and font strings", function()
    local frame = _G.CreateFrame("Frame", "CouchcraftStubTestFrame")
    frame:CreateFontString("CouchcraftStubTestText")
    assert.equal(frame, _G.CouchcraftStubTestFrame)
    assert.is_table(_G.CouchcraftStubTestText)
    wow.Reset()
    assert.is_nil(_G.CouchcraftStubTestFrame)
    assert.is_nil(_G.CouchcraftStubTestText)
  end)

  it("reports object types", function()
    local frame = _G.CreateFrame("Frame")
    assert.equal("Frame", frame:GetObjectType())
    assert.equal("FontString", frame:CreateFontString():GetObjectType())
  end)

  it("has mouse disabled by default and honors EnableMouse", function()
    local frame = _G.CreateFrame("Frame", nil, _G.UIParent)
    assert.is_false(frame:IsMouseEnabled())
    frame:EnableMouse(true)
    assert.is_true(frame:IsMouseEnabled())
    frame:EnableMouse(false)
    assert.is_false(frame:IsMouseEnabled())
  end)

  it("creates font strings that round-trip text and record their template", function()
    local frame = _G.CreateFrame("Frame", nil, _G.UIParent)
    local fs = frame:CreateFontString(nil, "OVERLAY", "GameFontNormalHuge")
    assert.equal("GameFontNormalHuge", fs.template)
    assert.equal("OVERLAY", fs.layer)
    assert.equal(frame, fs:GetParent())
    assert.equal(fs, frame.fontStrings[1])
    fs:SetText("Welcome to Couchcraft!")
    assert.equal("Welcome to Couchcraft!", fs:GetText())
    fs:SetPoint("CENTER")
    assert.same({ "CENTER", frame, "CENTER", 0, 0 }, { fs:GetPoint(1) })
    local fontObject = {}
    fs:SetFontObject(fontObject)
    assert.equal(fontObject, fs:GetFontObject())
    fs:SetJustifyH("CENTER")
    assert.equal("CENTER", fs:GetJustifyH())
    fs:SetTextColor(1, 0.8, 0)
    assert.same({ 1, 0.8, 0 }, { fs:GetTextColor() })
    fs:Hide()
    assert.is_false(fs:IsShown())
    fs:Show()
    assert.is_true(fs:IsShown())
    fs:SetAlpha(0.25)
    assert.equal(0.25, fs:GetAlpha())
  end)
end)

describe("wow_stubs animations", function()
  local frame, group, fade
  before_each(function()
    wow.Reset()
    frame = _G.CreateFrame("Frame", nil, _G.UIParent)
    group = frame:CreateAnimationGroup()
    fade = group:CreateAnimation("Alpha")
    fade:SetFromAlpha(1)
    fade:SetToAlpha(0)
    fade:SetStartDelay(5)
    fade:SetDuration(1)
    fade:SetOrder(1)
  end)

  it("records Alpha animation settings", function()
    assert.equal("Alpha", fade:GetObjectType())
    assert.equal(group, fade:GetParent())
    assert.equal(frame, group:GetParent())
    assert.equal(1, fade:GetFromAlpha())
    assert.equal(0, fade:GetToAlpha())
    assert.equal(5, fade:GetStartDelay())
    assert.equal(1, fade:GetDuration())
    assert.equal(1, fade:GetOrder())
  end)

  it("fires OnPlay on Play and OnFinished once on FinishAnimations", function()
    local played, finished = 0, 0
    group:SetScript("OnPlay", function() played = played + 1 end)
    group:SetScript("OnFinished", function(self) assert.equal(group, self); finished = finished + 1 end)
    assert.is_false(group:IsPlaying())
    group:Play()
    assert.equal(1, played)
    assert.is_true(group:IsPlaying())
    wow.FinishAnimations()
    assert.equal(1, finished)
    assert.is_false(group:IsPlaying())
    wow.FinishAnimations()
    assert.equal(1, finished)
  end)

  it("applies the final alpha to the owner only with SetToFinalAlpha(true)", function()
    group:Play()
    wow.FinishAnimations()
    assert.equal(1, frame:GetAlpha())

    group:SetToFinalAlpha(true)
    group:Play()
    wow.FinishAnimations()
    assert.equal(0, frame:GetAlpha())
  end)

  it("does not finish groups that are not playing", function()
    local finished = false
    group:SetScript("OnFinished", function() finished = true end)
    assert.is_function(group:GetScript("OnFinished"))
    wow.FinishAnimations()
    assert.is_false(finished)

    group:Play()
    group:Stop()
    assert.is_false(group:IsPlaying())
    wow.FinishAnimations()
    assert.is_false(finished)
  end)

  it("finishes a group once its start delay plus duration elapses in AdvanceTime", function()
    local finished = 0
    group:SetToFinalAlpha(true)
    group:SetScript("OnFinished", function() finished = finished + 1 end)
    group:Play()
    wow.AdvanceTime(5.9)
    assert.is_true(group:IsPlaying())
    assert.equal(0, finished)
    assert.equal(1, frame:GetAlpha())
    wow.AdvanceTime(0.1)
    assert.is_false(group:IsPlaying())
    assert.equal(1, finished)
    assert.equal(0, frame:GetAlpha())
    wow.AdvanceTime(10)
    assert.equal(1, finished)
  end)

  it("measures group length per order: longest within an order, orders summed", function()
    local second = group:CreateAnimation("Alpha")
    second:SetDuration(2)
    second:SetOrder(1)          -- same order as fade (5 + 1): order 1 lasts 6
    local third = group:CreateAnimation("Alpha")
    third:SetDuration(3)
    third:SetOrder(2)           -- runs after order 1: total 9
    group:Play()
    wow.AdvanceTime(8.9)
    assert.is_true(group:IsPlaying())
    wow.AdvanceTime(0.1)
    assert.is_false(group:IsPlaying())
  end)

  it("measures from the time Play was called", function()
    wow.AdvanceTime(2)
    group:Play()
    wow.AdvanceTime(5.9)
    assert.is_true(group:IsPlaying())
    wow.AdvanceTime(0.1)
    assert.is_false(group:IsPlaying())
  end)

  it("interleaves group ends with timers in time order", function()
    local order = {}
    group:SetScript("OnFinished", function() order[#order + 1] = "anim@" .. _G.GetTime() end)
    _G.C_Timer.After(5, function() order[#order + 1] = "timer@" .. _G.GetTime() end)
    _G.C_Timer.After(7, function() order[#order + 1] = "timer@" .. _G.GetTime() end)
    group:Play()
    wow.AdvanceTime(10)
    assert.same({ "timer@5", "anim@6", "timer@7" }, order)
  end)

  it("starts a group from a timer and finishes it in the same advance", function()
    local finished = false
    group:SetScript("OnFinished", function() finished = true end)
    _G.C_Timer.After(1, function() group:Play() end)
    wow.AdvanceTime(6.9)
    assert.is_true(group:IsPlaying())
    wow.AdvanceTime(0.1)
    assert.is_true(finished)
  end)

  it("Reset forgets animation groups", function()
    group:Play()
    wow.Reset()
    assert.same({}, wow.animationGroups)
  end)
end)

describe("wow_stubs C_AddOns", function()
  before_each(function() wow.Reset() end)

  local function TocVersion()
    for line in io.lines("Couchcraft/Couchcraft.toc") do
      local v = line:match("^## Version:%s*(.-)%s*$")
      if v then return v end
    end
  end

  it("TocMetadata reads the TOC Version line", function()
    assert.is_string(wow.TocMetadata("Version"))
    assert.equal(TocVersion(), wow.TocMetadata("Version"))
    assert.is_nil(wow.TocMetadata("NoSuchField"))
  end)

  it("GetAddOnMetadata returns the TOC value for Couchcraft only", function()
    assert.equal(TocVersion(), _G.C_AddOns.GetAddOnMetadata("Couchcraft", "Version"))
    assert.is_nil(_G.C_AddOns.GetAddOnMetadata("Other", "Version"))
    assert.is_nil(_G.C_AddOns.GetAddOnMetadata("Couchcraft", "NoSuchField"))
  end)

  it("is reset by Reset", function()
    _G.C_AddOns = nil
    wow.Reset()
    assert.is_function(_G.C_AddOns.GetAddOnMetadata)
  end)
end)

describe("wow_stubs controller UI support", function()
  before_each(function() wow.Reset() end)

  it("IsVisible follows the parent chain", function()
    local parent = _G.CreateFrame("Frame", nil, _G.UIParent)
    local child = _G.CreateFrame("Frame", nil, parent)
    assert.is_true(child:IsVisible())
    parent:Hide()
    assert.is_true(child:IsShown())
    assert.is_false(child:IsVisible())
    parent:Show()
    assert.is_true(child:IsVisible())
  end)

  it("SetShown shows or hides like Show/Hide, firing OnShow/OnHide", function()
    local frame = _G.CreateFrame("Frame", nil, _G.UIParent)
    local log = {}
    frame:SetScript("OnShow", function() log[#log + 1] = "show" end)
    frame:SetScript("OnHide", function() log[#log + 1] = "hide" end)
    frame:SetShown(false)
    assert.is_false(frame:IsShown())
    frame:SetShown(true)
    assert.is_true(frame:IsShown())
    assert.same({ "hide", "show" }, log)
  end)

  it("supports GetName and GetID/SetID", function()
    local frame = _G.CreateFrame("Frame", "CouchcraftStubNamed")
    assert.equal("CouchcraftStubNamed", frame:GetName())
    assert.equal(0, frame:GetID())
    frame:SetID(3)
    assert.equal(3, frame:GetID())
  end)

  it("fires OnShow and OnHide only on a state change", function()
    local frame = _G.CreateFrame("Frame")
    local log = {}
    frame:SetScript("OnShow", function() log[#log + 1] = "show" end)
    frame:SetScript("OnHide", function() log[#log + 1] = "hide" end)
    frame:Show()
    frame:Hide()
    frame:Hide()
    frame:Show()
    assert.same({ "hide", "show" }, log)
  end)

  it("HookScript chains after the existing script", function()
    local frame = _G.CreateFrame("Frame")
    local log = {}
    frame:SetScript("OnHide", function() log[#log + 1] = "orig" end)
    frame:HookScript("OnHide", function() log[#log + 1] = "hook1" end)
    frame:HookScript("OnHide", function() log[#log + 1] = "hook2" end)
    frame:Hide()
    assert.same({ "orig", "hook1", "hook2" }, log)
  end)

  it("Button:Click runs OnClick as a left click, and enable state works", function()
    local button = _G.CreateFrame("Button")
    local args
    button:SetScript("OnClick", function(self, ...) args = { self, ... } end)
    button:Click()
    assert.same({ button, "LeftButton", false }, args)
    assert.is_true(button:IsEnabled())
    button:Disable()
    assert.is_false(button:IsEnabled())
    button:Enable()
    assert.is_true(button:IsEnabled())
  end)

  it("CheckButton tracks its checked state", function()
    local check = _G.CreateFrame("CheckButton")
    assert.is_false(check:GetChecked())
    check:SetChecked(true)
    assert.is_true(check:GetChecked())
    check:Click()
    assert.is_false(check:GetChecked())
  end)

  it("errors on an unknown template like the client", function()
    assert.has_error(function() _G.CreateFrame("Frame", nil, nil, "NoSuchTemplate") end)
  end)

  -- Inside a test body: marks the test pending (skipped, and listed as such) when Blizzard's
  -- UI export isn't on this machine.
  local function RequireBlizzardUI()
    if not wow.HasBlizzardUI() then pending(wow.BLIZZARD_UI_MISSING) end
  end

  -- Runs fn with COUCHCRAFT_BLIZZARD_UI reporting `value`, then restores os.getenv.
  local function WithExportPath(value, fn)
    local realGetenv = os.getenv
    os.getenv = function(key)
      if key == "COUCHCRAFT_BLIZZARD_UI" then return value end
      return realGetenv(key)
    end
    local ok, err = pcall(fn)
    os.getenv = realGetenv
    if not ok then error(err, 0) end
  end

  it("BlizzardUIPath uses the environment variable, else the standard install", function()
    WithExportPath("/some/export/AddOns/", function()
      assert.equal("/some/export/AddOns", wow.BlizzardUIPath())
    end)
    WithExportPath(nil, function()
      assert.equal("/Applications/World of Warcraft/_forever_/BlizzardInterfaceCode/Interface/AddOns",
        wow.BlizzardUIPath())
    end)
    WithExportPath("", function()
      assert.matches("^/Applications/World of Warcraft/", wow.BlizzardUIPath())
    end)
  end)

  it("without the export, InstallGamepadUI installs the fakes but no tab indicators template", function()
    WithExportPath("/nonexistent/couchcraft/export", function()
      assert.is_false(wow.HasBlizzardUI())
      assert.is_false(wow.InstallGamepadUI())
    end)
    assert.is_table(_G.GamepadMode)
    assert.is_function(_G.SmartNavigation_MarkFrameIgnored)
    assert.is_nil(_G.GamepadTabIndicatorsMixin)
    assert.has_error(function()
      _G.CreateFrame("Frame", "CouchcraftStubInd", _G.UIParent, "GamepadTabIndicatorsTemplate")
    end)
  end)

  it("SmartNavigation_MarkFrameIgnored sets the ignored flag", function()
    wow.InstallGamepadUI()
    local a, b = {}, {}
    _G.SmartNavigation_MarkFrameIgnored(a)
    _G.SmartNavigation_MarkFrameIgnored(b, true)
    assert.is_true(a.smartNavigationIgnored)
    assert.is_nil(b.smartNavigationIgnored)
    assert.is_true(b.smartNavigationIgnoredDontPropagate)
  end)

  it("binding groups reject a non-string button name and record key to name", function()
    wow.InstallGamepadUI()
    local group = _G.GamepadMode.CreateBindingGroup("x")
    assert.has_error(function() group:AddButtonBinding("K", 5) end)
    group:AddButtonBinding("K", "Name")
    assert.equal("Name", group.buttonBindings.K)
  end)

  it("activating an already-active binding group moves it to the top", function()
    wow.InstallGamepadUI()
    local GM = _G.GamepadMode
    local a, b = GM.CreateBindingGroup("a"), GM.CreateBindingGroup("b")
    GM.ActivateBindingGroup(a)
    GM.ActivateBindingGroup(b)
    GM.ActivateBindingGroup(a)
    assert.same({ b, a }, wow.activeBindingGroups)
    GM.DeactivateBindingGroup(a)
    assert.same({ b }, wow.activeBindingGroups)
  end)

  it("PressBumper uses the most recently activated group that binds the key", function()
    wow.InstallGamepadUI()
    local GM = _G.GamepadMode
    local log = {}
    local function Bound(groupName, buttonName)
      local button = _G.CreateFrame("Button", buttonName)
      button:SetScript("OnClick", function(_, mouse, down) log[#log + 1] = { groupName, mouse, down } end)
      local group = GM.CreateBindingGroup(groupName)
      group:AddButtonBinding(_G.GAMEPAD_SHOULDER_RIGHT, buttonName)
      return group
    end
    local a, b = Bound("a", "CouchcraftStubBumperA"), Bound("b", "CouchcraftStubBumperB")
    assert.is_false(wow.PressBumper("RIGHT"))
    GM.ActivateBindingGroup(a)
    GM.ActivateBindingGroup(b)
    assert.is_true(wow.PressBumper("RIGHT"))
    GM.ActivateBindingGroup(a)
    wow.PressBumper("RIGHT")
    assert.is_false(wow.PressBumper("LEFT"))
    assert.same({ { "b", "LeftButton", true }, { "a", "LeftButton", true } }, log)
  end)

  describe("with Blizzard's real tab indicators", function()
    before_each(function()
      if wow.HasBlizzardUI() then assert.is_true(wow.InstallGamepadUI()) end
    end)

    -- busted only allows pending() inside a test body, so each test checks for itself.
    local function itWithExport(name, fn)
      it(name, function()
        RequireBlizzardUI()
        fn()
      end)
    end

    local function MakeIndicators(parent, name)
      return _G.CreateFrame("Frame", name or "CouchcraftStubInd", parent, "GamepadTabIndicatorsTemplate")
    end

    local function MakeWindow(count)
      local window = _G.CreateFrame("Frame", nil, _G.UIParent)
      local tabs = {}
      for i = 1, count do
        tabs[i] = _G.CreateFrame("Button", nil, window)
        tabs[i]:SetID(i)
        tabs[i]:SetScript("OnClick", function() window.selectedTab = i end)
      end
      window.selectedTab = 1
      return window, tabs
    end

    itWithExport("loads both mixins from the export", function()
      assert.is_function(_G.GamepadTabIndicatorsMixin.SetUpTabs)
      assert.is_function(_G.GamepadTabIndicatorButtonMixin.OnClick)
    end)

    itWithExport("builds the template with named Left/Right buttons wired to the button mixin", function()
      local frame = MakeIndicators(_G.UIParent)
      assert.equal("GamepadTabIndicatorsTemplate", frame.template)
      assert.equal("CouchcraftStubIndLeftTabButton", frame.LeftTabButton:GetName())
      assert.equal(_G.CouchcraftStubIndRightTabButton, frame.RightTabButton)
      assert.equal(_G.GamepadTabIndicatorButtonMixin.OnClick, frame.LeftTabButton.OnClick)
      assert.equal(-1, frame.LeftTabButton.offset)
      assert.equal(1, frame.RightTabButton.offset)
      assert.equal(1, wow.bindingGroupsCreated)
    end)

    itWithExport("OnLoad binds the bumpers to the buttons by name", function()
      local frame = MakeIndicators(_G.UIParent)
      local bindings = wow.activeBindingGroups[1].buttonBindings
      assert.equal("CouchcraftStubIndLeftTabButton", bindings[_G.GAMEPAD_SHOULDER_LEFT])
      assert.equal("CouchcraftStubIndRightTabButton", bindings[_G.GAMEPAD_SHOULDER_RIGHT])
      assert.equal(_G.GAMEPAD_SHOULDER_LEFT, frame.LeftTabButton.inputKey)
    end)

    itWithExport("creation under a visible parent activates the binding group", function()
      MakeIndicators(_G.UIParent)
      assert.equal(1, #wow.bindingCalls)
      assert.equal("activate", wow.bindingCalls[1].kind)
    end)

    itWithExport("OnShow/OnHide activate and deactivate the binding group", function()
      local frame = MakeIndicators(_G.UIParent)
      frame:Hide()
      wow.inCombat = true
      frame:Show()
      frame:Show()
      frame:Hide()
      local kinds = {}
      for i, call in ipairs(wow.bindingCalls) do kinds[i] = call.kind end
      assert.same({ "activate", "deactivate", "activate", "deactivate" }, kinds)
      assert.is_false(wow.bindingCalls[2].inCombat)
      assert.is_true(wow.bindingCalls[3].inCombat)
    end)

    itWithExport("creation under a hidden parent records nothing until the parent shows", function()
      local parent = _G.CreateFrame("Frame", nil, _G.UIParent)
      parent:Hide()
      MakeIndicators(parent)
      assert.equal(0, #wow.bindingCalls)
      parent:Show()
      assert.equal(1, #wow.bindingCalls)
    end)

    itWithExport("SetUpTabs marks tabs ignored by smart navigation and anchors the buttons to the ends", function()
      local window, tabs = MakeWindow(3)
      local ind = MakeIndicators(window)
      ind:SetUpTabs(tabs)
      for _, tab in ipairs(tabs) do assert.is_true(tab.smartNavigationIgnored) end
      assert.equal(3, ind:GetNumTabs())
      assert.equal(tabs[1], select(2, ind.LeftTabButton:GetPoint(1)))
      assert.equal(tabs[3], select(2, ind.RightTabButton:GetPoint(1)))
    end)

    itWithExport("cycles visible tabs, stops at the ends and skips disabled tabs", function()
      local window, tabs = MakeWindow(4)
      tabs[2].isDisabled = true
      tabs[4]:Hide()
      local ind = MakeIndicators(window)
      ind:SetUpTabs(tabs)
      assert.is_false(ind.LeftTabButton.pressable)
      assert.is_true(ind.RightTabButton.pressable)
      ind:Tab(1)
      assert.equal(3, window.selectedTab)
      assert.is_false(ind.RightTabButton.pressable)
      ind:Tab(1)
      assert.equal(3, window.selectedTab)
      ind:Tab(-1)
      assert.equal(1, window.selectedTab)
    end)

    itWithExport("works from a stale position until UpdateTabVisibility or SetCurrentIndex", function()
      local window, tabs = MakeWindow(3)
      local ind = MakeIndicators(window)
      ind:SetUpTabs(tabs)
      tabs[3]:Click() -- a mouse click on the last tab; the component isn't told
      ind:Tab(1)      -- still moves on from tab 1
      assert.equal(2, window.selectedTab)
      tabs[3]:Click()
      ind:UpdateTabVisibility()
      ind:Tab(-1)
      assert.equal(2, window.selectedTab)
      ind:SetCurrentIndex(1)
      ind:Tab(1)
      assert.equal(2, window.selectedTab)
    end)

    itWithExport("starts at the first tab when the selected ID is not found; a second SetUpTabs appends", function()
      local window, tabs = MakeWindow(2)
      window.selectedTab = 99
      local ind = MakeIndicators(window)
      ind:SetUpTabs(tabs)
      ind:Tab(-1)
      assert.equal(99, window.selectedTab) -- already at the first tab
      ind:SetUpTabs(tabs)
      assert.equal(4, ind:GetNumTabs())
    end)

    itWithExport("SetUpTabs(tabs, true) orders the tabs in reverse", function()
      local window, tabs = MakeWindow(2)
      local ind = MakeIndicators(window)
      ind:SetUpTabs(tabs, true)
      assert.equal(tabs[2], select(2, ind.LeftTabButton:GetPoint(1)))
      ind:Tab(-1) -- tab 1 is last in reversed order; moving left reaches tab 2
      assert.equal(2, window.selectedTab)
    end)

    itWithExport("hides both buttons with no visible tabs and honors LockTabs", function()
      local window, tabs = MakeWindow(2)
      local ind = MakeIndicators(window)
      ind:SetUpTabs(tabs)
      assert.is_true(ind.LeftTabButton:IsShown())
      ind:LockTabs(true)
      assert.is_false(ind.RightTabButton.pressable)
      ind:LockTabs(false)
      assert.is_true(ind.RightTabButton.pressable)
      tabs[1]:Hide()
      tabs[2]:Hide()
      ind:UpdateTabVisibility()
      assert.is_false(ind.LeftTabButton:IsShown())
      assert.is_false(ind.RightTabButton:IsShown())
    end)

    itWithExport("ClickCurrentTab falls back to MouseDown/MouseUp for tabs without Click", function()
      local window = _G.CreateFrame("Frame", nil, _G.UIParent)
      local log = {}
      local tab = { IsVisible = function() return true end, GetID = function() return 1 end,
        MouseDown = function() log[#log + 1] = "down" end, MouseUp = function() log[#log + 1] = "up" end }
      window.selectedTab = 1
      local ind = MakeIndicators(window)
      ind:SetUpTabs({ tab })
      ind:ClickCurrentTab()
      assert.same({ "down", "up" }, log)
    end)

    itWithExport("PressBumper reaches the active group's button by name and tabs on key down", function()
      local window, tabs = MakeWindow(3)
      local ind = MakeIndicators(window)
      ind:SetUpTabs(tabs)
      assert.is_true(wow.PressBumper("RIGHT"))
      assert.equal(2, window.selectedTab)
      assert.is_true(wow.PressBumper("LEFT"))
      assert.equal(1, window.selectedTab)
      ind:LockTabs(true)
      wow.PressBumper("RIGHT")
      assert.equal(1, window.selectedTab)
      ind:LockTabs(false)
      ind:Hide() -- inactive group: no response
      assert.is_false(wow.PressBumper("RIGHT"))
      assert.equal(1, window.selectedTab)
      -- a plain click (down == false) does nothing
      ind:Show()
      ind.RightTabButton:Click()
      assert.equal(1, window.selectedTab)
    end)

    itWithExport("Reset clears the loaded mixins and the template frame", function()
      MakeIndicators(_G.UIParent)
      wow.Reset()
      for _, name in ipairs({ "GamepadTabIndicatorsMixin", "GamepadTabIndicatorButtonMixin",
        "CouchcraftStubInd", "CouchcraftStubIndLeftTabButton" }) do
        assert.is_nil(_G[name], name)
      end
      assert.is_nil(table.wipe)
    end)
  end)

  it("SetGamepadFocus triggers registered callbacks and sets manager state", function()
    wow.InstallGamepadUI()
    local window = _G.CreateFrame("Frame")
    local owner, calls = {}, 0
    _G.EventRegistry:RegisterCallback("Gamepad.RefreshFrameFocus", function(self)
      assert.equal(owner, self)
      calls = calls + 1
    end, owner)
    wow.SetGamepadFocus(window, true)
    local manager = _G.GamepadMode.FrameControlsManager
    assert.equal(1, calls)
    assert.equal(window, manager:GetActiveFrame())
    assert.is_true(manager.isUIFocused)
    wow.SetGamepadFocus(nil, false)
    assert.equal(2, calls)
    assert.is_nil(manager:GetActiveFrame())
  end)

  it("SetGamepadFocus orders Unfocus, state change, Focus, then the event", function()
    wow.InstallGamepadUI()
    local manager = _G.GamepadMode.FrameControlsManager
    local log = {}
    local function Window(label)
      local w = _G.CreateFrame("Frame")
      local function Note(what) log[#log + 1] = label .. what .. tostring(manager.focusedFrame == w) end
      function w.FocusGamepad() Note(" focus, active=") end
      function w.UnfocusGamepad() Note(" unfocus, active=") end
      return w
    end
    local a, b = Window("a"), Window("b")
    _G.EventRegistry:RegisterCallback("Gamepad.RefreshFrameFocus", function() log[#log + 1] = "event" end, {})
    wow.SetGamepadFocus(a, true)
    wow.SetGamepadFocus(b, true)
    assert.same({ "a focus, active=true", "event", "a unfocus, active=true", "b focus, active=true", "event" }, log)
  end)

  it("SetGamepadFocus(frame, false) unfocuses but keeps focusedFrame", function()
    wow.InstallGamepadUI()
    local manager = _G.GamepadMode.FrameControlsManager
    local window = _G.CreateFrame("Frame")
    local unfocused = 0
    function window.UnfocusGamepad() unfocused = unfocused + 1 end
    wow.SetGamepadFocus(window, true)
    wow.SetGamepadFocus(window, false)
    assert.equal(1, unfocused)
    assert.equal(window, manager.focusedFrame)
    assert.is_false(manager.isUIFocused)
  end)

  it("SetGamepadFocus to another frame unfocuses the old frame even after the UI was unfocused", function()
    wow.InstallGamepadUI()
    local a, b = _G.CreateFrame("Frame"), _G.CreateFrame("Frame")
    local unfocused = 0
    function a.UnfocusGamepad() unfocused = unfocused + 1 end
    wow.SetGamepadFocus(a, true)
    wow.SetGamepadFocus(a, false)
    assert.equal(1, unfocused)
    wow.SetGamepadFocus(a, false) -- already unfocused: nothing more
    assert.equal(1, unfocused)
    wow.SetGamepadFocus(b, true)
    assert.equal(2, unfocused)
    assert.equal(b, _G.GamepadMode.FrameControlsManager.focusedFrame)
  end)

  it("ClearGamepadFocusState resets the manager without firing the event", function()
    wow.InstallGamepadUI()
    local window = _G.CreateFrame("Frame")
    local calls = 0
    _G.EventRegistry:RegisterCallback("Gamepad.RefreshFrameFocus", function() calls = calls + 1 end, {})
    wow.SetGamepadFocus(window, true)
    wow.ClearGamepadFocusState()
    assert.equal(1, calls)
    assert.is_nil(_G.GamepadMode.FrameControlsManager.focusedFrame)
    assert.is_false(_G.GamepadMode.FrameControlsManager.isUIFocused)
  end)

  it("EventRegistry keys callbacks by owner, validates arguments and can unregister", function()
    wow.InstallGamepadUI()
    local log, owner = {}, {}
    local registry = _G.EventRegistry
    registry:RegisterCallback("E", function() log[#log + 1] = "first" end, owner)
    registry:RegisterCallback("E", function() log[#log + 1] = "second" end, owner)
    registry:TriggerEvent("E")
    assert.same({ "second" }, log)
    assert.has_error(function() registry:RegisterCallback(5, function() end, owner) end)
    assert.has_error(function() registry:RegisterCallback("E", "nope", owner) end)
    registry:UnregisterCallback("E", owner)
    registry:TriggerEvent("E")
    assert.same({ "second" }, log)
  end)

  it("hooksecurefunc requires an existing function", function()
    local t = {}
    assert.has_error(function() _G.hooksecurefunc(t, "Missing", function() end) end)
  end)

  it("a disabled button ignores Click", function()
    local button = _G.CreateFrame("Button")
    local clicked = 0
    button:SetScript("OnClick", function() clicked = clicked + 1 end)
    button:Disable()
    button:Click()
    assert.equal(0, clicked)
    button:Enable()
    button:Click()
    assert.equal(1, clicked)
  end)

  it("SetInputStyle drives C_InputInterfaceStyle.GetCurrentStyle", function()
    wow.InstallGamepadUI()
    local types = _G.Enum.InputDeviceInterfaceType
    assert.equal(types.Mkb, _G.C_InputInterfaceStyle.GetCurrentStyle())
    wow.SetInputStyle("Gamepad")
    assert.equal(types.Gamepad, _G.C_InputInterfaceStyle.GetCurrentStyle())
    assert.has_error(function() wow.SetInputStyle("Touch") end)
  end)

  it("C_AddOns.IsAddOnLoaded returns loadedOrLoading, loaded for names in loadedAddOns", function()
    assert.same({ false, false }, { _G.C_AddOns.IsAddOnLoaded("Blizzard_Foo") })
    wow.loadedAddOns.Blizzard_Foo = true
    assert.same({ true, true }, { _G.C_AddOns.IsAddOnLoaded("Blizzard_Foo") })
  end)

  it("Reset clears every controller UI global and recorded state", function()
    wow.InstallGamepadUI()
    wow.loadedAddOns.X = true
    _G.GamepadMode.ActivateBindingGroup(_G.GamepadMode.CreateBindingGroup("x"))
    wow.Reset()
    for _, name in ipairs({ "GamepadTabIndicatorsMixin", "GamepadTabIndicatorButtonMixin", "GamepadMode",
      "EventRegistry", "C_InputInterfaceStyle", "Enum", "PanelTemplates_GetSelectedTab",
      "GlueTemplates_GetSelectedTab", "InGlue", "SmartNavigation_MarkFrameIgnored",
      "GAMEPAD_SHOULDER_LEFT", "GAMEPAD_SHOULDER_RIGHT" }) do
      assert.is_nil(_G[name], name)
    end
    assert.is_nil(table.wipe)
    assert.same({}, wow.loadedAddOns)
    assert.same({}, wow.bindingCalls)
    assert.same({}, wow.activeBindingGroups)
    assert.equal(0, wow.bindingGroupsCreated)
  end)

  describe("override bindings", function()
    it("SetOverrideBindingClick sets and ClearOverrideBindings clears an owner's bindings", function()
      local owner, other = _G.CreateFrame("Frame"), _G.CreateFrame("Frame")
      _G.SetOverrideBindingClick(owner, true, "PADRSHOULDER", "CouchcraftStubR", "LeftButton")
      _G.SetOverrideBindingClick(other, false, "PADLSHOULDER", "CouchcraftStubL")
      assert.same({ button = "CouchcraftStubR", mouse = "LeftButton", priority = true },
        wow.overrideBindings[owner].PADRSHOULDER)
      _G.ClearOverrideBindings(owner)
      assert.is_nil(wow.overrideBindings[owner])
      assert.is_table(wow.overrideBindings[other])
      assert.equal(3, #wow.overrideCalls)
      assert.same({ "set", "set", "clear" },
        { wow.overrideCalls[1].kind, wow.overrideCalls[2].kind, wow.overrideCalls[3].kind })
      assert.has_error(function() _G.SetOverrideBindingClick(owner, true, "PADRSHOULDER", 5) end)
    end)

    it("calls made in combat are recorded as blocked and not applied", function()
      local owner = _G.CreateFrame("Frame")
      _G.SetOverrideBindingClick(owner, true, "PADRSHOULDER", "CouchcraftStubR")
      wow.inCombat = true
      _G.ClearOverrideBindings(owner)
      _G.SetOverrideBindingClick(owner, true, "PADLSHOULDER", "CouchcraftStubL")
      assert.equal(2, #wow.blocked)
      assert.is_true(wow.overrideCalls[2].inCombat)
      assert.is_table(wow.overrideBindings[owner].PADRSHOULDER)
      assert.is_nil(wow.overrideBindings[owner].PADLSHOULDER)
    end)

    it("PressBumper clicks the overridden button down, then up, priority bindings first", function()
      local log = {}
      local function Button(name)
        local button = _G.CreateFrame("Button", name)
        button:RegisterForClicks("AnyDown", "AnyUp")
        button:SetScript("OnClick", function(_, mouse, down) log[#log + 1] = { name, mouse, down } end)
      end
      Button("CouchcraftStubLow")
      Button("CouchcraftStubHigh")
      _G.SetOverrideBindingClick(_G.CreateFrame("Frame"), false, "PADRSHOULDER", "CouchcraftStubLow")
      _G.SetOverrideBindingClick(_G.CreateFrame("Frame"), true, "PADRSHOULDER", "CouchcraftStubHigh", "LeftButton")
      assert.is_true(wow.PressBumper("RIGHT"))
      assert.is_false(wow.PressBumper("LEFT"))
      assert.same({ { "CouchcraftStubHigh", "LeftButton", true }, { "CouchcraftStubHigh", "LeftButton", false } },
        log)
    end)

    it("Reset clears the override state and the input icon fakes", function()
      wow.InstallInputIcons()
      _G.SetOverrideBindingClick(_G.CreateFrame("Frame"), true, "PADRSHOULDER", "X")
      wow.inCombat = true
      _G.ClearOverrideBindings(_G.CreateFrame("Frame"))
      wow.Reset()
      assert.same({}, wow.overrideBindings)
      assert.same({}, wow.overrideCalls)
      assert.same({}, wow.blocked)
      assert.is_nil(_G.InputIconTextureSetUtility)
      assert.is_nil(_G.InputIconTextureState)
      assert.is_function(_G.SetOverrideBindingClick)
      assert.is_function(_G.ClearOverrideBindings)
    end)
  end)

  describe("secure action buttons", function()
    local function SecureButton(name)
      return _G.CreateFrame("Button", name, _G.UIParent, "SecureActionButtonTemplate, SmartNavigationIgnoredTemplate")
    end

    --- A plain Blizzard-like button that logs each click and whether it ran inside a secure click.
    local function Target(log)
      local target = _G.CreateFrame("Button")
      target:SetScript("OnClick", function(_, mouse, down) log[#log + 1] = { mouse, down, wow.inSecureClick } end)
      return target
    end

    it("accepts a comma-separated template list; SecureActionButtonTemplate makes a protected button", function()
      local button = SecureButton("CouchcraftStubSecure")
      assert.same({ "SecureActionButtonTemplate", "SmartNavigationIgnoredTemplate" }, button.templates)
      assert.equal("SecureActionButtonTemplate, SmartNavigationIgnoredTemplate", button.template)
      assert.is_true(button.protected)
      assert.is_true(button.smartNavigationIgnored)
      assert.is_function(button.scripts.OnClick)
      assert.is_nil(_G.CreateFrame("Button").protected)
    end)

    it("an unknown name anywhere in the list errors and creates nothing", function()
      local before = #wow.frames
      assert.has_error(function()
        _G.CreateFrame("Button", "CouchcraftStubBad", nil, "SecureActionButtonTemplate, NoSuchTemplate")
      end)
      assert.equal(before, #wow.frames)
      assert.is_nil(_G.CouchcraftStubBad)
    end)

    it("SetAttribute/GetAttribute round-trip on any frame", function()
      local frame = _G.CreateFrame("Frame")
      assert.is_nil(frame:GetAttribute("x"))
      frame:SetAttribute("x", 5)
      assert.equal(5, frame:GetAttribute("x"))
    end)

    it("protected frames block attribute, show/hide, anchor and parent changes in combat", function()
      local button = SecureButton()
      local plain = _G.CreateFrame("Frame")
      button:SetAttribute("type", "click")
      wow.inCombat = true
      button:SetAttribute("type", "macro")
      button:Hide()
      button:Show()
      button:SetPoint("CENTER")
      button:ClearAllPoints()
      button:SetAllPoints()
      button:SetParent(plain)
      plain:Hide() -- unprotected frames are not restricted
      plain:SetPoint("CENTER")
      local kinds = {}
      for i, call in ipairs(wow.blocked) do kinds[i] = call.kind end
      assert.same({ "SetAttribute", "Hide", "Show", "SetPoint", "ClearAllPoints", "SetAllPoints", "SetParent" }, kinds)
      assert.equal("click", button:GetAttribute("type"))
      assert.is_true(button:IsShown())
      assert.same({}, button.points)
      assert.equal(_G.UIParent, button:GetParent())
      assert.is_false(plain:IsShown())
      wow.inCombat = false
      button:SetAttribute("type", "macro")
      assert.equal("macro", button:GetAttribute("type"))
    end)

    it("SetParent moves a frame between parents' child lists", function()
      local a, b = _G.CreateFrame("Frame"), _G.CreateFrame("Frame")
      local child = _G.CreateFrame("Frame", nil, a)
      child:SetParent(b)
      assert.equal(b, child:GetParent())
      assert.same({}, a.children)
      assert.same({ child }, b.children)
    end)

    it("type click with useOnKeyDown clicks clickbutton once per down/up pair, on the down", function()
      local log = {}
      local target = Target(log)
      local button = SecureButton("CouchcraftStubSecureR")
      button:RegisterForClicks("AnyDown", "AnyUp")
      button:SetAttribute("type", "click")
      button:SetAttribute("useOnKeyDown", true)
      button:SetAttribute("clickbutton", target)
      _G.SetOverrideBindingClick(_G.CreateFrame("Frame"), true, "PADRSHOULDER", "CouchcraftStubSecureR", "LeftButton")
      assert.is_false(wow.inSecureClick)
      wow.PressBumper("RIGHT")
      assert.same({ { "LeftButton", false, true } }, log)
      assert.is_false(wow.inSecureClick)
      assert.equal(1, #wow.secureClicks)
      assert.same({ button = button, target = target, mouse = "LeftButton", inCombat = false }, wow.secureClicks[1])
    end)

    it("registers no clicks by default: useOnKeyDown true needs RegisterForClicks for the down", function()
      local log = {}
      local button = SecureButton("CouchcraftStubSecureNoReg")
      assert.is_nil(button.registeredClicks)
      button:SetAttribute("type", "click")
      button:SetAttribute("useOnKeyDown", true)
      button:SetAttribute("clickbutton", Target(log))
      _G.SetOverrideBindingClick(_G.CreateFrame("Frame"), true, "PAD1", "CouchcraftStubSecureNoReg", "LeftButton")
      assert.is_true(wow.PressKey("PAD1"))
      assert.same({}, log) -- only the up click arrives, and useOnKeyDown ignores it
      assert.equal(0, #wow.secureClicks)
      button:RegisterForClicks("AnyDown", "AnyUp")
      wow.PressKey("PAD1")
      assert.equal(1, #log)
      assert.equal(1, #wow.secureClicks)
    end)

    it("useOnKeyDown false acts on the up; unset follows the ActionButtonUseKeyDown CVar", function()
      local log = {}
      local button = SecureButton()
      button:SetAttribute("type", "click")
      button:SetAttribute("clickbutton", Target(log))
      button:SetAttribute("useOnKeyDown", false)
      button.scripts.OnClick(button, "LeftButton", true)
      assert.equal(0, #log)
      button.scripts.OnClick(button, "LeftButton", false)
      assert.equal(1, #log)
      button:SetAttribute("useOnKeyDown", nil)
      wow.actionButtonUseKeyDown = false
      button.scripts.OnClick(button, "LeftButton", true)
      assert.equal(1, #log)
      wow.actionButtonUseKeyDown = true
      button.scripts.OnClick(button, "LeftButton", true)
      assert.equal(2, #log)
    end)

    it("does nothing without type click or a clickbutton that has Click", function()
      local log = {}
      local button = SecureButton()
      button:SetAttribute("useOnKeyDown", true)
      button:SetAttribute("clickbutton", Target(log))
      button.scripts.OnClick(button, "LeftButton", true) -- no type
      button:SetAttribute("type", "click")
      button:SetAttribute("clickbutton", _G.CreateFrame("Frame")) -- no Click
      button.scripts.OnClick(button, "LeftButton", true)
      button:SetAttribute("clickbutton", nil)
      button.scripts.OnClick(button, "LeftButton", true)
      assert.same({}, log)
      assert.same({}, wow.secureClicks)
    end)

    it("a click delegated to a disabled button does nothing", function()
      local log = {}
      local target = Target(log)
      target:Disable()
      local button = SecureButton()
      button:SetAttribute("type", "click")
      button:SetAttribute("clickbutton", target)
      button.scripts.OnClick(button, "LeftButton", true)
      assert.same({}, log)
    end)

    it("an error in the clicked button still resets inSecureClick", function()
      local target = _G.CreateFrame("Button")
      target:SetScript("OnClick", function() error("boom") end)
      local button = SecureButton()
      button:SetAttribute("type", "click")
      button:SetAttribute("clickbutton", target)
      assert.has_error(function() button.scripts.OnClick(button, "LeftButton", true) end)
      assert.is_false(wow.inSecureClick)
    end)

    it("PressBumper and Click run PreClick, OnClick, then PostClick", function()
      local order = {}
      local target = _G.CreateFrame("Button")
      target:SetScript("OnClick", function() order[#order + 1] = "target" end)
      local button = SecureButton("CouchcraftStubSecureL")
      button:RegisterForClicks("AnyDown", "AnyUp")
      button:SetAttribute("type", "click")
      button:SetAttribute("useOnKeyDown", true)
      button:SetAttribute("clickbutton", target)
      button:SetScript("PreClick", function(_, _, down) order[#order + 1] = "pre " .. tostring(down) end)
      button:SetScript("PostClick", function(_, _, down) order[#order + 1] = "post " .. tostring(down) end)
      _G.SetOverrideBindingClick(_G.CreateFrame("Frame"), true, "PADLSHOULDER", "CouchcraftStubSecureL", "LeftButton")
      wow.PressBumper("LEFT")
      assert.same({ "pre true", "target", "post true", "pre false", "post false" }, order)
      local plain, seen = _G.CreateFrame("Button"), {}
      plain:SetScript("OnClick", function(_, mouse, down) seen[#seen + 1] = { "click", mouse, down } end)
      plain:SetScript("PostClick", function() seen[#seen + 1] = "post" end)
      plain:Click("RightButton", true)
      assert.same({ { "click", "RightButton", true }, "post" }, seen)
    end)

    it("AdvanceTime runs OnUpdate once on visible frames with the elapsed time", function()
      local calls = {}
      local shown, hidden = _G.CreateFrame("Frame"), _G.CreateFrame("Frame")
      shown:SetScript("OnUpdate", function(self, elapsed) calls[#calls + 1] = { self, elapsed } end)
      hidden:SetScript("OnUpdate", function(self, elapsed) calls[#calls + 1] = { self, elapsed } end)
      hidden:Hide()
      wow.AdvanceTime(0.25)
      assert.same({ { shown, 0.25 } }, calls)
      shown:SetScript("OnUpdate", nil)
      wow.AdvanceTime(1)
      assert.equal(1, #calls)
    end)

    it("Reset clears the secure click state", function()
      local button = SecureButton()
      local target = _G.CreateFrame("Button")
      button:SetAttribute("type", "click")
      button:SetAttribute("clickbutton", target)
      button.scripts.OnClick(button, "LeftButton", true)
      wow.actionButtonUseKeyDown = false
      wow.inSecureClick = true
      wow.Reset()
      assert.same({}, wow.secureClicks)
      assert.is_false(wow.inSecureClick)
      assert.is_true(wow.actionButtonUseKeyDown)
    end)
  end)

  describe("own-icon support", function()
    it("accepts SmartNavigationIgnoredTemplate as key-value only", function()
      local button = _G.CreateFrame("Button", "CouchcraftStubNav", nil, "SmartNavigationIgnoredTemplate")
      assert.is_true(button.smartNavigationIgnored)
      assert.equal("SmartNavigationIgnoredTemplate", button.template)
      assert.equal(0, wow.bindingGroupsCreated)
    end)

    it("records RegisterForClicks and texture atlases", function()
      local button = _G.CreateFrame("Button")
      button:RegisterForClicks("LeftButtonDown", "LeftButtonUp")
      assert.same({ "LeftButtonDown", "LeftButtonUp" }, button.registeredClicks)
      local texture = button:CreateTexture(nil, "ARTWORK")
      texture:SetAllPoints()
      assert.equal(button, texture.allPoints)
      assert.is_nil(texture:GetAtlas())
      texture:SetAtlas("some-atlas")
      assert.equal("some-atlas", texture:GetAtlas())
      assert.equal("Texture", texture:GetObjectType())
      button:Hide()
      assert.is_false(texture:IsVisible())
    end)

    it("InstallInputIcons fakes the bumper atlas lookup", function()
      assert.is_nil(_G.InputIconTextureSetUtility)
      wow.InstallInputIcons()
      local textures = _G.InputIconTextureSetUtility.GetActiveInputIconButtonTextures("PADLSHOULDER")
      assert.equal("test-PADLSHOULDER-normal", textures[_G.InputIconTextureState.Normal])
      assert.equal("test-PADLSHOULDER-disabled", textures[_G.InputIconTextureState.Disabled])
      assert.has_error(function() _G.InputIconTextureSetUtility.GetActiveInputIconButtonTextures(nil) end)
    end)
  end)
end)

describe("wow_stubs Settings", function()
  before_each(function() wow.Reset() end)

  it("is missing after Reset and with a fresh settingsUI", function()
    wow.InstallSettings()
    assert.is_table(_G.Settings)
    wow.Reset()
    assert.is_nil(_G.Settings)
    assert.is_nil(_G.CreateSettingsListSectionHeaderInitializer)
    assert.same({ categories = {}, addOnCategories = {}, settings = {}, opened = {} }, wow.settingsUI)
  end)

  describe("after InstallSettings", function()
    local S
    before_each(function()
      wow.InstallSettings()
      S = _G.Settings
    end)

    it("creates categories with unique ids and an ordered layout", function()
      local c1, l1 = S.RegisterVerticalLayoutCategory("One")
      local c2 = S.RegisterVerticalLayoutCategory("Two")
      assert.equal("One", c1:GetName())
      assert.are_not.equal(c1:GetID(), c2:GetID())
      l1:AddInitializer("a")
      l1:AddInitializer("b")
      assert.same({ "a", "b" }, l1.initializers)
      S.RegisterAddOnCategory(c1)
      assert.same({ c1 }, wow.settingsUI.addOnCategories)
    end)

    it("writes the default only when the slot is nil and rejects bad arguments", function()
      local cat = S.RegisterVerticalLayoutCategory("C")
      local tbl = { a = false }
      S.RegisterAddOnSetting(cat, "V_A", "a", tbl, "boolean", "A", true)
      S.RegisterAddOnSetting(cat, "V_B", "b", tbl, "boolean", "B", true)
      assert.is_false(tbl.a)
      assert.is_true(tbl.b)
      assert.has_error(function() S.RegisterAddOnSetting(cat, "V_A", "a", tbl, "boolean", "A", true) end)
      assert.has_error(function() S.RegisterAddOnSetting(cat, "V_C", "c", tbl, "boolean", "C", function() end) end)
      assert.has_error(function() S.RegisterAddOnSetting(cat, "V_D", "d", "nope", "boolean", "D", true) end)
      assert.has_error(function() S.RegisterAddOnSetting(cat, "V_F", "f", tbl, nil, function() end, true) end)
      assert.has_error(function() S.RegisterAddOnSetting(cat, function() end, "e", tbl, "boolean", "E", true) end)
      assert.equal(S.GetSetting("V_B"), wow.settingsUI.settings.V_B)
    end)

    it("SetValue writes the table and fires callbacks; wrong type errors", function()
      local cat = S.RegisterVerticalLayoutCategory("C")
      local tbl = {}
      local setting = S.RegisterAddOnSetting(cat, "V", "k", tbl, "boolean", "Name", true)
      local seen
      setting:SetValueChangedCallback(function(s, v) seen = { s, v } end)
      setting:SetValue(false)
      assert.is_false(tbl.k)
      assert.is_false(setting:GetValue())
      assert.same({ setting, false }, seen)
      tbl.k = true
      assert.is_true(setting:GetValue())
      assert.has_error(function() setting:SetValue("x") end)
      assert.is_true(tbl.k)
      assert.equal("V", setting:GetVariable())
      assert.equal("boolean", setting:GetVariableType())
      assert.equal("Name", setting:GetName())
    end)

    it("CreateCheckbox adds an initializer and rejects non-boolean settings", function()
      local cat, layout = S.RegisterVerticalLayoutCategory("C")
      local tbl = {}
      local bool = S.RegisterAddOnSetting(cat, "VB", "b", tbl, S.VarType.Boolean, "Bool", S.Default.True)
      local str = S.RegisterAddOnSetting(cat, "VS", "s", tbl, S.VarType.String, "Str", "x")
      local init = S.CreateCheckbox(cat, bool, "tip")
      assert.same({ init }, layout.initializers)
      assert.equal("Bool", init:GetName())
      assert.equal("tip", init:GetTooltip())
      assert.equal(bool, init:GetSetting())
      assert.has_error(function() S.CreateCheckbox(cat, str, "tip") end)
    end)

    it("evaluates parent predicates and rejects bad parents", function()
      local cat = S.RegisterVerticalLayoutCategory("C")
      local tbl = { p = true }
      local ps = S.RegisterAddOnSetting(cat, "P", "p", tbl, "boolean", "P", true)
      local cs = S.RegisterAddOnSetting(cat, "C", "c", tbl, "boolean", "C", true)
      local parent = S.CreateCheckbox(cat, ps)
      local child = S.CreateCheckbox(cat, cs)
      assert.is_nil(child:GetParentInitializer())
      child:SetParentInitializer(parent, function() return ps:GetValue() end)
      assert.equal(parent, child:GetParentInitializer())
      assert.is_true(child:EvaluateModifyPredicates())
      ps:SetValue(false)
      assert.is_false(child:EvaluateModifyPredicates())
      assert.has_error(function() child:SetParentInitializer(child) end)
      assert.has_error(function() child:SetParentInitializer(nil) end)
    end)

    it("creates section headers", function()
      local header = _G.CreateSettingsListSectionHeaderInitializer("Head", "tip", nil)
      assert.equal("header", header.kind)
      assert.equal("Head", header:GetName())
    end)

    it("OpenToCategory records the id, scroll target and combat flag", function()
      S.OpenToCategory(7)
      wow.inCombat = true
      S.OpenToCategory(8, "x")
      assert.same({
        { id = 7, scrollTo = nil, inCombat = false },
        { id = 8, scrollTo = "x", inCombat = true },
      }, wow.settingsUI.opened)
    end)
  end)

  describe("signatures against Blizzard's export", function()
    local function Lines(file)
      local f = assert(io.open(wow.BlizzardUIPath() .. "/Blizzard_Settings_Shared/" .. file, "r"))
      local text = f:read("*a")
      f:close()
      return text
    end

    it("match the function lines in the export", function()
      if not wow.HasBlizzardUI() then pending(wow.BLIZZARD_UI_MISSING) end
      local settings, controls, setting = Lines("Blizzard_Settings.lua"), Lines("Blizzard_SettingControls.lua"),
        Lines("Blizzard_Setting.lua")
      local function has(text, sig)
        local line = "function " .. sig
        assert.is_truthy(text:find(line .. "\n", 1, true) or text:find(line .. "\r", 1, true),
          "missing in export: " .. sig)
      end
      has(settings, "Settings.RegisterVerticalLayoutCategory(name)")
      has(settings, "Settings.RegisterAddOnCategory(category)")
      has(settings, "Settings.RegisterAddOnSetting(categoryTbl, variable, variableKey, variableTbl, "
        .. "variableType, name, defaultValue)")
      has(settings, "Settings.CreateCheckbox(category, setting, tooltip)")
      has(settings, "Settings.OpenToCategory(categoryID, scrollToElementName)")
      has(controls, "CreateSettingsListSectionHeaderInitializer(name, tooltip, newTagID)")
      has(controls, "SettingsElementHierarchyMixin:SetParentInitializer(parentInitializer, modifyPredicate)")
      has(setting, "SettingMixin:SetValueChangedCallback(callback)")
    end)
  end)
end)

describe("wow_stubs Auction House and key presses", function()
  before_each(function() wow.Reset() end)

  local function Shown(button) return button:IsShown() end

  it("Button:SetEnabled enables and disables", function()
    local button = _G.CreateFrame("Button")
    button:SetEnabled(false)
    assert.is_false(button:IsEnabled())
    button:SetEnabled(true)
    assert.is_true(button:IsEnabled())
  end)

  describe("PressKey", function()
    it("clicks the overridden button down, then up, priority first, and is false when unbound", function()
      local log = {}
      local function Button(name)
        local button = _G.CreateFrame("Button", name)
        button:RegisterForClicks("AnyDown", "AnyUp")
        button:SetScript("PreClick", function(_, _, down) log[#log + 1] = { name, "pre", down } end)
        button:SetScript("OnClick", function(_, _, down) log[#log + 1] = { name, "click", down } end)
        button:SetScript("PostClick", function(_, _, down) log[#log + 1] = { name, "post", down } end)
      end
      Button("CouchcraftKeyLow")
      Button("CouchcraftKeyHigh")
      assert.is_false(wow.PressKey("PAD1"))
      _G.SetOverrideBindingClick(_G.CreateFrame("Frame"), false, "PAD1", "CouchcraftKeyLow")
      _G.SetOverrideBindingClick(_G.CreateFrame("Frame"), true, "PAD1", "CouchcraftKeyHigh")
      assert.is_true(wow.PressKey("PAD1"))
      assert.same({
        { "CouchcraftKeyHigh", "pre", true }, { "CouchcraftKeyHigh", "click", true },
        { "CouchcraftKeyHigh", "post", true }, { "CouchcraftKeyHigh", "pre", false },
        { "CouchcraftKeyHigh", "click", false }, { "CouchcraftKeyHigh", "post", false },
      }, log)
      assert.is_false(wow.PressKey("PAD2"))
    end)

    it("delivers only the registered clicks (plain buttons: up only)", function()
      local log = {}
      local function Button(name, ...)
        local button = _G.CreateFrame("Button", name)
        if select("#", ...) > 0 then button:RegisterForClicks(...) end
        button:SetScript("OnClick", function(_, _, down) log[#log + 1] = down end)
      end
      Button("CouchcraftKeyPlain")
      _G.SetOverrideBindingClick(_G.CreateFrame("Frame"), false, "PAD1", "CouchcraftKeyPlain")
      assert.is_true(wow.PressKey("PAD1"))
      assert.same({ false }, log)
      log = {}
      Button("CouchcraftKeyDown", "LeftButtonDown")
      _G.SetOverrideBindingClick(_G.CreateFrame("Frame"), true, "PAD1", "CouchcraftKeyDown")
      wow.PressKey("PAD1")
      assert.same({ true }, log)
      log = {}
      Button("CouchcraftKeyAny", "AnyDown", "AnyUp")
      _G.SetOverrideBindingClick(_G.CreateFrame("Frame"), true, "PAD2", "CouchcraftKeyAny")
      wow.PressKey("PAD2")
      assert.same({ true, false }, log)
    end)

    it("is false when the bound button is missing", function()
      _G.SetOverrideBindingClick(_G.CreateFrame("Frame"), false, "PAD2", "CouchcraftNoSuchButton")
      assert.is_false(wow.PressKey("PAD2"))
    end)

    it("same priority: the most recently set binding wins; a lower priority never does", function()
      local first, second = _G.CreateFrame("Frame"), _G.CreateFrame("Frame")
      _G.SetOverrideBindingClick(first, true, "PAD1", "CouchcraftFirst", "LeftButton")
      _G.SetOverrideBindingClick(second, true, "PAD1", "CouchcraftSecond", "LeftButton")
      assert.equal("CLICK CouchcraftSecond:LeftButton", _G.GetBindingAction("PAD1", true))
      _G.SetOverrideBindingClick(first, true, "PAD1", "CouchcraftFirst", "LeftButton")
      assert.equal("CLICK CouchcraftFirst:LeftButton", _G.GetBindingAction("PAD1", true))
      _G.SetOverrideBindingClick(second, false, "PAD1", "CouchcraftLow", "LeftButton")
      assert.equal("CLICK CouchcraftFirst:LeftButton", _G.GetBindingAction("PAD1", true))
      _G.ClearOverrideBindings(first)
      assert.equal("CLICK CouchcraftLow:LeftButton", _G.GetBindingAction("PAD1", true))
    end)
  end)

  describe("GetBindingAction", function()
    it("returns the winning override with checkOverride, else an empty string", function()
      assert.equal("", _G.GetBindingAction("PAD1", true))
      _G.SetOverrideBindingClick(_G.CreateFrame("Frame"), true, "PAD1", "CouchcraftX")
      assert.equal("CLICK CouchcraftX:LeftButton", _G.GetBindingAction("PAD1", true))
      _G.SetOverrideBindingClick(_G.CreateFrame("Frame"), true, "PAD2", "CouchcraftY", "RightButton")
      assert.equal("CLICK CouchcraftY:RightButton", _G.GetBindingAction("PAD2", true))
      assert.equal("", _G.GetBindingAction("PAD1"))
    end)

    it("is reset with the other stubs", function()
      _G.SetOverrideBindingClick(_G.CreateFrame("Frame"), true, "PAD1", "CouchcraftX")
      wow.Reset()
      assert.equal("", _G.GetBindingAction("PAD1", true))
    end)
  end)

  describe("MakeBuyDialog", function()
    local ah, dialog
    before_each(function()
      ah = wow.MakeAuctionHouse()
      dialog = ah.BuyDialog
    end)

    local function Row(state)
      dialog:SetState(state)
      local b, c, o = dialog.BuyNowButton, dialog.CancelButton, dialog.OkayButton
      return { Shown(b), b:IsEnabled(), Shown(c), c:IsEnabled(), Shown(o) }
    end

    it("is an unnamed hidden child of the AH with hidden buttons", function()
      assert.is_nil(dialog.name)
      assert.equal(ah, dialog:GetParent())
      assert.is_false(dialog:IsShown())
      assert.is_false(Shown(dialog.BuyNowButton))
      assert.is_false(Shown(dialog.CancelButton))
      assert.is_false(Shown(dialog.OkayButton))
    end)

    it("applies each state's shown and enabled buttons", function()
      assert.same({ true, false, true, false, false }, Row("WaitingForQuote"))
      assert.same({ true, true, true, true, false }, Row("PriceConfirmed"))
      assert.same({ true, true, true, true, false }, Row("PriceUpdated"))
      assert.same({ false, false, false, false, true }, Row("PriceUnavailable"))
      assert.same({ true, false, true, false, false }, Row("Purchasing"))
      assert.same({ true, false, true, false, false }, Row("Waiting"))
      assert.equal("Waiting", dialog.state)
      assert.is_true(dialog.OkayButton:IsEnabled())
    end)

    it("notEnoughMoney leaves Buy Now disabled for the price states", function()
      dialog.notEnoughMoney = true
      assert.same({ true, false, true, true, false }, Row("PriceConfirmed"))
      assert.same({ true, false, true, true, false }, Row("PriceUpdated"))
    end)

    it("an unknown state hides the dialog", function()
      dialog:Show()
      dialog:SetState("Bogus")
      assert.is_false(dialog:IsShown())
      assert.equal("Bogus", dialog.state)
    end)

    it("StartPurchase waits for the quote, then shows", function()
      dialog:StartPurchase()
      assert.is_true(dialog:IsShown())
      assert.equal("WaitingForQuote", dialog.state)
    end)

    it("BuyNow click purchases and records the click; Cancel and Okay hide", function()
      dialog:StartPurchase()
      dialog:SetState("PriceConfirmed")
      dialog.BuyNowButton:Click()
      assert.equal(1, dialog.purchases)
      assert.equal("Purchasing", dialog.state)
      assert.same({ { button = "BuyNow", secure = false, inCombat = false } }, dialog.clicks)
      dialog:SetState("PriceConfirmed")
      wow.inCombat = true
      dialog.CancelButton:Click()
      assert.is_false(dialog:IsShown())
      assert.same({ button = "Cancel", secure = false, inCombat = true }, dialog.clicks[2])
      dialog:Show()
      dialog:SetState("PriceUnavailable")
      dialog.OkayButton:Click()
      assert.is_false(dialog:IsShown())
      assert.equal("Okay", dialog.clicks[3].button)
    end)

    it("a disabled Buy Now ignores clicks", function()
      dialog:StartPurchase()
      dialog.BuyNowButton:Click()
      assert.equal(0, dialog.purchases)
      assert.equal(0, #dialog.clicks)
    end)

    it("records secure clicks", function()
      dialog:SetState("PriceConfirmed")
      local secure = _G.CreateFrame("Button", "CouchcraftSecureProbe", nil, "SecureActionButtonTemplate")
      secure:SetAttribute("type", "click")
      secure:SetAttribute("clickbutton", dialog.BuyNowButton)
      secure:Click("LeftButton", true)
      assert.is_true(dialog.clicks[1].secure)
    end)
  end)

  describe("MakeAuctionHouse", function()
    it("installs AuctionHouseFrame under UIParent with three tabs and Buy selected", function()
      local ah = wow.MakeAuctionHouse()
      assert.equal(ah, _G.AuctionHouseFrame)
      assert.equal(_G.UIParent, ah:GetParent())
      assert.equal(3, #ah.Tabs)
      assert.equal(1, ah.selectedTab)
    end)

    it("a tab click changes mode and hides the dialog; the same mode does not", function()
      local ah = wow.MakeAuctionHouse()
      ah:Show()
      ah.BuyDialog:Show()
      ah.Tabs[1]:Click()
      assert.is_true(ah.BuyDialog:IsShown())
      ah.Tabs[2]:Click()
      assert.equal(2, ah.selectedTab)
      assert.is_false(ah.BuyDialog:IsShown())
    end)

    it("hiding the AH fires the dialog's OnHide while IsShown stays true", function()
      local ah = wow.MakeAuctionHouse()
      ah:Show()
      local hidden = 0
      ah.BuyDialog:SetScript("OnHide", function() hidden = hidden + 1 end)
      ah.BuyDialog:StartPurchase()
      ah:Hide()
      assert.equal(1, hidden)
      assert.is_true(ah.BuyDialog:IsShown())
      assert.is_false(ah.BuyDialog:IsVisible())
    end)

    it("a purchase is in CommoditiesBuy mode: the Buy tab and reopening the AH hide the dialog", function()
      local ah = wow.MakeAuctionHouse()
      ah:Show()
      ah.BuyDialog:StartPurchase()
      assert.equal("CommoditiesBuy", ah:GetDisplayMode())
      assert.equal(1, ah.selectedTab)
      assert.is_true(ah.BuyDialog:IsShown())
      ah.Tabs[1]:Click()
      assert.equal("Buy", ah:GetDisplayMode())
      assert.is_false(ah.BuyDialog:IsShown())
      ah.BuyDialog:StartPurchase()
      ah:Hide()
      ah:Show()
      assert.is_false(ah.BuyDialog:IsShown())
    end)

    it("records C_AuctionHouse reads", function()
      wow.MakeAuctionHouse()
      assert.same({}, wow.auctionHouseAPIReads)
      _G.C_AuctionHouse.ConfirmCommoditiesPurchase(1, 2)
      assert.same({ "ConfirmCommoditiesPurchase" }, wow.auctionHouseAPIReads)
    end)

    it("the fake dialog itself never reads C_AuctionHouse", function()
      local ah = wow.MakeAuctionHouse()
      ah:Show()
      ah.BuyDialog:StartPurchase()
      ah.BuyDialog:SetState("PriceConfirmed")
      ah.BuyDialog.BuyNowButton:Click()
      ah.Tabs[3]:Click()
      assert.same({}, wow.auctionHouseAPIReads)
    end)

    it("Reset clears the globals and the recorded reads", function()
      wow.MakeAuctionHouse()
      local _ = _G.C_AuctionHouse.Foo
      wow.Reset()
      assert.is_nil(_G.AuctionHouseFrame)
      assert.is_nil(_G.C_AuctionHouse)
      assert.same({}, wow.auctionHouseAPIReads)
    end)
  end)

  describe("spec 007 stubs", function()
    it("Button text, string width, colour texture, clamping and atlas size", function()
      local button = _G.CreateFrame("Button")
      assert.is_nil(button:GetText())
      button:SetText("Hi")
      assert.equal("Hi", button:GetText())
      local fs = button:CreateFontString()
      assert.equal(0, fs:GetStringWidth())
      fs:SetText("")
      assert.equal(0, fs:GetStringWidth())
      fs:SetText("Cancel")
      assert.equal(36, fs:GetStringWidth())
      local tex = button:CreateTexture()
      tex:SetAtlas("some-atlas", true)
      assert.equal("some-atlas", tex:GetAtlas())
      assert.is_true(tex.useAtlasSize)
      tex:SetColorTexture(0, 0, 0, 0.6)
      assert.same({ 0, 0, 0, 0.6 }, tex.colorTexture)
      assert.is_false(button:IsClampedToScreen())
      button:SetClampedToScreen(true)
      assert.is_true(button:IsClampedToScreen())
      button:SetSize(3, 4)
      assert.same({ 3, 4 }, { button:GetSize() })
    end)

    it("C_Texture.GetAtlasInfo knows the footer atlases by default and Reset restores them", function()
      assert.is_table(_G.C_Texture.GetAtlasInfo("gamepad-footer-slot-bg"))
      assert.is_table(_G.C_Texture.GetAtlasInfo("gamepad-footer-slot-frameneutral"))
      assert.is_nil(_G.C_Texture.GetAtlasInfo("nope"))
      wow.knownAtlases["nope"] = true
      wow.knownAtlases["gamepad-footer-slot-bg"] = nil
      assert.is_table(_G.C_Texture.GetAtlasInfo("nope"))
      assert.is_nil(_G.C_Texture.GetAtlasInfo("gamepad-footer-slot-bg"))
      wow.Reset()
      assert.is_table(_G.C_Texture.GetAtlasInfo("gamepad-footer-slot-bg"))
      assert.is_nil(_G.C_Texture.GetAtlasInfo("nope"))
    end)

    it("installs the button-text globals on Reset and clears them from INSTALLED", function()
      assert.equal("Buy Now", _G.AUCTION_HOUSE_DIALOG_BUY_NOW)
      assert.equal("Cancel", _G.CANCEL)
      assert.equal("Okay", _G.OKAY)
    end)

    it("MakeBuyDialog gives each button its XML text", function()
      local dialog = wow.MakeBuyDialog(_G.UIParent)
      assert.equal("Buy Now", dialog.BuyNowButton:GetText())
      assert.equal("Cancel", dialog.CancelButton:GetText())
      assert.equal("Okay", dialog.OkayButton:GetText())
    end)

    it("MakeBuyDialog has the template's frame level 1000", function()
      assert.equal(1000, wow.MakeBuyDialog(_G.UIParent):GetFrameLevel())
    end)

    it("matches the export: button texts, footer atlases, GetAtlasInfo", function()
      if not wow.HasBlizzardUI() then pending(wow.BLIZZARD_UI_MISSING) end
      local function Read(file)
        local f = assert(io.open(wow.BlizzardUIPath() .. "/" .. file, "r"))
        local text = f:read("*a")
        f:close()
        return text
      end
      local function has(text, needle)
        assert.is_truthy(text:find(needle, 1, true), "missing in export: " .. needle)
      end
      local xml = Read("Blizzard_AuctionHouseUI/Shared/Blizzard_AuctionHouseBuyDialog.xml")
      has(xml, 'text="AUCTION_HOUSE_DIALOG_BUY_NOW"')
      has(xml, 'text="CANCEL"')
      has(xml, 'text="OKAY"')
      has(xml, '<Frame name="AuctionHouseBuyDialogTemplate" mixin="AuctionHouseBuyDialogMixin" frameLevel="1000"')
      local legend = Read("Blizzard_GamepadSharedUtility/InputPrompts/InputLegendPromptGroup.lua")
      has(legend, '"gamepad-footer-slot-bg"')
      has(legend, '"gamepad-footer-slot-frameneutral"')
      has(Read("Blizzard_APIDocumentationGenerated/TextureUtilsDocumentation.lua"), 'Name = "GetAtlasInfo"')
    end)
  end)

  describe("fidelity against Blizzard's export", function()
    local function Read(file)
      local f = assert(io.open(wow.BlizzardUIPath() .. "/Blizzard_AuctionHouseUI/Shared/" .. file, "r"))
      local text = f:read("*a")
      f:close()
      return text
    end

    it("the export has the dialog's structure the fake mirrors", function()
      if not wow.HasBlizzardUI() then pending(wow.BLIZZARD_UI_MISSING) end
      local lua, xml = Read("Blizzard_AuctionHouseBuyDialog.lua"), Read("Blizzard_AuctionHouseBuyDialog.xml")
      local frameXml, frameLua = Read("Blizzard_AuctionHouseFrame.xml"), Read("Blizzard_AuctionHouseFrame.lua")
      local function has(text, needle)
        assert.is_truthy(text:find(needle, 1, true), "missing in export: " .. needle)
      end
      has(lua, "function AuctionHouseBuyDialogMixin:SetState(buyState)")
      has(lua, "function AuctionHouseBuyDialogMixin:Cancel()")
      has(lua, "self.BuyNowButton:SetShown(buyNowShown)")
      has(lua, "self.CancelButton:SetEnabled(buyNowEnabled)")
      has(lua, "self.OkayButton:SetShown(okayShown)")
      has(xml, 'parentKey="BuyNowButton"')
      has(xml, 'parentKey="CancelButton"')
      has(xml, 'parentKey="OkayButton"')
      has(xml, '<OnShow method="OnShow"/>')
      has(xml, '<OnHide method="OnHide"/>')
      has(frameXml, 'parentKey="BuyDialog"')
      has(frameLua, '"BuyDialog",')
    end)
  end)
end)
