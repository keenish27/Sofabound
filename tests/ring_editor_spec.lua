-- The ring editor window (spec 011 T7): open/close, tabs, slots, focus, bindings, footer.
local wow = require("tests.wow_stubs")

local COMBAT = "Can't change rings in combat."
local OFF = "Controller item rings are turned off. Turn them on in /sofa settings."
local QUESTION_MARK_ICON = 134400
-- Spec 024: the gray band and the focus arrow's white and gold art (ChoiceBox.lua).
local BAND_ATLAS = "common-dropdown-customize-mouseover"
local ARROW_ATLAS, ARROW_GOLD_ATLAS = "gamepad-largecursor-white", "gamepad-largecursor"

local function Copy(value)
  if type(value) ~= "table" then return value end
  local copy = {}
  for k, v in pairs(value) do copy[k] = Copy(v) end
  return copy
end

local function Item(id) return { kind = "item", id = id } end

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

-- Spec 032: `text` is the one red line (AddExternalErrorMessage) and isn't in chat.
local function AssertRed(text)
  assert.equal(1, #wow.uiErrors)
  assert.same({ text = text, r = 1, g = 0.125, b = 0.125, a = 1, external = true }, wow.uiErrors[1])
  assert.equal(0, ChatCount(text))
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
    -- Spec 016 T2 and spec 023 T2: RingBarActions.lua, then RingFlyoutButton.lua, sit between
    -- Rings.lua and RingPicker.lua (spec 026 T1: after RingFlick.lua, which follows Rings.lua).
    assert.equal(pos["Rings.lua"] + 1, pos["RingFlick.lua"])
    assert.equal(pos["RingFlick.lua"] + 1, pos["RingBarActions.lua"])
    assert.equal(pos["RingBarActions.lua"] + 1, pos["RingFlyoutButton.lua"])
    assert.equal(pos["RingFlyoutButton.lua"] + 1, pos["RingPicker.lua"])
    -- Spec 016 T4: RingBarPicker.lua sits between RingPicker.lua and RingEditor.lua.
    assert.equal(pos["RingPicker.lua"] + 1, pos["RingBarPicker.lua"])
    -- Spec 033 T2: the shared art and tooltip helpers come just before RingEditor.lua.
    assert.equal(pos["RingBarPicker.lua"] + 1, pos["RingEditorArt.lua"])
    assert.equal(pos["RingEditorArt.lua"] + 1, pos["RingEditorTooltip.lua"])
    assert.equal(pos["RingEditorTooltip.lua"] + 1, pos["RingEditor.lua"])
    -- Spec 017 T1: the Add slice picker's file follows RingEditor.lua.
    assert.equal(pos["RingEditor.lua"] + 1, pos["RingEditorAddPicker.lua"])
    -- Spec 033 T2: then the Place panel, and the placing code that shows it.
    assert.equal(pos["RingEditorAddPicker.lua"] + 1, pos["RingEditorPlacePanel.lua"])
    assert.equal(pos["RingEditorPlacePanel.lua"] + 1, pos["RingEditorPlace.lua"])
    -- Spec 018 T1: the mouse drag and drop file follows the pickers.
    assert.equal(pos["RingEditorPlace.lua"] + 1, pos["RingEditorDrag.lua"])
    -- Spec 023 T4: the Style row's file follows the drag file.
    assert.equal(pos["RingEditorDrag.lua"] + 1, pos["RingEditorStyle.lua"])
    assert.equal(pos["RingEditorStyle.lua"] + 1, pos["Settings.lua"])
    for _, file in ipairs({ "RingEditorAddPicker.lua", "RingEditorPlace.lua", "RingEditorDrag.lua",
        "RingEditorStyle.lua", "RingEditorArt.lua", "RingEditorTooltip.lua", "RingEditorPlacePanel.lua" }) do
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

    it("AC17: in combat an empty ring's tap prints the message and opens nothing", function()
      Init({ "1", "Food" }, { ["1"] = { Item(111) } })
      EnterCombat()
      wow.RunClickCommand("SofaboundRingFood")
      assert.is_false(Editor.IsShown())
      assert.equal(1, ChatCount("Ring Food is empty. Add items with /sofa rings."))
      assert.same({}, wow.blocked)
    end)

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
    it("shows only the Add ring tab and the hint", function()
      Init({})
      Editor.Open()
      assert.same({ "Add ring" }, ShownTabs())
      assert.is_true(Shown(W().hint))
      assert.equal("Add a ring to get started.", W().hint:GetText())
      for _, slot in ipairs(W().slots) do assert.is_false(Shown(slot)) end
      for _, button in ipairs(W().buttons) do assert.is_false(Shown(button)) end
    end)

    it("A on Add ring creates ring 1 and selects and focuses its tab", function()
      Init({})
      wow.InstallGamepadUI()
      wow.SetInputStyle("Gamepad")
      Editor.Open()
      assert.equal(W().tabs[1], ArrowOn()) -- Add ring, with no rings (spec 024)
      assert.same({ 1 }, TabBands())
      Press("PAD1")
      assert.equal("1", Saved(1).id)
      assert.same({ "Ring 1", "Add ring" }, ShownTabs())
      assert.equal(1, State().selected)
      assert.equal(1, State().tab)
      assert.equal("tabs", State().area)
      assert.is_true(W().tabs[1].selected:IsShown())
      assert.equal(W().tabs[1], ArrowOn())
      assert.same({ 1 }, TabBands())
      assert.is_false(Shown(W().hint))
      assert.is_true(Shown(W().slots[1]))
    end)

    it("with 8 rings there is no Add ring tab; Down stops on ring 8 and A only selects", function()
      Init({ "1", "2", "3", "4", "5", "6", "7", "8" })
      Editor.Open()
      assert.same({ "Ring 1", "Ring 2", "Ring 3", "Ring 4", "Ring 5", "Ring 6", "Ring 7",
        "Ring 8" }, ShownTabs())
      for _ = 1, 10 do Press("PADDDOWN") end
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
      assert.same({ "Add ring" }, ShownTabs())
    end)

    it("clicking the hidden ninth tab creates nothing and prints nothing", function()
      Init({ "1", "2", "3", "4", "5", "6", "7", "8" })
      Editor.Open()
      W().tabs[9]:Click()
      assert.equal(8, #SofaboundCharDB.rings.list)
      assert.equal(0, ChatCount("You already have 8 rings."))
      assert.equal(8, #ShownTabs())
    end)

    it("shows Add ring last with 1 and with 7 rings", function()
      Init({ "1" })
      Editor.Open()
      assert.same({ "Ring 1", "Add ring" }, ShownTabs())
      Init({ "1", "2", "3", "4", "5", "6", "7" })
      Editor.Open()
      local tabs = ShownTabs()
      assert.equal(8, #tabs)
      assert.equal("Add ring", tabs[8])
    end)

    it("creating the 8th ring from the editor hides Add ring and focuses the new ring", function()
      Init({ "1", "2", "3", "4", "5", "6", "7" })
      wow.InstallGamepadUI()
      wow.SetInputStyle("Gamepad")
      Editor.Open()
      for _ = 1, 7 do Press("PADDDOWN") end
      assert.equal(8, State().tab)
      Press("PAD1")
      assert.equal(8, #SofaboundCharDB.rings.list)
      assert.equal(8, #ShownTabs())
      assert.not_equal("Add ring", ShownTabs()[8])
      assert.equal(8, State().selected)
      assert.equal(8, State().tab)
      assert.equal(W().tabs[8], ArrowOn())
      assert.same({ 8 }, TabBands())
      assert.is_false(Shown(W().tabs[9]))
    end)

    it("/sofa ring new as the 8th ring hides Add ring and keeps focus on a shown tab", function()
      Init({ "1", "2", "3", "4", "5", "6", "7" })
      Editor.Open()
      Run("ring new")
      assert.equal(8, #SofaboundCharDB.rings.list)
      assert.equal(8, #ShownTabs())
      assert.is_true(State().tab <= 8)
      assert.is_true(Shown(W().tabs[State().tab]))
    end)

    it("an editor delete at 8 rings brings Add ring back as the last tab", function()
      Init({ "1", "2", "3", "4", "5", "6", "7", "8" })
      wow.InstallGamepadUI()
      wow.InstallMacros()
      Editor.Open()
      Press("PAD1") -- select ring 1
      Press("PADDRIGHT", "PADDDOWN", "PADDDOWN", "PADDDOWN", "PADDRIGHT") -- delete button
      Press("PAD1", "PAD1")
      assert.equal(7, #SofaboundCharDB.rings.list)
      local tabs = ShownTabs()
      assert.equal(8, #tabs)
      assert.equal("Add ring", tabs[8])
    end)

    it("a slash delete at 8 rings with the editor open brings Add ring back", function()
      Init({ "1", "2", "3", "4", "5", "6", "7", "8" })
      Editor.Open()
      Run("ring 3 delete")
      local tabs = ShownTabs()
      assert.equal(8, #tabs)
      assert.equal("Add ring", tabs[8])
      assert.is_true(State().tab <= 8)
    end)
  end)

  describe("tabs (AC6)", function()
    before_each(function()
      Init({ "1", "Food", "Gear" }, { Food = { Item(222) } })
      Editor.Open()
    end)

    it("show Ring <ID> and the slot-1 icon (question mark when empty), then Add ring", function()
      assert.same({ "Ring 1", "Ring Food", "Ring Gear", "Add ring" }, ShownTabs())
      local tabs = W().tabs
      assert.equal(QUESTION_MARK_ICON, tabs[1].icon:GetTexture())
      assert.equal(1002, tabs[2].icon:GetTexture())
      assert.is_true(tabs[4].plus:IsShown())
      assert.is_false(tabs[4].icon:IsShown())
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
      Press("PADDDOWN", "PADDDOWN", "PADDDOWN")
      assert.equal(4, State().tab) -- the Add ring tab is the last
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
      W().tabs[4]:Click() -- Add ring: the lowest free number
      assert.equal("2", Saved(4).id)
      assert.equal(4, State().selected)
    end)
  end)

  describe("slots (AC7)", function()
    it("8 slots in spec 010 order with numbers; filled show icon and name, empty show the plus", function()
      Init({ "1" }, { ["1"] = { Item(111), Item(222) } })
      Editor.Open()
      local slots = W().slots
      assert.equal(8, #slots)
      for n, slot in ipairs(slots) do
        assert.is_true(Shown(slot))
        assert.equal(tostring(n), slot.number:GetText())
        assert.is_true(slot.number:IsShown())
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
      assert.is_false(slots[1].plus:IsShown())
      assert.equal("Healing Potion", slots[2].name:GetText())
      for n = 3, 8 do
        assert.is_true(slots[n].plus:IsShown())
        assert.is_false(slots[n].icon:IsShown())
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
      assert.is_true(W().slots[1].held:IsShown())
      Press("PADDRIGHT", "PADDRIGHT", "PAD1")
      assert.same({ 333, 222, 111 }, SavedIDs(1))
      local button = ns.Rings.Get("1").button
      assert.equal("item:333", button:GetAttribute("slice-1-value"))
      assert.equal("item:111", button:GetAttribute("slice-3-value"))
      assert.equal("browse", State().mode)
      assert.equal(3, State().slot)
      assert.is_false(W().slots[1].held:IsShown())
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
      assert.is_true(W().slots[3].plus:IsShown())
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
      assert.equal(1, State().button)
      wow.InstallGamepadUI()
      wow.SetInputStyle("Gamepad") -- spec 024: the focus look shows in controller mode only
      Editor.Refresh()
      assert.equal(W().buttons[1], ArrowOn())
      assert.is_true(W().buttons[1].highlightLocked)
      assert.equal("Clear ring", W().buttons[1].label:GetText())
      assert.equal("Place on action bar", W().buttons[4].label:GetText())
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
      for _, slot in ipairs(W().slots) do assert.is_true(slot.plus:IsShown()) end
      assert.equal(QUESTION_MARK_ICON, W().tabs[1].icon:GetTexture())
    end)

    it("a slash delete of the selected ring re-reads the rings and clamps the selection", function()
      Init({ "1", "Food" })
      Editor.Open("Food")
      Run("ring Food delete")
      assert.same({ "Ring 1", "Add ring" }, ShownTabs())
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
      assert.same({ "Ring 1", "Ring Snack", "Add ring" }, ShownTabs())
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
      Press("PADDRIGHT", "PADDDOWN", "PADDDOWN", "PADDDOWN", "PAD1") -- Clear ring button -> confirm
      assert.equal("confirm", State().mode)
      Run("ring 1 rename One")
      assert.equal("browse", State().mode)
      assert.equal("buttons", State().area)
      Press("PADDRIGHT", "PAD1") -- Delete ring -> confirm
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
      -- Tabs, ring 1 selected: A Select, B Close, Y Place, LB disabled (first ring), RB enabled.
      assert.same({
        { 1, "Select", true }, { 2, "Close", true }, { 4, "Place", true },
        { 5, "Previous", false }, { 6, "Next", true },
      }, FooterLabels())
      Press("PADDRIGHT", "PADDRIGHT") -- slot 2 (empty): X Remove disabled
      local labels = FooterLabels()
      assert.same({ 3, "Remove", false }, labels[3])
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
      -- Down, Down, Down reach button 2 through the Style row (spec 023); A opens its confirmation.
      for _, key in ipairs({ "PADDDOWN", "PADDUP", "PADRSHOULDER", "PADLSHOULDER", "PADDRIGHT", "PAD1",
        "PADDRIGHT", "PAD1", "PAD3", "PAD4", "PADDDOWN", "PADDDOWN", "PADDDOWN", "PAD1" }) do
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

    it("A on an empty slot opens the picker: Items first, rows with names, grid hidden", function()
      PickerSetup({ Item(111) })
      Press("PADDDOWN") -- no-op row? stay on slot 1 area
      Press("PADDRIGHT", "PAD1") -- slot 2 is empty
      assert.equal("picker", State().mode)
      assert.equal("items", State().pickerTab)
      assert.is_true(W().picker:IsShown())
      assert.same({ "Conjured Bread", "Healing Potion" }, RowTexts())
      assert.is_false(Shown(W().slots[1]))
      assert.is_false(Shown(W().buttons[1]))
      assert.is_true(W().picker.items.selected:IsShown())
    end)

    it("an item already in the ring is dimmed and A on it does nothing", function()
      PickerSetup({ Item(111) })
      Press("PADDRIGHT", "PAD1")
      local first = W().picker.rows[1]
      assert.equal(0.4, first.name:GetAlpha())
      assert.equal(1, W().picker.rows[2].name:GetAlpha())
      Press("PAD1")
      assert.equal("picker", State().mode)
      assert.same({ 111 }, SavedIDs(1))
    end)

    it("UP/DOWN move the focus highlight and scroll to keep it visible", function()
      PickerSetup({})
      local list = {}
      for i = 1, 12 do
        wow.items[500 + i] = { name = string.format("Item %02d", i), icon = 1, spell = true }
        list[i] = 500 + i
      end
      wow.bags[0] = { size = 12, unpack(list) }
      wow.SetInputStyle("Gamepad")
      Press("PAD1")
      assert.equal(8, #RowTexts())
      assert.equal(W().picker.rows[1], PickerArrowOn())
      assert.is_true(W().picker.rows[1].band:IsShown())
      for _ = 1, 10 do Press("PADDDOWN") end
      assert.equal(11, State().row)
      assert.equal("Item 11", W().picker.rows[8].name:GetText())
      assert.equal(W().picker.rows[8], PickerArrowOn())
      assert.is_true(W().picker.rows[8].band:IsShown())
      assert.is_false(W().picker.rows[1].band:IsShown())
      assert.equal("Item 04", W().picker.rows[1].name:GetText())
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
      assert.is_true(W().picker.spells.selected:IsShown())
      assert.is_false(W().picker.items.selected:IsShown())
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
        { 1, "Add", false }, { 2, "Back", true }, { 5, "Previous tab", false }, { 6, "Next tab", true },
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
          { 1, "Add", true }, { 2, "Back", true }, { 5, "Previous tab", true }, { 6, "Next tab", true },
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
        Press("PADDRIGHT", "PAD1", "PADRSHOULDER")
        assert.equal("gear", State().pickerTab)
        assert.equal(0.4, W().picker.rows[1].name:GetAlpha())
        Press("PAD1")
        assert.equal("picker", State().mode)
        assert.equal(1, #Saved(1).slices)
      end)

      it("an item added earlier from Items (same ID) is dim on Gear", function()
        PickerSetup({ Item(20) })
        Gear(20, "Charm")
        wow.inventory[13] = 20
        Press("PADDRIGHT", "PAD1", "PADRSHOULDER")
        assert.same({ "Charm" }, RowTexts())
        assert.equal(0.4, W().picker.rows[1].name:GetAlpha())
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

    it("a mouse click on a row adds it; a click on a dimmed row does nothing", function()
      PickerSetup({ Item(111) })
      Press("PADDRIGHT", "PAD1")
      W().picker.rows[1]:Click()
      assert.equal("picker", State().mode)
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
      Press("PADDRIGHT", "PADDDOWN", "PADDDOWN", "PADDDOWN")
      for _ = 2, n do Press("PADDRIGHT") end
    end

    local function Confirm() return W().confirm end

    describe("Clear ring", function()
      it("shows the confirm and B leaves the ring unchanged", function()
        Setup({ "1" }, { ["1"] = { Item(111), Item(222) } })
        ToButton(1)
        Press("PAD1")
        assert.equal("confirm", State().mode)
        assert.is_true(Confirm():IsShown())
        assert.equal("Remove every slice from Ring 1?", Confirm().text:GetText())
        assert.is_false(Shown(W().slots[1]))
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
        assert.is_false(W().buttons[1]:IsEnabled())
        wow.SetInputStyle("Gamepad")
        wow.FireEvent("GAME_PAD_ACTIVE_CHANGED", true)
        assert.same({ 1, "Press", false }, FooterLabels()[1])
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
        assert.equal(Editor.ADD_RING_TEXT, W().tabs[1].label:GetText())
      end)
    end)

    describe("Rename", function()
      local function Type(text)
        local box = Confirm().editBox
        box:SetText(text)
        return box
      end

      it("opens a focused box (max 8 letters) prefilled with the ID", function()
        Setup({ "1" })
        ToButton(3)
        Press("PAD1")
        assert.is_true(Editor.IsRenaming())
        assert.is_true(Confirm():IsShown())
        local box = Confirm().editBox
        assert.is_true(box:IsShown())
        assert.is_true(box:HasFocus())
        assert.equal("1", box:GetText())
        assert.equal(8, box:GetMaxLetters())
        assert.is_false(Shown(W().slots[1]))
      end)

      it("Enter renames: the tab shows the new name, stays selected, the macro is renamed", function()
        Setup({ "1" }, { ["1"] = { Item(111) } })
        CharMacro("SB Ring 1", "/click SofaboundRing1")
        ToButton(3)
        Press("PAD1")
        local box = Type("Food")
        box.scripts.OnEnterPressed(box)
        assert.is_false(Editor.IsRenaming())
        assert.is_false(Confirm():IsShown())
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
        assert.equal(ID_RULES, Confirm().message:GetText())
        box.scripts.OnTextChanged(box, false)
        assert.equal(ID_RULES, Confirm().message:GetText())
        box.scripts.OnTextChanged(box, true)
        assert.equal("", Confirm().message:GetText())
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
        assert.is_true(Confirm():IsShown())
        assert.is_true(box:HasFocus())
        assert.equal(ID_RULES, Confirm().message:GetText())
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
        assert.equal(ns.Rings.RENAME_MACRO_TAKEN_TEXT("Food"), Confirm().message:GetText())
        assert.equal("Ring 1", W().tabs[1].label:GetText())
        assert.equal("1", Saved(1).id)
        assert.same({}, wow.macroCalls)
        Press("PAD2")
        assert.is_false(Editor.IsRenaming())
        assert.is_false(Confirm():IsShown())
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
        assert.is_false(Confirm():IsShown())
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
        assert.is_false(Confirm():IsShown())
      end)

      it("the footer shows Rename and Cancel while the box is open", function()
        Setup({ "1" })
        wow.SetInputStyle("Gamepad")
        wow.FireEvent("GAME_PAD_ACTIVE_CHANGED", true)
        ToButton(3)
        Press("PAD1")
        assert.same({ { 1, "Rename", true }, { 2, "Cancel", true } }, FooterLabels())
        Press("PAD2")
        assert.equal("Press", FooterLabels()[1][2])
      end)
    end)
  end)

  describe("Place on action bar: the slot picker (spec 016 T5)", function()
    local SLOTS_FULL = "All character macro slots are full. Delete one and try again."
    local UNAVAILABLE = "The gamepad action bar isn't available."
    local EDIT_FRAME = "GamepadActionBarEditFrame"
    local DOT = " \194\183 "
    local SPELL = 5

    local function MacroName(id) return ns.RingData.Names(id).macro end
    local function MacroIndex(id) return _G.GetMacroIndexByName(MacroName(id)) end
    local function Storage(page, id) return ns.RingBarActions.StorageSlot(page, id) end
    local function Label(page, bar, button) return "Page " .. page .. DOT .. bar .. DOT .. button end
    local function Bar() return W().barPicker end
    local function Macro(id) return { type = "macro", id = MacroIndex(id) } end
    local function PutSpell(page, id)
      wow.actions[Storage(page, id)] = { type = "spell", id = SPELL, texture = 999 }
    end
    -- Both rings' macros are made first: the stub keeps a macro slot by index, and macros are
    -- sorted by name, so making one later would shift the index an earlier slot points at.
    local function PutRing(ringID, page, id)
      ns.Rings.EnsureMacro(ns.Rings.Get("1"))
      ns.Rings.EnsureMacro(ns.Rings.Get("Food"))
      wow.actions[Storage(page, id)] = Macro(ringID)
    end
    local function Calls(kind)
      local n = 0
      for _, call in ipairs(wow.actionCalls) do
        if kind == nil or call.kind == kind then n = n + 1 end
      end
      return n
    end
    local function Flush()
      wow.AdvanceTime(0)
    end

    -- A stand-in for Blizzard's gamepad action bar edit frame that records every read and write
    -- of any field (Sofabound must never touch it: spec 011 AC15, spec 016 AC11).
    local touches
    local function InstallSpyEditFrame()
      touches = {}
      local function record(what) touches[#touches + 1] = what end
      _G[EDIT_FRAME] = setmetatable({}, {
        __index = function(_, key)
          record(tostring(key))
          return function() record(tostring(key) .. "()") end
        end,
        __newindex = function(_, key) record(tostring(key) .. "=") end,
      })
    end

    after_each(function() _G[EDIT_FRAME] = nil end)

    -- Rings 1 (one slice) and Food; controller style unless opts.style; macro and action bar API
    -- (unless opts.noBar); a spell Blizzard knows by name; the spy frame.
    local function Setup(opts)
      opts = opts or {}
      Init({ "1", "Food" }, { ["1"] = { Item(111) } })
      wow.InstallGamepadUI()
      wow.SetInputStyle(opts.style or "Gamepad")
      wow.InstallMacros()
      if not opts.noBar then wow.InstallActionBar() end
      wow.spells[SPELL] = { name = "Fireball", icon = 999, known = true, usable = true }
      InstallSpyEditFrame()
      Editor.Open()
    end

    local function AssertStillOpen()
      assert.is_true(Editor.IsShown())
      assert.is_true(Bound())
    end

    local function AssertPicking(page, slot)
      assert.equal("place", State().mode)
      assert.equal(page, State().placePage)
      assert.equal(slot, State().placeSlot)
      assert.is_true(Shown(Bar()))
    end

    describe("opening (AC1, AC2, AC10)", function()
      it("Y on the first tab creates the macro and opens the picker; nothing on the cursor", function()
        Setup()
        Press("PAD4")
        assert.equal(MacroName("1"), wow.macros.character[1].name)
        assert.equal("/click " .. ns.RingData.Names("1").button, wow.macros.character[1].body)
        assert.is_true(MacroIndex("1") > 120) -- a character macro
        AssertPicking(1, 1)
        assert.equal("Place Ring 1", Bar().title:GetText())
        for _, slot in ipairs(W().slots) do assert.is_false(Shown(slot)) end
        for _, button in ipairs(W().buttons) do assert.is_false(Shown(button)) end
        assert.is_false(Shown(W().confirm))
        assert.is_nil(wow.cursor)
        assert.equal(0, Calls())
        assert.same({}, wow.chat)
        AssertStillOpen()
        assert.same({}, touches)
        assert.same({}, wow.blocked)
      end)

      it("Y on another tab opens it for that ring", function()
        Setup()
        Press("PADDDOWN", "PAD4")
        assert.equal(2, State().selected)
        AssertPicking(1, 1)
        assert.equal("Place Ring Food", Bar().title:GetText())
        assert.equal(MacroName("Food"), wow.macros.character[1].name)
      end)

      it("Y on the slots opens it for the selected ring", function()
        Setup()
        Press("PADDDOWN", "PAD1", "PADDRIGHT")
        assert.equal("slots", State().area)
        Press("PAD4")
        AssertPicking(1, 1)
        assert.equal("Place Ring Food", Bar().title:GetText())
      end)

      it("the Place on action bar button (A) opens it", function()
        Setup()
        Press("PADDRIGHT", "PADDDOWN", "PADDDOWN", "PADDDOWN", "PADDRIGHT", "PADDRIGHT", "PADDRIGHT")
        assert.equal("buttons", State().area)
        assert.equal(4, State().button)
        Press("PAD1")
        AssertPicking(1, 1)
      end)

      it("mouse-and-keyboard style: opens with no footer and no focus art, info line still shown", function()
        Setup({ style = "Mkb" })
        Press("PAD4")
        AssertPicking(1, 1)
        assert.is_false(Shown(W().footer))
        assert.is_false(Bar().slots[1].select:IsShown())
        assert.equal(Label(1, "Top", "D-pad Left") .. " \226\128\148 Empty", Bar().info:GetText())
      end)

      it("C_GamepadUI missing: the unavailable line, no macro, nothing opens", function()
        Setup({ noBar = true })
        Press("PAD4")
        AssertRed(UNAVAILABLE)
        assert.same({}, wow.macros.character)
        assert.equal("browse", State().mode)
        assert.is_false(Shown(Bar()))
        AssertStillOpen()
      end)

      it("character macro slots full: spec 009's message, nothing opens", function()
        Setup()
        wow.FillCharacterMacros(30)
        Press("PAD4")
        AssertRed(SLOTS_FULL)
        assert.equal("browse", State().mode)
        assert.is_false(Shown(Bar()))
        AssertStillOpen()
      end)

      it("EnsureMacro failing: its message is red, its note stays in chat, nothing opens", function()
        Setup()
        ns.Rings.EnsureMacro = function() return nil, "Macro trouble.", "A note." end
        Press("PAD4")
        AssertRed("Macro trouble.")
        assert.equal(1, ChatCount("A note."))
        assert.equal("browse", State().mode)
      end)

      it("EnsureMacro failing without a note: red only, no chat line", function()
        Setup()
        ns.Rings.EnsureMacro = function() return nil, "Macro trouble." end
        Press("PAD4")
        AssertRed("Macro trouble.")
        assert.same({}, wow.chat)
      end)

      it("EnsureMacro failing with a note: the red refusal comes before the chat note", function()
        Setup()
        ns.Rings.EnsureMacro = function() return nil, "Macro trouble.", "A note." end
        local log, showError, print = {}, ns.RingBarActions.ShowError, ns.Print
        ns.RingBarActions.ShowError = function(text) log[#log + 1] = "red:" .. text end
        ns.Print = function(text) log[#log + 1] = "chat:" .. text end
        Press("PAD4")
        ns.RingBarActions.ShowError, ns.Print = showError, print
        assert.same({ "red:Macro trouble.", "chat:A note." }, log)
      end)

      it("an old account macro with the ring's name is mentioned, the picker opens for the character macro", function()
        Setup()
        wow.macros.account[1] = { name = MacroName("1"), icon = 1, body = "", perCharacter = false }
        Press("PAD4")
        assert.equal(1, ChatCount("An older account macro named " .. MacroName("1")))
        AssertPicking(1, 1)
        Press("PAD1")
        local placed = wow.actions[Storage(1, 1)]
        assert.equal("macro", placed.type)
        assert.is_true(placed.id > 120)
      end)

      it("in combat: refused (no macro, no picker)", function()
        Setup()
        wow.inCombat = true
        Press("PAD4")
        assert.same({}, wow.macros.character)
        assert.equal("browse", State().mode)
        assert.same({}, wow.blocked)
      end)

      it("the place action itself in combat: the combat text is red, no macro, no picker", function()
        Setup()
        wow.inCombat = true
        ns.RingEditorInternal.RunAction({ name = "place", ringIndex = 1 }, ns.RingEditorInternal.LiveRings())
        AssertRed(ns.Rings.COMBAT_TEXT)
        assert.same({}, wow.macros.character)
        assert.equal("browse", State().mode)
      end)

      it("Y acts on the release of a press the editor got", function()
        Setup()
        wow.ReleaseKey("PAD4")
        assert.equal("browse", State().mode)
        assert.same({}, wow.macros.character)
      end)

      it("AC10: opens on the first page holding this ring's macro, focused on it", function()
        Setup()
        PutRing("1", 2, 14)
        PutRing("1", 3, 2)
        Press("PAD4")
        AssertPicking(2, 14)
        assert.is_true(Bar().slots[14].glow:IsShown())
      end)

      it("AC10: another ring's macro doesn't count; page 1 then", function()
        Setup()
        PutRing("Food", 2, 14)
        Press("PAD4")
        AssertPicking(1, 1)
      end)

      it("AC2a: opening focuses the first placeable slot when slot 1 is rejected", function()
        Setup()
        wow.invalidActionSlots[Storage(1, 1)] = true
        Press("PAD4")
        AssertPicking(1, 2)
      end)
    end)

    describe("drawing (AC2, AC3)", function()
      it("shows the page's slots, icons, this ring's highlight and the info line", function()
        Setup()
        PutSpell(1, 2)
        PutRing("1", 1, 3)
        Press("PAD4")
        assert.equal(1, State().placePage)
        assert.equal(3, State().placeSlot) -- this ring's slot on page 1
        local slots = Bar().slots
        assert.equal(999, slots[2].icon:GetTexture())
        assert.is_true(slots[2].icon:IsShown())
        assert.is_false(slots[2].glow:IsShown())
        assert.is_true(slots[3].glow:IsShown())
        assert.is_false(slots[4].icon:IsShown()) -- empty
        assert.is_true(slots[5].lock:IsShown()) -- Interact, locked
        assert.equal(Label(1, "Top", "D-pad Right") .. " \226\128\148 " .. MacroName("1"), Bar().info:GetText())
        Press("PADDUP")
        assert.equal(Label(1, "Top", "D-pad Up") .. " \226\128\148 Fireball", Bar().info:GetText())
      end)

      it("the page tab and rows follow LB / RB", function()
        Setup()
        PutSpell(2, 1)
        Press("PAD4", "PADRSHOULDER")
        AssertPicking(2, 1)
        assert.equal(999, Bar().slots[1].icon:GetTexture())
        assert.equal(2, Bar().page)
      end)
    end)

    describe("focus and the footer (AC5)", function()
      it("D-pad skips locked slots; LB/RB keep the slot ID, no wrap", function()
        Setup()
        Press("PAD4")
        Press("PADDRIGHT", "PADDRIGHT") -- Top D-pad Right (3), then past the locked face buttons
        assert.is_true(ns.RingBarActions.IsPlaceable(1, State().placeSlot))
        assert.is_true(State().placeSlot ~= 3 and State().placeSlot > 8)
        local id = State().placeSlot
        Press("PADLSHOULDER")
        AssertPicking(1, id)
        Press("PADRSHOULDER", "PADRSHOULDER", "PADRSHOULDER")
        AssertPicking(3, id)
      end)

      it("footer prompts: Place / Back / Remove / pages, enabled per slot", function()
        Setup()
        PutRing("Food", 1, 2)
        Press("PAD4")
        assert.same({ { 1, "Place", true }, { 2, "Back", true }, { 3, "Remove", false },
          { 5, "Previous page", false }, { 6, "Next page", true } }, FooterLabels())
        Press("PADDUP")
        assert.equal(2, State().placeSlot)
        assert.same({ 3, "Remove", true }, FooterLabels()[3])
      end)

      it("B returns the focus to where Y was pressed (tabs, slots, button)", function()
        Setup()
        Press("PADDDOWN", "PAD4", "PADRSHOULDER", "PAD2")
        assert.equal("browse", State().mode)
        assert.equal("tabs", State().area)
        assert.equal(2, State().tab)
        assert.is_false(Shown(Bar()))
        assert.is_true(Shown(W().slots[1]))
        Press("PADDUP", "PAD1", "PADDRIGHT", "PADDRIGHT", "PAD4", "PAD2")
        assert.equal("slots", State().area)
        assert.equal(2, State().slot)
        -- Slot 2, down to slot 6, down to the Style row, down to button 2 (spec 023).
        Press("PADDDOWN", "PADDDOWN", "PADDDOWN", "PADDRIGHT", "PADDRIGHT", "PAD1", "PAD2")
        assert.equal("buttons", State().area)
        assert.equal(4, State().button)
        AssertStillOpen()
      end)
    end)

    describe("placing (AC6, AC7, AC16)", function()
      it("A on an empty slot places the macro, prints, closes the picker", function()
        Setup()
        Press("PAD4", "PAD1")
        assert.same(Macro("1"), wow.actions[Storage(1, 1)])
        assert.equal(1, ChatCount("Ring 1 placed on " .. Label(1, "Top", "D-pad Left") .. "."))
        assert.equal("browse", State().mode)
        assert.equal("tabs", State().area)
        assert.is_false(Shown(Bar()))
        assert.is_nil(wow.cursor)
        assert.same({}, wow.uiErrors)
        AssertStillOpen()
      end)

      it("places on page 2 LT D-pad with the controller only (AC12 path)", function()
        Setup()
        Press("PAD4", "PADRSHOULDER", "PADDDOWN")
        AssertPicking(2, 4) -- Top D-pad Down
        Press("PADDDOWN")
        AssertPicking(2, 10) -- LT D-pad Up
        Press("PAD1")
        assert.same(Macro("1"), wow.actions[Storage(2, 10)])
        assert.equal(1, ChatCount("Ring 1 placed on " .. Label(2, "LT", "D-pad Up") .. "."))
      end)

      it("Blizzard's bar names are used when the client has them", function()
        Setup()
        _G.GAMEPAD_ACTION_BAR_TOP_DISPLAY_NAME = "Main bar"
        Press("PAD4", "PAD1")
        _G.GAMEPAD_ACTION_BAR_TOP_DISPLAY_NAME = nil
        assert.equal(1, ChatCount("Ring 1 placed on " .. Label(1, "Main bar", "D-pad Left") .. "."))
      end)

      it("A on a spell asks first; A replaces it and the spell itself is untouched", function()
        Setup()
        PutSpell(1, 1)
        Press("PAD4", "PAD1")
        assert.equal("placeConfirm", State().mode)
        assert.is_true(Shown(W().confirm))
        assert.is_true(Shown(Bar())) -- the confirm is drawn over the picker
        assert.is_true(W().confirm:GetFrameLevel() > Bar().slots[1]:GetFrameLevel())
        assert.equal("Replace Fireball with Ring 1?", W().confirm.text:GetText())
        assert.same({ { 1, "Confirm", true }, { 2, "Cancel", true } }, FooterLabels())
        assert.equal(0, Calls())
        Press("PAD1")
        assert.same(Macro("1"), wow.actions[Storage(1, 1)])
        assert.equal("Fireball", wow.spells[SPELL].name)
        assert.is_nil(wow.cursor)
        assert.equal("browse", State().mode)
        assert.is_false(Shown(W().confirm))
        assert.equal(1, ChatCount("Ring 1 placed on"))
      end)

      it("B in the replace confirm changes nothing and keeps the picker on the same slot", function()
        Setup()
        PutSpell(1, 1)
        Press("PAD4", "PAD1", "PAD2")
        AssertPicking(1, 1)
        assert.is_false(Shown(W().confirm))
        assert.equal("spell", wow.actions[Storage(1, 1)].type)
        assert.equal(0, Calls())
      end)

      it("another ring's macro also asks first", function()
        Setup()
        PutRing("Food", 1, 1)
        Press("PAD4", "PAD1")
        assert.equal("placeConfirm", State().mode)
        assert.equal("Replace " .. MacroName("Food") .. " with Ring 1?", W().confirm.text:GetText())
      end)

      it("a player macro name with | codes is escaped in the confirm text", function()
        Setup()
        wow.macros.account[1] = { name = "Hi|cffff0000", icon = 1, body = "", perCharacter = false }
        wow.actions[Storage(1, 1)] = { type = "macro", id = 1 }
        Press("PAD4", "PAD1")
        assert.equal("Replace Hi||cffff0000 with Ring 1?", W().confirm.text:GetText())
      end)

      it("A on this ring's slot: already there, nothing changes", function()
        Setup()
        PutRing("1", 1, 1)
        Press("PAD4", "PAD1")
        assert.equal(1, ChatCount("Ring 1 is already on that slot."))
        AssertPicking(1, 1)
        assert.equal(0, Calls())
      end)

      it("a failed place shows Sofabound's red line (or Blizzard's), keeps the picker, clears the cursor", function()
        Setup()
        wow.placeActionFails = true
        Press("PAD4", "PAD1")
        AssertPicking(1, 1)
        assert.is_nil(wow.actions[Storage(1, 1)])
        assert.is_nil(wow.cursor)
        assert.equal(1, #wow.uiErrors)
        assert.equal("Couldn't place Ring 1 on that slot.", wow.uiErrors[1].text)
        assert.same({ 1, 0.125, 0.125 }, { wow.uiErrors[1].r, wow.uiErrors[1].g, wow.uiErrors[1].b })
        assert.equal(0, ChatCount("placed"))
        _G.GAMEPAD_BIND_FAILURE_GENERIC_FAIL = "Blizzard failure."
        Press("PAD1")
        _G.GAMEPAD_BIND_FAILURE_GENERIC_FAIL = nil
        assert.equal("Blizzard failure.", wow.uiErrors[2].text)
      end)
    end)

    describe("removing (AC8)", function()
      it("X removes a ring macro, prints, the picker stays and redraws", function()
        Setup()
        PutRing("Food", 1, 1)
        Press("PAD4", "PAD3")
        assert.is_nil(wow.actions[Storage(1, 1)])
        assert.equal(1, ChatCount("Removed Ring Food from " .. Label(1, "Top", "D-pad Left") .. "."))
        AssertPicking(1, 1)
        assert.is_false(Bar().slots[1].icon:IsShown())
        assert.is_nil(wow.cursor)
        assert.same({}, wow.uiErrors)
      end)

      it("X removes this ring too", function()
        Setup()
        PutRing("1", 1, 1)
        Press("PAD4", "PAD3")
        assert.is_nil(wow.actions[Storage(1, 1)])
        assert.equal(1, ChatCount("Removed Ring 1 from"))
      end)

      it("X on a spell, another macro or an empty slot does nothing", function()
        Setup()
        PutSpell(1, 1)
        wow.macros.account[1] = { name = "Mine", icon = 1, body = "", perCharacter = false }
        wow.actions[Storage(1, 2)] = { type = "macro", id = 1 }
        Press("PAD4", "PAD3", "PADDUP", "PAD3", "PADDRIGHT", "PAD3")
        assert.equal(0, Calls())
        assert.equal("spell", wow.actions[Storage(1, 1)].type)
        assert.equal("macro", wow.actions[Storage(1, 2)].type)
        assert.same({}, wow.chat)
      end)
    end)

    describe("mouse (AC2a)", function()
      it("a slot click acts like A on that slot", function()
        Setup()
        Press("PAD4")
        Bar().slots[10]:Click()
        assert.same(Macro("1"), wow.actions[Storage(1, 10)])
        assert.equal("browse", State().mode)
      end)

      it("a click on a locked slot: Blizzard's refusal in red, no action API call", function()
        Setup()
        Press("PAD4")
        Bar().slots[8]:Click()
        assert.equal("Blizzard doesn't allow changing Jump (A).", wow.uiErrors[1].text)
        assert.equal(1, wow.uiErrors[1].r)
        _G.BINDING_NAME_JUMP = "Jump up"
        Bar().slots[5]:Click()
        _G.BINDING_NAME_JUMP = nil
        assert.equal("Blizzard doesn't allow changing Interact (X).", wow.uiErrors[2].text)
        AssertPicking(1, 1)
        assert.equal(0, Calls())
        assert.same({}, wow.chat)
      end)

      it("a click on a slot the client rejects: the invalid-slot line, no call", function()
        Setup()
        wow.invalidActionSlots[Storage(1, 10)] = true
        Press("PAD4")
        Bar().slots[10]:Click()
        assert.equal("That slot can't be changed.", wow.uiErrors[1].text)
        assert.equal(0, Calls())
        AssertPicking(1, 1)
      end)

      it("a page tab click shows that page; slot clicks then use it", function()
        Setup()
        Press("PAD4")
        Bar().tabs[3]:Click()
        AssertPicking(3, 1)
        Bar().slots[2]:Click()
        assert.same(Macro("1"), wow.actions[Storage(3, 2)])
      end)

      it("clicks do nothing in the replace confirm, in combat or when not picking", function()
        Setup()
        Bar().slots[1]:Click()
        Bar().tabs[2]:Click()
        assert.equal("browse", State().mode)
        PutSpell(1, 1)
        Press("PAD4", "PAD1")
        Bar().slots[2]:Click()
        Bar().tabs[2]:Click()
        assert.equal("placeConfirm", State().mode)
        assert.equal(1, State().placePage)
        assert.equal(0, Calls())
      end)

      it("the confirm panel's buttons confirm and cancel the replace", function()
        Setup()
        PutSpell(1, 1)
        Press("PAD4", "PAD1")
        W().confirm.cancel:Click()
        AssertPicking(1, 1)
        Press("PAD1")
        W().confirm.ok:Click()
        assert.same(Macro("1"), wow.actions[Storage(1, 1)])
      end)
    end)

    describe("refresh, combat and the ring going away (AC9)", function()
      it("ACTIONBAR_SLOT_CHANGED redraws the page and keeps the focus", function()
        Setup()
        Press("PAD4", "PADDUP")
        assert.equal(2, State().placeSlot)
        wow.actions[Storage(1, 2)] = { type = "spell", id = SPELL, texture = 999 }
        wow.FireEvent("ACTIONBAR_SLOT_CHANGED", Storage(1, 2))
        Flush()
        AssertPicking(1, 2)
        assert.equal(999, Bar().slots[2].icon:GetTexture())
        assert.equal(Label(1, "Top", "D-pad Up") .. " \226\128\148 Fireball", Bar().info:GetText())
      end)

      it("a focused slot that turns locked moves the focus to the nearest placeable one", function()
        Setup()
        Press("PAD4")
        wow.invalidActionSlots[Storage(1, 1)] = true
        wow.FireEvent("ACTIONBAR_SLOT_CHANGED", Storage(1, 1))
        Flush()
        assert.equal("place", State().mode)
        assert.is_true(ns.RingBarActions.IsPlaceable(1, State().placeSlot))
      end)

      it("UPDATE_MACROS with the macro moved (sorted after a new one) keeps the picker", function()
        Setup()
        PutRing("1", 1, 3)
        Press("PAD4")
        local before = MacroIndex("1")
        _G.CreateMacro("AAA", 1, "", true)
        assert.equal(before + 1, MacroIndex("1"))
        wow.actions[Storage(1, 3)] = Macro("1")
        wow.FireEvent("UPDATE_MACROS")
        Flush()
        AssertPicking(1, 3)
        assert.is_true(Bar().slots[3].glow:IsShown())
        Press("PAD1")
        assert.equal(1, ChatCount("Ring 1 is already on that slot."))
      end)

      it("the ring's macro deleted while open: the picker closes with the macro line", function()
        Setup()
        Press("PAD4")
        _G.DeleteMacro(MacroIndex("1"))
        wow.FireEvent("UPDATE_MACROS")
        Flush()
        assert.equal("browse", State().mode)
        assert.is_false(Shown(Bar()))
        AssertRed("The " .. MacroName("1") .. " macro no longer exists. Press Place on action bar to make it again.")
        AssertStillOpen()
      end)

      it("the macro renamed while open: A closes the picker instead of placing", function()
        Setup()
        Press("PAD4")
        _G.EditMacro(MacroIndex("1"), "Other")
        Press("PAD1")
        assert.equal("browse", State().mode)
        assert.equal(0, Calls())
        assert.equal(1, #wow.uiErrors)
        assert.is_truthy(wow.uiErrors[1].text:find("macro no longer exists.", 1, true))
        assert.equal(0, ChatCount("macro no longer exists."))
      end)

      it("a change to the ring from outside closes the picker", function()
        Setup()
        Press("PAD4")
        Run("ring clear 1")
        assert.equal("browse", State().mode)
        assert.is_false(Shown(Bar()))
      end)

      it("combat closes the editor, the picker and a pending confirm; nothing is placed", function()
        Setup()
        PutSpell(1, 1)
        Press("PAD4", "PAD1")
        assert.equal("placeConfirm", State().mode)
        EnterCombat()
        AssertClosed()
        assert.equal("browse", State().mode)
        assert.equal("spell", wow.actions[Storage(1, 1)].type)
        assert.equal(0, Calls())
        Press("PAD1")
        assert.equal(0, Calls())
        LeaveCombat()
        Editor.Open()
        assert.equal("browse", State().mode)
        assert.is_false(Shown(Bar()))
      end)

      it("Escape (hiding the window) drops the picker", function()
        Setup()
        Press("PAD4")
        Editor.GetFrame():Hide()
        assert.equal("browse", State().mode)
        Editor.Open()
        assert.is_false(Shown(Bar()))
      end)
    end)

    it("AC1: over a whole session, every macro pickup is part of the place sequence", function()
      Setup()
      PutSpell(1, 2)
      PutRing("Food", 1, 3)
      Press("PAD4", "PAD1") -- place on slot 1
      Press("PAD4") -- reopen (now on slot 1, this ring)
      Press("PADDUP", "PAD1", "PAD1") -- replace the spell
      Press("PADDDOWN", "PAD4", "PADDRIGHT", "PAD3") -- remove Food
      Press("PAD2")
      Bar().slots[12]:Click() -- not picking: nothing
      Press("PAD4")
      Bar().slots[12]:Click()
      local calls = wow.actionCalls
      local pickups = 0
      for i, call in ipairs(calls) do
        if call.kind == "PickupMacro" then
          pickups = pickups + 1
          assert.equal("ClearCursor", calls[i - 1].kind)
          assert.equal("PlaceAction", calls[i + 1].kind)
          assert.equal("ClearCursor", calls[i + 2].kind)
        end
      end
      assert.equal(3, pickups)
      assert.is_nil(wow.cursor)
      assert.same({}, wow.blocked)
      assert.same({}, touches)
    end)

    it("AC15: nothing ever reaches Blizzard's edit frame, even when it exists", function()
      Setup()
      PutSpell(1, 2)
      Press("PAD4", "PAD1")
      Press("PADDDOWN", "PAD4", "PADDUP", "PAD1", "PAD1", "PAD4", "PAD3")
      wow.inCombat = true
      Press("PAD4")
      wow.inCombat = false
      Press("PAD2", "PAD2")
      assert.same({}, touches)
    end)

    it("AC21: a session with the picker sets, saves and click-binds nothing, and touches no edit frame", function()
      Setup()
      local forbidden = 0
      _G.SaveBindings = function() forbidden = forbidden + 1 end
      _G.SetBinding = function() forbidden = forbidden + 1 end
      _G.SetBindingClick = function() forbidden = forbidden + 1 end
      local mark = #wow.overrideCalls
      for _, key in ipairs({ "PADDDOWN", "PADDUP", "PADDRIGHT", "PAD1", "PAD2", "PAD2", "PAD4" }) do
        Press(key)
      end
      Press("PADRSHOULDER", "PADDDOWN", "PAD1")
      Press("PAD4", "PAD2", "PAD2")
      AssertClosed()
      assert.equal(0, forbidden)
      assert.same({}, wow.bindingCalls)
      assert.same({}, wow.blocked)
      assert.same({}, wow.uiPanelCalls)
      assert.same({}, touches)
      assert.equal(1, ChatCount("placed on"))
      local owner = Owner()
      for i = mark + 1, #wow.overrideCalls do
        local call = wow.overrideCalls[i]
        if call.secure then
          assert.is_true(call.kind == "clear" or call.kind == "clearkey")
        else
          assert.equal(owner, call.owner)
        end
      end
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
      assert.equal("Sofabound rings", Frame().TitleContainer.TitleText:GetText())
      assert.equal(_G.SofaboundRing_EditorTitleText, Frame():GetTitleText())
    end)

    it("keeps the name, parent, top-edge anchor (spec 018 T5), DIALOG strata, clamping, mouse, no dragging", function()
      local f = Frame()
      assert.equal(_G.SofaboundRing_Editor, f)
      assert.equal(_G.UIParent, f:GetParent())
      assert.same({ "TOP", _G.UIParent, "CENTER", 0, 176 }, { f:GetPoint(1) })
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

    it("8 tabs fit inside the tab inset; content sits below the title bar and inside the window", function()
      Init({ "1", "2", "3", "4", "5", "6", "7", "8" })
      Editor.Open()
      assert.equal(8, #ShownTabs())
      local inset = Frame().tabInset
      local ix, iy, iw, ih = Box(inset)
      assert.is_true(iy <= -60, "inset below the title bar")
      for i = 1, 8 do AssertInside(W().tabs[i], { ix, iy, iw, ih }) end
      local fw, fh = Frame():GetSize()
      local window = { 0, -60, fw, fh - 60 }
      AssertInside(inset, { 0, 0, fw, fh })
      for _, slot in ipairs(W().slots) do AssertInside(slot, window) end
      for _, button in ipairs(W().buttons) do AssertInside(button, window) end
      -- The Add slice picker is 96 px wider than the grid's side; the window widens by 96 while it's open.
      AssertInside(W().picker, { 0, -60, fw + 96, fh - 60 })
      AssertInside(W().confirm, window)
    end)

    it("7 rings + Add ring fit inside the inset", function()
      Init({ "1", "2", "3", "4", "5", "6", "7" })
      Editor.Open()
      assert.equal(8, #ShownTabs())
      local ix, iy, iw, ih = Box(Frame().tabInset)
      for i = 1, 8 do AssertInside(W().tabs[i], { ix, iy, iw, ih }) end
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
      Press("PADDRIGHT", "PADDDOWN", "PADDDOWN", "PADDDOWN", "PADDRIGHT", "PAD1") -- Delete ring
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
      assert.same({ "Ring 1", "Add ring" }, ShownTabs())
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
      Press("PADDRIGHT", "PADDDOWN", "PADDDOWN", "PADDDOWN")
      for _ = 2, n do Press("PADDRIGHT") end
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
      for _, name in ipairs({ "ROW_SELECTED_ATLAS",
          "SLOT_BACKGROUND_ATLAS", "SLOT_BORDER_ATLAS", "FOCUS_SLOT_ATLAS" }) do
        wow.knownAtlases[Editor[name]] = true
      end
      for _, atlas in ipairs({ BAND_ATLAS, ARROW_ATLAS, ARROW_GOLD_ATLAS }) do wow.knownAtlases[atlas] = true end
      _G.GAMEPAD_SMARTNAV_CURSOR_COLOR = { GetRGB = function() return 1, 1, 0 end } -- made up
    end

    it("the art names are the ones found in the export", function()
      assert.equal("auctionhouse-nav-button-select", Editor.ROW_SELECTED_ATLAS)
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
      Has("Blizzard_ProfessionsCustomerOrders/Blizzard_ProfessionsCustomerOrdersRecipeCategoryList.xml",
        'atlas="' .. Editor.ROW_SELECTED_ATLAS .. '"')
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

      it("tabs: the selected-row art and one gray band for focus and mouse-over; labels are one line", function()
        local tab = W().tabs[1]
        local atlases = AtlasesOn(tab)
        assert.equal("BORDER", atlases[Editor.ROW_SELECTED_ATLAS])
        assert.equal("BACKGROUND", atlases[BAND_ATLAS])
        assert.is_nil(atlases["search-highlight"])
        assert.is_nil(atlases["auctionhouse-nav-button-highlight"])
        for _, texture in ipairs(tab.textures) do assert.is_not.equal("HIGHLIGHT", texture.layer) end
        assert.is_nil(tab.focus)
        assert.is_nil(tab.hover)
        -- Under the selected border, the icon, the plus sign and the text; normal blend, at 0.15.
        assert.equal(BAND_ATLAS, tab.band:GetAtlas())
        assert.equal(0.15, tab.band:GetAlpha())
        assert.is_nil(tab.band.blendMode)
        assert.equal(tab, tab.band.allPoints)
        for _, region in ipairs({ tab.icon, tab.plus, tab.label }) do assert.equal("ARTWORK", region.layer) end
        assert.equal("Button", tab:GetObjectType())
        assert.is_nil(tab.template)
        assert.equal(1, tab.label:GetMaxLines())
        assert.is_true(tab.label:GetWidth() < tab:GetWidth())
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
        assert.equal("BORDER", slot.held.layer)
        assert.is_true(slot.held.sublevel > (slot.artBackground.sublevel or 0))
        assert.equal("ARTWORK", slot.icon.layer)
      end)

      it("panel buttons sit side by side inside the grid span (376 px) with 4 px gaps", function()
        local buttons = W().buttons
        local x0 = buttons[1].points[1][4]
        local right = x0
        for _, button in ipairs(buttons) do
          assert.equal(right, button.points[1][4])
          right = right + button:GetWidth() + 4
        end
        assert.is_true(right - 4 - x0 <= 4 * 88 + 3 * 8)
      end)

      it("panel buttons are UIPanelButtonTemplate buttons with their label text", function()
        for i, name in ipairs({ "clear", "delete", "rename", "place" }) do
          local button = W().buttons[i]
          assert.equal("UIPanelButtonTemplate", button.template)
          assert.is_true(button.templated)
          assert.equal(Editor.BUTTON_LABELS[name], button.label:GetText())
          assert.equal(button.Text, button.label)
          assert.is_true(button.label:GetWidth() < button:GetWidth())
          assert.equal(2, button.label:GetMaxLines())
          assert.equal(Editor.BUTTON_WIDTHS[name], button:GetWidth())
          assert.equal(26, button:GetHeight())
          assert.equal(Editor.BUTTON_WIDTHS[name] - 8, button.label:GetWidth())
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
        assert.is_true(slot.held:IsShown())
        assert.is_nil(slot.held:GetAtlas())
        assert.same({ 0.2, 0.8, 0.2, 0.45 }, slot.held.colorTexture)
        assert.is_false(W().slots[2].focus:IsShown())
        assert.is_false(W().slots[2].held:IsShown())
      end)

      it("focus shows on exactly the focused panel button", function()
        wow.SetInputStyle("Gamepad")
        ToButton(2)
        assert.equal(W().buttons[2], ArrowOn())
        for i, button in ipairs(W().buttons) do
          assert.equal(i == 2, button.highlightLocked == true, i)
        end
      end)
    end)

    describe("Clear on an empty ring (AC4)", function()
      it("is disabled, and mouse and controller A do nothing", function()
        Setup({ "1" }, {})
        local clear = W().buttons[1]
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
        assert.is_true(W().buttons[2]:IsEnabled())
      end)

      it("is enabled on a filled ring and opens the confirm; disabled again once cleared", function()
        Setup({ "1" }, { ["1"] = { Item(111) } })
        local clear = W().buttons[1]
        assert.is_true(clear:IsEnabled())
        clear:Click()
        assert.equal("confirm", State().mode)
        W().confirm.ok:Click()
        assert.is_false(clear:IsEnabled())
      end)

      it("follows a switch between a filled and an empty ring", function()
        Setup({ "1", "2" }, { ["1"] = { Item(111) } })
        assert.is_true(W().buttons[1]:IsEnabled())
        Press("PADRSHOULDER")
        assert.is_false(W().buttons[1]:IsEnabled())
        Press("PADLSHOULDER")
        assert.is_true(W().buttons[1]:IsEnabled())
      end)
    end)

    describe("a missing template or atlas (AC7)", function()
      it("UIPanelButtonTemplate missing: flat buttons with labels, act on click and A, Clear disabled", function()
        Init({ "1", "2" }, { ["1"] = { Item(111) } })
        wow.missingTemplates.UIPanelButtonTemplate = true
        wow.InstallGamepadUI()
        assert.is_true(Editor.Open())
        for i, name in ipairs({ "clear", "delete", "rename", "place" }) do
          local button = W().buttons[i]
          assert.is_nil(button.template)
          assert.is_false(button.templated)
          assert.equal(Editor.BUTTON_LABELS[name], button.label:GetText())
          assert.is_true(Shown(button))
        end
        assert.is_true(W().buttons[1]:IsEnabled())
        assert.equal(1, W().buttons[1].label:GetAlpha())
        -- Mouse: Delete opens its confirm, Cancel closes it.
        W().buttons[2]:Click()
        assert.equal("confirm", State().mode)
        W().confirm.cancel:Click()
        -- Controller A on Clear (a fresh open starts on the tabs).
        Editor.Close()
        assert.is_true(Editor.Open())
        wow.SetInputStyle("Gamepad")
        ToButton(1)
        assert.equal(W().buttons[1], ArrowOn())
        assert.is_true(W().buttons[1].band:IsShown()) -- the flat button's focus look: the gray band
        Press("PAD1")
        assert.equal("confirm", State().mode)
        Press("PAD2")
        -- Empty ring: Clear disabled and dim, does nothing.
        Editor.Close()
        assert.is_true(Editor.Open())
        Press("PADRSHOULDER")
        local clear = W().buttons[1]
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
        Press("PADDDOWN", "PADDDOWN", "PADDDOWN") -- slot 5, the Style row, button 1
        assert.is_nil(W().buttons[1].focus)
        assert.equal(W().buttons[1], ArrowOn())
        assert.is_true(W().buttons[1].highlightLocked)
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
      Press("PADDRIGHT", "PADDDOWN", "PADDDOWN", "PADDDOWN")
      for _ = 2, n do Press("PADDRIGHT") end
    end
    local function Confirm() return W().confirm end

    describe("collection tabs (spec 015 T5)", function()
      local NOTE = "Some toys are hidden by your Toy Box filters (Collections \226\134\146 Toys)."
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
          "No mounts collected.", "No pets collected.", "No toys to show.", "No emotes to show." },
          { Editor.EMPTY_TEXTS.items, Editor.EMPTY_TEXTS.spells, Editor.EMPTY_TEXTS.professions,
            Editor.EMPTY_TEXTS.mounts, Editor.EMPTY_TEXTS.pets, Editor.EMPTY_TEXTS.toys,
            Editor.EMPTY_TEXTS.emotes })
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
        assert.equal(0.4, W().picker.rows[1].name:GetAlpha())
        Press("PAD1")
        assert.equal("picker", State().mode)
        assert.equal(1, #Saved(1).slices)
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
          assert.equal(0.4, rows[4].name:GetAlpha())
          assert.equal(1, rows[1].name:GetAlpha())
          Press("PADDDOWN", "PADDDOWN", "PADDDOWN")
          Press("PAD1")
          assert.equal("picker", State().mode)
          assert.equal(1, #Saved(1).slices)
        end)

        it("a full ring refuses as for other kinds", function()
          WithEmotes()
          for i = 1, 8 do Saved(1).slices[i] = { kind = "item", id = 300 + i } end
          Press("PAD1")
          assert.equal(8, #Saved(1).slices)
          for _, slice in ipairs(Saved(1).slices) do assert.equal("item", slice.kind) end
        end)

        it("flat fallback tabs are 50 px cells, so eight end inside the 480 px picker", function()
          OpenPickerOnEmpty({ "PanelTopTabButtonTemplate" })
          local picker = W().picker
          for _, tab in ipairs(picker.tabs) do assert.equal(50, tab:GetWidth()) end
          local _, _, _, x = picker.items:GetPoint(1)
          assert.equal(64, x)
          assert.is_true(x + 8 * 50 <= picker:GetWidth())
        end)
      end)

      it("the note shows on Toys under a filter, and always on Gear", function()
        OpenPickerOnEmpty()
        Collections()
        wow.toyDefaultFilters = false
        wow.FireEvent("TOYS_UPDATED")
        wow.AdvanceTime(0)
        local picker = W().picker
        for _, tab in ipairs(ns.RingPicker.TABS) do
          GoTo(tab)
          assert.equal(tab == "toys" or tab == "gear", NoteShown(), tab)
        end
        GoTo("toys")
        assert.equal(NOTE, picker.note:GetText())
        -- the rows sit one row lower, and the last row slot is gone
        local _, _, _, _, y1 = picker.rows[1]:GetPoint(1)
        assert.equal(-44 - 28, y1)
        assert.is_true(picker.rows[1]:IsShown())
        assert.is_false(picker.rows[8]:IsShown())
        assert.equal(-44 - 28 - 20, select(5, picker.empty:GetPoint(1)))
        Press("PADLSHOULDER")
        assert.is_false(NoteShown())
        _, _, _, _, y1 = picker.rows[1]:GetPoint(1)
        assert.equal(-44, y1)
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
        for i = 1, 12 do
          wow.toys[200 + i] = { name = "Toy" .. string.format("%02d", i), icon = i, owned = true }
          wow.toyFilter[i] = 200 + i
        end
        wow.FireEvent("TOYS_UPDATED")
        wow.AdvanceTime(0)
        GoTo("toys")
        assert.is_true(NoteShown())
        for _ = 1, 9 do Press("PADDDOWN") end
        assert.equal(10, State().row)
        local focusedWidget
        for i, widget in ipairs(W().picker.rows) do
          if widget:IsShown() and widget.rowIndex == State().row then focusedWidget = i end
        end
        assert.is_not_nil(focusedWidget)
        assert.is_true(focusedWidget <= 7)
        assert.is_false(W().picker.rows[8]:IsShown())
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
          local count = 0
          for _, row in ipairs(W().picker.rows) do if row:IsShown() then count = count + 1 end end
          assert.equal(math.min(n + 1, 8), count, event)
          n = n + 1
        end
      end)
    end)

    describe("picker tabs (AC5)", function()
      local function DrawnOpen(tab)
        return tab.LeftActive:IsShown() and tab.MiddleActive:IsShown() and tab.RightActive:IsShown()
          and not tab.Left:IsShown() and not tab.Middle:IsShown() and not tab.Right:IsShown()
      end
      local function DrawnClosed(tab)
        return not tab.LeftActive:IsShown() and not tab.MiddleActive:IsShown()
          and not tab.RightActive:IsShown() and tab.Left:IsShown() and tab.Middle:IsShown()
          and tab.Right:IsShown()
      end

      it("are PanelTopTabButtonTemplate top tabs on the picker, with the Items tab drawn open", function()
        OpenPickerOnEmpty()
        local picker = W().picker
        for _, tab in ipairs(picker.tabs) do
          assert.equal("PanelTopTabButtonTemplate", tab.template)
          assert.is_true(tab.templated)
          assert.is_true(tab.isTopTab)
          assert.is_false(tab.protected == true)
          assert.is_nil(tab.focus) -- no controller focus on picker tabs
        end
        assert.equal("Items", picker.items.Text:GetText())
        assert.equal("Spells", picker.spells.Text:GetText())
        assert.same(picker.tabs, picker.Tabs)
        -- The template's OnShow resized them from the picker's fields.
        assert.same({ padding = -6, minWidth = 40, maxWidth = 96 }, picker.items.resizedWith)
        assert.is_true(picker.items:GetWidth() >= 40)
        assert.is_true(picker.items:IsVisible())
      end)

      it("are eight, in RingPicker.TABS order, labelled Items, Gear to Emotes", function()
        OpenPickerOnEmpty()
        local picker = W().picker
        assert.same(ns.RingPicker.TABS, ns.RingEditorState.PICKER_TABS)
        local labels = {}
        for i, tab in ipairs(picker.tabs) do
          assert.equal(ns.RingPicker.TABS[i], tab.pickerTab)
          labels[i] = tab.Text:GetText()
        end
        assert.same({ "Items", "Gear", "Spells", "Professions", "Mounts", "Pets", "Toys", "Emotes" }, labels)
      end)

      it("fit: no overlap, each starts at or past the previous right edge, the last ends inside the picker", function()
        OpenPickerOnEmpty()
        local picker = W().picker
        local left, prevRight
        for _, tab in ipairs(picker.tabs) do
          local _, relativeTo, relativePoint, x = tab:GetPoint(1)
          if relativeTo == picker then
            left = x
          else
            assert.equal("TOPRIGHT", relativePoint)
            assert.is_true(x >= 0)
            left = prevRight + x
          end
          if prevRight then assert.is_true(left >= prevRight) end
          prevRight = left + tab:GetWidth()
          assert.is_true(tab:GetWidth() >= 40)
        end
        assert.is_true(prevRight <= picker:GetWidth())
        -- Spec 031: at the stub's 6 px per character the eight tabs end at 458 of the 480 px picker.
        assert.equal(480, picker:GetWidth())
        assert.is_true(prevRight <= 458)
      end)

      it("RB walks every tab to Emotes and stops, LB walks back to Items and stops", function()
        OpenPickerOnEmpty()
        local picker = W().picker
        local order = ns.RingPicker.TABS
        for i = 2, #order do
          Press("PADRSHOULDER")
          assert.equal(order[i], State().pickerTab)
          assert.is_true(DrawnOpen(picker.tabs[i]))
          assert.is_true(DrawnClosed(picker.tabs[i - 1]))
        end
        Press("PADRSHOULDER")
        assert.equal("emotes", State().pickerTab)
        for _ = #order - 1, 1, -1 do Press("PADLSHOULDER") end
        assert.equal("items", State().pickerTab)
        Press("PADLSHOULDER")
        assert.equal("items", State().pickerTab)
      end)

      it("a click opens each tab, and does nothing in combat or outside picker mode", function()
        OpenPickerOnEmpty()
        local picker = W().picker
        for _, tab in ipairs(picker.tabs) do
          tab:Click()
          assert.equal(tab.pickerTab, State().pickerTab)
          assert.is_true(DrawnOpen(tab))
        end
        wow.inCombat = true
        picker.items:Click()
        assert.equal("emotes", State().pickerTab)
        wow.inCombat = false
        Press("PAD2")
        picker.items:Click()
        assert.equal("browse", State().mode)
        assert.equal("emotes", State().pickerTab)
      end)

      it("draw only the open tab selected: open, RB, LB and a mouse click on Gear", function()
        OpenPickerOnEmpty()
        local picker = W().picker
        assert.is_true(DrawnOpen(picker.items))
        assert.is_true(DrawnClosed(picker.gear))
        assert.is_true(picker.items.selected:IsShown())
        assert.equal("GameFontHighlightSmall", picker.items.normalFont)
        assert.equal("GameFontNormalSmall", picker.gear.normalFont)
        Press("PADRSHOULDER")
        assert.equal("gear", State().pickerTab)
        assert.is_true(DrawnClosed(picker.items))
        assert.is_true(DrawnOpen(picker.gear))
        Press("PADLSHOULDER")
        assert.is_true(DrawnOpen(picker.items))
        assert.is_true(DrawnClosed(picker.gear))
        picker.gear:Click()
        assert.equal("gear", State().pickerTab)
        assert.is_true(DrawnOpen(picker.gear))
        assert.is_true(DrawnClosed(picker.items))
        picker.items:Click()
        assert.equal("items", State().pickerTab)
        assert.is_true(DrawnOpen(picker.items))
      end)

      it("the mouse-over art shows only on the closed tab, and flips with LB, RB and clicks", function()
        OpenPickerOnEmpty()
        local picker = W().picker
        local function Highlights(tab)
          local n = 0
          for _, key in ipairs({ "LeftHighlight", "MiddleHighlight", "RightHighlight" }) do
            if tab[key]:IsShown() then n = n + 1 end
          end
          return n
        end
        assert.equal(0, Highlights(picker.items))
        assert.equal(3, Highlights(picker.gear))
        Press("PADRSHOULDER")
        assert.equal(3, Highlights(picker.items))
        assert.equal(0, Highlights(picker.gear))
        Press("PADLSHOULDER")
        assert.equal(0, Highlights(picker.items))
        assert.equal(3, Highlights(picker.gear))
        picker.gear:Click()
        assert.equal(3, Highlights(picker.items))
        assert.equal(0, Highlights(picker.gear))
      end)

      it("the open tab text sits at the top-tab selected offset, a closed one at the other", function()
        OpenPickerOnEmpty()
        local picker = W().picker
        local function TextY(tab)
          assert.equal(1, #tab.Text.points) -- the template's CENTER anchor was replaced, not added to
          return tab.Text.points[1][5]
        end
        assert.equal(-4, TextY(picker.items))
        assert.equal(-8, TextY(picker.gear))
      end)

      it("PanelTopTabButtonTemplate missing: flat labels, the open one marked, tabs still switch", function()
        OpenPickerOnEmpty({ "PanelTopTabButtonTemplate" })
        local picker = W().picker
        for _, tab in ipairs({ picker.items, picker.gear }) do
          assert.is_nil(tab.template)
          assert.is_false(tab.templated)
        end
        assert.is_nil(picker.Tabs)
        assert.is_true(picker.items.selected:IsShown())
        assert.is_false(picker.gear.selected:IsShown())
        Press("PADRSHOULDER")
        assert.is_true(picker.gear.selected:IsShown())
        assert.is_false(picker.items.selected:IsShown())
        picker.items:Click()
        assert.equal("items", State().pickerTab)
        assert.is_true(picker.items.selected:IsShown())
        -- It still adds.
        Press("PAD1")
        assert.same({ 111 }, SavedIDs(1))
      end)
    end)

    describe("picker rows", function()
      it("are list rows: dark backdrop, then one gray band for focus and mouse-over, only on the focused row",
        function()
        OpenPickerOnEmpty(nil, function()
          wow.knownAtlases[BAND_ATLAS] = true
          wow.knownAtlases["search-highlight"] = true
          wow.SetInputStyle("Gamepad")
        end)
        local rows = W().picker.rows
        for _, row in ipairs(rows) do
          assert.is_nil(row.focus)
          assert.is_nil(row.hover)
          for _, texture in ipairs(row.textures) do
            assert.is_not.equal("HIGHLIGHT", texture.layer)
            assert.is_not.equal("search-highlight", texture:GetAtlas())
            assert.is_not.equal("auctionhouse-nav-button-highlight", texture:GetAtlas())
          end
          -- Above the backdrop, under the icon, name and count; normal blend, at 0.15.
          assert.equal(BAND_ATLAS, row.band:GetAtlas())
          assert.equal(0.15, row.band:GetAlpha())
          assert.is_nil(row.band.blendMode)
          assert.equal("BACKGROUND", row.band.layer)
          assert.equal("BACKGROUND", row.bg.layer)
          assert.is_true(row.band.sublevel > (row.bg.sublevel or 0))
          for _, region in ipairs({ row.icon, row.name, row.count }) do assert.equal("ARTWORK", region.layer) end
        end
        assert.is_true(rows[1].band:IsShown())
        assert.is_false(rows[2].band:IsShown())
        assert.equal(rows[1], PickerArrowOn())
        Press("PADDDOWN")
        assert.is_false(rows[1].band:IsShown())
        assert.is_true(rows[2].band:IsShown())
        assert.equal(rows[2], PickerArrowOn())
      end)

      it("a disabled row stays dimmed and gets the same full band and arrow when focused", function()
        OpenPicker({ Item(111) }, nil, function() wow.SetInputStyle("Gamepad") end)
        local rows = W().picker.rows
        assert.equal(1, State().row)
        assert.is_true(rows[1].band:IsShown()) -- Conjured Bread is already in the ring
        assert.equal(0.15, rows[1].band:GetAlpha())
        assert.equal(1, rows[1]:GetAlpha())
        assert.equal(rows[1], PickerArrowOn())
        assert.equal(0.4, rows[1].name:GetAlpha())
        assert.equal(0.4, rows[1].icon:GetAlpha())
        assert.equal(0.4, rows[1].count:GetAlpha())
        assert.equal(1, rows[2].name:GetAlpha())
        Press("PAD1")
        assert.equal("picker", State().mode)
        assert.same({ 111 }, SavedIDs(1))
      end)

      it("names are cut inside the row (one line, fixed width)", function()
        OpenPickerOnEmpty()
        local row = W().picker.rows[1]
        assert.equal(1, row.name:GetMaxLines())
        assert.is_true(row.name:GetWidth() > 0)
        assert.is_true(row.name:GetWidth() < row:GetWidth())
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

    describe("confirm panel (AC4)", function()
      local function OpenConfirm(missing)
        Open({ Item(111) }, missing)
        ToButton(1)
        Press("PAD1") -- Clear ring
        assert.equal("confirm", State().mode)
      end

      it("sits on an inset behind its text and has red Confirm and Cancel buttons", function()
        OpenConfirm()
        local panel = Confirm()
        assert.equal("InsetFrameTemplate", panel.art.template)
        assert.is_true(panel.art.templated)
        assert.is_true(panel.art.frameLevel < panel.frameLevel)
        for _, button in ipairs({ panel.ok, panel.cancel }) do
          assert.equal("UIPanelButtonTemplate", button.template)
          assert.is_true(button.templated)
          assert.is_false(button.protected == true)
          assert.is_true(button.label:GetWidth() < button:GetWidth())
        end
        assert.equal("Confirm", panel.ok.label:GetText())
        assert.equal("Confirm", panel.ok:GetText())
        assert.equal("Cancel", panel.cancel.label:GetText())
      end)

      it("the buttons behave as before: Cancel closes, Confirm acts; A and B too", function()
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

      it("the Rename label goes on the same button and Confirm comes back", function()
        Open({ Item(111) })
        ToButton(3)
        Press("PAD1")
        assert.is_true(Editor.IsRenaming())
        assert.equal("Rename", Confirm().ok.label:GetText())
        assert.equal("Rename", Confirm().ok:GetText())
        Press("PAD2", "PADDLEFT", "PADDLEFT", "PAD1")
        assert.equal("confirm", State().mode)
        assert.equal("Confirm", Confirm().ok.label:GetText())
      end)

      it("UIPanelButtonTemplate and InsetFrameTemplate missing: flat buttons and panel, same behavior", function()
        OpenConfirm({ "UIPanelButtonTemplate", "InsetFrameTemplate" })
        local panel = Confirm()
        assert.is_false(panel.art.templated)
        assert.is_not_nil(panel.art.bg)
        assert.is_false(panel.ok.templated)
        assert.equal("Confirm", panel.ok.label:GetText())
        assert.equal("Cancel", panel.cancel.label:GetText())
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
        return Confirm().editBox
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
        local again = Confirm().editBox
        again:SetText("Other")
        again.scripts.OnEscapePressed(again)
        assert.is_false(Editor.IsRenaming())
        assert.is_false(again:HasFocus())
        assert.is_not_nil(ns.Rings.Get("Food"))
        assert.is_nil(ns.Rings.Get("Other"))
        -- A user edit clears the message; a script edit does not.
        ToButton(3)
        Press("PAD1")
        local third = Confirm().editBox
        Confirm().message:SetText("Too long")
        third.scripts.OnTextChanged(third, false)
        assert.equal("Too long", Confirm().message:GetText())
        third.scripts.OnTextChanged(third, true)
        assert.equal("", Confirm().message:GetText())
      end)

      it("A renames and B closes, as before; the template's focus scripts stay", function()
        local box = OpenRename()
        box:SetText("Bread")
        Press("PAD1")
        assert.is_not_nil(ns.Rings.Get("Bread"))
        ToButton(3)
        Press("PAD1")
        local second = Confirm().editBox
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
        Confirm().editBox.scripts.OnEscapePressed(Confirm().editBox)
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
    if opts.gamepad ~= false then wow.SetInputStyle("Gamepad") end
    if opts.before then opts.before() end
    assert.is_true(Editor.Open())
  end
  -- From the ring list: open the picker on ring 1's first empty slot (slot 2).
  local function ToPicker()
    Press("PADDRIGHT", "PADDRIGHT", "PAD1")
    assert.equal("picker", State().mode)
  end

  describe("ring rows and Add ring", function()
    it("controller mode: focused, selected, both and neither", function()
      Setup()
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
      -- Add ring (with some rings) is the last row.
      Press("PADDDOWN")
      assert.equal("Add ring", tabs[4].label:GetText())
      assert.equal(tabs[4], ArrowOn())
      assert.same({ 4 }, TabBands())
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
      Press("PADDDOWN", "PADDDOWN", "PAD1") -- A on Add ring creates a ring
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

    it("the last of 8 rings works like the others, with Add ring hidden", function()
      Setup({ ids = { "1", "2", "3", "4", "5", "6", "7", "8" }, contents = {} })
      for _ = 1, 10 do Press("PADDDOWN") end
      assert.equal(8, State().tab)
      assert.equal(W().tabs[8], ArrowOn())
      assert.same({ 8 }, TabBands())
      assert.is_false(W().tabs[9]:IsShown())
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
      Press("PADDRIGHT", "PADDDOWN", "PADDDOWN", "PADDDOWN", "PADDRIGHT", "PAD1")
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
    it("ring rows: the window's child, 27 left of the row, one level above the border (500)", function()
      Setup()
      local arrow, tab = W().arrow, W().tabs[1]
      assert.equal(Frame(), arrow:GetParent())
      assert.same({ "LEFT", tab, "LEFT", -27, 0 }, { arrow:GetPoint(1) })
      assert.equal(500, Frame().NineSlice:GetFrameLevel())
      assert.equal(501, arrow:GetFrameLevel())
      assert.is_false(arrow:IsMouseEnabled())
      assert.is_nil(arrow.name)
    end)

    it("the window's other controls keep their size, place and level", function()
      Setup()
      local frame, tabs = Frame(), W().tabs
      for i, tab in ipairs(tabs) do
        assert.same({ 164, 30 }, { tab:GetSize() })
        assert.same({ "TOPLEFT", frame, "TOPLEFT", 10, -64 - (i - 1) * 34 }, { tab:GetPoint(1) })
        assert.equal(frame:GetFrameLevel() + 1, tab:GetFrameLevel())
      end
      assert.equal(500, frame.NineSlice:GetFrameLevel())
      assert.equal(frame:GetFrameLevel(), frame.tabInset:GetFrameLevel())
      assert.equal(frame:GetFrameLevel() + 6, W().confirm:GetFrameLevel())
      assert.equal(frame:GetFrameLevel() + 1, W().picker:GetFrameLevel())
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

    it("a ring row hidden by fewer rings loses its hover, with no OnLeave or OnHide", function()
      Setup()
      local add = W().tabs[4]
      Fire(add, "OnEnter")
      assert.same({ 1, 4 }, TabBands())
      add.scripts.OnHide = nil
      Run("ring Gear delete")
      assert.is_false(add:IsShown())
      assert.is_nil(add.hovered)
      assert.is_false(add.band:IsShown())
      Run("ring new")
      assert.is_true(add:IsShown())
      assert.same({ 1 }, TabBands())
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

    it("none over the slot picker, a confirm panel, the rename box or the open Style list", function()
      Setup()
      local function Mode() return Editor.IsRenaming() and "rename" or State().mode end
      local cases = {
        place = function() Press("PAD4") end,
        confirm = function() Press("PADDRIGHT", "PADDDOWN", "PADDDOWN", "PADDDOWN", "PAD1") end,
        rename = function()
          Press("PADDRIGHT", "PADDDOWN", "PADDDOWN", "PADDDOWN", "PADDRIGHT", "PADDRIGHT", "PAD1")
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

    it("never on the Back button or the picker tab labels", function()
      Setup()
      ToPicker()
      for _, key in ipairs({ "PADRSHOULDER", "PADRSHOULDER", "PADLSHOULDER", "PADDDOWN" }) do
        Press(key)
        local target = PickerArrowOn()
        if target then
          assert.is_number(target.rowIndex)
          assert.not_equal(W().back, target)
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
      assert.is_nil(ArrowOn()) -- the focus is on the slots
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

    for _, template in ipairs({ "ButtonFrameTemplate", "InsetFrameTemplate", "PanelTopTabButtonTemplate" }) do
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

    it("the selected border's atlas and its flat fallback don't change", function()
      Setup({ before = function() wow.knownAtlases[Editor.ROW_SELECTED_ATLAS] = true end })
      local tab = W().tabs[1]
      assert.equal(Editor.ROW_SELECTED_ATLAS, tab.selected:GetAtlas())
      assert.equal("ADD", tab.selected.blendMode)
      assert.equal("BORDER", tab.selected.layer)
      Setup()
      assert.same({ 1, 1, 1, 0.12 }, W().tabs[1].selected.colorTexture)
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
      Press("PADDRIGHT", "PADDDOWN", "PADDDOWN", "PADDDOWN")
      for _ = 2, n do Press("PADDRIGHT") end
      assert.equal("buttons", State().area)
      assert.equal(n, State().button)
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
          -- The target is the held slot: the arrow and glow with the green tint and 0.5 alpha.
          assert.equal(on and slots[1].icon or nil, ArrowOn())
          assert.same(on and { 1 } or {}, Glows())
          assert.is_true(slots[1].held:IsShown())
          assert.equal(0.5, slots[1].icon:GetAlpha())
          Press("PADDRIGHT")
          assert.equal(2, State().slot)
          assert.equal(on and slots[2].icon or nil, ArrowOn())
          assert.same(on and { 2 } or {}, Glows())
          assert.is_true(slots[1].held:IsShown())
          assert.is_false(slots[2].held:IsShown())
          assert.equal(0.5, slots[1].icon:GetAlpha())
          assert.equal(1, slots[2].icon:GetAlpha())
          -- Hover on the held slot: the glow, never a second one.
          Fire(slots[1], "OnEnter")
          assert.same(on and { 1, 2 } or { 1 }, Glows())
          assert.equal(1, GlowTextures(slots[1]))
          Press("PAD2")
          assert.equal("browse", State().mode)
          assert.is_false(slots[1].held:IsShown())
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

      it("a slot hidden by a picker or panel loses its hover and glow, with no OnLeave or OnHide", function()
        Setup()
        local slots = W().slots
        ToSlots()
        Fire(slots[4], "OnEnter")
        for _, slot in ipairs(slots) do slot.scripts.OnHide = nil end
        Press("PADDRIGHT", "PAD1") -- slot 2 is empty: the Add slice picker
        assert.equal("picker", State().mode)
        assert.is_false(slots[4]:IsShown())
        assert.is_nil(slots[4].hovered)
        assert.same({}, Glows())
        assert.is_nil(slots[2].focusLook)
        Press("PAD2")
        assert.equal("browse", State().mode)
        assert.same({ 2 }, Glows())
        assert.equal(slots[2].icon, ArrowOn())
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
        it("focused and unfocused, each of the four, and a redraw makes no lock call: " .. style, function()
          Setup({ gamepad = on })
          local buttons = W().buttons
          ToButton(1)
          for i = 1, 4 do
            if i > 1 then Press("PADDRIGHT") end
            assert.equal(on and buttons[i] or nil, ArrowOn(), i)
            assert.same(on and { i } or {}, Locks(), i)
            if on then
              assert.same({ "LEFT", buttons[i], "LEFT", -22, 0 }, { W().arrow:GetPoint(1) })
              assert.equal(Level() + 4, W().arrow:GetFrameLevel(), i)
            end
            local before = LockCalls()
            Editor.Refresh()
            wow.FireEvent("BAG_UPDATE_DELAYED")
            wow.AdvanceTime(0)
            assert.same(before, LockCalls(), i)
          end
          if on then
            -- One lock and one unlock each for 1-3; 4 is still locked.
            assert.same({ { 1, 1 }, { 1, 1 }, { 1, 1 }, { 1, 0 } }, LockCalls())
          else
            assert.same({ { 0, 0 }, { 0, 0 }, { 0, 0 }, { 0, 0 } }, LockCalls())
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
          local clear = W().buttons[1]
          ToButton(1)
          assert.is_true(clear:IsEnabled())
          assert.same(on and { 1 } or {}, Locks())
          Run("ring 1 clear")
          wow.AdvanceTime(0)
          Editor.Refresh()
          assert.equal("buttons", State().area)
          assert.is_false(clear:IsEnabled())
          assert.equal(on and clear or nil, ArrowOn()) -- disabled: only the arrow
          assert.same({}, Locks())
          assert.same({ on and 1 or 0, on and 1 or 0 }, LockCalls()[1])
          Run("ring 1 add 111")
          wow.AdvanceTime(0)
          Editor.Refresh()
          assert.is_true(clear:IsEnabled())
          assert.same(on and { 1 } or {}, Locks())
          assert.same({ on and 2 or 0, on and 1 or 0 }, LockCalls()[1])
          assert.equal("Interface\\Buttons\\UI-Panel-Button-Up", clear.Left:GetTexture()) -- its own look
        end)
      end

      it("an unfocused, hovered button never gets an extra UnlockHighlight", function()
        Setup()
        local buttons = W().buttons
        ToButton(2)
        buttons[4].scripts.OnEnter(buttons[4]) -- the mouse over Place (its template's own script)
        for _ = 1, 3 do
          Editor.Refresh()
          wow.FireEvent("BAG_UPDATE_DELAYED")
          wow.AdvanceTime(0)
        end
        Press("PADDLEFT", "PADDRIGHT")
        assert.same({ 0, 0 }, LockCalls()[4])
        assert.is_nil(buttons[4].highlightLocked)
        buttons[4].scripts.OnLeave(buttons[4])
        assert.same({ 0, 0 }, LockCalls()[4])
      end)

      it("moving the focus, opening a panel or picker and closing the editor unlock it", function()
        Setup()
        local buttons = W().buttons
        ToButton(1)
        Press("PADDLEFT") -- to the ring list
        assert.equal("tabs", State().area)
        assert.same({}, Locks())
        assert.same({ 1, 1 }, LockCalls()[1])
        local opens = {
          { 1, "confirm", function() return State().mode == "confirm" end },
          { 2, "confirm", function() return State().mode == "confirm" end },
          { 3, "rename", function() return Editor.IsRenaming() end },
          { 4, "place", function() return State().mode == "place" end },
        }
        for _, case in ipairs(opens) do
          local i, label, IsOpen = case[1], case[2], case[3]
          Editor.Close()
          assert.is_true(Editor.Open())
          ToButton(i)
          assert.same({ i }, Locks(), label)
          Press("PAD1")
          assert.is_true(IsOpen(), label)
          assert.same({}, Locks(), label)
          assert.is_false(buttons[i]:IsShown(), label)
          assert.is_nil(ArrowOn(), label)
          Editor.Refresh()
          assert.same({}, Locks(), label)
        end
        -- Up to slot 6 (empty), then the Add slice picker: unlocked on the move, nothing locked after.
        Editor.Close()
        assert.is_true(Editor.Open())
        ToButton(2)
        local calls = buttons[2].unlockHighlightCalls
        Press("PADDUP", "PADDUP")
        assert.same({ "slots", 6 }, { State().area, State().slot })
        assert.same({}, Locks())
        assert.equal(calls + 1, buttons[2].unlockHighlightCalls)
        Press("PAD1")
        assert.equal("picker", State().mode)
        assert.same({}, Locks())
        assert.equal(calls + 1, buttons[2].unlockHighlightCalls)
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
          assert.equal(on and buttons[1] or nil, ArrowOn(), style)
          assert.same(on and { 1 } or {}, ButtonBands(), style)
          Press("PADDRIGHT")
          assert.same(on and { 2 } or {}, ButtonBands(), style)
          -- Disabled Clear (the empty ring Food): only the arrow.
          Press("PADRSHOULDER", "PADDLEFT")
          assert.equal(2, State().selected)
          assert.equal(1, State().button)
          assert.is_false(buttons[1]:IsEnabled())
          assert.equal(on and buttons[1] or nil, ArrowOn(), style)
          assert.same({}, ButtonBands(), style)
          assert.same({ { 0, 0 }, { 0, 0 }, { 0, 0 }, { 0, 0 } }, LockCalls())
          -- Clicks still work.
          buttons[2]:Click()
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
        it("Confirm, Cancel, Back and the picker tabs have no focus art, arrow or lock"
            .. (missing and " (templates missing)" or ""), function()
          Setup({ before = function()
            if missing then
              wow.missingTemplates.UIPanelButtonTemplate = true
              wow.missingTemplates.PanelTopTabButtonTemplate = true
            end
          end })
          local confirm, back, picker = W().confirm, W().back, W().picker
          local others = { confirm.ok, confirm.cancel, back }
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
          -- The flat picker tabs keep `selected`.
          for _, tab in ipairs(picker.tabs) do assert.is_table(tab.selected) end
          -- Confirm and Cancel: shown, with their clicks.
          ToButton(2)
          Press("PAD1")
          assert.is_true(confirm.ok:IsVisible())
          assert.is_nil(ArrowOn())
          NoFocusArt("confirm")
          confirm.cancel:Click()
          assert.equal("browse", State().mode)
          -- Back and the tabs in the Add slice picker, with their clicks.
          Press("PADDLEFT", "PADDLEFT") -- Clear ring, then the ring list
          assert.equal("tabs", State().area)
          ToPicker()
          assert.is_true(back:IsVisible())
          picker.spells:Click()
          assert.equal("spells", State().pickerTab)
          if missing then assert.is_true(picker.spells.selected:IsShown()) end
          NoFocusArt("picker")
          back:Click()
          assert.equal("browse", State().mode)
          NoFocusArt("back")
          -- The Place on action bar picker: no window arrow or lock over it.
          Press("PAD4")
          assert.equal("place", State().mode)
          assert.is_nil(ArrowOn())
          assert.same({}, Locks())
          assert.same({}, Glows())
          NoFocusArt("place")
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
        Add(W().buttons[1].cover, "cover")
        Add(W().confirm, "confirm")
        Add(W().confirm.art, "confirmArt")
        Add(W().style.control.list, "styleList")
        Add(Frame().NineSlice, "border")
        return out
      end

      it("from a ring row to a slot, a button and back: the level, and above and below the right frames",
        function()
        Setup()
        local before = Snapshot()
        local arrow = W().arrow
        assert.equal(501, arrow:GetFrameLevel())
        ToSlots()
        assert.equal(Level() + 4, arrow:GetFrameLevel())
        Press("PADDDOWN", "PADDDOWN", "PADDDOWN")
        assert.equal(W().buttons[1], ArrowOn())
        assert.equal(Level() + 4, arrow:GetFrameLevel())
        Press("PADDRIGHT")
        local buttons, clear = W().buttons, W().buttons[1]
        -- Above the button before it and Clear ring's cover; below the confirm panel's art, the panel and
        -- the Style list.
        assert.is_true(arrow:GetFrameLevel() > clear:GetFrameLevel())
        assert.is_true(arrow:GetFrameLevel() > clear.cover:GetFrameLevel())
        for _, button in ipairs(buttons) do assert.is_true(arrow:GetFrameLevel() > button:GetFrameLevel()) end
        assert.is_true(arrow:GetFrameLevel() < W().confirm.art:GetFrameLevel())
        assert.is_true(arrow:GetFrameLevel() < W().confirm:GetFrameLevel())
        assert.is_true(arrow:GetFrameLevel() < W().style.control.list:GetFrameLevel())
        assert.is_false(arrow:IsMouseEnabled())
        Press("PADDLEFT", "PADDLEFT")
        assert.equal("tabs", State().area)
        assert.equal(501, arrow:GetFrameLevel())
        Press("PADDRIGHT")
        assert.equal(Level() + 4, arrow:GetFrameLevel())
        assert.same(before, Snapshot()) -- nothing else moved or changed level
      end)

      it("clicks on the controls the arrow overlaps, and on both kinds of cover, still work", function()
        Setup({ ids = { "1", "Food" } })
        local buttons = W().buttons
        ToButton(3) -- the arrow overlaps the end of Delete ring
        buttons[2]:Click()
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
        assert.is_false(buttons[1]:IsEnabled())
        for _, Cover in ipairs({ function() return buttons[1].cover end,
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
        it("every area, picker tab, move mode, panel, the rename box, slot picker and Style list: " .. style,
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
            "PADDRIGHT", "PADDRIGHT", "PADDRIGHT", "PAD1", "PADDRIGHT", "PAD2", -- the slot picker
            "PAD4", "PAD2", -- Y: the slot picker
            "PADDLEFT", "PADDLEFT", "PADDLEFT", "PADDLEFT", -- back to the ring list
          }
          Step("open")
          for i, key in ipairs(steps) do
            Press(key)
            Step(i .. " " .. key)
          end
          assert.equal("tabs", State().area)
          for _, want in ipairs({ "tabs", "slots", "style", "buttons", "move", "picker", "styleList", "confirm",
              "rename", "place" }) do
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
        assert.same({ 1, 1 }, LockCalls()[2])
        UIParent:Show()
        assert.equal(W().buttons[2], ArrowOn())
        assert.same({ 2 }, Locks())
        assert.same({ 2, 1 }, LockCalls()[2])
      end)

      it("Alt-Z after a button press opened a panel: no look comes back on the hidden button", function()
        for _, i in ipairs({ 2, 3, 4 }) do
          Setup()
          ToButton(i)
          Press("PAD1")
          UIParent:Hide()
          AllLooksClear("Alt-Z " .. i)
          UIParent:Show()
          assert.is_false(W().buttons[i]:IsVisible(), i)
          assert.is_nil(ArrowOn(), i)
          assert.same({}, Locks(), i)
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
          local button = W().buttons[1]
          assert.equal(button, ArrowOn())
          if button.templated then
            assert.same({ 1 }, Locks())
          else
            assert.same({ 1 }, ButtonBands())
            assert.equal((atlases and not gone.band) and BAND_ATLAS or nil, button.band:GetAtlas())
          end
          -- Every area: the picker, the confirm panel, the rename box, the slot picker, the Style list.
          Press("PAD1", "PAD2", "PADDRIGHT", "PADDRIGHT", "PAD1")
          assert.is_true(Editor.IsRenaming())
          Press("PAD2", "PADDRIGHT", "PAD1", "PAD2", "PADDUP", "PAD1", "PAD2", "PADDUP", "PADDRIGHT", "PAD1")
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
