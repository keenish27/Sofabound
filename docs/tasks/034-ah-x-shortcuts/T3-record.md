# Record: T3: Add the hold prompt and its ring to ControllerUI
- Completed: 2026-12-14
- Files: Sofabound/ControllerUI.lua, .luacheckrc, tests/wow_stubs.lua, tests/controller_ui_spec.lua, tests/stubs_spec.lua (all edit)
- Review rounds: 2
  - Round 1: both reviewers flagged the missing header text. Fixed with four nits (constant piece sets, local `NewRing`, an
    earlier radial check, a test for armed back to idle).
  - Round 2: code APPROVE, design APPROVE, no findings.
- Coder model: sonnet
- Decisions: the header says "hold-icon template" because `tests/tab_switch_spec.lua` bans the template's real name in addon
  files. `SetHoldProgress` does nothing while the prompt or footer is hidden.
- Security: not needed (Sensitive: no; the code review found nothing security-relevant)
- Design: APPROVE (missing header text fixed)
- Tests: 11 for the hold prompt, 1 for the stub; luacheck clean, busted 5207 passing, 0 pending
- Pattern conflicts: a disabled hold prompt has no ring, but Blizzard keeps its idle ring. Settled: the user kept ours (in the spec)
- Unverified: how the ring looks in game (AC13)
- Carry to T6: in its task file, "Notes from T3"
- Carry to test plan: in the index, "Notes for the test plan"
