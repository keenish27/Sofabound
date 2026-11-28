# 014: Spell ranks in names, Blizzard-style ring labels

Status: Built
Client: 16001
Version bump: patch (0.7.2 → 0.7.3)

## Goal
Spell entries can be told apart by rank, and the ring itself looks like Blizzard's own gamepad
radial menu: icons where Blizzard puts them, with each slice's name beside its icon instead of
one name in the center.

## User stories
- As a player picking a spell in the ring editor, I see "Fireball (Rank 3)" instead of three
  identical "Fireball" rows, so I pick the rank I want.
- As a player, the editor's slot names and the ring's slice labels show the rank too, so I know
  which rank a slice casts.
- As a player opening a ring, it looks like Blizzard's Start-button radial menu: icons sit in the
  same spot on each segment and every filled slice has its name next to it.

## Behavior

### Part A: spell rank in names
1. **Display name**: a spell's display name is `<name> (<rank>)`, e.g. `Fireball (Rank 3)`, when
   the spell's subtext is a rank. Otherwise it is just `<name>`.
2. **Rank only**: subtext counts as a rank when it contains a digit (`Rank 3`; in other locales
   e.g. `Rang 3`). Other subtext (`Racial`, `Shapeshift`, `Passive`, empty) is not shown. The
   rule lives in one pure function (e.g. `RingData.SpellDisplayName(name, subtext)`) so it is
   unit-testable and used by all three places below.
3. **Where**: one shared helper builds the name for
   - the "Add slice" picker's spell rows (one line, same row size as now; long names are cut at
     the end as now),
   - the editor's slot names (the 4×2 grid, one line, cut as now),
   - the ring's slice labels (Part B).
   Items are unchanged (no rank).
4. **Source**: picker rows use `subName` from `C_SpellBook.GetSpellBookItemInfo`; slot names and
   ring labels (spell ID only) use `C_Spell.GetSpellSubtext(id)`. Both may be empty until the
   spell's data is loaded: then the plain name shows, a load is requested
   (`C_Spell.RequestLoadSpellData`), and the name is redrawn when the data arrives (see Events).
5. **Sorting**: picker spell rows stay sorted by name; rows with the same name are ordered by
   rank number ascending (unranked first), so ranks 1, 2, 3 sit together in order.
6. **Every rank listed**: the picker keeps listing every known rank (it ignores the spellbook's
   "Show all spell ranks" setting).

### Part B: ring look matches Blizzard's radial
Applies when Blizzard's radial art is used (`display.usesArt`). Reference (read, not copied):
`Blizzard_Gamepad/UI/Radials/GamepadRadial.xml` / `.lua` in the export.

1. **Icon position**: Blizzard pulls a texture icon `ICON_DISTANCE` = 20 px from its segment's
   centre (150 px out) toward the ring centre, i.e. 130 px from the background's centre along the
   slot's direction. Our slice icons go there. Highlight and disabled art stay at 150 px.
2. **Icon size**: 38×38 (Blizzard's size for texture icons). The bag count, cooldown swipe and
   greyed look scale with it and stay readable.
3. **Labels**: every filled slice shows its display name (Part A) in a label beside its icon:
   - font `GameFontNormal`, box 80×40, centred, word-wrapped up to 2 lines (Blizzard's `IconLabel`);
   - colour gold (`NORMAL_FONT_COLOR`); a greyed slice (unusable, not known, on cooldown as now)
     uses `DISABLED_FONT_COLOR`, as Blizzard does for disabled segments;
   - anchored with its centre offset from the icon's centre by direction (Blizzard's
     `textAnchorData`, mapped to our slot order, slot 1 at the top, clockwise):

     | Slot | Direction | Offset (x, y) |
     |---|---|---|
     | 1 | north | (0, 60) |
     | 2 | north-east | (30, 45) |
     | 3 | east | (60, 0) |
     | 4 | south-east | (30, -45) |
     | 5 | south | (0, -60) |
     | 6 | south-west | (-30, -45) |
     | 7 | west | (-60, 0) |
     | 8 | north-west | (-30, 45) |

     The angle comes from the 8 fixed slots (spec 010), never from the entry count.

     **Changed after the in-game test (2026-11-28):** with Blizzard's x offsets, the east and
     west labels touched the art's outer rim. The diagonal slots (2, 4, 6, 8) use x = ±25. The
     east and west slots (3, 7) use x = ±53 with a 60 px wide box, so they clear both the rim and
     their own icon. The y offsets are unchanged. With the art, the title anchors to the top of
     the background art.
   - Empty (unused) slots show no label.
4. **Center**: the center name is removed; the center stays empty. `HINT`, the center font string
   and the center-box sizing (`CENTER_*`, `CenterTextWidth`) go away if nothing else uses them.
5. **Highlight**: unchanged (stick picks a slot, Blizzard's selected art on it). The label does
   not change on highlight.
6. **Title**: the ring's title above the art stays, moved up if needed so it never overlaps slot
   1's label.
7. **Without the art** (atlas missing, fallback layout): icons, sizes and labels use the same
   positions and offsets as above, around the overlay's centre; the center name is removed there
   too. The empty-slot dim boxes stay.

## Data & SavedVariables
None. Display names are built at draw time; nothing is saved. Existing rings keep their stored
spell IDs, so a slice for rank 2 shows "(Rank 2)" after the upgrade with no migration.

## Events / APIs involved
- `C_SpellBook.GetSpellBookItemInfo(...).subName` (export: SpellBookDocumentation.lua; "may be
  empty if data isn't loaded").
- `C_Spell.GetSpellSubtext(spellID)` (export: SpellDocumentation.lua).
- `C_Spell.RequestLoadSpellData(spellID)` and event `SPELL_DATA_LOAD_RESULT` (export doc).
  `SPELL_TEXT_UPDATE` is mentioned in the doc text but its event entry wasn't confirmed while
  writing this spec; the coder checks the export and uses whichever exists. If neither event
  exists, names fill in on the next redraw (picker reopen / ring update).
- `NORMAL_FONT_COLOR`, `DISABLED_FONT_COLOR` (globals; add to `.luacheckrc` and stubs if new;
  fall back to fixed gold/grey RGB if missing).
- New globals must be added to `.luacheckrc` and `tests/wow_stubs.lua` after checking the export.
- Files: `RingData.lua` (pure name helper), `RingPicker.lua` (rows + sort), `RingEditor.lua`
  (slot names), `RingDisplay.lua` (layout, labels, center removal).

## Combat & taint considerations
- Ring labels are plain font strings on the ring's unprotected display children. Creating and
  placing them happens in `Attach` / `Layout` (out of combat, as now). Setting their text and
  colour happens in `Update`, which runs in combat too: font strings only, no attributes, no
  show/hide of the ring frame.
- A spell-data event arriving in combat only redraws text/colour (safe); re-layout still waits
  for out of combat.
- Picker and editor are out of combat only (spec 011), unchanged.
- Names are never compared or used in arithmetic if they come back secret (`issecretvalue`):
  a secret name or subtext is passed straight to `SetText`, with no rank appended.
- In-game signal: no "Interface action failed", no `ADDON_ACTION_BLOCKED`, no Lua errors.

## Addon communication
None.

## Edge cases
- Spell with no subtext, or non-rank subtext ("Racial"): plain name.
- Subtext not loaded yet: plain name, then the rank appears once data loads.
- Same spell, several ranks in one ring: each slice's label shows its own rank.
- Long name + rank in a one-line picker row or slot name: cut at the end, so the rank can be cut
  on very long names (accepted; same as names today).
- Long label on the ring: wraps to 2 lines in the 80×40 box, then cut.
- Labels on slots 3 and 7 (east/west) reach past the art's edge, as Blizzard's do; the ring frame
  and its labels stay on screen at small UI scales.
- 0–8 entries: only filled slots have labels; positions never shift with the entry count.
- Items and macros (spec 009): name only, no rank; macro-icon slices unchanged.
- Other locales: rank detected by digit, so it works without a localized "Rank" string.

## Out of scope
- Tooltips on picker rows, slots or slices.
- Hiding lower ranks / following the spellbook's "Show all spell ranks" setting.
- Showing non-rank subtext.
- Changing the editor window art (spec 013), the highlight art, the footer, or controls.
- Upgrading slices to the highest rank automatically.

## Acceptance criteria
- [ ] AC1: The name helper returns `Fireball (Rank 3)` for (`Fireball`, `Rank 3`), and `Fireball`
  for empty subtext, `Racial`, `Passive` and nil (unit test). A secret name/subtext is returned
  unchanged with no rank appended (unit test with `issecretvalue` stub).
- [ ] AC2: Picker spell rows show the display name with rank; spells with the same name are sorted
  by rank ascending, unranked first (unit test via `C_SpellBook` stubs).
- [ ] AC3: Editor slot names for spell slices show the rank from `C_Spell.GetSpellSubtext`; item
  slot names are unchanged (unit test).
- [ ] AC4: When subtext is empty, the plain name shows, `C_Spell.RequestLoadSpellData` is called,
  and after the load event fires the name is redrawn with the rank (unit test, picker and ring).
- [ ] AC5: With the art, each filled slice's icon is centred 130 px from the background's centre
  along its fixed slot direction and is 38×38 (unit test on `SetPoint` / `SetSize` values).
- [ ] AC6: Each filled slice has a label (GameFontNormal, 80×40) anchored to its icon with the
  offset from the table above for its slot; empty slots show no label; positions don't change with
  the entry count (unit test, 1 and 8 entries).
- [ ] AC7: Label colour is `NORMAL_FONT_COLOR` for a usable slice and `DISABLED_FONT_COLOR` for a
  greyed one, updated by `Update` in combat without layout calls (unit test).
- [ ] AC8: No center name: the ring has no center text, and highlighting a slice doesn't set any
  center text (unit test).
- [ ] AC9: Without the art, the same icon positions, sizes and labels are used around the overlay's
  centre (unit test with `HasAtlas` false).
- [ ] AC10: Existing ring, picker and editor tests pass (updated only where they asserted the old
  center name or icon positions); lint clean; busted with the export reports 0 pending.
- [ ] AC11 (in game): The spell picker shows `Name (Rank N)` for ranked spells, ranks of one spell
  together in order; editor slot names show the rank.
- [ ] AC12 (in game): An open ring looks like Blizzard's Start-button radial: icons in the same
  spot on each segment, a gold name beside every filled slice (above on top, beside on the sides,
  below on the bottom), nothing in the center, title not overlapping slot 1's label.
- [ ] AC13 (in game): Use a ring in and out of combat, with greyed and cooldown slices: labels
  turn grey/gold correctly; no "Interface action failed", no `ADDON_ACTION_BLOCKED`, no Lua errors.

## Open questions
- `SPELL_TEXT_UPDATE` vs `SPELL_DATA_LOAD_RESULT`: coder confirms which event exists on Forever.
- Whether Forever's rank subtext always contains a digit in every locale (assumed; check in game
  on the client's locale).
