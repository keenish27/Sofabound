# Test plan 022: Right-stick scrolling in the Communities window

Spec: docs/specs/022-communities-right-stick-scrolling.md
Tasks: docs/tasks/022-communities-right-stick-scrolling.md
Branch: spec/022-communities-right-stick-scrolling
Client: WoW Forever, Interface 16001. Release under test: v0.8.3

Automated checks already passed: luacheck 0 warnings / 0 errors (62 files); busted 2641 successes /
0 failures / 0 errors / 0 pending with the Blizzard export; TOC `## Version: 0.8.3` equals the newest
CHANGELOG heading; Interface 16001; all 28 `.lua` files are in the TOC; SavedVariables unchanged.
The stubs can't model the real client. This run checks what they can't: whether Blizzard accepts a
ScrollFrame and a ScrollingMessageFrame registered from addon code, whether the D-pad cursor stays
in step, drawing order of the hint, the Settings greying, a real 0.8.2 save upgrade, and taint.

Taint signal for every step: no "Interface action failed", no `ADDON_ACTION_BLOCKED` popup, no Lua
error. Keep `/console scriptErrors 1` on. If anything fails, note the step number and the exact text.

## In-game result (2026-11-29): APPROVED by the user
- Chat tab: the right stick scrolled guild chat (ScrollingMessageFrame registered from addon code)
  and the member list, with the D-pad working as expected.
- Roster tab: the right stick scrolled the member list, D-pad as expected.
- Guild benefits and guild info tabs: nothing scrollable on the user's guild, so the ScrollFrame
  targets (guild info text, MOTD) and the benefits/news lists were not exercised. MOTD stepper
  reachability (Part D) and applicants were not checked.
- Turning off the Communities switch, and turning off the master switch, each stopped stick
  scrolling in the Communities window.
- No "Interface action failed", no blocked-action message and no Lua errors.
- Not reported: the 0.8.2 save upgrade (Part A) and the hint. The user reported overall results,
  not each step one by one.

## Part A: Upgrade of a real 0.8.2 save (AC11). Do this first.

Needs your existing 0.8.2 install and saved variables (do not install 0.8.3 yet).
A1. On 0.8.2, open Options > AddOns > Sofabound. Untick "Auction House right-stick scrolling".
    `/reload`, confirm it is still off. Log out to the character screen (so the save is written).
A2. Install 0.8.3 per CLAUDE.md "Installing": delete the installed `Sofabound/` folder (and any older
    copy under a former folder name), copy the repo's `Sofabound/` in, nothing else. Log in.
    Expected: `/sofa` shows v0.8.3; no Lua error on login.
A3. Open Options > AddOns > Sofabound. Expected: "Right-stick scrolling" master is ticked;
    "Auction House" child is UNticked (carried over); "Communities" child is ticked. No old
    "Auction House right-stick scrolling" checkbox remains. (AC11, AC8)
A4. Open the Auction House on a controller. Expected: the right stick does NOT scroll the lists
    (camera turns as before). Open Communities (step C1): the right stick DOES scroll. (AC11, AC5)
A5. `/reload`, re-check A3. Expected: same states (the migration doesn't run again or undo itself).
A6. Optional fresh case: with the AH child still off, tick "Auction House", `/reload`. Expected:
    stays ticked, AH scrolls with the stick. (AC11)

## Part B: Settings page and greying (AC8)

B1. Options > AddOns > Sofabound. Expected order after "Auction House quantity picker": master
    "Right-stick scrolling", then children "Auction House", "Communities", all ticked by default
    (on a fresh profile, or after A6 re-ticking AH). Hover the master: tooltip "While using a
    controller, the right stick scrolls the list under the cursor (or the main list) in supported
    windows."
B2. Untick the master. Expected: both children grey out (not clickable) at once. Tick it again:
    children become usable, and keep their own states.
B3. With the master on, untick only "Communities". Expected: Communities no longer scrolls with
    the stick (camera turns instead); the AH still scrolls. Tick it again: Communities scrolls
    again at once, no `/reload` needed. Repeat the reverse with "Auction House". (AC5, AC8)
B4. Master off: neither window scrolls with the stick. Master on: both do again.
B5. Change a switch during combat (e.g. on a target dummy). Expected: no error; the change takes
    effect after combat ends. (AC6)

## Part C: Communities scrolling, per target (AC1, AC2, AC9)

Setup: controller active, master and Communities on, character in a guild with a long roster, a
long guild news list, a long message of the day (MOTD) and guild info text if you can set them (an
officer rank is needed to edit; otherwise use what exists). Open the window with the Communities
key (or the guild button). It has no open event, so the first scroll should work within about a
second of opening.

C1. Roster tab: tilt the right stick up and down with the cursor on a member row. Expected: the
    member list scrolls smoothly, the camera does not move. (AC1, AC9)
C2. Roster tab, cursor on the tab bar or somewhere not in a list. Tilt the stick. Expected: the
    member list (the main target) scrolls. (AC2)
C3. Chat tab: tilt the stick with the cursor not in the member list. Expected: the chat messages
    scroll (needs scrollback; talk or `/g` a few lines first). This is the first
    ScrollingMessageFrame registration from addon code. If nothing scrolls or an error appears,
    record it. (AC9)
C4. Chat tab, D-pad the cursor onto a row in the member list beside chat, tilt the stick.
    Expected: the member list scrolls, not the chat. Move the cursor out of it: chat scrolls
    again. (AC2, AC9)
C5. Guild Benefits tab: tilt the stick with the cursor off the lists. Expected: the perks list
    scrolls. Move the cursor into the rewards list: the rewards scroll. (AC2, AC9)
C6. Guild Info tab: stick with the cursor off the lists. Expected: the news list scrolls. Put the
    cursor on the guild info text area (if it can be reached): that text scrolls if long enough.
    This is the first ScrollFrame registration from addon code. (AC2, AC9)
C7. Guild Info, MOTD: see Part D.
C8. Left list (guild/community list): move the cursor onto an entry (needs 2+ clubs or enough
    entries to scroll; otherwise note "not enough entries"). Expected: the left list scrolls.
    (AC2, AC9)
C9. Applicants (officers with applicants only): open the applicant view (Recruitment, applicants).
    Expected: the applicant list scrolls with the stick. Otherwise record "not available". (AC2,
    AC9)
C10. Minimize the Communities window (if your client offers it). Expected: chat messages scroll.
    (AC2)
C11. Not in a guild/community (second character if available): open Communities on a finder view.
    Expected: no Lua error, no crash; the stick may do nothing. (AC13)
C12. Switch tabs with the bumpers several times, then stick-scroll on each. Expected: the main
    target follows the tab within about a second. (AC2)
C13. Open Communities and the Auction House both (AH at a banker/auctioneer, Communities via key).
    Scroll in each. Expected: each scrolls its own lists; no error. (AC13)

## Part D: MOTD and D-pad reachability (T3 carry note, AC2, AC7, AC9)

The MOTD scroll child is a SimpleHTML (GuildInfo.xml:175), so the MOTD target is picked by cursor
only if the D-pad cursor can reach its scroll bar's stepper buttons at all.
D1. Guild Info tab, MOTD box visible. Using only the D-pad, try to reach the MOTD area, and
    specifically the up/down stepper buttons of its scroll bar. Record: reachable yes/no, and what
    the cursor lands on instead.
D2. If reachable: with the cursor on a stepper (or anything inside the MOTD box), tilt the stick.
    Expected: the MOTD text scrolls, only when the MOTD is long enough (needs several lines; if
    you can't set a long one, record "MOTD too short"). Move away: the news list scrolls again.
D3. If NOT reachable: record that. Expected consequence: the MOTD can't be stick-scrolled; this is
    a known limit, not a failure, but report it so the spec can be revised.
D4. Hint (AC7): see step F2 for the MOTD thumb.

## Part E: D-pad, popups and interaction safety (AC10)

E1. Roster tab: stick-scroll the member list well down. Then press the D-pad up and down.
    Expected: the cursor moves onto member rows normally and stays in step with the rows (does
    not stick on a header or jump unexpectedly). Do the same after scrolling chat and news. (AC10)
E2. After a stick scroll, press A on a member row to open the member detail popup. Expected:
    opens, Escape closes it, no error. (AC10)
E3. After a stick scroll, open the Y "more actions" menu on a member. Expected: menu opens and
    works; close it. While a Blizzard gamepad dialog is up, the stick should not scroll
    Communities behind it. (AC10)
E4. Switch tabs with the bumpers after scrolling. Expected: works, no error. (AC10)
E5. Chat tab: focus the edit box, type a short message and send it; stick-scroll afterwards.
    Expected: typing and sending work, no taint message. (AC10)
E6. Close Communities with Escape (and with the window key). Expected: closes cleanly, no
    "blocked from an action only available to the Blizzard UI". Reopen it and scroll again: works
    on the second visit. (AC10, AC4)
E7. Open Communities, leave it open, walk into combat (target dummy). Expected: nothing breaks in
    combat; close the window during combat, leave combat, reopen. No error, and scrolling works
    again. (AC4, AC6)
E8. Mouse/keyboard check: switch to mouse and keyboard, use Communities with the mouse wheel and
    clicks. Expected: unchanged from before; the camera/stick play is unaffected. Then touch the
    controller again: scrolling works. (AC5, AC13)
E9. `/reload` with Communities open, then reopen it and scroll. Expected: works, no error.
    Check `/console scriptErrors` shows nothing on login, after zoning and after relogging. (AC13)

## Part F: The right-stick hint (AC7)

F1. With a scrollable target registered (roster) and the controller focused on Communities,
    expected: the right-stick hint icon is centred on that list's scroll bar thumb and not hidden
    behind Communities art. Switch tabs: the hint moves to the new target's thumb.
F2. MOTD: if the MOTD scroll bar thumb is hidden (short text), expected: no hint there. If the
    thumb is visible and the MOTD is the target, the hint sits on it.
F3. Chat with no scrollback: expected no hint (registered, nothing to scroll). Add scrollback:
    the hint appears on the chat scroll bar. Note where it sits (the chat bar is a sibling above
    the message frame).
F4. Open the chat box or another window so Communities loses controller focus: hint hides.

## Part G: Regression (AC13)

G1. AH: open the AH, stick-scroll browse results, D-pad onto rows, buy something cheap, close with
    Escape. Expected: same as 0.8.2, no error.
G2. Bumper tab switching in Communities and the AH (spec 004), the AH buy confirmation (006),
    list scroll bars and quantity picker (020): each works as before.
G3. Rings (controller item rings) still open and function.

## Report back

For each numbered step: pass / fail / not run (with the reason, for example "no officer rank",
"no applicants", "MOTD too short"). Explicitly answer: D1 (is the MOTD stepper reachable by D-pad),
C3 (chat ScrollingMessageFrame), C6 (guild info ScrollFrame), A3/A4 (upgrade of the AH-off save),
B2 (greying), and whether any "Interface action failed", `ADDON_ACTION_BLOCKED` or Lua error
appeared. If C3 or C6 fails or taints, the spec says that kind is dropped and the spec revised.
