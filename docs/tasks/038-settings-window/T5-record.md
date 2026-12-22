# Record: T5: Connect Settings with the ring editor
- Completed: 2026-12-22
- Files: Sofabound/RingEditor.lua, RingEditorState.lua, SettingsWindow.lua, Rings.lua, AHBuyConfirm.lua, AHXShortcuts.lua,
  AHSearchShortcuts.lua, AHSellPlace.lua (edit); tests/settings_window_spec.lua, ring_editor_window_spec.lua,
  ring_editor_state_spec.lua, ring_editor_split_spec.lua, ring_editor_place_spec.lua, rings_spec.lua, ah_buy_confirm_spec.lua,
  ah_search_shortcuts_spec.lua, ah_sell_place_spec.lua, ah_x_shortcuts_spec.lua, static_spec.lua (edit)
- Review rounds: 2
  - Round 1: with Settings or the ring editor open over Blizzard's Buy dialog, an event could give A back to Buy Now for up to 0.2 s,
    so A could buy. Fixed: the dialog never takes A and B while either window is shown, and gets them back at its next poll.
  - Round 2: no must-fix findings.
- Coder model: opus (Sensitive: yes)
- Security: PASS (the same finding fixed; one low finding older than T5, under open nits)
- Design: APPROVE (a comment's wording fixed)
- Tests: updated eleven spec files; luacheck clean, busted 5597 passing, 0 pending
- Decisions the spec doesn't settle (accepted in review):
  - On the editor's Settings button, Y still places the ring, LB/RB change ring and B goes to the ring list. With no rings there is no Y,
    and Left or B goes back to New Ring.
  - A mouse click on it during a move only ends the move, with the Style list open only closes the list, and with a popup open does nothing.
  - B Back finds the ring by its saved record, and focus lands on the ring's card.
  - `Internal.Redraw` re-takes the window's keys, because a changed setting can make another module bind them (Bumper Tab Switching: LB/RB).
  - A window check that raises counts as shown in the Auction House modules, and as not shown in `Rings.lua`.
- Open nits:
  - Older than T5, low: `RingEditorPlace.lua:62-69, 77-82`. While placing over an open Buy dialog, A can still buy if the player has moved
    the action bar off A, because placing binds only the bar's own keys. Suggested fix: bind an inert `PAD1` when it isn't one of them.
  - Older than T5: `AHBuyConfirm.lua:203`. The A/B icons stay on the Buy dialog while a Sofabound window over it has those keys.
  - Older than T5: `TabSwitch` re-binds LB/RB on its own events while a window is open, until the window's next poll. A press in that gap
    switches a Blizzard tab.
- Unverified: whether the client sends the input transition event before the same press picks its binding. The fix doesn't depend on it.
- Carry to T6: opening Settings while placing
- Carry to test plan:
  - The editor's Settings button is clear of the border and close X, its arrow and highlight aren't cut off, and it looks fine at full
    brightness above the dim while a popup is open.
  - Switch windows with real presses (A on Settings, B back, Edit Rings): it looks like one switch, nothing extra happens on the release,
    and the player's own keys work afterwards.
  - With the Buy dialog open, open Settings, then the ring editor: A never buys. After closing, A and B work on the dialog again almost
    at once. Also pick up the controller after opening Settings with the mouse, and press A.
  - With the Auction House open, X in the Defaults dialog neither buys nor posts.
  - Open Settings by `/sofa settings` and by the minimap while placing a ring: placing ends with its undo, and the keys are freed.
