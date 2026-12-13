-- Gamepad action bar slots: reads what a slot holds, and places, holds and removes ring macros and other
-- actions through the plain action API (specs 016, 033). Slot math and wording are in RingBarLayout.lua.
--
-- Rules for this file (combat and taint):
--  * Blizzard's gamepad edit frame, binding utility and mode manager are never named here: the edit
--    frame taints when an addon drives it (tests/static_spec.lua, docs/client-facts.md).
--  * Every function that changes a slot refuses in combat and on a slot the client rejects before any
--    cursor or action call, and leaves the cursor empty.
--  * An action that comes off a slot is returned as a held thing, put back, or named in the refusal.
--  * UIErrorsFrame is only called with AddExternalErrorMessage, else AddMessage (spec 032): no hooks,
--    no field writes, no other methods. This file is the only one that names it.
--  * Client APIs are looked up at call time and called under pcall where they can raise. A secret value
--    is never compared or joined: it counts as unknown.
local _, ns = ...

local type, pcall, string_sub = type, pcall, string.sub

local RingBarActions = {}
ns.RingBarActions = RingBarActions

local Layout = ns.RingBarLayout

RingBarActions.UNAVAILABLE_TEXT = "The gamepad action bar isn't available."
-- Placeholder for a slot whose action name is uncached, secret or of a type without a name lookup.
RingBarActions.UNKNOWN_FALLBACK = "Unknown"
RingBarActions.COMBAT_FALLBACK = "You can't do that while in combat."
RingBarActions.NOT_RING_MACRO_TEXT = "That macro isn't a Sofabound ring macro."
RingBarActions.REMOVE_FAILED_TEXT = "Couldn't remove that ring from the slot."
RingBarActions.NOT_A_RING_SLOT_TEXT = "That slot doesn't hold a ring."
RingBarActions.CANT_MOVE_TEXT = "That action can't be moved. Nothing changed."
RingBarActions.CANT_UNBIND_FALLBACK = "That action can't be unbound."

local function IsSecret(value)
  local check = issecretvalue
  return type(check) == "function" and check(value) == true
end

-- A plain (non-secret) value of the given Lua type, else nil.
local function Plain(value, kind)
  if IsSecret(value) or type(value) ~= kind then return nil end
  return value
end

local function Fn(f) return type(f) == "function" and f or nil end

local function GamepadUI()
  local gui = C_GamepadUI
  if type(gui) ~= "table" then return nil end
  if not Fn(gui.GetFirstGamepadActionStorageSlotIndex) or not Fn(gui.IsValidGamepadActionStorageSlotIndex) then
    return nil
  end
  return gui
end

local function Consts()
  local c = Constants
  return Layout.Constants(type(c) == "table" and c.GamepadActionBarConstants or nil)
end

--- True when the client has everything Place and Remove need.
function RingBarActions.Available()
  return GamepadUI() ~= nil and Fn(PlaceAction) ~= nil and Fn(PickupAction) ~= nil and Fn(ClearCursor) ~= nil
    and Fn(GetActionInfo) ~= nil
end

local function FirstSlot(gui)
  local ok, first = pcall(gui.GetFirstGamepadActionStorageSlotIndex)
  if not ok then return nil end
  return Plain(first, "number")
end

local function IsValidSlot(slot)
  local gui = GamepadUI()
  if not gui then return false end
  local ok, valid = pcall(gui.IsValidGamepadActionStorageSlotIndex, slot)
  return ok and not IsSecret(valid) and valid == true
end

-- The first slot number of Blizzard's possess (pet) bar, or nil when it can't be read.
local function FirstPetSlot(gui)
  local get = Fn(gui.GetFirstGamepadPetActionStorageSlotIndex)
  if not get then return nil end
  local ok, first = pcall(get)
  return ok and Plain(first, "number") or nil
end

--- The storage slot for a standard page and page-unit slot ID, or nil (reserved ID, bad input, no
--  C_GamepadUI or no first slot from the client).
function RingBarActions.StorageSlot(page, id)
  if not Layout.IsBindableID(id) then return nil end
  local gui = GamepadUI()
  if not gui then return nil end
  local first = FirstSlot(gui)
  if not first then return nil end
  return Layout.StorageSlot(page, id, first, Consts())
end

--- Bindable ID, a storage slot, and the client accepts that storage slot.
function RingBarActions.IsPlaceable(page, id)
  if not Layout.IsBindableID(id) then return false end
  local gui = GamepadUI()
  if not gui then return false end
  return Layout.IsPlaceable(page, id, FirstSlot(gui), IsValidSlot, Consts())
end

-- The storage slot when (page, id) is placeable, else nil.
local function PlaceableSlot(page, id)
  if not RingBarActions.IsPlaceable(page, id) then return nil end
  return RingBarActions.StorageSlot(page, id)
end

---------------------------------------------------------------------------------------------------
-- Reading slots

-- "SB Ring " from RingData.Names, so the prefix is never typed here.
local function MacroPrefix()
  local probe = ns.RingData.DEFAULT_ID
  local name = ns.RingData.Names(probe).macro
  return string_sub(name, 1, #name - #probe)
end

--- The ring ID when `name` is a Sofabound ring macro name (`SB Ring <ID>` with a valid ring ID),
--  else nil. Never raises; a secret or non-string name is nil.
function RingBarActions.RingIDFromMacroName(name)
  name = Plain(name, "string")
  if not name then return nil end
  local prefix = MacroPrefix()
  if string_sub(name, 1, #prefix) ~= prefix then return nil end
  local id = string_sub(name, #prefix + 1)
  if not ns.RingData.IsValidID(id) then return nil end
  return id
end

-- The macro's name and body, each nil when it can't be read.
local function MacroNameAndBody(index)
  local getMacro = Fn(GetMacroInfo)
  if not getMacro or Plain(index, "number") == nil then return nil end
  local ok, name, _, body = pcall(getMacro, index)
  if not ok then return nil end
  return Plain(name, "string"), Plain(body, "string")
end

local function MacroName(index) return (MacroNameAndBody(index)) end

local function SpellName(spellID)
  local spell = C_Spell
  if type(spell) ~= "table" or not Fn(spell.GetSpellName) then return nil end
  local ok, name = pcall(spell.GetSpellName, spellID)
  return ok and Plain(name, "string") or nil
end

local function ItemName(itemID)
  local item = C_Item
  if type(item) ~= "table" or not Fn(item.GetItemNameByID) then return nil end
  local ok, name = pcall(item.GetItemNameByID, itemID)
  return ok and Plain(name, "string") or nil
end

-- C_ActionBar.GetActionText(slot): a macro slot's macro name (ActionButton.lua shows it as the
-- button's name text). A plain non-empty string, else nil.
local function ActionText(slot)
  local bar = C_ActionBar
  local getText = type(bar) == "table" and Fn(bar.GetActionText) or nil
  if not getText then return nil end
  local ok, text = pcall(getText, slot)
  text = ok and Plain(text, "string") or nil
  if text == "" then return nil end
  return text
end

--- What GetActionInfo says about a storage slot, or nil when empty or the call raised:
--  `{ actionType, actionID, subType, secret, macroIndex, macroName }`. `secret` marks an occupied slot
--  whose info is secret (nothing else is set). For a macro the second value is the macro index only
--  when subType is nil or "": with subType "spell" (or "item") it is the spell (item) the macro shows
--  right now (Blizzard_ActionBar/Mainline/AssistedCombatManager.lua, Shared/ActionButton.lua), so
--  `macroIndex` is nil then. `macroName` comes from GetActionText, else (index trusted) GetMacroInfo.
local function ReadSlot(slot)
  local getInfo = Fn(GetActionInfo)
  if not getInfo then return nil end
  local ok, actionType, actionID, subType = pcall(getInfo, slot)
  if not ok then return nil end
  if IsSecret(actionType) or IsSecret(actionID) or IsSecret(subType) then return { secret = true } end
  if type(actionType) ~= "string" then return nil end
  local read = { actionType = actionType, actionID = Plain(actionID, "number") or Plain(actionID, "string"),
    subType = Plain(subType, "string") }
  if actionType == "macro" then
    if (read.subType == nil or read.subType == "") and type(read.actionID) == "number" and read.actionID > 0 then
      read.macroIndex = read.actionID
    end
    read.macroName = ActionText(slot) or (read.macroIndex and MacroName(read.macroIndex)) or nil
  end
  return read
end

local function IsSlotNumber(slot)
  slot = Plain(slot, "number")
  return slot ~= nil and slot > 0 and slot % 1 == 0 -- infinity and NaN fail the last test
end

--- True when the storage slot `actionSlot` holds the macro of the ring `ringID`, known by its name
--  (see ReadSlot) and compared exactly. False for another macro or action, an unreadable or secret
--  slot or name, or a slot that isn't a plain positive integer (nothing is read then). Reads only, so
--  it works in combat. The flyout uses it to find the tapped button (spec 023, RingFlyoutButton.lua).
function RingBarActions.HoldsRing(actionSlot, ringID)
  ringID = Plain(ringID, "string")
  if not ringID or not IsSlotNumber(actionSlot) then return false end
  local read = ReadSlot(actionSlot)
  if not read or read.secret or read.actionType ~= "macro" then return false end
  return RingBarActions.RingIDFromMacroName(read.macroName) == ringID
end

-- A plain non-empty string, else nil.
local function PlainName(name)
  name = Plain(name, "string")
  if name == "" then return nil end
  return name
end

local function Member(space, key)
  return type(space) == "table" and Fn(space[key]) or nil
end

-- The first return of `f(arg)` as a name (nil when `f` is missing, raises or answers no plain name).
local function CallName(f, arg)
  if not f then return nil end
  local ok, name = pcall(f, arg)
  return ok and PlainName(name) or nil
end

-- `f(arg)` answers a table: its first plain name among the given fields.
local function CallInfoName(f, arg, field, otherField)
  if not f then return nil end
  local ok, info = pcall(f, arg)
  info = ok and Plain(info, "table") or nil
  if not info then return nil end
  return PlainName(info[field]) or (otherField and PlainName(info[otherField])) or nil
end

-- Blizzard's action bars call the global GetFlyoutInfo(flyoutID) -> name, description, numSlots,
-- isKnown (Shared/SpellFlyout.lua, Blizzard_GamepadActionBars/ActionBarButton.lua);
-- C_Flyout.GetFlyoutInfo(flyoutID) -> FlyoutInfo { name, ... } (FlyoutDocumentation.lua) is the fallback.
local function FlyoutName(flyoutID)
  return CallName(Fn(GetFlyoutInfo), flyoutID) or CallInfoName(Member(C_Flyout, "GetFlyoutInfo"), flyoutID, "name")
end

-- C_MountJournal.GetMountInfoByID(mountID) -> name, ... (MountJournalDocumentation.lua).
local function MountName(mountID)
  return CallName(Member(C_MountJournal, "GetMountInfoByID"), mountID)
end

-- A summonpet slot's ID is the pet's GUID. C_PetJournal.GetPetInfoByPetID(guid) -> speciesID, customName,
-- ..., name (8th) as Blizzard's pet journal reads it; GetPetInfoTableByPetID (PetJournalInfoDocumentation.lua,
-- customName / name fields) is the fallback. The pet's custom name wins, like the journal shows it.
local function PetName(petGUID)
  local get = Member(C_PetJournal, "GetPetInfoByPetID")
  if get then
    local ok, _, customName, _, _, _, _, _, name = pcall(get, petGUID)
    local found = ok and (PlainName(customName) or PlainName(name)) or nil
    if found then return found end
  end
  return CallInfoName(Member(C_PetJournal, "GetPetInfoTableByPetID"), petGUID, "customName", "name")
end

-- The "clear transmog" spell an outfit slot with ID 0 casts
-- (Constants.TransmogOutfitDataConsts.CLEAR_TRANSMOG_OUTFIT_MANUAL_SPELL_ID, TransmogOutfitConstantsDocumentation.lua).
local function ClearTransmogSpellID()
  local c = Constants
  local consts = type(c) == "table" and c.TransmogOutfitDataConsts or nil
  return type(consts) == "table" and Plain(consts.CLEAR_TRANSMOG_OUTFIT_MANUAL_SPELL_ID, "number") or nil
end

-- C_TransmogOutfitInfo.GetOutfitInfo(outfitID) -> TransmogOutfitEntryInfo { name, ... }
-- (TransmogOutfitInfoDocumentation.lua; ActionButton.lua passes an outfit slot's ID as the outfitID).
-- Outfit ID 0 is the clear transmog action, named by its spell (Blizzard's gamepad edit frame shows it
-- that way, ActionBarEditFrame.lua DisplayOutfitAction).
local function OutfitName(outfitID)
  if outfitID == 0 then
    local spellID = ClearTransmogSpellID()
    return spellID and SpellName(spellID) or nil
  end
  return CallInfoName(Member(C_TransmogOutfitInfo, "GetOutfitInfo"), outfitID, "name")
end

-- An equipment set slot's ID is the set's name (Blizzard_GamepadActionBars/ActionBarEditFrame.lua reads
-- it as equipmentSetName; SecureTemplates.lua's equipmentset action takes a set name). A numeric ID is
-- looked up with C_EquipmentSet.GetEquipmentSetInfo(equipmentSetID) -> name, ...
-- (EquipmentManagerDocumentation.lua) as a fallback.
local function EquipmentSetName(setID)
  if type(setID) == "string" then return PlainName(setID) end
  if type(setID) ~= "number" then return nil end
  return CallName(Member(C_EquipmentSet, "GetEquipmentSetInfo"), setID)
end

local NAME_BY_TYPE = { spell = SpellName, item = ItemName, flyout = FlyoutName, summonmount = MountName,
  summonpet = PetName, outfit = OutfitName, equipmentset = EquipmentSetName }

-- The action's name, or nil when it isn't known.
local function KnownName(read)
  if read.actionType == "macro" then return PlainName(read.macroName) end
  local lookup = NAME_BY_TYPE[read.actionType]
  return lookup and read.actionID ~= nil and PlainName(lookup(read.actionID)) or nil
end

local function UnknownName()
  return Layout.Text(_G, "UNKNOWN", RingBarActions.UNKNOWN_FALLBACK)
end

local function ActionName(read) return KnownName(read) or UnknownName() end

-- True when the read slot holds the macro `macroName` (index `macroIndex`): by name, and by index too
-- when the slot's index can be trusted (see ReadSlot).
local function IsMacro(read, macroIndex, macroName)
  if not read or read.actionType ~= "macro" or type(macroName) ~= "string" then return false end
  if read.macroName ~= macroName then return false end
  return read.macroIndex == nil or read.macroIndex == macroIndex
end

-- C_ActionBar.GetActionTexture: the plain global is only a deprecation fallback on 12.x clients
-- (Blizzard_DeprecatedActionBar, behind a CVar); Blizzard's own action buttons call the C_ form.
local function Texture(slot)
  local bar = C_ActionBar
  local getTexture = type(bar) == "table" and Fn(bar.GetActionTexture) or nil
  if not getTexture then return nil end
  local ok, icon = pcall(getTexture, slot)
  if not ok then return nil end
  return icon -- may be secret: only ever passed on to a texture widget
end

local function LockedInfo(id)
  local info = Layout.Describe(id)
  return { locked = true, lockedName = Layout.LockedName(id, _G), button = info.buttonText }
end

--- What a slot holds. A locked slot: `{ locked = true, lockedName, button }` (nothing is read). A
--  placeable one: `{ empty, actionType, actionID, subType, macroIndex, icon, name, isThisRing, ringID,
--  storageSlot }`; `name` is nil when empty, a placeholder when uncached or secret. Macros are known
--  by name (see ReadSlot): `ringID` is set for a Sofabound ring macro name; `isThisRing` when the
--  name is the one of the macro at `ringMacroIndex` (and the slot's index matches, when trusted).
--  nil for an ID outside 1-32.
function RingBarActions.SlotInfo(page, id, ringMacroIndex)
  if not Layout.Describe(id) then return nil end
  local slot = PlaceableSlot(page, id)
  if not slot then return LockedInfo(id) end
  local read = ReadSlot(slot)
  local out = { storageSlot = slot, empty = read == nil, isThisRing = false }
  out.icon = Texture(slot)
  if out.empty then return out end
  if read.secret then
    out.name = ActionName({})
    return out
  end
  out.actionType, out.actionID, out.subType, out.macroIndex = read.actionType, read.actionID, read.subType,
    read.macroIndex
  out.name = ActionName(read)
  if read.actionType == "macro" then
    out.ringID = RingBarActions.RingIDFromMacroName(read.macroName)
    if out.ringID and type(ringMacroIndex) == "number" then
      out.isThisRing = IsMacro(read, ringMacroIndex, MacroName(ringMacroIndex))
    end
  end
  return out
end

--- The first standard page holding the macro at `macroIndex` (a ring macro), else 1.
function RingBarActions.FirstPageWithRing(macroIndex)
  if type(macroIndex) ~= "number" then return 1 end
  return Layout.FirstPageWith(Consts().standardPages, function(page, id)
    local info = RingBarActions.SlotInfo(page, id, macroIndex)
    return info ~= nil and info.isThisRing == true
  end)
end

---------------------------------------------------------------------------------------------------
-- Changing slots

local function CombatText() return Layout.Text(_G, "ERR_NOT_IN_COMBAT", RingBarActions.COMBAT_FALLBACK) end

local function InCombat()
  local check = InCombatLockdown
  return type(check) == "function" and check() and true or false
end

-- Refusal text for a slot that isn't placeable: Blizzard's locked line for a reserved ID, else the
-- invalid slot text.
local function LockedRefusal(id)
  if Layout.IsBindableID(id) then return Layout.InvalidSlotText(_G) end
  return Layout.LockedText(id, _G) or Layout.InvalidSlotText(_G)
end

local function DropCursor()
  local clear = Fn(ClearCursor)
  if clear then pcall(clear) end
end

local function HoldsMacro(slot, macroIndex, macroName)
  return IsMacro(ReadSlot(slot), macroIndex, macroName)
end

--- Places the ring macro at `macroIndex` on (page, id). Returns `true` or `false, text` (the text
--  says why: combat, unavailable, locked slot, not a ring macro, or the failure line). Prints nothing.
function RingBarActions.Place(macroIndex, page, id)
  if InCombat() then return false, CombatText() end
  if not RingBarActions.Available() or not Fn(PickupMacro) then return false, RingBarActions.UNAVAILABLE_TEXT end
  if not Layout.IsBindableID(id) then return false, LockedRefusal(id) end
  if type(macroIndex) ~= "number" then return false, RingBarActions.NOT_RING_MACRO_TEXT end
  local macroName = MacroName(macroIndex)
  local ringID = RingBarActions.RingIDFromMacroName(macroName)
  if not ringID then return false, RingBarActions.NOT_RING_MACRO_TEXT end
  local slot = PlaceableSlot(page, id)
  if not slot then return false, LockedRefusal(id) end
  local ok = pcall(function()
    ClearCursor()
    PickupMacro(macroIndex)
    PlaceAction(slot)
    ClearCursor()
  end)
  if ok and HoldsMacro(slot, macroIndex, macroName) then return true end
  DropCursor()
  return false, Layout.FailureText(ringID, _G)
end

--- Removes a Sofabound ring macro from (page, id). Returns `true, ringID` on success, else
--  `false, ringID or nil, text` (combat, unavailable, locked, not a ring slot, or it stayed).
function RingBarActions.Remove(page, id)
  if InCombat() then return false, nil, CombatText() end
  if not RingBarActions.Available() then return false, nil, RingBarActions.UNAVAILABLE_TEXT end
  if not Layout.IsBindableID(id) then return false, nil, LockedRefusal(id) end
  local info = RingBarActions.SlotInfo(page, id)
  if not info or info.locked then return false, nil, LockedRefusal(id) end
  if not info.ringID then return false, nil, RingBarActions.NOT_A_RING_SLOT_TEXT end
  local slot = info.storageSlot
  local ok = pcall(function()
    ClearCursor()
    PickupAction(slot)
    ClearCursor()
  end)
  if ok and not HoldsMacro(slot, info.macroIndex, info.name) then return true, info.ringID end
  DropCursor()
  return false, info.ringID, RingBarActions.REMOVE_FAILED_TEXT
end

---------------------------------------------------------------------------------------------------
-- Holding and moving actions (spec 033)
--
-- A held thing is plain values: { kind, arg, id, name, icon, ringID, body }. `kind` is the cursor type,
-- `arg` what picks it up again, `id` what the cursor must then show, `body` a macro's text. `name` is raw:
-- escape it before showing it (Layout.EscapeName). Blizzard's own table of types is in
-- ActionBarEditFrame.lua:871-925.

-- Where each type's `arg` and `id` are in GetCursorInfo's returns. Any other type can't be held.
local ARG_AT = { spell = 4, item = 2, macro = 2, petaction = 3, flyout = 4, equipmentset = 2 }
local ID_AT = { petaction = 2, flyout = 2, equipmentset = 2 }
-- The spell book bank that `arg` is a slot of.
local BANKS = { petaction = "Pet", flyout = "Player" }
-- Not tried in game (spec 033 P14), so TakeOff tries the re-pick while the action is safe on its slot.
local TRY_FIRST = { petaction = true, flyout = true, equipmentset = true }
-- Hunter aspects: Blizzard's bar doesn't let it be unbound (ActionBindingUtil.lua:300-304).
local ASPECTS_FLYOUT = 253

-- Stands in for a secret: it fails every type check, and two of them compare as equal.
local SECRET = {}
local function Guard(value)
  if IsSecret(value) then return SECRET end
  return value
end

-- GetCursorInfo's first four returns, all nil for an empty or unreadable cursor.
local function CursorInfo()
  local get = Fn(GetCursorInfo)
  if not get then return {} end
  local ok, kind, second, third, fourth = pcall(get)
  if not ok then return {} end
  return { Guard(kind), Guard(second), Guard(third), Guard(fourth) }
end

local function SameCursor(a, b)
  return a[1] == b[1] and a[2] == b[2] and a[3] == b[3] and a[4] == b[4]
end

-- True or false, or nil when the slot can't be read.
local function IsFilled(slot)
  local getInfo = Fn(GetActionInfo)
  if not getInfo then return nil end
  local ok, actionType = pcall(getInfo, slot)
  if not ok then return nil end
  return IsSecret(actionType) or actionType ~= nil
end

-- True when `slot` is a gamepad action slot the client accepts. The possess bar's buttons have pet slot
-- numbers (PossessBar.lua:56-59), which PickupAction would take for other action slots, and nothing shows
-- that the client's check rejects them. So they and the keyboard bars' slots are refused here too.
local function CanChange(slot)
  if not IsSlotNumber(slot) or not IsValidSlot(slot) then return false end
  local gui = GamepadUI()
  local first, pet = FirstSlot(gui), FirstPetSlot(gui)
  if not IsSlotNumber(first) or not IsSlotNumber(pet) then return false end
  return slot >= first and (slot < pet or slot >= pet + Consts().slotsPerBar)
end

-- Why `slot` can't be changed now, or nil.
local function ChangeRefusal(slot)
  if InCombat() then return CombatText() end
  if not RingBarActions.Available() or not Fn(GetCursorInfo) then return RingBarActions.UNAVAILABLE_TEXT end
  if not CanChange(slot) then return LockedRefusal(nil) end
  return nil
end

local function PlainIcon(icon) return Plain(icon, "number") or Plain(icon, "string") end

local function MacroLimit(name, fallback)
  local consts = type(Constants) == "table" and Constants.MacroConsts or nil
  local value = type(consts) == "table" and consts[name] or nil
  return IsSlotNumber(value) and value or fallback
end

local function IsHeldMacro(thing, index)
  local name, body = MacroNameAndBody(index)
  return name == thing.name and body == thing.body
end

-- The macro's index now. Macros are sorted by name, so it moves when another is made or deleted, and names
-- can repeat, so the body must match too. nil when it's gone or can't be told from another.
local function MacroIndex(thing)
  if IsHeldMacro(thing, thing.arg) then return thing.arg end
  local account = MacroLimit("MAX_ACCOUNT_MACROS", ns.Rings.MACRO_FALLBACK_MAX)
  local first, last = 1, account
  if thing.arg > account then
    first, last = account + 1, account + MacroLimit("MAX_CHARACTER_MACROS", ns.Rings.MACRO_CHAR_FALLBACK_MAX)
  end
  local found
  for index = first, last do
    if IsHeldMacro(thing, index) then
      if found then return nil end
      found = index
    end
  end
  return found
end

local function Bank(kind)
  local banks = type(Enum) == "table" and Enum.SpellBookSpellBank or nil
  return type(banks) == "table" and Plain(banks[BANKS[kind]], "number") or nil
end

local function EquipmentSetID(name)
  local getID = Member(C_EquipmentSet, "GetEquipmentSetID")
  if not getID then return nil end
  local ok, setID = pcall(getID, name)
  return ok and Plain(setID, "number") or nil
end

-- Calls a pickup function. A missing function or argument counts as a failure.
local function PickUp(pick, ...)
  if not pick or (...) == nil then return false end
  return (pcall(pick, ...))
end

local function RepickMacro(thing)
  return PickUp(Fn(PickupMacro), MacroIndex(thing))
end

local function RepickFromBook(thing)
  local bank = Bank(thing.kind)
  if not bank then return false end
  return PickUp(Member(C_SpellBook, "PickupSpellBookItem"), thing.arg, bank)
end

local REPICK = {
  spell = function(thing) return PickUp(Member(C_Spell, "PickupSpell"), thing.arg) end,
  item = function(thing) return PickUp(Member(C_Item, "PickupItem"), thing.arg) end,
  macro = RepickMacro,
  petaction = RepickFromBook,
  flyout = RepickFromBook,
  equipmentset = function(thing)
    return PickUp(Member(C_EquipmentSet, "PickupEquipmentSet"), EquipmentSetID(thing.arg))
  end,
}

-- Puts a held thing on the (empty) cursor. True only when the cursor then has it: a spell book slot can
-- hold something else by now. Otherwise the cursor is cleared.
local function Repick(thing)
  if REPICK[thing.kind](thing) then
    local info = CursorInfo()
    if info[1] == thing.kind and (thing.id == nil or info[2] == thing.id) then return true end
  end
  DropCursor()
  return false
end

-- The name and icon Blizzard's edit frame shows for the types the slot itself may not name
-- (ActionBarEditFrame.lua:219-254).
local function SourceNameAndIcon(thing)
  if thing.kind == "equipmentset" then
    local get, setID = Member(C_EquipmentSet, "GetEquipmentSetInfo"), EquipmentSetID(thing.arg)
    if not get or not setID then return nil end
    local ok, name, icon = pcall(get, setID)
    if not ok then return nil end
    return PlainName(name), PlainIcon(icon)
  end
  local get, bank = Member(C_SpellBook, "GetSpellBookItemInfo"), BANKS[thing.kind] and Bank(thing.kind)
  if not get or not bank then return nil end
  local ok, info = pcall(get, thing.arg, bank)
  info = ok and Plain(info, "table") or nil
  if not info then return nil end
  return PlainName(info.name), PlainIcon(info.iconID)
end

-- The held thing for what's on the cursor, or nil when it couldn't be picked up again. `read` and `icon`
-- are the slot's, from before the pick-up.
local function ThingFromCursor(info, read, icon)
  local kind = Plain(info[1], "string")
  if not kind or not ARG_AT[kind] then return nil end
  local thing = { kind = kind, arg = info[ARG_AT[kind]], id = ID_AT[kind] and info[ID_AT[kind]] }
  if kind == "equipmentset" then
    if not PlainName(thing.arg) then return nil end
  elseif not IsSlotNumber(thing.arg) or (ID_AT[kind] and not Plain(thing.id, "number")) then
    return nil -- a pet action the pet doesn't know has slot 0
  end
  if kind == "macro" then
    local name, body = MacroNameAndBody(thing.arg)
    thing.name, thing.body, thing.icon = PlainName(read.macroName) or PlainName(name), body, icon
    if not thing.name or not body or not MacroIndex(thing) then return nil end
    thing.ringID = RingBarActions.RingIDFromMacroName(thing.name)
    return thing
  end
  local name, sourceIcon = SourceNameAndIcon(thing)
  local slotName = KnownName(read)
  -- A pet action's slot reads as a spell, but its ID may not be a spell's.
  if kind == "petaction" then thing.name = name or slotName else thing.name = slotName or name end
  thing.name, thing.icon = thing.name or UnknownName(), icon or sourceIcon
  return thing
end

--- The held thing for the ring macro at `macroIndex`, or nil when that isn't a ring's macro or can't be read.
function RingBarActions.RingThing(macroIndex)
  local name, body = MacroNameAndBody(macroIndex)
  local ringID = RingBarActions.RingIDFromMacroName(name)
  if not ringID or not body then return nil end
  local ok, _, icon = pcall(GetMacroInfo, macroIndex)
  return { kind = "macro", arg = macroIndex, name = name, body = body, icon = ok and PlainIcon(icon) or nil,
    ringID = ringID }
end

--- The storage slot of a press on button `index` (1-8), or nil and the refusal's text when it's locked.
--  Blizzard's active bar decides. The held triggers and the page are only used when it can't be read.
function RingBarActions.ResolvePress(index, left, right)
  local reader, id = ns.RingBarReader, Layout.IDFromTriggers(index, left, right)
  local slot = reader.ActiveSlot(index) or RingBarActions.StorageSlot(reader.Page(), id)
  if CanChange(slot) then return slot end
  return nil, LockedRefusal(id)
end

--- What's on a storage slot, to show: `{ name, icon, ringID }`, or nil when it's empty. A slot that
--  can't be read counts as filled, so nothing is placed over it unnoticed. The name is raw: the caller
--  must escape it (Layout.EscapeName) before showing it.
function RingBarActions.ThingAt(slot)
  if IsFilled(slot) == false then return nil end
  local read = ReadSlot(slot) or {}
  return { name = ActionName(read), icon = PlainIcon(Texture(slot)),
    ringID = RingBarActions.RingIDFromMacroName(read.macroName) }
end

-- Puts the cursor's action on its old slot again. True when the slot then holds something.
local function PutBack(slot)
  pcall(PlaceAction, slot)
  DropCursor()
  return IsFilled(slot) == true
end

--- Takes the action off a storage slot and returns it as a held thing, with the cursor empty. nil and a
--  text when it can't be held: the slot is as it was, or the text names the action.
function RingBarActions.TakeOff(slot)
  local refusal = ChangeRefusal(slot)
  if refusal then return nil, refusal end
  local read, icon = ReadSlot(slot) or {}, PlainIcon(Texture(slot))
  if IsFilled(slot) == false then return nil, RingBarActions.CANT_MOVE_TEXT end
  DropCursor()
  pcall(PickupAction, slot)
  local thing = ThingFromCursor(CursorInfo(), read, icon)
  if thing and not TRY_FIRST[thing.kind] then
    DropCursor()
    return thing
  end
  if not PutBack(slot) then return nil, Layout.NotPutBackText({ thing and thing.name or ActionName(read) }) end
  if not thing or not Repick(thing) then return nil, RingBarActions.CANT_MOVE_TEXT end
  DropCursor()
  pcall(PickupAction, slot)
  DropCursor()
  return thing
end

local function PlaceFailure(thing)
  if thing.ringID then return Layout.FailureText(thing.ringID, _G) end
  return Layout.ActionFailureText(thing.name, _G)
end

--- Puts a held thing on a storage slot and empties the cursor; what was on the slot is dropped. Returns
--  true, or false, why and a text. `why` is "gone" when the thing can't be picked up any more (the slot
--  is unchanged), else "failed".
function RingBarActions.PutOn(thing, slot)
  local refusal = ChangeRefusal(slot)
  if refusal then return false, "failed", refusal end
  DropCursor()
  if not Repick(thing) then return false, "gone", PlaceFailure(thing) end
  local before = CursorInfo()
  local ok = pcall(PlaceAction, slot)
  -- The same thing still on the cursor means nothing was placed, as Blizzard checks it
  -- (ActionBindingUtil.lua:161-175). On a filled slot, IsFilled alone wouldn't notice.
  local placed = ok and not SameCursor(before, CursorInfo())
  DropCursor()
  if placed and IsFilled(slot) then return true end
  return false, "failed", PlaceFailure(thing)
end

--- Drops what's on a storage slot. Returns true when it's empty, else false and a text.
function RingBarActions.Empty(slot)
  local refusal = ChangeRefusal(slot)
  if refusal then return false, refusal end
  DropCursor()
  pcall(PickupAction, slot)
  DropCursor()
  if IsFilled(slot) == false then return true end
  return false, RingBarActions.REMOVE_FAILED_TEXT
end

--- The text for a held thing Blizzard doesn't let the player unbind (ActionBindingUtil.lua:290-308), or nil.
function RingBarActions.UnbindRefusal(thing)
  local refused = thing.kind == "flyout" and thing.id == ASPECTS_FLYOUT
  if thing.kind == "petaction" and Fn(PetHasActionBar) then
    local ok, shown = pcall(PetHasActionBar)
    refused = ok and not IsSecret(shown) and shown and true or false
  end
  if not refused then return nil end
  return Layout.Text(_G, "ERR_GAMEPAD_CANNOT_CLEAR_ACTION", RingBarActions.CANT_UNBIND_FALLBACK)
end

--- A refusal or failure the way Blizzard's UI shows one: red text in UIErrorsFrame. First through
--  AddExternalErrorMessage, Blizzard's own path for UI-side errors (red, and a repeat of the same text
--  flashes the existing line instead of stacking a copy; spec 032), else red AddMessage (spec 016),
--  else a chat line. Each call is guarded; an error falls through to the next. A non-string does nothing.
function RingBarActions.ShowError(text)
  if type(text) ~= "string" then return end
  local frame, color = UIErrorsFrame, RED_FONT_COLOR
  if type(frame) == "table" then
    if Fn(frame.AddExternalErrorMessage) then
      local ok = pcall(function() frame:AddExternalErrorMessage(text) end)
      if ok then return end
    end
    if Fn(frame.AddMessage) and type(color) == "table" and Fn(color.GetRGB) then
      local ok = pcall(function() frame:AddMessage(text, color:GetRGB()) end)
      if ok then return end
    end
  end
  ns.Print(text)
end
