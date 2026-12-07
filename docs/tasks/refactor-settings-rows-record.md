# Record: Refactor Settings.lua simple rows into data (upvalue limit)
- Completed: 2026-12-07
- Branch: refactor/settings-rows (from main 2dba60b, after spec 029)
- Files: Sofabound/Settings.lua (edit), tests/settings_spec.lua (edit)
- Review rounds: 1 (code review APPROVE, security PASS; nothing to fix)
- Coder: main session (no-behaviour-change refactor, Sensitive: yes: runs inside Blizzard's Options handler)
- Security: PASS (no findings)
- Tests: existing settings tests unchanged and passing; new "Settings.lua upvalues" test walks every function
  prototype with LuaJIT's jit.util and fails if any has more than 50 upvalues (limit 60). luacheck clean,
  busted 5215 passing, 0 pending.
- Decisions: the four simple module on/off rows (AH buy confirmation, quantity picker, search shortcuts,
  sell place) are entries in `SIMPLE_ROWS` (module getter, dbKey, variable, name, tooltip; `onChanged`
  generated), registered by `AddSimpleRows` in the same place and order, callbacks in the same order.
  `HasSettingsChanged(module)` and `GetDBTable(key)` replace the per-row Has*/Get* helpers. Rows with a
  parent, greying, children or a non-boolean value stay hand-written. Module getters are closures, not
  `ns[name]`, to respect static_spec's alias check. `Build` went from 52 to 37 upvalues; a new simple row
  adds none.
- Open nits: header lines 33-35 wrap unevenly (comment only); the upvalue test needs LuaJIT (errors rather
  than pending on PUC Lua 5.1; the tooling is LuaJIT).
- Unverified: in game. Check: open Options > AddOns > Sofabound out of combat; rows, order, tooltips and
  toggling each AH row look and behave as before.
