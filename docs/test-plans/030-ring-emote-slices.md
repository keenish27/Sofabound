# Test plan 030: Emote slices in rings

Spec: docs/specs/030-ring-emote-slices.md
Tasks: docs/tasks/030-ring-emote-slices.md
Branch: spec/030-ring-emote-slices
Client: WoW Forever, Interface 16001. Release under test: 0.9.4 (in progress, CHANGELOG heading undated)

Automated checks: luacheck 0 warnings / 0 errors in 92 files, busted 5295 passing with 0 pending, every
`.lua` is in the TOC, TOC Interface 16001, TOC version 0.9.4 equals the newest CHANGELOG heading. The
stubs can't show real fonts, real emote names, taint, or how the client treats `PerformEmote` from the
flick buttons. This run checks those.

## How to use this plan

- Mark each step **P**, **F**, **D** (deferred, say why) or **U** (untested). Never mark P for something
  you did not see. D and U are not passes.
- Keep `/console scriptErrors 1` on. Watch throughout for Lua errors, "Interface action failed" and
  blocked-action popups. "Interface action failed" shows once per load, so **`/reload` before each
  step marked (reload)**.
- The ring editor and its Add slice picker only work **out of combat**. Set up the rings out of combat,
  then test in combat.
- If something fails, write down the step ID, exact message, the ring style (ring or flyout), and whether
  you did `/reload` since the install.

## Install

1. Delete the installed `Sofabound/` folder (and any older copy under a former folder name) from
   `/Applications/World of Warcraft/_forever_/Interface/AddOns/`, then copy the repo's `Sofabound/`
   folder in. Do not copy over it.
2. Make sure no `SofaboundProbe` folder is left in AddOns (delete it if so). Log in and `/reload`.
3. `/addons` (or the AddOns list) shows Sofabound 0.9.4.

## Setup

- Controller, Gamepad UI on. Open the editor with `/sofa rings`.
- Make (or use) a ring with a few free slots. Have a target dummy or a low-level mob nearby for combat steps.
- Ring style "ring" (icon plus label) first; flyout style is in C.

## A. Riskiest first: playing emotes (AC7)

- **A1** (AC7, reload) Out of combat. In the editor add **Dance** to a ring (see B1 if you haven't yet).
  `/reload`, close the editor, open the ring, aim at Dance and pick it by **tapping the ring's button
  again**. Expected: your character dances. No failed-action message, no blocked popup, no Lua error.
- **A2** (AC7, reload) `/reload`. Open the ring, push the right stick toward Dance and let go (**flick**).
  Expected: dances, clean.
- **A3** (AC7, combat, reload) Add a voice emote to the ring too (e.g. **Charge**), `/reload`, attack the
  dummy or mob so you are in combat, open the ring, pick **Dance** by second tap. Expected: dances in
  combat, no "Interface action failed", no blocked popup, no Lua error. Jumping and abilities still work
  afterwards.
- **A4** (AC7, combat, reload) `/reload`, get into combat, open the ring and **flick** to Charge.
  Expected: the voice line plays, clean. This is the case the probe did not cover (flick buttons), so
  note exactly what you see.
- **A5** (AC7) In combat, flick to Dance, then again to Charge in the same fight. Expected: both play,
  clean.
- **A6** (AC5) With a target selected, pick Dance. Expected: it plays at your target as `/dance` does.
  With no target: plays untargeted. The addon prints nothing.
- **A7** (AC5, faction) Add **Cheer** (the list may also show your faction cheer, named like "Forthealliance") and pick it. Expected: your own faction's cheer plays. If you have a character
  of the other faction, repeat on it. Mark U if you have only one faction.
- **A8** (AC6, regression) Pick a normal slice in the same ring (an item, spell or mount) by second tap
  and by flick, in and out of combat. Expected: it still works, and nothing emotes by mistake. After an
  emote, open the ring again and pick a spell: the spell casts, no emote plays.

## B. Emotes tab and the wider picker (AC1, AC2, AC3, AC4)

- **B1** (AC1, AC3, AC4) `/sofa rings`, A on an empty slot (Add slice). Press **RB** to the Emotes tab
  (it is the seventh and last tab, after Toys). Expected: the tab is labelled "Emotes". RB at Emotes
  does nothing (no wrap). **LB** goes back to Toys. Press A on **Dance**. Expected: back in browse mode
  with the new slot focused, showing the emote face icon and "Dance".
- **B2** (AC1) In the Add slice picker, look at the seven tabs: Items, Spells, Professions, Mounts, Pets,
  Toys, Emotes. Expected with the real font: all on one row, none overlapping, none past the picker's
  right edge, and they look like Blizzard's top tabs (closed one in the smaller grey-gold font, open one
  highlighted). Note anything cut off.
- **B3** (AC1) Click each tab with the mouse, including Emotes. Expected: switches, with the same
  mouse-over look as the others.
- **B4** (AC2) On the Emotes tab: rows are sorted by name, each with the emote face icon and a name
  (look for Dance, Wave, Cheer, Point, Kneel, plus voice emotes like Charge). No duplicates. The scroll
  bar sits at the list's right edge and scrolls with the right stick/D-pad. Scroll to the bottom and
  check the last row isn't cut off.
- **B5** (AC3) Names match Blizzard's radial menu: "Dance" and "Wave" (not "/dance" or "DANCE"). Voice
  emotes may read like "Healme" or "Forthealliance": that is expected by design. Mark P if Dance and
  Wave match.
- **B6** (AC4) Back in the Emotes tab after adding Dance: its row is **dim** and A does nothing on it,
  and the footer's A "Add" is unavailable there. Move to another row: A is available again.
- **B7** (AC4) Fill the ring to 8 slices, then A on another emote. Expected: the usual "full" refusal,
  nothing added.
- **B8** (AC1) Gamepad UI off check is optional (it reloads the UI): with it off, the mouse still
  clicks tabs and rows. Mark U if skipped.

## C. Window widening (AC1, design)

- **C1** (design) With the editor in browse mode, note where the left edge, ring list, slot grid and
  Back button are, and where the title, close X and footer are. Open Add slice. Expected: the window is
  wider on the **right only**: the left edge, ring list, grid and Back button stay where they were, and
  the title, close X and footer move about 32 px to the right. Nothing overlaps the window border.
- **C2** (design) Press **Back**. Expected: the window narrows back and everything returns to the browse
  position. Repeat with **B**, and with close then reopen (`/sofa rings`) while Add slice was open.
  Expected: always 600 px (normal width) on reopen.
- **C3** (design) Open a slot's slot picker ("place"), the confirm panel and the Style row. Expected:
  these stay the normal width, no wide window.
- **C4** (design, AC2) The "No emotes to show." line can't be forced in game (unit tested): mark U. Check
  instead that the empty line on another empty tab (e.g. Toys with none) is **centred** in the wider
  list. Mark U if no tab is empty.
- **C5** (design) With the Gamepad UI on, the focus band and arrow follow the D-pad on emote rows as on
  other tabs, and the footer on Emotes reads A Add, B Back, LB Previous tab, RB Next tab (RB greyed).

## D. Display everywhere (AC8)

- **D1** (AC8) In the editor, the emote slot shows the emote face icon plus a one-line name that is cut
  off like a long item name. A long name such as "Forthealliance" fits or is cut off cleanly.
- **D2** (AC8) Open the ring (ring style). Expected: the slice shows the emote face and the name under
  it in up to 2 lines, so two emotes with the same icon are told apart. Never greyed or dimmed, also in
  combat (check in combat too).
- **D3** (AC8, flyout) Set the ring style to **Flyout** (3 or more emote slices). Expected: icons only,
  all the same face. Aim at each with the stick or D-pad: the **tooltip names the aimed emote**, name
  only.
- **D4** (AC8) The ring's action-bar icon (the macro/button on your bar) shows the emote face when an
  emote is the first slice. Expected: the icon matches. Mark U if you don't use the ring's bar button.
- **D5** (AC8) `/sofa ring list <id>` (the ID of a ring with an emote slice, e.g. `/sofa ring list 1`)
  prints the emote as "N. Dance (emote)". Plain `/sofa ring list` with no ID only prints each ring's
  slice count.

## E. Saved data and regressions

- **E1** (AC4) `/reload` and relog. Expected: emote slices are still there and still play.
- **E2** (regression) The other six tabs still list and add as before (add one item, one spell, one
  mount). The dead-target fix still works: with a dead lootable mob targeted, rings open.
- **E3** (AC5, downgrade, optional) Not needed to test; the README and CHANGELOG note says going back to
  0.9.3 or older removes emote slices.

## F. Docs (AC9)

- **F1** (AC9) AddOns list shows 0.9.4. `README.md` "New in 0.9.4" mentions emote slices and the
  dead-target fix, "What it does" mentions emotes, and the CHANGELOG 0.9.4 entry mentions emotes and the
  downgrade note. (Checked by the addon-tester; undated heading is expected while 0.9.4 is in progress.)

## Results


### 2026-12-08, commit 9871195 (0.9.4 in progress)

- **Passed:** A1–A8, B1–B8, C1–C3, C5, D1–D4, E1, E2.
- **Untested:** C4, E3 (both optional or not forceable in game, as the plan allows), F1 (not reported;
  checked by the addon-tester).
- **D5 failed as written:** `/sofa ring list` printed only "Ring 1: 8 slices", "Ring 2: 3 slices",
  "Ring 3: 4 slices" (screenshot). This is the command's intended output with no ring ID; the step
  left out the ID. The per-ring list (`/sofa ring list <id>`) prints "N. Dance (emote)" in the unit
  tests (`tests/ring_commands_spec.lua`). Not a code issue: the step is corrected above and **D5 is
  untested again**.

### 2026-12-08 retest, commit 224082a (0.9.4 in progress)

- **D5 passed:** `/sofa ring list <id>` printed the emote slice as expected.
- **F1 passed** (reported 2026-12-08).
