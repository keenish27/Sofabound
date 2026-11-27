# Test plan 008: Controller item ring (tap to open, tap to use)

Spec: docs/specs/008-controller-item-ring.md
Tasks: docs/tasks/008-controller-item-ring.md
Branch: spec/008-controller-item-ring
Client: WoW Forever, Interface 16001. Release under test: v0.6.0

Automated checks already passed: luacheck 0 warnings / 0 errors (33 files); busted 846
passing / 0 failures / 0 pending with the Blizzard export; TOC and CHANGELOG both 0.6.0.
This plan covers only what the client can show. Use a controller in gamepad mode unless a
step says otherwise.

Signal for taint or errors (taint.log isn't written on Forever): **no Lua error popups, no
"Interface action failed", no ADDON_ACTION_BLOCKED message**. Do not look for taint.log.

Tags: **[E]** essential, **[N]** nice-to-have. Steps marked **RECORD** need an exact answer
written down; several settle "Unverified" items from the task Records.

What you need:
- A character with 3-8 usable things: a food or water, a potion, a bandage or similar item,
  and an instant spell you know (plus a spell with a cast time for optional steps).
- A way to enter combat safely (a training dummy or a weak mob) and take a little damage.
- Controller with a right stick. Leave `ActionButtonUseKeyDown` set to whatever it is now;
  section H switches it.

## A. Install and setup

| # | Pri | Do | Expected | AC |
|---|---|---|---|---|
| A1 | E | Exit WoW. In `/Applications/World of Warcraft/_forever_/Interface/AddOns/` **delete** the `Couchcraft` folder, then copy the repo's `Couchcraft/` folder in (only that folder). | `AddOns/Couchcraft/` has the `.toc` plus `Util`, `Core`, `Version`, `TabCycler`, `ControllerUI`, `TabSwitch`, `TabSwitchWindows`, `AHBuyConfirm`, `RingMath`, `RingData`, `RingCommands`, `RingDisplay`, `Ring`, `Rings`, `Settings` `.lua`. | AC21 |
| A2 | E | Start the client with **no other addons enabled** and log in. | Login line shows v0.6.0. AddOns list: enabled, not "Out of date". No Lua popup. No "rings unavailable" message. | AC21 |
| A3 | E | `/console scriptErrors 1`, then `/reload`. | None of the following steps produce a Lua popup. | all |

## B. Slash commands and `/cc`

| # | Pri | Do | Expected | AC |
|---|---|---|---|---|
| B1 | E | **RECORD** Type `/cc help` (no other addons). | Couchcraft's help list, commands shown as `/cc <command>`, with one note that `/couchcraft` works too. If `/cc` does nothing or another addon/Blizzard command answers, `/cc` is taken: report what happened. | AC19 |
| B2 | E | `/couchcraft help`, `/cc version`, `/cc settings`, `/couchcraft settings`. | All run; settings opens the Couchcraft page; version prints 0.6.0. | AC19 |
| B3 | E | `/cc ring` and `/cc ring help`. | Ring usage lines (subcommands add, remove, list, clear, macro). | AC9 |
| B4 | E | `/cc ring list`. | "Ring 1 is empty..." style message; no error. | AC9, AC16 |
| B5 | E | `/cc ring add <food name>` (an item in your bags), `/cc ring add <spell name>`, then `/cc ring add` with a shift-clicked item link, a shift-clicked spell link, and `/cc ring add item:<id>`. Use the keyboard in chat. | Each prints "Added ... to Ring 1 (slice N)". Duplicates (repeat one) are refused with a message. | AC9 |
| B6 | E | **RECORD** Add a known spell by its name typed in all lower case, then try a spell you do **not** know. | Lower-case name either adds or says no match (report which). Unknown spell: refused, nothing saved. | AC9 |
| B7 | N | Add until the ring has 8, then add a 9th. Then `/cc ring list`. | 9th refused ("full"). List shows 8 lines with number, name, kind. | AC9 |
| B8 | E | `/cc ring remove 2`, `/cc ring list`. | Slice 2 gone, later slices moved up. | AC9 |
| B9 | N | `/cc ring 1 ADD <item>`, `/cc ring Food list`, `/cc ring Food! list`, `/cc ring Breakfast list`, `/cc ring Food Yum add bread`. | `ring 1 ADD` acts on ring 1. `Food list`: "Only ring 1 is available for now." `Food!` and `Breakfast`: the ID-rules message (1-8 letters or digits, no spaces). `Food Yum add bread`: usage plus "Ring IDs can't contain spaces." Nothing saved by any refusal (check with `/cc ring list`). | AC23 |
| B10 | E | Enter combat, then `/cc ring add <item>`, `/cc ring clear`, `/cc ring list`. | Add and clear: "Can't change rings in combat." `list` works. | AC9 |
| B11 | N | Out of combat: `/cc ring clear`, `/cc ring list`, then re-add 3-8 entries for the next sections. | "Ring 1 is now empty." then the list is empty; ring refilled. | AC9 |

## C. The macro

| # | Pri | Do | Expected | AC |
|---|---|---|---|---|
| C1 | E | **RECORD** `/cc ring macro` out of combat. | "The CC Ring 1 macro is on your cursor. Drop it on an action bar slot." The cursor holds a macro. Report any "unavailable", "couldn't create" or Lua error. | AC1 |
| C2 | E | **RECORD** Open the macro window (`/macro`, keyboard) and look at "CC Ring 1": the name (full 9 characters, not cut), the icon (question mark), the body. | Account (General) macros tab. Name `CC Ring 1` intact. Body is a `/click CouchcraftRing1 ...` line. Report the icon you see. | AC1 |
| C3 | E | **RECORD** Drop the macro on an action bar slot using the controller's gamepad action bar (the one you will tap). Check it stays on the slot. | The macro sits on the slot (this confirms `PickupMacro` works for a gamepad slot). Report if the cursor drop did not work and what you did instead. | AC1 |
| C4 | E | `/cc ring macro` a second time. | Macro reused, not duplicated (still one "CC Ring 1" in the list); message again. | AC1 |
| C5 | N | **RECORD** Which lookup path ran: in the macro window check that only one CC Ring 1 exists after C4. If a second one appeared, report it. | One macro only. (This tells us `GetMacroIndexByName` or the fallback scan works.) | AC1 |
| C6 | N | Optional: fill all account macro slots (120) with throwaway macros, run `/cc ring macro`. | "All account macro slots are full..." and nothing created. (Skip if too tedious; report as skipped.) | AC1 |
| C7 | N | Delete the CC Ring 1 macro, tap its slot, then `/cc ring macro`. | The tap does nothing, no error. The command recreates it. | AC1 |

## D. Opening, layout and aiming (out of combat)

| # | Pri | Do | Expected | AC |
|---|---|---|---|---|
| D1 | E | Ring with 8 entries. Tap the macro's action bar slot once with the controller. | Ring appears centered on screen with 8 evenly spaced slices, slice 1 at the top, going clockwise (use `/cc ring list` to match order). Nothing is used. | AC2 |
| D2 | E | Repeat with 1, 2, 3, 5 entries (remove and add). Close with B each time. | Slices evenly spaced, first at the top, clockwise. | AC2 |
| D3 | E | **RECORD** Push the right stick **up** and look at the highlight. | Slice 1 (top) highlights and its name shows in the center. If the **bottom** slice highlights instead, +y is down: report it (`RingMath.Y_SIGN` flips it). | AC3 |
| D4 | E | Push the right stick right, down, left, and diagonals. | The highlight follows the stick direction, each slice's name appears in the center. Left/right are not mirrored (clockwise: right of top is slice 2 with N>=4). | AC3 |
| D5 | E | **RECORD** Release the stick to center, then nudge it very slightly. | Centered: nothing highlighted, center empty (or a hint). Does the dead zone (0.5 of travel) feel too big or too small? Report. | AC3 |
| D6 | E | **RECORD** In a ring with 3-4 slices, point at each slice. Is the right stick (not the left) what drives it? | The right stick drives the ring; the left stick does not. If the highlight reacts to the wrong stick or nothing, the stick index lookup failed: report. | AC3 |
| D7 | E | **RECORD (AC17)** While the ring is open, move the right stick in a circle and watch the game world camera. | Report one of: "camera still turns" or "camera held still". Either passes. This result goes in CLAUDE.md "Confirmed in game". Also note whether the camera works normally again after the ring closes. | AC17 |
| D8 | E | **RECORD** Look at the look of the ring: background art, highlight art alignment (does the highlight sit on the slice with the icon, or offset?), icons inside the circle, background fits on screen. | Report: art present (wheel atlases) or plain dark circle; highlight aligned or offset (icons are at radius 104, highlight reference at 150); with 3, 5 slices does the wedge (made for 8 segments) look right or wrong; any part of the background cut off at the 320 px frame edge. | AC2, AC3 |
| D9 | E | Each slice: icon, bag count for items, cooldown swipe after using something. | Icon and count shown. Items with 0 in bags (put one in the ring then sell/use it up) are greyed. An unknown spell (after respec or low level) greyed. | AC8 |
| D10 | E | **RECORD** Use a spell or item with a real cooldown (not the 1.5 s GCD), then reopen the ring. | That slice is greyed with a cooldown swipe. Report if no swipe appears (secret cooldown). After the cooldown ends it returns to normal. | AC8 |
| D11 | N | Cast a quick spell and reopen during the global cooldown. | Slices are **not** greyed by the GCD alone. | AC8 |
| D12 | N | Use up the last of an item while the ring is open (second tap on it), reopen. | Slice greys, count 0; no Lua error. Selecting it gives the game's normal error. | AC8 |

## E. Using, closing, empty ring (out of combat)

| # | Pri | Do | Expected | AC |
|---|---|---|---|---|
| E1 | E | Tap the slot to open, aim at an item (food/water or bandage), tap the slot again. | The item is used (as from the bag) and the ring closes. | AC4 |
| E2 | E | Open, aim at an instant spell, tap again. | The spell casts (target rules from the game; a heal on yourself if no target). The ring closes. | AC4 |
| E3 | E | Open, aim at a spell with a cast time, tap again. | Casting starts; "Can't do that while moving" if you move. The ring closes. | AC4 |
| E4 | E | Open, leave the stick centered, tap again. | The ring closes, nothing used. | AC4 |
| E5 | E | **RECORD** Open, press **B**. Then press B again right away. | First B closes the ring, nothing used. After closing B does its normal job again (for example backs out of a menu). Report if the key-up of the closing B also triggered something in Blizzard's UI. | AC6 |
| E6 | E | **RECORD** Open the ring and press B (the ring must close and the game menu must not open), then open the game menu and press B. | PAD2 override beats Blizzard's gamepad B while the ring is open (the ring closes, not another action), and works normally afterwards. Report if B did something else while the ring was open. | AC6 |
| E7 | E | Remove all entries (`/cc ring clear`), tap the slot. | Chat: "Ring 1 is empty. Add items with /cc ring add." once per tap; no ring opens. | AC16 |
| E8 | N | Mouse: refill the ring, click the macro slot with the mouse (stick centered), click again. | First click opens, second closes (nothing used with stick centered). | AC4 |
| E9 | N | Put the macro on a second slot. Open from one slot, close/use from the other. | Works (same button). | AC4 |
| E10 | N | Open the ring, change the action bar page (trigger/paging), tap a slot that does not have the macro, then press B or tap another macro slot. | The ring stays open until B or another macro slot closes it; no error. | AC4, AC6 |
| E11 | N | Open the ring, then edit it with `/cc ring add ...` from chat. | The ring closes and rebuilds; new contents appear on the next open. | AC9 |

## F. Combat

Do these on a dummy or weak mob. Watch the chat window for "Interface action failed" and
ADDON_ACTION_BLOCKED, and for Lua popups, throughout.

| # | Pri | Do | Expected | AC |
|---|---|---|---|---|
| F1 | E | Enter combat. Tap the macro slot to open the ring. | The ring opens in combat. No "Interface action failed", no ADDON_ACTION_BLOCKED, no Lua error. | AC5 |
| F2 | E | In combat, aim at a potion/bandage and tap again. | The item is used, the ring closes. No errors. | AC5 |
| F3 | E | In combat, open, aim at an instant spell, tap again. | The spell casts. No errors. | AC5 |
| F4 | E | In combat, open, press B. | Closes, nothing used. B normal afterwards. | AC6 |
| F5 | E | In combat, open, center the stick, tap. | Closes, nothing used. | AC4, AC5 |
| F6 | E | **RECORD (AC14)** After using the ring in combat (F2/F3), press other action bar slots, use a bag item, open the Start-button wheel (Blizzard's), and switch tabs with LB/RB (open the bags or AH). | All still work in combat (bar slots fire, wheel opens, bag use works). No blocked-action message, no Lua error. Report any slot that stopped working. | AC14 |
| F7 | E | Open the ring out of combat, then get pulled into combat while it is open. | It stays open and usable; aim and tap works. | AC5 |
| F8 | E | **RECORD** In combat, with the ring open, use the cooldown slices: after F2/F3, reopen in combat and look at slices with cooldowns. | Report whether swipes show. If a slice with a known cooldown shows no swipe in combat (cooldowns are secret there), note it. The slice must not error. | AC8 |
| F9 | E | **RECORD** Die with the ring open (or open it in combat and let a mob kill you). | The ring closes at death via the state driver (even in combat). Report if it stayed. | AC11 |
| F10 | N | **RECORD** Open the ring in combat and mount a vehicle or enter a vehicle seat (quest vehicle), or start a pet battle if possible. | The ring closes. This verifies `[vehicleui]` and `[petbattle]` conditions are accepted by the state driver. If there is **no** Lua error at login and a vehicle does not close the ring, report. Skip with a reason if not testable. | AC11 |
| F11 | E | In combat, open the ring, then open the game menu (Esc) or the map. | Out-of-combat-only windows closing: the ring may stay open during combat; B or a second tap still close it. After combat ends (`PLAYER_REGEN_ENABLED`) a pending close is applied. Report. | AC11 |
| F12 | E | Out of combat, log out and back in once. | Ring starts closed; contents restored (`/cc ring list`). | AC10 |

## G. Auto-close (out of combat)

| # | Pri | Do | Expected | AC |
|---|---|---|---|---|
| G1 | E | Open the ring, then open the bags. | The ring closes within about 0.2 s. | AC11 |
| G2 | E | Repeat with: map, character panel, spellbook, game menu (Esc). | Each closes the ring. Report any that does not. | AC11 |
| G3 | E | **RECORD** Shift-click an item link into chat to pin its tooltip, or click a chat link so its tooltip stays, then open the ring. | The ring **does not** close because of the pinned tooltip. Report if it did. | AC11 |
| G4 | E | Open the ring and let a cinematic or movie start, if you have one handy (skip if none). | The ring closes. | AC11 |
| G5 | N | Open ring in combat, open bags, leave combat. | After combat, the ring closes (pending window). | AC11 |
| G6 | N | Open the ring and `/reload`. | After reload the ring is closed, contents restored. | AC10 |

## H. ActionButtonUseKeyDown and the gamepad action bar (AC13)

Set the CVar from chat with the keyboard. Use the **gamepad** action bar slot (the one
that sends a down and an up click). Verify with `/dump GetCVar("ActionButtonUseKeyDown")`.

| # | Pri | Do | Expected | AC |
|---|---|---|---|---|
| H1 | E | **RECORD** `/console ActionButtonUseKeyDown 1`. With a 4-entry ring, tap the macro slot once. | Exactly one toggle per tap: the ring opens (and does not open then immediately close or flicker). Tap again: it uses the slice / closes once. | AC13 |
| H2 | E | **RECORD** `/console ActionButtonUseKeyDown 0`, repeat H1. | Same: one toggle per tap. | AC13 |
| H3 | E | Repeat H1 and H2 using the **mouse** on the slot and a keyboard key if the macro is also bound. | One toggle per click. | AC13 |
| H4 | E | Repeat F1/F2 (combat use) with the CVar at 1 and at 0. | Works under both; no errors. | AC5, AC13 |
| H5 | E | Put the CVar back to your original value. | | |

Report: for each CVar value, whether a controller tap toggled once, twice (open+close), or
not at all.

## I. Settings and persistence

| # | Pri | Do | Expected | AC |
|---|---|---|---|---|
| I1 | E | Open Options -> AddOns -> Couchcraft (or `/cc settings`). | Checkbox "Controller item rings", ticked by default, tooltip "Tap a CC Ring macro on an action bar to open that ring." | AC12 |
| I2 | E | Untick it with a ring open (out of combat). | The ring closes. Tapping the macro slot then does nothing (no message, no ring). Macro and contents still exist. | AC12 |
| I3 | E | Tick it again, tap the slot. | Opens as before. | AC12 |
| I4 | N | In combat with the ring open, untick the box (keyboard). | The ring closes after combat ends; no error. | AC12 |
| I5 | E | Fill the ring (3+ entries), `/reload`, then `/cc ring list`; then log out fully and back in. | Contents unchanged after both. Ring closed on arrival. Icons fill in even if item data loads late; no Lua errors. | AC10 |
| I6 | E | Log in a second character. | Its ring is separate (empty), not the first character's. Account setting (checkbox) is shared. | AC10 |

## J. Bags and reagent bag

| # | Pri | Do | Expected | AC |
|---|---|---|---|---|
| J1 | E | **RECORD** `/dump NUM_BAG_SLOTS`. | A number (expected 4). Report the value. | AC9 |
| J2 | E | If you have a reagent bag slot, put a stackable item only in the reagent bag and `/cc ring add <its name>`. | Report whether the name is found. (Per the Record the reagent bag may be skipped by name lookup; adding by item link or `item:<id>` always works.) | AC9 |
| J3 | N | `/cc ring add` an item that is not cached (one you've never seen this session, by name). | Asks you to retry; no error. Retry works. | AC9 |

## K. Regression and mouse/keyboard

| # | Pri | Do | Expected | AC |
|---|---|---|---|---|
| K1 | E | Without placing the macro anywhere (or with rings off): play normally with the mouse and keyboard. | Nothing changes. | AC12 |
| K2 | E | Bumper tab cycling (LB/RB in bags, AH) and the AH Buy confirmation from 0.5.x. | Unchanged. | AC14 |
| K3 | E | Throughout: watch for Lua popups, "Interface action failed" and ADDON_ACTION_BLOCKED, especially after any combat use. | None appear. | AC5, AC14 |

## What to report

Pass/fail per step. For failures: what you saw and any error popup text. Mandatory answers
(from the RECORD steps):

- B1: is `/cc` free on Forever, with no other addons loaded?
- C1, C2, C3, C5: did `/cc ring macro` work; macro name intact at 9 characters; the icon seen;
  PickupMacro and the gamepad slot drop; one macro only after re-run.
- D3: does stick up highlight the top slice (+y = up)? D5/D6: dead zone feel; right stick used.
- D7: the camera result (turns or held) and whether it recovers (AC17; goes into CLAUDE.md).
- D8: art present or plain; highlight aligned; 8-segment art with fewer slices; edges.
- D10, F8: cooldown swipes visible out of and in combat (secret cooldowns).
- E5, E6: B closes and B afterwards; any Blizzard B action leaking.
- F6: action bar, bag use, Start-button wheel and LB/RB all fine after combat use.
- F9, F10: death close; vehicle/pet battle close (or skipped).
- G3: pinned tooltip did not close the ring.
- H1, H2: one toggle per tap for each CVar value.
- J1, J2: `NUM_BAG_SLOTS` value; reagent-bag item found by name.
- Steps skipped, with reason (e.g. no vehicle, no cinematic, no free macro slots to fill).

After the run, if D7 is recorded, add a line to CLAUDE.md "Confirmed in game" for spec 008
(camera result, B override, `/cc`, macro name length, gamepad action bar toggle).

## L. Post-build fixes (added 2026-11-27, all passed in game)
| # | Who | Steps | Expected |
|---|---|---|---|
| L1 | E | Open the ring, tap again with the stick centered; open, tap aimed at a slice; open, press B; open, press Escape. | Each closes the ring; the aimed tap also uses the item. |
| L2 | E | With the ring open, move the right stick, then move the left stick. | Camera stays still; the character still moves. |
| L3 | E | Use an item from the ring (and close with B) while still holding the right stick. | Camera doesn't jump; it turns again once the stick recenters or after about 0.5 s. |
| L4 | E | Repeat L1–L3 in combat. | Same, with no "Interface action failed" and no Lua errors; B works normally afterwards. |
| L5 | E | Open the ring, press Alt-Z twice. | No errors. |
