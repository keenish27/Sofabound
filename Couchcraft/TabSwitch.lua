-- Controller bumper tab switching for Blizzard windows that don't support it (spec 004).
--
-- Each supported window is a registry entry (ns.TabSwitch.RegisterWindow). When its Blizzard
-- addon loads, Couchcraft resolves the window and adds its own LB/RB icon buttons under it.
-- While the window has controller focus (and only out of combat), the bumpers are bound to
-- those buttons with SetOverrideBindingClick on a private Couchcraft frame.
--
-- Rules for this file:
--  * Blizzard frame names are registry data, resolved through _G[name] at setup time.
--  * Blizzard's UI code is read for reference only and never copied here.
--  * The LB/RB buttons get global names ("CouchcraftTabIndicators_<key>Left"/"Right") because
--    SetOverrideBindingClick targets a button by name. CLAUDE.md allows "Couchcraft…" frame names.
--  * Couchcraft never touches Blizzard's tab component or GamepadMode binding groups: they write
--    Blizzard's shared controller-binding state, and taint there spreads to Blizzard's own
--    controller UI (spec 004, "How it should be built"). GamepadMode is only read, for focus.
--  * Nothing on a Blizzard frame is assigned or replaced: focus methods are hooked with
--    hooksecurefunc and OnHide with HookScript.
--  * Override bindings are protected in combat, so they're only set or cleared from Apply and
--    the PLAYER_REGEN_DISABLED handler, out of combat; never from OnShow/OnHide scripts.
local _, ns = ...

local ipairs, pcall, type = ipairs, pcall, type
local InCombatLockdown = InCombatLockdown
-- Blizzard-side APIs (CreateFrame, hooksecurefunc, C_AddOns, GamepadMode, EventRegistry, the
-- binding and icon functions) are read at call time, not cached, so a missing one skips quietly
-- and tests can swap them.

local TabSwitch = {}
ns.TabSwitch = TabSwitch

local FRAME_PREFIX = "CouchcraftTabIndicators_"
local FOCUS_EVENT = "Gamepad.RefreshFrameFocus"
local KEY_LEFT, KEY_RIGHT = "PADLSHOULDER", "PADRSHOULDER"
-- InputIconTextureState is file-local in Blizzard's InputIconTexture.lua, so it's usually not a
-- global; these are its Normal/Disabled values, used when the global is missing.
local ICON_STATE_NORMAL, ICON_STATE_DISABLED = 1, 5

local records = {}         -- one per registered entry, in registration order
local keys = {}            -- key -> true, to keep frame names unique
local callbackOwner = {}   -- private owner for the EventRegistry callback
local fcmCallbackRegistered = false
local transitionRegistered = false
local combat = false       -- between PLAYER_REGEN_DISABLED and PLAYER_REGEN_ENABLED
local bindingOwner = CreateFrame("Frame") -- private owner of every Couchcraft override binding
local boundRec = nil       -- the one entry whose buttons the bumpers are bound to

local function InCombat()
  return combat or InCombatLockdown()
end

---------------------------------------------------------------------------
-- Registry
---------------------------------------------------------------------------
local function ValidateEntry(entry)
  if type(entry) ~= "table" then return "entry must be a table" end
  if type(entry.key) ~= "string" or not entry.key:match("^[%w_]+$") then return "bad key" end
  if keys[entry.key] then return "duplicate key " .. entry.key end
  if type(entry.addon) ~= "string" or type(entry.frameName) ~= "string" then
    return "addon and frameName must be strings"
  end
  if entry.focus ~= "fcm" and entry.focus ~= "methods" then return "focus must be fcm or methods" end
  return nil
end

--- Adds a supported window. key/addon/frameName/focus are Couchcraft's own constants, so a bad
--  one raises at load time. Function fields are checked at setup and skip the entry quietly.
function TabSwitch.RegisterWindow(entry)
  local problem = ValidateEntry(entry)
  if problem then error("TabSwitch.RegisterWindow: " .. problem, 2) end
  keys[entry.key] = true
  records[#records + 1] = { entry = entry }
end

--- nil (not tried yet), "done" or "skipped"; nil for an unknown key.
function TabSwitch.GetStatus(key)
  for _, rec in ipairs(records) do
    if rec.entry.key == key then return rec.status end
  end
  return nil
end

---------------------------------------------------------------------------
-- Focus detection (read-only)
---------------------------------------------------------------------------
local function IsGamepadStyle()
  local api, enum = C_InputInterfaceStyle, Enum
  if type(api) ~= "table" or type(api.GetCurrentStyle) ~= "function" then return false end
  local types = type(enum) == "table" and enum.InputDeviceInterfaceType
  if type(types) ~= "table" or types.Gamepad == nil then return false end
  return api.GetCurrentStyle() == types.Gamepad
end

--- Design decision 1: the FrameControlsManager's active frame is the window, the UI (not the
--  player) has focus, and the window is shown. Nothing is written to the manager.
local function ManagerFocuses(window)
  local mode = GamepadMode
  local manager = type(mode) == "table" and mode.FrameControlsManager
  if type(manager) ~= "table" or type(manager.GetActiveFrame) ~= "function" then return false end
  if type(window.IsShown) ~= "function" then return false end
  return manager:GetActiveFrame() == window and manager.isUIFocused == true and window:IsShown() and true
    or false
end

---------------------------------------------------------------------------
-- Tabs and icons
---------------------------------------------------------------------------
local function Snapshot(rec)
  local entry, window = rec.entry, rec.window
  local tabs = entry.getTabs(window)
  local isSelected = function(tab) return entry.isSelected(window, tab) end
  return ns.TabCycler.Snapshot(tabs, isSelected, entry.isEnabled), tabs
end

local function IconState(name, default)
  local states = InputIconTextureState
  if type(states) == "table" and states[name] ~= nil then return states[name] end
  return default
end

--- The active controller's atlas for `key` (Blizzard's read-only lookup), or nil.
local function LookupAtlas(key, enabled)
  local util = InputIconTextureSetUtility
  if type(util) ~= "table" or type(util.GetActiveInputIconButtonTextures) ~= "function" then return nil end
  local ok, textures = pcall(util.GetActiveInputIconButtonTextures, key)
  if not ok or type(textures) ~= "table" then return nil end
  local atlas = textures[enabled and IconState("Normal", ICON_STATE_NORMAL)
    or IconState("Disabled", ICON_STATE_DISABLED)]
  if type(atlas) == "string" and atlas ~= "" then return atlas end
  return nil
end

--- Bumper atlas when available (re-read each time, so a controller change is picked up),
--  otherwise "LB"/"RB" text, grey when that direction is at its end.
local function SetLook(button, enabled)
  local atlas = LookupAtlas(button.bindingKey, enabled)
  if atlas then
    button.icon:SetAtlas(atlas)
    button.icon:Show()
    button.label:Hide()
  else
    button.icon:Hide()
    button.label:Show()
    if enabled then
      button.label:SetTextColor(1, 0.82, 0, 1)
    else
      button.label:SetTextColor(0.5, 0.5, 0.5, 1)
    end
  end
end

local function Anchor(rec, first, last)
  local left, right = rec.left, rec.right
  left:ClearAllPoints()
  right:ClearAllPoints()
  if rec.vertical then
    left:SetPoint("BOTTOM", first, "TOP", 0, 0)
    right:SetPoint("TOP", last, "BOTTOM", 0, 0)
  else
    left:SetPoint("RIGHT", first, "LEFT", 0, 0)
    right:SetPoint("LEFT", last, "RIGHT", 0, 0)
  end
end

--- Re-anchors the icons to the first/last visible tab and greys an end. Out of combat only.
local function Refresh(rec)
  if rec.status ~= "done" or InCombat() then return end
  local states, tabs = Snapshot(rec)
  local first, last
  for i, state in ipairs(states) do
    if state.visible then
      first = first or tabs[i]
      last = tabs[i]
    end
  end
  if not first then
    rec.left:Hide()
    rec.right:Hide()
    return
  end
  Anchor(rec, first, last)
  local canPrev, canNext = ns.TabCycler.CanMove(states)
  SetLook(rec.left, canPrev)
  SetLook(rec.right, canNext)
  rec.left:Show()
  rec.right:Show()
end

--- One bumper press: TabCycler picks the tab, the entry selects it. Ignored unless this entry
--  is the bound one and we're out of combat.
local function Step(rec, offset)
  if rec ~= boundRec or InCombat() then return end
  local states, tabs = Snapshot(rec)
  local target = ns.TabCycler.FindTarget(states, offset)
  if target then rec.entry.select(rec.window, tabs[target]) end
  Refresh(rec)
end

local function NewButton(rec, side)
  local name = FRAME_PREFIX .. rec.entry.key .. side
  local ok, button = pcall(CreateFrame, "Button", name, rec.container, "SmartNavigationIgnoredTemplate")
  if not ok then button = CreateFrame("Button", name, rec.container) end
  button:SetSize(26, 26)
  button.bindingKey = side == "Left" and KEY_LEFT or KEY_RIGHT
  button.icon = button:CreateTexture(nil, "ARTWORK")
  button.icon:SetAllPoints()
  button.label = button:CreateFontString(nil, "ARTWORK", "GameFontNormal")
  button.label:SetPoint("CENTER")
  button.label:SetText(side == "Left" and "LB" or "RB")
  button:RegisterForClicks("LeftButtonDown", "LeftButtonUp")
  local offset = side == "Left" and -1 or 1
  -- Acts on the press (down), like Blizzard's tab indicator buttons.
  button:SetScript("OnClick", function(_, _, down)
    if down then Step(rec, offset) end
  end)
  return button
end

--- Couchcraft-owned frames only, created hidden at setup (out of combat).
local function CreateFrames(rec)
  local container = CreateFrame("Frame", FRAME_PREFIX .. rec.entry.key, rec.parent)
  container:Hide()
  -- Only a show/hide group for the two buttons. It covers the window, so it must never
  -- EnableMouse (it would swallow clicks meant for Blizzard's window).
  container:SetAllPoints(rec.parent)
  rec.container = container
  rec.left = NewButton(rec, "Left")
  rec.right = NewButton(rec, "Right")
end

---------------------------------------------------------------------------
-- Apply: the only place that binds the bumpers
---------------------------------------------------------------------------
local function Unbind()
  ClearOverrideBindings(bindingOwner)
  boundRec = nil
end

--- Makes one entry's icons and bindings match `rec.focused`. Never runs in combat.
local function Apply(rec)
  if rec.status ~= "done" or InCombat() then return end
  if rec.focused then
    if boundRec and boundRec ~= rec then boundRec.container:Hide() end
    -- Always re-set: Blizzard's binding manager sets the same keys at the same priority on its
    -- own owner and may rebind while we stay focused, so each apply makes ours current again.
    ClearOverrideBindings(bindingOwner)
    SetOverrideBindingClick(bindingOwner, true, KEY_LEFT, rec.left:GetName(), "LeftButton")
    SetOverrideBindingClick(bindingOwner, true, KEY_RIGHT, rec.right:GetName(), "LeftButton")
    boundRec = rec
    rec.container:Show()
    Refresh(rec)
  else
    if boundRec == rec then Unbind() end
    rec.container:Hide()
  end
end

--- Unfocused entries first, so the focused one ends up bound.
local function ApplyAll()
  for _, rec in ipairs(records) do
    if not rec.focused then Apply(rec) end
  end
  for _, rec in ipairs(records) do
    if rec.focused then Apply(rec) end
  end
end

local function EvaluateManagerEntries()
  for _, rec in ipairs(records) do
    if rec.status == "done" and rec.entry.focus == "fcm" then
      rec.focused = ManagerFocuses(rec.window)
    end
  end
end

local function OnRefreshFrameFocus()
  EvaluateManagerEntries()
  ApplyAll()
end

--- Controller <-> mouse switch. The manager clears its state without firing FOCUS_EVENT and
--  without calling UnfocusGamepad, so every entry counts as unfocused unless the client
--  reports the gamepad interface.
local function OnInterfaceTransition()
  local gamepad = IsGamepadStyle()
  for _, rec in ipairs(records) do
    if rec.status == "done" then
      if rec.entry.focus == "fcm" then
        rec.focused = gamepad and ManagerFocuses(rec.window)
      elseif not gamepad then
        rec.focused = false
      end
    end
  end
  ApplyAll()
end

---------------------------------------------------------------------------
-- Setup (once per entry, out of combat)
---------------------------------------------------------------------------
local function IsOptionalFunction(value)
  return value == nil or type(value) == "function"
end

local function RegisterFocusCallback()
  if fcmCallbackRegistered then return end
  EventRegistry:RegisterCallback(FOCUS_EVENT, OnRefreshFrameFocus, callbackOwner)
  fcmCallbackRegistered = true
end

--- Everything Blizzard-side the entry needs, checked before anything is created or hooked.
--  Returns window, parent, or nil when something is missing.
local function Resolve(entry)
  if type(SetOverrideBindingClick) ~= "function" or type(ClearOverrideBindings) ~= "function" then return nil end
  if type(entry.getTabs) ~= "function" or type(entry.isSelected) ~= "function"
    or type(entry.select) ~= "function" then return nil end
  if not (IsOptionalFunction(entry.isEnabled) and IsOptionalFunction(entry.getParent)
    and IsOptionalFunction(entry.onSetup)) then return nil end
  local window = _G[entry.frameName]
  if type(window) ~= "table" then return nil end
  local tabs = entry.getTabs(window)
  if type(tabs) ~= "table" or #tabs == 0 then return nil end
  local parent = window
  if entry.getParent then parent = entry.getParent(window) end
  if type(parent) ~= "table" then return nil end
  if entry.focus == "methods" then
    if type(window.FocusGamepad) ~= "function" or type(window.UnfocusGamepad) ~= "function" then return nil end
  elseif type(EventRegistry) ~= "table" or type(EventRegistry.RegisterCallback) ~= "function" then
    return nil
  end
  return window, parent
end

--- Returns true when set up, false when something Blizzard-side is missing. May raise; the
--  caller treats that as missing too. Frames are created before any hook is installed.
local function SetUp(rec)
  local entry = rec.entry
  local window, parent = Resolve(entry)
  if not window then return false end
  local vertical = entry.vertical
  if type(vertical) == "function" then vertical = vertical(window) end
  rec.window, rec.parent, rec.vertical = window, parent, vertical and true or false
  CreateFrames(rec)

  local function SetFocused(focused)
    if rec.status ~= "done" then return end
    rec.focused = focused
    Apply(rec)
  end
  if entry.focus == "methods" then
    hooksecurefunc(window, "FocusGamepad", function() SetFocused(true) end)
    hooksecurefunc(window, "UnfocusGamepad", function() SetFocused(false) end)
  else
    RegisterFocusCallback()
  end
  window:HookScript("OnHide", function() SetFocused(false) end)
  if entry.onSetup then entry.onSetup(window, function() Refresh(rec) end) end
  return true
end

local function RegisterTransitionEvent()
  if transitionRegistered then return end
  transitionRegistered = true
  -- Unverified on Forever; an unknown event must not break the rest of the module.
  pcall(ns.RegisterEvent, "INPUT_DEVICE_INTERFACE_TRANSITION", OnInterfaceTransition)
end

local function TrySetup(rec)
  if rec.status then return end
  if InCombat() then
    rec.pending = true
    return
  end
  rec.pending = nil
  local ok, result = pcall(SetUp, rec)
  if not (ok and result) then
    rec.status = "skipped"
    if rec.container then rec.container:Hide() end
    return
  end
  rec.status = "done"
  RegisterTransitionEvent()
  if rec.entry.focus == "fcm" then
    rec.focused = ManagerFocuses(rec.window)
    Apply(rec)
  end
end

local function IsAddOnLoaded(name)
  local api = C_AddOns
  if type(api) ~= "table" or type(api.IsAddOnLoaded) ~= "function" then return false end
  return api.IsAddOnLoaded(name) and true or false
end

---------------------------------------------------------------------------
-- Events
---------------------------------------------------------------------------
ns.OnInitialize(function()
  for _, rec in ipairs(records) do
    if rec.status == nil and IsAddOnLoaded(rec.entry.addon) then TrySetup(rec) end
  end
end)

ns.RegisterEvent("ADDON_LOADED", function(name)
  if type(name) ~= "string" then return end
  for _, rec in ipairs(records) do
    if rec.status == nil and rec.entry.addon == name then TrySetup(rec) end
  end
end)

-- Protected calls are still allowed in this handler: unbind and hide before lockdown starts.
ns.RegisterEvent("PLAYER_REGEN_DISABLED", function()
  combat = true
  if InCombatLockdown() then return end
  if boundRec then Unbind() end
  for _, rec in ipairs(records) do
    if rec.container then rec.container:Hide() end
  end
end)

ns.RegisterEvent("PLAYER_REGEN_ENABLED", function()
  combat = false
  if InCombatLockdown() then return end
  for _, rec in ipairs(records) do
    if rec.pending then TrySetup(rec) end
  end
  EvaluateManagerEntries()
  ApplyAll()
end)
