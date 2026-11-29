-- The ring editor's Add slice picker (spec 011 T8, spec 015; moved out of RingEditor.lua by spec
-- 017). It is a panel over the slot grid, drawn while the editor state's mode is "picker". It has
-- six tabs (Items, Spells, Professions, Mounts, Pets, Toys; spec 015), opened with LB/RB (no wrap)
-- or a mouse click. Its rows come from RingPicker, are built when the picker opens or its tab
-- changes, and again when a bag, spell, item-data or collection event arrives (RingEditor.lua
-- coalesces those events to one redraw per frame and calls RebuildAddPickerRows). A rebuild keeps
-- the focused row by kind and id.
-- When RingPicker.Note(tab) has text (a list left incomplete on purpose, today the Toys tab under a
-- Toy Box filter), one dim line shows under the tabs and the rows sit one row lower (the last row
-- slot is dropped); it is never a row. Adding goes through Rings.AddEntry; a refusal prints and
-- keeps the picker.
--
-- This file shares the editor's internals through ns.RingEditorInternal (made by RingEditor.lua,
-- which loads first; only RingEditor.lua, RingEditorAddPicker.lua, RingEditorPlace.lua and
-- RingEditorDrag.lua use it).
-- It adds functions and constants to that table and to ns.RingEditor at load time, and reads the
-- editor's changing values (state, window frame) through the table's accessors at call time, never
-- copied.
--
-- The rules of RingEditor.lua apply here too: the picker works out of combat only (every mouse
-- click is ignored in combat, while the editor is hidden and outside picker mode), it is made of
-- insecure frames only (no secure or action-button template), it never touches key bindings, and
-- nothing here calls, hooks or reads Blizzard's gamepad frame manager, binding manager or binding
-- groups.
local _, ns = ...

local ipairs, tostring = ipairs, tostring
local InCombatLockdown, CreateFrame = InCombatLockdown, CreateFrame

local RingEditorState = ns.RingEditorState
local RingEditor = ns.RingEditor
local Internal = ns.RingEditorInternal

-- The picker's six tabs: Blizzard's top tab (Blizzard_SharedXML/Mainline/
-- SharedUIPanelTemplates.xml and .lua: PanelTopTabButtonTemplate = PanelTabButtonTemplate +
-- PanelTopTabButtonMixin). It adds itself to picker.Tabs, resizes on show from the picker's
-- tabPadding / minTabWidth / maxTabWidth, shows its own mouse-over highlight, and has an inactive
-- art set (Left/Middle/Right) and an active one (LeftActive/MiddleActive/RightActive). The open tab
-- is drawn by showing the active set by hand (PanelTemplates_SelectTab does the same but also
-- disables the tab and needs a tooltip global; the tab stays clickable here). The text sits higher
-- and in the highlight font when open: the offsets are PanelTemplates_SelectTab / DeselectTab's for
-- a top tab (-selectedTextY - 7 and -deselectedTextY - 6, with Y -3 and 2).
local PICKER_TAB_TEMPLATE = "PanelTopTabButtonTemplate"
local TAB_TEXT_Y_SELECTED, TAB_TEXT_Y_NORMAL = -4, -8
local TAB_FONT_SELECTED, TAB_FONT_NORMAL = "GameFontHighlightSmall", "GameFontNormalSmall"

RingEditor.PICKER_TAB_TEMPLATE = PICKER_TAB_TEMPLATE
RingEditor.NO_ITEMS_TEXT = "No usable items in your bags."
RingEditor.NO_SPELLS_TEXT = "No spells to add."
-- The empty line for each picker tab (RingPicker.TABS names).
RingEditor.EMPTY_TEXTS = {
  items = RingEditor.NO_ITEMS_TEXT,
  spells = RingEditor.NO_SPELLS_TEXT,
  professions = "No professions learned.",
  mounts = "No mounts collected.",
  pets = "No pets collected.",
  toys = "No toys to show.",
}
RingEditor.PICKER_TAB_LABELS = {
  items = "Items", spells = "Spells", professions = "Professions", mounts = "Mounts",
  pets = "Pets", toys = "Toys",
}
RingEditor.PICKER_TITLE = "Add slice"

-- Layout (pixels), against the editor's WIDTH, GRID_X and GRID_Y.
local PICKER_ROWS, PICKER_ROW_H = 8, 28
local PICKER_HEADER_H = 44
local PICKER_ROW_W = Internal.WIDTH - Internal.GRID_X - 16
local PICKER_TAB_Y = 8 -- the top tabs' distance below the picker's top edge
-- Six tabs share the picker's 384 px beside its title (about 60 px). Each tab is its text plus 20
-- px of border art; tabPadding -6 trims that to 14 and the minimum is 40, so at the stub's sizes
-- the row is 292 px, and with real fonts (Professions is the widest word) about 300 px. The first
-- starts at PICKER_TAB_X; the others hang off the previous tab's right edge, so they can't overlap
-- whatever width the client gives them. The tab font stays GameFontNormalSmall / HighlightSmall.
local PICKER_TAB_X = 64
local PICKER_TAB_PADDING, PICKER_TAB_MIN_W, PICKER_TAB_MAX_W = -6, 40, 96
local PICKER_NOTE_H = PICKER_ROW_H -- the outside-filter note takes the height of one row
local PICKER_NAME_W = PICKER_ROW_W - PICKER_ROW_H - 4 - 40

local picker                 -- the panel frame, made by NewAddPicker
local pickerRows = {}        -- RingPicker rows for the open picker (empty otherwise)
local pickerRowsTab = nil    -- the picker tab those rows were built for
local pickerTop = 0          -- rows scrolled off the top of the picker list
local pickerNote = nil       -- RingPicker.Note text for the open tab, or nil

local function State() return Internal.State() end

---------------------------------------------------------------------------
-- Picker rows
---------------------------------------------------------------------------
local function VisibleRows()
  return pickerNote and PICKER_ROWS - 1 or PICKER_ROWS
end

--- Builds the rows for the picker's current tab for `ring`. The focused row stays on the same
-- kind and id when it still exists; a tab change (or a vanished row) starts at row 1.
local function RebuildPickerRows(ring)
  local state = State()
  local focused = pickerRowsTab == state.pickerTab and pickerRows[state.row] or nil
  pickerRows = ns.RingPicker.Rows(state.pickerTab, ring and ring.record.slices)
  pickerRowsTab = state.pickerTab
  pickerNote = ns.RingPicker.Note(state.pickerTab)
  state.row = 1
  if focused then
    for i, row in ipairs(pickerRows) do
      if row.kind == focused.kind and row.id == focused.id then
        state.row = i
        break
      end
    end
  end
  local visible = VisibleRows()
  if state.row > visible then pickerTop = state.row - visible else pickerTop = 0 end
end

local function PickerRowDisabled(i)
  local row = pickerRows[i]
  return row ~= nil and row.disabled == true
end

---------------------------------------------------------------------------
-- Drawing
---------------------------------------------------------------------------
-- Scrolls so the focused row is inside the visible window.
local function ScrollToFocus()
  local state = State()
  local count = #pickerRows
  if state.row <= pickerTop then pickerTop = state.row - 1 end
  local visible = VisibleRows()
  if state.row > pickerTop + visible then pickerTop = state.row - visible end
  if pickerTop > count - visible then pickerTop = count - visible end
  if pickerTop < 0 then pickerTop = 0 end
end

local function DrawPickerRow(widget, row, focused)
  if not row then
    widget:Hide()
    return
  end
  widget.icon:SetTexture(row.icon)
  widget.name:SetText(row.name)
  widget.count:SetText(row.count and row.count > 1 and tostring(row.count) or "")
  local alpha = row.disabled and 0.4 or 1
  widget.icon:SetAlpha(alpha)
  widget.name:SetAlpha(alpha)
  widget.count:SetAlpha(alpha)
  widget.focus:SetShown(focused)
  widget:Show()
end

--- Draws a picker tab open or not. A top tab shows its active art set (and the text raised, in the
-- highlight font); the flat fallback label just shows or hides its `selected` overlay.
local function SetPickerTabSelected(tab, selected)
  if not tab.templated then
    tab.selected:SetShown(selected)
    return
  end
  for _, key in ipairs({ "LeftActive", "MiddleActive", "RightActive" }) do tab[key]:SetShown(selected) end
  for _, key in ipairs({ "Left", "Middle", "Right" }) do tab[key]:SetShown(not selected) end
  -- The mouse-over art is closed-tab art anchored to Left/Middle/Right: hide it on the open tab
  -- (Blizzard never shows it there because SelectTab disables the tab; this one stays enabled).
  for _, key in ipairs({ "LeftHighlight", "MiddleHighlight", "RightHighlight" }) do
    if tab[key] then tab[key]:SetShown(not selected) end
  end
  tab:SetNormalFontObject(selected and TAB_FONT_SELECTED or TAB_FONT_NORMAL)
  tab.Text:SetPoint("CENTER", tab, "CENTER", 0, selected and TAB_TEXT_Y_SELECTED or TAB_TEXT_Y_NORMAL)
end

local function DrawPicker()
  local state = State()
  Internal.HideRightPanel()
  ScrollToFocus()
  for _, tab in ipairs(picker.tabs) do
    SetPickerTabSelected(tab, state.pickerTab == tab.pickerTab)
  end
  local offset = pickerNote and PICKER_NOTE_H or 0
  picker.note:SetText(pickerNote or "")
  picker.note:SetShown(pickerNote ~= nil)
  local visible = VisibleRows()
  for i, widget in ipairs(picker.rows) do
    widget:SetPoint("TOPLEFT", picker, "TOPLEFT", 0, -PICKER_HEADER_H - offset - (i - 1) * PICKER_ROW_H)
    DrawPickerRow(widget, i <= visible and pickerRows[pickerTop + i] or nil, pickerTop + i == state.row)
  end
  picker.empty:SetPoint("TOP", picker, "TOP", 0, -PICKER_HEADER_H - offset - 20)
  picker.empty:SetShown(#pickerRows == 0)
  picker.empty:SetText(RingEditor.EMPTY_TEXTS[state.pickerTab] or RingEditor.NO_ITEMS_TEXT)
  picker:Show()
end

---------------------------------------------------------------------------
-- Actions (from RingEditorState.Handle)
---------------------------------------------------------------------------
local ACTIONS = Internal.ACTIONS

-- The picker (T8). The state has already switched to picker mode (row 1, Items tab).
function ACTIONS.openPicker(_, rings)
  local ring = Internal.SelectedRing(rings)
  if not ring or Internal.SliceCount(ring) >= RingEditorState.SLOTS then
    Internal.ToBrowse()
    return
  end
  Internal.SetModeTarget(ring)
  pickerRowsTab = nil
  RebuildPickerRows(ring)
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
  Internal.Print(message)
  -- Stay in the picker, on the same tab and row (the state left it for browse).
  state.mode = "picker"
  RebuildPickerRows(ring)
end

function ACTIONS.pickerTab(_, rings)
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

--- A mouse click on picker row `i` (of the visible window): focus it and act like A.
local function OnPickerRowClick(i)
  local frame, state = Internal.Frame(), State()
  if not frame or not frame:IsShown() or InCombatLockdown() or state.mode ~= "picker" then return end
  if not pickerRows[pickerTop + i] then return end
  state.row = pickerTop + i
  RingEditor.Handle("A")
end

---------------------------------------------------------------------------
-- Frames (created with the editor window, on its first Open)
---------------------------------------------------------------------------
-- A picker row is a list row: a dark backdrop, Blizzard's mouse-over row art and, for the controller
-- focus, the gold row glow. The icon, name (one line, cut at the count) and count stay.
local function NewPickerRow(i)
  local row = CreateFrame("Button", nil, picker)
  row:SetSize(PICKER_ROW_W, PICKER_ROW_H - 2)
  row:SetPoint("TOPLEFT", picker, "TOPLEFT", 0, -PICKER_HEADER_H - (i - 1) * PICKER_ROW_H)
  row.bg = row:CreateTexture(nil, "BACKGROUND")
  row.bg:SetAllPoints()
  Internal.SetColor(row.bg, Internal.CELL_COLOR)
  row.hover = Internal.NewArt(row, "HIGHLIGHT", RingEditor.ROW_HOVER_ATLAS, Internal.HOVER_COLOR, true)
  row.hover:SetAllPoints()
  Internal.NewFocus(row, RingEditor.FOCUS_ROW_ATLAS)
  row.icon = row:CreateTexture(nil, "ARTWORK")
  row.icon:SetSize(PICKER_ROW_H - 6, PICKER_ROW_H - 6)
  row.icon:SetPoint("LEFT", row, "LEFT", 3, 0)
  row.name = row:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
  row.name:SetPoint("LEFT", row, "LEFT", PICKER_ROW_H + 4, 0)
  row.name:SetWidth(PICKER_NAME_W)
  row.name:SetMaxLines(1)
  row.name:SetJustifyH("LEFT")
  row.count = row:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
  row.count:SetPoint("RIGHT", row, "RIGHT", -6, 0)
  row:SetScript("OnClick", function() OnPickerRowClick(i) end)
  return row
end

--- A picker tab (one of the six): a PanelTopTabButtonTemplate top tab (mouse-over highlight from the
-- template; no controller focus, LB/RB switch tabs), or the flat label when the template is missing
-- or lacks what is drawn here. `selected` is the overlay that shows the open tab (the flat label's
-- own, or the template's MiddleActive art, which SetPickerTabSelected shows with the rest of its set).
local function AnchorPickerTab(tab, previous, flatY)
  if previous then
    tab:SetPoint("TOPLEFT", previous, "TOPRIGHT", 0, 0)
  else
    tab:SetPoint("TOPLEFT", picker, "TOPLEFT", PICKER_TAB_X, flatY or -PICKER_TAB_Y)
  end
end

local function NewPickerTab(text, previous)
  local tab = RingEditor.NewFromTemplate("Button", nil, picker, PICKER_TAB_TEMPLATE)
  if tab.templated and type(tab.LeftActive) == "table" and type(tab.MiddleActive) == "table"
      and type(tab.RightActive) == "table" and type(tab.Left) == "table" and type(tab.Middle) == "table"
      and type(tab.Right) == "table" and type(tab.Text) == "table" then
    AnchorPickerTab(tab, previous)
    tab:SetText(text)
    tab.selected = tab.MiddleActive
    return tab
  end
  tab:Hide() -- may have applied some art
  tab = Internal.NewCell(picker, 56, 24)
  AnchorPickerTab(tab, previous, -16)
  tab.templated = false
  tab.selected = tab:CreateTexture(nil, "BORDER")
  tab.selected:SetAllPoints()
  Internal.SetColor(tab.selected, Internal.SELECTED_COLOR)
  tab.selected:Hide()
  tab.text = tab:CreateFontString(nil, "ARTWORK", "GameFontNormalSmall")
  tab.text:SetPoint("CENTER", tab, "CENTER", 0, 0)
  tab.text:SetText(text)
  return tab
end

-- The Add slice panel over the grid. LB/RB switch its tabs; the open one is drawn selected. Mouse
-- users click a tab.
local function NewPicker()
  local frame = Internal.Frame()
  picker = CreateFrame("Frame", nil, frame)
  picker:SetPoint("TOPLEFT", frame, "TOPLEFT", Internal.GRID_X, Internal.GRID_Y)
  picker:SetSize(Internal.WIDTH - Internal.GRID_X - 16, PICKER_HEADER_H + PICKER_ROWS * PICKER_ROW_H)
  picker.title = picker:CreateFontString(nil, "ARTWORK", "GameFontNormal")
  picker.title:SetPoint("TOPLEFT", picker, "TOPLEFT", 4, -4)
  picker.title:SetText(RingEditor.PICKER_TITLE)
  -- The top tabs read these from their parent (PanelTemplates_TabResize).
  picker.tabPadding, picker.minTabWidth, picker.maxTabWidth =
    PICKER_TAB_PADDING, PICKER_TAB_MIN_W, PICKER_TAB_MAX_W
  picker.tabs = {} -- in RingEditorState.PICKER_TABS order; picker.items / picker.spells are two of them
  for _, name in ipairs(RingEditorState.PICKER_TABS) do
    local tab = NewPickerTab(RingEditor.PICKER_TAB_LABELS[name], picker.tabs[#picker.tabs])
    tab.pickerTab = name
    picker.tabs[#picker.tabs + 1] = tab
    picker[name] = tab
  end
  picker.rows = {}
  for i = 1, PICKER_ROWS do picker.rows[i] = NewPickerRow(i) end
  picker.empty = picker:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
  picker.empty:SetPoint("TOP", picker, "TOP", 0, -PICKER_HEADER_H - 20)
  -- The outside-filter note: the line for any Blizzard-filtered list that hides entries on purpose
  -- (spec 015 rule 6; future filtered lists reuse it through RingPicker.Note). Not a row.
  picker.note = picker:CreateFontString(nil, "ARTWORK", "GameFontDisableSmall")
  picker.note:SetPoint("TOPLEFT", picker, "TOPLEFT", 4, -PICKER_HEADER_H)
  picker.note:SetWidth(PICKER_ROW_W - 8)
  picker.note:SetJustifyH("LEFT")
  picker.note:SetMaxLines(2)
  picker.note:Hide()
  picker:Hide()
  for _, tab in ipairs(picker.tabs) do
    tab:SetScript("OnClick", function() RingEditor.SelectPickerTab(tab.pickerTab) end)
  end
end

---------------------------------------------------------------------------
-- What RingEditor.lua calls
---------------------------------------------------------------------------
Internal.NewAddPicker = NewPicker
Internal.DrawAddPicker = DrawPicker
Internal.AddPickerFrame = function() return picker end
Internal.AddPickerRowCount = function() return #pickerRows end
Internal.AddPickerRowDisabled = PickerRowDisabled
Internal.RebuildAddPickerRows = RebuildPickerRows
--- Drops the rows and scroll position (the editor left picker mode).
Internal.ResetAddPicker = function()
  pickerRows, pickerRowsTab, pickerTop, pickerNote = {}, nil, 0, nil
end
