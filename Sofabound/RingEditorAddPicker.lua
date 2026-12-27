-- The ring editor's Add slice picker (spec 011 T8, 015, 033 T8). It is the "add" content of the docked
-- popup (RingEditorPopup.lua), drawn while the editor state's mode is "picker". Nine categories (Items,
-- Gear, Spells, Professions, Mounts, Pets, Toys, Emotes, Macros) are icon side tabs down the popup's right edge,
-- stepped with LB/RB (no wrap) or clicked. Its rows come from RingPicker, are built when the picker opens
-- or its category changes, and again when a bag, spell, item-data or collection event arrives
-- (RingEditor.lua coalesces those events to one redraw per frame and calls RebuildAddPickerRows). A rebuild
-- keeps the focused row by kind and id. It opens on the last category used since the editor opened
-- (state.pickerTab), on the first row not already in the ring.
-- When RingPicker.Note(tab) has text (the Toys tab under a Toy Box filter, and always on Gear and
-- Macros), the note shows under the header and the list inset starts below it; it is never a row. Adding
-- goes through Rings.AddEntry; a refusal shows red (ns.ShowError, spec 032) and keeps the picker.
--
-- Scrolling (spec 020): the rows are children of a ScrollList's clip frame (ScrollList.lua owns all
-- the scroll maths, the bar and the mouse scroll). The list position is a pixel offset, so a row can
-- sit half cut off; enough row widgets cover the view at any offset, and a widget whose row is entirely
-- outside the view is hidden. The D-pad moves the focus and then scrolls just enough to show it fully. A
-- mouse scroll or a thumb drag leaves the focus alone while it stays fully visible; when it is cut off,
-- the focus moves to the fully visible row nearest the middle.
-- Right stick (spec 020 T4): while the picker is shown, out of combat and in the gamepad style, the list's
-- stick driver (ScrollList AttachStick) is attached to the editor frame. It scrolls the list smoothly and
-- keeps the camera still. After each stick step the focus is the fully visible row nearest the middle. The
-- stick is released when any of those stops: DrawPicker re-checks on every redraw (mouse mode arrives as a
-- redraw), the content's OnHide covers the popup closing any way, and every close path goes through
-- ResetAddPicker.
--
-- Focus and mouse-over looks (spec 024): each row has one highlight (the gray band when the atlas is
-- missing), shown for the focus look or the mouse, as RingEditor.lua's "Focus and mouse-over looks"
-- describes. The focus look (highlight and arrow) shows only in controller mode and picker mode, with the
-- picker visible, on the widget showing the focused row. The arrow is ChoiceBox's pointer, a child of the
-- content (not of the clip frame, which would cut it off), above the rows. Every draw of the rows places it,
-- so it follows the row and never restarts while the focus stays on the same entry.
--
-- Side tabs (spec 033): plain Buttons at scale 0.75 on Blizzard's Collections tab art; no template is
-- inherited. They take no controller focus. LB/RB key icons sit above the first and below the last.
--
-- This file shares the editor's internals through ns.RingEditorInternal (made by RingEditor.lua,
-- which loads first). It adds functions and constants to that table and to ns.RingEditor at load time,
-- and reads the editor's changing values (state, window frame) through the table's accessors at call
-- time, never copied.
--
-- The rules of RingEditor.lua apply here too: the picker works out of combat only (every mouse
-- click is ignored in combat, while the editor is hidden and outside picker mode), it is made of
-- insecure frames only (no secure or action-button template), it never touches key bindings, and
-- nothing here calls, hooks or reads Blizzard's gamepad frame manager, binding manager or binding
-- groups.
local _, ns = ...

local ipairs, tostring, type, pcall = ipairs, tostring, type, pcall
local InCombatLockdown, CreateFrame = InCombatLockdown, CreateFrame

local RingEditorState = ns.RingEditorState
local RingEditor = ns.RingEditor
local Internal = ns.RingEditorInternal
local ControllerUI, ChoiceBox = ns.ControllerUI, ns.ChoiceBox
local Art, Tooltip, WindowParts = ns.RingEditorArt, ns.RingEditorTooltip, ns.WindowParts

RingEditor.NO_ITEMS_TEXT = "No usable items in your bags."
RingEditor.NO_SPELLS_TEXT = "No spells to add."
-- The empty line for each picker tab (RingPicker.TABS names).
RingEditor.EMPTY_TEXTS = {
  items = RingEditor.NO_ITEMS_TEXT,
  gear = "No usable gear to show.",
  spells = RingEditor.NO_SPELLS_TEXT,
  professions = "No professions learned.",
  mounts = "No mounts collected.",
  pets = "No pets collected.",
  toys = "No toys to show.",
  emotes = "No emotes to show.",
  macros = "No macros to show.",
}
RingEditor.PICKER_TAB_LABELS = {
  items = "Items", gear = "Gear", spells = "Spells", professions = "Professions", mounts = "Mounts",
  pets = "Pets", toys = "Toys", emotes = "Emotes", macros = "Macros",
}
-- Forever's Collections tab names, and the game menu's name for macros.
local TAB_GLOBALS = { mounts = "MOUNTS", pets = "PET_JOURNAL", toys = "TOY_BOX", macros = "MACROS" }

--- The name of picker category `name`: the tab's tooltip and the header's title.
function RingEditor.PickerTabLabel(name)
  local fallback = RingEditor.PICKER_TAB_LABELS[name]
  if TAB_GLOBALS[name] then return ns.Util.Text(_G, TAB_GLOBALS[name], fallback) end
  return fallback
end

-- The note can't sit right under the subtitle: the popup's top border art has a divider at 59-66 px.
-- Layout (pixels, from the popup's top left; insetRight and insetBottom from its bottom right). The row sizes
-- copy the Mount Journal's list button (Blizzard_MountCollection.xml:80-190).
local PICKER = {
  titleY = -16, subtitleY = -40, titleFont = "GameFontNormalLarge", subtitleFont = "GameFontHighlightSmall",
  subtitle = "Add Slice to %s", noteFont = "GameFontDisableSmall", noteY = -70, noteH = 26, noteLines = 2,
  insetX = 12, insetY = -58, insetRight = -12, insetBottom = 44, width = 360, listMargin = 3,
  rowH = 46, sound = "UI_TOYBOX_TABS",
  iconSize = 38, bgX = 42, nameGap = 10, nameRight = 6, nameLines = 2, countInset = 2,
  inRingX = -10, inRingReserve = 50, -- the "In Ring" text's room at the row's right end
  rowArt = "PetList-ButtonBackground", rowHighlight = "PetList-ButtonHighlight",
  nameFont = "GameFontNormal", inRingNameFont = "GameFontDisable", inRingFont = "GameFontDisableSmall",
  countFont = "NumberFontNormal", inRingText = "In Ring", inRingAlpha = 0.25,
}
local INSET_W = PICKER.width - PICKER.insetX + PICKER.insetRight
local INSET_H = Internal.HEIGHT + PICKER.insetY - PICKER.insetBottom -- with no note
local PICKER_ROW_H = PICKER.rowH
-- The list sits inside the inset's border, like Blizzard's journals.
local LIST_W = INSET_W - 2 * PICKER.listMargin
local LIST_H = INSET_H - 2 * PICKER.listMargin
-- A half-scrolled list shows a part of one more row: whole rows plus two.
local PICKER_WIDGETS = (LIST_H - LIST_H % PICKER_ROW_H) / PICKER_ROW_H + 2
local PICKER_ROW_W = LIST_W - ns.ScrollList.RESERVED
local PICKER_NAME_W = PICKER_ROW_W - PICKER.iconSize - PICKER.nameGap - PICKER.nameRight

-- Side tabs at scale 0.75 (spec 042): Blizzard_SharedXML/Mainline/SharedUIPanelTemplates.lua:309-352, .xml:1008-1053,
-- and iconX from Blizzard_SharedXML/Camelot/SharedUIPanelTemplates.lua:11-14. top, inside, gap and keySize are screen
-- pixels; icon*, flat* and press are in the tab's own scale, like its anchor offsets (AnchorTab divides by the scale).
-- Down the popup's 456 px: top 32 (LB icon) + 9 tabs x 41.25 + 8 gaps x 2 + 26 (RB icon) = 445.25.
local TAB = {
  scale = 0.75, maskWrap = "CLAMPTOBLACKADDITIVE", top = 32, inside = 5, gap = 2, keySize = 26,
  flatW = 55, flatH = 55, -- unscaled cells without the atlas (41.25 on screen)
  iconSize = 50, iconX = -4, iconY = 0, flatIconX = 0, press = 1,
  tooltip = { "BOTTOMLEFT", "TOPRIGHT", -4, -4 }, -- Blizzard's ANCHOR_RIGHT (-4, -4)
  atlas = { background = "common-sidetab", selected = "common-sidetab-selected",
    hover = "common-sidetab-hover", mask = "common-sidetab-mask" },
  flat = { edge = { 1, 0.82, 0, 1 }, background = { 0.08, 0.08, 0.08, 1 }, hover = { 1, 1, 1, 0.15 }, edgeWidth = 2 },
  texCoord = { 0.03125, 0.96875, 0.03125, 0.96875 },
}
local TAB_ICONS = {
  items = "Interface/Icons/Inv_misc_bag_08",
  gear = "Interface/ICONS/UI_Transmog_ShowEquippedGear",
  spells = "Interface/Icons/INV_Misc_Book_09",
  professions = "Interface/ICONS/INV_SideTab_Professions_c60",
  mounts = "Interface/ICONS/INV_Horse3Saddle008_Chestnut",
  pets = "Interface/ICONS/INV_ArfusPet_Classic",
  toys = "Interface/ICONS/INV_SideTab_ToyBox_c60",
  emotes = 3750314,
  macros = "Interface/Icons/INV_Misc_Note_02",
}

local picker                 -- the popup's "add" content, made by NewPicker
local pickerRows = {}        -- RingPicker rows for the open picker (empty otherwise)
local pickerRowsTab = nil    -- the picker tab those rows were built for
local list                   -- the ScrollList holding the rows, made by NewPicker
local pickerNote = nil       -- RingPicker.Note text for the open tab, or nil
local laidOutNote = nil      -- whether the inset was last laid out for a note

local function State() return Internal.State() end

---------------------------------------------------------------------------
-- Picker rows
---------------------------------------------------------------------------
--- Puts the list inset below the note when there is one, and sizes the list to it.
local function LayoutList(hasNote)
  hasNote = hasNote and true or false
  if laidOutNote == hasNote then return end
  laidOutNote = hasNote
  local shift = hasNote and PICKER.insetY - (PICKER.noteY - PICKER.noteH) or 0
  picker.inset:ClearAllPoints()
  picker.inset:SetPoint("TOPLEFT", picker, "TOPLEFT", PICKER.insetX, PICKER.insetY - shift)
  picker.inset:SetPoint("BOTTOMRIGHT", picker, "BOTTOMRIGHT", PICKER.insetRight, PICKER.insetBottom)
  list:SetSize(LIST_W, LIST_H - shift)
end

--- The first row that isn't already in the ring, else 1.
local function FirstAddable()
  for i, row in ipairs(pickerRows) do
    if not row.disabled then return i end
  end
  return 1
end

--- Builds the rows for the picker's current tab for `ring`. The focused row stays on the same
-- kind and id when it still exists; a category change (or a vanished row) starts at row 1, and `opening`
-- starts at the first row that can be added.
local function RebuildPickerRows(ring, opening)
  local state = State()
  local focused = pickerRowsTab == state.pickerTab and pickerRows[state.row] or nil
  pickerRows = ns.RingPicker.Rows(state.pickerTab, ring and ring.record.slices)
  pickerRowsTab = state.pickerTab
  pickerNote = ns.RingPicker.Note(state.pickerTab)
  state.row = opening and FirstAddable() or 1
  if focused then
    for i, row in ipairs(pickerRows) do
      if row.kind == focused.kind and row.id == focused.id then
        state.row = i
        break
      end
    end
  end
  if list then
    LayoutList(pickerNote ~= nil)
    list:SetContentHeight(#pickerRows * PICKER_ROW_H)
    if not focused then list:SetOffset(0) end -- a new tab starts at the top
  end
end

---------------------------------------------------------------------------
-- Drawing
---------------------------------------------------------------------------
-- Scrolls just enough to show the focused row fully (it does nothing when it already is).
local function ScrollToFocus()
  local offset = list:GetOffset()
  list:SetOffset(ns.ScrollList.OffsetToShow(State().row, PICKER_ROW_H, offset, list:GetViewHeight(),
    list:GetMaxOffset()), "code")
end

-- Rows are pooled: this sets every part of the in-ring look, or puts each back to the normal one.
local function DrawInRing(widget, inRing)
  local alpha = inRing and PICKER.inRingAlpha or 1
  widget.icon:SetDesaturated(inRing)
  widget.icon:SetAlpha(alpha)
  widget.count:SetAlpha(alpha)
  widget.name:SetFontObject(inRing and PICKER.inRingNameFont or PICKER.nameFont)
  widget.name:SetWidth(inRing and PICKER_NAME_W - PICKER.inRingReserve or PICKER_NAME_W)
  widget.inRing:SetShown(inRing)
end

local function DrawPickerRow(widget, row, index)
  if not row then
    widget.rowIndex = nil
    widget:Hide()
    WindowParts.ClearHover(widget, WindowParts.DrawBand) -- whether or not the client runs its OnHide
    return
  end
  widget.rowIndex = index
  widget.icon:SetTexture(row.icon)
  widget.name:SetText(row.name)
  widget.count:SetText(row.count and row.count > 1 and tostring(row.count) or "")
  DrawInRing(widget, row.disabled and true or false)
  widget:Show()
end

--- The focus look (see the top of this file): the band on the widget showing the focused row and the
-- arrow beside it, in controller mode and picker mode with the picker visible. Otherwise, or with no
-- such widget (an empty tab, or the row scrolled out), no band for focus and no arrow.
local function DrawPickerFocus()
  local state = State()
  local target
  if picker:IsVisible() and state.mode == "picker" and Internal.ShowsFocus() then
    for _, widget in ipairs(picker.rows) do
      if widget:IsVisible() and widget.rowIndex == state.row then target = widget end
    end
  end
  for _, widget in ipairs(picker.rows) do
    widget.focusLook = widget == target or nil
    WindowParts.DrawBand(widget)
  end
  if target then
    picker.arrow:ClearAllPoints()
    picker.arrow:SetPoint("LEFT", target, "LEFT", Internal.ROW_ARROW_X, 0)
  end
  ChoiceBox.ShowPointer(picker.arrow, target ~= nil)
end

--- Hides and stops the arrow, clears every row's band and hover, and drops a tab's tooltip (the picker is
-- hidden or reset).
local function ClearPickerLooks()
  if not picker then return end
  ChoiceBox.ShowPointer(picker.arrow, false)
  for _, widget in ipairs(picker.rows) do WindowParts.ClearLook(widget, WindowParts.DrawBand) end
  for _, tab in ipairs(picker.tabs) do Tooltip.Hide(tab) end
end

-- Places and fills the row widgets for the list's current offset: widget i shows the row at the top
-- of the view plus i - 1. A row entirely outside the view (or past the last row) is hidden. Then the
-- focus look, which follows the row.
local function DrawPickerRows()
  local offset, view = list:GetOffset(), list:GetViewHeight()
  local first = (offset - offset % PICKER_ROW_H) / PICKER_ROW_H + 1
  local clip = list:GetClip()
  for i, widget in ipairs(picker.rows) do
    local index = first + i - 1
    local top = (index - 1) * PICKER_ROW_H
    widget:SetPoint("TOPLEFT", clip, "TOPLEFT", 0, -top + offset)
    local inView = top < offset + view and top + PICKER_ROW_H > offset
    DrawPickerRow(widget, inView and pickerRows[index] or nil, index)
  end
  DrawPickerFocus()
end

-- Attaches the right stick while the editor is shown in picker mode, out of combat, with the
-- controller looks on; releases it otherwise. Without focus the stick is the player's.
local function SyncStick()
  local frame = Internal.Frame()
  local wanted = frame ~= nil and frame:IsShown() and State().mode == "picker" and picker:IsShown()
    and not InCombatLockdown() and Internal.ShowsFocus()
  if wanted then
    list:AttachStick(frame)
  else
    list:DetachStick()
  end
end

local function PickerTabIndex(name)
  for i, tab in ipairs(RingEditorState.PICKER_TABS) do
    if tab == name then return i end
  end
  return 1
end

--- The LB / RB icons: with the controller looks only, each dimmed when its direction can't move.
local function DrawIndicators(state)
  local index, show = PickerTabIndex(state.pickerTab), Internal.ShowsFocus()
  picker.leftIcon:SetShown(show)
  picker.rightIcon:SetShown(show)
  if not show then return end
  ControllerUI.SetIconLook(picker.leftIcon, index > 1)
  ControllerUI.SetIconLook(picker.rightIcon, index < #RingEditorState.PICKER_TABS)
end

local function DrawHeader(state, ring)
  picker.title:SetText(RingEditor.PickerTabLabel(state.pickerTab) or "")
  picker.subtitle:SetText(PICKER.subtitle:format(ring.names.display))
  for _, tab in ipairs(picker.tabs) do tab.selectedTexture:SetShown(state.pickerTab == tab.pickerTab) end
  DrawIndicators(state)
end

local function DrawPicker(ring)
  local state = State()
  local Popup = ns.RingEditorPopup
  Popup.Open("add", nil, Internal.HEIGHT, true)
  Popup.SetRaised(Internal.Slots()[state.slot])
  -- This note follows a setting, so it's read at each draw. The others only change with their rows.
  if state.pickerTab == "macros" then pickerNote = ns.RingPicker.Note("macros") end
  LayoutList(pickerNote ~= nil)
  ScrollToFocus()
  DrawHeader(state, ring)
  picker.note:SetText(pickerNote or "")
  picker.note:SetShown(pickerNote ~= nil)
  DrawPickerRows()
  picker.empty:SetShown(#pickerRows == 0)
  picker.empty:SetText(RingEditor.EMPTY_TEXTS[state.pickerTab] or RingEditor.NO_ITEMS_TEXT)
  SyncStick()
end

---------------------------------------------------------------------------
-- Actions (from RingEditorState.Handle)
---------------------------------------------------------------------------
local ACTIONS = Internal.ACTIONS

-- The picker (T8). The state has already switched to picker mode (row 1, the last category used).
function ACTIONS.openPicker(_, rings)
  local ring = Internal.SelectedRing(rings)
  if not ring or Internal.SliceCount(ring) >= RingEditorState.SLOTS then
    Internal.ToBrowse()
    return
  end
  Internal.SetModeTarget(ring)
  pickerRowsTab = nil
  RebuildPickerRows(ring, true)
end

function ACTIONS.pickerAdd(action, rings)
  local state = State()
  local ring, row = Internal.SelectedRing(rings), pickerRows[action.row]
  if not ring or not row then
    Internal.ToBrowse()
    return
  end
  local ok, message = Internal.Rings().AddEntry(ring, row.kind, row.id)
  if ok then
    Internal.ToBrowse()
    RingEditorState.FocusSlot(state, Internal.SliceCount(ring))
    return
  end
  ns.ShowError(message)
  -- Stay in the picker, on the same tab and row (the state left it for browse).
  state.mode = "picker"
  RebuildPickerRows(ring)
end

-- The state returns this only when the category really changed, from LB, RB or a click.
function ACTIONS.pickerTab(_, rings)
  Art.PlaySound(PICKER.sound)
  RebuildPickerRows(Internal.SelectedRing(rings))
end

function ACTIONS.closePicker()
  Internal.ToBrowse()
end

--- A mouse click on picker tab `name`: opens it (only while shown, out of combat, in picker mode).
function RingEditor.SelectPickerTab(name)
  local frame, state = Internal.Frame(), State()
  if not frame or not frame:IsShown() or InCombatLockdown() or state.mode ~= "picker" then return end
  local rings = Internal.LiveRings()
  Internal.Sync(rings)
  state = State()
  if state.mode ~= "picker" then return end
  local action = RingEditorState.SetPickerTab(state, name)
  if action then Internal.RunAction(action, rings) end
  RingEditor.Refresh()
end

--- A mouse click on a picker row widget (it knows which row it shows): focus it and act like A.
local function OnPickerRowClick(widget)
  local frame, state = Internal.Frame(), State()
  if not frame or not frame:IsShown() or InCombatLockdown() or state.mode ~= "picker" then return end
  local index = widget.rowIndex
  if not index or not pickerRows[index] then return end
  state.row = index
  RingEditor.Handle("A")
end

---------------------------------------------------------------------------
-- Frames (created with the editor window, on its first Open)
---------------------------------------------------------------------------
-- A picker row is a Mount Journal list row: the icon at the left, outside the background, which starts
-- at bgX and ends at the list's content width (never under the scroll bar). The highlight (or the gray
-- band) shows for focus and mouse-over, over the background and under the text.
local function NewRowArt(row)
  row.bg = row:CreateTexture(nil, "BACKGROUND", nil, 0)
  row.bg:SetPoint("TOPLEFT", row, "TOPLEFT", PICKER.bgX, 0)
  row.bg:SetPoint("BOTTOMRIGHT", row, "BOTTOMRIGHT", 0, 0)
  WindowParts.SetArt(row.bg, PICKER.rowArt, Internal.CELL_COLOR)
  if ControllerUI.HasAtlas(PICKER.rowHighlight) then
    row.band = row:CreateTexture(nil, "BACKGROUND", nil, 1)
    row.band:SetAtlas(PICKER.rowHighlight)
    row.band:Hide()
  else
    row.band = ChoiceBox.NewBand(row, "BACKGROUND", 1)
  end
  row.band:ClearAllPoints()
  row.band:SetPoint("TOPLEFT", row, "TOPLEFT", PICKER.bgX, 0)
  row.band:SetPoint("BOTTOMRIGHT", row, "BOTTOMRIGHT", 0, 0)
end

local function NewRowText(row)
  row.name = row:CreateFontString(nil, "OVERLAY", PICKER.nameFont)
  row.name:SetPoint("LEFT", row.icon, "RIGHT", PICKER.nameGap, 1)
  row.name:SetWidth(PICKER_NAME_W)
  row.name:SetMaxLines(PICKER.nameLines)
  row.name:SetJustifyH("LEFT")
  row.count = row:CreateFontString(nil, "OVERLAY", PICKER.countFont)
  row.count:SetPoint("BOTTOMRIGHT", row.icon, "BOTTOMRIGHT", -PICKER.countInset, PICKER.countInset)
  row.inRing = row:CreateFontString(nil, "OVERLAY", PICKER.inRingFont)
  row.inRing:SetPoint("RIGHT", row, "RIGHT", PICKER.inRingX, 0)
  row.inRing:SetText(PICKER.inRingText)
  row.inRing:Hide()
end

local function NewPickerRow(i)
  local row = CreateFrame("Button", nil, list:GetClip())
  row:SetSize(list:GetRowWidth(), PICKER_ROW_H)
  row:SetPoint("TOPLEFT", list:GetClip(), "TOPLEFT", 0, -(i - 1) * PICKER_ROW_H)
  NewRowArt(row)
  WindowParts.AddHover(row, WindowParts.DrawBand)
  row.icon = row:CreateTexture(nil, "ARTWORK")
  row.icon:SetSize(PICKER.iconSize, PICKER.iconSize)
  row.icon:SetPoint("LEFT", row, "LEFT", 0, 0)
  NewRowText(row)
  row:SetScript("OnClick", function() OnPickerRowClick(row) end)
  return row
end

-- A scroll from the mouse (ScrollList.lua owns the input), a thumb drag or the right stick.
-- Mouse: keep the focus while it is fully visible, else move it to the fully visible row nearest
-- the middle. Stick: the focus always becomes that row (Blizzard's rule after a stick step).
-- Scrolls from code (focus following, rebuilds) never come here: DrawPicker redraws.
local function OnListScroll(_, source)
  if (source ~= "mouse" and source ~= "stick") or State().mode ~= "picker" then return end
  local focus = State().row
  local shown = source == "mouse" and ns.ScrollList.OffsetToShow(focus, PICKER_ROW_H, list:GetOffset(),
    list:GetViewHeight(), list:GetMaxOffset()) == list:GetOffset()
  if not shown then
    local nearest = ns.ScrollList.ClosestToCentre(#pickerRows, PICKER_ROW_H, list:GetOffset(), list:GetViewHeight())
    if nearest and nearest ~= focus then
      State().row = nearest
      RingEditor.Refresh()
      return
    end
  end
  DrawPickerRows()
end

---------------------------------------------------------------------------
-- Side tabs
---------------------------------------------------------------------------
--- The tab art's size: the atlas's width by its height less 5 (the stacked tabs' visible part), or the flat
-- cell's. Returns the width, the height and whether the art is all there.
local function TabArt()
  local atlases = TAB.atlas
  local info
  if ControllerUI.HasAtlas(atlases.background) and ControllerUI.HasAtlas(atlases.selected)
      and ControllerUI.HasAtlas(atlases.hover) and ControllerUI.HasAtlas(atlases.mask) then
    local ok, got = pcall(C_Texture.GetAtlasInfo, atlases.background)
    info = ok and type(got) == "table" and type(got.width) == "number" and type(got.height) == "number" and got
  end
  if info then return info.width, info.height - 5, true end
  return TAB.flatW, TAB.flatH, false
end

local function SetIconAt(tab, pressed)
  local x = tab.art and TAB.iconX or TAB.flatIconX
  local shift = pressed and TAB.press or 0
  tab.icon:SetPoint("CENTER", tab, "CENTER", x + shift, TAB.iconY - shift)
end

local function NewTabIcon(tab, name)
  tab.icon = tab:CreateTexture(nil, "ARTWORK")
  tab.icon:SetSize(TAB.iconSize, TAB.iconSize)
  tab.icon:SetTexCoord(TAB.texCoord[1], TAB.texCoord[2], TAB.texCoord[3], TAB.texCoord[4])
  tab.icon:SetTexture(TAB_ICONS[name])
  SetIconAt(tab, false)
end

-- The Collections tab's layers: the background always, the selected art over it and the icon, the mask on
-- the icon, and the mouse-over art in the HIGHLIGHT layer.
local function NewAtlasTabArt(tab)
  local atlas = TAB.atlas
  tab.background = tab:CreateTexture(nil, "BACKGROUND")
  tab.background:SetAtlas(atlas.background, true)
  tab.background:SetPoint("CENTER", tab, "CENTER", 0, 0)
  tab.mask = tab:CreateMaskTexture(nil, "ARTWORK")
  tab.mask:SetAtlas(atlas.mask, true, nil, nil, TAB.maskWrap, TAB.maskWrap)
  tab.mask:SetPoint("CENTER", tab, "CENTER", 0, 0)
  tab.icon:AddMaskTexture(tab.mask)
  tab.selectedTexture = tab:CreateTexture(nil, "OVERLAY")
  tab.selectedTexture:SetAtlas(atlas.selected, true)
  tab.selectedTexture:SetPoint("CENTER", tab, "CENTER", 0, 0)
  tab.highlight = tab:CreateTexture(nil, "HIGHLIGHT")
  tab.highlight:SetAtlas(atlas.hover, true)
  tab.highlight:SetPoint("CENTER", tab, "CENTER", 0, 0)
end

-- Without the art: a dark cell, a gold edge behind it that shows when open, and a light mouse-over.
local function NewFlatTabArt(tab)
  local flat = TAB.flat
  tab.selectedTexture = tab:CreateTexture(nil, "BACKGROUND", nil, -2)
  tab.selectedTexture:SetAllPoints()
  tab.selectedTexture:SetColorTexture(flat.edge[1], flat.edge[2], flat.edge[3], flat.edge[4])
  tab.background = tab:CreateTexture(nil, "BACKGROUND", nil, -1)
  tab.background:SetPoint("TOPLEFT", tab, "TOPLEFT", flat.edgeWidth, -flat.edgeWidth)
  tab.background:SetPoint("BOTTOMRIGHT", tab, "BOTTOMRIGHT", -flat.edgeWidth, flat.edgeWidth)
  tab.background:SetColorTexture(flat.background[1], flat.background[2], flat.background[3], flat.background[4])
  tab.highlight = tab:CreateTexture(nil, "HIGHLIGHT")
  tab.highlight:SetAllPoints()
  tab.highlight:SetColorTexture(flat.hover[1], flat.hover[2], flat.hover[3], flat.hover[4])
end

local function AnchorTab(tab, content, previous)
  if previous then
    tab:SetPoint("TOPLEFT", previous, "BOTTOMLEFT", 0, -TAB.gap / TAB.scale)
  else
    tab:SetPoint("TOPLEFT", content, "TOPRIGHT", -TAB.inside / TAB.scale, -TAB.top / TAB.scale)
  end
end

local function NewTabScripts(tab, name)
  tab:SetScript("OnClick", function() RingEditor.SelectPickerTab(name) end)
  tab:SetScript("OnMouseDown", function(_, button)
    if button == "LeftButton" then SetIconAt(tab, true) end
  end)
  tab:SetScript("OnMouseUp", function() SetIconAt(tab, false) end)
  tab:SetScript("OnEnter", function()
    local at = TAB.tooltip
    Tooltip.ShowText(tab, at[1], at[2], at[3], at[4], RingEditor.PickerTabLabel(name))
  end)
  tab:SetScript("OnLeave", function() Tooltip.Hide(tab) end)
  tab:SetScript("OnHide", function()
    SetIconAt(tab, false)
    Tooltip.Hide(tab)
  end)
end

local function NewSideTab(content, name, previous)
  local width, height, art = TabArt()
  local tab = CreateFrame("Button", nil, content)
  tab:SetScale(TAB.scale)
  tab:SetSize(width, height)
  AnchorTab(tab, content, previous)
  tab.art, tab.pickerTab = art, name
  NewTabIcon(tab, name)
  if art then NewAtlasTabArt(tab) else NewFlatTabArt(tab) end
  tab.selectedTexture:Hide()
  NewTabScripts(tab, name)
  return tab
end

local function NewIndicators(content)
  local first, last = content.tabs[1], content.tabs[#content.tabs]
  content.leftIcon = ControllerUI.NewKeyIcon(nil, content, "PADLSHOULDER", "LB", TAB.keySize)
  content.leftIcon:SetPoint("BOTTOM", first, "TOP", 0, 0)
  content.rightIcon = ControllerUI.NewKeyIcon(nil, content, "PADRSHOULDER", "RB", TAB.keySize)
  content.rightIcon:SetPoint("TOP", last, "BOTTOM", 0, 0)
  content.leftIcon:Hide()
  content.rightIcon:Hide()
end

---------------------------------------------------------------------------
-- The content
---------------------------------------------------------------------------
-- The list's inset: Blizzard's inset panel (a flat dark one without it), at the Design's place.
local function NewInset(content)
  local inset = RingEditor.NewFromTemplate("Frame", nil, content, RingEditor.INSET_TEMPLATE)
  if not inset.templated then
    inset.bg = inset:CreateTexture(nil, "BACKGROUND")
    inset.bg:SetAllPoints()
    WindowParts.SetColor(inset.bg, Internal.CELL_COLOR)
  end
  return inset
end

local function NewHeader(content)
  content.title = content:CreateFontString(nil, "ARTWORK", PICKER.titleFont)
  content.title:SetPoint("TOP", content, "TOP", 0, PICKER.titleY)
  content.subtitle = content:CreateFontString(nil, "ARTWORK", PICKER.subtitleFont)
  content.subtitle:SetPoint("TOP", content, "TOP", 0, PICKER.subtitleY)
  content.subtitle:SetWidth(INSET_W)
  content.subtitle:SetMaxLines(1)
  -- The outside-filter note: the line for any Blizzard-filtered list that hides entries on purpose
  -- (spec 015 rule 6; future filtered lists reuse it through RingPicker.Note). Not a row.
  content.note = content:CreateFontString(nil, "ARTWORK", PICKER.noteFont)
  content.note:SetPoint("TOPLEFT", content, "TOPLEFT", PICKER.insetX, PICKER.noteY)
  content.note:SetWidth(INSET_W)
  content.note:SetJustifyH("CENTER")
  content.note:SetMaxLines(PICKER.noteLines)
  content.note:Hide()
end

local function NewList(content)
  content.inset = NewInset(content)
  content.inset:SetPoint("TOPLEFT", content, "TOPLEFT", PICKER.insetX, PICKER.insetY)
  content.inset:SetPoint("BOTTOMRIGHT", content, "BOTTOMRIGHT", PICKER.insetRight, PICKER.insetBottom)
  list = ns.ScrollList.New(content.inset, { x = PICKER.listMargin, y = -PICKER.listMargin, width = LIST_W,
    height = LIST_H, rowHeight = PICKER_ROW_H })
  list:SetOnScroll(OnListScroll)
  content.rows = {}
  for i = 1, PICKER_WIDGETS do content.rows[i] = NewPickerRow(i) end
  -- The focus arrow: the content's child, one level above the rows (which are in the clip frame).
  content.arrow = ChoiceBox.NewPointer(content, "LEFT")
  content.arrow:SetFrameLevel(content.rows[1]:GetFrameLevel() + 1)
  content.empty = content:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
  content.empty:SetPoint("CENTER", content.inset, "CENTER", 0, 0)
  content.empty:SetWidth(INSET_W - 24)
end

--- Fills the popup's "add" content: the header, the list, and the side tabs with their key icons. LB/RB
-- step the tabs; a click opens one.
local function NewPicker()
  picker = ns.RingEditorPopup.Add()
  laidOutNote = false
  NewHeader(picker)
  NewList(picker)
  picker.tabs = {} -- in RingEditorState.PICKER_TABS order
  for _, name in ipairs(RingEditorState.PICKER_TABS) do
    local tab = NewSideTab(picker, name, picker.tabs[#picker.tabs])
    picker.tabs[#picker.tabs + 1] = tab
    picker[name] = tab
  end
  NewIndicators(picker)
  -- The content hides with the popup (closing any way, combat, loading screens, Escape).
  picker:SetScript("OnHide", function()
    list:DetachStick()
    ClearPickerLooks()
  end)
end

---------------------------------------------------------------------------
-- What RingEditor.lua calls
---------------------------------------------------------------------------
Internal.NewAddPicker = NewPicker
Internal.DrawAddPicker = DrawPicker
Internal.AddPickerFrame = function() return picker end
Internal.AddPickerRowCount = function() return #pickerRows end
Internal.RebuildAddPickerRows = RebuildPickerRows
Internal.AddPickerArrow = function() return picker and picker.arrow end
Internal.ClearAddPickerLooks = ClearPickerLooks
--- Drops the rows and scroll position (the editor left picker mode), and every look.
Internal.ResetAddPicker = function()
  pickerRows, pickerRowsTab, pickerNote = {}, nil, nil
  if list then
    list:DetachStick()
    list:SetContentHeight(0)
    list:SetOffset(0)
  end
  ClearPickerLooks()
end
