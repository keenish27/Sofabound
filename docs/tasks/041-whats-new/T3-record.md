# Record: T3: Add Settings' General page, with the way back from What's New
- Completed: 2026-12-23
- Files: `Sofabound/SettingsData.lua`, `SettingsState.lua`, `SettingsWindow.lua`, `WhatsNew.lua`, `README.md`, `CHANGELOG.md`, and the specs
  `settings_data`, `settings_state`, `settings_window`, `settings`, `minimap_button`, `rings`, `whats_new`, `window_focus` (edit)
- Review rounds: 1 (approved by all three)
- Coder model: opus (Sensitive: yes)
- Security: PASS (no findings)
- Design: APPROVE (no findings)
- Tests: the General page, going back, and page counts and indexes updated; luacheck clean, busted 5847 passing, 0 pending
- Decision: the way back is kept in What's New's per-opening table, which every close drops, instead of being cleared in OnHide
- Open nits: the README tip about LT and RT doesn't name What's New
- Unverified: AC6's red refusal from the button is hardly reachable, because combat closes Settings first
- Carry to test plan: Settings > General > What's New with A, then B: the arrow, band and glow are on the What's New row, the footer reads
  Select / Category / Back, and LT/RT focus is on Settings. Repeat with A, and with a mouse click on Close
- Carry to test plan: the same from the ring editor, then B twice: the editor returns on the same ring
- Carry to test plan: the same with Enable Gamepad UI off: no arrow, glow or footer, and the buttons work
- Carry to test plan: "Open What's New" fits its button, and the tooltips beside the General rows look right
- Carry to release: update the CurseForge description by hand
