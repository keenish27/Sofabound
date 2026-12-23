# Test plan 039: Flight list beside the flight map

Spec: docs/specs/039-flight-list.md (layout, texts and states: see its Design)
Tasks: docs/tasks/039-flight-list.md
Branch: spec/039-flight-list
Client: WoW Forever, Interface 16001. Release under test: 0.12.0

Automated: AC1-AC3, AC5-AC10, AC13 and AC14 are covered (`.claude/scripts/check.sh`), as far as stubs can show. This
plan covers AC4, AC11, AC12 and what the tests can't show.

**No combat step.** Combat starting with the map open (AC8, probe P5) is checked by unit tests only: a risk you
accepted on 2026-12-23. If it ever happens and goes wrong, report it.

## How to use this plan

- Mark each step **P**, **F**, **D** (deferred, say why) or **U** (untested). Never mark P for something not seen.
- Keep `/console scriptErrors 1` on. Watch for Lua errors, "Interface action failed" and blocked-action popups.
- "Interface action failed" shows once per load: **`/reload` before each step marked (reload)**.
- "Keys work normally" means: LB/RB targeting, abilities with LB/RB held, jump and the D-pad do what they did before.

## Install

Only when you ask for it. Delete the installed `Sofabound/` folder (and any older copy under a former name) from
`/Applications/World of Warcraft/_forever_/Interface/AddOns/`, then copy the repo's `Sofabound/` in. Do not copy over
it. Log in and `/reload`: Sofabound shows 0.12.0.

## Setup

Controller with Enable Gamepad UI (Beta) on, plus mouse and keyboard. A flight master, on a character with as many
flight points as you have, and some money (a wrong A spends it). An enemy to target and a mailbox after the flight.

## A. Flying and afterwards (do first; AC5, AC11)

- **A1 (reload)** Open the flight map and press **A at once**: only Blizzard's red "You are already there!". No flight.
- **A2 (reload)** Pick a flight with Down and press **A**: it takes that flight, the one with the lit row and Blizzard's
  arrow. The list closes with the map.
- **A3** While flying: no error or popup, and camera and keys behave as on any flight.
- **A4** After landing: cast something, use a **mailbox**, target with **LB and RB** and use abilities with each held.
  Keys work normally; no failed-action message.
- **A5 (reload)** Open the map, switch LB, RB five times, close with **B**, then do the checks of A4.
- **A6** Fly once more after going to the Map with LB, moving onto a point with the D-pad and pressing A (AC6).

## B. Focus, hidden UI and hand-over (AC7, AC14)

- **B1 (reload)** Bags open, then open the map. **LT/RT to the bags**: the list stays shown with no glow, arrow or
  prompts, and LB/RB and the D-pad are the bags'. **LT/RT back**: glow, arrow and prompts return, same row.
  Do it once in the List and once in the Map (the area stays). Close the map: keys work normally.
- **B2 (reload)** Map open, press View so it isn't focused. **Hold LB**, press View to focus the map again, let go, then
  close it with B. LB/RB targeting still works normally.
- **B3 (reload)** Map open, press **Alt-Z**. Probably the map closes for good (read in Blizzard's code, not seen): the
  list goes with it. Press Alt-Z again, then LB/RB and the D-pad work normally. **RECORD** if the map came back, and
  if so whether the list and its keys did too.
- **B4** Map open, `/sofa settings`: the window takes the controller, the list loses glow, arrow and prompts. Close
  the window: the list gets them back. Repeat with a Blizzard pop-up if one appears.
- **B5** In the Map, **hold Down and press RB**; in the List, **hold Down and press LB**. The area changes on letting go
  and nothing keeps moving. While held in the Map, Blizzard keeps stepping and the list follows.
- **B6** **Hold Down** in the List, then Up: one row, a short pause, then steady repeat. **RECORD** if hand-over or repeat
  speed feels wrong.

## C. List and map (AC1-AC4, AC6, AC13)

- **C1** The panel opens in the List on your current point, "You are here" in green. It lists exactly the points you can
  fly to from here, plus this one. Zones A to Z with gold headings, names A to Z within each.
- **C2** Move down through every row: headings are skipped, both ends stop, the row stays in view. Each time Blizzard
  shows its arrow, route and tooltip on that point, and **the row's price matches the tooltip's** (also for far flights).
  Left and Right do nothing.
- **C3** LB: glow, arrow and the list's footer go, the Map footer says **A Select, RB Flight List, B Close**. All four
  D-pad directions move on the map and the list's row follows. LB again does nothing.
- **C4** In the Map, go to the close X or a spot not in the list, if you can reach one: no row is lit and A is dimmed. RB
  returns to the last row and puts the cursor back on its point. RB again does nothing.
- **C5** A is dimmed on your current point, in both areas.
- **C6** Close with B and reopen: List, current point, same as C1.

## D. Look (AC12; screenshot the List and the Map)

- **D1** Metal frame, title "Flight List", clear of the map's close X, level with the map's top and not taller than it.
- **D2** In the List, the glow's bottom edge and the footer look as in the Settings window. With a short list, the
  footer looks right beside the map's lower half. The Map footer is fully on screen.
- **D3** The focus arrow doesn't cover a name's start, and the selected row's bar looks clean, with no bleed.
- **D4** A long name is cut with an ellipsis before its price (**U** if none is long enough).
- **D5** With more rows than fit (**U** if not): scroll bar shown, mouse wheel scrolls, the arrow goes when the row is
  out of view, and the next Up/Down scrolls back. A heading comes into view with its first point.
- **D6** Mouse clicks on the panel do nothing and don't reach the world behind it.
- **D7** With bags open beside the map: **RECORD** if the panel overlapping them is a problem.

## E. Setting, mouse and Gamepad UI off (AC9, AC10)

- **E1** Settings, Windows page: **Flight List** is ticked, lines up with Bumper Tab Switching and Right Stick Scrolling
  (not with their indented rows), and its description is fully on screen. Check with the D-pad and with the mouse.
- **E2** Map open, `/sofa settings`, untick it: the panel goes at once. Tick it: it returns. Untick, close, reopen the
  map: no panel and keys work normally. Defaults, These Settings (on Windows) ticks it again.
- **E3** Turn Gamepad UI off (reloads). Open the flight map: no panel, it works by mouse as before. Turn it back on.
- **E4** Gamepad UI on, open the map and hover and click a point with the mouse: Blizzard behaves as usual.

## Retest after fixes

Untested again, even where they passed before. Install the new build first: the version still says 0.12.0.

**F1 (LB/RB taken only once neither is held):**
- **B2 (reload)** as written, using **View**. Do it with LB and then with RB, in the List and in the Map. Targeting mode ends when you let
  go, before the map is closed. After closing it, LB/RB targeting works normally.
- **B2b (reload)** Map open, press View so it isn't focused. Hold LB, press View, **also press RB**, let go of LB, then RB. Then LB and RB
  switch areas with one press each. Close the map: keys work normally.
- **A5**, **B1** and **C3** again: LB/RB still switch areas, go to the bags and come back, and work normally afterwards.
- **B5** again: holding a D-pad direction while pressing LB or RB still switches on letting go.

**F2 (the list is in front while the map has focus).** `/reload` before the first step. No Lua error or failed-action message at any step.
- **B4** and **D7** with the **character window**: open the map, then the character window over the list. It covers the list while it has focus.
  LT/RT to the map: the whole list is in front (border, title, rows, prices, glow, arrow, prompts), with nothing showing through. LT/RT back:
  the character window covers it again. Do it in the List and in the Map.
- **F2a** Open and close the character window and the spellbook a few times with the map open, then LT/RT to the map: the list is still in front.
- **F2b** On "You are here", press **A**: the whole red "You are already there!" line is readable.
- **F2c** `/sofa settings`, then LT/RT to the map with it still open: Settings is cleanly in front of the list. Repeat with the **ring editor**.
- **F2d** With the character window open and the map focused, press LB: the Map footer under the map is complete and in front.
- **F2e** Close the map with the list in front, then open it again: in front again, looking as in C1. LB, then RB: still right.
- **B1** (bags), **D1-D3** and **D6** again: focus arrow above the border and glow, and clicks don't go through the panel.
- **C2** again: the tooltip stays in front of the list. **RECORD** if the panel covers Blizzard's yellow arrow at the map's right edge.
- **D5** again if you have enough flight points (**U** if not): the scroll bar is in front with the rest.
- No step for raid warnings: the list may cover part of one, a risk you accepted on 2026-12-23. Report it if it bothers you.

## Results

### 2026-12-23, version 0.12.0 (built at 3b1d5f0)
| Step | Result | Seen |
|---|---|---|
| A1-A6 | P | |
| B1 | P | |
| B2 | P, with a problem | Marked as passed, but targeting mode was stuck on afterwards, until LB/RB was pressed again. See F1 |
| B3 | P | Nothing was reported for the RECORD item |
| B4 | F | With the character window open and focused, it sits on top of the flight list and covers most of it (screenshot). See F2 |
| B5 | P | The area changed on letting go of LB/RB, and until then the held direction kept stepping through the list in the List and the map in the Map |
| B6 | P | One row on a tap, repeats while held, no rows missed |
| C1-C3, C5, C6 | P | |
| C4 | U | The user could only highlight points they can fly to, so nothing unlisted could be reached |
| D1-D3, D6 | P | |
| D4 | U | No name is long enough |
| D5 | U | Too few flight points to fill the list |
| D7 | P for bags, F for the character window | RECORD: bags open on the other side of the screen, no overlap. The character window does overlap: see F2 |
| E1-E4 | P | |

Not in the plan: with another window focused, no LT/RT icon shows under the flight map. Expected, and Blizzard's: `TaxiFrame` uses
`BasicFrameTemplateWithInset`, which has none of the jump hints that `FrameControlsManager:RefreshJumpHints` shows (from the export).

### 2026-12-23, version 0.12.0 (test for F2, `docs/tasks/039-flight-list/F2.md`)
| Step | Result | Seen |
|---|---|---|
| F2 test | P | Reported as a whole, with two screenshots. In DIALOG the whole list is in front of the character window; back in MEDIUM the character window covers it |
| F1 retests (A5, B1, B2, B2b, B5, C3) | U | Not reported |
| F2 second test | P | Reported as a whole. In HIGH at level 2000 the list was in front of the character window and the spellbook, and Sofabound's Settings window stayed in front of the list |

### 2026-12-23, version 0.12.0 (retest after F1 and F2, built at ddefefc)
| Step | Result | Seen |
|---|---|---|
| F1: A5, B1, B2, B2b, B5, C3 | P | |
| F2: B4 and D7 with the character window, F2a-F2e, B1, D1-D3, D6 | P | |
| C2 | P | Nothing was reported for the RECORD item (Blizzard's yellow arrow) |
| D5 | U | |
