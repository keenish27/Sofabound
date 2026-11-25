-- Shows the addon version (read from the TOC) at login and on /couchcraft version.
local addonName, ns = ...

local type = type

--- Returns the TOC `## Version:` value, or "unknown" if it can't be read. Never errors.
function ns.GetVersion()
  local api = C_AddOns
  if type(api) ~= "table" or type(api.GetAddOnMetadata) ~= "function" then
    return "unknown"
  end
  local ok, version = pcall(api.GetAddOnMetadata, addonName, "Version")
  if not ok or type(version) ~= "string" or version == "" then
    return "unknown"
  end
  return version
end

function ns.VersionLine()
  return ns.NAME_COLORED .. " v" .. ns.GetVersion() .. " loaded."
end

local function PrintVersion()
  ns.PrintRaw(ns.VersionLine())
end

local printedAtLogin = false

ns.RegisterEvent("PLAYER_ENTERING_WORLD", function(isInitialLogin)
  if isInitialLogin and not printedAtLogin then
    printedAtLogin = true
    PrintVersion()
  end
end)

ns.RegisterSlashCommand("version", PrintVersion, "Show the addon version")
