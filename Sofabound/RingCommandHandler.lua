-- `/sofa ring [ID] <subcommand> [args]`: runs what RingCommands.lua parsed. Typed names become IDs here;
-- every change goes through the edit API in Rings.lua, which checks it and gives the message to print.
-- `list` works any time. Edits and `macro` are refused in combat.
local _, ns = ...

local type, ipairs, pcall, tonumber, select = type, ipairs, pcall, tonumber, select
local string_lower, string_match = string.lower, string.match
local InCombatLockdown = InCombatLockdown
-- C_Timer and PickupMacro are read at call time: either may be missing.

local RingData, Rings = ns.RingData, ns.Rings
local CallAPI, IsSecret = ns.CallAPI, ns.IsSecret

local RingCommandHandler = {}
ns.RingCommandHandler = RingCommandHandler

RingCommandHandler.NO_RINGS_TEXT = "You have no rings. Create one with /sofa ring new or /sofa rings."

local function IsPlainString(value)
  return type(value) == "string" and not IsSecret(value)
end

-- Player-typed text echoed to chat: `|` doubled so it can't start an escape sequence.
local function EscapeTyped(text)
  return (text:gsub("|", "||"))
end

local function PrintUsage(note)
  for i, line in ipairs(ns.RingCommands.UsageLines()) do
    local say = i == 1 and ns.Print or ns.PrintRaw
    say(line)
  end
  if note then
    ns.PrintRaw(note)
  end
end

---------------------------------------------------------------------------
-- `add`: finding what the typed text names
---------------------------------------------------------------------------
-- Bag item whose full name matches `wanted` (lowercased). Returns its item ID, or nil plus
-- whether some bag item's name wasn't cached yet (those are requested and skipped).
local function FindBagItem(wanted)
  local uncached, seen = false, {}
  for bag = 0, ns.RingPicker.BagLast() do
    local slots = tonumber(CallAPI("C_Container", "GetContainerNumSlots", bag)) or 0
    for slot = 1, slots do
      local id = CallAPI("C_Container", "GetContainerItemID", bag, slot)
      if type(id) == "number" and not seen[id] then
        seen[id] = true
        local name = CallAPI("C_Item", "GetItemNameByID", id)
        if IsPlainString(name) then
          if string_lower(name) == wanted then
            return id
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

-- What a typed name means: "item" or "spell" and its ID (bags first, then the spellbook), or nil, nil
-- and the message.
local function FindByName(name)
  local itemID, stillLoading = FindBagItem(string_lower(name))
  if itemID then
    return "item", itemID
  end
  local spellID = FindSpellByName(name)
  if spellID then
    return "spell", spellID
  end
  local text = "Nothing called \"" .. EscapeTyped(name) .. "\" is in your bags or spellbook."
  if stillLoading then
    text = text .. " Some bag items are still loading; try again in a moment."
  end
  return nil, nil, text
end

-- The picker lists that name lookups reuse (RingPicker.lua), by add keyword.
local COLLECTION_LISTS = { mount = "Mounts", pet = "Pets", toy = "Toys" }
local COLLECTION_UNKNOWN = { mount = "collected mount", pet = "pet", toy = "toy" }

-- ID of the listed row whose name is `name` (case-insensitive), or nil. Placeholder rows have no
-- real name yet and never match.
local function FindListed(kind, name)
  local picker = ns.RingPicker
  local list = picker and picker[COLLECTION_LISTS[kind]]
  if type(list) ~= "function" then
    return nil
  end
  local ok, rows = pcall(list, {})
  if not ok or type(rows) ~= "table" then
    return nil
  end
  local wanted = string_lower(name)
  for _, row in ipairs(rows) do
    if not row.loading and IsPlainString(row.name) and string_lower(row.name) == wanted then
      return row.id
    end
  end
  return nil
end

local function ToyFilterNote()
  local picker = ns.RingPicker
  local hiding = picker and picker.ToyFilterHiding
  if type(hiding) == "function" and select(2, pcall(hiding)) == true then
    return " Your Toy Box filters hide some toys (Collections > Toys)."
  end
  return ""
end

-- `add mount|pet|toy ...` text to a collection ID: id, or nil plus the message.
local function CollectionID(entry)
  local kind = entry.kind
  if entry.id then
    return entry.id
  elseif entry.spellID then
    local id = CallAPI("C_MountJournal", "GetMountFromSpell", entry.spellID)
    if type(id) == "number" and not IsSecret(id) and id > 0 then
      return id
    end
    return nil, "That isn't a mount."
  end
  local id = FindListed(kind, entry.name)
  if id then
    return id
  end
  local text = "No " .. COLLECTION_UNKNOWN[kind] .. " named " .. EscapeTyped(entry.name) .. "."
  return nil, kind == "toy" and (text .. ToyFilterNote()) or text
end

---------------------------------------------------------------------------
-- `add <item>` with an item whose data isn't loaded yet (032 F1, probe P1: it has no name and no
-- spell until it loads, so the no-use rule can't be checked). The data is requested, nothing is
-- printed yet, and { ring ID, item ID } waits here (one per ring and item, not saved: a reload drops
-- it, silently). GET_ITEM_INFO_RECEIVED or ITEM_DATA_LOAD_RESULT for the item runs the add again
-- through Rings.AddEntry and prints its message once; a failed load prints the unknown-item text.
-- Whether those events fire on Forever after RequestLoadItemDataByID is unconfirmed (P1 only saw the
-- data by polling), so a C_Timer.After chain also checks every ITEM_POLL_SECONDS while anything waits:
-- a poll that sees the name finishes the add the same way, and after ITEM_POLL_COUNT polls the add
-- goes ahead unloaded, through Rings.AddEntry as before 032 F1 (not refused, since it can't be
-- checked), so the command is never silent. Event or poll, whichever comes first, prints once.
-- C_Timer is read at call time; without it only the events finish an add.
---------------------------------------------------------------------------
RingCommandHandler.ITEM_POLL_SECONDS = 1
RingCommandHandler.ITEM_POLL_COUNT = 10

local pendingItemAdds = {} -- { ringID, key, itemID, polls }, in request order
local polling = false -- a poll is queued
local SchedulePoll -- forward

local function IsPendingItemAdd(key, itemID)
  for _, pending in ipairs(pendingItemAdds) do
    if pending.key == key and pending.itemID == itemID then
      return true
    end
  end
  return false
end

-- True when `id` is a real item whose name isn't loaded: its data is requested and the add waits
-- (a repeat while it waits prints nothing either). False when the add can run now.
local function WaitForItem(ring, id)
  if not RingData.IsValidSliceID("item", id) then
    return false
  end
  local itemID = CallAPI("C_Item", "GetItemInfoInstant", id)
  if type(itemID) ~= "number" or IsSecret(itemID) or itemID <= 0 then
    return false
  end
  if IsPlainString(CallAPI("C_Item", "GetItemNameByID", itemID)) then
    return false
  end
  CallAPI("C_Item", "RequestLoadItemDataByID", itemID)
  if not IsPendingItemAdd(ring.key, itemID) then
    pendingItemAdds[#pendingItemAdds + 1] = {
      ringID = ring.id, key = ring.key, itemID = itemID, polls = RingCommandHandler.ITEM_POLL_COUNT,
    }
  end
  SchedulePoll()
  return true
end

-- Runs a waiting add again (its data loaded, or the polls ran out) and prints its message.
local function FinishItemAdd(pending)
  local _, message = Rings.AddEntry(Rings.Get(pending.ringID), "item", pending.itemID)
  ns.Print(message)
end

-- One poll: finishes each waiting add whose name is now loaded, or whose polls ran out.
local function PollPendingItems()
  polling = false
  local due, kept = {}, {}
  for _, pending in ipairs(pendingItemAdds) do
    pending.polls = pending.polls - 1
    if pending.polls <= 0 or IsPlainString(CallAPI("C_Item", "GetItemNameByID", pending.itemID)) then
      due[#due + 1] = pending
    else
      kept[#kept + 1] = pending
    end
  end
  pendingItemAdds = kept
  for _, pending in ipairs(due) do
    FinishItemAdd(pending)
  end
  SchedulePoll()
end

-- Queues the next poll while anything waits (one at a time); nothing without C_Timer.
SchedulePoll = function()
  local after = C_Timer and C_Timer.After
  if polling or #pendingItemAdds == 0 or type(after) ~= "function" then
    return
  end
  polling = true
  after(RingCommandHandler.ITEM_POLL_SECONDS, PollPendingItems)
end

-- The pending adds for `itemID`, taken out of the list (so the second load event finds none).
local function TakePendingItemAdds(itemID)
  local taken, kept = {}, {}
  for _, pending in ipairs(pendingItemAdds) do
    if pending.itemID == itemID then
      taken[#taken + 1] = pending
    else
      kept[#kept + 1] = pending
    end
  end
  pendingItemAdds = kept
  return taken
end

local function OnItemLoaded(itemID, success)
  if #pendingItemAdds == 0 or type(itemID) ~= "number" or IsSecret(itemID) then
    return
  end
  local failed = success == false
  for _, pending in ipairs(TakePendingItemAdds(itemID)) do
    if failed then
      ns.Print(Rings.UNKNOWN_ITEM_TEXT(itemID))
    else
      FinishItemAdd(pending)
    end
  end
end

ns.RegisterEvent("GET_ITEM_INFO_RECEIVED", OnItemLoaded)
ns.RegisterEvent("ITEM_DATA_LOAD_RESULT", OnItemLoaded)

---------------------------------------------------------------------------
-- Subcommands
---------------------------------------------------------------------------
local function Macro(ring)
  local index, message, note = Rings.EnsureMacro(ring)
  if index then
    PickupMacro(index)
    ns.Print("The " .. ring.names.macro .. " macro is on your cursor. Drop it on an action bar slot.")
  else
    ns.Print(message)
  end
  if note then
    ns.Print(note)
  end
end

local function List(record, display)
  local slices = record.slices
  if #slices == 0 then
    ns.Print(ns.Ring.EMPTY_TEXT:format(display))
    return
  end
  ns.Print(display .. ":")
  for i, slice in ipairs(slices) do
    ns.Print("  " .. i .. ". " .. Rings.SliceName(slice) .. " (" .. slice.kind .. ")")
  end
end

local function Add(ring, rest)
  local entry = ns.RingCommands.ParseEntry(rest)
  if not entry then
    ns.Print("Add what? /sofa ring add <item or spell>, or add mount|pet|toy <name or link>")
    return
  end
  if entry.kind == "usage" then
    ns.Print(ns.RingCommands.COLLECTION_USAGE[entry.word])
    return
  end
  local kind, id = entry.kind, entry.id
  local name, why
  if COLLECTION_LISTS[kind] then
    id, why = CollectionID(entry)
  elseif kind == "name" then
    kind, id, why = FindByName(entry.name)
    name = EscapeTyped(entry.name)
  elseif kind == "item" and WaitForItem(ring, id) then
    return -- printed once the item's data loads (see WaitForItem)
  end
  ns.Print(why or select(2, Rings.AddEntry(ring, kind, id, name)))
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

local function ParseSlot(text)
  local a, b = string_match(text, "^(%d+)%s+(%d+)$")
  if a then
    return tonumber(a), tonumber(b)
  end
  return nil
end

local function Move(ring, rest)
  local display, count = ring.names.display, #ring.record.slices
  if count == 0 then
    ns.Print(ns.Ring.EMPTY_TEXT:format(display))
    return
  end
  local from, to = ParseSlot(rest)
  if not from or from < 1 or from > count or to < 1 or to > count then
    ns.Print(Rings.NO_SUCH_SLICE_TEXT(display, count) .. " Use /sofa ring move <from> <to>.")
    return
  end
  local _, message = Rings.MoveSlot(ring, from, to)
  ns.Print(message)
end

local function Delete(ring)
  local _, message = Rings.Delete(ring.id)
  ns.Print(message)
end

local function Rename(ring, rest)
  if rest == "" then
    ns.Print(ns.RingCommands.RENAME_USAGE)
    return
  end
  local _, message = Rings.Rename(ring.id, rest)
  ns.Print(message)
end

local EDITS = {
  add = Add, remove = Remove, clear = Clear, macro = Macro, move = Move, delete = Delete,
  rename = Rename,
}

--- The text for a saved ring past the first MAX_RINGS, which has no frames this session.
function RingCommandHandler.HIDDEN_RING_TEXT(id)
  return RingData.Names(id).display .. " isn't shown (only the first " .. RingData.MAX_RINGS
    .. " rings are). Delete a ring to show it."
end

--- The text for an ID that isn't a saved ring (the typed ID's `|` doubled).
function RingCommandHandler.UNKNOWN_RING_TEXT(typed)
  return "No ring named " .. EscapeTyped(typed) .. ". /sofa ring list shows your rings."
end

local function IsVisible(record)
  for _, visible in ipairs(Rings.VisibleRecords()) do
    if visible == record then
      return true
    end
  end
  return false
end

local function ListAll()
  local records = Rings.VisibleRecords()
  if #records == 0 then
    ns.Print(RingCommandHandler.NO_RINGS_TEXT)
    return
  end
  for _, record in ipairs(records) do
    local count = #record.slices
    ns.Print(RingData.Names(record.id).display .. ": " .. count .. (count == 1 and " slice" or " slices"))
  end
end

local function OpenEditor()
  local editor = ns.RingEditor
  if type(editor) == "table" and type(editor.Open) == "function" then
    editor.Open()
  else
    PrintUsage()
  end
end

local function NewRing()
  local ok, result = Rings.Create()
  ns.Print(ok and ("Created " .. result.names.display .. ".") or result)
end

-- Handles the subcommands that take no ring. Returns true when it did.
local function HandleNoRing(parsed)
  if parsed.sub == "open" then
    OpenEditor()
  elseif parsed.sub == "new" then
    if InCombatLockdown() then
      ns.Print(Rings.COMBAT_TEXT)
    else
      NewRing()
    end
  elseif parsed.sub == "list" and not parsed.id then
    ListAll()
  else
    return false
  end
  return true
end

-- The saved record a command without an ID means: the first visible ring.
local function DefaultRecord()
  return Rings.VisibleRecords()[1]
end

--- `/sofa ring ...` handler. `list` works in combat; every edit is refused there.
function RingCommandHandler.Handle(args)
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
  if HandleNoRing(parsed) then
    return
  end
  local record
  if parsed.id then
    record = Rings.Record(parsed.id)
    if not record then
      ns.Print(RingCommandHandler.UNKNOWN_RING_TEXT(parsed.id))
      return
    end
  else
    record = DefaultRecord()
    if not record then
      ns.Print(RingCommandHandler.NO_RINGS_TEXT)
      return
    end
  end
  if parsed.sub == "list" then
    List(record, RingData.Names(record.id).display)
    return
  end
  if InCombatLockdown() then
    ns.Print(Rings.COMBAT_TEXT)
    return
  end
  local ring = Rings.Get(record.id)
  if not ring then
    ns.Print(IsVisible(record) and Rings.UNAVAILABLE_TEXT or RingCommandHandler.HIDDEN_RING_TEXT(record.id))
    return
  end
  local edit = EDITS[parsed.sub]
  if edit then
    edit(ring, parsed.rest)
  else
    PrintUsage()
  end
end

ns.RegisterSlashCommand("ring", RingCommandHandler.Handle, "Manage your rings from chat (see /sofa ring help)")
