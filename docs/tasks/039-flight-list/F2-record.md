# Record: 039 F2: The character window covers the flight list
- Completed: 2026-12-23
- Files: `Sofabound/FlightListPanel.lua` (edit), `tests/flight_list_panel_spec.lua` (edit), `tests/flight_list_spec.lua` (edit)
- Fix: while the map has focus, our panel is strata HIGH at level 2000. Otherwise it's MEDIUM at its own saved level
- Review rounds: 2 (1: strata DIALOG would hide red error text and mix with our own windows, so a second in-game test chose HIGH.
  2: code approved by both reviewers; raid warnings accepted by the user; docs nits fixed)
- Coder model: sonnet
- Security: not needed (Sensitive: no); the code review found nothing security-relevant
- Design: APPROVE for the code. Its one open finding, raid warnings, was settled by the user's acceptance and the spec wording
- Tests: 4 added, 1 changed; the key ones fail without the fix; luacheck clean, busted 5705 passing, 0 pending
- Accepted risk (user, 2026-12-23): the list may cover part of a raid warning, boss emote or event toast (HIGH too). From the export, not seen
- Unverified: the built version in game (only `/run` tests passed); the scroll bar, the ring editor left open and the Map footer in front;
  whether Blizzard's repeated `Raise` can lift a HIGH window past 2000; Blizzard's cursor arrow where the panel overlaps the map
- Branch `wip/039-f2`: the replaced DIALOG version. Never merge it
- Carry to test plan: added under "Retest after fixes", F2
