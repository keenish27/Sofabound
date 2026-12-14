# Record: T1: Change the Sell placement into a cursor jump
- Completed: 2026-12-14
- Files: Sofabound/AHSellPlace.lua, Sofabound/Settings.lua, .luacheckrc, tests/ah_sell_place_spec.lua,
  tests/static_spec.lua, tests/settings_spec.lua, tests/ah_buy_confirm_spec.lua (all edit)
- Review rounds: 2
  - Round 1: security PASS; code review found one outdated header comment in `Settings.lua`. Fixed.
  - Round 2 (full re-review): code APPROVE, security PASS.
- Coder model: opus (Sensitive: yes)
- Decisions: if a price panel's item can't be read at the jump, no watch starts, so an old item can't look new. The
  watch also ends if any of the jump's own conditions fail when the new item is seen.
- Security: PASS (one low `test` finding, carried to T2)
- Design: not needed (UI: no)
- Tests: jump, watch and each way it ends, setting row, banned-calls check; luacheck clean, busted 5612 passing, 0 pending
- Open nits: the stub switch `clearCursorKeepsItem` is now used only by its own stub tests
- Unverified: this module in game (the moves passed as probe U1); jumping to the WoW Token panel's slot
- Carry to T2: in T2.md, "Notes from T1"
- Carry to T6: check that the README and CHANGELOG don't still describe the old placement
- Carry to test plan: in the index, "Notes for the test plan"
