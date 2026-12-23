# Record: T7: Update the wording outside the window and the README
- Completed: 2026-12-22
- Files: Sofabound/Rings.lua, Sofabound/RingEditorAddPicker.lua, README.md (edit); tests/ring_editor_add_spec.lua, ring_editor_spec.lua,
  ring_flick_spec.lua, rings_spec.lua (edit)
- Review rounds: 1 (no must-fix findings)
- Coder model: sonnet
- Security: not needed (Sensitive: no)
- Design: APPROVE (README nits only)
- Tests: expected texts updated, none removed; AC13's second half was already pinned; luacheck clean, busted 5442 passing, 0 pending
- Open nits:
  - `README.md:118-120`: "What it does" no longer says that Bumper Tab Switching and Right Stick Scrolling can be turned off for one
    window only.
  - `README.md:151-154`: the settings window tip doesn't say that Up from the first setting reaches Defaults.
  - `README.md:201-204`: the "Interface action failed" paragraph (left alone as the task says) says "Sofabound's settings page", which can
    now be mistaken for the new window. Suggested: "Sofabound's page under Options, AddOns".
  - `Sofabound/Rings.lua:2`, `:401`: comments still write the setting as "Controller item rings".
- Unverified: everything under "Carry to test plan"
- Carry to test plan:
  - The Add Slice picker shows "Add Slice to Ring …" on one line under its title, with Gamepad UI on and off.
  - With Controller Item Rings off, left-clicking the minimap button shows the new error in red, and `/sofa rings` shows it in chat.
- Carry to release: the user pastes the README changes into the CurseForge description by hand.
