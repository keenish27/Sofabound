# Tasks for 020: List scroll bars and an Auction House quantity picker
Spec: docs/specs/020-list-scroll-bars-and-ah-quantity-picker.md

Seven tasks. Order: T1 (spike, manual gate) → T2 → T3 → T4 (Part A) and T5 → T6 → T7 (Part B, only
after the user reports AC1 passed).

- T1: Buy-panel stubs, the new `AHQuantityPicker.lua` with the quantity-apply function, and a
  temporary spike command. **Stop here**: the user runs the AC1 spike in game. Sensitive: yes.
- T2: The reusable scroll piece `ScrollList.lua` (pure maths + clip frame, bar, mouse). Sensitive: no.
- T3: Use it in the Add slice picker (pixel offset, clipped rows, D-pad, mouse, rebuilds). Sensitive: no.
- T4: Right-stick scrolling in the Add slice picker, camera kept still, stick released on close.
  Sensitive: yes.
- T5: The picker frame (stack-split look), pure stepping maths, mouse arrows and Okay/Cancel.
  Sensitive: yes.
- T6: Setting and checkbox, the (X) Quantity prompt, X/A/B bindings, every auto-close path.
  Sensitive: yes.
- T7: D-pad (with hold repeat) and LB/RB stepping, bumper pause, the picker footer, supply updates,
  remove the spike command. Sensitive: yes.

**Gate after T1.** The spec makes the spike the first task and says `/build-ticket` stops and asks
the user if it fails. T1 is coded and reviewed like any task, then `/build-ticket` stops and asks the
user to run T1's in-game steps. Part A (T2 to T4) doesn't depend on T1 and may be built while
waiting, if the user agrees. T5 to T7 start only once the user reports AC1 passed. If AC1 fails, stop
and ask the user. Don't build T5 to T7, and decide with the user what happens to T1's file.

**No parallel tasks.** T1 and T2 touch different modules but both edit `Sofabound/Sofabound.toc`,
`tests/wow_stubs.lua` and `.luacheckrc`. T3/T4 share `RingEditorAddPicker.lua`, and T5 to T7 share
`AHQuantityPicker.lua`.

Release: the patch bump (0.8.0 → 0.8.1) and the CHANGELOG entry (AC18) are done by `/build-ticket`'s
release step after the last task. There is no task for them.

## Design decisions (planner; the coder re-checks against the export)

- **New files, both outside the `Ring*` prefix**:
  - `Sofabound/ScrollList.lua`, module `ns.ScrollList`. TOC: right after `ControllerUI.lua`
    (it uses `ControllerUI.HasAtlas`). It's not a Ring file, so the Ring file count in
    `tests/static_spec.lua:86` (15) stays the same, and the spec 008 AC20 ban on wheel wording in
    Ring files (`tests/static_spec.lua:101-109`) doesn't apply to it.
  - `Sofabound/AHQuantityPicker.lua`, module `ns.AHQuantityPicker`. TOC: right after
    `AHBuyConfirm.lua`.
  - Neither may sit between `RingEditorDrag.lua` and `Settings.lua`: `tests/ring_editor_spec.lua:122`
    pins those two as adjacent. `tests/ah_buy_confirm_spec.lua:307-310` and
    `tests/controller_ui_spec.lua:16-18` only check relative order, so both placements pass.
- **Wheel wording**: `RingEditorAddPicker.lua` and `RingEditor.lua` are Ring files. They must not
  contain "wheel" or "Wheel" in code or comments. That rules out `EnableMouseWheel`, `OnMouseWheel`
  and "mouse wheel" wording there. All of that lives in `ScrollList.lua`. Ring files say "mouse
  scroll".
- **Spec 017 snapshots stay unchanged** (`tests/ring_editor_split_spec.lua`): no new `ns.RingEditor`
  keys, no new named frames, no new `^Sofabound` globals from the editor files. Scroll frames are
  unnamed. Editor wiring goes through `ns.RingEditorInternal` (as specs 017 and 018 did). Keep new
  top-level locals in `RingEditor.lua` at zero if possible. The chunk guard
  (`tests/static_spec.lua:437`, 20 spare) must pass. Record the headroom.
- **Existing text bans that apply to the new files** (static tests over every TOC file):
  - `tests/ah_buy_confirm_spec.lua:1093` bans `C_AuctionHouse`, `ConfirmCommoditiesPurchase`,
    `StartCommoditiesPurchase`, `BuyNow(`, `Cancel(`, `SetItemID`, `SetDialogOverlayShown`,
    `:Click(` and `SetDisplayMode` in every file. So: no `function Cancel(` or `:Cancel(`. Use names
    like `OnCancelPressed` / `ClosePicker`. No `:Click(`. Picker buttons are pressed through their
    `OnClick` script by bindings, never by calling `:Click`. `C_AuctionHouse` is needed for Part B
    (spec Range rule): see Question 1. Planned: T6 narrows that test so that only
    `AHQuantityPicker.lua` may name `C_AuctionHouse`, and only for
    `GetCommoditySearchResultsQuantity`, `HasSearchResults` and `MakeItemKey`. Every other banned
    word stays banned in every file, including the new one.
  - `tests/ah_buy_confirm_spec.lua:288` asserts `wow.auctionHouseAPIReads` is empty in the AH buy
    confirmation tests. Every TOC file loads there, so `AHQuantityPicker.lua` must not read any
    `C_AuctionHouse` key unless the commodity buy panel resolved. The spec 006 fake AH has no buy
    panel, so the module skips before touching the API. That assertion stays unchanged.
  - `GamepadMode` is banned in Ring files and everywhere except TabSwitch.lua
    (`tests/static_spec.lua:260`). Don't write it, not even in comments.
- **AC15 static checks can't be plain word bans.** `ControllerUI.lua` already uses
  `SmartNavigationIgnoredTemplate`, and the CVar is literally `SmartNavigationScrollSpeed`. Headers
  also cite Blizzard file paths such as `StackSplitFrame.xml`. The new static test bans
  identifier uses: the `StackSplitFrame` global as a value (`StackSplitFrame` followed by `.`, `:`,
  `[`, `)` or `,`, or standing alone), `OpenStackSplitFrame`, Blizzard's smart-navigation global
  object (the coder finds its global name in `Blizzard_GamepadSmartNavigation`), `GamepadMode`, and
  `StartCommoditiesPurchase` / `ConfirmCommoditiesPurchase`. It allows the CVar string,
  `SmartNavigationIgnoredTemplate`, and file paths in comments ending `.xml` or `.lua`.
- **Quantity apply (T1 picks one and records why).** From the export
  (`Blizzard_AuctionHouseUI/Shared/Blizzard_AuctionHouseCommoditiesBuyFrame.lua:29-33, 49-52, 103-126`,
  `Blizzard_AuctionHouseSellFrame.lua:60-72`, `Blizzard_AuctionHouseSharedTemplates.lua:597-613`):
  typing runs `InputBox:OnTextChanged(userInput=true)`, which calls the box's `inputChangedCallback`.
  The buy display set that callback to `TriggerEvent(CommoditiesQuantitySelectionChanged, quantity)`
  on the AH frame. That event reaches both `BuyDisplay:SetQuantitySelected` (price, total, Buy button)
  and the commodities list.
  - Candidate A (narrowest "as if typed"): `QuantityInput:SetQuantity(n)`, then call the box's own
    `InputBox:GetInputChangedCallback()` result. That is the exact call the typed path makes.
  - Candidate B: `BuyDisplay:SetQuantitySelected(n)`. It updates the display only, not the list, so
    it isn't "exactly as typed".
  - Nothing is assigned on Blizzard frames. `TriggerEvent` / `RegisterCallback` on the AH frame are
    never called directly. `StartCommoditiesPurchase`, `ConfirmCommoditiesPurchase` and the dialog's
    methods are never called.
- **Results loaded / supply**: the coder chooses between Blizzard's read-only `BuyDisplay.resultsLoaded`
  field (set on `COMMODITY_SEARCH_RESULTS_RECEIVED`, cleared `OnShow`) and
  `C_AuctionHouse.HasSearchResults(C_AuctionHouse.MakeItemKey(itemID))`, and records why. Max =
  `C_AuctionHouse.GetCommoditySearchResultsQuantity(itemID)`, read at call time under `pcall`. A
  secret or non-number result means unknown, which counts as not loaded.
- **Footer prompts with two icons.** Blizzard's stack split footer uses the key
  `GAMEPAD_DPAD_HORIZONTAL` = `"DIRPADHORIZONTAL"` (`Blizzard_SharedXML/Shared/GamepadConstants.lua:13`)
  for one combined D-pad ↔ icon. Try that key with `ControllerUI.LookupAtlas`. LB/RB has no
  combined key, and Blizzard puts a `SLASH` divider between two icons (`GAMEPAD_PROMPT_DIVIDER_SLASH`).
  T7 extends `ControllerUI.NewFooter` so that a key entry may carry an optional second icon
  (`bindingKey2`, `fallbackText2`) drawn after a "/". Existing footers (editor, buy confirmation) and
  their tests must be unaffected.
- **Bound buttons for Part B**: plain insecure Buttons, as the ring editor uses (they press no Blizzard
  button). Each is named `SofaboundAHQuantity_<Key>` because `SetOverrideBindingClick` targets by
  name. They're 1x1, transparent and mouse-disabled, registered for `AnyDown`/`AnyUp` where the hold
  repeat needs the release. They use a private owner frame, separate from TabSwitch, AHBuyConfirm
  and the ring editor. A poll re-takes the keys when another owner takes them (`GetBindingAction`),
  as AHBuyConfirm does, but yields while the ring editor is shown (`ns.RingEditor.IsShown()`), as
  `AHBuyConfirm.lua:251-255` does.

## What's there already (0.8.0)

- `RingEditorAddPicker.lua`: row-based scrolling (`pickerTop` = whole rows, `ScrollToFocus`,
  `VisibleRows()` = 8, or 7 with the note), 8 row widgets at fixed anchors, `PICKER_ROW_W` =
  `WIDTH - GRID_X - 16` (384), rows rebuilt by `RebuildPickerRows` (keeps kind+id), and
  `Internal.ResetAddPicker`. The row click maps widget `i` to `pickerTop + i`.
- `RingEditor.lua`: `OnHide` (stops the drag, unbinds, `ToBrowse`), `PLAYER_REGEN_DISABLED` → `Close()`,
  `GAME_PAD_ACTIVE_CHANGED` → `RefreshLook`, and the `FlushQueued` rebuild. The editor frame has no
  `OnGamePadStick` today.
- `Ring.lua:96`: `CONSUMED_STICKS = { Camera = true, Right = true }` and `Ring.OnGamePadStick` (the
  spec 008 AC17 rule: return false for those sticks).
- `AHBuyConfirm.lua`: the pattern for Resolve/SetUp under `pcall`, `status`, combat flags,
  `TabSwitch.SetPaused("AuctionHouse", source, bool)`, `TabSwitch.IsControllerFocused("AuctionHouse")`,
  the focus `EventRegistry` callback, `INPUT_DEVICE_INTERFACE_TRANSITION`, footer via
  `ControllerUI.NewFooter`, and the poll that re-takes keys.
- `Settings.lua`: `RegisterBoolean`, buy-confirmation checkbox, then rings checkbox. A module missing
  means its checkbox is left out.
- Stubs: `wow.MakeAuctionHouse()` (tabs, `SetDisplayMode`, `BuyDialog`, and a `C_AuctionHouse` that
  records reads). There's no commodity buy panel stub. `Frame:EnableGamePadStick` exists. There's
  no `SetClipsChildren`, `EnableMouseWheel`, `GetCVar` / `GetCVarNumberOrDefault` stub (check first).
- `.luacheckrc` has `OKAY` and `CANCEL`, but not `C_AuctionHouse`, `AuctionHouseFrame` (read through
  `_G` today), `FRAME_ACTION_AMOUNT` or `GetCVarNumberOrDefault`.

## T1: Add buy-panel stubs and the quantity-apply function, then run the in-game spike
- Depends on: none
- Files: Sofabound/AHQuantityPicker.lua (new), Sofabound/Sofabound.toc (edit: after `AHBuyConfirm.lua`),
  tests/wow_stubs.lua (edit), tests/stubs_spec.lua (edit), tests/ah_quantity_picker_spec.lua (new),
  .luacheckrc (edit, only for globals actually read)
- Do:
  1. **Stub** (cite the export file and line in comments; check every name): an opt-in
     `wow.MakeCommoditiesBuyFrame(ah)` that adds `ah.CommoditiesBuyFrame` with:
     - `.BuyDisplay`, with `.ItemDisplay:GetItemID()`, `.QuantityInput` (`GetQuantity`,
       `SetQuantity` → `InputBox:SetNumber`), `.InputBox` (`GetNumber`, `SetNumber`,
       `GetInputChangedCallback`, and `OnTextChanged` that only calls the callback for user input),
       `.BuyButton`, `.UnitPrice`, `.TotalPrice`, `resultsLoaded`, `SetQuantitySelected`, and the
       `CommoditiesQuantitySelectionChanged` round trip;
     - a test helper to "type" a number (fires `OnTextChanged(true)`);
     - helpers to set results loaded and supply, and to fire `COMMODITY_SEARCH_RESULTS_RECEIVED` /
       `_UPDATED`.

     `MakeAuctionHouse()` itself stays as it is, so the spec 006 tests and `auctionHouseAPIReads`
     are untouched. Any `C_AuctionHouse` functions the panel needs go through the existing recording
     table (`GetCommoditySearchResultsQuantity`, `HasSearchResults`, `MakeItemKey` return set values).
  2. **`AHQuantityPicker.lua`** (starts `local _, ns = ...`): header with the spec 020 Part B rules
     (never `StackSplitFrame`, no purchase calls, one known write into Blizzard's quantity input,
     out of combat only, private binding owner). For now:
     - `ns.DB_DEFAULTS.ahQuantityPicker = { enabled = true }` and `IsEnabled()` (read at call time,
       as in AHBuyConfirm).
     - `Resolve()`: the buy display, quantity input, input box and its callback getter, all type-checked.
       If anything is missing, return nil quietly (AC17).
     - `ApplyQuantity(n)`: the chosen way (see Design decisions). Out of combat only. Returns false
       when unresolved. Never raises (pcall).
     - **Temporary spike command**: `/sofabound ahqty <n>` (via `ns.RegisterSlashCommand`). Out of
       combat, buy panel visible, `n` a positive integer → `ApplyQuantity(n)`. Anything else prints a
       one-line reason. The header and help text mark it "temporary, spec 020 spike, removed in T7".
       If a test pins the full help list, update it and note it in the Record (Question 2).
  3. Record in the header and the Record which candidate was chosen and why.
- Acceptance:
  - AC12 (apply part, unit): with the stub panel, `ApplyQuantity(7)` leaves the box at 7, and the
    display's quantity, price and total update as if 7 had been typed (same stub state as the
    "type" helper). Missing panel, input or callback → false, no error (AC17 part).
  - AC1 (manual, **gate**): after review, `/build-ticket` stops and asks the user to:
    1. Install the addon.
    2. At the AH with a controller, open a cheap commodity's buy panel and wait for its results to
       load.
    3. Run `/sofabound ahqty 3`. The quantity box shows 3, and unit price, total and the list
       selection update.
    4. Press Blizzard's **Buy** (mouse click, and in a second run the gamepad), then confirm with
       spec 006's **A**. The purchase completes.
    5. Repeat once with a typed quantity afterwards, then press Escape and close the AH.

    It passes only with no "Interface action failed", no `ADDON_ACTION_BLOCKED` and no Lua error
    (`/console scriptErrors 1`). Record the result in the Record. On failure, stop and ask the user
    before T5.
  - AC18 (part): luacheck clean; busted with the export, 0 failures, 0 pending; existing assertions
    unchanged (except a help-list pin, if any, see Question 2).
- Tests: tests/stubs_spec.lua (the buy-panel stub against the export behaviour: typed vs set
  quantity, callback only on user input, resultsLoaded on the event); tests/ah_quantity_picker_spec.lua
  (defaults merged, IsEnabled, Resolve missing pieces, ApplyQuantity paths, spike command refusals in
  combat / no panel / bad number, no `C_AuctionHouse` read when no panel).
- Sensitive: yes (writes into Blizzard's AH quantity input from addon code; the buy path's taint risk)
- Status: done
- Record:
  - Completed: 2026-11-29
  - Files: Sofabound/AHQuantityPicker.lua (new), tests/ah_quantity_picker_spec.lua (new),
    Sofabound/Sofabound.toc (edit), tests/wow_stubs.lua (edit), tests/stubs_spec.lua (edit),
    tests/release_docs_spec.lua (edit: README-commands test skips the temporary `ahqty`; T7 removes
    the exception), tests/tab_switch_spec.lua (edit: full-DB pin gains `ahQuantityPicker = { enabled = true }`)
  - Chosen apply path: Candidate A, `QuantityInput:SetQuantity(n)` then the box's
    `GetInputChangedCallback()` (the exact typed path; reaches BuyDisplay and the commodities list).
  - Review rounds: 1 (code APPROVE, no changes needed)
  - Coder model: opus (sensitive)
  - Security: PASS (no findings fixed; medium = buy-path taint, decided by the AC1 spike)
  - Tests: added ah_quantity_picker_spec.lua and a commodity buy panel block in stubs_spec.lua,
    luacheck clean, busted 1994 passing, 0 pending
  - Open nits: combat message "Not in combat: try again after combat." reads oddly
    (AHQuantityPicker.lua:155 and its test); stub returns 0 for no results, real client value
    unconfirmed (T6 treats nil/secret/non-number as unknown); T7 should add a static test that
    `ahqty` is gone.
  - In game: AC1 PASSED (user, 2026-11-29): `/sofabound ahqty 3` set the quantity, and Blizzard's Buy
    (mouse and gamepad) plus spec 006's A completed the purchase with no taint or Lua errors.
    Part B (T5–T7) is unblocked.

## T2: Build the reusable scroll piece (ScrollList.lua)
- Depends on: none (after T1 only because both edit the TOC, stubs and `.luacheckrc`)
- Files: Sofabound/ScrollList.lua (new), Sofabound/Sofabound.toc (edit: after `ControllerUI.lua`),
  tests/scroll_list_spec.lua (new), tests/wow_stubs.lua (edit), tests/stubs_spec.lua (edit),
  .luacheckrc (edit, only if a new global is read)
- Do:
  1. **Pure functions** (no WoW API; all numbers in pixels):
     - `MaxOffset(contentH, viewH)`;
     - `Clamp(offset, maxOffset)`;
     - `Thumb(offset, contentH, viewH, trackH, minThumb)` → thumb size and position (the visible
       share and position);
     - `StickStep(offset, y, maxSpeed, elapsed, maxOffset)` = `Clamp(offset - y * maxSpeed * elapsed)`.
       Blizzard's rule is `newOffset = currentOffset - scrollSpeed * delta` with
       `scrollSpeed = inY * max` (SmartNavigation.lua:495 and :1705), so stick up (y > 0) scrolls up;
     - `ScrollSpeed(cvarValue, default)` (number > 0, else default);
     - `ClosestToCentre(rowCount, rowH, offset, viewH)` → the fully visible row nearest the view's
       centre, or nil;
     - `OffsetToShow(index, rowH, offset, viewH, maxOffset)` (just enough to show it fully);
     - `StepOffset(offset, delta, rowH, maxOffset)` (one row per notch or arrow);
     - `OffsetFromThumb(thumbPos, trackH, thumbH, maxOffset)`.

     Lua 5.1 only.
  2. **Widget** `ScrollList.New(parent, opts)` (unnamed, insecure frames, created on demand, never at
     load):
     - a clip frame (`SetClipsChildren(true)`) that the caller puts its rows in;
     - a scroll bar on the clip frame's right edge, top to bottom.

     First try Blizzard's `MinimalScrollBar` template on Sofabound's own frame. Check in the export
     what its mixin needs: whether it works without a ScrollBox (`SetScrollPercentage`,
     `SetVisibleExtentPercentage`, its own `OnScroll` callback on its own registry instance, and
     that it registers nothing shared). If it can't work standalone, draw the bar with the same
     atlases on Sofabound textures. Verify each atlas name in the export, check it with
     `ControllerUI.HasAtlas`, and fall back to a plain colour. Template missing → the atlas path.
     Nothing Blizzard owns is named, hooked or written. Record which path was taken and why.
     - API, roughly: `SetContentHeight(h)`, `SetOffset(px)`, `GetOffset()`, `GetViewHeight()`,
       `SetRowHeight(h)`, `SetOnScroll(fn)` (called with the new offset and the source:
       "mouse" / "stick" / "code"), and `SetTopInset(px)` for the note row.
     - The bar is hidden when everything fits (`MaxOffset == 0`), and the offset always clamps.
     - Mouse: the wheel over the clip frame steps one row per notch (`EnableMouseWheel` /
       `OnMouseWheel`), dragging the thumb sets the offset via `OffsetFromThumb`, and arrow buttons
       (if any) step one row.
  3. Header: the reusable rules (insecure only, no bindings, no Blizzard ScrollBox / SmartNavigation
     frames, the reference files) and a note that stick input arrives in T4.
  4. Stubs: `SetClipsChildren`, `EnableMouseWheel` + a `wow.MouseWheel(frame, delta)` helper, and
     enough of the template (or none, if the atlas path is chosen) to test both paths. Template
     stubs are checked against the export.
- Acceptance:
  - AC8 (part): a separate module with pure scroll maths (unit-tested with no frames).
  - AC2 (part): the thumb size and position match the visible share for several content sizes, and
    the bar is hidden when everything fits (unit).
  - AC3 (maths part): `StickStep` = y × maxSpeed × elapsed, clamped both ends, up scrolls up;
    `ScrollSpeed` falls back to the default when the value is missing, zero or not a number (unit).
  - AC4 (maths part): `ClosestToCentre` never returns a partly visible row; ties are documented (unit).
  - AC7 (widget part): the wheel steps one row per notch and clamps; thumb drag sets the offset
    (unit with stubs).
  - AC18 (part): luacheck clean; busted with the export, 0 failures, 0 pending; existing assertions
    unchanged.
- Tests: tests/scroll_list_spec.lua (every pure function with edge cases: content shorter than the
  view, exactly equal, one pixel over, negative or NaN input, maxOffset 0; the widget with and
  without the template; atlas fallback to colour; bar hidden/shown; wheel; drag); tests/stubs_spec.lua
  (new stubs).
- Sensitive: no (a self-contained, insecure widget on Sofabound's own frames; no bindings, no
  Blizzard frames hooked or written)
- Status: done
- Record:
  - Completed: 2026-11-29
  - Files: Sofabound/ScrollList.lua (new), tests/scroll_list_spec.lua (new), Sofabound/Sofabound.toc (edit),
    tests/wow_stubs.lua (edit), tests/stubs_spec.lua (edit)
  - Bar path: Sofabound textures with MinimalScrollBar's atlas names (not the template, which needs
    ScrollBox/CallbackRegistry mixins); plain-colour fallback if any atlas is missing.
  - Review rounds: 1 (code APPROVE, no changes needed)
  - Coder model: sonnet
  - Security: n/a (Sensitive: no)
  - Tests: added scroll_list_spec.lua (62 tests) and stub tests, luacheck clean, busted 2063 passing, 0 pending
  - Open nits: test name at tests/scroll_list_spec.lua:232 overstates what it checks; `New` takes
    opts.rowHeight unchecked (ScrollList.lua:388, SetRowHeight does check); thumb middle stretches
    instead of Blizzard's tex-coord crop (ScrollList.lua:198-205, fix only if it looks off in game).
  - Carry to T4: comments at ScrollList.lua:8 and :84 use the bare word `SmartNavigation`; reword them
    so T4's AC15 identifier check doesn't flag them.
  - Unverified: atlases exist on Forever and look right; wheel reaches the clip over row frames;
    thumb drag at non-1 UI scale.

## T3: Add the scroll bar to the Add slice picker
- Depends on: T2
- Files: Sofabound/RingEditorAddPicker.lua (edit), Sofabound/RingEditor.lua (edit, only if a call-out
  is needed; no new top-level locals preferred), tests/ring_editor_scroll_spec.lua (new),
  tests/ring_editor_spec.lua (edit, only where an assertion must change, see Do 5)
- Do:
  1. Replace the whole-row `pickerTop` with a pixel offset held by a `ScrollList` on the picker
     (created in `NewPicker`, on the editor's first open). Rows are children of the clip frame,
     placed at `-(i-1)*PICKER_ROW_H + offset` against the list top. Use `PICKER_ROWS + 1` row widgets
     so a partly scrolled list shows half rows. A widget whose row is entirely outside the view is
     hidden, so at a row-aligned offset exactly 8 rows show, as today.
  2. Row width shrinks just enough for the bar (`PICKER_ROW_W` minus the bar width and gap; the name
     width follows). Names still truncate.
  3. The note (Toys tab): the list starts one row height lower (`SetTopInset`), and the bar starts
     below the note. Exactly 8 rows (7 with the note) → no bar. 0 rows → empty text, no bar.
  4. Focus rules:
     - D-pad UP/DOWN (via `RingEditorState`, unchanged) → after the move, `OffsetToShow` (instant).
     - Mouse scroll and thumb drag → the offset changes. The focus moves only if the focused row is
       now cut off or off-screen, then to `ClosestToCentre`, and the picker redraws.
     - Tab switch, reopen and rebuild keep today's row rules (`RebuildPickerRows`), then scroll to
       show the focused row. The offset is clamped to the new range, so it's never past the end when
       the list shrinks.
     - The row click maps the clicked widget to its row index at the current offset. A partly
       visible row can be clicked (mouse).
     - `Internal.ResetAddPicker` resets the offset to 0.
  5. Keep existing picker assertions in `tests/ring_editor_spec.lua` passing unchanged where possible
     (e.g. :941 "UP/DOWN … scroll to keep it visible" still holds with row-aligned offsets). If one
     must change (row width, widget count), list each changed line and why in the Record.
  6. No "wheel" wording in this Ring file (Design decisions). Update the file header: scroll bar,
     pixel offset and clipping, a pointer to `ScrollList.lua`.
- Acceptance:
  - AC2: on each of the six tabs, more rows than fit → bar shown on the rows' right edge, from the
    first row to the last (below the note on Toys), with thumb size and position from the offset;
    rows that fit, or 0 rows → bar hidden (unit).
  - AC6: D-pad moves the focus one row and scrolls just enough to show it fully; tab switch, reopen
    and rebuild keep the focused row by kind and id; after a rebuild that shortens the list mid-row,
    the offset is clamped and never past the end (unit).
  - AC7 (focus part): wheel and drag leave the focus alone while it stays fully visible; when it
    would be cut off, it moves to the fully visible row nearest the centre (unit).
  - AC8 (use part): the Add picker uses `ns.ScrollList`; `RingEditorAddPicker.lua` has no scroll
    maths of its own (static check: no clamp or thumb arithmetic duplicated; the coder states what
    the check looks for).
  - AC18 (part): spec 017 snapshots unchanged; the AC20 wheel ban and the chunk guard pass; luacheck
    clean; busted with the export, 0 failures, 0 pending.
- Tests: tests/ring_editor_scroll_spec.lua (bar per tab, note offset, 0/7/8/9/40 rows, D-pad scroll
  to show, wheel/drag focus rule, rebuild mid-scroll, tab switch, row click at a half offset, picker
  closed and reopened at offset 0, a disabled row focused by the centre rule behaves as today).
- Sensitive: no (insecure drawing and mouse scripts on Sofabound's own picker; no bindings, no
  Blizzard frames)
- Status: done
- Record:
  - Completed: 2026-11-29
  - Files: Sofabound/RingEditorAddPicker.lua (edit), tests/ring_editor_scroll_spec.lua (new)
  - Review rounds: 2 (round 1: missing tests for a disabled row reached by the centre rule and for
    a rebuild from a part-row offset, plus test-name nits; round 2: APPROVE)
  - Coder model: sonnet
  - Security: n/a (Sensitive: no)
  - Tests: added ring_editor_scroll_spec.lua (34 tests), no existing assertion changed, luacheck clean,
    busted 2097 passing, 0 pending
  - Open nits: no picker-level thumb size/position check (T2 unit-tests the maths)
  - Carry to tester: a partly scrolled-out row's widget sticks up into the tab/note area (rows at
    F+3, above the tabs). Manual step: drag the thumb to a part-row offset, click the bottom edge of
    each tab and the note, confirm nothing is added. If it fails, hide or disable mouse on widgets
    whose row starts above the view.
  - Unverified: clipping of half rows, bar look beside rows and below the Toys note, mouse wheel over
    rows, thumb drag at non-1 UI scale.

## T4: Scroll the Add slice picker with the right stick
- Depends on: T3
- Files: Sofabound/ScrollList.lua (edit: the reusable stick driver), Sofabound/RingEditorAddPicker.lua
  (edit), Sofabound/RingEditor.lua (edit: call-outs in `OnHide` / the picker's close and
  `GAME_PAD_ACTIVE_CHANGED` if needed; no new top-level locals preferred), tests/ring_editor_scroll_spec.lua
  (edit), tests/scroll_list_spec.lua (edit), tests/static_spec.lua (edit: AC15 Part A check),
  .luacheckrc (edit: the CVar reader)
- Do:
  1. **Stick driver in ScrollList** (reusable): `list:AttachStick(stickFrame, opts)` /
     `list:DetachStick()`. While attached:
     - `stickFrame:EnableGamePadStick(true)`;
     - an `OnGamePadStick` handler that stores the right stick's y and returns `false` for the
       camera stick (and the raw right stick), following `Ring.CONSUMED_STICKS` / spec 008 AC17. The
       left stick isn't used or swallowed: mirror `Ring.OnGamePadStick`'s return for other sticks.
       Check the stick names and the y argument against the export (`InputAxisBinding.lua`) and
       `Ring.lua:92-96`;
     - an `OnUpdate` that, while y ≠ 0 and the list can scroll, applies `StickStep` with the speed
       from `SmartNavigationScrollSpeed`, then calls the `onScroll` callback with source "stick".

     The speed is read through `GetCVarNumberOrDefault` if addons can read it (check the export:
     `SmartNavigation.lua:155` uses it), else `GetCVar` + `tonumber`, else a built-in default. The
     coder picks the default and records the value and why. Detach: `EnableGamePadStick(false)`,
     handler and `OnUpdate` cleared, y reset.
  2. **Picker wiring**: attach on the editor frame (`Internal.Frame()`) only while the editor is
     shown, in picker mode, out of combat and in the gamepad style (`ControllerUI.IsGamepadStyle()`).
     Detach when any of these stops: the picker closes (every path: A add, B, Back button, Escape,
     `Sync` → `ToBrowse`), editor `OnHide` (this covers combat via `PLAYER_REGEN_DISABLED` and
     loading screens), or a switch to mouse mode (`GAME_PAD_ACTIVE_CHANGED`). After a stick step,
     focus = `ClosestToCentre`, then redraw. If the list can't scroll, the stick does nothing but the
     camera stick is still swallowed while the picker is shown.
  3. **Static check (AC15, Part A)** in tests/static_spec.lua: no TOC file uses Blizzard's
     smart-navigation global object or `StackSplitFrame` as an identifier (see Design decisions; the
     CVar string and `SmartNavigationIgnoredTemplate` are allowed). T6 extends the same test for
     Part B.
  4. Header updates in ScrollList.lua and RingEditorAddPicker.lua (no wheel wording in the latter).
- Acceptance:
  - AC3: with stub stick input y = 0.5, speed 800 and elapsed 0.1 → the offset moves 40 px down
    (the sign follows Blizzard: up = towards the top), clamped at both ends; with the CVar missing →
    the default speed (unit).
  - AC4: after each stick step the focus is the fully visible row nearest the centre, never a
    clipped row (unit).
  - AC5 (unit part): `EnableGamePadStick(true)` only while the picker is shown out of combat in
    gamepad style; the handler returns false for the camera stick; `EnableGamePadStick(false)` and no
    `OnUpdate` after every close path, combat, editor hide and mouse mode. (Manual part for the test
    plan: tilt the right stick in the picker; the list scrolls smoothly, the camera doesn't turn, and
    the camera works again after closing.)
  - AC15 (Part A): the static check passes.
  - AC18 (part): spec 017 snapshots, the AC20 wheel ban and the chunk guard pass; luacheck clean;
    busted with the export, 0 failures, 0 pending.
- Tests: tests/scroll_list_spec.lua (attach/detach, speed lookup paths, the handler's return per
  stick name, OnUpdate stops at the ends); tests/ring_editor_scroll_spec.lua (picker wiring,
  every close path releases the stick, combat, mouse mode, stick held while the editor closes,
  a list that doesn't scroll still keeps the camera).
- Sensitive: yes (captures gamepad stick input and suppresses the camera on the editor frame; must
  release on every close and in combat)
- Status: done
- Record:
  - Completed: 2026-11-29
  - Files: Sofabound/ScrollList.lua (edit), Sofabound/RingEditorAddPicker.lua (edit), .luacheckrc (edit:
    GetCVar, GetCVarNumberOrDefault), tests/wow_stubs.lua (edit: CVar stubs, not in the planned file
    list), tests/stubs_spec.lua (edit), tests/scroll_list_spec.lua (edit), tests/ring_editor_scroll_spec.lua
    (edit), tests/static_spec.lua (edit: AC15 Part A identifier check)
  - Review rounds: 2 (round 1: SetStickY built a new OnUpdate closure on every stick event, fixed by
    one closure per list and SetScript only on zero/nonzero changes; round 2: APPROVE)
  - Coder model: opus (sensitive)
  - Security: PASS (no findings; low: style change that doesn't fire GAME_PAD_ACTIVE_CHANGED would keep
    the camera stick held until the editor redraws or closes)
  - Tests: +55 (stick driver, speed lookup, picker wiring, release paths, AC15 check), no existing
    assertion changed, luacheck clean, busted 2152 passing, 0 pending
  - Open nits: full editor Refresh on each row crossing during a stick scroll (RingEditorAddPicker.lua:374);
    camera released at once when the picker closes with the stick tilted (rings use a short hold);
    ClosestToCentre is O(rows) per frame. Default speed 800 px/s is our pick (client default not in export).
  - Carry to T6: AC15 check flags the whole word `StackSplitFrame` even in comments; write "stack split popup".
  - Carry to tester: close the picker while holding the right stick (camera jump?); switch interface style
    with the picker open, then move the right stick; stick release stops scrolling (relies on a (0,0) event);
    scroll smoothness/hitches.
  - In-game follow-up (2026-11-29, user request): right-stick hint icon on the scroll bar thumb, like
    Blizzard's lists. Own unnamed 32x32 frame (48x48 texture) parented to our thumb, CENTER, mouse off;
    shown only with a stick attached + bar shown + atlas found; atlas from the active icon set
    (GAMEPAD_STICK_RIGHT_VERTICAL, NoShadow variant) with xbox1 flat fallback; never touches Blizzard's
    GamepadScrollBarHint. Files: Sofabound/ScrollList.lua, Sofabound/ControllerUI.lua (LookupAtlas
    optional variant), .luacheckrc, tests (wow_stubs, scroll_list, ring_editor_scroll, controller_ui,
    stubs; +30 tests). Review: code APPROVE (nits: PS icon may differ from Blizzard's fixed xbox icon;
    redundant SetFrameLevel; atlas refreshes only on attach), security PASS (low: UpdateHint could run
    after the stick release in DetachStick). busted 2329 passing, 0 pending.
  - Unverified: right stick scrolls and the camera stays still in game; SmartNavigationScrollSpeed and
    GetCVarNumberOrDefault readable on Forever; no taint from OnGamePadStick on the editor frame.

## T5: Build the quantity picker frame with mouse controls
- Depends on: T1 and the user's AC1 pass
- Files: Sofabound/AHQuantityPicker.lua (edit), tests/ah_quantity_picker_spec.lua (edit),
  .luacheckrc (edit, if `FRAME_ACTION_AMOUNT` or a font/texture global is read directly)
- Do:
  1. **Pure maths**:
     - `Clamp(value, max)` → 1…max, where max ≥ 1;
     - `Step(value, delta, max)` (no wrap);
     - `StartValue(boxValue, max)` (box 0, nil or above max → clamped, at least 1);
     - `ArrowStates(value, max)` (left disabled at 1, right at max; both at max 1);
     - the hold schedule `HoldStep(heldTime, sinceRepeat)` → how many repeats are due and the step
       size (first repeat at 0.4 s, then every 0.1 s, ±10 once held ≥ 1.5 s).

     T7 uses the hold schedule.
  2. **Frame** (Sofabound's own, created on first open; only the key buttons are named, in T6), copied
     by file/atlas name from `Blizzard_FrameXML/Camelot/StackSplitFrame.xml`:
     - 172 × 96, strata `HIGH`, clamped to screen;
     - background `Interface\MoneyFrame\UI-MoneyFrame` 256 × 32, tex coords 0–0.671875 × 0–0.75;
     - amount: right-justified `GameFontHighlight` at `RIGHT` −50, 18;
     - left/right arrow buttons 16 × 16 (`Interface\MoneyFrame\Arrow-Left-Up/-Down/-Disabled` and the
       Right versions) at `CENTER` −59 / +64, 18;
     - Okay / Cancel: `UIPanelButtonTemplate` 64 × 24 at `BOTTOM` −3 / +5, 32, texts from `OKAY` /
       `CANCEL` (fallbacks "Okay" / "Cancel"). A missing template gives a plain button (as
       `NewRedButton` falls back).

     Re-check every value in the export and note any Forever difference.
  3. `Open(max)` (anchored `BOTTOMLEFT` to the quantity box's `TOPLEFT`, value =
     `StartValue(box, max)`), `Close()` (no change), `Confirm()` (= `ApplyQuantity(value)` then
     close), and `SetMax(max)` (clamps down; T7 uses it for supply updates). All are out of combat
     only and are no-ops if unresolved.
  4. Mouse: the arrows step ±1 (disabled at the ends), Okay = `Confirm`, Cancel = close. No mouse
     way to open it. No `Cancel(` / `:Click(` text (Design decisions).
- Acceptance:
  - AC10 (look, start value): size, strata, clamp, background file and tex coords, font and anchor,
    arrow textures and anchors, Okay/Cancel template, size, anchors and labels; anchored to the box;
    start = box clamped to 1…max (box 0 → 1, box above max → max) (unit).
  - AC11 (maths and arrows): ±1 / ±10 clamp to 1…max with no wrap; arrows disabled at the ends,
    both at max 1; the hold schedule's timings (unit).
  - AC12 (mouse part): Okay applies (box, price and total update via the stub) and closes; Cancel
    closes with the box unchanged (unit).
  - AC17 (part): with no buy panel, `Open` does nothing and raises nothing (unit).
  - AC18 (part): luacheck clean; busted with the export, 0 failures, 0 pending; existing assertions
    unchanged.
- Tests: tests/ah_quantity_picker_spec.lua (pure functions as a table of cases; frame layout
  assertions; mouse arrows/Okay/Cancel; template missing; max 1; Open in combat refused).
- Sensitive: yes (Okay writes into Blizzard's AH quantity input)
- Status: done
- Record:
  - Completed: 2026-11-29
  - Files: Sofabound/AHQuantityPicker.lua (edit), tests/ah_quantity_picker_spec.lua (edit),
    tests/wow_stubs.lua (edit: SetTexCoord, SetToplevel, button state textures; not in the planned
    file list), tests/stubs_spec.lua (edit)
  - Deviations accepted by review: anchors follow the export's Camelot/StackSplitFrame.xml (arrows
    RIGHT/LEFT to CENTER −59/+64,18; Okay/Cancel RIGHT/LEFT to BOTTOM −3/+5,32); background
    SetAllPoints + tex coords; Close() works in combat; Confirm stays open if the apply fails (T6
    closes on combat/panel hide); keyboard not enabled.
  - Review rounds: 1 (code APPROVE, no changes needed)
  - Coder model: opus (sensitive)
  - Security: PASS (low: picker is anchored to Blizzard's quantity box; safe while that box is
    unprotected)
  - Tests: +36 picker tests and stub tests, no existing assertion changed, luacheck clean,
    busted 2186 passing, 0 pending
  - Open nits: HoldStep catch-up uses the call-time step for all caught-up repeats
    (AHQuantityPicker.lua:211); redundant `type(box) ~= "table"` check (AHQuantityPicker.lua:353).
  - Carry to T6: Confirm leaves the picker open when ApplyQuantity fails; T6 must close it on combat
    and when the buy panel hides.
  - Carry to tester: background art fills 172×96 correctly (if not, CENTER anchor at 256×32); picker
    sits above the quantity box; mouse clicks don't fall through; arrow pushed/disabled art.
  - Unverified: the look in game; SetToplevel and button state-texture setters on Forever.

## T6: Add the setting, the (X) Quantity prompt, X/A/B and the auto-close paths
- Depends on: T5
- Files: Sofabound/AHQuantityPicker.lua (edit), Sofabound/Settings.lua (edit), tests/ah_quantity_picker_spec.lua
  (edit), tests/settings_spec.lua (edit: the new checkbox; insert it where tests pin the full
  setting list), tests/ah_buy_confirm_spec.lua (edit: the `C_AuctionHouse` ban narrowed, see
  Question 1), tests/static_spec.lua (edit: AC15 Part B), .luacheckrc (edit: `C_AuctionHouse` and any
  other new global)
- Do:
  1. **Setup** like AHBuyConfirm: on `Blizzard_AuctionHouseUI` loaded (or already loaded at init),
     out of combat, `pcall(SetUp)`. Resolve the buy panel, quantity input, `AuctionHouseFrame.BuyDialog`
     (read only, for the "dialog shown" condition) and the binding APIs. Anything missing →
     `status = "skipped"`, quietly (AC17). Create the private binding owner, the poll frame, the
     named bound buttons (`SofaboundAHQuantity_X`, `_A`, `_B`) and the prompt footer
     (`ControllerUI.NewFooter("SofaboundAHQuantityPromptFooter", …)`, anchored below the buy panel,
     offsets tuned in game). Post-hooks only: `HookScript("OnShow"/"OnHide")` on the buy panel (and on
     the Buy dialog, to close the picker when it opens). Events: `COMMODITY_SEARCH_RESULTS_RECEIVED`,
     `COMMODITY_SEARCH_RESULTS_UPDATED` (unverified → `pcall` register), `PLAYER_REGEN_DISABLED/ENABLED`,
     `GAME_PAD_ACTIVE_CHANGED`, `INPUT_DEVICE_INTERFACE_TRANSITION` (pcall) and the focus callback (as
     AHBuyConfirm).
  2. **Pure** `PromptState(s)` → `"hidden"`, `"grey"` or `"ready"` from: panel visible, setting on,
     gamepad focus (`TabSwitch.IsControllerFocused("AuctionHouse")`), out of combat, dialog not shown,
     picker closed, results loaded, supply. Not loaded → grey. Loaded with supply 0 → hidden. Any
     other failed condition → hidden.
  3. **One Evaluate** (the only function that binds), out of combat:
     - ready or grey → footer "(X) Quantity" (enabled or grey; label from a Blizzard global if one
       exists, e.g. `QUANTITY`, else "Quantity"; the coder checks), PAD3 bound to `_X`. X opens only
       when ready (Question 3);
     - picker open → prompt footer hidden, PAD1 → `_A` (Confirm), PAD2 → `_B` (close), PAD3 not bound;
     - otherwise → unbound, footer hidden.

     The poll re-takes keys when lost and yields while the ring editor is shown.
  4. **Auto-close (as Cancel, no change applied)**: buy panel hides (item change, back to browse, AH
     closed; use `IsVisible`), AH loses controller focus, mouse mode, `PLAYER_REGEN_DISABLED`
     (unbind before lockdown, as AHBuyConfirm), setting turned off, Buy dialog shown (close first, so
     spec 006 gets A/B; its own poll re-takes PAD1/PAD2). In combat nothing binds or shows;
     `PLAYER_REGEN_ENABLED` re-evaluates.
  5. **Settings**: checkbox "Auction House quantity picker" right after "Auction House buy
     confirmation". Variable `SOFABOUND_AHQUANTITYPICKER_ENABLED`, bound to `SofaboundDB.ahQuantityPicker`
     (key `enabled`), default on. Tooltip: "While using a controller, X on a commodity's buy panel
     opens a number picker to set how many to buy." No parent initializer. The callback only calls
     `ns.AHQuantityPicker.SettingsChanged()`. Module missing → checkbox left out, page still
     registers. Update the Settings.lua header.
  6. **Static**: narrow `tests/ah_buy_confirm_spec.lua:1093` as planned (Question 1). Extend the
     tests/static_spec.lua AC15 check to the purchase functions in every file (still banned
     everywhere) and to `C_AuctionHouse` keys other than the three allowed in `AHQuantityPicker.lua`.
     `StackSplitFrame` / smart navigation / `GamepadMode` stay as in T4.
- Acceptance:
  - AC9: footer shows "(X) Quantity" (enabled) when every condition holds; grey while results load
    (X does nothing); hidden with supply 0, while the Buy dialog is shown, with the setting off,
    without focus, in mouse mode, in combat and while the picker is open (unit).
  - AC10 (open part): X opens the picker anchored to the box with the clamped start value; a second
    X does nothing (PAD3 not bound while open) (unit).
  - AC12 (controller part): A applies and closes; B closes, box unchanged (unit).
  - AC14: the picker closes without applying when the panel hides, the AH closes, focus is lost,
    mouse mode starts, combat starts, the setting is turned off or the Buy dialog opens; nothing
    binds or shows in combat; afterwards spec 006's A/B work (unit).
  - AC15 (Part B): static checks pass (no `StartCommoditiesPurchase` / `ConfirmCommoditiesPurchase` /
    `StackSplitFrame` / smart-navigation object / `GamepadMode`; `C_AuctionHouse` only in
    `AHQuantityPicker.lua` with the three allowed keys).
  - AC16: checkbox registered after the buy confirmation one, default on, account-wide, toggles
    Part B at once (open picker closes, prompt hides), not greyed by the bumper master or the buy
    confirmation checkbox (unit; manual part in the test plan).
  - AC17: missing buy panel, quantity input, `C_AuctionHouse` functions or binding APIs → skipped
    quietly; specs 004 and 006 tests unchanged and passing; `wow.auctionHouseAPIReads` still empty
    in the spec 006 suite (unit).
  - AC18 (part): luacheck clean; busted with the export, 0 failures, 0 pending.
- Tests: tests/ah_quantity_picker_spec.lua (`PromptState` table; footer states; binding owner
  separate from TabSwitch/AHBuyConfirm/editor owners, none clears another's; poll re-take and editor
  yield; each auto-close path; combat start in lockdown; setting toggle; missing pieces);
  tests/settings_spec.lua (checkbox order, variable, default, callback, not parented, module absent).
- Sensitive: yes (override bindings, post-hooks on Blizzard AH frames, combat lockdown, the write
  into the quantity input)
- Status: done
- Record:
  - Completed: 2026-11-29
  - Files: Sofabound/AHQuantityPicker.lua (edit), Sofabound/Settings.lua (edit), .luacheckrc (edit:
    C_AuctionHouse), tests/ah_quantity_picker_spec.lua (edit), tests/settings_spec.lua (edit),
    tests/ah_buy_confirm_spec.lua (edit: spec 006 ban narrowed per Answer 1), tests/static_spec.lua
    (edit: AC15 Part B check), tests/wow_stubs.lua (edit: reset AUCTION_HOUSE_QUANTITY_LABEL; not in the
    planned file list)
  - Deviations accepted by review: ring-editor yield also on event-driven evaluates; keys act on
    release only if they got the press; missing C_AuctionHouse reads skip setup (AC17); prompt label
    from AUCTION_HOUSE_QUANTITY_LABEL with "Quantity" fallback; supply-0 close left to T7.
  - Existing assertions changed: three T5 combat tests now use wow.inCombat (PLAYER_REGEN_DISABLED
    now closes the picker by design); settings_spec counts/indices shift by one for the new checkbox;
    ah_buy_confirm_spec C_AuctionHouse ban narrowed (purchase functions still banned everywhere).
  - Review rounds: 1 (code APPROVE, no changes needed)
  - Coder model: opus (sensitive)
  - Security: PASS (low: the ban test only matches text; the temporary /sofa ahqty is still present
    until T7)
  - Tests: ~48 new picker tests, 7 settings tests, AC15 Part B check with self-tests, luacheck clean,
    busted 2243 passing, 0 pending
  - Open nits: the "(X) Quantity" prompt still shows while the ring editor holds X
    (AHQuantityPicker.lua:662-663; hide it when EditorShown()).
  - Carry to tester: AUCTION_HOUSE_QUANTITY_LABEL text (trailing colon?); prompt footer position under
    the buy panel (0,0 offsets); release-only keys feel; greyed X swallows Blizzard's X; prompt may stay
    grey up to 0.2 s after results load; picker B vs a spec 008 ring's B if a ring opens over the AH;
    Buy dialog opening over an open picker hands A/B back to spec 006.
  - In-game fix (2026-11-29, after the first test): the prompt footer was cut off below the buy panel
    by the AH border. Now anchored TOP to BuyDisplay.BuyButton BOTTOM (0,-16), fallback BOTTOM of
    BuyDisplay (0,+16), frame level raised above BuyDisplay/BuyButton (read-only, pcall). Files:
    Sofabound/AHQuantityPicker.lua, tests/wow_stubs.lua, tests/ah_quantity_picker_spec.lua (+5 tests),
    spec wording. Review: code APPROVE (nits: one test name, BuyButtonOf could check more methods),
    security PASS. busted 2299 passing, 0 pending.
  - Unverified: HasSearchResults / GetCommoditySearchResultsQuantity behaviour on Forever and the
    no-results value; COMMODITY_SEARCH_RESULTS_UPDATED firing; no taint from HookScript on
    CommoditiesBuyFrame/BuyDialog or the footer child.

## T7: Add amount stepping, the bumper pause and the picker footer, and remove the spike command
- Depends on: T6
- Files: Sofabound/AHQuantityPicker.lua (edit), Sofabound/ControllerUI.lua (edit: optional second icon
  per footer prompt), tests/ah_quantity_picker_spec.lua (edit), tests/controller_ui_spec.lua (edit:
  new tests only), tests/wow_stubs.lua (edit, only if key down/up press helpers are missing)
- Do:
  1. **While the picker is open** (added to T6's Evaluate):
     - PADDLEFT/PADDRIGHT → `_Left` / `_Right` (`AnyDown`/`AnyUp`). A press steps ±1, and holding
       repeats by `HoldStep` (T5) on a private `OnUpdate`. The repeat stops on release, close,
       combat, or when the key is no longer bound to us (lost binding: stop rather than repeat
       forever; note it as unverified in game);
     - PADLSHOULDER/PADRSHOULDER → ±10 per press;
     - all steps go through `Step`, and the arrow states update.
  2. **Bumper pause**: `TabSwitch.SetPaused("AuctionHouse", "AHQuantityPicker", true)` when the picker
     opens and false when it closes (every close path, also in combat, where TabSwitch only records
     it), as AHBuyConfirm does.
  3. **Picker footer** (`ControllerUI.NewFooter("SofaboundAHQuantityFooter", picker, …)`, below the
     picker): (D-pad ↔) `FRAME_ACTION_AMOUNT` or "Amount", (LB/RB) "±10", (A) `OKAY` or "Okay",
     (B) `CANCEL` or "Cancel". Shown only while open. ControllerUI gains an optional
     `bindingKey2` / `fallbackText2` per key entry (second icon after a "/" divider, Blizzard's
     `SLASH` look if an atlas exists, else text). The D-pad prompt tries the `DIRPADHORIZONTAL` key
     first (Design decisions). Existing footers draw exactly as before.
  4. **Supply updates**: on results received/updated while open, `SetMax(new)`. The value clamps
     down if needed, and supply 0 closes the picker.
  5. **Remove the T1 spike command** and its help text (and undo any help-list pin change from T1).
     The apply function stays.
  6. Header: the full Part B rules, now final.
- Acceptance:
  - AC11: D-pad ←/→ ±1; holding repeats first at 0.4 s, then every 0.1 s, ±10 after 1.5 s, and
    release stops it; LB/RB ±10; clamp to 1…max with no wrap; arrows disabled at the ends (unit with
    simulated time via `wow.AdvanceTime`).
  - AC13: while open, the footer shows Amount, ±10, Okay and Cancel (globals or fallbacks) and the
    AH bumper switching is paused (TabSwitch's LB/RB icons and bindings gone); both restored on every
    close path (unit).
  - Edge cases: supply drops below the value → clamps; supply 0 → closes; max 1 → both arrows
    disabled and A applies 1 (unit).
  - AC14 (part): a held D-pad stops repeating on every auto-close path and in combat (unit).
  - AC17 (part): editor and buy-confirmation footers and their existing tests unchanged (unit).
  - AC18 (part): no spike command left (static: the command name absent); luacheck clean; busted with
    the export, 0 failures, 0 pending.
  - For the test plan (manual, addon-tester): AC1 re-run with the finished picker (X, step, A, Buy,
    spec 006 A); D-pad hold timings feel; LB/RB; footer icons (combined D-pad ↔, LB/RB pair) and the
    prompt footer position under the buy panel; every auto-close path; checkbox toggle; mouse
    arrows/Okay/Cancel; Escape and AH close afterwards. No Lua errors, no "Interface action failed"
    or `ADDON_ACTION_BLOCKED`.
- Tests: tests/ah_quantity_picker_spec.lua (stepping, hold timing, lost binding while held, pause
  on/off counts, footer prompts and labels with and without globals, supply updates);
  tests/controller_ui_spec.lua (second icon: drawn after a divider, width, greyed look; entries
  without it unchanged).
- Sensitive: yes (override bindings incl. LB/RB on the AH, TabSwitch pause, combat lockdown)
- Status: done
- Record:
  - Completed: 2026-11-29
  - Files: Sofabound/AHQuantityPicker.lua (edit), Sofabound/ControllerUI.lua (edit: optional second
    icon + slash divider per prompt), tests/ah_quantity_picker_spec.lua (edit), tests/controller_ui_spec.lua
    (edit), tests/release_docs_spec.lua (edit: ahqty exception removed; identical to before T1),
    tests/wow_stubs.lua (edit: wow.KeyDown, FRAME_ACTION_AMOUNT reset), tests/stubs_spec.lua (edit; not
    in the planned file list)
  - Spike command removed (command, SpikeCommand, ReadQuantity); its 6 T1 tests replaced by a "gone"
    test and a static "ahqty appears in no TOC file" test. T6 nit fixed (prompts hidden while the ring
    editor is shown).
  - Review rounds: 1 (code APPROVE, no changes needed)
  - Coder model: opus (sensitive)
  - Security: PASS (low: if lockdown already started when PLAYER_REGEN_DISABLED runs, the D-pad/bumper
    overrides stay on do-nothing buttons until combat ends; documented in the header)
  - Tests: stepping, hold timeline, 12 close paths for a held key, bumper pause on every close path,
    picker footer, supply follow/close, 6 ControllerUI second-icon tests; luacheck clean, busted 2294
    passing, 0 pending
  - Open nits: OwnsKey builds the action string every frame during a hold (AHQuantityPicker.lua:631-635);
    combined D-pad icon vs pair decided once at build (comment would help, :702-703); T5 nits
    (HoldStep catch-up step, redundant type(box) check) still open.
  - Carry to tester: hold D-pad while the supply updates (re-bind mid-hold may stop the repeat early;
    client auto-repeat of held override keys); hold feel 0.4/0.1 s, ×10 after 1.5 s; LB/RB steps with no
    tab change and TabSwitch icons hidden; footer look (combined D-pad icon, LB / RB slash pair, "±10"
    glyph, FRAME_ACTION_AMOUNT text, centred under the picker); supply 0 closes the picker; prompts
    hidden with the ring editor over the AH; AC1 re-run with the finished picker.
  - Unverified: all of the above in game.

## Acceptance criteria map
- AC1: T1 (manual gate), re-checked in T7's test-plan notes · AC2: T2 (thumb), T3 (picker) ·
  AC3: T2 (maths), T4 · AC4: T2 (maths), T4 · AC5: T4 (unit + manual) · AC6: T3 · AC7: T2 (widget),
  T3 (focus) · AC8: T2, T3 · AC9: T6 · AC10: T5 (look, start value), T6 (X opens) · AC11: T5 (maths,
  arrows), T7 (controller) · AC12: T1 (apply), T5 (mouse), T6 (A/B) · AC13: T7 · AC14: T6, T7 (held
  repeat) · AC15: T4 (Part A), T6 (Part B) · AC16: T6 · AC17: T1, T5, T6, T7 · AC18: every task (lint,
  busted 0 pending) and `/build-ticket`'s release step (0.8.1 + CHANGELOG).

## Gaps
None. Every acceptance criterion maps to a task (AC18's version and CHANGELOG to the release step).

## Questions for the user
1. **The spec 006 `C_AuctionHouse` ban.** `tests/ah_buy_confirm_spec.lua:1093` forbids the word
   `C_AuctionHouse` in every addon file. Spec 020 requires reading
   `C_AuctionHouse.GetCommoditySearchResultsQuantity` (and possibly `HasSearchResults` /
   `MakeItemKey`). The plan narrows that assertion in T6: only `AHQuantityPicker.lua` may name
   `C_AuctionHouse`, only those three functions, and every purchase function stays banned
   everywhere. OK to change that existing assertion?
2. **How the AC1 spike runs.** The plan adds a temporary `/sofabound ahqty <n>` command in T1 that
   calls the same apply function the picker ships with, so the spike tests the real path. T7
   removes it. While it exists it shows in `/sofabound help`. If a test pins the full help list,
   that assertion changes in T1 and changes back in T7. OK, or would you rather test it another way?
3. **X while the prompt is greyed** (results still loading). The spec says "X does nothing". Should
   Sofabound bind X to a no-op while greyed, so X is swallowed and Blizzard's own X action on the AH
   (if it has one) doesn't run? Or should it leave X unbound until results load, so X does whatever
   Blizzard does? The plan assumes **bound to a no-op** (spec 006's pattern: keys stay bound even
   without a target), unless you say otherwise.

### Answers (user, 2026-11-29)
1. Yes: T6 narrows the spec 006 assertion as planned (only `AHQuantityPicker.lua`, only
   `GetCommoditySearchResultsQuantity`, `HasSearchResults`, `MakeItemKey`; purchase functions stay
   banned everywhere).
2. Yes: temporary `/sofabound ahqty <n>` in T1, removed in T7.
3. Bind X to a no-op while the prompt is greyed (spec 006 pattern).
4. Order: build T1, then Part A (T2–T4) while the user runs the AC1 spike; pause before T5 until
   the user reports AC1.
