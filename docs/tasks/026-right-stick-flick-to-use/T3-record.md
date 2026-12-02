# Record: T3: Show the remembered aim while a direction is held, and add the 0.9.2 notes
- Completed: 2026-12-02
- Files: Sofabound/RingDisplay.lua (edit), Sofabound/RingFlyout.lua (edit, comments only),
  tests/ring_display_spec.lua (edit), tests/ring_flyout_spec.lua (edit), tests/static_spec.lua (edit:
  one exact `ALIAS_LINES["RingDisplay.lua"]` entry for the call-time `ns.Ring.GetFlickAim` lookup, not
  in the task's file list), CHANGELOG.md (edit), README.md (edit)
- Review rounds: 1 (code review APPROVE, security PASS; nits only)
- Coder model: opus (Sensitive: yes)
- Security: PASS (no findings beyond one low test nit)
- Tests: 29 added (22 display, 7 flyout: remembered aim, lost release, empty slot, reopen, matches
  what the release uses, no attribute writes in and out of combat, 12 junk/missing/raising fallbacks,
  secret value, call-time lookup); luacheck clean, busted 4702 passing, 0 pending
- Open nits: README.md:13-14 "While it's on, Sofabound turns on ... GamePadStickAxisButtons" omits
  "and Controller item rings is on" (the CHANGELOG states it); tests/ring_display_spec.lua:859-862
  sets `_G.issecretvalue` and resets it only on the last line (no after_each restore; older tests do
  the same).
- Unverified: what the player sees while holding a direction (AC13).
- Carry to test plan: while a key is held, the highlight shows the remembered `flick-aim`, but a
  second tap uses the live stick (spec sections 5 and 6): hold a direction, rotate without
  recentering, tap, and note which entry is used (AC13/AC15). A remembered empty slot shows no ring
  highlight and the flyout's greyed indicator.
