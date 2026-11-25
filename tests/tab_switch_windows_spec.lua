-- The supported-windows entries in TabSwitchWindows.lua (spec 004 T3+). Each window is a small
-- fake of the Blizzard frame, shaped like Forever's (names and behaviour checked against the
-- exported UI code, which isn't copied). wow.InstallGamepadUI() is used only for the focus
-- fakes; its return value (whether the export loaded) gates nothing here.
local wow = require("tests.wow_stubs")

local PREFIX = "CouchcraftTabIndicators_"

local function Container(key) return _G[PREFIX .. key] end
local function Left(key) return _G[PREFIX .. key .. "Left"] end
local function Right(key) return _G[PREFIX .. key .. "Right"] end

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

--- key -> bound button name over every owner, plus the number of owners with bindings.
local function Bound()
  local result, owners = {}, 0
  for _, bindings in pairs(wow.overrideBindings) do
    owners = owners + 1
    for key, binding in pairs(bindings) do result[key] = binding.button end
  end
  return result, owners
end

local function AssertBoundTo(key)
  local bound, owners = Bound()
  assert.equal(1, owners)
  assert.equal(PREFIX .. key .. "Left", bound.PADLSHOULDER)
  assert.equal(PREFIX .. key .. "Right", bound.PADRSHOULDER)
end

local function AssertUnbound()
  assert.same({}, (Bound()))
end

--- AC14: Blizzard's tab component and binding groups are never used, nothing blocked.
local function AssertNoBlizzardComponent()
  assert.same({}, wow.bindingCalls)
  assert.equal(0, wow.bindingGroupsCreated)
  assert.same({}, wow.blocked)
  for _, frame in ipairs(wow.frames) do
    assert.not_equal("GamepadTabIndicatorsTemplate", frame.template)
  end
end

--- Text-fallback look of an icon button: true when it's greyed (its direction is at an end).
local function IsGreyed(button)
  return button.label.textColor[1] == 0.5
end

---------------------------------------------------------------------------
-- Fake AuctionHouseFrame
---------------------------------------------------------------------------
-- Shaped like Forever's: three PanelTemplates Button tabs in .Tabs (Buy, Sell, Auctions) with no
-- IDs (GetID() is 0, as the tabs set none), selection kept as the index in frame.selectedTab, the
-- selected tab disabled and the others enabled (as PanelTemplates does), and each tab's OnClick
-- switching the display mode. OnShow reopens on Buy.
local MODES = { "Buy", "ItemSell", "Auctions" }

local function MakeAuctionHouse()
  local frame = _G.CreateFrame("Frame", "AuctionHouseFrame", _G.UIParent)
  frame.Tabs = {}
  frame.clicks = {}
  function frame:SetDisplayMode(mode)
    self.displayMode = mode
    for i, tabMode in ipairs(MODES) do
      if tabMode == mode then self.selectedTab = i end
    end
    for i, tab in ipairs(self.Tabs) do
      if i == self.selectedTab then tab:Disable() else tab:Enable() end
    end
  end
  function frame:GetDisplayMode() return self.displayMode end
  for i, mode in ipairs(MODES) do
    local tab = _G.CreateFrame("Button", nil, frame)
    tab.displayMode = mode
    tab:SetScript("OnClick", function(self)
      frame.clicks[#frame.clicks + 1] = i
      frame:SetDisplayMode(self.displayMode)
    end)
    frame.Tabs[i] = tab
  end
  frame:SetScript("OnShow", function(self) self:SetDisplayMode("Buy") end)
  frame:SetDisplayMode("Buy")
  return frame
end

--- Every field of `object`, shallow.
local function Fields(object)
  local copy = {}
  for k, v in pairs(object) do copy[k] = v end
  return copy
end

--- A snapshot of everything Couchcraft must not change on the AH: the window's and each tab's
--  fields (methods included) and their script handlers.
local function SnapshotAuctionHouse(frame)
  local snap = { window = Fields(frame), scripts = Fields(frame.scripts), tabs = {} }
  for i, tab in ipairs(frame.Tabs) do
    snap.tabs[i] = { fields = Fields(tab), scripts = Fields(tab.scripts) }
  end
  return snap
end

-- Fields the fake itself changes as tabs switch and the window shows/hides; the stub's own
-- bookkeeping of children is updated when Couchcraft parents its container to the window.
local AH_STATE = { selectedTab = true, displayMode = true, shown = true, enabled = true, children = true }

local function AssertFieldsUnchanged(before, after, what)
  for k, v in pairs(after) do
    if not AH_STATE[k] then
      assert.equal(before[k], v, what .. "." .. tostring(k) .. " was added or changed")
    end
  end
  for k in pairs(before) do
    if not AH_STATE[k] then assert.is_not_nil(after[k], what .. "." .. tostring(k) .. " was removed") end
  end
end

local function EnterCombat()
  wow.FireEvent("PLAYER_REGEN_DISABLED")
  wow.inCombat = true
end

local function LeaveCombat()
  wow.inCombat = false
  wow.FireEvent("PLAYER_REGEN_ENABLED")
end

describe("TabSwitchWindows", function()
  local ns

  before_each(function()
    ns = wow.LoadAddon()
    wow.InstallGamepadUI()
    wow.SetInputStyle("Gamepad")
  end)

  it("loads in TOC order after TabSwitch", function()
    local pos = {}
    for i, f in ipairs(wow.TocFiles()) do pos[f] = i end
    assert.is_number(pos["TabSwitchWindows.lua"])
    assert.is_true(pos["TabSwitchWindows.lua"] > pos["TabSwitch.lua"])
  end)

  describe("Auction House (T3)", function()
    local ah

    --- Couchcraft initialized, then Blizzard_AuctionHouseUI loads (it's load-on-demand).
    local function LoadAuctionHouse()
      wow.FireEvent("ADDON_LOADED", wow.ADDON_NAME)
      ah = MakeAuctionHouse()
      wow.loadedAddOns.Blizzard_AuctionHouseUI = true
      wow.FireEvent("ADDON_LOADED", "Blizzard_AuctionHouseUI")
    end

    local function Focus()
      wow.SetGamepadFocus(ah, true)
    end

    it("is not set up before Blizzard_AuctionHouseUI loads", function()
      wow.FireEvent("ADDON_LOADED", wow.ADDON_NAME)
      assert.is_nil(ns.TabSwitch.GetStatus("AuctionHouse"))
      assert.is_nil(Container("AuctionHouse"))
    end)

    it("sets up on ADDON_LOADED with hidden icons and no bindings", function()
      LoadAuctionHouse()
      assert.equal("done", ns.TabSwitch.GetStatus("AuctionHouse"))
      assert.equal(ah, Container("AuctionHouse"):GetParent())
      assert.is_false(IsShowing("AuctionHouse"))
      AssertUnbound()
    end)

    it("the AH tabs have no IDs, so selection is matched by position", function()
      LoadAuctionHouse()
      for _, tab in ipairs(ah.Tabs) do assert.equal(0, tab:GetID()) end
      Focus()
      -- Buy is selected, so LB has nowhere to go; a GetID() match would find nothing selected.
      assert.is_true(IsGreyed(Left("AuctionHouse")))
      assert.is_false(IsGreyed(Right("AuctionHouse")))
    end)

    it("focus shows the icons and binds the bumpers (AC5)", function()
      LoadAuctionHouse()
      Focus()
      assert.is_true(IsShowing("AuctionHouse"))
      assert.is_true(Left("AuctionHouse"):IsVisible())
      assert.is_true(Right("AuctionHouse"):IsVisible())
      AssertBoundTo("AuctionHouse")
    end)

    it("anchors LB left of Buy and RB right of Auctions (horizontal)", function()
      LoadAuctionHouse()
      Focus()
      local leftPoint = Left("AuctionHouse").points[1]
      local rightPoint = Right("AuctionHouse").points[1]
      assert.equal(ah.Tabs[1], leftPoint[2])
      assert.equal("LEFT", leftPoint[3])
      assert.equal(ah.Tabs[3], rightPoint[2])
      assert.equal("RIGHT", rightPoint[3])
    end)

    it("RB walks Buy -> Sell -> Auctions by clicking the tabs, stops there, and LB walks back (AC1)", function()
      LoadAuctionHouse()
      Focus()
      assert.is_true(wow.PressBumper("RIGHT"))
      assert.equal(2, ah.selectedTab)
      assert.equal("ItemSell", ah.displayMode)
      wow.PressBumper("RIGHT")
      assert.equal(3, ah.selectedTab)
      assert.equal("Auctions", ah.displayMode)
      assert.is_true(IsGreyed(Right("AuctionHouse")))
      assert.is_false(IsGreyed(Left("AuctionHouse")))

      wow.PressBumper("RIGHT") -- at the end: nothing
      assert.equal(3, ah.selectedTab)
      assert.same({ 2, 3 }, ah.clicks)

      wow.PressBumper("LEFT")
      assert.equal(2, ah.selectedTab)
      wow.PressBumper("LEFT")
      assert.equal(1, ah.selectedTab)
      assert.is_true(IsGreyed(Left("AuctionHouse")))
      wow.PressBumper("LEFT") -- at the start: nothing
      assert.same({ 2, 3, 2, 1 }, ah.clicks)
    end)

    it("starts from whichever tab is showing (mouse switch, then reopen on Buy)", function()
      LoadAuctionHouse()
      Focus()
      ah.Tabs[3]:Click() -- the player clicks Auctions with the mouse
      wow.PressBumper("LEFT")
      assert.equal(2, ah.selectedTab)

      ah:Hide()
      AssertUnbound()
      ah:Show() -- Blizzard reopens on Buy
      Focus()
      wow.PressBumper("RIGHT")
      assert.equal(2, ah.selectedTab)
    end)

    it("skips a disabled tab", function()
      LoadAuctionHouse()
      ah.Tabs[2].isDisabled = 1 -- what PanelTemplates_DisableTab sets
      Focus()
      wow.PressBumper("RIGHT")
      assert.equal(3, ah.selectedTab)
    end)

    it("unfocus and close clear the bindings and hide the icons", function()
      LoadAuctionHouse()
      Focus()
      wow.SetGamepadFocus(ah, false)
      AssertUnbound()
      assert.is_false(IsShowing("AuctionHouse"))
      Focus()
      AssertBoundTo("AuctionHouse")
      ah:Hide()
      AssertUnbound()
      assert.is_false(IsShowing("AuctionHouse"))
    end)

    it("does nothing in combat and comes back afterwards (AC13)", function()
      LoadAuctionHouse()
      Focus()
      EnterCombat()
      AssertUnbound()
      assert.is_false(IsShowing("AuctionHouse"))
      Left("AuctionHouse").scripts.OnClick(Left("AuctionHouse"), "LeftButton", true)
      Right("AuctionHouse").scripts.OnClick(Right("AuctionHouse"), "LeftButton", true)
      assert.equal(1, ah.selectedTab)
      assert.same({}, ah.clicks)
      LeaveCombat()
      AssertBoundTo("AuctionHouse")
      assert.is_true(IsShowing("AuctionHouse"))
      for _, call in ipairs(wow.overrideCalls) do assert.is_false(call.inCombat) end
    end)

    it("ADDON_LOADED twice gives one set of Couchcraft frames (AC7)", function()
      LoadAuctionHouse()
      wow.FireEvent("ADDON_LOADED", "Blizzard_AuctionHouseUI")
      assert.equal(1, CountNamed(PREFIX .. "AuctionHouse"))
      assert.equal(1, CountNamed(PREFIX .. "AuctionHouseLeft"))
      assert.equal(1, CountNamed(PREFIX .. "AuctionHouseRight"))
    end)

    it("sets up once when the AH is already loaded at Couchcraft's init (AC7)", function()
      ah = MakeAuctionHouse()
      wow.loadedAddOns.Blizzard_AuctionHouseUI = true
      wow.FireEvent("ADDON_LOADED", wow.ADDON_NAME)
      wow.FireEvent("ADDON_LOADED", "Blizzard_AuctionHouseUI")
      assert.equal("done", ns.TabSwitch.GetStatus("AuctionHouse"))
      assert.equal(1, CountNamed(PREFIX .. "AuctionHouse"))
    end)

    it("wraps, replaces or adds nothing on the AH or its tabs, and uses no Blizzard component (AC6, AC14)", function()
      wow.FireEvent("ADDON_LOADED", wow.ADDON_NAME)
      ah = MakeAuctionHouse()
      local before = SnapshotAuctionHouse(ah)
      wow.loadedAddOns.Blizzard_AuctionHouseUI = true
      wow.FireEvent("ADDON_LOADED", "Blizzard_AuctionHouseUI")
      Focus()
      wow.PressBumper("RIGHT")
      wow.PressBumper("RIGHT")
      wow.PressBumper("LEFT")
      EnterCombat()
      LeaveCombat()
      wow.SetGamepadFocus(nil, false)
      ah:Hide()

      local after = SnapshotAuctionHouse(ah)
      AssertFieldsUnchanged(before.window, after.window, "AuctionHouseFrame")
      for name, fn in pairs(after.scripts) do
        -- TabSwitch's documented OnHide HookScript (T2) is the only script change allowed.
        if name ~= "OnHide" then assert.equal(before.scripts[name], fn, "AuctionHouseFrame script " .. name) end
      end
      for i in ipairs(ah.Tabs) do
        AssertFieldsUnchanged(before.tabs[i].fields, after.tabs[i].fields, "Tabs[" .. i .. "]")
        assert.same(before.tabs[i].scripts, after.tabs[i].scripts)
      end
      assert.equal(before.window.SetDisplayMode, ah.SetDisplayMode)
      assert.equal(before.window.Tabs, ah.Tabs)
      AssertNoBlizzardComponent()
    end)

    it("selects nothing without PanelTemplates_GetSelectedTab, and doesn't error", function()
      LoadAuctionHouse()
      _G.PanelTemplates_GetSelectedTab = nil
      Focus()
      -- Nothing counts as selected, so RB goes to the first visible, enabled tab (Sell; Buy
      -- is disabled while selected) rather than erroring.
      assert.has_no.errors(function() wow.PressBumper("RIGHT") end)
      assert.equal(2, ah.selectedTab)
    end)

    it("is skipped quietly when AuctionHouseFrame has no Tabs (AC9)", function()
      wow.FireEvent("ADDON_LOADED", wow.ADDON_NAME)
      _G.CreateFrame("Frame", "AuctionHouseFrame", _G.UIParent)
      wow.loadedAddOns.Blizzard_AuctionHouseUI = true
      assert.has_no.errors(function() wow.FireEvent("ADDON_LOADED", "Blizzard_AuctionHouseUI") end)
      assert.equal("skipped", ns.TabSwitch.GetStatus("AuctionHouse"))
      assert.is_nil(Container("AuctionHouse"))
    end)

    it("is skipped quietly when AuctionHouseFrame doesn't exist (AC9)", function()
      wow.FireEvent("ADDON_LOADED", wow.ADDON_NAME)
      wow.loadedAddOns.Blizzard_AuctionHouseUI = true
      assert.has_no.errors(function() wow.FireEvent("ADDON_LOADED", "Blizzard_AuctionHouseUI") end)
      assert.equal("skipped", ns.TabSwitch.GetStatus("AuctionHouse"))
    end)
  end)
end)
