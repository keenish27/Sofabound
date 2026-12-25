-- The ring registry (spec 008): creates the player's rings from saved data, applies the
-- "Controller item rings" setting, closes rings when the ring editor or a cinematic opens, and
-- catches up on everything combat deferred.
--
-- Several rings (spec 011):
--  * There's no default ring. Init creates the first RingData.MAX_RINGS usable saved records, in
--    saved order (RingData.Visible); later records stay untouched in saved data and uncreated.
--  * No paging between rings (spec 025 removed spec 011's): only the ring editor's LB and RB switch
--    rings, in the editor.
--  * One edit API for the slash commands and the editor: Rings.Create, Rings.AddEntry,
--    Rings.RemoveSlot, Rings.MoveSlot, Rings.SwapSlots, Rings.ClearRing, Rings.SetStyle,
--    Rings.Delete and Rings.Rename. Each works out of combat only (in combat: false,
--    Rings.COMBAT_TEXT, nothing changed), edits the saved record in place, rebuilds the ring's
--    attributes, syncs the macro icon (spec 009) and calls the Rings.OnChange listeners once. Each
--    returns ok, message (Create: true, ring); the caller prints or shows the message. A refusal
--    saves nothing. A create that raises counts as a refusal (pcall). Rings.SetStyle differs: it
--    doesn't rebuild the slices or touch the macro, and setting the style that's already saved
--    succeeds with nothing saved, closed or notified.
--  * Delete retires the ring's frames (Ring.lua: they stay idle for reuse), removes its record
--    (its saved macro icon goes with it) and deletes this character's macro with the ring's name.
--    Account macros are never touched. The first hidden record (a 9th saved ring) is then created
--    at once, so the session shows what a reload would.
--  * Rename retires the old ID's frames, moves the record to the new ID, makes (or reuses) the new
--    ID's frames at the same list place, and renames this character's macro with one EditMacro
--    (new name, body clicking the new button; its action bar slots stay). It's refused, with
--    nothing changed, when this character already has another macro with the new ring's name.
--
-- Styles (spec 023):
--  * record.style is a ring's saved choice (nil: Default, the main style). ring.style is the style
--    in use ("ring" or "flyout"). Only ApplyStyle sets it, and every path that gives a ring a
--    record calls it before the slices are written: a reused instance still has its old ring's
--    style and display. The display (RingDisplay.SetStyle, looked up at call time) uses ring.style.
--  * mainStyle is the main style in use. It differs from the saved SofaboundDB.rings.style only
--    while a change made in combat is waiting. Init reads the saved value when it runs, so a login
--    in combat gets the latest one.
--  * Rings.StyleChanged is the main setting's callback. Out of combat it closes any open ring
--    first, then updates the rings on Default. In combat only the saved value changes: styles in
--    use and an open ring stay as they are until PLAYER_REGEN_ENABLED, which applies the latest
--    value once. If that's already the style in use, nothing closes. It isn't a ring edit, so
--    OnChange isn't called; it refreshes the editor.
--
-- Rules for this file (combat and taint):
--  * Every ring change goes through Ring.lua's instance and module API, which works out of
--    combat only. In combat this file only marks work as pending; PLAYER_REGEN_ENABLED runs it
--    (deferred init, a pending close, a pending on/off change, a pending main style, pending
--    rebuilds, in that order).
--  * Nothing here shows a ring frame or touches a secure attribute directly.
--  * Rings' on/off and availability changes tell RingFlick.lua (spec 026): RefreshFlick calls
--    RingFlick.Refresh (looked up at call time, under xpcall) at the end of the applied path of
--    Rings.SettingsChanged, at the end of Init once rings are ready, and in TurnOff.
--  * Slice kinds (spec 015, 030, 042): item, spell, mount, pet, toy, emote and macro (string IDs).
--    A pet's GUID, a macro's name or index and the text of a form or Stealth slice (RingForms.lua) are
--    resolved when a ring is built (Ring.lua's SliceAction), so Rings.RefreshActions rebuilds a ring when
--    one changes (pet journal events, UPDATE_MACROS, OnFormsChanged's events): out of combat only, and
--    only rings whose actions differ (a rebuild closes an open ring); in combat it marks them for
--    PLAYER_REGEN_ENABLED.
--  * No window check (spec 025 removed spec 008's): open UI panels, UISpecialFrames frames, bags and
--    the world map don't close a ring, in or out of combat, like Blizzard's controller flyout. The
--    old check closed every ring whenever any such window was showing, not when one opened, so a
--    window that was already up (stuck, see-through, off screen or another addon's) shut every ring
--    0.2 s after it opened.
--  * The exceptions are Sofabound's own ring editor, Settings window and What's New: while one holds the keys, an open
--    ring closes at the next editor check (every Rings.EDITOR_POLL seconds), because the ring holds B
--    and the camera stick, which the window's controller navigation also uses. All are read through
--    their HoldsKeys, looked up at call time; a missing module or function, an error or any result but
--    true means no. Open without focus, they leave rings alone. All (unprotected windows) are in
--    UISpecialFrames, for Escape only.
--    Sofabound never adds a ring frame there (Blizzard's Escape handling would hide a protected frame
--    from insecure code).
--    The editor check is insecure, reads nothing in combat, closes with Ring.CloseAll and never sets
--    pendingClose: the windows close for combat anyway. Ring frames, their watchers and the editor all
--    hide with the UI, so it doesn't run while the UI is hidden.
--  * Both checks run on an unprotected child of each ring frame (its watcher), so its OnUpdate runs
--    only while that ring is open. The editor check runs first; if it closes the ring, the press
--    check in the same OnUpdate doesn't close it again. An error in either is reported and turns
--    that check off until the ring is next shown, without stopping the other one.
--  * Closing on another button (spec 023, every button in spec 025's table since then): the watcher
--    also runs the press check, every frame. Its OnShow takes the starting readings, so every opening
--    starts over, and its OnHide stops the check. RingPress.lua decides which presses count and when
--    to close. The check only reads IsKeyDown, for RingPress.KEYS, and closes with Ring.CloseAll. In
--    combat it doesn't read keys, which drops any press it was following, and it never sets
--    pendingClose. PLAYER_REGEN_ENABLED takes new starting readings. It must never use gamepad button
--    handlers: in game, they blocked jump and abilities.
--  * Watching the action bar buttons (spec 023; Ring.lua's header): WatchBars wraps Blizzard's gamepad
--    bar buttons once rings are in use: set up, turned on, and with at least one ring. It's tried after
--    Blizzard's setup, when a ring is created, when rings are turned on and when combat ends, and never
--    in combat. Turning rings off later leaves the wraps in place. They do nothing, because no ring
--    can open.
--    Blizzard sets the Jump, Interact, Inspect and Back clicks once (Blizzard_GamepadActionBars/
--    MainActionBarFrame.lua:174, :652-670). That happens when its file loads, or in its
--    VARIABLES_LOADED handler (EventUtil.lua:44-65, EventImplementation.lua:910-932). A wrap made
--    earlier would be replaced. PLAYER_LOGIN and PLAYER_ENTERING_WORLD can come before that event, and
--    our own handler for it could run before Blizzard's. So this waits for the next frame, after every
--    handler for that event has run. SETTINGS_LOADED works too, in case that event fired before
--    this file loaded: it needs both VARIABLES_LOADED and PLAYER_ENTERING_WORLD
--    (Blizzard_SettingsRegistrar.lua:11-22).
--  * If any API the secure core needs is missing, rings turn off with one chat message and
--    nothing else here runs. A missing macro API doesn't count (only `/sofa ring macro` needs it).
--  * `/sofa ring` (the bottom of this file): `list` works any time; edits and `macro` are refused
--    in combat. Edits go through the edit API above, which rebuilds the ring through
--    ring:SetSlices; a rebuild that can't run is marked for PLAYER_REGEN_ENABLED. Chat input (and
--    the editor's picks) are untrusted: the pure parser (RingCommands.lua) classifies chat text,
--    item IDs are checked with C_Item.GetItemInfoInstant and spells must be known before
--    anything is saved. An item with no use is refused (Rings.ItemHasNoUse, 032 F1; after the ring
--    refusals). A loaded key (item class Key) counts as no use too: the client gives keys a hidden
--    use spell ("Opening", seen in game 032 F2), so GetItemSpell alone can't tell them apart.
--    `add <item>` with an item whose data isn't loaded waits for it (WaitForItem: load events,
--    or C_Timer polls for about 10 s and then added unchecked).
--    Slices already saved are never checked again.
--  * The macro only ever contains `/click <ring button name>` and is a character macro (spec
--    009). Macro APIs are looked up at call time; when one is missing only `/sofa ring macro` and
--    the editor's Place say so. Both create or update the macro through Rings.EnsureMacro (spec 011
--    T10), which prints nothing and returns the index or why there's none. Account macros are
--    only ever looked up (to mention a v0.6.0 leftover), never edited, deleted or given an icon.
--  * The macro's icon (spec 009) is slice 1's icon, or the question mark for an empty ring. It's
--    set by `/sofa ring macro` and after a successful add, remove or clear, and only while the
--    macro's current icon is Sofabound's (RingData.IsSofaboundIcon: the question mark or the
--    icon Sofabound last set, saved as record.macroIcon). An icon that can't be read, or is
--    secret, is the player's: hands off. The saved icon changes only after a write that returned
--    an index.
local _, ns = ...

local type, ipairs, pairs, pcall, xpcall, tonumber, select =
  type, ipairs, pairs, pcall, xpcall, tonumber, select
local geterrorhandler = geterrorhandler
local string_lower, string_match = string.lower, string.match
local table_remove = table.remove
local math_min = math.min
local CreateFrame, InCombatLockdown = CreateFrame, InCombatLockdown
local _G = _G
-- IsKeyDown, C_Timer, C_GamePad, the SecureHandler / state driver globals, the macro API, C_Macro,
-- C_Container, C_Item, C_Spell and C_SpellBook are read at call time: any of them may be missing.

local RingData, RingPress = ns.RingData, ns.RingPress

local Rings = {}
ns.Rings = Rings

Rings.UNAVAILABLE_TEXT = "Controller Item Rings isn't available on this client."
Rings.OFF_TEXT = "Controller Item Rings is turned off. Turn it on in /sofa settings."
Rings.EDITOR_POLL = 0.2 -- seconds between ring editor checks while a ring is open

local status = nil   -- nil (not yet), "pending" (init waits for combat to end), "ready", "off"
local registry = {}  -- RingData.Key(id) -> ring
local ordered = {}   -- rings in creation order (init creates them in saved-list order)
local pendingClose, pendingSettings, pendingStyle = false, false, false
local barsReady = false -- true once Blizzard has set up its bar buttons (see the header)
local mainStyle = RingData.DEFAULT_STYLE -- the main style in use (see the header)
local pendingRebuild = {} -- key -> true
local changeListeners = {} -- functions called with the ring after every successful edit

---------------------------------------------------------------------------
-- Registry
---------------------------------------------------------------------------
local function KeyOf(id)
  if type(id) ~= "string" or not RingData.IsValidID(id) then
    return nil
  end
  return RingData.Key(id)
end

--- The created ring for `id` (case-insensitive), or nil.
function Rings.Get(id)
  local key = KeyOf(id)
  return key and registry[key] or nil
end

--- Every created ring, in saved-list order (a copy).
function Rings.All()
  local list = {}
  for i, ring in ipairs(ordered) do
    list[i] = ring
  end
  return list
end

--- The usable saved record for `id` (case-insensitive), created or not; nil when there's none.
function Rings.Record(id)
  local charDB = ns.charDB
  if type(charDB) ~= "table" then
    return nil
  end
  return RingData.Find(charDB.rings, id)
end

--- True once rings are set up and usable on this client.
function Rings.IsAvailable()
  return status == "ready"
end

--- The main style in use ("ring" or "flyout"). A change made in combat counts once combat ends.
function Rings.MainStyle()
  return mainStyle
end

-- The saved main style (SofaboundDB.rings.style); "ring" when it's missing or bad.
local function SavedMainStyle()
  local db = ns.db
  local rings = type(db) == "table" and db.rings
  return RingData.EffectiveStyle(nil, type(rings) == "table" and rings.style or nil)
end

-- xpcall handler for our own display and editor calls. Like Core.lua's, it looks the error
-- handler up when an error happens.
local function ReportError(err)
  return geterrorhandler()(err)
end

-- Tells RingFlick.lua (looked up at call time) that rings' on/off state or availability changed. An
-- error is reported but doesn't stop the caller's work.
local function RefreshFlick()
  local flick = ns.RingFlick
  if type(flick) == "table" and type(flick.Refresh) == "function" then
    xpcall(flick.Refresh, ReportError)
  end
end

-- Sets the ring's style in use from its record and the main style, and its display to match. Out
-- of combat only. A display error is reported but doesn't stop the caller's work (init, an edit or
-- the work done when combat ends).
local function ApplyStyle(ring)
  ring.style = RingData.EffectiveStyle(ring.record.style, mainStyle)
  local display = ns.RingDisplay
  if display and type(display.SetStyle) == "function" then
    xpcall(display.SetStyle, ReportError, ring, ring.style)
  end
end

local function IsSecret(value)
  local check = issecretvalue
  return type(check) == "function" and check(value) == true
end

---------------------------------------------------------------------------
-- Closing on another button (spec 023; see the header)
---------------------------------------------------------------------------
-- RingPress's reader: true (down), false (up), or nil when the key can't be used. Always nil in
-- combat, without reading the key, and for A in a Press A session: there it uses the lit slice, and with
-- nothing lit the ring must stay open.
local function ReadKey(key)
  if key == "PAD1" and ns.Ring.IsPressOpen() then
    return nil
  end
  local isKeyDown = IsKeyDown
  if InCombatLockdown() or type(isKeyDown) ~= "function" then
    return nil
  end
  local ok, down = pcall(isKeyDown, key)
  if not ok or IsSecret(down) or type(down) ~= "boolean" then
    return nil
  end
  return down
end

-- Always an opening: one ring is shown at a time, and opening a ring hides the others before it
-- shows this one (Ring.lua's open snippet), so no other ring is shown when OnShow runs.
local function StartPresses(watcher)
  RingPress.Start(watcher.press, ReadKey, true)
end

-- New starting readings when combat ends, in case combat started and ended between two checks.
local function RestartPresses(watcher)
  RingPress.Start(watcher.press, ReadKey, watcher.press.opening)
end

-- Stops checking before it closes, so a session is closed at most once. Ring.CloseAll does nothing
-- in combat. CloseAll below isn't used, because in combat it would set pendingClose.
local function CheckPresses(watcher)
  if RingPress.Step(watcher.press, ReadKey) then
    watcher.checkPresses = false
    ns.Ring.CloseAll()
  end
end

-- Runs one of the three functions above while the press check is on. An error turns the check off
-- until the ring is next shown, so it can't repeat every frame or stop the editor check.
local function RunPresses(fn, watcher)
  if watcher.checkPresses and not xpcall(fn, ReportError, watcher) then
    watcher.checkPresses = false
  end
end

---------------------------------------------------------------------------
-- The ring editor check (spec 025; see the header)
---------------------------------------------------------------------------
-- True only when `window` says it holds the controller keys. Never raises.
local function WindowHoldsKeys(window)
  if type(window) ~= "table" or type(window.HoldsKeys) ~= "function" then
    return false
  end
  local ok, holds = pcall(window.HoldsKeys)
  return ok and holds == true
end

-- The ring editor, the Settings window or What's New, looked up at call time, holds the keys.
local function EditorHoldsKeys()
  return WindowHoldsKeys(ns.RingEditor) or WindowHoldsKeys(ns.SettingsWindow)
    or WindowHoldsKeys(ns.WhatsNew)
end

-- Every Rings.EDITOR_POLL seconds, out of combat: closes every ring while the editor holds the keys. In
-- combat it reads nothing. After a close that returns, the press check is off (the watcher's OnHide
-- turns it off too), so it can't close the same session again. A close that raises leaves it on. It
-- never sets pendingClose (CloseAll below would in combat).
local function CheckEditor(watcher, elapsed)
  watcher.since = (watcher.since or 0) + (type(elapsed) == "number" and elapsed or 0)
  if watcher.since < Rings.EDITOR_POLL then
    return
  end
  watcher.since = 0
  if InCombatLockdown() or not EditorHoldsKeys() then
    return
  end
  ns.Ring.CloseAll()
  watcher.checkPresses = false
end

-- The editor check, while it's on. An error is reported and turns it off until the ring is next shown,
-- so it can't repeat every poll or stop the press check.
local function RunEditorCheck(watcher, elapsed)
  if watcher.checkEditor and not xpcall(CheckEditor, ReportError, watcher, elapsed) then
    watcher.checkEditor = false
  end
end

-- The child of a ring frame that runs the editor and press checks. Made once per ring instance:
-- Ring.New may hand back a retired instance (spec 011 reuse) that already has one.
local function EnsureWatcher(ring)
  if ring.watcher then
    return
  end
  local watcher = CreateFrame("Frame", nil, ring.frame)
  watcher:EnableMouse(false)
  watcher.since, watcher.press, watcher.checkPresses, watcher.checkEditor = 0, {}, false, false
  watcher:SetScript("OnShow", function(self)
    self.since, self.checkPresses, self.checkEditor = 0, true, true
    RunPresses(StartPresses, self)
  end)
  watcher:SetScript("OnHide", function(self)
    self.checkPresses, self.checkEditor = false, false
    Rings.OnRingHidden()
  end)
  watcher:SetScript("OnUpdate", function(self, elapsed)
    RunEditorCheck(self, elapsed)
    RunPresses(CheckPresses, self) -- does nothing if the editor check just closed the ring
  end)
  ring.watcher = watcher
end

-- Watches Blizzard's bar buttons once its setup is done and rings are in use (see the header). Safe to
-- call at any time. Ring.WatchBars does nothing in combat, and never wraps a button twice.
local function WatchBars()
  if barsReady and status == "ready" and #ordered > 0 and Rings.IsEnabled() then
    ns.Ring.WatchBars()
  end
end

--- Creates a ring from a usable saved record and applies its slices (internal; not player facing).
-- Out of combat only. Returns the ring, or nil in combat, before init, for an invalid record, or
-- when a ring with that ID already exists.
function Rings.CreateRing(record)
  if status ~= "ready" or InCombatLockdown() then
    return nil
  end
  local key = type(record) == "table" and KeyOf(record.id)
  if not key or registry[key] then
    return nil
  end
  local ring = ns.Ring.New(record)
  if not ring then
    return nil
  end
  registry[key] = ring
  ordered[#ordered + 1] = ring
  ApplyStyle(ring) -- always: a reused instance still has its old style
  ring:SetSlices(record.slices)
  EnsureWatcher(ring)
  WatchBars()
  return ring
end

--- Registers `fn(ring)` to run after every successful edit (create, slot edits, clear, delete,
-- rename). After a delete `ring` is the deleted (retired) ring; after a rename, the new one.
function Rings.OnChange(fn)
  if type(fn) == "function" then
    changeListeners[#changeListeners + 1] = fn
  end
end

local function NotifyChange(ring)
  for _, fn in ipairs(changeListeners) do
    fn(ring)
  end
end

--- Asks for a ring's slice attributes to be rebuilt from its saved record at
-- PLAYER_REGEN_ENABLED (for an edit that couldn't apply them).
function Rings.MarkRebuild(id)
  local ring = Rings.Get(id)
  if ring then
    pendingRebuild[ring.key] = true
  end
end

---------------------------------------------------------------------------
-- Settings
---------------------------------------------------------------------------
--- The "Controller item rings" setting (SofaboundDB.rings.enabled); on unless saved false.
function Rings.IsEnabled()
  local db = ns.db
  local rings = type(db) == "table" and db.rings
  return not (type(rings) == "table" and rings.enabled == false)
end

-- Closes every ring now, or marks the close pending in combat.
local function CloseAll()
  if InCombatLockdown() then
    pendingClose = true
    return
  end
  pendingClose = false
  ns.Ring.CloseAll()
end

--- Applies the setting (out of combat), closing every ring when it's off. In combat it's
-- marked pending for PLAYER_REGEN_ENABLED. Ring contents and macros are kept.
function Rings.SettingsChanged()
  if status ~= "ready" then
    return
  end
  if InCombatLockdown() then
    pendingSettings = true
    return
  end
  pendingSettings = false
  local enabled = Rings.IsEnabled()
  ns.Ring.SetEnabled(enabled)
  if enabled then
    WatchBars()
  else
    CloseAll()
    -- The ring editor (spec 011), looked up at call time, closes too.
    local editor = ns.RingEditor
    if type(editor) == "table" and type(editor.Close) == "function" then
      editor.Close()
    end
  end
  RefreshFlick()
end

-- Redraws the ring editor if it's open (looked up at call time). An error is reported but doesn't
-- stop the rest of the PLAYER_REGEN_ENABLED work.
local function RefreshEditor()
  local editor = ns.RingEditor
  if type(editor) == "table" and type(editor.Refresh) == "function" then
    xpcall(editor.Refresh, ReportError)
  end
end

--- Applies the saved main style (called when Default Ring Style changes; see the
-- header). In combat it's marked pending for PLAYER_REGEN_ENABLED. Rings with their own style don't
-- change.
function Rings.StyleChanged()
  if status ~= "ready" then
    return
  end
  if InCombatLockdown() then
    pendingStyle = true
    return
  end
  pendingStyle = false
  local saved = SavedMainStyle()
  if saved == mainStyle then
    return
  end
  CloseAll()
  mainStyle = saved
  for _, ring in ipairs(ordered) do
    if ring.record.style == nil then
      ApplyStyle(ring)
    end
  end
  RefreshEditor()
end

---------------------------------------------------------------------------
-- Pending close
---------------------------------------------------------------------------
--- From a ring's watcher OnHide: once no ring is open, a close marked in combat has nothing left
-- to do, so it's dropped (a ring reopened later in combat isn't shut at PLAYER_REGEN_ENABLED).
function Rings.OnRingHidden()
  for _, ring in ipairs(ordered) do
    if ring:IsOpen() then
      return
    end
  end
  pendingClose = false
end

---------------------------------------------------------------------------
-- Init
---------------------------------------------------------------------------
local REQUIRED_GLOBALS = {
  "SecureHandlerWrapScript", "SecureHandlerExecute", "SecureHandlerSetFrameRef",
  "RegisterStateDriver", "CreateFrame",
}

local function HasRequiredAPIs()
  for _, name in ipairs(REQUIRED_GLOBALS) do
    if type(_G[name]) ~= "function" then
      return false
    end
  end
  local pad = C_GamePad
  return type(pad) == "table" and type(pad.GetDeviceMappedState) == "function"
end

local function TurnOff()
  status = "off"
  -- After a failed creation the shared header may exist: make sure no tap can open anything.
  pcall(ns.Ring.SetEnabled, false)
  pcall(ns.Ring.CloseAll)
  registry, ordered, pendingRebuild = {}, {}, {}
  pendingClose, pendingSettings, pendingStyle = false, false, false
  RefreshFlick()
  ns.Print(Rings.UNAVAILABLE_TEXT)
end

local function SetLeaveFormText()
  ns.Ring.SetLeaveFormText(ns.RingForms.LeaveText())
end

-- The first MAX_RINGS usable records, in saved order (spec 011 design decision 4).
local function CreateAll(usable)
  for _, record in ipairs(RingData.Visible(usable)) do
    Rings.CreateRing(record)
  end
end

local function Init()
  if status == "ready" or status == "off" then
    return
  end
  if InCombatLockdown() then
    status = "pending"
    return
  end
  if not HasRequiredAPIs() then
    TurnOff()
    return
  end
  local rings, usable = RingData.Normalize(ns.charDB.rings)
  ns.charDB.rings = rings
  mainStyle = SavedMainStyle()
  status = "ready"
  -- CreateFrame raising on a template (or anything else failing) turns rings off.
  if not pcall(CreateAll, usable) then
    TurnOff()
    return
  end
  ns.Ring.RefreshStickIndex()
  ns.Ring.SetEnabled(Rings.IsEnabled())
  SetLeaveFormText()
  RefreshFlick()
end

-- A ring that changed and changed back in combat is skipped: rebuilding it would close it if it's open.
local function RunPendingRebuilds()
  for key in pairs(pendingRebuild) do
    local ring = registry[key]
    if not ring or not ring:ActionsDiffer(ring.record.slices) or ring:SetSlices(ring.record.slices) then
      pendingRebuild[key] = nil
    end
  end
end

local function OnRegenEnabled()
  if InCombatLockdown() then
    return
  end
  if status == "pending" then
    Init()
  end
  if status ~= "ready" then
    return
  end
  for _, ring in ipairs(ordered) do
    if ring.watcher then
      RunPresses(RestartPresses, ring.watcher)
    end
  end
  if pendingClose then
    CloseAll()
  end
  if pendingSettings then
    Rings.SettingsChanged()
  end
  if pendingStyle then
    Rings.StyleChanged()
  end
  SetLeaveFormText()
  RunPendingRebuilds()
  ns.Ring.RefreshStickIndex()
  WatchBars()
end

-- VARIABLES_LOADED or SETTINGS_LOADED: the bar buttons are ready on the next frame (see the header).
-- Without C_Timer, they're never watched.
local function OnBlizzardLoaded()
  local after = C_Timer and C_Timer.After
  if not barsReady and after then
    after(0, function()
      barsReady = true
      WatchBars()
    end)
  end
end

local function OnCinematic()
  if status == "ready" then
    CloseAll()
  end
end

local function OnGamePadChanged()
  if status == "ready" and not InCombatLockdown() then
    ns.Ring.RefreshStickIndex()
  end
end

--- Rebuilds every created ring whose secure actions no longer match its saved slices (a pet GUID,
-- a macro or a form that changed or became known). Unchanged rings are left alone, so an open one stays open. In
-- combat nothing is written: the changed rings are marked and RunPendingRebuilds applies them at
-- PLAYER_REGEN_ENABLED. Returns the number of rings rebuilt or marked.
function Rings.RefreshActions()
  if status ~= "ready" then
    return 0
  end
  ns.RingMacros.Reset() -- a new macro of the same name is only noticed by a new scan
  local n = 0
  for _, ring in ipairs(ordered) do
    if not ns.Ring.IsRetired(ring) and ring:ActionsDiffer(ring.record.slices) then
      n = n + 1
      if InCombatLockdown() or not ring:SetSlices(ring.record.slices) then
        pendingRebuild[ring.key] = true
      end
    end
  end
  return n
end

-- Pet journal events: forget RingDisplay's species -> pet picks first (its own listener does too,
-- but this doesn't rely on listener order), then compare the rings.
local function OnPetsChanged()
  local display = ns.RingDisplay
  if display and type(display.ResetPetCache) == "function" then
    display.ResetPetCache()
  end
  Rings.RefreshActions()
end

-- Display refresh for open rings: textures and font strings only, safe in combat.
local function UpdateOpenRings()
  local display = ns.RingDisplay
  if status ~= "ready" or not display then
    return
  end
  for _, ring in ipairs(ordered) do
    if ring:IsOpen() then
      display.Update(ring)
    end
  end
end

-- Never edit a macro or sync the ring's icon here: Sofabound's own macro edits fire this event too.
local function OnMacrosChanged()
  ns.RingMacros.Reset()
  Rings.RefreshActions()
  UpdateOpenRings()
end

-- The known forms, or the names in their texts, may have changed. Being in another form changes nothing.
local function OnFormsChanged()
  if status ~= "ready" or not ns.RingForms.HasForms() then
    return
  end
  SetLeaveFormText()
  Rings.RefreshActions()
end

local function OnSpellLoaded(spellID)
  if ns.RingForms.IsWaitingFor(spellID) then
    OnFormsChanged()
  end
end

ns.OnInitialize(Init)
ns.RegisterEvent("PLAYER_REGEN_ENABLED", OnRegenEnabled)
ns.RegisterEvent("CINEMATIC_START", OnCinematic)
ns.RegisterEvent("PLAY_MOVIE", OnCinematic)
ns.RegisterEvent("GAME_PAD_ACTIVE_CHANGED", OnGamePadChanged)
ns.RegisterEvent("GAME_PAD_CONNECTED", OnGamePadChanged)
pcall(ns.RegisterEvent, "VARIABLES_LOADED", OnBlizzardLoaded)
pcall(ns.RegisterEvent, "SETTINGS_LOADED", OnBlizzardLoaded)
for _, event in ipairs({ "BAG_UPDATE_DELAYED", "SPELL_UPDATE_COOLDOWN", "BAG_UPDATE_COOLDOWN",
  "SPELLS_CHANGED", "GET_ITEM_INFO_RECEIVED", "ITEM_DATA_LOAD_RESULT" }) do
  ns.RegisterEvent(event, UpdateOpenRings)
end
-- Spell rank text arriving after a load request (SpellDocumentation.lua); unverified on Forever,
-- so an unknown event can't break the file.
pcall(ns.RegisterEvent, "SPELL_DATA_LOAD_RESULT", UpdateOpenRings)
pcall(ns.RegisterEvent, "SPELL_TEXT_UPDATE", UpdateOpenRings)
-- Forms (spec 044). At Init they may not be ready yet, so entering the world checks them again.
for _, event in ipairs({ "UPDATE_SHAPESHIFT_FORMS", "SPELLS_CHANGED", "PLAYER_ENTERING_WORLD" }) do
  pcall(ns.RegisterEvent, event, OnFormsChanged)
end
pcall(ns.RegisterEvent, "SPELL_DATA_LOAD_RESULT", OnSpellLoaded)
-- Spec 031: a worn item's count (C_Item.GetItemCount counts worn items) can change with no bag change
-- (the item is destroyed, say), and then only PLAYER_EQUIPMENT_CHANGED fires
-- (PaperDollInfoDocumentation.lua:384-386). Under pcall so an event Forever lacks can't break the file.
pcall(ns.RegisterEvent, "PLAYER_EQUIPMENT_CHANGED", UpdateOpenRings)
-- Collections (spec 015; event names from the export's mount journal, pet journal info, toy box
-- info and skill info API documentation). Each under pcall so an event Forever lacks can't break the file.
for _, event in ipairs({ "PET_JOURNAL_LIST_UPDATE", "COMPANION_LEARNED", "COMPANION_UNLEARNED",
  "PET_JOURNAL_PET_DELETED" }) do
  pcall(ns.RegisterEvent, event, OnPetsChanged)
end
pcall(ns.RegisterEvent, "UPDATE_MACROS", OnMacrosChanged)
-- PLAYER_MOUNT_DISPLAY_CHANGED (UnitDocumentation.lua): Blizzard's action buttons update their
-- usable state on it. Whether isActive has already changed by then is untested.
for _, event in ipairs({ "NEW_MOUNT_ADDED", "MOUNT_JOURNAL_USABILITY_CHANGED", "COMPANION_UPDATE",
  "PLAYER_MOUNT_DISPLAY_CHANGED", "PET_JOURNAL_LIST_UPDATE", "TOYS_UPDATED", "NEW_TOY_ADDED",
  "SKILL_LINES_CHANGED" }) do
  pcall(ns.RegisterEvent, event, UpdateOpenRings)
end

---------------------------------------------------------------------------
-- `/sofa ring [ID] <subcommand> [args]`
---------------------------------------------------------------------------
Rings.COMBAT_TEXT = "Can't change rings in combat."
Rings.MAX_RINGS_TEXT = "You already have " .. RingData.MAX_RINGS .. " rings."
Rings.NO_SUCH_RING_TEXT = "That ring no longer exists."
Rings.NO_RINGS_TEXT = "You have no rings. Create one with /sofa ring new or /sofa rings."
function Rings.UNKNOWN_ITEM_TEXT(id)
  return "No item with ID " .. id .. " exists."
end
Rings.NO_MACROS_TEXT = "Macros aren't available on this client."
Rings.CHAR_MACROS_FULL_TEXT = "All character macro slots are full. Delete one and try again."
Rings.MACRO_FAILED_TEXT = "Couldn't create the macro. Try again out of combat."
Rings.MACRO_FALLBACK_MAX = 120 -- Constants.MacroConsts.MAX_ACCOUNT_MACROS in the export
Rings.MACRO_CHAR_FALLBACK_MAX = 30 -- Constants.MacroConsts.MAX_CHARACTER_MACROS in the export
Rings.FALLBACK_BAG_SLOTS = 4   -- NUM_BAG_SLOTS on Mainline (bags 0..4)
-- Required for `/sofa ring macro`. Finding the existing macro also needs GetMacroIndexByName (not in
-- the export, unverified on Forever) or GetMacroInfo (used by Blizzard's macro UI).
Rings.MACRO_APIS = { "CreateMacro", "EditMacro", "GetNumMacros", "PickupMacro" }

-- Calls _G[space][name](...) when it exists; nothing when it's missing or raises.
local function PassResults(ok, ...)
  if ok then
    return ...
  end
  return nil
end

local function CallAPI(space, name, ...)
  local api = _G[space]
  local fn = type(api) == "table" and api[name]
  if type(fn) ~= "function" then
    return nil
  end
  return PassResults(pcall(fn, ...))
end

local function IsPlainString(value)
  return type(value) == "string" and not IsSecret(value)
end

-- Whether `itemID` is an owned toy: nil when PlayerHasToy is missing, raises or gives a secret.
local function OwnsToy(itemID)
  local has = _G.PlayerHasToy
  if type(has) ~= "function" then
    return nil
  end
  local ok, owned = pcall(has, itemID)
  if not ok or IsSecret(owned) then
    return nil
  end
  return owned == true
end

-- C_Item.GetItemSpell's two returns, after true; false when the API is missing or raises (CallAPI
-- can't tell a raise from "no spell").
local function ReadItemSpell(itemID)
  local api = _G.C_Item
  local fn = type(api) == "table" and api.GetItemSpell
  if type(fn) ~= "function" then
    return false
  end
  local ok, spellName, spellID = pcall(fn, itemID)
  if not ok then
    return false
  end
  return true, spellName, spellID
end

-- Enum.ItemClass.Key's value in the export (ItemConstantsDocumentation.lua), used when Enum lacks it.
Rings.FALLBACK_ITEM_CLASS_KEY = 13

local function PlainNumber(value)
  return type(value) == "number" and not IsSecret(value)
end

--- Whether `itemID` is of item class Key (032 F2): the 6th return of C_Item.GetItemInfoInstant equals
-- Enum.ItemClass.Key, read at call time (FALLBACK_ITEM_CLASS_KEY when Enum, ItemClass or Key is
-- missing or not a plain number). A missing API, a raise, no answer, a non-number or a secret class
-- means "not a key". Also used by the Add picker (RingPicker.lua), so the two lists agree.
function Rings.IsKeyItem(itemID)
  if not PlainNumber(itemID) then
    return false
  end
  local classID = select(6, CallAPI("C_Item", "GetItemInfoInstant", itemID))
  if not PlainNumber(classID) then
    return false
  end
  local enum = _G.Enum
  local classes = type(enum) == "table" and enum.ItemClass
  local key = type(classes) == "table" and classes.Key
  if not PlainNumber(key) then
    key = Rings.FALLBACK_ITEM_CLASS_KEY
  end
  return classID == key
end

--- Whether a ring refuses `itemID` for having no use (spec 018 Behavior 1.6, changed by 032 F1 and
-- F2). True only when the player doesn't own it as a toy, its data is loaded
-- (C_Item.GetItemNameByID gives a plain string), and then either C_Item.GetItemSpell gives nothing or
-- the item is a key (Rings.IsKeyItem: keys carry a hidden use spell, 032 F2). An unloaded item
-- (probe P1: no name and no spell until it loads), a missing API, a raise or a secret means "can't
-- tell": false, not refused. Keys are checked only once the name is known, so a refusal always has a
-- name and `add <id>` of an unloaded key waits for its data like any other item.
function Rings.ItemHasNoUse(itemID)
  if type(itemID) ~= "number" or IsSecret(itemID) or OwnsToy(itemID) ~= false then
    return false
  end
  local name = CallAPI("C_Item", "GetItemNameByID", itemID)
  if not IsPlainString(name) or name == "" then
    return false
  end
  if Rings.IsKeyItem(itemID) then
    return true
  end
  local read, spellName, spellID = ReadItemSpell(itemID)
  return read and spellName == nil and spellID == nil
end

--- The chat refusal for an item with no use (`name` is the client's item name).
function Rings.CANT_HOLD_ITEM_TEXT(name)
  return "Rings can't hold " .. name .. "."
end

-- Player-typed text echoed to chat: `|` doubled so it can't start an escape sequence.
local function EscapeTyped(text)
  return (text:gsub("|", "||"))
end

-- The same wording as an empty ring's tap (Ring.lua).
local function EmptyText(display)
  return ns.Ring.EMPTY_TEXT:format(display)
end

local function PrintUsage(note)
  for _, line in ipairs(ns.RingCommands.UsageLines()) do
    ns.Print(line)
  end
  if note then
    ns.Print(note)
  end
end

-- The name `list`, `remove` and the add messages show for one saved slice.
local function SliceName(slice)
  local display = ns.RingDisplay
  local info = display and display.EntryInfo(slice)
  if info and IsPlainString(info.name) and info.name ~= "" then
    return info.name
  end
  return slice.kind .. ":" .. slice.id
end

-- Rebuilds a ring's attributes from its saved record, or marks the rebuild for later.
local function Rebuild(ring)
  if not ring:SetSlices(ring.record.slices) then
    Rings.MarkRebuild(ring.id)
  end
end

---------------------------------------------------------------------------
-- add: resolving the entry text to { kind, id, name }
---------------------------------------------------------------------------
local function IsSpellKnown(id)
  if CallAPI("C_SpellBook", "IsSpellKnown", id) == true then
    return true
  end
  return CallAPI("C_SpellBook", "IsSpellInSpellBook", id) == true
end

local function ResolveItem(id)
  local itemID = CallAPI("C_Item", "GetItemInfoInstant", id)
  if type(itemID) ~= "number" or itemID <= 0 then
    return nil, Rings.UNKNOWN_ITEM_TEXT(id)
  end
  local name = CallAPI("C_Item", "GetItemNameByID", itemID)
  if not IsPlainString(name) then
    CallAPI("C_Item", "RequestLoadItemDataByID", itemID)
    name = "item:" .. itemID
  end
  return { kind = "item", id = itemID, name = name }
end

local function ResolveSpell(id, typedName)
  local name = CallAPI("C_Spell", "GetSpellName", id)
  if not IsPlainString(name) then
    name = typedName and EscapeTyped(typedName) or ("spell:" .. id)
  end
  if not IsSpellKnown(id) then
    return nil, "You don't know " .. name .. "."
  end
  return { kind = "spell", id = id, name = name }
end

-- Bags 0 (backpack) to NUM_BAG_SLOTS only: a reagent bag (Mainline's bag 5) would be skipped.
-- Whether Forever has one is unverified.
local function BagCount()
  local count = NUM_BAG_SLOTS
  if type(count) ~= "number" or count < 0 or count > 20 then
    count = Rings.FALLBACK_BAG_SLOTS
  end
  return count
end

-- Bag item whose full name matches `wanted` (lowercased). Returns item ID and name, or nil plus
-- whether some bag item's name wasn't cached yet (those are requested and skipped).
local function FindBagItem(wanted)
  local uncached, seen = false, {}
  for bag = 0, BagCount() do
    local slots = tonumber(CallAPI("C_Container", "GetContainerNumSlots", bag)) or 0
    for slot = 1, slots do
      local id = CallAPI("C_Container", "GetContainerItemID", bag, slot)
      if type(id) == "number" and not seen[id] then
        seen[id] = true
        local name = CallAPI("C_Item", "GetItemNameByID", id)
        if IsPlainString(name) then
          if string_lower(name) == wanted then
            return id, name
          end
        else
          uncached = true
          CallAPI("C_Item", "RequestLoadItemDataByID", id)
        end
      end
    end
  end
  return nil, uncached
end

local function FindSpellByName(name)
  local id = CallAPI("C_Spell", "GetSpellIDForSpellIdentifier", name)
  if type(id) ~= "number" then
    local info = CallAPI("C_Spell", "GetSpellInfo", name)
    id = type(info) == "table" and info.spellID or nil
  end
  if type(id) == "number" and id > 0 then
    return id
  end
  return nil
end

local function ResolveName(name)
  local itemID, itemNameOrLoading = FindBagItem(string_lower(name))
  if itemID then
    return { kind = "item", id = itemID, name = itemNameOrLoading }
  end
  local stillLoading = itemNameOrLoading == true
  local spellID = FindSpellByName(name)
  if spellID then
    return ResolveSpell(spellID, name)
  end
  local text = "Nothing called \"" .. EscapeTyped(name) .. "\" is in your bags or spellbook."
  if stillLoading then
    text = text .. " Some bag items are still loading; try again in a moment."
  end
  return nil, text
end

-- Spec 015: mounts, pets and toys are checked by ID (read-only collection calls). The name is
-- RingDisplay's (plain strings only), else "kind:id".
local function CollectionName(kind, id)
  local info = ns.RingDisplay and ns.RingDisplay.EntryInfo({ kind = kind, id = id })
  if info and IsPlainString(info.name) and info.name ~= "" then
    return info.name
  end
  return kind .. ":" .. id
end

local function ResolveMount(id)
  local display = ns.RingDisplay
  local collected, hidden
  if display then
    local _, _, _, _, isCollected, isHidden = display.MountInfo(id)
    collected, hidden = isCollected, isHidden
  end
  if collected ~= true or hidden == true then
    return nil, "You haven't collected that mount."
  end
  return { kind = "mount", id = id, name = CollectionName("mount", id) }
end

local function ResolvePet(id)
  local display = ns.RingDisplay
  if not (display and display.PetForSpecies(id)) then
    return nil, "You don't have that pet."
  end
  return { kind = "pet", id = id, name = CollectionName("pet", id) }
end

local function ResolveToy(id)
  local has = _G.PlayerHasToy
  local ok, owned = false, nil
  if type(has) == "function" then
    ok, owned = pcall(has, id)
  end
  if not ok or IsSecret(owned) or owned ~= true then
    return nil, "You don't own that toy."
  end
  return { kind = "toy", id = id, name = CollectionName("toy", id) }
end

-- Spec 030: an emote is checked only for a valid token (a token Blizzard no longer lists still
-- works). Its name is RingEmotes' display name.
local function ResolveEmote(token)
  local emotes = ns.RingEmotes
  if not RingData.IsValidEmoteToken(token) or not emotes then
    return nil, "Couldn't add that."
  end
  return { kind = "emote", id = token, name = emotes.DisplayName(token) }
end

Rings.RING_MACRO_TEXT = "Rings can't hold a macro that opens a ring."

local function ResolveMacro(id)
  local macros = ns.RingMacros
  macros.Reset()
  local macro = macros.Resolve(id)
  if macro then
    return { kind = "macro", id = id, name = macro.name }
  end
  return nil, macros.IsRingMacro(id) and Rings.RING_MACRO_TEXT or "Couldn't add that."
end

local function ResolveEntry(entry)
  if entry.kind == "macro" then
    return ResolveMacro(entry.id)
  elseif entry.kind == "emote" then
    return ResolveEmote(entry.id)
  elseif entry.kind == "item" then
    return ResolveItem(entry.id)
  elseif entry.kind == "spell" then
    return ResolveSpell(entry.id)
  elseif entry.kind == "mount" then
    return ResolveMount(entry.id)
  elseif entry.kind == "pet" then
    return ResolvePet(entry.id)
  elseif entry.kind == "toy" then
    return ResolveToy(entry.id)
  end
  return ResolveName(entry.name)
end

-- The picker lists that name lookups reuse (RingPicker.lua), by add keyword.
local COLLECTION_LISTS = { mount = "Mounts", pet = "Pets", toy = "Toys" }
local COLLECTION_UNKNOWN = { mount = "collected mount", pet = "pet", toy = "toy" }

-- ID of the listed row whose name is `name` (case-insensitive), or nil. Placeholder rows have no
-- real name yet and never match.
local function FindListed(kind, name)
  local picker = ns.RingPicker
  local list = picker and picker[COLLECTION_LISTS[kind]]
  if type(list) ~= "function" then
    return nil
  end
  local ok, rows = pcall(list, {})
  if not ok or type(rows) ~= "table" then
    return nil
  end
  local wanted = string_lower(name)
  for _, row in ipairs(rows) do
    if not row.loading and IsPlainString(row.name) and string_lower(row.name) == wanted then
      return row.id
    end
  end
  return nil
end

local function ToyFilterNote()
  local picker = ns.RingPicker
  local hiding = picker and picker.ToyFilterHiding
  if type(hiding) == "function" and select(2, pcall(hiding)) == true then
    return " Your Toy Box filters hide some toys (Collections > Toys)."
  end
  return ""
end

-- `add mount|pet|toy ...` text to a collection ID: id, or nil plus the message.
local function CollectionID(entry)
  local kind = entry.kind
  if entry.id then
    return entry.id
  elseif entry.spellID then
    local id = CallAPI("C_MountJournal", "GetMountFromSpell", entry.spellID)
    if type(id) == "number" and not IsSecret(id) and id > 0 then
      return id
    end
    return nil, "That isn't a mount."
  end
  local id = FindListed(kind, entry.name)
  if id then
    return id
  end
  local text = "No " .. COLLECTION_UNKNOWN[kind] .. " named " .. EscapeTyped(entry.name) .. "."
  return nil, kind == "toy" and (text .. ToyFilterNote()) or text
end

---------------------------------------------------------------------------
-- The ring's character macro (spec 008, made per character with an icon by spec 009)
---------------------------------------------------------------------------
--- The chat line about a v0.6.0 account macro with the ring's macro name (spec 009 rule 4).
function Rings.OldAccountMacroText(name)
  return "An older account macro named " .. name .. " also exists. It still works, but you can delete it in /macro."
end

local function HasMacroAPIs()
  for _, name in ipairs(Rings.MACRO_APIS) do
    if type(_G[name]) ~= "function" then
      return false
    end
  end
  return type(GetMacroIndexByName) == "function" or type(GetMacroInfo) == "function"
end

local function MacroLimit(key, fallback)
  local consts = type(Constants) == "table" and Constants.MacroConsts
  local max = type(consts) == "table" and consts[key]
  if type(max) ~= "number" or max < 1 then
    max = fallback
  end
  return max
end

local function MaxAccountMacros()
  return MacroLimit("MAX_ACCOUNT_MACROS", Rings.MACRO_FALLBACK_MAX)
end

local function MaxCharacterMacros()
  return MacroLimit("MAX_CHARACTER_MACROS", Rings.MACRO_CHAR_FALLBACK_MAX)
end

-- Account and character macro counts (0 when unreadable).
local function MacroCounts()
  local account, character = PassResults(pcall(GetNumMacros))
  return tonumber(account) or 0, tonumber(character) or 0
end

-- name, icon, body of the macro at `index`; nothing when GetMacroInfo is missing or raises.
local function MacroInfo(index)
  if type(GetMacroInfo) ~= "function" then
    return nil
  end
  return PassResults(pcall(GetMacroInfo, index))
end

-- Index of the macro called `name` among first..last, where `count` macros are in use. Uses
-- GetMacroIndexByName only when it answers inside that range (it returns the first match, which
-- may be in the other list); otherwise scans with GetMacroInfo.
local function FindMacro(name, first, last, count)
  if type(GetMacroIndexByName) == "function" then
    local index = PassResults(pcall(GetMacroIndexByName, name))
    if type(index) == "number" and not IsSecret(index) and index >= first and index <= last then
      return index
    end
  end
  for index = first, math_min(first + count - 1, last) do
    local found = MacroInfo(index)
    if IsPlainString(found) and found == name then
      return index
    end
  end
  return nil
end

-- Index of this character's macro called `name`, or nil (spec 009 rule 2).
local function FindCharacterMacro(name)
  local base = MaxAccountMacros()
  local _, count = MacroCounts()
  return FindMacro(name, base + 1, base + MaxCharacterMacros(), count)
end

-- Index of an account macro called `name`, or nil. Read only: nothing ever writes to it.
local function FindAccountMacro(name)
  local count = MacroCounts()
  return FindMacro(name, 1, MaxAccountMacros(), count)
end

local ICON_LOOKUPS = {
  item = { "C_Item", "GetItemIconByID" },
  spell = { "C_Spell", "GetSpellTexture" },
}

-- A mount, pet or toy slice's icon through RingDisplay.EntryInfo (spec 015), or nil. EntryInfo's
-- question-mark fallback is the path string, so it counts as no icon here.
local function EntryIcon(slice)
  local display = ns.RingDisplay
  local info = display and display.EntryInfo(slice)
  local icon = info and info.icon
  if IsSecret(icon) or icon == nil or RingData.IsQuestionMark(icon) then
    return nil
  end
  return icon
end

-- Slice 1's icon, for every slice kind; the question mark for an empty ring or a missing, secret
-- or unusable result (spec 009 rule 5).
local function WantedIcon(record)
  local slice = type(record) == "table" and type(record.slices) == "table" and record.slices[1]
  if type(slice) ~= "table" then
    return RingData.QUESTION_MARK_ICON
  end
  local lookup, icon = ICON_LOOKUPS[slice.kind]
  if lookup then
    icon = CallAPI(lookup[1], lookup[2], slice.id)
  else
    icon = EntryIcon(slice)
  end
  if not IsSecret(icon) and RingData.IsValidMacroIcon(icon) then
    return icon
  end
  return RingData.QUESTION_MARK_ICON
end

--- The icon a ring's macro wants (spec 009): slice 1's icon, or the question mark. For the editor's
-- tabs; never raises.
Rings.WantedIcon = WantedIcon

-- The macro's chosen icon (spec 009 rule 6), or nil when it can't be read or is secret.
local function CurrentIcon(index)
  local icon
  local api = C_Macro
  if type(api) == "table" and type(api.GetSelectedMacroIcon) == "function" then
    icon = PassResults(pcall(api.GetSelectedMacroIcon, index))
  else
    icon = select(2, MacroInfo(index))
  end
  if IsSecret(icon) then
    return nil
  end
  return icon
end

-- `wanted` when the macro's current icon is Sofabound's and differs from it; nil when the icon
-- stays (the player's, unreadable, or already right).
local function IconToSet(index, record, wanted)
  local current = CurrentIcon(index)
  if current == nil or current == wanted or not RingData.IsSofaboundIcon(current, record.macroIcon) then
    return nil
  end
  return wanted
end

-- The index a pcall'd CreateMacro / EditMacro returned, or nil when it raised or gave no index.
local function WrittenIndex(ok, index)
  if ok and type(index) == "number" and index >= 1 then
    return index
  end
  return nil
end

-- After a successful ring edit: gives the character macro slice 1's icon when its icon is
-- Sofabound's. Prints nothing; without the macro APIs or the macro, makes no macro call.
local function SyncMacroIcon(ring)
  if not HasMacroAPIs() then
    return
  end
  local index = FindCharacterMacro(ring.names.macro)
  if not index then
    return
  end
  local record = ring.record
  local icon = IconToSet(index, record, WantedIcon(record))
  if icon and WrittenIndex(pcall(EditMacro, index, nil, icon)) then
    record.macroIcon = icon
  end
end

-- Brings an existing character macro up to date with at most one EditMacro: a stale body is
-- rewritten and a Sofabound icon gets the wanted one. Returns the index to pick up, or false when
-- the edit raised.
local function UpdateMacro(index, record, body, wanted)
  local oldBody = select(3, MacroInfo(index))
  local newBody = nil
  if not IsPlainString(oldBody) or oldBody ~= body then
    newBody = body
  end
  local icon = IconToSet(index, record, wanted)
  if not newBody and not icon then
    return index
  end
  local ok, result = pcall(EditMacro, index, nil, icon, newBody)
  if not ok then
    return false
  end
  local written = WrittenIndex(ok, result)
  if written and icon then
    record.macroIcon = icon
  end
  return written or index
end

-- Creates the character macro with the wanted icon. Returns its index, nil when every character
-- slot is taken, or false when CreateMacro raised or gave no index.
local function CreateCharacterMacro(record, name, body, wanted)
  local _, count = MacroCounts()
  if count >= MaxCharacterMacros() then
    return nil
  end
  local index = WrittenIndex(pcall(CreateMacro, name, wanted, body, true))
  if not index then
    return false
  end
  record.macroIcon = wanted
  return index
end

--- Creates or updates `ring`'s character macro (spec 009 rules: the body clicks the ring's button,
-- the icon follows slice 1 while it's Sofabound's). Out of combat only. Returns `index, message,
-- note`: the macro's index (nil when there's none to place, with `message` saying why), and the
-- v0.6.0 account-macro line when such a macro exists (or nil). Prints nothing; `/sofa ring macro` and
-- the editor's Place both use it (spec 011 T10).
function Rings.EnsureMacro(ring)
  if InCombatLockdown() then
    return nil, Rings.COMBAT_TEXT
  end
  if not HasMacroAPIs() then
    return nil, Rings.NO_MACROS_TEXT
  end
  local record, name = ring.record, ring.names.macro
  local body, wanted = "/click " .. ring.names.button, WantedIcon(record)
  local note = FindAccountMacro(name) ~= nil and Rings.OldAccountMacroText(name) or nil
  local index = FindCharacterMacro(name)
  if index then
    index = UpdateMacro(index, record, body, wanted)
  else
    index = CreateCharacterMacro(record, name, body, wanted)
  end
  if index == nil then
    return nil, Rings.CHAR_MACROS_FULL_TEXT, note
  elseif not index then
    return nil, Rings.MACRO_FAILED_TEXT, note
  end
  return index, nil, note
end

local function Macro(ring)
  local index, message, note = Rings.EnsureMacro(ring)
  if index then
    PickupMacro(index)
    ns.Print("The " .. ring.names.macro .. " macro is on your cursor. Drop it on an action bar slot.")
  else
    ns.Print(message)
  end
  if note then
    ns.Print(note)
  end
end

-- After a ring edit that changed the saved record: the attributes, then the macro's icon.
local function Edited(ring)
  Rebuild(ring)
  SyncMacroIcon(ring)
end

-- After any successful edit: rebuild, macro icon, listeners.
local function Changed(ring)
  Edited(ring)
  NotifyChange(ring)
end

---------------------------------------------------------------------------
-- The edit API (spec 011 design decision 5): out of combat only; returns ok, message.
---------------------------------------------------------------------------
-- nil when an edit may go ahead, else the refusal text.
local function EditRefusal()
  if InCombatLockdown() then
    return Rings.COMBAT_TEXT
  end
  if status ~= "ready" then
    return Rings.UNAVAILABLE_TEXT
  end
  return nil
end

-- nil when `ring` is a created ring and edits may go ahead, else the refusal text.
local function RingRefusal(ring)
  local why = EditRefusal()
  if why then
    return why
  end
  if type(ring) ~= "table" or type(ring.key) ~= "string" or registry[ring.key] ~= ring then
    return Rings.NO_SUCH_RING_TEXT
  end
  return nil
end

-- The cleaned saved list and its usable records (Normalize is idempotent).
local function Usable()
  local rings, usable = RingData.Normalize(ns.charDB.rings)
  ns.charDB.rings = rings
  return rings, usable
end

-- Takes a ring out of the registry and the list order. Its frames stay (retired or idle).
local function Unregister(ring)
  if registry[ring.key] == ring then
    registry[ring.key] = nil
    pendingRebuild[ring.key] = nil
  end
  for i, entry in ipairs(ordered) do
    if entry == ring then
      table_remove(ordered, i)
      return
    end
  end
end

-- Rings.CreateRing that never raises: a raise counts like nil, and a ring it registered before
-- raising is taken back out and retired. Returns the ring or nil.
local function SafeCreateRing(record)
  local key = type(record) == "table" and KeyOf(record.id)
  local before = key and registry[key]
  local ok, ring = pcall(Rings.CreateRing, record)
  if ok and ring then
    return ring
  end
  local partial = key and registry[key]
  if partial and partial ~= before then
    Unregister(partial)
    pcall(partial.Retire, partial)
  end
  return nil
end

-- Creates the usable records among the first MAX_RINGS that have no ring yet (the first hidden
-- ring after a delete, spec 011 design decision 4) and puts the list order back in saved order, so
-- the session shows what a reload would. A create that fails leaves its record saved and hidden.
local function ShowVisible()
  local _, usable = Usable()
  local visible = RingData.Visible(usable)
  for _, record in ipairs(visible) do
    if not registry[RingData.Key(record.id)] then
      SafeCreateRing(record)
    end
  end
  local sorted, placed = {}, {}
  for _, record in ipairs(visible) do
    local ring = registry[RingData.Key(record.id)]
    if ring and ring.record == record and not placed[ring] then
      placed[ring] = true
      sorted[#sorted + 1] = ring
    end
  end
  for _, ring in ipairs(ordered) do
    if not placed[ring] then
      sorted[#sorted + 1] = ring
    end
  end
  ordered = sorted
end

--- Creates a ring with the lowest free numeric ID, appended to the saved list. No macro.
-- Returns true, ring; or false, message (8 or more saved rings, combat, rings unavailable, or the
-- create failed or raised: then nothing stays saved).
function Rings.Create()
  local why = EditRefusal()
  if why then
    return false, why
  end
  local rings, usable = Usable()
  local id = RingData.NextFreeID(usable)
  if not id then
    return false, Rings.MAX_RINGS_TEXT
  end
  local record = { id = id, slices = {} }
  rings.list[#rings.list + 1] = record
  local ring = SafeCreateRing(record)
  if not ring then
    -- e.g. another addon holds the button's global name: nothing stays saved.
    RingData.RemoveRecord(rings, record)
    return false, "Couldn't create " .. RingData.Names(id).display .. "."
  end
  NotifyChange(ring)
  return true, ring
end

local ADD_REFUSALS = {
  duplicate = function(name, display) return name .. " is already in " .. display .. "." end,
  full = function(_, display)
    return display .. " is full (" .. RingData.MAX_SLICES .. " slices). Remove one first."
  end,
}

-- Saves an already resolved { kind, id, name } into the ring (callers did the ring checks).
local function AddResolved(ring, resolved)
  if resolved.kind == "item" and Rings.ItemHasNoUse(resolved.id) then
    return false, Rings.CANT_HOLD_ITEM_TEXT(resolved.name)
  end
  local display = ring.names.display
  local ok, reason = RingData.AddSlice(ring.record, resolved.kind, resolved.id)
  if not ok then
    local refusal = ADD_REFUSALS[reason]
    return false, refusal and refusal(resolved.name, display) or ("Couldn't add " .. resolved.name .. ".")
  end
  Changed(ring)
  return true, "Added " .. resolved.name .. " to " .. display .. " (slice " .. #ring.record.slices .. ")."
end

--- Adds an item (`kind` "item", checked with C_Item.GetItemInfoInstant), a known spell ("spell"), a
-- collected mount ("mount", id = mountID), an owned pet ("pet", id = speciesID) or an owned toy
-- ("toy", id = item ID) to the ring, with `/sofa ring add`'s rules and texts. An emote ("emote",
-- id = a token such as "DANCE") and a macro ("macro", id = "<scope>:<name>") have string IDs. A macro
-- that opens a ring is refused, and so is an item with no use (Rings.ItemHasNoUse); an item whose data
-- isn't loaded is added. Returns ok, message.
function Rings.AddEntry(ring, kind, id)
  local why = RingRefusal(ring)
  if why then
    return false, why
  end
  if not RingData.IsValidSliceID(kind, id) then
    return false, "Couldn't add that."
  end
  local resolved, failed = ResolveEntry({ kind = kind, id = id })
  if not resolved then
    return false, failed
  end
  return AddResolved(ring, resolved)
end

---------------------------------------------------------------------------
-- `add <item>` with an item whose data isn't loaded yet (032 F1, probe P1: it has no name and no
-- spell until it loads, so the no-use rule can't be checked). The data is requested, nothing is
-- printed yet, and { ring ID, item ID } waits here (one per ring and item, not saved: a reload drops
-- it, silently). GET_ITEM_INFO_RECEIVED or ITEM_DATA_LOAD_RESULT for the item runs the add again
-- through Rings.AddEntry and prints its message once; a failed load prints the unknown-item text.
-- Whether those events fire on Forever after RequestLoadItemDataByID is unconfirmed (P1 only saw the
-- data by polling), so a C_Timer.After chain also checks every ITEM_POLL_SECONDS while anything waits:
-- a poll that sees the name finishes the add the same way, and after ITEM_POLL_COUNT polls the add
-- goes ahead unloaded, through Rings.AddEntry as before 032 F1 (not refused, since it can't be
-- checked), so the command is never silent. Event or poll, whichever comes first, prints once.
-- C_Timer is read at call time; without it only the events finish an add.
---------------------------------------------------------------------------
Rings.ITEM_POLL_SECONDS = 1
Rings.ITEM_POLL_COUNT = 10

local pendingItemAdds = {} -- { ringID, key, itemID, polls }, in request order
local polling = false -- a poll is queued
local SchedulePoll -- forward

local function IsPendingItemAdd(key, itemID)
  for _, pending in ipairs(pendingItemAdds) do
    if pending.key == key and pending.itemID == itemID then
      return true
    end
  end
  return false
end

-- True when `id` is a real item whose name isn't loaded: its data is requested and the add waits
-- (a repeat while it waits prints nothing either). False when the add can run now.
local function WaitForItem(ring, id)
  if not RingData.IsValidSliceID("item", id) then
    return false
  end
  local itemID = CallAPI("C_Item", "GetItemInfoInstant", id)
  if type(itemID) ~= "number" or IsSecret(itemID) or itemID <= 0 then
    return false
  end
  if IsPlainString(CallAPI("C_Item", "GetItemNameByID", itemID)) then
    return false
  end
  CallAPI("C_Item", "RequestLoadItemDataByID", itemID)
  if not IsPendingItemAdd(ring.key, itemID) then
    pendingItemAdds[#pendingItemAdds + 1] = {
      ringID = ring.id, key = ring.key, itemID = itemID, polls = Rings.ITEM_POLL_COUNT,
    }
  end
  SchedulePoll()
  return true
end

-- Runs a waiting add again (its data loaded, or the polls ran out) and prints its message.
local function FinishItemAdd(pending)
  local _, message = Rings.AddEntry(Rings.Get(pending.ringID), "item", pending.itemID)
  ns.Print(message)
end

-- One poll: finishes each waiting add whose name is now loaded, or whose polls ran out.
local function PollPendingItems()
  polling = false
  local due, kept = {}, {}
  for _, pending in ipairs(pendingItemAdds) do
    pending.polls = pending.polls - 1
    if pending.polls <= 0 or IsPlainString(CallAPI("C_Item", "GetItemNameByID", pending.itemID)) then
      due[#due + 1] = pending
    else
      kept[#kept + 1] = pending
    end
  end
  pendingItemAdds = kept
  for _, pending in ipairs(due) do
    FinishItemAdd(pending)
  end
  SchedulePoll()
end

-- Queues the next poll while anything waits (one at a time); nothing without C_Timer.
SchedulePoll = function()
  local after = C_Timer and C_Timer.After
  if polling or #pendingItemAdds == 0 or type(after) ~= "function" then
    return
  end
  polling = true
  after(Rings.ITEM_POLL_SECONDS, PollPendingItems)
end

-- The pending adds for `itemID`, taken out of the list (so the second load event finds none).
local function TakePendingItemAdds(itemID)
  local taken, kept = {}, {}
  for _, pending in ipairs(pendingItemAdds) do
    if pending.itemID == itemID then
      taken[#taken + 1] = pending
    else
      kept[#kept + 1] = pending
    end
  end
  pendingItemAdds = kept
  return taken
end

local function OnItemLoaded(itemID, success)
  if #pendingItemAdds == 0 or type(itemID) ~= "number" or IsSecret(itemID) then
    return
  end
  local failed = success == false
  for _, pending in ipairs(TakePendingItemAdds(itemID)) do
    if failed then
      ns.Print(Rings.UNKNOWN_ITEM_TEXT(itemID))
    else
      FinishItemAdd(pending)
    end
  end
end

ns.RegisterEvent("GET_ITEM_INFO_RECEIVED", OnItemLoaded)
ns.RegisterEvent("ITEM_DATA_LOAD_RESULT", OnItemLoaded)

-- The "no such slice" text for a ring with `count` slices.
local function NoSuchSlice(display, count)
  return display .. " has no such slice. Pick 1 to " .. count .. " (see /sofa ring list)."
end

-- Refusal for a slot edit on `ring`: the ring checks, then an empty ring.
local function SlotRefusal(ring)
  local why = RingRefusal(ring)
  if why then
    return why
  end
  if #ring.record.slices == 0 then
    return EmptyText(ring.names.display)
  end
  return nil
end

local function IsSlot(slices, n)
  return type(n) == "number" and slices[n] ~= nil
end

--- Removes slot `slot`; later slices shift down. Returns ok, message.
function Rings.RemoveSlot(ring, slot)
  local why = SlotRefusal(ring)
  if why then
    return false, why
  end
  local display, slices = ring.names.display, ring.record.slices
  local name = IsSlot(slices, slot) and SliceName(slices[slot])
  if not name or not RingData.RemoveSlice(ring.record, slot) then
    return false, NoSuchSlice(display, #slices)
  end
  Changed(ring)
  return true, "Removed " .. name .. " from " .. display .. "."
end

--- Moves slot `from` to slot `to`; the slices between shift. Returns ok, message.
function Rings.MoveSlot(ring, from, to)
  local why = SlotRefusal(ring)
  if why then
    return false, why
  end
  local display, slices = ring.names.display, ring.record.slices
  local slice = IsSlot(slices, from) and slices[from]
  if not slice or not RingData.MoveSlice(ring.record, from, to) then
    return false, NoSuchSlice(display, #slices)
  end
  Changed(ring)
  return true, "Moved " .. SliceName(slice) .. " to slot " .. to .. " of " .. display .. "."
end

--- Swaps slots `a` and `b`. Returns ok, message.
function Rings.SwapSlots(ring, a, b)
  local why = SlotRefusal(ring)
  if why then
    return false, why
  end
  local display, slices = ring.names.display, ring.record.slices
  if not RingData.SwapSlices(ring.record, a, b) then
    return false, NoSuchSlice(display, #slices)
  end
  Changed(ring)
  return true, "Swapped slots " .. a .. " and " .. b .. " of " .. display .. "."
end

--- Empties the ring. Returns ok, message.
function Rings.ClearRing(ring)
  local why = RingRefusal(ring)
  if why then
    return false, why
  end
  RingData.Clear(ring.record)
  Changed(ring)
  return true, ring.names.display .. " is now empty."
end

Rings.BAD_STYLE_TEXT = "That isn't a ring style."

-- The message after a successful SetStyle (`style` nil: Default).
local function StyleText(ring, style)
  local names, display = RingData.STYLE_NAMES, ring.names.display
  if style then
    return display .. " now uses the " .. names[style] .. " style."
  end
  return display .. " now uses the default style (" .. names[mainStyle] .. ")."
end

--- Sets the ring's own style: "ring", "flyout" or nil (Default, saved as no value). When the
-- style in use changes, any open ring is closed first. The slices and macro aren't touched.
-- Setting the style that's already saved changes nothing. Returns ok, message.
function Rings.SetStyle(ring, style)
  local why = RingRefusal(ring)
  if why then
    return false, why
  end
  if style ~= nil and not RingData.IsValidStyle(style) then
    return false, Rings.BAD_STYLE_TEXT
  end
  local record = ring.record
  if record.style == style then
    return true, StyleText(ring, style)
  end
  if RingData.EffectiveStyle(style, mainStyle) ~= ring.style then
    CloseAll()
  end
  record.style = style
  ApplyStyle(ring)
  NotifyChange(ring)
  return true, StyleText(ring, style)
end

---------------------------------------------------------------------------
-- Delete and rename (spec 011 T5)
---------------------------------------------------------------------------
--- The refusal when this character already has a macro with the new ring's name (user decision).
function Rings.RENAME_MACRO_TAKEN_TEXT(newID)
  return "You already have a macro named " .. RingData.Names(newID).macro
    .. ". Delete or rename it in /macro, then try again."
end

--- The refusal when another saved ring already has the ID (any case).
function Rings.RING_EXISTS_TEXT(newID)
  return "There's already a ring named " .. newID .. "."
end

local function IsCharacterIndex(index)
  local base = MaxAccountMacros()
  return type(index) == "number" and index > base and index <= base + MaxCharacterMacros()
end

-- Deletes this character's macro with the ring's name. Returns "deleted", "none" (no such
-- macro), "failed" (DeleteMacro raised) or "unknown" (no macro API to look with).
local function DeleteRingMacro(names)
  if not HasMacroAPIs() or type(DeleteMacro) ~= "function" then
    return "unknown"
  end
  local index = FindCharacterMacro(names.macro)
  if not IsCharacterIndex(index) then
    return "none"
  end
  return pcall(DeleteMacro, index) and "deleted" or "failed"
end

local DELETE_TEXTS = {
  deleted = function(names) return "Deleted " .. names.display .. " and its macro " .. names.macro .. "." end,
  none = function(names) return "Deleted " .. names.display .. ". It had no macro." end,
  unknown = function(names) return "Deleted " .. names.display .. "." end,
  failed = function(names)
    return "Deleted " .. names.display .. ", but couldn't delete its macro " .. names.macro
      .. ". Delete it in /macro."
  end,
}

--- Deletes the ring `id`: retires its frames, removes its saved record (and saved macro icon),
-- deletes this character's macro with its name (never an account macro) and creates the first
-- hidden saved ring, if any. Returns ok, message.
function Rings.Delete(id)
  local ring = Rings.Get(id)
  local why = RingRefusal(ring)
  if why then
    return false, why
  end
  local names = ring.names
  ring:Retire() -- closes the ring (and its session) first
  RingData.RemoveRecord((Usable()), ring.record)
  Unregister(ring)
  local macro = DeleteRingMacro(names)
  ShowVisible()
  NotifyChange(ring)
  return true, DELETE_TEXTS[macro](names)
end

-- Moves `ring` to new frames for record.id = newID, at the same list place. Returns the new ring,
-- or nil with record.id and the old ring restored.
local function MoveToID(ring, newID)
  local record, oldID = ring.record, ring.record.id
  ring:Retire() -- closes the ring (and its session) first; its globals stay idle
  record.id = newID
  local ok, moved = pcall(ns.Ring.New, record)
  if not ok or not moved then
    record.id = oldID
    -- Ring.New reuses the retired instance for its own exact name.
    local back
    ok, back = pcall(ns.Ring.New, record)
    if ok and back == ring then
      ApplyStyle(ring)
      Rebuild(ring)
    else
      Unregister(ring) -- can't happen; a reload brings the ring back from saved data
    end
    return nil
  end
  registry[ring.key] = nil
  pendingRebuild[ring.key] = nil
  registry[moved.key] = moved
  local placed = false
  for i, entry in ipairs(ordered) do
    if entry == ring then
      ordered[i] = moved
      placed = true
      break
    end
  end
  if not placed then
    ordered[#ordered + 1] = moved
  end
  EnsureWatcher(moved)
  ApplyStyle(moved)
  Rebuild(moved)
  return moved
end

-- Renames this character's macro (found as `index` under the old name) to ring `newID`'s name,
-- with a body that clicks the new button: one EditMacro, which keeps its action bar slots. Returns
-- the text added to the rename message.
local function RenameRingMacro(index, oldNames, newID)
  local newNames = RingData.Names(newID)
  if not IsCharacterIndex(index) then
    return ""
  end
  local body = "/click " .. newNames.button
  if WrittenIndex(pcall(EditMacro, index, newNames.macro, nil, body)) then
    return " Its macro is now " .. newNames.macro .. "."
  end
  return " Couldn't rename its macro " .. oldNames.macro .. "; make a new one with /sofa ring "
    .. newID .. " macro."
end

-- The index of this character's macro for `ring`, and whether another character macro already
-- has the new ring's name. Without the macro APIs: nil, false (the check is skipped).
local function MacroForRename(oldNames, newNames)
  if not HasMacroAPIs() then
    return nil, false
  end
  local own = FindCharacterMacro(oldNames.macro)
  local taken = FindCharacterMacro(newNames.macro)
  return own, taken ~= nil and taken ~= own
end

--- Renames the ring `id` to `newID` (spec 008 ID rules, unique in any case among saved rings): new
-- frames (or reused idle ones), the same list place, slices and saved macro icon, and this
-- character's macro renamed with a body clicking the new button. Refused, with nothing changed,
-- when this character already has another macro with the new name. Returns ok, message.
function Rings.Rename(id, newID)
  local ring = Rings.Get(id)
  local why = RingRefusal(ring)
  if why then
    return false, why
  end
  if not RingData.IsValidID(newID) then
    return false, RingData.ID_RULES_TEXT
  end
  local _, usable = Usable()
  if not RingData.IsIDFree(usable, newID, ring.record) then
    return false, Rings.RING_EXISTS_TEXT(newID)
  end
  local oldNames, newNames = ring.names, RingData.Names(newID)
  if newID == ring.id then
    return true, oldNames.display .. " already has that name."
  end
  local macroIndex, taken = MacroForRename(oldNames, newNames)
  if taken then
    return false, Rings.RENAME_MACRO_TAKEN_TEXT(newID)
  end
  local moved = MoveToID(ring, newID)
  if not moved then
    return false, "Couldn't rename " .. oldNames.display .. "."
  end
  local macroText = RenameRingMacro(macroIndex, oldNames, newID)
  ShowVisible()
  NotifyChange(moved)
  return true, "Renamed " .. oldNames.display .. " to " .. newNames.display .. "." .. macroText
end

---------------------------------------------------------------------------
-- Subcommands
---------------------------------------------------------------------------
local function List(record, display)
  local slices = record.slices
  if #slices == 0 then
    ns.Print(EmptyText(display))
    return
  end
  ns.Print(display .. ":")
  for i, slice in ipairs(slices) do
    ns.Print("  " .. i .. ". " .. SliceName(slice) .. " (" .. slice.kind .. ")")
  end
end

local function Add(ring, rest)
  local entry = ns.RingCommands.ParseEntry(rest)
  if not entry then
    ns.Print("Add what? /sofa ring add <item or spell>, or add mount|pet|toy <name or link>")
    return
  end
  if entry.kind == "usage" then
    ns.Print(ns.RingCommands.COLLECTION_USAGE[entry.word])
    return
  end
  local _, message
  if COLLECTION_LISTS[entry.kind] then
    local refusal = RingRefusal(ring)
    local id, why
    if not refusal then
      id, why = CollectionID(entry)
    end
    if id then
      _, message = Rings.AddEntry(ring, entry.kind, id)
    else
      message = refusal or why
    end
  elseif entry.kind == "name" then
    -- Names resolve here (bags, then spellbook); the save goes through the same checks.
    local resolved, why = ResolveName(entry.name)
    if resolved then
      local refusal = RingRefusal(ring)
      if refusal then
        message = refusal
      else
        _, message = AddResolved(ring, resolved)
      end
    else
      message = why
    end
  elseif entry.kind == "item" and not RingRefusal(ring) and WaitForItem(ring, entry.id) then
    return -- printed once the item's data loads (see WaitForItem)
  else
    _, message = Rings.AddEntry(ring, entry.kind, entry.id)
  end
  ns.Print(message)
end

local function Remove(ring, rest)
  local index = string_match(rest, "^%d+$") and tonumber(rest)
  local _, message = Rings.RemoveSlot(ring, index or 0)
  ns.Print(message)
end

local function Clear(ring)
  local _, message = Rings.ClearRing(ring)
  ns.Print(message)
end

local function ParseSlot(text)
  local a, b = string_match(text, "^(%d+)%s+(%d+)$")
  if a then
    return tonumber(a), tonumber(b)
  end
  return nil
end

local function Move(ring, rest)
  local display, count = ring.names.display, #ring.record.slices
  if count == 0 then
    ns.Print(EmptyText(display))
    return
  end
  local from, to = ParseSlot(rest)
  if not from or from < 1 or from > count or to < 1 or to > count then
    ns.Print(NoSuchSlice(display, count) .. " Use /sofa ring move <from> <to>.")
    return
  end
  local _, message = Rings.MoveSlot(ring, from, to)
  ns.Print(message)
end

local function Delete(ring)
  local _, message = Rings.Delete(ring.id)
  ns.Print(message)
end

local function Rename(ring, rest)
  if rest == "" then
    ns.Print(ns.RingCommands.RENAME_USAGE)
    return
  end
  local _, message = Rings.Rename(ring.id, rest)
  ns.Print(message)
end

local EDITS = {
  add = Add, remove = Remove, clear = Clear, macro = Macro, move = Move, delete = Delete,
  rename = Rename,
}

--- The text for a saved ring past the first MAX_RINGS, which has no frames this session.
function Rings.HIDDEN_RING_TEXT(id)
  return RingData.Names(id).display .. " isn't shown (only the first " .. RingData.MAX_RINGS
    .. " rings are). Delete a ring to show it."
end

--- The text for an ID that isn't a saved ring (the typed ID's `|` doubled).
function Rings.UNKNOWN_RING_TEXT(typed)
  return "No ring named " .. EscapeTyped(typed) .. ". /sofa ring list shows your rings."
end

-- The saved records the player can see: the first MAX_RINGS usable ones (empty without saved data).
local function VisibleRecords()
  if type(ns.charDB) ~= "table" then
    return {}
  end
  local _, usable = Usable()
  return RingData.Visible(usable)
end

local function IsVisible(record)
  for _, visible in ipairs(VisibleRecords()) do
    if visible == record then
      return true
    end
  end
  return false
end

local function ListAll()
  local records = VisibleRecords()
  if #records == 0 then
    ns.Print(Rings.NO_RINGS_TEXT)
    return
  end
  for _, record in ipairs(records) do
    local count = #record.slices
    ns.Print(RingData.Names(record.id).display .. ": " .. count .. (count == 1 and " slice" or " slices"))
  end
end

local function OpenEditor()
  local editor = ns.RingEditor
  if type(editor) == "table" and type(editor.Open) == "function" then
    editor.Open()
  else
    PrintUsage()
  end
end

local function NewRing()
  local ok, result = Rings.Create()
  ns.Print(ok and ("Created " .. result.names.display .. ".") or result)
end

-- Handles the subcommands that take no ring. Returns true when it did.
local function HandleNoRing(parsed)
  if parsed.sub == "open" then
    OpenEditor()
  elseif parsed.sub == "new" then
    if InCombatLockdown() then
      ns.Print(Rings.COMBAT_TEXT)
    else
      NewRing()
    end
  elseif parsed.sub == "list" and not parsed.id then
    ListAll()
  else
    return false
  end
  return true
end

-- The saved record a command without an ID means: the first visible ring.
local function DefaultRecord()
  return VisibleRecords()[1]
end

--- `/sofa ring ...` handler. `list` works in combat; every edit is refused there.
function Rings.HandleCommand(args)
  local parsed = ns.RingCommands.Parse(args)
  if not parsed.ok then
    if parsed.reason == "badid" then
      ns.Print(RingData.ID_RULES_TEXT)
    elseif parsed.reason == "spaces" then
      PrintUsage(ns.RingCommands.SPACES_NOTE)
    else
      PrintUsage()
    end
    return
  end
  if HandleNoRing(parsed) then
    return
  end
  local record
  if parsed.id then
    record = Rings.Record(parsed.id)
    if not record then
      ns.Print(Rings.UNKNOWN_RING_TEXT(parsed.id))
      return
    end
  else
    record = DefaultRecord()
    if not record then
      ns.Print(Rings.NO_RINGS_TEXT)
      return
    end
  end
  if parsed.sub == "list" then
    List(record, RingData.Names(record.id).display)
    return
  end
  if InCombatLockdown() then
    ns.Print(Rings.COMBAT_TEXT)
    return
  end
  local ring = Rings.Get(record.id)
  if not ring then
    ns.Print(IsVisible(record) and Rings.UNAVAILABLE_TEXT or Rings.HIDDEN_RING_TEXT(record.id))
    return
  end
  local edit = EDITS[parsed.sub]
  if edit then
    edit(ring, parsed.rest)
  else
    PrintUsage()
  end
end

ns.RegisterSlashCommand("ring", Rings.HandleCommand, "Manage your controller item rings (see /sofa ring help)")
