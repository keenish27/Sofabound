# Test plan 017: Split the ring editor's pickers out of RingEditor.lua

Spec: docs/specs/017-split-ring-editor-pickers.md
Tasks: docs/tasks/017-split-ring-editor-pickers.md
Branch: spec/017-split-ring-editor-pickers
Client: WoW Forever, Interface 16001. Release under test: v0.7.5 (no version bump, no CHANGELOG entry)

Automated checks already passed: luacheck 0 warnings / 0 errors (48 files); busted 1805
successes / 0 failures / 0 errors / 0 pending with the Blizzard export; TOC `## Version: 0.7.5`;
Interface 16001; both new files (`RingEditorAddPicker.lua`, `RingEditorPlace.lua`) are in the TOC
after `RingBarPicker.lua` and `RingEditor.lua`, before `Settings.lua`; SavedVariables unchanged.
Unit tests cover the 200-local guard over every TOC file, the global frame-name snapshot, the
`ns.RingEditor` API snapshot, Add/Place mixed-order opening, and every earlier editor and picker test.

This is a pure code move: **nothing should look or behave differently from 0.7.5.** The plan only
covers what the client can show: the three files load in the real Lua 5.1, and both pickers work
without taint.

## Setup

Install per CLAUDE.md "Installing" (delete the installed `Couchcraft/`, copy the repo's in), then
`/reload`. `/cc` shows v0.7.5. Keep `/console scriptErrors 1` on. You need:
- a controller connected, in gamepad mode, plus the keyboard for slash commands;
- at least two rings, each with a few slices, and an item or spell not yet in ring 1 to add;
- on Blizzard's gamepad bar: a spell on one slot (replace step) and an empty slot on page 2;
- a training dummy or weak mob for combat.

Signal for taint or errors (taint.log isn't written on Forever): **no Lua error popups, no
"Interface action failed", no ADDON_ACTION_BLOCKED, no "blocked from an action only available to
the Blizzard UI"**. Any of these in any step is a FAIL: note the step.

Tags: **[E]** essential, **[N]** nice-to-have.

## A. Load (AC9, edge case: never opened)

| # | Pri | Do | Expected | AC |
|---|---|---|---|---|
| A1 | E | `/reload`, then log out and in once. | No Lua errors on load or login. | AC9 |
| A2 | E | `/dump select(4, GetBuildInfo())` and `/cc`. | 16001; Couchcraft v0.7.5. | AC8 |
| A3 | N | `/fstack` is not needed. Just check nothing editor-related is on screen before opening it. | No editor or picker frame visible. | AC9 |

## B. Editor and Add slice picker (AC9)

| # | Pri | Do | Expected | AC |
|---|---|---|---|---|
| B1 | E | `/cc rings`. Switch between ring tabs (LB/RB or mouse). | Editor opens, tabs switch, no errors. | AC9 |
| B2 | E | Focus an empty slot in the slice grid and press A (or the Add slice button). | The Add slice picker opens with six top tabs. | AC9 |
| B3 | E | Change picker tabs with LB/RB, then with the mouse. | Tabs switch, rows rebuild, scroll follows the focus; empty tabs show their note text. | AC9 |
| B4 | E | Click a row with the mouse, then repeat with A on another row. | Slice is added to the ring; picker closes or returns to the grid as in 0.7.5. | AC9 |
| B5 | E | Open the Add picker, press B. Reopen, press Escape. | B returns to the grid; Escape closes as 0.7.5. No errors. | AC9 |

## C. Place on action bar (AC9)

| # | Pri | Do | Expected | AC |
|---|---|---|---|---|
| C1 | E | Press Y (or the Place on action bar button). | Slot picker opens titled `Place Ring <ID>`; nothing on the mouse cursor. | AC9 |
| C2 | E | Change bar pages (tabs 1 2 3, mouse and controller). | Page changes, slots redraw. | AC9 |
| C3 | E | Place the ring on an empty slot (A). | Success message in chat; slot shows the ring. | AC9 |
| C4 | E | Place on a slot holding a spell, confirm the replace. | Confirm panel shows over the picker; confirming replaces it. | AC9 |
| C5 | E | Press X on a slot holding the ring. | Ring removed from the slot. | AC9 |
| C6 | E | Close the picker with B; reopen and close with Escape. | Both close, no errors. | AC9 |

## D. Mixed order and combat (AC9, edge cases)

| # | Pri | Do | Expected | AC |
|---|---|---|---|---|
| D1 | E | Open Add picker, back, Place picker, back, Add picker, back, Place picker, twice. End with a placement on an empty slot. | Each picker shows only in its own mode; no errors or leftover frames. | AC9 |
| D2 | E | With the Add picker open, pull the dummy (enter combat). | Editor and picker close, keys unbound, no taint message. After combat, `/cc rings` works. | AC9 |
| D3 | E | With the Place picker open, enter combat. | Same: closes, nothing placed, controller works normally in combat. | AC9 |
| D4 | N | Rename or delete a ring while a picker is open (`/cc ring ...`). | Same behavior as 0.7.5; no errors. | AC9 |
| D5 | E | After all of the above, check chat and the screen. | No Lua error popup, no "Interface action failed", no ADDON_ACTION_BLOCKED, no "blocked from an action only available to the Blizzard UI". | AC9 |

## Items to report back
- Any Lua error text (with the step), any blocked/taint message, any visual or behavior difference from 0.7.5.

## Results
In-game run 2026-11-28:

| Item | Result |
|---|---|
| Quick test of the editor and both pickers after the split | PASS (looked good, no issues seen) |
| Taint / Lua errors | PASS (none seen) |

User sign-off 2026-11-28: approved. Not explicitly run: the individual checklist items above were
not reported one by one; issues found in later use go into a new spec.
