# Test plan 021: Right-stick scrolling in the Auction House

Spec: docs/specs/021-ah-right-stick-scrolling.md
Tasks: docs/tasks/021-ah-right-stick-scrolling.md
Branch: spec/021-ah-right-stick-scrolling
Client: WoW Forever, Interface 16001. Release under test: v0.8.2

Automated checks already passed: luacheck 0 warnings / 0 errors (60 files); busted 2473
successes / 0 failures / 0 errors / 0 pending with the Blizzard export (2475 after the hint
strata fix); TOC `## Version: 0.8.2`
equals the newest CHANGELOG heading `## 0.8.2`; Interface 16001; every `.lua` file is in the TOC;
SavedVariables unchanged. Unit tests cover the scroll maths, target picking, every release and
re-attach path, camera return values, the hint anchoring, the setting, and static checks (no
bindings, hooks, `GamepadScrollBarHint`, `C_AuctionHouse`, `SelectButton`). The stubs can't
model the real client: whether `OnGamePadStick` reaches our frame in the AH, the real
`SmartNavigation` reads, drawing order, or taint.

## In-game results so far (2026-11-29, first run)
- The stick scrolls the browse results list (with the setting off it turns the camera instead);
  Blizzard's own `rightStickScrolling` reads false, so the scrolling is Sofabound's.
- Step 15 failed on v0.8.2 as built: the hint was shown, anchored and centred on the thumb (thumb
  MEDIUM, level 7, 8 × 23) but AH art drew over it at MEDIUM / level 8. Fixed: the hint now uses
  the strata one step above the thumb's (HIGH here). Re-run step 15.
- D-pad from a column header (Name / Available) after a stick scroll makes the list jump: Blizzard's
  smart navigation picks the nearest row and centres it in the list (`SmartNavigation.lua`,
  `HandleScroll`). Up does nothing (no button above); right goes to Filter. This is Blizzard's
  behaviour, not Sofabound's; Sofabound sends and blocks no D-pad input.
- **D-pad regression (blocker):** the D-pad moves between result rows and the categories normally
  until Sofabound's stick scrolls the list. After that the cursor can't get back onto a result row
  and stays on a column header. Scrolling the ScrollBox from addon code leaves Blizzard's
  navigation out of step with the rows, so spec 021's own-driver approach can't ship as built.
- **Spike: Blizzard's own scroll registration works from addon code.** With Sofabound's setting
  off, after `/reload`, running
  `/run SmartNavigation:SetScrollFrameForFrame(AuctionHouseFrame,AuctionHouseFrame.BrowseResultsFrame.ItemList.ScrollBox)`
  made the right stick scroll the results list, with the camera still and the D-pad working
  normally. This is how the professions page does it. `SetScrollFrameForFrame` is wrapped by
  `SecureHelper:WrapFunction`, which runs insecure calls securely when out of combat. Buying and closing
  the AH with Escape afterwards were clean (no blocked message, no Lua error).
- **Decision (user, 2026-11-29):** rework spec 021 to use `SetScrollFrameForFrame` instead of
  Sofabound's own stick driver, keep Sofabound's hint, and allow Blizzard's SecureHelper-wrapped
  smart-navigation helpers in CLAUDE.md. Rebuild in a new session.
- Opening the chat box releases the stick (controller focus leaves the AH), so `/run` checks need a
  `C_Timer.After` delay to see the active state.

## Setup

Install per CLAUDE.md "Installing" (delete the installed `Sofabound/`, copy the repo's in), then
`/reload`. `/sofa` shows v0.8.2. Keep `/console scriptErrors 1` on. You need:
- a controller and a mouse;
- an Auction House with a search that returns many results (e.g. a common herb or "cloth"), a
  commodity with supply, an ordinary item (gear) with a buyout, and enough gold for small buys;
- something of yours to post, and an existing auction of yours to cancel (post a cheap one first);
- a ring with many entries for part G.

Signal for taint or errors (taint.log isn't written on Forever): **no Lua error popups, no
"Interface action failed", no ADDON_ACTION_BLOCKED, no "blocked from an action only available to
the Blizzard UI"**. Any of these in any step is a FAIL: note the step.

Tags: **[E]** essential, **[N]** nice-to-have. **RECORD** steps need an exact answer written down.

## A. Basic scrolling (AC1, AC4, AC7)

1. [E] Controller mode, open the AH, Browse tab, search so the results list is long. Tilt the
   right stick up and down. Expected: the results scroll smoothly, faster the further you tilt;
   up scrolls towards the top. Camera does not turn. (AC1, AC4)
2. [E] Tilt the right stick sideways and in every direction. Expected: the camera never turns.
   Push the left stick: it behaves as normal. (AC4)
3. [E] Scroll with the mouse wheel and by dragging the bar (mouse mode), then back in controller
   mode D-pad down through rows. Expected: all as in 0.8.1. (AC7)
4. [N] Scroll to the end and push further. Expected: stops at top and bottom, no jitter. (AC1)
5. [N] A list that fits entirely (a search with a few results). Expected: nothing scrolls, no
   hint, camera still does not turn. (AC3, AC4)

## B. Which list scrolls (AC2)

6. [E] Put the cursor on a category on the left and tilt the stick. Expected: the categories list
   scrolls (if it is long enough to scroll). Move the cursor into the results and tilt again.
   Expected: the results scroll. Switch mid-tilt; the list changes. (AC2)
7. [N] Cursor on the search bar or a button outside any list. Expected: the main list scrolls. (AC2)
8. [N] Visit each tab with a list: commodity buy page, item buy page, Sell (both sell lists),
   Auctions (all, item, commodity, bids). Expected: the stick scrolls the main list on each. In
   the Auctions tab with the cursor in the left summary, the main list scrolls (by design). (AC2)

## C. Release and re-attach (AC5)

For each, expected: scrolling stops at once, the hint hides, the camera turns normally with the
right stick, and scrolling returns once the condition clears.

9. [E] Close the AH while holding the stick. Expected: no further scrolling; camera free. (AC5)
10. [E] Switch to mouse mode (move the mouse) with the AH open, then back to the controller. (AC5)
11. [E] Open spec 006's Buy dialog (commodity) and tilt the stick. Expected: the list does not
    scroll; the stick does nothing to the camera... record what the camera does. Close it: scrolling
    returns. (AC5) **RECORD**
12. [E] Open spec 020's quantity picker (X on a commodity buy). Expected: stick released while it is
    open; returns when it closes. (AC5)
13. [E] Enter combat with the AH open if possible (or aggro a mob then open the AH where allowed).
    Expected: the stick is released and the camera behaves normally in combat; scrolling returns
    after combat ends. (AC5)
14. [N] Focus leaves the AH (alt-tab style focus change or open another controller-focus window,
    e.g. the bags) and returns. Expected: released then re-attached. (AC5)

## D. Right-stick hint (AC6)

15. [E] With a scrollable list, the right-stick up/down icon appears centred on the scroll bar
    thumb, drawn **above** Blizzard's thumb (not hidden behind it). **RECORD**: is it visible, and
    is it centred? (AC6)
16. [E] Scroll: the hint follows the thumb. Move the cursor to another list: it moves to that
    list's thumb. A list that fits: no hint. Release (close the picker/dialog, mouse mode): it
    hides. (AC6)
17. [N] Compare with Blizzard's own thumb hint in a window that supports it (e.g. professions):
    confirm no duplicate of Blizzard's hint appears in the AH. (AC6, AC10)

## E. Options checkbox (AC11)

18. [E] Options -> AddOns -> Sofabound -> QoL: "Auction House right-stick scrolling" is below
    "Auction House quantity picker", on by default, tooltip matches the spec. It is not greyed out
    when other checkboxes (bumper master, buy confirmation, quantity picker) are off. (AC11)
19. [E] With the AH open, untick it. Expected: scrolling stops immediately and the camera is free.
    Tick it: scrolling works again without reopening. `/reload` keeps the choice. (AC11)

## F. Taint check, the unspiked risk (AC13)

Do each flow **after** scrolling the relevant list with the right stick (at least a few seconds of
scroll, so rows relayout), then act on a row. Any "Interface action failed", ADDON_ACTION_BLOCKED
or Lua error is a FAIL: note the step. If one occurs, untick the setting and repeat to confirm the
stick scroll is the cause.

20. [E] **Item auction buy:** search gear, stick scroll the results, open an item's buy list, stick
    scroll it, select a row, Buyout. Expected: the buy works. **RECORD** the BUYOUT_AUCTION
    popup: while it is up, does the stick still scroll the list behind it, and does the camera
    turn? (AC13)
21. [E] **Commodity buy** (with spec 006's dialog): stick scroll the results, open the commodity,
    buy a small quantity via the dialog. Expected: works. (AC13)
22. [E] **Post:** Sell tab, stick scroll the sell list, post an auction. Expected: posts. (AC13)
23. [E] **Cancel:** Auctions tab, stick scroll the list, cancel an auction. Expected: cancels. (AC13)
24. [N] Click a row with the mouse and press A on a row after a stick scroll. Expected: no errors. (AC13)
25. [E] **RECORD** (spec edge case): stick scroll so the cursor's row leaves the view. What does
    Blizzard's cursor do (stays on screen over a new row, vanishes, jumps)? Sofabound does not
    move it. (AC7)

## G. Regression: ring editor Add picker (spec 020, T1 refactor)

26. [E] `/sofa rings`, open the Add slice picker on a long tab. Tilt the right stick. Expected: the
    list scrolls smoothly, the camera does not turn, the hint shows on the thumb as in 0.8.1.
    Close the picker: the camera turns again. (AC9)
27. [N] Mouse wheel and bar dragging still work in the picker. (AC9)

## H. Robustness (AC12)

28. [E] Play a few minutes with mouse and keyboard only, open the AH and other windows. Expected:
    no Lua errors, behaviour unchanged. Spec 004 tab switching, 006 buy dialog, 020 quantity
    picker still work with the stick feature on. (AC12)

## Reporting

Report per step: PASS / FAIL, plus the RECORD answers (steps 11, 15, 20, 25) and any error text.
