# Tasks for 040: Thank players who buff you
Spec: docs/specs/040-thank-for-buffs.md

| Task | Title | Depends on | Sensitive | UI | Status |
|---|---|---|---|---|---|
| T1 | Thank players for long buffs, with the Social settings page | none | yes | yes | done |

One task on purpose: the new module is small, and its design part is one row of an existing kind.

## Shared decisions
### Release
`Version bump: none`. The TOC already says 0.12.0, so nothing changes the version and the release step is skipped. T1 adds its lines
to the existing 0.12.0 entries in `CHANGELOG.md` and `README.md`, and makes no new section.

### Unproven client behavior
P1-P6 are accepted as untested (user, 2026-12-23). They aren't gaps, and nothing goes in `docs/client-facts.md` for them.

## Acceptance criteria map
| AC | Where |
|---|---|
| AC1-AC12 | T1, by unit tests |
| AC13 | T1 (the caster's name is always passed), then in game |

For the test plan: the user can't get buffed on demand, so AC13 is checked in normal play (the spec's "Unproven client behavior").
Only the Social page can be checked on demand: its place, the tooltip fully on screen, the open list of four, LB/RB and Defaults.

## Gaps
none

## Questions for the user
none
