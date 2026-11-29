# Test plan 020: List scroll bars and an Auction House quantity picker

Spec: docs/specs/020-list-scroll-bars-and-ah-quantity-picker.md
Tasks: docs/tasks/020-list-scroll-bars-and-ah-quantity-picker.md
Branch: spec/020-list-scroll-bars-and-ah-quantity-picker
Client: WoW Forever, Interface 16001. Release under test: v0.8.1

Automated checks already passed: luacheck 0 warnings / 0 errors (57 files); busted 2294
successes / 0 failures / 0 errors / 0 pending with the Blizzard export; TOC `## Version: 0.8.1`
equals the newest CHANGELOG heading `## 0.8.1`; Interface 16001; every `.lua` file is in the TOC
(`ScrollList.lua` after `ControllerUI.lua`, `AHQuantityPicker.lua` after `AHBuyConfirm.lua`);
SavedVariables unchanged (`SofaboundDB`, `SofaboundCharDB`); static checks: no `ahqty` command
left, no `StackSplitFrame` / smart-navigation object / `GamepadMode` / purchase-function use.
Unit tests cover the scroll maths, the bar, mouse scroll, the stick driver, the prompt, every
auto-close path, stepping and hold timing, bumper pause, footers and the setting. The stubs can't
model the real look, clipping, art, hit testing, the client's key auto-repeat, or taint.

AC1 (taint spike) already PASSED in game for `ApplyQuantity` via the temporary command. Part D
re-runs it with the finished picker.

## Setup

Install per CLAUDE.md "Installing" (delete the installed `Sofabound/`, copy the repo's in), then
`/reload`. `/sofa` shows v0.8.1. Keep `/console scriptErrors 1` on. You need:
- a controller connected, and a mouse;
- a ring editor with many entries: bags with 9+ items, a character with spells, professions,
  mounts, pets and toys (some tabs with few entries, ideally one with exactly 8 and one empty);
- the Auction House open, with a cheap commodity (herbs, cloth) that has plenty of supply, and a
  second one with small supply; a gold balance big enough for a small buy.

Signal for taint or errors (taint.log isn't written on Forever): **no Lua error popups, no
"Interface action failed", no ADDON_ACTION_BLOCKED, no "blocked from an action only available to
the Blizzard UI"**. Any of these in any step is a FAIL: note the step.

Tags: **[E]** essential, **[N]** nice-to-have. **RECORD** steps need an exact answer written down.

## A. Add slice picker scroll bar (AC2, AC6, AC7, AC8)

Open `/sofa rings`, select a ring, open the Add slice picker.

| # | Pri | Do | Expected | AC |
|---|---|---|---|---|
| A1 | E | Open the picker on a tab with more than 8 rows. | A MinimalScrollBar-look bar on the right edge of the rows, first row to last. Thumb size looks proportional to visible rows, at the top. Rows still truncate names and don't run under the bar. **RECORD** if the bar art is missing or plain colour (atlas names unverified), or if the thumb middle looks stretched. | AC2 |
| A2 | E | Visit all six tabs. | Bar shown only where rows overflow. Hidden with 8 or fewer rows (7 on Toys with the note) and with 0 rows (empty text). | AC2 |
| A3 | E | Toys tab with the outside-filter note showing and many toys. | Note keeps one row's height above the list, the bar starts below it. | AC2 |
| A4 | E | Mouse wheel over the rows. | One row per notch, focus unchanged while the focused row stays fully visible. Check the wheel works with the pointer over a row (not just the gap). **RECORD** if wheel does nothing over rows. | AC7 |
| A5 | E | Drag the thumb to the bottom, then the middle. | List follows smoothly. If the focused row becomes cut off, focus jumps to the visible row nearest the centre. Repeat once with `/console useUiScale 1` and a UI scale other than 1 (or change in Video settings) and confirm the thumb tracks the pointer. | AC7 |
| A6 | E | Drag the thumb to a part-row offset (a half row visible at top and bottom). | Rows are clipped at the list's top and bottom edges (half row shows half). | AC2 |
| A7 | E | **Carry from T3.** With a part-row offset, click the bottom edge of each tab and of the Toys note. | Nothing is added and no row is picked from a widget sitting over the tabs or note. If something is added, FAIL (note which tab). | AC2 |
| A8 | E | Controller: D-pad up/down through the list, past the visible edge. | Focus moves one row; the list scrolls just enough to show the row fully (instant). | AC6 |
| A9 | E | Switch tabs, close and reopen the picker, then add an item (A) so the list rebuilds. | Focused row follows today's rules, list scrolled to show it, never blank space past the end. | AC6 |
| A10 | N | Bag change while scrolled near the end (use or sell an item). | List stays valid, offset clamps. | AC6 |

## B. Right-stick scrolling (AC3, AC4, AC5)

Controller mode, Add slice picker open on a long list.

| # | Pri | Do | Expected | AC |
|---|---|---|---|---|
| B1 | E | Tilt the right stick down gently, then fully. | List scrolls smoothly pixel by pixel, faster when tilted further. Down moves towards the end, up towards the top. **RECORD** whether the speed feels right (default 800 px/s is our pick) and whether it hitches. | AC3 |
| B2 | E | While scrolling, watch the focused row. | Focus is always a fully visible row near the list's centre, never a half-cut row. | AC4 |
| B3 | E | While scrolling, watch the camera. | Camera does not turn. | AC5 |
| B4 | E | **RECORD** `/dump GetCVar("SmartNavigationScrollSpeed")` (macro it) | A number, or nil. If nil, the built-in default is in use; scrolling must still work. | AC3 |
| B5 | E | Release the stick. | Scrolling stops at once (relies on a (0,0) stick event). | AC3 |
| B6 | E | Tilt the stick on a list that fits (few rows). | Nothing scrolls, camera still doesn't turn. | AC5 |
| B7 | E | **Carry from T4.** Hold the right stick down, then close the picker (B) or editor (Escape) while holding. | Scrolling stops. **RECORD** whether the camera jumps when released. After closing, the right stick turns the camera again. | AC5 |
| B8 | E | Hold the stick and enter combat is hard; instead open the picker, then switch to mouse (move the mouse, use keyboard) and tilt the stick. | No scrolling. Switch back and the stick scrolls again. | AC5 |
| B9 | N | **Carry from T4.** With the picker open, change interface style (Esc > Options > Interface, if present) and then move the right stick. | No stuck camera after the editor closes; **RECORD** any stuck state. | AC5 |
| B10 | N | Leave the picker open and close the editor via the Back button, B, and Escape in turn, each time with the stick tilted. | Stick released each time, camera works afterwards. | AC5 |
| B11 | E | Mouse scroll and drag (A4, A5) still work after stick use. | Yes. | AC7 |
| B12 | E | **In-game follow-up.** Controller mode, long list: look at the scroll bar thumb. | A right-stick up/down icon (your controller's set, e.g. "R") sits centred on the thumb, like the professions list, and moves with it while scrolling. Thumb dragging with the mouse still works through it. | AC5 |
| B13 | E | Same, on a list that fits, and after switching to mouse mode. | No icon (no bar, or stick not active). Switch back to the controller and it returns. **RECORD** which icon shows on a PlayStation controller, if you have one. | AC5 |

## C. Quantity picker prompt, look and mouse (AC9, AC10, AC12, AC16, AC17)

Controller mode, AH open, Buy tab, open a commodity's buy panel.

| # | Pri | Do | Expected | AC |
|---|---|---|---|---|
| C1 | E | Open a commodity; look at the footer area right after selecting. | A "(X) Quantity" prompt inside the buy panel, centred below the Buy button (moved after the first test), **greyed** while results load, normal once loaded. **RECORD** the label text (`AUCTION_HOUSE_QUANTITY_LABEL`, trailing colon?), whether it is fully visible and not too close to the Buy button (offset 0,-16), and whether grey stays up to about 0.2 s after load. | AC9 |
| C2 | E | Press X while the prompt is grey. | Nothing happens (X is swallowed; Blizzard's X action doesn't run either). **RECORD** if Blizzard did something. | AC9 |
| C3 | E | Select a commodity with zero supply (or one that sold out). | Prompt hidden. | AC9 |
| C4 | E | Press X with the prompt ready. | Picker opens, bottom-left above the quantity box, clamped to screen, in the stack-split look: 172x96, money-frame background filling it correctly (**RECORD** if the art is wrong), right-aligned amount, two arrows, Okay and Cancel with the right labels. Starts at the box's quantity (1 if empty). The prompt hides. **RECORD** whether mouse clicks fall through it. | AC10 |
| C5 | E | Click the left and right arrows, then Okay, with the mouse. | Arrows step by 1, disabled art at the ends (pushed and disabled art look right). Okay applies the amount: box, unit price, total and Buy button update as if typed, picker closes. | AC10, AC12 |
| C6 | E | Open again, change the amount, click Cancel. | Closes, box unchanged. | AC12 |
| C7 | E | Open the picker on an item with supply of 1. | Both arrows disabled; A applies 1. | AC10 |
| C8 | E | Press X twice quickly. | Second press does nothing. | AC10 |
| C9 | E | Options > AddOns > Sofabound > QoL: find "Auction House quantity picker". | Checkbox below "Auction House buy confirmation", default on, tooltip about X opening a number picker. It isn't greyed when the bumper master or buy confirmation is off. | AC16 |
| C10 | E | With the picker open, untick the checkbox (via a mouse); or untick first and look at the panel. | Picker closes at once without applying, prompt hidden. Ticking it again brings the prompt back without reload. | AC16 |
| C11 | E | Mouse and keyboard only (no controller active): open a buy panel. | No prompt, no picker; AH and spec 006 unchanged. | AC17 |

## D. Stepping, footer, bumper pause and the buy flow (AC1, AC11, AC13)

| # | Pri | Do | Expected | AC |
|---|---|---|---|---|
| D1 | E | Open the picker. Tap D-pad right and left. | Plus and minus 1 per tap, no wrap, stops at 1 and at the supply. | AC11 |
| D2 | E | Hold D-pad right. | First repeat after about 0.4 s, then about every 0.1 s, then steps of 10 after about 1.5 s. **RECORD** feel. Release stops it at once. | AC11 |
| D3 | E | Press LB and RB. | Minus and plus 10 per press, clamped, arrows disable at the ends. The AH tab does **not** change and TabSwitch's bumper icons are hidden while open. | AC11, AC13 |
| D4 | E | Look at the picker footer. | Below the picker: (D-pad left/right icon) Amount, (LB / RB) +-10, (A) Okay, (B) Cancel. **RECORD** the look: combined D-pad icon, the LB / RB slash pair, the "+-10" glyph, centred under the picker, label text. | AC13 |
| D5 | E | Close with B, then with A. | Footer gone, the "(X) Quantity" prompt back, bumpers switch AH tabs again, TabSwitch icons back. | AC13 |
| D6 | E | Hold D-pad right while the AH supply changes (another player buys, or wait on a busy item). | Maximum follows a lower supply and the amount clamps. **RECORD** if the hold stops early. Supply dropping to 0 closes the picker. | AC11 |
| D7 | E | **AC1 re-run.** X, step to a small amount, A, then click Blizzard's **Buy**, confirm with spec 006's **A**. Then repeat using the gamepad to press Buy. | Purchase completes for exactly that amount. No Lua error, "Interface action failed" or ADDON_ACTION_BLOCKED. | AC1 |
| D8 | E | Repeat once with a typed quantity, press Escape, then close the AH. | Works, no errors. | AC1 |
| D9 | E | After D7, Escape and AH close; reopen the AH. | Prompt and picker behave on the second visit. | AC17 |

## E. Auto-close paths (AC14)

For each, open the picker first, then trigger. Expected: picker closes, **no change applied** to the
box, bindings and footers release, bumpers work again.

| # | Pri | Do | Expected | AC |
|---|---|---|---|---|
| E1 | E | Click another item or go back to the browse list. | Closes. | AC14 |
| E2 | E | Close the AH (Escape). | Closes; no stuck footer. | AC14 |
| E3 | E | Switch to another window so the AH loses controller focus (e.g. open a bag), if reachable. | Closes. | AC14 |
| E4 | E | Move the mouse or press a key to enter mouse mode. | Closes. | AC14 |
| E5 | E | Enter combat with the picker open (get attacked outside a city, or a duel timer). | Closes. After combat the prompt returns. No ADDON_ACTION_BLOCKED. A, D-pad and bumpers act normally in combat. | AC14 |
| E6 | E | Open the picker, then click Blizzard's **Buy** with the mouse. | Picker closes first; spec 006's Buy dialog then takes A and B and works. | AC14 |
| E7 | N | **Carry from T6.** With the ring editor open over the AH, check the prompt. | "(X) Quantity" prompt hidden while the editor holds X. Picker B versus a spec 008 ring's B if a ring opens over the AH: **RECORD** any clash. | AC14 |
| E8 | N | **Carry from T6/T7.** Release feel: are keys acting on release (not press) odd? Any key left stuck after closing? | **RECORD** any problem. | AC14 |

## F. Regressions and static (AC8, AC15, AC17, AC18)

| # | Pri | Do | Expected | AC |
|---|---|---|---|---|
| F1 | E | Spec 004: with no picker open, LB/RB switch AH tabs. | Works. | AC17 |
| F2 | E | Spec 006/007: buy with Blizzard's Buy, A confirm; the old (X)/prompt footer from 007 still draws. | Works as before. | AC17 |
| F3 | E | Editor and ring editor lists other than the Add picker (ring tabs, slot picker). | No scroll bar, no change. | AC2 |
| F4 | E | `/sofa help`. | No `ahqty` command listed. | AC18 |
| F5 | E | `/reload`, check the Add picker and the checkbox state persist (checkbox stays as set). | Yes; scroll position isn't saved. | AC16 |
| F6 | E | Throughout all steps. | No taint messages, no Lua errors (this includes `OnGamePadStick` on the editor frame and `HookScript` on the AH buy panel and Buy dialog). | AC15 |

## Result to report

For each failed or RECORD step: step number, what you saw, and any chat or error text.

## In-game results

Run 1, 2026-11-29:

| Item | Result |
|---|---|
| AC1 spike with `/sofabound ahqty` (T1, before Part B) | PASS (Buy by mouse and gamepad, spec 006 A; no taint or errors) |
| Ring editor Add slice picker scroll bars (A) | PASS (user: "scroll bars worked as expected in ring ui") |
| Quantity picker opens on X and applies (C, D) | PASS (user: "picker worked") |
| D-pad ±1, hold repeat speeds up and switches to ±10 (D1, D2) | PASS |
| LB/RB ±10 (D3) | PASS |
| (X) Quantity prompt position (C1) | FAIL: cut off below the buy panel by the AH border. Fixed: moved inside the panel below the Buy button |
| Requested addition | Right-stick hint icon on the scroll thumb, like Blizzard's lists. Added (B12, B13) |

Run 2, 2026-11-29: footer position and right-stick hint checked after the fixes. PASS
(user: "looks good").

User sign-off 2026-11-29: approved. Not reported one by one: the remaining checklist rows (auto-close
paths E, regressions F, RECORD items). Issues found in later use go into a new spec.
