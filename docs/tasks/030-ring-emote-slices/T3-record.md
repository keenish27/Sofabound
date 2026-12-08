# Record: T3: Add the Emotes tab to the Add slice picker, and the 0.9.4 notes
- Completed: 2026-12-08
- Files: Sofabound/RingPicker.lua (edit), Sofabound/RingEditorState.lua (edit),
  Sofabound/RingEditor.lua (edit), Sofabound/RingEditorAddPicker.lua (edit), README.md (edit),
  CHANGELOG.md (edit), tests/ring_picker_spec.lua, tests/ring_editor_spec.lua,
  tests/ring_editor_state_spec.lua, tests/ring_editor_drag_spec.lua, tests/ring_editor_scroll_spec.lua,
  tests/ring_editor_split_spec.lua (edits)
- Review rounds: 1 (code-reviewer and ui-designer both approved with nits only; the README tip and
  CHANGELOG line that called the wider window "the Add slice window"/"wider than the editor" were reworded
  by the orchestrator to the reviewers' wording: "the ring editor is wider while the Add slice picker is
  open". Docs only, no addon change)
- Coder model: sonnet (default)
- Security: not needed (Sensitive: no)
- Design: APPROVE (no must-fix findings)
- Tests: added/updated in the six specs above (Emotes rows, seven tabs, fit at 418 ≤ 448, 52 px flat
  tabs, 664/600 window width and x +32/0 anchor on every path), luacheck clean, busted 5295 passing,
  0 pending
- Downgrade check: confirmed. 0.9.3's `RingData` (238926e) has KINDS item/spell/mount/pet/toy;
  `IsValidSlice` needs a known kind and a positive whole-number ID; `CleanSlices` rewrites the list in
  place and `Normalize` runs it at load. So 0.9.3 or older deletes emote slices; the note is in README
  and CHANGELOG.
- Open nits:
  - `tests/ring_editor_spec.lua:2337-2338`: layout test checks the picker against an imagined wide box
    without opening the picker (the drag spec asserts the real sizes).
  - `tests/ring_picker_spec.lua` "ignoring case" sort test doesn't actually prove case is ignored.
  - No test for the window narrowing when the ring is deleted with the Add slice picker open (code is
    right via `Sync` → browse).
  - Comment wrapping: `RingEditorAddPicker.lua:3` (awkward list, long line), `RingEditorState.lua:8`.
  - README: 0.9.1's mouse-over note (gold glow on slots, gray band on rows) was dropped, not moved.
- Unverified: real-font fit of seven tabs; how the window widening/narrowing looks; names from the
  client's emote globals (AC3); playing emotes (AC7).
- Carry to test plan: seven tabs fit with real fonts and look like Blizzard's, nothing over the border;
  opening Add slice moves the editor's title, close X and footer 32 px right while the left edge, ring
  list, grid and Back button stay still, and they move back on Back, B and close/reopen; empty line
  centred and scroll bar at the list's right edge; flyout style with 3+ emote slices: the tooltip names
  the aimed one.
- Carry to release: the CurseForge description isn't updated by the release; paste the README changes
  (New in 0.9.4, the "What it does" rings line, Controller tips, 0.9.1 removed) there by hand.
