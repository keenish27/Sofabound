# Test plan 029: Place the cursor item on the AH Sell tab

Spec: docs/specs/029-ah-sell-place-cursor-item.md
Tasks: docs/tasks/029-ah-sell-place-cursor-item.md
Branch: spec/029-ah-sell-place-cursor-item
Client: WoW Forever, Interface 16001. Release under test: 0.9.3 (untagged, no version bump)

Automated checks: luacheck 0 warnings, busted 5214 passing with 0 pending, TOC version 0.9.3 equals the
newest CHANGELOG heading, Interface 16001. The stubs can't show taint, how the client treats a call made
from `OnUpdate`, or how the controller cursor behaves. This run checks those.

## How to use this plan

- Mark each step **P**, **F**, **D** (deferred, say why) or **U** (untested). Never mark P for something
  you did not see. D and U are not passes.
- Keep `/console scriptErrors 1` on. Watch throughout for Lua errors, "Interface action failed" and
  blocked-action popups. "Interface action failed" shows once per load, so **`/reload` before each
  step marked (reload)**.
- Change the setting **out of combat** (opening Options > AddOns > Sofabound in combat already gives
  "Interface action failed", an older open issue).
- Posting and buying after placement were never tested in the probe (risk accepted 2026-12-07), so A2,
  A3 and A5 are the real test of that. Use cheap items, or cancel the auctions afterwards.
- If something fails, write down the step ID, exact message, which tab, the item (commodity or not), and
  whether you did `/reload` since the install.

## Install

1. Delete the installed `Sofabound/` folder (and any older copy under a former folder name) from
   `/Applications/World of Warcraft/_forever_/Interface/AddOns/`, then copy the repo's `Sofabound/`
   folder in. Do not copy over it.
2. Log in and `/reload`. Make sure no probe from the spec (`SofaboundProbePlace`, `SBP`, `SBQ`) is left
   over: `/reload` clears them.

## Setup

- Controller, Gamepad UI on, stand at an Auction House, out of combat unless a step says otherwise.
- Have in your bags: a commodity (herb, cloth), a non-commodity (gear you can sell), a soulbound item,
  and an item you don't mind posting.
- RT is the "next frame" button (bags and AH), LB/RB switch AH tabs.

## A. Riskiest first: placing, posting, buying (AC7)

- **A1** (AC7, reload) `/reload`, open the AH, LB/RB to **Sell**. RT to the bags, **A** on a commodity,
  RT back to the AH. Expected: the commodity is in the Sell slot (whole stack as quantity) and the D-pad
  cursor is on the gold (unit price) box. No errors, no "Interface action failed", no blocked popup.
  Check that the **commodity price list loads** next to the panel (T1 carry); if it stays empty or
  "loading", note it.
- **A2** (AC7, taint) Press **A** on the gold box, type a price, close the keyboard, and press **Post**
  with the D-pad and A. Expected: the auction posts, no failed-action message, no blocked popup, no Lua
  error. Check it shows in your Auctions tab.
- **A3** (AC7, AC9, taint) Straight after A2, LB/RB to **Buy**, search, buy one cheap item with
  Blizzard's Buy flow, then close the AH with **B**. Expected: all clean (buying after a placement was
  never tested).
- **A4** (AC7, reload) `/reload`, Sell tab, RT to bags, **A** on a **non-commodity** (gear), RT back.
  Expected: it's placed in the Sell slot and the cursor is on the unit/buyout price box of the item
  panel (whichever gold box the panel shows). No errors.
- **A5** (AC7, taint) Set a price and **Post** the non-commodity. Expected: it posts, clean. Then press
  **A** on the item in the Sell slot (Blizzard puts it back on the cursor). Expected: it stays on the
  cursor and is **not** placed again (no repeat, AC2). Put it back with A on the slot or drop it in
  the bags.
- **A6** (AC7, T1 carry, reload) If any step above showed "Interface action failed" or a blocked popup,
  note which step: it points to placement running from the addon's `OnUpdate` rather than a key press.
  If none did, mark this P.

## B. Other routes onto the Sell tab (AC8)

- **B1** (AC8) On **Buy**, RT to the bags, **A** on a commodity (it's on the cursor), RT back to the AH.
  Expected: nothing is placed yet. Press **LB/RB** to **Sell**. Expected: placed, cursor on the gold box,
  as in A1.
- **B2** (AC8) The same from the **Auctions** tab (item on the cursor, RT back, LB/RB to Sell).
  Expected: placed as in B1.
- **B3** (AC8) With an item on the cursor and the AH on Sell but **bags focused**, RT to the AH.
  Expected: placed (this is A1's route). Then with an item already in the Sell slot and a *different* item
  on the cursor, leave and re-enter the AH focus: Expected: the cursor item replaces the slot item.
- **B4** (AC2, repeats) With an item already placed and the cursor on the gold box, press the D-pad
  around and switch to Buy and back to Sell with nothing on the cursor. Expected: nothing is placed, no
  messages.

## C. Items that can't be placed (AC9)

- **C1** (AC9) Pick up a **soulbound** item, RT to the AH on Sell. Expected: the client's red error
  ("You cannot sell a soulbound item.") shows **once**, the item stays on the cursor, nothing in the
  Sell slot, the cursor doesn't move. No second error, no addon message.
- **C2** (AC9) With the soulbound item still on the cursor, move the D-pad and wait a few seconds.
  Expected: no repeated error. Then LB/RB to Buy and back to Sell. Expected: the error shows once more
  (a new transition).
- **C3** (edge) Pick up a **WoW Token** (if you have one) or an item whose data isn't loaded (just logged
  in, a rarely seen item). Expected: the token is placed in the token panel and the cursor isn't moved;
  an unloaded item just stays on the cursor with no error, and trying again later works. Mark U if you
  have neither.
- **C4** (edge) Pick up a spell or macro (not an item), RT to the AH on Sell. Expected: nothing happens.

## D. When it must not place (AC9)

- **D1** (AC9, setting) Out of combat, Options > AddOns > Sofabound, Auction House group: find **Place
  cursor item on Sell**. Expected: it exists, is checked by default, and its tooltip reads like "With a
  controller on the Auction House Sell tab, an item on your cursor is put up for sale when the Sell tab
  gets focus, and the cursor moves to the price." Untick it, close Options.
- **D2** (AC9, setting off) With it off: A on a commodity in the bags, RT to the AH on Sell. Expected:
  nothing is placed, the item stays on the cursor, Blizzard's own walk-to-the-slot still works.
- **D3** (AC5) `/reload`, check the box is still off, tick it again, close Options. Expected: the next
  transition places at once (no reload needed). `/reload` again: still on.
- **D4** (AC9, mouse) With the mouse (move it so gamepad style is not in use, or switch the Gamepad UI
  setting if you prefer) pick up an item and drop it on the Sell slot yourself. Expected: Blizzard's
  drag and drop works unchanged and nothing is placed by the addon on tab switches. Mark U if you can't
  tell when gamepad style is off.
- **D5** (AC9, combat) Get into combat (a training dummy or any mob) with an AH nearby only if it can be
  reached; otherwise mark D. Pick up an item and go on to the Sell tab in combat. Expected: nothing
  placed, no errors. Leave combat: still nothing placed (a transition during combat isn't replayed).
- **D6** (AC1, blockers) Place nothing while a dialog is up: with an item on the cursor, open Sofabound's
  buy confirmation (Buy tab, start buying) or the quantity picker (X on Sell), then switch to the Sell tab
  or RT in. Expected: no placement while those are open. Mark U for any you can't set up.

## E. Regressions on neighbours

- **E1** (AC7) On the Sell tab press **X** to open the quantity picker (spec 027) after a placement, set a
  quantity with A, and post. Expected: works as before, clean.
- **E2** (spec 028) On Buy, **Select** and **Start** still jump to the search box and Filter. Expected:
  as before, nothing placed.
- **E3** (spec 004) LB/RB tab switching and RT to the bags still work, and an open Sofabound ring still
  opens and closes. No errors.

## F. Docs (AC10)

- **F1** (AC10) Read the 0.9.3 entry in `CHANGELOG.md` and "New in 0.9.3" in `README.md`: both mention the
  placement. `/addons` or the AddOns list shows version 0.9.3. (Checked by the addon-tester too.)

## Results


### 2026-12-07, commit 51b7856 (0.9.3, untagged)

| Step | Result | Notes |
|---|---|---|
| A1 | P | |
| A2 | P | |
| A3 | P | |
| A4 | P | |
| A5 | P | |
| A6 | P | |
| B1 | P | |
| B2 | P | |
| B3 | P | |
| B4 | P | |
| C1 | P | |
| C2 | P | |
| C3 | D | The user reports WoW Tokens aren't in WoW Forever, so the token case can be ignored. The unloaded-item case wasn't reported separately. |
| C4 | U | Not reported. |
| D1 | P | |
| D2 | P | |
| D3 | P | |
| D4 | U | Mouse with gamepad style off. |
| D5 | D | Combat at the AH. |
| D6 | U | Blocking dialogs (buy confirmation, quantity picker). |
| E1 | P | |
| E2 | P | |
| E3 | P | |
| F1 | P | |

No failures reported, so there is nothing to fix in this run. Still open: C4, D4, D6 untested; C3 and D5 deferred.
