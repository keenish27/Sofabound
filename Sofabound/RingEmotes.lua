-- Emote names, the token list and the faction swap for emote ring slices (spec 030). No frames,
-- no events.
--
-- Reads Blizzard's globals `EmoteList`, `TextEmoteSpeechList`, `MAXEMOTEINDEX` and the
-- `EMOTEn_TOKEN` / `EMOTEn_CMD1` pairs (Blizzard_ChatFrameBase/Mainline/ChatEmoteConstants.lua),
-- and `UnitFactionGroup`. Every one is looked up through _G at call time and only read: this file
-- never writes a Blizzard global and never sorts or changes one of their tables (Tokens returns a
-- new table). A secret value is skipped, never compared.
--
-- Cache rule: the first DisplayName call with MAXEMOTEINDEX a number walks the pairs once (about
-- 600 globals) into a private token -> name map kept for the session. With MAXEMOTEINDEX not a
-- number nothing is cached, so a later call tries again.
--
-- Faction swap (PlayerToken): the faction cheer is FORTHEALLIANCE or FORTHEHORDE; the player's own
-- faction's token is used, as Blizzard's chat menu does (ChatFrameMenuButton.lua:103-113).
local _, ns = ...

local type, pcall, tostring, ipairs = type, pcall, tostring, ipairs
local string_upper, string_lower, string_sub = string.upper, string.lower, string.sub
local _G = _G
local RingData = ns.RingData

local RingEmotes = {}
ns.RingEmotes = RingEmotes

RingEmotes.ICON = 3750314 -- Blizzard's emote icon (a file ID)

local MAX_WALK = 2000 -- sanity cap on MAXEMOTEINDEX
local MAX_LIST = 200 -- sanity cap on each Blizzard list

local nameMap = nil -- token -> display name, built once

local function IsSecret(value)
  local check = _G.issecretvalue
  return type(check) == "function" and check(value) == true
end

local function PlainString(value)
  if type(value) == "string" and not IsSecret(value) then
    return value
  end
  return nil
end

-- "Dance" from "dance" or "DANCE": first byte upper case; `rest` is lower-cased when `lowerRest`.
local function Capitalize(text, lowerRest)
  local rest = string_sub(text, 2)
  if lowerRest then
    rest = string_lower(rest)
  end
  return string_upper(string_sub(text, 1, 1)) .. rest
end

-- "/dance" -> "Dance"; nil when nothing is left after the slash.
local function NameFromCommand(command)
  local text = PlainString(command)
  if not text then
    return nil
  end
  if string_sub(text, 1, 1) == "/" then
    text = string_sub(text, 2)
  end
  if text == "" then
    return nil
  end
  return Capitalize(text, false)
end

-- Walks the EMOTEn globals once; nil when MAXEMOTEINDEX isn't a number (nothing cached then).
local function BuildNameMap()
  local max = _G.MAXEMOTEINDEX
  if type(max) ~= "number" or IsSecret(max) then
    return nil
  end
  if max > MAX_WALK then
    max = MAX_WALK
  end
  local map = {}
  for i = 1, max - 1 do
    local token = PlainString(_G["EMOTE" .. i .. "_TOKEN"])
    if token and map[token] == nil then
      local name = NameFromCommand(_G["EMOTE" .. i .. "_CMD1"])
      if name then
        map[token] = name
      end
    end
  end
  return map
end

--- The name a token shows ("Dance"): Blizzard's first slash command for it, else the token with
-- only its first letter capitalized. A non-token argument gives tostring(v). Never raises.
function RingEmotes.DisplayName(token)
  if not RingData.IsValidEmoteToken(token) then
    return tostring(token)
  end
  if nameMap == nil then
    nameMap = BuildNameMap()
  end
  return nameMap and nameMap[token] or Capitalize(token, true)
end

-- Appends the valid, new tokens of one Blizzard list to `out`. A non-table list is skipped.
local function AddList(out, seen, list)
  if type(list) ~= "table" then
    return
  end
  for i, token in ipairs(list) do
    if i > MAX_LIST then
      break
    end
    if not IsSecret(token) and RingData.IsValidEmoteToken(token) and not seen[token] then
      seen[token] = true
      out[#out + 1] = token
    end
  end
end

--- A new array of the valid tokens of EmoteList then TextEmoteSpeechList, duplicates dropped, in
-- list order. Blizzard's tables are not changed.
function RingEmotes.Tokens()
  local out, seen = {}, {}
  AddList(out, seen, _G.EmoteList)
  AddList(out, seen, _G.TextEmoteSpeechList)
  return out
end

local FACTION_TOKENS = { Alliance = "FORTHEALLIANCE", Horde = "FORTHEHORDE" }

--- The token to play: the faction cheer becomes the player's own faction's. Anything else, or an
-- unreadable faction (Neutral, nil, a failure, a secret), returns the token unchanged.
function RingEmotes.PlayerToken(token)
  if token ~= "FORTHEALLIANCE" and token ~= "FORTHEHORDE" then
    return token
  end
  local get = _G.UnitFactionGroup
  if type(get) ~= "function" then
    return token
  end
  local ok, faction = pcall(get, "player")
  faction = ok and PlainString(faction) or nil
  return faction and FACTION_TOKENS[faction] or token
end

--- Drops the name map (for tests only).
function RingEmotes.ResetCache()
  nameMap = nil
end
