# Record: T2: Add the shared art and tooltip helpers and build the Place panel
- Completed: 2026-12-12
- Files: Sofabound/RingEditorArt.lua (new), Sofabound/RingEditorTooltip.lua (new), Sofabound/RingEditorPlacePanel.lua
  (new), Sofabound/ChoiceBox.lua (edit), Sofabound/Sofabound.toc (edit), .luacheckrc (edit, comment only),
  tests/ring_editor_art_spec.lua (new), tests/ring_editor_place_panel_spec.lua (new), tests/choice_box_spec.lua (edit),
  tests/ring_editor_spec.lua (edit), tests/static_spec.lua (edit), tests/stubs_spec.lua (edit), tests/wow_stubs.lua (edit)
- Review rounds: 1 (code APPROVE, security PASS, design APPROVE; nits only)
- Coder model: opus (Sensitive: yes)
- Security: PASS (one low test nit, below)
- Design: APPROVE (one nit and one pattern conflict, below)
- Tests: the panel parts of AC7 e, AC10 and AC19. Existing tests changed: the file counts, the choice box and tooltip
  checks in static_spec, the TOC order in ring_editor_spec, and stubs_spec's forbidden tooltip call (now `SetSize`).
  None deleted. luacheck clean, busted 5516 passing, 0 pending
- Open nits:
  - `RingEditorTooltip.lua` `IsOurs`: no test fails if its secret-owner guard is removed (the guard is correct).
  - The comment above `TooltipUse` in static_spec.lua has a short broken line.
  - White text is a literal, not `WHITE_FONT_COLOR`. It looks the same.
  - The Place footer covers the outer 4 px of the panel's glow. This matches Blizzard's footer level; the mockup had it below.
- Pattern conflicts: Blizzard doesn't tint its dialog glow from `GamepadFocusStateColor`, only window glows. The Design
  tints both, and the designer recommends keeping that.
- Unverified: the shared tooltip anchored to our own panel (the same calls ran in the mockup, but no tooltip result was
  recorded); `SetTexture` returning false for a missing file (if it never does, only the black fallback is lost)
- Carry to T3, T5, T7, T8: in each file, "Notes from T2"
- Carry to test plan: in the index, "Notes for the test plan"
