# Record: 032 F1: The ring editor accepts items with no use

- Completed: 2026-12-09
- Files: Sofabound/Rings.lua (edit), Sofabound/RingEditorDrag.lua (edit), tests/ring_commands_spec.lua (edit),
  tests/ring_editor_drag_spec.lua (edit), tests/rings_spec.lua (edit), tests/ring_editor_spec.lua (edit),
  tests/ring_editor_style_spec.lua (edit), tests/ring_flyout_spec.lua (edit),
  docs/specs/018-ring-editor-mouse-drag-and-drop.md (edit, Behavior 1.6), CLAUDE.md (edit, "Item data loading"),
  docs/test-plans/032-ring-editor-red-refusals.md (edit), docs/tasks/032-ring-editor-red-refusals/F1.md (edit)
- Review rounds: 2 (round 1: code approved with one `risk`: the pending `/sofa ring add` relied only on
  GET_ITEM_INFO_RECEIVED / ITEM_DATA_LOAD_RESULT firing on Forever, unproven; fixed in round 2 with a
  `C_Timer.After` poll fallback, about 1 s x 10, then add unchecked as before so the command is never silent.
  Round 2: code APPROVE, security PASS, UI APPROVE.)
- Coder model: opus (Sensitive: yes)
- Security: PASS (no findings, both rounds)
- Design: APPROVE (no findings; new chat line `Rings can't hold <name>.`, drop reuses the red `Rings can't hold that.`)
- Tests: added refusal, toy, unloaded, pending-add, poll and timeout tests; item fixtures that are meant to be
  ring contents now have a spell. luacheck clean, busted 5388 passing, 0 pending
- Open nits:
  - A ring renamed while an add waits for item data gives "That ring no longer exists." (`Rings.lua`, pending
    adds store the ring ID).
  - Repeating the same `add` in the up-to-1 s window after the name loaded but before the poll/event finished
    the wait prints two lines ("Added ..." then "... is already in ..."). Harmless.
  - If `FinishItemAdd` ever raised inside `PollPendingItems`, remaining waits would sit until the next `add`
    (no known way to raise).
  - The timeout fallback prints "Added item:<id> ..." (the old wording); a friendlier follow-up line is a
    possible later spec.
  - The Add picker's "loading" placeholder rows are added unchecked (spec 018 1.6 now says so).
- Pattern conflicts: none
- Unverified: whether the item load events fire on Forever (no longer needed: polls cover it); how long a cold
  `/sofa ring add <id>` takes in practice (test plan D5); the drop refusal and chat refusal in game (A4, D3).
- Carry to test plan: retest A1, A3, A4 (reworded), A5, D1 and new D3-D6 (D5 needs a cold start).
- Carry to release: README/CHANGELOG 0.9.4 line, e.g. "Rings no longer accept items with no use (dragged onto
  the ring editor or added with /sofa ring add), like the Add picker. Items already in rings stay."
  CurseForge description needs the README change pasted by hand.
