# Record: 033 F1: Footer prompts in Blizzard's order
- Completed: 2026-12-14
- Files: `Sofabound/RingEditorState.lua`, `Sofabound/RingEditor.lua`, `Sofabound/RingEditorPlacePanel.lua` (edit);
  `tests/ring_editor_{state,add,popup,place,place_panel,style}_spec.lua`, `tests/ring_editor_spec.lua` (edit); the spec's
  Footer section and the test plan (edit)
- Review rounds: 1 (code and design approved; only doc nits, fixed: spec table and test plan examples now in drawn order)
- Coder model: sonnet
- Security: not needed (Sensitive: no)
- Design: APPROVE (no code findings)
- Tests: drawn order by x offset for a filled slot, an empty slot and the Place panel while holding; other footer tests
  moved to the new order. luacheck clean, busted 5564 passing, 0 pending
- Open nits: none
- Pattern conflicts: `QuantityPicker` (spec 027) draws D-pad, LB/RB, A, B; Blizzard's order is A, D-pad, LB/RB, B
- Unverified: the new order in game
- Carry to test plan: retest A11, and the footers in A12, B2 and B4
