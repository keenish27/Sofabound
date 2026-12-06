# Record: T3: Add the Sell tab prompt and picker, the posting bans, the tooltip and the 0.9.3 notes
- Completed: 2026-12-05
- Files: Sofabound/AHQuantityPicker.lua (edit), Sofabound/Settings.lua (edit), .luacheckrc (edit),
  tests/wow_stubs.lua (edit), tests/static_spec.lua (edit), tests/ah_buy_confirm_spec.lua (edit),
  tests/settings_spec.lua (edit), tests/ah_quantity_picker_spec.lua (edit, N2 test only),
  tests/ah_quantity_picker_sell_spec.lua (new), CHANGELOG.md (edit), README.md (edit)
- Review rounds: 1 (code-reviewer APPROVE with 3 nits; security-reviewer PASS with 1 low finding)
- Coder model: opus (Sensitive: yes)
- Security: PASS (1 low finding left open, below)
- Tests: new ah_quantity_picker_sell_spec.lua (122 tests: SellPromptState, stubs, setup, missing pieces,
  AC5-AC7, AC9, AC11); posting bans and GetAvailablePostCount allowance in static_spec and
  ah_buy_confirm_spec; tooltip in settings_spec. luacheck clean, busted 5015 passing, 0 pending
- Decisions: T2's nit N2 fixed (another caller's open picker hides the AH prompt and unbinds X). Accepted
  deviations: the poll keeps running on a shown sell panel (Blizzard shows the panel before SetItem; the
  prompt can take up to 0.2 s); QuantityInput hidden closes the picker as Cancel; a missing or raising
  popup reader, list or multisell frame counts as a popup shown.
- Open nits:
  - ApplySell (AHQuantityPicker.lua:345-352) doesn't re-check PopupShown() or the input being shown at
    Okay; for up to 0.2 s after Blizzard's post warning appears (Post clicked with the mouse while the
    picker is open), A still applies. Harmless for what gets posted (confirm uses Blizzard's pendingPost).
    Fix: also return false on PopupShown() or a hidden input, plus a test.
  - ReadSell/ReadState (:536-548, :566-568) still read GetAvailablePostCount and the buy reads while
    another caller's picker is open (no such caller yet). Fix: skip the reads when otherPickerOpen.
- Unverified: BAG_UPDATE_DELAYED on Forever (registered under pcall); whether the footer fits below Post;
  AC8 and AC12 in game.
- Carry to test plan:
  - AC8: post on each sell panel while the (X) Quantity prompt is visible, and again after applying (the
    sell footer is a child of a VerticalLayoutFrame, unlike the buy footer).
  - After applying on a sell panel and posting, close the AH, enter combat, use the action bars and the
    gamepad spell flyout: no "Interface action failed", no blocked popup, no Lua errors.
  - Click Post with the mouse while the picker is open, then press A at once: note what happens.
