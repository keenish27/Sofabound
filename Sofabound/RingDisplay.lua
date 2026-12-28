-- What a ring shows (spec 008): one slice per entry with its icon, bag count, cooldown swipe and
-- greyed look, a highlight on the slice the right stick points at, and that entry's name in a
-- label beside its icon (spec 014; the center stays empty). Insecure display only. The ring has 8
-- fixed slots (spec 010): entry i always sits at slot i's position whatever the entry count, and
-- the unused slots are dimmed.
--
-- Rules for this file (combat and taint):
--  * Everything here is a plain, unprotected child of the ring's protected frame: no secure
--    templates, no click scripts, mouse off. Children of a protected frame stay unprotected.
--  * Attach and Layout create and place frames, out of combat only (Layout refuses in combat).
--  * The title (the ring's display name, spec 011) is a plain font string above the art, set at
--    Attach and by SetTitle when Ring.New reuses a retired ring.
--  * Update and the highlight run any time, in combat too: they only change textures, font
--    strings and the (unprotected) cooldown widgets. They never show or hide the ring frame and
--    never set attributes; the secure snippets alone decide what a flick or A uses.
--  * Only the Ring style has sounds (spec 045): opening, closing and a slice lighting up. They play
--    from scripts that run inside the secure snippets, so they go through ns.PlaySound, which never raises.
--  * The highlight uses RingMath.PickSlice, the same source the snippet embeds, with the same
--    stick index (Ring.GetStickIndex) and the same slice list (read from the button's attributes:
--    the saved kind/id that Ring.SetSlices writes per slot).
--    The stick picks one of 8 fixed slots; a slot past the entry count is empty and shows no
--    highlight, the same as the snippet using nothing there (spec 010). On a greyed slice the
--    highlight art is grey too; the colour fallback isn't.
--  * Cooldown values that are secret are never compared or used for arithmetic, and SetCooldown
--    refuses them from addon code. A spell with secret times hands its duration object, unread, to
--    the cooldown widget instead, and is greyed by its isActive and isOnGCD flags. Any other
--    secret cooldown clears the swipe and doesn't grey (spec 044).
--  * The only Blizzard art used is the atlas names in the ART table, checked with
--    ControllerUI.HasAtlas. No Blizzard menu templates are loaded or inherited.
--
-- Two displays per ring (spec 023): this file's overlay (Ring style) and RingFlyout.lua's root
-- (Flyout style), both plain children of the ring frame, both built by Attach whatever the style.
--  * display.style is the display in use. It's "flyout" only when SetStyle chose it and the flyout
--    was built (display.flyout). Otherwise a Flyout ring uses the overlay. ring.style is Rings.lua's.
--  * SetStyle shows one child and hides the other, out of combat only. The secure code shows and
--    hides only their parent, so only the chosen child gets OnShow, OnHide and OnUpdate.
--  * Layout updates the entries of both displays. Update reads the entry data once and draws only
--    the display in use. The other one is redrawn by its OnShow when it's next used.
--  * Both displays use the same code for the data, icon, count, cooldown and greyed look
--    (EntryInfo, DrawEntry), the aimed slot (AimedSlot) and the stick timer (PollDue).
--  * The aimed slot (spec 026): while a flick holds a right-stick direction, it's the slot the
--    release will use, and in a Press A session (spec 043) the slot A will use, also after the stick is
--    let go. It's read through Ring.GetFlickAim (looked up at call time; it reads the header's
--    attributes and never writes one). Otherwise it's the live stick, as above. A missing, raising
--    or odd Ring.GetFlickAim falls back to the live stick.
--  * RingFlyout is looked up at call time. If it's missing or can't be built, the overlay is used.
local _, ns = ...

local type, tonumber, tostring, ipairs, pcall, xpcall, error =
  type, tonumber, tostring, ipairs, pcall, xpcall, error
local math_pi = math.pi
local CreateFrame, InCombatLockdown = CreateFrame, InCombatLockdown
local _G = _G
-- C_Item, C_Spell, C_SpellBook, C_GamePad, C_MountJournal, C_PetJournal, C_ToyBox, PlayerHasToy
-- and issecretvalue are read at call time: any of them may be missing, and a missing one gives a
-- safe default. The collections APIs are only ever read (spec 015): no setter is called and
-- Blizzard_Collections is never loaded.

local RingMath, RingData = ns.RingMath, ns.RingData

local RingDisplay = {}
ns.RingDisplay = RingDisplay

-- Layout constants follow Blizzard's Start-button menu (its Lua and XML under Blizzard_Gamepad/UI
-- in the export, read not copied; the file names are left out here, see tests/static_spec.lua).
RingDisplay.SLICE_SIZE = 38         -- that menu's size for a texture icon
RingDisplay.HIGHLIGHT_PAD = 10      -- colour highlight: how far it sticks out around the icon
-- Atlas highlight and disabled-slot art: the art's centre sits this far from the background's
-- centre along the slot's direction. Unrotated, the art points down, so a slot at clockwise angle
-- a from the top needs rotation pi - a (SetRotation is counter-clockwise). Both match how
-- Blizzard places the same art (read in the export, not copied). The angle always comes from the
-- 8 fixed slots, never from the entry count.
RingDisplay.HIGHLIGHT_DISTANCE = 150
-- Slice centre distance from the ring's centre, with and without the art: Blizzard pulls an icon
-- ICON_DISTANCE = 20 (top of its Lua file) px inward from its segment's centre, so 150 - 20.
-- The fallback layout uses the same positions around the overlay's centre.
RingDisplay.ICON_DISTANCE = RingDisplay.HIGHLIGHT_DISTANCE - 20
-- Slice labels (its XML: the icon label inherits GameFontNormal, centred, word-wrapped).
RingDisplay.LABEL_WIDTH = 80
RingDisplay.LABEL_HEIGHT = 40
RingDisplay.LABEL_LINES = 2
RingDisplay.LABEL_FONT = "GameFontNormal"
-- The east and west labels (slots 3 and 7) use a narrower box (the icon is drawn above the
-- labels, so a box reaching under it would hide the first and last letters of a full line).
RingDisplay.SIDE_LABEL_WIDTH = 60
-- Label centre offset from its icon's centre, by slot (slot 1 on top, clockwise). Based on the
-- menu's textAnchorData table (mapped to our slot order), but we DEVIATE from it: in game the
-- east/west labels reached 130 + 60 + 40 = 230 px out and touched the art's rim. Blizzard's
-- table is (0, 60), (30, 45), (60, 0) and mirrored. Ours: the side labels get x = 53 with the
-- 60 px SIDE_LABEL_WIDTH, so the box runs from 23 px (4 px past the icon's edge at 19) to 213 px
-- out. The diagonals keep the 80 px box with x = 25 (box corner about 219 px out). The y values
-- are unchanged, so the diagonals and the top and bottom labels still clear their icons
-- vertically. The background art's size is not in the export (the client sizes the atlas), so
-- the rim position is an estimate.
RingDisplay.LABEL_OFFSETS = {
  { 0, 60 }, { 25, 45 }, { 53, 0 }, { 25, -45 }, { 0, -60 }, { -25, -45 }, { -53, 0 }, { -25, 45 },
}
-- Fixed label colours when the client's colour globals are missing.
local FALLBACK_NORMAL = { 1, 0.82, 0 }
local FALLBACK_DISABLED = { 0.5, 0.5, 0.5 }
RingDisplay.HIGHLIGHT_POLL = 0.025  -- seconds between stick reads while the ring is open
RingDisplay.CHANGE_POLL = 0.2       -- seconds between CheckForChanges' looks at an open ring
RingDisplay.BORDER = 2
RingDisplay.GCD_MAX = 1.5 -- seconds; a cooldown this short with no isOnGCD field counts as the GCD
RingDisplay.QUESTION_MARK = RingData.QUESTION_MARK_PATH -- defined once, in RingData (spec 009)
-- The client's own icon for a mount being ridden, as on Blizzard's action bar. Blizzard's Lua gets it
-- from C_ActionBar.GetActionTexture, so it isn't in the export; matched by eye to an in-game
-- screenshot (2026-11-30).
RingDisplay.ACTIVE_MOUNT_ICON = "Interface\\Icons\\Spell_Nature_WispSplode"
RingDisplay.TITLE_GAP = 6  -- px between the art's top (or slot 1's label top) and the title
RingDisplay.GREY = 0.5    -- vertex colour of a greyed icon (with desaturation)
RingDisplay.EMPTY_COLOR = { 0, 0, 0, 0.35 } -- fallback dim box on an empty slot (no art)

-- Blizzard's Start-button menu art, by atlas name only (from the Blizzard_Gamepad menu XML in
-- the export). This table is the one place these names may appear.
local ART = {
  background = "gamepad-radial-menu-wheelbg",
  highlight = "gamepad-radial-menu-selected",
  disabled = "gamepad-radial-menu-disabled",
}

-- SOUNDKIT names: the sounds of the same Blizzard menu.
local SOUNDS = {
  open = "GAMEPAD_RADIAL_MENU_OPEN",
  close = "GAMEPAD_RADIAL_MENU_CLOSE",
  highlight = "GAMEPAD_RADIAL_MENU_HIGHLIGHT",
}

---------------------------------------------------------------------------
-- Entry data
---------------------------------------------------------------------------
local function IsSecret(value)
  local check = issecretvalue
  return type(check) == "function" and check(value) == true
end
RingDisplay.IsSecret = IsSecret -- shared with RingFlyout

-- True for nil. A secret value (even a secret nil) counts as there, and is never compared.
local function IsMissing(value)
  return not IsSecret(value) and value == nil
end

-- `value or fallback`, but a secret value is returned as it is and never tested.
local function ValueOr(value, fallback)
  if not IsSecret(value) and not value then
    return fallback
  end
  return value
end

-- A flag read without comparing a secret: true / false when plain, `secretAs` when secret, false
-- when missing.
local function Flag(value, secretAs)
  if IsSecret(value) then
    return secretAs
  end
  return value == true
end

-- True only for a plain false: not for nil or a secret.
local function IsPlainFalse(value)
  return not IsSecret(value) and value == false
end

--- xpcall handler that passes an error in our own code to the client's error handler (looked up
-- when it happens, as in Core.lua).
function RingDisplay.ReportError(err)
  return geterrorhandler()(err)
end

-- pcall's results without the status, or nil when the call raised.
local function PassResults(ok, ...)
  if ok then
    return ...
  end
  return nil
end

-- Calls C_<space>.<name>(...) when it exists; nothing otherwise or if it raises.
local function CallAPI(space, name, ...)
  local api = _G[space]
  local fn = type(api) == "table" and api[name]
  if type(fn) ~= "function" then
    return nil
  end
  return PassResults(pcall(fn, ...))
end

--- Cooldown reading from plain API values. Returns start, duration (nil: nothing to show),
-- onCooldown (a real cooldown, not the GCD) and secret (true when a value was secret).
-- The GCD: `isOnGCD` true, or `isOnGCD` absent and the duration at most GCD_MAX. With secret times
-- only the flags can tell: it's a real cooldown when isActive is true and isOnGCD is false, both plain.
function RingDisplay.ReadCooldown(start, duration, enabled, isActive, isOnGCD)
  if IsSecret(start) or IsSecret(duration) or IsSecret(enabled) then
    local ownCooldown = Flag(isActive, false) and not IsSecret(isOnGCD) and isOnGCD == false
    return nil, nil, ownCooldown, true
  end
  if type(start) ~= "number" or type(duration) ~= "number" or enabled == false or enabled == 0
      or isActive == false or start <= 0 or duration <= 0 then
    return nil, nil, false, false
  end
  local gcd = isOnGCD == true or (isOnGCD == nil and duration <= RingDisplay.GCD_MAX)
  return start, duration, not gcd, false
end

local function ItemInfo(id, info)
  info.name = CallAPI("C_Item", "GetItemNameByID", id)
  info.icon = CallAPI("C_Item", "GetItemIconByID", id)
  if IsMissing(info.name) or IsMissing(info.icon) then
    CallAPI("C_Item", "RequestLoadItemDataByID", id)
  end
  info.count = CallAPI("C_Item", "GetItemCount", id)
  info.countSecret = IsSecret(info.count)
  if not info.countSecret and type(info.count) ~= "number" then
    info.count = 0
  end
  info.start, info.duration, info.onCooldown, info.cooldownSecret =
    RingDisplay.ReadCooldown(CallAPI("C_Item", "GetItemCooldown", id))
end

-- Spell IDs whose data was already requested this session (see RequestSpellData).
local requestedSpells = {}

--- Asks the client to load a spell's data (name/rank text), at most once per spell ID per
-- session: Update runs on every cooldown event, and a spell without any subtext would otherwise
-- loop (request, load result, Update, request). Shared with RingPicker.
function RingDisplay.RequestSpellData(id)
  if type(id) ~= "number" or requestedSpells[id] then
    return
  end
  requestedSpells[id] = true
  CallAPI("C_Spell", "RequestLoadSpellData", id)
end

local function SpellInfo(id, info)
  info.name = CallAPI("C_Spell", "GetSpellName", id)
  local subtext = CallAPI("C_Spell", "GetSpellSubtext", id)
  if not IsMissing(info.name) then
    info.displayName = RingData.SpellDisplayName(info.name, subtext)
  end
  if IsMissing(subtext) or (type(subtext) == "string" and not IsSecret(subtext) and subtext == "") then
    RingDisplay.RequestSpellData(id)
  end
  info.icon = CallAPI("C_Spell", "GetSpellTexture", id)
  info.known = Flag(CallAPI("C_SpellBook", "IsSpellKnown", id), true)
  info.usable = Flag(CallAPI("C_Spell", "IsSpellUsable", id), true)
  local cd = CallAPI("C_Spell", "GetSpellCooldown", id)
  if type(cd) == "table" then
    info.start, info.duration, info.onCooldown, info.cooldownSecret =
      RingDisplay.ReadCooldown(cd.startTime, cd.duration, cd.isEnabled, cd.isActive, cd.isOnGCD)
    if info.cooldownSecret and not IsPlainFalse(cd.isActive) then
      info.cooldownObject = CallAPI("C_Spell", "GetSpellCooldownDuration", id)
    end
  else
    info.onCooldown, info.cooldownSecret = false, false
  end
end

-- A value that is not secret, or nil.
local function Plain(value)
  if IsSecret(value) then
    return nil
  end
  return value
end

--- A mount's plain data from C_MountJournal.GetMountInfoByID: name, spellID, icon, isUsable,
-- isCollected, shouldHideOnChar, isActive (being ridden). Nil when the API is missing, raises or
-- returns nothing (uncached). Secret name/spell ID/icon come back nil; a secret flag reads as the
-- value that doesn't grey (usable, collected, not hidden), since it is never compared. A secret
-- isActive reads as false: it also decides whether the ring dismounts in combat.
function RingDisplay.MountInfo(mountID)
  local name, spellID, icon, isActive, isUsable, _, _, _, _, shouldHideOnChar, isCollected =
    CallAPI("C_MountJournal", "GetMountInfoByID", mountID)
  if IsMissing(name) and IsMissing(spellID) and IsMissing(icon) and IsMissing(isCollected) then
    return nil
  end
  return Plain(name), Plain(spellID), Plain(icon), Flag(isUsable, true), Flag(isCollected, true),
    Flag(shouldHideOnChar, false), Flag(isActive, false)
end

-- Species ID -> the GUID PetForSpecies picks (false: none). Built once from the owned list and
-- cleared on pet journal events, so EntryInfo (every cooldown event, in combat too) doesn't walk
-- every owned pet per call.
local petCache

local function IsPlainGUID(guid)
  return type(guid) == "string" and not IsSecret(guid) and guid ~= ""
end

local function IsPlainID(id)
  return type(id) == "number" and not IsSecret(id) and id > 0 and id % 1 == 0
end

-- A pet that counts: not revoked and summonable (plain true).
local function PetCounts(guid)
  if Flag(CallAPI("C_PetJournal", "PetIsRevoked", guid), true) then
    return false
  end
  return Flag(CallAPI("C_PetJournal", "PetIsSummonable", guid), false)
end

local function BuildPetCache()
  local picks, favourite = {}, {}
  local ids = CallAPI("C_PetJournal", "GetOwnedPetIDs")
  if type(ids) ~= "table" then
    return picks
  end
  for _, guid in ipairs(ids) do
    if IsPlainGUID(guid) then
      local species = CallAPI("C_PetJournal", "GetPetInfoByPetID", guid)
      if IsPlainID(species) and not favourite[species] and PetCounts(guid) then
        local isFavourite = Flag(CallAPI("C_PetJournal", "PetIsFavorite", guid), false)
        if isFavourite or picks[species] == nil then
          picks[species] = guid
          favourite[species] = isFavourite
        end
      end
    end
  end
  return picks
end

--- The GUID of the owned pet of `speciesID` a ring summons: not revoked, summonable, the favourite
-- one first, else the first in GetOwnedPetIDs order. Nil when there's none.
function RingDisplay.PetForSpecies(speciesID)
  if not IsPlainID(speciesID) then
    return nil
  end
  if petCache == nil then
    petCache = BuildPetCache()
  end
  return petCache[speciesID]
end

--- Forgets the species -> pet picks (pet journal events). A plain Lua table: safe in combat.
function RingDisplay.ResetPetCache()
  petCache = nil
end

for _, event in ipairs({
  "PET_JOURNAL_LIST_UPDATE", "COMPANION_LEARNED", "COMPANION_UNLEARNED", "PET_JOURNAL_PET_DELETED",
}) do
  pcall(ns.RegisterEvent, event, RingDisplay.ResetPetCache)
end

local function NoCooldown(info)
  info.onCooldown, info.cooldownSecret = false, false
end

local function MountEntry(id, info)
  local name, spellID, icon, isUsable, isCollected, shouldHideOnChar, isActive = RingDisplay.MountInfo(id)
  info.name, info.icon, info.spellID = name, icon, spellID
  -- A wrong-faction mount already in a ring is greyed (spec 015 edge case).
  info.known = isCollected == true and not shouldHideOnChar
  info.usable = isUsable == true
  info.active = isActive == true
  NoCooldown(info)
end

local function PetEntry(id, info)
  info.name, info.icon = CallAPI("C_PetJournal", "GetPetInfoBySpeciesID", id)
  info.guid = RingDisplay.PetForSpecies(id)
  info.known = info.guid ~= nil
  info.usable = info.known
  if info.guid then
    info.start, info.duration, info.onCooldown, info.cooldownSecret =
      RingDisplay.ReadCooldown(CallAPI("C_PetJournal", "GetPetCooldownByGUID", info.guid))
  else
    NoCooldown(info)
  end
end

-- PlayerHasToy(itemID) is a global, read at call time.
local function HasToy(id)
  local fn = _G.PlayerHasToy
  if type(fn) ~= "function" then
    return false
  end
  return Flag(PassResults(pcall(fn, id)), false)
end

-- C_ToyBox.IsToyUsable isn't in the export: when it's missing (or secret) the toy isn't greyed.
local function ToyUsable(id)
  local api = _G.C_ToyBox
  local fn = type(api) == "table" and api.IsToyUsable
  if type(fn) ~= "function" then
    return true
  end
  local ok, usable = pcall(fn, id)
  return not ok or IsSecret(usable) or usable ~= false
end

local function ToyEntry(id, info)
  local _, name, icon = CallAPI("C_ToyBox", "GetToyInfo", id)
  if IsMissing(name) then
    name = CallAPI("C_Item", "GetItemNameByID", id)
  end
  if IsMissing(icon) then
    icon = CallAPI("C_Item", "GetItemIconByID", id)
  end
  if IsMissing(name) or IsMissing(icon) then
    CallAPI("C_Item", "RequestLoadItemDataByID", id)
  end
  info.name, info.icon = name, icon
  info.known = HasToy(id)
  info.usable = ToyUsable(id)
  info.start, info.duration, info.onCooldown, info.cooldownSecret =
    RingDisplay.ReadCooldown(CallAPI("C_Item", "GetItemCooldown", id))
end

local ENTRY_READERS = {
  item = ItemInfo, spell = SpellInfo, mount = MountEntry, pet = PetEntry, toy = ToyEntry,
}

--- What one saved slice ({ kind = "item" | "spell" | "mount" | "pet" | "toy", id }) looks like right now:
-- { kind, id, name, displayName, icon, count, countSecret, start, duration, onCooldown,
-- cooldownSecret, cooldownObject, known, usable, active, spellID, guid }. `name` is the plain name
-- (chat output); `displayName` adds a spell's rank, "Fireball (Rank 3)" (editor slot names and
-- ring labels, spec 014). `cooldownObject` (spells with secret times only) may only be passed to the cooldown
-- widget, never read, compared or saved. `count` is set for items only, `spellID` (the mount's
-- spell) for mounts, `guid` (the pet PetForSpecies picks, or nil) for pets. Every API is
-- looked up at call time; missing data gives safe defaults (name "<kind>:<id>", a question-mark
-- icon, count 0, known/usable false).
-- Uncached item and toy data is requested. Known / usable per kind (spec 015): a mount is known
-- when collected and not hidden for this character, usable per isUsable, and `active` while it's
-- being ridden (then it's never greyed, in combat too); a pet is known and usable when an owned
-- summonable pet of the species exists; a toy is known when PlayerHasToy says so and usable unless
-- C_ToyBox.IsToyUsable says false. Spec 030: an emote's ID is a token string; its info is
-- { kind, id, name, displayName, icon = RingEmotes.ICON, known = true, usable = true,
-- onCooldown = false, cooldownSecret = false } from RingEmotes (looked up at call time; with no
-- module the name rule can't run, so it's nil), no API calls. Spec 042: see MacroInfo for a macro.
-- Safe in combat. Returns nil for anything that isn't a valid slice.
local function EmoteInfo(slice)
  local emotes = ns.RingEmotes
  if not emotes or not RingData.IsValidEmoteToken(slice.id) then
    return nil
  end
  local name = emotes.DisplayName(slice.id)
  return {
    kind = "emote", id = slice.id, name = name, displayName = name, icon = emotes.ICON,
    known = true, usable = true, onCooldown = false, cooldownSecret = false,
  }
end

-- Always a table for a valid ID, because the editor shows nil as "Empty". A missing macro has
-- `missing`: its icon can't tell, since a working macro's can be the question mark too.
local function MacroInfo(slice)
  local _, name = RingData.SplitMacroID(slice.id)
  if not name then
    return nil
  end
  local macros = ns.RingMacros
  local macro = macros and macros.Resolve(slice.id)
  local found = macro ~= nil
  return {
    kind = "macro", id = slice.id, name = name, displayName = found and macro.displayName or name,
    icon = found and macro.icon or RingDisplay.QUESTION_MARK, known = found, usable = found,
    missing = not found, onCooldown = false, cooldownSecret = false,
  }
end

local STRING_ID_READERS = { emote = EmoteInfo, macro = MacroInfo }

function RingDisplay.EntryInfo(slice)
  local readString = type(slice) == "table" and type(slice.kind) == "string" and STRING_ID_READERS[slice.kind]
  if readString then
    return readString(slice)
  end
  local reader = type(slice) == "table" and type(slice.kind) == "string" and ENTRY_READERS[slice.kind]
  if not reader then
    return nil
  end
  local id = slice.id
  if type(id) ~= "number" or id <= 0 or id % 1 ~= 0 then
    return nil
  end
  local info = { kind = slice.kind, id = id, known = false, usable = false }
  reader(id, info)
  if IsMissing(info.name) then
    info.name = slice.kind .. ":" .. id
  end
  if IsMissing(info.displayName) then
    info.displayName = info.name
  end
  if IsMissing(info.icon) then
    info.icon = RingDisplay.QUESTION_MARK
  end
  return info
end

--- RingData.IsGreyed for an EntryInfo result. A secret count doesn't grey (it's never compared).
function RingDisplay.IsGreyed(info)
  if type(info) ~= "table" then
    return true
  end
  local count = info.count
  if info.countSecret then
    count = 1
  end
  return RingData.IsGreyed({
    kind = info.kind, count = count, known = info.known, usable = info.usable,
    active = info.active, onCooldown = info.onCooldown,
  })
end

---------------------------------------------------------------------------
-- Frames
---------------------------------------------------------------------------
local function UsesArt()
  local ui = ns.ControllerUI
  return ui ~= nil and ui.HasAtlas(ART.background) and ui.HasAtlas(ART.highlight)
    and ui.HasAtlas(ART.disabled)
end

-- Fixed slot geometry (spec 010): clockwise angle from the top, and the offset at `radius`.
local function SlotAngle(i)
  return (i - 1) * 2 * math_pi / RingMath.MAX_SLICES
end
RingDisplay.SlotAngle = SlotAngle -- shared with RingFlyout

local function SlotOffset(i, radius)
  return RingMath.SlicePosition(i, RingMath.MAX_SLICES, radius)
end

-- The dimmed look of an empty slot: Blizzard's disabled art, or a faint dark box. Placed once
-- (slots are fixed); Layout only shows or hides it.
local function NewEmpty(display, i)
  local empty = display.overlay:CreateTexture(nil, "OVERLAY", nil, -1)
  empty:ClearAllPoints()
  if display.usesArt then
    empty:SetAtlas(ART.disabled, true)
    local x, y = SlotOffset(i, RingDisplay.HIGHLIGHT_DISTANCE)
    empty:SetPoint("CENTER", display.background, "CENTER", x, y)
    empty:SetRotation(math_pi - SlotAngle(i))
  else
    local x, y = SlotOffset(i, RingDisplay.ICON_DISTANCE)
    empty:SetPoint("CENTER", display.overlay, "CENTER", x, y)
    empty:SetSize(RingDisplay.SLICE_SIZE, RingDisplay.SLICE_SIZE)
    local c = RingDisplay.EMPTY_COLOR
    empty:SetColorTexture(c[1], c[2], c[3], c[4])
  end
  empty:Hide()
  return empty
end

-- The highlight is a texture on the overlay (drawn under the slice frames' icons). The atlas
-- art keeps its own size and is placed by Layout; the colour fallback frames the icon.
local function NewHighlight(parent, slice, usesArt)
  local highlight = parent:CreateTexture(nil, "ARTWORK")
  if usesArt then
    highlight:SetAtlas(ART.highlight, true)
  else
    local size = RingDisplay.SLICE_SIZE + 2 * RingDisplay.HIGHLIGHT_PAD
    highlight:SetPoint("CENTER", slice, "CENTER", 0, 0)
    highlight:SetSize(size, size)
    highlight:SetColorTexture(1, 0.82, 0, 0.9) -- bright border around the icon
  end
  highlight:Hide()
  return highlight
end

local function NewSlice(parent, usesArt)
  local size = RingDisplay.SLICE_SIZE
  local slice = CreateFrame("Frame", nil, parent)
  slice:SetSize(size, size)
  slice:EnableMouse(false)
  slice:Hide()
  slice.highlight = NewHighlight(parent, slice, usesArt)

  local icon = slice:CreateTexture(nil, "ARTWORK")
  icon:SetAllPoints(slice)
  icon:SetTexture(RingDisplay.QUESTION_MARK)
  slice.icon = icon

  slice.cooldown = CreateFrame("Cooldown", nil, slice, "CooldownFrameTemplate")
  slice.cooldown:EnableMouse(false)

  local count = slice:CreateFontString(nil, "OVERLAY", "NumberFontNormal")
  -- NumberFontNormal is about 14 px tall; the 2 px corner offset still keeps a 1-2 digit count
  -- inside the 38 px icon, so it is unchanged from the 56 px size.
  count:SetPoint("BOTTOMRIGHT", slice, "BOTTOMRIGHT", -2, 2)
  count:SetJustifyH("RIGHT")
  count:Hide()
  slice.count = count
  return slice
end

-- The name label beside a slice's icon (spec 014). Placed once: slots are fixed, so the offset
-- comes from the slot index only. Layout shows or hides it with its slice.
local function NewLabel(overlay, slice, i)
  local label = overlay:CreateFontString(nil, "OVERLAY", RingDisplay.LABEL_FONT)
  local side = i == 3 or i == 7
  label:SetSize(side and RingDisplay.SIDE_LABEL_WIDTH or RingDisplay.LABEL_WIDTH,
    RingDisplay.LABEL_HEIGHT)
  label:SetJustifyH("CENTER")
  label:SetJustifyV("MIDDLE")
  label:SetWordWrap(true)
  label:SetMaxLines(RingDisplay.LABEL_LINES)
  local offset = RingDisplay.LABEL_OFFSETS[i]
  label:ClearAllPoints()
  label:SetPoint("CENTER", slice, "CENTER", offset[1], offset[2])
  label:Hide()
  return label
end

local function SetBackground(display, overlay)
  local border = overlay:CreateTexture(nil, "BACKGROUND")
  border:SetAllPoints(overlay)
  local background = overlay:CreateTexture(nil, "BORDER")
  if display.usesArt then
    background:SetPoint("CENTER", overlay, "CENTER", 0, 0)
    background:SetAtlas(ART.background, true)
    border:Hide()
  else
    local inset = RingDisplay.BORDER
    background:SetPoint("TOPLEFT", overlay, "TOPLEFT", inset, -inset)
    background:SetPoint("BOTTOMRIGHT", overlay, "BOTTOMRIGHT", -inset, inset)
    background:SetColorTexture(0, 0, 0, 0.6)
    border:SetColorTexture(1, 0.82, 0, 0.8)
  end
  display.background, display.border = background, border
end

-- SetStyle on an open ring runs the overlay's OnShow or OnHide too; `switching` keeps those silent.
local function PlayUnlessSwitching(display, name)
  if not display.switching then
    ns.PlaySound(name)
  end
end

local function OnShow(ring)
  PlayUnlessSwitching(ring.display, SOUNDS.open)
  ring.display.sincePoll = RingDisplay.HIGHLIGHT_POLL -- read the stick on the first frame
  ring.display.sinceCheck = 0
  RingDisplay.ResetHighlight(ring)
  RingDisplay.Update(ring)
  ns.RingHint.ShowRing(ring.display)
end

--- True when it's time to read the stick again: every HIGHLIGHT_POLL seconds. `state` is the
-- display's own table, and its `sincePoll` holds the seconds since the last read.
function RingDisplay.PollDue(state, elapsed)
  state.sincePoll = (state.sincePoll or 0) + (type(elapsed) == "number" and elapsed or 0)
  if state.sincePoll < RingDisplay.HIGHLIGHT_POLL then
    return false
  end
  state.sincePoll = 0
  return true
end

local function OnUpdate(ring, elapsed)
  if RingDisplay.PollDue(ring.display, elapsed) then
    RingDisplay.UpdateHighlight(ring)
  end
  RingDisplay.CheckForChanges(ring, elapsed)
end

-- Builds the flyout (RingFlyout.Attach, hidden). Nil when the module is missing or the build
-- fails: the error is reported, what was built stays hidden, and the ring works without it.
local function BuildFlyout(ring)
  local module = ns.RingFlyout
  if type(module) ~= "table" or type(module.Attach) ~= "function" then
    return nil
  end
  local ok, flyout = xpcall(module.Attach, RingDisplay.ReportError, ring)
  return ok and type(flyout) == "table" and flyout or nil
end

--- Creates the display children of ring.frame, the flyout's included (once; out of combat, as
-- Ring.New is). The overlay is in use until SetStyle. Returns the display table (also stored as
-- ring.display).
function RingDisplay.Attach(ring)
  if ring.display then
    return ring.display
  end
  local display = {
    slices = {}, labels = {}, empties = {}, entries = {}, infos = {}, count = 0, usesArt = UsesArt(),
    style = "ring",
  }
  local overlay = CreateFrame("Frame", nil, ring.frame)
  overlay:SetAllPoints(ring.frame)
  overlay:EnableMouse(false)
  display.overlay = overlay
  SetBackground(display, overlay)
  for i = 1, RingMath.MAX_SLICES do
    display.slices[i] = NewSlice(overlay, display.usesArt)
    display.labels[i] = NewLabel(overlay, display.slices[i], i)
    display.empties[i] = NewEmpty(display, i)
  end
  -- The ring's player-facing name above the art, so the player sees which ring is open (spec 011).
  local title = overlay:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
  if display.usesArt then
    title:SetPoint("BOTTOM", display.background, "TOP", 0, RingDisplay.TITLE_GAP)
  else
    title:SetPoint("BOTTOM", display.background, "CENTER", 0, RingDisplay.TitleHeight())
  end
  title:SetJustifyH("CENTER")
  display.title = title
  display.hint = ns.RingHint.AttachRing(display)
  ring.display = display
  RingDisplay.SetTitle(ring)
  overlay:SetScript("OnShow", function() OnShow(ring) end)
  overlay:SetScript("OnHide", function() PlayUnlessSwitching(display, SOUNDS.close) end)
  overlay:SetScript("OnUpdate", function(_, elapsed) OnUpdate(ring, elapsed) end)
  display.flyout = BuildFlyout(ring)
  return display
end

-- The frame of one of the two displays.
local function StyleFrame(display, style)
  return style == "flyout" and display.flyout.root or display.overlay
end

local function SwitchDisplay(display, style, old, new)
  display.style = style -- first: new's OnShow draws the display in use
  old:Hide()
  new:Show()
end

--- Puts the display for `style` ("ring" or "flyout") in use. Anything else, or a flyout that
-- couldn't be built, means "ring". Out of combat only: returns false in combat and changes
-- nothing. If that display is already in use, nothing changes, so an open ring isn't disturbed.
-- Otherwise it clears both selections, hides the old child and shows the new one. If a step
-- raises, the old child is put back and the error is raised again (Rings.lua reports it). If
-- putting it back fails as well, both children or neither can be left shown. Opening the ring again
-- doesn't repair that. Returns true when the display is in use.
function RingDisplay.SetStyle(ring, style)
  local display = ring.display
  if not display or InCombatLockdown() then
    return false
  end
  local before = display.style
  local wanted = style == "flyout" and display.flyout and "flyout" or "ring"
  if wanted == before then
    return true
  end
  local old, new = StyleFrame(display, before), StyleFrame(display, wanted)
  RingDisplay.ResetHighlight(ring)
  ns.RingFlyout.Clear(ring)
  display.switching = true
  local ok, err = pcall(SwitchDisplay, display, wanted, old, new)
  if not ok then
    display.style = before
    pcall(new.Hide, new)
    pcall(old.Show, old)
  end
  display.switching = nil
  if not ok then
    error(err, 0)
  end
  return true
end

--- How far above the ring's centre the title's bottom sits in the fallback layout: just over the
-- top of slot 1's label (icon distance + label offset + half the label height). With the art the
-- title anchors to the art's own top instead (its size isn't known here).
function RingDisplay.TitleHeight()
  local top = RingDisplay.ICON_DISTANCE + RingDisplay.LABEL_OFFSETS[1][2]
    + RingDisplay.LABEL_HEIGHT / 2
  return top + RingDisplay.TITLE_GAP
end

--- Shows the ring's display name (ring.names.display, e.g. "Ring Food") in the title. Called at
-- Attach and when Ring.New reuses a retired ring. A plain font string: safe any time.
function RingDisplay.SetTitle(ring)
  local display = ring.display
  if not display or not display.title then
    return
  end
  local names = ring.names
  display.title:SetText(type(names) == "table" and names.display or "")
end

-- The slice list the secure button holds (the slots a flick or A picks from), as the saved { kind, id }
-- entries: Ring.SetSlices writes them as `slice-N-kind` / `slice-N-id` beside the action (spec
-- 015: an item's or a pet's action value isn't its saved ID, so the action can't be read back).
local function ButtonEntries(button)
  local entries = {}
  local n = tonumber(button:GetAttribute("slice-count")) or 0
  for i = 1, RingMath.MAX_SLICES do
    if i > n then
      break
    end
    local kind = button:GetAttribute("slice-" .. i .. "-kind")
    local id = button:GetAttribute("slice-" .. i .. "-id")
    -- An emote's or a macro's ID is a string (specs 030, 042); every other kind's is a number.
    entries[i] = { kind = type(kind) == "string" and kind or nil,
      id = STRING_ID_READERS[kind] and id or tonumber(id) }
  end
  return entries
end

--- Places one slice per entry on the button at its fixed slot (slot 1 on top, clockwise), hides
-- the unused slices and dims the unused slots. Does the same in the flyout, whatever the style.
-- Out of combat only: returns false in combat and changes nothing.
function RingDisplay.Layout(ring)
  local display = ring.display
  if not display or InCombatLockdown() then
    return false
  end
  display.entries = ButtonEntries(ring.button)
  local n = #display.entries
  display.count = n
  for i, slice in ipairs(display.slices) do
    if i <= n then
      slice:ClearAllPoints()
      if display.usesArt then
        local ix, iy = SlotOffset(i, RingDisplay.ICON_DISTANCE)
        slice:SetPoint("CENTER", display.background, "CENTER", ix, iy)
        local hx, hy = SlotOffset(i, RingDisplay.HIGHLIGHT_DISTANCE)
        slice.highlight:ClearAllPoints()
        slice.highlight:SetPoint("CENTER", display.background, "CENTER", hx, hy)
        slice.highlight:SetRotation(math_pi - SlotAngle(i))
      else
        local x, y = SlotOffset(i, RingDisplay.ICON_DISTANCE)
        slice:SetPoint("CENTER", display.overlay, "CENTER", x, y)
      end
      slice:Show()
      display.labels[i]:Show()
      display.empties[i]:Hide()
    else
      slice:Hide()
      display.labels[i]:Hide()
      display.empties[i]:Show()
    end
  end
  RingDisplay.ResetHighlight(ring)
  if display.flyout then
    ns.RingFlyout.Layout(ring)
  end
  return true
end

-- The mount being ridden shows ACTIVE_MOUNT_ICON. That's chosen only here, for open rings:
-- info.icon stays the mount's own, because the macro icon and the editor use it too. A secret icon
-- goes straight to the texture: it's never compared or tested.
local function ShowIcon(slice, info)
  if info and info.active then
    slice.icon:SetTexture(RingDisplay.ACTIVE_MOUNT_ICON)
    return
  end
  slice.icon:SetTexture(ValueOr(info and info.icon, RingDisplay.QUESTION_MARK))
end

local function ShowCount(slice, info)
  if info and info.kind == "item" then
    if info.countSecret then
      slice.count:SetText(info.count)
    else
      slice.count:SetText(tostring(info.count))
    end
    slice.count:Show()
  else
    slice.count:SetText("")
    slice.count:Hide()
  end
end

-- Hands a duration object to the cooldown widget. False when there's none, or the client can't take it.
local function ShowDurationObject(cooldown, object)
  if IsMissing(object) or type(cooldown.SetCooldownFromDurationObject) ~= "function" then
    return false
  end
  return (pcall(cooldown.SetCooldownFromDurationObject, cooldown, object))
end

local function ShowCooldown(slice, info)
  if info and info.start then
    slice.cooldown:SetCooldown(info.start, info.duration)
  elseif not (info and ShowDurationObject(slice.cooldown, info.cooldownObject)) then
    slice.cooldown:Clear()
  end
end

local function ShowGrey(slice, greyed)
  local shade = greyed and RingDisplay.GREY or 1
  slice.icon:SetDesaturated(greyed)
  slice.icon:SetVertexColor(shade, shade, shade)
  slice.greyed = greyed
end

--- Draws one entry in either display: its icon, count, cooldown swipe and greyed look. `slice` has
-- `icon`, `count` and `cooldown` widgets, and gets `greyed`. `info` is the EntryInfo result or nil.
-- Returns whether it's greyed. Safe in combat.
function RingDisplay.DrawEntry(slice, info)
  ShowIcon(slice, info)
  ShowCount(slice, info)
  ShowCooldown(slice, info)
  local greyed = RingDisplay.IsGreyed(info)
  ShowGrey(slice, greyed)
  return greyed
end

-- r, g, b of a colour object (GetRGB at call time), or the fallback.
local function ColorRGB(name, fallback)
  local color = _G[name]
  if type(color) == "table" and type(color.GetRGB) == "function" then
    local ok, r, g, b = pcall(color.GetRGB, color)
    if ok and type(r) == "number" and type(g) == "number" and type(b) == "number" then
      return r, g, b
    end
  end
  return fallback[1], fallback[2], fallback[3]
end

-- Label text and colour: gold, or grey for a greyed slice. Font string calls only. A secret name
-- goes straight to the label: it's never compared or tested.
local function ShowLabel(label, info, greyed)
  local text = ""
  if info then
    text = ValueOr(ValueOr(info.displayName, info.name), "")
  end
  label:SetText(text)
  if greyed then
    label:SetTextColor(ColorRGB("DISABLED_FONT_COLOR", FALLBACK_DISABLED))
  else
    label:SetTextColor(ColorRGB("NORMAL_FONT_COLOR", FALLBACK_NORMAL))
  end
end

-- Reads every entry's data into display.infos.
local function ReadInfos(display)
  for i = 1, RingMath.MAX_SLICES do
    display.infos[i] = i <= display.count and RingDisplay.EntryInfo(display.entries[i]) or nil
  end
end

--- Reads the entry data once and redraws the display in use: icons, counts, cooldowns and the
-- greyed look, plus the name labels and the highlight's grey (Ring style) or the center icon (Flyout
-- style). Safe in combat (textures, font strings and cooldown widgets only).
function RingDisplay.Update(ring)
  local display = ring.display
  if not display then
    return
  end
  ReadInfos(display)
  if display.style == "flyout" then
    ns.RingFlyout.Update(ring)
    return
  end
  for i = 1, display.count do
    local greyed = RingDisplay.DrawEntry(display.slices[i], display.infos[i])
    ShowLabel(display.labels[i], display.infos[i], greyed)
    if display.usesArt then
      display.slices[i].highlight:SetDesaturated(greyed)
    end
  end
end

-- True when `info` is a spell shown on cooldown and the game now says it has none.
local function CooldownEnded(info)
  if not info or info.kind ~= "spell"
      or not (info.start or info.onCooldown or not IsMissing(info.cooldownObject)) then
    return false
  end
  local cd = CallAPI("C_Spell", "GetSpellCooldown", info.id)
  return type(cd) == "table" and IsPlainFalse(cd.isActive)
end

-- True when `info` is a mount whose usable or ridden state isn't what was drawn. No data isn't a
-- change. MountInfo turns a secret into a fixed value, so one can't cause a redraw every time.
local function MountChanged(info)
  if not info or info.kind ~= "mount" then
    return false
  end
  local _, _, _, isUsable, _, _, isActive = RingDisplay.MountInfo(info.id)
  return isUsable ~= nil and (isUsable ~= info.usable or isActive ~= info.active)
end

--- Every CHANGE_POLL seconds, redraws an open ring if a spell's cooldown has ended or a mount's state
-- has changed, since no event is certain to fire then. A cooldown that starts isn't looked for: the
-- game says isOnGCD is only right during SPELL_UPDATE_COOLDOWN. Safe in combat.
function RingDisplay.CheckForChanges(ring, elapsed)
  local display = ring.display
  display.sinceCheck = (display.sinceCheck or 0) + (type(elapsed) == "number" and elapsed or 0)
  if display.sinceCheck < RingDisplay.CHANGE_POLL then
    return
  end
  display.sinceCheck = 0
  for i = 1, display.count do
    local info = display.infos[i]
    if CooldownEnded(info) or MountChanged(info) then
      RingDisplay.Update(ring)
      return
    end
  end
end

local function Select(display, index)
  local old = display.selected and display.slices[display.selected]
  if old then
    old.highlight:Hide()
  end
  display.selected = index
  local new = index and display.slices[index]
  if new then
    new.highlight:Show()
    ns.PlaySound(SOUNDS.highlight)
  end
end

--- Clears the highlight.
function RingDisplay.ResetHighlight(ring)
  local display = ring.display
  if not display then
    return
  end
  for _, slice in ipairs(display.slices) do
    slice.highlight:Hide()
  end
  display.selected = nil
end

-- The x, y of the stick the snippet reads, or nil (no controller, no such stick, odd data).
local function ReadStick()
  local pad = C_GamePad
  if type(pad) ~= "table" or type(pad.GetDeviceMappedState) ~= "function" then
    return nil
  end
  local ok, state = pcall(pad.GetDeviceMappedState)
  local sticks = ok and type(state) == "table" and state.sticks
  local ring = ns.Ring
  local index = ring and ring.GetStickIndex and ring.GetStickIndex()
  local stick = type(sticks) == "table" and index and sticks[index]
  if type(stick) ~= "table" or IsSecret(stick.x) or IsSecret(stick.y) then
    return nil
  end
  return stick.x, stick.y
end

--- The stick the snippet reads, as x, y (nil, nil without one). Read only; safe in combat. Ring.lua's
-- camera hold uses it too.
RingDisplay.ReadStick = ReadStick

-- The remembered aim (specs 026 and 043): Ring.GetFlickAim, looked up at call time. Nil when the
-- function is missing, raises, or returns anything but a slot. Read only.
local function FlickAim()
  local ring = ns.Ring
  local get = type(ring) == "table" and ring.GetFlickAim
  if type(get) ~= "function" then
    return nil
  end
  local ok, slot = pcall(get)
  if not ok or type(slot) ~= "number" or IsSecret(slot) then
    return nil
  end
  if slot >= 1 and slot <= RingMath.MAX_SLICES and slot % 1 == 0 then
    return slot
  end
  return nil
end

--- The slot (1 to 8, empty ones included) that using now would pick: the remembered aim
-- (Ring.GetFlickAim), which A or the flick's release will use, else the slot the stick points at: nil
-- inside the dead zone or with no readable stick.
-- Read only (no attributes, bindings or protected calls); safe in combat.
function RingDisplay.AimedSlot()
  local flick = FlickAim()
  if flick then
    return flick
  end
  local x, y = ReadStick()
  return RingMath.PickSlice(x, y, RingMath.DEAD_ZONE)
end

--- Moves the highlight to the aimed slice (AimedSlot: the remembered slot, else the live stick;
-- none inside the dead zone, on an empty slot or with no stick). Never sets attributes. Safe
-- in combat.
function RingDisplay.UpdateHighlight(ring)
  local display = ring.display
  if not display then
    return
  end
  local index
  if display.count >= 1 then
    index = RingDisplay.AimedSlot()
    if index and index > display.count then
      index = nil -- empty slot
    end
  end
  if index ~= display.selected then
    Select(display, index)
  end
end
