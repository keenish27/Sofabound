# Record: 033 F2: Changing action bars with LB+RB and the D-pad while placing
- Completed: 2026-12-14
- Files: `Sofabound/RingEditorPlace.lua`, `RingBarReader.lua` (edit); `tests/ring_editor_place_spec.lua`,
  `ring_bar_reader_spec.lua`, `static_spec.lua`, `stubs_spec.lua`, `wow_stubs.lua` (edit); `docs/client-facts.md`, the spec
  (behavior 17, AC7 b, AC14, P11) and the test plan (edit)
- What changed: D-pad left and right are let go while Blizzard's Shortcuts bar (LB+RB) is the active bar, checked every frame,
  and taken back once it isn't and both are up. The other 6 keys stay bound. Nothing calls Blizzard's paging
- Review rounds: 1 (both reviewers passed the code; doc wording nits fixed afterwards)
- Coder model: opus (Sensitive: yes)
- Security: PASS (one low finding, the one-frame gap below)
- Design: not needed (UI: no)
- Tests: letting go and taking back, the other 6, every other bar, endings, clean restarts and lockdown; the reader's bad values;
  the static word list; luacheck clean, busted 5598 passing, 0 pending
- Open nits: a one-frame gap at each change. D-pad left or right pressed in the same frame as LB+RB can still give the red line.
  Pressed within a frame of letting go of LB+RB, it can use that slot's ability. The in-game probe had the same gap, and
  closing it would need a hook on Blizzard's input code
- Pattern conflicts: none
- Unverified: that the fix pages the bar in game; D-pad left and right on a new page after being taken back; Blizzard's setting
  that makes LB/RB toggles; a stance bar that replaces the Top bar (from the export, LB+RB doesn't page there, in play either)
- Carry to test plan: retest D2, D3, D4, D5, D10 and E4 (the F2 table at the end of the plan)
- Carry to release: none
