-- The Settings window's select rows (spec 038): each is a ChoiceBox on its row. The list's keys are in
-- SettingsState.lua (mode "choices"), entered only once the control says its list opened.
local _, ns = ...

local ipairs = ipairs
local CreateFrame = CreateFrame

local ChoiceBox, SettingsData, SettingsState = ns.ChoiceBox, ns.SettingsData, ns.SettingsState
local Internal = ns.SettingsWindowInternal
local ACTIONS = Internal.ACTIONS

local WIDTH = 281 -- a ChoiceBox's
local STEP_SOUND = "IG_MAINMENU_OPTION_CHECKBOX_ON"

local openRow = nil -- the row whose list is open

local function FocusedRow() return Internal.Widgets().rows[Internal.State().index] end

---------------------------------------------------------------------------
-- Mouse
---------------------------------------------------------------------------
--- As in the ring editor's Style list, a click on the open list's own arrow closes it and steps too.
local function OnStep(row, step)
  if openRow == row and Internal.Usable() then Internal.CloseChoices() end
  Internal.ClickRow(row, "step", step)
end

local function OnChoose(value)
  if Internal.Usable() then ACTIONS.choose({ value = value }) end
end

---------------------------------------------------------------------------
-- Drawing
---------------------------------------------------------------------------
local function Parts(select) return { select.back, select.box, select.next } end

local function NewSelect(row, data)
  local area = CreateFrame("Frame", nil, row)
  area:SetSize(WIDTH, ChoiceBox.BOX_H)
  area:SetPoint("LEFT", row, "LEFT", Internal.CONTROL_X, 0)
  local select = ChoiceBox.New(area, {
    choices = data.choices, value = SettingsData.Get(data), bounds = Internal.Widgets().frame,
    onStep = function(step) OnStep(row, step) end,
    onBoxClick = function() Internal.ClickRow(row, "openChoices") end,
    onChoose = OnChoose,
    showFocus = Internal.ShowsFocus,
  })
  for _, part in ipairs(Parts(select)) do Internal.PassHover(part, row) end
  return select
end

--- The row's select for this many choices: the pages share the rows, and a ChoiceBox can't change its number
--  of choices.
local function SelectFor(row, data)
  local count = #data.choices
  row.selects = row.selects or {}
  row.selects[count] = row.selects[count] or NewSelect(row, data)
  return row.selects[count]
end

--- Draws the row's select from its saved value, or hides it on any other kind of row.
function Internal.DrawSelect(row, data)
  local select = data.kind == "select" and SelectFor(row, data) or nil
  if row.select and row.select ~= select then row.select.parent:Hide() end
  if not select then return end
  row.select = select
  select:SetChoices(data.choices)
  select:SetValue(SettingsData.Get(data))
  select:SetEnabled(data.enabled)
  -- The row behind takes a disabled part's mouse: it keeps the description, and a click closes an open list.
  for _, part in ipairs(Parts(select)) do part:EnableMouse(part:IsEnabled()) end
  select.parent:Show()
end

---------------------------------------------------------------------------
-- The list and the window's mode
---------------------------------------------------------------------------
--- Closes the list, if one is open, and leaves its mode. The caller redraws.
function Internal.CloseChoices()
  if openRow then openRow.select:Close() end
  openRow = nil
  SettingsState.SetMode(Internal.State(), "browse")
end

--- Closes the list when its row lost the focus, as when its master is turned off elsewhere.
function Internal.MatchChoices()
  if openRow and FocusedRow() ~= openRow then Internal.CloseChoices() end
end

---------------------------------------------------------------------------
-- Actions
---------------------------------------------------------------------------
local function Save(data, value)
  if SettingsData.Set(data, value) then ns.RingEditorArt.PlaySound(STEP_SOUND) end
  Internal.Redraw()
end

function ACTIONS.step(action)
  local data = FocusedRow().data
  local value = ChoiceBox.StepValue(data.choices, SettingsData.Get(data), action.step)
  if value == nil then return Internal.Redraw() end -- at the end; a click may have moved the focus
  Save(data, value)
end

function ACTIONS.openChoices()
  local row = FocusedRow()
  if row.select:Open() then
    openRow = row
    SettingsState.SetMode(Internal.State(), "choices")
  end
  Internal.Redraw()
end

function ACTIONS.moveHighlight(action) openRow.select:MoveHighlight(action.step) end

function ACTIONS.closeChoices()
  Internal.CloseChoices()
  Internal.Redraw()
end

--- Saves the clicked value, or the highlighted one (A). Values can be false. The current one saves nothing.
function ACTIONS.choose(action)
  local value = action.value
  if value == nil then value = openRow.select:GetHighlighted() end
  local data = openRow.data
  Internal.CloseChoices()
  Save(data, value)
end
