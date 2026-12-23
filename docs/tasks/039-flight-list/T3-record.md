# Record: 039 T3: Connect the list to the flight map: cursor, keys, focus and combat
- Completed: 2026-12-23
- Files: `FlightList.lua` (new), `WindowKeys.lua`, `WindowFocus.lua`, `Sofabound.toc`, `.luacheckrc` (edits),
  `tests/flight_list_spec.lua` (new), `tests/static_spec.lua`, `tests/window_keys_spec.lua`, `tests/window_focus_spec.lua`,
  `tests/ring_editor_spec.lua`, `tests/tab_switch_spec.lua` (edits)
- Review rounds: 1 (both reviewers approved, nits and low findings only)
- Coder model: opus (Sensitive: yes)
- Security: PASS (three low findings, below)
- Design: not needed (UI: no)
- Tests: 86 in the new spec file; new static checks for the two cursor calls, `TakeTaxiNode`, and hooks, scripts, clicks and scrolls on the
  map; luacheck clean, busted 5682 passing, 0 pending
- Decisions: LB pressed with Down held keeps the row moving and aimed until release, then switches. With a direction held as the map
  opens, nothing is aimed until release. An unreadable key counts as held for the hand-over but stops a repeat. Both reviewers' checks of
  the other `WindowKeys` and `WindowFocus` users found no change for them
- Open nits: `LetGo` hides the panel before freeing the keys, so an error in `Hide` would keep them bound (no trigger known); LB/RB can be
  taken while one is held; with lockdown before our handler, `IsKeyDown` is read every frame of combat; `FollowCursor` builds names every
  frame in the Map; no test that the `OnUpdate` is removed after closing, or for a second fight in one opening; the static map check
  misses a renamed reference
- Unverified: combat starting with the map open (P5, risk accepted by the user 2026-12-23), by unit tests only
- Carry to test plan: Alt-Z probably closes the flight map for good (its `OnHide` calls `CloseTaxiMap`, from the export), so expect the
  list to go with it and LB/RB and the D-pad to work normally afterwards
- Carry to test plan: with the map open but unfocused, hold LB, toggle UI focus back to the map, let go, then close it: LB/RB targeting
  still works normally
- Carry to test plan: D-pad hand-over and held repeat feel right, and focus with LT/RT to the bags and back
