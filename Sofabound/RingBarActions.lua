-- Gamepad action bar slots for the ring slot picker (spec 016): reads what a slot holds, spots ring
-- macros, and places or removes a ring macro through the plain action API. The layout rules, the
-- storage slot math and every player-facing line come from RingBarLayout.lua; this file only adds
-- the client calls.
--
-- Rules for this file (combat and taint):
--  * Sofabound never names, calls or hooks Blizzard's gamepad action bar edit frame, its binding
--    utility or the gamepad mode manager (spec 011 found the edit frame taints when driven from an
--    addon; tests/static_spec.lua forbids all three names). The storage slot is Sofabound's own
--    math (RingBarLayout.StorageSlot), checked with C_GamepadUI.IsValidGamepadActionStorageSlotIndex.
--  * Place and Remove work out of combat only (PlaceAction/PickupAction are blocked in combat) and
--    refuse a locked slot (reserved IDs 5-8, or a storage slot the client rejects) before any
--    cursor or action call.
--  * Place is exactly: clear the cursor, pick up the ring macro, PlaceAction(storage slot), clear the
--    cursor. The last clear drops the replaced action, which leaves the bar only (spells, items and
--    macros themselves are untouched). The first clear drops whatever the player held (accepted by
--    the spec). The only other way the editor puts a ring macro on the cursor is a mouse drag of a
--    ring tab (spec 018, RingEditorDrag.lua), which leaves the drop to Blizzard's bars.
--  * Blizzard's gamepad bar updates itself from ACTIONBAR_SLOT_CHANGED, which the client fires;
--    Sofabound fires nothing.
--  * UIErrorsFrame is only called with AddExternalErrorMessage, else AddMessage (spec 032): no hooks,
--    no field writes, no other methods. This file is the only one that names it.
--  * Every client API is looked up at call time and called under pcall where it can raise. Values
--    that may be secret (issecretvalue) are never compared or concatenated: they count as unknown.
--  * No chat output here except ShowError's fallback. The editor prints its results to chat, and it
--    and the Options "Edit rings" button send their refusals to ShowError (spec 032).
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

local function MacroName(index)
  local getMacro = Fn(GetMacroInfo)
  if not getMacro or Plain(index, "number") == nil then return nil end
  local ok, name = pcall(getMacro, index)
  return ok and Plain(name, "string") or nil
end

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

local function ActionName(read)
  local name
  if read.actionType == "macro" then
    name = read.macroName
  else
    local lookup = NAME_BY_TYPE[read.actionType]
    name = lookup and read.actionID ~= nil and lookup(read.actionID) or nil
  end
  if name and name ~= "" then return name end
  return Layout.Text(_G, "UNKNOWN", RingBarActions.UNKNOWN_FALLBACK)
end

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
