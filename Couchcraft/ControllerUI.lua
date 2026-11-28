-- Stateless helpers for controller prompts and secure click buttons, shared by the modules that
-- bind controller keys to Blizzard buttons (TabSwitch, spec 004; the AH buy confirmation, spec 006).
--
-- Secure click button rules (every caller must follow them):
--  * A secure button is a SecureActionButtonTemplate button with type "click". Its "clickbutton"
--    attribute names the Blizzard button to press. A key bound to it with SetOverrideBindingClick
--    is a hardware event, so Blizzard's secure action code clicks that button and the button's own
--    handler runs untainted. Couchcraft code never calls Click on a Blizzard frame itself.
--  * Secure buttons are parented to UIParent and never anchored, so no Blizzard window gets a
--    protected child or anchor. They're 1x1, transparent, mouse-disabled and shown once.
--  * Secure buttons are created and their attributes written only out of combat. These helpers
--    don't check combat: the caller must.
--  * Key icons are plain, unprotected frames with no click handling.
--  * Footers (spec 007) are plain, unprotected, mouse-disabled frames with no click handling. They
--    never use Blizzard's prompt, footer or binding-group code and register on no shared registry.
--    They only copy the look: slot background and border atlases (a plain dark colour when the
--    atlases are missing), 24 px key icons, gold labels, 10 px padding, 15 px between prompts.
--
-- Holds no state. Blizzard-side APIs (CreateFrame, UIParent, the icon lookup, the input style)
-- are read at call time, not cached, so a missing one skips quietly and tests can swap them.
local _, ns = ...

local pcall, type = pcall, type

local ControllerUI = {}
ns.ControllerUI = ControllerUI

local SECURE_TEMPLATE = "SecureActionButtonTemplate"
local NAV_IGNORED_TEMPLATE = "SmartNavigationIgnoredTemplate"
-- InputIconTextureState is file-local in Blizzard's InputIconTexture.lua, so it's usually not a
-- global; these are its Normal/Disabled values, used when the global is missing.
local ICON_STATE_NORMAL, ICON_STATE_DISABLED = 1, 5
local KEY_ICON_SIZE = 26
-- Footer look (from Blizzard's footer legend layout: 24 px icons, 10 px padding, 15 px gaps).
local FOOTER_ICON_SIZE, FOOTER_PADDING, FOOTER_GAP, FOOTER_LABEL_GAP = 24, 10, 15, 4
local FOOTER_HEIGHT = FOOTER_PADDING + FOOTER_ICON_SIZE + FOOTER_PADDING
local FOOTER_BG_ATLAS, FOOTER_BORDER_ATLAS = "gamepad-footer-slot-bg", "gamepad-footer-slot-frameneutral"
local DISABLED_TEXT_ALPHA = 0.5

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
function ControllerUI.LookupAtlas(key, enabled)
  local util = InputIconTextureSetUtility
  if type(util) ~= "table" or type(util.GetActiveInputIconButtonTextures) ~= "function" then return nil end
  local ok, textures = pcall(util.GetActiveInputIconButtonTextures, key)
  if not ok or type(textures) ~= "table" then return nil end
  local atlas = textures[enabled and IconState("Normal", ICON_STATE_NORMAL)
    or IconState("Disabled", ICON_STATE_DISABLED)]
  if type(atlas) == "string" and atlas ~= "" then return atlas end
  return nil
end

--- One key icon: a plain, unprotected square frame (`size`, default 26) with an `.icon` texture,
--  a `.label` text fallback (`labelText`) and `.bindingKey` (the key whose atlas it shows).
function ControllerUI.NewKeyIcon(name, parent, bindingKey, labelText, size)
  local icon = ControllerUI.TryCreateFrame("Frame", name, parent, NAV_IGNORED_TEMPLATE, nil)
  size = size or KEY_ICON_SIZE
  icon:SetSize(size, size)
  icon.bindingKey = bindingKey
  icon.icon = icon:CreateTexture(nil, "ARTWORK")
  icon.icon:SetAllPoints()
  icon.label = icon:CreateFontString(nil, "ARTWORK", "GameFontNormal")
  icon.label:SetPoint("CENTER")
  icon.label:SetText(labelText)
  return icon
end

--- The key's atlas when available (re-read each time, so a controller change is picked up),
--  otherwise the label text, gold when enabled and grey when not. Sets icon.lookEnabled.
function ControllerUI.SetIconLook(icon, enabled)
  icon.lookEnabled = enabled
  local atlas = ControllerUI.LookupAtlas(icon.bindingKey, enabled)
  if atlas then
    icon.icon:SetAtlas(atlas)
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
  local api = C_Texture
  if type(api) ~= "table" or type(api.GetAtlasInfo) ~= "function" then return false end
  local ok, info = pcall(api.GetAtlasInfo, atlas)
  return ok and info ~= nil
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

--- A footer under `parent`: a plain hidden frame, 44 high, clamped to the screen, with one
--  prompt per entry of `keys` (`{ bindingKey = "PAD1", fallbackText = "A" }`) in `footer.prompts`
--  (`.icon` and `.text`, hidden). The caller anchors it. Draw it with SetFooterPrompts.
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
    local text = footer:CreateFontString(nil, "ARTWORK", "GameFontNormal")
    text:SetPoint("LEFT", icon, "RIGHT", FOOTER_LABEL_GAP, 0)
    text:SetJustifyH("LEFT")
    icon:Hide()
    text:Hide()
    footer.prompts[i] = { icon = icon, text = text }
  end
  return footer
end

local function SameItems(footer, items)
  local last = footer.lastItems
  if not last then return false end
  for i = 1, #footer.prompts do
    local a, b = last[i], items[i]
    if (a == nil) ~= (b == nil) then return false end
    if a and (a.label ~= b.label or a.enabled ~= b.enabled) then return false end
  end
  return true
end

local function StoreItems(footer, items)
  local last = {}
  for i = 1, #footer.prompts do
    local item = items[i]
    if item then last[i] = { label = item.label, enabled = item.enabled } end
  end
  footer.lastItems = last
end

local function HasLabel(label)
  return type(label) == "string" and label ~= ""
end

--- Draws one prompt (its icon look, its label) and returns its width.
local function DrawPrompt(prompt, item)
  local enabled = item.enabled and true or false
  ControllerUI.SetIconLook(prompt.icon, enabled)
  prompt.icon:Show()
  if not HasLabel(item.label) then
    prompt.text:Hide()
    return FOOTER_ICON_SIZE
  end
  prompt.text:SetText(item.label)
  prompt.text:SetTextColor(1, 0.82, 0, 1)
  prompt.text:SetAlpha(enabled and 1 or DISABLED_TEXT_ALPHA)
  prompt.text:Show()
  return FOOTER_ICON_SIZE + FOOTER_LABEL_GAP + prompt.text:GetStringWidth()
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
      prompt.icon:Hide()
      prompt.text:Hide()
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
--  one per key given to NewFooter). Returns true when it changed anything: with the same items as
--  last time and no `refreshLook`, it touches nothing. `refreshLook` redraws anyway (an
--  event-driven update, so a controller change shows). Hides the footer when nothing shows.
function ControllerUI.SetFooterPrompts(footer, items, refreshLook)
  if not refreshLook and SameItems(footer, items) then return false end
  StoreItems(footer, items)
  LayOut(footer, items)
  return true
end

--- Hides the footer and forgets what it showed, so the next SetFooterPrompts redraws.
function ControllerUI.HideFooter(footer)
  footer.lastItems = nil
  footer:Hide()
end
