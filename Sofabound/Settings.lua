-- The "Sofabound" page in Blizzard's Options window, AddOns tab (spec 005), and
-- `/sofabound settings`. Holds the bumper, buy confirmation (spec 006), Auction House quantity picker
-- (spec 020), right-stick scrolling (spec 021, a master with one switch per window since spec 022) and
-- controller item ring (spec 008) switches, the "Ring style" dropdown (spec 023), and the "Edit rings"
-- button that opens the ring editor (spec 011).
--
-- Rules for this file (taint in Blizzard's Options window):
--  * Uses only Blizzard's public Settings API. Registers only Sofabound's own category and
--    settings; never touches the game menu, other categories or Blizzard's own settings. The one
--    contact with the Options window itself is the "Edit rings" button (spec 011, user decision):
--    out of combat it hides the shown Options window with HideUIPanel(SettingsPanel) before opening
--    the editor. Blizzard's own close code (which flushes the panel and saves key bindings) then
--    runs inside Sofabound's call; the in-game test plan checks that for taint. This file is the
--    only one that names that window.
--  * Settings API globals are read at call time. Anything missing skips the page quietly, and
--    bumper switching keeps following the saved values (spec 005 AC11).
--  * RegisterAddOnSetting runs inside a secure attribute handler in the client, and a failed call
--    may hand back the previous call's result instead of raising, so pcall alone isn't enough.
--    Every argument is checked first (no function values; a table to bind to; a unique,
--    SOFABOUND_-prefixed variable; an explicit boolean type, or string for the ring style), and
--    each returned setting must report the variable that was asked for. Any problem leaves the
--    page unregistered. The exceptions, which leave out only their own row, are listed below for
--    "Ring style" and "Edit rings".
--  * RegisterAddOnCategory is called last, so the page never shows half built.
--  * Blizzard's Options code calls the "modifiable" predicates (IsMasterOn, IsStickMasterOn), the
--    value-changed callbacks (OnChanged, OnBuyConfirmChanged, OnQuantityPickerChanged,
--    OnStickScrollChanged for the stick master and every window child, OnRingsChanged,
--    OnStyleChanged) and the "Edit rings" button's click (OnEditRings: refuses in combat; with
--    unapplied Options changes it asks the player to apply or cancel them and opens nothing, since
--    hiding would drop them; else hides the Options window and calls RingEditor.Open(), which does
--    its own off/unavailable checks). The predicates only read.
--    OnChanged only calls TabSwitch.SettingsChanged(), OnBuyConfirmChanged only calls
--    AHBuyConfirm.SettingsChanged(), OnQuantityPickerChanged only calls
--    AHQuantityPicker.SettingsChanged(), OnStickScrollChanged only calls
--    StickScroll.SettingsChanged(), OnRingsChanged only calls Rings.SettingsChanged() and
--    OnStyleChanged only calls Rings.StyleChanged(); all handle combat (they apply nothing
--    protected in combat and PLAYER_REGEN_ENABLED catches up). Blizzard also runs a setting's
--    callback when the same value is picked again.
--  * Blizzard's dropdown row also calls GetStyleOptions, whenever it builds its menu (such as when
--    the row is set up and after each change) or its tooltip. It only builds a new list.
--  * The bumper settings are bound to SofaboundDB.tabSwitch (key "enabled") and its windows table
--    (one key per window). The "Auction House buy confirmation" setting (spec 006) is bound to
--    SofaboundDB.ahBuyConfirm (key "enabled"); it has no parent, so the bumper master doesn't
--    grey it. If the AHBuyConfirm module isn't there, that checkbox is left out and the bumper
--    checkboxes still register. The "Auction House quantity picker" setting (spec 020) sits right
--    after it, bound to SofaboundDB.ahQuantityPicker (key "enabled"), also with no parent (neither
--    the bumper master nor the buy confirmation greys it); without the AHQuantityPicker module it's
--    left out the same way. The right-stick scrolling group (spec 022) sits right after that: the master
--    "Right-stick scrolling" bound to SofaboundDB.stickScroll (key "enabled"), with no parent (the
--    bumper master doesn't grey it), then one child per StickScroll window in registration order,
--    named by the entry's displayName, bound to SofaboundDB.stickScroll.windows (key = window key)
--    and greyed while the stick master is off (SetParentInitializer with IsStickMasterOn). Without
--    the StickScroll module the group is left out the same way. The "Controller item rings" setting
--    (spec 008) is bound to SofaboundDB.rings (key "enabled"), also with no parent; without the Rings
--    module it's left out the same way. Blizzard reads and writes these tables directly, so they're never replaced.
--  * The "Ring style" dropdown (spec 023) sits right after the rings checkbox, bound to the same
--    SofaboundDB.rings table (key "style", "ring" or "flyout"; RingData cleans a bad value before
--    this file runs). It has no parent, so turning rings off doesn't grey it. CanAddStyle checks
--    its APIs, builds the options once and checks Rings.StyleChanged before the setting is
--    registered; if any of that fails, only this row is left out. The row is also left out if
--    CreateDropdown raises: adding the row to the layout is its last step, so the layout is
--    unchanged. If it returns the wrong control, it may already have added that to the layout, so
--    the page isn't registered.
--  * The "Edit rings" button (CreateSettingsButtonInitializer, spec 011) sits right after those ring
--    rows. It's added only when the Rings and RingEditor modules and that function exist, and
--    only when it builds without raising; otherwise it's left out and the page still registers.
--    addSearchTags is passed as an explicit false (Blizzard asserts it's non-nil).
local _, ns = ...

local ipairs, pcall, type = ipairs, pcall, type
local InCombatLockdown = InCombatLockdown

local CATEGORY_NAME = "Sofabound"
local SECTION_NAME = "QoL"
local MASTER_VARIABLE = "SOFABOUND_TABSWITCH_ENABLED"
local MASTER_NAME = "Controller bumper tab switching"
local MASTER_TOOLTIP = "LB/RB switch tabs in supported windows while using a controller."
local WINDOW_VARIABLE_PREFIX = "SOFABOUND_TABSWITCH_WINDOW_"
local BUY_CONFIRM_VARIABLE = "SOFABOUND_AHBUYCONFIRM_ENABLED"
local BUY_CONFIRM_NAME = "Auction House buy confirmation"
local BUY_CONFIRM_TOOLTIP = "A buys and B cancels in the Auction House Buy dialog while using a controller."
local QUANTITY_VARIABLE = "SOFABOUND_AHQUANTITYPICKER_ENABLED"
local QUANTITY_NAME = "Auction House quantity picker"
local QUANTITY_TOOLTIP =
  "While using a controller, X on a commodity's buy panel opens a number picker to set how many to buy."
local STICK_VARIABLE = "SOFABOUND_STICKSCROLL_ENABLED"
local STICK_NAME = "Right-stick scrolling"
local STICK_TOOLTIP = "While using a controller, the right stick scrolls the list under the cursor (or the main "
  .. "list) in supported windows."
local STICK_WINDOW_VARIABLE_PREFIX = "SOFABOUND_STICKSCROLL_WINDOW_"
local RINGS_VARIABLE = "SOFABOUND_RINGS_ENABLED"
local RINGS_NAME = "Controller item rings"
local RINGS_TOOLTIP = "Tap an SB Ring macro on an action bar to open that ring."
local STYLE_VARIABLE = "SOFABOUND_RINGS_STYLE"
local STYLE_NAME = "Ring style"
local STYLE_TOOLTIP = "How rings open unless a ring has its own style. Ring: a large ring in the middle of "
  .. "the screen. Flyout: icons around the ring's action bar button."
local STYLE_ORDER = { "ring", "flyout" } -- the dropdown's options, in order
local EDIT_RINGS_NAME = "Ring editor"
local EDIT_RINGS_BUTTON = "Edit rings"
local UNAPPLIED_TEXT = "Apply or cancel your Options changes first."
local EDIT_RINGS_TOOLTIP = "Open the ring editor: add rings, fill their slots and place them on your action bars."
local VARIABLE_PATTERN = "^SOFABOUND_[%w_]+$"
local BOOLEAN = "boolean"
local STRING = "string"
local DEFAULT_ON = true -- Settings.Default.True

local category = nil   -- set only once the page is fully registered
local attempted = false

--- The "modifiable" predicate for the per-window checkboxes. Blizzard calls it from its Options
--  code: it must only read.
local function IsMasterOn()
  return ns.TabSwitch.IsEnabled()
end

--- The "modifiable" predicate for the per-window stick scrolling checkboxes (spec 022). Blizzard
--  calls it from its Options code: it only reads.
local function IsStickMasterOn()
  local db = ns.db
  local settings = type(db) == "table" and db.stickScroll
  return type(settings) ~= "table" or settings.enabled ~= false
end

--- Value-changed callback for the bumper settings. The value is already saved when this runs.
local function OnChanged()
  ns.TabSwitch.SettingsChanged()
end

--- Value-changed callback for the buy confirmation setting. The value is already saved.
local function OnBuyConfirmChanged()
  ns.AHBuyConfirm.SettingsChanged()
end

--- Value-changed callback for the Auction House quantity picker setting. The value is already saved.
local function OnQuantityPickerChanged()
  ns.AHQuantityPicker.SettingsChanged()
end

--- Value-changed callback for the right-stick scrolling settings (master and windows). Already saved.
local function OnStickScrollChanged()
  ns.StickScroll.SettingsChanged()
end

--- Value-changed callback for the controller item rings setting. The value is already saved.
local function OnRingsChanged()
  ns.Rings.SettingsChanged()
end

--- Value-changed callback for the "Ring style" setting. The value is already saved.
local function OnStyleChanged()
  ns.Rings.StyleChanged()
end

--- The "Ring style" dropdown's options callback. Blizzard calls it from its Options code: it only
--  builds and returns a new list.
local function GetStyleOptions()
  local container = Settings.CreateControlTextContainer()
  for _, style in ipairs(STYLE_ORDER) do
    container:Add(style, ns.RingData.STYLE_NAMES[style])
  end
  return container:GetData()
end

--- Click handler of the "Edit rings" button (Blizzard calls it from its Options window).
local function OnEditRings()
  if InCombatLockdown() then
    ns.Print(ns.Rings.COMBAT_TEXT)
    return
  end
  local panel = SettingsPanel
  if type(panel) == "table" and type(HideUIPanel) == "function" and type(panel.IsShown) == "function"
    and panel:IsShown() then
    -- Blizzard's own Close asks about unapplied changes; hiding the panel would drop them silently.
    if type(panel.HasUnappliedSettings) == "function" and panel:HasUnappliedSettings() then
      ns.Print(UNAPPLIED_TEXT)
      return
    end
    HideUIPanel(panel)
  end
  ns.RingEditor.Open()
end

---------------------------------------------------------------------------
-- Registration
---------------------------------------------------------------------------
local function IsFunction(value) return type(value) == "function" end

--- The Settings API table when every function the page needs exists, else nil.
local function GetSettingsAPI()
  local api = Settings
  if type(api) ~= "table" then return nil end
  if not (IsFunction(api.RegisterVerticalLayoutCategory) and IsFunction(api.RegisterAddOnCategory)
    and IsFunction(api.RegisterAddOnSetting) and IsFunction(api.CreateCheckbox)) then
    return nil
  end
  if not IsFunction(CreateSettingsListSectionHeaderInitializer) then return nil end
  if type(api.VarType) ~= "table" or api.VarType.Boolean ~= BOOLEAN then return nil end
  return api
end

--- The saved tables the settings bind to, or nil when they aren't usable.
local function GetSavedTables()
  local db = ns.db
  local tabSwitch = type(db) == "table" and db.tabSwitch
  if type(tabSwitch) ~= "table" or type(tabSwitch.windows) ~= "table" then return nil end
  return tabSwitch, tabSwitch.windows
end

--- True when the buy confirmation module is loaded (spec 006). Without it, its checkbox is left
--  out and the rest of the page still registers.
local function HasBuyConfirm()
  local module = ns.AHBuyConfirm
  return type(module) == "table" and IsFunction(module.SettingsChanged)
end

--- The saved table the buy confirmation setting binds to, or nil when it isn't usable.
local function GetBuyConfirmTable()
  local db = ns.db
  local tbl = type(db) == "table" and db.ahBuyConfirm
  if type(tbl) ~= "table" then return nil end
  return tbl
end

--- True when the quantity picker module is loaded (spec 020). Without it, its checkbox is left out
--  and the rest of the page still registers.
local function HasQuantityPicker()
  local module = ns.AHQuantityPicker
  return type(module) == "table" and IsFunction(module.SettingsChanged)
end

--- The saved table the quantity picker setting binds to, or nil when it isn't usable.
local function GetQuantityPickerTable()
  local db = ns.db
  local tbl = type(db) == "table" and db.ahQuantityPicker
  if type(tbl) ~= "table" then return nil end
  return tbl
end

--- True when the stick scrolling module is loaded (spec 021). Without it, its group is left out
--  and the rest of the page still registers.
local function HasStickScroll()
  local module = ns.StickScroll
  return type(module) == "table" and IsFunction(module.SettingsChanged) and IsFunction(module.GetWindows)
end

--- The saved tables the stick scrolling group binds to (spec 022), or nil when they aren't usable.
local function GetStickScrollTables()
  local db = ns.db
  local tbl = type(db) == "table" and db.stickScroll
  if type(tbl) ~= "table" or type(tbl.windows) ~= "table" then return nil end
  return tbl, tbl.windows
end

--- True when the ring registry is loaded (spec 008). Without it, its checkbox is left out and the
--  rest of the page still registers.
local function HasRings()
  local module = ns.Rings
  return type(module) == "table" and IsFunction(module.SettingsChanged)
end

--- True when the "Edit rings" button can be built: the ring editor is loaded and the client has
--  the button initializer (spec 011).
local function HasEditRings()
  local editor = ns.RingEditor
  return HasRings() and type(editor) == "table" and IsFunction(editor.Open)
    and IsFunction(CreateSettingsButtonInitializer)
end

--- Adds the "Edit rings" button to `layout`; a failure leaves it out and the page goes on.
local function AddEditRingsButton(layout)
  local ok, init = pcall(CreateSettingsButtonInitializer, EDIT_RINGS_NAME, EDIT_RINGS_BUTTON, OnEditRings,
    EDIT_RINGS_TOOLTIP, false)
  if ok and type(init) == "table" then
    layout:AddInitializer(init)
  end
end

--- The saved table the rings setting binds to, or nil when it isn't usable.
local function GetRingsTable()
  local db = ns.db
  local tbl = type(db) == "table" and db.rings
  if type(tbl) ~= "table" then return nil end
  return tbl
end

--- Raises unless a setting's arguments are usable and its variable is new.
local function CheckArguments(used, variable, key, tbl, name)
  if type(variable) ~= "string" or not variable:match(VARIABLE_PATTERN) or used[variable] then
    error("bad or duplicate variable")
  end
  if type(key) ~= "string" or type(tbl) ~= "table" or type(name) ~= "string" or name == "" then
    error("bad setting arguments")
  end
end

--- Raises unless `setting` is the one just asked for (see the header).
local function CheckSetting(setting, variable)
  if type(setting) ~= "table" or not IsFunction(setting.GetVariable) or setting:GetVariable() ~= variable
    or not IsFunction(setting.SetValueChangedCallback) then
    error("setting not registered")
  end
end

--- Registers one boolean add-on setting after checking every argument; raises on any problem
--  (the caller's pcall turns that into "no page").
local function RegisterBoolean(api, cat, used, variable, key, tbl, name)
  CheckArguments(used, variable, key, tbl, name)
  local current = tbl[key]
  if current ~= nil and type(current) ~= BOOLEAN then error("saved value isn't a boolean") end
  used[variable] = true
  local setting = api.RegisterAddOnSetting(cat, variable, key, tbl, api.VarType.Boolean, name, DEFAULT_ON)
  CheckSetting(setting, variable)
  return setting
end

--- True when `options` is what GetStyleOptions should build.
local function IsStyleOptions(options)
  if type(options) ~= "table" or #options ~= #STYLE_ORDER then return false end
  for i, style in ipairs(STYLE_ORDER) do
    local option = options[i]
    if type(option) ~= "table" or option.value ~= style or type(option.label) ~= "string" then return false end
  end
  return true
end

--- True when the "Ring style" dropdown can be added. Runs before its setting is registered, so
--  a false leaves out only that row (spec 023). Needs the Rings module (HasRings).
local function CanAddStyle(api)
  if not (IsFunction(ns.Rings.StyleChanged) and IsFunction(api.CreateDropdown)
    and IsFunction(api.CreateControlTextContainer) and api.VarType.String == STRING) then
    return false
  end
  local ok, options = pcall(GetStyleOptions)
  return ok and IsStyleOptions(options)
end

--- Registers the "Ring style" setting, bound to `rings`, and adds its dropdown. Returns the
--  setting. If CreateDropdown raises, only the row is left out, and the setting keeps its callback
--  (Blizzard's "Defaults" can still change it). Any other problem raises (no page).
local function AddStyle(api, cat, used, rings)
  CheckArguments(used, STYLE_VARIABLE, "style", rings, STYLE_NAME)
  if not ns.RingData.IsValidStyle(rings.style) then error("saved value isn't a ring style") end
  used[STYLE_VARIABLE] = true
  local setting = api.RegisterAddOnSetting(cat, STYLE_VARIABLE, "style", rings, api.VarType.String, STYLE_NAME,
    ns.RingData.DEFAULT_STYLE)
  CheckSetting(setting, STYLE_VARIABLE)
  local ok, init = pcall(api.CreateDropdown, cat, setting, GetStyleOptions, STYLE_TOOLTIP)
  if ok and (type(init) ~= "table" or not IsFunction(init.GetSetting) or init:GetSetting() ~= setting) then
    error("dropdown not created")
  end
  return setting
end

local function CheckCategory(cat, layout)
  if type(cat) ~= "table" or not IsFunction(cat.GetID) or not IsFunction(cat.GetName)
    or cat:GetName() ~= CATEGORY_NAME then
    error("category not created")
  end
  if type(layout) ~= "table" or not IsFunction(layout.AddInitializer) then error("layout not created") end
end

--- Builds the whole page and returns its category. Raises on any problem.
local function Build(api)
  local tabSwitch, windows = GetSavedTables()
  if not tabSwitch then error("saved tables missing") end
  local buyConfirm = nil
  if HasBuyConfirm() then
    buyConfirm = GetBuyConfirmTable()
    if not buyConfirm then error("saved tables missing") end
  end
  local quantityPicker = nil
  if HasQuantityPicker() then
    quantityPicker = GetQuantityPickerTable()
    if not quantityPicker then error("saved tables missing") end
  end
  local stickScroll, stickWindows = nil, nil
  if HasStickScroll() then
    stickScroll, stickWindows = GetStickScrollTables()
    if not stickScroll then error("saved tables missing") end
  end
  local rings = nil
  if HasRings() then
    rings = GetRingsTable()
    if not rings then error("saved tables missing") end
  end
  local windowList = ns.TabSwitch.GetWindows()

  local cat, layout = api.RegisterVerticalLayoutCategory(CATEGORY_NAME)
  CheckCategory(cat, layout)
  layout:AddInitializer(CreateSettingsListSectionHeaderInitializer(SECTION_NAME))

  local used, settings = {}, {}
  local master = RegisterBoolean(api, cat, used, MASTER_VARIABLE, "enabled", tabSwitch, MASTER_NAME)
  settings[1] = master
  local masterInit = api.CreateCheckbox(cat, master, MASTER_TOOLTIP)
  if type(masterInit) ~= "table" then error("checkbox not created") end

  for _, window in ipairs(windowList) do
    local setting = RegisterBoolean(api, cat, used, WINDOW_VARIABLE_PREFIX .. window.key, window.key, windows,
      window.displayName)
    settings[#settings + 1] = setting
    local init = api.CreateCheckbox(cat, setting)
    if type(init) ~= "table" or not IsFunction(init.SetParentInitializer) then error("checkbox not created") end
    init:SetParentInitializer(masterInit, IsMasterOn)
  end

  -- Independent of the bumper master: no parent initializer, so it's never greyed by it.
  local buyConfirmSetting = nil
  if buyConfirm then
    buyConfirmSetting = RegisterBoolean(api, cat, used, BUY_CONFIRM_VARIABLE, "enabled", buyConfirm,
      BUY_CONFIRM_NAME)
    local init = api.CreateCheckbox(cat, buyConfirmSetting, BUY_CONFIRM_TOOLTIP)
    if type(init) ~= "table" then error("checkbox not created") end
  end

  -- Independent of the bumper master and the buy confirmation (no parent initializer).
  local quantitySetting = nil
  if quantityPicker then
    quantitySetting = RegisterBoolean(api, cat, used, QUANTITY_VARIABLE, "enabled", quantityPicker, QUANTITY_NAME)
    local init = api.CreateCheckbox(cat, quantitySetting, QUANTITY_TOOLTIP)
    if type(init) ~= "table" then error("checkbox not created") end
  end

  -- The stick master is independent of the other switches (no parent initializer); its window
  -- children follow it.
  local stickSettings = {}
  if stickScroll then
    local stickMaster = RegisterBoolean(api, cat, used, STICK_VARIABLE, "enabled", stickScroll, STICK_NAME)
    stickSettings[1] = stickMaster
    local stickMasterInit = api.CreateCheckbox(cat, stickMaster, STICK_TOOLTIP)
    if type(stickMasterInit) ~= "table" then error("checkbox not created") end
    for _, window in ipairs(ns.StickScroll.GetWindows()) do
      local setting = RegisterBoolean(api, cat, used, STICK_WINDOW_VARIABLE_PREFIX .. window.key, window.key,
        stickWindows, window.displayName)
      stickSettings[#stickSettings + 1] = setting
      local init = api.CreateCheckbox(cat, setting)
      if type(init) ~= "table" or not IsFunction(init.SetParentInitializer) then error("checkbox not created") end
      init:SetParentInitializer(stickMasterInit, IsStickMasterOn)
    end
  end

  -- Both ring settings are also independent of the bumper master, and "Ring style" of the rings
  -- checkbox (no parent initializers).
  local ringsSetting, styleSetting = nil, nil
  if rings then
    ringsSetting = RegisterBoolean(api, cat, used, RINGS_VARIABLE, "enabled", rings, RINGS_NAME)
    local init = api.CreateCheckbox(cat, ringsSetting, RINGS_TOOLTIP)
    if type(init) ~= "table" then error("checkbox not created") end
    if CanAddStyle(api) then styleSetting = AddStyle(api, cat, used, rings) end
    if HasEditRings() then AddEditRingsButton(layout) end
  end

  -- Callbacks only once everything is registered.
  for _, setting in ipairs(settings) do
    setting:SetValueChangedCallback(OnChanged)
  end
  if buyConfirmSetting then
    buyConfirmSetting:SetValueChangedCallback(OnBuyConfirmChanged)
  end
  if quantitySetting then
    quantitySetting:SetValueChangedCallback(OnQuantityPickerChanged)
  end
  for _, setting in ipairs(stickSettings) do
    setting:SetValueChangedCallback(OnStickScrollChanged)
  end
  if ringsSetting then
    ringsSetting:SetValueChangedCallback(OnRingsChanged)
  end
  if styleSetting then
    styleSetting:SetValueChangedCallback(OnStyleChanged)
  end
  api.RegisterAddOnCategory(cat)
  return cat
end

local function Register()
  if attempted then return end
  attempted = true
  local api = GetSettingsAPI()
  if not api then return end
  local ok, result = pcall(Build, api)
  if ok then category = result end
end

ns.OnInitialize(function()
  Register()
  -- Applies the saved values to anything set up during initialization (idempotent; does
  -- nothing in combat, where PLAYER_REGEN_ENABLED catches up).
  ns.TabSwitch.SettingsChanged()
end)

---------------------------------------------------------------------------
-- /sofabound settings
---------------------------------------------------------------------------
local function OpenSettings()
  local api = Settings
  if not category or type(api) ~= "table" or not IsFunction(api.OpenToCategory) then
    ns.Print("The settings page isn't available on this client.")
    return
  end
  -- Blizzard's open function is marked restricted with no detail; a block couldn't be caught,
  -- so nothing is opened in combat (spec 005, user decision).
  if InCombatLockdown() then
    ns.Print("Settings can be opened after combat.")
    return
  end
  api.OpenToCategory(category:GetID())
end

ns.RegisterSlashCommand("settings", OpenSettings, "Open the Sofabound settings page")
