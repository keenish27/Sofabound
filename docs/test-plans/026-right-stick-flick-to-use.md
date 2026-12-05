# Test plan 026: Use a ring entry by flicking the right stick

Spec: docs/specs/026-right-stick-flick-to-use.md
Tasks: docs/tasks/026-right-stick-flick-to-use.md
Branch: spec/026-right-stick-flick-to-use
Client: WoW Forever, Interface 16001. Release under test: v0.9.2 (unreleased, flick notes added to it)

Automated checks: see the addon-tester report (luacheck, busted with 0 pending, TOC version 0.9.2 equals
the newest CHANGELOG heading, Interface 16001). The stubs can't show how the real client delivers the
stick direction keys, whether items, toys, pets and mounts work from the flick button, CVar load timing,
or taint. This run checks those.

## How to use this plan

- Mark each step **P**, **F**, **D** (deferred, say why) or **U** (untested). Never mark P for something
  you did not see. D and U are not passes.
- Keep `/console scriptErrors 1` on. **Pass means no Lua errors and no "Interface action failed" or
  blocked-action messages**, plus the stated result. "Interface action failed" shows once per load, so
  `/reload` before each try where it matters (every combat step, and A1, A4, A5).
- Known and accepted: now and then the game sends no event when you let go of the stick (mostly after
  rotating it). Then nothing is used and the ring stays open; flick again. Note how often it happens, but
  it isn't a failure unless it happens on most plain straight flicks.
- If something fails, write down the step ID, exact message, ring or flyout style, combat or not, and
  whether you did `/reload` since the install.

## Install

1. Delete the installed `Sofabound/` folder (and any older copy under a former folder name, and the
   `SofaboundProbe` test addon if it is still installed) from
   `/Applications/World of Warcraft/_forever_/Interface/AddOns/`, then copy the repo's `Sofabound/`
   folder in. Do not copy over it.
2. Log in and `/reload`. Note the value of `/dump C_CVar.GetCVarInfo("GamePadStickAxisButtons")`.

## Setup

- Use a controller. Have a ring with several filled slots covering: a spell you can cast on the spot, a
  harmless item, a toy, a pet (companion) and a mount, with some slots left empty. Know which slot is
  which (up, up-right, right, ...). Also a ring set to the **Flyout** style with a few entries (a spell
  and an item at least).
- Bind a ring (or put its macro on a bar slot) so a button opens it. Run the plan with the **Ring** style
  and repeat A1, A2 and B1 with **Flyout** (ring settings > Style).
- A target dummy or enemy for combat steps.
- To flick: open the ring, push the right stick toward an entry, let go (straight and quick, or held for a
  second).

## A. Riskiest first: using an entry, out of and in combat (AC12)

- **A1** (AC12) `/reload`. Out of combat, open the ring, flick toward a **spell** entry. Expected: the spell
  is cast once, the ring closes, the camera is not stuck. No errors or blocked/failed messages.
- **A2** (AC12) `/reload`. Same with an **item** entry. Expected: used once, ring closes.
- **A3** (AC12) Same with a **toy** entry. Expected: used once, ring closes.
- **A4** (AC12) `/reload`. **Pet**: flick toward the pet entry. Expected: the pet is summoned (or
  dismissed, as the ring's own tap does), once, ring closes, no errors. Repeat once more, to check it
  isn't summoned twice.
- **A5** (AC12) `/reload`. **Mount**, out of combat: flick toward the mount entry. Expected: you mount
  once, ring closes, no errors. Open the ring and flick it again while mounted: you dismount (out of
  combat) with no errors.
- **A6** (AC12) `/reload`, then enter combat. Open the ring and flick toward the **spell** entry. Expected:
  cast once, no errors, no blocked-action messages (combat).
- **A7** (AC12) `/reload`, enter combat. Flick toward the **item** entry (use an item that works in combat)
  and, in a separate opening, the **toy** entry if it can be used in combat. Expected: used once, no
  errors. Mark N/A for what the game refuses in combat on its own (note the message the game gives).
- **A8** (AC12) **Mount, dismount in combat**: mount up out of combat (any way), `/reload` (stay mounted
  if you can, else mount again), enter combat while mounted. Open the ring and flick toward the mount
  entry that is active. Expected: you dismount, once, no errors, no blocked-action messages. Jumping and
  abilities still work afterwards.
- **A9** (AC12) In combat, flick toward the **pet** entry. Expected: nothing breaks and no errors (the game
  may refuse a summon in combat; note any message).
- **A10** (AC12) Flyout style: flick a spell entry and an item entry, out of combat and in combat
  (`/reload` before each). Expected: used once, the flyout closes, no errors.
- **A11** (AC12) Combat flick **after combat starts with the ring already open**: open a ring out of
  combat, start combat, flick. Expected: works as in A6, or note what happens.

## B. Aim: diagonals, neighbours, holding, rotating (AC13)

- **B1** (AC13) Ring style. Flick **straight up**, straight right, straight down and straight left, one
  per ring opening, toward filled slots. Expected: each uses the slot you aimed at and **never the
  neighbouring diagonal**. Do each 3 times quickly and note any wrong slot.
- **B2** (AC13) Flick **diagonally** (up-right, up-left, down-left, down-right) toward filled diagonal
  slots, one per opening. Expected: the diagonal entry is used **once**, not two entries, and never a
  neighbour you didn't aim at. Repeat in combat (`/reload` first).
- **B3** (AC13) Hold the stick toward a slot (do not let go). Expected: the highlight shows that slot and
  stays on it as you hold. Let go: exactly that entry is used.
- **B4** (AC13) Rotate **without recentering**: hold up, rotate round to right at full tilt, hold for a
  second, and watch the highlight. Expected: nothing is used while the stick stays pushed. The highlight
  may sit one slot behind (known limit); note which slot it shows. Let go and note which entry is used:
  it must be the one the highlight showed (or nothing, if the release event was lost).
- **B5** (AC13) **Held, rotate, then tap.** Hold a direction (say up), rotate without recentering to
  another direction (say right), keep holding, and tap the ring's button (second tap). Expected: the
  highlight shows the **remembered aim** while you hold, but the tap uses the **live stick** (the slot the
  stick points at now), then the ring closes. Note both the highlight slot and the entry used.
- **B6** (AC13) A flick that doesn't fire (no event when you let go): the ring stays open and keeps
  highlighting the remembered slot; flicking again works. Note if you see it, and that the next flick
  worked.
- **B7** (AC13) The highlight while holding in the **Flyout** style: the flyout's highlight, tooltip and
  direction indicator show the slot that letting go uses.

## C. Empty slots, cancel (AC14)

- **C1** (AC14) Push toward an **empty** slot and let go. Expected: nothing is used, the ring **stays
  open**, the highlight follows again. Then flick toward a filled slot: it is used.
- **C2** (AC14) While showing an empty slot (holding toward it) the ring highlight shows no slot, and in
  Flyout style the indicator is greyed. Note what you see.
- **C3** (AC14) Hold the stick toward a filled slot and press **B** while holding. Expected: the ring
  closes. Let go of the stick: nothing is used, the camera turns normally.
- **C4** (AC14) In combat (`/reload`, enter combat), repeat C3. Expected: B closes it and nothing is
  used.

## D. The game setting and the option (AC16, AC1-AC4)

- **D1** (AC2, AC16) **Fresh login.** Make sure Sofabound's flick option is on. Set the setting by hand
  with `/run C_CVar.SetCVar("GamePadStickAxisButtons", "0")`, then fully log out to the character screen
  and in again (not just `/reload`). Run `/dump C_CVar.GetCVarInfo("GamePadStickAxisButtons")`.
  Expected: it reads "1" after login. Run `/dump SofaboundDB.flickCVarRestore`: expected "0".
- **D2** (AC2) Zoning: take a portal, an instance loading screen or a flight, then run the dump again.
  Expected: still "1".
- **D3** (AC2) **Already "1" before Sofabound**: turn the option off (E1), check the dump shows "0" and
  `SofaboundDB.flickCVarRestore` is nil. Then set `/run C_CVar.SetCVar("GamePadStickAxisButtons", "1")`
  yourself, turn the option back on, `/reload`. Expected: still "1" and `SofaboundDB.flickCVarRestore` is
  nil (nothing saved).
- **D4** (AC1) The options page (`/sofa settings`, Options > AddOns > Sofabound) has "Use ring entries by
  flicking the right stick" under the rings settings, checked by default on a fresh profile, with the
  tooltip text from the spec. The text matches Blizzard's style.
- **D5** (AC3) Changing the option in combat applies at the end of combat: only try this if the options
  page opens in combat for you (known failed-action issue, spec 015). Uncheck the option in combat, leave
  combat, then check the dump. Expected: back to the old value after combat ends. Mark N/A if you can't
  reach it.

## E. Turning it off and on (AC16)

- **E1** (AC16, AC3) Out of combat, with the setting at "1" from D1 (restore saved as "0"), uncheck "Use
  ring entries by flicking the right stick". Run `/dump C_CVar.GetCVar("GamePadStickAxisButtons")` and
  `/dump C_CVar.GetCVarInfo("GamePadStickAxisButtons")`. Expected: it is back to "0", and
  `SofaboundDB.flickCVarRestore` is nil. Open a ring and push the stick: nothing is used, the camera
  turns, no errors.
- **E2** (AC16, AC3) Check the option on again, `/reload`. Expected: the setting is "1" again and a flick
  works (A1).
- **E3** (AC16, AC3) With the option on and the setting "1" (restore "0"), turn **"Controller item rings"**
  off (the rings master switch). Expected: the setting goes back to "0", restore cleared; rings gone and
  no flick. Turn it on again: "1" again after `/reload` or at once, flicks work.
- **E4** (AC3) With the option on, set the setting to "0" yourself and `/reload`. Expected: Sofabound
  turns it on again ("1").
- **E5** (AC16) Log out fully with the option off, in again. Expected: the setting stays "0", the
  restore value is nil, nothing odd.

## F. The second tap and ordinary controls (AC15)

- **F1** (AC15) Out of combat and in combat (`/reload` first), open a ring, aim at a filled slot, tap the
  ring's button again. Expected: uses the slot and closes, as before.
- **F2** (AC15) Open a ring and tap its button with the stick centered. Expected: closes with nothing
  used.
- **F3** (AC15) After a flick used an entry, push the stick again without opening a ring. Expected: it only
  turns the camera, nothing is used and no ring appears.
- **F4** (AC15) With a ring open, walk with the left stick and jump (A). Expected: both work, the ring
  stays open (A closing it on release is spec 025's rule; note it as before).
- **F5** (AC15) With no ring open, the stick turns the camera, opens nothing, in the world, bags, game
  menu and with the gamepad cursor.
- **F6** (AC15) Open a ring and a second ring: the first closes. Press the stick direction after the ring
  closes by B or by state change (die, vehicle, pet battle if reachable): only the camera moves.

## G. Errors and docs, throughout

- **G1** (AC12) `/reload` before each of A1, A6 and A8. Record "none" if there were no Lua errors, failed
  actions or blocked-action popups across the whole plan.
- **G2** (AC17) Read the README's "New in 0.9.2" and its "Removing Sofabound" part, and the CHANGELOG
  0.9.2 entry. Expected: they describe flick-to-use, the option, and (README) how to turn the setting off
  before removing Sofabound. Note any wrong wording.

## Results

### 2026-12-05 extra checks, commit 7762007 (flick option on, setting "1")

- **Blizzard's gamepad spell flyout (new failure, F3)**: with a Blizzard flyout open from the gamepad
  action bar (opened with RT + LT + D-pad up), pushing the right stick closed it before a spell could be
  used. Pressing a trigger also closed it at once. Holding RT + LT after opening it and flicking right
  still closed it. Combat state not reported.
- **Sofabound ring with a trigger held** P: with a ring open, holding RT or LT and flicking still used
  the entry.

### 2026-12-05 report, commit 7762007 (retest after F1)

Reported as a summary, not step by step. Lua errors and failed/blocked-action messages weren't mentioned
either way.
- **Flick use** (A1, A2, A3, A6, A7, A10, and mounts in A5/A8): spells, mounts, items and toys were all
  used by a flick, in and out of combat, with both Ring and Flyout styles. Which mount steps (mount,
  dismount out of combat, dismount in combat, jumping afterwards) were each tried wasn't reported.
- **D steps**: "the dumps looked correct" (which D steps were run wasn't listed).
- **New failure (F2)**: after a cold start (game fully closed, then launched and logged in), the flick
  does nothing until `/reload`. Logging out and back in without closing the game also fixes it. Only the
  flick is affected: turning, walking and the camera all work. Whether the `SofaboundProbe` test addon
  was still installed at the time wasn't reported.
- Not mentioned, still untested: A4, A9, A11 (pets, ring open when combat starts), B, C, E, F, G.

### Retest after F1 (2026-12-02, fix for "flick doesn't use the entry")
A quick push now stores an aim even if the stick's first reading is weak, so these are **untested
again**, even where they passed before: all of **A** (A1 and A10 first), **B** (watch for a diagonal
using the slot next to the one aimed at), **C**, **E2**, and **F1** (the second tap must still work).
Also: a fast straight flick in each of the four directions uses that entry every time; a slow push
that stops before halfway and comes back uses nothing only if it never fired the key.


### 2026-12-02, commit c4c3660 (v0.9.2, unreleased)

- **Install 2**: `/dump C_CVar.GetCVarInfo("GamePadStickAxisButtons")` read value "1", default "0".
- **D4**: the option "Use ring entries by flicking the right stick" was present and checked (only presence
  and checked state reported; tooltip and wording not reported). U for the rest.
- **A1** F: Ring style, out of combat, flick toward a spell entry. Nothing was used. No Lua errors, failed
  or blocked-action messages.
- **A10** F (out of combat part): Flyout style, flick toward a spell entry. Nothing was used, the flyout
  stayed open after letting go of the stick. While the stick was held, the entry it pointed at was
  highlighted. No errors or messages. In-combat part untested.
- Unchecking and rechecking the option (no `/reload` reported) gave the same result: flick did nothing,
  whether the box was checked or not.
- **F1** P (out of combat part): aiming at an entry and pressing the ring's button again used it. In-combat
  part untested.
- All other steps untested.
