# Test plan 037: Minimap button that opens the ring editor

Spec: docs/specs/037-minimap-button.md
Tasks: docs/tasks/037-minimap-button.md
Branch: spec/037-minimap-button
Client: WoW Forever, Interface 16001. Release under test: 0.10.1

Automated: AC1-AC10 are covered (see `.claude/scripts/check.sh`). This plan covers AC11, which includes the accepted
combat risk (M2), and repeats a few of AC2-AC7 in the real client.

## How to use this plan

- Mark each step **P**, **F**, **D** (deferred, say why) or **U** (untested). Never mark P for something not seen.
- **ESSENTIAL** = minimum if short of time. **RECORD** = write down the exact result.
- Keep `/console scriptErrors 1` on. Watch for Lua errors, "Interface action failed" and blocked-action popups.
- "Interface action failed" shows once per load: **`/reload` before each step marked (reload)**.
- **Don't open the Options pages (`/sofa settings`) in combat.** Our page already gives a failed-action message there
  (a known, separate issue), which would spoil these results.
- On any failure write the step ID, the exact message, and whether you did `/reload` since install.

## Install

1. Delete the installed `Sofabound/` folder (and any older copy under a former name) from
   `/Applications/World of Warcraft/_forever_/Interface/AddOns/`, then copy the repo's `Sofabound/` in. Do not copy over it.
2. Remove any `SofaboundProbe` folder. Log in, `/reload`. Sofabound shows 0.10.1.
   Note where the minimap button first appears (B2).

## Setup

- Mouse and keyboard, plus the controller with Enable Gamepad UI (Beta) on.
- At least one ring with a slice, and "Controller item rings" ticked in `/sofa settings`.
- An ability to use, and enemies weak enough that you can stand in combat and use the mouse.

## A. Combat (AC11, the untested risk, do this first)

- **A1 ESSENTIAL (reload, RECORD)** `/reload` out of combat, get into combat, then **left-click** the button.
  Expected: red "Can't change rings in combat." at the top of the screen, nothing in chat, no editor. Use an ability:
  it casts.
- **A2 ESSENTIAL (RECORD)** Still in that combat, **drag** the button to another spot on the edge and let go. Then use
  an ability. Expected: it follows the mouse, stays where let go, the editor doesn't open, the ability casts.
- If A1 showed any error or failed-action message: `/reload`, get into combat again and do A2 alone, so we know whether
  dragging fails too.
- **A3** While in combat, `/reload`. Expected: the button is there, in the same place, with no errors.

**If anything in A fails**, record it and run `/fix-results 037`: the agreed fix is that the button ignores the mouse in
combat. Carry on with B-D.

## B. Look and tooltip (AC11)

- **B1 ESSENTIAL (RECORD, screenshot)** Look at the button. Expected: a round button on the minimap's edge in the same
  style as other addons' buttons (compare one, such as BagSmith's, if installed): gold ring, dark inside, the controller
  icon readable, whole and centred in the ring. It glows on mouse-over.
- **B2** Its starting spot (noted at install) is the upper left, clear of Blizzard's buttons. Drag it back there to judge.
- **B3 (RECORD)** Hover it at the upper left. Expected: a tooltip "Sofabound", "Click to open the ring editor.",
  "Drag to move this button.", opening down and to the left, away from the minimap. It goes when the mouse leaves.
  Then try it at the upper right and say if the tooltip covers anything it shouldn't (it always opens down and left).

## C. Click and drag (AC2, AC4, AC11)

- **C1 ESSENTIAL** Left-click: the ring editor opens, the settings page doesn't. Left-click again: it closes.
- **C2** Right-click and middle-click: nothing happens.
- **C3** In the editor press **Y** on a ring to start placing it, then left-click the button with the mouse. Expected:
  placing ends, the editor doesn't come back, no errors.
- **C4 ESSENTIAL** With the editor closed, drag the button all the way round the edge, then let go **while the mouse is on
  it**. Expected: the editor doesn't open (a drag isn't a click). While dragging, it keeps glowing and no tooltip shows.
- **C5** Drag and let go with the mouse far from the minimap (mid-screen). Expected: the button stays on the edge, stops
  following the mouse, and no longer looks pressed or glows.
- **C6 ESSENTIAL** Put it somewhere obvious and `/reload`: it's in the same place. If you can, log in on another character
  too: same place.

## D. Hide, show and the minimap itself (AC7, AC11)

Out of combat.

- **D1 ESSENTIAL** `/sofa settings`: "Minimap button" is ticked, with the tooltip "Show the Sofabound button on the
  minimap. Click it to open the ring editor." Untick it: the button goes at once. `/reload`: still gone. Tick it: it
  returns in the same place.
- **D2** Edit Mode: move the minimap elsewhere and change its size. The button moves and scales with it, stays on the
  edge, and dragging still follows the mouse correctly. Put the minimap back.
- **D3** Alt-Z (and the hide-minimap key, if you have one bound): the button goes and comes back with the minimap.
- **D4** Untick "Controller item rings", click the button: red "Controller item rings are turned off. Turn them on in
  /sofa settings.", nothing in chat. Tick it again.
- **D5** Use Blizzard's minimap as usual (hover, zoom, click to ping). With the controller, the D-pad cursor doesn't reach
  our button. No errors.

## After the test

If A1, A2 and the rest of AC11 pass, `/fix-results` should add to `docs/client-facts.md` (spec 037, M1 and M2): a plain
addon button that's a child of `Minimap` can be clicked and dragged out of and in combat with no taint, and the art file
IDs 136467, 136430 and 136477 show correctly.

## Results

### 2026-12-22, commit ac51f50 (0.10.1)
| Step | Result | Seen |
|---|---|---|
| A1-A3 | P | The accepted combat risk (M2): no problems reported |
| B1 | P | Screenshot: gold ring, dark inside, orange controller icon whole and centred, next to another addon's button |
| B2, B3 | P | |
| C1-C6 | P | |
| D1-D5 | P | |

The user reported a pass for every step, without details per step.
