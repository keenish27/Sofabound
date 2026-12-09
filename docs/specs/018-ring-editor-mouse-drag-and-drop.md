# 018: Mouse drag and drop in the ring editor

Status: Built
Client: WoW Forever, Interface 16001
Version bump: patch (0.7.5 → 0.7.6) (user decision)

## Goal
Mouse players can build and arrange rings the way they arrange Blizzard's action bars: drag
items, spells, mounts, pets and toys into the ring editor, drag slices around to rearrange or
off the editor to remove them, and drag a ring from the ring list onto an action bar.

## User stories
- As a mouse player, I drag a potion from my bags (or a spell from my spellbook, a mount, pet or
  toy from my collections) onto the ring editor, and it's added to the ring.
- As a mouse player, I drop something onto a ring's tab in the list to add it to that ring
  without selecting it first.
- As a mouse player, I drag a slice onto another slot to swap or move it, the same way the
  controller's A-move works.
- As a mouse player, I drag a slice off the editor window to remove it from the ring.
- As a mouse player, I drag a ring from the ring list onto any action bar slot to place its macro.
- As a controller player, nothing changes.

## Behavior

All drag and drop works only while the editor is in **browse** mode (no Add picker, place
picker, confirm panel, controller move or rename in progress). In any other mode, drops and drag
starts are ignored and the cursor is left as it was. The editor is never open in combat
(spec 011), so none of this runs in combat.

### 1. Drag in from the game (cursor → ring)
1. The player picks something up with Blizzard's UI (bag item, spellbook spell or profession
   skill, mount / pet / toy from the collections journal) and releases or clicks it onto the
   editor. Both a drag-release (`OnReceiveDrag`) and a click while holding it (`OnMouseUp` /
   `OnClick` with something on the cursor) count as a drop, like Blizzard's action buttons.
2. **Drop targets** for things from the game:
   - any of the selected ring's 8 slots, filled or empty, or the slot area around them:
     **always added at the end** (the next free slot); a filled slot is never replaced
     (user decision);
   - a **ring tab** in the left list: added at the end of **that** ring, and that ring becomes
     the selected ring (user decision). "Add ring" is not a drop target.
3. Cursor contents are mapped to a slice kind (RingData.KINDS):
   | Cursor | Slice |
   |---|---|
   | item (`"item"`, itemID) that is a toy the player owns (`PlayerHasToy`) | `toy`, itemID |
   | other item | `item`, itemID |
   | spell (`"spell"`, spellID from the 4th return) | `spell`, spellID |
   | mount | `mount`, mountID |
   | battle pet (`"battlepet"`, petGUID) | `pet`, the pet's speciesID |
   Anything else (macro, equipment set, flyout, pet action, money, merchant item, companion…):
   not added; print `Rings can't hold that.` and leave it on the cursor.
4. Adding goes through the same path as the Add picker (`Rings.AddEntry`), so its rules and
   messages apply unchanged: duplicates aren't added, a ring with 8 slices is full, invalid ids
   are refused. On refusal, print its message and leave the thing on the cursor.
5. On success: `ClearCursor()`, the editor redraws, the ring's macro icon follows spec 009, and
   focus moves to the new slice (as after an Add picker add).
6. Items are accepted only if they have a use, by the Add picker's "usable items" rule (spec 016's
   Items tab, spec 031 rule 3): an item is refused when it isn't a toy and `C_Item.GetItemSpell(id)`
   returns no spell. Keys (item class Key, `Enum.ItemClass.Key` = 13 from `C_Item.GetItemInfoInstant`)
   are refused too, even though the client gives them a hidden "Opening" spell (032 F2 check C1); the Add
   picker leaves them out the same way. The refusal is the same as for any other thing a ring can't hold: red
   `Rings can't hold that.` (spec 032), nothing in chat, and the item stays on the cursor. Owned toys
   are always accepted. `/sofa ring add <item>` refuses the same items (in chat, as slash command output
   does). An item whose data isn't loaded yet is checked as soon as it loads: `/sofa ring add` requests
   it and adds or refuses once it arrives, so the player doesn't retype; if it still hasn't loaded after
   about 10 seconds, it's added as before. (An item on the cursor from the bags is already loaded, 032 F1
   probe P1; a dropped item or an Add picker row with no name yet is accepted as before.) Slices already
   in a ring are left as they are. (Changed 2026-12-09 by 032 F1; before, any item was accepted and was
   meant to be shown greyed when it had no use. Keys added 2026-12-09 by 032 F2.)

### 2. Rearrange slices (slice → slot)
1. Left-drag a filled slot of the selected ring to start a **slice drag**. Empty slots don't
   start a drag.
2. While dragging, the slice's icon follows the mouse pointer and the source slot is drawn as
   held (same look as the controller's move). The slice is **not** put on the game cursor, so it
   can't be dropped onto an action bar or into bags.
3. Where the drag ends:
   - **on another slot**: same rule as the controller move (spec 011, user decision): a filled
     slot swaps the two; an empty slot moves the slice to the end (slots stay packed 1..N);
   - **on its own slot**: nothing changes;
   - **inside the editor window but not on a slot** (tabs, buttons, background): cancelled,
     nothing changes;
   - **outside the editor window**: the slice is **removed** from the ring (user decision),
     same as X on it (later slices shift down), and print `Removed <name> from Ring <ID>.`
     (or the existing remove message if one exists; reuse it, don't add a second wording).
4. Escape, a right-click, the editor closing, or entering combat during a slice drag cancels it;
   nothing is saved half-done.

### 3. Ring to action bar (ring tab → cursor)
1. Left-drag a ring's tab in the list (not "Add ring").
2. Couchcraft creates or updates that ring's character macro exactly as **Place on action bar**
   does (spec 016 step 1, spec 009 icon rules and "slots full" message). If the macro can't be
   made, print the same message and put nothing on the cursor.
3. Then `PickupMacro(<ring macro index>)` puts the macro on the game cursor. The player drops it
   on any action bar slot (Blizzard handles the drop). No chat message.
4. This brings back spec 011's cursor path **for mouse drags only** (user decision, overriding
   spec 016 step 2 for this case). Clicking a tab still selects it; Y and the **Place on action
   bar** button still open spec 016's slot picker. `/cc ring macro` is unchanged.
5. Dragging a ring tab doesn't change the selected ring.

### 4. Back from the pickers (amendment, 2026-11-28)
Found in the first in-game run: with a mouse there is no way back out of the Add slice picker or
the "Place on action bar" slot picker. Neither has a clickable Back, and Escape closes the whole
editor, so a mouse player has to press B on a controller.
1. While the **Add slice picker** or the **slot picker** is open, the editor shows a red
   Blizzard-style **Back** button (the same button template and fonts as Clear / Delete / Rename /
   Place). Use Blizzard's own "Back" string if the client has one; otherwise the text `Back`.
   Following Blizzard's layout, it sits **bottom-left** of the right panel, below the picker. To
   make room, the editor window grows by about one button row while either picker is open, and
   goes back to its normal height when the picker closes (user decision).
2. Clicking it does exactly what B does in that picker: close it and go back to the editor with
   the focus where it was before the picker opened. Nothing else changes.
3. It is hidden in every other mode. In the slot picker's replace confirm the confirm panel's own
   Cancel button is used (B there means Cancel), so Back is hidden or does nothing while that
   confirm is up.
4. Escape is unchanged: it still closes the whole editor.
5. Mouse only. The controller keeps using B, and the footer prompts don't change.

### Mouse vs controller
Controller input is unchanged. A mouse drag in progress doesn't block the controller, but any
controller press during a slice drag cancels the drag first. Clicks that aren't drags behave as
today.

## Data & SavedVariables
No new saved data. Adds, swaps, moves and removes edit the ring's `slices` list through the
existing `RingData` / `Rings` functions (`AddEntry`, `SwapSlices`, `MoveSlice`, `RemoveSlice`),
so the saved format and validation are unchanged.

## Events / APIs involved
- Frame scripts: `RegisterForDrag("LeftButton")`, `OnDragStart`, `OnDragStop`, `OnReceiveDrag`,
  `OnMouseUp` on slot buttons, ring tabs and the slot area.
- Cursor: `GetCursorInfo`, `ClearCursor`, `PickupMacro`.
- Toy / pet / mount lookup: `PlayerHasToy` (or `C_ToyBox`), `C_PetJournal.GetPetInfoByPetID`
  (speciesID from petGUID), mount id from the cursor.
- Hit test at drag end: whether the pointer is over a slot / the editor (`MouseIsOver`, or
  `GetMouseFoci`). `GetMouseFocus` is reported removed on modern clients; don't use it.
- New globals go into `.luacheckrc` deliberately.

**Unverified on Forever (check in game, note in the task):**
- The exact `GetCursorInfo` returns for a **mount** (which return is the mountID vs a journal
  index) and a **battle pet** (`"battlepet"`, petGUID) — the API docs in the Blizzard export
  don't list `GetCursorInfo`'s returns. The Forever collections journal does call
  `C_MountJournal.Pickup` and `C_PetJournal.PickupPet`, so they can be picked up.
- Whether a toy from the toy box arrives as `"item"` (expected) or its own type.
- Whether profession skills from the spellbook arrive as `"spell"` with a spellID.
Unit-test stubs must follow whatever the coder can confirm from the Blizzard export; where it
can't be confirmed, say so in the task and test-plan.

## Combat & taint considerations
- The editor closes on entering combat (spec 011); a slice drag in progress is cancelled with it.
- No secure frames, templates or bindings are added. `PickupMacro`, `GetCursorInfo` and
  `ClearCursor` are not protected.
- Never call, hook or name Blizzard's gamepad action bar edit frame, and don't touch Blizzard's
  controller state (CLAUDE.md). The ring tab drag uses only `PickupMacro`; Blizzard's own bar
  handles the drop.
- In-game signal: no "Interface action failed", ADDON_ACTION_BLOCKED or Lua errors after drags.

## Addon communication
None.

## Edge cases
- Something on the cursor while the player clicks a slot without dragging: treated as a drop
  (§1), never as "select/open picker".
- Dropping onto a full ring (8 slices): `Rings.AddEntry`'s full message, item stays on cursor.
- Dropping a duplicate: `Rings.AddEntry`'s message, item stays on cursor.
- Dropping onto a ring tab that is full or already has it: same messages; the selection still
  moves to that ring so the player sees why.
- A slice dragged onto an action bar: that's outside the editor, so it's **removed** from the
  ring, not placed (by design; the slice is never on the game cursor).
- Ring tab dragged when no macro slots are free: spec 009's message, nothing on the cursor.
- Item data not cached yet (`C_Item` returns nil): add by id anyway; the editor redraws when the
  data arrives (existing behavior for slices).
- Editor closed (Escape, close button, combat) while a slice drag is in progress: drag cancelled,
  pointer icon hidden.
- `/reload` mid-drag: nothing half-saved (every change is one atomic `RingData` call).

## Out of scope
- Dragging a single slice onto an action bar (user decision: ring drag only).
- Dropping onto "Add ring" to create a ring.
- Dragging rings to reorder the ring list.
- Macros, equipment sets and flyouts as slice kinds.
- Drag and drop on the ring itself (the radial menu shown in play).
- Controller changes.

## Acceptance criteria
- [ ] AC1: In browse mode, dropping a cursor item (`"item"`) onto any slot of the selected ring,
      filled or empty, adds it at the end via `Rings.AddEntry` and clears the cursor; a filled
      slot keeps its slice (unit test).
- [ ] AC2: Cursor mapping: a spell maps to `spell` with the spellID, an owned toy item to `toy`,
      a mount to `mount`, a battle pet to `pet` with its speciesID (unit tests with stubs matching
      what the export confirms; unconfirmed returns noted).
- [ ] AC3: An unsupported cursor type (e.g. `"macro"`) isn't added, prints `Rings can't hold
      that.`, and `ClearCursor` isn't called (unit test).
- [ ] AC4: A refused add (duplicate, ring full) prints `Rings.AddEntry`'s message and leaves the
      cursor alone (unit test).
- [ ] AC5: Dropping onto a ring tab adds to that ring's end and selects it; "Add ring" ignores
      drops (unit test).
- [ ] AC6: Dropping something with a click (cursor held, `OnMouseUp`/`OnClick`) works the same
      as a drag-release (unit test).
- [ ] AC7: Slice drag onto a filled slot swaps; onto an empty slot moves to the end; onto its
      own slot or a non-slot part of the editor changes nothing (unit tests).
- [ ] AC8: Slice drag ending outside the editor removes the slice (later slices shift down) and
      prints the remove message (unit test).
- [ ] AC9: Escape, right-click, editor close and combat cancel a slice drag with no change, and
      the pointer icon is hidden (unit test).
- [ ] AC10: No slice drag puts anything on the game cursor (unit test: no `Pickup*` call).
- [ ] AC11: Dragging a ring tab creates/updates its macro by the Place on action bar rules and
      calls `PickupMacro` with its index; if the macro can't be made, prints the message and
      doesn't call `PickupMacro`; the selected ring doesn't change (unit test).
- [ ] AC12: Drops and drag starts are ignored outside browse mode (picker, place, confirm, move,
      clear, renaming) (unit test).
- [ ] AC13: Controller behavior unchanged: all existing ring editor tests pass without changes to
      their assertions; luacheck clean; busted with the Blizzard export reports 0 failures and
      0 pending.
- [ ] AC14: TOC `## Version:` is 0.7.6 and `CHANGELOG.md` has a 0.7.6 entry.
- [ ] AC15 (in game, manual): drag a bag item, a spellbook spell, a profession skill, a mount, a
      pet and a toy onto the editor; each is added at the end. Drag one onto another ring's tab.
      Swap and move slices by dragging; drag one off the window to remove it. Drag a ring tab
      onto an action bar slot and use it. No Lua errors, no "Interface action failed" /
      ADDON_ACTION_BLOCKED, and Escape afterwards works normally.

- [ ] AC16: While the Add slice picker or the slot picker is open, a red Back button shows. A
      click does what B does there (picker closed, focus back where it was before). It's hidden
      in browse mode, confirms, controller move and rename. Escape still closes the editor, and
      controller B and the footer prompts are unchanged (unit test).
- [ ] AC17 (in game, manual): open each picker with the mouse and click Back: you're back at the
      ring list, nothing changed. No Lua errors or taint messages.

## Open questions
- None for the user. The unverified cursor returns (mount, battle pet, toy, profession spells)
  are for the coder to confirm from the export where possible and for the in-game test.

## Decisions (from task planning, 2026-11-28, user)
- New file `RingEditorDrag.lua` is fine. Updating two existing assertions is an allowed exception
  to AC13: the TOC-order test (`tests/ring_editor_spec.lua`) and the Ring file count in
  `tests/static_spec.lua` (14 → 15).
- The spec 016 `PickupMacro` static check may allow exactly one `PickupMacro(` call, inside one
  named function in `RingEditorDrag.lua` (the ring tab drag). It stays forbidden everywhere else.
- Escape during a slice drag closes the editor as it does today. Closing cancels the drag with
  no change, which meets AC9. No keyboard capture during drags.
- (In-game run 1, user, 2026-11-28) Mouse players need a way back out of the pickers: a red Back
  button in **both** the Add slice picker and the slot picker. Escape keeps closing the editor.
  It's added to this spec (Behavior 4, AC16, AC17) and ships in 0.7.6.
- (T5 review, 2026-11-28) A third allowed exception to AC13: the window anchor assertion in
  `tests/ring_editor_spec.lua` changes from CENTER to `TOP, UIParent, CENTER, 0, 176`. The window
  sits in the same place in browse; it now grows downward from a fixed top edge while a picker is
  open.
