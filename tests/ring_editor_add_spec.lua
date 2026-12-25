-- The Add slice picker in the editor's docked popup (spec 033 T8): the popup, header, list inset, Cancel, the
-- nine side tabs and their LB / RB icons, the category sound, and the category it opens on. The numbers are
-- the spec's Design "Add slice picker" and "Docked popup". The row look is T9's, and
-- ring_editor_scroll_spec.lua has the scrolling and the right stick.
local wow = require("tests.wow_stubs")

local OPEN, BUTTON, TABS = 839, 798, 43938 -- IG_CHARACTER_INFO_OPEN, GS_TITLE_OPTION_OK, UI_TOYBOX_TABS
local SIDE = { "common-sidetab", "common-sidetab-selected", "common-sidetab-hover", "common-sidetab-mask" }
local ORDER = { "items", "gear", "spells", "professions", "mounts", "pets", "toys", "emotes", "macros" }
local LABELS = { "Items", "Gear", "Spells", "Professions", "Mounts", "Pets", "Toys", "Emotes", "Macros" }
local ICONS = {
  "Interface/Icons/Inv_misc_bag_08", "Interface/ICONS/UI_Transmog_ShowEquippedGear",
  "Interface/Icons/INV_Misc_Book_09", "Interface/ICONS/INV_SideTab_Professions_c60",
  "Interface/ICONS/INV_Horse3Saddle008_Chestnut", "Interface/ICONS/INV_ArfusPet_Classic",
  "Interface/ICONS/INV_SideTab_ToyBox_c60", 3750314,
  "Interface/Icons/INV_Misc_Note_02",
}

local function Item(id) return { kind = "item", id = id } end

local function Copy(value)
  if type(value) ~= "table" then return value end
  local copy = {}
  for k, v in pairs(value) do copy[k] = Copy(v) end
  return copy
end

describe("Add slice picker in the popup (spec 033 T8)", function()
  local ns, Editor, Popup, tip

  -- `opts.rings`: the saved rings; `opts.style`: "Gamepad" (default) or "Mkb"; `opts.noArt`: no side tab atlases;
  -- `opts.atlas`: the size the side tab atlas has.
  local function Init(opts)
    opts = opts or {}
    local rings = opts.rings or { { id = "1", slices = { Item(111) } }, { id = "2", slices = {} },
      { id = "3", slices = {} } }
    ns = wow.LoadAndInit({ savedVariables = { SofaboundCharDB = { rings = { list = Copy(rings) } } } })
    Editor, Popup = ns.RingEditor, ns.RingEditorPopup
    for id, name in pairs({ [111] = "Conjured Bread", [222] = "Healing Potion", [333] = "Linen Bandage" }) do
      wow.items[id] = { spell = true, name = name, icon = id, count = 1 }
    end
    wow.bags[0] = { size = 3, 111, 222, 333 }
    wow.spells[7] = { name = "Smite", icon = 2001, known = true }
    wow.spells[8] = { name = "Renew", icon = 2002, known = true }
    wow.spellbook.lines = { { items = { { spellID = 7, name = "Smite", icon = 2001 },
      { spellID = 8, name = "Renew", icon = 2002 } } } }
    wow.InstallGamepadUI()
    wow.InstallActionBar()
    if opts.place then
      wow.InstallMacros()
      wow.MakeGamepadActionBar()
      wow.AllowBarReads()
    end
    wow.SetInputStyle(opts.style or "Gamepad")
    if not opts.noArt then
      for _, atlas in ipairs(SIDE) do wow.knownAtlases[atlas] = opts.atlas or { width = 55, height = 60 } end
    end
    wow.knownAtlases["gamepad-uiframemetal-focus"] = true
    tip = wow.MakeGameTooltip()
    if opts.place then
      for _, ring in ipairs(ns.Rings.All()) do ns.Rings.EnsureMacro(ring) end
    end
    assert.is_true(Editor.Open())
    wow.sounds = {}
  end

  after_each(function()
    _G.MOUNTS, _G.PET_JOURNAL, _G.TOY_BOX, _G.MACROS = nil, nil, nil, nil
  end)

  local function W() return Editor.GetWidgets() end
  local function State() return Editor.GetState() end
  local function Frame() return Editor.GetFrame() end
  local function Press(...) for _, key in ipairs({ ... }) do wow.PressKey(key) end end
  local function Saved(i) return SofaboundCharDB.rings.list[i] end
  local function Fire(frame, script, ...) frame.scripts[script](frame, ...) end

  local function Count(id)
    local n = 0
    for _, sound in ipairs(wow.sounds) do if sound.id == id then n = n + 1 end end
    return n
  end

  -- From ring `ring`'s card to the Add picker on its first empty slot. Ring 1 has one slice.
  local function ToPicker(ring)
    ring = ring or 1
    for _ = 2, ring do Press("PADDDOWN") end
    Press("PAD1") -- select it
    Press("PADDRIGHT") -- slot 1
    if ring == 1 then Press("PADDRIGHT") end
    Press("PAD1")
    assert.equal("picker", State().mode)
  end

  local function Footer(i)
    local prompt = W().footer.prompts[i]
    return prompt.icon:IsShown() and { prompt.text:GetText(), prompt.icon.lookEnabled } or nil
  end

  local function ClickDim(target)
    wow.SetMouseOver(target)
    W().dim.scripts.OnMouseUp(W().dim, "LeftButton")
    wow.SetMouseOver()
  end

  local function StickAttached()
    return Frame():IsGamePadStickEnabled() or Frame():GetScript("OnGamePadStick") ~= nil
  end

  describe("the popup (AC1, AC5)", function()
    it("is 360 wide and the editor's height, docked to its top right, with the Add content only", function()
      Init()
      ToPicker()
      local popup = W().popup
      assert.equal("add", Popup.Kind())
      assert.same({ 360, 456 }, { popup:GetSize() })
      assert.same({ "TOPLEFT", Frame(), "TOPRIGHT", 0, 0 }, { popup:GetPoint(1) })
      assert.is_true(W().picker:IsShown())
      assert.equal(W().picker, Popup.Add())
      assert.is_false(W().confirm:IsShown())
      assert.is_false(W().rename:IsShown())
      assert.is_true(W().dim:IsShown())
      assert.same({ OPEN }, { wow.sounds[1].id }) -- the popup's own show sound, and no tab sound
      assert.equal(0, Count(TABS))
    end)

    it("leaves the editor's size and anchor alone, before, during and after, from every category", function()
      Init()
      local size, point = { Frame():GetSize() }, { Frame():GetPoint(1) }
      ToPicker()
      for _, name in ipairs(ORDER) do
        ns.RingEditor.SelectPickerTab(name)
        assert.same(size, { Frame():GetSize() }, name)
        assert.same(point, { Frame():GetPoint(1) }, name)
        assert.equal(1, Frame():GetNumPoints())
        assert.same({ 640, 456 }, size)
      end
      Press("PAD2")
      assert.same(size, { Frame():GetSize() })
      assert.same(point, { Frame():GetPoint(1) })
    end)

    it("keeps the grid, the Style row and the buttons shown, with the target slot above the dim", function()
      Init()
      ToPicker()
      for _, slot in ipairs(W().slots) do assert.is_true(slot:IsVisible()) end
      assert.is_true(W().style:IsVisible())
      for _, button in ipairs(W().buttons) do assert.is_true(button:IsVisible()) end
      local slot, before = W().slots[2], W().slots[1]:GetFrameLevel()
      assert.equal(511, slot:GetFrameLevel())
      assert.is_true(slot:GetFrameLevel() > W().dim:GetFrameLevel())
      assert.is_true(slot:GetFrameLevel() < W().popup:GetFrameLevel())
      assert.equal(before, W().slots[3]:GetFrameLevel())
      assert.is_true(slot.focus:IsShown()) -- the gold glow
      assert.same({ 2 }, (function()
        local out = {}
        for n, s in ipairs(W().slots) do if s.focus:IsShown() then out[#out + 1] = n end end
        return out
      end)())
      Press("PAD2")
      assert.equal(before, slot:GetFrameLevel())
      assert.is_false(slot.focus:IsShown() and slot.targeted == true)
    end)

    it("the target slot has its glow in the mouse style too, with no arrow, indicators or focus glow", function()
      Init({ style = "Mkb" })
      ToPicker()
      assert.equal("picker", State().mode)
      assert.is_true(W().slots[2].focus:IsShown())
      assert.equal(511, W().slots[2]:GetFrameLevel())
      assert.is_false(W().pickerArrow:IsShown())
      assert.is_false(W().arrow:IsShown())
      assert.is_false(W().picker.leftIcon:IsShown())
      assert.is_false(W().picker.rightIcon:IsShown())
      assert.is_false(W().popup.glow:IsShown())
      assert.is_false(StickAttached())
    end)

    it("has the focus glow on the popup, and the editor's off", function()
      Init()
      ToPicker()
      assert.is_true(W().popup.glow:IsShown())
      assert.is_false(Frame().glow:IsShown())
    end)
  end)

  describe("the header, the note and the list inset", function()
    it("shows the category name and 'Add Slice to <ring>' anchored TOP to TOP at y -16 and -40", function()
      Init()
      ToPicker(2)
      local picker = W().picker
      assert.equal("Items", picker.title:GetText())
      assert.equal("Add Slice to " .. ns.Rings.Get("2").names.display, picker.subtitle:GetText())
      assert.same({ "TOP", picker, "TOP", 0, -16 }, { picker.title:GetPoint(1) })
      assert.same({ "TOP", picker, "TOP", 0, -40 }, { picker.subtitle:GetPoint(1) })
      ns.RingEditor.SelectPickerTab("spells")
      assert.equal("Spells", picker.title:GetText())
    end)

    it("names Mounts, Pets, Toys and Macros with Forever's globals and the others with today's labels", function()
      _G.MOUNTS, _G.PET_JOURNAL, _G.TOY_BOX = "Mount Journal", "Pet Journal", "Toy Box"
      _G.MACROS = "Macro List"
      Init()
      ToPicker()
      local want = { Items = "Items", Gear = "Gear", Spells = "Spells", Professions = "Professions",
        Mounts = "Mount Journal", Pets = "Pet Journal", Toys = "Toy Box", Emotes = "Emotes",
        Macros = "Macro List" }
      for i, name in ipairs(ORDER) do
        ns.RingEditor.SelectPickerTab(name)
        assert.equal(want[LABELS[i]], W().picker.title:GetText(), name)
      end
    end)

    it("falls back to English with the globals missing", function()
      Init()
      ToPicker()
      ns.RingEditor.SelectPickerTab("pets")
      assert.equal("Pets", W().picker.title:GetText())
      assert.equal("Pets", ns.RingEditor.PickerTabLabel("pets"))
    end)

    it("puts the list inset at (12, -58) to (-12, 44) with the ScrollList in it, content width less the bar", function()
      Init()
      ToPicker()
      local picker, rowParent = W().picker, W().picker.rows[1]:GetParent()
      assert.equal("InsetFrameTemplate", picker.inset.template)
      assert.same({ "TOPLEFT", picker, "TOPLEFT", 12, -58 }, { picker.inset:GetPoint(1) })
      assert.same({ "BOTTOMRIGHT", picker, "BOTTOMRIGHT", -12, 44 }, { picker.inset:GetPoint(2) })
      assert.equal(picker.inset, rowParent:GetParent())
      assert.same({ 330 - ns.ScrollList.RESERVED, 348 }, { rowParent:GetSize() })
      assert.equal(317, picker.rows[1]:GetWidth())
      assert.same({ "TOPLEFT", picker.inset, "TOPLEFT", 3, -3 }, { rowParent:GetPoint(1) })
    end)

    it("the Gear note shows under the header and the inset starts below it; Items has none", function()
      Init()
      ToPicker()
      local picker = W().picker
      assert.is_false(picker.note:IsShown())
      assert.equal(-58, select(5, picker.inset:GetPoint(1)))
      ns.RingEditor.SelectPickerTab("gear")
      assert.is_true(picker.note:IsShown())
      assert.equal(ns.RingPicker.GEAR_NOTE, picker.note:GetText())
      assert.same({ "TOPLEFT", picker, "TOPLEFT", 12, -70 }, { picker.note:GetPoint(1) })
      assert.equal(-96, select(5, picker.inset:GetPoint(1)))
      assert.equal(310, picker.rows[1]:GetParent():GetHeight())
      local _, _, _, x, y = picker.rows[1]:GetParent():GetPoint(1)
      assert.same({ 3, -3 }, { x, y })
      ns.RingEditor.SelectPickerTab("spells")
      assert.is_false(picker.note:IsShown())
      assert.equal(-58, select(5, picker.inset:GetPoint(1)))
      assert.equal(348, picker.rows[1]:GetParent():GetHeight())
    end)

    it("the note clears the divider (rows 59-66) and subtitle; the inset starts at its end", function()
      local DIVIDER_END = 66
      Init()
      ToPicker()
      wow.toyDefaultFilters = false -- Toys shows the note only under a filter
      wow.toys[201] = { name = "Toy01", icon = 1, owned = true }
      wow.toyFilter = { 201 }
      wow.FireEvent("TOYS_UPDATED")
      wow.AdvanceTime(0)
      local picker = W().picker
      for _, tab in ipairs({ "gear", "toys" }) do
        ns.RingEditor.SelectPickerTab(tab)
        assert.is_true(picker.note:IsShown())
        local noteTop = -select(5, picker.note:GetPoint(1))
        assert.is_true(noteTop > DIVIDER_END)
        assert.is_true(noteTop > -select(5, picker.subtitle:GetPoint(1)))
        assert.equal(noteTop + 26, -select(5, picker.inset:GetPoint(1)))
        assert.equal(310, picker.rows[1]:GetParent():GetHeight())
      end
      ns.RingEditor.SelectPickerTab("spells")
      assert.equal(-58, select(5, picker.inset:GetPoint(1)))
      assert.equal(348, picker.rows[1]:GetParent():GetHeight())
    end)

    it("an empty category shows its line centred in the list and dims A", function()
      Init()
      ToPicker()
      assert.same({ "Add", true }, Footer(1))
      ns.RingEditor.SelectPickerTab("mounts")
      local picker = W().picker
      assert.is_true(picker.empty:IsShown())
      assert.equal(Editor.EMPTY_TEXTS.mounts, picker.empty:GetText())
      assert.same({ "CENTER", picker.inset, "CENTER", 0, 0 }, { picker.empty:GetPoint(1) })
      assert.same({ "Add", false }, Footer(1))
      Press("PAD1") -- nothing to add
      assert.equal("picker", State().mode)
      assert.equal(1, #Saved(1).slices)
    end)
  end)

  describe("Cancel and leaving (AC5, AC4)", function()
    it("is a red 78 x 22 button at the bottom right, and has no Back button anywhere", function()
      Init()
      ToPicker()
      local cancel = W().picker.cancel
      assert.equal("UIPanelButtonTemplate", cancel.template)
      assert.same({ 78, 22 }, { cancel:GetSize() })
      assert.same({ "BOTTOMRIGHT", W().picker, "BOTTOMRIGHT", -11, 13 }, { cancel:GetPoint(1) })
      assert.equal("Cancel", cancel:GetText())
      assert.is_nil(W().back)
      assert.is_nil(Frame().backButton)
    end)

    it("does what B does: back to the slot, the same focus, one button sound", function()
      local function Run1(how)
        Init()
        ToPicker()
        wow.sounds = {}
        if how == "cancel" then W().picker.cancel:Click() else Press("PAD2") end
        local st = State()
        return { st.mode, st.area, st.slot, st.selected, Count(BUTTON), W().popup:IsShown() }
      end
      local viaKey, viaClick = Run1("key"), Run1("cancel")
      assert.same(viaKey, viaClick)
      assert.same({ "browse", "slots", 2, 1, 1, false }, viaKey)
    end)

    it("a click on the dimmed editor goes back to the slot too, with no sound", function()
      for _, target in ipairs({ "slot", "card", "button" }) do
        Init()
        ToPicker()
        wow.sounds = {}
        local at = ({ slot = W().slots[5], card = W().tabs[3], button = W().buttons[1] })[target]
        ClickDim(at)
        assert.equal("browse", State().mode, target)
        assert.same({ "slots", 2 }, { State().area, State().slot }, target)
        assert.equal(0, Count(BUTTON), target)
        assert.is_false(W().popup:IsShown())
        assert.equal(1, #Saved(1).slices)
      end
    end)

    it("is ignored in combat and while the editor is hidden", function()
      Init()
      ToPicker()
      wow.inCombat = true
      W().picker.cancel:Click()
      wow.inCombat = false
      assert.equal("picker", State().mode)
      local cancel = W().picker.cancel
      Frame():Hide()
      State().mode = "picker" -- as if a stale state were left behind
      cancel:Click()
      assert.equal("picker", State().mode)
    end)

    it("Escape and the close X close the whole editor, and the next Open is normal", function()
      Init()
      ToPicker()
      Frame():Hide()
      assert.equal("browse", State().mode)
      assert.is_false(W().popup:IsShown())
      assert.is_true(Editor.Open())
      assert.same({ 640, 456 }, { Frame():GetSize() })
      ToPicker()
      Frame().CloseButton:Click()
      assert.is_false(Editor.IsShown())
      assert.equal(0, Count(BUTTON))
    end)

    it("combat closes it, and a slash edit that drops the ring closes it too", function()
      Init()
      ToPicker()
      wow.FireEvent("PLAYER_REGEN_DISABLED")
      wow.inCombat = true
      assert.is_false(Editor.IsShown())
      assert.is_false(W().popup:IsShown())
      wow.inCombat = false
      Init()
      ToPicker()
      SlashCmdList.SOFABOUND("ring 1 clear")
      assert.equal("browse", State().mode)
      assert.is_false(W().popup:IsShown())
    end)
  end)

  describe("adding (AC6)", function()
    it("A adds the row, closes the popup and focuses the new slot", function()
      Init()
      ToPicker(2)
      wow.sounds = {}
      Press("PADDDOWN", "PAD1") -- Healing Potion
      assert.equal(222, Saved(2).slices[1].id)
      assert.equal("browse", State().mode)
      assert.same({ "slots", 1 }, { State().area, State().slot })
      assert.is_false(W().popup:IsShown())
      assert.is_false(W().dim:IsShown())
      assert.equal(0, Count(BUTTON))
      assert.equal(0, Count(TABS))
      assert.equal(0, #wow.uiErrors)
    end)

    it("a click on a row adds it the same way", function()
      Init()
      ToPicker(2)
      W().picker.rows[3]:Click()
      assert.equal(333, Saved(2).slices[1].id)
      assert.same({ "slots", 1 }, { State().area, State().slot })
    end)

    it("a row already in the ring gives the red refusal and keeps the picker on that row", function()
      Init()
      ToPicker()
      Press("PADDUP")
      assert.equal(1, State().row)
      Press("PAD1")
      assert.equal("picker", State().mode)
      assert.equal(1, State().row)
      assert.equal(1, #wow.uiErrors)
      assert.is_true(W().popup:IsShown())
      assert.equal(1, #Saved(1).slices)
    end)
  end)

  describe("the side tabs (AC6, AC10)", function()
    it("are nine plain buttons at scale 0.75 in order, with the Design's icons, none named or protected", function()
      Init()
      ToPicker()
      local tabs = W().picker.tabs
      assert.equal(9, #tabs)
      for i, tab in ipairs(tabs) do
        assert.equal(ORDER[i], tab.pickerTab)
        assert.equal(tab, W().picker[ORDER[i]])
        assert.equal("Button", tab.frameType)
        assert.equal(0.75, tab:GetScale())
        assert.is_nil(tab:GetName())
        assert.is_nil(tab.template)
        assert.is_false(tab.protected == true)
        assert.is_nil(tab.focus)
        assert.equal(ICONS[i], tab.icon.texture, ORDER[i])
        assert.equal(W().picker, tab:GetParent())
      end
    end)

    it("are 55 x 55 from the atlas (width, height less 5), the first 5 px inside the popup's right edge", function()
      Init()
      ToPicker()
      local tabs = W().picker.tabs
      for _, tab in ipairs(tabs) do assert.same({ 55, 55 }, { tab:GetSize() }) end
      -- Anchor offsets are in the tab's own scale: 5 px, 32 px and a 2 px gap on screen.
      assert.same({ "TOPLEFT", W().picker, "TOPRIGHT", -5 / 0.75, -32 / 0.75 }, { tabs[1]:GetPoint(1) })
      for i = 2, 9 do
        assert.same({ "TOPLEFT", tabs[i - 1], "BOTTOMLEFT", 0, -2 / 0.75 }, { tabs[i]:GetPoint(1) }, i)
      end
    end)

    it("fit with the RB icon in the popup's height: 445.25 of 456 px (spec 042)", function()
      for _, noArt in ipairs({ false, true }) do
        Init({ noArt = noArt })
        ToPicker()
        local picker, bottom = W().picker, 0
        for _, tab in ipairs(picker.tabs) do
          bottom = bottom + (tab:GetHeight() - select(5, tab:GetPoint(1))) * tab:GetScale()
        end
        bottom = bottom + picker.rightIcon:GetHeight()
        assert.is_true(math.abs(bottom - 445.25) < 0.001, tostring(bottom))
        assert.is_true(bottom <= W().popup:GetHeight())
      end
    end)

    it("keep the 50 px they overhang on screen: the popup's clamp reaches 50 px right for Add only", function()
      Init()
      ToPicker()
      assert.same({ 0, 50, 0, 0 }, { W().popup:GetClampRectInsets() })
      Popup.Open("rename")
      assert.is_false(W().popup:IsShown()) -- the dialog is not docked: no clamp inset of its own
      assert.same({ 0, 0, 0, 0 }, { W().dialog:GetClampRectInsets() })
      Popup.Open("add")
      assert.same({ 0, 50, 0, 0 }, { W().popup:GetClampRectInsets() })
      Popup.Open("confirm")
      assert.same({ 0, 0, 0, 0 }, { W().dialog:GetClampRectInsets() })
    end)

    it("are in RingPicker.TABS order, and a click outside picker mode does nothing", function()
      Init()
      ToPicker()
      assert.same(ns.RingPicker.TABS, ns.RingEditorState.PICKER_TABS)
      Press("PAD2")
      assert.equal("browse", State().mode)
      W().picker.pets:Click()
      assert.equal("browse", State().mode)
      assert.equal("items", State().pickerTab)
    end)

    it("take another atlas size: width by height less 5", function()
      Init({ atlas = { width = 60, height = 70 } })
      ToPicker()
      assert.same({ 60, 65 }, { W().picker.tabs[1]:GetSize() })
    end)

    it("draw common-sidetab always, with -selected over it and the icon on the open tab, and -hover on mouse-over",
      function()
      Init()
      ToPicker()
      local items, gear = W().picker.items, W().picker.gear
      for _, tab in ipairs({ items, gear }) do
        assert.equal("common-sidetab", tab.background:GetAtlas())
        assert.equal("BACKGROUND", tab.background.layer)
        assert.is_true(tab.background:IsShown())
        assert.equal("common-sidetab-selected", tab.selectedTexture:GetAtlas())
        assert.equal("OVERLAY", tab.selectedTexture.layer)
        assert.equal("common-sidetab-hover", tab.highlight:GetAtlas())
        assert.equal("HIGHLIGHT", tab.highlight.layer)
        assert.equal("ARTWORK", tab.icon.layer)
        assert.equal("common-sidetab-mask", tab.mask:GetAtlas())
        assert.same({ "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE" },
          { tab.mask.wrapHorizontal, tab.mask.wrapVertical })
        assert.same({ tab.mask }, tab.icon.masks)
        assert.same({ 50, 50 }, { tab.icon:GetSize() })
        assert.same({ 0.03125, 0.96875, 0.03125, 0.96875 }, tab.icon.texCoord)
        assert.same({ "CENTER", tab, "CENTER", -4, 0 }, { tab.icon:GetPoint(1) })
      end
      assert.is_true(items.selectedTexture:IsShown())
      assert.is_false(gear.selectedTexture:IsShown())
      assert.is_true(gear.background:IsShown()) -- the base is never swapped for the selected art
      Press("PADRSHOULDER")
      assert.is_false(items.selectedTexture:IsShown())
      assert.is_true(gear.selectedTexture:IsShown())
      assert.is_true(items.background:IsShown())
      assert.is_true(gear.background:IsShown())
      assert.equal("common-sidetab", gear.background:GetAtlas())
    end)

    it("draw only the open tab selected: open, RB, LB and a click", function()
      Init()
      ToPicker()
      local function Open()
        local out
        for i, tab in ipairs(W().picker.tabs) do
          if tab.selectedTexture:IsShown() then out = (out and out .. "," or "") .. i end
        end
        return out
      end
      assert.equal("1", Open())
      Press("PADRSHOULDER")
      assert.equal("2", Open())
      Press("PADLSHOULDER")
      assert.equal("1", Open())
      W().picker.toys:Click()
      assert.equal("7", Open())
    end)

    it("move the icon by (+1, -1) while pressed, and back on release", function()
      Init()
      ToPicker()
      local tab = W().picker.mounts
      Fire(tab, "OnMouseDown", "LeftButton")
      assert.same({ "CENTER", tab, "CENTER", -3, -1 }, { tab.icon:GetPoint(1) })
      Fire(tab, "OnMouseUp", "LeftButton")
      assert.same({ "CENTER", tab, "CENTER", -4, 0 }, { tab.icon:GetPoint(1) })
      Fire(tab, "OnMouseDown", "RightButton")
      assert.same({ "CENTER", tab, "CENTER", -4, 0 }, { tab.icon:GetPoint(1) })
      assert.equal(1, tab.icon:GetNumPoints())
    end)

    it("show the category's name as the tooltip at Blizzard's ANCHOR_RIGHT place, and hide it on leave", function()
      _G.MOUNTS = "Mount Journal"
      Init()
      ToPicker()
      for i, name in ipairs(ORDER) do
        local tab = W().picker[name]
        Fire(tab, "OnEnter")
        assert.is_true(tip.raw:IsVisible(), name)
        assert.equal(tab, tip.owner, name)
        assert.equal(name == "mounts" and "Mount Journal" or LABELS[i], tip.text, name)
        assert.same({ "BOTTOMLEFT", tab, "TOPRIGHT", -4, -4 }, { tip.raw:GetPoint(1) }, name)
        Fire(tab, "OnLeave")
        assert.is_false(tip.raw:IsVisible(), name)
      end
    end)

    it("hide the tooltip when the popup closes with it showing", function()
      Init()
      ToPicker()
      Fire(W().picker.gear, "OnEnter")
      assert.is_true(tip.raw:IsVisible())
      Press("PAD2")
      assert.is_false(tip.raw:IsVisible())
      assert.is_nil(tip.owner)
    end)

    it("without the art: flat 55 x 55 cells at 0.75, a gold edge on the open one, no mask, and they still work",
      function()
      Init({ noArt = true })
      ToPicker()
      local tabs = W().picker.tabs
      for i, tab in ipairs(tabs) do
        assert.same({ 55, 55 }, { tab:GetSize() }, i)
        assert.equal(0.75, tab:GetScale())
        assert.is_nil(tab.mask)
        assert.is_nil(tab.background:GetAtlas())
        assert.is_nil(tab.selectedTexture:GetAtlas())
        assert.equal(ICONS[i], tab.icon.texture)
        assert.same({ "CENTER", tab, "CENTER", 0, 0 }, { tab.icon:GetPoint(1) })
        assert.equal("HIGHLIGHT", tab.highlight.layer)
      end
      assert.is_true(tabs[1].selectedTexture:IsShown())
      assert.same({ 1, 0.82, 0, 1 }, tabs[1].selectedTexture.colorTexture)
      tabs[3]:Click()
      assert.equal("spells", State().pickerTab)
      assert.is_true(tabs[3].selectedTexture:IsShown())
      assert.is_false(tabs[1].selectedTexture:IsShown())
      Fire(tabs[3], "OnEnter")
      assert.equal("Spells", tip.text)
    end)
  end)

  describe("the LB and RB icons (AC6)", function()
    it("sit centred above the first tab and below the last, 26 px, in the gamepad style", function()
      Init()
      ToPicker()
      local picker = W().picker
      assert.same({ 26, 26 }, { picker.leftIcon:GetSize() })
      assert.same({ 26, 26 }, { picker.rightIcon:GetSize() })
      assert.same({ "BOTTOM", picker.items, "TOP", 0, 0 }, { picker.leftIcon:GetPoint(1) })
      assert.same({ "TOP", picker.macros, "BOTTOM", 0, 0 }, { picker.rightIcon:GetPoint(1) })
      assert.equal("PADLSHOULDER", picker.leftIcon.bindingKey)
      assert.equal("PADRSHOULDER", picker.rightIcon.bindingKey)
      assert.is_true(picker.leftIcon:IsVisible())
      assert.is_true(picker.rightIcon:IsVisible())
      assert.is_false(picker.leftIcon:IsMouseEnabled())
    end)

    it("dim at each end: LB on Items, RB on Macros, both bright between", function()
      Init()
      ToPicker()
      local picker = W().picker
      assert.same({ false, true }, { picker.leftIcon.lookEnabled, picker.rightIcon.lookEnabled })
      Press("PADRSHOULDER")
      assert.same({ true, true }, { picker.leftIcon.lookEnabled, picker.rightIcon.lookEnabled })
      ns.RingEditor.SelectPickerTab("macros")
      assert.same({ true, false }, { picker.leftIcon.lookEnabled, picker.rightIcon.lookEnabled })
      ns.RingEditor.SelectPickerTab("emotes")
      assert.same({ true, true }, { picker.leftIcon.lookEnabled, picker.rightIcon.lookEnabled })
    end)

    it("are hidden outside the gamepad style, and come back with it", function()
      Init()
      ToPicker()
      wow.SetInputStyle("Mkb")
      wow.FireEvent("GAME_PAD_ACTIVE_CHANGED", false)
      assert.equal("picker", State().mode)
      assert.is_false(W().picker.leftIcon:IsVisible())
      assert.is_false(W().picker.rightIcon:IsVisible())
      wow.SetInputStyle("Gamepad")
      wow.FireEvent("GAME_PAD_ACTIVE_CHANGED", true)
      assert.is_true(W().picker.leftIcon:IsVisible())
    end)
  end)

  describe("changing category (AC6, AC18)", function()
    it("plays the tab sound once from LB, from RB and from a click", function()
      Init()
      ToPicker()
      wow.sounds = {}
      Press("PADRSHOULDER")
      assert.equal(1, Count(TABS))
      assert.equal("gear", State().pickerTab)
      Press("PADLSHOULDER")
      assert.equal(2, Count(TABS))
      assert.equal("items", State().pickerTab)
      W().picker.pets:Click()
      assert.equal(3, Count(TABS))
      assert.equal("pets", State().pickerTab)
      assert.equal(3, #wow.sounds)
    end)

    it("plays none at an end, on the open tab, on opening, or when the click is refused", function()
      Init()
      ToPicker()
      wow.sounds = {}
      Press("PADLSHOULDER") -- Items is the first
      W().picker.items:Click() -- already open
      assert.equal(0, Count(TABS))
      for _ = 1, 8 do Press("PADRSHOULDER") end
      assert.equal("macros", State().pickerTab)
      assert.equal(8, Count(TABS))
      Press("PADRSHOULDER") -- Macros is the last
      W().picker.macros:Click()
      assert.equal(8, Count(TABS))
      wow.inCombat = true
      W().picker.items:Click()
      wow.inCombat = false
      assert.equal(8, Count(TABS))
      assert.equal("macros", State().pickerTab)
    end)

    it("A, B and the tab's own movement keys play no tab sound", function()
      Init()
      ToPicker()
      wow.sounds = {}
      Press("PADDDOWN", "PADDUP")
      assert.equal(0, Count(TABS))
      Press("PAD2")
      assert.equal(0, Count(TABS))
      assert.equal(1, Count(BUTTON))
    end)

    it("a tab change starts at row 1 and keeps LB/RB without wrapping", function()
      Init()
      ToPicker()
      Press("PADDDOWN")
      assert.equal(3, State().row)
      Press("PADRSHOULDER")
      assert.equal(1, State().row)
      Press("PADLSHOULDER", "PADLSHOULDER")
      assert.equal("items", State().pickerTab)
    end)
  end)

  describe("the category it opens on (behavior 10)", function()
    local function SavedSnapshot()
      return { Copy(SofaboundDB), Copy(SofaboundCharDB) }
    end

    it("is Items the first time, with nothing new saved by changing category", function()
      Init()
      local before = SavedSnapshot()
      ToPicker()
      assert.equal("items", State().pickerTab)
      Press("PADRSHOULDER", "PADRSHOULDER")
      Press("PAD2")
      assert.same(before, SavedSnapshot())
    end)

    it("is the last category used after adding, B and Cancel", function()
      Init()
      ToPicker(2)
      ns.RingEditor.SelectPickerTab("spells")
      Press("PAD1") -- adds Renew to ring 2
      assert.equal(8, Saved(2).slices[1].id)
      Press("PADDRIGHT", "PAD1")
      assert.equal("picker", State().mode)
      assert.equal("spells", State().pickerTab)
      Press("PAD2")
      Press("PAD1")
      assert.equal("spells", State().pickerTab)
      W().picker.cancel:Click()
      Press("PAD1")
      assert.equal("spells", State().pickerTab)
      ClickDim(W().slots[7])
      Press("PAD1")
      assert.equal("spells", State().pickerTab)
    end)

    it("stays after a change of ring", function()
      Init()
      ToPicker(2)
      ns.RingEditor.SelectPickerTab("toys")
      Press("PAD2")
      Press("PADLEFT", "PADRSHOULDER") -- the cards, then ring 3
      assert.equal(3, State().selected)
      Press("PADRIGHT", "PAD1")
      assert.equal("picker", State().mode)
      assert.equal("toys", State().pickerTab)
    end)

    it("is kept when Place hides the window and B brings it back", function()
      Init({ place = true })
      ToPicker(2)
      Press("PADRSHOULDER", "PADRSHOULDER")
      assert.equal("spells", State().pickerTab)
      Press("PAD2", "PAD4")
      assert.is_false(Frame():IsShown())
      assert.is_true(Editor.IsShown())
      Press("PAD2")
      assert.is_true(Frame():IsShown())
      Press("PAD1")
      assert.equal("picker", State().mode)
      assert.equal("spells", State().pickerTab)
    end)

    it("is kept after a placement that returns to the editor", function()
      Init({ place = true })
      ToPicker(2)
      Press("PADRSHOULDER", "PADRSHOULDER", "PAD2", "PAD4")
      assert.is_false(Frame():IsShown())
      Press("PADDLEFT") -- places on the first action bar slot and ends
      local macro = _G.GetMacroIndexByName(ns.RingData.Names("2").macro)
      assert.same({ [ns.RingBarActions.StorageSlot(1, 1)] = { type = "macro", id = macro } }, wow.actions)
      assert.is_true(Frame():IsShown())
      Press("PAD1")
      assert.equal("picker", State().mode)
      assert.equal("spells", State().pickerTab)
    end)

    it("starts on Items after the editor closes and reopens", function()
      Init()
      ToPicker(2)
      ns.RingEditor.SelectPickerTab("pets")
      Press("PAD2")
      Editor.Close()
      assert.is_true(Editor.Open())
      assert.equal("items", State().pickerTab)
      ToPicker()
      assert.equal("items", State().pickerTab)
    end)

    it("is Items again after Escape and a reopen", function()
      Init()
      ToPicker()
      Press("PADRSHOULDER")
      Frame():Hide()
      assert.is_true(Editor.Open())
      ToPicker()
      assert.equal("items", State().pickerTab)
    end)

    it("focuses the first row that isn't already in the ring, else row 1", function()
      Init()
      ToPicker()
      assert.equal(2, State().row) -- ring 1 holds Conjured Bread, row 1
      Press("PAD2")
      Init()
      ToPicker(2) -- an empty ring: row 1
      assert.equal(1, State().row)
      Init({ rings = { { id = "1", slices = { Item(111), Item(222), Item(333) } } } })
      Press("PAD1")
      State().area, State().slot = "slots", 4
      Press("PAD1")
      assert.equal("picker", State().mode)
      assert.equal(1, State().row) -- every row is in the ring
    end)

    it("the arrow and the band follow that row in the gamepad style", function()
      Init()
      ToPicker()
      assert.equal(W().picker.rows[2], select(2, W().pickerArrow:GetPoint(1)))
      assert.is_true(W().picker.rows[2].band:IsShown())
      assert.is_false(W().picker.rows[1].band:IsShown())
    end)
  end)

  describe("the right stick and the popup closing (AC6)", function()
    local function Closers()
      return {
        B = function() Press("PAD2") end,
        Cancel = function() W().picker.cancel:Click() end,
        dim = function() ClickDim(W().slots[1]) end,
        add = function() Press("PADDDOWN", "PAD1") end,
        Escape = function() Frame():Hide() end,
        close = function() Editor.Close() end,
        ["ring deleted"] = function() ns.Rings.Delete("1") end,
        ["ring cleared"] = function() SlashCmdList.SOFABOUND("ring 2 clear") end,
      }
    end

    for name in pairs(Closers()) do
      it("releases the stick when the popup closes by " .. name, function()
        Init()
        ToPicker(name == "ring cleared" and 2 or 1)
        assert.is_true(StickAttached())
        Closers()[name]()
        assert.is_false(StickAttached(), name)
        assert.is_false(W().popup:IsShown())
        assert.is_false(W().pickerArrow:IsShown())
      end)
    end

    it("attaches again when the picker reopens", function()
      Init()
      ToPicker()
      Press("PAD2")
      assert.is_false(StickAttached())
      Press("PAD1")
      assert.is_true(StickAttached())
    end)
  end)

  describe("a change from outside while it is open (AC5)", function()
    it("deleting the last of several rings puts the focus on the card now selected", function()
      Init()
      ToPicker(3)
      assert.equal(3, State().selected)
      ns.Rings.Delete("3")
      assert.equal("browse", State().mode)
      assert.is_false(W().popup:IsShown())
      assert.equal(2, State().selected)
      assert.same({ "tabs", 2 }, { State().area, State().tab })
    end)

    it("deleting the only ring puts the focus on New Ring", function()
      Init({ rings = { { id = "1", slices = { Item(111) } } } })
      ToPicker()
      assert.equal("picker", State().mode)
      ns.Rings.Delete("1")
      assert.equal("browse", State().mode)
      assert.is_false(W().popup:IsShown())
      assert.same({ "tabs", 1 }, { State().area, State().tab })
    end)

    it("the ring changing under it (another slice added) leaves the picker open", function()
      Init()
      ToPicker(2)
      assert.is_true(ns.Rings.AddEntry(ns.Rings.Get("3"), "item", 222))
      assert.equal("picker", State().mode)
      assert.is_true(W().popup:IsShown())
    end)
  end)

  describe("who else depends on it", function()
    it("RingEditor.IsShown stays true with the popup open, the keys stay bound, and no global frame is made", function()
      local before = {}
      for key in pairs(_G) do before[key] = true end
      Init()
      ToPicker()
      assert.is_true(Editor.IsShown())
      assert.is_true(wow.overrideBindings[Editor.GetOwner()] ~= nil)
      for key in pairs(_G) do
        if type(key) == "string" and key:find("^Sofabound") and not before[key] then
          assert.is_truthy(key:find("^SofaboundRing_"), key)
        end
      end
      for _, tab in ipairs(W().picker.tabs) do assert.is_nil(tab:GetName()) end
      assert.is_nil(W().picker.leftIcon:GetName())
    end)

    it("a drop of an item on a slot closes the picker, then lands in browse", function()
      Init()
      ToPicker(2)
      wow.SetCursor("item", 222)
      assert.is_true(ns.RingEditorDrag.Drop("slots", 1))
      assert.equal("browse", State().mode)
      assert.is_false(W().popup:IsShown())
      assert.equal(222, Saved(2).slices[1].id)
    end)

    it("the footer says A Add, B Back and one LB/RB Category prompt", function()
      Init()
      ToPicker()
      assert.same({ "Add", true }, Footer(1))
      assert.same({ "Back", true }, Footer(5))
      assert.same({ "Category", true }, Footer(4))
    end)
  end)
end)
