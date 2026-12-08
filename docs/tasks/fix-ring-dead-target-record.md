# Record: Fix rings blocked near a lootable corpse (dead target)
- Completed: 2026-12-08
- Branch: fix/ring-dead-target (from main 238926e)
- Files: Sofabound/Ring.lua (edit), tests/wow_stubs.lua (edit), tests/stubs_spec.lua (edit),
  tests/ring_spec.lua (edit), tests/rings_spec.lua (edit), tests/camera_hold_spec.lua (edit),
  tests/ring_bar_watch_spec.lua (edit), tests/ring_flick_spec.lua (edit), tests/ring_flick_button_spec.lua (edit),
  tests/ring_flyout_spec.lua (edit), docs/specs/008-controller-item-ring.md (edit), CHANGELOG.md (edit), CLAUDE.md (edit)
- Cause: `Ring.STATE_DRIVER` was `[dead][vehicleui][petbattle] block; open`. A bare `[dead]` checks the
  target, so a dead mob still targeted after a kill set `ringblock` to "block": rings and flyouts refused to
  open (and an open one closed) until looting closed the window (Blizzard's gamepad bar clears a dead target
  on LOOT_CLOSED) or the player walked away. Spec 008 meant the player's death.
- Fix: `[@player,dead][vehicleui][petbattle] block; open`.
- Review rounds: 1 (code review APPROVE; two doc/stub nits fixed: spec 008 line, stub comment on `@target`)
- Coder: main session (one-line fix)
- Security: not needed (no security-relevant change)
- Tests: the stub's driver parser now handles `@unit` / `target=unit`; unit conditions (dead, exists, harm,
  help) are the target's at the top level and another unit's in a sub-table (`["@player"] = { dead = true }`).
  Tests meaning player death updated; new tests: a dead target neither blocks nor closes a ring; stub unit
  conditions. luacheck clean, busted 5217 passing, 0 pending.
- Open nits: none
- In game (user, 2026-12-08): ring opens and stays open with a dead mob targeted, unlooted; ring opens with a
  dead friendly player targeted. No errors reported.
- Unverified: dying with a ring open (should close, stay closed until release or resurrection). Risk accepted
  by the user on 2026-12-08, to be tested later.
- Version: 0.9.4 (TOC bumped with this fix; more to come in 0.9.4). Carry to release: date the CHANGELOG heading; add a "New in" line to README.md at release.
