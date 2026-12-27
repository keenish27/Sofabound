-- Addon bootstrap: event dispatch, SavedVariables, slash commands, chat output.
--
-- Module hooks: ns.RegisterEvent(event, fn), ns.OnCombatStart(fn), ns.OnCombatEnd(fn), ns.OnBeforeMerge(fn),
-- ns.OnInitialize(fn), ns.RegisterSlashCommand(name, fn, help), ns.Print(msg),
-- ns.ShowError(msg).
-- ns.OnBeforeMerge(fn) is for one-time SavedVariables upgrades (spec 022): on this addon's
-- ADDON_LOADED, before the defaults are merged, each fn gets the raw SofaboundDB table, so it can
-- still see which keys the player's saved data really had. It runs only when SofaboundDB is a
-- table (nil on a first login, junk otherwise: nothing to upgrade). Each fn runs protected: one
-- that raises reaches WoW's error handler, and the other hooks, the merge and init still run.
-- A hook treats the table as untrusted and must leave it a table.
local addonName, ns = ...

-- Enum, C_RestrictedActions and UIErrorsFrame are read at call time.
local CreateFrame, DEFAULT_CHAT_FRAME = CreateFrame, DEFAULT_CHAT_FRAME
local geterrorhandler, xpcall = geterrorhandler, xpcall
local ipairs, pairs, pcall, tostring, type = ipairs, pairs, pcall, tostring, type
local sort = table.sort

ns.DB_DEFAULTS = { schemaVersion = 1 }
ns.CHAR_DB_DEFAULTS = {}

---------------------------------------------------------------------------
-- Events
---------------------------------------------------------------------------
local eventFrame = CreateFrame("Frame")
local listeners = {}

--- Registers `fn(...)` to run when `event` fires. Multiple listeners per event are allowed.
function ns.RegisterEvent(event, fn)
  local list = listeners[event]
  if not list then
    list = {}
    listeners[event] = list
    eventFrame:RegisterEvent(event)
  end
  list[#list + 1] = fn
end

-- Looks the handler up when an error happens, so one installed later (e.g. by an error-catching
-- addon) still gets it.
local function ReportError(err)
  return geterrorhandler()(err)
end

-- Each listener runs protected: one that raises still reaches WoW's error handler, but the rest
-- of the event's listeners run anyway (e.g. a module's PLAYER_REGEN_DISABLED cleanup).
-- The client's xpcall passes the extra arguments on, like Blizzard's own xpcall(f, h, ...) calls.
eventFrame:SetScript("OnEvent", function(_, event, ...)
  local list = listeners[event]
  if not list then
    return
  end
  for _, fn in ipairs(list) do
    xpcall(fn, ReportError, ...)
  end
end)

local function ReadCombatRestriction()
  local api, types = C_RestrictedActions, type(Enum) == "table" and Enum.AddOnRestrictionType
  local combat = type(types) == "table" and types.Combat
  if type(api) ~= "table" or type(api.IsAddOnRestrictionActive) ~= "function" or not combat then return false end
  return api.IsAddOnRestrictionActive(combat) and true or false
end

--- Whether the Combat addon restriction is on, which isn't the same as lockdown: Blizzard's wrapped calls are
-- refused while it is. False when it's missing, nil when it can't be read: each caller decides what nil means.
function ns.CombatRestriction()
  local ok, active = pcall(ReadCombatRestriction)
  if ok then return active end
  return nil
end

--- Runs `fn()` when the Combat addon restriction changes to `stateName`, a key of Enum.AddOnRestrictionState.
local function OnCombatRestriction(stateName, fn)
  -- Unverified on Forever: an unknown event must not break the caller's file.
  pcall(ns.RegisterEvent, "ADDON_RESTRICTION_STATE_CHANGED", function(restriction, state)
    local enums = type(Enum) == "table" and Enum or {}
    local types, states = enums.AddOnRestrictionType, enums.AddOnRestrictionState
    if type(types) ~= "table" or type(states) ~= "table" then return end
    if restriction == nil or state == nil then return end
    if restriction == types.Combat and state == states[stateName] then fn() end
  end)
end

--- Runs `fn()` as combat starts, before lockdown: at PLAYER_REGEN_DISABLED, and before the Combat restriction
-- (which refuses Blizzard's wrapped calls) turns on. It can run twice for one fight.
function ns.OnCombatStart(fn)
  OnCombatRestriction("Activating", fn)
  ns.RegisterEvent("PLAYER_REGEN_DISABLED", fn)
end

--- Runs `fn()` at PLAYER_REGEN_ENABLED and once the Combat restriction is off, so a start that no fight followed
-- ends too. `fn` must check lockdown itself.
function ns.OnCombatEnd(fn)
  OnCombatRestriction("Inactive", fn)
  ns.RegisterEvent("PLAYER_REGEN_ENABLED", fn)
end

---------------------------------------------------------------------------
-- Initialization (runs once SavedVariables are available)
---------------------------------------------------------------------------
local initCallbacks = {}
local beforeMergeCallbacks = {}

--- Registers `fn(db)` to run on the raw SofaboundDB, before defaults are merged (one-time upgrades).
function ns.OnBeforeMerge(fn)
  beforeMergeCallbacks[#beforeMergeCallbacks + 1] = fn
end

--- Registers `fn()` to run after SavedVariables load. Modules use this instead of ADDON_LOADED.
function ns.OnInitialize(fn)
  initCallbacks[#initCallbacks + 1] = fn
end

ns.RegisterEvent("ADDON_LOADED", function(loadedName)
  if loadedName ~= addonName or ns.initialized then
    return
  end
  local saved = SofaboundDB
  if type(saved) == "table" then
    for _, fn in ipairs(beforeMergeCallbacks) do
      xpcall(fn, ReportError, saved)
    end
  end
  SofaboundDB = ns.Util.MergeDefaults(SofaboundDB, ns.DB_DEFAULTS)
  SofaboundCharDB = ns.Util.MergeDefaults(SofaboundCharDB, ns.CHAR_DB_DEFAULTS)
  ns.db = SofaboundDB
  ns.charDB = SofaboundCharDB
  ns.initialized = true
  -- Protected like event listeners: one module failing to initialize doesn't skip the rest.
  for _, fn in ipairs(initCallbacks) do
    xpcall(fn, ReportError)
  end
end)

---------------------------------------------------------------------------
-- Chat output
---------------------------------------------------------------------------
ns.NAME_COLORED = "|cff33ccffSofabound|r"
local PREFIX = ns.NAME_COLORED .. ": "

function ns.Print(message)
  DEFAULT_CHAT_FRAME:AddMessage(PREFIX .. tostring(message))
end

--- Like ns.Print but without the "Sofabound: " prefix.
function ns.PrintRaw(message)
  DEFAULT_CHAT_FRAME:AddMessage(tostring(message))
end

--- True when the client marks `value` as secret, so it can't be compared or joined.
function ns.IsSecret(value)
  local check = issecretvalue
  return type(check) == "function" and check(value) == true
end

local function PassResults(ok, ...)
  if ok then return ... end
  return nil
end

--- Calls _G[space][name](...), e.g. ns.CallAPI("C_Item", "GetItemCount", id). Nil when it's missing or raises.
function ns.CallAPI(space, name, ...)
  local api = _G[space]
  local fn = type(api) == "table" and api[name]
  if type(fn) ~= "function" then return nil end
  return PassResults(pcall(fn, ...))
end

--- Plays the SOUNDKIT sound called `name`. Does nothing without PlaySound or that sound, and never raises.
function ns.PlaySound(name)
  local play, kit = PlaySound, SOUNDKIT
  local id = type(kit) == "table" and kit[name] or nil
  if type(play) == "function" and id ~= nil then pcall(play, id) end
end

--- A refusal or failure the way Blizzard's UI shows one: red text in UIErrorsFrame. First through
--  AddExternalErrorMessage, Blizzard's own path for UI-side errors (red, and a repeat of the same text
--  flashes the existing line instead of stacking a copy; spec 032), else red AddMessage (spec 016),
--  else a chat line. Each call is guarded; an error falls through to the next. A non-string does nothing.
--  The only code that names UIErrorsFrame: no hooks, no field writes, no other methods.
function ns.ShowError(text)
  if type(text) ~= "string" then return end
  local frame, color = UIErrorsFrame, RED_FONT_COLOR
  if type(frame) == "table" then
    if type(frame.AddExternalErrorMessage) == "function" then
      local ok = pcall(function() frame:AddExternalErrorMessage(text) end)
      if ok then return end
    end
    if type(frame.AddMessage) == "function" and type(color) == "table" and type(color.GetRGB) == "function" then
      local ok = pcall(function() frame:AddMessage(text, color:GetRGB()) end)
      if ok then return end
    end
  end
  ns.Print(text)
end

---------------------------------------------------------------------------
-- Slash commands: /sofa <command> [args] (or /sofabound, same handler)
---------------------------------------------------------------------------
local commands = {}

--- Registers a subcommand. `fn(args)` receives the rest of the input as a string.
function ns.RegisterSlashCommand(name, fn, help)
  commands[name:lower()] = { fn = fn, help = help or "" }
end

local function PrintHelp()
  ns.Print("Commands:")
  local names = {}
  for name in pairs(commands) do
    names[#names + 1] = name
  end
  sort(names)
  for _, name in ipairs(names) do
    ns.PrintRaw("/sofa " .. name .. " - " .. commands[name].help)
  end
  ns.PrintRaw("/sofabound works too.")
end

ns.RegisterSlashCommand("help", PrintHelp, "Show this list")

function ns.HandleSlashCommand(input)
  if type(input) ~= "string" then
    input = ""
  end
  local name, args = input:match("^%s*(%S*)%s*(.-)%s*$")
  local command = commands[name:lower()]
  if command then
    command.fn(args)
  else
    PrintHelp()
  end
end

SLASH_SOFABOUND1 = "/sofabound"
SLASH_SOFABOUND2 = "/sofa"
SlashCmdList.SOFABOUND = ns.HandleSlashCommand
