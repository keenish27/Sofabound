# Record: 033 F3: The Add slice picker's note clears the popup's divider
- Completed: 2026-12-14
- Files: `Sofabound/RingEditorAddPicker.lua` (edit); `tests/ring_editor_add_spec.lua`, `tests/ring_editor_scroll_spec.lua`,
  `tests/ring_editor_spec.lua` (edit); the spec's "Add slice picker" note bullet and the test plan (edit)
- Review rounds: 1 (code and design approved, nits only)
- Coder model: sonnet
- Security: not needed (Sensitive: no)
- Design: APPROVE (note and list places nearly match Blizzard's icon popup, which uses the same border: content from -68,
  list from -97)
- Tests: note below the divider and subtitle, list starting where the note ends, for Gear and Toys, and back without a
  note; scroll bar now from 7 rows with a note. 5 fail with the old numbers. luacheck clean, busted 5565 passing, 0 pending
- Open nits:
  - `RingEditorAddPicker.lua:84`: the divider comment would read better next to `noteY` than above the "Layout" comment
  - `tests/ring_editor_spec.lua:2847`: the comment says the list starts "one note lower"; it starts where the note ends
- Pattern conflicts: none
- Unverified: the note in game. The divider's rows come from the public copy of the art, not from Forever's own
- Carry to test plan: retest C7, and C1 and C8
- For the user: the grey stays. The design review calls it a preference, not a readability problem. If it still looks
  faint in game, `GameFontHighlightSmall` (white, like the subtitle) is the Blizzard match
