-- One controller item ring (spec 008): a hidden secure button that a macro clicks
-- (`/click SofaboundRing<ID>`), a protected ring frame, and a close button. B is bound to the close
-- button while the ring is open, unless the action bar buttons are watched (see below). Tap once to
-- open, aim with the right stick, tap again to use the slice the stick points at (or close with the
-- stick centered). Every ring is an instance made by
-- Ring.New(record); there is no module-level "the ring".
--
-- Paging (spec 011): while a ring is open, LB/RB show the previous/next ring of the page order
-- (no wrap, empty and retired rings skipped). One open "session" has two rings on the header:
--  * `opener-index`: the ring whose button opened the session. Its button keeps `open` = true for
--    the whole session, so its next tap is the second tap;
--  * `shown-index`: the ring whose frame is visible. The second tap reads the slot from the stick
--    as always, but takes slice-count and the slice action from the SHOWN ring's button and
--    copies them into the clicked (opener's) button. Tapping any other ring's button, the
--    paged-to ring's included, closes the session and opens that ring fresh.
-- `session` is a number that goes up each time a ring opens. Paging and closing don't change it.
-- The page order is header attributes `page-count` and `page-<i>` (a ring's registration index),
-- written by insecure code out of combat (Ring.SetPageOrder, refreshed by SetSlices and Retire).
--
-- Watching the action bar buttons (spec 023): RingBarWatch.lua wraps Blizzard's 32 gamepad bar
-- buttons with BAR_PRE_SNIPPET and BAR_POST_SNIPPET. After a press has run Blizzard's click, they end
-- the session that was open before it, if it's still open. The header's `bars-watched` attribute
-- turns them on, and the open snippet then doesn't bind B. It's set once all 32 wraps are confirmed,
-- and never cleared. Until then, those two snippets do nothing and B closes the ring through the
-- close button. If it's set while a ring is open, B stays bound to the close button until that
-- session ends.
--
-- Retire and reuse (spec 011): ring:Retire() closes the ring, clears its slices and sets the
-- `retired` attribute on its button (the open snippet refuses it and paging skips it). The
-- instance keeps its registration index and header frameref, so a later Ring.New for exactly the
-- same button name reuses it instead of making new frames.
--
-- Rules for this file (combat and taint):
--  * Global names follow the spec's patterns, from RingData.Names: SofaboundRing<ID> (the
--    button) and SofaboundRing<ID>_Close (the close button, named because SetBindingClick binds
--    by name). They must be global for `/click` and SetBindingClick (CLAUDE.md's
--    Sofabound-prefixed global-name exception). IDs can't contain "_", so no ring's button can
--    take another ring's close-button name. Ring.New refuses when either name already exists,
--    unless both are a retired instance's own frames with exactly that name (reuse).
--  * The two shared page buttons are SofaboundRing_PagePrev and SofaboundRing_PageNext (named
--    for SetBindingClick; the SofaboundRing_<Name> pattern can't match a ring ID). They are made
--    with the header; the first Ring.New refuses when either name is already taken. The ring
--    frame and the header stay unnamed.
--  * In combat only the restricted environment changes anything: the snippets below set `open`,
--    `type`, `item`, `spell`, `toy`, `pet-guid`, `mount-id` (and clear `macro` and `macrotext`),
--    `opener-index`, `shown-index` and `session`, show/hide ring frames, and bind or unbind B, LB
--    and RB.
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
--  * One binding owner per session: the header. The open snippet binds PADLSHOULDER and
--    PADRSHOULDER (the page buttons) and, unless `bars-watched` is set, PAD2 (the opener's close
--    button) on the header, which is never hidden, so paging (which hides one ring frame and shows
--    another) never touches them. The close-all snippet clears them, and every close path ends in
--    it: use, the close button, a centered tap, a watched press, the state driver, CloseAll,
--    SetSlices or Retire on a ring in the session, and opening a ring.
--  * Insecure code never shows a ring frame. It hides one only by running the close snippets
--    through SecureHandlerExecute, out of combat.
--  * One shared header (SecureHandlerStateTemplate) holds every ring's frameref, the
--    enabled flag, the stick index, the page order, the session indexes, the close and page
--    snippets and the state driver that closes rings on death, vehicle UI or a pet battle. A new
--    ring only registers itself with it.
--  * Nothing touches Blizzard's gamepad-mode binding groups, its binding manager or its
--    Start-button menu (their names are kept out of this file for the static checks), and no
--    Blizzard templates other than the secure ones (SecureActionButtonTemplate,
--    SecureFrameTemplate, SecureHandlerStateTemplate). CameraHold.lua makes the camera hold frame.
--  * No frame here has a stick handler. In game, on plain frames out of combat, any addon handler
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

local getmetatable, pcall, setmetatable, tonumber, tostring, type, ipairs =
  getmetatable, pcall, setmetatable, tonumber, tostring, type, ipairs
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
Ring.STATE_DRIVER = "[dead][vehicleui][petbattle] block; open"
Ring.CAMERA_STICK_NAME = "Camera" -- the stick config name the camera follows
Ring.CAMERA_HOLD_MAX = 0.5 -- seconds the camera stays held after a ring closes, at most

Ring.PAGE_PREV_NAME = "SofaboundRing_PagePrev"
Ring.PAGE_NEXT_NAME = "SofaboundRing_PageNext"

---------------------------------------------------------------------------
-- Restricted snippets (built once). See the file header for the text rules.
---------------------------------------------------------------------------
-- Header attribute: hides one ring's frame and marks its button closed. Bindings and the session
-- indexes are left alone. Run as header:RunAttribute("_ring-hide", ringIndex).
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

-- Header attribute: ends the session. Hides every ring, clears every binding the header owns and
-- forgets the opener and shown rings.
Ring.CLOSE_ALL_SNIPPET = [[
local total = tonumber(self:GetAttribute("ring-count")) or 0
for i = 1, total do
  self:RunAttribute("_ring-hide", i)
end
self:ClearBindings()
self:SetAttribute("opener-index", nil)
self:SetAttribute("shown-index", nil)
]]

-- Header attribute: closes one ring. Run as header:RunAttribute("_ring-close", ringIndex). A ring
-- in the open session (the opener or the shown ring) ends the whole session; any other ring is
-- only hidden.
Ring.CLOSE_SNIPPET = [[
local index = tonumber((...))
if not index then return end
if index == tonumber(self:GetAttribute("opener-index"))
    or index == tonumber(self:GetAttribute("shown-index")) then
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

-- Ring button pre-click (self = ring button, owner = header). Down clicks are ignored, so one tap
-- toggles once. Closed: open (or refuse) and cancel the click. Opening ends any session, shows
-- this ring, makes it the opener and the shown ring, starts a new `session` number, and binds LB/RB
-- on the header, and B too unless the action bar buttons are watched. Open (the
-- opener's second tap): pick the slot (1..8) from the stick, copy the SHOWN ring's action for it
-- into this button (or clear type), close the session, and let the click run. A slot past the
-- shown ring's slice-count is empty and takes the dead-zone path: type cleared, ring closed (spec
-- 010). Before choosing it clears every action attribute a slice may have set (item, spell, toy,
-- macro, macrotext, pet-guid and mount-id), so a previous slice's value never leaks (spec 015).
-- Then slice type item/spell/toy sets `type` and the attribute of that name; pet and mount clear
-- `type` (no secure action) and set `pet-guid` or `mount-id`, which the insecure PostClick reads;
-- anything else clears `type`. A nil value (a pet that couldn't be resolved) leaves the attribute
-- nil, and neither Blizzard's secure actions nor the PostClick do anything for a nil attribute. The
-- open path clears `type`, `pet-guid` and `mount-id` too: PostClick runs after every click, a
-- cancelled one included.
Ring.PRE_CLICK_SNIPPET = [[
if down then return false end
if not self:GetAttribute("open") then
  self:SetAttribute("type", nil)
  self:SetAttribute("pet-guid", nil)
  self:SetAttribute("mount-id", nil)
  if self:GetAttribute("retired") then return false end
  if not owner:GetAttribute("rings-enabled") then return false end
  if owner:GetAttribute("state-ringblock") == "block" then return false end
  if (tonumber(self:GetAttribute("slice-count")) or 0) < 1 then return false end
  owner:RunAttribute("_ring-closeall")
  local index = tonumber(self:GetAttribute("ring-index"))
  local frame = self:GetFrameRef("ring-frame")
  frame:Show()
  frame:EnableGamePadStick(true)
  if not owner:GetAttribute("bars-watched") then
    owner:SetBindingClick(true, "PAD2", self:GetFrameRef("ring-close"))
  end
  owner:SetBindingClick(true, "PADLSHOULDER", "]] .. Ring.PAGE_PREV_NAME .. [[")
  owner:SetBindingClick(true, "PADRSHOULDER", "]] .. Ring.PAGE_NEXT_NAME .. [[")
  owner:SetAttribute("opener-index", index)
  owner:SetAttribute("shown-index", index)
  owner:SetAttribute("session", (tonumber(owner:GetAttribute("session")) or 0) + 1)
  self:SetAttribute("open", true)
  return false
end
local source = self
local shown = tonumber(owner:GetAttribute("shown-index"))
if shown then
  source = owner:GetFrameRef("ring-" .. shown) or self
end
local n = tonumber(source:GetAttribute("slice-count")) or 0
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
local slice
if n >= 1 then
]] .. RingMath.SnippetFragment() .. [[
end
if slice and slice > n then slice = nil end
local kind = slice and source:GetAttribute("slice-" .. slice .. "-type")
local value = slice and source:GetAttribute("slice-" .. slice .. "-value")
self:SetAttribute("item", nil)
self:SetAttribute("spell", nil)
self:SetAttribute("toy", nil)
self:SetAttribute("macro", nil)
self:SetAttribute("macrotext", nil)
self:SetAttribute("pet-guid", nil)
self:SetAttribute("mount-id", nil)
if kind == "item" or kind == "spell" or kind == "toy" then
  self:SetAttribute("type", kind)
  self:SetAttribute(kind, value)
elseif kind == "pet" then
  self:SetAttribute("type", nil)
  self:SetAttribute("pet-guid", value)
elseif kind == "mount" then
  self:SetAttribute("type", nil)
  self:SetAttribute("mount-id", value)
else
  self:SetAttribute("type", nil)
end
owner:RunAttribute("_ring-close", self:GetAttribute("ring-index"))
]]

-- Close button pre-click (self = close button): close its ring and cancel the click.
Ring.CLOSE_CLICK_SNIPPET = [[
owner:RunAttribute("_ring-close", self:GetAttribute("ring-index"))
return false
]]

-- Page button pre-click (self = page button, owner = header; `page-step` is -1 or 1 on the
-- button). Finds the shown ring in the page order and steps to the next usable ring that way (not
-- retired, slice-count at least 1), with no wrap. At an end, with no session, or when the shown
-- ring isn't in the order, nothing changes. The target frame is shown before the old one is
-- hidden, so the old frame's OnHide sees a ring still shown and the camera stays held. The
-- bindings stay on the header; the opener's button stays open. Always cancels the click.
Ring.PAGE_SNIPPET = [[
local step = tonumber(self:GetAttribute("page-step")) or 0
local shown = tonumber(owner:GetAttribute("shown-index"))
if step == 0 or not shown then return false end
local total = tonumber(owner:GetAttribute("page-count")) or 0
local pos
for i = 1, total do
  if tonumber(owner:GetAttribute("page-" .. i)) == shown then pos = i end
end
if not pos then return false end
local target
local i = pos + step
while not target and i >= 1 and i <= total do
  local index = tonumber(owner:GetAttribute("page-" .. i))
  local ring = index and owner:GetFrameRef("ring-" .. index)
  if ring and not ring:GetAttribute("retired")
      and (tonumber(ring:GetAttribute("slice-count")) or 0) >= 1 then
    target = index
  end
  i = i + step
end
if not target then return false end
local newFrame = owner:GetFrameRef("ring-" .. target):GetFrameRef("ring-frame")
if not newFrame then return false end
newFrame:Show()
newFrame:EnableGamePadStick(true)
owner:SetAttribute("shown-index", target)
local old = owner:GetFrameRef("ring-" .. shown)
local oldFrame = old and old:GetFrameRef("ring-frame")
if oldFrame then
  oldFrame:Hide()
  oldFrame:EnableGamePadStick(false)
end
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
local stickIndex = Ring.FALLBACK_STICK_INDEX
local instances = {}        -- every ring made by Ring.New, in registration order
local byButton = {}         -- ring button -> instance (for reuse)
local pageRings             -- the list last given to Ring.SetPageOrder (instances), or nil
local pageButtons = {}      -- the two page buttons, once the header exists

local function NewSecureButton(name, clicks)
  local button = CreateFrame("Button", name, UIParent, "SecureActionButtonTemplate")
  button:SetSize(1, 1)
  button:SetAlpha(0)
  button:EnableMouse(false)
  button:RegisterForClicks(clicks)
  return button
end

-- One page button: down clicks only (like the close button), its step on `page-step`, wrapped by
-- the header with the page snippet.
local function NewPageButton(frame, name, step)
  local button = NewSecureButton(name, "AnyDown")
  button:SetAttribute("page-step", step)
  SecureHandlerWrapScript(button, "OnClick", frame, Ring.PAGE_SNIPPET)
  return button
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
  frame:SetAttribute("page-count", 0)
  frame:SetAttribute("rings-enabled", wantEnabled)
  frame:SetAttribute("stick-index", stickIndex)
  header = frame
  pageButtons.prev = NewPageButton(frame, Ring.PAGE_PREV_NAME, -1)
  pageButtons.next = NewPageButton(frame, Ring.PAGE_NEXT_NAME, 1)
  RegisterStateDriver(frame, "ringblock", Ring.STATE_DRIVER)
  return frame
end

--- The two shared page buttons ({ prev, next }), empty before the first ring (read only; tests).
function Ring.GetPageButtons()
  return pageButtons
end

--- The shared header frame, or nil before the first ring (read only; for tests and display).
function Ring.GetHeader()
  return header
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
}

--- Action attributes (`type`, value) for one saved slice ({ kind, id }), or nil for an invalid
-- slice. Every valid slice gets a type, even when its value can't be resolved right now (a pet
-- species with no owned pet: value nil), so slot N always holds saved slice N (spec 010 fixed
-- slots). Read only; safe any time.
local function SliceAction(slice)
  if type(slice) ~= "table" or not IsPositiveInteger(slice.id) then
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

--- Shown state of the ring frame; safe any time. While paged away, the opener's frame is hidden
-- (IsOpen false) but its button stays `open`; see IsInSession.
function RingMeta:IsOpen()
  return self.frame:IsShown() and true or false
end

--- True while this ring is the session's opener or shown ring; safe any time.
function RingMeta:IsInSession()
  if not header then
    return false
  end
  local index = self.index
  return index == tonumber(header:GetAttribute("opener-index"))
    or index == tonumber(header:GetAttribute("shown-index"))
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

---------------------------------------------------------------------------
-- Page order (out of combat; header attributes page-count and page-<i>)
---------------------------------------------------------------------------
local function IsPageable(ring)
  return type(ring) == "table" and getmetatable(ring) == RingMeta and not ring.retired
    and (tonumber(ring.button:GetAttribute("slice-count")) or 0) >= 1
end

-- Writes the stored list's usable rings (not retired, not empty, no duplicates) to the header.
local function WritePageOrder()
  if not header or not pageRings then
    return
  end
  local count, seen = 0, {}
  for _, ring in ipairs(pageRings) do
    if IsPageable(ring) and not seen[ring] then
      seen[ring] = true
      count = count + 1
      header:SetAttribute("page-" .. count, ring.index)
    end
  end
  for i = count + 1, ringCount do
    header:SetAttribute("page-" .. i, nil)
  end
  header:SetAttribute("page-count", count)
end

--- Sets the paging order from a list of rings (Ring instances, in list order). Empty and retired
-- rings are left out; SetSlices and Retire rewrite the order from the same list. Out of combat
-- only: returns false in combat (or for a non-table) and changes nothing.
function Ring.SetPageOrder(rings)
  if InCombatLockdown() or type(rings) ~= "table" then
    return false
  end
  local list = {}
  for i, ring in ipairs(rings) do
    list[i] = ring
  end
  pageRings = list
  WritePageOrder()
  return true
end

--- Writes the slice attributes from a saved slice list (out of combat only), closing the session
-- first if this ring is in it. Per slot: `slice-N-type` / `slice-N-value` (what the snippet uses,
-- from SliceAction) and `slice-N-kind` / `slice-N-id` (the saved kind and ID, read by the display:
-- an item's or a pet's value isn't its saved ID). Invalid entries are skipped; at most
-- RingMath.MAX_SLICES are used. Refreshes the page order (a ring that becomes empty leaves it, one
-- that fills joins it). Returns false in combat and changes nothing.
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
  WritePageOrder()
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
-- `retired` on its button so a tap opens nothing, and takes it out of the page order. Its frames,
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
-- CameraHold's frame holds the camera while any ring frame is shown, also while paging (which shows
-- the new frame before hiding the old one). When a ring closes, the player's stick is usually still
-- pushed and the camera would jump, so it stays held until the stick is inside RingMath.DEAD_ZONE or
-- CAMERA_HOLD_MAX seconds pass. If a ring opens first, that one holds it.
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
-- (paging, or the whole UI was hidden).
local function OnRingFrameHidden()
  local ok, shown = pcall(AnyRingShown)
  if not (ok and shown) then
    Ring.StartCameraHold()
  end
end

Ring.EMPTY_TEXT = "%s is empty. Add items with /sofa rings."

--- Insecure, from the ring button's PostClick: summons the pet the snippet picked on this up click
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

--- Insecure, from the ring button's PostClick: summons the mount the snippet picked on this up
-- click (the button's `mount-id`, re-checked) with C_MountJournal.SummonByID, looked up at call
-- time and called under pcall. The same rules as Ring.SummonPickedPet: nothing on a down click, in
-- combat or without a valid ID, and no attribute writes. 0 is never passed: it would summon a
-- random favorite. Returns whether it called the API (for tests).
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

--- Insecure, from the ring button's PostClick, in combat only: when the mount the snippet picked on
-- this up click (`mount-id`, re-checked) is the active one, dismounts with the global Dismount(),
-- looked up at call time and called under pcall. Any other mount, a down click, or out of combat
-- does nothing. Never summons and writes no attributes. Returns whether it called the API (for tests).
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

--- Insecure, after the click (up clicks only, once per tap): a pick of a pet or mount slice summons
-- it (Ring.SummonPickedPet, Ring.SummonPickedMount), or in combat dismounts from the picked mount
-- (Ring.DismountPickedMount). A tap on an empty ring that the snippet refused opens the editor on
-- that ring out of combat (ns.RingEditor, looked up at call time), or prints the empty-ring message
-- in combat or without an editor. Nothing protected happens here; the editor's own Open refuses in
-- combat too. A retired, disabled, blocked or open ring does nothing.
local function OnPostClick(ring, _, down)
  if down then
    return
  end
  local button = ring.button
  if Ring.SummonPickedPet(button, down) or Ring.SummonPickedMount(button, down)
      or Ring.DismountPickedMount(button, down) then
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
-- both belong to a retired ring with exactly that button name, which is reused), or when the first
-- ring finds a page-button name taken. The slices aren't applied here; call ring:SetSlices.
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
  if not header and (_G[Ring.PAGE_PREV_NAME] ~= nil or _G[Ring.PAGE_NEXT_NAME] ~= nil) then
    return nil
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
