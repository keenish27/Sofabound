# Tasks for 025: Ring close rules like Blizzard's flyout, and no bumper paging
Spec: docs/specs/025-ring-close-rules.md

| Task | Title | Depends on | Sensitive | Status |
|---|---|---|---|---|
| T1 | Remove bumper paging between rings and simplify the ring session | none | yes | done |
| T2 | Replace the window check with a ring editor check, and close on every controller button | T1 | yes | todo |

Paging goes first. If the bumpers were added to `RingPress.KEYS` while paging still existed, LB and RB
would page and then close the paged-to ring on release, and the paging tests would break for a reason
that the next task removes anyway. After T1, LB and RB are unbound in a ring and don't close it yet.
After T2, they close it on release. The addon loads and works after each task.

Both tasks change shipped ring code that runs secure snippets or closes secure frames, so both are
`Sensitive: yes`.

The release step updates the TOC version (0.9.2), `CHANGELOG.md` and the README's "New in" section
after both tasks. No task does.

## Shared decisions
These are design choices within the spec, which always comes first. Names for new functions and
fields are suggestions, unless a task says otherwise.

### One ring per session
Without paging, the ring that's shown is always the ring that opened the session. So T1 removes the
**`shown-index`** header attribute and keeps only `opener-index`:
- The pre-click's second tap reads the slot, slice count and action from its own button (`self`), not
  from a "shown" ring.
- `CLOSE_SNIPPET` ends the session when the index is the opener's, and only hides any other ring.
- `CLOSE_ALL_SNIPPET` clears `opener-index` only.
- `RingMeta:IsInSession()` stays (SetSlices uses it) but checks only `opener-index`.
- Keep the `session` counter, `bars-watched`, `BAR_PRE_SNIPPET` and `BAR_POST_SNIPPET` exactly as they
  are. They don't depend on paging.
- `Rings.lua`'s `AnotherRingShown` existed only because paging showed the new ring before hiding the
  old one. Opening a ring runs the close-all snippet before it shows the frame, so no other ring is
  shown when a watcher's `OnShow` runs. `StartPresses` then always passes `opening = true`. Check this
  against the code before removing it.
- `RingDisplay.lua`'s ring title stays. Only its comment about paging changes.

### What stays exactly as it is
Opening another ring closes this one first. B and the second tap. The state driver for death, vehicle
and pet battle. The camera hold, including `AnyRingShown` in `OnRingFrameHidden` (still needed for a
ring hidden with the UI). The Alt-Z rules from spec 023. The cinematic close. The ring editor's own LB
and RB (`RingEditor.lua`, `RingEditorState.lua`): don't touch them. `RingBarWatch.lua` doesn't change.

### Closing paths and combat
- Both the press check and the editor check are insecure, read nothing in combat, and close with
  `ns.Ring.CloseAll()` (which does nothing in combat). They never set `pendingClose`. Only the existing
  `CloseAll` paths in `Rings.lua` (cinematic, settings, style) still set it.
- Never use `OnGamePadButtonDown`, `OnGamePadStick` or any other gamepad handler.

### Tests
- Don't delete coverage for behavior that stays. Turn paging tests into "LB/RB do nothing to the ring"
  checks where that still says something useful, and keep tests of the second tap, B, reopening,
  SetSlices, Retire and the bar watch working on a single ring.
- Tests that used a window (bags, a UI panel) as a convenient way to close a ring need another closer
  (B, `ns.Ring.CloseAll`, or the ring editor in T2).
- Static checks stay as strict as now. When a listed line goes away, remove it from its list, so the
  "each listed line exists" checks still pass. Don't loosen a pattern.
- `.claude/scripts/check.sh` must exit 0 with 0 pending.

## Acceptance criteria map
Each task adds unit tests for its part. The addon-tester puts the in-game parts in the test plan.

| AC | Tasks |
|---|---|
| AC1 | T2 (unit; bags open in game) |
| AC2 | T2 |
| AC3 | T2 (static test) |
| AC4 | T2 |
| AC5 | T2 (unit: held at open, LT from a trigger bar). In-game part: test plan |
| AC6 | T1 (unit and static tests) |
| AC7 | T1 (unit: no bumper binding, no other ring shown). In-game part, both styles: test plan |
| AC8 | T1 and T2 (existing tests still pass, adapted to one ring per session). In-game spot check: test plan |
| AC9 | T1 leaves the editor's LB/RB untouched; its existing tests must pass. In-game part: test plan |
| AC10 | T1 (README and comments; no in-game help text mentions paging between rings today) |
| AC11 | In-game test plan (all tasks) |

## Gaps
None. The only unproven behavior (reading the eight new keys with `IsKeyDown`) passed in game on
2026-12-02 and is recorded in the spec and in CLAUDE.md. Whether each button still does its normal
action is part of AC5's in-game check, as the spec says.

## Questions for the user
None.
