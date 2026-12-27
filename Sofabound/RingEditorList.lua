-- The ring editor's left list (spec 033): up to 8 ring cards copied from Blizzard's Equipment Manager set
-- cards, and New Ring under them. Frames and looks only: the focus model is RingEditorState's, and the
-- clicks, drops and drags go to the same editor and drag code as before.
-- Needs RingEditor.lua's private table (ns.RingEditorInternal), read at call time.
local _, ns = ...

local ipairs = ipairs
local CreateFrame = CreateFrame

local RingEditorState, ChoiceBox = ns.RingEditorState, ns.ChoiceBox

local RingEditorList = {}
ns.RingEditorList = RingEditorList
local Internal, WindowParts = ns.RingEditorInternal, ns.WindowParts

RingEditorList.NEW_RING_TEXT = "New Ring"

-- PaperDollFrame.xml (Blizzard_UIPanels_Game/Camelot): GearSetButtonTemplate for the card, its art and the
-- icon; PaperDollTertiaryButtonTemplate and the New Set button for New Ring.
local CARD = {
  w = 194, h = 44, x = 3, y = -3, -- from the list inset's top left, inside its border
  art = "UI-Character-Info-OutfitCard", hover = "UI-Character-Info-OutfitCard-Hover",
  selected = "UI-Character-Info-OutfitCard-Selected", iconFrame = "UI-Character-Info-OutfitIcon-Frame",
  artX = 42, artW = 152, artH = 49, icon = 36, iconX = 4, textX = 55, textW = 98, textH = 38, textLines = 2,
  font = "GameFontNormalLeft",
}
local NEW_RING = {
  w = 180, h = 34, bottom = 6, addAtlas = "UI-Character-Info-Icon-Add", addX = 13, textX = 35, textW = 140,
  font = "GameFontGreen", arrowX = -34, -- its left edge sits 7 px right of a card's: the arrow lines up
  atlas = { normal = "common-button-tertiary-normal", hover = "common-button-tertiary-hover",
    pressed = "common-button-tertiary-pressed", disabled = "common-button-tertiary-disabled" },
  flat = { normal = { 0, 0, 0, 0.5 }, hover = { 0.15, 0.15, 0.15, 0.6 }, pressed = { 0, 0, 0, 0.8 },
    disabled = { 0, 0, 0, 0.25 } },
}
local CLEAR_COLOR = { 0, 0, 0, 0 } -- a missing frame atlas draws nothing

local cards, newRing = {}, nil

--- A texture on `parent` with `atlas` (flat `color` when this client lacks it), in `layer` at `sublevel`.
local function NewArt(parent, layer, sublevel, atlas, color)
  local texture = parent:CreateTexture(nil, layer, nil, sublevel)
  WindowParts.SetArt(texture, atlas, color)
  return texture
end

---------------------------------------------------------------------------
-- Cards
---------------------------------------------------------------------------
-- The hover art over the selected art (so hover shows on a selected card without replacing it), or the
-- gray band when the hover atlas is missing.
local function NewHover(card)
  if not ns.ControllerUI.HasAtlas(CARD.hover) then return ChoiceBox.NewBand(card, "BACKGROUND", 2) end
  local hover = NewArt(card, "BACKGROUND", 2, CARD.hover)
  hover:SetSize(CARD.artW, CARD.artH)
  hover:SetPoint("TOPLEFT", card, "TOPLEFT", CARD.artX, 0)
  hover:Hide()
  return hover
end

local function NewCardArt(card)
  card.art = NewArt(card, "BACKGROUND", 0, CARD.art, Internal.CELL_COLOR)
  card.selected = NewArt(card, "BACKGROUND", 1, CARD.selected, Internal.SELECTED_COLOR)
  for _, art in ipairs({ card.art, card.selected }) do
    art:SetSize(CARD.artW, CARD.artH)
    art:SetPoint("TOPLEFT", card, "TOPLEFT", CARD.artX, 0)
  end
  card.selected:Hide()
  card.band = NewHover(card) -- WindowParts.DrawBand shows it for focus or the mouse
end

-- The icon, with its frame outside the card art.
local function NewCardIcon(card)
  card.icon = card:CreateTexture(nil, "ARTWORK", nil, -1)
  card.icon:SetSize(CARD.icon, CARD.icon)
  card.icon:SetPoint("LEFT", card, "LEFT", CARD.iconX, 0)
  card.icon:SetTexCoord(0.03125, 0.96875, 0.03125, 0.96875) -- GearSetButtonMixin:OnLoad's crop
  card.iconFrame = NewArt(card, "ARTWORK", 0, CARD.iconFrame, CLEAR_COLOR)
  if card.iconFrame:GetAtlas() then card.iconFrame:SetAtlas(CARD.iconFrame, true) end
  card.iconFrame:SetPoint("CENTER", card.icon, "CENTER", 0, 0)
end

local function NewCard(i)
  local frame = Internal.Frame()
  local card = CreateFrame("Button", nil, frame)
  card:SetSize(CARD.w, CARD.h)
  card:SetPoint("TOPLEFT", frame, "TOPLEFT", Internal.INSET_X + CARD.x, Internal.INSET_Y + CARD.y - (i - 1) * CARD.h)
  NewCardArt(card)
  NewCardIcon(card)
  card.label = card:CreateFontString(nil, "ARTWORK", CARD.font)
  card.label:SetPoint("LEFT", card, "LEFT", CARD.textX, 0)
  card.label:SetSize(CARD.textW, CARD.textH)
  card.label:SetMaxLines(CARD.textLines)
  WindowParts.AddHover(card, WindowParts.DrawBand)
  card:SetScript("OnClick", function() Internal.OnMouseClick("tabs", i) end)
  card:SetScript("OnReceiveDrag", function() ns.RingEditorDrag.Drop("tabs", i) end)
  card:RegisterForDrag("LeftButton") -- a card drag puts the ring's macro on the cursor (spec 018)
  card:SetScript("OnDragStart", function() ns.RingEditorDrag.StartTabDrag(i) end)
  card:SetScript("OnDragStop", function() ns.RingEditorDrag.EndTabDrag(i) end)
  return card
end

---------------------------------------------------------------------------
-- New Ring
---------------------------------------------------------------------------
local function NewRingState(button)
  if not button:IsEnabled() then return "disabled" end
  if button.pressed and button.hovered then return "pressed" end
  if button.hovered or button.focusLook then return "hover" end
  return "normal"
end

--- New Ring's background for its state: the tertiary art, or a flat cell.
local function DrawNewRing(button)
  local name = NewRingState(button)
  WindowParts.SetArt(button.stateArt, NEW_RING.atlas[name], NEW_RING.flat[name])
end

local function SetPressed(button, pressed)
  button.pressed = pressed or nil
  DrawNewRing(button)
end

local function NewAddIcon(button)
  local add = button:CreateTexture(nil, "ARTWORK")
  add:SetPoint("LEFT", button, "LEFT", NEW_RING.addX, 0)
  if ns.ControllerUI.HasAtlas(NEW_RING.addAtlas) then
    add:SetAtlas(NEW_RING.addAtlas, true)
  else
    add:Hide() -- text only
  end
  button.add = add
end

local function NewNewRing()
  local frame = Internal.Frame()
  local button = CreateFrame("Button", nil, frame)
  button:SetSize(NEW_RING.w, NEW_RING.h)
  button:SetPoint("BOTTOM", frame.tabInset, "BOTTOM", 0, NEW_RING.bottom)
  button.stateArt = button:CreateTexture(nil, "BACKGROUND")
  button.stateArt:SetAllPoints()
  NewAddIcon(button)
  button.label = button:CreateFontString(nil, "ARTWORK", NEW_RING.font)
  button.label:SetPoint("LEFT", button, "LEFT", NEW_RING.textX, 0)
  button.label:SetSize(NEW_RING.textW, NEW_RING.h)
  button.label:SetJustifyH("LEFT")
  button.label:SetMaxLines(1)
  button.label:SetText(RingEditorList.NEW_RING_TEXT)
  WindowParts.AddHover(button, DrawNewRing)
  button:SetScript("OnMouseDown", function() SetPressed(button, true) end)
  button:SetScript("OnMouseUp", function() SetPressed(button, false) end)
  -- Not a drop target (the drag code leaves the cursor alone) and never dragged.
  button:SetScript("OnClick", function() Internal.OnMouseClick("tabs", #Internal.LiveRings() + 1) end)
  button:SetScript("OnReceiveDrag", function() ns.RingEditorDrag.Drop("tabs", #Internal.LiveRings() + 1) end)
  DrawNewRing(button)
  return button
end

---------------------------------------------------------------------------
-- The list
---------------------------------------------------------------------------
--- Makes the cards and New Ring on the editor window (once; CreateWindow calls it, after the list inset).
function RingEditorList.Create()
  for i = 1, ns.RingData.MAX_RINGS do cards[i] = NewCard(i) end
  newRing = NewNewRing()
end

function RingEditorList.Cards() return cards end
function RingEditorList.NewRing() return newRing end

--- Fills and shows the cards for `rings`, selecting card `selected`, and shows New Ring below the ring limit.
function RingEditorList.Draw(rings, selected, ctx)
  local count = #rings
  local wanted = Internal.Rings().WantedIcon
  for i, card in ipairs(cards) do
    if i <= count then
      card.label:SetText(rings[i].names.display)
      card.icon:SetTexture(wanted(rings[i].record))
      card:Show()
    else
      card:Hide()
      WindowParts.ClearHover(card, WindowParts.DrawBand) -- whether or not the client runs its OnHide
    end
    card.selected:SetShown(i <= count and i == selected)
  end
  local showNew = RingEditorState.TabCount(ctx) > count
  newRing:SetShown(showNew)
  if not showNew then
    newRing.pressed = nil
    WindowParts.ClearHover(newRing, DrawNewRing)
  end
end

--- The control for focus index `index` (a card, or New Ring one past the last), the arrow's x from its
-- left edge. The caller checks visibility.
function RingEditorList.Control(index, count)
  if index == count + 1 then return newRing, NEW_RING.arrowX end
  return cards[index], Internal.ROW_ARROW_X
end

--- Sets each control's focus look: only `target` has it.
function RingEditorList.SetFocus(target)
  for _, card in ipairs(cards) do
    card.focusLook = card == target or nil
    WindowParts.DrawBand(card)
  end
  newRing.focusLook = newRing == target or nil
  DrawNewRing(newRing)
end

--- Forgets every focus look, hover and press. For the window's OnHide.
function RingEditorList.ClearLooks()
  for _, card in ipairs(cards) do WindowParts.ClearLook(card, WindowParts.DrawBand) end
  newRing.pressed = nil
  WindowParts.ClearLook(newRing, DrawNewRing)
end
