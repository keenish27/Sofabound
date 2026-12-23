-- The Settings window's Defaults dialog (spec 038), in the look of the ring editor's centred dialogs
-- (RingEditorPopup.lua). It resets settings only (SettingsData.Reset). Its X key is bound only while it's open.
local _, ns = ...

local ipairs = ipairs
local CreateFrame = CreateFrame

local Art, WindowParts = ns.RingEditorArt, ns.WindowParts
local SettingsData, SettingsState = ns.SettingsData, ns.SettingsState
local Internal = ns.SettingsWindowInternal
local ACTIONS = Internal.ACTIONS

local WIDTH, HEIGHT = 412, 110
local TEXT_W, TEXT_TOP = 380, -16
local BUTTON_W, BUTTON_H, BUTTON_BOTTOM, BUTTON_PITCH = 120, 22, 16, 130
local TEXT = "Reset all Sofabound settings, or only the settings on this page?\nYour rings won't change."
-- Left to right, in ControllerUI.KEY_ORDER.
local BUTTONS = {
  { key = "PAD1", input = "A", name = "ALL_SETTINGS", fallback = "All Settings" },
  { key = "PAD3", input = "X", name = "CURRENT_SETTINGS", fallback = "These Settings" },
  { key = "PAD2", input = "B", name = "CANCEL", fallback = "Cancel" },
}
-- The window's contents: under the title bar (and its close X), inside the border.
local DIM = { color = { 0, 0, 0, 0.45 }, left = 5, top = -58, right = -5, bottom = 5 }
-- Above the window's border (500), glow (505) and controls. The Defaults button is raised, so it stays bright.
local LEVELS = { dim = 510, raised = 511, dialog = 520 }
local SOUNDS = { open = "IG_MAINMENU_OPEN", close = "IG_MAINMENU_CLOSE" } -- as the ring editor's dialogs

local dialog, dim, keys
local defaultsLevel -- the Defaults button's own frame level, while it's raised

local function Text(name, fallback) return ns.RingBarLayout.Text(_G, name, fallback) end

---------------------------------------------------------------------------
-- Making it (once, at the first open)
---------------------------------------------------------------------------
local function NewDim(frame)
  dim = CreateFrame("Frame", nil, frame)
  dim:Hide()
  dim:SetFrameLevel(LEVELS.dim)
  dim:SetPoint("TOPLEFT", frame, "TOPLEFT", DIM.left, DIM.top)
  dim:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", DIM.right, DIM.bottom)
  dim:EnableMouse(true)
  dim.shade = dim:CreateTexture(nil, "BACKGROUND")
  dim.shade:SetAllPoints()
  WindowParts.SetColor(dim.shade, DIM.color)
end

local function NewButton(index, spec)
  local button = WindowParts.NewRedButton(dialog, BUTTON_W, BUTTON_H, Text(spec.name, spec.fallback))
  local fromMiddle = index - (#BUTTONS + 1) / 2
  button:SetPoint("BOTTOM", dialog, "BOTTOM", fromMiddle * BUTTON_PITCH, BUTTON_BOTTOM)
  button:SetScript("OnClick", function() Internal.OnInput(spec.input) end)
  WindowParts.AddKeyIcon(button, spec.key, spec.input)
  return button
end

local function NewKeys()
  local owner = CreateFrame("Frame", nil, dialog)
  owner:EnableMouse(false)
  dialog.keyOwner = owner
  -- On release: acting frees the key, and a press's release must not reach Blizzard's X.
  keys = ns.WindowKeys.New({
    owner = owner, prefix = "SofaboundSettings_Key", bindings = { { key = "PAD3", input = "X", suffix = "X" } },
    release = { X = true }, onInput = Internal.OnInput, window = Internal.Widgets().frame,
  })
end

local function Create(frame)
  NewDim(frame)
  dialog = CreateFrame("Frame", nil, frame)
  dialog:Hide()
  dialog:SetFrameStrata("DIALOG")
  dialog:SetFrameLevel(LEVELS.dialog) -- before the children, so they are made above it
  dialog:SetSize(WIDTH, HEIGHT)
  dialog:SetPoint("CENTER", frame:GetParent(), "CENTER", 0, 0)
  dialog:SetClampedToScreen(true)
  dialog:EnableMouse(true)
  Art.DecorateDialog(dialog, Art.DIALOG_BACKGROUND_DARK)
  dialog.text = dialog:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
  dialog.text:SetPoint("TOP", dialog, "TOP", 0, TEXT_TOP)
  dialog.text:SetWidth(TEXT_W)
  dialog.text:SetJustifyH("CENTER")
  dialog.text:SetText(TEXT)
  dialog.dim, dialog.buttons = dim, {}
  for i, spec in ipairs(BUTTONS) do dialog.buttons[i] = NewButton(i, spec) end
  NewKeys()
end

---------------------------------------------------------------------------
-- What the window calls
---------------------------------------------------------------------------
function Internal.OpenDefaults()
  local widgets = Internal.Widgets()
  if not dialog then Create(widgets.frame) end
  SettingsState.SetMode(Internal.State(), "dialog")
  defaultsLevel = widgets.defaults:GetFrameLevel()
  widgets.defaults:SetFrameLevel(LEVELS.raised)
  dim:Show()
  dialog:Show()
  keys.ClearPressed()
  keys.Bind()
  Art.PlaySound(SOUNDS.open)
  Internal.Redraw()
end

--- Closes the dialog, if it's open, and leaves its mode. The caller redraws. `silent` when the whole window
-- closes.
function Internal.CloseDefaults(silent)
  if not (dialog and dialog:IsShown()) then return end
  keys.ClearPressed()
  dialog:Hide()
  dim:Hide()
  keys.Unbind()
  Art.ShowGlow(dialog.glow, false)
  Internal.Widgets().defaults:SetFrameLevel(defaultsLevel)
  SettingsState.SetMode(Internal.State(), "browse")
  if not silent then Art.PlaySound(SOUNDS.close) end
end

--- The window gained or lost the focus: takes or frees X while the dialog is open.
function Internal.HoldDefaultsKeys(focused)
  if not (dialog and dialog:IsShown()) then return end
  keys.ClearPressed()
  if focused then keys.Bind() else keys.Unbind() end
end

--- The dialog's glow and key icons, only with the controller looks on.
function Internal.DrawDefaults()
  if not (dialog and dialog:IsShown()) then return end
  local gamepad = Internal.ShowsFocus()
  Art.ShowGlow(dialog.glow, gamepad)
  for _, button in ipairs(dialog.buttons) do WindowParts.DrawButtonIcon(button, gamepad) end
end

--- The dialog, nil before its first open (tests).
function Internal.DefaultsDialog() return dialog end

---------------------------------------------------------------------------
-- Actions. Focus is still on the Defaults button, which opened it.
---------------------------------------------------------------------------
function ACTIONS.closeDialog()
  Internal.CloseDefaults()
  Internal.Redraw()
end

function ACTIONS.resetAll()
  Internal.CloseDefaults()
  SettingsData.Reset()
  Internal.Redraw()
end

function ACTIONS.resetPage(action)
  Internal.CloseDefaults()
  SettingsData.Reset(action.page)
  Internal.Redraw()
end
