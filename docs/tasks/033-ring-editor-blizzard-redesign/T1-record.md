# Record: T1: Add the bar reader, the hold and re-pick calls and the placing session
- Completed: 2026-12-12
- Files: Sofabound/RingBarReader.lua (new), Sofabound/RingPlaceSession.lua (new), Sofabound/RingBarActions.lua (edit),
  Sofabound/RingBarLayout.lua (edit), Sofabound/RingFlyoutButton.lua (edit, comment only), Sofabound/Sofabound.toc
  (edit), .luacheckrc (edit), tests/ring_bar_reader_spec.lua (new), tests/ring_place_session_spec.lua (new),
  tests/ring_bar_actions_spec.lua (edit), tests/ring_bar_layout_spec.lua (edit), tests/static_spec.lua (edit),
  tests/stubs_spec.lua (edit), tests/wow_stubs.lua (edit)
- Review rounds: 2
  - Round 1: the possess bar lock relied on an unproven client answer (risk); a same-named macro could be placed
    instead of the held one; raw names not documented; an outdated comment. All fixed.
  - Round 2 (full re-review): code APPROVE, security PASS.
- Coder model: opus (Sensitive: yes)
- Security: PASS (pet and keyboard slot numbers are now refused whatever the client's validity call says)
- Design: not needed (UI: no)
- Tests: AC7 c, e, f, i and the logic of d, g, h; luacheck clean, busted 5475 passing, 0 pending
- Open nits: no test for a held macro with an empty body (it works); editing the held macro's text while placing
  counts as `gone`, named in red; `RingPlaceSession.Undo` ignores a failed `Empty` (no action lost, no message)
- Pattern conflicts: none
- Unverified: P14 (re-picking pet actions, flyouts and equipment sets; risk accepted 2026-12-12); that stance slots are
  numbered above the first gamepad slot, and that pet numbers don't overlap gamepad slots (if wrong, the slot is
  refused and nothing is lost)
- Carry to T3: in T3.md, "Notes from T1"
- Carry to test plan: in the index, "Notes for the test plan"
