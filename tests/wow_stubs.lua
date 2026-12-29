-- Minimal fakes of the WoW Forever client API, plus a loader that runs the addon
-- the way the client does (TOC order, `addonName, ns` varargs).
--
-- Usage in a spec:
--   local wow = require("tests.wow_stubs")
--   local ns = wow.LoadAddon({ savedVariables = { SofaboundDB = {...} } })
--   wow.FireEvent("ADDON_LOADED", "Sofabound")
--   wow.AdvanceTime(5)        -- runs C_Timer.After callbacks that come due
--   wow.FinishAnimations()    -- completes every playing animation group
--   wow.InstallGamepadUI()    -- controller UI fakes + Blizzard's real TabIndicators.lua,
--                             -- loaded at test time from the local UI export (see
--                             -- M.BlizzardUIPath); returns false if the export is missing
--   wow.InstallSettings()     -- fake Blizzard Settings API (no dropdowns); assertions via
--                             -- wow.settingsUI
--                             -- (also CreateSettingsButtonInitializer and a hidden SettingsPanel frame)
--   wow.HasBlizzardUI()       -- tests needing the real component call pending() when false
--   wow.PressBumper("RIGHT")  -- a bumper press through Sofabound's override binding
--   wow.PressKey("PAD1")      -- any key through an override binding (down click, then up click)
--   wow.ReleaseKey("PAD2")    -- only the up click (a press that went elsewhere)
--   wow.KeyDown("PADDLEFT")   -- only the down click (a key held down; release with wow.ReleaseKey)
--   wow.MakeAuctionHouse()    -- fake AuctionHouseFrame with a BuyDialog (wow.MakeBuyDialog)
--   wow.MakeSearchBar(ah)     -- adds ah.SearchBar (spec 028): FavoritesSearchButton, SearchBox, SearchButton,
--                             -- FilterButton (+ ClearFiltersButton); shown only in the buy display modes;
--                             -- wow.SetSearchBarShown(ah, b); calls on its frames and the smart-navigation
--                             -- target setter, in order, in wow.ahSearchCalls
--   wow.MakeCommoditiesBuyFrame(ah)  -- adds ah.CommoditiesBuyFrame (commodity buy panel, spec 020);
--                             -- wow.SelectCommodity(ah, itemID, price), wow.TypeCommodityQuantity(ah, n),
--                             -- wow.SetCommoditySupply(ah, supply, unitPrice), wow.FireCommodityResults(ah, kind)
--   wow.MakeSellFrames(ah)    -- adds ah.CommoditiesSellFrame and ah.ItemSellFrame (spec 027), the popup list and
--                             -- reader and the multisell frame; wow.SetSellItem(ah, "commodity"|"item", count),
--                             -- wow.SetSellCount(panel, n), wow.TypeSellQuantity(panel, n),
--                             -- wow.SetStaticPopupShown(name, shown)
--   wow.MakeAuctionHouseLists(ah)  -- the AH's scroll lists (spec 021): returns lists by name, each with
--                             -- .ScrollBox/.ScrollBar.Track.Thumb/.rows; wow.SetAuctionHouseListShown(list, b),
--                             -- wow.SetListScroll(list, range, offset)
--   wow.MakeScrollFrameTarget(parent) -- a ScrollFrameTemplate ScrollFrame with .ScrollBar.Track.Thumb (spec 022);
--                             -- wow.SetScrollFrameRange(frame, range); calls recorded in frame.scrollCalls
--   wow.MakeMessageFrameTarget(parent) -- a ScrollingMessageFrame and a MinimalScrollBar beside it (returns
--                             -- both); wow.SetMessageFrameRange(smf, range); calls in smf.scrollCalls
--   wow.MakeSmartNavigation() -- fake of Blizzard's SmartNavigation (spec 021): GetCurrentButton,
--                             -- GetActiveFrame, rightStickScrolling and the wrapped SetScrollFrameForFrame
--                             -- (calls in wow.smartNavigationScrollCalls; refused in combat or under the
--                             -- Combat restriction, logged in wow.blocked); wow.SetSmartNavigationButton(b),
--                             -- wow.SetSmartNavigationScrolling(v), wow.SetSmartNavigationPanel(frame, present),
--                             -- wow.SetSmartNavigationActiveFrame(frame), wow.GetSmartNavigationPanel(frame);
--                             -- wow.smartNavigationReads / Calls / Writes; the wrapped HideCursor /
--                             -- ShowCursor (spec 027 F1): calls in wow.smartNavigationCursorCalls,
--                             -- wow.IsSmartNavigationCursorHidden(), wow.IsSmartNavigationShown(); the wrapped
--                             -- SetTargetButtonForFrame (spec 028): calls in wow.smartNavigationTargetCalls
--                             -- (and wow.ahSearchCalls), wow.GetSmartNavigationPanel(frame).targetButton
--   wow.InstallRestrictedActions() -- C_RestrictedActions.IsAddOnRestrictionActive and
--                             -- Enum.AddOnRestrictionType (spec 021 rev 2); wow.SetAddOnRestriction(type, v),
--                             -- wow.restrictionRaises, wow.restrictionReads
--   wow.inSecureClick         -- true while a SecureActionButtonTemplate "click" action runs
--   wow.RunClickCommand("SofaboundRing1")  -- the /click slash command (down defaults to false)
--   wow.SetStick(2, 0, 1)     -- right-stick state read by GetGamePadState / C_GamePad (1-based index)
--   wow.SticksReachGame(1, 0) -- movement, camera: whether each stick reaches the game (spec 023's rules)
--   wow.LoadXML(text)         -- registers an addon XML file's virtual templates; LoadAddon does this
--                             -- for each .xml file in the TOC (opts.skipFiles = { [file] = true } skips one)
--   wow.missingInheritedMakesPlain -- true: a template whose parent is missing makes a plain frame
--   wow.inputTransitions      -- frames that joined InputUtil's list (must stay empty)
--   wow.SetMacroConditions({ combat = true, ["@player"] = { dead = true } }) -- macro conditions that state
--                             -- drivers evaluate; a bare unit condition (dead, exists, ...) is the target's
--   wow.items[123] = { name = "Bread", icon = 1, count = 5 }   -- C_Item data (see M.items)
--   wow.spells[456] = { name = "Heal", icon = 2, known = true, usable = true, subtext = "Rank 2" } -- C_Spell data
--   wow.playerClass = "DRUID"; wow.forms = { 5487, 768 } -- class token (nil by default) and known forms' spell IDs
--   wow.bags[0] = { size = 16, [1] = 123 }  -- C_Container bag contents (item IDs by slot)
--   wow.mounts[7] = { name = "Swift Palomino", spellID = 23227, icon = 3, isCollected = true, isUsable = true }
--   wow.pets[1] = { guid = "BattlePet-0-1", speciesID = 40 }; wow.petSpecies[40] = { name = "Cat", icon = 4 }
--   wow.toys[5] = { name = "Toy", icon = 5, owned = true }; wow.toyFilter = { 5 }  -- C_ToyBox data
--   wow.professions = { 1, nil, 3 }; wow.professionInfo[1] = { name = "Mining", numSpells = 2, spellOffset = 10 }
--   wow.collectionWrites  -- forbidden collections setters that were called (must stay empty)
--   wow.petSummons        -- C_PetJournal.SummonPetByGUID calls: { guid, inCombat, secure } (spec 015 T6)
--   wow.mountSummons      -- C_MountJournal.SummonByID calls: { mountID, inCombat, secure }
--   wow.dismounts         -- Dismount() calls: { inCombat, secure }
--   wow.emotePerforms     -- C_ChatInfo.PerformEmote calls: { args = { ... }, n, inCombat, secure } (spec 030);
--                         -- wow.performEmoteResult is what it returns (default true)
--   wow.auras / auraCasters / players / groupGUIDs / playerGUID -- buffs and their casters (M.InstallAuras)
--   wow.spellbook.lines[1] = { name = "General", items = { { spellID = 5, name = "Heal" } } }
--   wow.InstallMacros()       -- macro API fakes incl. C_Macro.GetSelectedMacroIcon and DeleteMacro
--                             -- (wow.macros, wow.cursor, wow.FillAccountMacros(n), wow.FillCharacterMacros(n))
--   wow.InstallActionBar()    -- gamepad action bar slot API (spec 016): wow.actions[slot] = { type, id,
--                             -- texture }, wow.actionCalls (call log), wow.gamepadFirstSlot,
--                             -- wow.invalidActionSlots[slot] = true, wow.placeActionFails = true;
--                             -- name lookups: wow.flyouts[id] = { name, description, numSlots, isKnown },
--                             -- wow.outfits[id] = { name, icon }, wow.equipmentSets[id] = { name, icon };
--                             -- wow.uiErrors holds UIErrorsFrame:AddMessage and AddExternalErrorMessage
--                             -- calls (always installed; the latter with external = true, spec 032)
--   wow.MakeGamepadActionBar() -- read-only fakes of Blizzard's gamepad action bars (spec 023): .buttons.Top
--                             -- .Left[1] etc. for tests to change, wow.SetGamepadActiveBar("Left"), and
--                             -- wow.GamepadActionBarProblems() (a list that must stay empty)
--   wow.AddGamepadClicks()    -- adds those bars' clicks; wow.SetGamepadKey("PAD2", true) presses a key
--   wow.UseRealSecureHandlers() -- wraps and clicks run the export's SecureHandlers.lua; false without it
--   wow.wrapTainted = true    -- a wrap fails inside Blizzard's handler (only the error handler sees it)
--   wow.cvarsLoaded = true    -- Blizzard's bar buttons are fully set up before the addon loads
--   wow.cvars.GamePadStickAxisButtons = "1"  -- CVar values (C_CVar and GetCVar); wow.cvarSets logs
--                             -- C_CVar.SetCVar calls { name, value, inCombat } (spec 026)
--   wow.cvarValuesLoaded = false -- C_CVar.AreCVarsLoaded() returns false (default true; spec 026)
--   wow.MakeGameTooltip()     -- fake GameTooltip and GameTooltip_SetDefaultAnchor (spec 023): .calls,
--                             -- .text, .answers[name], .Take(owner, text), .Vanish(), and
--                             -- wow.GameTooltipProblems() (a list that must stay empty)
--   wow.MakeMinimap()         -- fake Minimap (spec 037): .raw (move, scale, hide it here), .proxy (what Sofabound
--                             -- sees) and .problems (writes, setters and hooks; must stay empty)
--   frame.stubCenter = { x, y } / frame.stubRect = { left, bottom, width, height } -- GetCenter / GetRect
--   wow.uiPanels.center = frame / wow.bagsOpen = true  -- window-open signals (GetUIPanel, IsAnyBagOpen)
--   wow.wraps / wow.secureActions / wow.drivers -- recorded SecureHandlerWrapScript calls, item/spell/toy/macro
--                             -- secure actions and registered state drivers (spec 008);
--                             -- macro text is recorded with type "macrotext"
--
-- Extend these stubs as features use more of the API. Keep them faithful to how
-- the real client behaves (e.g. return nil where the client can return nil).

local M = {}

local ADDON_NAME = "Sofabound"
local TOC_PATH = "Sofabound/Sofabound.toc"

-- Globals this module installs; cleared on each Reset so specs don't leak state.
local INSTALLED = {
  -- Flight map (spec 039; only after M.MakeTaxiMap()). Its frames are named globals.
  "NumTaxiNodes", "TaxiNodeGetType", "TaxiNodeName", "GetNumRoutes", "TaxiNodeCost", "TakeTaxiNode",
  "MoneyFormatterUtil", "GameTooltipMoneyFormat", "GetMoneyString", "GREEN_FONT_COLOR", -- set by specs
  "CreateFrame", "DEFAULT_CHAT_FRAME", "SlashCmdList", "InCombatLockdown",
  -- Error handler Core's event dispatch reports listener errors to (always installed).
  "geterrorhandler",
  "NORMAL_FONT_COLOR", "DISABLED_FONT_COLOR",
  -- Never installed, because their values aren't in the export. Tests set them, and Reset clears them.
  "HIGHLIGHT_FONT_COLOR", "VERY_LIGHT_GRAY_COLOR", "GAMEPAD_SMARTNAV_CURSOR_COLOR",
  "UnitClass", "GetNumShapeshiftForms", "GetShapeshiftFormInfo",
  "issecretvalue", "UnitFactionGroup", "C_ChatInfo", "GetTime", "GetBuildInfo", "UnitName", "hooksecurefunc",
  "wipe", "strsplit", "strtrim", "tinsert", "tremove", "C_Timer", "C_AddOns", "UIParent",
  -- Atlas lookup and the Buy dialog button-text globals (spec 007).
  "C_Texture", "AUCTION_HOUSE_DIALOG_BUY_NOW", "CANCEL", "OKAY", "ACCEPT",
  "SofaboundDB", "SofaboundCharDB", "SLASH_SOFABOUND1", "SLASH_SOFABOUND2", "Sofabound_OnAddonCompartmentClick",
  -- Controller UI; only present after M.InstallGamepadUI(). The two mixins are defined by
  -- Blizzard's TabIndicators.lua when it's loaded from the export.
  "GamepadTabIndicatorsMixin", "GamepadTabIndicatorButtonMixin", "GamepadMode", "EventRegistry",
  "C_InputInterfaceStyle", "Enum", "PanelTemplates_GetSelectedTab", "GlueTemplates_GetSelectedTab",
  "InGlue", "SmartNavigation_MarkFrameIgnored", "GAMEPAD_SHOULDER_LEFT", "GAMEPAD_SHOULDER_RIGHT",
  -- Override bindings (always installed) and input icons (only after M.InstallInputIcons()).
  "SetOverrideBindingClick", "ClearOverrideBindings", "GetBindingAction", "GetBindingKey",
  -- Secure handlers, state drivers and gamepad state (spec 008; always installed).
  "C_GamePad", "SecureHandlerWrapScript", "SecureHandlerExecute", "SecureHandlerSetFrameRef",
  "RegisterStateDriver", "UnregisterStateDriver",
  -- Item and spell data driven by M.items / M.spells (spec 008; always installed).
  "C_Item", "C_Spell", "C_SpellBook",
  -- Collections and professions driven by M.mounts / M.pets / M.toys / M.professions (spec 015;
  -- always installed, empty by default).
  "C_MountJournal", "C_PetJournal", "C_ToyBox", "C_ToyBoxInfo", "Dismount", "PlayerHasToy", "GetProfessions",
  "GetProfessionInfo",
  -- Bags (spec 008 T8; always installed, empty by default) and the macro API (only after
  -- M.InstallMacros()).
  "C_Container", "NUM_BAG_SLOTS", "GetInventoryItemID", "INVSLOT_FIRST_EQUIPPED", "INVSLOT_LAST_EQUIPPED",
  "Constants", "CreateMacro", "EditMacro", "GetMacroIndexByName",
  "GetMacroInfo", "GetNumMacros", "PickupMacro",
  -- Spec 009 additions to the macro fakes (only after M.InstallMacros()).
  "C_Macro", "DeleteMacro",
  -- Cursor clearing and the error frame (spec 016; always installed) and the gamepad action bar
  -- slot API (only after M.InstallActionBar()). C_Cursor.GetCursorItem (spec 029; always installed,
  -- driven by M.SetCursorItem).
  "ClearCursor", "UIErrorsFrame", "RED_FONT_COLOR", "C_Cursor",
  "C_GamepadUI", "C_ActionBar", "PlaceAction", "PickupAction", "GetActionInfo",
  -- Name lookups for flyout, outfit and equipment set slots (only after M.InstallActionBar()).
  "GetFlyoutInfo", "C_Flyout", "C_TransmogOutfitInfo", "C_EquipmentSet", "PetHasActionBar",
  -- Window-open signals the rings read (spec 008; always installed, all closed by default).
  -- WorldMapFrame is absent unless a test creates a frame with that name.
  "GetUIPanel", "UISpecialFrames", "IsAnyBagOpen",
  -- CVar reads driven by M.cvars / M.cvarDefaults (spec 020 T4; always installed, empty by default).
  "GetCVar", "GetCVarDefault", "GetCVarNumberOrDefault",
  -- C_CVar.GetCVar / SetCVar on the same tables (spec 026 T1; always installed). SetCVar calls go to M.cvarSets.
  "C_CVar",
  -- Sounds (spec 023 T4; always installed; every PlaySound is recorded in M.sounds).
  "PlaySound", "SOUNDKIT",
  -- The Settings window's greyed color and title font (spec 038; always installed).
  "GRAY_FONT_COLOR", "GameFontHighlightHuge",
  "InputIconTextureSetUtility", "InputIconTextureState", "InputDeviceIconVariant",
  "GAMEPAD_STICK_RIGHT_VERTICAL",
  -- Settings API; only present after M.InstallSettings() (spec 011 adds the button initializer and
  -- the Options window frame). HideUIPanel is always installed.
  "Settings", "CreateSettingsListSectionHeaderInitializer", "CreateSettingsButtonInitializer",
  "SettingsPanel", "HideUIPanel",
  -- Cursor and mouse reads (spec 018; always installed).
  "GetCursorInfo", "GetCursorPosition", "IsMouseButtonDown",
  -- Key state driven by M.SetKeyDown (spec 023; always installed).
  "IsKeyDown", "C_XMLUtil", "Square",
  -- Auction House fakes; only present after M.MakeAuctionHouse() (the popup list and reader and the
  -- multisell frame after M.MakeSellFrames(ah), spec 027 T3).
  "C_AuctionHouse", "AuctionHouseFrame", "AUCTION_HOUSE_STATIC_POPUPS", "StaticPopup_Visible",
  "AuctionHouseMultisellProgressFrame",
  -- Whether any pop-up is shown (always installed), and Blizzard's own What's New window, which tests set (spec 041).
  "StaticPopup_IsAnyDialogShown", "SplashFrame",
  -- Blizzard's smart-navigation frame; only present after M.MakeSmartNavigation() (spec 021).
  "SmartNavigation",
  -- Blizzard's gamepad action bars; only present after M.MakeGamepadActionBar() (spec 023).
  "GamepadMainActionBarFrame",
  -- Blizzard's shared tooltip; only present after M.MakeGameTooltip() (spec 023 T6).
  "GameTooltip", "GameTooltip_SetDefaultAnchor", "GameTooltipDefaultContainer",
  -- Blizzard's minimap; only present after M.MakeMinimap() (spec 037).
  "Minimap",
  -- Club and guild API watches; only present after M.MakeCommunitiesFrame() (spec 022). The frame
  -- itself is a named frame, cleared with the others.
  "C_Club", "C_ClubFinder", "C_GuildInfo", "GuildRoster",
  -- Addon restriction state; only present after M.InstallRestrictedActions() (spec 021 rev 2).
  "C_RestrictedActions",
  -- The player's buffs and who cast them (spec 040; always installed except canaccesstable, which tests set).
  "C_UnitAuras", "C_PartyInfo", "GetPlayerInfoByGUID", "UnitGUID", "canaccesstable",
}

M.frames = {}          -- every frame created via CreateFrame
M.chat = {}            -- every message sent to DEFAULT_CHAT_FRAME
M.inCombat = false     -- toggle to simulate combat lockdown
M.time = 0             -- value returned by GetTime()
M.timers = {}          -- pending C_Timer.After callbacks: { due, seq, fn }
M.animationGroups = {} -- every group created via CreateAnimationGroup
M.loadedAddOns = {}    -- addon names C_AddOns.IsAddOnLoaded reports as loaded (tests set these)
M.bindingCalls = {}    -- GamepadMode binding activations: { kind, group, inCombat }
M.bindingGroupsCreated = 0
M.activeBindingGroups = {} -- binding groups currently activated, oldest first
M.inputStyle = "Mkb"
M.overrideBindings = {} -- owner -> key -> { button, mouse, priority }
M.overrideCalls = {}    -- every SetOverrideBindingClick/ClearOverrideBindings: { kind, owner, key, button, inCombat }
M.blocked = {}          -- protected calls made in combat (the client's ADDON_ACTION_BLOCKED); not applied
M.secureClicks = {}     -- every click delegated by a secure "click" action: { button, target, mouse, inCombat }
M.inSecureClick = false -- true while a secure "click" action is clicking its clickbutton
M.auctionHouseAPIReads = {} -- every C_AuctionHouse key read since MakeAuctionHouse (Sofabound's reads only)
M.auctionHouseFunctions = {} -- C_AuctionHouse functions with set answers (else a no-op); see MakeCommoditiesBuyFrame
M.shownPopups = {} -- AH popup names StaticPopup_Visible reports as shown (MakeSellFrames, SetStaticPopupShown)
M.clubAPIReads = {} -- C_Club / C_ClubFinder / C_GuildInfo key reads and GuildRoster calls (MakeCommunitiesFrame)
M.actionButtonUseKeyDown = true -- the ActionButtonUseKeyDown CVar (used when useOnKeyDown is unset)
M.wraps = {}            -- every SecureHandlerWrapScript: { frame, script, header, pre, post }
M.secureActions = {}    -- item/spell/toy/macro secure actions that fired: { type, value, button, down, inCombat }
M.gamepadState = nil    -- what GetGamePadState / C_GamePad.GetDeviceMappedState return (nil = no controller)
M.macroConditions = {}  -- macro conditions state drivers read, e.g. { combat = true } (see M.SetMacroConditions)
M.drivers = {}          -- registered state drivers, oldest first: { frame, state, values }
M.stickConfigNames = { [0] = "Movement", [1] = "Camera" } -- C_GamePad.StickIndexToConfigName by 0-based index
-- Item data C_Item reads, by item ID: { name, icon, count, cached, cooldown = { start, duration, enable } }.
-- `cached = false` makes the name and icon nil (not loaded yet). Missing items: no name/icon, count 0.
-- Window-open signals (spec 008). GetUIPanel(key) returns M.uiPanels[key] for the five panel
-- areas (nil otherwise); IsAnyBagOpen() returns M.bagsOpen.
M.uiPanels = {}
M.bagsOpen = false
M.uiPanelCalls = {}      -- every HideUIPanel call: { kind = "hide", frame, inCombat, hidden }
-- Template names CreateFrame treats as missing on this client (raises "Couldn't find inherited node",
-- also inside a comma list), so tests can take a known template away (spec 013 AC7). Reset clears it.
M.missingTemplates = {}
-- Keys removed from a frame right after a template is applied, by template name, e.g.
-- { ButtonFrameTemplate = { SetPortraitToAsset = true } }: a template that loads on some client
-- but lacks a method or child (spec 013 T1 review). Reset clears it.
M.templateOmits = {}
-- Virtual templates from addon XML files, by name (see M.LoadXML), and the camera hold's fakes (spec
-- 023; see ApplyRadialWheelTemplate). Reset clears them.
M.xmlTemplates = {}
M.inputTransitions = {}                -- frames whose template OnLoad joined InputUtil's list
M.radialButtonHides = 0                -- times the fake cancel button's OnHide ran
M.missingInheritedMakesPlain = false   -- see TemplateKnown
M.settingsPanelHides = 0 -- times the fake SettingsPanel's OnHide ran (Blizzard's runs Flush/SaveBindings)

M.items = {}
M.spellLoadRequests = {} -- spell IDs passed to C_Spell.RequestLoadSpellData, in order
M.itemLoadRequests = {} -- item IDs passed to C_Item.RequestLoadItemDataByID, in order
-- Spell data C_Spell / C_SpellBook read, by spell ID: { name, icon, known, usable, cooldown = info,
-- cooldownObject }. `cooldown` is a SpellCooldownInfo table returned as is; missing: an inactive
-- cooldown. `cooldownObject` is what GetSpellCooldownDuration returns.
M.spells = {}
-- Bag contents C_Container reads: M.bags[bagIndex] = { size = <slots>, [slot] = itemID }.
M.bags = {}
-- Worn gear GetInventoryItemID reads (spec 031): M.inventory[slot] = itemID. Reset clears it.
M.inventory = {}
-- Spell book C_SpellBook reads (spec 011 T8): M.spellbook = { lines = { { name, shouldHide, offSpecID,
-- items = { { spellID, name, icon, itemType = "spell"|"futurespell"|"petaction"|"flyout", isPassive,
-- isOffSpec } } } } }. Slot indexes run on across lines (itemIndexOffset = items before the line).
-- M.spellbook.pet = { { spellID = <pet action ID>, name, icon } } is the pet bank (spec 033).
M.spellbook = { lines = {} }
-- Collections and professions (spec 015; see the Collections section below).
M.mounts, M.pets, M.petSpecies, M.toys, M.toyFilter = {}, {}, {}, {}, {}
M.toyDefaultFilters = true
M.professions, M.professionInfo = {}, {}
M.collectionWrites = {} -- every forbidden collections writer called: "C_ToyBox.SetFilterString", ...
M.petSummons = {}       -- every C_PetJournal.SummonPetByGUID call: { guid, inCombat, secure }
M.dismounts = {}        -- every Dismount() call: { inCombat, secure }
M.mountSummons = {}     -- every C_MountJournal.SummonByID call: { mountID, inCombat, secure }
-- Macros (after M.InstallMacros): { account = { {name, icon, body, perCharacter}... }, character = {...} },
-- each list sorted by name. M.cursor is what PickupMacro put on the cursor ({ kind, index, name }).
M.macros = { account = {}, character = {} }
-- Every CreateMacro/EditMacro/DeleteMacro that went through: { kind, name|index, icon, body }.
M.macroCalls = {}
M.cursor = nil
-- Pointer state (spec 018): GetCursorPosition's values, the buttons IsMouseButtonDown reports down
-- (name -> true) and the frames the pointer is over (IsMouseOver; set with M.SetMouseOver).
M.cursorX, M.cursorY, M.mouseDown, M.mouseOver = 0, 0, {}, {}
M.keysDown = {} -- the keys IsKeyDown reports down (name -> true; set with M.SetKeyDown)
M.keyReads = {} -- every IsKeyDown call: { key, excludeBindingState, inCombat }
-- The keys of each binding command, for GetBindingKey: command -> { key1, key2 }.
M.bindingKeys = {}
M.cvars, M.cvarDefaults = {}, {} -- CVar values / defaults by name, strings (see InstallCVars)
M.cvarSets = {} -- C_CVar.SetCVar calls: { name, value, inCombat }
M.sounds = {} -- every PlaySound call: { id, inCombat } (spec 023 T4, see the install in Reset)
-- The fake SmartNavigation's log (spec 021; see M.MakeSmartNavigation): every key read (in order),
-- every call to a method other than GetCurrentButton / GetActiveFrame / SetScrollFrameForFrame, and
-- every write. Those calls and writes also raise. SetScrollFrameForFrame calls go to
-- M.smartNavigationScrollCalls instead: { frame, box, inCombat, refused }.
M.smartNavigationReads, M.smartNavigationCalls, M.smartNavigationWrites = {}, {}, {}
M.smartNavigationScrollCalls = {}
-- HideCursor / ShowCursor calls (spec 027 F1): { method, arg, inCombat, refused }.
M.smartNavigationCursorCalls = {}
-- The FrameControlsManager's wrapped calls and Blizzard's navigation keys (spec 038 F1; see M.AddPopupCalls and
-- M.SetGamepadFocus).
M.managerCalls, M.navigationBinds = {}, false
-- The fake's state (MakeSmartNavigation): currentButton, rightStickScrolling, activeFrame and panels
-- (frame -> { currentScrollFrame }).
local smartNavState = nil
-- Addon restrictions (spec 021 rev 2; see M.InstallRestrictedActions): the value
-- IsAddOnRestrictionActive returns per type (nil until installed), every read { type }, and
-- M.restrictionRaises = true makes the function raise.
local restrictionState = nil
M.restrictionReads, M.restrictionRaises = {}, false
-- Gamepad action bar slots (spec 016; see the Action bar section): storage slot -> { type, id,
-- texture, subType }, the call log, the error frame's messages and the configurable C_GamepadUI.
M.actions = {}
M.actionCalls = {}  -- every ClearCursor/PickupMacro/PlaceAction/PickupAction: { kind, arg, inCombat }
M.uiErrors = {}     -- every UIErrorsFrame:AddMessage { text, r, g, b, a } and AddExternalErrorMessage
                    -- { text, r, g, b, a = 1, external = true } (spec 032)
M.gamepadFirstSlot = 157
-- The possess bar's first slot number. Assumed: the export doesn't give the number, only that it's 1 or more.
M.gamepadFirstPetSlot = 11
M.invalidActionSlots = {} -- storage slots IsValidGamepadActionStorageSlotIndex rejects
M.placeActionFails = false -- true: PlaceAction does nothing (a client-side refusal)
M.petHasActionBar = false -- what PetHasActionBar answers (spec 033)

-- Atlas names C_Texture.GetAtlasInfo knows (tests add or remove names); Reset restores the default.
local FOOTER_ATLASES = { "gamepad-footer-slot-bg", "gamepad-footer-slot-frameneutral" }
local function DefaultAtlases()
  local set = {}
  for _, atlas in ipairs(FOOTER_ATLASES) do set[atlas] = true end
  return set
end
M.knownAtlases = DefaultAtlases()
M.missingTextures = {} -- texture paths SetTexture answers false for (path -> true)
M.radialMissing = false -- true: textures made from now on have no SetRadialProgressBarPercent

local timerSeq = 0
local bindingSeq = 0 -- order of SetOverrideBindingClick calls (same-priority ties: last set wins)
-- binding record -> its sequence number; kept off the record so wow.overrideBindings stays as it was.
local bindingOrder = setmetatable({}, { __mode = "k" })
local namedGlobals = {} -- names set in _G by CreateFrame/CreateFontString; cleared on Reset

local function SetNamedGlobal(name, object)
  if name then
    _G[name] = object
    namedGlobals[#namedGlobals + 1] = name
  end
end

--- Protected frames (SecureActionButtonTemplate) can't be changed by addon code in combat: the
--  call is recorded in M.blocked (the client's ADDON_ACTION_BLOCKED) and not applied.
-- > 0 while secure code runs (a snippet, a handle method, a state driver): such code may change
-- protected frames in combat, so Blocked lets it through. Insecure handlers it triggers (OnShow
-- on a child, say) run with it set back to 0, like the client's taint boundary.
local secureDepth = 0

local function RestoreDepth(saved, ok, ...)
  secureDepth = saved
  if not ok then error((...), 0) end
  return ...
end
--- Runs fn as insecure code (depth 0), restoring the depth afterwards even if fn raises.
local function InsecureCall(fn, ...)
  local saved = secureDepth
  secureDepth = 0
  return RestoreDepth(saved, pcall(fn, ...))
end

local Secure = {} -- hooks into the secure-handler section further down (set once it's defined)

local function Blocked(frame, method)
  if not (frame.protected and M.inCombat) or secureDepth > 0 then return false end
  M.blocked[#M.blocked + 1] = { kind = method, frame = frame, inCombat = true }
  return true
end

---------------------------------------------------------------------------
-- Region methods shared by frames and font strings
---------------------------------------------------------------------------
local Region = {}

--- Normalizes like the client: SetPoint(point), SetPoint(point, x, y),
--  SetPoint(point, relativeTo[, relativePoint[, x, y]]). Missing relativeTo is the
--  parent, missing relativePoint repeats point, missing offsets are 0.
function Region:SetPoint(point, a2, a3, a4, a5)
  if Blocked(self, "SetPoint") then return end
  local relativeTo, relativePoint, x, y
  if type(a2) == "number" then
    relativeTo, relativePoint, x, y = self.parent, point, a2, a3
  elseif type(a3) == "number" then
    relativeTo, relativePoint, x, y = a2 or self.parent, point, a3, a4
  else
    relativeTo, relativePoint, x, y = a2 or self.parent, a3 or point, a4, a5
  end
  -- Like the client, a point with the same name replaces the earlier one.
  local entry = { point, relativeTo, relativePoint, x or 0, y or 0 }
  for i, existing in ipairs(self.points) do
    if existing[1] == point then
      self.points[i] = entry
      return
    end
  end
  self.points[#self.points + 1] = entry
end
--- Records the region to fill (the parent when omitted).
function Region:SetAllPoints(relativeTo)
  if Blocked(self, "SetAllPoints") then return end
  self.allPoints = relativeTo or self.parent
end
function Region:ClearAllPoints()
  if Blocked(self, "ClearAllPoints") then return end
  self.points, self.allPoints = {}, nil
end
function Region:GetNumPoints() return #self.points end
function Region:GetPoint(index) return unpack(self.points[index or 1] or {}) end
function Region:Show() self.shown = true end
function Region:Hide() self.shown = false end
function Region:IsShown() return self.shown end
function Region:IsForbidden() return self.forbidden == true end -- tests set frame.forbidden
--- Like the client's SetShown(shown): Show() or Hide() (so frames fire OnShow/OnHide).
function Region:SetShown(shown)
  if shown then self:Show() else self:Hide() end
end
--- Shown, and every parent shown (like the client).
function Region:IsVisible()
  if not self.shown then return false end
  local parent = self.parent
  if parent and not parent:IsVisible() then return false end
  return true
end
function Region:GetName() return self.name end
function Region:SetID(id) self.id = id end
function Region:GetID() return self.id or 0 end
function Region:SetAlpha(alpha) self.alpha = alpha end
function Region:GetAlpha() return self.alpha end
function Region:GetParent() return self.parent end
function Region:SetSize(width, height) self.width, self.height = width, height end
function Region:SetWidth(width) self.width = width end
function Region:SetHeight(height) self.height = height end
function Region:GetSize() return self.width, self.height end
function Region:GetWidth() return self.width end
function Region:GetHeight() return self.height end
--- GetCenter() -> x, y and GetRect() -> left, bottom, width, height
--  (SimpleScriptRegionAPIDocumentation.lua:145, :193), in the region's own units. Both are
--  MayReturnNothing. The stub has no geometry: they return what a test puts in region.stubCenter
--  ({ x, y }) or region.stubRect ({ left, bottom, width, height }), or nothing when that's unset.
function Region:GetCenter()
  if self.stubCenter then return self.stubCenter[1], self.stubCenter[2] end
end
function Region:GetRect()
  if self.stubRect then return unpack(self.stubRect, 1, 4) end
end

---------------------------------------------------------------------------
-- Animations
---------------------------------------------------------------------------
local Animation = {}
Animation.__index = Animation

function Animation:SetFromAlpha(alpha) self.fromAlpha = alpha end
function Animation:SetToAlpha(alpha) self.toAlpha = alpha end
function Animation:GetFromAlpha() return self.fromAlpha end
function Animation:GetToAlpha() return self.toAlpha end
function Animation:SetDuration(seconds) self.duration = seconds end
function Animation:GetDuration() return self.duration end
function Animation:SetStartDelay(seconds) self.startDelay = seconds end
function Animation:GetStartDelay() return self.startDelay end
function Animation:SetOrder(order) self.order = order end
function Animation:GetOrder() return self.order end
--- SetSmoothing (SimpleAnimAPIDocumentation.lua:386), recorded. Its values are strings: Blizzard's Lua
--  passes "IN" (Blizzard_HelpPlate.lua:57), and its XML also uses "IN_OUT" (SmartNavigation.xml:21).
function Animation:SetSmoothing(smoothing) self.smoothing = smoothing end
function Animation:GetSmoothing() return self.smoothing end
--- SetOffset(offsetX, offsetY) (SimpleAnimTranslationAPIDocumentation.lua:24): recorded, but nothing
--  moves here. Only a Translation has it on the client, so the others raise.
function Animation:SetOffset(x, y)
  assert(self.animType == "Translation", "SetOffset: only a Translation has it")
  assert(type(x) == "number" and type(y) == "number", "SetOffset: needs two numbers")
  self.offset = { x, y }
end
function Animation:GetOffset() return unpack(self.offset or { 0, 0 }) end
function Animation:GetParent() return self.group end
function Animation:GetObjectType() return self.animType end

local AnimationGroup = {}
AnimationGroup.__index = AnimationGroup

function AnimationGroup:CreateAnimation(animType)
  local anim = setmetatable({
    animType = animType, group = self, duration = 0, startDelay = 0, order = 1,
  }, Animation)
  self.animations[#self.animations + 1] = anim
  return anim
end

function AnimationGroup:Play()
  self.playing = true
  self.playStart = M.time
  local onPlay = self.scripts.OnPlay
  if onPlay then onPlay(self) end
end

function AnimationGroup:Stop()
  if not self.playing then return end
  self.playing = false
  local onStop = self.scripts.OnStop
  if onStop then onStop(self, true) end
end

function AnimationGroup:IsPlaying() return self.playing end
--- SetLooping(loopType) and GetLooping (SimpleAnimGroupAPIDocumentation.lua:316, :103): "NONE" (the
--  default here), "REPEAT" or "BOUNCE". A looping group plays until Stop, so AdvanceTime and
--  FinishAnimations skip it, and OnLoop isn't modeled. What the client does with a playing group when
--  its frame is hidden isn't in the export. Here it keeps playing, so a test can tell whether
--  Sofabound stopped it.
function AnimationGroup:SetLooping(loopType)
  assert(loopType == "NONE" or loopType == "REPEAT" or loopType == "BOUNCE", "SetLooping: unknown type")
  self.looping = loopType
end
function AnimationGroup:GetLooping() return self.looping or "NONE" end
function AnimationGroup:SetScript(name, fn) self.scripts[name] = fn end
function AnimationGroup:GetScript(name) return self.scripts[name] end
function AnimationGroup:SetToFinalAlpha(keep) self.toFinalAlpha = keep and true or false end
function AnimationGroup:IsSetToFinalAlpha() return self.toFinalAlpha end
function AnimationGroup:GetParent() return self.owner end
function AnimationGroup:GetAnimations() return unpack(self.animations) end

function Region:CreateAnimationGroup()
  local group = setmetatable({
    owner = self, animations = {}, scripts = {}, playing = false, toFinalAlpha = false,
  }, AnimationGroup)
  M.animationGroups[#M.animationGroups + 1] = group
  return group
end

--- Applies the owner's final alpha (if SetToFinalAlpha) from the Alpha animation
--  that ends last (highest order, then latest in creation order).
local function ApplyFinalAlpha(group)
  local final
  for _, anim in ipairs(group.animations) do
    if anim.animType == "Alpha" and anim.toAlpha ~= nil
      and (final == nil or anim.order >= final.order) then
      final = anim
    end
  end
  if final then group.owner:SetAlpha(final.toAlpha) end
end

--- Total play time of a group: animations run in order groups; within one order
--  the longest startDelay + duration wins, and the orders run back to back.
local function GroupDuration(group)
  local perOrder = {}
  for _, anim in ipairs(group.animations) do
    local length = (anim.startDelay or 0) + (anim.duration or 0)
    if length > (perOrder[anim.order] or 0) then perOrder[anim.order] = length end
  end
  local total = 0
  for _, length in pairs(perOrder) do total = total + length end
  return total
end

local function GroupEndTime(group)
  return group.playStart + GroupDuration(group)
end

--- Completes one playing group the way the client does when it runs to the end.
local function FinishGroup(group)
  group.playing = false
  if group.toFinalAlpha then ApplyFinalAlpha(group) end
  local onFinished = group.scripts.OnFinished
  if onFinished then onFinished(group, false) end
end

--- Test helper: completes every playing animation group that doesn't loop right away, as if its
--  full duration had elapsed, and fires OnFinished(group, false) on each.
--  wow.AdvanceTime also finishes groups once their duration has elapsed.
function M.FinishAnimations()
  local playing = {}
  for _, group in ipairs(M.animationGroups) do
    if group.playing and group:GetLooping() == "NONE" then playing[#playing + 1] = group end
  end
  for _, group in ipairs(playing) do
    if group.playing then FinishGroup(group) end
  end
end

---------------------------------------------------------------------------
-- Font strings
---------------------------------------------------------------------------
local Texture = setmetatable({}, { __index = Region })
Texture.__index = Texture
-- An atlas, a file and a solid colour each replace the other two, like the client.
--- SetAtlas(atlas[, useAtlasSize[, filterMode[, resetTexCoords[, wrapModeHorizontal[,
--  wrapModeVertical]]]]]) (SimpleTextureBaseAPIDocumentation.lua:368-383). Records the atlas,
--  useAtlasSize as passed (the docs default it to false), and the wrap modes in wrapHorizontal and
--  wrapVertical. The wrap modes have no default, so leaving them out records nil. The docs don't
--  say whether the client then keeps the old ones, so callers must pass them every time.
--  filterMode and resetTexCoords aren't recorded.
function Texture:SetAtlas(atlas, useAtlasSize, _, _, wrapModeHorizontal, wrapModeVertical)
  self.atlas, self.useAtlasSize = atlas, useAtlasSize
  self.wrapHorizontal, self.wrapVertical = wrapModeHorizontal, wrapModeVertical
  self.texture, self.colorTexture = nil, nil
end
--- Records the colour.
function Texture:SetColorTexture(r, g, b, a)
  self.colorTexture = { r, g, b, a }
  self.atlas, self.texture = nil, nil
end
--- SetTexture(fileID or path[, wrapModeHorizontal[, wrapModeVertical]]) -> success
--  (SimpleTextureBaseAPIDocumentation.lua:604-620): records them like SetAtlas (nil clears the texture).
--  False only for a path in M.missingTextures; when the client answers false isn't in the docs.
function Texture:SetTexture(texture, wrapModeHorizontal, wrapModeVertical)
  self.texture = texture
  self.wrapHorizontal, self.wrapVertical = wrapModeHorizontal, wrapModeVertical
  self.atlas, self.colorTexture = nil, nil
  return not (texture ~= nil and M.missingTextures[texture])
end
--- SetHorizTile(tiling) / SetVertTile(tiling) (SimpleTextureBaseAPIDocumentation.lua:451, :647) and
--  their getters: recorded, default false. Blizzard's border code sets them before SetAtlas
--  (Blizzard_SharedXML/NineSlice.lua, SetupPieceVisuals), so here SetAtlas keeps them.
function Texture:SetHorizTile(tiling) self.horizTile = tiling and true or false end
function Texture:SetVertTile(tiling) self.vertTile = tiling and true or false end
function Texture:GetHorizTile() return self.horizTile == true end
function Texture:GetVertTile() return self.vertTile == true end
function Texture:GetTexture() return self.texture end
--- SetTexCoord(left, right, top, bottom) (SimpleTextureBaseAPIDocumentation.lua:580). The docs name
--  the last two "bottom, top", but the client takes them in the XML TexCoords order (top, bottom),
--  as Blizzard's callers do (e.g. Blizzard_AchievementUI.lua). Recorded as { left, right, top,
--  bottom }. The 8-number corner form isn't modeled (raises).
function Texture:SetTexCoord(left, right, top, bottom, ...)
  if select("#", ...) > 0 then error("SetTexCoord: the 8-number form isn't modeled", 2) end
  self.texCoord = { left, right, top, bottom }
end
function Texture:GetAtlas() return self.atlas end
--- SetDrawLayer(layer[, sublevel]) (SimpleRegionAPIDocumentation.lua:147; sublevel defaults to 0):
--  recorded where CreateTexture records them.
function Texture:SetDrawLayer(layer, sublevel) self.layer, self.sublevel = layer, sublevel or 0 end
function Texture:SetBlendMode(mode) self.blendMode = mode end
function Texture:SetDesaturated(desaturated) self.desaturated = desaturated and true or false end
function Texture:IsDesaturated() return self.desaturated == true end
function Texture:SetVertexColor(r, g, b, a) self.vertexColor = { r, g, b, a or 1 } end
function Texture:GetVertexColor() return unpack(self.vertexColor or { 1, 1, 1, 1 }) end
--- SetRadialProgressBarPercent(percent) (SimpleTextureBaseAPIDocumentation.lua:493, a non-nil
--  normalizedValue): records it in radialPercent and refuses a non-number. Textures made while
--  M.radialMissing is true have no such method, as a client without the call.
function Texture:SetRadialProgressBarPercent(percent)
  if type(percent) ~= "number" then error("SetRadialProgressBarPercent: percent must be a number", 2) end
  self.radialPercent = percent
end
--- Like the client's SetRotation(radians): counter-clockwise radians.
function Texture:SetRotation(radians) self.rotation = radians end
function Texture:GetRotation() return self.rotation or 0 end
--- SetScale(scale) and GetScale (SimpleRegionAPIDocumentation.lua:179, :52): recorded only. The client
--  also scales the texture's size and anchor offsets. Blizzard scales textures from Lua too
--  (POIButton.lua:22).
function Texture:SetScale(scale)
  assert(type(scale) == "number" and scale > 0, "SetScale: scale must be above 0")
  self.scale = scale
end
function Texture:GetScale() return self.scale or 1 end
function Texture.GetObjectType() return "Texture" end
--- Like the client's AddMaskTexture(mask) / RemoveMaskTexture(mask): a mask must be a MaskTexture
--  (raises otherwise); the list is kept in `masks`.
function Texture:AddMaskTexture(mask)
  if type(mask) ~= "table" or mask.objectType ~= "MaskTexture" then
    error("AddMaskTexture: expected a MaskTexture", 2)
  end
  self.masks = self.masks or {}
  for _, existing in ipairs(self.masks) do
    if existing == mask then return end
  end
  self.masks[#self.masks + 1] = mask
end
function Texture:RemoveMaskTexture(mask)
  for i, existing in ipairs(self.masks or {}) do
    if existing == mask then table.remove(self.masks, i) return end
  end
end

local FontString = setmetatable({}, { __index = Region })
FontString.__index = FontString

function FontString:SetText(text) self.text = text end
function FontString:GetText() return self.text end
--- A fixed 6 per character (0 for nil or empty), so tests can predict layouts.
function FontString:GetStringWidth()
  if type(self.text) ~= "string" then return 0 end
  return 6 * #self.text
end
--- GetStringHeight (SimpleFontStringAPIDocumentation.lua:325): one line of 12 here, 0 for no text. Fonts
--  and wrapping aren't modeled.
function FontString:GetStringHeight()
  return self:GetStringWidth() > 0 and 12 or 0
end
function FontString:SetMaxLines(n) self.maxLines = n end
function FontString:GetMaxLines() return self.maxLines or 0 end
function FontString:SetFontObject(fontObject) self.fontObject = fontObject end
function FontString:GetFontObject() return self.fontObject end
function FontString:SetJustifyH(justify) self.justifyH = justify end
function FontString:GetJustifyH() return self.justifyH end
function FontString:SetJustifyV(justify) self.justifyV = justify end
function FontString:GetJustifyV() return self.justifyV end
--- SetSpacing / GetSpacing (SimpleFontStringAPIDocumentation.lua:654, :312): the room between lines.
function FontString:SetSpacing(spacing) self.spacing = spacing end
function FontString:GetSpacing() return self.spacing or 0 end
function FontString:SetWordWrap(wrap) self.wordWrap = wrap and true or false end
function FontString:CanWordWrap() return self.wordWrap ~= false end
function FontString:SetTextColor(r, g, b, a) self.textColor = { r, g, b, a } end
function FontString:GetTextColor() return unpack(self.textColor) end
function FontString:GetObjectType() return self.objectType end

---------------------------------------------------------------------------
-- Frames
---------------------------------------------------------------------------
local Frame = setmetatable({}, { __index = Region })
Frame.__index = Frame

function Frame:RegisterEvent(event)
  self.events[event] = true
  if self.eventUnits then self.eventUnits[event] = nil end
end
--- RegisterUnitEvent(eventName, units...) (SimpleFrameAPIDocumentation.lua:1064-1080): returns registered.
--  M.FireEvent then only fires the event for those units (its first argument).
function Frame:RegisterUnitEvent(event, ...)
  assert(type(event) == "string" and type((...)) == "string", "RegisterUnitEvent: an event and a unit")
  local units = {}
  for _, unit in ipairs({ ... }) do units[unit] = true end
  self.eventUnits = self.eventUnits or {}
  self.events[event], self.eventUnits[event] = true, units
  return true
end
function Frame:UnregisterEvent(event)
  self.events[event] = nil
  if self.eventUnits then self.eventUnits[event] = nil end
end
function Frame:UnregisterAllEvents() self.events, self.eventUnits = {}, nil end
function Frame:IsEventRegistered(event) return self.events[event] == true end
--- Like the client, this replaces whatever is set, including a SecureHandlerWrapScript wrapper
--  (which drops the wrap's secure snippets).
function Frame:SetScript(name, fn) self.scripts[name] = fn end
--- Works on a fake Blizzard bar button's proxy too (see M.GAMEPAD_BAR.Widget). The client raises when
--  the frame doesn't support the script (RequiresSupportedScript,
--  SimpleScriptRegionAPIDocumentation.lua:257-263). This does only if a test set frame.noOnClick.
function Frame:GetScript(name)
  local frame, fault = M.GAMEPAD_BAR.Widget(self, "GetScript")
  if fault then return fault() end
  if frame.noOnClick and name == "OnClick" then error("GetScript: unsupported script", 2) end
  return frame.scripts[name]
end
--- Every frame has every script here, except OnClick, which only buttons have.
function Frame:HasScript(name)
  return name ~= "OnClick" or (self.IsObjectType ~= nil and self:IsObjectType("Button") and not self.noOnClick)
end
--- HasAccessConstraints and HasAnyForbiddenAspects (SimpleFrameScriptObjectAPIDocumentation.lua:148,
--  :180): false unless a test sets frame.accessConstraints or frame.forbiddenAspects.
function Frame:HasAccessConstraints()
  local frame, fault = M.GAMEPAD_BAR.Widget(self, "HasAccessConstraints")
  if fault then return fault() end
  return frame.accessConstraints == true
end
function Frame:HasAnyForbiddenAspects()
  local frame, fault = M.GAMEPAD_BAR.Widget(self, "HasAnyForbiddenAspects")
  if fault then return fault() end
  return frame.forbiddenAspects == true
end
function Frame:SetFrameStrata(strata) self.strata = strata end
function Frame:GetFrameStrata() return self.strata end
function Frame:EnableMouse(enable) self.mouseEnabled = enable and true or false end
function Frame:IsMouseEnabled() return self.mouseEnabled end
--- SetClipsChildren(clips) / GetClipsChildren (SimpleFrameAPIDocumentation.lua): a frame cuts off
--  what its children draw outside it. The stub only records the flag (no geometry), default off.
function Frame:SetClipsChildren(clips) self.clipsChildren = clips and true or false end
function Frame:GetClipsChildren() return self.clipsChildren == true end
--- EnableMouseWheel(enable) (SimpleScriptRegionAPIDocumentation.lua:95) / IsMouseWheelEnabled:
--  OnMouseWheel only fires while enabled (default off, like the client; separate from EnableMouse).
function Frame:EnableMouseWheel(enable)
  if Blocked(self, "EnableMouseWheel") then return end -- IsProtectedFunction in the API docs
  self.mouseWheelEnabled = enable and true or false
end
function Frame:IsMouseWheelEnabled() return self.mouseWheelEnabled == true end
--- SetHitRectInsets(left, right, top, bottom): recorded as { left, right, top, bottom }.
function Frame:SetHitRectInsets(left, right, top, bottom)
  self.hitRectInsets = { left or 0, right or 0, top or 0, bottom or 0 }
end
function Frame:GetHitRectInsets() return unpack(self.hitRectInsets or { 0, 0, 0, 0 }) end
function Frame:GetObjectType() return self.frameType end
-- The widget types the stub creates, each with the type it derives from (Button -> Frame, etc.).
local OBJECT_TYPE_PARENTS = {
  Button = "Frame", CheckButton = "Button", Cooldown = "Frame", EditBox = "Frame", ScrollFrame = "Frame",
}
--- IsObjectType(objectType) (SimpleFrameScriptObjectAPIDocumentation.lua:257): true when the frame is
--  of that widget type or derives from it (a CheckButton is a Button and a Frame; a ScrollFrame is a
--  Frame but a Frame isn't a ScrollFrame). Blizzard's right-stick handler relies on it
--  (SmartNavigation.lua:490). The stub knows only the concrete types above plus "Frame"; abstract
--  bases such as "Region" answer false here.
function Frame:IsObjectType(objectType)
  local frameType = self.frameType
  while frameType do
    if frameType == objectType then return true end
    frameType = OBJECT_TYPE_PARENTS[frameType]
  end
  return false
end
function Frame:SetFrameLevel(level) self.frameLevel = level end
function Frame:GetFrameLevel() return self.frameLevel end
--- SetFixedFrameStrata(isFixed) / SetFixedFrameLevel(isFixed) (SimpleFrameAPIDocumentation.lua:1260, :1249;
--  both IsProtectedFunction): recorded. In the client a fixed strata or level doesn't follow the parent's.
function Frame:SetFixedFrameStrata(isFixed)
  assert(type(isFixed) == "boolean", "SetFixedFrameStrata: isFixed must be a boolean")
  if Blocked(self, "SetFixedFrameStrata") then return end
  self.fixedStrata = isFixed
end
function Frame:SetFixedFrameLevel(isFixed)
  assert(type(isFixed) == "boolean", "SetFixedFrameLevel: isFixed must be a boolean")
  if Blocked(self, "SetFixedFrameLevel") then return end
  self.fixedLevel = isFixed
end
function Frame:SetClampedToScreen(clamped) self.clamped = clamped and true or false end
--- SetToplevel(toplevel) / IsToplevel (SimpleFrameAPIDocumentation.lua): the client raises a
--  top-level frame above its strata siblings when clicked. The stub only records the flag.
--  IsProtectedFunction in the API docs, so a protected frame refuses it in combat.
function Frame:SetToplevel(toplevel)
  if Blocked(self, "SetToplevel") then return end
  self.toplevel = toplevel and true or false
end
function Frame:IsToplevel() return self.toplevel == true end
function Frame:IsClampedToScreen() return self.clamped == true end
--- SetClampRectInsets(left, right, top, bottom) / GetClampRectInsets: a negative left or a positive
--  right, top extends the clamp rectangle outward (Blizzard_Console_AutoComplete.xml:125). Only recorded.
function Frame:SetClampRectInsets(left, right, top, bottom) self.clampInsets = { left, right, top, bottom } end
function Frame:GetClampRectInsets()
  local insets = self.clampInsets or { 0, 0, 0, 0 }
  return insets[1], insets[2], insets[3], insets[4]
end
--- RegisterForDrag(buttons...) (SimpleFrameAPIDocumentation.lua:1054): records the buttons; a later
--  call replaces the list (the client does too). OnDragStart only fires for a registered button.
function Frame:RegisterForDrag(...)
  self.dragButtons = {}
  for i = 1, select("#", ...) do self.dragButtons[(select(i, ...))] = true end
end
--- IsMouseOver (SimpleScriptRegionAPIDocumentation.lua:507; optional offsets, bool): true when
--  M.SetMouseOver named this frame. The client tests the frame's rectangle; the stub has no
--  geometry, so a test says which frames the pointer is over. A hidden frame is never "over".
function Frame:IsMouseOver()
  return M.mouseOver[self] == true and self:IsVisible()
end
--- GetEffectiveScale (SimpleRegionAPIDocumentation.lua:38, SimpleFrameAPIDocumentation.lua:381): a
--  number; 1 unless a test sets frame.effectiveScale.
function Frame:GetEffectiveScale() return self.effectiveScale or 1 end
--- SetScale(scale) and GetScale (SimpleRegionAPIDocumentation.lua:179, :52): recorded only, like the texture's.
--  The client scales the frame's size and its anchor offsets; the stub has no geometry.
function Frame:SetScale(scale)
  assert(type(scale) == "number" and scale > 0, "SetScale: scale must be above 0")
  self.scale = scale
end
function Frame:GetScale() return self.scale or 1 end
--- Like the client: isProtected, isProtectedExplicitly (both true for a secure-template frame).
--  A test sets frame.implicitlyProtected for one that's only protected through another frame.
function Frame:IsProtected()
  local frame, fault = M.GAMEPAD_BAR.Widget(self, "IsProtected")
  if fault then return fault() end
  return (frame.protected or frame.implicitlyProtected) == true, frame.protected == true
end
function Frame:EnableGamePadStick(enable)
  if Blocked(self, "EnableGamePadStick") then return end
  self.gamePadStickEnabled = enable and true or false
end
function Frame:IsGamePadStickEnabled() return self.gamePadStickEnabled == true end
--- EnableGamePadButton(enable) / IsGamePadButtonEnabled (SimpleFrameAPIDocumentation.lua:225). Like the
--  stick version, IsProtectedFunction: only a protected frame refuses it in combat.
function Frame:EnableGamePadButton(enable)
  if Blocked(self, "EnableGamePadButton") then return end
  self.gamePadButtonEnabled = enable and true or false
end
function Frame:IsGamePadButtonEnabled() return self.gamePadButtonEnabled == true end
--- GetChildren / GetRegions (SimpleFrameAPIDocumentation.lua:323, :577): child frames, and the frame's
--  own textures and font strings, as separate return values.
function Frame:GetChildren() return unpack(self.children) end
function Frame:GetRegions()
  local regions = {}
  for _, texture in ipairs(self.textures or {}) do regions[#regions + 1] = texture end
  for _, fontString in ipairs(self.fontStrings) do regions[#regions + 1] = fontString end
  return unpack(regions)
end

--- Chains `fn` after any existing script, like the client.
function Frame:HookScript(name, fn)
  local original = self.scripts[name]
  self.scripts[name] = function(...)
    if original then original(...) end
    fn(...)
  end
end

--- Frame plus every descendant frame, depth first.
local function CollectTree(frame, list)
  list[#list + 1] = frame
  for _, child in ipairs(frame.children) do CollectTree(child, list) end
  return list
end

--- Shows or hides `frame`, then fires OnShow/OnHide on it and every descendant whose
--  effective visibility changed, like the client.
local function SetShown(frame, shown)
  local tree = CollectTree(frame, {})
  local before = {}
  for i, f in ipairs(tree) do before[i] = f:IsVisible() end
  frame.shown = shown
  for i, f in ipairs(tree) do
    local now = f:IsVisible()
    if now ~= before[i] then
      local handler = f.scripts[now and "OnShow" or "OnHide"]
      if handler then InsecureCall(handler, f) end
    end
  end
end
function Frame:Show()
  if Blocked(self, "Show") then return end
  SetShown(self, true)
end
function Frame:Hide()
  if Blocked(self, "Hide") then return end
  SetShown(self, false)
end

--- LockHighlight() / UnlockHighlight(): Frame methods in the API docs (SimpleFrameAPIDocumentation.lua,
--  no arguments, no returns, not IsProtectedFunction). In the client they keep a button's highlight
--  (mouse-over) art drawn, or let it follow the mouse again. The fake records only the lock in
--  `highlightLocked` and counts the calls in `lockHighlightCalls` / `unlockHighlightCalls`. It doesn't
--  model the art, the mouse (no hover state), enabling or any script.
function Frame:LockHighlight()
  self.highlightLocked = true
  self.lockHighlightCalls = (self.lockHighlightCalls or 0) + 1
end
function Frame:UnlockHighlight()
  self.highlightLocked = false
  self.unlockHighlightCalls = (self.unlockHighlightCalls or 0) + 1
end

--- Like the client: protected frames refuse this in combat from insecure code. On a frame with
--  SecureHandlerStateTemplate, changing "state-<id>" runs its "_onstate-<id>" snippet (the template's
--  own OnAttributeChanged handler, SecureHandlerTemplates.xml; the fake runs it here, not as a script).
--  Then the frame's OnAttributeChanged script, if one was set or hooked (HookScript), runs with
--  (self, name, value) as insecure code, on every set that wasn't refused, whatever the old value and
--  whether the frame is shown: Blizzard's state driver checks for a change itself before setting
--  (SecureStateDriver.lua, resolveDriver), because the client doesn't. A set from a snippet (secure)
--  reaches it the same way.
function Frame:SetAttribute(name, value)
  if Blocked(self, "SetAttribute") then return end
  local old = self.attributes[name]
  self.attributes[name] = value
  if old ~= value and self.stateTemplate and type(name) == "string" then
    local stateid = name:match("^state%-(.+)")
    if stateid then Secure.RunState(self, stateid, value) end
  end
  local changed = self.scripts and self.scripts.OnAttributeChanged
  if changed then InsecureCall(changed, self, name, value) end
end
function Frame:GetAttribute(name) return self.attributes[name] end

--- Moves the frame under `parent` (nil: no parent), keeping the children lists in step.
function Frame:SetParent(parent)
  if Blocked(self, "SetParent") then return end
  local old = self.parent
  if old and old.children then
    for i, child in ipairs(old.children) do
      if child == self then table.remove(old.children, i) break end
    end
  end
  self.parent = parent
  if parent and parent.children then parent.children[#parent.children + 1] = self end
end

--- One click as the client delivers it: PreClick, OnClick, then PostClick.
local function RunClick(button, mouseButton, down)
  local scripts = button.scripts
  if scripts.PreClick then scripts.PreClick(button, mouseButton, down) end
  if scripts.OnClick then scripts.OnClick(button, mouseButton, down) end
  if scripts.PostClick then scripts.PostClick(button, mouseButton, down) end
end

local Button = setmetatable({}, { __index = Frame })
Button.__index = Button

--- Like the client's Click([mouseButton[, down]]): PreClick, OnClick, PostClick, as a left
--  click by default. A disabled button ignores it.
function Button:Click(mouseButton, down)
  if not self.enabled then return end
  if self.frameType == "CheckButton" then self.checked = not self.checked end
  RunClick(self, mouseButton or "LeftButton", down and true or false)
end
--- Records which clicks the button reacts to, e.g. { "LeftButtonDown", "LeftButtonUp" }.
function Button:RegisterForClicks(...) self.registeredClicks = { ... } end
function Button:SetEnabled(enabled)
  if enabled then self:Enable() else self:Disable() end
end
--- Like the client: Enable/Disable run the OnEnable/OnDisable script when the state changes.
function Button:Enable()
  local changed = not self.enabled
  self.enabled = true
  if changed and self.scripts.OnEnable then self.scripts.OnEnable(self) end
end
function Button:Disable()
  local changed = self.enabled
  self.enabled, self.buttonState = false, nil
  if changed and self.scripts.OnDisable then self.scripts.OnDisable(self) end
end
function Button:IsEnabled() return self.enabled end
--- GetButtonState() -> "NORMAL" (the default), "PUSHED" or "DISABLED" and SetButtonState(state[, lock])
--  (SimpleButtonAPIDocumentation.lua:72, :293; the three names are the ones FlyoutRadial.lua:158-168
--  compares). Setting NORMAL or PUSHED enables the button, which is why Blizzard checks IsEnabled
--  first (MainActionBarFrame.lua:709, :724). It clicks nothing, and Click doesn't change it. Not
--  modeled: `lock`, and whether it runs OnEnable/OnDisable. The docs don't mark it
--  IsProtectedFunction, so combat doesn't block it. An unknown name raises.
function Button:GetButtonState()
  if not self.enabled then return "DISABLED" end
  return self.buttonState or "NORMAL"
end
function Button:SetButtonState(state)
  assert(state == "NORMAL" or state == "PUSHED" or state == "DISABLED", "SetButtonState: unknown state")
  self.enabled = state ~= "DISABLED"
  self.buttonState = self.enabled and state or nil
end
--- SetNormalTexture / SetPushedTexture / SetDisabledTexture(asset) and their getters
--  (SimpleButtonAPIDocumentation.lua): the button makes (or reuses) its own texture for that state,
--  filling the button, and sets the file on it. The client draws the normal one when enabled, the
--  pushed one while held and the disabled one when disabled; the stub doesn't model which is drawn
--  (tests read IsEnabled). Only file paths are modeled, not Texture objects or atlases.
local function StateTexture(button, key, asset, layer)
  local texture = button[key]
  if not texture then
    texture = button:CreateTexture(nil, layer or "ARTWORK")
    texture:SetAllPoints(button)
    button[key] = texture
  end
  texture:SetTexture(asset)
end
function Button:SetNormalTexture(asset) StateTexture(self, "normalTexture", asset) end
function Button:SetPushedTexture(asset) StateTexture(self, "pushedTexture", asset) end
function Button:SetDisabledTexture(asset) StateTexture(self, "disabledTexture", asset) end
--- SetHighlightTexture(asset[, blendMode]) (SimpleButtonAPIDocumentation.lua:391): the mouse-over art, on the
--  HIGHLIGHT layer. blendMode is recorded as passed; the docs don't give its default.
function Button:SetHighlightTexture(asset, blendMode)
  StateTexture(self, "highlightTexture", asset, "HIGHLIGHT")
  self.highlightTexture:SetBlendMode(blendMode)
end
function Button:GetHighlightTexture() return self.highlightTexture end
function Button:GetNormalTexture() return self.normalTexture end
function Button:GetPushedTexture() return self.pushedTexture end
function Button:GetDisabledTexture() return self.disabledTexture end
--- A button with a ButtonText (`Text`, from a template) shows its text there.
function Button:SetText(text)
  self.text = text
  if self.Text then self.Text:SetText(text) end
end
function Button:GetText() return self.text end
--- The template's ButtonText font string (nil on a plain button).
function Button:GetFontString() return self.Text end
--- Record the font objects a button uses for each state.
function Button:SetNormalFontObject(font) self.normalFont = font end
function Button:SetHighlightFontObject(font) self.highlightFont = font end
function Button:SetDisabledFontObject(font) self.disabledFont = font end

--- Like a Cooldown frame: records SetCooldown(start, duration[, modRate]) in `cooldown`
--  ({ start, duration, modRate }, nil after Clear) and every call in `cooldownCalls`.
--  - The frame shows itself when a cooldown with start > 0 and duration > 0 is set, and hides on
--    Clear (the template is hidden until then).
--  - SetCooldown refuses secret values: the API docs mark it `SecretArguments =
--    "AllowedWhenUntainted"` (FrameAPICooldownDocumentation.lua), and addon code is tainted. It
--    raises before recording anything. Uses the current issecretvalue, so tests can fake secrets.
--  - SetCooldown and Clear are protected only on protected frames (IsProtectedFunction), so they
--    go through the usual combat check.
local Cooldown = setmetatable({}, { __index = Frame })
Cooldown.__index = Cooldown
local function IsSecretArg(value)
  local check = _G.issecretvalue
  return type(check) == "function" and check(value) == true
end
function Cooldown:SetCooldown(start, duration, modRate)
  if IsSecretArg(start) or IsSecretArg(duration) or IsSecretArg(modRate) then
    error("SetCooldown: secret values are only allowed from untainted code", 2)
  end
  if Blocked(self, "SetCooldown") then return end
  self.cooldown = { start = start, duration = duration, modRate = modRate }
  self.cooldownCalls[#self.cooldownCalls + 1] = { "set", start, duration }
  if type(start) == "number" and type(duration) == "number" and start > 0 and duration > 0 then
    self:Show()
  end
end
--- SetCooldownFromDurationObject(duration, clearIfZero = true) (FrameAPICooldownDocumentation.lua:305):
--  protected and refusing secrets like SetCooldown, and `duration` isn't Nilable. Records
--  `cooldown` = { object } and shows the frame. A zero duration (which clears) isn't modeled.
function Cooldown:SetCooldownFromDurationObject(duration, clearIfZero)
  if IsSecretArg(duration) or IsSecretArg(clearIfZero) then
    error("SetCooldownFromDurationObject: secret values are only allowed from untainted code", 2)
  end
  if duration == nil then error("SetCooldownFromDurationObject: duration is required", 2) end
  if Blocked(self, "SetCooldownFromDurationObject") then return end
  self.cooldown = { object = duration }
  self.cooldownCalls[#self.cooldownCalls + 1] = { "object", duration, clearIfZero }
  self:Show()
end
function Cooldown:Clear()
  if Blocked(self, "Clear") then return end
  self.cooldown = nil
  self.cooldownCalls[#self.cooldownCalls + 1] = { "clear" }
  self:Hide()
end

--- SetSwipeTexture(texture), SetDrawEdge(draw) and SetDrawBling(draw)
--  (FrameAPICooldownDocumentation.lua:526, :401, :390): recorded. None is IsProtectedFunction. The
--  docs list four colour numbers after the texture, but Blizzard's action buttons pass only the
--  texture (Blizzard_GamepadActionBars/ActionBarButton.lua:253), and a nil texture is allowed. The
--  colour isn't modeled. swipeCalls counts the calls, so a nil texture can be told from no call.
function Cooldown:SetSwipeTexture(texture)
  self.swipeTexture, self.swipeCalls = texture, (self.swipeCalls or 0) + 1
end
function Cooldown:SetDrawEdge(draw) self.drawEdge = draw and true or false end
function Cooldown:SetDrawBling(draw) self.drawBling = draw and true or false end

local CheckButton = setmetatable({}, { __index = Button })
CheckButton.__index = CheckButton
function CheckButton:SetChecked(checked) self.checked = checked and true or false end
function CheckButton:GetChecked() return self.checked end

--- EditBox, as the client's (behavior of the plain type, not of InputBoxTemplate): needs a font
--  before text can be set (SetText errors without one), takes the keyboard focus on show unless
--  SetAutoFocus(false), loses it when hidden or on ClearFocus. SetFocus fires OnEditFocusGained,
--  losing it fires OnEditFocusLost. Enter and Escape reach the OnEnterPressed / OnEscapePressed
--  scripts (tests call those scripts directly). Blizzard's own InputBoxScriptTemplate wires
--  OnEscapePressed to ClearFocus (InputBoxTemplates.xml), so a plain EditBox has no handler.
local EditBox = setmetatable({}, { __index = Frame })
EditBox.__index = EditBox
function EditBox:SetFontObject(font) self.fontObject = font end
function EditBox:SetText(text)
  if self.fontObject == nil then error("EditBox:SetText: font not set", 2) end
  self.text = tostring(text)
end
function EditBox:GetText() return self.text or "" end
function EditBox:SetMaxLetters(n) self.maxLetters = n end
function EditBox:GetMaxLetters() return self.maxLetters or 0 end
function EditBox:SetAutoFocus(enable) self.autoFocus = enable and true or false end
function EditBox:SetMultiLine(enable) self.multiLine = enable and true or false end
--- HighlightText() selects everything, HighlightText(0, 0) selects nothing; recorded in `highlight`.
function EditBox:HighlightText(first, last) self.highlight = { first or 0, last or -1 } end
function EditBox:HasFocus() return self.focused == true and self:IsVisible() end
function EditBox:SetFocus()
  if self.focused then return end
  self.focused = true
  local handler = self.scripts.OnEditFocusGained
  if handler then InsecureCall(handler, self) end
end
function EditBox:ClearFocus()
  if not self.focused then return end
  self.focused = false
  local handler = self.scripts.OnEditFocusLost
  if handler then InsecureCall(handler, self) end
end
function EditBox:Show()
  Frame.Show(self)
  if self.autoFocus and self:IsVisible() then self:SetFocus() end
end
function EditBox:Hide()
  Frame.Hide(self)
  self:ClearFocus()
end

--- ScrollFrame (SimpleScrollFrameAPIDocumentation.lua): only the vertical scroll methods Blizzard's
--  right-stick handler uses (SmartNavigation.lua:490-499): GetVerticalScrollRange (:65, the range a
--  test sets in `verticalRange`), GetVerticalScroll (:51) and SetVerticalScroll (:103, clamped to
--  0..range like the client). Every call is recorded in `scrollCalls` as { method, ... } so tests can
--  assert Sofabound never scrolls or reads the offset.
local ScrollFrame = setmetatable({}, { __index = Frame })
ScrollFrame.__index = ScrollFrame
local function RecordScroll(frame, method, ...)
  frame.scrollCalls = frame.scrollCalls or {}
  frame.scrollCalls[#frame.scrollCalls + 1] = { method, ... }
end
function ScrollFrame:GetVerticalScrollRange() return self.verticalRange or 0 end
function ScrollFrame:GetVerticalScroll()
  RecordScroll(self, "GetVerticalScroll")
  return self.verticalScroll or 0
end
function ScrollFrame:SetVerticalScroll(offset)
  RecordScroll(self, "SetVerticalScroll", offset)
  self.verticalScroll = math.max(0, math.min(self.verticalRange or 0, offset))
end

local FRAME_CLASSES = {
  Frame = Frame, Button = Button, CheckButton = CheckButton, Cooldown = Cooldown, EditBox = EditBox,
  ScrollFrame = ScrollFrame,
}

--- Records `template` (and `layer`) so tests can assert which font was used.
function Frame:CreateFontString(name, layer, template)
  local fontString = setmetatable({
    name = name, layer = layer, template = template, parent = self, objectType = "FontString",
    points = {}, shown = true, alpha = 1, textColor = { 1, 1, 1, 1 },
  }, FontString)
  self.fontStrings[#self.fontStrings + 1] = fontString
  SetNamedGlobal(name, fontString)
  return fontString
end

function Frame:CreateTexture(name, layer, _, sublevel)
  local texture = setmetatable({
    name = name, layer = layer, sublevel = sublevel, parent = self, points = {}, shown = true, alpha = 1,
  }, Texture)
  if M.radialMissing then texture.SetRadialProgressBarPercent = false end
  self.textures = self.textures or {}
  self.textures[#self.textures + 1] = texture
  SetNamedGlobal(name, texture)
  return texture
end

--- Like the client's CreateMaskTexture([name[, layer[, template[, subLevel]]]]): a Texture whose type
--  is "MaskTexture" (SetAtlas, SetAllPoints and the other Texture methods work on it).
function Frame:CreateMaskTexture(name, layer, _, sublevel)
  local mask = self:CreateTexture(name, layer, nil, sublevel)
  mask.objectType = "MaskTexture"
  mask.GetObjectType = function() return "MaskTexture" end
  return mask
end

local function RawFrame(frameType, name, parent)
  local class = FRAME_CLASSES[frameType]
  assert(class, "CreateFrame: unknown frame type " .. tostring(frameType))
  local frame = setmetatable({
    frameType = frameType, name = name, parent = parent,
    events = {}, scripts = {}, shown = true,
    frameLevel = parent and parent.frameLevel and parent.frameLevel + 1 or 0, -- like the client: parent + 1
    points = {}, fontStrings = {}, alpha = 1, mouseEnabled = false,
    strata = parent and parent.strata or "MEDIUM", -- like the client: the parent's
    enabled = true, checked = false, children = {}, attributes = {}, cooldownCalls = {},
    autoFocus = frameType == "EditBox" or nil,
  }, class)
  if parent and parent.children then parent.children[#parent.children + 1] = frame end
  M.frames[#M.frames + 1] = frame
  SetNamedGlobal(name, frame)
  return frame
end

local function ApplyMixin(frame, mixin)
  for key, value in pairs(mixin or {}) do frame[key] = value end
end

--- One indicator button: the real GamepadTabIndicatorButtonMixin (loaded from the export)
--  with OnClick wired to its method, plus small fakes of the icon methods the mixin calls
--  (SetDisabled/SetPressable record `pressable`, SetInputKey records `inputKey`).
local function NewTabButton(name, parent, offset)
  local button = RawFrame("Button", name, parent)
  button.pressable, button.offset = true, offset
  function button:SetDisabled() self.pressable = false end
  function button:SetPressable() self.pressable = true end
  function button:SetInputKey(key) self.inputKey = key end
  ApplyMixin(button, _G.GamepadTabIndicatorButtonMixin)
  button.scripts.OnClick = function(self, ...) self:OnClick(...) end
  return button
end

--- Builds GamepadTabIndicatorsTemplate around the real GamepadTabIndicatorsMixin: mixin
--  methods, named Left/Right buttons with offsets -1/1, then OnLoad, with OnShow/OnHide
--  wired to the mixin. Like the client, OnShow fires at creation when the new frame is
--  effectively visible.
local function ApplyTabIndicatorsTemplate(frame, name)
  ApplyMixin(frame, _G.GamepadTabIndicatorsMixin)
  frame.LeftTabButton = NewTabButton(name and (name .. "LeftTabButton"), frame, -1)
  frame.RightTabButton = NewTabButton(name and (name .. "RightTabButton"), frame, 1)
  frame.scripts.OnShow = function(self) self:OnShow() end
  frame.scripts.OnHide = function(self) self:OnHide() end
  frame:OnLoad()
  if frame:IsVisible() then frame.scripts.OnShow(frame) end
end

--- The client's secure actions, emulated (behaviour read in Blizzard's SecureTemplates.lua, not
--  copied): act only on the press that the useOnKeyDown attribute selects (the
--  ActionButtonUseKeyDown CVar when unset; down when true, up when false). Then:
--  - type "click": click the clickbutton attribute's frame if it has Click. M.inSecureClick is
--    true while that click runs, and each one is recorded in M.secureClicks.
--  - type "item" / "spell" / "toy" / "macro": record { type, value, button, down, inCombat } in
--    M.secureActions, with the value of the attribute of that name (nothing happens when
--    it's nil; the client's toy action calls UseToy or UseToyByName with it, spec 026; its macro action
--    calls RunMacro, or runs `macrotext` when `macro` is nil: recorded with type "macrotext").
--    M.onSecureAction, when set, is then called with the record.
--  - no type, or any other type: nothing.
local function SecureActionOnClick(self, mouseButton, down)
  local useOnKeyDown = self.attributes.useOnKeyDown
  if useOnKeyDown == nil then useOnKeyDown = M.actionButtonUseKeyDown end
  local acts = (down and useOnKeyDown) or (not down and not useOnKeyDown)
  local actionType = self.attributes.type
  if not acts or actionType == nil then return end
  if actionType == "item" or actionType == "spell" or actionType == "toy" or actionType == "macro" then
    local value = self.attributes[actionType]
    if value == nil and actionType == "macro" then
      actionType, value = "macrotext", self.attributes.macrotext
    end
    if value == nil then return end
    local action = {
      type = actionType, value = value, button = mouseButton, down = down and true or false,
      inCombat = M.inCombat,
    }
    M.secureActions[#M.secureActions + 1] = action
    if M.onSecureAction then M.onSecureAction(action) end
    return
  end
  if actionType ~= "click" then return end
  local target = self.attributes.clickbutton
  if type(target) ~= "table" or type(target.Click) ~= "function" then return end
  M.secureClicks[#M.secureClicks + 1] = { button = self, target = target, mouse = mouseButton, inCombat = M.inCombat }
  M.inSecureClick = true
  local ok, err = pcall(target.Click, target, mouseButton)
  M.inSecureClick = false
  if not ok then error(err, 0) end
end

--- Blizzard's window templates (spec 013), modeled on Blizzard_SharedXML/Mainline/
--  SharedUIPanelTemplates.xml (ButtonFrameTemplate, PortraitFrameBaseTemplate, InsetFrameTemplate,
--  UIPanelCloseButton*), PortraitFrame.lua (TitledPanelMixin, PortraitFrameMixin) and the Camelot
--  override in Blizzard_SharedXML/Camelot/SharedUIPanelTemplates.lua. Only what Sofabound reads is
--  faked: the children, their names, the art the XML assigns, SetTitle and SetPortraitToAsset. The
--  NineSlice border, the focus glow and the jump hints are empty frames here (art only in the client),
--  at the frame levels the XML gives them.
local CLOSE_BUTTON_ART = {
  normal = "RedButton-Exit", pushed = "RedButton-exit-pressed",
  highlight = "RedButton-Highlight", disabled = "RedButton-Exit-Disabled",
}
M.CLOSE_BUTTON_ART = CLOSE_BUTTON_ART

--- What UIPanelCloseButton's OnClick does: ask the parent's onCloseCallback (if any) whether to go
--  on, then hand the parent to the UI panel manager's hide (the HideUIPanel stub).
local function CloseButtonOnClick(self)
  local parent = self:GetParent()
  if not parent then return end
  if parent.onCloseCallback and not parent.onCloseCallback(self) then return end
  _G.HideUIPanel(parent)
end

--- UIPanelCloseButton (via UIPanelCloseButtonNoScripts): 24x24 at frame level 510, the red exit
--  button atlases, OnClick as above.
local function ApplyCloseButtonTemplate(button)
  button.width, button.height = 24, 24
  button.frameLevel = 510
  button.art = {}
  for state, atlas in pairs(CLOSE_BUTTON_ART) do button.art[state] = atlas end
  button.scripts.OnClick = CloseButtonOnClick
end

--- UIPanelCloseButtonDefaultAnchors on Forever: the Camelot OnLoad sizes it 28x28 and anchors it
--  TOPRIGHT 0,3 on its parent (it replaces Mainline's 24x24 at 1,0).
local function ApplyCloseButtonDefaultAnchors(button)
  ApplyCloseButtonTemplate(button)
  button.width, button.height = 28, 28
  button.points = {}
  button:SetPoint("TOPRIGHT", 0, 3)
end

--- InsetFrameTemplate: uses its parent's frame level, a tiled marble Bg filling it, a NineSlice
--  child, layoutType "InsetFrameTemplate". Its NineSlice is useParentLevel too (spec 024), so it starts
--  at the inset's level, not 500 like a window's border. The stub doesn't make it follow a later
--  SetFrameLevel on the inset.
local function ApplyInsetTemplate(frame)
  frame.layoutType = "InsetFrameTemplate"
  frame.useParentLevel = true
  if frame.parent and frame.parent.frameLevel then frame.frameLevel = frame.parent.frameLevel end
  frame.Bg = frame:CreateTexture(nil, "BACKGROUND")
  frame.Bg:SetTexture("Interface\\FrameGeneral\\UI-Background-Marble")
  frame.Bg:SetAllPoints()
  frame.NineSlice = RawFrame("Frame", nil, frame)
  frame.NineSlice.useParentLevel = true
  frame.NineSlice.frameLevel = frame.frameLevel
end

local function ChildName(name, suffix)
  return name and (name .. suffix) or nil
end

local function HiddenChild(parent, level)
  local child = RawFrame("Frame", nil, parent)
  child.shown, child.frameLevel = false, level
  return child
end

--- The TitledPanelMixin / PortraitFrameMixin methods Sofabound may call.
local PortraitFrameMethods = {}
function PortraitFrameMethods:GetTitleText() return self.TitleContainer.TitleText end
function PortraitFrameMethods:SetTitle(title) self:GetTitleText():SetText(title) end
-- FocusFramesInterfaceMixin (FocusEffects.lua:101-121), without its locked focus.
function PortraitFrameMethods:StartFocus() self.FrameGlow:Show() end
function PortraitFrameMethods:EndFocus() self.FrameGlow:Hide() end
function PortraitFrameMethods:GetPortrait() return self.PortraitContainer.portrait end
function PortraitFrameMethods:SetPortraitToAsset(texture) self:GetPortrait():SetTexture(texture) end

--- ButtonFrameTemplate = ButtonFrameBaseTemplate (PortraitFrameBaseTemplate + Bg, TopTileStreaks,
--  CloseButton) + Inset. Named children follow the XML's "$parent" names: <name>Portrait,
--  <name>TitleText, <name>Bg, <name>CloseButton, <name>Inset.
local function ApplyButtonFrameTemplate(frame, name)
  ApplyMixin(frame, PortraitFrameMethods)
  frame.layoutType = "PortraitFrameTemplate"
  frame.width, frame.height = 338, 424
  -- The border: NineSlicePanelTemplate's own frameLevel="500" (spec 024 puts the ring rows' arrow above it).
  frame.NineSlice = RawFrame("Frame", nil, frame)
  frame.NineSlice.frameLevel = 500
  frame.PortraitContainer = RawFrame("Frame", nil, frame)
  frame.PortraitContainer.frameLevel = 400
  frame.PortraitContainer.portrait = frame.PortraitContainer:CreateTexture(ChildName(name, "Portrait"), "OVERLAY")
  frame.FrameGlow = HiddenChild(frame, 505)
  frame.TitleContainer = RawFrame("Frame", nil, frame)
  frame.TitleContainer.frameLevel = 510
  frame.TitleContainer.TitleText = frame.TitleContainer:CreateFontString(ChildName(name, "TitleText"),
    "OVERLAY", "GameFontNormal")
  frame.TitleContainer.TitleText:SetText("")
  for _, key in ipairs({ "LeftJumpHint", "RightJumpHint", "FocusJumpHint" }) do
    frame[key] = HiddenChild(frame, 515)
    frame[key].strata = "HIGH" -- their own (FocusEffectTemplates.xml:22-44)
  end
  frame.Bg = frame:CreateTexture(ChildName(name, "Bg"), "BACKGROUND")
  frame.Bg:SetTexture("Interface\\FrameGeneral\\UI-Background-Rock")
  frame.Bg:SetPoint("TOPLEFT", 2, -21)
  frame.Bg:SetPoint("BOTTOMRIGHT", -2, 2)
  frame.TopTileStreaks = frame:CreateTexture(nil, "BORDER")
  frame.CloseButton = RawFrame("Button", ChildName(name, "CloseButton"), frame)
  ApplyCloseButtonDefaultAnchors(frame.CloseButton)
  frame.Inset = RawFrame("Frame", ChildName(name, "Inset"), frame)
  ApplyInsetTemplate(frame.Inset)
  frame.Inset:SetPoint("TOPLEFT", 4, -60)
  frame.Inset:SetPoint("BOTTOMRIGHT", -6, 26)
end

--- DefaultPanelTemplate = DefaultPanelBaseTemplate (DefaultPanelMixin, FocusFramesInterfaceMixin;
--  Mainline/SharedUIPanelTemplates.xml:478-519) + Bg and TopTileStreaks (:522-546). No portrait, close
--  button or inset. Its title methods are TitledPanelMixin's (PortraitFrame.lua). (On M: the local limit.)
function M.ApplyDefaultPanelTemplate(frame, name)
  for _, method in ipairs({ "GetTitleText", "SetTitle", "StartFocus", "EndFocus" }) do
    frame[method] = PortraitFrameMethods[method]
  end
  frame.layoutType = "ButtonFrameTemplateNoPortrait"
  frame.width, frame.height = 338, 424
  frame.NineSlice = RawFrame("Frame", nil, frame)
  frame.NineSlice.frameLevel = 500
  frame.FrameGlow = HiddenChild(frame, 505)
  local title = RawFrame("Frame", nil, frame)
  frame.TitleContainer, title.frameLevel, title.height = title, 510, 20
  title:SetPoint("TOPLEFT", frame, "TOPLEFT", 30, -1)
  title:SetPoint("TOPRIGHT", frame, "TOPRIGHT", -24, -1)
  title.TitleText = title:CreateFontString(ChildName(name, "TitleText"), "OVERLAY", "GameFontNormal")
  title.TitleText:SetText("")
  for _, key in ipairs({ "LeftJumpHint", "RightJumpHint", "FocusJumpHint" }) do
    frame[key] = HiddenChild(frame, 515)
    frame[key].strata = "HIGH"
  end
  frame.Bg = frame:CreateTexture(ChildName(name, "Bg"), "BACKGROUND")
  frame.Bg:SetTexture("Interface\\FrameGeneral\\UI-Background-Rock")
  frame.Bg:SetPoint("TOPLEFT", 6, -21)
  frame.Bg:SetPoint("BOTTOMRIGHT", -2, 2)
  frame.TopTileStreaks = frame:CreateTexture(nil, "BACKGROUND")
end

--- UIPanelButtonTemplate = UIPanelButtonNoTooltipTemplate (SecureUIPanelTemplates.xml: 40x22,
--  Left/Right/Middle textures from UI-Panel-Button-Up, a ButtonText "Text", Normal/Highlight/Disabled
--  fonts, OnLoad/OnEnable/OnDisable that swap Up and Disabled art) + UIPanelButtonMixin (OnEnter and
--  OnLeave only, tooltips). It's an insecure template: no protected state, no click registration.
--  The template's OnEnter and OnLeave (Mainline/SharedUIPanelTemplates.xml, UIPanelButtonTemplate's
--  Scripts) only count their runs here (`templateEnters`, `templateLeaves`): their tooltips aren't
--  modeled. Its HighlightTexture (UIPanelButtonHighlightTexture) isn't modeled either.
local PANEL_BUTTON_UP = "Interface\\Buttons\\UI-Panel-Button-Up"
local PANEL_BUTTON_DISABLED = "Interface\\Buttons\\UI-Panel-Button-Disabled"
local function SetPanelButtonArt(button, file)
  button.Left:SetTexture(file)
  button.Middle:SetTexture(file)
  button.Right:SetTexture(file)
end
local function ApplyPanelButtonTemplate(frame, name)
  frame.width, frame.height = 40, 22
  frame.Left = frame:CreateTexture(nil, "BACKGROUND")
  frame.Right = frame:CreateTexture(nil, "BACKGROUND")
  frame.Middle = frame:CreateTexture(nil, "BACKGROUND")
  frame.Text = frame:CreateFontString(name and (name .. "Text") or nil, "ARTWORK", "GameFontNormal")
  frame.normalFont, frame.highlightFont, frame.disabledFont =
    "GameFontNormal", "GameFontHighlight", "GameFontDisable"
  SetPanelButtonArt(frame, PANEL_BUTTON_UP)
  frame.scripts.OnDisable = function(self) SetPanelButtonArt(self, PANEL_BUTTON_DISABLED) end
  frame.scripts.OnEnable = function(self) SetPanelButtonArt(self, PANEL_BUTTON_UP) end
  frame.scripts.OnEnter = function(self) self.templateEnters = (self.templateEnters or 0) + 1 end
  frame.scripts.OnLeave = function(self) self.templateLeaves = (self.templateLeaves or 0) + 1 end
  if not frame.enabled then SetPanelButtonArt(frame, PANEL_BUTTON_DISABLED) end -- OnLoad
end

--- PanelTopTabButtonTemplate = PanelTabButtonTemplate + PanelTopTabButtonMixin (Mainline/
--  SharedUIPanelTemplates.xml and .lua). A Button, parentArray "Tabs" (appended to parent.Tabs),
--  size 10x32. Textures: LeftActive/MiddleActive/RightActive and Left/Middle/Right (BACKGROUND, all
--  shown until the owner picks one set with PanelTemplates_SelectTab/DeselectTab or by hand), the
--  three *Highlight ones (HIGHLIGHT layer, ADD, alpha 0.4: the client shows them on mouse-over), a
--  ButtonText `Text`, and GameFontNormalSmall / GameFontHighlightSmall / GameFontHighlightSmall fonts.
--  OnLoad (PanelTabButtonMixin, then PanelTopTabButtonMixin): frame level + 4, listens to
--  DISPLAY_SIZE_CHANGED, flags isTopTab and trims every tab texture to 75% height (not modeled:
--  texture sizes). OnShow resizes the tab to its text with the parent's tabPadding / minTabWidth /
--  maxTabWidth (PanelTemplates_TabResize: text width + 20 + padding, clamped); the fake treats the
--  Left/Right art widths as 0 and records the result in `resizedWith`. OnEnter/OnLeave only show a
--  tooltip for truncated text (not modeled). Only what Sofabound reads is faked.
local TAB_SIDES_PADDING = 20
local function TopTabResize(tab)
  local parent = tab.parent or {}
  local padding, minWidth, maxWidth = parent.tabPadding or 0, parent.minTabWidth or 0, parent.maxTabWidth
  local width = tab.Text:GetStringWidth() + TAB_SIDES_PADDING + padding
  if maxWidth and width > maxWidth then width = maxWidth
  elseif width < minWidth then width = minWidth end
  tab.width = width
  tab.resizedWith = { padding = padding, minWidth = minWidth, maxWidth = maxWidth }
end
local function ApplyTopTabTemplate(frame, name)
  frame.width, frame.height = 10, 32
  local parent = frame.parent
  if parent then
    parent.Tabs = parent.Tabs or {}
    parent.Tabs[#parent.Tabs + 1] = frame
  end
  for _, key in ipairs({ "LeftActive", "RightActive", "MiddleActive", "Left", "Right", "Middle" }) do
    frame[key] = frame:CreateTexture(nil, "BACKGROUND")
  end
  frame.LeftActive:SetAtlas("uiframe-activetab-left")
  frame.RightActive:SetAtlas("uiframe-activetab-right")
  frame.MiddleActive:SetAtlas("_uiframe-activetab-center")
  frame.Left:SetAtlas("uiframe-tab-left")
  frame.Right:SetAtlas("uiframe-tab-right")
  frame.Middle:SetAtlas("_uiframe-tab-center")
  for _, key in ipairs({ "LeftHighlight", "MiddleHighlight", "RightHighlight" }) do
    frame[key] = frame:CreateTexture(nil, "HIGHLIGHT")
    frame[key]:SetBlendMode("ADD")
    frame[key]:SetAlpha(0.4)
  end
  frame.Text = frame:CreateFontString(name and (name .. "Text") or nil, "ARTWORK", "GameFontNormalSmall")
  frame.normalFont, frame.highlightFont, frame.disabledFont =
    "GameFontNormalSmall", "GameFontHighlightSmall", "GameFontHighlightSmall"
  frame.Text:SetPoint("CENTER", frame, "CENTER", 0, 2) -- the ButtonText's anchor
  frame.frameLevel = frame.frameLevel + 4 -- OnLoad
  frame:RegisterEvent("DISPLAY_SIZE_CHANGED")
  frame.isTopTab = true
  frame.scripts.OnShow = TopTabResize
end

--- InputBoxTemplate = InputBoxScriptTemplate + InputBoxVisualTemplate (Shared/InputBox/
--  InputBoxTemplates.xml). An EditBox with the mouse enabled, no size, ChatFontNormal, and
--  Left/Middle/Right search-border textures (BACKGROUND; Left at x -5). Its scripts: OnTabPressed
--  (EditBox_OnTabPressed: focus nextEditBox, or previousEditBox with Shift), OnEscapePressed
--  (ClearFocus), OnEditFocusGained (HighlightText) and OnEditFocusLost (HighlightText(0, 0)). No
--  OnEnterPressed or OnTextChanged. No OnLoad. NarrationEditBoxMixin (narration methods) isn't faked.
local function ApplyInputBoxTemplate(frame)
  frame.mouseEnabled = true
  frame.fontObject = "ChatFontNormal"
  frame.Left = frame:CreateTexture(nil, "BACKGROUND")
  frame.Left:SetAtlas("common-search-border-left")
  frame.Left:SetSize(8, 20)
  frame.Right = frame:CreateTexture(nil, "BACKGROUND")
  frame.Right:SetAtlas("common-search-border-right")
  frame.Right:SetSize(8, 20)
  frame.Middle = frame:CreateTexture(nil, "BACKGROUND")
  frame.Middle:SetAtlas("common-search-border-middle")
  frame.Middle:SetSize(10, 20)
  frame.scripts.OnTabPressed = function(self)
    if self.previousEditBox and _G.IsShiftKeyDown and _G.IsShiftKeyDown() then
      self.previousEditBox:SetFocus()
    elseif self.nextEditBox then
      self.nextEditBox:SetFocus()
    end
  end
  frame.scripts.OnEscapePressed = function(self) self:ClearFocus() end
  frame.scripts.OnEditFocusGained = function(self) self:HighlightText() end
  frame.scripts.OnEditFocusLost = function(self) self:HighlightText(0, 0) end
end

-- Templates this fake knows. Each value is the frame types it can be created on (nil: any).
local KNOWN_TEMPLATES = {
  ButtonFrameTemplate = true,
  DefaultPanelTemplate = true,
  InsetFrameTemplate = true,
  UIPanelButtonTemplate = { Button = true },
  PanelTopTabButtonTemplate = { Button = true },
  InputBoxTemplate = { EditBox = true },
  UIPanelCloseButton = { Button = true, CheckButton = true },
  SmartNavigationIgnoredTemplate = true,
  SecureActionButtonTemplate = { Button = true, CheckButton = true },
  SecureFrameTemplate = true,
  SecureHandlerBaseTemplate = true,
  SecureHandlerStateTemplate = true,
  SecureHandlerClickTemplate = { Button = true, CheckButton = true },
  CooldownFrameTemplate = { Cooldown = true },
  RadialWheelFrameTemplate = { Frame = true },
}

--- Fake of RadialWheelFrameTemplate (Blizzard_SharedXML/Blizzard_RadialWheel.xml:63-153 and .lua), as
--  far as the camera hold uses it. tests/camera_hold_spec.lua checks it against the export.
--  * Children: CancelButton (its OnHide resets its animations, .lua:315, only counted here) and a
--    hidden Cooldown, whose OnLoad swaps its SetCooldown (.lua:498). Art: Background, Frame, Pointer.
--  * Input scripts turn their input on at creation, the worst case allowed by UI.xsd's autoEnableInput
--    default (:487). Whether the client does this for gamepad input isn't confirmed.
--  * (On M, like M.GetTemplateInfo, because this file is at Lua's limit of 200 locals.)
--  * Scripts resolve before OnLoad runs. Blizzard's OnLoad (.lua:18) joins InputUtil's list.
--  * The stick handler (.lua:564) passes Left and Movement before it reads the frame, and returns
--    nothing for other sticks. The fake raises if it gets to the wheel code without OnLoad's fields.
function M.ApplyRadialWheelTemplate(frame)
  local cancel = RawFrame("Frame", nil, frame)
  cancel.ignoreScaleChangesOnSelect, cancel.enabledOverride = true, true
  cancel.SelectedTexture = cancel:CreateTexture(nil, "ARTWORK")
  cancel.SelectedTexture:Hide()
  function cancel:SetSelected(state)
    self.isSelected = state
    self.SelectedTexture:SetShown(state and self.enabledOverride)
  end
  cancel.scripts.OnHide = function() M.radialButtonHides = M.radialButtonHides + 1 end
  local cooldown = RawFrame("Cooldown", nil, frame)
  cooldown.shown = false
  cooldown.SetCooldownBase, cooldown.SetCooldown = cooldown.SetCooldown, function() end
  frame.CancelButton, frame.Cooldown = cancel, cooldown
  for _, key in ipairs({ "Background", "Frame", "Pointer" }) do frame[key] = frame:CreateTexture(nil, "OVERLAY") end
  function frame:OnLoad()
    self.wedgeAngleOffsetInitial = math.pi / 2
    M.inputTransitions[#M.inputTransitions + 1] = self
  end
  function frame:IsOnCooldown()
    return self.cooldownInfo and _G.GetTime() * 1000 < self.cooldownInfo.endTimeMs
  end
  function frame.ProcessGamepadButtonDown(_, button) return button ~= "PAD2" end
  function frame:ProcessGamepadStickInput(stick, x, y)
    if stick == "Left" or stick == "Movement" then return true end
    if self.processStickInputStarted and x == 0 and y == 0 then self:EndGamepadStickSelection() end
    if math.sqrt(_G.Square(x) + _G.Square(y)) <= 0.5 then return end
    self.CancelButton:SetSelected(false)
    if self:IsOnCooldown() then
      self.Pointer:Hide()
      return
    end
    error("the radial wheel's selection code ran")
  end
  frame.scripts.OnLoad = frame.OnLoad
  frame.scripts.OnGamePadButtonDown = frame.ProcessGamepadButtonDown
  frame.scripts.OnGamePadStick = frame.ProcessGamepadStickInput
  frame.blizzardStickHandler = frame.scripts.OnGamePadStick
  frame.gamePadButtonEnabled, frame.gamePadStickEnabled = true, true
end

--- M.missingInheritedMakesPlain picks what happens when an addon template's parent is missing: raise
--  (the default) or a plain frame. It isn't known which one the client does.
local function TemplateKnown(name, frameType)
  if M.missingTemplates[name] then return false end
  local xml = M.xmlTemplates[name]
  if xml then
    return xml.frameType == frameType
      and (M.missingInheritedMakesPlain or TemplateKnown(xml.inherits, frameType))
  end
  if name == "GamepadTabIndicatorsTemplate" then return _G.GamepadTabIndicatorsMixin ~= nil end
  local entry = KNOWN_TEMPLATES[name]
  if not entry then return false end
  return entry == true or entry[frameType] == true
end

--- Applies one inherited template; unknown names error like the client.
local ApplyTemplate
function ApplyTemplate(frame, template, name)
  if template == "GamepadTabIndicatorsTemplate" and _G.GamepadTabIndicatorsMixin then
    ApplyTabIndicatorsTemplate(frame, name)
  elseif template == "SmartNavigationIgnoredTemplate" then -- key-value only, like the client's
    frame.smartNavigationIgnored = true
  elseif template == "SecureActionButtonTemplate" then
    -- Like the client's template (SecureFrameTemplate + OnClick only), it registers no clicks:
    -- the plain "LeftButtonUp" default applies until the addon calls RegisterForClicks.
    frame.protected = true
    frame.scripts.OnClick = SecureActionOnClick
  elseif template == "SecureFrameTemplate" then
    frame.protected = true
  elseif template == "SecureHandlerBaseTemplate" or template == "SecureHandlerStateTemplate"
    or template == "SecureHandlerClickTemplate" then
    -- The XML templates inherit SecureFrameTemplate and size the frame 2x2. State also reacts to
    -- "state-<id>" attribute changes; Click runs the "_onclick" snippet.
    frame.protected = true
    frame.width, frame.height = 2, 2
    -- SecureHandler_OnLoad's helper methods, forwarding to the globals (looked up at call time).
    function frame:Execute(body) return _G.SecureHandlerExecute(self, body) end
    function frame:WrapScript(target, script, pre, post)
      return _G.SecureHandlerWrapScript(target, script, self, pre, post)
    end
    function frame:SetFrameRef(label, ref) return _G.SecureHandlerSetFrameRef(self, label, ref) end
    function frame.UnwrapScript() error("UnwrapScript is not emulated", 2) end
    if template == "SecureHandlerStateTemplate" then frame.stateTemplate = true end
    if template == "SecureHandlerClickTemplate" then frame.scripts.OnClick = Secure.OnClickSnippet end
  elseif template == "ButtonFrameTemplate" then
    ApplyButtonFrameTemplate(frame, name)
  elseif template == "DefaultPanelTemplate" then
    M.ApplyDefaultPanelTemplate(frame, name)
  elseif template == "InsetFrameTemplate" then
    ApplyInsetTemplate(frame)
  elseif template == "PanelTopTabButtonTemplate" then
    ApplyTopTabTemplate(frame, name)
  elseif template == "InputBoxTemplate" then
    ApplyInputBoxTemplate(frame)
  elseif template == "UIPanelCloseButton" then
    ApplyCloseButtonTemplate(frame)
  elseif template == "UIPanelButtonTemplate" then
    ApplyPanelButtonTemplate(frame, name)
  elseif template == "CooldownFrameTemplate" then
    -- Like Cooldown.xml: fills its parent (setAllPoints) and starts hidden.
    frame.cooldownTemplate = true
    frame.allPoints = frame.parent
    frame.shown = false
  elseif template == "RadialWheelFrameTemplate" then
    M.ApplyRadialWheelTemplate(frame)
  elseif M.xmlTemplates[template] then
    -- The parent's parts come first. A script replaces the inherited one unless its `inherit`
    -- attribute is "prepend" or "append" (UI.xsd:485, SCRIPTINHERITTYPE).
    local xml = M.xmlTemplates[template]
    if TemplateKnown(xml.inherits, frame.frameType) then ApplyTemplate(frame, xml.inherits, name) end
    for key in pairs(M.templateOmits[xml.inherits] or {}) do frame[key] = nil end
    if xml.hidden then frame.shown = false end
    for script, new in pairs(xml.scripts) do
      local old, fn = frame.scripts[script], new.fn
      if old and new.inherit == "append" then
        fn = function(...) old(...) return new.fn(...) end
      elseif old and new.inherit == "prepend" then
        fn = function(...) new.fn(...) return old(...) end
      end
      frame.scripts[script] = fn
    end
  else
    return false
  end
  return true
end

--- `template` may be a comma-separated list, like the client's. Every name is checked before
--  the frame is created, so an unknown one (or one that doesn't fit the frame type) creates nothing.
local function NewFrame(frameType, name, parent, template)
  if template == nil then return RawFrame(frameType, name, parent) end
  local names = {}
  for part in tostring(template):gmatch("[^,]+") do
    local trimmed = part:gsub("^%s+", ""):gsub("%s+$", "")
    if not TemplateKnown(trimmed, frameType) then
      error("CreateFrame: Couldn't find inherited node \"" .. trimmed .. "\"", 2)
    end
    names[#names + 1] = trimmed
  end
  local frame = RawFrame(frameType, name, parent)
  frame.template, frame.templates = template, names
  for _, templateName in ipairs(names) do
    ApplyTemplate(frame, templateName, name)
    for key in pairs(M.templateOmits[templateName] or {}) do frame[key] = nil end
  end
  -- Only the fake wheel and XML templates set scripts.OnLoad. Like the client, it runs last.
  if frame.scripts.OnLoad then InsecureCall(frame.scripts.OnLoad, frame) end
  return frame
end

--- The client's C_XMLUtil.GetTemplateInfo (XMLUtilDocumentation.lua; MayReturnNothing). Only the fields
--  Sofabound reads are modeled, and only for addon XML templates and the templates above.
function M.GetTemplateInfo(name)
  assert(type(name) == "string", "GetTemplateInfo: name must be a string")
  if M.missingTemplates[name] then return end
  local xml = M.xmlTemplates[name]
  if xml then return { type = xml.frameType, inherits = xml.inherits } end
  if KNOWN_TEMPLATES[name] then return { type = "Frame" } end
end

--- Loads an addon XML file. It only knows virtual <Frame> templates with one parent and inline script
--  bodies, and raises on anything else. Like the client, a missing parent doesn't matter until a frame
--  is made (assumed: the export can't show whether the client logs a warning at load).
function M.LoadXML(text)
  local function Attributes(list)
    local found = {}
    for key, value in list:gmatch('([%w:]+)%s*=%s*"([^"]*)"') do found[key] = value end
    return found
  end
  text = text:gsub("<!%-%-.-%-%->", "")
  local body = assert(text:match("^%s*<Ui[^>]*>(.*)</Ui>%s*$"), "LoadXML: no <Ui> element")
  local rest = body:gsub("<Frame%s+([^>]-)>(.-)</Frame>", function(attributes, inner)
    local frame = Attributes(attributes)
    for key in pairs(frame) do
      assert(key == "name" or key == "inherits" or key == "hidden" or key == "virtual",
        "LoadXML: attribute not emulated: " .. key)
    end
    assert(frame.virtual == "true" and frame.name and frame.inherits, "LoadXML: only virtual templates with a parent")
    local scripts = {}
    local extra = inner:gsub("<Scripts>(.-)</Scripts>", function(list)
      local left = list:gsub("<(On%a+)([^>/]*)>(.-)</%1>", function(script, options, code)
        options = Attributes(options)
        for key in pairs(options) do assert(key == "inherit", "LoadXML: attribute not emulated: " .. key) end
        local fn = assert(loadstring("local self = ... " .. code, "@" .. frame.name .. ":" .. script))
        scripts[script] = { fn = fn, inherit = options.inherit }
        return ""
      end)
      assert(not left:find("%S"), "LoadXML: script not emulated: " .. left)
      return ""
    end)
    assert(not extra:find("%S"), "LoadXML: element not emulated: " .. extra)
    M.xmlTemplates[frame.name] = {
      frameType = "Frame", inherits = frame.inherits, hidden = frame.hidden == "true", scripts = scripts,
    }
    return ""
  end)
  assert(not rest:find("%S"), "LoadXML: element not emulated: " .. rest)
end

--- Fires `event` on every registered frame (by RegisterUnitEvent: only for its units). An error a
--  handler reports to geterrorhandler() is re-raised afterwards so the spec fails, unless the spec set
--  M.expectErrors (then it's only recorded in M.errors).
function M.FireEvent(event, ...)
  local before = #M.errors
  for _, frame in ipairs(M.frames) do
    local handler = frame.scripts.OnEvent
    local units = frame.eventUnits and frame.eventUnits[event]
    if frame.events[event] and handler and (not units or units[(...)]) then
      handler(frame, event, ...)
    end
  end
  if #M.errors > before and not M.expectErrors then
    error(M.errors[before + 1], 0)
  end
end

---------------------------------------------------------------------------
-- Secure handlers, restricted snippets, state drivers and gamepad state (spec 008).
-- Written from how the API is documented and observed, not copied from Blizzard's
-- SecureHandlers.lua: handles, snippet signatures, wrapped clicks and state drivers behave as
-- the client's do, and anything not emulated raises so a snippet can't quietly rely on it.
---------------------------------------------------------------------------
local handleFrames, frameHandles = {}, {} -- handle -> frame, frame -> handle (cleared by Reset)

local function IsFrame(value)
  return type(value) == "table" and value.frameType ~= nil
end

local function Finish(ok, ...)
  secureDepth = secureDepth - 1
  if not ok then error((...), 0) end
  return ...
end
--- Runs fn as secure code: protected frames can change in combat while it runs.
local function CallSecure(fn, ...)
  secureDepth = secureDepth + 1
  return Finish(pcall(fn, ...))
end

-- The restricted environment's globals (read through to the real ones at call time). The bare
-- trig globals use degrees, like the client's; only the math table is in radians. No _G, no
-- CreateFrame, no C_ tables. The client also has restricted type, pairs, ipairs, next, unpack,
-- newtable, copytable, wipe, tinsert, tremove and table.*; those are NOT emulated here, so a snippet
-- that uses them fails in the tests. math and string here are the real (writable) tables; the client
-- gives read-only proxies.
local MATH_NAMES = { "abs", "ceil", "floor", "exp", "log", "log10", "max", "min", "frexp", "ldexp", "random" }
local STRING_NAMES = {
  format = "format", gmatch = "gmatch", gsub = "gsub", strbyte = "byte", strchar = "char",
  strfind = "find", strlen = "len", strlower = "lower", strmatch = "match", strrep = "rep",
  strrev = "reverse", strsub = "sub", strupper = "upper",
}
local DEGREES = {
  sin = function(x) return math.sin(math.rad(x)) end,
  cos = function(x) return math.cos(math.rad(x)) end,
  tan = function(x) return math.tan(math.rad(x)) end,
  asin = function(x) return math.deg(math.asin(x)) end,
  acos = function(x) return math.deg(math.acos(x)) end,
  atan = function(x) return math.deg(math.atan(x)) end,
  atan2 = function(y, x) return math.deg(math.atan2(y, x)) end,
  deg = math.deg, rad = math.rad, mod = math.fmod,
}
local SIMPLE_NAMES = { math = true, string = true, select = true, tonumber = true, tostring = true }

local function DeepCopy(value)
  if type(value) ~= "table" then return value end
  local copy = {}
  for k, v in pairs(value) do copy[k] = DeepCopy(v) end
  return copy
end

--- Tables cross into restricted code as copies, so a snippet can't change the real state.
local function GetGamePadStateCopy()
  return DeepCopy(M.gamepadState)
end

local function RestrictedGlobal(name)
  if name == "GetGamePadState" then return GetGamePadStateCopy end
  if name == "rawtype" then return type end
  if name == "strsplit" or name == "strtrim" then return _G[name] end
  if name == "strconcat" then return function(...) return table.concat({ ... }) end end
  if name == "strjoin" then
    return function(sep, ...) return table.concat({ ... }, sep) end
  end
  if SIMPLE_NAMES[name] then return _G[name] end
  if STRING_NAMES[name] then return string[STRING_NAMES[name]] end
  if DEGREES[name] then return DEGREES[name] end
  for _, mathName in ipairs(MATH_NAMES) do
    if mathName == name then return math[name] end
  end
  return nil
end

--- One persistent snippet environment per header frame.
local function SnippetEnv(frame)
  if not frame.snippetEnv then
    frame.snippetEnv = setmetatable({}, { __index = function(_, key) return RestrictedGlobal(key) end })
  end
  return frame.snippetEnv
end

--- Like the client's restricted-closure builder: the body can't contain "function" (even in a comment
--  or string) or "{" / "}", and the signature may only hold [a-zA-Z_0-9, ] plus trailing dots.
local function Compile(body, signature, env)
  if body:find("function", 1, true) then error("The function keyword is not permitted", 0) end
  if body:find("[{}]") then error("Direct table creation is not permitted", 0) end
  if signature:find("function", 1, true) then error("The function keyword is not permitted", 0) end
  if not signature:match("^[a-zA-Z_0-9, ]*[.]*$") then
    error("Signature contains invalid characters (" .. signature .. ")", 0)
  end
  local chunk, err = loadstring("return function(" .. signature .. ") " .. body .. "\nend", "=snippet")
  if not chunk then error("snippet compile error: " .. tostring(err), 0) end
  setfenv(chunk, env)
  return chunk()
end

local HANDLE = {}
local HandleMeta = {
  __index = function(_, key)
    local method = HANDLE[key]
    if method then return method end
    error("handle method not emulated: " .. tostring(key), 2)
  end,
  __newindex = function() error("frame handles can't be changed", 2) end,
}

local function GetHandle(frame)
  local handle = frameHandles[frame]
  if not handle then
    handle = setmetatable({}, HandleMeta)
    handleFrames[handle], frameHandles[frame] = frame, handle
  end
  return handle
end

--- Like the client's scrub(): each value that is a string, number or boolean passes; anything else
--  (frame handles, tables, closures, userdata) becomes nil. The argument count is kept.
local function Scrub(...)
  local n = select("#", ...)
  if n == 0 then return end
  local out = { ... }
  for i = 1, n do
    local kind = type(out[i])
    if kind ~= "string" and kind ~= "number" and kind ~= "boolean" then out[i] = nil end
  end
  return unpack(out, 1, n)
end
M.Scrub = Scrub

--- Runs `body` against header `header`'s environment with signature "owner, self, <rest>": owner is the
--  header's handle, self the handle of `selfFrame`. Like the client's restricted closures, only `self`
--  keeps a frame handle: every argument after it goes through Scrub, so a handle passed in `...`
--  arrives as nil.
local function RunSnippet(header, selfFrame, body, signature, ...)
  local fn = Compile(body, "owner, self" .. signature, SnippetEnv(header))
  return CallSecure(fn, GetHandle(header), GetHandle(selfFrame), Scrub(...))
end

function Secure.RunState(frame, stateid, value)
  local body = frame.attributes["_onstate-" .. stateid]
  if type(body) == "string" then RunSnippet(frame, frame, body, ", stateid, newstate", stateid, value) end
end

function Secure.OnClickSnippet(self, button, down)
  local body = self.attributes._onclick
  if type(body) == "string" then RunSnippet(self, self, body, ", button, down", button, down) end
end

local function SecureBind(frame, priority, key, buttonName, mouseButton)
  M.overrideCalls[#M.overrideCalls + 1] = {
    kind = "set", owner = frame, key = key, button = buttonName, inCombat = M.inCombat, secure = true,
  }
  M.overrideBindings[frame] = M.overrideBindings[frame] or {}
  bindingSeq = bindingSeq + 1
  local binding = { button = buttonName, mouse = mouseButton, priority = priority and true or false }
  bindingOrder[binding] = bindingSeq
  M.overrideBindings[frame][key] = binding
end

local function HandleFrame(handle)
  return assert(handleFrames[handle], "Invalid frame handle")
end

function HANDLE:GetAttribute(name)
  if type(name) ~= "string" or name:match("^_") then return nil end
  local value = HandleFrame(self).attributes[name]
  if IsFrame(value) then return GetHandle(value) end
  local kind = type(value)
  if kind == "string" or kind == "number" or kind == "boolean" then return value end
  return nil
end

--- The restricted rules: the name can't start with "_"; the value is a string, number, boolean,
--  nil or a frame handle (stored as its frame).
function HANDLE:SetAttribute(name, value)
  local frame = HandleFrame(self)
  if type(name) ~= "string" or name:match("^_") then error("Invalid attribute name", 2) end
  local target = handleFrames[value]
  if target then
    value = target
  else
    local kind = type(value)
    if kind ~= "string" and kind ~= "nil" and kind ~= "number" and kind ~= "boolean" then
      error("Invalid attribute value", 2)
    end
  end
  CallSecure(frame.SetAttribute, frame, name, value)
end

function HANDLE:GetFrameRef(label)
  if type(label) ~= "string" then return nil end
  local value = HandleFrame(self).attributes["frameref-" .. label]
  if IsFrame(value) then return GetHandle(value) end
  return nil
end

--- Like the client, Show/Hide also clear/set the "statehidden" attribute unless skipAttr is true.
function HANDLE:Show(skipAttr)
  local frame = HandleFrame(self)
  CallSecure(frame.Show, frame)
  if not skipAttr then CallSecure(frame.SetAttribute, frame, "statehidden", nil) end
end
function HANDLE:Hide(skipAttr)
  local frame = HandleFrame(self)
  CallSecure(frame.Hide, frame)
  if not skipAttr then CallSecure(frame.SetAttribute, frame, "statehidden", true) end
end
function HANDLE:IsShown() return HandleFrame(self):IsShown() end
function HANDLE:IsVisible() return HandleFrame(self):IsVisible() end
function HANDLE:GetName() return HandleFrame(self):GetName() end

--- Not blocked in combat: secure code may bind. The target name can't contain ":".
function HANDLE:SetBindingClick(priority, key, name, button)
  local frame = HandleFrame(self)
  if handleFrames[name] then name = handleFrames[name]:GetName() end
  if type(name) ~= "string" or name:find(":", 1, true) then error("Invalid click target name", 2) end
  if button ~= nil and type(button) ~= "string" then error("Invalid button name", 2) end
  assert(type(key) == "string", "SetBindingClick: key must be a string")
  SecureBind(frame, priority, key, name, button)
end

function HANDLE:ClearBindings()
  local frame = HandleFrame(self)
  M.overrideCalls[#M.overrideCalls + 1] = {
    kind = "clear", owner = frame, inCombat = M.inCombat, secure = true,
  }
  M.overrideBindings[frame] = nil
end

function HANDLE:ClearBinding(key)
  local frame = HandleFrame(self)
  M.overrideCalls[#M.overrideCalls + 1] = {
    kind = "clearkey", owner = frame, key = key, inCombat = M.inCombat, secure = true,
  }
  local keys = M.overrideBindings[frame]
  if keys then
    keys[key] = nil
    if next(keys) == nil then M.overrideBindings[frame] = nil end
  end
end

function HANDLE:EnableGamePadStick(enable)
  local frame = HandleFrame(self)
  CallSecure(frame.EnableGamePadStick, frame, enable)
end
function HANDLE:IsGamePadStickEnabled() return HandleFrame(self):IsGamePadStickEnabled() end

--- Runs the snippet stored in this frame's attribute `name`, with self and owner both this handle.
--  Arguments and return values are scrubbed (frame handles become nil), like the client.
function HANDLE:RunAttribute(name, ...)
  local frame = HandleFrame(self)
  local body = frame.attributes[name]
  if type(name) ~= "string" then error("Invalid snippet attribute", 2) end
  if type(body) ~= "string" then error("Invalid snippet body", 2) end
  return Scrub(RunSnippet(frame, frame, body, ", ...", ...))
end

local function Block(frame, kind)
  M.blocked[#M.blocked + 1] = { kind = kind, frame = frame, inCombat = true }
end

--- Reports an error to the error handler, like Blizzard's SoftError.
function Secure.SoftError(err) _G.geterrorhandler()(err) end

--- Runs a wrapped handler as Wrapped_Click does: its error goes to the error handler, and the click
--  carries on. Returns the error, if any, for Secure.Reraise.
function Secure.CallWrapped(handler, ...)
  if type(handler) ~= "function" then return nil end
  local ok, err = pcall(handler, ...)
  if ok then return nil end
  Secure.SoftError(err)
  return { err = err }
end
--- Unlike the client, raises a wrapped handler's error after the click, so a test can't miss it,
--  unless the test set M.expectErrors.
function Secure.Reraise(failure)
  if failure and not M.expectErrors then error(failure.err, 0) end
end

--- What the client's attribute handler does (API_OnAttributeChanged, "_wrap"). OnClick is the only
--  script this fake wraps. The click matches Wrapped_Click, and tests/ring_bar_watch_spec.lua compares
--  it with Blizzard's real code:
--  * The pre-body runs as (self, button, down), with `owner` the header handle. Its first result:
--    false cancels the click, any other true value replaces the mouse button (as a string). Its second
--    result is `message`.
--  * Then the wrapped handler gets every argument. Its results are dropped.
--  * The post-body (self, message, button, down) runs only if message isn't nil.
--  * In combat, the pre-body is skipped on an unprotected frame. Both bodies are always skipped on a
--    frame that isn't explicitly protected, because it has no protected handle.
function Secure.Wrap(frame, script, header, preBody, postBody)
  if not select(2, header:IsProtected()) then error("Header frame must be explicitly protected", 0) end
  if not frame:HasScript(script) then error("Frame does not support script '" .. script .. "'", 0) end
  if M.wrapTainted then error("Wrap frame cannot be used", 0) end -- Blizzard's `not issecure()`
  -- Each wrap keeps the handler it replaced in its own closure, so wraps stack (the newest runs first).
  local inner = frame.scripts[script]
  frame.scripts[script] = function(self, button, down, ...)
    local message, newButton
    local hasHandle = select(2, self:IsProtected())
    if hasHandle and (not M.inCombat or self:IsProtected()) then
      newButton, message = RunSnippet(header, self, preBody, ", button, down", button, down)
      if newButton == false then return end
      if newButton then button = tostring(newButton) end
    end
    local failure = Secure.CallWrapped(inner, self, button, down, ...)
    if hasHandle and postBody and message ~= nil then
      RunSnippet(header, self, postBody, ", message, button, down", message, button, down)
    end
    Secure.Reraise(failure)
  end
end

--- Like the client's: it raises the errors found before the attribute is set. An error in the attribute
--  handler (Secure.Wrap) goes to the error handler instead, so the caller can't catch it. A forbidden
--  header makes the frame forbidden too. Blocked in combat, because the API frame is protected.
local function SecureHandlerWrapScript(frame, script, header, preBody, postBody)
  frame = M.GAMEPAD_BAR.Real(frame)
  if not IsFrame(frame) then error("Invalid frame", 2) end
  if frame.accessConstraints or frame.forbiddenAspects then
    error("Cannot use SecureHandlers API on forbidden frames", 2)
  end
  if type(script) ~= "string" then error("Invalid script id", 2) end
  if script ~= "OnClick" then error("wrapped script not emulated: " .. script, 2) end
  if not IsFrame(header) then error("Invalid header frame", 2) end
  if header.accessConstraints or header.forbiddenAspects then
    frame.accessConstraints = true
    error("Cannot use SecureHandlers API on forbidden frames", 2)
  end
  if not header.protected then error("Header frame must be explicitly protected", 2) end
  if type(preBody) ~= "string" then error("Invalid pre-handler body", 2) end
  if postBody ~= nil and type(postBody) ~= "string" then error("Invalid post-handler body", 2) end
  if M.inCombat then return Block(frame, "SecureHandlerWrapScript") end
  local ok, err = pcall(Secure.Wrap, frame, script, header, preBody, postBody)
  if not ok then return Secure.SoftError(err) end
  M.wraps[#M.wraps + 1] = { frame = frame, script = script, header = header, pre = preBody, post = postBody }
end

--- Replaces SecureHandlerWrapScript with the one in the export's SecureHandlers.lua, so wraps and
--  clicks run Blizzard's real code. Call it after Reset (LoadAddon's beforeLoad). Returns false
--  without the export. What it needs from the client is faked here: the API frame (protected; an
--  error in its attribute script goes to the error handler), frame handles (explicitly protected
--  frames only) and the restricted environment (RunSnippet). Not faked: taint. issecure() is true
--  unless M.wrapTainted is set. A wrapped handler's error only goes to the error handler, so tests
--  that use this must check M.errors.
function M.UseRealSecureHandlers()
  local path = M.BlizzardUIPath() .. "/Blizzard_RestrictedAddOnEnvironment/SecureHandlers.lua"
  local file = io.open(path, "r")
  if not file then return false end
  file:close()
  local api = { attributes = {}, scripts = {} }
  for _, name in ipairs({ "HasAccessConstraints", "HasAnyForbiddenAspects" }) do api[name] = Frame[name] end
  function api.SetForbidden(frame) frame.accessConstraints = true end
  function api:SetScript(name, fn) self.scripts[name] = fn end
  function api:GetAttribute(name) return self.attributes[name] end
  function api:SetAttribute(name, value)
    if M.inCombat then
      if name == "_wrap" then Block(self.attributes._apiframe, "SecureHandlerWrapScript") end
      return
    end
    self.attributes[name] = value
    local ok, err = pcall(self.scripts.OnAttributeChanged, self, name, value)
    if not ok then Secure.SoftError(err) end
  end
  local env = setmetatable({
    issecure = function() return not M.wrapTainted end,
    forceinsecure = function() end,
    -- Only Blizzard's wrapped handlers and its SoftError use it here. The rest run as a plain call.
    securecall = function(fn, ...) return fn(...) end,
    CreateFrame = function() return api end,
    C_Widget = { IsFrameWidget = IsFrame },
    GetFrameHandle = function(frame) return select(2, frame:IsProtected()) and frame or nil end,
    GetManagedEnvironment = function(header) return header end,
    CallRestrictedClosure = function(_, signature, header, _, body, selfFrame, ...)
      return RunSnippet(header, selfFrame, body, signature:gsub("^self", "", 1):gsub("^,", ", ", 1), ...)
    end,
  }, { __index = _G })
  setfenv(assert(loadfile(path)), env)()
  _G.SecureHandlerWrapScript = function(frame, script, header, preBody, postBody)
    frame = M.GAMEPAD_BAR.Real(frame)
    local before = IsFrame(frame) and frame.scripts[script]
    env.SecureHandlerWrapScript(frame, script, header, preBody, postBody)
    if frame.scripts[script] ~= before then
      M.wraps[#M.wraps + 1] = { frame = frame, script = script, header = header, pre = preBody, post = postBody }
    end
  end
  return true
end

--- Blocked (recorded in M.blocked) in combat, like the client.
local function SecureHandlerExecute(frame, body)
  if not IsFrame(frame) then error("Invalid header frame", 2) end
  if not frame.protected then error("Header frame must be explicitly protected", 2) end
  if type(body) ~= "string" then error("Invalid body", 2) end
  if M.inCombat then return Block(frame, "SecureHandlerExecute") end
  RunSnippet(frame, frame, body, "")
end

--- Sets attribute "frameref-<label>"; blocked in combat.
local function SecureHandlerSetFrameRef(frame, label, ref)
  if not IsFrame(frame) then error("Invalid frame", 2) end
  if type(label) ~= "string" then error("Invalid label", 2) end
  if not IsFrame(ref) then error("Invalid reference frame", 2) end
  if M.inCombat then return Block(frame, "SecureHandlerSetFrameRef") end
  frame.attributes["frameref-" .. label] = ref
end

-- Macro conditions the fake knows by name (tests set them true in M.macroConditions); any other
-- name raises, so a typo in a driver string can't pass silently. "unit" marks a condition about a unit.
-- Like the client, a group with no `@unit` (or `target=unit`) checks "target": `[dead]` means the
-- target is dead. Tests set the target's in M.macroConditions itself and another unit's in a
-- sub-table, e.g. { ["@player"] = { dead = true } }. The target's only go at the top level: an
-- ["@target"] sub-table is never read.
local KNOWN_CONDITIONS = {
  dead = "unit", vehicleui = true, petbattle = true, combat = true, mounted = true, flying = true,
  stealth = true, harm = "unit", help = "unit", exists = "unit", swimming = true, indoors = true,
  outdoors = true, form = true, stance = true, bonusbar = true, possessbar = true, overridebar = true,
}

local function ConditionHolds(text, unit)
  local written = text:match("^%s*(%a+)")
  if not written then error("bad macro condition: " .. text, 0) end
  local conditions, name, negated = M.macroConditions, written, false
  local base = written:match("^no(%a+)$")
  if base and not KNOWN_CONDITIONS[written] and conditions[written] == nil then name, negated = base, true end
  if not KNOWN_CONDITIONS[name] and conditions[name] == nil then error("unknown macro condition: " .. written, 0) end
  if KNOWN_CONDITIONS[name] == "unit" and unit ~= "target" then conditions = conditions["@" .. unit] or {} end
  return (conditions[name] and true or false) ~= negated
end

local function GroupHolds(group)
  -- The unit a condition item names (`@player` or `target=player`), or nil when it's a condition.
  local function UnitOf(condition)
    return condition:match("^%s*@(%w+)%s*$") or condition:match("^%s*target%s*=%s*(%w+)%s*$")
  end
  local unit = "target"
  for condition in (group .. ","):gmatch("([^,]*),") do
    unit = UnitOf(condition) or unit
  end
  for condition in (group .. ","):gmatch("([^,]*),") do
    if condition:match("%S") and not UnitOf(condition) and not ConditionHolds(condition, unit) then
      return false
    end
  end
  return true
end

--- "[c1][c2,c3] v1; v2": brackets are OR, commas inside one are AND; a clause with no brackets always
--  matches. Returns the first matching clause's value, or nil.
local function ParseDriverValues(values)
  for clause in (values .. ";"):gmatch("([^;]*);") do
    local rest, groups = clause, {}
    while true do
      local group, after = rest:match("^%s*%[([^%]]*)%]()")
      if not group then break end
      groups[#groups + 1] = group
      rest = rest:sub(after)
    end
    local value = rest:match("^%s*(.-)%s*$")
    if #groups == 0 then
      if value ~= "" then return value end
    else
      for _, group in ipairs(groups) do
        if GroupHolds(group) then return value end
      end
    end
  end
  return nil
end

local function ResolveDriver(driver)
  local value = ParseDriverValues(driver.values)
  if value == nil then return end
  if value == "nil" then value = nil else value = tonumber(value) or value end
  local attribute = "state-" .. driver.state
  if driver.frame.attributes[attribute] ~= value then
    CallSecure(driver.frame.SetAttribute, driver.frame, attribute, value)
  end
end

--- Stores the driver and evaluates it at once; blocked in combat (the client's state-driver manager is
--  a protected frame). A second call for the same frame and state replaces the values.
local function RegisterStateDriver(frame, state, values)
  if not IsFrame(frame) then error("Invalid frame", 2) end
  if type(state) ~= "string" or state:sub(1, 1) == "_" or type(values) ~= "string" or values == "" then return end
  if M.inCombat then return Block(frame, "RegisterStateDriver") end
  local driver
  for _, existing in ipairs(M.drivers) do
    if existing.frame == frame and existing.state == state then driver = existing end
  end
  if not driver then
    driver = { frame = frame, state = state }
    M.drivers[#M.drivers + 1] = driver
  end
  driver.values = values
  ResolveDriver(driver)
end

local function UnregisterStateDriver(frame, state)
  if M.inCombat then return Block(frame, "UnregisterStateDriver") end
  for i, driver in ipairs(M.drivers) do
    if driver.frame == frame and driver.state == state then
      table.remove(M.drivers, i)
      return
    end
  end
end

--- Replaces M.macroConditions and re-evaluates every driver, the way the client does on its events.
function M.SetMacroConditions(conditions)
  M.macroConditions = conditions or {}
  local drivers = {}
  for i, driver in ipairs(M.drivers) do drivers[i] = driver end
  for _, driver in ipairs(drivers) do ResolveDriver(driver) end
end

---------------------------------------------------------------------------
-- /click and gamepad state
---------------------------------------------------------------------------
--- The client's StringToBoolean: leading 0/n/f, "off" and "disabled" are false; leading 1-9/y/t, "on"
--  and "enabled" are true; anything else (including "") is the default.
local function StringToBoolean(text, default)
  text = text:lower()
  local first = text:sub(1, 1)
  if first == "0" or first == "n" or first == "f" or text == "off" or text == "disabled" then return false end
  if first:match("[1-9yt]") or text == "on" or text == "enabled" then return true end
  return default
end

--- The /click slash command: "name [mouseButton [down]]". The button defaults to LeftButton and `down`
--  to false (so `down` is false unless the text says otherwise). Clicks _G[name] when it's a Button.
--  Unlike the client it doesn't run SecureCmdOptionParse, so macro conditions in the text aren't read.
--  Returns whether it clicked.
function M.RunClickCommand(text)
  text = tostring(text):gsub("^%s+", ""):gsub("%s+$", "")
  local name, mouseButton, down = text:match("([^%s]+)%s+([^%s]+)%s*(.*)")
  if not name then name = text end
  mouseButton = mouseButton or "LeftButton"
  down = StringToBoolean(down or "", false)
  local button = _G[name]
  if IsFrame(button) and (button.frameType == "Button" or button.frameType == "CheckButton") then
    button:Click(mouseButton, down)
    return true
  end
  return false
end

--- Sets stick `index` (1-based, like state.sticks) to x, y with len = sqrt(x^2 + y^2); other sticks in
--  M.gamepadState are kept. stickCount is at least 2.
function M.SetStick(index, x, y)
  local state = M.gamepadState
  if not state then
    state = { stickCount = 2, sticks = {}, buttons = {}, axes = {} }
    M.gamepadState = state
  end
  state.sticks[index] = { x = x, y = y, len = math.sqrt(x * x + y * y) }
  if index > state.stickCount then state.stickCount = index end
end

--- Moves the stick named `stick` (a config name such as "Movement" or "Camera"; the client passes
--  names, not indexes) to x, y and delivers OnGamePadStick(frame, stick, x, y) to every visible frame
--  with EnableGamePadStick(true), in creation order (the client's frame order isn't emulated).
--  Like the client (SoftCursor.lua OnGamePadStick, InputAxisBinding.lua): a handler returning true
--  passes the input on; any other return consumes it and stops delivery. A frame with stick input
--  enabled but no handler passes it on. Returns true when every handler passed it on, false when one
--  consumed it. Doesn't change M.gamepadState. This only says what the handlers returned: for an
--  addon's handler, the client blocks the stick whatever it returns. Use M.SticksReachGame for that.
function M.FireGamePadStick(stick, x, y)
  assert(type(stick) == "string", "FireGamePadStick: stick must be a config name")
  for _, frame in ipairs(M.frames) do
    if frame.gamePadStickEnabled and frame:IsVisible() then
      local handler = frame.scripts.OnGamePadStick
      if handler and handler(frame, stick, x or 0, y or 0) ~= true then return false end
    end
  end
  return true
end

--- Whether the left and right sticks at x, y (default 1, 0) reach the game: movement, camera. The
--  rules come from in-game tests on 2026-11-30 (spec 023), for each visible frame with stick input on:
--  (a) with no handler, it blocks nothing;
--  (b) a handler set by addon code blocks both sticks, whatever it returns;
--  (c) the Blizzard template's own handler decides: it passes "Left" and "Movement" and blocks the rest.
--  A changed script (SetScript, HookScript or addon XML) counts as (b). Replacing the method on the
--  frame doesn't change the script here, so static checks ban it. The stubs can't show taint, so only
--  an in-game test can prove that the client treats a frame's handler as Blizzard's. Every handler
--  runs, so an error in one fails the test.
function M.SticksReachGame(x, y)
  local function Reaches(stick)
    local reaches = true
    for _, frame in ipairs(M.frames) do
      local handler = frame.scripts.OnGamePadStick
      if frame.gamePadStickEnabled and handler and frame:IsVisible() then
        local passed = handler(frame, stick, x or 1, y or 0) == true
        if handler ~= frame.blizzardStickHandler or not passed then reaches = false end
      end
    end
    return reaches
  end
  local left, movement, right, camera = Reaches("Left"), Reaches("Movement"), Reaches("Right"), Reaches("Camera")
  return left and movement, right or camera
end

---------------------------------------------------------------------------
-- Timers
---------------------------------------------------------------------------
local function TimerAfter(seconds, fn)
  assert(type(seconds) == "number", "C_Timer.After: seconds must be a number")
  assert(type(fn) == "function", "C_Timer.After: callback must be a function")
  timerSeq = timerSeq + 1
  M.timers[#M.timers + 1] = { due = M.time + seconds, seq = timerSeq, fn = fn }
end

--- Index of the earliest timer due at or before `limit` (ties: creation order), or nil.
local function FindDueTimer(limit)
  local bestIndex, best
  for i, timer in ipairs(M.timers) do
    if timer.due <= limit and (best == nil or timer.due < best.due
      or (timer.due == best.due and timer.seq < best.seq)) then
      bestIndex, best = i, timer
    end
  end
  return bestIndex
end

--- The playing group that ends earliest at or before `limit` (ties: creation order), or nil.
local function FindDueGroup(limit)
  local best, bestEnd
  for _, group in ipairs(M.animationGroups) do
    if group.playing and group:GetLooping() == "NONE" then
      local endTime = GroupEndTime(group)
      if endTime <= limit and (bestEnd == nil or endTime < bestEnd) then
        best, bestEnd = group, endTime
      end
    end
  end
  return best, bestEnd
end

local MAX_STEPS = 10000

--- Runs OnUpdate(frame, elapsed) once on every visible frame that has one, like one client frame
--  update of `elapsed` seconds. wow.AdvanceTime calls it once at the end with the whole step.
function M.RunOnUpdate(elapsed)
  local due = {}
  for _, frame in ipairs(M.frames) do
    if frame.scripts.OnUpdate and frame:IsVisible() then due[#due + 1] = frame end
  end
  for _, frame in ipairs(due) do
    local handler = frame.scripts.OnUpdate
    if handler then handler(frame, elapsed) end
  end
end

--- Test helper: advances GetTime() by `seconds`, running every C_Timer callback
--  and finishing every animation group that comes due, in due-time order
--  (a timer runs before a group that ends at the same moment). Work queued
--  along the way also runs if it comes due inside the window.
function M.AdvanceTime(seconds)
  assert(type(seconds) == "number" and seconds >= 0, "AdvanceTime: seconds must be a number >= 0")
  local target = M.time + seconds
  for _ = 1, MAX_STEPS do
    local timerIndex = FindDueTimer(target)
    local group, groupEnd = FindDueGroup(target)
    if not timerIndex and not group then
      M.time = target
      M.RunOnUpdate(seconds)
      return
    end
    if timerIndex and (not group or M.timers[timerIndex].due <= groupEnd) then
      local timer = table.remove(M.timers, timerIndex)
      if timer.due > M.time then M.time = timer.due end
      timer.fn()
    else
      if groupEnd > M.time then M.time = groupEnd end
      FinishGroup(group)
    end
  end
  error("AdvanceTime: more than " .. MAX_STEPS .. " timers/animations ran; runaway loop?")
end

---------------------------------------------------------------------------
-- Override bindings (protected in combat: calls made then are recorded as blocked)
---------------------------------------------------------------------------
local function RecordOverride(kind, owner, key, button)
  local call = { kind = kind, owner = owner, key = key, button = button, inCombat = M.inCombat }
  M.overrideCalls[#M.overrideCalls + 1] = call
  if M.inCombat then
    M.blocked[#M.blocked + 1] = call
    return false
  end
  return true
end

local function SetOverrideBindingClick(owner, isPriority, key, buttonName, mouseButton)
  assert(type(owner) == "table", "SetOverrideBindingClick: owner must be a frame")
  assert(type(key) == "string" and type(buttonName) == "string", "SetOverrideBindingClick: key and button name")
  if not RecordOverride("set", owner, key, buttonName) then return end
  M.overrideBindings[owner] = M.overrideBindings[owner] or {}
  bindingSeq = bindingSeq + 1
  local binding = { button = buttonName, mouse = mouseButton, priority = isPriority and true or false }
  bindingOrder[binding] = bindingSeq
  M.overrideBindings[owner][key] = binding
end

local function ClearOverrideBindings(owner)
  assert(type(owner) == "table", "ClearOverrideBindings: owner must be a frame")
  if not RecordOverride("clear", owner) then return end
  M.overrideBindings[owner] = nil
end

--- The override bound to `key` (priority bindings first; among equals, the most recently set), or nil.
local function FindOverride(key)
  local found
  for _, keys in pairs(M.overrideBindings) do
    local binding = keys[key]
    if binding and (not found or (binding.priority and not found.priority)
      or (binding.priority == found.priority and bindingOrder[binding] > bindingOrder[found])) then
      found = binding
    end
  end
  return found
end

--- Like the client's GetBindingAction(key, checkOverride): with checkOverride, the winning
--  override's action ("CLICK <button>:<mouseButton>"); otherwise, or when nothing is bound, ""
--  (the stubs model no normal key bindings).
local function GetBindingAction(key, checkOverride)
  local override = checkOverride and FindOverride(key)
  if not override then return "" end
  return "CLICK " .. override.button .. ":" .. (override.mouse or "LeftButton")
end

---------------------------------------------------------------------------
-- Item and spell data (spec 008). Signatures from the export's ItemDocumentation.lua,
-- SpellDocumentation.lua, SpellSharedDocumentation.lua and SpellBookDocumentation.lua.
---------------------------------------------------------------------------
--- Item ID from an ItemInfo argument: a number, "item:<id>" or an item link; nil otherwise.
local function ItemID(itemInfo)
  if type(itemInfo) == "number" then return itemInfo end
  if type(itemInfo) == "string" then return tonumber(itemInfo:match("item:(%d+)")) end
  return nil
end

local function CachedItem(itemInfo)
  local item = M.items[ItemID(itemInfo)]
  if item and item.cached ~= false then return item end
  return nil
end

local function NewCItem()
  return {
    -- itemName (Nilable): nil while uncached.
    GetItemNameByID = function(itemInfo)
      local item = CachedItem(itemInfo)
      return item and item.name
    end,
    -- icon (Nilable): nil while uncached in these fakes.
    GetItemIconByID = function(itemInfo)
      local item = CachedItem(itemInfo)
      return item and item.icon
    end,
    -- count (not Nilable): 0 for unknown items.
    GetItemCount = function(itemInfo)
      local item = M.items[ItemID(itemInfo)]
      return item and item.count or 0
    end,
    -- startTimeSeconds, durationSeconds, enableCooldownTimer (none Nilable).
    GetItemCooldown = function(itemInfo)
      local item = M.items[ItemID(itemInfo)]
      local cd = item and item.cooldown
      if not cd then return 0, 0, true end
      return cd.start, cd.duration, cd.enable
    end,
    -- spellName, spellID (MayReturnNothing): the item's use effect when `spell` is set on its
    -- M.items entry (a name, or true for a default one); nothing while uncached or without one.
    GetItemSpell = function(itemInfo)
      local item = CachedItem(itemInfo)
      local spell = item and item.spell
      if not spell then return end
      return type(spell) == "string" and spell or "Use", (ItemID(itemInfo) or 0) + 900000
    end,
    RequestLoadItemDataByID = function(itemInfo)
      M.itemLoadRequests[#M.itemLoadRequests + 1] = ItemID(itemInfo)
    end,
    -- itemID, itemType, itemSubType, itemEquipLoc, icon, classID, subClassID (MayReturnNothing).
    -- Needs no cache: answers for every item in M.items, cached or not; nothing for others.
    -- The 4th return is the entry's `equipLoc` (spec 031; "" by default, e.g. "INVTYPE_TRINKET").
    -- The 6th and 7th are its `classID` and `subClassID` (032 F2; 0 by default, Consumable; a key is
    -- classID 13, Enum.ItemClass.Key in ItemConstantsDocumentation.lua). A function `classID` is called
    -- (to make it raise or return junk).
    GetItemInfoInstant = function(itemInfo)
      local id = ItemID(itemInfo)
      local item = id and M.items[id]
      if not item then return end
      local classID = item.classID
      if type(classID) == "function" then classID = classID() end
      if classID == nil then classID = 0 end
      return id, "", "", item.equipLoc or "", item.icon or 134400, classID, item.subClassID or 0
    end,
  }
end

local INACTIVE_COOLDOWN = { startTime = 0, duration = 0, isEnabled = true, isActive = false, modRate = 1 }

local function NewCSpell()
  return {
    -- name; nothing for an unknown spell.
    GetSpellName = function(spellID)
      local spell = M.spells[spellID]
      return spell and spell.name
    end,
    -- iconID, originalIconID; nothing for an unknown spell.
    GetSpellTexture = function(spellID)
      local spell = M.spells[spellID]
      if spell and spell.icon then return spell.icon, spell.icon end
    end,
    -- subtext (SpellDocumentation.lua: not Nilable, empty until the spell's data is loaded).
    GetSpellSubtext = function(spellID)
      local spell = M.spells[spellID]
      return spell and spell.subtext or ""
    end,
    -- No return; records the ID (the client answers with SPELL_DATA_LOAD_RESULT).
    RequestLoadSpellData = function(spellID)
      M.spellLoadRequests[#M.spellLoadRequests + 1] = spellID
    end,
    -- SpellCooldownInfo; nothing for an unknown spell.
    GetSpellCooldown = function(spellID)
      local spell = M.spells[spellID]
      if not spell then return nil end
      return spell.cooldown or INACTIVE_COOLDOWN
    end,
    -- LuaDurationObject (MayReturnNothing): the spell's `cooldownObject`, or nothing without one.
    GetSpellCooldownDuration = function(spellID)
      local spell = M.spells[spellID]
      if spell and spell.cooldownObject ~= nil then return spell.cooldownObject end
    end,
    -- isUsable, insufficientPower (both booleans, not Nilable).
    IsSpellUsable = function(spellID)
      local spell = M.spells[spellID]
      return (spell and spell.usable) and true or false, false
    end,
    -- spellID from an ID, a link or a name (MayReturnNothing). Names match case-insensitively
    -- (lowest ID wins); nothing when no spell in M.spells matches.
    GetSpellIDForSpellIdentifier = function(identifier)
      if type(identifier) == "number" then
        if M.spells[identifier] then return identifier end
        return
      end
      if type(identifier) ~= "string" then return end
      local linked = tonumber(identifier:match("|Hspell:(%d+)"))
      if linked then
        if M.spells[linked] then return linked end
        return
      end
      local wanted, best = identifier:lower(), nil
      for id, spell in pairs(M.spells) do
        if type(spell.name) == "string" and spell.name:lower() == wanted and (not best or id < best) then
          best = id
        end
      end
      if best then return best end
    end,
  }
end

local SPELLBOOK_TYPES = { none = 0, spell = 1, futurespell = 2, petaction = 3, flyout = 4 }

-- The skill line at `index` with its itemIndexOffset, or nil.
local function SpellbookLine(index)
  local offset = 0
  for i, line in ipairs(M.spellbook.lines) do
    local items = line.items or {}
    if i == index then return line, offset, #items end
    offset = offset + #items
  end
end

local function NewCSpellBook()
  return {
    -- numSpellBookSkillLines (not Nilable).
    GetNumSpellBookSkillLines = function() return #M.spellbook.lines end,
    -- SpellBookSkillLineInfo (MayReturnNothing past the last line): name, iconID, itemIndexOffset,
    -- numSpellBookItems, isGuild, shouldHide, specID?, offSpecID?.
    GetSpellBookSkillLineInfo = function(index)
      local line, offset, count = SpellbookLine(index)
      if not line then return end
      return {
        name = line.name or "Line", iconID = 134400, itemIndexOffset = offset,
        numSpellBookItems = count, isGuild = false, shouldHide = line.shouldHide == true,
        specID = line.specID, offSpecID = line.offSpecID,
      }
    end,
    -- SpellBookItemInfo (MayReturnNothing): Enum.SpellBookSpellBank.Player is 0, Pet is 1 (only pet
    -- actions are modeled there). isPassive/isOffSpec are always booleans. actionID is the flyout ID
    -- for a flyout and the pet action ID for a pet action.
    GetSpellBookItemInfo = function(slot, bank)
      if type(slot) ~= "number" then return end
      if bank == 1 then
        local item = (M.spellbook.pet or {})[slot]
        if not item then return end
        return { actionID = item.spellID, itemType = SPELLBOOK_TYPES.petaction, name = item.name or "", subName = "",
          iconID = item.icon or 134400, isPassive = false, isOffSpec = false }
      end
      if bank ~= 0 then return end
      local seen = 0
      for index, line in ipairs(M.spellbook.lines) do
        for _, item in ipairs(line.items or {}) do
          seen = seen + 1
          if seen == slot then
            local itemType = SPELLBOOK_TYPES[item.itemType or "spell"]
            return {
              actionID = item.spellID, spellID = itemType == 1 and item.spellID or nil,
              itemType = itemType, name = item.name or "", subName = item.subName or "", iconID = item.icon or 134400,
              isPassive = item.isPassive == true, isOffSpec = item.isOffSpec == true,
              skillLineIndex = index,
            }
          end
        end
      end
    end,
    -- IsSpellKnown(spellID[, spellBank]) -> isKnown (boolean).
    IsSpellKnown = function(spellID)
      local spell = M.spells[spellID]
      return (spell and spell.known) and true or false
    end,
    -- IsSpellInSpellBook(spellID[, spellBank[, includeOverrides]]) -> isInSpellBook (boolean).
    -- Reads `inSpellBook` when a test sets it, else `known`.
    IsSpellInSpellBook = function(spellID)
      local spell = M.spells[spellID]
      if not spell then return false end
      if spell.inSpellBook ~= nil then return spell.inSpellBook and true or false end
      return spell.known and true or false
    end,
  }
end

---------------------------------------------------------------------------
-- Bags (spec 008 T8), from the export's ContainerDocumentation.lua.
-- M.bags[bagIndex] = { size = <slots>, [slot] = itemID, ... }; missing bags have 0 slots.
---------------------------------------------------------------------------
local function NewCContainer()
  return {
    -- numSlots (not Nilable): 0 for a missing bag.
    GetContainerNumSlots = function(bag)
      local contents = M.bags[bag]
      return contents and contents.size or 0
    end,
    -- containerID (MayReturnNothing): nothing for an empty slot.
    GetContainerItemID = function(bag, slot)
      local contents = M.bags[bag]
      local id = contents and contents[slot]
      if type(id) == "number" then return id end
    end,
    -- ContainerItemInfo (MayReturnNothing for an empty slot): iconFileID, stackCount, itemID,
    -- itemName, hyperlink... M.bags[bag].stacks[slot] sets the stack (default 1). Name and icon come
    -- from M.items and are empty/question-mark while the item is uncached (the client's own data
    -- can lag the same way); callers read names through C_Item.
    GetContainerItemInfo = function(bag, slot)
      local contents = M.bags[bag]
      local id = contents and contents[slot]
      if type(id) ~= "number" then return end
      local item = M.items[id]
      local cached = item and item.cached ~= false
      return {
        iconFileID = cached and item.icon or 134400,
        stackCount = contents.stacks and contents.stacks[slot] or 1,
        isLocked = false, isReadable = false, hasLoot = false, isFiltered = false,
        hasNoValue = false, isBound = false, itemID = id,
        itemName = cached and item.name or nil,
        hyperlink = "|Hitem:" .. id .. "|h[item]|h",
      }
    end,
  }
end

---------------------------------------------------------------------------
-- Collections and professions (spec 015), read only. Return orders follow the export:
--  * C_MountJournal: MountJournalDocumentation.lua (GetMountIDs, GetMountInfoByID,
--    GetMountFromSpell).
--  * C_PetJournal: PetJournalInfoDocumentation.lua (GetOwnedPetIDs, PetIsSummonable) and
--    Blizzard_Collections/Classic/Blizzard_PetCollection.lua (GetPetInfoByPetID,
--    GetPetInfoBySpeciesID, PetIsRevoked, PetIsFavorite, GetPetCooldownByGUID).
--  * C_ToyBox / PlayerHasToy: Blizzard_Collections/Classic/Blizzard_ToyBox.lua and
--    Blizzard_FrameXML/Mainline/AlertFrameSystems.lua (GetToyInfo). IsToyUsable is not in the export;
--    it's faked here and a test can remove it (C_ToyBox.IsToyUsable = nil).
--  * C_ToyBoxInfo: ToyBoxInfoDocumentation.lua (IsUsingDefaultFilters).
--  * GetProfessions / GetProfessionInfo: Blizzard_ProfessionsBook/Camelot/Blizzard_ProfessionsBook.lua
--    (Forever: prof1, prof2, firstAid, fishing, cooking).
-- Data (cleared by Reset):
--   M.mounts[mountID] = { name, spellID, icon, isActive, isUsable, sourceType, isFavorite,
--     isFactionSpecific, faction, shouldHideOnChar, isCollected, isSteadyFlight, cached }
--   M.pets = { { guid, speciesID, customName, level, favorite, revoked, summonable (default true),
--     cooldown = { start, duration, enable } }, ... }   -- owned pets, in GetOwnedPetIDs order
--   M.petSpecies[speciesID] = { name, icon, cached }
--   M.toys[itemID] = { name, icon, owned, usable, favorite, cached }
--   M.toyFilter = { itemID, ... }   -- the Toy Box's filtered list, in GetToyFromIndex order
--   M.toyDefaultFilters = true      -- C_ToyBoxInfo.IsUsingDefaultFilters()
--   M.professions = { prof1, prof2, firstAid, fishing, cooking }  -- indexes, holes allowed
--   M.professionInfo[index] = { name, texture, rank, maxRank, numSpells, spellOffset, skillLine }
-- `cached = false` makes the name and icon nil (a mount returns nothing at all).
-- Every Set* function (and the other writers named in COLLECTION_WRITERS) on the four C_ tables
-- records the call in M.collectionWrites and raises, so a hidden call fails a test even under pcall
-- (check M.collectionWrites). The two allowed writers are plain functions.
-- C_MountJournal.SummonByID(mountID) (MountJournalDocumentation.lua: one number, no returns) records
-- { mountID, inCombat, secure } in M.mountSummons; anything but a positive whole number below 2^31
-- (0 summons a random favorite) is recorded in M.collectionWrites and raises.
-- C_PetJournal.SummonPetByGUID (spec 015 T6) is a plain function that records
-- { guid, inCombat, secure } in M.petSummons and returns nothing.
-- It isn't in the generated API docs; Blizzard calls it from insecure code with one GUID argument
-- (Blizzard_ChatFrameBase/Shared/SlashCommands.lua, /summonpet; Blizzard_PetCollection.lua). Like
-- the client it isn't blocked in combat (the server refuses the summon); the record notes combat.
---------------------------------------------------------------------------
local COLLECTION_WRITERS = {
  ForceToyRefilter = true, SummonRandomPet = true,
  ClearFanfare = true, PickupToyBoxItem = true, PickupPet = true, Pickup = true, Dismiss = true,
}

local function GuardWrites(space, api)
  return setmetatable(api, {
    __index = function(_, key)
      if type(key) == "string" and (key:find("^Set") or COLLECTION_WRITERS[key]) then
        return function()
          M.collectionWrites[#M.collectionWrites + 1] = space .. "." .. key
          error(space .. "." .. key .. " must never be called by Sofabound", 2)
        end
      end
      return nil
    end,
  })
end

local function SpellArgID(spell)
  if type(spell) == "number" then return spell end
  if type(spell) == "string" then return tonumber(spell:match("spell:(%d+)") or spell:match("^(%d+)$")) end
  return nil
end

local function NewCMountJournal()
  return GuardWrites("C_MountJournal", {
    SummonByID = function(mountID)
      if type(mountID) ~= "number" or not (mountID > 0 and mountID < 2 ^ 31) or mountID % 1 ~= 0 then
        M.collectionWrites[#M.collectionWrites + 1] = "C_MountJournal.SummonByID(" .. tostring(mountID) .. ")"
        error("C_MountJournal.SummonByID must only get a real mount ID", 2)
      end
      M.mountSummons[#M.mountSummons + 1] = { mountID = mountID, inCombat = M.inCombat, secure = secureDepth > 0 }
    end,
    -- mountIDs (not Nilable): every mount ID in the fake journal, ascending (unfiltered; the
    -- client's order isn't documented).
    GetMountIDs = function()
      local ids = {}
      for id in pairs(M.mounts) do ids[#ids + 1] = id end
      table.sort(ids)
      return ids
    end,
    -- MayReturnNothing: nothing for an unknown or uncached mount.
    GetMountInfoByID = function(mountID)
      local m = M.mounts[mountID]
      if not m or m.cached == false then return end
      return m.name, m.spellID, m.icon, m.isActive == true, m.isUsable == true, m.sourceType or 0,
        m.isFavorite == true, m.isFactionSpecific == true, m.faction, m.shouldHideOnChar == true,
        m.isCollected == true, mountID, m.isSteadyFlight == true
    end,
    -- mountID (Nilable): the mount whose spellID matches (a spell ID or a spell link).
    GetMountFromSpell = function(spell)
      local spellID = SpellArgID(spell)
      if not spellID then return nil end
      for id, m in pairs(M.mounts) do
        if m.spellID == spellID then return id end
      end
      return nil
    end,
  })
end

local function FindPet(guid)
  for _, pet in ipairs(M.pets) do
    if pet.guid == guid then return pet end
  end
  return nil
end

local function SpeciesData(speciesID)
  local species = M.petSpecies[speciesID]
  if species and species.cached ~= false then return species end
  return nil
end

local function NewCPetJournal()
  return GuardWrites("C_PetJournal", {
    -- Summons (or dismisses, when it's out) the pet; recorded, no return value.
    SummonPetByGUID = function(guid)
      M.petSummons[#M.petSummons + 1] = { guid = guid, inCombat = M.inCombat, secure = secureDepth > 0 }
    end,
    -- ownedPetIDs (not Nilable): a fresh list of owned pet GUIDs, in owned order.
    GetOwnedPetIDs = function()
      local ids = {}
      for i, pet in ipairs(M.pets) do ids[i] = pet.guid end
      return ids
    end,
    -- speciesID, customName, level, xp, maxXp, displayID, isFavorite, name, icon, petType, ...
    -- (Blizzard_PetCollection.lua line 586); nothing for an unknown GUID.
    GetPetInfoByPetID = function(guid)
      local pet = FindPet(guid)
      if not pet then return end
      local species = SpeciesData(pet.speciesID)
      return pet.speciesID, pet.customName, pet.level or 1, 0, 100, 0, pet.favorite == true,
        species and species.name, species and species.icon, 1
    end,
    -- PetJournalPetInfo (PetJournalInfoDocumentation.lua; MayReturnNothing): the fields these fakes
    -- know (speciesID, customName, petLevel, isFavorite, icon, name); nothing for an unknown GUID.
    GetPetInfoTableByPetID = function(guid)
      local pet = FindPet(guid)
      if not pet then return end
      local species = SpeciesData(pet.speciesID)
      return { speciesID = pet.speciesID, customName = pet.customName, petLevel = pet.level or 1,
        isFavorite = pet.favorite == true, icon = species and species.icon or 0, name = species and species.name }
    end,
    -- name, icon, petType, creatureID, sourceText, description, isWild, canBattle, tradable,
    -- unique, obtainable, displayID (line 593); nothing for an unknown species, nil name/icon
    -- while uncached.
    GetPetInfoBySpeciesID = function(speciesID)
      if not M.petSpecies[speciesID] then return end
      local species = SpeciesData(speciesID)
      return species and species.name, species and species.icon, 1, 0, "", "", false, true, true,
        false, true, 0
    end,
    -- isSummonable (not Nilable): false for an unknown GUID.
    PetIsSummonable = function(guid)
      local pet = FindPet(guid)
      return pet ~= nil and pet.summonable ~= false
    end,
    PetIsRevoked = function(guid)
      local pet = FindPet(guid)
      return pet ~= nil and pet.revoked == true
    end,
    PetIsFavorite = function(guid)
      local pet = FindPet(guid)
      return pet ~= nil and pet.favorite == true
    end,
    -- start, duration, enable (line 325 tests `start` before use): 0, 0, 1 with no cooldown;
    -- nothing for an unknown GUID.
    GetPetCooldownByGUID = function(guid)
      local pet = FindPet(guid)
      if not pet then return end
      local cd = pet.cooldown
      if not cd then return 0, 0, 1 end
      return cd.start, cd.duration, cd.enable
    end,
  })
end

local function CachedToy(itemID)
  local toy = M.toys[itemID]
  if toy and toy.cached ~= false then return toy end
  return nil
end

local function NewCToyBox()
  return GuardWrites("C_ToyBox", {
    GetNumFilteredToys = function() return #M.toyFilter end,
    -- itemID at a 1-based filtered index. The Toy Box only asks within GetNumFilteredToys (its
    -- answer past the end isn't in the export); these fakes return nil there.
    GetToyFromIndex = function(index)
      return M.toyFilter[index]
    end,
    -- itemID, toyName, icon, isFavorite, hasFanfare (Blizzard_ToyBox.lua line 242); nothing for an
    -- unknown item; nil name/icon while uncached.
    GetToyInfo = function(itemID)
      local toy = M.toys[itemID]
      if not toy then return end
      local cached = CachedToy(itemID)
      return itemID, cached and cached.name, cached and cached.icon, toy.favorite == true, false
    end,
    -- Progress bar values (Blizzard_ToyBox.lua lines 364-365): owned / all toys in the filtered list.
    GetNumLearnedDisplayedToys = function()
      local n = 0
      for _, id in ipairs(M.toyFilter) do
        if M.toys[id] and M.toys[id].owned == true then n = n + 1 end
      end
      return n
    end,
    GetNumTotalDisplayedToys = function() return #M.toyFilter end,
    -- Not in the export (unverified on Forever): false only when the toy's `usable` is false.
    IsToyUsable = function(itemID)
      local toy = M.toys[itemID]
      return not (toy and toy.usable == false)
    end,
  })
end

local function NewCToyBoxInfo()
  return GuardWrites("C_ToyBoxInfo", {
    -- isUsingDefaultFilters (not Nilable).
    IsUsingDefaultFilters = function() return M.toyDefaultFilters ~= false end,
  })
end

local function GetProfessions()
  local p = M.professions
  return p[1], p[2], p[3], p[4], p[5]
end

-- name, texture, rank, maxRank, numSpells, spellOffset, skillLine, rankModifier,
-- specializationIndex, specializationOffset, skillLineName (ProfessionsBook line 55); nothing for an
-- index the player doesn't have.
local function GetProfessionInfo(index)
  local info = M.professionInfo[index]
  if not info then return end
  return info.name, info.texture, info.rank or 1, info.maxRank or 75, info.numSpells or 0,
    info.spellOffset or 0, info.skillLine or 0, 0, -1, 0, info.name
end

local function InstallCollections()
  _G.C_MountJournal, _G.C_PetJournal = NewCMountJournal(), NewCPetJournal()
  _G.C_ToyBox, _G.C_ToyBoxInfo = NewCToyBox(), NewCToyBoxInfo()
  -- PlayerScriptDocumentation.lua: no arguments or returns.
  _G.Dismount = function()
    M.dismounts[#M.dismounts + 1] = { inCombat = M.inCombat, secure = secureDepth > 0 }
  end
  -- hasToy: true only for a toy marked owned.
  _G.PlayerHasToy = function(itemID)
    local toy = M.toys[itemID]
    return toy ~= nil and toy.owned == true
  end
  _G.GetProfessions, _G.GetProfessionInfo = GetProfessions, GetProfessionInfo
end

---------------------------------------------------------------------------
-- Account/character macros (spec 008 T8; only after M.InstallMacros()). Written from how
-- Blizzard's macro UI uses the API (Blizzard_MacroUI): CreateMacro(name, icon, body, perCharacter)
-- and EditMacro(index, name, icon, body) return the macro's index; account macros are
-- 1..MAX_ACCOUNT_MACROS and character macros follow them; nil name/icon/body in EditMacro keep the
-- old value. Like the client, each list is kept sorted by name (so an index can change on create
-- or rename), creating and editing are refused in combat, and a full list refuses a new macro.
-- GetMacroIndexByName isn't in the export: modelled on the classic global (0 when not found).
-- Spec 009: C_Macro.GetSelectedMacroIcon(index) returns the stored icon (UIMacrosDocumentation.lua;
-- Blizzard's icon picker reads it for the selected macro). The docs say not nilable; the fake gives
-- nil for an empty index and returns the stored value as given (a test's path string stays a
-- string). DeleteMacro(index) (called by Blizzard_MacroUI's delete button) removes the macro and
-- records { kind = "delete", index }; like create and edit it's refused in combat here.
---------------------------------------------------------------------------
local MAX_ACCOUNT_MACROS, MAX_CHARACTER_MACROS = 120, 30

local function SortMacros(list)
  table.sort(list, function(a, b) return a.name < b.name end)
end

local function MacroAt(index)
  if type(index) ~= "number" then return nil end
  if index >= 1 and index <= MAX_ACCOUNT_MACROS then
    return M.macros.account[index], M.macros.account, 0
  end
  local i = index - MAX_ACCOUNT_MACROS
  if i >= 1 and i <= MAX_CHARACTER_MACROS then
    return M.macros.character[i], M.macros.character, MAX_ACCOUNT_MACROS
  end
  return nil
end

local function IndexOf(macro)
  for i, m in ipairs(M.macros.account) do
    if m == macro then return i end
  end
  for i, m in ipairs(M.macros.character) do
    if m == macro then return MAX_ACCOUNT_MACROS + i end
  end
  return 0
end

local function MacroBlocked(kind)
  if not M.inCombat then return false end
  M.blocked[#M.blocked + 1] = { kind = kind, inCombat = true }
  return true
end

local function CreateMacro(name, icon, body, perCharacter)
  if MacroBlocked("CreateMacro") then return nil end
  assert(type(name) == "string" and name ~= "", "CreateMacro: name must be a non-empty string")
  local list = perCharacter and M.macros.character or M.macros.account
  local limit = perCharacter and MAX_CHARACTER_MACROS or MAX_ACCOUNT_MACROS
  if #list >= limit then error("CreateMacro: too many macros") end
  local macro = { name = name, icon = icon, body = body or "", perCharacter = perCharacter and true or false }
  list[#list + 1] = macro
  SortMacros(list)
  M.macroCalls[#M.macroCalls + 1] = { kind = "create", name = name, icon = icon, body = body }
  return IndexOf(macro)
end

local function EditMacro(index, name, icon, body)
  if MacroBlocked("EditMacro") then return nil end
  local macro, list = MacroAt(index)
  if not macro then return nil end
  if name ~= nil then macro.name = name end
  if icon ~= nil then macro.icon = icon end
  if body ~= nil then macro.body = body end
  SortMacros(list)
  M.macroCalls[#M.macroCalls + 1] = { kind = "edit", index = index, name = name, icon = icon, body = body }
  return IndexOf(macro)
end

local function DeleteMacro(index)
  if MacroBlocked("DeleteMacro") then return end
  local macro, list = MacroAt(index)
  if not macro then return end
  for i, m in ipairs(list) do
    if m == macro then table.remove(list, i) break end
  end
  M.macroCalls[#M.macroCalls + 1] = { kind = "delete", index = index }
end

--- Installs the macro API fakes (not installed by Reset: the default is "macro API missing").
function M.InstallMacros()
  _G.Constants = type(_G.Constants) == "table" and _G.Constants or {}
  _G.Constants.MacroConsts = { MAX_ACCOUNT_MACROS = MAX_ACCOUNT_MACROS, MAX_CHARACTER_MACROS = MAX_CHARACTER_MACROS }
  _G.CreateMacro = CreateMacro
  _G.EditMacro = EditMacro
  _G.DeleteMacro = DeleteMacro
  _G.C_Macro = {
    -- textureNum (fileID): the icon chosen for the macro; nil here for an empty index.
    GetSelectedMacroIcon = function(index)
      local macro = MacroAt(index)
      return macro and macro.icon or nil
    end,
  }
  _G.GetMacroIndexByName = function(name)
    for i, m in ipairs(M.macros.account) do
      if m.name == name then return i end
    end
    for i, m in ipairs(M.macros.character) do
      if m.name == name then return MAX_ACCOUNT_MACROS + i end
    end
    return 0
  end
  -- name, icon, body; nothing for an empty index.
  _G.GetMacroInfo = function(index)
    local macro = MacroAt(index)
    if macro then return macro.name, macro.icon, macro.body end
  end
  -- numAccountMacros, numCharacterMacros.
  _G.GetNumMacros = function() return #M.macros.account, #M.macros.character end
  _G.PickupMacro = function(index)
    M.actionCalls[#M.actionCalls + 1] = { kind = "PickupMacro", arg = index, inCombat = M.inCombat }
    local macro = MacroAt(index)
    M.cursor = macro and { kind = "macro", index = index, name = macro.name } or nil
  end
end

--- Fills the account macro list with `count` filler macros (names "Filler001"...).
function M.FillAccountMacros(count)
  for i = #M.macros.account + 1, count do
    M.macros.account[i] = { name = string.format("Filler%03d", i), icon = 1, body = "", perCharacter = false }
  end
  SortMacros(M.macros.account)
end

--- Fills the character macro list with `count` filler macros (names "CharFiller01"...).
function M.FillCharacterMacros(count)
  for i = #M.macros.character + 1, count do
    M.macros.character[i] = { name = string.format("CharFiller%02d", i), icon = 1, body = "", perCharacter = true }
  end
  SortMacros(M.macros.character)
end

---------------------------------------------------------------------------
-- Action bar (spec 016). Written from the generated docs and how Blizzard's code uses the API
-- (see tests/stubs_spec.lua "the export matches the action bar fakes"):
--  * GetActionInfo(slot) -> actionType, id, subType; nothing for an empty slot. A macro entry with a
--    subType ("spell"/"item": the macro shows that spell or item right now) returns its spellID /
--    itemID as the second value instead of the macro index, like the client
--    (Blizzard_ActionBar/Mainline/AssistedCombatManager.lua, Shared/ActionButton.lua).
--  * C_ActionBar.GetActionText(slot) -> a macro slot's macro name; nothing for other slots.
--  * C_ActionBar.GetActionTexture(slot) -> the slot's texture (a macro shows its macro's icon); nil when empty.
--  * PlaceAction(slot): the cursor's action goes into the slot and the slot's old action onto the
--    cursor (empty slot: cursor clears). Nothing on the cursor: nothing happens. The same action as
--    the slot's: the cursor clears, the slot is unchanged. M.placeActionFails: nothing happens.
--  * PickupAction(slot): the slot's action moves onto the cursor (empty slot: nothing happens).
--  * Both fire ACTIONBAR_SLOT_CHANGED(slot) when the slot changes, and are protected: in combat the
--    call is recorded in M.blocked and not applied. ClearCursor isn't restricted (no HasRestrictions
--    in GameCursorDocumentation.lua).
--  * C_GamepadUI: the first storage slot is M.gamepadFirstSlot; a slot is valid when it lies in the
--    84 standard-page slots from there and isn't in M.invalidActionSlots.
---------------------------------------------------------------------------
local GAMEPAD_STANDARD_SLOTS = 84 -- (4 bars * 8 slots - 4 reserved) * 3 standard pages

local function LogAction(kind, arg)
  M.actionCalls[#M.actionCalls + 1] = { kind = kind, arg = arg, inCombat = M.inCombat }
end

local function ActionBlocked(kind, slot)
  if not M.inCombat then return false end
  M.blocked[#M.blocked + 1] = { kind = kind, slot = slot, inCombat = true }
  return true
end

-- The spell book slot holding the pet action or flyout `id`, or 0 (Blizzard's edit frame reads a pet
-- action the pet doesn't know as slot 0: ActionBarEditFrame.lua:663-664).
function M.BookSlot(id, bank)
  if bank == 1 then
    for slot, item in ipairs(M.spellbook.pet or {}) do
      if item.spellID == id then return slot end
    end
    return 0
  end
  local slot = 0
  for _, line in ipairs(M.spellbook.lines) do
    for _, item in ipairs(line.items or {}) do
      slot = slot + 1
      if item.itemType == "flyout" and item.spellID == id then return slot end
    end
  end
  return 0
end

-- The cursor form of a slot's action, and the slot form of the cursor's. A pet action's slot reads
-- "spell", ID, "pet" and its cursor "petaction" (ActionBarEditFrame.lua:760-763, :883).
local function CursorFromAction(action)
  if action.type == "spell" and action.subType == "pet" then
    return { kind = "petaction", id = action.id, texture = action.texture, bookSlot = M.BookSlot(action.id, 1) }
  elseif action.type == "flyout" then
    return { kind = "flyout", id = action.id, texture = action.texture, bookSlot = M.BookSlot(action.id, 0) }
  end
  if action.type == "macro" then
    local macro = MacroAt(action.id)
    return { kind = "macro", index = action.id, name = macro and macro.name or nil }
  end
  return { kind = action.type, id = action.id, texture = action.texture, subType = action.subType }
end

local function ActionFromCursor(cursor)
  if cursor.kind == "macro" then return { type = "macro", id = cursor.index } end
  if cursor.kind == "petaction" then
    return { type = "spell", id = cursor.id, texture = cursor.texture, subType = "pet" }
  end
  return { type = cursor.kind, id = cursor.id, texture = cursor.texture, subType = cursor.subType }
end

local function SameAction(a, b)
  return a ~= nil and b ~= nil and a.type == b.type and a.id == b.id
end

--- Also clears the item C_Cursor.GetCursorItem reports (spec 029), unless a test set
--  M.clearCursorKeepsItem (a cursor that stays loaded), and logs the call in M.ahSearchCalls too.
local function ClearCursor()
  LogAction("ClearCursor")
  if M.ahSearchCalls then M.ahSearchCalls[#M.ahSearchCalls + 1] = { method = "ClearCursor", inCombat = M.inCombat } end
  M.cursor = nil
  if not M.clearCursorKeepsItem then M.cursorItem = nil end
end

local function PlaceAction(slot)
  LogAction("PlaceAction", slot)
  if ActionBlocked("PlaceAction", slot) or M.placeActionFails or M.cursor == nil then return end
  local incoming, old = ActionFromCursor(M.cursor), M.actions[slot]
  if SameAction(incoming, old) then
    M.cursor = nil
    return
  end
  M.actions[slot] = incoming
  M.cursor = old and CursorFromAction(old) or nil
  M.FireEvent("ACTIONBAR_SLOT_CHANGED", slot)
end

local function PickupAction(slot)
  LogAction("PickupAction", slot)
  if ActionBlocked("PickupAction", slot) then return end
  local old = M.actions[slot]
  if not old then return end
  M.actions[slot] = nil
  M.cursor = CursorFromAction(old)
  M.FireEvent("ACTIONBAR_SLOT_CHANGED", slot)
end

local function GetActionInfo(slot)
  local action = M.actions[slot]
  if not action then return end
  if action.type == "macro" and action.subType ~= nil and action.subType ~= "" then
    return action.type, action.spellID or action.itemID or 0, action.subType
  end
  return action.type, action.id, action.subType
end

local function GetActionText(slot)
  local action = M.actions[slot]
  if not action or action.type ~= "macro" then return end
  local macro = MacroAt(action.id)
  if macro then return macro.name end
end

local function GetActionTexture(slot)
  local action = M.actions[slot]
  if not action then return nil end
  if action.texture == nil and action.type == "macro" then
    local macro = MacroAt(action.id)
    return macro and macro.icon or nil
  end
  return action.texture
end

-- Name lookups for non-spell, non-item action types (picker info line, spec 016 fix):
--  * GetFlyoutInfo(flyoutID) -> name, description, numSlots, isKnown (global; Blizzard_ActionBar/Shared/
--    SpellFlyout.lua reads all four). Nothing for an unknown flyout (C_Flyout's MayReturnNothing).
--  * C_Flyout.GetFlyoutInfo(flyoutID) -> FlyoutInfo { name, description, numSlots, isKnown }
--    (FlyoutDocumentation.lua, MayReturnNothing).
--  * C_TransmogOutfitInfo.GetOutfitInfo(outfitID) -> TransmogOutfitEntryInfo (the fields these fakes know:
--    outfitID, name, icon; TransmogOutfitInfoDocumentation.lua, MayReturnNothing).
--  * C_EquipmentSet.GetEquipmentSetInfo(equipmentSetID) -> name, iconFileID, setID, isEquipped, numItems,
--    numEquipped, numInInventory, numLost, numIgnored (EquipmentManagerDocumentation.lua, MayReturnNothing).
local function InstallActionNameLookups()
  local function Flyout(id)
    local f = M.flyouts[id]
    if not f then return end
    return f.name, f.description or "", f.numSlots or 0, f.isKnown ~= false
  end
  _G.GetFlyoutInfo = Flyout
  _G.C_Flyout = {
    GetFlyoutInfo = function(id)
      local f = M.flyouts[id]
      if not f then return end
      return { name = f.name, description = f.description or "", numSlots = f.numSlots or 0,
        isKnown = f.isKnown ~= false }
    end,
  }
  _G.C_TransmogOutfitInfo = {
    GetOutfitInfo = function(id)
      local o = M.outfits[id]
      if not o then return end
      return { outfitID = id, name = o.name, icon = o.icon or 0 }
    end,
  }
  _G.C_EquipmentSet = {
    GetEquipmentSetInfo = function(id)
      local e = M.equipmentSets[id]
      if not e then return end
      return e.name, e.icon or 0, id, false, 0, 0, 0, 0, 0
    end,
    -- equipmentSetID; nothing for an unknown name (EquipmentManagerDocumentation.lua:103-117).
    GetEquipmentSetID = function(name)
      for id, e in pairs(M.equipmentSets) do
        if e.name == name then return id end
      end
    end,
  }
end

-- The pickups that put an action on the cursor by type (spec 033), and PetHasActionBar:
--  * C_Spell.PickupSpell(spellIdentifier) (SpellDocumentation.lua:997), C_Item.PickupItem(itemInfo)
--    (ItemDocumentation.lua:1678), C_SpellBook.PickupSpellBookItem(slot, bank)
--    (SpellBookDocumentation.lua:773-782), C_EquipmentSet.PickupEquipmentSet(equipmentSetID)
--    (EquipmentManagerDocumentation.lua:246-254). None returns anything.
--  * Assumed, since the export doesn't say: an unknown spell, item, slot or set leaves the cursor as it
--    was, and in combat they're blocked like PlaceAction.
function M.InstallActionPickups()
  local function Pick(kind, arg, bank, cursor)
    LogAction(kind, arg)
    M.actionCalls[#M.actionCalls].bank = bank
    if not ActionBlocked(kind, arg) and cursor then M.cursor = cursor end
  end
  _G.C_Spell.PickupSpell = function(id)
    local spell = M.spells[id]
    Pick("PickupSpell", id, nil, spell and { kind = "spell", id = id, texture = spell.icon })
  end
  _G.C_Item.PickupItem = function(id)
    local item = M.items[id]
    Pick("PickupItem", id, nil, item and { kind = "item", id = id, texture = item.icon })
  end
  _G.C_SpellBook.PickupSpellBookItem = function(slot, bank)
    local info = _G.C_SpellBook.GetSpellBookItemInfo(slot, bank)
    local kind = info and ({ "spell", "spell", "petaction", "flyout" })[info.itemType]
    Pick("PickupSpellBookItem", slot, bank,
      kind and { kind = kind, id = info.actionID, texture = info.iconID, bookSlot = slot })
  end
  _G.C_EquipmentSet.PickupEquipmentSet = function(id)
    local set = M.equipmentSets[id]
    Pick("PickupEquipmentSet", id, nil, set and { kind = "equipmentset", id = set.name, texture = set.icon })
  end
  _G.PetHasActionBar = function() return M.petHasActionBar end
  _G.Enum = _G.Enum or {}
  -- SpellBookConstantsDocumentation.lua:35-44.
  _G.Enum.SpellBookSpellBank = _G.Enum.SpellBookSpellBank or { Player = 0, Pet = 1 }
end

--- Installs the gamepad action bar slot API (not installed by Reset: the default is "C_GamepadUI
--  missing"). Adds Constants.GamepadActionBarConstants (the export's values) next to any MacroConsts.
function M.InstallActionBar()
  _G.Constants = type(_G.Constants) == "table" and _G.Constants or {}
  _G.Constants.GamepadActionBarConstants = {
    NUM_SLOTS_PER_GAMEPAD_ACTION_BAR_GROUP = 4, NUM_GROUPS_PER_GAMEPAD_ACTION_BAR = 2,
    NUM_SLOTS_PER_GAMEPAD_ACTION_BAR = 8, NUM_PAGEABLE_BARS_IN_GAMEPAD_ACTION_BAR_PAGE_UNIT = 4,
    NUM_PAGEABLE_SLOTS_PER_GAMEPAD_ACTION_BAR_PAGE_UNIT_STANDARD_PAGE = 32,
    NUM_RESERVED_SLOTS_PER_GAMEPAD_ACTION_BAR_PAGE_UNIT = 4, NUM_PAGES_PER_GAMEPAD_ACTION_BAR_PAGE_UNIT = 4,
    NUM_STANDARD_PAGES_PER_GAMEPAD_ACTION_BAR_PAGE_UNIT = 3, GAMEPAD_ACTION_BAR_PAGE_UNIT_SPECIAL_PAGE_INDEX = 4,
    NUM_PAGEABLE_SLOTS_PER_GAMEPAD_ACTION_BAR_PAGE_UNIT = 96, NUM_GAMEPAD_STANCE_ACTION_BARS = 5,
  }
  _G.C_GamepadUI = {
    -- firstGamepadActionStorageSlotIndex (luaIndex, not Nilable).
    GetFirstGamepadActionStorageSlotIndex = function() return M.gamepadFirstSlot end,
    -- firstGamepadPetActionStorageSlotID (luaIndex, not Nilable).
    GetFirstGamepadPetActionStorageSlotIndex = function() return M.gamepadFirstPetSlot end,
    -- isValid (bool, not Nilable). That it rejects pet slot numbers is assumed; nobody has checked.
    IsValidGamepadActionStorageSlotIndex = function(slot)
      if type(slot) ~= "number" then return false end
      local first = M.gamepadFirstSlot
      return slot >= first and slot < first + GAMEPAD_STANDARD_SLOTS and slot == math.floor(slot)
        and not M.invalidActionSlots[slot]
    end,
  }
  _G.PlaceAction = PlaceAction
  _G.PickupAction = PickupAction
  _G.GetActionInfo = GetActionInfo
  -- The global GetActionTexture is a deprecation fallback on 12.x (not installed).
  _G.C_ActionBar = { GetActionTexture = GetActionTexture, GetActionText = GetActionText }
  InstallActionNameLookups()
  M.InstallActionPickups()
end

---------------------------------------------------------------------------
-- Install / reset
---------------------------------------------------------------------------
-- The panel area keys GetUIPanel accepts (UIParentPanelManager.lua's position keys).
local PANEL_AREAS = { left = true, center = true, right = true, doublewide = true, fullscreen = true }
local function NewSettingsUI()
  return { categories = {}, addOnCategories = {}, settings = {}, opened = {} }
end
M.settingsUI = NewSettingsUI()

---------------------------------------------------------------------------
-- Cursor and mouse (spec 018)
---------------------------------------------------------------------------
-- GetCursorInfo (GameCursorDocumentation.lua:74 lists no returns; the returns follow how Blizzard
-- reads them): SharedUIPanelTemplates.lua:1946-1964 (SetIconFromMouse) reads "item", itemID; "spell"
-- with the spellID in the 4th return (the 2nd is a slot number); "mount", mountID (passed to
-- C_MountJournal.GetMountInfoByID); "battlepet", petGUID (to C_PetJournal.GetPetInfoByPetID);
-- "macro", macroIndex; ContainerFrame.lua:1507 reads "money", amount. Unconfirmed from the export:
-- a toy from the toy box (expected "item") and a profession skill (expected "spell" + spellID).
-- Stub: M.SetCursor(type, ...) puts exactly those returns on the cursor. A cursor that
-- PickupMacro / PlaceAction / PickupAction made (M.cursor without `info`) reads "macro", index or
-- kind, id as before. Nothing on the cursor: no returns (like the client).
-- Spec 033's three types are known only from how Blizzard's edit frame reads them, not from the client
-- (ActionBarEditFrame.lua:883-900): "petaction", pet action ID, pet spell book slot; "flyout", flyout
-- ID, (3rd not read there, so nil here), player spell book slot; "equipmentset", the set's name.
local function GetCursorInfo()
  local cursor = M.cursor
  if not cursor then return end
  if cursor.info then return unpack(cursor.info, 1, cursor.info.n) end
  if cursor.kind == "macro" then return "macro", cursor.index end
  -- A spell: the 2nd return is a slot number (0 here, the stub has no spellbook slot), the spellID
  -- the 4th (SharedUIPanelTemplates.lua:1946-1964).
  if cursor.kind == "spell" then return "spell", 0, "spell", cursor.id end
  if cursor.kind == "petaction" then return "petaction", cursor.id, cursor.bookSlot end
  if cursor.kind == "flyout" then return "flyout", cursor.id, nil, cursor.bookSlot end
  return cursor.kind, cursor.id
end

--- Puts `cursorType, ...` on the cursor as GetCursorInfo returns them, e.g. SetCursor("item", 5512),
--  SetCursor("spell", slot, "spell", spellID), SetCursor("mount", mountID),
--  SetCursor("battlepet", "BattlePet-0-A"). ClearCursor clears it. No type empties the cursor.
function M.SetCursor(cursorType, ...)
  if cursorType == nil then
    M.cursor = nil
    return
  end
  M.cursor = { kind = cursorType, info = { n = select("#", ...) + 1, cursorType, ... } }
end

--- Sets GetCursorPosition's return (screen pixels, like the client: divide by a frame's effective
--  scale for UI units).
function M.SetCursorPosition(x, y) M.cursorX, M.cursorY = x, y end

--- Sets IsMouseButtonDown(button) (InputDocumentation.lua:185; the button is optional there).
function M.SetMouseButtonDown(button, down)
  M.mouseDown[button] = down and true or nil
end

--- IsKeyDown(keyOrMouseName, excludeBindingState) (InputDocumentation.lua:115-129): the name is
--  required, excludeBindingState is a boolean that defaults to false, and the result can be nil. The
--  docs don't say what excludeBindingState changes or when the result is nil, so the stub only
--  records the argument and always returns a boolean. Tests replace the global to get nil. The docs
--  list no combat or secret return restriction. Every call is recorded in M.keyReads.
function M.IsKeyDown(key, excludeBindingState)
  assert(type(key) == "string", "IsKeyDown: keyOrMouseName must be a string")
  if excludeBindingState == nil then excludeBindingState = false end
  assert(type(excludeBindingState) == "boolean", "IsKeyDown: excludeBindingState must be a boolean")
  M.keyReads[#M.keyReads + 1] = {
    key = key, excludeBindingState = excludeBindingState, inCombat = M.inCombat,
  }
  return M.keysDown[key] == true
end

--- Sets what IsKeyDown reports for `key`. It sends no input: no click, binding or script runs, so a
--  test chooses their order (see also M.KeyDown / M.ReleaseKey, which don't change this).
function M.SetKeyDown(key, down)
  M.keysDown[key] = down and true or nil
end

--- GetBindingKey(command, mode, context) -> key1, key2; nothing when the command has no key. Not in the
--  export's generated docs: written from how Blizzard calls it, with 1 for the one gamepad key
--  (ActionBarEditFrame.lua:95) and with nil for two (Blizzard_Keybindings.lua:105). The stub ignores the last
--  two arguments. The 8 action bar defaults are what the spec 033 probe read (docs/client-facts.md).
function M.GetBindingKey(command)
  assert(type(command) == "string", "GetBindingKey: command must be a string")
  return unpack(M.bindingKeys[command] or {})
end

function M.DefaultBindingKeys()
  local keys = {}
  for i, key in ipairs({ "PADDLEFT", "PADDUP", "PADDRIGHT", "PADDDOWN", "PAD3", "PAD4", "PAD2", "PAD1" }) do
    keys["GAMEPADACTIONBUTTON" .. i] = { key }
  end
  return keys
end

--- What Blizzard's Escape handling does (CloseSpecialWindows, UIParentPanelManager.lua:1106-1116): hides
--  every frame named in UISpecialFrames whose own shown flag is set. Returns whether there was one.
function M.CloseSpecialWindows()
  local found = false
  for _, name in pairs(_G.UISpecialFrames) do
    local frame = _G[name]
    if frame and frame:IsShown() then
      frame:Hide()
      found = true
    end
  end
  return found
end

--- Names the frames the pointer is over (none when called with no args).
function M.SetMouseOver(...)
  M.mouseOver = {}
  for i = 1, select("#", ...) do M.mouseOver[(select(i, ...))] = true end
end

-- Script helpers. They run the script as the client would for a visible frame: insecure (an error
-- in the script is raised to the caller). What the stub cannot model: whether the client also fires
-- OnClick after a drag, and
-- whether one release fires both OnReceiveDrag and OnClick/OnMouseUp (the in-game test plan checks
-- these). Each helper is one event; a test that wants both calls both.
local function RunFrameScript(frame, name, ...)
  local handler = frame.scripts[name]
  if not handler or not frame:IsVisible() then return false end
  InsecureCall(handler, frame, ...)
  return true
end

--- Only "LeftButton" counts as registered here (the client also accepts "LeftButtonDown"/"LeftButtonUp").
--- OnDragStart(frame, "LeftButton"), only if the frame registered "LeftButton" for drag.
--  Returns whether the script ran.
function M.DragStart(frame)
  if not (frame.dragButtons and frame.dragButtons.LeftButton) then return false end
  return RunFrameScript(frame, "OnDragStart", "LeftButton")
end

--- OnDragStop(frame).
function M.DragStop(frame) return RunFrameScript(frame, "OnDragStop") end

--- OnReceiveDrag(frame).
function M.ReceiveDrag(frame) return RunFrameScript(frame, "OnReceiveDrag") end

--- OnMouseWheel(frame, delta): +1 is a notch up (away from the player), -1 down. Only runs when the
--  frame enabled the wheel and is visible, like the client. Returns whether the script ran.
function M.MouseWheel(frame, delta)
  if not frame:IsMouseWheelEnabled() then return false end
  return RunFrameScript(frame, "OnMouseWheel", delta)
end

--- OnMouseDown(frame, button) (default "LeftButton"); needs EnableMouse on the frame.
function M.MouseDown(frame, button)
  if not frame:IsMouseEnabled() then return false end
  return RunFrameScript(frame, "OnMouseDown", button or "LeftButton")
end

--- OnMouseUp(frame, button) (default "LeftButton").
function M.MouseUp(frame, button) return RunFrameScript(frame, "OnMouseUp", button or "LeftButton") end

--- CVar reads (spec 020 T4). M.cvars maps a CVar name to its current value and M.cvarDefaults to
--  its default, both strings as the client stores them. Like the client (CVarDocumentation.lua):
--  GetCVar returns the value string, or nil for an unknown CVar; GetCVarDefault is marked
--  RequiresValidAndPublicCVar, so it raises for a name in neither table. GetCVarNumberOrDefault
--  follows Blizzard_SharedXMLBase/CvarUtil.lua: the value as a number, else the default as a
--  number (so it raises too when the value isn't a number and the CVar is unknown).
--  C_CVar (spec 026 T1) follows the same documentation: C_CVar.GetCVar(name) is the same read (a
--  string, or nil for an unknown CVar). C_CVar.SetCVar(name, value) is RequiresValidAndPublicCVar, so
--  it raises for an unknown CVar; the value is a string (nil puts the default back) and it returns
--  true. Every call is recorded in M.cvarSets with M.inCombat; the client allows this CVar in
--  combat too (probe, 2026-12-02). Reset makes GamePadStickAxisButtons known, default "0".
--  C_CVar.AreCVarsLoaded() takes nothing and returns a boolean (not nilable): M.cvarValuesLoaded,
--  true after Reset. Like the client before its CVars load, false changes nothing else here: tests
--  set the values they want the addon to see once it's true again.
local function InstallCVars()
  _G.GetCVar = function(name)
    assert(type(name) == "string", "GetCVar: name must be a string")
    local value = M.cvars[name]
    if value == nil then value = M.cvarDefaults[name] end
    return value
  end
  _G.GetCVarDefault = function(name)
    assert(type(name) == "string", "GetCVarDefault: name must be a string")
    if M.cvars[name] == nil and M.cvarDefaults[name] == nil then
      error("GetCVarDefault: unknown CVar " .. name)
    end
    return M.cvarDefaults[name]
  end
  _G.GetCVarNumberOrDefault = function(name)
    return tonumber(_G.GetCVar(name)) or tonumber(_G.GetCVarDefault(name))
  end
  local function Read(name)
    assert(type(name) == "string", "C_CVar.GetCVar: name must be a string")
    local value = M.cvars[name]
    if value == nil then value = M.cvarDefaults[name] end
    return value
  end
  _G.C_CVar = {
    AreCVarsLoaded = function() return M.cvarValuesLoaded == true end,
    GetCVar = Read,
    SetCVar = function(name, value)
      assert(type(name) == "string", "C_CVar.SetCVar: name must be a string")
      assert(value == nil or type(value) == "string", "C_CVar.SetCVar: value must be a string")
      if M.cvars[name] == nil and M.cvarDefaults[name] == nil then
        error("C_CVar.SetCVar: unknown CVar " .. name)
      end
      M.cvarSets[#M.cvarSets + 1] = { name = name, value = value, inCombat = M.inCombat }
      M.cvars[name] = value
      return true
    end,
  }
end

-- Opt-in emote globals (spec 030), written from Blizzard_ChatFrameBase/Mainline/ChatEmoteConstants.lua:
-- EmoteList (line 2) and TextEmoteSpeechList (line 28) are arrays of upper-case tokens (the second
-- gets the player's faction cheer appended at load, lines 53-58), the EMOTEn_TOKEN globals sit at
-- non-contiguous indices (EMOTE454_TOKEN = "FORTHEALLIANCE", 455 = "FORTHEHORDE", lines 306-307), and
-- MAXEMOTEINDEX (line 323) is one above the highest index. The EMOTEn_CMD1 globals ("/dance") come
-- from GlobalStrings, which the export doesn't hold. The lists here are a short made-up subset; the
-- indices other than 454/455 are made up. Each part can be overridden: opts.emoteList,
-- opts.speechList, opts.max (MAXEMOTEINDEX), opts.tokens / opts.commands ({ [index] = value }); a
-- value of false removes that global. Reset removes everything this installs.
function M.InstallEmotes(opts)
  opts = opts or {}
  local function pick(key, default)
    local v = opts[key]
    if v == false then return nil end
    if v == nil then return default end
    return v
  end
  M.emoteGlobals = M.emoteGlobals or {}
  local function set(name, value)
    _G[name] = value
    M.emoteGlobals[name] = true
  end
  set("EmoteList", pick("emoteList", { "WAVE", "DANCE", "BOW" }))
  set("TextEmoteSpeechList", pick("speechList", { "CHEER", "CHARGE", "DANCE", "FORTHEALLIANCE" }))
  set("MAXEMOTEINDEX", pick("max", 628))
  local tokens = pick("tokens", {
    [10] = "DANCE", [20] = "WAVE", [30] = "CHEER", [454] = "FORTHEALLIANCE", [455] = "FORTHEHORDE",
  })
  local commands = pick("commands", {
    [10] = "/dance", [20] = "/wave", [30] = "/cheer", [454] = "/forthealliance",
    [455] = "/forthehorde",
  })
  for index, token in pairs(tokens or {}) do
    set("EMOTE" .. index .. "_TOKEN", token or nil)
  end
  for index, command in pairs(commands or {}) do
    set("EMOTE" .. index .. "_CMD1", command or nil)
  end
end

--- The player's auras, who cast them, players and the group (spec 040), driven by M.auras[auraInstanceID] =
--  AuraData, M.auraCasters[auraInstanceID] = GUID, M.players[GUID] = { name, realm } and M.groupGUIDs[GUID] =
--  true. Every call is logged in M.auraCalls as { function name, arguments... }.
function M.InstallAuras()
  M.auras, M.auraCasters, M.players, M.groupGUIDs, M.auraCalls = {}, {}, {}, {}, {}
  M.playerGUID = "Player-1-00000001"
  local function Log(...) M.auraCalls[#M.auraCalls + 1] = { ... } end
  -- UnitAuraDocumentation.lua:170-206: both take (unit, auraInstanceID). The aura and the caster are nilable,
  -- and an unknown aura has no caster (RequiresValidUnitAuraInstance: ReturnNothing).
  _G.C_UnitAuras = {
    GetAuraDataByAuraInstanceID = function(unit, id)
      Log("GetAuraDataByAuraInstanceID", unit, id)
      if unit == "player" then return M.auras[id] end
    end,
    GetAuraCasterGUID = function(unit, id)
      Log("GetAuraCasterGUID", unit, id)
      if unit == "player" then return M.auraCasters[id] end
    end,
  }
  -- PartyInfoDocumentation.lua:419-434: (guid [, category]) -> bool.
  _G.C_PartyInfo = {
    IsGUIDInGroup = function(guid)
      Log("IsGUIDInGroup", guid)
      return M.groupGUIDs[guid] == true
    end,
  }
  -- PlayerScriptDocumentation.lua:836-858: class, class token, race, race token, sex, name, realm ("" for the
  -- player's own) and level, or nothing.
  _G.GetPlayerInfoByGUID = function(guid)
    Log("GetPlayerInfoByGUID", guid)
    local player = M.players[guid]
    if player then return "Mage", "MAGE", "Human", "Human", 2, player[1], player[2], 60 end
  end
  -- UnitDocumentation.lua:1240-1255: nilable. Only the player has one here.
  _G.UnitGUID = function(unit)
    Log("UnitGUID", unit)
    if unit == "player" then return M.playerGUID end
  end
end

function M.Reset()
  for _, name in ipairs(INSTALLED) do _G[name] = nil end
  for name in pairs(M.emoteGlobals or {}) do _G[name] = nil end
  M.emoteGlobals = {}
  M.playerFaction = "Alliance"
  M.playerClass, M.forms, M.activeForm, M.onSecureAction = nil, {}, nil, nil
  table.wipe = nil -- installed by InstallGamepadUI
  for _, name in ipairs(namedGlobals) do _G[name] = nil end
  namedGlobals = {}
  M.frames, M.chat, M.inCombat, M.time = {}, {}, false, 0
  M.timers, M.animationGroups, timerSeq = {}, {}, 0
  M.loadedAddOns, M.bindingCalls, M.bindingGroupsCreated, M.inputStyle = {}, {}, 0, "Mkb"
  M.activeBindingGroups = {}
  M.overrideBindings, M.overrideCalls, M.blocked, bindingSeq = {}, {}, {}, 0
  M.secureClicks, M.inSecureClick, M.actionButtonUseKeyDown = {}, false, true
  M.auctionHouseAPIReads, M.auctionHouseFunctions, M.shownPopups = {}, {}, {}
  M.clubAPIReads = {}
  M.settingsUI = NewSettingsUI()
  M.knownAtlases, M.missingTextures, M.radialMissing = DefaultAtlases(), {}, false
  M.wraps, M.secureActions, M.gamepadState, M.macroConditions, M.drivers = {}, {}, nil, {}, {}
  M.stickConfigNames = { [0] = "Movement", [1] = "Camera" }
  M.items, M.itemLoadRequests, M.spells = {}, {}, {}
  M.inventory = {}
  M.spellLoadRequests = {}
  M.spellbook = { lines = {} }
  M.mounts, M.pets, M.petSpecies, M.toys, M.toyFilter = {}, {}, {}, {}, {}
  M.toyDefaultFilters = true
  M.professions, M.professionInfo, M.collectionWrites, M.petSummons = {}, {}, {}, {}
  M.mountSummons, M.dismounts = {}, {}
  M.emotePerforms, M.performEmoteResult = {}, true
  M.InstallAuras()
  M.cursorX, M.cursorY, M.mouseDown, M.mouseOver = 0, 0, {}, {}
  M.keysDown, M.keyReads = {}, {}
  M.cvars, M.cvarDefaults, M.cvarSets = {}, { GamePadStickAxisButtons = "0" }, {}
  M.cvarValuesLoaded = true
  M.sounds = {}
  M.smartNavigationReads, M.smartNavigationCalls, M.smartNavigationWrites = {}, {}, {}
  M.smartNavigationScrollCalls = {}
  M.smartNavigationCursorCalls = {}
  M.managerCalls, M.navigationBinds = {}, false
  M.smartNavigationTargetCalls, M.ahSearchCalls = {}, {}
  M.taxiPoints, M.taxiCalls, M.takenTaxiNodes, M.taxiClicks = {}, {}, {}, {}
  M.SetTaxiPoints, M.OpenTaxiMap, M.CloseTaxiMap = nil, nil, nil
  M.cursorItem, M.clearCursorKeepsItem, M.cursorItemRaises = nil, false, false
  smartNavState = nil
  M.gamepadBar, M.gameTooltip, M.wrapTainted, M.cvarsLoaded = nil, nil, false, false
  restrictionState, M.restrictionReads, M.restrictionRaises = nil, {}, false
  M.bags, M.macros, M.macroCalls, M.cursor = {}, { account = {}, character = {} }, {}, nil
  M.actions, M.actionCalls, M.uiErrors, M.invalidActionSlots = {}, {}, {}, {}
  M.gamepadFirstSlot, M.gamepadFirstPetSlot, M.placeActionFails, M.petHasActionBar = 157, 11, false, false
  M.flyouts, M.outfits, M.equipmentSets = {}, {}, {}
  M.uiPanels, M.bagsOpen = {}, false
  M.uiPanelCalls, M.settingsPanelHides = {}, 0
  M.missingTemplates, M.templateOmits = {}, {}
  M.xmlTemplates, M.inputTransitions, M.radialButtonHides = {}, {}, 0
  M.missingInheritedMakesPlain = false
  secureDepth, handleFrames, frameHandles = 0, {}, {}

  -- Like the client's default handler, but it records instead of showing a popup. A spec swaps
  -- M.errorHandler the way seterrorhandler would; geterrorhandler returns the current one.
  M.errors, M.expectErrors = {}, false
  M.errorHandler = function(err) M.errors[#M.errors + 1] = err end
  _G.geterrorhandler = function() return M.errorHandler end
  _G.CreateFrame = NewFrame
  _G.C_XMLUtil = { GetTemplateInfo = M.GetTemplateInfo }
  _G.Square = function(value) return value * value end -- Blizzard_SharedXMLBase/MathUtil.lua:79
  _G.C_Texture = {
    -- nil for an unknown atlas, like the client (MayReturnNothing).
    GetAtlasInfo = function(atlas)
      local known = M.knownAtlases[atlas]
      -- A test can give an atlas its own size: knownAtlases[name] = { width = w, height = h }.
      if type(known) == "table" then return { width = known.width, height = known.height } end
      if known then return { width = 64, height = 64 } end
    end,
  }
  _G.AUCTION_HOUSE_DIALOG_BUY_NOW, _G.CANCEL, _G.OKAY = "Buy Now", "Cancel", "Okay"
  -- ACCEPT: a global the export reads (GameDialogDefs.lua:149); its text is localized, so "Accept" is a stand-in.
  _G.ACCEPT = "Accept"
  -- The buy panel's quantity label (Blizzard_AuctionHouseCommoditiesBuyFrame.xml labelText). Its text
  -- isn't in the export, so it's unset by default (Sofabound's "Quantity" fallback); tests set it.
  _G.AUCTION_HOUSE_QUANTITY_LABEL = nil
  -- The AH buttons' XML text globals (spec 034's X footer); not in the export either, so unset by default.
  _G.AUCTION_HOUSE_BUY_BUTTON, _G.AUCTION_HOUSE_BUYOUT_BUTTON, _G.AUCTION_HOUSE_POST_BUTTON = nil, nil, nil
  -- The stack split footer's "Amount" label (Blizzard_FrameXML/Mainline/StackSplitFrame.lua); its text
  -- isn't in the export either, so it's unset by default (Sofabound's "Amount" fallback).
  _G.FRAME_ACTION_AMOUNT = nil
  _G.SetOverrideBindingClick = SetOverrideBindingClick
  _G.ClearOverrideBindings = ClearOverrideBindings
  _G.GetBindingAction = GetBindingAction
  _G.SecureHandlerWrapScript = SecureHandlerWrapScript
  _G.SecureHandlerExecute = SecureHandlerExecute
  _G.SecureHandlerSetFrameRef = SecureHandlerSetFrameRef
  _G.RegisterStateDriver = RegisterStateDriver
  _G.UnregisterStateDriver = UnregisterStateDriver
  _G.C_GamePad = {
    -- nil when no controller is connected (M.gamepadState nil).
    GetDeviceMappedState = function() return M.gamepadState end,
    -- 0-based stick index -> config name ("Movement", "Camera"); nil past the last stick.
    StickIndexToConfigName = function(index) return M.stickConfigNames[index] end,
  }
  _G.C_Item, _G.C_Spell, _G.C_SpellBook = NewCItem(), NewCSpell(), NewCSpellBook()
  InstallCollections()
  _G.C_Container = NewCContainer()
  -- Constants.lua: NUM_BAG_SLOTS = Constants.InventoryConstants.NumBagSlots (4 on Mainline).
  _G.NUM_BAG_SLOTS = 4
  -- Constants.lua:136-155 (INVSLOT_FIRST_EQUIPPED = INVSLOT_HEAD = 1, INVSLOT_LAST_EQUIPPED =
  -- INVSLOT_TABARD = 19). Tests may change them; Reset sets them again.
  _G.INVSLOT_FIRST_EQUIPPED, _G.INVSLOT_LAST_EQUIPPED = 1, 19
  -- GetInventoryItemID(unit, slot) returns the item ID worn in the slot, nil when empty (an old global,
  -- not in the generated docs; Blizzard_TutorialLogic.lua:1149 calls it with "player"). Only "player" is
  -- faked: wow.inventory[slot].
  _G.GetInventoryItemID = function(unit, slot)
    if unit ~= "player" then return nil end
    return M.inventory[slot]
  end
  -- Like UIParentPanelManager.lua: GetUIPanel answers only for the five area keys (nil for any
  -- other key) with the frame occupying that area, or nil when the area is empty.
  _G.GetUIPanel = function(key)
    if PANEL_AREAS[key] then return M.uiPanels[key] end
    return nil
  end
  -- A list of global frame names (the client's starts with a few tooltip/popup names; none of
  -- those frames exist here, so they read as closed).
  _G.UISpecialFrames = { "ItemRefTooltip", "ColorPickerFrame" }
  -- Like ContainerFrame.lua's IsAnyBagOpen: a boolean.
  _G.IsAnyBagOpen = function() return M.bagsOpen and true or false end
  _G.UIParent = RawFrame("Frame", "UIParent")
  -- Like UIParentPanelManager.lua's HideUIPanel: nothing for a nil or hidden frame (unless
  -- skipShownCheck); nothing from insecure code in combat (CheckProtectedFunctionsAllowed); a frame
  -- with no panel "area" (SettingsPanel and the gamepad edit frame have none) is simply hidden.
  _G.HideUIPanel = function(frame, _, skipShownCheck)
    if not frame then return end
    local call = { kind = "hide", frame = frame, inCombat = M.inCombat, hidden = false }
    M.uiPanelCalls[#M.uiPanelCalls + 1] = call
    if not skipShownCheck and not frame:IsShown() then return end
    if M.inCombat and secureDepth == 0 then return end
    frame:Hide()
    call.hidden = true
  end
  _G.DEFAULT_CHAT_FRAME = {
    AddMessage = function(_, message) M.chat[#M.chat + 1] = message end,
  }
  _G.SlashCmdList = {}
  _G.InCombatLockdown = function() return M.inCombat end
  _G.issecretvalue = function() return false end
  -- UnitFactionGroup(unit [, checkDisplayRace]) returns the faction tag and its localized name
  -- (Blizzard_APIDocumentationGenerated/UnitDocumentation.lua:1206-1221); ChatFrameMenuButton.lua:104
  -- calls it with "player". Only "player" is faked (nil otherwise). wow.playerFaction picks the answer
  -- ("Alliance", "Horde" or "Neutral"; nil gives no result).
  _G.UnitFactionGroup = function(unit)
    if unit ~= "player" then return nil end
    return M.playerFaction, M.playerFaction
  end
  -- UnitClass(unit) returns the localized class name, its token and its ID, or nothing
  -- (UnitDocumentation.lua:910-928). Only "player" is faked: wow.playerClass is the token.
  _G.UnitClass = function(unit)
    if unit == "player" and M.playerClass then return "Class " .. M.playerClass, M.playerClass, 1 end
  end
  -- Old globals, not in the generated docs: StanceBar.lua:62-70 reads the number of known forms, then texture,
  -- isActive, isCastable and spellID for each. wow.forms holds the spell IDs; wow.activeForm the active index.
  _G.GetNumShapeshiftForms = function() return #M.forms end
  _G.GetShapeshiftFormInfo = function(index)
    if M.forms[index] then return 134400, index == M.activeForm, true, M.forms[index] end
  end
  -- C_ChatInfo.PerformEmote(emoteName [, targetName, suppressMoveError]) returns success, a bool
  -- (Blizzard_APIDocumentationGenerated/ChatInfoDocumentation.lua:450-467; HasRestrictions, so it
  -- answers false when restricted). Not blocked in combat or from insecure code (spec 030 P1, in game).
  -- Each call is recorded with all its arguments and their count (select("#", ...), so a trailing nil
  -- counts), whether combat was on, and whether it ran in secure code; it returns wow.performEmoteResult.
  -- Only PerformEmote is faked.
  _G.C_ChatInfo = {
    PerformEmote = function(...)
      M.emotePerforms[#M.emotePerforms + 1] = { args = { ... }, n = select("#", ...), inCombat = M.inCombat,
        secure = secureDepth > 0 }
      return M.performEmoteResult
    end,
  }
  -- Blizzard colour objects (used with :GetRGB(), e.g. Blizzard_SharedXML EventEditBox.lua,
  -- UIDropDownMenu.lua). The export doesn't define the values; these are the usual gold and grey.
  local function Color(r, g, b)
    return { r = r, g = g, b = b, GetRGB = function(self) return self.r, self.g, self.b end }
  end
  _G.NORMAL_FONT_COLOR = Color(1, 0.82, 0)
  _G.RED_FONT_COLOR = Color(1, 0.125, 0.125)
  _G.GRAY_FONT_COLOR = Color(0.5, 0.5, 0.5)
  _G.GameFontHighlightHuge = {} -- a font object (Blizzard_Fonts_Shared/Shared/FontStyles.xml:215)
  -- Blizzard_UIErrorsFrame's MessageFrame: AddMessage(text, r, g, b, a, messageType) is recorded.
  -- AddExternalErrorMessage(message) (spec 032; export Blizzard_UIErrorsFrame/Mainline/UIErrorsFrame.lua
  -- 159-168, 191-195): the mixin shows the message in RED_FONT_COLOR (read when called) at alpha 1.0 as a
  -- system error, unless the same text is on screen (then it flashes that line) or messages are
  -- suppressed (then nothing shows). The fake records every call as one entry with external = true and
  -- models neither flashing nor suppression, so tests can count calls.
  _G.UIErrorsFrame = {
    AddMessage = function(_, text, r, g, b, a)
      M.uiErrors[#M.uiErrors + 1] = { text = text, r = r, g = g, b = b, a = a }
    end,
    AddExternalErrorMessage = function(_, text)
      local r, g, b = _G.RED_FONT_COLOR:GetRGB()
      M.uiErrors[#M.uiErrors + 1] = { text = text, r = r, g = g, b = b, a = 1, external = true }
    end,
  }
  _G.ClearCursor = ClearCursor
  -- CursorDocumentation.lua:11-19: C_Cursor.GetCursorItem() -> the cursor's ItemLocation, or nothing
  -- (MayReturnNothing). Driven by M.SetCursorItem; M.cursorItemRaises makes it raise. Each call is
  -- logged in M.ahSearchCalls (spec 029).
  _G.C_Cursor = {
    GetCursorItem = function()
      M.ahSearchCalls[#M.ahSearchCalls + 1] = { method = "GetCursorItem", inCombat = M.inCombat }
      if M.cursorItemRaises then error("GetCursorItem: raised for the test", 2) end
      return M.cursorItem
    end,
  }
  _G.GetCursorInfo = GetCursorInfo
  _G.GetCursorPosition = function() return M.cursorX, M.cursorY end
  InstallCVars()
  -- Sounds (spec 023 T4). SOUNDKIT: Blizzard_SharedXML/Mainline/SoundKitConstants.lua:2 is the table
  -- (Forever loads the "Family" folder, Blizzard_SharedXML.toc:163), and :48 gives
  -- IG_MAINMENU_OPTION_CHECKBOX_ON = 856. PlaySound follows SoundDocumentation.lua:52-73: soundKitID
  -- is a required number (anything else raises), then uiSoundSubType, forceNoDuplicates and
  -- runFinishCallback, and the optional overridePriority and volumeOverride (none modeled). The real
  -- one is MayReturnNothing (it can return nothing); the stub returns success and a handle, which
  -- nothing in Sofabound reads. Every call is recorded
  -- as { id, inCombat } in M.sounds, so tests can count the sounds a click played.
  -- :36-37 of the same file: IG_CHARACTER_INFO_OPEN = 839, IG_CHARACTER_INFO_CLOSE = 840; :7:
  -- GS_TITLE_OPTION_OK = 798 (the docked popup's buttons, SecureUIPanelTemplates.lua:107-117).
  -- UI_TOYBOX_TABS = 43938 (SoundKitConstants.lua:153; the Add picker's side tabs).
  -- IG_MAINMENU_OPEN = 850, IG_MAINMENU_CLOSE = 851 (:42-43; the centred dialog, GameDialog.lua:758, :769).
  -- IG_MAINMENU_OPTION_CHECKBOX_OFF = 857 (:49).
  -- GAMEPAD_RADIAL_MENU_OPEN, _HIGHLIGHT and _CLOSE (:993-997; GamepadRadial.lua:533, 973, 573).
  _G.SOUNDKIT = { IG_MAINMENU_OPTION_CHECKBOX_ON = 856, IG_MAINMENU_OPTION_CHECKBOX_OFF = 857,
    IG_CHARACTER_INFO_OPEN = 839, IG_CHARACTER_INFO_CLOSE = 840, GS_TITLE_OPTION_OK = 798, UI_TOYBOX_TABS = 43938,
    IG_MAINMENU_OPEN = 850, IG_MAINMENU_CLOSE = 851,
    GAMEPAD_RADIAL_MENU_OPEN = 370991, GAMEPAD_RADIAL_MENU_HIGHLIGHT = 370996, GAMEPAD_RADIAL_MENU_CLOSE = 371001 }
  _G.PlaySound = function(soundKitID)
    assert(type(soundKitID) == "number", "PlaySound: soundKitID must be a number")
    M.sounds[#M.sounds + 1] = { id = soundKitID, inCombat = M.inCombat }
    return true, #M.sounds
  end
  _G.IsMouseButtonDown = function(button)
    if button == nil then return next(M.mouseDown) ~= nil end
    return M.mouseDown[button] == true
  end
  _G.IsKeyDown = M.IsKeyDown
  M.bindingKeys = M.DefaultBindingKeys()
  _G.GetBindingKey = M.GetBindingKey
  _G.DISABLED_FONT_COLOR = Color(0.5, 0.5, 0.5)
  -- StaticPopup.lua:1051-1053: whether any dialog is on Blizzard's shown list, whatever the input style. Here:
  -- those of M.SetStaticPopupShown and M.OpenStaticPopup.
  _G.StaticPopup_IsAnyDialogShown = function()
    local handler = _G.GamepadMode and _G.GamepadMode.PopupHandler
    return next(M.shownPopups) ~= nil or (handler ~= nil and #handler.visiblePopups > 0)
  end
  _G.GetTime = function() return M.time end
  _G.GetBuildInfo = function() return "1.60.1", "00000", "Jan 1 2026", 16001 end
  _G.UnitName = function(unit) if unit == "player" then return "Tester" end end
  _G.hooksecurefunc = function(tbl, name, hook)
    if type(tbl) == "string" then tbl, name, hook = _G, tbl, name end
    local original = tbl[name]
    assert(type(original) == "function", "hooksecurefunc: " .. tostring(name) .. " is not a function")
    tbl[name] = function(...)
      local results = { original(...) }
      hook(...)
      return unpack(results)
    end
  end
  _G.C_AddOns = {
    GetAddOnMetadata = function(name, field)
      if name == ADDON_NAME then return M.TocMetadata(field) end
    end,
    -- Returns loadedOrLoading, loaded like the modern client.
    IsAddOnLoaded = function(name)
      local loaded = M.loadedAddOns[name] and true or false
      return loaded, loaded
    end,
  }
  _G.C_Timer = {
    After = TimerAfter, -- queued; run them with M.AdvanceTime(seconds)
  }

  -- WoW string/table extensions.
  _G.wipe = function(t) for k in pairs(t) do t[k] = nil end return t end
  _G.strtrim = function(s) return (s:gsub("^%s+", ""):gsub("%s+$", "")) end
  _G.strsplit = function(sep, s)
    local parts = {}
    for piece in (s .. sep):gmatch("(.-)" .. sep:gsub("%p", "%%%0")) do
      parts[#parts + 1] = piece
    end
    return unpack(parts)
  end
  _G.tinsert, _G.tremove = table.insert, table.remove
end

---------------------------------------------------------------------------
-- Controller UI: GamepadMode/EventRegistry fakes, plus Blizzard's real tab indicators
-- component loaded from the local UI export (never copied into this repo)
---------------------------------------------------------------------------
local BLIZZARD_UI_ENV = "SOFABOUND_BLIZZARD_UI"
local BLIZZARD_UI_DEFAULT = "/Applications/World of Warcraft/_forever_/BlizzardInterfaceCode/Interface/AddOns"
local TAB_INDICATORS_FILE = "Blizzard_GamepadSharedUtility/Tab/TabIndicators.lua"

--- Message for tests that skip because the export is missing.
M.BLIZZARD_UI_MISSING = "Blizzard UI export not found; set " .. BLIZZARD_UI_ENV

--- Folder of the Blizzard UI export (".../BlizzardInterfaceCode/Interface/AddOns"): the
--  SOFABOUND_BLIZZARD_UI environment variable if set and non-empty, else the default install.
function M.BlizzardUIPath()
  local path = os.getenv(BLIZZARD_UI_ENV)
  if path == nil or path == "" then path = BLIZZARD_UI_DEFAULT end
  return (path:gsub("/+$", ""))
end

local function TabIndicatorsPath()
  return M.BlizzardUIPath() .. "/" .. TAB_INDICATORS_FILE
end

--- True when the export's TabIndicators.lua is readable, i.e. InstallGamepadUI can load
--  the real GamepadTabIndicatorsMixin.
function M.HasBlizzardUI()
  local file = io.open(TabIndicatorsPath(), "r")
  if not file then return false end
  file:close()
  return true
end

local function RecordBinding(kind, group)
  M.bindingCalls[#M.bindingCalls + 1] = { kind = kind, group = group, inCombat = M.inCombat }
end

local function NewBindingGroup()
  M.bindingGroupsCreated = M.bindingGroupsCreated + 1
  local group = { buttonBindings = {} }
  --- Records key -> button frame name; the client looks the frame up by name when pressed.
  function group:AddButtonBinding(key, buttonName)
    assert(type(buttonName) == "string", "AddButtonBinding: button frame name must be a string")
    self.buttonBindings[key] = buttonName
  end
  return group
end

local function RemoveActiveGroup(group)
  for i, g in ipairs(M.activeBindingGroups) do
    if g == group then table.remove(M.activeBindingGroups, i) return end
  end
end

--- Pushes `group` on top of the active stack; an already-active group moves to the top.
local function ActivateGroup(group)
  RecordBinding("activate", group)
  RemoveActiveGroup(group)
  M.activeBindingGroups[#M.activeBindingGroups + 1] = group
end

local function DeactivateGroup(group)
  RecordBinding("deactivate", group)
  RemoveActiveGroup(group)
end

--- Runs the export's TabIndicators.lua in the global environment, which defines
--  GamepadTabIndicatorsMixin and GamepadTabIndicatorButtonMixin. Returns true if loaded.
local function LoadBlizzardTabIndicators()
  if not M.HasBlizzardUI() then return false end
  local chunk = assert(loadfile(TabIndicatorsPath()))
  chunk()
  return true
end

local COMBAT_RESTRICTION = 0 -- Enum.AddOnRestrictionType.Combat (RestrictedActionsConstantsDocumentation.lua)

-- SecureHelper.lua:26-28 for an insecure caller: refused while the Combat restriction is active. The
-- fake also treats M.inCombat as active (the client raises the restriction with combat lockdown).
local function WrapperRefuses()
  return M.inCombat or (restrictionState ~= nil and restrictionState[COMBAT_RESTRICTION] and true) or false
end

local function CallOptional(frame, method)
  if frame and type(frame[method]) == "function" then frame[method](frame) end
end

--- RefreshFocus (:1003-1007) with RefreshJumpHints (:947-1001): every listed frame's hints are hidden, then the
--  focused frame's neighbours in the list get LT and RT, or with the UI unfocused, the frame View would focus gets its
--  own hint. A frame off the list keeps the hint it had. Raises when the frame that has or would get focus
--  isn't listed.
function M.RefreshGamepadFocus()
  local manager = _G.GamepadMode.FrameControlsManager
  local uiFocused, frames = manager.isUIFocused, manager.shownFrames
  local focused = not uiFocused and _G.GamepadMode.PopupHandler.visiblePopups[1] or manager.focusedFrame
  local index
  for i, frame in ipairs(frames) do
    for _, hint in ipairs({ "Left", "Right", "Focus" }) do CallOptional(frame, "Hide" .. hint .. "JumpHint") end
    if frame == focused then index = i end
  end
  if focused and not focused.disableFrameFocusPagingWhenFocused then
    if not uiFocused then CallOptional(focused, "ShowFocusJumpHint") end
    assert(index, "Frame is not tracked by FrameControlsManager")
    if uiFocused then
      CallOptional(frames[index - 1], "ShowLeftJumpHint")
      CallOptional(frames[index + 1], "ShowRightJumpHint")
    end
  end
  _G.EventRegistry:TriggerEvent("Gamepad.RefreshFrameFocus")
end

--- FrameControlsManager.lua's four SecureHelper-wrapped calls: FrameShown, FrameHidden (:392-552), HandlePopupShown
--  and HandlePopupHide (:563-589). Calls are logged in M.managerCalls: { method, frame, takeFocus (FrameShown's third
--  argument), inCombat, refused }; a refused one also goes to M.blocked. Blizzard's own calls go through
--  M.SecureManagerCall. Not modeled: sorting by screen position (new frames go last), suspended menus, frame groups,
--  returnToPlayerControl, and dropping a spell that waits for an item when the list empties.
--  A pop-up's first focus also hooks its OnHide for good (SmartNavigation.lua:812-824): HandlePanelClose >
--  RemovePanelInfo is wrapped too (:869-902), so hiding a joined addon window while it's refused goes to M.blocked.
--  Blizzard's own windows are hidden by secure code, so FrameShown's frames have no such hook here.
--  (On M because the file is at Lua's 200-local limit.)
function M.AddPopupCalls(manager)
  manager.shownFrames, manager.popupReturnFrames, manager.isPopupFrame = {}, {}, {}
  local hookedFrames, run = {}, {}

  local function ListIndex(frame)
    for i, shown in ipairs(manager.shownFrames) do
      if shown == frame then return i end
    end
    return nil
  end

  local function HookHide(frame)
    if hookedFrames[frame] or not manager.isPopupFrame[frame] or frame.useCustomNavigation then return end
    hookedFrames[frame] = true
    frame:HookScript("OnHide", function()
      if WrapperRefuses() then M.blocked[#M.blocked + 1] = { kind = "RemovePanelInfo", inCombat = true } end
    end)
  end

  local function Focus(frame)
    if not (frame and ListIndex(frame) and frame:IsShown()) then return false end
    HookHide(frame)
    M.SetGamepadFocus(frame, true)
    return true
  end

  function run.FrameShown(frame, isPopup, shouldFocus)
    if ListIndex(frame) then return false end
    table.insert(manager.shownFrames, frame)
    if isPopup then manager.isPopupFrame[frame] = true end
    -- Before shouldFocus is looked at: FrameShown(frame, false, false) turns the UI focus on too.
    if not manager.isUIFocused then manager.isUIFocused = not (isPopup and frame.skipGamepadAutoFocus) end
    if manager.isUIFocused then
      if shouldFocus == nil then shouldFocus = true end
      if type(shouldFocus) == "function" then shouldFocus = shouldFocus() end
      if isPopup then shouldFocus = not frame.skipGamepadAutoFocus end
      if shouldFocus then Focus(frame) end
    elseif isPopup then
      manager.focusedFrame = frame
    end
    manager.focusedFrame = manager.focusedFrame or frame
    M.RefreshGamepadFocus()
    return true
  end

  function run.FrameHidden(frame)
    local index = ListIndex(frame)
    if not index then return false end
    local returnFrame = manager.popupReturnFrames[frame]
    manager.popupReturnFrames[frame], manager.isPopupFrame[frame] = nil, nil
    table.remove(manager.shownFrames, index)
    local first = manager.shownFrames[1]
    if manager.focusedFrame == frame then
      if not first then
        M.SetGamepadFocus(nil, false)
      elseif not manager.isUIFocused then
        manager.focusedFrame = first
      elseif not (Focus(returnFrame) or Focus(first)) then
        M.SetGamepadFocus(nil, true) -- the UI focus stays on, with no frame
      end
    elseif not first and manager.isUIFocused then
      M.SetGamepadFocus(nil, false)
    end
    M.RefreshGamepadFocus()
    return true
  end

  function run.HandlePopupShown(frame)
    local returnFrame = manager.isUIFocused and not frame.skipGamepadAutoFocus and manager.focusedFrame or nil
    -- After FrameShown's events, so they can't see the return frame yet.
    if run.FrameShown(frame, true) then manager.popupReturnFrames[frame] = returnFrame end
  end

  function run.HandlePopupHide(frame) run.FrameHidden(frame) end

  --- Runs a call as Blizzard's own code does: never refused, and not logged.
  function M.SecureManagerCall(method, ...)
    if M.inputStyle == "Gamepad" then return run[method](...) end -- IsGamepadUIEnabled, else all do nothing
  end

  for method in pairs(run) do
    manager[method] = function(self, frame, ...)
      assert(self == manager, method .. ": call it as a method")
      local call = { method = method, frame = frame, takeFocus = select(2, ...), inCombat = M.inCombat }
      M.managerCalls[#M.managerCalls + 1] = call
      if WrapperRefuses() then
        call.refused = true
        M.blocked[#M.blocked + 1] = { kind = method, inCombat = true }
        return nil
      end
      return M.SecureManagerCall(method, frame, ...)
    end
  end
end

--- Opens `frame` as one of Blizzard's static pop-ups (StaticPopupGamepad.lua, OnPopupOpened). With
--  frame.hideOnEscape, losing focus closes it (ClearFocus).
function M.OpenStaticPopup(frame)
  frame.useCustomNavigation = true
  frame.UnfocusGamepad = function() if frame.hideOnEscape then M.CloseStaticPopup(frame) end end
  frame:Show()
  table.insert(_G.GamepadMode.PopupHandler.visiblePopups, frame)
  M.SecureManagerCall("HandlePopupShown", frame)
end

--- Closes it again (OnPopupClosed). Does nothing when it's closed already.
function M.CloseStaticPopup(frame)
  local visible = _G.GamepadMode.PopupHandler.visiblePopups
  for i, popup in ipairs(visible) do
    if popup == frame then
      table.remove(visible, i)
      frame:Hide()
      M.SecureManagerCall("HandlePopupHide", frame)
      return
    end
  end
end

--- Installs fakes of the controller UI the addon reads (GamepadMode, EventRegistry,
--  C_InputInterfaceStyle, Enum, PanelTemplates_GetSelectedTab) and the globals Blizzard's
--  TabIndicators.lua needs, then loads that real file from the export if it's present.
--  Returns true when GamepadTabIndicatorsMixin is available; without the export the
--  template stays missing. Not installed by Reset, so the default is "the component is missing".
function M.InstallGamepadUI()
  local callbacks = {}
  _G.GAMEPAD_SHOULDER_LEFT, _G.GAMEPAD_SHOULDER_RIGHT = "PADLSHOULDER", "PADRSHOULDER"
  _G.GamepadMode = {
    FrameControlsManager = {
      focusedFrame = nil,
      isUIFocused = false,
      GetActiveFrame = function(self) return self.focusedFrame end,
    },
    PopupHandler = { visiblePopups = {} },
    CreateBindingGroup = NewBindingGroup,
    ActivateBindingGroup = ActivateGroup,
    DeactivateBindingGroup = DeactivateGroup,
  }
  M.AddPopupCalls(_G.GamepadMode.FrameControlsManager)
  -- Callbacks are keyed by owner per event; registering again replaces the function.
  _G.EventRegistry = {
    RegisterCallback = function(_, event, fn, owner)
      assert(type(event) == "string", "RegisterCallback: event must be a string")
      assert(type(fn) == "function", "RegisterCallback: callback must be a function")
      assert(owner ~= nil, "RegisterCallback: owner is required")
      callbacks[event] = callbacks[event] or {}
      for _, entry in ipairs(callbacks[event]) do
        if entry.owner == owner then entry.fn = fn return end
      end
      table.insert(callbacks[event], { fn = fn, owner = owner })
    end,
    UnregisterCallback = function(_, event, owner)
      for i, entry in ipairs(callbacks[event] or {}) do
        if entry.owner == owner then table.remove(callbacks[event], i) return end
      end
    end,
    TriggerEvent = function(_, event, ...)
      for _, entry in ipairs(callbacks[event] or {}) do entry.fn(entry.owner, ...) end
    end,
  }
  _G.Enum = {
    InputDeviceInterfaceType = { Mkb = 0, Gamepad = 1 },
    -- SpellBookConstantsDocumentation.lua (spec 011 T8).
    SpellBookSpellBank = { Player = 0, Pet = 1 },
    SpellBookItemType = { None = 0, Spell = 1, FutureSpell = 2, PetAction = 3, Flyout = 4 },
    -- Kept when M.InstallRestrictedActions() ran first (nil otherwise).
    AddOnRestrictionType = _G.Enum and _G.Enum.AddOnRestrictionType,
  }
  _G.C_InputInterfaceStyle = {
    GetCurrentStyle = function() return _G.Enum.InputDeviceInterfaceType[M.inputStyle] end,
  }
  _G.PanelTemplates_GetSelectedTab = function(frame) return frame.selectedTab end
  _G.GlueTemplates_GetSelectedTab = function(frame) return frame.selectedTab end
  _G.InGlue = function() return false end -- tests run in-game UI, never the login screen
  -- The client stores this as a secure value on the frame; tests read the plain field.
  -- Utility.lua:46-52: SecureHelper refuses it like the wrapped calls.
  _G.SmartNavigation_MarkFrameIgnored = function(frame, dontPropagate)
    if WrapperRefuses() then
      M.blocked[#M.blocked + 1] = { kind = "SmartNavigation_MarkFrameIgnored", inCombat = true }
      return
    end
    if dontPropagate then
      frame.smartNavigationIgnoredDontPropagate = true
    else
      frame.smartNavigationIgnored = true
    end
  end
  table.wipe = _G.wipe
  return LoadBlizzardTabIndicators()
end

--- Mirrors the FrameControlsManager: when the frame changes, the old frame's UnfocusGamepad
--  runs while focusedFrame still points at it (even if the UI was already unfocused, so a
--  frame can be unfocused twice), then the state changes, the new frame's FocusGamepad runs,
--  and "Gamepad.RefreshFrameFocus" fires. `SetGamepadFocus(sameFrame, false)` is
--  SetUIFocusState(false): UnfocusGamepad runs if the UI was focused, focusedFrame is kept.
--  StartFocus and EndFocus run right after FocusGamepad and UnfocusGamepad (:55-56, :110-111). The frame joins
--  the shown list if it isn't in it. With M.navigationBinds = true, Blizzard's navigation sets A, B and the D-pad on
--  its own owner each time it turns on, before FocusGamepad (:15-22, SmartNavigation.lua:276), and frees them when
--  the UI loses focus.
function M.SetGamepadFocus(frame, isUIFocused)
  local manager = _G.GamepadMode.FrameControlsManager
  isUIFocused = isUIFocused and true or false
  local old = manager.focusedFrame
  if old and (frame ~= old or (manager.isUIFocused and not isUIFocused)) then
    CallOptional(old, "UnfocusGamepad")
    CallOptional(old, "EndFocus")
  end
  local listed = frame == nil
  for _, shown in ipairs(manager.shownFrames) do listed = listed or shown == frame end
  if not listed then table.insert(manager.shownFrames, frame) end
  local gainsFocus = frame ~= nil and isUIFocused and not (frame == old and manager.isUIFocused)
  if not (frame == old and not isUIFocused) then manager.focusedFrame = frame end
  manager.isUIFocused = isUIFocused
  if M.navigationBinds and isUIFocused ~= (manager.navigationOn == true) then
    manager.navigationOn = isUIFocused
    manager.navigationOwner = manager.navigationOwner or _G.CreateFrame("Frame")
    _G.ClearOverrideBindings(manager.navigationOwner)
    for _, key in ipairs(isUIFocused and { "PAD1", "PAD2", "PADDUP", "PADDDOWN", "PADDLEFT", "PADDRIGHT" } or {}) do
      _G.SetOverrideBindingClick(manager.navigationOwner, true, key, "BlizzardNavigation", "LeftButton")
    end
  end
  if gainsFocus then
    CallOptional(frame, "FocusGamepad")
    CallOptional(frame, "StartFocus")
  end
  M.RefreshGamepadFocus()
end

--- Clears the manager state without firing any event, like ResetVars when the gamepad UI
--  shuts down on a switch to mouse and keyboard.
function M.ClearGamepadFocusState()
  local manager = _G.GamepadMode.FrameControlsManager
  manager.focusedFrame, manager.isUIFocused = nil, false
  manager.shownFrames, manager.popupReturnFrames, manager.isPopupFrame = {}, {}, {}
end

--- "Gamepad" or "Mkb": what C_InputInterfaceStyle.GetCurrentStyle reports.
function M.SetInputStyle(style)
  assert(style == "Gamepad" or style == "Mkb", "SetInputStyle: Gamepad or Mkb")
  M.inputStyle = style
end

--- Whether the client would deliver this press/release to `button`: only clicks it registered
--  (RegisterForClicks; a plain Button defaults to "LeftButtonUp"; AnyDown/AnyUp cover any button).
local function DeliversClick(button, mouse, down)
  local registered = button.registeredClicks or { "LeftButtonUp" }
  for _, kind in ipairs(registered) do
    if kind == (down and "AnyDown" or "AnyUp") or kind == mouse .. (down and "Down" or "Up") then return true end
  end
  return false
end

--- Presses `key` (e.g. "PAD1") through an override binding (SetOverrideBindingClick, priority
--  bindings first): the bound button gets a down click, then an up click (each PreClick, OnClick,
--  PostClick). Returns whether a button handled it.
function M.PressKey(key)
  local override = FindOverride(key)
  if not override then return false end
  local button = _G[override.button]
  local handler = button and button.scripts.OnClick
  if handler then
    local mouse = override.mouse or "LeftButton"
    if DeliversClick(button, mouse, true) then RunClick(button, mouse, true) end
    if DeliversClick(button, mouse, false) then RunClick(button, mouse, false) end
  end
  return handler ~= nil
end

--- Only the press of `key`, held down until wow.ReleaseKey(key): the bound button gets a down
--  click if it registered for one. Returns whether a button is bound.
function M.KeyDown(key)
  local override = FindOverride(key)
  if not override then return false end
  local button = _G[override.button]
  if button and button.scripts.OnClick then
    local mouse = override.mouse or "LeftButton"
    if DeliversClick(button, mouse, true) then RunClick(button, mouse, true) end
  end
  return button ~= nil
end

--- Only the release of `key` (its press went elsewhere, e.g. to Blizzard's binding mode before
--  the override was set): the bound button gets an up click if it registered for one. Returns
--  whether a button is bound.
function M.ReleaseKey(key)
  local override = FindOverride(key)
  if not override then return false end
  local button = _G[override.button]
  if button and button.scripts.OnClick then
    local mouse = override.mouse or "LeftButton"
    if DeliversClick(button, mouse, false) then RunClick(button, mouse, false) end
  end
  return button ~= nil
end

--- Presses LB ("LEFT") or RB ("RIGHT"). An override binding (SetOverrideBindingClick) wins: its
--  button gets a down click, then an up click (each PreClick, OnClick, PostClick). Otherwise the
--  most recently activated binding group that binds the key looks up its button frame by name
--  and gets OnClick("LeftButton", true).
function M.PressBumper(side)
  assert(side == "LEFT" or side == "RIGHT", "PressBumper: LEFT or RIGHT")
  local overrideKey = side == "LEFT" and "PADLSHOULDER" or "PADRSHOULDER"
  if FindOverride(overrideKey) then return M.PressKey(overrideKey) end
  local key = side == "LEFT" and _G.GAMEPAD_SHOULDER_LEFT or _G.GAMEPAD_SHOULDER_RIGHT
  for i = #M.activeBindingGroups, 1, -1 do
    local name = M.activeBindingGroups[i].buttonBindings[key]
    if name then
      local button = _G[name]
      local handler = button and button.scripts.OnClick
      if handler then handler(button, "LeftButton", true) end
      return true
    end
  end
  return false
end

---------------------------------------------------------------------------
-- Auction House fakes (written from the export's behavior, not copied)
---------------------------------------------------------------------------
-- Shown/enabled per BuyDialog state: { BuyNow shown, BuyNow enabled, Cancel shown, Cancel
-- enabled, Okay shown }. PriceConfirmed/PriceUpdated Buy Now also needs enough money.
local BUY_STATES = {
  WaitingForQuote = { true, false, true, false, false },
  PriceConfirmed = { true, true, true, true, false },
  PriceUpdated = { true, true, true, true, false },
  PriceUnavailable = { false, false, false, false, true },
  Purchasing = { true, false, true, false, false },
  Waiting = { true, false, true, false, false },
}

-- AuctionHouseDialogButtonTemplate (Blizzard_AuctionHouseBuyDialog.xml): a UIPanelButtonTemplate, 120 x 22.
local function BuyDialogButton(dialog, key, which, text)
  local button = _G.CreateFrame("Button", nil, dialog, "UIPanelButtonTemplate")
  button:SetSize(120, 22)
  button:Hide()
  button:SetText(text)
  button:SetScript("OnClick", function(self)
    dialog.clicks[#dialog.clicks + 1] = { button = key, secure = M.inSecureClick, inCombat = M.inCombat }
    if which == "BuyNow" then self:GetParent():BuyNow() else self:GetParent():Cancel() end
  end)
  dialog[key .. "Button"] = button
end

-- The fake deliberately omits BuyNow's 2 s timer and OnHide's CancelCommoditiesPurchase/
-- RefreshSearchResults, so the C_AuctionHouse watch records only Sofabound's reads.
--- A fake AuctionHouseFrame.BuyDialog: unnamed, hidden, child of `parent`, with BuyNowButton,
--  CancelButton and OkayButton. See SetState for the button states; records `state`, `clicks`
--  and `purchases`. Set `notEnoughMoney` to leave Buy Now disabled when a price is shown.
--  Frame level 1000, as the dialog template sets it.
function M.MakeBuyDialog(parent)
  local dialog = _G.CreateFrame("Frame", nil, parent)
  dialog:SetFrameLevel(1000)
  dialog:Hide()
  dialog.clicks, dialog.purchases = {}, 0
  BuyDialogButton(dialog, "BuyNow", "BuyNow", _G.AUCTION_HOUSE_DIALOG_BUY_NOW)
  BuyDialogButton(dialog, "Cancel", "Cancel", _G.CANCEL)
  BuyDialogButton(dialog, "Okay", "Cancel", _G.OKAY)
  function dialog:SetState(name)
    self.state = name
    local row = BUY_STATES[name]
    if not row then
      self:Hide()
      return
    end
    local canBuy = row[2]
    if (name == "PriceConfirmed" or name == "PriceUpdated") and self.notEnoughMoney then canBuy = false end
    self.BuyNowButton:SetShown(row[1])
    self.BuyNowButton:SetEnabled(canBuy)
    self.CancelButton:SetShown(row[3])
    self.CancelButton:SetEnabled(row[4])
    self.OkayButton:SetShown(row[5])
    self.OkayButton:SetEnabled(true)
  end
  function dialog:BuyNow()
    self:SetState("Purchasing")
    self.purchases = self.purchases + 1
  end
  function dialog:Cancel() self:Hide() end
  --- Stands in for AuctionHouseFrame:StartCommoditiesPurchase.
  function dialog:StartPurchase()
    local ah = self:GetParent()
    if ah and ah.StartCommoditiesPurchase then return ah:StartCommoditiesPurchase() end
    self:SetState("WaitingForQuote")
    self:Show()
  end
  return dialog
end

-- Modes with a tab; "CommoditiesBuy" (a commodity purchase) has none, so selectedTab stays Buy.
local AH_MODES = { "Buy", "ItemSell", "Auctions" }

--- Installs a fake AuctionHouseFrame (a child of UIParent) with three tabs, SetDisplayMode
--  (a mode change hides BuyDialog) and BuyDialog. Also installs a C_AuctionHouse whose every
--  read is recorded in M.auctionHouseAPIReads (the fake dialog never reads it). A read returns the
--  function in M.auctionHouseFunctions under that key, else a no-op.
function M.MakeAuctionHouse()
  M.auctionHouseAPIReads, M.auctionHouseFunctions = {}, {}
  _G.C_AuctionHouse = setmetatable({}, { __index = function(_, key)
    M.auctionHouseAPIReads[#M.auctionHouseAPIReads + 1] = key
    return M.auctionHouseFunctions[key] or function() end
  end })
  local frame = _G.CreateFrame("Frame", "AuctionHouseFrame", _G.UIParent)
  frame.Tabs = {}
  function frame:SetDisplayMode(mode)
    if self.displayMode == mode then return end
    self.displayMode = mode
    for i, tabMode in ipairs(AH_MODES) do
      if tabMode == mode then self.selectedTab = i end
    end
    self.BuyDialog:Hide()
  end
  function frame:GetDisplayMode() return self.displayMode end
  --- Like AuctionHouseFrameMixin:StartCommoditiesPurchase: CommoditiesBuy mode, then the dialog.
  function frame:StartCommoditiesPurchase()
    self:SetDisplayMode("CommoditiesBuy")
    self.BuyDialog:SetState("WaitingForQuote")
    self.BuyDialog:Show()
  end
  for i, mode in ipairs(AH_MODES) do
    local tab = _G.CreateFrame("Button", nil, frame)
    tab.displayMode = mode
    tab:SetScript("OnClick", function(self) frame:SetDisplayMode(self.displayMode) end)
    frame.Tabs[i] = tab
  end
  frame.BuyDialog = M.MakeBuyDialog(frame)
  frame:SetScript("OnShow", function(self) self:SetDisplayMode("Buy") end)
  frame:SetDisplayMode("Buy")
  return frame
end

---------------------------------------------------------------------------
-- The AH search bar (spec 028; opt-in through M.MakeSearchBar(ah)). Written from the export, not copied:
--   * Blizzard_AuctionHouseFrame.xml:72-76: AuctionHouseFrame.SearchBar (AuctionHouseSearchBarTemplate),
--     hidden in XML, TOPRIGHT x=-12 y=-29. Blizzard_AuctionHouseFrame.lua:485-510 and SetDisplayMode
--     (:541-575): shown only in the Buy, WoWTokenBuy, CommoditiesBuy and ItemBuy display modes, hidden in
--     the sell and Auctions modes.
--   * Blizzard_AuctionHouseSearchBar.xml: the bar is 618 x 40 with FavoritesSearchButton (a Button, LEFT
--     of the bar; 32 x 32 from Blizzard_SharedXML/Shared/Button/IconButtonTemplate.xml), SearchBox (an
--     EditBox, 241 x 22, autoFocus false, LEFT on Favorites' RIGHT +9), SearchButton (a Button, 132 x 22,
--     RIGHT on the bar's RIGHT) and FilterButton (a DropdownButton, modelled as a Button, RIGHT on
--     SearchButton's LEFT -10; 135 x 18 from Blizzard_Menu/Mainline/MenuTemplates.xml:66-67, then
--     SetWidth(93) in the bar's OnLoad, Blizzard_AuctionHouseSearchBar.lua:139) with ClearFiltersButton
--     (23 x 23, CENTER on the Filter button's TOPRIGHT x=-3).
--   * The Filter button's menu opens on mouse down (Blizzard_Menu/DropdownButton.lua); the fake gives it
--     recorders for OpenMenu, SetMenuOpen, MouseDown and MouseUp, and every frame a Click recorder, so
--     tests can show none is ever called. SetFocus on the box is logged too. All in M.ahSearchCalls, in
--     order with the smart-navigation target calls.
---------------------------------------------------------------------------
function M.MakeSearchBar(ah)
  -- Modes that show the bar (AuctionHouseFrameDisplayMode, Blizzard_AuctionHouseFrame.lua:485-510).
  local SEARCH_BAR_MODES = { Buy = true, WoWTokenBuy = true, CommoditiesBuy = true, ItemBuy = true }
  assert(type(ah) == "table" and ah.SetDisplayMode, "MakeSearchBar: call MakeAuctionHouse first")
  -- Logs `method` on `frame` in M.ahSearchCalls. (Nested: the file is at Lua's 200-local limit.)
  local function Log(frame, method)
    M.ahSearchCalls[#M.ahSearchCalls + 1] = { method = method, frame = frame, inCombat = M.inCombat }
  end
  local function Recorder(frame, method, after)
    frame[method] = function(self, ...)
      Log(self, method)
      if after then return after(self, ...) end
    end
  end
  local function Child(frameType, bar, key, w, h)
    local frame = _G.CreateFrame(frameType, nil, bar)
    frame:SetSize(w, h)
    bar[key] = frame
    if frameType == "Button" then Recorder(frame, "Click", Button.Click) else Recorder(frame, "Click") end
    return frame
  end
  local bar = _G.CreateFrame("Frame", nil, ah)
  bar:Hide()
  bar:SetSize(618, 40)
  bar:SetPoint("TOPRIGHT", ah, "TOPRIGHT", -12, -29)
  local favorites = Child("Button", bar, "FavoritesSearchButton", 32, 32)
  favorites:SetPoint("LEFT", bar, "LEFT", 0, 0)
  local box = Child("EditBox", bar, "SearchBox", 241, 22)
  box:SetFontObject("GameFontHighlightSmall")
  box:SetAutoFocus(false)
  box:SetPoint("LEFT", favorites, "RIGHT", 9, 0)
  Recorder(box, "SetFocus", EditBox.SetFocus)
  local search = Child("Button", bar, "SearchButton", 132, 22)
  search:SetPoint("RIGHT", bar, "RIGHT", 0, 0)
  local filter = Child("Button", bar, "FilterButton", 93, 18)
  filter:SetPoint("RIGHT", search, "LEFT", -10, 0)
  for _, method in ipairs({ "OpenMenu", "SetMenuOpen", "MouseDown", "MouseUp" }) do Recorder(filter, method) end
  local clear = Child("Button", filter, "ClearFiltersButton", 23, 23)
  clear:SetPoint("CENTER", filter, "TOPRIGHT", -3, 0)
  ah.SearchBar = bar
  local setMode = ah.SetDisplayMode
  function ah:SetDisplayMode(mode)
    setMode(self, mode)
    bar:SetShown(SEARCH_BAR_MODES[self.displayMode] == true)
  end
  bar:SetShown(SEARCH_BAR_MODES[ah.displayMode] == true)
  return bar
end

--- Shows or hides the search bar directly (as the Buy tab vs the Sell or Auctions tab would).
function M.SetSearchBarShown(ah, shown)
  ah.SearchBar:SetShown(shown and true or false)
end

---------------------------------------------------------------------------
-- Flight map (spec 039; opt-in through M.MakeTaxiMap(points)). Written from the export, not copied:
--   * Blizzard_UIPanels_Game/Shared/TaxiFrame.xml:25-48: TaxiFrame (590 x 608, hidden, child of UIParent,
--     takes the mouse) with its child TaxiRouteMap. Its OnHide calls CloseTaxiMap (not modeled; M.CloseTaxiMap
--     fires the event itself).
--   * TaxiFrame.xml:4-23: TaxiButton<n> (16 x 16, hidden by the template, child of TaxiRouteMap): OnClick calls
--     TakeTaxiNode(GetID()), OnEnter reaches GetNumRoutes (TaxiFrame.lua:135-143).
--   * TaxiFrame.lua:44-126: buttons are made on demand and kept, one per node with ID = index; NONE and DISTANT
--     ones are hidden, and so are leftovers from a longer list.
--   * TaxiFrame.lua:129-132 and Blizzard_Game/Mainline/EventImplementation.lua:735-737: TAXIMAP_CLOSED hides
--     it, TAXIMAP_OPENED(Enum.UIMapSystem.Taxi = 1) shows it. Whether an addon's listener runs before or after
--     Blizzard's isn't known, so M.OpenTaxiMap can do either.
-- TaxiNodeCost reads 0 for 2 or more hops until GetNumRoutes(n) was called since the map opened (seen in
-- game, docs/client-facts.md). A point is { name, type = "REACHABLE"|"CURRENT"|..., cost, hops }; its place
-- in the list is its index. M.taxiCalls logs the route and cost reads, M.takenTaxiNodes every TakeTaxiNode
-- and M.taxiClicks every click on a point.
---------------------------------------------------------------------------
function M.MakeTaxiMap(points)
  local primed, buttons = {}, {}
  M.taxiCalls, M.takenTaxiNodes, M.taxiClicks = {}, {}, {}
  local frame = _G.CreateFrame("Frame", "TaxiFrame", _G.UIParent)
  frame:Hide()
  frame:SetSize(590, 608)
  frame:SetPoint("TOPLEFT", _G.UIParent, "TOPLEFT", 0, -104)
  frame:EnableMouse(true)
  local routeMap = _G.CreateFrame("Frame", "TaxiRouteMap", frame)
  routeMap:SetAllPoints(frame)

  local function Log(method, index)
    M.taxiCalls[#M.taxiCalls + 1] = { method = method, index = index }
  end
  _G.NumTaxiNodes = function() return #M.taxiPoints end
  _G.TaxiNodeGetType = function(index) return M.taxiPoints[index] and M.taxiPoints[index].type or "NONE" end
  _G.TaxiNodeName = function(index) return M.taxiPoints[index] and M.taxiPoints[index].name end
  _G.GetNumRoutes = function(index)
    Log("GetNumRoutes", index)
    primed[index] = true
    return M.taxiPoints[index] and M.taxiPoints[index].hops or 0
  end
  _G.TaxiNodeCost = function(index)
    Log("TaxiNodeCost", index)
    local point = M.taxiPoints[index]
    if not point or ((point.hops or 1) >= 2 and not primed[index]) then return 0 end
    return point.cost or 0
  end
  _G.TakeTaxiNode = function(index) M.takenTaxiNodes[#M.takenTaxiNodes + 1] = index end

  --- Replaces the points, redrawing the buttons as TaxiFrame_OnShow does.
  function M.SetTaxiPoints(newPoints)
    M.taxiPoints = newPoints
    for k in pairs(primed) do primed[k] = nil end
    for index = #buttons + 1, #newPoints do
      local button = _G.CreateFrame("Button", "TaxiButton" .. index, routeMap)
      button:SetSize(16, 16)
      button:SetID(index)
      button:SetScript("OnClick", function(self)
        M.taxiClicks[#M.taxiClicks + 1] = self:GetID()
        _G.TakeTaxiNode(self:GetID())
      end)
      button:SetScript("OnEnter", function(self) _G.GetNumRoutes(self:GetID()) end)
      buttons[index] = button
    end
    for index, button in ipairs(buttons) do
      local kind = newPoints[index] and newPoints[index].type or "NONE"
      button:SetShown(kind ~= "NONE" and kind ~= "DISTANT")
    end
  end

  --- TAXIMAP_OPENED with the frame shown before it, or after it when `eventFirst`.
  function M.OpenTaxiMap(eventFirst)
    for k in pairs(primed) do primed[k] = nil end
    if eventFirst then M.FireEvent("TAXIMAP_OPENED", 1) end
    frame:Show()
    if not eventFirst then M.FireEvent("TAXIMAP_OPENED", 1) end
  end

  function M.CloseTaxiMap()
    M.FireEvent("TAXIMAP_CLOSED")
    frame:Hide()
  end

  M.SetTaxiPoints(points)
  return frame
end

---------------------------------------------------------------------------
-- Commodity buy panel (spec 020; opt-in through M.MakeCommoditiesBuyFrame(ah))
-- Written from the export's behaviour, not copied. Paths are under Blizzard_AuctionHouseUI/Shared/:
--   BuyFrame = Blizzard_AuctionHouseCommoditiesBuyFrame.lua/.xml, Shared = Blizzard_AuctionHouseSharedTemplates,
--   Sell = Blizzard_AuctionHouseSellFrame.lua, List = Blizzard_AuctionHouseCommoditiesList.lua.
-- The fake never reads C_AuctionHouse itself (Blizzard's SetQuantitySelected does, BuyFrame.lua:106-107),
-- so M.auctionHouseAPIReads still records only Sofabound's reads. Supply and price come from fields
-- the helpers set (panel.searchResults, panel.supply, panel.unitPrice, panel.money).
---------------------------------------------------------------------------
-- AuctionHouseFrameMixin:GenerateCallbackEvents (Blizzard_AuctionHouseFrame.lua:303-308) stores each
-- event under its own name (CallbackRegistry.lua:281).
local QUANTITY_EVENT = "CommoditiesQuantitySelectionChanged"
local MAX_QUANTITY_LETTERS = 8 -- AuctionHouseQuantityInputEditBoxTemplate letters="8" (Shared.xml:89)

--- The part of CallbackRegistryMixin the panel uses (AuctionHouseFrameMixin inherits it,
--  Blizzard_AuctionHouseFrame.lua:301): RegisterCallback(event, fn, owner) keeps one callback per
--  owner, TriggerEvent calls fn(owner, ...), UnregisterCallback(event, owner) drops it.
local function AddCallbackRegistry(ah)
  if ah.TriggerEvent then return end
  ah.Event = { [QUANTITY_EVENT] = QUANTITY_EVENT }
  ah.callbackRegistry = {}
  function ah:RegisterCallback(event, fn, owner)
    assert(type(fn) == "function", "RegisterCallback: callback must be a function")
    assert(owner ~= nil, "RegisterCallback: owner is required")
    local list = self.callbackRegistry[event] or {}
    self.callbackRegistry[event] = list
    list[owner] = fn
  end
  function ah:UnregisterCallback(event, owner)
    local list = self.callbackRegistry[event]
    if list then list[owner] = nil end
  end
  function ah:TriggerEvent(event, ...)
    local calls = {}
    for owner, fn in pairs(self.callbackRegistry[event] or {}) do calls[#calls + 1] = { owner, fn } end
    for _, call in ipairs(calls) do call[2](call[1], ...) end
  end
end

--- The quantity EditBox (AuctionHouseQuantityInputEditBoxTemplate, Shared.xml:89: numeric, 8 letters,
--  autoFocus false, OnTextChanged wired; AuctionHouseQuantityInputBoxMixin, Shared.lua:591-617):
--  - GetNumber/SetNumber as the client's numeric box (empty text reads 0);
--  - text set from code fires OnTextChanged(self, false) when the text changes (typing fires it with
--    true, see M.TypeCommodityQuantity). Only this box does so; the shared EditBox fake doesn't;
--  - OnTextChanged clears a 0 to "" and calls the input-changed callback only for user input
--    (Shared.lua:605-613); Reset sets 1 (Shared.lua:615-617).
local function NewQuantityBox(parent)
  local box = _G.CreateFrame("EditBox", nil, parent)
  box:SetAutoFocus(false)
  box:SetFontObject("PriceFont") -- AuctionHouseQuantityInputBoxMixin:OnLoad
  box:SetMaxLetters(MAX_QUANTITY_LETTERS)
  box.numeric = true
  function box:SetText(text)
    local old = self.text
    EditBox.SetText(self, text)
    local handler = self.scripts.OnTextChanged
    if self.text ~= old and handler then handler(self, false) end
  end
  function box:GetNumber() return tonumber(self.text) or 0 end
  function box:SetNumber(n) self:SetText(tostring(n)) end
  function box:SetInputChangedCallback(callback) self.inputChangedCallback = callback end
  function box:GetInputChangedCallback() return self.inputChangedCallback end
  function box:Reset() self:SetNumber(1) end
  box:SetScript("OnTextChanged", function(self, userInput)
    if self:GetNumber() == 0 then self:SetText("") end
    if userInput and self.inputChangedCallback then self.inputChangedCallback() end
  end)
  return box
end

--- AuctionHouseAlignedQuantityInputFrameMixin (Sell.lua:60-80): the frame forwards to its InputBox.
local function NewQuantityInput(parent)
  local input = _G.CreateFrame("Frame", nil, parent)
  input.InputBox = NewQuantityBox(input)
  input.MaxButton = _G.CreateFrame("Button", nil, input)
  input.MaxButton:Hide() -- the buy display hides it (BuyFrame.lua:25)
  function input:GetQuantity() return self.InputBox:GetNumber() end
  function input:SetQuantity(quantity) self.InputBox:SetNumber(quantity) end
  function input:SetInputChangedCallback(callback) self.InputBox:SetInputChangedCallback(callback) end
  function input:Reset() self.InputBox:Reset() end
  return input
end

--- An AuctionHouseAlignedPriceDisplayTemplate stand-in: SetAmount/GetAmount (copper).
local function NewPriceDisplay(parent)
  local display = _G.CreateFrame("Frame", nil, parent)
  display.amount = 0
  function display:SetAmount(amount) self.amount = amount end
  function display:GetAmount() return self.amount end
  return display
end

--- The display's Buy button (BuyFrame.xml:61-70, UIPanelButtonTemplate + ButtonWithDisableTooltipTemplate):
--  SetDisableTooltip(title) disables it when a title is given (UIPanelTemplatesShared.lua:324-328).
--  OnClick starts the purchase as BuyFrame.lua:12-15, 132-142 do: AuctionHouseFrame's purchase start
--  with item, quantity, unit and total price (recorded in panel.purchaseStarts).
local function NewBuyButton(display, panel, ah)
  local button = _G.CreateFrame("Button", nil, display)
  button:SetSize(196, 22)
  button:SetText(_G.AUCTION_HOUSE_BUY_BUTTON or "Buy") -- the XML text global (BuyFrame.xml:61)
  function button:SetDisableTooltip(title) self.disableTooltipTitle = title; self:SetEnabled(title == nil) end
  button:SetScript("OnClick", function()
    local itemID = display:GetItemID()
    if not itemID then return end
    panel.purchaseStarts[#panel.purchaseStarts + 1] = {
      itemID = itemID, quantity = display.QuantityInput:GetQuantity(),
      unitPrice = display.UnitPrice:GetAmount(), totalPrice = display.TotalPrice:GetAmount(),
      secure = M.inSecureClick,
    }
    ah:StartCommoditiesPurchase()
  end)
  return button
end

--- AuctionHouseCommoditiesBuyDisplayMixin:SetQuantitySelected (BuyFrame.lua:103-126) with a flat
--  unit price: with results loaded the amount is capped at the supply (0 supply sets 0 and no price);
--  the box is rewritten only when the requested amount changed; before results load the price is 0.
local function SetQuantitySelected(display, panel, quantity)
  local totalQuantity, totalPrice = 1, 0
  if panel.searchResults and display.resultsLoaded then
    totalQuantity = math.min(quantity, panel.supply)
    totalPrice = totalQuantity * panel.unitPrice
    if totalQuantity <= 0 then
      display.oldQuantitySelected = 0
      display.QuantityInput:SetQuantity(0)
      display:SetPrice(0, 0)
      return
    end
  end
  if display.oldQuantitySelected ~= quantity then
    display.QuantityInput:SetQuantity(display.resultsLoaded and totalQuantity or quantity)
    display.oldQuantitySelected = quantity
  end
  display:SetPrice(math.ceil(totalPrice / totalQuantity), totalPrice) -- SanitizeAuctionHousePrice rounds up
end

--- BuyDisplay (AuctionHouseCommoditiesBuyDisplayTemplate, BuyFrame.xml:4-78; mixin BuyFrame.lua:18-146).
local function NewBuyDisplay(panel, ah)
  local display = _G.CreateFrame("Frame", nil, panel)
  display.resultsLoaded = false
  display.ItemDisplay = _G.CreateFrame("Button", nil, display)
  function display.ItemDisplay:SetItem(itemID) self.itemID = itemID end
  function display.ItemDisplay:GetItemID() return self.itemID end
  display.QuantityInput = NewQuantityInput(display)
  display.UnitPrice = NewPriceDisplay(display)
  display.TotalPrice = NewPriceDisplay(display)
  display.BuyButton = NewBuyButton(display, panel, ah)
  function display.GetAuctionHouseFrame() return ah end
  function display:GetItemID() return self.ItemDisplay:GetItemID() end
  function display:GetQuantitySelected() return self.QuantityInput:GetQuantity() end
  function display:UpdateBuyButton() -- BuyFrame.lua:54-62
    if self.TotalPrice:GetAmount() > panel.money then
      self.BuyButton:SetDisableTooltip("Not enough money")
    elseif self.QuantityInput:GetQuantity() <= 0 then
      self.BuyButton:SetDisableTooltip("None available")
    else
      self.BuyButton:SetDisableTooltip(nil)
    end
  end
  function display:SetPrice(unitPrice, totalPrice) -- BuyFrame.lua:76-81
    self.UnitPrice:SetAmount(unitPrice)
    self.TotalPrice:SetAmount(totalPrice)
    self:UpdateBuyButton()
  end
  function display:SetQuantitySelected(quantity) SetQuantitySelected(self, panel, quantity) end
  function display:SetItemIDAndPrice(itemID, minPrice) -- BuyFrame.lua:64-74
    self.ItemDisplay:SetItem(itemID)
    self:SetQuantitySelected(itemID and 1 or 0)
    self:SetPrice(itemID and minPrice or 0, itemID and minPrice or 0)
  end
  function display:OnQuantitySelectionChanged(quantity) self:SetQuantitySelected(quantity) end -- :49-52
  -- OnLoad (BuyFrame.lua:29-33): the input callback announces the box's quantity on the AH frame.
  display.QuantityInput:SetInputChangedCallback(function()
    ah:TriggerEvent(QUANTITY_EVENT, display.QuantityInput:GetQuantity())
  end)
  display:SetScript("OnShow", function(self) -- BuyFrame.lua:38-47
    self:RegisterEvent("COMMODITY_PURCHASE_SUCCEEDED")
    self:RegisterEvent("COMMODITY_SEARCH_RESULTS_RECEIVED")
    self.resultsLoaded = false
    ah:RegisterCallback(QUANTITY_EVENT, self.OnQuantitySelectionChanged, self)
  end)
  display:SetScript("OnHide", function(self) -- BuyFrame.lua:87-92
    self:UnregisterEvent("COMMODITY_PURCHASE_SUCCEEDED")
    self:UnregisterEvent("COMMODITY_SEARCH_RESULTS_RECEIVED")
    ah:UnregisterCallback(QUANTITY_EVENT, self)
  end)
  display:SetScript("OnEvent", function(self, event) -- BuyFrame.lua:94-101
    if event == "COMMODITY_PURCHASE_SUCCEEDED" then
      self.QuantityInput:SetQuantity(1)
      ah:TriggerEvent(QUANTITY_EVENT, self.QuantityInput:GetQuantity())
    elseif event == "COMMODITY_SEARCH_RESULTS_RECEIVED" then
      self.resultsLoaded = true
    end
  end)
  return display
end

--- The commodities list beside the display: only its selected quantity, which follows the AH frame's
--  quantity event while shown (List.lua:206-220).
local function NewItemList(panel, ah)
  local list = _G.CreateFrame("Frame", nil, panel)
  function list:OnCommoditiesQuantitySelectionChanged(quantity) self.quantitySelected = quantity end
  list:SetScript("OnShow", function(self)
    ah:RegisterCallback(QUANTITY_EVENT, self.OnCommoditiesQuantitySelectionChanged, self)
  end)
  list:SetScript("OnHide", function(self) ah:UnregisterCallback(QUANTITY_EVENT, self) end)
  return list
end

--- The C_AuctionHouse answers the panel's state gives (AuctionHouseDocumentation.lua): MakeItemKey(itemID,
--  itemLevel, itemSuffix, battlePetSpeciesID) -> ItemKey table (defaults 0); HasSearchResults(itemKey) ->
--  bool; GetCommoditySearchResultsQuantity(itemID) -> number (never nil; 0 without results here).
local function InstallCommodityAPI(panel)
  local functions = M.auctionHouseFunctions
  functions.MakeItemKey = function(itemID, itemLevel, itemSuffix, speciesID)
    return { itemID = itemID, itemLevel = itemLevel or 0, itemSuffix = itemSuffix or 0,
      battlePetSpeciesID = speciesID or 0 }
  end
  functions.HasSearchResults = function(itemKey)
    return type(itemKey) == "table" and panel.searchResults == true and itemKey.itemID == panel:GetItemID()
  end
  functions.GetCommoditySearchResultsQuantity = function(itemID)
    if panel.searchResults and itemID == panel:GetItemID() then return panel.supply end
    return 0
  end
end

--- Adds ah.CommoditiesBuyFrame (Blizzard_AuctionHouseFrame.xml:99, hidden) to a fake from
--  M.MakeAuctionHouse(): BackButton-less, with BuyDisplay and ItemList. It shows only in the
--  "CommoditiesBuy" display mode (Blizzard_AuctionHouseFrame.lua:498-502). The AH frame gets the
--  callback registry the panel uses. Panel fields for tests: searchResults, supply, unitPrice, money
--  (default 10^9 copper), purchaseStarts.
function M.MakeCommoditiesBuyFrame(ah)
  assert(type(ah) == "table" and ah.SetDisplayMode, "MakeCommoditiesBuyFrame: call MakeAuctionHouse first")
  AddCallbackRegistry(ah)
  local panel = _G.CreateFrame("Frame", nil, ah)
  panel.shown = false
  panel.searchResults, panel.supply, panel.unitPrice, panel.money = false, 0, 0, 1000000000
  panel.purchaseStarts = {}
  panel.BuyDisplay = NewBuyDisplay(panel, ah)
  panel.ItemList = NewItemList(panel, ah)
  function panel.GetAuctionHouseFrame() return ah end
  function panel:GetItemID() return self.BuyDisplay:GetItemID() end
  function panel:SetItemIDAndPrice(itemID, price) -- BuyFrame.lua:169-172 (the list's item isn't faked)
    self.BuyDisplay:SetItemIDAndPrice(itemID, price)
  end
  ah.CommoditiesBuyFrame = panel
  local setMode = ah.SetDisplayMode
  function ah:SetDisplayMode(mode)
    setMode(self, mode)
    panel:SetShown(mode == "CommoditiesBuy")
  end
  InstallCommodityAPI(panel)
  return panel
end

--- Like AuctionHouseFrameMixin:SelectBrowseResult for a commodity (Blizzard_AuctionHouseFrame.lua:685-690):
--  the panel gets the item and minimum price, then the AH switches to CommoditiesBuy mode (showing
--  the panel resets resultsLoaded). A different item drops the previous item's search results.
function M.SelectCommodity(ah, itemID, minPrice)
  local panel = ah.CommoditiesBuyFrame
  if panel:GetItemID() ~= itemID then panel.searchResults = false end
  panel:SetItemIDAndPrice(itemID, minPrice or 0)
  ah:SetDisplayMode("CommoditiesBuy")
end

--- The player types `n` into the quantity box: the text changes and OnTextChanged runs with
--  userInput = true, as the client does for typing.
function M.TypeCommodityQuantity(ah, n)
  local box = ah.CommoditiesBuyFrame.BuyDisplay.QuantityInput.InputBox
  box.text = tostring(n)
  box.scripts.OnTextChanged(box, true)
end

--- The search results for the panel's item exist, with `supply` units at `unitPrice` copper each.
--  No event fires; see M.FireCommodityResults.
function M.SetCommoditySupply(ah, supply, unitPrice)
  local panel = ah.CommoditiesBuyFrame
  panel.searchResults, panel.supply = true, supply
  if unitPrice then panel.unitPrice = unitPrice end
end

--- Fires COMMODITY_SEARCH_RESULTS_RECEIVED (kind "received", no payload) or
--  COMMODITY_SEARCH_RESULTS_UPDATED (kind "updated", payload itemID) (AuctionHouseDocumentation.lua).
function M.FireCommodityResults(ah, kind)
  if kind == "updated" then
    M.FireEvent("COMMODITY_SEARCH_RESULTS_UPDATED", ah.CommoditiesBuyFrame:GetItemID())
  else
    M.FireEvent("COMMODITY_SEARCH_RESULTS_RECEIVED")
  end
end

---------------------------------------------------------------------------
-- The gear buy panel (spec 034 T4; opt-in through M.MakeItemBuyFrame(ah)). Written from the export's
-- behaviour, not copied. Paths are under Blizzard_AuctionHouseUI/Shared/:
--   * Frame.xml:107 (hidden) and Frame.lua:504-508, 541-575: ah.ItemBuyFrame shows only in "ItemBuy" mode.
--   * ItemBuyFrame.xml:34-43: BuyoutFrame (AuctionHouseBuyoutFrameTemplate) and BidFrame; their BuyoutButton
--     and BidButton (SharedTemplates.xml:135-161, UIPanelButtonTemplate + ButtonWithDisableTooltipTemplate,
--     texts AUCTION_HOUSE_BUYOUT_BUTTON / AUCTION_HOUSE_BID_BUTTON). SetDisableTooltip(title) disables the
--     button whenever a title is given (Blizzard_UIPanelTemplates/Shared/UIPanelTemplatesShared.lua:324-328).
--   * Util.lua:105-170 (AuctionHouseBuySystemMixin): SetAuction stores auctionID and sets both prices;
--     ResetPrice sets them to 0 but keeps auctionID. ItemBuyFrame.lua: OnLoad resets the price, a selection of
--     nil resets it (OnAuctionSelected), OnHide calls SetAuction(nil) (auctionID cleared).
--   * SharedTemplates.lua:703-717: Buyout is disabled for the player's own auction, a price above the player's
--     money, or no price; :673-688: Bid likewise (a high bid or no minimum bid, too little money, own auction).
-- The player's money is frame.money (default 10^9 copper) instead of GetMoney(). A Buyout or Bid click is
-- recorded in frame.buyoutClicks / frame.bidClicks ({ secure, inCombat, auctionID }); with an auction it is
-- also recorded in frame.buyouts / frame.bids. Neither starts a purchase or opens a popup here.
---------------------------------------------------------------------------
do
  local function DisableTooltipButton(parent, text)
    local button = _G.CreateFrame("Button", nil, parent)
    button:SetSize(110, 22)
    button:SetText(text)
    function button:SetDisableTooltip(title) self.disableTooltipTitle = title; self:SetEnabled(title == nil) end
    return button
  end

  local function RecordClick(frame, clicks, done)
    frame[clicks][#frame[clicks] + 1] = { secure = M.inSecureClick, inCombat = M.inCombat, auctionID = frame.auctionID }
    if frame.auctionID ~= nil then frame[done][#frame[done] + 1] = frame.auctionID end
  end

  --- Adds ah.ItemBuyFrame to a fake from M.MakeAuctionHouse(). Methods as Blizzard's: SetAuction(auctionID,
  --  minBid, buyout, isOwnerItem, isPlayerHighBid), ResetPrice(), OnAuctionSelected(data) with data =
  --  { auctionID, minBid, buyoutAmount, isOwned } or nil, HasAuctionSelected().
  function M.MakeItemBuyFrame(ah)
    assert(type(ah) == "table" and ah.SetDisplayMode, "MakeItemBuyFrame: call MakeAuctionHouse first")
    local frame = _G.CreateFrame("Frame", nil, ah)
    frame:Hide()
    frame.money = 1000000000
    frame.buyoutClicks, frame.bidClicks, frame.buyouts, frame.bids = {}, {}, {}, {}
    frame.BuyoutFrame = _G.CreateFrame("Frame", nil, frame)
    frame.BidFrame = _G.CreateFrame("Frame", nil, frame)
    local buyout = DisableTooltipButton(frame.BuyoutFrame, _G.AUCTION_HOUSE_BUYOUT_BUTTON or "Buyout")
    local bid = DisableTooltipButton(frame.BidFrame, _G.AUCTION_HOUSE_BID_BUTTON or "Bid")
    frame.BuyoutFrame.BuyoutButton, frame.BidFrame.BidButton = buyout, bid
    buyout:SetScript("OnClick", function() RecordClick(frame, "buyoutClicks", "buyouts") end)
    bid:SetScript("OnClick", function() RecordClick(frame, "bidClicks", "bids") end)
    function frame:SetAuction(auctionID, minBid, buyoutPrice, isOwnerItem, isPlayerHighBid)
      self.auctionID, self.selected = auctionID, auctionID ~= nil
      minBid, buyoutPrice = minBid or 0, buyoutPrice or 0
      self.minBid, self.buyoutPrice = minBid, buyoutPrice
      if isOwnerItem then
        buyout:SetDisableTooltip("own")
      elseif buyoutPrice > self.money then
        buyout:SetDisableTooltip("money")
      elseif buyoutPrice <= 0 then
        buyout:SetDisableTooltip("")
      else
        buyout:SetDisableTooltip(nil)
      end
      if isPlayerHighBid or minBid == 0 then
        bid:SetDisableTooltip("")
      elseif minBid > self.money then
        bid:SetDisableTooltip("money")
      elseif isOwnerItem then
        bid:SetDisableTooltip("own")
      else
        bid:SetDisableTooltip(nil)
      end
    end
    function frame:ResetPrice()
      local id = self.auctionID
      self:SetAuction(nil, 0, 0)
      self.auctionID = id
    end
    function frame:OnAuctionSelected(data)
      if data == nil then
        self.selected = false
        self:ResetPrice()
      else
        self:SetAuction(data.auctionID, data.minBid, data.buyoutAmount, data.isOwned)
      end
    end
    function frame:HasAuctionSelected() return self.selected == true end
    frame:SetScript("OnHide", function(self) self.selected = false; self:SetAuction(nil) end)
    frame:ResetPrice()
    ah.ItemBuyFrame = frame
    local setMode = ah.SetDisplayMode
    function ah:SetDisplayMode(mode)
      setMode(self, mode)
      frame:SetShown(self.displayMode == "ItemBuy")
    end
    return frame
  end
end

---------------------------------------------------------------------------
-- Sell panels (spec 027 T3; opt-in through M.MakeSellFrames(ah))
-- Written from the export's behaviour, not copied. Paths are under Blizzard_AuctionHouseUI/:
--   Sell = Shared/Blizzard_AuctionHouseSellFrame.lua/.xml,
--   CommSell = Shared/Blizzard_AuctionHouseCommoditiesSellFrame.lua,
--   ItemSell = Shared/Blizzard_AuctionHouseItemSellFrame.lua, Frame = Shared/Blizzard_AuctionHouseFrame.lua/.xml,
--   Multisell = Mainline/Blizzard_AuctionHouseMultisell.xml; and Blizzard_StaticPopup/StaticPopup.lua.
-- The fake panels never read C_AuctionHouse through the recorded table: their maximum (Blizzard's
-- GetMaxQuantity, Sell.lua:369-372, reads GetAvailablePostCount) calls the answer stored in
-- M.auctionHouseFunctions.GetAvailablePostCount directly, so M.auctionHouseAPIReads still records only
-- Sofabound's reads. Simplified: the deposit is a flat panel.depositPerUnit per unit (Blizzard asks
-- C_AuctionHouse.Calculate*Deposit, CommSell.lua:78-88, ItemSell.lua:426-436), the default price is
-- panel.defaultPrice, and the throttle, price selection, lists, help tip, bid price and item checks
-- (IsSellItemValid, commodity status) aren't modeled. Not modeled either: ItemSell's OnHide cancelling
-- a running multisell (ItemSell.lua:73-80, a C_AuctionHouse call).
---------------------------------------------------------------------------
-- In a do block: the file is near Lua's 200-locals limit for the main chunk.
do
-- Blizzard_AuctionHouseFrame.lua:131-137.
local AH_STATIC_POPUPS = {
  "BUYOUT_AUCTION", "BID_AUCTION", "CANCEL_AUCTION", "AUCTION_HOUSE_POST_WARNING", "AUCTION_HOUSE_POST_ERROR",
}
-- Which display mode shows which sell panel (Frame.lua:510-518).
local SELL_MODES = { CommoditiesSellFrame = "CommoditiesSell", ItemSellFrame = "ItemSell" }

--- An ItemLocation stand-in for `count` of item `itemID` in the bags: IsValid() is true; `stackCount`
--  (C_Item.GetStackCount's answer for the stack put on the panel) defaults to `count`. The default
--  GetAvailablePostCount answers `count`; tests change it with M.SetSellCount or replace the answer.
--  Spec 029, for the fake SetPostItem (M.MakeSellPlacement): optional `opts` = { kind = "commodity" |
--  "item" (default) | "token", status = "unknown" (no item data yet), sellable = false (what Blizzard's
--  own sellability check would say), valid = false (IsValid() false) }, kept as fields.
function M.NewItemLocation(itemID, count, stackCount, opts)
  opts = opts or {}
  local item = { itemID = itemID, count = count, stackCount = stackCount or count, kind = opts.kind or "item",
    status = opts.status, sellable = opts.sellable, valid = opts.valid }
  function item.IsValid() return item.valid ~= false end
  return item
end

--- C_AuctionHouse.GetAvailablePostCount(item) (AuctionHouseDocumentation.lua:162-175: an ItemLocation
--  argument, a non-nilable number back): the item's `count`.
local function AvailablePostCount(item)
  assert(type(item) == "table" and item.IsValid, "GetAvailablePostCount: item must be an ItemLocation")
  return item.count
end

--- AuctionHouseSellFrameMixin:GetMaxQuantity (Sell.lua:369-372): the post count for the item, or 1
--  without one. An answer that isn't a plain number (a test's nil, secret or raising answer) counts
--  as 1 here: Blizzard's own code would error on it, which the fake doesn't model.
local function MaxQuantity(panel)
  local item = panel:GetItem()
  if not item then return 1 end
  local ok, n = pcall(M.auctionHouseFunctions.GetAvailablePostCount or AvailablePostCount, item)
  local secret = _G.issecretvalue and _G.issecretvalue(n)
  if ok and not secret and type(n) == "number" then return n end
  return 1
end

--- A Button that records its clicks in panel[list] ({ secure, inCombat }) and then runs `after`.
local function RecordingButton(parent, panel, list, after)
  local button = _G.CreateFrame("Button", nil, parent)
  panel[list] = {}
  button:SetScript("OnClick", function()
    panel[list][#panel[list] + 1] = { secure = M.inSecureClick, inCombat = M.inCombat }
    if after then after() end
  end)
  return button
end

--- AuctionHouseSellFrameMixin's post state (Sell.lua:307-321, 471-490, 494-505): deposit, total, the
--  Post button (CanPostItem: an item, the money for the deposit, a quantity of at least 1, and on the
--  commodity panel a unit price) and the Max button (enabled below the maximum).
local function UpdatePostState(panel)
  local quantity = panel.QuantityInput:GetQuantity()
  local item = panel:GetItem()
  local deposit = item and quantity * panel.depositPerUnit or 0
  panel.Deposit:SetAmount(deposit)
  panel.TotalPrice:SetAmount(quantity * panel.PriceInput:GetAmount())
  local canPost = item ~= nil and item:IsValid() and panel.money >= deposit and quantity >= 1
  if canPost and panel.isCommodity and panel.PriceInput:GetAmount() == 0 then canPost = false end
  panel.PostButton:SetEnabled(canPost)
  panel.QuantityInput.MaxButton:SetEnabled(quantity < MaxQuantity(panel))
end

--- AuctionHouseSellFrameMixin:SetItem (Sell.lua:374-406) with the commodity panel's extra step
--  (CommSell.lua:159-182: the box gets the stack's count, then only the total updates) and the item
--  panel's early return while a multisell runs (ItemSell.lua:346-349).
local function SetSellItem(panel, item)
  if not panel.isCommodity and panel.multisellInProgress then return end
  panel.itemLocation = item
  panel.ItemDisplay.itemLocation = item
  panel.QuantityInput:Reset()
  panel.PriceInput:SetAmount(item and panel.defaultPrice or 0)
  UpdatePostState(panel)
  panel.QuantityInput:SetShown(MaxQuantity(panel) > 1)
  if panel.isCommodity and item then
    panel.QuantityInput:SetQuantity(item.stackCount)
    panel.TotalPrice:SetAmount(panel.QuantityInput:GetQuantity() * panel.PriceInput:GetAmount())
  end
end

--- One sell panel (AuctionHouseSellFrameTemplate, Sell.xml; Frame.xml:118-142, hidden): ItemDisplay,
--  QuantityInput (the aligned quantity input, Sell.xml:51-70: InputBox and a shown Max button whose
--  OnClick sets the maximum, Sell.lua:52-56), PriceInput, Deposit, TotalPrice and the Post button
--  (frame level 350, Sell.xml:254). Post and Max record their clicks in panel.postClicks and
--  panel.maxClicks; the fake Post button posts nothing. Fields for tests: money (10^9 copper),
--  defaultPrice (100), depositPerUnit (5), isCommodity, multisellInProgress.
local function NewSellFrame(ah, isCommodity)
  local panel = _G.CreateFrame("Frame", nil, ah)
  panel:Hide()
  panel.isCommodity = isCommodity
  panel.money, panel.defaultPrice, panel.depositPerUnit = 1000000000, 100, 5
  panel.ItemDisplay = _G.CreateFrame("Button", nil, panel)
  panel.ItemDisplay:SetFrameLevel(350)
  function panel.ItemDisplay:GetItemLocation() return self.itemLocation end
  panel.QuantityInput = NewQuantityInput(panel)
  local input = panel.QuantityInput
  -- A new Max button: the shared input's is hidden (the buy display hides it, BuyFrame.lua:25).
  input.MaxButton = RecordingButton(input, panel, "maxClicks", function() panel:SetToMaxQuantity() end)
  input.MaxButton:SetSize(75, 22)
  panel.PriceInput = NewPriceDisplay(panel)
  panel.Deposit = NewPriceDisplay(panel)
  panel.TotalPrice = NewPriceDisplay(panel)
  panel.PostButton = RecordingButton(panel, panel, "postClicks")
  panel.PostButton:SetSize(194, 22)
  -- SellFrame.xml:259: the XML text AUCTION_HOUSE_POST_BUTTON (unset here; "Create Auction" in game, spec 034).
  panel.PostButton:SetText(_G.AUCTION_HOUSE_POST_BUTTON or "Create Auction")
  panel.PostButton:SetFrameLevel(350)
  function panel.GetAuctionHouseFrame() return ah end
  function panel:GetItem() return self.itemLocation end
  function panel:GetQuantity() return self.QuantityInput:GetQuantity() end
  function panel:GetMaxQuantity() return MaxQuantity(self) end
  function panel:UpdatePostState() UpdatePostState(self) end
  function panel:SetToMaxQuantity() -- Sell.lua:364-367
    self.QuantityInput:SetQuantity(MaxQuantity(self))
    UpdatePostState(self)
  end
  function panel:SetItem(item) SetSellItem(self, item) end
  -- OnLoad (Sell.lua:289-296): clamp to the maximum, then update the post state.
  input:SetInputChangedCallback(function()
    local max = MaxQuantity(panel)
    if input:GetQuantity() > max then input:SetQuantity(max) end
    UpdatePostState(panel)
  end)
  return panel
end

--- Adds both sell panels to a fake from M.MakeAuctionHouse(): ah.CommoditiesSellFrame and
--  ah.ItemSellFrame (hidden), shown in the "CommoditiesSell" / "ItemSell" display modes; a sell
--  mode goes to the panel that has an item, the item panel first (Frame.lua:541-553). The Sell tab
--  (ah.Tabs[2]) asks for "ItemSell". Hiding the AH hides the multisell frame, clears both panels' items
--  and closes the AH popups (AuctionHouseFrameMixin:OnHide, Frame.lua:443-466). Also installs
--  AUCTION_HOUSE_STATIC_POPUPS, StaticPopup_Visible (shown popups in M.shownPopups, see
--  M.SetStaticPopupShown), the hidden AuctionHouseMultisellProgressFrame (Multisell.xml:4: named,
--  parent UIParent, hidden) and the default GetAvailablePostCount answer. Returns both panels.
function M.MakeSellFrames(ah)
  assert(type(ah) == "table" and ah.SetDisplayMode, "MakeSellFrames: call MakeAuctionHouse first")
  local commodities, items = NewSellFrame(ah, true), NewSellFrame(ah, false)
  ah.CommoditiesSellFrame, ah.ItemSellFrame = commodities, items
  local setMode = ah.SetDisplayMode
  function ah:SetDisplayMode(mode)
    if mode == "ItemSell" or mode == "CommoditiesSell" then
      if items:GetItem() then mode = "ItemSell" elseif commodities:GetItem() then mode = "CommoditiesSell" end
    end
    setMode(self, mode)
    if mode == "CommoditiesSell" then self.selectedTab = 2 end -- the Sell tab (Frame.lua:381)
    commodities:SetShown(self.displayMode == SELL_MODES.CommoditiesSellFrame)
    items:SetShown(self.displayMode == SELL_MODES.ItemSellFrame)
  end
  M.shownPopups = {}
  _G.AUCTION_HOUSE_STATIC_POPUPS = {}
  for i, name in ipairs(AH_STATIC_POPUPS) do _G.AUCTION_HOUSE_STATIC_POPUPS[i] = name end
  -- StaticPopup.lua:170-181: the shown dialog's name and the dialog, or nil.
  _G.StaticPopup_Visible = function(which)
    if M.shownPopups[which] then return "StaticPopup1", {} end
    return nil
  end
  local multisell = _G.CreateFrame("Frame", "AuctionHouseMultisellProgressFrame", _G.UIParent)
  multisell:Hide()
  M.auctionHouseFunctions.GetAvailablePostCount = AvailablePostCount
  ah:HookScript("OnHide", function()
    multisell:Hide()
    commodities:SetItem(nil)
    items:SetItem(nil)
    M.shownPopups = {}
  end)
  return commodities, items
end

--- Shows or hides the AH popup `name` (as StaticPopup_Visible reports it).
function M.SetStaticPopupShown(name, shown)
  M.shownPopups[name] = shown and true or nil
end

--- Like AuctionHouseFrameMixin:SetPostItem (Frame.lua:608-630): nothing while the multisell frame
--  is shown; else both panels lose their item, the AH switches to the panel's mode and the panel gets
--  a new item location (M.NewItemLocation(itemID, count, stackCount)). `kind` is "commodity" or
--  "item". Returns the item location (nil when refused).
function M.SetSellItem(ah, kind, count, itemID, stackCount)
  assert(kind == "commodity" or kind == "item", "SetSellItem: kind is commodity or item")
  if _G.AuctionHouseMultisellProgressFrame:IsShown() then return nil end
  local item = M.NewItemLocation(itemID or 2589, count, stackCount)
  ah.CommoditiesSellFrame:SetItem(nil)
  ah.ItemSellFrame:SetItem(nil)
  local panel = kind == "commodity" and ah.CommoditiesSellFrame or ah.ItemSellFrame
  ah:SetDisplayMode(kind == "commodity" and "CommoditiesSell" or "ItemSell")
  panel:SetItem(item)
  return item
end

---------------------------------------------------------------------------
-- Placing on the Sell tab (spec 029; opt-in through M.MakeSellPlacement(ah) after M.MakeSellFrames(ah)).
-- Written from the export's behaviour, not copied. Paths are under Blizzard_AuctionHouseUI/Shared/:
--   * Frame.lua:603-606: IsListingAuctions() is true in the ItemSell, CommoditiesSell and WoWTokenSell
--     display modes only.
--   * Frame.lua:541-553: a sell mode goes to the panel holding an item, item panel first, then commodity,
--     then token; :584-588 with :376-386: the token mode selects the Sell tab too.
--   * Frame.xml:154-159, WoWTokenFrame.lua:241-255: ah.WoWTokenSellFrame (not hidden in XML, but every
--     display-mode change hides the panels of other modes, Frame.lua:563-576, so it's hidden outside the
--     WoWTokenSell mode) whose GetItem() is its item display's location (the object it was given). It has
--     no price box.
--   * SellFrame.xml:73-81 and Blizzard_MoneyFrame/Shared/MoneyInputFrame.xml:33-70: each price panel's
--     PriceInput.MoneyInputFrame holds the EditBoxes GoldBox, SilverBox and CopperBox. SetFocus on any of
--     them is logged in M.ahSearchCalls (then focuses the box).
--   * Frame.lua:608-630, SetPostItem(loc): nothing when the location isn't valid (a nil one raises, as
--     Blizzard's `itemLocation:IsValid()` would), Blizzard's own check says it can't be sold (the fake
--     reads loc.sellable directly, not through the recorded C_AuctionHouse, so M.auctionHouseAPIReads
--     still records only Sofabound's reads; the error that check shows isn't modelled) or the multisell
--     frame is shown; nothing when the item data isn't loaded (loc.status "unknown", :613-616: before
--     ClearPostItem, so an older item stays in the slot). Else ClearPostItem (:632-637: all three panels
--     lose their item), the mode for the location's kind, and that panel gets the same `loc` object
--     (SellFrame.lua:385 stores it). Each call is logged in M.ahSearchCalls as { method = "SetPostItem",
--     frame = ah, arg = loc, placed = <bool> }.
--   * Frame.lua:448-466: hiding the AH also clears the token panel (ClearPostItem).
---------------------------------------------------------------------------
--- Adds the placement pieces above to `ah` (from M.MakeAuctionHouse + M.MakeSellFrames). Returns the
--  token panel.
function M.MakeSellPlacement(ah)
  assert(type(ah) == "table" and ah.CommoditiesSellFrame, "MakeSellPlacement: call MakeSellFrames first")
  local LISTING = { ItemSell = true, CommoditiesSell = true, WoWTokenSell = true }
  local commodities, items = ah.CommoditiesSellFrame, ah.ItemSellFrame
  local token = _G.CreateFrame("Frame", nil, ah)
  token:Hide()
  token.ItemDisplay = _G.CreateFrame("Button", nil, token)
  function token:SetItem(loc) self.ItemDisplay.itemLocation = loc end
  function token:GetItem() return self.ItemDisplay.itemLocation end
  ah.WoWTokenSellFrame = token
  for _, panel in ipairs({ commodities, items }) do
    local money = _G.CreateFrame("Frame", nil, panel.PriceInput)
    panel.PriceInput.MoneyInputFrame = money
    for _, key in ipairs({ "GoldBox", "SilverBox", "CopperBox" }) do
      local box = _G.CreateFrame("EditBox", nil, money)
      local focus = box.SetFocus
      function box:SetFocus(...)
        M.ahSearchCalls[#M.ahSearchCalls + 1] = { method = "SetFocus", frame = self, inCombat = M.inCombat }
        return focus(self, ...)
      end
      money[key] = box
    end
  end
  local setMode = ah.SetDisplayMode
  function ah:SetDisplayMode(mode)
    if LISTING[mode] then
      if items:GetItem() then
        mode = "ItemSell"
      elseif commodities:GetItem() then
        mode = "CommoditiesSell"
      elseif token:GetItem() then
        mode = "WoWTokenSell"
      end
    end
    setMode(self, mode)
    if self.displayMode == "WoWTokenSell" then self.selectedTab = 2 end
    token:SetShown(self.displayMode == "WoWTokenSell")
  end
  function ah:IsListingAuctions() return LISTING[self.displayMode] == true end
  local PANEL_FOR = { commodity = { commodities, "CommoditiesSell" }, item = { items, "ItemSell" },
    token = { token, "WoWTokenSell" } }
  function ah:SetPostItem(loc)
    local call = { method = "SetPostItem", frame = self, arg = loc, placed = false, inCombat = M.inCombat }
    M.ahSearchCalls[#M.ahSearchCalls + 1] = call
    if not loc:IsValid() or loc.sellable == false or _G.AuctionHouseMultisellProgressFrame:IsShown() then return end
    if loc.status == "unknown" then return end
    token:SetItem(nil)
    commodities:SetItem(nil)
    items:SetItem(nil)
    local target = PANEL_FOR[loc.kind] or PANEL_FOR.item
    self:SetDisplayMode(target[2])
    target[1]:SetItem(loc)
    call.placed = true
  end
  ah:HookScript("OnHide", function() token:SetItem(nil) end)
  return token
end

--- Puts `loc` (an item location from M.NewItemLocation) on the cursor as C_Cursor.GetCursorItem reports
--  it; nil empties it. ClearCursor clears it. (GetCursorInfo's cursor, M.cursor, is separate.)
function M.SetCursorItem(loc)
  M.cursorItem = loc
end

--- The bags now hold `count` of `panel`'s item (same item location object; no event fires).
function M.SetSellCount(panel, count)
  panel:GetItem().count = count
end

--- The player types `n` into `panel`'s quantity box: the text changes and OnTextChanged runs with
--  userInput = true, as the client does for typing.
function M.TypeSellQuantity(panel, n)
  local box = panel.QuantityInput.InputBox
  box.text = tostring(n)
  box.scripts.OnTextChanged(box, true)
end
end

---------------------------------------------------------------------------
-- Auction House lists (spec 021; opt-in through M.MakeAuctionHouseLists(ah))
-- Written from the export's structure, not copied. Paths are under Blizzard_AuctionHouseUI/:
--   Shared/Blizzard_AuctionHouseFrame.xml: CategoriesList :76 (hidden), BrowseResultsFrame :82 (hidden),
--     CommoditiesBuyFrame :99 (hidden), ItemBuyFrame :107 (hidden), ItemSellList :126 (hidden),
--     CommoditiesSellList :147 (hidden), AuctionsFrame :163 (hidden)
--   Shared/Blizzard_AuctionHouseBrowseResultsFrame.xml:6, Shared/Blizzard_AuctionHouseCommoditiesBuyFrame.xml:98,
--   Shared/Blizzard_AuctionHouseItemBuyFrame.xml:44: each panel's ItemList (shown)
--   Mainline/Blizzard_AuctionHouseAuctionsFrame.xml: AllAuctionsList :129, BidsList :143 (shown),
--     ItemList :155, CommoditiesList :169 (hidden)
--   Mainline/Blizzard_AuctionHouseItemList.xml:61/68 and Mainline/Blizzard_AuctionHouseCategoriesList.xml:68/74:
--     every list has .ScrollBox (WowScrollBoxList) and .ScrollBar (MinimalScrollBar)
--   Blizzard_SharedXML/Shared/Scroll/MinimalScrollBar.xml:24/51: ScrollBar.Track.Thumb
--   Blizzard_SharedXML/Shared/Scroll/ScrollBox.xml:33: ScrollBox.ScrollTarget; ScrollBoxListView.lua:25
--     creates the row frames with the scroll target as parent.
-- The ScrollBox keeps a range and a percentage (ScrollController.lua:156-178):
--   GetDerivedScrollRange (ScrollBox.lua:389) returns box.range (Blizzard: max(0, extent - visible));
--   GetDerivedScrollOffset (:395) returns range * percentage;
--   SetScrollPercentage(p, noInterpolation) (:304) does nothing when p is within MathUtil.Epsilon
--   (1e-6, MathUtil.lua:4/91) of the current percentage, else stores p clamped to 0..1 (Saturate,
--   ScrollController.lua:177). Interpolation (smooth scrolling) isn't modelled: the stored value is
--   the end value at once. Every call is recorded in box.percentageCalls.
-- Display modes don't show or hide these panels (the real AH does); tests use
-- M.SetAuctionHouseListShown. The fake never reads C_AuctionHouse.
---------------------------------------------------------------------------
local AH_LIST_PATHS = {
  -- name, panel key on the AH frame (nil: the list sits on the AH frame), list key, hidden at start
  { name = "browse", panel = "BrowseResultsFrame", key = "ItemList", hidden = false },
  { name = "commoditiesBuy", panel = "CommoditiesBuyFrame", key = "ItemList", hidden = false },
  { name = "itemBuy", panel = "ItemBuyFrame", key = "ItemList", hidden = false },
  { name = "commoditiesSell", key = "CommoditiesSellList", hidden = true },
  { name = "itemSell", key = "ItemSellList", hidden = true },
  { name = "allAuctions", panel = "AuctionsFrame", key = "AllAuctionsList", hidden = false },
  { name = "auctionsItem", panel = "AuctionsFrame", key = "ItemList", hidden = true },
  { name = "auctionsCommodities", panel = "AuctionsFrame", key = "CommoditiesList", hidden = true },
  { name = "bids", panel = "AuctionsFrame", key = "BidsList", hidden = false },
  { name = "categories", key = "CategoriesList", hidden = true },
}
M.AUCTION_HOUSE_LIST_NAMES = {}
for i, path in ipairs(AH_LIST_PATHS) do M.AUCTION_HOUSE_LIST_NAMES[i] = path.name end

local SCROLL_EPSILON = 0.000001 -- MathUtil.Epsilon
local ROWS_PER_LIST = 3

local function NewScrollBox(list)
  local box = _G.CreateFrame("Frame", nil, list)
  box.ScrollTarget = _G.CreateFrame("Frame", nil, box)
  box.range, box.percentage, box.percentageCalls = 0, 0, {}
  box.offsetOverride = nil -- tests: a value GetDerivedScrollOffset returns instead (e.g. a non-number)
  function box:GetDerivedScrollRange() return self.range end
  function box:GetDerivedScrollOffset()
    if self.offsetOverride ~= nil then return self.offsetOverride end
    return self.range * self.percentage
  end
  function box:SetScrollPercentage(percentage, noInterpolation)
    self.percentageCalls[#self.percentageCalls + 1] = { percentage = percentage,
      noInterpolation = noInterpolation, inCombat = M.inCombat }
    if math.abs(self.percentage - percentage) >= SCROLL_EPSILON then
      self.percentage = math.max(0, math.min(1, percentage))
    end
  end
  return box
end

local function NewScrollBar(list)
  local bar = _G.CreateFrame("Frame", nil, list)
  bar.Track = _G.CreateFrame("Frame", nil, bar)
  bar.Track.Thumb = _G.CreateFrame("Button", nil, bar.Track)
  return bar
end

--- Gives `list` (a frame) a ScrollBox with ROWS_PER_LIST row buttons and a ScrollBar.
local function AddScrolling(list)
  list.ScrollBox = NewScrollBox(list)
  list.ScrollBar = NewScrollBar(list)
  list.rows = {}
  for i = 1, ROWS_PER_LIST do
    list.rows[i] = _G.CreateFrame("Button", nil, list.ScrollBox.ScrollTarget)
  end
end

--- Adds every Auction House list Sofabound's stick scrolling knows (spec 021) to a fake from
--  M.MakeAuctionHouse(), with the panels and hidden states the XML gives them. A CommoditiesBuyFrame
--  from M.MakeCommoditiesBuyFrame is kept and its ItemList gets the scrolling parts. Returns a table
--  of the lists by name (M.AUCTION_HOUSE_LIST_NAMES); each list has .ScrollBox, .ScrollBar.Track.Thumb
--  and .rows (buttons inside the ScrollBox).
function M.MakeAuctionHouseLists(ah)
  assert(type(ah) == "table" and ah.SetDisplayMode, "MakeAuctionHouseLists: call MakeAuctionHouse first")
  local lists = {}
  for _, path in ipairs(AH_LIST_PATHS) do
    local owner = ah
    if path.panel then
      owner = ah[path.panel]
      if not owner then
        owner = _G.CreateFrame("Frame", nil, ah)
        owner:Hide()
        ah[path.panel] = owner
      end
    end
    local list = owner[path.key]
    if not list then
      list = _G.CreateFrame("Frame", nil, owner)
      if path.hidden then list:Hide() end
      owner[path.key] = list
    end
    AddScrolling(list)
    lists[path.name] = list
  end
  return lists
end

--- Shows `list` and its panel (every ancestor below AuctionHouseFrame), or hides only `list`.
function M.SetAuctionHouseListShown(list, shown)
  if not shown then
    list:Hide()
    return
  end
  local frame = list
  while frame and frame.name ~= "AuctionHouseFrame" do
    frame:Show()
    frame = frame:GetParent()
  end
end

--- Sets a list's ScrollBox to `range` pixels of scrolling at `offset` (0 when omitted).
function M.SetListScroll(list, range, offset)
  local box = list.ScrollBox
  box.range = range
  box.percentage = (range > 0) and math.max(0, math.min(1, (offset or 0) / range)) or 0
end

---------------------------------------------------------------------------
-- Scroll objects of the two other kinds Blizzard's right stick scrolls (spec 022; opt-in). Written
-- from the export, not copied:
--   * ScrollFrameTemplate (Blizzard_SharedXML/SecureUIPanelTemplates.xml:24) is a ScrollFrame whose
--     OnLoad, ScrollFrame_OnLoad (SecureUIPanelTemplates.lua:1-26), creates self.ScrollBar from
--     SCROLL_FRAME_SCROLL_BAR_TEMPLATE, which is "MinimalScrollBar" (Mainline/ScrollDefine.lua:1):
--     ScrollBar.Track.Thumb (Shared/Scroll/MinimalScrollBar.xml:24/51).
--   * ScrollingMessageFrame (ScrollingMessageFrame.xml:3-7) is an intrinsic *Frame* (so
--     IsObjectType("ScrollFrame") is false) with the KeyValue isScrollingMessageFrame = true and
--     allowScroll = true. ScrollingMessageFrame.lua: ScrollByAmount (:131; only when scrolling is
--     allowed, through SetScrollOffset), ScrollUp / ScrollDown (:138/:142, by +1 / -1),
--     SetScrollOffset (:202, clamped to 0..GetMaxScrollRange), GetScrollOffset (:213) and
--     GetMaxScrollRange (:217; Blizzard derives it from the history buffer, the stub returns
--     `maxScrollRange`, which a test sets). It has no scroll bar of its own: Communities puts a
--     MinimalScrollBar beside it (Blizzard_Communities/CommunitiesChatFrame.xml:6/28), so the maker
--     returns that sibling bar too.
-- Every scroll method is recorded in the object's `scrollCalls` ({ method, ... }), so tests can assert
-- Sofabound called none of them. Only the methods the real object has are given (a ScrollFrame has no
-- ScrollByAmount; a ScrollingMessageFrame has no SetVerticalScroll).
---------------------------------------------------------------------------
local function NewMinimalScrollBar(parent)
  local bar = _G.CreateFrame("Frame", nil, parent)
  bar.Track = _G.CreateFrame("Frame", nil, bar)
  bar.Track.Thumb = _G.CreateFrame("Button", nil, bar.Track)
  return bar
end

--- A ScrollFrameTemplate frame under `parent` (a ScrollFrame with .ScrollBar.Track.Thumb), range 0.
function M.MakeScrollFrameTarget(parent)
  local frame = _G.CreateFrame("ScrollFrame", nil, parent)
  frame.verticalRange, frame.verticalScroll, frame.scrollCalls = 0, 0, {}
  frame.ScrollBar = NewMinimalScrollBar(frame)
  return frame
end

--- Sets a ScrollFrame's vertical scroll range (pixels).
function M.SetScrollFrameRange(frame, range) frame.verticalRange = range end

--- A ScrollingMessageFrame under `parent`, max scroll range 0, plus a MinimalScrollBar beside it
--  (also under `parent`). Returns the message frame and the bar.
function M.MakeMessageFrameTarget(parent)
  local smf = _G.CreateFrame("Frame", nil, parent)
  smf.isScrollingMessageFrame, smf.allowScroll = true, true
  smf.maxScrollRange, smf.scrollOffset, smf.scrollCalls = 0, 0, {}
  function smf:GetMaxScrollRange() return self.maxScrollRange end
  function smf:GetScrollOffset()
    RecordScroll(self, "GetScrollOffset")
    return self.scrollOffset
  end
  function smf:SetScrollOffset(offset)
    RecordScroll(self, "SetScrollOffset", offset)
    self.scrollOffset = math.max(0, math.min(self.maxScrollRange, offset))
  end
  function smf:ScrollByAmount(amount)
    RecordScroll(self, "ScrollByAmount", amount)
    if self.allowScroll then self.scrollOffset = math.max(0, math.min(self.maxScrollRange,
      self.scrollOffset + amount)) end
  end
  function smf:ScrollUp()
    RecordScroll(self, "ScrollUp")
    self:ScrollByAmount(1)
  end
  function smf:ScrollDown()
    RecordScroll(self, "ScrollDown")
    self:ScrollByAmount(-1)
  end
  return smf, NewMinimalScrollBar(parent)
end

--- Sets a ScrollingMessageFrame's max scroll range (lines).
function M.SetMessageFrameRange(smf, range) smf.maxScrollRange = range end

---------------------------------------------------------------------------
-- Communities window (spec 022; opt-in through M.MakeCommunitiesFrame()). Written from the export
-- (Blizzard_Communities), not copied. Only the pieces Sofabound's stick scrolling and TabSwitch look
-- at:
--   * CommunitiesFrame (CommunitiesFrame.xml:303): a named, top-level frame on UIParent, hidden in its
--     XML; FocusGamepad / UnfocusGamepad (CommunitiesFrame.lua:157/161; here they only log to `calls`).
--   * The five tab CheckButtons ChatTab, RosterTab, GuildBenefitsTab, GuildInfoTab,
--     GuildPreferredPlaySettingsTab (CommunitiesFrame.xml:368/382/408/418/428), so TabSwitch can set
--     the window up and track its focus. Shown, the selected one checked, by M.SetCommunitiesMode
--     (Blizzard does this in UpdateCommunitiesTabs; tests/tab_switch_windows_spec.lua has the full
--     tab fake).
--   * CommunitiesList (:362), MemberList (:467), ApplicantList (:473, hidden in XML),
--     GuildBenefitsFrame (:536) with Perks / Rewards (:6/:13), GuildDetailsFrame (:542, hidden in XML)
--     with Info (:163) and News (:170). Every list has .ScrollBox (WowScrollBoxList) with row buttons
--     and .ScrollBar.Track.Thumb (MinimalScrollBar), as the AH lists: CommunitiesList.xml:162/168,
--     CommunitiesMemberList.xml:338/344, ClubFinderApplicantList.xml:133/139, GuildPerks.xml:132/133,
--     GuildRewards.xml:231/238, GuildNews.xml:349/355.
--   * Info.MOTDScrollFrame and Info.DetailsFrame (GuildInfo.xml:162/246): ScrollFrameTemplate frames
--     (M.MakeScrollFrameTarget). The MOTD gets a button inside it standing in for a cursor stop in its
--     scroll child (Blizzard's is a SimpleHTML; the cursor rule only walks parents).
--   * Chat (:501, CommunitiesChatTemplate): .MessageFrame, a ScrollingMessageFrame, and .ScrollBar, a
--     MinimalScrollBar beside it (CommunitiesChatFrame.xml:6/28; M.MakeMessageFrameTarget).
--   * GuildFinderFrame / CommunityFinderFrame (:484/:495): plain frames (the finder cards aren't
--     scroll targets).
-- The fake never calls a Club or guild API. It installs watches for C_Club, C_ClubFinder,
-- C_GuildInfo (any key read is logged in M.clubAPIReads and returns a no-op) and GuildRoster (a call
-- is logged), so tests can see Sofabound reads none of them.
---------------------------------------------------------------------------
-- The subframes each display mode shows, for the subframes the fake has (COMMUNITIES_FRAME_DISPLAY_MODES,
-- CommunitiesFrame.lua:581-662). Blizzard's SetDisplayMode (:684-707) shows every subframe named in the
-- chosen mode and hides every subframe named in any other mode; a subframe in no mode is left alone.
-- One local (the stub file is near Lua's 200-locals limit) holding the Communities fake's data.
local Communities = {}
Communities.MODE_FRAMES = {
  CHAT = { "CommunitiesList", "MemberList", "Chat" },
  ROSTER = { "CommunitiesList", "MemberList" },
  COMMUNITY_APPLICANT_LIST = { "CommunitiesList", "ApplicantList" },
  GUILD_APPLICANT_LIST = { "CommunitiesList", "ApplicantList" },
  INVITATION = { "CommunitiesList" },
  TICKET = { "CommunitiesList" },
  GUILD_FINDER = { "CommunitiesList", "GuildFinderFrame" },
  COMMUNITY_FINDER = { "CommunitiesList", "CommunityFinderFrame" },
  GUILD_BENEFITS = { "CommunitiesList", "GuildBenefitsFrame" },
  GUILD_INFO = { "CommunitiesList", "GuildDetailsFrame" },
  GUILD_PREFERRED_PLAY_SETTINGS = { "CommunitiesList" },
  MINIMIZED = { "Chat" },
}
-- The tab checked for each mode (the applicant views belong to Roster: ClubFinderApplicantList.lua:493
-- returns to ROSTER).
Communities.MODE_TAB = {
  CHAT = "ChatTab", ROSTER = "RosterTab", COMMUNITY_APPLICANT_LIST = "RosterTab",
  GUILD_APPLICANT_LIST = "RosterTab", GUILD_BENEFITS = "GuildBenefitsTab", GUILD_INFO = "GuildInfoTab",
  GUILD_PREFERRED_PLAY_SETTINGS = "GuildPreferredPlaySettingsTab",
}
Communities.TAB_KEYS = { "ChatTab", "RosterTab", "GuildBenefitsTab", "GuildInfoTab",
  "GuildPreferredPlaySettingsTab" }
M.COMMUNITIES_MODES = {}
for mode in pairs(Communities.MODE_FRAMES) do M.COMMUNITIES_MODES[#M.COMMUNITIES_MODES + 1] = mode end
table.sort(M.COMMUNITIES_MODES)

function Communities.ClubWatch(name)
  return setmetatable({}, { __index = function(_, key)
    M.clubAPIReads[#M.clubAPIReads + 1] = name .. "." .. tostring(key)
    return function() end
  end })
end

--- A child frame of `parent` with scrolling parts (see AddScrolling), hidden when `hidden`.
function Communities.List(parent, hidden)
  local list = _G.CreateFrame("Frame", nil, parent)
  if hidden then list:Hide() end
  AddScrolling(list)
  return list
end

--- Builds the global CommunitiesFrame described above (hidden, as in its XML) and returns it. The
--  subframes start with their XML shown states; `mode` (default "CHAT") is applied with
--  M.SetCommunitiesMode, as Blizzard's OnShow does when it selects a club.
function M.MakeCommunitiesFrame(mode)
  M.clubAPIReads = {}
  for _, name in ipairs({ "C_Club", "C_ClubFinder", "C_GuildInfo" }) do _G[name] = Communities.ClubWatch(name) end
  _G.GuildRoster = function() M.clubAPIReads[#M.clubAPIReads + 1] = "GuildRoster()" end
  local cf = _G.CreateFrame("Frame", "CommunitiesFrame", _G.UIParent)
  cf:Hide()
  cf.calls = {}
  function cf:FocusGamepad() self.calls[#self.calls + 1] = "FocusGamepad" end
  function cf:UnfocusGamepad() self.calls[#self.calls + 1] = "UnfocusGamepad" end
  for _, key in ipairs(Communities.TAB_KEYS) do
    local tab = _G.CreateFrame("CheckButton", nil, cf)
    tab:Hide()
    cf[key] = tab
  end
  cf.CommunitiesList = Communities.List(cf)
  cf.MemberList = Communities.List(cf)
  cf.ApplicantList = Communities.List(cf, true)
  cf.GuildBenefitsFrame = _G.CreateFrame("Frame", nil, cf)
  cf.GuildBenefitsFrame.Perks = Communities.List(cf.GuildBenefitsFrame)
  cf.GuildBenefitsFrame.Rewards = Communities.List(cf.GuildBenefitsFrame)
  local details = _G.CreateFrame("Frame", nil, cf)
  details:Hide()
  cf.GuildDetailsFrame = details
  details.Info = _G.CreateFrame("Frame", nil, details)
  details.Info.MOTDScrollFrame = M.MakeScrollFrameTarget(details.Info)
  details.Info.MOTDScrollFrame.rows = { _G.CreateFrame("Button", nil, details.Info.MOTDScrollFrame) }
  details.Info.DetailsFrame = M.MakeScrollFrameTarget(details.Info)
  details.News = Communities.List(details)
  cf.Chat = _G.CreateFrame("Frame", nil, cf)
  cf.Chat.MessageFrame, cf.Chat.ScrollBar = M.MakeMessageFrameTarget(cf.Chat)
  cf.GuildFinderFrame = _G.CreateFrame("Frame", nil, cf)
  cf.CommunityFinderFrame = _G.CreateFrame("Frame", nil, cf)
  M.SetCommunitiesMode(cf, mode or "CHAT")
  return cf
end

--- Shows the subframes `mode` (a COMMUNITIES_FRAME_DISPLAY_MODES key) shows and hides the others, as
--  SetDisplayMode does, and shows the tabs with the mode's tab checked (UpdateCommunitiesTabs).
function M.SetCommunitiesMode(cf, mode)
  local shown = Communities.MODE_FRAMES[mode]
  assert(shown, "SetCommunitiesMode: unknown mode " .. tostring(mode))
  local update = {}
  for _, frames in pairs(Communities.MODE_FRAMES) do
    for _, name in ipairs(frames) do update[name] = update[name] or false end
  end
  for _, name in ipairs(shown) do update[name] = true end
  for name, show in pairs(update) do cf[name]:SetShown(show) end
  cf.displayMode = mode
  for _, key in ipairs(Communities.TAB_KEYS) do
    cf[key]:Show()
    cf[key]:SetChecked(Communities.MODE_TAB[mode] == key)
  end
end

---------------------------------------------------------------------------
-- Smart navigation (spec 021; opt-in through M.MakeSmartNavigation())
-- Blizzard_GamepadSmartNavigation/SmartNavigation.xml:59 makes the global frame `SmartNavigation`
-- (parent UIParent, hidden, SmartNavigationMixin). Sofabound may use four things on it (spec 021
-- rev 2), each modelled from SmartNavigation.lua:
--   * GetCurrentButton() (:1825-1827): returns self.currentButton, no side effects.
--   * GetActiveFrame() (:1874-1878): returns activeInfo.frame or nil, no side effects, not wrapped.
--   * the plain field rightStickScrolling (false at :126; written only by SetRightStickScrollingEnabled
--     :300-315).
--   * SetScrollFrameForFrame(frame, box) (:1017-1028), wrapped by SecureHelper:WrapFunction at :1030.
--     An insecure call is handed to the "invoke" attribute (SecureHelper.lua:162-191), whose default
--     validator (:26-28) allows it only when not IsAddOnRestrictionActive(Combat). A refused call shows
--     "Interface action failed" and raises no Lua error; the fake records it as refused (also in
--     M.blocked) and changes nothing. In the fake, "refused" means M.inCombat or a truthy stored Combat
--     restriction (M.SetAddOnRestriction), read directly, so M.restrictionRaises doesn't affect it.
--     Allowed: GetPanelInfo(frame, true) (:826-844) never creates a panel, so no panel -> no-op; the
--     same box again -> no-op; else the panel stores the box and, if it is the active panel, the flag
--     becomes (box ~= nil).
-- Spec 027 F1 adds the two cursor calls, both wrapped by SecureHelper:WrapFunction like the setter
-- (refused the same way, logged in M.smartNavigationCursorCalls, refusals also in M.blocked):
--   * HideCursor(maintainPreviousButton) (:396-409, wrapped :411): the cursor goes invisible
--     (SetAlpha(0)); without maintainPreviousButton the selected button clears (SelectButton(nil)).
--   * ShowCursor(shouldSelectButton) (:374-392, wrapped :394): returns early while smart navigation
--     is disabled or the cursor suspended (both stay false in the fake); else the cursor shows
--     (SetAlpha(1)) and, with shouldSelectButton and no current button, the first button is selected
--     (not modelled: the fake has no buttons, so it stays nil).
--   Blizzard also shows the cursor by itself (a D-pad press, a panel rebuilt); tests model that with
--   M.SetSmartNavigationCursorHidden(false).
-- Panels and the active frame are test-driven: M.SetSmartNavigationPanel (CreatePanelInfo /
-- RemovePanelInfo :873-898) and M.SetSmartNavigationActiveFrame (SetActiveFrame :904-935). The fake is
-- a proxy: any other method name (a capitalised key) is a recorder that raises, other fields read nil,
-- and any write is recorded and raises. Every key read is logged in M.smartNavigationReads.
---------------------------------------------------------------------------
-- SetScrollFrameForFrame's body (:1017-1028), once the wrapper has let the call through.
local function ApplyScrollFrame(frame, box)
  local panel = smartNavState.panels[frame]
  if not panel or panel.currentScrollFrame == box then return end
  panel.currentScrollFrame = box
  if smartNavState.activeFrame == frame then smartNavState.rightStickScrolling = (box ~= nil) end
end

local function NewSetScrollFrameForFrame(nav)
  return function(self, frame, box)
    assert(self == nav, "SmartNavigation.SetScrollFrameForFrame: call it as a method")
    local call = { frame = frame, box = box, inCombat = M.inCombat }
    M.smartNavigationScrollCalls[#M.smartNavigationScrollCalls + 1] = call
    if WrapperRefuses() then
      call.refused = true
      M.blocked[#M.blocked + 1] = { kind = "SetScrollFrameForFrame", inCombat = true }
      return
    end
    ApplyScrollFrame(frame, box)
  end
end

function M.MakeSmartNavigation()
  -- A wrapped cursor call (HideCursor / ShowCursor): logged, refused like the setter, else
  -- `apply(arg)` runs. (Nested: the file is at Lua's 200-local limit.)
  local function NewCursorCall(nav, method, apply)
    return function(self, arg)
      assert(self == nav, "SmartNavigation." .. method .. ": call it as a method")
      local call = { method = method, arg = arg, inCombat = M.inCombat }
      M.smartNavigationCursorCalls[#M.smartNavigationCursorCalls + 1] = call
      if WrapperRefuses() then
        call.refused = true
        M.blocked[#M.blocked + 1] = { kind = method, inCombat = true }
        return
      end
      apply(arg)
    end
  end
  smartNavState = { currentButton = nil, rightStickScrolling = false, activeFrame = nil, panels = {},
    cursorHidden = false, shown = false }
  local nav
  local methods = {}
  methods.GetCurrentButton = function(self)
    assert(self == nav, "SmartNavigation.GetCurrentButton: call it as a method")
    return smartNavState.currentButton
  end
  methods.GetActiveFrame = function(self)
    assert(self == nav, "SmartNavigation.GetActiveFrame: call it as a method")
    return smartNavState.activeFrame
  end
  nav = setmetatable({}, {
    __index = function(_, key)
      M.smartNavigationReads[#M.smartNavigationReads + 1] = key
      if methods[key] then return methods[key] end
      if key == "currentButton" or key == "rightStickScrolling" then return smartNavState[key] end
      if type(key) == "string" and key:match("^%u") then
        return function()
          M.smartNavigationCalls[#M.smartNavigationCalls + 1] = key
          error("SmartNavigation:" .. key .. " called; Sofabound must not", 2)
        end
      end
      return nil
    end,
    __newindex = function(_, key, value)
      M.smartNavigationWrites[#M.smartNavigationWrites + 1] = { key = key, value = value }
      error("SmartNavigation." .. tostring(key) .. " written; Sofabound must not", 2)
    end,
  })
  methods.SetScrollFrameForFrame = NewSetScrollFrameForFrame(nav)
  -- Spec 028: SetTargetButtonForFrame(frame, button) (:1004-1013), wrapped by SecureHelper:WrapFunction
  -- at :1015, so refused like the setter above. Allowed: GetPanelInfo(frame, true) never creates a
  -- panel (:826-844), so no panel -> no change; else the panel stores the target, and if it is the
  -- active panel and the button non-nil, SelectButton(button) makes it the current button (:649-693;
  -- the fake doesn't model a suspended cursor, :655, so it always selects). Every call is logged in
  -- order in M.smartNavigationTargetCalls and in the shared M.ahSearchCalls.
  methods.SetTargetButtonForFrame = function(self, frame, button)
    assert(self == nav, "SmartNavigation.SetTargetButtonForFrame: call it as a method")
    local call = { method = "SetTargetButtonForFrame", frame = frame, button = button, inCombat = M.inCombat }
    M.smartNavigationTargetCalls[#M.smartNavigationTargetCalls + 1] = call
    M.ahSearchCalls[#M.ahSearchCalls + 1] = call
    if WrapperRefuses() then
      call.refused = true
      M.blocked[#M.blocked + 1] = { kind = "SetTargetButtonForFrame", inCombat = true }
      return
    end
    local panel = smartNavState.panels[frame]
    if not panel then return end
    panel.targetButton = button
    if smartNavState.activeFrame == frame and button ~= nil then smartNavState.currentButton = button end
  end
  methods.HideCursor = NewCursorCall(nav, "HideCursor", function(maintainPreviousButton)
    smartNavState.cursorHidden = true
    if not maintainPreviousButton then smartNavState.currentButton = nil end
  end)
  methods.ShowCursor = NewCursorCall(nav, "ShowCursor", function()
    smartNavState.cursorHidden = false
    smartNavState.shown = true
  end)
  _G.SmartNavigation = nav
  return nav
end

--- Whether the fake smart-navigation frame is shown (ShowCursor's self:Show(), :383; hidden again when
--  the active frame clears, SetActiveFrame(nil) -> self:Hide(), :931-932). Starts hidden (XML).
function M.IsSmartNavigationShown()
  assert(smartNavState, "IsSmartNavigationShown: call MakeSmartNavigation first")
  return smartNavState.shown
end

--- Whether the fake's cursor is hidden (HideCursor ran and nothing showed it since).
function M.IsSmartNavigationCursorHidden()
  assert(smartNavState, "IsSmartNavigationCursorHidden: call MakeSmartNavigation first")
  return smartNavState.cursorHidden
end

--- Blizzard shows or hides the cursor by itself (e.g. ShowCursor from a D-pad press, :809, :924).
function M.SetSmartNavigationCursorHidden(hidden)
  assert(smartNavState, "SetSmartNavigationCursorHidden: call MakeSmartNavigation first")
  smartNavState.cursorHidden = hidden and true or false
end

--- Blizzard's controller cursor moves to `button` (nil: no cursor button).
function M.SetSmartNavigationButton(button)
  assert(smartNavState, "SetSmartNavigationButton: call MakeSmartNavigation first")
  smartNavState.currentButton = button
end

--- Blizzard's own right-stick scrolling flag (any value, to test non-booleans), e.g. Blizzard
--  owning the window's scrolling.
function M.SetSmartNavigationScrolling(value)
  assert(smartNavState, "SetSmartNavigationScrolling: call MakeSmartNavigation first")
  smartNavState.rightStickScrolling = value
end

--- Adds (`present` true) or drops a panel for `frame`. Adding keeps an existing panel, else creates an
--  empty one (CreatePanelInfo: no currentScrollFrame). Dropping models RemovePanelInfo (:873-898): the
--  panel goes, and if `frame` was active, the active frame clears (SetActiveFrame(nil): flag false).
function M.SetSmartNavigationPanel(frame, present)
  assert(smartNavState, "SetSmartNavigationPanel: call MakeSmartNavigation first")
  assert(frame ~= nil, "SetSmartNavigationPanel: frame required")
  if present then
    smartNavState.panels[frame] = smartNavState.panels[frame] or {}
    return
  end
  smartNavState.panels[frame] = nil
  if smartNavState.activeFrame == frame then M.SetSmartNavigationActiveFrame(nil) end
end

--- Makes `frame` Blizzard's active frame (nil: none), modelling SetActiveFrame (:904-935). Blizzard's
--  active info is always a panel, so a frame without one gets an empty panel first (GetPanelInfo
--  creates it). On a change the selected button clears (SelectButton(nil), :916) and the flag goes
--  false; then a new frame shows the cursor (its own ShowCursor(true), :921, not logged as ours: the
--  fake has no buttons to select, :390-392) and the flag goes true when the new panel has a
--  currentScrollFrame, while nil hides the smart-navigation frame (self:Hide(), :931-932). The same
--  frame again changes nothing.
function M.SetSmartNavigationActiveFrame(frame)
  assert(smartNavState, "SetSmartNavigationActiveFrame: call MakeSmartNavigation first")
  if frame ~= nil then smartNavState.panels[frame] = smartNavState.panels[frame] or {} end
  if smartNavState.activeFrame == frame then return end
  smartNavState.currentButton = nil
  smartNavState.rightStickScrolling = false
  smartNavState.activeFrame = frame
  if frame == nil then
    smartNavState.shown = false
    return
  end
  smartNavState.cursorHidden, smartNavState.shown = false, true
  if smartNavState.panels[frame].currentScrollFrame then smartNavState.rightStickScrolling = true end
end

--- The fake's panel for `frame` ({ currentScrollFrame }), or nil. For assertions.
function M.GetSmartNavigationPanel(frame)
  assert(smartNavState, "GetSmartNavigationPanel: call MakeSmartNavigation first")
  return smartNavState.panels[frame]
end

---------------------------------------------------------------------------
-- Addon restrictions (spec 021 rev 2; opt-in through M.InstallRestrictedActions())
-- Blizzard_APIDocumentationGenerated/RestrictedActionsDocumentation.lua:55-68:
-- C_RestrictedActions.IsAddOnRestrictionActive(type) -> active (bool, not nilable).
-- RestrictedActionsConstantsDocumentation.lua:19-31: Enum.AddOnRestrictionType, Combat = 0 ... Chat = 5.
-- SecureHelper.lua:14-15 reads both at load; its validator (:26-28) refuses while Combat is active.
-- Absent until installed (the "missing -> ignore" case). Every read is logged in M.restrictionReads as
-- { type }; M.restrictionRaises = true makes the function raise (the pcall path).
---------------------------------------------------------------------------
function M.InstallRestrictedActions()
  restrictionState = { [0] = false, [1] = false, [2] = false, [3] = false, [4] = false, [5] = false }
  _G.Enum = _G.Enum or {}
  _G.Enum.AddOnRestrictionType = { Combat = 0, Encounter = 1, ChallengeMode = 2, PvPMatch = 3, Map = 4, Chat = 5 }
  _G.Enum.AddOnRestrictionState = { Inactive = 0, Activating = 1, Active = 2 }
  _G.C_RestrictedActions = {
    IsAddOnRestrictionActive = function(restrictionType)
      M.restrictionReads[#M.restrictionReads + 1] = { type = restrictionType }
      if M.restrictionRaises then error("IsAddOnRestrictionActive: raised for the test", 2) end
      return restrictionState[restrictionType]
    end,
  }
end

--- Sets what IsAddOnRestrictionActive returns for `restrictionType` (a number; any value, to test
--  non-booleans; the wrapper fake refuses on any truthy Combat value, as Blizzard's `not` would).
function M.SetAddOnRestriction(restrictionType, active)
  assert(restrictionState, "SetAddOnRestriction: call InstallRestrictedActions first")
  restrictionState[restrictionType] = active
end

--- Turns the Combat restriction on or off with its event, ADDON_RESTRICTION_STATE_CHANGED(type, state). It comes
--  before the restriction is on (Activating) or after it's off (Inactive), so IsAddOnRestrictionActive is false
--  while it runs (RestrictedActionsDocumentation.lua, RestrictedActionsConstantsDocumentation.lua).
function M.ChangeCombatRestriction(active)
  if not active then M.SetAddOnRestriction(COMBAT_RESTRICTION, false) end
  M.FireEvent("ADDON_RESTRICTION_STATE_CHANGED", COMBAT_RESTRICTION, active and 1 or 0)
  if active then M.SetAddOnRestriction(COMBAT_RESTRICTION, true) end
end

---------------------------------------------------------------------------
-- Blizzard's gamepad action bars (spec 023 T2; opt-in through M.MakeGamepadActionBar()).
-- Written from how Blizzard_GamepadActionBars builds them; nothing is copied:
--   * GamepadMainActionBarFrame (also a UIParent field) and its PageUnit: MainActionBarFrame.xml:3,
--     :12. It starts hidden (hidden="true"); the fake starts shown, as with a controller in use.
--   * PageUnit's Top/Left/Right/BottomCenteredAnchor, each with a shown Bar, and the hidden
--     PossessBar and StanceBar on the top anchor: ActionBarTemplates.xml:597-703. The hidden Shortcuts
--     bar is PageUnit.ShortcutsActionBar (MainActionBarFrame.xml:81; its later move to the top anchor
--     isn't modeled). The target bars and everything else on the frames aren't modeled. Each Bar has
--     Left and Right with ActionButton1 to 4 (CheckButtons): :151-298. A bar's buttons are always
--     shown (ActionBar.lua:24-25).
--   * activeBar is the frame of the active bar, the top one with no trigger held: PageUnit.lua:527-528,
--     :586-594. Blizzard's GetActiveBar returns the same field.
--   * activeButtonShape: "Square" on the left side, "Circle" on the right (ActionBarButton.lua:125-129;
--     ActionBarStyles.lua's leftSquareRightCircle style, the only one).
--   * action: the storage slot for page 1 (ActionBindingUtil.lua,
--     GetGamepadStorageSlotIndexFromPageAndPageUnitSlotID), and 0 on the top bar's four reserved face
--     buttons (ActionBarButton.lua:871-875). The stance and possess buttons' real actions aren't
--     modeled: theirs is nil until a test sets one.
-- Only the root frame is named. Every frame is protected, as the client's are in effect: the buttons
-- are secure, and a frame with a protected child can't be changed in combat either.
--
-- Sofabound sees only a proxy of each frame. Its fields read through to the real stub frame. The four
-- read-only widget methods work; calling any other method (widget, script, hook or mixin) is recorded
-- and raises, in or out of combat, and so is any write (hooksecurefunc on a frame writes to it).
-- Returns (and stores in M.gamepadBar):
--   root, unit, bars[name], sides[name][side], buttons[name][side][1-4]: the real stub frames, for
--     tests to change. name is Top, Left, Right, Bottom, Stance, Possess or Shortcuts; side is Left or Right.
--     Set button.action, :SetButtonState(), .stubCenter and .effectiveScale, and :Hide() a button or bar.
--   proxies[frame]: the frame Sofabound sees. A test that sets a field holding a frame uses this.
--   frame.faults[key] = fn: a proxy read of `key` returns fn() instead, so it can be nil, secret,
--     invalid, raise, or return a method that does.
--   reads, writes, calls: the keys Sofabound read, wrote or called.
--   widgetCalls, widgetFaults: see M.GAMEPAD_BAR.Widget.
--   readCalls: the read methods called (see M.AllowBarReads).
-- M.AddGamepadClicks() adds the clicks.
---------------------------------------------------------------------------
M.GAMEPAD_BAR = {
  order = { "Top", "Left", "Right", "Bottom" },
  methods = { IsVisible = true, GetButtonState = true, GetCenter = true, GetEffectiveScale = true },
  -- Parts of the stub frames that the client's frames don't have. Reading one through a proxy raises, so
  -- a widget method can't be used on a proxy unless it goes through Widget (Frame.SetScript(proxy), say).
  internals = { scripts = true, attributes = true, events = true, points = true },
  -- The key for each button, by its index on a bar: 1-4 on the left side, 5-8 on the right
  -- (ActionBar.lua InitActionButtons, and each button's icon in ActionBarTemplates.xml:158-310).
  keys = { PADDLEFT = 1, PADDUP = 2, PADDRIGHT = 3, PADDDOWN = 4, PAD3 = 5, PAD4 = 6, PAD2 = 7, PAD1 = 8 },
  -- Some of Blizzard's mixin methods, by the frame they're on (PageUnit.lua, ActionBar.lua,
  -- MainActionBarFrame.lua, ActionBarButton.lua).
  mixins = {
    root = { "PressActionButton" },
    unit = { "GetActiveBar", "SetActiveActionBar", "GetCurrentPage", "SetCurrentPage", "OnFlyoutOpened" },
    bar = { "GetActionButtonByIndex", "RefreshActionBarVisibility", "ShowHighlight" },
    button = { "CalculateAction", "UpdateAction", "GetGamepadPageUnitSlotID", "SetShapeToCircle" },
  },
}

function M.GAMEPAD_BAR.NewProxy(state, raw)
  local proxy = {}
  state.proxies[raw] = proxy
  return setmetatable(proxy, {
    __index = function(_, key)
      state.reads[#state.reads + 1] = key
      if M.GAMEPAD_BAR.internals[key] then
        state.calls[#state.calls + 1] = key
        error("a widget method was used on a Blizzard action bar frame's " .. key, 2)
      end
      local fault = raw.faults[key]
      if fault then return fault() end
      local value = raw[key]
      if type(value) ~= "function" then return value end
      if state.readMethods and state.readMethods[key] then
        return function(self, ...)
          assert(self == proxy, key .. ": call it as a method")
          state.readCalls[#state.readCalls + 1] = key
          return value(raw, ...)
        end
      end
      if M.GAMEPAD_BAR.methods[key] then
        return function(self)
          assert(self == proxy, key .. ": call it as a method")
          return value(raw)
        end
      end
      return function()
        state.calls[#state.calls + 1] = key
        error(key .. " called on a Blizzard action bar frame; Sofabound must not", 2)
      end
    end,
    __newindex = function(_, key)
      state.writes[#state.writes + 1] = key
      error(tostring(key) .. " written on a Blizzard action bar frame; Sofabound must not", 2)
    end,
  })
end

--- The real stub frame behind a proxy. Anything else is returned as it is.
function M.GAMEPAD_BAR.Real(frame)
  local state = M.gamepadBar
  if state and type(frame) == "table" then
    for raw, proxy in pairs(state.proxies) do
      if rawequal(proxy, frame) then return raw end
    end
  end
  return frame
end

--- For the four widget methods Sofabound may call on a bar button through another frame's method,
--  such as header.GetScript(button, "OnClick"). Returns the real frame, and raw.widgetFaults[method]
--  for the method to return instead, if any. Each call on a proxy is logged in state.widgetCalls.
function M.GAMEPAD_BAR.Widget(frame, method)
  local raw = M.GAMEPAD_BAR.Real(frame)
  if rawequal(raw, frame) then return frame end
  local calls = M.gamepadBar.widgetCalls
  calls[#calls + 1] = { method = method, frame = raw, inCombat = M.inCombat }
  return raw, raw.widgetFaults and raw.widgetFaults[method]
end

--- A protected frame under `parent` (a real stub frame), its proxy stored in parent[key].
function M.GAMEPAD_BAR.NewPart(state, kind, parent, key, frameType)
  local raw = RawFrame(frameType or "Frame", kind == "root" and key or nil, parent)
  raw.protected, raw.faults = true, {}
  for _, name in ipairs(M.GAMEPAD_BAR.mixins[kind] or {}) do raw[name] = function() end end
  parent[key] = M.GAMEPAD_BAR.NewProxy(state, raw)
  return raw
end

--- A bar with its two groups of buttons. `firstID` is its first page-unit slot ID (1, 9, 17 or 25),
--  or nil for a bar that isn't paged.
function M.GAMEPAD_BAR.NewBar(state, name, anchor, key, firstID)
  local bar = M.GAMEPAD_BAR.NewPart(state, "bar", anchor, key)
  state.bars[name], state.sides[name], state.buttons[name] = bar, {}, {}
  for group, sideName in ipairs({ "Left", "Right" }) do
    local side = M.GAMEPAD_BAR.NewPart(state, "side", bar, sideName)
    state.sides[name][sideName], state.buttons[name][sideName] = side, {}
    for i = 1, 4 do
      local button = M.GAMEPAD_BAR.NewPart(state, "button", side, "ActionButton" .. i, "CheckButton")
      button.activeButtonShape = sideName == "Left" and "Square" or "Circle"
      local id = firstID and firstID + (group - 1) * 4 + i - 1
      if id and id >= 5 and id <= 8 then
        button.action = 0
      elseif id then
        button.action = M.gamepadFirstSlot + id - 1 - (id > 8 and 4 or 0)
      end
      state.buttons[name][sideName][i] = button
    end
  end
  return bar
end

function M.MakeGamepadActionBar()
  local B = M.GAMEPAD_BAR
  local state = { proxies = {}, bars = {}, sides = {}, buttons = {}, reads = {}, writes = {}, calls = {},
    widgetCalls = {} }
  state.root = B.NewPart(state, "root", _G.UIParent, "GamepadMainActionBarFrame")
  _G.GamepadMainActionBarFrame = state.proxies[state.root] -- a named global, so Reset clears it
  state.unit = B.NewPart(state, "unit", state.root, "PageUnit")
  for index, name in ipairs(B.order) do
    local anchor = B.NewPart(state, "anchor", state.unit, name .. "CenteredAnchor")
    B.NewBar(state, name, anchor, "Bar", (index - 1) * 8 + 1)
    if name == "Top" then
      B.NewBar(state, "Possess", anchor, "PossessBar"):Hide()
      B.NewBar(state, "Stance", anchor, "StanceBar"):Hide()
    end
  end
  B.NewBar(state, "Shortcuts", state.unit, "ShortcutsActionBar"):Hide()
  for _, side in pairs(state.buttons.Shortcuts) do
    for _, button in ipairs(side) do button.action = 0 end
  end
  state.unit.activeBar = state.proxies[state.bars.Top]
  M.gamepadBar = state
  return state
end

--- Lets Sofabound call the four read methods RingBarReader.lua uses (spec 033); they raise otherwise.
--  Written from the export; nothing is copied:
--   * PageUnit:GetActiveBar() is its activeBar (PageUnit.lua:542), GetCurrentPage() the page tracker's
--     page, 1-4 (:454), and a bar's GetActionButtonByIndex(i) its button i, 1-4 on the left side and 5-8
--     on the right, nil for another index (ActionBar.lua:7-17, :296).
--   * A button's GetID() is its storage slot for the page, 0 when it has none (ActionBarButton.lua:1093).
--     The reserved face buttons have none (ActionBindingUtil.lua:88-98). A stance bar's buttons have
--     their own eight slots in a row, whatever the page (StanceBar.lua:49-65), and the possess bar's have
--     pet slot numbers, also in a row (PossessBar.lua:56-59). The Shortcuts bar's are all 0
--     (StaticOverrideActionBar.lua:5-8).
--  Only standard pages change the IDs (PageUnit.lua:386-404). Tests give the stance bar IDs themselves.
function M.AllowBarReads()
  local state = assert(M.gamepadBar, "AllowBarReads: call MakeGamepadActionBar first")
  state.readCalls = {}
  state.readMethods = { GetActiveBar = true, GetCurrentPage = true, GetActionButtonByIndex = true, GetID = true }
  state.unit.GetActiveBar = function(self) return self.activeBar end
  state.unit.GetCurrentPage = function() return state.page end
  for name, bar in pairs(state.bars) do
    bar.GetActionButtonByIndex = function(_, index)
      if index < 1 or index > 8 then return nil end
      local side = state.buttons[name][index > 4 and "Right" or "Left"]
      return state.proxies[side[(index - 1) % 4 + 1]]
    end
    for _, side in pairs(state.buttons[name]) do
      for _, button in ipairs(side) do button.id = 0 end
    end
  end
  for index = 1, 8 do
    state.buttons.Possess[index > 4 and "Right" or "Left"][(index - 1) % 4 + 1].id = M.gamepadFirstPetSlot + index - 1
  end
  M.SetGamepadPage(1)
end

--- Pages the fake bar (after AllowBarReads).
function M.SetGamepadPage(page)
  local state = M.gamepadBar
  state.page = page
  if page > 3 then return end
  for index, name in ipairs(M.GAMEPAD_BAR.order) do
    for group, sideName in ipairs({ "Left", "Right" }) do
      for i, button in ipairs(state.buttons[name][sideName]) do
        local id = (index - 1) * 8 + (group - 1) * 4 + i
        local reserved = id >= 5 and id <= 8
        button.id = reserved and 0 or M.gamepadFirstSlot + 28 * (page - 1) + id - 1 - (id > 8 and 4 or 0)
        button.action = button.id
      end
    end
  end
end

--- Makes the named bar the active one (nil: no active bar).
function M.SetGamepadActiveBar(name)
  local state = assert(M.gamepadBar, "SetGamepadActiveBar: call MakeGamepadActionBar first")
  state.unit.activeBar = name and assert(state.proxies[state.bars[name]]) or nil
end

--- Adds the four main bars' clicks (spec 023 item 7), written from the export; nothing is copied:
--   * Each button starts with the standard click (ActionButtonTemplate.xml:177). It acts on the press,
--     because useOnKeyDown is true (ActionBarButton.lua:1059; TriggerSecureClick, :1111-1131). Mouse
--     clicks, locked bars, flyouts and press-and-hold aren't modeled.
--   * PostVariableSetUp replaces the click on Jump, Interact, Inspect and Back, the top bar's right
--     side (MainActionBarFrame.lua:426-667), once. Jump acts on the press and release, Back on the
--     press, Inspect on the release. Interact is a hold click: the stub only models a tap, so it acts
--     on the release. They're set in Blizzard's VARIABLES_LOADED handler. If M.cvarsLoaded is set,
--     they're set here (EventUtil.lua:44-51).
-- Call it before or after LoadAddon's files load to put Blizzard's handler before or after ours.
-- Adds to M.gamepadBar:
--   actions: what ran: { name, frame, mouse, down, inCombat, isOpen }. name is "action", "macro",
--     "jump", "interact", "inspect" or "back". isOpen is state.isOpen() at that moment, if a test set it.
--   clicks: what each Blizzard click got: { frame, n, ... } (n arguments after self).
--   raw.macro: a list of macro lines for the button to run, each a /click command or a function.
--   raw.clickError: an error the click raises after it has acted.
---------------------------------------------------------------------------
function M.AddGamepadClicks()
  local state = assert(M.gamepadBar, "AddGamepadClicks: call MakeGamepadActionBar first")
  state.actions, state.clicks, state.owners = {}, {}, {}
  local function Act(name, frame, mouse, down)
    state.actions[#state.actions + 1] = {
      name = name, frame = frame, mouse = mouse, down = down, inCombat = M.inCombat,
      isOpen = state.isOpen and state.isOpen(),
    }
  end
  local function Click(fn)
    return function(self, mouse, down, ...)
      state.clicks[#state.clicks + 1] = { frame = self, n = select("#", ...) + 2, mouse, down, ... }
      fn(self, mouse, down)
      if self.clickError then error(self.clickError, 0) end
      return "the result of Blizzard's click"
    end
  end
  for _, name in ipairs(M.GAMEPAD_BAR.order) do
    for _, sideName in ipairs({ "Left", "Right" }) do
      for _, raw in ipairs(state.buttons[name][sideName]) do
        raw.attributes.useOnKeyDown = true
        raw:RegisterForClicks("AnyUp", "LeftButtonDown", "RightButtonDown") -- ActionButton.lua:468
        raw.scripts.OnClick = Click(function(self, mouse, down)
          if down ~= self.attributes.useOnKeyDown then return end
          Act(self.macro and "macro" or "action", self, mouse, down)
          for _, line in ipairs(self.macro or {}) do
            if type(line) == "function" then line() else M.RunClickCommand((line:gsub("^/click ", ""))) end
          end
        end)
      end
    end
  end
  function state.SetUpNonBindable()
    local right = state.buttons.Top.Right
    for i, name in ipairs({ "interact", "inspect", "back", "jump" }) do
      right[i]:RegisterForClicks("AnyDown", "AnyUp")
      right[i]:SetScript("OnClick", Click(function(self, mouse, down)
        local onPress, onRelease = name == "jump" or name == "back", name ~= "back"
        if (down and onPress) or (not down and onRelease) then Act(name, self, mouse, down) end
      end))
    end
  end
  if M.cvarsLoaded then
    state.SetUpNonBindable()
  else
    local events = RawFrame("Frame")
    events:RegisterEvent("VARIABLES_LOADED")
    events:SetScript("OnEvent", function()
      events:UnregisterEvent("VARIABLES_LOADED")
      state.SetUpNonBindable()
    end)
  end
end

--- Presses (down true) or releases a controller key as the client does. The key's state changes first.
--  A press goes to an override binding if there is one. Otherwise it goes to the active bar's button
--  (Bindings.xml, then PressActionButton, MainActionBarFrame.lua:690-729). A release goes to whatever got
--  the press. For an override binding that's an assumption: the export doesn't show it. Key repeat
--  and forced releases aren't modeled.
function M.SetGamepadKey(key, down)
  local state = assert(M.gamepadBar and M.gamepadBar.owners and M.gamepadBar, "call AddGamepadClicks first")
  M.SetKeyDown(key, down)
  local owner = state.owners[key]
  if down then
    local override = FindOverride(key)
    if override then
      owner = { override = true, frame = _G[override.button], mouse = override.mouse or "LeftButton" }
    else
      local index = assert(M.GAMEPAD_BAR.keys[key], "not an action bar key: " .. key)
      local bar = M.GAMEPAD_BAR.Real(state.unit.activeBar)
      local name
      for barName, raw in pairs(state.bars) do if raw == bar then name = barName end end
      local side = index > 4 and "Right" or "Left"
      owner = { frame = state.buttons[assert(name, "no active bar")][side][(index - 1) % 4 + 1], mouse = "LeftButton" }
    end
    if not owner.override then owner.frame:SetButtonState("PUSHED") end
  elseif owner and not owner.override then
    owner.frame:SetButtonState("NORMAL")
  end
  state.owners[key] = down and owner or nil
  if not owner then return end
  local registered = owner.frame.registeredClicks or { "LeftButtonUp" }
  for _, kind in ipairs(registered) do
    if not owner.override or kind == (down and "AnyDown" or "AnyUp") then
      owner.frame:Click(owner.mouse, down)
      return
    end
  end
end

--- Everything done to the fake bars that Sofabound must not do, as a list of strings: writes
--  (including rawset), method calls, and any frame, texture or font string parented or anchored to
--  one of them.
function M.GamepadActionBarProblems()
  local state = assert(M.gamepadBar, "GamepadActionBarProblems: call MakeGamepadActionBar first")
  local problems, isBar = {}, {}
  local function Add(text) problems[#problems + 1] = text end
  for _, key in ipairs(state.writes) do Add("wrote " .. tostring(key)) end
  for _, key in ipairs(state.calls) do Add("called " .. key) end
  for _, proxy in pairs(state.proxies) do
    isBar[proxy] = true
    for key in next, proxy do Add("rawset " .. tostring(key)) end
  end
  local function Check(region)
    if isBar[region.parent] then Add("parented to a bar frame") end
    if isBar[region.allPoints] then Add("anchored to a bar frame") end
    for _, point in ipairs(region.points) do
      if isBar[point[2]] then Add("anchored to a bar frame") end
    end
  end
  for _, frame in ipairs(M.frames) do
    Check(frame)
    for _, region in ipairs(frame.textures or {}) do Check(region) end
    for _, region in ipairs(frame.fontStrings) do Check(region) end
  end
  return problems
end

---------------------------------------------------------------------------
-- Blizzard's shared tooltip (spec 023 T6; opt-in through M.MakeGameTooltip()). Written from the
-- export; nothing is copied:
--   * GameTooltip is a plain, unprotected child of UIParent that starts hidden (Blizzard_GameTooltip/
--     Mainline/GameTooltip.xml:249, Blizzard_SharedXML/SharedTooltipTemplates.xml).
--     GameTooltipDefaultContainer is the hidden Edit Mode frame it's anchored to (GameTooltip.xml:242).
--   * GameTooltip_SetDefaultAnchor(tooltip, parent): SetOwner(parent, "ANCHOR_NONE"), then one SetPoint
--     to that container's corner (SharedTooltipTemplates.lua:87-114).
--   * The five entry methods (Blizzard_SharedXMLGame/Tooltip/TooltipDataHandler.lua): when shown, they
--     return true (:271-306). With no data, they hide the tooltip and return false (:264-269). If a
--     callback stops one (:283-286), it returns false after clearing the old lines and doesn't hide the
--     tooltip. On an error, ProcessInfo returns nil (:241-243). SetItemByID, SetToyByItemID and
--     SetCompanionPet refuse secret arguments from addon code (:457-473, TooltipInfoDocumentation.lua).
--   * SetOwner(owner, "ANCHOR_NONE"), ClearAllPoints and SetPoint(point, frame, relativePoint, x, y), as
--     Blizzard's own callers use them (SharedTooltipTemplates.lua:34-35, Blizzard_GamepadActionBars/
--     ActionBarEditFrame.lua:183-187, :209). They aren't in the generated docs. Only ANCHOR_NONE is modeled.
--   * AddLine(text, r, g, b, wrap[, leftOffset]) adds a line below, as Blizzard's own callers use it
--     (SharedTooltipTemplates.lua:171). It isn't in the generated docs either.
--   * SetText(text[, r, g, b]): a string, or a secret from addon code (FrameAPITooltipDocumentation.lua:120-137).
-- The export doesn't show how the client itself behaves in these cases, so the stub assumes:
--   * Hide clears the owner, as spec 023's plan says. QuestBlobDataProvider.lua:195 relies on it.
--   * SetOwner hides the tooltip and clears its text and points. It doesn't change the parent.
--   * SetText drops the added lines. AddLine is only for a tooltip that has a text (Sofabound's use).
--   * SetText doesn't show the tooltip, and Show needs both an owner and some text. The client may
--     allow more.
--
-- Sofabound sees only a proxy. It can call the methods in M.GAME_TOOLTIP. Calling any other function
-- is recorded and raises, and so is any write (hooksecurefunc writes too).
-- Returns (and stores in M.gameTooltip):
--   raw: the real stub frame. proxy: what Sofabound sees.
--   owner, text, lines: what it has now; lines has { text, r, g, b, wrap } per AddLine. An
--     entry method's text is its name and arguments, "SetItemByID 5".
--   calls: each call Sofabound makes, oldest first, as { name, arguments... }. GetOwner isn't listed.
--     An anchor call is { "anchor", parent }. A call that raises is listed, but a missing method isn't.
--   answers[name]: replaces what a method or "anchor" does: "missing", "raise" (after SetOwner, for
--     "anchor"), or a function. For an entry method, it can also be "none" (no data), "stopped" (by a
--     callback) or "error" (nil). A function gets the call's arguments, without the tooltip, and its
--     results are returned.
--   before[name], after[name]: run before or after each call of a method, GetOwner or "anchor" takes
--     effect, as other addons' hooks and callbacks can. `after` runs even if the call raises. The
--     answer is read before `before` runs.
--   refusesSecretText = true: SetText raises for a secret.
--   writes, badCalls: the keys Sofabound wrote, and the other functions it called.
--   Take(owner, text): something else takes the tooltip. Vanish(): something else hides it.
---------------------------------------------------------------------------
M.GAME_TOOLTIP = {
  -- The entry methods. true: the getter accepts a secret argument from addon code.
  entries = { SetItemByID = false, SetSpellByID = true, SetMountBySpellID = true, SetToyByItemID = false,
    SetCompanionPet = false },
  reads = { GetOwner = true, IsShown = true, IsVisible = true, GetObjectType = true, GetName = true },
}

function M.GAME_TOOLTIP.Clear(state)
  state.raw:Hide()
  state.owner, state.text, state.lines = nil, nil, {}
end

function M.GAME_TOOLTIP.SetOwner(state, owner)
  M.GAME_TOOLTIP.Clear(state)
  state.raw:ClearAllPoints()
  state.owner = owner
end

function M.GAME_TOOLTIP.Show(state)
  if state.owner ~= nil and state.text ~= nil then state.raw:Show() end
end

--- What an entry method does: `answer` is nil (shown), "none", "stopped" or "error".
function M.GAME_TOOLTIP.Entry(state, name, answer, ...)
  for i = 1, select("#", ...) do
    if not M.GAME_TOOLTIP.entries[name] and _G.issecretvalue and _G.issecretvalue((select(i, ...))) then
      error(name .. ": secret argument refused")
    end
  end
  if answer == "none" then
    M.GAME_TOOLTIP.Clear(state)
    return false
  end
  state.text, state.lines = nil, {}
  if answer == "stopped" then return false end
  if answer == "error" then return nil end
  local words = { name }
  for i = 1, select("#", ...) do words[i + 1] = tostring((select(i, ...))) end
  state.text = table.concat(words, " ")
  M.GAME_TOOLTIP.Show(state)
  return true
end

function M.GAME_TOOLTIP.Finish(after, ok, ...)
  after()
  if not ok then error((...), 0) end
  return ...
end

--- Runs fn(...) with state.before[name] before it and state.after[name] after it.
function M.GAME_TOOLTIP.Hooked(state, name, fn, ...)
  local before, after = state.before[name], state.after[name]
  if before then before() end
  if not after then return fn(...) end
  return M.GAME_TOOLTIP.Finish(after, pcall(fn, ...))
end

--- Records a call of `name`, then does what state.answers says, or `normal(answer, ...)`.
function M.GAME_TOOLTIP.Run(state, name, normal, ...)
  state.calls[#state.calls + 1] = { name, ... }
  local answer = state.answers[name]
  return M.GAME_TOOLTIP.Hooked(state, name, function(...)
    if type(answer) == "function" then return answer(...) end
    if answer == "raise" then error(name .. " raised for the test") end
    return normal(answer, ...)
  end, ...)
end

--- The method Sofabound gets for `key`, or nil.
function M.GAME_TOOLTIP.Method(state, key)
  local T = M.GAME_TOOLTIP
  local function Method(normal)
    return function(self, ...)
      assert(self == state.proxy, key .. ": call it as a method")
      return T.Run(state, key, normal, ...)
    end
  end
  if T.entries[key] ~= nil then
    return Method(function(answer, ...) return T.Entry(state, key, answer, ...) end)
  elseif key == "SetText" then
    return Method(function(_, text)
      local secret = _G.issecretvalue and _G.issecretvalue(text)
      assert(not (secret and state.refusesSecretText), "SetText: secret refused")
      assert(secret or type(text) == "string", "SetText: text must be a string")
      state.text, state.lines = text, {}
    end)
  elseif key == "AddLine" then
    return Method(function(_, text, r, g, b, wrap)
      assert(state.text ~= nil, "AddLine: needs SetText first")
      assert(type(text) == "string", "AddLine: text must be a string")
      state.lines[#state.lines + 1] = { text, r, g, b, wrap }
    end)
  elseif key == "SetOwner" then
    return Method(function(_, owner, anchor)
      assert(type(owner) == "table", "SetOwner: needs a frame")
      assert(anchor == "ANCHOR_NONE", "SetOwner: only ANCHOR_NONE is modeled")
      T.SetOwner(state, owner)
    end)
  elseif key == "ClearAllPoints" or key == "SetPoint" then
    return Method(function(_, ...) state.raw[key](state.raw, ...) end)
  elseif key == "Show" then
    return Method(function() T.Show(state) end)
  elseif key == "Hide" then
    return Method(function() T.Clear(state) end)
  elseif key == "GetOwner" then
    return function(self)
      assert(self == state.proxy, "GetOwner: call it as a method")
      local answer = state.answers.GetOwner
      return T.Hooked(state, key, function()
        if type(answer) == "function" then return answer() end
        if answer == "raise" then error("GetOwner raised for the test") end
        return state.owner
      end)
    end
  elseif T.reads[key] then
    return function() return state.raw[key](state.raw) end
  end
  return nil
end

function M.MakeGameTooltip()
  local T = M.GAME_TOOLTIP
  local state = { calls = {}, lines = {}, answers = {},
    before = {}, after = {}, writes = {}, badCalls = {}, proxy = {} }
  state.raw = RawFrame("Frame", "GameTooltip", _G.UIParent)
  state.raw.frameType, state.raw.shown, state.raw.strata = "GameTooltip", false, "TOOLTIP"
  local container = RawFrame("Frame", "GameTooltipDefaultContainer", _G.UIParent)
  container.shown = false
  container:SetPoint("BOTTOMRIGHT", _G.UIParent, "BOTTOMRIGHT", -9, 85)
  _G.GameTooltip = setmetatable(state.proxy, {
    __index = function(_, key)
      if state.answers[key] == "missing" then return nil end
      local method = T.Method(state, key)
      if method then return method end
      if type(state.raw[key]) ~= "function" then return state.raw[key] end
      return function()
        state.badCalls[#state.badCalls + 1] = key
        error(key .. " called on the shared tooltip; Sofabound must not", 2)
      end
    end,
    __newindex = function(_, key)
      state.writes[#state.writes + 1] = key
      error(tostring(key) .. " written on the shared tooltip; Sofabound must not", 2)
    end,
  })
  _G.GameTooltip_SetDefaultAnchor = function(tooltip, parent)
    assert(tooltip == state.proxy, "GameTooltip_SetDefaultAnchor: not the GameTooltip")
    local answer = state.answers.anchor
    state.calls[#state.calls + 1] = { "anchor", parent }
    return T.Hooked(state, "anchor", function()
      if type(answer) == "function" then return answer(parent) end
      T.SetOwner(state, parent)
      if answer == "raise" then error("anchor raised for the test") end
      state.raw:SetPoint((container:GetPoint(1)), container)
    end)
  end
  function state.Take(owner, text)
    T.SetOwner(state, owner)
    state.text = text
    T.Show(state)
  end
  function state.Vanish() T.Clear(state) end
  M.gameTooltip = state
  return state
end

--- Everything done to the fake tooltip that Sofabound must not do, as a list of strings: writes
--  (including rawset), calls of other functions, and frames, textures or font strings parented or
--  anchored to it.
function M.GameTooltipProblems()
  local state = assert(M.gameTooltip, "GameTooltipProblems: call MakeGameTooltip first")
  local problems = {}
  local function Add(text) problems[#problems + 1] = text end
  for _, key in ipairs(state.writes) do Add("wrote " .. tostring(key)) end
  for _, key in ipairs(state.badCalls) do Add("called " .. key) end
  for key in next, state.proxy do Add("rawset " .. tostring(key)) end
  local function IsTip(region) return region ~= nil and (region == state.proxy or region == state.raw) end
  local function Check(region)
    if IsTip(region.parent) then Add("parented to the tooltip") end
    if IsTip(region.allPoints) then Add("anchored to the tooltip") end
    for _, point in ipairs(region.points) do
      if IsTip(point[2]) then Add("anchored to the tooltip") end
    end
  end
  for _, frame in ipairs(M.frames) do
    Check(frame)
    for _, region in ipairs(frame.textures or {}) do Check(region) end
    for _, region in ipairs(frame.fontStrings) do Check(region) end
  end
  return problems
end

--- Blizzard's minimap (spec 037; opt-in, call it before ADDON_LOADED): a mouse-enabled 198 x 198 frame of
--  type "Minimap" in the LOW strata it gets from MinimapCluster (Blizzard_Minimap/Mainline/Minimap.xml:4, :56).
--  Sofabound sees only a proxy with the four `reads`. Any other method (setters, HookScript) or write
--  (hooksecurefunc writes too) is listed in `problems` and raises. Returns { raw, proxy, problems }.
function M.MakeMinimap()
  local reads = { GetWidth = true, GetCenter = true, GetEffectiveScale = true, IsVisible = true }
  local raw = RawFrame("Frame", nil, _G.UIParent)
  raw.frameType, raw.strata, raw.mouseEnabled = "Minimap", "LOW", true
  raw:SetSize(198, 198)
  raw.stubCenter = { 1000, 600 }
  local problems = {}
  local function Fail(what)
    problems[#problems + 1] = what
    error(what .. " on Minimap; Sofabound must not", 3)
  end
  local proxy = setmetatable({}, {
    __index = function(_, key)
      local value = raw[key]
      if type(value) ~= "function" then return value end
      if reads[key] then return function(_, ...) return value(raw, ...) end end
      return function() Fail("called " .. tostring(key)) end
    end,
    __newindex = function(_, key) Fail("wrote " .. tostring(key)) end,
  })
  _G.Minimap = proxy
  return { raw = raw, proxy = proxy, problems = problems }
end

--- Installs fakes of the controller icon lookup: InputIconTextureState (Normal/Disabled only),
--  InputDeviceIconVariant (Standard 1 / NoShadow 2) and GAMEPAD_STICK_RIGHT_VERTICAL (its value in
--  GamepadConstants.lua), and InputIconTextureSetUtility.GetActiveInputIconButtonTextures(key,
--  variant), which returns made-up atlas names "test-<key>-normal" / "test-<key>-disabled". Like
--  Blizzard's lookup (InputIconTexture.lua: SetInputIconTextureForKey stores a "-flat" copy of each
--  name, inserted before the last dash, as the NoShadow variant; nil means Standard), variant 2
--  gives "test-<key>-flat-normal" / "test-<key>-flat-disabled". Not installed by Reset, so the
--  default is "no icon lookup" (Sofabound's text fallback).
function M.InstallInputIcons()
  _G.InputIconTextureState = { Normal = 1, Disabled = 5 }
  _G.InputDeviceIconVariant = { Standard = 1, NoShadow = 2 }
  _G.GAMEPAD_STICK_RIGHT_VERTICAL = "<right-stick-vertical>"
  _G.InputIconTextureSetUtility = {
    GetActiveInputIconButtonTextures = function(key, variant)
      assert(type(key) == "string", "GetActiveInputIconButtonTextures: key must be a string")
      local flat = variant == 2 and "-flat" or ""
      return { [1] = "test-" .. key .. flat .. "-normal", [5] = "test-" .. key .. flat .. "-disabled" }
    end,
  }
end

---------------------------------------------------------------------------
-- Addon loader
---------------------------------------------------------------------------
--- Returns the files listed in the TOC (.lua and .xml), in load order.
function M.TocFiles()
  local files = {}
  for line in io.lines(TOC_PATH) do
    line = line:gsub("^%s+", ""):gsub("%s+$", "")
    if line ~= "" and not line:match("^#") then
      files[#files + 1] = line
    end
  end
  return files
end

--- Returns the trimmed value of the `## <field>: <value>` TOC line, or nil.
function M.TocMetadata(field)
  for line in io.lines(TOC_PATH) do
    local key, value = line:match("^##%s*([^:]-)%s*:%s*(.-)%s*$")
    if key == field then return value end
  end
  return nil
end

---------------------------------------------------------------------------
-- Settings API (only after M.InstallSettings())
---------------------------------------------------------------------------

local function NewInitializer(kind, name, tooltip, setting)
  local init = { kind = kind }
  local predicates = {}
  function init.GetName() return name end
  function init.GetTooltip() return tooltip end
  function init.GetSetting() return setting end
  function init:GetParentInitializer() return self.parent end
  function init.AddModifyPredicate(_, fn)
    assert(type(fn) == "function", "AddModifyPredicate: predicate must be a function")
    predicates[#predicates + 1] = fn
  end
  function init:SetParentInitializer(parent, predicate)
    assert(parent ~= nil and parent ~= self, "SetParentInitializer: invalid parent")
    self.parent = parent
    if predicate then self:AddModifyPredicate(predicate) end
  end
  function init.EvaluateModifyPredicates()
    for _, fn in ipairs(predicates) do
      if not fn() then return false end
    end
    return true
  end
  return init
end

local function RegisterAddOnSetting(category, variable, variableKey, variableTbl, variableType, name, defaultValue)
  -- Checks all seven slots (ipairs would stop at the first nil). Unlike the client, this doesn't
  -- derive variableType from defaultValue when it's nil: callers pass Settings.VarType explicitly.
  local args = { category, variable, variableKey, variableTbl, variableType, name, defaultValue }
  for i = 1, 7 do
    assert(type(args[i]) ~= "function", "RegisterAddOnSetting: function arguments are not allowed")
  end
  assert(type(variableTbl) == "table", "RegisterAddOnSetting: variableTbl must be a table")
  assert(not M.settingsUI.settings[variable],
    "RegisterAddOnSetting: variable already registered: " .. tostring(variable))
  if variableTbl[variableKey] == nil then variableTbl[variableKey] = defaultValue end
  local callbacks = {}
  local setting = {}
  function setting.GetVariable() return variable end
  function setting.GetVariableType() return variableType end
  function setting.GetName() return name end
  function setting.GetValue() return variableTbl[variableKey] end
  function setting.GetDefaultValue() return defaultValue end -- Blizzard_Setting.lua:249-251
  function setting.SetValueChangedCallback(_, fn)
    assert(type(fn) == "function", "SetValueChangedCallback: callback must be a function")
    callbacks[#callbacks + 1] = fn
  end
  function setting:SetValue(value)
    assert(type(value) == variableType, "SetValue: expected " .. tostring(variableType) .. ", got " .. type(value))
    variableTbl[variableKey] = value
    for _, fn in ipairs(callbacks) do fn(self, value) end
  end
  M.settingsUI.settings[variable] = setting
  return setting
end

-- securecallfunction, for a setting's functions: an error is reported (M.errors) but doesn't reach
-- the caller, which gets nothing back.
local function SettingCall(fn, ...)
  local ok, result = pcall(fn, ...)
  if ok then return result end
  _G.geterrorhandler()(result)
end

--- Blizzard's proxy setting (Blizzard_Setting.lua:66-269 and 326-362; the argument order is
--  Blizzard_Settings.lua:178-180). Registering calls neither function. SetValue reads the current
--  value first. Only a different value is type-checked and passed to setValue, with the setting
--  locked so that a nested SetValue does nothing. The callbacks always run after that.
--  SetValueToDefault ("Defaults", Blizzard_SettingsPanel.lua:459-538) sets the default value the
--  same way, but ignores the lock. Errors in any of these functions are reported, not raised
--  (securecallfunction; CallbackRegistry.lua:184-214). No commit flags, so no pending values.
--  Blizzard also allows a nil type and a function as the name or the default; this refuses them.
--  As with RegisterAddOnSetting above, bad arguments raise here. The client raises inside its
--  attribute handler, and the caller then gets the previous call's result
--  (Blizzard_SettingsInbound.lua:117-123, 213-217 and 271-277), so tests that need that fake it.
local function RegisterProxySetting(category, variable, variableType, name, defaultValue, getValue, setValue)
  assert(type(category) == "table", "RegisterProxySetting: category must be a table")
  assert(type(name) == "string", "RegisterProxySetting: name must be a string")
  assert(type(variable) == "string", "RegisterProxySetting: variable must be a string")
  assert(type(variableType) == "string", "RegisterProxySetting: variableType must be a string")
  assert(defaultValue == nil or type(defaultValue) == variableType,
    "RegisterProxySetting: the default value doesn't match variableType")
  assert(not M.settingsUI.settings[variable],
    "RegisterProxySetting: variable already registered: " .. variable)
  local callbacks, locked = {}, false
  local setting = {}
  function setting.GetVariable() return variable end
  function setting.GetVariableType() return variableType end
  function setting.GetName() return name end
  function setting.GetValue() return SettingCall(getValue) end
  function setting.GetDefaultValue() return defaultValue end
  function setting.SetValueChangedCallback(_, fn)
    assert(type(fn) == "function", "SetValueChangedCallback: callback must be a function")
    callbacks[#callbacks + 1] = fn
  end
  local function Apply(value)
    if setting:GetValue() ~= value then
      assert(type(value) == variableType, "SetValue: expected " .. variableType .. ", got " .. type(value))
      locked = true
      SettingCall(setValue, value)
      locked = false
    end
    for _, fn in ipairs(callbacks) do SettingCall(fn, setting, value) end
  end
  function setting.SetValue(_, value)
    if not locked then Apply(value) end
  end
  function setting.SetValueToDefault()
    if defaultValue == nil then return false end
    Apply(defaultValue)
    return true
  end
  M.settingsUI.settings[variable] = setting
  return setting
end

--- Installs a fake of Blizzard's Settings API (category/layout, add-on and proxy settings,
--  checkbox, section header, parent initializers, OpenToCategory). There are no dropdowns: the
--  settings page must not use them (spec 023). Tests can remove any function (set it to nil).
--  Faithful where the client is strict: RegisterAddOnSetting rejects function arguments, a
--  non-table variableTbl and duplicate variables, and writes the default only into a nil slot.
--  Not installed by Reset, so the default is "the Settings API is missing". Assertions go through M.settingsUI.
function M.InstallSettings()
  local nextId = 0
  _G.Settings = {
    VarType = { Boolean = "boolean", String = "string", Number = "number" },
    Default = { True = true, False = false },
    RegisterVerticalLayoutCategory = function(name)
      nextId = nextId + 1
      local id = nextId
      local category = {}
      function category.GetID() return id end
      function category.GetName() return name end
      local layout = { initializers = {} }
      function layout:AddInitializer(init) self.initializers[#self.initializers + 1] = init end
      category.layout = layout
      M.settingsUI.categories[#M.settingsUI.categories + 1] = category
      return category, layout
    end,
    RegisterAddOnCategory = function(category)
      M.settingsUI.addOnCategories[#M.settingsUI.addOnCategories + 1] = category
    end,
    RegisterAddOnSetting = RegisterAddOnSetting,
    RegisterProxySetting = RegisterProxySetting,
    CreateCheckbox = function(category, setting, tooltip)
      assert(setting:GetVariableType() == "boolean", "CreateCheckbox: setting must be boolean")
      local init = NewInitializer("checkbox", setting:GetName(), tooltip, setting)
      category.layout:AddInitializer(init)
      return init
    end,
    GetSetting = function(variable) return M.settingsUI.settings[variable] end,
    OpenToCategory = function(id, scrollTo)
      M.settingsUI.opened[#M.settingsUI.opened + 1] = { id = id, scrollTo = scrollTo, inCombat = M.inCombat }
    end,
  }
  _G.CreateSettingsListSectionHeaderInitializer = function(name, tooltip)
    return NewInitializer("header", name, tooltip)
  end
  -- Like Blizzard_SettingControls.lua: addSearchTags must not be nil (the client asserts it); true
  -- adds the name and button text as search tags. The control later sets buttonClick as its
  -- button's OnClick, so init:Click() calls it as (button, "LeftButton", false).
  _G.CreateSettingsButtonInitializer = function(name, buttonText, buttonClick, tooltip, addSearchTags)
    assert(addSearchTags ~= nil, "CreateSettingsButtonInitializer: addSearchTags must not be nil")
    local init = NewInitializer("button", name, tooltip)
    init.data = { name = name, buttonText = buttonText, buttonClick = buttonClick, tooltip = tooltip }
    init.searchTags = addSearchTags and { name, buttonText } or {}
    local button = RawFrame("Button", nil, nil)
    function init.Click() return buttonClick(button, "LeftButton", false) end
    return init
  end
  -- Blizzard's Options window (Blizzard_SettingsPanel.xml): a hidden top-level frame, strata HIGH.
  -- Its OnHide (Flush, SaveBindings in the client) is only counted here. HasUnappliedSettings()
  -- (SettingsPanelMixin: a modified setting waiting for Apply) returns panel.unapplied (a boolean).
  local panel = RawFrame("Frame", "SettingsPanel", nil)
  panel.shown = false
  panel.unapplied = false
  function panel:HasUnappliedSettings() return self.unapplied == true end
  panel:SetFrameStrata("HIGH")
  panel.scripts.OnHide = function() M.settingsPanelHides = M.settingsPanelHides + 1 end
  -- Its two tabs are a radio group starting on GameTab: a click selects the tab and deselects the other, and a click
  -- on the selected one changes nothing. Clicks are logged in panel.clicks (the tab's key), and those outside a
  -- secure click counted in panel.insecureClicks. InputBlocker is shown only while a key binding is awaited.
  panel.clicks, panel.insecureClicks = {}, 0
  local tabKeys = { "GameTab", "AddOnsTab" }
  for _, key in ipairs(tabKeys) do
    local tab = RawFrame("Button", nil, panel)
    tab.selected = key == "GameTab"
    function tab:IsSelected() return self.selected end
    tab.scripts.OnClick = function(self)
      panel.clicks[#panel.clicks + 1] = key
      if not M.inSecureClick then panel.insecureClicks = panel.insecureClicks + 1 end
      for _, other in ipairs(tabKeys) do panel[other].selected = panel[other] == self end
    end
    panel[key] = tab
  end
  panel.InputBlocker = RawFrame("Frame", nil, panel)
  panel.InputBlocker.shown = false
end

--- Resets stubs and loads every TOC file. Does NOT fire ADDON_LOADED.
-- opts.savedVariables: table of SavedVariables globals to pre-populate.
-- opts.beforeLoad: function run after the reset, before any addon file loads (e.g. to replace a
-- global that a file caches as a local at load time).
-- opts.skipFiles: set of TOC files that don't load, e.g. { ["CameraHold.xml"] = true }.
function M.LoadAddon(opts)
  opts = opts or {}
  M.Reset()
  for name, value in pairs(opts.savedVariables or {}) do
    _G[name] = value
  end
  if opts.beforeLoad then opts.beforeLoad() end
  local ns = {}
  for _, file in ipairs(M.TocFiles()) do
    local skip = opts.skipFiles and opts.skipFiles[file]
    if file:find("%.xml$") and not skip then
      local handle = assert(io.open("Sofabound/" .. file, "r"))
      local text = handle:read("*a")
      handle:close()
      M.LoadXML(text)
    elseif not skip then
      local chunk = assert(loadfile("Sofabound/" .. file))
      chunk(ADDON_NAME, ns)
    end
  end
  return ns
end

--- LoadAddon + fire ADDON_LOADED, i.e. the addon as it is after login.
function M.LoadAndInit(opts)
  local ns = M.LoadAddon(opts)
  M.FireEvent("ADDON_LOADED", ADDON_NAME)
  return ns
end

--- Changes the setting `id` (SettingsData's row ids) as the Settings window does: saves it, then calls its
--  module. False, with nothing called, when it's greyed or already has that value.
function M.SetSetting(ns, id, value)
  for _, page in ipairs(ns.SettingsData.Pages()) do
    for _, row in ipairs(page.rows) do
      if row.id == id then return ns.SettingsData.Set(row, value) end
    end
  end
  error("no setting " .. id)
end

M.ADDON_NAME = ADDON_NAME
return M
