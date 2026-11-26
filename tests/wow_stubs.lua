-- Minimal fakes of the WoW Forever client API, plus a loader that runs the addon
-- the way the client does (TOC order, `addonName, ns` varargs).
--
-- Usage in a spec:
--   local wow = require("tests.wow_stubs")
--   local ns = wow.LoadAddon({ savedVariables = { CouchcraftDB = {...} } })
--   wow.FireEvent("ADDON_LOADED", "Couchcraft")
--   wow.AdvanceTime(5)        -- runs C_Timer.After callbacks that come due
--   wow.FinishAnimations()    -- completes every playing animation group
--   wow.InstallGamepadUI()    -- controller UI fakes + Blizzard's real TabIndicators.lua,
--                             -- loaded at test time from the local UI export (see
--                             -- M.BlizzardUIPath); returns false if the export is missing
--   wow.InstallSettings()     -- fake Blizzard Settings API; assertions via wow.settingsUI
--   wow.HasBlizzardUI()       -- tests needing the real component call pending() when false
--   wow.PressBumper("RIGHT")  -- a bumper press through Couchcraft's override binding
--   wow.PressKey("PAD1")      -- any key through an override binding (down click, then up click)
--   wow.MakeAuctionHouse()    -- fake AuctionHouseFrame with a BuyDialog (wow.MakeBuyDialog)
--   wow.inSecureClick         -- true while a SecureActionButtonTemplate "click" action runs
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
  -- Atlas lookup and the Buy dialog button-text globals (spec 007).
  "C_Texture", "AUCTION_HOUSE_DIALOG_BUY_NOW", "CANCEL", "OKAY",
  "CouchcraftDB", "CouchcraftCharDB", "SLASH_COUCHCRAFT1",
  -- Controller UI; only present after M.InstallGamepadUI(). The two mixins are defined by
  -- Blizzard's TabIndicators.lua when it's loaded from the export.
  "GamepadTabIndicatorsMixin", "GamepadTabIndicatorButtonMixin", "GamepadMode", "EventRegistry",
  "C_InputInterfaceStyle", "Enum", "PanelTemplates_GetSelectedTab", "GlueTemplates_GetSelectedTab",
  "InGlue", "SmartNavigation_MarkFrameIgnored", "GAMEPAD_SHOULDER_LEFT", "GAMEPAD_SHOULDER_RIGHT",
  -- Override bindings (always installed) and input icons (only after M.InstallInputIcons()).
  "SetOverrideBindingClick", "ClearOverrideBindings", "GetBindingAction",
  "InputIconTextureSetUtility", "InputIconTextureState",
  -- Settings API; only present after M.InstallSettings().
  "Settings", "CreateSettingsListSectionHeaderInitializer",
  -- Auction House fakes; only present after M.MakeAuctionHouse().
  "C_AuctionHouse", "AuctionHouseFrame",
}

M.frames = {}          -- every frame created via CreateFrame
M.chat = {}            -- every message sent to DEFAULT_CHAT_FRAME
M.inCombat = false     -- toggle to simulate combat lockdown
M.time = 0             -- value returned by GetTime()
M.timers = {}          -- pending C_Timer.After callbacks: { due, seq, fn }
M.animationGroups = {} -- every group created via CreateAnimationGroup
M.loadedAddOns = {}    -- addon names C_AddOns.IsAddOnLoaded reports as loaded (tests set these)
M.bindingCalls = {}    -- GamepadMode binding activations: { kind, group, inCombat }
M.bindingGroupsCreated = 0
M.activeBindingGroups = {} -- binding groups currently activated, oldest first
M.inputStyle = "Mkb"
M.overrideBindings = {} -- owner -> key -> { button, mouse, priority }
M.overrideCalls = {}    -- every SetOverrideBindingClick/ClearOverrideBindings: { kind, owner, key, button, inCombat }
M.blocked = {}          -- protected calls made in combat (the client's ADDON_ACTION_BLOCKED); not applied
M.secureClicks = {}     -- every click delegated by a secure "click" action: { button, target, mouse, inCombat }
M.inSecureClick = false -- true while a secure "click" action is clicking its clickbutton
M.auctionHouseAPIReads = {} -- every C_AuctionHouse key read since MakeAuctionHouse (Couchcraft's reads only)
M.actionButtonUseKeyDown = true -- the ActionButtonUseKeyDown CVar (used when useOnKeyDown is unset)

-- Atlas names C_Texture.GetAtlasInfo knows (tests add or remove names); Reset restores the default.
local FOOTER_ATLASES = { "gamepad-footer-slot-bg", "gamepad-footer-slot-frameneutral" }
local function DefaultAtlases()
  local set = {}
  for _, atlas in ipairs(FOOTER_ATLASES) do set[atlas] = true end
  return set
end
M.knownAtlases = DefaultAtlases()

local timerSeq = 0
local bindingSeq = 0 -- order of SetOverrideBindingClick calls (same-priority ties: last set wins)
-- binding record -> its sequence number; kept off the record so wow.overrideBindings stays as it was.
local bindingOrder = setmetatable({}, { __mode = "k" })
local namedGlobals = {} -- names set in _G by CreateFrame/CreateFontString; cleared on Reset

local function SetNamedGlobal(name, object)
  if name then
    _G[name] = object
    namedGlobals[#namedGlobals + 1] = name
  end
end

--- Protected frames (SecureActionButtonTemplate) can't be changed by addon code in combat: the
--  call is recorded in M.blocked (the client's ADDON_ACTION_BLOCKED) and not applied.
local function Blocked(frame, method)
  if not (frame.protected and M.inCombat) then return false end
  M.blocked[#M.blocked + 1] = { kind = method, frame = frame, inCombat = true }
  return true
end

---------------------------------------------------------------------------
-- Region methods shared by frames and font strings
---------------------------------------------------------------------------
local Region = {}

--- Normalizes like the client: SetPoint(point), SetPoint(point, x, y),
--  SetPoint(point, relativeTo[, relativePoint[, x, y]]). Missing relativeTo is the
--  parent, missing relativePoint repeats point, missing offsets are 0.
function Region:SetPoint(point, a2, a3, a4, a5)
  if Blocked(self, "SetPoint") then return end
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
--- Records the region to fill (the parent when omitted).
function Region:SetAllPoints(relativeTo)
  if Blocked(self, "SetAllPoints") then return end
  self.allPoints = relativeTo or self.parent
end
function Region:ClearAllPoints()
  if Blocked(self, "ClearAllPoints") then return end
  self.points = {}
end
function Region:GetNumPoints() return #self.points end
function Region:GetPoint(index) return unpack(self.points[index or 1] or {}) end
function Region:Show() self.shown = true end
function Region:Hide() self.shown = false end
function Region:IsShown() return self.shown end
--- Like the client's SetShown(shown): Show() or Hide() (so frames fire OnShow/OnHide).
function Region:SetShown(shown)
  if shown then self:Show() else self:Hide() end
end
--- Shown, and every parent shown (like the client).
function Region:IsVisible()
  if not self.shown then return false end
  local parent = self.parent
  if parent and not parent:IsVisible() then return false end
  return true
end
function Region:GetName() return self.name end
function Region:SetID(id) self.id = id end
function Region:GetID() return self.id or 0 end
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
local Texture = setmetatable({}, { __index = Region })
Texture.__index = Texture
--- Like the client's SetAtlas(atlas[, useAtlasSize]): records both.
function Texture:SetAtlas(atlas, useAtlasSize) self.atlas, self.useAtlasSize = atlas, useAtlasSize end
--- Records the colour; a solid colour replaces any atlas, like the client.
function Texture:SetColorTexture(r, g, b, a)
  self.colorTexture = { r, g, b, a }
  self.atlas = nil
end
function Texture:GetAtlas() return self.atlas end
function Texture.GetObjectType() return "Texture" end

local FontString = setmetatable({}, { __index = Region })
FontString.__index = FontString

function FontString:SetText(text) self.text = text end
function FontString:GetText() return self.text end
--- A fixed 6 per character (0 for nil or empty), so tests can predict layouts.
function FontString:GetStringWidth()
  if type(self.text) ~= "string" then return 0 end
  return 6 * #self.text
end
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
function Frame:SetFrameLevel(level) self.frameLevel = level end
function Frame:GetFrameLevel() return self.frameLevel end
function Frame:SetClampedToScreen(clamped) self.clamped = clamped and true or false end
function Frame:IsClampedToScreen() return self.clamped == true end

--- Chains `fn` after any existing script, like the client.
function Frame:HookScript(name, fn)
  local original = self.scripts[name]
  self.scripts[name] = function(...)
    if original then original(...) end
    fn(...)
  end
end

--- Frame plus every descendant frame, depth first.
local function CollectTree(frame, list)
  list[#list + 1] = frame
  for _, child in ipairs(frame.children) do CollectTree(child, list) end
  return list
end

--- Shows or hides `frame`, then fires OnShow/OnHide on it and every descendant whose
--  effective visibility changed, like the client.
local function SetShown(frame, shown)
  local tree = CollectTree(frame, {})
  local before = {}
  for i, f in ipairs(tree) do before[i] = f:IsVisible() end
  frame.shown = shown
  for i, f in ipairs(tree) do
    local now = f:IsVisible()
    if now ~= before[i] then
      local handler = f.scripts[now and "OnShow" or "OnHide"]
      if handler then handler(f) end
    end
  end
end
function Frame:Show()
  if Blocked(self, "Show") then return end
  SetShown(self, true)
end
function Frame:Hide()
  if Blocked(self, "Hide") then return end
  SetShown(self, false)
end

function Frame:SetAttribute(name, value)
  if Blocked(self, "SetAttribute") then return end
  self.attributes[name] = value
end
function Frame:GetAttribute(name) return self.attributes[name] end

--- Moves the frame under `parent` (nil: no parent), keeping the children lists in step.
function Frame:SetParent(parent)
  if Blocked(self, "SetParent") then return end
  local old = self.parent
  if old and old.children then
    for i, child in ipairs(old.children) do
      if child == self then table.remove(old.children, i) break end
    end
  end
  self.parent = parent
  if parent and parent.children then parent.children[#parent.children + 1] = self end
end

--- One click as the client delivers it: PreClick, OnClick, then PostClick.
local function RunClick(button, mouseButton, down)
  local scripts = button.scripts
  if scripts.PreClick then scripts.PreClick(button, mouseButton, down) end
  if scripts.OnClick then scripts.OnClick(button, mouseButton, down) end
  if scripts.PostClick then scripts.PostClick(button, mouseButton, down) end
end

local Button = setmetatable({}, { __index = Frame })
Button.__index = Button

--- Like the client's Click([mouseButton[, down]]): PreClick, OnClick, PostClick, as a left
--  click by default. A disabled button ignores it.
function Button:Click(mouseButton, down)
  if not self.enabled then return end
  if self.frameType == "CheckButton" then self.checked = not self.checked end
  RunClick(self, mouseButton or "LeftButton", down and true or false)
end
--- Records which clicks the button reacts to, e.g. { "LeftButtonDown", "LeftButtonUp" }.
function Button:RegisterForClicks(...) self.registeredClicks = { ... } end
function Button:SetEnabled(enabled)
  if enabled then self:Enable() else self:Disable() end
end
function Button:Enable() self.enabled = true end
function Button:Disable() self.enabled = false end
function Button:IsEnabled() return self.enabled end
function Button:SetText(text) self.text = text end
function Button:GetText() return self.text end

local CheckButton = setmetatable({}, { __index = Button })
CheckButton.__index = CheckButton
function CheckButton:SetChecked(checked) self.checked = checked and true or false end
function CheckButton:GetChecked() return self.checked end

local FRAME_CLASSES = { Frame = Frame, Button = Button, CheckButton = CheckButton }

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

function Frame:CreateTexture(name, layer)
  local texture = setmetatable({
    name = name, layer = layer, parent = self, points = {}, shown = true, alpha = 1,
  }, Texture)
  self.textures = self.textures or {}
  self.textures[#self.textures + 1] = texture
  SetNamedGlobal(name, texture)
  return texture
end

local function RawFrame(frameType, name, parent)
  local class = FRAME_CLASSES[frameType]
  assert(class, "CreateFrame: unknown frame type " .. tostring(frameType))
  local frame = setmetatable({
    frameType = frameType, name = name, parent = parent,
    events = {}, scripts = {}, shown = true, frameLevel = 0,
    points = {}, fontStrings = {}, alpha = 1, mouseEnabled = false, strata = "MEDIUM",
    enabled = true, checked = false, children = {}, attributes = {},
  }, class)
  if parent and parent.children then parent.children[#parent.children + 1] = frame end
  M.frames[#M.frames + 1] = frame
  SetNamedGlobal(name, frame)
  return frame
end

local function ApplyMixin(frame, mixin)
  for key, value in pairs(mixin or {}) do frame[key] = value end
end

--- One indicator button: the real GamepadTabIndicatorButtonMixin (loaded from the export)
--  with OnClick wired to its method, plus small fakes of the icon methods the mixin calls
--  (SetDisabled/SetPressable record `pressable`, SetInputKey records `inputKey`).
local function NewTabButton(name, parent, offset)
  local button = RawFrame("Button", name, parent)
  button.pressable, button.offset = true, offset
  function button:SetDisabled() self.pressable = false end
  function button:SetPressable() self.pressable = true end
  function button:SetInputKey(key) self.inputKey = key end
  ApplyMixin(button, _G.GamepadTabIndicatorButtonMixin)
  button.scripts.OnClick = function(self, ...) self:OnClick(...) end
  return button
end

--- Builds GamepadTabIndicatorsTemplate around the real GamepadTabIndicatorsMixin: mixin
--  methods, named Left/Right buttons with offsets -1/1, then OnLoad, with OnShow/OnHide
--  wired to the mixin. Like the client, OnShow fires at creation when the new frame is
--  effectively visible.
local function ApplyTabIndicatorsTemplate(frame, name)
  ApplyMixin(frame, _G.GamepadTabIndicatorsMixin)
  frame.LeftTabButton = NewTabButton(name and (name .. "LeftTabButton"), frame, -1)
  frame.RightTabButton = NewTabButton(name and (name .. "RightTabButton"), frame, 1)
  frame.scripts.OnShow = function(self) self:OnShow() end
  frame.scripts.OnHide = function(self) self:OnHide() end
  frame:OnLoad()
  if frame:IsVisible() then frame.scripts.OnShow(frame) end
end

--- The client's secure "click" action, emulated (behaviour read in Blizzard's SecureTemplates.lua,
--  not copied): act only on the press that the useOnKeyDown attribute selects (the
--  ActionButtonUseKeyDown CVar when unset; down when true, up when false); then, for
--  type "click", click the clickbutton attribute's frame if it has Click. M.inSecureClick is
--  true while that click runs, and each one is recorded in M.secureClicks.
local function SecureActionOnClick(self, mouseButton, down)
  local useOnKeyDown = self.attributes.useOnKeyDown
  if useOnKeyDown == nil then useOnKeyDown = M.actionButtonUseKeyDown end
  local acts = (down and useOnKeyDown) or (not down and not useOnKeyDown)
  if not acts or self.attributes.type ~= "click" then return end
  local target = self.attributes.clickbutton
  if type(target) ~= "table" or type(target.Click) ~= "function" then return end
  M.secureClicks[#M.secureClicks + 1] = { button = self, target = target, mouse = mouseButton, inCombat = M.inCombat }
  M.inSecureClick = true
  local ok, err = pcall(target.Click, target, mouseButton)
  M.inSecureClick = false
  if not ok then error(err, 0) end
end

--- Applies one inherited template; unknown names error like the client.
local function ApplyTemplate(frame, template, name)
  if template == "GamepadTabIndicatorsTemplate" and _G.GamepadTabIndicatorsMixin then
    ApplyTabIndicatorsTemplate(frame, name)
  elseif template == "SmartNavigationIgnoredTemplate" then -- key-value only, like the client's
    frame.smartNavigationIgnored = true
  elseif template == "SecureActionButtonTemplate" then
    -- Like the client's template (SecureFrameTemplate + OnClick only), it registers no clicks:
    -- the plain "LeftButtonUp" default applies until the addon calls RegisterForClicks.
    frame.protected = true
    frame.scripts.OnClick = SecureActionOnClick
  else
    return false
  end
  return true
end

--- `template` may be a comma-separated list, like the client's. Every name is checked before
--  the frame is created, so an unknown one creates nothing.
local function NewFrame(frameType, name, parent, template)
  if template == nil then return RawFrame(frameType, name, parent) end
  local names = {}
  for part in tostring(template):gmatch("[^,]+") do
    local trimmed = part:gsub("^%s+", ""):gsub("%s+$", "")
    local known = trimmed == "SmartNavigationIgnoredTemplate" or trimmed == "SecureActionButtonTemplate"
      or (trimmed == "GamepadTabIndicatorsTemplate" and _G.GamepadTabIndicatorsMixin ~= nil)
    if not known then
      error("CreateFrame: Couldn't find inherited node \"" .. trimmed .. "\"", 2)
    end
    names[#names + 1] = trimmed
  end
  local frame = RawFrame(frameType, name, parent)
  frame.template, frame.templates = template, names
  for _, templateName in ipairs(names) do ApplyTemplate(frame, templateName, name) end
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

--- Runs OnUpdate(frame, elapsed) once on every visible frame that has one, like one client frame
--  update of `elapsed` seconds. wow.AdvanceTime calls it once at the end with the whole step.
function M.RunOnUpdate(elapsed)
  local due = {}
  for _, frame in ipairs(M.frames) do
    if frame.scripts.OnUpdate and frame:IsVisible() then due[#due + 1] = frame end
  end
  for _, frame in ipairs(due) do
    local handler = frame.scripts.OnUpdate
    if handler then handler(frame, elapsed) end
  end
end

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
      M.RunOnUpdate(seconds)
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
-- Override bindings (protected in combat: calls made then are recorded as blocked)
---------------------------------------------------------------------------
local function RecordOverride(kind, owner, key, button)
  local call = { kind = kind, owner = owner, key = key, button = button, inCombat = M.inCombat }
  M.overrideCalls[#M.overrideCalls + 1] = call
  if M.inCombat then
    M.blocked[#M.blocked + 1] = call
    return false
  end
  return true
end

local function SetOverrideBindingClick(owner, isPriority, key, buttonName, mouseButton)
  assert(type(owner) == "table", "SetOverrideBindingClick: owner must be a frame")
  assert(type(key) == "string" and type(buttonName) == "string", "SetOverrideBindingClick: key and button name")
  if not RecordOverride("set", owner, key, buttonName) then return end
  M.overrideBindings[owner] = M.overrideBindings[owner] or {}
  bindingSeq = bindingSeq + 1
  local binding = { button = buttonName, mouse = mouseButton, priority = isPriority and true or false }
  bindingOrder[binding] = bindingSeq
  M.overrideBindings[owner][key] = binding
end

local function ClearOverrideBindings(owner)
  assert(type(owner) == "table", "ClearOverrideBindings: owner must be a frame")
  if not RecordOverride("clear", owner) then return end
  M.overrideBindings[owner] = nil
end

--- The override bound to `key` (priority bindings first; among equals, the most recently set), or nil.
local function FindOverride(key)
  local found
  for _, keys in pairs(M.overrideBindings) do
    local binding = keys[key]
    if binding and (not found or (binding.priority and not found.priority)
      or (binding.priority == found.priority and bindingOrder[binding] > bindingOrder[found])) then
      found = binding
    end
  end
  return found
end

--- Like the client's GetBindingAction(key, checkOverride): with checkOverride, the winning
--  override's action ("CLICK <button>:<mouseButton>"); otherwise, or when nothing is bound, ""
--  (the stubs model no normal key bindings).
local function GetBindingAction(key, checkOverride)
  local override = checkOverride and FindOverride(key)
  if not override then return "" end
  return "CLICK " .. override.button .. ":" .. (override.mouse or "LeftButton")
end

---------------------------------------------------------------------------
-- Install / reset
---------------------------------------------------------------------------
local function NewSettingsUI()
  return { categories = {}, addOnCategories = {}, settings = {}, opened = {} }
end
M.settingsUI = NewSettingsUI()

function M.Reset()
  for _, name in ipairs(INSTALLED) do _G[name] = nil end
  table.wipe = nil -- installed by InstallGamepadUI
  for _, name in ipairs(namedGlobals) do _G[name] = nil end
  namedGlobals = {}
  M.frames, M.chat, M.inCombat, M.time = {}, {}, false, 0
  M.timers, M.animationGroups, timerSeq = {}, {}, 0
  M.loadedAddOns, M.bindingCalls, M.bindingGroupsCreated, M.inputStyle = {}, {}, 0, "Mkb"
  M.activeBindingGroups = {}
  M.overrideBindings, M.overrideCalls, M.blocked, bindingSeq = {}, {}, {}, 0
  M.secureClicks, M.inSecureClick, M.actionButtonUseKeyDown = {}, false, true
  M.auctionHouseAPIReads = {}
  M.settingsUI = NewSettingsUI()
  M.knownAtlases = DefaultAtlases()

  _G.CreateFrame = NewFrame
  _G.C_Texture = {
    -- nil for an unknown atlas, like the client (MayReturnNothing).
    GetAtlasInfo = function(atlas)
      if M.knownAtlases[atlas] then return { width = 64, height = 64 } end
    end,
  }
  _G.AUCTION_HOUSE_DIALOG_BUY_NOW, _G.CANCEL, _G.OKAY = "Buy Now", "Cancel", "Okay"
  _G.SetOverrideBindingClick = SetOverrideBindingClick
  _G.ClearOverrideBindings = ClearOverrideBindings
  _G.GetBindingAction = GetBindingAction
  _G.UIParent = RawFrame("Frame", "UIParent")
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
    assert(type(original) == "function", "hooksecurefunc: " .. tostring(name) .. " is not a function")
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
    -- Returns loadedOrLoading, loaded like the modern client.
    IsAddOnLoaded = function(name)
      local loaded = M.loadedAddOns[name] and true or false
      return loaded, loaded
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
-- Controller UI: GamepadMode/EventRegistry fakes, plus Blizzard's real tab indicators
-- component loaded from the local UI export (never copied into this repo)
---------------------------------------------------------------------------
local BLIZZARD_UI_ENV = "COUCHCRAFT_BLIZZARD_UI"
local BLIZZARD_UI_DEFAULT = "/Applications/World of Warcraft/_forever_/BlizzardInterfaceCode/Interface/AddOns"
local TAB_INDICATORS_FILE = "Blizzard_GamepadSharedUtility/Tab/TabIndicators.lua"

--- Message for tests that skip because the export is missing.
M.BLIZZARD_UI_MISSING = "Blizzard UI export not found; set " .. BLIZZARD_UI_ENV

--- Folder of the Blizzard UI export (".../BlizzardInterfaceCode/Interface/AddOns"): the
--  COUCHCRAFT_BLIZZARD_UI environment variable if set and non-empty, else the default install.
function M.BlizzardUIPath()
  local path = os.getenv(BLIZZARD_UI_ENV)
  if path == nil or path == "" then path = BLIZZARD_UI_DEFAULT end
  return (path:gsub("/+$", ""))
end

local function TabIndicatorsPath()
  return M.BlizzardUIPath() .. "/" .. TAB_INDICATORS_FILE
end

--- True when the export's TabIndicators.lua is readable, i.e. InstallGamepadUI can load
--  the real GamepadTabIndicatorsMixin.
function M.HasBlizzardUI()
  local file = io.open(TabIndicatorsPath(), "r")
  if not file then return false end
  file:close()
  return true
end

local function RecordBinding(kind, group)
  M.bindingCalls[#M.bindingCalls + 1] = { kind = kind, group = group, inCombat = M.inCombat }
end

local function NewBindingGroup()
  M.bindingGroupsCreated = M.bindingGroupsCreated + 1
  local group = { buttonBindings = {} }
  --- Records key -> button frame name; the client looks the frame up by name when pressed.
  function group:AddButtonBinding(key, buttonName)
    assert(type(buttonName) == "string", "AddButtonBinding: button frame name must be a string")
    self.buttonBindings[key] = buttonName
  end
  return group
end

local function RemoveActiveGroup(group)
  for i, g in ipairs(M.activeBindingGroups) do
    if g == group then table.remove(M.activeBindingGroups, i) return end
  end
end

--- Pushes `group` on top of the active stack; an already-active group moves to the top.
local function ActivateGroup(group)
  RecordBinding("activate", group)
  RemoveActiveGroup(group)
  M.activeBindingGroups[#M.activeBindingGroups + 1] = group
end

local function DeactivateGroup(group)
  RecordBinding("deactivate", group)
  RemoveActiveGroup(group)
end

--- Runs the export's TabIndicators.lua in the global environment, which defines
--  GamepadTabIndicatorsMixin and GamepadTabIndicatorButtonMixin. Returns true if loaded.
local function LoadBlizzardTabIndicators()
  if not M.HasBlizzardUI() then return false end
  local chunk = assert(loadfile(TabIndicatorsPath()))
  chunk()
  return true
end

--- Installs fakes of the controller UI the addon reads (GamepadMode, EventRegistry,
--  C_InputInterfaceStyle, Enum, PanelTemplates_GetSelectedTab) and the globals Blizzard's
--  TabIndicators.lua needs, then loads that real file from the export if it's present.
--  Returns true when GamepadTabIndicatorsMixin is available; without the export the
--  template stays missing. Not installed by Reset, so the default is "the component is missing".
function M.InstallGamepadUI()
  local callbacks = {}
  _G.GAMEPAD_SHOULDER_LEFT, _G.GAMEPAD_SHOULDER_RIGHT = "PADLSHOULDER", "PADRSHOULDER"
  _G.GamepadMode = {
    FrameControlsManager = {
      focusedFrame = nil,
      isUIFocused = false,
      GetActiveFrame = function(self) return self.focusedFrame end,
    },
    CreateBindingGroup = NewBindingGroup,
    ActivateBindingGroup = ActivateGroup,
    DeactivateBindingGroup = DeactivateGroup,
  }
  -- Callbacks are keyed by owner per event; registering again replaces the function.
  _G.EventRegistry = {
    RegisterCallback = function(_, event, fn, owner)
      assert(type(event) == "string", "RegisterCallback: event must be a string")
      assert(type(fn) == "function", "RegisterCallback: callback must be a function")
      assert(owner ~= nil, "RegisterCallback: owner is required")
      callbacks[event] = callbacks[event] or {}
      for _, entry in ipairs(callbacks[event]) do
        if entry.owner == owner then entry.fn = fn return end
      end
      table.insert(callbacks[event], { fn = fn, owner = owner })
    end,
    UnregisterCallback = function(_, event, owner)
      for i, entry in ipairs(callbacks[event] or {}) do
        if entry.owner == owner then table.remove(callbacks[event], i) return end
      end
    end,
    TriggerEvent = function(_, event, ...)
      for _, entry in ipairs(callbacks[event] or {}) do entry.fn(entry.owner, ...) end
    end,
  }
  _G.Enum = { InputDeviceInterfaceType = { Mkb = 0, Gamepad = 1 } }
  _G.C_InputInterfaceStyle = {
    GetCurrentStyle = function() return _G.Enum.InputDeviceInterfaceType[M.inputStyle] end,
  }
  _G.PanelTemplates_GetSelectedTab = function(frame) return frame.selectedTab end
  _G.GlueTemplates_GetSelectedTab = function(frame) return frame.selectedTab end
  _G.InGlue = function() return false end -- tests run in-game UI, never the login screen
  -- The client stores this as a secure value on the frame; tests read the plain field.
  _G.SmartNavigation_MarkFrameIgnored = function(frame, dontPropagate)
    if dontPropagate then
      frame.smartNavigationIgnoredDontPropagate = true
    else
      frame.smartNavigationIgnored = true
    end
  end
  table.wipe = _G.wipe
  return LoadBlizzardTabIndicators()
end

local function CallOptional(frame, method)
  if frame and type(frame[method]) == "function" then frame[method](frame) end
end

--- Mirrors the FrameControlsManager: when the frame changes, the old frame's UnfocusGamepad
--  runs while focusedFrame still points at it (even if the UI was already unfocused, so a
--  frame can be unfocused twice), then the state changes, the new frame's FocusGamepad runs,
--  and "Gamepad.RefreshFrameFocus" fires. `SetGamepadFocus(sameFrame, false)` is
--  SetUIFocusState(false): UnfocusGamepad runs if the UI was focused, focusedFrame is kept.
function M.SetGamepadFocus(frame, isUIFocused)
  local manager = _G.GamepadMode.FrameControlsManager
  isUIFocused = isUIFocused and true or false
  local old = manager.focusedFrame
  if old and (frame ~= old or (manager.isUIFocused and not isUIFocused)) then
    CallOptional(old, "UnfocusGamepad")
  end
  local gainsFocus = frame ~= nil and isUIFocused and not (frame == old and manager.isUIFocused)
  if not (frame == old and not isUIFocused) then manager.focusedFrame = frame end
  manager.isUIFocused = isUIFocused
  if gainsFocus then CallOptional(frame, "FocusGamepad") end
  _G.EventRegistry:TriggerEvent("Gamepad.RefreshFrameFocus")
end

--- Clears the manager state without firing any event, like ResetVars when the gamepad UI
--  shuts down on a switch to mouse and keyboard.
function M.ClearGamepadFocusState()
  local manager = _G.GamepadMode.FrameControlsManager
  manager.focusedFrame, manager.isUIFocused = nil, false
end

--- "Gamepad" or "Mkb": what C_InputInterfaceStyle.GetCurrentStyle reports.
function M.SetInputStyle(style)
  assert(style == "Gamepad" or style == "Mkb", "SetInputStyle: Gamepad or Mkb")
  M.inputStyle = style
end

--- Whether the client would deliver this press/release to `button`: only clicks it registered
--  (RegisterForClicks; a plain Button defaults to "LeftButtonUp"; AnyDown/AnyUp cover any button).
local function DeliversClick(button, mouse, down)
  local registered = button.registeredClicks or { "LeftButtonUp" }
  for _, kind in ipairs(registered) do
    if kind == (down and "AnyDown" or "AnyUp") or kind == mouse .. (down and "Down" or "Up") then return true end
  end
  return false
end

--- Presses `key` (e.g. "PAD1") through an override binding (SetOverrideBindingClick, priority
--  bindings first): the bound button gets a down click, then an up click (each PreClick, OnClick,
--  PostClick). Returns whether a button handled it.
function M.PressKey(key)
  local override = FindOverride(key)
  if not override then return false end
  local button = _G[override.button]
  local handler = button and button.scripts.OnClick
  if handler then
    local mouse = override.mouse or "LeftButton"
    if DeliversClick(button, mouse, true) then RunClick(button, mouse, true) end
    if DeliversClick(button, mouse, false) then RunClick(button, mouse, false) end
  end
  return handler ~= nil
end

--- Presses LB ("LEFT") or RB ("RIGHT"). An override binding (SetOverrideBindingClick) wins: its
--  button gets a down click, then an up click (each PreClick, OnClick, PostClick). Otherwise the
--  most recently activated binding group that binds the key looks up its button frame by name
--  and gets OnClick("LeftButton", true).
function M.PressBumper(side)
  assert(side == "LEFT" or side == "RIGHT", "PressBumper: LEFT or RIGHT")
  local overrideKey = side == "LEFT" and "PADLSHOULDER" or "PADRSHOULDER"
  if FindOverride(overrideKey) then return M.PressKey(overrideKey) end
  local key = side == "LEFT" and _G.GAMEPAD_SHOULDER_LEFT or _G.GAMEPAD_SHOULDER_RIGHT
  for i = #M.activeBindingGroups, 1, -1 do
    local name = M.activeBindingGroups[i].buttonBindings[key]
    if name then
      local button = _G[name]
      local handler = button and button.scripts.OnClick
      if handler then handler(button, "LeftButton", true) end
      return true
    end
  end
  return false
end

---------------------------------------------------------------------------
-- Auction House fakes (written from the export's behavior, not copied)
---------------------------------------------------------------------------
-- Shown/enabled per BuyDialog state: { BuyNow shown, BuyNow enabled, Cancel shown, Cancel
-- enabled, Okay shown }. PriceConfirmed/PriceUpdated Buy Now also needs enough money.
local BUY_STATES = {
  WaitingForQuote = { true, false, true, false, false },
  PriceConfirmed = { true, true, true, true, false },
  PriceUpdated = { true, true, true, true, false },
  PriceUnavailable = { false, false, false, false, true },
  Purchasing = { true, false, true, false, false },
  Waiting = { true, false, true, false, false },
}

local function BuyDialogButton(dialog, key, which, text)
  local button = _G.CreateFrame("Button", nil, dialog)
  button:Hide()
  button:SetText(text)
  button:SetScript("OnClick", function(self)
    dialog.clicks[#dialog.clicks + 1] = { button = key, secure = M.inSecureClick, inCombat = M.inCombat }
    if which == "BuyNow" then self:GetParent():BuyNow() else self:GetParent():Cancel() end
  end)
  dialog[key .. "Button"] = button
end

-- The fake deliberately omits BuyNow's 2 s timer and OnHide's CancelCommoditiesPurchase/
-- RefreshSearchResults, so the C_AuctionHouse watch records only Couchcraft's reads.
--- A fake AuctionHouseFrame.BuyDialog: unnamed, hidden, child of `parent`, with BuyNowButton,
--  CancelButton and OkayButton. See SetState for the button states; records `state`, `clicks`
--  and `purchases`. Set `notEnoughMoney` to leave Buy Now disabled when a price is shown.
--  Frame level 1000, as the dialog template sets it.
function M.MakeBuyDialog(parent)
  local dialog = _G.CreateFrame("Frame", nil, parent)
  dialog:SetFrameLevel(1000)
  dialog:Hide()
  dialog.clicks, dialog.purchases = {}, 0
  BuyDialogButton(dialog, "BuyNow", "BuyNow", _G.AUCTION_HOUSE_DIALOG_BUY_NOW)
  BuyDialogButton(dialog, "Cancel", "Cancel", _G.CANCEL)
  BuyDialogButton(dialog, "Okay", "Cancel", _G.OKAY)
  function dialog:SetState(name)
    self.state = name
    local row = BUY_STATES[name]
    if not row then
      self:Hide()
      return
    end
    local canBuy = row[2]
    if (name == "PriceConfirmed" or name == "PriceUpdated") and self.notEnoughMoney then canBuy = false end
    self.BuyNowButton:SetShown(row[1])
    self.BuyNowButton:SetEnabled(canBuy)
    self.CancelButton:SetShown(row[3])
    self.CancelButton:SetEnabled(row[4])
    self.OkayButton:SetShown(row[5])
    self.OkayButton:SetEnabled(true)
  end
  function dialog:BuyNow()
    self:SetState("Purchasing")
    self.purchases = self.purchases + 1
  end
  function dialog:Cancel() self:Hide() end
  --- Stands in for AuctionHouseFrame:StartCommoditiesPurchase.
  function dialog:StartPurchase()
    local ah = self:GetParent()
    if ah and ah.StartCommoditiesPurchase then return ah:StartCommoditiesPurchase() end
    self:SetState("WaitingForQuote")
    self:Show()
  end
  return dialog
end

-- Modes with a tab; "CommoditiesBuy" (a commodity purchase) has none, so selectedTab stays Buy.
local AH_MODES = { "Buy", "ItemSell", "Auctions" }

--- Installs a fake AuctionHouseFrame (a child of UIParent) with three tabs, SetDisplayMode
--  (a mode change hides BuyDialog) and BuyDialog. Also installs a C_AuctionHouse whose every
--  read is recorded in M.auctionHouseAPIReads (the fake dialog never reads it).
function M.MakeAuctionHouse()
  M.auctionHouseAPIReads = {}
  _G.C_AuctionHouse = setmetatable({}, { __index = function(_, key)
    M.auctionHouseAPIReads[#M.auctionHouseAPIReads + 1] = key
    return function() end
  end })
  local frame = _G.CreateFrame("Frame", "AuctionHouseFrame", _G.UIParent)
  frame.Tabs = {}
  function frame:SetDisplayMode(mode)
    if self.displayMode == mode then return end
    self.displayMode = mode
    for i, tabMode in ipairs(AH_MODES) do
      if tabMode == mode then self.selectedTab = i end
    end
    self.BuyDialog:Hide()
  end
  function frame:GetDisplayMode() return self.displayMode end
  --- Like AuctionHouseFrameMixin:StartCommoditiesPurchase: CommoditiesBuy mode, then the dialog.
  function frame:StartCommoditiesPurchase()
    self:SetDisplayMode("CommoditiesBuy")
    self.BuyDialog:SetState("WaitingForQuote")
    self.BuyDialog:Show()
  end
  for i, mode in ipairs(AH_MODES) do
    local tab = _G.CreateFrame("Button", nil, frame)
    tab.displayMode = mode
    tab:SetScript("OnClick", function(self) frame:SetDisplayMode(self.displayMode) end)
    frame.Tabs[i] = tab
  end
  frame.BuyDialog = M.MakeBuyDialog(frame)
  frame:SetScript("OnShow", function(self) self:SetDisplayMode("Buy") end)
  frame:SetDisplayMode("Buy")
  return frame
end

--- Installs fakes of the controller icon lookup: InputIconTextureState (Normal/Disabled only)
--  and InputIconTextureSetUtility.GetActiveInputIconButtonTextures(key), which returns made-up
--  atlas names "test-<key>-normal" / "test-<key>-disabled". Not installed by Reset, so the
--  default is "no icon lookup" (Couchcraft's text fallback).
function M.InstallInputIcons()
  _G.InputIconTextureState = { Normal = 1, Disabled = 5 }
  _G.InputIconTextureSetUtility = {
    GetActiveInputIconButtonTextures = function(key)
      assert(type(key) == "string", "GetActiveInputIconButtonTextures: key must be a string")
      return { [1] = "test-" .. key .. "-normal", [5] = "test-" .. key .. "-disabled" }
    end,
  }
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

---------------------------------------------------------------------------
-- Settings API (only after M.InstallSettings())
---------------------------------------------------------------------------

local function NewInitializer(kind, name, tooltip, setting)
  local init = { kind = kind }
  local predicates = {}
  function init.GetName() return name end
  function init.GetTooltip() return tooltip end
  function init.GetSetting() return setting end
  function init:GetParentInitializer() return self.parent end
  function init.AddModifyPredicate(_, fn)
    assert(type(fn) == "function", "AddModifyPredicate: predicate must be a function")
    predicates[#predicates + 1] = fn
  end
  function init:SetParentInitializer(parent, predicate)
    assert(parent ~= nil and parent ~= self, "SetParentInitializer: invalid parent")
    self.parent = parent
    if predicate then self:AddModifyPredicate(predicate) end
  end
  function init.EvaluateModifyPredicates()
    for _, fn in ipairs(predicates) do
      if not fn() then return false end
    end
    return true
  end
  return init
end

local function RegisterAddOnSetting(category, variable, variableKey, variableTbl, variableType, name, defaultValue)
  -- Checks all seven slots (ipairs would stop at the first nil). Unlike the client, this doesn't
  -- derive variableType from defaultValue when it's nil: callers pass Settings.VarType explicitly.
  local args = { category, variable, variableKey, variableTbl, variableType, name, defaultValue }
  for i = 1, 7 do
    assert(type(args[i]) ~= "function", "RegisterAddOnSetting: function arguments are not allowed")
  end
  assert(type(variableTbl) == "table", "RegisterAddOnSetting: variableTbl must be a table")
  assert(not M.settingsUI.settings[variable],
    "RegisterAddOnSetting: variable already registered: " .. tostring(variable))
  if variableTbl[variableKey] == nil then variableTbl[variableKey] = defaultValue end
  local callbacks = {}
  local setting = {}
  function setting.GetVariable() return variable end
  function setting.GetVariableType() return variableType end
  function setting.GetName() return name end
  function setting.GetValue() return variableTbl[variableKey] end
  function setting.SetValueChangedCallback(_, fn)
    assert(type(fn) == "function", "SetValueChangedCallback: callback must be a function")
    callbacks[#callbacks + 1] = fn
  end
  function setting:SetValue(value)
    assert(type(value) == variableType, "SetValue: expected " .. tostring(variableType) .. ", got " .. type(value))
    variableTbl[variableKey] = value
    for _, fn in ipairs(callbacks) do fn(self, value) end
  end
  M.settingsUI.settings[variable] = setting
  return setting
end

--- Installs a fake of Blizzard's Settings API (category/layout, add-on settings, checkbox,
--  section header, parent initializers, OpenToCategory). Faithful where the client is strict:
--  RegisterAddOnSetting rejects function arguments, a non-table variableTbl and duplicate
--  variables, and writes the default only into a nil slot. Not installed by Reset, so the
--  default is "the Settings API is missing". Assertions go through M.settingsUI.
function M.InstallSettings()
  local nextId = 0
  _G.Settings = {
    VarType = { Boolean = "boolean", String = "string", Number = "number" },
    Default = { True = true, False = false },
    RegisterVerticalLayoutCategory = function(name)
      nextId = nextId + 1
      local id = nextId
      local category = {}
      function category.GetID() return id end
      function category.GetName() return name end
      local layout = { initializers = {} }
      function layout:AddInitializer(init) self.initializers[#self.initializers + 1] = init end
      category.layout = layout
      M.settingsUI.categories[#M.settingsUI.categories + 1] = category
      return category, layout
    end,
    RegisterAddOnCategory = function(category)
      M.settingsUI.addOnCategories[#M.settingsUI.addOnCategories + 1] = category
    end,
    RegisterAddOnSetting = RegisterAddOnSetting,
    CreateCheckbox = function(category, setting, tooltip)
      assert(setting:GetVariableType() == "boolean", "CreateCheckbox: setting must be boolean")
      local init = NewInitializer("checkbox", setting:GetName(), tooltip, setting)
      category.layout:AddInitializer(init)
      return init
    end,
    GetSetting = function(variable) return M.settingsUI.settings[variable] end,
    OpenToCategory = function(id, scrollTo)
      M.settingsUI.opened[#M.settingsUI.opened + 1] = { id = id, scrollTo = scrollTo, inCombat = M.inCombat }
    end,
  }
  _G.CreateSettingsListSectionHeaderInitializer = function(name, tooltip)
    return NewInitializer("header", name, tooltip)
  end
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
