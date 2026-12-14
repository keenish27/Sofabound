-- The editor's docked popup (spec 033, Design "Docked popup"): Rename, the confirms and the Add slice
-- picker's frame (RingEditorAddPicker.lua fills it). Plain frames, no Blizzard template. A dim over the
-- editor takes every click and closes the popup like B.
local _, ns = ...

local ipairs, pairs = ipairs, pairs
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
local KINDS = {
  rename = { width = 360, height = 124, buttons = true, overhang = 0 },
  confirm = { width = 360, height = 110, buttons = true, overhang = 0 },
  -- overhang: room kept on screen for the side tabs outside the popup's right edge. They take 39 px (44 less the
  -- 5 inside); 50 leaves some to spare and makes PlaceWindow's 410 (360 + 50).
  add = { width = 360, height = Internal.HEIGHT, buttons = true, overhang = 50 }, -- the editor's full height
}
-- IG_CHARACTER_INFO_OPEN as the Macro window's icon popup (Blizzard_MacroIconSelector.lua:11).
local SOUNDS = { open = "IG_CHARACTER_INFO_OPEN", button = "GS_TITLE_OPTION_OK" }

local BUTTON = { w = 78, h = 22, right = -11, bottom = 13, gap = 2 }
local RENAME = { headerX = 24, headerY = -21, headerFont = "GameFontHighlightSmall", boxY = -40, boxW = 182,
  boxH = 20, boxHFlat = 22, messageY = -64, messageW = 312, messageFont = "GameFontRedSmall",
  header = "Enter Ring Name (Max 8 Letters or Digits):" }
local CONFIRM = { textTop = -22, textW = 320, textFont = "GameFontHighlight", buttonBottom = 13, buttonGap = 4 }
local CELL_COLOR = { 0, 0, 0, 0.5 }

local popup, dim
local contents = {}   -- kind -> its content frame
local current = nil   -- the kind shown, or nil
local raised = nil    -- { control, level } while a control is drawn above the dim

local function Text(name, fallback) return RingBarLayout.Text(_G, name, fallback) end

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

--- The slot or ring card (New Ring included) under the pointer, as a drop target, or nil.
local function UnderPointer()
  -- Where the popup overlaps a cell, the popup is what was released on.
  if popup and popup:IsMouseOver() then return nil end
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

local function NewContent()
  local content = CreateFrame("Frame", nil, popup)
  content:SetAllPoints(popup)
  content:Hide()
  return content
end

--- A red button that acts as `input` ("A" or "B") in the editor.
local function NewButton(parent, text, input)
  local button = Internal.NewRedButton(parent, BUTTON.w, BUTTON.h, text)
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
    box:SetPoint("TOPLEFT", content, "TOPLEFT", RENAME.headerX + 5, RENAME.boxY)
  else
    box:SetSize(RENAME.boxW, RENAME.boxHFlat)
    box:SetPoint("TOPLEFT", content, "TOPLEFT", RENAME.headerX, RENAME.boxY)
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

local function NewRename()
  local content = NewContent()
  content.header = content:CreateFontString(nil, "ARTWORK", RENAME.headerFont)
  content.header:SetPoint("TOPLEFT", content, "TOPLEFT", RENAME.headerX, RENAME.headerY)
  content.header:SetText(RENAME.header)
  content.message = content:CreateFontString(nil, "ARTWORK", RENAME.messageFont)
  content.message:SetPoint("TOPLEFT", content, "TOPLEFT", RENAME.headerX, RENAME.messageY)
  content.message:SetWidth(RENAME.messageW)
  content.message:SetJustifyH("LEFT")
  content.editBox = NewEditBox(content)
  content.cancel = NewButton(content, Text("CANCEL", "Cancel"), "B")
  content.cancel:SetPoint("BOTTOMRIGHT", content, "BOTTOMRIGHT", BUTTON.right, BUTTON.bottom)
  content.ok = NewButton(content, Text("OKAY", "Okay"), "A")
  content.ok:SetPoint("RIGHT", content.cancel, "LEFT", -BUTTON.gap, 0)
  return content
end

local function NewConfirm()
  local content = NewContent()
  content.text = content:CreateFontString(nil, "ARTWORK", CONFIRM.textFont)
  content.text:SetPoint("TOP", content, "TOP", 0, CONFIRM.textTop)
  content.text:SetWidth(CONFIRM.textW)
  content.text:SetJustifyH("CENTER")
  content.ok = NewButton(content, Text("YES", "Yes"), "A")
  content.ok:SetPoint("BOTTOM", content, "BOTTOM", -(BUTTON.w + CONFIRM.buttonGap) / 2, CONFIRM.buttonBottom)
  content.cancel = NewButton(content, Text("NO", "No"), "B")
  content.cancel:SetPoint("BOTTOM", content, "BOTTOM", (BUTTON.w + CONFIRM.buttonGap) / 2, CONFIRM.buttonBottom)
  return content
end

local function NewAdd()
  local content = NewContent()
  content.cancel = NewButton(content, Text("CANCEL", "Cancel"), "B")
  content.cancel:SetPoint("BOTTOMRIGHT", content, "BOTTOMRIGHT", BUTTON.right, BUTTON.bottom)
  return content
end

--- Makes the popup, the dim and the contents on the editor window (once; CreateWindow calls it).
function RingEditorPopup.Create(editor)
  if popup then return end
  NewPopup(editor)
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

--- Shows the popup with the content of `kind`, at `width` x `height` (a kind's own size when nil), and the
-- dim. One kind at a time: another is hidden. Plays the show sound only when it was closed. Returns false
-- with no such kind.
function RingEditorPopup.Open(kind, width, height, hasButtons)
  local spec, content = KINDS[kind], contents[kind]
  if not (popup and spec and content) then return false end
  local wasOpen = current ~= nil
  for other, frame in pairs(contents) do
    if other ~= kind then frame:Hide() end
  end
  current = kind
  popup:SetSize(width or spec.width, height or spec.height)
  popup:SetClampRectInsets(0, spec.overhang, 0, 0)
  if hasButtons == nil then hasButtons = spec.buttons end
  DrawCorner(hasButtons)
  content:Show()
  dim:Show()
  popup:Show()
  if not wasOpen then Art.PlaySound(SOUNDS.open) end
  return true
end

--- Hides the popup and the dim, puts the raised control back and turns the glow off. No sound. Safe when closed.
function RingEditorPopup.Close()
  if not popup then return end
  current = nil
  for _, content in pairs(contents) do content:Hide() end
  popup:Hide()
  dim:Hide()
  RestoreRaised()
  Art.ShowGlow(popup.glow, false)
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

--- The popup's glow: on while it's open and `focused` (the editor shown in the gamepad style).
function RingEditorPopup.DrawGlow(focused)
  if popup then Art.ShowGlow(popup.glow, focused and current ~= nil) end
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

--- The sound of a popup button, for the editor's A and B while one is open (mouse or controller).
function RingEditorPopup.PlayButtonSound() Art.PlaySound(SOUNDS.button) end

function RingEditorPopup.IsOpen() return current ~= nil end
function RingEditorPopup.Kind() return current end
function RingEditorPopup.Frame() return popup end
function RingEditorPopup.Dim() return dim end
function RingEditorPopup.Rename() return contents.rename end
function RingEditorPopup.Confirm() return contents.confirm end
function RingEditorPopup.Add() return contents.add end
