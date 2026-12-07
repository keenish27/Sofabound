# Record: T2: Add the "Place cursor item on Sell" checkbox and the 0.9.3 notes
- Completed: 2026-12-07
- Files: Sofabound/Settings.lua (edit), tests/settings_spec.lua (edit), CHANGELOG.md (edit),
  README.md (edit)
- Review rounds: 1 (code review APPROVE, security PASS; nothing to fix)
- Coder model: opus (Sensitive: yes)
- Security: PASS (no findings)
- Tests: new settings_spec block for the row (order, no parent, saved table, callback, end to end with
  T1's stubs, module missing, bad saved data); existing count/order tests updated; luacheck clean,
  busted 5214 passing, 0 pending
- Decisions: adding the row pushed `Build` in Settings.lua past Lua 5.1's 60-upvalue limit, so the
  existing module/saved-table lookups moved into a local `GetRowTables()` called first in `Build`
  (same order, same no-page errors; both reviewers confirmed no behaviour change). `Build` is at 52
  upvalues; the next row should keep an eye on it.
- Open nits: CHANGELOG 0.9.3 line says "the game says why" for an unauctionable item; seen in game only
  for soulbound items.
- Unverified: AC9 in game (setting off, nothing placed); the new row on the Options page in combat
  (same known open issue as the other rows).
- Carry to test plan: change the setting out of combat (the page's open in-combat issue).
