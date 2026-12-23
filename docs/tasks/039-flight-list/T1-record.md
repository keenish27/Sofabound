# Record: 039 T1: Read the flight points and add the list's selection model
- Completed: 2026-12-23
- Files: `FlightListData.lua` (new), `FlightListState.lua` (new), `Sofabound.toc` (edit), `.luacheckrc` (edit),
  `tests/flight_list_state_spec.lua` (new), `tests/wow_stubs.lua` (edit), `tests/ring_editor_spec.lua` (edit)
- Review rounds: 2 (1: no test proved the current point is preferred over the first row, added; 2: targeted check passed)
- Security: not needed (Sensitive: no; the reviewer agreed)
- Design: not needed (UI: no)
- Tests: 12 in the new spec file, the TOC order test extended; luacheck clean, busted 5579 passing, 0 pending
- Decisions: point slots also carry `label`, the name without its zone. `Read()` skips a point whose name isn't a string
- Unverified: whether the client forgets the route count after a redraw. The stub assumes it does, and `Read()` always asks again
- Carry to T2: draw `slot.label`, not `slot.point.name`
- Carry to T2, T3: how to use the `MakeTaxiMap` stub (in their task files)
- Carry to T3: `New` and `SetPoints` don't accept nil, so hide the panel when `Read()` returns nil, on a redraw too
