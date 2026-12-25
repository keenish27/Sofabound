-- Mouse drag and drop in the ring editor (spec 018). Refusals show in red (spec 032, through
-- Internal.ShowError); successes and notes stay in chat. This file holds: drops from the game's cursor
-- onto slots, the slot area and ring tabs (T2); slice drags inside the editor (swap, move to the
-- end, remove off the window; T3); and a ring tab drag that puts the ring's macro on the cursor (the
-- one cursor path, T4). The rules it follows:
--   * Browse mode only, out of combat, never while the rename box is open (CanDrag). Anything else
--     ignores a drop or a drag start and leaves the cursor as it was, with nothing printed. Except a
--     popup (spec 033): a drop on a slot or card closes it first (RingEditorPopup.Absorb), then lands.
--   * Insecure frames only: no secure or action-button templates, no key bindings, nothing of
--     Blizzard's controller state.
--   * A slice is never put on the game cursor, so it can't land on an action bar or in a bag. Only a
--     ring tab drag puts something there (the ring's macro, T4).
--   * Edits go through the editor's own paths (Rings.AddEntry, the swap and move actions).
--
-- This file shares the editor's internals through ns.RingEditorInternal (made by RingEditor.lua,
-- which loads first) and reads the editor's changing values (state, window frame) through its
-- accessors at call time, never copied.
--
-- Drops (T2). A drop is OnReceiveDrag on a slot, a ring tab or the slot area, or a click with
-- something on the cursor (a slot or tab OnClick through RingEditor.lua's OnMouseClick, the slot
-- area's OnMouseUp), like Blizzard's own item slots:
--   * The cursor is read with GetCursorInfo at call time. Empty: not a drop (a plain click goes on
--     as before).
--   * A slot or the slot area adds to the selected ring; a ring tab adds to that ring and selects it
--     first (also when the add is then refused, so the player sees why). "New Ring" is not a target:
--     a drop or a click there with something on the cursor does nothing and leaves the cursor alone.
--   * What the cursor holds is mapped by SliceFromCursor. Toy and pet lookups (PlayerHasToy,
--     C_PetJournal.GetPetInfoByPetID) are read at call time under pcall; an error, a missing API or a
--     secret value counts as unknown. Nothing a ring can hold: CANT_HOLD_TEXT is shown in red and the
--     cursor is left alone. That includes an item with no use (Rings.ItemHasNoUse, spec 018
--     Behavior 1.6 as changed by 032 F1): not an owned toy, data loaded and no item spell. Toys are
--     never checked, and an item whose data isn't loaded yet (no name) is accepted.
--   * A macro (spec 042) is checked by its index before its ID is used, because the ID means the first
--     usable macro of that name in its list: a ring macro gets Rings.RING_MACRO_TEXT, and a later one of
--     the same name CANT_HOLD_TEXT.
--   * Rings.AddEntry adds at the end (a filled slot is never replaced). Added: ClearCursor, focus
--     on the new slice, redraw, no chat line (as the Add picker). Refused: its message is shown in
--     red and the cursor is left alone.
--   * One release, one drop. The stub can't tell whether the client fires both OnReceiveDrag and
--     OnClick (or OnMouseUp) on one release (Blizzard's mail attachment button wires both to the
--     same toggle, which hints it doesn't, but that's unconfirmed). So a second drop on the same
--     target within the same frame (same GetTime value; GetTime is fixed for the whole frame) is
--     swallowed: a refused drop shows once, and the click after an accepted drop (cursor now
--     empty) doesn't go on to open the Add picker. To check in game.
--   * The Style row's open list (spec 023) isn't browse mode, so drops and drag starts do nothing
--     then. A click that closes the list calls BlockRelease, so if the same release (same GetTime
--     value) also sends a drop after it, nothing is dropped. The editor also ignores a click there
--     while TakeDragRelease says it may be the release of a slice drag (pressing A on the row can
--     cancel a drag and open the list while the mouse button is still held).
--
-- Slice drags (T3). A left-drag on a filled slot of the selected ring (OnDragStart; only when drags
-- may run and the game cursor is empty) starts a slice drag. The slice stays off the game cursor
-- (no Pickup call, no ClearCursor): an unnamed, mouse-disabled icon on UIParent (TOOLTIP strata,
-- above the editor) follows the pointer, the source slot draws as held (DrawSlots asks HeldSlot),
-- and the state stays "browse". On OnDragStop (the source slot), the pointer decides (IsMouseOver):
--   * another slot holding a slice: the editor's swap action; an empty slot: its move-to-end action
--     (the controller move's rules and focus);
--   * its own slot, or the window anywhere else (tabs, buttons, background): nothing;
--   * outside the window: Rings.RemoveSlot, its message in chat (red when it refuses). The controller
--     footer hangs below the window, so it counts as outside. IsMouseOver tests the rectangle only,
--     so another window drawn over the editor's rectangle counts as inside.
--   * A click the client may send on that same release is swallowed (as for drops).
-- Cancelled with no change (icon hidden, held look gone; a later OnDragStop does nothing): a
-- right-click (IsMouseButtonDown polled in the icon's OnUpdate; unverified in game), anything that
-- ends browse mode or the editor's OnHide (close button, Escape through UISpecialFrames, entering
-- combat, loading screens), and any controller press (RingEditor.Handle stops it first). There is no
-- keyboard capture: Escape closes the editor, as it always has (spec 018 Decisions). A ring or slice
-- changed under the drag (a slash edit) ends it with no change right away (the icon's OnUpdate
-- checks the slot's slice; the redraw checks the selected ring), and so does the left button found
-- up without an OnDragStop, so a lost OnDragStop never leaves a drag stuck.
--
-- Ring tab drags (T4). A left-drag on a ring's tab (OnDragStart; never "New Ring"; only when drags
-- may run, no slice drag runs and the game cursor is empty) puts that ring's macro on the game
-- cursor, for mouse drags only (spec 018 Behavior 3.4, overriding spec 016 step 2 for this case):
--   * The macro is created or updated exactly as placing with Y does (Rings.EnsureMacro, its
--     refusal red, note in chat, as Place does). It can't be made: nothing goes on the cursor.
--   * Then PickUpRingMacro puts it on the cursor, the editor's only cursor path and the one macro
--     pickup in the editor files. No chat line. Blizzard's own action bars take the drop; no
--     Blizzard frame is called, hooked or named here, and nothing of the gamepad bar's edit UI is.
--   * The selected ring and the focus don't change. A click or OnReceiveDrag the client may send
--     to the same tab on that release (with the macro now on the cursor) is swallowed, so it neither
--     selects the ring nor shows red text. Dropping the macro on the editor later (any slot, the slot
--     area, another tab) is a normal drop: Rings.RING_MACRO_TEXT, cursor left alone.
--   * Clicking a tab still selects it; Y still starts
--     placing (RingEditorPlace.lua); /sofa ring macro is unchanged.
--
-- What GetCursorInfo returns: "item", itemID; "spell" with the spellID in the 4th return; "mount",
-- mountID; "battlepet", petGUID; "macro", the macro's index (as Blizzard's own code reads them,
-- SharedUIPanelTemplates.lua:1946-1964). Unverified on Forever (check in game): a toy from the toy box
-- is expected to arrive as "item", a profession skill as "spell" with the spellID in the 4th return.
local _, ns = ...

local type, pcall, tostring, ipairs = type, pcall, tostring, ipairs
local InCombatLockdown, CreateFrame = InCombatLockdown, CreateFrame
-- GetCursorInfo, ClearCursor, GetTime, PlayerHasToy, C_PetJournal, issecretvalue, GetCursorPosition,
-- IsMouseButtonDown, UIParent and the macro pickup (T4) are read at call time.

local RingEditorState = ns.RingEditorState
local Internal = ns.RingEditorInternal

local RingEditorDrag = {}
ns.RingEditorDrag = RingEditorDrag

RingEditorDrag.CANT_HOLD_TEXT = "Rings can't hold that."

local dropArea = nil                -- the frame behind the slots (made on the editor's first open)
local lastDropTime, lastDropTarget = nil, nil -- the last drop, for the one-drop-per-release guard
local lastDragEnd = nil             -- GetTime() of the last slice drag's end (T3)
local blockedRelease = nil          -- GetTime() of a click that closed the Style list (BlockRelease)

--- Maps a GetCursorInfo() result to a slice (RingData.KINDS): returns `kind, id`, or nil when a ring
--  can't hold it, with a third return for a red text other than CANT_HOLD_TEXT. Pure: `lookups` supplies
--  hasToy(itemID), petSpecies(petGUID) and macroID(index) (the slice ID, or nil and a red text), which the
--  caller wraps around the WoW APIs. `a`, (unused) and `c` are the 2nd to 4th returns of GetCursorInfo.
function RingEditorDrag.SliceFromCursor(lookups, cursorType, a, _, c)
  if type(lookups) ~= "table" then return nil end
  if cursorType == "item" then
    if type(a) ~= "number" then return nil end
    if type(lookups.hasToy) == "function" and lookups.hasToy(a) == true then return "toy", a end
    return "item", a
  elseif cursorType == "spell" then
    -- The 2nd return is a spellbook slot; the spellID is the 4th.
    if type(c) == "number" then return "spell", c end
  elseif cursorType == "mount" then
    if type(a) == "number" then return "mount", a end
  elseif cursorType == "battlepet" then
    if type(a) == "string" and type(lookups.petSpecies) == "function" then
      local species = lookups.petSpecies(a)
      if type(species) == "number" then return "pet", species end
    end
  elseif cursorType == "macro" then
    if type(a) == "number" and type(lookups.macroID) == "function" then
      local id, refusal = lookups.macroID(a)
      if type(id) == "string" then return "macro", id end
      return nil, nil, refusal
    end
  end
  return nil
end

---------------------------------------------------------------------------
-- Reading the game (at call time, guarded)
---------------------------------------------------------------------------
--- `value`, or nil when it is a secret (addons can't compare or do math on one).
local function Known(value)
  local check = issecretvalue
  if type(check) == "function" and check(value) then return nil end
  return value
end

--- The first return of `fn(...)` under pcall; nil when `fn` is missing, raises or gives a secret.
local function SafeFirst(fn, ...)
  if type(fn) ~= "function" then return nil end
  local ok, value = pcall(fn, ...)
  if not ok then return nil end
  return Known(value)
end

-- The lookups SliceFromCursor gets: each reads its API at call time and never raises.
local LOOKUPS = {
  hasToy = function(itemID) return SafeFirst(PlayerHasToy, itemID) end,
  petSpecies = function(petGUID)
    local journal = C_PetJournal
    return SafeFirst(type(journal) == "table" and journal.GetPetInfoByPetID, petGUID)
  end,
  macroID = function(index)
    local macros = ns.RingMacros
    macros.Reset()
    local macro = macros.AtIndex(index)
    if not macro then return nil end
    if macros.OpensRing(macro.text) then return nil, Internal.Rings().RING_MACRO_TEXT end
    local meant = macros.Resolve(macro.id)
    return meant and meant.index == macro.index and macro.id or nil
  end,
}

--- What is on the game cursor (GetCursorInfo's first four returns), or nil when it is empty or
-- can't be read.
local function ReadCursor()
  local get = GetCursorInfo
  if type(get) ~= "function" then return nil end
  local ok, cursorType, a, b, c = pcall(get)
  if not ok or type(Known(cursorType)) ~= "string" then return nil end
  return cursorType, Known(a), b, Known(c)
end

--- Whether something is on the game cursor (false if it can't be read).
function RingEditorDrag.HasCursor() return ReadCursor() ~= nil end

--- GetTime(), or nil without it.
local function Now()
  local getTime = GetTime
  if type(getTime) ~= "function" then return nil end
  local now = getTime()
  return type(now) == "number" and now or nil
end

---------------------------------------------------------------------------
-- The browse-mode gate
---------------------------------------------------------------------------
--- Whether a drop or a drag start may run now: the editor shown, out of combat, in browse mode and
-- not renaming.
local function CanDrag()
  local frame = Internal.Frame()
  if not frame or not frame:IsShown() or InCombatLockdown() then return false end
  if ns.RingEditor.IsRenaming() then return false end
  local state = Internal.State()
  return state ~= nil and state.mode == "browse"
end
RingEditorDrag.CanDrag = CanDrag

--- Makes the rest of this mouse release drop nothing (a click on it closed the Style list).
function RingEditorDrag.BlockRelease() blockedRelease = Now() end

---------------------------------------------------------------------------
-- Drops from the game (T2)
---------------------------------------------------------------------------
local OwnTabRelease -- the release of a ring tab's own drag (T4, defined with the tab drags)

--- Whether this drop is the second one of the same release (same target, same frame).
local function SameRelease(target)
  local now = Now()
  if now ~= nil and now == lastDropTime and target == lastDropTarget then return true end
  lastDropTime, lastDropTarget = now, target
  return false
end

--- The ring a drop on `area`/`index` goes to; a ring tab selects its ring first (focus on that tab).
local function DropRing(rings, area, index)
  if area == "tabs" then
    Internal.RunAction({ name = "selectTab", index = index }, rings)
    local state = Internal.State()
    state.area, state.tab = "tabs", index
  end
  return Internal.SelectedRing(rings)
end

--- Adds what the cursor holds (`cursorType, a, b, c`) to `ring`, by the drop rules in the header.
local function AddFromCursor(ring, cursorType, a, b, c)
  local kind, id, refusal = RingEditorDrag.SliceFromCursor(LOOKUPS, cursorType, a, b, c)
  local rings = Internal.Rings()
  if not kind then
    Internal.ShowError(refusal or RingEditorDrag.CANT_HOLD_TEXT)
    return
  end
  if kind == "item" and type(rings.ItemHasNoUse) == "function" and rings.ItemHasNoUse(id) then
    Internal.ShowError(RingEditorDrag.CANT_HOLD_TEXT)
    return
  end
  local ok, message = rings.AddEntry(ring, kind, id)
  if not ok then
    Internal.ShowError(message)
    return
  end
  local clear = ClearCursor
  if type(clear) == "function" then clear() end
  RingEditorState.FocusSlot(Internal.State(), Internal.SliceCount(ring))
end

--- A drop on a slot (`area` "slots", `index` its number), a ring tab ("tabs", its index) or the
-- slot area ("area"). Returns true when it was a drop (handled, refused, or ignored on "New Ring"
-- or on a release that BlockRelease covers), so a click stops there; false when nothing was on the
-- cursor or drops can't run now. With a popup open the popup closes first, then the drop lands (spec 033).
function RingEditorDrag.Drop(area, index)
  if ns.RingEditorPopup.IsOpen() then return ns.RingEditorPopup.Absorb(area, index) end
  if not CanDrag() then return false end
  if blockedRelease ~= nil and blockedRelease == Now() then return true end
  local target = area .. ":" .. tostring(index)
  local cursorType, a, b, c = ReadCursor()
  if cursorType == nil then
    -- A click right after an accepted drop of the same release (the cursor is empty now) is
    -- part of that drop.
    -- So is a click on the release that ended a slice drag (T3).
    local now = Now()
    if now == nil then return false end
    return (now == lastDropTime and target == lastDropTarget) or now == lastDragEnd
  end
  local rings = Internal.LiveRings()
  Internal.Sync(rings)
  if area == "tabs" and (type(index) ~= "number" or index < 1 or index > #rings) then
    return true -- "New Ring" (or a hidden tab): not a drop target; the cursor stays as it is
  end
  if area == "tabs" and OwnTabRelease(index, cursorType, a) then return true end
  if SameRelease(target) then return true end
  local ring = DropRing(rings, area, index)
  if ring then AddFromCursor(ring, cursorType, a, b, c) end
  ns.RingEditor.Refresh()
  return true
end

---------------------------------------------------------------------------
-- The slot area (one frame behind the 8 slots)
---------------------------------------------------------------------------
--- Makes the slot area on the editor window (once; RingEditor.lua's CreateWindow calls it). It is
-- an unnamed, mouse-enabled frame at the window's own frame level, so the slots (one level up) stay
-- on top; it covers the grid and a few pixels around it (not under it), not the ring list or the bottom
-- strip. Shown only while the slot grid is (ShowDropArea).
function RingEditorDrag.NewDropArea()
  local frame = Internal.Frame()
  if dropArea or not frame then return dropArea end
  local slot, cols = Internal.SLOT, RingEditorState.COLUMNS
  local rows = RingEditorState.SLOTS / cols
  local pad = 4
  dropArea = CreateFrame("Frame", nil, frame)
  dropArea:SetFrameLevel(frame:GetFrameLevel())
  dropArea:SetPoint("TOPLEFT", frame, "TOPLEFT", Internal.CELL_X - pad, Internal.CELL_Y + pad)
  dropArea:SetSize((cols - 1) * slot.pitchX + slot.w + 2 * pad, (rows - 1) * slot.pitchY + slot.h + 2 * pad)
  dropArea:EnableMouse(true)
  dropArea:SetScript("OnReceiveDrag", function() RingEditorDrag.Drop("area") end)
  dropArea:SetScript("OnMouseUp", function(_, button)
    if button == "LeftButton" then RingEditorDrag.Drop("area") end
  end)
  dropArea:Hide()
  return dropArea
end

--- Shows or hides the slot area with the slot grid (RingEditor.lua's DrawSlots / HideRightPanel).
function RingEditorDrag.ShowDropArea(shown)
  if dropArea then dropArea:SetShown(shown and true or false) end
end

--- The slot area frame (tests), or nil before the editor's first open.
function RingEditorDrag.DropArea() return dropArea end

---------------------------------------------------------------------------
-- Slice drags inside the editor (T3)
---------------------------------------------------------------------------
-- sliceDrag = { record, key, from, slice, rightDown } while a slice drag runs, else nil. The ring is
-- remembered by record and key (like the editor's move), so a slash edit mid-drag ends it with no
-- change. The state's mode stays "browse".
local sliceDrag = nil
local pointer = nil       -- the icon that follows the pointer (made on the first slice drag)
local releasePending = false -- a drag was cancelled before its release (OnDragStop still to come)
local POINTER_SIZE = 36

--- Hides the pointer icon and forgets the slice drag. No change to the ring, no redraw. Safe when
-- no drag runs.
local function StopSliceDrag()
  if sliceDrag then releasePending = true end
  sliceDrag = nil
  if pointer then pointer:Hide() end
end
RingEditorDrag.StopSliceDrag = StopSliceDrag

--- Whether `ring` (a Rings entry) is still the dragged ring and its slot still holds the slice.
local function DragStillOn(ring, drag)
  return ring ~= nil and drag ~= nil and ring.record == drag.record and ring.key == drag.key
    and type(ring.record.slices) == "table" and ring.record.slices[drag.from] == drag.slice
end

--- The slot of `ring` a slice drag holds (drawn as held), or nil. Every redraw asks, so a drag whose
-- ring, slot or slice changed under it (a slash edit, another ring selected) stops here.
function RingEditorDrag.HeldSlot(ring)
  if not sliceDrag then return nil end
  if DragStillOn(ring, sliceDrag) then return sliceDrag.from end
  StopSliceDrag()
  return nil
end

--- Whether a slice drag is running (tests).
function RingEditorDrag.IsDraggingSlice() return sliceDrag ~= nil end

--- Whether mouse `button` is down now (IsMouseButtonDown, read at call time); `unknown` when the
-- API is missing, raises or gives a secret.
local function ButtonDown(button, unknown)
  local isDown = IsMouseButtonDown
  if type(isDown) ~= "function" then return unknown end
  local ok, down = pcall(isDown, button)
  down = ok and Known(down)
  if type(down) ~= "boolean" then return unknown end
  return down
end

local function RightDown() return ButtonDown("RightButton", false) end

--- For a click with the Style list open: whether it may be the release of a slice drag, which is one
-- that was cancelled and hasn't been released yet, or one that ended in this frame (the click can
-- come before or after OnDragStop). A cancelled drag's release is over after this, so it never
-- costs more than one click.
function RingEditorDrag.TakeDragRelease()
  if releasePending then
    releasePending, lastDragEnd = false, Now()
    return true
  end
  return lastDragEnd ~= nil and lastDragEnd == Now()
end

--- Stops waiting for a cancelled drag's release if the left button is already up (its OnDragStop
-- never came, for example because the slot was hidden). Called when the Style list opens, so its
-- clicks aren't ignored for a release that's over.
function RingEditorDrag.ForgetLostRelease()
  if not ButtonDown("LeftButton", true) then releasePending = false end
end

--- Moves the pointer icon to the mouse pointer (GetCursorPosition is in screen pixels; dividing by
-- UIParent's effective scale gives UI units).
local function FollowPointer()
  local getPos, parent = GetCursorPosition, UIParent
  if type(getPos) ~= "function" or type(parent) ~= "table" then return end
  local x, y = getPos()
  x, y = Known(x), Known(y)
  if type(x) ~= "number" or type(y) ~= "number" then return end
  local scale = Known(parent:GetEffectiveScale())
  if type(scale) ~= "number" or scale <= 0 then scale = 1 end
  pointer:ClearAllPoints()
  pointer:SetPoint("CENTER", parent, "BOTTOMLEFT", x / scale, y / scale)
end

local EndSliceDrag -- RingEditorDrag.EndSliceDrag, defined below

--- Each frame of a slice drag: follow the pointer. The left button up finishes the drag as its
-- OnDragStop would (as Blizzard's chat tab drag checks its drag button each frame and stops the
-- drag), so the result is the same whichever comes first and a late OnDragStop finds nothing.
-- Cancelled (no change): a right-click (a press that wasn't down when the drag started), the slot's
-- slice changed (the cheap check; a changed selection is caught by the redraw, HeldSlot), or
-- anything that ends browse mode.
local function OnPointerUpdate()
  local drag = sliceDrag
  if not drag then
    StopSliceDrag()
    return
  end
  if not ButtonDown("LeftButton", true) then
    EndSliceDrag()
    return
  end
  local right = RightDown()
  local slices = drag.record.slices
  if not CanDrag() or (right and not drag.rightDown)
      or type(slices) ~= "table" or slices[drag.from] ~= drag.slice then
    StopSliceDrag()
    ns.RingEditor.Refresh()
    return
  end
  drag.rightDown = right
  FollowPointer()
end

--- The pointer icon: unnamed, on UIParent, above the editor's DIALOG strata, never takes the mouse.
local function Pointer()
  if pointer then return pointer end
  local parent = type(UIParent) == "table" and UIParent or nil
  pointer = CreateFrame("Frame", nil, parent)
  pointer:SetFrameStrata("TOOLTIP")
  pointer:SetSize(POINTER_SIZE, POINTER_SIZE)
  pointer:EnableMouse(false)
  pointer.icon = pointer:CreateTexture(nil, "ARTWORK")
  pointer.icon:SetAllPoints()
  pointer:SetScript("OnUpdate", OnPointerUpdate)
  pointer:Hide()
  return pointer
end

--- OnDragStart on slot `n`: starts a slice drag when drags may run, the game cursor is empty and
-- the slot holds a slice. Nothing goes on the game cursor.
function RingEditorDrag.StartSliceDrag(n)
  if sliceDrag or not CanDrag() or ReadCursor() ~= nil then return false end
  releasePending = false
  local rings = Internal.LiveRings()
  Internal.Sync(rings)
  local ring = Internal.SelectedRing(rings)
  local slices = ring and ring.record.slices
  local slice = type(slices) == "table" and type(n) == "number" and slices[n] or nil
  if type(slice) ~= "table" then return false end
  sliceDrag = { record = ring.record, key = ring.key, from = n, slice = slice, rightDown = RightDown() }
  local icon = Pointer()
  local info = ns.RingDisplay.EntryInfo(slice)
  icon.icon:SetTexture(info and info.icon or nil)
  FollowPointer()
  icon:Show()
  ns.RingEditor.Refresh()
  return true
end

--- The visible slot under the pointer, or nil.
local function SlotUnderPointer()
  for m, slot in ipairs(Internal.Slots()) do
    if slot:IsVisible() and slot:IsMouseOver() then return m end
  end
  return nil
end

--- Applies a valid slice drag of slot `from` of `ring` that ended where the pointer is now.
local function ApplySliceDrop(rings, ring, from)
  local to = SlotUnderPointer()
  if to then
    if to == from then return end
    if type(ring.record.slices[to]) == "table" then
      Internal.RunAction({ name = "swap", a = from, b = to }, rings)
    else
      Internal.RunAction({ name = "moveToEnd", from = from }, rings)
    end
    return
  end
  local frame = Internal.Frame()
  if frame and frame:IsMouseOver() then return end -- tabs, buttons, background: no change
  -- Outside the window (the footer hangs below it, so it counts as outside): remove, as X does,
  -- and show RemoveSlot's message: chat for the success, red for a refusal (spec 032).
  local ok, message = Internal.Rings().RemoveSlot(ring, from)
  if ok then Internal.Print(message) else Internal.ShowError(message) end
end

--- OnDragStop on the source slot: ends the slice drag by the rules in the header (swap, move to the
-- end, nothing, or remove). A drag already cancelled, or no longer valid (editor hidden, combat,
-- out of browse, the ring or the slot's slice changed), just stops.
function RingEditorDrag.EndSliceDrag()
  local drag = sliceDrag
  StopSliceDrag()
  if not drag and not releasePending then return false end
  -- A click on this release is swallowed, also after a cancel (right-click, controller press).
  releasePending, lastDragEnd = false, Now()
  if not drag then return false end
  if not CanDrag() then return false end
  local rings = Internal.LiveRings()
  Internal.Sync(rings)
  local ring = Internal.SelectedRing(rings)
  if DragStillOn(ring, drag) then ApplySliceDrop(rings, ring, drag.from) end
  ns.RingEditor.Refresh()
  return true
end
EndSliceDrag = RingEditorDrag.EndSliceDrag

--- The pointer icon frame (tests), or nil before the first slice drag.
function RingEditorDrag.Pointer() return pointer end

---------------------------------------------------------------------------
-- Ring tab drags (T4)
---------------------------------------------------------------------------
-- tabDrag = { index, macro, ended } after a tab drag put a ring's macro on the cursor: the tab, the
-- macro index, and GetTime() of the tab's OnDragStop (nil until then).
local tabDrag = nil

--- Creates or updates `ring`'s character macro as placing with Y does (Rings.EnsureMacro: its
-- refusal red, note in chat, as Place does) and puts it on the game cursor. Returns the macro index,
-- or nil when nothing went on the cursor. The editor's only cursor path (spec 018 Behavior 3.4).
local function PickUpRingMacro(ring)
  local index, message, note = Internal.Rings().EnsureMacro(ring)
  if not index then
    Internal.ShowError(message)
    Internal.Print(note)
    return nil
  end
  Internal.Print(note)
  if type(PickupMacro) ~= "function" then return nil end
  PickupMacro(index)
  return index
end

--- OnDragStart on ring tab `i`: when drags may run, no slice drag runs, the game cursor is empty and
-- `i` is a ring (never "New Ring"), puts that ring's macro on the cursor. The selected ring and the
-- focus don't change.
function RingEditorDrag.StartTabDrag(i)
  if sliceDrag or not CanDrag() or ReadCursor() ~= nil then return false end
  local rings = Internal.LiveRings()
  Internal.Sync(rings)
  if type(i) ~= "number" or i < 1 or i > #rings then return false end
  local index = PickUpRingMacro(rings[i])
  tabDrag = index and { index = i, macro = index } or nil
  ns.RingEditor.Refresh()
  return index ~= nil
end

--- OnDragStop on ring tab `i`: remembers when the tab drag's release happened (see OwnTabRelease).
function RingEditorDrag.EndTabDrag(i)
  if tabDrag and tabDrag.index == i and tabDrag.ended == nil then tabDrag.ended = Now() end
end

--- Whether a drop on tab `index` holding `cursorType, macro` is the release of that tab's own drag
-- (a click or OnReceiveDrag the client may send to the tab the drag started on): swallowed, so the
-- ring isn't selected and nothing is printed. Before the tab's OnDragStop, or in the same frame.
OwnTabRelease = function(index, cursorType, macro)
  local drag = tabDrag
  if not drag or cursorType ~= "macro" or macro ~= drag.macro or index ~= drag.index then return false end
  return drag.ended == nil or drag.ended == Now()
end
