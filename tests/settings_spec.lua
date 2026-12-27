-- Settings.lua (spec 038 T6): `/sofa settings`, the one-row page in Options > AddOns, and the saved values
-- applied at load. The first describe also opens the Settings window from the minimap and the ring editor.
local wow = require("tests.wow_stubs")

local COMBAT = "Settings can be opened after combat."
local UNAPPLIED = "Apply or cancel your Options changes first."

describe("Settings.lua (spec 038 T6)", function()
  local ns, Window

  --- Loads the addon with Blizzard's Settings API, unless opts.noSettings. opts.before(ns) runs before
  --  ADDON_LOADED, opts.db is SofaboundDB.
  local function Init(opts)
    opts = opts or {}
    ns = wow.LoadAddon({ savedVariables = { SofaboundDB = opts.db } })
    wow.InstallGamepadUI()
    wow.SetInputStyle("Gamepad")
    wow.MakeMinimap()
    if not opts.noSettings then wow.InstallSettings() end
    if opts.before then opts.before(ns) end
    wow.FireEvent("ADDON_LOADED", wow.ADDON_NAME)
    Window = ns.SettingsWindow
    wow.chat = {}
  end

  local function Slash(text) SlashCmdList.SOFABOUND(text) end
  local function OptionsRow() return wow.settingsUI.addOnCategories[1].layout.initializers[1] end

  local function AssertNoPage() assert.same({}, wow.settingsUI.addOnCategories) end

  local function AssertRed(...)
    local red = {}
    for i, line in ipairs(wow.uiErrors) do red[i] = line.text end
    assert.same({ ... }, red)
    assert.same({}, wow.chat)
  end

  after_each(function()
    assert.same({}, wow.errors)
    assert.same({}, wow.blocked)
  end)

  describe("every way in (AC4)", function()
    local WAYS = {
      ["/sofa settings"] = function() Slash("settings") end,
      ["the minimap's right-click"] = function() ns.MinimapButton.GetButton():Click("RightButton") end,
      ["the ring editor's Settings button"] = function()
        ns.RingEditor.Open()
        ns.RingEditor.GetWidgets().settings:Click()
      end,
      ["the Options page's button"] = function() OptionsRow().Click() end,
    }
    for name, open in pairs(WAYS) do
      it(name .. " opens on General with focus in the list, also after another page", function()
        Init()
        for _ = 1, 2 do
          open()
          assert.is_true(Window.IsShown())
          assert.is_false(ns.RingEditor.IsShown())
          local state = ns.SettingsWindowInternal.State()
          assert.same({ "general", "list" }, { state.pages[state.page].id, state.area })
          wow.PressKey("PADRSHOULDER")
          wow.PressKey("PADDRIGHT")
          assert.same({ "rings", "rows" }, { state.pages[state.page].id, state.area })
          Window.Close()
        end
        AssertRed()
      end)
    end

    it("the slash command is /sofabound's too, and both have the same handler", function()
      assert.same({ "/sofabound", "/sofa" }, { _G.SLASH_SOFABOUND1, _G.SLASH_SOFABOUND2 })
    end)
  end)

  describe("/sofa settings", function()
    it("leaves an open window as it is", function()
      Init()
      Slash("settings")
      wow.PressKey("PADDRIGHT")
      Slash("settings")
      assert.is_true(Window.IsShown())
      assert.equal("rows", ns.SettingsWindowInternal.State().area)
    end)

    it("is listed in /sofa help", function()
      Init()
      Slash("help")
      assert.truthy(table.concat(wow.chat, "\n"):find("/sofa settings - Open the Sofabound settings window\n", 1, true))
    end)

    it("in combat says so in chat and opens nothing (AC7)", function()
      Init()
      wow.inCombat = true
      Slash("settings")
      assert.equal(1, #wow.chat)
      assert.truthy(wow.chat[1]:find(COMBAT, 1, true))
      assert.same({}, wow.uiErrors)
      assert.is_false(Window.IsShown())
    end)

    it("works without Blizzard's Settings API, and with the minimap button off", function()
      Init({ noSettings = true, db = { minimapButton = { enabled = false } } })
      assert.is_false(ns.MinimapButton.GetButton():IsShown())
      Slash("settings")
      assert.is_true(Window.IsShown())
    end)
  end)

  describe("the Options page (AC8)", function()
    it("has one button row with no tooltip or search tags, and registers no setting", function()
      local tags
      Init({ before = function()
        local create = _G.CreateSettingsButtonInitializer
        _G.CreateSettingsButtonInitializer = function(...)
          tags = select(5, ...)
          return create(...)
        end
      end })
      wow.FireEvent("ADDON_LOADED", wow.ADDON_NAME) -- a second one adds nothing
      assert.equal(1, #wow.settingsUI.categories)
      assert.same(wow.settingsUI.categories, wow.settingsUI.addOnCategories)
      local category = wow.settingsUI.addOnCategories[1]
      assert.equal("Sofabound", category:GetName())
      assert.equal(1, #category.layout.initializers)
      local row = OptionsRow()
      assert.same({ "button", "Sofabound Settings", "Open Settings" }, { row.kind, row:GetName(), row.data.buttonText })
      assert.is_nil(row:GetTooltip())
      assert.is_false(tags)
      assert.same({}, wow.settingsUI.settings)
    end)

    local BROKEN = {
      ["Settings isn't a table"] = function() _G.Settings = "nope" end,
      ["another addon's category comes back"] = function()
        local _, layout = _G.Settings.RegisterVerticalLayoutCategory("Other")
        _G.Settings.RegisterVerticalLayoutCategory = function() return wow.settingsUI.categories[1], layout end
      end,
      ["the row comes back nil"] = function() _G.CreateSettingsButtonInitializer = function() end end,
    }
    for _, name in ipairs({ "RegisterVerticalLayoutCategory", "RegisterAddOnCategory" }) do
      BROKEN[name .. " is missing"] = function() _G.Settings[name] = nil end
      BROKEN[name .. " raises"] = function() _G.Settings[name] = function() error("boom") end end
    end
    BROKEN["CreateSettingsButtonInitializer is missing"] = function() _G.CreateSettingsButtonInitializer = nil end
    BROKEN["CreateSettingsButtonInitializer raises"] = function()
      _G.CreateSettingsButtonInitializer = function() error("boom") end
    end
    for name, breakIt in pairs(BROKEN) do
      it("when " .. name .. " there's no page and no error, and the slash command works", function()
        Init({ before = breakIt })
        AssertNoPage()
        Slash("settings")
        assert.is_true(Window.IsShown())
      end)
    end

    describe("its button", function()
      -- Nothing opened, and a shown Options window left shown.
      local function AssertRefused(text)
        AssertRed(text)
        assert.is_false(Window.IsShown())
        assert.is_true(_G.SettingsPanel:IsShown())
        assert.same({}, wow.uiPanelCalls)
        assert.equal(0, wow.settingsPanelHides)
      end

      before_each(function()
        Init()
        _G.SettingsPanel:Show()
      end)

      it("hides a shown Options window once, then opens the window", function()
        local shownAtOpen
        local open = Window.Open
        Window.Open = function(...)
          shownAtOpen = _G.SettingsPanel:IsShown()
          return open(...)
        end
        OptionsRow().Click()
        assert.is_false(shownAtOpen)
        assert.equal(1, #wow.uiPanelCalls)
        assert.equal(_G.SettingsPanel, wow.uiPanelCalls[1].frame)
        assert.equal(1, wow.settingsPanelHides)
        assert.is_true(Window.IsShown())
        AssertRed()
      end)

      it("hides nothing when Options is hidden, whatever is unapplied", function()
        _G.SettingsPanel:Hide()
        wow.settingsPanelHides = 0
        _G.SettingsPanel.unapplied = true
        OptionsRow().Click()
        assert.same({}, wow.uiPanelCalls)
        assert.equal(0, wow.settingsPanelHides)
        assert.is_true(Window.IsShown())
      end)

      it("with unapplied Options changes says so in red", function()
        _G.SettingsPanel.unapplied = true
        OptionsRow().Click()
        AssertRefused(UNAPPLIED)
      end)

      it("shows any other refusal of the window in red", function()
        Window.Refusal = function() return "No." end
        OptionsRow().Click()
        AssertRefused("No.")
      end)

      it("in combat shows the refusal in red and touches nothing else (AC7)", function()
        wow.inCombat = true
        _G.SettingsPanel.unapplied = true
        local touched = {}
        local isShown = _G.SettingsPanel.IsShown
        local function Trap(owner, name) owner[name] = function() touched[#touched + 1] = name end end
        Trap(_G.SettingsPanel, "IsShown")
        Trap(_G.SettingsPanel, "HasUnappliedSettings")
        Trap(Window, "Open")
        OptionsRow().Click()
        assert.same({}, touched)
        _G.SettingsPanel.IsShown = isShown
        AssertRefused(COMBAT)
      end)

      it("without Blizzard's error frame the refusal goes to chat", function()
        wow.inCombat = true
        _G.UIErrorsFrame = nil
        OptionsRow().Click()
        assert.equal(1, #wow.chat)
        assert.truthy(wow.chat[1]:find(COMBAT, 1, true))
      end)
    end)
  end)

  describe("at load, with and without the Settings API", function()
    for _, noSettings in ipairs({ false, true }) do
      it("the saved values apply to a window that's already loaded, noSettings = " .. tostring(noSettings), function()
        for _, on in ipairs({ true, false }) do
          local calls = 0
          Init({ noSettings = noSettings, db = { tabSwitch = { windows = { AuctionHouse = on } } },
            before = function(loaded)
              local ah = wow.MakeAuctionHouse()
              wow.loadedAddOns.Blizzard_AuctionHouseUI = true
              _G.GamepadMode.FrameControlsManager.focusedFrame = ah
              _G.GamepadMode.FrameControlsManager.isUIFocused = true
              local changed = loaded.TabSwitch.SettingsChanged
              loaded.TabSwitch.SettingsChanged = function()
                calls = calls + 1
                return changed()
              end
            end })
          assert.equal(1, calls)
          assert.equal("done", ns.TabSwitch.GetStatus("AuctionHouse"))
          assert.equal(on and "CLICK SofaboundTabIndicators_AuctionHouseLeft:LeftButton" or "",
            _G.GetBindingAction("PADLSHOULDER", true))
        end
      end)
    end
  end)

  it("no addon file names the game menu, its button pool or Blizzard's settings internals (spec 005 AC10)", function()
    for _, file in ipairs(wow.TocFiles()) do
      local handle = assert(io.open("Sofabound/" .. file, "r"))
      local text = handle:read("*a")
      handle:close()
      for _, word in ipairs({ "GameMenuFrame", "MainMenuFrameMixin", "AddButton", "C_SettingsUtil" }) do
        assert.is_nil(text:find(word, 1, true), file .. " contains " .. word)
      end
    end
  end)
end)
