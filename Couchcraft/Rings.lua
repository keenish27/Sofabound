-- The ring registry (spec 008): creates the player's rings from saved data, applies the
-- "Controller item rings" setting, closes rings when a game window or a cinematic opens, and
-- catches up on everything combat deferred.
--
-- Several rings (spec 011):
--  * There's no default ring. Init creates the first RingData.MAX_RINGS usable saved records, in
--    saved order (RingData.Visible); later records stay untouched in saved data and uncreated.
--    Every create (Init, Rings.Create, and a create that reuses a retired instance) ends with
--    Ring.SetPageOrder(Rings.All()), so list order = paging order.
--  * One edit API for the slash commands and the editor: Rings.Create, Rings.AddEntry,
--    Rings.RemoveSlot, Rings.MoveSlot, Rings.SwapSlots and Rings.ClearRing. Each works out of
--    combat only (in combat: false, Rings.COMBAT_TEXT, nothing changed), edits the saved record
--    in place, rebuilds the ring's attributes, syncs the macro icon (spec 009), rewrites the page
--    order and calls the Rings.OnChange listeners once. Each returns ok, message (Create:
--    true, ring); the caller prints or shows the message. A refusal saves nothing.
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
--    in combat. Edits go through the edit API above, which rebuilds the ring through
--    ring:SetSlices; a rebuild that can't run is marked for PLAYER_REGEN_ENABLED. Chat input (and
--    the editor's picks) are untrusted: the pure parser (RingCommands.lua) classifies chat text,
--    item IDs are checked with C_Item.GetItemInfoInstant and spells must be known before
--    anything is saved.
--  * The macro only ever contains `/click <ring button name>` and is a character macro (spec
--    009). Macro APIs are looked up at call time; when one is missing only `/cc ring macro` says
--    so. Account macros are only ever looked up (to mention a v0.6.0 leftover), never edited,
--    deleted or given an icon.
--  * The macro's icon (spec 009) is slice 1's icon, or the question mark for an empty ring. It's
--    set by `/cc ring macro` and after a successful add, remove or clear, and only while the
--    macro's current icon is Couchcraft's (RingData.IsCouchcraftIcon: the question mark or the
--    icon Couchcraft last set, saved as record.macroIcon). An icon that can't be read, or is
--    secret, is the player's: hands off. The saved icon changes only after a write that returned
--    an index.
local _, ns = ...

local type, ipairs, pairs, pcall, tonumber, select = type, ipairs, pairs, pcall, tonumber, select
local string_lower, string_match = string.lower, string.match
local math_min = math.min
local CreateFrame, InCombatLockdown = CreateFrame, InCombatLockdown
local _G = _G
-- GetUIPanel, UISpecialFrames, IsAnyBagOpen, WorldMapFrame, C_GamePad, the SecureHandler /
-- state driver globals, the macro API, C_Macro, C_Container, C_Item, C_Spell and C_SpellBook are
-- read at call time: any of them may be missing.

local RingData = ns.RingData

local Rings = {}
ns.Rings = Rings

Rings.UNAVAILABLE_TEXT = "Controller item rings are unavailable on this client."
Rings.WINDOW_POLL = 0.2 -- seconds between window checks while a ring is open
Rings.PANEL_KEYS = { "left", "center", "right", "doublewide", "fullscreen" }

local status = nil   -- nil (not yet), "pending" (init waits for combat to end), "ready", "off"
local registry = {}  -- RingData.Key(id) -> ring
local ordered = {}   -- rings in creation order (init creates them in saved-list order)
local pendingClose, pendingSettings = false, false
local pendingRebuild = {} -- key -> true
local changeListeners = {} -- functions called with the ring after every successful edit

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

-- The window-check child of a ring frame. Made once per ring instance: Ring.New may hand back a
-- retired instance (spec 011 reuse) that already has one.
local function EnsureWatcher(ring)
  if ring.watcher then
    return
  end
  local watcher = CreateFrame("Frame", nil, ring.frame)
  watcher:EnableMouse(false)
  watcher.since = 0
  watcher:SetScript("OnShow", function(self) self.since = 0 end)
  watcher:SetScript("OnHide", function() Rings.OnRingHidden() end)
  watcher:SetScript("OnUpdate", function(self, elapsed) Rings.OnWatch(self, elapsed) end)
  ring.watcher = watcher
end

--- Creates a ring from a usable saved record, applies its slices and rewrites the page order
-- (internal; not player facing). Out of combat only. Returns the ring, or nil in combat, before
-- init, for an invalid record, or when a ring with that ID already exists.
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
  EnsureWatcher(ring)
  -- Also on reuse: a reused instance keeps its old page place until the order is rewritten.
  ns.Ring.SetPageOrder(Rings.All())
  return ring
end

--- Registers `fn(ring)` to run after every successful edit (create, slot edits, clear).
function Rings.OnChange(fn)
  if type(fn) == "function" then
    changeListeners[#changeListeners + 1] = fn
  end
end

local function NotifyChange(ring)
  for _, fn in ipairs(changeListeners) do
    fn(ring)
  end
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

-- The first MAX_RINGS usable records, in saved order (spec 011 design decision 4).
local function CreateAll(usable)
  for _, record in ipairs(RingData.Visible(usable)) do
    Rings.CreateRing(record)
  end
  ns.Ring.SetPageOrder(Rings.All())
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
Rings.MAX_RINGS_TEXT = "You already have " .. RingData.MAX_RINGS .. " rings."
Rings.NO_SUCH_RING_TEXT = "That ring no longer exists."
Rings.ONLY_TEXT = "Only ring " .. RingData.DEFAULT_ID .. " is available for now."
Rings.NO_MACROS_TEXT = "Macros aren't available on this client."
Rings.CHAR_MACROS_FULL_TEXT = "All character macro slots are full. Delete one and try again."
Rings.MACRO_FAILED_TEXT = "Couldn't create the macro. Try again out of combat."
Rings.MACRO_FALLBACK_MAX = 120 -- Constants.MacroConsts.MAX_ACCOUNT_MACROS in the export
Rings.MACRO_CHAR_FALLBACK_MAX = 30 -- Constants.MacroConsts.MAX_CHARACTER_MACROS in the export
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

local function IsSecret(value)
  local check = issecretvalue
  return type(check) == "function" and check(value) == true
end

local function IsPlainString(value)
  return type(value) == "string" and not IsSecret(value)
end

-- Player-typed text echoed to chat: `|` doubled so it can't start an escape sequence.
local function EscapeTyped(text)
  return (text:gsub("|", "||"))
end

-- The same wording as an empty ring's tap (Ring.lua).
local function EmptyText(display)
  return ns.Ring.EMPTY_TEXT:format(display)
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
-- The ring's character macro (spec 008, made per character with an icon by spec 009)
---------------------------------------------------------------------------
--- The chat line about a v0.6.0 account macro with the ring's macro name (spec 009 rule 4).
function Rings.OldAccountMacroText(name)
  return "An older account macro named " .. name .. " also exists. It still works, but you can delete it in /macro."
end

local function HasMacroAPIs()
  for _, name in ipairs(Rings.MACRO_APIS) do
    if type(_G[name]) ~= "function" then
      return false
    end
  end
  return type(GetMacroIndexByName) == "function" or type(GetMacroInfo) == "function"
end

local function MacroLimit(key, fallback)
  local consts = type(Constants) == "table" and Constants.MacroConsts
  local max = type(consts) == "table" and consts[key]
  if type(max) ~= "number" or max < 1 then
    max = fallback
  end
  return max
end

local function MaxAccountMacros()
  return MacroLimit("MAX_ACCOUNT_MACROS", Rings.MACRO_FALLBACK_MAX)
end

local function MaxCharacterMacros()
  return MacroLimit("MAX_CHARACTER_MACROS", Rings.MACRO_CHAR_FALLBACK_MAX)
end

-- Account and character macro counts (0 when unreadable).
local function MacroCounts()
  local account, character = PassResults(pcall(GetNumMacros))
  return tonumber(account) or 0, tonumber(character) or 0
end

-- name, icon, body of the macro at `index`; nothing when GetMacroInfo is missing or raises.
local function MacroInfo(index)
  if type(GetMacroInfo) ~= "function" then
    return nil
  end
  return PassResults(pcall(GetMacroInfo, index))
end

-- Index of the macro called `name` among first..last, where `count` macros are in use. Uses
-- GetMacroIndexByName only when it answers inside that range (it returns the first match, which
-- may be in the other list); otherwise scans with GetMacroInfo.
local function FindMacro(name, first, last, count)
  if type(GetMacroIndexByName) == "function" then
    local index = PassResults(pcall(GetMacroIndexByName, name))
    if type(index) == "number" and not IsSecret(index) and index >= first and index <= last then
      return index
    end
  end
  for index = first, math_min(first + count - 1, last) do
    local found = MacroInfo(index)
    if IsPlainString(found) and found == name then
      return index
    end
  end
  return nil
end

-- Index of this character's macro called `name`, or nil (spec 009 rule 2).
local function FindCharacterMacro(name)
  local base = MaxAccountMacros()
  local _, count = MacroCounts()
  return FindMacro(name, base + 1, base + MaxCharacterMacros(), count)
end

-- Index of an account macro called `name`, or nil. Read only: nothing ever writes to it.
local function FindAccountMacro(name)
  local count = MacroCounts()
  return FindMacro(name, 1, MaxAccountMacros(), count)
end

local ICON_LOOKUPS = {
  item = { "C_Item", "GetItemIconByID" },
  spell = { "C_Spell", "GetSpellTexture" },
}

-- Slice 1's icon; the question mark for an empty ring or a missing, secret or unusable result
-- (spec 009 rule 5).
local function WantedIcon(record)
  local slice = type(record) == "table" and type(record.slices) == "table" and record.slices[1]
  local lookup = type(slice) == "table" and ICON_LOOKUPS[slice.kind]
  if lookup then
    local icon = CallAPI(lookup[1], lookup[2], slice.id)
    if not IsSecret(icon) and RingData.IsValidMacroIcon(icon) then
      return icon
    end
  end
  return RingData.QUESTION_MARK_ICON
end

--- The icon a ring's macro wants (spec 009): slice 1's icon, or the question mark. For the editor's
-- tabs; never raises.
Rings.WantedIcon = WantedIcon

-- The macro's chosen icon (spec 009 rule 6), or nil when it can't be read or is secret.
local function CurrentIcon(index)
  local icon
  local api = C_Macro
  if type(api) == "table" and type(api.GetSelectedMacroIcon) == "function" then
    icon = PassResults(pcall(api.GetSelectedMacroIcon, index))
  else
    icon = select(2, MacroInfo(index))
  end
  if IsSecret(icon) then
    return nil
  end
  return icon
end

-- `wanted` when the macro's current icon is Couchcraft's and differs from it; nil when the icon
-- stays (the player's, unreadable, or already right).
local function IconToSet(index, record, wanted)
  local current = CurrentIcon(index)
  if current == nil or current == wanted or not RingData.IsCouchcraftIcon(current, record.macroIcon) then
    return nil
  end
  return wanted
end

-- The index a pcall'd CreateMacro / EditMacro returned, or nil when it raised or gave no index.
local function WrittenIndex(ok, index)
  if ok and type(index) == "number" and index >= 1 then
    return index
  end
  return nil
end

-- After a successful ring edit: gives the character macro slice 1's icon when its icon is
-- Couchcraft's. Prints nothing; without the macro APIs or the macro, makes no macro call.
local function SyncMacroIcon(ring)
  if not HasMacroAPIs() then
    return
  end
  local index = FindCharacterMacro(ring.names.macro)
  if not index then
    return
  end
  local record = ring.record
  local icon = IconToSet(index, record, WantedIcon(record))
  if icon and WrittenIndex(pcall(EditMacro, index, nil, icon)) then
    record.macroIcon = icon
  end
end

-- Brings an existing character macro up to date with at most one EditMacro: a stale body is
-- rewritten and a Couchcraft icon gets the wanted one. Returns the index to pick up, or false when
-- the edit raised.
local function UpdateMacro(index, record, body, wanted)
  local oldBody = select(3, MacroInfo(index))
  local newBody = nil
  if not IsPlainString(oldBody) or oldBody ~= body then
    newBody = body
  end
  local icon = IconToSet(index, record, wanted)
  if not newBody and not icon then
    return index
  end
  local ok, result = pcall(EditMacro, index, nil, icon, newBody)
  if not ok then
    return false
  end
  local written = WrittenIndex(ok, result)
  if written and icon then
    record.macroIcon = icon
  end
  return written or index
end

-- Creates the character macro with the wanted icon. Returns its index, nil when every character
-- slot is taken, or false when CreateMacro raised or gave no index.
local function CreateCharacterMacro(record, name, body, wanted)
  local _, count = MacroCounts()
  if count >= MaxCharacterMacros() then
    return nil
  end
  local index = WrittenIndex(pcall(CreateMacro, name, wanted, body, true))
  if not index then
    return false
  end
  record.macroIcon = wanted
  return index
end

local function Macro(ring)
  if not HasMacroAPIs() then
    ns.Print(Rings.NO_MACROS_TEXT)
    return
  end
  local record, name = ring.record, ring.names.macro
  local body, wanted = "/click " .. ring.names.button, WantedIcon(record)
  local hasOld = FindAccountMacro(name) ~= nil
  local index = FindCharacterMacro(name)
  if index then
    index = UpdateMacro(index, record, body, wanted)
  else
    index = CreateCharacterMacro(record, name, body, wanted)
  end
  if index == nil then
    ns.Print(Rings.CHAR_MACROS_FULL_TEXT)
  elseif not index then
    ns.Print(Rings.MACRO_FAILED_TEXT)
  else
    PickupMacro(index)
    ns.Print("The " .. name .. " macro is on your cursor. Drop it on an action bar slot.")
  end
  if hasOld then
    ns.Print(Rings.OldAccountMacroText(name))
  end
end

-- After a ring edit that changed the saved record: the attributes, then the macro's icon.
local function Edited(ring)
  Rebuild(ring)
  SyncMacroIcon(ring)
end

-- After any successful edit: rebuild, macro icon, page order, listeners.
local function Changed(ring)
  Edited(ring)
  ns.Ring.SetPageOrder(Rings.All())
  NotifyChange(ring)
end

---------------------------------------------------------------------------
-- The edit API (spec 011 design decision 5): out of combat only; returns ok, message.
---------------------------------------------------------------------------
-- nil when an edit may go ahead, else the refusal text.
local function EditRefusal()
  if InCombatLockdown() then
    return Rings.COMBAT_TEXT
  end
  if status ~= "ready" then
    return Rings.UNAVAILABLE_TEXT
  end
  return nil
end

-- nil when `ring` is a created ring and edits may go ahead, else the refusal text.
local function RingRefusal(ring)
  local why = EditRefusal()
  if why then
    return why
  end
  if type(ring) ~= "table" or type(ring.key) ~= "string" or registry[ring.key] ~= ring then
    return Rings.NO_SUCH_RING_TEXT
  end
  return nil
end

-- The cleaned saved list and its usable records (Normalize is idempotent).
local function Usable()
  local rings, usable = RingData.Normalize(ns.charDB.rings)
  ns.charDB.rings = rings
  return rings, usable
end

--- Creates a ring with the lowest free numeric ID, appended to the saved list. No macro.
-- Returns true, ring; or false, message (8 or more saved rings, combat, rings unavailable).
function Rings.Create()
  local why = EditRefusal()
  if why then
    return false, why
  end
  local rings, usable = Usable()
  local id = RingData.NextFreeID(usable)
  if not id then
    return false, Rings.MAX_RINGS_TEXT
  end
  local record = { id = id, slices = {} }
  rings.list[#rings.list + 1] = record
  local ring = Rings.CreateRing(record)
  if not ring then
    -- e.g. another addon holds the button's global name: nothing stays saved.
    RingData.RemoveRecord(rings, record)
    return false, "Couldn't create " .. RingData.Names(id).display .. "."
  end
  NotifyChange(ring)
  return true, ring
end

local ADD_REFUSALS = {
  duplicate = function(name, display) return name .. " is already in " .. display .. "." end,
  full = function(_, display)
    return display .. " is full (" .. RingData.MAX_SLICES .. " slices). Remove one first."
  end,
}

-- Saves an already resolved { kind, id, name } into the ring (callers did the ring checks).
local function AddResolved(ring, resolved)
  local display = ring.names.display
  local ok, reason = RingData.AddSlice(ring.record, resolved.kind, resolved.id)
  if not ok then
    local refusal = ADD_REFUSALS[reason]
    return false, refusal and refusal(resolved.name, display) or ("Couldn't add " .. resolved.name .. ".")
  end
  Changed(ring)
  return true, "Added " .. resolved.name .. " to " .. display .. " (slice " .. #ring.record.slices .. ")."
end

--- Adds an item (`kind` "item", checked with C_Item.GetItemInfoInstant) or a known spell (`kind`
-- "spell") to the ring, with `/cc ring add`'s rules and texts. Returns ok, message.
function Rings.AddEntry(ring, kind, id)
  local why = RingRefusal(ring)
  if why then
    return false, why
  end
  if (kind ~= "item" and kind ~= "spell") or type(id) ~= "number" or id ~= id then
    return false, "Couldn't add that."
  end
  local resolved, failed = ResolveEntry({ kind = kind, id = id })
  if not resolved then
    return false, failed
  end
  return AddResolved(ring, resolved)
end

-- The "no such slice" text for a ring with `count` slices.
local function NoSuchSlice(display, count)
  return display .. " has no such slice. Pick 1 to " .. count .. " (see /cc ring list)."
end

-- Refusal for a slot edit on `ring`: the ring checks, then an empty ring.
local function SlotRefusal(ring)
  local why = RingRefusal(ring)
  if why then
    return why
  end
  if #ring.record.slices == 0 then
    return EmptyText(ring.names.display)
  end
  return nil
end

local function IsSlot(slices, n)
  return type(n) == "number" and slices[n] ~= nil
end

--- Removes slot `slot`; later slices shift down. Returns ok, message.
function Rings.RemoveSlot(ring, slot)
  local why = SlotRefusal(ring)
  if why then
    return false, why
  end
  local display, slices = ring.names.display, ring.record.slices
  local name = IsSlot(slices, slot) and SliceName(slices[slot])
  if not name or not RingData.RemoveSlice(ring.record, slot) then
    return false, NoSuchSlice(display, #slices)
  end
  Changed(ring)
  return true, "Removed " .. name .. " from " .. display .. "."
end

--- Moves slot `from` to slot `to`; the slices between shift. Returns ok, message.
function Rings.MoveSlot(ring, from, to)
  local why = SlotRefusal(ring)
  if why then
    return false, why
  end
  local display, slices = ring.names.display, ring.record.slices
  local slice = IsSlot(slices, from) and slices[from]
  if not slice or not RingData.MoveSlice(ring.record, from, to) then
    return false, NoSuchSlice(display, #slices)
  end
  Changed(ring)
  return true, "Moved " .. SliceName(slice) .. " to slot " .. to .. " of " .. display .. "."
end

--- Swaps slots `a` and `b`. Returns ok, message.
function Rings.SwapSlots(ring, a, b)
  local why = SlotRefusal(ring)
  if why then
    return false, why
  end
  local display, slices = ring.names.display, ring.record.slices
  if not RingData.SwapSlices(ring.record, a, b) then
    return false, NoSuchSlice(display, #slices)
  end
  Changed(ring)
  return true, "Swapped slots " .. a .. " and " .. b .. " of " .. display .. "."
end

--- Empties the ring. Returns ok, message.
function Rings.ClearRing(ring)
  local why = RingRefusal(ring)
  if why then
    return false, why
  end
  RingData.Clear(ring.record)
  Changed(ring)
  return true, ring.names.display .. " is now empty."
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

local function Add(ring, rest)
  local entry = ns.RingCommands.ParseEntry(rest)
  if not entry then
    ns.Print("Add what? /cc ring add <item or spell>")
    return
  end
  local _, message
  if entry.kind == "name" then
    -- Names resolve here (bags, then spellbook); the save goes through the same checks.
    local resolved, why = ResolveName(entry.name)
    if resolved then
      local refusal = RingRefusal(ring)
      if refusal then
        message = refusal
      else
        _, message = AddResolved(ring, resolved)
      end
    else
      message = why
    end
  else
    _, message = Rings.AddEntry(ring, entry.kind, entry.id)
  end
  ns.Print(message)
end

local function Remove(ring, rest)
  local index = string_match(rest, "^%d+$") and tonumber(rest)
  local _, message = Rings.RemoveSlot(ring, index or 0)
  ns.Print(message)
end

local function Clear(ring)
  local _, message = Rings.ClearRing(ring)
  ns.Print(message)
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
  if not ring and not Rings.Record(parsed.id) then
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
