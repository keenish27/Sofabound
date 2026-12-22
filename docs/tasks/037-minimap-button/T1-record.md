# Record: T1: Add the minimap button and its settings checkbox
- Completed: 2026-12-22
- Files: Sofabound/MinimapButton.lua, tests/minimap_button_spec.lua (new); Sofabound/Settings.lua, Sofabound/Sofabound.toc,
  .luacheckrc, CHANGELOG.md, README.md, tests/wow_stubs.lua, tests/stubs_spec.lua, tests/settings_spec.lua,
  tests/ring_editor_spec.lua, tests/tab_switch_spec.lua (edit)
- Review rounds: 1 (approved, one nit)
- Coder model: opus (Sensitive: yes)
- Security: PASS (no findings)
- Design: not needed (UI: no); the code reviewer checked the measurements, art and wording
- Decisions: hovering is ignored during a drag, so the tooltip can't come back when the pointer crosses the button. The
  stubs' new frames now start in their parent's strata, so the AC1 test notices a missing `SetFrameStrata`
- Tests: 22 new for AC1-AC9, others updated for the new row and file. luacheck clean, busted 5405 passing, 0 pending
- Open nits: the "other mouse buttons" test checks the pressed look on mouse-up only for the right button
- Unverified: AC11, including clicking and dragging in combat (risk accepted by the user, 2026-12-22)
- Carry to test plan: also check that a drag doesn't click, the tooltip's three lines open away from the minimap, the glow
  stays on while dragging, and the button follows the minimap when Edit Mode moves or resizes it
