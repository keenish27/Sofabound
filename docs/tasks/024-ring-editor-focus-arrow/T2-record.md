# Record: T2: Add the focus arrow and gray band to the ring rows and Add slice rows
- Completed: 2026-12-01
- Files: Sofabound/RingEditor.lua (edit), Sofabound/RingEditorAddPicker.lua (edit),
  tests/ring_editor_spec.lua (edit), tests/ring_editor_scroll_spec.lua (edit),
  tests/ring_editor_split_spec.lua (edit), tests/ring_editor_style_spec.lua (edit),
  tests/static_spec.lua (edit), tests/wow_stubs.lua (edit), tests/stubs_spec.lua (edit)
- Review rounds: 1 (code-reviewer: APPROVE, two test nits and one optional low item.
  security-reviewer: PASS, no findings. No code changed after the review.)
- Coder model: opus (`Sensitive: yes`)
- Security: PASS (no findings). T1's optional L-1 was done: the window's `OnHide` now runs `ToBrowse` in
  a `pcall`, still resets the place and Add slice pickers, hides the footer and clears every look if it
  fails, then raises the error again.
- Tests: ring row, Add slice row, hover, arrow count, position and level, close path, Alt-Z, fallback,
  static (AC19) and stub tests added or rewritten. luacheck clean, busted 4293 passing, 0 pending
- Open nits:
  - (test) The "clicks, drags and drops still work" test's comment says a spell dropped on a ring row
    is added, but it only checks that `OnReceiveDrag` exists. Either drop a spell on a hovered row and
    check the slice, or fix the comment.
  - (test) Switching Gamepad UI in the middle of a session is only tested on ring rows, not Add slice
    rows. Optional, since the real switch reloads the UI.
  - (low, code, optional) The rest of L-1: if `ToBrowse` fails inside `CloseStyleList`, only the Style
    row's own `OnHide` stops its pointer. No realistic cause is known. T3 can add a stop to `ClearLooks`.
- Unverified: the arrow at level 501 over the real border at -27 on ring rows; the Add slice arrow at
  -27 outside the clipped area, not cut off and covering nothing; whether the client runs `OnEnter`
  again for a row under a still mouse after Alt-Z or a reopen; no Lua errors or blocked-action messages
  on each close path
- Carry to T3: how to extend `FocusedControl()`, `DrawFocusLooks` and the hover helper to slots and red
  buttons, the test helpers to reuse, and the optional rest of L-1 (copied into `T3.md`)
- Carry to test plan: the four Unverified items above, with Gamepad UI on and off, for ring rows and
  Add slice rows
