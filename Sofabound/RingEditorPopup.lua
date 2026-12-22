-- The editor's two popups (spec 033, Design "Docked popup" and "Centred dialog"): the docked Add slice
-- picker's frame (RingEditorAddPicker.lua fills it), and the centred dialog for Rename, Delete and Clear.
-- Plain frames, no Blizzard template, never StaticPopup_Show. One is open at a time. A dim over the
-- editor takes every click and closes it like B.
local _, ns = ...

local ipairs, pairs = ipairs, pairs
local math_min = math.min
local CreateFrame, InCombatLockdown = CreateFrame, InCombatLockdown

local ControllerUI, RingBarLayout, Art = ns.ControllerUI, ns.RingBarLayout, ns.RingEditorArt
local Internal = ns.RingEditorInternal

local RingEditorPopup = {}
ns.RingEditorPopup = RingEditorPopup

-- SelectionFrameTemplate's border (Blizzard_SharedXML/Mainline/NineSliceLayouts.lua:234-241).
local BORDER = {
  topLeft = "macropopup-topleft", topRight = "macropopup-topright", bottomLeft = "macropopup-bottomleft",
  bottomRight = "macropopup-bottomright", top = "_macropopup-top", bottom = "_macropopup-bottom",
  left = "!macropopup-left", right = "!macropopup-right",
}
-- The corner with room for buttons, and without (CommunitiesAvatarPickerDialog.lua:55, :63).
local CORNER = { buttons = "macropopup-bottomright", bare = "macropopup-bottomright-nobuttons" }
local BLACK = { 0, 0, 0, 0.8 } -- SharedUIPanelTemplates.xml:1725-1732
local BLACK_INSET = 7
-- The popup is above the editor's border (500), glow (505) and arrow (506), and the dim above all its controls.
local LEVELS = { dim = 510, raised = 511, popup = 520 }
-- The editor's contents: under the title bar (and its close X), inside the border.
local DIM = { color = { 0, 0, 0, 0.45 }, left = 5, top = -58, right = -5, bottom = 5 }
-- Measured in game (spec 033, "Focus glow").
local GLOW = { atlas = "gamepad-uiframemetal-focus", scale = 0.5, left = -7, top = 3, right = 6, bottom = -3 }
-- IG_MAINMENU_OPEN / _CLOSE as Blizzard's popups (GameDialog.lua:758, :769).
local KINDS = {
  rename = { dialog = true, width = 320, height = 136, open = "IG_MAINMENU_OPEN", close = "IG_MAINMENU_CLOSE" },
  confirm = { dialog = true, width = 320, height = 110, open = "IG_MAINMENU_OPEN", close = "IG_MAINMENU_CLOSE" },
  -- overhang: room kept on screen for the side tabs outside the popup's right edge. They take 39 px (44 less the
  -- 5 inside); 50 leaves some to spare and makes PlaceWindow's 410 (360 + 50).
  add = { width = 360, height = Internal.HEIGHT, buttons = true, overhang = 50, -- the editor's full height
    open = "IG_CHARACTER_INFO_OPEN" }, -- as the Macro window's icon popup (Blizzard_MacroIconSelector.lua:11)
}
local BUTTON_SOUND = "GS_TITLE_OPTION_OK"
-- Accept / Cancel and Yes / No, as Blizzard's RENAME_PET and CONFIRM_DELETE_EQUIPMENT_SET.
local LABELS = {
  rename = { { "ACCEPT", "Accept" }, { "CANCEL", "Cancel" } },
  confirm = { { "YES", "Yes" }, { "NO", "No" } },
}

local BUTTON = { w = 78, h = 22, right = -11, bottom = 13 }
local DIALOG_BUTTON = { w = 120, h = 22, x = 65, bottom = 16 }
local TEXT_W, TEXT_TOP = 290, -16
local RENAME = { headerFont = "GameFontHighlight", boxY = -38, boxX = 97, boxW = 131, boxH = 20, boxHFlat = 22,
  messageY = -64, messageH = 26, messageFont = "GameFontRedSmall",
  header = "Enter Ring Name (Max 8 Letters or Digits):" }
local CONFIRM = { textH = 48, textFont = "GameFontHighlight" }
local CELL_COLOR = { 0, 0, 0, 0.5 }

local popup, dialog, dim
local contents = {}   -- kind -> its content frame
local current = nil   -- the kind shown, or nil
local raised = nil    -- { control, level } while a control is drawn above the dim

local function Text(name, fallback) return RingBarLayout.Text(_G, name, fallback) end

--- The labels of the OK and cancel buttons of a dialog kind.
local function Labels(kind)
  local pair = LABELS[kind]
  return Text(pair[1][1], pair[1][2]), Text(pair[2][1], pair[2][2])
end

---------------------------------------------------------------------------
-- Making it
---------------------------------------------------------------------------
local function NewPopup(editor)
  popup = CreateFrame("Frame", nil, editor)
  popup:SetFrameLevel(LEVELS.popup) -- before the children, so they are made above it
  popup:SetPoint("TOPLEFT", editor, "TOPRIGHT", 0, 0)
  popup:SetClampedToScreen(true)
  popup:EnableMouse(true)
  popup.border = Art.NewBorder(popup, BORDER)
  if popup.border then
    popup.background = popup:CreateTexture(nil, "BACKGROUND", nil, -5)
    popup.background:SetPoint("TOPLEFT", popup, "TOPLEFT", BLACK_INSET, -BLACK_INSET)
    popup.background:SetPoint("BOTTOMRIGHT", popup, "BOTTOMRIGHT", -BLACK_INSET, BLACK_INSET)
    popup.background:SetColorTexture(BLACK[1], BLACK[2], BLACK[3], BLACK[4])
  else
    popup.fallback = Art.NewFallback(popup)
  end
  popup.glow = Art.NewFocusGlow(popup, popup, GLOW)
  popup:Hide()
end

local function NewDialog(editor)
  dialog = CreateFrame("Frame", nil, editor)
  dialog:SetFrameStrata("DIALOG")
  dialog:SetFrameLevel(LEVELS.popup) -- before the children, so they are made above it
  dialog:SetPoint("CENTER", editor.anchorParent or editor, "CENTER", 0, 0)
  dialog:SetClampedToScreen(true)
  dialog:EnableMouse(true)
  Art.DecorateDialog(dialog, Art.DIALOG_BACKGROUND_DARK)
  -- Also runs when only a parent hides (Alt-Z).
  dialog:SetScript("OnHide", function() Art.ShowGlow(dialog.glow, false) end)
  dialog:Hide()
end

--- The frame that is open, or nil.
local function OpenFrame()
  local spec = current and KINDS[current]
  if not spec then return nil end
  return spec.dialog and dialog or popup
end

--- The slot or ring card (New Ring included) under the pointer, as a drop target, or nil.
local function UnderPointer()
  -- Where the open popup overlaps a cell, it is what was released on. A hidden one never blocks.
  local open = OpenFrame()
  if open and open:IsVisible() and open:IsMouseOver() then return nil end
  for i, card in ipairs(ns.RingEditorList.Cards()) do
    if card:IsVisible() and card:IsMouseOver() then return "tabs", i end
  end
  local newRing = ns.RingEditorList.NewRing()
  if newRing and newRing:IsVisible() and newRing:IsMouseOver() then
    return "tabs", #Internal.LiveRings() + 1
  end
  for n, slot in ipairs(Internal.Slots()) do
    if slot:IsVisible() and slot:IsMouseOver() then return "slots", n end
  end
  return nil
end

local function DimClicked(mayDrop)
  local area, index
  if mayDrop then area, index = UnderPointer() end
  RingEditorPopup.Absorb(area, index)
end

local function NewDim(editor)
  dim = CreateFrame("Frame", nil, editor)
  dim:SetFrameLevel(LEVELS.dim)
  dim:SetPoint("TOPLEFT", editor, "TOPLEFT", DIM.left, DIM.top)
  dim:SetPoint("BOTTOMRIGHT", editor, "BOTTOMRIGHT", DIM.right, DIM.bottom)
  dim:EnableMouse(true)
  dim.shade = dim:CreateTexture(nil, "BACKGROUND")
  dim.shade:SetAllPoints()
  dim.shade:SetColorTexture(DIM.color[1], DIM.color[2], DIM.color[3], DIM.color[4])
  dim:SetScript("OnMouseUp", function(_, button) DimClicked(button == "LeftButton") end)
  dim:SetScript("OnReceiveDrag", function() DimClicked(true) end)
  dim:Hide()
end

local function NewContent(parent)
  local content = CreateFrame("Frame", nil, parent)
  content:SetAllPoints(parent)
  content:Hide()
  return content
end

--- A red button of `size` that acts as `input` ("A" or "B") in the editor.
local function NewButton(parent, text, input, size)
  local button = Internal.NewRedButton(parent, size.w, size.h, text)
  button:SetScript("OnClick", function() Internal.OnPopupButton(input) end)
  return button
end

-- Rename's edit box. The template keeps its own Tab and focus-highlight scripts; Enter, Escape and text
-- changes are ours. Without the template: a plain box with a font (it can't hold text without one) and a
-- flat background.
local function NewEditBox(content)
  local box = ns.RingEditor.NewFromTemplate("EditBox", nil, content, ns.RingEditor.INPUT_TEMPLATE)
  box:SetAutoFocus(false)
  box:SetMultiLine(false)
  box:SetMaxLetters(ns.RingData.MAX_ID_LENGTH)
  if box.templated then
    -- The border art's left edge sticks out 5 pixels to the left of the box.
    box:SetSize(RENAME.boxW, RENAME.boxH)
    box:SetPoint("TOPLEFT", content, "TOPLEFT", RENAME.boxX, RENAME.boxY)
  else
    box:SetSize(RENAME.boxW, RENAME.boxHFlat)
    box:SetPoint("TOPLEFT", content, "TOPLEFT", RENAME.boxX - 3, RENAME.boxY)
    box:SetFontObject("GameFontHighlight")
    local bg = box:CreateTexture(nil, "BACKGROUND")
    bg:SetAllPoints()
    Internal.SetColor(bg, CELL_COLOR)
  end
  box:SetScript("OnTextChanged", function(_, userInput)
    if userInput then content.message:SetText("") end
  end)
  box:SetScript("OnEnterPressed", function() Internal.OnPopupButton("A") end)
  box:SetScript("OnEscapePressed", function() Internal.OnPopupButton("B") end)
  box:Hide()
  return box
end

-- The A or B icon of a dialog button (spec 036), hidden until DrawIcons.
local function AddKeyIcon(button, key, fallback)
  button.keyIcon = ControllerUI.NewKeyIcon(nil, button, key, fallback, ControllerUI.BUTTON_ICON_SIZE, true)
  button.keyIcon:Hide()
  button.labelWidth = button.label:GetWidth()
end

local function NewDialogButtons(content, kind)
  local okText, cancelText = Labels(kind)
  content.ok = NewButton(content, okText, "A", DIALOG_BUTTON)
  content.ok:SetPoint("BOTTOM", content, "BOTTOM", -DIALOG_BUTTON.x, DIALOG_BUTTON.bottom)
  content.cancel = NewButton(content, cancelText, "B", DIALOG_BUTTON)
  content.cancel:SetPoint("BOTTOM", content, "BOTTOM", DIALOG_BUTTON.x, DIALOG_BUTTON.bottom)
  AddKeyIcon(content.ok, "PAD1", "A")
  AddKeyIcon(content.cancel, "PAD2", "B")
end

local function NewRename()
  local content = NewContent(dialog)
  content.header = content:CreateFontString(nil, "ARTWORK", RENAME.headerFont)
  content.header:SetPoint("TOP", content, "TOP", 0, TEXT_TOP)
  content.header:SetWidth(TEXT_W)
  content.header:SetJustifyH("CENTER")
  content.header:SetText(RENAME.header)
  content.message = content:CreateFontString(nil, "ARTWORK", RENAME.messageFont)
  content.message:SetPoint("TOP", content, "TOP", 0, RENAME.messageY)
  content.message:SetSize(TEXT_W, RENAME.messageH)
  content.message:SetJustifyH("CENTER")
  content.message:SetJustifyV("TOP")
  content.editBox = NewEditBox(content)
  NewDialogButtons(content, "rename")
  return content
end

local function NewConfirm()
  local content = NewContent(dialog)
  content.text = content:CreateFontString(nil, "ARTWORK", CONFIRM.textFont)
  content.text:SetPoint("TOP", content, "TOP", 0, TEXT_TOP)
  content.text:SetSize(TEXT_W, CONFIRM.textH)
  content.text:SetJustifyH("CENTER")
  content.text:SetJustifyV("MIDDLE")
  NewDialogButtons(content, "confirm")
  return content
end

local function NewAdd()
  local content = NewContent(popup)
  content.cancel = NewButton(content, Text("CANCEL", "Cancel"), "B", BUTTON)
  content.cancel:SetPoint("BOTTOMRIGHT", content, "BOTTOMRIGHT", BUTTON.right, BUTTON.bottom)
  return content
end

--- Makes the popup, the dialog, the dim and the contents on the editor window (once; CreateWindow calls it).
function RingEditorPopup.Create(editor)
  if popup then return end
  NewPopup(editor)
  NewDialog(editor)
  NewDim(editor)
  contents.rename, contents.confirm, contents.add = NewRename(), NewConfirm(), NewAdd()
end

---------------------------------------------------------------------------
-- Showing it
---------------------------------------------------------------------------
local function RestoreRaised()
  if raised then raised.control:SetFrameLevel(raised.level) end
  raised = nil
end

--- Swaps the bottom-right corner: with room for buttons or without. Keeps the old one if the atlas is missing.
local function DrawCorner(hasButtons)
  local pieces = popup.border
  local atlas = hasButtons and CORNER.buttons or CORNER.bare
  if pieces and ControllerUI.HasAtlas(atlas) then pieces.bottomRight:SetAtlas(atlas, true) end
end

--- Shows the popup or dialog with the content of `kind`, at `width` x `height` (a kind's own size when nil;
-- the popup's only), and the dim. One kind at a time: another is hidden. Plays the show sound only when
-- nothing was open. Returns false with no such kind.
function RingEditorPopup.Open(kind, width, height, hasButtons)
  local spec, content = KINDS[kind], contents[kind]
  if not (popup and spec and content) then return false end
  local wasOpen = current ~= nil
  for other, frame in pairs(contents) do
    if other ~= kind then frame:Hide() end
  end
  local shown, other = popup, dialog
  if spec.dialog then shown, other = dialog, popup end
  other:Hide()
  current = kind
  shown:SetSize(width or spec.width, height or spec.height)
  if not spec.dialog then
    popup:SetClampRectInsets(0, spec.overhang, 0, 0)
    DrawCorner(hasButtons == nil and spec.buttons or hasButtons)
  end
  content:Show()
  dim:Show()
  shown:Show()
  if not wasOpen then Art.PlaySound(spec.open) end
  return true
end

--- Hides the popup, the dialog and the dim, puts the raised control back and turns the glows off. Plays the
-- dialog's close sound when it was open, unless `silent` (the whole editor hiding). Safe when closed.
function RingEditorPopup.Close(silent)
  if not popup then return end
  local spec = current and KINDS[current]
  current = nil
  for _, content in pairs(contents) do content:Hide() end
  popup:Hide()
  dialog:Hide()
  dim:Hide()
  RestoreRaised()
  Art.ShowGlow(popup.glow, false)
  Art.ShowGlow(dialog.glow, false)
  if spec and spec.close and not silent then Art.PlaySound(spec.close) end
end

--- Draws `control` above the dim while a popup is open (its level goes back when the popup closes).
function RingEditorPopup.SetRaised(control)
  if raised and raised.control == control then return end
  RestoreRaised()
  if control and current then
    raised = { control = control, level = control:GetFrameLevel() }
    control:SetFrameLevel(LEVELS.raised)
  end
end

--- The open window's glow: on while it's open and `focused` (the editor shown in the gamepad style).
-- Only one window has it.
function RingEditorPopup.DrawGlow(focused)
  if not popup then return end
  local spec = current and KINDS[current]
  local dialogOpen = spec ~= nil and spec.dialog == true
  Art.ShowGlow(popup.glow, focused and current ~= nil and not dialogOpen)
  Art.ShowGlow(dialog.glow, focused and dialogOpen)
end

-- The labels are wider than their text, so the icon goes by the drawn width from the label's centre.
local function DrawButtonIcon(button, shown)
  local icon, label = button.keyIcon, button.label
  local space = shown and ControllerUI.BUTTON_ICON_SIZE + ControllerUI.BUTTON_ICON_GAP or 0
  local width = button.labelWidth - space
  label:SetWidth(width)
  label:ClearAllPoints()
  label:SetPoint("CENTER", button, "CENTER", space / 2, 0)
  icon:SetShown(shown)
  if not shown then return end
  ControllerUI.SetIconLook(icon, true) -- re-read each time: the controller may have changed
  local half = math_min(label:GetStringWidth(), width) / 2
  icon:ClearAllPoints()
  icon:SetPoint("RIGHT", label, "CENTER", -(half + ControllerUI.BUTTON_ICON_GAP), 0)
end

--- Shows or hides the A and B icons on the dialog's buttons and moves their text to match.
function RingEditorPopup.DrawIcons(gamepad)
  if not dialog then return end
  for _, content in ipairs({ contents.rename, contents.confirm }) do
    DrawButtonIcon(content.ok, gamepad)
    DrawButtonIcon(content.cancel, gamepad)
  end
end

--- A click or release on the dimmed editor (or on the raised control) over `area` and `index`: closes the
-- popup like B, then lands a drop on a slot or ring card if something is on the cursor. Returns false when
-- no popup was open.
function RingEditorPopup.Absorb(area, index)
  if current == nil or InCombatLockdown() then return false end
  Internal.ClosePopup()
  if (area == "slots" or area == "tabs") and ns.RingEditorDrag.HasCursor() then
    return ns.RingEditorDrag.Drop(area, index)
  end
  -- The same release must not reach the slot area now that the dim is gone.
  ns.RingEditorDrag.BlockRelease()
  return true
end

--- The Add picker's Cancel sound (mouse or controller). The dialog's buttons play none.
function RingEditorPopup.PlayButtonSound() Art.PlaySound(BUTTON_SOUND) end

function RingEditorPopup.IsOpen() return current ~= nil end
--- Whether the centred dialog (Rename, Delete, Clear) is the one open.
function RingEditorPopup.IsDialog() return current ~= nil and KINDS[current].dialog == true end
function RingEditorPopup.Kind() return current end
function RingEditorPopup.Frame() return popup end
function RingEditorPopup.Dialog() return dialog end
function RingEditorPopup.Dim() return dim end
function RingEditorPopup.Rename() return contents.rename end
function RingEditorPopup.Confirm() return contents.confirm end
function RingEditorPopup.Add() return contents.add end
