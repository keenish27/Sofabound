# Record: 039 F1: Targeting mode stays on after focusing the map with LB held
- Completed: 2026-12-23
- Files: `Sofabound/FlightList.lua` (edit), `tests/flight_list_spec.lua` (edit)
- Fix: LB and RB are taken only once neither is held, also by the `WindowKeys` poll. They're still given back at once
- Review rounds: 1 (both reviewers approved: one docs nit, fixed in `F1.md`, and two low findings)
- Coder model: opus (Sensitive: yes)
- Security: PASS (two low findings, below)
- Design: not needed (UI: no)
- Tests: 18 added, 15 of them fail without the fix; no existing test changed; luacheck clean, busted 5701 passing, 0 pending
- Open nits: `ReadKey` treats a nil from `IsKeyDown` as not held, for the D-pad too (the export documents the return as nilable; before
  changing it, check that the client doesn't return nil for a key that's up)
- Unverified: that Blizzard gets the release, so targeting ends (B2). The stubs can't show it. After combat: unit tests only (P5)
- Carry to test plan: retest B2 with View, as written. Moving focus from the bags may clear targeting by itself, so it proves less
