# Record: T8: Move the Add slice picker into the popup with side tabs
- Completed: 2026-12-13
- Files: tests/ring_editor_add_spec.lua (new); Sofabound/RingEditorAddPicker.lua, RingEditorPopup.lua, RingEditor.lua,
  RingEditorState.lua, RingEditorStyle.lua (comment), ScrollList.lua (comments) (edits); tests/ring_editor_spec.lua,
  ring_editor_drag_spec.lua, ring_editor_scroll_spec.lua, ring_editor_split_spec.lua, ring_editor_state_spec.lua,
  ring_editor_style_spec.lua, ring_editor_window_spec.lua, static_spec.lua, wow_stubs.lua (edits)
- Review rounds: 4 (the 4th allowed by the user, 2026-12-13, for comments and one test only)
  - Round 1: the header sat 8 px too high, the side tabs could leave a narrow screen, two stale comments, and no test for the
    category after placing. All fixed.
  - Round 2: the fix had cut off the side tab comment. Fixed.
  - Round 3: design approved. Code: one comment still named the Back button. Fixed, with the other comments T8 made stale.
  - Round 4: code and design both approved
- User decisions (2026-12-13, in the spec): the list sits 3 px inside its inset, as in the approved mockup, and the note may take
  two lines in a fixed 26 px
- Coder model: sonnet; the fixes for rounds 2 and 3 on opus (Fable unavailable, ran on Opus)
- Security: not needed (Sensitive: no); the code reviews found nothing security-relevant
- Design: APPROVE (header, narrow-screen clamp, list margin and a comment fixed)
- Tests: ring_editor_add_spec added. Removed with their code: the top tab, Back button and widening tests. Changed: the grid and
  Style row stay shown behind the picker, the category is remembered, the first row that can be added has the focus, and
  scroll numbers for the 348 px view. luacheck clean, busted 5558 passing, 0 pending
- Open nits: `List:SetTopInset` has no addon caller; the side tab comment is four lines (kept for the sum and the scale
  warning); RingPicker.lua:2, :13 and :467 have comments that were wrong before T8
- Pattern conflicts: none
- Unverified: the popup's look and the narrow-screen clamp in game
- Carry to T9: in its file, "Notes from T8"
- Carry to test plan: in the index, "Notes for the test plan"
