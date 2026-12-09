# 031: On-use gear slices in rings

Status: Built (2026-12-08)
Client: 16001
Version bump: none: joins 0.9.4 with spec 030 (user decision 2026-12-08; 0.9.4 isn't released yet)
Major UI change: yes (an eighth tab in the ring editor's Add slice picker, which already needed a
wider window for seven tabs in spec 030)

## Goal
A controller player finds all their on-use gear (trinkets, engineering gear, any gear with a "Use:"
effect), **worn or in bags**, in one place, the Add slice picker's new **Gear** tab, and can put it on an
item ring and use it with a ring pick or a flick, in and out of combat. Today the Items tab lists only
bag items, so worn gear can't be added at all, and on-use gear in bags is mixed in with potions and
food. After this spec the Items tab lists no gear.

## User stories
- As a controller player, I open the ring editor, press A on an empty slot, press RB to the new **Gear**
  tab (second, after Items), see my equipped on-use trinket, press A, and it appears in that slot with its icon.
- As a controller player in combat, I pick that slice (second tap or flick) and the trinket's use
  effect fires; the slice shows the trinket's cooldown afterwards.
- As a controller player, I see an on-use trinket in my bags on the Gear tab (not on Items), add it,
  and picking its slice puts it on (Blizzard's "use" on gear that isn't worn equips it, G3).
- As a controller player, the Gear tab tells me it lists only gear with a "Use:" effect, so I know why
  my other gear isn't there.

## Behavior
1. **Gear tab.** The Add slice picker gets an eighth tab, **Gear**, second in the row (after Items), reached with LB/RB (no
   wrap) or a mouse click, like the other tabs. All eight tabs fit on one row inside the picker, which widens to 480 px
   (see Design). Spec 030's tab order and "RB stops on Emotes" tests change to the new order.
2. **What counts as gear.** An item is **gear** when `C_Item.GetItemInfoInstant(id)`'s 4th return,
   `itemEquipLoc`, is a non-empty string other than `INVTYPE_NON_EQUIP_IGNORE`, `INVTYPE_BAG`,
   `INVTYPE_QUIVER` and `INVTYPE_AMMO` (bags, quivers and ammo aren't gear to a player). This works on
   uncached items (probe G4). Anything in a worn slot 1–19 is gear by definition. The rule lives in a
   pure function (`RingPicker` or `RingData`) so both tabs use the same one.
3. **Gear rows.** One row per item ID that has a use effect (`C_Item.GetItemSpell(id)` returns a spell,
   the Items tab's existing test) and is either **worn** (slots `INVSLOT_FIRST_EQUIPPED`..
   `INVSLOT_LAST_EQUIPPED`, 1–19 as fallback, read with `GetInventoryItemID("player", slot)`) or **gear in
   bags** (the Items tab's bag scan, bags 0..`NUM_BAG_SLOTS`, filtered by rule 2). An item worn and also
   in bags, or worn in two slots, is one row. Rows don't say whether an item is worn. Sorted by name,
   placeholders for uncached items and rebuilt when the data arrives, exactly as on the Items tab. An item
   already in the ring (kind "item", same ID) is disabled (dim). With no rows the tab shows "No usable
   gear to show."
4. **Note line.** The Gear tab always shows the picker's existing note line (`RingPicker.Note`, the dim
   line under the tabs that spec 015 added for the Toys filter, rows one row lower): **"Only gear with a
   Use: effect is listed. Using gear you aren't wearing equips it."**
5. **Items tab.** The Items tab drops every item that is gear by rule 2. It still lists on-use bag items
   that aren't gear (potions, food, Hearthstone…). Slices already in rings aren't touched: they're
   ordinary item slices, whatever tab they came from.
6. **Adding.** A on a row adds `{ kind = "item", id = <itemID> }` through `Rings.AddEntry`, exactly as an
   Items tab row does. **No new slice kind and no new saved data.** The slice is the item, not the slot
   (user decision 2026-12-08).
7. **Using.** Unchanged item slice behavior: the ring button's `type = "item"`, `item = "item:<id>"`
   (Ring.lua). For a worn item this uses it, in and out of combat (probe G2). For gear in bags, the client
   equips it, even on cooldown (G3, out of combat); in combat, the client refuses with its red "You can't do that in combat"
   (in-game test A5) and the addon adds nothing.
8. **Display.** Unchanged item slice display (icon, name, cooldown swipe, greyed with a count of 0).
   `C_Item.GetItemCount(id)` counts worn items (G1 passed), so a worn item's slice shows "1" and isn't
   greyed.
9. **No new setting, no new slash command.**

## Design
(From the ui-designer consult, 2026-12-08; choices agreed by the user the same day. The note line, the
bag gear on Gear and the Items tab change were the user's rework the same day; they reuse existing UI.)

**Layout**
- **Gear tab:** the **second** top tab, after Items (Items, Gear, Spells, Professions, Mounts, Pets, Toys,
  Emotes), anchored off the previous tab's right edge like the others. Tab art, padding (-6), minimum
  width (40), maximum width (96), the x = 64 start and the "Add slice" title (`GameFontNormal`) don't change.
- **Wider again:** while the Add slice picker is open, the editor is **696 px** wide (`PICKER_EXTRA_W`
  64 → 96) and its picker panel **480 px**. It stays anchored `"TOP"` to `UIParent`'s centre with x
  offset +48 while wide, so the left edge, ring list, grid and Back button stay put and only the right
  edge moves out (spec 030's mechanism, one constant changed). Fit at the stub's 6 px per character:
  tabs 394 px, row ends at 458, the last tab's Right art (anchored 7 px past the tab,
  `SharedUIPanelTemplates.lua:296-299`) at 465, inside 480. Estimated real Friz Quadrata 10 widths:
  about 426. The slot picker, browse mode and confirm panel stay 600 px; closing and reopening the
  editor always gives 600 px.
- **Flat fallback tabs:** cells 50 px (64 + 8 × 50 = 464).
- **Rows:** the same 28 px rows; the name column gains another 32 px. Scroll bar at the list's right
  edge; the empty line centred in the wider list.
- **Note line:** the picker's existing note (spec 015, `RingPicker.Note`, `GameFontDisableSmall`), same
  position and one-row band; rows start one row lower, as on Toys under a filter. On Gear it's a
  permanent explainer rather than a filter warning; the note's code comments say so. Shown on the Gear
  tab always, empty tab included. It may take two lines at stub widths (the note allows two in its band);
  unit tests check its text and that it's shown, not its line count. One line in the 480 px picker is
  judged in game (visual check).

**Art**
- **Gear rows:** the item's icon (`C_Item.GetItemIconByID`), as on the Items tab; a not-yet-cached item
  uses the Items tab's placeholder row. No new atlases or textures.
- **Tabs:** `PanelTopTabButtonTemplate` as for the other seven; `GameFontNormalSmall` closed,
  `GameFontHighlightSmall` open.
- **Rows:** name in `GameFontHighlightSmall`. Count: the copies in bags plus one for each worn slot
  holding the item (the number the ring slice shows, G1), shown only above 1, as on the Items tab and
  Blizzard's item buttons (`Blizzard_ItemButton/Mainline/ItemButtonTemplate.lua:21`). No slot label, no
  worn marker.
  An item already in the ring is shown at alpha 0.4. Empty line `GameFontHighlight`.

**Wording**
- Tab label **"Gear"**. Empty line **"No usable gear to show."** Note **"Only gear with a Use: effect is
  listed. Using gear you aren't wearing equips it."** ("Use:" is the word Blizzard's item tooltips use.)
  Row names from `C_Item.GetItemNameByID`.
- No new errors: duplicate and full-ring refusals keep their existing text and their existing chat line
  (see Pattern conflicts).

**Controller**
- LB/RB change tabs without wrapping; RB is unavailable on the last tab (Emotes), LB on the first (Items).
  From Items, RB goes to Gear. D-pad moves through rows with the picker's existing focus band and arrow.
- A adds the focused item (`{ kind = "item", id }`) and returns to browse with the new slot focused.
  B goes back and narrows the window to 600.
- Footer on Gear: A "Add" (unavailable on a dim row or an empty tab), B "Back", LB "Previous tab",
  RB "Next tab".

**States**
- **Empty:** no on-use gear worn or in bags → the note, "No usable gear to show.", no rows, A unavailable.
- **Disabled:** an item already in the ring (from either tab) is dim; A unavailable on it.
- **Equipment or bags changed while open:** rows rebuild; focus stays on the same item if it's still listed,
  otherwise row 1 (the existing rebuild rule).
- **Loading:** placeholder row, then the real name, as on the Items tab.
- **Combat:** the editor stays out-of-combat only. Rings use worn gear in combat.
- **Gamepad UI off:** no footer or focus arrow, as today; the mouse clicks tabs and rows.

**Ring and flyout**
- A gear slice is an ordinary item slice everywhere: icon, name, cooldown swipe, greyed at count 0.
- **Count:** shown like every other item slice today (`RingDisplay.lua:785-797`). `C_Item.GetItemCount`
  counts worn items (G1), so a worn trinket with none in bags shows "1", the same as a Hearthstone, and
  isn't greyed.
- Editor slots: icon plus a one-line name, no count (as today). The ring's action-bar icon is unchanged.

**Stays the same:** tab template and sizes, row height and count, disabled alpha, focus look, footer
keys, Back button, confirm panel, slot picker, Style, the window's height change, and the Items tab's
look (it only lists fewer items).

**Pattern conflicts:** the Add slice picker prints refusals (full ring, duplicate) to chat, while spec
016's placement shows Blizzard's red `UIErrorsFrame` text (`RingBarActions.ShowError`). This spec keeps
the chat line; moving every ring editor refusal to `UIErrorsFrame` is a separate cleanup spec (user
decision 2026-12-08, design re-review).

**In-game visual check:** open the Add slice picker. Pass: all eight tab labels fully visible, no tab art
overlapping, the last tab's art inside the picker, the Gear note on one line inside the picker, and the
696 px window on screen at the user's UI scale, with Gamepad UI on and off.

## Data & SavedVariables
- No change. A gear slice is an ordinary `{ kind = "item", id = <itemID> }` in the existing ring
  records (`SofaboundCharDB.rings.list`). No upgrade step; a downgrade sees ordinary item slices.

## Events / APIs involved
- `GetInventoryItemID("player", slot)`, `INVSLOT_FIRST_EQUIPPED`, `INVSLOT_LAST_EQUIPPED` (new reads;
  add to `.luacheckrc` and `tests/wow_stubs.lua`, checked against the export).
- `C_Item.GetItemInfoInstant(id)` (already used in Rings.lua for its 1st return; now its 4th,
  `itemEquipLoc`, per `Blizzard_APIDocumentationGenerated/ItemDocumentation.lua`; the stub must return it).
- `C_Item.GetItemSpell`, `C_Item.GetItemNameByID`, `C_Item.GetItemIconByID`,
  `C_Item.RequestLoadItemDataByID`, `C_Item.GetItemCount`, `C_Item.GetItemCooldown` (already used).
- `PLAYER_EQUIPMENT_CHANGED` and the bag events the Items tab already rebuilds on: if the picker is open
  on the Gear tab, its rows rebuild (the planner checks how the Items tab does it today and does the same). Existing ring display events
  already refresh item slices; the planner checks that an equipment change refreshes the count/grey.

## Combat & taint considerations
- The picker and editor stay out of combat only (spec 011 rules unchanged).
- Using a worn item is the existing secure `type = "item"` action: no new secure code, no new
  attributes, no insecure calls.
- Reading inventory slots never writes anything Blizzard owns.

## Unproven client behavior
| Behavior the design needs | Why it's uncertain | Smallest in-game test (pass/fail) | Result |
|---|---|---|---|
| G1: `GetInventoryItemID("player", 13)` returns a worn trinket's ID; `C_Item.GetItemSpell(id)` returns a spell for an on-use trinket and nil for a passive one; `C_Item.GetItemCount(id)` is 1 for a worn item with none in bags | Inventory APIs aren't confirmed on Forever; whether `GetItemCount` counts worn items decides whether the slice is greyed | Test steps 1–2 | passed (2026-12-08, user): worn trinket in slot 13 gave its ID; `GetItemSpell` printed a name and spell ID; `GetItemCount` printed 1 with none in bags. The passive-trinket nil case wasn't tried (it's the Items tab's existing test) |
| G2: A ring item slice (`type = "item"`, `item = "item:<id>"`) uses the **worn** on-use item, out of and in combat, picked by second tap and by flick, with no failed-action message, blocked-action event or Lua error, and the slice shows its cooldown afterwards | Only bag items have been used from rings so far | Test steps 3–6 | out of combat passed (2026-12-08, user): the worn trinket's slice wasn't greyed and picking it used the trinket. **In combat: risk accepted by the user (2026-12-08)**; then seen in the in-game test (2026-12-08, A1/A2): used in combat by second tap and by flick, clean |
| G4: `C_Item.GetItemInfoInstant(id)`'s 4th return is the equip location (e.g. `INVTYPE_TRINKET`) for gear and something rule 2 excludes for a non-gear item like a Hearthstone | Only its 1st return has been used; rule 2 depends on the 4th | Test step 8 | passed (2026-12-08, user): trinket 280766 gave `INVTYPE_TRINKET`; Hearthstone 6948 gave `INVTYPE_NON_EQUIP_IGNORE` (not `""`), which rule 2 already excludes. Unit tests cover both `""` and `INVTYPE_NON_EQUIP_IGNORE` |
| G3 (record only): picking an on-use trinket slice when it's in **bags** (not worn) | Blizzard's "use" on unworn gear equips it; in combat that should be refused. The design keeps today's Items tab behavior either way, but the README should say what happens | Test step 7 | seen (2026-12-08, user, out of combat): picking the slice of a trinket taken off into bags **equips it**, even while it's on cooldown. In combat (2026-12-08, in-game test A5): Blizzard's red error "You can't do that in combat", no other messages reported. README says so (AC7) |

### In-game test (no probe addon: uses the installed Sofabound and chat commands)
Needs an on-use trinket (e.g. a PvP insignia or any "Use:" trinket) and, ideally, a passive one.
1. Wear the on-use trinket in the top trinket slot, with no copy in bags. Type
   `/dump GetInventoryItemID("player", 13)` and note the number (call it ID). Pass: a number.
2. `/dump C_Item.GetItemSpell(ID)` and `/dump C_Item.GetItemCount(ID)`. Pass: the first shows a name
   and a spell number; the second shows 1. If you have a passive trinket, `/dump C_Item.GetItemSpell(<its ID>)`:
   pass is nothing (nil). Report all the printed values.
3. Put the trinket in your bags (take it off), open the ring editor, add it to a ring from the **Items**
   tab, close the editor, then **wear it again**. `/reload`.
4. Open the ring. Is the trinket's slice greyed? (Report yes/no.)
5. Out of combat: pick the slice (second tap). Pass: the use effect fires, the slice shows the cooldown,
   no "Interface action failed", no blocked-action popup, no Lua error. If the cooldown is short, also
   try a flick once it's ready.
6. `/reload`, start combat (training dummy or a low mob), pick it again once it's off cooldown (or with
   another on-use item). Pass: same as step 5.
7. Out of combat, take the trinket off (into bags), open the ring and pick its slice. Report what
   happens (equipped? error? nothing?). Optional: try the same in combat and report.
8. (Added 2026-12-08 for the rework.) `/dump C_Item.GetItemInfoInstant(280766)` (your trinket) and
   `/dump C_Item.GetItemInfoInstant(6948)` (Hearthstone). Pass: the trinket's 4th value is
   `INVTYPE_TRINKET` and the Hearthstone's 4th is empty or `INVTYPE_NON_EQUIP_IGNORE` (seen: the latter). Report the printed values.
Remove afterwards: delete the test slice from the ring if you don't want it.

## Addon communication
None.

## Edge cases
- Trinket taken off (into bags): still listed on Gear; its slice isn't greyed (count 1) and picking it
  equips the trinket, even on cooldown (G3, out of combat). Banked/sold: count 0, greyed, not listed.
- A slice added from the Items tab before this change (e.g. an on-use trinket) keeps working; that item
  now shows on Gear (dim, already in the ring) instead of Items.
- An on-use bag, quiver or ammo item: not gear (rule 2), so it stays on Items.
- Two copies of the same item (e.g. two identical rings): one row, one slice; `item:<id>` uses
  whichever the client picks.
- Equipment or bags changed while the Gear tab is open: rows rebuild (Events above).
- Item data not cached at login: placeholder row, then the real name, as on the Items tab.
- Ring full (8 slices) or item already in the ring: refused/dim as today.
- Other locales: names come from the client.

## Out of scope
- Gear without a use effect, and equipping/swapping gear from a ring (user decision 2026-12-08: a gear
  swap feature can be its own spec; addons like TrinketMenu and ItemRack do that job).
- Slot-based slices ("Trinket 1" following whatever is worn).
- Showing which Gear rows are worn.
- Equipment sets as slices.

## Acceptance criteria
- [ ] AC1: The Add slice picker's tabs are Items, Gear, Spells, Professions, Mounts, Pets, Toys, Emotes,
  reached with LB/RB (no wrap) and the mouse; while it's open the editor is 696 px (picker 480 px,
  x offset +48) and back to 600 px after B or reopening; all eight tabs sit on one row inside the
  picker at stub widths (unit tests; in-game visual check from Design).
- [ ] AC2: The Gear tab lists one row per item ID with `C_Item.GetItemSpell` non-nil that is worn (slots
  1–19) or is gear by rule 2 in bags, deduplicated, sorted like the Items tab, with placeholders for
  uncached items; passive gear, empty slots and non-gear bag items are not listed; a row's count is copies
  in bags plus worn slots, shown above 1; with none it shows "No usable gear to show." (unit tests).
- [ ] AC2a: Rule 2 (pure function): an equip location string other than the four excluded ones is gear;
  `""`, nil and the excluded ones aren't (unit tests).
- [ ] AC2b: The Items tab lists no item that is gear by rule 2, and still lists on-use non-gear bag items
  (unit tests).
- [ ] AC2c: The Gear tab always shows the note "Only gear with a Use: effect is listed. Using gear you
  aren't wearing equips it.", empty tab included; no other tab's note changes (unit tests check the text
  and that it's shown, not its line count; in game it fits on one line).
- [ ] AC3: A on a Gear row saves `{ kind = "item", id = <itemID> }`; an item already in the ring (from
  either tab) is disabled (unit tests).
- [ ] AC4: The Gear tab's rows rebuild on `PLAYER_EQUIPMENT_CHANGED` and on the Items tab's bag events
  while it's open (unit test).
- [ ] AC5: A worn on-use item's slice is not greyed for its count while worn (unit test against the
  behavior G1 found).
- [ ] AC6: In game, picking a worn on-use trinket's slice uses it by second tap and by flick, out of
  combat and in combat, shows its cooldown, with no "Interface action failed", blocked-action popup or
  Lua error (`/reload` first).
- [ ] AC7: README "New in 0.9.4" and "What it does" mention the Gear tab (all on-use gear, worn or in
  bags; no longer on Items) and that using gear you aren't wearing equips it; CHANGELOG entry. TOC stays
  0.9.4.
- [ ] AC8: `.claude/scripts/check.sh` passes with 0 pending.

## Decisions (2026-12-08, user)
- Use-effect gear only; gear swapping is out of scope (a possible later spec).
- The slice is the item, not the slot.
- Rework (2026-12-08): the Gear tab lists **all** on-use gear, worn or in bags, with a note saying it
  lists only gear with a Use: effect; gear no longer appears on the Items tab. (Replaces "equipped gear
  only", which the user found confusing.)
- Tab named "Gear", second after Items. Editor widens to 696 px while the picker is open.
- A worn item's slice shows "1" like every item slice. Hiding counts on non-stacking items (as
  Blizzard's action bar does) would be its own small fix for every item slice.
- Joins 0.9.4 with spec 030.
- Design re-review (2026-12-08, updated ui-designer): a Gear row's count is copies in bags plus worn,
  shown above 1; picker refusals stay in chat here, with a separate cleanup spec later.

## Open questions
None.
