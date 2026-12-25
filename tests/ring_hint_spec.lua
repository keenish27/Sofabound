-- RingHint (spec 043 T2: AC11): the "A Use, B Close" line on the Ring display and the flyout, through
-- rings opened with their buttons. SettingsData's row for it is in settings_data_spec.lua.
local wow = require("tests.wow_stubs")

local BG, BORDER = "gamepad-footer-slot-bg", "gamepad-footer-slot-frameneutral"

describe("RingHint (spec 043 T2)", function()
  local ns, ring, buttons, errorsAllowed

  local function InitWith(o)
    ns = wow.LoadAddon({
      savedVariables = {
        SofaboundDB = { ringFlick = o.flick or false, ringFlyoutHints = o.setting, rings = { style = o.style } },
        SofaboundCharDB = { rings = { list = { { id = "1", slices = { { kind = "spell", id = 1 } } } } } },
      },
    })
    if not o.noIcons then wow.InstallInputIcons() end
    for _, atlas in ipairs(o.atlases or {}) do wow.knownAtlases[atlas] = true end
    if o.before then o.before() end
    wow.FireEvent("ADDON_LOADED", "Sofabound")
    wow.FireEvent("VARIABLES_LOADED")
    wow.FireEvent("PLAYER_ENTERING_WORLD", true, false)
    wow.AdvanceTime(0)
    ring = ns.Rings.Get("1")
  end

  -- o: flick (the saved option, default false), setting, style, atlases, noIcons, before (runs before login).
  local function Load(o)
    InitWith(o or {})
    wow.InstallMacros()
    wow.InstallActionBar()
    _G.UIParent.stubRect = { 0, 0, 1000, 800 }
    buttons = wow.MakeGamepadActionBar().buttons
  end

  local function Tap() wow.RunClickCommand("SofaboundRing1") end
  local function Open()
    Tap()
    assert.is_true(ring:IsOpen())
  end
  local function Close()
    Tap() -- the stick is centered, so it only closes
    assert.is_false(ring:IsOpen())
  end

  local function RingHint() return ring.display.hint end
  local function FlyoutHint() return ring.display.flyout.hint end
  local function Labels(hint)
    return { hint.prompts[1].text:GetText(), hint.prompts[2].text:GetText() }
  end
  local function Icons(hint)
    return { hint.prompts[1].icon.icon:GetAtlas(), hint.prompts[2].icon.icon:GetAtlas() }
  end

  -- The only point of `hint`, whole.
  local function AssertAt(hint, ...)
    assert.equal(1, hint:GetNumPoints())
    assert.same({ ... }, { hint:GetPoint(1) })
  end
  local function AssertAbove() AssertAt(FlyoutHint(), "BOTTOM", ring.display.flyout.root, "TOP", 0, 4) end
  local function AssertBelow() AssertAt(FlyoutHint(), "TOP", ring.display.flyout.root, "BOTTOM", 0, -4) end

  -- Puts the ring's macro on a button with its center at x, y.
  local function PlaceAt(x, y)
    local names, button = ns.RingData.Names("1"), buttons.Left.Left[1]
    if _G.GetMacroIndexByName(names.macro) == 0 then
      _G.CreateMacro(names.macro, 11, "/click " .. names.button, true)
    end
    wow.actions[button.action] = { type = "macro", id = _G.GetMacroIndexByName(names.macro) }
    button.stubCenter = { x, y }
  end

  local function TakeErrors(count)
    assert.equal(count, #wow.errors)
    for _, err in ipairs(wow.errors) do assert.matches("boom", tostring(err)) end
    wow.errors = {}
  end

  before_each(function() errorsAllowed = false end)
  after_each(function()
    wow.inCombat = false
    assert.same({}, wow.blocked)
    if not errorsAllowed then assert.same({}, wow.errors) end
  end)

  it("shows in Press A mode only, on the display in use, and on a flyout only with the setting", function()
    for _, combat in ipairs({ false, true }) do
      for _, flick in ipairs({ false, true }) do
        for _, setting in ipairs({ true, false }) do
          for _, use in ipairs({ "ring", "flyout", "fallback" }) do
            local label = ("combat %s, flick %s, setting %s, %s"):format(tostring(combat), tostring(flick),
              tostring(setting), use)
            Load({ flick = flick, setting = setting, style = use == "ring" and "ring" or "flyout",
              before = use == "fallback" and function() ns.RingFlyout.Attach = function() end end or nil })
            wow.inCombat = combat
            Open()
            local onFlyout = use == "flyout"
            assert.equal(onFlyout, ring.display.style == "flyout", label)
            assert.equal(not flick and not onFlyout, RingHint():IsVisible(), label)
            if ring.display.flyout then
              assert.equal(not flick and onFlyout and setting, FlyoutHint():IsVisible(), label)
            end
            Close()
            assert.is_false(RingHint():IsVisible(), label)
          end
        end
      end
    end
  end)

  it("defaults to on, and a saved value that isn't a boolean becomes the default (AC12)", function()
    for _, junk in ipairs({ "false", 0, {} }) do
      Load({ setting = junk })
      assert.is_true(_G.SofaboundDB.ringFlyoutHints)
    end
    Load({ setting = false })
    assert.is_false(_G.SofaboundDB.ringFlyoutHints)
    Load()
    assert.is_true(_G.SofaboundDB.ringFlyoutHints)
  end)

  it("goes by the mode and setting at each opening; a changed mode waits for the next one", function()
    -- Alt-Z twice runs the display's OnShow again in the same session.
    local function ShowAgain()
      _G.UIParent:Hide()
      _G.UIParent:Show()
      assert.is_true(ring:IsOpen())
    end
    for _, style in ipairs({ "ring", "flyout" }) do
      Load({ style = style })
      local hint = style == "ring" and RingHint() or FlyoutHint()
      Open()
      assert.is_true(hint:IsVisible())
      assert.is_true(wow.SetSetting(ns, "ringFlick", true))
      ShowAgain()
      assert.is_true(hint:IsVisible())
      Close()
      Open()
      assert.is_false(hint:IsVisible())
      assert.is_true(wow.SetSetting(ns, "ringFlick", false))
      ShowAgain()
      assert.is_false(hint:IsVisible())
      Close()
    end
    assert.is_true(wow.SetSetting(ns, "ringFlyoutHints", false))
    Open()
    assert.is_false(FlyoutHint():IsVisible())
    Close()
    assert.is_true(wow.SetSetting(ns, "ringFlyoutHints", true))
    Open()
    assert.is_true(FlyoutHint():IsVisible())
  end)

  it("is hidden in Press A mode when another addon owns the A button's name: the session works as Flick", function()
    for _, combat in ipairs({ false, true }) do
      for _, style in ipairs({ "ring", "flyout" }) do
        Load({ style = style, before = function() _G.CreateFrame("Button", "SofaboundRing_Use", _G.UIParent) end })
        assert.is_false(ns.RingFlick.IsOptionOn())
        wow.inCombat = combat
        Open()
        assert.equal(style, ring.display.style)
        assert.is_false(RingHint():IsVisible())
        assert.is_false(FlyoutHint():IsVisible())
        Close()
        wow.inCombat = false
      end
    end
  end)

  it("is plain, 44 px high, one level above its display and in its strata, with bright prompts", function()
    Load({ atlases = { BG, BORDER } })
    for hint, parent in pairs({ [RingHint()] = ring.display.overlay, [FlyoutHint()] = ring.display.flyout.root }) do
      assert.equal(parent, hint:GetParent())
      assert.is_nil(hint:GetName())
      assert.is_false((hint:IsProtected()))
      assert.is_false(hint:IsMouseEnabled())
      assert.is_true(hint.clamped)
      assert.equal(parent:GetFrameLevel() + 1, hint:GetFrameLevel())
      assert.equal(parent:GetFrameStrata(), hint:GetFrameStrata())
      assert.equal(44, hint:GetHeight())
      assert.same({ BG, BORDER }, { hint.bg:GetAtlas(), hint.border:GetAtlas() })
      assert.same({ "Use", "Close" }, Labels(hint)) -- drawn when built
      assert.same({ "test-PAD1-normal", "test-PAD2-normal" }, Icons(hint))
      for _, prompt in ipairs(hint.prompts) do
        assert.same({ 24, 24 }, { prompt.icon:GetSize() })
        assert.equal(1, prompt.text:GetAlpha())
      end
      assert.is_false(hint:IsShown())
    end
  end)

  it("sits 6 px under the ring's art, or 216 px below the center without it", function()
    Load({ atlases = { "gamepad-radial-menu-wheelbg", "gamepad-radial-menu-selected",
      "gamepad-radial-menu-disabled" } })
    assert.is_true(ring.display.usesArt)
    AssertAt(RingHint(), "TOP", ring.display.background, "BOTTOM", 0, -6)
    Load()
    assert.is_false(ring.display.usesArt)
    AssertAt(RingHint(), "TOP", ring.display.overlay, "CENTER", 0, -216)
  end)

  it("uses Blizzard's labels, read when drawn, with fallbacks", function()
    Load()
    local function Drawn()
      Open()
      local labels = Labels(RingHint())
      Close()
      return labels
    end
    _G.CLOSE = "Schließen"
    assert.same({ "Use", "Schließen" }, Drawn())
    _G.CONTEXT_ACTION_LABEL_USE, _G.FRAME_ACTION_CLOSE = "Benutzen", "Zu"
    assert.same({ "Benutzen", "Zu" }, Drawn())
    _G.CLOSE, _G.CONTEXT_ACTION_LABEL_USE, _G.FRAME_ACTION_CLOSE = nil, nil, nil
    assert.same({ "Use", "Close" }, Drawn())
  end)

  it("without the art it's flat black, and without icons it shows a gold A and B", function()
    Load({ noIcons = true, before = function() wow.knownAtlases = {} end })
    Open()
    local hint = RingHint()
    assert.is_true(hint:IsVisible())
    assert.same({ 0, 0, 0, 0.6 }, hint.bg.colorTexture)
    assert.is_false(hint.border:IsShown())
    for i, letter in ipairs({ "A", "B" }) do
      local label = hint.prompts[i].icon.label
      assert.equal(letter, label:GetText())
      assert.is_true(label:IsShown())
      assert.same({ 1, 0.82, 0, 1 }, label.textColor)
    end
  end)

  it("shows with Enable Gamepad UI off too", function()
    Load()
    wow.SetInputStyle("Mkb")
    assert.is_false(ns.ControllerUI.IsGamepadStyle())
    Open()
    assert.is_true(RingHint():IsVisible())
  end)

  it("in combat its text and icons don't change; a changed controller shows at the next opening after it", function()
    Load({ style = "flyout" })
    local function Use(name)
      _G.InputIconTextureSetUtility.GetActiveInputIconButtonTextures = function(key)
        return { [1] = name .. key }
      end
    end
    local hint = FlyoutHint()
    Use("ps-")
    wow.inCombat = true
    local set = 0
    for _, text in ipairs({ hint.prompts[1].text, hint.prompts[2].text }) do
      local real = text.SetText
      text.SetText = function(...)
        set = set + 1
        return real(...)
      end
    end
    Open()
    assert.is_true(hint:IsVisible())
    assert.equal(0, set)
    assert.same({ "test-PAD1-normal", "test-PAD2-normal" }, Icons(hint))
    Close()
    wow.inCombat = false
    -- Drawn at an opening where it isn't shown, for a later one in combat.
    assert.is_true(wow.SetSetting(ns, "ringFlyoutHints", false))
    Open()
    assert.is_false(hint:IsVisible())
    assert.same({ "ps-PAD1", "ps-PAD2" }, Icons(hint))
  end)

  it("goes with Alt-Z and comes back with the ring", function()
    for _, style in ipairs({ "ring", "flyout" }) do
      Load({ style = style })
      Open()
      local hint = style == "ring" and RingHint() or FlyoutHint()
      _G.UIParent:Hide()
      assert.is_false(hint:IsVisible())
      _G.UIParent:Show()
      assert.equal(ring:IsOpen(), hint:IsVisible())
      assert.is_true(hint:IsVisible())
    end
  end)

  describe("the flyout's side", function()
    it("is below within 148 px of the top and above elsewhere, chosen at each opening, in combat too", function()
      Load({ style = "flyout" })
      Open() -- on no button: the middle of the screen
      AssertAbove()
      Close()
      for i, case in ipairs({ { 795, false }, { 652, true }, { 653, false }, { 400, true }, { 5, true },
        { 700, false }, { 690, false }, { 300, true } }) do
        wow.inCombat = i % 2 == 0
        PlaceAt(400, case[1])
        Open()
        if case[2] then AssertAbove() else AssertBelow() end
        assert.is_true(FlyoutHint():IsVisible())
        Close()
      end
    end)

    it("moves only when it changes, and stays while the flyout is open", function()
      Load({ style = "flyout" })
      local moves, real = 0, FlyoutHint().SetPoint
      FlyoutHint().SetPoint = function(...)
        moves = moves + 1
        return real(...)
      end
      for _, case in ipairs({ { 400, 0 }, { 700, 1 }, { 690, 1 }, { 400, 2 } }) do
        PlaceAt(400, case[1])
        Open()
        buttons.Left.Left[1].stubCenter = { 400, case[1] == 400 and 795 or 300 }
        ns.RingDisplay.Update(ring)
        wow.RunOnUpdate(0.05)
        assert.equal(case[2], moves)
        Close()
      end
    end)

    it("is above when the place can't be read or used", function()
      Load({ style = "flyout" })
      PlaceAt(400, 795)
      Open()
      AssertBelow()
      Close()
      _G.UIParent.GetRect = function() return nil end
      Open()
      AssertAbove()
      Close()
      _G.UIParent.GetRect = nil
      Open()
      AssertBelow()
      Close()
      errorsAllowed = true
      local root = ring.display.flyout.root
      local real = root.SetPoint
      root.SetPoint = function(self, point, relative, relativePoint, ...)
        if relativePoint == "BOTTOMLEFT" then error("boom") end
        return real(self, point, relative, relativePoint, ...)
      end
      Open()
      TakeErrors(1)
      AssertAbove()
    end)
  end)

  describe("an error is reported once, and the ring opens, aims and works", function()
    -- Slot 1 is up.
    local function CheckWorks()
      wow.secureActions = {}
      if not ring:IsOpen() then Open() end
      wow.SetStick(2, 0, 1)
      wow.RunOnUpdate(0.05)
      local display = ring.display
      if display.style == "flyout" then
        assert.equal(1, display.flyout.selected)
      else
        assert.equal(1, display.selected)
      end
      wow.KeyDown("PAD1")
      wow.ReleaseKey("PAD1")
      assert.equal("spell", wow.secureActions[1].type)
      assert.is_false(ring:IsOpen())
      wow.SetStick(2, 0, 0)
    end

    before_each(function() errorsAllowed = true end)

    for _, step in ipairs({ "NewFooter", "SetFooterPrompts" }) do
      it("when " .. step .. " raises while building: no hint", function()
        Load({ style = "flyout", before = function()
          local real = ns.ControllerUI[step]
          wow.expectErrors = true
          ns.ControllerUI[step] = function(first, ...)
            -- Ours is the only unnamed footer.
            if first == nil or type(first) == "table" and first:GetName() == nil then error("boom") end
            return real(first, ...)
          end
        end })
        wow.expectErrors = nil
        TakeErrors(2) -- one per display
        assert.is_nil(RingHint())
        assert.is_nil(FlyoutHint())
        CheckWorks()
        assert.is_true(ns.RingDisplay.SetStyle(ring, "ring"))
        CheckWorks()
        assert.same({}, wow.errors)
      end)
    end

    it("when drawing it raises: hidden, and back at the next opening", function()
      for _, style in ipairs({ "ring", "flyout" }) do
        Load({ style = style })
        local hint = style == "ring" and RingHint() or FlyoutHint()
        local real = ns.ControllerUI.SetFooterPrompts
        ns.ControllerUI.SetFooterPrompts = function(...)
          real(...)
          error("boom")
        end
        Open()
        TakeErrors(1)
        assert.is_false(hint:IsVisible())
        CheckWorks()
        ns.ControllerUI.SetFooterPrompts = real
        Open()
        assert.is_true(hint:IsVisible())
        CheckWorks()
        assert.same({}, wow.errors)
      end
    end)

    it("when moving it raises in combat: hidden, and moved at the next opening", function()
      Load({ style = "flyout" })
      PlaceAt(400, 795)
      wow.inCombat = true
      local hint = FlyoutHint()
      hint.SetPoint = function() error("boom") end
      Open()
      TakeErrors(1)
      assert.is_false(hint:IsVisible())
      CheckWorks()
      hint.SetPoint = nil
      Open()
      AssertBelow()
      assert.is_true(hint:IsVisible())
      assert.same({}, wow.errors)
    end)
  end)
end)
