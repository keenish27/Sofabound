-- Addon bootstrap: event dispatch, SavedVariables, slash commands, chat output.
--
-- Module hooks: ns.RegisterEvent(event, fn), ns.OnBeforeMerge(fn), ns.OnInitialize(fn),
-- ns.RegisterSlashCommand(name, fn, help), ns.Print(msg).
-- ns.OnBeforeMerge(fn) is for one-time SavedVariables upgrades (spec 022): on this addon's
-- ADDON_LOADED, before the defaults are merged, each fn gets the raw SofaboundDB table, so it can
-- still see which keys the player's saved data really had. It runs only when SofaboundDB is a
-- table (nil on a first login, junk otherwise: nothing to upgrade). Each fn runs protected: one
-- that raises reaches WoW's error handler, and the other hooks, the merge and init still run.
-- A hook treats the table as untrusted and must leave it a table.
local addonName, ns = ...

local CreateFrame, DEFAULT_CHAT_FRAME = CreateFrame, DEFAULT_CHAT_FRAME
local geterrorhandler, xpcall = geterrorhandler, xpcall
local ipairs, pairs, tostring, type = ipairs, pairs, tostring, type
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
    ns.Print("  /sofa " .. name .. " - " .. commands[name].help)
  end
  ns.Print("/sofabound works too.")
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
