# Record: T3: Make a second tap only close the ring
- Completed: 2026-12-25
- Files: Sofabound/Ring.lua; RingDisplay.lua, RingFlyout.lua, RingHint.lua (comments) (edits); tests/camera_hold_spec, ring_bar_watch_spec,
  ring_commands_spec, ring_display_spec, ring_flick_button_spec, ring_flick_spec, ring_flyout_spec, ring_press_a_spec, ring_press_spec, ring_spec,
  rings_spec, static_spec (edits)
- Review rounds: 1 (approved; the code reviewer's ten mutations were all caught)
- Coder model: opus (Sensitive: yes)
- Security: PASS (no findings)
- Design: not needed (UI: no)
- Tests: AC2 for every kind, mode and display, in and out of combat; luacheck clean, busted 6145 passing, 0 pending
- Tests deleted, and what still proves each (`ring_spec` unless named):
  - Second tap at an item slice: `ring_press_a_spec` "each kind once, on the press only"
  - Three entries, slot 2 uses slice 2: the angle sweep, now with A
  - Text check of the slice-count guard: the angle sweep and "A on each empty slot"
  - Three "refused open tap clears…" tests, and the tap half of three down-click tests: "a tap never summons, dismounts or performs…"
  - Three macro second-tap tests: that behavior is gone. `ring_press_a_spec` covers a tap on a macro, and A on a missing one
  - `PRE_CLICK_SNIPPET`'s "only gained" history: the test that the open path is T1's
  - The tap case in `ring_flick_button_spec`'s "no macro is left": `ring_press_a_spec`'s second-tap tests
- Open nits (comments): `Ring.lua:96-97` has some history in it. `Ring.lua:109-110` says flick and A can run macros, which stays untested until the in-game test
  (042 M1, 043 N2).
- Unverified: the second tap in game, with the ring's macro on a real bar button
- Carry to T4 and the test plan: added to T4's file and the index.
