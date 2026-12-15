# 029: Place the cursor item on the AH Sell tab automatically

Status: Built (2026-12-07)
Replaced by spec 034: the placement became a cursor jump to the Sell slot; the player presses A.
Client: 16001
Version bump: none (folded into the untagged 0.9.3: no TOC change, the 0.9.3 CHANGELOG entry and
README "New in 0.9.3" get a line; user decision 2026-12-07)

## Goal
With a controller, putting an item up for sale takes A in the bags and one more button, not a D-pad
walk to the Sell slot. When the Auction House's Sell tab gets controller focus with an item on the
cursor, Sofabound places that item in the Sell slot and moves the D-pad cursor to the price box.

## User stories
- As a controller player on the Sell tab, I press RT to reach my bags, press A on an item, press RT,
  and the item is already in the Sell slot with the cursor on the gold box.
- As a controller player on the Buy or Auctions tab, I pick an item up in my bags, press RT back to
  the AH, press LB/RB to reach Sell, and the item is placed the same way.
- As a controller player who picks up something that can't be auctioned, I'm told so and the item
  stays on my cursor.

## Behavior

Today (seen by the user, and in the export): RT is Blizzard's "next frame" binding
(`FrameControlsManager.lua:183`, `FocusNextFrameHandler`), moving controller focus between the bags
and the AH. A on a bag item picks it up. The Sell slot takes it only when the player walks the D-pad
cursor to it and presses A (`AuctionHouseSellFrameMixin:OnOverlayClick` →
`SwitchItemWithCursor` → `AuctionHouseFrame:SetPostItem`).

1. **When it's active.** Placement can happen only while **all** of these hold:
   - the setting (Behavior 6) is on, and `ControllerUI.IsGamepadStyle()` is true;
   - the AH is open with controller focus (`TabSwitch.IsControllerFocused("AuctionHouse")`);
   - the Sell tab is showing (`AuctionHouseFrame:IsListingAuctions()`: ItemSell, CommoditiesSell or
     WoWTokenSell display mode);
   - out of combat;
   - `C_Cursor.GetCursorItem()` returns an item location;
   - none of these is up: `AuctionHouseMultisellProgressFrame`, Blizzard's AH dialogs or AH static
     popups, Sofabound's buy confirmation (spec 006), the quantity picker (`ns.QuantityPicker`, any
     caller), or the ring editor (the same read-only checks `AHQuantityPicker.lua` and
     `AHSearchShortcuts.lua` already use).
2. **When it fires.** Only at the moment the conditions **become** true, never repeatedly while
   they stay true. In practice that's:
   - **RT back to the AH** while the Sell tab is showing (focus moves from the bags to the AH);
   - **LB/RB onto the Sell tab** (spec 004's tab switching, or a click on the Sell tab) while the AH
     has controller focus;
   - the AH gaining controller focus by any other route with Sell already showing.

   It doesn't fire when an item is picked up while the AH already has focus on Sell (for example A on
   the item already in the Sell slot, which Blizzard puts on the cursor). That item stays on the cursor
   and Blizzard's handling is unchanged. The planner picks how the transition is detected
   (events, hooks on Blizzard's sell panels' `OnShow` or `SetDisplayMode` as post-hooks, and the same
   poll `AHSearchShortcuts.lua` uses for focus). The check runs once per transition.
3. **Placing.** With `loc = C_Cursor.GetCursorItem()`:
   - If `C_AuctionHouse.IsSellItemValid(loc)` is true: call `AuctionHouseFrame:SetPostItem(loc)`, then
     `ClearCursor()` (the item never left its bag slot; this only drops the cursor pickup, as
     Blizzard's `SwitchItemWithCursor` does). Blizzard's `SetPostItem` picks the right panel
     (commodity, item or WoW Token), resets quantity and fills the default price. If the Sell slot
     already held an item, it's replaced (it was never taken out of the bags).
   - Only if the cursor is clear afterwards and a sell panel holds the item (`GetItem()` is non-nil)
     does it count as placed. If `SetPostItem` bailed (for example no item data yet,
     `ItemCommodityStatus.Unknown`), nothing else happens and the item stays on the cursor.
   - Subject to probe P1.
4. **Not sellable.** The check is `C_AuctionHouse.IsSellItemValid(loc)` with its default
   `displayError = true` (`AuctionHouseDocumentation.lua:816`), called **once** per transition. When the
   item can't be sold, the client itself shows the red error (e.g. "You cannot sell a soulbound item."),
   exactly as when a mouse player drops it on the Sell slot (seen in probe P1, 2026-12-07). Sofabound
   shows no message of its own, and the item stays on the cursor. Any other `IsSellItemValid` call in
   this feature passes `false`, so the error never shows twice.
5. **Cursor to the price box.** After a successful placement, the D-pad cursor moves to the shown
   panel's gold box: `<panel>.PriceInput.MoneyInputFrame.GoldBox`, where `<panel>` is whichever of
   `AuctionHouseFrame.CommoditiesSellFrame` / `ItemSellFrame` is shown. It uses the spec 028 pattern:
   `SmartNavigation:SetTargetButtonForFrame(AuctionHouseFrame, GoldBox)`, then immediately
   `SetTargetButtonForFrame(AuctionHouseFrame, nil)`. It **doesn't** call `SetFocus`: the player
   presses A to type, as on any box (user decision 2026-12-07). For the WoW Token panel (no price
   box) the cursor isn't moved. Subject to probe P2.
6. **Setting.** One new checkbox on Sofabound's Options page in the Auction House group, next to the
   other AH checkboxes: **"Place cursor item on Sell"**, with a tooltip like "With a controller on the
   Auction House Sell tab, an item on your cursor is put up for sale when the Sell tab gets focus, and
   the cursor moves to the price." Default **on**. Same pattern as spec 028's checkbox: a boolean in
   `SofaboundDB`, defaults merged on `ADDON_LOADED`. Turning it off stops placement at once.
7. **No bindings, no icons.** This feature binds no keys and adds no footer prompt or icon: RT and
   LB/RB keep doing what they do today, and placement just happens after them.

## Data & SavedVariables
- `SofaboundDB`: one new boolean for the setting (name chosen by the planner, following the existing
  AH setting keys), default `true`. A missing key gets the default from the merge. No upgrade needed.
- Nothing per character.

## Events / APIs involved
- `C_Cursor.GetCursorItem`, `ClearCursor` (whitelisted already), `C_AuctionHouse.IsSellItemValid`
  (new to `.luacheckrc` if not there; its `displayError` argument defaults to true and shows the red
  error).
- `AuctionHouseFrame:SetPostItem(itemLocation)` (`Blizzard_AuctionHouseFrame.lua:608`),
  `AuctionHouseFrame:IsListingAuctions()` (`:603`), the sell panels' `GetItem()`.
- `SmartNavigation:SetTargetButtonForFrame` (SecureHelper-wrapped, already whitelisted by spec 028
  for the search box, Filter button and nil). `tests/static_spec.lua`'s whitelist gains the gold box
  form.
- `TabSwitch.IsControllerFocused`, `ControllerUI.IsGamepadStyle`, and the popup/dialog/picker reads
  already used by `AHQuantityPicker.lua` and `AHSearchShortcuts.lua`.
- Optional post-hooks (`hooksecurefunc` / `HookScript`) on `AuctionHouseFrame.SetDisplayMode` or the
  sell panels' `OnShow`, to notice the tab change. Post-hooks only.

## Combat & taint considerations
- Out of combat only. `SetTargetButtonForFrame` is refused in combat, and posting isn't something
  done in combat. In combat, nothing is placed and the cursor item stays where it is.
- Taint: `SetPostItem` runs from insecure addon code and writes Blizzard's sell panel state
  (`itemLocation`, quantity, price). The player then presses Blizzard's Post button, which reads that
  state and posts. Whether that post (and buying afterwards on the Buy tab) stays clean is the main
  risk: probe P1.
- Never call `Click()` on Blizzard frames, `OnOverlayClick`, `SwitchItemWithCursor`, `PostItem`, any
  menu opener, or unwrapped `SmartNavigation` methods. Never assign fields on Blizzard frames. Never
  write into `GamepadMode` binding groups or the binding manager, and never bind RT or the bumpers.

## Unproven client behavior
| Behavior the design needs | Why it's uncertain | Smallest in-game test (pass/fail) | Result |
|---|---|---|---|
| P1: Insecure `AuctionHouseFrame:SetPostItem(C_Cursor.GetCursorItem())` then `ClearCursor()` places the cursor item in the Sell slot (commodity and non-commodity), and Blizzard's Post button then posts it with no "Interface action failed", blocked-action popup or Lua error. Buying on the Buy tab afterwards is also clean | `SetPostItem` from addon code is untested; it writes the panel state the protected-looking post flow reads | Probe below, steps 4–7 | partly passed (2026-12-07, user): with Start, a potion and a piece of gear were placed (`probe true`, `placed true`; quantity set to the whole stack), a soulbound item gave `probe false` and stayed on the cursor. No failed-action or blocked-action messages. Posting and buying afterwards weren't tested (the AH was stuck loading): **risk accepted by the user (2026-12-07)**; AC7 and AC9 check them in the final test |
| P2: `SetTargetButtonForFrame(AuctionHouseFrame, <panel>.PriceInput.MoneyInputFrame.GoldBox)` then `(…, nil)` moves the D-pad cursor to the gold box right after `SetPostItem`, A then lets you type a price, and Blizzard doesn't pull the cursor elsewhere | Spec 028 proved the call for the search box and Filter; a money input box inside the sell panel, just after the panel re-lays itself out, is untested | Probe below, step 4 | passed (2026-12-07, user): the D-pad cursor moved to the unit price box after placing |
| P3: `ERR_AUCTION_BOUND_ITEM` exists on Forever and reads as a fitting message | GlobalStrings aren't in the export | Probe step 0 | passed (2026-12-07, user): prints "You cannot sell a soulbound item." No longer needed: the client shows its own error (Behavior 4) |

Placement **detection** (focus change, tab change) uses our own code and spec 028's confirmed
focus check, and A/RT/LB/RB keep their confirmed behavior, so it isn't probed separately.

### Probe (chat; nothing installed)
`/reload` first, so the once-per-load failure message can show. Type each line with the keyboard.
Use cheap items you don't mind posting, or cancel the auctions afterwards.

0. `/dump ERR_AUCTION_BOUND_ITEM` — note what it prints (P3).
1. `/run SBP=function() local a,l=AuctionHouseFrame,C_Cursor.GetCursorItem() local ok=l and C_AuctionHouse.IsSellItemValid(l) print("probe",ok) if ok then a:SetPostItem(l) ClearCursor() SBQ(a) end end`
2. `/run SBQ=function(a) local n,c=SmartNavigation,a.CommoditiesSellFrame local p=c:IsShown() and c or a.ItemSellFrame print("placed",p:GetItem()~=nil) n:SetTargetButtonForFrame(a,p.PriceInput.MoneyInputFrame.GoldBox) n:SetTargetButtonForFrame(a) end`
3. `/run local b=CreateFrame("Button","SofaboundProbePlace",UIParent) b:RegisterForClicks("AnyDown") b:SetScript("OnClick",SBP) SetOverrideBindingClick(b,true,"PADFORWARD",b:GetName())`
   (Three lines, each under the 255-character chat limit. Each prints nothing when typed.)
4. With the controller: open the AH, LB/RB to **Sell**, RT to the bags, A on a **commodity** (e.g. a
   herb), RT back to the AH, press **Start**. **Pass:** chat prints `probe true` and `placed true`
   and the herb shows in the Sell slot, and the D-pad cursor is on the gold box.
   Press A and type a price (P2).
5. Press **Post** with the D-pad and A. **Pass:** the auction posts with no errors or blocked actions.
6. Repeat 4–5 with a **non-commodity** (a piece of gear).
7. Repeat 4 with a **soulbound** item: **Pass:** `probe false`, nothing else, item stays on the
   cursor. Then LB/RB to Buy, buy one cheap item and close the AH with B. **Pass:** clean.

Seen during the probe (2026-12-07): coming back to the AH with RT/LT puts the D-pad cursor on the
window's close X, Blizzard's default. A red "can't sell" message appeared for the soulbound item
after Start: it comes from `IsSellItemValid`'s default `displayError = true`.

**Fail:** any "Interface action failed", blocked-action popup, Lua error, the item not placing, or
the cursor not reaching the gold box (note which).

Remove: `/reload` (drops the binding, the button's script and `SBP`). The Start binding is global
until then, so `/reload` before anything else.

## Addon communication
None.

## Edge cases
- **Mouse or keyboard:** with gamepad style off, or the AH not controller-focused, nothing happens.
  Mouse players keep Blizzard's drag-and-drop.
- **Item already in the Sell slot:** replaced by the cursor item (Behavior 3).
- **Item data not cached** (`SetPostItem` bails on `ItemCommodityStatus.Unknown`): the item stays
  on the cursor, no error is shown, and the player can try again (switch tab or RT away and back).
  The planner may add one retry on `ITEM_DATA_LOAD_RESULT` if it's cheap; it isn't required.
- **WoW Token:** `SetPostItem` shows the token panel; the item is placed, the cursor isn't moved.
- **Multisell in progress:** `AuctionHouseMultisellProgressFrame` shown blocks placement.
- **Cursor holds something that isn't an item** (spell, macro, money): `GetCursorItem` is nil, so
  nothing happens.
- **Picking the item back up from the Sell slot with A:** no transition, so it stays on the cursor.
- **RT to the AH on the Buy or Auctions tab:** nothing happens until LB/RB reaches Sell.
- **Entering combat:** nothing placed. A transition that happens during combat isn't replayed later.
- **Spec 027's quantity picker or spec 028's shortcuts open:** the picker blocks placement; spec 028
  is only live on Buy, so they never meet.
- **Login, `/reload`, AH addon not loaded yet:** hook on its load as the other AH modules do.
- **Locales:** no text matched. The fallback error text, label and tooltip are English like the other
  settings.

## Out of scope
- Selecting a bag item without picking it up (highlight-only + RT): the user chose pick-up with A.
- Binding or changing RT, LB or RB.
- Starting to type in the price box (`SetFocus`).
- Posting automatically, setting a price, or undercutting.
- Other windows (mail, trade, vendor).
- Combat use.

## Acceptance criteria
- [ ] AC1: Unit test. With every Behavior 1 condition holding, a transition (focus gained, or the
  Sell tab shown) calls `SetPostItem` with the cursor's item location, then `ClearCursor`, once.
  Remove any one condition and nothing is called (each condition tested).
- [ ] AC2: Unit test. While the conditions stay true, no further calls happen (no repeat on later
  polls, events or `CURSOR_CHANGED`). A new transition (focus lost and regained, tab away and back)
  fires again.
- [ ] AC3: Unit test. After a successful placement, `SetTargetButtonForFrame(AuctionHouseFrame,
  <shown panel>.PriceInput.MoneyInputFrame.GoldBox)` then `(AuctionHouseFrame, nil)` are called, in
  that order, for both the commodity and item panels; never `SetFocus`. With the token panel shown, or
  when `SetPostItem` didn't place the item, the cursor isn't moved.
- [ ] AC4: Unit test. An unsellable cursor item: `IsSellItemValid` is called once with the error
  shown (no `false` argument), then no `SetPostItem`, no `ClearCursor`, no cursor move, and Sofabound
  adds no message of its own. Nothing more is called until a new transition.
- [ ] AC5: Unit test. The checkbox exists in the AH group, defaults to on, and is saved in
  `SofaboundDB`. Off: transitions do nothing.
- [ ] AC6: Static test. `tests/static_spec.lua` allows `SetTargetButtonForFrame` with the gold box
  form, still bans every other unwrapped `SmartNavigation` use, and this module binds no keys and calls
  no `Click`, `PostItem`, `SwitchItemWithCursor` or `OnOverlayClick`.
- [ ] AC7: In game. On Sell: RT to bags, A on a commodity, RT back: it's in the Sell slot and the
  cursor is on the gold box; A lets you type a price; Post works. Same for a non-commodity. No
  "Interface action failed", blocked-action popup or Lua error (`/reload` first).
- [ ] AC8: In game. On Buy with an item picked up, RT to the AH, then LB/RB to Sell: placed as in AC7.
  On Auctions, the same.
- [ ] AC9: In game. A soulbound item: the client's red error shows once, the item stays on the cursor. With the mouse,
  with the setting off, or in combat, nothing is placed. Buying on the Buy tab afterwards is clean.
- [ ] AC10: The 0.9.3 CHANGELOG entry and README "New in 0.9.3" get a line. TOC stays 0.9.3.

## Open questions
- None. Probes done; posting/buying risk accepted (2026-12-07).
