# Record: T1: Add the Options window to Bumper Tab Switching
- Completed: 2026-12-28
- Files: Sofabound/TabSwitchWindows.lua, Sofabound/SettingsData.lua, Sofabound/WhatsNewNotes.lua, README.md, CHANGELOG.md, tests/wow_stubs.lua,
  tests/stubs_spec.lua, tests/tab_switch_windows_spec.lua, tests/tab_switch_spec.lua, tests/settings_data_spec.lua, tests/settings_window_spec.lua,
  tests/static_spec.lua, tests/whats_new_spec.lua (all edits)
- Decision: a missing `InputBlocker` skips the window, like a missing tab, because Behavior 6 can't be kept without it.
- Review rounds: 1 (no must-fix findings)
- Coder model: opus (Sensitive: yes)
- Security: PASS (one low note, carried to the test plan)
- Design: not needed (UI: no)
- Tests: AC1, AC3-AC5, AC7-AC9 and AC11 added, luacheck clean, busted 6373 passing, 0 pending
- Open nits: the Options "fields unchanged" test ignores `selected`, and the static check doesn't ban a `.selected =` write
- Unverified: O1-O3, AC2, AC6, AC10 and the manual parts of AC1, AC3 and AC4
- Carry to test plan: in step 4, also press RB as fast as possible after picking the binding. The blocker is read every 0.2 seconds, so until then only
  Blizzard's own key listener stops the tab from switching
- Carry to test plan: before step 4, open and close a dropdown in Options, so Sofabound has set its bindings again at least once. The Options window
  refreshes its key-binding rows on `UPDATE_BINDINGS`, which our bindings may fire
