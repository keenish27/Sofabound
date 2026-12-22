-- Stateless helpers for controller prompts and secure click buttons, shared by the modules that
-- bind controller keys to Blizzard buttons (TabSwitch, spec 004; the AH buy confirmation, spec 006).
--
-- Secure click button rules (every caller must follow them):
--  * A secure button is a SecureActionButtonTemplate button with type "click". Its "clickbutton"
--    attribute names the Blizzard button to press. A key bound to it with SetOverrideBindingClick
--    is a hardware event, so Blizzard's secure action code clicks that button and the button's own
--    handler runs untainted. Sofabound code never calls Click on a Blizzard frame itself.
--  * Secure buttons are parented to UIParent and never anchored, so no Blizzard window gets a
--    protected child or anchor. They're 1x1, transparent, mouse-disabled and shown once.
--  * Secure buttons are created and their attributes written only out of combat. These helpers
--    don't check combat: the caller must.
--  * Key icons are plain, unprotected frames with no click handling.
--  * Footers (spec 007) are plain, unprotected, mouse-disabled frames with no click handling. They
--    never use Blizzard's prompt, footer or binding-group code and register on no shared registry.
--    They only copy the look: slot background and border atlases (a plain dark colour when the
--    atlases are missing), 24 px key icons, gold labels, 10 px padding, 15 px between prompts.
--    A prompt may show two key icons with Blizzard's slash divider between them (spec 020, e.g.
--    LB / RB): the divider is the "SLASH" symbol from the same read-only icon lookup, 16 x 24 with
--    2 px on each side, or a "/" text when the lookup has no atlas for it.
--    A `hold = true` prompt gets a ring of plain Sofabound textures (spec 034). Never use Blizzard's
--    hold-icon template or its mixin. The caller drives the progress; there's no OnUpdate here.
--
-- Holds no state. Blizzard-side APIs (CreateFrame, UIParent, the icon lookup, the input style)
-- are read at call time, not cached, so a missing one skips quietly and tests can swap them.
local _, ns = ...

local pcall, type = pcall, type
local math_min, math_max, math_pi = math.min, math.max, math.pi

local ControllerUI = {}
ns.ControllerUI = ControllerUI

local SECURE_TEMPLATE = "SecureActionButtonTemplate"
local NAV_IGNORED_TEMPLATE = "SmartNavigationIgnoredTemplate"
-- InputIconTextureState is file-local in Blizzard's InputIconTexture.lua, so it's usually not a
-- global; these are its Normal/Disabled values, used when the global is missing.
local ICON_STATE_NORMAL, ICON_STATE_DISABLED = 1, 5
local KEY_ICON_SIZE = 26
-- A key icon on a 22 px dialog button, and its gap to the text, as Blizzard's pop-ups (spec 036).
ControllerUI.BUTTON_ICON_SIZE, ControllerUI.BUTTON_ICON_GAP = 17, 3

-- Blizzard's footer order (KEYS_IN_SORT_ORDER), B always last. Every footer's keys table and every row
-- of dialog buttons follows it (tests/footer_order_spec.lua).
ControllerUI.KEY_ORDER = { "PAD1", "PAD3", "PAD4", "PADLSHOULDER", "PADRSHOULDER", "PAD2" }
-- Controller art of this size has wide transparent padding, so Blizzard draws it this far past the icon.
local PADDED_ART_W, PADDED_ART_H, PADDED_ART_OVERHANG = 76, 75, 5
-- Footer look (from Blizzard's footer legend layout: 24 px icons, 10 px padding, 15 px gaps).
local FOOTER_ICON_SIZE, FOOTER_PADDING, FOOTER_GAP, FOOTER_LABEL_GAP = 24, 10, 15, 4
local FOOTER_HEIGHT = FOOTER_PADDING + FOOTER_ICON_SIZE + FOOTER_PADDING
local FOOTER_BG_ATLAS, FOOTER_BORDER_ATLAS = "gamepad-footer-slot-bg", "gamepad-footer-slot-frameneutral"
local DISABLED_TEXT_ALPHA = 0.5
-- The divider between a prompt's two icons: Blizzard's slash symbol key and its spacing (from the
-- prompt layout's divider spacing table for the slash: 2 px front and back, 16 x 24, 2 px lower).
local DIVIDER_KEY, DIVIDER_TEXT = "SLASH", "/"
local DIVIDER_W, DIVIDER_H, DIVIDER_PAD, DIVIDER_Y = 16, 24, 2, -2
-- The hold ring's six pieces, each on the key icon texture's bounds (spec 034 "Hold ring").
local RING_PIECES = {
  { "idleBG", "gamepad-press&hold-indicator-BG", "BACKGROUND", 0 },
  { "idle", "gamepad-press&hold-indicator", "ARTWORK", 2 },
  { "barBG", "gamepad-press&hold-loadBar-BG", "BACKGROUND", 0 },
  { "glow", "gamepad-press&hold-loadBar-glw-BG", "BACKGROUND", 1 },
  { "bar", "gamepad-press&hold-loadBar", "ARTWORK", 1 },
  { "tip", "gamepad-press&hold-spinnerTip", "ARTWORK", 2 },
}

--- CreateFrame with `template`; if that raises (e.g. a template missing on this client), again
--  with `fallback`. The second result is true when `template` was used, false for the fallback.
function ControllerUI.TryCreateFrame(frameType, name, parent, template, fallback)
  local ok, frame = pcall(CreateFrame, frameType, name, parent, template)
  if ok then return frame, true end
  return CreateFrame(frameType, name, parent, fallback), false
end

--- One secure click button (protected). The caller must be out of combat. Set up once; after
--  that only its clickbutton attribute should change. Parented to UIParent and never anchored.
--  Shown (a binding click on a hidden button is unverified), but 1x1, transparent and
--  mouse-disabled, so it's never seen or hit. `postClick`, if a function, runs after the secure
--  click (never as a PreClick).
function ControllerUI.NewSecureClickButton(name, postClick)
  local parent = type(UIParent) == "table" and UIParent or nil
  local button = ControllerUI.TryCreateFrame("Button", name, parent,
    SECURE_TEMPLATE .. ", " .. NAV_IGNORED_TEMPLATE, SECURE_TEMPLATE)
  button:SetSize(1, 1)
  button:SetAlpha(0)
  button:EnableMouse(false)
  button:SetAttribute("type", "click")
  -- Act on the press, once: the down click acts, the up click is ignored by the secure handler.
  button:SetAttribute("useOnKeyDown", true)
  button:RegisterForClicks("AnyDown", "AnyUp")
  if type(postClick) == "function" then button:SetScript("PostClick", postClick) end
  button:Show()
  return button
end

--- Writes `target` (or nil) into a secure button's clickbutton attribute, only if it changed.
--  The caller must be out of combat.
function ControllerUI.SetClickTarget(button, target)
  if button:GetAttribute("clickbutton") ~= target then button:SetAttribute("clickbutton", target) end
end

local function IconState(name, default)
  local states = InputIconTextureState
  if type(states) == "table" and states[name] ~= nil then return states[name] end
  return default
end

--- The active controller's atlas for binding `key` (Blizzard's read-only lookup), or nil.
--  `variant` (optional) is one of Blizzard's icon variants (InputDeviceIconVariant: Standard, or
--  NoShadow for the "-flat-" atlases); nil means Standard, as in Blizzard's lookup.
function ControllerUI.LookupAtlas(key, enabled, variant)
  local util = InputIconTextureSetUtility
  if type(util) ~= "table" or type(util.GetActiveInputIconButtonTextures) ~= "function" then return nil end
  local ok, textures = pcall(util.GetActiveInputIconButtonTextures, key, variant)
  if not ok or type(textures) ~= "table" then return nil end
  local atlas = textures[enabled and IconState("Normal", ICON_STATE_NORMAL)
    or IconState("Disabled", ICON_STATE_DISABLED)]
  if type(atlas) == "string" and atlas ~= "" then return atlas end
  return nil
end

--- `C_Texture.GetAtlasInfo(atlas)`, or nil when the API is missing or raises.
local function AtlasInfo(atlas)
  local api = C_Texture
  if type(api) ~= "table" or type(api.GetAtlasInfo) ~= "function" then return nil end
  local ok, info = pcall(api.GetAtlasInfo, atlas)
  return ok and info or nil
end

--- One key icon: a plain, unprotected square frame (`size`, default 26) with an `.icon` texture,
--  a `.label` text fallback (`labelText`) and `.bindingKey` (the key whose atlas it shows).
--  `overhang` (optional) draws padded art past the frame, as Blizzard's own icons do.
function ControllerUI.NewKeyIcon(name, parent, bindingKey, labelText, size, overhang)
  local icon = ControllerUI.TryCreateFrame("Frame", name, parent, NAV_IGNORED_TEMPLATE, nil)
  size = size or KEY_ICON_SIZE
  icon:SetSize(size, size)
  icon.bindingKey = bindingKey
  icon.overhang = overhang
  icon.icon = icon:CreateTexture(nil, "ARTWORK")
  icon.icon:SetAllPoints()
  icon.label = icon:CreateFontString(nil, "ARTWORK", "GameFontNormal")
  icon.label:SetPoint("CENTER")
  icon.label:SetText(labelText)
  return icon
end

--- Fits the art to the frame, or past it when `atlas` is padded.
local function LayOutArt(icon, atlas)
  local info = AtlasInfo(atlas)
  local padded = type(info) == "table" and info.width == PADDED_ART_W and info.height == PADDED_ART_H
  local over = padded and PADDED_ART_OVERHANG or 0
  icon.icon:ClearAllPoints()
  icon.icon:SetPoint("TOPLEFT", icon, "TOPLEFT", -over, over)
  icon.icon:SetPoint("BOTTOMRIGHT", icon, "BOTTOMRIGHT", over, -over)
end

--- The key's atlas when available (re-read each time, so a controller change is picked up),
--  otherwise the label text, gold when enabled and grey when not. Sets icon.lookEnabled.
function ControllerUI.SetIconLook(icon, enabled)
  icon.lookEnabled = enabled
  local atlas = ControllerUI.LookupAtlas(icon.bindingKey, enabled)
  if atlas then
    icon.icon:SetAtlas(atlas)
    if icon.overhang then LayOutArt(icon, atlas) end
    icon.icon:Show()
    icon.label:Hide()
  else
    icon.icon:Hide()
    icon.label:Show()
    if enabled then
      icon.label:SetTextColor(1, 0.82, 0, 1)
    else
      icon.label:SetTextColor(0.5, 0.5, 0.5, 1)
    end
  end
end

--- True when the client reports the gamepad interface style.
function ControllerUI.IsGamepadStyle()
  local api, enum = C_InputInterfaceStyle, Enum
  if type(api) ~= "table" or type(api.GetCurrentStyle) ~= "function" then return false end
  local types = type(enum) == "table" and enum.InputDeviceInterfaceType
  if type(types) ~= "table" or types.Gamepad == nil then return false end
  return api.GetCurrentStyle() == types.Gamepad
end

--- True when `C_Texture.GetAtlasInfo` exists and knows `atlas`. False when the API is missing
--  or raises.
function ControllerUI.HasAtlas(atlas)
  return AtlasInfo(atlas) ~= nil
end

local function SetFooterBackground(footer)
  footer.bg = footer:CreateTexture(nil, "BACKGROUND")
  footer.bg:SetAllPoints()
  footer.border = footer:CreateTexture(nil, "BORDER")
  footer.border:SetAllPoints()
  footer.usesAtlas = ControllerUI.HasAtlas(FOOTER_BG_ATLAS) and ControllerUI.HasAtlas(FOOTER_BORDER_ATLAS)
  if footer.usesAtlas then
    footer.bg:SetAtlas(FOOTER_BG_ATLAS, true)
    footer.border:SetAtlas(FOOTER_BORDER_ATLAS, true)
  else
    footer.bg:SetColorTexture(0, 0, 0, 0.6)
    footer.border:Hide()
  end
end

--- The divider and second icon of a two-icon prompt (hidden), anchored after `icon`.
local function NewSecondIcon(footer, icon, key)
  local divider = ControllerUI.NewKeyIcon(nil, footer, DIVIDER_KEY, DIVIDER_TEXT, DIVIDER_W)
  divider:SetSize(DIVIDER_W, DIVIDER_H)
  divider:SetPoint("LEFT", icon, "RIGHT", DIVIDER_PAD, DIVIDER_Y)
  local icon2 = ControllerUI.NewKeyIcon(nil, footer, key.bindingKey2, key.fallbackText2, FOOTER_ICON_SIZE)
  icon2:SetPoint("LEFT", divider, "RIGHT", DIVIDER_PAD, -DIVIDER_Y)
  divider:Hide()
  icon2:Hide()
  return divider, icon2
end

--- The six hold-ring textures on `icon` (all hidden), as `{ idleBG, idle, barBG, glow, bar, tip }`, or
--  nil when an atlas is missing or the textures can't draw a radial bar. The bar is turned half a
--  circle so it fills from the top.
local function NewRing(icon)
  for _, piece in ipairs(RING_PIECES) do
    if not ControllerUI.HasAtlas(piece[2]) then return nil end
  end
  if type(icon.icon.SetRadialProgressBarPercent) ~= "function" then return nil end
  local ring = {}
  for _, piece in ipairs(RING_PIECES) do
    local texture = icon:CreateTexture(nil, piece[3], nil, piece[4])
    texture:SetAtlas(piece[2])
    texture:SetPoint("TOPLEFT", icon.icon, "TOPLEFT")
    texture:SetPoint("BOTTOMRIGHT", icon.icon, "BOTTOMRIGHT")
    texture:Hide()
    ring[piece[1]] = texture
  end
  ring.bar:SetRotation(math_pi)
  return ring
end

--- A footer under `parent`: a plain hidden frame, 44 high, clamped to the screen, with one
--  prompt per entry of `keys` (`{ bindingKey = "PAD1", fallbackText = "A" }`) in `footer.prompts`
--  (`.icon` and `.text`, hidden). An entry may add a second icon (`bindingKey2`, `fallbackText2`),
--  drawn after a slash divider (the prompt's `.divider` and `.icon2`). `hold = true` gives that prompt
--  a `.ring`. The caller anchors it. Draw it with SetFooterPrompts.
function ControllerUI.NewFooter(name, parent, keys)
  local footer = ControllerUI.TryCreateFrame("Frame", name, parent, NAV_IGNORED_TEMPLATE, nil)
  footer:EnableMouse(false)
  footer:SetClampedToScreen(true)
  footer:SetHeight(FOOTER_HEIGHT)
  local level = parent and parent.GetFrameLevel and parent:GetFrameLevel()
  if type(level) == "number" then footer:SetFrameLevel(level + 1) end
  footer:Hide()
  SetFooterBackground(footer)
  footer.prompts = {}
  for i, key in ipairs(keys) do
    local icon = ControllerUI.NewKeyIcon(nil, footer, key.bindingKey, key.fallbackText, FOOTER_ICON_SIZE)
    local divider, icon2
    if key.bindingKey2 ~= nil then divider, icon2 = NewSecondIcon(footer, icon, key) end
    local text = footer:CreateFontString(nil, "ARTWORK", "GameFontNormal")
    text:SetPoint("LEFT", icon2 or icon, "RIGHT", FOOTER_LABEL_GAP, 0)
    text:SetJustifyH("LEFT")
    icon:Hide()
    text:Hide()
    footer.prompts[i] = {
      icon = icon, text = text, divider = divider, icon2 = icon2,
      ring = key.hold and NewRing(icon) or nil,
    }
  end
  return footer
end

local function SameItems(footer, items)
  local last = footer.lastItems
  if not last then return false end
  for i = 1, #footer.prompts do
    local a, b = last[i], items[i]
    if (a == nil) ~= (b == nil) then return false end
    if a and (a.label ~= b.label or a.enabled ~= b.enabled or a.armedLabel ~= b.armedLabel
      or a.armed ~= b.armed) then
      return false
    end
  end
  return true
end

local function StoreItems(footer, items)
  local last = {}
  for i = 1, #footer.prompts do
    local item = items[i]
    if item then
      last[i] = { label = item.label, enabled = item.enabled, armedLabel = item.armedLabel, armed = item.armed }
    end
  end
  footer.lastItems = last
end

local function HasLabel(label)
  return type(label) == "string" and label ~= ""
end

--- Draws a prompt's icons (one, or two around the divider) and returns their width.
local function DrawIcons(prompt, enabled)
  ControllerUI.SetIconLook(prompt.icon, enabled)
  prompt.icon:Show()
  if not prompt.icon2 then return FOOTER_ICON_SIZE end
  ControllerUI.SetIconLook(prompt.divider, enabled)
  ControllerUI.SetIconLook(prompt.icon2, enabled)
  prompt.divider:Show()
  prompt.icon2:Show()
  return FOOTER_ICON_SIZE + DIVIDER_PAD + DIVIDER_W + DIVIDER_PAD + FOOTER_ICON_SIZE
end

local RING_NONE = {}
local RING_IDLE = { idleBG = true, idle = true }
local RING_FILLING = { barBG = true, glow = true, bar = true, tip = true }
local RING_ARMED = { barBG = true, glow = true, bar = true }

local function ShowRingPieces(ring, wanted)
  for _, piece in ipairs(RING_PIECES) do ring[piece[1]]:SetShown(wanted[piece[1]] == true) end
end

--- Draws the ring for the prompt's state: nothing when disabled, the full ring when armed (never from
--  a progress of 1), the filling ring for a number, else the idle ring.
local function DrawRing(prompt)
  local ring, progress = prompt.ring, prompt.progress
  if not ring then return end
  if not prompt.ringEnabled then
    prompt.progress = nil
    ShowRingPieces(ring, RING_NONE)
  elseif prompt.ringArmed then
    ShowRingPieces(ring, RING_ARMED)
    ring.glow:SetAlpha(1)
    ring.bar:SetRadialProgressBarPercent(1)
  elseif progress then
    ShowRingPieces(ring, RING_FILLING)
    ring.glow:SetAlpha(progress)
    ring.bar:SetRadialProgressBarPercent(progress)
    ring.tip:SetRotation(-2 * math_pi * progress)
  else
    ShowRingPieces(ring, RING_IDLE)
  end
end

local function HidePrompt(prompt)
  if prompt.ring then
    prompt.progress = nil
    ShowRingPieces(prompt.ring, RING_NONE)
  end
  prompt.icon:Hide()
  prompt.text:Hide()
  if prompt.icon2 then
    prompt.divider:Hide()
    prompt.icon2:Hide()
  end
end

--- The armed label's colour, read at call time: HIGHLIGHT_FONT_COLOR, white when missing or invalid.
local function ArmedColor()
  local color = HIGHLIGHT_FONT_COLOR
  if type(color) == "table" and type(color.GetRGB) == "function" then
    local ok, r, g, b = pcall(color.GetRGB, color)
    if ok and type(r) == "number" and type(g) == "number" and type(b) == "number" then return r, g, b end
  end
  return 1, 1, 1
end

--- The label's width: the wider of the two when there's an armed label, so nothing moves.
local function LabelWidth(text, item)
  text:SetText(item.label)
  local width = text:GetStringWidth()
  if HasLabel(item.armedLabel) then
    text:SetText(item.armedLabel)
    width = math_max(width, text:GetStringWidth())
  end
  return width
end

--- Draws one prompt (its icon look, its label) and returns its width.
local function DrawPrompt(prompt, item)
  local enabled = item.enabled and true or false
  local iconsWidth = DrawIcons(prompt, enabled)
  prompt.ringEnabled, prompt.ringArmed = enabled, enabled and item.armed == true
  DrawRing(prompt)
  if not HasLabel(item.label) then
    prompt.text:Hide()
    return iconsWidth
  end
  local width = LabelWidth(prompt.text, item)
  local armed = prompt.ringArmed and HasLabel(item.armedLabel)
  prompt.text:SetText(armed and item.armedLabel or item.label)
  if armed then
    local r, g, b = ArmedColor()
    prompt.text:SetTextColor(r, g, b, 1)
  else
    prompt.text:SetTextColor(1, 0.82, 0, 1)
  end
  prompt.text:SetAlpha(enabled and 1 or DISABLED_TEXT_ALPHA)
  prompt.text:Show()
  return iconsWidth + FOOTER_LABEL_GAP + width
end

local function LayOut(footer, items)
  local x, shown = FOOTER_PADDING, 0
  for i, prompt in ipairs(footer.prompts) do
    if items[i] then
      local width = DrawPrompt(prompt, items[i])
      prompt.icon:ClearAllPoints()
      prompt.icon:SetPoint("TOPLEFT", footer, "TOPLEFT", x, -FOOTER_PADDING)
      x = x + width + FOOTER_GAP
      shown = shown + 1
    else
      HidePrompt(prompt)
    end
  end
  if shown == 0 then
    footer:Hide()
    return
  end
  footer:SetSize(x - FOOTER_GAP + FOOTER_PADDING, FOOTER_HEIGHT)
  footer:Show()
end

--- Shows `items` (`items[i]` is nil for no prompt, else `{ label = string or nil, enabled = bool }`,
--  one per key given to NewFooter; a prompt may add `armedLabel` and `armed`: when armed it shows
--  `armedLabel` in white and the full ring, and it always takes the wider label's width).
--  Returns true when it changed anything: with the same items as last time and no `refreshLook`, it
--  touches nothing. `refreshLook` redraws anyway (an event-driven update, so a controller change shows).
--  Hides the footer when nothing shows.
function ControllerUI.SetFooterPrompts(footer, items, refreshLook)
  if not refreshLook and SameItems(footer, items) then return false end
  StoreItems(footer, items)
  LayOut(footer, items)
  return true
end

--- Sets a hold prompt's progress: nil for the idle ring, else a number clamped to 0..1 for the
--  filling ring. Does nothing for a prompt with no ring, or one that isn't showing. A disabled
--  prompt draws no ring.
function ControllerUI.SetHoldProgress(footer, index, progress)
  local prompt = footer.prompts[index]
  if not prompt or not prompt.ring or not footer:IsShown() or not prompt.icon:IsShown() then return end
  if type(progress) == "number" then
    prompt.progress = math_min(1, math_max(0, progress))
  else
    prompt.progress = nil
  end
  DrawRing(prompt)
end

--- Hides the footer and forgets what it showed, so the next SetFooterPrompts redraws. Hold rings
--  start again from idle.
function ControllerUI.HideFooter(footer)
  footer.lastItems = nil
  for _, prompt in ipairs(footer.prompts) do
    if prompt.ring then
      prompt.progress = nil
      ShowRingPieces(prompt.ring, RING_NONE)
    end
  end
  footer:Hide()
end
