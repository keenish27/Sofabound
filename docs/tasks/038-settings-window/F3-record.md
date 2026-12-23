# Record: 038 F3: Sofabound in Blizzard's addon menu
- Completed: 2026-12-22
- Files: `MinimapButton.lua`, `Sofabound.toc`, `.luacheckrc`, `minimap_button_spec.lua`, `static_spec.lua`, `wow_stubs.lua`, `CLAUDE.md`,
  `README.md`, `docs/client-facts.md`, specs 037 and 038, the test plan (all edit)
- Review rounds: 2 (1: addon code approved by all three; a changelog line and README wording for controllers; 2: docs only, targeted check)
- Coder model: opus (Sensitive)
- Security: PASS (no findings)
- Design: APPROVE (README controller wording fixed; changelog line carried to release)
- Tests: added the entry's clicks, refusals, setting off and no `Minimap`, and a static check for the one global function; luacheck clean,
  busted 5510 passing, 0 pending
- Decisions: probe P3 passed in game before the fix was finished. The entry has no tooltip: it would need two more globals. Settings by
  right-click is mouse only, because Blizzard's menu gives the controller only A and B
- Unverified: AC20 (J1-J6): Sofabound's own entry and its icon in the menu
- Carry to release: add to `CHANGELOG.md` 0.11.0, after the minimap button's line: "New: Sofabound is in Blizzard's addon menu on the minimap.
  Choose it to open or close the ring editor, or right-click it with the mouse for the settings. It stays there with Minimap Button off."
