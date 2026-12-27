-- The minimap button (spec 037 AC1-AC9; spec 038 AC4, AC5, AC7 for the right-click), on the fake Minimap
-- (wow.MakeMinimap).
local wow = require("tests.wow_stubs")

local SETTING = "minimapButton.enabled"
local ICON = "Interface\\AddOns\\Sofabound\\Media\\Icon"
local RADIUS = 104 -- 198 / 2 + 5

describe("minimap button (spec 037)", function()
  local ns, map, tip

  --- Loads the addon with the fake Minimap (unless opts.noMinimap), the tooltip and Blizzard's Options window.
  local function Init(opts)
    opts = opts or {}
    ns = wow.LoadAddon({ savedVariables = { SofaboundDB = opts.db } })
    map = not opts.noMinimap and wow.MakeMinimap() or nil
    tip = wow.MakeGameTooltip()
    wow.InstallSettings()
    if opts.before then opts.before() end
    wow.FireEvent("ADDON_LOADED", wow.ADDON_NAME)
    wow.chat = {}
  end

  local function Button() return ns.MinimapButton.GetButton() end

  -- The button's one anchor: its centre on the minimap's centre, plus an offset.
  local function Offset()
    local b = Button()
    assert.equal(1, b:GetNumPoints())
    local point, relativeTo, relativePoint, x, y = b:GetPoint(1)
    assert.same({ "CENTER", "CENTER" }, { point, relativePoint })
    assert.equal(map.proxy, relativeTo)
    return x, y
  end

  local function AssertAt(angle)
    local x, y = Offset()
    assert.near(RADIUS * math.cos(math.rad(angle)), x, 1e-6)
    assert.near(RADIUS * math.sin(math.rad(angle)), y, 1e-6)
  end

  local function IconOffset()
    local _, _, _, x, y = Button().icon:GetPoint(1)
    return { x, y }
  end

  -- Puts the cursor at an offset from the minimap's centre, in the minimap's units.
  local function PointAt(dx, dy)
    local scale = map.raw:GetEffectiveScale()
    wow.SetCursorPosition((map.raw.stubCenter[1] + dx) * scale, (map.raw.stubCenter[2] + dy) * scale)
  end

  local function DragTo(dx, dy)
    assert.is_true(wow.DragStart(Button()))
    PointAt(dx, dy)
    wow.RunOnUpdate(0.01)
    wow.DragStop(Button())
  end

  local function Hover(name)
    local handler = Button():GetScript(name)
    handler(Button())
  end

  -- Nothing raised, was blocked, or touched Minimap or the shared tooltip.
  local function AssertClean()
    assert.same({}, wow.errors)
    assert.same({}, wow.blocked)
    assert.same({}, wow.GameTooltipProblems())
    if map then
      assert.same({}, map.problems)
      assert.is_nil(next(map.proxy))
    end
  end

  after_each(AssertClean)

  it("AC1: one shown child of Minimap with the Design's sizes, layers, art and position", function()
    Init()
    assert.same({ Button() }, { map.raw:GetChildren() })
    local b = Button()
    assert.equal(map.proxy, b:GetParent())
    assert.equal("Button", b:GetObjectType())
    assert.is_nil(b:GetName())
    assert.is_true(b:IsVisible())
    assert.is_false((b:IsProtected()))
    assert.same({ 31, 31 }, { b:GetSize() })
    assert.same({ "MEDIUM", true, 8, true }, { b:GetFrameStrata(), b.fixedStrata, b:GetFrameLevel(), b.fixedLevel })
    AssertAt(155)

    local art = {}
    for _, t in ipairs(b.textures) do
      local point, relativeTo, relativePoint, x, y = t:GetPoint(1)
      if t ~= b:GetHighlightTexture() then
        assert.equal(b, relativeTo)
        art[#art + 1] = { t.layer, t:GetTexture(), t:GetWidth(), t:GetHeight(), point, relativePoint, x, y }
        assert.is_nil(t.texCoord)
      end
    end
    assert.same({
      { "BACKGROUND", 136467, 24, 24, "CENTER", "CENTER", 0, 0 },
      { "ARTWORK", ICON, 18, 18, "CENTER", "CENTER", 0, 1 },
      { "OVERLAY", 136430, 50, 50, "TOPLEFT", "TOPLEFT", 0, 0 },
    }, art)
    assert.equal(136477, b:GetHighlightTexture():GetTexture())
    assert.same({ enabled = true, angle = 155 }, SofaboundDB.minimapButton)
  end)

  describe("clicking", function()
    it("AC2: opens the closed editor and closes the open one, with nothing in chat or red", function()
      Init()
      _G.SettingsPanel:Show()
      Button():Click()
      assert.is_true(ns.RingEditor.IsShown())
      Button():Click()
      assert.is_false(ns.RingEditor.IsShown())
      assert.is_true(_G.SettingsPanel:IsShown()) -- left alone
      assert.same({}, wow.uiPanelCalls)
      assert.same({}, wow.chat)
      assert.same({}, wow.uiErrors)
    end)

    it("AC2: while placing a ring, ends placing and leaves the editor closed", function()
      Init()
      wow.InstallGamepadUI()
      wow.SetInputStyle("Gamepad")
      wow.InstallMacros()
      wow.InstallActionBar()
      wow.MakeGamepadActionBar()
      wow.AllowBarReads()
      ns.Rings.Create()
      Button():Click()
      wow.PressKey("PAD4")
      local panel = _G.SofaboundRing_PlacePanel
      assert.is_true(panel:IsShown())
      assert.is_false(ns.RingEditor.GetFrame():IsShown())
      Button():Click()
      assert.is_false(panel:IsShown())
      assert.is_false(ns.RingEditor.IsShown())
      assert.is_false(ns.RingEditor.GetFrame():IsShown())
    end)

    it("takes left and right clicks only; any other button does nothing", function()
      Init()
      assert.same({ "LeftButtonUp", "RightButtonUp" }, Button().registeredClicks)
      Button():Click("MiddleButton")
      assert.is_false(ns.RingEditor.IsShown())
      assert.is_false(ns.SettingsWindow.IsShown())
      wow.MouseDown(Button(), "MiddleButton")
      assert.same({ 0, 1 }, IconOffset())
    end)

    it("right-click opens Settings and closes it, never going back to the editor (spec 038)", function()
      Init()
      local function AssertShown(settings, editor)
        assert.same({ settings, editor }, { ns.SettingsWindow.IsShown(), ns.RingEditor.IsShown() })
      end
      Button():Click("RightButton")
      AssertShown(true, false)
      Button():Click("RightButton")
      AssertShown(false, false)
      Button():Click()
      ns.RingEditor.GetWidgets().settings:Click()
      AssertShown(true, false)
      Button():Click("RightButton")
      AssertShown(false, false)
      -- Each click takes over from the other's window.
      Button():Click("RightButton")
      Button():Click()
      AssertShown(false, true)
      Button():Click("RightButton")
      AssertShown(true, false)
      assert.same({}, wow.chat)
      assert.same({}, wow.uiErrors)
    end)

    it("right-click in combat shows the refusal in red only, and opens nothing (spec 038)", function()
      Init()
      wow.inCombat = true
      Button():Click("RightButton")
      assert.equal(1, #wow.uiErrors)
      assert.equal("Settings can be opened after combat.", wow.uiErrors[1].text)
      assert.same({}, wow.chat)
      assert.is_false(ns.SettingsWindow.IsShown())
    end)

    it("without Blizzard's error frame a refusal goes to chat", function()
      Init()
      wow.inCombat = true
      _G.UIErrorsFrame = nil
      for _, mouse in ipairs({ "LeftButton", "RightButton" }) do Button():Click(mouse) end
      assert.equal(2, #wow.chat)
    end)

    it("AC3: shows each refusal in red only, and opens nothing", function()
      for _, case in ipairs({
        { "COMBAT_TEXT", function() wow.inCombat = true end },
        { "OFF_TEXT", function() SofaboundDB.rings.enabled = false end },
        { "UNAVAILABLE_TEXT", function() ns.Rings.IsAvailable = function() return false end end },
      }) do
        Init()
        case[2]()
        Button():Click()
        assert.equal(1, #wow.uiErrors)
        assert.equal(ns.Rings[case[1]], wow.uiErrors[1].text)
        assert.same({}, wow.chat)
        assert.is_false(ns.RingEditor.IsShown())
        AssertClean()
      end
    end)

    it("moves the icon 1 px right and down while the left or right button is held", function()
      Init()
      for _, mouse in ipairs({ "LeftButton", "RightButton" }) do
        wow.MouseDown(Button(), mouse)
        assert.same({ 1, 0 }, IconOffset())
        wow.MouseUp(Button(), "MiddleButton")
        assert.same({ 1, 0 }, IconOffset())
        wow.MouseUp(Button(), mouse)
        assert.same({ 0, 1 }, IconOffset())
      end
      wow.MouseDown(Button(), "RightButton")
      Button():Hide()
      assert.same({ 0, 1 }, IconOffset())
    end)
  end)

  describe("the addon menu entry (spec 038 AC19)", function()
    -- What Blizzard's addon menu does with the TOC's AddonCompartmentFunc.
    local function Choose(mouse) _G[wow.TocMetadata("AddonCompartmentFunc")](wow.ADDON_NAME, mouse) end

    local function AssertShown(settings, editor)
      assert.same({ settings, editor }, { ns.SettingsWindow.IsShown(), ns.RingEditor.IsShown() })
    end

    it("toggles Settings on a right-click and the editor on anything else, one frame later", function()
      Init()
      for _, mouse in ipairs({ "LeftButton", "none", "MiddleButton" }) do
        if mouse == "none" then mouse = nil end
        Choose(mouse)
        AssertShown(false, false)
        wow.AdvanceTime(0)
        AssertShown(false, true)
        Choose(mouse)
        AssertShown(false, true)
        wow.AdvanceTime(0)
        AssertShown(false, false)
      end
      Choose("RightButton")
      AssertShown(false, false)
      wow.AdvanceTime(0)
      AssertShown(true, false)
      Choose("RightButton")
      AssertShown(true, false)
      wow.AdvanceTime(0)
      AssertShown(false, false)
      assert.same({}, wow.chat)
      assert.same({}, wow.uiErrors)
    end)

    it("shows each refusal in red only, also when combat starts during the wait", function()
      local function Combat() wow.inCombat = true end
      for _, case in ipairs({
        { "LeftButton", "COMBAT_TEXT", before = Combat },
        { "RightButton", "Settings can be opened after combat.", before = Combat },
        { "LeftButton", "COMBAT_TEXT", during = Combat },
        { "RightButton", "Settings can be opened after combat.", during = Combat },
        { "LeftButton", "OFF_TEXT", before = function() SofaboundDB.rings.enabled = false end },
      }) do
        Init()
        if case.before then case.before() end
        Choose(case[1])
        assert.same({}, wow.uiErrors)
        if case.during then case.during() end
        wow.AdvanceTime(0)
        assert.equal(1, #wow.uiErrors)
        assert.equal(ns.Rings[case[2]] or case[2], wow.uiErrors[1].text)
        assert.same({}, wow.chat)
        AssertShown(false, false)
        AssertClean()
      end
    end)

    it("works with Minimap Button off, and without a usable Minimap", function()
      for _, opts in ipairs({ { db = { minimapButton = { enabled = false } } }, { noMinimap = true } }) do
        Init(opts)
        Choose("LeftButton")
        wow.AdvanceTime(0)
        AssertShown(false, true)
        Choose("RightButton")
        wow.AdvanceTime(0)
        AssertShown(true, false)
        AssertClean()
      end
    end)
  end)

  describe("dragging (AC4)", function()
    it("follows the cursor's direction at any scale, keeps the radius and saves the angle", function()
      for _, scale in ipairs({ 1, 0.64 }) do
        Init()
        map.raw.effectiveScale = scale
        for _, case in ipairs({ { 300, 0, 0 }, { 0, 7, 90 }, { -50, 0, 180 }, { 0, -400, 270 } }) do
          DragTo(case[1], case[2])
          assert.near(case[3], SofaboundDB.minimapButton.angle, 1e-6)
          AssertAt(case[3])
        end
        assert.is_false(ns.RingEditor.IsShown())
        assert.is_false(ns.SettingsWindow.IsShown())
        AssertClean()
      end
    end)

    it("restores the saved angle after a reload", function()
      Init()
      DragTo(-10, -10)
      Init({ db = SofaboundDB })
      AssertAt(225)
    end)

    it("works in combat", function()
      Init()
      wow.inCombat = true
      DragTo(0, 50)
      AssertAt(90)
    end)

    it("looks pressed and glows until the drag stops, which ends the updates", function()
      Init()
      wow.DragStart(Button())
      assert.same({ 1, 0 }, IconOffset())
      assert.is_true(Button().highlightLocked)
      wow.DragStop(Button())
      assert.same({ 0, 1 }, IconOffset())
      assert.is_false(Button().highlightLocked)
      PointAt(0, 50)
      wow.RunOnUpdate(0.01)
      AssertAt(155)
    end)

    it("stays pressed when the right button is released during it", function()
      Init()
      wow.MouseDown(Button())
      wow.DragStart(Button())
      wow.MouseDown(Button(), "RightButton")
      wow.MouseUp(Button(), "RightButton")
      assert.same({ 1, 0 }, IconOffset())
      wow.MouseUp(Button())
      wow.DragStop(Button())
      assert.same({ 0, 1 }, IconOffset())
    end)

    it("ends when the button or the minimap hides mid-drag, and keeps the last angle", function()
      for _, hide in ipairs({ function() Button():Hide() Button():Show() end,
        function() map.raw:Hide() map.raw:Show() end }) do
        Init()
        wow.DragStart(Button())
        PointAt(0, 50)
        wow.RunOnUpdate(0.01)
        hide()
        PointAt(50, 0)
        wow.RunOnUpdate(0.01)
        AssertAt(90)
        assert.equal(90, SofaboundDB.minimapButton.angle)
        assert.same({ 0, 1 }, IconOffset())
        assert.is_false(Button().highlightLocked)
        AssertClean()
      end
    end)

    it("keeps the angle with the cursor on the centre, or without a centre", function()
      Init()
      DragTo(0, 0)
      AssertAt(155)
      map.raw.stubCenter = nil
      wow.DragStart(Button())
      wow.RunOnUpdate(0.01)
      AssertAt(155)
      assert.equal(155, SofaboundDB.minimapButton.angle)
    end)
  end)

  it("AC5: cleans a saved angle", function()
    Init()
    local Clean = ns.MinimapButton.CleanAngle
    for _, bad in ipairs({ "90", true, {}, 0 / 0, math.huge, -math.huge }) do assert.equal(155, Clean(bad)) end
    assert.equal(155, Clean(nil))
    for angle, want in pairs({ [515] = 155, [-10] = 350, [0] = 0, [90.5] = 90.5, [-720] = 0 }) do
      assert.equal(want, Clean(angle))
    end
    local huge = Clean(1e308)
    assert.is_true(huge >= 0 and huge <= 360)
    Init({ db = { minimapButton = { enabled = true, angle = -10 } } })
    AssertAt(350)
    Init({ db = { minimapButton = { enabled = true, angle = 0 / 0 } } })
    AssertAt(155)
  end)

  describe("tooltip (AC6)", function()
    local TEXT = "Sofabound\nClick to open the ring editor.\nRight-click to open settings.\n"
      .. "Drag to move this button."

    it("shows its four lines toward the middle of the screen, and hides on leave", function()
      Init()
      Hover("OnEnter")
      assert.is_true(tip.raw:IsShown())
      assert.equal(TEXT, tip.text)
      assert.equal(Button(), tip.owner)
      assert.same({ "TOPRIGHT", Button(), "BOTTOMLEFT", 0, 0 }, { tip.raw:GetPoint(1) })
      Hover("OnLeave")
      assert.is_false(tip.raw:IsShown())
    end)

    it("hides when the button hides", function()
      Init()
      Hover("OnEnter")
      Button():Hide()
      assert.is_false(tip.raw:IsShown())
    end)

    it("hides when a drag starts, and stays away until it ends", function()
      Init()
      Hover("OnEnter")
      wow.DragStart(Button())
      assert.is_false(tip.raw:IsShown())
      Hover("OnEnter")
      assert.is_false(tip.raw:IsShown())
      wow.DragStop(Button())
      Hover("OnEnter")
      assert.is_true(tip.raw:IsShown())
    end)
  end)

  describe("the setting (AC7)", function()
    it("is on by default, hides and shows the button at once, in combat too, and keeps the angle", function()
      Init()
      assert.is_true(Button():IsShown())
      DragTo(0, 50)
      for _, combat in ipairs({ false, true }) do
        wow.inCombat = combat
        assert.is_true(wow.SetSetting(ns, SETTING, false))
        assert.is_false(SofaboundDB.minimapButton.enabled)
        assert.is_false(Button():IsShown())
        assert.is_true(wow.SetSetting(ns, SETTING, true))
        assert.is_true(Button():IsShown())
        AssertAt(90)
        assert.equal(90, SofaboundDB.minimapButton.angle)
      end
    end)

    it("a saved off starts hidden, and ticking it shows the button", function()
      Init({ db = { minimapButton = { enabled = false, angle = 20 } } })
      assert.is_false(Button():IsShown())
      assert.is_true(wow.SetSetting(ns, SETTING, true))
      assert.is_true(Button():IsShown())
      AssertAt(20)
    end)

    it("turned off in the window hides the button at once, and the slash command still opens it", function()
      Init()
      Button():Click("RightButton")
      ns.SettingsWindowInternal.Widgets().rows[1]:Click()
      assert.is_false(SofaboundDB.minimapButton.enabled)
      assert.is_false(Button():IsShown())
      ns.SettingsWindow.Close()
      SlashCmdList.SOFABOUND("settings")
      assert.is_true(ns.SettingsWindow.IsShown())
    end)
  end)

  it("a saved off from before the General page is still off, and shows as off there (spec 041 AC7)", function()
    Init({ db = { minimapButton = { enabled = false } } })
    assert.is_false(Button():IsShown())
    ns.SettingsWindow.Open()
    local row = ns.SettingsWindowInternal.Widgets().rows[1]
    assert.equal("Minimap Button", row.label:GetText())
    assert.is_false(row.check.tick:IsShown())
    assert.is_false(SofaboundDB.minimapButton.enabled)
  end)

  it("AC8: without a usable Minimap there's no button and no error, and its setting still works", function()
    for _, junk in ipairs({ false, { GetWidth = 1 }, 5 }) do
      Init({ noMinimap = true, before = function() _G.Minimap = junk or nil end })
      assert.is_nil(Button())
      assert.is_true(wow.SetSetting(ns, SETTING, false))
      assert.is_false(SofaboundDB.minimapButton.enabled)
      AssertClean()
    end
  end)

  it("AC9: the fake Minimap catches setters, hooks and writes", function()
    local fake = wow.MakeMinimap()
    for _, use in ipairs({ function(m) m:SetSize(1, 1) end, function(m) m:HookScript("OnShow", print) end,
      function(m) m:SetScript("OnShow", print) end, function(m) m.x = 1 end,
      function(m) _G.hooksecurefunc(m, "Show", print) end }) do
      assert.has_error(function() use(fake.proxy) end)
    end
    assert.equal(5, #fake.problems)
  end)

  it("AC9: only MinimapButton.lua names Minimap, and no file names Blizzard's other minimap frames", function()
    for _, file in ipairs(wow.TocFiles()) do
      local handle = assert(io.open("Sofabound/" .. file, "r"))
      local text = handle:read("*a")
      handle:close()
      assert.is_nil(text:find("MinimapCluster", 1, true), file)
      assert.is_nil(text:find("MinimapContainer", 1, true), file)
      if file ~= "MinimapButton.lua" then assert.is_nil(text:find("%f[%w_]Minimap%f[^%w_]%s*[:.,)]"), file) end
    end
  end)
end)
