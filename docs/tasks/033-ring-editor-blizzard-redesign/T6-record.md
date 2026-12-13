# Record: T6: Draw the ring cards, New Ring, the slot grid and the held look
- Completed: 2026-12-13
- Files: Sofabound/RingEditorList.lua (new); Sofabound/RingEditor.lua, RingEditorDrag.lua, RingEditorState.lua (comments),
  Sofabound.toc (edits); tests/ring_editor_spec.lua, ring_editor_drag_spec.lua, ring_editor_style_spec.lua,
  ring_editor_split_spec.lua, static_spec.lua (edits)
- Review rounds: 2
  - Round 1: code and design: the held frame was drawn over the target slot's gold glow (glow now at OVERLAY 2). Code: a
    wrong comment on `RingEditorList.Control`. Fixed, with two comment nits.
  - Round 2: code APPROVE, design APPROVE
- Coder model: sonnet
- Security: not needed (Sensitive: no; nothing security-relevant found, `PickUpRingMacro` unchanged)
- Design: APPROVE (glow order fixed). Judged good: New Ring's arrow at -34, the card art's 5 px overhang, and New Ring's
  disabled art, which nothing shows because the button is hidden at 8 rings.
- Tests: cards, New Ring, slots, held look, drop area, fallbacks. None deleted; looks and positions updated, and the Style
  row's two `<` checks restored. luacheck clean, busted 5451 passing, 0 pending
- Open nits: the normal icon frame stays visible under the held one (Blizzard's pushed art replaces it): judge in game
- Pattern conflicts: none
- Unverified: the look of the cards, New Ring, slots and held slot in game
- Carry to T7, T8: in each file, "Notes from T6"
- Carry to test plan: in the index, "Notes for the test plan"
