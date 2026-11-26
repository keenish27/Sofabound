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

--- CreateFrame with `template`; if that raises (e.g. a template missing on this client), again
--  with `fallback`.
function ControllerUI.TryCreateFrame(frameType, name, parent, template, fallback)
  local ok, frame = pcall(CreateFrame, frameType, name, parent, template)
  if ok then return frame end
  return CreateFrame(frameType, name, parent, fallback)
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

--- One key icon: a plain, unprotected 26x26 frame with an `.icon` texture, a `.label` text
--  fallback (`labelText`) and `.bindingKey` (the key whose atlas it shows).
function ControllerUI.NewKeyIcon(name, parent, bindingKey, labelText)
  local icon = ControllerUI.TryCreateFrame("Frame", name, parent, NAV_IGNORED_TEMPLATE, nil)
  icon:SetSize(26, 26)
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
