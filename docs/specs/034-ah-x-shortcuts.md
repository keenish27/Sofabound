# 034: Auction House X shortcuts and the Sell slot jump

Status: Approved
Client: 16001
Version bump: none (shares the unreleased 0.10.0 with spec 033, user decision 2026-12-14; AC14 adds this spec's lines)
Major UI change: yes (new tap/hold prompt with hold progress; replaces the quantity picker's footer and popup)

## Goal

Stop Blizzard's "disable Sofabound" popup that follows Auction House use, by never writing into Blizzard's
Auction House panels, and make buying and posting quicker: tap X for the quantity, hold X to Buy or Post.

**Cause** (found 2026-12-12): writing a quantity into Blizzard's box from addon code marks it as touched by
an addon, however it is written. Blizzard's code that reads it passes the mark on, and a later protected call
at the mailbox is blocked (`SetPreferredGamepadInteractTarget()`) and blamed on Sofabound. Spec 029's
`SetPostItem` call is a likely second source. The popup has been seen after a picker run and not after runs
without either; the full route was worked out from Blizzard's code, not watched step by step.

## User stories

- As a seller, I carry an item to the Sell tab, press A once to place it, and land on the price.
- As a controller player, I tap X to reach the quantity box without steering the cursor.
- As a controller player, I hold X to buy, buy out or post from anywhere in the panel.
- As any player, I use the Auction House and then the mailbox with no popup.

## Behavior

Everything here needs gamepad style, the Auction House (AH) visible with controller focus, and no combat.

### A. Sell slot jump (changes spec 029)
1. When the Sell tab gets controller focus with an item on the cursor (spec 029's transition, once per
   arrival), the D-pad cursor moves to the shown sell panel's item slot (`ItemDisplay`). Sofabound no longer
   places the item.
2. The player presses A. Blizzard places the item, or shows its own red error if it can't be sold.
3. When a sell panel then holds a different item than at the jump, the cursor moves to that panel's gold box,
   once. This ends early if the AH loses focus, the Sell tab is left, or combat starts.
4. The setting keeps its key (`ahSellPlace`) and the player's value. Its name and tooltip change:
   "Auction House Sell slot jump" / "With a controller, going to the Auction House Sell tab with an item on your
   cursor takes you to the Sell slot. Press A to place the item and go to its price."

### B. Tap X: quantity
1. Panels: the commodity buy panel and both sell panels. Pressing and letting go of X in under 0.5 s moves
   the D-pad cursor to the quantity box. It does not give the box keyboard focus: A does, as on any box.
2. With no visible quantity box (gear, or an item that can be posted once) a tap does nothing and its prompt
   isn't shown.

### C. Hold X: Buy, Buyout or Post
1. Holding X for 0.5 s (Blizzard's time in professions) and then letting go presses Blizzard's own button:

   | Panel | Button |
   |---|---|
   | Commodity buy (`CommoditiesBuyFrame.BuyDisplay`) | `BuyButton` |
   | Gear buy (`ItemBuyFrame.BuyoutFrame`), with an auction selected | `BuyoutButton` (never Bid) |
   | Commodity and item sell | `PostButton` |

2. It acts on the **release**, because the secure click needs a real key event. The prompt changes to
   "Release: …" only while the secure button is armed. A press that starts while the button is disabled or
   hidden never becomes a hold, even if the button becomes usable.
3. Blizzard's own confirmations are unchanged: the Buy dialog (spec 006's A and B), the buyout popup, and the
   post warning when Blizzard raises one. Posting normally has no confirmation; the hold is the safeguard.
4. Nothing is pressed when, at the release: the panel or its button changed since the press, the
   selected auction (gear buy) or the item in the slot (sell) changed since the press, the button is disabled or hidden, a dialog or popup opened, the AH lost focus, or combat started. No message.
5. Once armed, a hold can't be cancelled except by those changes.

### D. When X is ours
X is bound only while one of these panels is the only one shown, a sell panel has an item in its slot, and none of these is: the Buy dialog, any popup
in `AUCTION_HOUSE_STATIC_POPUPS`, `PURCHASE_AUCTION_UNIQUE` (not in that list), the multisell progress frame, or
the ring editor. If something else takes X, it's taken back by the poll, never during a press.

### E. Quantity picker removed
1. The AH quantity picker (specs 020 Part B and 027) goes: `AHQuantityPicker.lua`, `QuantityPicker.lua`, their
   prompts, bumper pause, setting row and tests, and references to them in other modules.
2. Exact amounts are typed in Blizzard's box. Blizzard's Max button and splitting a stack in the bags still work.

### F. Setting
One new checkbox in the old one's place, default on: "Auction House X shortcuts" / "With a controller in the
Auction House, tap X to go to the quantity. Hold X until the ring fills, then release it to buy, buy out or post." Off unbinds X and hides the
prompt at once (in combat: when combat ends).

## Design
From the ui-designer (2026-12-12). The user chose: one footer below the window, "Hold:" then "Release:", and a
greyed prompt when the button is disabled. Blizzard paths are relative to the export's `Interface/AddOns/`.

### Layout
One plain, unprotected, mouse-disabled footer, `SofaboundAHXFooter` (`ControllerUI.NewFooter`), parented to
`AuctionHouseFrame`: its `TOPRIGHT` at the window's `BOTTOMRIGHT` (0, 0), as Blizzard's right-aligned footers
(`Blizzard_GamepadSharedUtility/PromptedBindings/PromptedBindingFooter.lua:255`). The offset is a constant, tuned
in game. Same place on every panel, 44 high, clamped to the screen, right of the AH tabs and the RB icon without
covering them. Nothing is drawn inside Blizzard's panels.

### Prompts
Two prompts, left to right, each with the X key icon (`PAD3`). Only the second has the hold ring.

| Panel | Tap prompt | Hold prompt | While armed |
|---|---|---|---|
| Commodity buy | Quantity | Hold: Buy | Release: Buy |
| Gear buy | none | Hold: Buyout | Release: Buyout |
| Commodity and item sell | Quantity, only while the box is visible | Hold: Create Auction | Release: Create Auction |

- Quantity is `AUCTION_HOUSE_QUANTITY_LABEL`, fallback "Quantity".
- The action name is read from Blizzard's button (`GetText()` under `pcall`, as spec 006), then
  `AUCTION_HOUSE_BUY_BUTTON` / `_BUYOUT_BUTTON` / `_POST_BUTTON`, then plain English. The names in the table
  were confirmed in game (2026-12-12).
- "Hold: %s" and "Release: %s" are Sofabound text. `GameFontNormal`, gold; the armed label is
  `HIGHLIGHT_FONT_COLOR`. The prompt always reserves the wider label's width, so nothing moves.

### Hold ring
**The ring is drawn around the X icon in the hold prompt itself, as Blizzard's is** (user, 2026-12-12). There is
no separate bar or ring anywhere else on the screen.

The look of Blizzard's `InputIconTextureFrameTemplate` (`Blizzard_SharedXML/Shared/InputIcons/InputIconTexture.xml`,
`InputIconTexture.lua:755-800`) on plain Sofabound textures, with the key icon texture's bounds. The template and
its mixin are never used. An opt-in `ControllerUI` addition for one prompt, so other footers don't change.

| Piece | Atlas (all found in game 2026-12-12; a plain `&` in Lua) | Layer |
|---|---|---|
| Idle ring background | `gamepad-press&hold-indicator-BG` | BACKGROUND |
| Idle ring | `gamepad-press&hold-indicator` | ARTWORK, 2 |
| Progress background | `gamepad-press&hold-loadBar-BG` | BACKGROUND |
| Progress glow | `gamepad-press&hold-loadBar-glw-BG` | BACKGROUND, 1 |
| Progress ring | `gamepad-press&hold-loadBar`, rotated 180° to fill from the top | ARTWORK, 1 |
| Moving tip | `gamepad-press&hold-spinnerTip` | ARTWORK, 2 |

One value from 0 to 1 over 0.5 s, from an `OnUpdate` that runs only during a hold: the ring's
`SetRadialProgressBarPercent`, one clockwise turn of the tip, and the glow's alpha. The full ring and "Release:"
follow the arming code, not the drawing clock. If an atlas fails `ControllerUI.HasAtlas` or the radial call is
missing, no ring is drawn and the words remain.

### States
| State | Look |
|---|---|
| Ready | Prompts normal, idle ring |
| X down, under 0.5 s | The filling ring replaces the idle ring at once |
| Armed | Full ring with its glow, tip hidden, white "Release: …", until let go or cancelled |
| Released or cancelled | Idle ring and "Hold: …" in the same frame, then the normal rules |
| Target button disabled (also: no auction selected) | Hold prompt greyed (disabled key atlas, text at 0.5 alpha), no ring. Holding draws nothing. Quantity stays normal |
| Disabled mid-hold | Ring stops and the prompt greys; no restart until X is pressed again |
| No quantity box | Quantity prompt left out |
| X not bound for any reason | Footer hidden |

No error text, sound or chat line. The footer can't be focused and isn't in the D-pad order. The Buy dialog's
footer (spec 007), the Select and Start icons (028) and the bumper icons (004) don't change.

### Differences from Blizzard's pattern
- Ours acts on release; Blizzard's fires while held (`PromptedBinding.lua:197-218`). Kept: the secure click needs
  the real key release (U3).
- A disabled hold prompt has no ring; Blizzard keeps its idle ring. Kept (user, 2026-12-14): it shows more clearly that
  holding does nothing.
- Sofabound's key icons may draw smaller than Blizzard's on some controllers (`InputIconTexture.lua:625-644`).
  Not changed here: it would alter every Sofabound footer.

## Data & SavedVariables
- New `SofaboundDB.ahXShortcuts = { enabled = true }`.
- `SofaboundDB.ahQuantityPicker` is deleted before defaults are merged (`ns.OnBeforeMerge`). Its value is not
  carried over: the new feature does something different.
- `SofaboundDB.ahSellPlace` is unchanged.

## Events / APIs involved
- Secure button `SofaboundAHX` (`SecureActionButtonTemplate`, not `ControllerUI.NewSecureClickButton`, which acts on
  the press; `useOnKeyDown = false`, both edges registered),
  bound with `SetOverrideBindingClick` on a private owner. `type` and `clickbutton` are set only after a full
  hold, re-checked in `PreClick` on the release, and cleared in `PostClick`.
- `SmartNavigation:SetTargetButtonForFrame(AuctionHouseFrame, button)` then `(…, nil)` (SecureHelper-wrapped):
  the only cursor call. Targets: `ItemDisplay`, `GoldBox`, `QuantityInput.InputBox`.
- Read only: panel visibility, `GetItem`, the gear panel's `auctionID`, `IsListingAuctions`, the buttons' shown/enabled state,
  `StaticPopup_Visible`, `C_Cursor.GetCursorItem`, focus through `TabSwitch.IsControllerFocused`.
- Setup checks each piece; a missing one skips that panel (or the feature) quietly.

## Combat & taint considerations
- **Sofabound writes nothing into Blizzard's AH panels**: no `SetQuantity`, `SetNumber`, `SetText`, `Insert`,
  input-changed callback, `SetPostItem`, `ClearCursor`, `SetFocus` or price call from these modules.
- No AH buy, bid or post API call, and no insecure `Click` on a Blizzard frame. This replaces spec 027's rule
  against clicking Post: pressing it through a secure button, from the player's own key, is now allowed.
- Bindings and secure attributes change only out of combat. `PLAYER_REGEN_DISABLED` disarms, unbinds and hides.
- `tests/static_spec.lua` enforces the bans and whitelists the cursor call in each module.
- Blizzard's binding groups and binding manager are never read or written.

## Unproven client behavior
| Behavior the design needs | Why it's uncertain | Smallest in-game test (pass/fail) | Result |
|---|---|---|---|
| U1: Cursor jump to the Sell slot, A places the item, then jump to the price | New use of the cursor call | Probe: stackable and gear | passed (2026-12-12: both placed; no marks) |
| U2: Tap X moves the cursor to the quantity box | Edit box as a target | Probe, Buy and Sell | passed (2026-12-12: every tap, both tabs) |
| U3: Arming a secure click during a hold presses Buy and Post on release | Attributes set between press and release | Probe, live | passed (2026-12-12: Buy twice, one purchase; one stack and one gear post; 0 marks) |
| U4: A tap never buys or posts | Accidental spending | Ten quick taps per tab in practice mode | passed (2026-12-12: no hold registered) |
| U5: No popup after the AH, then the mailbox | The bug itself | Mailbox open 30 s, close, walk 30 s | passed (2026-12-12, two runs: mailbox open 25 s and 21 s, closed, then 4 s and 6 s before `/reload`; no popup or blocked action. Earlier popups came 23 s after opening and 1 s after closing. The longer walk is in AC10) |
| U6: Hold X on gear presses Buyout, and its popup and purchase stay clean | Different panel and a StaticPopup | Probe: select a cheap gear auction, hold X; popup opens; cancel, repeat, accept; then U5 | passed (2026-12-12: nothing with no auction selected or on a tap; popup opened for the chosen auction, cancelled, then bought; 0 marks) |
| U7: A plain addon texture draws Blizzard's hold ring (`SetAtlas`, `SetRotation`, `SetRadialProgressBarPercent`) | Sofabound has never used the radial calls; Blizzard uses an XML animation | Probe: the ring fills clockwise from the top while X is held. Fail: an error, no ring, or always full. Fallback: words only | passed (2026-12-12: filled from the top, as expected by the user; all six atlases found) |
| U8: Clearing `type` in `PreClick` on the release stops the secure click | The U3 probe's `PreClick` ran on each release, but its cancel step was never seen in game | Probe: arm a hold, clear `type` in `PreClick`, let go; nothing is pressed | risk accepted by the user (2026-12-14): matters only if something changes in the last frame before the release |

## Addon communication
None.

## Edge cases
- A slot that already holds an item: Blizzard swaps it onto the cursor. The cursor still moves to the price.
- WoW Token sell panel: no jump to a price and no X. WoW Tokens aren't in Forever (user, 2026-12-14), so this can't come
  up or be tested. The user accepts the untested jump to its slot.
- Gear buy panel with no auction selected, the player's own auction, a bid-only auction, or not enough gold:
  Blizzard disables Buyout, so holding does nothing.
- A quantity box being typed in: X keeps working and types nothing.
- Post disabled while Blizzard waits for the server: holding does nothing until it's enabled again.
- Controller swapped or gamepad style turned off mid-hold, `/reload`, or the AH closing: X is unbound and disarmed.

## Out of scope
- Any number picker for buying or posting, including a bag-split picker or Sofabound sending orders itself.
- Hold X to bid, to cancel auctions, or for WoW Tokens.
- Changes to the Buy dialog's A and B (spec 006).
- Finding the exact route from the picker to the mailbox.

## Acceptance criteria
- [ ] AC1 (unit, in game): Arriving on Sell with an item on the cursor moves the D-pad cursor to the slot, once
  per arrival. Nothing is placed until A is pressed.
- [ ] AC2 (unit, in game): After placing, the cursor moves to that panel's gold box, once, for a commodity and gear.
- [ ] AC3 (unit, in game): Tap X moves to the quantity box on the commodity buy panel and both sell panels when
  it's visible, and does nothing otherwise. A tap never buys, buys out or posts.
- [ ] AC4 (unit, in game): Holding X 0.5 s and letting go presses exactly one Blizzard button once, as in C1.
- [ ] AC5 (unit): Each condition in C4 presses nothing and leaves the secure button disarmed.
- [ ] AC6 (unit): X is bound only in the states in D, and unbound by combat, the setting, focus loss and closing.
- [ ] AC7 (static): The calls banned under "Combat & taint considerations" appear in no AH module.
- [ ] AC8 (unit, static): The picker modules, their setting and saved key are gone, with nothing referring to them.
- [ ] AC9 (unit): The new setting defaults on and applies at once; an existing `ahSellPlace` value is kept.
- [ ] AC10 (in game): Place, tap, type, post a stack and gear, buy a commodity, buy out gear; close the AH; mailbox
  open 30 s, closed, walk 30 s: no popup, no "Interface action failed", no `ADDON_ACTION_*` in Sofabound_Debug.
- [ ] AC11 (unit): The footer shows exactly while X is bound. The hold prompt is greyed when its button is
  disabled, "Release:" shows only while armed, and Quantity shows only with a visible box.
- [ ] AC12 (unit): With a ring atlas or the radial call missing, the prompts draw without a ring and without an error.
- [ ] AC13 (in game): The footer sits below the window on all four panels, covers no tab, bumper icon or Blizzard
  control, and reads well from the couch. The ring fills around the hold prompt's X icon, like Blizzard's.
- [ ] AC14 (docs): README (the existing New in 0.10.0 section, What it does, Controller tips), the existing
  0.10.0 entry in CHANGELOG and `docs/client-facts.md`
  updated; specs 020, 027 and 029 note what this spec replaces.

## Open questions
None.
