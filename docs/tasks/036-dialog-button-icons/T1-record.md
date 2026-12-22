# Record: T1: Put the A and B icons on the ring editor dialog's buttons
- Completed: 2026-12-22
- Files: Sofabound/ControllerUI.lua, Sofabound/RingEditorPopup.lua, Sofabound/RingEditor.lua,
  tests/ring_editor_popup_spec.lua, tests/ring_editor_spec.lua, tests/ring_editor_split_spec.lua,
  tests/controller_ui_spec.lua (all edit)
- Review rounds: 1 (approved, two nits)
- Coder model: sonnet
- Security: not needed (Sensitive: no)
- Design: not needed (UI: no); the code reviewer checked the measurements
- Tests: dialog footer cases rewritten for the icons; `controller_ui_spec.lua` now allows the two new constants, by exact
  value. luacheck clean, busted 5391 passing, 0 pending
- Open nits: `GetStringWidth` can be wider than the visible text when a label wraps or is cut (over about 92 px), so the
  gap would be a little over 3 px; client words in `ring_editor_popup_spec.lua` are cleared inline, not in `after_each`
- Unverified: AC9, the look next to a Blizzard pop-up
- Carry to T2: the shared constants are `ControllerUI.BUTTON_ICON_SIZE` (17) and `ControllerUI.BUTTON_ICON_GAP` (3)
