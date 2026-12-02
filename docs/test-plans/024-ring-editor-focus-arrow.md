# Test plan 024: Focus arrow and mouse-over looks in the ring editor

Spec: docs/specs/024-ring-editor-focus-arrow.md
Tasks: docs/tasks/024-ring-editor-focus-arrow.md
Branch: spec/024-ring-editor-focus-arrow
Client: WoW Forever, Interface 16001. Release under test: v0.9.1

Automated checks already passed: luacheck 0 warnings / 0 errors (80 files); busted 4440 successes /
0 failures / 0 errors / 0 pending; TOC `## Version: 0.9.1` equals the newest CHANGELOG heading; Interface
16001; every `.lua` file is in the TOC. Spec R7 (T7) already passed in game on 2026-12-01, so it is
not repeated. The stubs can't show real art sizes, real `OnEnter` timing, or taint. This run checks those.

## How to use this plan

- Mark each step **P**, **F**, **D** (deferred, say why) or **U** (untested). Never mark P for something
  you did not see. D and U are not passes.
- Keep `/console scriptErrors 1` on. Watch throughout for Lua errors, "Interface action failed" and
  blocked-action popups. ("Interface action failed" shows once per load, so `/reload` before each
  combat step.)
- If the arrow covers an icon, slot number or button text, or is cut off: **stop and report it.** Do not
  work around it (R6).
- If something fails, write down the step ID, exact message, Gamepad UI on or off, combat or not, and
  whether you did `/reload` since the install.

## Install

1. Delete the installed `Sofabound/` folder (and any older copy under a former folder name) from
   `/Applications/World of Warcraft/_forever_/Interface/AddOns/`, then copy the repo's `Sofabound/`
   folder in. Do not copy over it.
2. Log in and `/reload`.

## Mode

Parts A to F are done with **Enable Gamepad UI (Beta) ON** (Options > Gamepad; changing it reloads the
UI). Part G repeats the key checks with it **OFF**. Use a controller (D-pad, A, B) for focus; use the
mouse where a step says so. Have at least 2 rings (more than 8 slots' worth of content is not needed),
one with a filled and an empty slot. Open the editor from the ring settings as usual.

## A. Riskiest first: closing, combat, errors (Gamepad UI on)

- **A1** (AC11, AC12) `/reload`. Open the editor, put focus on a ring row, then enter combat (attack a
  target dummy or get attacked). Expected: the editor closes; no arrow, band, glow or red-button highlight
  stays on screen; no Lua error, "Interface action failed" or blocked popup. Reopen after combat: only the
  current focus look shows.
- **A2** (AC11, AC12) Repeat A1 with focus on a slot, then again with focus on a red button
  (Delete ring). `/reload` before each. Same expectation. Also confirm the red button is not stuck lit
  after reopening with focus elsewhere.
- **A3** (AC11) Close the editor with each of: B, Escape, the close button. After each, reopen. Expected:
  no leftover arrow or highlight and no errors. Do this once with focus on a ring row, once on a slot,
  once on a red button, once on the Style row, and once with an Add slice list open.
- **A4** (AC11) Open the editor with focus on a slot and the arrow moving, then trigger a loading screen
  (use a hearthstone, portal, or enter an instance). Expected: after loading, reopen: clean.
- **A5** (AC11, AC8) Alt-Z with the editor open and focus on: a ring row, a slot, a red button, the
  Style row. Expected: the arrow hides with the window and comes back with the window, only at the
  focused control, once, and moving. (Carry: after Alt-Z, a slot's mouse-over glow only comes back
  once the mouse moves. Do not expect it under a still mouse.)
- **A6** (AC12) Throughout the plan, note any Lua error, "Interface action failed" or blocked-action
  message. Record "none" if there were none after a full run of A to F.

## B. Ring rows, Add ring and the arrow position (Gamepad UI on)

- **B1** (AC1, AC7, R2 at real size) Focus a ring row with the D-pad. Expected: large yellow arrow to
  the left of the row, drawn **in full above the window's metal border**, extending past the window's
  left edge; a faint gray band across the row; no blue highlight. The arrow moves 4 px right and back
  about every second each way. It doesn't cover the ring's icon at its farthest right (its tip may touch the gold border).
- **B2** (AC1) Focus the selected ring. Expected: gold border, arrow and band all show. Focus another
  ring: the selected one keeps its gold border without arrow or band.
- **B3** (AC1, edge) With no rings (or delete all), focus "Add ring": arrow and band show. With 8 rings,
  "Add ring" is hidden and the last ring row works like the others.
- **B4** (AC8) Press the D-pad through rows, slots and buttons. Expected: never more than one arrow
  visible. While focus stays on the same control, a redraw (pick up a spell or item, bag change) does
  not restart the arrow's movement.
- **B5** (AC19) Move the mouse over each ring row and over "Add ring". Expected: gray band on the row
  under the mouse, never two bands on one row, no old white AH-style highlight. In controller mode a
  hovered row and a different focused row can both show a band, but only the focused row has the arrow.
  The focus look stays when the mouse leaves.
- **B6** (AC12) Click a ring row, and drag a spell or macro from the spellbook and drop it onto a hovered
  ring row and onto an arrow-covered area. Expected: clicks, drags and drops still work.

## C. Slots (Gamepad UI on)

- **C1** (AC3, AC7) Focus a filled slot, then an empty slot. Expected: arrow pointing at the icon, plus
  the icon's gold glow. The arrow is about 29 left of the icon; it does not cover the icon, the slot
  number, or any text (its tip may slightly touch the icon frame at its farthest right). Check slot 1 and
  slot 8 especially (R6: left tips and the window edge).
- **C2** (AC3) Pick up a slice (move mode). Expected: target slot has arrow and glow; the held slice
  keeps its green tint; if on the same slot, both show.
- **C3** (AC18) With the mouse, hover each of the 8 slots, filled and empty. Expected: gold glow around
  the icon over the whole slot box; never a double or brighter glow when the slot is also focused. Moving
  away removes the glow unless the slot has controller focus. No tooltip appears. Click, drag and drop
  on slots still work.
- **C4** (Unverified, T3) Slot arrow and glow with the slot glow on mouse-over: confirm in both
  directions that no glow stays after the mouse leaves.

## D. Red buttons (Gamepad UI on)

- **D1** (AC4, AC7) Focus each of Clear ring, Delete ring, Rename, Place on action bar. Expected: arrow
  about 22 left of the button, drawn above the previous button's end, not covering either button's text; the
  button looks as it does when hovered (locked highlight). Move focus away: the highlight goes
  back to normal, with no stuck highlight.
- **D2** (AC4) Make Clear ring disabled (an empty ring) and focus it. Expected: arrow only, still shows
  its disabled look. Click on it does nothing and passes no error. Fill the ring while it is focused:
  the highlight follows with no stuck state.
- **D3** (Carry, T3) Rest the mouse on Delete ring, then with D-pad focus on it press D-pad right
  **without moving the mouse**. Expected to check: does Delete ring keep its mouse-over look while the mouse
  is still over it? (`UnlockHighlight` on a hovered button is untested.) If it doesn't, **record it for
  the user; do not change anything**.
- **D4** (AC4, AC12) Hover, then focus, then both on a red button: it looks the same in all three. When
  the mouse leaves, the focus look stays.
- **D5** (Unverified, T3) Combat closing the editor from a focused button (see A2): no errors.

## E. Add slice rows and scrolling (Gamepad UI on)

- **E1** (AC2, AC7) Open each Add slice tab. Focus a row with the D-pad. Expected: arrow about 27 left of
  the row, not cut off by the list's clipped area, not covering the row's icon; gray band. A disabled row
  is dimmed and still gets the arrow and band. An empty tab shows neither arrow nor band. (Unverified, T2:
  the arrow outside the clipped area, covering nothing.)
- **E2** (AC9) Scroll the list with the D-pad, right stick, mouse wheel and scroll bar, in a tab with the
  note above the list and one without. Expected: the arrow stays with the focused row, follows it, never
  stays behind, disappears if the row is scrolled out of view, and is not cut off.
- **E3** (AC9) Change tabs while an arrow is shown. Expected: no arrow left behind.
- **E4** (AC19) Hover an Add slice row with the mouse. Expected: gray band, one band per row, not the old highlight.
- **E5** (AC12) Click a row to add a slice; drag from it where possible. Works as before.

## F. Style row and list, and things that must not change (Gamepad UI on)

- **F1** (AC5) Focus the Style row. Expected: its arrow in the same place as spec 023, no band. Press A:
  the list opens and the row's arrow is hidden while it is open (the window's arrow never shows over the
  open list). Choose a value with the D-pad and A; close with B. The list shows its arrow, band and
  outline as in spec 023.
- **F2** (AC5, carry T1) With the list open, hover rows with the mouse. Expected: the faint mouse-over
  look shows **only on the row under the mouse**. Close and reopen the list and repeat: same
  expectation, no leftover look on the previously hovered row.
- **F3** (AC10) Open the Place on action bar picker, a confirm panel (Delete ring) and the rename box.
  Expected: they look and work as before, and no editor arrow shows in or over them. The Back button, Add
  slice tab labels, and Confirm/Cancel keep their look. The arrow disappears when they open and does not
  come back over them.
- **F4** (AC8) Open the Style list with the arrow showing: only one arrow at a time anywhere.
- **F5** (spec 023) The two gold step arrows beside the Style box show in both modes and still step the value.

## G. Gamepad UI OFF

Turn off Options > Gamepad > Enable Gamepad UI (Beta); the UI reloads. Open the editor. (AC6.)

- **G1** (AC6) No footer, and with D-pad or keys moving focus over ring rows, slots, red buttons, Style row
  and Add slice rows: **no arrow, no band, no glow and no locked button highlight anywhere, including on the Style row.**
  The keys still work as before (focus is tracked while hidden).
- **G2** (AC19, AC18) Mouse over ring rows, "Add ring", Add slice rows: gray band. Mouse over slots:
  gold glow. Red buttons and the Style box keep their normal mouse-over. Never two bands/glows.
- **G3** (AC17, carry T1) Open the Style list with the mouse. Expected: **no arrow, no gold outline**,
  and no band on any row unless the mouse is already over one. The row under the mouse alone gets a gray
  band (brighter than before, about Blizzard's own) and white text, or stays gold if it's the current value;
  no extra faint white overlay on that row (the row under the mouse has only the band, no extra brightness). Moving away
  removes both. Only one row has a band. The background looks like Blizzard's Settings list with Gamepad
  UI off (compare with a Blizzard dropdown such as the key-binding list). Clicking a row still chooses it.
- **G4** (carry T1, AC17) Open the Style list **under a still mouse** (put the mouse over where a row will
  appear, then open it with a key or the mouse on the box). Note whether that row is highlighted right
  away or only after the mouse moves. Either is allowed by the spec; record which.
- **G5** (AC17) Hover a row, close the list, reopen it: no leftover band or white text.
- **G6** (AC11, AC12) Repeat A1 (combat closing) and A3 (B, Escape, close button) once with Gamepad UI
  off: nothing left visible, no errors.
- **G7** (AC6) Turn Gamepad UI back **on** (UI reloads). Expected: the focus arrow and looks show
  again (B1 and C1 quick check) and the footer is back.

## Results

### Run 1: 2026-12-01, v0.9.1 (commit 80bf3a4), whole plan

Reported by the user after a full run of A to G.

| Step | Result | Seen |
|---|---|---|
| A1–A4 | P | |
| A5 | N/A | Alt-Z with the ring editor open **closes** the editor, so it can't stay open while hidden and come back. The user accepts this. Not a failure. |
| A6 | P | No Lua errors, "Interface action failed" or blocked-action messages. |
| B1–B6, C1–C4, D1–D5, E1–E5 | P | |
| F1 | **F** (issue F1) | With Gamepad UI on, the open Style list (Default (Flyout) / Ring / Flyout) shows an overlapping, double border: the gold controller outline is drawn on top of or beside the list's own border. The list's arrow and gray band on the focused row look right. |
| F2–F5 | P | |
| G1–G3, G5–G7 | P | With Gamepad UI off the Style list looks fine: single border, gray band on the hovered row, no arrow. |
| G4 | P | Which way it behaved (highlighted at once or only after the mouse moved) wasn't reported. |

"Everything else passed" was the user's summary ("most things look good"); steps not named above
are recorded as passed on that basis.

## Retest after fixes

### F1 fix (2026-12-01): the Style list's outline is always solid

The outline now ignores Blizzard's focus opacity setting and is always drawn solid; it still follows the
focus color setting. These steps are untested again, even where they passed in run 1. Gamepad UI on unless
the step says otherwise, out of combat, `/reload` after the install.

- **F1** Repeat F1 above. Expected: the open Style list has **one** border, like Blizzard's open Settings
  dropdown (e.g. Auto Loot Key): the gold outline covers the dark background's edge, with no second edge
  showing inside or outside it. Arrow and band as before.
- **F2**, **F4** Repeat as above: nothing else about the list changed.
- **J29 (spec 023, outline part)** With the Style list and Blizzard's Settings dropdown open in turn, the
  outlines look equally solid. Set Options > Gamepad focus opacity lower (if offered), reopen our list: our
  outline stays solid. Change the focus color (gold, black, blue): our list uses the new color the next time
  it opens. Put the settings back afterwards.
- **G3**, **G5**, **G7** Repeat as above (Gamepad UI off: no outline at all; back on: outline returns).
- Throughout: no Lua errors, "Interface action failed" or blocked-action messages.

### Run 2: 2026-12-01, v0.9.1 with the F1 fix (commit 6a835e2), retest after fixes

Reported by the user: "my tests pass", covering the steps under "Retest after fixes".

| Step | Result | Seen |
|---|---|---|
| F1, F2, F4, J29 (outline part), G3, G5, G7 | P | Passed, as reported. No details given. |
