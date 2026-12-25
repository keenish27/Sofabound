# Record: T2: Add the button hint, its setting and the new choice names
- Completed: 2026-12-25
- Files: Sofabound/RingHint.lua (new), tests/ring_hint_spec.lua (new); Sofabound.toc (file line), RingDisplay.lua, RingFlyout.lua, RingFlyoutLayout.lua,
  SettingsData.lua, RingPicker.lua, RingFlick.lua (comments) (edits); tests/ring_display_spec, ring_editor_spec, ring_flyout_spec, ring_flyout_layout_spec,
  ring_picker_spec, settings_data_spec, settings_window_spec, static_spec, tab_switch_spec (edits)
- Review rounds: 2
  - Round 1: addon code approved by all three. No test caught a hint that follows the saved option instead of the open ring's mode: added.
  - Round 2: targeted check of the tests, approved.
- Coder model: opus (Sensitive: yes)
- Security: PASS (one low docs finding, carried to the test plan)
- Design: APPROVE (no findings)
- Tests: hint, side rule, setting and texts; luacheck clean, busted 6137 passing, 0 pending
- Open nits: two comment nits, carried to T3
- Pattern conflicts (all "keep both"): window footers need Gamepad UI on, the hint doesn't; Blizzard's Start wheel has no A/B prompts; What's New uses
  `CLOSE`, the hint `FRAME_ACTION_CLOSE`
- Unverified: the labels' text, both gaps, what the hint covers, and its move to the other side in combat
- Carry to T3 and the test plan: added to their files and the index.
