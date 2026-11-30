-- The ring editor's Style row (spec 023): a per-ring choice of Default, Ring or Flyout, drawn between
-- the 8-slot grid and the panel buttons while a ring is selected. Left: a "Style" label. Right: a
-- back arrow, the value in a box, and a next arrow, in the look of Blizzard's stepper control. The
-- focus model (area "style", styleColumn) is in RingEditorState.lua; this file draws it, makes the
-- row, and runs the stepStyle action. It shares the editor's internals through ns.RingEditorInternal
-- (made by RingEditor.lua, which loads first) and reads changing values through its accessors at
-- call time.
--
-- Rules:
--  * Plain, unnamed, unprotected Sofabound frames made once, with the window (out of combat). No
--    Blizzard template is inherited, and no smart navigation, binding group or binding is used: the
--    row uses the editor's existing D-pad keys. (Blizzard's stepper template calls smart
--    navigation setters in its OnLoad, which Sofabound's rules don't allow here, so only its look is
--    copied: SharedUIPanelTemplates.xml:1519-1543, the stepper arrows and their atlases.)
--  * The value box never takes mouse clicks and has no pop-up list. Only the two arrows click.
--  * Left and Right (or a click on an arrow) step Default -> Ring -> Flyout with no wrap through
--    RingData.StepStyle and save through Rings.SetStyle for the selected ring. A step that can't
--    move, or a refused one (combat, retired ring), saves nothing and plays no sound. A refusal
--    prints its message. A successful step plays Blizzard's stepper sound if the game has it.
--  * Default shows the style it resolves to, "Default (Ring)" or "Default (Flyout)", read from
--    Rings.MainStyle() at every draw, so it follows the options page while the editor is open.
--  * The row is hidden by HideRightPanel (pickers, confirm panel, rename box) and is never a drop
--    target: it has no drag scripts, and a slice dropped on it changes nothing.
--
-- Art (Blizzard UI export, BlizzardInterfaceCode/Interface/AddOns/):
--  * Arrow atlases "common-dropdown-icon-back" / "-next" and their "-disabled" versions:
--    Blizzard_SharedXML/Mainline/SharedUIPanelTemplates.xml:1519-1531.
--  * Arrow and box backgrounds "common-dropdown-c-button" and "-disabled": Blizzard_Menu/
--    MenuTemplates.lua:1228 and :1232 (the arrow button's states), MenuTemplates.xml:20 (the
--    dropdown's Background, which overhangs the control by 7 pixels on each side). An arrow button is
--    26 x 25 (MenuTemplates.xml:57), the box's text is the normal gold font (MenuTemplates.xml:33).
--  * Arrow states: an enabled arrow's background is "common-dropdown-c-button-hover-2" while the mouse
--    is over it, "-pressed-2" while held, and "-pressedhover-2" for both (MenuTemplates.lua:1222-1232);
--    its icon moves 2 right and 1 down while held (MenuTemplates.lua:1215-1216; the mixin's own
--    ButtonStateBehavior.lua:41-60 only adds offsets, Sofabound sets the position outright). A
--    disabled arrow has neither state (ButtonStateBehavior.lua:30-47 act only when enabled). The
--    value box takes no mouse, so it stays normal. The mouse scripts are Sofabound's own.
--  * Focus: the gold search-result highlight the other row-shaped controls use.
--  * If any one of the nine atlases is missing on this client, the whole row is the flat version: a
--    dark box, "<" and ">" text arrows, the arrow that can't step dimmed. Never an error.
--  * The sound is SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON, the one the stepper plays on a click
--    (SharedUIPanelTemplates.lua:1395-1404; value in Blizzard_SharedXML/Mainline/SoundKitConstants.lua).
--    "Default" is Blizzard's DEFAULT string (used as an option label in Blizzard_SettingsDefinitions_
--    Frame/Mounts.lua:41), with "Default" as the fallback.
local _, ns = ...

local type, pcall, ipairs = type, pcall, ipairs
local CreateFrame = CreateFrame
-- PlaySound and SOUNDKIT are read at call time.

local Internal = ns.RingEditorInternal
local RingData = ns.RingData
local ControllerUI = ns.ControllerUI

local RingEditorStyle = {}
ns.RingEditorStyle = RingEditorStyle

RingEditorStyle.LABEL = "Style"
RingEditorStyle.SOUND_NAME = "IG_MAINMENU_OPTION_CHECKBOX_ON"

local ARROW_BACK, ARROW_BACK_DISABLED = "common-dropdown-icon-back", "common-dropdown-icon-back-disabled"
local ARROW_NEXT, ARROW_NEXT_DISABLED = "common-dropdown-icon-next", "common-dropdown-icon-next-disabled"
local BOX_ATLAS, BOX_DISABLED_ATLAS = "common-dropdown-c-button", "common-dropdown-c-button-disabled"
-- An enabled arrow's background while the mouse is over it, held down on it, or both.
local HOVER_ATLAS = "common-dropdown-c-button-hover-2"
local PRESSED_ATLAS = "common-dropdown-c-button-pressed-2"
local PRESSED_HOVER_ATLAS = "common-dropdown-c-button-pressedhover-2"
RingEditorStyle.ATLASES = {
  ARROW_BACK, ARROW_BACK_DISABLED, ARROW_NEXT, ARROW_NEXT_DISABLED, BOX_ATLAS, BOX_DISABLED_ATLAS,
  HOVER_ATLAS, PRESSED_ATLAS, PRESSED_HOVER_ATLAS,
}
-- While held down, the arrow's icon sits this far right and down from the center.
local PRESS_X, PRESS_Y = 2, -1

-- Layout (pixels). The row sits where the panel buttons were (RingEditor.lua moves them down by the
-- row's height plus 10). It is as wide as the slot grid. The box is as wide as Blizzard's settings
-- dropdown (220, Blizzard_Settings_Shared/Blizzard_SettingControls.lua:839), with its stepper gaps: 4 to
-- the next arrow and 5 to the back arrow (SharedUIPanelTemplates.lua:1367, :1371). That leaves 194 pixels
-- for the text, so a translated "Default" doesn't get cut off.
local ROW_H = 26
local ARROW_W, ARROW_H = 26, 25
local NEXT_GAP, BACK_GAP = 4, 5
local BOX_W = 220
local TEXT_PAD = 13
local ROW_PAD = 8
RingEditorStyle.ROW_H, RingEditorStyle.BOX_W, RingEditorStyle.ARROW_W = ROW_H, BOX_W, ARROW_W
RingEditorStyle.TEXT_WIDTH = BOX_W - 2 * TEXT_PAD

local FLAT_BOX_COLOR = { 0, 0, 0, 0.5 }
local DISABLED_ALPHA = 0.4

local row = nil -- the row frame (made with the window)

---------------------------------------------------------------------------------------------------
-- Pure text
---------------------------------------------------------------------------------------------------
--- The value shown for a ring's own style `own` (nil: Default) when the main style is `main`.
-- "Ring", "Flyout", or "Default (Ring)" / "Default (Flyout)". `default` is the word for Default.
function RingEditorStyle.ValueText(own, main, default)
  local names = RingData.STYLE_NAMES
  if RingData.IsValidStyle(own) then return names[own] end
  return (default or "Default") .. " (" .. names[RingData.EffectiveStyle(nil, main)] .. ")"
end

--- The word for Default: Blizzard's DEFAULT string, else "Default". Read at call time.
local function DefaultWord()
  return ns.RingBarLayout.Text(_G, "DEFAULT", "Default")
end

---------------------------------------------------------------------------------------------------
-- Sound
---------------------------------------------------------------------------------------------------
local function PlayStepSound()
  local play, kit = PlaySound, SOUNDKIT
  local id = type(kit) == "table" and kit[RingEditorStyle.SOUND_NAME] or nil
  if type(play) == "function" and id ~= nil then pcall(play, id) end
end

---------------------------------------------------------------------------------------------------
-- Drawing
---------------------------------------------------------------------------------------------------
local function AllAtlases()
  for _, atlas in ipairs(RingEditorStyle.ATLASES) do
    if not ControllerUI.HasAtlas(atlas) then return false end
  end
  return true
end

--- The background atlas of an arrow: disabled, else pressed and hovered, hovered, pressed, or normal.
-- The one place that chooses it (the mouse scripts and Draw both go through ApplyArrow).
function RingEditorStyle.ArrowBackground(enabled, over, down)
  if not enabled then return BOX_DISABLED_ATLAS end
  if down and over then return PRESSED_HOVER_ATLAS end
  if over then return HOVER_ATLAS end
  if down then return PRESSED_ATLAS end
  return BOX_ATLAS
end

--- Draws an arrow from its enabled, hovered and held state. A disabled arrow has neither: both are
-- cleared first, so a step that ends mid-press leaves nothing behind. The icon's position is set
-- outright (never moved by an offset), so it can't drift.
local function ApplyArrow(button)
  local enabled = button:IsEnabled() and true or false
  if not enabled then button.over, button.down = nil, nil end
  if row.flat then
    button.label:SetAlpha(enabled and 1 or DISABLED_ALPHA)
    return
  end
  button.bg:SetAtlas(RingEditorStyle.ArrowBackground(enabled, button.over, button.down), true)
  button.icon:SetAtlas(enabled and button.normalAtlas or button.disabledAtlas, true)
  button.icon:ClearAllPoints()
  if button.down then
    button.icon:SetPoint("CENTER", button, "CENTER", PRESS_X, PRESS_Y)
  else
    button.icon:SetPoint("CENTER", button, "CENTER", 0, 0)
  end
end

--- Forgets hover and press and redraws (the arrow is hidden, or the mouse left in a way we can't see).
local function ClearArrow(button)
  button.over, button.down = nil, nil
  ApplyArrow(button)
end

--- Shows an arrow as enabled or disabled: Blizzard's looks, or the flat dimmed text. A disabled
-- button gets no click. A hovered or held arrow keeps that look through a redraw.
local function SetArrow(button, enabled)
  button:SetEnabled(enabled)
  ApplyArrow(button)
end

local function ArrowEvent(field, value)
  return function(button)
    if not button:IsEnabled() then return end
    button[field] = value
    ApplyArrow(button)
  end
end

local function NewBox()
  local box = CreateFrame("Frame", nil, row)
  box:SetSize(BOX_W, ROW_H)
  box:EnableMouse(false)
  box.bg = box:CreateTexture(nil, "BACKGROUND")
  if row.flat then
    box.bg:SetAllPoints()
    Internal.SetColor(box.bg, FLAT_BOX_COLOR)
  else
    box.bg:SetAtlas(BOX_ATLAS)
    box.bg:SetPoint("TOPLEFT", box, "TOPLEFT", -7, 7)
    box.bg:SetPoint("BOTTOMRIGHT", box, "BOTTOMRIGHT", 7, -7)
  end
  box.text = box:CreateFontString(nil, "OVERLAY", "GameFontNormal")
  box.text:SetPoint("CENTER", box, "CENTER", 0, 0)
  box.text:SetWidth(RingEditorStyle.TEXT_WIDTH)
  box.text:SetMaxLines(1)
  box.text:SetJustifyH("CENTER")
  return box
end

local function NewArrow(step)
  local button = CreateFrame("Button", nil, row)
  button:SetSize(ARROW_W, ARROW_H)
  button.step = step
  if row.flat then
    button.label = button:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    button.label:SetPoint("CENTER", button, "CENTER", 0, 0)
    button.label:SetText(step < 0 and "<" or ">")
    button.bg = button:CreateTexture(nil, "BACKGROUND")
    button.bg:SetAllPoints()
    Internal.SetColor(button.bg, FLAT_BOX_COLOR)
  else
    button.normalAtlas = step < 0 and ARROW_BACK or ARROW_NEXT
    button.disabledAtlas = step < 0 and ARROW_BACK_DISABLED or ARROW_NEXT_DISABLED
    button.bg = button:CreateTexture(nil, "BACKGROUND")
    button.bg:SetPoint("CENTER", button, "CENTER", 0, 0)
    button.icon = button:CreateTexture(nil, "OVERLAY")
    button.icon:SetPoint("CENTER", button, "CENTER", 0, 0)
  end
  button:SetScript("OnClick", function() Internal.OnMouseClick("style", step) end)
  -- Our own hover and press looks (Blizzard's mixin isn't used), as its stepper arrows have.
  button:SetScript("OnEnter", ArrowEvent("over", true))
  button:SetScript("OnLeave", ArrowEvent("over", nil))
  button:SetScript("OnMouseDown", ArrowEvent("down", true))
  button:SetScript("OnMouseUp", ArrowEvent("down", nil))
  button:SetScript("OnHide", ClearArrow)
  return button
end

--- Makes the row (once, with the window; the window is made out of combat). Unnamed frames only.
function RingEditorStyle.Create()
  local frame = Internal.Frame()
  if row or not frame then return row end
  row = CreateFrame("Frame", nil, frame)
  row.flat = not AllAtlases()
  row:SetSize(Internal.GRID_WIDTH, ROW_H)
  row:SetPoint("TOPLEFT", frame, "TOPLEFT", Internal.GRID_X, Internal.STYLE_ROW_Y)
  row.label = row:CreateFontString(nil, "ARTWORK", "GameFontNormal")
  row.label:SetPoint("LEFT", row, "LEFT", ROW_PAD, 0)
  row.label:SetText(RingEditorStyle.LABEL)
  row.next = NewArrow(1)
  row.next:SetPoint("RIGHT", row, "RIGHT", 0, 0)
  row.box = NewBox()
  row.box:SetPoint("RIGHT", row.next, "LEFT", -NEXT_GAP, 0)
  row.back = NewArrow(-1)
  row.back:SetPoint("RIGHT", row.box, "LEFT", -BACK_GAP, 0)
  -- The focus glow is on its own frame above the arrows and the box (a parent's own textures draw
  -- below its child frames). It takes no mouse.
  row.glow = CreateFrame("Frame", nil, row)
  row.glow:SetAllPoints()
  row.glow:SetFrameLevel(row:GetFrameLevel() + 3)
  row.glow:EnableMouse(false)
  Internal.NewFocus(row.glow, ns.RingEditor.FOCUS_ROW_ATLAS)
  row:Hide()
  return row
end

--- Draws the row for `ring` (the selected ring): value text, the two arrows' states and the focus.
function RingEditorStyle.Draw(ring)
  if not row then return end
  local own = ring.record.style
  local rings = Internal.Rings()
  local main = rings and rings.MainStyle() or nil
  row.box.text:SetText(RingEditorStyle.ValueText(own, main, DefaultWord()))
  SetArrow(row.back, RingData.CanStepStyle(own, -1))
  SetArrow(row.next, RingData.CanStepStyle(own, 1))
  local state = Internal.State()
  row.glow.focus:SetShown(state.mode == "browse" and state.area == "style")
  row:Show()
end

function RingEditorStyle.Hide()
  if not row then return end
  row:Hide()
  -- Whether or not the client runs the arrows' OnHide, nothing stays hovered or held.
  ClearArrow(row.back)
  ClearArrow(row.next)
end

--- The row frame (tests), or nil before the editor's first open.
function RingEditorStyle.Row() return row end

---------------------------------------------------------------------------------------------------
-- Actions and mouse
---------------------------------------------------------------------------------------------------
--- stepStyle (Left/Right on the row, or an arrow click): one step for the selected ring.
function Internal.ACTIONS.stepStyle(action, rings)
  local ring = Internal.SelectedRing(rings)
  if not ring or type(action) ~= "table" then return end
  local moved, style = RingData.StepStyle(ring.record.style, action.step)
  if not moved then return end
  local ok, message = Internal.Rings().SetStyle(ring, style)
  if not ok then
    Internal.Print(message)
    return
  end
  PlayStepSound()
end

--- A click on an arrow (RingEditor.lua's OnMouseClick has already checked the window, combat, the
-- rename box and the mode). An arrow that can't step does nothing at all, focus included. Otherwise
-- the row takes the focus and steps, as Left or Right would.
function RingEditorStyle.Click(step)
  local state = Internal.State()
  local ring = Internal.SelectedRing(Internal.LiveRings())
  if not ring or not RingData.CanStepStyle(ring.record.style, step) then return end
  ns.RingEditorState.FocusStyle(state)
  ns.RingEditor.Handle(step < 0 and "LEFT" or "RIGHT")
end
