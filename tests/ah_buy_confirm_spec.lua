-- The Auction House buy confirmation module (spec 006 T4): A (PAD1) buys and B (PAD2) cancels in
-- the commodity Buy dialog, through Sofabound's secure click buttons. Uses the fake Auction House
-- and Buy dialog from tests/wow_stubs.lua (written from the export's behaviour, not copied).
-- InstallGamepadUI is used only for the focus and input-style fakes; its return value (whether the
-- export loaded) gates nothing here, so these tests run with or without the export.
local wow = require("tests.wow_stubs")

local NAME_A, NAME_B = "SofaboundAHBuyConfirmA", "SofaboundAHBuyConfirmB"
local PROMPT_A, PROMPT_B = "SofaboundAHBuyConfirmAPrompt", "SofaboundAHBuyConfirmBPrompt" -- removed (spec 007)
local FOOTER = "SofaboundAHBuyConfirmFooter"
local GOLD = { 1, 0.82, 0, 1 }
local BUTTONS = { buyNow = "BuyNowButton", cancel = "CancelButton", okay = "OkayButton" }
local AH_ICONS = "SofaboundTabIndicators_AuctionHouse"

local function ClickA() return _G[NAME_A] end
local function ClickB() return _G[NAME_B] end
--- Sofabound's icon on a Blizzard dialog button (its only child), or nil.
local function IconOn(button) return button.children[1] end

--- From now on, records in `reads` every method (or absent field) that addon code looks up on `object`.
local function Watch(object, reads)
  local class = getmetatable(object).__index
  setmetatable(object, { __index = function(_, key)
    if debug.getinfo(2, "S").source:find("^@Sofabound/") then reads[key] = true end
    return class[key]
  end })
end

--- The owner and binding that win for `key` (what a press would run), or nil.
local function Binding(key)
  local action = _G.GetBindingAction(key, true)
  for owner, keys in pairs(wow.overrideBindings) do
    local binding = keys[key]
    if binding and action == "CLICK " .. binding.button .. ":" .. (binding.mouse or "LeftButton") then
      return owner, binding
    end
  end
  return nil
end

local function EnterCombat()
  wow.FireEvent("PLAYER_REGEN_DISABLED")
  wow.inCombat = true
end

local function LeaveCombat()
  wow.inCombat = false
  wow.FireEvent("PLAYER_REGEN_ENABLED")
end

local function CountNamedPrefix(prefix)
  local n = 0
  for _, frame in ipairs(wow.frames) do
    if type(frame.name) == "string" and frame.name:sub(1, #prefix) == prefix then n = n + 1 end
  end
  return n
end

local function ClicksOf(dialog, name)
  local n = 0
  for _, click in ipairs(dialog.clicks) do
    if click.button == name then n = n + 1 end
  end
  return n
end

local function Shown(region) return region:IsShown() == true end

---------------------------------------------------------------------------
-- ChooseTargets (pure)
---------------------------------------------------------------------------
describe("AHBuyConfirm.ChooseTargets", function()
  local ChooseTargets

  before_each(function()
    ChooseTargets = wow.LoadAddon().AHBuyConfirm.ChooseTargets
  end)

  local function S(buyShown, buyEnabled, cancelShown, cancelEnabled, okayShown, okayEnabled)
    return {
      buyNow = { shown = buyShown, enabled = buyEnabled },
      cancel = { shown = cancelShown, enabled = cancelEnabled },
      okay = { shown = okayShown, enabled = okayEnabled },
    }
  end

  local function Pair(s) return { ChooseTargets(s) } end

  it("WaitingForQuote: Buy Now and Cancel disabled -> no targets", function()
    assert.same({}, Pair(S(true, false, true, false, false, true)))
  end)

  it("PriceConfirmed / PriceUpdated: A Buy Now, B Cancel", function()
    local a, b = ChooseTargets(S(true, true, true, true, false, true))
    assert.equal("buyNow", a)
    assert.equal("cancel", b)
  end)

  it("not enough gold: A none, B Cancel", function()
    local a, b = ChooseTargets(S(true, false, true, true, false, true))
    assert.is_nil(a)
    assert.equal("cancel", b)
  end)

  it("PriceUnavailable: both Okay", function()
    local a, b = ChooseTargets(S(false, false, false, false, true, true))
    assert.equal("okay", a)
    assert.equal("okay", b)
  end)

  it("Purchasing / Waiting: no targets", function()
    assert.same({}, Pair(S(true, false, true, false, false, true)))
  end)

  it("all hidden, hidden-but-enabled and bad input -> nil, nil", function()
    assert.same({}, Pair(S(false, false, false, false, false, false)))
    assert.same({}, Pair(S(false, true, false, true, false, true)))
    assert.same({}, Pair(nil))
    assert.same({}, Pair({}))
    assert.same({}, Pair({ buyNow = { shown = 1, enabled = "yes" } }))
  end)

  it("a shown but disabled Okay doesn't count", function()
    assert.same({}, Pair(S(false, false, false, false, true, false)))
  end)
end)

---------------------------------------------------------------------------
-- ChooseIcons (pure, spec 036)
---------------------------------------------------------------------------
describe("AHBuyConfirm.ChooseIcons", function()
  local ChooseIcons

  before_each(function()
    ChooseIcons = wow.LoadAddon().AHBuyConfirm.ChooseIcons
  end)

  local HIDDEN, OFF, ON = { shown = false, enabled = true }, { shown = true, enabled = false },
    { shown = true, enabled = true }

  it("shows Buy Now's and Cancel's when usable, or only Okay's while Okay is shown (AC4)", function()
    for _, case in ipairs({
      -- buyNow, cancel, okay -> their icons
      { ON, ON, HIDDEN, true, true, false },       -- PriceConfirmed, PriceUpdated
      { OFF, ON, HIDDEN, false, true, false },     -- not enough gold
      { ON, OFF, HIDDEN, true, false, false },
      { OFF, OFF, HIDDEN, false, false, false },   -- WaitingForQuote, Purchasing, Waiting
      { HIDDEN, ON, HIDDEN, false, true, false },
      { ON, HIDDEN, HIDDEN, true, false, false },
      { HIDDEN, HIDDEN, HIDDEN, false, false, false },
      { HIDDEN, HIDDEN, ON, false, false, true },  -- PriceUnavailable
      { HIDDEN, HIDDEN, OFF, false, false, false },
      { ON, ON, ON, false, false, true },
      { ON, ON, OFF, false, false, false },
    }) do
      assert.same({ case[4], case[5], case[6] },
        { ChooseIcons({ buyNow = case[1], cancel = case[2], okay = case[3] }) })
    end
  end)

  it("bad input shows none", function()
    for _, bad in ipairs({ false, "x", {}, { buyNow = { shown = 1, enabled = true }, cancel = "yes", okay = 5 },
      { buyNow = { shown = true, enabled = 1 }, cancel = { shown = true } } }) do
      assert.same({ false, false, false }, { ChooseIcons(bad) })
    end
    assert.same({ false, false, false }, { ChooseIcons(nil) })
  end)
end)

---------------------------------------------------------------------------
-- Module
---------------------------------------------------------------------------
describe("AHBuyConfirm", function()
  local ns, ah, dialog
  local moduleFrames -- unnamed, parentless frames created during the AH's setup (owner, poll)

  local function Init()
    wow.FireEvent("ADDON_LOADED", wow.ADDON_NAME)
  end

  local function CollectModuleFrames(from)
    moduleFrames = {}
    for i = from, #wow.frames do
      local frame = wow.frames[i]
      if frame.name == nil and frame.parent == nil and frame.frameType == "Frame" then
        moduleFrames[#moduleFrames + 1] = frame
      end
    end
  end

  --- Blizzard_AuctionHouseUI loads (load-on-demand) after Sofabound initialized.
  local function LoadAuctionHouse(prepare)
    ah = wow.MakeAuctionHouse()
    dialog = ah.BuyDialog
    if prepare then prepare(ah) end
    wow.loadedAddOns.Blizzard_AuctionHouseUI = true
    local from = #wow.frames + 1
    wow.FireEvent("ADDON_LOADED", "Blizzard_AuctionHouseUI")
    CollectModuleFrames(from)
  end

  local function Focus() wow.SetGamepadFocus(ah, true) end

  local function Open(state)
    dialog:StartPurchase()
    if state then dialog:SetState(state) end
  end

  local function PollRunning()
    for _, frame in ipairs(moduleFrames or {}) do
      if frame.scripts.OnUpdate then return true end
    end
    return false
  end

  local function AssertBound()
    local ownerA, a = Binding("PAD1")
    local ownerB, b = Binding("PAD2")
    assert.is_not_nil(a, "PAD1 not bound")
    assert.is_not_nil(b, "PAD2 not bound")
    assert.equal(ownerA, ownerB)
    assert.equal(NAME_A, a.button)
    assert.equal(NAME_B, b.button)
    assert.equal("LeftButton", a.mouse)
    assert.is_true(a.priority)
    assert.is_true(b.priority)
    assert.is_true(PollRunning())
  end

  --- Exactly the icons named in `want` (e.g. { buyNow = true }) show, each on its own button.
  local function AssertIcons(want)
    for name, field in pairs(BUTTONS) do
      local icon = IconOn(dialog[field])
      assert.equal(want[name] == true, icon:IsShown(), name .. " icon")
      if want[name] then
        assert.is_true(icon:IsVisible(), name .. " icon not visible")
        assert.is_true(icon.lookEnabled)
      end
    end
  end

  local function AssertUnbound()
    assert.is_nil(Binding("PAD1"))
    assert.is_nil(Binding("PAD2"))
    if ClickA() then
      assert.is_nil(ClickA():GetAttribute("clickbutton"))
      assert.is_nil(ClickB():GetAttribute("clickbutton"))
      AssertIcons({})
    end
    assert.is_false(PollRunning())
  end

  local function AssertSecureClicksOnly()
    for _, click in ipairs(dialog.clicks) do assert.is_true(click.secure) end
    assert.same({}, wow.auctionHouseAPIReads)
    assert.same({}, wow.blocked)
  end

  local function SetEnabled(value)
    ns.db.ahBuyConfirm.enabled = value
    ns.AHBuyConfirm.SettingsChanged()
  end

  before_each(function()
    ns = wow.LoadAddon()
    wow.InstallGamepadUI()
    wow.SetInputStyle("Gamepad")
    moduleFrames = nil
  end)

  it("loads in TOC order after TabSwitchWindows and before Settings", function()
    local pos = {}
    for i, f in ipairs(wow.TocFiles()) do pos[f] = i end
    assert.is_number(pos["AHBuyConfirm.lua"])
    assert.is_true(pos["AHBuyConfirm.lua"] > pos["TabSwitchWindows.lua"])
    assert.is_true(pos["AHBuyConfirm.lua"] < pos["Settings.lua"])
    assert.is_true(pos["AHBuyConfirm.lua"] > pos["ControllerUI.lua"])
  end)

  describe("defaults and SavedVariables (AC9 module part)", function()
    it("IsEnabled is true before init and when the table is missing", function()
      assert.is_true(ns.AHBuyConfirm.IsEnabled())
      Init()
      ns.db.ahBuyConfirm = nil
      assert.is_true(ns.AHBuyConfirm.IsEnabled())
    end)

    it("a fresh DB gets ahBuyConfirm = { enabled = true }", function()
      Init()
      assert.same({ enabled = true }, ns.db.ahBuyConfirm)
      assert.equal(1, ns.db.schemaVersion)
    end)

    it("a 0.4.0 DB gets the default, schemaVersion unchanged, other settings kept", function()
      local tabSwitch = { enabled = false, windows = { AuctionHouse = false, Communities = true } }
      local saved = { schemaVersion = 1, tabSwitch = tabSwitch }
      local loaded = wow.LoadAndInit({ savedVariables = { SofaboundDB = saved } })
      assert.equal(saved, loaded.db)
      assert.same({ enabled = true }, saved.ahBuyConfirm)
      assert.equal(1, saved.schemaVersion)
      assert.equal(tabSwitch, saved.tabSwitch)
      assert.is_false(tabSwitch.enabled)
    end)

    it("a saved false survives a reload and the table is kept", function()
      local settings = { enabled = false }
      local loaded = wow.LoadAndInit({ savedVariables = {
        SofaboundDB = { schemaVersion = 1, ahBuyConfirm = settings } } })
      assert.equal(settings, loaded.db.ahBuyConfirm)
      assert.is_false(settings.enabled)
      assert.is_false(loaded.AHBuyConfirm.IsEnabled())
    end)

    it("the defaults table isn't shared with the saved one", function()
      Init()
      assert.are_not.equal(ns.DB_DEFAULTS.ahBuyConfirm, ns.db.ahBuyConfirm)
    end)
  end)

  describe("setup", function()
    it("is not set up before Blizzard_AuctionHouseUI loads; calls are harmless", function()
      ns.AHBuyConfirm.SettingsChanged()
      Init()
      assert.is_nil(ns.AHBuyConfirm.GetStatus())
      ns.AHBuyConfirm.SettingsChanged()
      wow.FireEvent("PLAYER_REGEN_DISABLED")
      wow.FireEvent("PLAYER_REGEN_ENABLED")
      assert.equal(0, CountNamedPrefix("SofaboundAHBuyConfirm"))
      assert.same({}, wow.overrideCalls)
    end)

    it("sets up on ADDON_LOADED: secure buttons on UIParent, hidden icons, nothing bound", function()
      Init()
      LoadAuctionHouse()
      assert.equal("done", ns.AHBuyConfirm.GetStatus())
      for _, button in ipairs({ ClickA(), ClickB() }) do
        assert.equal(_G.UIParent, button:GetParent())
        assert.equal(0, button:GetNumPoints())
        assert.is_true(button.protected)
        assert.equal("click", button:GetAttribute("type"))
        assert.is_true(button:GetAttribute("useOnKeyDown"))
        assert.same({ "AnyDown", "AnyUp" }, button.registeredClicks)
        assert.is_nil(button:GetAttribute("clickbutton"))
        assert.is_function(button.scripts.PostClick)
        assert.is_nil(button.scripts.PreClick)
      end
      -- The old prompts and footer are gone: the dialog has only Blizzard's three buttons.
      assert.is_nil(_G[PROMPT_A])
      assert.is_nil(_G[PROMPT_B])
      assert.is_nil(_G[FOOTER])
      assert.same({ dialog.BuyNowButton, dialog.CancelButton, dialog.OkayButton }, dialog.children)
      assert.equal(2, #moduleFrames) -- private binding owner and poll frame
      AssertUnbound()
    end)

    it("sets up from initialization when the AH is already loaded", function()
      ah = wow.MakeAuctionHouse()
      dialog = ah.BuyDialog
      wow.loadedAddOns.Blizzard_AuctionHouseUI = true
      Init()
      assert.equal("done", ns.AHBuyConfirm.GetStatus())
      Focus()
      Open("PriceConfirmed")
      assert.equal(dialog.BuyNowButton, ClickA():GetAttribute("clickbutton"))
    end)

    it("sets up only once", function()
      Init()
      LoadAuctionHouse()
      wow.FireEvent("ADDON_LOADED", "Blizzard_AuctionHouseUI")
      assert.equal(2, CountNamedPrefix("SofaboundAHBuyConfirm")) -- A and B
      for _, field in pairs(BUTTONS) do assert.equal(1, #dialog[field].children) end
    end)
  end)

  describe("with the AH loaded and focused", function()
    before_each(function()
      Init()
      LoadAuctionHouse()
      Focus()
    end)

    it("AC1: A buys once a price is confirmed, with A on Buy Now and B on Cancel", function()
      Open("PriceConfirmed")
      AssertBound()
      assert.equal(dialog.BuyNowButton, ClickA():GetAttribute("clickbutton"))
      AssertIcons({ buyNow = true, cancel = true })
      assert.is_true(wow.PressKey("PAD1"))
      assert.equal(1, dialog.purchases)
      assert.equal(1, #dialog.clicks)
      assert.same({ button = "BuyNow", secure = true, inCombat = false }, dialog.clicks[1])
      assert.equal("Purchasing", dialog.state)
      AssertSecureClicksOnly()
    end)

    it("AC1: the same for PriceUpdated", function()
      Open("PriceConfirmed")
      dialog:SetState("PriceUpdated")
      AssertBound()
      AssertIcons({ buyNow = true, cancel = true })
      wow.PressKey("PAD1")
      assert.equal(1, dialog.purchases)
      assert.same({ button = "BuyNow", secure = true, inCombat = false }, dialog.clicks[1])
      AssertSecureClicksOnly()
    end)

    it("the icons are plain 17 px frames on their buttons, 3 px left of the text (spec 036)", function()
      Open("PriceConfirmed")
      for name, key in pairs({ buyNow = "PAD1", cancel = "PAD2", okay = "PAD1" }) do
        local button = dialog[BUTTONS[name]]
        local icon = IconOn(button)
        assert.equal(button, icon:GetParent())
        assert.equal(key, icon.bindingKey)
        assert.equal(key == "PAD1" and "A" or "B", icon.label:GetText())
        assert.same({ 17, 17 }, { icon:GetSize() })
        assert.same({ { "RIGHT", button:GetFontString(), "LEFT", -3, 0 } }, icon.points)
        assert.is_true(icon:GetFrameLevel() < 1500) -- under Blizzard's dark loading overlay
        assert.is_nil(icon:GetName())
        assert.equal("Frame", icon:GetObjectType())
        assert.equal("SmartNavigationIgnoredTemplate", icon.template)
        assert.is_falsy(icon.protected)
        assert.is_false(icon:IsMouseEnabled())
        assert.same({}, icon.scripts)
      end
    end)

    it("the icons use the controller's art, else gold A and B text (AC7)", function()
      Open("PriceConfirmed")
      local buyIcon, cancelIcon = IconOn(dialog.BuyNowButton), IconOn(dialog.CancelButton)
      for _, icon in ipairs({ buyIcon, cancelIcon }) do
        assert.is_true(Shown(icon.label))
        assert.is_false(Shown(icon.icon))
        assert.same(GOLD, icon.label.textColor)
      end
      wow.InstallInputIcons()
      wow.FireEvent("INPUT_DEVICE_INTERFACE_TRANSITION", 1, 1) -- a controller change
      assert.equal("test-PAD1-normal", buyIcon.icon:GetAtlas())
      assert.equal("test-PAD2-normal", cancelIcon.icon:GetAtlas())
      assert.is_false(Shown(buyIcon.label))
    end)

    it("padded controller art is drawn 5 px past the icon, which stays in place (spec 036 F1)", function()
      wow.InstallInputIcons()
      for _, key in ipairs({ "PAD1", "PAD2" }) do
        wow.knownAtlases["test-" .. key .. "-normal"] = { width = 76, height = 75 }
      end
      local function AssertPadded(name)
        local button = dialog[BUTTONS[name]]
        local icon = IconOn(button)
        assert.same({ { "TOPLEFT", icon, "TOPLEFT", -5, 5 }, { "BOTTOMRIGHT", icon, "BOTTOMRIGHT", 5, -5 } },
          icon.icon.points)
        assert.same({ 17, 17 }, { icon:GetSize() })
        assert.same({ { "RIGHT", button:GetFontString(), "LEFT", -3, 0 } }, icon.points)
      end
      Open("PriceConfirmed")
      AssertPadded("buyNow")
      AssertPadded("cancel")
      dialog:SetState("PriceUnavailable")
      AssertIcons({ okay = true })
      AssertPadded("okay")
    end)

    it("AC2: B cancels, with its icon on Cancel", function()
      Open("PriceConfirmed")
      AssertIcons({ buyNow = true, cancel = true })
      assert.equal(dialog.CancelButton, ClickB():GetAttribute("clickbutton"))
      assert.is_true(wow.PressKey("PAD2"))
      assert.equal(1, ClicksOf(dialog, "Cancel"))
      assert.is_true(dialog.clicks[1].secure)
      assert.is_false(dialog:IsShown())
      assert.equal(0, dialog.purchases)
      AssertUnbound()
      AssertSecureClicksOnly()
    end)

    it("AC3: waiting for the quote, both keys are bound but do nothing and no icon shows", function()
      Open()
      assert.equal("WaitingForQuote", dialog.state)
      AssertBound()
      assert.is_nil(ClickA():GetAttribute("clickbutton"))
      assert.is_nil(ClickB():GetAttribute("clickbutton"))
      AssertIcons({})
      wow.PressKey("PAD1")
      wow.PressKey("PAD2")
      assert.same({}, dialog.clicks)
      assert.is_true(dialog:IsShown())
    end)

    it("AC3: a second A after the purchase started does nothing", function()
      Open("PriceConfirmed")
      wow.PressKey("PAD1")
      assert.equal("Purchasing", dialog.state)
      assert.is_nil(ClickA():GetAttribute("clickbutton"))
      AssertIcons({}) -- Cancel is disabled while purchasing
      wow.PressKey("PAD1")
      wow.PressKey("PAD2")
      assert.equal(1, dialog.purchases)
      assert.equal(1, #dialog.clicks)
      dialog:SetState("Waiting")
      wow.PressKey("PAD1")
      assert.equal(1, dialog.purchases)
      AssertBound()
      AssertIcons({})
    end)

    it("AC3: with too little gold A does nothing and B cancels", function()
      dialog.notEnoughMoney = true
      Open("PriceConfirmed")
      assert.is_nil(ClickA():GetAttribute("clickbutton"))
      AssertIcons({ cancel = true })
      wow.PressKey("PAD1")
      assert.same({}, dialog.clicks)
      wow.PressKey("PAD2")
      assert.equal(1, ClicksOf(dialog, "Cancel"))
      assert.is_false(dialog:IsShown())
      assert.equal(0, dialog.purchases)
    end)

    it("AC4: price unavailable: only Okay has an icon (A), A presses Okay and closes", function()
      Open("PriceUnavailable")
      AssertIcons({ okay = true })
      wow.PressKey("PAD1")
      assert.equal(1, ClicksOf(dialog, "Okay"))
      assert.is_false(dialog:IsShown())
      AssertUnbound()
      AssertSecureClicksOnly()
    end)

    it("AC4: B presses Okay too", function()
      Open("PriceUnavailable")
      wow.PressKey("PAD2")
      assert.equal(1, ClicksOf(dialog, "Okay"))
      assert.is_false(dialog:IsShown())
      AssertUnbound()
    end)

    it("the icons follow the targets when the state changes", function()
      Open("PriceConfirmed")
      AssertIcons({ buyNow = true, cancel = true })
      dialog:SetState("PriceUnavailable")
      AssertIcons({ okay = true })
      dialog:SetState("PriceConfirmed")
      AssertIcons({ buyNow = true, cancel = true })
    end)

    it("with nothing changed the poll calls nothing on the icons", function()
      Open("PriceConfirmed")
      local calls = {}
      for _, field in pairs(BUTTONS) do
        local icon = IconOn(dialog[field])
        for _, object in ipairs({ icon, icon.icon, icon.label }) do Watch(object, calls) end
      end
      for _ = 1, 5 do wow.AdvanceTime(0.25) end
      assert.same({}, calls)
      dialog.CancelButton:Disable() -- outside SetState: only the poll sees it
      wow.AdvanceTime(0.25)
      assert.same({ SetShown = true }, calls)
      AssertIcons({ buyNow = true })
      dialog.CancelButton:Enable()
      wow.AdvanceTime(0.25)
      AssertIcons({ buyNow = true, cancel = true })
    end)

    describe("AC5: every way the dialog closes unbinds", function()
      it("Cancel (B)", function()
        Open("PriceConfirmed")
        wow.PressKey("PAD2")
        AssertUnbound()
      end)

      it("Okay (A)", function()
        Open("PriceUnavailable")
        wow.PressKey("PAD1")
        AssertUnbound()
      end)

      it("purchase success hides the dialog", function()
        Open("PriceConfirmed")
        wow.PressKey("PAD1")
        dialog:Hide()
        AssertUnbound()
      end)

      it("quote expiry hides the dialog", function()
        Open("PriceConfirmed")
        AssertBound()
        dialog:Hide()
        AssertUnbound()
      end)

      it("a tab change closes the dialog", function()
        Open("PriceConfirmed")
        ah.Tabs[1]:Click() -- a mouse click on Buy (the dialog runs in its own mode)
        assert.is_false(dialog:IsShown())
        AssertUnbound()
      end)

      it("the AH closing leaves IsShown true but nothing rebinds", function()
        Open("PriceConfirmed")
        ah:Hide()
        assert.is_true(dialog:IsShown())
        assert.is_false(dialog:IsVisible())
        AssertUnbound()
        -- Anything that re-evaluates still sees the dialog as down.
        wow.SetGamepadFocus(ah, true)
        dialog:SetState("PriceConfirmed")
        wow.FireEvent("INPUT_DEVICE_INTERFACE_TRANSITION", 1, 1)
        EnterCombat()
        LeaveCombat()
        wow.AdvanceTime(1)
        AssertUnbound()
        assert.is_false(ns.TabSwitch.IsPaused("AuctionHouse"))
      end)

      it("after closing, a /click on the secure buttons does nothing", function()
        Open("PriceConfirmed")
        wow.PressKey("PAD2")
        local before = #dialog.clicks
        ClickA().scripts.OnClick(ClickA(), "LeftButton", true)
        ClickB().scripts.OnClick(ClickB(), "LeftButton", true)
        assert.equal(before, #dialog.clicks)
      end)
    end)

    describe("AC6: bumper switching pauses while the dialog is up", function()
      it("opening removes LB/RB and the AH icons; closing restores them while focused", function()
        local tsOwner = Binding("PADLSHOULDER")
        assert.is_not_nil(tsOwner)
        assert.is_true(_G[AH_ICONS]:IsVisible())
        Open("PriceConfirmed")
        assert.is_nil(Binding("PADLSHOULDER"))
        assert.is_nil(Binding("PADRSHOULDER"))
        assert.is_false(_G[AH_ICONS]:IsVisible())
        assert.is_true(ns.TabSwitch.IsPaused("AuctionHouse"))
        local selected = ah.selectedTab
        assert.is_false(wow.PressBumper("RIGHT"))
        assert.equal(selected, ah.selectedTab)
        assert.is_true(dialog:IsShown())
        AssertBound()

        wow.PressKey("PAD2")
        assert.is_false(ns.TabSwitch.IsPaused("AuctionHouse"))
        assert.equal(tsOwner, (Binding("PADLSHOULDER")))
        assert.is_not_nil(Binding("PADRSHOULDER"))
        assert.is_true(_G[AH_ICONS]:IsVisible())
        AssertUnbound()
      end)

      it("the two features use different owners and never clear each other's keys", function()
        local tsOwner = Binding("PADLSHOULDER")
        Open("PriceConfirmed")
        local ownOwner = Binding("PAD1")
        assert.are_not.equal(tsOwner, ownOwner)
        -- Bind the bumpers again on TabSwitch's owner alongside ours, then clear each in turn.
        _G.SetOverrideBindingClick(tsOwner, true, "PADLSHOULDER", "X", "LeftButton")
        _G.ClearOverrideBindings(tsOwner)
        AssertBound()
        _G.SetOverrideBindingClick(tsOwner, true, "PADLSHOULDER", "X", "LeftButton")
        _G.ClearOverrideBindings(ownOwner)
        assert.equal(tsOwner, (Binding("PADLSHOULDER")))
        assert.is_nil(Binding("PAD1"))
      end)

      it("calls SetPaused only when the paused value changes", function()
        local calls = {}
        local original = ns.TabSwitch.SetPaused
        ns.TabSwitch.SetPaused = function(key, source, paused)
          calls[#calls + 1] = { key, source, paused }
          return original(key, source, paused)
        end
        Open("PriceConfirmed")
        dialog:SetState("PriceUpdated")
        wow.AdvanceTime(1)
        wow.SetGamepadFocus(ah, true)
        wow.PressKey("PAD2")
        dialog:Hide()
        assert.same({ { "AuctionHouse", "AHBuyConfirm", true }, { "AuctionHouse", "AHBuyConfirm", false } }, calls)
      end)

      it("with the setting off, the dialog doesn't pause the bumpers (user decision)", function()
        SetEnabled(false)
        Open("PriceConfirmed")
        assert.is_false(ns.TabSwitch.IsPaused("AuctionHouse"))
        assert.is_not_nil(Binding("PADLSHOULDER"))
        AssertUnbound()
      end)
    end)

    describe("AC7: combat", function()
      it("opening in combat binds and shows nothing; after combat it binds with current targets", function()
        EnterCombat()
        local calls = #wow.overrideCalls
        Open("PriceConfirmed")
        assert.equal(calls, #wow.overrideCalls)
        assert.is_nil(Binding("PAD1"))
        AssertIcons({})
        assert.is_nil(ClickA():GetAttribute("clickbutton"))
        assert.is_true(ns.TabSwitch.IsPaused("AuctionHouse")) -- recorded only
        dialog:SetState("PriceUnavailable")
        LeaveCombat()
        AssertBound()
        assert.equal(dialog.OkayButton, ClickA():GetAttribute("clickbutton"))
        assert.equal(dialog.OkayButton, ClickB():GetAttribute("clickbutton"))
        AssertIcons({ okay = true })
        assert.is_nil(Binding("PADLSHOULDER"))
        assert.same({}, wow.blocked)
      end)

      it("PLAYER_REGEN_DISABLED while bound unbinds and hides the icons", function()
        Open("PriceConfirmed")
        AssertBound()
        EnterCombat()
        AssertUnbound()
        -- In combat, nothing retargets or shows.
        dialog:SetState("PriceUnavailable")
        wow.AdvanceTime(1)
        ns.AHBuyConfirm.SettingsChanged()
        wow.FireEvent("INPUT_DEVICE_INTERFACE_TRANSITION", 1, 1)
        wow.SetGamepadFocus(ah, true)
        assert.is_nil(ClickA():GetAttribute("clickbutton"))
        AssertIcons({})
        wow.PressKey("PAD1")
        assert.same({}, dialog.clicks)
        LeaveCombat()
        AssertBound()
        assert.equal(dialog.OkayButton, ClickA():GetAttribute("clickbutton"))
        assert.same({}, wow.blocked)
      end)

      it("a dialog closed during combat stays unbound and unpauses after combat", function()
        Open("PriceConfirmed")
        EnterCombat()
        dialog:Hide()
        LeaveCombat()
        AssertUnbound()
        assert.is_false(ns.TabSwitch.IsPaused("AuctionHouse"))
        assert.is_not_nil(Binding("PADLSHOULDER"))
        assert.same({}, wow.blocked)
      end)

      it("PLAYER_REGEN_DISABLED fired after lockdown started touches no protected state", function()
        Open("PriceConfirmed")
        wow.inCombat = true
        local calls = #wow.overrideCalls
        wow.FireEvent("PLAYER_REGEN_DISABLED")
        -- Nothing protected can change now, so the keys stay live and the icons stay with them.
        assert.equal(calls, #wow.overrideCalls)
        AssertIcons({ buyNow = true, cancel = true })
        AssertBound()
        assert.same({}, wow.blocked)
        LeaveCombat()
        AssertBound()
        AssertIcons({ buyNow = true, cancel = true })
      end)
    end)

    describe("AC9: the setting", function()
      it("turning it off while bound unbinds and unpauses at once; on again rebinds", function()
        Open("PriceConfirmed")
        AssertBound()
        SetEnabled(false)
        AssertUnbound()
        assert.is_false(ns.TabSwitch.IsPaused("AuctionHouse"))
        assert.is_not_nil(Binding("PADLSHOULDER"))
        SetEnabled(true)
        AssertBound()
        AssertIcons({ buyNow = true, cancel = true })
        assert.is_true(ns.TabSwitch.IsPaused("AuctionHouse"))
        assert.is_nil(Binding("PADLSHOULDER"))
      end)

      it("in combat SettingsChanged does nothing; PLAYER_REGEN_ENABLED applies it", function()
        Open("PriceConfirmed")
        EnterCombat()
        local calls = #wow.overrideCalls
        ns.db.ahBuyConfirm.enabled = false
        ns.AHBuyConfirm.SettingsChanged()
        assert.equal(calls, #wow.overrideCalls)
        LeaveCombat()
        AssertUnbound()
        assert.is_false(ns.TabSwitch.IsPaused("AuctionHouse"))
        assert.same({}, wow.blocked)
      end)
    end)

    describe("AC11: mouse and keyboard", function()
      it("in Mkb style, opening the dialog binds nothing and shows no icon", function()
        wow.SetInputStyle("Mkb")
        wow.FireEvent("INPUT_DEVICE_INTERFACE_TRANSITION", 1, 0)
        Open("PriceConfirmed")
        AssertUnbound()
        AssertIcons({})
        wow.AdvanceTime(1)
        AssertIcons({})
      end)

      it("switching to Mkb while bound unbinds; back to Gamepad rebinds", function()
        Open("PriceConfirmed")
        AssertBound()
        wow.SetInputStyle("Mkb")
        wow.FireEvent("INPUT_DEVICE_INTERFACE_TRANSITION", 1, 0)
        AssertUnbound()
        wow.SetInputStyle("Gamepad")
        wow.FireEvent("INPUT_DEVICE_INTERFACE_TRANSITION", 0, 1)
        AssertBound()
      end)
    end)

    it("focus moving away unbinds; focus coming back rebinds", function()
      Open("PriceConfirmed")
      local other = _G.CreateFrame("Frame", "SomeOtherFrame", _G.UIParent)
      wow.SetGamepadFocus(other, true)
      AssertUnbound()
      wow.SetGamepadFocus(ah, true)
      AssertBound()
      assert.equal(dialog.BuyNowButton, ClickA():GetAttribute("clickbutton"))
    end)

    it("a stale target is fixed by the poll without re-setting the bindings", function()
      Open("PriceConfirmed")
      local calls = #wow.overrideCalls
      dialog.BuyNowButton:Disable() -- outside SetState
      wow.AdvanceTime(0.25)
      assert.is_nil(ClickA():GetAttribute("clickbutton"))
      AssertIcons({ cancel = true })
      dialog.BuyNowButton:Enable()
      wow.AdvanceTime(0.25)
      assert.equal(dialog.BuyNowButton, ClickA():GetAttribute("clickbutton"))
      AssertIcons({ buyNow = true, cancel = true })
      assert.equal(calls, #wow.overrideCalls)
      AssertBound()
    end)

    it("the poll takes the keys back when another owner sets them", function()
      Open("PriceConfirmed")
      _G.SetOverrideBindingClick(_G.UIParent, true, "PAD1", "Other", "LeftButton")
      assert.equal("Other", wow.overrideBindings[_G.UIParent].PAD1.button)
      assert.equal("CLICK Other:LeftButton", _G.GetBindingAction("PAD1", true))
      wow.AdvanceTime(0.25)
      assert.equal("CLICK " .. NAME_A .. ":LeftButton", _G.GetBindingAction("PAD1", true))
      assert.equal("CLICK " .. NAME_B .. ":LeftButton", _G.GetBindingAction("PAD2", true))
      assert.is_true(wow.PressKey("PAD1"))
      assert.equal(1, dialog.purchases)
      assert.is_true(dialog.clicks[1].secure)
      -- PAD2 taken alone is noticed too.
      _G.SetOverrideBindingClick(_G.UIParent, true, "PAD2", "Other", "LeftButton")
      wow.AdvanceTime(0.25)
      assert.equal("CLICK " .. NAME_B .. ":LeftButton", _G.GetBindingAction("PAD2", true))
      assert.same({}, wow.blocked)
    end)

    for module, reader in pairs({ RingEditor = "HoldsKeys", SettingsWindow = "HoldsKeys", WhatsNew = "HoldsKeys",
        Ring = "IsPressOpen" }) do
      it("the poll leaves PAD1/PAD2 alone while " .. module .. " holds the keys, or its read raises", function()
        Open("PriceConfirmed")
        local shown
        ns[module] = { [reader] = function() return shown() end }
        for _, read in ipairs({ function() return true end, function() error("x") end }) do
          shown = read
          _G.SetOverrideBindingClick(_G.UIParent, true, "PAD1", "Other", "LeftButton")
          local calls = #wow.overrideCalls
          wow.AdvanceTime(0.25)
          wow.AdvanceTime(0.25)
          assert.equal("CLICK Other:LeftButton", _G.GetBindingAction("PAD1", true))
          assert.equal(calls, #wow.overrideCalls)
          shown = function() return false end
          wow.AdvanceTime(0.25)
          assert.equal("CLICK " .. NAME_A .. ":LeftButton", _G.GetBindingAction("PAD1", true))
        end
        ns[module] = nil
        _G.SetOverrideBindingClick(_G.UIParent, true, "PAD1", "Other", "LeftButton")
        wow.AdvanceTime(0.25)
        assert.equal("CLICK " .. NAME_A .. ":LeftButton", _G.GetBindingAction("PAD1", true))
        assert.same({}, wow.errors)
        assert.same({}, wow.blocked)
      end)
    end

    -- With the real windows, once one has joined LT/RT switching: the focused window has A and B.
    for module, prefix in pairs({ RingEditor = "SofaboundRing_Editor_", SettingsWindow = "SofaboundSettings_Key" }) do
      it("A goes to " .. module .. " or to the dialog, whichever has the focus", function()
        wow.MakeGameTooltip()
        Open("PriceConfirmed")
        assert.is_true(ns[module].Open())
        local window = _G.GamepadMode.FrameControlsManager.focusedFrame
        assert.equal("CLICK " .. prefix .. "A:LeftButton", _G.GetBindingAction("PAD1", true)) -- at once
        wow.PressKey("PAD1")
        wow.AdvanceTime(0.5)
        assert.equal("CLICK " .. prefix .. "A:LeftButton", _G.GetBindingAction("PAD1", true))
        Focus()
        for _ = 1, 3 do
          assert.equal("CLICK " .. NAME_A .. ":LeftButton", _G.GetBindingAction("PAD1", true))
          assert.equal("CLICK " .. NAME_B .. ":LeftButton", _G.GetBindingAction("PAD2", true))
          wow.AdvanceTime(0.25)
        end
        assert.is_true(ns[module].IsShown())
        assert.equal(0, dialog.purchases)
        assert.is_true(wow.PressKey("PAD1"))
        assert.equal(1, dialog.purchases)
        wow.SetGamepadFocus(window, true)
        assert.equal("CLICK " .. prefix .. "A:LeftButton", _G.GetBindingAction("PAD1", true))
        wow.PressKey("PAD1")
        assert.equal(1, dialog.purchases)
        AssertSecureClicksOnly()
        assert.same({}, wow.errors)
      end)
    end

    -- With the real windows, when they can't join LT/RT switching: while one is up, A must never reach Buy Now.
    for module, prefix in pairs({ RingEditor = "SofaboundRing_Editor_", SettingsWindow = "SofaboundSettings_Key",
        WhatsNew = "SofaboundWhatsNew_Key" }) do
      describe("with " .. module .. " over the dialog", function()
        before_each(function() _G.GamepadMode.FrameControlsManager.HandlePopupShown = nil end)

        local function OpenWindow()
          wow.MakeGameTooltip()
          assert.is_true(ns[module].Open())
        end

        local function AssertKeys(a, b)
          assert.equal("CLICK " .. a .. ":LeftButton", _G.GetBindingAction("PAD1", true))
          assert.equal("CLICK " .. b .. ":LeftButton", _G.GetBindingAction("PAD2", true))
        end

        -- No time passes, so the window's own poll can't have put the keys back.
        local function AssertWindowHasKeys()
          AssertKeys(prefix .. "A", prefix .. "B")
          wow.PressKey("PAD1")
          assert.same({}, wow.secureClicks)
          assert.equal(0, dialog.purchases)
        end

        local function AssertDialogGetsKeysAfterClose()
          ns[module].Close()
          assert.is_false(ns[module].IsShown())
          wow.AdvanceTime(0.25)
          AssertKeys(NAME_A, NAME_B)
          assert.is_true(wow.PressKey("PAD1"))
          assert.equal(1, dialog.purchases)
          AssertSecureClicksOnly()
          assert.same({}, wow.errors)
        end

        it("switching to the mouse and back leaves A and B with the window", function()
          Open("PriceConfirmed")
          OpenWindow()
          for style, name in ipairs({ "Mkb", "Gamepad" }) do
            wow.SetInputStyle(name)
            wow.FireEvent("INPUT_DEVICE_INTERFACE_TRANSITION", style - 1, 2 - style)
          end
          assert.equal(dialog.BuyNowButton, ClickA():GetAttribute("clickbutton"))
          AssertWindowHasKeys()
          AssertDialogGetsKeysAfterClose()
        end)

        it("a quote that arrives leaves A and B with the window, but updates the dialog's side", function()
          Open()
          OpenWindow()
          dialog:SetState("PriceConfirmed")
          assert.equal(dialog.BuyNowButton, ClickA():GetAttribute("clickbutton"))
          AssertIcons({ buyNow = true, cancel = true })
          AssertWindowHasKeys()
          AssertDialogGetsKeysAfterClose()
        end)

        -- The test helpers need GetBindingAction, so it's missing only while the addon runs.
        for _, case in ipairs({ "dialog opened first", "window opened first", "dialog losing focus in between" }) do
          it("without GetBindingAction the keys still go to the dialog after it: " .. case, function()
            local getAction = _G.GetBindingAction
            _G.GetBindingAction = nil
            if case ~= "window opened first" then Open() end
            OpenWindow()
            if case == "window opened first" then Open() end
            if case == "dialog losing focus in between" then
              wow.SetGamepadFocus(_G.CreateFrame("Frame", "SomeOtherFrame", _G.UIParent), true)
              Focus()
            end
            dialog:SetState("PriceConfirmed")
            wow.AdvanceTime(0.25)
            _G.GetBindingAction = getAction
            AssertWindowHasKeys()
            _G.GetBindingAction = nil
            ns[module].Close()
            wow.AdvanceTime(0.25)
            local calls = #wow.overrideCalls
            wow.AdvanceTime(0.25)
            assert.equal(calls, #wow.overrideCalls) -- set once, not on every poll
            _G.GetBindingAction = getAction
            AssertKeys(NAME_A, NAME_B)
            wow.PressKey("PAD1")
            assert.equal(1, dialog.purchases)
            assert.same({}, wow.errors)
          end)
        end
      end)
    end

    it("without GetBindingAction the poll still makes no override calls", function()
      local getAction = _G.GetBindingAction
      _G.GetBindingAction = nil
      Open("PriceConfirmed")
      local calls = #wow.overrideCalls
      dialog.BuyNowButton:Disable()
      wow.AdvanceTime(0.25)
      assert.is_nil(ClickA():GetAttribute("clickbutton"))
      wow.AdvanceTime(0.25)
      assert.equal(calls, #wow.overrideCalls)
      _G.GetBindingAction = getAction -- the test helpers read it
      AssertBound()
    end)

    it("the poll is throttled to 0.2 s", function()
      Open("PriceConfirmed")
      dialog.BuyNowButton:Disable()
      wow.AdvanceTime(0.1)
      assert.equal(dialog.BuyNowButton, ClickA():GetAttribute("clickbutton"))
      wow.AdvanceTime(0.15)
      assert.is_nil(ClickA():GetAttribute("clickbutton"))
    end)
  end)

  describe("AC6: no Blizzard prompt, footer or button icon code (specs 007, 036)", function()
    local function Source(file)
      local handle = assert(io.open("Sofabound/" .. file, "r"))
      local source = handle:read("*a")
      handle:close()
      return source
    end

    local function Count(source, word)
      local n, from = 0, 1
      while true do
        local at = source:find(word, from, true)
        if not at then return n end
        n, from = n + 1, at + #word
      end
    end

    it("ControllerUI.lua and AHBuyConfirm.lua name none of it", function()
      local banned = { "CreatePromptedBindingFooter", "InputPromptLegend", "PromptedBinding", "InputPrompt",
        "GamepadMode", "AddGamepadIconToButton", "InputIconTextureFrame",
        "SmartNavigation_", "SmartNavigation:", "SmartNavigation." }
      for _, file in ipairs({ "ControllerUI.lua", "AHBuyConfirm.lua" }) do
        local source = Source(file)
        for _, word in ipairs(banned) do
          assert.equal(0, Count(source, word), file .. " mentions " .. word)
        end
      end
      assert.equal(0, Count(Source("ControllerUI.lua"), "EventRegistry"))
      assert.equal(1, Count(Source("AHBuyConfirm.lua"), "RegisterCallback"))
    end)
  end)

  describe("AC8: purchases only through Blizzard's secure click", function()
    it("no addon file names the Auction House API or the dialog's methods", function()
      local banned = { "ConfirmCommoditiesPurchase", "StartCommoditiesPurchase", "BuyNow(",
        "Cancel(", "SetItemID", "SetDialogOverlayShown", ":Click(", "SetDisplayMode", "C_AuctionHouse" }
      for _, file in ipairs(wow.TocFiles()) do
        local handle = assert(io.open("Sofabound/" .. file, "r"))
        local source = handle:read("*a")
        handle:close()
        for _, word in ipairs(banned) do
          assert.is_nil(source:find(word, 1, true), file .. " mentions " .. word)
        end
      end
    end)

    local function Fields(object)
      local copy = {}
      for k, v in pairs(object) do copy[k] = v end
      return copy
    end

    -- Stub bookkeeping: Sofabound's icons are children of the buttons.
    local IGNORED = { children = true }

    local function AssertSame(before, after, what, allowed)
      for k, v in pairs(after) do
        if not IGNORED[k] and not (allowed and allowed[k]) then
          assert.equal(before[k], v, what .. "." .. tostring(k) .. " was added or changed")
        end
      end
      for k in pairs(before) do
        if not IGNORED[k] then assert.is_not_nil(after[k], what .. "." .. tostring(k) .. " was removed") end
      end
    end

    it("setup adds or changes nothing on the dialog, buttons or text except the SetState post-hook", function()
      Init()
      local snap, original, shows, hides
      local buttonReads, textReads = {}, {}
      LoadAuctionHouse(function(frame)
        local d = frame.BuyDialog
        shows, hides = 0, 0
        d:SetScript("OnShow", function() shows = shows + 1 end)
        d:SetScript("OnHide", function() hides = hides + 1 end)
        original = d.SetState
        snap = { dialog = Fields(d), buttons = {} }
        for _, key in ipairs({ "BuyNowButton", "CancelButton", "OkayButton" }) do
          snap.buttons[key] = { fields = Fields(d[key]), scripts = Fields(d[key].scripts),
            text = Fields(d[key].Text) }
          Watch(d[key], buttonReads)
          Watch(d[key].Text, textReads)
        end
      end)
      AssertSame(snap.dialog, Fields(dialog), "BuyDialog", { SetState = true })
      assert.are_not.equal(original, dialog.SetState) -- hooked (post-hook)
      Focus()

      -- Full flows.
      Open("PriceConfirmed")
      assert.is_true(dialog.CancelButton:IsEnabled()) -- the original SetState applied its states
      wow.PressKey("PAD1")
      dialog:Hide()
      Open("PriceUnavailable")
      assert.is_true(dialog.OkayButton:IsShown())
      wow.PressKey("PAD2")
      Open("PriceConfirmed")
      wow.PressKey("PAD2")
      ah:Hide()
      ah:Show()

      assert.equal(3, shows)
      assert.equal(3, hides)
      assert.equal(3, #dialog.clicks)
      AssertSecureClicksOnly()
      local STATE = { shown = true, enabled = true }
      for key, saved in pairs(snap.buttons) do
        AssertSame(saved.fields, Fields(dialog[key]), key, STATE)
        AssertSame(saved.scripts, Fields(dialog[key].scripts), key .. ".scripts")
        AssertSame(saved.text, Fields(dialog[key].Text), key .. ".Text")
      end
      -- Sofabound looks up these reading methods only (Click just to check it exists), and none on the text.
      assert.same({ Click = true, IsShown = true, IsEnabled = true, GetObjectType = true, GetFontString = true },
        buttonReads)
      assert.same({}, textReads)
    end)
  end)

  describe("AC10: missing pieces skip quietly", function()
    local function AssertSkipped()
      assert.equal("skipped", ns.AHBuyConfirm.GetStatus())
      assert.equal(0, CountNamedPrefix("SofaboundAHBuyConfirm"))
      Focus()
      Open("PriceConfirmed")
      assert.is_nil(Binding("PAD1"))
      assert.is_nil(Binding("PAD2"))
      assert.is_false(ns.TabSwitch.IsPaused("AuctionHouse"))
      -- AH bumper switching still works.
      dialog:Hide()
      wow.SetGamepadFocus(ah, true)
      assert.is_not_nil(Binding("PADRSHOULDER"))
      local before = ah.selectedTab
      assert.is_true(wow.PressBumper("RIGHT"))
      assert.equal(before + 1, ah.selectedTab)
      assert.same({}, wow.blocked)
    end

    --- Loads the AH with `field` removed from `holder(frame)` during setup only (the fake needs it
    --  afterwards to keep working).
    local function LoadWithout(holder, field)
      local saved
      assert.has_no.errors(function()
        LoadAuctionHouse(function(frame)
          local tbl = holder(frame)
          saved = tbl[field]
          tbl[field] = nil
        end)
      end)
      holder(ah)[field] = saved
    end

    before_each(function() Init() end)

    it("no BuyDialog", function()
      LoadWithout(function(frame) return frame end, "BuyDialog")
      AssertSkipped()
    end)

    it("a missing OkayButton", function()
      LoadWithout(function(frame) return frame.BuyDialog end, "OkayButton")
      AssertSkipped()
    end)

    it("a BuyDialog without SetState", function()
      LoadWithout(function(frame) return frame.BuyDialog end, "SetState")
      AssertSkipped()
    end)

    it("hooksecurefunc missing", function()
      assert.has_no.errors(function() LoadAuctionHouse(function() _G.hooksecurefunc = nil end) end)
      AssertSkipped()
    end)

    it("a missing piece at initialization (AH already loaded) raises nothing", function()
      ns = wow.LoadAddon()
      wow.InstallGamepadUI()
      wow.SetInputStyle("Gamepad")
      local frame = wow.MakeAuctionHouse()
      local cancel = frame.BuyDialog.CancelButton
      frame.BuyDialog.CancelButton = nil
      wow.loadedAddOns.Blizzard_AuctionHouseUI = true
      assert.has_no.errors(function() Init() end)
      frame.BuyDialog.CancelButton = cancel
      ah, dialog = frame, frame.BuyDialog
      AssertSkipped()
    end)

    it("a setup that fails late leaves no icon showing", function()
      LoadWithout(function(frame)
        frame.BuyDialog.HookScript = function() error("boom") end
        return frame
      end, "unused")
      assert.equal("skipped", ns.AHBuyConfirm.GetStatus())
      Focus()
      Open("PriceConfirmed")
      AssertIcons({})
      assert.is_nil(Binding("PAD1"))
    end)

    describe("an icon that can't be made (spec 036 AC7)", function()
      local function AssertStillWorks()
        assert.equal("done", ns.AHBuyConfirm.GetStatus())
        Focus()
        Open("PriceConfirmed")
        AssertBound()
        assert.is_nil(IconOn(dialog.BuyNowButton))
        wow.PressKey("PAD1")
        assert.equal(1, dialog.purchases)
        dialog:SetState("PriceConfirmed")
        wow.PressKey("PAD2")
        assert.equal(1, ClicksOf(dialog, "Cancel"))
        assert.is_false(dialog:IsShown())
        assert.is_nil(Binding("PAD1"))
        AssertSecureClicksOnly()
      end

      it("no GetFontString, or one returning nil: only that icon is left out", function()
        for _, getter in ipairs({ false, function() end }) do
          ns = wow.LoadAddon()
          wow.InstallGamepadUI()
          wow.SetInputStyle("Gamepad")
          Init()
          LoadAuctionHouse(function(frame) frame.BuyDialog.BuyNowButton.GetFontString = getter end)
          AssertStillWorks()
          Open("PriceConfirmed")
          assert.is_true(IconOn(dialog.CancelButton):IsVisible())
        end
      end)

      it("making the icons raises: none shows", function()
        local original = ns.ControllerUI.NewKeyIcon
        ns.ControllerUI.NewKeyIcon = function(name, parent, key, label, size)
          -- Only on the dialog's buttons: TabSwitch makes its own icons for the AH.
          if parent:GetParent() == dialog then error("boom") end
          return original(name, parent, key, label, size)
        end
        LoadAuctionHouse()
        AssertStillWorks()
        assert.is_nil(IconOn(dialog.CancelButton))
      end)
    end)

    it("ADDON_LOADED for the AH in combat defers setup until after combat", function()
      ah = wow.MakeAuctionHouse()
      dialog = ah.BuyDialog
      wow.loadedAddOns.Blizzard_AuctionHouseUI = true
      EnterCombat()
      wow.FireEvent("ADDON_LOADED", "Blizzard_AuctionHouseUI")
      assert.is_nil(ns.AHBuyConfirm.GetStatus())
      assert.equal(0, CountNamedPrefix("SofaboundAHBuyConfirm"))
      LeaveCombat()
      assert.equal("done", ns.AHBuyConfirm.GetStatus())
      Focus()
      Open("PriceConfirmed")
      assert.equal(dialog.BuyNowButton, ClickA():GetAttribute("clickbutton"))
      assert.same({}, wow.blocked)
    end)
  end)
end)

---------------------------------------------------------------------------
-- IsDialogVisible (spec 021 T3): a read-only getter for the stick scrolling's modal check
---------------------------------------------------------------------------
describe("AHBuyConfirm.IsDialogVisible (spec 021)", function()
  local ns, ah

  before_each(function()
    ns = wow.LoadAddon()
    wow.InstallGamepadUI()
    wow.SetInputStyle("Gamepad")
  end)

  local function LoadAuctionHouse()
    ah = wow.MakeAuctionHouse()
    wow.loadedAddOns.Blizzard_AuctionHouseUI = true
    wow.FireEvent("ADDON_LOADED", "Blizzard_AuctionHouseUI")
  end

  it("is false before setup, even with a visible dialog", function()
    assert.is_false(ns.AHBuyConfirm.IsDialogVisible())
    wow.FireEvent("ADDON_LOADED", wow.ADDON_NAME)
    ah = wow.MakeAuctionHouse()
    ah.BuyDialog:Show()
    assert.is_true(ah.BuyDialog:IsVisible())
    assert.is_false(ns.AHBuyConfirm.IsDialogVisible())
  end)

  it("follows the dialog's visibility whatever the setting says", function()
    wow.FireEvent("ADDON_LOADED", wow.ADDON_NAME)
    LoadAuctionHouse()
    assert.is_false(ns.AHBuyConfirm.IsDialogVisible())
    for _, enabled in ipairs({ true, false }) do
      ns.db.ahBuyConfirm.enabled = enabled
      ah.BuyDialog:Show()
      assert.is_true(ns.AHBuyConfirm.IsDialogVisible(), tostring(enabled))
      ah.BuyDialog:Hide()
      assert.is_false(ns.AHBuyConfirm.IsDialogVisible(), tostring(enabled))
    end
  end)

  it("is false when the AH is hidden (IsVisible, not IsShown)", function()
    wow.FireEvent("ADDON_LOADED", wow.ADDON_NAME)
    LoadAuctionHouse()
    ah.BuyDialog:Show()
    ah:Hide()
    assert.is_true(ah.BuyDialog:IsShown())
    assert.is_false(ns.AHBuyConfirm.IsDialogVisible())
  end)

  it("is false after a skipped setup", function()
    wow.FireEvent("ADDON_LOADED", wow.ADDON_NAME)
    wow.FireEvent("ADDON_LOADED", "Blizzard_AuctionHouseUI") -- no AuctionHouseFrame
    assert.equal("skipped", ns.AHBuyConfirm.GetStatus())
    assert.is_false(ns.AHBuyConfirm.IsDialogVisible())
  end)

  it("changes nothing: no binding, no pause, no icon, no clicks", function()
    wow.FireEvent("ADDON_LOADED", wow.ADDON_NAME)
    LoadAuctionHouse()
    ns.db.ahBuyConfirm.enabled = false
    ah.BuyDialog:Show()
    local calls = #wow.overrideCalls
    ns.AHBuyConfirm.IsDialogVisible()
    assert.equal(calls, #wow.overrideCalls)
    assert.same({}, ah.BuyDialog.clicks)
    for _, field in pairs(BUTTONS) do assert.is_false(IconOn(ah.BuyDialog[field]):IsShown()) end
  end)

  it("is false when the dialog's IsVisible raises", function()
    wow.FireEvent("ADDON_LOADED", wow.ADDON_NAME)
    LoadAuctionHouse()
    ah.BuyDialog.IsVisible = function() error("boom") end
    assert.is_false(ns.AHBuyConfirm.IsDialogVisible())
  end)
end)

---------------------------------------------------------------------------
-- A ring open over the dialog (spec 043 T1): in a Press A session, A and B are the ring's, or A would buy.
---------------------------------------------------------------------------
describe("AHBuyConfirm with a ring open", function()
  local ns, dialog, ring

  local function Load(watched, flick)
    ns = wow.LoadAddon({
      savedVariables = {
        SofaboundDB = { ringFlick = flick, whatsNew = { enabled = false } },
        SofaboundCharDB = { rings = { list = { { id = "1", slices = { { kind = "spell", id = 101 } } } } } },
      },
      beforeLoad = function() if watched then wow.MakeGamepadActionBar() end end,
    })
    if watched then wow.AddGamepadClicks() end
    wow.InstallGamepadUI()
    wow.SetInputStyle("Gamepad")
    wow.FireEvent("ADDON_LOADED", wow.ADDON_NAME)
    wow.FireEvent("VARIABLES_LOADED")
    wow.FireEvent("PLAYER_ENTERING_WORLD", true, false)
    wow.AdvanceTime(0) -- the bars are watched one frame later
    local ah = wow.MakeAuctionHouse()
    dialog = ah.BuyDialog
    wow.loadedAddOns.Blizzard_AuctionHouseUI = true
    wow.FireEvent("ADDON_LOADED", "Blizzard_AuctionHouseUI")
    wow.SetGamepadFocus(ah, true)
    wow.SetStick(2, 0, 0)
    ring = ns.Rings.Get("1")
    assert.equal(watched, ns.Ring.GetHeader():GetAttribute("bars-watched") == true)
  end

  local function Buy()
    dialog:StartPurchase()
    dialog:SetState("PriceConfirmed")
  end

  local function OpenRing()
    wow.RunClickCommand("SofaboundRing1")
    assert.is_true(ring:IsOpen())
  end

  local function LightSlice()
    wow.SetStick(2, 0, 1)
    wow.KeyDown("PADRSTICKUP")
    wow.SetStick(2, 0, 0)
    wow.ReleaseKey("PADRSTICKUP")
  end

  -- A press, then its release a few frames later, with the key state RingPress reads.
  local function Press(key)
    wow.SetKeyDown(key, true)
    wow.KeyDown(key)
    for _ = 1, 3 do wow.AdvanceTime(0.1) end
    wow.SetKeyDown(key, false)
    wow.ReleaseKey(key)
    for _ = 1, 3 do wow.AdvanceTime(0.1) end
  end

  local function AssertKeys(a, b)
    assert.equal("CLICK " .. a .. ":LeftButton", _G.GetBindingAction("PAD1", true))
    assert.equal("CLICK " .. b .. ":LeftButton", _G.GetBindingAction("PAD2", true))
  end

  -- Several polls and a new price later, A and B are still the ring's.
  local function AssertRingKeepsKeys()
    AssertKeys("SofaboundRing_Use", "SofaboundRing1_Close")
    for _ = 1, 3 do wow.AdvanceTime(0.25) end
    dialog:SetState("PriceUpdated")
    AssertKeys("SofaboundRing_Use", "SofaboundRing1_Close")
    assert.is_true(ring:IsOpen())
  end

  local function AssertDialogUntouched()
    assert.is_true(dialog:IsShown())
    assert.same({}, dialog.clicks)
    assert.equal(0, dialog.purchases)
  end

  after_each(function()
    assert.same({}, wow.blocked)
    assert.same({}, wow.errors)
  end)

  local ORDERS = {
    { "the ring opened over the dialog", function() Buy(); wow.AdvanceTime(0.25); OpenRing() end },
    { "the price arriving while the ring is open", function()
      dialog:StartPurchase()
      OpenRing()
      dialog:SetState("PriceConfirmed")
    end },
    { "the dialog appearing while the ring is open", function() OpenRing(); Buy() end },
    { "combat ending while the ring is open", function()
      Buy()
      wow.FireEvent("PLAYER_REGEN_DISABLED")
      wow.inCombat = true
      OpenRing()
      wow.inCombat = false
      wow.FireEvent("PLAYER_REGEN_ENABLED")
    end },
  }
  for _, watched in ipairs({ false, true }) do
    for _, order in ipairs(ORDERS) do
      local suffix = ": " .. order[1] .. ", bars watched = " .. tostring(watched)

      it("Press A: A uses the slice and buys nothing, then works the dialog again" .. suffix, function()
        Load(watched, false)
        order[2]()
        AssertRingKeepsKeys()
        Press("PAD1") -- nothing lit
        AssertDialogUntouched()
        AssertRingKeepsKeys()
        LightSlice()
        AssertRingKeepsKeys()
        Press("PAD1")
        assert.equal(1, #wow.secureActions)
        assert.equal(101, wow.secureActions[1].value)
        assert.is_false(ring:IsOpen())
        AssertDialogUntouched()
        AssertKeys(NAME_A, NAME_B)
        Press("PAD1")
        assert.equal(1, dialog.purchases)
      end)

      it("Press A: B only closes the ring, then cancels in the dialog" .. suffix, function()
        Load(watched, false)
        order[2]()
        LightSlice()
        AssertRingKeepsKeys()
        Press("PAD2")
        assert.is_false(ring:IsOpen())
        assert.same({}, wow.secureActions)
        AssertDialogUntouched()
        AssertKeys(NAME_A, NAME_B)
        Press("PAD2")
        assert.is_false(dialog:IsShown())
        assert.equal(0, dialog.purchases)
      end)
    end

    it("Flick: the dialog keeps A and B, bars watched = " .. tostring(watched), function()
      Load(watched, true)
      Buy()
      OpenRing()
      wow.AdvanceTime(0.25)
      AssertKeys(NAME_A, NAME_B)
      wow.KeyDown("PAD1")
      assert.equal(1, dialog.purchases)
      assert.same({}, wow.secureActions)
    end)
  end
end)
