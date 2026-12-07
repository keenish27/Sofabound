# Tasks for 029: Place the cursor item on the AH Sell tab automatically
Spec: docs/specs/029-ah-sell-place-cursor-item.md

| Task | Title | Depends on | Sensitive | Status |
|---|---|---|---|---|
| T1 | Add the AHSellPlace module (transition tracking, placing, cursor to the gold box, combat, static checks) | none | yes | done |
| T2 | Add the "Place cursor item on Sell" checkbox and the 0.9.3 notes | T1 | yes | todo |

T1 adds `AHSellPlace.lua` to the TOC with its saved setting (default on, merged from `ns.DB_DEFAULTS`),
fully tested, plus the static-check changes that allow its one `C_AuctionHouse` read and its two
`SetTargetButtonForFrame` lines. After T1 the feature works with the default; it can only be turned
off by editing SavedVariables. T2 adds the Options checkbox and the docs lines. The addon loads and
works after each task.

This follows spec 028's split. T1 has no bindings or icons, so it is smaller than 028 T1, but most of
its work is in the stubs and static checks. Putting the Settings row in too would push its reading
past about 55k tokens and mix two separately reviewable changes.

The version stays 0.9.3 (spec: "Version bump: none"). No task touches the TOC's version. T2 adds a
line to the existing 0.9.3 entry in `CHANGELOG.md` and to the README's "New in 0.9.3". There is no
release task.

## Shared decisions
These are design choices within the spec, which always comes first. Names are fixed unless a task
says otherwise.

### Where the code lives
- **`Sofabound/AHSellPlace.lua`** (new, T1): `ns.AHSellPlace`. In the TOC right after
  `AHSearchShortcuts.lua` and before `CameraHold.xml`. `tests/ah_search_shortcuts_spec.lua:81-86`
  currently pins `AHSearchShortcuts.lua + 1 == CameraHold.xml`; T1 changes that test to expect
  `AHSellPlace.lua` there. The new file loads after `ControllerUI`, `TabSwitch`, `AHBuyConfirm`,
  `QuantityPicker`, `AHQuantityPicker`, `StickScroll` and `AHSearchShortcuts`, and before `RingEditor`
  and `Settings`. Every other module is looked up through `ns` **at call time**.
- Public functions: `IsEnabled()`, `SettingsChanged()`, `GetStatus()` (nil / "done" / "skipped"), and
  `IsOnSell()` (test helper: the tracked "on Sell with focus" state). T2 uses only `SettingsChanged`.
- No ITEM_DATA_LOAD_RESULT retry (the spec makes it optional). If `SetPostItem` bails, the item
  stays on the cursor and the player tries again by leaving and coming back.

### Names
- Saved setting: `SofaboundDB.ahSellPlace = { enabled = true }` (`ns.DB_DEFAULTS.ahSellPlace`), the
  same shape as `ahBuyConfirm`, `ahQuantityPicker` and `ahSearchShortcuts`. Read from `ns.db` at call
  time, never cached or replaced (the Settings page holds the table). A missing table or a non-false
  value counts as on. No upgrade code.
- Settings variable (T2): `SOFABOUND_AHSELLPLACE_ENABLED`, label "Place cursor item on Sell", tooltip
  "With a controller on the Auction House Sell tab, an item on your cursor is put up for sale when the
  Sell tab gets focus, and the cursor moves to the price."
- No named frames: the module creates one private, unnamed `Frame` for its `OnUpdate`. No buttons,
  no binding owner, no icons.

### The transition (spec Behavior 2)
- The module tracks one boolean, `onSell`: **the AH is visible, `ns.TabSwitch.IsControllerFocused
  ("AuctionHouse")` is true, and `AuctionHouseFrame:IsListingAuctions()` is true** (all read under
  `pcall`; a missing or failing read counts as false).
- A **transition** is `onSell` going from false to true. Placement is tried once, at that moment, and
  only then. Every other Behavior 1 condition (setting, gamepad style, combat, blockers, cursor item)
  is checked **at** the transition, not tracked. So turning the setting on, leaving combat, a blocker
  closing, or picking an item up (`CURSOR_CHANGED`, A on the Sell slot) never fires on its own: those
  aren't transitions. This is what makes AC2 and "a transition during combat isn't replayed" hold.
- `onSell` is updated on every check, **whatever the setting or combat state**, so it never goes
  stale. `onSell` is set to true **before** anything is placed.
- AH hidden: `onSell` becomes false and the `OnUpdate` stops.

### When the check runs
- Post-hooks only, each just marking the module "dirty": `HookScript("OnShow"/"OnHide")` on
  `AuctionHouseFrame` (also starts/stops the `OnUpdate`), on `AuctionHouseFrame.CommoditiesSellFrame`
  and `.ItemSellFrame`, and on `.WoWTokenSellFrame` if it exists (optional: skip it quietly if missing
  or without `HookScript`). The `EventRegistry` callback `"Gamepad.RefreshFrameFocus"` (private owner),
  `GAME_PAD_ACTIVE_CHANGED`, and `INPUT_DEVICE_INTERFACE_TRANSITION` (under `pcall`) mark dirty too.
- **The check never runs inside a hook or callback.** It runs from the module's own `OnUpdate`: on
  the first frame after something marked it dirty, and otherwise every 0.2 s (as a fallback for focus
  changes with no event). The `OnUpdate` runs while `AuctionHouseFrame` is shown, in and out of combat,
  with the setting on or off (it only reads until a transition passes every condition).
  Why: `SetPostItem` changes the AH's display mode and shows/hides sell panels, so calling it from a
  sell panel's `OnShow` would re-enter Blizzard's display-mode update half way through; and calling it
  from the focus callback would run it inside Blizzard's focus code (`FrameControlsManager.lua:71-112`,
  `:1003-1007`). From our own `OnUpdate` it runs in a plain addon handler after Blizzard has finished,
  like the probe's `OnClick`. By then Blizzard's focus return has already picked its own button
  (`SmartNavigation.lua:384-390`, `:904-935`, `:949-958`), so our cursor move comes after it.
- `SetPostItem` (ours) causes more hooks to fire; they only mark dirty, and the next check sees
  `onSell` still true (no transition).
- `hooksecurefunc` is **not** used: `tests/ah_buy_confirm_spec.lua` (AC8) bans the word
  `SetDisplayMode` in every addon file, comments included, so this file never names it.

### The conditions at a transition (spec Behavior 1), cheapest first, stop at the first that fails
1. setup done, `IsEnabled()`, `ns.ControllerUI.IsGamepadStyle()`;
2. out of combat (a `combat` flag between `PLAYER_REGEN_DISABLED`/`ENABLED`, or `InCombatLockdown()`),
   and the Combat addon restriction not active (copy `AHSearchShortcuts.lua`'s `CursorBlocked`: a
   failing read counts as blocked);
3. nothing blocking (copy `AHSearchShortcuts.lua`'s `Blocked`/`PopupShown` rules): `AuctionHouseFrame.
   BuyDialog` visible (this also covers Sofabound's buy confirmation, a footer on that dialog);
   `ns.QuantityPicker.IsOpen()` (any caller); `ns.RingEditor.IsShown()`; any name in
   `AUCTION_HOUSE_STATIC_POPUPS` shown per `StaticPopup_Visible`; `AuctionHouseMultisellProgressFrame`
   shown. A missing or failing popup/multisell read counts as shown;
4. `C_Cursor.GetCursorItem()` (under `pcall`) returns a non-nil value: `loc`.
`C_AuctionHouse` is read only after step 4 passes, so other suites' "reads no `C_AuctionHouse` key"
tests stay true when no item is on the cursor.

### Placing (spec Behaviors 3 to 5), in this order
1. `C_AuctionHouse.IsSellItemValid(loc)`: **exactly one argument** (the default `displayError = true`
   shows the client's red error), called once per transition, under `pcall`. Not exactly `true` (false,
   nil or a raise) → stop: no `SetPostItem`, no `ClearCursor`, no cursor move, no message of our own.
   This is the file's only `IsSellItemValid` call.
2. `ah:SetPostItem(loc)` under `pcall`.
3. **Placed** only if one of `CommoditiesSellFrame`, `ItemSellFrame`, `WoWTokenSellFrame` (if present)
   reports `GetItem()` **equal to `loc`** (`rawequal`: Blizzard stores the very object passed,
   `Blizzard_AuctionHouseSellFrame.lua:385`, `:411-413`). Checking identity, not just non-nil, matters:
   when `SetPostItem` bails (unknown item data, `Blizzard_AuctionHouseFrame.lua:613-616`) it never
   reaches `ClearPostItem`, so an older item can still be in the slot. Not placed → stop, **no
   `ClearCursor`**, and the item stays on the cursor (spec Behavior 3, Edge cases).
4. `ClearCursor()`.
5. If `C_Cursor.GetCursorItem()` now reads nil **and** the panel holding `loc` is the commodity or item
   panel: move the D-pad cursor (below). The token panel: no move.

### Cursor to the gold box (spec Behavior 5)
- Exactly two calls, each a **bare statement alone on its line** in a small local wrapper run under
  `pcall` (as `AHSearchShortcuts.lua`'s `TargetSearchBox`/`ClearTarget`), with `ah` the local holding
  `AuctionHouseFrame` and `panel` the local holding the placed sell panel:
  `SmartNavigation:SetTargetButtonForFrame(ah, panel.PriceInput.MoneyInputFrame.GoldBox)`, then
  `SmartNavigation:SetTargetButtonForFrame(ah, nil)`.
- Never `SetFocus` on the gold box or anything else; never read or name `GetCurrentButton`.
- Only after a successful placement, out of combat and with the restriction off (already checked).

### Never
`Click`, `OnOverlayClick`, `SwitchItemWithCursor`, `PostItem` or any post/confirm function, any menu
opener, any unwrapped `SmartNavigation` method, `SetDisplayMode`, assigning fields on Blizzard frames,
override bindings or any binding call, `GamepadMode`/binding-manager writes, `ItemUtil.PickupBagItem`
or any other pickup call. No prints or messages.

### Combat
- `PLAYER_REGEN_DISABLED`: set `combat`. `PLAYER_REGEN_ENABLED`: clear it, run a pending setup, mark
  dirty. Neither places anything: leaving combat isn't a transition, and `onSell` was kept up to date
  during combat.
- Setup (frame, hooks, listeners) only out of combat; asked for in combat, it waits for
  `PLAYER_REGEN_ENABLED`.

### Setup
- On `ns.OnInitialize` when `Blizzard_AuctionHouseUI` is already loaded (`C_AddOns.IsAddOnLoaded`),
  and on `ADDON_LOADED` for it, as `AHSearchShortcuts.lua` does.
- Needs, checked before anything is created or hooked: `CreateFrame`; `AuctionHouseFrame` (via
  `_G[AH_FRAME_NAME]`) with `IsVisible`, `HookScript`, `IsListingAuctions`, `SetPostItem`;
  `CommoditiesSellFrame` and `ItemSellFrame` each with `GetItem`, `IsShown`, `HookScript`, and a
  `PriceInput.MoneyInputFrame.GoldBox` table; `BuyDialog` with `IsVisible`. Anything missing:
  `GetStatus()` "skipped", nothing created or hooked, no error. `WoWTokenSellFrame` is optional.
  `C_Cursor`, `ClearCursor` and `C_AuctionHouse` are read at call time (missing: nothing happens).

### `SettingsChanged()`
Safe before setup and in combat. Marks dirty (so `onSell` is re-read) and places nothing. Turning the
setting off stops placement at once because it's read at every transition.

### Static checks (T1)
- `tests/static_spec.lua`'s smart-navigation check: turn the single `SMART_NAV_TARGET_FILE` /
  `SMART_NAV_TARGET_CALLS` into a per-file table: `AHSearchShortcuts.lua` keeps its three lines,
  `AHSellPlace.lua` gets exactly `:SetTargetButtonForFrame(ah, panel.PriceInput.MoneyInputFrame.GoldBox)`
  and `:SetTargetButtonForFrame(ah, nil)`, each exactly once in that file's code, alone on its line.
  A line allowed in one file stays banned in the other (e.g. the gold box line in
  `AHSearchShortcuts.lua`, the search box line in `AHSellPlace.lua`), and in every other file.
- The Auction House API check, in **both** places it lives (`tests/static_spec.lua`'s `AH_API_FILE` /
  `AH_API_READS` and `AuctionHouseUse`, and `tests/ah_buy_confirm_spec.lua`'s AC8 `API_FILE` /
  `ALLOWED_READS`): allowed reads become per file. `AHQuantityPicker.lua` keeps its four;
  `AHSellPlace.lua` may name only `C_AuctionHouse.IsSellItemValid`. The Post button exception stays
  `AHQuantityPicker.lua` only. Also assert `AHSellPlace.lua` names `IsSellItemValid` exactly once, as
  `C_AuctionHouse.IsSellItemValid(loc)` (one argument).
- New bans in every file, comments included, whole identifiers: `SwitchItemWithCursor`,
  `OnOverlayClick`. `SetPostItem` may appear (code or comment) only in `AHSellPlace.lua`. Test each
  catches a use and that longer names don't trip it. The existing `PostItem`, `:Click(`, `OpenMenu`,
  `SetMenuOpen`, `SetDisplayMode` and binding bans stay and cover the rest of AC6.
- `AHSellPlace.lua` names no binding function: `SetOverrideBinding`, `ClearOverrideBindings`,
  `SetBinding` (substring checks on that file).
- `GLOBAL_LINES`: add `["AHSellPlace.lua"] = { "  local ah = _G[AH_FRAME_NAME]" }` (or whatever exact
  line(s) the file uses).
- `.luacheckrc`: add `C_Cursor` (with a comment: `GetCursorItem`, `GameCursorDocumentation.lua`; only
  in `AHSellPlace.lua`); update the `C_AuctionHouse` and `SmartNavigation` comments to list the new
  file and its uses.

### Tests
- Stubs are written from the Blizzard export (paths and line numbers in comments), never copied.
- `tests/wow_stubs.lua` is at Lua's 200-local limit: nest new helpers (inside the existing sell-frames
  `do` block or a new one) instead of adding file-level locals.
- Existing suites must stay green: prefer opt-in additions (a new helper, or fields only the new tests
  set) over changing what `MakeAuctionHouse`/`MakeSellFrames` build by default.
- `.claude/scripts/check.sh` must exit 0 with 0 pending after each task.

## Acceptance criteria map
Each task adds unit tests for its part. The addon-tester puts the in-game parts in the test plan.

| AC | Tasks |
|---|---|
| AC1 | T1 |
| AC2 | T1 |
| AC3 | T1 |
| AC4 | T1 |
| AC5 | T1 (saved default on, off stops placement, `SettingsChanged`); T2 (the checkbox in the AH group, saved in `SofaboundDB`) |
| AC6 | T1 |
| AC7 | In-game test plan only (T1's feature) |
| AC8 | In-game test plan only (T1's feature) |
| AC9 | In-game test plan (T1's checks; the "setting off" case needs T2) |
| AC10 | T2 |

## Gaps
None. P1 is partly passed with the rest (posting and buying afterwards) accepted as a risk by the user
on 2026-12-07; AC7 and AC9 check it in the final test. P2 and P3 passed. The rest uses confirmed cases:
`TabSwitch.IsControllerFocused("AuctionHouse")` and the `Gamepad.RefreshFrameFocus` callback (spec
028), `HookScript("OnShow"/"OnHide")` post-hooks on the AH and its sell panels (specs 020, 027), and a
`RegisterAddOnSetting` checkbox on our Options page (specs 005, 020, 028).

Noted for the test plan, not gaps:
- The probe called `SetPostItem`, `ClearCursor` and `SetTargetButtonForFrame` from an insecure
  `OnClick`; T1 calls them from its own insecure `OnUpdate` one frame after the transition (see "When
  the check runs" for why). Both are plain addon script handlers outside Blizzard's call stack, so this
  is treated as the same case. AC7 and AC8 (with `/reload` first) confirm it; any failed-action message
  there should be reported against this.
- The D-pad move happens on the frame after RT/LB/RB, after Blizzard has already put its cursor on the
  window's close X (seen in the probe). A brief flicker from the close X to the gold box is expected.
- Spec 027's quantity picker prompt on the sell panel may appear once the item is placed; that's its
  normal behaviour.
- Opening Options > AddOns > Sofabound in combat already gives "Interface action failed" (open issue
  in CLAUDE.md). T2's new row doesn't change that; the test plan should change the setting out of
  combat.

## Questions for the user
None.
