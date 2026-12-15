# 027: AH quantity picker on the Sell tab, as a reusable picker

Status: Built
Replaced by spec 034: the Sell tab picker and the shared picker are removed (tap X now moves to the box).
Client: 16001
Version bump: none (folded into the untagged 0.9.3: no TOC change, the 0.9.3 CHANGELOG entry and
README "New in 0.9.3" get a line; user decision 2026-12-05)

## Goal
With a controller, setting how many to post on the Auction House Sell tab is as easy as setting how
many to buy: the same **(X) Quantity** prompt and number picker as spec 020's buy panel. The picker
becomes one reusable module that both panels (and later features) use.

## User stories
- As a controller player posting herbs, I press X on the Sell tab, step the amount with the D-pad
  and bumpers, press A, and post with Blizzard's Post button.
- As a controller player posting a stack of a non-commodity item as separate auctions, the same
  works on that sell panel.
- As the developer, I can open the same quantity picker from another feature by giving it an
  anchor, a start value, a maximum and what to do on Okay/Cancel.

## Behavior

### Part A: reusable quantity picker (refactor, no change for the buy panel)
1. The popup, its maths and its controls move out of `AHQuantityPicker.lua` into a new module,
   `Sofabound/QuantityPicker.lua` (`ns.QuantityPicker`), loaded before `AHQuantityPicker.lua`.
   It owns, unchanged from spec 020:
   - the frame with the stack split popup's look (size, background, amount font, arrows,
     Okay/Cancel, `OKAY` / `CANCEL` strings), anchored `BOTTOMLEFT` to the caller's anchor's
     `TOPLEFT`, clamped to screen;
   - range 1…max, no wrap; the start value is the caller's value clamped to 1…max;
   - D-pad ←/→ ±1, held repeats (first after 0.4 s, then every 0.1 s, ±10 after 1.5 s held);
     LB/RB ±10; arrows disabled at the ends; mouse arrows ±1 and mouse Okay/Cancel;
   - A = Okay (calls the caller's confirm with the value, then closes), B = Cancel (closes, calls
     the caller's cancel). Same press/release rules as spec 020 (A/B act on release only after
     their own press; stepping acts on press);
   - the open picker's footer **(D-pad ↔) Amount (LB/RB) ±10 (A) Okay (B) Cancel**;
   - its own override bindings for A, B, D-pad ←/→, LB/RB while open, on a private owner frame
     separate from every other feature's; insecure 1×1 key buttons (global names start with
     `Sofabound`), pressing no Blizzard button;
   - out of combat only: closes (as Cancel) and unbinds on `PLAYER_REGEN_DISABLED`; nothing opens
     in combat;
   - `SetMax(n)`: follows a changed maximum (value clamps down; max below 1 closes as Cancel);
   - its pure maths (`Clamp`, `Step`, `StartValue`, `ArrowStates`, `HoldStep`, `NormalizeMax`,
     `IsValidQuantity`) as pure functions on the module, unit-tested without WoW APIs.
2. Callers give: the anchor frame, start value, maximum, confirm and cancel callbacks, and
   open/close notifications (the AH uses them for the bumper pause). Only one picker is open at a
   time; opening while open does nothing.
3. `AHQuantityPicker.lua` keeps only the AH glue: finding the panel, reading the maximum, the
   (X) Quantity prompt and its X binding, the conditions, the bumper pause
   (`TabSwitch.SetPaused("AuctionHouse", "AHQuantityPicker", open)`), applying the amount, and the
   ring-editor rule. Its public functions that other files or tests use (`IsOpen`, `IsEnabled`,
   `SettingsChanged`, `GetStatus`, …) keep working; `StickScrollWindows.lua` still asks
   `ns.AHQuantityPicker.IsOpen()` (true whichever panel opened the picker).
4. The buy panel behaves exactly as spec 020 describes, after the refactor, with one change: when
   the ring editor opens while the picker is open, the picker **closes as Cancel** on the buy panel
   too, as on the sell panel (spec 020 kept it open with its keys dropped; user decision
   2026-12-05). Spec 020's buy-panel tests keep passing (moved or adapted where the code moved;
   the ring-editor test changes to expect Cancel).

### Part B: the Sell tab
5. **Panels:** `AuctionHouseFrame.CommoditiesSellFrame` and `AuctionHouseFrame.ItemSellFrame`
   (both from `AuctionHouseSellFrameTemplate`, `Blizzard_AuctionHouseSellFrame.xml`), whichever is
   shown. Each has `QuantityInput` (box `QuantityInput.InputBox`, Blizzard's own Max button) and a
   `PostButton`. Blizzard hides `QuantityInput` when the item can be posted only once.
6. **Prompt (X) Quantity**, the same ControllerUI footer as the buy panel, inside the sell panel,
   centred below its **Post** button. Shown when all hold:
   - a sell panel is visible with an item set and its `QuantityInput` shown;
   - the maximum is a plain number ≥ 2 (below that the prompt is hidden);
   - the AH has controller focus, controller mode, the setting is on, out of combat;
   - none of Blizzard's AH popups is shown (`AUCTION_HOUSE_STATIC_POPUPS`, e.g. the post warning
     and post error) and `AuctionHouseMultisellProgressFrame` isn't shown;
   - the picker isn't open, and Sofabound's ring editor isn't shown.
   There is no greyed state on the sell panel: the maximum comes from the bags, not a search.
7. **Maximum** = `C_AuctionHouse.GetAvailablePostCount(itemLocation)`, the same number Blizzard's
   Max button uses (`AuctionHouseSellFrameMixin:GetMaxQuantity`), with `itemLocation` read from the
   panel (`GetItem()`). Read at call time under `pcall`; nil, a secret or a non-number hides the
   prompt. Gold for the deposit is not considered (Blizzard's Post button stays disabled if the
   player can't pay, as now).
8. **X** opens the reusable picker, anchored above the sell panel's quantity box, starting at the
   box's value (clamped to 1…max). Controls, footer, bumper pause and mouse behavior are the same as
   on the buy panel.
9. **A (Okay)** applies the amount the way spec 020 does: `QuantityInput:SetQuantity(n)`, then the
   box's own input-changed callback (`InputBox:GetInputChangedCallback()`), as typing does. On the
   sell panel that callback clamps to the maximum and runs Blizzard's `UpdatePostState` (deposit,
   total price, Post and Max buttons). Out of combat only.
10. The player then posts with Blizzard's own **Post** button (and Blizzard's post warning popup,
    if it appears). Sofabound never posts.
11. **Closes as Cancel** (nothing applied) when: the sell panel hides (tab change, AH closed,
    item removed), the panel's item changes, the maximum drops below 1, an AH popup or the multisell
    progress frame shows, AH focus is lost, mouse mode starts, combat starts, the setting is turned
    off, or the ring editor opens. A maximum that drops but stays ≥ 1 clamps the value down.

## Data & SavedVariables
- No new saved data. The existing `SofaboundDB.ahQuantityPicker.enabled` (default on) turns the
  picker on and off on **both** panels.
- Settings page: the existing "Auction House quantity picker" checkbox stays (same variable);
  only its tooltip changes, to say X on the buy or sell panel opens a number picker to set how many
  to buy or post.
- Upgrading: nothing to migrate; `schemaVersion` unchanged.

## Events / APIs involved
- `AuctionHouseFrame.CommoditiesSellFrame` / `.ItemSellFrame`: `:IsShown()`, `:GetItem()`,
  `.QuantityInput` (`:IsShown()`, `:GetQuantity()`, `:SetQuantity(n)`), `.QuantityInput.InputBox`
  (`:GetInputChangedCallback()`), `.PostButton` (anchor for the footer only).
- `C_AuctionHouse.GetAvailablePostCount(itemLocation)`: added to the narrowed `C_AuctionHouse`
  allowance in `tests/static_spec.lua`, for `AHQuantityPicker.lua` only.
- `StaticPopup_Visible` with `AUCTION_HOUSE_STATIC_POPUPS`, `AuctionHouseMultisellProgressFrame`
  (read only). New globals go in `.luacheckrc` deliberately.
- `HookScript("OnShow"/"OnHide")` post-hooks on both sell panels (re-evaluate only), the
  existing poll for focus, item and maximum changes; `BAG_UPDATE_DELAYED` may trigger a
  re-check (the coder verifies the event exists on Forever).
- Existing: `SetOverrideBindingClick` / `ClearOverrideBindings`, `PLAYER_REGEN_DISABLED/ENABLED`,
  `GAME_PAD_ACTIVE_CHANGED`, `OKAY`, `CANCEL`, `FRAME_ACTION_AMOUNT`.
- Stubs for the sell panels are checked against the Blizzard export.

## Combat & taint considerations
- Out of combat only, as spec 020. Insecure frames, private override-binding owners.
- Never opens, calls, hooks or writes Blizzard's `StackSplitFrame`, SmartNavigation, `GamepadMode`
  groups or the binding manager.
- **Posting stays Blizzard's.** Never call `C_AuctionHouse.PostCommodity`, `PostItem`,
  `ConfirmPostCommodity`, `ConfirmPostItem`, the sell panels' `PostItem` / `StartPost` /
  `ConfirmPost` / `SetToMaxQuantity`, the Post or Max button's click, or the AH popups. Spec 006's
  purchase ban stays. The static test bans all of these in every file.
- The one write: the sell panel's quantity box plus its input-changed callback, run from addon
  code. That callback writes Blizzard state (`UpdatePostState`), and Blizzard's post functions are
  `HasRestrictions` with `SecretArguments = "AllowedWhenUntainted"`. So posting after it is the
  risk tested below.

## Unproven client behavior
| Behavior the design needs | Why it's uncertain | Smallest in-game test (pass/fail) | Result |
|---|---|---|---|
| R1: Setting a **commodity** sell panel's quantity from insecure code (`SetQuantity` + input-changed callback), then posting with Blizzard's Post button, works with no blocked action | Spec 020's spike covered only the buy path. The sell callback runs `UpdatePostState` insecurely, and `PostCommodity` / `ConfirmPostCommodity` are restricted (`AllowedWhenUntainted`) | `/reload`, put a commodity stack (≥ 3) in the sell panel, run the R1 line below, check Quantity, Deposit and Total changed. Press Post with the controller; accept Blizzard's post warning if it appears. **Pass:** the auction posts with that quantity; no "Interface action failed", no blocked-action popup, no Lua error. **Fail:** any of those | passed (2026-12-05: the quantity changed from 3 to 2 and posting gave no issues, as reported by the user) |
| R2: The same on the **item** sell panel posting several auctions (multisell) | Different post call (`PostItem` / `ConfirmPostItem`) and Blizzard's multisell progress loop | Only if you have a stackable non-commodity item. `/reload`, put ≥ 3 in the sell panel, run the R2 line, post with the controller. **Pass:** all auctions post, progress bar completes, no errors. **Fail:** any error, or posting stops | risk accepted by the user (2026-12-05): not testable then, because AH searches kept spinning and never returned (cause unknown; watch for it in the final test). Checked in the final in-game test (AC8) |
| R3: `GetAvailablePostCount` returns a plain number matching Blizzard's Max button | Not used by Sofabound yet; secret values exist on Forever | During R1, run the R3 line: it prints the number. **Pass:** a plain number equal to what Max sets. **Fail:** nil, an error or a secret | passed (2026-12-05: printed `72 false`, with 72 of the item in the bags) |

Probe lines (chat; nothing installed, nothing to remove):
- R1: `/run local f=AuctionHouseFrame.CommoditiesSellFrame f.QuantityInput:SetQuantity(2) f.QuantityInput.InputBox:GetInputChangedCallback()()`
- R2: `/run local f=AuctionHouseFrame.ItemSellFrame f.QuantityInput:SetQuantity(2) f.QuantityInput.InputBox:GetInputChangedCallback()()`
- R3: `/run local f=AuctionHouseFrame.CommoditiesSellFrame print(C_AuctionHouse.GetAvailablePostCount(f:GetItem()), issecretvalue and issecretvalue(C_AuctionHouse.GetAvailablePostCount(f:GetItem())))`

Chat `/run` code is insecure like addon code, so it taints the same way. If R1 fails, the sell
part is redesigned with the user (e.g. apply through `SetQuantity` plus `UpdatePostState` only,
or drop applying); Part A can still be built.

Not risks (confirmed cases match): the X/A/B/D-pad/bumper override bindings in the AH (spec 020,
same API, frame kind and combat state); the picker frame and footer (spec 020).

## Addon communication
None.

## Edge cases
- Max = 2: both directions work once; at the ends the arrows disable. A still applies.
- Box shows 0 or more than the maximum (e.g. bags changed): the picker starts clamped to 1…max.
- Posting or looting while the picker is open changes the maximum: the value clamps; below 1 it
  closes.
- The player drops a different item on the sell panel with the mouse while the picker is open:
  closes as Cancel.
- Switching from the Sell tab to Buy (or back) with the picker open: it closes as Cancel; the
  other panel's prompt shows if its conditions hold.
- Both a buy panel and a sell panel can't be visible together; if the code ever sees both, it
  prefers neither and shows no prompt.
- Missing panel, input, Post button, API or popup list after a patch: the sell part skips quietly;
  the buy part and specs 004/006 keep working.
- Non-English clients: labels from Blizzard globals, "±10" language-neutral.

## Out of scope
- A Max shortcut in the picker (Blizzard's Max button stays); typing digits; opening by mouse.
- Price, duration or any other sell control.
- Using the picker outside the AH (vendors, bag stack split) in this spec; the module only makes
  that possible later.
- Posting from Sofabound, or a Sofabound post confirmation.

## Acceptance criteria
- [x] AC1: In-game risks R1 and R3 passed (and R2, or its risk accepted by the user) before Part B
  is built. *(manual, recorded in this spec: R1 and R3 passed, R2 risk accepted, 2026-12-05)*
- [ ] AC2: `QuantityPicker.lua` exists, loads before `AHQuantityPicker.lua`, and holds the popup,
  bindings, footer, hold-repeat and pure maths; `AHQuantityPicker.lua` no longer builds a picker
  frame or binds the picker's keys. *(static + unit)*
- [ ] AC3: The reusable picker works from a caller's anchor, start value, maximum and callbacks:
  clamps, steps (±1, held repeat timing, ±10), A confirms with the value, B cancels, `SetMax`
  clamps or closes, combat closes it, and a second open while open does nothing. *(unit)*
- [ ] AC4: The buy panel behaves as spec 020 after the refactor (prompt, greyed state, controls,
  apply, bumper pause, close rules); spec 020's tests pass. *(unit + manual)*
- [ ] AC5: On either sell panel, with a controller, (X) Quantity shows centred below Post under all
  of Part B's conditions, and is hidden when the quantity box is hidden, the maximum is below 2, an
  AH popup or the multisell progress frame is shown, or any other condition fails. *(unit + manual)*
- [ ] AC6: X opens the picker above the sell panel's quantity box, starting at the box's value
  clamped to 1…`GetAvailablePostCount`. *(unit + manual)*
- [ ] AC7: A applies the amount: the box, deposit, total, Post and Max buttons update as if typed,
  and the picker closes; B closes without changing anything. *(unit with stub panels + manual)*
- [ ] AC8: After applying, posting with Blizzard's Post button works with no "Interface action
  failed", blocked-action popup or Lua error, on both panels. On the item panel, posting 2 or more
  auctions completes the progress bar (R2's accepted risk, first checked here). *(manual)*
- [ ] AC9: The picker closes as Cancel on every case in Behavior 11, follows a changed maximum,
  and nothing binds or shows in combat. *(unit + manual)*
- [ ] AC10: Static checks: no file calls Blizzard's posting or purchase functions or the sell
  panels' post/confirm/max methods; `GetAvailablePostCount` is allowed only in
  `AHQuantityPicker.lua`; spec 020's `StackSplitFrame`/SmartNavigation/`GamepadMode` bans still
  hold. *(static)*
- [ ] AC11: The "Auction House quantity picker" checkbox turns both panels' pickers off and on at
  once; its tooltip mentions buying and posting. *(unit + manual)*
- [ ] AC12: Mouse/keyboard play on the Sell tab is unchanged, and Blizzard's Max button still
  works. *(manual)*
- [ ] AC13: Release step: no TOC change (stays 0.9.3); the 0.9.3 CHANGELOG entry and README
  "New in 0.9.3" get a line about the Sell tab picker. luacheck clean, busted passes with
  0 pending (with the Blizzard export). *(automated)*

## Open questions
- Whether the footer fits below the sell panel's Post button without being cut off (spec 020 had
  to move the buy prompt). Checked in the in-game test; moved in a fix if needed.
