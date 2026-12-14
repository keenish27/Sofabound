# Record: 033 F4: Rename, Delete and Clear share one centred dialog
- Completed: 2026-12-14
- Files: `Sofabound/RingEditorPopup.lua`, `RingEditor.lua`, `RingEditorArt.lua`, `RingEditorPlacePanel.lua` (edit);
  `tests/ring_editor_popup_spec.lua`, `ring_editor_spec.lua`, `ring_editor_add_spec.lua`, `ring_editor_split_spec.lua`,
  `static_spec.lua`, `wow_stubs.lua` (edit); the spec, the test plan and `README.md` (edit)
- Design settled by ui-designer (consult) before coding: the exact screen centre rather than Blizzard's near-top place, as the
  user asked; fixed sizes; the Place panel's border, dark background and glow, already seen in game
- Review rounds: 2 (1: code approved by design; the code review found two wrong comments, two hidden-frame drop tests that
  couldn't fail, and a stale README line, all fixed; 2: both approved)
- Coder model: sonnet
- Security: not needed (Sensitive: no; the code review found nothing security-relevant)
- Design: APPROVE (README wording, test plan steps and one spec line fixed)
- Tests: dialog place, size, level, art and fallbacks, contents, footer, glow, sounds for every way of closing, switching with
  Add, drops; luacheck clean, busted 5586 passing, 0 pending
- Open nits: none
- Pattern conflicts:
  - Blizzard's popup uses a tooltip-style text box and `UI-DialogBox-Button-*` buttons. The dialog uses `InputBoxTemplate` and
    `UIPanelButtonTemplate` like the rest of Sofabound. Recommended: keep
  - Blizzard's popup text follows the player's text size setting. Sofabound's doesn't anywhere. Recommended: keep (its own spec
    if wanted)
- Unverified: how the dialog looks in game, its sounds, and the footer over the dimmed editor
- Carry to test plan: retest A13, A14, B1-B8, C1, C9, D1 (look only), E5, G1, H1, H2
- Carry to release: `CHANGELOG.md`'s first 0.10.0 line still says Change Name, Delete and Clear open beside the editor. Change it
  to: the Add slice picker opens beside the editor instead of covering the slots, and Change Name, Delete and Clear ask in a
  dialog in the middle of the screen, like Blizzard's own. The README already says this
