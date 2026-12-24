-- The Sofabound Settings window (spec 038): frames, looks, mouse, keys and tooltip. SettingsData.lua has the
-- rows and their values, SettingsState.lua the focus, SettingsSelect.lua the select rows and
-- SettingsDefaults.lua the Defaults dialog. It follows the ring editor's combat and taint rules
-- (RingEditor.lua's header), and Settings and the editor are never shown together.
local _, ns = ...

local ipairs, pcall, type = ipairs, pcall, type
local InCombatLockdown, CreateFrame = InCombatLockdown, CreateFrame
-- UIParent, the colors and the fonts are read at call time.

local ControllerUI, ChoiceBox, Art = ns.ControllerUI, ns.ChoiceBox, ns.RingEditorArt
local WindowParts, Tooltip = ns.WindowParts, ns.RingEditorTooltip
local SettingsData, SettingsState = ns.SettingsData, ns.SettingsState

local SettingsWindow = {}
ns.SettingsWindow = SettingsWindow
-- Shared with SettingsSelect.lua and SettingsDefaults.lua, which add their functions and ACTIONS.
local Internal = { fromEditor = false, ACTIONS = {} }
ns.SettingsWindowInternal = Internal

local NAME, FOOTER_NAME = "SofaboundSettingsWindow", "SofaboundSettingsFooter"
local TITLE = "Sofabound Settings"
local COMBAT_TEXT = "Settings can be opened after combat."
local PORTRAIT = "Interface\\AddOns\\Sofabound\\Media\\Icon"

-- UI units from the window's top left, y down.
local WIDTH, HEIGHT = 740, 424
local CATEGORY = { x = 10, y = 72, w = 175, h = 20, pitch = 22, textX = 14, textW = 155 }
local PAGE_TITLE = { x = 208, y = 78, w = 380, h = 22 }
local DEFAULTS = { x = 620, y = 76, w = 96, h = 22 }
local DIVIDER = { x = 200, y = 110, w = 524, h = 1 }
local ROW = { x = 200, y = 122, w = 524, h = 26, pitch = 35 }
-- From the row's left edge.
local LABEL = { x = 37, w = 193, font = "GameFontNormal" }
local CHILD_LABEL = { x = 52, w = 178, font = "GameFontNormalSmall" }
local CONTROL_X = 235
Internal.CONTROL_X = CONTROL_X
local CHECK_W, CHECK_H = 30, 29
local BUTTON_W, BUTTON_H = 200, 22
local TOOLTIP_X = 16 -- outside the window, so it never covers Defaults or the close X
-- The arrow's right edge from its target's left edge: a list entry's arrow lies over the window's border.
local ARROW_X = { list = 7, rows = 30, defaults = 12 }

local SELECTED_ATLAS, HOVER_ATLAS = "Options_List_Active", "Options_List_Hover"
local DIVIDER_ATLAS = "Options_HorizontalDivider"
local BOX_ATLAS, TICK_ATLAS, TICK_DISABLED_ATLAS =
  "checkbox-minimal", "checkmark-minimal", "checkmark-minimal-disabled"
local SELECTED_COLOR, HOVER_COLOR = { 1, 1, 1, 0.12 }, { 1, 1, 1, 0.08 }
local DIVIDER_COLOR, BAND_COLOR = { 1, 1, 1, 0.15 }, { 1, 1, 1, 0.1 }
local GOLD, GRAY = { 1, 0.82, 0 }, { 0.5, 0.5, 0.5 }
local DARK = { 0.05, 0.05, 0.07, 1 }
local SOUNDS = { open = "IG_CHARACTER_INFO_OPEN", close = "IG_CHARACTER_INFO_CLOSE",
  on = "IG_MAINMENU_OPTION_CHECKBOX_ON", off = "IG_MAINMENU_OPTION_CHECKBOX_OFF" }

local BINDINGS = {
  { key = "PAD1", input = "A", suffix = "A" },
  { key = "PAD2", input = "B", suffix = "B" },
  { key = "PADLSHOULDER", input = "LB", suffix = "LB" },
  { key = "PADRSHOULDER", input = "RB", suffix = "RB" },
  { key = "PADDUP", input = "UP", suffix = "Up" },
  { key = "PADDDOWN", input = "DOWN", suffix = "Down" },
  { key = "PADDLEFT", input = "LEFT", suffix = "Left" },
  { key = "PADDRIGHT", input = "RIGHT", suffix = "Right" },
}

-- In SettingsState.PROMPT_KEYS order.
local FOOTER_KEYS = {
  { bindingKey = "PAD1", fallbackText = "A" },
  { bindingKey = "PADLSHOULDER", fallbackText = "LB", bindingKey2 = "PADRSHOULDER", fallbackText2 = "RB" },
  { bindingKey = "PAD2", fallbackText = "B" },
}

local state = SettingsState.New({})
local frame, keys, footer, defaults
local categories, rows = {}, {} -- made when first needed, then reused
local drawnPage = nil           -- the page the rows were last drawn for

local function CurrentPage() return state.pages[state.page] end

--- Whether an input may act: keys bound in lockdown still arrive, also after the window hid.
function Internal.Usable() return SettingsWindow.IsShown() and not InCombatLockdown() end

--- Whether the controller's looks and key icons show: in the gamepad style, while the window has focus.
function Internal.ShowsFocus() return ControllerUI.IsGamepadStyle() and ns.WindowFocus.HasFocus(frame) end

--- Whether a click on the window may act. An open list takes the click to close, and the dialog blocks it.
function Internal.TakesClick()
  if not Internal.Usable() or state.mode == "dialog" then return false end
  if state.mode == "browse" then return true end
  Internal.CloseChoices()
  Internal.Redraw()
  return false
end

local function ReadPages()
  local pages = SettingsData.Pages()
  for _, page in ipairs(pages) do
    for _, row in ipairs(page.rows) do row.enabled = SettingsData.IsEnabled(row) end
  end
  return pages
end

local function GetRGB(color) return color:GetRGB() end

--- Colors `label` with a Blizzard color object, or `fallback` when it isn't usable.
local function SetLabelColor(label, color, fallback)
  local ok, r, g, b = pcall(GetRGB, color)
  if not (ok and type(r) == "number" and type(g) == "number" and type(b) == "number") then
    r, g, b = fallback[1], fallback[2], fallback[3]
  end
  label:SetTextColor(r, g, b, 1)
end

---------------------------------------------------------------------------
-- Tooltip
---------------------------------------------------------------------------
local function RowY(index) return -(ROW.y + (index - 1) * ROW.pitch) end

--- The position of the row whose description shows: the one under the mouse, else the focused one with the
-- controller looks on. Nil while a list or the dialog is open.
local function DescribedRow()
  if not frame:IsVisible() or state.mode ~= "browse" then return nil end
  for i, row in ipairs(rows) do
    if row.hovered then return i end
  end
  return Internal.ShowsFocus() and state.area == "rows" and state.index or nil
end

local function DrawTooltip()
  local index = DescribedRow()
  local data = index and rows[index].data
  if not data then return Tooltip.Hide(frame) end
  local lines = {}
  for line in (data.description or ""):gmatch("[^\n]+") do lines[#lines + 1] = line end
  Tooltip.ShowDescription(frame, frame, TOOLTIP_X, RowY(index), data.label, lines)
end

---------------------------------------------------------------------------
-- Actions, the same for the mouse and the controller
---------------------------------------------------------------------------
local Draw

local function RowData(id)
  for _, data in ipairs(CurrentPage().rows) do
    if data.id == id then return data end
  end
end

local ACTIONS = Internal.ACTIONS

function ACTIONS.focus() Draw() end

function ACTIONS.page()
  Art.PlaySound(SOUNDS.on)
  Draw()
end

--- Whether B in the category list returns to the ring editor.
local function CanGoBack() return Internal.fromEditor and ns.Rings.IsEnabled() end

function ACTIONS.leave()
  local back = CanGoBack() -- closing forgets it
  SettingsWindow.Close()
  if back then ns.RingEditor.OpenLast() end
end

function ACTIONS.openDialog()
  Internal.OpenDefaults()
end

function ACTIONS.toggle(action)
  local data = RowData(action.row)
  if SettingsData.Set(data, not SettingsData.Get(data)) then
    Art.PlaySound(SettingsData.Get(data) and SOUNDS.on or SOUNDS.off)
  end
  Internal.Redraw()
end

-- A button row. Its module opens another window, which closes this one.
function ACTIONS.press(action)
  local data = RowData(action.row)
  local module = data.module()
  local why = module.Refusal() -- first, because the editor's Open prints its refusal to chat
  if not why then return module[data.func]() end
  local actions = ns.RingBarActions
  if actions then actions.ShowError(why) else ns.Print(why) end
  Internal.Redraw()
end

local function RunAction(action)
  local run = action and ACTIONS[action.name]
  if run then run(action) end
end

--- A controller key, or the dialog's button for it.
function Internal.OnInput(input)
  if Internal.Usable() then RunAction(SettingsState.Handle(state, input)) end
end

local function OnCategoryClick(index)
  if not Internal.TakesClick() then return end
  local changed = index ~= state.page
  if SettingsState.SelectPage(state, index) then RunAction({ name = changed and "page" or "focus" }) end
end

--- A click on `row` or a control of it: the row takes the focus and runs the action `name`. A greyed row
-- does nothing.
function Internal.ClickRow(row, name, step)
  if not Internal.TakesClick() or not SettingsState.FocusRow(state, row.data.id) then return end
  RunAction({ name = name, row = row.data.id, step = step })
end

--- A click beside a row's control: only a checkbox acts on it.
local function OnRowClick(row)
  if row.data.kind == "checkbox" then Internal.ClickRow(row, "toggle") else Internal.TakesClick() end
end

local function OnDefaultsClick()
  if not Internal.TakesClick() then return end
  SettingsState.FocusDefaults(state)
  RunAction({ name = "openDialog" })
end

---------------------------------------------------------------------------
-- Frames
---------------------------------------------------------------------------
local function Place(region, at)
  region:SetSize(at.w, at.h)
  region:SetPoint("TOPLEFT", frame, "TOPLEFT", at.x, -at.y)
end

--- A category's bar: the atlas at its own size, as Blizzard's list, or flat over the whole entry.
local function NewBar(button, sublevel, atlas, color)
  local bar = button:CreateTexture(nil, "BACKGROUND", nil, sublevel)
  if ControllerUI.HasAtlas(atlas) then
    bar:SetAtlas(atlas, true)
    bar:SetPoint("CENTER", button, "CENTER", 0, 0)
  else
    WindowParts.SetColor(bar, color)
    bar:SetAllPoints()
  end
  bar:Hide()
  return bar
end

local function NewCategory(index)
  local button = CreateFrame("Button", nil, frame)
  button:SetSize(CATEGORY.w, CATEGORY.h)
  button:SetPoint("TOPLEFT", frame, "TOPLEFT", CATEGORY.x, -(CATEGORY.y + (index - 1) * CATEGORY.pitch))
  button.selected = NewBar(button, 0, SELECTED_ATLAS, SELECTED_COLOR)
  button.band = NewBar(button, 1, HOVER_ATLAS, HOVER_COLOR) -- over the selected bar, so focus shows on it
  button.label = button:CreateFontString(nil, "ARTWORK", "GameFontNormal")
  button.label:SetPoint("LEFT", button, "LEFT", CATEGORY.textX, 0)
  button.label:SetWidth(CATEGORY.textW)
  button.label:SetJustifyH("LEFT")
  button.label:SetMaxLines(1)
  WindowParts.AddHover(button, WindowParts.DrawBand)
  button:SetScript("OnClick", function() OnCategoryClick(index) end)
  return button
end

--- The checkbox's art, a mouse-off frame so that every click goes to the row. Flat when an atlas is missing.
local function NewCheck(row)
  local check = CreateFrame("Frame", nil, row)
  check:EnableMouse(false)
  check:SetSize(CHECK_W, CHECK_H)
  check:SetPoint("LEFT", row, "LEFT", CONTROL_X, 0)
  check.flat = not (ControllerUI.HasAtlas(BOX_ATLAS) and ControllerUI.HasAtlas(TICK_ATLAS)
    and ControllerUI.HasAtlas(TICK_DISABLED_ATLAS))
  check.box = check:CreateTexture(nil, "BORDER")
  if check.flat then
    check.edge = check:CreateTexture(nil, "BACKGROUND")
    check.edge:SetSize(22, 22)
    check.edge:SetPoint("CENTER", check, "CENTER", 0, 0)
    check.edge:SetColorTexture(GOLD[1], GOLD[2], GOLD[3], 1)
    check.box:SetSize(20, 20)
    check.box:SetPoint("CENTER", check, "CENTER", 0, 0)
    WindowParts.SetColor(check.box, DARK)
    check.tick = check:CreateFontString(nil, "ARTWORK", "GameFontNormal")
    check.tick:SetPoint("CENTER", check, "CENTER", 0, 0)
    check.tick:SetText("X")
  else
    check.box:SetAllPoints()
    check.box:SetAtlas(BOX_ATLAS)
    check.tick = check:CreateTexture(nil, "ARTWORK")
    check.tick:SetAllPoints()
  end
  return check
end

local function DrawRowHover(row)
  WindowParts.DrawBand(row)
  DrawTooltip()
end

--- Passes a control's mouse-over on to its row: the mouse leaves the row to enter it.
function Internal.PassHover(control, row)
  control:HookScript("OnEnter", function()
    row.hovered = true
    DrawRowHover(row)
  end)
  control:HookScript("OnLeave", function()
    row.hovered = nil
    DrawRowHover(row)
  end)
end

local function AddFlatBand(button)
  if not button.templated then button.band = ChoiceBox.NewBand(button, "BACKGROUND", 1) end
end

local function NewRowButton(row, text)
  local button = WindowParts.NewRedButton(row, BUTTON_W, BUTTON_H, text)
  button:SetPoint("LEFT", row, "LEFT", CONTROL_X, 0)
  AddFlatBand(button)
  Internal.PassHover(button, row)
  button:SetScript("OnClick", function() Internal.ClickRow(row, "press") end)
  return button
end

local function NewRow(index)
  local row = CreateFrame("Button", nil, frame)
  row:SetSize(ROW.w, ROW.h)
  row:SetPoint("TOPLEFT", frame, "TOPLEFT", ROW.x, RowY(index))
  row.band = row:CreateTexture(nil, "BACKGROUND")
  row.band:SetAllPoints()
  WindowParts.SetColor(row.band, BAND_COLOR)
  row.band:Hide()
  row.label = row:CreateFontString(nil, "ARTWORK", LABEL.font)
  row.label:SetJustifyH("LEFT")
  row.label:SetMaxLines(1)
  row.check = NewCheck(row)
  WindowParts.AddHover(row, DrawRowHover)
  row:SetScript("OnClick", function() OnRowClick(row) end)
  return row
end

---------------------------------------------------------------------------
-- Drawing
---------------------------------------------------------------------------
local function DrawCategories()
  for i, page in ipairs(state.pages) do
    categories[i] = categories[i] or NewCategory(i)
    local button, selected = categories[i], i == state.page
    button.label:SetText(page.label)
    button.label:SetFontObject(selected and "GameFontHighlight" or "GameFontNormal")
    button.selected:SetShown(selected)
    button:Show()
  end
  for i = #state.pages + 1, #categories do
    WindowParts.ClearLook(categories[i], WindowParts.DrawBand)
    categories[i]:Hide()
  end
end

local function DrawLabel(row, data)
  local at = data.parent and CHILD_LABEL or LABEL
  local label = row.label
  label:ClearAllPoints()
  label:SetPoint("LEFT", row, "LEFT", at.x, 0)
  label:SetWidth(at.w)
  label:SetText(data.label)
  if data.enabled then
    label:SetFontObject(at.font)
    SetLabelColor(label, NORMAL_FONT_COLOR, GOLD)
  else
    label:SetFontObject(GRAY_FONT_COLOR and at.font or "GameFontDisable")
    SetLabelColor(label, GRAY_FONT_COLOR, GRAY)
  end
end

local function DrawCheck(check, data)
  check:SetShown(data.kind == "checkbox")
  if data.kind ~= "checkbox" then return end
  if check.flat then
    local color = data.enabled and GOLD or GRAY
    check.tick:SetTextColor(color[1], color[2], color[3], 1)
  else
    check.tick:SetAtlas(data.enabled and TICK_ATLAS or TICK_DISABLED_ATLAS)
  end
  check.tick:SetShown(SettingsData.Get(data))
end

local function DrawRowButton(row, data)
  if data.kind == "button" then
    row.button = row.button or NewRowButton(row, data.button)
    row.button.label:SetText(data.button)
    row.button:SetEnabled(data.enabled)
    -- A disabled button gets no OnEnter, so the row behind it takes the mouse and keeps the description.
    row.button:EnableMouse(data.enabled)
  end
  if row.button then row.button:SetShown(data.kind == "button") end
end

local function ClearRowLooks(row)
  WindowParts.ClearLook(row, WindowParts.DrawBand)
  if row.select then row.select:Reset() end
  if not row.button then return end
  row.button.focusLook = nil
  WindowParts.DrawButtonLook(row.button)
end

local function DrawRows()
  local page = CurrentPage()
  local id = page and page.id
  if id ~= drawnPage then
    -- The rows are reused, so nothing of the old page may stay, the mouse-over included.
    for _, row in ipairs(rows) do ClearRowLooks(row) end
    drawnPage = id
  end
  frame.pageTitle:SetText(page and page.label or "")
  local list = page and page.rows or {}
  for i, data in ipairs(list) do
    rows[i] = rows[i] or NewRow(i)
    rows[i].data = data
    DrawLabel(rows[i], data)
    DrawCheck(rows[i].check, data)
    DrawRowButton(rows[i], data)
    Internal.DrawSelect(rows[i], data)
    rows[i]:Show()
  end
  for i = #list + 1, #rows do
    rows[i].data = nil
    rows[i]:Hide()
  end
end

local function FocusedControl()
  if state.area == "list" then return categories[state.page] end
  if state.area == "rows" then return rows[state.index] end
  return defaults
end

--- The arrow, the glow and the focused control's look, with the controller looks on only. Call after the rows are
-- drawn: a red button's look depends on whether it's enabled.
local function DrawFocus()
  local focused = frame:IsVisible() and Internal.ShowsFocus()
  local target = focused and state.mode == "browse" and FocusedControl() or nil
  for _, button in ipairs(categories) do
    button.focusLook = button == target or nil
    WindowParts.DrawBand(button)
  end
  for _, row in ipairs(rows) do
    row.focusLook = row == target or nil
    WindowParts.DrawBand(row)
    if row.button then
      row.button.focusLook = row.focusLook
      WindowParts.DrawButtonLook(row.button)
    end
  end
  defaults.focusLook = defaults == target or nil
  WindowParts.DrawButtonLook(defaults)
  if target then
    frame.focusArrow:ClearAllPoints()
    frame.focusArrow:SetPoint("RIGHT", target, "LEFT", ARROW_X[state.area], 0)
    frame.focusArrow:SetFrameLevel(WindowParts.ArrowLevel(frame, state.area == "list"))
  end
  ChoiceBox.ShowPointer(frame.focusArrow, target ~= nil)
  if frame.glow then Art.ShowGlow(frame.glow, focused and state.mode ~= "dialog") end
end

local function DrawFooter(refreshLook)
  if Internal.ShowsFocus() then
    ControllerUI.SetFooterPrompts(footer, SettingsState.Prompts(state, CanGoBack()), refreshLook)
  else
    ControllerUI.HideFooter(footer)
  end
end

--- Draws the window from the state. `refreshLook` also redraws the footer's key icons.
function Draw(refreshLook)
  Internal.MatchChoices()
  DrawCategories()
  DrawRows()
  DrawFocus()
  Internal.DrawDefaults()
  DrawFooter(refreshLook)
  DrawTooltip()
end

--- Reads the settings again and redraws, for after any value change. Does nothing while hidden.
function Internal.Redraw(refreshLook)
  if not SettingsWindow.IsShown() then return end
  SettingsState.SetPages(state, ReadPages())
  -- A changed setting can make another module bind the same keys (Bumper Tab Switching takes LB and RB), so
  -- take them back now, not at the next poll. Bind does nothing without focus.
  if frame:IsVisible() then keys.Bind() end
  Draw(refreshLook)
end

---------------------------------------------------------------------------
-- The window
---------------------------------------------------------------------------
local function OnShow()
  Art.PlaySound(SOUNDS.open)
  ns.WindowFocus.Join(frame) -- before the keys, so ours are set last
  keys.ClearPressed()
  Internal.Redraw(true) -- binds the keys
end

--- Every close ends here: Escape, the close X, B, combat and Alt-Z (when only the parent hides).
local function OnHide()
  Art.PlaySound(SOUNDS.close)
  keys.ClearPressed()
  keys.Unbind()
  ns.WindowFocus.Leave(frame)
  if not frame:IsShown() then Internal.fromEditor = false end -- else only the parent hid
  Internal.CloseChoices()
  Internal.CloseDefaults(true)
  ControllerUI.HideFooter(footer)
  ChoiceBox.ShowPointer(frame.focusArrow, false)
  if frame.glow then frame.glow:Hide() end
  for _, button in ipairs(categories) do WindowParts.ClearLook(button, WindowParts.DrawBand) end
  for _, row in ipairs(rows) do ClearRowLooks(row) end
  defaults.focusLook = nil
  WindowParts.DrawButtonLook(defaults)
  Tooltip.Hide(frame)
end

local function DrawPortrait()
  if not frame.templated then return end
  if not pcall(frame.SetPortraitToAsset, frame, PORTRAIT) then
    frame:SetPortraitToAsset(ns.RingEditor.FALLBACK_PORTRAIT_ICON)
  end
end

local function NewPageTitle()
  local known = type(GameFontHighlightHuge) == "table"
  frame.pageTitle = frame:CreateFontString(nil, "ARTWORK", known and "GameFontHighlightHuge" or "GameFontNormalHuge")
  if not known then frame.pageTitle:SetTextColor(1, 1, 1, 1) end
  frame.pageTitle:SetJustifyH("LEFT")
  Place(frame.pageTitle, PAGE_TITLE)
end

local function NewDefaults()
  local text = ns.RingBarLayout.Text(_G, "SETTINGS_DEFAULTS", "Defaults")
  defaults = WindowParts.NewRedButton(frame, DEFAULTS.w, DEFAULTS.h, text)
  Place(defaults, DEFAULTS)
  AddFlatBand(defaults)
  defaults:SetScript("OnClick", OnDefaultsClick)
end

local function NewKeys()
  local owner = CreateFrame("Frame", nil, frame)
  owner:EnableMouse(false)
  frame.keyOwner = owner
  keys = ns.WindowKeys.New({
    owner = owner, prefix = "SofaboundSettings_Key", bindings = BINDINGS, release = { B = true },
    onInput = Internal.OnInput, window = frame,
  })
  -- What was open stays: only the keys and the looks change.
  ns.WindowFocus.Register(frame, function(focused)
    keys.ClearPressed()
    if not focused then keys.Unbind() end
    Internal.HoldDefaultsKeys(focused)
    Internal.Redraw(true) -- binds the keys while focused
  end)
end

local function CreateWindow()
  local parent = type(UIParent) == "table" and UIParent or nil
  frame = WindowParts.NewFromTemplate("Frame", NAME, parent, WindowParts.WINDOW_TEMPLATE)
  frame:Hide()
  frame:SetSize(WIDTH, HEIGHT)
  frame:SetPoint("CENTER", parent, "CENTER", 0, 0)
  WindowParts.RaiseWindow(frame)
  frame:SetClampedToScreen(true)
  frame:EnableMouse(true)
  WindowParts.DrawWindow(frame, TITLE, function() SettingsWindow.Close() end)
  DrawPortrait()
  WindowParts.AddFocusGlow(frame)
  frame.listInset = WindowParts.NewInset(frame, 8, -60, 180, 356)
  frame.pageInset = WindowParts.NewInset(frame, 192, -60, 540, 356)
  NewPageTitle()
  NewDefaults()
  frame.divider = WindowParts.NewArt(frame, "ARTWORK", DIVIDER_ATLAS, DIVIDER_COLOR)
  Place(frame.divider, DIVIDER)
  NewKeys()
  footer = ControllerUI.NewFooter(FOOTER_NAME, frame, FOOTER_KEYS)
  footer:SetPoint("TOP", frame, "BOTTOM", 0, -4)
  frame.focusArrow = ChoiceBox.NewPointer(frame, "RIGHT")
  frame:SetScript("OnShow", OnShow)
  frame:SetScript("OnHide", OnHide)
  frame:SetScript("OnMouseUp", Internal.TakesClick) -- closes an open list
  WindowParts.AddToSpecialFrames(NAME)
end

---------------------------------------------------------------------------
-- Open / close
---------------------------------------------------------------------------
--- Why the window can't open now, or nil. Open doesn't show it: the caller does.
function SettingsWindow.Refusal()
  if ns.WindowFocus.InCombat() then return COMBAT_TEXT end
  return nil
end

--- Opens on the first page with focus in the category list, or leaves an open window as it is. Closes open
-- rings, the ring editor (placing too) and What's New first. With `fromEditor`, B goes back to the editor while
-- rings are on. With `rowID`, it starts on that row instead. Returns true when the window is shown.
function SettingsWindow.Open(fromEditor, rowID)
  if SettingsWindow.Refusal() then return false end
  if SettingsWindow.IsShown() then return true end
  if ns.RingEditor then ns.RingEditor.Close() end
  if ns.WhatsNew then ns.WhatsNew.Close() end
  ns.Ring.CloseAll()
  if not frame then CreateWindow() end
  state = SettingsState.New(ReadPages())
  if rowID then SettingsState.GoToRow(state, rowID) end
  Internal.fromEditor = fromEditor == true
  frame:Show()
  return true
end

function SettingsWindow.Close()
  if SettingsWindow.IsShown() then frame:Hide() end
end

function SettingsWindow.Toggle()
  if SettingsWindow.IsShown() then return SettingsWindow.Close() end
  return SettingsWindow.Open()
end

--- Whether the ring editor opened the window. Closing forgets it.
function SettingsWindow.CameFromEditor() return Internal.fromEditor end

function SettingsWindow.IsShown()
  return frame ~= nil and frame:IsShown() and true or false
end

--- Whether the window has the controller keys: shown and focused. Other modules leave the keys alone then.
function SettingsWindow.HoldsKeys()
  return SettingsWindow.IsShown() and ns.WindowFocus.HasFocus(frame)
end

function Internal.State() return state end

--- The window's parts, nil before the first open. Read only.
function Internal.Widgets()
  if not frame then return nil end
  return { frame = frame, categories = categories, rows = rows, defaults = defaults, footer = footer,
    arrow = frame.focusArrow }
end

---------------------------------------------------------------------------
-- Events
---------------------------------------------------------------------------
local function OnStyleChanged() Internal.Redraw(true) end

ns.OnCombatStart(SettingsWindow.Close)
ns.RegisterEvent("GAME_PAD_ACTIVE_CHANGED", OnStyleChanged)
-- Unverified on Forever: an unknown event must not break the rest of the file.
pcall(ns.RegisterEvent, "LOADING_SCREEN_ENABLED", SettingsWindow.Close)
pcall(ns.RegisterEvent, "INPUT_DEVICE_INTERFACE_TRANSITION", OnStyleChanged)
