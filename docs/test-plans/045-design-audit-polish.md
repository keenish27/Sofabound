# Test plan 045: Ring sounds and design audit polish

Spec: [045](../specs/045-design-audit-polish.md). Client: WoW Forever, Interface 16001. Release under test: 0.12.3.

Play with a controller. Mark each step **P**, **F** or **U** (not tried, say why). Never P for something you didn't
see or hear. Nothing in this plan has been seen working in game yet.

**In every step, a Lua error, "Interface action failed" or a blocked-action popup is a fail.** "Interface action
failed" shows only once per load, so `/reload` (out of combat) before each new combat try.

## Quick test

About 10 minutes.

**Setup.** Install only when you ask for it, with the game closed (see "Install" below). In game: Gamepad UI on, sound
effects on, `/console scriptErrors 1`. On your main character, have a **Ring**-style ring with a spell, some food and a
mount, and leave slots free. Add a second, **empty** ring (New Ring in `/sofa rings`). Put both on your action bar
(Y on the ring, then hold LT and press a bar button). Set Use Slices With to **Flick** (`/sofa settings`, Rings page).

**Critical**

1. `/reload`, start a fight, tap the full ring, sweep the right stick round, let go on the spell. You hear open, a tick for each slice and close; the spell casts; no error or "Interface action failed". (A1)
2. `/reload`, start a fight, tap the empty ring. Red text at the top says "Ring N is empty. Add slices with /sofa rings.", with no chat line, no editor and no error. (D1)

**Highly needed**

3. Out of combat, sweep fast round the ring, then do the same on the Start menu radial. Yours sounds like Blizzard's, not busier. (B3)
4. In combat, aim at the mount: its highlight is grey. Aim at the spell: normal highlight. (C1)
5. Change that ring's Style to Flyout, open it, aim and use a slice: no ring sounds. Change it back. (B5)
6. In `/sofa rings`, read the footer on the ring list, a filled slot, the Add Slice picker, a move and the Style list, then in Settings. Select, Back, Close and Cancel read well, and LB/RB and Y show only when they work. (E1-E5)
7. On a character with no rings, open `/sofa rings`: no Y and no LB/RB. Make one ring: Y appears, still no LB/RB. (E6, E7)

## Install

With the game closed, delete `Sofabound/` (and any copy under a former name) from
`/Applications/World of Warcraft/_forever_/Interface/AddOns/`, then copy the repo's `Sofabound/` in. Never copy over it.

## A. Sounds in combat (first: the risk you accepted on 2026-12-27)

Same setup as the Quick test. `/reload` before the fight; use an enemy that lasts long enough. **If any of these fails
with a blocked action, report the exact words: the sounds come out.**

| Step | What to do | Pass | AC |
|---|---|---|---|
| **A1** | In combat, tap the ring, sweep the stick, let go on the spell (Flick) | open, highlight and close sounds; the spell casts; no error | AC1, AC2, AC12 |
| **A2** | `/reload`, set Press A. In combat, tap, push, let go, press A | the same; the lit slice stays lit with no second tick | AC1, AC2, AC12 |
| **A3** | In combat, close an open ring with B, then open it and close it with a second tap | one close sound each time, not two, not none | AC1, AC12 |

## B. Sounds out of combat

| Step | What to do | Pass | AC |
|---|---|---|---|
| **B1** | Close an open ring each way: use a slice, B, second tap, hold and release LB, and `/sofa rings` with it open | one close sound each | AC1 |
| **B2** | Open a ring. Aim at a slice and hold, move to an empty slot, back to the center, then to the slice again | one tick on lighting, none while held, on the empty slot or the center; one more on return | AC2 |
| **B3** | Sweep fast round a full ring, then compare with the Start menu radial | like Blizzard's, not too busy | AC12 |
| **B4** | With two full rings on the bar, open one, then tap the other | one close and one open | AC1 |
| **B5** | Set that ring's Style (in the editor) to Flyout; open, aim, use, close. Then set it back | no radial sounds from the flyout or from changing Style | AC3, AC12 |
| **B6** | `/reload`, and wait without opening anything | no ring sounds | AC3 |
| **B7** | Turn off sound effects in the game's options and open a ring. Turn them back on | silent while off, no error | AC12 |
| **B8** | Open a ring, press Alt-Z twice | no error; note any sound you hear | AC12 |

## C. Grey highlight (Ring style)

| Step | What to do | Pass | AC |
|---|---|---|---|
| **C1** | In combat, aim at the mount, then at the spell | grey highlight on the greyed mount, normal on the spell; the greyed one still ticks | AC5, AC2 |
| **C2** | Press A. Out of combat, outdoors, light the mount, let go, and let an enemy attack you. Stay until combat ends | highlight turns grey when combat starts and normal when it ends, while still lit, with no new tick | AC5, AC12 |
| **C3** | Press A. Use a spell with a short cooldown, open the ring, light it, let go and wait | highlight goes from grey to normal when it's ready, while still lit | AC5 |

## D. Empty ring

| Step | What to do | Pass | AC |
|---|---|---|---|
| **D1** | `/reload`, start a fight, tap the empty ring twice | red text each time (a repeat flashes the same line), nothing in chat, no editor | AC6, AC12 |
| **D2** | Out of combat, tap the empty ring | the editor opens on that ring, no red text | AC6 |
| **D3** | `/sofa ring <its number> list` | the chat line reads "Ring N is empty. Add slices with /sofa rings." | AC7 |

## E. Footers

What each button does is as before (AC13): report any that changed. The four words are Blizzard's own, so **write down
any that read differently** from Select, Back, Close, Cancel.

| Step | Where | Footer should show | AC |
|---|---|---|---|
| **E1** | Editor, a ring card (two or more rings) | A Select, Y Place on Action Bar, LB/RB Ring, B Close. On New Ring: A New Ring, no Y | AC8, AC9 |
| **E2** | A filled slot; then an empty slot | A Move, X Remove, Y, LB/RB, B Back; empty: A Add, no X | AC8, AC9 |
| **E3** | Move a slice (A on a filled slot) | A Cancel on its own slot (Swap or Move to End elsewhere), B Cancel, nothing else | AC8, AC9 |
| **E4** | Add Slice picker; then the Style list | picker: A Add, LB/RB Category, B Back. List: A Select, B Cancel | AC8, AC9 |
| **E5** | `/sofa settings`: page list, a row, a choice list (A on Default Ring Style) | A Select, LB/RB Category, B Close; in rows B Back; list: A Select, B Cancel | AC8, AC9 |
| **E6** | A character with **no rings** (a new one; don't delete yours) | New Ring: A New Ring, B Close. No Y, no LB/RB. Settings button: A Select, B Back | AC8 |
| **E7** | Same character, make one ring | Y appears; no LB/RB; LB and RB do nothing. Make a second ring: LB/RB appears | AC8 |
| **E8** | On the empty ring, move to Clear | A Select is still there, greyed | AC8 |

## F. Wording and version

| Step | What to do | Pass | AC |
|---|---|---|---|
| **F1** | In the editor, press Y on a ring, then press A with no trigger held. B backs out | red text "Jump (A) can't be changed.", nothing placed | AC10 |
| **F2** | `/sofa help`, then `/sofa ring help` | "Sofabound:" on the first line only; commands read "/sofa ... - Verb ..."; `/sofa ring`'s line is "Manage your rings from chat (see /sofa ring help)" | AC11 |
| **F3** | First login after installing, or `/sofa new` | "Version 0.12.3" with "Ring Sounds", "Clearer Button Hints", "Tell Me if It Doesn't Work"; nothing cut off | release |
| **F4** | Look at the AddOns list | Sofabound 0.12.3 | release |

## After the test

Record the results in the spec's "Unproven client behavior" table. If A1-A3 pass, add to `docs/client-facts.md` that
sounds play from a ring's scripts in combat. The CurseForge description is updated by hand at release.

## Results

### 2026-12-27, 0.12.3 (branch `spec/045-design-audit-polish`, build `9c7e68a`)
The user ran the Quick test and reported each number as passed, with no other notes.

- **Quick test 1-7** **P**. These are short versions of A1, D1, B3, C1, B5, E1-E5, E6 and E7.
- **Everything else** **U**: not reported (A2, A3, B1, B2, B4, B6-B8, C2, C3, D2, D3, E8, F1-F4). So sounds in combat were
  only checked in the Flick setup: Press A, and closing with B or a second tap in combat, are untested.
