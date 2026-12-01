# Record: 023 F3: Match Blizzard's Settings list in the Style popup and row
- Completed: 2026-12-01
- Files: `Sofabound/ChoiceBox.lua`, `Sofabound/RingEditorStyle.lua`, `.luacheckrc`, `tests/choice_box_spec.lua`,
  `tests/ring_editor_style_spec.lua`, `tests/static_spec.lua`, `tests/stubs_spec.lua`, `tests/wow_stubs.lua`,
  `docs/specs/023-ring-flyout-style.md`, `docs/test-plans/023-ring-flyout-style.md`, `F3.md` (all edits),
  `F3-record.md` (new)
- Review rounds: 1 (code review and security review both passed `685e18ad9ec0586ecb35bb627d2e75368444eb4b`;
  one test nit, not fixed). Only docs changed after that.
- Coder model: opus (`Sensitive: yes`)
- Security: PASS (no findings)
- Tests: added and updated tests for the art, colors, positions, levels, fallbacks, CVar and color reads, showing
  and hiding the arrows, stopping their movement, and errors while opening. The static checks allow only the exact new
  lines. `check.sh` exited 0 on the final files: luacheck clean, busted 4192 passing, 0 pending. In scratch
  copies, the reviewers broke the code on purpose, one change at a time. The choice box and Style row tests caught 29
  of 31. The code reviewer judged that the other two weren't coverage gaps: they found no case where either changes
  what's shown. A separate drag test showed the nit below.
- Spec: corrected the arrow's art name from the export. Blizzard tints `gamepad-largecursor-white`. The gold
  `gamepad-largecursor` is now the first fallback. The user's decisions haven't changed.
- Beyond the brief: if drawing fails while the list opens, `Open()` now closes it, redraws it closed (which hides the
  covers), then raises the error again. The message is kept, but the original stack trace isn't.
- Open nits:
  - Test: `row.glow` no longer exists, but two tests still list it. In `ring_editor_drag_spec.lua:1477` it ends the
    loop early, so that test no longer checks the two arrows. Other tests caught the same bug when the reviewer
    added it. In `ring_editor_style_spec.lua:260` the template check skips the new arrow frame, but the
    static check covers it. Fix: use `row.pointer` in both.
- Unverified: everything in game. That includes the arrow's native size, color and movement, whether it clears
  the "Style" label (at the stubs' label width, it has 52 pixels; the real width may differ), the outline at
  0.5 scale, how the list compares with Blizzard's, clicks near the new art, and blocked-action messages. In the
  export, `IN_OUT` smoothing is only used in XML, and Lua passes other values to the same setter. Both reviewers
  considered the new calls ordinary use on our own plain frames, not a `risk`.
- Carry to test plan: done. J1, J3, J4, J9, J17, J18, J22 and J29 have the new looks, and the F3 section lists
  what to retest, with the safety checks first.
- Carry to release: the release notes should say that the Style list and the row's focus arrow match Blizzard's
  Settings. The version, `CHANGELOG.md` and README haven't been changed.
