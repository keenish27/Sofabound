# Record: T7: Add the docked popup and move Rename, Delete and Clear into it
- Completed: 2026-12-13
- Files: Sofabound/RingEditorPopup.lua (new), tests/ring_editor_popup_spec.lua (new); Sofabound/RingEditor.lua,
  RingEditorDrag.lua, RingEditorState.lua, RingEditorStyle.lua (comment), Sofabound.toc (edits); tests/ring_editor_spec.lua,
  ring_editor_drag_spec.lua, ring_editor_style_spec.lua, ring_editor_split_spec.lua, ring_editor_state_spec.lua,
  static_spec.lua, wow_stubs.lua (edits)
- Review rounds: 3
  - Round 1: code: a release over a gap could act twice. Design: after an outside change the focus stayed on the bottom
    strip. Both fixed, with the footer words from Blizzard's strings, the box and button sizes, a release over the popup
    and comments.
  - Round 2: code and design: deleting the last ring from outside left the focus on New Ring. Fixed, and Rename now stays
    open when another ring is deleted.
  - Round 3: code, design and security all approved
- Coder model: sonnet; round 3's fix on opus (Fable unavailable, ran on Opus)
- Security: PASS (reviewed although Sensitive: no, because `Drop` now acts with a popup open, as behavior 7 asks; one low
  finding, fixed). The editor's bindings didn't change.
- Design: APPROVE (focus after outside changes, sizes and footer words fixed). Rename is 360x124, not ~120, so a
  two-line refusal fits: accepted.
- Tests: popup spec added. Changed: drops during a confirm or Rename now land (behavior 7), the grid and Style row stay
  shown, the focus after an outside rename. Removed: the old confirm panel's art checks and the unused confirm prompts.
  luacheck clean, busted 5523 passing, 0 pending
- Open nits: RingEditor.lua's "Messages (spec 032)" comment says the refusal "stays in the panel" (now the popup); some
  titles and comments in tests/ring_editor_spec.lua still say "confirm panel"
- Pattern conflicts: none
- Unverified: the popup's look, drops on the dim and narrow screens in game
- Carry to T8: in its file, "Notes from T7"
- Carry to test plan: in the index, "Notes for the test plan"
