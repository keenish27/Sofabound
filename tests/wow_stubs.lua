-- Minimal fakes of the WoW Forever client API, plus a loader that runs the addon
-- the way the client does (TOC order, `addonName, ns` varargs).
--
-- Usage in a spec:
--   local wow = require("tests.wow_stubs")
--   local ns = wow.LoadAddon({ savedVariables = { CouchcraftDB = {...} } })
--   wow.FireEvent("ADDON_LOADED", "Couchcraft")
--
-- Extend these stubs as features use more of the API. Keep them faithful to how
-- the real client behaves (e.g. return nil where the client can return nil).

local M = {}

local ADDON_NAME = "Couchcraft"
local TOC_PATH = "Couchcraft/Couchcraft.toc"

-- Globals this module installs; cleared on each Reset so specs don't leak state.
local INSTALLED = {
  "CreateFrame", "DEFAULT_CHAT_FRAME", "SlashCmdList", "InCombatLockdown",
  "issecretvalue", "GetTime", "GetBuildInfo", "UnitName", "hooksecurefunc",
  "wipe", "strsplit", "strtrim", "tinsert", "tremove", "C_Timer", "UIParent",
  "CouchcraftDB", "CouchcraftCharDB", "SLASH_COUCHCRAFT1",
}

M.frames = {}      -- every frame created via CreateFrame
M.chat = {}        -- every message sent to DEFAULT_CHAT_FRAME
M.inCombat = false -- toggle to simulate combat lockdown
M.time = 0         -- value returned by GetTime()

---------------------------------------------------------------------------
-- Frames
---------------------------------------------------------------------------
local Frame = {}
Frame.__index = Frame

function Frame:RegisterEvent(event) self.events[event] = true end
function Frame:UnregisterEvent(event) self.events[event] = nil end
function Frame:UnregisterAllEvents() self.events = {} end
function Frame:IsEventRegistered(event) return self.events[event] == true end
function Frame:SetScript(name, fn) self.scripts[name] = fn end
function Frame:GetScript(name) return self.scripts[name] end
function Frame:Show() self.shown = true end
function Frame:Hide() self.shown = false end
function Frame:IsShown() return self.shown end

local function NewFrame(frameType, name, parent)
  local frame = setmetatable({
    frameType = frameType, name = name, parent = parent,
    events = {}, scripts = {}, shown = true,
  }, Frame)
  M.frames[#M.frames + 1] = frame
  if name then _G[name] = frame end
  return frame
end

--- Fires `event` on every frame registered for it, like the client does.
function M.FireEvent(event, ...)
  for _, frame in ipairs(M.frames) do
    local handler = frame.scripts.OnEvent
    if frame.events[event] and handler then
      handler(frame, event, ...)
    end
  end
end

---------------------------------------------------------------------------
-- Install / reset
---------------------------------------------------------------------------
function M.Reset()
  for _, name in ipairs(INSTALLED) do _G[name] = nil end
  M.frames, M.chat, M.inCombat, M.time = {}, {}, false, 0

  _G.CreateFrame = NewFrame
  _G.UIParent = NewFrame("Frame", "UIParent")
  _G.DEFAULT_CHAT_FRAME = {
    AddMessage = function(_, message) M.chat[#M.chat + 1] = message end,
  }
  _G.SlashCmdList = {}
  _G.InCombatLockdown = function() return M.inCombat end
  _G.issecretvalue = function() return false end
  _G.GetTime = function() return M.time end
  _G.GetBuildInfo = function() return "1.60.1", "00000", "Jan 1 2026", 16001 end
  _G.UnitName = function(unit) if unit == "player" then return "Tester" end end
  _G.hooksecurefunc = function(tbl, name, hook)
    if type(tbl) == "string" then tbl, name, hook = _G, tbl, name end
    local original = tbl[name]
    tbl[name] = function(...)
      local results = { original(...) }
      hook(...)
      return unpack(results)
    end
  end
  _G.C_Timer = {
    After = function(_, fn) fn() end, -- runs immediately in tests
  }

  -- WoW string/table extensions.
  _G.wipe = function(t) for k in pairs(t) do t[k] = nil end return t end
  _G.strtrim = function(s) return (s:gsub("^%s+", ""):gsub("%s+$", "")) end
  _G.strsplit = function(sep, s)
    local parts = {}
    for piece in (s .. sep):gmatch("(.-)" .. sep:gsub("%p", "%%%0")) do
      parts[#parts + 1] = piece
    end
    return unpack(parts)
  end
  _G.tinsert, _G.tremove = table.insert, table.remove
end

---------------------------------------------------------------------------
-- Addon loader
---------------------------------------------------------------------------
--- Returns the .lua files listed in the TOC, in load order.
function M.TocFiles()
  local files = {}
  for line in io.lines(TOC_PATH) do
    line = line:gsub("^%s+", ""):gsub("%s+$", "")
    if line ~= "" and not line:match("^#") then
      files[#files + 1] = line
    end
  end
  return files
end

--- Resets stubs and loads every TOC file. Does NOT fire ADDON_LOADED.
-- opts.savedVariables: table of SavedVariables globals to pre-populate.
function M.LoadAddon(opts)
  opts = opts or {}
  M.Reset()
  for name, value in pairs(opts.savedVariables or {}) do
    _G[name] = value
  end
  local ns = {}
  for _, file in ipairs(M.TocFiles()) do
    local chunk = assert(loadfile("Couchcraft/" .. file))
    chunk(ADDON_NAME, ns)
  end
  return ns
end

--- LoadAddon + fire ADDON_LOADED, i.e. the addon as it is after login.
function M.LoadAndInit(opts)
  local ns = M.LoadAddon(opts)
  M.FireEvent("ADDON_LOADED", ADDON_NAME)
  return ns
end

M.ADDON_NAME = ADDON_NAME
return M
