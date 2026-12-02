# Record: F1: With Gamepad UI on, the Style list has a double border
- Completed: 2026-12-01
- Files: Sofabound/ChoiceBox.lua (edit), tests/choice_box_spec.lua (edit), tests/static_spec.lua (edit),
  docs/specs/023-ring-flyout-style.md (edit), docs/test-plans/023-ring-flyout-style.md (edit),
  docs/test-plans/024-ring-editor-focus-arrow.md (edit), docs/tasks/024-ring-editor-focus-arrow/F1.md (edit)
- Cause (proven in game): our outline took its alpha from `GamepadFocusStateOpacity` (0.5); Blizzard's open
  list stays at alpha 1, so the background's dark edge showed through ours.
- Fix (user's option 1): `ColorOutline` always sets alpha 1 and reads only `GamepadFocusStateColor`;
  `ChoiceBox.OutlineOpacity` removed. Spec 023's Art row and test step 023 J29 updated.
- Review rounds: 1 (code review APPROVE, nits only; security review PASS, no findings)
- Coder model: opus (Sensitive: yes)
- Security: PASS (no findings)
- Tests: outline alpha 1 for many opacity values (0.5, 0, bad, unset) on the atlas and flat outlines, only
  the color setting read, color mapping unchanged; static check now bans the old opacity line; export pin
  that Blizzard sets the glow's alpha only from its CVar callback. Fail on the old code. luacheck clean,
  busted 4440 passing, 0 pending
- Open nits:
  - `tests/choice_box_spec.lua:1857` comment still says "the two settings it follows" (now one).
  - `tests/choice_box_spec.lua:104` leftover blank line where the `OutlineOpacity` test was.
  - `tests/choice_box_spec.lua:1877` pin on `Gamepad.lua`'s opacity range no longer guards anything we use.
- Unverified: that the double border is gone in game (stubs can't show it)
- Carry to test plan: retest 024 F1, F2, F4, G3, G5, G7 and the outline part of 023 J29 (added to the 024 plan)
