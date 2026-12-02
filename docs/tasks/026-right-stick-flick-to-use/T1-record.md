# Record: T1: Add the flick option, keep GamePadStickAxisButtons on while flick is active, and set `flick-enabled`
- Completed: 2026-12-02
- Files: Sofabound/RingFlick.lua (new), Sofabound/Ring.lua (edit), Sofabound/Rings.lua (edit),
  Sofabound/Settings.lua (edit), Sofabound/Sofabound.toc (edit), .luacheckrc (edit),
  tests/ring_flick_spec.lua (new), tests/wow_stubs.lua (edit), tests/settings_spec.lua (edit),
  tests/static_spec.lua (edit), tests/stubs_spec.lua (edit), tests/ring_editor_spec.lua (edit),
  tests/tab_switch_spec.lua (edit)
- Review rounds: 2 (round 1: code review raised a `risk` that the CVar could be read or written
  before the client loads CVars, and a nit that the flick row didn't check its setting; fixed by
  skipping the CVar while `C_CVar.AreCVarsLoaded()` isn't true, refreshing on `VARIABLES_LOADED`,
  and checking the row's setting. Round 2: both reviewers approved.)
- Coder model: opus (Sensitive: yes)
- Security: PASS (no findings in either round)
- Tests: added ring_flick_spec.lua (57 tests), settings, stubs and static checks (`C_CVar` only in
  RingFlick.lua, pinned lines); luacheck clean, busted 4591 passing, 0 pending
- Open nits: `flickCVarRestore` is account-wide; if `GamePadStickAxisButtons` is stored per
  character, one character's saved value could be restored on another (default "0", minor).
  Saved values longer than 32 characters are treated as junk (coder's choice, reviewed OK).
- Unverified: CVar load timing on Forever (when `AreCVarsLoaded()` turns true on a fresh login);
  that the "1" survives zoning; per-account or per-character storage of the CVar.
- Carry to test plan: fresh login (full logout, not only /reload) with the CVar at "0": it reads
  "1" after login and `SofaboundDB.flickCVarRestore` is "0". With the CVar at "1" before Sofabound
  ever touched it, nothing is saved. After a portal or instance loading screen the CVar is still
  "1". `/dump C_CVar.GetCVarInfo("GamePadStickAxisButtons")` to see how it's stored. Turning
  "Controller item rings" off also restores the CVar (AC16).
- Carry to T2: `Ring.SetFlickEnabled(enabled)` sets header attribute `flick-enabled` (wanted value
  starts false; EnsureHeader applies it). `RingFlick.Refresh` runs on init, VARIABLES_LOADED,
  PLAYER_ENTERING_WORLD, PLAYER_REGEN_ENABLED (pending), the option and Rings' on/off changes.
  Static check pins Ring.lua's `flick-enabled` lines in spec 023 AC30 `NAME_LINES`.
