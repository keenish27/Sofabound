-- The "Sofabound" page in Blizzard's Options window, AddOns tab (spec 005), and
-- `/sofabound settings`. Holds the bumper, buy confirmation (spec 006), Auction House quantity picker
-- (spec 020), Auction House search and Filter shortcuts (spec 028), Auction House "Place cursor item on
-- Sell" (spec 029), right-stick scrolling (spec 021, a
-- master with one switch per window since spec 022) and controller item ring (spec 008) switches, the
-- "Open rings as flyouts by default" checkbox (spec 023), the "Use ring entries by flicking the right
-- stick" checkbox (spec 026), and the "Edit rings" button that opens the ring editor (spec 011).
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
--  * RegisterAddOnSetting and RegisterProxySetting run inside a secure attribute handler in the
--    client, and a failed call may hand back the previous call's result instead of raising, so
--    pcall alone isn't enough. Every argument is checked or fixed first (a unique,
--    SOFABOUND_-prefixed variable and an explicit boolean type; for RegisterAddOnSetting also a
--    table to bind to and no function values), and each returned setting must report the variable
--    that was asked for. RegisterProxySetting is meant to take functions: it gets exactly two, the
--    flyout checkbox's getter and setter. Any problem leaves the page unregistered. The
--    exceptions, which leave out only their own row, are listed below for the flyout checkbox and
--    "Edit rings".
--  * No dropdowns: in game (spec 023), opening the list of a Settings dropdown on this page gave
--    blocked-action messages. The exact cause isn't confirmed. The checkbox that replaced it still
--    needs its own in-game check.
--  * RegisterAddOnCategory is called last, so the page never shows half built.
--  * Blizzard's Options code calls the "modifiable" predicates (IsMasterOn, IsStickMasterOn), the
--    value-changed callbacks (OnChanged, OnBuyConfirmChanged, OnQuantityPickerChanged,
--    OnSearchShortcutsChanged, OnSellPlaceChanged, OnStickScrollChanged for the stick master and every
--    window child, OnRingsChanged, OnStyleChanged, OnFlickChanged), the flyout checkbox's GetFlyoutDefault
--    and SetFlyoutDefault (see below) and
--    the "Edit rings" button's click (OnEditRings: refuses in combat; with unapplied Options
--    changes it asks the player to apply or cancel them and opens nothing, since hiding would drop
--    them; else hides the Options window and calls RingEditor.Open(), which does its own
--    off/unavailable checks). The predicates only read.
--    OnChanged only calls TabSwitch.SettingsChanged(), OnBuyConfirmChanged only calls
--    AHBuyConfirm.SettingsChanged(), OnQuantityPickerChanged only calls
--    AHQuantityPicker.SettingsChanged(), OnSearchShortcutsChanged only calls
--    AHSearchShortcuts.SettingsChanged(), OnSellPlaceChanged only calls
--    AHSellPlace.SettingsChanged(), OnStickScrollChanged only calls
--    StickScroll.SettingsChanged(), OnRingsChanged only calls Rings.SettingsChanged(),
--    OnStyleChanged only calls Rings.StyleChanged() and OnFlickChanged only calls
--    RingFlick.SettingsChanged(); all handle combat (they apply nothing
--    protected in combat and PLAYER_REGEN_ENABLED catches up). Blizzard also runs a setting's
--    callback when it's set to the value it already has (such as by "Defaults").
--  * The bumper settings are bound to SofaboundDB.tabSwitch (key "enabled") and its windows table
--    (one key per window). The "Auction House buy confirmation" setting (spec 006) is bound to
--    SofaboundDB.ahBuyConfirm (key "enabled"); it has no parent, so the bumper master doesn't
--    grey it. If the AHBuyConfirm module isn't there, that checkbox is left out and the bumper
--    checkboxes still register. The "Auction House quantity picker" setting (spec 020; spec 027: it
--    covers the buy panel and both sell panels, and its tooltip says so) sits right after it, bound
--    to SofaboundDB.ahQuantityPicker (key "enabled"), also with no parent (neither
--    the bumper master nor the buy confirmation greys it); without the AHQuantityPicker module it's
--    left out the same way. The "Search and Filter shortcuts" setting (spec 028) sits right after the
--    quantity picker, bound to SofaboundDB.ahSearchShortcuts (key "enabled"), also with no parent
--    (nothing greys it); without the AHSearchShortcuts module it's left out the same way. The "Place
--    cursor item on Sell" setting (spec 029) sits right after the search shortcuts, bound to
--    SofaboundDB.ahSellPlace (key "enabled"), also with no parent (nothing greys it); without the
--    AHSellPlace module it's left out the same way. The right-stick scrolling group (spec 022) sits
--    right after that: the master
--    "Right-stick scrolling" bound to SofaboundDB.stickScroll (key "enabled"), with no parent (the
--    bumper master doesn't grey it), then one child per StickScroll window in registration order,
--    named by the entry's displayName, bound to SofaboundDB.stickScroll.windows (key = window key)
--    and greyed while the stick master is off (SetParentInitializer with IsStickMasterOn). Without
--    the StickScroll module the group is left out the same way. The "Controller item rings" setting
--    (spec 008) is bound to SofaboundDB.rings (key "enabled"), also with no parent; without the Rings
--    module it's left out the same way. Blizzard reads and writes these tables directly, so they're never replaced.
--  * The "Open rings as flyouts by default" checkbox (spec 023) sits right after the rings
--    checkbox. It has no parent, so turning rings off doesn't grey it. The saved value is still
--    the string SofaboundDB.rings.style ("ring" or "flyout"; RingData cleans a bad value before
--    this file runs), so this is a proxy setting. Both functions look the table up each time.
--    GetFlyoutDefault only reads: true for "flyout", else false. SetFlyoutDefault writes "flyout"
--    for true and "ring" for false, and does nothing for any other value or without the table.
--    Blizzard reads the value whenever it needs it. On a change it calls the setter (only if the
--    value differs), then OnStyleChanged, so the string is already saved by then. "Defaults" does
--    the same with false. RegisterProxySetting itself calls neither function.
--    CanAddFlyoutDefault checks RegisterProxySetting, Rings.StyleChanged and the saved style
--    before its setting is registered; if one is bad, only this row is left out. After that, any
--    problem means no page, even if RegisterProxySetting or CreateCheckbox raises. The setting
--    may already be registered by then, and without its row the page's "Defaults" button would
--    still change the style with nothing to show it. CreateCheckbox can also hand back the
--    previous call's result and add that to the layout, so its row must hold this setting.
--  * The "Use ring entries by flicking the right stick" checkbox (spec 026) sits right after the
--    flyout checkbox (or the rings checkbox when that row is left out), bound to SofaboundDB itself
--    (key "ringFlick", default on; RingFlick.lua removes a non-boolean before the merge). It has no
--    parent, so turning rings off doesn't grey it. It's added only inside the rings block and only
--    when the RingFlick module and its SettingsChanged exist; otherwise its row is left out and the
--    rest of the page registers. Once added, any problem with it means no page, like the other
--    RegisterBoolean rows.
--  * The "Edit rings" button (CreateSettingsButtonInitializer, spec 011) sits right after the ring
--    checkboxes. It's added only when the Rings and RingEditor modules and that function exist, and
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
local QUANTITY_TOOLTIP = "While using a controller, X on the Auction House buy or sell panel opens a number picker "
  .. "to set how many to buy or post."
local SEARCH_VARIABLE = "SOFABOUND_AHSEARCHSHORTCUTS_ENABLED"
local SEARCH_NAME = "Search and Filter shortcuts"
local SEARCH_TOOLTIP = "With a controller on the Auction House Buy tab, Select jumps to the search box and Start "
  .. "goes to Filter."
local SELL_PLACE_VARIABLE = "SOFABOUND_AHSELLPLACE_ENABLED"
local SELL_PLACE_NAME = "Place cursor item on Sell"
local SELL_PLACE_TOOLTIP = "With a controller on the Auction House Sell tab, an item on your cursor is put up for "
  .. "sale when the Sell tab gets focus, and the cursor moves to the price."
local STICK_VARIABLE = "SOFABOUND_STICKSCROLL_ENABLED"
local STICK_NAME = "Right-stick scrolling"
local STICK_TOOLTIP = "While using a controller, the right stick scrolls the list under the cursor (or the main "
  .. "list) in supported windows."
local STICK_WINDOW_VARIABLE_PREFIX = "SOFABOUND_STICKSCROLL_WINDOW_"
local RINGS_VARIABLE = "SOFABOUND_RINGS_ENABLED"
local RINGS_NAME = "Controller item rings"
local RINGS_TOOLTIP = "Tap an SB Ring macro on an action bar to open that ring."
local FLYOUT_VARIABLE = "SOFABOUND_RINGS_FLYOUT_DEFAULT"
local FLYOUT_NAME = "Open rings as flyouts by default"
local FLYOUT_TOOLTIP = "Rings whose Style is Default open as flyouts: icons around the ring's action bar button. "
  .. "When this is off, they open as a large ring in the middle of the screen. Each ring's Style setting in "
  .. "the ring editor can override this."
local FLICK_VARIABLE = "SOFABOUND_RINGS_FLICK"
local FLICK_KEY = "ringFlick"
local FLICK_NAME = "Use ring entries by flicking the right stick"
local FLICK_TOOLTIP = "Push the right stick toward an entry in an open ring or flyout and let go to use it. "
  .. "You can still tap the ring's button again instead. Turns on the game's GamePadStickAxisButtons setting "
  .. "while a ring or flyout is open."
local STYLE_ON, STYLE_OFF = "flyout", "ring" -- the saved style when the checkbox is on or off
local EDIT_RINGS_NAME = "Ring editor"
local EDIT_RINGS_BUTTON = "Edit rings"
local UNAPPLIED_TEXT = "Apply or cancel your Options changes first."
local EDIT_RINGS_TOOLTIP = "Open the ring editor: add rings, fill their slots and place them on your action bars."
local VARIABLE_PATTERN = "^SOFABOUND_[%w_]+$"
local BOOLEAN = "boolean"
local DEFAULT_ON = true -- Settings.Default.True
local FLYOUT_DEFAULT = false -- Settings.Default.False: the "ring" style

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

--- Value-changed callback for the search and Filter shortcuts setting (spec 028). The value is already
--  saved.
local function OnSearchShortcutsChanged()
  ns.AHSearchShortcuts.SettingsChanged()
end

--- Value-changed callback for the "Place cursor item on Sell" setting (spec 029). The value is already
--  saved.
local function OnSellPlaceChanged()
  ns.AHSellPlace.SettingsChanged()
end

--- Value-changed callback for the right-stick scrolling settings (master and windows). Already saved.
local function OnStickScrollChanged()
  ns.StickScroll.SettingsChanged()
end

--- Value-changed callback for the controller item rings setting. The value is already saved.
local function OnRingsChanged()
  ns.Rings.SettingsChanged()
end

--- The saved rings table (SofaboundDB.rings), or nil when it isn't usable.
local function GetRingsTable()
  local db = ns.db
  local tbl = type(db) == "table" and db.rings
  if type(tbl) ~= "table" then return nil end
  return tbl
end

--- Value-changed callback for the flyout checkbox. The style is already saved.
local function OnStyleChanged()
  ns.Rings.StyleChanged()
end

--- Value-changed callback for the flick checkbox (spec 026). The value is already saved.
local function OnFlickChanged()
  ns.RingFlick.SettingsChanged()
end

--- The flyout checkbox's getter. Blizzard calls it from its Options code: it only reads.
local function GetFlyoutDefault()
  local rings = GetRingsTable()
  return rings ~= nil and rings.style == STYLE_ON
end

--- The flyout checkbox's setter: saves the style as a string, never the boolean (see the header).
local function SetFlyoutDefault(value)
  local rings = GetRingsTable()
  if not rings then return end
  if value == true then
    rings.style = STYLE_ON
  elseif value == false then
    rings.style = STYLE_OFF
  end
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

--- True when the search and Filter shortcuts module is loaded (spec 028). Without it, its checkbox is
--  left out and the rest of the page still registers.
local function HasSearchShortcuts()
  local module = ns.AHSearchShortcuts
  return type(module) == "table" and IsFunction(module.SettingsChanged)
end

--- The saved table the search and Filter shortcuts setting binds to, or nil when it isn't usable.
local function GetSearchShortcutsTable()
  local db = ns.db
  local tbl = type(db) == "table" and db.ahSearchShortcuts
  if type(tbl) ~= "table" then return nil end
  return tbl
end

--- True when the "Place cursor item on Sell" module is loaded (spec 029). Without it, its checkbox is
--  left out and the rest of the page still registers.
local function HasSellPlace()
  local module = ns.AHSellPlace
  return type(module) == "table" and IsFunction(module.SettingsChanged)
end

--- The saved table the "Place cursor item on Sell" setting binds to, or nil when it isn't usable.
local function GetSellPlaceTable()
  local db = ns.db
  local tbl = type(db) == "table" and db.ahSellPlace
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

--- True when the flick module is loaded (spec 026). Without it, its checkbox is left out and the rest
--  of the page still registers.
local function HasFlick()
  local module = ns.RingFlick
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
  CheckSetting(setting, variable)
  return setting
end

--- True when the flyout checkbox can be added. Runs before its setting is registered, so a false
--  leaves out only that row (spec 023). Needs the Rings module (HasRings).
local function CanAddFlyoutDefault(api, rings)
  return IsFunction(api.RegisterProxySetting) and IsFunction(ns.Rings.StyleChanged)
    and (rings.style == STYLE_ON or rings.style == STYLE_OFF)
end

--- Registers the flyout checkbox's setting, adds its row and returns the setting. Raises on any
--  problem (no page; see the header).
local function AddFlyoutDefault(api, cat)
  local setting = api.RegisterProxySetting(cat, FLYOUT_VARIABLE, api.VarType.Boolean, FLYOUT_NAME, FLYOUT_DEFAULT,
    GetFlyoutDefault, SetFlyoutDefault)
  CheckSetting(setting, FLYOUT_VARIABLE)
  local init = api.CreateCheckbox(cat, setting, FLYOUT_TOOLTIP)
  if type(init) ~= "table" or not IsFunction(init.GetSetting) or init:GetSetting() ~= setting then
    error("checkbox not created")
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

--- Looks up every saved table the page binds to, before anything is registered (kept out of Build,
--  which is near Lua 5.1's 60-upvalue limit). A row whose module isn't loaded gets nil (that row is
--  left out); a loaded module whose table isn't usable raises (no page).
local function GetRowTables()
  local t = {}
  t.tabSwitch, t.windows = GetSavedTables()
  if not t.tabSwitch then error("saved tables missing") end
  if HasBuyConfirm() then
    t.buyConfirm = GetBuyConfirmTable()
    if not t.buyConfirm then error("saved tables missing") end
  end
  if HasQuantityPicker() then
    t.quantityPicker = GetQuantityPickerTable()
    if not t.quantityPicker then error("saved tables missing") end
  end
  if HasSearchShortcuts() then
    t.searchShortcuts = GetSearchShortcutsTable()
    if not t.searchShortcuts then error("saved tables missing") end
  end
  if HasSellPlace() then
    t.sellPlace = GetSellPlaceTable()
    if not t.sellPlace then error("saved tables missing") end
  end
  if HasStickScroll() then
    t.stickScroll, t.stickWindows = GetStickScrollTables()
    if not t.stickScroll then error("saved tables missing") end
  end
  if HasRings() then
    t.rings = GetRingsTable()
    if not t.rings then error("saved tables missing") end
  end
  return t
end

--- Builds the whole page and returns its category. Raises on any problem.
local function Build(api)
  local t = GetRowTables()
  local tabSwitch, windows, buyConfirm, quantityPicker = t.tabSwitch, t.windows, t.buyConfirm, t.quantityPicker
  local searchShortcuts, sellPlace, rings = t.searchShortcuts, t.sellPlace, t.rings
  local stickScroll, stickWindows = t.stickScroll, t.stickWindows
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

  -- Independent of every other switch (no parent initializer).
  local searchSetting = nil
  if searchShortcuts then
    searchSetting = RegisterBoolean(api, cat, used, SEARCH_VARIABLE, "enabled", searchShortcuts, SEARCH_NAME)
    local init = api.CreateCheckbox(cat, searchSetting, SEARCH_TOOLTIP)
    if type(init) ~= "table" then error("checkbox not created") end
  end

  -- Independent of every other switch (no parent initializer).
  local sellPlaceSetting = nil
  if sellPlace then
    sellPlaceSetting = RegisterBoolean(api, cat, used, SELL_PLACE_VARIABLE, "enabled", sellPlace, SELL_PLACE_NAME)
    local init = api.CreateCheckbox(cat, sellPlaceSetting, SELL_PLACE_TOOLTIP)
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

  -- Both ring settings are also independent of the bumper master, and the flyout checkbox of the
  -- rings checkbox (no parent initializers).
  local ringsSetting, flyoutSetting, flickSetting = nil, nil, nil
  if rings then
    ringsSetting = RegisterBoolean(api, cat, used, RINGS_VARIABLE, "enabled", rings, RINGS_NAME)
    local init = api.CreateCheckbox(cat, ringsSetting, RINGS_TOOLTIP)
    if type(init) ~= "table" then error("checkbox not created") end
    if CanAddFlyoutDefault(api, rings) then flyoutSetting = AddFlyoutDefault(api, cat) end
    if HasFlick() then
      flickSetting = RegisterBoolean(api, cat, used, FLICK_VARIABLE, FLICK_KEY, ns.db, FLICK_NAME)
      local flickInit = api.CreateCheckbox(cat, flickSetting, FLICK_TOOLTIP)
      if type(flickInit) ~= "table" or not IsFunction(flickInit.GetSetting)
        or flickInit:GetSetting() ~= flickSetting then
        error("checkbox not created")
      end
    end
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
  if searchSetting then
    searchSetting:SetValueChangedCallback(OnSearchShortcutsChanged)
  end
  if sellPlaceSetting then
    sellPlaceSetting:SetValueChangedCallback(OnSellPlaceChanged)
  end
  for _, setting in ipairs(stickSettings) do
    setting:SetValueChangedCallback(OnStickScrollChanged)
  end
  if ringsSetting then
    ringsSetting:SetValueChangedCallback(OnRingsChanged)
  end
  if flyoutSetting then
    flyoutSetting:SetValueChangedCallback(OnStyleChanged)
  end
  if flickSetting then
    flickSetting:SetValueChangedCallback(OnFlickChanged)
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
