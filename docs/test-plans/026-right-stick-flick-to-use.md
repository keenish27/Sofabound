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
   `SofaboundProbe` test addon if it is still installed; after F3 it's no longer needed for this plan) from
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
- **B4** (AC13; changed 2026-12-05, F4) Rotate **without recentering**: hold up, rotate round to right at
  full tilt, hold for a second, and watch the highlight. Expected: nothing is used while the stick stays
  pushed, and the highlight passes through up-right and **stops on right** (at full tilt it follows the
  keys held: sides and corners). Let go: the entry the highlight showed is used (or nothing, if the
  release event was lost). At part tilt the highlight may still sit one slot behind (known limit).
- **B5** (AC13) **Held, rotate, then tap.** Hold a direction (say up), rotate without recentering to
  another direction (say right), keep holding, and tap the ring's button (second tap). Expected: the
  highlight shows the **remembered aim** while you hold, but the tap uses the **live stick** (the slot the
  stick points at now), then the ring closes. Note both the highlight slot and the entry used.
- **B6** (AC13; changed 2026-12-05, F4/F5) A flick that doesn't fire (no event when you let go): the ring
  stays open and keeps highlighting the remembered slot. It should now be rare (one button per stick
  key, F5). After one, a key may stay counted as held, so the next flick can also use nothing: press B
  (or tap) and open the ring again. Note how often you see it, and what the next flick did.
- **B7** (AC13) The highlight while holding in the **Flyout** style: the flyout's highlight, tooltip and
  direction indicator show the slot that letting go uses.
- **B8** (AC13; added 2026-12-05, F4/F5) **Rolling the stick round the edge**, Ring style, all 8 slots
  filled with harmless entries. Push up to the edge and roll one full turn at full tilt, watching the
  highlight; keep holding, press B. Do it slowly clockwise, slowly counter-clockwise, and fast (a turn in
  about half a second) each way. Expected: the highlight visits **every** slot, sides and corners, and
  nothing is used while you roll. Note any slot skipped.
- **B9** (AC13; added 2026-12-05, F4/F5) **Roll and let go**: push to the edge, roll about a quarter turn
  and let go, 5 times ending on a **corner** and 5 ending on a **side**. Expected: each time the entry the
  highlight showed just before you let go is used, once (nothing used should be rare).
- **B10** (AC13; added 2026-12-05, F4/F5) **Half tilt**: as B8 but without reaching the edge, 2 turns.
  Expected: **nothing is used while you roll** and the ring stays open (it used a slot mid-roll before
  the fix). The highlight may lag a slot behind at half tilt (known limit). Press B to close.
- **B11** (AC13; added 2026-12-05, F4) **Corner flick aimed close to a side**: flick toward up-right but
  closer to up than the middle of the corner (about a third of the way from up to right), straight out
  and back, 10 times; then the same toward down-left aimed close to left. Expected: the **corner** entry
  is used every time. If a side entry is used instead, note how many times: the "far out" cut-off
  (`Ring.FLICK_FAR`, 0.8) would need raising.

## C. Empty slots, cancel (AC14)

- **C1** (AC14) Push toward an **empty** slot and let go. Expected: nothing is used, the ring **stays
  open**, the highlight follows again. Then flick toward a filled slot: it is used.
- **C2** (AC14) While showing an empty slot (holding toward it) the ring highlight shows no slot, and in
  Flyout style the indicator is greyed. Note what you see.
- **C3** (AC14) Hold the stick toward a filled slot and press **B** while holding. Expected: the ring
  closes. Let go of the stick: nothing is used, the camera turns normally.
- **C4** (AC14) In combat (`/reload`, enter combat), repeat C3. Expected: B closes it and nothing is
  used.

## D. The game setting and the option (AC16, AC1-AC4; rewritten 2026-12-05 for F3)

Since F3 the setting (`GamePadStickAxisButtons`) is "1" **only while a Sofabound ring or flyout is open**,
and back to your own value when it closes. The dump used below:
`/dump C_CVar.GetCVar("GamePadStickAxisButtons"), SofaboundDB.flickCVarRestore`

- **D1** (AC2, AC16) **Cold start.** Flick option on, ring closed, setting "0". Fully close the game,
  launch it and log in, **no `/reload`**. Dump: expected `"0"`, `nil`. Open a ring and flick toward a
  filled entry: expected it's used once (the first ring of this session). Dump again: `"0"`, `nil`.
- **D2** (AC2, AC3) **While open.** Open a ring and, while it's open, run the dump with a macro or a
  keybind if you can (or note "can't check while open"). Expected `"1"`, `"0"`. Close it with B and dump:
  `"0"`, `nil`. Zoning (portal, instance, flight) with no ring open: still `"0"`, `nil`.
- **D3** (AC2) **Already "1" before Sofabound**: `/run C_CVar.SetCVar("GamePadStickAxisButtons","1")`
  with no ring open. Open a ring, flick an entry (expected: used), close. Dump: `"1"`, `nil` (your "1" is
  kept, nothing saved). Then, with it still "1", **fully close the game**, launch, log in (no `/reload`)
  and flick the first ring: expected used once; dump `"1"`, `nil`. Then set it back with
  `/run C_CVar.SetCVar("GamePadStickAxisButtons","0")`.
- **D4** (AC1) The options page (`/sofa settings`, Options > AddOns > Sofabound) has "Use ring entries by
  flicking the right stick" under the rings settings, checked by default on a fresh profile, with the
  tooltip text from the spec. The text matches Blizzard's style.
- **D5** (AC3) Changing the option in combat applies at the end of combat: only try this if the options
  page opens in combat for you (known failed-action issue, spec 015). Uncheck the option in combat, leave
  combat, open a ring and flick: nothing is used. Mark N/A if you can't reach it.
- **D6** (AC3, AC16) **Every close ends with the setting back.** Out of combat, dump after each: (a) B;
  (b) the ring's button again (second tap, centered and aimed); (c) a flick that uses an entry;
  (d) open, Alt-Z, B, Alt-Z again; (e) opening a second ring (dump after closing that one too);
  (f) death or a vehicle with a ring open, if reachable. Expected each time: `"0"`, `nil`.
- **D7** (AC3, AC16) **`/reload` with a ring open**: open a ring, `/reload`. After the reload, dump:
  `"0"`, `nil`. Then the same with a **logout** to the character screen and back in. Expected the same.

## E. Turning it off and on (AC16; rewritten 2026-12-05 for F3)

- **E1** (AC16, AC3) Out of combat, uncheck "Use ring entries by flicking the right stick". Dump: `"0"`,
  `nil`. Open a ring and push the stick: nothing is used, the camera turns, no errors; close it, dump:
  still `"0"`, `nil`.
- **E2** (AC16) Check the option on again (no `/reload` needed). Open a ring and flick: used (A1).
- **E3** (AC16, AC3) Turn **"Controller item rings"** off (the rings master switch): rings gone and no
  flick; dump `"0"`, `nil`. Turn it on again: flicks work.
- **E4** (AC3) Open a ring, uncheck the flick option while it's open if the options page can be reached
  (otherwise mark N/A), close the ring. Dump: `"0"`, `nil`.
- **E5** (AC16) Log out fully with the option off, in again. Expected: `"0"`, `nil`, nothing odd.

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

### 2026-12-05 report, commit 2617080 (retest after F4 and F5)

- **Retest after F4 and F5** (all 6 items below, including B11): **P**. The user reports every scenario
  passed. F4 and F5 confirmed. Nothing new reported.

### 2026-12-05 report, commit c166fa2 (retest after F3)

- **Retest after F3** (all 8 items below): **P**. The user reports every step passed and things work as
  expected. F3 confirmed; F2 (cold start) confirmed by item 1, with F3's fix instead of F2's.
- **New, F4** (seen while rolling the stick round the edge, that is rotating it at full tilt without
  recentering): corner (diagonal) entries are sometimes missed. The user rates this the more important
  of the two. Ring or flyout style, combat state and whether "missed" means the highlight skipped the
  corner or the corner wasn't used weren't reported; the F4 probe records them.
- **New, F5** (also while rolling): the flick sometimes doesn't use anything. Not yet known whether this
  is the accepted "no event when you let go" limit (How to use this plan) or something else.

### 2026-12-05 probe for F4 and F5, commit c166fa2 (SofaboundProbe rev 8)

Out of combat, Ring and Flyout style. F4-1 to F4-4 and F5-1, F5-2 in `F4.md`'s probe table. Seen:
rolling skips the **side** slots (user: "it missed the straight pieces"), clockwise and counter-clockwise,
slow and fast; at half tilt the ring kept using a slot mid-roll; letting go after a roll often used
nothing, the same in Flyout and Ring style. Details, counts and the causes are in `F4.md` and `F5.md`.

### Retest after F4 and F5 (2026-12-05: one flick button per stick key; aim from the keys held at full tilt; passed, see above)
Install the `[026 F4 F5]` commit on `spec/026-right-stick-flick-to-use`. Keep `SofaboundProbe` installed
only if you want to compare; otherwise remove it (it hooks the old `SofaboundRing_Flick` button, which no
longer exists, and reports `flick-button=missing`). These steps are untested again, even where they
passed before. Safety first; `/reload` before each combat step.
1. **Combat safety:** A1, A6, A7, A10, A11 (use by flick out of and in combat, Ring and Flyout style, no
   errors or failed actions), and B2 in combat.
2. **Pets and mounts by flick:** A4, A5 (out of combat), A8 (dismount in combat), A9 (pet in combat).
   Also A2, A3 (item, toy).
3. **Rolling:** B8 (slow and fast, both ways), B9 (roll and let go, corners and sides), B10 (half tilt),
   in Ring style; then B8 once and B9 three times in **Flyout** style.
4. **Straight and diagonal flicks:** B1, B2, B3, B4 (changed), B5, B6 (changed), B7, and B11 (corner flick
   aimed close to a side).
5. C (all), F1 (second tap), F2-F6.
6. Known limits, not failures: at half tilt the highlight can sit a slot behind; a stick already pushed as
   the ring opens does nothing.

### Retest after F3 (2026-12-05, setting on only while a ring is open; passed, see above)
Install the F3 commit (`[026 F3] ...` on `spec/026-right-stick-flick-to-use`), not `wip/026-f2`. These
steps are untested again, even where they passed before. Safety first; `/reload` before each combat step.
1. **Cold start, first flick:** D1 (no `/reload` before it). Also confirms F2.
2. **Blizzard's gamepad spell flyout with the ring closed**, out of combat and (after `/reload`) in combat:
   aim it with the right stick and cast from it. Expected: it stays open and casts; the camera turns
   normally between tries. Walk and jump in between. No errors or failed actions.
3. A1, A6, A10 (out of and in combat as written).
4. B (all), C (all).
5. D (all, rewritten; D3 now includes a cold start with your own "1"), D4 also checks the new tooltip
   ("…while a ring or flyout is open"), especially **D6** (every close path ends with "0": B, second tap, use, Alt-Z,
   another ring, death or vehicle if reachable) and **D7** (`/reload` and logout with a ring open).
6. E (all, rewritten).
7. F1–F6.
8. Known limit, not a failure: a stick already pushed as the ring opens does nothing; let go and push
   again (user accepted 2026-12-05). Note if a push right **after** the ring appears is ever missed.
Afterwards the `SofaboundProbe` test addon can be removed (delete its installed folder, and
`../SofaboundProbe/` next to the repo if no longer needed).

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
