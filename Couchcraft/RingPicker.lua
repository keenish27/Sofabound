-- The lists behind the ring editor's "Add slice" picker (spec 011 T8): usable bag items and the
-- player's active spells. No frames here; RingEditor.lua draws the rows.
--
-- Row: { kind = "item" | "spell", id, name (spells: with the rank, "Fireball (Rank 3)"), baseName
-- and rank (spells: plain name and rank number or nil, for sorting), icon, count (items only), loading (placeholder for
-- an item whose data isn't cached yet), disabled (already in the ring: same kind and id) }.
--
-- Rules:
--  * Every Blizzard API is looked up at call time and called under pcall; a missing one gives an
--    empty list, never an error.
--  * Items: bags 0..NUM_BAG_SLOTS (C_Container.GetContainerItemInfo), one row per item ID with
--    the stack counts added up. An item is usable when C_Item.GetItemSpell(id) returns a spell
--    (it has a use effect; "usable right now" would hide a potion on cooldown). An item whose name
--    isn't cached gets a load request and a placeholder row, and is re-checked when the editor
--    sees GET_ITEM_INFO_RECEIVED / ITEM_DATA_LOAD_RESULT. Placeholders sort last.
--  * Spells: spell book skill lines (not hidden, not off-spec) in the player bank, items of type
--    Spell that aren't passive or off-spec, one row per spell ID. Flyouts, future spells and pet
--    actions are skipped.
--  * Spell rank (spec 014): a row's name is RingData.SpellDisplayName(name, subName). Rows sort by
--    plain name, then rank ascending (unranked first), then ID. Every known rank is listed: the
--    spellbook's "show all ranks" setting and IsSpellBookItemLowRank are not read. An empty
--    subName requests the spell's data (once per ID, RingDisplay.RequestSpellData).
--  * Secret values are never compared: a secret field makes its row (or line) be skipped.
local _, ns = ...

local type, pcall, tonumber, tostring, ipairs, pairs =
  type, pcall, tonumber, tostring, ipairs, pairs
local table_sort, string_lower = table.sort, string.lower
local _G = _G
-- Enum, NUM_BAG_SLOTS, issecretvalue and the C_ tables are read at call time.

local RingPicker = {}
ns.RingPicker = RingPicker

-- The export's values (SpellBookConstantsDocumentation.lua), used when Enum lacks the names.
local FALLBACK_BANK_PLAYER = 0
local FALLBACK_TYPE_SPELL = 1
local MAX_BAG_FALLBACK = 4
local MAX_LINE_ITEMS = 2000 -- sanity cap on one skill line's item count

RingPicker.TABS = { "items", "spells" }

local function PassResults(ok, ...)
  if ok then return ... end
  return nil
end

local function CallAPI(space, name, ...)
  local api = _G[space]
  local fn = type(api) == "table" and api[name]
  if type(fn) ~= "function" then return nil end
  return PassResults(pcall(fn, ...))
end

local function IsSecret(value)
  local check = _G.issecretvalue
  return type(check) == "function" and check(value) == true
end

local function PlainString(value)
  return type(value) == "string" and not IsSecret(value) and value ~= ""
end

local function PlainNumber(value)
  return type(value) == "number" and not IsSecret(value) and value == value
end

local function BagLast()
  local count = _G.NUM_BAG_SLOTS
  if type(count) ~= "number" or count < 0 or count > 20 then
    count = ns.Rings and ns.Rings.FALLBACK_BAG_SLOTS or MAX_BAG_FALLBACK
  end
  return count
end

local function EnumValue(group, name, fallback)
  local enum = _G.Enum
  local values = type(enum) == "table" and enum[group]
  local value = type(values) == "table" and values[name]
  if type(value) == "number" then return value end
  return fallback
end

--- Set of "kind:id" keys for a ring's saved slices (nil or junk gives an empty set).
local function TakenSet(slices)
  local taken = {}
  if type(slices) == "table" then
    for _, slice in ipairs(slices) do
      if type(slice) == "table" then taken[tostring(slice.kind) .. ":" .. tostring(slice.id)] = true end
    end
  end
  return taken
end

local function Order(a, b)
  if a.loading ~= b.loading then return b.loading == true end
  local an, bn = string_lower(a.baseName or a.name), string_lower(b.baseName or b.name)
  if an ~= bn then return an < bn end
  local ar, br = a.rank or -1, b.rank or -1
  if ar ~= br then return ar < br end
  return a.id < b.id
end

local function Finish(byID, kind, taken)
  local rows = {}
  for _, row in pairs(byID) do
    row.disabled = taken[kind .. ":" .. row.id] == true
    rows[#rows + 1] = row
  end
  table_sort(rows, Order)
  return rows
end

---------------------------------------------------------------------------
-- Items
---------------------------------------------------------------------------
local function ItemRow(info)
  local id = info.itemID
  if not PlainNumber(id) or id <= 0 then return nil end
  local count = PlainNumber(info.stackCount) and info.stackCount or 1
  return id, count, info.iconFileID
end

-- Adds one bag stack. `skip[id]` remembers items without a use effect so they're looked up once.
local function AddItem(byID, skip, id, count, icon)
  local row = byID[id]
  if row then
    row.count = row.count + count
    return
  end
  if skip[id] then return end
  local name = CallAPI("C_Item", "GetItemNameByID", id)
  local loading = not PlainString(name)
  if loading then
    CallAPI("C_Item", "RequestLoadItemDataByID", id)
  elseif CallAPI("C_Item", "GetItemSpell", id) == nil then
    skip[id] = true
    return
  end
  local fileID = icon
  if loading then
    fileID = ns.RingDisplay.QUESTION_MARK
  elseif not PlainNumber(fileID) then
    fileID = CallAPI("C_Item", "GetItemIconByID", id)
  end
  byID[id] = {
    kind = "item", id = id, count = count, loading = loading,
    name = loading and ("item:" .. id) or name,
    icon = fileID or ns.RingDisplay.QUESTION_MARK,
  }
end

--- Usable bag items (see the header), sorted by name with placeholders last. `slices` is the
-- ring's saved slice list; rows already in it are `disabled`.
function RingPicker.Items(slices)
  local byID, skip = {}, {}
  for bag = 0, BagLast() do
    local numSlots = tonumber(CallAPI("C_Container", "GetContainerNumSlots", bag)) or 0
    for slot = 1, numSlots do
      local info = CallAPI("C_Container", "GetContainerItemInfo", bag, slot)
      if type(info) == "table" then
        local id, count, icon = ItemRow(info)
        if id then AddItem(byID, skip, id, count, icon) end
      end
    end
  end
  return Finish(byID, "item", TakenSet(slices))
end

---------------------------------------------------------------------------
-- Spells
---------------------------------------------------------------------------
local function UsableLine(line)
  return type(line) == "table" and line.shouldHide ~= true and line.offSpecID == nil
    and not IsSecret(line.shouldHide) and PlainNumber(line.itemIndexOffset)
    and PlainNumber(line.numSpellBookItems)
end

local function AddSpell(byID, item, spellType)
  if type(item) ~= "table" or item.itemType ~= spellType then return end
  if item.isPassive ~= false or item.isOffSpec ~= false then return end
  local id = item.spellID
  if not PlainNumber(id) or id <= 0 or byID[id] or not PlainString(item.name) then return end
  local subName = item.subName
  if type(subName) ~= "string" or (not IsSecret(subName) and subName == "") then
    ns.RingDisplay.RequestSpellData(id)
  end
  byID[id] = {
    kind = "spell", id = id, baseName = item.name, rank = ns.RingData.RankNumber(subName),
    name = ns.RingData.SpellDisplayName(item.name, subName),
    icon = PlainNumber(item.iconID) and item.iconID or ns.RingDisplay.QUESTION_MARK,
  }
end

--- Active, non-passive spells of the player's current spec, sorted by name. See `Items`.
function RingPicker.Spells(slices)
  local byID = {}
  local bank = EnumValue("SpellBookSpellBank", "Player", FALLBACK_BANK_PLAYER)
  local spellType = EnumValue("SpellBookItemType", "Spell", FALLBACK_TYPE_SPELL)
  local lines = tonumber(CallAPI("C_SpellBook", "GetNumSpellBookSkillLines")) or 0
  for index = 1, lines do
    local line = CallAPI("C_SpellBook", "GetSpellBookSkillLineInfo", index)
    if UsableLine(line) then
      local last = line.itemIndexOffset + line.numSpellBookItems
      if line.numSpellBookItems > MAX_LINE_ITEMS then last = line.itemIndexOffset + MAX_LINE_ITEMS end
      for slot = line.itemIndexOffset + 1, last do
        AddSpell(byID, CallAPI("C_SpellBook", "GetSpellBookItemInfo", slot, bank), spellType)
      end
    end
  end
  return Finish(byID, "spell", TakenSet(slices))
end

--- The rows for a picker tab ("items" or "spells").
function RingPicker.Rows(tab, slices)
  if tab == "spells" then return RingPicker.Spells(slices) end
  return RingPicker.Items(slices)
end
