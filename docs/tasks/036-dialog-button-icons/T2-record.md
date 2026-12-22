# Record: T2: Put the A and B icons on the Auction House Buy dialog's buttons
- Completed: 2026-12-22
- Files: Sofabound/AHBuyConfirm.lua, README.md, CHANGELOG.md, .luacheckrc (three globals only the footer read),
  tests/ah_buy_confirm_spec.lua, tests/wow_stubs.lua (all edit)
- Review rounds: 1 (code approved with two nits, security passed)
- Coder model: opus (Sensitive: yes)
- Security: PASS (no findings)
- Design: not needed (UI: no); the code reviewer checked the measurements
- Tests: footer cases turned into icon cases; every method looked up on Blizzard's buttons and text is recorded and limited to
  five reads. The stub's Buy dialog buttons now use `UIPanelButtonTemplate` at 120 x 22, as in the export. luacheck clean,
  busted 5377 passing, 0 pending
- Open nits: README "What it does", buy confirmation: "they" in "show when they work" is ambiguous; one `.luacheckrc`
  comment wraps mid-sentence
- Unverified: AC10 and D1, in game
- Carry to test plan: AC10 first, after `/reload`. Okay shows only when the price is unavailable; check its A icon if it comes up
- Carry to test plan: if D1 passes, add it to `docs/client-facts.md`, "Auction house"
