# Tasks for 035: Place panel: B keeps your changes, like Blizzard
Spec: docs/specs/035-place-panel-blizzard-back.md

| Task | Title | Depends on | Sensitive | UI | Status |
|---|---|---|---|---|---|
| T1 | Replace the full undo with Blizzard's two endings | none | yes | no | done |

One task: the session, the panel and the key handling only make sense together, and the change mostly removes code.

## Acceptance criteria map

| AC | Where |
|---|---|
| AC1-AC9 | T1 |
| AC10 | T1 (README); `/build-ticket`'s release step (TOC version and `CHANGELOG.md`) |
| AC11-AC13 | In-game test plan (addon-tester); code in T1 |

## Notes for the test plan
- `/reload` before each check for a failed-action message: it shows once per load (client-facts, "General").
- These replace spec 033's D5, D7, D9 (its B part), D13-D15, D17 and E1-E4, which expect the old undo.
- For AC11, do the same steps with Blizzard's spellbook next to ours and compare.
- After the test, update the entry "Ending a placement while an action is held" in `docs/client-facts.md`: its
  results are from v0.10.0's undo.
- With AC13, also `/reload` while holding a replaced action: the ring should stay and the action should be off the bar.
  That entry has the action back in its slot in v0.10.0, cause unknown.

## Gaps
None.

## Questions for the user
None.
