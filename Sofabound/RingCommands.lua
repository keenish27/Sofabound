-- Ring command parsing (no WoW API calls): `/sofa ring [id] <sub> [rest]` and add-entry text.
-- The `ring` slash command itself lives in RingCommandHandler.lua; this file is only the parser and the help.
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

--- The line printed when `rename` has no new ID.
RingCommands.RENAME_USAGE = "/sofa ring [id] rename <NewID> - Give the ring a new ID"

--- Parses the text after `/sofa ring`. Empty text means `open` (the editor). An omitted ID is nil
-- (the handler picks the first ring). Returns
-- `{ ok = true, id, sub, rest }` or `{ ok = false, reason = "usage"|"badid"|"spaces", id }`.
function RingCommands.Parse(args)
  if type(args) ~= "string" then
    return Usage("usage")
  end
  local first, afterFirst = string_match(args, "^%s*(%S+)%s*(.-)%s*$")
  if not first then
    return { ok = true, sub = "open", rest = "" }
  end
  if IsReserved(first) then
    local sub = string_lower(first)
    if sub == "help" or (sub == "new" and afterFirst ~= "") then
      return Usage("usage")
    end
    return { ok = true, sub = sub, rest = afterFirst }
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
  if sub == "help" or sub == "new" then
    return Usage("usage", first)
  end
  return { ok = true, id = first, sub = sub, rest = rest }
end

-- Spec 015: add text can start with a keyword. A bag item whose name starts with "Mount ", "Pet "
-- or "Toy " now needs its link or ID (the keyword wins).
local COLLECTION_KEYWORDS = { mount = true, pet = true, toy = true }

local function ParseCollection(keyword, text)
  if keyword == "mount" then
    -- A Mount Journal link is |Hmount:<spellID>:...; a spell link also carries the spell ID.
    local n = string_match(text, "|Hmount:(%d+)") or string_match(text, "|Hspell:(%d+)")
    if n then
      return { kind = "mount", spellID = tonumber(n) }
    end
    return { kind = "mount", name = text }
  elseif keyword == "pet" then
    local n = string_match(text, "|Hbattlepet:(%d+)")
    if n then
      return { kind = "pet", id = tonumber(n) }
    end
    return { kind = "pet", name = text }
  end
  local n = string_match(text, "|Hitem:(%d+)") or string_match(text, "^item:(%d+)$")
    or string_match(text, "^(%d+)$")
  if n then
    return { kind = "toy", id = tonumber(n) }
  end
  return { kind = "toy", name = text }
end

--- Classifies the text given to `add`. Returns `{ kind = "item", id }`, `{ kind = "spell", id }`,
-- `{ kind = "name", name }`, nil for empty text, or for the `mount`/`pet`/`toy` keywords (case
-- does not matter): `{ kind = "mount", spellID | name }`, `{ kind = "pet", id | name }`,
-- `{ kind = "toy", id | name }`, and `{ kind = "usage", word }` for the keyword alone.
function RingCommands.ParseEntry(text)
  if type(text) ~= "string" then
    return nil
  end
  local trimmed = string_match(text, "^%s*(.-)%s*$")
  if trimmed == "" then
    return nil
  end
  local word, after = string_match(trimmed, "^(%a+)%s*(.-)$")
  word = word and string_lower(word)
  if word and COLLECTION_KEYWORDS[word] and (after == "" or string_match(trimmed, "^%a+%s")) then
    if after == "" then
      return { kind = "usage", word = word }
    end
    return ParseCollection(word, after)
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

--- The usage line printed for a bare `add mount`, `add pet` or `add toy`.
RingCommands.COLLECTION_USAGE = {
  mount = "/sofa ring [id] add mount <name or spell link> - Add a collected mount",
  pet = "/sofa ring [id] add pet <name or pet link> - Add a pet you own",
  toy = "/sofa ring [id] add toy <name, link or item ID> - Add a toy you own",
}

--- Help lines for the ring subcommands.
function RingCommands.UsageLines()
  return {
    "/sofa ring - Open the ring editor",
    "/sofa rings - Open the ring editor",
    "/sofa ring new - Create the next ring",
    "/sofa ring [id] add <item or spell> - Add an item or spell to the ring",
    RingCommands.COLLECTION_USAGE.mount,
    RingCommands.COLLECTION_USAGE.pet,
    RingCommands.COLLECTION_USAGE.toy,
    "/sofa ring [id] remove <slice number> - Remove that slice; later slices move up",
    "/sofa ring [id] move <from> <to> - Move a slice to another slot",
    "/sofa ring [id] list - Show what is in the ring (no id: every ring)",
    "/sofa ring [id] clear - Empty the ring",
    "/sofa ring [id] macro - Create the macro that opens the ring",
    "/sofa ring [id] delete - Delete the ring and its macro",
    RingCommands.RENAME_USAGE,
    "[id] is the ring's ID, and defaults to your first ring. " .. ns.RingData.ID_RULES_TEXT,
  }
end
