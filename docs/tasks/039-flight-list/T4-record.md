# Record: 039 T4: Add the Flight List setting and update the README
- Completed: 2026-12-23
- Files: `Sofabound/SettingsData.lua`, `README.md`, `tests/settings_data_spec.lua`, `tests/settings_window_spec.lua` (edits)
- Review rounds: 1 (both reviewers approved, nits only)
- Security: not needed (Sensitive: no; the reviewer agreed)
- Design: APPROVE (no findings, two README nits)
- Tests: the new row added wherever the settings tests list every setting, plus one test with the flight map open (AC10); luacheck
  clean, busted 5683 passing, 0 pending
- Decisions: README facts still true from "New in 0.9.4" moved into "What it does" and the tips
- Open nits (README): the flight list needs Enable Gamepad UI (Beta) on, but the README says only "with a controller", as for other
  features; the emote sentence makes the next "Open it" less clear; two uneven line wraps
- Carry to test plan: on the Windows page, the Flight List row lines up with the two master rows above it, and its description is fully
  on screen, with the D-pad and with the mouse
- Carry to release: the user updates the CurseForge description by hand
