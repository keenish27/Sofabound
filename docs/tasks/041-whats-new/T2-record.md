# Record: T2: Open it by itself once after an update
- Completed: 2026-12-23
- Files: `Sofabound/WhatsNewLogin.lua`, `tests/whats_new_login_spec.lua` (new); `Sofabound/WhatsNew.lua`, `Sofabound.toc`, `.luacheckrc`,
  `tests/wow_stubs.lua`, `tests/stubs_spec.lua`, `tests/ring_editor_spec.lua`, `tests/tab_switch_spec.lua` (edit)
- Review rounds: 2 (1: opening closed a ring in use, and a retry could open it behind a zoning loading screen; both fixed. 2: approved by all three)
- Coder model: opus (Sensitive: yes)
- Security: PASS (one low finding fixed, one low left open below)
- Design: APPROVE (no code findings to fix)
- Tests: `whats_new_login_spec.lua` added; luacheck clean, busted 5828 passing, 0 pending
- Decision: it also waits while a ring is open (coordinating session, 2026-12-23, to confirm with the user). In the spec's "Edge cases"
- Open nits: `PLAYER_ENTERING_WORLD` clears `loading`, so if the login's loading screen lasts more than 2 seconds after it, the window opens
  behind it and the greyed second can run out unseen; the comment above the loading-screen events overstates this. Fix if seen in game:
  restart `Wait(FIRST_TRY)` at the login's first `LOADING_SCREEN_DISABLED`
- Unverified: W1; the order of the loading-screen events at login; whether `OnHide` runs while the UI unloads
- Carry to T3: `WhatsNew.SettingsChanged()` exists for the checkbox. `WhatsNew.Close()` counts as the player closing it; `Open()` with no
  argument has no greyed second
- Carry to test plan: W1 on a cold login and on `/reload`: the window appears after the loading screen, with Close grey for about a second,
  also while mashing A. One fresh A closes it. Then A jumps, LT/RT reach the action bar, no "Interface action failed"
- Carry to test plan: `/reload` and `/logout` with it open: it opens again. Not through the game menu, which closes it as seen
- Carry to test plan: it comes back after a fight with Close grey again, also with the loot window open. A ring opened within 2 seconds of login
  stays usable, and the window opens after it closes
- Carry to test plan: LT/RT away and back in the first second: no icon until it ends. Gamepad UI off: grey, then normal, no icon
