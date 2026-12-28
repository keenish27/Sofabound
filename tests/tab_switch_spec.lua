-- TabSwitch (spec 004 T2, secure clicks since T2R). None of these tests need Blizzard's UI export: InstallGamepadUI is
-- used only for the GamepadMode.FrameControlsManager, EventRegistry and C_InputInterfaceStyle
-- fakes, and its return value (whether the export loaded) is ignored.
local wow = require("tests.wow_stubs")

local PREFIX = "SofaboundTabIndicators_"

local function Load()
  local ns = wow.LoadAddon()
  wow.InstallGamepadUI()
  return ns
end

local function Init()
  wow.FireEvent("ADDON_LOADED", wow.ADDON_NAME)
end

--- A fake Blizzard window with `count` PanelTemplates-style Button tabs (IDs 1..count). Each
--  tab's OnClick selects it and logs it in window.clicks; window.insecureClicks counts the clicks
--  that ran outside a secure click (AC15).
local function MakeWindow(name, count)
  local window = _G.CreateFrame("Frame", name, _G.UIParent)
  window.Tabs = {}
  window.clicks = {}
  window.insecureClicks = 0
  for i = 1, count or 3 do
    local tab = _G.CreateFrame("Button", nil, window)
    tab:SetID(i)
    tab:SetScript("OnClick", function(self)
      window.selectedTab = i
      window.clicks[#window.clicks + 1] = self
      if not wow.inSecureClick then window.insecureClicks = window.insecureClicks + 1 end
    end)
    window.Tabs[i] = tab
  end
  window.selectedTab = 1
  return window
end

--- An "fcm" entry for `frameName`: tabs are window.Tabs, selection is window.selectedTab, and
--  each tab is its own click target.
local function Entry(key, frameName, overrides)
  local entry = {
    key = key, displayName = "Fake " .. key, addon = "Blizzard_Fake" .. key, frameName = frameName, focus = "fcm",
    vertical = false,
    getTabs = function(window) return window.Tabs end,
    isSelected = function(window, tab) return tab:GetID() == window.selectedTab end,
    clickTarget = function(_, tab) return tab end,
  }
  for k, v in pairs(overrides or {}) do entry[k] = v end
  return entry
end

--- Registers `entry` and marks its addon loaded.
local function Register(ns, entry)
  ns.TabSwitch.RegisterWindow(entry)
  wow.loadedAddOns[entry.addon] = true
  return entry
end

local function Container(key) return _G[PREFIX .. key] end
-- The visible LB/RB icons (plain frames under the window).
local function Left(key) return _G[PREFIX .. key .. "LeftIcon"] end
local function Right(key) return _G[PREFIX .. key .. "RightIcon"] end
-- The secure click buttons the bumpers are bound to (on UIParent).
local function LeftClick(key) return _G[PREFIX .. key .. "Left"] end
local function RightClick(key) return _G[PREFIX .. key .. "Right"] end

local function IsShowing(key)
  local container = Container(key)
  return container ~= nil and container:IsVisible() == true
end

local function CountNamed(name)
  local n = 0
  for _, frame in ipairs(wow.frames) do
    if frame.name == name then n = n + 1 end
  end
  return n
end

--- key -> bound button name, over every owner; plus the number of owners with bindings.
local function Bound()
  local result, owners = {}, 0
  for _, bindings in pairs(wow.overrideBindings) do
    owners = owners + 1
    for key, binding in pairs(bindings) do result[key] = binding.button end
  end
  return result, owners
end

local function AssertUnbound()
  assert.same({}, (Bound()))
end

local function AssertBoundTo(key)
  local bound, owners = Bound()
  assert.equal(1, owners)
  assert.equal(PREFIX .. key .. "Left", bound.PADLSHOULDER)
  assert.equal(PREFIX .. key .. "Right", bound.PADRSHOULDER)
end

local function AssertNothingBlocked()
  assert.same({}, wow.blocked)
  for i, call in ipairs(wow.overrideCalls) do
    assert.is_false(call.inCombat, "override call " .. i .. " (" .. call.kind .. ") happened in combat")
  end
end

--- AC14: Blizzard's tab component and binding groups are never used.
local function AssertNoBlizzardComponent()
  assert.same({}, wow.bindingCalls)
  assert.equal(0, wow.bindingGroupsCreated)
  for _, frame in ipairs(wow.frames) do
    assert.not_equal("GamepadTabIndicatorsTemplate", frame.template)
  end
end

-- Client order: lockdown starts after PLAYER_REGEN_DISABLED handlers and ends before
-- PLAYER_REGEN_ENABLED handlers.
local function EnterCombat()
  wow.FireEvent("PLAYER_REGEN_DISABLED")
  wow.inCombat = true
end

local function LeaveCombat()
  wow.inCombat = false
  wow.FireEvent("PLAYER_REGEN_ENABLED")
end

describe("TabSwitch", function()
  local ns

  before_each(function()
    ns = Load()
  end)

  describe("registry", function()
    it("loads in TOC order after TabCycler", function()
      local pos = {}
      for i, f in ipairs(wow.TocFiles()) do pos[f] = i end
      assert.is_number(pos["TabSwitch.lua"])
      assert.is_true(pos["TabSwitch.lua"] > pos["TabCycler.lua"])
    end)

    it("rejects malformed keys, names and focus sources, and duplicate keys", function()
      local R = ns.TabSwitch.RegisterWindow
      assert.has_error(function() R(nil) end)
      assert.has_error(function() R(Entry("bad key", "X")) end)
      assert.has_error(function() R(Entry("A", "X", { focus = "other" })) end)
      assert.has_error(function() R(Entry("A", 5)) end)
      R(Entry("A", "X"))
      assert.has_error(function() R(Entry("A", "Y")) end)
    end)

    it("GetStatus is nil for unknown keys and for addons that haven't loaded", function()
      ns.TabSwitch.RegisterWindow(Entry("Later", "FakeLaterFrame"))
      Init()
      assert.is_nil(ns.TabSwitch.GetStatus("Nope"))
      assert.is_nil(ns.TabSwitch.GetStatus("Later"))
    end)

    it("does not error when C_AddOns is missing at init", function()
      MakeWindow("FakeWin", 3)
      ns.TabSwitch.RegisterWindow(Entry("Win", "FakeWin"))
      _G.C_AddOns = nil
      assert.has_no.errors(Init)
      assert.is_nil(ns.TabSwitch.GetStatus("Win"))
    end)
  end)

  describe("setup once per entry (AC7)", function()
    local function AssertOneSetOfFrames(key)
      for _, suffix in ipairs({ "", "Left", "Right", "LeftIcon", "RightIcon" }) do
        assert.equal(1, CountNamed(PREFIX .. key .. suffix), suffix)
      end
    end

    it("window that exists before init (addon loaded before Sofabound)", function()
      local window = MakeWindow("FakeWin", 3)
      Register(ns, Entry("Win", "FakeWin"))
      Init()
      assert.equal("done", ns.TabSwitch.GetStatus("Win"))
      wow.FireEvent("ADDON_LOADED", "Blizzard_FakeWin")
      wow.SetGamepadFocus(window, true)
      AssertOneSetOfFrames("Win")
    end)

    it("window created later, then ADDON_LOADED", function()
      ns.TabSwitch.RegisterWindow(Entry("Win", "FakeWin"))
      Init()
      assert.is_nil(ns.TabSwitch.GetStatus("Win"))
      assert.equal(0, CountNamed(PREFIX .. "Win"))
      MakeWindow("FakeWin", 3)
      wow.loadedAddOns.Blizzard_FakeWin = true
      wow.FireEvent("ADDON_LOADED", "Blizzard_FakeWin")
      assert.equal("done", ns.TabSwitch.GetStatus("Win"))
      AssertOneSetOfFrames("Win")
    end)

    it("ADDON_LOADED twice sets up once and hooks once", function()
      local window = MakeWindow("FakeWin", 3)
      local hookCount = 0
      local realHookScript = window.HookScript
      window.HookScript = function(...) hookCount = hookCount + 1 return realHookScript(...) end
      ns.TabSwitch.RegisterWindow(Entry("Win", "FakeWin"))
      Init()
      wow.FireEvent("ADDON_LOADED", "Blizzard_FakeWin")
      wow.FireEvent("ADDON_LOADED", "Blizzard_FakeWin")
      assert.equal(1, hookCount)
      AssertOneSetOfFrames("Win")
    end)

    it("creates its frames hidden, with no bindings, before any focus", function()
      MakeWindow("FakeWin", 3)
      Register(ns, Entry("Win", "FakeWin"))
      Init()
      assert.is_false(Container("Win"):IsShown())
      assert.same({}, wow.overrideCalls)
    end)
  end)

  describe("graceful skip with a healthy second entry (AC9)", function()
    local healthy

    local function RegisterHealthy()
      healthy = MakeWindow("FakeHealthy", 3)
      Register(ns, Entry("Healthy", "FakeHealthy"))
    end

    local function AssertHealthyWorks()
      assert.equal("done", ns.TabSwitch.GetStatus("Healthy"))
      wow.SetGamepadFocus(healthy, true)
      assert.is_true(IsShowing("Healthy"))
      AssertBoundTo("Healthy")
      wow.PressBumper("RIGHT")
      assert.equal(2, healthy.selectedTab)
    end

    local function RunCase(badEntry, setup)
      if setup then setup() end
      Register(ns, badEntry)
      RegisterHealthy()
      local chatBefore = #wow.chat
      assert.has_no.errors(function()
        Init()
        local bad = _G[badEntry.frameName]
        if type(bad) == "table" and bad.IsShown then wow.SetGamepadFocus(bad, true) end
        AssertHealthyWorks()
      end)
      assert.equal("skipped", ns.TabSwitch.GetStatus(badEntry.key))
      assert.equal(chatBefore, #wow.chat)
    end

    it("missing frame", function()
      RunCase(Entry("Bad", "NoSuchFrame"))
    end)

    it("getTabs returns nil", function()
      RunCase(Entry("Bad", "FakeBad", { getTabs = function() return nil end }),
        function() MakeWindow("FakeBad", 3) end)
    end)

    it("getTabs returns an empty list", function()
      RunCase(Entry("Bad", "FakeBad"), function() MakeWindow("FakeBad", 0) end)
    end)

    it("clickTarget missing", function()
      local entry = Entry("Bad", "FakeBad")
      entry.clickTarget = nil
      RunCase(entry, function() MakeWindow("FakeBad", 3) end)
    end)

    it("clickTarget not a function", function()
      RunCase(Entry("Bad", "FakeBad", { clickTarget = true }), function() MakeWindow("FakeBad", 3) end)
    end)

    it("SecureActionButtonTemplate missing", function()
      local realCreateFrame = _G.CreateFrame
      _G.CreateFrame = function(frameType, name, parent, template)
        if name == PREFIX .. "BadLeft" and template and template:find("SecureActionButtonTemplate", 1, true) then
          error("Couldn't find inherited node")
        end
        return realCreateFrame(frameType, name, parent, template)
      end
      RunCase(Entry("Bad", "FakeBad"), function() MakeWindow("FakeBad", 3) end)
    end)

    it("a clickTarget that returns a non-Button gives that side no target, without errors", function()
      local window = MakeWindow("FakeOdd", 3)
      -- Tab 1: a real Button. Tab 2: a frame without Click. Tab 3: a table with Click but no frame.
      local odd = { window.Tabs[1], _G.CreateFrame("Frame"), { Click = function() end } }
      Register(ns, Entry("Odd", "FakeOdd", { clickTarget = function(_, tab) return odd[tab:GetID()] end }))
      RegisterHealthy()
      assert.has_no.errors(function()
        Init()
        wow.SetGamepadFocus(window, true)
        wow.PressBumper("RIGHT") -- tab 2's target isn't usable: nothing happens
        assert.same({}, window.clicks)
        assert.same({ 0.5, 0.5, 0.5, 1 }, { Right("Odd").label:GetTextColor() })
        window.selectedTab = 2
        wow.AdvanceTime(0.25)
        assert.is_nil(RightClick("Odd"):GetAttribute("clickbutton")) -- tab 3's target isn't a frame
        assert.equal(window.Tabs[1], LeftClick("Odd"):GetAttribute("clickbutton"))
        wow.PressBumper("RIGHT")
        assert.same({}, window.clicks)
        wow.PressBumper("LEFT")
      end)
      assert.equal("done", ns.TabSwitch.GetStatus("Odd"))
      assert.same({ window.Tabs[1] }, window.clicks)
      AssertHealthyWorks()
    end)

    it("isSelected missing", function()
      local entry = Entry("Bad", "FakeBad")
      entry.isSelected = nil
      RunCase(entry, function() MakeWindow("FakeBad", 3) end)
    end)

    it("methods entry without FocusGamepad", function()
      RunCase(Entry("Bad", "FakeBad", { focus = "methods" }), function()
        local window = MakeWindow("FakeBad", 3)
        window.UnfocusGamepad = function() end
      end)
    end)

    it("CreateFrame throws for the entry's frames", function()
      local realCreateFrame = _G.CreateFrame
      _G.CreateFrame = function(frameType, name, ...)
        if name == PREFIX .. "BadRight" then error("CreateFrame failed") end
        return realCreateFrame(frameType, name, ...)
      end
      RunCase(Entry("Bad", "FakeBad"), function() MakeWindow("FakeBad", 3) end)
      assert.is_false(Container("Bad"):IsShown())
    end)

    it("without the icon lookup, the text fallback still works", function()
      assert.is_nil(_G.InputIconTextureSetUtility)
      RunCase(Entry("Bad", "NoSuchFrame"))
      assert.is_true(Left("Healthy").label:IsShown())
      assert.equal("RB", Right("Healthy").label:GetText())
    end)

    it("without SetOverrideBindingClick or ClearOverrideBindings, every entry is skipped", function()
      _G.SetOverrideBindingClick = nil
      local window = MakeWindow("FakeWin", 3)
      Register(ns, Entry("Win", "FakeWin"))
      RegisterHealthy()
      assert.has_no.errors(function()
        Init()
        wow.SetGamepadFocus(window, true)
        EnterCombat()
        LeaveCombat()
      end)
      assert.equal("skipped", ns.TabSwitch.GetStatus("Win"))
      assert.equal("skipped", ns.TabSwitch.GetStatus("Healthy"))
    end)

    it("does without SmartNavigationIgnoredTemplate if it's missing", function()
      local realCreateFrame = _G.CreateFrame
      _G.CreateFrame = function(frameType, name, parent, template)
        if template and template:find("SmartNavigationIgnoredTemplate", 1, true) then
          error("Couldn't find inherited node")
        end
        return realCreateFrame(frameType, name, parent, template)
      end
      RegisterHealthy()
      Init()
      AssertHealthyWorks()
      assert.equal("SecureActionButtonTemplate", RightClick("Healthy").template)
      assert.is_true(RightClick("Healthy").protected)
      assert.is_nil(Right("Healthy").template)
    end)

    it("skips quietly with no controller UI at all (no GamepadMode or EventRegistry)", function()
      ns = wow.LoadAddon()
      MakeWindow("FakeWin", 3)
      Register(ns, Entry("Win", "FakeWin"))
      assert.has_no.errors(function()
        Init()
        EnterCombat()
        LeaveCombat()
      end)
      assert.equal("skipped", ns.TabSwitch.GetStatus("Win"))
    end)
  end)

  describe("controller focus and bindings (AC5)", function()
    local window

    before_each(function()
      window = MakeWindow("FakeWin", 3)
      Register(ns, Entry("Win", "FakeWin"))
    end)

    it("with no controller focus ever, there are no override calls and nothing shows", function()
      Init()
      window:Hide()
      window:Show()
      wow.FireEvent("INPUT_DEVICE_INTERFACE_TRANSITION", 0, 1)
      EnterCombat()
      LeaveCombat()
      assert.same({}, wow.overrideCalls)
      assert.is_false(IsShowing("Win"))
      AssertNoBlizzardComponent()
    end)

    it("binds the bumpers to the entry's buttons on a private Sofabound owner while focused", function()
      Init()
      wow.SetGamepadFocus(window, false)
      AssertUnbound()
      wow.SetGamepadFocus(window, true)
      assert.is_true(IsShowing("Win"))
      AssertBoundTo("Win")
      local owner, binding = next(wow.overrideBindings)
      assert.not_equal(window, owner)
      assert.is_nil(owner:GetName())
      assert.is_true(binding.PADRSHOULDER.priority)
      assert.equal("LeftButton", binding.PADRSHOULDER.mouse)
      assert.is_true(wow.PressBumper("RIGHT"))
      assert.equal(2, window.selectedTab)
      assert.equal(0, window.insecureClicks)
    end)

    it("unfocus clears the bindings and hides the icons", function()
      Init()
      wow.SetGamepadFocus(window, true)
      wow.SetGamepadFocus(window, false)
      AssertUnbound()
      assert.is_false(IsShowing("Win"))
      assert.is_false(wow.PressBumper("RIGHT"))
      wow.SetGamepadFocus(window, true)
      AssertBoundTo("Win")
      wow.SetGamepadFocus(nil, false)
      AssertUnbound()
      assert.is_false(IsShowing("Win"))
    end)

    it("window hide clears the bindings, even without a focus event", function()
      Init()
      wow.SetGamepadFocus(window, true)
      window:Hide()
      AssertUnbound()
      assert.is_false(Container("Win"):IsShown())
      window:Show()
      assert.is_false(IsShowing("Win"))
    end)

    it("a switch to mouse and keyboard clears the bindings (after the manager resets)", function()
      wow.SetInputStyle("Gamepad")
      Init()
      wow.SetGamepadFocus(window, true)
      wow.SetInputStyle("Mkb")
      wow.ClearGamepadFocusState()
      wow.FireEvent("INPUT_DEVICE_INTERFACE_TRANSITION", 0, 1)
      AssertUnbound()
      assert.is_false(IsShowing("Win"))
    end)

    it("a switch to mouse and keyboard seen before the manager resets also clears them", function()
      wow.SetInputStyle("Gamepad")
      Init()
      wow.SetGamepadFocus(window, true)
      wow.SetInputStyle("Mkb")
      wow.FireEvent("INPUT_DEVICE_INTERFACE_TRANSITION", 0, 1)
      AssertUnbound()
    end)

    it("re-applying a focused entry clears and re-sets both keys each time, never in combat", function()
      Init()
      wow.SetGamepadFocus(window, true)
      local function Kinds(from)
        local kinds = {}
        for i = from, #wow.overrideCalls do kinds[#kinds + 1] = wow.overrideCalls[i].kind end
        return kinds
      end
      local mark = #wow.overrideCalls + 1
      _G.EventRegistry:TriggerEvent("Gamepad.RefreshFrameFocus") -- still focused
      assert.same({ "clear", "set", "set" }, Kinds(mark))
      AssertBoundTo("Win")
      EnterCombat()
      mark = #wow.overrideCalls + 1
      _G.EventRegistry:TriggerEvent("Gamepad.RefreshFrameFocus")
      assert.same({}, Kinds(mark))
      LeaveCombat()
      AssertBoundTo("Win")
      AssertNothingBlocked()
    end)

    it("a transition that stays on gamepad keeps the bindings", function()
      wow.SetInputStyle("Gamepad")
      Init()
      wow.SetGamepadFocus(window, true)
      wow.FireEvent("INPUT_DEVICE_INTERFACE_TRANSITION", 1, 0)
      AssertBoundTo("Win")
    end)

    it("picks up a window that's already focused when its addon loads", function()
      wow.loadedAddOns.Blizzard_FakeWin = nil
      Init()
      wow.SetGamepadFocus(window, true)
      AssertUnbound()
      wow.FireEvent("ADDON_LOADED", "Blizzard_FakeWin")
      AssertBoundTo("Win")
    end)

    it("with two windows, only the focused one is bound and shown; moving focus rebinds", function()
      local other = MakeWindow("FakeOther", 3)
      Register(ns, Entry("Other", "FakeOther"))
      Init()
      wow.SetGamepadFocus(window, true)
      AssertBoundTo("Win")
      assert.is_false(IsShowing("Other"))
      wow.SetGamepadFocus(other, true)
      AssertBoundTo("Other")
      assert.is_false(IsShowing("Win"))
      assert.is_true(IsShowing("Other"))
      wow.PressBumper("RIGHT")
      assert.equal(2, other.selectedTab)
      assert.equal(1, window.selectedTab)
    end)
  end)

  describe("icons", function()
    it("anchor beside the first and last visible tabs, horizontally", function()
      local window = MakeWindow("FakeWin", 4)
      Register(ns, Entry("Win", "FakeWin"))
      Init()
      wow.SetGamepadFocus(window, true)
      assert.same({ "RIGHT", window.Tabs[1], "LEFT", 0, 0 }, { Left("Win"):GetPoint(1) })
      assert.same({ "LEFT", window.Tabs[4], "RIGHT", 0, 0 }, { Right("Win"):GetPoint(1) })
      assert.equal(window, Container("Win"):GetParent())
    end)

    it("anchor above and below for vertical (vertical may be a function), under getParent", function()
      local window = MakeWindow("FakeWin", 3)
      window.Side = _G.CreateFrame("Frame", nil, window)
      window.Tabs[1]:Hide()
      Register(ns, Entry("Win", "FakeWin", {
        vertical = function(w) return w == window end,
        getParent = function(w) return w.Side end,
      }))
      Init()
      wow.SetGamepadFocus(window, true)
      assert.equal(window.Side, Container("Win"):GetParent())
      assert.same({ "BOTTOM", window.Tabs[2], "TOP", 0, 0 }, { Left("Win"):GetPoint(1) })
      assert.same({ "TOP", window.Tabs[3], "BOTTOM", 0, 0 }, { Right("Win"):GetPoint(1) })
    end)

    it("text fallback greys the end that can't move", function()
      local window = MakeWindow("FakeWin", 3)
      Register(ns, Entry("Win", "FakeWin"))
      Init()
      wow.SetGamepadFocus(window, true)
      assert.equal("LB", Left("Win").label:GetText())
      assert.same({ 0.5, 0.5, 0.5, 1 }, { Left("Win").label:GetTextColor() })
      assert.same({ 1, 0.82, 0, 1 }, { Right("Win").label:GetTextColor() })
      assert.is_false(Left("Win").icon:IsShown())
    end)

    it("uses the controller's bumper atlases when the lookup exists, re-read on each refresh", function()
      wow.InstallInputIcons()
      local window = MakeWindow("FakeWin", 3)
      Register(ns, Entry("Win", "FakeWin"))
      Init()
      wow.SetGamepadFocus(window, true)
      assert.equal("test-PADLSHOULDER-disabled", Left("Win").icon:GetAtlas())
      assert.equal("test-PADRSHOULDER-normal", Right("Win").icon:GetAtlas())
      assert.is_false(Right("Win").label:IsShown())
      local lookup = _G.InputIconTextureSetUtility.GetActiveInputIconButtonTextures
      _G.InputIconTextureSetUtility.GetActiveInputIconButtonTextures = function(key)
        local t = lookup(key)
        return { [1] = "other-" .. t[1], [5] = t[5] }
      end
      wow.PressBumper("RIGHT")
      assert.equal("other-test-PADLSHOULDER-normal", Left("Win").icon:GetAtlas())
    end)

    it("falls back to the documented icon states when InputIconTextureState isn't a global", function()
      wow.InstallInputIcons()
      _G.InputIconTextureState = nil -- file-local in Blizzard's code
      local window = MakeWindow("FakeWin", 3)
      Register(ns, Entry("Win", "FakeWin"))
      Init()
      wow.SetGamepadFocus(window, true)
      assert.equal("test-PADRSHOULDER-normal", Right("Win").icon:GetAtlas())
    end)

    it("an icon lookup that errors or returns nothing uses the text", function()
      _G.InputIconTextureSetUtility = { GetActiveInputIconButtonTextures = function() error("assert") end }
      local window = MakeWindow("FakeWin", 3)
      Register(ns, Entry("Win", "FakeWin"))
      Init()
      assert.has_no.errors(function() wow.SetGamepadFocus(window, true) end)
      assert.is_true(Right("Win").label:IsShown())
    end)

    it("hide both icons when no tab is visible", function()
      local window = MakeWindow("FakeWin", 2)
      local refresh
      Register(ns, Entry("Win", "FakeWin", { onSetup = function(_, r) refresh = r end }))
      Init()
      wow.SetGamepadFocus(window, true)
      window.Tabs[1]:Hide()
      window.Tabs[2]:Hide()
      refresh()
      assert.is_false(Left("Win"):IsShown())
      assert.is_false(Right("Win"):IsShown())
    end)

    it("icons are plain frames with no click handling", function()
      local window = MakeWindow("FakeWin", 3)
      Register(ns, Entry("Win", "FakeWin"))
      Init()
      wow.SetGamepadFocus(window, true)
      for _, icon in ipairs({ Left("Win"), Right("Win") }) do
        assert.equal("Frame", icon:GetObjectType())
        assert.is_nil(icon.protected)
        assert.is_nil(icon.scripts.OnClick)
        assert.is_false(icon:IsMouseEnabled())
        assert.is_true(icon.smartNavigationIgnored)
        assert.equal(Container("Win"), icon:GetParent())
      end
    end)
  end)

  describe("stepping (AC8 wiring)", function()
    local window

    before_each(function()
      window = MakeWindow("FakeWin", 4)
      Register(ns, Entry("Win", "FakeWin"))
      Init()
      wow.SetGamepadFocus(window, true)
    end)

    it("clicks the tab FindTarget picks and stops at the ends with the icon disabled", function()
      wow.PressBumper("LEFT")
      assert.same({}, window.clicks)
      wow.PressBumper("RIGHT")
      wow.PressBumper("RIGHT")
      wow.PressBumper("RIGHT")
      assert.same({ window.Tabs[2], window.Tabs[3], window.Tabs[4] }, window.clicks)
      assert.same({ 0.5, 0.5, 0.5, 1 }, { Right("Win").label:GetTextColor() })
      wow.PressBumper("RIGHT")
      assert.equal(3, #window.clicks)
      wow.PressBumper("LEFT")
      assert.equal(window.Tabs[3], window.clicks[4])
      assert.equal(0, window.insecureClicks)
    end)

    it("skips hidden and disabled tabs", function()
      window.Tabs[2]:Hide()
      window.Tabs[3].isDisabled = true
      wow.AdvanceTime(0.25)
      wow.PressBumper("RIGHT")
      assert.same({ window.Tabs[4] }, window.clicks)
      wow.PressBumper("LEFT")
      assert.equal(window.Tabs[1], window.clicks[2])
    end)

    it("a selected tab that became hidden: RB goes to the next visible tab", function()
      window.Tabs[2]:Click()
      window.Tabs[2]:Hide()
      wow.AdvanceTime(0.25)
      wow.PressBumper("RIGHT")
      assert.same({ window.Tabs[2], window.Tabs[3] }, window.clicks)
    end)

    it("uses the entry's isEnabled when given", function()
      ns = Load()
      window = MakeWindow("FakeEn", 3)
      Register(ns, Entry("En", "FakeEn", { isEnabled = function(tab) return tab:GetID() ~= 2 end }))
      Init()
      wow.SetGamepadFocus(window, true)
      wow.PressBumper("RIGHT")
      assert.same({ window.Tabs[3] }, window.clicks)
    end)

    it("clicks the entry's clickTarget for the chosen tab, not necessarily the tab", function()
      ns = Load()
      window = MakeWindow("FakeSide", 3)
      local hidden = {}
      for i = 1, 3 do
        local button = _G.CreateFrame("Button", nil, window)
        button:Hide() -- like the Group Finder's hidden bottom tabs
        button:SetScript("OnClick", function() window.Tabs[i]:Click() end)
        hidden[i] = button
      end
      Register(ns, Entry("Side", "FakeSide", { clickTarget = function(_, tab) return hidden[tab:GetID()] end }))
      Init()
      wow.SetGamepadFocus(window, true)
      assert.equal(hidden[2], RightClick("Side"):GetAttribute("clickbutton"))
      wow.PressBumper("RIGHT")
      assert.equal(2, window.selectedTab)
      assert.equal(hidden[2], wow.secureClicks[1].target)
    end)

    it("a press after unfocus reaches nothing", function()
      wow.SetGamepadFocus(nil, false)
      assert.is_false(wow.PressBumper("RIGHT"))
      assert.same({}, window.clicks)
    end)
  end)

  describe("onSetup", function()
    it("runs once at setup with (window, refresh); refresh re-anchors to visible tabs", function()
      local window = MakeWindow("FakeWin", 3)
      local calls = {}
      Register(ns, Entry("Win", "FakeWin", {
        onSetup = function(...) calls[#calls + 1] = { ... } end,
      }))
      Init()
      wow.FireEvent("ADDON_LOADED", "Blizzard_FakeWin")
      assert.equal(1, #calls)
      assert.equal(window, calls[1][1])
      assert.is_function(calls[1][2])
      wow.SetGamepadFocus(window, true)
      window.Tabs[3]:Hide()
      calls[1][2]()
      assert.equal(window.Tabs[2], select(2, Right("Win"):GetPoint(1)))
    end)
  end)

  describe("no Blizzard method or field is replaced (AC10)", function()
    it("fcm windows and their tabs keep every field identical", function()
      local window = MakeWindow("FakeWin", 3)
      window.SomeMethod = function() end
      local function Fields(t)
        local copy = {}
        for k, v in pairs(t) do copy[k] = v end
        return copy
      end
      local before, tabsBefore = Fields(window), {}
      for i, tab in ipairs(window.Tabs) do tabsBefore[i] = Fields(tab) end
      Register(ns, Entry("Win", "FakeWin"))
      Init()
      wow.SetGamepadFocus(window, true)
      wow.PressBumper("RIGHT")
      -- The tab's own OnClick (Blizzard's code in the client) updates selectedTab; that's the point.
      before.selectedTab = 2
      assert.same(before, Fields(window))
      for i, tab in ipairs(window.Tabs) do assert.same(tabsBefore[i], Fields(tab)) end
    end)

    it("methods windows are hooked with hooksecurefunc and keep their original bodies", function()
      local window = MakeWindow("FakeComm", 3)
      local log = {}
      window.FocusGamepad = function(self) log[#log + 1] = { "focus", self } end
      window.UnfocusGamepad = function(self) log[#log + 1] = { "unfocus", self } end
      window.Other = function() end
      local otherBefore = window.Other
      local hooked = {}
      local realHook = _G.hooksecurefunc
      _G.hooksecurefunc = function(tbl, name, fn)
        hooked[#hooked + 1] = name
        return realHook(tbl, name, fn)
      end
      Register(ns, Entry("Comm", "FakeComm", { focus = "methods" }))
      Init()
      assert.same({ "FocusGamepad", "UnfocusGamepad" }, hooked)
      assert.equal(otherBefore, window.Other)
      window:FocusGamepad()
      assert.same({ "focus", window }, log[1])
      AssertBoundTo("Comm")
      window:UnfocusGamepad()
      assert.same({ "unfocus", window }, log[2])
      AssertUnbound()
      -- Through the manager too; the RefreshFrameFocus event doesn't drive methods entries.
      wow.SetGamepadFocus(window, true)
      assert.is_true(IsShowing("Comm"))
      wow.SetGamepadFocus(nil, false)
      assert.is_false(IsShowing("Comm"))
    end)

    it("methods entries are unbound on a switch to mouse and keyboard", function()
      local window = MakeWindow("FakeComm", 3)
      window.FocusGamepad = function() end
      window.UnfocusGamepad = function() end
      Register(ns, Entry("Comm", "FakeComm", { focus = "methods" }))
      Init()
      window:FocusGamepad()
      wow.SetInputStyle("Mkb")
      wow.FireEvent("INPUT_DEVICE_INTERFACE_TRANSITION", 0, 1)
      AssertUnbound()
      assert.is_false(IsShowing("Comm"))
    end)
  end)

  describe("combat guard (AC13)", function()
    local window

    before_each(function()
      window = MakeWindow("FakeWin", 3)
    end)

    it("focus gained in combat binds and shows nothing; both happen after PLAYER_REGEN_ENABLED", function()
      Register(ns, Entry("Win", "FakeWin"))
      Init()
      EnterCombat()
      wow.SetGamepadFocus(window, true)
      assert.same({}, wow.overrideCalls)
      assert.is_false(IsShowing("Win"))
      LeaveCombat()
      AssertBoundTo("Win")
      assert.is_true(IsShowing("Win"))
      AssertNothingBlocked()
    end)

    it("focus lost during combat: nothing comes back after PLAYER_REGEN_ENABLED", function()
      Register(ns, Entry("Win", "FakeWin"))
      Init()
      wow.SetGamepadFocus(window, true)
      EnterCombat()
      wow.SetGamepadFocus(nil, false)
      LeaveCombat()
      AssertUnbound()
      assert.is_false(IsShowing("Win"))
      AssertNothingBlocked()
    end)

    it("PLAYER_REGEN_DISABLED clears the bindings and hides the icons; they return after", function()
      Register(ns, Entry("Win", "FakeWin"))
      Init()
      wow.SetGamepadFocus(window, true)
      EnterCombat()
      AssertUnbound()
      assert.is_false(IsShowing("Win"))
      assert.is_false(wow.PressBumper("RIGHT"))
      LeaveCombat()
      AssertBoundTo("Win")
      AssertNothingBlocked()
    end)

    it("closing the window in combat makes no protected calls", function()
      Register(ns, Entry("Win", "FakeWin"))
      Init()
      wow.SetGamepadFocus(window, true)
      EnterCombat()
      window:Hide()
      wow.SetGamepadFocus(nil, false)
      LeaveCombat()
      window:Show()
      AssertUnbound()
      assert.is_false(IsShowing("Win"))
      AssertNothingBlocked()
    end)

    it("in combat a press reaches nothing and the poll leaves the secure buttons alone", function()
      Register(ns, Entry("Win", "FakeWin"))
      Init()
      wow.SetGamepadFocus(window, true)
      EnterCombat()
      assert.is_false(wow.PressBumper("RIGHT"))
      window.Tabs[3]:Click()
      wow.AdvanceTime(1)
      assert.equal(window.Tabs[2], RightClick("Win"):GetAttribute("clickbutton"))
      assert.same({ window.Tabs[3] }, window.clicks)
      LeaveCombat()
      assert.is_nil(RightClick("Win"):GetAttribute("clickbutton"))
      AssertNothingBlocked()
    end)

    it("lockdown already on at PLAYER_REGEN_DISABLED: a press is still a secure click, nothing blocked", function()
      Register(ns, Entry("Win", "FakeWin"))
      Init()
      wow.SetGamepadFocus(window, true)
      wow.inCombat = true -- lockdown before the event: Sofabound can't unbind any more
      wow.FireEvent("PLAYER_REGEN_DISABLED")
      wow.PressBumper("RIGHT")
      wow.AdvanceTime(1)
      -- Blizzard's secure code clicked the tab (as a mouse click would); PostClick and the
      -- poll changed nothing on the protected buttons.
      assert.same({ window.Tabs[2] }, window.clicks)
      assert.equal(0, window.insecureClicks)
      assert.equal(window.Tabs[2], RightClick("Win"):GetAttribute("clickbutton"))
      assert.same({}, wow.blocked)
    end)

    it("methods focus in combat binds after combat; unfocus in combat stays unbound", function()
      window.FocusGamepad = function() end
      window.UnfocusGamepad = function() end
      Register(ns, Entry("Win", "FakeWin", { focus = "methods" }))
      Init()
      EnterCombat()
      window:FocusGamepad()
      LeaveCombat()
      AssertBoundTo("Win")
      EnterCombat()
      window:UnfocusGamepad()
      LeaveCombat()
      AssertUnbound()
      AssertNothingBlocked()
    end)

    it("ADDON_LOADED in combat sets nothing up until PLAYER_REGEN_ENABLED, then once", function()
      ns.TabSwitch.RegisterWindow(Entry("Win", "FakeWin"))
      Init()
      EnterCombat()
      wow.loadedAddOns.Blizzard_FakeWin = true
      wow.FireEvent("ADDON_LOADED", "Blizzard_FakeWin")
      wow.FireEvent("ADDON_LOADED", "Blizzard_FakeWin")
      wow.SetGamepadFocus(window, true)
      assert.is_nil(ns.TabSwitch.GetStatus("Win"))
      assert.equal(0, CountNamed(PREFIX .. "Win"))
      LeaveCombat()
      assert.equal("done", ns.TabSwitch.GetStatus("Win"))
      AssertBoundTo("Win")
      EnterCombat()
      LeaveCombat()
      wow.FireEvent("ADDON_LOADED", "Blizzard_FakeWin")
      assert.equal(1, CountNamed(PREFIX .. "Win"))
      AssertNothingBlocked()
    end)

    it("the init sweep in combat (reload in combat) is deferred too", function()
      Register(ns, Entry("Win", "FakeWin"))
      wow.inCombat = true
      Init()
      assert.is_nil(ns.TabSwitch.GetStatus("Win"))
      assert.equal(0, CountNamed(PREFIX .. "Win"))
      LeaveCombat()
      assert.equal("done", ns.TabSwitch.GetStatus("Win"))
      assert.equal(1, CountNamed(PREFIX .. "Win"))
      AssertNothingBlocked()
    end)
  end)

  describe("secure click buttons (T2R)", function()
    local window

    before_each(function()
      window = MakeWindow("FakeWin", 3)
      Register(ns, Entry("Win", "FakeWin"))
      Init()
    end)

    it("are set up once, out of combat, as hidden-from-view secure click buttons on UIParent", function()
      for _, button in ipairs({ LeftClick("Win"), RightClick("Win") }) do
        assert.equal("Button", button:GetObjectType())
        assert.same({ "SecureActionButtonTemplate", "SmartNavigationIgnoredTemplate" }, button.templates)
        assert.is_true(button.protected)
        assert.equal("click", button:GetAttribute("type"))
        assert.is_true(button:GetAttribute("useOnKeyDown"))
        assert.same({ "AnyDown", "AnyUp" }, button.registeredClicks)
        assert.equal(_G.UIParent, button:GetParent())
        assert.same({}, button.points)
        assert.is_true(button:IsShown())
        assert.equal(0, button:GetAlpha())
        assert.is_false(button:IsMouseEnabled())
        assert.same({ 1, 1 }, { button:GetSize() })
        assert.is_function(button.scripts.PostClick)
        assert.is_nil(button.scripts.PreClick)
      end
    end)

    it("one press clicks the target once (on the down) and PostClick moves the targets on", function()
      wow.SetGamepadFocus(window, true)
      assert.is_nil(LeftClick("Win"):GetAttribute("clickbutton"))
      assert.equal(window.Tabs[2], RightClick("Win"):GetAttribute("clickbutton"))
      wow.PressBumper("RIGHT")
      assert.equal(1, #wow.secureClicks)
      assert.same({ window.Tabs[2] }, window.clicks)
      assert.equal(window.Tabs[1], LeftClick("Win"):GetAttribute("clickbutton"))
      assert.equal(window.Tabs[3], RightClick("Win"):GetAttribute("clickbutton"))
    end)

    it("only writes clickbutton when it changes", function()
      wow.SetGamepadFocus(window, true)
      local writes = 0
      local button = RightClick("Win")
      local realSet = button.SetAttribute
      button.SetAttribute = function(...) writes = writes + 1 return realSet(...) end
      wow.AdvanceTime(1)
      _G.EventRegistry:TriggerEvent("Gamepad.RefreshFrameFocus")
      assert.equal(0, writes)
      window.Tabs[2]:Click()
      wow.AdvanceTime(0.25)
      assert.equal(1, writes)
    end)

    it("are never shown, hidden, moved or reparented after setup", function()
      local calls = 0
      for _, button in ipairs({ LeftClick("Win"), RightClick("Win") }) do
        for _, method in ipairs({ "Show", "Hide", "SetPoint", "ClearAllPoints", "SetAllPoints", "SetParent" }) do
          local real = button[method]
          button[method] = function(...) calls = calls + 1 return real(...) end
        end
      end
      wow.SetGamepadFocus(window, true)
      wow.PressBumper("RIGHT")
      EnterCombat()
      LeaveCombat()
      wow.SetGamepadFocus(nil, false)
      window:Hide()
      assert.equal(0, calls)
    end)
  end)

  describe("never uses Blizzard's shared controller state (AC14)", function()
    it("full focus, press, unfocus and combat flows leave binding groups untouched", function()
      local window = MakeWindow("FakeWin", 3)
      local comm = MakeWindow("FakeComm", 3)
      comm.FocusGamepad = function() end
      comm.UnfocusGamepad = function() end
      Register(ns, Entry("Win", "FakeWin"))
      Register(ns, Entry("Comm", "FakeComm", { focus = "methods" }))
      wow.SetInputStyle("Gamepad")
      Init()
      wow.SetGamepadFocus(window, true)
      wow.PressBumper("RIGHT")
      wow.PressBumper("LEFT")
      wow.SetGamepadFocus(comm, true)
      wow.PressBumper("RIGHT")
      EnterCombat()
      LeaveCombat()
      wow.SetGamepadFocus(nil, false)
      window:Hide()
      wow.FireEvent("INPUT_DEVICE_INTERFACE_TRANSITION", 0, 1)
      AssertNoBlizzardComponent()
      AssertNothingBlocked()
    end)

    it("no addon file references Blizzard's tab component, binding groups or icon templates", function()
      for _, file in ipairs(wow.TocFiles()) do
        local handle = assert(io.open("Sofabound/" .. file, "r"))
        local source = handle:read("*a")
        handle:close()
        for _, banned in ipairs({ "GamepadTabIndicators", "BindingGroup", "SmartNavigation_MarkFrameIgnored",
          "InputIconTextureFrameTemplate" }) do
          -- WindowFocus.lua marks Sofabound's own windows (spec 038 F1; tests/static_spec.lua pins the line).
          if not (file == "WindowFocus.lua" and banned == "SmartNavigation_MarkFrameIgnored") then
            assert.is_nil(source:find(banned, 1, true), file .. " mentions " .. banned)
          end
        end
      end
    end)
  end)

  describe("tabs switch only through secure clicks (AC15)", function()
    it("no addon file clicks a Blizzard frame or calls a Blizzard tab function", function()
      for _, file in ipairs(wow.TocFiles()) do
        local handle = assert(io.open("Sofabound/" .. file, "r"))
        local source = handle:read("*a")
        handle:close()
        for _, banned in ipairs({ ":Click(", "_OnClick", "CollectionsJournal_ClickTab", "SetActiveTab",
          "SetDisplayMode", "PanelTemplates_SetTab" }) do
          assert.is_nil(source:find(banned, 1, true), file .. " mentions " .. banned)
        end
      end
    end)

    it("every tab click in a full flow runs inside a secure click", function()
      local window = MakeWindow("FakeWin", 4)
      Register(ns, Entry("Win", "FakeWin"))
      wow.SetInputStyle("Gamepad")
      Init()
      wow.SetGamepadFocus(window, true)
      for _, side in ipairs({ "RIGHT", "RIGHT", "LEFT", "RIGHT", "RIGHT", "RIGHT", "LEFT" }) do
        wow.PressBumper(side)
      end
      EnterCombat()
      wow.PressBumper("RIGHT")
      LeaveCombat()
      wow.PressBumper("LEFT")
      assert.equal(7, #window.clicks)
      assert.equal(0, window.insecureClicks)
      assert.equal(#window.clicks, #wow.secureClicks)
      AssertNothingBlocked()
    end)
  end)

  describe("settings (spec 005)", function()
    --- A fake window with FocusGamepad/UnfocusGamepad, for a "methods" entry.
    local function MakeMethodsWindow(name, count)
      local window = MakeWindow(name, count)
      window.FocusGamepad = function() end
      window.UnfocusGamepad = function() end
      return window
    end

    local function Settings() return ns.db.tabSwitch end

    local function SetCount()
      local n = 0
      for _, call in ipairs(wow.overrideCalls) do
        if call.kind == "set" then n = n + 1 end
      end
      return n
    end

    --- Both kinds of entry: "Fcm" (manager focus) and "Meth" (FocusGamepad/UnfocusGamepad).
    local fcm, meth
    local function TwoWindows()
      fcm = MakeWindow("FakeFcm", 3)
      meth = MakeMethodsWindow("FakeMeth", 3)
      Register(ns, Entry("Fcm", "FakeFcm"))
      Register(ns, Entry("Meth", "FakeMeth", { focus = "methods" }))
      wow.SetInputStyle("Gamepad")
      Init()
    end

    describe("defaults and SavedVariables (AC7)", function()
      it("a fresh DB gets the master and every registered window, all on", function()
        Register(ns, Entry("Win", "FakeWin"))
        Init()
        assert.same({ enabled = true,
          windows = { AuctionHouse = true, Communities = true, Options = true, Win = true } }, Settings())
        assert.equal(1, ns.db.schemaVersion)
      end)

      it("a 0.3.0 DB starts with everything on, schemaVersion unchanged", function()
        local saved = { schemaVersion = 1 }
        local loaded = wow.LoadAndInit({ savedVariables = { SofaboundDB = saved } })
        assert.equal(saved, loaded.db)
        assert.same({ schemaVersion = 1,
          tabSwitch = { enabled = true, windows = { AuctionHouse = true, Communities = true, Options = true } },
          ahBuyConfirm = { enabled = true },
          ahXShortcuts = { enabled = true },
          ahSearchShortcuts = { enabled = true },
          ahSellPlace = { enabled = true },
          minimapButton = { enabled = true, angle = 155 }, -- spec 037
          flightList = { enabled = true }, -- spec 039
          buffThanks = { who = "off", delay = "2" }, -- specs 040 and 046
          whatsNew = { enabled = true }, -- spec 041: no `seen`, as after an update
          stickScroll = { enabled = true, windows = { AuctionHouse = true, Communities = true } },
          -- Defaults from spec 006 T4, spec 008 T2, spec 022 T1, spec 023 T1, spec 028 T1, spec 029 T1 and spec 034 T4.
          rings = { enabled = true, style = "ring" },
          -- Spec 026 T1: flick on by default. F3: the CVar is only turned on while a ring is open, so
          -- nothing is saved at login.
          ringFlick = true, ringFlyoutHints = true }, saved) -- spec 043
      end)

      it("saved false values survive a reload, and the saved tables are kept (not replaced)", function()
        local windows = { AuctionHouse = false, Communities = true }
        local tabSwitch = { enabled = false, windows = windows }
        local loaded = wow.LoadAndInit({ savedVariables = {
          SofaboundDB = { schemaVersion = 1, tabSwitch = tabSwitch } } })
        assert.equal(tabSwitch, loaded.db.tabSwitch)
        assert.equal(windows, loaded.db.tabSwitch.windows)
        assert.same({ enabled = false, windows = { AuctionHouse = false, Communities = true, Options = true } },
          tabSwitch)
        assert.is_false(loaded.TabSwitch.IsEnabled())
        assert.is_false(loaded.TabSwitch.IsWindowEnabled("Communities"))
        tabSwitch.enabled = true
        assert.is_false(loaded.TabSwitch.IsWindowEnabled("AuctionHouse"))
        assert.is_true(loaded.TabSwitch.IsWindowEnabled("Communities"))
      end)

      it("a save from before Options gets it on; a saved false is kept (spec 047 AC7)", function()
        local windows = { AuctionHouse = true, Communities = false }
        local db = { schemaVersion = 1, tabSwitch = { enabled = true, windows = windows } }
        wow.LoadAndInit({ savedVariables = { SofaboundDB = db } })
        assert.same({ AuctionHouse = true, Communities = false, Options = true }, windows)
        windows.Options = false
        local loaded = wow.LoadAndInit({ savedVariables = { SofaboundDB = db } })
        assert.same({ AuctionHouse = true, Communities = false, Options = false }, windows)
        assert.is_false(loaded.TabSwitch.IsWindowEnabled("Options"))
      end)

      it("corrupted values are replaced with defaults", function()
        local ALL_ON = { AuctionHouse = true, Communities = true, Options = true }
        local loaded = wow.LoadAndInit({ savedVariables = { SofaboundDB = { schemaVersion = 1, tabSwitch = "x" } } })
        assert.same({ enabled = true, windows = ALL_ON }, loaded.db.tabSwitch)

        loaded = wow.LoadAndInit({ savedVariables = { SofaboundDB = { schemaVersion = 1,
          tabSwitch = { enabled = "yes", windows = 5 } } } })
        assert.same({ enabled = true, windows = ALL_ON }, loaded.db.tabSwitch)

        loaded = wow.LoadAndInit({ savedVariables = { SofaboundDB = { schemaVersion = 1,
          tabSwitch = { enabled = true, windows = { AuctionHouse = "off", Communities = false } } } } })
        assert.same({ enabled = true, windows = { AuctionHouse = true, Communities = false, Options = true } },
          loaded.db.tabSwitch)
      end)
    end)

    describe("read API", function()
      it("everything reads on before SavedVariables load", function()
        assert.is_nil(ns.db)
        assert.is_true(ns.TabSwitch.IsEnabled())
        assert.is_true(ns.TabSwitch.IsWindowEnabled("AuctionHouse"))
        assert.is_true(ns.TabSwitch.IsWindowEnabled("Unknown"))
      end)

      it("IsWindowEnabled follows the master and the window's own value; no value is on", function()
        Init()
        assert.is_true(ns.TabSwitch.IsWindowEnabled("Unknown"))
        Settings().windows.AuctionHouse = false
        assert.is_false(ns.TabSwitch.IsWindowEnabled("AuctionHouse"))
        assert.is_true(ns.TabSwitch.IsWindowEnabled("Communities"))
        Settings().enabled = false
        assert.is_false(ns.TabSwitch.IsEnabled())
        assert.is_false(ns.TabSwitch.IsWindowEnabled("Communities"))
        assert.is_false(ns.TabSwitch.IsWindowEnabled("Unknown"))
        assert.equal(false, Settings().windows.AuctionHouse)
        assert.equal(true, Settings().windows.Communities)
      end)

      it("reads ns.db at call time (no cached table) and makes no calls", function()
        Init()
        ns.db.tabSwitch = { enabled = false, windows = {} }
        assert.is_false(ns.TabSwitch.IsEnabled())
        ns.db.tabSwitch = "broken"
        assert.is_true(ns.TabSwitch.IsEnabled())
        assert.is_true(ns.TabSwitch.IsWindowEnabled("AuctionHouse"))
        ns.db.tabSwitch = { enabled = true, windows = 5 }
        assert.is_true(ns.TabSwitch.IsWindowEnabled("AuctionHouse"))
        assert.same({}, wow.overrideCalls)
        assert.same({}, wow.blocked)
      end)

      it("GetWindows lists key and displayName in registration order, as a copy", function()
        Register(ns, Entry("Win", "FakeWin"))
        local list = ns.TabSwitch.GetWindows()
        assert.same({
          { key = "AuctionHouse", displayName = "Auction House" },
          { key = "Communities", displayName = "Communities" },
          { key = "Options", displayName = "Options" },
          { key = "Win", displayName = "Fake Win" },
        }, list)
        list[1].key = "Changed"
        list[2] = nil
        assert.same({
          { key = "AuctionHouse", displayName = "Auction House" },
          { key = "Communities", displayName = "Communities" },
          { key = "Options", displayName = "Options" },
          { key = "Win", displayName = "Fake Win" },
        }, ns.TabSwitch.GetWindows())
        assert.not_equal(list, ns.TabSwitch.GetWindows())
      end)

      it("RegisterWindow requires a non-empty string displayName", function()
        local R = ns.TabSwitch.RegisterWindow
        assert.has_error(function() R(Entry("A", "X", { displayName = false })) end)
        local entry = Entry("A", "X")
        entry.displayName = nil
        assert.has_error(function() R(entry) end)
        assert.has_error(function() R(Entry("A", "X", { displayName = "" })) end)
        assert.has_error(function() R(Entry("A", "X", { displayName = 5 })) end)
        assert.is_nil(ns.DB_DEFAULTS.tabSwitch.windows.A)
        R(Entry("A", "X", { displayName = "A window" }))
        assert.is_true(ns.DB_DEFAULTS.tabSwitch.windows.A)
      end)
    end)

    describe("master switch (AC3)", function()
      it("off unbinds and hides a focused window at once; focus and presses then do nothing", function()
        TwoWindows()
        wow.SetGamepadFocus(fcm, true)
        AssertBoundTo("Fcm")
        Settings().enabled = false
        ns.TabSwitch.SettingsChanged()
        AssertUnbound()
        assert.is_false(IsShowing("Fcm"))
        assert.is_false(wow.PressBumper("RIGHT"))
        local sets = SetCount()
        wow.SetGamepadFocus(meth, true)
        wow.SetGamepadFocus(fcm, true)
        _G.EventRegistry:TriggerEvent("Gamepad.RefreshFrameFocus")
        assert.equal(sets, SetCount())
        AssertUnbound()
        assert.is_false(IsShowing("Fcm"))
        assert.is_false(IsShowing("Meth"))
        assert.is_false(wow.PressBumper("RIGHT"))
        assert.equal(1, fcm.selectedTab)
        assert.same({ enabled = false, windows = { AuctionHouse = true, Communities = true, Options = true,
          Fcm = true, Meth = true } }, Settings())
        AssertNothingBlocked()
      end)

      it("on again: each window follows its own value", function()
        TwoWindows()
        Settings().enabled = false
        ns.TabSwitch.SettingsChanged()
        Settings().windows.Fcm = false
        wow.SetGamepadFocus(fcm, true)
        Settings().enabled = true
        ns.TabSwitch.SettingsChanged()
        AssertUnbound()
        assert.is_false(IsShowing("Fcm"))
        wow.SetGamepadFocus(meth, true)
        AssertBoundTo("Meth")
        assert.is_true(wow.PressBumper("RIGHT"))
        assert.equal(2, meth.selectedTab)
        AssertNothingBlocked()
      end)
    end)

    describe("per-window switch (AC4)", function()
      it("one window off: it binds and shows nothing, the other still works; then the reverse", function()
        TwoWindows()
        Settings().windows.Fcm = false
        ns.TabSwitch.SettingsChanged()
        wow.SetGamepadFocus(fcm, true)
        AssertUnbound()
        assert.is_false(IsShowing("Fcm"))
        wow.SetGamepadFocus(meth, true)
        AssertBoundTo("Meth")
        wow.PressBumper("RIGHT")
        assert.equal(2, meth.selectedTab)

        wow.SetGamepadFocus(nil, false)
        Settings().windows.Fcm, Settings().windows.Meth = true, false
        ns.TabSwitch.SettingsChanged()
        wow.SetGamepadFocus(meth, true)
        AssertUnbound()
        assert.is_false(IsShowing("Meth"))
        wow.SetGamepadFocus(fcm, true)
        AssertBoundTo("Fcm")
        wow.PressBumper("RIGHT")
        assert.equal(2, fcm.selectedTab)
        assert.equal(0, fcm.insecureClicks + meth.insecureClicks)
        AssertNothingBlocked()
      end)
    end)

    describe("immediate apply (AC5)", function()
      for _, kind in ipairs({ "Fcm", "Meth" }) do
        it("a focused " .. kind .. " window turned off unbinds and hides; back on binds, shows and sets targets",
          function()
            TwoWindows()
            local window = kind == "Fcm" and fcm or meth
            wow.SetGamepadFocus(window, true)
            AssertBoundTo(kind)
            Settings().windows[kind] = false
            ns.TabSwitch.SettingsChanged()
            AssertUnbound()
            assert.is_false(IsShowing(kind))
            assert.is_false(wow.PressBumper("RIGHT"))

            -- The targets are cleared by hand to prove they're set again on re-enable.
            LeftClick(kind):SetAttribute("clickbutton", nil)
            RightClick(kind):SetAttribute("clickbutton", nil)
            Settings().windows[kind] = true
            ns.TabSwitch.SettingsChanged()
            AssertBoundTo(kind)
            assert.is_true(IsShowing(kind))
            assert.is_true(Left(kind):IsShown())
            assert.is_true(Right(kind):IsShown())
            assert.is_nil(LeftClick(kind):GetAttribute("clickbutton"))
            assert.equal(window.Tabs[2], RightClick(kind):GetAttribute("clickbutton"))
            wow.PressBumper("RIGHT")
            assert.equal(2, window.selectedTab)
            assert.equal(0, window.insecureClicks)
            AssertNothingBlocked()
          end)
      end

      it("the master off and on works the same for a focused window", function()
        TwoWindows()
        wow.SetGamepadFocus(meth, true)
        Settings().enabled = false
        ns.TabSwitch.SettingsChanged()
        AssertUnbound()
        assert.is_false(IsShowing("Meth"))
        Settings().enabled = true
        ns.TabSwitch.SettingsChanged()
        AssertBoundTo("Meth")
        assert.is_true(IsShowing("Meth"))
      end)

      it("an off window is never refreshed: no icon change, no click target update, no poll", function()
        local refresh
        local window = MakeWindow("FakeWin", 3)
        Register(ns, Entry("Win", "FakeWin", { onSetup = function(_, fn) refresh = fn end }))
        Init()
        Settings().windows.Win = false
        ns.TabSwitch.SettingsChanged()
        wow.SetGamepadFocus(window, true)
        refresh()
        -- Never anchored (Refresh anchors before showing) and the container stays hidden.
        assert.is_nil(Left("Win"):GetPoint(1))
        assert.is_nil(Right("Win"):GetPoint(1))
        assert.is_false(Container("Win"):IsShown())
        assert.is_nil(LeftClick("Win"):GetAttribute("clickbutton"))
        assert.is_nil(RightClick("Win"):GetAttribute("clickbutton"))
        wow.AdvanceTime(1)
        assert.is_nil(RightClick("Win"):GetAttribute("clickbutton"))
        assert.equal(0, SetCount())
      end)
    end)

    describe("combat (AC6)", function()
      it("a change in combat makes no call; PLAYER_REGEN_ENABLED catches up", function()
        TwoWindows()
        wow.SetGamepadFocus(fcm, true)
        AssertBoundTo("Fcm")
        EnterCombat()
        local mark = #wow.overrideCalls
        Settings().windows.Fcm = false
        ns.TabSwitch.SettingsChanged()
        Settings().windows.Fcm = true
        ns.TabSwitch.SettingsChanged()
        Settings().enabled = false
        ns.TabSwitch.SettingsChanged()
        assert.equal(mark, #wow.overrideCalls)
        assert.same({}, wow.blocked)
        LeaveCombat()
        AssertUnbound()
        assert.is_false(IsShowing("Fcm"))

        EnterCombat()
        Settings().enabled = true
        ns.TabSwitch.SettingsChanged()
        AssertUnbound()
        LeaveCombat()
        AssertBoundTo("Fcm")
        assert.is_true(IsShowing("Fcm"))
        AssertNothingBlocked()
      end)

      it("SettingsChanged re-reads the controller manager's focus", function()
        TwoWindows()
        wow.SetGamepadFocus(fcm, true)
        AssertBoundTo("Fcm")
        wow.ClearGamepadFocusState() -- focus gone without an event
        ns.TabSwitch.SettingsChanged()
        AssertUnbound()
      end)

      it("lockdown without the combat event also defers", function()
        TwoWindows()
        wow.SetGamepadFocus(fcm, true)
        wow.inCombat = true
        local mark = #wow.overrideCalls
        Settings().enabled = false
        ns.TabSwitch.SettingsChanged()
        assert.equal(mark, #wow.overrideCalls)
        assert.same({}, wow.blocked)
        wow.inCombat = false
        ns.TabSwitch.SettingsChanged()
        AssertUnbound()
      end)
    end)

    describe("edge cases", function()
      it("SettingsChanged before init or with nothing set up doesn't error", function()
        assert.has_no.errors(function() ns.TabSwitch.SettingsChanged() end)
        Init()
        assert.has_no.errors(function() ns.TabSwitch.SettingsChanged() end)
        assert.same({}, wow.overrideCalls)
      end)

      it("a window skipped at setup can be toggled with no error (AC9)", function()
        Register(ns, Entry("Bad", "NoSuchFrame"))
        Init()
        assert.equal("skipped", ns.TabSwitch.GetStatus("Bad"))
        assert.has_no.errors(function()
          Settings().windows.Bad = false
          ns.TabSwitch.SettingsChanged()
          Settings().windows.Bad = true
          ns.TabSwitch.SettingsChanged()
        end)
        assert.same({}, wow.overrideCalls)
        assert.same({}, wow.chat)
      end)

      it("a window whose addon loads after the change sets up following the saved value", function()
        Register(ns, Entry("Win", "FakeWin"))
        wow.loadedAddOns.Blizzard_FakeWin = nil
        Init()
        Settings().windows.Win = false
        ns.TabSwitch.SettingsChanged()
        local window = MakeWindow("FakeWin", 3)
        wow.SetGamepadFocus(window, true)
        wow.loadedAddOns.Blizzard_FakeWin = true
        wow.FireEvent("ADDON_LOADED", "Blizzard_FakeWin")
        assert.equal("done", ns.TabSwitch.GetStatus("Win"))
        AssertUnbound()
        assert.is_false(IsShowing("Win"))
        Settings().windows.Win = true
        ns.TabSwitch.SettingsChanged()
        AssertBoundTo("Win")
      end)

      it("never replaces the saved tabSwitch or windows tables", function()
        TwoWindows()
        local tabSwitch, windows = Settings(), Settings().windows
        wow.SetGamepadFocus(fcm, true)
        Settings().enabled = false
        ns.TabSwitch.SettingsChanged()
        EnterCombat()
        LeaveCombat()
        Settings().enabled = true
        ns.TabSwitch.SettingsChanged()
        assert.equal(tabSwitch, ns.db.tabSwitch)
        assert.equal(windows, ns.db.tabSwitch.windows)
        assert.equal(_G.SofaboundDB.tabSwitch, tabSwitch)
      end)
    end)
  end)
  describe("pauses (spec 006 T2)", function()
    local function MakeMethodsWindow(name, count)
      local window = MakeWindow(name, count)
      window.FocusGamepad = function() end
      window.UnfocusGamepad = function() end
      return window
    end

    local function Kinds(from)
      local kinds = {}
      for i = from, #wow.overrideCalls do kinds[#kinds + 1] = wow.overrideCalls[i].kind end
      return kinds
    end

    local fcm, meth
    local function TwoWindows()
      fcm = MakeWindow("FakeFcm", 3)
      meth = MakeMethodsWindow("FakeMeth", 3)
      Register(ns, Entry("Fcm", "FakeFcm"))
      Register(ns, Entry("Meth", "FakeMeth", { focus = "methods" }))
      wow.SetInputStyle("Gamepad")
      Init()
    end

    describe("SetPaused / IsPaused", function()
      it("rejects a non-string key or source and records nothing", function()
        local S = ns.TabSwitch.SetPaused
        assert.has_error(function() S(nil, "X", true) end)
        assert.has_error(function() S(5, "X", true) end)
        assert.has_error(function() S("Win", nil, true) end)
        assert.has_error(function() S("Win", {}, true) end)
        assert.is_false(ns.TabSwitch.IsPaused("Win"))
        assert.is_false(ns.TabSwitch.IsPaused(5))
      end)

      it("a key is paused while any source pauses it", function()
        local S, P = ns.TabSwitch.SetPaused, ns.TabSwitch.IsPaused
        assert.is_false(P("Win"))
        S("Win", "A", true)
        assert.is_true(P("Win"))
        S("Win", "B", true)
        S("Win", "A", false)
        assert.is_true(P("Win"))
        S("Win", "A", false) -- clearing twice is harmless
        assert.is_true(P("Win"))
        S("Win", "B", false)
        assert.is_false(P("Win"))
        S("Win", "C", false) -- unpausing a key that was never paused
        assert.is_false(P("Win"))
        assert.is_false(P("Other"))
      end)

      it("works before init and before any setup, with no calls", function()
        assert.has_no.errors(function()
          ns.TabSwitch.SetPaused("AuctionHouse", "X", true)
          ns.TabSwitch.SetPaused("AuctionHouse", "X", false)
        end)
        assert.same({}, wow.overrideCalls)
        assert.same({}, wow.blocked)
      end)
    end)

    describe("the gate (AC6)", function()
      it("pausing a focused, bound window unbinds and hides it; unpausing rebinds with no focus event", function()
        local window = MakeWindow("FakeWin", 3)
        Register(ns, Entry("Win", "FakeWin"))
        Init()
        wow.SetGamepadFocus(window, true)
        AssertBoundTo("Win")
        ns.TabSwitch.SetPaused("Win", "X", true)
        AssertUnbound()
        assert.is_false(IsShowing("Win"))
        assert.is_false(wow.PressBumper("RIGHT"))
        assert.same({}, window.clicks)

        LeftClick("Win"):SetAttribute("clickbutton", nil)
        RightClick("Win"):SetAttribute("clickbutton", nil)
        ns.TabSwitch.SetPaused("Win", "X", false)
        AssertBoundTo("Win")
        assert.is_true(IsShowing("Win"))
        assert.is_true(Left("Win"):IsShown())
        assert.is_true(Right("Win"):IsShown())
        assert.equal(window.Tabs[2], RightClick("Win"):GetAttribute("clickbutton"))
        assert.is_true(wow.PressBumper("RIGHT"))
        assert.equal(2, window.selectedTab)
        assert.equal(0, window.insecureClicks)
        AssertNothingBlocked()
      end)

      it("with two sources the window stays paused until both clear", function()
        local window = MakeWindow("FakeWin", 3)
        Register(ns, Entry("Win", "FakeWin"))
        Init()
        wow.SetGamepadFocus(window, true)
        ns.TabSwitch.SetPaused("Win", "A", true)
        ns.TabSwitch.SetPaused("Win", "B", true)
        ns.TabSwitch.SetPaused("Win", "A", false)
        AssertUnbound()
        assert.is_false(IsShowing("Win"))
        assert.is_false(wow.PressBumper("RIGHT"))
        ns.TabSwitch.SetPaused("Win", "B", false)
        AssertBoundTo("Win")
        assert.is_true(IsShowing("Win"))
      end)

      it("focus and settings events while paused bind and show nothing, and focus is still tracked", function()
        TwoWindows()
        ns.TabSwitch.SetPaused("Fcm", "X", true)
        local mark = #wow.overrideCalls + 1
        wow.SetGamepadFocus(fcm, true)
        _G.EventRegistry:TriggerEvent("Gamepad.RefreshFrameFocus")
        ns.TabSwitch.SettingsChanged()
        wow.FireEvent("INPUT_DEVICE_INTERFACE_TRANSITION", 1, 0)
        EnterCombat()
        LeaveCombat()
        assert.same({}, Kinds(mark))
        AssertUnbound()
        assert.is_false(IsShowing("Fcm"))
        ns.TabSwitch.SetPaused("Fcm", "X", false)
        AssertBoundTo("Fcm")
        AssertNothingBlocked()
      end)

      it("a paused window is never refreshed: no anchoring, no click targets, no poll", function()
        local refresh
        local window = MakeWindow("FakeWin", 3)
        Register(ns, Entry("Win", "FakeWin", { onSetup = function(_, fn) refresh = fn end }))
        Init()
        ns.TabSwitch.SetPaused("Win", "X", true)
        wow.SetGamepadFocus(window, true)
        refresh()
        wow.AdvanceTime(1)
        assert.is_nil(Left("Win"):GetPoint(1))
        assert.is_nil(Right("Win"):GetPoint(1))
        assert.is_false(Container("Win"):IsShown())
        assert.is_nil(LeftClick("Win"):GetAttribute("clickbutton"))
        assert.is_nil(RightClick("Win"):GetAttribute("clickbutton"))
        assert.same({}, Kinds(1))
      end)

      it("a paused window doesn't affect another: the other binds, presses and moves on", function()
        TwoWindows()
        ns.TabSwitch.SetPaused("Fcm", "X", true)
        wow.SetGamepadFocus(meth, true)
        AssertBoundTo("Meth")
        assert.is_true(wow.PressBumper("RIGHT"))
        assert.equal(2, meth.selectedTab)
        assert.equal(1, fcm.selectedTab)
        -- Pausing while another window is bound leaves that window bound.
        ns.TabSwitch.SetPaused("Fcm", "Y", true)
        AssertBoundTo("Meth")
        assert.is_true(IsShowing("Meth"))
        ns.TabSwitch.SetPaused("Fcm", "X", false)
        ns.TabSwitch.SetPaused("Fcm", "Y", false)
        AssertBoundTo("Meth")
        AssertNothingBlocked()
      end)

      it("pausing an unfocused window makes no binding change", function()
        local window = MakeWindow("FakeWin", 3)
        Register(ns, Entry("Win", "FakeWin"))
        Init()
        ns.TabSwitch.SetPaused("Win", "X", true)
        ns.TabSwitch.SetPaused("Win", "X", false)
        assert.same({}, Kinds(1))
        assert.is_false(IsShowing("Win"))
        wow.SetGamepadFocus(window, true)
        AssertBoundTo("Win")
      end)
    end)

    describe("combat (AC7)", function()
      it("SetPaused in combat makes no call; PLAYER_REGEN_ENABLED applies the pause", function()
        local window = MakeWindow("FakeWin", 3)
        Register(ns, Entry("Win", "FakeWin"))
        Init()
        wow.SetGamepadFocus(window, true)
        AssertBoundTo("Win")
        EnterCombat()
        local mark = #wow.overrideCalls
        ns.TabSwitch.SetPaused("Win", "X", true)
        assert.equal(mark, #wow.overrideCalls)
        assert.same({}, wow.blocked)
        assert.is_true(ns.TabSwitch.IsPaused("Win"))
        LeaveCombat()
        AssertUnbound()
        assert.is_false(IsShowing("Win"))

        EnterCombat()
        mark = #wow.overrideCalls
        ns.TabSwitch.SetPaused("Win", "X", false)
        assert.equal(mark, #wow.overrideCalls)
        assert.same({}, wow.blocked)
        LeaveCombat()
        AssertBoundTo("Win")
        assert.is_true(IsShowing("Win"))
        AssertNothingBlocked()
      end)

      it("pause and unpause within one combat leaves the window bound after combat", function()
        local window = MakeWindow("FakeWin", 3)
        Register(ns, Entry("Win", "FakeWin"))
        Init()
        wow.SetGamepadFocus(window, true)
        EnterCombat()
        ns.TabSwitch.SetPaused("Win", "X", true)
        ns.TabSwitch.SetPaused("Win", "X", false)
        LeaveCombat()
        AssertBoundTo("Win")
        AssertNothingBlocked()
      end)

      it("lockdown without the combat event also defers", function()
        local window = MakeWindow("FakeWin", 3)
        Register(ns, Entry("Win", "FakeWin"))
        Init()
        wow.SetGamepadFocus(window, true)
        wow.inCombat = true
        local mark = #wow.overrideCalls
        ns.TabSwitch.SetPaused("Win", "X", true)
        assert.equal(mark, #wow.overrideCalls)
        assert.same({}, wow.blocked)
        LeaveCombat()
        AssertUnbound()
        AssertNothingBlocked()
      end)
    end)

    describe("skipped and unknown keys (AC10)", function()
      it("pausing a skipped or unknown key raises nothing and other windows keep working", function()
        local healthy = MakeWindow("FakeHealthy", 3)
        Register(ns, Entry("Bad", "NoSuchFrame"))
        Register(ns, Entry("Healthy", "FakeHealthy"))
        Init()
        assert.equal("skipped", ns.TabSwitch.GetStatus("Bad"))
        assert.has_no.errors(function()
          ns.TabSwitch.SetPaused("Bad", "X", true)
          ns.TabSwitch.SetPaused("Nope", "X", true)
          ns.TabSwitch.SetPaused("AuctionHouse", "X", true) -- registered, its addon never loaded
        end)
        wow.SetGamepadFocus(healthy, true)
        AssertBoundTo("Healthy")
        assert.is_true(wow.PressBumper("RIGHT"))
        assert.equal(2, healthy.selectedTab)
        assert.has_no.errors(function()
          ns.TabSwitch.SetPaused("Bad", "X", false)
          ns.TabSwitch.SetPaused("Nope", "X", false)
          ns.TabSwitch.SetPaused("AuctionHouse", "X", false)
        end)
        AssertBoundTo("Healthy")
        assert.same({}, wow.chat)
      end)

      it("a pause set before the window sets up applies when it does", function()
        Register(ns, Entry("Win", "FakeWin"))
        wow.loadedAddOns.Blizzard_FakeWin = nil
        Init()
        ns.TabSwitch.SetPaused("Win", "X", true)
        local window = MakeWindow("FakeWin", 3)
        wow.SetGamepadFocus(window, true)
        wow.loadedAddOns.Blizzard_FakeWin = true
        wow.FireEvent("ADDON_LOADED", "Blizzard_FakeWin")
        assert.equal("done", ns.TabSwitch.GetStatus("Win"))
        AssertUnbound()
        assert.is_false(IsShowing("Win"))
        ns.TabSwitch.SetPaused("Win", "X", false)
        AssertBoundTo("Win")
      end)
    end)

    describe("IsControllerFocused", function()
      it("false before setup, for an unknown key, for a skipped entry and in Mkb style", function()
        local window = MakeWindow("FakeWin", 3)
        Register(ns, Entry("Win", "FakeWin"))
        Register(ns, Entry("Bad", "NoSuchFrame"))
        wow.SetInputStyle("Gamepad")
        assert.is_false(ns.TabSwitch.IsControllerFocused("Win")) -- before init
        Init()
        wow.SetGamepadFocus(window, true)
        assert.is_true(ns.TabSwitch.IsControllerFocused("Win"))
        assert.is_false(ns.TabSwitch.IsControllerFocused("Nope"))
        assert.is_false(ns.TabSwitch.IsControllerFocused(nil))
        assert.is_false(ns.TabSwitch.IsControllerFocused("Bad"))
        assert.is_false(ns.TabSwitch.IsControllerFocused("AuctionHouse")) -- addon never loaded
        wow.SetInputStyle("Mkb")
        assert.is_false(ns.TabSwitch.IsControllerFocused("Win"))
      end)

      it("false without the input style API", function()
        local window = MakeWindow("FakeWin", 3)
        Register(ns, Entry("Win", "FakeWin"))
        Init()
        wow.SetGamepadFocus(window, true)
        _G.C_InputInterfaceStyle = nil
        assert.is_false(ns.TabSwitch.IsControllerFocused("Win"))
      end)

      it("fcm entries follow the manager live, without any event", function()
        local window = MakeWindow("FakeWin", 3)
        local other = MakeWindow("FakeOther", 3)
        Register(ns, Entry("Win", "FakeWin"))
        wow.SetInputStyle("Gamepad")
        Init()
        assert.is_false(ns.TabSwitch.IsControllerFocused("Win"))
        local manager = _G.GamepadMode.FrameControlsManager
        manager.focusedFrame, manager.isUIFocused = window, true
        assert.is_true(ns.TabSwitch.IsControllerFocused("Win"))
        manager.isUIFocused = false
        assert.is_false(ns.TabSwitch.IsControllerFocused("Win"))
        manager.isUIFocused = true
        manager.focusedFrame = other
        assert.is_false(ns.TabSwitch.IsControllerFocused("Win"))
        manager.focusedFrame = window
        assert.is_true(ns.TabSwitch.IsControllerFocused("Win"))
        wow.ClearGamepadFocusState()
        assert.is_false(ns.TabSwitch.IsControllerFocused("Win"))
        -- A pure read: no binding was made by any of this.
        assert.same({}, wow.overrideCalls)
      end)

      it("methods entries follow FocusGamepad / UnfocusGamepad", function()
        local window = MakeMethodsWindow("FakeMeth", 3)
        Register(ns, Entry("Meth", "FakeMeth", { focus = "methods" }))
        wow.SetInputStyle("Gamepad")
        Init()
        assert.is_false(ns.TabSwitch.IsControllerFocused("Meth"))
        window:FocusGamepad()
        assert.is_true(ns.TabSwitch.IsControllerFocused("Meth"))
        window:UnfocusGamepad()
        assert.is_false(ns.TabSwitch.IsControllerFocused("Meth"))
        wow.SetGamepadFocus(window, true)
        assert.is_true(ns.TabSwitch.IsControllerFocused("Meth"))
        wow.SetGamepadFocus(nil, false)
        assert.is_false(ns.TabSwitch.IsControllerFocused("Meth"))
      end)

      it("stays true with the window disabled in settings or paused", function()
        TwoWindows()
        wow.SetGamepadFocus(fcm, true)
        ns.db.tabSwitch.windows.Fcm = false
        ns.TabSwitch.SettingsChanged()
        assert.is_true(ns.TabSwitch.IsControllerFocused("Fcm"))
        ns.db.tabSwitch.windows.Fcm = true
        ns.db.tabSwitch.enabled = false
        ns.TabSwitch.SettingsChanged()
        assert.is_true(ns.TabSwitch.IsControllerFocused("Fcm"))
        ns.db.tabSwitch.enabled = true
        ns.TabSwitch.SettingsChanged()
        ns.TabSwitch.SetPaused("Fcm", "X", true)
        assert.is_true(ns.TabSwitch.IsControllerFocused("Fcm"))
        AssertUnbound()

        meth:FocusGamepad()
        ns.TabSwitch.SetPaused("Meth", "X", true)
        assert.is_true(ns.TabSwitch.IsControllerFocused("Meth"))
        ns.db.tabSwitch.windows.Meth = false
        assert.is_true(ns.TabSwitch.IsControllerFocused("Meth"))
      end)

      it("makes no writes: bindings, icons and focus state are untouched", function()
        TwoWindows()
        wow.SetGamepadFocus(fcm, true)
        AssertBoundTo("Fcm")
        local mark = #wow.overrideCalls
        local writes = 0
        for _, button in ipairs({ LeftClick("Fcm"), RightClick("Fcm") }) do
          local real = button.SetAttribute
          button.SetAttribute = function(...) writes = writes + 1 return real(...) end
        end
        wow.ClearGamepadFocusState() -- focus gone without an event
        assert.is_false(ns.TabSwitch.IsControllerFocused("Fcm"))
        assert.is_false(ns.TabSwitch.IsControllerFocused("Meth"))
        assert.equal(mark, #wow.overrideCalls)
        assert.equal(0, writes)
        AssertBoundTo("Fcm") -- the cached focus still drives TabSwitch until an event arrives
        assert.is_true(IsShowing("Fcm"))
      end)
    end)
  end)
end)
