# Tasks for 037: Minimap button that opens the ring editor
Spec: docs/specs/037-minimap-button.md

| Task | Title | Depends on | Sensitive | UI | Status |
|---|---|---|---|---|---|
| T1 | Add the minimap button and its settings checkbox | none | yes | no | todo |

## Shared decisions
### Release
The TOC already says 0.10.1, so there's no version edit. T1 adds the `CHANGELOG.md` and `README.md` lines to the existing
0.10.1 entries, and adds no new section.

## Acceptance criteria map

| AC | Where |
|---|---|
| AC1-AC10 | T1 |
| AC11 | In-game test plan (addon-tester); code in T1 |

## Notes for the test plan
- AC11 is also the test for the accepted combat risk (M2). Do its combat steps right after a `/reload`: the failed-action
  message shows once per load (client-facts, "General").
- If it passes, add M1 and M2 to `docs/client-facts.md`: a plain addon button on `Minimap`, clicked and dragged out of and in
  combat, and the art file IDs.

## Gaps
None. Combat clicking and dragging is untested, and the user accepted the risk on 2026-12-22.

## Questions for the user
None.
