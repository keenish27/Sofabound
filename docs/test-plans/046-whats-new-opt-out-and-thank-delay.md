# Test plan 046: What's New opt-out and thank-you delay

Spec: [046](../specs/046-whats-new-opt-out-and-thank-delay.md). Client: WoW Forever, Interface 16001. Release under test: 0.12.3.

Play with a controller. Mark each step **P**, **F** or **U** (not tried, say why). Never P for something you didn't
see. Nothing in this plan has been seen working in game yet. X is the left face button (Square on PlayStation).

**In every step, a Lua error, "Interface action failed" or a blocked-action popup is a fail.** "Interface action
failed" shows only once per load, so `/reload` (out of combat) before each new combat try.

## Quick test

About 10 minutes, plus finding someone to buff you.

**Setup.** Install only when you ask for it, with the game closed (see "Install" below). In game: Gamepad UI on, sound
effects on, `/console scriptErrors 1`. You need **a second player** with a buff that lasts 5 minutes or more (Mark of the
Wild, Power Word: Fortitude, Arcane Intellect). Without one, mark steps 1 and 6 **U**.

**To make What's New open by itself** (used below as **RESET**): out of combat, with no window or ring open, type
`/run SofaboundDB.whatsNew={enabled=true}` and then `/reload`. About 2 seconds after the world appears, the window opens.
This only forgets that you saw the notes, and turns Show What's New back on.

**Critical**

1. `/sofa settings`, Social page: Thank Players for Buffs = Everyone, Thank-You Delay = 2 Seconds. Close, `/reload`, and have the player buff you. About 2 seconds later your emote thanks them by name, with no error. (A1)
2. RESET. Wait for the A and X icons, then press X. The box ticks with a sound, the window stays open, and X does nothing else. (B2)
3. Close with A, `/reload`, wait 10 seconds: it stays away. `/sofa new`: it opens with the box still ticked. (B5)

**Highly needed**

4. RESET again. As it appears, the box and Close are grey and clicking or pressing X does nothing for a second. (B1)
5. Look at it: the label is on one line with no "...", and the X icon is clear of the window's border and the box. (B6)
6. Set the delay to 3 Seconds, `/reload`, get buffed next to an enemy and attack at once. No thank-you, during or after the fight. (A2)
7. `/sofa settings`: set Thank Players for Buffs to Off. Thank-You Delay is grey and Down skips it. Other checkboxes look as before. (S1, S3)

## Install

With the game closed, delete `Sofabound/` (and any copy under a former name) from
`/Applications/World of Warcraft/_forever_/Interface/AddOns/`, then copy the repo's `Sofabound/` in. Never copy over it.

## A. Thank-you delay (first: unproven in game, D1 in the spec)

The same player is thanked once every 5 minutes. `/reload` clears that, so reload before each step.

| Step | What to do | Pass | AC |
|---|---|---|---|
| **A1** | Everyone, 2 Seconds. `/reload`, then have a player buff you, out of combat | the emote names them about 2 seconds after the buff, once; no blocked-action message or Lua error | AC15, AC8 |
| **A2** | 3 Seconds. `/reload`, get buffed next to an enemy and start a fight before the 3 seconds pass | no thank-you, then or after the fight | AC10 |
| **A3** | No Delay. `/reload`, get buffed | the emote comes at once | AC8 |
| **A4** | Random. `/reload`, get buffed. Repeat once or twice | each comes 1 to 3 seconds after the buff | AC8 |
| **A5** | 2 Seconds, two buffers if you have them: both buff you at about the same time | each is thanked once, by name | AC11 |
| **A6** | Optional. 3 Seconds, set your hearthstone casting and get buffed just before the loading screen | no thank-you after you arrive | AC10 |

## B. What's New opened by itself (X is unproven there, D2 in the spec)

| Step | What to do | Pass | AC |
|---|---|---|---|
| **B1** | RESET. As the window appears, press X again and again, and click the box and Close | grey box and Close, no X or A icon; nothing changes or closes. A second after you stop, both work and the icons show | AC4 |
| **B2** | With the icons showing, press X | the box ticks with a sound, the window stays open, your X action doesn't happen | AC2 |
| **B3** | Press X again, then click the box, then click its label | it unticks, ticks and unticks, each with its sound. Leave it **ticked** | AC2 |
| **B4** | Start a fight while it's open (walk into an enemy), and finish it | the window closes and doesn't come back | AC3 |
| **B5** | `/reload` and wait 10 seconds. Then `/sofa new`; close; then Open What's New on the settings' General page | it stays away by itself; both ways open it, ticked, with no grey wait. Show What's New is off in Settings | AC1-AC4 |
| **B6** | Look at the window | box in the bottom left, label on one line, hover band around box and label, X icon clear of the border and box, Close at bottom right | AC6, look |
| **B7** | RESET. Wait for the icons, don't tick, start a fight and finish it | the window closes, then comes back after the fight | AC3 |

The grey wait in B1 is short: also check that the greyed tick is readable, by ticking, then `/sofa new` (not grey) and
comparing. A grey **ticked** box can't show by itself, since a ticked box keeps the window away.

## C. Buttons, focus and going back

| Step | What to do | Pass | AC |
|---|---|---|---|
| **C1** | `/sofa new`, open your bags, move focus between them with LT/RT | the X icon hides and shows with Close's A icon; the box and label don't move; X does its usual thing without focus and toggles again with it | AC5 |
| **C2** | Open from Settings' button, press X, then B. Repeat, closing with A, then with Close | it goes back to Settings each time, and Show What's New matches the box | AC2, AC6 |
| **C3** | With the box ticked, use Defaults on the settings' General page, then `/sofa new` | the box is clear | AC1 |

## S. Settings

| Step | What to do | Pass | AC |
|---|---|---|---|
| **S1** | Social page, Thank Players for Buffs = Off | Thank-You Delay is grey, keeps its value, and Down skips it | AC13 |
| **S2** | Set it to Everyone, open the delay's list, hover its tooltip | five choices (No Delay, 1, 2, 3 Seconds, Random), fully inside the window; "Random:" in white, nothing cut off | AC13 |
| **S3** | Look at and toggle a few checkboxes on other pages | they look and act as before | AC7 |
| **S4** | Switch between Rings and Social with LB/RB, then point the mouse at row 2 of each | only that page's select shows, with its own list | AC13 |
| **S5** | Pick Random, Social page's Defaults (also try it while greyed) | the delay reads 2 Seconds | AC9, AC13 |

## V. Version and notes

| Step | What to do | Pass | AC |
|---|---|---|---|
| **V1** | `/sofa new`, scroll to the end | "Version 0.12.3", a "Thank-You Delay" note, nothing cut off | AC14 |

## After the test

Record the results in the spec's "Unproven client behavior" table. If A1 passes, add to `docs/client-facts.md` that
`PerformEmote` with a name works from a `C_Timer` callback; if B2 passes, that X works in a window that opened by itself.

## Results

### 2026-12-28, 0.12.3 (branch `spec/046-whats-new-opt-out-and-thank-delay`, build `4fafefb`)
The user ran the Quick test and reported 1-7 as passed, except that they couldn't test being buffed during combat.

- **Quick test 1-5 and 7** **P**. These are short versions of A1, B2, B5, B1, B6, S1 and S3.
- **Quick test 6 (A2)** **U**: no chance to be buffed around a fight. **Risk accepted by the user, 2026-12-28**; they'll report
  back if anything is wrong.
- **Everything else** **U**: not reported (A3-A6, B3, B4, B7, C1-C3, S2, S4, S5, V1).
