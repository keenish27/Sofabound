-- Frames and art Sofabound's windows share: the window, insets, checkboxes, red buttons and their hover, focus and
-- key-icon looks. Only our own unprotected frames, and no state: anything a window owns is passed in.
-- Needs ControllerUI.lua, ChoiceBox.lua and RingEditorArt.lua.
local _, ns = ...

local type, ipairs, pcall, min = type, ipairs, pcall, math.min
local CreateFrame = CreateFrame
-- UIParent, UISpecialFrames and the font colors are read at call time.

local ControllerUI, Art = ns.ControllerUI, ns.RingEditorArt

local WindowParts = {}
ns.WindowParts = WindowParts

-- Blizzard_SharedXML/Mainline/SharedUIPanelTemplates.xml, all insecure display templates.
WindowParts.WINDOW_TEMPLATE = "ButtonFrameTemplate"
WindowParts.INSET_TEMPLATE = "InsetFrameTemplate"
WindowParts.BUTTON_TEMPLATE = "UIPanelButtonTemplate"

local CELL_COLOR = { 0, 0, 0, 0.5 } -- the flat background of a cell or panel
WindowParts.CELL_COLOR = CELL_COLOR
-- Above a window's controls (+1) and a cover over one (+2), below an open choice list (+21).
local ARROW_LEVEL_OFFSET = 4
-- The focus glow around a window's border: level 505 against the border's 500.
local WINDOW_GLOW = { atlas = "gamepad-uiframemetal-largeportrait-focus", scale = 0.5,
  left = -20, top = 24, right = 14, bottom = -14, level = 505 }
local HINT_LEVEL = 515 -- the LT/RT hints' level in Blizzard's XML
-- Above a window's border (500), glow (505), arrow (506) and controls. `raised` is for a control that stays bright.
WindowParts.POPUP_LEVELS = { dim = 510, raised = 511, popup = 520 }
-- A window's contents: under the title bar (and its close X), inside the border.
local DIM = { color = { 0, 0, 0, 0.45 }, left = 5, top = -58, right = -5, bottom = 5 }
local BOX_ATLAS, TICK_ATLAS, TICK_DISABLED_ATLAS =
  "checkbox-minimal", "checkmark-minimal", "checkmark-minimal-disabled"
local CHECK_ART_W = 30 -- the checkbox art's own width, which the flat sizes are for
local FLAT_BOX, FLAT_EDGE = 20, 22
local GOLD, GRAY = { 1, 0.82, 0, 1 }, { 0.5, 0.5, 0.5, 1 }
local DARK = { 0.05, 0.05, 0.07, 1 }
local ADDON_ICON = "Interface\\AddOns\\Sofabound\\Media\\Icon"

---------------------------------------------------------------------------
-- Textures
---------------------------------------------------------------------------
function WindowParts.SetColor(texture, color)
  texture:SetColorTexture(color[1], color[2], color[3], color[4])
end
local SetColor = WindowParts.SetColor

--- `atlas` on `texture` when this client knows it, otherwise the flat `color`. Returns true when the atlas
-- was used.
function WindowParts.SetArt(texture, atlas, color)
  if type(atlas) == "string" and ControllerUI.HasAtlas(atlas) then
    texture:SetAtlas(atlas)
    return true
  end
  SetColor(texture, color)
  return false
end

--- A texture on `parent` for `layer` with Blizzard `atlas` (flat `color` when the atlas is
-- missing). `add` draws it additively, like Blizzard's glow and highlight art.
function WindowParts.NewArt(parent, layer, atlas, color, add)
  local texture = parent:CreateTexture(nil, layer)
  WindowParts.SetArt(texture, atlas, color)
  if add and texture.SetBlendMode then texture:SetBlendMode("ADD") end
  return texture
end

---------------------------------------------------------------------------
-- Frames
---------------------------------------------------------------------------
--- CreateFrame with a Blizzard `template`; if that raises (the template is missing on this
-- client), a plain frame of the same type and name instead (ControllerUI.TryCreateFrame).
-- `templated` on the result says which one it is, so drawing code can use the template's art or
-- the flat fallback.
function WindowParts.NewFromTemplate(frameType, name, parent, template)
  local made, templated = ControllerUI.TryCreateFrame(frameType, name, parent, template, nil)
  made.templated = templated == true
  return made
end
local NewFromTemplate = WindowParts.NewFromTemplate

--- A flat dark button with no focus art: the red button's fallback.
function WindowParts.NewCell(parent, width, height)
  local cell = CreateFrame("Button", nil, parent)
  cell:SetSize(width, height)
  cell.bg = cell:CreateTexture(nil, "BACKGROUND")
  cell.bg:SetAllPoints()
  SetColor(cell.bg, CELL_COLOR)
  return cell
end

--- A UIPanelButtonTemplate button (its own fonts, mouse-over and disabled art, and its own scripts, which are
-- never replaced or run from here); `label` is its text. With the template missing it is the flat cell. A nil
-- `width` fits the text (RingEditorArt.ButtonWidth). It has no focus look: see DrawButtonLook.
function WindowParts.NewRedButton(parent, width, height, text)
  local button = NewFromTemplate("Button", nil, parent, WindowParts.BUTTON_TEMPLATE)
  local label = button.templated and type(button.GetFontString) == "function" and button:GetFontString()
  if label then
    button:SetText(text)
    width = width or Art.ButtonWidth(label:GetStringWidth())
    button:SetSize(width, height)
    button.label = label
    -- The template's ButtonText has no width limit: keep long labels inside the button.
    label:SetWidth(width - 8)
    label:SetMaxLines(2)
  else
    -- Not usable: drop it (it may have applied some art) for the flat cell.
    button:Hide()
    button = WindowParts.NewCell(parent, width or 0, height)
    button.label = button:CreateFontString(nil, "ARTWORK", "GameFontNormal")
    button.label:SetPoint("CENTER", button, "CENTER", 0, 0)
    button.label:SetText(text)
    width = width or Art.ButtonWidth(button.label:GetStringWidth())
    button:SetWidth(width)
    button.label:SetWidth(width - 4)
    button.templated = false
  end
  return button
end

--- A panel on `frame`: InsetFrameTemplate, or a plain frame with a flat background. At the window's own frame
-- level, so the controls (children of the window) draw above it.
function WindowParts.NewInset(frame, x, y, width, height)
  local inset = NewFromTemplate("Frame", nil, frame, WindowParts.INSET_TEMPLATE)
  inset:SetPoint("TOPLEFT", frame, "TOPLEFT", x, y)
  inset:SetSize(width, height)
  inset:SetFrameLevel(frame:GetFrameLevel())
  if not inset.templated then
    inset.bg = inset:CreateTexture(nil, "BACKGROUND")
    inset.bg:SetAllPoints()
    SetColor(inset.bg, CELL_COLOR)
  end
  return inset
end

---------------------------------------------------------------------------
-- Checkboxes and their labels
---------------------------------------------------------------------------
--- A flat square in the middle of `check`.
local function NewSquare(check, layer, size, color)
  local square = check:CreateTexture(nil, layer)
  square:SetSize(size, size)
  square:SetPoint("CENTER", check, "CENTER", 0, 0)
  SetColor(square, color)
  return square
end

--- A checkbox's art, a mouse-off frame so that every click goes to `parent`. The caller places it. Flat when an
-- atlas is missing.
function WindowParts.NewCheck(parent, width, height)
  local check = CreateFrame("Frame", nil, parent)
  check:EnableMouse(false)
  check:SetSize(width, height)
  check.flat = not (ControllerUI.HasAtlas(BOX_ATLAS) and ControllerUI.HasAtlas(TICK_ATLAS)
    and ControllerUI.HasAtlas(TICK_DISABLED_ATLAS))
  if check.flat then
    local scale = width / CHECK_ART_W
    check.edge = NewSquare(check, "BACKGROUND", FLAT_EDGE * scale, GOLD)
    check.box = NewSquare(check, "BORDER", FLAT_BOX * scale, DARK)
    check.tick = check:CreateFontString(nil, "ARTWORK", "GameFontNormal")
    check.tick:SetPoint("CENTER", check, "CENTER", 0, 0)
    check.tick:SetText("X")
  else
    check.box = check:CreateTexture(nil, "BORDER")
    check.box:SetAllPoints()
    check.box:SetAtlas(BOX_ATLAS)
    check.tick = check:CreateTexture(nil, "ARTWORK")
    check.tick:SetAllPoints()
  end
  return check
end

--- Draws a NewCheck: ticked or not, and greyed when not `enabled`.
function WindowParts.DrawCheck(check, ticked, enabled)
  if check.flat then
    local color = enabled and GOLD or GRAY
    check.tick:SetTextColor(color[1], color[2], color[3], color[4])
  else
    check.tick:SetAtlas(enabled and TICK_ATLAS or TICK_DISABLED_ATLAS)
  end
  check.tick:SetShown(ticked)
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

--- A control's label in `font`: gold, or grey when not `enabled`.
function WindowParts.DrawLabel(label, font, enabled)
  if enabled then
    label:SetFontObject(font)
    SetLabelColor(label, NORMAL_FONT_COLOR, GOLD)
  else
    label:SetFontObject(GRAY_FONT_COLOR and font or "GameFontDisable")
    SetLabelColor(label, GRAY_FONT_COLOR, GRAY)
  end
end

---------------------------------------------------------------------------
-- The window's art
---------------------------------------------------------------------------
--- The flat window art: dark background, gold top edge, a title font string and a text "X" close button.
local function NewFlatArt(frame, titleText, onClose)
  local bg = frame:CreateTexture(nil, "BACKGROUND")
  bg:SetAllPoints()
  bg:SetColorTexture(0.05, 0.05, 0.07, 0.94)
  local edge = frame:CreateTexture(nil, "BORDER")
  edge:SetPoint("TOPLEFT", frame, "TOPLEFT", 0, 0)
  edge:SetPoint("TOPRIGHT", frame, "TOPRIGHT", 0, 0)
  edge:SetHeight(2)
  edge:SetColorTexture(1, 0.82, 0, 0.6)
  local title = frame:CreateFontString(nil, "ARTWORK", "GameFontNormalLarge")
  title:SetPoint("TOP", frame, "TOP", 0, -14)
  title:SetText(titleText)
  local close = CreateFrame("Button", nil, frame)
  close:SetSize(24, 24)
  close:SetPoint("TOPRIGHT", frame, "TOPRIGHT", -6, -6)
  close.label = close:CreateFontString(nil, "ARTWORK", "GameFontNormal")
  close.label:SetPoint("CENTER", close, "CENTER", 0, 0)
  close.label:SetText("X")
  close:SetScript("OnClick", onClose)
  frame.closeButton = close
end

--- The template's title and close button. The button's own OnClick would hand the window to the UI panel
-- manager, so it is replaced (SetScript, not HookScript). The template's full-size Inset is hidden.
local function UseTemplateArt(frame, titleText, onClose)
  frame:SetTitle(titleText)
  frame.CloseButton:SetScript("OnClick", onClose)
  frame.closeButton = frame.CloseButton
  if frame.Inset then frame.Inset:Hide() end
end

--- Whether the template gave the window everything our windows use. A client whose template lacks
-- one of them gets the flat art instead (the template's own art then stays under it).
local function TemplateArtUsable(frame)
  return frame.templated and type(frame.SetTitle) == "function"
    and type(frame.SetPortraitToAsset) == "function" and type(frame.CloseButton) == "table"
    and type(frame.CloseButton.SetScript) == "function"
end

--- A template that applied but lacks something: its leftover pieces must not act. Its close button (if any)
-- gets our OnClick, so it can never hand the window to the UI panel manager, and is hidden with its Inset.
local function DisarmTemplate(frame, onClose)
  local close, inset = frame.CloseButton, frame.Inset
  if type(close) == "table" then
    if type(close.SetScript) == "function" then close:SetScript("OnClick", onClose) end
    if type(close.Hide) == "function" then close:Hide() end
  end
  if type(inset) == "table" and type(inset.Hide) == "function" then inset:Hide() end
  frame.templated = false
end

--- The title and close button (`frame.closeButton`, which runs `onClose`) of a window made by
-- NewFromTemplate with WINDOW_TEMPLATE: the template's, or the flat art (then `frame.templated` is false).
function WindowParts.DrawWindow(frame, titleText, onClose)
  if TemplateArtUsable(frame) then
    UseTemplateArt(frame, titleText, onClose)
  else
    DisarmTemplate(frame, onClose)
    NewFlatArt(frame, titleText, onClose)
  end
end

--- Puts the window in the DIALOG strata with the template's LT/RT hints, which have their own (HIGH), above its
-- border and glow.
function WindowParts.RaiseWindow(frame)
  frame:SetFrameStrata("DIALOG")
  for _, name in ipairs({ "LeftJumpHint", "RightJumpHint", "FocusJumpHint" }) do
    local hint = frame[name]
    if type(hint) == "table" and type(hint.SetFrameStrata) == "function" then
      hint:SetFrameStrata("DIALOG")
      hint:SetFrameLevel(HINT_LEVEL)
    end
  end
end

--- The window's hidden focus glow (`frame.glow`). Not made when the window has no border (the flat fallback).
function WindowParts.AddFocusGlow(frame)
  local border = frame.NineSlice
  if frame.templated and type(border) == "table" and type(border.GetFrameLevel) == "function" then
    frame.glow = Art.NewFocusGlow(frame, border, WINDOW_GLOW)
    -- Blizzard's window switching runs the template's StartFocus, which would show its own glow over ours.
    frame.StartFocus = function() end
  end
end

--- Escape: Blizzard's CloseSpecialWindows hides every shown frame named in UISpecialFrames. Adds `name`
-- once. Only for unprotected frames.
function WindowParts.AddToSpecialFrames(name)
  local list = UISpecialFrames
  if type(list) ~= "table" then return end
  for _, listed in ipairs(list) do
    if listed == name then return end
  end
  -- The one write into a Blizzard table in the window files (the documented way to get Escape).
  list[#list + 1] = name -- luacheck: ignore 122
end

--- A hidden window in the middle of the screen, with its title, close button (it runs `onClose`), focus glow and
-- Escape. The window adds its contents, keys and OnShow / OnHide.
function WindowParts.NewWindow(name, width, height, titleText, onClose)
  local parent = type(UIParent) == "table" and UIParent or nil
  local frame = WindowParts.NewFromTemplate("Frame", name, parent, WindowParts.WINDOW_TEMPLATE)
  frame:Hide()
  frame:SetSize(width, height)
  frame:SetPoint("CENTER", parent, "CENTER", 0, 0)
  WindowParts.RaiseWindow(frame)
  frame:SetClampedToScreen(true)
  frame:EnableMouse(true)
  WindowParts.DrawWindow(frame, titleText, onClose)
  WindowParts.AddFocusGlow(frame)
  WindowParts.AddToSpecialFrames(name)
  return frame
end

--- Sofabound's icon as the window's portrait.
function WindowParts.DrawAddonPortrait(frame)
  if not frame.templated then return end
  if not pcall(frame.SetPortraitToAsset, frame, ADDON_ICON) then
    frame:SetPortraitToAsset(ns.RingEditor.FALLBACK_PORTRAIT_ICON)
  end
end

--- A hidden shade over the window's contents, for while a popup or dialog is open. It takes the mouse.
function WindowParts.NewDim(frame)
  local dim = CreateFrame("Frame", nil, frame)
  dim:Hide()
  dim:SetFrameLevel(WindowParts.POPUP_LEVELS.dim)
  dim:SetPoint("TOPLEFT", frame, "TOPLEFT", DIM.left, DIM.top)
  dim:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", DIM.right, DIM.bottom)
  dim:EnableMouse(true)
  dim.shade = dim:CreateTexture(nil, "BACKGROUND")
  dim.shade:SetAllPoints()
  SetColor(dim.shade, DIM.color)
  return dim
end

--- The frame level for a focus arrow on `frame`. With `overBorder`: one above the higher of the border's level
-- (500 in Blizzard's XML) and that of `frame.glow` when it has art; else above the controls. The border is
-- read, never changed. A template that wasn't usable can still have left its border, so this checks the
-- border itself, not frame.templated.
function WindowParts.ArrowLevel(frame, overBorder)
  local border = overBorder and frame.NineSlice
  if type(border) == "table" and type(border.GetFrameLevel) == "function" then
    local level = border:GetFrameLevel()
    local glow = frame.glow
    if type(level) == "number" and glow and glow.texture then
      local glowLevel = glow:GetFrameLevel()
      if type(glowLevel) == "number" and glowLevel > level then level = glowLevel end
    end
    if type(level) == "number" then return level + 1 end
  end
  return (frame:GetFrameLevel() or 0) + ARROW_LEVEL_OFFSET
end

---------------------------------------------------------------------------
-- Focus and mouse-over looks: one look for `control.focusLook` (set by the window's draw) or
-- `control.hovered`, so the two never stack
---------------------------------------------------------------------------
--- Shows a row's band for its focus look or its hover.
function WindowParts.DrawBand(row)
  row.band:SetShown((row.focusLook or row.hovered) and true or false)
end

--- A red button's focus look: locked on while it has the focus look and is enabled. The template's button locks
-- its own mouse-over art; LockHighlight and UnlockHighlight are called only when the lock changes
-- (`lockedLook` holds it), so a redraw never unlocks a button the mouse is over. The flat button shows its
-- `band` instead, which the window makes. Call after SetEnabled.
function WindowParts.DrawButtonLook(button)
  local locked = (button.focusLook and button:IsEnabled()) and true or false
  if not button.templated then
    button.band:SetShown(locked)
    return
  end
  if (button.lockedLook or false) == locked then return end
  button.lockedLook = locked
  if locked then button:LockHighlight() else button:UnlockHighlight() end
end

--- Sets or clears a control's hover flag and redraws its look with `drawLook`.
local function SetHovered(control, hovered, drawLook)
  control.hovered = hovered and true or nil
  drawLook(control)
end

--- Gives `control` its mouse-over: OnEnter, OnLeave and OnHide only set or clear its hover flag and
-- redraw its look with `drawLook`. Call once, when the control is made (it has none of these scripts).
function WindowParts.AddHover(control, drawLook)
  control:SetScript("OnEnter", function() SetHovered(control, true, drawLook) end)
  control:SetScript("OnLeave", function() SetHovered(control, false, drawLook) end)
  control:SetScript("OnHide", function() SetHovered(control, false, drawLook) end)
end

--- Forgets a control's hover and redraws its look. For code that hides it.
function WindowParts.ClearHover(control, drawLook)
  SetHovered(control, false, drawLook)
end

--- Forgets a control's focus look and hover, and redraws it. For when the window or a panel hides.
function WindowParts.ClearLook(control, drawLook)
  control.focusLook = nil
  SetHovered(control, false, drawLook)
end

---------------------------------------------------------------------------
-- The key icon on a dialog button (spec 036)
---------------------------------------------------------------------------
--- Adds `key`'s icon (`fallback` is its letter) to a red button, hidden until DrawButtonIcon.
function WindowParts.AddKeyIcon(button, key, fallback)
  button.keyIcon = ControllerUI.NewKeyIcon(nil, button, key, fallback, ControllerUI.BUTTON_ICON_SIZE, true)
  button.keyIcon:Hide()
  button.labelWidth = button.label:GetWidth()
end

--- Shows or hides the button's key icon and moves its text to match. The labels are wider than their text, so
-- the icon goes by the drawn width from the label's centre.
function WindowParts.DrawButtonIcon(button, shown)
  local icon, label = button.keyIcon, button.label
  local space = shown and ControllerUI.BUTTON_ICON_SIZE + ControllerUI.BUTTON_ICON_GAP or 0
  local width = button.labelWidth - space
  label:SetWidth(width)
  label:ClearAllPoints()
  label:SetPoint("CENTER", button, "CENTER", space / 2, 0)
  icon:SetShown(shown)
  if not shown then return end
  ControllerUI.SetIconLook(icon, true) -- re-read each time: the controller may have changed
  local half = min(label:GetStringWidth(), width) / 2
  icon:ClearAllPoints()
  icon:SetPoint("RIGHT", label, "CENTER", -(half + ControllerUI.BUTTON_ICON_GAP), 0)
end
