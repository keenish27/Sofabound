# Record: T1: Hide the Style row and list's controller art with Gamepad UI off, and share the gray band
- Completed: 2026-12-01
- Files: Sofabound/ChoiceBox.lua (edit), Sofabound/RingEditorStyle.lua (edit),
  docs/specs/023-ring-flyout-style.md (edit, dated notes), docs/specs/024-ring-editor-focus-arrow.md
  (edit, R7 and T7), tests/choice_box_spec.lua (edit), tests/ring_editor_drag_spec.lua (edit),
  tests/ring_editor_style_spec.lua (edit)
- Review rounds: 1 (code-reviewer: APPROVE, no findings. security-reviewer: addon code PASS, with one
  open `risk`, R-1, and one low finding, L-1. No code changed after the review.)
- Coder model: opus (`Sensitive: yes`)
- Security: PASS, once the user accepted R-1 (2026-12-01). As the reviewer had said, no second security
  review was needed, because nothing under `Sofabound/` changed. **R-1 is accepted, not tested:** showing and hiding
  a `HIGHLIGHT`-layer texture hasn't been tested in game. Only looks could be affected. It's R7 in the
  spec, with its test, T7. The user will test it later and report back.
- Tests: choice box and Style row tests added, and two old `row.glow` checks now use `row.pointer`.
  luacheck clean, busted 4224 passing, 0 pending
- Open nits: L-1 (low, not blocking): the Style row's arrow checks the mode while the editor closes. An
  error there would skip some cleanup, but no realistic cause was found. T2 has an optional fix.
- Unverified: R7 (T7 in the spec), the manual parts of AC5, AC6, AC8, AC11, AC12 and AC17 for the Style
  row and list, and whether `OnEnter` runs when the list opens under a still mouse
- Carry to T2: how to use `NewBand`, test setup notes, and L-1's optional fix (copied into `T2.md`)
- Carry to T3: how to use `NewBand`, and test setup notes (copied into `T3.md`)
- Carry to test plan: include T7 from the spec (for R7), with its full steps and pass/fail result. Mark it
  "risk accepted by the user, still to be tested". The user asked to be reminded of it at the end.
- Carry to test plan (AC17), Gamepad UI off: in the Style list, the row under the mouse has only the
  band, with no extra brightness.
- Carry to test plan (AC5), Gamepad UI on: in the Style list, the faint mouse-over look still shows only
  on the row under the mouse, including after closing and reopening the list.
- Carry to test plan: open the Style list under a still mouse with Gamepad UI off, and note whether that
  row is highlighted right away. The spec allows either.
