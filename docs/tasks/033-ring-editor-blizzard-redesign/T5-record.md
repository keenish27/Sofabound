# Record: T5: Resize and move the window, add the header, bottom strip, sounds and focus glow
- Completed: 2026-12-13
- Files: Sofabound/RingEditor.lua, RingEditorArt.lua, RingEditorDrag.lua, RingEditorStyle.lua, .luacheckrc (edits);
  tests/ring_editor_window_spec.lua (new); tests/ring_editor_spec.lua, ring_editor_drag_spec.lua, ring_editor_style_spec.lua,
  ring_editor_split_spec.lua, ring_editor_place_spec.lua, static_spec.lua, wow_stubs.lua (edits)
- Review rounds: 2
  - Round 1: code and design: the focus arrow was drawn under the new glow, and under the window border on the bottom
    buttons. Fixed (arrow at 506 on ring rows and bottom buttons), with the nits.
  - Round 2: code APPROVE, design APPROVE
- Coder model: sonnet
- Security: not needed (Sensitive: no; the reviewers found nothing security-relevant)
- Design: APPROVE (the arrow's level fixed). The hint's y (-237) and the 4 px between name and count were judged good.
- Tests: size and anchor, header, strip, sounds, glow, arrow levels, flat window. Replaced: the old panel button layout and
  Style list direction tests. Relaxed until T6: the Style row may touch the drop area, as the old cells end exactly there.
  luacheck clean, busted 5444 passing, 0 pending
- Open nits: `RingEditor.lua`, `WINDOW` table: `hintFont` sits under the glow's comment (T6 moves it)
- Pattern conflicts: none
- Unverified: the glow, arrow and header's look in game
- Carry to T6, T7, T8: in each file, "Notes from T5"
- Carry to test plan: in the index, "Notes for the test plan"
