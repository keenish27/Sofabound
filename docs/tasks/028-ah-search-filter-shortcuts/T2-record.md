# Record: T2: Add the "Search and Filter shortcuts" checkbox and the 0.9.3 notes
- Completed: 2026-12-07
- Files: Sofabound/Settings.lua (edit), tests/settings_spec.lua (edit), CHANGELOG.md (edit),
  README.md (edit)
- Review rounds: 1 (approved first round; one docs nit)
- Coder model: opus (Sensitive: yes)
- Security: PASS (no findings)
- Tests: new settings block (placement after the quantity picker and before the stick master, no
  parent, registration args, saved value and same-table binding, callback spy, end to end with T1's
  fake AH, combat with lockdown, missing module, bad saved values); existing row counts and order
  tests updated for the extra row. luacheck clean, busted 5122 passing, 0 pending.
- Open nits: README's permanent "What it does" list has no entry for this feature (only the "New in
  0.9.3" bullet, which AC10 asks for). Suggested: after the quantity picker bullet, "**Auction House
  search and Filter shortcuts.** On the Buy tab, press Select to jump to the search box or Start to
  move the cursor to Filter. You can turn this off in the settings."
- Unverified: AC9 (in game, out of combat: opening our Options page in combat already gives
  "Interface action failed", an older open issue).
- Carry to test plan: change the setting out of combat; check AC9 (off stops both shortcuts and hides
  the icons without a reload, on brings them back).
