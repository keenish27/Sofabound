-- Addon bootstrap: event dispatch, SavedVariables, slash commands, chat output.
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

--- Registers `fn()` to run after SavedVariables load. Modules use this instead of ADDON_LOADED.
function ns.OnInitialize(fn)
  initCallbacks[#initCallbacks + 1] = fn
end

ns.RegisterEvent("ADDON_LOADED", function(loadedName)
  if loadedName ~= addonName or ns.initialized then
    return
  end
  CouchcraftDB = ns.Util.MergeDefaults(CouchcraftDB, ns.DB_DEFAULTS)
  CouchcraftCharDB = ns.Util.MergeDefaults(CouchcraftCharDB, ns.CHAR_DB_DEFAULTS)
  ns.db = CouchcraftDB
  ns.charDB = CouchcraftCharDB
  ns.initialized = true
  -- Protected like event listeners: one module failing to initialize doesn't skip the rest.
  for _, fn in ipairs(initCallbacks) do
    xpcall(fn, ReportError)
  end
end)

---------------------------------------------------------------------------
-- Chat output
---------------------------------------------------------------------------
ns.NAME_COLORED = "|cff33ccffCouchcraft|r"
local PREFIX = ns.NAME_COLORED .. ": "

function ns.Print(message)
  DEFAULT_CHAT_FRAME:AddMessage(PREFIX .. tostring(message))
end

--- Like ns.Print but without the "Couchcraft: " prefix.
function ns.PrintRaw(message)
  DEFAULT_CHAT_FRAME:AddMessage(tostring(message))
end

---------------------------------------------------------------------------
-- Slash commands: /cc <command> [args] (or /couchcraft, same handler)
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
    ns.Print("  /cc " .. name .. " - " .. commands[name].help)
  end
  ns.Print("/couchcraft works too.")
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

SLASH_COUCHCRAFT1 = "/couchcraft"
SLASH_COUCHCRAFT2 = "/cc"
SlashCmdList.COUCHCRAFT = ns.HandleSlashCommand
