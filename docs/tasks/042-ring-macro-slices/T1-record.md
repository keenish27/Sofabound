# Record: T1: Read macros and save macro slices
- Completed: 2026-12-24
- Files: `Sofabound/RingMacros.lua`, `tests/ring_macros_spec.lua` (new); `Sofabound.toc` (file line), `RingData.lua`, `RingDisplay.lua`,
  `tests/ring_data_spec.lua`, `tests/ring_display_spec.lua`, `tests/ring_flyout_tooltip_spec.lua`, `tests/static_spec.lua` (edit)
- Review rounds: 1 (approved by both)
- Coder model: opus (Sensitive: yes)
- Security: PASS (one low finding, carried to T2)
- Design: not needed (UI: no)
- Tests: `ring_macros_spec.lua` added, macro cases in four specs; luacheck clean, busted 5893 passing, 0 pending
- Decisions: a macro is read again by name and text, not name alone, so a shifted index can't reuse another's ring check. Unreadable text:
  not listed or resolved, since it might open a ring. Any unreadable name: `ActionValue` gives the index
- Open nits: `RingMacros.List` can mix old and new data for one call if macros change with no `Reset`
- Unverified: M1-M5 (accepted untested)
- Carry to T2: two notes on `AddEntry`, one on unreadable counts, one on stale comments
- Carry to T3: two notes on `List` and `AtIndex`
