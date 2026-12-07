# Test plan 027: AH quantity picker on the Sell tab (reusable picker)

Spec: docs/specs/027-ah-sell-quantity-picker.md
Tasks: docs/tasks/027-ah-sell-quantity-picker.md
Branch: spec/027-ah-sell-quantity-picker
Client: WoW Forever, Interface 16001. Release under test: 0.9.3 (untagged, no version bump)

Automated checks: see the addon-tester report (luacheck 0 warnings, busted 5015 passing with 0 pending,
TOC version 0.9.3 equals the newest CHANGELOG heading, Interface 16001). The stubs can't show taint,
whether the footer fits below Post, or real Blizzard posting. This run checks those.

## How to use this plan

- Mark each step **P**, **F**, **D** (deferred, say why) or **U** (untested). Never mark P for something
  you did not see. D and U are not passes.
- Keep `/console scriptErrors 1` on. Watch throughout for Lua errors, "Interface action failed" and
  blocked-action popups. "Interface action failed" shows once per load, so **`/reload` before each
  posting or combat step**.
- If something fails, write down the step ID, exact message, which panel (commodity, item, buy),
  combat or not, and whether you did `/reload` since the install.

## Install

1. Delete the installed `Sofabound/` folder (and any older copy under a former folder name) from
   `/Applications/World of Warcraft/_forever_/Interface/AddOns/`, then copy the repo's `Sofabound/`
   folder in. Do not copy over it.
2. Log in and `/reload`.

## Setup

- Use a controller with Gamepad UI on. Stand at an Auction House.
- For the **commodity panel**: a stack of a commodity (herbs, ore, cloth) with at least 5 in the bags.
- For the **item panel** (AC8 / R2): a stackable non-commodity item with at least 3 in the bags, if you
  have one. Earlier AH searches never returned; if they still don't, mark the R2 steps D and say so.
- "Prompt" means the footer **(X) Quantity** below Blizzard's Post button.

## A. Riskiest first: posting after applying, taint, combat

- **A1** (AC8, AC7) `/reload`. Open the AH, Sell tab, put the commodity stack in. Expected: the prompt
  shows below Post. Note it. Press **X**, set 2 less than the maximum with D-pad/LB, press **A**. Expected:
  picker closes, Quantity, Deposit, Total and the Post button update. Press Blizzard's **Post** with the
  controller, accept the post warning if it appears. Expected: the auction posts with that quantity; no
  "Interface action failed", no blocked popup, no Lua error.
- **A2** (AC8) `/reload`. Same panel, put the stack in, do NOT use the picker. While the prompt is
  visible, post normally (Post, then the warning). Expected: posts, no errors. (Baseline: the prompt
  being visible alone causes no taint.)
- **A3** (AC8, R2) Item panel, `/reload`. Put the item (3 or more) in, X, pick 3, A, Post (accept the
  warning). Expected: all 3 auctions post, the multisell progress bar completes, no errors, posting
  doesn't stop. Mark D if you can't test it.
- **A4** (AC8) Item panel, `/reload`, put the item in, prompt visible, post it without using the picker.
  Expected: posts, no errors.
- **A5** (AC8) After A1 (or A3), close the AH, enter combat (a target dummy or any mob), use the action
  bars and open Blizzard's gamepad spell flyout. Expected: no "Interface action failed", no blocked
  popup, no Lua error. (`/reload` first if you want a clean once-per-load signal.)
- **A6** (AC9) Out of combat with the picker open, enter combat (or get pulled). Expected: the picker
  closes at once, the box is unchanged, A/B/D-pad/bumpers do their normal actions. Nothing opens or
  binds while in combat; the prompt is gone.
- **A7** (AC9, T3 nit) With the picker open, click **Post** with the mouse so Blizzard's post warning
  appears, then press **A** straight away. Expected: the picker closes when the warning shows. Note
  exactly what happens (does A apply anything, any error?). Then cancel or accept the warning.
- **A8** (T1 Unverified) Open the picker, press **Alt-Z**, then Alt-Z again. Expected: the picker is
  closed, and A and B do normal gamepad actions with no errors.

## B. The Sell tab prompt and picker

- **B1** (AC5, open question) Commodity panel with the stack in. Expected: the prompt is centred below
  Post and **fully visible, not cut off** by the panel's edge or the AH frame. Note anything clipped or
  overlapping. Repeat on the item panel.
- **B2** (AC5) Prompt hidden when: the stack has only 1 (quantity box hidden or max below 2); no item
  placed; mouse mode (move the mouse); the AH not focused (e.g. open the bags over it); the setting off
  (see D1). Expected: hidden in each, back when the condition ends.
- **B3** (AC5) Click Post (mouse) so the post warning shows. Expected: the prompt hides while the
  warning is up. On the item panel with multiple auctions, the prompt also hides while the progress bar
  shows. The same when the post error popup shows, if you can trigger one (e.g. too little gold for the
  deposit).
- **B4** (AC6) Type a number in the box (say 3), press X. Expected: the picker opens just above the
  quantity box, starting at 3. Close it with B. Set the box to 0 or more than you have, press X:
  starts clamped to 1 or the maximum.
- **B5** (AC6, AC7) Picker controls: D-pad left/right change by 1, hold repeats (about 0.4 s then
  quick, +/-10 after 1.5 s), LB/RB +/-10, arrows grey at the ends, no wrap, bumpers do not switch AH
  tabs while it's open. Press **A**: the amount applies and the picker closes. Reopen, change, press
  **B**: nothing changes. Mouse arrows, Okay and Cancel work too.
- **B6** (AC7) After A, Blizzard's **Max** button still sets the maximum, and Quantity, Deposit, Total
  update as if you typed.
- **B7** (AC9) With the picker open, each of these closes it as Cancel (box unchanged): switch to the
  Buy tab; close the AH; remove the item (right-click it out or drag another item in); move the mouse
  (mouse mode); open the bags so the AH loses focus; open the ring editor (`/sofa` editor);
  turn the setting off in Options. Note any that doesn't.
- **B8** (AC9) With the picker open, post or move part of the stack so the maximum drops but stays
  above 1 (for example, split some away in the bags). Expected: the value clamps down. Drop it below 1
  (remove all): the picker closes.
- **B9** (edge) Stack of exactly 2: both directions work once, arrows grey at ends, A applies.
- **B10** (edge) Switch from the Sell tab to Buy and back with the picker open: closes on the switch,
  the other panel's prompt shows once its conditions hold.

## C. Buy panel unchanged (spec 020, AC4)

- **C1** (AC4) `/reload`. Buy tab, search a commodity with several listings. Expected: (X) Quantity
  shows in its spec 020 place (greyed until a result row is selected, if that was the behavior). X opens
  the picker above the buy quantity box, D-pad/LB/RB/A/B as in B5, A applies, then buy with Blizzard's
  button as before. No errors.
- **C2** (AC4) On the buy panel, ring editor opened while the picker is open: the picker **closes as
  Cancel** (box unchanged, bumpers back, X prompt back after the editor closes). Press A right as the
  editor opens and note what happens (T2 N1).
- **C3** (AC4) Buy picker closes on combat, mouse mode, tab change and focus loss, and nothing
  binds in combat.

## D. Settings, mouse/keyboard, footer

- **D1** (AC11) `/reload`, Options > AddOns > Sofabound. Hover "Auction House quantity picker":
  tooltip says X on the buy or sell panel opens a number picker to set how many to buy or post. Turn
  it off: the prompt vanishes on the buy panel **and** both sell panels and X does nothing. Turn it on:
  back on all. Do this out of combat.
- **D2** (AC12) With Gamepad UI off or the mouse and keyboard only: use the Sell tab normally (drag
  an item in, type a quantity, Max, Post). Expected: works as before; no prompt, no errors.
- **D3** (AC12) With the controller, use the Sell tab without opening the picker: D-pad navigation,
  Blizzard's Max button, price box and Post all behave as before 0.9.3.

## E. Docs check

- **E1** (AC13) Read the in-game addon list or the CHANGELOG 0.9.3 entry: it includes the Sell tab line;
  README "New in 0.9.3" has the same.

## Results

### 2026-12-06, 0.9.3 (untagged), commit 6ec6d03, controller, Gamepad UI on

Reported together by the user. Steps the user said passed are **P**; the user couldn't get into combat
with the AH open, so the combat steps weren't run.

| Step | Result | Notes |
|---|---|---|
| A1 | P | |
| A2 | P | |
| A3 | P | |
| A4 | P | |
| A5 | U | Not run (reported with the combat steps). It doesn't need the AH open: close the AH first. |
| A6 | D | Can't be in combat with the AH open. |
| A7 | P | |
| A8 | P | |
| B1 | P | |
| B2 | P | |
| B3 | P | |
| B4 | F (F1) | Opens and starts at the right value, but the look is wrong: see F1. |
| B5 | P | Controls all work. |
| B6–B10 | P | |
| C1 | F (F1) | Works, but the same look problem as B4. |
| C2 | P | |
| C3 | P except combat | Closes on mouse mode, tab change and focus loss. The combat part is D (as A6). |
| D1–D3 | P | |
| E1 | P | |

**F1 (B4, C1), seen on both the buy and the sell panel:** with the picker open, Blizzard's yellow
gamepad cursor arrow stays visible next to the picker and footer, and the picker itself isn't
highlighted. On Blizzard's own quantity picker (stack split), the yellow arrow goes away and the
dialog itself is shown highlighted. Screenshots from the user showed our picker over the sell panel's
quantity box and over the buy panel, with the arrow still showing beside the footer on the sell panel.

### 2026-12-07, 0.9.3 (untagged), commit 4c2a831, controller, Gamepad UI on (retest after F1)

Reported together by the user: no "Interface action failed", no blocked popups and no Lua errors.

| Step | Result | Notes |
|---|---|---|
| F1-1 | P | |
| F1-2 | P | |
| F1-3 | P | |
| F1-4 | P | |
| F1-5 | P | |
| F1-6 | D | Couldn't get into combat with the AH open (the user thinks it needs PvP or a PvP server and being attacked). A6 and C3's combat part stay D. |
| F1-7 | U | Not run. The user will look at the glow colour later: Blizzard offers a focus colour choice, and the user plans a separate spec for respecting that colour across the addon. |

## Retest after F1 (run 2026-12-07: see Results)

F1's fix gives the picker its own focus glow, hides Blizzard's gamepad arrow while the picker is open and
brings it back at close (out of combat only), and makes D-pad up/down do nothing while it's open. These
steps are **untested again**, even where they passed before. Controller, Gamepad UI on, out of combat
unless a step says otherwise. `/reload` before each step.

- **F1-1** (B4, sell panel) Put the arrow on an AH button, then open the picker with X. Expected: the
  picker shows a focus glow over its whole frame, like Blizzard's stack split popup (split a bag stack to
  compare side by side: note any difference in colour, brightness or edges); **no yellow arrow** anywhere
  on screen; D-pad up/down **do nothing** (the AH cursor doesn't move behind the picker, no arrow appears).
  Wait 10 s: the arrow stays hidden. Then press **A** (Okay): the picker closes and the arrow is back on
  the **same** AH button; A on that button works. Repeat, closing with **B** (Cancel): the same.
- **F1-2** (C1, buy panel) The same as F1-1 on the Buy tab, with the buy list updating. Then buy with
  Blizzard's button as before.
- **F1-3** (B5, B7) Picker controls as in B5 (D-pad left/right, hold, LB/RB, mouse arrows, Okay, Cancel)
  still work. Then each close in B7 (switch tab, close the AH with B or by walking away, remove the item,
  mouse mode, open the bags, open the ring editor, setting off): after each, note whether an arrow is
  left on screen where there's nothing to select (it shouldn't be), and whether the arrow comes back
  normally once you're back on the AH.
- **F1-4** (A1–A4) Post on each panel after applying with the picker, and once without it: posts, no
  "Interface action failed", no blocked popup, no Lua errors.
- **F1-5** (taint) After F1-1 to F1-4, close the AH and open the bags, the game menu and a gamepad spell
  flyout. Expected: all normal, no failed or blocked messages, no Lua errors.
- **F1-6** (combat, D if you can't) Picker open, then get into combat: the picker closes; the arrow may
  stay hidden, and a D-pad press brings it back, with no failed-action message. A6/C3's combat parts stay
  D/U until someone can be in combat with the AH open.
- **F1-7** (glow setting) Options > Gamepad, change the focus highlight colour or opacity (if Forever has
  them), then open the picker: the glow follows the setting. With the mouse and keyboard only (Gamepad
  UI off): no glow, nothing else changes.
