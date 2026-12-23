# Record: T1: Add the What's New window and `/sofa new`
- Completed: 2026-12-23
- Files: `Sofabound/WhatsNew.lua`, `Sofabound/WhatsNewNotes.lua`, `tests/whats_new_spec.lua` (new); `Sofabound.toc`, `SettingsWindow.lua`,
  `RingEditor.lua`, `Rings.lua`, `AHBuyConfirm.lua`, `AHSearchShortcuts.lua`, `AHSellPlace.lua`, `AHXShortcuts.lua`, `FlightList.lua`,
  `.luacheckrc`, `README.md`, `tests/wow_stubs.lua`, `tests/static_spec.lua` and the specs of the changed modules (edit)
- Review rounds: 1 (approved by all three)
- Coder model: opus (Sensitive: yes)
- Security: PASS (no findings)
- Design: APPROVE (no code findings)
- Tests: `whats_new_spec.lua` added, key check cases in six specs; luacheck clean, busted 5775 passing, 0 pending
- Open nits: the `UISpecialFrames` comment in `.luacheckrc` is a long line. For the user, when notes overflow: a D-pad "Scroll" prompt, and
  scrolling while Up or Down is held (both ui-designer, not in the spec)
- Pattern conflicts: Blizzard scrolls with the right stick, this window with the D-pad. Keep ours: a stick handler stops the player walking
- Unverified: look, text wrapping and measuring, LT/RT focus on this window
- Carry to T2: `Open()` doesn't check that the interface is visible. Check that `UIParent` is visible before opening by itself
- Carry to T2: combat and loading screens close through `CloseForGame` in `WhatsNew.lua`; A, B and Close go through `OnInput`
- Carry to test plan: with the 0.12.0 notes, no scroll bar shows and the last line isn't cut off
- Carry to test plan: long notes once. In the installed copy only, repeat the notes in `WhatsNewNotes.lua` to about 10, `/reload`, `/sofa new`.
  Pass: no overlap, the last line is fully visible at the end, and the D-pad, wheel, arrows and thumb scroll. Reinstall afterwards
