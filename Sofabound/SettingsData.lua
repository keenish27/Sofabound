-- The Settings window's pages and rows, and reading, writing and resetting their saved values
-- (spec 038). No frames.
local _, ns = ...

local ipairs, pairs, type, xpcall = ipairs, pairs, type, xpcall
local geterrorhandler = geterrorhandler

local SettingsData = {}
ns.SettingsData = SettingsData

-- Each row's module, looked up at call time.
local function Rings() return ns.Rings end
local function RingFlick() return ns.RingFlick end
local function RingHint() return ns.RingHint end
local function RingEditor() return ns.RingEditor end
local function MinimapButton() return ns.MinimapButton end
local function WhatsNew() return ns.WhatsNew end
local function AHBuyConfirm() return ns.AHBuyConfirm end
local function AHXShortcuts() return ns.AHXShortcuts end
local function AHSearchShortcuts() return ns.AHSearchShortcuts end
local function AHSellPlace() return ns.AHSellPlace end
local function TabSwitch() return ns.TabSwitch end
local function StickScroll() return ns.StickScroll end
local function FlightList() return ns.FlightList end
local function BuffThanks() return ns.BuffThanks end

-- `id` is the saved path in SofaboundDB. A row needs its module's `func`; `parent` is a master's id,
-- and `parentValue` the value of the master that enables the row (true when missing). With `parentNot`
-- instead, every value of the master but that one enables it.
local GENERAL_ROWS = {
  {
    id = "minimapButton.enabled", path = { "minimapButton", "enabled" }, label = "Minimap Button",
    description = "Show the Sofabound button on the minimap. Click it to open the ring editor, "
      .. "or right-click it to open these settings.",
    kind = "checkbox", default = true, module = MinimapButton, func = "SettingsChanged",
  },
  {
    id = "whatsNew.enabled", path = { "whatsNew", "enabled" }, label = "Show What's New",
    description = "Open the What's New window by itself, once after an update.",
    kind = "checkbox", default = true, module = WhatsNew, func = "SettingsChanged",
  },
  {
    id = "whatsNew", label = "What's New",
    description = "See what's new in Sofabound. You can also type /sofa new.",
    kind = "button", button = "Open What's New", module = WhatsNew, func = "OpenFromSettings",
  },
}

local RINGS_ROWS = {
  {
    id = "rings.enabled", path = { "rings", "enabled" }, label = "Controller Item Rings",
    description = "Tap a ring's macro on an action bar to open it, and again to close it.",
    kind = "checkbox", default = true, module = Rings, func = "SettingsChanged",
  },
  {
    id = "rings.style", path = { "rings", "style" }, label = "Default Ring Style",
    description = "How rings open when their Style is Default.\n"
      .. "|cffffffffRing:|r a large ring in the middle of the screen.\n"
      .. "|cffffffffFlyout:|r icons around the ring's action bar button.\n"
      .. "You can change each ring's Style in the ring editor.",
    kind = "select", default = "ring", module = Rings, func = "StyleChanged", parent = "rings.enabled",
    choices = { { value = "ring", text = "Ring" }, { value = "flyout", text = "Flyout" } },
  },
  {
    id = "ringFlick", path = { "ringFlick" }, label = "Use Slices With",
    description = "|cffffffffFlick:|r push the right stick toward a slice and let go to use it.\n"
      .. "|cffffffffPress A:|r push the right stick toward a slice, then press A to use it. B closes the ring.\n"
      .. "Both change a game controller setting while a ring is open.",
    kind = "select", default = true, module = RingFlick, func = "SettingsChanged", parent = "rings.enabled",
    choices = { { value = true, text = "Flick" }, { value = false, text = "Press A" } },
  },
  {
    id = "ringFlyoutHints", path = { "ringFlyoutHints" }, label = "Flyout Button Hints",
    description = "Show what A and B do beside an open flyout. The Ring style always shows it.\n"
      .. "Only used when Use Slices With is set to Press A.",
    kind = "checkbox", default = true, module = RingHint, func = "SettingsChanged", parent = "ringFlick",
    parentValue = false,
  },
  {
    id = "ringEditor", label = "Ring Editor",
    description = "Add rings, fill them with slices and place them on your action bars.",
    kind = "button", button = "Edit Rings", module = RingEditor, func = "Open", parent = "rings.enabled",
  },
}

local AH_ROWS = {
  {
    id = "ahBuyConfirm.enabled", path = { "ahBuyConfirm", "enabled" }, label = "Buy Confirmation",
    description = "While using a controller, A buys and B cancels in the Buy dialog.",
    kind = "checkbox", default = true, module = AHBuyConfirm, func = "SettingsChanged",
  },
  {
    id = "ahXShortcuts.enabled", path = { "ahXShortcuts", "enabled" }, label = "X Button Shortcuts",
    description = "While using a controller, tap X to go to the quantity. Hold X until the circle fills, "
      .. "then release it to buy, buy out or post.",
    kind = "checkbox", default = true, module = AHXShortcuts, func = "SettingsChanged",
  },
  {
    id = "ahSearchShortcuts.enabled", path = { "ahSearchShortcuts", "enabled" }, label = "Search Shortcuts",
    description = "While using a controller on the Buy tab, Select goes to the search box and Start goes "
      .. "to Filter.",
    kind = "checkbox", default = true, module = AHSearchShortcuts, func = "SettingsChanged",
  },
  {
    id = "ahSellPlace.enabled", path = { "ahSellPlace", "enabled" }, label = "Sell Slot Jump",
    description = "While using a controller, opening the Sell tab with an item on your cursor takes you "
      .. "to the Sell slot. Press A to place the item and go to its price.",
    kind = "checkbox", default = true, module = AHSellPlace, func = "SettingsChanged",
  },
}

local SOCIAL_ROWS = {
  {
    id = "buffThanks.who", path = { "buffThanks", "who" }, label = "Thank Players for Buffs",
    description = "Your character uses the /thank emote when another player gives you a buff that lasts "
      .. "5 minutes or more.\n"
      .. "|cffffffffMy Group:|r players in your party or raid.\n"
      .. "|cffffffffNot in My Group:|r all other players.\n"
      .. "Each player is thanked at most once every 5 minutes. Buffs you get in combat are skipped.",
    kind = "select", default = "off", module = BuffThanks, func = "SettingsChanged",
    choices = {
      { value = "off", text = "Off" }, { value = "everyone", text = "Everyone" },
      { value = "group", text = "My Group" }, { value = "notGroup", text = "Not in My Group" },
    },
  },
  {
    id = "buffThanks.delay", path = { "buffThanks", "delay" }, label = "Thank-You Delay",
    description = "How long your character waits after the buff before using the /thank emote.\n"
      .. "|cffffffffRandom:|r 1 to 3 seconds, different each time.\n"
      .. "If combat starts during the wait, the thank-you is skipped.",
    kind = "select", default = "2", module = BuffThanks, func = "SettingsChanged",
    parent = "buffThanks.who", parentNot = "off",
    choices = {
      { value = "none", text = "No Delay" }, { value = "1", text = "1 Second" },
      { value = "2", text = "2 Seconds" }, { value = "3", text = "3 Seconds" },
      { value = "random", text = "Random" },
    },
  },
}

-- A master switch with one child per window the module has registered.
local WINDOW_GROUPS = {
  {
    key = "tabSwitch", module = TabSwitch, label = "Bumper Tab Switching",
    description = "While using a controller, LB and RB switch tabs in the windows below.",
    windows = {
      AuctionHouse = "Switch between Buy, Sell and Auctions.",
      Communities = "Switch between Chat, Roster and the guild tabs.",
      Options = "Switch between the game's options and AddOns.",
    },
  },
  {
    key = "stickScroll", module = StickScroll, label = "Right Stick Scrolling",
    description = "While using a controller, the right stick scrolls the list your cursor is in, or the "
      .. "main list, in the windows below.",
    windows = {
      AuctionHouse = "Scroll search results, sell lists and your auctions.",
      Communities = "Scroll chat, the roster and guild pages.",
    },
  },
}

-- Under the window groups, on the same page.
local WINDOW_ROWS = {
  {
    id = "flightList.enabled", path = { "flightList", "enabled" }, label = "Flight List",
    description = "While using a controller, show a list of flights beside the flight map. Press LB or RB to "
      .. "move between the map and the list.",
    kind = "checkbox", default = true, module = FlightList, func = "SettingsChanged",
  },
}

local function HasFunction(getModule, func)
  local module = getModule()
  return type(module) == "table" and type(module[func]) == "function"
end

--- Adds a fresh copy of `spec` to `rows`, unless its module or its parent's row is missing.
local function AddRow(rows, byId, spec)
  if not HasFunction(spec.module, spec.func) then return end
  if spec.parent and not byId[spec.parent] then return end
  local row = {}
  for key, value in pairs(spec) do row[key] = value end
  row.parentRow = spec.parent and byId[spec.parent]
  rows[#rows + 1] = row
  byId[row.id] = row
end

local function FixedRows(specs)
  local rows, byId = {}, {}
  for _, spec in ipairs(specs) do AddRow(rows, byId, spec) end
  return rows
end

local function AddWindowGroup(rows, byId, group)
  local masterId = group.key .. ".enabled"
  AddRow(rows, byId, {
    id = masterId, path = { group.key, "enabled" }, label = group.label, description = group.description,
    kind = "checkbox", default = true, module = group.module, func = "SettingsChanged",
  })
  if not byId[masterId] or not HasFunction(group.module, "GetWindows") then return end
  for _, window in ipairs(group.module().GetWindows()) do
    AddRow(rows, byId, {
      id = group.key .. ".windows." .. window.key, path = { group.key, "windows", window.key },
      label = window.displayName, description = group.windows[window.key],
      kind = "checkbox", default = true, module = group.module, func = "SettingsChanged", parent = masterId,
    })
  end
end

local function WindowRows()
  local rows, byId = {}, {}
  for _, group in ipairs(WINDOW_GROUPS) do AddWindowGroup(rows, byId, group) end
  for _, spec in ipairs(WINDOW_ROWS) do AddRow(rows, byId, spec) end
  return rows
end

--- The pages ({ id, label, rows }) for the modules loaded now. A row has id, label, description, kind
--  ("checkbox", "select", "button"), parent (an id or nil); a select has choices ({ value, text }), a
--  button has its text in `button`. Empty pages are left out.
function SettingsData.Pages()
  local all = {
    { id = "general", label = "General", rows = FixedRows(GENERAL_ROWS) },
    { id = "rings", label = "Rings", rows = FixedRows(RINGS_ROWS) },
    { id = "windows", label = "Windows", rows = WindowRows() },
    { id = "auctionHouse", label = "Auction House", rows = FixedRows(AH_ROWS) },
    { id = "social", label = "Social", rows = FixedRows(SOCIAL_ROWS) },
  }
  local pages = {}
  for _, page in ipairs(all) do
    if #page.rows > 0 then pages[#pages + 1] = page end
  end
  return pages
end

--- The row with this `id`, or nil when its module is missing.
function SettingsData.Row(id)
  for _, page in ipairs(SettingsData.Pages()) do
    for _, row in ipairs(page.rows) do
      if row.id == id then return row end
    end
  end
  return nil
end

local function IsValid(row, value)
  if row.kind == "checkbox" then return type(value) == "boolean" end
  for _, choice in ipairs(row.choices) do
    if value == choice.value then return true end
  end
  return false
end

--- The saved table holding the row's value, and its key; nil when a table isn't usable.
local function Owner(row)
  local tbl = ns.db
  local path = row.path
  for i = 1, #path - 1 do
    if type(tbl) ~= "table" then return nil end
    tbl = tbl[path[i]]
  end
  if type(tbl) ~= "table" then return nil end
  return tbl, path[#path]
end

--- The row's saved value, or its default for a missing or invalid one. Nil for a button.
function SettingsData.Get(row)
  if row.kind == "button" then return nil end
  local tbl, key = Owner(row)
  if tbl then
    local value = tbl[key]
    if IsValid(row, value) then return value end
  end
  return row.default
end

--- False while the row's master is greyed itself, or its value doesn't fit the row's `parentValue` or `parentNot`.
function SettingsData.IsEnabled(row)
  local parent, wanted = row.parentRow, row.parentValue
  if parent == nil then return true end
  if not SettingsData.IsEnabled(parent) then return false end
  local value = SettingsData.Get(parent)
  if row.parentNot ~= nil then return value ~= row.parentNot end
  if wanted == nil then wanted = true end
  return value == wanted
end

local function Write(row, value)
  local tbl, key = Owner(row)
  if not tbl then return false end
  tbl[key] = value
  return true
end

local function ReportError(err)
  return geterrorhandler()(err)
end

-- Protected: an error in one module must not stop the others' or the window's redraw.
local function Apply(row)
  xpcall(row.module()[row.func], ReportError)
end

--- Saves `value` and calls the row's module. Returns true when it wrote; false for a button, a greyed
--  row, an invalid value or the value the row already has.
function SettingsData.Set(row, value)
  if row.kind == "button" or not IsValid(row, value) or not SettingsData.IsEnabled(row)
    or SettingsData.Get(row) == value or not Write(row, value) then
    return false
  end
  Apply(row)
  return true
end

--- Puts the rows of page `pageID` (every page when nil) back to their defaults, greyed ones too, then
--  calls each affected module function once. Returns true when anything changed.
function SettingsData.Reset(pageID)
  local changed, seen = {}, {}
  for _, page in ipairs(SettingsData.Pages()) do
    if pageID == nil or page.id == pageID then
      for _, row in ipairs(page.rows) do
        if row.kind ~= "button" and SettingsData.Get(row) ~= row.default and Write(row, row.default) then
          local module = row.module()
          seen[module] = seen[module] or {}
          if not seen[module][row.func] then
            seen[module][row.func] = true
            changed[#changed + 1] = row
          end
        end
      end
    end
  end
  for _, row in ipairs(changed) do Apply(row) end
  return #changed > 0
end
