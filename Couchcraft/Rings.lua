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
--  * `/cc ring` (the bottom of this file): `list` works any time; edits and `macro` are refused
--    in combat. Edits change the saved record in place and then rebuild the ring through
--    ring:SetSlices; a rebuild that can't run is marked for PLAYER_REGEN_ENABLED. Chat input is
--    untrusted: the pure parser (RingCommands.lua) classifies it, item IDs are checked with
--    C_Item.GetItemInfoInstant and spells must be known before anything is saved.
--  * The macro only ever contains `/click <ring button name>` and is an account macro. Macro
--    APIs are looked up at call time; when one is missing only `/cc ring macro` says so.
local _, ns = ...

local type, ipairs, pairs, pcall, tonumber, select = type, ipairs, pairs, pcall, tonumber, select
local string_lower, string_match = string.lower, string.match
local math_min = math.min
local CreateFrame, InCombatLockdown = CreateFrame, InCombatLockdown
local _G = _G
-- GetUIPanel, UISpecialFrames, IsAnyBagOpen, WorldMapFrame, C_GamePad, the SecureHandler /
-- state driver globals, the macro API, C_Container, C_Item, C_Spell and C_SpellBook are read at
-- call time: any of them may be missing.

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

---------------------------------------------------------------------------
-- `/cc ring [ID] <subcommand> [args]`
---------------------------------------------------------------------------
Rings.COMBAT_TEXT = "Can't change rings in combat."
Rings.ONLY_TEXT = "Only ring " .. RingData.DEFAULT_ID .. " is available for now."
Rings.NO_MACROS_TEXT = "Macros aren't available on this client."
Rings.MACROS_FULL_TEXT = "All account macro slots are full. Delete one and try again."
Rings.MACRO_FAILED_TEXT = "Couldn't create the macro. Try again out of combat."
Rings.MACRO_ICON = 134400 -- file ID of INV_Misc_QuestionMark (unverified on Forever)
Rings.MACRO_FALLBACK_MAX = 120 -- Constants.MacroConsts.MAX_ACCOUNT_MACROS in the export
Rings.FALLBACK_BAG_SLOTS = 4   -- NUM_BAG_SLOTS on Mainline (bags 0..4)
-- Required for `/cc ring macro`. Finding the existing macro also needs GetMacroIndexByName (not in
-- the export, unverified on Forever) or GetMacroInfo (used by Blizzard's macro UI).
Rings.MACRO_APIS = { "CreateMacro", "EditMacro", "GetNumMacros", "PickupMacro" }

-- Calls _G[space][name](...) when it exists; nothing when it's missing or raises.
local function PassResults(ok, ...)
  if ok then
    return ...
  end
  return nil
end

local function CallAPI(space, name, ...)
  local api = _G[space]
  local fn = type(api) == "table" and api[name]
  if type(fn) ~= "function" then
    return nil
  end
  return PassResults(pcall(fn, ...))
end

local function IsPlainString(value)
  local check = issecretvalue
  return type(value) == "string" and not (type(check) == "function" and check(value) == true)
end

-- Player-typed text echoed to chat: `|` doubled so it can't start an escape sequence.
local function EscapeTyped(text)
  return (text:gsub("|", "||"))
end

local function EmptyText(display)
  return display .. " is empty. Add items with /cc ring add."
end

local function PrintUsage(note)
  for _, line in ipairs(ns.RingCommands.UsageLines()) do
    ns.Print(line)
  end
  if note then
    ns.Print(note)
  end
end

-- The name `list`, `remove` and the add messages show for one saved slice.
local function SliceName(slice)
  local display = ns.RingDisplay
  local info = display and display.EntryInfo(slice)
  if info and IsPlainString(info.name) and info.name ~= "" then
    return info.name
  end
  return slice.kind .. ":" .. slice.id
end

-- Rebuilds a ring's attributes from its saved record, or marks the rebuild for later.
local function Rebuild(ring)
  if not ring:SetSlices(ring.record.slices) then
    Rings.MarkRebuild(ring.id)
  end
end

---------------------------------------------------------------------------
-- add: resolving the entry text to { kind, id, name }
---------------------------------------------------------------------------
local function IsSpellKnown(id)
  if CallAPI("C_SpellBook", "IsSpellKnown", id) == true then
    return true
  end
  return CallAPI("C_SpellBook", "IsSpellInSpellBook", id) == true
end

local function ResolveItem(id)
  local itemID = CallAPI("C_Item", "GetItemInfoInstant", id)
  if type(itemID) ~= "number" or itemID <= 0 then
    return nil, "No item with ID " .. id .. " exists."
  end
  local name = CallAPI("C_Item", "GetItemNameByID", itemID)
  if not IsPlainString(name) then
    CallAPI("C_Item", "RequestLoadItemDataByID", itemID)
    name = "item:" .. itemID
  end
  return { kind = "item", id = itemID, name = name }
end

local function ResolveSpell(id, typedName)
  local name = CallAPI("C_Spell", "GetSpellName", id)
  if not IsPlainString(name) then
    name = typedName and EscapeTyped(typedName) or ("spell:" .. id)
  end
  if not IsSpellKnown(id) then
    return nil, "You don't know " .. name .. "."
  end
  return { kind = "spell", id = id, name = name }
end

-- Bags 0 (backpack) to NUM_BAG_SLOTS only: a reagent bag (Mainline's bag 5) would be skipped.
-- Whether Forever has one is unverified.
local function BagCount()
  local count = NUM_BAG_SLOTS
  if type(count) ~= "number" or count < 0 or count > 20 then
    count = Rings.FALLBACK_BAG_SLOTS
  end
  return count
end

-- Bag item whose full name matches `wanted` (lowercased). Returns item ID and name, or nil plus
-- whether some bag item's name wasn't cached yet (those are requested and skipped).
local function FindBagItem(wanted)
  local uncached, seen = false, {}
  for bag = 0, BagCount() do
    local slots = tonumber(CallAPI("C_Container", "GetContainerNumSlots", bag)) or 0
    for slot = 1, slots do
      local id = CallAPI("C_Container", "GetContainerItemID", bag, slot)
      if type(id) == "number" and not seen[id] then
        seen[id] = true
        local name = CallAPI("C_Item", "GetItemNameByID", id)
        if IsPlainString(name) then
          if string_lower(name) == wanted then
            return id, name
          end
        else
          uncached = true
          CallAPI("C_Item", "RequestLoadItemDataByID", id)
        end
      end
    end
  end
  return nil, uncached
end

local function FindSpellByName(name)
  local id = CallAPI("C_Spell", "GetSpellIDForSpellIdentifier", name)
  if type(id) ~= "number" then
    local info = CallAPI("C_Spell", "GetSpellInfo", name)
    id = type(info) == "table" and info.spellID or nil
  end
  if type(id) == "number" and id > 0 then
    return id
  end
  return nil
end

local function ResolveName(name)
  local itemID, itemNameOrLoading = FindBagItem(string_lower(name))
  if itemID then
    return { kind = "item", id = itemID, name = itemNameOrLoading }
  end
  local stillLoading = itemNameOrLoading == true
  local spellID = FindSpellByName(name)
  if spellID then
    return ResolveSpell(spellID, name)
  end
  local text = "Nothing called \"" .. EscapeTyped(name) .. "\" is in your bags or spellbook."
  if stillLoading then
    text = text .. " Some bag items are still loading; try again in a moment."
  end
  return nil, text
end

local function ResolveEntry(entry)
  if entry.kind == "item" then
    return ResolveItem(entry.id)
  elseif entry.kind == "spell" then
    return ResolveSpell(entry.id)
  end
  return ResolveName(entry.name)
end

---------------------------------------------------------------------------
-- Subcommands
---------------------------------------------------------------------------
local function List(record, display)
  local slices = record.slices
  if #slices == 0 then
    ns.Print(EmptyText(display))
    return
  end
  ns.Print(display .. ":")
  for i, slice in ipairs(slices) do
    ns.Print("  " .. i .. ". " .. SliceName(slice) .. " (" .. slice.kind .. ")")
  end
end

local ADD_REFUSALS = {
  duplicate = function(name, display) return name .. " is already in " .. display .. "." end,
  full = function(_, display)
    return display .. " is full (" .. RingData.MAX_SLICES .. " slices). Remove one first."
  end,
}

local function Add(ring, rest)
  local display = ring.names.display
  local entry = ns.RingCommands.ParseEntry(rest)
  if not entry then
    ns.Print("Add what? /cc ring add <item or spell>")
    return
  end
  local resolved, why = ResolveEntry(entry)
  if not resolved then
    ns.Print(why)
    return
  end
  local ok, reason = RingData.AddSlice(ring.record, resolved.kind, resolved.id)
  if not ok then
    local refusal = ADD_REFUSALS[reason]
    ns.Print(refusal and refusal(resolved.name, display) or ("Couldn't add " .. resolved.name .. "."))
    return
  end
  Rebuild(ring)
  ns.Print("Added " .. resolved.name .. " to " .. display .. " (slice " .. #ring.record.slices .. ").")
end

local function Remove(ring, rest)
  local display, slices = ring.names.display, ring.record.slices
  if #slices == 0 then
    ns.Print(EmptyText(display))
    return
  end
  local index = string_match(rest, "^%d+$") and tonumber(rest)
  local slice = index and slices[index]
  if not slice then
    ns.Print(display .. " has no such slice. Pick 1 to " .. #slices .. " (see /cc ring list).")
    return
  end
  local name = SliceName(slice)
  if not RingData.RemoveSlice(ring.record, index) then
    return
  end
  Rebuild(ring)
  ns.Print("Removed " .. name .. " from " .. display .. ".")
end

local function Clear(ring)
  RingData.Clear(ring.record)
  Rebuild(ring)
  ns.Print(ring.names.display .. " is now empty.")
end

local function HasMacroAPIs()
  for _, name in ipairs(Rings.MACRO_APIS) do
    if type(_G[name]) ~= "function" then
      return false
    end
  end
  return type(GetMacroIndexByName) == "function" or type(GetMacroInfo) == "function"
end

local function MaxAccountMacros()
  local consts = type(Constants) == "table" and Constants.MacroConsts
  local max = type(consts) == "table" and consts.MAX_ACCOUNT_MACROS
  if type(max) ~= "number" or max < 1 then
    max = Rings.MACRO_FALLBACK_MAX
  end
  return max
end

-- Index of the account macro called `name`, or nil. Uses GetMacroIndexByName when it exists and
-- gives an account index; otherwise scans the account macros with GetMacroInfo.
local function FindAccountMacro(name, max)
  if type(GetMacroIndexByName) == "function" then
    local index = tonumber((GetMacroIndexByName(name)))
    if index and index >= 1 and index <= max then
      return index
    end
  end
  if type(GetMacroInfo) ~= "function" then
    return nil
  end
  local count = tonumber((GetNumMacros())) or 0
  for index = 1, math_min(count, max) do
    if GetMacroInfo(index) == name then
      return index
    end
  end
  return nil
end

-- Index of the existing account macro, its body rewritten if stale; nil when there's none.
local function ReuseMacro(name, body, max)
  local index = FindAccountMacro(name, max)
  if not index then
    return nil
  end
  local oldBody
  if type(GetMacroInfo) == "function" then
    oldBody = select(3, GetMacroInfo(index))
  end
  if oldBody == body then
    return index
  end
  local ok, newIndex = pcall(EditMacro, index, nil, nil, body)
  if not ok then
    return false
  end
  return tonumber(newIndex) or index
end

local function Macro(ring)
  if not HasMacroAPIs() then
    ns.Print(Rings.NO_MACROS_TEXT)
    return
  end
  local name, body, max = ring.names.macro, "/click " .. ring.names.button, MaxAccountMacros()
  local index = ReuseMacro(name, body, max)
  if index == nil then
    local accountCount = tonumber((GetNumMacros())) or 0
    if accountCount >= max then
      ns.Print(Rings.MACROS_FULL_TEXT)
      return
    end
    local ok, created = pcall(CreateMacro, name, Rings.MACRO_ICON, body, nil)
    index = ok and tonumber(created) or false
  end
  if not index or index < 1 then
    ns.Print(Rings.MACRO_FAILED_TEXT)
    return
  end
  PickupMacro(index)
  ns.Print("The " .. name .. " macro is on your cursor. Drop it on an action bar slot.")
end

local EDITS = { add = Add, remove = Remove, clear = Clear, macro = Macro }

--- `/cc ring ...` handler. `list` works in combat; everything else is refused there.
function Rings.HandleCommand(args)
  local parsed = ns.RingCommands.Parse(args)
  if not parsed.ok then
    if parsed.reason == "badid" then
      ns.Print(RingData.ID_RULES_TEXT)
    elseif parsed.reason == "spaces" then
      PrintUsage(ns.RingCommands.SPACES_NOTE)
    else
      PrintUsage()
    end
    return
  end
  local ring = Rings.Get(parsed.id)
  if not ring and not Rings.CREATABLE[RingData.Key(parsed.id)] then
    ns.Print(Rings.ONLY_TEXT)
    return
  end
  if parsed.sub == "list" then
    local record = ring and ring.record or Rings.Record(parsed.id)
    if record then
      List(record, RingData.Names(record.id).display)
    else
      ns.Print(Rings.UNAVAILABLE_TEXT)
    end
    return
  end
  if InCombatLockdown() then
    ns.Print(Rings.COMBAT_TEXT)
    return
  end
  if not ring then
    ns.Print(Rings.UNAVAILABLE_TEXT)
    return
  end
  local edit = EDITS[parsed.sub]
  if edit then
    edit(ring, parsed.rest)
  else
    PrintUsage()
  end
end

ns.RegisterSlashCommand("ring", Rings.HandleCommand, "Manage your controller item ring (see /cc ring help)")
