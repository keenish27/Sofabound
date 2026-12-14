# Record: 033 F5: The Toys note in the Add slice picker has an odd character
- Completed: 2026-12-14
- Files: `Sofabound/RingPicker.lua` (edit); `tests/ring_picker_spec.lua`, `ring_editor_spec.lua`, `static_spec.lua` (edit);
  `docs/client-facts.md`, spec 015 (the quoted wording) and the test plan (edit)
- Review rounds: 1 (both approved)
- Coder model: sonnet
- Security: not needed (Sensitive: no; the code review found nothing security-relevant)
- Design: APPROVE (no findings to fix)
- Tests: the note's exact text; a static check that string literals hold only ASCII, the middle dot and the plus-minus, with
  planted arrows. Three tests failed with the arrow put back. luacheck clean, busted 5601 passing, 0 pending
- Open nits: the comment at `tests/static_spec.lua:5254` says the font draws no arrows; only U+2192 was seen to fail
- Pattern conflicts: the note and the `/sofa` message say "Collections > Toys", but Blizzard names that tab with its `TOY_BOX`
  text. Recommended: keep. If changed, change both together, after `/dump TOY_BOX` and `/dump COLLECTIONS` in game
- Unverified: how the note looks in game. That the font lacks the arrow is likely, not proven
- Carry to test plan: retest the Toys part of C7
- Carry to release: none
