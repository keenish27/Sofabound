# Record: 039 T2: Build the panel, its rows, looks and prompts
- Completed: 2026-12-23
- Files: `FlightListPanel.lua` (new), `Sofabound.toc` (edit), `.luacheckrc` (edit), `tests/flight_list_panel_spec.lua` (new),
  `tests/wow_stubs.lua`, `tests/static_spec.lua`, `tests/ring_editor_spec.lua` (edits)
- Review rounds: 1 (both reviewers approved, nits only)
- Security: not needed (Sensitive: no; the reviewer agreed)
- Design: APPROVE (one optional nit)
- Tests: 12 in the new spec file, static counts updated for one more file; luacheck clean, busted 5591 passing, 0 pending
- Decisions: `OtherText()` and `Widgets()` (tests only) added to the panel's API. The shared-tooltip check (spec 023 AC17) allows one exact
  line, once, for `GameTooltipMoneyFormat`, which the Design needs; its pattern is unchanged
- Open nits: the scroll position is kept between openings (lists over 25 slots); tests don't check the glow's scale and second anchor, or
  the row fonts and no-wrap; the panel spec clears its global strings only at the end of a test; a price 195 or wider would give the name a
  width of 0, which may mean "no limit"
- Unverified: how the glow, arrow, row bar and ellipsis look in game
- Carry to T3: the panel's API and when to call `Reveal` (in its task file)
- Carry to test plan: in the List, the glow's bottom edge and the footer look as in the Settings window; a short list's footer looks right
  beside the map's lower half; the arrow doesn't cover a name's start; the row's bar looks clean; a long name is cut with an ellipsis before
  its price; the Map footer is fully on screen
