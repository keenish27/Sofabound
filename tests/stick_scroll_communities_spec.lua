-- Right-stick scrolling in the Communities window (spec 022 T3): the Communities entry, noticing the
-- window open and close from its visibility (no events), target picking per display mode, the
-- setting, combat, re-send, the Blizzard guard, the hint, and missing pieces. Uses
-- wow.MakeCommunitiesFrame (a fake CommunitiesFrame with every scroll target path) and the
-- smart-navigation fake.
local wow = require("tests.wow_stubs")

local HINT_ATLAS = "gamepad-xbox1-stick-updown-flat-normal"
local KEY = "Communities"
local COMBAT = 0 -- Enum.AddOnRestrictionType.Combat

describe("StickScroll: the Communities window (spec 022 T3)", function()
  local ns, StickScroll, cf
  local watched -- every scroll object the fake was built with, checked in after_each

  --- Builds the fake window and remembers its scroll objects (before a test removes any).
  local function MakeWindow(mode)
    local frame = wow.MakeCommunitiesFrame(mode)
    local info = frame.GuildDetailsFrame.Info
    watched = { frame.Chat.MessageFrame, info.DetailsFrame, info.MOTDScrollFrame }
    for _, list in ipairs({ frame.CommunitiesList, frame.MemberList, frame.ApplicantList,
      frame.GuildBenefitsFrame.Perks, frame.GuildBenefitsFrame.Rewards, frame.GuildDetailsFrame.News }) do
      watched[#watched + 1] = list.ScrollBox
    end
    return frame
  end

  local function Calls() return wow.smartNavigationScrollCalls end
  local function ClearCalls() wow.smartNavigationScrollCalls = {} end
  local function Poll() wow.AdvanceTime(StickScroll.POLL_INTERVAL + 0.01) end
  local function Registered() return StickScroll.GetRegisteredTarget(KEY) end
  local function RegisteredScroll() local t = Registered() return t and t.scroll end
  local function Hint() return StickScroll.GetHint(KEY) end

  -- Scroll objects by name, read from the fake at call time.
  local function Members() return cf.MemberList.ScrollBox end
  local function Messages() return cf.Chat.MessageFrame end
  local function Info() return cf.GuildDetailsFrame.Info end

  --- Exactly one new call since the last ClearCalls, for `frame` (default CommunitiesFrame) and
  --  `scroll` (nil: a clear), allowed.
  local function AssertOneCall(scroll, message, frame)
    assert.equal(1, #Calls(), message)
    local call = Calls()[1]
    assert.equal(frame or cf, call.frame, message)
    assert.equal(scroll, call.box, message)
    assert.is_nil(call.refused, message)
    ClearCalls()
  end

  local function AssertNoCall(message) assert.same({}, Calls(), message) end

  local function EnterCombat()
    wow.FireEvent("PLAYER_REGEN_DISABLED")
    wow.inCombat = true
  end

  local function LeaveCombat()
    wow.inCombat = false
    wow.FireEvent("PLAYER_REGEN_ENABLED")
  end

  local function SetMouse(mouse)
    wow.SetInputStyle(mouse and "Mkb" or "Gamepad")
    wow.FireEvent("INPUT_DEVICE_INTERFACE_TRANSITION")
  end

  local function SetWindow(key, on)
    ns.db.stickScroll.windows[key] = on
    StickScroll.SettingsChanged()
  end

  local function SetMaster(on)
    ns.db.stickScroll.enabled = on
    StickScroll.SettingsChanged()
  end

  --- Every target scrollable: ScrollBoxes and ScrollFrames 100 pixels, the chat 10 lines.
  local function SetRanges()
    for _, list in ipairs({ cf.CommunitiesList, cf.MemberList, cf.ApplicantList, cf.GuildBenefitsFrame.Perks,
      cf.GuildBenefitsFrame.Rewards, cf.GuildDetailsFrame.News }) do
      wow.SetListScroll(list, 100, 0)
    end
    wow.SetScrollFrameRange(Info().DetailsFrame, 100)
    wow.SetScrollFrameRange(Info().MOTDScrollFrame, 100)
    wow.SetMessageFrameRange(Messages(), 10)
  end

  --- The window opens: shown, and Blizzard creates its panel. Nothing is polled.
  local function Show()
    cf:Show()
    wow.SetSmartNavigationPanel(cf, true)
  end

  --- The window closes: hidden, and Blizzard drops its panel (SmartNavigation.lua:816-817, :869-898).
  local function Hide()
    cf:Hide()
    wow.SetSmartNavigationPanel(cf, false)
  end

  local function Focus() wow.SetGamepadFocus(cf, true) end

  --- Fresh addon in the gamepad style with smart navigation; Blizzard_Communities loads and creates
  --  the (hidden) window in `opts.mode` (default ROSTER). `opts.prepare(cf)` runs before the load.
  local function Start(opts)
    opts = opts or {}
    ns = wow.LoadAddon()
    StickScroll = ns.StickScroll
    wow.InstallGamepadUI()
    wow.SetInputStyle("Gamepad")
    wow.MakeSmartNavigation()
    wow.knownAtlases[HINT_ATLAS] = true
    wow.FireEvent("ADDON_LOADED", wow.ADDON_NAME)
    cf = MakeWindow(opts.mode or "ROSTER")
    SetRanges()
    if opts.prepare then opts.prepare(cf) end
    wow.loadedAddOns.Blizzard_Communities = true
    wow.FireEvent("ADDON_LOADED", "Blizzard_Communities")
  end

  --- Start, then the window opens and one poll runs (the first registration is cleared).
  local function StartOpen(opts)
    Start(opts)
    Show()
    Poll()
    ClearCalls()
  end

  after_each(function()
    assert.same({}, wow.blocked) -- no call was ever refused (made in combat)
    assert.same({}, wow.smartNavigationCalls)
    assert.same({}, wow.smartNavigationWrites)
    assert.same({}, wow.clubAPIReads) -- no Club or guild API (AC12)
    -- Sofabound never scrolls anything itself (AC3).
    for _, scroll in ipairs(watched or {}) do
      assert.same({}, scroll.scrollCalls or scroll.percentageCalls)
    end
    cf, watched = nil, nil
  end)

  describe("the entry", function()
    it("is registered after the Auction House with the Communities settings and no events", function()
      ns = wow.LoadAddon()
      local windows = ns.StickScroll.GetWindows()
      assert.equal(2, #windows)
      assert.equal("AuctionHouse", windows[1].key)
      local entry = windows[2]
      assert.equal("Communities", entry.key)
      assert.equal("Communities", entry.displayName)
      assert.equal("Blizzard_Communities", entry.addon)
      assert.equal("CommunitiesFrame", entry.frameName)
      assert.equal("Communities", entry.focusKey)
      assert.equal("stickScroll", entry.dbKey)
      assert.is_nil(entry.openEvent)
      assert.is_nil(entry.closeEvent)
      assert.is_nil(entry.IsBlocked)
    end)

    it("IsEnabled follows the master and the Communities child only", function()
      ns = wow.LoadAndInit()
      local entry = ns.StickScroll.GetWindows()[2]
      assert.is_true(entry.IsEnabled())
      ns.db.stickScroll.windows.AuctionHouse = false
      assert.is_true(entry.IsEnabled())
      ns.db.stickScroll.windows.Communities = false
      assert.is_false(entry.IsEnabled())
      ns.db.stickScroll.windows.Communities = true
      ns.db.stickScroll.enabled = false
      assert.is_false(entry.IsEnabled())
      ns.db.stickScroll = nil
      assert.is_true(entry.IsEnabled())
    end)

    it("resolves the main targets in spec order and the extras, each with its kind", function()
      ns = wow.LoadAddon()
      cf = MakeWindow()
      local targets = ns.StickScroll.GetWindows()[2].Lists(cf)
      local main = {
        { cf.Chat, Messages(), cf.Chat.ScrollBar, "ScrollingMessageFrame" },
        { cf.MemberList, Members(), cf.MemberList.ScrollBar, "ScrollBox" },
        { cf.ApplicantList, cf.ApplicantList.ScrollBox, cf.ApplicantList.ScrollBar, "ScrollBox" },
        { cf.GuildBenefitsFrame.Perks, cf.GuildBenefitsFrame.Perks.ScrollBox, cf.GuildBenefitsFrame.Perks.ScrollBar,
          "ScrollBox" },
        { cf.GuildDetailsFrame.News, cf.GuildDetailsFrame.News.ScrollBox, cf.GuildDetailsFrame.News.ScrollBar,
          "ScrollBox" },
        { Info().DetailsFrame, Info().DetailsFrame, Info().DetailsFrame.ScrollBar, "ScrollFrame" },
      }
      local extra = {
        { cf.GuildBenefitsFrame.Rewards, cf.GuildBenefitsFrame.Rewards.ScrollBox,
          cf.GuildBenefitsFrame.Rewards.ScrollBar, "ScrollBox" },
        { Info().MOTDScrollFrame, Info().MOTDScrollFrame, Info().MOTDScrollFrame.ScrollBar, "ScrollFrame" },
        { cf.CommunitiesList, cf.CommunitiesList.ScrollBox, cf.CommunitiesList.ScrollBar, "ScrollBox" },
      }
      for name, expected in pairs({ main = main, extra = extra }) do
        assert.equal(#expected, #targets[name], name)
        for i, want in ipairs(expected) do
          local got = targets[name][i]
          local message = name .. " " .. i
          assert.equal(want[1], got.container, message)
          assert.equal(want[2], got.scroll, message)
          assert.equal(want[3], got.bar, message)
          assert.equal(want[4], got.kind, message)
        end
      end
      -- New tables on every call.
      assert.are_not.equal(targets.main[1], ns.StickScroll.GetWindows()[2].Lists(cf).main[1])
    end)

    it("skips missing paths quietly", function()
      ns = wow.LoadAddon()
      cf = MakeWindow()
      local entry = ns.StickScroll.GetWindows()[2]
      local saved = { chat = cf.Chat, details = cf.GuildDetailsFrame }
      cf.Chat = nil
      cf.GuildDetailsFrame = "not a frame"
      local targets = entry.Lists(cf)
      assert.equal(3, #targets.main)
      assert.equal(cf.MemberList, targets.main[1].container)
      assert.equal(2, #targets.extra)
      assert.equal(cf.CommunitiesList, targets.extra[2].container)
      assert.same({ main = {}, extra = {} }, entry.Lists({}))
      cf.Chat, cf.GuildDetailsFrame = saved.chat, saved.details
    end)
  end)

  describe("setup (AC13 load-on-demand)", function()
    it("is not set up before Blizzard_Communities loads; nothing is sent", function()
      ns = wow.LoadAddon()
      StickScroll = ns.StickScroll
      wow.InstallGamepadUI()
      wow.SetInputStyle("Gamepad")
      wow.MakeSmartNavigation()
      wow.FireEvent("ADDON_LOADED", wow.ADDON_NAME)
      cf = MakeWindow()
      Show()
      wow.AdvanceTime(1)
      assert.is_nil(StickScroll.GetStatus(KEY))
      AssertNoCall()
    end)

    it("sets up when Blizzard_Communities loads; a hidden window gets no call, and the poll watches it", function()
      Start()
      assert.equal("done", StickScroll.GetStatus(KEY))
      assert.is_false(Hint():IsShown())
      AssertNoCall()
      assert.is_true(StickScroll.IsPolling())
    end)

    it("sets up from initialization when Blizzard_Communities has already loaded", function()
      ns = wow.LoadAddon()
      StickScroll = ns.StickScroll
      wow.InstallGamepadUI()
      wow.SetInputStyle("Gamepad")
      wow.MakeSmartNavigation()
      cf = MakeWindow("ROSTER")
      SetRanges()
      Show()
      wow.loadedAddOns.Blizzard_Communities = true
      wow.FireEvent("ADDON_LOADED", wow.ADDON_NAME)
      assert.equal("done", StickScroll.GetStatus(KEY))
      AssertOneCall(Members()) -- the setup sync sees the window visible
    end)

    it("is skipped quietly without CommunitiesFrame; the Auction House still works", function()
      ns = wow.LoadAddon()
      StickScroll = ns.StickScroll
      wow.InstallGamepadUI()
      wow.SetInputStyle("Gamepad")
      wow.MakeSmartNavigation()
      wow.FireEvent("ADDON_LOADED", wow.ADDON_NAME)
      wow.loadedAddOns.Blizzard_Communities = true
      assert.has_no.errors(function() wow.FireEvent("ADDON_LOADED", "Blizzard_Communities") end)
      assert.equal("skipped", StickScroll.GetStatus(KEY))
      local ah = wow.MakeAuctionHouse()
      local lists = wow.MakeAuctionHouseLists(ah)
      wow.SetAuctionHouseListShown(lists.browse, true)
      wow.SetListScroll(lists.browse, 1000, 0)
      wow.SetSmartNavigationPanel(ah, true)
      wow.loadedAddOns.Blizzard_AuctionHouseUI = true
      wow.FireEvent("AUCTION_HOUSE_SHOW")
      wow.FireEvent("ADDON_LOADED", "Blizzard_AuctionHouseUI")
      AssertOneCall(lists.browse.ScrollBox, nil, ah)
      Poll()
      AssertNoCall()
    end)
  end)

  describe("the call (AC1)", function()
    it("Roster shown: the next poll registers (CommunitiesFrame, MemberList.ScrollBox) once", function()
      Start()
      Show()
      AssertNoCall("no event: nothing until the poll")
      Poll()
      AssertOneCall(Members())
      assert.equal(cf.MemberList, StickScroll.GetRegisteredList(KEY))
      assert.equal(Members(), wow.GetSmartNavigationPanel(cf).currentScrollFrame)
      for _ = 1, 5 do Poll() end
      StickScroll.SettingsChanged()
      AssertNoCall("no further call while nothing changes")
    end)

    it("the focus callback registers at once, without waiting for the poll (AC4)", function()
      Start()
      Show()
      Focus()
      AssertOneCall(Members())
    end)

    it("the scroll object is read at call time", function()
      StartOpen()
      local other = CreateFrame("Frame", nil, cf.MemberList)
      other.percentageCalls = {}
      other.GetDerivedScrollRange = function() return 100 end
      cf.MemberList.ScrollBox = other
      Poll()
      AssertOneCall(other)
    end)
  end)

  describe("which target (AC2)", function()
    local modes = {
      { "CHAT", Messages, "ScrollingMessageFrame" },
      { "ROSTER", Members, "ScrollBox" },
      { "GUILD_APPLICANT_LIST", function() return cf.ApplicantList.ScrollBox end, "ScrollBox" },
      { "COMMUNITY_APPLICANT_LIST", function() return cf.ApplicantList.ScrollBox end, "ScrollBox" },
      { "GUILD_BENEFITS", function() return cf.GuildBenefitsFrame.Perks.ScrollBox end, "ScrollBox" },
      { "GUILD_INFO", function() return cf.GuildDetailsFrame.News.ScrollBox end, "ScrollBox" },
      { "MINIMIZED", Messages, "ScrollingMessageFrame" },
    }
    for _, case in ipairs(modes) do
      it(case[1] .. " -> its main target", function()
        Start({ mode = case[1] })
        Show()
        Poll()
        AssertOneCall(case[2]())
        assert.equal(case[3], Registered().kind)
      end)
    end

    for _, mode in ipairs({ "GUILD_FINDER", "COMMUNITY_FINDER", "INVITATION", "TICKET",
      "GUILD_PREFERRED_PLAY_SETTINGS" }) do
      it(mode .. " with only the left list visible -> no main target", function()
        Start({ mode = mode })
        Show()
        Poll()
        AssertNoCall()
        assert.is_nil(Registered())
      end)
    end

    it("Guild Info without the news -> the guild info text (a ScrollFrame)", function()
      Start({ mode = "GUILD_INFO", prepare = function(frame) frame.GuildDetailsFrame.News:Hide() end })
      Show()
      Poll()
      AssertOneCall(Info().DetailsFrame)
      assert.equal("ScrollFrame", Registered().kind)
    end)

    local cursorCases = {
      { "rewards", "GUILD_BENEFITS", function() return cf.GuildBenefitsFrame.Rewards.rows[1] end,
        function() return cf.GuildBenefitsFrame.Rewards.ScrollBox end },
      { "the MOTD", "GUILD_INFO", function() return Info().MOTDScrollFrame.rows[1] end,
        function() return Info().MOTDScrollFrame end },
      { "the left list", "ROSTER", function() return cf.CommunitiesList.rows[2] end,
        function() return cf.CommunitiesList.ScrollBox end },
      { "the member list beside chat", "CHAT", function() return cf.MemberList.rows[3] end, Members },
      { "the left list in the finder", "GUILD_FINDER", function() return cf.CommunitiesList.rows[1] end,
        function() return cf.CommunitiesList.ScrollBox end },
    }
    for _, case in ipairs(cursorCases) do
      it("the cursor in " .. case[1] .. " -> that target; back out -> the main target", function()
        StartOpen({ mode = case[2] })
        local main = RegisteredScroll()
        wow.SetSmartNavigationButton(case[3]())
        Poll()
        AssertOneCall(case[4]())
        wow.SetSmartNavigationButton(CreateFrame("Button", nil, cf))
        Poll()
        AssertOneCall(main) -- nil (a clear) when the mode has no main target
      end)
    end

    it("the cursor in a hidden target doesn't pick it", function()
      StartOpen({ mode = "ROSTER" })
      wow.SetSmartNavigationButton(cf.GuildBenefitsFrame.Rewards.rows[1]) -- Benefits hidden in Roster
      Poll()
      AssertNoCall()
      assert.equal(Members(), RegisteredScroll())
    end)

    it("switching tabs: the next poll replaces the old target with the new one", function()
      StartOpen({ mode = "ROSTER" })
      wow.SetCommunitiesMode(cf, "GUILD_BENEFITS")
      Poll()
      AssertOneCall(cf.GuildBenefitsFrame.Perks.ScrollBox)
      wow.SetCommunitiesMode(cf, "CHAT")
      Poll()
      AssertOneCall(Messages())
      wow.SetCommunitiesMode(cf, "GUILD_FINDER")
      Poll()
      AssertOneCall(nil)
    end)
  end)

  describe("showing and closing without events (AC4)", function()
    it("hidden: one nil call on the next poll, the target forgotten; shown: registered again", function()
      StartOpen()
      Hide()
      AssertNoCall("nothing before the poll")
      Poll()
      AssertOneCall(nil)
      assert.is_nil(Registered())
      assert.is_nil(StickScroll.GetRegisteredList(KEY))
      Poll()
      AssertNoCall()
      Show()
      Poll()
      AssertOneCall(Members())
    end)

    it("the guard is reset for the next visit", function()
      StartOpen()
      Hide()
      Poll()
      ClearCalls()
      -- On the next visit Blizzard already owns the window's scrolling before our first call.
      wow.SetSmartNavigationActiveFrame(cf)
      wow.SetSmartNavigationScrolling(true)
      Show()
      Poll()
      AssertNoCall("the guard was checked again and found Blizzard owning it")
    end)

    it("hidden with nothing registered makes no call", function()
      StartOpen({ mode = "GUILD_FINDER" })
      Hide()
      Poll()
      AssertNoCall()
    end)

    it("hidden in combat: no call, then one nil after PLAYER_REGEN_ENABLED", function()
      StartOpen()
      EnterCombat()
      Hide()
      Poll()
      Poll()
      AssertNoCall()
      assert.is_nil(Registered())
      assert.is_true(StickScroll.IsPolling())
      LeaveCombat()
      AssertOneCall(nil)
      Poll()
      AssertNoCall()
    end)

    it("hidden in combat with no poll before the end of combat: one nil after it", function()
      StartOpen()
      EnterCombat()
      Hide()
      LeaveCombat()
      AssertOneCall(nil)
    end)

    it("hidden and shown again in combat: no clear after combat, the target registers instead", function()
      StartOpen()
      EnterCombat()
      Hide()
      Poll()
      Show()
      Poll()
      AssertNoCall()
      LeaveCombat()
      AssertOneCall(Members())
    end)

    it("the poll stops in the mouse style once nothing is registered, and resumes in the gamepad style", function()
      StartOpen()
      Hide()
      Poll()
      ClearCalls()
      SetMouse(true)
      assert.is_false(StickScroll.IsPolling())
      SetMouse(false)
      assert.is_true(StickScroll.IsPolling())
      AssertNoCall()
    end)

    it("opened in the mouse style, then the gamepad style: registers on the switch", function()
      Start()
      SetMouse(true)
      Show()
      wow.AdvanceTime(1)
      AssertNoCall()
      SetMouse(false)
      AssertOneCall(Members())
    end)
  end)

  describe("clearing and restoring (AC5)", function()
    local cases = {
      { "the master off", function() SetMaster(false) end, function() SetMaster(true) end, true },
      { "the Communities child off", function() SetWindow("Communities", false) end,
        function() SetWindow("Communities", true) end, true },
      { "the mouse style", function() SetMouse(true) end, function() SetMouse(false) end, true },
      { "no visible target", function() wow.SetCommunitiesMode(cf, "GUILD_FINDER") end,
        function() wow.SetCommunitiesMode(cf, "ROSTER") end, false },
    }
    for _, case in ipairs(cases) do
      local name, off, on, immediate = case[1], case[2], case[3], case[4]
      it(name .. ": one nil call, then the target again", function()
        StartOpen()
        off()
        if not immediate then Poll() end
        AssertOneCall(nil)
        Poll()
        AssertNoCall()
        on()
        if not immediate then Poll() end
        AssertOneCall(Members())
      end)
    end

    it("the Auction House child doesn't affect Communities, and the reverse", function()
      StartOpen()
      local ah = wow.MakeAuctionHouse()
      local lists = wow.MakeAuctionHouseLists(ah)
      wow.SetAuctionHouseListShown(lists.browse, true)
      wow.SetListScroll(lists.browse, 1000, 0)
      wow.SetSmartNavigationPanel(ah, true)
      wow.loadedAddOns.Blizzard_AuctionHouseUI = true
      wow.FireEvent("AUCTION_HOUSE_SHOW")
      wow.FireEvent("ADDON_LOADED", "Blizzard_AuctionHouseUI")
      AssertOneCall(lists.browse.ScrollBox, "the AH registers its own", ah)
      SetWindow("AuctionHouse", false)
      AssertOneCall(nil, "only the AH clears", ah)
      assert.equal(Members(), RegisteredScroll())
      SetWindow("AuctionHouse", true)
      AssertOneCall(lists.browse.ScrollBox, nil, ah)
      SetWindow("Communities", false)
      AssertOneCall(nil, "only Communities clears")
      assert.equal(lists.browse, StickScroll.GetRegisteredList("AuctionHouse"))
      SetWindow("Communities", true)
      AssertOneCall(Members())
      -- Two separate registrations: one panel each.
      assert.equal(Members(), wow.GetSmartNavigationPanel(cf).currentScrollFrame)
      assert.equal(lists.browse.ScrollBox, wow.GetSmartNavigationPanel(ah).currentScrollFrame)
    end)
  end)

  describe("combat, the restriction, re-send and the guard (AC6)", function()
    it("nothing is sent in combat; PLAYER_REGEN_ENABLED applies the latest state in one call", function()
      StartOpen()
      EnterCombat()
      wow.SetCommunitiesMode(cf, "GUILD_BENEFITS")
      Poll()
      SetWindow("Communities", false)
      SetWindow("Communities", true)
      wow.SetCommunitiesMode(cf, "CHAT")
      Poll()
      AssertNoCall()
      assert.equal(Members(), RegisteredScroll(), "frozen")
      LeaveCombat()
      AssertOneCall(Messages())
    end)

    it("combat lockdown alone blocks the call too", function()
      Start()
      wow.inCombat = true
      Show()
      Poll()
      AssertNoCall()
      wow.inCombat = false
      Poll()
      AssertOneCall(Members())
    end)

    it("the Combat addon restriction blocks every call; the next poll catches up in one call", function()
      StartOpen()
      wow.InstallRestrictedActions()
      wow.SetAddOnRestriction(COMBAT, true)
      wow.SetCommunitiesMode(cf, "CHAT")
      Poll()
      Hide()
      Poll()
      Show()
      Poll()
      AssertNoCall()
      wow.SetAddOnRestriction(COMBAT, false)
      Poll()
      AssertOneCall(Messages())
    end)

    it("re-send: active on a fresh empty panel, the next poll sends again once and the flag turns on", function()
      StartOpen()
      wow.SetSmartNavigationPanel(cf, false)
      wow.SetSmartNavigationActiveFrame(cf) -- a new, empty panel: flag off
      assert.is_false(StickScroll.BlizzardScrolling())
      Poll()
      AssertOneCall(Members())
      assert.is_true(StickScroll.BlizzardScrolling())
      Poll()
      AssertNoCall()
    end)

    it("re-send at most once per poll tick, never from events", function()
      StartOpen()
      wow.SetSmartNavigationPanel(cf, false)
      wow.SetSmartNavigationActiveFrame(cf) -- a new, empty panel: flag off
      StickScroll.SettingsChanged()
      Focus()
      AssertNoCall("events don't re-send")
      wow.AdvanceTime(StickScroll.POLL_INTERVAL / 2)
      AssertNoCall("not before the poll tick")
      Poll()
      AssertOneCall(Members())
      Poll()
      AssertNoCall()
    end)

    it("the guard: Blizzard owning the window at the visit's first call -> no call all visit, no hint", function()
      Start({ prepare = function(frame)
        wow.SetSmartNavigationActiveFrame(frame)
        wow.SetSmartNavigationScrolling(true)
      end })
      Show()
      Focus()
      Poll()
      wow.SetCommunitiesMode(cf, "CHAT")
      Poll()
      wow.SetSmartNavigationScrolling(false)
      Poll()
      AssertNoCall()
      assert.is_nil(Registered())
      assert.is_false(Hint():IsShown())
      Hide()
      Poll()
      AssertNoCall("no clear either")
    end)
  end)

  describe("the hint (AC7)", function()
    local function Thumb(bar) return bar.Track.Thumb end

    it("shows on the registered target's thumb with the Communities focus key", function()
      StartOpen()
      local thumb = Thumb(cf.MemberList.ScrollBar)
      thumb:SetFrameStrata("MEDIUM")
      Focus()
      local hint = Hint()
      assert.is_true(hint:IsVisible())
      assert.same({ { "CENTER", thumb, "CENTER", 0, 0 } }, hint.points)
      assert.equal("HIGH", hint:GetFrameStrata())
      assert.equal(HINT_ATLAS, hint.tex:GetAtlas())
      assert.is_true(ns.TabSwitch.IsControllerFocused("Communities"))
    end)

    it("moves to the chat bar (a sibling of the message frame), one strata above its HIGH", function()
      StartOpen({ mode = "CHAT" })
      local thumb = Thumb(cf.Chat.ScrollBar)
      thumb:SetFrameStrata("HIGH")
      Focus()
      assert.same({ { "CENTER", thumb, "CENTER", 0, 0 } }, Hint().points)
      assert.equal("DIALOG", Hint():GetFrameStrata())
    end)

    it("hidden when focus is lost; the registration stays", function()
      StartOpen()
      Focus()
      assert.is_true(Hint():IsShown())
      wow.SetGamepadFocus(nil, false)
      assert.is_false(Hint():IsShown())
      AssertNoCall()
      assert.equal(Members(), RegisteredScroll())
    end)

    it("hidden for another window's focus key", function()
      StartOpen()
      ns.TabSwitch.IsControllerFocused = function(key) return key == "AuctionHouse" end
      Poll()
      StickScroll.SettingsChanged()
      assert.is_false(Hint():IsShown())
    end)

    it("hidden when the MOTD's thumb is hidden", function()
      StartOpen({ mode = "GUILD_INFO" })
      Focus()
      wow.SetSmartNavigationButton(Info().MOTDScrollFrame.rows[1])
      Poll()
      AssertOneCall(Info().MOTDScrollFrame)
      assert.is_true(Hint():IsShown())
      Thumb(Info().MOTDScrollFrame.ScrollBar):Hide()
      Poll()
      assert.is_false(Hint():IsShown())
      assert.equal(Info().MOTDScrollFrame, RegisteredScroll())
    end)

    it("hidden at range 0 (chat with no scrollback; a member list that fits)", function()
      StartOpen({ mode = "CHAT" })
      Focus()
      assert.is_true(Hint():IsShown())
      wow.SetMessageFrameRange(Messages(), 0)
      Poll()
      assert.is_false(Hint():IsShown())
      AssertNoCall("still registered")
      wow.SetMessageFrameRange(Messages(), 1)
      Poll()
      assert.is_true(Hint():IsShown())
      wow.SetCommunitiesMode(cf, "ROSTER")
      wow.SetListScroll(cf.MemberList, 0, 0)
      Poll()
      AssertOneCall(Members())
      assert.is_false(Hint():IsShown())
    end)

    it("hidden while the guard is \"blizzard\"", function()
      Start({ prepare = function(frame)
        wow.SetSmartNavigationActiveFrame(frame)
        wow.SetSmartNavigationScrolling(true)
      end })
      Show()
      Focus()
      Poll()
      assert.is_false(Hint():IsShown())
    end)
  end)

  describe("missing pieces (AC13)", function()
    it("a missing member list in Roster: nothing to register, no error", function()
      Start({ prepare = function(frame) frame.MemberList = nil end })
      Show()
      assert.has_no.errors(Poll)
      AssertNoCall()
    end)

    it("chat without its message frame falls through to the member list beside it", function()
      Start({ mode = "CHAT", prepare = function(frame) frame.Chat.MessageFrame = nil end })
      Show()
      Poll()
      AssertOneCall(Members())
    end)

    it("a message frame without its range read or with a spoiled flag is skipped", function()
      Start({ mode = "MINIMIZED", prepare = function(frame) frame.Chat.MessageFrame.GetMaxScrollRange = nil end })
      Show()
      Poll()
      AssertNoCall()
      Messages().GetMaxScrollRange = function(self) return self.maxScrollRange end
      Poll()
      AssertOneCall(Messages())
      Messages().isScrollingMessageFrame = nil -- would be taken for a ScrollBox: skipped
      Poll()
      AssertOneCall(nil)
    end)

    it("the window removed after setup: cleared without a call on a missing window", function()
      StartOpen()
      local saved = cf
      _G.CommunitiesFrame = nil
      assert.has_no.errors(Poll)
      AssertNoCall()
      assert.is_nil(Registered())
      cf = saved
    end)

    it("a raising IsVisible on the window counts as hidden", function()
      StartOpen()
      cf.IsVisible = function() error("boom") end
      Poll()
      AssertOneCall(nil)
      cf.IsVisible = nil
    end)

    it("reads no Club or guild API and calls nothing on the window", function()
      StartOpen({ mode = "CHAT" })
      Focus()
      Hide()
      Poll()
      Show()
      Poll()
      assert.same({}, wow.clubAPIReads)
      assert.same({ "FocusGamepad" }, cf.calls) -- only the test's own focus change
    end)
  end)
end)
