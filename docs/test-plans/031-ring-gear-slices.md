# Test plan 031: On-use gear slices in rings

Spec: docs/specs/031-ring-gear-slices.md
Tasks: docs/tasks/031-ring-gear-slices.md
Branch: spec/031-ring-gear-slices
Client: WoW Forever, Interface 16001. Release under test: 0.9.4 (in progress, joins spec 030; no version bump)

Automated checks: luacheck 0 warnings / 0 errors in 92 files, busted 5327 passing with 0 pending, every
`.lua` is in the TOC, TOC Interface 16001, TOC version 0.9.4 equals the newest CHANGELOG heading. The
stubs can't show real font widths, real tab art, taint, or what the client does when a ring uses gear.
This run checks those.

## How to use this plan

- Mark each step **P**, **F**, **D** (deferred, say why) or **U** (untested). Never mark P for something
  you did not see. D and U are not passes.
- Keep `/console scriptErrors 1` on. Watch throughout for Lua errors, "Interface action failed" and
  blocked-action popups. "Interface action failed" shows once per load, so **`/reload` before each
  step marked (reload)**.
- The ring editor and its Add slice picker only work **out of combat**. Set rings up out of combat, then
  test in combat.
- If something fails, write down the step ID, the exact message, the ring style and whether you did
  `/reload` since the install.

## Install

1. Delete the installed `Sofabound/` folder (and any older copy under a former folder name) from
   `/Applications/World of Warcraft/_forever_/Interface/AddOns/`, then copy the repo's `Sofabound/`
   folder in. Do not copy over it.
2. Make sure no `SofaboundProbe` folder is left in AddOns. Log in and `/reload`.
3. The AddOns list shows Sofabound 0.9.4.

## Setup

- Controller, Gamepad UI on (the Gamepad UI off pass is in C). Open the editor with `/sofa rings`.
- Gear: one **on-use trinket** (worn in a trinket slot, ideally with a short cooldown), one **on-use trinket
  in your bags**, one **passive** trinket or piece of gear, a potion or food, and the Hearthstone. A second
  on-use item to wear and take off (for A5) helps.
- A ring with free slots. A training dummy or a low-level mob nearby for combat steps.

## A. Riskiest first: using gear from a ring (AC5, AC6)

- **A1** (AC6, combat, reload) Out of combat, add the **worn** on-use trinket to a ring from the Gear tab
  (B2). Close the editor. `/reload`. Make sure the trinket is off cooldown. Attack the dummy or mob so you
  are in combat, open the ring, pick the trinket's slice by **second tap**. Expected: the trinket's use
  effect fires, the slice then shows its cooldown, no "Interface action failed", no blocked-action popup,
  no Lua error. Jumping and abilities still work afterwards. The user accepted this as untested on
  2026-12-08, so report exactly what you see.
- **A2** (AC6, combat, reload) Same, with the trinket off cooldown again: `/reload`, get into combat, open
  the ring and **flick** to the trinket's slice. Expected: same as A1. Mark U if the cooldown is too long
  to retry.
- **A3** (AC6, AC5) Out of combat, open the ring. Expected: the worn trinket's slice is **not greyed** and
  shows "1". Pick it by second tap once it's ready (and by flick if the cooldown is short). Expected: it
  fires, shows the cooldown swipe, clean.
- **A4** (AC6, G3) Out of combat, take the trinket off into your bags and pick its slice. Expected: it is
  **put on** (even while on cooldown), the slice isn't greyed, no error. Wear a different item in that slot
  first if needed.
- **A5** (G3, optional, combat, reload) `/reload`, with an on-use item in your bags that is **not** worn, get
  into combat and pick its slice. Untested and the addon adds nothing here: just record what happens
  (equipped? refused? nothing? any "Interface action failed" or popup?). Mark U if you skip it.
- **A6** (AC5) Open the ring, then wear a **different** on-use item with the ring's item still in the ring
  (swap it in and out of the slot). Expected: its slice stays not greyed throughout and redraws without
  a `/reload`.

## B. Gear tab behavior (AC1, AC2, AC2b, AC2c, AC3, AC4)

- **B1** (AC1) `/sofa rings`, A on an empty slot (Add slice). Press **RB** from Items. Expected: the second
  tab, labelled "Gear". RB again goes to Spells. Press LB back. On Items LB does nothing; on Emotes (the
  last tab) RB does nothing (no wrap). Click the Gear tab with the mouse too (C2 for Gamepad UI off).
- **B2** (AC2, AC3) On Gear. Expected: your worn on-use trinket and the bag trinket are listed, sorted by
  name, with their icons. The passive trinket, empty slots and non-gear bag items (potion, food,
  Hearthstone) are **not** listed. Press A on the worn trinket. Expected: back in browse mode, new slot
  focused, showing the trinket's icon and name.
- **B3** (AC2c) On Gear, read the dim note under the tabs: "Only gear with a Use: effect is listed. Using
  gear you aren't wearing equips it." Expected: on **one line** inside the picker (the stub allowed two).
  Rows start one row lower than on Items. Open Spells and Pets: no note. Toys with a filter set still shows
  its own note.
- **B4** (AC2b) Switch to Items. Expected: potions, food and the Hearthstone are still listed; **no** trinket
  or other gear is, including the bag trinket. A slice you added from Items before this build (if any)
  still works.
- **B5** (AC3) Return to Gear with the trinket's slice already in the ring. Expected: that trinket's row is
  dim, and A on it does nothing (the existing "already in the ring" refusal). The other trinket can still
  be added.
- **B6** (AC2) A row's count: if you own two copies of an item (bags plus worn, or two in bags), one row
  with a number above 1. A single copy shows no number. Mark U if you have no duplicate.
- **B7** (AC2, empty) Optional: with nothing on-use worn or in bags (take off and bank the trinkets), the
  Gear tab shows the note and a centred "No usable gear to show.", with A unavailable. Mark U if
  impractical.
- **B8** (AC4) Leave the picker open on Gear. Take the worn trinket off, then put it on again (or wear
  another on-use item). Expected: the rows rebuild without closing the picker, focus stays on the same
  item if it is still listed (otherwise row 1), and nothing is duplicated. Then move a bag trinket to the bank or
  drop it: the row disappears.
- **B9** (AC2) Item data not cached: `/reload` and open Gear right away. Expected: rows may appear as
  loading placeholders, then fill in with real names. Mark U if everything is already cached.

## C. Visual check (AC1, AC2c; the Design's in-game check)

Run with **Gamepad UI on**, then again with it **off** (Options > Gamepad > Enable Gamepad UI (Beta); the UI
reloads).

- **C1** (AC1) Open the Add slice picker. Expected: all **eight** tab labels (Items, Gear, Spells,
  Professions, Mounts, Pets, Toys, Emotes) fully visible, no tab art overlapping, and the **last tab's right
  art** inside the 480 px picker, not poking past its edge.
- **C2** (AC1) The window is now 696 px wide. Expected: it fits on screen at your UI scale (nothing
  cut off at either edge). Note your UI scale.
- **C3** (AC1) On Gear: the note is on one line (B3), rows start one row lower with **7 visible**, with 12 or
  more rows (use Spells or Toys if you have too little gear) the scroll bar sits at the **right edge** of
  the list, and the empty line (B7) is centred.
- **C4** (AC1) While Add slice is open, the window title, the close X and the footer sit **48 px further
  right** than in browse mode (the left edge, ring list, grid and Back button stay put). Expected: they
  return to the normal place after **B** (back to browse), and after closing and reopening the editor
  (always 600 px). The slot picker and confirm panel stay 600 px.
- **C5** (Gamepad UI off) Expected: no footer and no focus arrow, as before. The mouse clicks the Gear tab
  and its rows, and adds an item. The window is still 696 px and on screen while Add slice is open.

## D. Regression (AC1, AC8)

- **D1** Add one item each from Spells, Mounts, Toys and Emotes tabs. Expected: each still adds and works
  as before (spec 030's tab order is now Items, Gear, Spells, ...).
- **D2** `/sofa ring add <name>` still adds a bag item. No new slash command exists.
- **D3** The README and CHANGELOG text reads right: "New in 0.9.4" has the Gear line, "What it does" and
  the tips mention it (AC7).

## Results


### 2026-12-08, build 216f578 (0.9.4 in progress), reported by the user

No failures. No Lua errors, "Interface action failed" or blocked-action popups were reported.

| Step | Result | Seen |
|---|---|---|
| A1 | P | Worn trinket used in combat by second tap |
| A2 | P | Worn trinket used in combat by flick |
| A3 | P | |
| A4 | P | |
| A5 | Recorded (record-only step) | In combat, picking the slice of an on-use item in bags gave Blizzard's red error text "You can't do that in combat". No other messages were reported |
| A6 | U | No second on-use item to test with |
| B1 | P | |
| B2 | P (partial) | Non-gear items aren't listed on Gear. Whether a passive trinket is left out wasn't checked (no passive trinket to test with) |
| B3 | P | |
| B4 | P | |
| B5 | P | |
| B6 | U | No duplicate item |
| B7 | P | |
| B8 | P | |
| B9 | U | No loading placeholders were seen (data likely already cached) |
| C1 | P | |
| C2 | P | 3440×1440, UI scale 100% |
| C3 | U (partial) | Rows start one row lower (seen). 7 visible rows and the scroll bar position weren't checked: only 2 items listed |
| C4 | P | |
| C5 | P | |
| D1 | P | |
| D2 | P | |
| D3 | P | |
