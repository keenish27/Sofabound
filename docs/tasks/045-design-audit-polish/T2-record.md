# Record: T2: Hide footer prompts that can't act, and update the wording and help
- Completed: 2026-12-27
- Files: Sofabound/Core.lua, RingBarLayout.lua, RingCommandHandler.lua, RingEditor.lua, RingEditorState.lua, SettingsState.lua,
  SettingsWindow.lua, Util.lua; tests/core_spec.lua, ring_bar_actions_spec.lua, ring_bar_layout_spec.lua, ring_commands_spec.lua,
  ring_display_spec.lua (one comment moved: T1's nit), ring_editor_place_spec.lua, ring_editor_spec.lua, ring_editor_state_spec.lua,
  settings_state_spec.lua, settings_window_spec.lua, static_spec.lua (all edits)
- Review rounds: 1 (approved, one test nit)
- Coder model: sonnet
- Security: not needed (Sensitive: no; the code reviewer agreed)
- Design: not needed (UI: no)
- Tests: AC8-AC11 added, luacheck clean, busted 6332 passing, 0 pending
- Decisions: the Add Slice picker always shows LB/RB "Category", because with nine fixed tabs one direction can always move.
  "/sofabound works too." and the two notes in the ring help aren't command lines, so AC11's form doesn't apply to them.
- Open nits: needless `\'` inside double quotes in ring_bar_layout_spec.lua, ring_bar_actions_spec.lua and ring_editor_place_spec.lua
- Unverified: the four Blizzard labels' real text in game
