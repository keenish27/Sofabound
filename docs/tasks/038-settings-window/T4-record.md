# Record: T4: Add the select rows and the Defaults dialog
- Completed: 2026-12-22
- Files: Sofabound/SettingsSelect.lua (new), Sofabound/SettingsDefaults.lua (new), Sofabound/SettingsWindow.lua, ChoiceBox.lua,
  SettingsData.lua, SettingsState.lua, Sofabound.toc (edit); tests/settings_window_spec.lua, choice_box_spec.lua,
  footer_order_spec.lua, ring_editor_spec.lua, settings_data_spec.lua, static_spec.lua (edit)
- Review rounds: 1 (no must-fix findings)
- Coder model: opus (Sensitive: yes)
- Security: PASS (no findings)
- Design: APPROVE (no must-fix findings; the choices below accepted)
- Tests: updated six spec files; luacheck clean, busted 5552 passing, 0 pending
- Decisions the spec doesn't settle:
  - X acts on its release, like B, so Blizzard never sees that release.
  - The dialog uses the ring editor dialogs' sounds. Closing the whole window plays only the window's sound.
  - With a list open, any click on the window closes it, and its own live arrow also steps. Clicks on the game world don't close it.
  - Greyed select parts have the mouse off, so the row keeps its description. Greyed value text uses `GameFontDisable`.
  - The Defaults button is raised above the dim only while the dialog is open.
  - `SettingsData.Set` and `Reset` run each module function under `xpcall`, and its error goes to the client's error handler.
- Open nits:
  - `SettingsDefaults.lua:24,26`: the dim color, frame levels and dim setup repeat `RingEditorPopup.lua:27-29`.
  - `SettingsWindow.lua` `ACTIONS.openDialog` only calls `Internal.OpenDefaults()`. `SettingsDefaults.lua` could define it.
- Pattern conflicts: a click on the dim does nothing here, as on the Blizzard dialog covers the designer found. In the ring editor it
  closes the dialog. The designer suggests keeping this, so a stray click doesn't answer a question about resetting.
- Carry to T5: X and the Auction House, new click handlers
- Carry to T6: where the select tests are
- Carry to test plan:
  - Rings off: both selects look disabled, their values are readable, and hovering any part shows the description.
  - Step to the last value with the mouse and leave it still: the arrow greys, and the band and description don't flicker or stick.
  - An open list fully covers the controls under it, with no focus arrow or row text showing through.
  - Defaults dialog: solid background; the question fits on one line or its wrap clears the buttons; "These Settings" and its X icon fit;
    the dim meets the border cleanly and blocks clicks; the title bar, close X and Defaults stay bright; the glow is only on the dialog.
  - Open the dialog with the controller while the mouse rests on a row: no description, and no band stuck on the row after B.
  - X does its usual Blizzard action again after the dialog closes in each way, with nothing extra from the release.
