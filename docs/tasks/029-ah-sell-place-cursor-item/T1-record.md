# Record: T1: Add the AHSellPlace module (transition tracking, placing, cursor to the gold box, combat, static checks)
- Completed: 2026-12-07
- Files: Sofabound/AHSellPlace.lua (new), Sofabound/Sofabound.toc (edit), .luacheckrc (edit),
  tests/wow_stubs.lua (edit), tests/ah_sell_place_spec.lua (new), tests/static_spec.lua (edit),
  tests/ah_buy_confirm_spec.lua (edit), tests/ah_search_shortcuts_spec.lua (edit),
  tests/tab_switch_spec.lua (edit: its "0.3.0 DB starts with everything on" test lists every default)
- Review rounds: 1 (code review APPROVE, security PASS; no code or test changes requested)
- Coder model: opus (Sensitive: yes)
- Security: PASS (no findings above low; two low `risk` notes, see Unverified)
- Tests: added tests/ah_sell_place_spec.lua (73 tests), new stubs (`C_Cursor.GetCursorItem`,
  `wow.SetCursorItem`, `wow.MakeSellPlacement`, `NewItemLocation` opts), per-file static checks;
  luacheck clean, busted 5201 passing, 0 pending
- Open nits: no test for setup skipping when a price panel lacks `IsShown`, nor for a token panel
  without `HookScript` being dropped quietly (`tests/ah_sell_place_spec.lua:233-245`)
- Decisions: setup reads the starting `onSell` without placing (a setup delayed by combat while already
  on Sell isn't a transition); test helper `AHSellPlace.GetUpdateFrame()`; the header doesn't name the
  APIs the static checks count or ban; the cursor docs file is `CursorDocumentation.lua`.
- Unverified: placement runs from the module's own `OnUpdate` (no key press on the stack), not from an
  `OnClick` like probe P1. No API on that path is `HasRestrictions`, so both reviewers expect no
  difference. Posting/buying after placement: risk accepted by the user 2026-12-07.
- Carry to test plan: AC7/AC8 after `/reload`: a failed-action message there points to the `OnUpdate`
  calling context; also check the commodity price list loads after placement. AC7/AC9: post and buy
  afterwards (accepted risk).
