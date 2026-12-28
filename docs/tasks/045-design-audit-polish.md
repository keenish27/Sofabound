# Tasks for 045: Ring sounds and design audit polish
Spec: docs/specs/045-design-audit-polish.md

| Task | Title | Depends on | Sensitive | UI | Status |
|---|---|---|---|---|---|
| T1 | Add ring sounds, the grey highlight and the red empty-ring message | none | yes | no | done |
| T2 | Hide footer prompts that can't act, and update the wording and help | T1 | no | no | done |
| T3 | Describe 0.12.3 in the README and What's New | T2 | no | no | done |

T1 and T2 don't share add-on code. They run in this order because both edit `tests/ring_commands_spec.lua` and `tests/static_spec.lua`.
UI is `no` everywhere: the spec's Design section is "None".

## Shared decisions
### Release and docs
The release step runs after every task and commits only the TOC version and `CHANGELOG.md`, so no task edits those. T3 writes the 0.12.3 README
section and What's New notes while the TOC still says 0.12.2, which the notes test allows. Until T3, the README's `/sofa ring` line is the old one.

## Acceptance criteria map
| AC | Where |
|---|---|
| AC1-AC7 | T1 |
| AC8-AC11 | T2 |
| AC12 | verify step (test plan), then the in-game test |
| AC13 | T2, and every task's `check.sh` |

## Carry to test plan
- **First, in combat, after a `/reload`:** open a Ring-style ring, sweep the stick, use a slice. Pass: sounds, and no error, "Interface action
  failed" or blocked action. A `pcall` can't hide a blocked action. This is the risk the user accepted on 2026-12-27. If it fails, the sounds
  come out: they're three calls in `RingDisplay.lua`.
- Sweep fast round a full ring, and compare with Blizzard's Start menu radial.
- Read the footers in the ring editor, its Add Slice picker, a move, the Style list and the Settings window: Select, Back, Close and Cancel suit them.
- The rest of AC12: the same out of combat, a silent flyout, one close sound for each way of closing (slice used, B, second tap), a grey highlight on a
  greyed slice, also when it changes while lit, and red text from an empty ring in combat.
- With one ring, the editor shows no LB/RB. With none, no Y either.
- Record the results in the spec, and in `docs/client-facts.md` that sounds play from a ring's scripts in combat.

## Gaps
none (the unproven rows are settled: one risk accepted by the user, two confident, 2026-12-27)

## Questions for the user
- **Q1, only affects T3:** should 0.12.3's What's New notes keep "Tell Me if It Doesn't Work", which asks players to report on 0.12.2's Stealth,
  form and mount fixes? **Answer (user, 2026-12-27): yes, keep it.** Nobody has confirmed those fixes yet.
