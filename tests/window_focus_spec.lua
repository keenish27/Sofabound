-- WindowFocus.lua (spec 038 F1): Sofabound's windows in Blizzard's LT/RT window switching, first alone, then with
-- the ring editor and the Settings window.
local wow = require("tests.wow_stubs")

local EVENT = "Gamepad.RefreshFrameFocus"
local COMBAT = 0 -- Enum.AddOnRestrictionType.Combat

describe("window focus (spec 038 F1)", function()
  local ns, manager, bags

  -- Loads the addon in the gamepad style with the bags open and focused, and Blizzard's navigation keys on.
  local function Init(slices)
    ns = wow.LoadAddon({ savedVariables = { SofaboundCharDB = { rings = { list = {
      { id = "1", slices = slices or { { kind = "item", id = 111 }, { kind = "item", id = 222 } } },
      { id = "Food", slices = {} },
    } } } } })
    wow.InstallGamepadUI()
    wow.SetInputStyle("Gamepad")
    wow.InstallRestrictedActions()
    wow.InstallMacros()
    wow.InstallActionBar()
    wow.MakeGamepadActionBar()
    wow.AllowBarReads()
    for _, atlas in ipairs({ "gamepad-uiframemetal-largeportrait-focus", "gamepad-uiframediamondmetal-focus-small",
        "gamepad-largecursor" }) do
      wow.knownAtlases[atlas] = true
    end
    wow.items[111] = { name = "Conjured Bread", icon = 1001, count = 5 }
    wow.items[222] = { name = "Healing Potion", icon = 1002, count = 3 }
    wow.FireEvent("ADDON_LOADED", wow.ADDON_NAME)
    wow.MakeGameTooltip()
    manager = _G.GamepadMode.FrameControlsManager
    bags = _G.CreateFrame("Frame", nil, _G.UIParent)
    wow.navigationBinds = true
    wow.SetGamepadFocus(bags, true)
  end

  local function Action(key) return _G.GetBindingAction(key, true) end
  local function Calls()
    local out = {}
    for i, call in ipairs(wow.managerCalls) do out[i] = call.method:gsub("HandlePopup", "") end
    return out
  end

  local function EnterCombat()
    wow.FireEvent("PLAYER_REGEN_DISABLED")
    wow.inCombat = true
    wow.SetAddOnRestriction(COMBAT, true)
  end

  local function LeaveCombat(keepRestriction)
    wow.inCombat = false
    if not keepRestriction then wow.SetAddOnRestriction(COMBAT, false) end
    wow.FireEvent("PLAYER_REGEN_ENABLED")
  end

  -- Both ways combat can reach the addon first. Each ends in lockdown with the restriction on.
  local COMBAT_STARTS = {
    ["the restriction event"] = function()
      wow.ChangeCombatRestriction(true)
      wow.AdvanceTime(1) -- every poll runs before the next event
      wow.inCombat = true -- the worst order: nothing can be freed at PLAYER_REGEN_DISABLED any more
      wow.FireEvent("PLAYER_REGEN_DISABLED")
    end,
    ["PLAYER_REGEN_DISABLED"] = EnterCombat,
  }

  before_each(function() Init() end)

  after_each(function()
    assert.same({}, wow.blocked)
    assert.same({}, wow.errors)
  end)

  describe("a window", function()
    local Focus, window, changes

    before_each(function()
      Focus = ns.WindowFocus
      window, changes = _G.CreateFrame("Frame", nil, _G.UIParent), {}
      Focus.Register(window, function(focused) changes[#changes + 1] = focused end)
    end)

    it("is marked ignored once, takes the focus on joining and gives it back on leaving", function()
      local mark, marks = _G.SmartNavigation_MarkFrameIgnored, {}
      _G.SmartNavigation_MarkFrameIgnored = function(frame, ...)
        marks[#marks + 1] = #wow.managerCalls
        return mark(frame, ...)
      end
      for _ = 1, 2 do
        Focus.Join(window)
        assert.equal(window, manager.focusedFrame)
        assert.is_true(Focus.HasFocus(window))
        Focus.Leave(window)
        assert.equal(bags, manager.focusedFrame)
      end
      assert.same({ 0 }, marks) -- before the first join
      assert.same({ "Shown", "Hide", "Shown", "Hide" }, Calls())
      assert.same({}, changes)
      assert.is_nil(rawget(window, "useCustomNavigation"))
      assert.is_nil(rawget(window, "skipGamepadAutoFocus"))
    end)

    it("hears only its own focus changes, the View button's too", function()
      Focus.Join(window)
      _G.EventRegistry:TriggerEvent(EVENT)
      wow.SetGamepadFocus(bags, true)
      assert.is_false(Focus.HasFocus(window))
      _G.EventRegistry:TriggerEvent(EVENT)
      wow.SetGamepadFocus(window, true)
      wow.SetGamepadFocus(window, false)
      assert.is_false(Focus.HasFocus(window))
      wow.SetGamepadFocus(window, true)
      assert.same({ false, true, false, true }, changes)
      Focus.Leave(window)
      wow.SetGamepadFocus(bags, true)
      assert.equal(4, #changes)
    end)

    for name, prepare in pairs({
      ["Gamepad UI off"] = function() wow.SetInputStyle("Mkb") end,
      ["no GamepadMode"] = function() _G.GamepadMode = nil end,
      ["a missing call"] = function() manager.HandlePopupHide = nil end,
      ["no EventRegistry"] = function() _G.EventRegistry.RegisterCallback = nil end,
      ["a missing ignore mark"] = function() _G.SmartNavigation_MarkFrameIgnored = nil end,
      ["an unreadable restriction"] = function() wow.restrictionRaises = true end,
    }) do
      it("counts as focused and calls nothing with " .. name, function()
        prepare()
        Focus.Join(window)
        assert.is_true(Focus.HasFocus(window))
        Focus.Leave(window)
        assert.same({}, wow.managerCalls)
        assert.same({}, changes)
      end)
    end

    it("counts as focused when joining gives it no focus or raises, until it really gets it", function()
      for _, call in ipairs({ function() end, function() error("x") end }) do
        manager.HandlePopupShown = call
        Focus.Join(window)
        wow.SetGamepadFocus(bags, true)
        assert.is_true(Focus.HasFocus(window))
        assert.same({}, changes)
        wow.SetGamepadFocus(window, true)
        wow.SetGamepadFocus(bags, true)
        assert.is_false(Focus.HasFocus(window))
        assert.same({ true, false }, changes) -- true: Blizzard's keys came with the focus, so bind again
        Focus.Leave(window)
        changes = {}
      end
    end)

    it("in lockdown leaves only after combat", function()
      Focus.Join(window)
      EnterCombat()
      Focus.Leave(window)
      assert.same({ "Shown" }, Calls())
      LeaveCombat()
      assert.same({ "Shown", "Hide" }, Calls())
      assert.equal(bags, manager.focusedFrame)
      LeaveCombat()
      assert.equal(2, #wow.managerCalls)
    end)

    it("waits for the restriction too, without lockdown and when it outlasts it", function()
      Focus.Join(window)
      wow.SetAddOnRestriction(COMBAT, true)
      Focus.Leave(window)
      wow.AdvanceTime(1)
      LeaveCombat(true)
      wow.AdvanceTime(1)
      assert.same({ "Shown" }, Calls())
      wow.SetAddOnRestriction(COMBAT, false)
      wow.AdvanceTime(0.3)
      assert.same({ "Shown", "Hide" }, Calls())
    end)

    it("shown again with its leave still waiting, leaves first and then joins", function()
      Focus.Join(window)
      wow.SetAddOnRestriction(COMBAT, true)
      Focus.Leave(window)
      wow.SetAddOnRestriction(COMBAT, false)
      Focus.Join(window) -- before the retry
      assert.same({ "Shown", "Hide", "Shown" }, Calls())
      assert.equal(window, manager.focusedFrame)
      wow.AdvanceTime(1)
      assert.equal(3, #wow.managerCalls)

      wow.SetAddOnRestriction(COMBAT, true)
      Focus.Leave(window)
      Focus.Join(window) -- still refused: it counts as focused
      assert.is_true(Focus.HasFocus(window))
      assert.same({}, changes)
      wow.SetAddOnRestriction(COMBAT, false)
      wow.AdvanceTime(1)
      assert.same({ "Shown", "Hide", "Shown", "Hide", "Shown" }, Calls())
      assert.equal(window, manager.focusedFrame)
      assert.same({ true }, changes) -- so it binds its keys over Blizzard's
    end)

    it("leaving the gamepad style gives an unfocused window its keys back", function()
      Focus.Join(window)
      wow.SetGamepadFocus(bags, true)
      wow.SetInputStyle("Mkb")
      wow.ClearGamepadFocusState()
      wow.FireEvent("INPUT_DEVICE_INTERFACE_TRANSITION", 0, 1)
      assert.is_true(Focus.HasFocus(window))
      assert.same({ false, true }, changes)
      wow.SetInputStyle("Gamepad")
      assert.is_true(Focus.HasFocus(window))
    end)
  end)

  -- Each window: its module, its frame, the action of a key and every key it binds.
  local function Editor()
    return { module = ns.RingEditor, prefix = "SofaboundRing_Editor_", owner = ns.RingEditor.GetOwner,
      frame = ns.RingEditor.GetFrame, parts = ns.RingEditor.GetWidgets }
  end
  local function Settings()
    local Internal = ns.SettingsWindowInternal
    return { module = ns.SettingsWindow, prefix = "SofaboundSettings_Key", parts = Internal.Widgets,
      frame = function() return Internal.Widgets().frame end,
      owner = function() return Internal.Widgets().frame.keyOwner end }
  end

  for name, Get in pairs({ ["the ring editor"] = Editor, Settings = Settings }) do
    describe(name, function()
      local window

      local function AssertHeld(held)
        local a = "CLICK " .. window.prefix .. "A:LeftButton"
        assert.equal(held and a or "CLICK BlizzardNavigation:LeftButton", Action("PAD1"))
        assert.equal(held, wow.overrideBindings[window.owner()] ~= nil)
        assert.equal(held, window.module.HoldsKeys())
        assert.is_true(window.module.IsShown())
        local parts = window.parts()
        assert.equal(held, parts.arrow:IsVisible())
        assert.equal(held, parts.footer:IsVisible())
        assert.equal(held, window.frame().glow:IsShown())
        assert.is_false(window.frame().FrameGlow:IsShown()) -- the template's own
      end

      before_each(function()
        window = Get()
        assert.is_true(window.module.Open())
      end)

      it("has its keys and looks at once, and only while focused; the poll doesn't take them back", function()
        AssertHeld(true)
        for _ = 1, 2 do
          wow.SetGamepadFocus(bags, true)
          AssertHeld(false)
          wow.AdvanceTime(1)
          AssertHeld(false)
          wow.SetGamepadFocus(window.frame(), true)
          AssertHeld(true)
        end
        wow.SetGamepadFocus(window.frame(), false) -- the View button, or a click on the world
        assert.equal("", Action("PAD1"))
        assert.is_false(window.module.HoldsKeys())
        wow.SetGamepadFocus(window.frame(), true)
        AssertHeld(true)
      end)

      it("without focus, a redraw takes no key and shows no look", function()
        wow.SetGamepadFocus(bags, true)
        wow.FireEvent("GAME_PAD_ACTIVE_CHANGED", true)
        AssertHeld(false)
      end)

      it("forgets a press when the focus changes", function()
        wow.KeyDown("PAD2")
        wow.SetGamepadFocus(bags, true)
        wow.SetGamepadFocus(window.frame(), true)
        wow.ReleaseKey("PAD2")
        assert.is_true(window.module.IsShown())
      end)

      it("closing gives the focus back and leaves no key bound, also with no other window", function()
        window.module.Close()
        assert.equal(bags, manager.focusedFrame)
        assert.equal("CLICK BlizzardNavigation:LeftButton", Action("PAD1"))
        assert.is_nil(wow.overrideBindings[window.owner()])
        assert.is_false(window.module.HoldsKeys())
        bags:Hide()
        wow.SetGamepadFocus(nil, false)
        manager.shownFrames = {}
        window.module.Open()
        AssertHeld(true)
        window.module.Close()
        assert.equal("", Action("PAD1"))
        assert.is_false(manager.isUIFocused)
      end)

      for event, Start in pairs(COMBAT_STARTS) do
        it("combat closes it at " .. event .. ", before Blizzard refuses anything", function()
          Start()
          assert.is_false(window.module.IsShown())
          assert.same({ "Shown", "Hide" }, Calls())
          assert.is_nil(wow.overrideBindings[window.owner()])
          assert.same({}, wow.blocked)
          LeaveCombat()
          assert.is_true(window.module.Open())
        end)
      end

      it("only the Combat restriction turning on closes it", function()
        wow.FireEvent("ADDON_RESTRICTION_STATE_CHANGED", COMBAT, 0)
        wow.FireEvent("ADDON_RESTRICTION_STATE_CHANGED", 1, 1)
        wow.FireEvent("ADDON_RESTRICTION_STATE_CHANGED")
        _G.Enum.AddOnRestrictionState = nil
        wow.FireEvent("ADDON_RESTRICTION_STATE_CHANGED", COMBAT, 1)
        _G.Enum = nil
        wow.FireEvent("ADDON_RESTRICTION_STATE_CHANGED", COMBAT, 1)
        assert.is_true(window.module.IsShown())
      end)

      it("doesn't open while the restriction outlasts combat, but does when it can't be read", function()
        window.module.Close()
        EnterCombat()
        local inCombat = window.module.Refusal()
        LeaveCombat(true)
        assert.is_string(inCombat)
        assert.equal(inCombat, window.module.Refusal())
        assert.is_false(window.module.Open())
        assert.is_false(window.module.IsShown())
        wow.restrictionRaises = true
        assert.is_true(window.module.Open())
      end)

      it("has the LT/RT hints in its own strata", function()
        for _, hint in ipairs({ "LeftJumpHint", "RightJumpHint", "FocusJumpHint" }) do
          assert.same({ "DIALOG", 515 }, { window.frame()[hint].strata, window.frame()[hint]:GetFrameLevel() })
        end
      end)

      it("closed with the restriction on already, it leaves after combat", function()
        wow.SetAddOnRestriction(COMBAT, true) -- with no event
        EnterCombat()
        assert.same({ { kind = "RemovePanelInfo", inCombat = true } }, wow.blocked) -- Blizzard's own hook
        wow.blocked = {}
        assert.is_false(window.module.IsShown())
        assert.same({ "Shown" }, Calls())
        LeaveCombat()
        assert.same({ "Shown", "Hide" }, Calls())
        assert.equal(bags, manager.focusedFrame)
        assert.is_nil(wow.overrideBindings[window.owner()])
      end)

      it("Alt-Z leaves, and joins again if the window comes back", function()
        _G.UIParent:Hide()
        assert.is_true(window.frame():IsShown())
        assert.same({ "Shown", "Hide" }, Calls())
        assert.is_nil(wow.overrideBindings[window.owner()])
        _G.UIParent:Show()
        assert.equal(window.frame(), manager.focusedFrame)
        assert.equal("CLICK " .. window.prefix .. "A:LeftButton", Action("PAD1"))
      end)

      it("with Gamepad UI off makes no call and has its keys", function()
        window.module.Close()
        wow.managerCalls = {}
        wow.SetInputStyle("Mkb")
        window.module.Open()
        wow.SetGamepadFocus(bags, true)
        assert.equal("CLICK " .. window.prefix .. "A:LeftButton", Action("PAD1"))
        assert.is_true(window.module.HoldsKeys())
        assert.same({}, wow.managerCalls)
      end)
    end)
  end

  describe("what was open stays across a focus change", function()
    local function Away() wow.SetGamepadFocus(bags, true) end
    local function Press(...)
      for _, key in ipairs({ ... }) do wow.PressKey(key) end
    end

    describe("in the editor:", function()
      local Ring

      before_each(function()
        Ring = ns.RingEditor
        Ring.Open("1")
      end)
      local function Back() wow.SetGamepadFocus(Ring.GetFrame(), true) end

      it("a held slice", function()
        Press("PADDRIGHT", "PAD1")
        Away()
        assert.equal("move", Ring.GetState().mode)
        assert.is_true(Ring.GetWidgets().slots[1].down:IsShown())
        assert.is_false(Ring.GetWidgets().slots[1].focus:IsShown())
        Back()
        assert.is_true(Ring.GetWidgets().slots[1].focus:IsShown())
        Press("PADDRIGHT", "PAD1")
        assert.equal(222, ns.Rings.Get("1").record.slices[1].id)
      end)

      it("a dialog, without its glow and button icons", function()
        Ring.GetWidgets().buttons[1]:Click() -- Delete
        local dialog, confirm = Ring.GetWidgets().dialog, Ring.GetWidgets().confirm
        local function Looks() return { dialog:IsShown(), dialog.glow:IsShown(), confirm.ok.keyIcon:IsShown() } end
        assert.same({ true, true, true }, Looks())
        Away()
        assert.same({ true, false, false }, Looks())
        confirm.cancel:Click() -- the mouse still works
        assert.is_false(dialog:IsShown())
        Back()
        assert.equal("browse", Ring.GetState().mode)
      end)

      it("Change Name, whose box gives the keyboard up and takes it back with its text", function()
        Ring.GetWidgets().buttons[3]:Click()
        assert.is_true(Ring.IsRenaming())
        local box = Ring.GetWidgets().rename.editBox
        box:SetText("Bre")
        assert.is_true(box:HasFocus())
        Away()
        assert.same({ false, true, "Bre" }, { box:HasFocus(), Ring.GetWidgets().dialog:IsShown(), box:GetText() })
        Back()
        assert.same({ true, true, "Bre" }, { box:HasFocus(), Ring.IsRenaming(), box:GetText() })
        wow.PressKey("PAD2")
        assert.is_false(box:HasFocus())
        Away()
        Back()
        assert.is_false(box:HasFocus())
      end)

      it("the Add picker, which lets the right stick go and hides its LB and RB icons", function()
        Press("PADDRIGHT", "PADDDOWN", "PAD1")
        local frame, picker = Ring.GetFrame(), Ring.GetWidgets().picker
        local function Looks()
          return { picker:IsVisible(), frame:GetScript("OnGamePadStick") ~= nil, picker.leftIcon:IsShown() }
        end
        assert.equal("picker", Ring.GetState().mode)
        assert.same({ true, true, true }, Looks())
        Away()
        assert.same({ true, false, false }, Looks())
        Back()
        assert.same({ true, true, true }, Looks())
      end)

      it("the Style list, without its arrow", function()
        local control = Ring.GetWidgets().style.control
        control.box:Click()
        assert.is_true(control.list.pointer:IsShown())
        Away()
        assert.same({ true, false }, { control:IsOpen(), control.list.pointer:IsShown() })
        Back()
        assert.same({ true, true }, { control:IsOpen(), control.list.pointer:IsShown() })
        assert.equal("styleList", Ring.GetState().mode)
      end)
    end)

    describe("in Settings:", function()
      local Internal, Parts

      before_each(function()
        Internal = ns.SettingsWindowInternal
        Parts = Internal.Widgets
        ns.SettingsWindow.Open()
      end)
      local function Back() wow.SetGamepadFocus(Parts().frame, true) end

      it("a select's list, and focus's tooltip goes and comes back", function()
        Press("PADDRIGHT")
        assert.is_true(_G.GameTooltip:IsShown())
        Away()
        assert.is_false(_G.GameTooltip:IsShown())
        assert.is_false(Parts().rows[1].band:IsShown())
        Parts().rows[1].scripts.OnEnter(Parts().rows[1]) -- the mouse's still shows
        assert.is_true(_G.GameTooltip:IsShown())
        assert.is_true(Parts().rows[1].band:IsShown())
        Parts().rows[1].scripts.OnLeave(Parts().rows[1])
        Back()
        assert.is_true(_G.GameTooltip:IsShown())
        for _, row in ipairs(Parts().rows) do
          if row.select then
            row.select.box:Click()
            assert.is_true(row.select.list.pointer:IsShown())
            Away()
            assert.same({ true, false }, { row.select:IsOpen(), row.select.list.pointer:IsShown() })
            Back()
            assert.same({ true, true }, { row.select:IsOpen(), row.select.list.pointer:IsShown() })
            assert.equal("choices", Internal.State().mode)
            return
          end
        end
        error("no select")
      end)

      it("the Defaults dialog, which frees X and takes it back", function()
        Parts().defaults:Click()
        local dialog = Internal.DefaultsDialog()
        local X = "CLICK SofaboundSettings_KeyX:LeftButton"
        assert.equal(X, Action("PAD3"))
        Away()
        wow.AdvanceTime(1)
        assert.equal("", Action("PAD3"))
        assert.same({ true, false, false },
          { dialog:IsShown(), dialog.glow:IsShown(), dialog.buttons[1].keyIcon:IsShown() })
        Back()
        assert.equal(X, Action("PAD3"))
        assert.same({ true, true, true },
          { dialog:IsShown(), dialog.glow:IsShown(), dialog.buttons[1].keyIcon:IsShown() })
      end)

      it("a mouse click changes a setting and opens Defaults without taking a key", function()
        Away()
        local before = ns.db.rings.enabled
        Parts().rows[1]:Click()
        assert.equal(not before, ns.db.rings.enabled)
        Parts().defaults:Click()
        assert.is_true(Internal.DefaultsDialog():IsShown())
        assert.equal("", Action("PAD3"))
        assert.equal("CLICK BlizzardNavigation:LeftButton", Action("PAD1"))
      end)
    end)
  end)

  describe("between the windows", function()
    it("the editor and Settings swap places, and the focus goes back to the bags at the end", function()
      ns.RingEditor.Open("1")
      local editorOwner = ns.RingEditor.GetOwner()
      ns.SettingsWindow.Open(true)
      assert.is_nil(wow.overrideBindings[editorOwner])
      assert.equal(ns.SettingsWindowInternal.Widgets().frame, manager.focusedFrame)
      wow.PressKey("PAD2") -- back to the editor
      assert.is_nil(wow.overrideBindings[ns.SettingsWindowInternal.Widgets().frame.keyOwner])
      assert.equal(ns.RingEditor.GetFrame(), manager.focusedFrame)
      assert.equal("CLICK SofaboundRing_Editor_A:LeftButton", Action("PAD1"))
      ns.RingEditor.Close()
      assert.same({ "Shown", "Hide", "Shown", "Hide", "Shown", "Hide" }, Calls())
      assert.equal(bags, manager.focusedFrame)
    end)

    it("placing leaves, holds its 8 keys whatever has the focus, and the editor joins again", function()
      ns.RingEditor.Open("1")
      wow.PressKey("PAD4")
      assert.is_false(ns.RingEditor.GetFrame():IsShown())
      assert.same({ "Shown", "Hide" }, Calls())
      wow.SetGamepadFocus(bags, true)
      wow.AdvanceTime(1)
      assert.equal("CLICK SofaboundRing_Place_8:LeftButton", Action("PAD1"))
      assert.is_true(ns.RingEditor.HoldsKeys())
      wow.PressKey("PAD2")
      assert.equal(ns.RingEditor.GetFrame(), manager.focusedFrame)
      assert.equal("CLICK SofaboundRing_Editor_A:LeftButton", Action("PAD1"))
      assert.same({ "Shown", "Hide", "Shown" }, Calls())
    end)

    it("a ring stays open while the editor is open without focus, and closes once it has it", function()
      wow.SetStick(2, 0, 0)
      ns.RingEditor.Open("1")
      wow.SetGamepadFocus(ns.RingEditor.GetFrame(), false)
      wow.RunClickCommand("SofaboundRing1")
      wow.AdvanceTime(0.5)
      assert.is_true(ns.Rings.Get("1"):IsOpen())
      wow.SetGamepadFocus(ns.RingEditor.GetFrame(), true)
      wow.AdvanceTime(0.25)
      assert.is_false(ns.Rings.Get("1"):IsOpen())
    end)

    for event, Start in pairs(COMBAT_STARTS) do
      it("combat at " .. event .. " ends placing with its keys freed and the editor hidden", function()
        ns.RingEditor.Open("1")
        wow.PressKey("PAD4")
        assert.is_true(ns.RingEditorInternal.IsPlacing())
        Start()
        assert.is_false(ns.RingEditor.IsShown())
        assert.is_nil(Action("PAD1"):find("Sofabound", 1, true))
        LeaveCombat()
        assert.is_false(ns.RingEditor.IsShown())
      end)
    end

    local function AuctionHouse()
      wow.MakeSmartNavigation()
      local ah = wow.MakeAuctionHouse()
      wow.MakeSearchBar(ah)
      wow.MakeCommoditiesBuyFrame(ah)
      wow.MakeSellFrames(ah)
      wow.loadedAddOns.Blizzard_AuctionHouseUI = true
      wow.FireEvent("ADDON_LOADED", "Blizzard_AuctionHouseUI")
      wow.SetGamepadFocus(ah, true)
      wow.SelectCommodity(ah, 2589, 30)
      wow.AdvanceTime(0.3)
      return ah
    end

    -- The actions of the keys Sofabound's buttons hold.
    local function OurKeys()
      local found = {}
      for _, key in ipairs({ "PAD1", "PAD2", "PAD3", "PAD4", "PADLSHOULDER", "PADRSHOULDER", "PADBACK",
          "PADFORWARD" }) do
        if Action(key):find("Sofabound", 1, true) then found[#found + 1] = key end
      end
      return found
    end

    for event, Start in pairs(COMBAT_STARTS) do
      for name, Get in pairs({ ["the ring editor"] = Editor, Settings = Settings }) do
        it("combat at " .. event .. " with " .. name .. " over the Auction House leaves no key bound", function()
          local ah = AuctionHouse()
          for _, held in ipairs({ { "PAD3", "PADLSHOULDER", "PADRSHOULDER", "PADBACK", "PADFORWARD" },
              { "PAD1", "PAD2" } }) do -- the second time with the Buy dialog up
            assert.same(held, OurKeys())
            Get().module.Open()
            assert.is_true(Get().module.HoldsKeys())
            Start()
            assert.equal(ah, manager.focusedFrame)
            assert.same({}, OurKeys())
            wow.AdvanceTime(1)
            assert.same({}, OurKeys())
            LeaveCombat()
            wow.AdvanceTime(0.3)
            assert.same(held, OurKeys())
            ah.BuyDialog:Show()
            wow.AdvanceTime(0.3)
          end
        end)
      end
    end

    it("the Auction House keys come back when the restriction ends without a fight", function()
      AuctionHouse()
      local keys = OurKeys()
      wow.ChangeCombatRestriction(true)
      assert.same({}, OurKeys())
      wow.ChangeCombatRestriction(false)
      wow.AdvanceTime(0.3)
      assert.same(keys, OurKeys())
    end)

    it("the Auction House shortcuts work beside an unfocused window, and stop when it has the focus", function()
      local ah = AuctionHouse()
      ns.RingEditor.Open("1")
      wow.AdvanceTime(0.3)
      assert.is_false(ns.AHXShortcuts.IsLive())
      wow.SetGamepadFocus(ah, true)
      wow.AdvanceTime(0.3)
      assert.is_true(ns.AHXShortcuts.IsLive())
      assert.equal("CLICK SofaboundAHX:LeftButton", Action("PAD3"))
      wow.SetGamepadFocus(ns.RingEditor.GetFrame(), true)
      wow.AdvanceTime(0.3)
      assert.is_false(ns.AHXShortcuts.IsLive())
      assert.equal("CLICK SofaboundRing_Editor_X:LeftButton", Action("PAD3"))
    end)
  end)
end)
