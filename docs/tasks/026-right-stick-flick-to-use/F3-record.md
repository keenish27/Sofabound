# Record: 026 F3: Pushing the right stick closes Blizzard's gamepad spell flyout
- Completed: 2026-12-05
- Files: Sofabound/Ring.lua (edit), Sofabound/RingFlick.lua (edit), Sofabound/Settings.lua (edit),
  tests/ring_flick_spec.lua (edit), tests/static_spec.lua (edit), tests/stubs_spec.lua (edit),
  tests/settings_spec.lua (edit), tests/tab_switch_spec.lua (edit), tests/wow_stubs.lua (edit),
  docs/specs/026-right-stick-flick-to-use.md (edit), docs/test-plans/026-right-stick-flick-to-use.md (edit),
  docs/tasks/026-right-stick-flick-to-use/F2.md (edit), F3.md (edit), CLAUDE.md (edit)
- Review rounds: 2 (round 1: code review asked for the option tooltip to stop saying the setting is on
  "while this is checked" (spec section 1 text changed to "while a ring or flyout is open"), plus nits:
  xpcall instead of pcall in the hook, write back the read value if the kick's "1" fails, watched-bar and
  Flyout-style close-path tests; security low: fingerprint the hook's text in AC30's static check. All
  fixed. Round 2: both approve.)
- Coder model: opus (Sensitive: yes)
- Security: PASS (round-1 low finding fixed)
- Tests: ring_flick_spec rewritten for "on only while a ring is open" (open/close/every close path in
  and out of combat, failed writes, junk values, reload/crash restore, hook errors reported); stub
  `Frame:SetAttribute` runs `OnAttributeChanged` insecurely; static AC30 whitelist reviewed. luacheck
  clean, busted 4769 passing, 0 pending
- Design notes: the header stays inside Ring.lua (spec 023 AC30), so RingFlick reads it through two new
  read-only functions, `Ring.IsSessionOpen` and `Ring.IsFlickEnabled`, instead of reading the header.
- Open nits: `geterrorhandler` used as a global at Ring.lua:486 (other files cache it as a local); test
  name at ring_flick_spec.lua:612 says "changes" but the hook fires on every set of `opener-index`;
  SessionChanged sets the CVar even if the `ring-flick` frameref is missing (harmless, accepted).
- Unverified: the built code in game (the probe proved the same mechanism); the "0" then "1" toggle from
  the hook when the CVar already reads "1" (each half is confirmed separately); F2 replaced by this.
- Carry to test plan: "Retest after F3" in the plan's Results (cold start + first flick, Blizzard flyout
  with the ring closed in and out of combat, A1/A6/A10, B, C, D (rewritten), E (rewritten), F1-F6).
  The `SofaboundProbe` test addon can be removed after that retest.
- Carry to release: README "New in" / "Removing Sofabound" wording and the CHANGELOG entry still say the
  setting stays on while flick is on; it's now on only while a ring or flyout is open, and back to the
  player's value otherwise (unless the game closed with a ring open; the next login restores it).
- Carry to F2: once F3 passes the cold-start retest, set F2 `confirmed` and delete `wip/026-f2` (don't merge).
