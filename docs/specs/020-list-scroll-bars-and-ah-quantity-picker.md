# 020: List scroll bars and an Auction House quantity picker

Status: Built
Replaced by spec 034: Part B, the AH quantity picker (removed; tap X now moves to the quantity box).
Client: WoW Forever, Interface 16001
Version bump: patch (0.8.0 → 0.8.1)

## Goal
Two controller comforts:
1. **Scroll bars:** the ring editor's Add slice picker gets a scroll bar, and the **right stick
   scrolls it**, the way Blizzard's lists do (e.g. a profession's recipe list).
2. **Quantity picker:** when buying a commodity at the Auction House, **X** opens a small number
   popup that looks and behaves like Blizzard's stack-split popup, so the amount can be set
   without typing.

## User stories
- As a controller player with many items, spells or toys, I can see where I am in the Add slice
  list from its scroll bar, and flick the right stick to scroll through it quickly.
- As a mouse player, I can scroll the same list with the wheel or by dragging the scroll bar.
- As a controller player buying herbs at the AH, I press **X**, tap or hold the D-pad (or use
  LB/RB for tens) to set how many I want, press **A**, then buy as usual.
- As a player, I can turn the quantity picker off in Options → AddOns → Sofabound → QoL.

## Behavior

### Part A: Add slice picker scroll bar

**Which lists.** The ring editor's Add slice picker, on all six tabs (Items, Spells, Professions,
Mounts, Pets, Toys). The ring tab list (max 8) and the action-bar slot picker always fit, so they
are unchanged. The scroll bar and stick scrolling are built as **one reusable piece** (a module of
their own, with the scroll maths in pure, unit-testable functions), so later lists can use it.

**Blizzard reference (exported code).**
- Profession recipe list: `Blizzard_ProfessionsTemplates/Blizzard_ProfessionsRecipeList.xml`. A
  `WowScrollBoxList` with a `MinimalScrollBar` anchored to its right edge, top to bottom.
- Right-stick scrolling: `Blizzard_GamepadSmartNavigation/SmartNavigation.lua`
  (`OnGamepadRightStick`, the `OnUpdate` scroll block, `UpdateScrollSelection`,
  `SelectClosestScrollFrameButton`):
  - scroll speed = stick `y` × max speed, in pixels per second. Max speed is the CVar
    `SmartNavigationScrollSpeed` (a frame may override it). The offset moves by speed × elapsed
    time each frame and is clamped to the scroll range;
  - stick up scrolls up (towards the top of the list), stick down scrolls down;
  - after a scroll step, the selected button becomes the visible one **closest to the scroll
    frame's centre**.

**What the player sees.**
1. A scroll bar with Blizzard's **MinimalScrollBar** look sits along the right edge of the list
   rows, from the first row to the last. Its thumb shows how much is visible and where.
   - The coder first tries Blizzard's `MinimalScrollBar` template on Sofabound's own frame. If it
     can't work without a Blizzard ScrollBox, draw it with the same atlases on Sofabound textures
     (names verified in the export, each checked with `ControllerUI.HasAtlas`, plain colour
     fallback). Nothing Blizzard owns is named, hooked or written.
   - The row width shrinks just enough to fit the bar; names still truncate as today.
2. When all rows fit, the scroll bar is **hidden**.
3. **Right stick** while the editor is open in picker mode, out of combat, in controller mode:
   - scrolls the list **smoothly, pixel by pixel**, faster the further it's tilted, using the
     speed rule above (`SmartNavigationScrollSpeed`, with a sensible built-in default if the CVar
     is missing);
   - the rows are clipped at the list's top and bottom edges, so a row scrolled half out shows
     half;
   - the focused row follows: after each scroll step it becomes the **fully visible row closest
     to the list's centre** (Blizzard's rule; a row cut off at an edge is never focused);
   - the camera doesn't turn while the stick scrolls (spec 008 AC17 rule: the editor's
     `OnGamePadStick` handler returns `false` for the `"Camera"` stick while the picker is
     shown). The left stick is not used.
4. **D-pad up/down** still moves the focus one row at a time, as today. When focus moves to a row
   that is cut off or off-screen, the list scrolls just enough to show it fully (instant, as
   today).
5. **Mouse:** the mouse wheel over the list scrolls it (one row per notch), dragging the thumb
   scrolls it, and the bar's arrow buttons (if the template has them) step by one row. Mouse
   scrolling doesn't move the focus unless the focused row would be cut off, in which case the
   focus follows the centre rule.
6. Switching picker tab, reopening the picker, or a row rebuild (bag, spell or collection events)
   keeps today's rules for which row is focused, then scrolls to show it. The scroll position is
   never left past the end when the list gets shorter.
7. The outside-filter note (Toys tab, spec 015) still takes one row's height above the list, and
   the scroll bar starts below it.

### Part B: Auction House quantity picker

**Blizzard reference (exported code).**
- `Blizzard_FrameXML/Camelot/StackSplitFrame.xml` (Forever layout) and
  `Blizzard_FrameXML/Mainline/StackSplitFrame.lua` (`StackSplitMixin`):
  - 172 × 96 frame, strata `HIGH`, clamped to screen. Background `Interface\MoneyFrame\UI-MoneyFrame`
    (256 × 32, tex coords 0–0.671875 × 0–0.75). The amount is a right-justified
    `GameFontHighlight` at `RIGHT` −50, 18;
  - left/right arrow buttons (16 × 16, `Interface\MoneyFrame\Arrow-Left-Up/-Down/-Disabled` and
    the Right versions) at `CENTER` −59 / +64, 18. Left is disabled at the minimum and Right at
    the maximum;
  - **Okay** and **Cancel**, `UIPanelButtonTemplate`, 64 × 24, at `BOTTOM` −3 / +5, 32, with
    texts `OKAY` / `CANCEL`;
  - gamepad: footer **(D-pad ↔) Amount** (`FRAME_ACTION_AMOUNT`), **(A) Okay**, **(B) Cancel**.
    D-pad left/right steps by 1, A confirms, B cancels.
- Commodity buy panel: `AuctionHouseFrame.CommoditiesBuyFrame.BuyDisplay` with `QuantityInput`
  (`Blizzard_AuctionHouseUI/Shared/Blizzard_AuctionHouseCommoditiesBuyFrame.lua/.xml`). Blizzard
  caps the quantity at the supply on the AH once search results are loaded.

**Sofabound never opens, calls, hooks or writes Blizzard's `StackSplitFrame`** (it's
controller-managed by Blizzard; touching it would taint it). The picker is Sofabound's own frame
that copies the look by file and atlas name and Blizzard's global strings only, with no copied
code.

**What the player sees and does.**
1. In the AH with a controller, on a commodity's buy panel (the one with the quantity box and
   **Buy** button), Sofabound shows a footer prompt **(X) Quantity**, like spec 007's footer.
   It sits inside the buy panel, centred below its **Buy** button, using `ControllerUI`'s footer
   (moved there after the first in-game test: below the panel it was cut off by the AH border).
   Conditions (all must hold): the buy panel is visible, its item's search results are loaded,
   the AH has controller focus (spec 004 tracking), controller mode, the setting is on, out of
   combat, spec 006's Buy dialog is **not** shown, and the picker isn't already open.
   - While search results aren't loaded yet, the prompt shows **greyed** and X does nothing.
   - When there's nothing to buy (supply 0), the prompt is hidden.
2. **X** opens the picker, anchored with its `BOTTOMLEFT` to the quantity box's `TOPLEFT` (as
   Blizzard anchors the stack split to its owner), clamped to screen. It starts at the quantity
   currently in the box (at least 1, at most the maximum).
3. **Range:** minimum 1. Maximum = the total quantity available on the AH for that item
   (`C_AuctionHouse.GetCommoditySearchResultsQuantity`; the task verifies it on Forever). Gold
   is **not** considered. If the player can't afford the amount, Blizzard's Buy button stays
   disabled, as it does today.
4. **Controls while the picker is open** (override bindings, spec 004's safe pattern):
   - **D-pad ←/→**: −1 / +1. **Held**, it repeats: first repeat after 0.4 s, then every 0.1 s;
     after 1.5 s held, each repeat steps by 10 instead of 1. Releasing stops it.
   - **LB / RB**: −10 / +10 per press.
   - All steps clamp to the range, with no wrap. The arrow buttons disable at the ends, as
     Blizzard's do.
   - **A**: Okay. Applies the amount to Blizzard's quantity box and closes the picker.
   - **B**: Cancel. Closes it and leaves the box unchanged.
   - While the picker is open, the AH's bumper tab switching (spec 004) is **paused** through
     TabSwitch's existing gating (as spec 006 does), and the (X) Quantity footer is replaced by
     the picker's footer.
5. **Picker footer** (ControllerUI footer, anchored below the picker):
   **(D-pad ↔) Amount  (LB/RB) ±10  (A) Okay  (B) Cancel**. Labels use Blizzard's globals where
   they exist (`FRAME_ACTION_AMOUNT`, `OKAY`, `CANCEL`), falling back to English text. "±10" is
   Sofabound text.
6. **Mouse:** the arrow buttons step by 1, and Okay/Cancel work when clicked. The picker isn't
   opened by the mouse, and typing digits is out of scope.
7. After Okay, the player buys with Blizzard's own **Buy** button as usual, which leads to spec
   006's Buy dialog. That is unchanged.
8. The picker closes on its own (as Cancel, no change applied) when: the buy panel hides (item
   changed, back to browse, AH closed), the AH loses controller focus, the player switches to
   mouse mode, combat starts, or the setting is turned off.

**Applying the amount (feasibility risk, verified first).** Okay must set Blizzard's quantity so
that the panel's price, total and Buy button update exactly as if the player had typed it. The
task chooses the narrowest way (e.g. the quantity input's own setter followed by the same
quantity-changed notification Blizzard's input callback sends) and records why. Purchases still
happen **only** through Blizzard's Buy button and Buy dialog. Sofabound never calls
`C_AuctionHouse.StartCommoditiesPurchase`, `ConfirmCommoditiesPurchase` or the dialog's methods.
Because this writes into a Blizzard panel from addon code, it may taint the buy path. So **the
first task is an in-game spike** (user decision): set the quantity the chosen way, then buy with
the Buy button and spec 006's A. If that gives "Interface action failed", `ADDON_ACTION_BLOCKED`
or a Lua error, `/build-ticket` stops and asks the user before building Part B any further.
Part A doesn't depend on it.

## Data & SavedVariables
- Account-wide in `SofaboundDB`, merged with defaults on `ADDON_LOADED`:
  ```lua
  ahQuantityPicker = { enabled = true },
  ```
- Upgrading from 0.8.0: defaults fill it in (on). No migration, and `schemaVersion` is unchanged.
- The scroll bar has no setting and saves nothing. The scroll position isn't saved.

## Settings page
- New checkbox **"Auction House quantity picker"** in the QoL section, below "Auction House buy
  confirmation". Default on. Tooltip: while using a controller, X on a commodity's buy panel
  opens a number picker to set how many to buy.
- Variable `SOFABOUND_AHQUANTITYPICKER_ENABLED`. Spec 005's rules apply (validated registration,
  check the returned setting, callback only notifies the feature). It isn't greyed out by the
  bumper master or by the buy-confirmation checkbox.

## Events / APIs involved
- Part A: `Frame:EnableGamePadStick`, `OnGamePadStick` (confirmed, spec 008), `GetCVar` /
  `GetCVarNumberOrDefault`-style read of `SmartNavigationScrollSpeed` (verify which is available
  to addons), `SetClipsChildren`, `EnableMouseWheel` / `OnMouseWheel`, `OnUpdate`. Blizzard's
  `MinimalScrollBar` template (verify it works standalone) or its atlases.
- Part B: `AuctionHouseFrame.CommoditiesBuyFrame` (`.BuyDisplay`, `.QuantityInput`,
  `.ItemDisplay:GetItemID()`), `C_AuctionHouse.GetCommoditySearchResultsQuantity`,
  `C_AuctionHouse.HasSearchResults` / `MakeItemKey`, `COMMODITY_SEARCH_RESULTS_RECEIVED`,
  `COMMODITY_SEARCH_RESULTS_UPDATED` (verify), `SetOverrideBindingClick` /
  `ClearOverrideBindings` (PAD1, PAD2, PAD3, PADDLEFT, PADDRIGHT, PADLSHOULDER, PADRSHOULDER),
  `HookScript("OnShow"/"OnHide")` post-hooks on the buy panel, `PLAYER_REGEN_DISABLED/ENABLED`,
  `GAME_PAD_ACTIVE_CHANGED`. Global strings `OKAY`, `CANCEL`, `FRAME_ACTION_AMOUNT`.
- Every new global read goes in `.luacheckrc` deliberately. Tests stub the buy panel and the
  stick, and stubs are checked against the Blizzard export.

## Combat & taint considerations
- Both parts work **out of combat only**, like the ring editor (spec 011) and specs 004 and 006.
  When combat starts, the picker closes and its bindings clear. The editor already hides in combat.
- Insecure, unprotected frames only. Bindings only via `SetOverrideBindingClick` on a private
  Sofabound owner, separate from TabSwitch's, AHBuyConfirm's and the ring editor's (no feature
  clears another's bindings).
- Never touch Blizzard's `StackSplitFrame`, SmartNavigation, `GamepadMode` binding groups or the
  binding manager. Spec 004's rule stands.
- Part B writes into Blizzard's quantity input. That's the one known taint risk, checked by the
  first task (above).

## Addon communication
None.

## Edge cases
- Add picker with 0 rows: the empty text shows and there's no scroll bar. Exactly 8 rows (7 with
  the note): no scroll bar.
- The stick is tilted while the list doesn't scroll: nothing happens and the camera still stays
  put while the picker is shown.
- A list rebuild while scrolling mid-row: the offset clamps to the new range and the focus keeps
  its row by kind and id.
- The editor is closed while the stick is held: scrolling stops and stick input is released
  (`EnableGamePadStick(false)`).
- AH supply changes while the picker is open (results update): the maximum updates and the value
  clamps down if needed. If the supply drops to 0, the picker closes.
- Quantity box already above the new max, or 0: the picker starts at the clamped value (≥ 1).
- Max = 1: both arrows disabled. A still applies 1.
- X pressed twice: the second press does nothing (the picker is already open; X isn't bound
  while it's open).
- The Buy dialog (spec 006) opens while the picker is open (e.g. a mouse click on Buy): close the
  picker first (no change applied), and spec 006 takes A/B.
- The panel, quantity input or API is missing after a patch: Part B skips quietly, with no
  errors, and spec 004/006 behavior is unaffected.
- Non-English clients: labels come from Blizzard globals, and the "±10" text is language-neutral.

## Out of scope
- Scroll bars on other lists (the ring tab list, slot picker), and any change to Blizzard's own
  lists.
- Typing digits into the picker, opening it with the mouse, or using it anywhere except AH
  commodity buying (vendors, stack splitting, item auctions, posting).
- Capping by gold, or buying from the picker directly.
- Left-stick scrolling, a scroll-speed setting.

## Acceptance criteria
- [ ] AC1: In-game spike: setting the AH quantity the chosen way, then buying with Blizzard's Buy
  button and spec 006's A, works with no "Interface action failed", `ADDON_ACTION_BLOCKED` or Lua
  error. *(manual, first task)*
- [ ] AC2: The Add slice picker shows a MinimalScrollBar-style bar on the list's right edge when
  rows overflow, with a thumb whose size and position match the visible part. It's hidden when
  all rows fit, on every tab. *(unit + manual)*
- [ ] AC3: The right stick scrolls the list smoothly: offset change = stick y × max speed ×
  elapsed time, clamped to the range. Up scrolls up. Speed comes from `SmartNavigationScrollSpeed`,
  or the default when it's missing. *(unit on the pure maths + manual)*
- [ ] AC4: After a stick scroll step, the focused row is the fully visible row closest to the
  list's centre. Rows cut off at an edge are clipped and never focused. *(unit + manual)*
- [ ] AC5: The camera doesn't turn while the right stick scrolls in the picker, and stick input
  is released when the picker or editor closes. *(manual)*
- [ ] AC6: D-pad up/down still moves focus one row and scrolls just enough to show it fully. Tab
  switches and rebuilds keep the focused row and never leave the offset past the end.
  *(unit)*
- [ ] AC7: The mouse wheel scrolls one row per notch, and dragging the thumb scrolls. The focus
  only moves if it would be cut off. *(unit + manual)*
- [ ] AC8: The scroll piece is a reusable module with its scroll maths in pure functions, used by
  the Add picker. *(static + unit)*
- [ ] AC9: On a commodity buy panel with a controller, the footer shows (X) Quantity under all of
  Part B's conditions. It's greyed while results load, hidden with zero supply, and hidden while
  the Buy dialog is shown. *(unit + manual)*
- [ ] AC10: X opens the picker with the stack-split look (size, background, arrows, Okay/Cancel,
  font) anchored above the quantity box, starting at the box's value clamped to 1…max.
  *(unit + manual)*
- [ ] AC11: D-pad ←/→ steps ±1, held repeats (0.4 s, then 0.1 s, ±10 after 1.5 s), and LB/RB step
  ±10. All clamp to 1…max with no wrap, and the arrows disable at the ends. *(unit + manual)*
- [ ] AC12: A applies the amount: Blizzard's quantity box, price, total and Buy button update as if
  typed, and the picker closes. B closes it without changing the box. *(unit with a stub panel +
  manual)*
- [ ] AC13: While the picker is open, its footer shows Amount, ±10, Okay and Cancel, and AH bumper
  tab switching is paused. Both are restored when it closes. *(unit + manual)*
- [ ] AC14: The picker closes without applying when the buy panel hides, AH focus is lost, mouse
  mode starts, combat starts, the setting is turned off, or the Buy dialog opens. Nothing binds or
  shows in combat. *(unit + manual)*
- [ ] AC15: Sofabound never opens, calls, hooks or writes Blizzard's `StackSplitFrame`,
  SmartNavigation, `GamepadMode` groups, or calls `StartCommoditiesPurchase` /
  `ConfirmCommoditiesPurchase`. *(static)*
- [ ] AC16: The QoL checkbox "Auction House quantity picker" exists (default on, account-wide),
  turns Part B off and on immediately, and isn't greyed out by other checkboxes. *(unit + manual)*
- [ ] AC17: A missing buy panel, quantity input or API skips Part B quietly. Specs 004 and 006 keep
  working. Mouse/keyboard play is unchanged. *(unit + manual)*
- [ ] AC18: The release step bumps the TOC to 0.8.1 and adds a CHANGELOG entry. luacheck is clean,
  and busted passes with 0 pending (with the Blizzard export). *(automated)*

## Open questions
- Whether applying the quantity taints the buy path (AC1 spike decides, before Part B is built).
- Whether `MinimalScrollBar` works on a non-ScrollBox frame, and whether
  `SmartNavigationScrollSpeed` is readable by addons (the coder verifies both; fallbacks are
  defined above).

## Decisions (2026-11-29, during planning)
- The spec 006 `C_AuctionHouse` word ban is narrowed: `AHQuantityPicker.lua` alone may call
  `GetCommoditySearchResultsQuantity`, `HasSearchResults` and `MakeItemKey`. Purchase functions
  stay banned in every file.
- The AC1 spike uses a temporary `/sofabound ahqty <n>` command, removed before release.
- While the "(X) Quantity" prompt is greyed, X is bound to a no-op (swallowed), as in spec 006.
- After the first in-game test: wherever ScrollList offers right-stick scrolling, a right-stick up/down
  icon (active controller icon set) sits centred on the scroll bar thumb, like Blizzard's lists.
