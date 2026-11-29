# Tasks for 018: Mouse drag and drop in the ring editor
Spec: docs/specs/018-ring-editor-mouse-drag-and-drop.md

Four tasks. Order: T1 → T2 → T3 → T4. No parallel tasks: T2 to T4 all edit
`Couchcraft/RingEditorDrag.lua`, `Couchcraft/RingEditor.lua` and `tests/ring_editor_drag_spec.lua`.

- T1: Test stubs for the cursor, drag scripts and mouse-over, plus the new file `RingEditorDrag.lua`
  with the pure cursor → slice mapping. Sensitive: no.
- T2: Drops from the game into the editor (slots, slot area, ring tabs; drag-release and click).
  Sensitive: yes (reads and clears the game cursor that Blizzard's UI filled).
- T3: Slice drags inside the editor (swap, move to end, cancel, remove off the window; pointer icon;
  cancel on Escape, right-click, close, combat, controller press). Sensitive: yes (editor close and
  combat cancel path, `OnHide`, `RingEditor.Handle`).
- T4: Ring tab drag puts the ring's macro on the cursor (`PickupMacro`), static check update.
  Sensitive: yes (puts a macro on the game cursor for Blizzard's action bars to take).

Release: the patch bump (0.7.5 → 0.7.6, AC14) and the CHANGELOG entry are done by `/build-ticket`'s
release step after T4, as for specs 008 to 016. No task for them.

## Design decisions (approved by the user; see Questions 1 to 3)

- **New file `Couchcraft/RingEditorDrag.lua`**, TOC right after `RingEditorPlace.lua` (before
  `Settings.lua`), module `ns.RingEditorDrag`. RingEditor.lua has 39 top-level locals of headroom and
  the spec 017 guard needs 20 spare, so the drag code doesn't go there. RingEditor.lua only gets
  small call-outs through the private table (`ns.RingEditorInternal`); no new top-level locals in
  RingEditor.lua if it can be helped (record the headroom in each Record).
  - The new file uses the private table like the two picker files (read mutable values through
    `Internal.State()`, `Internal.Frame()`, etc. at call time, never copy them at load time). Update
    the private-table paragraph in RingEditor.lua's header (and the two picker headers if they list
    the users) to name `RingEditorDrag.lua`.
  - **No new `ns.RingEditor` fields and no new named frames**: the spec 017 snapshot tests in
    `tests/ring_editor_split_spec.lua` (frame names, `ns.RingEditor` keys) must pass unchanged. New
    texts and helpers live on `ns.RingEditorDrag` (e.g. `RingEditorDrag.CANT_HOLD_TEXT = "Rings can't
    hold that."`). The pointer icon and the slot-area drop frame are unnamed and are created on the
    editor's first open (from `CreateWindow`) or on first use, never at load.
  - Text bans that apply to the new file (existing static tests over every TOC file): no `Cancel(`
    or `:Click(` (tests/ah_buy_confirm_spec.lua:1093; so no `function CancelDrag(`, use e.g.
    `StopSliceDrag` / `ACTIONS["..."] =`), no `GamepadActionBarEditFrame`, `GamepadActionBarBindingUtil`,
    `GamepadMode` (not even in comments), no wheel/radial wording, no `PlaceAction`/`PickupAction`,
    no `CC Ring 1`/`CouchcraftRing1`, no collections writers (`PickupPet`, `PickupToyBoxItem`…).
- **Browse-mode gate** (spec Behavior intro, AC12): one helper in the drag file, e.g.
  `CanDrag()` = editor shown, not in combat, `state.mode == "browse"`, not renaming
  (`ns.RingEditor.IsRenaming()`). Picker, place, placeConfirm, confirm (Clear/Delete), move all have
  a non-browse mode. Every drop and drag start checks it; when false, return without touching the
  cursor or printing.
- **Edits reuse the editor's existing paths** (spec Data section; the spec's "SwapSlices /
  MoveSlice / RemoveSlice" are the `Rings` functions `SwapSlots`, `MoveSlot`, `RemoveSlot`):
  - add: `Rings.AddEntry(ring, kind, id)`; success → `ClearCursor()`, `Internal.ToBrowse()`-style
    redraw and `RingEditorState.FocusSlot(state, SliceCount(ring))` (as `ACTIONS.pickerAdd` does,
    no chat line on success); refusal → print its message, cursor untouched.
  - swap / move to end: run the editor's own `ACTIONS.swap` (`{ name = "swap", a, b }`) and
    `ACTIONS.moveToEnd` (`{ name = "moveToEnd", from }`) through `Internal.RunAction`, so the
    controller move's rules and focus are reused exactly.
  - remove: `Rings.RemoveSlot(ring, slot)` and print its message either way (success text is
    `Removed <name> from <display>.`, the existing wording the spec says to reuse).
- **Cursor mapping is pure**: `RingEditorDrag.SliceFromCursor(lookups, cursorType, a, b, c)` returns
  `kind, id` or nil. `lookups` supplies `hasToy(itemID)` and `petSpecies(petGUID)`; T2 passes
  wrappers around `PlayerHasToy` and `C_PetJournal.GetPetInfoByPetID` (read at call time, under
  `pcall`, secrets treated as unknown). A pet GUID with no speciesID maps to nil (→ "Rings can't hold
  that.").
- **Export findings** (checked while planning; the coder re-checks):
  `Blizzard_SharedXML/Mainline/SharedUIPanelTemplates.lua:1946-1964` (`SetIconFromMouse`) reads
  `GetCursorInfo()` as `"item", itemID`; `"spell"` with the spellID in the **4th** return (the 2nd
  is a slot number); `"mount", ID` passed straight to `C_MountJournal.GetMountInfoByID` (so the 2nd
  return is the mountID); `"battlepet", petGUID` passed to `C_PetJournal.GetPetInfoByPetID`.
  `Blizzard_ClickBindingUI.lua:426` agrees for spells. Still **unverified**: toys from the toy box
  (expected `"item"`), profession skills (expected `"spell"` + spellID). `IsMouseOver` is in
  `SimpleScriptRegionAPIDocumentation.lua`; `GetCursorPosition` and `IsMouseButtonDown` in
  `InputDocumentation.lua`. Use `frame:IsMouseOver()` for hit tests (no `GetMouseFocus`).
- **Ring tab drag and `PickupMacro`** (spec Behavior 3.4 overrides spec 016 step 2 for mouse drags):
  the one new `PickupMacro(` call lives in `RingEditorDrag.lua`, in one named function. The spec 016
  static test `tests/static_spec.lua:302-323` is updated to allow exactly one `PickupMacro(` there,
  inside that function, and keeps forbidding it in every other `RingEditor*` / `RingBar*` file
  outside `RingBarActions.Place` (see Question 2). The tab drag does **not** need
  `RingBarActions.Available()` (any action bar takes the drop; that check is for the gamepad bar
  picker).

## What's there already (0.7.5, specs 011 to 017)

- `RingEditor.lua`: `NewTab(i)` (~900) and `NewSlot(n)` (~928) build plain Buttons whose `OnClick`
  calls `OnMouseClick(area, index)` (~795), which in browse focuses and runs `Handle("A")` (an empty
  slot opens the Add picker, a tab selects). `DrawSlots` (~464) shows `slot.held` / icon alpha 0.5
  only for `state.mode == "move"`. `OnHide` (~1220) unbinds, closes rename, `ToBrowse()`. Combat:
  `PLAYER_REGEN_DISABLED` → `RingEditor.Close()`. Escape: the window is in `UISpecialFrames`, so
  Escape hides the whole editor. `ACTIONS.swap`, `ACTIONS.moveToEnd`, `ACTIONS.remove` (~660-689).
  Private table entries ~874-895.
- `RingEditorAddPicker.lua` `ACTIONS.pickerAdd` (~206): AddEntry → ToBrowse → FocusSlot(new count);
  refusal prints.
- `RingEditorPlace.lua` `Place(ring)` (~159): combat text, `Rings.EnsureMacro(ring)`, prints
  `message` and `note` on failure, `note` on success.
- `Rings.lua`: `AddEntry` (~1185, duplicate/full/invalid texts), `RemoveSlot` / `MoveSlot` /
  `SwapSlots` (~1222-1263), `EnsureMacro` (~996).
- Stubs (`tests/wow_stubs.lua`): `wow.cursor` is set only by `PickupMacro` (`{ kind = "macro",
  index, name }`) and by `PlaceAction`/`PickupAction`; `ClearCursor` clears it and logs to
  `wow.actionCalls`. There is **no** `GetCursorInfo`, `GetCursorPosition`, `IsMouseButtonDown`,
  `RegisterForDrag`, `IsMouseOver` or `GetEffectiveScale` stub. `PlayerHasToy`, `C_PetJournal`,
  `C_MountJournal` stubs exist (spec 015).
- `.luacheckrc` has `ClearCursor`, `PickupMacro`, `PlayerHasToy`, `C_PetJournal`, `UIParent`; not
  `GetCursorInfo`, `GetCursorPosition`, `IsMouseButtonDown`.
- Tests that pin layout: `tests/ring_editor_spec.lua:107-124` (TOC order, adjacency
  `RingEditorPlace.lua + 1 == Settings.lua`, namespace first line), `tests/static_spec.lua:77-85`
  (Ring file count 14), `tests/ring_editor_split_spec.lua` (frame names and `ns.RingEditor` keys),
  `tests/ring_editor_spec.lua:~2077` (spec 016 AC1 call log over an editor session: every
  `PickupMacro` is followed by `PlaceAction`; that session has no drags and must keep passing).

## T1: Add cursor and drag stubs and the pure cursor-to-slice mapping
- Depends on: none
- Files: tests/wow_stubs.lua (edit), tests/stubs_spec.lua (edit), Couchcraft/RingEditorDrag.lua (new),
  Couchcraft/Couchcraft.toc (edit: `RingEditorDrag.lua` right after `RingEditorPlace.lua`),
  tests/ring_editor_drag_spec.lua (new), tests/ring_editor_spec.lua (edit: TOC-order test only),
  tests/static_spec.lua (edit: Ring file count 14 → 15 and the list comment), .luacheckrc (edit)
- Do:
  1. **Stubs** (check every name and return order against the export first; cite the file in a
     comment):
     - `GetCursorInfo()`: returns what is on `wow.cursor`. Keep the existing macro shape working
       (`PickupMacro` → `"macro", index`; `PlaceAction`/`PickupAction` cursors as today). Add
       `wow.SetCursor(cursorType, ...)` to put anything on it with exact returns, e.g.
       `wow.SetCursor("item", 5512)`, `("spell", slotIndex, "spell", spellID)`, `("mount", mountID)`,
       `("battlepet", "BattlePet-0-A")`, `("macro", 3)`, `("money", 100)`. `ClearCursor` clears it
       (already logged). Existing stub tests and `wow.cursor` assertions must not change.
     - Frames: `RegisterForDrag(...)` (records buttons), `IsMouseOver()` (false unless set),
       `wow.SetMouseOver(...)` (the frames under the pointer; nothing when called with no args),
       `GetEffectiveScale()` (1 by default). Helpers that run scripts as the client does:
       `wow.DragStart(frame)` (runs `OnDragStart` only if the frame registered "LeftButton" for
       drag), `wow.DragStop(frame)`, `wow.ReceiveDrag(frame)`, `wow.MouseUp(frame, button)`.
       Document what the stub can't model (whether the client fires `OnClick` after a drag and
       `OnReceiveDrag` and `OnClick` on the same release).
     - Globals: `GetCursorPosition()` (settable, `wow.SetCursorPosition(x, y)`),
       `IsMouseButtonDown(button)` (settable). Reset by `wow.Reset()`.
  2. **`.luacheckrc`**: add `GetCursorInfo`, `GetCursorPosition`, `IsMouseButtonDown` with a comment
     naming the export source (only those the code will use; T3 may drop `IsMouseButtonDown` if it
     cancels right-click another way).
  3. **`Couchcraft/RingEditorDrag.lua`** (starts `local _, ns = ...`): `ns.RingEditorDrag`, header
     describing the spec 018 rules (browse only, out of combat, insecure frames only, no secure or
     action-button templates, slices never on the game cursor, the one `PickupMacro` path comes in
     T4, unverified cursor returns). For now only:
     - `RingEditorDrag.CANT_HOLD_TEXT = "Rings can't hold that."`
     - `RingEditorDrag.SliceFromCursor(lookups, cursorType, a, b, c)` (pure, no WoW API): `"item"`
       with a number id → `"toy", id` when `lookups.hasToy(id)` is true, else `"item", id`;
       `"spell"` → `"spell", c` (the 4th return of `GetCursorInfo`) when it's a number;
       `"mount"` → `"mount", a`; `"battlepet"` → `"pet", lookups.petSpecies(a)` when that is a
       number; anything else, a missing/non-number id or missing lookups → nil. Mapped kinds must be
       in `RingData.KINDS`.
  4. Update the TOC-order test (`RingEditorPlace.lua + 1 == RingEditorDrag.lua`,
     `RingEditorDrag.lua + 1 == Settings.lua`, namespace first line for the new file too) and the
     Ring file count.
- Acceptance:
  - AC2 (mapping part): spell → `spell`/spellID from the 4th return, owned toy → `toy`, other item
    → `item`, mount → `mount`/mountID, battle pet → `pet`/speciesID (unit tests; stub returns match
    the export findings above; toy and profession-spell returns noted as unverified in the test and
    the Record).
  - AC3 (mapping part): `macro`, `equipmentset`, `flyout`, `petaction`, `money`, `merchant`,
    `companion`, nil → nil.
  - AC13 (part): spec 017 snapshot tests and every other existing test pass with unchanged
    assertions (except the TOC-order test and the Ring count, see Question 1); the chunk guard
    passes for the new file; luacheck clean; busted with the export 0 failures, 0 pending.
- Tests: tests/stubs_spec.lua (each new stub: `GetCursorInfo` per type and after `PickupMacro`/
  `ClearCursor`, drag helpers only firing for registered buttons, `IsMouseOver`/`SetMouseOver`,
  cursor position, reset); tests/ring_editor_drag_spec.lua (`SliceFromCursor` table of cases incl.
  raising/nil lookups handled by the caller later, non-number ids).
- Sensitive: no (test stubs and a pure function; the new file calls no WoW API yet)
- Status: done
- Record:
  - Completed: 2026-11-28
  - Files: Couchcraft/RingEditorDrag.lua (new), tests/ring_editor_drag_spec.lua (new), Couchcraft/Couchcraft.toc (edit), tests/wow_stubs.lua (edit), tests/stubs_spec.lua (edit), tests/ring_editor_spec.lua (edit), tests/static_spec.lua (edit), .luacheckrc (edit)
  - Review rounds: 2 (round 1: should-fix, a stub spell cursor from PickupAction/PlaceAction gave the spellID in the 2nd return instead of the 4th; fixed, plus a DragStart comment nit; round 2: APPROVE)
  - Coder model: sonnet
  - Security: not required (Sensitive: no)
  - Tests: 9 stub tests and 8 SliceFromCursor mapping tests added; TOC-order test and Ring file count (14 → 15) updated as approved; luacheck clean, busted 1822 passing, 0 pending
  - Open nits: the spell-cursor stub test sets wow.cursor by hand instead of going through PickupAction; a DragStart comment sits above the doc line (cosmetic)
  - Carry to T2: guard errors from PlayerHasToy / C_PetJournal lookups in the caller (pcall), since SliceFromCursor only handles nil lookups
  - Unverified: toy box toys arriving as "item" and profession skills as "spell" (4th return), mount 2nd return = mountID; OnClick/OnReceiveDrag firing on one release (in-game test)

## T2: Drop items, spells, mounts, pets and toys onto the ring editor
- Depends on: T1
- Files: Couchcraft/RingEditorDrag.lua (edit), Couchcraft/RingEditor.lua (edit: small call-outs in
  `NewTab`/`NewSlot` or `CreateWindow`, `OnMouseClick`, private-table entries, header),
  tests/ring_editor_drag_spec.lua (edit)
- Do:
  1. `Drop(target)` in the drag file, target = a slot index, the slot area, or a tab index:
     - `CanDrag()` false → return (nothing printed, cursor untouched).
     - `GetCursorInfo()` (read at call time) empty → return false (not a drop; a plain click goes on
       as today).
     - Map with `SliceFromCursor` and real lookups (`PlayerHasToy`, `C_PetJournal.GetPetInfoByPetID`
       first return; both read at call time under `pcall`; secret or raise → unknown). No mapping →
       print `CANT_HOLD_TEXT`, no `ClearCursor`.
     - Slot or slot area → the selected ring; a ring tab `i` (only `i <= #rings`, never "Add ring")
       → select that ring first (state `selected`, the editor's selected record, focus on that tab)
       even if the add is then refused (spec edge case).
     - `Rings.AddEntry(ring, kind, id)`. OK → `ClearCursor()`, focus the new slice
       (`RingEditorState.FocusSlot`), redraw. Refused → print its message, no `ClearCursor`.
     - Return true when it was a drop (handled or refused), so the click path stops there.
  2. Wiring (all insecure Button/Frame scripts):
     - Slots and ring tabs: `OnReceiveDrag` → `Drop`. `OnMouseClick` in RingEditor.lua: in browse,
       if the drag file says the cursor holds something, run `Drop` for that slot/tab and return
       (never "select / open picker" with something on the cursor, spec edge case). "Add ring" with
       something on the cursor: ignored, cursor untouched (AC5). Keep the move-mode branch as is.
     - The slot area: one unnamed, mouse-enabled frame behind the 8 slots (frame level below them,
       covering the grid and the gaps around it, not the panel buttons), shown only while the slot
       grid is (hide it with `HideRightPanel` / show it in `DrawSlots`, or check mode), with
       `OnReceiveDrag` and `OnMouseUp` → `Drop("area")`. Created in `CreateWindow` (not at load).
     - Guard against a double drop on one release (if the client fires both `OnReceiveDrag` and
       `OnClick`/`OnMouseUp`): a refused add must print once. E.g. ignore a second drop with the same
       cursor contents within the same frame (`GetTime()` already whitelisted? check) or handle only
       one of the two scripts per target; document the choice; note it for the in-game test.
  3. Items uncached (`C_Item` nil): add by id; existing redraw events cover the name/icon (no new
     code, but a test).
  4. Header of the drag file: the drop rules; RingEditor.lua header: one line pointing to
     `RingEditorDrag.lua` and the private-table users list updated.
- Acceptance:
  - AC1: drop of `"item"` on a filled slot and on an empty slot of the selected ring adds at the end
    via `Rings.AddEntry`, `ClearCursor` called (`wow.actionCalls`), the filled slot keeps its slice,
    focus on the new slice.
  - AC2 (end-to-end part): spell, owned toy, mount, battle pet dropped on a slot each arrive as the
    right kind/id in `record.slices`.
  - AC3: `"macro"` on the cursor → `Rings can't hold that.` printed, no `ClearCursor`, cursor still
    holds it.
  - AC4: duplicate and full ring → `Rings.AddEntry`'s exact message, cursor left alone.
  - AC5: drop on another ring's tab adds to that ring's end and selects it; on a full ring / a
    duplicate the selection still moves and the message prints; "Add ring" ignores drops and clicks
    with a cursor.
  - AC6: a click with the cursor held (slot `OnClick`, slot area `OnMouseUp`, tab `OnClick`) does the
    same as `OnReceiveDrag`; a cursor-held click on an empty slot never opens the Add picker.
  - AC12 (drop part): drops ignored, nothing printed, cursor untouched in picker, place,
    placeConfirm, confirm (clear, delete), move and while renaming; and in combat.
  - AC13 (part): existing ring editor tests pass with unchanged assertions (plain clicks without a
    cursor behave as before); spec 017 snapshots unchanged; luacheck clean; busted with the export
    0 failures, 0 pending.
- Tests: tests/ring_editor_drag_spec.lua: the cases above, slot area drop, uncached item, a raising
  `PlayerHasToy` / missing `C_PetJournal`, double-script release prints once, editor hidden.
- Sensitive: yes (reads and clears the game cursor filled by Blizzard's bags, spellbook and
  collections; new mouse scripts on editor frames; must not change controller paths)
- Status: done
- Record:
  - Completed: 2026-11-28
  - Files: Couchcraft/RingEditorDrag.lua (edit), Couchcraft/RingEditor.lua (edit, call-outs only, no new top-level locals), Couchcraft/RingEditorAddPicker.lua (edit, comment), Couchcraft/RingEditorPlace.lua (edit, comment), tests/ring_editor_drag_spec.lua (edit)
  - Review rounds: 1 (APPROVE with two nits)
  - Coder model: opus (sensitive)
  - Security: PASS (no findings above low)
  - Tests: 34 drop tests added (AC1–AC6, AC12 drops, double-script release, toy/pet lookup errors); luacheck clean, busted 1856 passing, 0 pending
  - Open nits: the drop area sits at the window's own frame level (if drops in the gaps fail in game, raise it to window level + 1 and raise the slots above it); Internal.Sync runs before the "Add ring" range check in Drop (harmless); the security reviewer notes the 3rd GetCursorInfo return is passed through without the secret check (unused today)
  - Design notes: Drop(area, index) instead of Drop(target); a one-drop-per-release guard keyed on GetTime() + target
  - Carry to T3/T4: wrap GetCursorInfo's 3rd return in Known() if it is ever read; the test plan should drop a bag item in the gap between slots and just outside the grid edge
  - Unverified: whether one release fires both OnReceiveDrag and OnClick/OnMouseUp; GetTime constant within a frame on Forever; drop-area hit testing; toy/profession/mount cursor returns

## T3: Rearrange and remove slices by dragging them
- Depends on: T2
- Files: Couchcraft/RingEditorDrag.lua (edit), Couchcraft/RingEditor.lua (edit: call-outs in
  `DrawSlots` (held look), `RingEditor.Handle` (cancel first), `OnHide` (cancel), slot wiring),
  tests/ring_editor_drag_spec.lua (edit), .luacheckrc (edit, only if T1's entry needs changing)
- Do:
  1. Slots `RegisterForDrag("LeftButton")`. `OnDragStart` on slot `n`: only when `CanDrag()`, the
     cursor is empty, and slot `n` holds a slice. Remember the ring (record + key, like
     `modeRecord`/`modeKey`), the source slot and the slice. Nothing goes on the game cursor: no
     `Pickup*`, no `ClearCursor`.
  2. Pointer icon: one unnamed frame (parent `UIParent`, high strata, mouse-disabled) with the
     slice's icon (`ns.RingDisplay.EntryInfo(slice).icon`), following the pointer in `OnUpdate` via
     `GetCursorPosition()` / `UIParent:GetEffectiveScale()`. Shown only during a slice drag.
     The source slot draws as held (same `slot.held` + icon alpha as the controller move:
     `DrawSlots` asks the drag file for the held slot). The state stays `"browse"`
     (`RingEditorState` unchanged).
  3. `OnDragStop` (on the source slot) → `EndSliceDrag()`: if the drag is no longer valid (cancelled,
     editor hidden, combat, the ring's record/key changed or the source slice changed) → just stop.
     Else hit test with `IsMouseOver()` on visible slots and the window:
     - another slot `m` holding a slice → `ACTIONS.swap { a = n, b = m }`;
     - an empty slot → `ACTIONS.moveToEnd { from = n }`;
     - its own slot → nothing;
     - inside the editor window (frame `IsMouseOver`), not on a slot → nothing;
     - outside the window → `Rings.RemoveSlot(ring, n)` and print its message.
     Then hide the icon, clear the drag, redraw.
  4. Cancel (no change, icon hidden, held look gone): right-click during the drag (e.g. the icon's
     `OnUpdate` sees `IsMouseButtonDown("RightButton")`; unverified in game, note it), editor
     `OnHide` (covers the close button, Escape via `UISpecialFrames`, `PLAYER_REGEN_DISABLED` and
     loading screens), and any controller press: `RingEditor.Handle` cancels a slice drag first,
     then handles the key as today. A drag stopped after a cancel does nothing. Don't add keyboard
     capture (`EnableKeyboard`/`SetPropagateKeyboardInput`) for Escape (see Question 3).
  5. Footer region: the controller footer hangs below the window; it counts as outside (document).
- Acceptance:
  - AC7: drag onto a filled slot swaps (slices and focus as the controller move); onto an empty slot
    moves to the end (slots stay packed); onto its own slot, a tab, a panel button or the background
    changes nothing (record unchanged, no message).
  - AC8: drag ending outside the window removes the slice, later slices shift down, prints
    `Removed <name> from Ring <ID>.` (RemoveSlot's text).
  - AC9: right-click, editor close (close button, Escape path = `Hide`), `PLAYER_REGEN_DISABLED`
    and a controller key press during a drag cancel it with no change and the pointer icon hidden;
    a later `OnDragStop` does nothing.
  - AC10: no slice drag calls `PickupMacro`, `PickupAction`, `PlaceAction`, `ClearCursor` or changes
    `wow.cursor` (call log empty for the whole drag).
  - AC12 (drag part): drag starts ignored outside browse (picker, place, placeConfirm, confirm,
    move, renaming) and in combat; empty slots start nothing; a drag doesn't start with something
    on the cursor.
  - AC13 (part): existing tests unchanged and passing (controller move, X remove, held look in move
    mode); snapshots unchanged; luacheck clean; busted with the export 0 failures, 0 pending.
- Tests: tests/ring_editor_drag_spec.lua: each drop target, held look and icon shown/hidden and
  following `SetCursorPosition`, each cancel path, ring changed by a slash edit mid-drag (stop, no
  edit), slice dragged in a 1-slice ring off the window, call log empty.
- Sensitive: yes (editor close and combat cancel path through `OnHide` and `RingEditor.Handle`;
  keep `Unbind`/`OnHide` order; no secure frames, no Blizzard frames)
- Status: done
- Record:
  - Completed: 2026-11-28
  - Files: Couchcraft/RingEditorDrag.lua (edit), Couchcraft/RingEditor.lua (edit, call-outs only: slot drag scripts, held look in DrawSlots, StopSliceDrag first in Handle and OnHide, Internal.Slots; no new top-level locals), tests/ring_editor_drag_spec.lua (edit)
  - Review rounds: 3 (round 1: should-fix, a dead or orphaned drag kept its pointer icon and blocked new drags until OnDragStop; fixed with a left-up check, per-frame and redraw validity checks, IsVisible in SlotUnderPointer and a releasePending click swallow. Round 2: should-fix, left-up cancelled the drag, which would lose the edit if OnUpdate ran before OnDragStop; fixed by finishing through EndSliceDrag. Round 3: APPROVE)
  - Coder model: opus (sensitive); round 3: opus (fable unavailable)
  - Security: PASS (rounds 1 and 2; two lows fixed: the click after a cancelled drag is swallowed; StopSliceDrag in OnHide can't raise)
  - Tests: 33 slice-drag tests (AC7–AC10, AC12 drag starts, cancel paths, left-up without OnDragStop, stale drags); luacheck clean, busted 1889 passing, 0 pending
  - Open nits: the pointer icon uses TOOLTIP strata (the task said high; HIGH draws below the editor's DIALOG strata); releasePending can stay set if a cancelled drag never gets OnDragStop (worst case: one swallowed empty-cursor click later)
  - Carry to T4 / test plan: release a slice on its own slot (expect browse, no change); check right-click cancel through IsMouseButtonDown; check IsMouseButtonDown("LeftButton") stays true for the whole drag; check the icon draws above the editor and bags
  - Unverified: the order of OnClick, OnDragStop and the icon's OnUpdate on release; OnDragStop when releasing over the world or other windows; IsMouseOver hit testing at the real UI scale

## T4: Drag a ring tab onto an action bar
- Depends on: T3
- Files: Couchcraft/RingEditorDrag.lua (edit), Couchcraft/RingEditor.lua (edit: tab drag wiring if
  not done in the drag file), tests/ring_editor_drag_spec.lua (edit), tests/static_spec.lua (edit:
  the spec 016 PickupMacro check, see Question 2)
- Do:
  1. Ring tabs `RegisterForDrag("LeftButton")`; `OnDragStart` on tab `i`: only when `CanDrag()`,
     the cursor is empty, and `i <= #rings` (never "Add ring"). Does not change `state.selected`,
     the selected record or the focus.
  2. One named function, e.g. `local function PickUpRingMacro(ring)`: `Rings.EnsureMacro(ring)`;
     no index → print its `message` and `note`, no `PickupMacro`; index → print `note` if any (as
     `RingEditorPlace.Place` does), then `PickupMacro(index)`. No other chat line. This is the only
     `PickupMacro` in the file; `PickupMacro` read at call time (missing → print
     `Rings.NO_MACROS_TEXT`-style refusal through EnsureMacro's own check is enough; don't raise).
  3. Static check (`tests/static_spec.lua:302-323`): allow `PickupMacro(` exactly once in
     `RingEditorDrag.lua`, inside `PickUpRingMacro`; everything else unchanged (RingBarActions only
     inside `Place`, Rings.lua only inside `Macro()`, every other file none). Update the test's name
     and comment to cite spec 018 Behavior 3.4.
  4. Header: the rule that this is the editor's only cursor path, mouse drags only, Blizzard's own
     bar handles the drop, no Blizzard frame is called or named; `/cc ring macro`, Y and the Place
     button are unchanged.
- Acceptance:
  - AC11: tab drag creates/updates the macro (stub macro list) and calls `PickupMacro` with its
    index (`wow.cursor` holds the macro, `GetCursorInfo()` = `"macro", index`); character macros full
    → `CHAR_MACROS_FULL_TEXT` printed, no `PickupMacro`; the selected ring and focus don't change.
  - AC12 (tab part): tab drag ignored outside browse and in combat; "Add ring" never starts one.
  - AC13 (part): spec 016 AC1 editor-session call-log test still passes unchanged; Y / Place still
    open the slot picker; `/cc ring macro` tests unchanged; static checks pass; snapshots
    unchanged; luacheck clean; busted with the export 0 failures, 0 pending.
  - For the test plan (AC15, manual): drag a bag item, a spellbook spell, a profession skill, a
    mount, a pet and a toy onto the editor (each added at the end); one onto another ring's tab;
    swap/move by dragging; drag one off the window; drag a ring tab onto a standard and a gamepad
    action bar slot and use it; a refused drop prints once; Escape/right-click mid-drag; then
    Escape, bags, spellbook: no Lua errors, no "Interface action failed" / ADDON_ACTION_BLOCKED.
    Record which `GetCursorInfo` returns toys and profession skills gave (`/dump GetCursorInfo()`
    with each on the cursor).
- Tests: tests/ring_editor_drag_spec.lua: tab drag success, macro reused on a second drag, full
  macro slots, combat, non-browse modes, "Add ring", selection unchanged; static test update.
- Sensitive: yes (puts the ring's macro on the game cursor for Blizzard's action bars; re-opens a
  cursor path the spec 016 static rule closed)
- Status: done
- Record:
  - Completed: 2026-11-28
  - Files: Couchcraft/RingEditorDrag.lua (edit), Couchcraft/RingEditor.lua (edit, tab drag scripts in NewTab; no new top-level locals), Couchcraft/RingEditorPlace.lua (edit, comment), Couchcraft/RingBarActions.lua (edit, comment), tests/static_spec.lua (edit, the spec 016 PickupMacro check now allows exactly one call inside PickUpRingMacro, as the user approved), tests/ring_editor_drag_spec.lua (edit)
  - Review rounds: 1 (APPROVE with three nits)
  - Coder model: opus (sensitive)
  - Security: PASS (one low: the static check is text-based; aliases and other Pickup* writers aren't covered, guarding only against our own future edits)
  - Tests: 19 tab-drag tests (AC11, AC12 tab part, release guard, plain click and Y unchanged); luacheck clean, busted 1908 passing, 0 pending
  - Open nits: tabDrag is never cleared, so a lost OnDragStop keeps the own-tab swallow across editor reopens (clear it in StopSliceDrag and when the cursor no longer holds the macro); the tabDrag field `index` holds the tab number (rename to `tab`); the type(PickupMacro) check in PickUpRingMacro can't be true (EnsureMacro already requires the API); the security low above
  - Design notes: added a release guard (OwnTabRelease) that swallows a click or OnReceiveDrag on the source tab while the cursor holds that ring's macro, so a release on the tab doesn't select the ring or print "can't hold"
  - Unverified: OnReceiveDrag/OnClick/OnDragStop order on the source tab; OnDragStop arriving when releasing over a Blizzard action bar; dropping onto standard and gamepad bar slots without taint

## Acceptance criteria map
- AC1: T2 · AC2: T1 (mapping), T2 (end to end) · AC3: T1 (mapping), T2 (message, cursor) · AC4: T2 ·
  AC5: T2 · AC6: T2 · AC7: T3 · AC8: T3 · AC9: T3 · AC10: T3 · AC11: T4 · AC12: T2 (drops), T3
  (slice drags), T4 (tab drags) · AC13: every task (lint, busted 0 pending, existing assertions) ·
  AC14: `/build-ticket` release step (0.7.6 + CHANGELOG) · AC15 (manual): test-plan notes in T4
  (addon-tester).

## Gaps
None. Every acceptance criterion maps to a task (AC14 to the release step, as in specs 008 to 016).

## Questions for the user (all answered 2026-11-28: yes to 1, yes to 2, yes to 3; see spec "Decisions")
1. **New file vs AC13's "without changes to their assertions".** The plan puts the drag code in a
   new `RingEditorDrag.lua` (RingEditor.lua has only 39 locals of headroom; the spec 017 guard needs
   20). That changes two existing assertions: the TOC-order test in `tests/ring_editor_spec.lua:119-120`
   (`RingEditorPlace.lua + 1 == Settings.lua` becomes `... + 1 == RingEditorDrag.lua`, then
   `RingEditorDrag.lua + 1 == Settings.lua`) and the Ring file count in `tests/static_spec.lua:84`
   (14 → 15). Spec 017 got the same answer ("yes, update the count"). OK to treat these two as
   allowed changes under AC13?
2. **The spec 016 `PickupMacro` static check.** `tests/static_spec.lua:302-323` forbids `PickupMacro`
   in every editor file. Spec 018 Behavior 3.4 brings the cursor path back for ring tab drags, so
   the check must allow exactly one `PickupMacro(` in `RingEditorDrag.lua`'s tab-drag function
   (everything else stays forbidden). OK to change that assertion?
3. **Escape during a slice drag.** Escape today hides the whole editor (it's in `UISpecialFrames`).
   The plan keeps that: Escape mid-drag closes the editor, which cancels the drag with no change
   (meets AC9). Making Escape cancel only the drag and keep the editor open would need keyboard
   capture on the editor, which the plan avoids. Is closing the editor acceptable?
