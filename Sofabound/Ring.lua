-- One controller item ring (spec 008): a hidden secure button that a macro clicks
-- (`/click SofaboundRing<ID>`), a protected ring frame, and a close button. B is bound to the close
-- button while the ring is open, unless the action bar buttons are watched (see below) and the session
-- isn't a Press A one. Tap once to open, aim with the right stick, tap again to use the slice the stick
-- points at (or close with the stick centered). Every ring is an instance made by
-- Ring.New(record); there is no module-level "the ring".
--
-- Sessions: one ring is open at a time. The header's `opener-index` is the ring whose button opened
-- the open "session"; that ring is the one shown. Its button keeps `open` = true for the whole
-- session, so its next tap is the second tap, which reads the slot from the stick and the slice
-- action from its own button. Tapping any other ring's button closes the session and opens that
-- ring fresh. `session` is a number that goes up each time a ring opens; closing doesn't change it.
-- Spec 025 removed spec 011's paging between rings, so a ring never binds LB or RB: they do their
-- normal action while a ring is open.
--
-- Watching the action bar buttons (spec 023): RingBarWatch.lua wraps Blizzard's 32 gamepad bar
-- buttons with BAR_PRE_SNIPPET and BAR_POST_SNIPPET. After a press has run Blizzard's click, they end
-- the session that was open before it, if it's still open. The header's `bars-watched` attribute
-- turns them on, and the open snippet then binds B only in a Press A session. It's set once all 32
-- wraps are confirmed, and never cleared. Until then, those two snippets do nothing and B closes the
-- ring through the close button. If it's set while a ring is open, B stays bound to the close button
-- until that session ends.
--
-- Press A (spec 043): one button for all rings, SofaboundRing_Use, uses the lit slice (USE_SNIPPET). The
-- header's `press-open` marks a session opened in that mode. Everything goes by it, never by the saved
-- option, which a mouse click can change while a ring is open.
-- The lit slice is `flick-aim`, else the slot the live stick points at; Ring.GetFlickAim and
-- RingDisplay.AimedSlot follow the same rule, so A always uses what's lit.
--
-- Flicking the right stick (spec 026): four flick buttons, one per stick key (F5; Ring.FLICK_NAMES:
-- SofaboundRing_FlickUp, _FlickDown, _FlickLeft and _FlickRight), made once with the header. While
-- `flick-enabled` or `press-enabled` is set, the open snippet binds each of the right stick's four
-- direction keys (PADRSTICKUP, PADRSTICKDOWN, PADRSTICKLEFT and PADRSTICKRIGHT) on the header to its
-- own flick button, with the mouse-button names KeyUp, KeyDown, KeyLeft and KeyRight, so their shared snippet
-- (FLICK_SNIPPET) knows which key fired. In game, with all four keys on one button, the last key let go
-- after a roll usually sent no click; with one button per key every release arrived (spec 026 F5's key
-- test). The keys fire only while the game's
-- GamePadStickAxisButtons setting is on; they are key bindings, not stick events. That setting is on only
-- while a ring session is open (spec 026 F3): an insecure post-hook on the header's OnAttributeChanged
-- (OnHeaderAttributeChanged) watches `opener-index` alone and tells RingFlick.SessionChanged when it's
-- set (open) or cleared (closed), and RingFlick.lua switches the setting. The open snippet sets it after
-- binding the keys, and the close-all snippet clears it on every close path. Attribute changes reach the
-- hook whether or not the UI is shown (a ring closed under Alt-Z included), in and out of combat.
-- The flick state is on the header: `flick-aim` (the last slot a reading past the dead zone pointed at)
-- and `flick-key-<name>` (that key's DOWN was seen). The close-all snippet resets it with the bindings,
-- so every close path ends both.
-- At a push (a DOWN for a key not marked) the reading often lags behind the key (in game 0.26-0.30
-- while the key had fired past about 0.5, still pointing the right way; spec 026 F1). So a push takes
-- its aim from a reading down to Ring.FLICK_PUSH_DEAD from center, and under that from the key's own
-- direction (up 1, right 3, down 5, left 7) unless another stick key is already marked down (a
-- diagonal's second key: the aim it has is kept). Every other event uses only readings past the dead
-- zone, and with the stick far out (at least Ring.FLICK_FAR) it aims from the keys still marked instead
-- (F4): one key its side, two neighbors the corner between, if that's the reading's slot or next to
-- it. Rolling at full tilt, the keys change about 30 degrees either side of each corner, so a reading
-- alone would aim only at corners; the held keys follow what the player sees.
-- The client doesn't deliver these keys' events cleanly (spec 026's probe): on diagonals a release has
-- arrived as a DOWN for a key that's already down, a reading at a push can lag into the center, and a
-- release can still be lost. So the release is judged by where the stick is, not by counting presses:
-- a DOWN for a key not marked is a push and never uses anything; an UP, or a DOWN for a marked key, with
-- the stick back inside the center box (each axis within Ring.FLICK_CENTER) unmarks that key, and uses
-- the aimed entry only when no other stick key is still marked (F4: at half tilt the keys change inside
-- the box while another is held). A lost release uses nothing and leaves the ring open. A secure
-- action button acts only on the edge `useOnKeyDown` names (Blizzard's SecureTemplates.lua), so the
-- snippet sets it to the event's edge before letting the click run. Each flick button's PostClick
-- handles pets, mounts and emotes like the ring button's, on either edge.
--
-- Retire and reuse (spec 011): ring:Retire() closes the ring, clears its slices and sets the
-- `retired` attribute on its button (the open snippet refuses it). The instance keeps its
-- registration index and header frameref, so a later Ring.New for exactly the same button name
-- reuses it instead of making new frames.
--
-- Rules for this file (combat and taint):
--  * Global names follow the spec's patterns, from RingData.Names: SofaboundRing<ID> (the
--    button) and SofaboundRing<ID>_Close (the close button, named because SetBindingClick binds
--    by name). They must be global for `/click` and SetBindingClick (CLAUDE.md's
--    Sofabound-prefixed global-name exception). IDs can't contain "_", so no ring's button can
--    take another ring's close-button name. Ring.New refuses when either name already exists,
--    unless both are a retired instance's own frames with exactly that name (reuse).
--  * The flick buttons are SofaboundRing_FlickUp, _FlickDown, _FlickLeft and _FlickRight (spec 026 F5),
--    bound by name like the close buttons. The "_" means no ring button (SofaboundRing<ID>) can take
--    one. If a frame already has any of the four names, no flick button is made or wrapped: rings still
--    work, and the open snippet binds no stick key (it checks all four of the header's framerefs).
--    SofaboundRing_Use follows the same rules. Without it, a Press A session works as Flick.
--  * The ring frame and the header stay unnamed.
--  * The header's OnAttributeChanged hook (spec 026 F3) is insecure and runs inside the snippets'
--    SetAttribute, in combat too. It only reads (`opener-index`) and calls RingFlick.SessionChanged,
--    looked up at call time, under xpcall: an error there is reported (geterrorhandler) but can't stop
--    a snippet. It never writes
--    attributes or bindings. It's set once, when the header is made (out of combat).
--  * In combat only the restricted environment changes anything: the snippets below set `open`,
--    `type`, `item`, `spell`, `toy`, `pet-guid`, `mount-id`, `emote-token`, `macro-tapped` (and clear `macro` and
--    `macrotext`), `opener-index`, `session` and `press-open`, show/hide ring frames, and bind or unbind A and B;
--    the flick snippet sets the same action attributes, `macro` and `useOnKeyDown` on the flick button it runs on,
--    and `flick-aim` and `flick-key-*` on the header; the A button's snippet sets the action attributes and `macro`
--    on that button; and the open snippet binds the four stick keys.
--    Insecure code sets attributes and framerefs only out of combat; every insecure API returns
--    false (or nil) in combat and changes nothing.
--  * Pets (spec 015 T6): the game doesn't run a secure button's macro text when a macro pressed the
--    button, and the ring button is always pressed by the ring's action-bar macro. So a pet slice
--    has no secure action: the snippet clears `type` and stores the GUID in `pet-guid`, and the ring
--    button's insecure PostClick (set once at creation, out of combat) calls
--    C_PetJournal.SummonPetByGUID on that up click, out of combat only. PostClick never writes
--    attributes.
--  * Mounts work the same way: the snippet clears `type` and stores the mount ID in `mount-id`, and
--    PostClick calls C_MountJournal.SummonByID, out of combat only. Casting a mount's spell isn't
--    reliable: in game (2026-11-30) Summon Warhorse wasn't summoned from a ring by spell ID or by
--    name, but SummonByID summoned it. SummonByID(0) summons a random favorite, so only a positive
--    whole number below 2^31 is ever passed. These two summons are the only collections calls in
--    this file and the only ones in the addon that change anything.
--  * In combat a mount pick never summons. If the picked mount is the active one, PostClick calls
--    the global Dismount() instead (what /dismount calls); the user says a mount on the action
--    bar can dismount in combat too. Checked in game with a temporary hook, with no errors (2026-11-30).
--  * Emotes (spec 030) work the same way, but in combat too: the snippet clears `type` and stores the
--    token in `emote-token`, and PostClick calls C_ChatInfo.PerformEmote with it (the player's own
--    faction cheer swapped in, ns.RingEmotes.PlayerToken), in and out of combat. In game (spec 030 P1,
--    2026-12-08) an insecure PerformEmote from the PostClick of a macro-pressed secure button played the
--    emote in and out of combat with no errors or blocked actions. A secure `/emote` macro text can't
--    be used (macro text doesn't run on a button a macro pressed, as for pets). Its result is ignored
--    and nothing is printed. BuffThanks.lua has the only other C_ChatInfo call.
--  * Macros (spec 042) run by flick or A, never by a second tap: the ring button is pressed by a
--    macro, and the game won't run one macro from inside another. A second tap sets
--    `macro-tapped`, and PostClick shows red text.
--  * One binding owner per session: the header. Unless `bars-watched` is set, or always in a Press A
--    session, the open snippet binds PAD2 (the opener's close button) on the header, which is never
--    hidden. A Press A session also binds PAD1 (the A button). While `flick-enabled` or `press-enabled` is
--    set, it also binds the four stick keys there (each to its flick button). The close-all snippet
--    clears them all and resets the flick state and `press-open`, and every close path ends in it: use
--    (by a second tap, a flick or A), the close button, a centered tap, a watched press, spec 025's
--    button presses (CloseAll), the state driver, CloseAll, SetSlices, Close or Retire on the ring in
--    the session, and opening a ring.
--  * Flick pets, mounts and emotes: each flick button's insecure PostClick (set once at creation, out
--    of combat) summons, dismounts or performs exactly like the ring button's, but on either edge,
--    because a mislabeled release is a down click. The snippet clears `pet-guid`, `mount-id` and
--    `emote-token` on every event it gets, so a value there comes only from this click's pick. It
--    never writes attributes, opens the editor or prints.
--  * Insecure code never shows a ring frame. It hides one only by running the close snippets
--    through SecureHandlerExecute, out of combat.
--  * One shared header (SecureHandlerStateTemplate) holds every ring's frameref, the
--    enabled flag, the flick flag (`flick-enabled`, spec 026: whether RingFlick.lua says flick is
--    active; set out of combat only, through Ring.SetFlickEnabled), the same for Press A
--    (`press-enabled`, Ring.SetPressEnabled), the flick buttons' and the A button's framerefs
--    (`ring-flick-<KeyName>`, `ring-use`), the flick state and `press-open`, the stick
--    index, the session's opener and number,
--    the close snippets and the state driver that closes rings on death, vehicle UI or a pet battle. A new ring
--    only registers itself with it.
--  * Nothing touches Blizzard's gamepad-mode binding groups, its binding manager or its
--    Start-button menu (their names are kept out of this file for the static checks), and no
--    Blizzard templates other than the secure ones (SecureActionButtonTemplate,
--    SecureFrameTemplate, SecureHandlerStateTemplate). CameraHold.lua makes the camera hold frame.
--  * No frame here has a stick handler, the flick buttons included (the stick's direction keys are
--    key bindings, not stick events). In game, on plain frames out of combat, any addon handler
--    blocked both sticks, and stick input with no handler blocked nothing (spec 023). A protected
--    ring frame with no handler (the snippets still call EnableGamePadStick on it) still needs its
--    in-game check (AC29). While a ring is open, and
--    just after it closes, CameraHold's frame holds the camera instead. Insecure OnShow and OnHide
--    scripts on the ring frames turn it on and start the hold after closing.
--  * The ring frame's slices, highlight, title and text are plain unprotected children made by
--    RingDisplay.Attach (optional: checked at call time). They redraw themselves when the secure
--    code shows the frame, and never set attributes.
--  * Snippets run in Blizzard's restricted environment: their text (comments included) never
--    contains the word for a Lua closure or any table-constructor brace, and they use only
--    math.*, tonumber, frame handles and GetGamePadState. The slot math (always 8 fixed slots)
--    is not retyped here; it is RingMath.SnippetFragment(), shared with the insecure highlight.
--  * Only a snippet's `self` can be a frame handle: the client scrubs every other argument
--    (RunAttribute's extras included) to strings, numbers and booleans, so a handle passed there
--    arrives as nil. Snippets pass a ring's registration index (attribute `ring-index` on its
--    button and close button) and look the ring up on the header as frameref `ring-<index>`.
local _, ns = ...

local pcall, setmetatable, tonumber, tostring, type, ipairs, xpcall =
  pcall, setmetatable, tonumber, tostring, type, ipairs, xpcall
local math_floor = math.floor
local CreateFrame, InCombatLockdown, UIParent = CreateFrame, InCombatLockdown, UIParent
local _G = _G
-- SecureHandler*, RegisterStateDriver and C_GamePad are read at call time (T7's Rings.lua will
-- check they exist before creating any ring).

local RingMath, RingData, CameraHold = ns.RingMath, ns.RingData, ns.CameraHold

local Ring = {}
ns.Ring = Ring

Ring.FALLBACK_STICK_INDEX = 2 -- the right stick on a standard pad when the lookup fails
Ring.MAX_STICKS = 8           -- how far the stick-name lookup looks without a stickCount
Ring.FRAME_SIZE = 320
-- `@player`: a bare [dead] checks the target, so a dead mob still targeted after a kill blocked rings.
Ring.STATE_DRIVER = "[@player,dead][vehicleui][petbattle] block; open"
Ring.CAMERA_STICK_NAME = "Camera" -- the stick config name the camera follows
Ring.CAMERA_HOLD_MAX = 0.5 -- seconds the camera stays held after a ring closes, at most
-- Spec 026 F5: the four flick buttons' global names, one per stick key, by the mouse-button name the
-- open snippet passes for that key (bound by name; see the file header), and the center box a flick's
-- release is read in (each axis within this; the stick keys let go at about 0.5).
Ring.FLICK_NAMES = {
  KeyUp = "SofaboundRing_FlickUp",
  KeyDown = "SofaboundRing_FlickDown",
  KeyLeft = "SofaboundRing_FlickLeft",
  KeyRight = "SofaboundRing_FlickRight",
}
Ring.FLICK_CENTER = 0.5
-- The A button's global name (spec 043), bound by name too.
Ring.USE_NAME = "SofaboundRing_Use"
-- Spec 026 F4: at least this far from the center, an event other than a push aims from the stick keys
-- held (one key: its side; two next to each other: the corner between) when that slot is the reading's
-- or next to it. At full tilt the reading was 1.0 to 1.13 in game; a diagonal flick's first key lets go
-- at about 0.6, and half-tilt rolls read about 0.5 to 0.6, so those stay on the reading.
Ring.FLICK_FAR = 0.8
-- Spec 026 F1: at a push, a reading at least this far from the center (but under the dead zone) still
-- picks the slot it points at.
Ring.FLICK_PUSH_DEAD = 0.15

---------------------------------------------------------------------------
-- Restricted snippets (built once). See the file header for the text rules.
---------------------------------------------------------------------------
-- Header attribute: hides one ring's frame and marks its button closed. Bindings and the session's
-- opener are left alone. Run as header:RunAttribute("_ring-hide", ringIndex).
Ring.HIDE_SNIPPET = [[
local index = tonumber((...))
if not index then return end
local ring = self:GetFrameRef("ring-" .. index)
if not ring then return end
local frame = ring:GetFrameRef("ring-frame")
if frame then
  frame:Hide()
  frame:EnableGamePadStick(false)
end
ring:SetAttribute("open", false)
]]

-- Header attribute: ends the session. Hides every ring, clears every binding the header owns (A, B and
-- the four stick keys), forgets the opener and resets the flick state and `press-open`.
Ring.CLOSE_ALL_SNIPPET = [[
local total = tonumber(self:GetAttribute("ring-count")) or 0
for i = 1, total do
  self:RunAttribute("_ring-hide", i)
end
self:ClearBindings()
self:SetAttribute("press-open", nil)
self:SetAttribute("opener-index", nil)
self:SetAttribute("flick-aim", nil)
self:SetAttribute("flick-key-KeyUp", nil)
self:SetAttribute("flick-key-KeyDown", nil)
self:SetAttribute("flick-key-KeyLeft", nil)
self:SetAttribute("flick-key-KeyRight", nil)
]]

-- Header attribute: closes one ring. Run as header:RunAttribute("_ring-close", ringIndex). The
-- session's opener ends the whole session; any other ring is only hidden.
Ring.CLOSE_SNIPPET = [[
local index = tonumber((...))
if not index then return end
if index == tonumber(self:GetAttribute("opener-index")) then
  self:RunAttribute("_ring-closeall")
else
  self:RunAttribute("_ring-hide", index)
end
]]

-- Header _onstate-ringblock: the state driver closes every ring when the state becomes "block".
Ring.STATE_SNIPPET = [[
if newstate == "block" then
  self:RunAttribute("_ring-closeall")
end
]]

-- Spec 026 F1: each stick key's own slot (slot 1 is up, the rest clockwise), as snippet text: a push
-- that reads under Ring.FLICK_PUSH_DEAD aims here when no other stick key is marked down. F4 adds the
-- corner slot between two neighboring keys (up and right: the slot after up's, and so on round), used
-- with the side slots when the stick is far out.
local FLICK_KEY_SLOT = {
  KeyUp = "1",
  KeyRight = tostring(RingMath.MAX_SLICES / 4 + 1),
  KeyDown = tostring(RingMath.MAX_SLICES / 2 + 1),
  KeyLeft = tostring(RingMath.MAX_SLICES * 3 / 4 + 1),
  UpRight = tostring(RingMath.MAX_SLICES / 8 + 1),
  RightDown = tostring(RingMath.MAX_SLICES * 3 / 8 + 1),
  DownLeft = tostring(RingMath.MAX_SLICES * 5 / 8 + 1),
  LeftUp = tostring(RingMath.MAX_SLICES * 7 / 8 + 1),
}

-- Pieces shared by the second tap, the flick snippet and the A button's, so they're written once
-- (snippet text rules apply). STICK_TEXT reads the camera stick into locals `x` and `y` (0, 0 without
-- one) and sets locals `dead` and `fallback`. CLEAR_TEXT clears every action attribute but `type` on self. ACTION_TEXT
-- sets self's action from locals `kind` and `value` (a slice's `slice-N-type` and `slice-N-value`):
-- item/spell/toy set `type` and the attribute of that name; pet, mount and emote clear `type` (no
-- secure action) and set `pet-guid`, `mount-id` or `emote-token` (spec 030), which the insecure
-- PostClick reads; anything else clears `type`. Macros stay out of it: a second tap must never run one.
-- MACRO_TEXT, after ACTION_TEXT, sets a macro's action for the flick and A buttons.
local STICK_TEXT = [[
local x, y = 0, 0
local dead = ]] .. tostring(RingMath.DEAD_ZONE) .. "\n" .. [[
local fallback = ]] .. tostring(Ring.FALLBACK_STICK_INDEX) .. "\n" .. [[
local pad = GetGamePadState()
local sticks = pad and pad.sticks
local stick = sticks and sticks[tonumber(owner:GetAttribute("stick-index")) or fallback]
if stick then
  x = tonumber(stick.x) or 0
  y = tonumber(stick.y) or 0
end
]]

local CLEAR_TEXT = [[
self:SetAttribute("item", nil)
self:SetAttribute("spell", nil)
self:SetAttribute("toy", nil)
self:SetAttribute("macro", nil)
self:SetAttribute("macrotext", nil)
self:SetAttribute("pet-guid", nil)
self:SetAttribute("mount-id", nil)
self:SetAttribute("emote-token", nil)
]]

local ACTION_TEXT = [[
if kind == "item" or kind == "spell" or kind == "toy" then
  self:SetAttribute("type", kind)
  self:SetAttribute(kind, value)
elseif kind == "pet" then
  self:SetAttribute("type", nil)
  self:SetAttribute("pet-guid", value)
elseif kind == "mount" then
  self:SetAttribute("type", nil)
  self:SetAttribute("mount-id", value)
elseif kind == "emote" then
  self:SetAttribute("type", nil)
  self:SetAttribute("emote-token", value)
else
  self:SetAttribute("type", nil)
end
]]

local MACRO_TEXT = [[
if kind == "macro" and value then
  self:SetAttribute("type", "macro")
  self:SetAttribute("macro", value)
end
]]

-- Ring button pre-click (self = ring button, owner = header). Down clicks are ignored, so one tap
-- toggles once. Closed: open (or refuse) and cancel the click. Opening ends any session, shows
-- this ring, makes it the opener, starts a new `session` number, and binds B on the header unless
-- the action bar buttons are watched. With `press-enabled` and an A button it's a Press A session: it
-- sets `press-open` before showing the frame, because the OnShow scripts read it, and always binds A
-- and B. While `flick-enabled` or `press-enabled` is set and all four flick buttons exist, it
-- also binds each stick key on the header to its own flick button (spec 026, F5; the close-all it runs
-- first has reset the flick state). Open (the opener's second tap): pick the slot (1..8) from the
-- stick, set this button's action for it (or clear type), close the session, and let the click
-- run. A slot past this ring's slice-count is empty and takes the dead-zone path: type cleared,
-- ring closed (spec 010). Before choosing it clears every action attribute a slice may have set
-- (item, spell, toy, macro, macrotext, pet-guid, mount-id and emote-token), so a previous slice's
-- value never leaks (spec 015, spec 030).
-- Then ACTION_TEXT sets the action. A nil value (a pet that couldn't be resolved) leaves the
-- attribute nil, and neither Blizzard's secure actions nor the PostClick do anything for a nil
-- attribute. The open path clears `type`, `pet-guid`, `mount-id` and `emote-token` too: PostClick
-- runs after every click, a cancelled one included. `macro-tapped` is cleared first for the same reason.
Ring.PRE_CLICK_SNIPPET = [[
if down then return false end
self:SetAttribute("macro-tapped", nil)
if not self:GetAttribute("open") then
  self:SetAttribute("type", nil)
  self:SetAttribute("pet-guid", nil)
  self:SetAttribute("mount-id", nil)
  self:SetAttribute("emote-token", nil)
  if self:GetAttribute("retired") then return false end
  if not owner:GetAttribute("rings-enabled") then return false end
  if owner:GetAttribute("state-ringblock") == "block" then return false end
  if (tonumber(self:GetAttribute("slice-count")) or 0) < 1 then return false end
  owner:RunAttribute("_ring-closeall")
  local use = owner:GetAttribute("press-enabled") and owner:GetFrameRef("ring-use")
  if use then
    owner:SetAttribute("press-open", true)
  end
  local index = tonumber(self:GetAttribute("ring-index"))
  local frame = self:GetFrameRef("ring-frame")
  frame:Show()
  frame:EnableGamePadStick(true)
  if use or not owner:GetAttribute("bars-watched") then
    owner:SetBindingClick(true, "PAD2", self:GetFrameRef("ring-close"))
  end
  if use then
    owner:SetBindingClick(true, "PAD1", use)
  end
  if owner:GetAttribute("flick-enabled") or owner:GetAttribute("press-enabled") then
    local flickUp = owner:GetFrameRef("ring-flick-KeyUp")
    local flickDown = owner:GetFrameRef("ring-flick-KeyDown")
    local flickLeft = owner:GetFrameRef("ring-flick-KeyLeft")
    local flickRight = owner:GetFrameRef("ring-flick-KeyRight")
    if flickUp and flickDown and flickLeft and flickRight then
      owner:SetBindingClick(true, "PADRSTICKUP", flickUp, "KeyUp")
      owner:SetBindingClick(true, "PADRSTICKDOWN", flickDown, "KeyDown")
      owner:SetBindingClick(true, "PADRSTICKLEFT", flickLeft, "KeyLeft")
      owner:SetBindingClick(true, "PADRSTICKRIGHT", flickRight, "KeyRight")
    end
  end
  owner:SetAttribute("opener-index", index)
  owner:SetAttribute("session", (tonumber(owner:GetAttribute("session")) or 0) + 1)
  self:SetAttribute("open", true)
  return false
end
local n = tonumber(self:GetAttribute("slice-count")) or 0
]] .. STICK_TEXT .. [[
local slice
if n >= 1 then
]] .. RingMath.SnippetFragment() .. [[
end
if slice and slice > n then slice = nil end
local kind = slice and self:GetAttribute("slice-" .. slice .. "-type")
local value = slice and self:GetAttribute("slice-" .. slice .. "-value")
]] .. CLEAR_TEXT .. ACTION_TEXT .. [[
if kind == "macro" and value then
  self:SetAttribute("macro-tapped", true)
end
owner:RunAttribute("_ring-close", self:GetAttribute("ring-index"))
]]

-- Flick button pre-click (spec 026; self = one of the four flick buttons, owner = header, `button` =
-- which stick key fired, as KeyUp, KeyDown, KeyLeft or KeyRight, `down` = its edge). Reached only
-- through the stick bindings the open snippet makes, each key on its own button (F5). On every event, in
-- this order (see the file header for why):
--  1. Clear every action attribute on self, so a cancelled click does nothing and its PostClick
--     summons or performs nothing. Any other `button`, or one that isn't self's `flick-key`, cancels.
--  2. Read the camera stick like the second tap. Past the dead zone, the slot it points at is this
--     event's aim; inside it, the last `flick-aim` is kept (a straight flick's release already reads the
--     center). Except at a push (a DOWN for a key not marked; F1): the key firing proves the stick is
--     past about 0.5, but the reading can lag behind it, so under the dead zone the slot math runs again
--     with `dead` = Ring.FLICK_PUSH_DEAD. If that still gives no slot and no stick key is marked yet
--     (this one isn't, being a push), the key's own slot is the aim (FLICK_KEY_SLOT); with another key
--     marked (a diagonal's second key), the last aim is kept.
--  3. Not a push: an UP unmarks its key (`flick-key-<button>`), and so does a DOWN for a marked key with
--     the stick inside the center box (each axis within Ring.FLICK_CENTER): that's this key's release
--     arriving as a DOWN. Outside the box such a DOWN leaves the key marked.
--  4. Not a push, with the reading at least Ring.FLICK_FAR from center (F4): if the keys still marked
--     are exactly one (its side slot) or two neighbors (the corner between them), and that slot is the
--     reading's slot or next to it, it is the aim instead. Otherwise (opposite keys, three or four, or
--     further away: marks left by a lost release) the reading's slot stays the aim.
--  5. Store the aim as the header's `flick-aim`. A push then marks its key and cancels: a push never
--     uses anything, even if its reading lags into the center.
--  6. With either axis outside the center box, the stick is still pushed: cancel. With any stick key
--     still marked, another key is still held (F4): cancel; that key's release can use it.
--  7. Otherwise this is the release. No `flick-aim` or no session: cancel. An empty slot (past the
--     opener's slice-count): clear `flick-aim` and cancel; the ring stays open. Otherwise set self's
--     action from the opener's slice (ACTION_TEXT, then a macro's), set `useOnKeyDown` to this event's edge, close the
--     session and let the click run.
-- In a Press A session (`press-open`) it only aims. An event that isn't a push while no stick key is
-- marked ends a push from before the opening, so it stores nothing; and the final release keeps the
-- aim (or clears it on an empty slot) and cancels.
Ring.FLICK_SNIPPET = [[
self:SetAttribute("type", nil)
]] .. CLEAR_TEXT .. [[
if button ~= "KeyUp" and button ~= "KeyDown" and button ~= "KeyLeft" and button ~= "KeyRight" then
  return false
end
if button ~= self:GetAttribute("flick-key") then return false end
]] .. STICK_TEXT .. [[
local slice
]] .. RingMath.SnippetFragment() .. [[
local mark = "flick-key-" .. button
local push = down and not owner:GetAttribute(mark)
if owner:GetAttribute("press-open") and not push
    and not (owner:GetAttribute("flick-key-KeyUp") or owner:GetAttribute("flick-key-KeyDown")
      or owner:GetAttribute("flick-key-KeyLeft") or owner:GetAttribute("flick-key-KeyRight")) then
  return false
end
if push and not slice then
  dead = ]] .. tostring(Ring.FLICK_PUSH_DEAD) .. "\n" .. RingMath.SnippetFragment() .. [[
  if not slice and not (owner:GetAttribute("flick-key-KeyUp") or owner:GetAttribute("flick-key-KeyDown")
      or owner:GetAttribute("flick-key-KeyLeft") or owner:GetAttribute("flick-key-KeyRight")) then
    if button == "KeyUp" then
      slice = ]] .. FLICK_KEY_SLOT.KeyUp .. "\n" .. [[
    elseif button == "KeyRight" then
      slice = ]] .. FLICK_KEY_SLOT.KeyRight .. "\n" .. [[
    elseif button == "KeyDown" then
      slice = ]] .. FLICK_KEY_SLOT.KeyDown .. "\n" .. [[
    else
      slice = ]] .. FLICK_KEY_SLOT.KeyLeft .. "\n" .. [[
    end
  end
end
local box = ]] .. tostring(Ring.FLICK_CENTER) .. "\n" .. [[
local inside = math.abs(x) <= box and math.abs(y) <= box
if not push and (inside or not down) then
  owner:SetAttribute(mark, nil)
end
local keyUp = owner:GetAttribute("flick-key-KeyUp")
local keyRight = owner:GetAttribute("flick-key-KeyRight")
local keyDown = owner:GetAttribute("flick-key-KeyDown")
local keyLeft = owner:GetAttribute("flick-key-KeyLeft")
local far = ]] .. tostring(Ring.FLICK_FAR) .. "\n" .. [[
if slice and not push and math.sqrt(x * x + y * y) >= far then
  local held
  local count = (keyUp and 1 or 0) + (keyRight and 1 or 0) + (keyDown and 1 or 0) + (keyLeft and 1 or 0)
  if count == 1 then
    if keyUp then
      held = ]] .. FLICK_KEY_SLOT.KeyUp .. "\n" .. [[
    elseif keyRight then
      held = ]] .. FLICK_KEY_SLOT.KeyRight .. "\n" .. [[
    elseif keyDown then
      held = ]] .. FLICK_KEY_SLOT.KeyDown .. "\n" .. [[
    else
      held = ]] .. FLICK_KEY_SLOT.KeyLeft .. "\n" .. [[
    end
  elseif count == 2 then
    if keyUp and keyRight then
      held = ]] .. FLICK_KEY_SLOT.UpRight .. "\n" .. [[
    elseif keyRight and keyDown then
      held = ]] .. FLICK_KEY_SLOT.RightDown .. "\n" .. [[
    elseif keyDown and keyLeft then
      held = ]] .. FLICK_KEY_SLOT.DownLeft .. "\n" .. [[
    elseif keyLeft and keyUp then
      held = ]] .. FLICK_KEY_SLOT.LeftUp .. "\n" .. [[
    end
  end
  if held then
    local gap = math.abs(held - slice)
    if gap > ]] .. tostring(RingMath.MAX_SLICES / 2) .. [[ then
      gap = ]] .. tostring(RingMath.MAX_SLICES) .. [[ - gap
    end
    if gap <= 1 then
      slice = held
    end
  end
end
if slice then
  owner:SetAttribute("flick-aim", slice)
end
if push then
  owner:SetAttribute(mark, true)
  return false
end
if not inside then return false end
if keyUp or keyRight or keyDown or keyLeft then return false end
local aim = tonumber(owner:GetAttribute("flick-aim"))
if not aim then return false end
local index = tonumber(owner:GetAttribute("opener-index"))
if not index then return false end
local ring = owner:GetFrameRef("ring-" .. index)
if not ring then return false end
if aim > (tonumber(ring:GetAttribute("slice-count")) or 0) then
  owner:SetAttribute("flick-aim", nil)
  return false
end
if owner:GetAttribute("press-open") then return false end
local kind = ring:GetAttribute("slice-" .. aim .. "-type")
local value = ring:GetAttribute("slice-" .. aim .. "-value")
]] .. ACTION_TEXT .. MACRO_TEXT .. [[
self:SetAttribute("useOnKeyDown", down and true or false)
owner:RunAttribute("_ring-close", index)
]]

-- The A button's pre-click (spec 043; self = the A button, owner = header). Every event clears the action
-- first and only a press may use a slice, so the release of the press that opened a ring does nothing.
-- The slice fragment resets `slice`, so it runs only when no aim is stored.
Ring.USE_SNIPPET = [[
self:SetAttribute("type", nil)
]] .. CLEAR_TEXT .. [[
if not down or not owner:GetAttribute("press-open") then return false end
local index = tonumber(owner:GetAttribute("opener-index"))
local ring = index and owner:GetFrameRef("ring-" .. index)
if not ring then return false end
local slice = tonumber(owner:GetAttribute("flick-aim"))
if not slice then
]] .. STICK_TEXT .. RingMath.SnippetFragment() .. [[
end
if not slice or slice > (tonumber(ring:GetAttribute("slice-count")) or 0) then return false end
local kind = ring:GetAttribute("slice-" .. slice .. "-type")
local value = ring:GetAttribute("slice-" .. slice .. "-value")
]] .. ACTION_TEXT .. MACRO_TEXT .. [[
owner:RunAttribute("_ring-close", index)
]]

-- Close button pre-click (self = close button): close its ring and cancel the click.
Ring.CLOSE_CLICK_SNIPPET = [[
owner:RunAttribute("_ring-close", self:GetAttribute("ring-index"))
return false
]]

-- The two snippets RingBarWatch.lua wraps around Blizzard's bar buttons (self = Blizzard's button,
-- which they never use; owner = header). The pre-body runs on every press and release, with or without
-- a ring open. It never cancels the click or changes its button: its first result is always nil or
-- missing. Only a press during a session passes a message, the session number. The client runs the
-- post-body only when there's a message, after Blizzard's click has returned.
Ring.BAR_PRE_SNIPPET = [[
if down ~= true or not owner:GetAttribute("bars-watched") or not owner:GetAttribute("opener-index") then return end
return nil, owner:GetAttribute("session")
]]

-- Ends the session if the one that was open before the click still is. A second tap has already
-- closed it, and opening a ring has started a new one. The opener alone can't tell them apart: one
-- click can close a ring and reopen it (a macro with two /click lines). The number stays after a
-- close, so `opener-index` has to say that a session is open.
Ring.BAR_POST_SNIPPET = [[
if owner:GetAttribute("opener-index") and owner:GetAttribute("session") == message then
  owner:RunAttribute("_ring-closeall")
end
]]

---------------------------------------------------------------------------
-- Shared header (module-level state: the header and the registration counter)
---------------------------------------------------------------------------
local header
local ringCount = 0
local wantEnabled = true
local wantFlick = false -- off until RingFlick.lua applies whether flick is active
local wantPress = false -- the same for Press A
local stickIndex = Ring.FALLBACK_STICK_INDEX
local instances = {}        -- every ring made by Ring.New, in registration order
local byButton = {}         -- ring button -> instance (for reuse)

local function NewSecureButton(name, ...)
  local button = CreateFrame("Button", name, UIParent, "SecureActionButtonTemplate")
  button:SetSize(1, 1)
  button:SetAlpha(0)
  button:EnableMouse(false)
  button:RegisterForClicks(...)
  return button
end

-- Insecure PostClick of each flick button (spec 026; set once, out of combat). After a flick that
-- picked a pet or mount it summons it out of combat, or in combat dismounts from it if it's the active
-- mount, and after one that picked an emote it performs it, in and out of combat (spec 030), through
-- the ring button's own functions. It passes `false` (the release edge) whatever the click's edge: a
-- mislabeled release is a down click, and the snippet clears `pet-guid`, `mount-id` and `emote-token`
-- on every event, so a value there always comes from this click's pick. After a cancelled click all
-- three are nil and nothing happens. It never writes attributes, opens the editor or prints.
local function OnFlickPostClick(flick)
  if Ring.SummonPickedPet(flick, false) or Ring.SummonPickedMount(flick, false)
      or Ring.PerformPickedEmote(flick, false) then
    return
  end
  Ring.DismountPickedMount(flick, false)
end

-- The stick keys' mouse-button names, as the open snippet passes them: each flick button's `flick-key`,
-- and the `flick-key-<name>` marks on the header.
local FLICK_BUTTONS = { "KeyUp", "KeyDown", "KeyLeft", "KeyRight" }

-- The four flick buttons (spec 026, F5: one per stick key, so each key's press and release reach the
-- same button), made once with the header, out of combat: registered for both edges, `useOnKeyDown` false
-- until the snippet sets it to an event's edge, and invisible and mouse-free like the ring buttons. Each
-- has `flick-key` = its key's mouse-button name, and the header holds it as frameref
-- `ring-flick-<name>`. All or nothing: if a frame already has any of the four names, none is made or
-- wrapped, and the open snippet binds no stick key.
local function NewFlickButtons()
  for _, key in ipairs(FLICK_BUTTONS) do
    if _G[Ring.FLICK_NAMES[key]] ~= nil then
      return
    end
  end
  for _, key in ipairs(FLICK_BUTTONS) do
    local flick = NewSecureButton(Ring.FLICK_NAMES[key], "AnyDown", "AnyUp")
    flick:SetAttribute("useOnKeyDown", false)
    flick:SetAttribute("flick-key", key)
    SecureHandlerSetFrameRef(header, "ring-flick-" .. key, flick)
    SecureHandlerWrapScript(flick, "OnClick", header, Ring.FLICK_SNIPPET)
    flick:SetScript("PostClick", OnFlickPostClick)
  end
end

-- Insecure PostClick of the A button. It ignores releases: one that reached a second summon would dismiss
-- the pet again.
local function OnUsePostClick(use, _, down)
  if down then
    OnFlickPostClick(use)
  end
end

-- The A button (spec 043), made once with the header, out of combat. `useOnKeyDown` outranks the player's
-- ActionButtonUseKeyDown, so it always acts on the press. Nothing is made if another addon has the name.
local function NewUseButton()
  if _G[Ring.USE_NAME] ~= nil then
    return
  end
  local use = NewSecureButton(Ring.USE_NAME, "AnyDown", "AnyUp")
  use:SetAttribute("useOnKeyDown", true)
  SecureHandlerSetFrameRef(header, "ring-use", use)
  SecureHandlerWrapScript(use, "OnClick", header, Ring.USE_SNIPPET)
  use:SetScript("PostClick", OnUsePostClick)
end

-- xpcall handler for the header hook, like Rings.lua's: reports the error to the error handler (looked up
-- when it happens), and xpcall returns, so the snippet whose SetAttribute ran the hook carries on.
local function ReportHookError(err)
  return geterrorhandler()(err)
end

-- Insecure post-hook on the header's OnAttributeChanged (spec 026 F3; see the file header). Reacts only
-- to `opener-index`: set means a session opened, nil means it closed. Never writes anything itself.
local function OnHeaderAttributeChanged(_, name, value)
  if name ~= "opener-index" then
    return
  end
  local flick = ns.RingFlick
  if type(flick) == "table" and type(flick.SessionChanged) == "function" then
    xpcall(flick.SessionChanged, ReportHookError, value ~= nil)
  end
end

local function EnsureHeader()
  if header then
    return header
  end
  local frame = CreateFrame("Frame", nil, UIParent, "SecureHandlerStateTemplate")
  frame:SetAttribute("_ring-hide", Ring.HIDE_SNIPPET)
  frame:SetAttribute("_ring-close", Ring.CLOSE_SNIPPET)
  frame:SetAttribute("_ring-closeall", Ring.CLOSE_ALL_SNIPPET)
  frame:SetAttribute("_onstate-ringblock", Ring.STATE_SNIPPET)
  frame:SetAttribute("ring-count", 0)
  frame:SetAttribute("rings-enabled", wantEnabled)
  frame:SetAttribute("flick-enabled", wantFlick)
  frame:SetAttribute("press-enabled", wantPress)
  frame:SetAttribute("stick-index", stickIndex)
  frame:HookScript("OnAttributeChanged", OnHeaderAttributeChanged)
  header = frame
  NewFlickButtons()
  NewUseButton()
  RegisterStateDriver(frame, "ringblock", Ring.STATE_DRIVER)
  return frame
end

--- The shared header frame, or nil before the first ring (read only; for tests and display).
function Ring.GetHeader()
  return header
end

--- The slot a flick's release or A would use, for the display: the header's `flick-aim`, a whole number
-- 1-8, while at least one stick key is marked down (`flick-key-*`) or in a Press A session; otherwise nil.
-- Read only; safe any time, in combat too.
function Ring.GetFlickAim()
  local aim = header and header:GetAttribute("flick-aim")
  if type(aim) ~= "number" or aim < 1 or aim > RingMath.MAX_SLICES or aim ~= math_floor(aim) then
    return nil
  end
  if header:GetAttribute("press-open") then
    return aim
  end
  for _, name in ipairs(FLICK_BUTTONS) do
    if header:GetAttribute("flick-key-" .. name) then
      return aim
    end
  end
  return nil
end

--- Wraps Blizzard's gamepad bar buttons (RingBarWatch.Wrap, looked up at call time) and, if all 32 are
-- confirmed, sets `bars-watched`. Out of combat only. Returns true once it's set. Otherwise it returns
-- false, and B keeps closing rings. Rings.lua decides when to call it.
function Ring.WatchBars()
  if not header or InCombatLockdown() then
    return false
  end
  local watch = ns.RingBarWatch
  if not header:GetAttribute("bars-watched") and type(watch) == "table" and watch.Wrap(header) then
    header:SetAttribute("bars-watched", true)
  end
  return header:GetAttribute("bars-watched") == true
end

--- The stick index the snippet reads (the header's `stick-index`), for the insecure highlight.
-- Read only; safe any time.
function Ring.GetStickIndex()
  local index = header and tonumber(header:GetAttribute("stick-index"))
  return index or stickIndex
end

---------------------------------------------------------------------------
-- Instance
---------------------------------------------------------------------------
local RingMeta = {}
RingMeta.__index = RingMeta

local function IsPositiveInteger(v)
  return type(v) == "number" and v > 0 and v == math_floor(v) and v < 2 ^ 31 -- as in RingData
end

-- Pet GUIDs are kept only as a short string of letters, digits and hyphens: checked when the slice
-- is built and again in PostClick before the summon.
local MAX_GUID_LENGTH = 64
Ring.MAX_GUID_LENGTH = MAX_GUID_LENGTH -- informational; the check uses the file-local value

local function IsSafeGUID(guid)
  return type(guid) == "string" and #guid <= MAX_GUID_LENGTH and guid:find("^[%w%-]+$") ~= nil
end

-- The pet GUID a pet slice summons (RingDisplay.PetForSpecies, at call time), or nil.
local function PetGUID(speciesID)
  local display = ns.RingDisplay
  if type(display) ~= "table" or type(display.PetForSpecies) ~= "function" then
    return nil
  end
  local ok, guid = pcall(display.PetForSpecies, speciesID)
  if ok and IsSafeGUID(guid) then
    return guid
  end
  return nil
end

local ACTION_BUILDERS = {
  item = function(id) return "item", "item:" .. id end,
  spell = function(id) return "spell", id end,
  -- No secure action: the snippet puts the mount ID in `mount-id` and PostClick summons it.
  mount = function(id) return "mount", id end,
  toy = function(id) return "toy", id end,
  -- No secure action: the snippet puts the GUID in `pet-guid` and PostClick summons it (spec 015
  -- T6). Nil value: the click does nothing.
  pet = function(id) return "pet", PetGUID(id) end,
  -- No secure action: the snippet puts the token in `emote-token` and PostClick performs it (spec 030).
  emote = function(id) return "emote", id end,
  -- Nil value when the macro is missing: the slice stays and does nothing (spec 042).
  macro = function(id) return "macro", ns.RingMacros.ActionValue(id) end,
}

--- Action attributes (`type`, value) for one saved slice ({ kind, id }), or nil for an invalid
-- slice. Every valid slice gets a type, even when its value can't be resolved right now (a pet
-- species with no owned pet: value nil), so slot N always holds saved slice N (spec 010 fixed
-- slots). The ID is checked by RingData.IsValidSliceID: a string for an emote or a macro, a
-- positive whole number for every other kind. Read only; safe any time.
local function SliceAction(slice)
  if type(slice) ~= "table" or not RingData.IsValidSliceID(slice.kind, slice.id) then
    return nil
  end
  local build = type(slice.kind) == "string" and ACTION_BUILDERS[slice.kind]
  if not build then
    return nil
  end
  return build(slice.id)
end
Ring.SliceAction = SliceAction

-- Calls fn(n, slice, type, value) for each slice SetSlices would write, n = 1.., at most
-- RingMath.MAX_SLICES. Stops early when fn returns true; returns that, else the count written.
local function EachAction(slices, fn)
  local count = 0
  if type(slices) ~= "table" then
    return false, count
  end
  for _, slice in ipairs(slices) do
    if count >= RingMath.MAX_SLICES then
      break
    end
    local kind, value = SliceAction(slice)
    if kind then
      count = count + 1
      if fn(count, slice, kind, value) then
        return true, count
      end
    end
  end
  return false, count
end

local function RunClose(ring)
  SecureHandlerExecute(header, 'self:RunAttribute("_ring-close", ' .. ring.index .. ')')
end

--- Closes the ring (out of combat only); a ring in the open session closes the whole session.
-- Returns false in combat and changes nothing.
function RingMeta:Close()
  if InCombatLockdown() then
    return false
  end
  RunClose(self)
  return true
end

--- Shown state of the ring frame; safe any time. See IsInSession for the session itself.
function RingMeta:IsOpen()
  return self.frame:IsShown() and true or false
end

--- True while this ring is the open session's opener (`opener-index`); safe any time.
function RingMeta:IsInSession()
  if not header then
    return false
  end
  return self.index == tonumber(header:GetAttribute("opener-index"))
end

--- Redraws the display after SetSlices (out of combat, like SetSlices). RingDisplay is looked up
-- at call time, so a ring still works without it.
function RingMeta:OnSlicesChanged()
  local display = ns.RingDisplay
  if display and self.display then
    display.Layout(self)
    display.Update(self)
  end
end

--- Writes the slice attributes from a saved slice list (out of combat only), closing the session
-- first if this ring is in it. Per slot: `slice-N-type` / `slice-N-value` (what the snippet uses,
-- from SliceAction) and `slice-N-kind` / `slice-N-id` (the saved kind and ID, read by the display:
-- an item's or a pet's value isn't its saved ID). Invalid entries are skipped; at most
-- RingMath.MAX_SLICES are used. Returns false in combat and changes nothing.
function RingMeta:SetSlices(slices)
  if InCombatLockdown() then
    return false
  end
  if self:IsOpen() or self:IsInSession() or self.button:GetAttribute("open") then
    RunClose(self)
  end
  local button = self.button
  local _, count = EachAction(slices, function(n, slice, kind, value)
    local prefix = "slice-" .. n .. "-"
    button:SetAttribute(prefix .. "type", kind)
    button:SetAttribute(prefix .. "value", value)
    button:SetAttribute(prefix .. "kind", slice.kind)
    button:SetAttribute(prefix .. "id", slice.id)
  end)
  for i = count + 1, RingMath.MAX_SLICES do
    local prefix = "slice-" .. i .. "-"
    button:SetAttribute(prefix .. "type", nil)
    button:SetAttribute(prefix .. "value", nil)
    button:SetAttribute(prefix .. "kind", nil)
    button:SetAttribute(prefix .. "id", nil)
  end
  button:SetAttribute("slice-count", count)
  self:OnSlicesChanged()
  return true
end

--- True when SetSlices(slices) would write something different from the button's current slice
-- attributes (a pet's GUID that changed, or an edited list). Reads attributes only: safe any
-- time, in combat too.
function RingMeta:ActionsDiffer(slices)
  local button = self.button
  local differs, count = EachAction(slices, function(n, slice, kind, value)
    local prefix = "slice-" .. n .. "-"
    return button:GetAttribute(prefix .. "type") ~= kind
      or button:GetAttribute(prefix .. "value") ~= value
      or button:GetAttribute(prefix .. "kind") ~= slice.kind
      or button:GetAttribute(prefix .. "id") ~= slice.id
  end)
  return differs or (tonumber(button:GetAttribute("slice-count")) or 0) ~= count
end

--- Retires the ring (out of combat only): closes it (and its session), clears its slices, sets
-- `retired` on its button so a tap opens nothing. Its frames,
-- registration index and header frameref stay, for reuse by Ring.New with the same button name.
-- Returns false in combat and changes nothing.
function RingMeta:Retire()
  if InCombatLockdown() then
    return false
  end
  self.retired = true
  self.button:SetAttribute("retired", true)
  RunClose(self)
  self:SetSlices({})
  return true
end

--- True when the ring is retired (safe any time).
function Ring.IsRetired(ring)
  return type(ring) == "table" and ring.retired == true
end

---------------------------------------------------------------------------
-- Camera hold (insecure; safe in combat)
---------------------------------------------------------------------------
-- CameraHold's frame holds the camera while any ring frame is shown. When a ring closes, the
-- player's stick is usually still pushed and the camera would jump, so it stays held until the stick
-- is inside RingMath.DEAD_ZONE or CAMERA_HOLD_MAX seconds pass. If a ring opens first, that one holds it.
--
-- Safeguard: OnHide doesn't run for a ring that closes while the UI is hidden. So while the camera is
-- held, OnHoldUpdate checks every frame whether a ring is still shown. If none is, the same limits
-- end the hold. Any error ends it too. "Shown" means IsShown, so hiding the UI with a ring open
-- doesn't end the hold. OnShow doesn't run for a ring opened while the UI is hidden, so that ring
-- holds the camera only once the UI is shown again (or if the camera was already held).
--
-- The OnShow and OnHide scripts can run inside the secure snippets. They only read and use CameraHold:
-- no attributes, bindings, protected frames or protected calls.
local holdElapsed = 0 -- seconds since a ring was last shown, while the camera is held

local function ReadStickCentered()
  local display = ns.RingDisplay
  local x, y
  if display and display.ReadStick then
    x, y = display.ReadStick()
  end
  if type(x) ~= "number" or type(y) ~= "number" then
    return true -- no controller or no readable stick: nothing to hold
  end
  return x * x + y * y < RingMath.DEAD_ZONE * RingMath.DEAD_ZONE
end

-- Never raises. An error counts as centered, so the camera isn't held.
local function StickCentered()
  local ok, centered = pcall(ReadStickCentered)
  return not ok or centered
end

local function AnyRingShown()
  for _, ring in ipairs(instances) do
    if ring.frame:IsShown() then
      return true
    end
  end
  return false
end

--- Lets the camera move again (no-op when it isn't held).
function Ring.EndCameraHold()
  CameraHold.TurnOff()
end

local function ShouldKeepHolding(elapsed)
  if AnyRingShown() then
    holdElapsed = 0
    return true
  end
  holdElapsed = holdElapsed + (tonumber(elapsed) or 0)
  return holdElapsed < Ring.CAMERA_HOLD_MAX and not StickCentered()
end

-- OnUpdate of the hold frame, so it runs whenever the camera is held.
local function OnHoldUpdate(_, elapsed)
  local ok, keep = pcall(ShouldKeepHolding, elapsed)
  if not (ok and keep) then
    Ring.EndCameraHold()
  end
end

--- Starts (or restarts) the hold after a ring closes. If the stick is centered, ends the hold instead.
-- Returns whether the camera is held.
function Ring.StartCameraHold()
  if StickCentered() then
    Ring.EndCameraHold()
    return false
  end
  holdElapsed = 0
  return CameraHold.TurnOn()
end

--- The shared camera hold frame, or nil before the first ring or if it couldn't be made (read only;
-- for tests).
function Ring.GetCameraHoldFrame()
  return CameraHold.GetFrame()
end

--- True while the camera is held: while a ring is open, or just after it closes (read only; for tests).
function Ring.IsCameraHeld()
  return CameraHold.IsOn()
end

-- Insecure OnShow of a ring frame: holds the camera. Also runs when the UI is shown again.
local function OnRingFrameShown()
  holdElapsed = 0
  CameraHold.TurnOn()
end

-- Insecure OnHide of a ring frame: starts the hold after closing, unless a ring frame is still shown
-- (the whole UI was hidden).
local function OnRingFrameHidden()
  local ok, shown = pcall(AnyRingShown)
  if not (ok and shown) then
    Ring.StartCameraHold()
  end
end

Ring.EMPTY_TEXT = "%s is empty. Add items with /sofa rings."

--- Insecure, from the ring button's PostClick (and the flick button's, which always passes `false`
-- for `down`; see OnFlickPostClick): summons the pet the snippet picked on this up click
-- (the button's `pet-guid`, re-checked) with C_PetJournal.SummonPetByGUID, looked up at call time
-- and called under pcall. Does nothing on a down click, in combat (pets can't be summoned then;
-- no error), or without a valid GUID. Reads the attribute only, never writes one. Returns whether
-- it called the API (for tests).
-- The snippet clears `pet-guid` on every up click before it can set it, the cancelled open tap
-- included, so whenever the snippet ran, a GUID here comes from this click's pick. (If another addon
-- clicks the button insecurely and that stops the snippet from running, an old pick could still be
-- here; untested. Mounts are the same.) PostClick is its own script and runs even when the wrapped
-- OnClick's pre-body cancels the click (SecureHandlers.lua Wrapped_Click returns early only from
-- the OnClick wrapper).
function Ring.SummonPickedPet(button, down)
  if down or InCombatLockdown() then
    return false
  end
  local guid = button:GetAttribute("pet-guid")
  if not IsSafeGUID(guid) then
    return false
  end
  local journal = _G.C_PetJournal
  local summon = type(journal) == "table" and journal.SummonPetByGUID
  if type(summon) ~= "function" then
    return false
  end
  pcall(summon, guid)
  return true
end

--- Insecure, from the ring button's PostClick (and the flick button's, as above): summons the mount
-- the snippet picked on this up click (the button's `mount-id`, re-checked) with
-- C_MountJournal.SummonByID, looked up at call time and called under pcall. The same rules as
-- Ring.SummonPickedPet: nothing on a down click, in combat or without a valid ID, and no attribute
-- writes. 0 is never passed: it would summon a random favorite. Returns whether it called the API (for tests).
function Ring.SummonPickedMount(button, down)
  if down or InCombatLockdown() then
    return false
  end
  local mountID = button:GetAttribute("mount-id")
  if not IsPositiveInteger(mountID) then
    return false
  end
  local journal = _G.C_MountJournal
  local summon = type(journal) == "table" and journal.SummonByID
  if type(summon) ~= "function" then
    return false
  end
  pcall(summon, mountID)
  return true
end

-- Whether the mount is the one being ridden (RingDisplay.MountInfo, looked up at call time). Only a
-- plain true counts: unknown, uncached and secret all mean no.
local function IsActiveMount(mountID)
  local display = ns.RingDisplay
  if type(display) ~= "table" or type(display.MountInfo) ~= "function" then
    return false
  end
  local ok, _, _, _, _, _, _, isActive = pcall(display.MountInfo, mountID)
  return ok and isActive == true
end

--- Insecure, from the ring button's PostClick (and the flick button's, as above), in combat only:
-- when the mount the snippet picked on this up click (`mount-id`, re-checked) is the active one,
-- dismounts with the global Dismount(), looked up at call time and called under pcall. Any other
-- mount, a down click, or out of combat does nothing. Never summons and writes no attributes.
-- Returns whether it called the API (for tests).
function Ring.DismountPickedMount(button, down)
  if down or not InCombatLockdown() then
    return false
  end
  local mountID = button:GetAttribute("mount-id")
  if not IsPositiveInteger(mountID) or not IsActiveMount(mountID) then
    return false
  end
  local dismount = _G.Dismount
  if type(dismount) ~= "function" then
    return false
  end
  pcall(dismount)
  return true
end

-- The token to perform: the player's own faction cheer for either faction's (ns.RingEmotes.PlayerToken,
-- looked up at call time, under pcall). A missing module, a failure or an invalid result keeps `token`.
local function PlayerEmoteToken(token)
  local emotes = ns.RingEmotes
  if type(emotes) ~= "table" or type(emotes.PlayerToken) ~= "function" then
    return token
  end
  local ok, swapped = pcall(emotes.PlayerToken, token)
  if ok and RingData.IsValidEmoteToken(swapped) then
    return swapped
  end
  return token
end

--- Insecure, from the ring button's PostClick (and the flick button's, as above), in and out of
-- combat (spec 030 P1 passed in game in both): performs the emote the snippet picked on this up click
-- (the button's `emote-token`, re-checked with RingData.IsValidEmoteToken, the faction cheer swapped
-- to the player's own) with C_ChatInfo.PerformEmote, looked up at call time and called under pcall
-- with the token as its only argument. Its result (false when restricted) is ignored and nothing is
-- printed. Nothing on a down click or without a valid token; no attribute writes. The snippet clears
-- `emote-token` on every click it runs for, as it does `pet-guid`. Returns whether it called the API
-- (for tests).
function Ring.PerformPickedEmote(button, down)
  if down then
    return false
  end
  local token = button:GetAttribute("emote-token")
  if not RingData.IsValidEmoteToken(token) then
    return false
  end
  token = PlayerEmoteToken(token)
  local chat = _G.C_ChatInfo
  local perform = type(chat) == "table" and chat.PerformEmote
  if type(perform) ~= "function" then
    return false
  end
  pcall(perform, token)
  return true
end

Ring.FLICK_MACRO_TEXT = "Flick the right stick to use a macro."
Ring.TAP_ONLY_MACRO_TEXT = "To use macros, set Use Slices With to Flick or Tap."

-- Insecure, in and out of combat: after a second tap on a macro slice (`macro-tapped`), shows red text
-- saying macros need a flick. Returns whether it did. Writes no attributes.
local function ShowMacroTapped(button)
  if not button:GetAttribute("macro-tapped") then
    return false
  end
  ns.RingBarActions.ShowError(ns.RingFlick.IsOptionOn() and Ring.FLICK_MACRO_TEXT or Ring.TAP_ONLY_MACRO_TEXT)
  return true
end

--- Insecure, after the click (up clicks only, once per tap): a pick of a pet or mount slice summons
-- it (Ring.SummonPickedPet, Ring.SummonPickedMount), or in combat dismounts from the picked mount
-- (Ring.DismountPickedMount), and a pick of an emote slice performs it, in and out of combat
-- (Ring.PerformPickedEmote, spec 030). A tapped macro slice shows red text (ShowMacroTapped). A tap on
-- an empty ring that the snippet refused opens the editor on that ring out of combat (ns.RingEditor,
-- looked up at call time), or prints the empty-ring message in combat or without an editor. Nothing
-- protected happens here; the editor's own Open refuses in combat too. A retired, disabled, blocked or
-- open ring does nothing.
local function OnPostClick(ring, _, down)
  if down then
    return
  end
  local button = ring.button
  if Ring.SummonPickedPet(button, down) or Ring.SummonPickedMount(button, down)
      or Ring.DismountPickedMount(button, down) or Ring.PerformPickedEmote(button, down)
      or ShowMacroTapped(button) then
    return
  end
  if ring.retired or button:GetAttribute("retired") or button:GetAttribute("open")
      or not header:GetAttribute("rings-enabled")
      or header:GetAttribute("state-ringblock") == "block" then
    return
  end
  if (tonumber(button:GetAttribute("slice-count")) or 0) ~= 0 then
    return
  end
  local editor = ns.RingEditor
  if not InCombatLockdown() and type(editor) == "table" and type(editor.Open) == "function" then
    editor.Open(ring.id)
  else
    ns.Print(Ring.EMPTY_TEXT:format(ring.names.display))
  end
end

local function Register(ring)
  local button, close, frame = ring.button, ring.closeButton, ring.frame
  SecureHandlerSetFrameRef(button, "ring-frame", frame)
  SecureHandlerSetFrameRef(button, "ring-close", close)
  SecureHandlerSetFrameRef(close, "ring-button", button)
  ringCount = ringCount + 1
  ring.index = ringCount
  button:SetAttribute("ring-index", ringCount)
  close:SetAttribute("ring-index", ringCount)
  SecureHandlerSetFrameRef(header, "ring-" .. ringCount, button)
  header:SetAttribute("ring-count", ringCount)
  SecureHandlerWrapScript(button, "OnClick", header, Ring.PRE_CLICK_SNIPPET)
  SecureHandlerWrapScript(close, "OnClick", header, Ring.CLOSE_CLICK_SNIPPET)
  instances[#instances + 1] = ring
  byButton[button] = ring
end

-- A retired instance whose own button and close button hold exactly these global names, or nil.
local function RetiredOwner(names)
  local ring = byButton[_G[names.button]]
  if ring and ring.retired and ring.names.button == names.button
      and _G[names.close] == ring.closeButton then
    return ring
  end
  return nil
end

-- Brings a retired instance back for a record with the same button name: no new frames or
-- registration. The slices stay empty until the caller's SetSlices.
local function Reuse(ring, record, names)
  ring.id, ring.key, ring.names, ring.record = record.id, RingData.Key(record.id), names, record
  ring.retired = nil
  ring.button:SetAttribute("retired", nil)
  local display = ns.RingDisplay
  if display and ring.display and display.SetTitle then
    display.SetTitle(ring)
  end
  return ring
end

local function NewFrame()
  local frame = CreateFrame("Frame", nil, UIParent, "SecureFrameTemplate")
  frame:SetSize(Ring.FRAME_SIZE, Ring.FRAME_SIZE)
  frame:SetPoint("CENTER", UIParent, "CENTER", 0, 0)
  frame:SetFrameStrata("DIALOG")
  frame:EnableMouse(false)
  frame:Hide()
  -- Insecure show/hide watchers (set once, out of combat), like RingDisplay's overlay OnShow: the
  -- secure snippets show and hide the frame; these only run the camera hold.
  frame:SetScript("OnShow", OnRingFrameShown)
  frame:SetScript("OnHide", OnRingFrameHidden)
  return frame
end

--- Creates a ring from a usable saved record ({ id, slices }). Out of combat only: returns nil in
-- combat, for an invalid record, when its button or close-button global already exists (unless
-- both belong to a retired ring with exactly that button name, which is reused). The slices
-- aren't applied here; call ring:SetSlices.
function Ring.New(record)
  if InCombatLockdown() then
    return nil
  end
  if type(record) ~= "table" or not RingData.IsValidID(record.id) then
    return nil
  end
  local names = RingData.Names(record.id)
  if _G[names.button] ~= nil or _G[names.close] ~= nil then
    local retired = RetiredOwner(names)
    return retired and Reuse(retired, record, names) or nil
  end
  EnsureHeader()
  CameraHold.Create(OnHoldUpdate) -- optional: rings work without it
  local ring = setmetatable({
    id = record.id, key = RingData.Key(record.id), names = names, record = record,
  }, RingMeta)

  ring.button = NewSecureButton(names.button, "AnyUp")
  ring.button:SetAttribute("useOnKeyDown", false)
  ring.button:SetAttribute("slice-count", 0)
  ring.button:SetAttribute("open", false)
  ring.closeButton = NewSecureButton(names.close, "AnyDown")
  ring.frame = NewFrame()
  -- Unprotected display children (RingDisplay.lua): textures and font strings only in combat.
  local display = ns.RingDisplay
  if display then
    display.Attach(ring)
  end

  Register(ring)
  ring.button:SetScript("PostClick", function(_, mouseButton, down)
    OnPostClick(ring, mouseButton, down)
  end)
  return ring
end

---------------------------------------------------------------------------
-- Module-level switches (out of combat only; false in combat)
---------------------------------------------------------------------------
--- One switch for all rings: off makes a tap refuse to open. Doesn't close an open ring.
function Ring.SetEnabled(enabled)
  if InCombatLockdown() then
    return false
  end
  wantEnabled = enabled and true or false
  if header then
    header:SetAttribute("rings-enabled", wantEnabled)
  end
  return true
end

--- Whether an opening ring starts a Flick session (spec 026): the header's
--  `flick-enabled`, from RingFlick.lua. A header made later gets the value too. Doesn't change an
--  open ring's bindings.
function Ring.SetFlickEnabled(enabled)
  if InCombatLockdown() then
    return false
  end
  wantFlick = enabled and true or false
  if header then
    header:SetAttribute("flick-enabled", wantFlick)
  end
  return true
end

--- Whether an opening ring starts a Press A session (spec 043): the header's `press-enabled`, with the
--  same rules as Ring.SetFlickEnabled. An open ring keeps the mode it opened with.
function Ring.SetPressEnabled(enabled)
  if InCombatLockdown() then
    return false
  end
  wantPress = enabled and true or false
  if header then
    header:SetAttribute("press-enabled", wantPress)
  end
  return true
end

--- Whether a ring session is open: the header's `opener-index` is set (spec 026 F3). False with no
--  header. Read only; safe any time, in combat too.
function Ring.IsSessionOpen()
  return header ~= nil and header:GetAttribute("opener-index") ~= nil
end

--- Whether the header's `flick-enabled` is set (spec 026 F3), i.e. an opening ring starts a Flick
--  session. `press-enabled` binds the stick keys too. False with no header. Read only; safe any time, in combat too.
function Ring.IsFlickEnabled()
  return header ~= nil and header:GetAttribute("flick-enabled") == true
end

--- Whether the header's `press-enabled` is set. False with no header. Read only; safe any time, in
--  combat too.
function Ring.IsPressEnabled()
  return header ~= nil and header:GetAttribute("press-enabled") == true
end

--- Whether the open session is a Press A one (`press-open`). False with no header or no ring open. Read
--  only; safe any time, in combat too.
function Ring.IsPressOpen()
  return header ~= nil and header:GetAttribute("press-open") == true
end

--- Closes every ring.
function Ring.CloseAll()
  if InCombatLockdown() then
    return false
  end
  if header then
    SecureHandlerExecute(header, 'self:RunAttribute("_ring-closeall")')
  end
  return true
end

-- 1-based index of the stick named "Camera", or nil.
local function FindCameraStick()
  local pad = C_GamePad
  if type(pad) ~= "table" or type(pad.StickIndexToConfigName) ~= "function" then
    return nil
  end
  local count = Ring.MAX_STICKS
  if type(pad.GetDeviceMappedState) == "function" then
    local state = pad.GetDeviceMappedState()
    if type(state) == "table" and type(state.stickCount) == "number" and state.stickCount > 0 then
      count = state.stickCount
    end
  end
  for i = 1, count do
    if pad.StickIndexToConfigName(i - 1) == Ring.CAMERA_STICK_NAME then
      return i
    end
  end
  return nil
end

--- Picks the camera stick's index (fallback 2) and stores it on the header. Returns the index,
-- or false in combat.
function Ring.RefreshStickIndex()
  if InCombatLockdown() then
    return false
  end
  local ok, found = pcall(FindCameraStick)
  stickIndex = (ok and found) or Ring.FALLBACK_STICK_INDEX
  if header then
    header:SetAttribute("stick-index", stickIndex)
  end
  return stickIndex
end
