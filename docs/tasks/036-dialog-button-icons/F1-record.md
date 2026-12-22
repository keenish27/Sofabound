# Record: F1: Our A and B icons are smaller than Blizzard's
- Completed: 2026-12-22
- Files: Sofabound/ControllerUI.lua, Sofabound/RingEditorPopup.lua, Sofabound/AHBuyConfirm.lua, tests/controller_ui_spec.lua,
  tests/ring_editor_popup_spec.lua, tests/ah_buy_confirm_spec.lua, tests/wow_stubs.lua,
  docs/specs/036-dialog-button-icons.md (Design: the art's overhang) (all edit)
- Review rounds: 1 (code, security and design all approved, no must-fix findings)
- Coder model: opus (Sensitive: yes)
- Security: PASS (no findings)
- Design: APPROVE (two nits, one conflict)
- Tests: overhang on both dialogs' icons, other art sizes, missing lookups, controller change, icons that don't opt in. The stub's
  `ClearAllPoints` now also clears `SetAllPoints`. luacheck clean, busted 5382 passing, 0 pending
- Open nits: with the longest labels the art's transparent padding can pass the button's left edge by 1-3 px; above the
  default game text size Blizzard's popup buttons and icons grow and ours don't
- Pattern conflicts: other Sofabound key icons also lack the overhang, so with 76 x 75 art they're about 71-74% of Blizzard's
  size: footers, LB/RB tab hints, the Add picker's LB/RB, and the Auction House Select/Start icons. For the user to decide;
  it would be its own small spec
- Unverified: the look in game (C3), and that this controller's art is 76 x 75. If it isn't, the icons look as before
- Carry to test plan: C1-C4 and A1-A5 again; C3 has a size command
