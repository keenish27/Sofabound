# Tasks for 041: What's New window
Spec: docs/specs/041-whats-new.md

| Task | Title | Depends on | Sensitive | UI | Status |
|---|---|---|---|---|---|
| T1 | Add the What's New window and `/sofa new` | none | yes | yes | in_progress |
| T2 | Open it by itself once after an update | T1 | yes | yes | in_progress |
| T3 | Add Settings' General page, with the way back from What's New | T2 | yes | yes | todo |

## Shared decisions
### Files
In the TOC between `BuffThanks.lua` and `MinimapButton.lua`, in this order:
- `WhatsNewNotes.lua` (T1): the notes and the version comparison. No WoW API.
- `WhatsNew.lua` (T1): the window and `/sofa new`. T2 adds the greyed first second, T3 the way back.
- `WhatsNewLogin.lua` (T2): the saved data and the opening by itself.

Other modules reach the window only through `ns.WhatsNew`, looked up at call time, as they do `ns.SettingsWindow`.

### Notes
`ns.WhatsNewNotes.NOTES = { version = "0.12.0", { heading = ..., text = ... }, ... }`, read at each open so tests can swap it. The version
line shows `NOTES.version`, not the addon's version: a small release can come without notes.

### What counts as seen
- `whatsNew.seen` holds a notes version, never the addon's. The notes are unseen when `seen` is missing, invalid or **older** than
  `NOTES.version`, compared number by number. A newer `seen` (the player went back a version) opens nothing.
- **Every close counts as seen, however the window was opened, except combat and a loading screen.** So the player opening Settings or the
  ring editor over it counts too. The spec names only those two exceptions; `/reload` and logging out don't close it.

### Release
`Version bump: none`: the TOC already says 0.12.0, so the release step is skipped. Text goes in the existing 0.12.0 sections of `README.md`
and `CHANGELOG.md`.

### Unproven client behavior
W1 is accepted as untested until after the build (user, 2026-12-23). It isn't a gap. Nothing goes in `docs/client-facts.md` until the
user has seen it in game.

## Acceptance criteria map
| AC | Where |
|---|---|
| AC1, AC2, AC3, AC4, AC9, AC14 | T2 |
| AC5 | T2 (behavior), T3 (the checkbox and Defaults) |
| AC6 | T1 (command), T3 (button) |
| AC7, AC13 | T3 |
| AC8 | T1, T3 (going to and from Settings) |
| AC10, AC15, AC16 | T1 |
| AC11 | T1 (the README's command line), T3 (the rest) |
| AC12 | T1 (Alt-Z and Escape close it), T2 (the rest) |

For the test plan: W1 first, with an unseen version. Delete `whatsNew.seen` from the saved data while logged out to see the window again.
The 0.12.0 notes should fit without scrolling, so AC15 can't be seen in game with them. T1's tests cover it.

## Gaps
none

## Questions for the user
none
