# 021: Right-stick scrolling in the Auction House

Status: Built
Client: WoW Forever, Interface 16001
Version bump: patch (0.8.1 → 0.8.2)

## Goal
With a controller, the **right stick scrolls the Auction House's lists** smoothly, the way it
already does in Blizzard's windows that support it (professions, trainer, quest log, mail), and
the way it does in Sofabound's Add slice picker (spec 020).

## Background (why the AH doesn't scroll today)
Blizzard's right-stick scrolling isn't automatic. In
`Blizzard_GamepadSmartNavigation/SmartNavigation.lua` it only runs when a window calls
`SmartNavigation:SetScrollFrameForFrame(frame, scrollBox)` (see the `OnUpdate` scroll block and
`SetActiveFrame`). Windows opt in one by one: `Blizzard_ProfessionsFrame.lua`,
`Blizzard_TrainerUI.lua`, `QuestFrame.lua`, `MailFrame.lua`, `GossipFrame.lua` and others do.
`Blizzard_AuctionHouseUI` never calls it, so the stick does nothing there (it turns the camera).

`SetScrollFrameForFrame` is wrapped by `SecureHelper:WrapFunction` and writes into Blizzard's
smart navigation state, so **Sofabound must not call it** (CLAUDE.md: never write into Blizzard's
shared controller state). Instead Sofabound drives the stick itself, reusing spec 020's stick
approach, and scrolls the AH's list through the list's own public scrolling methods.

## User stories
- As a controller player browsing the AH, I tilt the right stick to scroll through search
  results, faster the further I tilt it, instead of D-padding row by row.
- As a controller player, the right stick scrolls whichever AH list my cursor is in (e.g. the
  categories on the left), and the main list when the cursor isn't in one.
- As a player, I can turn this off in Options → AddOns → Sofabound → QoL.

## Behavior

### When it's active
All must hold:
- `AuctionHouseFrame` is shown and has controller focus (spec 004's AH focus tracking).
- Controller mode is active (same check specs 004/006/020 use).
- The setting is on.
- Out of combat.
- Neither spec 006's Buy dialog nor spec 020's quantity picker is shown (they're modal; the stick
  stays released while they're up).
- Blizzard's own right-stick scrolling isn't already running for the AH (a **read-only** check of
  `SmartNavigation`'s state, so a future patch that opts the AH in doesn't make the list scroll
  twice; the task picks the narrowest readable signal and records it). If the signal can't be
  read, assume Blizzard's isn't running.

When any stops holding, the stick is released at once (`EnableGamePadStick(false)`), scrolling
stops and the hint hides.

### Which list scrolls
1. **The cursor's list:** read Blizzard's controller cursor button with
   `SmartNavigation:GetCurrentButton()` (read only, never `SelectButton` or any setter). Walk up
   its parents; if one of them is one of the AH's known scroll lists (below) and is visible, that
   list scrolls.
2. **Otherwise, the page's main list:** the first visible list in this order:
   - browse results (`AuctionHouseFrame.BrowseResultsFrame.ItemList`)
   - commodity buy list (`AuctionHouseFrame.CommoditiesBuyFrame.ItemList`)
   - item buy list (`AuctionHouseFrame.ItemBuyFrame.ItemList`)
   - sell lists (`AuctionHouseFrame.CommoditiesSellList`, `AuctionHouseFrame.ItemSellList`)
   - auctions tab lists (`AuctionHouseFrame.AuctionsFrame` all-auctions / item / commodities /
     bids lists, whichever is shown)
3. **Known lists** = the ones above plus the categories list (`AuctionHouseFrame.CategoriesList`).
   Each is reached through its `.ScrollBox` (`WowScrollBoxList`) and `.ScrollBar`. The task
   confirms every path in the Forever export; a missing one is skipped quietly.
4. The target is re-picked on every scroll step, so moving the cursor into another list
   switches which list the stick scrolls.

The list table is a small per-window registry (window key → list resolver), with the AH the only
entry for now, so later specs can add windows without restructuring.

### Scrolling
- Speed and direction follow Blizzard's rule (spec 020, `ScrollList.StickStep` /
  `ScrollList.ScrollSpeed`): offset change = stick y × max speed × elapsed seconds, clamped to the
  list's range. Max speed = CVar `SmartNavigationScrollSpeed` (via `ScrollList.ReadStickSpeed`),
  else spec 020's default. Stick up scrolls towards the top.
- The list is moved the way Blizzard's own smart navigation moves a ScrollBox: read
  `GetDerivedScrollRange()` / `GetDerivedScrollOffset()`, compute the new offset, then
  `SetScrollPercentage(newOffset / range)`. Nothing else on the ScrollBox is called or written,
  and no Blizzard function is hooked or replaced.
- A list whose range is 0 (everything fits) isn't scrolled.
- **The controller cursor isn't moved.** It stays where it is on screen while the list scrolls
  beneath it, so it ends up on whichever row is now under it. (Blizzard moves it to the row
  nearest the centre, but that needs their controller code; user decision: leave it.) D-pad
  navigation afterwards is Blizzard's, unchanged.
- The mouse wheel, scroll bar dragging and D-pad scrolling are Blizzard's and unchanged.

### Camera
While active, the right stick **never turns the camera**, even when the current list can't
scroll (user decision). Same handler rule as spec 020: `OnGamePadStick` returns `false` for the
`"Camera"` stick and the raw right stick; every other stick returns `true`. The left stick is
untouched.

### Right-stick hint
- While active and the target list can scroll, spec 020's right-stick up/down icon (same atlas
  lookup: `ScrollList.ResolveHintAtlas`, same 32 × 32 frame drawn 48 × 48) sits centred on the
  target list's scroll bar thumb (`.ScrollBar` thumb; the task confirms the key in
  `MinimalScrollBar.xml` / the AH's XML).
- The hint is Sofabound's own unnamed, mouse-disabled frame. It is **anchored** to Blizzard's
  thumb (`SetPoint` relative to it) but is not parented to it, and nothing on the thumb is
  changed. Its strata is **one step above the thumb's** (e.g. MEDIUM → HIGH; capped at
  TOOLTIP; HIGH when the thumb's can't be read), so the Auction House's own art can't cover it.
  (In game, 2026-11-29: at the thumb's strata and level + 1, AH art drew over the hint.)
- It hides when the list can't scroll, when the target changes to a list that can't, and when
  the feature goes inactive. Blizzard's shared `GamepadScrollBarHint` is never used.

### Reuse
The stick pieces of `ScrollList.lua` (stick handler, speed read, hint atlas and sizing) are reused
rather than copied. If they're currently private to a `List`, the task factors the shared bits
out into functions both callers use, with no behavior change to spec 020's Add picker.

## Data & SavedVariables
- Account-wide in `SofaboundDB`, merged with defaults on `ADDON_LOADED`:
  ```lua
  ahStickScroll = { enabled = true },
  ```
- Upgrading from 0.8.1: defaults fill it in (on). No migration; `schemaVersion` unchanged.
- Nothing else saved (no scroll positions).

## Settings page
- New checkbox **"Auction House right-stick scrolling"** in the QoL section, below "Auction House
  quantity picker". Default on. Tooltip: while using a controller in the Auction House, the right
  stick scrolls the list under the cursor (or the main list) instead of turning the camera.
- Variable `SOFABOUND_AHSTICKSCROLL_ENABLED`. Spec 005's rules apply (validated registration,
  check the returned setting, callback only notifies the feature). Not greyed out by any other
  checkbox. Turning it off releases the stick immediately.

## Events / APIs involved
- `Frame:EnableGamePadStick`, `OnGamePadStick`, `OnUpdate` (confirmed, spec 008/020).
- `SmartNavigation:GetCurrentButton()` (read only) and a read-only field/method for "Blizzard
  stick scrolling active" (task verifies).
- ScrollBox: `GetDerivedScrollRange`, `GetDerivedScrollOffset`, `SetScrollPercentage`
  (`Blizzard_SharedXML/Shared/Scroll/ScrollBox.lua`).
- `GetCVar`-style read of `SmartNavigationScrollSpeed` (via spec 020's helper).
- AH show/hide and focus (spec 004 tracking), `PLAYER_REGEN_DISABLED/ENABLED`,
  `GAME_PAD_ACTIVE_CHANGED`, spec 006/020 modal state (through their modules, not Blizzard's).
- Every new global read goes in `.luacheckrc` deliberately. Stubs are checked against the
  Blizzard export.

## Combat & taint considerations
- Out of combat only. On `PLAYER_REGEN_DISABLED` the stick is released and the hint hidden; in
  combat the camera behaves as normal.
- Insecure, unprotected, unnamed frames only. No bindings at all (stick input comes through
  `OnGamePadStick` on our own frame).
- Never call, hook or write `SmartNavigation` (only the reads above), `GamepadMode` binding
  groups, the binding manager, `GamepadScrollBarHint` or any AH function. Never call
  `C_AuctionHouse` functions.
- **Known risk, not spiked (user decision 2026-11-29):** calling `SetScrollPercentage` from addon
  code makes the ScrollBox lay out its rows during tainted execution. That might taint values
  Blizzard reads later when the player clicks a row, buys (item and commodity), posts or cancels.
  The user chose to build everything and check it in the final in-game test rather than spike it
  first. If the test shows "Interface action failed", `ADDON_ACTION_BLOCKED` or a Lua error after
  stick scrolling, the setting can be turned off as a workaround and a follow-up spec decides
  the fix. The test plan must cover each of those flows **after** a stick scroll.

## Addon communication
None.

## Edge cases
- AH opened with a mouse, or switching to mouse mode while it's open: inactive; the stick is
  released.
- The cursor's button is inside a list that isn't one of the known AH lists, or the cursor is
  hidden/nil: fall back to the main list.
- No known list is visible (e.g. a page with none): nothing scrolls, the camera still doesn't turn
  while active, no hint.
- The list's contents change while scrolling (new search results, an auction bought): the next
  step reads the new range and offset; nothing is cached between steps.
- The cursor's row scrolls out of view: Blizzard decides what happens to its cursor (we don't
  touch it). The manual test notes what it does.
- AH closed while the stick is held: released immediately, no further steps.
- Spec 006 Buy dialog or spec 020 quantity picker opens mid-scroll: released; it comes back when
  they close (if still active).
- Missing AH frame, list, ScrollBox, method or `SmartNavigation` after a patch: that piece skips
  quietly with no errors; specs 004/006/020 are unaffected.
- Non-English clients: no new text besides the settings label/tooltip.

## Out of scope
- Any window other than the Auction House (later specs reuse the registry).
- Moving Blizzard's controller cursor after a scroll.
- Left-stick scrolling, a scroll-speed setting, horizontal scrolling.
- Changing Blizzard's mouse wheel, scroll bar or D-pad behavior.
- A taint spike before building (user decision; covered by the final manual test instead).

## Acceptance criteria
- [ ] AC1: With the AH open and focused in controller mode, the right stick scrolls the list
  smoothly: offset change = stick y × max speed × elapsed, clamped, up scrolls up, via
  `SetScrollPercentage(offset / range)`. *(unit with stub ScrollBox + manual)*
- [ ] AC2: The scrolled list is the known AH list containing `SmartNavigation:GetCurrentButton()`;
  otherwise the first visible main list in the spec's order. The target is re-picked each step.
  *(unit + manual: categories vs results)*
- [ ] AC3: A list with range 0 isn't scrolled; no known list visible → nothing scrolls, no error.
  *(unit)*
- [ ] AC4: While active, the camera never turns from the right stick (even with nothing to scroll);
  other sticks pass through. *(unit on handler return values + manual)*
- [ ] AC5: The stick is released (and scrolling stops, hint hides) when the AH hides, loses
  controller focus, mouse mode starts, combat starts, the setting is turned off, or spec 006's Buy
  dialog / spec 020's quantity picker shows; it re-attaches when conditions hold again.
  *(unit + manual)*
- [ ] AC6: The right-stick hint shows centred on the target list's scroll bar thumb while it can
  scroll, follows the thumb, and hides otherwise. It's our own frame, anchored only.
  *(unit + manual)*
- [ ] AC7: The controller cursor isn't moved by Sofabound; mouse wheel, scroll bar dragging and
  D-pad behave as before. *(static + manual)*
- [ ] AC8: If Blizzard's own stick scrolling is running for the AH (read-only check), Sofabound
  stays inactive. *(unit with stub)*
- [ ] AC9: The stick code is shared with spec 020's `ScrollList` (no copied handler/speed/hint
  logic), the Add picker's behavior is unchanged, and the window/list table is a registry with an
  AH entry. *(static + existing spec 020 tests pass)*
- [ ] AC10: Sofabound never calls, hooks or writes `SmartNavigation` (beyond the reads above),
  `SetScrollFrameForFrame`, `GamepadMode` groups, the binding manager, `GamepadScrollBarHint`,
  AH functions or `C_AuctionHouse`; it creates no bindings for this feature. *(static)*
- [ ] AC11: QoL checkbox "Auction House right-stick scrolling" exists (default on, account-wide,
  `SofaboundDB.ahStickScroll.enabled`), takes effect immediately, isn't greyed by others.
  *(unit + manual)*
- [ ] AC12: Missing AH frames, lists, ScrollBox methods or `SmartNavigation` skip quietly; specs
  004/006/020 keep working; mouse/keyboard play is unchanged. *(unit + manual)*
- [ ] AC13: After stick scrolling, buying an item auction, buying a commodity (with spec 006's
  dialog), posting an auction and cancelling an auction all work with no "Interface action
  failed", `ADDON_ACTION_BLOCKED` or Lua error. *(manual — the unspiked taint risk)*
- [ ] AC14: The release step bumps the TOC to 0.8.2 and adds a CHANGELOG entry. luacheck is clean,
  and busted passes with 0 pending (with the Blizzard export). *(automated)*

## Decisions (from task planning, 2026-11-29)
- Spec 020's static check (AC15) is narrowed: only `StickScroll.lua` may name `SmartNavigation`, and
  only to call `GetCurrentButton()` and read `rightStickScrolling`. Every other use stays banned.
- The stick is released whenever Blizzard's Buy dialog is visible, whatever spec 006's setting says.
- The Auctions tab's `SummaryList` is not a known list; the stick scrolls the main auctions list there.

## Open questions
- Whether scrolling the AH's ScrollBox from addon code taints buying/posting (AC13 decides; no
  spike by user choice).
- Which read-only signal shows Blizzard's own stick scrolling is active (task verifies in the
  export; `SmartNavigation`'s scroll state is set in `SetRightStickScrollingEnabled`).
- What Blizzard's cursor does when its row scrolls out of view (observed in the manual test).
