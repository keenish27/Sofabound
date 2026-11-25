-- Minimal fakes of the WoW Forever client API, plus a loader that runs the addon
-- the way the client does (TOC order, `addonName, ns` varargs).
--
-- Usage in a spec:
--   local wow = require("tests.wow_stubs")
--   local ns = wow.LoadAddon({ savedVariables = { CouchcraftDB = {...} } })
--   wow.FireEvent("ADDON_LOADED", "Couchcraft")
--   wow.AdvanceTime(5)        -- runs C_Timer.After callbacks that come due
--   wow.FinishAnimations()    -- completes every playing animation group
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
  "wipe", "strsplit", "strtrim", "tinsert", "tremove", "C_Timer", "C_AddOns", "UIParent",
  "CouchcraftDB", "CouchcraftCharDB", "SLASH_COUCHCRAFT1",
}

M.frames = {}          -- every frame created via CreateFrame
M.chat = {}            -- every message sent to DEFAULT_CHAT_FRAME
M.inCombat = false     -- toggle to simulate combat lockdown
M.time = 0             -- value returned by GetTime()
M.timers = {}          -- pending C_Timer.After callbacks: { due, seq, fn }
M.animationGroups = {} -- every group created via CreateAnimationGroup

local timerSeq = 0
local namedGlobals = {} -- names set in _G by CreateFrame/CreateFontString; cleared on Reset

local function SetNamedGlobal(name, object)
  if name then
    _G[name] = object
    namedGlobals[#namedGlobals + 1] = name
  end
end

---------------------------------------------------------------------------
-- Region methods shared by frames and font strings
---------------------------------------------------------------------------
local Region = {}

--- Normalizes like the client: SetPoint(point), SetPoint(point, x, y),
--  SetPoint(point, relativeTo[, relativePoint[, x, y]]). Missing relativeTo is the
--  parent, missing relativePoint repeats point, missing offsets are 0.
function Region:SetPoint(point, a2, a3, a4, a5)
  local relativeTo, relativePoint, x, y
  if type(a2) == "number" then
    relativeTo, relativePoint, x, y = self.parent, point, a2, a3
  elseif type(a3) == "number" then
    relativeTo, relativePoint, x, y = a2 or self.parent, point, a3, a4
  else
    relativeTo, relativePoint, x, y = a2 or self.parent, a3 or point, a4, a5
  end
  self.points[#self.points + 1] = { point, relativeTo, relativePoint, x or 0, y or 0 }
end
function Region:ClearAllPoints() self.points = {} end
function Region:GetNumPoints() return #self.points end
function Region:GetPoint(index) return unpack(self.points[index or 1] or {}) end
function Region:Show() self.shown = true end
function Region:Hide() self.shown = false end
function Region:IsShown() return self.shown end
function Region:SetAlpha(alpha) self.alpha = alpha end
function Region:GetAlpha() return self.alpha end
function Region:GetParent() return self.parent end
function Region:SetSize(width, height) self.width, self.height = width, height end
function Region:SetWidth(width) self.width = width end
function Region:SetHeight(height) self.height = height end
function Region:GetSize() return self.width, self.height end
function Region:GetWidth() return self.width end
function Region:GetHeight() return self.height end

---------------------------------------------------------------------------
-- Animations
---------------------------------------------------------------------------
local Animation = {}
Animation.__index = Animation

function Animation:SetFromAlpha(alpha) self.fromAlpha = alpha end
function Animation:SetToAlpha(alpha) self.toAlpha = alpha end
function Animation:GetFromAlpha() return self.fromAlpha end
function Animation:GetToAlpha() return self.toAlpha end
function Animation:SetDuration(seconds) self.duration = seconds end
function Animation:GetDuration() return self.duration end
function Animation:SetStartDelay(seconds) self.startDelay = seconds end
function Animation:GetStartDelay() return self.startDelay end
function Animation:SetOrder(order) self.order = order end
function Animation:GetOrder() return self.order end
function Animation:GetParent() return self.group end
function Animation:GetObjectType() return self.animType end

local AnimationGroup = {}
AnimationGroup.__index = AnimationGroup

function AnimationGroup:CreateAnimation(animType)
  local anim = setmetatable({
    animType = animType, group = self, duration = 0, startDelay = 0, order = 1,
  }, Animation)
  self.animations[#self.animations + 1] = anim
  return anim
end

function AnimationGroup:Play()
  self.playing = true
  self.playStart = M.time
  local onPlay = self.scripts.OnPlay
  if onPlay then onPlay(self) end
end

function AnimationGroup:Stop()
  if not self.playing then return end
  self.playing = false
  local onStop = self.scripts.OnStop
  if onStop then onStop(self, true) end
end

function AnimationGroup:IsPlaying() return self.playing end
function AnimationGroup:SetScript(name, fn) self.scripts[name] = fn end
function AnimationGroup:GetScript(name) return self.scripts[name] end
function AnimationGroup:SetToFinalAlpha(keep) self.toFinalAlpha = keep and true or false end
function AnimationGroup:IsSetToFinalAlpha() return self.toFinalAlpha end
function AnimationGroup:GetParent() return self.owner end
function AnimationGroup:GetAnimations() return unpack(self.animations) end

function Region:CreateAnimationGroup()
  local group = setmetatable({
    owner = self, animations = {}, scripts = {}, playing = false, toFinalAlpha = false,
  }, AnimationGroup)
  M.animationGroups[#M.animationGroups + 1] = group
  return group
end

--- Applies the owner's final alpha (if SetToFinalAlpha) from the Alpha animation
--  that ends last (highest order, then latest in creation order).
local function ApplyFinalAlpha(group)
  local final
  for _, anim in ipairs(group.animations) do
    if anim.animType == "Alpha" and anim.toAlpha ~= nil
      and (final == nil or anim.order >= final.order) then
      final = anim
    end
  end
  if final then group.owner:SetAlpha(final.toAlpha) end
end

--- Total play time of a group: animations run in order groups; within one order
--  the longest startDelay + duration wins, and the orders run back to back.
local function GroupDuration(group)
  local perOrder = {}
  for _, anim in ipairs(group.animations) do
    local length = (anim.startDelay or 0) + (anim.duration or 0)
    if length > (perOrder[anim.order] or 0) then perOrder[anim.order] = length end
  end
  local total = 0
  for _, length in pairs(perOrder) do total = total + length end
  return total
end

local function GroupEndTime(group)
  return group.playStart + GroupDuration(group)
end

--- Completes one playing group the way the client does when it runs to the end.
local function FinishGroup(group)
  group.playing = false
  if group.toFinalAlpha then ApplyFinalAlpha(group) end
  local onFinished = group.scripts.OnFinished
  if onFinished then onFinished(group, false) end
end

--- Test helper: completes every playing animation group right away, as if its
--  full duration had elapsed, and fires OnFinished(group, false) on each.
--  wow.AdvanceTime also finishes groups once their duration has elapsed.
function M.FinishAnimations()
  local playing = {}
  for _, group in ipairs(M.animationGroups) do
    if group.playing then playing[#playing + 1] = group end
  end
  for _, group in ipairs(playing) do
    if group.playing then FinishGroup(group) end
  end
end

---------------------------------------------------------------------------
-- Font strings
---------------------------------------------------------------------------
local FontString = setmetatable({}, { __index = Region })
FontString.__index = FontString

function FontString:SetText(text) self.text = text end
function FontString:GetText() return self.text end
function FontString:SetFontObject(fontObject) self.fontObject = fontObject end
function FontString:GetFontObject() return self.fontObject end
function FontString:SetJustifyH(justify) self.justifyH = justify end
function FontString:GetJustifyH() return self.justifyH end
function FontString:SetTextColor(r, g, b, a) self.textColor = { r, g, b, a } end
function FontString:GetTextColor() return unpack(self.textColor) end
function FontString:GetObjectType() return self.objectType end

---------------------------------------------------------------------------
-- Frames
---------------------------------------------------------------------------
local Frame = setmetatable({}, { __index = Region })
Frame.__index = Frame

function Frame:RegisterEvent(event) self.events[event] = true end
function Frame:UnregisterEvent(event) self.events[event] = nil end
function Frame:UnregisterAllEvents() self.events = {} end
function Frame:IsEventRegistered(event) return self.events[event] == true end
function Frame:SetScript(name, fn) self.scripts[name] = fn end
function Frame:GetScript(name) return self.scripts[name] end
function Frame:SetFrameStrata(strata) self.strata = strata end
function Frame:GetFrameStrata() return self.strata end
function Frame:EnableMouse(enable) self.mouseEnabled = enable and true or false end
function Frame:IsMouseEnabled() return self.mouseEnabled end
function Frame:GetObjectType() return self.frameType end

--- Records `template` (and `layer`) so tests can assert which font was used.
function Frame:CreateFontString(name, layer, template)
  local fontString = setmetatable({
    name = name, layer = layer, template = template, parent = self, objectType = "FontString",
    points = {}, shown = true, alpha = 1, textColor = { 1, 1, 1, 1 },
  }, FontString)
  self.fontStrings[#self.fontStrings + 1] = fontString
  SetNamedGlobal(name, fontString)
  return fontString
end

local function NewFrame(frameType, name, parent)
  local frame = setmetatable({
    frameType = frameType, name = name, parent = parent,
    events = {}, scripts = {}, shown = true,
    points = {}, fontStrings = {}, alpha = 1, mouseEnabled = false, strata = "MEDIUM",
  }, Frame)
  M.frames[#M.frames + 1] = frame
  SetNamedGlobal(name, frame)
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
-- Timers
---------------------------------------------------------------------------
local function TimerAfter(seconds, fn)
  assert(type(seconds) == "number", "C_Timer.After: seconds must be a number")
  assert(type(fn) == "function", "C_Timer.After: callback must be a function")
  timerSeq = timerSeq + 1
  M.timers[#M.timers + 1] = { due = M.time + seconds, seq = timerSeq, fn = fn }
end

--- Index of the earliest timer due at or before `limit` (ties: creation order), or nil.
local function FindDueTimer(limit)
  local bestIndex, best
  for i, timer in ipairs(M.timers) do
    if timer.due <= limit and (best == nil or timer.due < best.due
      or (timer.due == best.due and timer.seq < best.seq)) then
      bestIndex, best = i, timer
    end
  end
  return bestIndex
end

--- The playing group that ends earliest at or before `limit` (ties: creation order), or nil.
local function FindDueGroup(limit)
  local best, bestEnd
  for _, group in ipairs(M.animationGroups) do
    if group.playing then
      local endTime = GroupEndTime(group)
      if endTime <= limit and (bestEnd == nil or endTime < bestEnd) then
        best, bestEnd = group, endTime
      end
    end
  end
  return best, bestEnd
end

local MAX_STEPS = 10000

--- Test helper: advances GetTime() by `seconds`, running every C_Timer callback
--  and finishing every animation group that comes due, in due-time order
--  (a timer runs before a group that ends at the same moment). Work queued
--  along the way also runs if it comes due inside the window.
function M.AdvanceTime(seconds)
  assert(type(seconds) == "number" and seconds >= 0, "AdvanceTime: seconds must be a number >= 0")
  local target = M.time + seconds
  for _ = 1, MAX_STEPS do
    local timerIndex = FindDueTimer(target)
    local group, groupEnd = FindDueGroup(target)
    if not timerIndex and not group then
      M.time = target
      return
    end
    if timerIndex and (not group or M.timers[timerIndex].due <= groupEnd) then
      local timer = table.remove(M.timers, timerIndex)
      if timer.due > M.time then M.time = timer.due end
      timer.fn()
    else
      if groupEnd > M.time then M.time = groupEnd end
      FinishGroup(group)
    end
  end
  error("AdvanceTime: more than " .. MAX_STEPS .. " timers/animations ran; runaway loop?")
end

---------------------------------------------------------------------------
-- Install / reset
---------------------------------------------------------------------------
function M.Reset()
  for _, name in ipairs(INSTALLED) do _G[name] = nil end
  for _, name in ipairs(namedGlobals) do _G[name] = nil end
  namedGlobals = {}
  M.frames, M.chat, M.inCombat, M.time = {}, {}, false, 0
  M.timers, M.animationGroups, timerSeq = {}, {}, 0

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
  _G.C_AddOns = {
    GetAddOnMetadata = function(name, field)
      if name == ADDON_NAME then return M.TocMetadata(field) end
    end,
  }
  _G.C_Timer = {
    After = TimerAfter, -- queued; run them with M.AdvanceTime(seconds)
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

--- Returns the trimmed value of the `## <field>: <value>` TOC line, or nil.
function M.TocMetadata(field)
  for line in io.lines(TOC_PATH) do
    local key, value = line:match("^##%s*([^:]-)%s*:%s*(.-)%s*$")
    if key == field then return value end
  end
  return nil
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
