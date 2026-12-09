# Record: T2: Add the Gear tab to the Add slice picker, widen it, and the 0.9.4 notes
- Completed: 2026-12-08
- Files: Sofabound/RingPicker.lua, Sofabound/RingEditorState.lua, Sofabound/RingEditorAddPicker.lua,
  Sofabound/RingEditor.lua, tests/ring_picker_spec.lua, tests/ring_editor_spec.lua,
  tests/ring_editor_state_spec.lua, tests/ring_editor_drag_spec.lua, tests/ring_editor_scroll_spec.lua,
  tests/ring_editor_split_spec.lua, README.md, CHANGELOG.md (all edit)
- Review rounds: 2 (r1: addon code approved by code-reviewer and ui-designer; both asked for README
  "What it does" to name the Gear tab and equip-on-pick (AC7) and re-wrap long lines. r2: test/docs-only
  pass fixed README and added a Gear note-inset test; targeted checks approved)
- Coder model: sonnet (default)
- Security: not needed (Sensitive: no; nothing security-relevant flagged)
- Design: APPROVE (README AC7 wording fixed in round 2)
- Tests: tab order/labels/fit/flat cells, LB/RB/mouse, footer on Gear, rows/count/empty line, note on
  Gear, add/dim/full ring, AC4 rebuild on PLAYER_EQUIPMENT_CHANGED and BAG_UPDATE_DELAYED, 696/480/+48
  window, row width, state stepping; luacheck clean, busted 5327 passing, 0 pending
- Open nits:
  - RingEditorAddPicker.lua:3-4 header lists Gear last ("…Emotes, spec 030; Gear, spec 031"); list in
    drawn order and re-flow.
  - RingEditorAddPicker.lua:109 and :457-458 comments still call the note only an outside-filter note;
    on Gear it's a permanent explainer.
  - tests/ring_editor_spec.lua:1263-1277 "a full ring refuses as for other kinds" (Gear) writes saved
    data behind the picker, so A picks up slot 8 instead of reaching the refusal; it doesn't test a
    refusal (unreachable in play; refusal covered by ring_editor_drag_spec.lua:197/:375 and
    ring_editor_spec.lua:1086/:3118). Rename it, or fill via `Run("ring 1 add …")`.
  - tests/ring_editor_scroll_spec.lua:273-289 "note (Gear tab)" never puts items 601..612 in a bag, so
    only the worn item shows and it asserts 1 row. Add `wow.bags[0] = { size = 12 }` with items 602..612
    and assert 7 rows plus the bar, like the Toys test.
- Pattern conflicts: the picker prints full-ring and duplicate refusals to chat, where Blizzard shows
  red UIErrorsFrame text; kept on purpose, cleanup drafted as spec 032.
- Unverified: in-game visual check (Design), note fits one line at 480 px, AC6.
- Carry to test plan: the Design's in-game visual check, with Gamepad UI on and off: all eight tab labels
  visible, no overlapping tab art, Emotes' right art inside the 480 px picker, 696 px window on screen;
  the Gear note on one line, rows start one row lower with 7 visible, scroll bar at the right edge,
  empty line centred; title, close X and footer shift 48 px right while Add slice is open and return
  after B or close/reopen; Gamepad UI off: no footer or focus arrow, mouse clicks Gear tab and rows.
- Carry to release / report: the CurseForge description isn't updated by the release; paste the README
  changes there by hand.
