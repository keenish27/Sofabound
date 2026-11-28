# Test plan 014: Spell ranks in names, Blizzard-style ring labels

Spec: docs/specs/014-spell-ranks-and-ring-labels.md
Tasks: docs/tasks/014-spell-ranks-and-ring-labels.md
Branch: spec/014-spell-ranks-and-ring-labels
Client: WoW Forever, Interface 16001. Release under test: v0.7.3

Automated checks already passed: luacheck 0 warnings / 0 errors (39 files); busted 1433
successes / 0 failures / 0 errors / 0 pending with the Blizzard export; TOC `## Version: 0.7.3`
equals the newest CHANGELOG heading `## 0.7.3`; every `.lua` file is in the TOC; Interface 16001;
SavedVariables unchanged. Unit tests cover the name helper, picker rows and sort, editor slot
names, load-event redraws, icon/label geometry, colours, no center name and the fallback layout.
This plan covers only what the client can show: whether the events and rank subtext exist and
behave, the real colours and fonts, the look against Blizzard's Start-button menu, readability at
38 px, on-screen fit, and taint in combat.

## Setup

Install per CLAUDE.md "Installing" (delete the installed `Couchcraft/`, copy the repo's in), then
`/reload`. Run `/cc` to confirm v0.7.3. Keep `/console scriptErrors 1` on. You need:
- a character that knows a spell with several ranks (for example Fireball or Heal, ideally two or
  more ranks in the spellbook), a spell with non-rank subtext (a racial, a stance or form, a
  passive), and a spell with no subtext;
- a ring with 8 slices (mix of spells, an item, a macro-icon slice) and a second ring with 1 slice;
- something to grey a slice: an item you have 0 of, a spell on cooldown, a spell you don't know
  (remove it from the spellbook is not possible, so use an item at count 0 and a spell on cooldown).

Watch for the whole session: any Lua error, "Interface action failed", or ADDON_ACTION_BLOCKED is
a FAIL (note which step).

## A. Spell ranks in the picker and editor (AC11)

| # | Do | Expected | AC |
|---|---|---|---|
| A1 | `/cc rings`, press A on an empty slot, open the Spells tab. | Ranked spells read `Name (Rank N)`, one line per row, same row size as before. | AC11 |
| A2 | Find a spell with several ranks. | All known ranks are listed, together, in ascending order (Rank 1, 2, 3, then 10 after 9). An unranked spell of the same name, if any, comes first. | AC11 |
| A3 | Find a racial, a stance/form and a passive in the list. | Plain name only, no "(Racial)" / "(Passive)" / "(Shapeshift)". | AC11 |
| A4 | Find a very long spell name with a rank. | Row cuts at the end; nothing spills outside the row. | AC11 |
| A5 | Pick a ranked spell for a slot. | The slot's name in the 4x2 grid shows `Name (Rank N)` on one line (cut at the end if long). | AC11 |
| A6 | Put an item in another slot. | Item name unchanged, no rank. | AC11 |
| A7 | Put two ranks of the same spell in two slots. | Each slot shows its own rank. | AC11 |
| A8 | `/cc ring list` and `/cc ring <id> remove <n>` style output. | Chat shows the plain spell name (no rank), as before. | AC11 |
| A9 | `/reload`, open the editor right away and the Spells tab on first open. | Note whether ranks show immediately or fill in a moment later (event redraw). Either is fine; no errors. Report which. | AC11, AC4 |
| A10 | Check your client locale: does the rank subtext contain a digit (English "Rank 3")? | Ranks show. If your locale writes the rank without a digit, report the subtext text (`/dump C_Spell.GetSpellSubtext(<spellID>)`). | AC11 |
| A11 | Run `/dump C_Spell.GetSpellSubtext(<id of a ranked spell>)` and compare to what the picker shows. | Same rank text appears in parentheses. | AC11 |

## B. Ring look (AC12)

Open each ring with its normal binding (hold/tap as set up in spec 008) out of combat.

| # | Do | Expected | AC |
|---|---|---|---|
| B1 | Open the 8-slice ring. Compare to Blizzard's Start-button radial menu (open it for reference). | Same overall look: icons sit in the same spot on each segment, near the inner side of the segment. Icons are 38 px, smaller than before. | AC12 |
| B2 | Look at the labels. | Every filled slice has a gold name beside its icon: above on top (slot 1), diagonal up-right/down-right/down-left/up-left for slots 2/4/6/8, beside on the east/west sides (slots 3, 7), below on the bottom (slot 5). Names wrap to at most 2 lines, centred. | AC12 |
| B3 | Look at the center of the ring. | Nothing in the center: no name, no hint text. | AC12 |
| B4 | Read the ring's title. | Title sits above the ring art, clear of its rim, and does not overlap slot 1's label (try a 2-line label on slot 1). | AC12 |
| B5 | Open the 1-slice ring. | Only one label; it is at the same spot the slot's label has in the 8-slice ring. Empty slots dimmed (spec 010), no labels on them. | AC12 |
| B6 | Move the stick around all 8 directions. | Blizzard's selected art highlights the slice you point at; labels do not change text or colour on highlight; nothing appears in the center. | AC12 |
| B7 | Look at a slice with a ranked spell, and two ranks of the same spell. | Labels show `Name (Rank N)` for each, wrapped on 2 lines if long. | AC12, AC11 |
| B8 | Look at the item count on a stack and the cooldown swipe on a spell on cooldown. | Count is readable at 38 px, not clipped or off the icon. Swipe fills the icon. Note if the count looks cramped. | AC12 |
| B9 | Look at a long label on slot 3 and slot 7 (east/west). | Labels stay inside the ring with clear space from the outer rim, and no letters are hidden under the icon (try a long ranked spell, e.g. "Fireball (Rank 3)", on both). Highlight each slot with the stick: no label overlaps any icon, and the neighbouring labels stay readable. | AC12 |
| B10 | Change UI scale smaller (Options > Graphics) and open the ring. | Whole ring, east/west labels and the title stay on screen. | AC12 |
| B11 | Check text legibility: gold colour against the ring art and the world behind. | Readable. Note colours that look off (real `NORMAL_FONT_COLOR` / `DISABLED_FONT_COLOR` values are unverified). | AC12 |
| B12 | Fallback layout (only if you can make the Blizzard art atlas missing; skip otherwise). | Same icon positions and labels around the overlay's centre, no center name, dim boxes on empty slots. | AC12 |

## C. Colours, combat and taint (AC13)

| # | Do | Expected | AC |
|---|---|---|---|
| C1 | Open a ring with a greyed slice: an item at count 0, a spell on cooldown, and a usable slice. | Usable labels are gold. Greyed slices have a grey label (Blizzard's disabled colour) and a greyed icon. | AC13 |
| C2 | Open the ring, let a cooldown finish while it is open. | Label goes from grey to gold when the cooldown ends. | AC13 |
| C3 | Use an item so its count reaches 0 with the ring open, then buy or loot one. | Label goes grey at 0 and gold again at 1 or more. | AC13 |
| C4 | Enter combat (target dummy or mob), open the ring, use a slice. | Ring opens, labels show, slice fires. No errors, no "Interface action failed", no ADDON_ACTION_BLOCKED. | AC13 |
| C5 | In combat, trigger a cooldown on a slice and watch the label. | Label colour changes to grey, and back to gold when ready, while the ring stays put (no jumping, no layout change). | AC13 |
| C6 | Leave combat, open the ring again. | Same look as before combat. | AC13 |
| C7 | Learn a new spell rank or swap a slice's spell in the editor, then open the ring. | The ring label shows the new rank/name. | AC13, AC11 |
| C8 | Zone (portal or instance entry) and relog. | Labels still show with ranks; no errors. | AC13 |
| C9 | Open the Escape menu and Blizzard's gamepad action bar edit after using rings and the editor. | Both work with no "blocked from an action only available to the Blizzard UI". | AC13 |
| C10 | Throughout, check chat and screen. | No Lua errors, no "Interface action failed", no ADDON_ACTION_BLOCKED. | AC13 |

## Items to report back

- A9: do rank names appear immediately after `/reload`, or fill in after a delay? If you can tell,
  note whether the data event exists on Forever (names that start plain and then gain the rank
  show it works; names that stay plain until you reopen show it doesn't fire).
- A10: does your locale's rank subtext contain a digit?
- B8: is the item count / cooldown swipe readable at 38 px?
- B9, B10: do the east/west labels and the title fit on screen, also at a small UI scale?
- B4: does the title clear slot 1's label with the real font heights?
- B11: the real gold and grey values of the labels, and how it compares to Blizzard's Start-button
  menu overall.
- Anything that looks different from Blizzard's menu (icon spot, label offset, wrapping).

## Results (in game, 2026-11-28): PASS

Run by the user on v0.7.3. A first pass found two look problems: the ring's title sat on the
art's top rim, and the east and west labels touched the outer rim. Both were fixed (commit
`[014 T2] Move ring title above the art and keep labels off the rim and icons`), with the
added rule that no label overlaps any icon. After reinstalling, the user found no issues:
labels, icons and art looked right, and the picker showed rank names, which could be added to
the ring.
