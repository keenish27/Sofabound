# Record: F1: Mashing A at login closes What's New before it can be read
- Completed: 2026-12-23
- Files: `Sofabound/WhatsNew.lua`, `WhatsNewLogin.lua`, `WindowKeys.lua`, `tests/whats_new_login_spec.lua`, `tests/window_keys_spec.lua`,
  `README.md`, the spec and the test plan (edit)
- Review rounds: 1 (approved by all three)
- Coder model: opus (Sensitive: yes)
- Security: PASS (no findings)
- Design: APPROVE (no findings)
- Tests: guard, loading-screen and `onTouch` tests added; luacheck clean, busted 5862 passing, 0 pending
- Open nits: `GUARD_KEYS` in `WhatsNew.lua` repeats the A and B keys of `BINDINGS`. If the login's loading screen lasts over about 3 seconds
  after `PLAYER_ENTERING_WORLD`, a single fresh A behind it could still close the window unseen, if the client delivers presses then
  (unknown). Look there first if A1 or B1 fails again
- Unverified: W2, `LOADING_SCREEN_DISABLED` at login and reload (risk accepted by the user, 2026-12-23)
- Carry to test plan: A1, A3, B1, B1a and B1b first
