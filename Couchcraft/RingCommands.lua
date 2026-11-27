-- Ring command parsing (no WoW API calls): `/cc ring [id] <sub> [rest]` and add-entry text.
-- The `ring` slash command itself is registered later (T8); this file is only the parser.
local _, ns = ...

local tonumber, type = tonumber, type
local string_lower, string_match = string.lower, string.match

local RingCommands = {}
ns.RingCommands = RingCommands

--- Note T8 prints with the usage lines when a ring ID contained spaces.
RingCommands.SPACES_NOTE = "Ring IDs can't contain spaces."

-- ns.RingData is read at call time so load order between the two files doesn't matter.
local function IsReserved(word)
  return ns.RingData.RESERVED[string_lower(word)] == true
end

local function Usage(reason, id)
  return { ok = false, reason = reason, id = id }
end

--- Parses the text after `/cc ring`. Returns
-- `{ ok = true, id, sub, rest }` or `{ ok = false, reason = "usage"|"badid"|"spaces", id }`.
function RingCommands.Parse(args)
  if type(args) ~= "string" then
    return Usage("usage")
  end
  local first, afterFirst = string_match(args, "^%s*(%S+)%s*(.-)%s*$")
  if not first then
    return Usage("usage")
  end
  if IsReserved(first) then
    local sub = string_lower(first)
    if sub == "help" then
      return Usage("usage")
    end
    return { ok = true, id = ns.RingData.DEFAULT_ID, sub = sub, rest = afterFirst }
  end
  if afterFirst == "" then
    return Usage("usage")
  end
  if not ns.RingData.IsValidID(first) then
    return Usage("badid", first)
  end
  local second, rest = string_match(afterFirst, "^(%S+)%s*(.-)$")
  if not IsReserved(second) then
    return Usage("spaces", first)
  end
  local sub = string_lower(second)
  if sub == "help" then
    return Usage("usage", first)
  end
  return { ok = true, id = first, sub = sub, rest = rest }
end

--- Classifies the text given to `add`. Returns `{ kind = "item", id }`, `{ kind = "spell", id }`,
-- `{ kind = "name", name }` or nil for empty text.
function RingCommands.ParseEntry(text)
  if type(text) ~= "string" then
    return nil
  end
  local trimmed = string_match(text, "^%s*(.-)%s*$")
  if trimmed == "" then
    return nil
  end
  local n = string_match(trimmed, "|Hitem:(%d+)")
  if n then
    return { kind = "item", id = tonumber(n) }
  end
  n = string_match(trimmed, "|Hspell:(%d+)")
  if n then
    return { kind = "spell", id = tonumber(n) }
  end
  n = string_match(trimmed, "^item:(%d+)$") or string_match(trimmed, "^(%d+)$")
  if n then
    return { kind = "item", id = tonumber(n) }
  end
  return { kind = "name", name = trimmed }
end

--- Help lines for the ring subcommands.
function RingCommands.UsageLines()
  return {
    "/cc ring [id] add <item or spell> - Add an item or spell to the ring",
    "/cc ring [id] remove <slice number> - Remove that slice; later slices move up",
    "/cc ring [id] list - Show what is in the ring",
    "/cc ring [id] clear - Empty the ring",
    "/cc ring [id] macro - Create the macro that opens the ring",
    "[id] is the ring's ID, and defaults to " .. ns.RingData.DEFAULT_ID .. ". " .. ns.RingData.ID_RULES_TEXT,
  }
end
