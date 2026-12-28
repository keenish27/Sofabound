# Record: T1: Add ring sounds, the grey highlight and the red empty-ring message
- Completed: 2026-12-27
- Files: Sofabound/Core.lua, Ring.lua, RingDisplay.lua, RingEditor.lua (comments), RingEditorArt.lua, .luacheckrc (comment);
  tests/core_spec.lua, ring_bar_watch_spec.lua, ring_commands_spec.lua, ring_display_spec.lua, ring_editor_spec.lua, ring_spec.lua,
  rings_spec.lua, static_spec.lua, stubs_spec.lua, wow_stubs.lua (all edits)
- Review rounds: 1 (approved, one test nit)
- Coder model: opus (Sensitive: yes)
- Security: PASS (no findings)
- Design: not needed (UI: no)
- Tests: AC1-AC7 added or updated, luacheck clean, busted 6323 passing, 0 pending
- Decisions: `ring_bar_watch_spec.lua` wasn't in the task's file list, but two of its tests checked the old chat message.
- Open nits: `tests/ring_display_spec.lua:691-693`: the "Spec 026 T3 (AC10)" comment now sits above the new spec 045 block instead of
  "flick aim (spec 026 AC10)".
- Unverified: the sounds in combat (risk accepted by the user), how fast sweeps sound, how the grey highlight looks (AC12)
