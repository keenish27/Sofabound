# Record: T2: Replace the window check with a ring editor check, and close on every controller button
- Completed: 2026-12-02
- Files: Sofabound/Rings.lua (edit), Sofabound/RingPress.lua (edit), .luacheckrc (edit),
  tests/rings_spec.lua (edit), tests/ring_press_spec.lua (edit), tests/ring_flyout_spec.lua (edit),
  tests/camera_hold_spec.lua (edit), tests/static_spec.lua (edit); docs: spec AC4 and T2.md "18 keys"
  corrected to 16 (the spec's table lists 16; both reviewers agreed it was a count typo)
- Review rounds: 1 (code review approved with nits; security PASS, one low docs note: the 16-key count, fixed)
- Coder model: opus (Sensitive: yes)
- Security: PASS (no findings above low)
- Tests: AC1 window signals (both styles, in and out of combat), AC2 editor check (timing, combat,
  bad modules, errors), AC3 static check, AC4 key list, AC5 each key closes on release, held-at-open
  and trigger-bar cases; window-based closers in other tests replaced. luacheck clean, busted 4515
  passing, 0 pending
- Open nits: `Run(seconds)` helper duplicated in two describe blocks of tests/rings_spec.lua;
  `CheckEditor` turns `checkPresses` off whatever `ns.Ring.CloseAll()` returns (harmless: combat is
  checked first); spec line 66 says the table is "every gamepad button name in Blizzard's export"
  but PAD5, PAD6, PADPADDLE1-4, PADSYSTEM and PADSOCIAL also exist (they never close a ring)
- Unverified: each of the 16 buttons still does its normal action and closes the ring in game (AC5);
  bags, panels and the map no longer close a ring (AC1); the editor check in game (AC2)
- Not in the plan: `.luacheckrc` gained a `tests/stubs_spec.lua`-only `read_globals` entry for
  `GetUIPanel` and `IsAnyBagOpen`, so the untouched stub tests still lint
- Carry to test plan: 16 keys close the ring (not 18); the other pad keys listed above don't
