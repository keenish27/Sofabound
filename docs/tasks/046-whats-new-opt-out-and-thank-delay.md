# Tasks for 046: What's New opt-out and thank-you delay
Spec: docs/specs/046-whats-new-opt-out-and-thank-delay.md

| Task | Title | Depends on | Sensitive | UI | Status |
|---|---|---|---|---|---|
| T1 | Wait before thanking, with a Thank-You Delay setting | none | yes | yes | done |
| T2 | Add Don't Show After Updates to the What's New window | T1 | yes | yes | done |

The two features don't depend on each other. T2 comes second because both edit `SettingsData.lua`, `README.md` and `CHANGELOG.md`.

## Shared decisions
### Release and docs
There's no release step: the TOC and `CHANGELOG.md` already say 0.12.3, which isn't released. Each task describes its own feature in the **existing**
0.12.3 sections of `README.md` and `CHANGELOG.md`. Don't add a version section, change the version or date, or remove an older "New in" section.
Only T1 changes the What's New notes, because the spec has one new note.

## Acceptance criteria map
| AC | Where |
|---|---|
| AC1-AC7 | T2 |
| AC8-AC13 | T1 |
| AC14 | T1 (the delay, and the new note), T2 (the checkbox) |
| AC15 | verify step (test plan), then the in-game test |

## Carry to test plan
- **D1 (confident, 2026-12-27) and AC15:** after a `/reload`, a player buffs you with the delay at 2 Seconds. Pass: the emote names them 2 seconds later, with no
  blocked-action message or Lua error.
- **D2 (confident, 2026-12-27):** after an update, let What's New open by itself, wait for the icons, then press X. Pass: the box ticks, and X does nothing else.
- **The look:** the label's width, the box at 24x23, and the X icon near the window's left border. Settings' own checkboxes look as before.
- Combat starting during the wait: no thank-you, then or after the fight.
- Ticked in a window that opened by itself: it stays away after combat and a `/reload`. `/sofa new` and Settings' button still open it, ticked.
- Record the results in the spec, and in `docs/client-facts.md` that `PerformEmote` works from a timer and that X works in a window that opened by itself.

## Gaps
none (D1 and D2 are settled as confident, 2026-12-27)

## Questions for the user
none
