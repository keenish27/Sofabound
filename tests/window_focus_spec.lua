-- WindowFocus.lua (spec 038 F1, F2): Sofabound's windows in Blizzard's LT/RT window switching, first alone, then with
-- the ring editor and the Settings window, then placing a ring with other windows open.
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

  -- Gives the frames Blizzard's hint methods. Returns the hints shown now: frame -> name.
  local function WatchHints(frames)
    local shown = {}
    for _, frame in ipairs(frames) do
      for _, name in ipairs({ "Left", "Right", "Focus" }) do
        frame["Show" .. name .. "JumpHint"] = function() shown[frame] = name end
        frame["Hide" .. name .. "JumpHint"] = function() if shown[frame] == name then shown[frame] = nil end end
      end
    end
    return shown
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

  it("ManagerFocuses and Locked read Blizzard's focus and what refuses its calls, for any window (spec 039)", function()
    local Focus = ns.WindowFocus
    local other = _G.CreateFrame("Frame", nil, _G.UIParent)
    assert.same({ true, false }, { Focus.ManagerFocuses(bags), Focus.ManagerFocuses(other) })
    wow.SetGamepadFocus(bags, false)
    assert.is_false(Focus.ManagerFocuses(bags))
    assert.is_false(Focus.Locked())
    wow.SetAddOnRestriction(COMBAT, true)
    assert.is_true(Focus.Locked())
    wow.SetAddOnRestriction(COMBAT, false)
    wow.inCombat = true
    assert.is_true(Focus.Locked())
    wow.inCombat = false
    wow.restrictionRaises = true
    assert.is_true(Focus.Locked())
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

    describe("parking the other windows (F2)", function()
      local ah, popup

      local function Frame() return _G.CreateFrame("Frame", nil, _G.UIParent) end
      local function Listed() return { unpack(manager.shownFrames) } end
      -- The calls since the last look: { method, frame, takeFocus }.
      local function NewCalls()
        local out = {}
        for i, call in ipairs(wow.managerCalls) do out[i] = { call.method, call.frame, call.takeFocus } end
        wow.managerCalls = {}
        return out
      end

      -- The window hides, then the others are parked, as when placing starts.
      local function Park()
        Focus.Leave(window)
        wow.managerCalls = {}
        Focus.Park()
      end

      before_each(function()
        ah, popup = Frame(), Frame()
        wow.SecureManagerCall("FrameShown", ah, false, false) -- the bags keep the focus
        Focus.Join(window)
        wow.managerCalls = {}
      end)

      it("takes every window off, and puts them back once, the one that had the focus first", function()
        Park()
        assert.same({}, Listed())
        assert.same({ { "FrameHidden", bags }, { "FrameHidden", ah } }, NewCalls())
        assert.is_false(Focus.IsUIFocused())
        wow.managerCalls = {}
        Focus.Unpark()
        Focus.Unpark()
        assert.same({ { "FrameShown", bags, true }, { "FrameShown", ah, false } }, NewCalls())
        assert.equal(bags, manager.focusedFrame)
        assert.is_true(Focus.IsUIFocused())
        assert.same({}, changes)
      end)

      it("puts the return window first also when it's last in the list, and falls back when it's closed", function()
        for _, closed in ipairs({ false, true }) do
          Focus.Leave(window)
          wow.SetGamepadFocus(ah, true)
          Focus.Join(window)
          Park()
          if closed then ah:Hide() end
          wow.managerCalls = {}
          Focus.Unpark()
          assert.same(closed and { { "FrameShown", bags, true } }
            or { { "FrameShown", ah, true }, { "FrameShown", bags, false } }, NewCalls())
          assert.equal(closed and bags or ah, manager.focusedFrame)
        end
      end)

      it("always parks the focused window next, so none keeps an LT, RT or View icon", function()
        local third = Frame()
        wow.SecureManagerCall("FrameShown", third, false, false)
        for _, open in ipairs({ { bags }, { bags, ah }, { bags, ah, third } }) do
          for _, start in ipairs(open) do
            Focus.Leave(window)
            manager.shownFrames = { unpack(open) }
            wow.SetGamepadFocus(start, true)
            local hints = WatchHints(open)
            Focus.Join(window)
            assert.is_truthy(next(hints)) -- beside the window
            Park()
            assert.same({}, Listed())
            assert.same({}, hints)
            assert.equal(start, NewCalls()[1][2])
            Focus.Unpark()
            assert.equal(start, manager.focusedFrame)
            Focus.Join(window)
          end
        end
      end)

      it("goes on with the rest when no window has the focus", function()
        Focus.Leave(window)
        wow.SetGamepadFocus(bags, false)
        Focus.Park()
        assert.same({}, Listed())
        assert.is_false(Focus.IsUIFocused())
      end)

      it("never parks a pop-up or takes its focus, which could close it, wherever it is in the list", function()
        popup.hideOnEscape = true
        for place = 1, 3 do
          for _, focusFirst in ipairs({ false, true }) do
            Focus.Leave(window)
            manager.shownFrames = { bags, ah }
            wow.SetGamepadFocus(bags, true)
            popup.skipGamepadAutoFocus = not focusFirst or nil
            wow.OpenStaticPopup(popup)
            table.insert(manager.shownFrames, place, table.remove(manager.shownFrames))
            local unfocused, Unfocus = 0, popup.UnfocusGamepad
            popup.UnfocusGamepad = function()
              unfocused = unfocused + 1
              Unfocus()
            end
            assert.equal(focusFirst and popup or bags, manager.focusedFrame)
            wow.managerCalls = {}
            Focus.Park()
            assert.same({ popup }, Listed())
            assert.same({ popup, true }, { manager.focusedFrame, popup:IsShown() })
            assert.equal(0, unfocused)
            assert.is_true(Focus.IsUIFocused())
            wow.managerCalls = {}
            Focus.Unpark() -- the pop-up keeps the focus
            assert.same({ { "FrameShown", bags, false }, { "FrameShown", ah, false } }, NewCalls())
            assert.same({ popup, true, 0 }, { manager.focusedFrame, popup:IsShown(), unfocused })
            wow.CloseStaticPopup(popup)
          end
        end
      end)

      it("leaves a forbidden or raising frame alone, and drops one that turns so while parked", function()
        ah.forbidden = true
        bags.IsShown = function() error("x") end
        Focus.Park()
        assert.same({}, NewCalls())
        ah.forbidden, bags.IsShown = nil, nil
        Focus.Unpark()
        Park()
        ah.forbidden = true
        wow.managerCalls = {}
        Focus.Unpark()
        assert.same({ { "FrameShown", bags, true } }, NewCalls())
      end)

      it("puts a child back only while each parent below UIParent is shown and can be read", function()
        local child = _G.CreateFrame("Frame", nil, _G.CreateFrame("Frame", nil, ah))
        for name, Close in pairs({
          open = function() end,
          closed = function() ah:Hide() end,
          forbidden = function() ah.forbidden = true end,
          raising = function() ah.IsShown = function() error("x") end end,
          ["raising GetParent"] = function() child.GetParent = function() error("x") end end,
        }) do
          manager.shownFrames = { bags, child, window }
          Park()
          Close()
          assert.is_true(child:IsShown())
          wow.managerCalls = {}
          Focus.Unpark()
          assert.same(name == "open" and { { "FrameShown", bags, true }, { "FrameShown", child, false } }
            or { { "FrameShown", bags, true } }, NewCalls(), name)
          ah:Show()
          ah.forbidden, ah.IsShown, child.GetParent = nil, nil, nil
          Focus.Join(window)
        end
      end)

      it("never puts an edit box back, as Blizzard lists one only while it's typed in", function()
        local box = _G.CreateFrame("EditBox", nil, bags)
        wow.SecureManagerCall("FrameShown", box, false, true)
        Focus.Leave(window)
        Focus.Park()
        assert.same({}, Listed())
        Focus.Unpark()
        assert.same({ bags, ah }, Listed())
        assert.equal(bags, manager.focusedFrame)
      end)

      it("puts them back also while Alt-Z hides the UI", function()
        Park()
        _G.UIParent:Hide()
        assert.is_false(bags:IsVisible())
        Focus.Unpark()
        assert.same({ bags, ah }, Listed())
      end)

      it("forgets one that Blizzard lists again, also during a call or in combat", function()
        -- Listed and taken off again by Blizzard, but still shown, as a window that's in the list only for a mode.
        local function Reopen()
          wow.SecureManagerCall("FrameShown", bags)
          wow.SecureManagerCall("FrameHidden", bags)
        end
        for name, Run in pairs({
          ["while parked"] = function()
            Park()
            Reopen()
          end,
          ["during Park"] = function()
            local owner = {}
            _G.EventRegistry:RegisterCallback(EVENT, function()
              if manager.focusedFrame ~= ah then return end -- the bags are off, the Auction House isn't yet
              _G.EventRegistry:UnregisterCallback(EVENT, owner)
              Reopen()
            end, owner)
            Park()
          end,
          ["waiting for combat to end"] = function()
            Park()
            EnterCombat()
            Focus.Unpark()
            wow.navigationBinds = false -- the stub would refuse Blizzard's own keys in combat
            Reopen()
            wow.navigationBinds = true
            LeaveCombat()
          end,
        }) do
          Run()
          Focus.Unpark()
          assert.same({ ah }, Listed(), name)
          wow.SecureManagerCall("FrameHidden", ah)
          wow.SecureManagerCall("FrameShown", bags)
          wow.SecureManagerCall("FrameShown", ah, false, false)
          Focus.Join(window)
        end
      end)

      it("HasPopup: only a listed pop-up that's shown, or can't be read, and isn't a Sofabound window", function()
        assert.is_true(manager.isPopupFrame[window])
        assert.is_false(Focus.HasPopup())
        for _, skipFocus in ipairs({ false, true }) do
          popup.skipGamepadAutoFocus = skipFocus or nil
          wow.OpenStaticPopup(popup)
          assert.is_true(Focus.HasPopup())
          popup:Hide() -- its entry is left behind
          assert.is_false(Focus.HasPopup())
          popup.forbidden = true
          assert.is_true(Focus.HasPopup())
          popup.forbidden = nil
          wow.CloseStaticPopup(popup)
          assert.is_false(Focus.HasPopup())
        end
        wow.OpenStaticPopup(popup)
        manager.isPopupFrame = nil
        assert.is_false(Focus.HasPopup())
        _G.GamepadMode = nil
        assert.is_false(Focus.HasPopup())
      end)

      for name, Break in pairs({
        ["no FrameShown"] = function() manager.FrameShown = nil end,
        ["no FrameHidden"] = function() manager.FrameHidden = nil end,
        ["no list"] = function() manager.shownFrames = nil end,
        ["no pop-up marks"] = function() manager.isPopupFrame = nil end,
        ["no GamepadMode"] = function() _G.GamepadMode = nil end,
        ["Gamepad UI off"] = function() wow.SetInputStyle("Mkb") end,
        ["the restriction on"] = function() wow.SetAddOnRestriction(COMBAT, true) end,
      }) do
        it("does nothing with " .. name, function()
          Break()
          Focus.Park()
          wow.SetAddOnRestriction(COMBAT, false)
          Focus.Unpark()
          assert.same({}, wow.managerCalls)
        end)
      end

      it("tries each window once when the calls raise or do nothing", function()
        Focus.Leave(window)
        for _, raises in ipairs({ true, false }) do
          local tries = {}
          manager.FrameHidden = function(_, frame)
            tries[#tries + 1] = frame
            if raises then error("x") end
          end
          Focus.Park()
          assert.same({ bags, ah }, tries)
          assert.same({ bags, ah }, Listed())
          Focus.Unpark()
        end
        Focus.Park()
        manager.FrameShown = function() error("x") end
        assert.has_no.errors(Focus.Unpark)
      end)

      it("stops when other code ends it during a call, with every window back", function()
        Focus.Leave(window)
        wow.managerCalls = {}
        local owner = {}
        _G.EventRegistry:RegisterCallback(EVENT, function()
          _G.EventRegistry:UnregisterCallback(EVENT, owner)
          Focus.Unpark()
        end, owner)
        Focus.Park()
        assert.same({ { "FrameHidden", bags }, { "FrameShown", bags, false } }, NewCalls())
        assert.equal(2, #Listed())
        Focus.Unpark()
        assert.same({}, NewCalls())
      end)

      for name, case in pairs({
        ["lockdown"] = { EnterCombat, LeaveCombat },
        ["the restriction alone"] = { function() wow.SetAddOnRestriction(COMBAT, true) end,
          function()
            wow.SetAddOnRestriction(COMBAT, false)
            wow.AdvanceTime(0.3)
          end },
      }) do
        it("refused by " .. name .. ", they come back once when it's over", function()
          Park()
          wow.managerCalls = {}
          case[1]()
          Focus.Unpark()
          wow.AdvanceTime(1)
          assert.same({}, wow.managerCalls)
          ah:Hide()
          case[2]()
          wow.AdvanceTime(1)
          assert.same({ { "FrameShown", bags, true } }, NewCalls())
        end)
      end

      it("joining or parking first puts back what still waits", function()
        for _, Next in ipairs({ Focus.Join, Focus.Park }) do -- Park ignores the window
          Park()
          wow.SetAddOnRestriction(COMBAT, true)
          Focus.Unpark()
          wow.SetAddOnRestriction(COMBAT, false)
          Next(window) -- before the retry
          if Next == Focus.Join then
            assert.same({ bags, ah, window }, Listed())
            assert.equal(window, manager.focusedFrame)
            Focus.Leave(window)
            assert.equal(bags, manager.focusedFrame)
            Focus.Join(window)
          else
            assert.same({}, Listed())
            Focus.Unpark()
            assert.same({ bags, ah }, Listed())
          end
        end
      end)

      it("leaving the gamepad style forgets them", function()
        Park()
        wow.SetInputStyle("Mkb")
        wow.ClearGamepadFocusState()
        wow.FireEvent("INPUT_DEVICE_INTERFACE_TRANSITION", 0, 1)
        wow.SetInputStyle("Gamepad")
        wow.managerCalls = {}
        Focus.Unpark()
        assert.same({}, wow.managerCalls)
      end)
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
        Parts().categories[2]:Click() -- Rings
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

  describe("placing with other windows open (F2)", function()
    local Ring, ah, popup

    local function PlaceKeys() return Action("PAD1") == "CLICK SofaboundRing_Place_8:LeftButton" end
    local function Panel() return _G.SofaboundRing_PlacePanel end
    local function Looks() return { Panel():IsShown(), Panel().footer:IsVisible(), Panel().glow:IsShown() } end
    local function Shown(frame)
      frame:Show()
      wow.SecureManagerCall("FrameShown", frame)
    end
    local function Hidden(frame)
      frame:Hide()
      wow.SecureManagerCall("FrameHidden", frame)
    end
    local function FirstSlot() return wow.actions[ns.RingBarActions.StorageSlot(1, 1)] end

    -- Placing goes on: with the keys and looks, or waiting.
    local function AssertPlacing(live)
      wow.AdvanceTime(0.016)
      assert.is_true(ns.RingEditorInternal.IsPlacing())
      assert.is_true(Ring.IsShown())
      assert.equal(live, PlaceKeys())
      assert.equal(live, Ring.HoldsKeys())
      assert.same({ true, live, live }, Looks())
    end

    local function CountInList(frame)
      local n = 0
      for _, shown in ipairs(manager.shownFrames) do if shown == frame then n = n + 1 end end
      return n
    end

    before_each(function()
      Ring = ns.RingEditor
      ah, popup = _G.CreateFrame("Frame", nil, _G.UIParent), _G.CreateFrame("Frame", nil, _G.UIParent)
      Ring.Open("1")
    end)

    it("no window has the focus, so the triggers reach the bar; B brings the editor and the windows back", function()
      wow.SecureManagerCall("FrameShown", ah, false, false)
      wow.PressKey("PAD4")
      assert.is_false(manager.isUIFocused)
      assert.same({}, manager.shownFrames)
      AssertPlacing(true)
      wow.PressKey("PAD2")
      assert.equal(Ring.GetFrame(), manager.focusedFrame)
      assert.equal("CLICK SofaboundRing_Editor_A:LeftButton", Action("PAD1"))
      assert.same({ 1, 1, 1 }, { CountInList(bags), CountInList(ah), CountInList(Ring.GetFrame()) })
      Ring.Close()
      assert.equal(bags, manager.focusedFrame)
    end)

    it("no window keeps its LT or RT icon while placing", function()
      for _, count in ipairs({ 1, 2 }) do
        if count == 2 then wow.SecureManagerCall("FrameShown", ah, false, false) end
        local hints = WatchHints({ bags, ah })
        wow.SetGamepadFocus(bags, true)
        wow.SetGamepadFocus(Ring.GetFrame(), true)
        assert.is_truthy(next(hints))
        wow.PressKey("PAD4")
        AssertPlacing(true)
        assert.same({}, hints)
        wow.PressKey("PAD2")
      end
    end)

    it("with nothing else open, no window is parked", function()
      Ring.Close()
      Hidden(bags)
      wow.managerCalls = {}
      Ring.Open("1")
      wow.PressKey("PAD4")
      AssertPlacing(true)
      wow.PressKey("PAD2")
      assert.same({ "Shown", "Hide", "Shown" }, Calls())
    end)

    it("starts also when the editor isn't focused (a mouse click)", function()
      for _, focus in ipairs({ { bags, true }, { bags, false } }) do
        wow.SetGamepadFocus(focus[1], focus[2])
        ns.RingEditorInternal.StartPlacing(ns.Rings.Get("1"))
        AssertPlacing(true)
        wow.PressKey("PAD2")
        assert.equal(Ring.GetFrame(), manager.focusedFrame)
      end
    end)

    -- Tries to place the ring: refused in red, with nothing changed.
    local function AssertRefused(text)
      local macros, focused = _G.GetNumMacros(), manager.focusedFrame
      wow.managerCalls, wow.uiErrors = {}, {}
      ns.RingEditorInternal.StartPlacing(ns.Rings.Get("1"))
      assert.equal(1, #wow.uiErrors)
      assert.equal(text, wow.uiErrors[1].text)
      assert.is_false(ns.RingEditorInternal.IsPlacing())
      assert.is_true(Ring.GetFrame():IsShown())
      assert.equal(macros, (_G.GetNumMacros()))
      assert.equal(focused, manager.focusedFrame)
      assert.same({}, wow.managerCalls)
    end

    it("doesn't start with a pop-up open, focused or not, and does once it's closed", function()
      for _, skipFocus in ipairs({ false, true }) do
        popup.skipGamepadAutoFocus = skipFocus or nil
        wow.OpenStaticPopup(popup)
        assert.equal(skipFocus and Ring.GetFrame() or popup, manager.focusedFrame)
        AssertRefused("Finish with the open pop-up or loot window first.")
        assert.is_true(popup:IsShown())
        wow.CloseStaticPopup(popup)
      end
      ns.RingEditorInternal.StartPlacing(ns.Rings.Get("1"))
      AssertPlacing(true)
    end)

    it("with Gamepad UI off, the drag hint comes before the pop-up refusal", function()
      wow.OpenStaticPopup(popup)
      wow.SetInputStyle("Mkb")
      AssertRefused("Drag the ring onto an action bar to place it.")
    end)

    it("waits for a window opened or reopened meanwhile, until it closes or View; none is added twice", function()
      wow.PressKey("PAD4")
      Shown(ah)
      AssertPlacing(false)
      Hidden(ah)
      AssertPlacing(true)
      Hidden(bags)
      AssertPlacing(true)
      Shown(bags)
      AssertPlacing(false)
      wow.SetGamepadFocus(bags, false) -- View
      AssertPlacing(true)
      wow.OpenStaticPopup(popup)
      AssertPlacing(false)
      wow.CloseStaticPopup(popup)
      AssertPlacing(false) -- Blizzard focuses the bags again
      wow.SetGamepadFocus(bags, false)
      AssertPlacing(true)
      assert.same({ "Shown", "Hide", "FrameHidden" }, Calls()) -- waiting parks nothing
      wow.PressKey("PAD2")
      assert.equal(1, CountInList(bags))
      assert.equal(0, CountInList(ah))
    end)

    it("a press in the frame the focus is taken changes nothing on the bar", function()
      wow.PressKey("PAD4")
      Shown(ah)
      assert.equal("CLICK SofaboundRing_Place_5:LeftButton", Action("PAD3")) -- no frame has passed
      assert.is_false(Ring.HoldsKeys())
      wow.PressKey("PAD3") -- live, it would show Blizzard's locked refusal
      _G.SofaboundRing_Place_1:Click("LeftButton", true)
      assert.same({}, wow.uiErrors)
      assert.is_nil(FirstSlot())
      assert.is_true(ns.RingEditorInternal.IsPlacing())
      assert.equal("", Action("PAD3"))
    end)

    it("a held spell's tooltip goes while it waits and comes back", function()
      wow.spells[100] = { name = "Fireball", icon = 500 }
      wow.actions[ns.RingBarActions.StorageSlot(1, 1)] = { type = "spell", id = 100, texture = 500 }
      wow.PressKey("PAD4")
      wow.PressKey("PADDLEFT")
      assert.is_true(_G.GameTooltip:IsShown())
      Shown(ah)
      AssertPlacing(false)
      assert.is_false(_G.GameTooltip:IsShown())
      Hidden(ah)
      AssertPlacing(true)
      assert.is_true(_G.GameTooltip:IsShown())
    end)

    it("the poll never takes the keys back while it waits", function()
      wow.PressKey("PAD4")
      Shown(ah)
      wow.AdvanceTime(1)
      AssertPlacing(false)
    end)

    it("calls that are missing or fail: it waits until no window has the focus, as with none parked", function()
      for _, call in ipairs({ false, function() error("x") end, function() end }) do
        manager.FrameHidden = call or nil
        wow.PressKey("PAD4")
        assert.equal(bags, manager.focusedFrame)
        AssertPlacing(false)
        wow.SetGamepadFocus(bags, false)
        AssertPlacing(true)
        wow.PressKey("PAD2")
        assert.equal(1, CountInList(bags))
      end
    end)

    it("other code ending it while the windows are parked leaves the editor open and nothing bound", function()
      local owner = {}
      _G.EventRegistry:RegisterCallback(EVENT, function()
        if not ns.RingEditorInternal.IsPlacing() then return end
        _G.EventRegistry:UnregisterCallback(EVENT, owner)
        assert.is_true(ns.Rings.Delete("1"))
      end, owner)
      wow.PressKey("PAD4")
      assert.is_false(ns.RingEditorInternal.IsPlacing())
      assert.is_true(Ring.GetFrame():IsShown())
      assert.is_nil(Action("PADDLEFT"):find("Place", 1, true))
      assert.equal(1, CountInList(bags))
    end)

    -- Each ending: whether the editor comes back.
    for name, case in pairs({
      ["placed"] = { function() wow.PressKey("PADDLEFT") end, true },
      ["B"] = { function() wow.PressKey("PAD2") end, true },
      ["Escape"] = { function() wow.CloseSpecialWindows() end, false },
      ["a loading screen"] = { function() wow.FireEvent("LOADING_SCREEN_ENABLED") end, false },
      ["Alt-Z"] = { function() _G.UIParent:Hide() end, false },
      ["/sofa settings"] = { function() _G.SlashCmdList.SOFABOUND("settings") end, false },
      ["/sofa rings"] = { function() _G.SlashCmdList.SOFABOUND("rings") end, true },
      ["the ring deleted"] = { function() ns.Rings.Delete("1") end, true },
    }) do
      it("ended by " .. name .. ": the windows still shown are back, once", function()
        wow.SecureManagerCall("FrameShown", ah, false, false)
        wow.PressKey("PAD4")
        AssertPlacing(true)
        ah:Hide() -- closed while it was off the list
        wow.managerCalls = {}
        case[1]()
        local shown = {}
        for _, call in ipairs(wow.managerCalls) do
          if call.method == "FrameShown" then shown[#shown + 1] = call.frame end
        end
        assert.same({ bags }, shown)
        assert.equal(1, CountInList(bags))
        assert.equal(0, CountInList(ah))
        assert.is_false(ns.RingEditorInternal.IsPlacing())
        assert.equal(case[2], Ring.GetFrame():IsShown())
        assert.is_false(PlaceKeys())
        assert.is_true(manager.isUIFocused)
      end)
    end

    for event, Start in pairs(COMBAT_STARTS) do
      it("combat at " .. event .. ": the windows are back at the latest when it's over, once", function()
        wow.PressKey("PAD4")
        Start()
        assert.is_false(ns.RingEditorInternal.IsPlacing())
        LeaveCombat()
        wow.AdvanceTime(1)
        assert.same({ "Shown", "Hide", "FrameHidden", "FrameShown" }, Calls())
        assert.equal(bags, manager.focusedFrame)
      end)
    end

    it("lockdown first, also while it waits: no call until after combat, then the keys are free", function()
      wow.PressKey("PAD4")
      Shown(ah)
      AssertPlacing(false)
      wow.inCombat = true
      wow.FireEvent("PLAYER_REGEN_DISABLED")
      assert.same({ "Shown", "Hide", "FrameHidden" }, Calls())
      LeaveCombat()
      assert.same({ "Shown", "Hide", "FrameHidden", "FrameShown" }, Calls())
      assert.equal(ah, manager.focusedFrame) -- the bags don't take it
      assert.is_false(PlaceKeys())
    end)

    it("turning Gamepad UI off while placing forgets them and calls nothing", function()
      wow.PressKey("PAD4")
      wow.SetInputStyle("Mkb")
      wow.ClearGamepadFocusState()
      wow.managerCalls = {}
      wow.FireEvent("INPUT_DEVICE_INTERFACE_TRANSITION", 0, 1)
      wow.PressKey("PAD2")
      assert.same({}, wow.managerCalls)
      assert.is_true(Ring.GetFrame():IsShown())
    end)

    local function AuctionHouse()
      wow.MakeSmartNavigation()
      local house = wow.MakeAuctionHouse()
      wow.MakeSearchBar(house)
      wow.MakeCommoditiesBuyFrame(house)
      wow.MakeSellFrames(house)
      wow.loadedAddOns.Blizzard_AuctionHouseUI = true
      wow.FireEvent("ADDON_LOADED", "Blizzard_AuctionHouseUI")
      return house
    end

    it("doesn't start with the Auction House's Buy dialog open, and does once it's closed", function()
      local house = AuctionHouse()
      house:Show()
      wow.SecureManagerCall("FrameShown", house, false, false)
      house.BuyDialog:Show()
      AssertRefused("Finish with the open pop-up or loot window first.")
      house.BuyDialog:Hide()
      ns.RingEditorInternal.StartPlacing(ns.Rings.Get("1"))
      AssertPlacing(true)
    end)

    it("the Auction House shortcuts work while placing waits for it, and stop when it goes on", function()
      local house = AuctionHouse()
      wow.PressKey("PAD4")
      Shown(house)
      wow.SelectCommodity(house, 2589, 30)
      wow.AdvanceTime(0.3)
      assert.equal("CLICK SofaboundAHX:LeftButton", Action("PAD3"))
      wow.SetGamepadFocus(house, false)
      wow.AdvanceTime(0.3)
      assert.equal("CLICK SofaboundRing_Place_5:LeftButton", Action("PAD3"))
    end)
  end)
end)
