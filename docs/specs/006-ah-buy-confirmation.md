# 006: Controller Buy confirmation in the Auction House

Status: Approved
Client: WoW Forever, Interface 16001
Version bump: minor (0.4.0 → 0.5.0)

## Goal
Make the Auction House's commodity Buy confirmation usable with a controller: **A** buys
and **B** cancels, with button prompts. Today the dialog is hard to reach and can't be
confirmed with a controller.

## User stories
- As a controller player buying a stackable item (herbs, ore, …), when the Buy
  confirmation appears I press **A** to buy, or **B** to cancel, without steering the cursor.
- As a controller player, I see **A** / **B** prompts next to the dialog's buttons, so I
  know they work.
- As a player, I can turn this off in Options → AddOns → Couchcraft → QoL.
- As a mouse-and-keyboard player, nothing changes.

## Behavior

### Why it's needed (from Blizzard's exported code)
- Commodity purchases show `AuctionHouseFrame.BuyDialog`
  (`Blizzard_AuctionHouseUI/Shared/Blizzard_AuctionHouseBuyDialog.lua/.xml`). It's a
  custom Frame, not a StaticPopup, and the Auction House code has no controller
  integration. So controller mode doesn't focus it, and the cursor wanders the darkened
  Auction House behind it.
- **Buy Now** stays **disabled** until the server confirms the price
  (`COMMODITY_PRICE_UPDATED` → `SetState`), so pressing A on it early does nothing.
- Single-item buyouts and bids use Blizzard's standard StaticPopups (`BUYOUT_AUCTION`,
  `BID_AUCTION`), which controller mode already handles. They're out of scope (user
  decision) and only re-checked in the test plan.

### What the player sees and does
1. In the Auction House with a controller, press Buy on a commodity. The Buy dialog opens.
2. While the dialog is shown, Couchcraft binds:
   - **A (`PAD1`)** → the dialog's current confirm button:
     - **Buy Now** when it's shown and enabled (price confirmed, or price updated);
     - **Okay** when the price is unavailable, which closes the dialog;
     - nothing while waiting for a quote or while purchasing. Buy Now is shown but
       disabled then, so a press does nothing. The same applies when the player doesn't
       have enough gold, since Blizzard disables Buy Now.
   - **B (`PAD2`)** → **Cancel** when it's shown and enabled, otherwise **Okay** when it's
     shown, otherwise nothing. Blizzard disables Cancel while waiting for the quote and
     while purchasing, and a mouse click can't cancel then either.
3. An **A** prompt appears next to the button A will press, and a **B** prompt next to the
   button B will press. Each is **hidden** when its button has no usable target, for
   example B while Cancel is disabled (user decision). The prompts use the
   same bumper/face-button icon lookup as spec 004, with an "A"/"B" text fallback.
4. Pressing does exactly what clicking the button does: Buy Now buys, Cancel or Okay closes.
5. When the dialog closes (bought, cancelled, quote expired, AH closed), Couchcraft
   removes the A/B bindings and prompts, and A/B go back to normal controller behavior.
6. While the Buy dialog is open **and this feature's setting is on** (user decision), the
   Auction House **bumper tab switching** (spec 004) is **paused** for the AH: no LB/RB bindings and no tab icons. Switching tabs would close the
   dialog. It resumes when the dialog closes.
7. With mouse and keyboard, nothing changes.

### How it should be built
- Use **spec 004's safe pattern**:
  - Couchcraft-owned `SecureActionButtonTemplate` buttons (`type="click"`,
    `useOnKeyDown=true`), parented to UIParent and never anchored. Their `clickbutton`
    attribute is set out of combat to the dialog's `BuyNowButton` / `OkayButton` /
    `CancelButton`.
  - `SetOverrideBindingClick` / `ClearOverrideBindings` for `PAD1` / `PAD2`, on a private
    Couchcraft owner frame, out of combat only.
  - Couchcraft code never calls Blizzard's dialog methods (`BuyNow`, `Cancel`) or
    `C_AuctionHouse` itself. Only the secure click does, so the button's own `OnClick` runs
    untainted.
  - No writes to Blizzard frames or Blizzard's shared controller state.
- **When to bind:** all of these must be true:
  - the Buy dialog is shown (`IsVisible()`, not `IsShown()`: closing the AH leaves the
    child dialog's `IsShown()` true);
  - the Auction House has controller focus (the same focus tracking spec 004 uses for the AH);
  - the player is in controller mode;
  - the setting is on;
  - the player is out of combat.
- **Following the dialog:**
  - Use `HookScript("OnShow"/"OnHide")` on `AuctionHouseFrame.BuyDialog` and
    `hooksecurefunc(BuyDialog, "SetState")`, all post-hooks, to update targets and
    prompts.
  - Also run a short poll while bound, like spec 004, because button enabled/shown state
    can change without a hook.
  - The task verifies these hook points exist on Forever.
- **Reuse:**
  - The task decides whether to share code with TabSwitch (secure-button creation, binding
    owner, combat handling, icon lookup) or keep a separate module. Either way the two
    features must not clear each other's bindings: separate owners, or one owner that
    rebuilds both sets.
  - Bumper pausing (step 6) must go through TabSwitch's existing gating, not a second
    binding path.

## Data & SavedVariables
- Account-wide in `CouchcraftDB`, merged with defaults:
  ```lua
  ahBuyConfirm = { enabled = true },
  ```
- Upgrading from 0.4.0: defaults fill it in (on). No migration, and `schemaVersion` stays 1.
- The settings table is never replaced, because the Settings API holds a reference to it
  (spec 005 rule).

## Settings page
- Add a checkbox **"Auction House buy confirmation"** to the Couchcraft page's **QoL**
  section, below the bumper checkboxes. Default on. Tooltip: A buys and B cancels in the
  Auction House Buy dialog while using a controller.
- It's independent of the bumper master switch (a separate feature), so it isn't greyed out
  by it.
- Spec 005's rules apply: register only with validated arguments, check each returned
  setting, use a unique `COUCHCRAFT_` variable name, and have the callback only notify the
  feature to re-apply.

## Events / APIs involved
- `AuctionHouseFrame.BuyDialog` and its `BuyNowButton`, `CancelButton`, `OkayButton`
  (Buttons), plus `SetState`, `OnShow` and `OnHide` (verify on Forever).
- `SecureActionButtonTemplate`, `SetOverrideBindingClick`, `ClearOverrideBindings`,
  `hooksecurefunc`, `HookScript`, `InCombatLockdown`, `PLAYER_REGEN_DISABLED` /
  `PLAYER_REGEN_ENABLED`, `INPUT_DEVICE_INTERFACE_TRANSITION`.
- The `C_AuctionHouse.ConfirmCommoditiesPurchase` docs show no `HasRestrictions`, only
  `SecretArguments = "AllowedWhenUntainted"`. It runs from the button's own untainted
  `OnClick` through the secure click.
- Every new global read goes in `.luacheckrc` deliberately. Tests stub the dialog.

## Combat & taint considerations
- **Off in combat**, as in spec 004: bindings are cleared on `PLAYER_REGEN_DISABLED` and
  nothing binds, shows or retargets in combat. If the dialog is open when combat starts,
  use the mouse. After combat, if the dialog is still open and focused, A/B bind again.
- No Couchcraft code path calls Blizzard dialog or Auction House functions. Purchases only
  happen through Blizzard's secure click on Blizzard's own button.
- Overriding A/B only while the dialog is shown and focused means smart navigation's A/B
  are untouched the rest of the time.

## Addon communication
None.

## Edge cases
- The quote expires (the dialog hides itself): unbind at once (`OnHide`).
- The price goes up by too much (`PriceUnavailable`): A and B both target Okay.
- The price updated (`PriceUpdated`): A still targets Buy Now, which stays enabled, and the
  updated price is shown by Blizzard.
- Double press of A: after the first press the state becomes `Purchasing` and Buy Now is
  disabled (still shown), so a second press does nothing.
- Not enough gold: Buy Now is disabled, so A does nothing and B cancels.
- The Auction House closes with the dialog open: the dialog hides, so unbind.
- Switching to mouse mode with the dialog open: unbind and hide prompts.
- The setting is turned off while the dialog is open: unbind immediately out of combat
  (spec 005 behavior).
- The dialog or its buttons are missing on Forever (e.g. after a patch): skip quietly, with
  no errors and no effect on bumper switching.

## Out of scope
- Single-item buyout and bid StaticPopups (controller mode already handles them; re-checked
  only).
- Posting, cancelling auctions, or other AH dialogs.
- Other windows' dialogs.
- Changing what A/B do outside the Buy dialog.

## Acceptance criteria
- [ ] AC1: With a controller, buying a commodity: once the price is confirmed, **A**
  purchases it (the same result as clicking Buy Now). An **A** prompt shows next to Buy
  Now. *(manual + unit with a fake dialog)*
- [ ] AC2: **B** cancels the dialog, with a **B** prompt next to Cancel. *(manual + unit)*
- [ ] AC3: Before the price is confirmed, A does nothing. After a purchase starts, a second
  A does nothing. With too little gold, A does nothing. The B prompt is hidden whenever
  Cancel is disabled. *(unit + manual)*
- [ ] AC4: When the price is unavailable, A and B both press Okay and close the dialog.
  *(unit)*
- [ ] AC5: When the dialog closes for any reason, A/B bindings and prompts are removed, and
  A/B behave normally again. *(unit + manual)*
- [ ] AC6: While the dialog is open, AH bumper tab switching is paused (no LB/RB bindings or
  tab icons), and it resumes when the dialog closes. *(unit + manual)*
- [ ] AC7: Nothing binds or shows in combat, and bindings are cleared when combat starts.
  After combat, an open, focused dialog gets A/B again. Nothing is blocked. *(unit + manual)*
- [ ] AC8: No Couchcraft code calls `BuyNow`, `Cancel`, `ConfirmCommoditiesPurchase` or other
  `C_AuctionHouse` functions, and purchases happen only through the secure click. No writes
  to Blizzard frames or shared controller state. *(static + unit)*
- [ ] AC9: The QoL checkbox "Auction House buy confirmation" exists (default on) and turns the
  feature off and on immediately. It isn't greyed out by the bumper master. The setting is
  account-wide and persists. *(unit + manual)*
- [ ] AC10: A missing dialog, buttons or hook point skips the feature quietly, and bumper
  switching is unaffected. *(unit)*
- [ ] AC11: Mouse/keyboard play is unchanged. Single-item buyout and bid popups still work
  with the controller as before, with no taint or errors after using the feature.
  *(manual)*
- [ ] AC12: The release step bumps the TOC to 0.5.0 and adds a CHANGELOG entry. luacheck is
  clean and busted passes with 0 pending (with the Blizzard export). *(automated)*

## Open questions
None.
