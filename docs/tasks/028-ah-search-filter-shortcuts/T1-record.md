# Record: T1: Add the AHSearchShortcuts module (conditions, Select/Start bindings, cursor moves, icons, combat)
- Completed: 2026-12-07
- Files: Sofabound/AHSearchShortcuts.lua (new), Sofabound/Sofabound.toc (edit), .luacheckrc (edit),
  tests/wow_stubs.lua (edit), tests/static_spec.lua (edit), tests/ah_search_shortcuts_spec.lua (new),
  tests/stubs_spec.lua (edit: its "fake still raises" probe uses `SelectFirstButton`, since
  `SetTargetButtonForFrame` is now modelled), tests/tab_switch_spec.lua (edit: saved-defaults list)
- Review rounds: 1 (approved first round; nits only)
- Coder model: opus (Sensitive: yes)
- Security: PASS (no findings needing a change)
- Tests: new ah_search_shortcuts_spec (load, setup skips, AC1 to AC6 module parts), new stubs
  (`MakeSearchBar`, `SetSearchBarShown`, fake `SetTargetButtonForFrame` with combat refusal and a shared
  call log), static checks (third smart-navigation exception for exactly three lines; `OpenMenu` /
  `SetMenuOpen` ban everywhere, comments included). luacheck clean, busted 5109 passing, 0 pending.
- Deviations accepted in review: `SetTargetButtonForFrame` is banned as a whole name in every file
  (comments included) except the three allowed lines; the poll also stops in combat after lockdown;
  presses also refuse under the Combat addon restriction; a raising `QuantityPicker.IsOpen` /
  `RingEditor.IsShown` read counts as blocking, a missing module as not blocking.
- Open nits: (1) if lockdown has already started at `PLAYER_REGEN_DISABLED`, the bindings stay on
  inert buttons until combat ends, so Start won't open the game menu in that fight even after the AH
  closes (index's design, same as AHQuantityPicker; rare). (2) Another addon override-binding
  PADBACK/PADFORWARD while the shortcuts are live gets the key taken back by the 0.2 s poll (by design).
- Unverified: AC7, AC8 (in game). Spec open question (does a focused EditBox get PADBACK/PADFORWARD
  before override bindings?) is not settled by the export: no edit box or shared gamepad code handles
  those keys; it's decided inside the client.
- Carry to test plan: press Select and Start while typing in the search box and note what happens
  (who gets the key; whether the box keeps keyboard focus after Start). Icons: about 101 px free
  between the box and Filter by export sizes; check the look (AC8). If Start seems dead at the start
  of a fight, that's open nit 1.
