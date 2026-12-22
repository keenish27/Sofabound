-- The Settings window (spec 038 T3): opening, layout and art, rows, mouse and controller, tooltip, footer,
-- closing, and what its checkboxes do to the running modules.
local wow = require("tests.wow_stubs")

local GLOW_ATLAS = "gamepad-uiframemetal-largeportrait-focus"
local BAR, HOVER, DIVIDER = "Options_List_Active", "Options_List_Hover", "Options_HorizontalDivider"
local BOX, TICK, TICK_OFF = "checkbox-minimal", "checkmark-minimal", "checkmark-minimal-disabled"
local ATLASES = { GLOW_ATLAS, BAR, HOVER, DIVIDER, BOX, TICK, TICK_OFF, "gamepad-largecursor" }
local OPEN, CLOSE, ON, OFF = 839, 840, 856, 857
local COMBAT = "Settings can be opened after combat."
local KEYS = { "PAD1", "PAD2", "PADLSHOULDER", "PADRSHOULDER", "PADDUP", "PADDDOWN", "PADDLEFT", "PADDRIGHT" }

describe("Settings window (spec 038 T3)", function()
  local ns, Window, Internal, tip

  -- Loads the addon in the gamepad style. opts: saved (SofaboundDB), flat (no atlases), before(ns).
  local function Init(opts)
    opts = opts or {}
    ns = wow.LoadAddon({ savedVariables = { SofaboundDB = opts.saved, SofaboundCharDB = opts.char } })
    wow.InstallGamepadUI()
    wow.SetInputStyle("Gamepad")
    if not opts.flat then
      for _, atlas in ipairs(ATLASES) do wow.knownAtlases[atlas] = true end
    end
    if opts.before then opts.before(ns) end
    wow.FireEvent("ADDON_LOADED", wow.ADDON_NAME)
    tip = wow.MakeGameTooltip()
    Window, Internal = ns.SettingsWindow, ns.SettingsWindowInternal
    wow.sounds = {}
  end

  local function W() return Internal.Widgets() end
  local function State() return Internal.State() end
  local function Owner() return W().frame.keyOwner end
  local function Bound() return wow.overrideBindings[Owner()] ~= nil end

  local function Press(...)
    for _, key in ipairs({ ... }) do wow.PressKey(key) end
  end

  local function Sounds()
    local out = {}
    for i, sound in ipairs(wow.sounds) do out[i] = sound.id end
    return out
  end

  -- The shown row of the setting `id`, on its page (chosen with the mouse).
  local function Row(id)
    for i, page in ipairs(State().pages) do
      for n, data in ipairs(page.rows) do
        if data.id == id then
          if State().page ~= i then W().categories[i]:Click() end
          return W().rows[n]
        end
      end
    end
    error("no row " .. id)
  end

  -- A real mouse click: the pointer enters the row first.
  local function Hover(frame) frame.scripts.OnEnter(frame) end
  local function Leave(frame) frame.scripts.OnLeave(frame) end

  -- What has the focus: "list <page>", "defaults" or the row's id.
  local function Focus()
    local state = State()
    if state.area == "list" then return "list " .. state.pages[state.page].id end
    return state.area == "defaults" and "defaults" or state.row
  end

  -- The control the arrow points at, or nil when it's hidden. It moves exactly while it's visible.
  local function ArrowOn()
    local arrow = W().arrow
    assert.equal(arrow:IsVisible(), arrow.move:IsPlaying())
    if not arrow:IsVisible() then return nil end
    assert.equal(1, arrow:GetNumPoints())
    return (select(2, arrow:GetPoint(1)))
  end

  local function FooterText()
    local out = {}
    if not W().footer:IsVisible() then return nil end
    for _, prompt in ipairs(W().footer.prompts) do
      if prompt.icon:IsShown() then
        out[#out + 1] = prompt.icon.label:GetText() .. (prompt.icon2 and "/" .. prompt.icon2.label:GetText() or "")
          .. " " .. prompt.text:GetText()
      end
    end
    return table.concat(out, ", ")
  end

  local function EnterCombat()
    wow.FireEvent("PLAYER_REGEN_DISABLED")
    wow.inCombat = true
  end

  local function LeaveCombat()
    wow.inCombat = false
    wow.FireEvent("PLAYER_REGEN_ENABLED")
  end

  local function AssertNothingLeft()
    local widgets = W()
    assert.is_false(Window.IsShown())
    assert.is_false(widgets.footer:IsShown())
    assert.is_false(widgets.arrow:IsShown())
    assert.is_false(widgets.arrow.move:IsPlaying())
    assert.is_false(widgets.frame.glow:IsShown())
    for _, list in ipairs({ widgets.categories, widgets.rows }) do
      for _, control in ipairs(list) do
        assert.is_nil(control.focusLook)
        assert.is_nil(control.hovered)
        assert.is_false(control.band:IsShown())
        if control.button then assert.is_false(control.button.highlightLocked == true) end
      end
    end
    assert.is_false(widgets.defaults.highlightLocked == true)
    assert.is_false(GameTooltip:IsShown())
  end

  after_each(function()
    assert.same({}, wow.blocked)
    assert.same({}, wow.errors)
    assert.same({}, wow.GameTooltipProblems())
  end)

  describe("opening", function()
    before_each(function() Init() end)

    it("makes no frame before the first open, and adds itself to UISpecialFrames once", function()
      assert.is_nil(_G.SofaboundSettingsWindow)
      assert.is_nil(W())
      assert.is_false(Window.IsShown())
      Window.Close()
      for _ = 1, 2 do
        assert.is_true(Window.Open())
        Window.Close()
      end
      local count = 0
      for _, name in ipairs(UISpecialFrames) do
        if name == "SofaboundSettingsWindow" then count = count + 1 end
      end
      assert.equal(1, count)
    end)

    it("starts on Rings with focus in the category list, also after another page", function()
      Window.Open()
      assert.equal("list rings", Focus())
      Press("PADRSHOULDER", "PADDRIGHT")
      assert.equal("tabSwitch.enabled", Focus())
      Window.Close()
      Window.Open()
      assert.equal("list rings", Focus())
      assert.equal("Rings", W().frame.pageTitle:GetText())
    end)

    it("leaves an open window as it is; Toggle closes it", function()
      Window.Open()
      Press("PADDRIGHT")
      assert.is_true(Window.Open())
      assert.equal("rings.enabled", Focus())
      Window.Toggle()
      assert.is_false(Window.IsShown())
      Window.Toggle()
      assert.is_true(Window.IsShown())
    end)

    it("closes open rings and the ring editor first", function()
      ns.RingEditor.Open()
      assert.is_true(ns.RingEditor.IsShown())
      local order, closeAll = {}, ns.Ring.CloseAll
      ns.Ring.CloseAll = function()
        order[#order + 1] = Window.IsShown()
        return closeAll()
      end
      Window.Open()
      assert.same({ false }, order)
      assert.is_false(ns.RingEditor.IsShown())
      assert.is_nil(wow.overrideBindings[ns.RingEditor.GetOwner()])
      assert.is_true(Bound())
    end)

    it("leaves out missing modules' rows and empty pages, and works with no page at all", function()
      ns.AHBuyConfirm, ns.AHXShortcuts, ns.AHSearchShortcuts, ns.AHSellPlace = nil, nil, nil, nil
      ns.RingEditor = nil
      Window.Open()
      assert.equal(2, #W().categories)
      Window.Close()
      ns.Rings, ns.MinimapButton, ns.TabSwitch, ns.StickScroll = nil, nil, nil, nil
      Window.Open()
      Press(unpack(KEYS))
      Window.Open()
      W().defaults:Click()
      assert.equal(0, #State().pages)
      assert.is_false(W().categories[1]:IsShown())
    end)
  end)

  describe("layout and art", function()
    local function At(region)
      local point, relative, relativePoint, x, y = region:GetPoint(1)
      assert.same({ "TOPLEFT", W().frame, "TOPLEFT" }, { point, relative, relativePoint })
      return { x, -y, region:GetWidth(), region:GetHeight() }
    end

    it("follows the spec's table", function()
      Init()
      Window.Open()
      local frame = W().frame
      assert.equal(_G.SofaboundSettingsWindow, frame)
      assert.equal(_G.SofaboundSettingsFooter, W().footer)
      assert.same({ 740, 424, "DIALOG" }, { frame:GetWidth(), frame:GetHeight(), frame:GetFrameStrata() })
      assert.same({ "CENTER", UIParent, "CENTER", 0, 0 }, { frame:GetPoint(1) })
      assert.equal("Sofabound Settings", frame.TitleContainer.TitleText:GetText())
      assert.equal("Interface\\AddOns\\Sofabound\\Media\\Icon", frame:GetPortrait():GetTexture())
      assert.same({ 8, 60, 180, 356 }, At(frame.listInset))
      assert.same({ 192, 60, 540, 356 }, At(frame.pageInset))
      assert.same({ 208, 78, 380, 22 }, At(frame.pageTitle))
      assert.same({ 620, 76, 96, 22 }, At(W().defaults))
      assert.same({ 200, 110, 524, 1 }, At(frame.divider))
      assert.same({ "TOP", frame, "BOTTOM", 0, -4 }, { W().footer:GetPoint(1) })
      for i, name in ipairs({ "Rings", "Windows", "Auction House" }) do
        assert.same({ 10, 72 + (i - 1) * 22, 175, 20 }, At(W().categories[i]))
        assert.equal(name, W().categories[i].label:GetText())
      end
      for i = 1, 5 do assert.same({ 200, 122 + (i - 1) * 35, 524, 26 }, At(W().rows[i])) end
      local parent, child = W().rows[1], W().rows[4]
      assert.same({ "LEFT", parent, "LEFT", 37, 0 }, { parent.label:GetPoint(1) })
      assert.same({ "LEFT", child, "LEFT", 52, 0 }, { child.label:GetPoint(1) })
      assert.same({ 193, 178 }, { parent.label:GetWidth(), child.label:GetWidth() })
      assert.same({ "GameFontNormal", "GameFontNormalSmall" }, { parent.label.fontObject, child.label.fontObject })
      assert.same({ "LEFT", parent, "LEFT", 235, 0 }, { parent.check:GetPoint(1) })
      assert.same({ 30, 29 }, { parent.check:GetSize() })
      assert.same({ "LEFT", child, "LEFT", 235, 0 }, { child.button:GetPoint(1) })
      assert.same({ 200, 22 }, { child.button:GetSize() })
      assert.equal("Edit Rings", child.button:GetText())
    end)

    it("draws each page's rows in order, and only their own controls", function()
      Init()
      Window.Open()
      for i, page in ipairs(State().pages) do
        W().categories[i]:Click()
        assert.equal(page.label, W().frame.pageTitle:GetText())
        for n, row in ipairs(W().rows) do
          local data = page.rows[n]
          assert.equal(data ~= nil, row:IsShown())
          if data then
            assert.equal(data.label, row.label:GetText())
            assert.equal(data.kind == "checkbox", row.check:IsShown())
            assert.equal(data.kind == "button", (row.button and row.button:IsShown()) == true)
          end
        end
      end
    end)

    it("uses the design's atlases, and SETTINGS_DEFAULTS for the button", function()
      _G.SETTINGS_DEFAULTS = "Standard"
      finally(function() _G.SETTINGS_DEFAULTS = nil end)
      Init({ saved = { rings = { enabled = false } } })
      Window.Open()
      local frame, category = W().frame, W().categories[1]
      assert.same({ BAR, true }, { category.selected:GetAtlas(), category.selected.useAtlasSize })
      assert.same({ HOVER, true }, { category.band:GetAtlas(), category.band.useAtlasSize })
      assert.equal(DIVIDER, frame.divider:GetAtlas())
      assert.equal("GameFontHighlightHuge", frame.pageTitle.template)
      assert.equal("Standard", W().defaults:GetText())
      assert.same({ 1, 1, 1, 0.1 }, W().rows[1].band.colorTexture)
      assert.equal(BOX, W().rows[1].check.box:GetAtlas())
      Row("ahBuyConfirm.enabled")
      assert.equal(TICK, W().rows[1].check.tick:GetAtlas())
    end)

    it("falls back to flat art, and still works", function()
      Init({ flat = true, before = function()
        wow.missingTemplates.ButtonFrameTemplate = true
        wow.missingTemplates.InsetFrameTemplate = true
        wow.missingTemplates.UIPanelButtonTemplate = true
        _G.GameFontHighlightHuge, _G.GRAY_FONT_COLOR, _G.NORMAL_FONT_COLOR = nil, nil, nil
      end })
      Window.Open()
      local category, row = W().categories[1], W().rows[1]
      assert.same({ 1, 1, 1, 0.12 }, category.selected.colorTexture)
      assert.same({ 1, 1, 1, 0.08 }, category.band.colorTexture)
      assert.same({ 1, 1, 1, 0.15 }, W().frame.divider.colorTexture)
      assert.equal("GameFontNormalHuge", W().frame.pageTitle.template)
      assert.same({ 1, 1, 1, 1 }, W().frame.pageTitle.textColor)
      assert.equal("X", row.check.tick:GetText())
      assert.is_true(row.check.tick:IsShown())
      assert.equal("Defaults", W().defaults.label:GetText())
      Press("PADDRIGHT", "PADDUP")
      assert.is_true(W().defaults.band:IsShown())
      row:Click()
      assert.is_false(row.check.tick:IsShown())
      local child = W().rows[4]
      assert.equal("GameFontDisable", child.label.fontObject)
      assert.same({ 0.5, 0.5, 0.5, 1 }, child.label.textColor)
      W().frame.closeButton:Click()
      assert.is_false(Window.IsShown())
    end)

    it("uses the question mark when the portrait can't be set, and only the ring editor's templates", function()
      Init()
      local new = ns.WindowParts.NewFromTemplate
      ns.WindowParts.NewFromTemplate = function(...)
        local frame = new(...)
        local set = frame.SetPortraitToAsset
        frame.SetPortraitToAsset = function(self, asset)
          if asset:find("Sofabound", 1, true) then error("no such file") end
          return set(self, asset)
        end
        return frame
      end
      Window.Open()
      assert.equal(ns.RingEditor.FALLBACK_PORTRAIT_ICON, W().frame:GetPortrait():GetTexture())
      local allowed = { ButtonFrameTemplate = true, InsetFrameTemplate = true, UIPanelButtonTemplate = true,
        SmartNavigationIgnoredTemplate = true }
      local function Check(frame)
        for _, template in ipairs(frame.templates or {}) do assert.is_true(allowed[template], template) end
        assert.is_false((frame:IsProtected()))
        for _, child in ipairs(frame.children) do Check(child) end
      end
      Check(W().frame)
    end)
  end)

  describe("checkboxes (AC2)", function()
    -- Every checkbox: id, module, saved path.
    local CHECKBOXES = {
      { "rings.enabled", "Rings" }, { "minimapButton.enabled", "MinimapButton" },
      { "tabSwitch.enabled", "TabSwitch" }, { "tabSwitch.windows.AuctionHouse", "TabSwitch" },
      { "tabSwitch.windows.Communities", "TabSwitch" }, { "stickScroll.enabled", "StickScroll" },
      { "stickScroll.windows.AuctionHouse", "StickScroll" }, { "stickScroll.windows.Communities", "StickScroll" },
      { "ahBuyConfirm.enabled", "AHBuyConfirm" }, { "ahXShortcuts.enabled", "AHXShortcuts" },
      { "ahSearchShortcuts.enabled", "AHSearchShortcuts" }, { "ahSellPlace.enabled", "AHSellPlace" },
    }
    local calls

    local function Saved(id)
      local value = SofaboundDB
      for key in id:gmatch("[^%.]+") do value = value[key] end
      return value
    end

    before_each(function()
      Init()
      calls = {}
      for _, entry in ipairs(CHECKBOXES) do
        local name = entry[2]
        ns[name].SettingsChanged = function() calls[#calls + 1] = name end
      end
      Window.Open()
    end)

    -- Moves the controller's focus to `id`: to the first row of its page, then down.
    local function FocusWithKeys(id)
      Row(id)
      Press("PADDRIGHT")
      for _ = 1, 6 do
        if Focus() ~= id then Press("PADDDOWN") end
      end
      assert.equal(id, Focus())
    end

    it("a click on the row, box included, or A saves, calls the module once, redraws and sounds", function()
      for _, entry in ipairs(CHECKBOXES) do
        local id, module = entry[1], entry[2]
        for _, act in ipairs({ function() Row(id):Click() end, function() Press("PAD1") end }) do
          FocusWithKeys(id)
          local row = Row(id)
          assert.is_false(row.check:IsMouseEnabled()) -- a click on the box is the row's
          for _, value in ipairs({ false, true }) do
            calls, wow.sounds = {}, {}
            act()
            assert.equal(value, Saved(id), id)
            assert.same({ module }, calls)
            assert.equal(value, row.check.tick:IsShown())
            assert.same({ value and ON or OFF }, Sounds())
            assert.equal(id, Focus())
          end
        end
      end
    end)

    it("a master greys its children at once; they keep their value and ignore clicks (AC3)", function()
      local master, child = Row("tabSwitch.enabled"), Row("tabSwitch.windows.AuctionHouse")
      master:Click()
      assert.equal(TICK_OFF, child.check.tick:GetAtlas())
      assert.is_true(child.check.tick:IsShown())
      assert.same({ 0.5, 0.5, 0.5, 1 }, child.label.textColor)
      calls, wow.sounds = {}, {}
      child:Click()
      assert.is_true(SofaboundDB.tabSwitch.windows.AuctionHouse)
      assert.same({}, calls)
      assert.same({}, wow.sounds)
      assert.equal("tabSwitch.enabled", Focus())
      Press("PADDDOWN")
      assert.equal("stickScroll.enabled", Focus())
      Press("PADDUP")
      assert.equal("tabSwitch.enabled", Focus())
      Press("PAD1")
      assert.equal(TICK, child.check.tick:GetAtlas())
      assert.same({ 1, 0.82, 0, 1 }, child.label.textColor)
      child:Click()
      assert.is_false(SofaboundDB.tabSwitch.windows.AuctionHouse)
    end)

    it("Edit Rings opens the editor after closing this window, by mouse and by A; greyed it does neither", function()
      local shown = {}
      ns.RingEditor.Open = function() shown[#shown + 1] = Window.IsShown() end
      Row("ringEditor"):Click() -- beside the button
      assert.same({}, shown)
      Row("ringEditor").button:Click()
      assert.is_false(Window.IsShown())
      Window.Open()
      FocusWithKeys("ringEditor")
      Press("PAD1")
      assert.same({ false, false }, shown)
      Window.Open()
      Row("rings.enabled"):Click()
      local button = Row("ringEditor").button
      assert.same({ false, false }, { button:IsEnabled(), button:IsMouseEnabled() })
      button:Click()
      assert.equal(2, #shown)
      Row("rings.enabled"):Click()
      assert.same({ true, true }, { button:IsEnabled(), button:IsMouseEnabled() })
    end)
  end)

  describe("controller (AC9)", function()
    before_each(function()
      Init()
      Window.Open()
    end)

    it("the list: Up and Down pick the page, A and Right enter it, nothing wraps, B closes", function()
      Press("PADDUP")
      assert.equal("list rings", Focus())
      Press("PADDDOWN")
      assert.equal("list windows", Focus())
      Press("PADDDOWN", "PADDDOWN")
      assert.equal("list auctionHouse", Focus())
      Press("PAD1")
      assert.equal("ahBuyConfirm.enabled", Focus())
      Press("PAD2")
      assert.equal("list auctionHouse", Focus())
      Press("PADDRIGHT")
      assert.equal("ahBuyConfirm.enabled", Focus())
      Press("PADDLEFT", "PAD2")
      assert.is_false(Window.IsShown())
    end)

    it("LB and RB change the page and stop at the ends, from the list and from a row", function()
      Press("PADLSHOULDER")
      assert.equal("list rings", Focus())
      Press("PADRSHOULDER")
      assert.equal("list windows", Focus())
      Press("PADDRIGHT", "PADDDOWN", "PADRSHOULDER")
      assert.equal("ahBuyConfirm.enabled", Focus())
      Press("PADRSHOULDER")
      assert.equal("ahBuyConfirm.enabled", Focus())
      Press("PADLSHOULDER")
      assert.equal("tabSwitch.enabled", Focus())
    end)

    it("rows: Down stops at the last, Up from the first reaches Defaults, and back", function()
      local opened = 0
      Internal.OpenDefaults = function() opened = opened + 1 end
      Press("PADDRIGHT")
      for _ = 1, 6 do Press("PADDDOWN") end
      assert.equal("minimapButton.enabled", Focus())
      Press("PADDLEFT", "PADDRIGHT")
      assert.equal("minimapButton.enabled", Focus()) -- the page's last focused row
      for _ = 1, 5 do Press("PADDUP") end
      assert.equal("defaults", Focus())
      Press("PADDUP", "PAD1")
      assert.equal("defaults", Focus())
      assert.equal(1, opened)
      Press("PADDDOWN")
      assert.equal("rings.enabled", Focus())
      Press("PADDUP", "PAD2")
      assert.equal("list rings", Focus())
      W().defaults:Click()
      assert.same({ "defaults", 2 }, { Focus(), opened })
    end)

    it("a category change sounds once, by key and by mouse; moving in a page doesn't", function()
      wow.sounds = {}
      Press("PADDDOWN")
      W().categories[3]:Click()
      assert.same({ ON, ON }, Sounds())
      W().categories[3]:Click()
      Press("PADDRIGHT", "PADDDOWN", "PADDUP")
      assert.same({ ON, ON }, Sounds())
    end)

    it("B acts on its release, and only when the window got the press", function()
      wow.ReleaseKey("PAD2")
      wow.KeyDown("PAD2")
      assert.is_true(Window.IsShown())
      wow.ReleaseKey("PAD2")
      assert.is_false(Window.IsShown())
      Window.Open()
      wow.ReleaseKey("PAD2")
      assert.is_true(Window.IsShown())
    end)

    it("leaves X and Y alone", function()
      assert.equal("", GetBindingAction("PAD3", true))
      assert.equal("", GetBindingAction("PAD4", true))
      for _, key in ipairs(KEYS) do
        assert.matches("^CLICK SofaboundSettings_Key%u%a*:LeftButton$", GetBindingAction(key, true))
      end
    end)
  end)

  describe("focus looks and footer (AC9, AC11)", function()
    before_each(function()
      Init()
      Window.Open()
    end)

    it("the arrow and the control's own look follow the focus", function()
      local list, rows = W().categories, W().rows
      assert.equal(list[1], ArrowOn())
      assert.same({ "RIGHT", "LEFT", 7 }, { W().arrow:GetPoint(1), select(3, W().arrow:GetPoint(1)),
        (select(4, W().arrow:GetPoint(1))) })
      assert.is_true(W().arrow:GetFrameLevel() > 505) -- over the border and its glow
      assert.is_true(list[1].band:IsShown())
      Press("PADDRIGHT")
      assert.equal(rows[1], ArrowOn())
      assert.equal(30, (select(4, W().arrow:GetPoint(1)))) -- 230 from the window's left
      assert.is_true(rows[1].band:IsShown())
      assert.is_false(list[1].band:IsShown())
      assert.is_true(list[1].selected:IsShown()) -- keeps its gold bar
      Press("PADDDOWN", "PADDDOWN", "PADDDOWN")
      assert.is_true(rows[4].button.highlightLocked)
      assert.is_false(rows[1].band:IsShown())
      Press("PADDUP", "PADDUP", "PADDUP", "PADDUP")
      assert.equal(W().defaults, ArrowOn())
      assert.is_true(W().defaults.highlightLocked)
      assert.is_false(rows[4].button.highlightLocked)
      assert.is_true(W().frame.glow:IsShown())
    end)

    it("the selected category is white with the gold bar, the others gold", function()
      Press("PADDDOWN")
      for i, selected in ipairs({ false, true, false }) do
        assert.equal(selected, W().categories[i].selected:IsShown())
        assert.equal(selected and "GameFontHighlight" or "GameFontNormal", W().categories[i].label.fontObject)
      end
    end)

    it("the footer's words match each state", function()
      assert.equal("A Select, LB/RB Category, B Close", FooterText())
      for _, keys in ipairs({ { "PADDRIGHT" }, { "PADDDOWN" }, { "PADDUP", "PADDUP" } }) do
        Press(unpack(keys))
        assert.equal("A Select, LB/RB Category, B Back", FooterText())
      end
      Press("PAD2")
      assert.equal("A Select, LB/RB Category, B Close", FooterText())
    end)

    it("outside the gamepad style none of them show, and the keys still work; a style change shows them", function()
      local function AssertPlain()
        assert.is_nil(ArrowOn())
        assert.is_nil(FooterText())
        assert.is_false(W().frame.glow:IsShown())
        assert.is_false(GameTooltip:IsShown())
        for _, row in ipairs(W().rows) do assert.is_false(row.band:IsShown()) end
        for _, category in ipairs(W().categories) do assert.is_false(category.band:IsShown()) end
      end
      Press("PADDRIGHT")
      for _, event in ipairs({ "GAME_PAD_ACTIVE_CHANGED", "INPUT_DEVICE_INTERFACE_TRANSITION" }) do
        wow.SetInputStyle("Mkb")
        wow.FireEvent(event)
        AssertPlain()
        Press("PADDDOWN", "PADDUP")
        AssertPlain()
        wow.SetInputStyle("Gamepad")
        wow.FireEvent(event)
        assert.equal(W().rows[1], ArrowOn())
        assert.truthy(FooterText())
        assert.is_true(W().frame.glow:IsShown())
        assert.is_true(GameTooltip:IsShown())
      end
      Window.Close()
      wow.FireEvent("GAME_PAD_ACTIVE_CHANGED")
      AssertNothingLeft()
    end)
  end)

  describe("tooltip (AC12)", function()
    before_each(function()
      Init()
      Window.Open()
    end)

    local function AssertTip(id, index)
      local data = Row(id).data
      assert.is_true(GameTooltip:IsShown())
      assert.equal(W().frame, GameTooltip:GetOwner())
      assert.equal(data.label, tip.text)
      assert.same({ "TOPLEFT", W().frame, "TOPRIGHT", 16, -(122 + (index - 1) * 35) }, { tip.raw:GetPoint(1) })
    end

    it("shows the focused row: its name in white, then each line in gold, wrapped", function()
      assert.is_false(GameTooltip:IsShown()) -- the list has none
      Press("PADDRIGHT", "PADDDOWN")
      AssertTip("rings.style", 2)
      local title
      for _, call in ipairs(tip.calls) do
        if call[1] == "SetText" then title = call end
      end
      assert.same({ "SetText", "Default Ring Style", 1, 1, 1 }, title)
      assert.equal(4, #tip.lines)
      for _, line in ipairs(tip.lines) do assert.same({ 1, 0.82, 0, true }, { line[2], line[3], line[4], line[5] }) end
      assert.equal("How rings open when their Style is Default.", tip.lines[1][1])
      assert.equal("|cffffffffRing:|r a large ring in the middle of the screen.", tip.lines[2][1])
      Press("PAD2")
      assert.is_false(GameTooltip:IsShown())
      Press("PADDRIGHT", "PADDUP", "PADDUP")
      assert.is_false(GameTooltip:IsShown()) -- Defaults has none
    end)

    it("the mouse wins over the focus, which comes back when it leaves", function()
      Press("PADDRIGHT")
      Hover(W().rows[5])
      AssertTip("minimapButton.enabled", 5)
      assert.is_true(W().rows[5].band:IsShown())
      Press("PADDDOWN")
      AssertTip("minimapButton.enabled", 5)
      Leave(W().rows[5])
      AssertTip("rings.style", 2)
      assert.is_false(W().rows[5].band:IsShown())
      Press("PAD2")
      Hover(W().rows[1])
      AssertTip("rings.enabled", 1)
      Leave(W().rows[1])
      assert.is_false(GameTooltip:IsShown())
    end)

    it("a row's red button passes its mouse-over on, and keeps the template's own scripts", function()
      local button = W().rows[4].button
      Hover(button)
      AssertTip("ringEditor", 4)
      assert.equal(1, button.templateEnters)
      Leave(button)
      assert.is_false(GameTooltip:IsShown())
      assert.equal(1, button.templateLeaves)
    end)

    it("a greyed row still shows it on mouse-over", function()
      W().rows[1]:Click()
      Hover(W().rows[4])
      AssertTip("ringEditor", 4)
    end)

    it("a page change drops the old row's mouse-over and shows the new focus", function()
      Press("PADDRIGHT")
      Hover(W().rows[4])
      Press("PADRSHOULDER")
      AssertTip("tabSwitch.enabled", 1)
      assert.is_false(W().rows[4].band:IsShown())
      assert.is_nil(W().rows[4].hovered)
      Press("PADDLEFT", "PADRSHOULDER")
      assert.is_false(GameTooltip:IsShown())
    end)

    it("hides while a list or the dialog is open", function()
      Press("PADDRIGHT")
      for _, mode in ipairs({ "choices", "dialog" }) do
        ns.SettingsState.SetMode(State(), mode)
        Internal.Redraw()
        assert.is_false(GameTooltip:IsShown())
        assert.is_nil(ArrowOn())
        ns.SettingsState.SetMode(State(), "browse")
        Internal.Redraw()
        AssertTip("rings.enabled", 1)
      end
    end)

    it("leaves another owner's tooltip alone", function()
      Press("PADDRIGHT")
      tip.Take({}, "Other")
      Press("PADDLEFT")
      Window.Close()
      assert.equal("Other", tip.text)
      assert.is_true(GameTooltip:IsShown())
    end)

    it("a window without a description shows only its name", function()
      ns.StickScroll.RegisterWindow({ key = "Mail", displayName = "Mail", frameName = "SofaboundTestMail",
        focusKey = "Mail", dbKey = "stickScroll", IsEnabled = function() return true end,
        Lists = function() return { main = {} } end })
      Window.Close()
      Window.Open()
      Hover(Row("stickScroll.windows.Mail"))
      assert.same({ "Mail", 0 }, { tip.text, #tip.lines })
    end)
  end)

  describe("closing (AC7)", function()
    before_each(function()
      Init()
      Window.Open()
      Press("PADDRIGHT", "PADDUP")
      Hover(W().rows[4].button)
      wow.sounds = {}
    end)

    local CLOSES = {
      Escape = function() assert.is_true(wow.CloseSpecialWindows()) end,
      ["the close X"] = function() W().frame.CloseButton:Click() end,
      ["a loading screen"] = function() wow.FireEvent("LOADING_SCREEN_ENABLED") end,
      ["combat starting"] = function() wow.FireEvent("PLAYER_REGEN_DISABLED") end,
      ["Alt-Z"] = function() -- the parent hides, then the window with it
        UIParent:Hide()
        wow.CloseSpecialWindows()
        UIParent:Show()
      end,
    }
    for name, close in pairs(CLOSES) do
      it(name .. " leaves no look, key or tooltip, and the next open starts clean", function()
        close()
        AssertNothingLeft()
        assert.is_false(Bound())
        assert.same({ CLOSE }, Sounds())
        assert.same({}, wow.uiPanelCalls)
        Window.Open()
        assert.same({ CLOSE, OPEN }, Sounds())
        assert.equal("list rings", Focus())
        assert.is_true(Bound())
        assert.is_false(GameTooltip:IsShown())
      end)
    end

    it("a parent that only hides clears everything too, and its return draws the window again", function()
      UIParent:Hide()
      assert.is_false(Bound())
      assert.is_false(W().arrow:IsShown())
      assert.is_false(GameTooltip:IsShown())
      UIParent:Show()
      assert.is_true(Bound())
      assert.equal(W().defaults, ArrowOn())
    end)

    it("in lockdown it hides now, the keys do nothing and are freed once after combat", function()
      wow.inCombat = true
      wow.FireEvent("PLAYER_REGEN_DISABLED")
      AssertNothingLeft()
      assert.is_true(Bound())
      local calls = #wow.overrideCalls
      Press(unpack(KEYS))
      assert.is_false(Window.IsShown())
      assert.equal(calls, #wow.overrideCalls)
      LeaveCombat()
      assert.is_false(Bound())
      assert.equal(calls + 1, #wow.overrideCalls)
    end)

    it("keys and clicks do nothing in lockdown while it's still shown", function()
      wow.inCombat = true
      Press(unpack(KEYS))
      W().categories[2]:Click()
      W().rows[1]:Click()
      W().rows[4].button:Click()
      W().defaults:Click()
      assert.equal("defaults", Focus())
      assert.is_true(SofaboundDB.rings.enabled)
      assert.is_true(Window.IsShown())
      wow.inCombat = false
    end)

    it("doesn't open in combat; the text is for the caller to show", function()
      assert.is_nil(Window.Refusal())
      EnterCombat()
      assert.equal(COMBAT, Window.Refusal())
      assert.is_false(Window.Open())
      Window.Toggle()
      assert.is_false(Window.IsShown())
      assert.same({}, wow.uiErrors)
      LeaveCombat()
      assert.is_true(Window.Open())
    end)
  end)

  -- From settings_spec.lua, through this window. Its own keys lie over the modules', so each check runs after
  -- it closed. In combat the window can't be used, so those cases call SettingsData.Set.
  describe("what a change does to the running modules", function()
    local TAB = "SofaboundTabIndicators_"

    local function Change(id)
      Window.Open()
      Row(id):Click()
      Window.Close()
    end

    local function Set(id, value)
      for _, page in ipairs(ns.SettingsData.Pages()) do
        for _, row in ipairs(page.rows) do
          if row.id == id then assert.is_true(ns.SettingsData.Set(row, value)) end
        end
      end
    end

    local function Action(key) return GetBindingAction(key, true) end

    local function LoadAuctionHouse()
      local ah = wow.MakeAuctionHouse()
      wow.MakeCommoditiesBuyFrame(ah)
      wow.MakeSellFrames(ah)
      wow.MakeSearchBar(ah)
      wow.MakeSellPlacement(ah)
      wow.loadedAddOns.Blizzard_AuctionHouseUI = true
      wow.FireEvent("ADDON_LOADED", "Blizzard_AuctionHouseUI")
      wow.SetSmartNavigationActiveFrame(ah)
      wow.SetGamepadFocus(ah, true)
      return ah
    end

    local function InitWithAuctionHouse()
      Init({ before = function()
        wow.InstallRestrictedActions()
        wow.MakeSmartNavigation()
      end })
      return LoadAuctionHouse()
    end

    local function AssertBumpers(key)
      assert.equal(key and "CLICK " .. TAB .. key .. "Left:LeftButton" or "", Action("PADLSHOULDER"))
      assert.equal(key and "CLICK " .. TAB .. key .. "Right:LeftButton" or "", Action("PADRSHOULDER"))
    end

    it("bumpers: the master and each window unbind and bind again", function()
      InitWithAuctionHouse()
      AssertBumpers("AuctionHouse")
      assert.is_true(_G[TAB .. "AuctionHouse"]:IsVisible())
      for _, id in ipairs({ "tabSwitch.enabled", "tabSwitch.windows.AuctionHouse" }) do
        Change(id)
        AssertBumpers(nil)
        assert.is_false(_G[TAB .. "AuctionHouse"]:IsVisible())
        Change(id)
        AssertBumpers("AuctionHouse")
        assert.is_true(_G[TAB .. "AuctionHouse"]:IsVisible())
      end
      Change("tabSwitch.windows.Communities")
      AssertBumpers("AuctionHouse")
    end)

    it("bumpers: a change in combat is saved at once and applied after it", function()
      InitWithAuctionHouse()
      EnterCombat()
      local mark = #wow.overrideCalls
      Set("tabSwitch.windows.AuctionHouse", false)
      Set("tabSwitch.windows.AuctionHouse", true)
      Set("tabSwitch.enabled", false)
      assert.is_false(SofaboundDB.tabSwitch.enabled)
      assert.equal(mark, #wow.overrideCalls)
      LeaveCombat()
      AssertBumpers(nil)
      EnterCombat()
      Set("tabSwitch.enabled", true)
      LeaveCombat()
      AssertBumpers("AuctionHouse")
      for _, call in ipairs(wow.overrideCalls) do assert.is_false(call.inCombat) end
    end)

    it("the buy confirmation: off frees A and B with the dialog open, on binds them; in combat both wait", function()
      local ah = InitWithAuctionHouse()
      ah.BuyDialog:StartPurchase()
      ah.BuyDialog:SetState("PriceConfirmed")
      local function AssertBuy(bound)
        assert.equal(bound and "CLICK SofaboundAHBuyConfirmA:LeftButton" or "", Action("PAD1"))
        assert.equal(bound and "CLICK SofaboundAHBuyConfirmB:LeftButton" or "", Action("PAD2"))
      end
      AssertBuy(true)
      Change("ahBuyConfirm.enabled")
      AssertBuy(false)
      AssertBumpers("AuctionHouse") -- no longer paused by the dialog
      Change("ahBuyConfirm.enabled")
      AssertBuy(true)
      for _, value in ipairs({ false, true }) do
        EnterCombat()
        local mark = #wow.overrideCalls
        Set("ahBuyConfirm.enabled", value)
        assert.equal(value, SofaboundDB.ahBuyConfirm.enabled)
        assert.equal(mark, #wow.overrideCalls)
        LeaveCombat()
        AssertBuy(value)
      end
      for _, call in ipairs(wow.overrideCalls) do assert.is_false(call.inCombat) end
    end)

    it("the X shortcuts: off frees X, on binds it again", function()
      local ah = InitWithAuctionHouse()
      wow.SelectCommodity(ah, 2589, 30)
      wow.RunOnUpdate(0)
      assert.equal("CLICK SofaboundAHX:LeftButton", Action("PAD3"))
      Change("ahXShortcuts.enabled")
      assert.equal("", Action("PAD3"))
      assert.is_false(ns.AHXShortcuts.IsLive())
      Change("ahXShortcuts.enabled")
      assert.equal("CLICK SofaboundAHX:LeftButton", Action("PAD3"))
    end)

    describe("the search shortcuts", function()
      local function AssertSearch(live, icons)
        assert.equal(live and "CLICK SofaboundAHSearch_Select:LeftButton" or "", Action("PADBACK"))
        assert.equal(live and "CLICK SofaboundAHSearch_Start:LeftButton" or "", Action("PADFORWARD"))
        for _, icon in ipairs({ ns.AHSearchShortcuts.GetIcons() }) do assert.equal(icons, icon:IsVisible()) end
      end

      it("off frees both keys and hides both icons, on brings them back", function()
        InitWithAuctionHouse()
        AssertSearch(true, true)
        Change("ahSearchShortcuts.enabled")
        AssertSearch(false, false)
        wow.RunOnUpdate(0.25) -- the poll doesn't bring them back
        AssertSearch(false, false)
        Change("ahSearchShortcuts.enabled")
        AssertSearch(true, true)
      end)

      it("off in combat only hides the icons; the keys are freed after it", function()
        InitWithAuctionHouse()
        wow.inCombat = true -- lockdown already started
        wow.FireEvent("PLAYER_REGEN_DISABLED")
        Set("ahSearchShortcuts.enabled", false)
        AssertSearch(true, false)
        Set("ahSearchShortcuts.enabled", true)
        AssertSearch(true, false)
        Set("ahSearchShortcuts.enabled", false)
        LeaveCombat()
        AssertSearch(false, false)
      end)
    end)

    it("the Sell slot jump: off stops the next jump, in combat too; on lets the next one jump", function()
      local ah = InitWithAuctionHouse()
      local bags = _G.CreateFrame("Frame", nil, UIParent)
      wow.RunOnUpdate(0)
      ah.Tabs[2]:Click()
      local loc = wow.NewItemLocation(2589, 5, nil, { kind = "commodity" })
      -- From the bags back to the Auction House with the item on the cursor. Returns the jumps made.
      local function Jumps()
        wow.SetGamepadFocus(bags, true)
        wow.RunOnUpdate(0)
        wow.SetCursorItem(loc)
        wow.ahSearchCalls = {}
        wow.SetGamepadFocus(ah, true)
        wow.RunOnUpdate(0)
        wow.RunOnUpdate(0.25)
        local count = 0
        for _, call in ipairs(wow.ahSearchCalls) do
          if call.method == "SetTargetButtonForFrame" then count = count + 1 end
        end
        return count
      end
      Change("ahSellPlace.enabled")
      assert.equal(0, Jumps())
      Change("ahSellPlace.enabled")
      assert.equal(2, Jumps()) -- the slot, then nil
      assert.equal(loc, wow.cursorItem)
      EnterCombat()
      Set("ahSellPlace.enabled", false)
      LeaveCombat()
      assert.equal(0, Jumps())
    end)

    it("right stick scrolling: the master and a window stop and start it; a change in combat waits", function()
      Init({ before = wow.MakeSmartNavigation })
      local ah = wow.MakeAuctionHouse()
      local lists = wow.MakeAuctionHouseLists(ah)
      for _, name in ipairs(wow.AUCTION_HOUSE_LIST_NAMES) do
        lists[name]:Hide()
        if lists[name]:GetParent() ~= ah then lists[name]:GetParent():Hide() end
      end
      wow.SetAuctionHouseListShown(lists.browse, true)
      wow.SetListScroll(lists.browse, 1000, 500)
      wow.SetSmartNavigationPanel(ah, true)
      wow.loadedAddOns.Blizzard_AuctionHouseUI = true
      wow.FireEvent("AUCTION_HOUSE_SHOW")
      wow.FireEvent("ADDON_LOADED", "Blizzard_AuctionHouseUI")
      -- The boxes given to Blizzard's scrolling since the last look, false for none.
      local function Sent()
        local out = {}
        for i, call in ipairs(wow.smartNavigationScrollCalls) do out[i] = call.box or false end
        wow.smartNavigationScrollCalls = {}
        return out
      end
      local box = lists.browse.ScrollBox
      assert.same({ box }, Sent())
      for _, id in ipairs({ "stickScroll.enabled", "stickScroll.windows.AuctionHouse" }) do
        Change(id)
        assert.same({ false }, Sent())
        Change(id)
        assert.same({ box }, Sent())
      end
      EnterCombat()
      Set("stickScroll.enabled", false)
      assert.same({}, Sent())
      LeaveCombat()
      assert.same({ false }, Sent())
    end)

    it("a 0.8.2 save with Auction House scrolling off shows that row off, the others on", function()
      Init({ saved = { schemaVersion = 1, ahStickScroll = { enabled = false } } })
      Window.Open()
      assert.is_false(Row("stickScroll.windows.AuctionHouse").check.tick:IsShown())
      assert.is_true(Row("stickScroll.windows.Communities").check.tick:IsShown())
      assert.is_true(Row("stickScroll.enabled").check.tick:IsShown())
    end)

    describe("controller item rings", function()
      local ring

      local function Tap() wow.RunClickCommand("SofaboundRing1") end

      before_each(function()
        Init({ char = { rings = { list = { { id = "1", slices = { { kind = "item", id = 111 } } } } } } })
        wow.SetStick(2, 0, 0)
        ring = ns.Rings.Get("1")
      end)

      it("off: a tap opens nothing, and an open ring closes; on: it opens again", function()
        Change("rings.enabled")
        Tap()
        assert.is_false(ring:IsOpen())
        Change("rings.enabled")
        Tap()
        assert.is_true(ring:IsOpen())
        Set("rings.enabled", false) -- opening the window would close the ring itself
        assert.is_false(ring:IsOpen())
      end)

      it("off in combat closes an open ring after it", function()
        Tap()
        EnterCombat()
        Set("rings.enabled", false)
        assert.is_true(ring:IsOpen())
        LeaveCombat()
        assert.is_false(ring:IsOpen())
        Tap()
        assert.is_false(ring:IsOpen())
      end)
    end)
  end)
end)
