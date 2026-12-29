-- The What's New window (spec 041): its notes, layout, scrolling, controller focus, closing, /sofa new, and that it's
-- never open with the ring editor or Settings.
local wow = require("tests.wow_stubs")

local GLOW = "gamepad-uiframemetal-largeportrait-focus"
local BOX, TICK, TICK_OFF = "checkbox-minimal", "checkmark-minimal", "checkmark-minimal-disabled"
local OPEN, CLOSE = 839, 840
local ON, OFF = 856, 857 -- the checkbox sounds
local COMBAT = "What's New can be opened after combat."
local KEYS = { "PAD1", "PAD2", "PAD3", "PADLSHOULDER", "PADRSHOULDER", "PADDUP", "PADDDOWN", "PADDLEFT", "PADDRIGHT" }
local COMBAT_RESTRICTION = 0 -- Enum.AddOnRestrictionType.Combat

describe("What's New notes (spec 041 AC10)", function()
  local Notes

  before_each(function() Notes = wow.LoadAddon().WhatsNewNotes end)

  -- a and b: versions like "0.12.0". Whether a is newer than b.
  local function IsNewer(a, b)
    local x, y = { a:match("^(%d+)%.(%d+)%.(%d+)$") }, { b:match("^(%d+)%.(%d+)%.(%d+)$") }
    assert.same({ 3, 3 }, { #x, #y })
    for i = 1, 3 do
      if x[i] ~= y[i] then return tonumber(x[i]) > tonumber(y[i]) end
    end
    return false
  end

  -- The notes are written before the release raises the TOC, so they may also be for the next version.
  local function IsAllowed(notes, toc)
    if not IsNewer(notes, toc) then return true end
    local major, minor, patch = toc:match("^(%d+)%.(%d+)%.(%d+)$")
    return notes == major .. "." .. minor .. "." .. (patch + 1)
      or notes == major .. "." .. (minor + 1) .. ".0"
      or notes == (major + 1) .. ".0.0"
  end

  it("are for the TOC's version, an older one or exactly the next, and keep the limits", function()
    for _, version in ipairs({ "0.12.1", "0.12.0", "0.9.4", "0.12.2", "0.13.0", "1.0.0" }) do
      assert.is_true(IsAllowed(version, "0.12.1"), version)
    end
    for _, version in ipairs({ "0.12.3", "0.13.1", "0.14.0", "1.0.1", "1.1.0", "2.0.0" }) do
      assert.is_false(IsAllowed(version, "0.12.1"), version)
    end
    local notes = Notes.NOTES
    assert.is_true(IsAllowed(notes.version, wow.TocMetadata("Version")), notes.version)
    assert.is_true(#notes >= 1)
    for _, note in ipairs(notes) do
      for name, limit in pairs({ heading = 40, text = 170 }) do
        local text = note[name]
        assert.is_true(#text > 0 and #text <= limit, text)
        assert.is_nil(text:find("[^\32-\126]"), text) -- line breaks too
        assert.is_nil(text:find("|", 1, true), text)
      end
    end
  end)

  it("are the 0.12.3 ones", function()
    assert.same({ version = "0.12.3",
      { heading = "Ring Sounds", text = "Rings now sound like Blizzard's Start menu when they open, close and "
        .. "move between slices. Flyouts stay silent." },
      { heading = "Clearer Button Hints", text = "The ring editor and the settings now only show X, Y, LB and RB "
        .. "when they do something." },
      { heading = "Thank-You Delay", text = "If your character thanks players for buffs, they now wait 2 seconds "
        .. "first. Pick another delay, or none, on the Social page of Sofabound Settings." },
      { heading = "Bumpers in Options", text = "With a controller, press LB and RB in Blizzard's Options window "
        .. "to switch between the game's options and AddOns." },
      { heading = "Tell Me if It Doesn't Work", text = "I couldn't test 0.12.2's Stealth, form and mount fixes "
        .. "myself. If one doesn't work for you, please leave a comment on Sofabound's CurseForge page." },
    }, Notes.NOTES)
  end)

  it("are unseen after an older or unusable version, compared number by number", function()
    Notes.NOTES = { version = "0.12.3" }
    for _, seen in ipairs({ "0.12.2", "0.9.4", "0.11.10", "0.0.99" }) do
      assert.is_true(Notes.IsUnseen(seen), seen)
    end
    for _, seen in ipairs({ "0.12.3", "0.12.10", "0.13.0", "1.0.0" }) do
      assert.is_false(Notes.IsUnseen(seen), seen)
    end
    assert.is_true(Notes.IsUnseen(nil))
    for _, junk in ipairs({ "", "0.13", "0.13.0.1", "v0.13.0", "0.13.0 ", "0.-13.0", "99", 99, true, {} }) do
      assert.is_true(Notes.IsUnseen(junk), tostring(junk))
    end
  end)
end)

describe("What's New window (spec 041)", function()
  local ns, Window, manager, bags

  -- Loads the addon in the gamepad style with the bags open and focused. opts: flat (no atlases), before(ns).
  local function Init(opts)
    opts = opts or {}
    ns = wow.LoadAddon({ savedVariables = { SofaboundCharDB = { rings = { list = {
      { id = "1", slices = { { kind = "item", id = 111 } } }, { id = "2", slices = {} },
    } } } } })
    wow.InstallGamepadUI()
    wow.SetInputStyle("Gamepad")
    wow.InstallRestrictedActions()
    wow.InstallMacros()
    wow.InstallActionBar()
    wow.MakeGamepadActionBar()
    wow.AllowBarReads()
    if not opts.flat then
      for _, atlas in ipairs({ GLOW, BOX, TICK, TICK_OFF }) do wow.knownAtlases[atlas] = true end
    end
    if opts.before then opts.before() end
    wow.FireEvent("ADDON_LOADED", wow.ADDON_NAME)
    wow.MakeGameTooltip()
    Window = ns.WhatsNew
    manager = GamepadMode.FrameControlsManager
    bags = CreateFrame("Frame", nil, UIParent)
    wow.navigationBinds = true
    wow.SetGamepadFocus(bags, true)
    wow.sounds, wow.chat = {}, {}
  end

  local function F() return _G.SofaboundWhatsNewWindow end
  local function Bound() return wow.overrideBindings[F().keyOwner] ~= nil end
  local function Action(key) return GetBindingAction(key, true) end

  local function Enabled() return _G.SofaboundDB.whatsNew.enabled end

  -- The checkbox shows `ticked`, where it always is, and the setting is the opposite.
  local function AssertTicked(ticked)
    local checkbox = F().checkbox
    assert.is_true(Window.IsShown())
    assert.equal(ticked, checkbox.check.tick:IsShown())
    assert.equal(not ticked, Enabled())
    assert.same({ "TOPLEFT", F(), "TOPLEFT", 32, -352 }, { checkbox:GetPoint(1) })
    assert.same({ "LEFT", checkbox, "LEFT", 2, 0 }, { checkbox.check:GetPoint(1) })
    assert.same({ "LEFT", checkbox, "LEFT", 29, 0 }, { checkbox.label:GetPoint(1) })
  end

  local function Sounds()
    local out = {}
    for i, sound in ipairs(wow.sounds) do out[i] = sound.id end
    return out
  end

  local function UseNotes(count)
    local notes = { version = "0.12.0" }
    for i = 1, count do notes[i] = { heading = "Heading " .. i, text = "Text " .. i } end
    ns.WhatsNewNotes.NOTES = notes
  end

  -- The window is up: `held` says whether it has the glow, the icon and the keys.
  local function AssertHeld(held)
    assert.is_true(Window.IsShown())
    assert.equal(held, F().glow:IsShown())
    assert.equal(held, F().bottomClose.keyIcon:IsShown())
    assert.equal(held, F().checkIcon:IsShown())
    AssertTicked(not Enabled())
    assert.equal(held, Bound())
    assert.equal(held, Window.HoldsKeys())
    assert.is_false(F().FrameGlow:IsShown()) -- the template's own
    assert.equal(held and "CLICK SofaboundWhatsNew_KeyA:LeftButton" or "CLICK BlizzardNavigation:LeftButton",
      Action("PAD1"))
    assert.equal(held and "CLICK SofaboundWhatsNew_KeyX:LeftButton" or "", Action("PAD3"))
  end

  local function AssertNoLooks()
    assert.is_false(F().glow:IsShown())
    assert.is_false(F().bottomClose.keyIcon:IsShown())
    assert.is_false(F().checkIcon:IsShown())
  end

  local function EnterCombat()
    wow.FireEvent("PLAYER_REGEN_DISABLED")
    wow.inCombat = true
  end
  local function LeaveCombat()
    wow.inCombat = false
    wow.FireEvent("PLAYER_REGEN_ENABLED")
  end

  after_each(function()
    assert.same({}, wow.blocked)
    assert.same({}, wow.errors)
    assert.same({}, wow.GameTooltipProblems())
  end)

  describe("layout and art", function()
    local function At(region)
      local point, relative, relativePoint, x, y = region:GetPoint(1)
      assert.same({ "TOPLEFT", F(), "TOPLEFT" }, { point, relative, relativePoint })
      return { x, -y, region:GetWidth(), region:GetHeight() }
    end

    it("follows the spec's table", function()
      Init()
      assert.is_nil(F()) -- made at the first open
      Window.Open()
      local frame = F()
      assert.same({ 460, 380, "DIALOG" }, { frame:GetWidth(), frame:GetHeight(), frame:GetFrameStrata() })
      assert.same({ "CENTER", UIParent, "CENTER", 0, 0 }, { frame:GetPoint(1) })
      assert.equal("What's New in Sofabound", frame.TitleContainer.TitleText:GetText())
      assert.equal("Interface\\AddOns\\Sofabound\\Media\\Icon", frame:GetPortrait():GetTexture())
      assert.same({ 66, 34, 380, 16 }, At(frame.version))
      assert.same({ "LEFT", "GameFontHighlight" }, { frame.version:GetJustifyH(), frame.version.template })
      assert.same({ 8, 60, 444, 288 }, At(frame.notesInset))
      local clip = frame.list:GetClip()
      assert.same({ 24, 72, 420 - ns.ScrollList.RESERVED, 264 }, At(clip)) -- the bar takes the rest
      assert.is_true(clip:GetClipsChildren())
      assert.same({ 324, 353, 120, 22 }, At(frame.bottomClose))
      assert.equal("Close", frame.bottomClose:GetText())
      assert.same({ 14, 355.5, 17, 17 }, At(frame.checkIcon))
      assert.equal(frame, frame.checkIcon:GetParent()) -- not the checkbox's: hiding it moves nothing
    end)

    it("draws the checkbox as the spec's table, as wide as its text needs (spec 046)", function()
      Init()
      Window.Open()
      local checkbox = F().checkbox
      local check, label = checkbox.check, checkbox.label
      AssertTicked(false)
      assert.equal("Don't Show After Updates", label:GetText())
      assert.same({ "GameFontNormal", "LEFT", 1, 251 },
        { label.fontObject, label:GetJustifyH(), label:GetMaxLines(), label:GetWidth() })
      assert.same({ 1, 0.82, 0, 1 }, label.textColor)
      assert.same({ 24, 23 }, { check:GetWidth(), check:GetHeight() })
      assert.same({ BOX, TICK }, { check.box:GetAtlas(), check.tick:GetAtlas() })
      assert.same({ 29 + 6 * #label:GetText() + 4, 24 }, { checkbox:GetWidth(), checkbox:GetHeight() })
      assert.same({ 1, 1, 1, 0.1 }, checkbox.band.colorTexture)
      assert.is_false(checkbox.band:IsShown())
      checkbox:GetScript("OnEnter")(checkbox)
      assert.is_true(checkbox.band:IsShown())
      checkbox:GetScript("OnLeave")(checkbox)
      assert.is_false(checkbox.band:IsShown())
      label:SetText(("x"):rep(60)) -- longer than there's room for
      wow.FireEvent("GAME_PAD_ACTIVE_CHANGED", true)
      assert.equal(29 + 251 + 4, checkbox:GetWidth())
    end)

    it("draws the version, headings and texts of NOTES, 4 and 14 apart, again at each open", function()
      Init()
      Window.Open()
      local function AssertNotes()
        local source, y = ns.WhatsNewNotes.NOTES, 0
        assert.equal("Version " .. source.version, F().version:GetText())
        for i, note in ipairs(F().notes) do
          assert.equal(source[i] ~= nil, note.heading:IsShown())
          assert.equal(source[i] ~= nil, note.text:IsShown())
          if source[i] then
            assert.same({ source[i].heading, source[i].text }, { note.heading:GetText(), note.text:GetText() })
            assert.same({ "GameFontNormalLarge", "GameFontHighlight" }, { note.heading.template, note.text.template })
            assert.same({ "LEFT", "LEFT", 2 },
              { note.heading:GetJustifyH(), note.text:GetJustifyH(), note.text:GetSpacing() })
            assert.same({ 407, 407 }, { note.heading:GetWidth(), note.text:GetWidth() })
            assert.equal(-y, (select(5, note.heading:GetPoint(1))))
            assert.equal(-(y + 12 + 4), (select(5, note.text:GetPoint(1)))) -- every text is 12 high in the stubs
            y = y + 12 + 4 + 12 + 14
          end
        end
        assert.equal(#source, math.min(#source, #F().notes))
      end
      AssertNotes()
      for _, count in ipairs({ 5, 1 }) do
        Window.Close()
        UseNotes(count)
        ns.WhatsNewNotes.NOTES.version = "0.12." .. count
        Window.Open()
        AssertNotes()
      end
    end)

    it("uses CLOSE for the button, and the question mark when the portrait can't be set", function()
      _G.CLOSE = "Schliessen"
      finally(function() _G.CLOSE = nil end)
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
      assert.equal("Schliessen", F().bottomClose:GetText())
      assert.equal(ns.RingEditor.FALLBACK_PORTRAIT_ICON, F():GetPortrait():GetTexture())
    end)

    it("uses only the shared windows' templates, and nothing protected", function()
      Init()
      Window.Open()
      local allowed = { ButtonFrameTemplate = true, InsetFrameTemplate = true, UIPanelButtonTemplate = true,
        SmartNavigationIgnoredTemplate = true }
      local function Check(frame)
        for _, template in ipairs(frame.templates or {}) do assert.is_true(allowed[template], template) end
        assert.is_false((frame:IsProtected()))
        for _, child in ipairs(frame.children) do Check(child) end
      end
      Check(F())
    end)

    it("falls back to flat art, and still works", function()
      Init({ flat = true, before = function()
        for _, name in ipairs({ "ButtonFrameTemplate", "InsetFrameTemplate", "UIPanelButtonTemplate" }) do
          wow.missingTemplates[name] = true
        end
      end })
      UseNotes(20)
      Window.Open()
      assert.equal("Close", F().bottomClose.label:GetText())
      assert.is_true(F().bottomClose.keyIcon:IsShown())
      local check = F().checkbox.check
      for size, square in pairs({ [16] = check.box, [17.6] = check.edge }) do
        assert.near(size, square:GetWidth(), 0.001)
        assert.near(size, square:GetHeight(), 0.001)
      end
      assert.equal("X", check.tick:GetText())
      for _, ticked in ipairs({ true, false }) do
        wow.PressKey("PAD3")
        AssertTicked(ticked)
      end
      wow.PressKey("PADDDOWN")
      assert.equal(60, F().list:GetOffset())
      F().closeButton:Click()
      assert.is_false(Window.IsShown())
      Window.Open()
      F().bottomClose:Click()
      assert.is_false(Window.IsShown())
    end)
  end)

  describe("the checkbox (spec 046)", function()
    before_each(function() Init() end)

    -- Whether Settings shows Show What's New ticked.
    local function SettingsShows()
      ns.SettingsWindow.Open()
      local row = ns.SettingsWindowInternal.Widgets().rows[2]
      assert.equal("whatsNew.enabled", row.data.id)
      local shown = row.check.tick:IsShown()
      ns.SettingsWindow.Close()
      return shown
    end

    it("is ticked at each opening exactly when the setting is off, also after Defaults (AC1)", function()
      local ways = {
        function() Window.Open(true) end,
        function() SlashCmdList.SOFABOUND("new") end,
        function()
          ns.SettingsWindow.Open()
          ns.SettingsWindowInternal.Widgets().rows[3].button:Click()
        end,
      }
      for _, open in ipairs(ways) do
        for _, enabled in ipairs({ false, true, false }) do
          _G.SofaboundDB.whatsNew.enabled = enabled
          open()
          AssertTicked(not enabled)
          Window.Close()
        end
        ns.SettingsData.Reset("general")
        open()
        AssertTicked(false)
        Window.Close()
      end
    end)

    it("X and a click toggle it: saved at once, with its sound, still open, and as in Settings (AC2)", function()
      local ways = { function() wow.PressKey("PAD3") end, function() F().checkbox:Click() end }
      for _, toggle in ipairs(ways) do
        for _, ticked in ipairs({ true, false }) do
          Window.Open()
          assert.is_false(F().checkbox.check:IsMouseEnabled()) -- a click on the box is the button's
          wow.sounds = {}
          toggle()
          AssertTicked(ticked)
          AssertHeld(true)
          assert.same({ ticked and ON or OFF }, Sounds())
          assert.equal(not ticked, SettingsShows())
        end
      end
    end)

    it("makes no sound when the setting can't be saved", function()
      Window.Open()
      wow.sounds = {}
      ns.SettingsData.Set = function() return false end
      wow.PressKey("PAD3")
      assert.same({}, wow.sounds)
      AssertTicked(false)
    end)

    it("X acts on the release, and only when the window got the press", function()
      Window.Open()
      wow.ReleaseKey("PAD3")
      AssertTicked(false)
      wow.KeyDown("PAD3")
      AssertTicked(false)
      wow.ReleaseKey("PAD3")
      AssertTicked(true)
    end)

    it("leaves X out of the shared keys: Settings doesn't take it (AC7)", function()
      Window.Open()
      for _, binding in ipairs(ns.WindowKeys.STANDARD_BINDINGS) do assert.are_not.equal("PAD3", binding.key) end
      ns.SettingsWindow.Open()
      assert.equal("CLICK SofaboundSettings_KeyA:LeftButton", Action("PAD1"))
      assert.equal("", Action("PAD3"))
    end)
  end)

  describe("scrolling (AC15)", function()
    -- 20 notes of 28 with 14 between them, in a view of 264.
    local MAX = 20 * 28 + 19 * 14 - 264

    before_each(function() Init() end)

    -- The offset, once the content is seen to follow it.
    local function Offset()
      local offset = F().list:GetOffset()
      local content = F().notes[1].heading:GetParent()
      assert.same({ "TOPLEFT", F().list:GetClip(), "TOPLEFT", 0, offset }, { content:GetPoint(1) })
      return offset
    end

    it("Up and Down, the wheel and the bar's arrows move it by 60 and stop at both ends", function()
      UseNotes(20)
      Window.Open()
      local list = F().list
      assert.is_true(list:IsBarShown())
      assert.equal(MAX, list:GetMaxOffset()) -- the end is the last note's own end
      local ways = {
        { function() wow.PressKey("PADDDOWN") end, function() wow.PressKey("PADDUP") end },
        { function() wow.MouseWheel(list:GetClip(), -1) end, function() wow.MouseWheel(list:GetClip(), 1) end },
        { function() list.forwardArrow:Click() end, function() list.backArrow:Click() end },
      }
      for _, way in ipairs(ways) do
        local down, up = way[1], way[2]
        assert.equal(0, Offset())
        down()
        assert.equal(60, Offset())
        down()
        assert.equal(120, Offset())
        up()
        assert.equal(60, Offset())
        for _ = 1, 20 do down() end
        assert.equal(MAX, Offset())
        for _ = 1, 20 do up() end
        assert.equal(0, Offset())
      end
    end)

    it("starts at the top on the next open, but keeps its place when only the parent hid", function()
      UseNotes(20)
      Window.Open()
      wow.PressKey("PADDDOWN")
      UIParent:Hide()
      UIParent:Show()
      assert.equal(60, Offset())
      assert.is_true(Window.Open()) -- already open
      assert.equal(60, Offset())
      Window.Close()
      Window.Open()
      assert.equal(0, Offset())
    end)

    it("notes that fit show no bar and don't move, also after longer ones", function()
      local real = ns.WhatsNewNotes.NOTES
      UseNotes(20)
      Window.Open()
      wow.PressKey("PADDDOWN")
      Window.Close()
      ns.WhatsNewNotes.NOTES = real
      Window.Open()
      assert.is_false(F().list:IsBarShown())
      wow.PressKey("PADDDOWN")
      wow.MouseWheel(F().list:GetClip(), -1)
      assert.equal(0, Offset())
    end)
  end)

  describe("closing", function()
    before_each(function()
      Init()
      Window.Open()
      AssertHeld(true)
    end)

    local CLOSES = {
      A = function() wow.PressKey("PAD1") end,
      B = function() wow.PressKey("PAD2") end,
      ["the button"] = function() F().bottomClose:Click() end,
      ["the close X"] = function() F().CloseButton:Click() end,
      Escape = function() assert.is_true(wow.CloseSpecialWindows()) end,
      ["combat starting"] = function() wow.FireEvent("PLAYER_REGEN_DISABLED") end,
      ["a loading screen"] = function() wow.FireEvent("LOADING_SCREEN_ENABLED") end,
      ["Alt-Z"] = function() -- the parent hides, then the window with it
        UIParent:Hide()
        wow.CloseSpecialWindows()
        UIParent:Show()
      end,
    }
    for name, close in pairs(CLOSES) do
      it(name .. " leaves no look or key, gives the focus back, and it opens again", function()
        close()
        assert.is_false(Window.IsShown())
        AssertNoLooks()
        assert.is_false(Bound())
        assert.is_false(Window.HoldsKeys())
        assert.equal(bags, manager.focusedFrame)
        assert.same({ OPEN, CLOSE }, Sounds())
        assert.same({}, wow.uiPanelCalls)
        assert.is_true(Window.Open())
        AssertHeld(true)
      end)
    end

    it("A and B act on the release, and only when the window got the press", function()
      for _, key in ipairs({ "PAD1", "PAD2" }) do
        wow.ReleaseKey(key)
        assert.is_true(Window.IsShown())
        wow.KeyDown(key)
        assert.is_true(Window.IsShown())
        wow.ReleaseKey(key)
        assert.is_false(Window.IsShown())
        Window.Open()
      end
    end)

    it("LB, RB, Left, Right and a click on the window do nothing, and Y is left alone", function()
      for _, key in ipairs({ "PADLSHOULDER", "PADRSHOULDER", "PADDLEFT", "PADDRIGHT" }) do
        assert.is_true(wow.PressKey(key))
      end
      assert.is_nil(F():GetScript("OnMouseUp"))
      AssertHeld(true)
      assert.equal("", Action("PAD4"))
    end)

    it("in lockdown the keys and the button do nothing while it's still shown", function()
      wow.inCombat = true
      for _, key in ipairs(KEYS) do wow.PressKey(key) end
      F().bottomClose:Click()
      F().checkbox:Click()
      AssertTicked(false)
      wow.inCombat = false
    end)

    it("closed in lockdown, its keys do nothing and are freed after combat", function()
      wow.inCombat = true
      wow.FireEvent("PLAYER_REGEN_DISABLED")
      assert.same({ { kind = "RemovePanelInfo", inCombat = true } }, wow.blocked) -- Blizzard's own hook
      wow.blocked = {}
      assert.is_false(Window.IsShown())
      AssertNoLooks()
      assert.is_true(Bound())
      for _, key in ipairs(KEYS) do wow.PressKey(key) end
      assert.is_false(Window.IsShown())
      assert.is_true(Enabled())
      LeaveCombat()
      assert.is_false(Bound())
      for _, call in ipairs(wow.overrideCalls) do assert.is_not_true(call.inCombat) end
    end)
  end)

  describe("/sofa new (AC6)", function()
    local function Chat() return table.concat(wow.chat, "\n") end

    before_each(function() Init() end)

    it("opens the window, once and with no chat line, and /sofa help lists it", function()
      for _, command in ipairs({ "new", "NEW" }) do
        SlashCmdList.SOFABOUND(command)
        AssertHeld(true)
      end
      assert.equal("", Chat())
      assert.same({ OPEN }, Sounds())
      SlashCmdList.SOFABOUND("help")
      assert.truthy(Chat():find("/sofa new - Open the What's New window", 1, true))
    end)

    it("closes an open ring (AC12)", function()
      wow.RunClickCommand("SofaboundRing1")
      assert.is_true(ns.Ring.IsSessionOpen())
      SlashCmdList.SOFABOUND("new")
      assert.is_false(ns.Ring.IsSessionOpen())
      AssertHeld(true)
    end)

    it("in combat, or while the restriction outlasts it, only says so in chat", function()
      local function AssertRefused()
        wow.chat = {}
        SlashCmdList.SOFABOUND("new")
        assert.equal(1, #wow.chat)
        assert.truthy(Chat():find(COMBAT, 1, true))
        assert.is_false(Window.Open())
        assert.is_false(Window.IsShown())
        assert.same({}, wow.uiErrors)
      end
      EnterCombat()
      AssertRefused()
      LeaveCombat()
      wow.SetAddOnRestriction(COMBAT_RESTRICTION, true)
      AssertRefused()
      wow.SetAddOnRestriction(COMBAT_RESTRICTION, false)
      assert.is_nil(Window.Refusal())
      assert.is_true(Window.Open())
    end)
  end)

  describe("with the ring editor and Settings (AC8)", function()
    before_each(function() Init() end)

    -- The prefix of each set of Sofabound's window keys that is bound.
    local function BoundSets()
      local out = {}
      for _, keys in pairs(wow.overrideBindings) do
        local _, binding = next(keys)
        local name = binding and binding.button or ""
        local prefix = name:match("^Sofabound%a+_Key") or name:match("^SofaboundRing_%a+_")
        if prefix then out[#out + 1] = prefix end
      end
      return out
    end

    local PREFIX = { WhatsNew = "SofaboundWhatsNew_Key", SettingsWindow = "SofaboundSettings_Key",
      RingEditor = "SofaboundRing_Editor_" }

    -- Only the window `which` is shown and has keys, also after the polls ran.
    local function AssertOnly(which)
      for _ = 1, 2 do
        for name in pairs(PREFIX) do assert.equal(name == which, ns[name].IsShown(), name) end
        assert.same({ PREFIX[which] }, BoundSets())
        wow.AdvanceTime(0.25)
      end
    end

    for _, other in ipairs({ "SettingsWindow", "RingEditor" }) do
      it("opening it closes " .. other .. ", and the other way round", function()
        ns[other].Open()
        AssertOnly(other)
        SlashCmdList.SOFABOUND("new")
        AssertOnly("WhatsNew")
        ns[other].Open()
        AssertOnly(other)
        ns[other].Close()
        AssertOnly(nil)
      end)

      it("a refused open leaves " .. other .. " open", function()
        ns[other].Open()
        wow.inCombat = true
        assert.is_false(Window.Open())
        assert.is_true(ns[other].IsShown())
        wow.inCombat = false
      end)
    end

    it("opened while a ring is being placed, placing ends", function()
      ns.RingEditor.Open("1")
      wow.PressKey("PAD4")
      assert.same({ "SofaboundRing_Place_" }, BoundSets())
      Window.Open()
      AssertOnly("WhatsNew")
      wow.PressKey("PAD2")
      AssertOnly(nil)
    end)

    describe("from Settings' button (AC6, AC13)", function()
      local function State() return ns.SettingsWindowInternal.State() end

      -- What has the focus in Settings: its page and row.
      local function At() return { State().pages[State().page].id, State().area, State().row } end

      -- Opens Settings, from the ring editor on `ring` if given, then What's New with A on its row.
      local function OpenFromSettings(ring)
        if ring then
          ns.RingEditor.Open(ring)
          ns.RingEditor.GetWidgets().settings:Click()
        else
          ns.SettingsWindow.Open()
        end
        for _, key in ipairs({ "PADDRIGHT", "PADDDOWN", "PADDDOWN" }) do wow.PressKey(key) end
        assert.same({ "general", "rows", "whatsNew" }, At())
        wow.PressKey("PAD1")
        AssertOnly("WhatsNew")
      end

      local BACK = {
        A = function() wow.PressKey("PAD1") end,
        B = function() wow.PressKey("PAD2") end,
        Close = function() F().bottomClose:Click() end,
      }
      local AWAY = {
        ["the close X"] = function() F().CloseButton:Click() end,
        Escape = function() assert.is_true(wow.CloseSpecialWindows()) end,
        ["Alt-Z"] = function()
          UIParent:Hide()
          wow.CloseSpecialWindows()
          UIParent:Show()
        end,
        combat = function()
          EnterCombat()
          LeaveCombat()
        end,
        ["a loading screen"] = function()
          wow.FireEvent("LOADING_SCREEN_ENABLED")
          wow.FireEvent("LOADING_SCREEN_DISABLED")
        end,
      }

      it("the button opens it by mouse too, with Show What's New on or off", function()
        for _, enabled in ipairs({ true, false }) do
          _G.SofaboundDB.whatsNew.enabled = enabled
          ns.SettingsWindow.Open()
          ns.SettingsWindowInternal.Widgets().rows[3].button:Click()
          AssertOnly("WhatsNew")
          AssertHeld(true)
          Window.Close()
        end
        assert.same({}, wow.uiErrors)
      end)

      it("refused, the button only says so in red", function()
        ns.SettingsWindow.Open()
        ns.WindowFocus.InCombat = function() return true end
        ns.SettingsWindowInternal.Widgets().rows[3].button:Click()
        assert.same({ false, true }, { Window.IsShown(), ns.SettingsWindow.IsShown() })
        assert.equal(1, #wow.uiErrors)
        assert.equal(COMBAT, wow.uiErrors[1].text)
        assert.same({}, wow.chat)
      end)

      for name, back in pairs(BACK) do
        it(name .. " goes back to its row, and B from there closes Settings", function()
          OpenFromSettings()
          back()
          AssertOnly("SettingsWindow")
          assert.same({ "general", "rows", "whatsNew" }, At())
          wow.PressKey("PAD2")
          assert.same({ "general", "list" }, At())
          wow.PressKey("PAD2")
          AssertOnly(nil)
        end)

        it(name .. " goes back, and B there to the ring editor if Settings came from it", function()
          OpenFromSettings("2")
          back()
          AssertOnly("SettingsWindow")
          wow.PressKey("PAD2")
          AssertOnly("SettingsWindow")
          wow.PressKey("PAD2")
          AssertOnly("RingEditor")
          assert.equal("2", _G.SofaboundCharDB.rings.list[ns.RingEditor.GetState().selected].id)
        end)
      end

      it("one held press of A opens it, and one of A or B goes back, without acting twice", function()
        for _, key in ipairs({ "PAD1", "PAD2" }) do
          ns.SettingsWindow.Open(false, "whatsNew")
          wow.KeyDown("PAD1")
          AssertOnly("WhatsNew")
          wow.ReleaseKey("PAD1")
          AssertOnly("WhatsNew")
          wow.KeyDown(key)
          wow.ReleaseKey(key)
          AssertOnly("SettingsWindow")
          assert.same({ "general", "rows", "whatsNew" }, At())
          ns.SettingsWindow.Close()
        end
      end)

      it("with rings turned off meanwhile, B closes Settings", function()
        OpenFromSettings("2")
        _G.SofaboundDB.rings.enabled = false
        wow.PressKey("PAD2")
        AssertOnly("SettingsWindow")
        wow.PressKey("PAD2")
        wow.PressKey("PAD2")
        AssertOnly(nil)
      end)

      for name, away in pairs(AWAY) do
        it(name .. " doesn't go back, nor does /sofa new after it", function()
          OpenFromSettings("2")
          away()
          AssertOnly(nil)
          SlashCmdList.SOFABOUND("new")
          AssertOnly("WhatsNew")
          wow.PressKey("PAD2")
          AssertOnly(nil)
        end)
      end

      it("a parent that only hides keeps the way back", function()
        OpenFromSettings("2")
        UIParent:Hide()
        wow.AdvanceTime(0.25)
        UIParent:Show()
        wow.PressKey("PAD2")
        AssertOnly("SettingsWindow")
        wow.PressKey("PAD2")
        wow.PressKey("PAD2")
        AssertOnly("RingEditor")
      end)

      it("/sofa new typed while Settings is open doesn't go back", function()
        ns.RingEditor.Open("2")
        ns.RingEditor.GetWidgets().settings:Click()
        SlashCmdList.SOFABOUND("new")
        AssertOnly("WhatsNew")
        wow.PressKey("PAD2")
        AssertOnly(nil)
      end)
    end)
  end)

  describe("focus (AC16)", function()
    before_each(function()
      Init()
      Window.Open()
    end)

    it("has its keys and looks only while focused; neither the poll nor a redraw takes them back", function()
      AssertHeld(true)
      for _ = 1, 2 do
        wow.SetGamepadFocus(bags, true)
        AssertHeld(false)
        wow.AdvanceTime(1)
        wow.FireEvent("GAME_PAD_ACTIVE_CHANGED", true)
        AssertHeld(false)
        wow.SetGamepadFocus(F(), true)
        AssertHeld(true)
      end
      wow.SetGamepadFocus(F(), false) -- the View button
      assert.equal("", Action("PAD1"))
      assert.is_true(Window.IsShown())
      AssertNoLooks()
    end)

    it("forgets a press when the focus changes", function()
      for _, key in ipairs({ "PAD1", "PAD3" }) do
        wow.KeyDown(key)
        wow.SetGamepadFocus(bags, true)
        wow.SetGamepadFocus(F(), true)
        wow.ReleaseKey(key)
        AssertTicked(false)
      end
    end)

    it("with Gamepad UI off shows no glow or icon and centres the text, and A, B and X still work", function()
      Window.Close()
      wow.SetInputStyle("Mkb")
      for _, key in ipairs({ "PAD1", "PAD2" }) do
        Window.Open()
        AssertNoLooks()
        assert.same({ "CENTER", F().bottomClose, "CENTER", 0, 0 }, { F().bottomClose.label:GetPoint(1) })
        assert.is_true(Bound())
        local ticked = not Enabled()
        wow.PressKey("PAD3")
        AssertTicked(not ticked)
        AssertNoLooks()
        wow.PressKey(key)
        assert.is_false(Window.IsShown())
      end
    end)
  end)
end)
