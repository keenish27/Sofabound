# Record: T3: Add the slot and red button looks, remove the old focus art, and update the README
- Completed: 2026-12-01
- Files: Sofabound/RingEditor.lua (edit), Sofabound/RingEditorStyle.lua (edit), README.md (edit),
  tests/ring_editor_spec.lua (edit), tests/ring_editor_drag_spec.lua (edit),
  tests/ring_editor_style_spec.lua (edit), tests/ring_editor_split_spec.lua (edit),
  tests/static_spec.lua (edit), tests/stubs_spec.lua (edit), tests/wow_stubs.lua (edit)
- Review rounds: 1 (code review APPROVE with two nits; security review PASS with no findings)
- Coder model: opus (Sensitive: yes)
- Security: PASS (no findings)
- Tests: slots, panel buttons, other controls, levels, whole-editor walk, closing paths, Alt-Z, AC13
  fallbacks, AC14 static checks, `LockHighlight`/`UnlockHighlight` stubs checked against the export,
  drops on hovered rows and slots; luacheck clean, busted 4440 passing, 0 pending
- Also done: the optional rest of L-1 from T2 (`RingEditorStyle.StopPointer()` from `ClearLooks`, and
  `RingEditorStyle.DrawPointer()` from the window's `OnShow` so Alt-Z on the Style row keeps its arrow)
- Open nits:
  - The ring-row arrow's level (501) is above the Style list's (+21). Accepted: the window arrow is
    always hidden while the list is open, and a test checks that.
  - No README test, as the task gives the README to the reviewers.
- Unverified: the red buttons' locked look and unlock in game; the arrow at -29 from a slot's icon and
  -22 from a button not covering the icon, slot number or text; the slot glow on mouse-over in both
  modes; no errors when combat closes the editor from a focused button; Alt-Z
- Carry to test plan:
  - Rest the mouse on Delete ring with D-pad focus on it, press D-pad right without moving the mouse, and
    check whether Delete ring keeps its mouse-over look (`UnlockHighlight` on a hovered button is
    untested). If it doesn't, record it in the spec for the user; don't change the code.
  - After Alt-Z, a slot's hover glow comes back only once the mouse moves (next `OnEnter`). Don't expect
    it under a still mouse.
  - If the arrow covers an icon, number or text, ask the user (R6); don't change the layout.
  - The Unverified items above, with Gamepad UI on and off.
