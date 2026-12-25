-- Ring saved data and rules (no WoW API calls): ring IDs, derived names, load-time cleanup,
-- multi-ring rules (8 rings max, free IDs, move/swap slices, record removal), slice edits and
-- the "grey" decision. Everything is keyed by ring ID, never by "the ring".
-- Slice kinds (RingData.KINDS): "item" and "spell" (spec 008), "mount" (mountID), "pet" (battle
-- pet speciesID) and "toy" (item ID) (spec 015), and "emote" (spec 030). A saved slice is
-- { kind, id } with a positive integer ID, except two string IDs: an "emote" token (1-32 characters,
-- A-Z and 0-9) and a "macro" ID (spec 042, SplitMacroID). Anything else is dropped on load.
-- Gear rule (spec 031): IsGearEquipLoc says whether an item's equip location makes it gear.
-- Macro-icon rules (spec 009): what counts as a valid saved `macroIcon`, what counts as the
-- question mark, and whether a macro's current icon is Sofabound's to change.
-- Styles (spec 023): a ring opens as "ring" or "flyout". The account's main style
-- (SofaboundDB.rings.style) is always one of them: a bad value becomes "ring" on load,
-- before Rings.lua reads it. A saved ring's own `style` is optional: no value means Default (the main
-- style). "default" is never saved, and a bad value is removed on load.
local _, ns = ...

local type, ipairs, pairs, error, tonumber = type, ipairs, pairs, error, tonumber
local _G = _G
local table_remove, table_insert = table.remove, table.insert
local math_floor = math.floor
local string_lower, string_match, string_find = string.lower, string.match, string.find

local RingData = {}
ns.RingData = RingData

-- Gear rule (spec 031, rule 2): an item is gear when its equip location (the 4th return of
-- C_Item.GetItemInfoInstant) is a non-empty string other than these four. NON_EQUIP_IGNORE is what
-- the Hearthstone and similar items report; BAG, QUIVER and AMMO are on-use containers and ammo that
-- stay on the Items list. Callers pass plain, non-secret values (RingPicker checks for secrets first).
local NOT_GEAR_LOCS = {
  INVTYPE_NON_EQUIP_IGNORE = true, INVTYPE_BAG = true, INVTYPE_QUIVER = true, INVTYPE_AMMO = true,
}

function RingData.IsGearEquipLoc(equipLoc)
  return type(equipLoc) == "string" and equipLoc ~= "" and not NOT_GEAR_LOCS[equipLoc]
end

RingData.DEFAULT_ID = "1"
RingData.MAX_SLICES = 8
RingData.MAX_RINGS = 8
RingData.MAX_ID_LENGTH = 8
RingData.ID_RULES_TEXT = "Ring IDs are 1-8 letters or digits, with no spaces or symbols."

RingData.RESERVED = {
  add = true, remove = true, list = true, clear = true, macro = true, help = true,
  new = true, delete = true, rename = true, move = true,
}

-- Account: one switch and one main style for all rings. Character: the ring list, empty by default
-- (spec 011: a new character has no rings; merging defaults can never overwrite fields of a saved
-- record). A v0.6.x character's saved ring 1 is an ordinary saved record and stays.
ns.DB_DEFAULTS.rings = { enabled = true, style = "ring" }
ns.CHAR_DB_DEFAULTS.rings = { list = {} }

---------------------------------------------------------------------------
-- IDs and names
---------------------------------------------------------------------------
function RingData.Key(id)
  return string_lower(id)
end

function RingData.IsValidID(id)
  if type(id) ~= "string" or #id < 1 or #id > RingData.MAX_ID_LENGTH then
    return false
  end
  if not string_match(id, "^[A-Za-z0-9]+$") then
    return false
  end
  return not RingData.RESERVED[string_lower(id)]
end

function RingData.Names(id)
  if not RingData.IsValidID(id) then
    error("RingData.Names: invalid ring ID", 2)
  end
  local base = "SofaboundRing" .. id
  return {
    button = base,
    frame = base .. "_Frame",
    close = base .. "_Close",
    macro = "SB Ring " .. id,
    display = "Ring " .. id,
  }
end

--- True when `id` is a valid ID and no record other than `except` has the same key.
-- A case change of `except`'s own ID is allowed. Never raises on garbage.
function RingData.IsIDFree(usable, id, except)
  if not RingData.IsValidID(id) or type(usable) ~= "table" then
    return false
  end
  local key = RingData.Key(id)
  for _, record in ipairs(usable) do
    if type(record) == "table" and record ~= except and type(record.id) == "string"
        and RingData.Key(record.id) == key then
      return false
    end
  end
  return true
end

--- The lowest "1".."8" not used by any record in `usable` (hidden ones included), or nil when
-- there are already MAX_RINGS or more records.
function RingData.NextFreeID(usable)
  if type(usable) ~= "table" or #usable >= RingData.MAX_RINGS then
    return nil
  end
  local used = {}
  for _, record in ipairs(usable) do
    if type(record) == "table" and type(record.id) == "string" then
      used[RingData.Key(record.id)] = true
    end
  end
  for n = 1, RingData.MAX_RINGS do
    local id = tostring(n)
    if not used[id] then
      return id
    end
  end
  return nil
end

--- A new list holding the first MAX_RINGS records.
function RingData.Visible(usable)
  local out = {}
  if type(usable) ~= "table" then
    return out
  end
  for i = 1, RingData.MAX_RINGS do
    if usable[i] == nil then
      break
    end
    out[i] = usable[i]
  end
  return out
end

--- Removes that exact table from `rings.list`. Returns true when found.
function RingData.RemoveRecord(rings, record)
  if type(rings) ~= "table" or type(rings.list) ~= "table" or type(record) ~= "table" then
    return false
  end
  for i, entry in ipairs(rings.list) do
    if entry == record then
      table_remove(rings.list, i)
      return true
    end
  end
  return false
end

---------------------------------------------------------------------------
-- Slices
---------------------------------------------------------------------------
local function IsPositiveInteger(v)
  return type(v) == "number" and v > 0 and v == math_floor(v) and v < 2 ^ 31
end

--- Every slice kind a saved slice may have, in display order (spec 015 adds mount, pet, toy).
RingData.KINDS = { "item", "spell", "mount", "pet", "toy", "emote", "macro" }
local VALID_KINDS = {}
for _, kind in ipairs(RingData.KINDS) do
  VALID_KINDS[kind] = true
end

local function IsValidKind(kind)
  return type(kind) == "string" and VALID_KINDS[kind] == true
end

--- True for a kind a saved slice may have (see RingData.KINDS).
RingData.IsValidKind = IsValidKind

RingData.MAX_EMOTE_TOKEN_LENGTH = 32

--- True for an emote token: a string of 1-32 upper-case letters and digits. Never raises.
function RingData.IsValidEmoteToken(v)
  return type(v) == "string" and #v >= 1 and #v <= RingData.MAX_EMOTE_TOKEN_LENGTH
    and string_match(v, "^[A-Z0-9]+$") ~= nil
end

-- In bytes. The game limits a macro's name by letters, and one letter can take several bytes.
RingData.MAX_MACRO_ID_LENGTH = 128
local MACRO_SCOPES = { account = true, character = true }

--- The scope ("account" or "character") and name in a macro slice's ID, "<scope>:<name>", or nil when
-- it isn't one. It splits at the first colon, because names can hold colons. Never raises.
function RingData.SplitMacroID(v)
  if type(v) ~= "string" or #v > RingData.MAX_MACRO_ID_LENGTH then
    return nil
  end
  local scope, name = string_match(v, "^(%a+):(.+)$")
  if not MACRO_SCOPES[scope or ""] then
    return nil
  end
  return scope, name
end

--- True when `id` is a valid ID for `kind`: a token for "emote", "<scope>:<name>" for "macro", else a
-- positive whole number.
function RingData.IsValidSliceID(kind, id)
  if not IsValidKind(kind) then
    return false
  end
  if kind == "emote" then
    return RingData.IsValidEmoteToken(id)
  elseif kind == "macro" then
    return RingData.SplitMacroID(id) ~= nil
  end
  return IsPositiveInteger(id)
end

local function IsValidSlice(slice)
  return type(slice) == "table" and RingData.IsValidSliceID(slice.kind, slice.id)
end

-- Keeps valid slices in order (max 8) and compacts the list. Replaces a non-table list.
local function CleanSlices(record)
  local old = record.slices
  if type(old) ~= "table" then
    record.slices = {}
    return
  end
  local kept = {}
  -- Walk 1..n over every integer key so a hole doesn't hide later slices.
  local top = 0
  for k in pairs(old) do
    if type(k) == "number" and k > top and k == math_floor(k) and k < 1e6 then
      top = k
    end
  end
  for i = 1, top do
    if #kept >= RingData.MAX_SLICES then
      break
    end
    if IsValidSlice(old[i]) then
      kept[#kept + 1] = old[i]
    end
  end
  -- Rewrite in place so existing references to the table stay valid.
  for i = 1, top do
    old[i] = nil
  end
  for i, slice in ipairs(kept) do
    old[i] = slice
  end
end

---------------------------------------------------------------------------
-- Macro icon (spec 009)
---------------------------------------------------------------------------
RingData.QUESTION_MARK_ICON = 134400
RingData.QUESTION_MARK_PATH = "Interface\\Icons\\INV_Misc_QuestionMark"

--- A positive integer file ID or a non-empty string path.
function RingData.IsValidMacroIcon(v)
  if type(v) == "string" then
    return #v > 0
  end
  return IsPositiveInteger(v)
end

-- Callers must pass non-secret values (check issecretvalue first).
function RingData.IsQuestionMark(v)
  if v == RingData.QUESTION_MARK_ICON then
    return true
  end
  return type(v) == "string" and string_lower(v) == string_lower(RingData.QUESTION_MARK_PATH)
end

-- Callers must pass non-secret values (check issecretvalue first).
--- True when `current` is the question mark or equals the icon Sofabound last set (`saved`).
-- An unknown (nil) current icon is never Sofabound's.
function RingData.IsSofaboundIcon(current, saved)
  if RingData.IsQuestionMark(current) then
    return true
  end
  return current ~= nil and current == saved and RingData.IsValidMacroIcon(saved)
end

---------------------------------------------------------------------------
-- Styles (spec 023)
---------------------------------------------------------------------------
RingData.DEFAULT_STYLE = "ring" -- the main style when none (or a bad one) is saved
RingData.STYLE_NAMES = { ring = "Ring", flyout = "Flyout" }

-- A ring's own choices in stepping order; false stands for Default (saved as no value).
local STYLE_STEPS = { false, "ring", "flyout" }

--- True for a style that may be saved ("ring" or "flyout"). Default is no value, so nil is false.
function RingData.IsValidStyle(style)
  return style == "ring" or style == "flyout"
end

--- The style a ring opens in: its own style, else the main style, else "ring". Bad values count
-- as missing.
function RingData.EffectiveStyle(own, main)
  if RingData.IsValidStyle(own) then
    return own
  elseif RingData.IsValidStyle(main) then
    return main
  end
  return RingData.DEFAULT_STYLE
end

--- Steps a ring's own style by -1 or 1 through Default (nil), "ring", "flyout", with no wrap.
-- Returns `moved, style`. They're separate because nil (Default) is a valid style. At an end or
-- for a bad step: false and the current style. A bad `own` counts as Default.
function RingData.StepStyle(own, step)
  local current = RingData.IsValidStyle(own) and own or nil
  if step ~= 1 and step ~= -1 then
    return false, current
  end
  for i, style in ipairs(STYLE_STEPS) do
    if style == (current or false) then
      local target = STYLE_STEPS[i + step]
      if target == nil then
        return false, current
      end
      return true, target or nil
    end
  end
  return false, current
end

--- True when StepStyle(own, step) would move (for the editor's back and next arrows).
function RingData.CanStepStyle(own, step)
  return (RingData.StepStyle(own, step))
end

--- Cleans the account ring settings (SofaboundDB.rings) in place: a bad or missing main style
-- becomes "ring". Every other field is left alone. Never raises on garbage.
function RingData.NormalizeAccount(rings)
  if type(rings) == "table" and not RingData.IsValidStyle(rings.style) then
    rings.style = RingData.DEFAULT_STYLE
  end
  return rings
end

--- Cleans saved ring data in place. Returns `rings` and the list of usable records in order.
-- Records with a bad or duplicate ID are left untouched in the saved list but not returned.
-- Adds no ring (spec 011: no default ring). Never raises on garbage.
function RingData.Normalize(rings)
  if type(rings) ~= "table" then
    rings = {}
  end
  if type(rings.list) ~= "table" then
    rings.list = {}
  end
  local usable, seen = {}, {}
  for _, record in ipairs(rings.list) do
    if type(record) == "table" and RingData.IsValidID(record.id) then
      local key = RingData.Key(record.id)
      if not seen[key] then
        seen[key] = true
        CleanSlices(record)
        if record.macroIcon ~= nil and not RingData.IsValidMacroIcon(record.macroIcon) then
          record.macroIcon = nil
        end
        if record.style ~= nil and not RingData.IsValidStyle(record.style) then
          record.style = nil
        end
        usable[#usable + 1] = record
      end
    end
  end
  return rings, usable
end

--- Returns the usable record whose ID matches `id` case-insensitively, or nil.
function RingData.Find(rings, id)
  if type(rings) ~= "table" or type(rings.list) ~= "table" or type(id) ~= "string" then
    return nil
  end
  local key = RingData.Key(id)
  for _, record in ipairs(rings.list) do
    if type(record) == "table" and RingData.IsValidID(record.id)
        and RingData.Key(record.id) == key then
      return record
    end
  end
  return nil
end

---------------------------------------------------------------------------
-- Edits: each returns ok, reason and changes nothing when refused.
---------------------------------------------------------------------------
local function HasSlices(record)
  return type(record) == "table" and type(record.slices) == "table"
end

function RingData.AddSlice(record, kind, id)
  if not HasSlices(record) or not RingData.IsValidSliceID(kind, id) then
    return false, "badentry"
  end
  local slices = record.slices
  for _, slice in ipairs(slices) do
    if slice.kind == kind and slice.id == id then
      return false, "duplicate"
    end
  end
  if #slices >= RingData.MAX_SLICES then
    return false, "full"
  end
  slices[#slices + 1] = { kind = kind, id = id }
  return true
end

function RingData.RemoveSlice(record, index)
  if not HasSlices(record) then
    return false, "badentry"
  end
  local slices = record.slices
  if not IsPositiveInteger(index) or index > #slices then
    return false, "badslice"
  end
  table_remove(slices, index)
  return true
end

local function IsSliceIndex(slices, n)
  return IsPositiveInteger(n) and n <= #slices
end

--- Removes slot `from` and inserts it at `to`; the others shift.
function RingData.MoveSlice(record, from, to)
  if not HasSlices(record) then
    return false, "badentry"
  end
  local slices = record.slices
  if not IsSliceIndex(slices, from) or not IsSliceIndex(slices, to) then
    return false, "badslice"
  end
  table_insert(slices, to, table_remove(slices, from))
  return true
end

function RingData.SwapSlices(record, a, b)
  if not HasSlices(record) then
    return false, "badentry"
  end
  local slices = record.slices
  if not IsSliceIndex(slices, a) or not IsSliceIndex(slices, b) then
    return false, "badslice"
  end
  slices[a], slices[b] = slices[b], slices[a]
  return true
end

function RingData.Clear(record)
  if not HasSlices(record) then
    return false, "badentry"
  end
  for i = #record.slices, 1, -1 do
    record.slices[i] = nil
  end
  return true
end

---------------------------------------------------------------------------
-- Grey decision (plain values only)
---------------------------------------------------------------------------
-- Kinds greyed on `known` / `usable` (callers fill those per kind; spec 015 for the collections).
local KNOWN_USABLE_KINDS = { spell = true, mount = true, pet = true, toy = true, macro = true }

--- entry = { kind, count, known, usable, active, onCooldown }. A real cooldown greys any kind. An
-- item is greyed with no count; a spell, mount, pet, toy or macro when not known or not usable, except the
-- active mount (like Blizzard's action bar). An emote is never greyed. Any other kind is greyed.
function RingData.IsGreyed(entry)
  if type(entry) ~= "table" then
    return true
  end
  if entry.kind == "emote" then
    return false -- no cooldown to read, always usable (spec 030)
  end
  if entry.onCooldown then
    return true
  end
  if entry.kind == "item" then
    return type(entry.count) ~= "number" or entry.count <= 0
  elseif entry.kind == "mount" and entry.active == true then
    return false
  elseif KNOWN_USABLE_KINDS[entry.kind] then
    return not entry.known or not entry.usable
  end
  return true
end

---------------------------------------------------------------------------
-- Spell ranks (spec 014)
---------------------------------------------------------------------------
local function IsSecret(value)
  local check = _G.issecretvalue
  return type(check) == "function" and check(value) == true
end

-- A subtext counts as a rank when it is a plain, non-empty string with a digit in it (so it
-- works in every locale: "Rank 3", "Rang 3"). Never touches a secret value.
local function RankText(subtext)
  if type(subtext) ~= "string" or IsSecret(subtext) or subtext == "" then
    return nil
  end
  if string_find(subtext, "%d") then
    return subtext
  end
  return nil
end

--- "Name (Rank 3)" when `subtext` is a rank, else `name`. A secret name or subtext returns `name`
-- unchanged (no concatenation, no pattern match). Never raises.
function RingData.SpellDisplayName(name, subtext)
  if type(name) ~= "string" or IsSecret(name) then
    return name
  end
  local rank = RankText(subtext)
  if rank then
    return name .. " (" .. rank .. ")"
  end
  return name
end

--- The first run of digits in a rank subtext as a number, or nil (no rank, secret, not a string).
function RingData.RankNumber(subtext)
  local rank = RankText(subtext)
  return rank and tonumber(string_match(rank, "%d+")) or nil
end

-- Saved data is cleaned once SavedVariables have merged, before Rings.lua's OnInitialize. The
-- account style has its own callback, so it doesn't depend on the character data.
ns.OnInitialize(function()
  if ns.db then
    RingData.NormalizeAccount(ns.db.rings)
  end
end)

ns.OnInitialize(function()
  if ns.charDB then
    RingData.Normalize(ns.charDB.rings)
  end
end)
