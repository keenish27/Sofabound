-- The Settings window (spec 038 T3, T4): opening, layout and art, rows, selects, the Defaults dialog, mouse and
-- controller, tooltip, footer, closing, and what its settings do to the running modules.
local wow = require("tests.wow_stubs")

local GLOW_ATLAS = "gamepad-uiframemetal-largeportrait-focus"
local BAR, HOVER, DIVIDER = "Options_List_Active", "Options_List_Hover", "Options_HorizontalDivider"
local BOX, TICK, TICK_OFF = "checkbox-minimal", "checkmark-minimal", "checkmark-minimal-disabled"
local DIALOG_GLOW, DROPDOWN = "gamepad-uiframediamondmetal-focus-small", "common-dropdown-c-button"
local ATLASES = { GLOW_ATLAS, BAR, HOVER, DIVIDER, BOX, TICK, TICK_OFF, "gamepad-largecursor", DIALOG_GLOW,
  DROPDOWN, DROPDOWN .. "-disabled", DROPDOWN .. "-hover-2", DROPDOWN .. "-pressed-2", DROPDOWN .. "-pressedhover-2",
  "common-dropdown-icon-back", "common-dropdown-icon-back-disabled", "common-dropdown-icon-next",
  "common-dropdown-icon-next-disabled" }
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

  -- Opens the window and picks the Rings page, with the focus in the list.
  local function OpenRings()
    Window.Open()
    W().categories[2]:Click()
  end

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

  -- Combat that starts with lockdown on already, so Blizzard's own hook on the joined window is refused, once.
  local function EnterLockdown()
    wow.inCombat = true
    wow.FireEvent("PLAYER_REGEN_DISABLED")
    assert.same({ { kind = "RemovePanelInfo", inCombat = true } }, wow.blocked)
    wow.blocked = {}
  end

  local function AssertNothingLeft()
    local widgets = W()
    local dialog = Internal.DefaultsDialog()
    if dialog then
      assert.same({ false, false, false }, { dialog:IsShown(), dialog.dim:IsShown(), dialog.glow:IsShown() })
      assert.is_true(widgets.defaults:GetFrameLevel() < 510)
    end
    for _, row in ipairs(widgets.rows) do
      if row.select then assert.same({ false, false }, { row.select:IsOpen(), row.select.list:IsShown() }) end
    end
    assert.equal("browse", State().mode)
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

    it("starts on General with focus in the category list, also after another page", function()
      Window.Open()
      assert.equal("list general", Focus())
      Press("PADRSHOULDER", "PADDRIGHT")
      assert.equal("rings.enabled", Focus())
      Window.Close()
      Window.Open()
      assert.equal("list general", Focus())
      assert.equal("General", W().frame.pageTitle:GetText())
    end)

    it("leaves an open window as it is; Toggle closes it", function()
      Window.Open()
      Press("PADDRIGHT")
      assert.is_true(Window.Open())
      assert.equal("minimapButton.enabled", Focus())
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
      assert.equal(4, #W().categories)
      Window.Close()
      ns.Rings, ns.MinimapButton, ns.TabSwitch, ns.StickScroll, ns.FlightList = nil, nil, nil, nil, nil
      ns.BuffThanks, ns.WhatsNew = nil, nil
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
      for i, name in ipairs({ "General", "Rings", "Windows", "Auction House", "Social" }) do
        assert.same({ 10, 72 + (i - 1) * 22, 175, 20 }, At(W().categories[i]))
        assert.equal(name, W().categories[i].label:GetText())
      end
      for i, name in ipairs({ "Minimap Button", "Show What's New", "What's New" }) do
        local label = W().rows[i].label
        assert.equal(name, label:GetText())
        assert.same({ "LEFT", W().rows[i], "LEFT", 37, 0 }, { label:GetPoint(1) }) -- none is a child row
      end
      assert.equal("Open What's New", W().rows[3].button:GetText())
      W().categories[2]:Click()
      for i = 1, 5 do assert.same({ 200, 122 + (i - 1) * 35, 524, 26 }, At(W().rows[i])) end
      local parent, child = W().rows[1], W().rows[5]
      assert.same({ "LEFT", parent, "LEFT", 37, 0 }, { parent.label:GetPoint(1) })
      assert.same({ "LEFT", child, "LEFT", 52, 0 }, { child.label:GetPoint(1) })
      assert.same({ 193, 178 }, { parent.label:GetWidth(), child.label:GetWidth() })
      assert.same({ "GameFontNormal", "GameFontNormalSmall" }, { parent.label.fontObject, child.label.fontObject })
      assert.same({ "LEFT", parent, "LEFT", 235, 0 }, { parent.check:GetPoint(1) })
      assert.same({ 30, 29 }, { parent.check:GetSize() })
      assert.same({ "LEFT", child, "LEFT", 235, 0 }, { child.button:GetPoint(1) })
      assert.same({ 200, 22 }, { child.button:GetSize() })
      assert.equal("Edit Rings", child.button:GetText())
      W().categories[3]:Click()
      local flights = W().rows[8]
      assert.equal("Flight List", flights.label:GetText())
      assert.same({ 200, 367, 524, 26 }, At(flights))
      local inset, last = At(frame.pageInset), At(flights)
      assert.is_true(last[2] + last[4] <= inset[2] + inset[4]) -- the longest page fits
      assert.same({ "LEFT", flights, "LEFT", 37, 0 }, { flights.label:GetPoint(1) })
      assert.same({ 193, "GameFontNormal" }, { flights.label:GetWidth(), flights.label.fontObject })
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
      OpenRings()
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
      local child = W().rows[5]
      assert.equal("GameFontDisable", child.label.fontObject)
      assert.same({ 0.5, 0.5, 0.5, 1 }, child.label.textColor)
      W().frame.closeButton:Click()
      assert.is_false(Window.IsShown())
    end)

    it("keeps its checkbox at 30x29, with the flat box and edge at 20 and 22 (spec 046 AC7)", function()
      for _, flat in ipairs({ false, true }) do
        Init({ flat = flat })
        Window.Open()
        local row = W().rows[1]
        assert.same({ 30, 29 }, { row.check:GetWidth(), row.check:GetHeight() })
        assert.same({ "LEFT", row, "LEFT", 235, 0 }, { row.check:GetPoint(1) })
        assert.equal(flat, row.check.flat)
        if flat then
          for size, square in pairs({ [20] = row.check.box, [22] = row.check.edge }) do
            assert.same({ size, size }, { square:GetWidth(), square:GetHeight() })
          end
        end
      end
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
      { "tabSwitch.windows.Communities", "TabSwitch" }, { "tabSwitch.windows.Options", "TabSwitch" },
      { "stickScroll.enabled", "StickScroll" },
      { "stickScroll.windows.AuctionHouse", "StickScroll" }, { "stickScroll.windows.Communities", "StickScroll" },
      { "ahBuyConfirm.enabled", "AHBuyConfirm" }, { "ahXShortcuts.enabled", "AHXShortcuts" },
      { "ahSearchShortcuts.enabled", "AHSearchShortcuts" }, { "ahSellPlace.enabled", "AHSellPlace" },
      { "flightList.enabled", "FlightList" }, { "whatsNew.enabled", "WhatsNew" },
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
      for _ = 1, 7 do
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

    it("Edit Rings opens the editor in this window's place, by mouse and by A; greyed it does neither", function()
      local opened, open = 0, ns.RingEditor.Open
      ns.RingEditor.Open = function(...)
        opened = opened + 1
        return open(...)
      end
      Row("ringEditor"):Click() -- beside the button
      assert.equal(0, opened)
      Row("ringEditor").button:Click()
      assert.same({ 1, false, true }, { opened, Window.IsShown(), ns.RingEditor.IsShown() })
      Window.Open()
      FocusWithKeys("ringEditor")
      Press("PAD1")
      assert.same({ 2, false, true }, { opened, Window.IsShown(), ns.RingEditor.IsShown() })
      Window.Open()
      Row("rings.enabled"):Click()
      local button = Row("ringEditor").button
      assert.same({ false, false }, { button:IsEnabled(), button:IsMouseEnabled() })
      button:Click()
      assert.same({ 2, true }, { opened, Window.IsShown() })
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
      assert.equal("list general", Focus())
      Press("PADDDOWN")
      assert.equal("list rings", Focus())
      Press("PADDDOWN")
      assert.equal("list windows", Focus())
      Press("PADDDOWN")
      assert.equal("list auctionHouse", Focus())
      Press("PAD1")
      assert.equal("ahBuyConfirm.enabled", Focus())
      Press("PADDLEFT")
      assert.equal("list auctionHouse", Focus())
      Press("PADDDOWN", "PADDDOWN")
      assert.equal("list social", Focus())
      Press("PAD1")
      assert.equal("buffThanks.who", Focus())
      Press("PAD2")
      assert.equal("list social", Focus())
      Press("PADDRIGHT")
      assert.equal("buffThanks.who", Focus())
      Press("PAD2", "PAD2")
      assert.is_false(Window.IsShown())
    end)

    it("LB and RB change the page and stop at the ends, from the list and from a row", function()
      Press("PADLSHOULDER")
      assert.equal("list general", Focus())
      Press("PADRSHOULDER")
      assert.equal("list rings", Focus())
      Press("PADRSHOULDER")
      assert.equal("list windows", Focus())
      Press("PADDRIGHT", "PADDDOWN", "PADRSHOULDER")
      assert.equal("ahBuyConfirm.enabled", Focus())
      Press("PADRSHOULDER")
      assert.equal("buffThanks.who", Focus())
      Press("PADRSHOULDER")
      assert.equal("buffThanks.who", Focus())
      Press("PADLSHOULDER", "PADLSHOULDER")
      assert.equal("tabSwitch.enabled", Focus())
    end)

    it("rows: Down stops at the last, Up from the first reaches Defaults, and back", function()
      OpenRings()
      local opened = 0
      Internal.OpenDefaults = function() opened = opened + 1 end
      Press("PADDRIGHT")
      for _ = 1, 6 do Press("PADDDOWN") end
      assert.equal("ringEditor", Focus())
      Press("PADDLEFT", "PADDRIGHT")
      assert.equal("ringEditor", Focus()) -- the page's last focused row
      for _ = 1, 4 do Press("PADDUP") end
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

    it("a select row: Left and Right step instead of leaving it; Left from any other row leaves", function()
      OpenRings()
      Press("PADDRIGHT", "PADDDOWN", "PADDLEFT", "PADDRIGHT", "PADDRIGHT", "PADDLEFT")
      assert.equal("rings.style", Focus())
      Press("PADDUP", "PADDLEFT")
      assert.equal("list rings", Focus())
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
      OpenRings()
      local list, rows = W().categories, W().rows
      assert.equal(list[2], ArrowOn())
      assert.same({ "RIGHT", "LEFT", 7 }, { W().arrow:GetPoint(1), select(3, W().arrow:GetPoint(1)),
        (select(4, W().arrow:GetPoint(1))) })
      assert.is_true(W().arrow:GetFrameLevel() > 505) -- over the border and its glow
      assert.is_true(list[2].band:IsShown())
      Press("PADDRIGHT")
      assert.equal(rows[1], ArrowOn())
      assert.equal(30, (select(4, W().arrow:GetPoint(1)))) -- 230 from the window's left
      assert.is_true(rows[1].band:IsShown())
      assert.is_false(list[2].band:IsShown())
      assert.is_true(list[2].selected:IsShown()) -- keeps its gold bar
      Press("PADDDOWN", "PADDDOWN", "PADDDOWN")
      assert.is_true(rows[5].button.highlightLocked)
      assert.is_false(rows[1].band:IsShown())
      Press("PADDUP", "PADDUP", "PADDUP", "PADDUP")
      assert.equal(W().defaults, ArrowOn())
      assert.is_true(W().defaults.highlightLocked)
      assert.is_false(rows[5].button.highlightLocked)
      assert.is_true(W().frame.glow:IsShown())
    end)

    it("the selected category is white with the gold bar, the others gold", function()
      Press("PADDDOWN")
      for i, selected in ipairs({ false, true, false, false, false }) do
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

    it("the footer uses Blizzard's words from _G (spec 045 AC9)", function()
      _G.ACTION_LABEL_SELECT, _G.FRAME_ACTION_BACK = "Wahl", "Zur"
      Press("PADDRIGHT")
      local text = FooterText()
      _G.ACTION_LABEL_SELECT, _G.FRAME_ACTION_BACK = nil, nil
      assert.equal("A Wahl, LB/RB Category, B Zur", text)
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
      OpenRings()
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
      AssertTip("ringEditor", 5)
      assert.is_true(W().rows[5].band:IsShown())
      Press("PADDDOWN")
      AssertTip("ringEditor", 5)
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
      local button = W().rows[5].button
      Hover(button)
      AssertTip("ringEditor", 5)
      assert.equal(1, button.templateEnters)
      Leave(button)
      assert.is_false(GameTooltip:IsShown())
      assert.equal(1, button.templateLeaves)
    end)

    it("a greyed row still shows it on mouse-over", function()
      W().rows[1]:Click()
      Hover(W().rows[5])
      AssertTip("ringEditor", 5)
    end)

    it("a page change drops the old row's mouse-over and shows the new focus", function()
      Press("PADDRIGHT")
      Hover(W().rows[5])
      Press("PADRSHOULDER")
      AssertTip("tabSwitch.enabled", 1)
      assert.is_false(W().rows[5].band:IsShown())
      assert.is_nil(W().rows[5].hovered)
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
        focusKey = "Mail", IsEnabled = function() return true end,
        Lists = function() return { main = {} } end })
      Window.Close()
      Window.Open()
      Hover(Row("stickScroll.windows.Mail"))
      assert.same({ "Mail", 0 }, { tip.text, #tip.lines })
    end)
  end)

  describe("selects (AC2, AC3, AC9)", function()
    -- id, module function, then each choice's value and text.
    local SELECTS = {
      { "rings.style", "StyleChanged", { "ring", "Ring" }, { "flyout", "Flyout" } },
      { "ringFlick", "FlickChanged", { true, "Flick" }, { false, "Press A" } },
    }
    local calls

    local function Saved(id)
      if id == "ringFlick" then return SofaboundDB.ringFlick end
      return SofaboundDB.rings.style
    end

    local function Start(opts)
      Init(opts)
      calls = {}
      ns.Rings.StyleChanged = function() calls[#calls + 1] = "StyleChanged" end
      ns.RingFlick.SettingsChanged = function() calls[#calls + 1] = "FlickChanged" end
      OpenRings()
      wow.sounds = {}
    end

    local function Select(id) return Row(id).select end
    local function Text(id) return Select(id).box.text:GetText() end

    local function FocusWithKeys(id)
      if State().area ~= "list" then Press("PAD2") end
      Press("PADDRIGHT")
      for _ = 1, 4 do if Focus() ~= "rings.enabled" then Press("PADDUP") end end
      for _ = 1, id == "ringFlick" and 2 or 1 do Press("PADDDOWN") end
      assert.equal(id, Focus())
    end

    -- Expects `value` to have been saved by one change, or nothing to have happened with `quiet`.
    local function AssertSaved(select, choice, quiet)
      assert.equal(choice[1], Saved(select[1]))
      assert.equal(choice[2], Text(select[1]))
      assert.same(quiet and {} or { select[2] }, calls)
      assert.same(quiet and {} or { ON }, Sounds())
      assert.is_false(Select(select[1]):IsOpen())
      assert.equal(select[1], Focus())
      calls, wow.sounds = {}, {}
    end

    it("has its box and arrows where the spec puts them, on select rows only", function()
      Start()
      for _, select in ipairs(SELECTS) do
        local row = Row(select[1])
        local control = row.select
        assert.same({ "LEFT", row, "LEFT", 235, 0 }, { control.parent:GetPoint(1) })
        assert.same({ 281, 26 }, { control.parent:GetSize() }) -- 435 to 716
        assert.same({ 26, 220, 26 }, { control.back:GetWidth(), control.box:GetWidth(), control.next:GetWidth() })
        assert.same({ "RIGHT", control.parent, "RIGHT", 0, 0 }, { control.next:GetPoint(1) })
        assert.same({ "RIGHT", control.next, "LEFT", -4, 0 }, { control.box:GetPoint(1) })
        assert.same({ "RIGHT", control.box, "LEFT", -5, 0 }, { control.back:GetPoint(1) })
        for i = 3, 4 do assert.equal(select[i][2], control.list.rows[i - 2].text:GetText()) end
      end
      assert.is_nil(W().rows[1].select)
      local control = Select("rings.style")
      W().categories[3]:Click()
      assert.is_false(control.parent:IsShown())
      W().categories[2]:Click()
      assert.is_true(control.box:IsVisible())
    end)

    it("shows each saved value, and the default for a junk one", function()
      for i = 3, 4 do
        Start({ saved = { rings = { style = SELECTS[1][i][1] }, ringFlick = SELECTS[2][i][1] } })
        for _, select in ipairs(SELECTS) do assert.equal(select[i][2], Text(select[1])) end
      end
      SofaboundDB.rings.style = "junk"
      Internal.Redraw()
      assert.equal("Ring", Text("rings.style"))
    end)

    it("each way to change it saves, calls the module once and sounds once; the ends do nothing", function()
      Start()
      for _, select in ipairs(SELECTS) do
        local id, first, second = select[1], select[3], select[4]
        FocusWithKeys(id)
        wow.sounds = {}
        local control = Select(id)
        Press("PADDLEFT")
        AssertSaved(select, first, true)
        Press("PADDRIGHT")
        AssertSaved(select, second)
        Press("PADDRIGHT")
        AssertSaved(select, second, true)
        Press("PADDLEFT")
        AssertSaved(select, first)
        Row("rings.enabled") -- the mouse needs no focus first
        control.next:Click()
        AssertSaved(select, second)
        control.back:Click()
        AssertSaved(select, first)
        Press("PAD1", "PADDDOWN", "PADDDOWN", "PAD1")
        AssertSaved(select, second)
        Press("PAD1", "PADDUP", "PADDUP", "PAD1")
        AssertSaved(select, first)
        control.box:Click()
        control.list.rows[2]:Click()
        AssertSaved(select, second)
        control.box:Click()
        control.list.rows[2]:Click() -- the current value
        AssertSaved(select, second, true)
        Press("PAD1", "PAD1")
        AssertSaved(select, second, true)
      end
    end)

    it("the open list has its own footer and keys; B closes it with no change", function()
      Start()
      FocusWithKeys("rings.style")
      wow.sounds = {}
      local control = Select("rings.style")
      assert.is_true(GameTooltip:IsShown())
      Press("PAD1")
      assert.is_true(control.list:IsVisible())
      assert.equal("A Select, B Cancel", FooterText())
      assert.is_nil(ArrowOn())
      assert.is_false(GameTooltip:IsShown())
      Hover(W().rows[5])
      assert.is_false(GameTooltip:IsShown())
      Leave(W().rows[5])
      Press("PADDDOWN")
      assert.equal("flyout", control:GetHighlighted())
      Press("PADLSHOULDER", "PADRSHOULDER", "PADDLEFT", "PADDRIGHT")
      assert.is_true(control:IsOpen())
      assert.equal(2, State().page)
      Press("PAD2")
      AssertSaved(SELECTS[1], SELECTS[1][3], true)
      assert.equal("A Select, LB/RB Category, B Back", FooterText())
      assert.equal(W().rows[2], ArrowOn())
      assert.is_true(GameTooltip:IsShown())
    end)

    it("a click outside only closes the list; its own live arrow also steps", function()
      Start()
      local control, other = Select("rings.style"), Select("ringFlick")
      local outside = {
        window = function() local f = W().frame f.scripts.OnMouseUp(f, "LeftButton") end,
        category = function() W().categories[3]:Click() end,
        checkbox = function() W().rows[1]:Click() end,
        ["the row behind"] = function() W().rows[2]:Click() end,
        ["Edit Rings"] = function() W().rows[5].button:Click() end,
        Defaults = function() W().defaults:Click() end,
        ["its box"] = function() control.box:Click() end,
        ["the other box"] = function() other.box:Click() end,
        ["the other arrow"] = function() other.next:Click() end,
      }
      for name, click in pairs(outside) do
        control.box:Click()
        assert.is_true(control:IsOpen(), name)
        click()
        AssertSaved(SELECTS[1], SELECTS[1][3], true)
        assert.is_true(Window.IsShown() and SofaboundDB.rings.enabled and SofaboundDB.ringFlick, name)
        assert.is_false(other:IsOpen(), name)
        assert.equal("browse", State().mode, name)
      end
      control.box:Click()
      control.next:Click()
      AssertSaved(SELECTS[1], SELECTS[1][4])
    end)

    it("a disabled part gives the mouse to its row, and a live one passes its mouse-over on", function()
      Start()
      local row = Row("rings.style")
      local control = row.select
      local function Mouse()
        return { control.back:IsMouseEnabled(), control.box:IsMouseEnabled(), control.next:IsMouseEnabled() }
      end
      assert.same({ false, true, true }, Mouse())
      for _, part in ipairs({ control.box, control.next }) do
        Hover(part)
        assert.equal("Default Ring Style", tip.text)
        assert.is_true(row.band:IsShown())
        Leave(part)
        assert.is_false(GameTooltip:IsShown())
      end
      control.next:Click()
      assert.same({ true, true, false }, Mouse())
      Row("rings.enabled"):Click()
      assert.same({ false, false, false }, Mouse())
    end)

    it("with rings off both are greyed, keep their values and can't be changed (AC3)", function()
      Start({ saved = { rings = { style = "flyout" }, ringFlick = false } })
      Row("rings.enabled"):Click()
      calls, wow.sounds = {}, {}
      for _, select in ipairs(SELECTS) do
        local control = Select(select[1])
        assert.equal(DROPDOWN .. "-disabled", control.box.bg:GetAtlas())
        assert.equal("common-dropdown-icon-back-disabled", control.back.icon:GetAtlas())
        assert.equal("common-dropdown-icon-next-disabled", control.next.icon:GetAtlas())
        assert.equal(select[4][2], Text(select[1]))
        for _, part in ipairs({ control.back, control.box, control.next }) do part:Click() end
        Row(select[1]):Click()
        assert.is_false(control:IsOpen())
        assert.equal(select[4][1], Saved(select[1]))
      end
      assert.equal("rings.enabled", Focus())
      Press("PADDDOWN")
      assert.equal("rings.enabled", Focus()) -- every row below is greyed
      assert.same({}, calls)
      assert.same({}, wow.sounds)
      Row("rings.enabled"):Click()
      assert.equal(DROPDOWN, Select("rings.style").box.bg:GetAtlas())
    end)

    it("Flyout Button Hints greys once Flick is chosen, keeps its tick and is skipped (spec 043 AC12)", function()
      Start({ saved = { ringFlick = false } })
      local row = Row("ringFlyoutHints")
      local function Look() return { row.check.tick:GetAtlas(), row.check.tick:IsShown(), row.label.textColor[1] } end
      assert.same({ "LEFT", row, "LEFT", 52, 0 }, { row.label:GetPoint(1) }) -- indented like its neighbors
      assert.same({ TICK, true, 1 }, Look())
      FocusWithKeys("ringFlick")
      Press("PADDLEFT") -- Flick
      assert.same({ TICK_OFF, true, 0.5 }, Look())
      row:Click()
      assert.is_true(SofaboundDB.ringFlyoutHints)
      Press("PADDDOWN")
      assert.equal("ringEditor", Focus())
      Hover(row)
      assert.is_true(GameTooltip:IsShown())
      Leave(row)
      Press("PADDUP", "PADDRIGHT") -- Press A
      assert.same({ TICK, true, 1 }, Look())
      Press("PADDDOWN", "PAD1")
      assert.is_false(SofaboundDB.ringFlyoutHints)
      assert.is_false(row.check.tick:IsShown())
    end)

    it("the master turned off elsewhere closes an open list", function()
      Start()
      FocusWithKeys("rings.style")
      Press("PAD1")
      SofaboundDB.rings.enabled = false
      Internal.Redraw()
      assert.is_false(Select("rings.style"):IsOpen())
      assert.same({ "browse", "rings.enabled" }, { State().mode, Focus() })
      assert.equal("A Select, LB/RB Category, B Back", FooterText())
    end)

    it("Thank Players for Buffs steps through its four choices, opens its list and is never greyed", function()
      Start({ saved = { rings = { enabled = false } } })
      ns.BuffThanks.SettingsChanged = function() calls[#calls + 1] = SofaboundDB.buffThanks.who end
      Press("PADRSHOULDER", "PADRSHOULDER", "PADRSHOULDER", "PADDRIGHT")
      assert.equal("buffThanks.who", Focus())
      assert.is_true(Select("buffThanks.who").box:IsEnabled())
      local shown = {}
      for _, key in ipairs({ "PADDLEFT", "PADDRIGHT", "PADDRIGHT", "PADDRIGHT", "PADDRIGHT", "PADDLEFT" }) do
        Press(key)
        shown[#shown + 1] = Text("buffThanks.who")
      end
      assert.same({ "Off", "Everyone", "My Group", "Not in My Group", "Not in My Group", "My Group" }, shown)
      assert.same({ "everyone", "group", "notGroup", "group" }, calls)
      Press("PAD1")
      local list = Select("buffThanks.who").list
      assert.is_true(list:IsVisible())
      for i, text in ipairs({ "Off", "Everyone", "My Group", "Not in My Group" }) do
        assert.equal(text, list.rows[i].text:GetText())
      end
      Press("PADDDOWN", "PAD1")
      assert.equal("notGroup", SofaboundDB.buffThanks.who)
      assert.is_false(Select("buffThanks.who"):IsOpen())
    end)

    it("Thank-You Delay is skipped while thanking is Off, then steps and opens its list (spec 046 AC13)", function()
      Start({ saved = { buffThanks = { delay = "3" } } })
      Row("buffThanks.who")
      Press("PADDRIGHT", "PADDDOWN")
      assert.equal("buffThanks.who", Focus())
      local control = Select("buffThanks.delay")
      assert.is_false(control.box:IsEnabled())
      assert.equal(DROPDOWN .. "-disabled", control.box.bg:GetAtlas())
      assert.equal("3 Seconds", Text("buffThanks.delay"))
      Press("PADDRIGHT") -- Everyone
      assert.is_true(control.box:IsEnabled())
      Press("PADDDOWN")
      assert.equal("buffThanks.delay", Focus())
      local shown = {}
      for _, key in ipairs({ "PADDRIGHT", "PADDRIGHT", "PADDLEFT", "PADDLEFT", "PADDLEFT", "PADDLEFT", "PADDLEFT" }) do
        Press(key)
        shown[#shown + 1] = Text("buffThanks.delay")
      end
      assert.same({ "Random", "Random", "3 Seconds", "2 Seconds", "1 Second", "No Delay", "No Delay" }, shown)
      Press("PAD1")
      assert.is_true(control.list:IsVisible())
      for i, text in ipairs({ "No Delay", "1 Second", "2 Seconds", "3 Seconds", "Random" }) do
        assert.equal(text, control.list.rows[i].text:GetText())
      end
      Press("PADDDOWN", "PAD1")
      assert.equal("1", SofaboundDB.buffThanks.delay)
      assert.is_false(control:IsOpen())
      -- The Rings page's second row is a select too, with two choices.
      local style = Select("rings.style")
      assert.equal("Ring", Text("rings.style"))
      assert.same({ true, false }, { style.parent:IsVisible(), control.parent:IsVisible() })
      assert.equal("1 Second", Text("buffThanks.delay"))
      assert.same({ false, true }, { style.parent:IsVisible(), control.parent:IsVisible() })
    end)

    it("outside the gamepad style the list has no pointer, and a style change shows it", function()
      Start()
      wow.SetInputStyle("Mkb")
      local control = Select("rings.style")
      control.box:Click()
      assert.is_false(control.list.pointer:IsShown())
      assert.is_nil(FooterText())
      wow.SetInputStyle("Gamepad")
      wow.FireEvent("GAME_PAD_ACTIVE_CHANGED")
      assert.is_true(control.list.pointer:IsShown())
      assert.equal("A Select, B Cancel", FooterText())
    end)

    it("does nothing in lockdown while it's still shown", function()
      Start()
      local control = Select("rings.style")
      control.box:Click()
      wow.inCombat = true
      control.list.rows[2]:Click()
      control.next:Click()
      Press("PADDDOWN", "PAD1")
      wow.inCombat = false
      assert.equal("ring", SofaboundDB.rings.style)
      assert.same({}, calls)
    end)
  end)

  describe("Defaults dialog (AC10, AC11, AC15)", function()
    local MOUSE_AND_KEY = { [1] = "PAD1", [2] = "PAD3", [3] = "PAD2" }

    local function Dialog() return Internal.DefaultsDialog() end
    local function XAction() return GetBindingAction("PAD3", true) end

    -- Changes every setting on every page, straight in the saved table.
    local function ChangeAll()
      local db = SofaboundDB
      db.rings.enabled, db.rings.style, db.ringFlick = false, "flyout", false
      db.ringFlyoutHints = false
      db.minimapButton.enabled, db.minimapButton.angle = false, 12
      db.whatsNew.enabled = false
      for _, key in ipairs({ "tabSwitch", "stickScroll" }) do
        db[key].enabled, db[key].windows.AuctionHouse, db[key].windows.Communities = false, false, false
      end
      db.tabSwitch.windows.Options = false
      for _, key in ipairs({ "ahBuyConfirm", "ahXShortcuts", "ahSearchShortcuts", "ahSellPlace" }) do
        db[key].enabled = false
      end
      db.flightList.enabled = false
      db.buffThanks.who, db.buffThanks.delay = "notGroup", "random"
    end

    -- Per page: true when every setting has its default, false when none has.
    local function AtDefault()
      local out = {}
      for i, page in ipairs(ns.SettingsData.Pages()) do
        for _, row in ipairs(page.rows) do
          if row.kind ~= "button" then
            local is = ns.SettingsData.Get(row) == row.default
            if out[i] == nil then out[i] = is end
            assert.equal(out[i], is, row.id)
          end
        end
      end
      return out
    end

    before_each(function()
      local ring = { id = "1", style = "flyout", slices = { { kind = "item", id = 111 } } }
      Init({ char = { rings = { list = { ring } } } })
      OpenRings()
      wow.sounds = {}
    end)

    it("place, size, texts, art and levels", function()
      W().defaults:Click()
      local dialog, frame = Dialog(), W().frame
      assert.is_true(dialog:IsVisible())
      assert.same({ 412, 110, "DIALOG" }, { dialog:GetWidth(), dialog:GetHeight(), dialog:GetFrameStrata() })
      assert.same({ "CENTER", UIParent, "CENTER", 0, 0 }, { dialog:GetPoint(1) })
      assert.equal("Reset all Sofabound settings, or only the settings on this page?\nYour rings won't change.",
        dialog.text:GetText())
      for i, want in ipairs({ { "All Settings", "PAD1", "A" }, { "These Settings", "PAD3", "X" },
        { "Cancel", "PAD2", "B" } }) do
        local button = dialog.buttons[i]
        assert.same({ "BOTTOM", dialog, "BOTTOM", (i - 2) * 130, 16 }, { button:GetPoint(1) })
        assert.same({ 120, 22 }, { button:GetSize() })
        assert.same(want, { button.label:GetText(), button.keyIcon.bindingKey, button.keyIcon.label:GetText() })
      end
      local dim = dialog.dim
      assert.same({ "TOPLEFT", frame, "TOPLEFT", 5, -58 }, { dim:GetPoint(1) })
      assert.same({ "BOTTOMRIGHT", frame, "BOTTOMRIGHT", -5, 5 }, { dim:GetPoint(2) })
      assert.same({ 0, 0, 0, 0.45 }, dim.shade.colorTexture)
      assert.same({ true, true }, { dim:IsMouseEnabled(), dialog:IsMouseEnabled() })
      -- The Defaults button is over the dim, which is over the rest; the dialog is over them all.
      assert.is_true(dim:GetFrameLevel() > 505)
      assert.is_true(W().defaults:GetFrameLevel() > dim:GetFrameLevel())
      assert.is_true(dialog:GetFrameLevel() > W().defaults:GetFrameLevel())
    end)

    it("uses the client's words for the buttons", function()
      _G.ALL_SETTINGS, _G.CURRENT_SETTINGS, _G.CANCEL = "Alle", "Diese", "Nein"
      finally(function() _G.ALL_SETTINGS, _G.CURRENT_SETTINGS, _G.CANCEL = nil, nil, nil end)
      W().defaults:Click()
      for i, word in ipairs({ "Alle", "Diese", "Nein" }) do
        assert.equal(word, Dialog().buttons[i].label:GetText())
      end
    end)

    it("takes the glow from the window and hides its footer, arrow and tooltip; all come back", function()
      Press("PADDRIGHT", "PADDUP", "PAD1")
      local function Looks()
        return { W().frame.glow:IsVisible(), W().footer:IsShown(), ArrowOn() ~= nil, Dialog().glow:IsVisible(),
          Dialog().buttons[1].keyIcon:IsVisible() }
      end
      assert.same({ false, false, false, true, true }, Looks())
      wow.SetInputStyle("Mkb")
      wow.FireEvent("GAME_PAD_ACTIVE_CHANGED")
      assert.same({ false, false, false, false, false }, Looks())
      wow.SetInputStyle("Gamepad")
      wow.FireEvent("GAME_PAD_ACTIVE_CHANGED")
      assert.same({ false, false, false, true, true }, Looks())
      Press("PAD2")
      assert.same({ true, true, true, false, false }, Looks())
      assert.equal(W().defaults, ArrowOn())
    end)

    it("each button works by mouse and key, resets its pages only, and focus returns to Defaults", function()
      for i, page in ipairs({ "general", "rings", "windows", "auctionHouse", "social" }) do
        for button, key in ipairs(MOUSE_AND_KEY) do
          for _, act in ipairs({ function() Dialog().buttons[button]:Click() end, function() Press(key) end }) do
            ChangeAll()
            W().categories[i]:Click()
            Internal.Redraw()
            W().defaults:Click()
            wow.sounds = {}
            act()
            local expected = {}
            for n = 1, 5 do expected[n] = button == 1 or (button == 2 and n == i) end
            assert.same(expected, AtDefault(), page .. " " .. key)
            assert.is_false(Dialog():IsShown())
            assert.equal("defaults", Focus())
            assert.equal(i, State().page)
            assert.same({ 851 }, Sounds())
            for n, row in ipairs(W().rows) do
              if row.data and row.data.kind == "checkbox" then
                assert.equal(expected[i], row.check.tick:IsShown(), page .. n)
              end
            end
            if page == "social" then
              assert.equal(expected[i] and "Off" or "Not in My Group", W().rows[1].select.box.text:GetText())
              assert.equal(expected[i] and "2 Seconds" or "Random", W().rows[2].select.box.text:GetText())
            end
            -- Never touched.
            assert.equal(12, SofaboundDB.minimapButton.angle)
            assert.equal("flyout", SofaboundCharDB.rings.list[1].style)
            assert.equal(111, SofaboundCharDB.rings.list[1].slices[1].id)
          end
        end
      end
    end)

    it("redraws the selects and calls each module function once", function()
      ChangeAll()
      local styles, flicks, flights = 0, 0, 0
      ns.FlightList.SettingsChanged = function() flights = flights + 1 end
      ns.Rings.StyleChanged = function() styles = styles + 1 end
      ns.RingFlick.SettingsChanged = function() flicks = flicks + 1 end
      Internal.Redraw()
      assert.equal("Flyout", W().rows[2].select.box.text:GetText())
      W().defaults:Click()
      Press("PAD1")
      assert.equal("Ring", W().rows[2].select.box.text:GetText())
      assert.equal("Flick", W().rows[3].select.box.text:GetText())
      assert.is_true(W().rows[2].select.box:IsEnabled())
      assert.same({ 1, 1, 1 }, { styles, flicks, flights })
    end)

    it("X is bound only while it's open, and acts on its own release only", function()
      ChangeAll()
      assert.equal("", XAction())
      W().defaults:Click()
      assert.equal("CLICK SofaboundSettings_KeyX:LeftButton", XAction())
      wow.ReleaseKey("PAD3") -- pressed before the dialog opened
      assert.is_true(Dialog():IsShown())
      wow.KeyDown("PAD3")
      assert.is_true(Dialog():IsShown())
      assert.same({ false, false, false, false, false }, AtDefault())
      wow.ReleaseKey("PAD3")
      assert.is_false(Dialog():IsShown())
      assert.same({ false, true, false, false, false }, AtDefault())
      assert.equal("", XAction())
      assert.is_true(Bound()) -- the window's own keys stay
    end)

    it("other keys, the Defaults button and the window's background do nothing while it's open", function()
      W().defaults:Click()
      Press("PADDUP", "PADDDOWN", "PADDLEFT", "PADDRIGHT", "PADLSHOULDER", "PADRSHOULDER")
      local level = W().defaults:GetFrameLevel()
      W().defaults:Click()
      W().frame.scripts.OnMouseUp(W().frame, "LeftButton")
      assert.is_true(Dialog():IsShown())
      assert.equal(level, W().defaults:GetFrameLevel())
      assert.same({ 850 }, Sounds())
      Press("PAD2")
      assert.is_true(W().defaults:GetFrameLevel() < 510)
    end)

    it("does nothing in lockdown while it's still shown", function()
      ChangeAll()
      W().defaults:Click()
      wow.inCombat = true
      Press("PAD1", "PAD3", "PAD2")
      for _, button in ipairs(Dialog().buttons) do button:Click() end
      wow.inCombat = false
      assert.same({ false, false, false, false, false }, AtDefault())
      assert.is_true(Dialog():IsShown())
    end)

    it("works with no page at all", function()
      Window.Close()
      for _, name in ipairs({ "Rings", "RingFlick", "RingEditor", "MinimapButton", "TabSwitch", "StickScroll",
        "AHBuyConfirm", "AHXShortcuts", "AHSearchShortcuts", "AHSellPlace", "FlightList",
        "BuffThanks", "WhatsNew" }) do ns[name] = nil end
      Window.Open()
      W().defaults:Click()
      Press("PAD3")
      assert.is_true(Dialog():IsShown())
      Press("PAD1")
      assert.is_false(Dialog():IsShown())
    end)
  end)

  describe("closing (AC7)", function()
    before_each(function()
      Init()
      OpenRings()
      Press("PADDRIGHT", "PADDUP")
      Hover(W().rows[5].button)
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
        assert.equal("list general", Focus())
        assert.is_true(Bound())
        assert.is_false(GameTooltip:IsShown())
      end)
    end

    local OPENED = {
      ["a list"] = function() Row("rings.style").select.box:Click() end,
      ["the dialog"] = function() W().defaults:Click() end,
    }
    for what, open in pairs(OPENED) do
      for name, close in pairs(CLOSES) do
        it(name .. " also closes " .. what .. " and frees every key; the next open starts clean", function()
          open()
          assert.are_not.equal("browse", State().mode)
          wow.sounds = {}
          close()
          AssertNothingLeft()
          assert.is_false(Bound())
          assert.equal("", GetBindingAction("PAD3", true))
          assert.same({ CLOSE }, Sounds())
          Window.Open()
          assert.same({ "browse", "list general" }, { State().mode, Focus() })
          assert.equal("A Select, LB/RB Category, B Close", FooterText())
          open() -- and works again
          assert.are_not.equal("browse", State().mode)
        end)
      end

      it("in lockdown " .. what .. " closes now, and its keys are freed after combat", function()
        open()
        EnterLockdown()
        AssertNothingLeft()
        Press("PAD1", "PAD2", "PAD3")
        AssertNothingLeft()
        LeaveCombat()
        assert.is_false(Bound())
        assert.equal("", GetBindingAction("PAD3", true))
        for _, call in ipairs(wow.overrideCalls) do assert.is_not_true(call.inCombat) end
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
      EnterLockdown()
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
      W().categories[3]:Click()
      W().rows[1]:Click()
      W().rows[5].button:Click()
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

  describe("with the ring editor (AC6)", function()
    local Editor

    local function InitRings()
      local slices = { { kind = "item", id = 111 } }
      local list = { { id = "1", slices = slices }, { id = "2", slices = {} }, { id = "3", slices = {} } }
      Init({ char = { rings = { list = list } }, before = function()
        wow.InstallMacros()
        wow.InstallActionBar()
        wow.MakeGamepadActionBar()
        wow.AllowBarReads()
        wow.MakeMinimap()
      end })
      Editor = ns.RingEditor
    end

    -- Each set of Sofabound's window keys that is bound: "settings", "editor" or "place".
    local function BoundSets()
      local out = {}
      for _, keys in pairs(wow.overrideBindings) do
        local _, binding = next(keys)
        if binding then
          local name = binding.button
          out[#out + 1] = name:find("^SofaboundSettings_") and "settings" or name:find("_Place_") and "place"
            or name:find("^SofaboundRing_Editor_") and "editor" or name
        end
      end
      return out
    end

    -- Only `which` ("settings", "editor" or nil) is shown and has keys, also after the polls ran.
    local function AssertOnly(which)
      for _ = 1, 2 do
        assert.same({ which == "settings", which == "editor" }, { Window.IsShown(), Editor.IsShown() })
        assert.same({ which }, BoundSets())
        wow.AdvanceTime(0.25)
      end
    end

    local function ViaEditor(ring)
      Editor.Open(ring)
      Editor.GetWidgets().settings:Click()
      AssertOnly("settings")
    end

    local function SelectedID()
      return SofaboundCharDB.rings.list[Editor.GetState().selected].id
    end

    local function AssertRed(...) -- and nothing refused in chat
      local red = {}
      for i, line in ipairs(wow.uiErrors) do red[i] = line.text end
      assert.same({ ... }, red)
      for _, line in ipairs(wow.chat) do
        for _, text in ipairs({ ns.Rings.OFF_TEXT, ns.Rings.UNAVAILABLE_TEXT, ns.Rings.COMBAT_TEXT }) do
          assert.is_nil(line:find(text, 1, true))
        end
      end
    end

    before_each(InitRings)

    it("editor to Settings by controller, and B back to the same ring", function()
      Editor.Open("2")
      Press("PADDRIGHT", "PADDUP", "PAD1")
      AssertOnly("settings")
      assert.equal("list general", Focus())
      assert.equal("A Select, LB/RB Category, B Back", FooterText())
      Press("PADDRIGHT", "PAD2") -- into the rows and out again: not the way back yet
      AssertOnly("settings")
      assert.equal("A Select, LB/RB Category, B Back", FooterText())
      Press("PAD2")
      AssertOnly("editor")
      assert.equal("2", SelectedID())
      assert.equal("tabs", Editor.GetState().area)
      Press("PAD2") -- and the editor's B closes it for good
      AssertOnly(nil)
    end)

    it("with no rings too", function()
      Init()
      Editor = ns.RingEditor
      Editor.Open()
      Press("PADDRIGHT", "PAD1")
      AssertOnly("settings")
      Press("PAD2")
      AssertOnly("editor")
    end)

    it("the ring renamed while in Settings is still the one shown; deleted, the first ring is", function()
      ViaEditor("2")
      SlashCmdList.SOFABOUND("ring 2 rename Food")
      assert.equal("Food", SofaboundCharDB.rings.list[2].id)
      Press("PAD2")
      AssertOnly("editor")
      assert.equal("Food", SelectedID())
      ViaEditor("3")
      assert.is_true((ns.Rings.Delete("3")))
      Press("PAD2")
      AssertOnly("editor")
      assert.equal("1", SelectedID())
    end)

    it("Edit Rings and /sofa rings close Settings, and closing the editor doesn't come back", function()
      local ways = {
        function() Row("ringEditor").button:Click() end,
        function() SlashCmdList.SOFABOUND("rings") end,
      }
      for _, open in ipairs(ways) do
        for _, from in ipairs({ Window.Open, ViaEditor }) do
          from()
          open()
          AssertOnly("editor")
          Press("PAD2")
          AssertOnly(nil)
        end
      end
      AssertRed()
    end)

    it("Edit Rings' refusal shows red and leaves Settings open", function()
      Window.Open()
      Editor.Refusal = function() return "No." end
      Row("ringEditor").button:Click()
      AssertOnly("settings")
      assert.equal("ringEditor", Focus())
      assert.equal(W().rows[5], ArrowOn())
      AssertRed("No.")
    end)

    it("a refused open of either leaves the other alone", function()
      ViaEditor("2")
      SofaboundDB.rings.enabled = false
      SlashCmdList.SOFABOUND("rings")
      AssertOnly("settings")
      SofaboundDB.rings.enabled = true
      Press("PAD2")
      AssertOnly("editor")
      wow.inCombat = true
      assert.is_false(Window.Open())
      assert.is_true(Editor.IsShown())
      wow.inCombat = false
    end)

    it("opened while placing, placing ends as any other close does", function()
      Editor.Open("1")
      Press("PAD4")
      assert.same({ "place" }, BoundSets())
      assert.is_true(Editor.IsShown())
      Press("PADDLEFT") -- the ring is placed, so the editor is back
      local slot = ns.RingBarActions.StorageSlot(1, 1)
      assert.equal("macro", wow.actions[slot].type)
      Press("PAD4", "PADDLEFT") -- pick it up again to move it
      local function Bar()
        local out = {}
        for id, action in pairs(wow.actions) do out[id] = action.type .. " " .. tostring(action.id) end
        return { out, wow.cursor }
      end
      Editor.Close()
      local closed = Bar()
      local ways = {
        Window.Open,
        function() SlashCmdList.SOFABOUND("settings") end,
        function() ns.MinimapButton.GetButton():Click("RightButton") end,
      }
      for _, open in ipairs(ways) do
        Editor.Open("1")
        wow.actions = {}
        Press("PAD4", "PADDLEFT", "PAD4", "PADDLEFT")
        assert.same({ "place" }, BoundSets())
        open()
        AssertOnly("settings")
        assert.same(closed, Bar())
        assert.is_false(_G.SofaboundRing_PlacePanel:IsShown())
        Press("PAD2") -- not from the Settings button, so no way back
        AssertOnly(nil)
      end
    end)

    it("rings off makes it B Close, and on again B Back, by the checkbox and by Defaults", function()
      local on = {
        function() Row("rings.enabled"):Click() end,
        function() W().defaults:Click(); Press("PAD1") end, -- All Settings
        function() W().defaults:Click(); Press("PAD3") end, -- These Settings
      }
      for _, turnOn in ipairs(on) do
        ViaEditor("2")
        Row("rings.enabled"):Click()
        W().categories[2]:Click()
        assert.equal("A Select, LB/RB Category, B Close", FooterText())
        turnOn()
        assert.is_true(SofaboundDB.rings.enabled)
        W().categories[2]:Click()
        assert.equal("A Select, LB/RB Category, B Back", FooterText())
        Press("PAD2")
        AssertOnly("editor")
        assert.equal("2", SelectedID())
      end
      ViaEditor("2")
      Row("rings.enabled"):Click()
      Press("PAD2", "PAD2")
      AssertOnly(nil)
      AssertRed()
    end)

    it("the footer changes with the value itself, with the focus still in the list", function()
      ViaEditor("2")
      for _, case in ipairs({ { false, "Close" }, { true, "Back" } }) do
        SofaboundDB.rings.enabled = case[1]
        Internal.Redraw()
        assert.equal("A Select, LB/RB Category, B " .. case[2], FooterText())
      end
    end)

    it("opened any other way, turning rings off and on never gives B Back", function()
      Window.Open()
      Row("rings.enabled"):Click()
      Row("rings.enabled"):Click()
      Press("PAD2")
      assert.equal("A Select, LB/RB Category, B Close", FooterText())
      Press("PAD2")
      AssertOnly(nil)
    end)

    it("Escape, the close X, combat, a loading screen and Alt-Z don't go back, nor does the next plain open", function()
      local closes = {
        function() wow.CloseSpecialWindows() end,
        function() W().frame.CloseButton:Click() end,
        function() EnterCombat(); LeaveCombat() end,
        function() wow.FireEvent("LOADING_SCREEN_ENABLED") end,
        function() UIParent:Hide(); wow.CloseSpecialWindows(); UIParent:Show() end,
      }
      for _, close in ipairs(closes) do
        ViaEditor("2")
        close()
        AssertOnly(nil)
        Window.Open()
        assert.equal("A Select, LB/RB Category, B Close", FooterText())
        Press("PAD2")
        AssertOnly(nil)
      end
    end)

    it("a parent that only hides keeps the way back", function()
      ViaEditor("2")
      UIParent:Hide()
      assert.same({}, BoundSets())
      UIParent:Show()
      assert.equal("A Select, LB/RB Category, B Back", FooterText())
      Press("PAD2")
      AssertOnly("editor")
    end)
  end)

  -- Its own keys lie over the modules', so each check runs after
  -- it closed. In combat the window can't be used, so those cases call SettingsData.Set.
  describe("what a change does to the running modules", function()
    local TAB = "SofaboundTabIndicators_"

    local function Change(id)
      Window.Open()
      Row(id):Click()
      Window.Close()
    end

    local function Set(id, value) assert.is_true(wow.SetSetting(ns, id, value)) end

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
      wow.RunOnUpdate(0.25) -- its poll sees that this window closed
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

    it("the flight list: off hides the panel beside an open map, on brings it back (spec 039 AC10)", function()
      Init({ before = function()
        wow.InstallRestrictedActions()
        wow.MakeSmartNavigation()
      end })
      local map = wow.MakeTaxiMap({
        { name = "Crossroads, The Barrens", type = "CURRENT" },
        { name = "Ratchet, The Barrens", type = "REACHABLE", cost = 100 },
      })
      wow.OpenTaxiMap()
      wow.SetSmartNavigationActiveFrame(map)
      wow.SetGamepadFocus(map, true)
      wow.RunOnUpdate(0.01)
      assert.is_true(ns.FlightListPanel.IsShown())
      Window.Open()
      for _, shown in ipairs({ false, true }) do
        Row("flightList.enabled"):Click()
        assert.equal(shown, SofaboundDB.flightList.enabled)
        assert.equal(shown, ns.FlightListPanel.IsShown())
      end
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
      wow.RunOnUpdate(0.25) -- its poll sees that this window closed
      assert.equal("CLICK SofaboundAHX:LeftButton", Action("PAD3"))
    end)

    it("a setting that takes keys back leaves this window's own keys bound, also when it can't join LT/RT", function()
      local ah = InitWithAuctionHouse()
      _G.GamepadMode.FrameControlsManager.HandlePopupShown = nil -- so the AH keeps the focus
      ah.BuyDialog:StartPurchase()
      ah.BuyDialog:SetState("PriceConfirmed")
      Window.Open()
      Row("ahBuyConfirm.enabled"):Click()
      Press("PAD1")
      assert.is_true(SofaboundDB.ahBuyConfirm.enabled)
      assert.equal("CLICK SofaboundSettings_KeyA:LeftButton", Action("PAD1"))
      assert.equal("CLICK SofaboundSettings_KeyB:LeftButton", Action("PAD2"))
      Press("PAD1") -- toggles the setting, never buys
      assert.is_false(SofaboundDB.ahBuyConfirm.enabled)
      assert.same({}, wow.secureClicks)
      -- Bumper Tab Switching takes LB and RB as it's turned on; no time passes, so no poll helps.
      Row("tabSwitch.enabled"):Click()
      wow.overrideCalls = {}
      Row("tabSwitch.enabled"):Click()
      local taken = false
      for _, call in ipairs(wow.overrideCalls) do taken = taken or call.button == TAB .. "AuctionHouseLeft" end
      assert.is_true(taken)
      assert.equal("CLICK SofaboundSettings_KeyLB:LeftButton", Action("PADLSHOULDER"))
      assert.equal("CLICK SofaboundSettings_KeyRB:LeftButton", Action("PADRSHOULDER"))
    end)

    it("X in the Defaults dialog resets the page and never reaches the Auction House", function()
      local ah = InitWithAuctionHouse()
      wow.SelectCommodity(ah, 2589, 30)
      wow.RunOnUpdate(0)
      assert.equal("CLICK SofaboundAHX:LeftButton", Action("PAD3"))
      Window.Open()
      Row("rings.enabled"):Click()
      W().defaults:Click()
      assert.equal("CLICK SofaboundSettings_KeyX:LeftButton", Action("PAD3"))
      for _ = 1, 4 do
        wow.RunOnUpdate(0.25)
        assert.equal("CLICK SofaboundSettings_KeyX:LeftButton", Action("PAD3"))
        assert.is_false(ns.AHXShortcuts.IsLive())
      end
      wow.KeyDown("PAD3")
      wow.AdvanceTime(2) -- long enough to buy
      wow.ReleaseKey("PAD3")
      assert.is_true(SofaboundDB.rings.enabled)
      assert.same({}, wow.secureClicks)
      wow.RunOnUpdate(0.25)
      assert.equal("", Action("PAD3")) -- still not while the window is up
      Window.Close()
      wow.RunOnUpdate(0.25)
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
        wow.RunOnUpdate(0.25) -- its poll sees that this window closed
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
        for i, call in ipairs(wow.smartNavigationScrollCalls) do
          assert.equal(ah, call.frame)
          assert.is_nil(call.refused)
          out[i] = call.box or false
        end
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
      -- The window's own switch while the master is off: greyed here, so written directly.
      Change("stickScroll.enabled")
      assert.same({ false }, Sent())
      for _, value in ipairs({ false, true }) do
        SofaboundDB.stickScroll.windows.AuctionHouse = value
        ns.StickScroll.SettingsChanged()
      end
      assert.same({}, Sent())
      Change("stickScroll.enabled")
      assert.same({ box }, Sent())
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

    describe("the selects, with a ring open (Set: opening the window would close it)", function()
      local function InUse()
        local out = {}
        for _, id in ipairs({ "A", "B", "C" }) do
          local record = ns.Rings.Get(id).record
          out[#out + 1] = id .. ":" .. ns.RingData.EffectiveStyle(record.style, ns.Rings.MainStyle())
        end
        return table.concat(out, " ")
      end

      before_each(function()
        local function Ring(id, style) return { id = id, style = style, slices = { { kind = "item", id = 111 } } } end
        Init({ char = { rings = { list = { Ring("A"), Ring("B", "ring"), Ring("C", "flyout") } } } })
        wow.SetStick(2, 0, 0)
      end)

      it("Default Ring Style closes it once and changes only the rings on Default", function()
        local ring = ns.Rings.Get("B")
        wow.RunClickCommand("SofaboundRingB")
        assert.is_true(ring:IsOpen())
        local closes, closeAll = 0, ns.Ring.CloseAll
        ns.Ring.CloseAll = function(...)
          closes = closes + 1
          return closeAll(...)
        end
        assert.equal("A:ring B:ring C:flyout", InUse())
        Set("rings.style", "flyout")
        assert.equal(1, closes)
        assert.is_false(ring:IsOpen())
        assert.equal("A:flyout B:ring C:flyout", InUse())
        Set("rings.style", "ring")
        assert.equal("A:ring B:ring C:flyout", InUse())
      end)

      it("in combat Default Ring Style is saved now and applied once after it", function()
        local ring = ns.Rings.Get("A")
        wow.RunClickCommand("SofaboundRingA")
        EnterCombat()
        for _, style in ipairs({ "flyout", "ring", "flyout" }) do
          Set("rings.style", style)
          assert.equal(style, SofaboundDB.rings.style)
          assert.equal("A:ring B:ring C:flyout", InUse())
          assert.is_true(ring:IsOpen())
        end
        LeaveCombat()
        assert.is_false(ring:IsOpen())
        assert.equal("A:flyout B:ring C:flyout", InUse())
        wow.RunClickCommand("SofaboundRingB")
        EnterCombat()
        Set("rings.style", "ring")
        Set("rings.style", "flyout") -- back to what's in use: nothing to apply
        LeaveCombat()
        assert.is_true(ns.Rings.Get("B"):IsOpen())
        assert.equal("A:flyout B:ring C:flyout", InUse())
      end)

      it("Use Slices With calls only RingFlick, and saves true or false", function()
        local flick, style, rings = 0, 0, 0
        ns.RingFlick.SettingsChanged = function() flick = flick + 1 end
        ns.Rings.StyleChanged = function() style = style + 1 end
        ns.Rings.SettingsChanged = function() rings = rings + 1 end
        Set("ringFlick", false)
        assert.is_false(SofaboundDB.ringFlick)
        Set("ringFlick", true)
        assert.is_true(SofaboundDB.ringFlick)
        assert.same({ 2, 0, 0 }, { flick, style, rings })
      end)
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
