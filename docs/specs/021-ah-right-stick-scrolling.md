# 021: Right-stick scrolling in the Auction House

Status: Approved
Client: WoW Forever, Interface 16001
Version bump: patch (0.8.1 → 0.8.2; already applied on this branch)

Revision 2 (2026-11-29). The first build had its own stick driver and scrolled the AH's ScrollBox
from addon code. In game, that left Blizzard's D-pad navigation out of step with the rows: after a
stick scroll, the cursor got stuck on a column header and couldn't reach result rows. A spike
showed that Blizzard's own scroll registration, called from addon code, works cleanly. This
revision switches to it.

## Goal
With a controller, the **right stick scrolls the Auction House's lists** smoothly, the way it
already does in Blizzard's windows that support it (professions, trainer, quest log, mail).

## Background
Blizzard's right-stick scrolling isn't automatic. In
`Blizzard_GamepadSmartNavigation/SmartNavigation.lua` it only runs for a window that has called
`SmartNavigation:SetScrollFrameForFrame(frame, scrollBox)`. That sets the window's
`currentScrollFrame` on its panel info and turns on Blizzard's right-stick binding group while the
window is the active frame. Blizzard's `OnUpdate` then scrolls the ScrollBox and calls
`UpdateScrollSelection`, so the cursor moves along with the rows. That is what keeps the D-pad in
step. Windows opt in one by one (`Blizzard_ProfessionsFrame.lua`'s `UpdateSmartNavFocus_RecipePage`,
`Blizzard_TrainerUI.lua`, `QuestFrame.lua`, `MailFrame.lua` …). `Blizzard_AuctionHouseUI` never
calls it.

`SetScrollFrameForFrame` is wrapped by `SecureHelper:WrapFunction`
(`Blizzard_GamepadSmartNavigation/SecureHelper.lua`). An insecure call is passed to a secure
attribute handler that runs the real function securely, but only out of combat. In combat the
call is refused and Blizzard shows "Interface action failed". The function uses
`GetPanelInfo(frame, true)`, so it never creates panel info. It does nothing when the window has
none, e.g. after the AH has closed.

Spike, 2026-11-29: with Sofabound's setting off,
`/run SmartNavigation:SetScrollFrameForFrame(AuctionHouseFrame,AuctionHouseFrame.BrowseResultsFrame.ItemList.ScrollBox)`
made the right stick scroll the results. The camera stayed still and the D-pad kept working.
Buying, and closing with Escape, were clean afterwards.

## User stories
- As a controller player browsing the AH, I tilt the right stick to scroll through search
  results, faster the further I tilt it, instead of D-padding row by row. The D-pad keeps working
  afterwards.
- As a controller player, the right stick scrolls whichever AH list my cursor is in (e.g. the
  categories on the left), and the main list when the cursor isn't in one.
- As a player, I can turn this off in Options → AddOns → Sofabound → QoL.

## Behavior

### When Sofabound registers a scroll target
Sofabound keeps one **desired target** for the AH: a list's `.ScrollBox`, or nil. It is non-nil
when all of these hold:
- `AuctionHouseFrame` is shown (and `AUCTION_HOUSE_CLOSED` hasn't fired since
  `AUCTION_HOUSE_SHOW`);
- the client is in the gamepad interface style (same check specs 004/006/020 use);
- the setting is on;
- neither spec 006's Buy dialog nor spec 020's quantity picker is shown;
- Blizzard doesn't own the AH's scrolling this visit (see "Blizzard guard");
- a target list is found (see "Which list").

Controller focus isn't required for registering. Blizzard only scrolls the active frame anyway.
Focus only gates the hint.

**Calls:** whenever the desired target differs from the last one Sofabound sent, and only **out of
combat**, Sofabound calls `SmartNavigation:SetScrollFrameForFrame(AuctionHouseFrame, target)`.
This is the only smart-navigation setter Sofabound calls. It is under `pcall`, with the frame and
the target read at call time. It calls with nil when the desired target becomes nil. That covers
the setting turning off, mouse mode, a modal opening and no list found. After `AUCTION_HOUSE_CLOSED`
it also calls with nil (harmless when Blizzard has already dropped the panel), then forgets the
last-sent value.

**Re-send:** Blizzard drops the AH's panel info when the AH closes, and may not have created it yet
when the AH opens. So Sofabound also sends again when the AH is Blizzard's active frame
(`SmartNavigation:GetActiveFrame()`, read only) and `SmartNavigation.rightStickScrolling` is false
while the desired target is non-nil. This happens at most once per poll.

### Blizzard guard
On each AH visit, before Sofabound's first call, it checks whether Blizzard already owns the
scrolling: the AH is the active frame and `rightStickScrolling` is already true. If so, Sofabound
makes no calls for the rest of that visit and shows no hint. The check is read only. It is
re-checked on the next visit, and if the signal can't be read it counts as "not owned". This stops
a future patch that opts the AH in from being overwritten.

### Which list
1. **The cursor's list:** read Blizzard's cursor button with `SmartNavigation:GetCurrentButton()`
   (read only). Walk up its parents (depth cap). If one of them is one of the AH's known lists (or
   its ScrollBox), and that list is visible, it's the target.
2. **Otherwise, the page's main list:** the first visible list in this order:
   - browse results (`AuctionHouseFrame.BrowseResultsFrame.ItemList`)
   - commodity buy list (`.CommoditiesBuyFrame.ItemList`)
   - item buy list (`.ItemBuyFrame.ItemList`)
   - sell lists (`.CommoditiesSellList`, `.ItemSellList`)
   - auctions tab lists (`.AuctionsFrame.AllAuctionsList` / `.ItemList` / `.CommoditiesList` /
     `.BidsList`, whichever is shown; `SummaryList` excluded)
3. **Known lists** = the main lists plus the categories list (`.CategoriesList`). Each list is
   reached through its `.ScrollBox` and `.ScrollBar`. A missing path is skipped quietly.
4. The target is re-picked on a light poll (about 0.15 s) while the AH is open, and on the events
   below. Moving the cursor into another list therefore switches the registered target, the way
   professions switches it on recipe selection.

The window and list table stays a small registry (window key → entry), with the AH as the only
entry.

### Scrolling, cursor and camera
All Blizzard's: speed (CVar `SmartNavigationScrollSpeed`), clamping, `SetScrollPercentage`, moving
the cursor along with the rows (`UpdateScrollSelection`), and taking the right stick away from the
camera through Blizzard's own binding group. **Sofabound no longer takes the stick, scrolls any
ScrollBox, or blocks the camera in the AH.** The mouse wheel, scroll bar and D-pad are Blizzard's
and unchanged.

### Right-stick hint
- Sofabound's own hint (spec 020's icon via `ScrollList.NewStickHint` / `ApplyStickHintAtlas`,
  32 × 32 frame, 48 × 48 art). It sits centred on the registered target list's scroll bar thumb
  (`.ScrollBar.Track.Thumb`).
- It shows when a target is registered (last sent, non-nil), the AH has controller focus
  (`TabSwitch.IsControllerFocused("AuctionHouse")`), the target can scroll (range above 0.01,
  read with `GetDerivedScrollRange` only), an atlas was found, and the thumb is visible. Otherwise
  it's hidden.
- Unnamed, mouse-disabled, anchored to the thumb (`SetPoint` relative to it), not parented to it.
  Nothing on the thumb is changed. Strata is one step above the thumb's (MEDIUM → HIGH, capped at
  TOOLTIP, HIGH fallback), level is the thumb's + 1. This fix is already built and committed.
- Blizzard's shared `GamepadScrollBarHint` is never used (it isn't SecureHelper-wrapped, so
  touching it from addon code would taint it).

### What's removed from the first build
- StickScroll's use of `ScrollList.NewStickDriver`, its stick frame, the camera rule and `StepList`.
  Sofabound no longer calls `SetScrollPercentage` or any other ScrollBox setter in the AH.
- `ScrollList.lua` keeps T1's shared driver and hint factory unchanged (user decision). The Add
  picker uses the driver, and the AH uses the hint factory.

## Data & SavedVariables
- Account-wide in `SofaboundDB`, merged with defaults on `ADDON_LOADED`:
  `ahStickScroll = { enabled = true }`. No migration; `schemaVersion` unchanged.

## Settings page
- Checkbox **"Auction House right-stick scrolling"** in QoL, below "Auction House quantity picker",
  default on (already built, T4). Variable `SOFABOUND_AHSTICKSCROLL_ENABLED`. The tooltip is
  updated to fit the new behaviour: "While using a controller in the Auction House, the right
  stick scrolls the list under the cursor (or the main list)." Turning it off clears the
  registration at once out of combat, or after combat.

## Events / APIs involved
- `SmartNavigation:SetScrollFrameForFrame(frame, scrollBoxOrNil)`: SecureHelper-wrapped, out of
  combat only. Confirmed in game by the spike.
- Read only: `SmartNavigation:GetCurrentButton()`, `SmartNavigation:GetActiveFrame()`, the field
  `SmartNavigation.rightStickScrolling`.
- ScrollBox: `GetDerivedScrollRange` only (read, for the hint).
- `AUCTION_HOUSE_SHOW` / `AUCTION_HOUSE_CLOSED`, the TabSwitch focus callback,
  `GAME_PAD_ACTIVE_CHANGED`, `INPUT_DEVICE_INTERFACE_TRANSITION`, `PLAYER_REGEN_DISABLED/ENABLED`,
  spec 006/020 modal state through their modules (`AHBuyConfirm.IsDialogVisible`,
  `AHQuantityPicker.IsOpen`).

## Combat & taint considerations
- **Combat (user decision):** no smart-navigation call in combat. The registration is frozen.
  Blizzard keeps scrolling the last target, as in its own windows. Target switches, modal
  clears and the setting turning off take effect on `PLAYER_REGEN_ENABLED`. The hint (an insecure
  frame of our own) keeps following the registered target in combat.
- "In combat" for these calls means `InCombatLockdown()` **or**
  `C_RestrictedActions.IsAddOnRestrictionActive(Enum.AddOnRestrictionType.Combat)` (the check
  Blizzard's wrapper uses), the latter read under pcall only when it exists (user decision,
  2026-11-29).
- The secure handler runs `SetScrollFrameForFrame` securely. Sofabound passes only the
  AuctionHouseFrame global and a ScrollBox field read from it.
- Never: `SelectButton` or any other cursor setter, `SetRightStickScrollingEnabled`, direct writes to
  `SmartNavigation` fields, `GamepadMode` binding groups, the binding manager,
  `GamepadScrollBarHint`, hooks on Blizzard frames or functions, bindings, AH functions,
  `C_AuctionHouse`.
- CLAUDE.md is updated: SecureHelper-wrapped smart-navigation helpers may be called out of combat.
  Each one Sofabound uses is whitelisted in `tests/static_spec.lua`.

## Addon communication
None.

## Edge cases
- AH opened with a mouse, or switching to mouse mode: desired target nil → cleared (out of combat).
- AH closed: cleared and the last-sent value forgotten; the next open registers again (re-send
  rule).
- Panel info not created yet when the AH opens: the call does nothing; the re-send rule catches it
  on a later poll.
- Cursor nil, hidden, or in an unknown frame: fall back to the main list.
- No known list visible: desired target nil → cleared, no hint.
- Buy dialog or quantity picker opens: cleared; restored when it closes.
- Combat starts with the AH open: frozen as above. Combat ends: catches up.
- The AH loses controller focus (another window becomes active): registration kept, hint hidden.
  Blizzard doesn't scroll a non-active frame.
- Missing `SmartNavigation`, method or AH path after a patch: that piece skips quietly with no
  errors. Specs 004/006/020 are unaffected.

## Out of scope
- Any window other than the AH.
- Sofabound's own stick input, scrolling or camera handling in the AH.
- Blizzard's `GamepadScrollBarHint`.
- A scroll-speed setting, left-stick or horizontal scrolling.

## Acceptance criteria
- [ ] AC1: With the AH open in controller mode, out of combat, Sofabound calls
  `SetScrollFrameForFrame(AuctionHouseFrame, list.ScrollBox)` for the target. It calls only when the
  desired target changes, or under the re-send rule. *(unit with stub SmartNavigation + manual:
  the stick scrolls smoothly)*
- [ ] AC2: The target is the visible known list containing `GetCurrentButton()`, else the first
  visible main list in spec order. Moving the cursor between categories and results switches the
  registered target on the next poll. *(unit + manual)*
- [ ] AC3: Sofabound calls it with nil when: the setting is turned off, mouse mode starts, the Buy
  dialog or quantity picker shows, or no list is visible. It also calls with nil and forgets the
  last-sent value on `AUCTION_HOUSE_CLOSED`. It restores the target when conditions hold again.
  *(unit)*
- [ ] AC4: In combat, no smart-navigation call is made. Pending changes are applied on
  `PLAYER_REGEN_ENABLED`. *(unit)*
- [ ] AC5: Re-send: with a desired target set, AH the active frame and `rightStickScrolling` false,
  Sofabound sends again at most once per poll. *(unit)*
- [ ] AC6: Blizzard guard: if the AH is the active frame and `rightStickScrolling` is already true
  before Sofabound's first call on a visit, Sofabound makes no call that visit and shows no hint.
  It re-checks on the next visit. *(unit)*
- [ ] AC7: The hint shows centred on the registered target's thumb while registered, focused,
  scrollable, with an atlas and a visible thumb. It hides otherwise and keeps the strata rule (one
  step above the thumb). *(unit + manual)*
- [ ] AC8: After stick scrolling, the D-pad moves onto result rows and categories normally (the
  revision-1 blocker). *(manual)*
- [ ] AC9: Sofabound takes no stick input and scrolls no ScrollBox in the AH. StickScroll uses no
  stick driver, `SetScrollPercentage`, `EnableGamePadStick` or `OnGamePadStick`. The Add picker
  (spec 020) is unchanged and its tests pass. *(static + unit)*
- [ ] AC10: Only `StickScroll.lua` names `SmartNavigation`, and only for `SetScrollFrameForFrame`,
  `GetCurrentButton()`, `GetActiveFrame()` and reading `rightStickScrolling`. No `SelectButton`,
  `SetRightStickScrollingEnabled`, field writes, `SmartNavigationMixin`, `GamepadScrollBarHint`,
  `GamepadMode`, bindings, hooks or `C_AuctionHouse` in StickScroll files. *(static)*
- [ ] AC11: The QoL checkbox exists (default on, account-wide), with the updated tooltip, and takes
  effect immediately out of combat. *(unit + manual)*
- [ ] AC12: Missing AH frames, lists, `SmartNavigation` or its methods skip quietly. Specs
  004/006/020 keep working, and mouse/keyboard play is unchanged. *(unit + manual)*
- [ ] AC13: After stick scrolling: buying an item auction, buying a commodity through spec 006's
  dialog, posting an auction, cancelling an auction and closing the AH with Escape all work, with
  no "Interface action failed", `ADDON_ACTION_BLOCKED` or Lua error. *(manual)*
- [ ] AC14: Version stays 0.8.2 (already released on this branch; the release step skips). The
  CHANGELOG 0.8.2 entry is updated to describe the new behaviour. luacheck is clean, and busted
  passes with 0 pending (with the Blizzard export). *(automated)*

## Decisions
- 2026-11-29 (rev 1 planning, still valid): the stick is blocked whenever Blizzard's Buy dialog is
  visible, whatever spec 006's setting says. The Auctions tab's `SummaryList` isn't a known list.
- 2026-11-29 (rev 2, user): combat freezes the registration; modals clear it; keep the Blizzard
  guard; keep T1's ScrollList split as built; keep Sofabound's own hint.

## Open questions
- Whether Blizzard creates the AH's panel info before or after `AUCTION_HOUSE_SHOW` and the AH's
  OnShow. The re-send rule covers both; the manual test notes the first-open delay.
- Whether the Buy dialog takes Blizzard's active frame (if it does, the nil call is belt and braces).
