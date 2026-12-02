-- The "Use ring entries by flicking the right stick" option (spec 026): whether flick is active, the
-- game setting it needs, and telling Ring.lua.
--
-- What the option does: while flick is active, an open ring or flyout binds the right stick's
-- direction keys (PADRSTICKUP/DOWN/LEFT/RIGHT) to its flick button, so pushing the stick toward an
-- entry and letting go uses it (the binding and the snippets are Ring.lua's). Those keys only fire
-- while the game's GamePadStickAxisButtons setting (a CVar, default "0") is "1", so this file keeps
-- it on while flick is active, and puts the player's own value back when it stops being active.
--
-- Active (user decision 2026-12-02): the option is on (SofaboundDB.ringFlick isn't false) and
-- rings are on (Rings.IsEnabled) and available on this client (Rings.IsAvailable). Rings is looked
-- up at call time; a missing module or function means not active. RingFlick.IsActive only reads, so
-- it's safe any time.
--
-- RingFlick.Refresh is the one entry point. It re-evaluates "active" and applies it: active, Ensure
-- the CVar and Ring.SetFlickEnabled(true); not active, Restore the CVar and
-- Ring.SetFlickEnabled(false). It's idempotent, so calling it more often than needed is harmless
-- (Blizzard also calls the option's callback with an unchanged value, e.g. "Defaults"). It runs on:
-- init, VARIABLES_LOADED, PLAYER_ENTERING_WORLD (login and reload), the option's callback
-- (RingFlick.SettingsChanged, from Settings.lua), PLAYER_REGEN_ENABLED when one is pending, and
-- Rings.lua whenever rings' on/off state or availability changes (the applied path of
-- Rings.SettingsChanged, the end of its Init and TurnOff). After a login or reload in combat, Rings'
-- deferred Init calls Refresh itself, so the result doesn't depend on which PLAYER_REGEN_ENABLED
-- listener runs first.
--
-- The CVar rules (spec 026 section 2):
--  * Ensure (active): read the CVar. If it isn't "1", save the value read in
--    SofaboundDB.flickCVarRestore only if nothing is saved yet, then set it to "1". If it's already
--    "1", save nothing. A player who sets it back to "0" gets it turned on again at the next login or
--    reload; the first saved value stays.
--  * Restore (not active): if a value is saved, set the CVar to it and clear it. With nothing saved,
--    the CVar is left as it is (it may have been "1" before Sofabound touched it).
--  * CVars load late: before they do, GetCVar returns the default and a SetCVar is overwritten when
--    the stored values load (C_CVar.AreCVarsLoaded, CVarDocumentation.lua; EventUtil.lua's
--    ContinueOnVariablesLoaded waits for it). So while C_CVar.AreCVarsLoaded exists and returns
--    anything but true (or raises), the CVar counts as unreadable: nothing is written or saved and
--    the saved value stays. Ring.SetFlickEnabled is still applied. VARIABLES_LOADED runs Refresh
--    again (and so does PLAYER_ENTERING_WORLD). A client without AreCVarsLoaded is treated as loaded.
--  * Only this file names C_CVar, only for GamePadStickAxisButtons, through one load check, one
--    reader and one writer, each under pcall and looked up at call time. A missing C_CVar or function, one that
--    raises, or a SetCVar that reports failure changes nothing and saves nothing (a failed restore
--    keeps the saved value for the next try). The decisions are pure functions (RingFlick.Plan).
--  * Nothing in Blizzard's UI export reads this CVar, so setting it from addon code can't spread
--    taint into Blizzard's code.
--
-- Combat: in combat nothing is read or set (neither the CVar nor the header attribute). Refresh only
-- marks itself pending, and PLAYER_REGEN_ENABLED runs it once with the state at that time.
--
-- Saved data is untrusted: an ns.OnBeforeMerge hook removes a ringFlick that isn't a boolean (the
-- default, on, applies; a non-boolean would stop the whole options page) and a flickCVarRestore that
-- isn't a usable value (RingFlick.IsUsableValue: a string of at most MAX_VALUE_LENGTH characters).
-- One that turns up later is cleared too and never passed to SetCVar.
local _, ns = ...

local pcall, type = pcall, type
local InCombatLockdown = InCombatLockdown

local RingFlick = {}
ns.RingFlick = RingFlick

RingFlick.CVAR_NAME = "GamePadStickAxisButtons"
RingFlick.ON = "1"
RingFlick.MAX_VALUE_LENGTH = 32 -- longest saved value restored (real values are "0" or "1")
local CVAR_NAME = RingFlick.CVAR_NAME

ns.DB_DEFAULTS.ringFlick = true

local pending = false

---------------------------------------------------------------------------
-- Pure decisions (no WoW API)
---------------------------------------------------------------------------
--- True when `value` may be saved and later restored: a string of at most MAX_VALUE_LENGTH.
function RingFlick.IsUsableValue(value)
  return type(value) == "string" and #value <= RingFlick.MAX_VALUE_LENGTH
end

--- What to do with the CVar. `active`: whether flick is active; `current`: the CVar value read
--  (only used when active; nil when it couldn't be read); `saved`: SofaboundDB.flickCVarRestore.
--  Returns `write, newSaved`: the value to set the CVar to (nil: don't touch it), and what
--  flickCVarRestore should hold afterwards. The caller stores newSaved only once a write succeeded
--  (or when there's no write).
function RingFlick.Plan(active, current, saved)
  if not RingFlick.IsUsableValue(saved) then
    saved = nil
  end
  if not active then
    return saved, nil -- restore what's saved (if anything) and clear it
  end
  if type(current) ~= "string" then
    return nil, saved -- couldn't read it: change nothing
  end
  if current == RingFlick.ON then
    return nil, saved
  end
  if saved == nil and RingFlick.IsUsableValue(current) then
    saved = current
  end
  return RingFlick.ON, saved
end

---------------------------------------------------------------------------
-- The CVar (the only C_CVar calls in the addon)
---------------------------------------------------------------------------
-- False while the client's CVars aren't loaded yet (or the check raises). No check: loaded.
local function CVarsLoaded()
  if type(C_CVar) ~= "table" or type(C_CVar.AreCVarsLoaded) ~= "function" then
    return true
  end
  local ok, loaded = pcall(C_CVar.AreCVarsLoaded)
  return ok and loaded == true
end

-- The CVar's value, or nil when it can't be read.
local function ReadCVar()
  if type(C_CVar) ~= "table" or type(C_CVar.GetCVar) ~= "function" then
    return nil
  end
  local ok, value = pcall(C_CVar.GetCVar, CVAR_NAME)
  if ok and type(value) == "string" then
    return value
  end
  return nil
end

-- Sets the CVar; true when it worked (SetCVar returns false on failure).
local function WriteCVar(value)
  if type(C_CVar) ~= "table" or type(C_CVar.SetCVar) ~= "function" then
    return false
  end
  local ok, result = pcall(C_CVar.SetCVar, CVAR_NAME, value)
  return ok and result ~= false
end

-- Ensure or Restore (out of combat only). Needs the saved table.
local function ApplyCVar(active)
  local db = ns.db
  if type(db) ~= "table" or not CVarsLoaded() then
    return -- before CVars load, a read is the default and a write gets overwritten
  end
  local saved = db.flickCVarRestore
  if saved ~= nil and not RingFlick.IsUsableValue(saved) then
    db.flickCVarRestore = nil -- untrusted junk that turned up after load
    saved = nil
  end
  local current = nil
  if active then
    current = ReadCVar()
  end
  local write, newSaved = RingFlick.Plan(active, current, saved)
  if write ~= nil and not WriteCVar(write) then
    return
  end
  db.flickCVarRestore = newSaved
end

---------------------------------------------------------------------------
-- Active and Refresh
---------------------------------------------------------------------------
--- Whether flick is active (see the header). Read only; safe any time.
function RingFlick.IsActive()
  local db = ns.db
  if type(db) == "table" and db.ringFlick == false then
    return false
  end
  local rings = ns.Rings
  if type(rings) ~= "table" or type(rings.IsEnabled) ~= "function" or type(rings.IsAvailable) ~= "function" then
    return false
  end
  return rings.IsEnabled() == true and rings.IsAvailable() == true
end

--- Applies whether flick is active: the CVar and the header's `flick-enabled`. Out of combat only;
--  in combat it's marked pending for PLAYER_REGEN_ENABLED. Returns true when it was applied.
function RingFlick.Refresh()
  if InCombatLockdown() then
    pending = true
    return false
  end
  pending = false
  local active = RingFlick.IsActive()
  ApplyCVar(active)
  if type(ns.Ring) == "table" and type(ns.Ring.SetFlickEnabled) == "function" then
    ns.Ring.SetFlickEnabled(active)
  end
  return true
end

--- The option's value-changed callback (Settings.lua). The value is already saved.
function RingFlick.SettingsChanged()
  RingFlick.Refresh()
end

---------------------------------------------------------------------------
-- Saved data and events
---------------------------------------------------------------------------
ns.OnBeforeMerge(function(db)
  if db.ringFlick ~= nil and type(db.ringFlick) ~= "boolean" then
    db.ringFlick = nil
  end
  if db.flickCVarRestore ~= nil and not RingFlick.IsUsableValue(db.flickCVarRestore) then
    db.flickCVarRestore = nil
  end
end)

-- Looked up at call time, so the listeners always run the current RingFlick.Refresh.
local function Refresh()
  RingFlick.Refresh()
end

local function OnRegenEnabled()
  if pending then
    RingFlick.Refresh()
  end
end

ns.OnInitialize(Refresh)
pcall(ns.RegisterEvent, "VARIABLES_LOADED", Refresh)
ns.RegisterEvent("PLAYER_ENTERING_WORLD", Refresh)
ns.RegisterEvent("PLAYER_REGEN_ENABLED", OnRegenEnabled)
