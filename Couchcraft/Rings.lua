-- The ring registry (spec 008): creates the player's rings from saved data, applies the
-- "Controller item rings" setting, closes rings when a game window or a cinematic opens, and
-- catches up on everything combat deferred.
--
-- Rules for this file (combat and taint):
--  * Every ring change goes through Ring.lua's instance and module API, which works out of
--    combat only. In combat this file only marks work as pending; PLAYER_REGEN_ENABLED runs it
--    (deferred init, a pending close, a pending settings change, pending rebuilds).
--  * Nothing here shows a ring frame or touches a secure attribute directly.
--  * Window detection is read-only: it reads Blizzard's UI panel areas, the UISpecialFrames name
--    list, the bag state and the world map's shown state, each looked up at call time and skipped
--    when missing. UISpecialFrames names ending in "Tooltip" (and any GameTooltip frame) are
--    skipped: a pinned chat-link tooltip (ItemRefTooltip) stays up until dismissed and isn't a
--    game window, so it must not close every ring. On Forever the game menu is a "center" UI panel (Blizzard's Mainline
--    UIPanelWindows.lua), so the panel check covers it. Couchcraft never adds its own frames to
--    UISpecialFrames (Blizzard's Escape handling would hide them from insecure code).
--  * The window check runs on an unprotected child of each ring frame, so its OnUpdate runs only
--    while that ring is open.
--  * If any API the secure core needs is missing, rings turn off with one chat message and
--    nothing else here runs. A missing macro API doesn't count (only `/cc ring macro` needs it).
local _, ns = ...

local type, ipairs, pairs, pcall = type, ipairs, pairs, pcall
local CreateFrame, InCombatLockdown = CreateFrame, InCombatLockdown
local _G = _G
-- GetUIPanel, UISpecialFrames, IsAnyBagOpen, WorldMapFrame, C_GamePad and the SecureHandler /
-- state driver globals are read at call time: any of them may be missing.

local RingData = ns.RingData

local Rings = {}
ns.Rings = Rings

-- Keys of the rings this version creates (spec 008: ring 1 only). Other valid saved rings are
-- kept but not created.
Rings.CREATABLE = { ["1"] = true }
Rings.UNAVAILABLE_TEXT = "Controller item rings are unavailable on this client."
Rings.WINDOW_POLL = 0.2 -- seconds between window checks while a ring is open
Rings.PANEL_KEYS = { "left", "center", "right", "doublewide", "fullscreen" }

local status = nil   -- nil (not yet), "pending" (init waits for combat to end), "ready", "off"
local registry = {}  -- RingData.Key(id) -> ring
local ordered = {}   -- rings in creation order (init creates them in saved-list order)
local pendingClose, pendingSettings = false, false
local pendingRebuild = {} -- key -> true

---------------------------------------------------------------------------
-- Registry
---------------------------------------------------------------------------
local function KeyOf(id)
  if type(id) ~= "string" or not RingData.IsValidID(id) then
    return nil
  end
  return RingData.Key(id)
end

--- The created ring for `id` (case-insensitive), or nil.
function Rings.Get(id)
  local key = KeyOf(id)
  return key and registry[key] or nil
end

--- Every created ring, in saved-list order (a copy).
function Rings.All()
  local list = {}
  for i, ring in ipairs(ordered) do
    list[i] = ring
  end
  return list
end

--- The usable saved record for `id` (case-insensitive), created or not; nil when there's none.
function Rings.Record(id)
  local charDB = ns.charDB
  if type(charDB) ~= "table" then
    return nil
  end
  return RingData.Find(charDB.rings, id)
end

--- True once rings are set up and usable on this client.
function Rings.IsAvailable()
  return status == "ready"
end

--- Creates a ring from a usable saved record and applies its slices (internal; not player
-- facing). Out of combat only. Returns the ring, or nil in combat, before init, for an invalid
-- record, or when a ring with that ID already exists.
function Rings.CreateRing(record)
  if status ~= "ready" or InCombatLockdown() then
    return nil
  end
  local key = type(record) == "table" and KeyOf(record.id)
  if not key or registry[key] then
    return nil
  end
  local ring = ns.Ring.New(record)
  if not ring then
    return nil
  end
  registry[key] = ring
  ordered[#ordered + 1] = ring
  ring:SetSlices(record.slices)
  local watcher = CreateFrame("Frame", nil, ring.frame)
  watcher:EnableMouse(false)
  watcher.since = 0
  watcher:SetScript("OnShow", function(self) self.since = 0 end)
  watcher:SetScript("OnHide", function() Rings.OnRingHidden() end)
  watcher:SetScript("OnUpdate", function(self, elapsed) Rings.OnWatch(self, elapsed) end)
  return ring
end

--- Asks for a ring's slice attributes to be rebuilt from its saved record at
-- PLAYER_REGEN_ENABLED (for an edit that couldn't apply them).
function Rings.MarkRebuild(id)
  local ring = Rings.Get(id)
  if ring then
    pendingRebuild[ring.key] = true
  end
end

---------------------------------------------------------------------------
-- Settings
---------------------------------------------------------------------------
--- The "Controller item rings" setting (CouchcraftDB.rings.enabled); on unless saved false.
function Rings.IsEnabled()
  local db = ns.db
  local rings = type(db) == "table" and db.rings
  return not (type(rings) == "table" and rings.enabled == false)
end

-- Closes every ring now, or marks the close pending in combat.
local function CloseAll()
  if InCombatLockdown() then
    pendingClose = true
    return
  end
  pendingClose = false
  ns.Ring.CloseAll()
end

--- Applies the setting (out of combat), closing every ring when it's off. In combat it's
-- marked pending for PLAYER_REGEN_ENABLED. Ring contents and macros are kept.
function Rings.SettingsChanged()
  if status ~= "ready" then
    return
  end
  if InCombatLockdown() then
    pendingSettings = true
    return
  end
  pendingSettings = false
  local enabled = Rings.IsEnabled()
  ns.Ring.SetEnabled(enabled)
  if not enabled then
    CloseAll()
  end
end

---------------------------------------------------------------------------
-- Window detection (read-only)
---------------------------------------------------------------------------
local function IsShownFrame(frame)
  return type(frame) == "table" and type(frame.IsShown) == "function" and frame:IsShown() and true
    or false
end

local function AnyPanelOpen()
  local getPanel = GetUIPanel
  if type(getPanel) ~= "function" then
    return false
  end
  for _, key in ipairs(Rings.PANEL_KEYS) do
    if getPanel(key) ~= nil then
      return true
    end
  end
  return false
end

local function IsTooltip(frame)
  return type(frame.GetObjectType) == "function" and frame:GetObjectType() == "GameTooltip"
end

local function AnySpecialFrameShown()
  local names = UISpecialFrames
  if type(names) ~= "table" then
    return false
  end
  for _, name in pairs(names) do
    if type(name) == "string" and not name:find("Tooltip$") then
      local frame = _G[name]
      if IsShownFrame(frame) and not IsTooltip(frame) then
        return true
      end
    end
  end
  return false
end

local function CheckWindows()
  if AnyPanelOpen() or AnySpecialFrameShown() then
    return true
  end
  local anyBag = IsAnyBagOpen
  if type(anyBag) == "function" and anyBag() then
    return true
  end
  return IsShownFrame(WorldMapFrame)
end

--- True when a game window is open (UI panel, special frame, bag or world map). Never raises.
function Rings.IsWindowOpen()
  local ok, open = pcall(CheckWindows)
  return ok and open and true or false
end

--- From a ring's watcher OnHide: once no ring is open, a close marked in combat has nothing left
-- to do, so it's dropped (a ring reopened later in combat isn't shut at PLAYER_REGEN_ENABLED).
function Rings.OnRingHidden()
  for _, ring in ipairs(ordered) do
    if ring:IsOpen() then
      return
    end
  end
  pendingClose = false
end

--- The window check, from a ring's watcher OnUpdate (runs only while that ring is open).
function Rings.OnWatch(watcher, elapsed)
  watcher.since = (watcher.since or 0) + (type(elapsed) == "number" and elapsed or 0)
  if watcher.since < Rings.WINDOW_POLL then
    return
  end
  watcher.since = 0
  if Rings.IsWindowOpen() then
    CloseAll()
  end
end

---------------------------------------------------------------------------
-- Init
---------------------------------------------------------------------------
local REQUIRED_GLOBALS = {
  "SecureHandlerWrapScript", "SecureHandlerExecute", "SecureHandlerSetFrameRef",
  "RegisterStateDriver", "CreateFrame",
}

local function HasRequiredAPIs()
  for _, name in ipairs(REQUIRED_GLOBALS) do
    if type(_G[name]) ~= "function" then
      return false
    end
  end
  local pad = C_GamePad
  return type(pad) == "table" and type(pad.GetDeviceMappedState) == "function"
end

local function TurnOff()
  status = "off"
  -- After a failed creation the shared header may exist: make sure no tap can open anything.
  pcall(ns.Ring.SetEnabled, false)
  pcall(ns.Ring.CloseAll)
  registry, ordered, pendingRebuild = {}, {}, {}
  pendingClose, pendingSettings = false, false
  ns.Print(Rings.UNAVAILABLE_TEXT)
end

local function CreateAll(usable)
  for _, record in ipairs(usable) do
    if Rings.CREATABLE[RingData.Key(record.id)] then
      Rings.CreateRing(record)
    end
  end
end

local function Init()
  if status == "ready" or status == "off" then
    return
  end
  if InCombatLockdown() then
    status = "pending"
    return
  end
  if not HasRequiredAPIs() then
    TurnOff()
    return
  end
  local rings, usable = RingData.Normalize(ns.charDB.rings)
  ns.charDB.rings = rings
  status = "ready"
  -- CreateFrame raising on a template (or anything else failing) turns rings off.
  if not pcall(CreateAll, usable) then
    TurnOff()
    return
  end
  ns.Ring.RefreshStickIndex()
  ns.Ring.SetEnabled(Rings.IsEnabled())
end

local function RunPendingRebuilds()
  for key in pairs(pendingRebuild) do
    local ring = registry[key]
    if not ring or ring:SetSlices(ring.record.slices) then
      pendingRebuild[key] = nil
    end
  end
end

local function OnRegenEnabled()
  if InCombatLockdown() then
    return
  end
  if status == "pending" then
    Init()
  end
  if status ~= "ready" then
    return
  end
  if pendingClose then
    CloseAll()
  end
  if pendingSettings then
    Rings.SettingsChanged()
  end
  RunPendingRebuilds()
  ns.Ring.RefreshStickIndex()
end

local function OnCinematic()
  if status == "ready" then
    CloseAll()
  end
end

local function OnGamePadChanged()
  if status == "ready" and not InCombatLockdown() then
    ns.Ring.RefreshStickIndex()
  end
end

-- Display refresh for open rings: textures and font strings only, safe in combat.
local function UpdateOpenRings()
  local display = ns.RingDisplay
  if status ~= "ready" or not display then
    return
  end
  for _, ring in ipairs(ordered) do
    if ring:IsOpen() then
      display.Update(ring)
    end
  end
end

ns.OnInitialize(Init)
ns.RegisterEvent("PLAYER_REGEN_ENABLED", OnRegenEnabled)
ns.RegisterEvent("CINEMATIC_START", OnCinematic)
ns.RegisterEvent("PLAY_MOVIE", OnCinematic)
ns.RegisterEvent("GAME_PAD_ACTIVE_CHANGED", OnGamePadChanged)
ns.RegisterEvent("GAME_PAD_CONNECTED", OnGamePadChanged)
for _, event in ipairs({ "BAG_UPDATE_DELAYED", "SPELL_UPDATE_COOLDOWN", "BAG_UPDATE_COOLDOWN",
  "SPELLS_CHANGED", "GET_ITEM_INFO_RECEIVED", "ITEM_DATA_LOAD_RESULT" }) do
  ns.RegisterEvent(event, UpdateOpenRings)
end
