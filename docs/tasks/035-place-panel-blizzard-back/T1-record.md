# Record: 035 T1: Replace the full undo with Blizzard's two endings
- Completed: 2026-12-22
- Files: `Sofabound/RingPlaceSession.lua`, `Sofabound/RingEditorPlace.lua`, `Sofabound/RingEditorPlacePanel.lua`,
  `Sofabound/RingBarActions.lua`, `README.md`, `tests/ring_place_session_spec.lua`, `tests/ring_editor_place_spec.lua`,
  `tests/ring_editor_place_panel_spec.lua`, `tests/ring_bar_actions_spec.lua` (all edit)
- Review rounds: 1 (approved, nits only)
- Coder model: opus (Sensitive: yes)
- Decisions: the session's B method is `GoBack()`, not `Cancel()`: `tests/ah_buy_confirm_spec.lua` bans the text
  `Cancel(` in every addon file. The panel is anchored CENTER +75 like Blizzard's (same place as before).
- Security: PASS (two low findings, listed under nits and "Carry to")
- Design: not needed (UI: no)
- Tests: undo tests rewritten for both endings, luacheck clean, busted 5389 passing, 0 pending
- Open nits: `RingEditorPlace.lua:213` returns before showing a failed press's red text if another addon hides the panel
  during that press (older than this task). The `IsOver` comment in `RingPlaceSession.lua:25` says "cancelled", but
  `End()` covers every ending.
- Unverified: AC11-AC13 (in game)
- Carry to test plan: add a `/reload` while holding a replaced action. The spec expects the ring to stay and the action
  to be off the bar, but client-facts records it back in its slot in v0.10.0, cause unknown.
- Carry to release: TOC version and `CHANGELOG.md` for 0.10.1 (rest of AC10).
