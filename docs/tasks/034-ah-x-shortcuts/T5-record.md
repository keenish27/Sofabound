# Record: T5: Add hold X: arm, re-check and press Blizzard's button
- Completed: 2026-12-14
- Files: Sofabound/AHXShortcuts.lua, tests/ah_x_shortcuts_spec.lua, tests/static_spec.lua (all edit)
- Review rounds: 1 (code APPROVE, security PASS; low findings and nits only)
- Coder model: opus (Sensitive: yes)
- Decisions: buttons are read again on every check by one reader per panel, and compared with `rawequal`. Only a disabled
  button leaves a press able to end as a tap; any other failed check drops it. `clickbutton` is written directly (not
  `SetClickTarget`) so `Arm` and `Disarm` are the only writers, in order; static check `XAttributeUse` enforces it. T4's
  0.45 s tap test now disables Buy first. T4's notes done: 3-line header, Buy dialog hooks, `SetKeyDown` in tests.
- Security: PASS (low: `OwnsKey` reads `GetBindingAction` without `pcall`, carried to T6)
- Design: not needed (UI: no)
- Tests: hold block (AC4 per panel, AC5 19 conditions before and after arming, combat, closing, setting, style, Buy dialog),
  static `XAttributeUse`; luacheck clean, busted 5359 passing, 0 pending
- Open nits: `held.canHold = false` at `AHXShortcuts.lua:367` has no effect. The stub's `SecureActionOnClick` skips the client's
  access checks on the delegate (U3 showed the real buttons pass them).
- Unverified: U8 (clearing `type` in `PreClick` stops the secure click), a risk the user accepted on 2026-12-14. An armed button
  at `PLAYER_REGEN_DISABLED` relies on `InCombatLockdown()` being false there (client-facts); untested in game for this module.
- Carry to T6: in its task file, "Notes from T5"
- Carry to test plan: hold X on each panel presses once; cancel cases from C4, including a release as a popup opens
