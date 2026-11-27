-- luacheck config: Lua 5.1 plus the WoW globals Couchcraft is allowed to touch.
std = "lua51"
max_line_length = 120
exclude_files = { ".luarocks", "lua_modules" }

-- Globals the addon may create or assign (SavedVariables, slash command registration).
globals = {
  "CouchcraftDB",
  "CouchcraftCharDB",
  "SLASH_COUCHCRAFT1",
  "SLASH_COUCHCRAFT2",
  SlashCmdList = { fields = { "COUCHCRAFT" } },
}

-- WoW API the addon may read. Add new APIs here as code starts using them;
-- an unknown global is a lint error, which catches typos and accidental globals.
read_globals = {
  -- Blizzard's strings for the Buy dialog's button texts: footer label fallbacks (spec 007). Read
  -- as plain globals at call time and checked to be non-empty, non-secret strings.
  "AUCTION_HOUSE_DIALOG_BUY_NOW",
  "bit",
  "C_AddOns",
  "C_ChatInfo",
  -- C_GamePad.GetDeviceMappedState / StickIndexToConfigName: ring stick index (spec 008).
  "C_GamePad",
  "C_InputInterfaceStyle",
  "C_Item",
  "C_Spell",
  -- C_SpellBook.IsSpellKnown: greys ring slices for unknown spells (spec 008); read at call time.
  "C_SpellBook",
  -- C_Texture.GetAtlasInfo: footer background check (spec 007); checked to be a function before use.
  "C_Texture",
  "C_Timer",
  "CANCEL", -- footer label fallback (spec 007, see AUCTION_HOUSE_DIALOG_BUY_NOW)
  "ClearOverrideBindings",
  "CreateFrame",
  "CreateSettingsListSectionHeaderInitializer",
  "DEFAULT_CHAT_FRAME",
  "Enum",
  "EventRegistry",
  "GamepadMode",
  -- GetBindingAction(key, checkOverride): used by Forever-era Blizzard code but not in the
  -- generated API docs; AHBuyConfirm checks it is a function before calling it (spec 006).
  "GetBindingAction",
  "GetBuildInfo",
  "GetTime",
  -- GetUIPanel(key): read-only check for an open UI panel; closes open rings (spec 008).
  "GetUIPanel",
  "hooksecurefunc",
  "InCombatLockdown",
  "InputIconTextureSetUtility",
  "InputIconTextureState",
  -- IsAnyBagOpen(): read-only check for open bags; closes open rings (spec 008).
  "IsAnyBagOpen",
  "issecretvalue",
  "OKAY", -- footer label fallback (spec 007, see AUCTION_HOUSE_DIALOG_BUY_NOW)
  -- RegisterStateDriver: closes rings on death/vehicle/pet battle from secure code (spec 008).
  "RegisterStateDriver",
  -- SecureHandler*: the ring's shared secure header, snippets and framerefs (spec 008).
  "SecureHandlerExecute",
  "SecureHandlerSetFrameRef",
  "SecureHandlerWrapScript",
  "SetOverrideBindingClick",
  "Settings",
  "strsplit",
  "strtrim",
  "tinsert",
  "tremove",
  "UIParent",
  -- UISpecialFrames: Blizzard's list of Escape-closable frame names, read only to close open rings
  -- (spec 008). Couchcraft never adds to it.
  "UISpecialFrames",
  "UnitName",
  "wipe",
  -- WorldMapFrame:IsShown(): read-only check for the open map; closes open rings (spec 008).
  "WorldMapFrame",
}

files["tests/"] = {
  std = "+busted",
  -- Tests install and reset WoW API stubs as globals.
  allow_defined_top = true,
  -- table.wipe: the stubs install it for Blizzard's TabIndicators.lua (loaded from the export).
  globals = { "_G", table = { fields = { "wipe" } } },
  ignore = { "111", "112", "121", "122" },
}
