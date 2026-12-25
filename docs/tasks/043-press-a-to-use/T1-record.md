# Record: T1: Use the lit slice with A, and close with B
- Completed: 2026-12-25
- Files: Sofabound/Ring.lua, RingFlick.lua, Rings.lua, RingDisplay.lua (comments), AHBuyConfirm.lua (edits); tests/ring_press_a_spec.lua (new);
  tests/ring_spec.lua, ring_flick_spec.lua, ring_flick_button_spec.lua, ah_buy_confirm_spec.lua, camera_hold_spec.lua, static_spec.lua (edits)
- Review rounds: 2
  - Round 1: with the Auction House's Buy dialog up, its 0.2 s poll took A back from an open ring, so A bought the item. Fixed: `AHBuyConfirm`'s `Bind`
    holds off while `Ring.IsPressOpen()`.
  - Round 2: both approved.
- Coder model: opus (Sensitive: yes)
- Security: PASS (the same Auction House finding fixed; two low `risk` findings left for the in-game test, below)
- Design: not needed (UI: no)
- Tests: Press A in and out of combat, in both displays, with Blizzard's SecureHandlers.lua; luacheck clean, busted 6114 passing, 0 pending
- Open nits: a stick key's release that arrives as a DOWN can leave a slice lit, or make one push not move it (A still uses what's lit). Three
  overlong comment lines in `Ring.lua` (34, 282, 1372).
- Unverified: N1-N4. Also a Blizzard pop-up (such as a party invite) that comes or goes while a ring is open may take A. With the Buy dialog up, the worst case
  is an unintended purchase. **The user hasn't separately accepted this**: say so in the final report.
- Carry to T2, T3 and the test plan: added to their files and the index.
