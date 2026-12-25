# Test plan 043: Press A to use a slice, with macro slices (specs 042 and 043)

Specs: docs/specs/043-press-a-to-use.md, docs/specs/042-ring-macro-slices.md (behavior, texts and layout are there).
Branch: spec/043-press-a-to-use. Client: WoW Forever, Interface 16001. Release under test: 0.12.1.
This plan replaces [test plan 042](042-ring-macro-slices.md).

**Must do before release: parts 1 and 2 (about 25-30 minutes, setup included).** Everything under "Can wait" may be left **U**.

**Before the 2026-12-25 test, nothing here had been seen working in game.** Stubs only show what the addon's code does. N1-N4 and M1-M5 are
risks you accepted untested, and N5 (a Blizzard pop-up and A) since 2026-12-25. See Results for what has passed.

- Mark each step **P**, **F**, **D** (deferred, say why) or **U**. Never P for something you didn't see.
- Keep `/console scriptErrors 1` on. Any Lua error, "Interface action failed" or blocked-action popup is a fail.
- Controller with Enable Gamepad UI (Beta) on; keyboard and mouse for typing.
- **Try:** `/reload`, then one test. Don't open the Macro window after that `/reload`. For combat, `/reload` out of
  combat first and only then start the fight, or macro slices can stay greyed and look broken.
- **By A** (Use Slices With: Press A): tap the ring's button, push the right stick to the slice, let go, press A.
  **By flick** (Flick): tap, push, let go.

## 1. Setup (about 7 minutes)

Install only when you ask for it, **with the game closed**: delete `Sofabound/` (and any older copy under a former
name) from `/Applications/World of Warcraft/_forever_/Interface/AddOns/`, then copy the repo's `Sofabound/` in.
Never copy over it. Be near an auctioneer for N5, with a second player if you can.

- **S1** (AC1, AC14) Log in. Pass: What's New opens once by itself for 0.12.1 with three notes, nothing cut off:
  "Macros in Rings", "Press A to Use a Slice", "Tapping Again Closes the Ring". Close, `/reload`: it stays closed.
  On `/sofa settings`, Rings, Use Slices With: it shows **Flick** if you had Flick or Tap, **Press A** if you had Tap
  Only. Then choose **Press A**.
- **S2** (only if you want W5's empty-tab check) Do it now if this character has no macros yet.
- **S3** In the Macro window make these with the question-mark icon (`;` means a new line). "Spell" is one you can
  cast on yourself at any time.

| Name | List | Text | Ran if you see |
|---|---|---|---|
| `SBTest` | General | `#showtooltip Spell` ; `/cast Spell` ; `/nod` | cast and nod |
| `SBSame` | General | `/cheer` | cheer |
| `SBSame` | Character | `/wave` | wave |
| `123` | General | `/bow` | bow |

- **S4** `/sofa rings`, New Ring. Slice 1: a harmless spell (not the one in `SBTest` if you have another). Slices 2-5:
  `SBTest`, `SBSame` General, `SBSame` Character, `123`, from the **Macros** tab. Leave 6-8 empty. Press Y on the
  ring and place it on a trigger bar, not on A or B.

## 2. Must do before release (riskiest first; a try each)

- **P1** (M3) Look at the ring. Pass: every slice has its name; the `SBSame` two end in "(General)" and
  "(Character)"; `SBTest` shows the spell's icon, not greyed. If not: `/dump GetMacroInfo("SBTest")` and record it.
- **P2** (N1, AC15) Spell by A, out of combat. Pass: it stays lit after you let go, then casts once and the ring
  closes. Also note whether "A Use" and "B Close" show under the ring.
- **P3** (N1) P2 in combat. Pass: as P2.
- **P4** (N2, M1, M5 by name) `SBTest` by A, out of combat. Pass: cast and nod.
- **P5** (N2, M2) `SBTest` by A, in combat. Pass: as P4.
- **P6** (N2, M5 by index) `SBSame (General)` by A: cheer only. Next try, `123` by A **in combat**: bow only.
- **P7** (M1, M2, M5) Set **Flick**. `SBTest` by flick, out of combat, then (new try) in combat. Pass: cast and nod.
- **P8** (M5 by index) Flick `SBSame (Character)`: wave only. Next try, flick `123` in combat: bow only.
- **P9** (AC3) Still on Flick, flick the spell slice. Pass: casts as before 0.12.1. Set **Press A** again.
  - **If macros fail by both A and flick**, follow spec 042's "In-game test". **If only `SBTest` fails and P6 and P8
    pass, only M5 failed: the fix is to always use the index.** If only A fails, record N1 or N2.
- **P10** (N3) Stand still, spell by A, nothing held. Pass: only the spell; no jump on A's press or release.
- **P11** (N3) Put an ability on a trigger bar's A slot. Open the ring, hold that trigger, light the spell, press
  and release A. Pass: only the slice runs, not the ability. In combat too (new try).
- **P12** (N4, AC8) With an ability on that bar's B slot: open the ring, hold the trigger, press B. Pass: the ring
  closes and nothing casts. In combat too.
- **P13** (N1, N3) Open your bags (they have focus), open the ring, spell by A. Pass: the slice runs, A clicks
  nothing in the bags, and no item is used.
- **P14** (N5) **Money is at stake. Worst case, A buys the item.** Use a very cheap item and
  only an amount you can afford to lose. **Stop** (mouse Cancel, don't press A) if anything unexpected is offered.
  At the Auction House, bring up the Buy dialog, open the ring, light the spell, wait a second, press A. Pass: the
  slice is used and nothing is bought. If you can't open a ring with the dialog up, mark U and say so.
- **P15** (N5) Same money warning. **With a second player:**
  1. Away from the dialog, open the ring, light a slice; they send a party invite; press A. Pass: the slice is used
     and the invite stays.
  2. Bring up the Buy dialog, open the ring, light a slice; they invite; press nothing until the invite times out.
     Then type `/dump GetBindingAction("PAD1", true)`. Pass: it names `SofaboundRing_Use`. **Only then** press A:
     nothing is bought. If it names anything else, don't press A: cancel with the mouse, and mark F.

  **No second player:** you may try part 1 with a pop-up you can raise yourself: open the ring, light the spell,
  type `/logout` (outside an inn or city), press A. Note what A did. It's only a stand-in and doesn't settle N5.
  Otherwise mark U. **Without a second player, N5 stays an open risk.**
  - **If P14 or P15 fails:** the fix is, out of combat, to close the ring from `Rings.lua`'s watcher when a Press A
    session no longer owns A (`PAD1`). Also recheck the README's "A never does its usual action".

## 3. Can wait, in order of value

### W1. Every kind of slice by A (protects: a kind that does nothing or errors with A; risk if skipped: that kind)

Make a second ring with an item, a toy, a pet, a mount and an emote.

- **W1a** (AC15) Each by A, out of combat, with a try for the first. Pass: each runs once. With the macro and spell
  above, that's all seven kinds. Spell, item, toy, emote and macro again in combat; pets and mounts out of combat.
- **W1b** (042) Flick each once, out of combat. Pass: as before.

### W2. How the ring behaves (protects: a wrong or surprise cast; skipped: the client may differ from the stubs)

- **W2a** (AC4) Light a slice, let go: stays lit. Push another: it moves. Push an empty slot: nothing lit.
- **W2b** (AC7) A with nothing lit and on an empty slot, out of combat and in combat. Pass: nothing, ring stays.
- **W2c** (AC6, Behavior 9) Hold the stick on a slice, then open: it's lit; A uses it. Again, but let go first:
  nothing stays lit. A rare miss is a known client quirk (spec 043, decisions); A still uses only what's lit.
- **W2d** (AC2) Second tap, stick centered and aimed, on the spell and on a macro, in Press A and Flick, in and out
  of combat. Pass: the ring only closes; no cast, no red text.
- **W2e** (AC10) Place the ring on a trigger bar's A slot, then its B slot. Pass each: the opening press neither
  uses nor closes it; then A uses and B closes. Move it back.
- **W2f** (AC9, AC3) After a ring closes, A jumps, B and the right stick camera work as usual. On Flick, B closes
  the ring and also does its usual action.
- **W2g** (N1, N3) At a flight master with the map open, open a ring and use the spell by A. Pass: the spell runs
  and no flight is taken. A fail costs one flight's fare.

### W3. Macros changed in combat (M4; protects: the wrong macro running; skipped: that stays unknown)

A question, not a pass or fail, except for errors. In a fight with the ring on your bar, **record** each:

- **W3a** Can you open the Macro window and change `SBTest`'s `/nod` to `/cry`? Use it by A: nod or cry?
- **W3b** Can you make a General macro `AAA` with `/point` (numbers shift)? What do both `SBSame` and `123` run?
  A different macro here is the accepted risk.
- **W3c** Can you delete `AAA`, and rename `123` to `456`? What does that slice run, and is it greyed? Undo.
- **W3d** After combat. Pass: each runs its own current text. Restore `/nod`; delete `AAA`.

### W4. Deleted, renamed, edited macros (042 AC9; protects: a stale slice running; skipped: looks and updates)

Editor open beside the Macro window, out of combat.

- **W4a** Rename `SBTest` to `SBGone`. Pass: at once a greyed question mark and grey name `SBTest` in the editor,
  name not shifting; greyed in the ring, where A closes the ring and runs nothing. Rename back: normal.
- **W4b** Add `/click SofaboundRing99` to it: as W4a. Remove: normal. Delete it and make it again: greys, then works.
- **W4c** With the Macros tab open, rename a macro and change an icon: rows and slots follow.
- **W4d** Add `AAA`, then delete it: every slice still runs its own macro. Delete `SBSame` Character: its slice
  greys as `SBSame`, and the General one drops "(General)" and works.

### W5. Picker, tabs, drag and drop (042 AC1-AC6; protects: layout and adding; skipped: cosmetic or add bugs)

- **W5a** A on an empty slot, LB/RB: Items, Gear, Spells, Professions, Mounts, Pets, Toys, Emotes, **Macros** last,
  no wrap, RB dimmed there. All nine tabs and both icons fit, sharp; mouse clicks work. Tooltip and header read
  "Macros". Again with Enable Gamepad UI off (icons hidden); turn it back on.
- **W5b** Rows sorted by name, both lists; ones in the ring say "In Ring" and A refuses in red. The note reads
  "Macros that open a ring aren't listed." on both settings. With no macros: "No macros to show." and the note.
- **W5c** A General `SBHidden` with `/click sofaboundring99` isn't listed, nor are your `SB Ring...` macros. A
  second General `SBSame` (`/shy`) adds no row; record which one the slice runs.
- **W5d** `SBLongMacroName1` (`/dance`) in both lists: rows and editor slots show the whole "(General)" or
  "(Character)".
- **W5e** (AC6) Drag an ordinary macro onto the editor: added. Drag `SBHidden`: red "Rings can't hold a macro that
  opens a ring.", still on the cursor. Drag a ring's card onto itself: nothing.

### W6. Button hint and setting (AC11, AC12; protects: what you see; skipped: layout only, or a hint in the wrong place)

- **W6a** `/dump CONTEXT_ACTION_LABEL_USE` and `/dump FRAME_ACTION_CLOSE`; record both. The hint uses those words.
- **W6b** Ring style: the hint sits just under the wheel. Put a two-line macro name on the bottom slice: no overlap.
  Note how much of the bottom bars it covers.
- **W6c** Flyout style, button mid-screen then near the top edge: hint 4 px or so above, then below. Check both
  gaps by eye. Light a slice and let go: its tooltip stays. Flick mode shows no hint.
- **W6d** In one fight (`/reload` first), open the mid-screen flyout, then the top one: above, then below, no error.
  If it passes, record in `docs/client-facts.md` that our own unprotected frames, anchored to UIParent or each
  other, can be moved and shown from OnShow during the secure open in combat (also test plan 023, Gate A). If it
  fails, the fix is one hint above and one below, showing the right one.
- **W6e** Flyout Button Hints off: no flyout hint, the Ring style still has it. Turn on. With Flick it greys at once
  and keeps its tick; the page has five rows, Ring Editor last; Defaults resets it (note your settings first).
- **W6f** Enable Gamepad UI off: the hint shows (gold "A"/"B" if no icon). Alt-Z hides it and brings it back.

### W7. Saving (042 AC11; protects: lost slices; skipped: covered by unit tests)

- **W7a** `/reload`, then log out and in. Pass: macro slices and both settings stay. Move `SBTest` first: the
  ring's action bar icon follows it.

## Cleanup and record

Delete the test rings (and their bar buttons), the macros `SBTest`, `SBSame` (both), `123`, `SBHidden`,
`SBLongMacroName1`, `AAA` and `SBGone` if present. Take test abilities off the bar. Restore your settings.

Record **N1-N5** in spec 043's and **M1-M5** in spec 042's "Unproven client behavior" tables, and what other specs
need in `docs/client-facts.md`. D1 isn't tested: the note icon avoids it. The CurseForge description is updated by
hand at release.

## Results

### 2026-12-25, 0.12.1 (branch `spec/043-press-a-to-use`, build `4f6ae4c`)
The user ran a shortened must-do list. No failures were reported. Only what was run is marked **P**.

- **P2**, **P3**, **P10** **P**: standing still, the spell by A, out of combat and in combat; no jump.
- **P4**, **P5** **P**: `SBTest` by A, out of combat and in combat.
- **P6** partly: `123` by A in combat **P**. `SBSame (General)` **U**.
- **P7** partly: `SBTest` by flick in combat **P**. Out of combat **U**.
- **P9** **P**: the spell by flick, in combat.
- **P11** **P** in combat: trigger held, ability on that bar's A slot, only the slice ran. Out of combat **U**.
- **P12** **P** in combat: trigger held, ability on that bar's B slot, the ring closed and nothing cast. Out of combat **U**.
- **P13** **P**: with bags open, A used the spell and not the item. Whether the bags had controller focus wasn't reported;
  the user thinks bags need focus before A does anything there.
- **P14** **P**: with the Buy dialog open, A used the slice and nothing was bought.
- **P15** **U**. The user accepted the pop-up risk (N5) on 2026-12-25.
- **P1**, **P8**, **S1** **U**: not reported.
- **W6** partly: the hints looked good, unchecking Flyout Button Hints hid the flyout's hint, and Flick showed none.
  The rest of W6 **U**.
- **W1 to W5**, **W7** **U**.

The user accepted the risk of the less critical untested checks on 2026-12-25.
