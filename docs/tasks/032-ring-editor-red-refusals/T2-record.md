# Record: T2: Turn the drag, drop and Place on action bar refusals red, pin the remaining chat lines, and add the 0.9.4 notes
- Completed: 2026-12-09
- Files: Sofabound/RingEditorDrag.lua (edit), Sofabound/RingEditorPlace.lua (edit), tests/ring_editor_drag_spec.lua (edit),
  tests/ring_editor_spec.lua (edit), tests/static_spec.lua (edit), README.md (edit), CHANGELOG.md (edit)
- Review rounds: 1 (code APPROVE on the first snapshot; four nits, none fixed)
- Coder model: sonnet (default)
- Security: not needed (Sensitive: no; the reviewer found nothing security-relevant)
- Design: not needed (UI: no)
- Tests: updated drop, slice drag-out, ring tab drag and Place on action bar refusal tests to the red path
  (AC3, AC4, AC6, with refusal-then-note order spies); new static block "ring editor chat lines (spec 032 AC8)"
  with a self-test; luacheck clean, busted 5357 passing, 0 pending
- Open nits:
  - Spec AC10 says a successful add "still prints 'Added …' in chat", but no editor path prints that: the test
    plan's add step should check the slice appears, nothing red, nothing new in chat (spec text not changed).
  - README "What it did still shows in chat" over-promises a little (adding a slice prints nothing).
  - The AC8 static check doesn't catch lowercase `print(`, `Print (` with a space or an aliased printer, and
    three identical `Print(message)` entries in RingEditor.lua can't tell which call site moved.
  - The order-spy helpers in the drag and Place tests don't restore `ns.Print`/`ShowError` if the call throws
    (harmless: each test reloads the addon).
- Pattern conflicts: none
- Unverified: red lines in game for drops, slice drag-out, ring tab drag and Place on action bar (AC10/AC11 in-game)
- Carry to test plan: AC10 add step as in the first nit; `AlreadyText` ("already on that slot") stays in chat by design
  (spec 016 AC7)
- Carry to release: paste the README "New in 0.9.4" and "What it does" changes into the CurseForge description by hand
