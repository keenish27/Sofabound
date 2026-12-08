# Record: T2: Play a picked emote from the ring and flick buttons
- Completed: 2026-12-08
- Files: Sofabound/Ring.lua (edit), .luacheckrc (edit), tests/wow_stubs.lua, tests/stubs_spec.lua,
  tests/static_spec.lua, tests/ring_spec.lua, tests/ring_flick_button_spec.lua,
  tests/ring_display_spec.lua, tests/ring_flyout_spec.lua, tests/camera_hold_spec.lua (edit)
- Review rounds: 1 (code-reviewer approved, security-reviewer passed; one nit)
- Coder model: opus (Sensitive: yes)
- Security: PASS (no findings)
- Design: not needed (UI: no)
- Tests: added/updated as above, luacheck clean, busted 5281 passing, 0 pending
- Open nits:
  - `Ring.lua:555-556` vs `:1096-1097`: the ring and flick PostClick `or` chains list
    `PerformPickedEmote` and `DismountPickedMount` in different orders. No behavior change (the snippet
    sets only one of `mount-id` and `emote-token` per click).
  - `PerformEmote` returns a boolean `success` (export `ChatInfoDocumentation.lua:451-467`); the task's
    "restricted" result test uses `false`.
- Unverified: emotes by second tap and by flick, in and out of combat (P1 used a macro `/click`; the flick
  case is treated as the same, see the index's Gaps).
- Carry to test plan: AC7 must play an emote by flick **in combat**, with `/reload` before each try, and
  check for no failed-action message; also the faction cheer swap on a character of each faction if
  available.
