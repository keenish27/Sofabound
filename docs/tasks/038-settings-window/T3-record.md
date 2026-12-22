# Record: T3: Build the Settings window with its checkbox and button rows
- Completed: 2026-12-22
- Files: Sofabound/SettingsWindow.lua (new), Sofabound/RingEditorTooltip.lua, WindowKeys.lua, WindowParts.lua, RingEditor.lua,
  Sofabound.toc, .luacheckrc (edit); tests/settings_window_spec.lua (new), tests/ring_editor_art_spec.lua, ring_editor_spec.lua,
  static_spec.lua, stubs_spec.lua, window_keys_spec.lua, wow_stubs.lua (edit)
- Review rounds: 1 (no must-fix findings)
- Coder model: opus (Sensitive: yes)
- Security: PASS (no findings)
- Design: APPROVE (no must-fix findings; the choices below accepted)
- Tests: added the window's spec, updated six files; luacheck clean, busted 5511 passing, 0 pending
- Decisions the spec doesn't settle:
  - The window glow moved from the ring editor to `WindowParts.AddFocusGlow`, so both windows share it.
  - Focus arrow x from the control's left edge: 30 rows, 7 categories, 12 Defaults. Category label: 14 in, 155 wide (mockup).
  - Category bars are the atlas's 187 wide, centred on the 175-wide entry. The hover bar draws over the gold one.
  - Edit Rings shows the band and its locked highlight; only the button takes the click. Greyed, it lets the mouse through to the row.
  - A page change drops an old mouse-over.
- Open nits:
  - `SettingsWindow.lua:344`: a greyed checkbox changes only its tick, so a greyed unticked box looks enabled apart from its label.
    Blizzard desaturates it.
  - `SettingsWindow.lua:89-98`, `RingEditorTooltip.lua:57-63`: two more copies of the "color object or fallback" helper (also in
    ChoiceBox, ControllerUI and RingDisplay).
- Unverified: the stub's `SetText` drops added tooltip lines, which is an assumption. The addon doesn't depend on it.
- Carry to T4: hooks for the list and dialog, the X key, static checks
- Carry to T5: `fromEditor`, B Back, Edit Rings' refusal
- Carry to T6: another spec file that uses the old page
- Carry to test plan:
  - Leave the mouse over row 3 and use only the D-pad, also right after opening with the controller. Pass: the description follows the
    focused row, with no second band. If it stays on row 3, clear the mouse-over on controller input (this changes T3 step 5).
  - The gold bar still reads as selected under the hover bar, and the bars' ends look clean against the inset and border.
  - The arrow covers no text in the list or on Defaults, at both ends of its drift.
  - Greyed labels, ticks and Edit Rings look disabled, and a greyed Edit Rings row still shows its description.
  - The page title and divider show over the inset, and the divider looks right at 524 wide.
  - The longest tooltips (Use Slices With, X Button Shortcuts) wrap at about 260 wide, level with their row.
  - Moving the mouse between the Edit Rings row and its button doesn't make the band or description flicker.
  - The player's own keys work again after each way of closing.
