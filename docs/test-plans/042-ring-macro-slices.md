# Test plan 042: Macro slices in rings

**Replaced by [test plan 043](043-press-a-to-use.md), which covers specs 042 and 043 together. Don't run this one:
it's kept as history, and its second-tap and Use Slices With steps no longer match the addon.**

Spec: docs/specs/042-ring-macro-slices.md (behavior, texts and layout: see Behavior and Design)
Tasks: docs/tasks/042-ring-macro-slices.md
Branch: spec/042-ring-macro-slices
Client: WoW Forever, Interface 16001. Release under test: 0.12.1

Automated: `.claude/scripts/check.sh` covers AC1-AC11 as far as stubs can show. **Running a macro by flick has
never been seen in game (M1, M2, M3, M5), nor what you can do to macros in combat (M4).** You accepted that on
2026-12-24: do A first.

## How to use this plan

- Mark each step **P**, **F**, **D** (deferred, say why) or **U** (untested). Never mark P for something not seen.
- Keep `/console scriptErrors 1` on. Any Lua error, "Interface action failed" or blocked-action popup is a fail.
- Controller with Enable Gamepad UI (Beta) on. Mouse and keyboard for typing macros and dragging.
- **Flick**: tap the ring's button, push the right stick toward the slice, let go of the stick.
  **Second tap**: keep the stick held on the slice and press the ring's button again.

## Install and setup

Only when you ask for it, **with the game closed**. Delete the installed `Sofabound/` folder (and any older copy
under a former name) from `/Applications/World of Warcraft/_forever_/Interface/AddOns/`, then copy the repo's
`Sofabound/` in. Do not copy over it.

- **S1 (What's New, AC13).** Log in. Pass: What's New opens once by itself with version 0.12.1 and three notes about
  macros, saying they need a flick; nothing is cut off. Close it, `/reload`. Pass: it doesn't open again.
- **S2** If you have **no macros of your own** (or a character with none), first do C3's empty-tab check.
- **S3** Settings, Rings: Use Slices With on **Flick or Tap**.
- **S4** In the Macro window make these, all with the question-mark icon. "Spell" is one you can cast on yourself
  at any time. The emote line in chat tells you which macro ran.

| Name | List | Text (one line each, split at `;`) | Ran if you see |
|---|---|---|---|
| `SBTest` | General | `#showtooltip Your Spell` ; `/cast Your Spell` ; `/nod` | cast and nod |
| `SBSame` | General | `/cheer` | cheer |
| `SBSame` | Character | `/wave` | wave |
| `123` | General | `/bow` | bow |

- **S5** `/reload`. `/sofa rings`, New Ring, add all four from the **Macros** tab. Press Y on the ring and place it
  on your gamepad bar.

## A. Flick runs a macro (M1, M2, M3, M5; AC7, AC12)

**Before each of A1 to A5: `/reload`, and do not open the Macro window after it.**
Always `/reload` out of combat, and only then start the fight: macro slices can't update until combat ends, so a
`/reload` in combat can leave them greyed and look like a failure.

- **A1** (M3) Open the ring and look. Pass: each slice has its name; the two `SBSame` end in "(General)" and
  "(Character)"; `SBTest` shows the spell's icon, not greyed. **RECORD** what `SBTest` shows if it's a question mark.
- **A2** (M1, M5 by name) Out of combat, flick `SBTest`. Pass: the ring closes, the spell casts and you nod.
- **A3** (M2) In combat, flick `SBTest`. Pass: as A2.
- **A4** (by index) Flick `SBSame (General)`: cheer only. `/reload`, then `SBSame (Character)`: wave only.
- **A5** (by index, number name) Flick `123`: bow only. Then flick `123` and `SBSame (Character)` again **in combat**, each after
  its own `/reload` out of combat.

**If anything in A fails** (nothing runs, the wrong macro runs, an error or popup): note which steps, then follow the
spec's "In-game test" to find the cause. **If only A2/A3 fail and A4/A5 pass, only M5 failed: the fix is to always
use the index.**

## B. Macros changed in combat (M4). A question, not a pass or fail, except for errors

Fight something weak with the ring on your bar. **RECORD** each answer.

- **B1** Open the Macro window (can you?). Change `SBTest`'s `/nod` to `/cry`. Allowed? Flick `SBTest`: nod or cry?
- **B2** Make a new General macro `AAA` with `/point` (it sorts first, so numbers shift). Allowed? Flick `SBSame
  (General)`, `SBSame (Character)` and `123`: what does each run? A different macro here is the accepted risk.
- **B3** Delete `AAA`. Allowed? Flick the same three. Then rename `123` to `456`. Allowed? Flick that slice: what runs,
  and does it look greyed? Rename it back.
- **B4** Leave combat and flick all four. **Pass:** each runs its own current text. Delete `AAA` if it's still there,
  and set `SBTest` back to `/nod`. A ring left open may close as combat ends: that's expected.

## C. Picker and tabs (AC1, AC2, AC4, AC5)

- **C1** A on an empty slot. LB/RB through the tabs: Items to Emotes, then **Macros** last, no wrap, RB dimmed there.
  Click a few with the mouse. Pass: nine tabs and both LB/RB icons fit, look sharp and don't overlap.
- **C2** On Macros: tooltip and header read "Macros". Rows are sorted by name; your General and Character macros are
  there; ones in the ring are greyed "In Ring", and A on one says so in red.
- **C3** Note: "Macros that open a ring aren't listed. To use a macro, flick the right stick toward it." With Tap
  Only it ends "To use macros, set Use Slices With to Flick or Tap." Pass: both fit in two lines, uncut, also
  on an empty tab (then "No macros to show."). Set it back to Flick or Tap.
- **C4** Make `SBHidden` with `/click sofaboundring99` (General). Pass: not listed, and your ring macros (`SB Ring...`)
  aren't either.
- **C5** Make `SBLongMacroName1` (16 letters, `/dance`) in **both** lists. Pass: each row and, once added, each editor
  slot shows the whole "(General)" or "(Character)" ending.
- **C6** Make a second General `SBSame` with `/shy`. Pass: still one General `SBSame` row. **RECORD** which of the two
  the ring's slice now runs (the first in the Macro window is expected). Delete the `/shy` one.
- **C7** Turn **Enable Gamepad UI off**, open the picker. Pass: all nine tabs fit, LB/RB icons hidden, clicks work.
  Turn it back on.

## D. Drag and drop (AC6). With the Macro window and editor both open

- **D1** Drag an ordinary macro onto the editor. Pass: added at the end, cursor empty.
- **D2** Drag `SBHidden`. Pass: red "Rings can't hold a macro that opens a ring.", still on the cursor.
- **D3** Drag a ring's card onto itself. Pass: nothing happens, no red text.

## E. Second tap (AC8)

- **E1** Flick or Tap, out of combat: second tap on a macro. Pass: ring closes, nothing runs, red "Flick the right
  stick to use a macro." Same in combat.
- **E2** Tap Only, out of combat then in combat. Pass: as E1 with "To use macros, set Use Slices With to Flick or
  Tap." Set it back.

## F. Delete, rename, edit (AC9). Out of combat unless said

Keep the editor open beside the Macro window. After each change check the editor slot and the ring.

- **F1** Rename `SBTest` to `SBGone`. Pass: at once, the editor slot has a clearly greyed question mark, grey name
  `SBTest`, the name doesn't shift; in the ring it's greyed and a flick does nothing. Rename back: normal again.
- **F2** Add `/click SofaboundRing99` to `SBTest`. Pass: as F1. Remove it: normal.
- **F3** Delete `SBTest`, then make it again with the same text. Pass: greyed, then works.
- **F4** With the Macros tab open, rename a macro and change one's icon. Pass: the rows and slots follow.
- **F5** Add `AAA` again, then delete it. Pass: every slice still runs its own macro both times.
- **F6** Delete `SBSame` (Character). Pass: its slice greys as `SBSame`; the General one drops "(General)" and works.

## G. Saving and everything else (AC11)

- **G1** `/reload`, then log out and in. Pass: the macro slices are all still there, and working ones aren't greyed
  once you're in.
- **G2** Make `SBTest` the first slice (move it). Pass: the ring's action bar icon follows it.
- **G3** On a ring with a spell, an item, a mount or pet and an emote: flick each, then second-tap each. Pass: all
  work as before, out of combat; flick a spell in combat too.

## Cleanup and record

Delete the test ring (and its button on your bar), and the macros `SBTest`, `SBSame`, `123`, `SBHidden`,
`SBLongMacroName1` (both), `AAA` and `SBGone` if present. Restore Use Slices With.

Put the **M1, M2, M3, M4 and M5 results in the spec's "Unproven client behavior" table**, and facts other specs
need in `docs/client-facts.md`. D1 isn't tested: the note icon avoids it.

## Results
