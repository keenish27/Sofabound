# Record: T1: Wait before thanking, with a Thank-You Delay setting
- Completed: 2026-12-27
- Files: Sofabound/BuffThanks.lua, Sofabound/SettingsData.lua, Sofabound/SettingsSelect.lua, Sofabound/WhatsNewNotes.lua, README.md, CHANGELOG.md,
  tests/buff_thanks_spec.lua, tests/settings_data_spec.lua, tests/settings_window_spec.lua, tests/tab_switch_spec.lua, tests/whats_new_spec.lua (all edits)
- Decision: `SettingsSelect.lua` wasn't in the task's files. Settings pages share their rows, and a `ChoiceBox` can't change its number of choices, so row 2 broke
  between Rings (2 choices) and Social (5). Each row now keeps one select per number of choices.
- Review rounds: 1 (no findings)
- Coder model: opus (Sensitive: yes)
- Security: PASS (no findings)
- Design: APPROVE (no findings)
- Tests: AC8-AC13 and the Rings/Social switch added, luacheck clean, busted 6340 passing, 0 pending
- Unverified: `PerformEmote` from a timer (D1, AC15); `LOADING_SCREEN_ENABLED` on Forever (`PLAYER_ENTERING_WORLD` also drops waiting thank-yous)
- Carry to test plan: switch Settings between Rings and Social, with LB/RB and with the mouse on row 2: only the right select shows, with its own list
- Carry to test plan: with thanking Off, Thank-You Delay is greyed and Down skips it; set to Everyone, its five-choice list opens fully inside the window
