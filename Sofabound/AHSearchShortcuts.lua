-- Auction House search and Filter shortcuts (spec 028). With a controller on the AH's Buy tab, Select
-- (PADBACK) moves Blizzard's controller cursor to the search box and gives the box keyboard focus, so
-- the player can type at once; Start (PADFORWARD) moves the cursor to the Filter button, and the
-- player presses A to open Blizzard's Filter menu with Blizzard's own handling. Two plain key icons
-- beside the search box and the Filter button show while the shortcuts are live. This works the way
-- Blizzard's professions window does, without any of its prompted-binding or footer code.
--
-- Rules for this file (searching, the Filter menu and buying afterwards must stay untainted):
--  * Bindings: SetOverrideBindingClick on this file's own private, unnamed owner frame (separate from
--    TabSwitch's, AHBuyConfirm's, AHQuantityPicker's, QuantityPicker's and the ring editor's) for
--    PADBACK -> SofaboundAHSearch_Select and PADFORWARD -> SofaboundAHSearch_Start. Each is a plain
--    insecure 1x1 button that presses no Blizzard button and acts on the key's press (AnyDown only).
--    Nothing else is bound here. Bound and cleared only out of combat.
--  * The cursor moves: exactly three calls of Blizzard's smart-navigation target setter, each a bare
--    statement alone on its line in a small wrapper run under pcall: the search box, the Filter
--    button, and nil right after either, so Blizzard doesn't keep pulling the cursor back on later
--    refreshes. The setter is SecureHelper-wrapped (Blizzard_GamepadSmartNavigation/SmartNavigation.lua:
--    1004-1015, SecureHelper.lua WrapFunction): out of combat an insecure call runs securely, in combat
--    it's refused. It's called only out of combat and while the Combat addon restriction is off. Probes
--    R2 and R4 (2026-12-07) passed in game. Blizzard's unwrapped cursor setter stays banned.
--  * The cursor is read only through ns.StickScroll.CurrentButton() (spec 021's allowed read), at call
--    time; this file never names the read itself. A missing StickScroll or a nil answer counts as the
--    cursor being on neither control.
--  * The search box: SetFocus is the only call made on it (Select, after the cursor moved). Nothing is
--    ever called on the Filter button, and no Blizzard menu is ever opened from here, by any means:
--    opening the Filter menu from addon code failed probe R3 (taint). The player opens it with A.
--  * Blizzard frames are otherwise only read (IsVisible) and post-hooked: HookScript("OnShow"/"OnHide")
--    on AuctionHouseFrame.SearchBar and on AuctionHouseFrame.BuyDialog, each just re-evaluating. The
--    AH popups are only read (each name in AUCTION_HOUSE_STATIC_POPUPS through StaticPopup_Visible, and
--    whether AuctionHouseMultisellProgressFrame is shown); a missing or failing read counts as shown.
--    Nothing is assigned on Blizzard frames.
--  * Nothing is written into Blizzard's shared controller state (the gamepad mode's binding groups, the
--    binding manager, Blizzard's prompted-binding or footer code); focus is read through
--    TabSwitch.IsControllerFocused.
--  * The icons are plain, unprotected, mouse-disabled ControllerUI key icons, children of the search
--    bar, so they can be hidden in combat too.
--  * Combat: PLAYER_REGEN_DISABLED hides the icons and, unless lockdown has already started, clears
--    the bindings. If it has, the bindings stay until PLAYER_REGEN_ENABLED and both press handlers do
--    nothing in combat. Nothing binds and no cursor call is made in combat; setup waits for the end of
--    combat too.
--
-- Live (the bindings are meant to be set) only while all hold, read at call time, cheapest first:
-- the setting is on, gamepad style, out of combat, the search bar visible (the Buy tab), the AH has
-- controller focus, and nothing blocks: Blizzard's Buy dialog (which also carries Sofabound's buy
-- confirmation), the quantity picker (any caller), the ring editor, an AH popup or the multisell frame.
-- A poll (every 0.2 s, while the search bar is visible with the setting on, out of combat) catches
-- what changes without an event: popups, the picker, the ring editor, the cursor (for the icons) and
-- another owner taking our keys.
--
-- Settings: SofaboundDB.ahSearchShortcuts = { enabled = <bool> }, read from ns.db at call time and
-- never cached or replaced (the Settings page holds a reference to it).
local _, ns = ...

local ipairs, pcall, type = ipairs, pcall, type
local InCombatLockdown = InCombatLockdown
-- Blizzard-side APIs (CreateFrame, the binding functions, GetBindingAction, C_AddOns, EventRegistry,
-- the popup reader and list, the multisell frame, the restriction read) are read at call time, not
-- cached, so a missing one skips quietly and tests can swap them.

local AHSearchShortcuts = {}
ns.AHSearchShortcuts = AHSearchShortcuts

ns.DB_DEFAULTS.ahSearchShortcuts = { enabled = true }

local AH_FRAME_NAME = "AuctionHouseFrame"
local BLIZZARD_ADDON = "Blizzard_AuctionHouseUI"
local TABSWITCH_KEY = "AuctionHouse" -- the Auction House entry in TabSwitchWindows.lua
local FOCUS_EVENT = "Gamepad.RefreshFrameFocus"
local SELECT_KEY, SELECT_NAME = "PADBACK", "SofaboundAHSearch_Select"
local START_KEY, START_NAME = "PADFORWARD", "SofaboundAHSearch_Start"
local SELECT_ACTION = "CLICK " .. SELECT_NAME .. ":LeftButton"
local START_ACTION = "CLICK " .. START_NAME .. ":LeftButton"
local SELECT_ICON_NAME, START_ICON_NAME = "SofaboundAHSearch_SelectIcon", "SofaboundAHSearch_StartIcon"
-- 28 x 28, the size of professions' search and filter icons
-- (Blizzard_ProfessionsTemplates/Blizzard_ProfessionsRecipeList.xml:40-41).
local ICON_SIZE = 28
-- In Blizzard_AuctionHouseSearchBar.xml the 618-wide bar holds Favorites, 9 px, the 241-wide box, then
-- free space before Filter (10 px left of the 132-wide Search button): both icons sit in that space.
local SELECT_ICON_X, START_ICON_X = 4, -2
local POLL_INTERVAL = 0.2

local combat = false   -- between PLAYER_REGEN_DISABLED and PLAYER_REGEN_ENABLED
local status = nil     -- setup: nil (not tried yet), "done" or "skipped"
local pending = false  -- setup was asked for in combat; PLAYER_REGEN_ENABLED runs it
local bound = false    -- our keys are meant to be bound on bindingOwner
local polling = false
local auctionHouse, searchBar, searchBox, filterButton, buyDialog -- Blizzard's frames (read only)
local bindingOwner, pollFrame, selectIcon, startIcon
local callbackOwner = {} -- private owner for the EventRegistry callback
local Evaluate           -- forward declaration: the only function that binds (see below)

local function InCombat()
  return combat or InCombatLockdown()
end

local function IsFunction(value) return type(value) == "function" end

local function HasMethods(object, a, b)
  return type(object) == "table" and IsFunction(object[a]) and (b == nil or IsFunction(object[b]))
end

---------------------------------------------------------------------------
-- Settings (read at call time)
---------------------------------------------------------------------------
--- The setting. True before SavedVariables are loaded or when the table is missing.
function AHSearchShortcuts.IsEnabled()
  local db = ns.db
  local settings = type(db) == "table" and db.ahSearchShortcuts
  if type(settings) ~= "table" then return true end
  return settings.enabled ~= false
end

---------------------------------------------------------------------------
-- Reading the state (read only, at call time)
---------------------------------------------------------------------------
local function IsVisibleFrame(frame)
  if not HasMethods(frame, "IsVisible") then return false end
  local ok, visible = pcall(frame.IsVisible, frame)
  return ok and visible == true
end

--- module.<fnName>(...) is exactly true, read under pcall. A missing module or function counts as false.
local function ModuleSays(module, fnName, ...)
  if type(module) ~= "table" or not IsFunction(module[fnName]) then return false end
  local ok, answer = pcall(module[fnName], ...)
  return ok and answer == true
end

--- Whether module.<fnName>() reports something blocking: a missing module or function counts as not
--  blocking, a read that raises as blocking (the shortcuts stay off).
local function ModuleBlocks(module, fnName)
  if type(module) ~= "table" or not IsFunction(module[fnName]) then return false end
  local ok, answer = pcall(module[fnName])
  return not ok or answer == true
end

-- Other modules are looked up through ns at call time.
local function IsGamepadStyle() return ModuleSays(ns.ControllerUI, "IsGamepadStyle") end
local function IsFocused() return ModuleSays(ns.TabSwitch, "IsControllerFocused", TABSWITCH_KEY) end
local function PickerOpen() return ModuleBlocks(ns.QuantityPicker, "IsOpen") end
local function EditorShown() return ModuleBlocks(ns.RingEditor, "IsShown") end

--- Whether one of Blizzard's AH popups or the multisell progress frame is shown. Read only. A
--  missing or failing read counts as shown (the shortcuts stay off).
local function PopupShown()
  local names, visible = AUCTION_HOUSE_STATIC_POPUPS, StaticPopup_Visible
  if type(names) ~= "table" or not IsFunction(visible) then return true end
  for _, name in ipairs(names) do
    if type(name) == "string" then
      local ok, shown = pcall(visible, name)
      if not ok or shown then return true end
    end
  end
  local multisell = AuctionHouseMultisellProgressFrame
  if not HasMethods(multisell, "IsShown") then return true end
  local ok, shown = pcall(multisell.IsShown, multisell)
  return not ok or shown == true
end

--- Something that takes the keys or the window is up (the popup reads run last).
local function Blocked()
  return IsVisibleFrame(buyDialog) or PickerOpen() or EditorShown() or PopupShown()
end

--- Whether the shortcuts should be live now. Stops at the first condition that fails.
local function IsLiveNow()
  if status ~= "done" or not AHSearchShortcuts.IsEnabled() or not IsGamepadStyle() then return false end
  if InCombat() or not IsVisibleFrame(searchBar) or not IsFocused() then return false end
  return not Blocked()
end

--- Blizzard's controller cursor button, or nil (no StickScroll, no cursor, or an unreadable one).
local function CursorButton()
  local stickScroll = ns.StickScroll
  if type(stickScroll) ~= "table" or not IsFunction(stickScroll.CurrentButton) then return nil end
  local ok, button = pcall(stickScroll.CurrentButton)
  if ok then return button end
  return nil
end

--- True when the Combat addon restriction (the check SecureHelper's validator makes) is exactly true.
--  False when the API or the enum value is missing. May raise; the caller pcalls.
local function ReadCombatRestriction()
  local api = C_RestrictedActions
  local types = type(Enum) == "table" and Enum.AddOnRestrictionType
  local combatType = type(types) == "table" and types.Combat
  if type(api) ~= "table" or not IsFunction(api.IsAddOnRestrictionActive) or combatType == nil
    or combatType == false then
    return false
  end
  return api.IsAddOnRestrictionActive(combatType) == true
end

--- No cursor call may be made now: combat, lockdown, the Combat restriction, or a restriction read
--  that raised (skipping is always safe).
local function CursorBlocked()
  if InCombat() then return true end
  local ok, active = pcall(ReadCombatRestriction)
  return not ok or active == true
end

---------------------------------------------------------------------------
-- The three cursor moves (each run under pcall, out of combat only)
---------------------------------------------------------------------------
local function TargetSearchBox(ah, bar)
  SmartNavigation:SetTargetButtonForFrame(ah, bar.SearchBox)
end

local function TargetFilter(ah, bar)
  SmartNavigation:SetTargetButtonForFrame(ah, bar.FilterButton)
end

local function ClearTarget(ah)
  SmartNavigation:SetTargetButtonForFrame(ah, nil)
end

local function FocusSearchBox(bar)
  bar.SearchBox:SetFocus()
end

---------------------------------------------------------------------------
-- Bindings, icons and the poll
---------------------------------------------------------------------------
--- Whether both keys still run our buttons. Other UI sets the same keys on its own owner and the
--  last one set wins. Without GetBindingAction, assume yes (they're re-set on events).
local function OwnsKeys()
  local getAction = GetBindingAction
  if not IsFunction(getAction) then return true end
  return getAction(SELECT_KEY, true) == SELECT_ACTION and getAction(START_KEY, true) == START_ACTION
end

local function SetKeys()
  ClearOverrideBindings(bindingOwner)
  SetOverrideBindingClick(bindingOwner, true, SELECT_KEY, SELECT_NAME, "LeftButton")
  SetOverrideBindingClick(bindingOwner, true, START_KEY, START_NAME, "LeftButton")
end

--- Binds both keys: on every event-driven evaluate and when they weren't bound, and from the poll
--  only when another owner took one.
local function Bind(fromPoll)
  if not bound or not fromPoll or not OwnsKeys() then SetKeys() end
  bound = true
end

local function Unbind()
  if bound then ClearOverrideBindings(bindingOwner) end
  bound = false
end

local function HideIcons()
  if selectIcon then selectIcon:Hide() end
  if startIcon then startIcon:Hide() end
end

--- Shows or hides one icon. Its look is refreshed on event-driven evaluates (a controller change
--  shows) and whenever it comes back from hidden.
local function ShowIcon(icon, shown, fromPoll)
  if shown and (not fromPoll or not icon:IsShown()) then ns.ControllerUI.SetIconLook(icon, true) end
  icon:SetShown(shown)
end

--- Both icons while live, each hidden while the cursor is already on its control.
local function UpdateIcons(fromPoll)
  local cursor = CursorButton()
  ShowIcon(selectIcon, cursor ~= searchBox, fromPoll)
  ShowIcon(startIcon, cursor ~= filterButton, fromPoll)
end

local sincePoll = 0
local function Poll(_, elapsed)
  sincePoll = sincePoll + (type(elapsed) == "number" and elapsed or 0)
  if sincePoll < POLL_INTERVAL then return end
  sincePoll = 0
  Evaluate(true)
end

local function SetPolling(on)
  if on == polling then return end
  polling = on
  sincePoll = 0
  pollFrame:SetScript("OnUpdate", on and Poll or nil)
end

--- The only function that binds, unbinds, shows or hides. In combat it only hides the icons and stops
--  the poll (bindings are left to PLAYER_REGEN_DISABLED, before lockdown). Out of combat: live -> both
--  keys bound and the icons shown (see UpdateIcons); otherwise unbound and hidden. The poll runs while
--  the search bar is visible and the setting is on.
Evaluate = function(fromPoll)
  if status ~= "done" then return end
  if InCombat() then
    HideIcons()
    SetPolling(false)
    return
  end
  if IsLiveNow() then
    Bind(fromPoll)
    UpdateIcons(fromPoll)
  else
    Unbind()
    HideIcons()
  end
  SetPolling(AHSearchShortcuts.IsEnabled() and IsVisibleFrame(searchBar))
end

local function OnChange()
  Evaluate()
end

---------------------------------------------------------------------------
-- The presses (insecure; out of combat only)
---------------------------------------------------------------------------
--- Whether a press may act now: set up, out of combat, live (read now) and no cursor call blocked.
local function MayAct()
  return status == "done" and not InCombat() and IsLiveNow() and not CursorBlocked()
end

--- Select: the cursor to the search box, then keyboard focus to it. Nothing if it's already there.
local function OnSelectClick()
  if not MayAct() then return end
  local ah, bar = auctionHouse, searchBar
  if CursorButton() == bar.SearchBox then return end
  pcall(TargetSearchBox, ah, bar)
  pcall(ClearTarget, ah)
  pcall(FocusSearchBox, bar)
end

--- Start: the cursor to the Filter button (the player opens the menu with A). Nothing if it's already
--  there.
local function OnStartClick()
  if not MayAct() then return end
  local ah, bar = auctionHouse, searchBar
  if CursorButton() == bar.FilterButton then return end
  pcall(TargetFilter, ah, bar)
  pcall(ClearTarget, ah)
end

--- Called after the setting changed (the value is already saved). Out of combat the bindings and icons
--  follow at once; in combat, off only hides the icons and PLAYER_REGEN_ENABLED catches up. Safe
--  before setup.
function AHSearchShortcuts.SettingsChanged()
  if status ~= "done" then return end
  if InCombat() then
    if not AHSearchShortcuts.IsEnabled() then HideIcons() end
    return
  end
  Evaluate()
end

--- nil (not tried yet), "done" or "skipped".
function AHSearchShortcuts.GetStatus() return status end

--- Whether the bindings are meant to be set now.
function AHSearchShortcuts.IsLive() return bound end

--- Test helpers.
function AHSearchShortcuts.GetIcons() return selectIcon, startIcon end
function AHSearchShortcuts.GetOwner() return bindingOwner end

---------------------------------------------------------------------------
-- Setup (once, out of combat)
---------------------------------------------------------------------------
--- One plain insecure 1x1 press button, acting on the key's press.
local function NewPressButton(name, onClick)
  local button = CreateFrame("Button", name, bindingOwner)
  button:SetSize(1, 1)
  button:SetAlpha(0)
  button:EnableMouse(false)
  button:RegisterForClicks("AnyDown")
  button:SetScript("OnClick", onClick)
  return button
end

local function NewIcon(name, key, fallbackText)
  local icon = ns.ControllerUI.NewKeyIcon(name, searchBar, key, fallbackText, ICON_SIZE)
  icon:EnableMouse(false)
  icon:Hide()
  return icon
end

--- Everything Blizzard-side this file needs, checked before anything is created or hooked. Returns
--  the AH frame, its search bar and Buy dialog, or nil. May raise.
local function ResolveSetup()
  if not (IsFunction(SetOverrideBindingClick) and IsFunction(ClearOverrideBindings) and IsFunction(CreateFrame)) then
    return nil
  end
  local controllerUI = ns.ControllerUI
  if not HasMethods(controllerUI, "NewKeyIcon", "SetIconLook") then return nil end
  local ah = _G[AH_FRAME_NAME]
  if type(ah) ~= "table" then return nil end
  local bar = ah.SearchBar
  if not HasMethods(bar, "IsVisible", "HookScript") then return nil end
  if not HasMethods(bar.SearchBox, "SetFocus", "IsVisible") or not HasMethods(bar.FilterButton, "IsVisible") then
    return nil
  end
  local dialog = ah.BuyDialog
  if not HasMethods(dialog, "IsVisible", "HookScript") then return nil end
  return ah, bar, dialog
end

--- Returns true when set up, false when something Blizzard-side is missing. May raise; the caller
--  treats that as missing too. Frames are created before any hook is installed.
local function SetUp()
  local ah, bar, dialog = ResolveSetup()
  if not ah then return false end
  auctionHouse, searchBar, buyDialog = ah, bar, dialog
  searchBox, filterButton = bar.SearchBox, bar.FilterButton
  bindingOwner = CreateFrame("Frame")
  bindingOwner:EnableMouse(false)
  pollFrame = CreateFrame("Frame")
  NewPressButton(SELECT_NAME, OnSelectClick)
  NewPressButton(START_NAME, OnStartClick)
  selectIcon = NewIcon(SELECT_ICON_NAME, SELECT_KEY, "Select")
  selectIcon:SetPoint("LEFT", searchBox, "RIGHT", SELECT_ICON_X, 0)
  startIcon = NewIcon(START_ICON_NAME, START_KEY, "Start")
  startIcon:SetPoint("RIGHT", filterButton, "LEFT", START_ICON_X, 0)
  -- Post-hooks only: each just re-evaluates; the originals run first and untouched.
  bar:HookScript("OnShow", OnChange)
  bar:HookScript("OnHide", OnChange)
  dialog:HookScript("OnShow", OnChange)
  dialog:HookScript("OnHide", OnChange)
  return true
end

local function RegisterListeners()
  ns.RegisterEvent("GAME_PAD_ACTIVE_CHANGED", OnChange)
  pcall(ns.RegisterEvent, "INPUT_DEVICE_INTERFACE_TRANSITION", OnChange)
  local registry = EventRegistry
  local register = type(registry) == "table" and registry.RegisterCallback
  if IsFunction(register) then
    pcall(register, registry, FOCUS_EVENT, OnChange, callbackOwner)
  end
end

local function Forget()
  HideIcons()
  auctionHouse, searchBar, searchBox, filterButton, buyDialog = nil, nil, nil, nil, nil
end

local function TrySetup()
  if status then return end
  if InCombat() then
    pending = true
    return
  end
  pending = false
  local ok, result = pcall(SetUp)
  if not (ok and result) then
    status = "skipped"
    Forget()
    return
  end
  status = "done"
  RegisterListeners()
  Evaluate()
end

local function IsAddOnLoaded(name)
  local api = C_AddOns
  if type(api) ~= "table" or not IsFunction(api.IsAddOnLoaded) then return false end
  return api.IsAddOnLoaded(name) and true or false
end

---------------------------------------------------------------------------
-- Events
---------------------------------------------------------------------------
ns.OnInitialize(function()
  if status == nil and IsAddOnLoaded(BLIZZARD_ADDON) then TrySetup() end
end)

ns.RegisterEvent("ADDON_LOADED", function(name)
  if name == BLIZZARD_ADDON and status == nil then TrySetup() end
end)

-- Protected calls are still allowed in this handler: clear the bindings before lockdown starts. If
-- lockdown has already started, they stay until PLAYER_REGEN_ENABLED, and the presses do nothing in
-- combat (MayAct). The icons are unprotected, so they hide either way.
ns.RegisterEvent("PLAYER_REGEN_DISABLED", function()
  combat = true
  if status ~= "done" then return end
  HideIcons()
  SetPolling(false)
  if InCombatLockdown() then return end
  Unbind()
end)

ns.RegisterEvent("PLAYER_REGEN_ENABLED", function()
  combat = false
  if InCombatLockdown() then return end
  if pending then TrySetup() end
  Evaluate()
end)
