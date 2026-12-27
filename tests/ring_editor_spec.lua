-- The ring editor window (spec 011 T7): open/close, tabs, slots, focus, bindings, footer.
local wow = require("tests.wow_stubs")

local COMBAT = "Can't change rings in combat."
local OFF = "Controller Item Rings is turned off. Turn it on in /sofa settings."
local QUESTION_MARK_ICON = 134400
-- Spec 024: the gray band and the focus arrow's white and gold art (ChoiceBox.lua).
local BAND_ATLAS = "common-dropdown-customize-mouseover"
local ARROW_ATLAS, ARROW_GOLD_ATLAS = "gamepad-largecursor-white", "gamepad-largecursor"
-- Spec 033 T6: the ring cards, New Ring and the held slot (PaperDollFrame.xml, ActionButtonTemplate.xml).
local CARD_ART, CARD_HOVER, CARD_SELECTED = "UI-Character-Info-OutfitCard", "UI-Character-Info-OutfitCard-Hover",
  "UI-Character-Info-OutfitCard-Selected"
local CARD_ICON_FRAME, NEW_RING_ADD = "UI-Character-Info-OutfitIcon-Frame", "UI-Character-Info-Icon-Add"
local NEW_RING_ART = { normal = "common-button-tertiary-normal", hover = "common-button-tertiary-hover",
  pressed = "common-button-tertiary-pressed", disabled = "common-button-tertiary-disabled" }
local SLOT_DOWN = "UI-HUD-ActionBar-IconFrame-Down"

local function Copy(value)
  if type(value) ~= "table" then return value end
  local copy = {}
  for k, v in pairs(value) do copy[k] = Copy(v) end
  return copy
end

local function Item(id) return { kind = "item", id = id } end

-- The panels' buttons in focus order are Delete, Clear, Change Name. Tests that name a button by
-- `n` use 1 Clear, 2 Delete, 3 Rename; BUTTON_AT[n] is its place in the focus order.
local BUTTON_AT = { 2, 1, 3 }

local ns, Editor

-- Saved rings `ids` (in order), with slices from `contents[id]`; then login.
local function Init(ids, contents, opts)
  local list = {}
  for i, id in ipairs(ids or {}) do
    list[i] = { id = id, slices = Copy((contents or {})[id] or {}) }
  end
  local saved = { SofaboundCharDB = { rings = { list = list } } }
  if opts and opts.off then saved.SofaboundDB = { rings = { enabled = false } } end
  ns = wow.LoadAndInit({ savedVariables = saved })
  wow.items[111] = { name = "Conjured Bread", icon = 1001, count = 5 }
  wow.items[222] = { name = "Healing Potion", icon = 1002, count = 3 }
  wow.items[333] = { name = "Linen Bandage", icon = 1003, count = 3 }
  Editor = ns.RingEditor
  return ns
end

local function Saved(i) return SofaboundCharDB.rings.list[i] end

local function SavedIDs(i)
  local out = {}
  for n, slice in ipairs(Saved(i).slices) do out[n] = slice.id end
  return out
end

local function Run(text) SlashCmdList.SOFABOUND(text) end

local function ChatCount(text)
  local n = 0
  for _, line in ipairs(wow.chat) do
    if line:find(text, 1, true) then n = n + 1 end
  end
  return n
end

local function AssertRed(text)
  assert.equal(1, #wow.uiErrors)
  assert.same({ text = text, r = 1, g = 0.125, b = 0.125, a = 1, external = true }, wow.uiErrors[1])
  assert.equal(0, ChatCount(text))
end

-- Spec 033: A on a row already in the ring gives Rings.AddEntry's red duplicate refusal and nothing else.
local function AssertDuplicateRed(name)
  assert.equal(1, #wow.uiErrors)
  assert.is_truthy(wow.uiErrors[1].text:find(name .. " is already in ", 1, true), wow.uiErrors[1].text)
  assert.is_true(wow.uiErrors[1].external)
  wow.uiErrors = {}
end

local function Owner() return Editor.GetOwner() end
local function W() return Editor.GetWidgets() end
local function State() return Editor.GetState() end

local function Bound()
  local owner = Owner()
  return owner ~= nil and wow.overrideBindings[owner] ~= nil
end

local function Press(...)
  for _, key in ipairs({ ... }) do wow.PressKey(key) end
end

local function EnterCombat()
  wow.FireEvent("PLAYER_REGEN_DISABLED")
  wow.inCombat = true
end

local function LeaveCombat()
  wow.inCombat = false
  wow.FireEvent("PLAYER_REGEN_ENABLED")
end

local function Shown(region) return region:IsVisible() and true or false end

local function ShownTabs()
  local out = {}
  for _, tab in ipairs(W().tabs) do
    if Shown(tab) then out[#out + 1] = tab.label:GetText() end
  end
  if Shown(W().newRing) then out[#out + 1] = "New Ring" end
  return out
end

local function AssertClosed()
  assert.is_false(Editor.IsShown())
  assert.is_nil(wow.overrideBindings[Owner()])
end

-- The control the window's focus arrow points at, or nil when it isn't visible. It must be moving
-- exactly when it's visible (spec 024).
local function ArrowOn()
  local arrow = W().arrow
  local visible = arrow:IsVisible() and true or false
  assert.equal(visible, arrow.move:IsPlaying())
  if not visible then return nil end
  assert.equal(1, arrow:GetNumPoints())
  return (select(2, arrow:GetPoint(1)))
end

-- The same for the Add slice picker's arrow: the row widget it points at, or nil.
local function PickerArrowOn()
  local arrow = W().pickerArrow
  local visible = arrow:IsVisible() and true or false
  assert.equal(visible, arrow.move:IsPlaying())
  if not visible then return nil end
  assert.equal(1, arrow:GetNumPoints())
  return (select(2, arrow:GetPoint(1)))
end

-- The ring rows whose band shows, by index.
local function TabBands()
  local out = {}
  for i, tab in ipairs(W().tabs) do
    if tab.band:IsShown() then out[#out + 1] = i end
  end
  return out
end

local function FooterLabels()
  local footer = W().footer
  local out = {}
  for i, prompt in ipairs(footer.prompts) do
    if prompt.icon:IsShown() then
      out[#out + 1] = { i, prompt.text:GetText(), prompt.icon.lookEnabled }
    end
  end
  return out
end

describe("RingEditor (spec 011 T7)", function()
  after_each(function()
    _G.SaveBindings, _G.SetBinding, _G.SetBindingClick = nil, nil, nil
  end)

  it("loads after Rings.lua (and RingPicker.lua) and before Settings.lua", function()
    local pos = {}
    for i, f in ipairs(wow.TocFiles()) do pos[f] = i end
    -- Spec 033 T3: RingPlaceSession.lua follows RingBarActions.lua; RingEditorPlace.lua uses both.
    assert.equal(pos["Rings.lua"] + 1, pos["RingFlick.lua"])
    assert.equal(pos["RingFlick.lua"] + 1, pos["RingBarActions.lua"])
    assert.equal(pos["RingBarActions.lua"] + 1, pos["RingPlaceSession.lua"])
    assert.equal(pos["RingPlaceSession.lua"] + 1, pos["RingFlyoutButton.lua"])
    assert.equal(pos["RingFlyoutButton.lua"] + 1, pos["RingPicker.lua"])
    -- Spec 033 T2: the shared art and tooltip helpers come just before RingEditor.lua.
    assert.equal(pos["RingPicker.lua"] + 1, pos["RingEditorArt.lua"])
    assert.equal(pos["RingEditorArt.lua"] + 1, pos["RingEditorTooltip.lua"])
    assert.equal(pos["RingEditorTooltip.lua"] + 1, pos["WindowParts.lua"])
    assert.equal(pos["WindowParts.lua"] + 1, pos["WindowFocus.lua"])
    assert.equal(pos["WindowFocus.lua"] + 1, pos["WindowKeys.lua"])
    assert.equal(pos["WindowKeys.lua"] + 1, pos["RingEditor.lua"])
    -- Spec 017 T1: the Add slice picker's file follows RingEditor.lua.
    assert.equal(pos["RingEditor.lua"] + 1, pos["RingEditorAddPicker.lua"])
    -- Spec 033 T2: then the Place panel, and the placing code that shows it.
    -- Spec 033 T6: the ring list follows the pickers.
    assert.equal(pos["RingEditorAddPicker.lua"] + 1, pos["RingEditorList.lua"])
    -- Spec 033 T7: the docked popup follows the list.
    assert.equal(pos["RingEditorList.lua"] + 1, pos["RingEditorPopup.lua"])
    assert.equal(pos["RingEditorPopup.lua"] + 1, pos["RingEditorPlacePanel.lua"])
    assert.equal(pos["RingEditorPlacePanel.lua"] + 1, pos["RingEditorPlace.lua"])
    -- Spec 018 T1: the mouse drag and drop file follows the pickers.
    assert.equal(pos["RingEditorPlace.lua"] + 1, pos["RingEditorDrag.lua"])
    -- Spec 023 T4: the Style row's file follows the drag file.
    assert.equal(pos["RingEditorDrag.lua"] + 1, pos["RingEditorStyle.lua"])
    -- The chat commands need Rings.lua when they load.
    assert.equal(pos["RingEditorStyle.lua"] + 1, pos["RingCommandHandler.lua"])
    -- Spec 037: the minimap button comes between the editor's files and the Settings window's.
    -- Spec 039: the flight list's files follow the editor's.
    assert.equal(pos["RingCommandHandler.lua"] + 1, pos["FlightListData.lua"])
    assert.equal(pos["FlightListData.lua"] + 1, pos["FlightListState.lua"])
    assert.equal(pos["FlightListState.lua"] + 1, pos["FlightListPanel.lua"])
    assert.equal(pos["FlightListPanel.lua"] + 1, pos["FlightList.lua"])
    -- Spec 040: then the thank-you for buffs.
    assert.equal(pos["FlightList.lua"] + 1, pos["BuffThanks.lua"])
    -- Spec 041: then What's New.
    assert.equal(pos["BuffThanks.lua"] + 1, pos["WhatsNewNotes.lua"])
    assert.equal(pos["WhatsNewNotes.lua"] + 1, pos["WhatsNew.lua"])
    assert.equal(pos["WhatsNew.lua"] + 1, pos["WhatsNewLogin.lua"])
    assert.equal(pos["WhatsNewLogin.lua"] + 1, pos["MinimapButton.lua"])
    -- Spec 038: the Settings window's data and focus model come before its frames, and Settings.lua is last.
    assert.equal(pos["MinimapButton.lua"] + 1, pos["SettingsData.lua"])
    assert.equal(pos["SettingsData.lua"] + 1, pos["SettingsState.lua"])
    assert.equal(pos["SettingsState.lua"] + 1, pos["SettingsWindow.lua"])
    assert.equal(pos["SettingsWindow.lua"] + 1, pos["SettingsSelect.lua"])
    assert.equal(pos["SettingsSelect.lua"] + 1, pos["SettingsDefaults.lua"])
    assert.equal(pos["SettingsDefaults.lua"] + 1, pos["Settings.lua"])
    for _, file in ipairs({ "RingEditorAddPicker.lua", "RingEditorPlace.lua", "RingEditorDrag.lua",
        "RingEditorStyle.lua", "RingEditorArt.lua", "RingEditorTooltip.lua", "RingEditorPlacePanel.lua",
        "RingEditorList.lua", "RingEditorPopup.lua" }) do
      local first
      for line in io.lines("Sofabound/" .. file) do
        if line:find("^local ") then
          first = line
          break
        end
      end
      assert.is_true(first == "local _, ns = ..." or first == "local addonName, ns = ...", file)
    end
  end)

  it("creates no frames until it's first opened", function()
    Init({ "1" })
    assert.is_nil(_G.SofaboundRing_Editor)
    assert.is_false(Editor.IsShown())
    assert.same({}, wow.overrideCalls)
  end)

  describe("opening (AC1)", function()
    it("/sofa rings and /sofa ring open the editor and bind the ten keys on its owner", function()
      Init({ "1" })
      Run("rings")
      assert.is_true(Editor.IsShown())
      assert.equal(_G.SofaboundRing_Editor, Editor.GetFrame())
      assert.equal("DIALOG", Editor.GetFrame():GetFrameStrata())
      assert.is_false(Editor.GetFrame().protected == true)
      local keys = wow.overrideBindings[Owner()]
      for _, b in ipairs(Editor.BINDINGS) do
        assert.equal("SofaboundRing_Editor_" .. b.suffix, keys[b.key].button, b.key)
        assert.is_true(keys[b.key].priority)
      end
      Editor.Close()
      AssertClosed()
      Run("ring")
      assert.is_true(Editor.IsShown())
    end)

    it("in combat prints the combat text, shows nothing and sets no override", function()
      Init({ "1" })
      wow.inCombat = true
      Run("rings")
      Run("ring")
      assert.equal(2, ChatCount(COMBAT))
      assert.same({}, wow.uiErrors) -- spec 032 AC7: slash refusals stay in chat
      assert.is_false(Editor.IsShown())
      assert.same({}, wow.overrideCalls)
      assert.same({}, wow.blocked)
    end)

    it("with rings off prints why and opens nothing", function()
      Init({ "1" }, nil, { off = true })
      assert.is_false(Editor.Open())
      assert.equal(1, ChatCount(OFF))
      Run("rings")
      assert.equal(2, ChatCount(OFF))
      assert.same({}, wow.uiErrors) -- spec 032 AC7
      assert.truthy(OFF:find("/sofa settings", 1, true))
      assert.is_false(Editor.IsShown())
    end)

    it("when rings are unavailable prints the unavailable text", function()
      Init({ "1" })
      -- Not initialised: LoadAddon without ADDON_LOADED leaves Rings unavailable.
      ns = wow.LoadAddon()
      ns.RingEditor.Open()
      assert.equal(1, ChatCount(ns.Rings.UNAVAILABLE_TEXT))
      SlashCmdList.SOFABOUND("rings")
      assert.equal(2, ChatCount(ns.Rings.UNAVAILABLE_TEXT))
      assert.same({}, wow.uiErrors) -- spec 032 AC7
      assert.is_false(ns.RingEditor.IsShown())
    end)

    it("Refusal() gives Open's reason (combat, off, unavailable) and nil when it can open (spec 032)", function()
      Init({ "1" })
      assert.is_nil(Editor.Refusal())
      wow.inCombat = true
      assert.equal(COMBAT, Editor.Refusal())
      wow.inCombat = false
      Init({ "1" }, nil, { off = true })
      assert.equal(OFF, Editor.Refusal())
      ns = wow.LoadAddon()
      assert.equal(ns.Rings.UNAVAILABLE_TEXT, ns.RingEditor.Refusal())
      -- Only asking: nothing shown, printed or opened.
      assert.same({}, wow.chat)
      assert.same({}, wow.uiErrors)
      assert.is_false(ns.RingEditor.IsShown())
    end)

    it("Open(id) selects that ring (case-insensitive); unknown or nil selects the first", function()
      Init({ "1", "Food", "Gear" })
      Editor.Open("food")
      assert.equal(2, State().selected)
      assert.equal(2, State().tab)
      Editor.Close()
      Editor.Open("Nope")
      assert.equal(1, State().selected)
      Editor.Close()
      Editor.Open()
      assert.equal(1, State().selected)
    end)

    it("closes an open ring first", function()
      Init({ "1" }, { ["1"] = { Item(111) } })
      local ring = ns.Rings.Get("1")
      wow.RunClickCommand("SofaboundRing1")
      assert.is_true(ring:IsOpen())
      Editor.Open()
      assert.is_false(ring:IsOpen())
      assert.is_true(Editor.IsShown())
    end)

    it("AC17: an empty ring's tap out of combat opens the editor on that ring", function()
      Init({ "1", "Food" }, { ["1"] = { Item(111) } })
      wow.RunClickCommand("SofaboundRingFood")
      assert.is_true(Editor.IsShown())
      assert.equal(2, State().selected)
      assert.equal(0, ChatCount("is empty"))
    end)

    -- The Combat addon restriction can be on outside lockdown; Open alone would print to chat then.
    for name, Begin in pairs({
      ["in combat"] = function() EnterCombat() end,
      ["with only the Combat restriction on"] = function()
        wow.InstallRestrictedActions()
        wow.SetAddOnRestriction(0, true)
      end,
    }) do
      it("AC17: " .. name .. " an empty ring's tap shows the message in red and opens nothing", function()
        Init({ "1", "Food" }, { ["1"] = { Item(111) } })
        Begin()
        local chat = #wow.chat
        wow.RunClickCommand("SofaboundRingFood")
        assert.is_false(Editor.IsShown())
        assert.equal(1, #wow.uiErrors)
        assert.equal("Ring Food is empty. Add slices with /sofa rings.", wow.uiErrors[1].text)
        assert.equal(chat, #wow.chat)
        assert.same({}, wow.blocked)
      end)
    end

    it("adds its window to UISpecialFrames once", function()
      Init({ "1" })
      Editor.Open()
      Editor.Close()
      Editor.Open()
      local n = 0
      for _, name in ipairs(UISpecialFrames) do
        if name == "SofaboundRing_Editor" then n = n + 1 end
      end
      assert.equal(1, n)
    end)
  end)

  describe("closing (AC2)", function()
    before_each(function()
      Init({ "1" }, { ["1"] = { Item(111) } })
      Editor.Open()
      assert.is_true(Bound())
    end)

    it("B on the tab column closes and clears the bindings", function()
      Press("PAD2")
      AssertClosed()
    end)

    it("B from the slots goes back to the tabs, a second B closes", function()
      Press("PADDRIGHT", "PAD2")
      assert.is_true(Editor.IsShown())
      assert.equal("tabs", State().area)
      Press("PAD2")
      AssertClosed()
    end)

    it("Escape (Blizzard hides every shown UISpecialFrames frame) closes", function()
      for _, name in ipairs(UISpecialFrames) do
        local frame = _G[name]
        if frame and frame:IsShown() then frame:Hide() end
      end
      AssertClosed()
    end)

    it("entering combat closes at PLAYER_REGEN_DISABLED, before lockdown, with nothing blocked", function()
      EnterCombat()
      AssertClosed()
      assert.same({}, wow.blocked)
    end)

    it("PLAYER_REGEN_DISABLED after lockdown started hides now and clears the keys after combat", function()
      wow.inCombat = true
      wow.FireEvent("PLAYER_REGEN_DISABLED")
      assert.is_false(Editor.IsShown())
      assert.same({}, wow.blocked) -- no protected call made in lockdown
      assert.is_true(Bound())
      local before = #wow.chat
      Press("PAD2", "PAD1", "PADDDOWN") -- the live keys do nothing while hidden
      assert.equal(before, #wow.chat)
      assert.is_false(Editor.IsShown())
      LeaveCombat()
      AssertClosed()
    end)

    it("a loading screen closes", function()
      wow.FireEvent("LOADING_SCREEN_ENABLED")
      AssertClosed()
    end)

    it("turning the rings setting off closes", function()
      SofaboundDB.rings.enabled = false
      ns.Rings.SettingsChanged()
      AssertClosed()
      Editor.Open()
      assert.equal(1, ChatCount(OFF))
      assert.is_false(Editor.IsShown())
    end)

    it("the window's close button (the template's CloseButton, spec 013) closes", function()
      Editor.GetFrame().CloseButton:Click()
      AssertClosed()
      assert.same({}, wow.uiPanelCalls)
    end)

    it("a close drops a move: nothing is saved and the next open starts in browse", function()
      Press("PADDRIGHT", "PAD1")
      assert.equal("move", State().mode)
      EnterCombat()
      LeaveCombat()
      assert.same({ 111 }, SavedIDs(1))
      Editor.Open()
      assert.equal("browse", State().mode)
      assert.is_nil(State().held)
    end)
  end)

  describe("no rings (AC3, AC5)", function()
    it("shows only New Ring and the hint", function()
      Init({})
      Editor.Open()
      assert.same({ "New Ring" }, ShownTabs())
      assert.is_true(Shown(W().hint))
      assert.equal("You have no rings. Choose New Ring to make one.", W().hint:GetText())
      for _, slot in ipairs(W().slots) do assert.is_false(Shown(slot)) end
      for _, button in ipairs(W().buttons) do assert.is_false(Shown(button)) end
    end)

    it("A on New Ring creates ring 1 and selects and focuses its card", function()
      Init({})
      wow.InstallGamepadUI()
      wow.SetInputStyle("Gamepad")
      Editor.Open()
      assert.equal(W().newRing, ArrowOn()) -- New Ring, with no rings (spec 024)
      assert.same({}, TabBands())
      Press("PAD1")
      assert.equal("1", Saved(1).id)
      assert.same({ "Ring 1", "New Ring" }, ShownTabs())
      assert.equal(1, State().selected)
      assert.equal(1, State().tab)
      assert.equal("tabs", State().area)
      assert.is_true(W().tabs[1].selected:IsShown())
      assert.equal(W().tabs[1], ArrowOn())
      assert.same({ 1 }, TabBands())
      assert.is_false(Shown(W().hint))
      assert.is_true(Shown(W().slots[1]))
    end)

    it("with 8 rings there is no New Ring; Down stops on ring 8 and A only selects", function()
      Init({ "1", "2", "3", "4", "5", "6", "7", "8" })
      Editor.Open()
      assert.same({ "Ring 1", "Ring 2", "Ring 3", "Ring 4", "Ring 5", "Ring 6", "Ring 7",
        "Ring 8" }, ShownTabs())
      for _ = 1, 7 do Press("PADDDOWN") end
      assert.equal(8, State().tab)
      Press("PAD1")
      assert.equal(8, State().selected)
      assert.equal(0, ChatCount("You already have 8 rings."))
      assert.equal(8, #SofaboundCharDB.rings.list)
    end)

    it("a New ring refusal shows red and prints nothing (spec 032 AC4)", function()
      Init({})
      Editor.Open()
      ns.Rings.Create = function() return false, ns.Rings.MAX_RINGS_TEXT end
      Press("PAD1")
      AssertRed("You already have 8 rings.")
      assert.same({ "New Ring" }, ShownTabs())
    end)

    it("clicking the hidden New Ring creates nothing and prints nothing", function()
      Init({ "1", "2", "3", "4", "5", "6", "7", "8" })
      Editor.Open()
      assert.is_false(Shown(W().newRing))
      W().newRing:Click()
      assert.equal(8, #SofaboundCharDB.rings.list)
      assert.equal(0, ChatCount("You already have 8 rings."))
      assert.equal(8, #ShownTabs())
    end)

    it("shows New Ring last with 1 and with 7 rings", function()
      Init({ "1" })
      Editor.Open()
      assert.same({ "Ring 1", "New Ring" }, ShownTabs())
      Init({ "1", "2", "3", "4", "5", "6", "7" })
      Editor.Open()
      local tabs = ShownTabs()
      assert.equal(8, #tabs)
      assert.equal("New Ring", tabs[8])
    end)

    it("creating the 8th ring from the editor hides New Ring and focuses the new ring", function()
      Init({ "1", "2", "3", "4", "5", "6", "7" })
      wow.InstallGamepadUI()
      wow.SetInputStyle("Gamepad")
      Editor.Open()
      for _ = 1, 7 do Press("PADDDOWN") end
      assert.equal(8, State().tab)
      Press("PAD1")
      assert.equal(8, #SofaboundCharDB.rings.list)
      assert.equal(8, #ShownTabs())
      assert.not_equal("New Ring", ShownTabs()[8])
      assert.equal(8, State().selected)
      assert.equal(8, State().tab)
      assert.equal(W().tabs[8], ArrowOn())
      assert.same({ 8 }, TabBands())
      assert.is_false(Shown(W().newRing))
    end)

    it("/sofa ring new as the 8th ring hides New Ring and keeps focus on a shown tab", function()
      Init({ "1", "2", "3", "4", "5", "6", "7" })
      Editor.Open()
      Run("ring new")
      assert.equal(8, #SofaboundCharDB.rings.list)
      assert.equal(8, #ShownTabs())
      assert.is_true(State().tab <= 8)
      assert.is_true(Shown(W().tabs[State().tab]))
    end)

    it("an editor delete at 8 rings brings New Ring back below the cards", function()
      Init({ "1", "2", "3", "4", "5", "6", "7", "8" })
      wow.InstallGamepadUI()
      wow.InstallMacros()
      Editor.Open()
      Press("PAD1") -- select ring 1
      Press("PADDRIGHT", "PADDDOWN", "PADDDOWN", "PADDDOWN", "PADDLEFT", "PADDLEFT") -- delete button
      Press("PAD1", "PAD1")
      assert.equal(7, #SofaboundCharDB.rings.list)
      local tabs = ShownTabs()
      assert.equal(8, #tabs)
      assert.equal("New Ring", tabs[8])
    end)

    it("a slash delete at 8 rings with the editor open brings New Ring back", function()
      Init({ "1", "2", "3", "4", "5", "6", "7", "8" })
      Editor.Open()
      Run("ring 3 delete")
      local tabs = ShownTabs()
      assert.equal(8, #tabs)
      assert.equal("New Ring", tabs[8])
      assert.is_true(State().tab <= 8)
    end)
  end)

  describe("tabs (AC6)", function()
    before_each(function()
      Init({ "1", "Food", "Gear" }, { Food = { Item(222) } })
      Editor.Open()
    end)

    it("show Ring <ID> and the slot-1 icon (question mark when empty), then New Ring", function()
      assert.same({ "Ring 1", "Ring Food", "Ring Gear", "New Ring" }, ShownTabs())
      local tabs = W().tabs
      assert.equal(QUESTION_MARK_ICON, tabs[1].icon:GetTexture())
      assert.equal(1002, tabs[2].icon:GetTexture())
      assert.equal("New Ring", W().newRing.label:GetText())
    end)

    it("D-pad moves the focus, A selects, with no wrap", function()
      wow.InstallGamepadUI()
      wow.SetInputStyle("Gamepad")
      Press("PADDUP")
      assert.equal(1, State().tab)
      Press("PADDDOWN", "PADDDOWN")
      assert.equal(3, State().tab)
      assert.equal(1, State().selected)
      assert.equal(W().tabs[3], ArrowOn())
      assert.same({ 3 }, TabBands())
      Press("PAD1")
      assert.equal(3, State().selected)
      assert.is_true(W().tabs[3].selected:IsShown())
      Press("PADDDOWN")
      assert.equal(4, State().tab) -- New Ring is the last
      Press("PADDDOWN")
      assert.same({ "buttons", 1 }, { State().area, State().button }) -- then Delete (ring 3 is selected)
    end)

    it("LB/RB select the previous/next ring with no wrap", function()
      Press("PADLSHOULDER")
      assert.equal(1, State().selected)
      Press("PADRSHOULDER")
      assert.equal(2, State().selected)
      Press("PADRSHOULDER", "PADRSHOULDER")
      assert.equal(3, State().selected)
      Press("PADLSHOULDER")
      assert.equal(2, State().selected)
      -- The right panel follows the selection.
      assert.equal("Healing Potion", W().slots[1].name:GetText())
    end)

    it("a mouse click on a tab selects it", function()
      W().tabs[3]:Click()
      assert.equal(3, State().selected)
      W().newRing:Click() -- New Ring: the lowest free number
      assert.equal("2", Saved(4).id)
      assert.equal(4, State().selected)
    end)
  end)

  describe("slots (AC7)", function()
    it("8 slots in spec 010 order, no numbers; filled show icon and name, empty show \"Empty\"", function()
      Init({ "1" }, { ["1"] = { Item(111), Item(222) } })
      Editor.Open()
      local slots = W().slots
      assert.equal(8, #slots)
      for n, slot in ipairs(slots) do
        assert.is_true(Shown(slot))
        assert.is_nil(slot.number, n)
        assert.is_nil(slot.plus, n)
      end
      -- 4x2 grid: slot 1 top left, 2..4 to its right, 5..8 the row below.
      local _, _, _, x1, y1 = slots[1]:GetPoint(1)
      local _, _, _, x2, y2 = slots[2]:GetPoint(1)
      local _, _, _, x5, y5 = slots[5]:GetPoint(1)
      assert.is_true(x2 > x1)
      assert.equal(y1, y2)
      assert.equal(x1, x5)
      assert.is_true(y5 < y1)
      assert.equal(1001, slots[1].icon:GetTexture())
      assert.equal("Conjured Bread", slots[1].name:GetText())
      assert.is_false(slots[1].empty:IsShown())
      assert.is_true(slots[1].artBorder:IsShown())
      assert.equal("Healing Potion", slots[2].name:GetText())
      for n = 3, 8 do
        assert.is_true(slots[n].empty:IsShown())
        assert.equal("Empty", slots[n].empty:GetText())
        assert.is_false(slots[n].icon:IsShown())
        assert.is_false(slots[n].artBorder:IsShown()) -- no icon frame on an empty slot
        assert.equal("", slots[n].name:GetText())
      end
    end)
  end)

  describe("move and remove (AC10, AC11)", function()
    before_each(function()
      Init({ "1" }, { ["1"] = { Item(111), Item(222), Item(333) } })
      Editor.Open()
      Press("PADDRIGHT") -- into the slots, slot 1
    end)

    it("A on slot 1, right twice, A swaps slots 1 and 3 and focus follows the slice", function()
      Press("PAD1")
      assert.is_true(W().slots[1].down:IsShown())
      Press("PADDRIGHT", "PADDRIGHT", "PAD1")
      assert.same({ 333, 222, 111 }, SavedIDs(1))
      local button = ns.Rings.Get("1").button
      assert.equal("item:333", button:GetAttribute("slice-1-value"))
      assert.equal("item:111", button:GetAttribute("slice-3-value"))
      assert.equal("browse", State().mode)
      assert.equal(3, State().slot)
      assert.is_false(W().slots[1].down:IsShown())
      assert.is_false(W().slots[1].icon:IsDesaturated())
    end)

    it("dropping slot 2 on an empty slot moves it to the end", function()
      Press("PADDRIGHT", "PAD1", "PADDDOWN", "PAD1")
      assert.same({ 111, 333, 222 }, SavedIDs(1))
      assert.equal(3, State().slot)
    end)

    it("dropping the last slice on an empty slot changes nothing", function()
      Press("PADDRIGHT", "PADDRIGHT", "PAD1", "PADDRIGHT", "PAD1")
      assert.same({ 111, 222, 333 }, SavedIDs(1))
      assert.equal(3, State().slot)
    end)

    it("B while moving cancels with the saved slices unchanged", function()
      Press("PAD1", "PADDRIGHT", "PADDRIGHT", "PAD2")
      assert.same({ 111, 222, 333 }, SavedIDs(1))
      assert.equal("browse", State().mode)
      assert.equal(1, State().slot)
      assert.is_true(Editor.IsShown())
    end)

    it("X on slot 2 of three removes it; the rest shift down", function()
      Press("PADDRIGHT", "PAD3")
      assert.same({ 111, 333 }, SavedIDs(1))
      assert.equal("Linen Bandage", W().slots[2].name:GetText())
      assert.is_true(W().slots[3].empty:IsShown())
    end)

    it("a swap refusal shows red and prints nothing (spec 032 AC4)", function()
      ns.Rings.SwapSlots = function() return false, "No swap." end
      Press("PAD1", "PADDRIGHT", "PADDRIGHT", "PAD1")
      AssertRed("No swap.")
      assert.same({ 111, 222, 333 }, SavedIDs(1))
    end)

    it("a move-to-end refusal shows red and prints nothing (spec 032 AC4)", function()
      ns.Rings.MoveSlot = function() return false, "No move." end
      Press("PADDRIGHT", "PAD1", "PADDDOWN", "PAD1")
      AssertRed("No move.")
      assert.same({ 111, 222, 333 }, SavedIDs(1))
    end)

    it("a remove refusal shows red and prints nothing (spec 032 AC4)", function()
      ns.Rings.RemoveSlot = function() return false, "No remove." end
      Press("PADDRIGHT", "PAD3")
      AssertRed("No remove.")
      assert.same({ 111, 222, 333 }, SavedIDs(1))
    end)

    it("successful swap, move and remove show nothing red (spec 032)", function()
      Press("PAD1", "PADDRIGHT", "PAD1")
      Press("PAD1", "PADDDOWN", "PAD1")
      Press("PAD3")
      assert.same({}, wow.uiErrors)
    end)

    it("a mouse click on slot 3 acts like A (picks it up), a click on slot 1 drops there", function()
      W().slots[3]:Click()
      assert.equal("move", State().mode)
      assert.equal(3, State().held)
      W().slots[1]:Click()
      assert.same({ 333, 222, 111 }, SavedIDs(1))
    end)

    it("a mouse click on a tab during a move cancels the move first", function()
      Press("PAD1")
      W().tabs[1]:Click()
      assert.equal("browse", State().mode)
      assert.same({ 111, 222, 333 }, SavedIDs(1))
    end)

    it("the panel buttons take focus from the bottom row, through the Style row (spec 023)", function()
      Press("PADDDOWN", "PADDDOWN")
      assert.equal("style", State().area)
      Press("PADDDOWN")
      assert.equal("buttons", State().area)
      assert.equal(3, State().button) -- Change Name
      wow.InstallGamepadUI()
      wow.SetInputStyle("Gamepad") -- spec 024: the focus look shows in controller mode only
      Editor.Refresh()
      assert.equal(W().buttons[3], ArrowOn())
      assert.is_true(W().buttons[3].highlightLocked)
      assert.equal("Delete", W().buttons[1].label:GetText())
      assert.equal("Clear", W().buttons[2].label:GetText())
      assert.equal("Change Name", W().buttons[3].label:GetText())
      assert.is_nil(W().buttons[4]) -- Y places; there is no Place button
    end)
  end)

  describe("changes from outside (Rings.OnChange)", function()
    it("a slash clear while open refreshes the slots and clamps focus", function()
      Init({ "1" }, { ["1"] = { Item(111), Item(222), Item(333) } })
      Editor.Open()
      Press("PADDRIGHT", "PADDRIGHT", "PAD1")
      assert.equal("move", State().mode)
      Run("ring 1 clear")
      assert.equal(1, ChatCount("Ring 1 is now empty."))
      assert.equal("browse", State().mode)
      for _, slot in ipairs(W().slots) do assert.is_true(slot.empty:IsShown()) end
      assert.equal(QUESTION_MARK_ICON, W().tabs[1].icon:GetTexture())
    end)

    it("a slash delete of the selected ring re-reads the rings and clamps the selection", function()
      Init({ "1", "Food" })
      Editor.Open("Food")
      Run("ring Food delete")
      assert.same({ "Ring 1", "New Ring" }, ShownTabs())
      assert.equal(1, State().selected)
    end)

    it("a delete that brings in a hidden 9th ring shows it (re-read, not the listener argument)", function()
      Init({ "1", "2", "3", "4", "5", "6", "7", "8", "R9" })
      Editor.Open()
      Run("ring 3 delete")
      local tabs = ShownTabs()
      assert.equal(8, #tabs)
      assert.equal("Ring R9", tabs[8])
    end)

    it("a delete above the focused selected tab moves the focus with it (not onto Add ring)", function()
      Init({ "1", "Food", "Gear" })
      Editor.Open("Gear")
      assert.equal(3, State().tab)
      Run("ring 1 delete")
      assert.equal(2, State().selected)
      assert.equal(2, State().tab)
      Editor.Refresh() -- the look follows on the next redraw (spec 024), in the current mode
      assert.is_nil(ArrowOn())
      wow.InstallGamepadUI()
      wow.SetInputStyle("Gamepad")
      Editor.Refresh()
      assert.equal(W().tabs[2], ArrowOn())
      Press("PAD1") -- selects Gear again; creates nothing
      assert.equal(2, #SofaboundCharDB.rings.list)
    end)

    it("a slash rename keeps the selection on the renamed ring", function()
      Init({ "1", "Food" })
      Editor.Open("Food")
      Run("ring Food rename Snack")
      assert.same({ "Ring 1", "Ring Snack", "New Ring" }, ShownTabs())
      assert.equal(2, State().selected)
    end)

    it("an earlier ring deleted keeps the selection on the same ring", function()
      Init({ "1", "Food", "Gear" })
      Editor.Open("Gear")
      Run("ring 1 delete")
      assert.equal(2, State().selected)
      assert.is_true(W().tabs[2].selected:IsShown())
      assert.equal("Ring Gear", W().tabs[2].label:GetText())
    end)

    it("picker mode drops to browse when the ring fills up underneath", function()
      Init({ "1" }, { ["1"] = { Item(111) } })
      Editor.Open()
      Press("PADDRIGHT", "PADDRIGHT", "PAD1")
      assert.equal("picker", State().mode)
      ns.charDB.rings.list[1].slices = { Item(111), Item(222), Item(333), Item(1), Item(2), Item(3), Item(4) }
      wow.items[1] = { spell = true, name = "A", icon = 1 }
      Run("ring 1 add 222") -- refused (duplicate): nothing changes, picker stays
      assert.equal("picker", State().mode)
      wow.items[5] = { spell = true, name = "E", icon = 5 }
      Run("ring 1 add 5")
      assert.equal("browse", State().mode)
    end)

    it("confirm mode drops to browse when its ring is renamed or deleted", function()
      Init({ "1", "Food" }, { ["1"] = { Item(111) } })
      Editor.Open()
      Press("PADDRIGHT", "PADDDOWN", "PADDDOWN", "PADDDOWN", "PADDLEFT", "PAD1") -- Clear ring button -> confirm
      assert.equal("confirm", State().mode)
      Run("ring 1 rename One")
      assert.equal("browse", State().mode)
      assert.equal("tabs", State().area) -- an outside change: the focus goes to the ring's card
      Press("PADDRIGHT", "PADDDOWN", "PADDDOWN", "PADDDOWN", "PADDLEFT", "PADDLEFT", "PAD1") -- Delete ring -> confirm
      assert.equal("confirm", State().mode)
      Run("ring One delete")
      assert.equal("browse", State().mode)
    end)

    it("a listener refresh that raises doesn't cut the slash command's message", function()
      Init({ "1" })
      Editor.Open()
      local widgets = W()
      widgets.tabs[1].label.SetText = function() error("boom") end
      Run("ring new")
      assert.equal(1, ChatCount("Created Ring 2."))
    end)

    it("shows a spell's rank in the slot name, not an item's (spec 014 AC3)", function()
      Init({ "1" }, { ["1"] = { { kind = "spell", id = 7 }, Item(111) } })
      wow.spells[7] = { name = "Smite", icon = 2001, known = true, subtext = "Rank 3" }
      Editor.Open()
      assert.equal("Smite (Rank 3)", W().slots[1].name:GetText())
      assert.equal("Conjured Bread", W().slots[2].name:GetText())
    end)

    it("shows mount, pet and toy names and icons in the slots (spec 015 AC9)", function()
      Init({ "1" }, { ["1"] = {
        { kind = "mount", id = 7 }, { kind = "pet", id = 40 }, { kind = "toy", id = 54452 },
        { kind = "toy", id = 9 },
      } })
      wow.mounts[7] = { name = "Swift Palomino", spellID = 23227, icon = 3001, isCollected = true }
      wow.petSpecies[40] = { name = "Bombay Cat", icon = 3002 }
      wow.toys[54452] = { name = "Toy Train Set", icon = 3003, owned = true }
      Editor.Open()
      local slots = W().slots
      assert.equal("Swift Palomino", slots[1].name:GetText())
      assert.equal(3001, slots[1].icon:GetTexture())
      assert.equal("Bombay Cat", slots[2].name:GetText())
      assert.equal(3002, slots[2].icon:GetTexture())
      assert.equal("Toy Train Set", slots[3].name:GetText())
      assert.equal(3003, slots[3].icon:GetTexture())
      assert.equal("toy:9", slots[4].name:GetText()) -- unknown: placeholder, no error
      assert.same({}, wow.collectionWrites)
    end)

    for _, event in ipairs({ "SPELL_DATA_LOAD_RESULT", "SPELL_TEXT_UPDATE" }) do
      it("redraws the slot name with the rank after " .. event .. " (spec 014 AC4)", function()
        Init({ "1" }, { ["1"] = { { kind = "spell", id = 7 } } })
        wow.spells[7] = { name = "Smite", icon = 2001, known = true }
        Editor.Open()
        assert.equal("Smite", W().slots[1].name:GetText())
        assert.same({ 7 }, wow.spellLoadRequests)
        wow.spells[7].subtext = "Rank 3"
        wow.FireEvent(event, 7)
        wow.AdvanceTime(0)
        assert.equal("Smite (Rank 3)", W().slots[1].name:GetText())
        assert.same({ 7 }, wow.spellLoadRequests)
      end)

      it("redraws picker rows with the rank after " .. event .. " (spec 014 AC4)", function()
        Init({ "1" }, {})
        wow.InstallGamepadUI()
        wow.spellbook.lines = { { items = { { spellID = 8, name = "Renew", icon = 2002 } } } }
        Editor.Open()
        Press("PADDRIGHT", "PAD1", "PADRSHOULDER", "PADRSHOULDER") -- empty slot 1: picker, Spells tab
        assert.equal("picker", State().mode)
        assert.equal("Renew", W().picker.rows[1].name:GetText())
        assert.same({ 8 }, wow.spellLoadRequests)
        wow.spellbook.lines[1].items[1].subName = "Rank 2"
        wow.FireEvent(event, 8)
        wow.AdvanceTime(0)
        assert.equal("Renew (Rank 2)", W().picker.rows[1].name:GetText())
      end)
    end

    it("refreshes names and icons on GET_ITEM_INFO_RECEIVED", function()
      Init({ "1" }, { ["1"] = { Item(444) } })
      wow.items[444] = { name = "Mystery", icon = 1004, cached = false }
      Editor.Open()
      assert.equal("item:444", W().slots[1].name:GetText())
      wow.items[444].cached = true
      wow.FireEvent("GET_ITEM_INFO_RECEIVED", 444, true)
      wow.AdvanceTime(0) -- the redraw is queued for the next frame
      assert.equal("Mystery", W().slots[1].name:GetText())
    end)
  end)

  describe("footer (AC16)", function()
    it("gamepad style shows the prompts, disabled where Prompts says so", function()
      Init({ "1", "Food" }, { ["1"] = { Item(111) } })
      wow.InstallGamepadUI()
      wow.SetInputStyle("Gamepad")
      Editor.Open()
      local footer = W().footer
      assert.is_true(footer:IsShown())
      -- Tabs, ring 1 selected: A Select, Y Place on Action Bar, LB/RB Ring, B Close.
      assert.same({
        { 1, "Select", true }, { 3, "Place on Action Bar", true }, { 4, "Ring", true },
        { 5, "Close", true },
      }, FooterLabels())
      Press("PADDRIGHT", "PADDRIGHT") -- slot 2 (empty): no X prompt
      assert.same({
        { 1, "Add", true }, { 3, "Place on Action Bar", true }, { 4, "Ring", true }, { 5, "Back", true },
      }, FooterLabels())
    end)

    it("uses Blizzard's words from _G (spec 045 AC9)", function()
      Init({ "1" })
      wow.InstallGamepadUI()
      wow.SetInputStyle("Gamepad")
      _G.ACTION_LABEL_SELECT, _G.FRAME_ACTION_CLOSE = "Wahl", "Zu"
      Editor.Open()
      local labels = FooterLabels()
      _G.ACTION_LABEL_SELECT, _G.FRAME_ACTION_CLOSE = nil, nil
      assert.same({ { 1, "Wahl", true }, { 3, "Place on Action Bar", true }, { 5, "Zu", true } }, labels)
    end)

    -- Blizzard's order is A, X, Y, LB/RB, B (spec 033 F1): read it from where the icons are drawn.
    local function DrawnKeys()
      local drawn = {}
      for _, prompt in ipairs(W().footer.prompts) do
        if prompt.icon:IsShown() then
          drawn[#drawn + 1] = { x = select(4, prompt.icon:GetPoint(1)), key = prompt.icon.bindingKey }
        end
      end
      table.sort(drawn, function(a, b) return a.x < b.x end)
      local keys = {}
      for i, d in ipairs(drawn) do keys[i] = d.key end
      return keys
    end

    it("draws A, X, Y, LB, B left to right on a filled slot and A, Y, LB, B on an empty one", function()
      Init({ "1", "Food" }, { ["1"] = { Item(111) } })
      wow.InstallGamepadUI()
      wow.SetInputStyle("Gamepad")
      Editor.Open()
      Press("PADDRIGHT") -- slot 1 holds an item
      assert.same({ "PAD1", "PAD3", "PAD4", "PADLSHOULDER", "PAD2" }, DrawnKeys())
      Press("PADDRIGHT") -- slot 2 is empty
      assert.same({ "PAD1", "PAD4", "PADLSHOULDER", "PAD2" }, DrawnKeys())
    end)

    it("mouse-and-keyboard style hides the footer; a style change shows it on the next event", function()
      Init({ "1" })
      wow.InstallGamepadUI()
      Editor.Open()
      assert.is_false(W().footer:IsShown())
      wow.SetInputStyle("Gamepad")
      wow.FireEvent("GAME_PAD_ACTIVE_CHANGED", true)
      assert.is_true(W().footer:IsShown())
      Editor.Close()
      assert.is_false(W().footer:IsShown())
    end)
  end)

  describe("keeping the keys (poll)", function()
    before_each(function()
      Init({ "1" }, { ["1"] = { Item(111) } })
      Editor.Open()
    end)

    it("takes a key back after a poll tick when another owner sets it", function()
      local other = _G.CreateFrame("Frame")
      _G.SetOverrideBindingClick(other, true, "PADDDOWN", "Other", "LeftButton")
      assert.equal("CLICK Other:LeftButton", _G.GetBindingAction("PADDDOWN", true))
      wow.AdvanceTime(0.1) -- throttled: not yet
      assert.equal("CLICK Other:LeftButton", _G.GetBindingAction("PADDDOWN", true))
      wow.AdvanceTime(0.15)
      assert.equal("CLICK SofaboundRing_Editor_Down:LeftButton", _G.GetBindingAction("PADDDOWN", true))
      Press("PADDDOWN")
      assert.equal(2, State().tab)
      assert.same({}, wow.blocked)
    end)

    it("with every key still owned, the poll makes no override calls", function()
      local calls = #wow.overrideCalls
      wow.AdvanceTime(1)
      assert.equal(calls, #wow.overrideCalls)
    end)

    it("stops when the editor closes", function()
      Editor.Close()
      local calls = #wow.overrideCalls
      local other = _G.CreateFrame("Frame")
      _G.SetOverrideBindingClick(other, true, "PAD1", "Other", "LeftButton")
      wow.AdvanceTime(1)
      assert.equal(calls + 1, #wow.overrideCalls)
      assert.equal("CLICK Other:LeftButton", _G.GetBindingAction("PAD1", true))
    end)
  end)

  describe("B acts on the release", function()
    it("B acts on the release of a press the editor got, and closes", function()
      Init({ "1" })
      Editor.Open()
      local b = _G.SofaboundRing_Editor_B
      assert.same({ "AnyDown", "AnyUp" }, b.registeredClicks)
      Press("PAD2")
      assert.is_false(Editor.IsShown())
      assert.same({ "AnyDown" }, _G.SofaboundRing_Editor_A.registeredClicks)
    end)

    it("a bare B release (its press went elsewhere) does nothing (T10 review)", function()
      Init({ "1" })
      Editor.Open()
      wow.ReleaseKey("PAD2")
      assert.is_true(Editor.IsShown())
      Press("PAD2")
      assert.is_false(Editor.IsShown())
    end)

    it("a B press while open, then the editor reopened: the release does nothing", function()
      Init({ "1" })
      Editor.Open()
      _G.SofaboundRing_Editor_B:Click("LeftButton", true) -- the press only
      Editor.Close()
      Editor.Open()
      wow.ReleaseKey("PAD2")
      assert.is_true(Editor.IsShown())
    end)
  end)

  describe("AC21: only Sofabound's override bindings", function()
    it("a whole session sets bindings only on the editor's owner and calls no Blizzard binding API", function()
      Init({ "1", "Food" }, { ["1"] = { Item(111), Item(222) } })
      wow.InstallGamepadUI()
      wow.SetInputStyle("Gamepad")
      local forbidden = 0
      _G.SaveBindings = function() forbidden = forbidden + 1 end
      _G.SetBinding = function() forbidden = forbidden + 1 end
      _G.SetBindingClick = function() forbidden = forbidden + 1 end
      local mark = #wow.overrideCalls
      Editor.Open()
      -- Down x3 reach Change Name through the Style row, Left reaches Clear (spec 023); A opens its confirmation.
      for _, key in ipairs({ "PADDDOWN", "PADDUP", "PADRSHOULDER", "PADLSHOULDER", "PADDRIGHT", "PAD1",
        "PADDRIGHT", "PAD1", "PAD3", "PAD4", "PADDDOWN", "PADDDOWN", "PADDDOWN", "PADDLEFT", "PAD1" }) do
        Press(key)
      end
      assert.equal("confirm", State().mode)
      assert.equal("buttons", State().area)
      assert.equal(2, State().button)
      for _, key in ipairs({ "PAD2", "PADDLEFT", "PADDLEFT", "PADDLEFT", "PADDLEFT", "PAD2" }) do
        Press(key)
      end
      AssertClosed()
      assert.equal(0, forbidden)
      assert.same({}, wow.bindingCalls)
      assert.same({}, wow.blocked)
      local owner = Owner()
      for i = mark + 1, #wow.overrideCalls do
        local call = wow.overrideCalls[i]
        if call.secure then
          -- Ring.CloseAll's secure close only ever clears the ring header's own keys.
          assert.is_true(call.kind == "clear" or call.kind == "clearkey")
        else
          assert.equal(owner, call.owner)
        end
      end
    end)

    it("the bound buttons are plain, unprotected, transparent and mouse-disabled", function()
      Init({ "1" })
      Editor.Open()
      for _, b in ipairs(Editor.BINDINGS) do
        local button = _G["SofaboundRing_Editor_" .. b.suffix]
        assert.equal("Button", button:GetObjectType())
        assert.is_nil(button.template)
        assert.is_false(button.protected == true)
        assert.equal(0, button:GetAlpha())
        assert.is_false(button:IsMouseEnabled())
      end
    end)
  end)

  describe("Add slice picker (T8, AC8, AC9)", function()
    local function PickerSetup(slices)
      Init({ "1" }, { ["1"] = slices or {} })
      wow.InstallGamepadUI()
      wow.items[111].spell = true
      wow.items[222].spell = "Heal"
      wow.bags[0] = { size = 4, 111, 222, 333 }
      wow.spells[7] = { name = "Smite", icon = 2001, known = true }
      wow.spells[8] = { name = "Renew", icon = 2002, known = true }
      wow.spellbook.lines = { { items = {
        { spellID = 7, name = "Smite", icon = 2001 }, { spellID = 8, name = "Renew", icon = 2002 },
      } } }
      Editor.Open()
      Press("PADDRIGHT") -- slots, slot 1
    end

    local function RowTexts()
      local out = {}
      for _, row in ipairs(W().picker.rows) do
        if Shown(row) then out[#out + 1] = row.name:GetText() end
      end
      return out
    end

    it("A on an empty slot opens the picker: Items first, rows with names, the grid still shown (spec 033)", function()
      PickerSetup({ Item(111) })
      Press("PADDDOWN") -- no-op row? stay on slot 1 area
      Press("PADDRIGHT", "PAD1") -- slot 2 is empty
      assert.equal("picker", State().mode)
      assert.equal("items", State().pickerTab)
      assert.is_true(W().picker:IsShown())
      assert.equal("add", ns.RingEditorPopup.Kind())
      assert.same({ "Conjured Bread", "Healing Potion" }, RowTexts())
      assert.is_true(Shown(W().slots[1]))
      assert.is_true(Shown(W().buttons[1]))
      assert.is_true(W().picker.items.selectedTexture:IsShown())
      assert.equal(2, State().row) -- the first row not already in the ring
    end)

    it("an item already in the ring is dimmed and A on it shows the red duplicate refusal and keeps the row", function()
      PickerSetup({ Item(111) })
      Press("PADDRIGHT", "PAD1")
      local first = W().picker.rows[1]
      assert.is_true(first.inRing:IsShown())
      assert.is_false(W().picker.rows[2].inRing:IsShown())
      assert.equal(2, State().row) -- opens on the first row that can be added
      Press("PADDUP")
      Press("PAD1")
      assert.equal("picker", State().mode)
      assert.equal(1, State().row)
      assert.equal("items", State().pickerTab)
      assert.same({ 111 }, SavedIDs(1))
      AssertDuplicateRed("Conjured Bread")
      Press("PAD1") -- again: the same refusal, still nothing added
      AssertDuplicateRed("Conjured Bread")
      assert.same({ 111 }, SavedIDs(1))
    end)

    it("the footer's A Add stays enabled on that dimmed row", function()
      PickerSetup({ Item(111) })
      wow.SetInputStyle("Gamepad")
      Press("PADDRIGHT", "PAD1")
      wow.FireEvent("GAME_PAD_ACTIVE_CHANGED", true)
      assert.is_true(W().picker.rows[1].inRing:IsShown())
      assert.same({ 1, "Add", true }, FooterLabels()[1])
    end)

    it("the footer shows one LB / RB prompt with both icons", function()
      Init({ "1", "Food" })
      wow.InstallGamepadUI()
      wow.SetInputStyle("Gamepad")
      Editor.Open()
      local prompt = W().footer.prompts[4]
      assert.is_table(prompt.icon2)
      assert.is_true(prompt.icon:IsShown())
      assert.is_true(prompt.icon2:IsShown())
      assert.is_true(prompt.divider:IsShown())
      assert.equal("Ring", prompt.text:GetText())
      assert.is_nil(W().footer.prompts[6])
      local shown = 0
      for _, p in ipairs(W().footer.prompts) do if p.icon:IsShown() then shown = shown + 1 end end
      assert.equal(4, shown) -- A, B and Y on a card (no X), and the one LB / RB
    end)

    it("UP/DOWN move the focus highlight and scroll to keep it visible", function()
      PickerSetup({})
      local list = {}
      for i = 1, 20 do
        wow.items[500 + i] = { name = string.format("Item %02d", i), icon = 1, spell = true }
        list[i] = 500 + i
      end
      wow.bags[0] = { size = 20, unpack(list) }
      wow.SetInputStyle("Gamepad")
      Press("PAD1")
      assert.equal(8, #RowTexts()) -- the 348 px list shows 7 rows and a part of the 8th
      assert.equal(W().picker.rows[1], PickerArrowOn())
      assert.is_true(W().picker.rows[1].band:IsShown())
      for _ = 1, 15 do Press("PADDDOWN") end
      assert.equal(16, State().row)
      assert.equal("Item 09", W().picker.rows[1].name:GetText()) -- scrolled 388 px
      assert.equal("Item 16", W().picker.rows[8].name:GetText())
      assert.equal(W().picker.rows[8], PickerArrowOn())
      assert.is_true(W().picker.rows[8].band:IsShown())
      assert.is_false(W().picker.rows[1].band:IsShown())
    end)

    it("A on a scrolled-down row already in the ring keeps the row, the tab and the scroll position", function()
      PickerSetup({ { kind = "item", id = 516 } })
      local list = {}
      for i = 1, 20 do
        wow.items[500 + i] = { name = string.format("Item %02d", i), icon = 1, spell = true }
        list[i] = 500 + i
      end
      wow.bags[0] = { size = 20, unpack(list) }
      Press("PADDRIGHT", "PAD1")
      for _ = 1, 15 do Press("PADDDOWN") end
      assert.equal(16, State().row)
      assert.equal("Item 09", W().picker.rows[1].name:GetText()) -- scrolled
      Press("PAD1")
      AssertDuplicateRed("Item 16")
      assert.same({ "picker", "items", 16 }, { State().mode, State().pickerTab, State().row })
      assert.equal("Item 09", W().picker.rows[1].name:GetText())
      assert.equal(1, #Saved(1).slices)
    end)

    it("A on a row adds it, closes the picker and focuses the new slot (AC9)", function()
      PickerSetup({ Item(111) })
      Press("PADDRIGHT", "PAD1", "PADDDOWN", "PAD1") -- row 2: Healing Potion
      assert.same({ 111, 222 }, SavedIDs(1))
      assert.equal("browse", State().mode)
      assert.equal("slots", State().area)
      assert.equal(2, State().slot)
      assert.is_false(W().picker:IsShown())
      assert.is_true(Shown(W().slots[2]))
      assert.equal("item:222", ns.Rings.Get("1").button:GetAttribute("slice-2-value"))
    end)

    it("RB twice shows the Spells tab and adding a spell saves it", function()
      PickerSetup({})
      Press("PAD1", "PADRSHOULDER", "PADRSHOULDER")
      assert.equal("spells", State().pickerTab)
      assert.same({ "Renew", "Smite" }, RowTexts())
      assert.is_true(W().picker.spells.selectedTexture:IsShown())
      assert.is_false(W().picker.items.selectedTexture:IsShown())
      Press("PADDDOWN", "PAD1")
      assert.equal("spell", Saved(1).slices[1].kind)
      assert.equal(7, Saved(1).slices[1].id)
      assert.equal(1, State().slot)
    end)

    it("LB/RB don't wrap and a tab change restarts at row 1", function()
      PickerSetup({})
      Press("PAD1", "PADDDOWN", "PADLSHOULDER")
      assert.equal("items", State().pickerTab)
      assert.equal(2, State().row)
      Press("PADRSHOULDER")
      assert.equal("gear", State().pickerTab)
      assert.equal(1, State().row)
    end)

    it("B closes the picker without adding and keeps the slot focus", function()
      PickerSetup({})
      Press("PAD1", "PAD2")
      assert.equal("browse", State().mode)
      assert.equal(1, State().slot)
      assert.same({}, SavedIDs(1))
      assert.is_true(Editor.IsShown())
      assert.is_false(W().picker:IsShown())
    end)

    it("a refusal (the item vanished from the game data) stays in the picker, red (spec 032 AC2)", function()
      PickerSetup({})
      Press("PAD1")
      wow.items[111] = nil -- C_Item.GetItemInfoInstant now knows nothing of it
      Press("PAD1")
      assert.equal("picker", State().mode)
      AssertRed("No item with ID 111 exists.")
      assert.same({}, SavedIDs(1))
    end)

    it("an AddEntry refusal shows red and keeps the picker on the same tab and row (spec 032 AC2)", function()
      PickerSetup({})
      Press("PAD1", "PADDDOWN")
      local tab, row = State().pickerTab, State().row
      assert.equal(2, row)
      ns.Rings.AddEntry = function() return false, "Nope." end
      Press("PAD1")
      AssertRed("Nope.")
      assert.equal("picker", State().mode)
      assert.is_true(W().picker:IsShown())
      assert.equal(tab, State().pickerTab)
      assert.equal(row, State().row)
      assert.same({}, SavedIDs(1))
    end)

    it("a successful add shows nothing red (spec 032 AC2)", function()
      PickerSetup({})
      Press("PAD1", "PAD1")
      assert.same({ 111 }, SavedIDs(1))
      assert.same({}, wow.uiErrors)
    end)

    it("a full ring doesn't open the picker", function()
      local full = {}
      for i = 1, 8 do full[i] = Item(100 + i) end
      PickerSetup(full)
      Press("PAD1") -- a filled slot: A picks it up; there is no empty slot to add into
      assert.equal("move", State().mode)
      assert.is_false(W().picker:IsShown())
      Press("PAD2")
      Run("ring remove 8")
      Press("PADDDOWN", "PADDRIGHT", "PADDRIGHT", "PADDRIGHT")
      Press("PAD1") -- slot 8 is empty now
      assert.equal("picker", State().mode)
    end)

    it("the footer shows the picker prompts, Add disabled on a dimmed row", function()
      PickerSetup({ Item(111) })
      wow.SetInputStyle("Gamepad")
      Press("PADDRIGHT", "PAD1")
      wow.FireEvent("GAME_PAD_ACTIVE_CHANGED", true)
      assert.same({
        { 1, "Add", true }, { 4, "Category", true }, { 5, "Back", true },
      }, FooterLabels())
      Press("PADDDOWN")
      assert.same({ 1, "Add", true }, FooterLabels()[1])
    end)

    it("a bag change refreshes the list (next frame) and the focus stays on the same item", function()
      PickerSetup({})
      Press("PAD1", "PADDDOWN") -- Healing Potion
      wow.items[100] = { name = "Aaa First", icon = 5, spell = true }
      wow.bags[0] = { size = 4, 100, 111, 222 }
      wow.FireEvent("BAG_UPDATE_DELAYED")
      assert.same({ "Conjured Bread", "Healing Potion" }, RowTexts()) -- not yet
      wow.AdvanceTime(0)
      assert.same({ "Aaa First", "Conjured Bread", "Healing Potion" }, RowTexts())
      assert.equal(3, State().row)
      assert.equal(3, W().picker.rows[3].rowIndex)
    end)

    it("fills a placeholder row on GET_ITEM_INFO_RECEIVED and ITEM_DATA_LOAD_RESULT", function()
      PickerSetup({})
      wow.items[444] = { name = "Mystery", icon = 9, spell = true, cached = false }
      wow.bags[0] = { size = 4, 111, 222, 444 }
      Press("PAD1")
      assert.same({ "Conjured Bread", "Healing Potion", "item:444" }, RowTexts())
      wow.items[444].cached = true
      wow.FireEvent("ITEM_DATA_LOAD_RESULT", 444, true)
      wow.AdvanceTime(0)
      assert.same({ "Conjured Bread", "Healing Potion", "Mystery" }, RowTexts())
    end)

    it("SPELLS_CHANGED refreshes the Spells tab", function()
      PickerSetup({})
      Press("PAD1", "PADRSHOULDER", "PADRSHOULDER")
      wow.spellbook.lines[1].items[#wow.spellbook.lines[1].items + 1] = { spellID = 9, name = "Aaa Bolt" }
      wow.FireEvent("SPELLS_CHANGED")
      wow.AdvanceTime(0)
      assert.same({ "Aaa Bolt", "Renew", "Smite" }, RowTexts())
    end)

    describe("Gear tab (spec 031 T2)", function()
      local GEAR_EMPTY = "No usable gear to show."
      local function Gear(id, name, extra)
        local item = { name = name, icon = 700 + id, spell = true, equipLoc = "INVTYPE_TRINKET", count = 1 }
        for k, v in pairs(extra or {}) do item[k] = v end
        wow.items[id] = item
      end
      -- Items, Spells and the rest come from PickerSetup, which resets the stubs, so the gear is set by
      -- `setup`, called after it.
      local function ToGear(slices, setup)
        PickerSetup(slices)
        if setup then setup() end
        Press("PAD1", "PADRSHOULDER")
        assert.equal("gear", State().pickerTab)
      end
      local function RowCounts()
        local out = {}
        for _, row in ipairs(W().picker.rows) do
          if Shown(row) then out[#out + 1] = row.count:GetText() end
        end
        return out
      end
      local function FocusedID()
        local row = W().picker.rows[State().row]
        return row and row.name:GetText()
      end

      it("shows icon, name and count: empty for one, the number for three", function()
        ToGear({}, function()
          Gear(20, "Charm")
          Gear(21, "Stack Ring", { count = 3, equipLoc = "INVTYPE_FINGER" })
          wow.inventory[13] = 20
          wow.bags[0] = { size = 4, 21, 21, 21 }
        end)
        assert.same({ "Charm", "Stack Ring" }, RowTexts())
        assert.equal(720, W().picker.rows[1].icon:GetTexture())
        assert.same({ "", "3" }, RowCounts())
      end)

      it("with no gear: the empty line, no rows, and A is unavailable", function()
        ToGear({})
        assert.same({}, RowTexts())
        assert.is_true(W().picker.empty:IsShown())
        assert.equal(GEAR_EMPTY, W().picker.empty:GetText())
        assert.equal(Editor.EMPTY_TEXTS.gear, GEAR_EMPTY)
        Press("PAD1")
        assert.equal("picker", State().mode)
        assert.same({}, SavedIDs(1))
      end)

      it("shows the gear note, the empty tab included", function()
        ToGear({})
        assert.is_true(W().picker.note:IsShown())
        assert.equal(ns.RingPicker.GEAR_NOTE, W().picker.note:GetText())
        Gear(20, "Charm")
        wow.inventory[13] = 20
        wow.FireEvent("PLAYER_EQUIPMENT_CHANGED", 13)
        wow.AdvanceTime(0)
        assert.is_true(W().picker.note:IsShown())
        assert.equal(ns.RingPicker.GEAR_NOTE, W().picker.note:GetText())
      end)

      it("the footer on Gear shows A Add, B Back, LB and RB", function()
        ToGear({}, function()
          Gear(20, "Charm")
          wow.inventory[13] = 20
        end)
        wow.SetInputStyle("Gamepad")
        wow.FireEvent("GAME_PAD_ACTIVE_CHANGED", true)
        assert.same({
          { 1, "Add", true }, { 4, "Category", true }, { 5, "Back", true },
        }, FooterLabels())
      end)

      it("a mouse click on the tab opens Gear", function()
        PickerSetup({})
        Press("PAD1")
        W().picker.gear:Click()
        assert.equal("gear", State().pickerTab)
      end)

      it("A on a worn trinket saves an item slice, focuses the new slot and shows it", function()
        ToGear({}, function()
          Gear(20, "Charm")
          wow.inventory[13] = 20
        end)
        Press("PAD1")
        assert.equal("browse", State().mode)
        assert.same({ { kind = "item", id = 20 } }, Saved(1).slices)
        assert.equal(1, State().slot)
        assert.equal("Charm", W().slots[1].name:GetText())
        assert.equal(720, W().slots[1].icon:GetTexture())
      end)

      it("reopening Gear shows that row dim, and A on it refuses", function()
        ToGear({}, function()
          Gear(20, "Charm")
          wow.inventory[13] = 20
        end)
        Press("PAD1")
        Press("PADDRIGHT", "PAD1") -- opens on Gear again: the last category used
        assert.equal("gear", State().pickerTab)
        assert.is_true(W().picker.rows[1].inRing:IsShown())
        Press("PAD1")
        assert.equal("picker", State().mode)
        assert.equal(1, #Saved(1).slices)
        assert.equal(1, #wow.uiErrors)
      end)

      it("an item added earlier from Items (same ID) is dim on Gear", function()
        PickerSetup({ Item(20) })
        Gear(20, "Charm")
        wow.inventory[13] = 20
        Press("PADDRIGHT", "PAD1", "PADRSHOULDER")
        assert.same({ "Charm" }, RowTexts())
        assert.is_true(W().picker.rows[1].inRing:IsShown())
      end)

      it("a ring filling up behind the open picker adds no gear slice", function()
        local slices = {}
        for i = 1, 7 do slices[i] = Item(300 + i) end
        PickerSetup(slices)
        Gear(20, "Charm")
        wow.inventory[13] = 20
        Press("PADDRIGHT", "PADDRIGHT", "PADDRIGHT", "PADDDOWN") -- slot 8 (four columns)
        assert.equal(8, State().slot)
        Press("PAD1", "PADRSHOULDER") -- slot 8 is empty: the picker, then Gear
        assert.equal("picker", State().mode)
        assert.equal("gear", State().pickerTab)
        Saved(1).slices[8] = Item(308) -- the ring fills up while the picker is open
        Press("PAD1")
        assert.equal(8, #Saved(1).slices)
        for _, slice in ipairs(Saved(1).slices) do assert.is_not.equal(20, slice.id) end
      end)

      it("PLAYER_EQUIPMENT_CHANGED and BAG_UPDATE_DELAYED rebuild the rows and keep focus on the item", function()
        ToGear({}, function()
          Gear(20, "Charm")
          Gear(21, "Brooch")
          wow.inventory[13] = 20
          wow.inventory[14] = 21
        end)
        assert.same({ "Brooch", "Charm" }, RowTexts())
        Press("PADDDOWN")
        assert.equal("Charm", FocusedID())
        Gear(22, "Anklet")
        wow.inventory[15] = 22
        wow.FireEvent("PLAYER_EQUIPMENT_CHANGED", 15)
        wow.AdvanceTime(0)
        assert.same({ "Anklet", "Brooch", "Charm" }, RowTexts())
        assert.equal("Charm", FocusedID())
        assert.equal(3, State().row)
        Gear(23, "Bauble")
        wow.inventory[16] = 23
        wow.FireEvent("BAG_UPDATE_DELAYED")
        wow.AdvanceTime(0)
        assert.same({ "Anklet", "Bauble", "Brooch", "Charm" }, RowTexts())
        assert.equal("Charm", FocusedID())
      end)

      it("a focused item that is gone puts the focus on row 1", function()
        ToGear({}, function()
          Gear(20, "Charm")
          Gear(21, "Brooch")
          wow.inventory[13] = 20
          wow.inventory[14] = 21
        end)
        Press("PADDDOWN")
        assert.equal("Charm", FocusedID())
        wow.inventory[13] = nil
        wow.FireEvent("PLAYER_EQUIPMENT_CHANGED", 13)
        wow.AdvanceTime(0)
        assert.same({ "Brooch" }, RowTexts())
        assert.equal(1, State().row)
        assert.equal("Brooch", FocusedID())
      end)
    end)

    it("many item events in one frame queue one redraw", function()
      PickerSetup({})
      Press("PAD1")
      local scans = 0
      local real = _G.C_Container.GetContainerNumSlots
      _G.C_Container.GetContainerNumSlots = function(...) scans = scans + 1; return real(...) end
      for _ = 1, 20 do wow.FireEvent("GET_ITEM_INFO_RECEIVED", 111, true) end
      assert.equal(0, scans)
      wow.AdvanceTime(0)
      assert.equal(5, scans) -- bags 0..4, once
    end)

    it("events while the editor is hidden queue nothing", function()
      PickerSetup({})
      Editor.Close()
      wow.FireEvent("BAG_UPDATE_DELAYED")
      assert.equal(0, #wow.timers)
    end)

    it("the picker closes when the ring changes underneath (slash add)", function()
      PickerSetup({})
      Press("PAD1")
      Run("ring add item:111")
      assert.equal("browse", State().mode)
      assert.is_false(W().picker:IsShown())
    end)

    it("closing the editor drops the picker", function()
      PickerSetup({})
      Press("PAD1")
      Editor.Close()
      assert.equal("browse", State().mode)
      Editor.Open()
      assert.is_false(W().picker:IsShown())
    end)

    it("a mouse click on a row adds it; a click on a dimmed row gives the red refusal and adds nothing", function()
      PickerSetup({ Item(111) })
      Press("PADDRIGHT", "PAD1")
      W().picker.rows[1]:Click()
      assert.equal("picker", State().mode)
      assert.equal(1, State().row)
      AssertDuplicateRed("Conjured Bread")
      W().picker.rows[2]:Click()
      assert.same({ 111, 222 }, SavedIDs(1))
      assert.equal("browse", State().mode)
    end)

    it("a mouse click on the Spells label switches tabs", function()
      PickerSetup({})
      Press("PAD1")
      W().picker.spells:Click()
      assert.equal("spells", State().pickerTab)
    end)

    it("an empty list shows the empty text", function()
      PickerSetup({})
      wow.bags[0] = { size = 1 }
      Press("PAD1")
      assert.is_true(W().picker.empty:IsShown())
      assert.equal(Editor.NO_ITEMS_TEXT, W().picker.empty:GetText())
      Press("PAD1")
      assert.equal("picker", State().mode)
    end)

    it("no override call outside the editor's own owner during a picker session (AC21)", function()
      PickerSetup({})
      local mark = #wow.overrideCalls
      Press("PAD1", "PADRSHOULDER", "PADRSHOULDER", "PADDDOWN", "PAD1")
      assert.same({}, wow.bindingCalls)
      for i = mark + 1, #wow.overrideCalls do
        assert.equal(Owner(), wow.overrideCalls[i].owner)
      end
    end)
  end)

  describe("Clear, Delete and Rename (T9, AC11, AC12, AC13)", function()
    local ID_RULES = "Ring IDs are 1-8 letters or digits, with no spaces or symbols."
    local BASE = 120

    local function CharMacro(name, body)
      local list = wow.macros.character
      list[#list + 1] = { name = name, icon = 134400, body = body or "", perCharacter = true }
      table.sort(list, function(a, b) return a.name < b.name end)
    end

    local function MacroNamed(name)
      for _, m in ipairs(wow.macros.character) do
        if m.name == name then return m end
      end
    end

    local function Setup(ids, contents)
      Init(ids, contents)
      wow.InstallGamepadUI()
      wow.InstallMacros()
      Editor.Open()
    end

    -- Focus button `n` (1 clear, 2 delete, 3 rename) of the selected ring.
    local function ToButton(n)
      Press("PADDRIGHT", "PADDDOWN", "PADDDOWN", "PADDDOWN") -- lands on Change Name
      for _ = BUTTON_AT[n], 2 do Press("PADDLEFT") end
    end

    local function Confirm() return W().confirm end
    local function Rename() return W().rename end

    describe("Clear ring", function()
      it("shows the confirm and B leaves the ring unchanged", function()
        Setup({ "1" }, { ["1"] = { Item(111), Item(222) } })
        ToButton(1)
        Press("PAD1")
        assert.equal("confirm", State().mode)
        assert.is_true(Confirm():IsShown())
        assert.equal("Remove every slice from Ring 1?", Confirm().text:GetText())
        assert.is_true(Shown(W().slots[1])) -- the grid stays behind the dim
        Press("PAD2")
        assert.equal("browse", State().mode)
        assert.is_false(Confirm():IsShown())
        assert.same({ 111, 222 }, SavedIDs(1))
        assert.equal("item:111", ns.Rings.Get("1").button:GetAttribute("slice-1-value"))
      end)

      it("a ClearRing refusal shows red and prints nothing (spec 032 AC4)", function()
        Setup({ "1" }, { ["1"] = { Item(111), Item(222) } })
        ns.Rings.ClearRing = function() return false, "No clear." end
        ToButton(1)
        Press("PAD1", "PAD1")
        AssertRed("No clear.")
        assert.same({ 111, 222 }, SavedIDs(1))
      end)

      it("A empties it: saved data and attributes", function()
        Setup({ "1" }, { ["1"] = { Item(111), Item(222) } })
        ToButton(1)
        Press("PAD1", "PAD1")
        assert.same({}, SavedIDs(1))
        assert.is_nil(ns.Rings.Get("1").button:GetAttribute("slice-1-value"))
        assert.equal("browse", State().mode)
        assert.is_false(Confirm():IsShown())
        assert.is_true(Shown(W().slots[1]))
      end)

      it("the mouse buttons confirm and cancel", function()
        Setup({ "1" }, { ["1"] = { Item(111) } })
        ToButton(1)
        Press("PAD1")
        Confirm().cancel:Click()
        assert.same({ 111 }, SavedIDs(1))
        Press("PAD1")
        Confirm().ok:Click()
        assert.same({}, SavedIDs(1))
      end)

      it("on an empty ring it does nothing and the button is disabled", function()
        Setup({ "1" }, {})
        ToButton(1)
        local changes = 0
        ns.Rings.OnChange(function() changes = changes + 1 end)
        Press("PAD1")
        assert.equal("browse", State().mode)
        assert.is_false(Confirm():IsShown())
        assert.equal(0, changes)
        assert.is_false(W().buttons[2]:IsEnabled())
        wow.SetInputStyle("Gamepad")
        wow.FireEvent("GAME_PAD_ACTIVE_CHANGED", true)
        assert.same({ 1, "Select", false }, FooterLabels()[1])
      end)

      it("a change to the ring from outside closes the confirm with nothing cleared", function()
        Setup({ "1" }, { ["1"] = { Item(111), Item(222) } })
        ToButton(1)
        Press("PAD1")
        Run("ring 1 remove 2")
        assert.equal("browse", State().mode)
        assert.is_false(Confirm():IsShown())
        assert.same({ 111 }, SavedIDs(1))
      end)

      it("entering combat closes the confirm and saves nothing", function()
        Setup({ "1" }, { ["1"] = { Item(111) } })
        ToButton(1)
        Press("PAD1")
        EnterCombat()
        assert.is_false(Editor.IsShown())
        assert.same({ 111 }, SavedIDs(1))
        LeaveCombat()
        Editor.Open()
        assert.equal("browse", State().mode)
        assert.is_false(Confirm():IsShown())
      end)
    end)

    describe("Delete ring", function()
      it("names the ring and its macro; B cancels with no change", function()
        Setup({ "1" }, { ["1"] = { Item(111) } })
        CharMacro("SB Ring 1", "/click SofaboundRing1")
        ToButton(2)
        Press("PAD1")
        assert.equal("confirm", State().mode)
        local text = Confirm().text:GetText()
        assert.is_truthy(text:find("Ring 1", 1, true))
        assert.is_truthy(text:find("SB Ring 1", 1, true))
        assert.is_truthy(text:find("action bar", 1, true))
        Press("PAD2")
        assert.is_not_nil(ns.Rings.Get("1"))
        assert.same({}, wow.macroCalls)
        assert.is_not_nil(MacroNamed("SB Ring 1"))
      end)

      it("A deletes the ring and one macro (on the character index), selecting the next ring", function()
        Setup({ "1", "Food", "Tea" })
        CharMacro("SB Ring Food", "/click SofaboundRingFood")
        Press("PADDDOWN", "PAD1") -- select Food
        ToButton(2)
        Press("PAD1", "PAD1")
        assert.is_nil(ns.Rings.Get("Food"))
        assert.same({ { kind = "delete", index = BASE + 1 } }, wow.macroCalls)
        assert.same({ "1", "Tea" }, { Saved(1).id, Saved(2).id })
        assert.equal(2, State().selected)
        assert.equal("Ring Tea", W().tabs[2].label:GetText())
        assert.equal("tabs", State().area)
        assert.equal("browse", State().mode)
        assert.is_false(Confirm():IsShown())
      end)

      it("a Delete refusal shows red and prints nothing (spec 032 AC4)", function()
        Setup({ "1", "Food" })
        ns.Rings.Delete = function() return false, "No delete." end
        ToButton(2)
        Press("PAD1", "PAD1")
        AssertRed("No delete.")
        assert.is_not_nil(SofaboundCharDB.rings.list[1])
        assert.equal(2, #SofaboundCharDB.rings.list)
      end)

      it("a successful Delete prints Deleted … to chat and shows nothing red (spec 032 AC4)", function()
        Setup({ "1", "Food" })
        ToButton(2)
        Press("PAD1", "PAD1")
        assert.is_nil(ns.Rings.Get("1"))
        assert.equal(1, ChatCount("Deleted Ring 1"))
        assert.same({}, wow.uiErrors)
      end)

      it("deleting the last tab selects the previous ring", function()
        Setup({ "1", "Food" })
        Press("PADDDOWN", "PAD1")
        ToButton(2)
        Press("PAD1", "PAD1")
        assert.equal(1, State().selected)
        assert.equal("Ring 1", W().tabs[1].label:GetText())
      end)

      it("deleting the last ring shows the no-rings view", function()
        Setup({ "1" })
        ToButton(2)
        Press("PAD1", "PAD1")
        assert.is_nil(State().selected)
        assert.is_true(W().hint:IsShown())
        assert.is_false(Confirm():IsShown())
        assert.equal("tabs", State().area)
        assert.is_true(Shown(W().newRing))
        assert.is_false(Shown(W().tabs[1]))
        assert.equal(1, State().tab) -- focus is on New Ring, the only entry
      end)
    end)

    describe("Rename", function()
      local function Type(text)
        local box = Rename().editBox
        box:SetText(text)
        return box
      end

      it("opens a focused box (max 8 letters) prefilled with the ID", function()
        Setup({ "1" })
        ToButton(3)
        Press("PAD1")
        assert.is_true(Editor.IsRenaming())
        assert.is_true(Rename():IsShown())
        local box = Rename().editBox
        assert.is_true(box:IsShown())
        assert.is_true(box:HasFocus())
        assert.equal("1", box:GetText())
        assert.equal(8, box:GetMaxLetters())
        assert.is_true(Shown(W().slots[1])) -- the grid stays behind the dim
      end)

      it("Enter renames: the tab shows the new name, stays selected, the macro is renamed", function()
        Setup({ "1" }, { ["1"] = { Item(111) } })
        CharMacro("SB Ring 1", "/click SofaboundRing1")
        ToButton(3)
        Press("PAD1")
        local box = Type("Food")
        box.scripts.OnEnterPressed(box)
        assert.is_false(Editor.IsRenaming())
        assert.is_false(Rename():IsShown())
        assert.equal("Ring Food", W().tabs[1].label:GetText())
        assert.equal(1, State().selected)
        assert.equal("Food", Saved(1).id)
        assert.is_not_nil(MacroNamed("SB Ring Food"))
        assert.is_nil(MacroNamed("SB Ring 1"))
        assert.equal(1, ChatCount("Renamed Ring 1 to Ring Food."))
      end)

      it("the A button renames too", function()
        Setup({ "1" })
        ToButton(3)
        Press("PAD1")
        Type("Tea")
        Press("PAD1")
        assert.equal("Tea", Saved(1).id)
        assert.is_false(Editor.IsRenaming())
      end)

      it("trims spaces around the typed name, and typing clears the refusal message", function()
        Setup({ "1" })
        ToButton(3)
        Press("PAD1")
        local box = Type("bad id")
        box.scripts.OnEnterPressed(box)
        assert.equal(ID_RULES, Rename().message:GetText())
        box.scripts.OnTextChanged(box, false)
        assert.equal(ID_RULES, Rename().message:GetText())
        box.scripts.OnTextChanged(box, true)
        assert.equal("", Rename().message:GetText())
        box:SetText("  Food  ")
        box.scripts.OnEnterPressed(box)
        assert.equal("Food", Saved(1).id)
      end)

      it("a bad ID shows the ID rules and keeps the box", function()
        Setup({ "1" })
        ToButton(3)
        Press("PAD1")
        local box = Type("bad id")
        box.scripts.OnEnterPressed(box)
        assert.is_true(Editor.IsRenaming())
        assert.is_true(Rename():IsShown())
        assert.is_true(box:HasFocus())
        assert.equal(ID_RULES, Rename().message:GetText())
        assert.equal("1", Saved(1).id)
        assert.equal("Ring 1", W().tabs[1].label:GetText())
      end)

      it("a taken macro name shows the refusal, keeps the box, the tab says the old name", function()
        Setup({ "1" })
        CharMacro("SB Ring Food", "/say hi")
        ToButton(3)
        Press("PAD1")
        local box = Type("Food")
        box.scripts.OnEnterPressed(box)
        assert.is_true(Editor.IsRenaming())
        assert.equal(ns.Rings.RENAME_MACRO_TAKEN_TEXT("Food"), Rename().message:GetText())
        assert.equal("Ring 1", W().tabs[1].label:GetText())
        assert.equal("1", Saved(1).id)
        assert.same({}, wow.macroCalls)
        Press("PAD2")
        assert.is_false(Editor.IsRenaming())
        assert.is_false(Rename():IsShown())
      end)

      it("Escape in the box and B close it with nothing changed", function()
        Setup({ "1" })
        ToButton(3)
        Press("PAD1")
        local box = Type("Food")
        box.scripts.OnEscapePressed(box)
        assert.is_false(Editor.IsRenaming())
        assert.is_false(box:HasFocus())
        assert.equal("1", Saved(1).id)
        Press("PAD1")
        Press("PAD2")
        assert.is_false(Editor.IsRenaming())
        assert.is_true(Editor.IsShown())
      end)

      it("keeps the override bindings while the box has focus and ignores other keys", function()
        Setup({ "1", "Food" })
        ToButton(3)
        Press("PAD1")
        assert.is_true(Bound())
        Press("PADDRIGHT", "PADRSHOULDER", "PAD3", "PAD4")
        assert.is_true(Bound())
        assert.is_true(Editor.IsRenaming())
        assert.equal(1, State().selected)
      end)

      it("entering combat closes the box with nothing saved", function()
        Setup({ "1" })
        ToButton(3)
        Press("PAD1")
        Type("Food")
        EnterCombat()
        assert.is_false(Editor.IsRenaming())
        assert.equal("1", Saved(1).id)
        LeaveCombat()
        Editor.Open()
        assert.is_false(Rename():IsShown())
        assert.is_false(Editor.IsRenaming())
      end)

      it("a change to the ring from outside closes the box", function()
        Setup({ "1", "Food" })
        ToButton(3)
        Press("PAD1")
        Run("ring Food remove 1")
        assert.is_true(Editor.IsRenaming()) -- another ring: the box stays
        Run("ring 1 add 222") -- a slice change doesn't affect a rename
        assert.is_true(Editor.IsRenaming())
        Run("ring 1 rename One")
        assert.is_false(Editor.IsRenaming())
        assert.is_false(Rename():IsShown())
      end)

      it("the box's buttons show A and B while it is open, and the editor's footer is hidden", function()
        Setup({ "1" })
        wow.SetInputStyle("Gamepad")
        wow.FireEvent("GAME_PAD_ACTIVE_CHANGED", true)
        ToButton(3)
        Press("PAD1")
        assert.is_true(Rename().ok.keyIcon:IsVisible())
        assert.is_true(Rename().cancel.keyIcon:IsVisible())
        assert.is_false(W().footer:IsShown())
        Press("PAD2")
        assert.is_false(Rename().ok.keyIcon:IsVisible())
        assert.equal("Select", FooterLabels()[1][2])
      end)
    end)
  end)

end)

describe("RingEditor window art (spec 013 T1)", function()
  local function Frame() return Editor.GetFrame() end
  local function Portrait() return Frame().PortraitContainer.portrait:GetTexture() end

  describe("ButtonFrameTemplate (AC1, AC3)", function()
    before_each(function()
      Init({ "1" }, { ["1"] = { Item(111) } })
      assert.is_true(Editor.Open())
    end)

    it("the window is made with ButtonFrameTemplate and titled with SetTitle", function()
      assert.equal("ButtonFrameTemplate", Frame().template)
      assert.equal(Editor.WINDOW_TEMPLATE, Frame().template)
      assert.is_true(Frame().templated)
      assert.equal("Sofabound Rings", Frame().TitleContainer.TitleText:GetText())
      assert.equal(_G.SofaboundRing_EditorTitleText, Frame():GetTitleText())
    end)

    it("keeps the name, parent, DIALOG strata, clamping, mouse, no dragging; one left anchor", function()
      local f = Frame()
      assert.equal(_G.SofaboundRing_Editor, f)
      assert.equal(_G.UIParent, f:GetParent())
      assert.same({ "TOPLEFT", _G.UIParent, "CENTER", -525, 228 }, { f:GetPoint(1) })
      assert.equal(1, f:GetNumPoints())
      assert.equal("DIALOG", f:GetFrameStrata())
      assert.is_true(f:IsClampedToScreen())
      assert.is_true(f:IsMouseEnabled())
      assert.is_nil(f.scripts.OnDragStart)
      assert.is_nil(f.scripts.OnMouseDown)
    end)

    it("is not protected and uses no secure or action-button template anywhere", function()
      for _, made in ipairs(wow.frames) do
        local name = type(made.name) == "string" and made.name or ""
        local inEditor = made == Frame() or name:find("^SofaboundRing_Editor") ~= nil
        local p = made.parent
        while not inEditor and p do
          inEditor = p == Frame()
          p = p.parent
        end
        if inEditor then
          assert.is_false(made.protected == true, name)
          for _, template in ipairs(made.templates or {}) do
            assert.is_nil(template:find("Secure", 1, true), name .. " " .. template)
            assert.is_nil(template:find("ActionButton", 1, true), name .. " " .. template)
          end
        end
      end
    end)

    it("closeButton is the template's CloseButton; clicking it closes without the UI panel manager", function()
      local close = Frame().CloseButton
      assert.equal(_G.SofaboundRing_EditorCloseButton, close)
      assert.equal(close, Frame().closeButton)
      assert.equal("RedButton-Exit", close.art.normal)
      Press("PADDRIGHT")
      assert.equal("slots", State().area)
      close:Click()
      AssertClosed()
      assert.same({}, wow.uiPanelCalls)
      Editor.Open()
      assert.equal("browse", State().mode)
      assert.equal("tabs", State().area)
    end)

    it("the close button in move mode drops the move", function()
      Press("PADDRIGHT", "PAD1")
      assert.equal("move", State().mode)
      Frame().CloseButton:Click()
      AssertClosed()
      assert.equal("browse", State().mode)
      assert.same({}, wow.uiPanelCalls)
    end)

    it("Escape still hides it through UISpecialFrames, with no UI panel call", function()
      local count = 0
      for _, name in ipairs(UISpecialFrames) do
        if name == "SofaboundRing_Editor" then count = count + 1 end
        local f = _G[name]
        if f and f:IsShown() then f:Hide() end
      end
      assert.equal(1, count)
      AssertClosed()
      assert.same({}, wow.uiPanelCalls)
    end)

    it("hides the template's own Inset and puts the tabs on an InsetFrameTemplate panel", function()
      assert.is_false(Frame().Inset:IsShown())
      local inset = Frame().tabInset
      assert.equal("InsetFrameTemplate", inset.template)
      assert.is_true(inset.templated)
      assert.equal(Frame(), inset:GetParent())
      assert.equal(Frame():GetFrameLevel(), inset:GetFrameLevel())
      assert.is_true(Shown(inset))
    end)
  end)

  describe("layout", function()
    -- Top-left offset and size of a widget anchored TOPLEFT to the window.
    local function Box(widget)
      local point, rel, relPoint, x, y = widget:GetPoint(1)
      assert.equal("TOPLEFT", point)
      assert.equal(Frame(), rel)
      assert.equal("TOPLEFT", relPoint)
      local w, h = widget:GetSize()
      return x, y, w, h
    end

    local function AssertInside(widget, box)
      local x, y, w, h = Box(widget)
      local bx, by, bw, bh = box[1], box[2], box[3], box[4]
      assert.is_true(x >= bx and x + w <= bx + bw, "x out of the box")
      assert.is_true(y <= by and y - h >= by - bh, "y out of the box")
    end

    it("8 cards fit inside the list inset; content sits below the title bar and inside the window", function()
      Init({ "1", "2", "3", "4", "5", "6", "7", "8" })
      Editor.Open()
      assert.equal(8, #ShownTabs())
      local inset = Frame().tabInset
      local ix, iy, iw, ih = Box(inset)
      assert.is_true(iy <= -58, "inset below the title bar")
      for i = 1, 8 do AssertInside(W().tabs[i], { ix, iy, iw, ih }) end
      local fw, fh = Frame():GetSize()
      local window = { 0, -58, fw, fh - 58 }
      AssertInside(inset, { 0, 0, fw, fh })
      for _, slot in ipairs(W().slots) do AssertInside(slot, window) end
      -- The bottom strip sits below the list inset, inside the window (anchored to the bottom).
      local strip = { 10, 10, fw - 21 }
      for i, button in ipairs(W().buttons) do
        local bw, bh = button:GetSize()
        local left = ({ strip[1], strip[1] + W().buttons[1]:GetWidth() + 2, fw - 11 - bw })[i]
        assert.is_true(left >= 0 and left + bw <= fw, "button inside the width")
        assert.is_true(-fh + strip[2] + bh <= iy - ih, "button below the list inset")
      end
    end)

    -- The bottom of a card, and the top and bottom of New Ring, as y offsets from the window's top.
    local function NewRingSpan()
      local _, inset, _, _, up = W().newRing:GetPoint(1)
      local _, iy, _, ih = Box(inset)
      local bottom = iy - ih + up
      return bottom + W().newRing:GetHeight(), bottom
    end

    it("7 rings + New Ring fit inside the inset without overlapping", function()
      Init({ "1", "2", "3", "4", "5", "6", "7" })
      Editor.Open()
      assert.equal(8, #ShownTabs())
      local ix, iy, iw, ih = Box(Frame().tabInset)
      for i = 1, 7 do AssertInside(W().tabs[i], { ix, iy, iw, ih }) end
      local _, y, _, h = Box(W().tabs[7])
      local top, bottom = NewRingSpan()
      assert.is_true(y - h >= top, "the last card ends above New Ring")
      assert.is_true(bottom >= iy - ih)
      assert.is_true(W().newRing:GetWidth() <= iw)
    end)

    it("8 rings: the cards fit the inset, one below the other", function()
      Init({ "1", "2", "3", "4", "5", "6", "7", "8" })
      Editor.Open()
      local ix, iy, iw, ih = Box(Frame().tabInset)
      local lastBottom
      for i = 1, 8 do
        AssertInside(W().tabs[i], { ix, iy, iw, ih })
        local _, y, _, h = Box(W().tabs[i])
        if lastBottom then assert.equal(lastBottom, y) end -- no gap
        lastBottom = y - h
      end
      assert.is_false(Shown(W().newRing))
    end)
  end)

  describe("portrait (AC2)", function()
    it("shows the selected ring's icon and follows LB/RB and a tab click", function()
      Init({ "1", "Food", "Gear" }, { ["1"] = { Item(111) }, Food = { Item(222) } })
      Editor.Open()
      assert.equal(1001, Portrait())
      Press("PADRSHOULDER")
      assert.equal(1002, Portrait())
      Press("PADRSHOULDER")
      assert.equal(QUESTION_MARK_ICON, Portrait()) -- an empty ring: its WantedIcon
      Press("PADLSHOULDER")
      assert.equal(1002, Portrait())
      W().tabs[1]:Click()
      assert.equal(1001, Portrait())
    end)

    it("opening on a ring by ID shows that ring's icon", function()
      Init({ "1", "Food" }, { ["1"] = { Item(111) }, Food = { Item(222) } })
      Editor.Open("food")
      assert.equal(1002, Portrait())
    end)

    it("follows a rename and an icon change while open", function()
      Init({ "1", "Food" }, { ["1"] = { Item(111) }, Food = { Item(222), Item(333) } })
      Editor.Open("Food")
      assert.equal(1002, Portrait())
      assert.is_true((ns.Rings.Rename("Food", "Snack")))
      assert.equal(1002, Portrait())
      assert.equal("Ring Snack", W().tabs[2].label:GetText())
      assert.is_true((ns.Rings.SwapSlots(ns.Rings.Get("Snack"), 1, 2)))
      assert.equal(1003, Portrait())
    end)

    it("0 rings: the fallback icon", function()
      Init({})
      Editor.Open()
      assert.equal(Editor.FALLBACK_PORTRAIT_ICON, Portrait())
      assert.equal("Interface\\Icons\\INV_Misc_QuestionMark", Editor.FALLBACK_PORTRAIT_ICON)
    end)

    it("deleting the last ring falls back; adding a ring shows its icon again", function()
      Init({ "1" }, { ["1"] = { Item(111) } })
      Editor.Open()
      assert.equal(1001, Portrait())
      Press("PADDRIGHT", "PADDDOWN", "PADDDOWN", "PADDDOWN", "PADDLEFT", "PADDLEFT", "PAD1") -- Delete ring
      assert.equal("confirm", State().mode)
      Press("PAD1")
      assert.equal(0, #SofaboundCharDB.rings.list)
      assert.equal(Editor.FALLBACK_PORTRAIT_ICON, Portrait())
      Press("PAD1") -- Add ring
      assert.equal(QUESTION_MARK_ICON, Portrait())
    end)
  end)

  describe("a missing template (AC7, window kinds)", function()
    local function AssertWorks()
      assert.is_true(Editor.Open())
      assert.same({ "Ring 1", "New Ring" }, ShownTabs())
      assert.equal("Conjured Bread", W().slots[1].name:GetText())
      assert.is_true(Shown(W().slots[1]))
      -- Controller keys: into the slots, pick up, cancel, back to the tabs.
      Press("PADDRIGHT", "PAD1")
      assert.equal("move", State().mode)
      Press("PAD2")
      assert.equal("browse", State().mode)
      -- The close button closes, with no UI panel call.
      Frame().closeButton:Click()
      AssertClosed()
      assert.same({}, wow.uiPanelCalls)
    end

    it("ButtonFrameTemplate missing: a plain window with the flat art", function()
      Init({ "1" }, { ["1"] = { Item(111) } })
      wow.missingTemplates.ButtonFrameTemplate = true
      AssertWorks()
      local f = Frame()
      assert.equal(_G.SofaboundRing_Editor, f)
      assert.is_nil(f.template)
      assert.is_false(f.templated)
      assert.is_nil(f.CloseButton)
      assert.equal("X", f.closeButton.label:GetText())
      assert.is_nil(_G.SofaboundRing_EditorCloseButton)
      assert.equal("DIALOG", f:GetFrameStrata())
      -- The tab inset still uses InsetFrameTemplate.
      assert.equal("InsetFrameTemplate", f.tabInset.template)
      -- No portrait: nothing to set, nothing raised.
      Editor.Open()
      Press("PADRSHOULDER")
      assert.is_true(Editor.IsShown())
    end)

    it("ButtonFrameTemplate applied but lacking a method: flat art; its close button is disarmed", function()
      Init({ "1" }, { ["1"] = { Item(111) } })
      wow.templateOmits.ButtonFrameTemplate = { SetPortraitToAsset = true }
      AssertWorks()
      local f = Frame()
      assert.equal("ButtonFrameTemplate", f.template)
      assert.is_false(f.templated)
      assert.equal("X", f.closeButton.label:GetText())
      -- The template's own pieces: hidden, and its close button no longer has Blizzard's OnClick.
      local leftover = f.CloseButton
      assert.is_false(leftover:IsShown())
      assert.is_false(f.Inset:IsShown())
      Editor.Open()
      leftover:Click()
      AssertClosed()
      assert.same({}, wow.uiPanelCalls)
      -- No visible button on the window keeps a click that goes to the UI panel manager.
      Editor.Open()
      for _, made in ipairs(wow.frames) do
        if made.parent == f and made.frameType == "Button" and made:IsShown() then
          made:Click()
          Editor.Open()
        end
      end
      assert.same({}, wow.uiPanelCalls)
    end)

    it("InsetFrameTemplate missing: the tabs sit on a plain frame with a flat background", function()
      Init({ "1" }, { ["1"] = { Item(111) } })
      wow.missingTemplates.InsetFrameTemplate = true
      AssertWorks()
      local inset = Frame().tabInset
      assert.is_nil(inset.template)
      assert.is_false(inset.templated)
      assert.same({ 0, 0, 0, 0.5 }, inset.bg.colorTexture)
      assert.equal("ButtonFrameTemplate", Frame().template)
    end)
  end)

  describe("Blizzard art: tabs, slots, panel buttons, focus (spec 013 T2)", function()
    local function Setup(ids, contents)
      Init(ids, contents)
      wow.InstallGamepadUI()
      assert.is_true(Editor.Open())
    end

    local function ToButton(n)
      Press("PADDRIGHT", "PADDDOWN", "PADDDOWN", "PADDDOWN") -- lands on Change Name
      for _ = BUTTON_AT[n], 2 do Press("PADDLEFT") end
    end

    local function AtlasesOn(region)
      local out = {}
      for _, texture in ipairs(region.textures or {}) do
        if texture.atlas then out[texture.atlas] = texture.layer end
      end
      return out
    end

    local function AddAllAtlases()
      wow.knownAtlases["search-highlight"] = true -- known, but no longer used (spec 024)
      for _, name in ipairs({ "SLOT_BACKGROUND_ATLAS", "SLOT_BORDER_ATLAS", "FOCUS_SLOT_ATLAS", "SLOT_DOWN_ATLAS" }) do
        wow.knownAtlases[Editor[name]] = true
      end
      for _, atlas in ipairs({ CARD_ART, CARD_HOVER, CARD_SELECTED, CARD_ICON_FRAME, NEW_RING_ADD,
          NEW_RING_ART.normal, NEW_RING_ART.hover, NEW_RING_ART.pressed, NEW_RING_ART.disabled }) do
        wow.knownAtlases[atlas] = true
      end
      for _, atlas in ipairs({ BAND_ATLAS, ARROW_ATLAS, ARROW_GOLD_ATLAS }) do wow.knownAtlases[atlas] = true end
      _G.GAMEPAD_SMARTNAV_CURSOR_COLOR = { GetRGB = function() return 1, 1, 0 end } -- made up
    end

    it("the art names are the ones found in the export", function()
      assert.is_nil(Editor.ROW_SELECTED_ATLAS) -- the rows' selected art is gone (spec 033 T6)
      assert.is_nil(Editor.ADD_RING_TEXT)
      assert.equal(SLOT_DOWN, Editor.SLOT_DOWN_ATLAS)
      assert.is_nil(Editor.ROW_HOVER_ATLAS) -- the rows' mouse-over is the gray band now (spec 024)
      assert.is_nil(Editor.FOCUS_ROW_ATLAS) -- the blue focus highlight is gone (spec 024)
      assert.equal("UI-HUD-ActionBar-IconFrame-Background", Editor.SLOT_BACKGROUND_ATLAS)
      assert.equal("UI-HUD-ActionBar-IconFrame", Editor.SLOT_BORDER_ATLAS)
      assert.equal("UI-HUD-ActionBar-IconFrame-Mouseover", Editor.FOCUS_SLOT_ATLAS)
      assert.equal("UIPanelButtonTemplate", Editor.BUTTON_TEMPLATE)
    end)

    it("the atlases and the template appear in the export", function()
      if not wow.HasBlizzardUI() then pending(wow.BLIZZARD_UI_MISSING) end
      local root = wow.BlizzardUIPath() .. "/"
      local function Has(file, needle)
        local f = assert(io.open(root .. file, "r"))
        local text = f:read("*a")
        f:close()
        assert.is_truthy(text:find(needle, 1, true), file .. ": " .. needle)
      end
      for _, atlas in ipairs({ CARD_ART, CARD_HOVER, CARD_SELECTED, CARD_ICON_FRAME }) do
        Has("Blizzard_UIPanels_Game/Camelot/PaperDollFrame.xml", 'atlas="' .. atlas .. '"')
      end
      Has("Blizzard_UIPanels_Game/Camelot/PaperDollFrame.xml", 'atlas="' .. NEW_RING_ADD .. '"')
      Has("Blizzard_UIPanels_Game/Camelot/PaperDollFrame.lua", NEW_RING_ART.pressed)
      Has("Blizzard_UIPanels_Game/Camelot/PaperDollFrame.lua", NEW_RING_ART.hover)
      Has("Blizzard_UIPanels_Game/Camelot/PaperDollFrame.lua", NEW_RING_ART.disabled)
      Has("Blizzard_UIPanels_Game/Camelot/PaperDollFrame.lua", NEW_RING_ART.normal)
      Has("Blizzard_ActionBar/Mainline/ActionButtonTemplate.xml", 'atlas="' .. SLOT_DOWN .. '"')
      Has("Blizzard_ActionBar/Mainline/ActionButtonTemplate.xml",
        'atlas="' .. Editor.SLOT_BACKGROUND_ATLAS .. '"')
      Has("Blizzard_ProfessionsTemplates/Blizzard_ProfessionsTemplates.xml",
        'atlas="' .. Editor.SLOT_BORDER_ATLAS .. '"')
      Has("Blizzard_ProfessionsTemplates/Blizzard_ProfessionsTemplates.xml",
        'atlas="' .. Editor.FOCUS_SLOT_ATLAS .. '"')
      Has("Blizzard_SharedXML/Mainline/SharedUIPanelTemplates.xml",
        'name="' .. Editor.BUTTON_TEMPLATE .. '"')
    end)

    describe("with every atlas known", function()
      before_each(function()
        Init({ "1", "2" }, { ["1"] = { Item(111) } })
        AddAllAtlases()
        wow.InstallGamepadUI()
        assert.is_true(Editor.Open())
      end)

      it("cards: the set-card art, hover above selected, the icon and its frame outside the art", function()
        local card = W().tabs[1]
        local atlases = AtlasesOn(card)
        for _, atlas in ipairs({ CARD_ART, CARD_HOVER, CARD_SELECTED }) do
          assert.equal("BACKGROUND", atlases[atlas], atlas)
        end
        assert.equal("ARTWORK", atlases[CARD_ICON_FRAME])
        assert.is_nil(atlases["search-highlight"])
        assert.is_nil(atlases["auctionhouse-nav-button-select"])
        assert.is_nil(card.focus)
        assert.is_nil(card.plus)
        assert.equal(CARD_HOVER, card.band:GetAtlas())
        assert.equal(CARD_ART, card.art:GetAtlas())
        assert.equal(CARD_SELECTED, card.selected:GetAtlas())
        assert.is_true(card.selected.sublevel > card.art.sublevel)
        assert.is_true(card.band.sublevel > card.selected.sublevel) -- hover over selected
        for _, art in ipairs({ card.art, card.selected, card.band }) do
          assert.same({ 152, 49 }, { art:GetSize() })
          assert.same({ "TOPLEFT", card, "TOPLEFT", 42, 0 }, { art:GetPoint(1) })
        end
        assert.same({ 194, 44 }, { card:GetSize() })
        -- The icon and its frame sit left of the card art (x 42).
        assert.same({ 36, 36 }, { card.icon:GetSize() })
        assert.same({ "LEFT", card, "LEFT", 4, 0 }, { card.icon:GetPoint(1) })
        assert.is_true(4 + 36 < 42)
        assert.equal(card.icon, card.iconFrame.points[1][2])
        assert.is_true(card.iconFrame.useAtlasSize)
        assert.equal("ARTWORK", card.icon.layer)
        assert.is_true(card.icon.sublevel < card.iconFrame.sublevel)
        assert.equal("GameFontNormalLeft", card.label.template)
        assert.equal(2, card.label:GetMaxLines())
        assert.equal(98, card.label:GetWidth())
        assert.same({ "LEFT", card, "LEFT", 55, 0 }, { card.label:GetPoint(1) })
        assert.equal("Button", card:GetObjectType())
        assert.is_nil(card.template)
        assert.is_false(card.hovered == true)
      end)

      it("cards stack from the list inset's top with no gap", function()
        for i, card in ipairs(W().tabs) do
          assert.same({ "TOPLEFT", Editor.GetFrame(), "TOPLEFT", 11, -61 - (i - 1) * 44 }, { card:GetPoint(1) })
        end
      end)

      it("New Ring: its art follows normal, hover, pressed and disabled, with the add icon and green text", function()
        local button = W().newRing
        assert.equal(NEW_RING_ART.normal, button.stateArt:GetAtlas())
        assert.same({ 180, 34 }, { button:GetSize() })
        assert.same({ "BOTTOM", Editor.GetFrame().tabInset, "BOTTOM", 0, 6 }, { button:GetPoint(1) })
        assert.equal(NEW_RING_ADD, button.add:GetAtlas())
        assert.is_true(button.add:IsShown())
        assert.same({ "LEFT", button, "LEFT", 13, 0 }, { button.add:GetPoint(1) })
        assert.equal("GameFontGreen", button.label.template)
        assert.same({ "LEFT", button, "LEFT", 35, 0 }, { button.label:GetPoint(1) })
        assert.equal("New Ring", button.label:GetText())
        button:GetScript("OnEnter")(button)
        assert.equal(NEW_RING_ART.hover, button.stateArt:GetAtlas())
        button:GetScript("OnMouseDown")(button)
        assert.equal(NEW_RING_ART.pressed, button.stateArt:GetAtlas())
        button:GetScript("OnMouseUp")(button)
        assert.equal(NEW_RING_ART.hover, button.stateArt:GetAtlas())
        button:GetScript("OnLeave")(button)
        assert.equal(NEW_RING_ART.normal, button.stateArt:GetAtlas())
        button:Disable()
        button:GetScript("OnEnter")(button)
        assert.equal(NEW_RING_ART.disabled, button.stateArt:GetAtlas())
      end)

      it("New Ring takes no drag: it can't be dragged, and a drop on it does nothing", function()
        local button = W().newRing
        assert.is_nil(button:GetScript("OnDragStart"))
        assert.is_nil(button:GetScript("OnDragStop"))
        wow.SetCursor("item", 111)
        wow.ReceiveDrag(button)
        assert.equal(2, #SofaboundCharDB.rings.list)
        assert.same({ "item", 111 }, { GetCursorInfo() })
      end)

      it("slots: plain buttons with the slot background and border art around the icon", function()
        local slot = W().slots[1]
        assert.is_nil(slot.template)
        assert.is_false(slot.protected == true)
        assert.equal(Editor.SLOT_BACKGROUND_ATLAS, slot.artBackground:GetAtlas())
        assert.equal(Editor.SLOT_BORDER_ATLAS, slot.artBorder:GetAtlas())
        assert.equal(Editor.FOCUS_SLOT_ATLAS, slot.focus:GetAtlas())
        assert.equal("ADD", slot.focus.blendMode)
        -- The focus glow hugs the icon (never the whole cell), so the number and name stay clear.
        assert.is_nil(slot.focus.allPoints)
        assert.equal(2, #slot.focus.points)
        for i, point in ipairs(slot.focus.points) do
          assert.equal(slot.icon, point[2])
          -- Same offsets as the border: the glow is the border frame's size, like Blizzard's.
          assert.same({ point[1], point[4], point[5] },
            { slot.artBorder.points[i][1], slot.artBorder.points[i][4], slot.artBorder.points[i][5] })
        end
        -- The art is anchored around the icon, the border above it.
        assert.equal(slot.icon, slot.artBorder.points[1][2])
        assert.equal("OVERLAY", slot.artBorder.layer)
        assert.is_nil(slot.held) -- no tint (spec 033 T6)
        assert.is_nil(slot.bg) -- no dark cell background
        assert.equal(SLOT_DOWN, slot.down:GetAtlas())
        assert.equal("OVERLAY", slot.down.layer)
        assert.is_true(slot.down.sublevel > (slot.artBorder.sublevel or 0))
        assert.is_true(slot.focus.sublevel > slot.down.sublevel)
        assert.is_false(slot.down:IsShown())
        assert.equal("ARTWORK", slot.icon.layer)
        assert.same({ 96, 84 }, { slot:GetSize() })
        assert.same({ 44, 44 }, { slot.icon:GetSize() })
        assert.equal(2, slot.name:GetMaxLines())
        assert.equal(92, slot.name:GetWidth())
        assert.equal("GameFontDisableSmall", slot.empty.template)
      end)

      it("slots sit at a 102 x 86 pitch from (224, -128), inside the grid inset", function()
        local frame = Editor.GetFrame()
        for n, slot in ipairs(W().slots) do
          local col, row = (n - 1) % 4, math.floor((n - 1) / 4)
          assert.same({ "TOPLEFT", frame, "TOPLEFT", 224 + col * 102, -128 - row * 86 }, { slot:GetPoint(1) })
        end
        local inset = frame.gridInset
        assert.same({ "TOPLEFT", frame, "TOPLEFT", 216, -120 }, { inset:GetPoint(1) })
        assert.same({ 416, 180 }, { inset:GetSize() })
        assert.equal("InsetFrameTemplate", inset.template)
        assert.is_true(Shown(inset))
      end)

      it("the bottom strip: Delete bottom left, Clear 2 px right of it, Change Name bottom right", function()
        local frame, buttons = Frame(), W().buttons
        assert.same({ "BOTTOMLEFT", frame, "BOTTOMLEFT", 10, 10 }, { buttons[1]:GetPoint(1) })
        assert.same({ "BOTTOMLEFT", buttons[1], "BOTTOMRIGHT", 2, 0 }, { buttons[2]:GetPoint(1) })
        assert.same({ "BOTTOMRIGHT", frame, "BOTTOMRIGHT", -11, 10 }, { buttons[3]:GetPoint(1) })
        for _, button in ipairs(buttons) do assert.equal(1, button:GetNumPoints()) end
      end)

      it("panel buttons are UIPanelButtonTemplate buttons with their label text", function()
        for i, name in ipairs({ "delete", "clear", "rename" }) do
          local button = W().buttons[i]
          assert.equal("UIPanelButtonTemplate", button.template)
          assert.is_true(button.templated)
          assert.equal(Editor.BUTTON_LABELS[name], button.label:GetText())
          assert.equal(button.Text, button.label)
          assert.is_true(button.label:GetWidth() < button:GetWidth())
          assert.equal(2, button.label:GetMaxLines())
          -- Text plus 40, at least 80 (the stub measures 6 px a character).
          local textWidth = 6 * #Editor.BUTTON_LABELS[name]
          assert.equal(math.max(80, textWidth + 40), button:GetWidth())
          assert.equal(22, button:GetHeight())
          assert.equal(button:GetWidth() - 8, button.label:GetWidth())
          -- The template's own fonts, never overridden.
          assert.same({ "GameFontNormal", "GameFontHighlight", "GameFontDisable" },
            { button.normalFont, button.highlightFont, button.disabledFont })
          -- Spec 024: no focus texture of its own; the focus look locks the template's mouse-over art.
          assert.is_nil(button.focus)
          assert.is_nil(button.band)
          assert.is_nil(AtlasesOn(button)["search-highlight"])
          assert.is_false(button.protected == true)
        end
      end)

      it("the focus look on a tab and the selected border show together; elsewhere it is hidden", function()
        wow.SetInputStyle("Gamepad")
        Editor.Refresh()
        assert.equal(W().tabs[1], ArrowOn())
        assert.same({ 1 }, TabBands())
        assert.is_true(W().tabs[1].selected:IsShown())
        Press("PADDDOWN")
        assert.equal(W().tabs[2], ArrowOn())
        assert.same({ 2 }, TabBands())
        assert.is_false(W().tabs[2].selected:IsShown())
        assert.is_true(W().tabs[1].selected:IsShown())
        -- The band differs from the selected art.
        local tab = W().tabs[1]
        assert.is_not.equal(tab.band:GetAtlas(), tab.selected:GetAtlas())
        assert.equal(ARROW_ATLAS, W().arrow.art:GetAtlas())
      end)

      it("focus and held show together on a held slot, and are different art", function()
        wow.SetInputStyle("Gamepad")
        Press("PADDRIGHT", "PAD1")
        assert.equal("move", State().mode)
        local slot = W().slots[1]
        assert.is_true(slot.focus:IsShown())
        assert.is_true(slot.down:IsShown())
        assert.is_true(slot.icon:IsDesaturated())
        assert.is_not.equal(slot.focus:GetAtlas(), slot.down:GetAtlas())
        assert.equal(slot.focus.layer, slot.down.layer)
        assert.is_true(slot.focus.sublevel > slot.down.sublevel)
        assert.is_false(W().slots[2].focus:IsShown())
        assert.is_false(W().slots[2].down:IsShown())
        assert.is_false(W().slots[2].icon:IsDesaturated())
      end)

      it("focus shows on exactly the focused panel button", function()
        wow.SetInputStyle("Gamepad")
        ToButton(2)
        assert.equal(W().buttons[1], ArrowOn())
        for i, button in ipairs(W().buttons) do
          assert.equal(i == 1, button.highlightLocked == true, i)
        end
      end)
    end)

    describe("Clear on an empty ring (AC4)", function()
      it("is disabled, and mouse and controller A do nothing", function()
        Setup({ "1" }, {})
        local clear = W().buttons[2]
        assert.is_false(clear:IsEnabled())
        assert.equal("Interface\\Buttons\\UI-Panel-Button-Disabled", clear.Left:GetTexture())
        wow.SetInputStyle("Gamepad")
        ToButton(1)
        assert.equal(clear, ArrowOn()) -- the arrow still shows on a disabled Clear, with no lock
        assert.is_nil(clear.highlightLocked)
        local changes = 0
        ns.Rings.OnChange(function() changes = changes + 1 end)
        clear:Click()
        Press("PAD1")
        assert.equal("browse", State().mode)
        assert.is_false(W().confirm:IsShown())
        assert.equal(0, changes)
        assert.is_true(W().buttons[1]:IsEnabled())
      end)

      it("is enabled on a filled ring and opens the confirm; disabled again once cleared", function()
        Setup({ "1" }, { ["1"] = { Item(111) } })
        local clear = W().buttons[2]
        assert.is_true(clear:IsEnabled())
        clear:Click()
        assert.equal("confirm", State().mode)
        W().confirm.ok:Click()
        assert.is_false(clear:IsEnabled())
      end)

      it("follows a switch between a filled and an empty ring", function()
        Setup({ "1", "2" }, { ["1"] = { Item(111) } })
        assert.is_true(W().buttons[2]:IsEnabled())
        Press("PADRSHOULDER")
        assert.is_false(W().buttons[2]:IsEnabled())
        Press("PADLSHOULDER")
        assert.is_true(W().buttons[2]:IsEnabled())
      end)
    end)

    describe("a missing template or atlas (AC7)", function()
      it("UIPanelButtonTemplate missing: flat buttons with labels, act on click and A, Clear disabled", function()
        Init({ "1", "2" }, { ["1"] = { Item(111) } })
        wow.missingTemplates.UIPanelButtonTemplate = true
        wow.InstallGamepadUI()
        assert.is_true(Editor.Open())
        for i, name in ipairs({ "delete", "clear", "rename" }) do
          local button = W().buttons[i]
          assert.is_nil(button.template)
          assert.is_false(button.templated)
          assert.equal(Editor.BUTTON_LABELS[name], button.label:GetText())
          assert.is_true(Shown(button))
        end
        assert.is_true(W().buttons[2]:IsEnabled())
        assert.equal(1, W().buttons[2].label:GetAlpha())
        -- Mouse: Delete opens its confirm, Cancel closes it.
        W().buttons[1]:Click()
        assert.equal("confirm", State().mode)
        W().confirm.cancel:Click()
        -- Controller A on Clear (a fresh open starts on the tabs).
        Editor.Close()
        assert.is_true(Editor.Open())
        wow.SetInputStyle("Gamepad")
        ToButton(1)
        assert.equal(W().buttons[2], ArrowOn())
        assert.is_true(W().buttons[2].band:IsShown()) -- the flat button's focus look: the gray band
        Press("PAD1")
        assert.equal("confirm", State().mode)
        Press("PAD2")
        -- Empty ring: Clear disabled and dim, does nothing.
        Editor.Close()
        assert.is_true(Editor.Open())
        Press("PADRSHOULDER")
        local clear = W().buttons[2]
        assert.is_false(clear:IsEnabled())
        assert.equal(0.4, clear.label:GetAlpha())
        clear:Click()
        ToButton(1)
        Press("PAD1")
        assert.equal("browse", State().mode)
        assert.equal(clear, ArrowOn()) -- disabled: only the arrow
        assert.is_false(clear.band:IsShown())
      end)

      it("with the focus and list-row atlases unknown, focus and selected fall back to flat colours", function()
        Init({ "1", "2" }, { ["1"] = { Item(111) } })
        wow.InstallGamepadUI()
        assert.is_true(Editor.Open())
        wow.SetInputStyle("Gamepad")
        Editor.Refresh()
        local tab = W().tabs[1]
        assert.is_nil(tab.band:GetAtlas()) -- the band's own fallback: plain white at 0.15 (spec 024)
        assert.same({ 1, 1, 1, 1 }, tab.band.colorTexture)
        assert.equal(0.15, tab.band:GetAlpha())
        assert.same({ 1, 1, 1, 0.12 }, tab.selected.colorTexture)
        assert.is_true(tab.band:IsShown())
        assert.equal(tab, ArrowOn())
        assert.equal(">", W().arrow.art:GetText()) -- no arrow art at all: the text pointer
        assert.is_true(tab.selected:IsShown())
        local slot = W().slots[1]
        assert.is_nil(slot.focus:GetAtlas())
        assert.same({ 0, 0, 0, 0.5 }, slot.artBackground.colorTexture)
        assert.same({ 0, 0, 0, 0 }, slot.artBorder.colorTexture)
        assert.same({ 1, 0.82, 0, 0.35 }, slot.focus.colorTexture) -- the glow's flat fallback
        Press("PADDRIGHT")
        assert.is_true(slot.focus:IsShown())
        assert.equal(slot.icon, ArrowOn())
        Press("PADDDOWN", "PADDDOWN", "PADDDOWN") -- slot 5, the Style row, Change Name
        assert.is_nil(W().buttons[3].focus)
        assert.equal(W().buttons[3], ArrowOn())
        assert.is_true(W().buttons[3].highlightLocked)
      end)
    end)
  end)

  describe("Blizzard art on the picker and the confirm panel (spec 013 T3)", function()
    -- `missing`: template names to fake as missing; `before`: runs after Init (e.g. to drop atlases).
    local function Open(slices, missing, before)
      Init({ "1" }, { ["1"] = slices or {} })
      for _, name in ipairs(missing or {}) do wow.missingTemplates[name] = true end
      if before then before() end
      wow.InstallGamepadUI()
      wow.items[111].spell = true
      wow.items[222].spell = "Heal"
      wow.bags[0] = { size = 4, 111, 222, 333 }
      wow.spells[7] = { name = "Smite", icon = 2001, known = true }
      wow.spellbook.lines = { { items = { { spellID = 7, name = "Smite", icon = 2001 } } } }
      assert.is_true(Editor.Open())
    end
    -- Opens the picker on the first empty slot of a ring holding `slices`.
    local function OpenPicker(slices, missing, before)
      Open(slices, missing, before)
      Press("PADDRIGHT") -- the slots, slot 1
      for _ = 1, #(slices or {}) do Press("PADDRIGHT") end
      Press("PAD1")
      assert.equal("picker", State().mode)
    end
    local function OpenPickerOnEmpty(missing, before) OpenPicker({}, missing, before) end
    local function ToButton(n)
      Press("PADDRIGHT", "PADDDOWN", "PADDDOWN", "PADDDOWN") -- lands on Change Name
      for _ = BUTTON_AT[n], 2 do Press("PADDLEFT") end
    end
    local function Confirm() return W().confirm end
    local function Rename() return W().rename end

    describe("collection tabs (spec 015 T5)", function()
      local NOTE = "Some toys are hidden by your Toy Box filters (Collections > Toys)."
      local function Collections()
        wow.mounts[1] = { name = "Horse", spellID = 10, icon = 1, isCollected = true }
        wow.mounts[2] = { name = "Zebra", spellID = 20, icon = 2, isCollected = true }
        wow.petSpecies[5] = { name = "Cat", icon = 50 }
        wow.pets = { { guid = "BattlePet-0-A", speciesID = 5 } }
        wow.toys[100] = { name = "Whistle", icon = 1, owned = true }
        wow.toys[101] = { name = "Ball", icon = 2, owned = true }
        wow.toyFilter = { 100, 101 }
        wow.spellbook.lines = { { name = "Professions", items = { { spellID = 10, name = "Smelting" } } },
          { name = "General", items = { { spellID = 7, name = "Smite", icon = 2001 } } } }
        wow.spells[10] = { name = "Smelting", icon = 3, known = true }
        wow.professions = { 7 }
        wow.professionInfo[7] = { name = "Mining", numSpells = 1, spellOffset = 0 }
      end
      local function GoTo(tab)
        W().picker[tab]:Click()
        assert.equal(tab, State().pickerTab)
      end
      local function NoteShown() return W().picker.note:IsShown() end

      it("an empty tab shows its own line", function()
        OpenPickerOnEmpty()
        wow.spellbook.lines = {}
        wow.bags[0] = { size = 1 }
        wow.FireEvent("BAG_UPDATE_DELAYED")
        wow.AdvanceTime(0)
        for _, tab in ipairs(ns.RingPicker.TABS) do
          GoTo(tab)
          assert.is_true(W().picker.empty:IsShown())
          assert.equal(Editor.EMPTY_TEXTS[tab], W().picker.empty:GetText())
        end
        assert.same({ "No usable items in your bags.", "No spells to add.", "No professions learned.",
          "No mounts collected.", "No pets collected.", "No toys to show.", "No emotes to show.",
          "No macros to show." },
          { Editor.EMPTY_TEXTS.items, Editor.EMPTY_TEXTS.spells, Editor.EMPTY_TEXTS.professions,
            Editor.EMPTY_TEXTS.mounts, Editor.EMPTY_TEXTS.pets, Editor.EMPTY_TEXTS.toys,
            Editor.EMPTY_TEXTS.emotes, Editor.EMPTY_TEXTS.macros })
      end)

      it("adding from Mounts, Pets, Toys and Professions saves the slice and returns to browse", function()
        local cases = { { "mounts", "mount", 1 }, { "pets", "pet", 5 }, { "toys", "toy", 101 },
          { "professions", "spell", 10 } }
        for _, case in ipairs(cases) do
          OpenPickerOnEmpty()
          Collections()
          wow.FireEvent("SPELLS_CHANGED")
          wow.AdvanceTime(0)
          GoTo(case[1])
          Press("PAD1")
          assert.equal("browse", State().mode, case[1])
          assert.equal(case[2], Saved(1).slices[1].kind)
          assert.equal(case[3], Saved(1).slices[1].id)
          Editor.Close()
        end
      end)

      it("a mount or toy already in the ring shows dimmed and A does nothing", function()
        OpenPicker({ { kind = "mount", id = 1 } })
        Collections()
        wow.FireEvent("NEW_MOUNT_ADDED")
        wow.AdvanceTime(0)
        GoTo("mounts")
        assert.same({ "Horse", "Zebra" }, (function()
          local out = {}
          for _, row in ipairs(W().picker.rows) do if row:IsShown() then out[#out + 1] = row.name:GetText() end end
          return out
        end)())
        assert.is_true(W().picker.rows[1].inRing:IsShown())
        Press("PAD1")
        assert.equal("picker", State().mode)
        assert.equal(1, #Saved(1).slices)
        assert.equal(1, #wow.uiErrors)
      end)

      describe("Emotes tab (spec 030 T3)", function()
        local function WithEmotes(slices, opts)
          OpenPicker(slices or {}, nil, function() wow.InstallEmotes(opts) end)
          GoTo("emotes")
        end
        local function RowNames()
          local out = {}
          for _, row in ipairs(W().picker.rows) do
            if row:IsShown() then out[#out + 1] = row.name:GetText() end
          end
          return out
        end

        it("shows one row per emote with the emote icon, sorted by display name", function()
          WithEmotes()
          assert.same({ "Bow", "Charge", "Cheer", "Dance", "Forthealliance", "Wave" }, RowNames())
          for _, row in ipairs(W().picker.rows) do
            if row:IsShown() then assert.equal(3750314, row.icon:GetTexture()) end
          end
          assert.is_false(W().picker.empty:IsShown())
        end)

        it("with neither list a table shows 'No emotes to show.' and no rows", function()
          WithEmotes({}, { emoteList = "x", speechList = false })
          assert.same({}, RowNames())
          assert.is_true(W().picker.empty:IsShown())
          assert.equal("No emotes to show.", W().picker.empty:GetText())
          Press("PAD1")
          assert.equal("picker", State().mode)
          assert.equal(0, #Saved(1).slices)
        end)

        it("A on Dance saves the token, returns to browse with the slot focused, and it shows icon and name",
          function()
          WithEmotes()
          Press("PADDDOWN", "PADDDOWN", "PADDDOWN")
          Press("PAD1")
          assert.equal("browse", State().mode)
          assert.same({ kind = "emote", id = "DANCE" }, Saved(1).slices[1])
          assert.equal(1, State().slot)
          assert.equal(3750314, W().slots[1].icon:GetTexture())
          assert.equal("Dance", W().slots[1].name:GetText())
        end)

        it("reopening the tab shows Dance dimmed, and A on it does nothing", function()
          WithEmotes({ { kind = "emote", id = "DANCE" } })
          local rows = W().picker.rows
          assert.same({ "Bow", "Charge", "Cheer", "Dance", "Forthealliance", "Wave" }, RowNames())
          assert.is_true(rows[4].inRing:IsShown())
          assert.is_false(rows[1].inRing:IsShown())
          Press("PADDDOWN", "PADDDOWN", "PADDDOWN")
          Press("PAD1")
          assert.equal("picker", State().mode)
          assert.equal(4, State().row)
          assert.equal(1, #Saved(1).slices)
          assert.equal(1, #wow.uiErrors)
        end)

        it("a full ring refuses as for other kinds", function()
          WithEmotes()
          for i = 1, 8 do Saved(1).slices[i] = { kind = "item", id = 300 + i } end
          Press("PAD1")
          assert.equal(8, #Saved(1).slices)
          for _, slice in ipairs(Saved(1).slices) do assert.equal("item", slice.kind) end
        end)

      end)

      describe("Macros tab (spec 042)", function()
        local MACRO_NOTE = "Macros that open a ring aren't listed."
        local function Macro(name, icon, body)
          return { name = name, icon = icon, body = body or "/say hi", perCharacter = false }
        end
        local function WithMacros(slices, account)
          OpenPicker(slices, nil, function()
            wow.InstallMacros()
            wow.macros.account = account
          end)
          GoTo("macros")
        end
        local function RowNames()
          local out = {}
          for _, row in ipairs(W().picker.rows) do
            if row:IsShown() then out[#out + 1] = row.name:GetText() end
          end
          return out
        end

        it("A adds the focused macro and returns to the ring, which shows its icon and name", function()
          WithMacros({}, { Macro("Heal", 51), Macro("Zap", 52) })
          assert.same({ "Heal", "Zap" }, RowNames())
          assert.equal(51, W().picker.rows[1].icon:GetTexture())
          assert.is_false(W().picker.empty:IsShown())
          Press("PADDDOWN", "PAD1")
          assert.equal("browse", State().mode)
          assert.same({ { kind = "macro", id = "account:Zap" } }, Saved(1).slices)
          assert.equal(1, State().slot)
          assert.equal(52, W().slots[1].icon:GetTexture())
          assert.equal("Zap", W().slots[1].name:GetText())
          assert.same({}, wow.uiErrors)
        end)

        it("a macro already in the ring shows In Ring, and A on it is refused in red", function()
          WithMacros({ { kind = "macro", id = "account:Heal" } }, { Macro("Heal", 51) })
          assert.is_true(W().picker.rows[1].inRing:IsShown())
          Press("PAD1")
          assert.equal("picker", State().mode)
          assert.equal(1, #Saved(1).slices)
          AssertDuplicateRed("Heal")
        end)

        it("shows the same note in both modes, on an empty tab too (spec 043)", function()
          WithMacros({}, { Macro("Mine", 51, "/click SofaboundRing1") })
          assert.same({}, RowNames())
          assert.is_true(W().picker.empty:IsShown())
          assert.is_true(NoteShown())
          assert.equal(MACRO_NOTE, W().picker.note:GetText())
          ns.db.ringFlick = false
          Editor.Refresh()
          assert.is_true(NoteShown())
          assert.equal(MACRO_NOTE, W().picker.note:GetText())
          assert.equal(2, W().picker.note:GetMaxLines())
        end)

        it("UPDATE_MACROS rebuilds the open tab on the next frame and keeps the focused macro", function()
          WithMacros({}, { Macro("Heal", 51), Macro("Zap", 52) })
          Press("PADDDOWN")
          wow.macros.account = { Macro("Alpha", 53), Macro("Heal", 51), Macro("Zap", 54) }
          wow.FireEvent("UPDATE_MACROS")
          wow.AdvanceTime(0)
          assert.same({ "Alpha", "Heal", "Zap" }, RowNames())
          assert.equal(3, State().row)
          assert.equal(54, W().picker.rows[3].icon:GetTexture())
          assert.equal("picker", State().mode)
        end)
      end)

      it("the note shows on Toys under a filter, and always on Gear and Macros", function()
        OpenPickerOnEmpty()
        Collections()
        wow.toyDefaultFilters = false
        wow.FireEvent("TOYS_UPDATED")
        wow.AdvanceTime(0)
        local picker = W().picker
        for _, tab in ipairs(ns.RingPicker.TABS) do
          GoTo(tab)
          assert.equal(tab == "toys" or tab == "gear" or tab == "macros", NoteShown(), tab)
        end
        GoTo("toys")
        assert.equal(NOTE, picker.note:GetText())
        -- the list inset starts one note lower, and the list is that much shorter
        assert.equal(-96, select(5, picker.inset:GetPoint(1)))
        assert.equal(310, picker.rows[1]:GetParent():GetHeight())
        Press("PADLSHOULDER")
        assert.is_false(NoteShown())
        assert.equal(-58, select(5, picker.inset:GetPoint(1)))
        assert.equal(348, picker.rows[1]:GetParent():GetHeight())
      end)

      it("the note goes away on TOYS_UPDATED once the filters are default, and is never focusable", function()
        OpenPickerOnEmpty()
        Collections()
        wow.toyDefaultFilters = false
        wow.FireEvent("TOYS_UPDATED")
        wow.AdvanceTime(0)
        GoTo("toys")
        assert.is_true(NoteShown())
        Press("PADDDOWN", "PADDDOWN", "PADDDOWN")
        assert.equal(2, State().row) -- two toys; the note is not a row
        Press("PADUUP", "PADDUP")
        assert.equal(1, State().row)
        wow.toyDefaultFilters = true
        wow.FireEvent("TOYS_UPDATED")
        assert.is_true(NoteShown()) -- coalesced to the next frame
        wow.AdvanceTime(0)
        assert.is_false(NoteShown())
        assert.is_true(W().picker.rows[8]:IsShown() == false) -- only two rows exist
      end)

      it("a non-default filter with no owned toys shows no note", function()
        OpenPickerOnEmpty()
        wow.toyDefaultFilters = false
        GoTo("toys")
        assert.is_false(NoteShown())
      end)

      it("the note keeps the focused row visible when the list is long", function()
        OpenPickerOnEmpty()
        wow.toyDefaultFilters = false
        wow.toyFilter = {}
        for i = 1, 20 do
          wow.toys[200 + i] = { name = "Toy" .. string.format("%02d", i), icon = i, owned = true }
          wow.toyFilter[i] = 200 + i
        end
        wow.FireEvent("TOYS_UPDATED")
        wow.AdvanceTime(0)
        GoTo("toys")
        assert.is_true(NoteShown())
        for _ = 1, 19 do Press("PADDDOWN") end
        assert.equal(20, State().row)
        local focused
        for _, widget in ipairs(W().picker.rows) do
          if widget:IsShown() and widget.rowIndex == State().row then focused = widget end
        end
        assert.is_not_nil(focused)
        -- Fully inside the 310 px view the note leaves: its bottom is not below the clip's.
        local y = select(5, focused:GetPoint(1))
        assert.is_true(y - 46 >= -focused:GetParent():GetHeight())
        assert.equal(310, focused:GetParent():GetHeight())
      end)

      it("each collection event rebuilds the open tab (next frame)", function()
        OpenPickerOnEmpty()
        Collections()
        wow.FireEvent("SPELLS_CHANGED")
        wow.AdvanceTime(0)
        GoTo("mounts")
        local events = { NEW_MOUNT_ADDED = true, MOUNT_JOURNAL_USABILITY_CHANGED = true, COMPANION_UPDATE = true,
          PET_JOURNAL_LIST_UPDATE = true, TOYS_UPDATED = true, NEW_TOY_ADDED = true, SKILL_LINES_CHANGED = true }
        local n = 2
        for event in pairs(events) do
          wow.mounts[n + 10] = { name = "M" .. n, spellID = n, icon = n, isCollected = true }
          wow.FireEvent(event)
          wow.AdvanceTime(0)
          assert.equal(n + 1, ns.RingEditorInternal.AddPickerRowCount(), event)
          local shown = 0
          for _, row in ipairs(W().picker.rows) do if row:IsShown() then shown = shown + 1 end end
          assert.equal(math.min(n + 1, 8), shown, event) -- the view holds 8 widgets' worth
          n = n + 1
        end
      end)
    end)

    describe("picker rows", function()
      it("are Mount Journal rows: background from 42 px, one highlight for focus and hover, on the focused row",
        function()
        OpenPickerOnEmpty(nil, function()
          wow.knownAtlases["PetList-ButtonBackground"] = true
          wow.knownAtlases["PetList-ButtonHighlight"] = true
          wow.SetInputStyle("Gamepad")
        end)
        local rows = W().picker.rows
        for _, row in ipairs(rows) do
          assert.is_nil(row.focus)
          assert.is_nil(row.hover)
          for _, texture in ipairs(row.textures) do assert.is_not.equal("HIGHLIGHT", texture.layer) end
          assert.equal("PetList-ButtonBackground", row.bg:GetAtlas())
          assert.equal("PetList-ButtonHighlight", row.band:GetAtlas())
          assert.equal(1, row.band:GetAlpha())
          assert.equal("BACKGROUND", row.band.layer)
          assert.equal("BACKGROUND", row.bg.layer)
          assert.is_true(row.band.sublevel > (row.bg.sublevel or 0))
          assert.same({ "TOPLEFT", row, "TOPLEFT", 42, 0 }, { row.bg:GetPoint(1) })
          assert.same({ "BOTTOMRIGHT", row, "BOTTOMRIGHT", 0, 0 }, { row.bg:GetPoint(2) })
          assert.same({ row.bg:GetPoint(1) }, { row.band:GetPoint(1) })
          assert.same({ row.bg:GetPoint(2) }, { row.band:GetPoint(2) })
          for _, region in ipairs({ row.name, row.count, row.inRing }) do assert.equal("OVERLAY", region.layer) end
          assert.equal("ARTWORK", row.icon.layer)
        end
        assert.is_true(rows[1].band:IsShown())
        assert.is_false(rows[2].band:IsShown())
        assert.equal(rows[1], PickerArrowOn())
        Press("PADDDOWN")
        assert.is_false(rows[1].band:IsShown())
        assert.is_true(rows[2].band:IsShown())
        assert.equal(rows[2], PickerArrowOn())
      end)

      it("are 46 px tall with a 38 px icon outside the background, whose right end is the content width", function()
        OpenPickerOnEmpty()
        local row = W().picker.rows[1]
        assert.same({ 317, 46 }, { row:GetSize() })
        assert.same({ 38, 38 }, { row.icon:GetSize() })
        assert.same({ "LEFT", row, "LEFT", 0, 0 }, { row.icon:GetPoint(1) })
        assert.equal(row:GetWidth(), 317) -- the list's content width: it stops before the scroll bar
        assert.equal("GameFontNormal", row.name.template)
        assert.equal(2, row.name:GetMaxLines())
        assert.equal(317 - 38 - 10 - 6, row.name:GetWidth())
        assert.same({ "LEFT", row.icon, "RIGHT", 10, 1 }, { row.name:GetPoint(1) })
        assert.same({ "BOTTOMRIGHT", row.icon, "BOTTOMRIGHT", -2, 2 }, { row.count:GetPoint(1) })
      end)

      it("show the count on the icon above 1 only", function()
        OpenPickerOnEmpty()
        wow.items[444] = { name = "Apple", icon = 1004, count = 1, spell = true }
        wow.bags[0] = { size = 3, 111, 222, 444, stacks = { 5, 3, 1 } }
        wow.FireEvent("BAG_UPDATE_DELAYED")
        wow.AdvanceTime(0)
        local counts = {}
        for _, row in ipairs(W().picker.rows) do
          if row:IsShown() then counts[row.name:GetText()] = row.count:GetText() end
        end
        assert.same({ Apple = "", ["Conjured Bread"] = "5", ["Healing Potion"] = "3" }, counts)
        assert.equal("NumberFontNormal", W().picker.rows[1].count.template)
      end)

      it("a row in the ring is greyed, says In Ring at the right end and narrows its name", function()
        OpenPicker({ Item(111) })
        local row, other = W().picker.rows[1], W().picker.rows[2]
        assert.is_true(row.icon.desaturated)
        assert.equal(0.25, row.icon:GetAlpha())
        assert.equal(0.25, row.count:GetAlpha())
        assert.equal("GameFontDisable", row.name.fontObject)
        assert.is_true(row.inRing:IsShown())
        assert.equal("In Ring", row.inRing:GetText())
        assert.equal("GameFontDisableSmall", row.inRing.template)
        assert.same({ "RIGHT", row, "RIGHT", -10, 0 }, { row.inRing:GetPoint(1) })
        assert.equal(317 - 38 - 10 - 6 - 50, row.name:GetWidth())
        assert.is_false(other.icon.desaturated)
        assert.equal(1, other.icon:GetAlpha())
        assert.equal("GameFontNormal", other.name.fontObject)
        assert.is_false(other.inRing:IsShown())
        assert.equal(317 - 38 - 10 - 6, other.name:GetWidth())
      end)

      it("a widget that showed an in-ring row goes back to the normal look for the next row", function()
        OpenPicker({ Item(111) })
        local row = W().picker.rows[1]
        assert.is_true(row.inRing:IsShown())
        wow.bags[0] = { size = 1, 222 } -- Conjured Bread is gone: the same widget now shows a normal row
        wow.FireEvent("BAG_UPDATE_DELAYED")
        wow.AdvanceTime(0)
        assert.equal("Healing Potion", row.name:GetText())
        assert.is_false(row.icon.desaturated)
        assert.equal(1, row.icon:GetAlpha())
        assert.equal(1, row.count:GetAlpha())
        assert.equal("GameFontNormal", row.name.fontObject)
        assert.equal(317 - 38 - 10 - 6, row.name:GetWidth())
        assert.is_false(row.inRing:IsShown())
      end)

      it("a row in the ring takes the focus and the same highlight and arrow, and A adds nothing", function()
        OpenPicker({ Item(111) }, nil, function() wow.SetInputStyle("Gamepad") end)
        local rows = W().picker.rows
        assert.equal(2, State().row) -- it opens on the first row that can be added
        Press("PADDUP")
        assert.equal(1, State().row)
        assert.is_true(rows[1].band:IsShown()) -- Conjured Bread is already in the ring
        assert.equal(rows[1], PickerArrowOn())
        assert.is_true(rows[1].inRing:IsShown())
        Press("PAD1")
        assert.equal("picker", State().mode)
        assert.same({ 111 }, SavedIDs(1))
      end)

      it("the highlight falls back to the gray band and the background to the dark cell with atlases unknown",
        function()
        OpenPickerOnEmpty(nil, function()
          wow.knownAtlases[BAND_ATLAS] = true
          wow.SetInputStyle("Gamepad")
        end)
        local row = W().picker.rows[1]
        assert.is_nil(row.bg:GetAtlas())
        assert.same({ 0, 0, 0, 0.5 }, row.bg.colorTexture)
        assert.equal(BAND_ATLAS, row.band:GetAtlas())
        assert.equal(0.15, row.band:GetAlpha())
        assert.same({ "TOPLEFT", row, "TOPLEFT", 42, 0 }, { row.band:GetPoint(1) })
        assert.is_true(row.band:IsShown())
        assert.equal(row, PickerArrowOn())
      end)

      it("the band falls back to plain white at 0.15 with its atlas unknown, and the arrow to text", function()
        OpenPickerOnEmpty(nil, function() wow.SetInputStyle("Gamepad") end)
        local row = W().picker.rows[1]
        assert.is_nil(row.band:GetAtlas())
        assert.same({ 1, 1, 1, 1 }, row.band.colorTexture)
        assert.equal(0.15, row.band:GetAlpha())
        assert.is_true(row.band:IsShown())
        assert.equal(row, PickerArrowOn())
        assert.equal(">", W().pickerArrow.art:GetText())
      end)
    end)

    describe("confirm buttons (spec 033 T7)", function()
      local function OpenConfirm(missing)
        Open({ Item(111) }, missing)
        ToButton(1)
        Press("PAD1") -- Clear ring
        assert.equal("confirm", State().mode)
      end

      it("has red Yes and No buttons, 120 x 22", function()
        OpenConfirm()
        local panel = Confirm()
        for _, button in ipairs({ panel.ok, panel.cancel }) do
          assert.equal("UIPanelButtonTemplate", button.template)
          assert.is_true(button.templated)
          assert.is_false(button.protected == true)
          assert.is_true(button.label:GetWidth() < button:GetWidth())
          assert.same({ 120, 22 }, { button:GetSize() })
        end
        assert.equal("Yes", panel.ok.label:GetText())
        assert.equal("Yes", panel.ok:GetText())
        assert.equal("No", panel.cancel.label:GetText())
      end)

      it("the buttons behave as before: No closes, Yes acts; A and B too", function()
        OpenConfirm()
        Confirm().cancel:Click()
        assert.equal("browse", State().mode)
        assert.equal(1, #Saved(1).slices)
        Press("PAD1")
        assert.equal("confirm", State().mode)
        Press("PAD2")
        assert.equal("browse", State().mode)
        Press("PAD1")
        Confirm().ok:Click()
        assert.same({}, SavedIDs(1))
      end)

      it("Rename has Accept and Cancel on its own buttons", function()
        Open({ Item(111) })
        ToButton(3)
        Press("PAD1")
        assert.is_true(Editor.IsRenaming())
        assert.equal("Accept", W().rename.ok.label:GetText())
        assert.equal("Cancel", W().rename.cancel.label:GetText())
        Press("PAD2", "PADDLEFT", "PADDLEFT", "PAD1")
        assert.equal("confirm", State().mode)
        assert.equal("Yes", Confirm().ok.label:GetText())
      end)

      it("UIPanelButtonTemplate missing: flat buttons, same behavior", function()
        OpenConfirm({ "UIPanelButtonTemplate" })
        local panel = Confirm()
        assert.is_false(panel.ok.templated)
        assert.equal("Yes", panel.ok.label:GetText())
        assert.equal("No", panel.cancel.label:GetText())
        panel.cancel:Click()
        assert.equal("browse", State().mode)
        Press("PAD1")
        panel.ok:Click()
        assert.same({}, SavedIDs(1))
      end)
    end)

    describe("rename box (AC6)", function()
      local function OpenRename(missing)
        Open({}, missing)
        ToButton(3)
        Press("PAD1")
        assert.is_true(Editor.IsRenaming())
        return Rename().editBox
      end

      it("is an InputBoxTemplate box with max letters, the ID prefilled and the focus", function()
        local box = OpenRename()
        assert.equal("InputBoxTemplate", box.template)
        assert.is_true(box.templated)
        assert.equal(8, box:GetMaxLetters())
        assert.equal("1", box:GetText())
        assert.is_true(box:HasFocus())
        assert.is_false(box.autoFocus)
        assert.is_false(box.multiLine)
        assert.equal("ChatFontNormal", box.fontObject)
        assert.is_not_nil(box.Left)
        assert.is_false(box.protected == true)
        -- The template's focus highlight ran when the box took the focus.
        assert.same({ 0, -1 }, box.highlight)
      end)

      it("Enter, Escape and text changes are ours, not the template's", function()
        local box = OpenRename()
        assert.is_function(box.scripts.OnEnterPressed)
        box:SetText("Food")
        box.scripts.OnEnterPressed(box)
        assert.is_false(Editor.IsRenaming())
        assert.is_not_nil(ns.Rings.Get("Food"))
        -- Escape closes the box, clears the focus, and leaves the ring alone.
        ToButton(3)
        Press("PAD1")
        local again = Rename().editBox
        again:SetText("Other")
        again.scripts.OnEscapePressed(again)
        assert.is_false(Editor.IsRenaming())
        assert.is_false(again:HasFocus())
        assert.is_not_nil(ns.Rings.Get("Food"))
        assert.is_nil(ns.Rings.Get("Other"))
        -- A user edit clears the message; a script edit does not.
        ToButton(3)
        Press("PAD1")
        local third = Rename().editBox
        Rename().message:SetText("Too long")
        third.scripts.OnTextChanged(third, false)
        assert.equal("Too long", Rename().message:GetText())
        third.scripts.OnTextChanged(third, true)
        assert.equal("", Rename().message:GetText())
      end)

      it("A renames and B closes, as before; the template's focus scripts stay", function()
        local box = OpenRename()
        box:SetText("Bread")
        Press("PAD1")
        assert.is_not_nil(ns.Rings.Get("Bread"))
        ToButton(3)
        Press("PAD1")
        local second = Rename().editBox
        assert.is_function(second.scripts.OnTabPressed)
        assert.is_function(second.scripts.OnEditFocusGained)
        Press("PAD2")
        assert.is_false(Editor.IsRenaming())
        assert.is_false(second:HasFocus())
        assert.same({ 0, 0 }, second.highlight) -- OnEditFocusLost cleared the highlight
      end)

      it("InputBoxTemplate missing: a plain box that prefills, renames and cancels", function()
        local box = OpenRename({ "InputBoxTemplate" })
        assert.is_nil(box.template)
        assert.is_false(box.templated)
        assert.equal("GameFontHighlight", box.fontObject)
        assert.equal(8, box:GetMaxLetters())
        assert.equal("1", box:GetText())
        assert.is_true(box:HasFocus())
        box:SetText("Food")
        box.scripts.OnEnterPressed(box)
        assert.is_not_nil(ns.Rings.Get("Food"))
        ToButton(3)
        Press("PAD1")
        Rename().editBox.scripts.OnEscapePressed(Rename().editBox)
        assert.is_false(Editor.IsRenaming())
      end)
    end)
  end)

  describe("helpers for T2/T3", function()
    before_each(function() Init({ "1" }) end)

    it("NewFromTemplate flags whether the template applied", function()
      local made = Editor.NewFromTemplate("Frame", nil, _G.UIParent, "InsetFrameTemplate")
      assert.is_true(made.templated)
      wow.missingTemplates.InsetFrameTemplate = true
      local plain = Editor.NewFromTemplate("Frame", "SofaboundRing_TestPlain", _G.UIParent, "InsetFrameTemplate")
      assert.is_false(plain.templated)
      assert.is_nil(plain.template)
      assert.equal(plain, _G.SofaboundRing_TestPlain)
    end)

    it("SetArt uses a known atlas, else the flat colour", function()
      local texture = _G.UIParent:CreateTexture()
      wow.knownAtlases["some-atlas"] = true
      assert.is_true(Editor.SetArt(texture, "some-atlas", { 1, 0, 0, 1 }))
      assert.equal("some-atlas", texture:GetAtlas())
      assert.is_false(Editor.SetArt(texture, "unknown-atlas", { 1, 0, 0, 1 }))
      assert.is_nil(texture:GetAtlas())
      assert.same({ 1, 0, 0, 1 }, texture.colorTexture)
      _G.C_Texture = nil
      assert.is_false(Editor.SetArt(texture, "some-atlas", { 0, 1, 0, 1 }))
      assert.same({ 0, 1, 0, 1 }, texture.colorTexture)
    end)
  end)
end)

describe("Focus arrow and gray band on the ring rows and Add slice rows (spec 024 T2)", function()
  local function Frame() return Editor.GetFrame() end
  local function Fire(frame, script) frame.scripts[script](frame) end
  -- Counts Play and Stop on an arrow's movement from now on.
  local function CountMoves(arrow)
    local counts = { play = 0, stop = 0 }
    local play, stop = arrow.move.Play, arrow.move.Stop
    arrow.move.Play = function(self) counts.play = counts.play + 1; return play(self) end
    arrow.move.Stop = function(self) counts.stop = counts.stop + 1; return stop(self) end
    return counts
  end
  -- Every arrow in the editor that's visible: each must move exactly when it's visible.
  local function VisibleArrows()
    local style = W().style
    local out = {}
    for name, arrow in pairs({ window = W().arrow, picker = W().pickerArrow, styleRow = style.pointer,
        styleList = style.control.list.pointer }) do
      local visible = arrow:IsVisible() and true or false
      assert.equal(visible, arrow.move:IsPlaying(), name)
      if visible then out[#out + 1] = name end
    end
    return out
  end
  local function AtMostOneArrow(label)
    assert.is_true(#VisibleArrows() <= 1, label)
  end
  -- Nothing left over: no arrow visible or moving, no band, no hover, on the ring rows and Add slice rows.
  local function AllClear(label)
    for _, arrow in ipairs({ W().arrow, W().pickerArrow }) do
      assert.is_false(arrow:IsShown(), label)
      assert.is_false(arrow.move:IsPlaying(), label)
    end
    for _, rows in ipairs({ W().tabs, W().picker.rows }) do
      for i, row in ipairs(rows) do
        assert.is_false(row.band:IsShown(), label .. " " .. i)
        assert.is_nil(row.hovered, label .. " " .. i)
        assert.is_nil(row.focusLook, label .. " " .. i)
      end
    end
  end
  local function PickerBands()
    local out = {}
    for i, row in ipairs(W().picker.rows) do
      if row.band:IsShown() then out[#out + 1] = i end
    end
    return out
  end
  -- Ring "1" with one item and empty "Food" and "Gear", and the Add slice picker's items and spells.
  local function Setup(opts)
    opts = opts or {}
    Init(opts.ids or { "1", "Food", "Gear" }, opts.contents or { ["1"] = { Item(111) } })
    wow.InstallGamepadUI()
    wow.InstallMacros()
    wow.InstallActionBar()
    wow.items[111].spell = true
    wow.items[222].spell = "Heal"
    wow.bags[0] = { size = 4, 111, 222, 333 }
    wow.spells[7] = { name = "Smite", icon = 2001, known = true }
    wow.spellbook.lines = { { items = { { spellID = 7, name = "Smite", icon = 2001 } } } }
    wow.knownAtlases["gamepad-uiframemetal-largeportrait-focus"] = true -- the window glow
    if opts.gamepad ~= false then wow.SetInputStyle("Gamepad") end
    if opts.before then opts.before() end
    assert.is_true(Editor.Open())
  end
  local function KnowNewRingArt()
    for _, atlas in pairs(NEW_RING_ART) do wow.knownAtlases[atlas] = true end
  end
  -- From the ring list: open the picker on ring 1's first empty slot (slot 2), then up to row 1 (it opens
  -- on the first row that can be added, and Conjured Bread, row 1, is in ring 1).
  local function ToPicker()
    Press("PADDRIGHT", "PADDRIGHT", "PAD1")
    assert.equal("picker", State().mode)
    Press("PADDUP")
  end

  describe("ring cards and New Ring", function()
    it("controller mode: focused, selected, both and neither", function()
      Setup({ before = KnowNewRingArt })
      local tabs = W().tabs
      -- Ring 1: focused and selected. All three looks show.
      assert.equal(tabs[1], ArrowOn())
      assert.same({ 1 }, TabBands())
      assert.is_true(tabs[1].selected:IsShown())
      -- Ring Food focused, ring 1 only selected: its gold border stays, with no band.
      Press("PADDDOWN")
      assert.equal(tabs[2], ArrowOn())
      assert.same({ 2 }, TabBands())
      assert.is_true(tabs[1].selected:IsShown())
      assert.is_false(tabs[2].selected:IsShown())
      -- Select Food: both on Food. Then Gear focused, ring 1 neither.
      Press("PAD1", "PADDDOWN")
      assert.equal(tabs[3], ArrowOn())
      assert.same({ 3 }, TabBands())
      assert.is_true(tabs[2].selected:IsShown())
      assert.is_false(tabs[1].selected:IsShown())
      assert.is_false(tabs[1].band:IsShown())
      -- New Ring (with some rings) is the last entry: the arrow and its hover art, and no card band.
      Press("PADDDOWN")
      assert.equal("New Ring", W().newRing.label:GetText())
      assert.equal(W().newRing, ArrowOn())
      assert.same({}, TabBands())
      assert.equal("common-button-tertiary-hover", W().newRing.stateArt:GetAtlas())
      Press("PADDUP")
      assert.equal("common-button-tertiary-normal", W().newRing.stateArt:GetAtlas())
      AtMostOneArrow()
    end)

    it("with Gamepad UI off there's no focus look, but the focus moves and A still acts", function()
      Setup({ gamepad = false })
      local tabs = W().tabs
      assert.is_nil(ArrowOn())
      assert.same({}, TabBands())
      Press("PADDDOWN")
      assert.equal(2, State().tab)
      assert.is_nil(ArrowOn())
      assert.same({}, TabBands())
      Press("PAD1")
      assert.equal(2, State().selected)
      assert.is_true(tabs[2].selected:IsShown())
      Press("PADDDOWN", "PADDDOWN", "PAD1") -- A on New Ring creates a ring
      assert.equal(4, #SofaboundCharDB.rings.list)
      assert.is_nil(ArrowOn())
      assert.same({}, TabBands())
    end)

    it("each redraw uses the current mode", function()
      Setup()
      local asked = 0
      local real = ns.ControllerUI.IsGamepadStyle
      ns.ControllerUI.IsGamepadStyle = function() asked = asked + 1; return real() end
      Editor.Refresh()
      assert.is_true(asked >= 1)
      assert.equal(W().tabs[1], ArrowOn())
      wow.SetInputStyle("Mkb")
      Editor.Refresh()
      assert.is_nil(ArrowOn())
      assert.same({}, TabBands())
      wow.SetInputStyle("Gamepad")
      asked = 0
      Editor.Refresh()
      assert.is_true(asked >= 1)
      assert.equal(W().tabs[1], ArrowOn())
      assert.same({ 1 }, TabBands())
    end)

    it("the last of 8 rings works like the others, with New Ring hidden", function()
      Setup({ ids = { "1", "2", "3", "4", "5", "6", "7", "8" }, contents = {} })
      for _ = 1, 7 do Press("PADDDOWN") end
      assert.equal(8, State().tab)
      assert.equal(W().tabs[8], ArrowOn())
      assert.same({ 8 }, TabBands())
      assert.is_false(W().newRing:IsShown())
    end)

    it("the arrow follows the focus after a delete, a rename, a slash command and a click", function()
      Setup()
      local tabs = W().tabs
      Press("PADDDOWN", "PADDDOWN", "PAD1") -- Gear, selected: its focus follows it
      Run("ring 1 delete")
      assert.equal(2, State().tab)
      assert.equal("Ring Gear", tabs[2].label:GetText())
      assert.equal(tabs[2], ArrowOn())
      assert.same({ 2 }, TabBands())
      Run("ring Gear rename Kit")
      assert.equal("Ring Kit", tabs[State().tab].label:GetText())
      assert.equal(tabs[State().tab], ArrowOn())
      Run("ring new")
      assert.equal(tabs[State().tab], ArrowOn())
      assert.is_true(tabs[State().tab]:IsVisible())
      tabs[1]:Click()
      assert.equal(1, State().tab)
      assert.equal(tabs[1], ArrowOn())
      assert.same({ 1 }, TabBands())
      -- A delete from the editor itself (the confirm panel hides the arrow while it's open).
      Press("PADDRIGHT", "PADDDOWN", "PADDDOWN", "PADDDOWN", "PADDLEFT", "PADDLEFT", "PAD1")
      assert.equal("confirm", State().mode)
      assert.is_nil(ArrowOn())
      Press("PAD1")
      assert.equal("tabs", State().area)
      assert.equal(tabs[State().tab], ArrowOn())
      AtMostOneArrow()
    end)

    it("a redraw with the same focus doesn't restart the arrow, and a focus change moves it without one", function()
      Setup()
      local moves = CountMoves(W().arrow)
      Editor.Refresh()
      wow.FireEvent("BAG_UPDATE_DELAYED")
      wow.AdvanceTime(0)
      assert.same({ play = 0, stop = 0 }, moves)
      Press("PADDDOWN")
      assert.equal(W().tabs[2], ArrowOn())
      assert.same({ play = 0, stop = 0 }, moves)
    end)
  end)

  describe("position, level and mouse", function()
    it("ring rows: the window's child, 27 left of the row, one level above the glow (505) and border (500)", function()
      Setup()
      local arrow, tab = W().arrow, W().tabs[1]
      assert.equal(Frame(), arrow:GetParent())
      assert.same({ "LEFT", tab, "LEFT", -27, 0 }, { arrow:GetPoint(1) })
      assert.equal(500, Frame().NineSlice:GetFrameLevel())
      assert.equal(505, Frame().glow:GetFrameLevel())
      assert.equal(506, arrow:GetFrameLevel())
      assert.is_false(arrow:IsMouseEnabled())
      assert.is_nil(arrow.name)
    end)

    it("the window's other controls keep their size, place and level", function()
      Setup()
      local frame, tabs = Frame(), W().tabs
      for i, tab in ipairs(tabs) do
        assert.same({ 194, 44 }, { tab:GetSize() })
        assert.same({ "TOPLEFT", frame, "TOPLEFT", 11, -61 - (i - 1) * 44 }, { tab:GetPoint(1) })
        assert.equal(frame:GetFrameLevel() + 1, tab:GetFrameLevel())
      end
      assert.equal(frame:GetFrameLevel() + 1, W().newRing:GetFrameLevel())
      assert.equal(500, frame.NineSlice:GetFrameLevel())
      assert.equal(frame:GetFrameLevel(), frame.tabInset:GetFrameLevel())
      assert.equal(520, W().popup:GetFrameLevel())
      assert.equal(W().popup:GetFrameLevel() + 1, W().picker:GetFrameLevel()) -- the popup's content
      for _, slot in ipairs(W().slots) do assert.equal(frame:GetFrameLevel() + 1, slot:GetFrameLevel()) end
    end)

    it("a template that isn't usable but left its border: still one above that border", function()
      Setup({ before = function()
        wow.templateOmits.ButtonFrameTemplate = { SetPortraitToAsset = true }
      end })
      assert.is_false(Frame().templated)
      assert.is_table(Frame().NineSlice)
      assert.equal(W().tabs[1], ArrowOn())
      assert.equal(Frame().NineSlice:GetFrameLevel() + 1, W().arrow:GetFrameLevel())
    end)

    it("the glow's atlas missing: one above the border (it draws nothing to cover)", function()
      Setup({ before = function() wow.knownAtlases["gamepad-uiframemetal-largeportrait-focus"] = nil end })
      assert.is_table(Frame().glow)
      assert.is_nil(Frame().glow.texture)
      assert.equal(W().tabs[1], ArrowOn())
      assert.equal(501, W().arrow:GetFrameLevel())
    end)

    it("no border (the window template missing): four levels above the window", function()
      Setup({ before = function() wow.missingTemplates.ButtonFrameTemplate = true end })
      assert.is_nil(Frame().NineSlice)
      assert.equal(W().tabs[1], ArrowOn())
      assert.equal(Frame():GetFrameLevel() + 4, W().arrow:GetFrameLevel())
      assert.is_true(W().arrow:GetFrameLevel() < W().confirm:GetFrameLevel() - 1)
    end)

    it("a border with no usable level: four levels above the window", function()
      Setup({ before = function()
        wow.templateOmits.ButtonFrameTemplate = { NineSlice = true }
      end })
      Frame().NineSlice = { GetFrameLevel = function() return "x" end }
      Editor.Refresh()
      assert.equal(Frame():GetFrameLevel() + 4, W().arrow:GetFrameLevel())
    end)

    it("Add slice rows: the picker's child (not the clip frame's), above the rows, 27 left of the row",
      function()
      Setup()
      ToPicker()
      local arrow, rows = W().pickerArrow, W().picker.rows
      assert.equal(W().picker, arrow:GetParent())
      assert.not_equal(rows[1]:GetParent(), arrow:GetParent())
      assert.is_true(rows[1]:GetParent():GetClipsChildren())
      assert.equal(rows[1], PickerArrowOn())
      assert.same({ "LEFT", rows[1], "LEFT", -27, 0 }, { arrow:GetPoint(1) })
      for _, row in ipairs(rows) do assert.is_true(arrow:GetFrameLevel() > row:GetFrameLevel()) end
      assert.is_false(arrow:IsMouseEnabled())
      assert.is_nil(arrow.name)
      assert.is_nil(ArrowOn()) -- the window's arrow isn't shown in picker mode
    end)
  end)

  describe("mouse-over", function()
    for _, style in ipairs({ "Gamepad", "Mkb" }) do
      local on = style == "Gamepad"
      it("ring rows: one band whether focused, hovered or both: " .. style, function()
        Setup({ gamepad = on })
        local tabs = W().tabs
        Fire(tabs[2], "OnEnter")
        assert.same(on and { 1, 2 } or { 2 }, TabBands())
        assert.equal(on and tabs[1] or nil, ArrowOn()) -- only the focused row has the arrow
        Fire(tabs[2], "OnLeave")
        assert.same(on and { 1 } or {}, TabBands())
        -- Hovering the focused row: still one band (one texture), and leaving keeps the focus look.
        Fire(tabs[1], "OnEnter")
        assert.same({ 1 }, TabBands())
        Fire(tabs[1], "OnLeave")
        assert.same(on and { 1 } or {}, TabBands())
        assert.equal(on and tabs[1] or nil, ArrowOn())
        -- A redraw keeps the hover.
        Fire(tabs[3], "OnEnter")
        Editor.Refresh()
        Press("PADDDOWN")
        assert.same(on and { 2, 3 } or { 3 }, TabBands())
        Fire(tabs[3], "OnLeave")
        assert.same(on and { 2 } or {}, TabBands())
      end)

      it("Add slice rows: one band whether focused, hovered or both: " .. style, function()
        Setup({ gamepad = on })
        ToPicker()
        local rows = W().picker.rows
        Fire(rows[2], "OnEnter")
        assert.same(on and { 1, 2 } or { 2 }, PickerBands())
        assert.equal(on and rows[1] or nil, PickerArrowOn())
        Fire(rows[1], "OnEnter")
        Fire(rows[2], "OnLeave")
        assert.same({ 1 }, PickerBands())
        Fire(rows[1], "OnLeave")
        assert.same(on and { 1 } or {}, PickerBands())
        Fire(rows[2], "OnEnter")
        wow.FireEvent("BAG_UPDATE_DELAYED")
        wow.AdvanceTime(0)
        assert.same(on and { 1, 2 } or { 2 }, PickerBands())
      end)
    end

    it("a ring card hidden by fewer rings loses its hover, with no OnLeave or OnHide", function()
      Setup()
      local gear = W().tabs[3]
      Fire(gear, "OnEnter")
      assert.same({ 1, 3 }, TabBands())
      gear.scripts.OnHide = nil
      Run("ring Gear delete")
      assert.is_false(gear:IsShown())
      assert.is_nil(gear.hovered)
      assert.is_false(gear.band:IsShown())
      Run("ring new")
      assert.is_true(gear:IsShown())
      assert.same({ 1 }, TabBands())
    end)

    it("New Ring hidden by the 8th ring loses its hover and press, with no OnLeave or OnHide", function()
      Setup({ ids = { "1", "2", "3", "4", "5", "6", "7" }, contents = {}, before = KnowNewRingArt })
      local add = W().newRing
      Fire(add, "OnEnter")
      Fire(add, "OnMouseDown")
      assert.equal("common-button-tertiary-pressed", add.stateArt:GetAtlas())
      add.scripts.OnHide = nil
      Run("ring new")
      assert.is_false(add:IsShown())
      assert.is_nil(add.hovered)
      assert.is_nil(add.pressed)
      assert.equal("common-button-tertiary-normal", add.stateArt:GetAtlas())
    end)

    it("an Add slice row hidden by a shorter list loses its hover, with no OnLeave or OnHide", function()
      Setup()
      ToPicker()
      local row = W().picker.rows[2]
      Fire(row, "OnEnter")
      row.scripts.OnHide = nil
      wow.bags[0] = { size = 4, 111 }
      wow.FireEvent("BAG_UPDATE_DELAYED")
      wow.AdvanceTime(0)
      assert.is_false(row:IsShown())
      assert.is_nil(row.hovered)
      assert.same({ 1 }, PickerBands())
    end)

    it("the row scripts are only the hover's and the old ones: clicks, drags and drops still work", function()
      Setup()
      local tab = W().tabs[2]
      for _, name in ipairs({ "OnClick", "OnReceiveDrag", "OnDragStart", "OnDragStop", "OnEnter", "OnLeave",
          "OnHide" }) do
        assert.is_function(tab.scripts[name], name)
      end
      assert.is_true(tab.dragButtons.LeftButton)
      Fire(tab, "OnEnter")
      tab:Click()
      assert.equal(2, State().selected)
      -- A drag from a ring row puts its macro on the cursor; dropping a spell on the row adds it.
      assert.is_true(wow.DragStart(W().tabs[1]))
      assert.is_true(wow.DragStop(W().tabs[1]))
      ToPicker()
      local row = W().picker.rows[2]
      Fire(row, "OnEnter")
      row:Click()
      assert.equal("browse", State().mode)
      assert.equal(1, #Saved(2).slices) -- added to Food, the selected ring
    end)
  end)

  describe("where arrows show", function()
    it("at most one in the whole editor after each focus change and redraw", function()
      Setup()
      local steps = { "PADDDOWN", "PADDRIGHT", "PADDRIGHT", "PADDDOWN", "PADDDOWN", "PAD1", "PADDDOWN", "PAD2",
        "PADDDOWN", "PADDLEFT", "PADDUP", "PADDUP", "PADDUP", "PADDLEFT", "PADDDOWN", "PADDUP" }
      for i, key in ipairs(steps) do
        Press(key)
        AtMostOneArrow(i)
        Editor.Refresh()
        AtMostOneArrow(i)
      end
      ToPicker()
      assert.same({ "picker" }, VisibleArrows())
      for _, key in ipairs({ "PADDDOWN", "PADDUP" }) do
        Press(key)
        assert.same({ "picker" }, VisibleArrows())
      end
      W().picker.spells:Click() -- (Gear has no rows in this setup, so the click skips it)
      assert.same({ "picker" }, VisibleArrows())
      Press("PADDDOWN")
      assert.same({ "picker" }, VisibleArrows())
      Press("PAD2")
      AtMostOneArrow()
    end)

    it("none over a confirm panel, the rename box or the open Style list", function()
      Setup()
      local function Mode() return Editor.IsRenaming() and "rename" or State().mode end
      local cases = {
        confirm = function() Press("PADDRIGHT", "PADDDOWN", "PADDDOWN", "PADDDOWN", "PADDLEFT", "PAD1") end,
        rename = function()
          Press("PADDRIGHT", "PADDDOWN", "PADDDOWN", "PADDDOWN", "PAD1")
        end,
        styleList = function() Press("PADDRIGHT", "PADDDOWN", "PADDDOWN", "PAD1") end,
      }
      for mode, Open in pairs(cases) do
        Editor.Close()
        assert.is_true(Editor.Open())
        assert.equal(W().tabs[1], ArrowOn(), mode)
        Open()
        assert.equal(mode, Mode())
        assert.is_nil(ArrowOn(), mode)
        assert.is_nil(PickerArrowOn(), mode)
        Editor.Refresh()
        assert.equal(mode, Mode())
        assert.is_nil(ArrowOn(), mode)
        assert.same({}, TabBands(), mode)
        AtMostOneArrow(mode)
      end
    end)

    it("never on the picker's side tabs", function()
      Setup()
      ToPicker()
      for _, key in ipairs({ "PADRSHOULDER", "PADRSHOULDER", "PADLSHOULDER", "PADDDOWN" }) do
        Press(key)
        local target = PickerArrowOn()
        if target then
          assert.is_number(target.rowIndex)
          for _, tab in ipairs(W().picker.tabs) do assert.not_equal(tab, target) end
        end
      end
      W().picker.spells:Click()
      assert.not_equal(W().picker.spells, PickerArrowOn())
      assert.is_nil(ArrowOn())
    end)
  end)

  describe("closing and reopening", function()
    local CLOSES = {
      B = function() Press("PAD2", "PAD2", "PAD2") end,
      Escape = function()
        for _, name in ipairs(UISpecialFrames) do
          if _G[name] and _G[name]:IsShown() then _G[name]:Hide() end
        end
      end,
      ["the close button"] = function() Frame().closeButton:Click() end,
      combat = function() wow.FireEvent("PLAYER_REGEN_DISABLED") end,
      ["a loading screen"] = function() wow.FireEvent("LOADING_SCREEN_ENABLED") end,
    }
    for label, Close in pairs(CLOSES) do
      for _, where in ipairs({ "ring list", "picker" }) do
        for _, scripts in ipairs({ true, false }) do
          it(label .. " from the " .. where .. " with a row hovered leaves nothing behind"
              .. (scripts and "" or " (no child OnHide)"), function()
            Setup()
            if where == "picker" then
              ToPicker()
              Fire(W().picker.rows[2], "OnEnter")
              assert.is_not_nil(PickerArrowOn())
            else
              Fire(W().tabs[2], "OnEnter")
              assert.is_not_nil(ArrowOn())
            end
            if not scripts then
              for _, rows in ipairs({ W().tabs, W().picker.rows }) do
                for _, row in ipairs(rows) do row.scripts.OnHide = nil end
              end
              W().picker.scripts.OnHide = nil
              W().arrow.scripts.OnHide, W().pickerArrow.scripts.OnHide = nil, nil
            end
            Close()
            assert.is_false(Editor.IsShown(), label)
            AllClear(label)
            wow.inCombat = false
            assert.is_true(Editor.Open())
            assert.equal(W().tabs[State().tab], ArrowOn())
            assert.same({ State().tab }, TabBands())
            for _, tab in ipairs(W().tabs) do assert.is_nil(tab.hovered) end
          end)
        end
      end
    end

    it("Alt-Z from the ring list: hidden and stopped, then back on the focused row with no redraw", function()
      Setup()
      Press("PADDDOWN")
      Fire(W().tabs[3], "OnEnter")
      UIParent:Hide()
      assert.is_true(Frame():IsShown()) -- its own flag stays on
      AllClear("Alt-Z")
      UIParent:Show()
      assert.equal(W().tabs[2], ArrowOn())
      assert.same({ 2 }, TabBands())
    end)

    it("Alt-Z from the picker: no arrow comes back on a control that lost the focus", function()
      Setup()
      ToPicker()
      UIParent:Hide()
      AllClear("Alt-Z")
      UIParent:Show()
      assert.equal("browse", State().mode)
      assert.is_nil(PickerArrowOn())
      -- The popup closed with the window; the focus is still on slot 2, which has its arrow back.
      assert.equal(W().slots[2].icon, ArrowOn())
      assert.same({}, PickerBands())
      AtMostOneArrow()
    end)

    it("Alt-Z with Gamepad UI off brings no look back", function()
      Setup({ gamepad = false })
      UIParent:Hide()
      UIParent:Show()
      assert.is_nil(ArrowOn())
      assert.same({}, TabBands())
    end)

    it("an error while leaving the mode on hide still clears every look, then is raised", function()
      Setup()
      ToPicker()
      Fire(W().picker.rows[2], "OnEnter")
      local real = ns.RingEditorInternal.CloseStyleList
      ns.RingEditorInternal.CloseStyleList = function() error("boom", 0) end
      local ok, message = pcall(Editor.Close)
      ns.RingEditorInternal.CloseStyleList = real
      assert.is_false(ok)
      assert.equal("boom", message)
      assert.is_false(Editor.IsShown())
      AllClear("error")
      assert.is_nil(Bound() and true or nil)
    end)
  end)

  describe("missing art and templates", function()
    local ART = { band = BAND_ATLAS, white = ARROW_ATLAS, gold = ARROW_GOLD_ATLAS }
    local cases = { { "band" }, { "white" }, { "gold" }, { "band", "white", "gold" }, {} }
    for _, missing in ipairs(cases) do
      it("missing: " .. (#missing > 0 and table.concat(missing, ", ") or "nothing"), function()
        Setup({ before = function()
          for _, atlas in pairs(ART) do wow.knownAtlases[atlas] = true end
          for _, name in ipairs(missing) do wow.knownAtlases[ART[name]] = nil end
          _G.GAMEPAD_SMARTNAV_CURSOR_COLOR = { GetRGB = function() return 1, 1, 0 end } -- made up
        end })
        local gone = {}
        for _, name in ipairs(missing) do gone[name] = true end
        local tab = W().tabs[1]
        assert.equal(tab, ArrowOn())
        assert.is_true(tab.band:IsShown())
        local bandAtlas = BAND_ATLAS
        if gone.band then bandAtlas = nil end
        assert.equal(bandAtlas, tab.band:GetAtlas())
        local art = W().arrow.art
        if not gone.white then
          assert.equal(ARROW_ATLAS, art:GetAtlas())
        elseif not gone.gold then
          assert.equal(ARROW_GOLD_ATLAS, art:GetAtlas())
        else
          assert.equal(">", art:GetText())
        end
        ToPicker()
        assert.equal(W().picker.rows[1], PickerArrowOn())
        assert.same({ 1 }, PickerBands())
        assert.equal(bandAtlas, W().picker.rows[1].band:GetAtlas())
      end)
    end

    for _, template in ipairs({ "ButtonFrameTemplate", "InsetFrameTemplate" }) do
      it(template .. " missing: no errors, and the looks still show", function()
        Setup({ before = function() wow.missingTemplates[template] = true end })
        assert.equal(W().tabs[1], ArrowOn())
        assert.same({ 1 }, TabBands())
        Fire(W().tabs[2], "OnEnter")
        assert.same({ 1, 2 }, TabBands())
        ToPicker()
        assert.equal(W().picker.rows[1], PickerArrowOn())
        W().picker.spells:Click()
        assert.equal(W().picker.rows[1], PickerArrowOn())
        Editor.Close()
        AllClear(template)
      end)
    end

    it("the card's art and its flat fallbacks (spec 033 T6)", function()
      Setup({ before = function()
        for _, atlas in ipairs({ CARD_ART, CARD_HOVER, CARD_SELECTED, CARD_ICON_FRAME }) do
          wow.knownAtlases[atlas] = true
        end
      end })
      local card = W().tabs[1]
      assert.same({ CARD_ART, CARD_SELECTED, CARD_HOVER, CARD_ICON_FRAME },
        { card.art:GetAtlas(), card.selected:GetAtlas(), card.band:GetAtlas(), card.iconFrame:GetAtlas() })
      Setup()
      card = W().tabs[1]
      assert.same({ 0, 0, 0, 0.5 }, card.art.colorTexture)
      assert.same({ 1, 1, 1, 0.12 }, card.selected.colorTexture)
      assert.is_nil(card.band:GetAtlas())
      assert.equal(0.15, card.band:GetAlpha()) -- the gray band
      assert.same({ 0, 0, 0, 0 }, card.iconFrame.colorTexture) -- no frame: nothing is drawn
    end)

    it("New Ring without the tertiary art is a flat cell with the same text; without the add icon, text only",
      function()
      Setup()
      local add = W().newRing
      assert.is_nil(add.stateArt:GetAtlas())
      assert.same({ 0, 0, 0, 0.5 }, add.stateArt.colorTexture)
      assert.is_false(add.add:IsShown())
      assert.equal("New Ring", add.label:GetText())
      Fire(add, "OnEnter")
      assert.same({ 0.15, 0.15, 0.15, 0.6 }, add.stateArt.colorTexture)
      Fire(add, "OnMouseDown")
      assert.same({ 0, 0, 0, 0.8 }, add.stateArt.colorTexture)
      Setup({ before = function() wow.knownAtlases[NEW_RING_ART.normal] = true end })
      assert.equal(NEW_RING_ART.normal, W().newRing.stateArt:GetAtlas())
      assert.is_false(W().newRing.add:IsShown()) -- the icon is missing: text only
    end)
  end)

  -----------------------------------------------------------------------------------------------
  -- Spec 024 T3: the slots' and panel buttons' looks, the old focus art removed, and the whole editor.
  -----------------------------------------------------------------------------------------------
  describe("slots and panel buttons (spec 024 T3)", function()
    local GLOW_COLOR = { 1, 0.82, 0, 0.35 } -- the slot glow's flat fallback
    local MOVED_STYLES = { "Gamepad", "Mkb" }
    local THREE = { ["1"] = { Item(111), Item(222), Item(333) } }

    local function Sorted(list)
      table.sort(list)
      return list
    end
    -- The slots whose glow shows, by number.
    local function Glows()
      local out = {}
      for n, slot in ipairs(W().slots) do
        if slot.focus:IsShown() then out[#out + 1] = n end
      end
      return out
    end
    -- The panel buttons whose highlight is locked, by number.
    local function Locks()
      local out = {}
      for i, button in ipairs(W().buttons) do
        if button.highlightLocked then out[#out + 1] = i end
      end
      return out
    end
    -- The lock calls each panel button has had: { lock, unlock } by number.
    local function LockCalls()
      local out = {}
      for i, button in ipairs(W().buttons) do
        out[i] = { button.lockHighlightCalls or 0, button.unlockHighlightCalls or 0 }
      end
      return out
    end
    -- The flat panel buttons whose band shows, by number.
    local function ButtonBands()
      local out = {}
      for i, button in ipairs(W().buttons) do
        if button.band and button.band:IsShown() then out[#out + 1] = i end
      end
      return out
    end
    -- How many textures on `slot` are a glow (the atlas or its flat color).
    local function GlowTextures(slot)
      local n = 0
      for _, texture in ipairs(slot.textures) do
        if texture:GetAtlas() == Editor.FOCUS_SLOT_ATLAS
            or (texture.colorTexture and table.concat(texture.colorTexture, ",") == table.concat(GLOW_COLOR, ",")) then
          n = n + 1
        end
      end
      return n
    end
    local function ToSlots() Press("PADDRIGHT") end
    -- From the ring list: slot 1, slot 5, the Style row, then button `n`.
    local function ToButton(n)
      Press("PADDRIGHT", "PADDDOWN", "PADDDOWN", "PADDDOWN") -- lands on Change Name
      for _ = BUTTON_AT[n], 2 do Press("PADDLEFT") end
      assert.equal("buttons", State().area)
      assert.equal(BUTTON_AT[n], State().button)
    end
    local function Level() return Frame():GetFrameLevel() end
    -- Every arrow, band, glow, hover, lock and movement in the editor is off (with the Style row's
    -- and list's pointers too).
    local function AllLooksClear(label)
      AllClear(label)
      for n, slot in ipairs(W().slots) do
        assert.is_false(slot.focus:IsShown(), label .. " slot " .. n)
        assert.is_nil(slot.hovered, label .. " slot " .. n)
        assert.is_nil(slot.focusLook, label .. " slot " .. n)
      end
      for i, button in ipairs(W().buttons) do
        assert.is_falsy(button.highlightLocked, label .. " button " .. i)
        assert.is_nil(button.focusLook, label .. " button " .. i)
        if button.band then assert.is_false(button.band:IsShown(), label .. " button " .. i) end
      end
      local style = W().style
      for _, arrow in ipairs({ style.pointer, style.control.list.pointer }) do
        assert.is_false(arrow:IsVisible(), label)
        assert.is_false(arrow.move:IsPlaying(), label)
      end
    end
    -- What the controller-mode look should be for the current state: the arrow's name in VisibleArrows
    -- and the region it points at (nil for the Style arrows, which keep their own places).
    local function Expected()
      local state = State()
      if Editor.IsRenaming() then return nil end
      local mode, area = state.mode, state.area
      if mode == "browse" and area == "tabs" then return "window", W().tabs[state.tab] end
      if mode == "move" or (mode == "browse" and area == "slots") then return "window", W().slots[state.slot].icon end
      if mode == "browse" and area == "buttons" then return "window", W().buttons[state.button] end
      if mode == "browse" and area == "style" then return "styleRow" end
      if mode == "styleList" then return "styleList" end
      if mode == "picker" then
        for _, row in ipairs(W().picker.rows) do
          if row:IsVisible() and row.rowIndex == state.row then return "picker", row end
        end
      end
      return nil
    end
    -- After a step: at most one arrow, moving exactly when visible; none with Gamepad UI off; in
    -- controller mode, on the right control, with at most one focus glow, lock and band.
    local function CheckLooks(on, label)
      local visible = VisibleArrows()
      assert.is_true(#visible <= 1, label)
      if not on then
        assert.same({}, visible, label)
        assert.same({}, Locks(), label)
        assert.same({}, ButtonBands(), label)
        return
      end
      local name, target = Expected()
      assert.same(name and { name } or {}, visible, label)
      if name == "window" then assert.equal(target, ArrowOn(), label) end
      if name == "picker" then assert.equal(target, PickerArrowOn(), label) end
      assert.is_true(#Glows() <= 1, label)
      assert.is_true(#Locks() <= 1, label)
      assert.is_true(#TabBands() <= 1, label)
    end

    describe("slots", function()
      for _, style in ipairs(MOVED_STYLES) do
        local on = style == "Gamepad"
        it("all 8, filled and empty: focused, hovered, both and neither: " .. style, function()
          Setup({ gamepad = on, contents = THREE })
          local slots = W().slots
          for n = 1, 8 do
            State().area, State().slot = "slots", n
            Editor.Refresh()
            local slot, other = slots[n], slots[n % 8 + 1]
            assert.equal(n <= 3, slot.icon:IsShown(), n) -- an empty slot hides its icon, not the slot
            assert.is_true(slot:IsVisible(), n)
            assert.equal(1, GlowTextures(slot), n)
            -- Focused only.
            assert.equal(on and slot.icon or nil, ArrowOn(), n)
            assert.same(on and { n } or {}, Glows(), n)
            if on then
              assert.same({ "LEFT", slot.icon, "LEFT", -29, 0 }, { W().arrow:GetPoint(1) })
              assert.equal(Level() + 4, W().arrow:GetFrameLevel(), n)
            end
            -- Another slot hovered: its glow shows in both modes; only the focused one has the arrow.
            Fire(other, "OnEnter")
            assert.same(Sorted(on and { n, n % 8 + 1 } or { n % 8 + 1 }), Glows(), n)
            assert.equal(on and slot.icon or nil, ArrowOn(), n)
            -- Hovering the focused slot too: still one glow on it (one texture).
            Fire(slot, "OnEnter")
            assert.same(Sorted({ n, n % 8 + 1 }), Glows(), n)
            assert.equal(1, GlowTextures(slot), n)
            -- Leaving the focused slot keeps its glow in controller mode only.
            Fire(slot, "OnLeave")
            assert.same(Sorted(on and { n, n % 8 + 1 } or { n % 8 + 1 }), Glows(), n)
            -- A redraw keeps the hover.
            Editor.Refresh()
            wow.FireEvent("BAG_UPDATE_DELAYED")
            wow.AdvanceTime(0)
            assert.is_true(other.focus:IsShown(), n)
            assert.is_true(other.hovered, n)
            Fire(other, "OnLeave")
            assert.same(on and { n } or {}, Glows(), n)
          end
        end)

        it("move mode: on the held slot, then on another: " .. style, function()
          Setup({ gamepad = on, contents = THREE })
          local slots = W().slots
          Press("PADDRIGHT", "PAD1")
          assert.equal("move", State().mode)
          -- The target is the held slot: the arrow and glow over the desaturated icon and pressed frame.
          assert.equal(on and slots[1].icon or nil, ArrowOn())
          assert.same(on and { 1 } or {}, Glows())
          assert.is_true(slots[1].down:IsShown())
          assert.is_true(slots[1].icon:IsDesaturated())
          Press("PADDRIGHT")
          assert.equal(2, State().slot)
          assert.equal(on and slots[2].icon or nil, ArrowOn())
          assert.same(on and { 2 } or {}, Glows())
          assert.is_true(slots[1].down:IsShown())
          assert.is_false(slots[2].down:IsShown())
          assert.is_true(slots[1].icon:IsDesaturated())
          assert.is_false(slots[2].icon:IsDesaturated())
          -- Hover on the held slot: the glow, never a second one.
          Fire(slots[1], "OnEnter")
          assert.same(on and { 1, 2 } or { 1 }, Glows())
          assert.equal(1, GlowTextures(slots[1]))
          Press("PAD2")
          assert.equal("browse", State().mode)
          assert.is_false(slots[1].down:IsShown())
          assert.is_false(slots[1].icon:IsDesaturated())
        end)
      end

      it("the slot's scripts are the old ones and the hover's: clicks, drags and drops still work", function()
        Setup({ contents = THREE })
        local slots = W().slots
        for _, name in ipairs({ "OnClick", "OnReceiveDrag", "OnDragStart", "OnDragStop", "OnEnter", "OnLeave",
            "OnHide" }) do
          assert.is_function(slots[1].scripts[name], name)
        end
        assert.is_nil(slots[1].scripts.OnMouseDown)
        assert.is_true(slots[1].dragButtons.LeftButton)
        assert.is_false(W().arrow:IsMouseEnabled())
        -- Clicks after OnEnter and OnLeave: pick up slot 3, drop on slot 1 (a swap).
        ToSlots()
        Fire(slots[3], "OnEnter")
        slots[3]:Click()
        assert.equal("move", State().mode)
        Fire(slots[3], "OnLeave")
        Fire(slots[1], "OnEnter")
        slots[1]:Click()
        assert.same({ 333, 222, 111 }, SavedIDs(1))
        assert.equal("browse", State().mode)
        -- A drop on a hovered, focused empty slot adds at the end.
        State().slot = 6
        Editor.Refresh()
        Fire(slots[6], "OnEnter")
        assert.equal(slots[6].icon, ArrowOn())
        wow.SetCursor("spell", 1, "spell", 7)
        assert.is_true(wow.ReceiveDrag(slots[6]))
        assert.same({ 333, 222, 111, 7 }, SavedIDs(1))
        Fire(slots[6], "OnLeave")
        -- A slice drag from a hovered slot onto another: a swap.
        wow.AdvanceTime(0.5)
        wow.SetMouseButtonDown("LeftButton", true)
        Fire(slots[1], "OnEnter")
        assert.is_true(wow.DragStart(slots[1]))
        assert.is_true(ns.RingEditorDrag.IsDraggingSlice())
        Fire(slots[1], "OnLeave")
        Fire(slots[2], "OnEnter")
        wow.SetMouseOver(slots[2], Frame())
        wow.DragStop(slots[1])
        wow.SetMouseButtonDown("LeftButton", false)
        assert.same({ 222, 333, 111, 7 }, SavedIDs(1))
        assert.is_false(ns.RingEditorDrag.IsDraggingSlice())
        assert.same({ 2 }, Glows()) -- the focus followed the slice to slot 2, which is also hovered
      end)

      it("a slot hidden with no ring selected loses its hover and glow, with no OnLeave or OnHide", function()
        Setup({ ids = { "1" } })
        local slots = W().slots
        ToSlots()
        Fire(slots[4], "OnEnter")
        for _, slot in ipairs(slots) do slot.scripts.OnHide = nil end
        assert.is_true(ns.Rings.Delete("1"))
        assert.is_false(slots[4]:IsShown())
        assert.is_nil(slots[4].hovered)
        assert.same({}, Glows())
        assert.is_nil(slots[1].focusLook)
      end)

      it("the Add picker keeps the slots shown, and its target slot has the glow with or without Gamepad UI",
        function()
        for _, on in ipairs({ true, false }) do
          Setup({ gamepad = on })
          ToSlots()
          Press("PADDRIGHT", "PAD1") -- slot 2 is empty: the Add slice picker
          assert.equal("picker", State().mode)
          for _, slot in ipairs(W().slots) do assert.is_true(slot:IsShown()) end
          assert.same({ 2 }, Glows())
          assert.is_true(W().slots[2].targeted)
          Press("PAD2")
          assert.equal("browse", State().mode)
          assert.is_nil(W().slots[2].targeted)
          assert.same(on and { 2 } or {}, Glows())
          Editor.Close()
        end
      end)

      it("the glow keeps its art, blend, place and flat fallback", function()
        Setup({ before = function() wow.knownAtlases[Editor.FOCUS_SLOT_ATLAS] = true end })
        local slot = W().slots[1]
        assert.equal(Editor.FOCUS_SLOT_ATLAS, slot.focus:GetAtlas())
        assert.equal("ADD", slot.focus.blendMode)
        assert.equal("OVERLAY", slot.focus.layer)
        assert.same({ "TOPLEFT", slot.icon, "TOPLEFT", -2, 2 }, slot.focus.points[1])
        assert.same({ "BOTTOMRIGHT", slot.icon, "BOTTOMRIGHT", 2, -2 }, slot.focus.points[2])
        Setup()
        assert.is_nil(W().slots[1].focus:GetAtlas())
        assert.same(GLOW_COLOR, W().slots[1].focus.colorTexture)
      end)
    end)

    describe("panel buttons", function()
      for _, style in ipairs(MOVED_STYLES) do
        local on = style == "Gamepad"
        it("focused and unfocused, each of the three, and a redraw makes no lock call: " .. style, function()
          Setup({ gamepad = on })
          local buttons = W().buttons
          ToButton(2) -- Delete, the first in focus order
          for i = 1, 3 do
            if i > 1 then Press("PADDRIGHT") end
            assert.equal(on and buttons[i] or nil, ArrowOn(), i)
            assert.same(on and { i } or {}, Locks(), i)
            if on then
              assert.same({ "LEFT", buttons[i], "LEFT", -22, 0 }, { W().arrow:GetPoint(1) })
              assert.equal(506, W().arrow:GetFrameLevel(), i)
            end
            local before = LockCalls()
            Editor.Refresh()
            wow.FireEvent("BAG_UPDATE_DELAYED")
            wow.AdvanceTime(0)
            assert.same(before, LockCalls(), i)
          end
          if on then
            -- Every lock was undone but the last button's, which is still locked.
            for i, calls in ipairs(LockCalls()) do assert.equal(i == 3 and 1 or 0, calls[1] - calls[2], i) end
          else
            assert.same({ { 0, 0 }, { 0, 0 }, { 0, 0 } }, LockCalls())
          end
          -- Nothing ran the template's mouse scripts, and they're still the template's.
          for i, button in ipairs(buttons) do
            assert.is_nil(button.templateEnters, i)
            assert.is_nil(button.templateLeaves, i)
            assert.is_function(button.scripts.OnEnter, i)
            button.scripts.OnEnter(button)
            assert.equal(1, button.templateEnters, i)
          end
        end)

        it("Clear ring turning off and on while focused: " .. style, function()
          Setup({ gamepad = on })
          local clear = W().buttons[2]
          ToButton(1)
          assert.is_true(clear:IsEnabled())
          assert.same(on and { 2 } or {}, Locks())
          Run("ring 1 clear")
          wow.AdvanceTime(0)
          Editor.Refresh()
          assert.equal("buttons", State().area)
          assert.is_false(clear:IsEnabled())
          assert.equal(on and clear or nil, ArrowOn()) -- disabled: only the arrow
          assert.same({}, Locks())
          assert.same({ on and 1 or 0, on and 1 or 0 }, LockCalls()[2])
          Run("ring 1 add 111")
          wow.AdvanceTime(0)
          Editor.Refresh()
          assert.is_true(clear:IsEnabled())
          assert.same(on and { 2 } or {}, Locks())
          assert.same({ on and 2 or 0, on and 1 or 0 }, LockCalls()[2])
          assert.equal("Interface\\Buttons\\UI-Panel-Button-Up", clear.Left:GetTexture()) -- its own look
        end)
      end

      it("an unfocused, hovered button never gets an extra UnlockHighlight", function()
        Setup()
        local buttons = W().buttons
        ToButton(1)
        buttons[1].scripts.OnEnter(buttons[1]) -- the mouse over Delete (its template's own script)
        for _ = 1, 3 do
          Editor.Refresh()
          wow.FireEvent("BAG_UPDATE_DELAYED")
          wow.AdvanceTime(0)
        end
        Press("PADDRIGHT", "PADDLEFT")
        assert.same({ 0, 0 }, LockCalls()[1])
        assert.is_nil(buttons[1].highlightLocked)
        buttons[1].scripts.OnLeave(buttons[1])
        assert.same({ 0, 0 }, LockCalls()[1])
      end)

      it("moving the focus, opening a panel or picker and closing the editor unlock it", function()
        Setup()
        local buttons = W().buttons
        ToButton(2)
        Press("PADDLEFT") -- Delete to the ring list
        assert.equal("tabs", State().area)
        assert.same({}, Locks())
        assert.same({ 1, 1 }, LockCalls()[1])
        local opens = {
          { 1, "confirm", function() return State().mode == "confirm" end },
          { 2, "confirm", function() return State().mode == "confirm" end },
          { 3, "rename", function() return Editor.IsRenaming() end },
        }
        for _, case in ipairs(opens) do
          local i, label, IsOpen = case[1], case[2], case[3]
          Editor.Close()
          assert.is_true(Editor.Open())
          ToButton(i)
          assert.same({ BUTTON_AT[i] }, Locks(), label)
          Press("PAD1")
          assert.is_true(IsOpen(), label)
          assert.same({}, Locks(), label)
          assert.is_true(buttons[BUTTON_AT[i]]:IsShown(), label) -- behind the dim
          assert.is_nil(ArrowOn(), label)
          Editor.Refresh()
          assert.same({}, Locks(), label)
        end
        -- Up to slot 5 (empty), then the Add slice picker: unlocked on the move, nothing locked after.
        Editor.Close()
        assert.is_true(Editor.Open())
        ToButton(3)
        local calls = buttons[3].unlockHighlightCalls
        Press("PADDUP", "PADDUP")
        assert.same({ "slots", 5 }, { State().area, State().slot })
        assert.same({}, Locks())
        assert.equal(calls + 1, buttons[3].unlockHighlightCalls)
        Press("PAD1")
        assert.equal("picker", State().mode)
        assert.same({}, Locks())
        assert.equal(calls + 1, buttons[3].unlockHighlightCalls)
        -- Closing the editor while a button is focused unlocks it.
        Press("PAD2")
        Editor.Close()
        assert.is_true(Editor.Open())
        ToButton(3)
        assert.same({ 3 }, Locks())
        Editor.Close()
        assert.same({}, Locks())
        assert.is_false(buttons[3].highlightLocked)
      end)

      it("the flat buttons (template missing): the band for the lock, under the label: both modes", function()
        for _, style in ipairs(MOVED_STYLES) do
          local on = style == "Gamepad"
          Setup({ gamepad = on, ids = { "1", "Food" }, before = function()
            wow.missingTemplates.UIPanelButtonTemplate = true
          end })
          local buttons = W().buttons
          for i, button in ipairs(buttons) do
            assert.is_false(button.templated, i)
            assert.is_nil(button.focus, i)
            assert.equal("BACKGROUND", button.band.layer, i)
            assert.equal(1, button.band.sublevel, i)
            assert.equal("BACKGROUND", button.bg.layer, i)
            assert.equal("ARTWORK", button.label.layer, i)
            assert.equal(button, button.band.allPoints, i)
          end
          ToButton(1)
          assert.equal(on and buttons[2] or nil, ArrowOn(), style)
          assert.same(on and { 2 } or {}, ButtonBands(), style)
          Press("PADDRIGHT")
          assert.same(on and { 3 } or {}, ButtonBands(), style)
          -- Disabled Clear (the empty ring Food): only the arrow.
          Press("PADRSHOULDER", "PADDLEFT")
          assert.equal(2, State().selected)
          assert.equal(2, State().button)
          assert.is_false(buttons[2]:IsEnabled())
          assert.equal(on and buttons[2] or nil, ArrowOn(), style)
          assert.same({}, ButtonBands(), style)
          assert.same({ { 0, 0 }, { 0, 0 }, { 0, 0 } }, LockCalls())
          -- Clicks still work.
          buttons[1]:Click()
          assert.equal("confirm", State().mode)
          assert.same({}, ButtonBands())
          W().confirm.cancel:Click()
          assert.equal("browse", State().mode)
          Editor.Close()
          AllLooksClear(style)
        end
      end)
    end)

    describe("other controls", function()
      for _, missing in ipairs({ false, true }) do
        it("Confirm, Cancel and the picker tabs have no focus art, arrow or lock"
            .. (missing and " (templates missing)" or ""), function()
          Setup({ before = function()
            if missing then
              wow.missingTemplates.UIPanelButtonTemplate = true
            else
              for _, atlas in ipairs({ "common-sidetab", "common-sidetab-selected", "common-sidetab-hover",
                  "common-sidetab-mask" }) do
                wow.knownAtlases[atlas] = true
              end
            end
          end })
          local confirm, picker = W().confirm, W().picker
          local others = { confirm.ok, confirm.cancel, picker.cancel }
          for _, tab in ipairs(picker.tabs) do others[#others + 1] = tab end
          local function NoFocusArt(label)
            for i, control in ipairs(others) do
              assert.is_nil(control.focus, label .. " " .. i)
              assert.is_nil(control.band, label .. " " .. i)
              assert.is_nil(control.focusLook, label .. " " .. i)
              assert.is_nil(control.lockHighlightCalls, label .. " " .. i)
              assert.is_nil(control.unlockHighlightCalls, label .. " " .. i)
              assert.is_nil(control.templateEnters, label .. " " .. i)
              assert.not_equal(control, select(2, W().arrow:GetPoint(1)), label .. " " .. i)
              assert.not_equal(control, select(2, W().pickerArrow:GetPoint(1)), label .. " " .. i)
            end
          end
          NoFocusArt("open")
          -- The picker tabs show their open one through `selectedTexture`, with or without the art.
          for _, tab in ipairs(picker.tabs) do assert.is_table(tab.selectedTexture) end
          -- Confirm and Cancel: shown, with their clicks.
          ToButton(2)
          Press("PAD1")
          assert.is_true(confirm.ok:IsVisible())
          assert.is_nil(ArrowOn())
          NoFocusArt("confirm")
          confirm.cancel:Click()
          assert.equal("browse", State().mode)
          -- Cancel and the tabs in the Add slice picker, with their clicks.
          Press("PADDLEFT") -- Delete ring to the ring list
          assert.equal("tabs", State().area)
          ToPicker()
          assert.is_true(picker.cancel:IsVisible())
          picker.spells:Click()
          assert.equal("spells", State().pickerTab)
          assert.is_true(picker.spells.selectedTexture:IsShown())
          NoFocusArt("picker")
          picker.cancel:Click()
          assert.equal("browse", State().mode)
          NoFocusArt("cancel")
        end)
      end
    end)

    describe("position, level and mouse", function()
      local function Snapshot()
        local out = {}
        local function Add(region, key)
          out[key] = { level = region:GetFrameLevel(), points = region.points and #region.points or 0,
            size = { region:GetSize() } }
          for i, point in ipairs(region.points or {}) do
            out[key][i] = { point[1], point[2], point[3], point[4], point[5] }
          end
        end
        for n, slot in ipairs(W().slots) do Add(slot, "slot" .. n) end
        for i, button in ipairs(W().buttons) do Add(button, "button" .. i) end
        Add(W().buttons[2].cover, "cover")
        Add(W().popup, "popup")
        Add(W().dim, "dim")
        Add(W().style.control.list, "styleList")
        Add(Frame().NineSlice, "border")
        return out
      end

      it("from a ring row to a slot, a button and back: the level, and above and below the right frames",
        function()
        Setup()
        local before = Snapshot()
        local arrow = W().arrow
        assert.equal(506, arrow:GetFrameLevel())
        ToSlots()
        assert.equal(Level() + 4, arrow:GetFrameLevel())
        Press("PADDDOWN", "PADDDOWN", "PADDDOWN")
        assert.equal(W().buttons[3], ArrowOn())
        assert.equal(506, arrow:GetFrameLevel())
        Press("PADDLEFT")
        local buttons, clear = W().buttons, W().buttons[2]
        -- Above the buttons, Clear ring's cover, the border and the glow.
        assert.is_true(arrow:GetFrameLevel() > clear:GetFrameLevel())
        assert.is_true(arrow:GetFrameLevel() > clear.cover:GetFrameLevel())
        for _, button in ipairs(buttons) do assert.is_true(arrow:GetFrameLevel() > button:GetFrameLevel()) end
        assert.is_true(arrow:GetFrameLevel() > Frame().NineSlice:GetFrameLevel())
        assert.is_true(arrow:GetFrameLevel() > Frame().glow:GetFrameLevel())
        assert.is_false(arrow:IsMouseEnabled())
        Press("PADDLEFT", "PADDLEFT")
        assert.equal("tabs", State().area)
        assert.equal(506, arrow:GetFrameLevel())
        Press("PADDRIGHT")
        assert.equal(Level() + 4, arrow:GetFrameLevel())
        assert.same(before, Snapshot()) -- nothing else moved or changed level
      end)

      it("no arrow shows while the confirm panel, the rename box or the Style list is open", function()
        Setup()
        ToButton(2) -- Delete: the arrow is under the popup's level
        assert.equal(W().buttons[1], ArrowOn())
        assert.is_true(W().arrow:GetFrameLevel() < W().popup:GetFrameLevel())
        W().buttons[1]:Click()
        assert.equal("confirm", State().mode)
        assert.is_nil(ArrowOn())
        W().confirm.cancel:Click()
        assert.equal(W().buttons[1], ArrowOn())
        Press("PADDRIGHT", "PADDRIGHT")
        assert.equal(W().buttons[3], ArrowOn())
        Press("PAD1")
        assert.is_true(Editor.IsRenaming())
        assert.is_nil(ArrowOn())
        Press("PAD2")
        assert.is_false(Editor.IsRenaming())
        W().style.box:Click()
        assert.equal("styleList", State().mode)
        assert.is_nil(ArrowOn())
      end)

      it("clicks on the controls the arrow overlaps, and on both kinds of cover, still work", function()
        Setup({ ids = { "1", "Food" } })
        local buttons = W().buttons
        ToButton(3) -- the arrow overlaps the end of Clear ring
        buttons[1]:Click()
        assert.equal("confirm", State().mode)
        W().confirm.cancel:Click()
        -- A slot under the arrow's place: slot 2 is right of slot 1's arrow.
        State().area, State().slot = "slots", 2
        Editor.Refresh()
        W().slots[1]:Click() -- picks up slot 1
        assert.equal("move", State().mode)
        Press("PAD2")
        -- The disabled Clear ring's cover and the Style row's disabled arrow's cover close the list.
        Press("PADRSHOULDER")
        assert.is_false(buttons[2]:IsEnabled())
        for _, Cover in ipairs({ function() return buttons[2].cover end,
            function() return W().style.control.back.cover end }) do
          W().style.box:Click()
          assert.equal("styleList", State().mode)
          local cover = Cover()
          assert.is_true(cover:IsVisible())
          cover:Click()
          assert.equal("browse", State().mode)
        end
      end)
    end)

    describe("the whole editor", function()
      for _, style in ipairs(MOVED_STYLES) do
        local on = style == "Gamepad"
        it("every area, picker tab, move mode, panel, the rename box and Style list: " .. style,
          function()
          Setup({ gamepad = on, contents = { ["1"] = { Item(111), Item(222) } } })
          local seen = {}
          local counts = {}
          local arrows = { W().arrow, W().pickerArrow, W().style.pointer, W().style.control.list.pointer }
          for i, arrow in ipairs(arrows) do counts[i] = CountMoves(arrow) end
          local function Step(label)
            local mode = Editor.IsRenaming() and "rename" or State().mode
            seen[mode == "browse" and State().area or mode] = true
            CheckLooks(on, label)
            -- A redraw with the same focus restarts nothing: no Play on any arrow, and no Stop on the
            -- visible one (a hidden one may be stopped again, which changes nothing).
            local before = {}
            for i, count in ipairs(counts) do before[i] = { count.play, count.stop } end
            Editor.Refresh()
            for i, count in ipairs(counts) do
              assert.equal(before[i][1], count.play, label)
              if arrows[i]:IsVisible() then assert.equal(before[i][2], count.stop, label) end
            end
            CheckLooks(on, label .. " (redraw)")
            -- Changing the mode adds or removes every look without moving the focus.
            local focus = { State().mode, State().area, State().tab, State().slot, State().button }
            wow.SetInputStyle(on and "Mkb" or "Gamepad")
            Editor.Refresh()
            CheckLooks(not on, label .. " (other mode)")
            wow.SetInputStyle(style)
            Editor.Refresh()
            CheckLooks(on, label .. " (back)")
            assert.same(focus, { State().mode, State().area, State().tab, State().slot, State().button }, label)
          end
          local steps = {
            "PADDDOWN", "PADDUP", "PADDRIGHT", "PADDRIGHT", "PADDLEFT", -- ring list, slots 1 and 2
            "PAD1", "PADDRIGHT", "PADDRIGHT", "PAD2", -- move mode (held 1, target 3), cancelled
            "PADDRIGHT", "PADDRIGHT", "PAD1", -- slot 3 is empty: the Add slice picker
            "PADDDOWN", "PADRSHOULDER", "PADRSHOULDER", "PADRSHOULDER", "PADRSHOULDER", "PADRSHOULDER",
            "PADLSHOULDER", "PAD2", -- every tab, then back to slot 3
            "PADDDOWN", "PADDDOWN", "PAD1", "PADDDOWN", "PAD2", -- slot 7, the Style row and its list
            "PADDDOWN", "PAD1", "PAD2", -- button 3: the rename box
            "PADDLEFT", "PAD1", "PAD2", -- Delete ring's confirm
            "PADDLEFT", "PAD1", "PAD2", -- Clear ring's confirm
            "PADDLEFT", -- back to the ring list
          }
          Step("open")
          for i, key in ipairs(steps) do
            Press(key)
            Step(i .. " " .. key)
          end
          assert.equal("tabs", State().area)
          for _, want in ipairs({ "tabs", "slots", "style", "buttons", "move", "picker", "styleList", "confirm",
              "rename" }) do
            assert.is_true(seen[want], want)
          end
          Editor.Close()
          AllLooksClear(style)
        end)
      end
    end)

    describe("closing and reopening", function()
      local function CloseWithB()
        for _ = 1, 6 do
          if not Editor.IsShown() then return end
          Press("PAD2")
        end
      end
      local CLOSES = {
        B = CloseWithB,
        Escape = function()
          for _, name in ipairs(UISpecialFrames) do
            if _G[name] and _G[name]:IsShown() then _G[name]:Hide() end
          end
        end,
        ["the close button"] = function() Frame().closeButton:Click() end,
        combat = function() EnterCombat() end,
        ["a loading screen"] = function() wow.FireEvent("LOADING_SCREEN_ENABLED") end,
      }
      local WHERE = {
        slots = function() Press("PADDRIGHT", "PADDRIGHT") end,
        buttons = function() ToButton(2) end,
        move = function() Press("PADDRIGHT", "PAD1", "PADDRIGHT") end,
        style = function() Press("PADDRIGHT", "PADDDOWN", "PADDDOWN") end,
        rename = function() ToButton(3); Press("PAD1") end,
      }
      for label, Close in pairs(CLOSES) do
        for where, Go in pairs(WHERE) do
          for _, style in ipairs(MOVED_STYLES) do
            for _, scripts in ipairs({ true, false }) do
              it(label .. " from " .. where .. " (" .. style .. ") with a slot hovered leaves nothing behind"
                  .. (scripts and "" or " (no child OnHide or OnLeave)"), function()
                Setup({ gamepad = style == "Gamepad", contents = THREE })
                Go()
                local slots = W().slots
                if slots[4]:IsShown() then Fire(slots[4], "OnEnter") end
                if not scripts then
                  for _, slot in ipairs(slots) do slot.scripts.OnHide, slot.scripts.OnLeave = nil, nil end
                  for _, rows in ipairs({ W().tabs, W().picker.rows }) do
                    for _, row in ipairs(rows) do row.scripts.OnHide, row.scripts.OnLeave = nil, nil end
                  end
                  W().picker.scripts.OnHide = nil
                  for _, arrow in ipairs({ W().arrow, W().pickerArrow, W().style.pointer,
                      W().style.control.list.pointer }) do
                    arrow.scripts.OnHide = nil
                  end
                end
                Close()
                assert.is_false(Editor.IsShown(), label)
                AllLooksClear(label)
                assert.same({}, wow.blocked)
                assert.same({}, wow.errors)
                LeaveCombat()
                assert.is_true(Editor.Open())
                CheckLooks(style == "Gamepad", "reopened")
                assert.same(style == "Gamepad" and { 1 } or {}, TabBands())
                assert.same({}, Glows())
                assert.same({}, Locks())
                for _, slot in ipairs(slots) do assert.is_nil(slot.hovered) end
              end)
            end
          end
        end
      end

      it("Alt-Z on a focused slot: hidden, then back with no redraw", function()
        Setup()
        Press("PADDRIGHT")
        Fire(W().slots[3], "OnEnter")
        UIParent:Hide()
        AllLooksClear("Alt-Z")
        UIParent:Show()
        assert.equal(W().slots[1].icon, ArrowOn())
        assert.same({ 1 }, Glows())
        assert.is_nil(W().slots[3].hovered)
      end)

      it("Alt-Z on a focused button: unlocked, then locked again with no redraw", function()
        Setup()
        ToButton(2)
        UIParent:Hide()
        AllLooksClear("Alt-Z")
        assert.same({ 1, 1 }, LockCalls()[1])
        UIParent:Show()
        assert.equal(W().buttons[1], ArrowOn())
        assert.same({ 1 }, Locks())
        assert.same({ 2, 1 }, LockCalls()[1])
      end)

      it("Alt-Z after a button press opened a panel: no look comes back on the hidden button", function()
        for _, i in ipairs({ 2, 3 }) do
          Setup()
          ToButton(i)
          Press("PAD1")
          UIParent:Hide()
          AllLooksClear("Alt-Z " .. i)
          UIParent:Show()
          -- The popup is closed, and the focus kept on the button comes back with its look.
          assert.is_false(W().popup:IsShown(), i)
          assert.equal(W().buttons[BUTTON_AT[i]], ArrowOn(), i)
          assert.same({ BUTTON_AT[i] }, Locks(), i)
          AtMostOneArrow(i)
        end
      end)

      it("Alt-Z on the Style row brings its own arrow back, and only it", function()
        Setup()
        Press("PADDRIGHT", "PADDDOWN", "PADDDOWN")
        assert.same({ "styleRow" }, VisibleArrows())
        UIParent:Hide()
        AllLooksClear("Alt-Z")
        UIParent:Show()
        assert.same({ "styleRow" }, VisibleArrows())
      end)

      it("an error while leaving the mode on hide still stops the Style row's arrow (L-1)", function()
        Setup()
        Press("PADDRIGHT", "PADDDOWN", "PADDDOWN")
        assert.same({ "styleRow" }, VisibleArrows())
        W().style.pointer.scripts.OnHide = nil
        local real = ns.RingEditorInternal.CloseStyleList
        ns.RingEditorInternal.CloseStyleList = function() error("boom", 0) end
        local ok = pcall(Editor.Close)
        ns.RingEditorInternal.CloseStyleList = real
        assert.is_false(ok)
        AllLooksClear("error")
      end)
    end)

    describe("missing art and templates (AC13)", function()
      local ART = { band = BAND_ATLAS, white = ARROW_ATLAS, gold = ARROW_GOLD_ATLAS,
        glow = "UI-HUD-ActionBar-IconFrame-Mouseover" }
      local TEMPLATES = { "ButtonFrameTemplate", "InsetFrameTemplate", "UIPanelButtonTemplate", "InputBoxTemplate",
        "PanelTopTabButtonTemplate" }
      local cases = {}
      for name in pairs(ART) do cases[#cases + 1] = { art = { name } } end
      cases[#cases + 1] = { art = { "band", "white", "gold", "glow" } }
      for _, template in ipairs(TEMPLATES) do cases[#cases + 1] = { templates = { template } } end
      cases[#cases + 1] = { templates = TEMPLATES }
      cases[#cases + 1] = { art = { "band", "white", "gold", "glow" }, templates = TEMPLATES, noTexture = true }
      cases[#cases + 1] = { noTexture = true }
      for _, case in ipairs(cases) do
        local label = "missing: " .. table.concat(case.art or {}, ", ") .. " "
          .. table.concat(case.templates or {}, ", ")
          .. (case.noTexture and " C_Texture" or "")
        it(label, function()
          Setup({ before = function()
            for _, atlas in pairs(ART) do wow.knownAtlases[atlas] = true end
            for _, name in ipairs(case.art or {}) do wow.knownAtlases[ART[name]] = nil end
            for _, template in ipairs(case.templates or {}) do wow.missingTemplates[template] = true end
            if case.noTexture then _G.C_Texture = nil end
            _G.GAMEPAD_SMARTNAV_CURSOR_COLOR = { GetRGB = function() return 1, 1, 0 end } -- made up
          end })
          local gone = {}
          for _, name in ipairs(case.art or {}) do gone[name] = true end
          local atlases = not case.noTexture
          -- The slot glow: its atlas or the flat gold.
          ToSlots()
          local slot = W().slots[1]
          assert.equal(slot.icon, ArrowOn())
          assert.is_true(slot.focus:IsShown())
          if atlases and not gone.glow then
            assert.equal(Editor.FOCUS_SLOT_ATLAS, slot.focus:GetAtlas())
          else
            assert.same(GLOW_COLOR, slot.focus.colorTexture)
          end
          -- The red buttons: the lock, or the flat band.
          Press("PADDDOWN", "PADDDOWN", "PADDDOWN")
          local button = W().buttons[3]
          assert.equal(button, ArrowOn())
          if button.templated then
            assert.same({ 3 }, Locks())
          else
            assert.same({ 3 }, ButtonBands())
            assert.equal((atlases and not gone.band) and BAND_ATLAS or nil, button.band:GetAtlas())
          end
          -- Every area: the picker, the confirm panel, the rename box, the Style list.
          Press("PADDLEFT", "PAD1", "PAD2", "PADDRIGHT", "PAD1")
          assert.is_true(Editor.IsRenaming())
          Press("PAD2", "PADDUP", "PAD1", "PAD2", "PADDUP", "PADDRIGHT", "PAD1")
          assert.equal("picker", State().mode)
          assert.is_not_nil(PickerArrowOn())
          Press("PADRSHOULDER", "PAD2")
          AtMostOneArrow(label)
          Editor.Close()
          AllLooksClear(label)
        end)
      end
    end)
  end)
end)

-- Spec 042 AC9: a macro slice's slot when its macro is gone. Slots are reused, so nothing may stay behind.
describe("RingEditor macro slots (spec 042)", function()
  local HEAL = { kind = "macro", id = "account:Heal" }

  local function Look(n)
    local slot = W().slots[n]
    return { slot.name:GetText(), slot.icon:GetTexture(), slot.icon:IsDesaturated(), slot.icon.vertexColor[1],
      slot.name:GetFontObject() }
  end
  local function Normal(name, icon) return { name, icon, false, 1, "GameFontHighlightSmall" } end
  local MISSING = { "Heal", "Interface\\Icons\\INV_Misc_QuestionMark", true, 0.5, "GameFontDisableSmall" }

  local function SetMacros(list)
    wow.macros.account = list
    wow.FireEvent("UPDATE_MACROS")
    wow.AdvanceTime(0)
  end
  local function Heal(body, icon) return { name = "Heal", icon = icon or 51, body = body or "/cast Heal" } end

  before_each(function()
    Init({ "1", "2" }, { ["1"] = { HEAL, Item(111) }, ["2"] = { Item(222) } })
    wow.InstallMacros()
    wow.macros.account = { Heal() }
    wow.InstallGamepadUI()
    assert.is_true(Editor.Open())
  end)

  it("a deleted, renamed or ring-opening macro is gray and dark with a gray name, and comes back", function()
    assert.same(Normal("Heal", 51), Look(1))
    local renamed = Heal()
    renamed.name = "Mend"
    for _, list in ipairs({ {}, { renamed }, { Heal("/click SofaboundRing2") } }) do
      SetMacros(list)
      assert.same(MISSING, Look(1))
      assert.is_true(W().slots[1].icon:IsShown())
      assert.is_false(W().slots[1].empty:IsShown())
      assert.same(Normal("Conjured Bread", 1001), Look(2))
      SetMacros({ Heal() })
      assert.same(Normal("Heal", 51), Look(1))
    end
  end)

  it("leaves nothing on the slot when it shows another slice or is empty", function()
    SetMacros({})
    assert.same(MISSING, Look(1))
    W().tabs[2]:Click()
    assert.same(Normal("Healing Potion", 1002), Look(1))
    W().tabs[1]:Click()
    assert.same(MISSING, Look(1))
    table.remove(Saved(1).slices, 1)
    table.remove(Saved(1).slices, 1)
    Editor.Refresh()
    local slot = W().slots[1]
    assert.is_true(slot.empty:IsShown())
    assert.is_false(slot.icon:IsShown())
    assert.is_false(slot.icon:IsDesaturated())
    assert.equal(1, slot.icon.vertexColor[1])
    assert.equal("GameFontHighlightSmall", slot.name:GetFontObject())
  end)

  it("held and missing at once stays gray, and stays gray once let go", function()
    SetMacros({})
    Press("PADDRIGHT", "PAD1")
    assert.equal("move", State().mode)
    assert.same(MISSING, Look(1))
    assert.is_true(W().slots[1].down:IsShown())
    Press("PAD2")
    assert.same(MISSING, Look(1))
    assert.is_false(W().slots[1].down:IsShown())
  end)

  it("a working macro whose own icon is the question mark looks normal", function()
    SetMacros({ Heal(nil, QUESTION_MARK_ICON) })
    assert.same(Normal("Heal", QUESTION_MARK_ICON), Look(1))
  end)
end)
