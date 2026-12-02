# Record: T1: Remove bumper paging between rings and simplify the ring session
- Completed: 2026-12-02
- Files: Sofabound/Ring.lua (edit), Sofabound/Rings.lua (edit), Sofabound/RingDisplay.lua (edit, comment),
  Sofabound/RingFlyout.lua (edit, comment), README.md (edit), tests/ring_spec.lua (edit),
  tests/rings_spec.lua (edit), tests/static_spec.lua (edit), tests/settings_spec.lua (edit),
  tests/ring_bar_watch_spec.lua (edit), tests/camera_hold_spec.lua (edit), tests/ring_press_spec.lua (edit)
- Review rounds: 1 (code review approved with test nits only; security PASS, no findings)
- Coder model: opus (Sensitive: yes)
- Security: PASS (no findings)
- Tests: added AC6 unit and static checks, AC7 LB/RB checks (both styles, in and out of combat),
  single-ring session and close-path tests, "undo" fingerprint tests for the three changed snippets,
  press-check opening exception after reopen or another ring; paging tests adapted or removed.
  luacheck clean, busted 4436 passing, 0 pending
- Open nits: the "ring outside the session only hides" test runs `_ring-close` on a ring that was
  never shown (show it first to prove the hide); stray blank lines after the pet and mount summon
  tests in tests/ring_spec.lua; tests/camera_hold_spec.lua:692 inline comment doesn't mention spec 025
- Unverified: in game, LB and RB now do their normal action with a ring open (AC7, both styles)
- Carry to T2: after T1, LB and RB are unbound in a ring and don't close it; `StartPresses` always
  passes `opening = true` (no other ring can be shown when a watcher's OnShow runs)
