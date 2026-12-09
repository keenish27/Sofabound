# Tasks for 032: Ring editor refusals as Blizzard's red error text
Spec: docs/specs/032-ring-editor-red-refusals.md

| Task | Title | Depends on | Sensitive | UI | Status |
|---|---|---|---|---|---|
| T1 | Route ShowError through AddExternalErrorMessage and turn the editor's own and the Options button's refusals red | none | yes | no | done |
| T2 | Turn the drag, drop and Place on action bar refusals red, pin the remaining chat lines, and add the 0.9.4 notes | T1 | no | no | todo |

T1 changes `RingBarActions.ShowError` (the only code that writes to `UIErrorsFrame`), adds
`Internal.ShowError` for the editor files, moves the refusals in `RingEditor.lua`,
`RingEditorAddPicker.lua` and `RingEditorStyle.lua`, and moves the Options "Edit rings" button's
refusals (`Settings.lua`, with a new `RingEditor.Refusal()`). T2 moves the rest (`RingEditorDrag.lua`,
`RingEditorPlace.lua`), then adds the static list of every chat line left in the editor files (AC8),
and the README and CHANGELOG lines. Each task leaves the addon loadable. The TOC isn't touched: no new
files, and it's already 0.9.4.

T1 is `Sensitive: yes`: it calls a method on a shared Blizzard frame that the addon hasn't called before
(`UIErrorsFrame:AddExternalErrorMessage`), and it changes the "Edit rings" button handler, which Blizzard's
Options window calls, also in combat. T2 is `Sensitive: no`: it only changes which function shows each
message. It doesn't change any cursor, macro or action bar call, and it doesn't touch secure frames,
bindings or Blizzard frames. Both tasks are `UI: no`: the spec says `Major UI change: no` and has no Design.

## Shared decisions
These are design choices within the spec, which always comes first. Names are fixed unless a task
says otherwise.

### ShowError (T1)
- `RingBarActions.ShowError(text)`, in this order (spec Behavior 1):
  1. A non-string `text` does nothing.
  2. `UIErrorsFrame` is a table and `UIErrorsFrame.AddExternalErrorMessage` is a function:
     `pcall(function() frame:AddExternalErrorMessage(text) end)`. If that works, stop.
  3. `UIErrorsFrame.AddMessage` is a function and `RED_FONT_COLOR.GetRGB` is a function: today's
     `AddMessage(text, RED_FONT_COLOR:GetRGB())` under `pcall`. If that works, stop.
  4. `ns.Print(text)`.
- Nothing else touches `UIErrorsFrame`: no hooks, no field writes, no `SetMessagesSuppressed`,
  `TryFlashingExistingMessage` or `CheckAddMessage`. Only `RingBarActions.lua` names `UIErrorsFrame`.
- `UIErrorsFrame` and `RED_FONT_COLOR` are already in `.luacheckrc`. A method call needs no new
  whitelist entry. Check that.

### Internal.ShowError (T1, used by T2)
- `RingEditor.lua` adds `local function ShowError(message)` next to `Print`. It looks up
  `ns.RingBarActions` **at call time** (`RingBarActions.lua` loads before `RingEditor.lua`, but read it at
  call time like the other modules) and calls `ns.RingBarActions.ShowError(message)`. If the module or
  the function is missing, it falls back to `Print(message)`. A nil message does nothing, as with `Print`.
- It's exported as `Internal.ShowError`, next to `Internal.Print`. The editor files call
  `Internal.ShowError` for refusals and `Internal.Print` for successes and notes. The two existing direct
  `ns.RingBarActions.ShowError(text)` calls in `RingEditorPlace.lua` may stay as they are, or switch to
  `Internal.ShowError` in T2. Either is fine, but the AC8 list must match what's there.

### Which message goes where
The spec's Behavior 2 and 3 decide. In short, for every editor call site:
- A `false` from a `Rings.*` function: its message goes to `ShowError`.
- A `true`: any message stays in chat (`Print`). `Delete` and the drag-out `RemoveSlot` print the
  message either way today. They now branch on `ok`.
- `EnsureMacro` refusal: `ShowError(message)` first, then `Print(note)`. On success: `Print(note)`, as today.
- The rename box's refusal stays in the confirm panel's message line. Its success line stays in chat.
- `Rings.lua` is not edited (AC9).

### Opening the editor (T1)
- `RingEditor.Refusal()` becomes public: the existing local `Refusal` (combat, rings off, unavailable),
  unchanged, exposed as `RingEditor.Refusal`. `RingEditor.Open` keeps calling it and keeps printing its
  refusal to **chat**. So `/sofa rings`, `/sofa ring` (`Rings.lua` `OpenEditor`) and an empty ring's
  click (`Ring.lua`) are unchanged.
- `Settings.lua` `OnEditRings`, in this order:
  1. In combat: `ShowError(ns.Rings.COMBAT_TEXT)` and stop.
  2. With unapplied changes in a shown Options window: `ShowError(UNAPPLIED_TEXT)` and stop.
  3. `local why = ns.RingEditor.Refusal()`. If there's a reason, `ShowError(why)` and stop. The Options
     window stays open and nothing is hidden.
  4. Hide the Options window as today, then `ns.RingEditor.Open()`.
  `ShowError` here is `ns.RingBarActions.ShowError`, read at call time. If it's missing, use
  `ns.Print`.
- This is a small behavior change: with rings off or unavailable, the button used to close Options and
  then print. Now Options stays open. The spec allows it ("the button checking the same refusal
  first"), and it lets the player turn rings on right there. `UIErrorsFrame` is `DIALOG` strata
  (export `Blizzard_UIErrorsFrame/Mainline/UIErrorsFrame.xml:3`), so the red line draws above the
  Options window. The in-game test checks that (AC11).
- `ns.RingEditor` gains one field. `tests/ring_editor_split_spec.lua`'s `API` table (the pinned public
  fields) gets `Refusal = "function"`, with a comment naming spec 032.

### Stubs (T1)
- `tests/wow_stubs.lua`'s `UIErrorsFrame` gains `AddExternalErrorMessage(self, text)`, written from the
  export (`Blizzard_UIErrorsFrame/Mainline/UIErrorsFrame.lua:159-168`, `191-195`; cite the lines, don't
  copy the code). It records into the same `M.uiErrors` list as
  `{ text = text, r, g, b = RED_FONT_COLOR's RGB at call time, a = 1, external = true }`. It doesn't
  model flashing or suppression: every call is recorded, so tests can count calls.
- Existing exact-match assertions on `wow.uiErrors` (`ring_bar_actions_spec.lua:756`) get the new
  fields. The other tests compare `text` or `r, g, b` and stay green.
- `tests/stubs_spec.lua`: a stub test for the new method, and the export check (near 4506-4509) also
  pins `function UIErrorsMixin:AddExternalErrorMessage(message)` and that it uses `RED_FONT_COLOR`.
- `tests/wow_stubs.lua` is at Lua's 200-local limit: no new file-level locals.

### Tests (both tasks)
- Every moved call site gets a test showing the refusal is in `wow.uiErrors` (`external = true`) and
  **not** in `wow.chat`, and, where the spec says so, that the success line is still in chat and not in
  `wow.uiErrors`.
- Where the old tests assert a refusal with `ChatContains(...)` or on `wow.chat`, change them to the new
  path rather than adding copies.
- `.claude/scripts/check.sh` exits 0 with 0 pending after every task.

## Acceptance criteria map
| AC | Tasks |
|---|---|
| AC1 | T1 (ShowError branches, stubs) |
| AC2 | T1 (`pickerAdd`) |
| AC3 | T2 (`AddFromCursor`: `CANT_HOLD_TEXT`, `AddEntry` refusal, cursor kept) |
| AC4 | T1 (swap, move-to-end, remove, clear, delete, new ring); T2 (slice drag-out) |
| AC5 | T1 (`RingEditorStyle` `Save`) |
| AC6 | T2 (Place: combat, unavailable, `EnsureMacro` refusal + note order, macro gone; ring tab drag `PickUpRingMacro`) |
| AC7 | T1 (`/sofa rings` refusals in chat; the Options button's four refusals red, nothing in chat) |
| AC8 | T2 (static list of every remaining chat call in the editor files) |
| AC9 | T1 (`/sofa ring add` to a full ring still prints in chat; `Rings.lua` not edited) |
| AC10 | In-game test plan (see Questions: two of its steps can't be reached in game as written) |
| AC11 | In-game test plan (unit side in T1) |
| AC12 | T2 (README "New in 0.9.4", CHANGELOG 0.9.4) |

## Gaps
None. R1 passed on 2026-12-08, out of and in combat. Nothing else in the spec depends on untested client
behavior. The `DIALOG` strata of `UIErrorsFrame` comes from the export, and AC11 checks it in game.

## Questions for the user
1. **AC10's first and last steps can't happen in game as written.** The Add slice picker never opens on
   a full ring (`RingEditorState` `SlotsKey`: A on an empty slot of a full ring does nothing, and
   `ACTIONS.openPicker` goes back to browse). A dimmed row (already in the ring) ignores A. The "Add
   ring" tab is hidden at the ring limit (`RingEditorState.TabCount`), so New ring is never pressed at
   the limit. The unit tests still force these paths (AC2, AC4). **Proposal for the test plan:** instead,
   (a) drag an item onto the tab of a full ring (red "… is full", nothing in chat), and drop it again at
   once to see the line flash rather than stack; (b) drag onto a ring an item it already holds (red
   duplicate refusal); (c) keep "drop an item the ring can't hold" and the "Added …" success check. Is
   that OK, or should the spec be changed first? This doesn't block T1 or T2.
2. **Options stays open when rings are off.** With the planned order (see "Opening the editor"), the
   "Edit rings" button now leaves the Options window open when rings are off or unavailable, and shows the
   red reason, instead of closing Options and printing. If you'd rather keep closing Options there, T1
   would instead pass a reporter to `RingEditor.Open`. No answer needed unless you object.
