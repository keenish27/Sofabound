-- The player's macros for ring slices (spec 042). Read only: nothing here creates, edits or runs one.
-- A slice's ID is "<scope>:<name>" (RingData.SplitMacroID), because a macro's index changes when
-- others are added or deleted. Every value from the game is checked for secrets before it's used.
local _, ns = ...

local type, pcall, tonumber, ipairs = type, pcall, tonumber, ipairs
local string_lower, string_find, string_gsub = string.lower, string.find, string.gsub
local math_min = math.min
local RingData = ns.RingData

local RingMacros = {}
ns.RingMacros = RingMacros

local SUFFIXES = { account = " (General)", character = " (Character)" }
local OTHER_SCOPE = { account = "character", character = "account" }

local snapshot = nil -- both lists as last read (Snapshot)

-- `value` when it has type `kind` and isn't secret, else nil.
local function Plain(value, kind)
  local check = issecretvalue
  if type(check) == "function" and check(value) then
    return nil
  end
  return type(value) == kind and value or nil
end

--- True when a macro's text opens a Sofabound ring (spec 042 rule 3). Pure; never raises.
function RingMacros.OpensRing(text)
  return type(text) == "string" and string_find(string_lower(text), "sofaboundring", 1, true) ~= nil
end

local function Limit(key, fallback)
  local consts = type(Constants) == "table" and Constants.MacroConsts
  local max = type(consts) == "table" and Plain(consts[key], "number")
  return max and max >= 1 and max or fallback
end

-- The number of account and character macros (0 when unreadable).
local function Counts()
  if type(GetNumMacros) ~= "function" then
    return 0, 0
  end
  local ok, account, character = pcall(GetNumMacros)
  if not ok then
    return 0, 0
  end
  return Plain(account, "number") or 0, Plain(character, "number") or 0
end

-- The macro's name, icon and text; each is nil when it can't be read.
local function ReadMacro(index)
  if type(GetMacroInfo) ~= "function" then
    return nil
  end
  local ok, name, icon, text = pcall(GetMacroInfo, index)
  if not ok then
    return nil
  end
  return Plain(name, "string"), Plain(icon, "number") or Plain(icon, "string"), Plain(text, "string")
end

-- The name as compared in any case. string.lower only knows ASCII, so other letters all become one
-- placeholder: a false match only means the index is used, but a missed one could run the wrong macro.
local function Fold(name)
  return string_lower((string_gsub(name, "[^%z\1-\127]+", "\1")))
end

local function AddMacro(snap, scope, index)
  local name, icon, text = ReadMacro(index)
  if not name then
    snap.unread = true
    return
  end
  local id = scope .. ":" .. name
  local macro = { id = id, scope = scope, name = name, displayName = name, icon = icon, text = text, index = index }
  snap.byIndex[index] = macro
  snap.any = true
  local folded = Fold(name)
  snap.holders[folded] = (snap.holders[folded] or 0) + 1
  -- Unreadable text might open a ring, so that macro can't be used either.
  if text and not RingMacros.OpensRing(text) and not snap.byID[id] and RingData.IsValidSliceID("macro", id) then
    snap.byID[id] = macro
    snap.listed[#snap.listed + 1] = macro
  end
end

local function AddList(snap, scope, base, count, max)
  for index = base + 1, base + math_min(count, max) do
    AddMacro(snap, scope, index)
  end
end

-- Reads both lists: `byIndex` (every macro), `byID` and `listed` (those a slice can use), `holders`
-- (how many macros have each folded name) and `unread` (a name couldn't be read).
local function Scan()
  local snap = { byIndex = {}, byID = {}, listed = {}, holders = {} }
  local account, character = Counts()
  local accountMax = Limit("MAX_ACCOUNT_MACROS", 120)
  AddList(snap, "account", 0, account, accountMax)
  AddList(snap, "character", accountMax, character, Limit("MAX_CHARACTER_MACROS", 30))
  for _, macro in ipairs(snap.listed) do
    if snap.byID[OTHER_SCOPE[macro.scope] .. ":" .. macro.name] then
      macro.displayName = macro.name .. SUFFIXES[macro.scope]
    end
  end
  return snap
end

-- An empty result isn't kept: the game may not have loaded the macros yet.
local function Snapshot()
  if snapshot then
    return snapshot
  end
  local snap = Scan()
  if snap.any then
    snapshot = snap
  end
  return snap
end

--- Drops the snapshot, so the next read scans both lists again.
function RingMacros.Reset()
  snapshot = nil
end

-- snapshot[map][key] with its icon read again, since #showtooltip can change it with no event. Scans
-- again when that index now holds another macro. The text is compared too: the next macro may have the
-- same name.
local function Fresh(map, key)
  local macro = Snapshot()[map][key]
  if not macro then
    return nil
  end
  local name, icon, text = ReadMacro(macro.index)
  if name == macro.name and text == macro.text then
    macro.icon = icon
    return macro
  end
  RingMacros.Reset()
  return Snapshot()[map][key]
end

--- The macro a slice ID means, or nil when it's missing: { id, scope, name, displayName, icon (nil when
-- unreadable), text, index }. Callers mustn't change it.
function RingMacros.Resolve(id)
  if not RingData.IsValidSliceID("macro", id) then
    return nil
  end
  return Fresh("byID", id)
end

--- The macro at a game index, ring macros included, as Resolve's table (`text` may be nil), or nil.
-- A slice can stand for it only if Resolve(macro.id) has the same `index`.
function RingMacros.AtIndex(index)
  if not Plain(index, "number") then
    return nil
  end
  return Fresh("byIndex", index)
end

--- A new array of the macros that can be added (Resolve's tables), account ones first.
function RingMacros.List()
  local out = {}
  for _, listed in ipairs(Snapshot().listed) do
    out[#out + 1] = RingMacros.Resolve(listed.id)
  end
  return out
end

--- The `macro` attribute for a slice ID: the name when it can only mean this macro, else its current
-- index. Nil when the macro is missing. The game reads a number-like name as an index.
function RingMacros.ActionValue(id)
  local macro = RingMacros.Resolve(id)
  if not macro then
    return nil
  end
  local snap = Snapshot()
  if snap.unread or snap.holders[Fold(macro.name)] ~= 1 or tonumber(macro.name) then
    return macro.index
  end
  return macro.name
end
