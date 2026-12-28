# Record: T2: Add Don't Show After Updates to the What's New window
- Completed: 2026-12-27
- Files: Sofabound/WhatsNew.lua, Sofabound/WhatsNewLogin.lua, Sofabound/WindowParts.lua, Sofabound/SettingsWindow.lua, Sofabound/SettingsData.lua, README.md,
  CHANGELOG.md, tests/whats_new_spec.lua, tests/whats_new_login_spec.lua, tests/settings_data_spec.lua, tests/settings_window_spec.lua (all edits)
- Decisions: the hover band also shows while the checkbox is greyed, as on Settings' greyed rows. The label is always 251 wide, and the mouse area follows its text.
- Review rounds: 1 (one nit)
- Coder model: opus (Sensitive: yes)
- Security: PASS (no findings)
- Design: APPROVE (one nit)
- Tests: AC1-AC7 added or extended to X, luacheck clean, busted 6355 passing, 0 pending
- Open nits: `Sofabound/WhatsNew.lua:30` and `:275-278` repeat the hover band's colour and setup from `SettingsWindow.lua`. A shared `WindowParts.NewRowBand(parent)` would keep them the same.
- Unverified: X in a window that opened by itself (D2); the real look (label width, 24x23 box, X icon by the border)
- Carry to test plan: the X icon is clear of the window's border and the box, on the controller in use; the greyed tick is readable during the wait
- Carry to test plan: the label fits on one line without "...", and the hover band fits around the box and label
