-- The supported-windows entries in TabSwitchWindows.lua (spec 004 T3, T2R, T6). Each window is a small
-- fake of the Blizzard frame, shaped like Forever's (names and behaviour checked against the
-- exported UI code, which isn't copied). wow.InstallGamepadUI() is used only for the focus
-- fakes; its return value (whether the export loaded) gates nothing here.
local wow = require("tests.wow_stubs")

local PREFIX = "SofaboundTabIndicators_"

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
-- switching the display mode. OnShow reopens on Buy. Each tab click is logged in `clicks` (tab
-- index) and, when it ran outside a secure click, counted in `insecureClicks` (AC15).
local MODES = { "Buy", "ItemSell", "Auctions" }

local function MakeAuctionHouse()
  local frame = _G.CreateFrame("Frame", "AuctionHouseFrame", _G.UIParent)
  frame.Tabs = {}
  frame.clicks = {}
  frame.insecureClicks = 0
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
      if not wow.inSecureClick then frame.insecureClicks = frame.insecureClicks + 1 end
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

--- A snapshot of everything Sofabound must not change on a window: its own and each of its `tabs`'
--  fields (methods included) and their script handlers.
local function SnapshotWindow(frame, tabs)
  local snap = { window = Fields(frame), scripts = Fields(frame.scripts), tabs = {} }
  for i, tab in ipairs(tabs) do
    snap.tabs[i] = { fields = Fields(tab), scripts = Fields(tab.scripts) }
  end
  return snap
end

-- Fields the fakes themselves change as tabs switch and the window shows/hides; the stub's own
-- bookkeeping of children is updated when Sofabound parents its container to the window.
local WINDOW_STATE = { selectedTab = true, selected = true, displayMode = true, shown = true, enabled = true,
  children = true, insecureClicks = true }

local function AssertFieldsUnchanged(before, after, what)
  for k, v in pairs(after) do
    if not WINDOW_STATE[k] then
      assert.equal(before[k], v, what .. "." .. tostring(k) .. " was added or changed")
    end
  end
  for k in pairs(before) do
    if not WINDOW_STATE[k] then assert.is_not_nil(after[k], what .. "." .. tostring(k) .. " was removed") end
  end
end

---------------------------------------------------------------------------
-- Fake CommunitiesFrame
---------------------------------------------------------------------------
-- Shaped like Forever's: five CheckButton tabs (ChatTab, RosterTab, GuildBenefitsTab, GuildInfoTab,
-- GuildPreferredPlaySettingsTab), top to bottom. UpdateCommunitiesTabs shows Chat and Roster always
-- and the guild tabs only for a guild, unchecks every tab and checks the one for the display mode.
-- A tab's OnClick checks itself and switches the display mode (which updates the tabs); Chat's
-- just unchecks itself when chat isn't accessible. Like a client CheckButton, Click() toggles the
-- checked state before OnClick. FocusGamepad/UnfocusGamepad/UpdateCommunitiesTabs log their calls,
-- so tests can see the original bodies still run. Tab clicks are logged in `clicks` (tab key) and
-- counted in `insecureClicks` when they run outside a secure click (AC15).
local COMMUNITIES_TABS = { "ChatTab", "RosterTab", "GuildBenefitsTab", "GuildInfoTab", "GuildPreferredPlaySettingsTab" }
local GUILD_ONLY = { GuildBenefitsTab = true, GuildInfoTab = true, GuildPreferredPlaySettingsTab = true }

local function MakeCommunities(opts)
  opts = opts or {}
  local frame = _G.CreateFrame("Frame", "CommunitiesFrame", _G.UIParent)
  frame.isGuild = opts.guild ~= false
  frame.chatAccessible = true
  frame.clicks, frame.insecureClicks, frame.calls = {}, 0, {}
  function frame:FocusGamepad() self.calls[#self.calls + 1] = "FocusGamepad" end
  function frame:UnfocusGamepad() self.calls[#self.calls + 1] = "UnfocusGamepad" end
  function frame:IsChatAccessible() return self.chatAccessible end
  function frame:UpdateCommunitiesTabs()
    self.calls[#self.calls + 1] = "UpdateCommunitiesTabs"
    self:RefreshTabs()
  end
  function frame:RefreshTabs()
    for _, key in ipairs(COMMUNITIES_TABS) do
      local tab = self[key]
      if tab then
        tab:SetShown(not GUILD_ONLY[key] or self.isGuild)
        tab:SetChecked(tab.displayMode == self.displayMode)
      end
    end
  end
  function frame:SetDisplayMode(mode)
    if self.displayMode == mode then return end
    self.displayMode = mode
    -- A test may remove UpdateCommunitiesTabs (a patched client); the tabs still update.
    if self.UpdateCommunitiesTabs then self:UpdateCommunitiesTabs() else self:RefreshTabs() end
  end
  for _, key in ipairs(COMMUNITIES_TABS) do
    if not (opts.without and opts.without[key]) then
      local tab = _G.CreateFrame("CheckButton", nil, frame)
      tab.key, tab.displayMode = key, key:gsub("Tab$", "")
      tab:SetScript("OnClick", function(self)
        frame.clicks[#frame.clicks + 1] = key
        if not wow.inSecureClick then frame.insecureClicks = frame.insecureClicks + 1 end
        if key == "ChatTab" and not frame:IsChatAccessible() then
          self:SetChecked(false)
          return
        end
        self:SetChecked(true)
        frame:SetDisplayMode(self.displayMode)
      end)
      frame[key] = tab
    end
  end
  frame:SetDisplayMode(opts.mode or "Chat")
  return frame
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

    --- Sofabound initialized, then Blizzard_AuctionHouseUI loads (it's load-on-demand).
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
      assert.equal(ah.Tabs[2], RightClick("AuctionHouse"):GetAttribute("clickbutton"))
      assert.is_nil(LeftClick("AuctionHouse"):GetAttribute("clickbutton"))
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
      -- AC15: every switch was Blizzard's secure click of the tab, one per press.
      assert.equal(0, ah.insecureClicks)
      assert.equal(4, #wow.secureClicks)
      assert.same({}, wow.blocked)
    end)

    it("starts from whichever tab is showing (mouse switch, then reopen on Buy)", function()
      LoadAuctionHouse()
      Focus()
      ah.Tabs[3]:Click() -- the player clicks Auctions with the mouse
      wow.AdvanceTime(0.25) -- the poll picks up the new selection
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
      assert.is_false(wow.PressBumper("RIGHT"))
      assert.is_false(wow.PressBumper("LEFT"))
      ah.Tabs[2]:Click() -- a mouse click in combat; the poll must not touch the secure buttons
      wow.AdvanceTime(1)
      assert.equal(ah.Tabs[2], RightClick("AuctionHouse"):GetAttribute("clickbutton"))
      assert.same({ 2 }, ah.clicks)
      LeaveCombat()
      AssertBoundTo("AuctionHouse")
      assert.is_true(IsShowing("AuctionHouse"))
      for _, call in ipairs(wow.overrideCalls) do assert.is_false(call.inCombat) end
      assert.same({}, wow.blocked)
      -- After combat the targets follow the selection made during it.
      assert.equal(ah.Tabs[3], RightClick("AuctionHouse"):GetAttribute("clickbutton"))
      assert.equal(ah.Tabs[1], LeftClick("AuctionHouse"):GetAttribute("clickbutton"))
    end)

    it("ADDON_LOADED twice gives one set of Sofabound frames (AC7)", function()
      LoadAuctionHouse()
      wow.FireEvent("ADDON_LOADED", "Blizzard_AuctionHouseUI")
      for _, suffix in ipairs({ "", "Left", "Right", "LeftIcon", "RightIcon" }) do
        assert.equal(1, CountNamed(PREFIX .. "AuctionHouse" .. suffix), suffix)
      end
    end)

    it("sets up once when the AH is already loaded at Sofabound's init (AC7)", function()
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
      local before = SnapshotWindow(ah, ah.Tabs)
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

      local after = SnapshotWindow(ah, ah.Tabs)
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

    it("falls back to the selectedTab field without PanelTemplates_GetSelectedTab", function()
      LoadAuctionHouse()
      _G.PanelTemplates_GetSelectedTab = nil
      Focus()
      assert.is_true(IsGreyed(Left("AuctionHouse"))) -- Buy is still recognised as selected
      assert.has_no.errors(function() wow.PressBumper("RIGHT") end)
      assert.equal(2, ah.selectedTab)
      wow.PressBumper("LEFT")
      assert.equal(1, ah.selectedTab)
    end)

    describe("secure clicks (T2R, AC15)", function()
      it("points the secure buttons at the neighbouring tabs; tab handlers run only in secure clicks", function()
        LoadAuctionHouse()
        Focus()
        wow.PressBumper("RIGHT")
        assert.equal(ah.Tabs[1], LeftClick("AuctionHouse"):GetAttribute("clickbutton"))
        assert.equal(ah.Tabs[3], RightClick("AuctionHouse"):GetAttribute("clickbutton"))
        wow.PressBumper("RIGHT")
        assert.is_nil(RightClick("AuctionHouse"):GetAttribute("clickbutton"))
        for _, click in ipairs(wow.secureClicks) do
          assert.is_true(click.button == LeftClick("AuctionHouse") or click.button == RightClick("AuctionHouse"))
          assert.is_false(click.inCombat)
        end
        assert.same({ ah.Tabs[2], ah.Tabs[3] }, { wow.secureClicks[1].target, wow.secureClicks[2].target })
        assert.equal(0, ah.insecureClicks)
      end)

      it("a selection changed by Blizzard code is picked up by the poll before the next press", function()
        LoadAuctionHouse()
        Focus()
        -- Blizzard (or the A button) switches to Auctions outside any secure click.
        ah.Tabs[3].scripts.OnClick(ah.Tabs[3], "LeftButton", false)
        assert.equal(1, ah.insecureClicks)
        wow.AdvanceTime(0.25)
        assert.equal(ah.Tabs[2], LeftClick("AuctionHouse"):GetAttribute("clickbutton"))
        assert.is_true(IsGreyed(Right("AuctionHouse")))
        wow.PressBumper("LEFT")
        assert.equal(2, ah.selectedTab)
        assert.equal(1, ah.insecureClicks) -- the press itself was secure
      end)

      it("the poll is throttled and stops once unbound", function()
        LoadAuctionHouse()
        Focus()
        ah.Tabs[2].scripts.OnClick(ah.Tabs[2], "LeftButton", false)
        wow.AdvanceTime(0.1)
        assert.equal(ah.Tabs[2], RightClick("AuctionHouse"):GetAttribute("clickbutton")) -- not yet
        wow.AdvanceTime(0.15)
        assert.equal(ah.Tabs[3], RightClick("AuctionHouse"):GetAttribute("clickbutton"))
        ah:Hide()
        ah:Show()
        ah.Tabs[1].scripts.OnClick(ah.Tabs[1], "LeftButton", false)
        wow.AdvanceTime(1)
        assert.equal(ah.Tabs[3], RightClick("AuctionHouse"):GetAttribute("clickbutton")) -- unbound: untouched
      end)

      it("the secure buttons sit on UIParent, unanchored, invisible and shown; never under the AH", function()
        LoadAuctionHouse()
        Focus()
        wow.PressBumper("RIGHT")
        wow.SetGamepadFocus(nil, false)
        for _, button in ipairs({ LeftClick("AuctionHouse"), RightClick("AuctionHouse") }) do
          assert.is_true(button.protected)
          assert.equal(_G.UIParent, button:GetParent())
          assert.same({}, button.points)
          assert.is_nil(button.allPoints)
          assert.is_true(button:IsShown())
          assert.equal(0, button:GetAlpha())
          assert.is_false(button:IsMouseEnabled())
        end
        for _, child in ipairs(ah.children) do assert.is_nil(child.protected) end
      end)

      it("never changes a secure button in combat, including focus gained in combat (AC13)", function()
        LoadAuctionHouse()
        EnterCombat()
        Focus()
        assert.is_false(wow.PressBumper("RIGHT"))
        wow.AdvanceTime(1)
        assert.is_nil(RightClick("AuctionHouse"):GetAttribute("clickbutton"))
        LeaveCombat()
        assert.equal(ah.Tabs[2], RightClick("AuctionHouse"):GetAttribute("clickbutton"))
        wow.PressBumper("RIGHT")
        assert.equal(2, ah.selectedTab)
        assert.same({}, wow.blocked)
        assert.equal(0, ah.insecureClicks)
      end)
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

  describe("Communities (T6)", function()
    local comm

    --- Sofabound initialized, then Blizzard_Communities loads and the window is created.
    local function LoadCommunities(opts)
      wow.FireEvent("ADDON_LOADED", wow.ADDON_NAME)
      comm = MakeCommunities(opts)
      wow.loadedAddOns.Blizzard_Communities = true
      wow.FireEvent("ADDON_LOADED", "Blizzard_Communities")
    end

    --- The displayMode of the checked tab(s), in tab order.
    local function Checked()
      local result = {}
      for _, key in ipairs(COMMUNITIES_TABS) do
        if comm[key] and comm[key]:GetChecked() then result[#result + 1] = key end
      end
      return result
    end

    local function SwitchLayout(guild)
      comm.isGuild = guild
      comm:UpdateCommunitiesTabs()
    end

    it("is not set up before Blizzard_Communities loads", function()
      wow.FireEvent("ADDON_LOADED", wow.ADDON_NAME)
      assert.is_nil(ns.TabSwitch.GetStatus("Communities"))
      assert.is_nil(Container("Communities"))
    end)

    it("sets up on ADDON_LOADED with hidden icons and no bindings", function()
      LoadCommunities()
      assert.equal("done", ns.TabSwitch.GetStatus("Communities"))
      assert.equal(comm, Container("Communities"):GetParent())
      assert.is_false(IsShowing("Communities"))
      AssertUnbound()
    end)

    it("FocusGamepad shows the icons and binds the bumpers; UnfocusGamepad undoes both (AC5)", function()
      LoadCommunities()
      comm:FocusGamepad()
      assert.is_true(IsShowing("Communities"))
      assert.is_true(Left("Communities"):IsVisible())
      assert.is_true(Right("Communities"):IsVisible())
      AssertBoundTo("Communities")
      comm:UnfocusGamepad()
      assert.is_false(IsShowing("Communities"))
      AssertUnbound()
      -- The original bodies still ran.
      assert.same({ "FocusGamepad", "UnfocusGamepad" }, { comm.calls[2], comm.calls[3] })
    end)

    it("the controller manager's focus drives it through the same methods", function()
      LoadCommunities()
      wow.SetGamepadFocus(comm, true)
      AssertBoundTo("Communities")
      wow.SetGamepadFocus(nil, false)
      AssertUnbound()
      assert.is_false(IsShowing("Communities"))
    end)

    it("guild: RB walks every tab down to Guild Play Settings and stops; LB walks back (AC2, AC8)", function()
      LoadCommunities()
      comm:FocusGamepad()
      assert.is_true(IsGreyed(Left("Communities")))
      assert.is_false(IsGreyed(Right("Communities")))
      assert.equal(comm.RosterTab, RightClick("Communities"):GetAttribute("clickbutton"))
      for _ = 1, 5 do wow.PressBumper("RIGHT") end -- the fifth is at the end: nothing
      assert.same({ "RosterTab", "GuildBenefitsTab", "GuildInfoTab", "GuildPreferredPlaySettingsTab" }, comm.clicks)
      assert.same({ "GuildPreferredPlaySettingsTab" }, Checked())
      assert.equal("GuildPreferredPlaySettings", comm.displayMode)
      assert.is_true(IsGreyed(Right("Communities")))
      assert.is_false(IsGreyed(Left("Communities")))
      assert.is_nil(RightClick("Communities"):GetAttribute("clickbutton"))

      for _ = 1, 5 do wow.PressBumper("LEFT") end -- the fifth is at the start: nothing
      assert.same({ "ChatTab" }, Checked())
      assert.equal(8, #comm.clicks)
      assert.is_true(IsGreyed(Left("Communities")))
      -- AC15: every switch was Blizzard's secure click of the tab, one per press.
      assert.equal(0, comm.insecureClicks)
      assert.equal(8, #wow.secureClicks)
      assert.same({}, wow.blocked)
    end)

    it("non-guild community: only Chat and Roster are used, and the bumpers stop there (AC2)", function()
      LoadCommunities({ guild = false })
      comm:FocusGamepad()
      wow.PressBumper("RIGHT")
      wow.PressBumper("RIGHT")
      assert.same({ "RosterTab" }, comm.clicks)
      assert.same({ "RosterTab" }, Checked())
      assert.is_true(IsGreyed(Right("Communities")))
      wow.PressBumper("LEFT")
      wow.PressBumper("LEFT")
      assert.same({ "RosterTab", "ChatTab" }, comm.clicks)
      assert.equal(0, comm.insecureClicks)
    end)

    it("anchors LB above Chat and RB below the last visible tab (vertical)", function()
      LoadCommunities({ guild = false })
      comm:FocusGamepad()
      local leftPoint, rightPoint = Left("Communities").points[1], Right("Communities").points[1]
      assert.same({ "BOTTOM", comm.ChatTab, "TOP" }, { leftPoint[1], leftPoint[2], leftPoint[3] })
      assert.same({ "TOP", comm.RosterTab, "BOTTOM" }, { rightPoint[1], rightPoint[2], rightPoint[3] })
    end)

    it("follows UpdateCommunitiesTabs when the community or guild changes", function()
      LoadCommunities({ mode = "Roster" })
      comm:FocusGamepad()
      assert.equal(comm.GuildBenefitsTab, RightClick("Communities"):GetAttribute("clickbutton"))
      assert.has_no.errors(function() SwitchLayout(false) end) -- a non-guild community is picked
      assert.equal(comm.RosterTab, Right("Communities").points[1][2])
      assert.is_nil(RightClick("Communities"):GetAttribute("clickbutton"))
      assert.is_true(IsGreyed(Right("Communities")))
      assert.has_no.errors(function() SwitchLayout(true) end) -- back to the guild
      assert.equal(comm.GuildPreferredPlaySettingsTab, Right("Communities").points[1][2])
      assert.equal(comm.GuildBenefitsTab, RightClick("Communities"):GetAttribute("clickbutton"))
      assert.is_false(IsGreyed(Right("Communities")))
      wow.PressBumper("RIGHT")
      assert.same({ "GuildBenefitsTab" }, Checked())
    end)

    it("refreshes on UpdateCommunitiesTabs while unfocused without binding anything", function()
      LoadCommunities()
      assert.has_no.errors(function() SwitchLayout(false) end)
      AssertUnbound()
      assert.is_false(IsShowing("Communities"))
      assert.is_nil(RightClick("Communities"):GetAttribute("clickbutton"))
    end)

    it("a selected tab that becomes hidden: RB goes to the next visible tab, LB to the previous", function()
      LoadCommunities({ mode = "GuildInfo" })
      comm:FocusGamepad()
      comm.GuildInfoTab:Hide() -- hidden but still checked
      wow.AdvanceTime(0.25)
      assert.equal(comm.GuildPreferredPlaySettingsTab, RightClick("Communities"):GetAttribute("clickbutton"))
      assert.equal(comm.GuildBenefitsTab, LeftClick("Communities"):GetAttribute("clickbutton"))
      wow.PressBumper("RIGHT")
      assert.same({ "GuildPreferredPlaySettingsTab" }, Checked())
    end)

    it("skips a disabled tab", function()
      LoadCommunities({ mode = "Roster" })
      comm.GuildBenefitsTab:Disable()
      comm:FocusGamepad()
      wow.PressBumper("RIGHT")
      assert.same({ "GuildInfoTab" }, Checked())
    end)

    it("a mouse tab change is picked up by the poll before the next press", function()
      LoadCommunities()
      comm:FocusGamepad()
      comm.GuildInfoTab:Click() -- the player clicks Guild Info with the cursor
      wow.AdvanceTime(0.25)
      wow.PressBumper("LEFT")
      assert.same({ "GuildBenefitsTab" }, Checked())
      assert.equal(1, comm.insecureClicks) -- only the test's own mouse click
    end)

    it("chat that isn't accessible: LB to Chat is the tab's own click, which leaves Roster selected", function()
      LoadCommunities({ mode = "Roster" })
      comm.chatAccessible = false
      comm:FocusGamepad()
      assert.has_no.errors(function() wow.PressBumper("LEFT") end)
      assert.same({ "ChatTab" }, comm.clicks)
      assert.same({ "RosterTab" }, Checked())
      assert.equal(0, comm.insecureClicks)
    end)

    it("works when a tab doesn't exist (e.g. after a patch)", function()
      LoadCommunities({ without = { GuildBenefitsTab = true } })
      assert.equal("done", ns.TabSwitch.GetStatus("Communities"))
      comm:FocusGamepad()
      wow.PressBumper("RIGHT")
      wow.PressBumper("RIGHT")
      assert.same({ "RosterTab", "GuildInfoTab" }, comm.clicks)
    end)

    it("does nothing in combat and comes back afterwards (AC13)", function()
      LoadCommunities()
      comm:FocusGamepad()
      EnterCombat()
      AssertUnbound()
      assert.is_false(IsShowing("Communities"))
      assert.is_false(wow.PressBumper("RIGHT"))
      comm.RosterTab:Click() -- a mouse click in combat
      SwitchLayout(false)      -- and a tab update in combat
      wow.AdvanceTime(1)
      assert.equal(comm.RosterTab, RightClick("Communities"):GetAttribute("clickbutton"))
      LeaveCombat()
      AssertBoundTo("Communities")
      assert.is_true(IsShowing("Communities"))
      assert.is_nil(RightClick("Communities"):GetAttribute("clickbutton")) -- Roster is now last
      assert.equal(comm.ChatTab, LeftClick("Communities"):GetAttribute("clickbutton"))
      for _, call in ipairs(wow.overrideCalls) do assert.is_false(call.inCombat) end
      assert.same({}, wow.blocked)
    end)

    it("focus gained in combat binds only after combat; lost in combat stays unbound (AC13)", function()
      LoadCommunities()
      EnterCombat()
      comm:FocusGamepad()
      AssertUnbound()
      LeaveCombat()
      AssertBoundTo("Communities")
      EnterCombat()
      comm:UnfocusGamepad()
      LeaveCombat()
      AssertUnbound()
      assert.same({}, wow.blocked)
    end)

    it("sets up once when Blizzard_Communities loaded before Sofabound (AC7)", function()
      comm = MakeCommunities()
      wow.loadedAddOns.Blizzard_Communities = true
      wow.FireEvent("ADDON_LOADED", wow.ADDON_NAME)
      assert.equal("done", ns.TabSwitch.GetStatus("Communities"))
      wow.FireEvent("ADDON_LOADED", "Blizzard_Communities")
      for _, suffix in ipairs({ "", "Left", "Right", "LeftIcon", "RightIcon" }) do
        assert.equal(1, CountNamed(PREFIX .. "Communities" .. suffix), suffix)
      end
      comm:FocusGamepad()
      AssertBoundTo("Communities")
      -- Hooked once: one focus call binds once (clear + two sets).
      assert.equal(3, #wow.overrideCalls)
    end)

    it("hooks FocusGamepad, UnfocusGamepad and UpdateCommunitiesTabs with hooksecurefunc (AC10)", function()
      wow.FireEvent("ADDON_LOADED", wow.ADDON_NAME)
      comm = MakeCommunities()
      local before, tabsBefore = Fields(comm), {}
      for _, key in ipairs(COMMUNITIES_TABS) do
        tabsBefore[key] = { fields = Fields(comm[key]), scripts = Fields(comm[key].scripts) }
      end
      local hooked = {}
      local realHook = _G.hooksecurefunc
      _G.hooksecurefunc = function(tbl, name, fn)
        assert.equal(comm, tbl)
        hooked[#hooked + 1] = name
        return realHook(tbl, name, fn)
      end
      wow.loadedAddOns.Blizzard_Communities = true
      wow.FireEvent("ADDON_LOADED", "Blizzard_Communities")
      table.sort(hooked)
      assert.same({ "FocusGamepad", "UnfocusGamepad", "UpdateCommunitiesTabs" }, hooked)

      comm:FocusGamepad()
      wow.PressBumper("RIGHT")
      wow.PressBumper("LEFT")
      SwitchLayout(false)
      comm:UnfocusGamepad()
      comm:Hide()

      local hookedNames = { FocusGamepad = true, UnfocusGamepad = true, UpdateCommunitiesTabs = true }
      local state = { displayMode = true, shown = true, children = true, isGuild = true }
      for k, v in pairs(Fields(comm)) do
        if not (hookedNames[k] or state[k] or type(v) == "table") then
          assert.equal(before[k], v, "CommunitiesFrame." .. tostring(k))
        end
      end
      assert.equal(before.SetDisplayMode, comm.SetDisplayMode)
      assert.equal(before.IsChatAccessible, comm.IsChatAccessible)
      for _, key in ipairs(COMMUNITIES_TABS) do
        assert.same(tabsBefore[key].scripts, Fields(comm[key].scripts))
        for k, v in pairs(Fields(comm[key])) do
          if k ~= "checked" and k ~= "shown" then assert.equal(tabsBefore[key].fields[k], v, key .. "." .. k) end
        end
      end
      -- The originals still ran under the hooks.
      assert.same({ "FocusGamepad", "UpdateCommunitiesTabs" }, { comm.calls[2], comm.calls[3] })
      assert.equal(0, comm.insecureClicks)
      AssertNoBlizzardComponent()
    end)

    it("sets up without UpdateCommunitiesTabs (the hook is optional)", function()
      wow.FireEvent("ADDON_LOADED", wow.ADDON_NAME)
      comm = MakeCommunities()
      comm.UpdateCommunitiesTabs = nil
      wow.loadedAddOns.Blizzard_Communities = true
      assert.has_no.errors(function() wow.FireEvent("ADDON_LOADED", "Blizzard_Communities") end)
      assert.equal("done", ns.TabSwitch.GetStatus("Communities"))
      comm:FocusGamepad()
      wow.PressBumper("RIGHT")
      assert.same({ "RosterTab" }, comm.clicks)
    end)

    it("is skipped quietly without FocusGamepad, without tabs, or without the window (AC9)", function()
      wow.FireEvent("ADDON_LOADED", wow.ADDON_NAME)
      comm = MakeCommunities()
      comm.FocusGamepad = nil
      wow.loadedAddOns.Blizzard_Communities = true
      assert.has_no.errors(function() wow.FireEvent("ADDON_LOADED", "Blizzard_Communities") end)
      assert.equal("skipped", ns.TabSwitch.GetStatus("Communities"))
      assert.is_nil(Container("Communities"))

      ns = wow.LoadAddon()
      wow.InstallGamepadUI()
      wow.FireEvent("ADDON_LOADED", wow.ADDON_NAME)
      local bare = _G.CreateFrame("Frame", "CommunitiesFrame", _G.UIParent)
      bare.FocusGamepad, bare.UnfocusGamepad = function() end, function() end
      wow.loadedAddOns.Blizzard_Communities = true
      assert.has_no.errors(function() wow.FireEvent("ADDON_LOADED", "Blizzard_Communities") end)
      assert.equal("skipped", ns.TabSwitch.GetStatus("Communities"))

      ns = wow.LoadAddon()
      wow.FireEvent("ADDON_LOADED", wow.ADDON_NAME)
      wow.loadedAddOns.Blizzard_Communities = true
      assert.has_no.errors(function() wow.FireEvent("ADDON_LOADED", "Blizzard_Communities") end)
      assert.equal("skipped", ns.TabSwitch.GetStatus("Communities"))
    end)

    it("with the Auction House also open, only the focused window is bound (edge case)", function()
      LoadCommunities()
      local ah = MakeAuctionHouse()
      wow.loadedAddOns.Blizzard_AuctionHouseUI = true
      wow.FireEvent("ADDON_LOADED", "Blizzard_AuctionHouseUI")
      wow.SetGamepadFocus(comm, true)
      AssertBoundTo("Communities")
      assert.is_false(IsShowing("AuctionHouse"))
      wow.PressBumper("RIGHT")
      assert.same({ "RosterTab" }, Checked())
      assert.same({}, ah.clicks)

      wow.SetGamepadFocus(ah, true) -- Communities is unfocused, then the AH gains focus
      AssertBoundTo("AuctionHouse")
      assert.is_false(IsShowing("Communities"))
      assert.is_true(IsShowing("AuctionHouse"))
      wow.PressBumper("RIGHT")
      assert.same({ 2 }, ah.clicks)
      assert.same({ "RosterTab" }, comm.clicks)

      wow.SetGamepadFocus(comm, true)
      AssertBoundTo("Communities")
      assert.is_false(IsShowing("AuctionHouse"))
      assert.equal(0, comm.insecureClicks + ah.insecureClicks)
    end)
  end)

  describe("Options (spec 047)", function()
    local panel

    --- Blizzard's Options window is loaded before Sofabound. `change(panel)` edits it before the setup.
    local function LoadOptions(change)
      wow.InstallSettings()
      panel = _G.SettingsPanel
      panel:Show()
      if change then change(panel) end
      wow.loadedAddOns.Blizzard_Settings_Shared = true
      wow.FireEvent("ADDON_LOADED", wow.ADDON_NAME)
    end

    local function Focus() wow.SetGamepadFocus(panel, true) end

    local function LoadAuctionHouse()
      local ah = MakeAuctionHouse()
      wow.loadedAddOns.Blizzard_AuctionHouseUI = true
      wow.FireEvent("ADDON_LOADED", "Blizzard_AuctionHouseUI")
      return ah
    end

    --- Checks both sides' click targets (nil for none), and that a side is grey exactly when it has none.
    local function AssertTargets(left, right)
      assert.equal(left, LeftClick("Options"):GetAttribute("clickbutton"))
      assert.equal(right, RightClick("Options"):GetAttribute("clickbutton"))
      assert.equal(left == nil, IsGreyed(Left("Options")))
      assert.equal(right == nil, IsGreyed(Right("Options")))
    end

    local function AssertGone()
      AssertUnbound()
      assert.is_false(IsShowing("Options"))
    end

    local function AssertBack()
      AssertBoundTo("Options")
      assert.is_true(IsShowing("Options"))
    end

    it("RB clicks AddOns and LB the first tab, securely, and each stops at its end (AC1)", function()
      LoadOptions()
      assert.equal("done", ns.TabSwitch.GetStatus("Options"))
      AssertGone()
      Focus()
      AssertBack()
      AssertTargets(nil, panel.AddOnsTab)
      wow.PressBumper("LEFT") -- at the start: nothing
      assert.same({}, panel.clicks)
      wow.PressBumper("RIGHT")
      assert.is_true(panel.AddOnsTab:IsSelected())
      AssertTargets(panel.GameTab, nil)
      wow.PressBumper("RIGHT") -- at the end: nothing
      assert.same({ "AddOnsTab" }, panel.clicks)
      wow.PressBumper("LEFT")
      assert.is_true(panel.GameTab:IsSelected())
      AssertTargets(nil, panel.AddOnsTab)
      assert.same({ "AddOnsTab", "GameTab" }, panel.clicks)
      assert.equal(0, panel.insecureClicks)
      AssertNoBlizzardComponent()
    end)

    it("anchors LB left of the first tab and RB right of AddOns (AC1)", function()
      LoadOptions()
      Focus()
      assert.same({ "RIGHT", "LEFT" }, { Left("Options").points[1][1], Left("Options").points[1][3] })
      assert.equal(panel.GameTab, Left("Options").points[1][2])
      assert.same({ "LEFT", "RIGHT" }, { Right("Options").points[1][1], Right("Options").points[1][3] })
      assert.equal(panel.AddOnsTab, Right("Options").points[1][2])
    end)

    it("starts from AddOns when Options opens there (AC1)", function()
      LoadOptions(function() panel.GameTab.selected, panel.AddOnsTab.selected = false, true end)
      Focus()
      AssertTargets(panel.GameTab, nil)
      wow.PressBumper("LEFT")
      assert.same({ "GameTab" }, panel.clicks)
    end)

    it("unfocus, close and another frame taking focus each unbind and hide (AC3)", function()
      LoadOptions()
      local other = _G.CreateFrame("Frame", nil, _G.UIParent)
      for name, leave in pairs({
        unfocus = function() wow.SetGamepadFocus(panel, false) end,
        close = function() panel:Hide() end,
        other = function() wow.SetGamepadFocus(other, true) end,
      }) do
        panel:Show()
        wow.SetGamepadFocus(nil, false)
        Focus()
        AssertBack()
        leave()
        AssertGone()
        assert.is_false(wow.PressBumper("RIGHT"), name)
      end
      assert.same({}, panel.clicks)
    end)

    it("combat unbinds and hides; afterwards it's back only if Options still has focus (AC3)", function()
      LoadOptions()
      Focus()
      EnterCombat()
      AssertGone()
      assert.is_false(wow.PressBumper("RIGHT"))
      LeaveCombat()
      AssertBack()
      EnterCombat()
      wow.SetGamepadFocus(panel, false)
      LeaveCombat()
      AssertGone()
      for _, call in ipairs(wow.overrideCalls) do assert.is_false(call.inCombat) end
      AssertNoBlizzardComponent()
    end)

    it("while a key is awaited neither side has a target; afterwards both are back (AC4)", function()
      LoadOptions()
      Focus()
      -- From each tab, so both sides are seen losing their target.
      for _, side in ipairs({ "RIGHT", "LEFT" }) do
        local clicks = #panel.clicks
        panel.InputBlocker:Show()
        wow.AdvanceTime(0.25)
        AssertTargets(nil, nil)
        wow.PressBumper("LEFT")
        wow.PressBumper("RIGHT")
        assert.equal(clicks, #panel.clicks)
        panel.InputBlocker:Hide()
        wow.AdvanceTime(0.25)
        if side == "RIGHT" then AssertTargets(nil, panel.AddOnsTab) else AssertTargets(panel.GameTab, nil) end
        wow.PressBumper(side)
        assert.equal(clicks + 1, #panel.clicks)
      end
      assert.same({ "AddOnsTab", "GameTab" }, panel.clicks)
    end)

    it("with both tabs hidden there are no icons and no targets (AC5)", function()
      LoadOptions()
      panel.GameTab:Hide()
      panel.AddOnsTab:Hide()
      Focus()
      assert.is_false(Left("Options"):IsVisible())
      assert.is_false(Right("Options"):IsVisible())
      AssertTargets(nil, nil)
      wow.PressBumper("RIGHT")
      wow.PressBumper("LEFT")
      assert.same({}, panel.clicks)
    end)

    it("off stops only this window; on again while focused binds at once (AC7)", function()
      LoadOptions()
      local ah = LoadAuctionHouse()
      Focus()
      ns.db.tabSwitch.windows.Options = false
      ns.TabSwitch.SettingsChanged()
      AssertGone()
      assert.is_false(wow.PressBumper("RIGHT"))
      wow.SetGamepadFocus(ah, true)
      AssertBoundTo("AuctionHouse")
      Focus()
      AssertGone()
      ns.db.tabSwitch.windows.Options = true
      ns.TabSwitch.SettingsChanged()
      AssertBack()
      AssertTargets(nil, panel.AddOnsTab)
    end)

    for name, change in pairs({
      ["the window"] = function() _G.SettingsPanel = nil end,
      ["the first tab"] = function(window) window.GameTab = nil end,
      ["the AddOns tab"] = function(window) window.AddOnsTab = nil end,
      ["a tab's IsSelected"] = function(window) window.AddOnsTab.IsSelected = nil end,
      ["the input blocker"] = function(window) window.InputBlocker = nil end,
    }) do
      it("is skipped quietly without " .. name .. ", and the Auction House still sets up (AC8)", function()
        assert.has_no.errors(function() LoadOptions(change) end)
        assert.equal("skipped", ns.TabSwitch.GetStatus("Options"))
        for _, suffix in ipairs({ "", "Left", "Right", "LeftIcon", "RightIcon" }) do
          assert.equal(0, CountNamed(PREFIX .. "Options" .. suffix), suffix)
        end
        wow.SetGamepadFocus(LoadAuctionHouse(), true)
        AssertBoundTo("AuctionHouse")
      end)
    end

    it("changes nothing on the window, its tabs or its blocker but TabSwitch's OnHide hook (AC9)", function()
      local before
      local function Snapshot() return SnapshotWindow(panel, { panel.GameTab, panel.AddOnsTab, panel.InputBlocker }) end
      LoadOptions(function() before = Snapshot() end)
      Focus()
      wow.PressBumper("RIGHT")
      wow.PressBumper("LEFT")
      panel.InputBlocker:Show()
      wow.AdvanceTime(0.25)
      panel.InputBlocker:Hide()
      EnterCombat()
      LeaveCombat()
      wow.SetGamepadFocus(nil, false)
      panel:Hide()

      local after = Snapshot()
      AssertFieldsUnchanged(before.window, after.window, "Options")
      before.scripts.OnHide, after.scripts.OnHide = nil, nil
      assert.same(before.scripts, after.scripts)
      for i, tab in ipairs(after.tabs) do
        AssertFieldsUnchanged(before.tabs[i].fields, tab.fields, "Options part " .. i)
        assert.same(before.tabs[i].scripts, tab.scripts)
      end
      assert.equal(0, panel.insecureClicks)
      AssertNoBlizzardComponent()
    end)
  end)

  describe("settings (spec 005)", function()
    local ah, comm

    --- Sofabound initialized, then both windows' addons load.
    local function LoadBoth()
      wow.FireEvent("ADDON_LOADED", wow.ADDON_NAME)
      ah = MakeAuctionHouse()
      comm = MakeCommunities()
      wow.loadedAddOns.Blizzard_AuctionHouseUI = true
      wow.loadedAddOns.Blizzard_Communities = true
      wow.FireEvent("ADDON_LOADED", "Blizzard_AuctionHouseUI")
      wow.FireEvent("ADDON_LOADED", "Blizzard_Communities")
      assert.equal("done", ns.TabSwitch.GetStatus("AuctionHouse"))
      assert.equal("done", ns.TabSwitch.GetStatus("Communities"))
    end

    local function Settings() return ns.db.tabSwitch end

    local function Change(field, value, key)
      if key then Settings().windows[key] = value else Settings()[field] = value end
      ns.TabSwitch.SettingsChanged()
    end

    local function CheckedTab()
      for _, key in ipairs(COMMUNITIES_TABS) do
        if comm[key] and comm[key]:GetChecked() then return key end
      end
      return nil
    end

    it("the real entries have display names, in registration order", function()
      assert.same({
        { key = "AuctionHouse", displayName = "Auction House" },
        { key = "Communities", displayName = "Communities" },
        { key = "Options", displayName = "Options" },
      }, ns.TabSwitch.GetWindows())
    end)

    it("all default to on", function()
      wow.FireEvent("ADDON_LOADED", wow.ADDON_NAME)
      assert.same({ enabled = true, windows = { AuctionHouse = true, Communities = true, Options = true } }, Settings())
    end)

    it("master off: a focused AH and a focused Communities are unbound and hidden; values kept (AC3)", function()
      LoadBoth()
      wow.SetGamepadFocus(ah, true)
      AssertBoundTo("AuctionHouse")
      Change("enabled", false)
      AssertUnbound()
      assert.is_false(IsShowing("AuctionHouse"))
      assert.is_false(wow.PressBumper("RIGHT"))

      Change("enabled", true)
      wow.SetGamepadFocus(comm, true)
      AssertBoundTo("Communities")
      Change("enabled", false)
      AssertUnbound()
      assert.is_false(IsShowing("Communities"))

      -- Focus changes and presses do nothing while the master is off.
      wow.SetGamepadFocus(ah, true)
      AssertUnbound()
      wow.SetGamepadFocus(comm, true)
      AssertUnbound()
      assert.is_false(wow.PressBumper("RIGHT"))
      assert.is_false(wow.PressBumper("LEFT"))
      assert.is_false(IsShowing("AuctionHouse"))
      assert.is_false(IsShowing("Communities"))
      assert.equal("ChatTab", CheckedTab())
      assert.equal(1, ah.selectedTab)
      assert.same({ AuctionHouse = true, Communities = true, Options = true }, Settings().windows)

      -- On again, with the AH's own box off in between: each window follows its own value.
      Settings().windows.AuctionHouse = false
      Change("enabled", true)
      AssertBoundTo("Communities") -- still focused, so it binds at once
      assert.is_true(IsShowing("Communities"))
      wow.PressBumper("RIGHT")
      assert.equal("RosterTab", CheckedTab())
      wow.SetGamepadFocus(ah, true)
      AssertUnbound()
      assert.is_false(IsShowing("AuctionHouse"))
      assert.equal(0, ah.insecureClicks + comm.insecureClicks)
      AssertNoBlizzardComponent()
    end)

    it("Auction House off: AH binds and shows nothing, Communities works; then the reverse (AC4)", function()
      LoadBoth()
      Change(nil, false, "AuctionHouse")
      wow.SetGamepadFocus(ah, true)
      AssertUnbound()
      assert.is_false(IsShowing("AuctionHouse"))
      assert.is_false(wow.PressBumper("RIGHT"))
      assert.same({}, ah.clicks)
      wow.SetGamepadFocus(comm, true)
      AssertBoundTo("Communities")
      wow.PressBumper("RIGHT")
      assert.equal("RosterTab", CheckedTab())

      Change(nil, true, "AuctionHouse")
      Change(nil, false, "Communities")
      AssertUnbound() -- Communities is still focused and was bound
      assert.is_false(IsShowing("Communities"))
      assert.is_false(wow.PressBumper("LEFT"))
      assert.equal("RosterTab", CheckedTab())
      wow.SetGamepadFocus(ah, true)
      AssertBoundTo("AuctionHouse")
      wow.PressBumper("RIGHT")
      assert.same({ 2 }, ah.clicks)
      wow.SetGamepadFocus(comm, true)
      AssertUnbound()
      assert.equal(0, ah.insecureClicks + comm.insecureClicks)
      AssertNoBlizzardComponent()
    end)

    it("AH (fcm) turned off while focused unbinds at once; back on rebinds with icons and targets (AC5)", function()
      LoadBoth()
      wow.SetGamepadFocus(ah, true)
      wow.PressBumper("RIGHT")
      assert.equal(2, ah.selectedTab)
      Change(nil, false, "AuctionHouse")
      AssertUnbound()
      assert.is_false(IsShowing("AuctionHouse"))
      Change(nil, true, "AuctionHouse")
      AssertBoundTo("AuctionHouse")
      assert.is_true(IsShowing("AuctionHouse"))
      assert.equal(ah.Tabs[1], LeftClick("AuctionHouse"):GetAttribute("clickbutton"))
      assert.equal(ah.Tabs[3], RightClick("AuctionHouse"):GetAttribute("clickbutton"))
      wow.PressBumper("RIGHT")
      assert.equal(3, ah.selectedTab)
      AssertNoBlizzardComponent()
    end)

    it("Communities (methods) turned off while focused unbinds at once; back on rebinds (AC5)", function()
      LoadBoth()
      wow.SetGamepadFocus(comm, true)
      Change(nil, false, "Communities")
      AssertUnbound()
      assert.is_false(IsShowing("Communities"))
      Change(nil, true, "Communities")
      AssertBoundTo("Communities")
      assert.is_true(IsShowing("Communities"))
      assert.is_true(Left("Communities"):IsShown())
      assert.is_nil(LeftClick("Communities"):GetAttribute("clickbutton"))
      assert.equal(comm.RosterTab, RightClick("Communities"):GetAttribute("clickbutton"))
      wow.PressBumper("RIGHT")
      assert.equal("RosterTab", CheckedTab())
      AssertNoBlizzardComponent()
    end)

    it("a change in combat is applied after PLAYER_REGEN_ENABLED, nothing blocked (AC6)", function()
      LoadBoth()
      wow.SetGamepadFocus(comm, true)
      EnterCombat()
      local mark = #wow.overrideCalls
      Change(nil, false, "Communities")
      assert.equal(false, Settings().windows.Communities)
      assert.equal(mark, #wow.overrideCalls)
      LeaveCombat()
      AssertUnbound()
      assert.is_false(IsShowing("Communities"))
      EnterCombat()
      Change(nil, true, "Communities")
      assert.equal(mark, #wow.overrideCalls)
      LeaveCombat()
      AssertBoundTo("Communities")
      for _, call in ipairs(wow.overrideCalls) do assert.is_false(call.inCombat) end
      AssertNoBlizzardComponent()
    end)

    it("UpdateCommunitiesTabs while Communities is off changes nothing of Sofabound's", function()
      LoadBoth()
      Change(nil, false, "Communities")
      wow.SetGamepadFocus(comm, true)
      comm.isGuild = false
      comm:UpdateCommunitiesTabs()
      assert.is_nil(Left("Communities"):GetPoint(1))
      assert.is_nil(RightClick("Communities"):GetAttribute("clickbutton"))
      AssertUnbound()
    end)
  end)
end)
