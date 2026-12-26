-- luacheck config: Lua 5.1 plus the WoW globals Sofabound is allowed to touch.
std = "lua51"
max_line_length = 120
exclude_files = { ".luarocks", "lua_modules" }

-- Globals the addon may create or assign (SavedVariables, slash command registration).
globals = {
  "SofaboundDB",
  "SofaboundCharDB",
  "Sofabound_OnAddonCompartmentClick", -- Blizzard's addon menu calls it by its TOC name (spec 038 F3)
  "SLASH_SOFABOUND1",
  "SLASH_SOFABOUND2",
  SlashCmdList = { fields = { "SOFABOUND" } },
}

-- WoW API the addon may read. Add new APIs here as code starts using them;
-- an unknown global is a lint error, which catches typos and accidental globals.
read_globals = {
  -- The X footer's labels (spec 034), read at call time and checked to be non-empty, non-secret
  -- strings: the button texts
  -- (Blizzard_AuctionHouseUI/Shared/Blizzard_AuctionHouseCommoditiesBuyFrame.xml:61, SharedTemplates.xml:153,
  -- SellFrame.xml:259) and the quantity box's label (CommoditiesBuyFrame.xml:45, SellFrame.xml:232).
  "AUCTION_HOUSE_BUY_BUTTON",
  "AUCTION_HOUSE_BUYOUT_BUTTON",
  "AUCTION_HOUSE_POST_BUTTON",
  "AUCTION_HOUSE_QUANTITY_LABEL",
  "bit",
  "C_AddOns",
  -- C_ChatInfo.PerformEmote(token) (ChatInfoDocumentation.lua: HasRestrictions, returns success): plays an
  -- emote slice (Ring.lua's Ring.PerformPickedEmote, spec 030) and thanks a player for a buff
  -- (BuffThanks.lua, always with a name, spec 040). Only those two use it, under pcall (tests/static_spec.lua).
  "C_ChatInfo",
  -- C_Cursor.GetCursorItem() (CursorDocumentation.lua:11-19: an ItemLocation, or nothing): the item on
  -- the cursor, only checked for being there (spec 034). Read at call time under pcall, only in
  -- AHSellPlace.lua.
  "C_Cursor",
  -- C_PartyInfo.IsGUIDInGroup(guid): whether a buff's caster is in the group (spec 040, BuffThanks.lua).
  "C_PartyInfo",
  -- Blizzard's AH popup names (Blizzard_AuctionHouseUI/Shared/Blizzard_AuctionHouseFrame.lua:131-137),
  -- each checked with StaticPopup_Visible(name) (Blizzard_StaticPopup/StaticPopup.lua:179-181), and
  -- the multisell progress frame (Blizzard_AuctionHouseUI/Mainline/Blizzard_AuctionHouseMultisell.xml:4),
  -- only its IsShown(). Read only, at call time, under pcall: in AHSearchShortcuts.lua (spec 028),
  -- AHSellPlace.lua and AHXShortcuts.lua (spec 034), which do nothing while one is shown.
  "AUCTION_HOUSE_STATIC_POPUPS",
  "StaticPopup_Visible",
  -- What's New waits while a pop-up or Blizzard's own What's New window is shown (spec 041): StaticPopup.lua:1051, and
  -- Blizzard_SplashFrame, which may not load on Forever. Only WhatsNewLogin.lua reads them, at call time, under pcall.
  "StaticPopup_IsAnyDialogShown",
  "SplashFrame",
  "AuctionHouseMultisellProgressFrame",
  -- C_Container.GetContainerNumSlots / GetContainerItemID: `/sofa ring add <name>` bag lookup (spec 008).
  "C_Container",
  -- C_CVar.GetCVar / SetCVar (CVarDocumentation.lua): RingFlick.lua's one CVar,
  -- GamePadStickAxisButtons (spec 026). Only that file names it (tests/static_spec.lua); read at call
  -- time, under pcall, out of combat only.
  "C_CVar",
  -- C_GamePad.GetDeviceMappedState / StickIndexToConfigName: ring stick index (spec 008).
  "C_GamePad",
  "C_InputInterfaceStyle",
  "C_Item",
  -- C_Macro.GetSelectedMacroIcon(index): the ring macro's chosen icon, to tell Sofabound's icon from
  -- the player's (spec 009). In the export's generated docs; unverified on Forever, so it's checked
  -- to be a function at call time and GetMacroInfo's icon is the fallback.
  "C_Macro",
  -- Collections, read only (spec 015; no Set* function is ever called, see tests/static_spec.lua).
  -- C_MountJournal.GetMountIDs / GetMountInfoByID / GetMountFromSpell: MountJournalDocumentation.lua.
  "C_MountJournal",
  -- C_PetJournal.GetOwnedPetIDs / PetIsSummonable: PetJournalInfoDocumentation.lua; GetPetInfoByPetID,
  -- GetPetInfoBySpeciesID, PetIsRevoked, PetIsFavorite, GetPetCooldownByGUID: used by
  -- Blizzard_Collections/Classic/Blizzard_PetCollection.lua (loaded on camelot).
  "C_PetJournal",
  -- C_ToyBox.GetNumFilteredToys / GetToyFromIndex / GetToyInfo / GetNumLearnedDisplayedToys: used by
  -- Blizzard_Collections/Classic/Blizzard_ToyBox.lua and (GetToyInfo) the always-loaded
  -- Blizzard_FrameXML/Mainline/AlertFrameSystems.lua. Not in the generated docs. IsToyUsable appears
  -- nowhere in the export: checked to be a function at call time.
  "C_ToyBox",
  -- C_ToyBoxInfo.IsUsingDefaultFilters: ToyBoxInfoDocumentation.lua (the Toys tab's filter note).
  "C_ToyBoxInfo",
  "C_Spell",
  -- C_SpellBook.IsSpellKnown: greys ring slices for unknown spells (spec 008); read at call time.
  -- PickupSpellBookItem(slot, bank) and GetSpellBookItemInfo(slot, bank) (SpellBookDocumentation.lua):
  -- pick a held pet action or flyout up again, and name it (spec 033, RingBarActions.lua).
  "C_SpellBook",
  -- C_Texture.GetAtlasInfo: footer background check (spec 007); checked to be a function before use.
  "C_Texture",
  "C_Timer",
  -- C_XMLUtil.GetTemplateInfo: checks that the camera hold's templates exist (spec 023;
  -- XMLUtilDocumentation.lua), only in CameraHold.lua. Read at call time, under pcall.
  "C_XMLUtil",
  -- Constants.MacroConsts.MAX_ACCOUNT_MACROS / MAX_CHARACTER_MACROS: where character macros start
  -- and how many there can be, for `/sofa ring macro` (specs 008, 009); fallbacks 120 and 30.
  "Constants",
  "ClearOverrideBindings",
  "CreateFrame",
  -- CreateMacro / EditMacro / GetNumMacros / PickupMacro (required) and GetMacroIndexByName /
  -- GetMacroInfo (either one finds the existing macro): `/sofa ring macro` (spec 008), now a
  -- character macro whose icon follows slice 1 (spec 009); checked to be functions at call time.
  -- GetMacroIndexByName isn't in the export (unverified on Forever); it's used only when it answers
  -- inside the character range, otherwise the character macros are scanned with GetMacroInfo.
  -- Account macros are only looked up (to mention a v0.6.0 leftover), never written.
  "CreateMacro",
  -- CreateSettingsButtonInitializer(name, buttonText, buttonClick, tooltip, addSearchTags): the "Open
  -- Settings" button on our page in Options > AddOns (spec 038; Blizzard_SettingControls.lua). Called under
  -- pcall; addSearchTags is passed as an explicit false (Blizzard asserts non-nil).
  "CreateSettingsButtonInitializer",
  "DEFAULT_CHAT_FRAME",
  -- DeleteMacro(index): deletes this character's ring macro when its ring is deleted (spec 011);
  -- Blizzard_MacroUI.lua's delete button calls it. Checked to be a function at call time and only
  -- ever given an index in the character range.
  "DeleteMacro",
  "EditMacro",
  "Enum",
  "EventRegistry",
  -- GamepadMainActionBarFrame: Blizzard's gamepad action bars (Blizzard_GamepadActionBars/
  -- MainActionBarFrame.xml:3). Only three files name it, and tests/static_spec.lua bans everything
  -- else: RingFlyoutButton.lua finds the tapped button with guarded reads (spec 023), RingBarWatch.lua
  -- wraps the clicks of the 32 buttons on the four main bars (spec 023), and RingBarReader.lua reads
  -- the active bar's storage slots and the page (spec 033).
  "GamepadMainActionBarFrame",
  "GamepadMode",
  -- GameTooltip (Blizzard_GameTooltip/Mainline/GameTooltip.xml:249) and GameTooltip_SetDefaultAnchor
  -- (Blizzard_SharedXML/SharedTooltipTemplates.lua:87): the selected flyout entry's tooltip (spec 023).
  -- Only RingFlyoutTooltip.lua names them, and RingEditorTooltip.lua (spec 033) the first. Both call only
  -- the tooltip's public methods, under pcall (tests/static_spec.lua).
  "GameTooltip",
  "GameTooltip_SetDefaultAnchor",
  -- GetBindingAction(key, checkOverride): used by Forever-era Blizzard code but not in the
  -- generated API docs; AHBuyConfirm (spec 006) and the ring editor's key poll (spec 011) check it
  -- is a function before calling it.
  "GetBindingAction",
  -- GetBindingKey(command, 1): not in the generated docs; ActionBarEditFrame.lua:95 calls it like this.
  -- The keys of the 8 gamepad action buttons (spec 033, RingEditorPlace.lua only), under pcall.
  "GetBindingKey",
  "GetBuildInfo",
  -- GetCVarNumberOrDefault(name) (Blizzard_SharedXMLBase/CvarUtil.lua, the reader Blizzard's
  -- smart navigation uses) and GetCVar(name) (CVarDocumentation.lua) as its fallback: ScrollList's
  -- right-stick top speed, the CVar SmartNavigationScrollSpeed (spec 020). Read only, each checked to
  -- be a function and called under pcall; a built-in default when neither answers. ChoiceBox reads
  -- GamepadFocusStateColor and GamepadFocusStateOpacity with GetCVar the same way (spec 023).
  "GetCVar",
  "GetCVarNumberOrDefault",
  -- geterrorhandler(): Core reports a listener's error to it and runs the event's other listeners.
  "geterrorhandler",
  "GetMacroIndexByName",
  -- GetProfessions() -> prof1, prof2, firstAid, fishing, cooking on Forever, and
  -- GetProfessionInfo(index) -> name, texture, rank, maxRank, numSpells, spellOffset, skillLine, …:
  -- Blizzard_ProfessionsBook/Camelot/Blizzard_ProfessionsBook.lua (spec 015).
  "GetProfessions",
  "GetProfessionInfo",
  "GetMacroInfo",
  "GetNumMacros",
  -- The player's known druid forms and their spell IDs (Blizzard_ActionBar/Shared/StanceBar.lua:62-70). With
  -- UnitClass, read only in RingForms.lua, at call time, under pcall (spec 044).
  "GetNumShapeshiftForms",
  "GetShapeshiftFormInfo",
  "GetTime",
  -- HideUIPanel(SettingsPanel): the "Open Settings" button closes the Options window before opening
  -- the Settings window (specs 011, 038, user decisions). Only Settings.lua calls it.
  "HideUIPanel",
  "hooksecurefunc",
  "InCombatLockdown",
  "InputIconTextureSetUtility",
  "InputIconTextureState",
  -- InputDeviceIconVariant (NoShadow = the "-flat-" icons) and GAMEPAD_STICK_RIGHT_VERTICAL: read
  -- by ScrollList for the right-stick hint on the thumb (spec 020); fallbacks when missing.
  "InputDeviceIconVariant",
  "GAMEPAD_STICK_RIGHT_VERTICAL",
  -- IsKeyDown(key) (InputDocumentation.lua:115; the result can be nil): closes an open ring after
  -- another controller button is released (spec 023, Rings.lua, for RingPress.KEYS), and tells which
  -- triggers are held at a press while placing a ring (spec 033, RingEditorPlace.lua), keeps
  -- AHXShortcuts.lua from binding X while it's held (spec 034), and times the D-pad's hand-over and repeat in
  -- FlightList.lua (spec 039). Only those four use it, out of combat.
  -- Read at call time, checked to be a function and called under pcall.
  "IsKeyDown",
  "issecretvalue",
  -- Minimap (Blizzard_Minimap/Mainline/Minimap.xml): the parent of Sofabound's minimap button (spec 037).
  -- Only MinimapButton.lua names it, and only reads its width, centre and scale: no setters, no hooks.
  "Minimap",
  -- Blizzard colour objects; the ring labels read them through _G at call time (spec 014).
  "NORMAL_FONT_COLOR",
  "DISABLED_FONT_COLOR",
  -- The Settings window's greyed labels and page title font (spec 038, SettingsWindow.lua;
  -- Blizzard_SettingControls.lua:310, Blizzard_Fonts_Shared/Shared/FontStyles.xml:215). Read only, at call
  -- time, with fallbacks.
  "GRAY_FONT_COLOR",
  "GameFontHighlightHuge",
  -- More color objects, in ChoiceBox.lua (spec 023) and, for HIGHLIGHT_FONT_COLOR, ControllerUI.lua
  -- (spec 034, the armed label): ChoiceBox's list text, with NORMAL_FONT_COLOR (Blizzard_Menu/
  -- MenuTemplates.lua:483-557), and its pointer's tint (Blizzard_GamepadSmartNavigation/
  -- SmartNavigation.xml:35). Their values aren't in the export. Read only, at call time, under
  -- pcall, with fallbacks.
  "HIGHLIGHT_FONT_COLOR",
  "VERY_LIGHT_GRAY_COLOR",
  "GAMEPAD_SMARTNAV_CURSOR_COLOR",
  -- NUM_BAG_SLOTS: last bag index for the `/sofa ring add <name>` bag scan (spec 008); fallback 4.
  "NUM_BAG_SLOTS",
  -- Worn gear for the picker's Gear list (spec 031, RingPicker.lua only; read at call time, called under
  -- pcall). GetInventoryItemID("player", slot): an old global, called like this in the export's
  -- Blizzard_BoostTutorial/Blizzard_TutorialLogic.lua:1149. INVSLOT_FIRST_EQUIPPED / INVSLOT_LAST_EQUIPPED
  -- (1 and 19): Blizzard_FrameXMLBase/Constants.lua:136 and :155; 1..19 is the fallback.
  "GetInventoryItemID",
  "INVSLOT_FIRST_EQUIPPED",
  "INVSLOT_LAST_EQUIPPED",
  -- PetHasActionBar(): not in the generated docs; Blizzard_GamepadActionBars/ActionBindingUtil.lua:295
  -- checks it before a pet action is unbound. Only in RingBarActions.lua (spec 033), under pcall.
  "PetHasActionBar",
  "PickupMacro",
  -- PlaySound(SOUNDKIT.<name>): the ring editor's and the Settings window's sounds, only in RingEditorArt.lua
  -- (IG_MAINMENU_OPTION_CHECKBOX_ON and _OFF, the windows' IG_CHARACTER_INFO_OPEN and _CLOSE). Both are read at
  -- call time and checked to exist.
  "PlaySound",
  -- Dismount(): PlayerScriptDocumentation.lua, what /dismount calls. Only in Ring.lua, read at call time.
  "Dismount",
  -- Emote globals (spec 030): read only, at call time, only in RingEmotes.lua (and its readers).
  -- EmoteList and TextEmoteSpeechList: Blizzard_ChatFrameBase/Mainline/ChatEmoteConstants.lua:2 and 28;
  -- MAXEMOTEINDEX: same file, line 323. The EMOTEn_TOKEN / EMOTEn_CMD1 names are read through _G with
  -- a built key, so they aren't listed. UnitFactionGroup("player"): ChatFrameMenuButton.lua:104.
  "EmoteList",
  "TextEmoteSpeechList",
  "MAXEMOTEINDEX",
  "UnitFactionGroup",
  -- PlayerHasToy(itemID): Blizzard_Collections/Classic/Blizzard_ToyBox.lua (spec 015), read at call time.
  "PlayerHasToy",
  -- RegisterStateDriver: closes rings on death/vehicle/pet battle from secure code (spec 008).
  "RegisterStateDriver",
  -- SecureHandler*: the ring's shared secure header, snippets and framerefs (spec 008).
  "SecureHandlerExecute",
  "SecureHandlerSetFrameRef",
  "SecureHandlerWrapScript",
  "SetOverrideBindingClick",
  "Settings",
  "SOUNDKIT",
  -- SmartNavigation: Blizzard's controller cursor frame (Blizzard_GamepadSmartNavigation/
  -- SmartNavigation.xml:59). Only in StickScroll.lua (spec 021), for four uses: the reads
  -- GetCurrentButton() (SmartNavigation.lua:1825) and GetActiveFrame() (:1874-1878) under pcall and
  -- the rightStickScrolling field (:126, :300-315), and the SecureHelper-wrapped setter
  -- SetScrollFrameForFrame (:1017-1030), called under pcall and only out of combat. Also in
  -- AHSearchShortcuts.lua (spec 028) for the one SecureHelper-wrapped setter
  -- SetTargetButtonForFrame (:1004-1015), in exactly three bare lines
  -- (the AH frame with its search box, its Filter button, or nil), under pcall and only out of combat.
  -- Also in AHSellPlace.lua (spec 034) for the same setter in exactly three bare lines (the AH frame with
  -- the sell panel's ItemDisplay, its PriceInput.MoneyInputFrame.GoldBox, or nil), and in AHXShortcuts.lua
  -- (spec 034) in exactly two (the AH frame with a panel's QuantityInput.InputBox, or nil), under pcall and
  -- only out of combat. Also in FlightList.lua (spec 039) in exactly two (the flight map with a point, or nil),
  -- the same way, and in one line that checks the setter exists. Every other use is banned (tests/static_spec.lua).
  "SmartNavigation",
  -- The SecureHelper-wrapped setter (Blizzard_GamepadSmartNavigation/Utility.lua:46). Only in WindowFocus.lua,
  -- once per Sofabound window, under pcall and out of combat (spec 038 F1).
  "SmartNavigation_MarkFrameIgnored",
  -- C_RestrictedActions: read only, IsAddOnRestrictionActive(Enum.AddOnRestrictionType.Combat)
  -- under pcall right before StickScroll.lua's smart-navigation setter call (spec 021) and
  -- AHSearchShortcuts.lua's, AHSellPlace.lua's and AHXShortcuts.lua's target setter calls (specs 028, 034), and in
  -- WindowFocus.lua, whose Locked FlightList.lua asks before its own (spec 039): the check
  -- Blizzard's SecureHelper validator makes (SecureHelper.lua:14-15, :26-28;
  -- RestrictedActionsDocumentation.lua:55-68). Skipped when missing.
  "C_RestrictedActions",
  -- SettingsPanel: Blizzard's Options window, read (IsShown) and hidden by the "Open Settings"
  -- button (spec 038). Only Settings.lua names it.
  "SettingsPanel",
  -- Cursor and pointer reads for mouse drag and drop (spec 018), only in RingEditorDrag.lua, except
  -- GetCursorInfo, which RingBarActions.lua also reads to hold an action (spec 033), and
  -- GetCursorPosition, which ScrollList.lua and MinimapButton.lua (spec 037) read for their own drags:
  -- GetCursorInfo (GameCursorDocumentation.lua:74; the returns follow Blizzard's own readers,
  -- SharedUIPanelTemplates.lua:1946-1964), GetCursorPosition and IsMouseButtonDown
  -- (InputDocumentation.lua:30, :185).
  "GetCursorInfo",
  "GetCursorPosition",
  "IsMouseButtonDown",
  -- The flight master's points (spec 039, FlightListData.lua only; read at call time). None is
  -- in the generated docs: Blizzard_UIPanels_Game/Shared/TaxiFrame.lua uses them. TakeTaxiNode is never used.
  "NumTaxiNodes",
  "TaxiNodeGetType",
  "TaxiNodeName",
  "GetNumRoutes",
  "TaxiNodeCost",
  -- The flight list's panel (spec 039, FlightListPanel.lua only). TaxiFrame (Blizzard_UIPanels_Game/Shared/
  -- TaxiFrame.xml:25) is only anchored to, and FlightList.lua asks whether it's visible. The rest are read at call time for prices and "You are here":
  -- MoneyFormatterUtil.FormatMoney (Blizzard_SharedXML/MoneyFormatter.lua:224) with GameTooltipMoneyFormat
  -- (Blizzard_GameTooltip/Shared/GameTooltipConstants.lua:6), else GetMoneyString (FormattingUtil.lua:72).
  "TaxiFrame",
  "MoneyFormatterUtil",
  "GameTooltipMoneyFormat",
  "GetMoneyString",
  "GREEN_FONT_COLOR",
  "strsplit",
  "strtrim",
  "tinsert",
  "tremove",
  "UIParent",
  -- Gamepad action bar slots (specs 016, 033), only in RingBarActions.lua:
  -- C_GamepadUI.GetFirstGamepadActionStorageSlotIndex / IsValidGamepadActionStorageSlotIndex /
  -- GetFirstGamepadPetActionStorageSlotIndex
  -- (GamepadUIDocumentation.lua), C_ActionBar.GetActionTexture / GetActionText (ActionBarFrameDocumentation.lua; the
  -- plain global is only a deprecation fallback, Blizzard_DeprecatedActionBar), ClearCursor
  -- (GameCursorDocumentation.lua). PlaceAction / PickupAction / GetActionInfo aren't in the generated
  -- docs; Blizzard_ActionBar/Shared/ActionButton.lua and Blizzard_GamepadActionBars use them the
  -- same way. UIErrorsFrame:AddMessage(text, RED_FONT_COLOR:GetRGB()) as Blizzard's gamepad bar does
  -- (Blizzard_UIErrorsFrame; read-only use, no hooks). All read at call time and checked first.
  -- ClearCursor is also called by RingEditorDrag.lua. No AH module may call it (spec 034).
  "C_ActionBar",
  "C_GamepadUI",
  "ClearCursor",
  "GetActionInfo",
  "PickupAction",
  "PlaceAction",
  "RED_FONT_COLOR",
  "UIErrorsFrame",
  -- Names for flyout, outfit and equipment set slots (spec 016 fix), only in
  -- RingBarActions.lua, read only: the global GetFlyoutInfo (Blizzard's action bars call it:
  -- Blizzard_ActionBar/Shared/SpellFlyout.lua, Blizzard_GamepadActionBars/ActionBarButton.lua) with
  -- C_Flyout.GetFlyoutInfo (FlyoutDocumentation.lua) as fallback, C_TransmogOutfitInfo.GetOutfitInfo
  -- (TransmogOutfitInfoDocumentation.lua), C_EquipmentSet.GetEquipmentSetInfo
  -- (EquipmentManagerDocumentation.lua). All checked to be functions at call time and pcalled.
  -- C_EquipmentSet.GetEquipmentSetID(name) and PickupEquipmentSet(setID) (same docs) pick a held set
  -- up again (spec 033).
  "C_EquipmentSet",
  "C_Flyout",
  "C_TransmogOutfitInfo",
  "GetFlyoutInfo",
  -- UISpecialFrames: Blizzard's list of Escape-closable frame names. Only WindowParts.lua uses it: it adds
  -- the names of the editor's window (spec 011), the Place panel (spec 033), the Settings window (spec 038)
  -- and What's New (spec 041), once each. All are unprotected. No ring frame is ever added, and it no longer closes rings (spec 025).
  "UISpecialFrames",
  "UnitName",
  -- Spec 040, only in BuffThanks.lua: C_UnitAuras' GetAuraDataByAuraInstanceID and GetAuraCasterGUID read the
  -- player's buffs, UnitGUID("player") tells the player's own, GetPlayerInfoByGUID names the caster, and
  -- canaccesstable says whether a table's fields can be read.
  "C_UnitAuras",
  "canaccesstable",
  "GetPlayerInfoByGUID",
  "UnitClass", -- RingForms.lua (spec 044)
  "UnitGUID",
  "wipe",
}

files["tests/"] = {
  std = "+busted",
  -- Tests install and reset WoW API stubs as globals.
  allow_defined_top = true,
  -- table.wipe: the stubs install it for Blizzard's TabIndicators.lua (loaded from the export).
  globals = { "_G", table = { fields = { "wipe" } } },
  ignore = { "111", "112", "121", "122" },
}

-- The window-signal stubs (GetUIPanel, IsAnyBagOpen) stay in wow_stubs.lua, and stubs_spec.lua still
-- tests them, but the addon no longer reads either (spec 025 removed the ring window check).
files["tests/stubs_spec.lua"] = {
  read_globals = { "GetUIPanel", "IsAnyBagOpen" },
}
