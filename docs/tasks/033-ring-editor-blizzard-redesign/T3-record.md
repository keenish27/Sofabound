# Record: T3: Switch Place to the new flow and remove the slot picker
- Completed: 2026-12-13
- Files: Sofabound/RingEditorPlace.lua (rewritten), Sofabound/RingBarPicker.lua (deleted), Sofabound/RingBarActions.lua,
  RingBarLayout.lua, RingEditor.lua, RingEditorDrag.lua, RingEditorState.lua, RingPlaceSession.lua, Sofabound.toc (edits),
  .luacheckrc (edit), tests/ring_editor_place_spec.lua (new), tests/ring_bar_picker_spec.lua (deleted), tests/
  ring_bar_actions, ring_bar_layout, ring_editor_art, ring_editor_drag, ring_editor, ring_editor_split, ring_editor_state,
  ring_editor_style, ring_flyout_button, ring_place_session, static, stubs specs and wow_stubs.lua (edits)
- Review rounds: 2
  - Round 1: `RingEditor.IsShown()` was false while placing, so other modules took the controller keys; the bare Y release
    test was missing. Both fixed, and the macro-gone line reworded (user decision).
  - Round 2: code APPROVE, security PASS, design APPROVE
- Coder model: opus (Sensitive: yes)
- Security: PASS (two low findings, below; the loading-screen undo risk was accepted by the user, spec row P15)
- Design: APPROVE (no findings in round 2)
- Tests: AC7 a-i, AC9 (placing), AC11 and AC18 (placing), through key presses. Deleted: the old slot picker's tests (its spec
  file, its block in ring_editor_spec, the place modes in ring_editor_state_spec, its Back button and drag cases) and those
  of the functions removed from RingBarActions and RingBarLayout. Behavior that remains is covered in
  ring_editor_place_spec and ring_bar_actions_spec. luacheck clean, busted 5399 passing, 0 pending
- Open nits:
  - No test for the ring's macro being renamed (not deleted) while placing. It uses the same check.
  - `RingEditorPlace.lua` `StartPlacing` (security, low): a Lua error between setting `placing` and binding the keys would
    leave `IsShown()` true with nothing on screen, until `/sofa rings`, combat or a loading screen. No known trigger.
  - `AHBuyConfirm.lua` `Bind` (security, low, not new): an AH event can take A and B for up to 0.2 s while placing or while
    the editor is open, so LT+A could reach the Buy button.
  - A ring picked up from a slot and then renamed by slash command isn't put back; the red line names it.
  - `RingPlaceSession.Undo`: after a failed put-back, another moved action may be on two slots. The lost one is named.
  - The index still describes `back` as skipping the undo. The code always undoes on B.
  - Possess bar: A with no trigger says "changing Jump (A)".
- Pattern conflicts: Blizzard has its own strings for an unknown pet action, a dismissed pet and a placement that is gone.
  The designer recommends keeping ours.
- Unverified: the undo from Escape, Alt-Z and a loading screen; holding pet actions, flyouts and equipment sets (P14)
- Carry to T4, T5, T7, T8: in each file, "Notes from T3"
- Carry to test plan: in the index, "Notes for the test plan"
