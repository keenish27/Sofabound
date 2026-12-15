# Test plan 034: Auction House X shortcuts and the Sell slot jump

Spec: docs/specs/034-ah-x-shortcuts.md
Tasks: docs/tasks/034-ah-x-shortcuts.md
Branch: spec/034-ah-x-shortcuts
Client: WoW Forever, Interface 16001. Release under test: 0.10.0 (shared with spec 033, no version bump)

Automated: AC1-AC9, AC11, AC12 are covered by unit and static tests. The stubs can't show taint, the real client's key
events, how the art looks or where the footer lands. This plan covers AC10, AC13 and the unproven cases (U8 accepted).
No WoW Token tests: tokens aren't in Forever.

## How to use this plan

- Mark each step **P**, **F**, **D** (deferred, say why) or **U** (untested). Never mark P for something not seen.
- **ESSENTIAL** = minimum if short of time. **RECORD** = write down the exact result.
- Keep `/console scriptErrors 1` on. Watch for Lua errors, "Interface action failed", and the "disable Sofabound" popup.
- "Interface action failed" shows once per load: **`/reload` before each group and before each taint check (T)**.
- Buying and posting spend real gold. Use cheap items. Mark any step that spent gold with what was bought or posted.
- On any failure write the step ID, the exact message, and whether you did `/reload` since install.

## Install

1. Delete the installed `Sofabound/` folder (and any older copy under a former name) from
   `/Applications/World of Warcraft/_forever_/Interface/AddOns/`, then copy the repo's `Sofabound/` in. Do not copy over it.
2. Remove any `SofaboundProbe` folder. Log in, `/reload`. Sofabound shows 0.10.0.

## Setup

- Controller, Enable Gamepad UI (Beta) on. Settings: "Auction House X shortcuts" on, "Auction House Sell slot jump" on.
- Bag items: a stackable (several in a stack), a piece of gear, a second stackable. A cheap commodity to buy and a cheap
  gear auction to buy out. Know your UI scale and screen size (note them for L steps).
- Enough gold for a few cheap purchases and listing deposits.

## A. Taint and the popup (reload) (AC10, ESSENTIAL)

- **A1 (T, RECORD, AC10)** `/reload`. Open the AH, Sell tab. Pick up a stack, arrive on Sell: the cursor moves to the sell
  slot and nothing is placed. Press A: the item is placed. Expected: cursor then moves to the gold (price) box once.
- **A2 (AC3, AC10)** Tap X on the quantity: cursor moves to the quantity box (A would type). Type an amount, then price. Hold
  X until the ring fills, let go: one post. Repeat with gear (no quantity box: tap X does nothing, hold X posts).
- **A3 (AC10)** Buy tab: search a cheap commodity, select it, tap X to the quantity, type an amount, hold X and release:
  the Buy dialog appears. Press A to confirm (spec 006) or B to cancel. Then buy out one cheap gear auction with hold X
  (Buyout popup appears: accept once, cancel once).
- **A4 (T, RECORD, AC10)** Close the AH. Open a mailbox for 30 s, close it, walk 30 s. Expected: no popup, no "Interface
  action failed", no `ADDON_ACTION_*` lines in Sofabound_Debug. Record any message exactly.
- **A5 (T)** `/reload`, do A1-A3 once more but skip typing (use Max or no quantity), then repeat A4. Same expectation.

## B. Releasing at the wrong moment (reload) (AC5, ESSENTIAL)

Each: nothing may be bought or posted, and no message. Check your gold and the listings afterwards.

- **B1** Hold X until "Release:" shows, then let go exactly as a popup opens (post an item with a warning, or open the Buy
  dialog by pressing A on another control while holding). Expected: nothing pressed.
- **B2** Hold X until "Release:", then start combat (pull a training dummy) and let go. Expected: nothing pressed, footer
  hidden in combat, binding gone.
- **B3** Hold X on the Buy tab, switch tabs with LB/RB while holding, let go. Expected: nothing pressed.
- **B4** Hold X on Sell, swap the item in the slot (cursor item) while holding, let go. Expected: nothing pressed.
- **B5** Gear buy: hold X, change the selected auction while holding, let go. Expected: nothing pressed.
- **B6** Tap X quickly ten times on Buy and on Sell. Expected: only the cursor moves, never a buy or post (AC3).
- **B7 (AC4)** Start holding X while the button is disabled (nothing selected on gear buy, or Post disabled): the prompt is
  greyed, no ring draws, and releasing presses nothing even if the button becomes usable mid-hold.
- **B8 (AC5)** Open the ring editor over the AH (`/sofa rings`): the footer hides and X does nothing. Close it: X and the
  footer come back.

## C. Hold X on each panel (AC4)

- **C1 (RECORD)** Commodity buy: hold X to the ring filling, "Release: Buy", let go: Buy dialog opens once.
- **C2** Gear buy with an auction selected: "Hold: Buyout", release: Buyout popup once (never Bid).
- **C3** Commodity sell and item sell: release posts once; check only one listing was created.
- **C4** Place an item into a slot that already holds one: Blizzard swaps it, the cursor still moves to the price, and X
  then acts on the new item only.
- **C5** Multisell: after posting a multi-stack, the progress frame shows and X does nothing until it closes.

## D. Footer and ring look (L, from the couch) (AC13, ESSENTIAL)

- **D1 (L, RECORD)** On all four panels (commodity buy, gear buy, commodity sell, item sell) the footer sits below the
  window at its right corner, same place on each, clear of the AH tabs, the RB icon and every Blizzard control, and on
  screen. Note the screen size and UI scale; say if the offset needs tuning (FOOTER_X/FOOTER_Y are 0, 0).
- **D2 (L)** Prompts: "Quantity" only when the box is visible (hidden on gear, and on an item posted once);
  "Hold: Buy / Buyout / Create Auction". Text is gold, reads from the couch, and nothing shifts when the label changes.
- **D3 (L, RECORD)** The ring: idle ring around the X icon; while held it fills clockwise from the top, glow visible, tip
  follows the end of the fill (turning never probed); full ring and white "Release: ..." when armed; back to idle and "Hold:"
  the instant you let go. It lines up with the key art and reads clearly. Is the X icon smaller than Blizzard's?
- **D4 (L)** Disabled hold button: prompt greyed, no ring, Quantity stays normal.
- **D5 (AC11)** Start combat with the AH open: footer hides at once. Leave combat: it returns, X works again.

## E. Setting and the rest (AC9, AC6)

- **E1** Settings page: one row "Auction House X shortcuts" (default on) and "Auction House Sell slot jump" (value kept).
  The old quantity picker row is gone. Turn X shortcuts off: footer hides and X is free at once. On again: back.
- **E2** Close the AH while on a panel, `/reload` with the AH open, swap controller or turn gamepad style off: X unbound,
  footer hidden, no errors.
- **E3** Mouse-only (gamepad style off): nothing from this feature appears.
- **E4** Search tab: no X footer; Select/Start shortcuts (028) and the Buy dialog's A and B (006) still work.

## Results


### 2026-12-15, version 0.10.0 (commit 6e16055)

- Passed: A1-A5, B1, B3-B8, C1-C3, C5, D1-D4, E1-E4.
- Untested: **B2** and **D5**: the tester could not start combat near an Auction House.
- **C4** passed (tested during the run without noticing; confirmed 2026-12-15).
- No failures reported.
- **Risk accepted by the user, 2026-12-15:** B2 and D5 stay untested (releasing the hold and hiding the footer when combat starts at the AH).
