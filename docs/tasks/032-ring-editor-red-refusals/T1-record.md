# Record: T1: Route ShowError through AddExternalErrorMessage and turn the editor's own and the Options button's refusals red
- Completed: 2026-12-08
- Files: Sofabound/RingBarActions.lua (edit), Sofabound/RingEditor.lua (edit), Sofabound/RingEditorAddPicker.lua (edit),
  Sofabound/RingEditorStyle.lua (edit), Sofabound/Settings.lua (edit), tests/wow_stubs.lua (edit),
  tests/stubs_spec.lua (edit), tests/ring_bar_actions_spec.lua (edit), tests/ring_editor_spec.lua (edit),
  tests/ring_editor_style_spec.lua (edit), tests/settings_spec.lua (edit), tests/ring_editor_split_spec.lua (edit),
  tests/ring_commands_spec.lua (edit), tests/static_spec.lua (edit)
- Review rounds: 1 (code APPROVE and security PASS on the first snapshot; two nits, none fixed)
- Coder model: opus (Sensitive: yes)
- Security: PASS (no findings)
- Design: not needed (UI: no)
- Tests: added/updated for AC1, AC2, AC4 (all but drag-out), AC5, AC7, AC9; new static check limiting
  `UIErrorsFrame` to six exact lines in `RingBarActions.lua`; luacheck clean, busted 5348 passing, 0 pending
- Open nits: the Delete-refusal test doesn't assert `State().area`/`tab` stay unchanged (ring_editor_spec);
  Settings.lua and RingEditor.lua each have a small "ShowError at call time, else chat" helper (left on purpose,
  avoids a module dependency)
- Pattern conflicts: none
- Unverified: AC11 (red line drawn above the Options window, in and out of combat) is in-game only
- Carry to T2: use `Internal.ShowError` (exported in RingEditor.lua) for refusals; RingEditor.lua's header has a
  "Messages (spec 032)" rule to keep in step
- Carry to T2: a duplicate-entry Add picker refusal can't be reached (a dimmed row ignores A); stub `Rings.AddEntry`
  to force refusals, as T1's tests do
- Carry to T2: static_spec.lua's "UIErrorsFrame static checks (spec 032)" only lets RingBarActions.lua name the frame
  in code (comments are fine); reach it only through ShowError
- Carry to test plan: the Options "Edit rings" button now leaves Options open with a red reason when rings are off
  or unavailable (user decision 2026-12-08)
