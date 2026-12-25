# Record: T2: Turn Stealth and forms off, and mount from a form
- Completed: 2026-12-25
- Files: Sofabound/RingForms.lua, tests/ring_forms_spec.lua (new); Sofabound/Ring.lua, Sofabound/Rings.lua, Sofabound/Sofabound.toc, .luacheckrc,
  tests/wow_stubs.lua, tests/stubs_spec.lua, tests/ring_spec.lua, tests/rings_spec.lua, tests/static_spec.lua, tests/camera_hold_spec.lua (edits)
- Review rounds: 1 (both approved)
- Coder model: opus (Sensitive: yes)
- Security: PASS (no findings)
- Design: not needed (UI: no)
- Decision: any name a text needs is requested when missing, not only the four listed IDs', so a late form name fills in by itself
- Tests: AC6-AC10 by flick and by A, in and out of combat, one pass with Blizzard's SecureHandlers.lua; luacheck clean, busted 6267 passing, 0 pending
- Open nits: a night elf druid in Shadowmeld may count as `[stealth]`, so Prowl's slice might do nothing then (`RingForms.lua:17`). One
  comment line in `Rings.lua` (631) isn't rewrapped.
- Unverified: T1, T2, F1 and G1, only checkable in game
- Carry to test plan: optional for a night elf druid: use the Prowl slice while in Shadowmeld, and note what happens.
