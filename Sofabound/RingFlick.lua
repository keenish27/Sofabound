-- The Settings window's "Use Slices With" option (spec 026; on is "Flick", off is "Press A"): whether flick is
-- active, the game setting it needs, and telling Ring.lua.
--
-- With the option off, rings use Press A (spec 043): the stick keys only aim, and the header's
-- `press-enabled` is set instead of `flick-enabled`. The CVar rules below are the same for both.
--
-- What the option does: while flick is active, an open ring or flyout binds the right stick's
-- direction keys (PADRSTICKUP/DOWN/LEFT/RIGHT) to its flick button, so pushing the stick toward an
-- entry and letting go uses it (the binding and the snippets are Ring.lua's). Those keys only fire
-- while the game's GamePadStickAxisButtons setting (a CVar, default "0") is "1". With it "1", a stick
-- push also counts as a gamepad button and closes Blizzard's own gamepad spell flyout (spec 026 F3), so
-- this file turns it on only while a ring session is open, and puts the player's own value back when
-- the session ends.
--
-- Active (user decision 2026-12-02): the option is on (SofaboundDB.ringFlick isn't false) and
-- rings are on (Rings.IsEnabled) and available on this client (Rings.IsAvailable). Rings is looked
-- up at call time; a missing module or function means not active. RingFlick.IsActive only reads, so
-- it's safe any time.
--
-- Two entry points:
--  * RingFlick.Refresh applies "active" to the header's `flick-enabled` (Ring.SetFlickEnabled) and
--    Press A's to `press-enabled` (Ring.SetPressEnabled), and, with no session open, restores a
--    saved value. It never turns the CVar on. It's idempotent, so calling it more often than needed is
--    harmless. It runs on: init, VARIABLES_LOADED, PLAYER_ENTERING_WORLD (login and reload), a changed
--    option (RingFlick.SettingsChanged, called by SettingsData.lua), PLAYER_REGEN_ENABLED when one is
--    pending, and Rings.lua whenever rings' on/off state or availability changes (the applied path of
--    Rings.SettingsChanged, the end of its Init and TurnOff).
--    After a login or reload in combat, Rings' deferred Init calls Refresh itself, so the result
--    doesn't depend on which PLAYER_REGEN_ENABLED listener runs first.
--  * RingFlick.SessionChanged(open) is called by Ring.lua's insecure post-hook on the header's
--    OnAttributeChanged when `opener-index` is set (open) or cleared (closed), from inside the ring
--    snippets, in and out of combat. Every close path ends in the close-all snippet, which clears it.
--
-- The CVar rules (spec 026 section 2, changed by F3):
--  * Open, with the header's `flick-enabled` or `press-enabled` set: read the CVar. If it isn't "1",
--    save the value read in SofaboundDB.flickCVarRestore only if nothing usable is saved yet, then set
--    it to "1". If it's already "1", set "0" then "1" and save nothing: after a cold start a stored
--    "1" sends no stick keys until the value changes (F2). A failed write saves nothing new; if the
--    "1" after a "0" fails, the value read is written back (once, best effort), so a player's own "1"
--    isn't left at "0".
--    Without either, nothing.
--  * Closed: if a value is saved, set the CVar to it and clear it (a failed write keeps it for the next
--    try). This doesn't depend on either, so turning rings off with a ring open still
--    restores at the close. Opening a ring while another is open gives a close, then an open.
--  * Refresh, with no session open (Ring.IsSessionOpen: no header, or its `opener-index` is nil):
--    restore and clear a saved value the same way. That covers a /reload, logout or crash with a ring
--    open, and the build that kept the setting on. With a session open, the close restores it instead.
--  * With nothing saved, the CVar is left as it is (it may have been "1" before Sofabound touched it).
--  * CVars load late: before they do, GetCVar returns the default and a SetCVar is overwritten when
--    the stored values load (C_CVar.AreCVarsLoaded, CVarDocumentation.lua; EventUtil.lua's
--    ContinueOnVariablesLoaded waits for it). So while C_CVar.AreCVarsLoaded exists and returns
--    anything but true (or raises), the CVar counts as unreadable: nothing is written or saved and
--    the saved value stays. VARIABLES_LOADED runs Refresh again (and so does PLAYER_ENTERING_WORLD).
--    A client without AreCVarsLoaded is treated as loaded.
--  * Only this file names C_CVar, only for GamePadStickAxisButtons, through one load check, one
--    reader and one writer, each under pcall and looked up at call time. A missing C_CVar or function,
--    one that raises, or a SetCVar that reports failure changes nothing and saves nothing (a failed
--    restore keeps the saved value for the next try). The decisions are pure functions
--    (RingFlick.PlanOpen, RingFlick.PlanRestore).
--  * Nothing in Blizzard's UI export reads this CVar, so setting it from addon code can't spread
--    taint into Blizzard's code.
--
-- Combat: SessionChanged reads and sets the CVar in and out of combat (C_CVar.SetCVar from addon code
-- works in combat, and from the header hook inside a snippet it passed in game, F3 T6). It reads the
-- header only through Ring.IsSessionOpen, Ring.IsFlickEnabled and Ring.IsPressEnabled, and never writes
-- an attribute. Refresh, `flick-enabled` and `press-enabled` stay out of combat only: in combat Refresh
-- only marks itself pending, and PLAYER_REGEN_ENABLED runs it once with the state at that time.
--
-- Saved data is untrusted: an ns.OnBeforeMerge hook removes a ringFlick that isn't a boolean (so
-- the default, on, applies) and a flickCVarRestore that isn't a usable value
-- (RingFlick.IsUsableValue: a string of at most MAX_VALUE_LENGTH characters).
-- One that turns up later is cleared too and never passed to SetCVar.
local _, ns = ...

local ipairs, pcall, type = ipairs, pcall, type
local InCombatLockdown = InCombatLockdown

local RingFlick = {}
ns.RingFlick = RingFlick

RingFlick.CVAR_NAME = "GamePadStickAxisButtons"
RingFlick.ON = "1"
RingFlick.OFF = "0" -- written just before ON when the CVar already reads ON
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

--- What a session's open does with the CVar. `current`: the CVar value read (nil when it couldn't be
--  read); `saved`: SofaboundDB.flickCVarRestore. Returns `writes, newSaved`: the values to set the CVar
--  to, in order (nil: don't touch it), and what flickCVarRestore should hold afterwards. The caller
--  stores newSaved only once every write succeeded (or when there's no write).
function RingFlick.PlanOpen(current, saved)
  if not RingFlick.IsUsableValue(saved) then
    saved = nil
  end
  if type(current) ~= "string" then
    return nil, saved -- couldn't read it: change nothing
  end
  if current == RingFlick.ON then
    return { RingFlick.OFF, RingFlick.ON }, saved -- a change, so the client starts sending the keys
  end
  if saved == nil and RingFlick.IsUsableValue(current) then
    saved = current
  end
  return { RingFlick.ON }, saved
end

--- What a close (or Refresh with no session open) does: the value to set the CVar to (a usable saved
--  value; nil: don't touch it). flickCVarRestore is cleared once that write succeeded (or with none).
function RingFlick.PlanRestore(saved)
  if RingFlick.IsUsableValue(saved) then
    return saved
  end
  return nil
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

-- The saved table, once the CVar can be used (nil: not yet). Junk saved there is cleared.
local function UsableDB()
  local db = ns.db
  if type(db) ~= "table" or not CVarsLoaded() then
    return nil -- before CVars load, a read is the default and a write gets overwritten
  end
  if db.flickCVarRestore ~= nil and not RingFlick.IsUsableValue(db.flickCVarRestore) then
    db.flickCVarRestore = nil -- untrusted junk that turned up after load
  end
  return db
end

-- Puts a saved value back and clears it (kept if the write fails). In and out of combat.
local function Restore()
  local db = UsableDB()
  if not db then
    return
  end
  local write = RingFlick.PlanRestore(db.flickCVarRestore)
  if write ~= nil and not WriteCVar(write) then
    return
  end
  db.flickCVarRestore = nil
end

-- Turns the CVar on for an opening session (see the header). In and out of combat.
local function TurnOn()
  local db = UsableDB()
  if not db then
    return
  end
  local current = ReadCVar()
  local writes, newSaved = RingFlick.PlanOpen(current, db.flickCVarRestore)
  if writes == nil then
    return
  end
  for i, value in ipairs(writes) do
    if not WriteCVar(value) then
      if i > 1 then
        WriteCVar(current) -- an earlier write went through: put back the value read (best effort)
      end
      return
    end
  end
  db.flickCVarRestore = newSaved
end

-- Ring.lua's reads of the header (looked up at call time). A missing Ring or function reads as false,
-- like no header.
local function SessionOpen()
  if type(ns.Ring) ~= "table" or type(ns.Ring.IsSessionOpen) ~= "function" then
    return false
  end
  return ns.Ring.IsSessionOpen() == true
end

local function FlickEnabled()
  if type(ns.Ring) ~= "table" or type(ns.Ring.IsFlickEnabled) ~= "function" then
    return false
  end
  return ns.Ring.IsFlickEnabled() == true
end

local function PressEnabled()
  if type(ns.Ring) ~= "table" or type(ns.Ring.IsPressEnabled) ~= "function" then
    return false
  end
  return ns.Ring.IsPressEnabled() == true
end

---------------------------------------------------------------------------
-- Active and Refresh
---------------------------------------------------------------------------
--- Whether "Use Slices With" is Flick, whether or not rings are on. Read only; safe any time.
function RingFlick.IsOptionOn()
  local db = ns.db
  return not (type(db) == "table" and db.ringFlick == false)
end

local function RingsActive()
  local rings = ns.Rings
  if type(rings) ~= "table" or type(rings.IsEnabled) ~= "function" or type(rings.IsAvailable) ~= "function" then
    return false
  end
  return rings.IsEnabled() == true and rings.IsAvailable() == true
end

--- Whether flick is active (see the header). Read only; safe any time.
function RingFlick.IsActive()
  return RingFlick.IsOptionOn() and RingsActive()
end

--- Whether Press A is active: the option is off, and rings are on and available. Read only; safe any time.
function RingFlick.IsPressActive()
  return not RingFlick.IsOptionOn() and RingsActive()
end

--- Applies which mode is active to the header's `flick-enabled` and `press-enabled`, and with no
--  session open puts a saved CVar value back (see the header; it never turns the CVar on). Out of
--  combat only; in combat it's marked pending for PLAYER_REGEN_ENABLED. Returns true when it was applied.
function RingFlick.Refresh()
  if InCombatLockdown() then
    pending = true
    return false
  end
  pending = false
  if not SessionOpen() then
    Restore()
  end
  if type(ns.Ring) == "table" and type(ns.Ring.SetFlickEnabled) == "function" then
    ns.Ring.SetFlickEnabled(RingFlick.IsActive())
  end
  if type(ns.Ring) == "table" and type(ns.Ring.SetPressEnabled) == "function" then
    ns.Ring.SetPressEnabled(RingFlick.IsPressActive())
  end
  return true
end

--- A ring session opened (`open` true) or closed (false): Ring.lua's header hook calls this when the
--  header's `opener-index` changes. Open turns the CVar on if the header's `flick-enabled` or
--  `press-enabled` is set; closed puts a saved value back (see the header). In and out of combat; it
--  never writes an attribute.
function RingFlick.SessionChanged(open)
  if not open then
    Restore()
    return
  end
  if FlickEnabled() or PressEnabled() then
    TurnOn()
  end
end

--- Called by SettingsData.lua after the option changed (the value is already saved).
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
