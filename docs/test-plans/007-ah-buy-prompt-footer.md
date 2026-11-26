# Test plan 007: Button-prompt footer for the Auction House Buy dialog

Spec: docs/specs/007-ah-buy-prompt-footer.md
Tasks: docs/tasks/007-ah-buy-prompt-footer.md
Branch: spec/007-ah-buy-prompt-footer
Client: WoW Forever, Interface 16001. Release under test: v0.5.1

Automated checks already passed: luacheck 0 warnings / 0 errors; busted 498 passing / 0 pending
with the Blizzard export; TOC and CHANGELOG both 0.5.1; AC8 static grep clean. This plan covers
only what the client can show. Use a controller in gamepad mode unless a step says otherwise.

Signal for taint or errors (taint.log isn't written on Forever): **no Lua error popups, no
"Interface action failed", no ADDON_ACTION_BLOCKED message**. Do not look for taint.log.

Tags: **[E]** essential, **[N]** nice-to-have.

Test item: a cheap commodity (stackable: herb, cloth, ore). For C4 optionally a stack costing more
than you hold. Reference for looks: open your bags with the controller and look at the footer
under them (or the Merchant / Mail footer).

## A. Install and setup

| # | Pri | Do | Expected | AC |
|---|---|---|---|---|
| A1 | E | Exit WoW. In `/Applications/World of Warcraft/_forever_/Interface/AddOns/` **delete** the `Couchcraft` folder, then copy the repo's `Couchcraft/` folder in (only that folder). | `AddOns/Couchcraft/` has the `.toc` plus `Util`, `Core`, `Version`, `TabCycler`, `ControllerUI`, `TabSwitch`, `TabSwitchWindows`, `AHBuyConfirm`, `Settings` `.lua`. | AC11 |
| A2 | E | Start the client and log in. | Login line shows v0.5.1. AddOns list: enabled, not "Out of date". No Lua popup. | AC11 |
| A3 | E | `/console scriptErrors 1`, then `/reload`. | None of the following steps produce a Lua popup. | all |

## B. Atlas checks (use the keyboard in chat)

| # | Pri | Do | Expected | AC |
|---|---|---|---|---|
| B1 | E | `/dump C_Texture.GetAtlasInfo("gamepad-footer-slot-bg")` | A table (width, height, file...), not nil and no error. Report "nil" or an error if so (footer then uses the plain dark background; see C2). | AC9 |
| B2 | E | `/dump C_Texture.GetAtlasInfo("gamepad-footer-slot-frameneutral")` | A table, not nil. | AC9 |

## C. Footer look and position (Auction House, commodity)

| # | Pri | Do | Expected | AC |
|---|---|---|---|---|
| C1 | E | Open the Auction House, search the commodity, select a listing, press **Buy** (Buy dialog opens). Wait for the price to confirm. | A footer appears directly below the dialog, **left-aligned** with it, showing **(A) Buy Now  (B) Cancel** with your controller's A/B glyphs. No loose A/B icons beside the Buy Now / Cancel buttons. | AC1, AC5 |
| C2 | E | Look at the footer closely and compare with the bags footer. | Same style: slot background plus border (if B1/B2 passed), 24 px icons, gold text, similar spacing. If B1/B2 were nil it is a plain dark translucent bar and the text is still readable. Report which one you see. | AC1, AC9 |
| C3 | E | Check position: does the footer read as attached to the dialog's bottom-left edge? | Touching or just under the dialog, no overlap with the dialog border, no gap. **If it overlaps or floats, note how many pixels off and which direction** (this tunes `FOOTER_X` / `FOOTER_Y` in `AHBuyConfirm.lua`; currently 0, 0). | AC1 |
| C4 | E | Check layering: the Auction House behind the dialog is darkened. | The footer is drawn **above** the darkening (same brightness as the dialog), and nothing covers any part of it. | AC1 |
| C5 | E | Check widths: does the footer fit "Buy Now" and "Cancel" with even padding at both ends? | Even ~10 px padding, ~15 px between the two prompts, no text cut off or overlapping the next icon. | AC1 |

## D. Enabled vs greyed prompts

| # | Pri | Do | Expected | AC |
|---|---|---|---|---|
| D1 | E | Open the Buy dialog and watch the footer while the quote loads (the Buy Now button is disabled for a moment). A fast server may make this hard to catch; retry on a different item if needed. | While waiting: both prompts shown but **greyed** (dimmer glyphs, label at about half brightness). When the price confirms both turn normal (bright glyph, full gold label). | AC4 |
| D2 | E | Compare an enabled prompt to a greyed one at alpha 0.5. Is the greyed state clearly distinguishable but still readable? | Report your judgement. | AC4 |
| D3 | E | With the price confirmed, press **A** and watch the footer. | Item bought. Dialog closes and the footer disappears with it. If you catch the purchasing moment, both prompts are greyed. | AC4, AC6 |
| D4 | N | Select a stack you can't afford, open Buy. | A prompt greyed (Buy Now disabled), B prompt normal; B cancels. | AC4 |
| D5 | N | If a "price changed / unavailable" dialog ever appears. | Footer shows only **(A) Okay**; no B prompt. Pressing A or B closes it. | AC3 |
| D6 | N | Leave the dialog idle for ten seconds. | The footer does not flicker or redraw visibly. | AC4 |

## E. Hiding the footer (it must go whenever the A/B bindings go)

| # | Pri | Do | Expected | AC |
|---|---|---|---|---|
| E1 | E | Open the dialog, press **B**. | Dialog closes, footer gone. | AC6 |
| E2 | E | Open the dialog, then close the AH (Esc or walk away). | Footer gone. A and B behave normally elsewhere. | AC6 |
| E3 | E | Open the dialog, then move the mouse (switch to mouse mode). | Footer disappears. Using the controller again brings it back (if the dialog is still open). | AC6 |
| E4 | E | Open the dialog, open options (keyboard or `/couchcraft settings`), untick **Auction House buy confirmation**, go back. | Footer gone, A/B no longer act. Re-tick: footer returns while the dialog is open. | AC6 |
| E5 | N | Open the dialog, then open chat (`/` or Enter) so the AH loses controller focus. | Footer hides; it returns when focus comes back. | AC6 |
| E6 | N | Combat: only if you can be pulled while the dialog is open. | Footer disappears when combat starts, no blocked-action popup. After combat, if the dialog is still open, it returns. | AC6, AC10 |

## F. Edge cases

| # | Pri | Do | Expected | AC |
|---|---|---|---|---|
| F1 | N | Clamping: drag or scale so the dialog sits near the bottom of the screen (smaller window or higher UI scale). Open Buy. | Footer stays fully on screen (it may overlap the dialog then; that is acceptable). | AC1 |
| F2 | N | Localization: on a non-English client (if available), open Buy. | Labels match the dialog's own button text and the footer width fits them. | AC2 |

## G. Mouse/keyboard and regression

| # | Pri | Do | Expected | AC |
|---|---|---|---|---|
| G1 | E | Mouse and keyboard only: buy a commodity by clicking Buy, Buy Now and Cancel. | Normal. No footer, no prompts. | AC10 |
| G2 | E | Single-item buyout and bid with the controller (A confirms, B cancels). | Blizzard's popup works as before. No Couchcraft footer. | AC10 |
| G3 | E | Open the AH, press LB/RB across tabs; open the Buy dialog (LB/RB paused), cancel (LB/RB return). | Same as 0.5.0. | AC7 |
| G4 | E | Throughout: watch for Lua popups, "Interface action failed" and ADDON_ACTION_BLOCKED. Open and close Options and the Esc menu once with the footer up. | None appear. | AC10 |

## What to report

- Pass/fail per step number. For failures: what you saw and the full text of any error popup.
- B1/B2: the exact `/dump` output (or "nil").
- C2: slot background and border, or plain dark bar.
- C3: footer offset in pixels if not attached.
- D2: whether greyed vs enabled is clear.
- Any step skipped, with the reason (e.g. couldn't stage combat or the quote-loading moment).

## Results (2026-11-26, macOS, v0.5.1)

Reported by the user in summary, not step by step:
- PASS (AC1, AC5): the footer looks right. It sits below the Buy dialog in Blizzard's footer
  style, and the old A/B icons beside the buttons are gone. No offset change needed; `FOOTER_X` /
  `FOOTER_Y` stay at (0, 0).
- PASS (AC7): buying with the controller worked (A/B behave as in 0.5.0).
- No problems reported. Not reported individually: B1/B2 `/dump` output, the greyed look (D),
  every hiding path (E), edge cases (F) and the regression steps (G).
