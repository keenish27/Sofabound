# Tasks for 036: A and B icons on our confirmation dialogs' buttons, like Blizzard
Spec: docs/specs/036-dialog-button-icons.md

| Task | Title | Depends on | Sensitive | UI | Status |
|---|---|---|---|---|---|
| T1 | Put the A and B icons on the ring editor dialog's buttons | none | no | no | done |
| T2 | Put the A and B icons on the Auction House Buy dialog's buttons | T1 | yes | no | todo |

## Shared decisions
### Icons
- Made with `ControllerUI.NewKeyIcon(nil, button, key, "A" or "B", 17)` as children of the button, and drawn with
  `ControllerUI.SetIconLook(icon, true)`. No global names. The size and the 3 px gap are constants on `ControllerUI`, so both
  dialogs share them. Nothing else is shared: the ring dialog moves its own text and the Buy dialog must not.
- `ControllerUI.NewFooter` and `SetFooterPrompts` stay as they are: other windows use them.

### Release
The TOC already says 0.10.1, so there's no version edit. T2 adds the `CHANGELOG.md` and `README.md` lines to the existing
0.10.1 entries, and adds no new section.

## Acceptance criteria map

| AC | Where |
|---|---|
| AC1-AC3 | T1 |
| AC4-AC6 | T2 |
| AC7 | T1 (key art fallback), T2 (both parts) |
| AC8 | T2 |
| AC9, AC10 | In-game test plan (addon-tester); code in T1 and T2 |

## Notes for the test plan
- AC10 is also the test for the accepted risk D1. Put it first, with `/reload` before it: the failed-action message shows
  once per load (client-facts, "General").
- If D1 passes, add it to `docs/client-facts.md`, "Auction house".

## Gaps
None. D1 is untested, and the user accepted the risk on 2026-12-22.

## Questions for the user
None.
