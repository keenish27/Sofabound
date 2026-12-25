# Record: T1: Show spell cooldowns in combat
- Completed: 2026-12-25
- Files: Sofabound/RingDisplay.lua, Sofabound/RingFlyout.lua, tests/wow_stubs.lua, tests/stubs_spec.lua, tests/ring_display_spec.lua,
  tests/ring_flyout_spec.lua (edits)
- Review rounds: 1 (both approved)
- Coder model: opus (Sensitive: yes)
- Security: PASS (no findings)
- Design: not needed (UI: no)
- Tests: AC1-AC5 in both styles, with values that raise if compared or calculated with; luacheck clean, busted 6161 passing, 0 pending
- Open nits: the comment on `CheckCooldowns` says it never starts a swipe or grey, but the redraw it triggers re-reads every slice
  (`RingDisplay.lua:936`). `ReadCooldown` repeats the `IsPlainFalse` helper (`RingDisplay.lua:185`).
- Unverified: C1, C2, C3 and G2, only checkable in game
- Carry to test plan: in the C1 test, watch for "Interface action failed" too: a `pcall` can't hide a blocked action.
