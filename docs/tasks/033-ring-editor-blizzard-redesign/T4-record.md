# Record: T4: Change the focus map and the footer prompts
- Completed: 2026-12-13
- Files: Sofabound/RingEditorState.lua, RingEditor.lua, RingEditorAddPicker.lua, RingEditorDrag.lua (comments only) (edits);
  tests/ring_editor_state_spec.lua, ring_editor_spec.lua, ring_editor_style_spec.lua, ring_editor_place_spec.lua (edits)
- Review rounds: 2
  - Round 1: design: an empty slot still showed a dimmed "X Remove", which the spec's footer row doesn't list. Code: two
    comments the change made wrong, no logic bugs. All fixed, with the nits.
  - Round 2: code APPROVE, design APPROVE, no new findings
- Coder model: sonnet
- Security: not needed (Sensitive: no; the reviewers found nothing security-relevant)
- Design: APPROVE (the empty slot's X prompt fixed)
- Tests: AC9 (browse, move, Style list, Add picker), AC4 (buttons), AC6 (duplicate refusal), and LB/RB from New Ring.
  Rewritten for the new focus order, labels and prompts; the Place button's own case is gone with the button, and Y keeps
  its cases. luacheck clean, busted 5410 passing, 0 pending
- Open nits: none
- Pattern conflicts: footer prompt order. Sofabound and this spec use A, B, X, Y, LB/RB; Blizzard uses A, X, Y, then the
  others, with B last (`PromptedBindingFooter.lua`, `KEYS_IN_SORT_ORDER`). The designer suggests a separate cleanup spec for
  all Sofabound footers.
- Unverified: the paired LB/RB prompt's look in game
- Carry to T5: in its file, "Notes from T4"
- Carry to test plan: in the index, "Notes for the test plan"
