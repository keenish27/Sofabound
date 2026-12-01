# Record: 023 F2: Open a popup from the Style row in the ring editor
- Completed: 2026-12-01
- Files: `Sofabound/ChoiceBox.lua`, `Sofabound/RingEditor.lua`, `Sofabound/RingEditorDrag.lua`,
  `Sofabound/RingEditorState.lua`, `Sofabound/RingEditorStyle.lua`, `tests/choice_box_spec.lua`,
  `tests/ring_editor_state_spec.lua`, `tests/ring_editor_style_spec.lua`, `tests/static_spec.lua`,
  `docs/test-plans/023-ring-flyout-style.md`, `F2.md` (all edits), `F2-record.md` (new)
- Review rounds: 1 (code review and security review both passed `ad27dccd179131003acd6c6dc3ec55b6555dbd54`;
  one nit and two low findings, not fixed). Only docs changed after that.
- Coder model: opus (`Sensitive: yes`)
- Security: PASS (two low findings, listed below)
- Tests: added tests for the list's keys, choosing, clicks, drops, drags, every way to close, errors, layout
  and art, and updated the ones that expected no list. `check.sh` exited 0 on the reviewed snapshot: luacheck
  clean, busted 4160 passing, 0 pending. The code reviewer made 33 one-at-a-time breaks in a scratch copy:
  32 made tests fail, and the other is the first nit. They compared only pass/fail counts. One break gave
  only errors, which they didn't look into.
- F1's notes: all handled. `Open()` places the list first, and secret or missing positions count as unknown. The
  layout test works out positions from the editor's real sizes and anchors. F1's four test nits are fixed.
- Open nits:
  - Test: nothing checks that `HideRightPanel` (`RingEditor.lua:516`) hides the Clear cover when the last,
    empty ring is deleted with the list open. The code does hide it.
  - Security, low (code): if A is pressed during a ring **tab** drag, releasing on that tab can close the list
    (`RingEditorStyle.lua:265`, `TakeDragRelease`). If a drop comes in a later frame than both that click and
    `OnDragStop`, it could also select that ring and print "Rings can't hold that."
  - Security, low (test): no test gives a click and a drop from one release different `GetTime()` values.
  - If the list is open when the UI is hidden, the Clear cover can stay over the disabled button until the next
    redraw. Its click does nothing then.
  - If `OnDragStop` is lost after A cancels a slice drag, one click on the open list's window can be ignored.
- Unverified: everything in game. That includes the list's look, position (`GetRect`) and mouse blocking, the
  three covers, Escape, entering combat, and blocked-action messages.
  - **Same-frame assumption:** the guards for a click and a drop from one release compare `GetTime()`, as
    spec 018's do. Neither the event order nor the matching times are confirmed. Spec 018's A8 and D4 have no
    results of their own. Both reviewers said it's ordinary reuse, not a `risk`: in list mode, drops are
    blocked whatever the timing. The remaining case is a click that closes the list, followed by a drop in a
    later frame. That could add a slice (X removes it) or select another ring, out of combat. J24 checks for this.
- Carry to test plan: done. The J steps are updated, and J17 to J29 are new. F2's results section lists
  what to test, with the safety checks first.
- Carry to release: the release notes should say that the ring editor's Style box now opens a list, with A or a
  click. D-pad Left/Right and the arrows still change the value. The version, `CHANGELOG.md` and README
  haven't been changed.
