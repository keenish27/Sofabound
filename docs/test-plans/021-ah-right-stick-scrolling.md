# Test plan 021: Right-stick scrolling in the Auction House

Spec: docs/specs/021-ah-right-stick-scrolling.md (revision 2)
Tasks: docs/tasks/021-ah-right-stick-scrolling.md
Branch: spec/021-ah-right-stick-scrolling
Client: WoW Forever, Interface 16001. Release under test: v0.8.2 (revision 2 build)

Automated checks already passed (revision 2): luacheck 0 warnings / 0 errors (60 files); busted
2504 successes / 0 failures / 0 errors / 0 pending with the Blizzard export; TOC `## Version: 0.8.2`
equals the newest CHANGELOG heading `## 0.8.2`; Interface 16001; every `.lua` file is in the TOC;
SavedVariables unchanged. The stubs can't model the real client: whether Blizzard's wrapper really
accepts our calls, when Blizzard creates the AH's panel info, real cursor reads, drawing order, or
taint. That is what this run checks.

## Revision 2 in-game result (2026-11-29): APPROVED by the user
- Stick scrolling and the D-pad worked as expected. The revision 1 blocker (AC8) is fixed.
- No "Interface action failed", no blocked-action message and no Lua errors (AC13).
- The user reported overall results, not each step one by one.

## History: revision 1 in-game results (2026-11-29, first run, superseded)

These are results of the revision-1 build (Sofabound's own stick driver). Kept for context only. Revision 2 replaces that driver with Blizzard's `SetScrollFrameForFrame`, so none of them apply to the checklist below.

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


## Setup (fresh run of revision 2)

Install per CLAUDE.md "Installing": delete the installed `Sofabound/` folder (and any older copy of
this addon under a former folder name), then copy the repo's `Sofabound/` folder in. Copy nothing
else. Then log in or `/reload`. `/sofa` shows v0.8.2. Keep `/console scriptErrors 1` on. Make sure
the "Auction House right-stick scrolling" setting is on (it is by default). You need:
- a controller and a mouse;
- an Auction House search that returns many results (e.g. a common herb or "cloth"), a commodity
  with supply, an ordinary item (gear) with a buyout, and enough gold for small buys;
- something of yours to post, and an existing auction of yours to cancel (post a cheap one first);
- a ring with many entries for part J.

Signal for taint or errors (taint.log isn't written on Forever): **no Lua error popups, no
"Interface action failed", no ADDON_ACTION_BLOCKED, no "blocked from an action only available to
the Blizzard UI"**. Any of these in any step is a FAIL: note the step.

Tags: **[E]** essential, **[N]** nice-to-have. **RECORD** steps need an exact answer written down.

Chat-focus caveat for every `/dump` and `/run` check: opening the chat box takes controller focus
away from the AH, so Blizzard's active frame changes while you type. Read the value after a delay,
e.g. `/run C_Timer.After(5, function() print(SmartNavigation.rightStickScrolling, SmartNavigation:GetActiveFrame()==AuctionHouseFrame) end)`,
then close chat and put the cursor back in the AH before the timer fires. (`SmartNavigation` is a
global frame, so these only read.) Expect `true true` when the AH is open, has controller focus and
is registered.

## A. Basic stick scrolling (AC1, AC9)

1. [E] Controller mode, open the AH, Browse tab, search so the results list is long. Tilt the right
   stick up and down. Expected: results scroll smoothly, faster the further you tilt; up scrolls
   towards the top. (AC1)
2. [E] Tilt the stick sideways and in every direction. Expected: the camera never turns while the AH
   is in focus. The left stick behaves as normal. (AC1, AC9)
3. [E] Scroll with the mouse wheel and by dragging the bar (mouse mode), then back in controller
   mode. Expected: normal. (AC9)
4. [N] Scroll to the end and push further. Expected: stops at top and bottom, no jitter. (AC1)
5. [N] A search with only a few results. Expected: nothing scrolls, no hint. (AC7)
6. [E] RECORD: `/dump SmartNavigation.rightStickScrolling` after a short delay (see the caveat).
   Expected: true while the AH is focused. (AC1)

## B. D-pad after stick scrolling, the former blocker (AC8)

7. [E] Stick scroll the results a long way, then D-pad. Expected: the cursor moves onto result rows
   and keeps moving row to row (up/down). It does not stay stuck on a column header. (AC8)
8. [E] From a result row, D-pad left to the categories, then back right into the results after
   scrolling both. Expected: the cursor reaches categories and rows normally. (AC8)
9. [E] RECORD: stick scroll so the cursor's row leaves the view. What does the cursor do? Expected
   (Blizzard's behaviour): it moves along with the rows. Sofabound never moves it. (AC8)

## C. Which list scrolls (AC2)

10. [E] Cursor on a category on the left, tilt the stick. Expected: the categories list scrolls (if
    long enough). Move the cursor into the results and tilt. Expected: the results scroll. The
    switch can take up to about 0.15 s after the cursor moves. (AC2)
11. [N] Cursor on the search bar or another button outside any list. Expected: the main list
    scrolls. (AC2)
12. [N] Visit each tab with a list: commodity buy page, item buy page, Sell (both sell lists),
    Auctions (all, item, commodity, bids). Expected: the stick scrolls the main list on each. In
    the Auctions tab with the cursor in the left summary, the main list scrolls (by design). (AC2)

## D. Right-stick hint (AC7)

13. [E] With a scrollable list in focus, the right-stick up/down icon appears centred on that list's
    scroll bar thumb, drawn above Blizzard's thumb and the AH art. RECORD: visible? centred? (AC7)
14. [E] Scroll: the hint follows the thumb. Move the cursor to the categories: it moves to that
    list's thumb. (AC7)
15. [E] Hint hides when: the list fits (nothing to scroll); another window takes controller focus
    (open the bags); you switch to mouse mode; the setting is off. It returns when the condition
    clears. (AC7)
16. [N] No second hint from Blizzard appears on the thumb (we never use `GamepadScrollBarHint`).
    (AC7, AC10)

## E. First open and reopen (AC1, AC5)

17. [E] `/reload`, then open the AH for the first time. RECORD: how long after the AH appears
    before the stick scrolls (instant, under a second, or more)? Any delay is expected to be about
    the 0.15 s poll. (AC1, AC5)
18. [E] Close the AH with Escape, reopen it, search. RECORD: same delay. Expected: scrolling works
    again each time, with no reload. Repeat three times. (AC5)
19. [N] Close the AH while holding the stick. Expected: scrolling stops, the camera turns normally
    with the right stick. (AC3)

## F. Mouse mode (AC3, AC12)

20. [E] AH open, controller mode, scrolling works. Move the mouse (mouse mode). Expected: no errors;
    hint hides. Press a controller button to return: scrolling and hint return. (AC3)
21. [E] Open the AH while in mouse mode, then touch the controller. Expected: scrolling works once
    controller mode is active. (AC3)

## G. Setting toggle (AC11)

22. [E] Options -> AddOns -> Sofabound -> QoL: "Auction House right-stick scrolling" is below
    "Auction House quantity picker", on by default. Tooltip reads: "While using a controller in the
    Auction House, the right stick scrolls the list under the cursor (or the main list)." It is not
    greyed out when other checkboxes are off. (AC11)
23. [E] With the AH open, untick it. Expected: scrolling stops at once (out of combat), the camera
    follows the right stick, the hint hides. Tick it: scrolling returns without reopening.
    `/reload` keeps the choice. (AC11)

## H. Modals block scrolling (AC3)

24. [E] Open spec 006's Buy dialog (commodity) and tilt the stick. Expected: the list behind it does
    not scroll. RECORD what the camera does. Close it: scrolling returns. (AC3)
25. [E] Open spec 020's quantity picker (X on a commodity buy). Expected: no list scrolling while it
    is open; returns when it closes. (AC3)
26. [N] Focus leaves the AH (open the bags) and returns. Expected: the hint hides and returns;
    scrolling works after you return. (AC7)

## I. Combat (AC4)

27. [E] With the AH open and scrolling working, get into combat (aggro a mob where the AH is
    reachable, or enter combat with the AH open if possible). Expected: no "Interface action
    failed" or Lua error at any point. Blizzard may keep scrolling the last list. (AC4)
28. [E] In combat, move the cursor to another list or untick the setting. Expected: nothing visibly
    changes in combat and no error. After combat ends, within about a second, the scrolled list
    matches the cursor or the setting, and no error. (AC4)

## J. Taint check after stick scrolling (AC13)

Do each flow **after** scrolling the relevant list with the right stick (at least a few seconds of
scroll), then act on a row. Any "Interface action failed", ADDON_ACTION_BLOCKED or Lua error is a
FAIL: note the step. If one occurs, untick the setting and repeat to confirm the scroll
registration is the cause.

29. [E] **Item auction buy:** search gear, stick scroll the results, open an item's buy list, stick
    scroll it, select a row, Buyout. RECORD what appears with the BUYOUT_AUCTION popup: while it is
    up, does the stick still scroll, and does the camera turn? Confirm the buy. Expected: works,
    no errors. (AC13)
30. [E] **Commodity buy** through spec 006's dialog: stick scroll the results, open the commodity,
    buy a small quantity. Expected: works. (AC13)
31. [E] **Post:** Sell tab, stick scroll the sell list, post an auction. Expected: posts. (AC13)
32. [E] **Cancel:** Auctions tab, stick scroll the list, cancel an auction. Expected: cancels. (AC13)
33. [E] **Close with Escape** after stick scrolling, in each of the above tabs. Expected: closes, no
    blocked message. (AC13)
34. [N] Click a row with the mouse and press A on a row after a stick scroll. Expected: no
    errors. (AC13)

## K. Regression: Add picker (spec 020), robustness (AC9, AC12)

35. [E] `/sofa rings`, open the Add slice picker on a long tab. Tilt the right stick. Expected: the
    list scrolls, the camera does not turn, the hint shows on the thumb as in 0.8.1. Close it: the
    camera turns again. (AC9)
36. [E] Play a few minutes with mouse and keyboard only, open the AH and other windows. Expected:
    no Lua errors; behaviour unchanged. Specs 004, 006 and 020 still work with the feature on.
    (AC12)

## Useful commands

Read-only; mind the chat-focus caveat above.
- `/dump SmartNavigation.rightStickScrolling` : true while a registered, focused AH scrolls.
- `/dump SmartNavigation:GetActiveFrame()==AuctionHouseFrame` : true when the AH has controller focus.
- `/dump SmartNavigation:GetCurrentButton()` : the cursor's button (check which list it sits in).
- `/dump AuctionHouseFrame:IsShown()`
- If something fails, report the exact error text.
- Blizzard guard check (AC6): if Blizzard ever starts opting the AH in, `rightStickScrolling` would
  already be true on open and Sofabound shows no hint; that is not expected on this build.

## Reporting

Report per step: PASS / FAIL, plus the RECORD answers (steps 6, 9, 13, 17, 18, 24, 29) and any
error text.
