# Record: T9: Draw the Mount Journal rows and "In Ring", and update the README
- Completed: 2026-12-13
- Files: Sofabound/RingEditorAddPicker.lua, RingEditor.lua (a comment, and two unused exports dropped), README.md,
  tests/ring_editor_spec.lua, tests/ring_editor_scroll_spec.lua (edits)
- Review rounds: 2
  - Round 1: addon code and design approved. README: the closing rule for a trigger held when a ring opens was lost with the
    0.9.2 section, and a tip contradicted it. Fixed, with small README wording and test nits.
  - Round 2 (targeted, README and tests only): approved
- Coder model: sonnet
- Security: not needed (Sensitive: no); the code review found nothing security-relevant
- Design: APPROVE (README wording nits fixed)
- Tests: added for the row art, sizes, count, greyed look, reused rows, focus on an "In Ring" row and the missing-atlas
  fallbacks. Scroll numbers changed for 46 px rows; the one-line name test became two lines. luacheck clean, busted 5561
  passing, 0 pending
- Open nits: the spec's Art table doesn't give the stack count's look on an "In Ring" row (the code fades it to 0.25 with the icon)
- Pattern conflicts: none
- Unverified: the rows' look in game
- Carry to test plan: in the index, "Notes for the test plan"
- Carry to release: the CurseForge description needs the README changes pasted by hand
