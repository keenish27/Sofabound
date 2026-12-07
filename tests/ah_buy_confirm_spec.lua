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
local AH_ICONS = "SofaboundTabIndicators_AuctionHouse"

local function ClickA() return _G[NAME_A] end
local function ClickB() return _G[NAME_B] end
local function Footer() return _G[FOOTER] end
local function Prompt(i) return Footer().prompts[i] end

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
-- ChooseFooter (pure, spec 007)
---------------------------------------------------------------------------
describe("AHBuyConfirm.ChooseFooter", function()
  local ChooseFooter

  before_each(function()
    ChooseFooter = wow.LoadAddon().AHBuyConfirm.ChooseFooter
  end)

  local function S(buyShown, buyEnabled, cancelShown, cancelEnabled, okayShown, okayEnabled)
    return {
      buyNow = { shown = buyShown, enabled = buyEnabled },
      cancel = { shown = cancelShown, enabled = cancelEnabled },
      okay = { shown = okayShown, enabled = okayEnabled },
    }
  end

  --- Copies of both results (the module reuses its result tables).
  local function Pair(s)
    local a, b = ChooseFooter(s)
    local function Copy(r) return r and { button = r.button, enabled = r.enabled } or false end
    return { Copy(a), Copy(b) }
  end

  local BUY = { button = "buyNow", enabled = true }
  local BUY_OFF = { button = "buyNow", enabled = false }
  local CANCEL = { button = "cancel", enabled = true }
  local CANCEL_OFF = { button = "cancel", enabled = false }

  it("PriceConfirmed / PriceUpdated: A buyNow enabled, B cancel enabled", function()
    assert.same({ BUY, CANCEL }, Pair(S(true, true, true, true, false, true)))
  end)

  it("WaitingForQuote / Purchasing / Waiting: both present and disabled", function()
    assert.same({ BUY_OFF, CANCEL_OFF }, Pair(S(true, false, true, false, false, true)))
  end)

  it("not enough gold: A disabled, B enabled", function()
    assert.same({ BUY_OFF, CANCEL }, Pair(S(true, false, true, true, false, true)))
  end)

  it("PriceUnavailable: A okay enabled, no B", function()
    assert.same({ { button = "okay", enabled = true }, false }, Pair(S(false, false, false, false, true, true)))
  end)

  it("Okay wins over Buy Now for A, and hides B even with Cancel shown", function()
    assert.same({ { button = "okay", enabled = false }, false }, Pair(S(true, true, true, true, true, false)))
  end)

  it("all hidden and bad input -> nil, nil", function()
    assert.same({ false, false }, Pair(S(false, true, false, true, false, true)))
    assert.same({ false, false }, Pair(nil))
    assert.same({ false, false }, Pair("x"))
    assert.same({ false, false }, Pair({}))
    assert.same({ false, false }, Pair({ buyNow = { shown = 1, enabled = true }, cancel = "yes" }))
  end)

  it("a non-boolean enabled counts as disabled", function()
    assert.same({ BUY_OFF, CANCEL_OFF }, Pair({ buyNow = { shown = true, enabled = 1 }, cancel = { shown = true } }))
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
    assert.is_true(Footer():IsVisible(), "footer hidden while bound")
  end

  local function AssertUnbound()
    assert.is_nil(Binding("PAD1"))
    assert.is_nil(Binding("PAD2"))
    if ClickA() then
      assert.is_nil(ClickA():GetAttribute("clickbutton"))
      assert.is_nil(ClickB():GetAttribute("clickbutton"))
      assert.is_false(Shown(Footer()))
    end
    assert.is_false(PollRunning())
  end

  --- The footer shows `a` and `b` (each nil or { label or false, enabled }), laid out like
  --  Blizzard's footer legend: 10 padding, 24 icons, 4 to the label, 15 between prompts.
  local function AssertFooter(a, b)
    local footer = Footer()
    assert.is_true(footer:IsVisible())
    local x = 10
    for i, want in ipairs({ a or false, b or false }) do
      local prompt = Prompt(i)
      if want then
        local label, enabled = want[1], want[2]
        assert.is_true(Shown(prompt.icon), "prompt " .. i .. " icon hidden")
        assert.equal(enabled, prompt.icon.lookEnabled)
        assert.same({ "TOPLEFT", footer, "TOPLEFT", x, -10 }, prompt.icon.points[1])
        local width = 24
        if label then
          assert.is_true(Shown(prompt.text), "prompt " .. i .. " text hidden")
          assert.equal(label, prompt.text:GetText())
          assert.same(GOLD, prompt.text.textColor)
          assert.equal(enabled and 1 or 0.5, prompt.text:GetAlpha())
          width = width + 4 + 6 * #label
        else
          assert.is_false(Shown(prompt.text), "prompt " .. i .. " text shown")
        end
        x = x + width + 15
      else
        assert.is_false(Shown(prompt.icon), "prompt " .. i .. " icon shown")
        assert.is_false(Shown(prompt.text), "prompt " .. i .. " text shown")
      end
    end
    assert.equal(x - 15 + 10, footer:GetWidth())
    assert.equal(44, footer:GetHeight())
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

    it("sets up on ADDON_LOADED: secure buttons on UIParent, hidden footer under the dialog, nothing bound", function()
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
      local footer = Footer()
      assert.equal(dialog, footer:GetParent())
      assert.same({ { "TOPLEFT", dialog, "BOTTOMLEFT", 0, 0 } }, footer.points)
      assert.equal(1001, footer:GetFrameLevel()) -- above the AH's DialogOverlay (1000)
      assert.equal(2, #footer.prompts)
      assert.equal("PAD1", Prompt(1).icon.bindingKey)
      assert.equal("PAD2", Prompt(2).icon.bindingKey)
      assert.equal("A", Prompt(1).icon.label:GetText())
      assert.equal("B", Prompt(2).icon.label:GetText())
      assert.equal(24, Prompt(1).icon:GetWidth())
      assert.is_false(Shown(footer))
      -- AC5: the old prompts are gone; the footer is the dialog's only Sofabound child.
      assert.is_nil(_G[PROMPT_A])
      assert.is_nil(_G[PROMPT_B])
      local buttons = { [dialog.BuyNowButton] = true, [dialog.CancelButton] = true, [dialog.OkayButton] = true }
      local others = {}
      for _, child in ipairs(dialog.children) do
        if not buttons[child] then others[#others + 1] = child end
      end
      assert.same({ footer }, others)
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
      assert.equal(1, CountNamedPrefix(FOOTER))
      assert.equal(3, CountNamedPrefix("SofaboundAHBuyConfirm")) -- A, B and the footer
    end)
  end)

  describe("with the AH loaded and focused", function()
    before_each(function()
      Init()
      LoadAuctionHouse()
      Focus()
    end)

    it("AC1: A buys once a price is confirmed, with (A) Buy Now (B) Cancel in the footer", function()
      Open("PriceConfirmed")
      AssertBound()
      assert.equal(dialog.BuyNowButton, ClickA():GetAttribute("clickbutton"))
      AssertFooter({ "Buy Now", true }, { "Cancel", true })
      assert.equal(10 + 24 + 4 + 42 + 15 + 24 + 4 + 36 + 10, Footer():GetWidth())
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
      AssertFooter({ "Buy Now", true }, { "Cancel", true })
      wow.PressKey("PAD1")
      assert.equal(1, dialog.purchases)
      assert.same({ button = "BuyNow", secure = true, inCombat = false }, dialog.clicks[1])
      AssertSecureClicksOnly()
    end)

    it("AC1: the footer is parented and anchored under the dialog with the footer atlases", function()
      Open("PriceConfirmed")
      local footer = Footer()
      assert.equal(dialog, footer:GetParent())
      assert.same({ { "TOPLEFT", dialog, "BOTTOMLEFT", 0, 0 } }, footer.points)
      assert.is_true(footer.usesAtlas)
      assert.equal("gamepad-footer-slot-bg", footer.bg:GetAtlas())
      assert.equal("gamepad-footer-slot-frameneutral", footer.border:GetAtlas())
      assert.is_true(footer:IsClampedToScreen())
    end)

    it("the footer icons use the controller's atlas when the icon lookup exists", function()
      wow.InstallInputIcons()
      Open("PriceConfirmed")
      assert.equal("test-PAD1-normal", Prompt(1).icon.icon:GetAtlas())
      assert.equal("test-PAD2-normal", Prompt(2).icon.icon:GetAtlas())
      assert.is_false(Shown(Prompt(1).icon.label))
      dialog:SetState("WaitingForQuote")
      assert.equal("test-PAD1-disabled", Prompt(1).icon.icon:GetAtlas())
      assert.equal("test-PAD2-disabled", Prompt(2).icon.icon:GetAtlas())
    end)

    it("the footer icons fall back to gold A/B text without the icon lookup", function()
      Open("PriceConfirmed")
      assert.is_true(Shown(Prompt(1).icon.label))
      assert.same(GOLD, Prompt(1).icon.label.textColor)
    end)

    describe("AC2: labels", function()
      it("follow the button's own text after the next event-driven update", function()
        Open("PriceConfirmed")
        dialog.BuyNowButton:SetText("Acheter")
        dialog.CancelButton:SetText("Annuler")
        dialog:SetState("PriceUpdated")
        AssertFooter({ "Acheter", true }, { "Annuler", true })
      end)

      it("a label change is also picked up by the poll", function()
        Open("PriceConfirmed")
        dialog.BuyNowButton:SetText("Acheter")
        wow.AdvanceTime(0.25)
        AssertFooter({ "Acheter", true }, { "Cancel", true })
      end)

      it("empty, non-string, secret or unreadable text falls back to the global", function()
        local secret = {}
        _G.issecretvalue = function(value) return value == secret end
        Open()
        for _, text in ipairs({ "", 5, secret, false }) do
          dialog.BuyNowButton:SetText(text)
          dialog.CancelButton.GetText = function() error("no text") end
          dialog:SetState("PriceConfirmed")
          AssertFooter({ "Buy Now", true }, { "Cancel", true })
        end
        dialog.CancelButton.GetText = nil
        dialog.OkayButton:SetText(nil)
        _G.OKAY = "OK!"
        dialog:SetState("PriceUnavailable")
        AssertFooter({ "OK!", true })
      end)

      it("with the global also unusable, the prompt is icon only", function()
        Open()
        dialog.BuyNowButton:SetText("")
        _G.AUCTION_HOUSE_DIALOG_BUY_NOW = nil
        dialog.CancelButton:SetText(nil)
        _G.CANCEL = ""
        dialog:SetState("PriceConfirmed")
        AssertFooter({ false, true }, { false, true })
        assert.equal(10 + 24 + 15 + 24 + 10, Footer():GetWidth())
      end)
    end)

    it("AC2: B cancels, with the B prompt in the footer", function()
      Open("PriceConfirmed")
      AssertFooter({ "Buy Now", true }, { "Cancel", true })
      assert.equal(dialog.CancelButton, ClickB():GetAttribute("clickbutton"))
      assert.is_true(wow.PressKey("PAD2"))
      assert.equal(1, ClicksOf(dialog, "Cancel"))
      assert.is_true(dialog.clicks[1].secure)
      assert.is_false(dialog:IsShown())
      assert.equal(0, dialog.purchases)
      AssertUnbound()
      AssertSecureClicksOnly()
    end)

    it("AC3: waiting for the quote, both keys are bound but do nothing and both prompts are greyed", function()
      Open()
      assert.equal("WaitingForQuote", dialog.state)
      AssertBound()
      assert.is_nil(ClickA():GetAttribute("clickbutton"))
      assert.is_nil(ClickB():GetAttribute("clickbutton"))
      AssertFooter({ "Buy Now", false }, { "Cancel", false })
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
      AssertFooter({ "Buy Now", false }, { "Cancel", false }) -- Cancel is disabled while purchasing
      wow.PressKey("PAD1")
      wow.PressKey("PAD2")
      assert.equal(1, dialog.purchases)
      assert.equal(1, #dialog.clicks)
      dialog:SetState("Waiting")
      wow.PressKey("PAD1")
      assert.equal(1, dialog.purchases)
      AssertBound()
      AssertFooter({ "Buy Now", false }, { "Cancel", false })
    end)

    it("AC3: with too little gold A does nothing and B cancels", function()
      dialog.notEnoughMoney = true
      Open("PriceConfirmed")
      assert.is_nil(ClickA():GetAttribute("clickbutton"))
      AssertFooter({ "Buy Now", false }, { "Cancel", true })
      wow.PressKey("PAD1")
      assert.same({}, dialog.clicks)
      wow.PressKey("PAD2")
      assert.equal(1, ClicksOf(dialog, "Cancel"))
      assert.is_false(dialog:IsShown())
      assert.equal(0, dialog.purchases)
    end)

    it("AC4: price unavailable: the footer shows (A) Okay only, A presses Okay and closes", function()
      Open("PriceUnavailable")
      AssertFooter({ "Okay", true })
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

    it("re-lays out the footer when the targets change; it stays anchored under the dialog", function()
      Open("PriceConfirmed")
      AssertFooter({ "Buy Now", true }, { "Cancel", true })
      dialog:SetState("PriceUnavailable")
      AssertFooter({ "Okay", true })
      assert.equal(10 + 24 + 4 + 24 + 10, Footer():GetWidth())
      dialog:SetState("PriceConfirmed")
      AssertFooter({ "Buy Now", true }, { "Cancel", true })
      assert.same({ { "TOPLEFT", dialog, "BOTTOMLEFT", 0, 0 } }, Footer().points)
    end)

    it("a hidden A moves B to the left edge", function()
      Open("PriceConfirmed")
      dialog.BuyNowButton:Hide() -- outside SetState; the next event-driven update sees it
      wow.FireEvent("INPUT_DEVICE_INTERFACE_TRANSITION", 1, 1)
      AssertFooter(nil, { "Cancel", true })
    end)

    describe("AC4: updates from the poll", function()
      local calls, original

      before_each(function()
        calls = {}
        original = ns.ControllerUI.SetFooterPrompts
        ns.ControllerUI.SetFooterPrompts = function(...)
          local changed = original(...)
          calls[#calls + 1] = { changed = changed, refreshLook = select(3, ...) }
          return changed
        end
      end)

      after_each(function() ns.ControllerUI.SetFooterPrompts = original end)

      it("with nothing changed the poll touches nothing", function()
        Open("PriceConfirmed")
        local width = Footer():GetWidth()
        local looks = 0
        local setIconLook = ns.ControllerUI.SetIconLook
        ns.ControllerUI.SetIconLook = function(...) looks = looks + 1 return setIconLook(...) end
        calls = {}
        wow.AdvanceTime(1)
        for _ = 1, 4 do wow.AdvanceTime(0.25) end
        ns.ControllerUI.SetIconLook = setIconLook
        assert.equal(5, #calls)
        for _, call in ipairs(calls) do
          assert.is_false(call.changed)
          assert.is_false(call.refreshLook)
        end
        assert.equal(0, looks)
        assert.equal(width, Footer():GetWidth())
      end)

      it("an enabled state changed outside SetState updates the look on the next poll", function()
        Open("PriceConfirmed")
        dialog.CancelButton:Disable()
        calls = {}
        wow.AdvanceTime(0.25)
        assert.is_true(calls[1].changed)
        AssertFooter({ "Buy Now", true }, { "Cancel", false })
        dialog.CancelButton:Enable()
        wow.AdvanceTime(0.25)
        AssertFooter({ "Buy Now", true }, { "Cancel", true })
      end)

      it("event-driven updates redraw (refreshLook), so a controller change shows", function()
        Open("PriceConfirmed")
        assert.equal("A", Prompt(1).icon.label:GetText())
        assert.is_true(Shown(Prompt(1).icon.label))
        wow.InstallInputIcons()
        calls = {}
        wow.FireEvent("INPUT_DEVICE_INTERFACE_TRANSITION", 1, 1)
        assert.is_true(calls[1].refreshLook)
        assert.is_true(calls[1].changed)
        assert.equal("test-PAD1-normal", Prompt(1).icon.icon:GetAtlas())
      end)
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
        assert.is_false(Shown(Footer()))
        assert.is_nil(ClickA():GetAttribute("clickbutton"))
        assert.is_true(ns.TabSwitch.IsPaused("AuctionHouse")) -- recorded only
        dialog:SetState("PriceUnavailable")
        LeaveCombat()
        AssertBound()
        assert.equal(dialog.OkayButton, ClickA():GetAttribute("clickbutton"))
        assert.equal(dialog.OkayButton, ClickB():GetAttribute("clickbutton"))
        AssertFooter({ "Okay", true })
        assert.is_nil(Binding("PADLSHOULDER"))
        assert.same({}, wow.blocked)
      end)

      it("PLAYER_REGEN_DISABLED while bound unbinds and hides the footer", function()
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
        assert.is_false(Shown(Footer()))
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
        -- Nothing protected can change now, so the keys stay live and the footer stays with them.
        assert.equal(calls, #wow.overrideCalls)
        AssertFooter({ "Buy Now", true }, { "Cancel", true })
        AssertBound()
        assert.same({}, wow.blocked)
        LeaveCombat()
        AssertBound()
        AssertFooter({ "Buy Now", true }, { "Cancel", true })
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
        AssertFooter({ "Buy Now", true }, { "Cancel", true })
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
      it("in Mkb style, opening the dialog binds nothing and shows no footer", function()
        wow.SetInputStyle("Mkb")
        wow.FireEvent("INPUT_DEVICE_INTERFACE_TRANSITION", 1, 0)
        Open("PriceConfirmed")
        AssertUnbound()
        assert.is_false(Shown(Footer()))
        wow.AdvanceTime(1)
        assert.is_false(Shown(Footer()))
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
      AssertFooter({ "Buy Now", false }, { "Cancel", true })
      dialog.BuyNowButton:Enable()
      wow.AdvanceTime(0.25)
      assert.equal(dialog.BuyNowButton, ClickA():GetAttribute("clickbutton"))
      AssertFooter({ "Buy Now", true }, { "Cancel", true })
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

    it("the poll leaves PAD1/PAD2 alone while the ring editor is shown (spec 011)", function()
      Open("PriceConfirmed")
      local editorShown = true
      ns.RingEditor = { IsShown = function() return editorShown end }
      _G.SetOverrideBindingClick(_G.UIParent, true, "PAD1", "Other", "LeftButton")
      local calls = #wow.overrideCalls
      wow.AdvanceTime(0.25)
      wow.AdvanceTime(0.25)
      assert.equal("CLICK Other:LeftButton", _G.GetBindingAction("PAD1", true))
      assert.equal(calls, #wow.overrideCalls)
      editorShown = false
      wow.AdvanceTime(0.25)
      assert.equal("CLICK " .. NAME_A .. ":LeftButton", _G.GetBindingAction("PAD1", true))
      assert.same({}, wow.blocked)
    end)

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

  describe("AC8: the footer uses no Blizzard prompt or footer code (spec 007)", function()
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

    it("ControllerUI.lua and AHBuyConfirm.lua name none of Blizzard's footer or prompt code", function()
      local banned = { "CreatePromptedBindingFooter", "InputPromptLegend", "PromptedBinding", "InputPrompt",
        "GamepadMode", "SmartNavigation_", "SmartNavigation:", "SmartNavigation." }
      for _, file in ipairs({ "ControllerUI.lua", "AHBuyConfirm.lua" }) do
        local source = Source(file)
        for _, word in ipairs(banned) do
          assert.equal(0, Count(source, word), file .. " mentions " .. word)
        end
      end
      assert.equal(0, Count(Source("ControllerUI.lua"), "EventRegistry"))
      assert.equal(1, Count(Source("AHBuyConfirm.lua"), "RegisterCallback"))
    end)

    it("the footer is plain: unprotected, mouse off, no click scripts, nav-ignored", function()
      Init()
      LoadAuctionHouse()
      Focus()
      Open("PriceConfirmed")
      local footer = Footer()
      assert.is_true(footer:IsVisible())
      assert.is_falsy(footer.protected)
      assert.is_false(footer:IsMouseEnabled())
      assert.equal("Frame", footer:GetObjectType())
      assert.equal("SmartNavigationIgnoredTemplate", footer.template)
      for _, script in ipairs({ "OnClick", "PreClick", "PostClick", "OnMouseDown", "OnMouseUp" }) do
        assert.is_nil(footer.scripts[script], script)
      end
      for _, prompt in ipairs(footer.prompts) do
        assert.is_falsy(prompt.icon.protected)
        assert.is_false(prompt.icon:IsMouseEnabled())
        assert.is_nil(prompt.icon.scripts.OnClick)
      end
    end)
  end)

  describe("AC9: the footer background without the footer atlases", function()
    before_each(function() Init() end)

    local function OpenWithFooter()
      LoadAuctionHouse()
      Focus()
      Open("PriceConfirmed")
      local footer = Footer()
      assert.is_true(footer:IsVisible())
      assert.is_false(footer.usesAtlas)
      assert.same({ 0, 0, 0, 0.6 }, footer.bg.colorTexture)
      assert.is_false(Shown(footer.border))
      AssertFooter({ "Buy Now", true }, { "Cancel", true })
    end

    it("a footer atlas missing from the client: plain dark background, still shown", function()
      wow.knownAtlases["gamepad-footer-slot-frameneutral"] = nil
      assert.has_no.errors(OpenWithFooter)
    end)

    it("C_Texture missing", function()
      _G.C_Texture = nil
      assert.has_no.errors(OpenWithFooter)
    end)

    it("GetAtlasInfo missing or raising", function()
      _G.C_Texture = { GetAtlasInfo = function() error("boom") end }
      assert.has_no.errors(OpenWithFooter)
    end)
  end)

  describe("AC8: purchases only through Blizzard's secure click", function()
    -- Narrowed in spec 020 T6 (user decision): AHQuantityPicker.lua alone may name the Auction House
    -- API, and only for its reads: the buy panel's three and (spec 027 T3) GetAvailablePostCount, the
    -- sell panels' maximum. Spec 029: AHSellPlace.lua may name it too, only for IsSellItemValid. The
    -- allowed reads are per file. Every other word stays banned in every file.
    it("no addon file names the Auction House API (but each allowed file's own reads) or the dialog's methods",
      function()
      local banned = { "ConfirmCommoditiesPurchase", "StartCommoditiesPurchase", "BuyNow(",
        "Cancel(", "SetItemID", "SetDialogOverlayShown", ":Click(", "SetDisplayMode" }
      local API = "C_AuctionHouse"
      local ALLOWED_READS = {
        ["AHQuantityPicker.lua"] = {
          GetCommoditySearchResultsQuantity = true, HasSearchResults = true, MakeItemKey = true,
          GetAvailablePostCount = true,
        },
        ["AHSellPlace.lua"] = { IsSellItemValid = true },
      }
      local seen = {}
      for _, file in ipairs(wow.TocFiles()) do
        local handle = assert(io.open("Sofabound/" .. file, "r"))
        local source = handle:read("*a")
        handle:close()
        for _, word in ipairs(banned) do
          assert.is_nil(source:find(word, 1, true), file .. " mentions " .. word)
        end
        local reads = ALLOWED_READS[file]
        if reads then
          seen[file] = true
          local start = source:find(API, 1, true)
          while start do
            local key = source:match("^" .. API .. "%.([%w_]+)", start)
            assert.is_true(reads[key] == true, file .. " uses " .. API .. "." .. tostring(key))
            start = source:find(API, start + #API, true)
          end
        else
          assert.is_nil(source:find(API, 1, true), file .. " mentions " .. API)
        end
      end
      for file in pairs(ALLOWED_READS) do
        assert.is_true(seen[file], file .. " is not in the TOC")
      end
    end)

    local function Fields(object)
      local copy = {}
      for k, v in pairs(object) do copy[k] = v end
      return copy
    end

    -- Stub bookkeeping: Sofabound's footer is a child of the dialog.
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

    it("setup adds or changes nothing on the dialog or its buttons except the SetState post-hook", function()
      Init()
      local snap, original, shows, hides
      LoadAuctionHouse(function(frame)
        local d = frame.BuyDialog
        shows, hides = 0, 0
        d:SetScript("OnShow", function() shows = shows + 1 end)
        d:SetScript("OnHide", function() hides = hides + 1 end)
        original = d.SetState
        snap = { dialog = Fields(d), buttons = {} }
        for _, key in ipairs({ "BuyNowButton", "CancelButton", "OkayButton" }) do
          snap.buttons[key] = { fields = Fields(d[key]), scripts = Fields(d[key].scripts) }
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
      end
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

  it("changes nothing: no binding, no pause, no footer, no clicks", function()
    wow.FireEvent("ADDON_LOADED", wow.ADDON_NAME)
    LoadAuctionHouse()
    ns.db.ahBuyConfirm.enabled = false
    ah.BuyDialog:Show()
    local calls = #wow.overrideCalls
    ns.AHBuyConfirm.IsDialogVisible()
    assert.equal(calls, #wow.overrideCalls)
    assert.same({}, ah.BuyDialog.clicks)
    assert.is_false(_G.SofaboundAHBuyConfirmFooter:IsShown())
  end)

  it("is false when the dialog's IsVisible raises", function()
    wow.FireEvent("ADDON_LOADED", wow.ADDON_NAME)
    LoadAuctionHouse()
    ah.BuyDialog.IsVisible = function() error("boom") end
    assert.is_false(ns.AHBuyConfirm.IsDialogVisible())
  end)
end)
