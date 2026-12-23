-- Thanks players who give you a long buff (spec 040).
-- Aura data can be secret: every value from the event or an API goes through Plain or ReadableTable before use.
local _, ns = ...

local abs, huge = math.abs, math.huge
local ipairs, pcall, type = ipairs, pcall, type
local C_ChatInfo, C_PartyInfo, C_UnitAuras = C_ChatInfo, C_PartyInfo, C_UnitAuras
local CreateFrame, GetPlayerInfoByGUID, GetTime, UnitGUID = CreateFrame, GetPlayerInfoByGUID, GetTime, UnitGUID
local InCombatLockdown = InCombatLockdown

local BuffThanks = {}
ns.BuffThanks = BuffThanks

ns.DB_DEFAULTS.buffThanks = { who = "off" }

local MIN_DURATION = 300 -- seconds a buff must last
local THANK_AGAIN = 300 -- seconds before the same player is thanked again
local JUST_CAST = 3 -- seconds since the cast, for the event's delay
local LISTENS = { everyone = true, group = true, notGroup = true }

local function Function(owner, name)
  local fn = type(owner) == "table" and owner[name]
  return type(fn) == "function" and fn or nil
end

local getAura = Function(C_UnitAuras, "GetAuraDataByAuraInstanceID")
local getCaster = Function(C_UnitAuras, "GetAuraCasterGUID")
local isInGroup = Function(C_PartyInfo, "IsGUIDInGroup")
local performEmote = Function(C_ChatInfo, "PerformEmote")

-- Without SettingsChanged, SettingsData leaves out the row and its page.
if not (getAura and getCaster and isInGroup and performEmote and GetPlayerInfoByGUID and UnitGUID) then return end

local frame = CreateFrame("Frame")
local inCombat = false
local quietTime = huge -- a buff cast at or before this isn't thanked; nothing is until the world has loaded
local thanked = {} -- GUID -> when

---------------------------------------------------------------------------
-- Reading values that can be secret
---------------------------------------------------------------------------
local function IsSecret(value)
  local check = issecretvalue
  return type(check) == "function" and check(value) == true
end

--- `value` when it can be read and is a `kind`, else nil.
local function Plain(value, kind)
  if IsSecret(value) or type(value) ~= kind then return nil end
  return value
end

--- `value` when it's a table whose fields can be read, else nil.
local function ReadableTable(value)
  local tbl = Plain(value, "table")
  local check = canaccesstable
  if not tbl or type(check) ~= "function" then return tbl end
  return Plain(check(tbl), "boolean") and tbl or nil -- called directly: it answers for its caller
end

--- The call's first result when it can be read and is a `kind`, else nil.
local function Read(kind, fn, ...)
  local ok, value = pcall(fn, ...)
  if not ok then return nil end
  return Plain(value, kind)
end

---------------------------------------------------------------------------
-- Which buffs, and who cast them
---------------------------------------------------------------------------
local function Who() return ns.db.buffThanks.who end

--- True for a long buff cast just now. The cast time also tells a renewal from any other change, and drops
--  old buffs that the client reports again.
local function IsNewLongBuff(aura)
  local duration, expires = Plain(aura.duration, "number"), Plain(aura.expirationTime, "number")
  if not Plain(aura.isHelpful, "boolean") or not duration or not expires or duration < MIN_DURATION then
    return false
  end
  local castAt = expires - duration
  return castAt > quietTime and abs(GetTime() - castAt) <= JUST_CAST
end

--- The caster's GUID, or nil when it's the player's own or can't be read.
local function OtherCaster(aura)
  local id = Plain(aura.auraInstanceID, "number")
  local guid = id and Read("string", getCaster, "player", id)
  local own = Read("string", UnitGUID, "player")
  if not guid or not own or guid == own then return nil end
  return guid
end

local function IsWanted(guid)
  local who = Who()
  if who == "everyone" then return true end
  return Read("boolean", isInGroup, guid) == (who == "group") -- an unreadable answer, nil, matches neither
end

--- The player's name for an emote, with the realm when it's another one. Nil for pets and NPCs.
local function PlayerName(guid)
  local _, _, _, _, _, _, name, realm = pcall(GetPlayerInfoByGUID, guid) -- a failed call leaves both nil
  name, realm = Plain(name, "string"), Plain(realm, "string")
  if not name or name == "" or not realm then return nil end
  return realm == "" and name or name .. "-" .. realm
end

---------------------------------------------------------------------------
-- Thanking
---------------------------------------------------------------------------
local function CheckAura(value)
  local aura = ReadableTable(value)
  if not aura or not IsNewLongBuff(aura) then return end
  local guid = OtherCaster(aura)
  if not guid or not IsWanted(guid) then return end
  local now = GetTime()
  if thanked[guid] and now - thanked[guid] < THANK_AGAIN then return end
  local name = PlayerName(guid)
  if not name then return end
  thanked[guid] = now -- before the emote, so a refused one isn't tried again
  -- Never without a name: the emote would go to the player's target. `true` stops red error text.
  pcall(performEmote, "THANK", name, true)
end

local function OnAuraEvent(_, _, _, updateInfo)
  if inCombat or InCombatLockdown() then return end
  local info = ReadableTable(updateInfo)
  if not info or IsSecret(info.isFullUpdate) or info.isFullUpdate then return end
  for _, aura in ipairs(ReadableTable(info.addedAuras) or {}) do CheckAura(aura) end
  for _, value in ipairs(ReadableTable(info.updatedAuraInstanceIDs) or {}) do
    local id = Plain(value, "number")
    if id then CheckAura(Read("table", getAura, "player", id)) end
  end
end

--- Listens for the player's buffs, unless the setting is Off or unknown.
function BuffThanks.SettingsChanged()
  if LISTENS[Who()] then
    frame:RegisterUnitEvent("UNIT_AURA", "player")
  else
    frame:UnregisterEvent("UNIT_AURA")
  end
end

frame:SetScript("OnEvent", OnAuraEvent)

ns.RegisterEvent("PLAYER_ENTERING_WORLD", function() quietTime = GetTime() end)
ns.OnCombatStart(function() inCombat = true end)
ns.OnCombatEnd(function()
  if InCombatLockdown() then return end
  inCombat, quietTime = false, GetTime()
end)
ns.OnInitialize(BuffThanks.SettingsChanged)
