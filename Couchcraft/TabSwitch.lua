-- Controller bumper tab switching for Blizzard windows that don't support it (spec 004).
--
-- Each supported window is a registry entry (ns.TabSwitch.RegisterWindow). When its Blizzard
-- addon loads, Couchcraft resolves the window and creates, out of combat:
--  * LB/RB icons: plain, unprotected frames under the window (or getParent(window)). They only
--    show where the bumpers act; they have no click handling.
--  * Two secure click buttons (SecureActionButtonTemplate, type "click"), parented to UIParent,
--    1x1, invisible, never anchored, shown once and never moved. Their "clickbutton" attribute
--    points at the Blizzard button that selects the previous/next tab.
-- While the window has controller focus (and only out of combat), the bumpers are bound to the
-- secure buttons with SetOverrideBindingClick on a private Couchcraft frame. A press is a
-- hardware event, so Blizzard's secure action code clicks the tab and the tab's own handler runs
-- untainted (spec 004 AC15). Couchcraft code never clicks or selects a Blizzard tab itself: it
-- only reads the tabs, sets attributes on its own buttons and updates its own icons.
--
-- Rules for this file:
--  * Blizzard frame names are registry data, resolved through _G[name] at setup time.
--  * Blizzard's UI code is read for reference only and never copied here.
--  * The secure buttons get global names ("CouchcraftTabIndicators_<key>Left"/"Right") because
--    SetOverrideBindingClick targets a button by name. CLAUDE.md allows "Couchcraft…" frame names.
--  * Couchcraft never touches Blizzard's tab component or GamepadMode binding groups: they write
--    Blizzard's shared controller-binding state, and taint there spreads to Blizzard's own
--    controller UI (spec 004, "How it should be built"). GamepadMode is only read, for focus.
--  * Nothing on a Blizzard frame is assigned or replaced: focus methods are hooked with
--    hooksecurefunc and OnHide with HookScript.
--  * Override bindings and the secure buttons' attributes are protected in combat. They're only
--    changed out of combat (Apply, Refresh, UpdateTargets, the poll, the PLAYER_REGEN_DISABLED
--    handler), never from OnShow/OnHide scripts. The secure buttons live under UIParent so they
--    never make a Blizzard window protected.
--
-- Settings (spec 005): CouchcraftDB.tabSwitch = { enabled = <master>, windows = { [key] = bool } }.
-- A window is "on" when the master is on and its own value isn't false. The settings gate
-- binding, showing the icons and updating the click targets: an "off" window is treated as
-- unfocused (unbound, icons hidden) and Refresh/UpdateTargets do nothing for it. Focus is still
-- tracked, so turning a window back on while it's focused binds it at once. Setup and hooks stay
-- installed either way. The combat rules above are unchanged: SettingsChanged does nothing in
-- combat and PLAYER_REGEN_ENABLED catches up. The settings table is read from ns.db at call
-- time and never cached or replaced (the Settings page holds references to it).
local _, ns = ...

local ipairs, pcall, type = ipairs, pcall, type
local InCombatLockdown = InCombatLockdown
-- Blizzard-side APIs (CreateFrame, hooksecurefunc, C_AddOns, GamepadMode, EventRegistry, the
-- binding and icon functions, UIParent) are read at call time, not cached, so a missing one
-- skips quietly and tests can swap them.

local TabSwitch = {}
ns.TabSwitch = TabSwitch

-- Defaults merged into CouchcraftDB on ADDON_LOADED (Core). RegisterWindow adds each window's
-- key, so every window registered at file load gets its default before the merge.
local WINDOW_DEFAULTS = {}
ns.DB_DEFAULTS.tabSwitch = { enabled = true, windows = WINDOW_DEFAULTS }

local FRAME_PREFIX = "CouchcraftTabIndicators_"
local FOCUS_EVENT = "Gamepad.RefreshFrameFocus"
local KEY_LEFT, KEY_RIGHT = "PADLSHOULDER", "PADRSHOULDER"
local SECURE_TEMPLATE = "SecureActionButtonTemplate"
local NAV_IGNORED_TEMPLATE = "SmartNavigationIgnoredTemplate"
-- Seconds between checks of the bound window's selection, which the mouse, the A button or
-- Blizzard code can change without telling us. Only runs while a window is bound.
local POLL_INTERVAL = 0.2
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
local pollFrame = CreateFrame("Frame")    -- private; its OnUpdate is set only while bound
local boundRec = nil       -- the one entry whose secure buttons the bumpers are bound to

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
  if type(entry.displayName) ~= "string" or entry.displayName == "" then
    return "displayName must be a non-empty string"
  end
  if entry.focus ~= "fcm" and entry.focus ~= "methods" then return "focus must be fcm or methods" end
  return nil
end

--- Adds a supported window. key/addon/frameName/focus/displayName are Couchcraft's own
--  constants, so a bad one raises at load time. Function fields (getTabs, isSelected,
--  clickTarget, and the optional isEnabled, getParent, onSetup) are checked at setup and skip
--  the entry quietly. The window's settings default (on) is added to ns.DB_DEFAULTS.
function TabSwitch.RegisterWindow(entry)
  local problem = ValidateEntry(entry)
  if problem then error("TabSwitch.RegisterWindow: " .. problem, 2) end
  keys[entry.key] = true
  records[#records + 1] = { entry = entry }
  WINDOW_DEFAULTS[entry.key] = true
end

--- The registered windows as a new array of { key, displayName }, in registration order.
function TabSwitch.GetWindows()
  local list = {}
  for i, rec in ipairs(records) do
    list[i] = { key = rec.entry.key, displayName = rec.entry.displayName }
  end
  return list
end

---------------------------------------------------------------------------
-- Settings (read at call time; never cached)
---------------------------------------------------------------------------
local function SettingsTable()
  local db = ns.db
  if type(db) ~= "table" then return nil end
  local settings = db.tabSwitch
  if type(settings) ~= "table" then return nil end
  return settings
end

--- The master setting. True before SavedVariables are loaded.
function TabSwitch.IsEnabled()
  local settings = SettingsTable()
  if not settings then return true end
  return settings.enabled ~= false
end

--- True when the master is on and the window's own value isn't false (no value counts as on).
function TabSwitch.IsWindowEnabled(key)
  if not TabSwitch.IsEnabled() then return false end
  local settings = SettingsTable()
  local windows = settings and settings.windows
  if type(windows) ~= "table" then return true end
  return windows[key] ~= false
end

--- Focused and switched on: the only state in which an entry is bound and shown.
local function IsActive(rec)
  return rec.focused and TabSwitch.IsWindowEnabled(rec.entry.key) or false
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
-- Tabs, click targets and icons
---------------------------------------------------------------------------
local function Snapshot(rec)
  local entry, window = rec.entry, rec.window
  local tabs = entry.getTabs(window)
  local isSelected = function(tab) return entry.isSelected(window, tab) end
  return ns.TabCycler.Snapshot(tabs, isSelected, entry.isEnabled), tabs
end

--- The Blizzard button the entry names for tabs[index], if it's a frame with a Click method;
--  otherwise nil. Couchcraft never calls that method: only Blizzard's secure action does.
local function ClickTargetAt(rec, tabs, index)
  if not index then return nil end
  local target = rec.entry.clickTarget(rec.window, tabs[index])
  if type(target) ~= "table" or type(target.Click) ~= "function"
    or type(target.GetObjectType) ~= "function" then
    return nil
  end
  return target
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
--  otherwise "LB"/"RB" text, grey when that side has no tab to go to.
local function SetLook(icon, enabled)
  icon.lookEnabled = enabled
  local atlas = LookupAtlas(icon.bindingKey, enabled)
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

--- Writes `target` (or nil) into a secure button's clickbutton attribute, only if it changed.
local function SetClickTarget(button, target)
  if button:GetAttribute("clickbutton") ~= target then button:SetAttribute("clickbutton", target) end
end

--- Points the secure buttons at the previous/next tab's click target and greys an icon whose
--  side has none. Out of combat and for the bound entry only. `forceLook` re-applies both looks
--  (re-reading the atlases); otherwise a look only changes when its side's availability does.
local function UpdateTargets(rec, forceLook)
  -- boundRec is always a switched-on window: Apply only binds one that's on, and switching it off
  -- unbinds it at once (out of combat) or at PLAYER_REGEN_ENABLED (nothing runs here in combat).
  if rec ~= boundRec or rec.status ~= "done" or InCombat() then return end
  local states, tabs = Snapshot(rec)
  local prevTarget = ClickTargetAt(rec, tabs, ns.TabCycler.FindTarget(states, -1))
  local nextTarget = ClickTargetAt(rec, tabs, ns.TabCycler.FindTarget(states, 1))
  SetClickTarget(rec.leftClick, prevTarget)
  SetClickTarget(rec.rightClick, nextTarget)
  local canPrev, canNext = prevTarget ~= nil, nextTarget ~= nil
  if forceLook or rec.left.lookEnabled ~= canPrev then SetLook(rec.left, canPrev) end
  if forceLook or rec.right.lookEnabled ~= canNext then SetLook(rec.right, canNext) end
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

--- Re-anchors the icons to the first/last visible tab, then updates the click targets and the
--  icons' looks. Out of combat, and only for a window that's switched on.
local function Refresh(rec)
  if rec.status ~= "done" or InCombat() then return end
  if not TabSwitch.IsWindowEnabled(rec.entry.key) then return end
  local states, tabs = Snapshot(rec)
  local first, last
  for i, state in ipairs(states) do
    if state.visible then
      first = first or tabs[i]
      last = tabs[i]
    end
  end
  if first then
    Anchor(rec, first, last)
    rec.left:Show()
    rec.right:Show()
  else
    rec.left:Hide()
    rec.right:Hide()
  end
  UpdateTargets(rec, true)
end

--- The throttled OnUpdate, set only while an entry is bound: picks up selection changes made by
--  the mouse, the A button or Blizzard code, so the next press never uses a stale target.
local sincePoll = 0
local function Poll(_, elapsed)
  sincePoll = sincePoll + (type(elapsed) == "number" and elapsed or 0)
  if sincePoll < POLL_INTERVAL then return end
  sincePoll = 0
  if boundRec then UpdateTargets(boundRec) end
end

local function TryCreateFrame(frameType, name, parent, template, fallback)
  local ok, frame = pcall(CreateFrame, frameType, name, parent, template)
  if ok then return frame end
  return CreateFrame(frameType, name, parent, fallback)
end

--- One LB/RB icon: a plain, unprotected frame with a texture and the "LB"/"RB" text fallback.
local function NewIcon(rec, side)
  local icon = TryCreateFrame("Frame", FRAME_PREFIX .. rec.entry.key .. side .. "Icon", rec.container,
    NAV_IGNORED_TEMPLATE, nil)
  icon:SetSize(26, 26)
  icon.bindingKey = side == "Left" and KEY_LEFT or KEY_RIGHT
  icon.icon = icon:CreateTexture(nil, "ARTWORK")
  icon.icon:SetAllPoints()
  icon.label = icon:CreateFontString(nil, "ARTWORK", "GameFontNormal")
  icon.label:SetPoint("CENTER")
  icon.label:SetText(side == "Left" and "LB" or "RB")
  return icon
end

--- One secure click button (protected). Set up once, out of combat; after that only its
--  clickbutton attribute changes. Parented to UIParent and never anchored, so no Blizzard
--  window gets a protected child or anchor. Shown (a binding click on a hidden button is
--  unverified), but 1x1, transparent and mouse-disabled, so it's never seen or hit.
local function NewSecureButton(rec, side)
  local parent = type(UIParent) == "table" and UIParent or nil
  local button = TryCreateFrame("Button", FRAME_PREFIX .. rec.entry.key .. side, parent,
    SECURE_TEMPLATE .. ", " .. NAV_IGNORED_TEMPLATE, SECURE_TEMPLATE)
  button:SetSize(1, 1)
  button:SetAlpha(0)
  button:EnableMouse(false)
  button:SetAttribute("type", "click")
  -- Act on the press, once: the down click acts, the up click is ignored by the secure handler.
  button:SetAttribute("useOnKeyDown", true)
  button:RegisterForClicks("AnyDown", "AnyUp")
  -- Runs after the secure click has switched the tab; never a PreClick.
  button:SetScript("PostClick", function() UpdateTargets(rec) end)
  button:Show()
  return button
end

--- Couchcraft-owned frames only, created at setup (out of combat). The icons start hidden.
local function CreateFrames(rec)
  local container = CreateFrame("Frame", FRAME_PREFIX .. rec.entry.key, rec.parent)
  container:Hide()
  -- Only a show/hide group for the two icons. It covers the window, so it must never
  -- EnableMouse (it would swallow clicks meant for Blizzard's window).
  container:SetAllPoints(rec.parent)
  rec.container = container
  rec.left = NewIcon(rec, "Left")
  rec.right = NewIcon(rec, "Right")
  rec.leftClick = NewSecureButton(rec, "Left")
  rec.rightClick = NewSecureButton(rec, "Right")
end

---------------------------------------------------------------------------
-- Apply: the only place that binds the bumpers
---------------------------------------------------------------------------
local function Unbind()
  ClearOverrideBindings(bindingOwner)
  boundRec = nil
  pollFrame:SetScript("OnUpdate", nil)
end

--- Makes one entry's icons and bindings match its focus and settings. Never runs in combat.
local function Apply(rec)
  if rec.status ~= "done" or InCombat() then return end
  if IsActive(rec) then
    if boundRec and boundRec ~= rec then boundRec.container:Hide() end
    boundRec = rec
    rec.container:Show()
    Refresh(rec) -- click targets first, so the bound buttons are current
    -- Always re-set: Blizzard's binding manager sets the same keys at the same priority on its
    -- own owner and may rebind while we stay focused, so each apply makes ours current again.
    ClearOverrideBindings(bindingOwner)
    SetOverrideBindingClick(bindingOwner, true, KEY_LEFT, rec.leftClick:GetName(), "LeftButton")
    SetOverrideBindingClick(bindingOwner, true, KEY_RIGHT, rec.rightClick:GetName(), "LeftButton")
    sincePoll = 0
    pollFrame:SetScript("OnUpdate", Poll)
  else
    if boundRec == rec then Unbind() end
    rec.container:Hide()
  end
end

--- Inactive entries first, so the focused, switched-on one ends up bound.
local function ApplyAll()
  for _, rec in ipairs(records) do
    if not IsActive(rec) then Apply(rec) end
  end
  for _, rec in ipairs(records) do
    if IsActive(rec) then Apply(rec) end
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

--- Called after a setting changed (the value is already saved). Out of combat it applies the
--  settings at once; in combat it does nothing and PLAYER_REGEN_ENABLED catches up. Entries not
--  set up yet are skipped by Apply and follow the saved value when they set up.
function TabSwitch.SettingsChanged()
  if InCombat() then return end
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
    or type(entry.clickTarget) ~= "function" then return nil end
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
-- The secure buttons' clickbutton attributes are left as they are; with no binding, nothing
-- presses those buttons.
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
