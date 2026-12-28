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

describe("wow_stubs spell rank support (spec 014)", function()
  before_each(function() wow.Reset() end)

  it("GetSpellSubtext is empty until set and never nil", function()
    wow.spells[1] = { name = "Heal" }
    assert.equal("", C_Spell.GetSpellSubtext(1))
    assert.equal("", C_Spell.GetSpellSubtext(999))
    wow.spells[1].subtext = "Rank 2"
    assert.equal("Rank 2", C_Spell.GetSpellSubtext(1))
  end)

  it("RequestLoadSpellData records IDs and Reset clears them", function()
    C_Spell.RequestLoadSpellData(5)
    C_Spell.RequestLoadSpellData(6)
    assert.same({ 5, 6 }, wow.spellLoadRequests)
    wow.Reset()
    assert.same({}, wow.spellLoadRequests)
  end)

  it("the spellbook gives subName from the item, empty by default", function()
    wow.spellbook.lines = { { items = {
      { spellID = 1, name = "Heal", subName = "Rank 1" }, { spellID = 2, name = "Smite" },
    } } }
    assert.equal("Rank 1", C_SpellBook.GetSpellBookItemInfo(1, 0).subName)
    assert.equal("", C_SpellBook.GetSpellBookItemInfo(2, 0).subName)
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
    local frame = _G.CreateFrame("Frame", "SofaboundStubTestFrame")
    frame:CreateFontString("SofaboundStubTestText")
    assert.equal(frame, _G.SofaboundStubTestFrame)
    assert.is_table(_G.SofaboundStubTestText)
    wow.Reset()
    assert.is_nil(_G.SofaboundStubTestFrame)
    assert.is_nil(_G.SofaboundStubTestText)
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

  it("font strings record justify V, word wrap, and the colour globals are colour objects (spec 014)", function()
    local fs = _G.CreateFrame("Frame", nil, _G.UIParent):CreateFontString()
    assert.is_true(fs:CanWordWrap())
    fs:SetWordWrap(false)
    assert.is_false(fs:CanWordWrap())
    fs:SetJustifyV("MIDDLE")
    assert.equal("MIDDLE", fs:GetJustifyV())
    assert.same({ 1, 0.82, 0 }, { _G.NORMAL_FONT_COLOR:GetRGB() })
    assert.same({ 0.5, 0.5, 0.5 }, { _G.DISABLED_FONT_COLOR:GetRGB() })
  end)

  it("creates font strings that round-trip text and record their template", function()
    local frame = _G.CreateFrame("Frame", nil, _G.UIParent)
    local fs = frame:CreateFontString(nil, "OVERLAY", "GameFontNormalHuge")
    assert.equal("GameFontNormalHuge", fs.template)
    assert.equal("OVERLAY", fs.layer)
    assert.equal(frame, fs:GetParent())
    assert.equal(fs, frame.fontStrings[1])
    fs:SetText("Welcome to Sofabound!")
    assert.equal("Welcome to Sofabound!", fs:GetText())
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

  it("a looping group plays until Stop, and an unknown loop type raises", function()
    assert.equal("NONE", group:GetLooping())
    group:SetLooping("REPEAT")
    assert.equal("REPEAT", group:GetLooping())
    local finished = 0
    group:SetScript("OnFinished", function() finished = finished + 1 end)
    group:Play()
    wow.AdvanceTime(100)
    wow.FinishAnimations()
    assert.is_true(group:IsPlaying())
    frame:Hide() -- doesn't stop it here, so tests can tell whether the addon does
    assert.is_true(group:IsPlaying())
    group:Stop()
    assert.is_false(group:IsPlaying())
    assert.equal(0, finished)
    assert.has_error(function() group:SetLooping("FOREVER") end)
  end)

  it("records a Translation's offset and smoothing, and only a Translation has an offset", function()
    local move = group:CreateAnimation("Translation")
    assert.same({ 0, 0 }, { move:GetOffset() })
    move:SetOffset(4, -1)
    move:SetSmoothing("IN_OUT")
    assert.same({ 4, -1 }, { move:GetOffset() })
    assert.equal("IN_OUT", move:GetSmoothing())
    assert.has_error(function() fade:SetOffset(4, 0) end)
    assert.has_error(function() move:SetOffset(4) end)
  end)

  it("records a texture's scale, 1 by default and always above 0", function()
    local texture = frame:CreateTexture()
    assert.equal(1, texture:GetScale())
    texture:SetScale(0.5)
    assert.equal(0.5, texture:GetScale())
    assert.has_error(function() texture:SetScale(0) end)
  end)

  it("the new animation and texture methods match the export's docs", function()
    if not wow.HasBlizzardUI() then pending(wow.BLIZZARD_UI_MISSING) end
    local function Has(path, needle)
      local file = assert(io.open(wow.BlizzardUIPath() .. "/" .. path, "r"))
      local text = file:read("*a"):gsub("\r\n", "\n")
      file:close()
      assert.is_truthy(text:find(needle, 1, true), path .. " doesn't have: " .. needle)
    end
    local docs = "Blizzard_APIDocumentationGenerated/"
    Has(docs .. "SimpleAnimTranslationAPIDocumentation.lua", 'Name = "SetOffset",')
    Has(docs .. "SimpleAnimAPIDocumentation.lua", 'Name = "SetSmoothing",')
    Has(docs .. "SimpleAnimGroupAPIDocumentation.lua", 'Name = "SetLooping",')
    Has(docs .. "SimpleRegionAPIDocumentation.lua", 'Name = "SetScale",')
    Has("Blizzard_HelpPlate/Blizzard_HelpPlate.lua", 'translationAnimation:SetSmoothing("IN");')
    Has("Blizzard_PlayerChoice/Blizzard_PlayerChoiceCypherOptionTemplate.lua", 'newGroup:SetLooping("REPEAT");')
    Has("Blizzard_POIButton/POIButton.lua", "texture:SetScale(scale);")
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
    for line in io.lines("Sofabound/Sofabound.toc") do
      local v = line:match("^## Version:%s*(.-)%s*$")
      if v then return v end
    end
  end

  it("TocMetadata reads the TOC Version line", function()
    assert.is_string(wow.TocMetadata("Version"))
    assert.equal(TocVersion(), wow.TocMetadata("Version"))
    assert.is_nil(wow.TocMetadata("NoSuchField"))
  end)

  it("GetAddOnMetadata returns the TOC value for Sofabound only", function()
    assert.equal(TocVersion(), _G.C_AddOns.GetAddOnMetadata("Sofabound", "Version"))
    assert.is_nil(_G.C_AddOns.GetAddOnMetadata("Other", "Version"))
    assert.is_nil(_G.C_AddOns.GetAddOnMetadata("Sofabound", "NoSuchField"))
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
    local frame = _G.CreateFrame("Frame", "SofaboundStubNamed")
    assert.equal("SofaboundStubNamed", frame:GetName())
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

  describe("EditBox", function()
    it("needs a font before it can hold text, then keeps text and max letters", function()
      local box = _G.CreateFrame("EditBox")
      assert.has_error(function() box:SetText("x") end)
      box:SetFontObject("GameFontHighlight")
      box:SetText("Food")
      box:SetMaxLetters(8)
      assert.equal("Food", box:GetText())
      assert.equal(8, box:GetMaxLetters())
    end)

    it("takes focus on show unless SetAutoFocus(false), and fires the focus scripts", function()
      local parent = _G.CreateFrame("Frame")
      local auto = _G.CreateFrame("EditBox", nil, parent)
      auto:Hide()
      auto:Show()
      assert.is_true(auto:HasFocus())
      local box = _G.CreateFrame("EditBox", nil, parent)
      box:SetAutoFocus(false)
      local log = {}
      box:SetScript("OnEditFocusGained", function() log[#log + 1] = "gained" end)
      box:SetScript("OnEditFocusLost", function() log[#log + 1] = "lost" end)
      box:Hide()
      box:Show()
      assert.is_false(box:HasFocus())
      box:SetFocus()
      assert.is_true(box:HasFocus())
      box:ClearFocus()
      assert.is_false(box:HasFocus())
      box:SetFocus()
      box:Hide()
      assert.is_false(box:HasFocus())
      assert.same({ "gained", "lost", "gained", "lost" }, log)
    end)

    it("reports no focus while a parent is hidden", function()
      local parent = _G.CreateFrame("Frame")
      local box = _G.CreateFrame("EditBox", nil, parent)
      box:SetAutoFocus(false)
      box:SetFocus()
      parent:Hide()
      assert.is_false(box:HasFocus())
    end)
  end)

  it("errors on an unknown template like the client", function()
    assert.has_error(function() _G.CreateFrame("Frame", nil, nil, "NoSuchTemplate") end)
  end)

  -- Inside a test body: marks the test pending (skipped, and listed as such) when Blizzard's
  -- UI export isn't on this machine.
  local function RequireBlizzardUI()
    if not wow.HasBlizzardUI() then pending(wow.BLIZZARD_UI_MISSING) end
  end

  -- Runs fn with SOFABOUND_BLIZZARD_UI reporting `value`, then restores os.getenv.
  local function WithExportPath(value, fn)
    local realGetenv = os.getenv
    os.getenv = function(key)
      if key == "SOFABOUND_BLIZZARD_UI" then return value end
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
    WithExportPath("/nonexistent/sofabound/export", function()
      assert.is_false(wow.HasBlizzardUI())
      assert.is_false(wow.InstallGamepadUI())
    end)
    assert.is_table(_G.GamepadMode)
    assert.is_function(_G.SmartNavigation_MarkFrameIgnored)
    assert.is_nil(_G.GamepadTabIndicatorsMixin)
    assert.has_error(function()
      _G.CreateFrame("Frame", "SofaboundStubInd", _G.UIParent, "GamepadTabIndicatorsTemplate")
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
    local a, b = Bound("a", "SofaboundStubBumperA"), Bound("b", "SofaboundStubBumperB")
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
      return _G.CreateFrame("Frame", name or "SofaboundStubInd", parent, "GamepadTabIndicatorsTemplate")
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
      assert.equal("SofaboundStubIndLeftTabButton", frame.LeftTabButton:GetName())
      assert.equal(_G.SofaboundStubIndRightTabButton, frame.RightTabButton)
      assert.equal(_G.GamepadTabIndicatorButtonMixin.OnClick, frame.LeftTabButton.OnClick)
      assert.equal(-1, frame.LeftTabButton.offset)
      assert.equal(1, frame.RightTabButton.offset)
      assert.equal(1, wow.bindingGroupsCreated)
    end)

    itWithExport("OnLoad binds the bumpers to the buttons by name", function()
      local frame = MakeIndicators(_G.UIParent)
      local bindings = wow.activeBindingGroups[1].buttonBindings
      assert.equal("SofaboundStubIndLeftTabButton", bindings[_G.GAMEPAD_SHOULDER_LEFT])
      assert.equal("SofaboundStubIndRightTabButton", bindings[_G.GAMEPAD_SHOULDER_RIGHT])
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
        "SofaboundStubInd", "SofaboundStubIndLeftTabButton" }) do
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

  -- FrameControlsManager.lua:563-589 (spec 038 F1).
  it("the manager's pop-up calls take the focus, run the glow and give the focus back", function()
    wow.InstallGamepadUI()
    local manager = _G.GamepadMode.FrameControlsManager
    local first, window = _G.CreateFrame("Frame"), _G.CreateFrame("Frame", nil, nil, "ButtonFrameTemplate")
    manager:HandlePopupShown(window)
    assert.is_nil(manager.focusedFrame) -- Gamepad UI off
    wow.SetInputStyle("Gamepad")
    wow.navigationBinds = true
    wow.SetGamepadFocus(first, true)
    local events = 0
    _G.EventRegistry:RegisterCallback("Gamepad.RefreshFrameFocus", function() events = events + 1 end, {})
    manager:HandlePopupShown(window)
    assert.same({ window, true, true }, { manager.focusedFrame, manager.isUIFocused, window.FrameGlow:IsShown() })
    assert.is_true(events >= 1)
    assert.equal("CLICK BlizzardNavigation:LeftButton", _G.GetBindingAction("PAD1", true))
    manager:HandlePopupShown(window) -- already in the list
    assert.equal(2, #manager.shownFrames)
    manager:HandlePopupHide(window)
    assert.same({ first, false }, { manager.focusedFrame, window.FrameGlow:IsShown() })
    manager:HandlePopupHide(first)
    assert.is_false(manager.isUIFocused)
    assert.equal("", _G.GetBindingAction("PAD1", true))
    assert.same({}, wow.blocked)
  end)

  -- FrameControlsManager.lua:384-552, 934-1007 and StaticPopupGamepad.lua (spec 038 F2).
  describe("the manager's FrameShown and FrameHidden", function()
    local manager, a, b, popup

    before_each(function()
      wow.InstallGamepadUI()
      manager = _G.GamepadMode.FrameControlsManager
      a, b, popup = _G.CreateFrame("Frame"), _G.CreateFrame("Frame"), _G.CreateFrame("Frame")
      wow.SetInputStyle("Gamepad")
    end)

    it("add a frame once, with or without focus, and pass the focus on", function()
      assert.is_true(manager:FrameShown(a, false, true))
      assert.is_true(manager:FrameShown(b, false, false))
      assert.is_false(manager:FrameShown(b, false, true)) -- listed already: no focus either
      assert.same({ a, true, 2 }, { manager.focusedFrame, manager.isUIFocused, #manager.shownFrames })
      assert.is_true(manager:FrameHidden(a))
      assert.equal(b, manager.focusedFrame)
      assert.is_true(manager:FrameHidden(b))
      assert.is_false(manager:FrameHidden(b))
      assert.is_nil(manager.focusedFrame)
      assert.is_false(manager.isUIFocused)
      manager:FrameShown(a, false, false) -- the UI focus turns on, but the frame isn't told
      assert.same({ a, true }, { manager.focusedFrame, manager.isUIFocused })
    end)

    it("keep the UI focus on when the frames left are hidden", function()
      manager:FrameShown(a)
      manager:FrameShown(b)
      a:Hide()
      manager:FrameHidden(b)
      assert.same({ true, 1 }, { manager.isUIFocused, #manager.shownFrames })
      assert.is_nil(manager.focusedFrame)
    end)

    it("do nothing with Gamepad UI off, and are refused in combat and under the restriction", function()
      wow.InstallRestrictedActions()
      wow.SetInputStyle("Mkb")
      manager:FrameShown(a)
      assert.same({}, manager.shownFrames)
      wow.SetInputStyle("Gamepad")
      for i, set in ipairs({ function(v) wow.inCombat = v end, function(v) wow.SetAddOnRestriction(0, v) end }) do
        set(true)
        manager:FrameShown(a)
        manager:FrameHidden(a)
        assert.equal(2 * i, #wow.blocked)
        assert.same({}, manager.shownFrames)
        wow.SecureManagerCall("FrameShown", a) -- Blizzard's own call isn't
        wow.SecureManagerCall("FrameHidden", a)
        assert.equal(2 * i, #wow.blocked)
        set(false)
      end
    end)

    it("move the LT, RT and View hints on listed frames only", function()
      local shown = {}
      for name, frame in pairs({ a = a, b = b, popup = popup }) do
        for _, hint in ipairs({ "Left", "Right", "Focus" }) do
          frame["Show" .. hint .. "JumpHint"] = function() shown[name .. hint] = true end
          frame["Hide" .. hint .. "JumpHint"] = function() shown[name .. hint] = nil end
        end
      end
      manager:FrameShown(a)
      manager:FrameShown(popup)
      manager:FrameShown(b, false, false)
      assert.same({ aLeft = true, bRight = true }, shown)
      wow.SetGamepadFocus(popup, false)
      assert.same({ popupFocus = true }, shown)
      wow.SetGamepadFocus(popup, true)
      manager:FrameHidden(a) -- off the list with its hint on
      manager:FrameHidden(popup)
      assert.same({ aLeft = true }, shown)
    end)

    it("raise when a visible pop-up is off the list, and a hideOnEscape one closes when it loses the focus", function()
      manager:FrameShown(a)
      wow.OpenStaticPopup(popup)
      assert.same({ popup, true }, { manager.focusedFrame, manager.isPopupFrame[popup] })
      wow.SetGamepadFocus(popup, false)
      assert.has_error(function() manager:FrameHidden(popup) end, "Frame is not tracked by FrameControlsManager")
      wow.CloseStaticPopup(popup)
      popup.hideOnEscape = true
      wow.OpenStaticPopup(popup)
      wow.SetGamepadFocus(a, true)
      assert.is_false(popup:IsShown())
      assert.same({ a }, manager.shownFrames)
      assert.same({}, _G.GamepadMode.PopupHandler.visiblePopups)
    end)
  end)

  it("the manager's pop-up calls and the ignore mark are refused in combat and under the restriction", function()
    wow.InstallGamepadUI()
    wow.SetInputStyle("Gamepad")
    wow.InstallRestrictedActions()
    local manager, window = _G.GamepadMode.FrameControlsManager, _G.CreateFrame("Frame")
    for i, set in ipairs({ function(v) wow.inCombat = v end, function(v) wow.SetAddOnRestriction(0, v) end }) do
      set(true)
      manager:HandlePopupShown(window)
      manager:HandlePopupHide(window)
      _G.SmartNavigation_MarkFrameIgnored(window)
      set(false)
      assert.equal(3 * i, #wow.blocked)
      assert.same({}, manager.shownFrames)
    end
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
      _G.SetOverrideBindingClick(owner, true, "PADRSHOULDER", "SofaboundStubR", "LeftButton")
      _G.SetOverrideBindingClick(other, false, "PADLSHOULDER", "SofaboundStubL")
      assert.same({ button = "SofaboundStubR", mouse = "LeftButton", priority = true },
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
      _G.SetOverrideBindingClick(owner, true, "PADRSHOULDER", "SofaboundStubR")
      wow.inCombat = true
      _G.ClearOverrideBindings(owner)
      _G.SetOverrideBindingClick(owner, true, "PADLSHOULDER", "SofaboundStubL")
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
      Button("SofaboundStubLow")
      Button("SofaboundStubHigh")
      _G.SetOverrideBindingClick(_G.CreateFrame("Frame"), false, "PADRSHOULDER", "SofaboundStubLow")
      _G.SetOverrideBindingClick(_G.CreateFrame("Frame"), true, "PADRSHOULDER", "SofaboundStubHigh", "LeftButton")
      assert.is_true(wow.PressBumper("RIGHT"))
      assert.is_false(wow.PressBumper("LEFT"))
      assert.same({ { "SofaboundStubHigh", "LeftButton", true }, { "SofaboundStubHigh", "LeftButton", false } },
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
      local button = SecureButton("SofaboundStubSecure")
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
        _G.CreateFrame("Button", "SofaboundStubBad", nil, "SecureActionButtonTemplate, NoSuchTemplate")
      end)
      assert.equal(before, #wow.frames)
      assert.is_nil(_G.SofaboundStubBad)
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
      local button = SecureButton("SofaboundStubSecureR")
      button:RegisterForClicks("AnyDown", "AnyUp")
      button:SetAttribute("type", "click")
      button:SetAttribute("useOnKeyDown", true)
      button:SetAttribute("clickbutton", target)
      _G.SetOverrideBindingClick(_G.CreateFrame("Frame"), true, "PADRSHOULDER", "SofaboundStubSecureR", "LeftButton")
      assert.is_false(wow.inSecureClick)
      wow.PressBumper("RIGHT")
      assert.same({ { "LeftButton", false, true } }, log)
      assert.is_false(wow.inSecureClick)
      assert.equal(1, #wow.secureClicks)
      assert.same({ button = button, target = target, mouse = "LeftButton", inCombat = false }, wow.secureClicks[1])
    end)

    it("registers no clicks by default: useOnKeyDown true needs RegisterForClicks for the down", function()
      local log = {}
      local button = SecureButton("SofaboundStubSecureNoReg")
      assert.is_nil(button.registeredClicks)
      button:SetAttribute("type", "click")
      button:SetAttribute("useOnKeyDown", true)
      button:SetAttribute("clickbutton", Target(log))
      _G.SetOverrideBindingClick(_G.CreateFrame("Frame"), true, "PAD1", "SofaboundStubSecureNoReg", "LeftButton")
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
      local button = SecureButton("SofaboundStubSecureL")
      button:RegisterForClicks("AnyDown", "AnyUp")
      button:SetAttribute("type", "click")
      button:SetAttribute("useOnKeyDown", true)
      button:SetAttribute("clickbutton", target)
      button:SetScript("PreClick", function(_, _, down) order[#order + 1] = "pre " .. tostring(down) end)
      button:SetScript("PostClick", function(_, _, down) order[#order + 1] = "post " .. tostring(down) end)
      _G.SetOverrideBindingClick(_G.CreateFrame("Frame"), true, "PADLSHOULDER", "SofaboundStubSecureL", "LeftButton")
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
      local button = _G.CreateFrame("Button", "SofaboundStubNav", nil, "SmartNavigationIgnoredTemplate")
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

    it("InstallInputIcons gives the flat names for the NoShadow variant, like Blizzard's icon sets", function()
      wow.InstallInputIcons()
      local lookup = _G.InputIconTextureSetUtility.GetActiveInputIconButtonTextures
      assert.same({ Standard = 1, NoShadow = 2 }, _G.InputDeviceIconVariant)
      assert.equal("<right-stick-vertical>", _G.GAMEPAD_STICK_RIGHT_VERTICAL)
      local key = _G.GAMEPAD_STICK_RIGHT_VERTICAL
      assert.equal("test-" .. key .. "-flat-normal", lookup(key, _G.InputDeviceIconVariant.NoShadow)[1])
      assert.equal("test-" .. key .. "-flat-disabled", lookup(key, 2)[5])
      assert.equal("test-" .. key .. "-normal", lookup(key, _G.InputDeviceIconVariant.Standard)[1])
      assert.equal("test-" .. key .. "-normal", lookup(key)[1]) -- nil means Standard
      wow.Reset()
      assert.is_nil(_G.InputDeviceIconVariant)
      assert.is_nil(_G.GAMEPAD_STICK_RIGHT_VERTICAL)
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

    it("settings report their default, not the saved value", function()
      local cat = S.RegisterVerticalLayoutCategory("C")
      local tbl = { s = "saved" }
      local setting = S.RegisterAddOnSetting(cat, "VS", "s", tbl, S.VarType.String, "Str", "first")
      assert.equal("saved", setting:GetValue())
      assert.equal("first", setting:GetDefaultValue())
    end)

    local function Proxy(cat, get, set)
      return S.RegisterProxySetting(cat, "VP", "boolean", "Proxy", false, get, set)
    end

    it("RegisterProxySetting: registering calls neither function, and bad or repeated arguments raise", function()
      local cat = S.RegisterVerticalLayoutCategory("C")
      local calls = 0
      local function F() calls = calls + 1 return true end
      local setting = Proxy(cat, F, F)
      assert.equal(0, calls)
      assert.equal(setting, S.GetSetting("VP"))
      assert.equal("VP", setting:GetVariable())
      assert.equal("boolean", setting:GetVariableType())
      assert.equal("Proxy", setting:GetName())
      assert.is_false(setting:GetDefaultValue())
      assert.equal(0, calls)
      assert.is_true(setting:GetValue())
      assert.equal(1, calls)
      local init = S.CreateCheckbox(cat, setting, "tip")
      assert.equal(setting, init:GetSetting())
      assert.has_error(function() Proxy(cat, F, F) end) -- already registered
      assert.has_error(function() S.RegisterProxySetting(nil, "V1", "boolean", "N", false, F, F) end)
      assert.has_error(function() S.RegisterProxySetting(cat, nil, "boolean", "N", false, F, F) end)
      assert.has_error(function() S.RegisterProxySetting(cat, "V1", nil, "N", false, F, F) end)
      assert.has_error(function() S.RegisterProxySetting(cat, "V1", "boolean", nil, false, F, F) end)
      assert.has_error(function() S.RegisterProxySetting(cat, "V1", "boolean", "N", "ring", F, F) end)
      assert.is_nil(S.GetSetting("V1"))
    end)

    it("a proxy's SetValue: reads, sets only a different value of the right type, then always calls back", function()
      local log, value = {}, false
      local setting = Proxy(S.RegisterVerticalLayoutCategory("C"), function()
        log[#log + 1] = "get"
        return value
      end, function(...)
        log[#log + 1] = "set " .. tostring((...)) .. " " .. select("#", ...)
        value = (...)
      end)
      for i = 1, 2 do
        setting:SetValueChangedCallback(function(from, new)
          log[#log + 1] = "callback " .. i .. " " .. tostring(from == setting) .. " " .. tostring(new)
        end)
      end
      setting:SetValue(true)
      assert.same({ "get", "set true 1", "callback 1 true true", "callback 2 true true" }, log)
      log = {}
      setting:SetValue(true)
      assert.same({ "get", "callback 1 true true", "callback 2 true true" }, log)
      log = {}
      assert.has_error(function() setting:SetValue("x") end)
      assert.same({ "get" }, log)
      assert.is_true(value)
      value = "x" -- the same value isn't type-checked
      setting:SetValue("x")
      assert.has_error(function() setting:SetValueChangedCallback("x") end)
    end)

    it("a proxy's SetValueToDefault sets the default the same way, and does nothing without one", function()
      local log, value = {}, true
      local function Set(new) log[#log + 1], value = "set " .. tostring(new), new end
      local cat = S.RegisterVerticalLayoutCategory("C")
      local setting = Proxy(cat, function() return value end, Set)
      setting:SetValueChangedCallback(function(_, new) log[#log + 1] = "callback " .. tostring(new) end)
      assert.is_true(setting:SetValueToDefault())
      assert.is_true(setting:SetValueToDefault())
      assert.same({ "set false", "callback false", "callback false" }, log)
      value, log = true, {}
      local none = S.RegisterProxySetting(cat, "VN", "boolean", "None", nil, function() return value end, Set)
      none:SetValueChangedCallback(function() log[#log + 1] = "callback" end)
      assert.is_false(none:SetValueToDefault())
      assert.is_true(value)
      assert.same({}, log)
    end)

    it("a proxy is locked while its setter runs, but not while its callbacks run", function()
      local value, sets, setting = false, {}, nil
      setting = Proxy(S.RegisterVerticalLayoutCategory("C"), function() return value end, function(new)
        sets[#sets + 1] = new
        value = new
        if #sets == 1 then setting:SetValue(false) end -- locked: ignored
      end)
      local calls = 0
      setting:SetValueChangedCallback(function()
        calls = calls + 1
        if calls == 1 then setting:SetValue(false) end
      end)
      setting:SetValue(true)
      assert.same({ true, false }, sets)
      assert.equal(2, calls)
      assert.is_false(value)
    end)

    it("errors in a proxy's functions and callbacks are reported, not raised, and don't leave it locked", function()
      local boom, calls = true, 0
      local function Boom(...)
        if boom then error("boom") end
        return ...
      end
      local setting = Proxy(S.RegisterVerticalLayoutCategory("C"), Boom, Boom)
      setting:SetValueChangedCallback(function() error("callback boom") end)
      setting:SetValueChangedCallback(function() calls = calls + 1 end)
      assert.is_nil(setting:GetValue())
      assert.equal(1, #wow.errors)
      setting:SetValue(true) -- the getter, the setter and the first callback
      assert.equal(4, #wow.errors)
      assert.equal(1, calls)
      boom = false
      setting:SetValue(true)
      assert.equal(2, calls)
      assert.equal(5, #wow.errors)
    end)

    it("a test can remove RegisterProxySetting, and the next install brings it back", function()
      S.RegisterProxySetting = nil
      assert.is_nil(_G.Settings.RegisterProxySetting)
      wow.Reset()
      wow.InstallSettings()
      assert.equal("function", type(_G.Settings.RegisterProxySetting))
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
      -- Proxy settings (spec 023).
      has(settings, "Settings.RegisterProxySetting(categoryTbl, variable, variableType, name, defaultValue, "
        .. "getValue, setValue)")
      has(setting, "SettingMixin:SetValue(value, immediate)")
      has(setting, "SettingMixin:SetValueToDefault()")
      has(controls, "SettingsListElementInitializer:GetSetting()")
      has(setting, "SettingMixin:GetDefaultValue()")
    end)

    it("proxy bodies: argument order, nothing called at once, set before callbacks, stale results", function()
      if not wow.HasBlizzardUI() then pending(wow.BLIZZARD_UI_MISSING) end
      local settings = Lines("Blizzard_Settings.lua"):gsub("\r", "")
      local setting = Lines("Blizzard_Setting.lua"):gsub("\r", "")
      local inbound = Lines("Blizzard_SettingsInbound.lua"):gsub("\r", "")
      local controls = Lines("Blizzard_SettingControls.lua"):gsub("\r", "")
      local function Body(text, signature)
        local from, to = text:find("function " .. signature .. "\n", 1, true)
        assert.is_number(from, "missing in export: " .. signature)
        return text:sub(to + 1, assert(text:find("\nend", to, true)))
      end
      local function Order(body, ...)
        local at = 1
        for _, needle in ipairs({ ... }) do
          local _, to = body:find(needle, at, true)
          assert.is_number(to, "missing or out of order: " .. needle)
          at = to + 1
        end
      end
      Order(Body(settings, "Settings.RegisterProxySetting(categoryTbl, variable, variableType, name, defaultValue, "
        .. "getValue, setValue)"),
        "CreateProxySetting(categoryTbl, name, variable, variableType, defaultValue, getValue, setValue)")
      Order(Body(inbound, "SettingsInbound.CreateProxySetting(categoryTbl, nameValue, variable, variableType, "
        .. "defaultValue, getValue, setValue)"),
        "SecureWrapFunctionArgs(nameValue, variable, variableType, defaultValue, getValue, setValue)",
        "AttributeDelegate:SetAttribute", "return AttributeDelegate:GetSecureAttributeResults()")
      Order(inbound, "name == SettingsInbound.CreateProxySettingAttribute", " = UnpackArgs(value)",
        "PrivateProxySettingMixin, settingName, variable, variableType, defaultValue, getValue, setValue)",
        "SettingsPanel:RegisterSetting(categoryTbl, setting)", "SetSecureAttributeResults(setting)")
      -- The stored result isn't cleared when it's read, so a failed call returns the previous one.
      local results = Body(inbound, "AttributeDelegate:GetSecureAttributeResults()")
      Order(results, "return unpack(self.secureAttributeResults)")
      assert.is_nil(results:find("=", 1, true))
      -- Init keeps the functions without calling them.
      local from = assert(setting:find("function ProxySettingMixin:Init(", 1, true))
      local init = setting:sub(from, assert(setting:find("\nend", from, true)))
      Order(init, "self.getValue = getValue;", "self.setValue = setValue;",
        "securecallfunction(SecureGetValueDerived, self)", "securecallfunction(SecureSetValueDerived, self, value)")
      assert.is_nil(init:find("getValue(", 1, true))
      assert.is_nil(init:find("setValue(", 1, true))
      Order(Body(setting, "SettingMixin:SetValue(value, immediate)"), "self:IsLocked()", "return",
        "self:ApplyValue(value)")
      Order(Body(setting, "SettingMixin:ApplyValue(value)"), "self:GetValueDerived()", "currentValue ~= value",
        "ErrorIfInvalidVariableType", "SetLocked(true)", "self:SetValueDerived(value)", "SetLocked(false)",
        "\n\tend\n", "self:TriggerValueChanged(value)")
      Order(Body(setting, "SettingMixin:SetValueToDefault()"), "defaultValue == nil", "return false",
        "self:ApplyValue(defaultValue)", "return true")
      Order(Body(settings, "Settings.CreateCheckboxInitializer(setting, options, tooltip)"),
        'assert(setting:GetVariableType() == "boolean")')
      Order(Body(settings, "Settings.CreateCheckboxWithOptions(category, setting, options, tooltip)"),
        "CreateCheckboxInitializer", "AddInitializerToLayout", "return initializer")
      Order(Body(controls, "SettingsCheckboxControlMixin:OnCheckboxValueChanged(value)"),
        "self:GetSetting():SetValue(value)")
      Order(Body(controls, "SettingsListElementInitializer:GetSetting()"), "return self.data.setting")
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
      Button("SofaboundKeyLow")
      Button("SofaboundKeyHigh")
      assert.is_false(wow.PressKey("PAD1"))
      _G.SetOverrideBindingClick(_G.CreateFrame("Frame"), false, "PAD1", "SofaboundKeyLow")
      _G.SetOverrideBindingClick(_G.CreateFrame("Frame"), true, "PAD1", "SofaboundKeyHigh")
      assert.is_true(wow.PressKey("PAD1"))
      assert.same({
        { "SofaboundKeyHigh", "pre", true }, { "SofaboundKeyHigh", "click", true },
        { "SofaboundKeyHigh", "post", true }, { "SofaboundKeyHigh", "pre", false },
        { "SofaboundKeyHigh", "click", false }, { "SofaboundKeyHigh", "post", false },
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
      Button("SofaboundKeyPlain")
      _G.SetOverrideBindingClick(_G.CreateFrame("Frame"), false, "PAD1", "SofaboundKeyPlain")
      assert.is_true(wow.PressKey("PAD1"))
      assert.same({ false }, log)
      log = {}
      Button("SofaboundKeyDown", "LeftButtonDown")
      _G.SetOverrideBindingClick(_G.CreateFrame("Frame"), true, "PAD1", "SofaboundKeyDown")
      wow.PressKey("PAD1")
      assert.same({ true }, log)
      log = {}
      Button("SofaboundKeyAny", "AnyDown", "AnyUp")
      _G.SetOverrideBindingClick(_G.CreateFrame("Frame"), true, "PAD2", "SofaboundKeyAny")
      wow.PressKey("PAD2")
      assert.same({ true, false }, log)
    end)

    it("is false when the bound button is missing", function()
      _G.SetOverrideBindingClick(_G.CreateFrame("Frame"), false, "PAD2", "SofaboundNoSuchButton")
      assert.is_false(wow.PressKey("PAD2"))
    end)

    it("KeyDown delivers only the registered down click; ReleaseKey then the up (spec 020 T7)", function()
      local log = {}
      local button = _G.CreateFrame("Button", "SofaboundKeyHeld")
      button:RegisterForClicks("AnyDown", "AnyUp")
      button:SetScript("OnClick", function(_, _, down) log[#log + 1] = down end)
      assert.is_false(wow.KeyDown("PADDLEFT"))
      _G.SetOverrideBindingClick(_G.CreateFrame("Frame"), true, "PADDLEFT", "SofaboundKeyHeld")
      assert.is_true(wow.KeyDown("PADDLEFT"))
      assert.same({ true }, log)
      assert.is_true(wow.ReleaseKey("PADDLEFT"))
      assert.same({ true, false }, log)
      local plain = _G.CreateFrame("Button", "SofaboundKeyPlainHeld")
      plain:SetScript("OnClick", function(_, _, down) log[#log + 1] = down end)
      _G.SetOverrideBindingClick(_G.CreateFrame("Frame"), true, "PADDRIGHT", "SofaboundKeyPlainHeld")
      log = {}
      assert.is_true(wow.KeyDown("PADDRIGHT")) -- up-only button: no click on the press
      assert.same({}, log)
    end)

    it("same priority: the most recently set binding wins; a lower priority never does", function()
      local first, second = _G.CreateFrame("Frame"), _G.CreateFrame("Frame")
      _G.SetOverrideBindingClick(first, true, "PAD1", "SofaboundFirst", "LeftButton")
      _G.SetOverrideBindingClick(second, true, "PAD1", "SofaboundSecond", "LeftButton")
      assert.equal("CLICK SofaboundSecond:LeftButton", _G.GetBindingAction("PAD1", true))
      _G.SetOverrideBindingClick(first, true, "PAD1", "SofaboundFirst", "LeftButton")
      assert.equal("CLICK SofaboundFirst:LeftButton", _G.GetBindingAction("PAD1", true))
      _G.SetOverrideBindingClick(second, false, "PAD1", "SofaboundLow", "LeftButton")
      assert.equal("CLICK SofaboundFirst:LeftButton", _G.GetBindingAction("PAD1", true))
      _G.ClearOverrideBindings(first)
      assert.equal("CLICK SofaboundLow:LeftButton", _G.GetBindingAction("PAD1", true))
    end)
  end)

  describe("GetBindingAction", function()
    it("returns the winning override with checkOverride, else an empty string", function()
      assert.equal("", _G.GetBindingAction("PAD1", true))
      _G.SetOverrideBindingClick(_G.CreateFrame("Frame"), true, "PAD1", "SofaboundX")
      assert.equal("CLICK SofaboundX:LeftButton", _G.GetBindingAction("PAD1", true))
      _G.SetOverrideBindingClick(_G.CreateFrame("Frame"), true, "PAD2", "SofaboundY", "RightButton")
      assert.equal("CLICK SofaboundY:RightButton", _G.GetBindingAction("PAD2", true))
      assert.equal("", _G.GetBindingAction("PAD1"))
    end)

    it("is reset with the other stubs", function()
      _G.SetOverrideBindingClick(_G.CreateFrame("Frame"), true, "PAD1", "SofaboundX")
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
      local secure = _G.CreateFrame("Button", "SofaboundSecureProbe", nil, "SecureActionButtonTemplate")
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
      assert.equal(0, fs:GetStringHeight())
      fs:SetText("")
      assert.equal(0, fs:GetStringWidth())
      fs:SetText("Cancel")
      assert.equal(36, fs:GetStringWidth())
      assert.equal(12, fs:GetStringHeight())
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

-- luacheck: push max_line_length 150 (snippet text is kept on one line)
describe("wow_stubs secure handlers (spec 008)", function()
  before_each(function() wow.Reset() end)

  local function Header(template)
    return _G.CreateFrame("Frame", nil, _G.UIParent, template or "SecureHandlerStateTemplate")
  end
  local function SecureButton(name, header)
    local button = _G.CreateFrame("Button", name, _G.UIParent, "SecureActionButtonTemplate")
    button:RegisterForClicks("AnyUp")
    button:SetAttribute("useOnKeyDown", false)
    if header then _G.SecureHandlerWrapScript(button, "OnClick", header, "return false") end
    return button
  end

  describe("templates", function()
    it("secure templates make a protected frame; header templates size it 2x2", function()
      local plain = _G.CreateFrame("Frame", nil, nil, "SecureFrameTemplate")
      assert.is_true(plain.protected)
      assert.same({ true, true }, { plain:IsProtected() })
      local header = Header("SecureHandlerBaseTemplate")
      assert.is_true(header.protected)
      assert.same({ 2, 2 }, { header:GetSize() })
      assert.same({ false, false }, { _G.CreateFrame("Frame"):IsProtected() })
    end)

    it("accepts the click template on a Button only, and the cooldown template on a Cooldown only", function()
      assert.is_not_nil(_G.CreateFrame("Button", nil, nil, "SecureHandlerClickTemplate"))
      assert.has_error(function() _G.CreateFrame("Frame", nil, nil, "SecureHandlerClickTemplate") end)
      assert.is_not_nil(_G.CreateFrame("Cooldown", nil, nil, "CooldownFrameTemplate"))
      assert.has_error(function() _G.CreateFrame("Frame", nil, nil, "CooldownFrameTemplate") end)
    end)

    it("a Cooldown records SetCooldown and Clear", function()
      local cd = _G.CreateFrame("Cooldown", nil, nil, "CooldownFrameTemplate")
      cd:SetCooldown(10, 30)
      assert.same({ start = 10, duration = 30 }, cd.cooldown)
      cd:Clear()
      assert.is_nil(cd.cooldown)
      assert.same({ { "set", 10, 30 }, { "clear" } }, cd.cooldownCalls)
    end)

    it("the click template runs the _onclick snippet with (self, button, down)", function()
      local b = _G.CreateFrame("Button", nil, nil, "SecureHandlerClickTemplate")
      b:SetAttribute("_onclick", "self:SetAttribute('got', button .. tostring(down))")
      b:Click("RightButton", true)
      assert.equal("RightButtontrue", b:GetAttribute("got"))
    end)
  end)

  describe("handles and snippets", function()
    it("run with self and owner as handles and a persistent per-header environment", function()
      local header = Header()
      _G.SecureHandlerExecute(header, "count = (count or 0) + 1; self:SetAttribute('n', count)")
      _G.SecureHandlerExecute(header, "count = count + 1; self:SetAttribute('n', count); self:SetAttribute('same', self == owner)")
      assert.equal(2, header:GetAttribute("n"))
      assert.is_true(header:GetAttribute("same"))
      local other = Header()
      _G.SecureHandlerExecute(other, "self:SetAttribute('seen', count)")
      assert.is_nil(other:GetAttribute("seen"))
    end)

    it("have no _G or CreateFrame; the bare trig globals use degrees", function()
      local header = Header()
      _G.SecureHandlerExecute(header, [[
        self:SetAttribute('g', _G == nil)
        self:SetAttribute('t', CreateFrame == nil and C_GamePad == nil)
        self:SetAttribute('deg', floor(atan2(1, 0) + 0.5))
        self:SetAttribute('rad', math.floor(math.atan2(1, 0) * 100))
        self:SetAttribute('f', format('%d', 5) .. strlower('A') .. select('#', 1, 2))
      ]])
      assert.is_true(header:GetAttribute("g"))
      assert.is_true(header:GetAttribute("t"))
      assert.equal(90, header:GetAttribute("deg"))
      assert.equal(157, header:GetAttribute("rad"))
      assert.equal("5a2", header:GetAttribute("f"))
    end)

    it("SetAttribute follows the restricted rules", function()
      local header = Header()
      assert.has_error(function() _G.SecureHandlerExecute(header, "self:SetAttribute('_x', 1)") end, "Invalid attribute name")
      assert.has_error(function() _G.SecureHandlerExecute(header, "self:SetAttribute('x', math)") end, "Invalid attribute value")
      _G.SecureHandlerExecute(header, "self:SetAttribute('s', 'a'); self:SetAttribute('n', 2); self:SetAttribute('b', false)")
      assert.equal("a", header:GetAttribute("s"))
      assert.equal(2, header:GetAttribute("n"))
      assert.is_false(header:GetAttribute("b"))
    end)

    it("a handle value stores the frame; GetFrameRef reads frameref-<label> as a handle", function()
      local header, target = Header(), Header()
      _G.SecureHandlerSetFrameRef(header, "t", target)
      assert.equal(target, header:GetAttribute("frameref-t"))
      _G.SecureHandlerExecute(header, [[
        local t = self:GetFrameRef('t')
        t:Show()
        self:SetAttribute('stored', t)
        self:SetAttribute('name', tostring(self:GetFrameRef('missing')))
      ]])
      assert.equal(target, header:GetAttribute("stored"))
      assert.equal("nil", header:GetAttribute("name"))
    end)

    it("an unemulated handle method raises", function()
      local header = Header()
      assert.has_error(function() _G.SecureHandlerExecute(header, "self:SetPoint('CENTER')") end,
        "handle method not emulated: SetPoint")
    end)

    it("RunAttribute runs a snippet stored in an attribute, passing arguments", function()
      local header = Header()
      header:SetAttribute("_close", "self:SetAttribute('closed', ...)")
      _G.SecureHandlerExecute(header, "self:RunAttribute('_close', 7)")
      assert.equal(7, header:GetAttribute("closed"))
      assert.has_error(function() _G.SecureHandlerExecute(header, "self:RunAttribute('nope')") end, "Invalid snippet body")
    end)

    it("RunAttribute scrubs its extra arguments like the client: handles become nil, values pass", function()
      local header, target = Header(), Header()
      _G.SecureHandlerSetFrameRef(header, "t", target)
      header:SetAttribute("_args", [[
        local a, b, c, d, e = ...
        self:SetAttribute('kinds', strjoin('|', tostring(a), tostring(b), tostring(c), tostring(d), tostring(e)))
        self:SetAttribute('count', select('#', ...))
      ]])
      _G.SecureHandlerExecute(header,
        "self:RunAttribute('_args', self:GetFrameRef('t'), 'x', 3, true, self)")
      assert.equal("nil|x|3|true|nil", header:GetAttribute("kinds"))
      assert.equal(5, header:GetAttribute("count"))
    end)

    it("RunAttribute scrubs its return values; self stays a handle", function()
      local header, target = Header(), Header()
      _G.SecureHandlerSetFrameRef(header, "t", target)
      header:SetAttribute("_ret", "return self:GetFrameRef('t'), 9, self")
      _G.SecureHandlerExecute(header, [[
        local h, n, me = self:RunAttribute('_ret')
        self:SetAttribute('ret', strjoin('|', tostring(h), tostring(n), tostring(me)))
      ]])
      assert.equal("nil|9|nil", header:GetAttribute("ret"))
    end)

    it("wrapped OnClick snippets get a handle only as self (button/down are plain values)", function()
      local header = Header()
      local button = SecureButton("StubScrubWrap")
      _G.SecureHandlerWrapScript(button, "OnClick", header,
        "owner:SetAttribute('selfName', self:GetName()); owner:SetAttribute('btn', button); return false")
      button:Click("LeftButton")
      assert.equal("StubScrubWrap", header:GetAttribute("selfName"))
      assert.equal("LeftButton", header:GetAttribute("btn"))
    end)

    it("Scrub keeps strings, numbers and booleans and the argument count", function()
      local t = {}
      local out = { n = select("#", wow.Scrub(t, "s", 1, false, nil, print)), wow.Scrub(t, "s", 1, false, nil, print) }
      assert.equal(6, out.n)
      assert.same({ n = 6, nil, "s", 1, false }, out)
      assert.equal(0, select("#", wow.Scrub()))
    end)

    it("handle Show/Hide/SetAttribute work in combat with nothing blocked; insecure ones are blocked", function()
      local header, target = Header(), Header()
      target:Hide()
      _G.SecureHandlerSetFrameRef(header, "t", target)
      local button = SecureButton("StubSecureCombat")
      _G.SecureHandlerWrapScript(button, "OnClick", header,
        "owner:GetFrameRef('t'):Show(); owner:GetFrameRef('t'):SetAttribute('y', 2); return false")
      wow.inCombat = true
      target:SetAttribute("x", 1)
      target:Show()
      assert.is_false(target:IsShown())
      assert.is_nil(target:GetAttribute("x"))
      assert.equal(2, #wow.blocked)
      wow.blocked = {}
      -- Execute itself is blocked in combat; a wrapped click is how snippets run then.
      button:Click("LeftButton", false)
      assert.is_true(target:IsShown())
      assert.equal(2, target:GetAttribute("y"))
      assert.same({}, wow.blocked)
    end)

    it("insecure OnShow handlers fired by secure Show are still insecure", function()
      local header, target = Header(), Header()
      target:Hide()
      local child = _G.CreateFrame("Frame", nil, target)
      child:SetScript("OnShow", function() target:SetAttribute("fromchild", true) end)
      _G.SecureHandlerSetFrameRef(header, "t", target)
      local button = SecureButton("StubSecureInsecureChild")
      _G.SecureHandlerWrapScript(button, "OnClick", header, "owner:GetFrameRef('t'):Show(); return false")
      wow.inCombat = true
      button:Click("LeftButton", false)
      assert.is_true(target:IsShown())
      assert.is_nil(target:GetAttribute("fromchild"))
      assert.equal(1, #wow.blocked)
    end)

    it("SecureHandlerExecute and SetFrameRef are blocked in combat and not applied", function()
      local header, other = Header(), Header()
      wow.inCombat = true
      _G.SecureHandlerExecute(header, "self:SetAttribute('ran', true)")
      _G.SecureHandlerSetFrameRef(header, "o", other)
      assert.is_nil(header:GetAttribute("ran"))
      assert.is_nil(header:GetAttribute("frameref-o"))
      assert.equal("SecureHandlerExecute", wow.blocked[1].kind)
      assert.equal("SecureHandlerSetFrameRef", wow.blocked[2].kind)
    end)

    it("snippet errors raise", function()
      assert.has_error(function() _G.SecureHandlerExecute(Header(), "error('boom')") end)
      assert.has_error(function() _G.SecureHandlerExecute(Header(), "this is not lua") end)
    end)

    it("rejects an unprotected header and a script it doesn't wrap", function()
      local button = _G.CreateFrame("Button")
      assert.has_error(function() _G.SecureHandlerWrapScript(button, "OnClick", _G.CreateFrame("Frame"), "") end)
      assert.has_error(function() _G.SecureHandlerWrapScript(button, "OnShow", Header(), "") end)
      assert.has_error(function() _G.SecureHandlerExecute(_G.CreateFrame("Frame"), "") end)
    end)
  end)

  describe("wrapped OnClick", function()
    it("a pre-body returning false cancels the action but its attribute changes stay", function()
      local header = Header()
      local button = SecureButton("StubWrapCancel")
      button:SetAttribute("type", "item")
      button:SetAttribute("item", "item:5")
      _G.SecureHandlerWrapScript(button, "OnClick", header, "self:SetAttribute('item', 'item:6'); return false")
      button:Click("LeftButton", false)
      assert.same({}, wow.secureActions)
      assert.equal("item:6", button:GetAttribute("item"))
      assert.equal("StubWrapCancel", wow.wraps[1].frame:GetName())
      assert.equal(header, wow.wraps[1].header)
    end)

    it("attributes set by the pre-body are used by the action in the same click", function()
      local button = SecureButton("StubWrapUse")
      _G.SecureHandlerWrapScript(button, "OnClick", Header(), "self:SetAttribute('type', 'spell'); self:SetAttribute('spell', 99)")
      button:Click("LeftButton", false)
      assert.equal(1, #wow.secureActions)
      assert.equal("spell", wow.secureActions[1].type)
      assert.equal(99, wow.secureActions[1].value)
    end)

    it("a macro action records its macro attribute, a name or an index, and nothing without one", function()
      local button = SecureButton("StubMacroAction")
      button:SetAttribute("type", "macro")
      button:Click("KeyUp", false)
      assert.same({}, wow.secureActions)
      for i, macro in ipairs({ "Heal", 121 }) do
        button:SetAttribute("macro", macro)
        button:Click("KeyUp", false)
        assert.same({ type = "macro", value = macro, button = "KeyUp", down = false, inCombat = false },
          wow.secureActions[i])
      end
    end)

    it("a returned string replaces the mouse button, and the post-body runs when message isn't nil", function()
      local button = SecureButton("StubWrapPost")
      button:SetAttribute("type", "item")
      button:SetAttribute("item", "item:1")
      _G.SecureHandlerWrapScript(button, "OnClick", Header(), "return 'RightButton', 'msg'",
        "self:SetAttribute('post', message .. button)")
      button:Click("LeftButton", false)
      assert.equal("RightButton", wow.secureActions[1].button)
      assert.equal("msgRightButton", button:GetAttribute("post"))
    end)

    it("PreClick, OnClick and PostClick each get (button, down), in that order", function()
      local button = _G.CreateFrame("Button")
      local seen = {}
      button:SetScript("PreClick", function(_, b, d) seen[#seen + 1] = { "pre", b, d } end)
      button:SetScript("OnClick", function(_, b, d) seen[#seen + 1] = { "on", b, d } end)
      button:SetScript("PostClick", function(_, b, d) seen[#seen + 1] = { "post", b, d } end)
      button:Click("RightButton", true)
      button:Click()
      assert.same({ { "pre", "RightButton", true }, { "on", "RightButton", true }, { "post", "RightButton", true },
        { "pre", "LeftButton", false }, { "on", "LeftButton", false }, { "post", "LeftButton", false } }, seen)
    end)

    it("SetScript after a wrap replaces the wrapper, dropping its snippet, like the client", function()
      local button = _G.CreateFrame("Button", nil, nil, "SecureActionButtonTemplate")
      local ran = {}
      _G.SecureHandlerWrapScript(button, "OnClick", Header(), "self:SetAttribute('pre', true)")
      button:SetScript("OnClick", function() ran[#ran + 1] = "new" end)
      button:Click()
      assert.is_nil(button:GetAttribute("pre"))
      assert.same({ "new" }, ran)
    end)

    it("wrapping the same script twice stacks: newest pre first, each wrap keeps its own inner handler", function()
      local header = Header()
      local button = _G.CreateFrame("Button", nil, nil, "SecureActionButtonTemplate")
      button:SetAttribute("useOnKeyDown", false)
      button:SetAttribute("type", "item")
      button:SetAttribute("item", "item:1")
      _G.SecureHandlerWrapScript(button, "OnClick", header, "self:SetAttribute('log', 'a')")
      _G.SecureHandlerWrapScript(button, "OnClick", header, "self:SetAttribute('log', self:GetAttribute('log') .. 'b')")
      button:SetAttribute("log", "")
      button:Click()
      assert.equal(1, #wow.secureActions)
      assert.equal("a", button:GetAttribute("log"))
    end)

    it("SecureHandlerWrapScript is blocked in combat and wraps nothing", function()
      local button = SecureButton("StubWrapCombat")
      wow.inCombat = true
      _G.SecureHandlerWrapScript(button, "OnClick", Header(), "return false")
      assert.equal("SecureHandlerWrapScript", wow.blocked[1].kind)
      assert.same({}, wow.wraps)
    end)
  end)

  describe("restricted closure rules", function()
    it("refuses 'function' anywhere in the body (even a comment or string), and braces", function()
      local header = Header()
      assert.has_error(function() _G.SecureHandlerExecute(header, "local f = function() end") end,
        "The function keyword is not permitted")
      assert.has_error(function() _G.SecureHandlerExecute(header, "-- a function in a comment") end,
        "The function keyword is not permitted")
      assert.has_error(function() _G.SecureHandlerExecute(header, "local s = 'functional'") end,
        "The function keyword is not permitted")
      assert.has_error(function() _G.SecureHandlerExecute(header, "local t = {}") end,
        "Direct table creation is not permitted")
      assert.has_error(function() _G.SecureHandlerExecute(header, "local s = '}'") end,
        "Direct table creation is not permitted")
    end)

    it("refuses wrapped pre-bodies and attribute snippets with those too", function()
      local button = SecureButton("StubRestrictedWrap")
      _G.SecureHandlerWrapScript(button, "OnClick", Header(), "local t = {}")
      assert.has_error(function() button:Click() end, "Direct table creation is not permitted")
      local header = Header()
      header:SetAttribute("_snip", "return function() end")
      assert.has_error(function() _G.SecureHandlerExecute(header, "self:RunAttribute('_snip')") end,
        "The function keyword is not permitted")
    end)
  end)

  describe("handle attribute reads and header helpers", function()
    it("GetAttribute returns nil for a non-string name or a name starting with _; RunAttribute still works", function()
      local header = Header()
      header:SetAttribute("_hidden", "self:SetAttribute('ran', 1)")
      _G.SecureHandlerExecute(header, [[
        self:SetAttribute('a', tostring(self:GetAttribute('_hidden')) .. tostring(self:GetAttribute(5)))
        self:RunAttribute('_hidden')
        self:SetAttribute('b', tostring(self:GetFrameRef(5)))
      ]])
      assert.equal("nilnil", header:GetAttribute("a"))
      assert.equal(1, header:GetAttribute("ran"))
      assert.equal("nil", header:GetAttribute("b"))
    end)

    it("handle Show and Hide set statehidden unless skipAttr", function()
      local header = Header()
      _G.SecureHandlerExecute(header, "self:Hide()")
      assert.is_true(header:GetAttribute("statehidden"))
      _G.SecureHandlerExecute(header, "self:Show()")
      assert.is_nil(header:GetAttribute("statehidden"))
      _G.SecureHandlerExecute(header, "self:Hide(true)")
      assert.is_nil(header:GetAttribute("statehidden"))
    end)

    it("headers have Execute, WrapScript and SetFrameRef methods, and UnwrapScript raises", function()
      local header, target = Header(), Header("SecureHandlerBaseTemplate")
      header:Execute("self:SetAttribute('x', 1)")
      assert.equal(1, header:GetAttribute("x"))
      header:SetFrameRef("t", target)
      assert.equal(target, header:GetAttribute("frameref-t"))
      local button = SecureButton("StubHeaderWrap")
      header:WrapScript(button, "OnClick", "self:SetAttribute('wrapped', true); return false")
      button:Click()
      assert.is_true(button:GetAttribute("wrapped"))
      assert.has_error(function() header:UnwrapScript(button, "OnClick") end)
    end)
  end)

  describe("state drivers", function()
    it("flip on SetMacroConditions and back, running _onstate-<id> with (self, stateid, newstate)", function()
      local header = Header()
      header:SetAttribute("_onstate-ringblock", "self:SetAttribute('log', (self:GetAttribute('log') or '') .. stateid .. '=' .. newstate .. ';')")
      _G.RegisterStateDriver(header, "ringblock", "[dead][vehicleui] block; open")
      assert.equal("open", header:GetAttribute("state-ringblock"))
      wow.SetMacroConditions({ dead = true })
      assert.equal("block", header:GetAttribute("state-ringblock"))
      wow.SetMacroConditions({ vehicleui = true })
      assert.equal("block", header:GetAttribute("state-ringblock"))
      wow.SetMacroConditions({})
      assert.equal("open", header:GetAttribute("state-ringblock"))
      assert.equal("ringblock=open;ringblock=block;ringblock=open;", header:GetAttribute("log"))
    end)

    it("commas inside a bracket are AND, brackets are OR, and unknown conditions raise", function()
      local header = Header()
      _G.RegisterStateDriver(header, "s", "[combat,dead] a; [mounted] b; c")
      wow.SetMacroConditions({ combat = true })
      assert.equal("c", header:GetAttribute("state-s"))
      wow.SetMacroConditions({ combat = true, dead = true })
      assert.equal("a", header:GetAttribute("state-s"))
      wow.SetMacroConditions({ mounted = true })
      assert.equal("b", header:GetAttribute("state-s"))
      assert.has_error(function() _G.RegisterStateDriver(Header(), "x", "[nonsense] a; b") end,
        "unknown macro condition: nonsense")
    end)

    it("unit conditions check the target unless @unit or target=unit names another unit", function()
      local header = Header()
      _G.RegisterStateDriver(header, "s", "[@player,dead] me; [target=focus,nodead] focus; [dead] t; none")
      assert.equal("focus", header:GetAttribute("state-s")) -- nodead holds for a unit with nothing set
      wow.SetMacroConditions({ dead = true, ["@focus"] = { dead = true } })
      assert.equal("t", header:GetAttribute("state-s"))
      wow.SetMacroConditions({ ["@player"] = { dead = true } })
      assert.equal("me", header:GetAttribute("state-s"))
      wow.SetMacroConditions({ ["@focus"] = { dead = true }, combat = true })
      assert.equal("none", header:GetAttribute("state-s"))
      assert.has_error(function() _G.RegisterStateDriver(Header(), "x", "[@player,nonsense] a; b") end,
        "unknown macro condition: nonsense")
    end)

    it("changes the state in combat from secure code, with nothing blocked", function()
      local header = Header()
      header:SetAttribute("_onstate-s", "self:Hide()")
      _G.RegisterStateDriver(header, "s", "[dead] x; y")
      wow.inCombat = true
      wow.SetMacroConditions({ dead = true })
      assert.is_false(header:IsShown())
      assert.same({}, wow.blocked)
    end)

    it("OnAttributeChanged (set or hooked) runs on every set, also unchanged, hidden or from a snippet (spec 026 F3)",
      function()
      local header = Header()
      local log = {}
      header:HookScript("OnAttributeChanged", function(frame, name, value)
        log[#log + 1] = { frame == header, name, value }
      end)
      header:Hide()
      header:SetAttribute("a", 1)
      header:SetAttribute("a", 1)
      header:SetAttribute("a", nil)
      _G.SecureHandlerExecute(header, "self:SetAttribute('b', 'x')")
      wow.inCombat = true
      header:SetAttribute("c", true) -- insecure on a protected frame in combat: refused, no script
      assert.same({ { true, "a", 1 }, { true, "a", 1 }, { true, "a" }, { true, "b", "x" } }, log)
      assert.equal(1, #wow.blocked)
      wow.blocked = {}
    end)

    it("the OnAttributeChanged script runs as insecure code, even when a snippet set the attribute", function()
      local header = Header()
      header:HookScript("OnAttributeChanged", function(frame, name)
        if name == "b" and wow.inCombat then frame:SetAttribute("from-hook", true) end
      end)
      header:SetAttribute("_onstate-s", "self:SetAttribute('b', newstate)")
      _G.RegisterStateDriver(header, "s", "[dead] x; y")
      wow.inCombat = true
      wow.SetMacroConditions({ dead = true }) -- the snippet runs in combat (secure)
      assert.equal("x", header:GetAttribute("b"))
      assert.is_nil(header:GetAttribute("from-hook"))
      assert.equal(1, #wow.blocked)
      wow.blocked = {}
    end)

    it("a state change runs the _onstate snippet, then the OnAttributeChanged script for state-<id>", function()
      local header = Header()
      local log = {}
      header:SetAttribute("_onstate-s", "self:SetAttribute('inner', newstate)")
      header:HookScript("OnAttributeChanged", function(_, name) log[#log + 1] = name end)
      _G.RegisterStateDriver(header, "s", "[dead] x; y")
      assert.same({ "inner", "state-s" }, log)
    end)

    it("RegisterStateDriver is blocked in combat; UnregisterStateDriver removes the driver", function()
      local header = Header()
      wow.inCombat = true
      _G.RegisterStateDriver(header, "s", "[dead] x; y")
      assert.equal(1, #wow.blocked)
      assert.same({}, wow.drivers)
      wow.inCombat = false
      _G.RegisterStateDriver(header, "s", "[dead] x; y")
      assert.equal(1, #wow.drivers)
      _G.UnregisterStateDriver(header, "s")
      assert.same({}, wow.drivers)
    end)
  end)

  describe("secure actions", function()
    it("an item or spell action fires only on the press useOnKeyDown selects, under both CVar values", function()
      for _, cvar in ipairs({ true, false }) do
        wow.actionButtonUseKeyDown = cvar
        wow.secureActions = {}
        local button = _G.CreateFrame("Button", nil, nil, "SecureActionButtonTemplate")
        button:SetAttribute("type", "item")
        button:SetAttribute("item", "item:5")
        button:Click("LeftButton", true)
        button:Click("LeftButton", false)
        assert.equal(1, #wow.secureActions)
        assert.equal(cvar, wow.secureActions[1].down)
        -- useOnKeyDown = false on the button wins over the CVar
        wow.secureActions = {}
        button:SetAttribute("useOnKeyDown", false)
        button:Click("LeftButton", true)
        button:Click("LeftButton", false)
        assert.equal(1, #wow.secureActions)
        assert.is_false(wow.secureActions[1].down)
      end
    end)

    it("records type, value, button and combat; a nil type or value does nothing", function()
      local button = SecureButton("StubActionRecord")
      button:SetAttribute("type", "spell")
      button:SetAttribute("spell", 12)
      wow.inCombat = true
      button:Click("RightButton", false) -- the action itself is secure, so it isn't blocked
      assert.same({ type = "spell", value = 12, button = "RightButton", down = false, inCombat = true },
        wow.secureActions[1])
      assert.same({}, wow.blocked)
      wow.secureActions = {}
      wow.inCombat = false
      button:SetAttribute("type", nil)
      button:Click("LeftButton", false)
      button:SetAttribute("type", "item")
      button:Click("LeftButton", false)
      assert.same({}, wow.secureActions)
    end)

    it("a macro action runs `macro`, or `macrotext` only when that's nil (SecureTemplates.lua:450-464)", function()
      local button, order = SecureButton("StubMacroText"), {}
      wow.onSecureAction = function(action) order[#order + 1] = action.type end
      button:SetScript("PostClick", function() order[#order + 1] = "post" end)
      button:SetAttribute("type", "macro")
      button:Click("LeftButton", false)
      button:SetAttribute("macrotext", "/dance")
      button:Click("LeftButton", false)
      button:SetAttribute("macro", "Heal")
      button:Click("LeftButton", false)
      assert.same({ "post", "macrotext", "post", "macro", "post" }, order)
      assert.equal("/dance", wow.secureActions[1].value)
      assert.equal("Heal", wow.secureActions[2].value)
    end)

    it("the click action still works", function()
      local target = _G.CreateFrame("Button")
      local clicked
      target:SetScript("OnClick", function() clicked = true end)
      local button = _G.CreateFrame("Button", nil, nil, "SecureActionButtonTemplate")
      button:SetAttribute("type", "click")
      button:SetAttribute("clickbutton", target)
      button:SetAttribute("useOnKeyDown", false)
      button:Click("LeftButton", false)
      assert.is_true(clicked)
      assert.equal(1, #wow.secureClicks)
    end)
  end)

  describe("/click", function()
    it("RunClickCommand passes down = false by default and LeftButton", function()
      local seen
      local button = _G.CreateFrame("Button", "StubClickTarget")
      button:SetScript("OnClick", function(_, b, d) seen = { b, d } end)
      assert.is_true(wow.RunClickCommand("StubClickTarget"))
      assert.same({ "LeftButton", false }, seen)
      wow.RunClickCommand("StubClickTarget RightButton")
      assert.same({ "RightButton", false }, seen)
      wow.RunClickCommand("StubClickTarget LeftButton true")
      assert.same({ "LeftButton", true }, seen)
      wow.RunClickCommand("StubClickTarget LeftButton 0")
      assert.same({ "LeftButton", false }, seen)
    end)

    it("ignores a missing frame and a non-button", function()
      _G.CreateFrame("Frame", "StubNotAButton")
      assert.is_false(wow.RunClickCommand("NoSuchFrame"))
      assert.is_false(wow.RunClickCommand("StubNotAButton"))
    end)

    it("clicks a ring-style wrapped button the way a macro does", function()
      local header = Header()
      local button = SecureButton("StubMacroRing")
      _G.SecureHandlerWrapScript(button, "OnClick", header, "if down then return false end; self:SetAttribute('opened', true); return false")
      wow.RunClickCommand("StubMacroRing LeftButton true")
      assert.is_nil(button:GetAttribute("opened"))
      wow.RunClickCommand("StubMacroRing")
      assert.is_true(button:GetAttribute("opened"))
    end)
  end)

  describe("bindings from snippets", function()
    it("SetBindingClick makes PressKey click the named button; ClearBindings removes it", function()
      local header = Header()
      local clicks = {}
      local close = _G.CreateFrame("Button", "StubCloseButton")
      close:RegisterForClicks("AnyDown")
      close:SetScript("OnClick", function(_, b, d) clicks[#clicks + 1] = { b, d } end)
      _G.SecureHandlerSetFrameRef(header, "x", header)
      local button = SecureButton("StubBinder")
      _G.SecureHandlerWrapScript(button, "OnClick", header,
        "owner:SetBindingClick(true, 'PAD2', 'StubCloseButton'); return false")
      wow.inCombat = true
      button:Click("LeftButton", false)
      assert.same({}, wow.blocked)
      assert.is_true(wow.PressKey("PAD2"))
      assert.same({ { "LeftButton", true } }, clicks)
      assert.equal("CLICK StubCloseButton:LeftButton", _G.GetBindingAction("PAD2", true))
      wow.inCombat = false -- wrapping is blocked in combat
      _G.SecureHandlerWrapScript(button, "OnClick", header, "owner:ClearBindings(); return false")
      button:Click("LeftButton", false)
      assert.is_false(wow.PressKey("PAD2"))
      assert.is_nil(wow.overrideBindings[header])
    end)

    it("ClearBinding removes one key; a target name with ':' raises", function()
      local header = Header()
      _G.SecureHandlerExecute(header, "self:SetBindingClick(false, 'A', 'X'); self:SetBindingClick(false, 'B', 'Y')")
      _G.SecureHandlerExecute(header, "self:ClearBinding('A')")
      assert.is_nil(wow.overrideBindings[header].A)
      assert.is_table(wow.overrideBindings[header].B)
      assert.has_error(function() _G.SecureHandlerExecute(header, "self:SetBindingClick(false, 'C', 'X:Y')") end,
        "Invalid click target name")
    end)

    it("FireGamePadStick delivers to visible stick-enabled frames; only true passes the input on", function()
      local seen = {}
      local a = _G.CreateFrame("Frame", nil, _G.UIParent)
      a:SetScript("OnGamePadStick", function(_, stick, x, y) seen[#seen + 1] = { stick, x, y } return stick ~= "Camera" end)
      assert.is_true(wow.FireGamePadStick("Camera", 1, 0)) -- stick input not enabled
      assert.same({}, seen)
      a:EnableGamePadStick(true)
      assert.is_false(wow.FireGamePadStick("Camera", 1, 0))
      assert.is_true(wow.FireGamePadStick("Movement", 0, 1))
      assert.same({ { "Camera", 1, 0 }, { "Movement", 0, 1 } }, seen)
      a:Hide()
      assert.is_true(wow.FireGamePadStick("Camera", 1, 0))
      a:Show()
      a:SetScript("OnGamePadStick", function() end) -- nil return consumes
      assert.is_false(wow.FireGamePadStick("Movement", 1, 0))
      a:SetScript("OnGamePadStick", nil) -- enabled with no handler passes
      assert.is_true(wow.FireGamePadStick("Camera", 1, 0))
      assert.has_error(function() wow.FireGamePadStick(2, 1, 0) end)
    end)

    it("EnableGamePadStick and IsGamePadStickEnabled work from a snippet, in the handle", function()
      local header = Header()
      assert.is_false(header:IsGamePadStickEnabled())
      _G.SecureHandlerExecute(header, "self:EnableGamePadStick(true); self:SetAttribute('on', self:IsGamePadStickEnabled())")
      assert.is_true(header:IsGamePadStickEnabled())
      assert.is_true(header:GetAttribute("on"))
    end)
  end)

  describe("gamepad state", function()
    it("GetGamePadState returns what SetStick set, as a copy, and nil without a controller", function()
      assert.is_nil(_G.C_GamePad.GetDeviceMappedState())
      local header = Header()
      _G.SecureHandlerExecute(header, "self:SetAttribute('none', GetGamePadState() == nil)")
      assert.is_true(header:GetAttribute("none"))
      wow.SetStick(2, 0.6, 0.8)
      local state = _G.C_GamePad.GetDeviceMappedState()
      assert.equal(2, state.stickCount)
      assert.same({ x = 0.6, y = 0.8, len = 1 }, state.sticks[2])
      assert.same({}, state.buttons)
      assert.same({}, state.axes)
      _G.SecureHandlerExecute(header, [[
        local s = GetGamePadState()
        self:SetAttribute('x', s.sticks[2].x)
        s.sticks[2].x = 99
      ]])
      assert.equal(0.6, header:GetAttribute("x"))
      assert.equal(0.6, wow.gamepadState.sticks[2].x)
      wow.SetStick(1, 1, 0)
      assert.same({ x = 0.6, y = 0.8, len = 1 }, wow.gamepadState.sticks[2])
      assert.equal(1, wow.gamepadState.sticks[1].len)
    end)

    it("StickIndexToConfigName reads stickConfigNames by 0-based index", function()
      assert.equal("Movement", _G.C_GamePad.StickIndexToConfigName(0))
      assert.equal("Camera", _G.C_GamePad.StickIndexToConfigName(1))
      assert.is_nil(_G.C_GamePad.StickIndexToConfigName(2))
      wow.stickConfigNames = { [0] = "Camera" }
      assert.equal("Camera", _G.C_GamePad.StickIndexToConfigName(0))
    end)
  end)

  it("Reset clears everything and reinstalls the globals", function()
    local header = Header()
    _G.RegisterStateDriver(header, "s", "[dead] a; b")
    _G.SecureHandlerWrapScript(SecureButton("StubResetBtn"), "OnClick", header, "return false")
    wow.SetStick(1, 1, 1)
    wow.SetMacroConditions({ dead = true })
    wow.secureActions[1] = {}
    wow.stickConfigNames = {}
    wow.Reset()
    assert.same({}, wow.wraps)
    assert.same({}, wow.drivers)
    assert.same({}, wow.secureActions)
    assert.same({}, wow.macroConditions)
    assert.is_nil(wow.gamepadState)
    assert.equal("Camera", _G.C_GamePad.StickIndexToConfigName(1))
    assert.is_function(_G.SecureHandlerWrapScript)
    assert.is_function(_G.SecureHandlerExecute)
    assert.is_function(_G.SecureHandlerSetFrameRef)
    assert.is_function(_G.RegisterStateDriver)
    assert.is_function(_G.UnregisterStateDriver)
    assert.is_nil(_G.StubResetBtn)
  end)

  describe("fidelity against Blizzard's export", function()
    local function Read(file)
      local f = assert(io.open(wow.BlizzardUIPath() .. "/" .. file, "r"))
      local text = f:read("*a")
      f:close()
      return text
    end
    local function has(text, needle)
      assert.is_truthy(text:find(needle, 1, true), "missing in export: " .. needle)
    end

    it("the export has the secure-handler, gamepad and /click pieces the fakes mirror", function()
      if not wow.HasBlizzardUI() then pending(wow.BLIZZARD_UI_MISSING) end
      local dir = "Blizzard_RestrictedAddOnEnvironment/"
      local env = Read(dir .. "RestrictedEnvironment.lua")
      has(env, "function ENV.GetGamePadState()")
      has(env, "C_GamePad.GetDeviceMappedState()")
      local frames = Read(dir .. "RestrictedFrames.lua")
      has(frames, "function HANDLE:SetBindingClick(")
      has(frames, "function HANDLE:EnableGamePadStick(")
      has(frames, "function HANDLE:ClearBindings(")
      has(frames, "function HANDLE:RunAttribute(")
      has(Read(dir .. "SecureHandlers.lua"), "function SecureHandlerWrapScript(")
      has(Read(dir .. "SecureStateDriver.lua"), "function RegisterStateDriver(")
      -- Spec 026 F3: the state template's own OnAttributeChanged handler, and the state driver checking
      -- for a change itself before setting (the client calls OnAttributeChanged on every set).
      has(Read(dir .. "SecureHandlerTemplates.xml"),
        '<OnAttributeChanged function="SecureHandler_StateOnAttributeChanged"/>')
      has(Read(dir .. "SecureStateDriver.lua"), "if (newValue ~= oldValue) then")
      local doc = Read("Blizzard_APIDocumentationGenerated/GamePadDocumentation.lua")
      local stick = doc:find('Name = "GamePadStick"', 1, true)
      assert.is_truthy(stick, "missing in export: GamePadStick")
      local fields = doc:sub(stick, stick + 400)
      has(fields, 'Name = "x"')
      has(fields, 'Name = "y"')
      has(fields, 'Name = "len"')
      has(Read("Blizzard_ChatFrameBase/Shared/SlashCommands.lua"), "button:Click(mouseButton, down)")
    end)
  end)
end)
-- luacheck: pop

describe("wow_stubs display and item/spell data (spec 008 T6)", function()
  before_each(function() wow.Reset() end)

  describe("textures", function()
    it("record SetTexture, desaturation, vertex colour and rotation", function()
      local t = _G.CreateFrame("Frame"):CreateTexture(nil, "ARTWORK")
      assert.equal("Texture", t:GetObjectType())
      t:SetTexture(123)
      assert.equal(123, t:GetTexture())
      assert.is_false(t:IsDesaturated())
      t:SetDesaturated(true)
      assert.is_true(t:IsDesaturated())
      assert.same({ 1, 1, 1, 1 }, { t:GetVertexColor() })
      t:SetVertexColor(0.5, 0.5, 0.5)
      assert.same({ 0.5, 0.5, 0.5, 1 }, { t:GetVertexColor() })
      assert.equal(0, t:GetRotation())
      t:SetRotation(1.5)
      assert.equal(1.5, t:GetRotation())
    end)

    it("record tiling and SetTexture's wrap modes, and answer false for a missing file (spec 033)", function()
      local t = _G.CreateFrame("Frame"):CreateTexture()
      assert.same({ false, false }, { t:GetHorizTile(), t:GetVertTile() })
      t:SetHorizTile(true)
      t:SetVertTile(true)
      t:SetAtlas("a", true)
      assert.same({ true, true }, { t:GetHorizTile(), t:GetVertTile() })
      t:SetVertTile(false)
      assert.is_false(t:GetVertTile())
      assert.is_true(t:SetTexture("here", "REPEAT", "MIRROR"))
      assert.same({ "REPEAT", "MIRROR" }, { t.wrapHorizontal, t.wrapVertical })
      assert.is_true(t:SetTexture(nil))
      wow.missingTextures.gone = true
      assert.is_false(t:SetTexture("gone"))
      wow.Reset()
      assert.same({}, wow.missingTextures)
    end)

    it("SetRadialProgressBarPercent records a number, refuses others, can be missing, and Reset restores it", function()
      local frame = _G.CreateFrame("Frame")
      local t = frame:CreateTexture()
      t:SetRadialProgressBarPercent(0.25)
      assert.equal(0.25, t.radialPercent)
      assert.has_error(function() t:SetRadialProgressBarPercent("1") end)
      assert.has_error(function() t:SetRadialProgressBarPercent() end)
      wow.radialMissing = true
      assert.is_not.equal("function", type(frame:CreateTexture().SetRadialProgressBarPercent))
      wow.Reset()
      assert.is_false(wow.radialMissing)
      assert.equal("function", type(_G.CreateFrame("Frame"):CreateTexture().SetRadialProgressBarPercent))
    end)

    it("an atlas, a file and a colour each replace the others", function()
      local t = _G.CreateFrame("Frame"):CreateTexture()
      t:SetAtlas("a")
      t:SetTexture(5)
      assert.is_nil(t:GetAtlas())
      t:SetColorTexture(0, 0, 0, 1)
      assert.is_nil(t:GetTexture())
      t:SetAtlas("b", true)
      assert.is_nil(t.colorTexture)
      assert.equal("b", t:GetAtlas())
    end)

    it("record SetTexCoord as left, right, top, bottom and refuse the 8-number form (spec 020 T5)", function()
      local t = _G.CreateFrame("Frame"):CreateTexture()
      t:SetTexCoord(0, 0.671875, 0, 0.75)
      assert.same({ 0, 0.671875, 0, 0.75 }, t.texCoord)
      assert.has_error(function() t:SetTexCoord(0, 0, 0, 1, 1, 0, 1, 1) end)
    end)
  end)

  describe("button state textures and top-level frames (spec 020 T5)", function()
    it("a button makes one filling texture per state and reuses it", function()
      local b = _G.CreateFrame("Button")
      assert.is_nil(b:GetNormalTexture())
      b:SetNormalTexture("a-Up")
      b:SetPushedTexture("a-Down")
      b:SetDisabledTexture("a-Disabled")
      local normal = b:GetNormalTexture()
      assert.equal("a-Up", normal:GetTexture())
      assert.equal("a-Down", b:GetPushedTexture():GetTexture())
      assert.equal("a-Disabled", b:GetDisabledTexture():GetTexture())
      assert.equal(b, normal.allPoints)
      b:SetNormalTexture("b-Up")
      assert.equal(normal, b:GetNormalTexture())
      assert.equal("b-Up", normal:GetTexture())
      assert.equal(3, #b.textures)
      b:SetHighlightTexture("a-Highlight") -- spec 037
      assert.equal("a-Highlight", b:GetHighlightTexture():GetTexture())
      assert.equal("HIGHLIGHT", b:GetHighlightTexture().layer)
    end)

    it("a child starts in its parent's strata; fixing strata and level is recorded, and refused in combat on a "
        .. "protected frame (spec 037)", function()
      local parent = _G.CreateFrame("Frame")
      parent:SetFrameStrata("LOW")
      local f = _G.CreateFrame("Frame", nil, parent)
      assert.equal("LOW", f:GetFrameStrata())
      f:SetFixedFrameStrata(true)
      f:SetFixedFrameLevel(true)
      assert.same({ true, true }, { f.fixedStrata, f.fixedLevel })
      local secure = _G.CreateFrame("Frame", nil, nil, "SecureFrameTemplate")
      wow.inCombat = true
      secure:SetFixedFrameStrata(true)
      secure:SetFixedFrameLevel(true)
      assert.same({}, { secure.fixedStrata, secure.fixedLevel })
      assert.equal(2, #wow.blocked)
      wow.inCombat = false
    end)

    it("SetToplevel records the flag and is refused on a protected frame in combat", function()
      local f = _G.CreateFrame("Frame")
      assert.is_false(f:IsToplevel())
      f:SetToplevel(true)
      assert.is_true(f:IsToplevel())
      local secure = _G.CreateFrame("Frame", nil, nil, "SecureFrameTemplate")
      wow.inCombat = true
      secure:SetToplevel(true)
      assert.is_false(secure:IsToplevel())
      wow.inCombat = false
    end)
  end)

  describe("cooldowns", function()
    it("the template fills its parent and starts hidden", function()
      local parent = _G.CreateFrame("Frame")
      local cd = _G.CreateFrame("Cooldown", nil, parent, "CooldownFrameTemplate")
      assert.equal(parent, cd.allPoints)
      assert.is_false(cd:IsShown())
    end)

    it("SetCooldown shows the frame for an active cooldown; Clear hides it", function()
      local cd = _G.CreateFrame("Cooldown", nil, nil, "CooldownFrameTemplate")
      cd:SetCooldown(0, 0)
      assert.is_false(cd:IsShown())
      cd:SetCooldown(10, 30, 1)
      assert.is_true(cd:IsShown())
      assert.same({ start = 10, duration = 30, modRate = 1 }, cd.cooldown)
      cd:Clear()
      assert.is_false(cd:IsShown())
    end)

    it("SetCooldown raises on secret values and records nothing", function()
      local SECRET = {}
      _G.issecretvalue = function(v) return v == SECRET end
      local cd = _G.CreateFrame("Cooldown", nil, nil, "CooldownFrameTemplate")
      assert.has_error(function() cd:SetCooldown(SECRET, 30) end)
      assert.has_error(function() cd:SetCooldown(10, SECRET) end)
      assert.is_nil(cd.cooldown)
      assert.same({}, cd.cooldownCalls)
    end)

    it("SetCooldownFromDurationObject records the object and shows the frame, and refuses nil and secrets", function()
      local SECRET, object = {}, {}
      _G.issecretvalue = function(v) return v == SECRET end
      local cd = _G.CreateFrame("Cooldown", nil, nil, "CooldownFrameTemplate")
      assert.has_error(function() cd:SetCooldownFromDurationObject(SECRET) end)
      assert.has_error(function() cd:SetCooldownFromDurationObject(nil) end)
      assert.same({}, cd.cooldownCalls)
      wow.inCombat = true
      cd:SetCooldownFromDurationObject(object)
      assert.equal(object, cd.cooldown.object)
      assert.is_true(cd:IsShown())
      assert.same({}, wow.blocked)
      cd:Clear()
      assert.is_nil(cd.cooldown)
      cd.protected = true
      cd:SetCooldownFromDurationObject(object)
      assert.equal(1, #wow.blocked)
      assert.is_nil(cd.cooldown)
    end)

    it("are not blocked in combat on an unprotected frame, but are on a protected one", function()
      local cd = _G.CreateFrame("Cooldown", nil, nil, "CooldownFrameTemplate")
      wow.inCombat = true
      cd:SetCooldown(10, 30)
      cd:Clear()
      assert.same({}, wow.blocked)
      cd.protected = true
      cd:SetCooldown(10, 30)
      assert.equal(1, #wow.blocked)
      assert.is_nil(cd.cooldown)
    end)
  end)

  describe("C_Item", function()
    it("reads wow.items by ID, item:ID or link; uncached items have no name or icon", function()
      wow.items[5] = { name = "Bread", icon = 77, count = 4, cooldown = { start = 1, duration = 2, enable = true } }
      assert.equal("Bread", _G.C_Item.GetItemNameByID(5))
      assert.equal("Bread", _G.C_Item.GetItemNameByID("item:5"))
      assert.equal(77, _G.C_Item.GetItemIconByID("|cffffffff|Hitem:5::::|h[Bread]|h|r"))
      assert.equal(4, _G.C_Item.GetItemCount(5))
      assert.same({ 1, 2, true }, { _G.C_Item.GetItemCooldown(5) })
      wow.items[5].cached = false
      assert.is_nil(_G.C_Item.GetItemNameByID(5))
      assert.is_nil(_G.C_Item.GetItemIconByID(5))
      assert.equal(4, _G.C_Item.GetItemCount(5))
    end)

    it("unknown items: no name, count 0, no cooldown; load requests are recorded", function()
      assert.is_nil(_G.C_Item.GetItemNameByID(9))
      assert.equal(0, _G.C_Item.GetItemCount(9))
      assert.same({ 0, 0, true }, { _G.C_Item.GetItemCooldown(9) })
      _G.C_Item.RequestLoadItemDataByID(9)
      assert.same({ 9 }, wow.itemLoadRequests)
    end)
  end)

  describe("C_Spell and C_SpellBook", function()
    it("read wow.spells", function()
      local info = { startTime = 3, duration = 9, isEnabled = true, isActive = true, modRate = 1, isOnGCD = false }
      wow.spells[7] = { name = "Heal", icon = 88, known = true, usable = true, cooldown = info }
      assert.equal("Heal", _G.C_Spell.GetSpellName(7))
      assert.same({ 88, 88 }, { _G.C_Spell.GetSpellTexture(7) })
      assert.equal(info, _G.C_Spell.GetSpellCooldown(7))
      assert.equal(0, select("#", _G.C_Spell.GetSpellCooldownDuration(7)))
      wow.spells[7].cooldownObject = info
      assert.equal(info, _G.C_Spell.GetSpellCooldownDuration(7))
      assert.same({ true, false }, { _G.C_Spell.IsSpellUsable(7) })
      assert.is_true(_G.C_SpellBook.IsSpellKnown(7))
    end)

    it("unknown spells: nothing, an inactive cooldown when known, false flags", function()
      assert.is_nil(_G.C_Spell.GetSpellName(8))
      assert.equal(0, select("#", _G.C_Spell.GetSpellTexture(8)))
      assert.is_nil(_G.C_Spell.GetSpellCooldown(8))
      assert.equal(0, select("#", _G.C_Spell.GetSpellCooldownDuration(8)))
      assert.same({ false, false }, { _G.C_Spell.IsSpellUsable(8) })
      assert.is_false(_G.C_SpellBook.IsSpellKnown(8))
      wow.spells[8] = { name = "X" }
      assert.is_false(_G.C_Spell.GetSpellCooldown(8).isActive)
    end)
  end)

  it("Reset clears the item and spell data and reinstalls the APIs", function()
    wow.items[1] = { name = "A" }
    wow.spells[2] = { name = "B" }
    _G.C_Item.RequestLoadItemDataByID(1)
    _G.C_Item, _G.C_Spell, _G.C_SpellBook = nil, nil, nil
    wow.Reset()
    assert.same({}, wow.items)
    assert.same({}, wow.spells)
    assert.same({}, wow.itemLoadRequests)
    assert.is_function(_G.C_Item.GetItemCount)
    assert.is_function(_G.C_Spell.GetSpellCooldown)
    assert.is_function(_G.C_SpellBook.IsSpellKnown)
  end)

  describe("fidelity against Blizzard's export", function()
    local function Read(file)
      local f = assert(io.open(wow.BlizzardUIPath() .. "/" .. file, "r"))
      local text = f:read("*a")
      f:close()
      return text
    end
    local function has(text, needle)
      assert.is_truthy(text:find(needle, 1, true), "missing in export: " .. needle)
    end
    -- The `count` characters after `needle` in `text`.
    local function after(text, needle, count)
      local at = text:find(needle, 1, true)
      assert.is_truthy(at, "missing in export: " .. needle)
      return text:sub(at, at + count)
    end

    it("the export has the ring's disabled-segment art and placement (spec 010)", function()
      if not wow.HasBlizzardUI() then pending(wow.BLIZZARD_UI_MISSING) end
      local xml = Read("Blizzard_Gamepad/UI/Radials/GamepadRadial.xml")
      has(xml, 'atlas="gamepad-radial-menu-disabled"')
      has(xml, 'parentKey="SegmentDisabled"')
      has(xml, 'useAtlasSize="true"')
      local lua = Read("Blizzard_Gamepad/UI/Radials/GamepadRadial.lua")
      has(after(lua, "function GamepadRadialMixin:PositionDisabledHighlight(segment)", 400),
        'SetPoint("CENTER", self.Background, xPos, yPos)')
      has(lua, "segment.SegmentDisabled:SetRotation(highlightRadians)")
    end)

    it("the export matches the cooldown, item and spell fakes", function()
      if not wow.HasBlizzardUI() then pending(wow.BLIZZARD_UI_MISSING) end
      local docs = "Blizzard_APIDocumentationGenerated/"
      has(Read("Blizzard_FrameXMLUtil/Mainline/Cooldown.xml"),
        '<Cooldown name="CooldownFrameTemplate" setAllPoints="true" hidden="true" virtual="true">')
      local setCooldown = after(Read(docs .. "FrameAPICooldownDocumentation.lua"), 'Name = "SetCooldown",', 200)
      has(setCooldown, 'SecretArguments = "AllowedWhenUntainted"')
      local fromObject = after(Read(docs .. "FrameAPICooldownDocumentation.lua"),
        'Name = "SetCooldownFromDurationObject",', 400)
      has(fromObject, "IsProtectedFunction = true")
      has(fromObject, 'SecretArguments = "AllowedWhenUntainted"')
      has(fromObject, 'Name = "duration", Type = "LuaDurationObject", Nilable = false')
      has(fromObject, 'Name = "clearIfZero", Type = "bool", Nilable = false, Default = true')
      local item = Read(docs .. "ItemDocumentation.lua")
      local itemCooldown = after(item, 'Name = "GetItemCooldown",', 500)
      has(itemCooldown, 'Name = "startTimeSeconds"')
      has(itemCooldown, 'Name = "durationSeconds"')
      has(itemCooldown, 'Name = "enableCooldownTimer"')
      has(after(item, 'Name = "GetItemNameByID",', 300), 'Name = "itemName", Type = "string", Nilable = true')
      has(after(item, 'Name = "GetItemIconByID",', 300), 'Name = "icon", Type = "fileID", Nilable = true')
      has(after(item, 'Name = "GetItemCount",', 700), 'Name = "count", Type = "number", Nilable = false')
      has(item, 'Name = "RequestLoadItemDataByID",')
      local spell = Read(docs .. "SpellDocumentation.lua")
      has(after(spell, 'Name = "GetSpellCooldown",', 500), 'Type = "SpellCooldownInfo"')
      local duration = after(spell, 'Name = "GetSpellCooldownDuration",', 700)
      has(duration, "MayReturnNothing = true")
      has(duration, 'Name = "ignoreGCD", Type = "bool", Nilable = false, Default = false')
      has(duration, 'Name = "duration", Type = "LuaDurationObject"')
      has(after(spell, 'Name = "IsSpellUsable",', 700), 'Name = "insufficientPower"')
      has(spell, 'Name = "GetSpellName",')
      has(spell, 'Name = "GetSpellTexture",')
      local info = after(Read(docs .. "SpellSharedDocumentation.lua"), 'Name = "SpellCooldownInfo",', 1800)
      for _, field in ipairs({ "startTime", "duration", "isEnabled", "isActive", "modRate", "isOnGCD" }) do
        has(info, 'Name = "' .. field .. '"')
      end
      has(after(Read(docs .. "SpellBookDocumentation.lua"), 'Name = "IsSpellKnown",', 900),
        'Name = "isKnown", Type = "bool"')
    end)
  end)
end)

describe("wow_stubs window signals and loader hook (spec 008 T7)", function()
  before_each(function() wow.Reset() end)

  it("GetUIPanel answers only the five area keys, nil when empty", function()
    local frame = CreateFrame("Frame")
    for _, key in ipairs({ "left", "center", "right", "doublewide", "fullscreen" }) do
      assert.is_nil(GetUIPanel(key))
      wow.uiPanels[key] = frame
      assert.equal(frame, GetUIPanel(key))
    end
    wow.uiPanels.other = frame
    assert.is_nil(GetUIPanel("other"))
    assert.is_nil(GetUIPanel(nil))
  end)

  it("IsAnyBagOpen returns a boolean from wow.bagsOpen", function()
    assert.is_false(IsAnyBagOpen())
    wow.bagsOpen = 1
    assert.is_true(IsAnyBagOpen())
  end)

  it("UISpecialFrames is a list of names whose frames don't exist by default", function()
    assert.equal("table", type(UISpecialFrames))
    assert.is_true(#UISpecialFrames > 0)
    for _, name in ipairs(UISpecialFrames) do
      assert.equal("string", type(name))
      assert.is_nil(_G[name])
    end
    assert.is_nil(_G.WorldMapFrame)
  end)

  it("Reset clears the window signals", function()
    wow.uiPanels.center = CreateFrame("Frame")
    wow.bagsOpen = true
    table.insert(UISpecialFrames, "Mine")
    CreateFrame("Frame", "WorldMapFrame")
    wow.Reset()
    assert.is_nil(GetUIPanel("center"))
    assert.is_false(IsAnyBagOpen())
    for _, name in ipairs(UISpecialFrames) do assert.not_equal("Mine", name) end
    assert.is_nil(_G.WorldMapFrame)
  end)

  it("LoadAddon runs beforeLoad after the reset and before any addon file", function()
    local seen
    local ns = wow.LoadAddon({ savedVariables = { SofaboundDB = { x = 1 } }, beforeLoad = function()
      -- Core.lua sets SlashCmdList.SOFABOUND when it loads.
      seen = { db = SofaboundDB and SofaboundDB.x, core = SlashCmdList.SOFABOUND ~= nil }
    end })
    assert.same({ db = 1, core = false }, seen)
    assert.is_table(ns.Rings)
  end)

  it("the export has the panel, special-frame and bag functions the fakes mirror", function()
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
    local manager = Read("Blizzard_UIParentPanelManager/Shared/UIParentPanelManager.lua")
    has(manager, "function GetUIPanel(key)")
    has(manager, "UISpecialFrames = {")
    for _, key in ipairs({ "left = 1", "center = 2", "right = 3", "doublewide = 4", "fullscreen = 5" }) do
      has(manager, key)
    end
    has(manager, "if ( not FRAME_POSITION_KEYS[key] ) then")
    -- The game menu is a center panel, so GetUIPanel("center") covers it.
    local windows = Read("Blizzard_UIParentPanelManager/Mainline/UIPanelWindows.lua")
    local at = windows:find('UIPanelWindows["Game' .. 'MenuFrame"]', 1, true)
    assert.is_truthy(at, "missing in export: the game menu's UIPanelWindows entry")
    has(windows:sub(at, at + 120), 'area = "center"')
    has(Read("Blizzard_UIPanels_Game/Mainline/ContainerFrame.lua"), "function IsAnyBagOpen()")
  end)
end)

describe("wow_stubs bags, lookups and macros (spec 008 T8)", function()
  before_each(function() wow.Reset() end)

  describe("C_Container", function()
    it("reads wow.bags: slot counts and item IDs, nothing for empty slots or missing bags", function()
      wow.bags[0] = { size = 16, [3] = 111 }
      assert.equal(16, C_Container.GetContainerNumSlots(0))
      assert.equal(111, C_Container.GetContainerItemID(0, 3))
      assert.equal(0, select("#", C_Container.GetContainerItemID(0, 4)))
      assert.equal(0, C_Container.GetContainerNumSlots(1))
      assert.equal(0, select("#", C_Container.GetContainerItemID(1, 1)))
      assert.equal(4, NUM_BAG_SLOTS)
    end)
  end)

  describe("lookups", function()
    it("GetItemInfoInstant answers for any known item, cached or not; nothing for others", function()
      wow.items[5] = { name = "Bread", icon = 77, cached = false }
      assert.equal(5, (C_Item.GetItemInfoInstant(5)))
      assert.equal(5, (C_Item.GetItemInfoInstant("item:5")))
      assert.equal(77, select(5, C_Item.GetItemInfoInstant(5)))
      assert.equal(0, select("#", C_Item.GetItemInfoInstant(6)))
    end)

    it("GetItemInfoInstant's 4th return is the entry's equipLoc, empty by default (spec 031)", function()
      wow.items[5] = { name = "Bread", icon = 77 }
      wow.items[6] = { name = "Charm", icon = 78, equipLoc = "INVTYPE_TRINKET" }
      assert.equal("", select(4, C_Item.GetItemInfoInstant(5)))
      assert.equal("INVTYPE_TRINKET", select(4, C_Item.GetItemInfoInstant(6)))
      assert.equal(78, select(5, C_Item.GetItemInfoInstant(6)))
    end)

    it("GetInventoryItemID answers from wow.inventory for the player; Reset clears it (spec 031)", function()
      wow.inventory[13] = 5
      assert.equal(5, GetInventoryItemID("player", 13))
      assert.is_nil(GetInventoryItemID("player", 14))
      assert.is_nil(GetInventoryItemID("target", 13))
      assert.equal(1, INVSLOT_FIRST_EQUIPPED)
      assert.equal(19, INVSLOT_LAST_EQUIPPED)
      _G.INVSLOT_LAST_EQUIPPED = 5
      wow.Reset()
      assert.same({}, wow.inventory)
      assert.equal(19, INVSLOT_LAST_EQUIPPED)
    end)

    it("GetSpellIDForSpellIdentifier takes IDs, links and case-insensitive names", function()
      wow.spells[7] = { name = "Renew" }
      wow.spells[3] = { name = "Renew" }
      assert.equal(7, C_Spell.GetSpellIDForSpellIdentifier(7))
      assert.equal(7, C_Spell.GetSpellIDForSpellIdentifier("|cff71d5ff|Hspell:7|h[Renew]|h|r"))
      assert.equal(3, C_Spell.GetSpellIDForSpellIdentifier("rENEW"))
      assert.equal(0, select("#", C_Spell.GetSpellIDForSpellIdentifier("Smite")))
      assert.equal(0, select("#", C_Spell.GetSpellIDForSpellIdentifier(9)))
    end)

    it("IsSpellInSpellBook reads inSpellBook, else known", function()
      wow.spells[1] = { known = true }
      wow.spells[2] = { known = false, inSpellBook = true }
      assert.is_true(C_SpellBook.IsSpellInSpellBook(1))
      assert.is_true(C_SpellBook.IsSpellInSpellBook(2))
      assert.is_false(C_SpellBook.IsSpellInSpellBook(3))
    end)
  end)

  describe("macros", function()
    it("aren't installed by Reset", function()
      for _, name in ipairs({ "CreateMacro", "EditMacro", "GetMacroIndexByName", "GetMacroInfo",
        "GetNumMacros", "PickupMacro", "Constants", "C_Macro", "DeleteMacro" }) do
        assert.is_nil(_G[name], name)
      end
    end)

    it("create sorted by name, return indices, and count account and character macros", function()
      wow.InstallMacros()
      assert.equal(120, Constants.MacroConsts.MAX_ACCOUNT_MACROS)
      assert.equal(30, Constants.MacroConsts.MAX_CHARACTER_MACROS)
      assert.equal(1, CreateMacro("Zed", 1, "/z", nil))
      assert.equal(1, CreateMacro("Abe", 2, "/a"))
      assert.equal(121, CreateMacro("Char", 3, "/c", true))
      assert.same({ 2, 1 }, { GetNumMacros() })
      assert.equal(2, GetMacroIndexByName("Zed"))
      assert.equal(121, GetMacroIndexByName("Char"))
      assert.equal(0, GetMacroIndexByName("None"))
      assert.same({ "Zed", 1, "/z" }, { GetMacroInfo(2) })
      assert.equal(0, select("#", GetMacroInfo(3)))
    end)

    it("EditMacro keeps nil fields, re-sorts and returns the new index", function()
      wow.InstallMacros()
      CreateMacro("Abe", 1, "/a")
      CreateMacro("Bob", 2, "/b")
      assert.equal(1, EditMacro(1, nil, nil, "/new"))
      assert.same({ "Abe", 1, "/new" }, { GetMacroInfo(1) })
      assert.equal(2, EditMacro(1, "Cal"))
      assert.same({ "Cal", 1, "/new" }, { GetMacroInfo(2) })
    end)

    it("a full list refuses a new macro; create and edit are blocked in combat", function()
      wow.InstallMacros()
      wow.FillAccountMacros(120)
      assert.has_error(function() CreateMacro("New", 1, "") end)
      wow.Reset()
      wow.InstallMacros()
      wow.inCombat = true
      assert.is_nil(CreateMacro("New", 1, ""))
      assert.is_nil(EditMacro(1, nil, nil, "x"))
      assert.equal(2, #wow.blocked)
      assert.same({}, wow.macros.account)
      assert.same({}, wow.macroCalls)
    end)

    it("PickupMacro puts the macro on wow.cursor", function()
      wow.InstallMacros()
      CreateMacro("Abe", 1, "/a")
      PickupMacro(1)
      assert.same({ kind = "macro", index = 1, name = "Abe" }, wow.cursor)
      PickupMacro(50)
      assert.is_nil(wow.cursor)
    end)

    it("C_Macro.GetSelectedMacroIcon returns the stored icon, nil for an empty index (spec 009)", function()
      wow.InstallMacros()
      CreateMacro("Abe", 135432, "/a")
      CreateMacro("Char", "Interface\\Icons\\Foo", "/c", true)
      assert.equal(135432, C_Macro.GetSelectedMacroIcon(1))
      assert.equal("Interface\\Icons\\Foo", C_Macro.GetSelectedMacroIcon(121))
      EditMacro(121, nil, 999)
      assert.equal(999, C_Macro.GetSelectedMacroIcon(121))
      assert.is_nil(C_Macro.GetSelectedMacroIcon(2))
      assert.is_nil(C_Macro.GetSelectedMacroIcon(122))
    end)

    it("FillCharacterMacros fills the character list; a full one refuses a new character macro", function()
      wow.InstallMacros()
      wow.FillCharacterMacros(30)
      assert.same({ 0, 30 }, { GetNumMacros() })
      assert.equal("CharFiller01", (GetMacroInfo(121)))
      assert.is_true(wow.macros.character[1].perCharacter)
      assert.has_error(function() CreateMacro("New", 1, "", true) end)
      assert.equal(1, CreateMacro("Acct", 1, ""))
    end)

    it("DeleteMacro removes the macro and records it; refused in combat", function()
      wow.InstallMacros()
      CreateMacro("Abe", 1, "/a")
      CreateMacro("Bob", 2, "/b")
      wow.macroCalls = {}
      _G.DeleteMacro(1)
      assert.same({ "Bob", 2, "/b" }, { GetMacroInfo(1) })
      assert.same({ { kind = "delete", index = 1 } }, wow.macroCalls)
      _G.DeleteMacro(50)
      assert.equal(1, #wow.macroCalls)
      wow.inCombat = true
      _G.DeleteMacro(1)
      assert.equal(1, #wow.macros.account)
      assert.equal(1, #wow.blocked)
    end)

    it("Reset clears bags, macros and the cursor and removes the macro API", function()
      wow.InstallMacros()
      CreateMacro("Abe", 1, "/a")
      PickupMacro(1)
      wow.bags[0] = { size = 1 }
      wow.Reset()
      assert.same({}, wow.bags)
      assert.same({ account = {}, character = {} }, wow.macros)
      assert.same({}, wow.macroCalls)
      assert.is_nil(wow.cursor)
      assert.is_nil(_G.CreateMacro)
      assert.is_nil(_G.Constants)
      assert.is_nil(_G.C_Macro)
      assert.is_nil(_G.DeleteMacro)
    end)
  end)

  it("the export matches the bag, lookup and macro fakes", function()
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
    local function after(text, needle, count)
      local at = text:find(needle, 1, true)
      assert.is_truthy(at, "missing in export: " .. needle)
      return text:sub(at, at + count)
    end
    local docs = "Blizzard_APIDocumentationGenerated/"
    local container = Read(docs .. "ContainerDocumentation.lua")
    local itemID = after(container, 'Name = "GetContainerItemID",', 400)
    has(itemID, "MayReturnNothing = true")
    has(itemID, 'Name = "containerID", Type = "number"')
    has(after(container, 'Name = "GetContainerNumSlots",', 400), 'Name = "numSlots", Type = "number", Nilable = false')
    has(Read("Blizzard_FrameXMLBase/Constants.lua"), "NUM_BAG_SLOTS = Constants.InventoryConstants.NumBagSlots")
    local instant = after(Read(docs .. "ItemDocumentation.lua"), 'Name = "GetItemInfoInstant",', 900)
    has(instant, "MayReturnNothing = true")
    has(instant, 'Name = "itemID", Type = "number"')
    has(instant, 'Name = "icon", Type = "fileID"')
    -- The 4th return is the equip location (spec 031), right before the icon.
    has(instant, 'Name = "itemEquipLoc", Type = "cstring", Nilable = false },\n\t\t\t\t{ Name = "icon"')
    local constants = Read("Blizzard_FrameXMLBase/Constants.lua")
    has(constants, "INVSLOT_HEAD \t\t= 1; INVSLOT_FIRST_EQUIPPED = INVSLOT_HEAD;")
    has(constants, "INVSLOT_LAST_EQUIPPED = INVSLOT_TABARD;")
    local spellID = after(Read(docs .. "SpellDocumentation.lua"), 'Name = "GetSpellIDForSpellIdentifier",', 900)
    has(spellID, "MayReturnNothing = true")
    has(spellID, 'Name = "spellID", Type = "number"')
    has(after(Read(docs .. "SpellBookDocumentation.lua"), 'Name = "IsSpellInSpellBook",', 900),
      'Name = "isInSpellBook", Type = "bool"')
    local consts = Read(docs .. "MacroConstantsDocumentation.lua")
    has(consts, '{ Name = "MAX_ACCOUNT_MACROS", Type = "number", Value = 120 }')
    has(consts, '{ Name = "MAX_CHARACTER_MACROS", Type = "number", Value = 30 }')
    -- How Blizzard's macro UI calls the API (argument order and returned indices).
    local selector = Read("Blizzard_MacroUI/Blizzard_MacroIconSelector.lua")
    has(selector, "local numAccountMacros, numCharacterMacros = GetNumMacros();")
    has(selector, "index = CreateMacro(text, iconTexture, nil, isCharacterMacro) - macroFrame.macroBase;")
    has(selector, "index = EditMacro(actualIndex, text, iconTexture) - macroFrame.macroBase;")
    local ui = Read("Blizzard_MacroUI/Blizzard_MacroUI.lua")
    has(ui, "self.macroBase = Constants.MacroConsts.MAX_ACCOUNT_MACROS;")
    has(ui, "EditMacro(actualIndex, nil, nil, MacroFrameText:GetText());")
    has(ui, "local name, texture, body = GetMacroInfo(actualIndex);")
    has(ui, "PickupMacro(actualIndex);")
    -- Spec 009: C_Macro.GetSelectedMacroIcon (the macro's chosen icon) and DeleteMacro.
    local uiMacros = Read(docs .. "UIMacrosDocumentation.lua")
    has(uiMacros, 'Namespace = "C_Macro"')
    local selected = after(uiMacros, 'Name = "GetSelectedMacroIcon",', 400)
    has(selected, 'Name = "macroId", Type = "luaIndex", Nilable = false')
    has(selected, 'Name = "textureNum", Type = "fileID", Nilable = false')
    has(selector, "C_Macro.GetSelectedMacroIcon(")
    has(ui, "DeleteMacro(actualIndex);")
    -- /click passes the button name and an optional mouse button; down defaults to false.
    has(Read("Blizzard_ChatFrameBase/Shared/SlashCommands.lua"), "button:Click(mouseButton, down)")
  end)
end)

describe("wow_stubs picker data (spec 011 T8)", function()
  before_each(function() wow.Reset() end)

  it("C_Container.GetContainerItemInfo reads wow.bags and wow.items; nothing for empty slots", function()
    wow.items[5] = { name = "Bread", icon = 77 }
    wow.bags[0] = { size = 3, 5, stacks = { 4 } }
    local info = C_Container.GetContainerItemInfo(0, 1)
    assert.equal(5, info.itemID)
    assert.equal(4, info.stackCount)
    assert.equal(77, info.iconFileID)
    assert.equal("Bread", info.itemName)
    assert.equal(0, select("#", C_Container.GetContainerItemInfo(0, 2)))
    assert.equal(0, select("#", C_Container.GetContainerItemInfo(3, 1)))
    wow.items[5].cached = false
    assert.is_nil(C_Container.GetContainerItemInfo(0, 1).itemName)
    wow.bags[0].stacks = nil
    assert.equal(1, C_Container.GetContainerItemInfo(0, 1).stackCount)
  end)

  it("C_Item.GetItemSpell answers for cached items with a use effect only", function()
    wow.items[5] = { name = "Potion", spell = "Heal" }
    wow.items[6] = { name = "Rock" }
    assert.equal("Heal", (C_Item.GetItemSpell(5)))
    assert.equal("number", type(select(2, C_Item.GetItemSpell(5))))
    assert.equal(0, select("#", C_Item.GetItemSpell(6)))
    assert.equal(0, select("#", C_Item.GetItemSpell(7)))
    wow.items[5].cached = false
    assert.equal(0, select("#", C_Item.GetItemSpell(5)))
  end)

  it("C_SpellBook skill lines and items follow wow.spellbook with running slot offsets", function()
    wow.spellbook.lines = {
      { name = "A", items = { { spellID = 1, name = "One" }, { spellID = 2, name = "Two", isPassive = true } } },
      { name = "B", shouldHide = true, items = { { spellID = 3, name = "Three", itemType = "flyout" } } },
    }
    assert.equal(2, C_SpellBook.GetNumSpellBookSkillLines())
    local a, b = C_SpellBook.GetSpellBookSkillLineInfo(1), C_SpellBook.GetSpellBookSkillLineInfo(2)
    assert.same({ 0, 2, false }, { a.itemIndexOffset, a.numSpellBookItems, a.shouldHide })
    assert.same({ 2, 1, true }, { b.itemIndexOffset, b.numSpellBookItems, b.shouldHide })
    assert.equal(0, select("#", C_SpellBook.GetSpellBookSkillLineInfo(3)))
    local two = C_SpellBook.GetSpellBookItemInfo(2, 0)
    assert.same({ 2, true, false, 1, 1 },
      { two.spellID, two.isPassive, two.isOffSpec, two.itemType, two.skillLineIndex })
    local flyout = C_SpellBook.GetSpellBookItemInfo(3, 0)
    assert.equal(4, flyout.itemType)
    assert.is_nil(flyout.spellID) -- "May be nil if item is not a spell"
    assert.equal(0, select("#", C_SpellBook.GetSpellBookItemInfo(1, 1))) -- pet bank
    assert.equal(0, select("#", C_SpellBook.GetSpellBookItemInfo(9, 0)))
  end)

  it("Reset clears the spell book", function()
    wow.spellbook.lines = { { items = {} } }
    wow.Reset()
    assert.same({}, wow.spellbook.lines)
  end)

  it("InstallGamepadUI's Enum has the spell book names the picker reads", function()
    wow.InstallGamepadUI()
    assert.equal(0, _G.Enum.SpellBookSpellBank.Player)
    assert.equal(1, _G.Enum.SpellBookSpellBank.Pet)
    assert.equal(1, _G.Enum.SpellBookItemType.Spell)
    assert.equal(4, _G.Enum.SpellBookItemType.Flyout)
  end)

  it("the export matches the picker fakes", function()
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
    local function after(text, needle, count)
      local at = text:find(needle, 1, true)
      assert.is_truthy(at, "missing in export: " .. needle)
      return text:sub(at, at + count)
    end
    local docs = "Blizzard_APIDocumentationGenerated/"
    -- ContainerDocumentation.lua: GetContainerItemInfo(containerIndex, slotIndex) -> ContainerItemInfo.
    local container = Read(docs .. "ContainerDocumentation.lua")
    has(container, 'Namespace = "C_Container"')
    local info = after(container, 'Name = "GetContainerItemInfo",', 600)
    has(info, "MayReturnNothing = true")
    has(info, 'Name = "containerIndex"')
    has(info, 'Name = "slotIndex"')
    local struct = after(container, 'Name = "ContainerItemInfo",', 1800)
    for _, field in ipairs({ "iconFileID", "stackCount", "itemID", "itemName", "hyperlink" }) do
      has(struct, 'Name = "' .. field .. '"')
    end
    -- ItemDocumentation.lua: GetItemSpell(itemInfo) -> spellName, spellID (MayReturnNothing) and the
    -- events the editor listens to.
    local item = Read(docs .. "ItemDocumentation.lua")
    has(item, 'Namespace = "C_Item"')
    local spell = after(item, 'Name = "GetItemSpell",', 700)
    has(spell, "MayReturnNothing = true")
    has(spell, 'Name = "spellName"')
    has(spell, 'Name = "spellID"')
    has(item, 'LiteralName = "GET_ITEM_INFO_RECEIVED"')
    has(item, 'LiteralName = "ITEM_DATA_LOAD_RESULT"')
    -- SpellBookDocumentation.lua: skill lines, items, SPELLS_CHANGED.
    local book = Read(docs .. "SpellBookDocumentation.lua")
    has(book, 'Namespace = "C_SpellBook"')
    has(book, 'LiteralName = "SPELLS_CHANGED"')
    has(after(book, 'Name = "GetNumSpellBookSkillLines",', 300), 'Name = "numSpellBookSkillLines"')
    local line = after(book, 'Name = "GetSpellBookSkillLineInfo",', 500)
    has(line, "MayReturnNothing = true")
    has(line, 'Name = "skillLineIndex"')
    local item1 = after(book, 'Name = "GetSpellBookItemInfo",', 700)
    has(item1, "MayReturnNothing = true")
    has(item1, 'Name = "spellBookItemSlotIndex"')
    has(item1, 'Name = "spellBookItemSpellBank"')
    local lineInfo = after(book, 'Name = "SpellBookSkillLineInfo",', 1800)
    for _, field in ipairs({ "itemIndexOffset", "numSpellBookItems", "shouldHide", "offSpecID" }) do
      has(lineInfo, 'Name = "' .. field .. '"')
    end
    local itemInfo = after(book, 'Name = "SpellBookItemInfo",', 2600)
    has(itemInfo, 'Name = "spellID", Type = "number", Nilable = true')
    for _, field in ipairs({ "itemType", "name", "iconID", "isPassive", "isOffSpec" }) do
      has(itemInfo, 'Name = "' .. field .. '"')
    end
    -- SpellBookConstantsDocumentation.lua: the Enum values the stub installs.
    local consts = Read(docs .. "SpellBookConstantsDocumentation.lua")
    has(consts, '{ Name = "Player", Type = "SpellBookSpellBank", EnumValue = 0 }')
    has(consts, '{ Name = "Pet", Type = "SpellBookSpellBank", EnumValue = 1 }')
    has(consts, '{ Name = "Spell", Type = "SpellBookItemType", EnumValue = 1 }')
    has(consts, '{ Name = "FutureSpell", Type = "SpellBookItemType", EnumValue = 2 }')
    has(consts, '{ Name = "Flyout", Type = "SpellBookItemType", EnumValue = 4 }')
  end)
end)

describe("wow_stubs class and forms (spec 044 T2)", function()
  before_each(function() wow.Reset() end)

  it("has no class and no forms by default, and answers for the player only", function()
    assert.equal(0, select("#", _G.UnitClass("player")))
    assert.equal(0, _G.GetNumShapeshiftForms())
    assert.equal(0, select("#", _G.GetShapeshiftFormInfo(1)))
    wow.playerClass, wow.forms, wow.activeForm = "DRUID", { 5487, 768 }, 2
    assert.same({ "Class DRUID", "DRUID", 1 }, { _G.UnitClass("player") })
    assert.equal(0, select("#", _G.UnitClass("target")))
    assert.equal(2, _G.GetNumShapeshiftForms())
    assert.same({ 134400, false, true, 5487 }, { _G.GetShapeshiftFormInfo(1) })
    assert.same({ 134400, true, true, 768 }, { _G.GetShapeshiftFormInfo(2) })
  end)

  it("matches the export", function()
    if not wow.HasBlizzardUI() then return pending(wow.BLIZZARD_UI_MISSING) end
    local function Has(file, ...)
      local f = assert(io.open(wow.BlizzardUIPath() .. "/" .. file, "r"))
      local text = f:read("*a")
      f:close()
      for _, needle in ipairs({ ... }) do assert.is_truthy(text:find(needle, 1, true), needle) end
    end
    Has("Blizzard_ActionBar/Shared/StanceBar.lua", "local numForms = GetNumShapeshiftForms();",
      "texture, isActive, isCastable, button.spellID = GetShapeshiftFormInfo(i);")
    Has("Blizzard_APIDocumentationGenerated/UnitDocumentation.lua", 'Name = "UnitClass"', 'Name = "classFilename"')
    Has("Blizzard_APIDocumentationGenerated/SpellBookDocumentation.lua", 'LiteralName = "UPDATE_SHAPESHIFT_FORMS"')
  end)
end)

describe("wow_stubs Place on action bar and Edit rings (spec 011 T10)", function()
  before_each(function() wow.Reset() end)

  describe("HideUIPanel", function()
    it("hides a shown frame, records the call; nothing for nil or hidden frames", function()
      local frame = _G.CreateFrame("Frame")
      _G.HideUIPanel(nil)
      assert.same({}, wow.uiPanelCalls)
      _G.HideUIPanel(frame)
      assert.is_false(frame:IsShown())
      assert.is_true(wow.uiPanelCalls[1].hidden)
      _G.HideUIPanel(frame)
      assert.is_false(wow.uiPanelCalls[2].hidden)
    end)

    it("does nothing from insecure code in combat", function()
      local frame = _G.CreateFrame("Frame")
      wow.inCombat = true
      _G.HideUIPanel(frame)
      assert.is_true(frame:IsShown())
      assert.is_true(wow.uiPanelCalls[1].inCombat)
      assert.is_false(wow.uiPanelCalls[1].hidden)
    end)
  end)

  describe("Settings additions", function()
    it("CreateSettingsButtonInitializer asserts addSearchTags isn't nil and adds tags only for true", function()
      wow.InstallSettings()
      local click = spy.new(function() end)
      assert.has_error(function() _G.CreateSettingsButtonInitializer("N", "B", click, "T") end)
      local off = _G.CreateSettingsButtonInitializer("N", "B", click, "T", false)
      assert.same({}, off.searchTags)
      local on = _G.CreateSettingsButtonInitializer("N", "B", click, "T", true)
      assert.same({ "N", "B" }, on.searchTags)
      assert.equal("button", off.kind)
      assert.equal("N", off:GetName())
      assert.equal("T", off:GetTooltip())
      assert.equal("B", off.data.buttonText)
      off.Click()
      assert.spy(click).was.called(1)
    end)

    it("SettingsPanel is a hidden HIGH frame whose OnHide is counted", function()
      assert.is_nil(_G.SettingsPanel)
      wow.InstallSettings()
      local panel = _G.SettingsPanel
      assert.is_false(panel:IsShown())
      assert.equal("HIGH", panel:GetFrameStrata())
      panel:Show()
      _G.HideUIPanel(panel)
      assert.equal(1, wow.settingsPanelHides)
      assert.is_false(panel:HasUnappliedSettings())
      panel.unapplied = true
      assert.is_true(panel:HasUnappliedSettings())
    end)

    it("SettingsPanel's tabs are a radio group starting on GameTab, with a hidden InputBlocker", function()
      wow.InstallSettings()
      local panel = _G.SettingsPanel
      local function Selected() return { panel.GameTab:IsSelected(), panel.AddOnsTab:IsSelected() } end
      assert.same({ true, false }, Selected())
      assert.is_false(panel.InputBlocker:IsShown())
      panel.AddOnsTab:Click()
      assert.same({ false, true }, Selected())
      panel.AddOnsTab:Click() -- already selected: stays so
      assert.same({ false, true }, Selected())
      panel.GameTab:Click()
      assert.same({ true, false }, Selected())
      assert.same({ "AddOnsTab", "AddOnsTab", "GameTab" }, panel.clicks)
      assert.equal(3, panel.insecureClicks)
    end)

    it("ReleaseKey delivers only the up click, and only to a button registered for it", function()
      local clicks = {}
      local up = _G.CreateFrame("Button", "StubUpButton")
      up:RegisterForClicks("AnyDown", "AnyUp")
      up:SetScript("OnClick", function(_, _, down) clicks[#clicks + 1] = down end)
      local downOnly = _G.CreateFrame("Button", "StubDownButton")
      downOnly:RegisterForClicks("AnyDown")
      downOnly:SetScript("OnClick", function(_, _, down) clicks[#clicks + 1] = "x" .. tostring(down) end)
      local owner = _G.CreateFrame("Frame")
      assert.is_false(wow.ReleaseKey("PAD2"))
      _G.SetOverrideBindingClick(owner, true, "PAD2", "StubUpButton")
      _G.SetOverrideBindingClick(owner, true, "PAD3", "StubDownButton")
      assert.is_true(wow.ReleaseKey("PAD2"))
      assert.is_true(wow.ReleaseKey("PAD3"))
      assert.same({ false }, clicks)
    end)
  end)

  describe("against Blizzard's export", function()
    local function Read(path)
      local f = assert(io.open(wow.BlizzardUIPath() .. "/" .. path, "r"))
      local text = f:read("*a")
      f:close()
      return text
    end

    local function has(text, needle, what)
      assert.is_truthy(text:find(needle, 1, true), "missing in export: " .. (what or needle))
    end

    it("CreateSettingsButtonInitializer, its addSearchTags assert and the button's OnClick", function()
      if not wow.HasBlizzardUI() then pending(wow.BLIZZARD_UI_MISSING) end
      local controls = Read("Blizzard_Settings_Shared/Blizzard_SettingControls.lua")
      has(controls, "function CreateSettingsButtonInitializer(name, buttonText, buttonClick, tooltip, addSearchTags")
      has(controls, "assert(addSearchTags ~= nil)")
      has(controls, 'self.Button:SetScript("OnClick", self.data.buttonClick)')
    end)

    it("SettingsPanel: a hidden HIGH frame whose OnHide saves bindings; HideUIPanel's combat and area rules", function()
      if not wow.HasBlizzardUI() then pending(wow.BLIZZARD_UI_MISSING) end
      local xml = Read("Blizzard_Settings_Shared/Blizzard_SettingsPanel.xml")
      has(xml, '<Frame name="SettingsPanel"')
      has(xml, 'hidden="true"')
      has(xml, 'frameStrata="HIGH"')
      local panel = Read("Blizzard_Settings_Shared/Blizzard_SettingsPanel.lua")
      local onHide = panel:match("function SettingsPanelMixin:OnHide%(%)(.-)\nend")
      has(onHide, "SaveBindings(bindingSet)")
      has(panel, "function SettingsPanelMixin:HasUnappliedSettings()")
      local close = panel:match("function SettingsPanelMixin:Close%(skipTransitionBackToOpeningPanel%)(.-)\nend")
      has(close, "if self:HasUnappliedSettings() then")
      local manager = Read("Blizzard_UIParentPanelManager/Shared/UIParentPanelManager.lua")
      local hide = manager:match("function HideUIPanel%(frame, skipSetPoint, skipShownCheck%)(.-)\nend")
      has(hide, "if ( not skipShownCheck and not frame:IsShown() ) then")
      has(hide, "if ( not CheckProtectedFunctionsAllowed() ) then")
      has(hide, 'not GetUIPanelAttribute(frame, "area")')
      has(manager, "if ( InCombatLockdown() and not issecure() ) then")
      -- SettingsPanel isn't a UI panel with an area, so HideUIPanel just hides it.
      local windows = Read("Blizzard_UIParentPanelManager/Mainline/UIPanelWindows.lua")
      assert.is_nil(windows:find("SettingsPanel", 1, true))
    end)

    it("SettingsPanel: two radio-group tabs, and an InputBlocker shown while a key is awaited", function()
      if not wow.HasBlizzardUI() then pending(wow.BLIZZARD_UI_MISSING) end
      local xml = Read("Blizzard_Settings_Shared/Blizzard_SettingsPanel.xml")
      has(xml, '<Button parentKey="GameTab" inherits="MinimalTabTemplate">')
      has(xml, '<Button parentKey="AddOnsTab" inherits="MinimalTabTemplate">')
      has(xml, '<Frame parentKey="InputBlocker" setAllPoints="true" hidden="true">')
      local panel = Read("Blizzard_Settings_Shared/Blizzard_SettingsPanel.lua")
      has(panel, "self.tabsGroup = CreateRadioButtonGroup()")
      has(panel, "self.tabsGroup:AddButtons({self.GameTab, self.AddOnsTab})")
      has(panel, "self.tabsGroup:SelectAtIndex(1)")
      has(panel, '"KeybindListener.StartedListening", self.OnKeybindStartedListening, self)')
      has(panel, '"KeybindListener.StoppedListening", self.OnKeybindStoppedListening, self)')
      local started = panel:match("function SettingsPanelMixin:OnKeybindStartedListening%(.-%)(.-)\nend")
      has(started, "self.InputBlocker:Show()")
      local stopped = panel:match("function SettingsPanelMixin:OnKeybindStoppedListening%(.-%)(.-)\nend")
      has(stopped, "self.InputBlocker:Hide()")
      has(Read("Blizzard_SharedXML/Shared/Tabs/MinimalTab.xml"),
        '<Button name="MinimalTabTemplate" inherits="SelectableButtonTemplate"')
      has(Read("Blizzard_SharedXML/SelectableButton.lua"), "function SelectableButtonMixin:IsSelected()")
      local group = Read("Blizzard_SharedXML/ButtonGroup.lua")
      has(group, "return not (not newSelected and #self:GetSelectedButtons() == 1)")
    end)
  end)
end)

describe("wow_stubs window templates (spec 013 T1)", function()
  before_each(function() wow.Reset() end)

  local function Read(file)
    local f = assert(io.open(wow.BlizzardUIPath() .. "/" .. file, "r"))
    local text = f:read("*a")
    f:close()
    return text
  end
  local function has(text, needle)
    assert.is_truthy(text:find(needle, 1, true), "missing in export: " .. needle)
  end
  local function after(text, needle, count)
    local at = text:find(needle, 1, true)
    assert.is_truthy(at, "missing in export: " .. needle)
    return text:sub(at, at + count)
  end

  it("ButtonFrameTemplate has the named children and art of the XML", function()
    local f = _G.CreateFrame("Frame", "SofaboundStubWindow", _G.UIParent, "ButtonFrameTemplate")
    assert.equal("ButtonFrameTemplate", f.template)
    assert.equal(_G.SofaboundStubWindowCloseButton, f.CloseButton)
    assert.equal("Button", f.CloseButton:GetObjectType())
    assert.equal(f, f.CloseButton:GetParent())
    assert.equal(_G.SofaboundStubWindowInset, f.Inset)
    assert.equal(_G.SofaboundStubWindowBg, f.Bg)
    assert.equal("Interface\\FrameGeneral\\UI-Background-Rock", f.Bg:GetTexture())
    assert.equal(_G.SofaboundStubWindowTitleText, f.TitleContainer.TitleText)
    assert.equal("GameFontNormal", f.TitleContainer.TitleText.template)
    assert.equal(_G.SofaboundStubWindowPortrait, f.PortraitContainer.portrait)
    assert.equal(f.PortraitContainer.portrait, f:GetPortrait())
    -- Focus children start hidden, like the XML.
    for _, key in ipairs({ "FrameGlow", "LeftJumpHint", "RightJumpHint", "FocusJumpHint" }) do
      assert.is_false(f[key]:IsShown(), key)
    end
    assert.equal("PortraitFrameTemplate", f.layoutType)
    assert.same({ 338, 424 }, { f:GetSize() })
    -- The Inset fills the content area: TOPLEFT 4,-60 / BOTTOMRIGHT -6,26.
    assert.same({ "TOPLEFT", f, "TOPLEFT", 4, -60 }, { f.Inset:GetPoint(1) })
    assert.same({ "BOTTOMRIGHT", f, "BOTTOMRIGHT", -6, 26 }, { f.Inset:GetPoint(2) })
    assert.is_false(f.protected == true)
    -- Spec 024: the border is at NineSlicePanelTemplate's own level, whatever the window's; the Inset and
    -- its border (both useParentLevel) at the window's.
    assert.equal(f, f.NineSlice:GetParent())
    assert.equal(500, f.NineSlice:GetFrameLevel())
    assert.not_equal(500, f:GetFrameLevel())
    assert.equal(f:GetFrameLevel(), f.Inset:GetFrameLevel())
    assert.equal(f:GetFrameLevel(), f.Inset.NineSlice:GetFrameLevel())
  end)

  it("an unnamed ButtonFrameTemplate frame has unnamed children", function()
    local f = _G.CreateFrame("Frame", nil, nil, "ButtonFrameTemplate")
    assert.is_nil(f.CloseButton:GetName())
    assert.is_nil(f.Inset:GetName())
    assert.is_nil(f.TitleContainer.TitleText:GetName())
  end)

  it("SetTitle sets TitleText; SetPortraitToAsset sets the portrait texture", function()
    local f = _G.CreateFrame("Frame", nil, nil, "ButtonFrameTemplate")
    assert.equal("", f:GetTitleText():GetText())
    f:SetTitle("Hello")
    assert.equal("Hello", f.TitleContainer.TitleText:GetText())
    f:SetPortraitToAsset(1234)
    assert.equal(1234, f.PortraitContainer.portrait:GetTexture())
  end)

  it("the template's close button: Camelot size and anchor, red exit art, OnClick hides via HideUIPanel", function()
    local f = _G.CreateFrame("Frame", nil, _G.UIParent, "ButtonFrameTemplate")
    local close = f.CloseButton
    assert.same({ 28, 28 }, { close:GetSize() })
    assert.equal(1, close:GetNumPoints())
    assert.same({ "TOPRIGHT", f, "TOPRIGHT", 0, 3 }, { close:GetPoint(1) })
    assert.equal(510, close:GetFrameLevel())
    assert.equal("RedButton-Exit", close.art.normal)
    close:Click()
    assert.equal(1, #wow.uiPanelCalls)
    assert.equal(f, wow.uiPanelCalls[1].frame)
    assert.is_false(f:IsShown())
  end)

  it("the close button's OnClick asks the parent's onCloseCallback first", function()
    local f = _G.CreateFrame("Frame", nil, _G.UIParent, "ButtonFrameTemplate")
    f.onCloseCallback = function() return false end
    f.CloseButton:Click()
    assert.same({}, wow.uiPanelCalls)
    assert.is_true(f:IsShown())
  end)

  it("UIPanelCloseButton alone: 24x24, Button only, same OnClick", function()
    local parent = _G.CreateFrame("Frame", nil, _G.UIParent)
    local b = _G.CreateFrame("Button", "SofaboundStubClose", parent, "UIPanelCloseButton")
    assert.same({ 24, 24 }, { b:GetSize() })
    assert.equal("RedButton-Exit-Disabled", b.art.disabled)
    b:Click()
    assert.equal(parent, wow.uiPanelCalls[1].frame)
    assert.has_error(function() _G.CreateFrame("Frame", nil, nil, "UIPanelCloseButton") end)
  end)

  it("InsetFrameTemplate: marble Bg filling it, a NineSlice child, the parent's frame level", function()
    local parent = _G.CreateFrame("Frame")
    parent:SetFrameLevel(7)
    local inset = _G.CreateFrame("Frame", nil, parent, "InsetFrameTemplate")
    assert.equal("Interface\\FrameGeneral\\UI-Background-Marble", inset.Bg:GetTexture())
    assert.equal(inset, inset.Bg.allPoints)
    assert.equal("BACKGROUND", inset.Bg.layer)
    assert.is_table(inset.NineSlice)
    assert.equal(7, inset:GetFrameLevel())
    assert.equal("InsetFrameTemplate", inset.layoutType)
    -- Its border uses its level (useParentLevel), not the window border's 500 (spec 024).
    assert.equal(inset, inset.NineSlice:GetParent())
    assert.is_true(inset.NineSlice.useParentLevel)
    assert.equal(7, inset.NineSlice:GetFrameLevel())
    -- A plain child frame is still its parent's level + 1.
    assert.equal(8, _G.CreateFrame("Frame", nil, inset):GetFrameLevel())
  end)

  it("wow.missingTemplates makes a known template raise, alone and in a comma list; Reset clears it", function()
    wow.missingTemplates.ButtonFrameTemplate = true
    local before = #wow.frames
    assert.has_error(function()
      _G.CreateFrame("Frame", "SofaboundStubGone", nil, "ButtonFrameTemplate")
    end, "CreateFrame: Couldn't find inherited node \"ButtonFrameTemplate\"")
    assert.has_error(function()
      _G.CreateFrame("Frame", nil, nil, "SecureFrameTemplate, ButtonFrameTemplate")
    end)
    assert.equal(before, #wow.frames)
    assert.is_nil(_G.SofaboundStubGone)
    assert.is_not_nil(_G.CreateFrame("Frame", nil, nil, "InsetFrameTemplate"))
    wow.Reset()
    assert.same({}, wow.missingTemplates)
    assert.is_not_nil(_G.CreateFrame("Frame", nil, nil, "ButtonFrameTemplate"))
  end)

  it("wow.templateOmits removes keys after the template applies; Reset clears it", function()
    wow.templateOmits.ButtonFrameTemplate = { SetPortraitToAsset = true, CloseButton = true }
    local f = _G.CreateFrame("Frame", nil, nil, "ButtonFrameTemplate")
    assert.is_nil(f.SetPortraitToAsset)
    assert.is_nil(f.CloseButton)
    assert.is_function(f.SetTitle)
    wow.Reset()
    assert.same({}, wow.templateOmits)
    assert.is_function(_G.CreateFrame("Frame", nil, nil, "ButtonFrameTemplate").SetPortraitToAsset)
  end)

  it("UIPanelButtonTemplate: Button only, 40x22, Left/Middle/Right art, Text, disabled art swap", function()
    local b = _G.CreateFrame("Button", "SofaboundStubPanelButton", _G.UIParent, "UIPanelButtonTemplate")
    assert.same({ 40, 22 }, { b:GetSize() })
    assert.equal(_G.SofaboundStubPanelButtonText, b.Text)
    assert.equal(b.Text, b:GetFontString())
    assert.equal("Interface\\Buttons\\UI-Panel-Button-Up", b.Left:GetTexture())
    assert.equal("Interface\\Buttons\\UI-Panel-Button-Up", b.Middle:GetTexture())
    b:SetText("Hello")
    assert.equal("Hello", b.Text:GetText())
    assert.equal("Hello", b:GetText())
    b:SetEnabled(false)
    assert.is_false(b:IsEnabled())
    assert.equal("Interface\\Buttons\\UI-Panel-Button-Disabled", b.Right:GetTexture())
    local clicks = 0
    b:SetScript("OnClick", function() clicks = clicks + 1 end)
    b:Click()
    assert.equal(0, clicks)
    b:SetEnabled(true)
    assert.equal("Interface\\Buttons\\UI-Panel-Button-Up", b.Right:GetTexture())
    b:Click()
    assert.equal(1, clicks)
    assert.is_nil(b.protected)
    assert.has_error(function() _G.CreateFrame("Frame", nil, nil, "UIPanelButtonTemplate") end)
    local d = _G.CreateFrame("Button", nil, nil, "UIPanelButtonTemplate")
    d:SetEnabled(false)
    d:SetEnabled(true)
    assert.equal("Interface\\Buttons\\UI-Panel-Button-Up", d.Left:GetTexture())
  end)

  it("the export has UIPanelButtonTemplate as the fake models it", function()
    if not wow.HasBlizzardUI() then pending(wow.BLIZZARD_UI_MISSING) end
    local secure = Read("Blizzard_SharedXML/SecureUIPanelTemplates.xml")
    local base = after(secure, '<Button name="UIPanelButtonNoTooltipTemplate"', 2400)
    has(base, '<Size x="40" y="22"/>')
    has(base, '<Texture parentKey="Left" file="Interface\\Buttons\\UI-Panel-Button-Up">')
    has(base, '<ButtonText name="$parentText" parentKey="Text"/>')
    has(base, '<OnLoad function="UIPanelButton_OnLoad"/>')
    has(base, '<OnDisable function="UIPanelButton_OnDisable"/>')
    has(base, '<DisabledFont style="GameFontDisable"/>')
    local shared = Read("Blizzard_SharedXML/Mainline/SharedUIPanelTemplates.xml")
    has(after(shared, '<Button name="UIPanelButtonTemplate"', 300),
      'inherits="UIPanelButtonNoTooltipTemplate" mixin="UIPanelButtonMixin"')
  end)

  it("LockHighlight / UnlockHighlight on any frame record only the lock (spec 024 T3)", function()
    local b = _G.CreateFrame("Button", nil, _G.UIParent, "UIPanelButtonTemplate")
    local ran = {}
    for _, name in ipairs({ "OnEnter", "OnLeave", "OnEnable", "OnDisable", "OnShow", "OnHide", "OnClick" }) do
      local real = b.scripts[name]
      b.scripts[name] = function(...)
        ran[#ran + 1] = name
        if real then return real(...) end
      end
    end
    assert.is_nil(b.highlightLocked)
    b:LockHighlight()
    assert.is_true(b.highlightLocked)
    assert.equal(1, b.lockHighlightCalls)
    assert.is_true(b:IsEnabled())
    b:SetEnabled(false)
    b:LockHighlight()
    assert.is_false(b:IsEnabled()) -- doesn't enable a disabled button
    assert.equal(2, b.lockHighlightCalls)
    b:UnlockHighlight()
    assert.is_false(b.highlightLocked)
    assert.equal(1, b.unlockHighlightCalls)
    assert.is_false(b:IsEnabled())
    assert.same({ "OnDisable" }, ran) -- only SetEnabled ran a script
    assert.is_nil(b.templateEnters)
    -- The template's own mouse scripts only count their runs, separately from the lock.
    b.scripts.OnEnter(b)
    b.scripts.OnLeave(b)
    assert.equal(1, b.templateEnters)
    assert.equal(1, b.templateLeaves)
    assert.is_false(b.highlightLocked)
    -- Plain frames have them too (they're Frame methods in the API docs).
    local f = _G.CreateFrame("Frame")
    f:LockHighlight()
    assert.is_true(f.highlightLocked)
  end)

  it("the export has LockHighlight / UnlockHighlight as Frame methods, and the template's mouse scripts", function()
    if not wow.HasBlizzardUI() then pending(wow.BLIZZARD_UI_MISSING) end
    local docs = Read("Blizzard_APIDocumentationGenerated/SimpleFrameAPIDocumentation.lua")
    for _, name in ipairs({ "LockHighlight", "UnlockHighlight" }) do
      local entry = after(docs, 'Name = "' .. name .. '"', 200)
      has(entry, 'Type = "Function"')
      -- No arguments, no returns and not protected: the entry ends before the next one starts.
      local own = entry:match("^(.-)\n%s*},%s*\n%s*{") or entry
      assert.is_nil(own:find("IsProtectedFunction", 1, true), name)
      assert.is_nil(own:find("Returns", 1, true), name)
      assert.is_truthy(own:find("Arguments =%s*{%s*}"), name)
    end
    local shared = Read("Blizzard_SharedXML/Mainline/SharedUIPanelTemplates.xml")
    local template = after(shared, '<Button name="UIPanelButtonTemplate"', 300)
    has(template, '<OnEnter method="OnEnter"/>')
    has(template, '<OnLeave method="OnLeave"/>')
    local secure = Read("Blizzard_SharedXML/SecureUIPanelTemplates.xml")
    has(after(secure, '<Button name="UIPanelButtonNoTooltipTemplate"', 2400),
      '<HighlightTexture inherits="UIPanelButtonHighlightTexture"/>')
  end)

  it("PanelTopTabButtonTemplate: Button only, joins parent.Tabs, both art sets shown, resizes on show", function()
    local parent = _G.CreateFrame("Frame", nil, _G.UIParent)
    parent:Hide()
    parent.tabPadding, parent.minTabWidth, parent.maxTabWidth = 4, 30, 100
    local tab = _G.CreateFrame("Button", "SofaboundStubTopTab", parent, "PanelTopTabButtonTemplate")
    local other = _G.CreateFrame("Button", nil, parent, "PanelTopTabButtonTemplate")
    assert.same({ tab, other }, parent.Tabs)
    assert.same({ 10, 32 }, { tab:GetSize() })
    assert.is_true(tab.isTopTab)
    assert.is_true(tab:IsEventRegistered("DISPLAY_SIZE_CHANGED"))
    assert.equal(parent.frameLevel + 1 + 4, tab.frameLevel)
    assert.equal(_G.SofaboundStubTopTabText, tab.Text)
    assert.equal(tab.Text, tab:GetFontString())
    for _, key in ipairs({ "LeftActive", "MiddleActive", "RightActive", "Left", "Middle", "Right" }) do
      assert.is_true(tab[key]:IsShown(), key)
    end
    assert.equal("uiframe-activetab-left", tab.LeftActive:GetAtlas())
    assert.equal("uiframe-tab-right", tab.Right:GetAtlas())
    assert.equal("HIGHLIGHT", tab.MiddleHighlight.layer)
    assert.equal("ADD", tab.MiddleHighlight.blendMode)
    tab:SetText("Spells")
    parent:Show() -- OnShow: PanelTemplates_TabResize with the parent's fields
    assert.same({ padding = 4, minWidth = 30, maxWidth = 100 }, tab.resizedWith)
    assert.equal(6 * 6 + 20 + 4, tab:GetWidth())
    tab:SetText("A very long tab name that is cut")
    tab:Hide()
    tab:Show()
    assert.equal(100, tab:GetWidth())
    assert.has_error(function() _G.CreateFrame("Frame", nil, nil, "PanelTopTabButtonTemplate") end)
  end)

  it("InputBoxTemplate: EditBox only, border art, ChatFontNormal, and its default scripts", function()
    local box = _G.CreateFrame("EditBox", nil, _G.UIParent, "InputBoxTemplate")
    assert.is_true(box:IsMouseEnabled())
    assert.equal("ChatFontNormal", box.fontObject)
    box:SetText("hi") -- the template's font means the box can hold text
    assert.equal("common-search-border-left", box.Left:GetAtlas())
    assert.equal("common-search-border-middle", box.Middle:GetAtlas())
    assert.same({ 8, 20 }, { box.Right:GetSize() })
    assert.is_nil(box.scripts.OnEnterPressed)
    assert.is_nil(box.scripts.OnTextChanged)
    box:SetFocus()
    assert.same({ 0, -1 }, box.highlight)
    box:ClearFocus()
    assert.same({ 0, 0 }, box.highlight)
    box:SetFocus()
    box.scripts.OnEscapePressed(box)
    assert.is_false(box:HasFocus())
    local nextBox = _G.CreateFrame("EditBox", nil, _G.UIParent, "InputBoxTemplate")
    box.nextEditBox = nextBox
    box.scripts.OnTabPressed(box)
    assert.is_true(nextBox.focused)
    assert.has_error(function() _G.CreateFrame("Button", nil, nil, "InputBoxTemplate") end)
  end)

  it("a frame's level is its parent's plus one, and SetPoint replaces a same-named point", function()
    local parent = _G.CreateFrame("Frame", nil, _G.UIParent)
    parent:SetFrameLevel(7)
    assert.equal(8, _G.CreateFrame("Frame", nil, parent):GetFrameLevel())
    local f = _G.CreateFrame("Frame", nil, parent)
    f:SetPoint("CENTER", 0, 2)
    f:SetPoint("TOPLEFT", 1, 1)
    f:SetPoint("CENTER", 3, 4)
    assert.equal(2, f:GetNumPoints())
    assert.equal(3, f.points[1][4])
    assert.equal(4, f.points[1][5])
  end)

  it("the export has PanelTopTabButtonTemplate and InputBoxTemplate as the fakes model them", function()
    if not wow.HasBlizzardUI() then pending(wow.BLIZZARD_UI_MISSING) end
    local xml = Read("Blizzard_SharedXML/Mainline/SharedUIPanelTemplates.xml")
    local tab = after(xml, '<Button name="PanelTabButtonTemplate"', 3600)
    has(tab, 'parentArray="Tabs"')
    has(tab, '<Size x="10" y="32"/>')
    for _, atlas in ipairs({ "uiframe-activetab-left", "uiframe-activetab-right", "_uiframe-activetab-center",
      "uiframe-tab-left", "uiframe-tab-right", "_uiframe-tab-center" }) do
      has(tab, 'atlas="' .. atlas .. '"')
    end
    has(tab, '<Layer level="HIGHLIGHT">')
    has(tab, 'alphaMode="ADD" alpha="0.4"')
    has(tab, '<OnLoad method="OnLoad"/>')
    has(tab, '<OnShow method="OnShow"/>')
    has(tab, '<ButtonText parentKey="Text">')
    has(tab, '<NormalFont style="GameFontNormalSmall"/>')
    has(tab, '<DisabledFont style="GameFontHighlightSmall"/>')
    has(after(xml, '<Button name="PanelTopTabButtonTemplate"', 150),
      'inherits="PanelTabButtonTemplate" mixin="PanelTopTabButtonMixin"')
    local lua = Read("Blizzard_SharedXML/Mainline/SharedUIPanelTemplates.lua")
    local onLoad = after(lua, "function PanelTabButtonMixin:OnLoad()", 200)
    has(onLoad, "self:SetFrameLevel(self:GetFrameLevel() + 4);")
    has(onLoad, 'self:RegisterEvent("DISPLAY_SIZE_CHANGED");')
    has(after(lua, "function PanelTabButtonMixin:OnShow()", 200),
      "PanelTemplates_TabResize(self, self:GetParent().tabPadding, nil, "
      .. "self:GetParent().minTabWidth, self:GetParent().maxTabWidth);")
    has(after(lua, "function PanelTopTabButtonMixin:OnLoad()", 900), "self.isTopTab = true;")
    local select = after(lua, "function PanelTemplates_SelectTab(tab)", 900)
    has(select, "tab.LeftActive:Show();")
    has(select, "offsetY = -offsetY - 7;")
    has(after(lua, "function PanelTemplates_DeselectTab(tab)", 600), "offsetY = -offsetY - 6;")
    local input = Read("Blizzard_SharedXML/Shared/InputBox/InputBoxTemplates.xml")
    local script = after(input, '<EditBox name="InputBoxScriptTemplate"', 700)
    has(script, 'enableMouse="true"')
    has(script, '<OnTabPressed function="EditBox_OnTabPressed"/>')
    has(script, '<OnEscapePressed function="EditBox_ClearFocus"/>')
    has(script, '<OnEditFocusLost function="EditBox_ClearHighlight"/>')
    has(script, '<OnEditFocusGained function="EditBox_HighlightText"/>')
    assert.is_nil(script:sub(1, script:find("</EditBox>", 1, true)):find("OnEnterPressed", 1, true))
    local visual = after(input, '<EditBox name="InputBoxVisualTemplate"', 1800)
    has(visual, 'atlas="common-search-border-left"')
    has(visual, '<Anchor point="LEFT" x="-5" y="0"/>')
    has(visual, '<FontString inherits="ChatFontNormal"/>')
    has(input, '<EditBox name="InputBoxTemplate" inherits="InputBoxScriptTemplate, '
      .. 'InputBoxVisualTemplate" virtual="true"/>')
    local helpers = Read("Blizzard_SharedXML/Shared/InputBox/InputBoxTemplates.lua")
    has(after(helpers, "function EditBox_ClearFocus(self)", 60), "self:ClearFocus();")
    has(after(helpers, "function EditBox_HighlightText(self)", 60), "self:HighlightText();")
    has(after(helpers, "function EditBox_ClearHighlight(self)", 100), "self:HighlightText(0, 0);")
  end)

  it("the export has the templates, children and close-button behavior the fakes mirror", function()
    if not wow.HasBlizzardUI() then pending(wow.BLIZZARD_UI_MISSING) end
    local xml = Read("Blizzard_SharedXML/Mainline/SharedUIPanelTemplates.xml")
    local bft = after(xml,
      '<Frame name="ButtonFrameTemplate" inherits="ButtonFrameBaseTemplate" virtual="true">', 400)
    has(bft, '<Frame name="$parentInset" parentKey="Inset" useParentLevel="true" inherits="InsetFrameTemplate">')
    has(bft, '<Anchor point="TOPLEFT" x="4" y="-60" />')
    has(bft, '<Anchor point="BOTTOMRIGHT" x="-6" y="26" />')
    local base = after(xml,
      '<Frame name="ButtonFrameBaseTemplate" inherits="PortraitFrameBaseTemplate" virtual="true">', 1100)
    has(base, '<Texture name="$parentBg" file="Interface\\FrameGeneral\\UI-Background-Rock"')
    has(base,
      '<Button name="$parentCloseButton" parentKey="CloseButton" inherits="UIPanelCloseButtonDefaultAnchors"/>')
    local portrait = after(xml, '<Frame name="PortraitFrameBaseTemplate" '
      .. 'mixin="PortraitFrameMixin, FocusFramesInterfaceMixin" virtual="true">', 2600)
    has(portrait, '<KeyValue key="layoutType" value="PortraitFrameTemplate" type="string"/>')
    has(portrait, '<Size x="338" y="424"/>')
    has(portrait, '<Texture name="$parentPortrait" parentKey="portrait">')
    has(portrait,
      '<Frame parentKey="FrameGlow" inherits="FrameGlowTemplate" hidden="true" frameLevel="505"/>')
    -- Spec 024: the window's border has no level of its own, so it gets the template's 500.
    has(portrait, '<Frame parentKey="NineSlice" inherits="NineSlicePanelTemplate"/>')
    has(xml, '<Frame name="NineSlicePanelTemplate" inherits="NineSliceCodeTemplate" frameLevel="500" '
      .. 'setAllPoints="true" virtual="true"/>')
    has(portrait,
      '<FontString name="$parentTitleText" inherits="GameFontNormal" text="" parentKey="TitleText"')
    has(portrait,
      '<Frame parentKey="FocusJumpHint" inherits="FrameFocusJumpHintTemplate" hidden="true" frameLevel="515"/>')
    -- No <Scripts> (so no OnLoad) on the portrait frame itself.
    assert.is_nil(portrait:sub(1, portrait:find("</Frame>\n\n", 1, true) or #portrait):find("<Scripts>", 1, true))
    local inset = after(xml, '<Frame name="InsetFrameTemplate" useParentLevel="true" virtual="true">', 600)
    has(inset, '<KeyValue key="layoutType" value="InsetFrameTemplate" type="string"/>')
    has(inset, 'parentKey="Bg" file="Interface\\FrameGeneral\\UI-Background-Marble"')
    has(inset, '<Frame parentKey="NineSlice" useParentLevel="true" inherits="NineSlicePanelTemplate"/>')
    local close = after(xml, '<Button name="UIPanelCloseButtonNoScripts" frameLevel="510"', 400)
    has(close, '<Size x="24" y="24"/>')
    for state, atlas in pairs(wow.CLOSE_BUTTON_ART) do
      has(close, 'atlas="' .. atlas .. '"')
      assert.is_string(state)
    end
    has(after(xml,
      '<Button name="UIPanelCloseButton" inherits="UIPanelCloseButtonNoScripts" virtual="true">', 200),
      '<OnClick function="UIPanelCloseButton_OnClick"/>')
    local lua = Read("Blizzard_SharedXML/Mainline/SharedUIPanelTemplates.lua")
    local onClick = after(lua, "function UIPanelCloseButton_OnClick(self)", 300)
    has(onClick, "parent.onCloseCallback")
    has(onClick, "HideUIPanel(parent);")
    local camelot = Read("Blizzard_SharedXML/Camelot/SharedUIPanelTemplates.lua")
    local anchors = after(camelot, "function UIPanelCloseButtonDefaultAnchorsMixin:OnLoad()", 200)
    has(anchors, "self:SetSize(28, 28);")
    has(anchors, 'self:SetPoint("TOPRIGHT", 0, 3);')
    local mixins = Read("Blizzard_SharedXML/PortraitFrame.lua")
    has(after(mixins, "function TitledPanelMixin:SetTitle(title)", 120), "self:GetTitleText():SetText(title);")
    has(after(mixins, "function PortraitFrameMixin:SetPortraitToAsset(texture)", 120),
      "self:GetPortrait():SetTexture(texture);")
    assert.is_nil(mixins:find("Mixin:OnLoad", 1, true))
  end)
end)

describe("wow_stubs collections and professions (spec 015 T1)", function()
  before_each(function() wow.Reset() end)

  describe("C_MountJournal", function()
    it("lists every mount ID (unfiltered) and returns GetMountInfoByID's 13 values in order", function()
      wow.mounts[9] = { name = "Horse", spellID = 458, icon = 31, isUsable = true, isCollected = true,
        shouldHideOnChar = false, isFactionSpecific = true, faction = 1 }
      wow.mounts[3] = { name = "Ram", spellID = 6777, icon = 32 }
      assert.same({ 3, 9 }, C_MountJournal.GetMountIDs())
      assert.same({ "Horse", 458, 31, false, true, 0, false, true, 1, false, true, 9, false },
        { C_MountJournal.GetMountInfoByID(9) })
      assert.equal(0, select("#", C_MountJournal.GetMountInfoByID(4)))
      wow.mounts[9].cached = false
      assert.equal(0, select("#", C_MountJournal.GetMountInfoByID(9)))
    end)

    it("GetMountFromSpell finds a mount by spell ID or spell link", function()
      wow.mounts[9] = { name = "Horse", spellID = 458 }
      assert.equal(9, C_MountJournal.GetMountFromSpell(458))
      assert.equal(9, C_MountJournal.GetMountFromSpell("|cff71d5ff|Hspell:458:0|h[Horse]|h|r"))
      assert.is_nil(C_MountJournal.GetMountFromSpell(1))
      assert.is_nil(C_MountJournal.GetMountFromSpell(nil))
    end)
  end)

  describe("C_PetJournal", function()
    before_each(function()
      wow.petSpecies[40] = { name = "Cat", icon = 41 }
      wow.pets = {
        { guid = "BattlePet-0-A", speciesID = 40, customName = "Tom", level = 3 },
        { guid = "BattlePet-0-B", speciesID = 40, favorite = true, revoked = true, summonable = false,
          cooldown = { start = 5, duration = 30, enable = 1 } },
      }
    end)

    it("owned IDs in order, a fresh list each call", function()
      local ids = C_PetJournal.GetOwnedPetIDs()
      assert.same({ "BattlePet-0-A", "BattlePet-0-B" }, ids)
      ids[1] = "x"
      assert.equal("BattlePet-0-A", C_PetJournal.GetOwnedPetIDs()[1])
    end)

    it("GetPetInfoByPetID: speciesID, customName, level, xp, maxXp, displayID, isFavorite, name, icon", function()
      local r = { C_PetJournal.GetPetInfoByPetID("BattlePet-0-A") }
      assert.same({ 40, "Tom", 3 }, { r[1], r[2], r[3] })
      assert.is_false(r[7])
      assert.same({ "Cat", 41 }, { r[8], r[9] })
      assert.is_true((select(7, C_PetJournal.GetPetInfoByPetID("BattlePet-0-B"))))
      assert.equal(0, select("#", C_PetJournal.GetPetInfoByPetID("nope")))
    end)

    it("GetPetInfoBySpeciesID: name, icon first; nil while uncached; nothing for unknown", function()
      local name, icon = C_PetJournal.GetPetInfoBySpeciesID(40)
      assert.same({ "Cat", 41 }, { name, icon })
      wow.petSpecies[40].cached = false
      assert.is_nil((C_PetJournal.GetPetInfoBySpeciesID(40)))
      assert.equal(0, select("#", C_PetJournal.GetPetInfoBySpeciesID(99)))
    end)

    it("summonable, revoked, favourite flags and cooldowns", function()
      assert.is_true(C_PetJournal.PetIsSummonable("BattlePet-0-A"))
      assert.is_false(C_PetJournal.PetIsSummonable("BattlePet-0-B"))
      assert.is_false(C_PetJournal.PetIsSummonable("nope"))
      assert.is_false(C_PetJournal.PetIsRevoked("BattlePet-0-A"))
      assert.is_true(C_PetJournal.PetIsRevoked("BattlePet-0-B"))
      assert.is_false(C_PetJournal.PetIsFavorite("BattlePet-0-A"))
      assert.is_true(C_PetJournal.PetIsFavorite("BattlePet-0-B"))
      assert.same({ 0, 0, 1 }, { C_PetJournal.GetPetCooldownByGUID("BattlePet-0-A") })
      assert.same({ 5, 30, 1 }, { C_PetJournal.GetPetCooldownByGUID("BattlePet-0-B") })
      assert.equal(0, select("#", C_PetJournal.GetPetCooldownByGUID("nope")))
    end)
  end)

  describe("C_ToyBox, C_ToyBoxInfo and PlayerHasToy", function()
    before_each(function()
      wow.toys[5] = { name = "Train", icon = 51, owned = true, favorite = true }
      wow.toys[6] = { name = "Kite", icon = 52, owned = false, usable = false }
      wow.toyFilter = { 6, 5 }
    end)

    it("reads the filtered list and GetToyInfo's itemID, toyName, icon, isFavorite, hasFanfare", function()
      assert.equal(2, C_ToyBox.GetNumFilteredToys())
      assert.equal(6, C_ToyBox.GetToyFromIndex(1))
      assert.equal(5, C_ToyBox.GetToyFromIndex(2))
      assert.is_nil(C_ToyBox.GetToyFromIndex(3))
      assert.same({ 5, "Train", 51, true, false }, { C_ToyBox.GetToyInfo(5) })
      wow.toys[5].cached = false
      assert.same({ 5, nil, nil, true, false }, { C_ToyBox.GetToyInfo(5) })
      assert.equal(0, select("#", C_ToyBox.GetToyInfo(7)))
    end)

    it("progress counts, IsToyUsable, PlayerHasToy and the default-filter flag", function()
      assert.equal(1, C_ToyBox.GetNumLearnedDisplayedToys())
      assert.equal(2, C_ToyBox.GetNumTotalDisplayedToys())
      assert.is_true(C_ToyBox.IsToyUsable(5))
      assert.is_false(C_ToyBox.IsToyUsable(6))
      assert.is_true(PlayerHasToy(5))
      assert.is_false(PlayerHasToy(6))
      assert.is_false(PlayerHasToy(7))
      assert.is_true(C_ToyBoxInfo.IsUsingDefaultFilters())
      wow.toyDefaultFilters = false
      assert.is_false(C_ToyBoxInfo.IsUsingDefaultFilters())
    end)

    it("a test can remove IsToyUsable", function()
      C_ToyBox.IsToyUsable = nil
      assert.is_nil(C_ToyBox.IsToyUsable)
    end)
  end)

  describe("professions", function()
    it("GetProfessions returns five values with holes; GetProfessionInfo per index", function()
      wow.professions = { 1, nil, 3, nil, 5 }
      wow.professionInfo[1] = { name = "Mining", texture = 61, rank = 50, maxRank = 150, numSpells = 2,
        spellOffset = 10, skillLine = 186 }
      local r = { GetProfessions() }
      assert.equal(5, select("#", GetProfessions()))
      assert.same({ 1, nil, 3, nil, 5 }, r)
      local info = { GetProfessionInfo(1) }
      assert.same({ "Mining", 61, 50, 150, 2, 10, 186 },
        { info[1], info[2], info[3], info[4], info[5], info[6], info[7] })
      assert.equal("Mining", info[11]) -- skillLineName
      assert.equal(0, select("#", GetProfessionInfo(2)))
    end)
  end)

  describe("setters raise", function()
    it("every Set* and named writer on the collections tables raises and is recorded", function()
      local calls = {
        { C_ToyBox, "SetFilterString" }, { C_ToyBox, "SetCollectedShown" }, { C_ToyBox, "SetUncollectedShown" },
        { C_ToyBox, "SetIsFavorite" }, { C_ToyBox, "ForceToyRefilter" }, { C_ToyBoxInfo, "SetDefaultFilters" },
        { C_PetJournal, "SetFavorite" }, { C_PetJournal, "SetSearchFilter" }, { C_PetJournal, "SummonRandomPet" },
        { C_MountJournal, "SetIsFavorite" }, { C_MountJournal, "SetDefaultFilters" }, { C_MountJournal, "Dismiss" },
      }
      for _, call in ipairs(calls) do
        local fn = call[1][call[2]]
        assert.is_function(fn, call[2])
        assert.has_error(function() fn() end)
        assert.is_false((pcall(fn)), call[2])
      end
      assert.equal(2 * #calls, #wow.collectionWrites)
      assert.equal("C_ToyBox.SetFilterString", wow.collectionWrites[1])
      assert.is_nil(C_ToyBox.GetSomethingElse) -- other unknown names read as nil
    end)

    it("SummonPetByGUID (spec 015 T6) is allowed: recorded with combat and secure state, no return", function()
      assert.equal(0, select("#", C_PetJournal.SummonPetByGUID("BattlePet-0-A")))
      wow.inCombat = true
      C_PetJournal.SummonPetByGUID("BattlePet-0-B")
      assert.same({
        { guid = "BattlePet-0-A", inCombat = false, secure = false },
        { guid = "BattlePet-0-B", inCombat = true, secure = false },
      }, wow.petSummons)
      assert.same({}, wow.collectionWrites)
    end)

    it("SummonByID is allowed: recorded with combat and secure state, no return", function()
      assert.equal(0, select("#", C_MountJournal.SummonByID(7)))
      wow.inCombat = true
      C_MountJournal.SummonByID(8)
      assert.same({
        { mountID = 7, inCombat = false, secure = false },
        { mountID = 8, inCombat = true, secure = false },
      }, wow.mountSummons)
      assert.same({}, wow.collectionWrites)
      for i, bad in ipairs({ 0, -1, 1.5, 2 ^ 31, math.huge, 0 / 0, "7" }) do
        assert.is_false((pcall(C_MountJournal.SummonByID, bad)), tostring(bad))
        assert.equal(i, #wow.collectionWrites)
      end
      assert.equal("C_MountJournal.SummonByID(0)", wow.collectionWrites[1])
      assert.equal(2, #wow.mountSummons)
    end)
  end)

  it("Reset clears the collections data", function()
    wow.mounts[1], wow.pets[1], wow.petSpecies[1] = {}, { guid = "x", speciesID = 1 }, {}
    wow.toys[1], wow.toyFilter[1], wow.toyDefaultFilters = {}, 1, false
    wow.professions[1], wow.professionInfo[1] = 1, {}
    pcall(C_ToyBox.SetFilterString, "")
    C_PetJournal.SummonPetByGUID("x")
    C_MountJournal.SummonByID(1)
    Dismount()
    assert.same({ { inCombat = false, secure = false } }, wow.dismounts)
    C_ToyBox.IsToyUsable = nil
    wow.Reset()
    assert.same({}, wow.mounts); assert.same({}, wow.pets); assert.same({}, wow.petSpecies)
    assert.same({}, wow.toys); assert.same({}, wow.toyFilter); assert.is_true(wow.toyDefaultFilters)
    assert.same({}, wow.professions); assert.same({}, wow.professionInfo)
    assert.same({}, wow.collectionWrites)
    assert.same({}, wow.petSummons)
    assert.same({}, wow.mountSummons)
    assert.same({}, wow.dismounts)
    assert.is_function(C_ToyBox.IsToyUsable)
    assert.same({}, C_MountJournal.GetMountIDs())
  end)

  describe("fidelity against Blizzard's export", function()
    local function Read(file)
      local f = assert(io.open(wow.BlizzardUIPath() .. "/" .. file, "r"))
      local text = f:read("*a")
      f:close()
      return text
    end
    local function has(text, needle)
      assert.is_truthy(text:find(needle, 1, true), "missing in export: " .. needle)
    end
    local function after(text, needle, count)
      local at = text:find(needle, 1, true)
      assert.is_truthy(at, "missing in export: " .. needle)
      return text:sub(at, at + count)
    end

    it("the export matches the mount, pet and toy fakes' functions and return orders", function()
      if not wow.HasBlizzardUI() then pending(wow.BLIZZARD_UI_MISSING) end
      local docs = "Blizzard_APIDocumentationGenerated/"
      local mount = Read(docs .. "MountJournalDocumentation.lua")
      has(after(mount, 'Name = "GetMountIDs",', 200), 'Name = "mountIDs", Type = "table"')
      local info = after(mount, 'Name = "GetMountInfoByID",', 1600)
      has(info, "MayReturnNothing = true")
      local order = { "name", "spellID", "icon", "isActive", "isUsable", "sourceType", "isFavorite",
        "isFactionSpecific", "faction", "shouldHideOnChar", "isCollected", "mountID", "isSteadyFlight" }
      local at = 0
      for _, field in ipairs(order) do
        local pos = info:find('{ Name = "' .. field .. '"', at + 1, true)
        assert.is_truthy(pos, field)
        assert.is_true(pos > at, field .. " out of order")
        at = pos
      end
      has(after(mount, 'Name = "GetMountFromSpell",', 400),
        'Name = "mountID", Type = "number", Nilable = true')
      local pets = Read(docs .. "PetJournalInfoDocumentation.lua")
      has(after(pets, 'Name = "GetOwnedPetIDs",', 200),
        'Name = "ownedPetIDs", Type = "table", InnerType = "WOWGUID"')
      has(after(pets, 'Name = "PetIsSummonable",', 400), 'Name = "isSummonable", Type = "bool"')
      for _, event in ipairs({ "PET_JOURNAL_LIST_UPDATE", "COMPANION_LEARNED", "COMPANION_UNLEARNED",
          "PET_JOURNAL_PET_DELETED" }) do
        has(pets, 'LiteralName = "' .. event .. '"')
      end
      local petUI = Read("Blizzard_Collections/Classic/Blizzard_PetCollection.lua")
      has(petUI, "speciesID, customName, level, xp, maxXp, displayID, isFavorite, name, icon, petType")
      has(petUI, "name, icon, petType, creatureID, sourceText, description, isWild, canBattle, tradable, "
        .. "unique, _, displayID = C_PetJournal.GetPetInfoBySpeciesID")
      has(petUI, "local start, duration, enable = C_PetJournal.GetPetCooldownByGUID(")
      has(petUI, "C_PetJournal.PetIsRevoked(")
      has(petUI, "C_PetJournal.PetIsFavorite(")
      local toys = Read("Blizzard_Collections/Classic/Blizzard_ToyBox.lua")
      has(toys, "local itemID, toyName, icon, isFavorite, hasFanfare = C_ToyBox.GetToyInfo(self.itemID)")
      has(toys, "C_ToyBox.GetNumFilteredToys()")
      has(toys, "C_ToyBox.GetToyFromIndex(")
      has(toys, "C_ToyBox.GetNumLearnedDisplayedToys()")
      has(toys, "C_ToyBox.GetNumTotalDisplayedToys()")
      has(toys, "PlayerHasToy(self.itemID)")
      has(Read("Blizzard_FrameXML/Mainline/AlertFrameSystems.lua"), "C_ToyBox.GetToyInfo(")
      has(after(Read(docs .. "ToyBoxInfoDocumentation.lua"), 'Name = "IsUsingDefaultFilters",', 200),
        'Name = "isUsingDefaultFilters", Type = "bool"')
    end)

    it("the export matches the profession fakes (Forever's five GetProfessions values)", function()
      if not wow.HasBlizzardUI() then pending(wow.BLIZZARD_UI_MISSING) end
      local book = Read("Blizzard_ProfessionsBook/Camelot/Blizzard_ProfessionsBook.lua")
      has(book, "local prof1, prof2, faid, fish, cook = GetProfessions();")
      has(book, "local name, texture, rank, maxRank, numSpells, spellOffset, skillLine, rankModifier, "
        .. "specializationIndex, specializationOffset, skillLineName = GetProfessionInfo(index);")
    end)
  end)
end)

describe("wow_stubs gamepad action bar slots (spec 016 T2)", function()
  local FIRST = 157
  local changed

  before_each(function()
    wow.Reset()
    changed = {}
    local frame = _G.CreateFrame("Frame")
    frame:RegisterEvent("ACTIONBAR_SLOT_CHANGED")
    frame:SetScript("OnEvent", function(_, _, slot) changed[#changed + 1] = slot end)
  end)

  local function Kinds()
    local out = {}
    for i, call in ipairs(wow.actionCalls) do out[i] = call.kind end
    return out
  end

  it("Reset installs ClearCursor, UIErrorsFrame and RED_FONT_COLOR but not the slot API", function()
    assert.is_function(_G.ClearCursor)
    assert.is_table(_G.UIErrorsFrame)
    assert.same({ 1, 0.125, 0.125 }, { _G.RED_FONT_COLOR:GetRGB() })
    for _, name in ipairs({ "C_GamepadUI", "C_ActionBar", "PlaceAction", "PickupAction", "GetActionInfo",
      "GetActionTexture", "Constants" }) do
      assert.is_nil(_G[name], name)
    end
  end)

  it("InstallActionBar adds the API and the export's constants; InstallMacros keeps them (both orders)", function()
    wow.InstallActionBar()
    for _, name in ipairs({ "PlaceAction", "PickupAction", "GetActionInfo" }) do
      assert.is_function(_G[name], name)
    end
    assert.is_function(_G.C_ActionBar.GetActionTexture)
    assert.is_function(_G.C_ActionBar.GetActionText)
    assert.is_nil(_G.GetActionTexture)
    local consts = _G.Constants.GamepadActionBarConstants
    assert.equal(8, consts.NUM_SLOTS_PER_GAMEPAD_ACTION_BAR)
    assert.equal(4, consts.NUM_PAGEABLE_BARS_IN_GAMEPAD_ACTION_BAR_PAGE_UNIT)
    assert.equal(4, consts.NUM_RESERVED_SLOTS_PER_GAMEPAD_ACTION_BAR_PAGE_UNIT)
    assert.equal(3, consts.NUM_STANDARD_PAGES_PER_GAMEPAD_ACTION_BAR_PAGE_UNIT)
    wow.InstallMacros()
    assert.is_table(_G.Constants.GamepadActionBarConstants)
    assert.equal(120, _G.Constants.MacroConsts.MAX_ACCOUNT_MACROS)
    wow.Reset()
    wow.InstallMacros()
    wow.InstallActionBar()
    assert.equal(30, _G.Constants.MacroConsts.MAX_CHARACTER_MACROS)
    assert.is_table(_G.Constants.GamepadActionBarConstants)
  end)

  it("C_GamepadUI: the configurable first slot and the 84 standard slots, minus the invalid set", function()
    wow.InstallActionBar()
    local gui = _G.C_GamepadUI
    assert.equal(FIRST, gui.GetFirstGamepadActionStorageSlotIndex())
    assert.equal(11, gui.GetFirstGamepadPetActionStorageSlotIndex())
    assert.is_false(gui.IsValidGamepadActionStorageSlotIndex(11))
    assert.is_true(gui.IsValidGamepadActionStorageSlotIndex(FIRST))
    assert.is_true(gui.IsValidGamepadActionStorageSlotIndex(FIRST + 83))
    assert.is_false(gui.IsValidGamepadActionStorageSlotIndex(FIRST + 84))
    assert.is_false(gui.IsValidGamepadActionStorageSlotIndex(FIRST - 1))
    assert.is_false(gui.IsValidGamepadActionStorageSlotIndex(FIRST + 0.5))
    assert.is_false(gui.IsValidGamepadActionStorageSlotIndex("157"))
    wow.invalidActionSlots[FIRST + 3] = true
    assert.is_false(gui.IsValidGamepadActionStorageSlotIndex(FIRST + 3))
    wow.gamepadFirstSlot = 1
    assert.equal(1, gui.GetFirstGamepadActionStorageSlotIndex())
    assert.is_true(gui.IsValidGamepadActionStorageSlotIndex(84))
  end)

  it("GetActionInfo and GetActionTexture read wow.actions; a macro shows its macro's icon", function()
    wow.InstallMacros()
    wow.InstallActionBar()
    CreateMacro("M", 77, "/m", true)
    wow.actions[10] = { type = "spell", id = 5, texture = 99, subType = "spell" }
    wow.actions[11] = { type = "macro", id = 121 }
    assert.same({ "spell", 5, "spell" }, { GetActionInfo(10) })
    assert.equal(0, select("#", GetActionInfo(12)))
    assert.equal(99, _G.C_ActionBar.GetActionTexture(10))
    -- A macro showing a spell or item answers that ID, not its index; GetActionText names the macro.
    wow.actions[13] = { type = "macro", id = 121, subType = "spell", spellID = 133 }
    wow.actions[14] = { type = "macro", id = 121, subType = "item", itemID = 6948 }
    assert.same({ "macro", 133, "spell" }, { GetActionInfo(13) })
    assert.same({ "macro", 6948, "item" }, { GetActionInfo(14) })
    assert.equal("M", _G.C_ActionBar.GetActionText(13))
    assert.equal("M", _G.C_ActionBar.GetActionText(11))
    assert.equal(0, select("#", _G.C_ActionBar.GetActionText(10)))
    assert.equal(0, select("#", _G.C_ActionBar.GetActionText(12)))
    assert.equal(77, _G.C_ActionBar.GetActionTexture(11))
    assert.is_nil(_G.C_ActionBar.GetActionTexture(12))
  end)

  it("PlaceAction puts the cursor's macro in an empty slot, clears the cursor and fires the event", function()
    wow.InstallMacros()
    wow.InstallActionBar()
    CreateMacro("M", 77, "/m", true)
    PickupMacro(121)
    PlaceAction(20)
    assert.same({ type = "macro", id = 121 }, wow.actions[20])
    assert.is_nil(wow.cursor)
    assert.same({ 20 }, changed)
    assert.same({ "PickupMacro", "PlaceAction" }, Kinds())
    assert.equal(20, wow.actionCalls[2].arg)
  end)

  it("PlaceAction swaps: the old action goes onto the cursor", function()
    wow.InstallMacros()
    wow.InstallActionBar()
    CreateMacro("M", 77, "/m", true)
    CreateMacro("N", 78, "/n", true)
    wow.actions[20] = { type = "spell", id = 5, texture = 99 }
    PickupMacro(121)
    PlaceAction(20)
    assert.same({ kind = "spell", id = 5, texture = 99 }, wow.cursor)
    wow.actions[21] = { type = "macro", id = 122 }
    PickupMacro(121)
    PlaceAction(21)
    assert.same({ kind = "macro", index = 122, name = "N" }, wow.cursor)
    ClearCursor()
    assert.is_nil(wow.cursor)
    assert.same({ 20, 21 }, changed)
  end)

  it("PlaceAction: nothing with an empty cursor or when told to fail; the same action clears the cursor", function()
    wow.InstallMacros()
    wow.InstallActionBar()
    CreateMacro("M", 77, "/m", true)
    PlaceAction(20)
    assert.is_nil(wow.actions[20])
    wow.placeActionFails = true
    PickupMacro(121)
    PlaceAction(20)
    assert.is_nil(wow.actions[20])
    assert.is_not_nil(wow.cursor)
    wow.placeActionFails = false
    wow.actions[20] = { type = "macro", id = 121 }
    PlaceAction(20)
    assert.is_nil(wow.cursor)
    assert.same({ type = "macro", id = 121 }, wow.actions[20])
    assert.same({}, changed)
  end)

  it("PickupAction moves the slot onto the cursor; nothing for an empty slot", function()
    wow.InstallActionBar()
    wow.actions[30] = { type = "item", id = 7, texture = 5 }
    PickupAction(31)
    assert.is_nil(wow.cursor)
    PickupAction(30)
    assert.is_nil(wow.actions[30])
    assert.same({ kind = "item", id = 7, texture = 5 }, wow.cursor)
    assert.same({ 30 }, changed)
    assert.same({ "PickupAction", "PickupAction" }, Kinds())
  end)

  it("PlaceAction and PickupAction are blocked in combat (recorded, not applied); ClearCursor isn't", function()
    wow.InstallMacros()
    wow.InstallActionBar()
    CreateMacro("M", 77, "/m", true)
    wow.actions[30] = { type = "item", id = 7 }
    PickupMacro(121)
    wow.inCombat = true
    PlaceAction(20)
    PickupAction(30)
    assert.is_nil(wow.actions[20])
    assert.is_not_nil(wow.actions[30])
    assert.same({ kind = "macro", index = 121, name = "M" }, wow.cursor)
    assert.same({ "PlaceAction", "PickupAction" }, { wow.blocked[1].kind, wow.blocked[2].kind })
    assert.is_true(wow.actionCalls[2].inCombat)
    ClearCursor()
    assert.is_nil(wow.cursor)
    assert.equal(2, #wow.blocked)
    assert.same({}, changed)
  end)

  it("UIErrorsFrame:AddMessage records text and colour", function()
    _G.UIErrorsFrame:AddMessage("Bad.", _G.RED_FONT_COLOR:GetRGB())
    assert.same({ { text = "Bad.", r = 1, g = 0.125, b = 0.125 } }, wow.uiErrors)
  end)

  it("UIErrorsFrame:AddExternalErrorMessage records every call in RED_FONT_COLOR, alpha 1 (spec 032)", function()
    _G.UIErrorsFrame:AddExternalErrorMessage("Full.")
    _G.UIErrorsFrame:AddExternalErrorMessage("Full.")
    local entry = { text = "Full.", r = 1, g = 0.125, b = 0.125, a = 1, external = true }
    -- No flashing modelled: a repeat is a second entry, so tests can count calls.
    assert.same({ entry, entry }, wow.uiErrors)
    -- The colour is read when called.
    local saved = _G.RED_FONT_COLOR
    _G.RED_FONT_COLOR = { GetRGB = function() return 0.5, 0, 0 end }
    _G.UIErrorsFrame:AddExternalErrorMessage("Other.")
    _G.RED_FONT_COLOR = saved
    assert.same({ text = "Other.", r = 0.5, g = 0, b = 0, a = 1, external = true }, wow.uiErrors[3])
  end)

  it("Reset clears slots, calls, errors and settings and removes the slot API", function()
    wow.InstallActionBar()
    wow.actions[1] = { type = "spell", id = 1 }
    ClearCursor()
    _G.UIErrorsFrame:AddMessage("x")
    _G.UIErrorsFrame:AddExternalErrorMessage("y")
    wow.gamepadFirstSlot, wow.placeActionFails = 1, true
    wow.invalidActionSlots[3] = true
    wow.Reset()
    assert.same({}, wow.actions)
    assert.same({}, wow.actionCalls)
    assert.same({}, wow.uiErrors)
    assert.same({}, wow.invalidActionSlots)
    assert.equal(FIRST, wow.gamepadFirstSlot)
    assert.is_false(wow.placeActionFails)
    assert.is_nil(_G.C_GamepadUI)
    assert.is_nil(_G.PlaceAction)
    assert.is_nil(_G.Constants)
  end)

  it("the export matches the action bar fakes", function()
    if not wow.HasBlizzardUI() then pending(wow.BLIZZARD_UI_MISSING) end
    local function Read(file)
      local f = assert(io.open(wow.BlizzardUIPath() .. "/" .. file, "r"))
      local text = f:read("*a")
      f:close()
      return (text:gsub("\r\n", "\n")) -- some export files use CRLF
    end
    local function has(text, needle)
      assert.is_truthy(text:find(needle, 1, true), "missing in export: " .. needle)
    end
    local function after(text, needle, count)
      local at = text:find(needle, 1, true)
      assert.is_truthy(at, "missing in export: " .. needle)
      return text:sub(at, at + count)
    end
    local docs = "Blizzard_APIDocumentationGenerated/"
    -- C_GamepadUI and the constants (GamepadUIDocumentation.lua).
    local gui = Read(docs .. "GamepadUIDocumentation.lua")
    has(gui, 'Namespace = "C_GamepadUI"')
    has(after(gui, 'Name = "GetFirstGamepadActionStorageSlotIndex",', 300),
      'Name = "firstGamepadActionStorageSlotIndex", Type = "luaIndex", Nilable = false')
    has(after(gui, 'Name = "GetFirstGamepadPetActionStorageSlotIndex",', 300),
      'Name = "firstGamepadPetActionStorageSlotID", Type = "luaIndex", Nilable = false')
    local valid = after(gui, 'Name = "IsValidGamepadActionStorageSlotIndex",', 500)
    has(valid, 'Name = "gamepadActionStorageSlotIndex", Type = "luaIndex", Nilable = false')
    has(valid, 'Name = "isValid", Type = "bool", Nilable = false')
    for _, pair in ipairs({ { "NUM_SLOTS_PER_GAMEPAD_ACTION_BAR_GROUP", 4 }, { "NUM_GROUPS_PER_GAMEPAD_ACTION_BAR", 2 },
      { "NUM_PAGEABLE_BARS_IN_GAMEPAD_ACTION_BAR_PAGE_UNIT", 4 },
      { "NUM_RESERVED_SLOTS_PER_GAMEPAD_ACTION_BAR_PAGE_UNIT", 4 },
      { "NUM_PAGES_PER_GAMEPAD_ACTION_BAR_PAGE_UNIT", 4 }, { "NUM_STANDARD_PAGES_PER_GAMEPAD_ACTION_BAR_PAGE_UNIT", 3 },
      { "GAMEPAD_ACTION_BAR_PAGE_UNIT_SPECIAL_PAGE_INDEX", 4 }, { "NUM_GAMEPAD_STANCE_ACTION_BARS", 5 } }) do
      has(gui, '{ Name = "' .. pair[1] .. '", Type = "number", Value = ' .. pair[2] .. " }")
    end
    -- C_ActionBar.GetActionTexture and ACTIONBAR_SLOT_CHANGED(slot) (ActionBarFrameDocumentation.lua);
    -- the plain GetActionTexture global is only a deprecation fallback.
    local bar = Read(docs .. "ActionBarFrameDocumentation.lua")
    has(bar, 'Namespace = "C_ActionBar"')
    has(after(bar, 'Name = "GetActionTexture",', 400), 'Name = "actionID", Type = "luaIndex", Nilable = false')
    has(after(bar, 'LiteralName = "ACTIONBAR_SLOT_CHANGED",', 300), 'Name = "slot", Type = "number", Nilable = false')
    local deprecated = Read("Blizzard_DeprecatedActionBar/Deprecated_ActionBar.lua")
    has(deprecated, 'if not GetCVarBool("loadDeprecationFallbacks") then')
    has(deprecated, "function GetActionTexture(actionID)")
    local button = Read("Blizzard_ActionBar/Shared/ActionButton.lua")
    has(button, "local texture = C_ActionBar.GetActionTexture(action);")
    -- GetActionText (a macro slot's name, MayReturnNothing) and a macro's subType "spell" making the
    -- second GetActionInfo value a spell ID.
    local text = after(bar, 'Name = "GetActionText",', 500)
    has(text, "MayReturnNothing = true")
    has(text, 'Name = "text", Type = "string", Nilable = false')
    has(button, "actionName:SetText(C_ActionBar.GetActionText(action));")
    has(button, 'elseif ( actionType == "macro" and subType == "spell" ) then')
    has(Read("Blizzard_ActionBar/Mainline/AssistedCombatManager.lua"),
      'local type, id, subType = GetActionInfo(actionButton.action);\n\t\tif type == "macro" then\n'
        .. '\t\t\tif subType == "spell" then\n\t\t\t\treturn id;')
    -- ClearCursor has no restriction flag (GameCursorDocumentation.lua).
    has(Read(docs .. "GameCursorDocumentation.lua"), 'Name = "ClearCursor",\n\t\t\tType = "Function",\n\t\t},')
    -- GetActionInfo's return order, and PlaceAction / PickupAction / ClearCursor as Blizzard's gamepad bar
    -- uses them (not in the generated docs).
    has(Read("Blizzard_TutorialManager/Blizzard_TutorialHelper.lua"),
      "local actionType, sID, subType = GetActionInfo(btn.action);")
    local util = Read("Blizzard_GamepadActionBars/ActionBindingUtil.lua")
    has(util, "C_GamepadUI.IsValidGamepadActionStorageSlotIndex(gamepadStorageSlotIndex)")
    has(util, "PlaceAction(gamepadStorageSlotIndex);")
    has(util, "PickupAction(gamepadStorageSlotIndex);\n\tClearCursor();")
    has(util, "UIErrorsFrame:AddMessage(GAMEPAD_BIND_FAILURE_GENERIC_FAIL, RED_FONT_COLOR:GetRGB());")
    has(util, "UIErrorsFrame:AddMessage(GAMEPAD_BIND_FAILURE_INVALID_STANDARD_SLOT, RED_FONT_COLOR:GetRGB());")
    -- UIErrorsFrame is a MessageFrame (AddMessage(text, r, g, b, a, messageType)).
    has(Read("Blizzard_UIErrorsFrame/Mainline/UIErrorsFrame.xml"), '<MessageFrame name="UIErrorsFrame"')
    local errors = Read("Blizzard_UIErrorsFrame/Mainline/UIErrorsFrame.lua")
    has(errors, "self:AddMessage(message, r, g, b, 1.0, messageType);")
    -- AddExternalErrorMessage (spec 032): RED_FONT_COLOR at alpha 1.0 through CheckAddMessage, which
    -- ends in AddMessage unless messages are suppressed.
    has(errors, "function UIErrorsMixin:AddExternalErrorMessage(message)\n\tAddExternalMessage(self, message, "
      .. "RED_FONT_COLOR);")
    has(errors, "local r, g, b = color:GetRGB();\n\t\tself:CheckAddMessage(message, r, g, b, 1.0, LE_GAME_ERR_SYSTEM);")
    has(errors, "if not self:GetMessagesSuppressed() then\n\t\tself:AddMessage(...);")
  end)

  it("InstallActionBar adds the flyout, outfit and equipment set name lookups; Reset removes them", function()
    assert.is_nil(_G.GetFlyoutInfo)
    wow.InstallActionBar()
    wow.flyouts[84] = { name = "Blessings", description = "Bless", numSlots = 3 }
    wow.outfits[12] = { name = "Raid Gear", icon = 9 }
    wow.equipmentSets[3] = { name = "Tank", icon = 8 }
    assert.same({ "Blessings", "Bless", 3, true }, { GetFlyoutInfo(84) })
    assert.equal(0, select("#", GetFlyoutInfo(85)))
    assert.same({ name = "Blessings", description = "Bless", numSlots = 3, isKnown = true },
      _G.C_Flyout.GetFlyoutInfo(84))
    assert.equal(0, select("#", _G.C_Flyout.GetFlyoutInfo(85)))
    assert.same({ outfitID = 12, name = "Raid Gear", icon = 9 }, _G.C_TransmogOutfitInfo.GetOutfitInfo(12))
    assert.equal(0, select("#", _G.C_TransmogOutfitInfo.GetOutfitInfo(13)))
    assert.same({ "Tank", 8, 3, false, 0, 0, 0, 0, 0 }, { _G.C_EquipmentSet.GetEquipmentSetInfo(3) })
    assert.equal(0, select("#", _G.C_EquipmentSet.GetEquipmentSetInfo(4)))
    wow.Reset()
    assert.same({}, wow.flyouts)
    assert.same({}, wow.outfits)
    assert.same({}, wow.equipmentSets)
    for _, name in ipairs({ "GetFlyoutInfo", "C_Flyout", "C_TransmogOutfitInfo", "C_EquipmentSet" }) do
      assert.is_nil(_G[name], name)
    end
  end)

  it("C_PetJournal.GetPetInfoTableByPetID answers the pet's info table; nothing for an unknown GUID", function()
    wow.pets[1] = { guid = "BattlePet-0-1", speciesID = 40, customName = "Whiskers", level = 3 }
    wow.petSpecies[40] = { name = "Cat", icon = 4 }
    local info = _G.C_PetJournal.GetPetInfoTableByPetID("BattlePet-0-1")
    assert.same({ speciesID = 40, customName = "Whiskers", petLevel = 3, isFavorite = false, icon = 4, name = "Cat" },
      info)
    assert.equal(0, select("#", _G.C_PetJournal.GetPetInfoTableByPetID("BattlePet-0-9")))
  end)

  it("the export matches the action name lookup fakes", function()
    if not wow.HasBlizzardUI() then pending(wow.BLIZZARD_UI_MISSING) end
    local function Read(file)
      local f = assert(io.open(wow.BlizzardUIPath() .. "/" .. file, "r"))
      local text = f:read("*a")
      f:close()
      return (text:gsub("\r\n", "\n"))
    end
    local function has(text, needle)
      assert.is_truthy(text:find(needle, 1, true), "missing in export: " .. needle)
    end
    local function after(text, needle, count)
      local at = text:find(needle, 1, true)
      assert.is_truthy(at, "missing in export: " .. needle)
      return text:sub(at, at + count)
    end
    local docs = "Blizzard_APIDocumentationGenerated/"
    -- Flyouts: the global's four returns as Blizzard's action bars read them, and C_Flyout's table.
    has(Read("Blizzard_ActionBar/Shared/SpellFlyout.lua"), "local _, _, numSlots, isKnown = GetFlyoutInfo(flyoutID);")
    has(Read("Blizzard_GamepadActionBars/ActionBarButton.lua"), "local _, _, numSlots = GetFlyoutInfo(self.flyoutID);")
    local flyout = Read(docs .. "FlyoutDocumentation.lua")
    has(flyout, 'Namespace = "C_Flyout"')
    local getFlyout = after(flyout, 'Name = "GetFlyoutInfo",', 400)
    has(getFlyout, "MayReturnNothing = true")
    has(getFlyout, '{ Name = "info", Type = "FlyoutInfo", Nilable = false }')
    local flyoutInfo = after(flyout, 'Name = "FlyoutInfo",', 500)
    for _, field in ipairs({ '{ Name = "name", Type = "string", Nilable = false }',
      '{ Name = "description", Type = "string", Nilable = false }',
      '{ Name = "numSlots", Type = "number", Nilable = false }',
      '{ Name = "isKnown", Type = "bool", Nilable = false }' }) do
      has(flyoutInfo, field)
    end
    -- Outfits: GetOutfitInfo(outfitID) -> TransmogOutfitEntryInfo; ActionButton.lua passes an outfit slot's ID.
    local outfit = Read(docs .. "TransmogOutfitInfoDocumentation.lua")
    has(outfit, 'Namespace = "C_TransmogOutfitInfo"')
    local getOutfit = after(outfit, 'Name = "GetOutfitInfo",', 400)
    has(getOutfit, "MayReturnNothing = true")
    has(getOutfit, '{ Name = "outfitID", Type = "number", Nilable = false }')
    has(getOutfit, '{ Name = "outfitInfo", Type = "TransmogOutfitEntryInfo", Nilable = false }')
    local entry = after(outfit, 'Name = "TransmogOutfitEntryInfo",', 500)
    has(entry, '{ Name = "name", Type = "string", Nilable = false }')
    has(entry, '{ Name = "icon", Type = "fileID", Nilable = false }')
    has(Read("Blizzard_ActionBar/Shared/ActionButton.lua"),
      'actionType == "outfit" and C_TransmogOutfitInfo.IsLockedOutfit(actionID)')
    -- Equipment sets: GetEquipmentSetInfo(equipmentSetID) -> name, iconFileID, setID, ...
    local sets = Read(docs .. "EquipmentManagerDocumentation.lua")
    has(sets, 'Namespace = "C_EquipmentSet"')
    local getSet = after(sets, 'Name = "GetEquipmentSetInfo",', 900)
    has(getSet, "MayReturnNothing = true")
    has(getSet, '{ Name = "equipmentSetID", Type = "number", Nilable = false }')
    has(getSet, '{ Name = "name", Type = "string", Nilable = false },\n'
      .. '\t\t\t\t{ Name = "iconFileID", Type = "number", Nilable = false },\n'
      .. '\t\t\t\t{ Name = "setID", Type = "number", Nilable = false },\n'
      .. '\t\t\t\t{ Name = "isEquipped", Type = "bool", Nilable = false },')
    -- An equipment set slot's ID is the set's name; outfit ID 0 is the clear transmog spell.
    local edit = Read("Blizzard_GamepadActionBars/ActionBarEditFrame.lua")
    has(edit, "local equipmentSetName = selectedActionInfo[2];\n"
      .. "\tlocal equipmentSetID = C_EquipmentSet.GetEquipmentSetID(equipmentSetName);")
    has(edit, "if outfitID == 0 then\n\t\tlocal spellInfo = C_Spell.GetSpellInfo("
      .. "Constants.TransmogOutfitDataConsts.CLEAR_TRANSMOG_OUTFIT_MANUAL_SPELL_ID);")
    has(Read(docs .. "TransmogOutfitConstantsDocumentation.lua"),
      '{ Name = "CLEAR_TRANSMOG_OUTFIT_MANUAL_SPELL_ID", Type = "number", Value = 1247917 }')
    -- Pets: GetPetInfoTableByPetID(petID) -> PetJournalPetInfo with customName and name.
    local pets = Read(docs .. "PetJournalInfoDocumentation.lua")
    local getPet = after(pets, 'Name = "GetPetInfoTableByPetID",', 400)
    has(getPet, "MayReturnNothing = true")
    has(getPet, '{ Name = "petID", Type = "WOWGUID", Nilable = false }')
    has(getPet, '{ Name = "info", Type = "PetJournalPetInfo", Nilable = false }')
    local petInfo = after(pets, 'Name = "PetJournalPetInfo",', 1500)
    has(petInfo, '{ Name = "customName", Type = "cstring", Nilable = true }')
    has(petInfo, '{ Name = "name", Type = "cstring", Nilable = true }')
    -- Mounts: GetMountInfoByID's first return is the name.
    local mounts = Read(docs .. "MountJournalDocumentation.lua")
    has(after(mounts, 'Name = "GetMountInfoByID",', 400), '{ Name = "name", Type = "cstring", Nilable = false }')
  end)
end)

describe("wow_stubs mask textures (spec 016 T4)", function()
  -- Checked against SimpleFrameAPIDocumentation.lua (CreateMaskTexture(name, drawLayer, templateName,
  -- subLevel)) and SimpleTextureAPIDocumentation.lua (AddMaskTexture(mask), mask a MaskTexture).
  before_each(function() wow.Reset() end)

  it("CreateMaskTexture makes a Texture of type MaskTexture that takes an atlas", function()
    local frame = _G.CreateFrame("Frame")
    local mask = frame:CreateMaskTexture(nil, "ARTWORK", nil, 2)
    assert.equal("MaskTexture", mask:GetObjectType())
    assert.equal("ARTWORK", mask.layer)
    assert.equal(2, mask.sublevel)
    mask:SetAtlas("CircleMask")
    assert.equal("CircleMask", mask:GetAtlas())
  end)

  it("AddMaskTexture records the mask once and refuses anything that is not a MaskTexture", function()
    local frame = _G.CreateFrame("Frame")
    local icon, mask, plain = frame:CreateTexture(), frame:CreateMaskTexture(), frame:CreateTexture()
    icon:AddMaskTexture(mask)
    icon:AddMaskTexture(mask)
    assert.equal(1, #icon.masks)
    assert.has_error(function() icon:AddMaskTexture(plain) end)
    assert.has_error(function() icon:AddMaskTexture(nil) end)
    icon:RemoveMaskTexture(mask)
    assert.equal(0, #icon.masks)
  end)
end)

describe("wow_stubs cursor and drag helpers (spec 018 T1)", function()
  -- Checked against GameCursorDocumentation.lua:74 (GetCursorInfo, no listed returns),
  -- SharedUIPanelTemplates.lua:1946-1964 (the returns Blizzard reads), InputDocumentation.lua:30 and
  -- :185, SimpleFrameAPIDocumentation.lua:1054 (RegisterForDrag) and
  -- SimpleScriptRegionAPIDocumentation.lua:507 (IsMouseOver).
  before_each(function() wow.Reset() end)

  it("GetCursorInfo returns nothing on an empty cursor and the exact returns SetCursor put there", function()
    assert.equal(0, select("#", _G.GetCursorInfo()))
    wow.SetCursor("item", 5512)
    assert.same({ "item", 5512 }, { _G.GetCursorInfo() })
    wow.SetCursor("spell", 7, "spell", 2061)
    assert.same({ "spell", 7, "spell", 2061 }, { _G.GetCursorInfo() })
    wow.SetCursor("mount", 280)
    assert.same({ "mount", 280 }, { _G.GetCursorInfo() })
    wow.SetCursor("battlepet", "BattlePet-0-A")
    assert.same({ "battlepet", "BattlePet-0-A" }, { _G.GetCursorInfo() })
    wow.SetCursor("money", 100)
    assert.same({ "money", 100 }, { _G.GetCursorInfo() })
    wow.SetCursor()
    assert.is_nil(_G.GetCursorInfo())
  end)

  it("ClearCursor empties a SetCursor cursor and logs the call", function()
    wow.SetCursor("item", 1)
    _G.ClearCursor()
    assert.is_nil(_G.GetCursorInfo())
    assert.is_nil(wow.cursor)
    assert.equal("ClearCursor", wow.actionCalls[#wow.actionCalls].kind)
  end)

  it("GetCursorInfo reads a macro put there by PickupMacro", function()
    wow.InstallMacros()
    _G.CreateMacro("Mine", 1, "", true)
    local index = _G.GetMacroIndexByName("Mine")
    _G.PickupMacro(index)
    assert.same({ "macro", index }, { _G.GetCursorInfo() })
    assert.equal("macro", wow.cursor.kind) -- the existing shape is unchanged
    _G.ClearCursor()
    assert.is_nil(_G.GetCursorInfo())
  end)

  it("GetCursorInfo gives a spell from an action slot the client's shape (slot, 'spell', spellID)", function()
    wow.cursor = { kind = "spell", id = 2061 }
    assert.same({ "spell", 0, "spell", 2061 }, { _G.GetCursorInfo() })
  end)

  it("a pet action, flyout and equipment set give the returns Blizzard's edit frame reads (spec 033)", function()
    wow.InstallActionBar()
    wow.spellbook = { lines = { { items = { { spellID = 100, name = "Fireball" },
      { spellID = 84, name = "Blessings", icon = 7, itemType = "flyout" } } } },
      pet = { { spellID = 900, name = "Bite", icon = 8 } } }
    wow.equipmentSets[3] = { name = "Tank", icon = 9 }
    wow.actions[157] = { type = "spell", id = 900, subType = "pet" }
    assert.same({ "spell", 900, "pet" }, { _G.GetActionInfo(157) })
    _G.PickupAction(157)
    assert.same({ "petaction", 900, 1 }, { _G.GetCursorInfo() })
    _G.PlaceAction(158)
    assert.same({ "spell", 900, "pet" }, { _G.GetActionInfo(158) })
    assert.is_nil(_G.GetCursorInfo())
    wow.spellbook.pet = {} -- the pet doesn't know it any more: slot 0
    _G.PickupAction(158)
    assert.same({ "petaction", 900, 0 }, { _G.GetCursorInfo() })
    _G.ClearCursor()

    _G.C_SpellBook.PickupSpellBookItem(2, 0)
    assert.same({ "flyout", 84, nil, 2 }, { _G.GetCursorInfo() })
    _G.C_SpellBook.PickupSpellBookItem(1, 0)
    assert.equal("spell", (_G.GetCursorInfo()))
    _G.C_EquipmentSet.PickupEquipmentSet(_G.C_EquipmentSet.GetEquipmentSetID("Tank"))
    assert.same({ "equipmentset", "Tank" }, { _G.GetCursorInfo() })
    assert.equal(0, select("#", _G.C_EquipmentSet.GetEquipmentSetID("Heal")))
    _G.ClearCursor()
    _G.C_SpellBook.PickupSpellBookItem(9, 1)
    assert.is_nil(_G.GetCursorInfo())

    wow.inCombat = true
    _G.C_EquipmentSet.PickupEquipmentSet(3)
    assert.is_nil(_G.GetCursorInfo())
    assert.equal(1, #wow.blocked)
    wow.inCombat = false
    assert.is_false(_G.PetHasActionBar())
    wow.Reset()
    assert.is_nil(_G.PetHasActionBar)
  end)

  it("the pet bank answers pet actions in GetSpellBookItemInfo (spec 033)", function()
    wow.spellbook.pet = { { spellID = 900, name = "Bite", icon = 8 } }
    local info = _G.C_SpellBook.GetSpellBookItemInfo(1, 1)
    assert.same({ 900, 3, "Bite", 8 }, { info.actionID, info.itemType, info.name, info.iconID })
    assert.equal(0, select("#", _G.C_SpellBook.GetSpellBookItemInfo(2, 1)))
  end)

  it("the export matches the spec 033 cursor and bar read fakes", function()
    if not wow.HasBlizzardUI() then pending(wow.BLIZZARD_UI_MISSING) end
    local function has(file, needle)
      local f = assert(io.open(wow.BlizzardUIPath() .. "/" .. file, "r"))
      local text = f:read("*a"):gsub("\r\n", "\n")
      f:close()
      assert.is_truthy(text:find(needle, 1, true), "missing in " .. file .. ": " .. needle)
    end
    local edit = "Blizzard_GamepadActionBars/ActionBarEditFrame.lua"
    has(edit, "local spellBookSlotIndex = selectedActionInfo[3];\n"
      .. "\tself:DisplaySpellBookItem(spellBookSlotIndex, Enum.SpellBookSpellBank.Pet);")
    has(edit, "local spellBookSlotIndex = selectedActionInfo[4];\n"
      .. "\tself:DisplaySpellBookItem(spellBookSlotIndex, Enum.SpellBookSpellBank.Player);")
    has(edit, 'if (prePlacementSlotActionType == "spell" and prePlacementSlotInfo[3] == "pet") then')
    has(edit, 'selectedActionInfo[1] == "petaction" and selectedActionInfo[3] == 0')
    has(edit, "C_EquipmentSet.PickupEquipmentSet, equipmentSetID")
    local util = "Blizzard_GamepadActionBars/ActionBindingUtil.lua"
    has(util, 'if actionType == "petaction" and PetHasActionBar() then\n\t\treturn ERR_GAMEPAD_CANNOT_CLEAR_ACTION;')
    has(util, "local flyoutID = selectedActionInfo[2];\n\t\tlocal HUNTER_ASPECT_FLYOUT_ID = 253;")
    has(util, "not AreTableContentsEqual(prePlacementCursorInfo, postPlacementCursorInfo)")
    local docs = "Blizzard_APIDocumentationGenerated/"
    has(docs .. "SpellBookDocumentation.lua", 'Name = "PickupSpellBookItem"')
    has(docs .. "SpellDocumentation.lua", 'Name = "PickupSpell"')
    has(docs .. "ItemDocumentation.lua", 'Name = "PickupItem"')
    has(docs .. "EquipmentManagerDocumentation.lua", 'Name = "PickupEquipmentSet"')
    has(docs .. "EquipmentManagerDocumentation.lua",
      'Name = "GetEquipmentSetID",\n\t\t\tType = "Function",\n\t\t\tMayReturnNothing = true,')
    has(docs .. "SpellBookConstantsDocumentation.lua", 'Name = "Pet", Type = "SpellBookSpellBank", EnumValue = 1')
    local unit, bar = "Blizzard_GamepadActionBars/PageUnit.lua", "Blizzard_GamepadActionBars/ActionBar.lua"
    has(unit, "PageUnitMixin:GetActiveBar()\n\treturn self.activeBar;")
    has(unit, "PageUnitMixin:GetCurrentPage()\n\treturn self.PageTracker.currentPage;")
    has(bar, "GetActionButtonByIndex(inIndex)\n\treturn self.actionButtons[inIndex];")
    has(bar, "self.actionButtons[NUM_SLOTS_PER_GAMEPAD_ACTION_BAR_GROUP + i] = rightGroupButton;")
    has("Blizzard_GamepadActionBars/ActionBarButton.lua", "self:SetID(storageId or 0);")
    has("Blizzard_GamepadActionBars/PossessBar.lua",
      "self.actionButtons[i]:SetID(startingGamepadPetActionIndex + i - 1);")
  end)

  it("pointer reads are settable and reset", function()
    assert.same({ 0, 0 }, { _G.GetCursorPosition() })
    wow.SetCursorPosition(120, 80)
    assert.same({ 120, 80 }, { _G.GetCursorPosition() })
    assert.is_false(_G.IsMouseButtonDown("LeftButton"))
    wow.SetMouseButtonDown("LeftButton", true)
    assert.is_true(_G.IsMouseButtonDown("LeftButton"))
    assert.is_false(_G.IsMouseButtonDown("RightButton"))
    assert.is_true(_G.IsMouseButtonDown())
    wow.Reset()
    assert.same({ 0, 0 }, { _G.GetCursorPosition() })
    assert.is_false(_G.IsMouseButtonDown("LeftButton"))
  end)

  it("IsMouseOver is false unless SetMouseOver names a visible frame", function()
    local a, b = _G.CreateFrame("Frame"), _G.CreateFrame("Frame")
    assert.is_false(a:IsMouseOver())
    wow.SetMouseOver(a)
    assert.is_true(a:IsMouseOver())
    assert.is_false(b:IsMouseOver())
    a:Hide()
    assert.is_false(a:IsMouseOver())
    a:Show()
    wow.SetMouseOver()
    assert.is_false(a:IsMouseOver())
  end)

  it("GetEffectiveScale is 1 by default", function()
    assert.equal(1, _G.CreateFrame("Frame"):GetEffectiveScale())
  end)

  it("drag helpers run the scripts; DragStart only for a registered LeftButton", function()
    local frame = _G.CreateFrame("Button")
    local log = {}
    frame:SetScript("OnDragStart", function(_, button) log[#log + 1] = "start:" .. tostring(button) end)
    frame:SetScript("OnDragStop", function() log[#log + 1] = "stop" end)
    frame:SetScript("OnReceiveDrag", function() log[#log + 1] = "receive" end)
    frame:SetScript("OnMouseUp", function(_, button) log[#log + 1] = "up:" .. tostring(button) end)
    assert.is_false(wow.DragStart(frame))
    frame:RegisterForDrag("RightButton")
    assert.is_false(wow.DragStart(frame))
    frame:RegisterForDrag("LeftButton")
    assert.is_true(wow.DragStart(frame))
    assert.is_true(wow.DragStop(frame))
    assert.is_true(wow.ReceiveDrag(frame))
    assert.is_true(wow.MouseUp(frame))
    assert.is_true(wow.MouseUp(frame, "RightButton"))
    assert.same({ "start:LeftButton", "stop", "receive", "up:LeftButton", "up:RightButton" }, log)
    frame:Hide()
    assert.is_false(wow.DragStart(frame))
    assert.is_false(wow.ReceiveDrag(frame))
  end)

  it("a helper returns false for a frame without that script", function()
    local frame = _G.CreateFrame("Frame")
    frame:RegisterForDrag("LeftButton")
    assert.is_false(wow.DragStart(frame))
    assert.is_false(wow.MouseUp(frame))
  end)
end)

describe("wow_stubs commodity buy panel (spec 020 T1)", function()
  local ah, panel, display, box

  before_each(function()
    wow.Reset()
    ah = wow.MakeAuctionHouse()
    panel = wow.MakeCommoditiesBuyFrame(ah)
    display = panel.BuyDisplay
    box = display.QuantityInput.InputBox
  end)

  local function Loaded(supply, unitPrice)
    wow.SelectCommodity(ah, 2589, unitPrice)
    wow.SetCommoditySupply(ah, supply, unitPrice)
    wow.FireCommodityResults(ah, "received")
  end

  it("is hidden until the AH is in CommoditiesBuy mode, like the XML's hidden panel", function()
    assert.equal(panel, ah.CommoditiesBuyFrame)
    assert.is_false(panel:IsShown())
    wow.SelectCommodity(ah, 2589, 50)
    assert.is_true(panel:IsVisible())
    assert.equal(2589, panel:GetItemID())
    assert.equal(2589, display.ItemDisplay:GetItemID())
    ah.Tabs[1]:Click()
    assert.is_false(panel:IsShown())
  end)

  it("selecting starts at 1 with the minimum price, and showing resets resultsLoaded", function()
    display.resultsLoaded = true
    wow.SelectCommodity(ah, 2589, 50)
    assert.equal(1, display.QuantityInput:GetQuantity())
    assert.equal(50, display.UnitPrice:GetAmount())
    assert.equal(50, display.TotalPrice:GetAmount())
    assert.is_false(display.resultsLoaded)
  end)

  it("resultsLoaded is set by COMMODITY_SEARCH_RESULTS_RECEIVED while shown only", function()
    wow.FireCommodityResults(ah, "received")
    assert.is_false(display.resultsLoaded)
    wow.SelectCommodity(ah, 2589, 50)
    wow.FireCommodityResults(ah, "updated")
    assert.is_false(display.resultsLoaded)
    wow.FireCommodityResults(ah, "received")
    assert.is_true(display.resultsLoaded)
  end)

  it("typing runs the input callback: display and list update, capped at the supply", function()
    Loaded(20, 30)
    wow.TypeCommodityQuantity(ah, 7)
    assert.equal(7, display.QuantityInput:GetQuantity())
    assert.equal(30, display.UnitPrice:GetAmount())
    assert.equal(210, display.TotalPrice:GetAmount())
    assert.equal(7, panel.ItemList.quantitySelected)
    assert.is_true(display.BuyButton:IsEnabled())
    wow.TypeCommodityQuantity(ah, 25)
    assert.equal(20, display.QuantityInput:GetQuantity())
    assert.equal(600, display.TotalPrice:GetAmount())
  end)

  it("setting the quantity from code doesn't run the callback (OnTextChanged userInput false)", function()
    Loaded(20, 30)
    local calls = 0
    local original = box:GetInputChangedCallback()
    box:SetInputChangedCallback(function() calls = calls + 1; original() end)
    display.QuantityInput:SetQuantity(7)
    assert.equal(7, box:GetNumber())
    assert.equal("7", box:GetText())
    assert.equal(0, calls)
    assert.equal(30, display.TotalPrice:GetAmount()) -- unchanged: still the price for 1
    assert.is_nil(panel.ItemList.quantitySelected)
  end)

  it("set then calling the box's own callback ends in the same state as typing", function()
    Loaded(20, 30)
    wow.TypeCommodityQuantity(ah, 7)
    local typed = { display.QuantityInput:GetQuantity(), display.UnitPrice:GetAmount(),
      display.TotalPrice:GetAmount(), panel.ItemList.quantitySelected, display.BuyButton:IsEnabled() }
    wow.SelectCommodity(ah, 2590, 30)
    Loaded(20, 30)
    display.QuantityInput:SetQuantity(7)
    box:GetInputChangedCallback()()
    assert.same(typed, { display.QuantityInput:GetQuantity(), display.UnitPrice:GetAmount(),
      display.TotalPrice:GetAmount(), panel.ItemList.quantitySelected, display.BuyButton:IsEnabled() })
  end)

  it("a 0 clears the box; zero supply sets 0, no price and disables Buy", function()
    Loaded(0, 30)
    wow.TypeCommodityQuantity(ah, 5)
    assert.equal("", box:GetText())
    assert.equal(0, box:GetNumber())
    assert.equal(0, display.TotalPrice:GetAmount())
    assert.is_false(display.BuyButton:IsEnabled())
  end)

  it("before results load the price reads 0, as Blizzard's SetQuantitySelected does", function()
    wow.SelectCommodity(ah, 2589, 30)
    wow.TypeCommodityQuantity(ah, 4)
    assert.equal(4, display.QuantityInput:GetQuantity())
    assert.equal(0, display.TotalPrice:GetAmount())
  end)

  it("Buy is disabled when the total is more than the player's money", function()
    Loaded(20, 30)
    panel.money = 100
    wow.TypeCommodityQuantity(ah, 4)
    assert.is_false(display.BuyButton:IsEnabled())
    assert.equal("Not enough money", display.BuyButton.disableTooltipTitle)
  end)

  it("Buy starts the purchase with the panel's quantity and prices", function()
    Loaded(20, 30)
    wow.TypeCommodityQuantity(ah, 3)
    display.BuyButton:Click()
    assert.same({ itemID = 2589, quantity = 3, unitPrice = 30, totalPrice = 90, secure = false },
      panel.purchaseStarts[1])
    assert.is_true(ah.BuyDialog:IsShown())
  end)

  it("COMMODITY_PURCHASE_SUCCEEDED resets to 1 and announces it", function()
    Loaded(20, 30)
    wow.TypeCommodityQuantity(ah, 3)
    wow.FireEvent("COMMODITY_PURCHASE_SUCCEEDED")
    assert.equal(1, display.QuantityInput:GetQuantity())
    assert.equal(1, panel.ItemList.quantitySelected)
  end)

  it("hiding unregisters the display and list from the quantity event", function()
    Loaded(20, 30)
    ah.Tabs[1]:Click()
    ah:TriggerEvent("CommoditiesQuantitySelectionChanged", 9)
    assert.is_nil(panel.ItemList.quantitySelected)
    assert.is_false(display:IsEventRegistered("COMMODITY_SEARCH_RESULTS_RECEIVED"))
  end)

  it("the C_AuctionHouse answers follow the panel and are recorded as reads", function()
    wow.SelectCommodity(ah, 2589, 30)
    local api = _G.C_AuctionHouse
    assert.is_false(api.HasSearchResults(api.MakeItemKey(2589)))
    assert.equal(0, api.GetCommoditySearchResultsQuantity(2589))
    wow.SetCommoditySupply(ah, 12, 30)
    assert.is_true(api.HasSearchResults(api.MakeItemKey(2589)))
    assert.equal(12, api.GetCommoditySearchResultsQuantity(2589))
    assert.equal(0, api.GetCommoditySearchResultsQuantity(1))
    assert.same({ itemID = 2589, itemLevel = 0, itemSuffix = 0, battlePetSpeciesID = 0 }, api.MakeItemKey(2589))
    -- The function is read before its argument is evaluated.
    assert.same({ "HasSearchResults", "MakeItemKey", "GetCommoditySearchResultsQuantity",
      "HasSearchResults", "MakeItemKey", "GetCommoditySearchResultsQuantity", "GetCommoditySearchResultsQuantity",
      "MakeItemKey" }, wow.auctionHouseAPIReads)
  end)

  it("the panel itself never reads C_AuctionHouse", function()
    Loaded(20, 30)
    wow.TypeCommodityQuantity(ah, 7)
    display.BuyButton:Click()
    wow.FireEvent("COMMODITY_PURCHASE_SUCCEEDED")
    assert.same({}, wow.auctionHouseAPIReads)
  end)

  it("a different item drops the old search results", function()
    Loaded(20, 30)
    wow.SelectCommodity(ah, 2590, 30)
    assert.is_false(panel.searchResults)
  end)

  describe("fidelity against Blizzard's export", function()
    local function Read(file)
      local f = assert(io.open(wow.BlizzardUIPath() .. "/Blizzard_AuctionHouseUI/Shared/" .. file, "r"))
      local text = f:read("*a")
      f:close()
      return text
    end

    it("the export has the panel structure and calls the fake mirrors", function()
      if not wow.HasBlizzardUI() then pending(wow.BLIZZARD_UI_MISSING) end
      local buyLua, buyXml = Read("Blizzard_AuctionHouseCommoditiesBuyFrame.lua"),
        Read("Blizzard_AuctionHouseCommoditiesBuyFrame.xml")
      local shared, sell = Read("Blizzard_AuctionHouseSharedTemplates.lua"), Read("Blizzard_AuctionHouseSellFrame.lua")
      local sharedXml = Read("Blizzard_AuctionHouseSharedTemplates.xml")
      local frameXml = Read("Blizzard_AuctionHouseFrame.xml")
      local frameLua = Read("Blizzard_AuctionHouseFrame.lua")
      local function has(text, needle)
        assert.is_truthy(text:find(needle, 1, true), "missing in export: " .. needle)
      end
      has(frameXml, 'parentKey="CommoditiesBuyFrame" inherits="AuctionHouseCommoditiesBuyFrameTemplate" hidden="true"')
      has(frameLua, '"CommoditiesQuantitySelectionChanged",')
      has(buyXml, 'parentKey="BuyDisplay"')
      has(buyXml, 'parentKey="ItemDisplay"')
      has(buyXml, 'parentKey="QuantityInput"')
      has(buyXml, 'parentKey="UnitPrice"')
      has(buyXml, 'parentKey="TotalPrice"')
      has(buyXml, 'parentKey="BuyButton"')
      has(buyLua, "self.QuantityInput:SetInputChangedCallback(QuantityInputChanged);")
      has(buyLua, "self.resultsLoaded = false;")
      has(buyLua, "self.resultsLoaded = true;")
      has(buyLua, "function AuctionHouseCommoditiesBuyDisplayMixin:SetQuantitySelected(quantity)")
      has(buyLua, "if self.oldQuantitySelected ~= quantity then")
      has(sell, "function AuctionHouseAlignedQuantityInputFrameMixin:SetQuantity(quantity)")
      has(sell, "self.InputBox:SetNumber(quantity);")
      has(sell, "return self.InputBox:GetNumber();")
      has(shared, "function AuctionHouseQuantityInputBoxMixin:GetInputChangedCallback()")
      has(shared, "if userInput and self.inputChangedCallback then")
      has(sharedXml, 'name="AuctionHouseQuantityInputEditBoxTemplate" letters="8" numeric="true" autoFocus="false"')
    end)
  end)
end)

describe("wow_stubs clip frame and mouse wheel (spec 020 T2)", function()
  local frame

  before_each(function()
    wow.Reset()
    frame = CreateFrame("Frame", nil, UIParent)
  end)

  it("SetClipsChildren is off by default and records the flag", function()
    assert.is_false(frame:GetClipsChildren())
    frame:SetClipsChildren(true)
    assert.is_true(frame:GetClipsChildren())
    frame:SetClipsChildren(false)
    assert.is_false(frame:GetClipsChildren())
  end)

  it("OnMouseWheel only fires once the wheel is enabled, separately from EnableMouse", function()
    local seen = {}
    frame:SetScript("OnMouseWheel", function(_, delta) seen[#seen + 1] = delta end)
    frame:EnableMouse(true)
    assert.is_false(wow.MouseWheel(frame, 1))
    frame:EnableMouseWheel(true)
    assert.is_true(frame:IsMouseWheelEnabled())
    assert.is_true(wow.MouseWheel(frame, -1))
    assert.same({ -1 }, seen)
  end)

  it("does not deliver the wheel to a hidden frame", function()
    local n = 0
    frame:SetScript("OnMouseWheel", function() n = n + 1 end)
    frame:EnableMouseWheel(true)
    frame:Hide()
    assert.is_false(wow.MouseWheel(frame, 1))
    assert.equal(0, n)
  end)

  it("EnableMouseWheel is refused on a protected frame in combat, like the API docs say", function()
    local secure = CreateFrame("Button", nil, UIParent, "SecureActionButtonTemplate")
    wow.inCombat = true
    secure:EnableMouseWheel(true)
    wow.inCombat = false
    assert.is_false(secure:IsMouseWheelEnabled())
    assert.equal("EnableMouseWheel", wow.blocked[#wow.blocked].kind)
  end)

  it("MouseDown needs EnableMouse and runs OnMouseDown with the button", function()
    local seen
    frame:SetScript("OnMouseDown", function(_, button) seen = button end)
    assert.is_false(wow.MouseDown(frame))
    frame:EnableMouse(true)
    assert.is_true(wow.MouseDown(frame))
    assert.equal("LeftButton", seen)
    wow.MouseDown(frame, "RightButton")
    assert.equal("RightButton", seen)
  end)

  it("SetHitRectInsets records left, right, top, bottom", function()
    assert.same({ 0, 0, 0, 0 }, { frame:GetHitRectInsets() })
    frame:SetHitRectInsets(-4, -3, -2, -1)
    assert.same({ -4, -3, -2, -1 }, { frame:GetHitRectInsets() })
  end)

  describe("fidelity against Blizzard's export", function()
    local base = wow.BlizzardUIPath and wow.BlizzardUIPath()

    local function Read(relative)
      local file = base and io.open(base .. "/" .. relative, "r")
      if not file then return nil end
      local text = file:read("*a")
      file:close()
      return text
    end

    it("matches the API docs and Blizzard's wheel direction", function()
      local frameDocs = Read("Blizzard_APIDocumentationGenerated/SimpleFrameAPIDocumentation.lua")
      local regionDocs = Read("Blizzard_APIDocumentationGenerated/SimpleScriptRegionAPIDocumentation.lua")
      local controller = Read("Blizzard_SharedXML/Shared/Scroll/ScrollController.lua")
      if not (frameDocs and regionDocs and controller) then return pending("Blizzard UI export not available") end
      assert.is_truthy(frameDocs:find('Name = "SetClipsChildren"', 1, true))
      assert.is_truthy(frameDocs:find('Name = "SetHitRectInsets"', 1, true))
      assert.is_truthy(regionDocs:find('Name = "EnableMouseWheel"', 1, true))
      -- EnableMouseWheel is IsProtectedFunction (the stub refuses it on protected frames in combat).
      local at = regionDocs:find('Name = "EnableMouseWheel"', 1, true)
      assert.is_truthy(regionDocs:sub(at, at + 120):find("IsProtectedFunction = true", 1, true))
      -- A negative wheel value scrolls towards the end, otherwise towards the start.
      assert.is_truthy(controller:find("if value < 0 then", 1, true))
      assert.is_truthy(controller:find("self:ScrollIncrease(panFactor)", 1, true))
    end)
  end)
end)

describe("wow_stubs CVar reads (spec 020 T4)", function()
  before_each(function() wow.Reset() end)

  it("GetCVar returns the value string, the default when unset, nil when unknown", function()
    wow.cvarDefaults.Speed = "500"
    assert.equal("500", GetCVar("Speed"))
    wow.cvars.Speed = "700"
    assert.equal("700", GetCVar("Speed"))
    assert.is_nil(GetCVar("NoSuchCVar"))
  end)

  it("GetCVarDefault returns the default and raises for an unknown CVar", function()
    wow.cvarDefaults.Speed = "500"
    assert.equal("500", _G.GetCVarDefault("Speed"))
    assert.has_error(function() _G.GetCVarDefault("NoSuchCVar") end)
  end)

  it("GetCVarNumberOrDefault: the value as a number, else the default as a number", function()
    wow.cvars.Speed, wow.cvarDefaults.Speed = "700", "500"
    assert.equal(700, GetCVarNumberOrDefault("Speed"))
    wow.cvars.Speed = "fast"
    assert.equal(500, GetCVarNumberOrDefault("Speed"))
    assert.has_error(function() GetCVarNumberOrDefault("NoSuchCVar") end)
  end)

  it("Reset empties both tables (but for GamePadStickAxisButtons' default)", function()
    wow.cvars.Speed, wow.cvarDefaults.Speed = "700", "500"
    wow.cvars.GamePadStickAxisButtons = "1"
    _G.C_CVar.SetCVar("GamePadStickAxisButtons", "1")
    wow.Reset()
    assert.is_nil(GetCVar("Speed"))
    assert.equal("0", GetCVar("GamePadStickAxisButtons"))
    assert.same({}, wow.cvarSets)
  end)

  -- Spec 026 T1. CVarDocumentation.lua: C_CVar.GetCVar(name) -> value (string, nilable);
  -- C_CVar.SetCVar(name, value) -> success (bool), RequiresValidAndPublicCVar.
  it("C_CVar.GetCVar reads the same tables as GetCVar; GamePadStickAxisButtons starts at \"0\"", function()
    assert.equal("0", _G.C_CVar.GetCVar("GamePadStickAxisButtons"))
    wow.cvarDefaults.Speed = "500"
    assert.equal("500", _G.C_CVar.GetCVar("Speed"))
    wow.cvars.Speed = "700"
    assert.equal("700", _G.C_CVar.GetCVar("Speed"))
    assert.is_nil(_G.C_CVar.GetCVar("NoSuchCVar"))
  end)

  it("C_CVar.SetCVar sets the shared value, returns true, records inCombat, and raises for an unknown CVar", function()
    assert.is_true(_G.C_CVar.SetCVar("GamePadStickAxisButtons", "1"))
    assert.equal("1", GetCVar("GamePadStickAxisButtons"))
    wow.inCombat = true
    _G.C_CVar.SetCVar("GamePadStickAxisButtons", "0")
    assert.same({ { name = "GamePadStickAxisButtons", value = "1", inCombat = false },
      { name = "GamePadStickAxisButtons", value = "0", inCombat = true } }, wow.cvarSets)
    assert.has_error(function() _G.C_CVar.SetCVar("NoSuchCVar", "1") end)
    assert.has_error(function() _G.C_CVar.SetCVar("GamePadStickAxisButtons", 1) end)
    assert.equal(2, #wow.cvarSets)
    _G.C_CVar.SetCVar("GamePadStickAxisButtons", nil) -- nil: back to the default
    assert.equal("0", _G.C_CVar.GetCVar("GamePadStickAxisButtons"))
  end)

  -- CVarDocumentation.lua: C_CVar.AreCVarsLoaded() -> loaded (bool, not nilable).
  it("C_CVar.AreCVarsLoaded returns true after Reset, false while wow.cvarValuesLoaded is false", function()
    assert.is_true(_G.C_CVar.AreCVarsLoaded())
    wow.cvarValuesLoaded = false
    assert.is_false(_G.C_CVar.AreCVarsLoaded())
    wow.Reset()
    assert.is_true(wow.cvarValuesLoaded)
    assert.is_true(_G.C_CVar.AreCVarsLoaded())
  end)
end)

describe("wow_stubs Auction House lists and smart navigation (spec 021 T2)", function()
  before_each(function() wow.Reset() end)

  describe("MakeAuctionHouseLists", function()
    local ah, lists

    before_each(function()
      ah = wow.MakeAuctionHouse()
      lists = wow.MakeAuctionHouseLists(ah)
    end)

    it("puts each list at its export path, with the XML's hidden states", function()
      assert.equal(lists.browse, ah.BrowseResultsFrame.ItemList)
      assert.equal(lists.commoditiesBuy, ah.CommoditiesBuyFrame.ItemList)
      assert.equal(lists.itemBuy, ah.ItemBuyFrame.ItemList)
      assert.equal(lists.commoditiesSell, ah.CommoditiesSellList)
      assert.equal(lists.itemSell, ah.ItemSellList)
      assert.equal(lists.allAuctions, ah.AuctionsFrame.AllAuctionsList)
      assert.equal(lists.auctionsItem, ah.AuctionsFrame.ItemList)
      assert.equal(lists.auctionsCommodities, ah.AuctionsFrame.CommoditiesList)
      assert.equal(lists.bids, ah.AuctionsFrame.BidsList)
      assert.equal(lists.categories, ah.CategoriesList)
      for _, panel in ipairs({ "BrowseResultsFrame", "CommoditiesBuyFrame", "ItemBuyFrame", "AuctionsFrame" }) do
        assert.is_false(ah[panel]:IsShown(), panel)
      end
      for _, name in ipairs({ "commoditiesSell", "itemSell", "auctionsItem", "auctionsCommodities", "categories" }) do
        assert.is_false(lists[name]:IsShown(), name)
      end
      for _, name in ipairs({ "browse", "commoditiesBuy", "itemBuy", "allAuctions", "bids" }) do
        assert.is_true(lists[name]:IsShown(), name)
        assert.is_false(lists[name]:IsVisible(), name) -- its panel is hidden
      end
    end)

    it("each list has a ScrollBox with rows in its scroll target and ScrollBar.Track.Thumb", function()
      for _, name in ipairs(wow.AUCTION_HOUSE_LIST_NAMES) do
        local list = lists[name]
        assert.equal(list, list.ScrollBox:GetParent())
        assert.equal(list.ScrollBox, list.ScrollBox.ScrollTarget:GetParent())
        assert.equal(3, #list.rows)
        for _, row in ipairs(list.rows) do assert.equal(list.ScrollBox.ScrollTarget, row:GetParent()) end
        assert.equal(list, list.ScrollBar:GetParent())
        assert.equal(list.ScrollBar.Track, list.ScrollBar.Track.Thumb:GetParent())
        assert.equal("Button", list.ScrollBar.Track.Thumb.frameType)
      end
    end)

    it("keeps a commodity buy panel from MakeCommoditiesBuyFrame", function()
      wow.Reset()
      ah = wow.MakeAuctionHouse()
      local panel = wow.MakeCommoditiesBuyFrame(ah)
      local itemList = panel.ItemList
      lists = wow.MakeAuctionHouseLists(ah)
      assert.equal(panel, ah.CommoditiesBuyFrame)
      assert.equal(itemList, lists.commoditiesBuy)
      assert.truthy(itemList.ScrollBox)
    end)

    it("SetAuctionHouseListShown shows the list and its panel, and hides only the list", function()
      wow.SetAuctionHouseListShown(lists.bids, true)
      assert.is_true(lists.bids:IsVisible())
      assert.is_true(ah.AuctionsFrame:IsShown())
      wow.SetAuctionHouseListShown(lists.bids, false)
      assert.is_false(lists.bids:IsShown())
      assert.is_true(ah.AuctionsFrame:IsShown())
      wow.SetAuctionHouseListShown(lists.categories, true)
      assert.is_true(lists.categories:IsVisible())
    end)

    it("ScrollBox maths: offset = range * percentage; SetScrollPercentage records, clamps, skips tiny steps", function()
      local box = lists.browse.ScrollBox
      assert.equal(0, box:GetDerivedScrollRange())
      assert.equal(0, box:GetDerivedScrollOffset())
      wow.SetListScroll(lists.browse, 1000, 250)
      assert.equal(1000, box:GetDerivedScrollRange())
      assert.equal(250, box:GetDerivedScrollOffset())
      box:SetScrollPercentage(0.5)
      assert.equal(500, box:GetDerivedScrollOffset())
      box:SetScrollPercentage(1.5, true)
      assert.equal(1000, box:GetDerivedScrollOffset())
      box:SetScrollPercentage(-1)
      assert.equal(0, box:GetDerivedScrollOffset())
      box:SetScrollPercentage(0.0000001) -- within MathUtil.Epsilon: no change
      assert.equal(0, box.percentage)
      assert.equal(4, #box.percentageCalls)
      assert.same({ percentage = 1.5, noInterpolation = true, inCombat = false }, box.percentageCalls[2])
      box.offsetOverride = "odd"
      assert.equal("odd", box:GetDerivedScrollOffset())
      wow.SetListScroll(lists.browse, 0, 50)
      assert.equal(0, box.percentage)
    end)
  end)

  describe("MakeSmartNavigation", function()
    it("is absent until made, and Reset removes it", function()
      assert.is_nil(_G.SmartNavigation)
      wow.MakeSmartNavigation()
      assert.truthy(_G.SmartNavigation)
      wow.Reset()
      assert.is_nil(_G.SmartNavigation)
      assert.has_error(function() wow.SetSmartNavigationButton(nil) end)
    end)

    it("GetCurrentButton and rightStickScrolling answer from the helpers; reads are logged", function()
      local nav = wow.MakeSmartNavigation()
      assert.is_nil(nav:GetCurrentButton())
      assert.is_false(nav.rightStickScrolling) -- Blizzard's start value
      local button = CreateFrame("Button")
      wow.SetSmartNavigationButton(button)
      wow.SetSmartNavigationScrolling(true)
      assert.equal(button, nav:GetCurrentButton())
      assert.equal(button, nav.currentButton)
      assert.is_true(nav.rightStickScrolling)
      assert.is_nil(nav.activeInfo)
      assert.same({ "GetCurrentButton", "rightStickScrolling", "GetCurrentButton", "currentButton",
        "rightStickScrolling", "activeInfo" }, wow.smartNavigationReads)
      assert.has_error(function() nav.GetCurrentButton() end) -- a method, like the mixin's
    end)

    it("every other method is a recorder that raises, and every write raises", function()
      local nav = wow.MakeSmartNavigation()
      assert.has_error(function() nav:SelectButton(CreateFrame("Button")) end)
      assert.has_error(function() nav:SetRightStickScrollingEnabled(true) end)
      assert.has_error(function() nav:SelectFirstButton() end)
      assert.same({ "SelectButton", "SetRightStickScrollingEnabled", "SelectFirstButton" },
        wow.smartNavigationCalls)
      assert.has_error(function() nav.rightStickScrolling = true end)
      assert.has_error(function() nav.x = 1 end)
      assert.equal(2, #wow.smartNavigationWrites)
      assert.same({ key = "rightStickScrolling", value = true }, wow.smartNavigationWrites[1])
      assert.is_false(nav.rightStickScrolling)
      assert.same({}, wow.smartNavigationScrollCalls)
      wow.Reset()
      assert.same({}, wow.smartNavigationReads)
      assert.same({}, wow.smartNavigationCalls)
      assert.same({}, wow.smartNavigationWrites)
    end)
  end)

  describe("MakeSmartNavigation scroll registration (spec 021 rev 2)", function()
    local nav, ah, box, other

    before_each(function()
      nav = wow.MakeSmartNavigation()
      ah, box, other = CreateFrame("Frame"), CreateFrame("Frame"), CreateFrame("Frame")
    end)

    it("GetActiveFrame is a method that answers the active frame, nil at start", function()
      assert.is_nil(nav:GetActiveFrame())
      wow.SetSmartNavigationActiveFrame(ah)
      assert.equal(ah, nav:GetActiveFrame())
      assert.has_error(function() nav.GetActiveFrame() end)
      assert.same({ "GetActiveFrame", "GetActiveFrame", "GetActiveFrame" }, wow.smartNavigationReads)
      assert.same({}, wow.smartNavigationCalls)
    end)

    it("SetScrollFrameForFrame is a method; every call is recorded", function()
      nav:SetScrollFrameForFrame(ah, box)
      assert.equal(1, #wow.smartNavigationScrollCalls)
      local call = wow.smartNavigationScrollCalls[1]
      assert.equal(ah, call.frame)
      assert.equal(box, call.box)
      assert.is_false(call.inCombat)
      assert.is_nil(call.refused)
      assert.has_error(function() nav.SetScrollFrameForFrame(ah, box) end)
      assert.same({}, wow.smartNavigationCalls)
      assert.same({}, wow.blocked)
    end)

    it("with no panel the call does nothing (GetPanelInfo never creates)", function()
      nav:SetScrollFrameForFrame(ah, box)
      assert.is_nil(wow.GetSmartNavigationPanel(ah))
      assert.is_false(nav.rightStickScrolling)
    end)

    it("on the active panel the flag turns on with a box and off with nil", function()
      wow.SetSmartNavigationPanel(ah, true)
      wow.SetSmartNavigationActiveFrame(ah)
      assert.is_false(nav.rightStickScrolling)
      nav:SetScrollFrameForFrame(ah, box)
      assert.equal(box, wow.GetSmartNavigationPanel(ah).currentScrollFrame)
      assert.is_true(nav.rightStickScrolling)
      nav:SetScrollFrameForFrame(ah, nil)
      assert.is_nil(wow.GetSmartNavigationPanel(ah).currentScrollFrame)
      assert.is_false(nav.rightStickScrolling)
    end)

    it("on a non-active panel it stores the box but leaves the flag; activating turns it on", function()
      wow.SetSmartNavigationPanel(ah, true)
      wow.SetSmartNavigationActiveFrame(other)
      nav:SetScrollFrameForFrame(ah, box)
      assert.equal(box, wow.GetSmartNavigationPanel(ah).currentScrollFrame)
      assert.is_false(nav.rightStickScrolling)
      wow.SetSmartNavigationActiveFrame(ah)
      assert.is_true(nav.rightStickScrolling)
      wow.SetSmartNavigationActiveFrame(other) -- other has no scroll frame
      assert.is_false(nav.rightStickScrolling)
      wow.SetSmartNavigationActiveFrame(ah)
      wow.SetSmartNavigationActiveFrame(nil)
      assert.is_nil(nav:GetActiveFrame())
      assert.is_false(nav.rightStickScrolling)
    end)

    it("the same value again is a no-op; the same active frame again changes nothing", function()
      wow.SetSmartNavigationActiveFrame(ah) -- creates the empty panel, as Blizzard's active info is one
      assert.same({}, wow.GetSmartNavigationPanel(ah))
      nav:SetScrollFrameForFrame(ah, box)
      wow.SetSmartNavigationScrolling(false) -- something else turned the flag off
      nav:SetScrollFrameForFrame(ah, box)
      assert.is_false(nav.rightStickScrolling) -- no change, so the flag isn't touched
      wow.SetSmartNavigationActiveFrame(ah)
      assert.is_false(nav.rightStickScrolling)
      assert.equal(2, #wow.smartNavigationScrollCalls)
    end)

    it("dropping and re-adding a panel gives an empty one; dropping the active panel clears it", function()
      wow.SetSmartNavigationActiveFrame(ah)
      nav:SetScrollFrameForFrame(ah, box)
      assert.is_true(nav.rightStickScrolling)
      wow.SetSmartNavigationPanel(ah, false)
      assert.is_nil(wow.GetSmartNavigationPanel(ah))
      assert.is_nil(nav:GetActiveFrame())
      assert.is_false(nav.rightStickScrolling)
      wow.SetSmartNavigationPanel(ah, true)
      assert.same({}, wow.GetSmartNavigationPanel(ah))
      wow.SetSmartNavigationPanel(ah, true) -- adding again keeps the panel
      nav:SetScrollFrameForFrame(ah, box)
      local panel = wow.GetSmartNavigationPanel(ah)
      wow.SetSmartNavigationPanel(ah, true)
      assert.equal(panel, wow.GetSmartNavigationPanel(ah))
      assert.equal(box, panel.currentScrollFrame)
    end)

    it("in combat the call is refused: recorded, logged in wow.blocked, nothing changes", function()
      wow.SetSmartNavigationActiveFrame(ah)
      wow.inCombat = true
      nav:SetScrollFrameForFrame(ah, box)
      assert.is_true(wow.smartNavigationScrollCalls[1].refused)
      assert.is_true(wow.smartNavigationScrollCalls[1].inCombat)
      assert.same({ { kind = "SetScrollFrameForFrame", inCombat = true } }, wow.blocked)
      assert.is_nil(wow.GetSmartNavigationPanel(ah).currentScrollFrame)
      assert.is_false(nav.rightStickScrolling)
    end)

    it("under the stub's Combat restriction the call is refused too; other types don't refuse", function()
      wow.InstallRestrictedActions()
      wow.SetSmartNavigationActiveFrame(ah)
      wow.SetAddOnRestriction(Enum.AddOnRestrictionType.Encounter, true)
      nav:SetScrollFrameForFrame(ah, box)
      assert.is_nil(wow.smartNavigationScrollCalls[1].refused)
      assert.is_true(nav.rightStickScrolling)
      wow.SetAddOnRestriction(Enum.AddOnRestrictionType.Combat, true)
      wow.restrictionRaises = true -- the wrapper reads the state, not Sofabound's raising function
      nav:SetScrollFrameForFrame(ah, nil)
      local call = wow.smartNavigationScrollCalls[2]
      assert.is_true(call.refused)
      assert.is_false(call.inCombat)
      assert.same({ { kind = "SetScrollFrameForFrame", inCombat = true } }, wow.blocked)
      assert.equal(box, wow.GetSmartNavigationPanel(ah).currentScrollFrame)
      assert.is_true(nav.rightStickScrolling)
      assert.same({}, wow.restrictionReads)
    end)

    it("Reset clears the scroll calls, panels and active frame", function()
      wow.SetSmartNavigationActiveFrame(ah)
      nav:SetScrollFrameForFrame(ah, box)
      wow.Reset()
      assert.same({}, wow.smartNavigationScrollCalls)
      assert.has_error(function() wow.GetSmartNavigationPanel(ah) end)
      assert.has_error(function() wow.SetSmartNavigationActiveFrame(ah) end)
      assert.has_error(function() wow.SetSmartNavigationPanel(ah, true) end)
      wow.MakeSmartNavigation()
      assert.is_nil(_G.SmartNavigation:GetActiveFrame())
      assert.is_nil(wow.GetSmartNavigationPanel(ah))
    end)
  end)

  describe("InstallRestrictedActions", function()
    it("is absent until installed, and Reset removes it", function()
      assert.is_nil(_G.C_RestrictedActions)
      assert.is_nil(_G.Enum)
      assert.has_error(function() wow.SetAddOnRestriction(0, true) end)
      wow.InstallRestrictedActions()
      assert.truthy(_G.C_RestrictedActions)
      assert.same({ Combat = 0, Encounter = 1, ChallengeMode = 2, PvPMatch = 3, Map = 4, Chat = 5 },
        Enum.AddOnRestrictionType)
      wow.SetAddOnRestriction(0, true)
      wow.restrictionRaises = true
      assert.is_false(pcall(_G.C_RestrictedActions.IsAddOnRestrictionActive, 0))
      assert.equal(1, #wow.restrictionReads)
      wow.Reset()
      assert.is_nil(_G.C_RestrictedActions)
      assert.is_nil(_G.Enum)
      assert.same({}, wow.restrictionReads)
      assert.is_false(wow.restrictionRaises)
      assert.has_error(function() wow.SetAddOnRestriction(0, true) end)
    end)

    it("answers a plain boolean per type, all false at start, and logs each read", function()
      wow.InstallRestrictedActions()
      local api, types = _G.C_RestrictedActions, Enum.AddOnRestrictionType
      for _, value in pairs(types) do assert.is_false(api.IsAddOnRestrictionActive(value)) end
      wow.SetAddOnRestriction(types.Combat, true)
      assert.is_true(api.IsAddOnRestrictionActive(types.Combat))
      assert.is_false(api.IsAddOnRestrictionActive(types.Encounter))
      wow.SetAddOnRestriction(types.Combat, 1) -- any value, for non-boolean tests
      assert.equal(1, api.IsAddOnRestrictionActive(types.Combat))
      assert.equal(9, #wow.restrictionReads)
      assert.same({ type = types.Encounter }, wow.restrictionReads[8])
    end)

    it("raises when told to (the pcall path)", function()
      wow.InstallRestrictedActions()
      wow.restrictionRaises = true
      assert.has_error(function() _G.C_RestrictedActions.IsAddOnRestrictionActive(0) end)
      assert.equal(1, #wow.restrictionReads)
    end)

    it("keeps its Enum entry when InstallGamepadUI runs later, and adds to an existing Enum", function()
      wow.InstallRestrictedActions()
      wow.InstallGamepadUI()
      assert.equal(0, Enum.AddOnRestrictionType.Combat)
      assert.truthy(Enum.InputDeviceInterfaceType)
      wow.Reset()
      wow.InstallGamepadUI()
      assert.is_nil(Enum.AddOnRestrictionType)
      wow.InstallRestrictedActions()
      assert.equal(0, Enum.AddOnRestrictionType.Combat)
      assert.truthy(Enum.InputDeviceInterfaceType)
    end)
  end)

  describe("fidelity against Blizzard's export", function()
    local function Read(path)
      local f = assert(io.open(wow.BlizzardUIPath() .. "/" .. path, "r"))
      local text = f:read("*a")
      f:close()
      return text
    end
    local function has(text, needle)
      assert.is_truthy(text:find(needle, 1, true), "missing in export: " .. needle)
    end

    it("the AH lists sit where the fake puts them, each with a ScrollBox and a MinimalScrollBar", function()
      if not wow.HasBlizzardUI() then pending(wow.BLIZZARD_UI_MISSING) end
      local AH = "Blizzard_AuctionHouseUI/"
      local frameXml = Read(AH .. "Shared/Blizzard_AuctionHouseFrame.xml")
      has(frameXml, '<Frame parentKey="CategoriesList" inherits="AuctionHouseCategoriesListTemplate" hidden="true">')
      has(frameXml,
        '<Frame parentKey="BrowseResultsFrame" inherits="AuctionHouseBrowseResultsFrameTemplate" hidden="true">')
      has(frameXml,
        '<Frame parentKey="CommoditiesBuyFrame" inherits="AuctionHouseCommoditiesBuyFrameTemplate" hidden="true">')
      has(frameXml, '<Frame parentKey="ItemBuyFrame" inherits="AuctionHouseItemBuyFrameTemplate" hidden="true">')
      has(frameXml, '<Frame parentKey="ItemSellList" inherits="AuctionHouseItemListTemplate" hidden="true">')
      has(frameXml,
        '<Frame parentKey="CommoditiesSellList" inherits="AuctionHouseCommoditiesSellListTemplate" hidden="true">')
      has(frameXml, 'parentKey="AuctionsFrame" inherits="AuctionHouseAuctionsFrameTemplate" hidden="true">')
      has(Read(AH .. "Shared/Blizzard_AuctionHouseBrowseResultsFrame.xml"),
        '<Frame parentKey="ItemList" inherits="AuctionHouseItemListTemplate">')
      has(Read(AH .. "Shared/Blizzard_AuctionHouseCommoditiesBuyFrame.xml"),
        '<Frame parentKey="ItemList" inherits="AuctionHouseCommoditiesBuyListTemplate">')
      has(Read(AH .. "Shared/Blizzard_AuctionHouseItemBuyFrame.xml"),
        '<Frame parentKey="ItemList" inherits="AuctionHouseItemListTemplate">')
      local auctions = Read(AH .. "Mainline/Blizzard_AuctionHouseAuctionsFrame.xml")
      has(auctions, '<Frame parentKey="AllAuctionsList" inherits="AuctionHouseItemListTemplate">')
      has(auctions, '<Frame parentKey="BidsList" inherits="AuctionHouseItemListTemplate">')
      has(auctions, '<Frame parentKey="ItemList" inherits="AuctionHouseItemListTemplate" hidden="true">')
      has(auctions, '<Frame parentKey="CommoditiesList" inherits="AuctionHouseCommoditiesListTemplate" hidden="true">')
      -- Every list template derives from the item list (or is the categories list); both have the parts.
      has(Read(AH .. "Shared/Blizzard_AuctionHouseCommoditiesList.xml"),
        'name="AuctionHouseCommoditiesListTemplate" mixin="AuctionHouseCommoditiesListMixin" '
        .. 'inherits="AuctionHouseItemListTemplate"')
      local listFiles = {
        "Mainline/Blizzard_AuctionHouseItemList.xml", "Mainline/Blizzard_AuctionHouseCategoriesList.xml",
      }
      for _, file in ipairs(listFiles) do
        local xml = Read(AH .. file)
        has(xml, '<Frame parentKey="ScrollBox" inherits="WowScrollBoxList">')
        has(xml, '<EventFrame parentKey="ScrollBar" inherits="MinimalScrollBar">')
      end
      local bar = Read("Blizzard_SharedXML/Shared/Scroll/MinimalScrollBar.xml")
      has(bar, '<Frame parentKey="Track" enableMouse="true">')
      has(bar, '<EventButton parentKey="Thumb" mixin="MinimalScrollBarThumbScriptsMixin" enableMouse="true">')
      has(Read("Blizzard_SharedXML/Shared/Scroll/ScrollBox.xml"),
        '<EventFrame parentKey="ScrollTarget" useParentLevel="true">')
      has(Read("Blizzard_SharedXML/Shared/Scroll/ScrollBoxListView.lua"),
        "self.frameFactory:Create(self:GetScrollTarget(), frameTemplateOrFrameType, self.frameFactoryResetter)")
    end)

    it("the ScrollBox maths matches ScrollBox.lua / ScrollController.lua", function()
      if not wow.HasBlizzardUI() then pending(wow.BLIZZARD_UI_MISSING) end
      local box = Read("Blizzard_SharedXML/Shared/Scroll/ScrollBox.lua")
      has(box, "function ScrollBoxBaseMixin:SetScrollPercentage(scrollPercentage, noInterpolation)")
      has(box, "if not ApproximatelyEqual(self:GetScrollPercentage(), scrollPercentage) then")
      has(box, "return math.max(0, derivedExtent - visibleExtent);")
      has(box, "return self:GetDerivedScrollRange() * self:GetScrollPercentage();")
      local controller = Read("Blizzard_SharedXML/Shared/Scroll/ScrollController.lua")
      has(controller, "self.scrollPercentage = Saturate(scrollPercentage);")
      has(controller, "return self.scrollPercentage or 0;")
      has(Read("Blizzard_SharedXMLBase/MathUtil.lua"), "Epsilon = .000001,")
    end)

    it("smart navigation: the global frame, GetCurrentButton, the scrolling flag and how Blizzard scrolls", function()
      if not wow.HasBlizzardUI() then pending(wow.BLIZZARD_UI_MISSING) end
      local D = "Blizzard_GamepadSmartNavigation/"
      has(Read(D .. "SmartNavigation.xml"),
        '<Frame name="SmartNavigation" parent="UIParent" hidden="true" mixin="SmartNavigationMixin">')
      local lua = Read(D .. "SmartNavigation.lua")
      assert.truthy(lua:find("function SmartNavigationMixin:GetCurrentButton%(%)%s*return self%.currentButton;%s*end"),
        "GetCurrentButton only returns self.currentButton")
      has(lua, "self.rightStickScrolling = false;")
      has(lua, "self.rightStickScrolling = inEnable;")
      -- The only writer of the flag is SetRightStickScrollingEnabled.
      local _, writes = lua:gsub("self%.rightStickScrolling = ", "")
      assert.equal(2, writes)
      -- Blizzard scrolls a ScrollBox with one argument (no noInterpolation), clamped to 0..1.
      has(lua, "local newOffset = (scrollOffset - (self.scrollSpeed * delta))/scrollRange;")
      has(lua, "scrollFrame:SetScrollPercentage(newOffset);")
    end)

    it("smart navigation (rev 2): SetScrollFrameForFrame, its wrapper, GetActiveFrame and SetActiveFrame", function()
      if not wow.HasBlizzardUI() then pending(wow.BLIZZARD_UI_MISSING) end
      local D = "Blizzard_GamepadSmartNavigation/"
      local lua = Read(D .. "SmartNavigation.lua")
      -- The body the fake models: no panel creation, no-op on the same value, flag only when active.
      assert.truthy(lua:find("function SmartNavigationMixin:SetScrollFrameForFrame%(inFrame, inScrollFrame%)%s*"
        .. "local panelInfo = self:GetPanelInfo%(inFrame, true%);"), "SetScrollFrameForFrame never creates a panel")
      has(lua, "if panelInfo.currentScrollFrame ~= inScrollFrame then")
      has(lua, "self:SetRightStickScrollingEnabled(inScrollFrame ~= nil);")
      has(lua, "SmartNavigationMixin.SetScrollFrameForFrame = "
        .. "SecureHelper:WrapFunction(SmartNavigationMixin.SetScrollFrameForFrame);")
      assert.truthy(lua:find("function SmartNavigationMixin:GetActiveFrame%(%)%s*if %(self%.activeInfo%) then%s*"
        .. "return self%.activeInfo%.frame%s*end%s*end"), "GetActiveFrame only returns activeInfo.frame")
      has(lua, "if not dontCreateIfNotFound and not foundPanelInfo then")
      has(lua, "if self.activeInfo and self.activeInfo.frame == inFrame then")
      has(lua, "if self.activeInfo.currentScrollFrame then")
      has(lua, "self:SetRightStickScrollingEnabled(false);")
      local helper = Read(D .. "SecureHelper.lua")
      has(helper, "local IsAddOnRestrictionActive = C_RestrictedActions.IsAddOnRestrictionActive;")
      has(helper, "local CombatAddOnRestriction = Enum.AddOnRestrictionType.Combat;")
      has(helper, "return issecure() or not IsAddOnRestrictionActive(CombatAddOnRestriction);")
      has(helper, "validate = validate or IsSecureOrOutOfCombatRestriction;")
      has(helper, 'self:SetAttribute("invoke", args);')
      has(helper, "DisplayInterfaceActionBlockedMessage();")
      local G = "Blizzard_APIDocumentationGenerated/"
      local api = Read(G .. "RestrictedActionsDocumentation.lua")
      has(api, 'Namespace = "C_RestrictedActions",')
      has(api, 'Name = "IsAddOnRestrictionActive",')
      has(api, '{ Name = "active", Type = "bool", Nilable = false },')
      local constants = Read(G .. "RestrictedActionsConstantsDocumentation.lua")
      has(constants, 'Name = "AddOnRestrictionType",')
      for name, value in pairs({ Combat = 0, Encounter = 1, ChallengeMode = 2, PvPMatch = 3, Map = 4, Chat = 5 }) do
        has(constants, '{ Name = "' .. name .. '", Type = "AddOnRestrictionType", EnumValue = ' .. value .. ",")
      end
    end)
  end)
end)

describe("wow_stubs scroll objects of the other two kinds and IsObjectType (spec 022 T2)", function()
  before_each(function() wow.Reset() end)

  describe("Frame:IsObjectType", function()
    it("answers for the frame's own type and the types it derives from", function()
      assert.is_true(CreateFrame("Frame"):IsObjectType("Frame"))
      assert.is_false(CreateFrame("Frame"):IsObjectType("ScrollFrame"))
      assert.is_false(CreateFrame("Frame"):IsObjectType("Button"))
      local check = CreateFrame("CheckButton")
      assert.is_true(check:IsObjectType("CheckButton"))
      assert.is_true(check:IsObjectType("Button"))
      assert.is_true(check:IsObjectType("Frame"))
      assert.is_false(check:IsObjectType("EditBox"))
      local sf = CreateFrame("ScrollFrame")
      assert.is_true(sf:IsObjectType("ScrollFrame"))
      assert.is_true(sf:IsObjectType("Frame"))
      assert.equal("ScrollFrame", sf:GetObjectType())
    end)
  end)

  describe("MakeScrollFrameTarget", function()
    it("is a ScrollFrame with a MinimalScrollBar-shaped bar, range 0, and records every scroll call", function()
      local parent = CreateFrame("Frame")
      local sf = wow.MakeScrollFrameTarget(parent)
      assert.equal(parent, sf:GetParent())
      assert.is_true(sf:IsObjectType("ScrollFrame"))
      assert.is_nil(sf.isScrollingMessageFrame)
      assert.equal(sf, sf.ScrollBar:GetParent())
      assert.equal("Button", sf.ScrollBar.Track.Thumb:GetObjectType())
      assert.equal(0, sf:GetVerticalScrollRange())
      wow.SetScrollFrameRange(sf, 50)
      assert.equal(50, sf:GetVerticalScrollRange())
      assert.same({}, sf.scrollCalls) -- the range read isn't recorded
      sf:SetVerticalScroll(80)
      assert.equal(50, sf:GetVerticalScroll()) -- clamped
      sf:SetVerticalScroll(-1)
      assert.equal(0, sf:GetVerticalScroll())
      assert.same({ { "SetVerticalScroll", 80 }, { "GetVerticalScroll" }, { "SetVerticalScroll", -1 },
        { "GetVerticalScroll" } }, sf.scrollCalls)
      assert.is_nil(sf.ScrollByAmount) -- a ScrollFrame has no message-frame methods
      assert.is_nil(sf.GetMaxScrollRange)
    end)
  end)

  describe("MakeMessageFrameTarget", function()
    it("is a Frame (not a ScrollFrame) flagged isScrollingMessageFrame, with a sibling bar", function()
      local parent = CreateFrame("Frame")
      local smf, bar = wow.MakeMessageFrameTarget(parent)
      assert.equal(parent, smf:GetParent())
      assert.equal(parent, bar:GetParent())
      assert.is_true(smf:IsObjectType("Frame"))
      assert.is_false(smf:IsObjectType("ScrollFrame"))
      assert.is_true(smf.isScrollingMessageFrame)
      assert.is_true(smf.allowScroll)
      assert.is_nil(smf.ScrollBar)
      assert.is_table(bar.Track.Thumb)
      assert.is_nil(smf.SetVerticalScroll)
      assert.is_nil(smf.GetVerticalScrollRange)
    end)

    it("models the offset methods, clamped to 0..GetMaxScrollRange, and records them", function()
      local smf = wow.MakeMessageFrameTarget(CreateFrame("Frame"))
      assert.equal(0, smf:GetMaxScrollRange())
      wow.SetMessageFrameRange(smf, 5)
      assert.equal(5, smf:GetMaxScrollRange())
      assert.same({}, smf.scrollCalls)
      smf:ScrollUp()
      assert.equal(1, smf.scrollOffset)
      smf:ScrollByAmount(10)
      assert.equal(5, smf.scrollOffset)
      smf:ScrollDown()
      assert.equal(4, smf.scrollOffset)
      smf:SetScrollOffset(-3)
      assert.equal(0, smf:GetScrollOffset())
      smf.allowScroll = false
      smf:ScrollByAmount(2)
      assert.equal(0, smf.scrollOffset) -- IsScrollAllowed
      local methods = {}
      for i, call in ipairs(smf.scrollCalls) do methods[i] = call[1] end
      assert.same({ "ScrollUp", "ScrollByAmount", "ScrollByAmount", "ScrollDown", "ScrollByAmount",
        "SetScrollOffset", "GetScrollOffset", "ScrollByAmount" }, methods)
    end)
  end)

  describe("fidelity against Blizzard's export", function()
    local function Read(path)
      local f = assert(io.open(wow.BlizzardUIPath() .. "/" .. path, "r"))
      local text = f:read("*a")
      f:close()
      return text
    end
    local function has(text, needle)
      assert.is_truthy(text:find(needle, 1, true), "missing in export: " .. needle)
    end

    it("Blizzard's right stick dispatches ScrollFrame, then isScrollingMessageFrame, then ScrollBox", function()
      if not wow.HasBlizzardUI() then pending(wow.BLIZZARD_UI_MISSING) end
      local lua = Read("Blizzard_GamepadSmartNavigation/SmartNavigation.lua")
      local frameAt = lua:find('if scrollFrame:IsObjectType("ScrollFrame")', 1, true)
      local smfAt = lua:find("elseif (scrollFrame.isScrollingMessageFrame) then", 1, true)
      local boxAt = lua:find("local scrollRange = scrollFrame:GetDerivedScrollRange();", 1, true)
      assert.truthy(frameAt and smfAt and boxAt, "the three branches")
      assert.is_true(frameAt < smfAt and smfAt < boxAt, "in that order")
      has(lua, "local maxOffset = scrollFrame:GetVerticalScrollRange();")
      has(lua, "canScroll = maxOffset > 0.01;")
      has(lua, "local maxOffset = scrollFrame:GetMaxScrollRange();")
      has(lua, "canScroll = maxOffset > 0;")
      has(lua, "canScroll = scrollRange > 0.01;")
      has(lua, "scrollFrame:SetVerticalScroll(newOffset);")
      has(lua, "scrollFrame:ScrollByAmount(offsetStep);")
    end)

    it("ScrollingMessageFrame is an intrinsic Frame with the KeyValues and methods the fake models", function()
      if not wow.HasBlizzardUI() then pending(wow.BLIZZARD_UI_MISSING) end
      local xml = Read("Blizzard_SharedXML/ScrollingMessageFrame.xml")
      has(xml, '<Frame name="ScrollingMessageFrame" mixin="ScrollingMessageFrameMixin"')
      has(xml, 'intrinsic="true">')
      has(xml, '<KeyValue key="isScrollingMessageFrame" value="true" type="boolean"/>')
      has(xml, '<KeyValue key="allowScroll" value="true" type="boolean"/>')
      local lua = Read("Blizzard_SharedXML/ScrollingMessageFrame.lua")
      has(lua, "function ScrollingMessageFrameMixin:ScrollByAmount(amount)")
      has(lua, "if self:IsScrollAllowed() then")
      has(lua, "self:SetScrollOffset(self:GetScrollOffset() + amount);")
      assert.truthy(lua:find("function ScrollingMessageFrameMixin:ScrollUp%(%)%s*self:ScrollByAmount%(1%);"))
      assert.truthy(lua:find("function ScrollingMessageFrameMixin:ScrollDown%(%)%s*self:ScrollByAmount%(%-1%);"))
      has(lua, "local newOffset = Clamp(offset, 0, self:GetMaxScrollRange());")
      has(lua, "function ScrollingMessageFrameMixin:GetMaxScrollRange()")
      local chat = Read("Blizzard_Communities/CommunitiesChatFrame.xml")
      has(chat, '<ScrollingMessageFrame parentKey="MessageFrame">')
      has(chat, '<EventFrame parentKey="ScrollBar" inherits="MinimalScrollBar" frameStrata="HIGH"/>')
    end)

    it("ScrollFrameTemplate gets .ScrollBar from ScrollFrame_OnLoad, a MinimalScrollBar", function()
      if not wow.HasBlizzardUI() then pending(wow.BLIZZARD_UI_MISSING) end
      has(Read("Blizzard_SharedXML/SecureUIPanelTemplates.xml"),
        '<ScrollFrame name="ScrollFrameTemplate" virtual="true">')
      local panel = Read("Blizzard_SharedXML/SecureUIPanelTemplates.lua")
      has(panel, "local scrollBarTemplate = self.scrollBarTemplate or SCROLL_FRAME_SCROLL_BAR_TEMPLATE;")
      has(panel, 'self.ScrollBar = CreateFrame("EventFrame", nil, self, scrollBarTemplate);')
      has(Read("Blizzard_SharedXML/Mainline/ScrollDefine.lua"),
        'SCROLL_FRAME_SCROLL_BAR_TEMPLATE = "MinimalScrollBar";')
      local bar = Read("Blizzard_SharedXML/Shared/Scroll/MinimalScrollBar.xml")
      has(bar, '<Frame parentKey="Track" enableMouse="true">')
      has(bar, '<EventButton parentKey="Thumb"')
      local api = Read("Blizzard_APIDocumentationGenerated/SimpleScrollFrameAPIDocumentation.lua")
      for _, name in ipairs({ "GetVerticalScrollRange", "GetVerticalScroll", "SetVerticalScroll" }) do
        has(api, 'Name = "' .. name .. '",')
      end
      has(Read("Blizzard_APIDocumentationGenerated/SimpleFrameScriptObjectAPIDocumentation.lua"),
        'Name = "IsObjectType",')
    end)
  end)
end)

describe("wow_stubs Communities window (spec 022 T3)", function()
  before_each(function() wow.Reset() end)

  local TABS = { "ChatTab", "RosterTab", "GuildBenefitsTab", "GuildInfoTab", "GuildPreferredPlaySettingsTab" }

  -- The subframes the fake models (each shown or hidden by a display mode).
  local MODELLED = { "CommunitiesList", "MemberList", "ApplicantList", "Chat", "GuildBenefitsFrame",
    "GuildDetailsFrame", "GuildFinderFrame", "CommunityFinderFrame" }

  local function AssertList(list, parent, message)
    assert.equal(parent, list:GetParent(), message)
    assert.is_false(list.ScrollBox:IsObjectType("ScrollFrame"), message)
    assert.is_function(list.ScrollBox.GetDerivedScrollRange, message)
    assert.is_table(list.ScrollBar.Track.Thumb, message)
    assert.is_true(#list.rows > 0, message)
    assert.equal(list.ScrollBox.ScrollTarget, list.rows[1]:GetParent(), message)
  end

  it("builds the global CommunitiesFrame, hidden, with every scroll target path", function()
    local cf = wow.MakeCommunitiesFrame()
    assert.equal(cf, _G.CommunitiesFrame)
    assert.equal(UIParent, cf:GetParent())
    assert.is_false(cf:IsShown())
    assert.is_function(cf.FocusGamepad)
    assert.is_function(cf.UnfocusGamepad)
    AssertList(cf.CommunitiesList, cf, "CommunitiesList")
    AssertList(cf.MemberList, cf, "MemberList")
    AssertList(cf.ApplicantList, cf, "ApplicantList")
    AssertList(cf.GuildBenefitsFrame.Perks, cf.GuildBenefitsFrame, "Perks")
    AssertList(cf.GuildBenefitsFrame.Rewards, cf.GuildBenefitsFrame, "Rewards")
    AssertList(cf.GuildDetailsFrame.News, cf.GuildDetailsFrame, "News")
    local info = cf.GuildDetailsFrame.Info
    for _, key in ipairs({ "DetailsFrame", "MOTDScrollFrame" }) do
      local sf = info[key]
      assert.equal(info, sf:GetParent(), key)
      assert.is_true(sf:IsObjectType("ScrollFrame"), key)
      assert.is_table(sf.ScrollBar.Track.Thumb, key)
    end
    assert.equal(info.MOTDScrollFrame, info.MOTDScrollFrame.rows[1]:GetParent())
    local smf = cf.Chat.MessageFrame
    assert.equal(cf.Chat, smf:GetParent())
    assert.equal(cf.Chat, cf.Chat.ScrollBar:GetParent())
    assert.is_true(smf.isScrollingMessageFrame)
    assert.is_false(smf:IsObjectType("ScrollFrame"))
    for _, key in ipairs(TABS) do
      assert.equal("CheckButton", cf[key]:GetObjectType(), key)
    end
    wow.Reset()
    assert.is_nil(_G.CommunitiesFrame)
    assert.is_nil(_G.C_Club)
  end)

  it("starts in CHAT mode unless told otherwise; the mode helper shows only the mode's subframes", function()
    local cf = wow.MakeCommunitiesFrame()
    assert.equal("CHAT", cf.displayMode)
    assert.is_true(cf.ChatTab:GetChecked())
    for _, case in ipairs({
      { "CHAT", { CommunitiesList = true, MemberList = true, Chat = true }, "ChatTab" },
      { "ROSTER", { CommunitiesList = true, MemberList = true }, "RosterTab" },
      { "GUILD_APPLICANT_LIST", { CommunitiesList = true, ApplicantList = true }, "RosterTab" },
      { "COMMUNITY_APPLICANT_LIST", { CommunitiesList = true, ApplicantList = true }, "RosterTab" },
      { "GUILD_BENEFITS", { CommunitiesList = true, GuildBenefitsFrame = true }, "GuildBenefitsTab" },
      { "GUILD_INFO", { CommunitiesList = true, GuildDetailsFrame = true }, "GuildInfoTab" },
      { "MINIMIZED", { Chat = true } },
      { "GUILD_FINDER", { CommunitiesList = true, GuildFinderFrame = true } },
      { "COMMUNITY_FINDER", { CommunitiesList = true, CommunityFinderFrame = true } },
    }) do
      wow.SetCommunitiesMode(cf, case[1])
      for _, name in ipairs(MODELLED) do
        assert.equal(case[2][name] == true, cf[name]:IsShown(), case[1] .. " " .. name)
      end
      for _, key in ipairs({ "ChatTab", "RosterTab", "GuildBenefitsTab", "GuildInfoTab" }) do
        assert.equal(case[3] == key, cf[key]:GetChecked(), case[1] .. " " .. key)
      end
    end
    assert.has_error(function() wow.SetCommunitiesMode(cf, "NOPE") end)
    assert.equal("ROSTER", wow.MakeCommunitiesFrame("ROSTER").displayMode)
  end)

  it("watches the Club and guild APIs: every read is logged, nothing is called by the fake", function()
    wow.MakeCommunitiesFrame()
    assert.same({}, wow.clubAPIReads)
    _G.C_Club.GetClubInfo(1)
    local _ = _G.C_ClubFinder.IsEnabled
    _G.GuildRoster()
    assert.same({ "C_Club.GetClubInfo", "C_ClubFinder.IsEnabled", "GuildRoster()" }, wow.clubAPIReads)
  end)

  describe("fidelity against Blizzard's export", function()
    local function Read(path)
      local f = assert(io.open(wow.BlizzardUIPath() .. "/" .. path, "r"))
      local text = f:read("*a")
      f:close()
      return text
    end
    local function has(text, needle)
      assert.is_truthy(text:find(needle, 1, true), "missing in export: " .. needle)
    end
    local C = "Blizzard_Communities/"

    it("the window and every path the fake builds exist with those parent keys and kinds", function()
      if not wow.HasBlizzardUI() then pending(wow.BLIZZARD_UI_MISSING) end
      local frame = Read(C .. "CommunitiesFrame.xml")
      has(frame, '<Frame name="CommunitiesFrame" toplevel="true" parent="UIParent"')
      has(frame, 'hidden="true" inherits="ButtonFrameTemplateMinimizable" mixin="CommunitiesFrameMixin">')
      has(frame, '<Frame parentKey="Perks" inherits="CommunitiesGuildPerksFrameTemplate">')
      has(frame, '<Frame parentKey="Rewards" inherits="CommunitiesGuildRewardsFrameTemplate">')
      has(frame, '<Frame parentKey="Info" name="$parentInfo" inherits="CommunitiesGuildInfoFrameTemplate">')
      has(frame, '<Frame parentKey="News" name="$parentNews" inherits="CommunitiesGuildNewsFrameTemplate">')
      has(frame, 'parentKey="CommunitiesList" useParentLevel="true" inherits="CommunitiesListFrameTemplate">')
      has(frame, '<Frame parentKey="MemberList" inherits="CommunitiesMemberListFrameTemplate">')
      has(frame, '<Frame parentKey="ApplicantList" hidden="true" inherits="ClubFinderApplicantListFrameTemplate">')
      has(frame, '<Frame parentKey="Chat" inherits="CommunitiesChatTemplate">')
      has(frame, '<Frame parentKey="GuildBenefitsFrame" inherits="GuildBenefitsFrameTemplate">')
      has(frame, 'parentKey="GuildDetailsFrame" name="$parentGuildDetailsFrame" '
        .. 'inherits="GuildDetailsFrameTemplate" hidden="true">')
      has(frame, '<Frame parentKey="GuildFinderFrame"')
      has(frame, '<Frame parentKey="CommunityFinderFrame"')
      for _, key in ipairs(TABS) do
        has(frame, '<CheckButton parentKey="' .. key .. '" hidden="true" inherits="CommunitiesFrameTabTemplate"')
      end
      local lua = Read(C .. "CommunitiesFrame.lua")
      has(lua, "function CommunitiesFrameMixin:FocusGamepad()")
      has(lua, "function CommunitiesFrameMixin:UnfocusGamepad()")
      for _, file in ipairs({ "CommunitiesList.xml", "CommunitiesMemberList.xml", "ClubFinderApplicantList.xml",
        "GuildNews.xml", "GuildRewards.xml" }) do
        local xml = Read(C .. file)
        has(xml, '<Frame parentKey="ScrollBox" inherits="WowScrollBoxList">')
        has(xml, '<EventFrame parentKey="ScrollBar" inherits="MinimalScrollBar">')
      end
      local perks = Read(C .. "GuildPerks.xml")
      has(perks, '<Frame parentKey="ScrollBox" inherits="WowScrollBoxList"/>')
      has(perks, '<EventFrame parentKey="ScrollBar" inherits="MinimalScrollBar">')
      local info = Read(C .. "GuildInfo.xml")
      has(info, '<ScrollFrame name="$parentMOTDScrollFrame" parentKey="MOTDScrollFrame" '
        .. 'inherits="ScrollFrameTemplate">')
      has(info, '<ScrollFrame parentKey="DetailsFrame" inherits="ScrollFrameTemplate">')
      -- No Forever override replaces any of this.
      local camelot = Read(C .. "Camelot/CommunitiesFrameOverrides.lua")
      for _, name in ipairs({ "MemberList", "Chat", "GuildDetailsFrame", "GuildBenefitsFrame", "CommunitiesList",
        "SetDisplayMode", "COMMUNITIES_FRAME_DISPLAY_MODES" }) do
        assert.is_nil(camelot:find(name, 1, true), name)
      end
    end)

    it("each display mode shows exactly the modelled subframes Blizzard's mode table names", function()
      if not wow.HasBlizzardUI() then pending(wow.BLIZZARD_UI_MISSING) end
      local lua = Read(C .. "CommunitiesFrame.lua")
      local block = lua:match("\nCOMMUNITIES_FRAME_DISPLAY_MODES = (%b{})")
      assert.truthy(block, "the mode table")
      local modes, names = {}, {}
      for mode, list in block:gmatch("([%u_]+)%s*=%s*(%b{})") do
        local set = {}
        for name in list:gmatch('"([%w_]+)"') do set[name] = true end
        modes[mode] = set
        names[#names + 1] = mode
      end
      table.sort(names)
      assert.same(names, wow.COMMUNITIES_MODES)
      -- SetDisplayMode: a subframe named in the mode is shown, one named in another mode hidden.
      has(lua, "subframesToUpdate[subframeName] = subframesToUpdate[subframeName] or mode == displayMode;")
      has(lua, "subframe:SetShown(shouldShow);")
      local cf = wow.MakeCommunitiesFrame()
      for mode, set in pairs(modes) do
        wow.SetCommunitiesMode(cf, mode)
        for _, name in ipairs(MODELLED) do
          assert.equal(set[name] == true, cf[name]:IsShown(), mode .. " " .. name)
        end
      end
    end)

    it("Blizzard drops a panel when its frame hides (the close edge in StickScroll's header)", function()
      if not wow.HasBlizzardUI() then pending(wow.BLIZZARD_UI_MISSING) end
      local nav = Read("Blizzard_GamepadSmartNavigation/SmartNavigation.lua")
      has(nav, 'inFrame:HookScript("OnHide", function(hiddenPanel)')
      has(nav, "self:HandlePanelClose(hiddenPanel);")
      assert.truthy(nav:find(
        "function SmartNavigationMixin:HandlePanelClose%(inPanel%)%s*self:RemovePanelInfo%(inPanel%);"))
      -- Blizzard_Communities registers no scroll frame for CommunitiesFrame itself (only its avatar
      -- picker dialog does).
      local count = 0
      for _, file in ipairs({ "CommunitiesFrame.lua", "CommunitiesMemberList.lua", "CommunitiesChatFrame.lua",
        "GuildInfo.lua", "CommunitiesList.lua", "Mainline/CommunitiesFrame_Bootstrap.lua" }) do
        local _, n = Read(C .. file):gsub("SetScrollFrameForFrame", "")
        count = count + n
      end
      assert.equal(0, count)
    end)
  end)
end)

describe("wow_stubs region geometry, button state and gamepad action bars (spec 023 T2)", function()
  before_each(function() wow.Reset() end)

  it("GetCenter and GetRect return nothing until a test sets them", function()
    local frame = CreateFrame("Frame")
    for _, region in ipairs({ frame, frame:CreateTexture(), frame:CreateFontString(), UIParent }) do
      assert.equal(0, select("#", region:GetCenter()))
      assert.equal(0, select("#", region:GetRect()))
      region.stubCenter, region.stubRect = { 1, 2 }, { 3, 4, 5, 6 }
      assert.same({ 1, 2 }, { region:GetCenter() })
      assert.same({ 3, 4, 5, 6 }, { region:GetRect() })
    end
  end)

  it("a button starts NORMAL, keeps what's set, and reads DISABLED while disabled", function()
    local button = CreateFrame("CheckButton")
    assert.equal("NORMAL", button:GetButtonState())
    button:SetButtonState("PUSHED")
    assert.equal("PUSHED", button:GetButtonState())
    button:Click("LeftButton", true)
    assert.equal("PUSHED", button:GetButtonState())
    button:Disable()
    assert.equal("DISABLED", button:GetButtonState())
    button:Enable()
    assert.equal("NORMAL", button:GetButtonState())
    button:SetButtonState("DISABLED")
    assert.is_false(button:IsEnabled())
    button:SetButtonState("NORMAL")
    assert.is_true(button:IsEnabled())
    assert.has_error(function() button:SetButtonState("DOWN") end)
    assert.is_nil(CreateFrame("Frame").GetButtonState)
  end)

  describe("MakeGamepadActionBar", function()
    it("is absent until made, and Reset removes it", function()
      assert.is_nil(_G.GamepadMainActionBarFrame)
      assert.is_nil(wow.gamepadBar)
      local bar = wow.MakeGamepadActionBar()
      assert.equal(bar, wow.gamepadBar)
      assert.equal(bar.proxies[bar.root], _G.GamepadMainActionBarFrame)
      assert.equal(_G.GamepadMainActionBarFrame, UIParent.GamepadMainActionBarFrame)
      wow.Reset()
      assert.is_nil(_G.GamepadMainActionBarFrame)
      assert.is_nil(wow.gamepadBar)
      assert.is_nil(UIParent.GamepadMainActionBarFrame)
      assert.has_error(function() wow.SetGamepadActiveBar("Top") end)
      assert.has_error(function() wow.GamepadActionBarProblems() end)
    end)

    it("has the 32 buttons at their paths, with page 1's actions and each side's shape", function()
      wow.MakeGamepadActionBar()
      local unit, id = _G.GamepadMainActionBarFrame.PageUnit, 0
      for _, name in ipairs({ "Top", "Left", "Right", "Bottom" }) do
        for _, side in ipairs({ "Left", "Right" }) do
          for i = 1, 4 do
            id = id + 1
            local button = unit[name .. "CenteredAnchor"].Bar[side]["ActionButton" .. i]
            local action = 157 + id - 1
            if id > 8 then action = action - 4 elseif id > 4 then action = 0 end
            assert.equal(action, button.action)
            assert.equal(side == "Left" and "Square" or "Circle", button.activeButtonShape)
            assert.is_true(button:IsVisible())
            assert.equal("NORMAL", button:GetButtonState())
            assert.equal(1, button:GetEffectiveScale())
            assert.equal(0, select("#", button:GetCenter()))
            local raw = wow.gamepadBar.buttons[name][side][i]
            assert.equal(wow.gamepadBar.proxies[raw], button)
            assert.is_true((raw:IsProtected()))
            assert.equal("CheckButton", raw:GetObjectType())
          end
        end
      end
      assert.equal(unit.TopCenteredAnchor.Bar, unit.activeBar)
      assert.is_false(unit.TopCenteredAnchor.StanceBar:IsVisible())
      assert.is_false(unit.TopCenteredAnchor.PossessBar:IsVisible())
      assert.is_nil(unit.TopCenteredAnchor.StanceBar.Left.ActionButton1.action)
      wow.SetGamepadActiveBar("Bottom")
      assert.equal(unit.BottomCenteredAnchor.Bar, unit.activeBar)
      wow.SetGamepadActiveBar(nil)
      assert.is_nil(unit.activeBar)
      assert.same({}, wow.GamepadActionBarProblems())
    end)

    it("shows what tests change on the real frames, logs reads, and lets a fault replace one", function()
      local bar = wow.MakeGamepadActionBar()
      local raw = bar.buttons.Top.Left[1]
      local button = bar.proxies[raw]
      raw.action, raw.stubCenter, raw.effectiveScale = 5, { 1, 2 }, 0.5
      raw:SetButtonState("PUSHED")
      bar.reads = {}
      assert.equal(5, button.action)
      assert.same({ 1, 2 }, { button:GetCenter() })
      assert.equal(0.5, button:GetEffectiveScale())
      assert.equal("PUSHED", button:GetButtonState())
      assert.same({ "action", "GetCenter", "GetEffectiveScale", "GetButtonState" }, bar.reads)
      bar.bars.Top:Hide()
      assert.is_false(button:IsVisible())
      assert.has_error(function() button.IsVisible() end) -- a method
      raw.faults.action = function() error("boom") end
      assert.has_error(function() return button.action end)
      raw.faults.action = function() return nil end
      assert.is_nil(button.action)
      assert.same({}, wow.GamepadActionBarProblems())
    end)

    it("records and refuses every write, hook, script, widget and mixin call, in and out of combat", function()
      for _, inCombat in ipairs({ false, true }) do
        wow.Reset()
        local bar = wow.MakeGamepadActionBar()
        wow.inCombat = inCombat
        local root = _G.GamepadMainActionBarFrame
        local unit, button = root.PageUnit, bar.proxies[bar.buttons.Top.Left[1]]
        local point = #bar.buttons.Top.Left[1].points
        for _, fn in ipairs({
          function() unit:GetActiveBar() end, function() root:PressActionButton(1, "LeftButton", true) end,
          function() button:UpdateAction() end, function() button:SetAlpha(0) end, function() button:Hide() end,
          function() button:SetPoint("CENTER") end, function() button:SetButtonState("NORMAL") end,
          function() button:SetAttribute("x", 1) end, function() button:HookScript("OnShow", function() end) end,
          function() button:SetScript("OnShow", nil) end, function() button:GetParent() end,
          function() button.action = 1 end, function() unit.activeBar = nil end,
          function() hooksecurefunc(button, "UpdateAction", function() end) end,
        }) do
          assert.has_error(fn)
        end
        assert.same({ "GetActiveBar", "PressActionButton", "UpdateAction", "SetAlpha", "Hide", "SetPoint",
          "SetButtonState", "SetAttribute", "HookScript", "SetScript", "GetParent" }, bar.calls)
        assert.same({ "action", "activeBar", "UpdateAction" }, bar.writes)
        assert.equal(14, #wow.GamepadActionBarProblems())
        assert.equal(157, button.action)
        assert.equal(point, #bar.buttons.Top.Left[1].points)
        assert.is_true(button:IsVisible())
      end
    end)

    it("AllowBarReads lets only RingBarReader's four methods through, with the page's slots (spec 033)", function()
      local bar = wow.MakeGamepadActionBar()
      wow.AllowBarReads()
      local unit = _G.GamepadMainActionBarFrame.PageUnit
      assert.equal(1, unit:GetCurrentPage())
      assert.equal(bar.proxies[bar.bars.Top], unit:GetActiveBar())
      assert.equal(bar.proxies[bar.buttons.Top.Right[1]], unit:GetActiveBar():GetActionButtonByIndex(5))
      assert.equal(157, unit:GetActiveBar():GetActionButtonByIndex(1):GetID())
      assert.equal(0, unit:GetActiveBar():GetActionButtonByIndex(5):GetID())
      assert.is_nil(unit:GetActiveBar():GetActionButtonByIndex(9))
      wow.SetGamepadActiveBar("Bottom")
      wow.SetGamepadPage(3)
      assert.equal(240, unit:GetActiveBar():GetActionButtonByIndex(8):GetID())
      wow.SetGamepadPage(4) -- the special page leaves the standard bars' slots alone
      assert.equal(4, unit:GetCurrentPage())
      assert.equal(240, unit:GetActiveBar():GetActionButtonByIndex(8):GetID())
      assert.not_equal(unit.ShortcutsActionBar, unit:GetActiveBar())
      wow.SetGamepadActiveBar("Shortcuts") -- LB+RB
      assert.equal(unit.ShortcutsActionBar, unit:GetActiveBar())
      for index = 1, 8 do assert.equal(0, unit:GetActiveBar():GetActionButtonByIndex(index):GetID()) end
      wow.SetGamepadActiveBar("Possess")
      for index = 1, 8 do assert.equal(10 + index, unit:GetActiveBar():GetActionButtonByIndex(index):GetID()) end
      assert.same({}, wow.GamepadActionBarProblems())
      assert.has_error(function() unit:SetCurrentPage(2) end)
      assert.has_error(function() unit:GetActiveBar():ShowHighlight() end)
    end)

    it("allows only four widget methods through another frame, and logs them", function()
      local bar = wow.MakeGamepadActionBar()
      local raw, other = bar.buttons.Top.Left[1], CreateFrame("Frame")
      local button = bar.proxies[raw]
      local click = function() end
      raw.scripts.OnClick = click
      assert.equal(click, other.GetScript(button, "OnClick"))
      assert.same({ true, true }, { other.IsProtected(button) })
      assert.is_false(other.HasAccessConstraints(button))
      assert.is_false(other.HasAnyForbiddenAspects(button))
      assert.equal(4, #bar.widgetCalls)
      raw.widgetFaults = { GetScript = function() return "fault" end }
      assert.equal("fault", other.GetScript(button, "OnClick"))
      assert.same({}, wow.GamepadActionBarProblems())
      assert.has_error(function() other.SetScript(button, "OnClick", nil) end)
      assert.has_error(function() other.HookScript(button, "OnClick", click) end)
      assert.has_error(function() other.SetAttribute(button, "x", 1) end)
      assert.equal(3, #wow.GamepadActionBarProblems())
      assert.equal(click, raw.scripts.OnClick)
    end)

    it("reports a rawset, and anything parented or anchored to a bar frame", function()
      local function Problems(fn)
        wow.Reset()
        local bar = wow.MakeGamepadActionBar()
        fn(bar.proxies[bar.buttons.Top.Left[1]], CreateFrame("Frame", nil, UIParent))
        return wow.GamepadActionBarProblems()
      end
      assert.same({}, Problems(function(_, frame) frame:SetPoint("CENTER", UIParent, "BOTTOMLEFT", 1, 2) end))
      assert.same({ "rawset x" }, Problems(function(button) rawset(button, "x", 1) end))
      local anchored, parented = { "anchored to a bar frame" }, { "parented to a bar frame" }
      assert.same(anchored, Problems(function(button, frame) frame:SetPoint("CENTER", button) end))
      assert.same(anchored, Problems(function(button, frame) frame:SetAllPoints(button) end))
      assert.same(anchored, Problems(function(button, frame) frame:CreateTexture():SetPoint("CENTER", button) end))
      assert.same(anchored, Problems(function(button, frame) frame:CreateFontString():SetAllPoints(button) end))
      assert.same(parented, Problems(function(button, frame) frame:SetParent(button) end))
      assert.same(parented, Problems(function(button) CreateFrame("Frame", nil, button) end))
    end)
  end)

  describe("the export", function()
    local G = "Blizzard_GamepadActionBars/"
    local function Read(file)
      local f = assert(io.open(wow.BlizzardUIPath() .. "/" .. file, "r"))
      local text = f:read("*a")
      f:close()
      return (text:gsub("\r\n", "\n"))
    end
    local function has(text, needle)
      local at = text:find(needle, 1, true)
      assert.is_truthy(at, "missing in export: " .. needle)
      return at
    end

    it("matches the geometry and button state fakes", function()
      if not wow.HasBlizzardUI() then pending(wow.BLIZZARD_UI_MISSING) end
      local docs = "Blizzard_APIDocumentationGenerated/"
      local function Entry(text, name)
        local at = has(text, 'Name = "' .. name .. '",\n\t\t\tType = "Function"')
        return text:sub(at, text:find("\n\t\t},", at, true))
      end
      local region = Read(docs .. "SimpleScriptRegionAPIDocumentation.lua")
      for name, results in pairs({ GetCenter = { "x", "y" }, GetRect = { "left", "bottom", "width", "height" } }) do
        local entry = Entry(region, name)
        has(entry, "MayReturnNothing = true")
        has(entry, "SecretWhenAnchoringSecret = true")
        local at = 1
        for _, result in ipairs(results) do
          local found = entry:find('{ Name = "' .. result .. '", Type = "uiUnit"', at, true)
          assert.truthy(found, name .. " " .. result)
          at = found
        end
      end
      local button = Read(docs .. "SimpleButtonAPIDocumentation.lua")
      has(Entry(button, "GetButtonState"), 'Name = "buttonState", Type = "SimpleButtonStateToken", Nilable = false')
      local set = Entry(button, "SetButtonState")
      has(set, 'Name = "lock", Type = "bool", Nilable = false, Default = false')
      assert.is_nil(set:find("IsProtectedFunction", 1, true))
      local states = Read(G .. "Flyout" .. "Radial.lua")
      for _, state in ipairs({ "NORMAL", "PUSHED", "DISABLED" }) do has(states, 'state == "' .. state .. '"') end
      local frame = Read(docs .. "SimpleFrameAPIDocumentation.lua")
      has(Entry(frame, "IsVisible"), "SecretReturnsForAspect")
      has(Entry(frame, "GetEffectiveScale"), "SecretReturnsForAspect")
    end)

    it("matches the fake bars' frames", function()
      if not wow.HasBlizzardUI() then pending(wow.BLIZZARD_UI_MISSING) end
      local main = Read(G .. "MainActionBarFrame.xml")
      has(main, '<Frame name="GamepadMainActionBarFrame"')
      has(main, 'parentKey="GamepadMainActionBarFrame" parent="UIParent"')
      has(main, 'parentKey="PageUnit" inherits="GamepadActionBarPageUnitTemplate"')
      local shortcuts = main:sub(has(main, 'parentKey="ShortcutsActionBar"')):match("^[^>]*")
      has(shortcuts, 'inherits="GamepadActionBarTemplate"')
      has(shortcuts, 'hidden="true"')
      local static = Read(G .. "TargetActionBars/StaticOverrideActionBar.lua")
      has(static, 'actionButton:SetAttribute("action", 0);\n\tactionButton:SetID(0);')
      has(static, "self.pagingUnitOwner:ActionBarModKeyDownStateCheck();")
      local xml = Read(G .. "ActionBarTemplates.xml")
      local unit = xml:sub(has(xml, '<Frame name="GamepadActionBarPageUnitTemplate"'))
      for _, name in ipairs({ "Top", "Left", "Right", "Bottom" }) do
        local rest = unit:sub(has(unit, 'parentKey="' .. name .. 'CenteredAnchor"'))
        local bar = has(rest, 'parentKey="Bar" enableMouse="true" inherits="GamepadActionBarTemplate" hidden="false"')
        local other = rest:find('CenteredAnchor" parentKey=', 1, true)
        assert.is_true(not other or bar < other, name .. " has its own Bar")
      end
      for _, key in ipairs({ "PossessBar", "StanceBar" }) do
        local rest = unit:sub(has(unit, 'parentKey="' .. key .. '"'))
        assert.truthy(rest:match("^[^>]*"):find('hidden="true"', 1, true), key)
      end
      local template = xml:sub(has(xml, '<Frame name="GamepadActionBarTemplate"'))
      local left, right = has(template, '<Frame parentKey="Left">'), has(template, '<Frame parentKey="Right">')
      assert.is_true(left < right)
      for first, rest in pairs({ [1] = template:sub(left, right), [5] = template:sub(right) }) do
        for i = 1, 4 do
          has(rest, '<CheckButton name="$parentActionButton' .. (first + i - 1) .. '" parentKey="ActionButton' .. i
            .. '" inherits="GamepadActionBarButtonTemplate">')
        end
      end
      has(Read(G .. "ActionBarButton.xml"),
        '<CheckButton name="GamepadActionBarButtonTemplate" inherits="ActionBarButtonTemplate"')
    end)

    it("matches the fake bars' fields and how Blizzard sets PUSHED", function()
      if not wow.HasBlizzardUI() then pending(wow.BLIZZARD_UI_MISSING) end
      local unit = Read(G .. "PageUnit.lua")
      has(unit, "{ actionBars.topBar, actionBars.leftBar, actionBars.rightBar, actionBars.bottomBar }")
      has(unit, "self.activeBar = barToActivate;")
      has(unit, "return self.activeBar;")
      has(unit, "local barToFocus = actionBars.topBar;")
      has(unit, "actionBar:SetShown(actionBar == self.activeBar);") -- the compact layout
      has(Read(G .. "ActionBar.lua"), "leftGroupButton:Show();")
      local button = Read(G .. "ActionBarButton.lua")
      has(button, 'SQUARE = "Square"')
      has(button, 'CIRCLE = "Circle"')
      has(button, "self.activeButtonShape = BUTTON_SHAPES.CIRCLE;")
      has(button, "self.activeButtonShape = BUTTON_SHAPES.SQUARE;")
      assert.truthy(button:find("IsReservedPageUnitSlotID%(self%.pageUnitSlotID%) then%s*return 0;"))
      has(Read("Blizzard_ActionBar/Shared/ActionButton.lua"), "self.action = action;")
      has(Read(G .. "ActionBindingUtil.lua"), "local FIRST_RESERVED_PAGE_UNIT_SLOT_INDEX = 5;")
      has(Read(G .. "ActionBarStyles.lua"), "leftButton.ApplyExtraButtonStylesForState")
      local main = Read(G .. "MainActionBarFrame.lua")
      assert.truthy(main:find('SetButtonState%("PUSHED"%);%s*actionButton:Click%(button, down%);'))
      assert.truthy(main:find('SetButtonState%("NORMAL"%);%s*end%s*currOwner:Click%(button, down%);'))
      -- The mixin methods the fake records are real ones.
      local files = { root = main, unit = unit, bar = Read(G .. "ActionBar.lua"),
        button = button .. Read("Blizzard_ActionBar/Shared/ActionButton.lua") }
      for kind, names in pairs(wow.GAMEPAD_BAR.mixins) do
        for _, name in ipairs(names) do has(files[kind], "Mixin:" .. name .. "(") end
      end
      -- Blizzard's addon doesn't replace the four widget methods Sofabound calls.
      for _, text in pairs(files) do
        for name in pairs(wow.GAMEPAD_BAR.methods) do
          assert.is_nil(text:find("Mixin:" .. name .. "(", 1, true), name)
        end
      end
    end)
  end)
end)

-- Spec 023 T4: PlaySound and SOUNDKIT.
describe("wow_stubs flyout widgets (spec 023 T5)", function()
  before_each(function() wow.Reset() end)

  it("SetAtlas records the wrap modes from its 5th and 6th arguments, for textures and masks", function()
    local frame = _G.CreateFrame("Frame")
    for _, region in ipairs({ frame:CreateTexture(), frame:CreateMaskTexture() }) do
      region:SetAtlas("a", true, "NEAREST", false, "CLAMP", "REPEAT")
      assert.same({ "a", true, "CLAMP", "REPEAT" },
        { region:GetAtlas(), region.useAtlasSize, region.wrapHorizontal, region.wrapVertical })
      region:SetAtlas("b", true, nil, nil, "REPEAT")
      assert.equal("REPEAT", region.wrapHorizontal)
      assert.is_nil(region.wrapVertical)
      region:SetAtlas("c") -- left out: nothing is recorded, and useAtlasSize stays as passed
      assert.equal("c", region:GetAtlas())
      assert.is_nil(region.useAtlasSize)
      assert.is_nil(region.wrapHorizontal)
    end
  end)

  it("SetDrawLayer replaces the layer and sublevel (0 by default)", function()
    local texture = _G.CreateFrame("Frame"):CreateTexture(nil, "ARTWORK", nil, 3)
    texture:SetDrawLayer("BACKGROUND")
    assert.same({ "BACKGROUND", 0 }, { texture.layer, texture.sublevel })
    texture:SetDrawLayer("OVERLAY", 2)
    assert.same({ "OVERLAY", 2 }, { texture.layer, texture.sublevel })
  end)

  it("a cooldown records its swipe texture (nil allowed), edge and bling, and combat doesn't block them", function()
    local cooldown = _G.CreateFrame("Cooldown", nil, nil, "CooldownFrameTemplate")
    cooldown.protected = true
    wow.inCombat = true
    cooldown:SetSwipeTexture("x")
    assert.equal("x", cooldown.swipeTexture)
    cooldown:SetSwipeTexture(nil)
    assert.is_nil(cooldown.swipeTexture)
    assert.equal(2, cooldown.swipeCalls)
    cooldown:SetDrawEdge(false)
    cooldown:SetDrawBling(true)
    assert.same({ false, true }, { cooldown.drawEdge, cooldown.drawBling })
    assert.same({}, wow.blocked)
  end)

  it("matches the export: the API docs, and the art, offsets and rotations the flyout follows", function()
    if not wow.HasBlizzardUI() then pending(wow.BLIZZARD_UI_MISSING) end
    local function ReadText(file)
      local f = assert(io.open(wow.BlizzardUIPath() .. "/" .. file, "r"))
      local text = f:read("*a")
      f:close()
      return (text:gsub("\r\n", "\n"))
    end
    local function Has(text, ...)
      local at = 1
      for _, needle in ipairs({ ... }) do -- in this order
        local first, last = text:find(needle, at, true)
        assert.is_truthy(first, "missing in export, or out of order: " .. needle)
        at = last
      end
    end
    local function Entry(file, name)
      local text = ReadText("Blizzard_APIDocumentationGenerated/" .. file)
      local first = assert(text:find('Name = "' .. name .. '",', 1, true), name)
      return text:sub(first, text:find("\n\t\t},", first, true))
    end
    Has(Entry("SimpleTextureBaseAPIDocumentation.lua", "SetAtlas"), 'Name = "atlas"',
      'Name = "useAtlasSize", Type = "bool", Nilable = false, NeverSecret = true, Default = false',
      'Name = "filterMode", Type = "FilterMode", Nilable = true',
      'Name = "resetTexCoords", Type = "bool", Nilable = true',
      'Name = "wrapModeHorizontal", Type = "cstring", Nilable = true',
      'Name = "wrapModeVertical", Type = "cstring", Nilable = true')
    Has(Entry("SimpleRegionAPIDocumentation.lua", "SetDrawLayer"), 'Name = "layer"',
      'Name = "sublevel", Type = "number", Nilable = false, Default = 0')
    local cooldown = "FrameAPICooldownDocumentation.lua"
    Has(Entry(cooldown, "SetSwipeTexture"), 'Name = "texture", Type = "FileAsset", Nilable = true')
    for _, name in ipairs({ "SetSwipeTexture", "SetDrawEdge", "SetDrawBling" }) do
      assert.is_nil(Entry(cooldown, name):find("IsProtectedFunction", 1, true), name)
    end
    local lua = ReadText("Blizzard_GamepadActionBars/FlyoutRadial.lua")
    for _, shape in ipairs({ "circular", "square" }) do
      for _, part in ipairs({ "base", "slot-backdrop", "slot-normal", "slot-over-border", "slot-mask" }) do
        Has(lua, '"gamepad-flyout-' .. shape .. "-" .. part .. '"')
      end
    end
    Has(lua, "CIRCLE_STYLE_PROPERTIES", "cooldownSwipeTexture =", "iconSize = 36", "offsetRadius = 60",
      "cardinalArrowOffset = 38", "diagonalArrowOffset = 38", "SQUARE_STYLE_PROPERTIES", "iconSize = 36",
      "offsetRadius = 60", "cardinalArrowOffset = 40", "diagonalArrowOffset = 36",
      "SetRotation(RADIAN_QUARTER_CIRCLE - angle)", "SetRotation(RADIAN_HALF_CIRCLE - angle)")
    local _, swipes = lua:gsub("cooldownSwipeTexture =", "")
    assert.equal(1, swipes) -- the square set has none
    Has(ReadText("Blizzard_GamepadActionBars/FlyoutRadial.xml"), '<Size x="200" y="200"/>',
      'parentKey="Background"', 'parentKey="SlotBackdrop1"', 'atlas="gamepad-flyout-selection-indicator"',
      '<Size x="21" y="35"/>', 'atlas="gamepad-largecursor"')
    Has(ReadText("Blizzard_ActionBar/Mainline/ActionButtonTemplate.xml"),
      'parentKey="IconMask"', 'hWrapMode="CLAMPTOBLACKADDITIVE" vWrapMode="CLAMPTOBLACKADDITIVE"',
      'parentKey="TextOverlayContainer"', 'parentKey="Count"', 'drawBling="false" drawEdge="false"')
  end)
end)

describe("wow_stubs GetBindingKey and CloseSpecialWindows (spec 033)", function()
  before_each(function() wow.Reset() end)

  it("GetBindingKey answers the command's keys, nothing for an unbound one, and is reset", function()
    assert.equal("PADDLEFT", GetBindingKey("GAMEPADACTIONBUTTON1", 1))
    assert.equal("PAD1", GetBindingKey("GAMEPADACTIONBUTTON8", 1))
    wow.bindingKeys.GAMEPADACTIONBUTTON8 = { "PAD1", "PAD5" }
    assert.same({ "PAD1", "PAD5" }, { GetBindingKey("GAMEPADACTIONBUTTON8") })
    wow.bindingKeys.GAMEPADACTIONBUTTON8 = nil
    assert.equal(0, select("#", GetBindingKey("GAMEPADACTIONBUTTON8")))
    assert.has_error(function() GetBindingKey(1) end)
    wow.Reset()
    assert.equal("PAD1", GetBindingKey("GAMEPADACTIONBUTTON8"))
  end)

  it("CloseSpecialWindows hides the listed shown frames, also under a hidden parent", function()
    local parent = CreateFrame("Frame", nil, UIParent)
    local listed = CreateFrame("Frame", "TestListedFrame", parent)
    local other = CreateFrame("Frame", "TestOtherFrame", UIParent)
    table.insert(UISpecialFrames, "TestListedFrame")
    parent:Hide()
    assert.is_true(wow.CloseSpecialWindows())
    assert.is_false(listed:IsShown())
    assert.is_true(other:IsShown())
    assert.is_false(wow.CloseSpecialWindows())
  end)

  it("the export calls GetBindingKey and closes special windows as the stubs say", function()
    if not wow.HasBlizzardUI() then pending(wow.BLIZZARD_UI_MISSING) end
    local function Has(file, needle)
      local f = assert(io.open(wow.BlizzardUIPath() .. "/" .. file, "r"))
      local text = f:read("*a")
      f:close()
      assert.is_truthy(text:find(needle, 1, true), "missing in export: " .. needle)
    end
    Has("Blizzard_GamepadActionBars/ActionBarEditFrame.lua", "GetBindingKey(binding, 1)")
    for i = 1, 8 do Has("Blizzard_GamepadActionBars/Bindings.xml", 'name="GAMEPADACTIONBUTTON' .. i .. '"') end
    local manager = "Blizzard_UIParentPanelManager/Shared/UIParentPanelManager.lua"
    Has(manager, "function CloseSpecialWindows()")
    Has(manager, "for index, value in pairs(UISpecialFrames) do")
  end)
end)

describe("wow_stubs IsKeyDown (spec 023)", function()
  before_each(function() wow.Reset() end)

  it("reports the keys SetKeyDown set, records every call and is reset", function()
    assert.is_false(IsKeyDown("PAD1"))
    wow.SetKeyDown("PAD1", true)
    wow.inCombat = true
    assert.is_true(IsKeyDown("PAD1", true))
    assert.is_false(IsKeyDown("PAD3"))
    wow.SetKeyDown("PAD1", false)
    assert.is_false(IsKeyDown("PAD1"))
    assert.same({
      { key = "PAD1", excludeBindingState = false, inCombat = false },
      { key = "PAD1", excludeBindingState = true, inCombat = true },
      { key = "PAD3", excludeBindingState = false, inCombat = true },
      { key = "PAD1", excludeBindingState = false, inCombat = true },
    }, wow.keyReads)
    wow.SetKeyDown("PAD1", true)
    wow.Reset()
    assert.same({}, wow.keyReads)
    assert.is_false(IsKeyDown("PAD1"))
  end)

  it("needs a key name, and takes only a boolean or nothing as its second argument", function()
    assert.has_error(function() IsKeyDown() end)
    assert.has_error(function() IsKeyDown(1) end)
    assert.has_error(function() IsKeyDown("PAD1", 1) end)
    assert.is_false(IsKeyDown("PAD1", nil))
  end)

  it("SetKeyDown sends no click", function()
    local button = CreateFrame("Button", "TestBoundButton", UIParent)
    local clicks = 0
    button:RegisterForClicks("AnyDown", "AnyUp")
    button:SetScript("OnClick", function() clicks = clicks + 1 end)
    SetOverrideBindingClick(button, true, "PAD1", "TestBoundButton")
    wow.SetKeyDown("PAD1", true)
    wow.SetKeyDown("PAD1", false)
    assert.equal(0, clicks)
  end)
end)

describe("wow_stubs sounds (spec 023 T4)", function()
  before_each(function() wow.Reset() end)

  it("SOUNDKIT has the stepper sound, and PlaySound records each call and returns success, handle", function()
    assert.equal(856, SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON)
    assert.equal(857, SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_OFF)
    assert.same({}, wow.sounds)
    local ok, handle = PlaySound(SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON)
    assert.is_true(ok)
    assert.equal(1, handle)
    wow.inCombat = true
    PlaySound(5)
    assert.same({ { id = 856, inCombat = false }, { id = 5, inCombat = true } }, wow.sounds)
  end)

  it("PlaySound raises for a sound kit ID that isn't a number, like the client", function()
    assert.has_error(function() PlaySound() end)
    assert.has_error(function() PlaySound("856") end)
    assert.same({}, wow.sounds)
  end)

  it("Reset clears the recorded sounds and puts the globals back", function()
    PlaySound(1)
    PlaySound = nil
    wow.Reset()
    assert.same({}, wow.sounds)
    assert.is_function(PlaySound)
    assert.is_table(SOUNDKIT)
  end)

  describe("fidelity against Blizzard's export", function()
    local function Read(file)
      local f = assert(io.open(wow.BlizzardUIPath() .. "/" .. file, "r"))
      local text = f:read("*a")
      f:close()
      return (text:gsub("\r\n", "\n"))
    end
    local function has(text, needle)
      assert.is_truthy(text:find(needle, 1, true), "missing in export: " .. needle)
    end

    it("matches the sound kit table, PlaySound's arguments and the stepper's use of the sound", function()
      if not wow.HasBlizzardUI() then pending(wow.BLIZZARD_UI_MISSING) end
      local kit = Read("Blizzard_SharedXML/Mainline/SoundKitConstants.lua")
      has(kit, "SOUNDKIT = {")
      has(kit, "IG_MAINMENU_OPTION_CHECKBOX_ON = 856,")
      has(kit, "IG_MAINMENU_OPTION_CHECKBOX_OFF = 857,")
      for _, name in ipairs({ "OPEN", "HIGHLIGHT", "CLOSE" }) do
        name = "GAMEPAD_RADIAL_MENU_" .. name
        has(kit, name .. " = " .. SOUNDKIT[name] .. ",")
      end
      -- Forever loads the "Family" (Mainline) folder of Blizzard_SharedXML.
      has(Read("Blizzard_SharedXML/Blizzard_SharedXML.toc"), "[Family]\\SoundKitConstants.lua")
      local docs = Read("Blizzard_APIDocumentationGenerated/SoundDocumentation.lua")
      local at = docs:find('Name = "PlaySound",', 1, true)
      assert.is_truthy(at)
      local entry = docs:sub(at, docs:find("\n\t\t},", at, true))
      has(entry, '{ Name = "soundKitID", Type = "number", Nilable = false },')
      has(entry, '{ Name = "success", Type = "bool", Nilable = false },')
      has(entry, '{ Name = "soundHandle", Type = "SoundHandle", Nilable = false },')
      local steppers = Read("Blizzard_SharedXML/Mainline/SharedUIPanelTemplates.lua")
      has(steppers, "function DropdownWithSteppersMixin:OnIncrementClicked(button, buttonName, down)\n"
        .. "\tself:Increment();\n\n\tPlaySound(SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON);")
    end)
  end)
end)

describe("wow_stubs GameTooltip (spec 023 T6)", function()
  before_each(function() wow.Reset() end)

  -- A new tooltip, anchored for `owner`.
  local function Anchored(owner)
    local tip = wow.MakeGameTooltip()
    GameTooltip_SetDefaultAnchor(GameTooltip, owner)
    return tip
  end

  it("is absent until made, and Reset removes it", function()
    local names = { "GameTooltip", "GameTooltip_SetDefaultAnchor", "GameTooltipDefaultContainer" }
    for _, name in ipairs(names) do assert.is_nil(_G[name]) end
    assert.has_error(function() wow.GameTooltipProblems() end)
    local tip = wow.MakeGameTooltip()
    assert.equal(tip, wow.gameTooltip)
    assert.equal(tip.proxy, GameTooltip)
    wow.Reset()
    for _, name in ipairs(names) do assert.is_nil(_G[name]) end
    assert.is_nil(wow.gameTooltip)
  end)

  it("starts hidden, unprotected and without an owner, and reads like a GameTooltip", function()
    local tip = wow.MakeGameTooltip()
    assert.is_nil(GameTooltip:GetOwner())
    assert.is_false(GameTooltip:IsShown())
    assert.is_false(GameTooltip:IsVisible())
    assert.equal("GameTooltip", GameTooltip:GetObjectType())
    assert.equal("GameTooltip", GameTooltip:GetName())
    assert.equal(UIParent, tip.raw:GetParent())
    assert.is_false((tip.raw:IsProtected()))
    assert.same({}, tip.calls)
    assert.same({}, wow.GameTooltipProblems())
  end)

  it("the default anchor hides it, clears it, sets the owner and one point, and keeps the parent", function()
    local owner = CreateFrame("Frame")
    local tip = wow.MakeGameTooltip()
    tip.Take({}, "Other")
    tip.raw:SetPoint("TOP", UIParent)
    assert.is_true(GameTooltip:IsShown())
    GameTooltip_SetDefaultAnchor(GameTooltip, owner)
    assert.equal(owner, GameTooltip:GetOwner())
    assert.is_false(GameTooltip:IsShown())
    assert.is_nil(tip.text)
    assert.equal(1, tip.raw:GetNumPoints())
    local point, relative = tip.raw:GetPoint(1)
    assert.same({ "BOTTOMRIGHT", "GameTooltipDefaultContainer" }, { point, relative:GetName() })
    assert.equal(UIParent, tip.raw:GetParent())
    assert.same({ { "anchor", owner } }, tip.calls)
    assert.has_error(function() GameTooltip_SetDefaultAnchor({}, owner) end)
  end)

  it("SetOwner hides and clears it, and it can be placed with one point (spec 033)", function()
    local owner = CreateFrame("Frame")
    local tip = wow.MakeGameTooltip()
    tip.Take({}, "Other")
    GameTooltip:SetOwner(owner, "ANCHOR_NONE")
    assert.equal(owner, GameTooltip:GetOwner())
    assert.is_false(GameTooltip:IsShown())
    assert.same({ nil, 0 }, { tip.text, tip.raw:GetNumPoints() })
    tip.raw:SetPoint("TOP", UIParent)
    GameTooltip:ClearAllPoints()
    GameTooltip:SetPoint("TOPLEFT", owner, "TOPRIGHT", 5, -15)
    assert.equal(1, tip.raw:GetNumPoints())
    assert.same({ "TOPLEFT", owner, "TOPRIGHT", 5, -15 }, { tip.raw:GetPoint(1) })
    assert.has_error(function() GameTooltip:SetOwner(nil, "ANCHOR_NONE") end)
    assert.has_error(function() GameTooltip:SetOwner(owner, "ANCHOR_RIGHT") end)
    assert.same({}, wow.GameTooltipProblems())
  end)

  it("SetText needs text, Show needs an owner and text, and Hide clears the owner", function()
    local owner = CreateFrame("Frame")
    local tip = wow.MakeGameTooltip()
    GameTooltip:SetText("A")
    GameTooltip:Show()
    assert.is_false(GameTooltip:IsShown()) -- no owner
    GameTooltip_SetDefaultAnchor(GameTooltip, owner)
    GameTooltip:Show()
    assert.is_false(GameTooltip:IsShown()) -- no text
    GameTooltip:SetText("A")
    assert.is_false(GameTooltip:IsShown()) -- not shown yet
    GameTooltip:Show()
    assert.is_true(GameTooltip:IsShown())
    assert.equal("A", tip.text)
    GameTooltip:Hide()
    assert.is_false(GameTooltip:IsShown())
    assert.is_nil(GameTooltip:GetOwner())
    assert.has_error(function() GameTooltip:SetText(nil) end)
    assert.has_error(function() GameTooltip.Show() end) -- a method
  end)

  it("AddLine adds a line below a text, and a new text, owner or Hide drops them (spec 038)", function()
    local owner = CreateFrame("Frame")
    local tip = wow.MakeGameTooltip()
    GameTooltip:SetOwner(owner, "ANCHOR_NONE")
    assert.has_error(function() GameTooltip:AddLine("B") end) -- no text yet
    for _, drop in ipairs({ function() GameTooltip:SetText("C") end, function() GameTooltip:Hide() end,
      function() GameTooltip:SetOwner(owner, "ANCHOR_NONE") end, function() tip.Take({}, "Other") end }) do
      GameTooltip:SetText("A", 1, 1, 1)
      GameTooltip:AddLine("B", 1, 0.5, 0, true)
      assert.same({ { "B", 1, 0.5, 0, true } }, tip.lines)
      assert.has_error(function() GameTooltip:AddLine(nil) end)
      drop()
      assert.same({}, tip.lines)
    end
    assert.same({}, wow.GameTooltipProblems())
  end)

  it("each entry method shows and returns true, or does what its answer says", function()
    for _, name in ipairs({ "SetItemByID", "SetSpellByID", "SetMountBySpellID", "SetToyByItemID",
      "SetCompanionPet" }) do
      local owner = {}
      local tip = Anchored(owner)
      local function Call() return GameTooltip[name](GameTooltip, 5, false) end
      assert.is_true(Call())
      assert.is_true(GameTooltip:IsShown())
      assert.equal(name .. " 5 false", tip.text)
      assert.same({ name, 5, false }, tip.calls[#tip.calls])
      tip.answers[name] = "stopped"
      assert.is_false(Call())
      assert.equal(owner, GameTooltip:GetOwner())
      assert.is_true(GameTooltip:IsShown())
      assert.is_nil(tip.text)
      tip.answers[name] = "error"
      assert.is_nil(Call())
      assert.equal(owner, GameTooltip:GetOwner())
      tip.answers[name] = "raise"
      assert.has_error(Call)
      tip.answers[name] = function(...) return select("#", ...), ... end
      assert.same({ 2, 5, false }, { Call() })
      tip.answers[name] = "none"
      assert.is_false(Call())
      assert.is_false(GameTooltip:IsShown())
      assert.is_nil(GameTooltip:GetOwner())
      tip.answers[name] = "missing"
      assert.is_nil(GameTooltip[name])
      assert.same({}, wow.GameTooltipProblems())
      wow.Reset()
    end
  end)

  it("secrets: spells, mounts and SetText take them, and items, toys and pets refuse them", function()
    local tip = Anchored({})
    _G.issecretvalue = function(value) return value == 5 end
    assert.is_true(GameTooltip:SetSpellByID(5, false, true))
    assert.is_true(GameTooltip:SetMountBySpellID(5))
    assert.has_error(function() GameTooltip:SetItemByID(5) end)
    assert.has_error(function() GameTooltip:SetToyByItemID(5) end)
    assert.has_error(function() GameTooltip:SetCompanionPet(5) end)
    GameTooltip:SetText(5)
    assert.equal(5, tip.text)
    tip.refusesSecretText = true
    assert.has_error(function() GameTooltip:SetText(5) end)
    GameTooltip:SetText("plain")
    assert.equal("plain", tip.text)
  end)

  it("GetOwner, SetText, Show, Hide and the anchor can be changed, and other code can take or hide it", function()
    local owner, other = {}, {}
    local tip = Anchored(owner)
    tip.answers.GetOwner = function() return other end
    assert.equal(other, GameTooltip:GetOwner())
    for _, name in ipairs({ "GetOwner", "SetText", "Show", "Hide" }) do
      tip.answers[name] = "raise"
      assert.has_error(function() return GameTooltip[name](GameTooltip, "x") end)
      tip.answers[name] = "missing"
      assert.is_nil(GameTooltip[name])
      tip.answers[name] = nil
    end
    tip.Take(other, "Other")
    assert.same({ other, "Other", true }, { GameTooltip:GetOwner(), tip.text, GameTooltip:IsShown() })
    tip.Vanish()
    assert.is_nil(GameTooltip:GetOwner())
    assert.is_false(GameTooltip:IsShown())
    tip.answers.anchor = "raise"
    assert.has_error(function() GameTooltip_SetDefaultAnchor(GameTooltip, owner) end)
    assert.equal(owner, GameTooltip:GetOwner())
    tip.answers.anchor = function() end
    tip.Vanish()
    GameTooltip_SetDefaultAnchor(GameTooltip, owner)
    assert.is_nil(GameTooltip:GetOwner())
  end)

  it("runs before and after around each call, GetOwner and the anchor, even when the call raises", function()
    local owner = {}
    local tip = wow.MakeGameTooltip()
    local log = {}
    for _, name in ipairs({ "anchor", "SetItemByID", "GetOwner", "Hide" }) do
      tip.before[name] = function()
        log[#log + 1] = "before " .. name .. " " .. tostring(tip.owner == owner) .. " " .. tostring(tip.text)
        tip.answers = {} -- too late for this call
      end
      tip.after[name] = function()
        log[#log + 1] = "after " .. name .. " " .. tostring(tip.owner == owner) .. " " .. tostring(tip.text)
      end
    end
    GameTooltip_SetDefaultAnchor(GameTooltip, owner)
    assert.is_true(GameTooltip:SetItemByID(5))
    assert.equal(owner, GameTooltip:GetOwner())
    GameTooltip:Hide()
    assert.same({ "before anchor false nil", "after anchor true nil", "before SetItemByID true nil",
      "after SetItemByID true SetItemByID 5", "before GetOwner true SetItemByID 5",
      "after GetOwner true SetItemByID 5", "before Hide true SetItemByID 5", "after Hide false nil" }, log)
    log, tip.answers.SetItemByID = {}, "raise"
    assert.has_error(function() GameTooltip:SetItemByID(5) end)
    assert.same({ "before SetItemByID false nil", "after SetItemByID false nil" }, log)
    assert.is_true(GameTooltip:SetItemByID(5))
  end)

  it("records and refuses writes, hooks, scripts and other functions, and reports anchors and rawset", function()
    local tip = wow.MakeGameTooltip()
    for _, fn in ipairs({
      function() GameTooltip.UpdateTooltip = 1 end, function() hooksecurefunc(GameTooltip, "Show", print) end,
      function() GameTooltip:HookScript("OnHide", print) end, function() GameTooltip:SetScript("OnHide", nil) end,
      function() GameTooltip:SetParent(nil) end, function() GameTooltip:SetSize(1, 1) end,
    }) do
      assert.has_error(fn)
    end
    assert.same({ "wrote UpdateTooltip", "wrote Show", "called HookScript", "called SetScript", "called SetParent",
      "called SetSize" }, wow.GameTooltipProblems())
    tip.writes, tip.badCalls = {}, {}
    rawset(GameTooltip, "x", 1)
    CreateFrame("Frame", nil, GameTooltip)
    CreateFrame("Frame"):SetPoint("TOP", GameTooltip)
    CreateFrame("Frame"):CreateTexture():SetAllPoints(tip.raw)
    assert.same({ "rawset x", "parented to the tooltip", "anchored to the tooltip", "anchored to the tooltip" },
      wow.GameTooltipProblems())
  end)

  it("matches the export", function()
    if not wow.HasBlizzardUI() then pending(wow.BLIZZARD_UI_MISSING) end
    local function Read(file)
      local f = assert(io.open(wow.BlizzardUIPath() .. "/" .. file, "r"))
      local text = f:read("*a")
      f:close()
      return (text:gsub("\r\n", "\n"))
    end
    local function has(text, needle, from)
      local at = text:find(needle, from or 1, true)
      assert.is_truthy(at, "missing in export: " .. needle)
      return at
    end
    local function Body(text, header)
      local at = has(text, header)
      return text:sub(at, has(text, "\nend\n", at))
    end
    local xml = Read("Blizzard_GameTooltip/Mainline/GameTooltip.xml")
    has(xml, '<GameTooltip name="GameTooltip" inherits="GameTooltipTemplate" parent="UIParent">')
    assert.truthy(xml:find('<Frame name="GameTooltipDefaultContainer"[^>]*parent="UIParent" hidden="true">'))
    assert.is_nil(xml:find('protected="true"', 1, true))
    has(Read("Blizzard_GameTooltip/Blizzard_GameTooltip.toc"), "[Family]\\GameTooltip.xml")
    local anchor = Body(Read("Blizzard_SharedXML/SharedTooltipTemplates.lua"),
      "function GameTooltip_SetDefaultAnchor(tooltip, parent)")
    local owner = has(anchor, 'tooltip:SetOwner(parent, "ANCHOR_NONE");')
    assert.is_true(owner < has(anchor, "tooltip:SetPoint(point, GameTooltipDefaultContainer);"))
    has(Read("Blizzard_SharedXML/SharedTooltipTemplates.lua"), "tooltip:AddLine(text, r, g, b, wrap, leftOffset);")

    local handler = Read("Blizzard_SharedXMLGame/Tooltip/TooltipDataHandler.lua")
    has(Body(handler, "function TooltipDataHandlerMixin:ProcessInfo(info)"),
      "return securecallfunction(self.InternalProcessInfo, self, info);") -- nil on an error
    local process = Body(handler, "function TooltipDataHandlerMixin:InternalProcessInfo(info)")
    local at = has(process, "if not tooltipData then")
    at = has(process, "self:Hide();", at)
    at = has(process, "return false;", at)
    at = has(process, "self:ClearLines();", at)
    at = has(process, "if ProcessTooltipPreCalls(tooltipType, self, tooltipData) then\n\t\treturn false;", at)
    at = has(process, "self:Show();", at)
    has(process, "return true;", at)
    local getters = { SetItemByID = "GetItemByID", SetSpellByID = "GetSpellByID",
      SetMountBySpellID = "GetMountBySpellID", SetToyByItemID = "GetToyByItemID",
      SetCompanionPet = "GetCompanionPet" }
    local docs = Read("Blizzard_APIDocumentationGenerated/TooltipInfoDocumentation.lua")
    for name, takesSecrets in pairs(wow.GAME_TOOLTIP.entries) do
      has(handler, "\t\t" .. name .. ' = "' .. getters[name] .. '",')
      local start = has(docs, 'Name = "' .. getters[name] .. '",')
      local entry = docs:sub(start, has(docs, "\n\t\t},", start))
      has(entry, "MayReturnNothing = true")
      has(entry, 'SecretArguments = "' .. (takesSecrets and "AllowedWhenTainted" or "AllowedWhenUntainted") .. '"')
    end
    local tooltip = Read("Blizzard_APIDocumentationGenerated/FrameAPITooltipDocumentation.lua")
    local setText = tooltip:sub(has(tooltip, 'Name = "SetText",'))
    assert.is_true(has(setText, 'SecretArguments = "AllowedWhenTainted"')
      < has(setText, '{ Name = "text", Type = "cstring", Nilable = false, ConditionalSecret = true }'))
    has(Read("Blizzard_ActionBar/Shared/ActionButton.lua"), "if ( GameTooltip:GetOwner() == self ) then")
    local edit = Read("Blizzard_GamepadActionBars/ActionBarEditFrame.lua")
    has(edit, 'tooltip:SetOwner(self, "ANCHOR_NONE");')
    has(edit, 'tooltip:ClearAllPoints();\n\ttooltip:SetPoint("TOPLEFT", self.BindingInfoFrame, "TOPRIGHT", 5, -15);')
  end)
end)

describe("wow_stubs emotes and UnitFactionGroup (spec 030)", function()
  before_each(function() wow.Reset() end)

  it("installs no emote globals until asked, and Reset removes them", function()
    assert.is_nil(_G.EmoteList)
    wow.InstallEmotes()
    assert.same({ "WAVE", "DANCE", "BOW" }, _G.EmoteList)
    assert.equal("DANCE", _G.TextEmoteSpeechList[3])
    assert.equal(628, _G.MAXEMOTEINDEX)
    assert.equal("DANCE", _G.EMOTE10_TOKEN)
    assert.equal("/dance", _G.EMOTE10_CMD1)
    assert.equal("FORTHEALLIANCE", _G.EMOTE454_TOKEN)
    wow.Reset()
    assert.is_nil(_G.EmoteList)
    assert.is_nil(_G.TextEmoteSpeechList)
    assert.is_nil(_G.MAXEMOTEINDEX)
    assert.is_nil(_G.EMOTE10_TOKEN)
    assert.is_nil(_G.EMOTE10_CMD1)
  end)

  it("lets a test override or remove each part", function()
    wow.InstallEmotes({
      emoteList = "nope", speechList = false, max = "x", tokens = { [5] = "HI" }, commands = false,
    })
    assert.equal("nope", _G.EmoteList)
    assert.is_nil(_G.TextEmoteSpeechList)
    assert.equal("x", _G.MAXEMOTEINDEX)
    assert.equal("HI", _G.EMOTE5_TOKEN)
    assert.is_nil(_G.EMOTE10_TOKEN)
    assert.is_nil(_G.EMOTE5_CMD1)
  end)

  it("answers UnitFactionGroup for the player from wow.playerFaction", function()
    assert.equal("Alliance", (_G.UnitFactionGroup("player")))
    wow.playerFaction = "Horde"
    local tag, localized = _G.UnitFactionGroup("player")
    assert.equal("Horde", tag)
    assert.equal("Horde", localized)
    assert.is_nil(_G.UnitFactionGroup("target"))
    wow.Reset()
    assert.equal("Alliance", (_G.UnitFactionGroup("player")))
  end)

  it("records each C_ChatInfo.PerformEmote call's arguments, count, combat and secure state", function()
    assert.is_true(_G.C_ChatInfo.PerformEmote("DANCE"))
    wow.inCombat = true
    wow.performEmoteResult = false -- restricted
    assert.is_false(_G.C_ChatInfo.PerformEmote("CHEER", nil))
    _G.C_ChatInfo.PerformEmote("WAVE", "Target", true)
    -- A trailing nil isn't in `args`, but `n` counts it.
    assert.same({
      { args = { "DANCE" }, n = 1, inCombat = false, secure = false },
      { args = { "CHEER" }, n = 2, inCombat = true, secure = false },
      { args = { "WAVE", "Target", true }, n = 3, inCombat = true, secure = false },
    }, wow.emotePerforms)
    assert.is_nil(_G.C_ChatInfo.SendChatMessage) -- only PerformEmote is faked
    wow.Reset()
    assert.same({}, wow.emotePerforms)
    assert.is_true(wow.performEmoteResult)
    assert.is_function(_G.C_ChatInfo.PerformEmote)
  end)

  it("records a PerformEmote call made inside secure code as secure", function()
    local button = CreateFrame("Button", "SofaboundStubEmoteTest", UIParent, "SecureActionButtonTemplate")
    local header = CreateFrame("Frame", nil, UIParent, "SecureHandlerStateTemplate")
    SecureHandlerWrapScript(button, "OnClick", header, "return false")
    button:SetScript("PostClick", function() _G.C_ChatInfo.PerformEmote("DANCE") end)
    button:Click()
    assert.equal(1, #wow.emotePerforms)
    assert.is_false(wow.emotePerforms[1].secure) -- PostClick is insecure
  end)

  it("matches PerformEmote in the export's API documentation", function()
    if not wow.HasBlizzardUI() then pending(wow.BLIZZARD_UI_MISSING) end
    local f = assert(io.open(wow.BlizzardUIPath()
      .. "/Blizzard_APIDocumentationGenerated/ChatInfoDocumentation.lua", "r"))
    local text = f:read("*a")
    f:close()
    local at = assert(text:find('Name = "PerformEmote",', 1, true), "PerformEmote missing in export")
    local entry = text:sub(at, (text:find('Name = "RegisterAddonMessagePrefix"', at, true)))
    for _, needle in ipairs({ "HasRestrictions = true",
      '{ Name = "emoteName", Type = "cstring", Nilable = false }',
      '{ Name = "targetName", Type = "cstring", Nilable = true }',
      '{ Name = "success", Type = "bool", Nilable = false }' }) do
      assert.is_truthy(entry:find(needle, 1, true), "missing in export: " .. needle)
    end
  end)
end)

describe("buff and unit event stubs (spec 040)", function()
  before_each(wow.Reset)

  it("RegisterUnitEvent fires only for its units, until RegisterEvent or UnregisterEvent", function()
    local frame, units = CreateFrame("Frame"), {}
    frame:SetScript("OnEvent", function(_, _, unit) units[#units + 1] = unit end)
    local function Fire()
      units = {}
      for _, unit in ipairs({ "player", "target", "pet" }) do wow.FireEvent("UNIT_AURA", unit) end
      return units
    end
    assert.is_true(frame:RegisterUnitEvent("UNIT_AURA", "player", "pet"))
    assert.is_true(frame:IsEventRegistered("UNIT_AURA"))
    assert.same({ "player", "pet" }, Fire())
    frame:RegisterUnitEvent("UNIT_AURA", "target")
    assert.same({ "target" }, Fire())
    frame:RegisterEvent("UNIT_AURA")
    assert.same({ "player", "target", "pet" }, Fire())
    frame:RegisterUnitEvent("UNIT_AURA", "player")
    frame:UnregisterEvent("UNIT_AURA")
    assert.is_false(frame:IsEventRegistered("UNIT_AURA"))
    assert.same({}, Fire())
  end)

  it("matches the export's API documentation", function()
    if not wow.HasBlizzardUI() then pending(wow.BLIZZARD_UI_MISSING) end
    local function Field(name, kind, nilable)
      return '{ Name = "' .. name .. '", Type = "' .. kind .. '", Nilable = ' .. tostring(nilable)
    end
    for _, want in ipairs({
      { "UnitAura", "GetAuraCasterGUID", { "RequiresValidUnitAuraInstance = true",
        Field("auraInstanceUnit", "UnitToken", false), Field("auraInstanceID", "number", false),
        Field("casterGUID", "WOWGUID", true) } },
      { "UnitAura", "GetAuraDataByAuraInstanceID", { Field("unit", "UnitTokenRestrictedForAddOns", false),
        Field("auraInstanceID", "number", false), Field("aura", "AuraData", true) } },
      { "PlayerScript", "GetPlayerInfoByGUID", { "MayReturnNothing = true", Field("guid", "WOWGUID", false),
        Field("localizedClass", "cstring", false), Field("englishClass", "cstring", false),
        Field("localizedRace", "cstring", false), Field("englishRace", "cstring", false),
        Field("sex", "number", false), Field("name", "string", false), Field("realmName", "cstring", false),
        Field("level", "number", true) } },
      { "PartyInfo", "IsGUIDInGroup", { Field("guid", "WOWGUID", false), Field("category", "luaIndex", true),
        Field("isInGroup", "bool", false) } },
      { "Unit", "UnitGUID", { Field("unit", "UnitTokenPvPRestrictedForAddOns", false),
        Field("result", "WOWGUID", true) } },
      { "SimpleFrameAPI", "RegisterUnitEvent", { Field("eventName", "cstring", false),
        Field("units", "UnitTokenType", false) .. ", StrideIndex = 1", Field("registered", "bool", false) } },
      { "FrameScript", "canaccesstable", { Field("table", "LuaValueReference", false),
        Field("canAccessTable", "bool", false) } },
      { "UnitConstants", "UnitAuraUpdateInfo", { Field("isFullUpdate", "bool", false),
        '{ Name = "addedAuras", Type = "table", InnerType = "AuraData", Nilable = true',
        '{ Name = "updatedAuraInstanceIDs", Type = "table", InnerType = "number", Nilable = true' } },
    }) do
      local file = assert(io.open(wow.BlizzardUIPath() .. "/Blizzard_APIDocumentationGenerated/" .. want[1]
        .. "Documentation.lua", "r"))
      local text = file:read("*a")
      file:close()
      local at = assert(text:find('Name = "' .. want[2] .. '",', 1, true), want[2])
      local entry = text:sub(at, (text:find("\n\t\t},", at, true)))
      local from = 1
      for _, needle in ipairs(want[3]) do -- in this order
        local found = entry:find(needle, from, true)
        assert.is_truthy(found, want[2] .. ": " .. needle)
        from = found
      end
    end
  end)
end)

describe("StaticPopup_IsAnyDialogShown (spec 041)", function()
  it("is true while either fake pop-up is shown, with or without the controller UI", function()
    wow.Reset()
    local IsShown = _G.StaticPopup_IsAnyDialogShown
    assert.is_false(IsShown())
    wow.SetStaticPopupShown("DEATH", true)
    assert.is_true(IsShown())
    wow.SetStaticPopupShown("DEATH", false)
    wow.InstallGamepadUI()
    assert.is_false(IsShown())
    wow.SetInputStyle("Gamepad")
    local popup = CreateFrame("Frame")
    wow.OpenStaticPopup(popup)
    assert.is_true(IsShown())
    wow.CloseStaticPopup(popup)
    assert.is_false(IsShown())
  end)

  it("exists in the export, and asks for the first shown dialog", function()
    if not wow.HasBlizzardUI() then pending(wow.BLIZZARD_UI_MISSING) end
    local file = assert(io.open(wow.BlizzardUIPath() .. "/Blizzard_StaticPopup/StaticPopup.lua", "r"))
    local text = file:read("*a")
    file:close()
    assert.is_truthy(text:find("function StaticPopup_IsAnyDialogShown%(%)%s+return GetFirstShownDialog%(%) ~= nil"))
  end)
end)
