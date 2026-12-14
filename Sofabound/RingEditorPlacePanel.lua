-- The Place panel (spec 033, Design "Place panel"): the look of Blizzard's spellbook bind dialog, made
-- from plain Sofabound frames. Only drawing: it sets no keys, calls no action API, inherits no Blizzard
-- dialog template and draws nothing on Blizzard's bar. RingEditorPlace.lua decides what it shows.
local _, ns = ...

local type = type
local CreateFrame, InCombatLockdown = CreateFrame, InCombatLockdown

local ControllerUI, RingBarLayout = ns.ControllerUI, ns.RingBarLayout
local Art, Tooltip = ns.RingEditorArt, ns.RingEditorTooltip

local RingEditorPlacePanel = {}
ns.RingEditorPlacePanel = RingEditorPlacePanel

local PANEL_NAME, FOOTER_NAME = "SofaboundRing_PlacePanel", "SofaboundRing_PlaceFooter"
local WIDTH, HEIGHT, HOLDING_HEIGHT = 485, 180, 205
-- Its centre is 75 above the screen's. Anchored by the top, so it grows downwards.
local TOP_Y = 75 + HEIGHT / 2
local TEXT_W = 440
local TITLE_Y, TITLE_PAD_W, TITLE_PAD_H = -7, 60, 34
local INSTRUCTION_Y, NAME_Y, GAP, ICON_SIZE = -50, -95, 10, 40
local BACKGROUND_INSET, BACKGROUND_SUBLEVEL = 7, -5
-- The title box is two levels above the panel, so its glow, one below it, is over the panel's border.
local TITLE_LEVEL_OFFSET = 2

local TITLE_FONT, INSTRUCTION_FONT = "GameFontNormalLarge2", "GameFontNormalLarge"
local NAME_FONT, STATUS_FONT = "GameFontNormalLarge2", "GameFontHighlightSmall"
local WHITE = { 1, 1, 1 } -- WHITE_FONT_COLOR

-- Blizzard's "Dialog" border (Blizzard_SharedXML/Mainline/NineSliceLayouts.lua:157-167).
local BORDER = {
  topLeft = "UI-Frame-DiamondMetal-CornerTopLeft", topRight = "UI-Frame-DiamondMetal-CornerTopRight",
  bottomLeft = "UI-Frame-DiamondMetal-CornerBottomLeft", bottomRight = "UI-Frame-DiamondMetal-CornerBottomRight",
  top = "_UI-Frame-DiamondMetal-EdgeTop", bottom = "_UI-Frame-DiamondMetal-EdgeBottom",
  left = "!UI-Frame-DiamondMetal-EdgeLeft", right = "!UI-Frame-DiamondMetal-EdgeRight",
}
local BACKGROUND = "Interface\\DialogFrame\\UI-DialogBox-Background"
local TITLE_BACKGROUND = "Interface\\DialogFrame\\UI-DialogBox-Background-Dark"
local GLOW = { atlas = "gamepad-uiframediamondmetal-focus-small", scale = 1, left = -6, top = 6, right = 6,
  bottom = -6 }

local FOOTER_KEYS = { { bindingKey = "PAD3", fallbackText = "X" }, { bindingKey = "PAD2", fallbackText = "B" } }

-- Blizzard's text: the global's name, then the fallback.
local TITLE = { "GAMEPAD_EDIT_FRAME_BIND_INFO_FRAME_TITLE", "Place on Action Bar" }
local INSTRUCTION = { "GAMEPAD_EDIT_FRAME_BIND_INFO_FRAME_BIND_INSTRUCTION",
  "Hold LT, RT or both, then press a button." }
local BACK, CANCEL = { "FRAME_ACTION_BACK", "Back" }, { "FRAME_ACTION_CANCEL", "Cancel" }
local UNBIND = { "FRAME_ACTION_UNBIND", "Unbind" }
local RING_NAME = "Ring %s"
local RING_PLACED = "Ring %s is placed. Place this action somewhere else or unbind it."
local RING_HELD = "Place Ring %s somewhere else or unbind it."

local panel, onHide, view

local function Text(entry) return RingBarLayout.Text(_G, entry[1], entry[2]) end

---------------------------------------------------------------------------
-- Making it
---------------------------------------------------------------------------
--- Tiled, inset from the border. Black if the client says the file isn't there.
local function NewBackground(box, file)
  local background = box:CreateTexture(nil, "BACKGROUND", nil, BACKGROUND_SUBLEVEL)
  background:SetPoint("TOPLEFT", box, "TOPLEFT", BACKGROUND_INSET, -BACKGROUND_INSET)
  background:SetPoint("BOTTOMRIGHT", box, "BOTTOMRIGHT", -BACKGROUND_INSET, BACKGROUND_INSET)
  background:SetHorizTile(true)
  background:SetVertTile(true)
  if background:SetTexture(file, "REPEAT", "REPEAT") == false then
    local color = Art.FALLBACK.color
    background:SetColorTexture(color[1], color[2], color[3], color[4])
  end
  return background
end

--- The border, background and glow of the panel or the title box.
local function Decorate(box, file)
  box.border = Art.NewBorder(box, BORDER)
  if box.border then
    box.background = NewBackground(box, file)
  else
    box.fallback = Art.NewFallback(box)
  end
  box.glow = Art.NewFocusGlow(box, box, GLOW)
end

local function NewText(parent, font)
  local text = parent:CreateFontString(nil, "ARTWORK", font)
  text:SetJustifyH("CENTER")
  return text
end

local function NewTitleBox()
  local box = CreateFrame("Frame", nil, panel)
  box:SetFrameLevel(panel:GetFrameLevel() + TITLE_LEVEL_OFFSET)
  box:SetPoint("CENTER", panel, "TOP", 0, TITLE_Y)
  Decorate(box, TITLE_BACKGROUND)
  box.text = NewText(box, TITLE_FONT)
  box.text:SetPoint("CENTER", box, "CENTER", 0, 0)
  panel.titleBox = box
end

local function NewContents()
  panel.instruction = NewText(panel, INSTRUCTION_FONT)
  panel.instruction:SetPoint("TOP", panel, "TOP", 0, INSTRUCTION_Y)
  panel.instruction:SetWidth(TEXT_W)
  panel.instruction:SetTextColor(WHITE[1], WHITE[2], WHITE[3])
  panel.actionName = NewText(panel, NAME_FONT)
  panel.actionName:SetPoint("CENTER", panel, "TOP", 0, NAME_Y)
  panel.actionName:SetWidth(TEXT_W)
  panel.actionName:SetWordWrap(false) -- one line, cut with an ellipsis
  panel.icon = panel:CreateTexture(nil, "ARTWORK")
  panel.icon:SetSize(ICON_SIZE, ICON_SIZE)
  panel.icon:SetPoint("TOP", panel.actionName, "BOTTOM", 0, -GAP)
  panel.status = NewText(panel, STATUS_FONT)
  panel.status:SetPoint("TOP", panel.icon, "BOTTOM", 0, -GAP)
  panel.status:SetWidth(TEXT_W)
end

--- Also runs when only a parent hides (Alt-Z). Hiding the panel itself too means it can't come back
--  after placing has ended.
local function OnHide()
  panel:Hide()
  Tooltip.Hide(panel)
  ControllerUI.HideFooter(panel.footer)
  Art.ShowGlow(panel.glow, false)
  Art.ShowGlow(panel.titleBox.glow, false)
  if onHide then onHide() end
end

local function Create()
  panel = CreateFrame("Frame", PANEL_NAME, UIParent)
  panel:Hide()
  panel:SetFrameStrata("DIALOG")
  panel:SetSize(WIDTH, HEIGHT)
  panel:SetPoint("TOP", UIParent, "CENTER", 0, TOP_Y)
  Decorate(panel, BACKGROUND)
  NewTitleBox()
  NewContents()
  panel.footer = ControllerUI.NewFooter(FOOTER_NAME, panel, FOOTER_KEYS)
  panel.footer:SetPoint("TOPLEFT", panel, "BOTTOMLEFT", 0, -2)
  panel:SetScript("OnHide", OnHide)
end

---------------------------------------------------------------------------
-- Drawing it
---------------------------------------------------------------------------
local function DrawTitle()
  local box = panel.titleBox
  box.text:SetText(Text(TITLE))
  box:SetSize(box.text:GetStringWidth() + TITLE_PAD_W, box.text:GetStringHeight() + TITLE_PAD_H)
end

local function DrawAction()
  local ringID = RingBarLayout.EscapeName(view.ringID)
  local name = type(view.name) == "string" and RingBarLayout.EscapeName(view.name) or ""
  if not view.holding or view.heldRing then name = RING_NAME:format(ringID) end
  panel.actionName:SetText(name)
  panel.icon:SetTexture(view.icon)
  panel.status:SetText(view.holding and (view.heldRing and RING_HELD or RING_PLACED):format(ringID) or "")
  panel.status:SetShown(view.holding and true or false)
end

local function DrawFooter(gamepad)
  if not gamepad then
    ControllerUI.HideFooter(panel.footer)
    return
  end
  local back = { label = Text(view.holding and CANCEL or BACK), enabled = true }
  local unbind = view.holding and { label = Text(UNBIND), enabled = true } or nil
  ControllerUI.SetFooterPrompts(panel.footer, { unbind, back }, true)
end

local function DrawTooltip()
  local tooltip = view.holding and not view.heldRing and view.tooltip
  if tooltip then
    Tooltip.ShowAction(panel, tooltip.kind, tooltip.id)
  else
    Tooltip.Hide(panel)
  end
end

local function DrawPanel()
  panel:SetHeight(view.holding and HOLDING_HEIGHT or HEIGHT)
  DrawTitle()
  panel.instruction:SetText(Text(INSTRUCTION))
  DrawAction()
  local gamepad = ControllerUI.IsGamepadStyle()
  DrawFooter(gamepad)
  Art.ShowGlow(panel.glow, gamepad)
  Art.ShowGlow(panel.titleBox.glow, gamepad)
  DrawTooltip() -- last: other addons' tooltip hooks can run code, even hide the panel
end

--- Sets what the panel shows, and redraws it if it's shown. The first call makes the frames, so it
--  returns false in combat if there are none yet. `newView`:
--    ringID    the ring being placed
--    icon      the ring's icon, or the held action's
--    holding   something came off the bar and is held
--    heldRing  what's held is that same ring
--    name      the held action's raw name (escaped here)
--    tooltip   { kind = "spell" or "item", id = number } for a held spell or item, else nil
function RingEditorPlacePanel.Draw(newView)
  if not panel then
    if InCombatLockdown() then return false end
    Create()
  end
  view = newView
  if panel:IsShown() then DrawPanel() end
  return true
end

--- Shows what the last Draw set. Returns false if there's nothing to show.
function RingEditorPlacePanel.Show()
  if not panel then return false end
  panel:Show()
  DrawPanel() -- after Show, when the title's size is known
  return true
end

function RingEditorPlacePanel.Hide()
  if panel then panel:Hide() end
end

--- The panel, or nil before the first Draw.
function RingEditorPlacePanel.Frame() return panel end

--- `fn` runs each time the panel stops being visible, whatever hid it (Hide, Escape, Alt-Z).
function RingEditorPlacePanel.SetOnHide(fn) onHide = fn end
