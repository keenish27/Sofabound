# Record: 038 F2: Placing a ring with other windows open
- Completed: 2026-12-22
- Files: `WindowFocus.lua`, `RingEditorPlace.lua`, `RingEditorPlacePanel.lua`, `RingEditor.lua`, `wow_stubs.lua`, `window_focus_spec.lua`,
  `stubs_spec.lua`, `static_spec.lua`, `ring_editor_place_spec.lua`, `docs/client-facts.md`, the spec, the test plan (all edit)
- Review rounds: 3 (1: a closed parent or edit box could be put back, a pop-up or the Buy dialog could get the next A, a static check
  gap; 2: the refusal's wording; 3: all three reviewers passed. Two doc wording nits were fixed after round 3)
- Coder model: opus (Sensitive). Round 3 should have been Fable: Fable unavailable, ran on Opus
- Security: PASS (round 1's findings fixed)
- Design: APPROVE (refusal wording fixed)
- Tests: added parking, putting back, waiting, refusals, combat and each ending, plus static checks for the manager calls and `RunBinding`;
  luacheck clean, busted 5567 passing, 0 pending
- Decisions: the windows leave Blizzard's LT/RT list while placing (probe P4) and come back after. Pop-ups never leave it, so placing
  doesn't start while one is open. A window that takes focus while placing makes placing wait
- Open nits: if the Buy dialog is opened by mouse while placing and a fight then ends placing, A can be Buy Now right after the fight; the
  raid manager or objective tracker may be put back after closing while parked (B or View clears it); a hidden loot history entry left by
  its slash command blocks placing until View; an LT/RT icon may stay on a window parked beside a pop-up; no test for `Park`'s `Listen()`
  requirement; indirect writes such as `rawset` get past the static check
- Pattern conflicts: Blizzard's bind window ends when it loses focus; our placing waits and resumes (ui-designer recommends keeping ours)
- Known behavior: after a fight that ended placing, one of the open windows takes focus, so the first press may go to it (View frees it).
  View while placing probably shows Blizzard's red line about no window to focus
- Unverified: AC22 and K1-K11, above all the Auction House (risk accepted by the user, 2026-12-22), several windows at once, combat, taint
- Carry to release: add to `CHANGELOG.md` 0.11.0: "You can now place a ring on your action bar while other windows, like your bags, are open."
- Carry to the user: approve the `CLAUDE.md` wording at the end of `F2.md`. `CLAUDE.md` still allows only the two pop-up calls
