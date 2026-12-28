# Tasks for 047: LB and RB for the Options window's tabs
Spec: docs/specs/047-options-tab-bumpers.md

| Task | Title | Depends on | Sensitive | UI | Status |
|---|---|---|---|---|---|
| T1 | Add the Options window to Bumper Tab Switching | none | yes | no | todo |

There's no release step: the TOC and `CHANGELOG.md` already say 0.12.3, which isn't released. T1 adds to the **existing** 0.12.3 sections.

## Acceptance criteria map
| AC | Where |
|---|---|
| AC1, AC3, AC4 | T1 (unit), then the in-game test |
| AC5, AC7, AC8, AC9, AC11, AC12 | T1 |
| AC2, AC6, AC10 | verify step (test plan), then the in-game test |

## Carry to test plan
- **The spec's "Final in-game test", steps 1-4**, out of combat and after a `/reload`. They cover O1 (confident, 2026-12-28), and O2 and O3 (risk accepted by the
  user, 2026-12-28).
- **AC2, the look:** the icons are beside the tabs and don't cover the title, the tabs or the search box. Blizzard's first tab starts only 32 from the window's left edge, so
  check that the LB icon isn't cut off or lost on the border.
- **AC3:** the icons go away when Options closes, a dropdown or pop-up opens in it, or combat starts. They come back after combat if Options still has focus.
- If step 2 or 3 shows the cursor getting lost, the fix is the one in Behavior 4.
- Record the results in the spec, and in `docs/client-facts.md` whether secure tab clicks in Options are clean and whether LB and RB can be bound there.

## Gaps
none (O1 is settled as confident, O2 and O3 as accepted risks, 2026-12-28)

## Questions for the user
none
