-- The "Couchcraft Settings" page in Blizzard's Options window, AddOns tab (spec 005), and
-- `/couchcraft settings`.
--
-- Rules for this file (taint in Blizzard's Options window):
--  * Uses only Blizzard's public Settings API. Registers only Couchcraft's own category and
--    settings; never touches the game menu, the Options window's frames, other categories or
--    Blizzard's own settings.
--  * Settings API globals are read at call time. Anything missing skips the page quietly, and
--    bumper switching keeps following the saved values (spec 005 AC11).
--  * RegisterAddOnSetting runs inside a secure attribute handler in the client, and a failed call
--    may hand back the previous call's result instead of raising, so pcall alone isn't enough.
--    Every argument is checked first (no function values; a table to bind to; a unique,
--    COUCHCRAFT_-prefixed variable; an explicit boolean type), and each returned setting must
--    report the variable that was asked for. Any problem leaves the page unregistered.
--  * RegisterAddOnCategory is called last, so the page never shows half built.
--  * Blizzard's Options code calls the "modifiable" predicate (IsMasterOn) and the value-changed
--    callback (OnChanged). The predicate only reads; the callback only calls
--    TabSwitch.SettingsChanged(), which handles combat (it does nothing in combat and
--    PLAYER_REGEN_ENABLED catches up).
--  * The settings are bound to CouchcraftDB.tabSwitch (key "enabled") and its windows table (one
--    key per window). Blizzard reads and writes those tables directly, so they're never replaced.
local _, ns = ...

local ipairs, pcall, type = ipairs, pcall, type
local InCombatLockdown = InCombatLockdown

local CATEGORY_NAME = "Couchcraft Settings"
local SECTION_NAME = "QoL"
local MASTER_VARIABLE = "COUCHCRAFT_TABSWITCH_ENABLED"
local MASTER_NAME = "Controller bumper tab switching"
local MASTER_TOOLTIP = "LB/RB switch tabs in supported windows while using a controller."
local WINDOW_VARIABLE_PREFIX = "COUCHCRAFT_TABSWITCH_WINDOW_"
local VARIABLE_PATTERN = "^COUCHCRAFT_[%w_]+$"
local BOOLEAN = "boolean"
local DEFAULT_ON = true -- Settings.Default.True

local category = nil   -- set only once the page is fully registered
local attempted = false

--- The "modifiable" predicate for the per-window checkboxes. Blizzard calls it from its Options
--  code: it must only read.
local function IsMasterOn()
  return ns.TabSwitch.IsEnabled()
end

--- Value-changed callback for every setting. The value is already saved when this runs.
local function OnChanged()
  ns.TabSwitch.SettingsChanged()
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

--- Registers one boolean add-on setting after checking every argument; raises on any problem
--  (the caller's pcall turns that into "no page").
local function RegisterBoolean(api, cat, used, variable, key, tbl, name)
  if type(variable) ~= "string" or not variable:match(VARIABLE_PATTERN) or used[variable] then
    error("bad or duplicate variable")
  end
  if type(key) ~= "string" or type(tbl) ~= "table" or type(name) ~= "string" or name == "" then
    error("bad setting arguments")
  end
  local current = tbl[key]
  if current ~= nil and type(current) ~= BOOLEAN then error("saved value isn't a boolean") end
  used[variable] = true
  local setting = api.RegisterAddOnSetting(cat, variable, key, tbl, api.VarType.Boolean, name, DEFAULT_ON)
  if type(setting) ~= "table" or not IsFunction(setting.GetVariable) or setting:GetVariable() ~= variable
    or not IsFunction(setting.SetValueChangedCallback) then
    error("setting not registered")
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

  for _, setting in ipairs(settings) do
    setting:SetValueChangedCallback(OnChanged)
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
-- /couchcraft settings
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

ns.RegisterSlashCommand("settings", OpenSettings, "Open the Couchcraft Settings page")
