-- What's New opening by itself (spec 041): when it does, what holds it back, what counts as seen, and the grey Close.
local wow = require("tests.wow_stubs")

local COMBAT_RESTRICTION = 0 -- Enum.AddOnRestrictionType.Combat

describe("What's New by itself (spec 041)", function()
  local ns, Window

  local function F() return _G.SofaboundWhatsNewWindow end
  local function Shown() return Window.IsShown() end
  local function Seen() return _G.SofaboundDB.whatsNew.seen end
  local function Current() return ns.WhatsNewNotes.NOTES.version end
  local function EnterWorld(login, reload) wow.FireEvent("PLAYER_ENTERING_WORLD", login == true, reload == true) end

  -- Loads the addon with `db` as its saved data, up to but not into the world. opts: before() (runs before
  -- ADDON_LOADED), style (the input style).
  local function Load(db, opts)
    opts = opts or {}
    ns = wow.LoadAddon({ savedVariables = { SofaboundDB = db, SofaboundCharDB = { rings = { list = {
      { id = "1", slices = { { kind = "item", id = 111 } } },
    } } } } })
    wow.InstallGamepadUI()
    wow.SetInputStyle(opts.style or "Gamepad")
    wow.InstallRestrictedActions()
    wow.InstallMacros()
    wow.InstallActionBar()
    wow.MakeGamepadActionBar()
    wow.AllowBarReads()
    for _, atlas in ipairs({ "checkbox-minimal", "checkmark-minimal", "checkmark-minimal-disabled" }) do
      wow.knownAtlases[atlas] = true
    end
    if opts.before then opts.before() end
    wow.FireEvent("ADDON_LOADED", wow.ADDON_NAME)
    wow.MakeGameTooltip()
    Window = ns.WhatsNew
    wow.navigationBinds = true
  end

  local function Login(db, opts)
    Load(db, opts)
    EnterWorld(true)
  end

  -- The next login on any character, with the account's data as it is now.
  local function LoginAgain() Login(_G.SofaboundDB) end

  local function AssertStaysClosed()
    for _ = 1, 20 do
      wow.AdvanceTime(0.5)
      assert.is_false(Shown())
    end
  end

  -- Logs in as after an update, until the window is open. `past`: also past its grey second.
  local function OpenByItself(past)
    Login({})
    wow.AdvanceTime(2)
    assert.is_true(Shown())
    if past then wow.AdvanceTime(1) end
  end

  local function EnterCombat()
    wow.FireEvent("PLAYER_REGEN_DISABLED")
    wow.inCombat = true
  end
  local function LeaveCombat()
    wow.inCombat = false
    wow.FireEvent("PLAYER_REGEN_ENABLED")
  end

  local function Ticked() return F().checkbox.check.tick:IsShown() end

  -- `waiting`: Close and the checkbox are still grey.
  local function AssertGuarded(waiting)
    local button = F().bottomClose
    assert.is_true(Shown())
    assert.equal(not waiting, button:IsEnabled())
    assert.equal(not waiting, button.keyIcon:IsShown())
    assert.equal(not waiting, F().checkIcon:IsShown())
    assert.same(waiting and { 0.5, 0.5, 0.5, 1 } or { 1, 0.82, 0, 1 }, F().checkbox.label.textColor)
    assert.equal(waiting and "checkmark-minimal-disabled" or "checkmark-minimal", F().checkbox.check.tick:GetAtlas())
    assert.same({ "TOPLEFT", F(), "TOPLEFT", 32, -352 }, { F().checkbox:GetPoint(1) })
    if waiting then assert.same({ "CENTER", button, "CENTER", 0, 0 }, { button.label:GetPoint(1) }) end
    assert.equal("CLICK SofaboundWhatsNew_KeyA:LeftButton", GetBindingAction("PAD1", true)) -- taken either way
    assert.equal("CLICK SofaboundWhatsNew_KeyX:LeftButton", GetBindingAction("PAD3", true))
  end

  after_each(function()
    assert.same({}, wow.blocked)
    assert.same({}, wow.errors)
  end)

  describe("once after an update (AC1-AC3)", function()
    local UPDATES = {
      ["data from before What's New"] = function() return { schemaVersion = 1 } end,
      ["an older version seen"] = function() return { whatsNew = { enabled = true, seen = "0.9.10" } } end,
      ["0.12.0's notes seen"] = function() return { whatsNew = { enabled = true, seen = "0.12.0" } } end,
    }
    for name, NewData in pairs(UPDATES) do
      it(name .. ": opens 2 seconds after login, and never again once closed", function()
        Login(NewData())
        wow.AdvanceTime(1.9)
        assert.is_false(Shown())
        wow.AdvanceTime(0.1)
        assert.is_true(Shown())
        assert.is_true(Window.HoldsKeys())
        wow.AdvanceTime(1)
        wow.PressKey("PAD1")
        assert.equal(Current(), Seen())
        AssertStaysClosed()
        LoginAgain()
        AssertStaysClosed()
        Load(_G.SofaboundDB)
        EnterWorld(false, true)
        AssertStaysClosed()
      end)
    end

    it("opens after a reload too", function()
      Load({})
      EnterWorld(false, true)
      wow.AdvanceTime(2)
      assert.is_true(Shown())
    end)

    it("never on a first install, then or at the next login", function()
      Login(nil)
      assert.same({ enabled = true, seen = Current() }, _G.SofaboundDB.whatsNew)
      AssertStaysClosed()
      LoginAgain()
      AssertStaysClosed()
    end)

    it("not for a newer addon version without notes, nor when newer notes were seen", function()
      local current = wow.LoadAddon().WhatsNewNotes.NOTES.version
      local major, minor, patch = current:match("^(%d+)%.(%d+)%.(%d+)$")
      local addon = major .. "." .. minor .. "." .. (patch + 1)
      for _, seen in ipairs({ current, major .. "." .. (minor + 1) .. ".0" }) do
        Login({ whatsNew = { enabled = true, seen = seen } }, { before = function()
          _G.C_AddOns.GetAddOnMetadata = function() return addon end
        end })
        AssertStaysClosed()
        Window.Open()
        Window.Close()
        assert.equal(seen, Seen()) -- never lowered
      end
    end)
  end)

  describe("what counts as seen", function()
    local CLOSES = {
      A = function() wow.PressKey("PAD1") end,
      B = function() wow.PressKey("PAD2") end,
      ["the button"] = function() F().bottomClose:Click() end,
      ["the close X"] = function() F().CloseButton:Click() end,
      Escape = function() wow.CloseSpecialWindows() end,
      Settings = function() ns.SettingsWindow.Open() end,
      ["the ring editor"] = function() ns.RingEditor.Open("1") end,
      ["Alt-Z"] = function() -- the parent hides, then the window with it
        UIParent:Hide()
        wow.CloseSpecialWindows()
        assert.is_nil(Seen())
        wow.AdvanceTime(0)
        UIParent:Show()
      end,
      ["a close while the parent is hidden"] = function()
        UIParent:Hide()
        wow.AdvanceTime(1)
        Window.Close()
        UIParent:Show()
      end,
    }
    for name, close in pairs(CLOSES) do
      it("closing it with " .. name .. " does", function()
        OpenByItself(true)
        assert.is_nil(Seen())
        close()
        assert.is_false(Shown())
        assert.equal(Current(), Seen())
        ns.SettingsWindow.Close()
        ns.RingEditor.Close()
        AssertStaysClosed()
      end)
    end

    it("a parent that only hides, as for a movie, doesn't", function()
      OpenByItself(true)
      UIParent:Hide()
      wow.AdvanceTime(5)
      UIParent:Show()
      wow.AdvanceTime(5)
      assert.is_nil(Seen())
      AssertGuarded(false)
    end)

    it("a loading screen doesn't: it opens at the next login only, also when a movie had hidden it", function()
      for _, hidden in ipairs({ false, true }) do
        OpenByItself(true)
        if hidden then UIParent:Hide() end
        wow.FireEvent("LOADING_SCREEN_ENABLED")
        EnterWorld()
        UIParent:Show()
        AssertStaysClosed()
        assert.is_nil(Seen())
        LoginAgain()
        wow.AdvanceTime(2)
        assert.is_true(Shown())
      end
    end)

    it("reloading or logging out with it open doesn't", function()
      OpenByItself(true)
      Load(_G.SofaboundDB)
      EnterWorld(false, true)
      wow.AdvanceTime(2)
      assert.is_true(Shown())
    end)

    it("closing it after /sofa new, before its turn, does", function()
      Login({})
      wow.AdvanceTime(1)
      SlashCmdList.SOFABOUND("new")
      AssertGuarded(false) -- opened by the player: no wait
      wow.AdvanceTime(3)
      AssertGuarded(false)
      wow.PressKey("PAD1")
      assert.equal(Current(), Seen())
      AssertStaysClosed()
    end)
  end)

  describe("combat (AC4)", function()
    it("a login in combat: opens after the fight", function()
      Load({})
      wow.inCombat = true
      EnterWorld(true)
      AssertStaysClosed()
      LeaveCombat()
      wow.AdvanceTime(0.5)
      AssertGuarded(true)
    end)

    it("combat closes it, and it comes back after the fight with a new first second, each time", function()
      OpenByItself(true)
      for _ = 1, 2 do
        EnterCombat()
        AssertStaysClosed()
        assert.is_nil(Seen())
        LeaveCombat()
        wow.AdvanceTime(0.5)
        AssertGuarded(true)
        wow.AdvanceTime(1)
        AssertGuarded(false)
      end
      wow.PressKey("PAD1")
      assert.equal(Current(), Seen())
      AssertStaysClosed()
    end)

    it("comes back too when combat closes it while a movie has hidden it", function()
      OpenByItself(true)
      UIParent:Hide()
      wow.AdvanceTime(1)
      EnterCombat()
      LeaveCombat()
      AssertStaysClosed()
      UIParent:Show()
      wow.AdvanceTime(0.5)
      AssertGuarded(true)
    end)

    it("doesn't open between the start of combat and lockdown", function()
      Login({})
      wow.FireEvent("PLAYER_REGEN_DISABLED")
      AssertStaysClosed()
      wow.FireEvent("PLAYER_REGEN_ENABLED")
      wow.AdvanceTime(0.5)
      assert.is_true(Shown())
    end)

    it("the Combat restriction alone holds it back and closes it", function()
      Load({})
      wow.SetAddOnRestriction(COMBAT_RESTRICTION, true)
      EnterWorld(true)
      AssertStaysClosed()
      for _ = 1, 2 do
        wow.ChangeCombatRestriction(false)
        wow.AdvanceTime(0.5)
        AssertGuarded(true)
        wow.ChangeCombatRestriction(true)
        AssertStaysClosed()
      end
    end)

    it("opened with /sofa new, it comes back only when the notes are still unseen", function()
      Login({})
      SlashCmdList.SOFABOUND("new")
      EnterCombat()
      LeaveCombat()
      wow.AdvanceTime(2)
      AssertGuarded(true)
      wow.AdvanceTime(1)
      wow.PressKey("PAD1")
      SlashCmdList.SOFABOUND("new")
      EnterCombat()
      LeaveCombat()
      AssertStaysClosed()
    end)

    it("after a fight, zoning ends the wait until the next login", function()
      OpenByItself()
      EnterCombat()
      EnterWorld()
      LeaveCombat()
      AssertStaysClosed()
      assert.is_nil(Seen())
    end)
  end)

  describe("the setting (AC5)", function()
    local function Set(enabled)
      ns.db.whatsNew.enabled = enabled
      Window.SettingsChanged()
    end

    it("off at login: never opens, and the notes count as seen", function()
      Login({ whatsNew = { enabled = false, seen = "0.11.0" } })
      assert.equal(Current(), Seen())
      AssertStaysClosed()
      Set(true)
      AssertStaysClosed()
      LoginAgain()
      AssertStaysClosed()
    end)

    it("turned off while waiting, also after a fight: the same", function()
      for _, afterFight in ipairs({ false, true }) do
        if afterFight then
          OpenByItself()
          EnterCombat()
          LeaveCombat()
        else
          Login({})
        end
        Set(false)
        assert.equal(Current(), Seen())
        Set(true)
        AssertStaysClosed()
        LoginAgain()
        AssertStaysClosed()
      end
    end)

    it("turned on, it neither opens the window nor marks the notes", function()
      Load({})
      Set(true)
      AssertStaysClosed()
      assert.is_nil(Seen())
    end)
  end)

  describe("ticked in a window that opened by itself (spec 046 AC3)", function()
    -- Until the window is open and its checkbox ticked.
    local function Tick()
      OpenByItself(true)
      wow.PressKey("PAD3")
      assert.is_true(Ticked())
      assert.is_false(_G.SofaboundDB.whatsNew.enabled)
    end

    local AWAY = {
      combat = function()
        EnterCombat()
        LeaveCombat()
      end,
      ["a loading screen"] = function()
        wow.FireEvent("LOADING_SCREEN_ENABLED")
        EnterWorld()
        wow.FireEvent("LOADING_SCREEN_DISABLED")
      end,
      ["/reload"] = function()
        Load(_G.SofaboundDB)
        EnterWorld(false, true)
      end,
      ["a login with newer notes"] = function()
        Login(_G.SofaboundDB, { before = function() ns.WhatsNewNotes.NOTES.version = "99.0.0" end })
      end,
    }
    for name, away in pairs(AWAY) do
      it("stays away after " .. name .. ", but the player can still open it", function()
        Tick()
        away()
        AssertStaysClosed()
        SlashCmdList.SOFABOUND("new")
        assert.is_true(Shown() and Ticked())
        ns.SettingsWindow.Open()
        Window.OpenFromSettings()
        assert.is_true(Shown() and Ticked())
      end)
    end

    it("cleared again before combat, it comes back after it", function()
      Tick()
      wow.PressKey("PAD3")
      assert.is_false(Ticked())
      EnterCombat()
      LeaveCombat()
      wow.AdvanceTime(0.5)
      AssertGuarded(true)
    end)
  end)

  it("junk in the saved data raises nothing, and the window opens (AC9)", function()
    local JUNK = { "junk", 5, true, {}, { enabled = "no" }, { enabled = 0, seen = 12 }, { seen = {} }, { seen = true },
      { seen = "" }, { seen = "0.13" }, { seen = "newest" } }
    for _, whatsNew in ipairs(JUNK) do
      Login({ whatsNew = whatsNew })
      assert.is_true(ns.db.whatsNew.enabled)
      wow.AdvanceTime(3)
      wow.PressKey("PAD1")
      assert.is_false(Shown())
      assert.equal(Current(), Seen())
    end
  end)

  describe("waits for (AC12)", function()
    -- Each: what holds it back, and what ends that.
    local popup
    local BLOCKERS = {
      ["a cinematic or Alt-Z"] = { function() UIParent:Hide() end, function() UIParent:Show() end },
      ["a pop-up"] = { function() wow.SetStaticPopupShown("DEATH", true) end,
        function() wow.SetStaticPopupShown("DEATH", false) end },
      ["a pop-up that losing the focus would close"] = {
        function()
          popup = CreateFrame("Frame", nil, UIParent)
          popup.hideOnEscape = true
          wow.OpenStaticPopup(popup)
        end,
        function()
          assert.is_true(popup:IsShown())
          wow.CloseStaticPopup(popup)
        end },
      ["another pop-up in the LT/RT switching"] = {
        function()
          popup = CreateFrame("Frame", nil, UIParent)
          wow.SecureManagerCall("HandlePopupShown", popup)
        end,
        function()
          popup:Hide()
          wow.SecureManagerCall("HandlePopupHide", popup)
        end },
      ["Blizzard's own What's New"] = { function() _G.SplashFrame = CreateFrame("Frame", nil, UIParent) end,
        function() _G.SplashFrame:Hide() end },
      Settings = { function() ns.SettingsWindow.Open() end, function() ns.SettingsWindow.Close() end },
      ["the ring editor"] = { function() ns.RingEditor.Open("1") end, function() ns.RingEditor.Close() end },
      ["placing a ring"] = {
        function()
          ns.RingEditor.Open("1")
          wow.PressKey("PAD4")
        end,
        function() ns.RingEditor.Close() end },
      ["an open ring"] = {
        function()
          wow.RunClickCommand("SofaboundRing1")
          assert.is_true(ns.Ring.IsSessionOpen())
        end,
        function()
          assert.is_true(ns.Ring.IsSessionOpen()) -- waiting didn't close it
          wow.PressKey("PAD2")
          assert.is_false(ns.Ring.IsSessionOpen())
        end },
    }
    for name, blocker in pairs(BLOCKERS) do
      it(name, function()
        Login({})
        blocker[1]()
        AssertStaysClosed()
        blocker[2]()
        wow.AdvanceTime(0.5)
        AssertGuarded(true)
        assert.is_nil(Seen())
      end)
    end

    it("nothing that's missing or raises", function()
      local function Raise() error("raised for the test") end
      local BROKEN = {
        function() _G.StaticPopup_IsAnyDialogShown = nil end,
        function() _G.StaticPopup_IsAnyDialogShown = Raise end,
        function() _G.SplashFrame = { IsShown = Raise } end,
        function() _G.SplashFrame = {} end,
        function() _G.GamepadMode = nil end,
        function()
          UIParent.IsVisible = function(self) -- only for the addon's own question
            self.IsVisible = nil
            Raise()
          end
        end,
      }
      for i, break_ in ipairs(BROKEN) do
        Login({})
        break_()
        wow.AdvanceTime(2)
        assert.is_true(Shown(), "case " .. i)
      end
    end)
  end)

  it("zoning never opens it, also while it waits (AC12)", function()
    Load({})
    EnterWorld()
    AssertStaysClosed()
    Login({})
    wow.AdvanceTime(1)
    EnterWorld()
    AssertStaysClosed()
    LoginAgain()
    wow.AdvanceTime(2)
    assert.is_true(Shown())
  end)

  describe("loading screens (AC12)", function()
    local function LoadingStarts() wow.FireEvent("LOADING_SCREEN_ENABLED") end
    local function LoadingEnds() wow.FireEvent("LOADING_SCREEN_DISABLED") end

    it("one that starts while it waits ends the wait, before the world is entered or without that", function()
      for _, afterFight in ipairs({ false, true }) do
        for _, zones in ipairs({ true, false }) do
          Login({})
          LoadingEnds()
          if afterFight then
            wow.AdvanceTime(2)
            EnterCombat()
            LeaveCombat()
          else
            wow.AdvanceTime(1.5)
          end
          LoadingStarts()
          AssertStaysClosed()
          if zones then EnterWorld() end
          LoadingEnds()
          AssertStaysClosed()
          assert.is_nil(Seen())
        end
      end
    end)

    it("the login's own never ends the wait, in any order around entering the world", function()
      local function Enter() EnterWorld(true) end
      local ORDERS = {
        { LoadingStarts, Enter, LoadingEnds },
        { LoadingStarts, LoadingEnds, Enter },
        { Enter, LoadingStarts, LoadingEnds },
        { Enter, LoadingEnds },
        { LoadingStarts, Enter }, -- its end isn't reported
      }
      for i, order in ipairs(ORDERS) do
        Load({})
        for _, step in ipairs(order) do step() end
        wow.AdvanceTime(2)
        assert.is_true(Shown(), "order " .. i)
      end
    end)

    it("the login's own holds it back when it starts after entering the world, however long", function()
      Login({})
      LoadingStarts()
      AssertStaysClosed()
      LoadingEnds()
      wow.AdvanceTime(1.9)
      assert.is_false(Shown())
      wow.AdvanceTime(0.1)
      AssertGuarded(true)
    end)

    it("the login's own ending while it waits starts the 2 seconds over", function()
      for _, reload in ipairs({ false, true }) do
        Load({})
        LoadingStarts()
        EnterWorld(not reload, reload)
        wow.AdvanceTime(1.5)
        LoadingEnds()
        wow.AdvanceTime(1.9)
        assert.is_false(Shown())
        wow.AdvanceTime(0.1)
        AssertGuarded(true)
        wow.AdvanceTime(1)
        AssertGuarded(false)
      end
    end)

    it("the login's own ending with it open greys Close again for a full second, once", function()
      for _, before in ipairs({ 0.6, 5 }) do -- still grey, and lit
        OpenByItself()
        wow.AdvanceTime(before)
        LoadingEnds()
        AssertGuarded(true)
        wow.AdvanceTime(0.9)
        wow.PressKey("PAD1")
        AssertGuarded(true)
        wow.AdvanceTime(0.9)
        AssertGuarded(true)
        wow.AdvanceTime(0.1)
        AssertGuarded(false)
        LoadingEnds() -- a later screen's
        AssertGuarded(false)
      end
    end)

    it("a button held since before that end doesn't close it on release", function()
      OpenByItself(true)
      wow.KeyDown("PAD1")
      wow.SetKeyDown("PAD1", true)
      LoadingEnds()
      wow.AdvanceTime(3)
      AssertGuarded(true)
      wow.ReleaseKey("PAD1")
      AssertGuarded(true)
      wow.AdvanceTime(1)
      AssertGuarded(false)
    end)

    it("a later one's end doesn't grey it, when the login's own came early or never", function()
      for _, early in ipairs({ true, false }) do
        Load({})
        if early then LoadingEnds() end
        EnterWorld(true)
        wow.AdvanceTime(3)
        AssertGuarded(false)
        EnterWorld() -- as if the start of the later one weren't reported
        LoadingEnds()
        AssertGuarded(false)
      end
    end)

    it("the login's own ending never greys one the player opened, also when its turn is still to come", function()
      Login({})
      SlashCmdList.SOFABOUND("new")
      LoadingEnds()
      AssertGuarded(false)
      wow.AdvanceTime(3)
      AssertGuarded(false)
      wow.PressKey("PAD1")
      assert.is_false(Shown())
      AssertStaysClosed()
    end)

    it("the login's own ending opens nothing after the window was closed", function()
      OpenByItself()
      F().CloseButton:Click()
      LoadingEnds()
      AssertStaysClosed()
    end)
  end)

  it("a second login event starts the wait over, with one try at a time", function()
    Login({})
    wow.AdvanceTime(1.5)
    EnterWorld(true)
    wow.AdvanceTime(1.9)
    assert.is_false(Shown())
    UIParent:Hide()
    wow.AdvanceTime(3)
    assert.equal(1, #wow.timers)
  end)

  describe("until A, B and X are left alone for a second (AC14, spec 046 AC4)", function()
    it("mashing keeps it grey, with one timer, then a fresh press closes it", function()
      for _, key in ipairs({ "PAD1", "PAD2" }) do
        OpenByItself()
        AssertGuarded(true)
        local timers = #wow.timers
        for i = 1, 20 do
          wow.PressKey("PAD" .. (i % 3 + 1))
          assert.equal(timers, #wow.timers)
          wow.AdvanceTime(0.3)
          AssertGuarded(true)
        end
        wow.AdvanceTime(0.6)
        AssertGuarded(true)
        wow.AdvanceTime(0.1)
        AssertGuarded(false)
        wow.PressKey(key)
        assert.is_false(Shown())
      end
    end)

    it("X alone, mashed, keeps it grey and changes nothing, then a fresh press ticks the box", function()
      OpenByItself()
      for _ = 1, 10 do
        wow.PressKey("PAD3")
        wow.AdvanceTime(0.9)
        AssertGuarded(true)
        assert.is_false(Ticked())
      end
      wow.AdvanceTime(0.1)
      AssertGuarded(false)
      wow.PressKey("PAD3")
      AssertGuarded(false)
      assert.is_true(Ticked())
    end)

    it("a click on the grey Close or checkbox does nothing, and doesn't start the second over", function()
      for _, name in ipairs({ "bottomClose", "checkbox" }) do
        OpenByItself()
        wow.AdvanceTime(0.5)
        F()[name]:Click()
        AssertGuarded(true)
        assert.is_false(Ticked())
        assert.is_true(_G.SofaboundDB.whatsNew.enabled)
        wow.AdvanceTime(0.5)
        AssertGuarded(false)
      end
    end)

    it("the grey checkbox still shows a saved tick", function()
      Load({ whatsNew = { enabled = false } })
      Window.Open(true)
      AssertGuarded(true)
      assert.is_true(Ticked())
    end)

    -- What a fresh press of `key` does once the second is over.
    local function AssertWorks(key)
      wow.PressKey(key)
      assert.equal(key == "PAD3", Shown())
      assert.equal(key == "PAD3", Ticked())
    end

    it("a held button keeps it grey, and its release starts the second", function()
      for _, key in ipairs({ "PAD1", "PAD2", "PAD3" }) do
        for _, readable in ipairs({ true, false }) do
          OpenByItself()
          if not readable then _G.IsKeyDown = nil end
          wow.KeyDown(key)
          wow.SetKeyDown(key, true)
          for _ = 1, 10 do
            wow.AdvanceTime(0.55)
            AssertGuarded(true)
          end
          wow.ReleaseKey(key)
          wow.AdvanceTime(0.9)
          AssertGuarded(true)
          wow.AdvanceTime(0.1)
          AssertGuarded(false)
          AssertWorks(key)
        end
      end
    end)

    it("a button held since before the window does nothing on release, during the wait or after", function()
      for _, key in ipairs({ "PAD1", "PAD2", "PAD3" }) do
        for _, during in ipairs({ true, false }) do
          OpenByItself()
          wow.AdvanceTime(during and 0.9 or 1)
          wow.ReleaseKey(key) -- its press went to the game
          if during then
            wow.AdvanceTime(0.9)
            AssertGuarded(true)
            wow.AdvanceTime(0.1)
          end
          AssertGuarded(false)
          assert.is_false(Ticked())
          AssertWorks(key)
        end
      end
    end)

    describe("a release that never arrives doesn't keep it grey", function()
      local function HoldA()
        wow.KeyDown("PAD1")
        wow.SetKeyDown("PAD1", true)
      end

      it("when the focus moves away and back", function()
        OpenByItself()
        HoldA()
        wow.AdvanceTime(1.75)
        wow.SetGamepadFocus(CreateFrame("Frame", nil, UIParent), true)
        wow.AdvanceTime(0.75)
        assert.is_false(F().bottomClose:IsEnabled()) -- a full second from then
        wow.AdvanceTime(0.25)
        assert.is_true(F().bottomClose:IsEnabled())
        wow.SetGamepadFocus(F(), true)
        AssertGuarded(false)
        wow.PressKey("PAD1")
        assert.is_false(Shown())
      end)

      it("when other UI took the key for a moment", function()
        for _, key in ipairs({ "PAD1", "PAD3" }) do
          OpenByItself()
          wow.KeyDown(key)
          wow.SetKeyDown(key, true)
          wow.AdvanceTime(0.5)
          wow.SetKeyDown(key, false)
          wow.AdvanceTime(0.5)
          AssertGuarded(false)
          wow.ReleaseKey(key) -- a late one does nothing
          assert.is_true(Shown())
          assert.is_false(Ticked())
        end
      end)

      it("when combat or the player closes the window: the next opening starts afresh", function()
        OpenByItself()
        HoldA()
        EnterCombat()
        LeaveCombat()
        wow.AdvanceTime(0.5)
        AssertGuarded(true)
        wow.AdvanceTime(1)
        AssertGuarded(false)
        F().CloseButton:Click()
        SlashCmdList.SOFABOUND("new")
        AssertGuarded(false)
      end)
    end)

    it("the close X, Escape and scrolling work at once", function()
      local ways = { function() F().CloseButton:Click() end, function() wow.CloseSpecialWindows() end }
      for _, close in ipairs(ways) do
        Load({})
        local notes = { version = Current() }
        for i = 1, 20 do notes[i] = { heading = "Heading " .. i, text = "Text " .. i } end
        ns.WhatsNewNotes.NOTES = notes
        EnterWorld(true)
        wow.AdvanceTime(2)
        wow.PressKey("PADDDOWN")
        assert.equal(60, F().list:GetOffset())
        AssertGuarded(true)
        close()
        assert.is_false(Shown())
        assert.equal(Current(), Seen())
      end
    end)

    it("closed and opened with /sofa new within it: no wait, and the old timer changes nothing", function()
      OpenByItself()
      F().CloseButton:Click()
      SlashCmdList.SOFABOUND("new")
      AssertGuarded(false)
      wow.KeyDown("PAD1")
      wow.AdvanceTime(1) -- the old timer would forget this press
      AssertGuarded(false)
      wow.ReleaseKey("PAD1")
      assert.is_false(Shown())
    end)

    it("an old timer doesn't shorten the next opening's", function()
      OpenByItself()
      EnterCombat()
      LeaveCombat()
      wow.AdvanceTime(0.5)
      AssertGuarded(true)
      wow.AdvanceTime(0.9) -- the first one ended 0.4 ago
      AssertGuarded(true)
      wow.AdvanceTime(0.1)
      AssertGuarded(false)
    end)

    it("without the LT/RT focus the icon stays hidden when the second ends", function()
      OpenByItself()
      wow.SetGamepadFocus(CreateFrame("Frame", nil, UIParent), true)
      wow.AdvanceTime(1)
      assert.is_true(F().bottomClose:IsEnabled())
      assert.is_false(F().bottomClose.keyIcon:IsShown())
      assert.is_false(F().checkIcon:IsShown())
      assert.is_nil(wow.overrideBindings[F().keyOwner])
    end)

    it("the flat button is dimmed for it", function()
      Login({}, { style = "Mkb", before = function() wow.missingTemplates.UIPanelButtonTemplate = true end })
      wow.AdvanceTime(2)
      assert.equal(0.4, F().bottomClose.label:GetAlpha())
      wow.AdvanceTime(1)
      assert.equal(1, F().bottomClose.label:GetAlpha())
      wow.PressKey("PAD1") -- the keys work with Gamepad UI off too
      assert.is_false(Shown())
    end)
  end)
end)
