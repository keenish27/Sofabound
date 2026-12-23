# Record: 040 T1: Thank players for long buffs, with the Social settings page
- Completed: 2026-12-23
- Files: `Sofabound/BuffThanks.lua`, `tests/buff_thanks_spec.lua` (new); `Sofabound/Sofabound.toc`, `Sofabound/SettingsData.lua`,
  `Sofabound/Ring.lua` (comment only), `.luacheckrc`, `CHANGELOG.md`, `README.md`, and in `tests/`: `wow_stubs.lua`, `stubs_spec.lua`,
  `static_spec.lua`, `settings_data_spec.lua`, `settings_window_spec.lua`, `tab_switch_spec.lua`, `ring_editor_spec.lua`,
  `rings_spec.lua` (edits)
- Review rounds: 1 (all three reviewers approved; nits and optional lows only)
- Coder model: opus (Sensitive: yes)
- Security: PASS (two optional lows, below)
- Design: APPROVE (one nit, below)
- Tests: 19 in `buff_thanks_spec.lua` for AC1-AC12, the Social page in the settings tests, new stubs checked against the export;
  luacheck clean, busted 5727 passing, 0 pending
- Decisions: nothing is thanked until the first `PLAYER_ENTERING_WORLD`; a player whose realm can't be read is skipped;
  `canaccesstable` is called without `pcall`, because it answers for its direct caller
- Open nits: `SettingsSelect.lua` `DrawSelect` ignores a refused `SetChoices`, so a later page with a select of a different length in
  the same row position would show the wrong choices (can't happen today); `BuffThanks.lua` makes up to two empty tables per event;
  the list of thanked players isn't pruned until reload
- For the user: there's no overall limit on emotes across different players, as the spec asks (security, low)
- Unverified: P1-P6 and AC13; that `GetPlayerInfoByGUID` returns nothing for pets and NPCs; that `IsGUIDInGroup` covers raids
- Carry to test plan: on Social, the label, "Not in My Group" and all four list rows show in full; the tooltip is fully on screen, with
  two white group names, and hides while the list is open; RB/LB and the mouse between Rings and Social leave no wrong control in the
  first row; the list opens with A and by click, with Gamepad UI on and off; Defaults > These Settings changes only this page
- Carry to test plan: README "whoever you have targeted" is wrong if P4 fails
- Carry to release: the user updates the CurseForge description by hand
