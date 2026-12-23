# Record: T6: Switch every entry point to the window and remove the old Options page
- Completed: 2026-12-22
- Files: Sofabound/Settings.lua, MinimapButton.lua, .luacheckrc (edit); comments only in Sofabound/AHBuyConfirm.lua, AHSearchShortcuts.lua,
  RingData.lua, RingEditor.lua, RingEditorStyle.lua, RingFlick.lua, RingFlyout.lua, Rings.lua, StickScrollWindows.lua, TabSwitch.lua,
  TabSwitchWindows.lua (edit); tests/settings_spec.lua (rewritten), minimap_button_spec.lua, ring_data_spec.lua, ring_editor_spec.lua,
  ring_editor_split_spec.lua, ring_flick_spec.lua, rings_spec.lua, settings_window_spec.lua, static_spec.lua,
  stick_scroll_settings_spec.lua, wow_stubs.lua (edit)
- Review rounds: 2
  - Round 1: the taint warning above `HideUIPanel(SettingsPanel)` was lost, and comments in five files still named the old page. Fixed.
    Also added: the minimap icon's pressed look for right-click, like Blizzard's minimap buttons.
  - Round 2: no findings.
- Coder model: opus (Sensitive: yes)
- Security: PASS (no findings)
- Design: APPROVE (the right-click pressed look fixed)
- Tests: the old page's tests removed or moved (the reviewer compared the old and new lists); luacheck clean, busted 5442 passing, 0 pending
- Decisions: if the button row can't be built, there's no Options page at all, because it would be empty.
- Open nits:
  - `tests/wow_stubs.lua:6254-6410`: the fake add-on setting, proxy setting, checkbox, header and `OpenToCategory` are used only by
    `stubs_spec.lua` now. They could be trimmed; keep the `settings` record.
- Pattern conflicts: the minimap tooltip's title "Sofabound" is gold like its other lines. Blizzard mostly uses a white title, and so do
  the Settings window's tooltips. Suggested as a small separate cleanup.
- Unverified: everything under "Carry to test plan"
- Carry to test plan:
  - The Options row's label and button fit, the D-pad reaches the button and A presses it. Options closes, Settings opens with focus in the
    category list, and no Blizzard cursor is left behind.
  - Pointing at the Options row shows a small tooltip with only the row's name. That's Blizzard's own, not a failure.
  - The four-line minimap tooltip stays on screen with the button at different places around the minimap.
  - Holding right-click shifts the minimap icon like left-click does, and it returns on release, also off the button. In combat, right-click
    shows the red text.
  - Drag the minimap button in combat, then use an ability (S3's open part).
