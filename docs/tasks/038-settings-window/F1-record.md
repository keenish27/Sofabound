# Record: 038 F1: The focused window gets the buttons
- Completed: 2026-12-22
- Files: `WindowFocus.lua` (new), `tests/window_focus_spec.lua` (new); edits to `Core.lua`, `WindowKeys.lua`, `WindowParts.lua`,
  `RingEditor.lua`, `RingEditorAddPicker.lua`, `RingEditorArt.lua`, `RingEditorStyle.lua`, `Rings.lua`, `SettingsWindow.lua`, `SettingsSelect.lua`,
  `SettingsDefaults.lua`, `TabSwitch.lua`, the four `AH*.lua` modules, the TOC, `.luacheckrc`, `CLAUDE.md`, the spec and tests
- Review rounds: 2 (1: a refused Blizzard call and dead buttons at combat start, a static check too narrow, Change Name keeping the
  keyboard, all fixed; 2: all three reviewers passed)
- Coder model: opus (Sensitive)
- Security: PASS (combat start and static check fixed)
- Design: APPROVE (Change Name keyboard fixed)
- Tests: 5504 passing, 0 pending, luacheck clean
- Decisions: pop-up calls, so closing returns focus to the window before; `ns.OnCombatStart`/`ns.OnCombatEnd` in `Core.lua` also listen to
  `ADDON_RESTRICTION_STATE_CHANGED`, with `PLAYER_REGEN_*` as the fallback. The Auction House modules must stay before the windows in the TOC
- Open nits: `static_spec` doesn't limit `TabSwitch.lua`'s manager reads (since spec 004); no test for the Buy dialog's keys when the
  restriction ends without a fight; the `renaming` guard isn't tested; comments in the AH modules name only the old events; a returning name
  is all selected; a mouse click on Change Name while unfocused keeps the keyboard until it's closed; `FinishLeaving` could use `OnCombatEnd`
- Known behavior: closing our window with no other open clears the mouse cursor (a dragged ring macro); after View, closing ours can
  focus an open Blizzard window; `/sofa rings` or `/sofa settings` doesn't refocus an open window; older bug: the editor's footer
  stays hidden after Alt-Z off and on until a redraw
- Unverified: AC18: taint, combat start, that the restriction event fires on Forever, how the LT/RT icons look
- Carry to release: add to `CHANGELOG.md` 0.11.0 that LT/RT now include the ring editor and Settings and only the focused window reacts
- Carry to the user: the Design doesn't mention the LT/RT/View icons on our windows (ui-designer, `spec` nit)
