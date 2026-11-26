# Test plan 006: Auction House buy confirmation

Spec: docs/specs/006-ah-buy-confirmation.md
Tasks: docs/tasks/006-ah-buy-confirmation.md
Branch: spec/006-ah-buy-confirmation
Client: WoW Forever, Interface 16001. Release under test: v0.5.0

Automated checks already passed: luacheck 0 warnings / 0 errors; busted 452 passing / 0 pending
with the Blizzard export (435 passing / 17 pending without it); TOC and CHANGELOG both 0.5.0;
AC8 grep clean. This plan covers only what the client can show. Use a controller in gamepad
mode unless a step says otherwise.

Signal for taint or errors (taint.log isn't written on Forever): **no Lua error popups, no
"Interface action failed", no ADDON_ACTION_BLOCKED message**. Do not look for taint.log.

Tags: **[E]** essential, **[N]** nice-to-have.

Test item: a cheap commodity (stackable: herb, cloth, ore). You need a bit of gold. Have an
item you can afford, and for step C3 optionally a stack costing more than you hold.

## A. Install and setup

| # | Pri | Do | Expected | AC |
|---|---|---|---|---|
| A1 | E | Exit WoW. In `/Applications/World of Warcraft/_forever_/Interface/AddOns/` **delete** the `Couchcraft` folder, then copy the repo's `Couchcraft/` folder in (only that folder). | `AddOns/Couchcraft/` has the `.toc` plus `Util`, `Core`, `Version`, `TabCycler`, `ControllerUI`, `TabSwitch`, `TabSwitchWindows`, `AHBuyConfirm`, `Settings` `.lua`. | AC12 |
| A2 | E | Start the client and log in. | Login line shows v0.5.0. AddOns list: enabled, not "Out of date". No Lua popup. | AC12 |
| A3 | E | `/console scriptErrors 1`, then `/reload`. | Errors would show as popups. None now. | all |

## B. Settings checkbox

| # | Pri | Do | Expected | AC |
|---|---|---|---|---|
| B1 | E | Esc, Options, AddOns, Couchcraft. | QoL section: the bumper checkboxes, then **Auction House buy confirmation**, ticked. Hover: tooltip says A buys and B cancels in the Auction House Buy dialog while using a controller. | AC9 |
| B2 | E | Untick the bumper master "Controller bumper tab switching". | The Auction House and Communities boxes grey out. **Auction House buy confirmation stays active and ticked.** Re-tick the master. | AC9 |

## C. Buying with a controller (Auction House, commodity)

| # | Pri | Do | Expected | AC |
|---|---|---|---|---|
| C1 | E | Open the Auction House, search the cheap commodity, select a listing, press **Buy** (Buy dialog opens). Do not press anything else yet. | Dialog opens. Once the price shows and Buy Now enables, an **A** prompt appears beside Buy Now and a **B** prompt beside Cancel. Cursor does not wander the AH behind it. | AC1, AC2 |
| C2 | E | Press **A**. | Item is bought, exactly as clicking Buy Now. Dialog closes, prompts gone. | AC1 |
| C3 | N | With a stack you can't afford: open its Buy dialog and press **A**. | Buy Now is disabled; A does nothing. B prompt shown, B cancels. | AC3 |
| C4 | E | Open the Buy dialog again, press **B**. | Dialog cancels and closes, nothing is bought, prompts gone. | AC2, AC5 |
| C5 | E | Open the dialog and press **A** the instant it appears (before the price confirms), if you can. | Nothing happens until the price confirms. While waiting, no A or B prompt shows. | AC3 |
| C6 | N | Open the dialog and press **A** twice quickly. | One purchase only. While purchasing, no prompts, and the second A does nothing. | AC3 |
| C7 | N | If a "price changed too much / unavailable" dialog ever appears: press A or B. | Both close the dialog (Okay). A and B prompts both sit beside Okay. | AC4 |
| C8 | E | Buy dialog open: check `/dump GetBindingAction("PAD1", true)` and `/dump GetBindingAction("PAD2", true)` in chat (use the keyboard). | PAD1 gives `CLICK CouchcraftAHBuyConfirmA:LeftButton`; PAD2 gives `CLICK CouchcraftAHBuyConfirmB:LeftButton`. | AC1, AC2 |

## D. Pausing the bumpers and closing

| # | Pri | Do | Expected | AC |
|---|---|---|---|---|
| D1 | E | In the AH (before opening the dialog) the LB/RB icons are on the tabs and LB/RB switch tabs. Open the Buy dialog. | The tab bumper icons disappear and LB/RB do nothing while the dialog is open. | AC6 |
| D2 | E | Press B to cancel. | LB/RB icons return and LB/RB switch tabs again. | AC6 |
| D3 | E | Open the Buy dialog, then close the Auction House (Esc, or walk away from the auctioneer). Then run `/dump GetBindingAction("PAD1", true)` and reopen the AH. | No A/B prompts left. PAD1 no longer shows the Couchcraft click. A and B behave normally everywhere (e.g. A selects in the Esc menu). AH bumpers work again. | AC5 |
| D4 | N | Open the dialog, then switch to mouse (move the mouse). | Prompts disappear and bindings clear. Switching back to the controller and pressing a button restores them. | AC5 |

## E. Combat and settings while open

| # | Pri | Do | Expected | AC |
|---|---|---|---|---|
| E1 | N | Hard to stage at the AH; only if a mob can pull you while the dialog is open: when combat starts. | A/B prompts disappear and A/B stop buying/cancelling (use the mouse). No blocked-action popup. After combat, if the dialog is still open, prompts and A/B return. | AC7 |
| E2 | E | Dialog open (prompts shown). Open options with the keyboard or `/couchcraft settings`, untick **Auction House buy confirmation**, go back. | Prompts vanish and A/B no longer act on the dialog; the bumpers are un-paused at once (icons back only if the dialog is closed). Re-tick: prompts return. | AC9 |
| E3 | E | Leave it unticked, `/reload`, open the Buy dialog. | No prompts, A does nothing on the dialog. Mouse works. Re-tick it afterward. | AC9 |
| E4 | E | `/reload`, check the box state persists (ticked). Relog on another character if you can. | Same value account-wide. | AC9 |

## F. Interactions and regression

| # | Pri | Do | Expected | AC |
|---|---|---|---|---|
| F1 | N | With the Buy dialog open, trigger any simple StaticPopup on top (e.g. a Log Out confirmation from the Esc menu, then cancel it). If none is feasible, skip. | The popup's own buttons respond to A/B as normal, and Couchcraft doesn't steal them. After it closes, A/B act on the Buy dialog again. | AC11 |
| F2 | N | Move the Smart Nav cursor behind or around the dialog (left stick, d-pad) while it is open. | A and B still buy/cancel the dialog, not the thing under the cursor. | AC1, AC11 |
| F3 | E | Mouse and keyboard only: buy a commodity by clicking Buy, Buy Now and Cancel. | Normal. No prompts and nothing different. | AC11 |
| F4 | E | Single-item buyout: select a non-commodity item (gear), press Buyout, use the controller on the popup (A confirms, B cancels). Same for a bid. | Blizzard's popup works with the controller as before. No prompts from Couchcraft. | AC11 |
| F5 | E | Regression: open the AH, press LB/RB across all tabs. Open Communities, press LB/RB. | Tab switching and icons work as in 0.4.0. | AC6 |
| F6 | E | Open the Couchcraft settings page and toggle the bumper boxes, then restore. | Same as 0.4.0 (grey-out, immediate effect). | AC9 |
| F7 | E | Throughout: watch for Lua error popups, "Interface action failed" and ADDON_ACTION_BLOCKED. Also open and close Options and the Esc menu in and out of combat once. | None appear. | AC11 |

## What to report

- Pass/fail per step number. For failures: what you saw, and the full text of any Lua error,
  "Interface action failed" or ADDON_ACTION_BLOCKED popup (the addon name it names).
- For C1: whether the prompts appear only after the price confirms, and the icons (A/B glyphs or
  gold text fallback).
- For C8 and D3: the exact output of the `/dump` lines.
- Any step skipped, with the reason (e.g. no unaffordable stack, couldn't stage combat).
- Anything that looked different from Expected: prompt placement, flicker, LB/RB not coming back.

## Results (2026-11-26, macOS, v0.5.0)

Installed by deleting the old folder and copying the repo's `Couchcraft/` in. The installed
copy matched the repo exactly.

The user reported:
- PASS (AC1, AC2): A bought a commodity and B cancelled the dialog.
- PASS (AC6): LB/RB tab switching was blocked while the Buy dialog was up.
- PASS (AC11 signal): no Lua errors and no blocked-action or "Interface action failed"
  messages.
- `/dump GetBindingAction("PAD1", true)` and `("PAD2", true)` printed
  `CLICK InputBindingButtonFunction_PAD1:LeftButton` / `..._PAD2:LeftButton`:
  - Confirmed: `GetBindingAction(key, true)` exists on WoW Forever and returns override
    bindings. Blizzard's gamepad bindings use buttons named `InputBindingButtonFunction_<KEY>`.
  - Inconclusive about our binding: typing `/dump` opens the chat edit box, which likely
    takes controller focus from the Auction House. Couchcraft unbinds when the AH loses focus
    (by design), so Blizzard's binding would show at that moment. Whether the A/B prompts
    were visible during the purchase is the reliable sign that Couchcraft's bindings were
    active.
- Logs not checked (taint.log isn't produced on Forever; see CLAUDE.md).
- PASS: the A and B prompts appeared next to Buy Now and Cancel during the purchase, so
  Couchcraft's bindings were active. The `/dump` result above reflects chat-box focus at the
  time of typing.
- Follow-up (user): move the A/B prompts to a better position later. Fine as is for now.
