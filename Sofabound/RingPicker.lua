-- The lists behind the ring editor's "Add slice" picker (spec 011 T8): usable bag items and the
-- player's active spells. No frames here; RingEditor.lua draws the rows.
--
-- Row: { kind = "item" | "spell", id, name (spells: with the rank, "Fireball (Rank 3)"), baseName
-- and rank (spells: plain name and rank number or nil, for sorting), icon, count (items only), loading (placeholder for
-- an item whose data isn't cached yet), disabled (already in the ring: same kind and id) }.
--
-- Spec 015 adds four lists, all read only (no setters, no Toy Box refilter, nothing that loads an addon, so
-- the Collections addon is never loaded): Professions (the non-passive spells of each profession's
-- book items, saved as kind "spell", in profession order then book order), Mounts (collected, not
-- hidden; kind "mount", id = mountID), Pets (one row per owned, summonable species; kind "pet",
-- id = speciesID) and Toys (owned toys in the Toy Box's current filtered list; kind "toy",
-- id = itemID). Note(tab) is the text a tab shows under its list: a warning when the list is incomplete
-- on purpose (the Toys tab while the Toy Box filters hide owned toys), and always on Gear (spec 031) and
-- Macros (spec 042).
--
-- Spec 030 adds Emotes (kind "emote", id = the token string): one row per token of Blizzard's
-- EmoteList and TextEmoteSpeechList, which it reads only through ns.RingEmotes (looked up at call time;
-- missing gives an empty list), each with RingEmotes.ICON and its display name, sorted by name.
--
-- Spec 031 adds Gear (kind "item"): the items the player wears plus bag items that count as gear
-- (RingData.IsGearEquipLoc, rule 2), each with a use effect, one row per item ID. count = stacks in
-- bags + 1 for each worn slot holding it. Items no longer lists gear; saved slices aren't touched.
--
-- Rules:
--  * Every Blizzard API is looked up at call time and called under pcall; a missing one gives an
--    empty list, never an error.
--  * Items: bags 0..NUM_BAG_SLOTS (C_Container.GetContainerItemInfo), one row per item ID with
--    the stack counts added up. Gear (RingData.IsGearEquipLoc on the item's equip location) is left
--    out, before any name lookup, so it gets no load request here.
--    An item is usable when C_Item.GetItemSpell(id) returns a spell (it has a
--    use effect; "usable right now" would hide a potion on cooldown) and it isn't a key
--    (Rings.IsKeyItem, 032 F2: keys carry a hidden use spell; rings refuse them). An item whose name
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
local math_floor, select = math.floor, select
local _G = _G
-- Enum, NUM_BAG_SLOTS, issecretvalue and the C_ tables are read at call time.

local RingPicker = {}
ns.RingPicker = RingPicker

-- The export's values (SpellBookConstantsDocumentation.lua), used when Enum lacks the names.
local FALLBACK_BANK_PLAYER = 0
local FALLBACK_TYPE_SPELL = 1
local MAX_BAG_FALLBACK = 4
local MAX_LINE_ITEMS = 2000 -- sanity cap on one skill line's item count

RingPicker.TABS = { "items", "gear", "spells", "professions", "mounts", "pets", "toys", "emotes", "macros" }
RingPicker.TOY_FILTER_NOTE = "Some toys are hidden by your Toy Box filters (Collections > Toys)."
local MAX_TOYS = 5000 -- sanity cap on the filtered toy list
local MAX_MOUNTS = 5000
local MAX_PETS = 5000
local MAX_PROFESSIONS = 5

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

-- Whether a loaded item is a key (032 F2: keys carry a hidden use spell), through the rings' own rule
-- (Rings.IsKeyItem) so the picker and drops agree; false when Rings isn't there.
local function IsKey(id)
  local rings = ns.Rings
  local isKey = type(rings) == "table" and rings.IsKeyItem
  return type(isKey) == "function" and isKey(id) == true
end

-- Adds one bag stack. `skip[id]` remembers items without a use effect (or keys) so they're looked up
-- once.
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
  elseif CallAPI("C_Item", "GetItemSpell", id) == nil or IsKey(id) then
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

-- Whether an item is gear (spec 031 rule 2), from the 4th return of GetItemInfoInstant (works uncached).
-- A missing API, no answer, a non-string or a secret counts as not gear.
local function IsGearItem(id)
  local equipLoc = select(4, CallAPI("C_Item", "GetItemInfoInstant", id))
  if not PlainString(equipLoc) then return false end
  return ns.RingData.IsGearEquipLoc(equipLoc)
end

-- Scans the bags; `keep(id)` picks which items are added.
local function ScanBags(byID, skip, keep)
  for bag = 0, BagLast() do
    local numSlots = tonumber(CallAPI("C_Container", "GetContainerNumSlots", bag)) or 0
    for slot = 1, numSlots do
      local info = CallAPI("C_Container", "GetContainerItemInfo", bag, slot)
      if type(info) == "table" then
        local id, count, icon = ItemRow(info)
        if id and keep(id) then AddItem(byID, skip, id, count, icon) end
      end
    end
  end
end

local function NotGear(id) return not IsGearItem(id) end

--- Usable bag items that aren't gear (see the header), sorted by name with placeholders last.
-- `slices` is the ring's saved slice list; rows already in it are `disabled`.
function RingPicker.Items(slices)
  local byID, skip = {}, {}
  ScanBags(byID, skip, NotGear)
  return Finish(byID, "item", TakenSet(slices))
end

-- Worn slots to read (spec 031): INVSLOT_FIRST_EQUIPPED..INVSLOT_LAST_EQUIPPED when both are plain
-- whole numbers with 0 <= first <= last <= 30, otherwise 1..19.
local function WornSlotRange()
  local first, last = _G.INVSLOT_FIRST_EQUIPPED, _G.INVSLOT_LAST_EQUIPPED
  if PlainNumber(first) and PlainNumber(last) and first == math_floor(first) and last == math_floor(last)
    and first >= 0 and first <= last and last <= 30 then
    return first, last
  end
  return 1, 19
end

local function AddWornItems(byID, skip)
  local first, last = WornSlotRange()
  for slot = first, last do
    local read = _G.GetInventoryItemID
    local id = type(read) == "function" and PassResults(pcall(read, "player", slot)) or nil
    if PlainNumber(id) and id > 0 then AddItem(byID, skip, id, 1, nil) end
  end
end

--- Gear rows (spec 031): bag gear with a use effect, then the worn slots; one row per item ID.
function RingPicker.Gear(slices)
  local byID, skip = {}, {}
  ScanBags(byID, skip, IsGearItem)
  AddWornItems(byID, skip)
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
  return byID[id]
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

---------------------------------------------------------------------------
-- Professions (spec 015)
---------------------------------------------------------------------------
local function ProfessionRows(rows, byID, index, bank, spellType)
  local info = _G.GetProfessionInfo
  if type(info) ~= "function" then return end
  local _, _, _, _, numSpells, spellOffset = PassResults(pcall(info, index))
  if not PlainNumber(numSpells) or not PlainNumber(spellOffset) then return end
  if numSpells > MAX_LINE_ITEMS then numSpells = MAX_LINE_ITEMS end
  for slot = spellOffset + 1, spellOffset + numSpells do
    local row = AddSpell(byID, CallAPI("C_SpellBook", "GetSpellBookItemInfo", slot, bank), spellType)
    if row then rows[#rows + 1] = row end
  end
end

--- The non-passive spells of the player's professions: profession order (GetProfessions return
-- order, nils skipped), then spellbook order. Saved as kind "spell". Not sorted by name.
function RingPicker.Professions(slices)
  local rows, byID = {}, {}
  local bank = EnumValue("SpellBookSpellBank", "Player", FALLBACK_BANK_PLAYER)
  local spellType = EnumValue("SpellBookItemType", "Spell", FALLBACK_TYPE_SPELL)
  local fn = _G.GetProfessions
  if type(fn) ~= "function" then return rows end
  local ok, a, b, c, d, e = pcall(fn)
  if not ok then return rows end
  local indexes = { a, b, c, d, e }
  for slot = 1, MAX_PROFESSIONS do
    local index = indexes[slot]
    if PlainNumber(index) then ProfessionRows(rows, byID, index, bank, spellType) end
  end
  local taken = TakenSet(slices)
  for _, row in ipairs(rows) do row.disabled = taken["spell:" .. row.id] == true end
  return rows
end

---------------------------------------------------------------------------
-- Mounts, pets and toys (spec 015)
---------------------------------------------------------------------------
local function Placeholder(kind, id, byID)
  byID[id] = {
    kind = kind, id = id, loading = true, name = kind .. ":" .. id,
    icon = ns.RingDisplay.QUESTION_MARK,
  }
end

--- Collected mounts the character can see (not hidden), by name. kind "mount", id = mountID.
function RingPicker.Mounts(slices)
  local byID = {}
  local ids = CallAPI("C_MountJournal", "GetMountIDs")
  if type(ids) == "table" then
    for i, id in ipairs(ids) do
      if i > MAX_MOUNTS then break end
      if PlainNumber(id) and id > 0 and not byID[id] then
        local name, _, icon, _, isCollected, hidden = ns.RingDisplay.MountInfo(id)
        -- MountInfo nil (nothing returned) or not collected: not a row. A collected mount whose
        -- name isn't plain (secret or missing) gets a placeholder.
        if isCollected and not hidden then
          if PlainString(name) then
            byID[id] = { kind = "mount", id = id, name = name,
              icon = PlainNumber(icon) and icon or ns.RingDisplay.QUESTION_MARK }
          else
            Placeholder("mount", id, byID)
          end
        end
      end
    end
  end
  return Finish(byID, "mount", TakenSet(slices))
end

-- A pet counts when it's plain, not revoked and summonable (a secret flag skips it).
local function PetCounts(guid)
  local revoked = CallAPI("C_PetJournal", "PetIsRevoked", guid)
  if IsSecret(revoked) or revoked == true then return false end
  local summonable = CallAPI("C_PetJournal", "PetIsSummonable", guid)
  return not IsSecret(summonable) and summonable == true
end

local function PetRow(byID, guid)
  local species, _, _, _, _, _, _, name, icon = CallAPI("C_PetJournal", "GetPetInfoByPetID", guid)
  if not PlainNumber(species) or species <= 0 or species % 1 ~= 0 or byID[species] then return end
  if not PetCounts(guid) then return end
  if not PlainString(name) then
    name, icon = CallAPI("C_PetJournal", "GetPetInfoBySpeciesID", species)
  end
  if not PlainString(name) then
    Placeholder("pet", species, byID)
    return
  end
  byID[species] = { kind = "pet", id = species, name = name,
    icon = PlainNumber(icon) and icon or ns.RingDisplay.QUESTION_MARK }
end

--- Owned pets that can be summoned, one row per species (species name, not the custom name).
function RingPicker.Pets(slices)
  local byID = {}
  local guids = CallAPI("C_PetJournal", "GetOwnedPetIDs")
  if type(guids) == "table" then
    for i, guid in ipairs(guids) do
      if i > MAX_PETS then break end
      if type(guid) == "string" and not IsSecret(guid) and guid ~= "" then PetRow(byID, guid) end
    end
  end
  return Finish(byID, "pet", TakenSet(slices))
end

local function HasToy(id)
  local fn = _G.PlayerHasToy
  if type(fn) ~= "function" then return false end
  local ok, has = pcall(fn, id)
  return ok and not IsSecret(has) and has == true
end

-- The owned toy IDs of the Toy Box's filtered list, in list order.
local function OwnedFilteredToys()
  local owned = {}
  local count = CallAPI("C_ToyBox", "GetNumFilteredToys")
  if not PlainNumber(count) then return owned end
  if count > MAX_TOYS then count = MAX_TOYS end
  for i = 1, count do
    local id = CallAPI("C_ToyBox", "GetToyFromIndex", i)
    if PlainNumber(id) and id > 0 and HasToy(id) then owned[#owned + 1] = id end
  end
  return owned
end

local function ToyRow(byID, id)
  local _, name, icon = CallAPI("C_ToyBox", "GetToyInfo", id)
  if not PlainString(name) then name = CallAPI("C_Item", "GetItemNameByID", id) end
  if not PlainNumber(icon) then icon = CallAPI("C_Item", "GetItemIconByID", id) end
  if not PlainString(name) then
    CallAPI("C_Item", "RequestLoadItemDataByID", id)
    Placeholder("toy", id, byID)
    return
  end
  byID[id] = { kind = "toy", id = id, name = name,
    icon = PlainNumber(icon) and icon or ns.RingDisplay.QUESTION_MARK }
end

--- Owned toys in the Toy Box's current filtered list (Sofabound never changes the filters).
function RingPicker.Toys(slices)
  local byID = {}
  for _, id in ipairs(OwnedFilteredToys()) do
    if not byID[id] then ToyRow(byID, id) end
  end
  return Finish(byID, "toy", TakenSet(slices))
end

--- True when the Toy Box filters (probably) hide owned toys from the Toys list. False when the
-- player owns no toys or neither check can be made.
function RingPicker.ToyFilterHiding()
  -- Risk (check in game): GetNumLearnedDisplayedToys may itself follow the Collected filter. Then
  -- shown = 0 and learned = 0 suppress the note even with non-default filters.
  local shown = #OwnedFilteredToys()
  local learned = CallAPI("C_ToyBox", "GetNumLearnedDisplayedToys")
  learned = PlainNumber(learned) and learned or nil
  if shown == 0 and not (learned and learned > 0) then return false end
  local default = CallAPI("C_ToyBoxInfo", "IsUsingDefaultFilters")
  if not IsSecret(default) and default == false then return true end
  return learned ~= nil and shown < learned
end

-- Gear's note (spec 031) is a permanent explainer of what the list holds and what picking an unworn item
-- does, so it always shows, unlike Toys' warning, which shows only while a filter hides toys.
RingPicker.GEAR_NOTE = "Only gear with a Use: effect is listed. Using gear you aren't wearing equips it."

-- The Macros tab's note (spec 042), by the Use Slices With setting.
RingPicker.MACRO_FLICK_NOTE =
  "Macros that open a ring aren't listed. To use a macro, flick the right stick toward it."
RingPicker.MACRO_TAP_NOTE =
  "Macros that open a ring aren't listed. To use macros, set Use Slices With to Flick or Tap."

-- Per-tab notes: tab -> function returning the note or nil.
local NOTES = {
  gear = function() return RingPicker.GEAR_NOTE end,
  macros = function()
    return ns.RingFlick.IsOptionOn() and RingPicker.MACRO_FLICK_NOTE or RingPicker.MACRO_TAP_NOTE
  end,
  toys = function()
    if RingPicker.ToyFilterHiding() then return RingPicker.TOY_FILTER_NOTE end
    return nil
  end,
}

--- The note a tab shows under its list, or nil.
function RingPicker.Note(tab)
  local check = type(tab) == "string" and NOTES[tab]
  if check then return check() end
  return nil
end

--- Emote rows (spec 030): one per token ns.RingEmotes.Tokens() gives, sorted by display name.
function RingPicker.Emotes(slices)
  local byID = {}
  local emotes = ns.RingEmotes
  local tokens = type(emotes) == "table" and type(emotes.Tokens) == "function" and emotes.Tokens()
  if type(tokens) == "table" then
    for _, token in ipairs(tokens) do
      if not byID[token] then
        byID[token] = { kind = "emote", id = token, name = emotes.DisplayName(token), icon = emotes.ICON }
      end
    end
  end
  return Finish(byID, "emote", TakenSet(slices))
end

--- Macro rows (spec 042), sorted by plain name: ties then go by ID, which puts General before Character.
function RingPicker.Macros(slices)
  local byID = {}
  local macros = ns.RingMacros
  macros.Reset() -- a macro added since the last scan is only noticed by a new one
  for _, macro in ipairs(macros.List()) do
    byID[macro.id] = { kind = "macro", id = macro.id, name = macro.displayName, baseName = macro.name,
      icon = macro.icon or ns.RingDisplay.QUESTION_MARK }
  end
  return Finish(byID, "macro", TakenSet(slices))
end

local LISTS = {
  gear = "Gear", spells = "Spells", professions = "Professions", mounts = "Mounts", pets = "Pets", toys = "Toys",
  emotes = "Emotes", macros = "Macros",
}

--- The rows for a picker tab (one of RingPicker.TABS; anything else gives the Items list).
function RingPicker.Rows(tab, slices)
  local name = type(tab) == "string" and LISTS[tab]
  if name then return RingPicker[name](slices) end
  return RingPicker.Items(slices)
end
