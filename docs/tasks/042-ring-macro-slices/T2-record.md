# Record: T2: Run macro slices by flick, and keep them current
- Completed: 2026-12-24
- Files: `Sofabound/Ring.lua`, `Rings.lua`, `RingMacros.lua`, `RingFlick.lua`, `tests/wow_stubs.lua` and the specs `stubs`, `ring`, `ring_flick_button`,
  `rings`, `ring_flick`, `ring_macros`, `static`, `camera_hold` (edit)
- Review rounds: 1 (approved by both)
- Coder model: opus (Sensitive: yes)
- Security: PASS (no findings; T1's low finding on unreadable counts is fixed)
- Design: not needed (UI: no)
- Tests: macro cases in all of those specs; new snippet fingerprints, with `UndoMacro` proving only the macro lines were added; luacheck clean, busted
  5925 passing, 0 pending
- Open nits: a macro changed and changed back during combat still rebuilds the ring when combat ends, which closes an open ring. Pets already do this
- Unverified: AC12 (M1, M2, M5); whether `UPDATE_MACROS` fires during `EditMacro` or after it
- Carry to T3: four notes on the option function, `AddEntry`, drops and `UPDATE_MACROS`
- Carry to test plan: after changing a macro in combat, the ring uses the new version once combat ends
