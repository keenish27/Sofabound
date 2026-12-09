# Tasks for 031: On-use gear slices in rings
Spec: docs/specs/031-ring-gear-slices.md

| Task | Title | Depends on | Sensitive | UI | Status |
|---|---|---|---|---|---|
| T1 | Add the gear rule, the Gear list and the gear-free Items list | none | no | no | done |
| T2 | Add the Gear tab to the Add slice picker, widen it, and the 0.9.4 notes | T1 | no | yes | done |

T1 is the data side, in `RingData` and `RingPicker` plus the stubs: rule 2 as a pure function, the
`RingPicker.Gear` list (worn and bag gear with a use effect), the Items list without gear, and an
equipment-change refresh for open rings. After T1 the editor has no Gear tab yet, so on-use **bag** gear
can't be added from the picker until T2 (worn gear never could). The addon loads and works otherwise.
That gap is only between two commits of the same unreleased branch. T2 adds the tab (the only visible
part), the note, the wider picker, the editor's equipment-change rebuild and the docs.

Both tasks are `Sensitive: no`. Neither touches secure frames, snippets, bindings, combat-locked calls,
saved data or Blizzard frames. A gear slice is an ordinary `{ kind = "item", id }`, used by the
existing secure `type = "item"` action (`Ring.lua` is unchanged). The new API calls only read inventory
slots and item info. T2 is `UI: yes` (the spec's Design: tab, width, note, rows, empty line, footer). T1 is
`UI: no`: it changes which rows the lists return, not how anything is drawn.

The TOC is already 0.9.4 (spec 030). No task changes it. T2 checks it and adds the CHANGELOG line and
README text. There is no separate release task.

## Shared decisions
These are design choices within the spec, which always comes first. Names are fixed unless a task
says otherwise.

### Rule 2: what counts as gear (`RingData`, T1)
- `RingData.IsGearEquipLoc(equipLoc)`: true when `equipLoc` is a string, not `""`, and not one of
  `INVTYPE_NON_EQUIP_IGNORE`, `INVTYPE_BAG`, `INVTYPE_QUIVER`, `INVTYPE_AMMO` (kept in a private set in
  `RingData.lua`). False for anything else (nil, numbers, tables). Pure, never raises. Like the other
  `RingData` rules, callers pass only plain, non-secret values. `RingPicker` checks for secrets first.
- In `RingPicker`, a local `IsGearItem(id)` reads the 4th return of
  `C_Item.GetItemInfoInstant(id)` through the file's `CallAPI` (works uncached, probe G4). A missing API,
  nothing returned, a non-string or a **secret** value counts as **not gear**: the item stays on Items.

### Worn slots (`RingPicker`, T1)
- Slots `INVSLOT_FIRST_EQUIPPED`..`INVSLOT_LAST_EQUIPPED` (export:
  `Blizzard_FrameXMLBase/Constants.lua:136-155`, 1 and 19), read from `_G` at call time. They're used
  only when both are plain whole numbers with `0 <= first <= last <= 30`. Otherwise 1..19 (spec Behavior 3).
- `GetInventoryItemID("player", slot)` is looked up in `_G` at call time and called under `pcall`. It's an
  old global, not in the generated docs. Blizzard calls it like this in
  `Blizzard_BoostTutorial/Blizzard_TutorialLogic.lua:1149`. A result that isn't a plain positive number
  (nil for an empty slot, secret, junk) is skipped.

### Gear rows (`RingPicker.Gear`, T1)
- `RingPicker.Gear(slices)`: kind `"item"`, built with the existing `AddItem` / `Finish` path, so one
  row per item ID, the use-effect test (`C_Item.GetItemSpell`), placeholders for uncached names, the
  load request, the sort (`Order`) and `disabled` (already in the ring as kind `"item"`, same ID) all
  match Items.
  1. Bag scan (bags 0..`BagLast()`, the Items loop): only items where `IsGearItem(id)` is true.
  2. Worn slots: each plain positive ID gets `AddItem(byID, skip, id, 1, nil)` with **no** gear check
     (worn is gear by definition). An ID that's already a row gains 1 in its count, and an ID in `skip`
     (no use effect) stays out. The icon comes from `GetItemIconByID`, or the question mark while loading.
- So `count` = stacks in bags + 1 for each worn slot holding the ID (Design "Rows"). The row has no
  "worn" field, and nothing tells a worn row apart.
- Factor the bag loop into one local helper that both `Items` and `Gear` call with a keep-test (Items:
  not gear, Gear: gear), rather than copying it.
- `LISTS.gear = "Gear"` in T1, so `Rows("gear", ...)` routes there. `"gear"` joins `RingPicker.TABS` only in T2.

### Items without gear (`RingPicker.Items`, T1)
- The bag scan skips every item where `IsGearItem(id)` is true, **before** `AddItem`, so gear never
  gets a name lookup, a load request or a placeholder on Items. Non-gear on-use items (potions, food,
  Hearthstone, on-use bags or quivers or ammo) are listed as today. Saved slices aren't touched.
- `/sofa ring add <name>` scans bags itself (`Rings.lua`, not `RingPicker.Items`) and is unchanged
  (spec: no new slash command, nothing about the slash path).

### The Gear tab (T2)
- `RingPicker.TABS` and `RingEditorState.PICKER_TABS`:
  `{ "items", "gear", "spells", "professions", "mounts", "pets", "toys", "emotes" }`.
- `RingEditor.PICKER_TAB_LABELS.gear = "Gear"`. `RingEditor.EMPTY_TEXTS.gear = "No usable gear to show."`
- `RingPicker.GEAR_NOTE = "Only gear with a Use: effect is listed. Using gear you aren't wearing equips it."`.
  `NOTES.gear` always returns it, so `RingPicker.Note("gear")` is never nil. Comments say that on Gear it's
  a permanent explainer, not a filter warning (Design "Note line"). No other tab's note changes.
- Tab art, padding (-6), min (40), max (96), `PICKER_TAB_X = 64`, title and fonts don't change.

### Wider picker (T2)
- `PICKER_EXTRA_W` 64 → **96** (`RingEditor.lua`), so `Internal.PICKER_WIDTH` = 600 - 200 - 16 + 96 =
  **480**, and the editor is **696** wide while the Add slice picker is open, with the anchor
  `{ "TOP", UIParent, "CENTER", 48, 176 }`. Nothing else in `DrawWindowSize` changes. Browse, the slot
  picker and the confirm panel stay 600 / x 0.
- Stub fit: tabs 44 + **40 (Gear)** + 50 + 80 + 50 + 40 + 40 + 50 = 394 px, so the row ends at 64 + 394 = **458**
  of 480. The last tab's Right art reaches 465.
- Flat fallback cells: `FLAT_TAB_W` 52 → **50** (64 + 8 × 50 = 464 ≤ 480).
- Rows, name column (+32), note width, scroll bar and the empty line follow from `PICKER_WIDTH`
  (spec 030's wiring). Check that nothing else hard-codes 448 or 664.

### Events
- **Editor (T2):** `PLAYER_EQUIPMENT_CHANGED` (`Blizzard_APIDocumentationGenerated/
  PaperDollInfoDocumentation.lua:384-386`) joins the editor's `RefreshShown` events, registered under
  `pcall` like the collection events. The editor already rebuilds the open picker's rows on
  `BAG_UPDATE_DELAYED` and `GET_ITEM_INFO_RECEIVED` / `ITEM_DATA_LOAD_RESULT` through `RefreshShown` →
  `FlushQueued` → `RebuildAddPickerRows`, which keeps focus on the same kind and ID. So Gear uses the
  same path, and nothing tab-specific is needed.
- **Open rings (T1), the planner's check:** a slice's count is `C_Item.GetItemCount(id)`, which counts
  worn items (G1). Putting gear on or taking it off moves it between a slot and the bags, so the count
  doesn't change, and the bags change fires `BAG_UPDATE_DELAYED`, which `Rings.lua` already sends to
  `UpdateOpenRings`. A worn item that leaves without a bag change (destroyed, say) would only fire
  `PLAYER_EQUIPMENT_CHANGED`. So T1 adds that event to `Rings.lua`'s `UpdateOpenRings` list, under `pcall`
  (a cheap insecure redraw of open rings only, no attribute writes). Cooldowns already come through
  `BAG_UPDATE_COOLDOWN` / `SPELL_UPDATE_COOLDOWN`.

### Tests
- Stubs are written from the Blizzard export (cite paths and lines in comments), **never copied**.
- T1 adds to `tests/wow_stubs.lua`:
  - `wow.inventory` (slot → item ID, cleared by `Reset`).
  - `GetInventoryItemID(unit, slot)`: `wow.inventory[slot]` for `"player"`, nil otherwise.
  - The globals `INVSLOT_FIRST_EQUIPPED = 1` and `INVSLOT_LAST_EQUIPPED = 19`, restored by `Reset` so a
    test can change them.
  - An `equipLoc` field on `wow.items` entries that `GetItemInfoInstant` returns 4th (default `""`, as
    today).
  - `GetItemCount` keeps returning the entry's `count`. Tests set it to what the client would give
    (worn counts, G1).
- `tests/wow_stubs.lua` is at Lua's 200-local limit: nest new helpers in a `do` block or on `M`, never
  as file-level locals.
- `.claude/scripts/check.sh` exits 0 with 0 pending after every task.

## Acceptance criteria map
Each task adds unit tests for its part. The addon-tester puts the in-game parts in the test plan.

| AC | Tasks |
|---|---|
| AC1 | T2 (order, labels, LB/RB, mouse, 696/480/+48, back to 600, stub fit, flat cells); in-game visual check in the test plan |
| AC2 | T1 (`RingPicker.Gear`: worn + bag gear, dedup, sort, placeholders, count, exclusions); T2 (rows drawn, count text above 1, "No usable gear to show.") |
| AC2a | T1 (`RingData.IsGearEquipLoc`) |
| AC2b | T1 (`RingPicker.Items` without gear) |
| AC2c | T2 (note text and shown on Gear, empty tab included; other tabs unchanged); one-line fit in the test plan |
| AC3 | T1 (`disabled` for an item already in the ring); T2 (A on a Gear row saves `{ kind = "item", id }`, a dim row refuses) |
| AC4 | T2 (rebuild on `PLAYER_EQUIPMENT_CHANGED` and `BAG_UPDATE_DELAYED` with Gear open) |
| AC5 | T1 (a worn item's slice with count 1 isn't greyed; open rings redraw on `PLAYER_EQUIPMENT_CHANGED`) |
| AC6 | In-game test plan only (existing item slice action; no task changes `Ring.lua`) |
| AC7 | T2 (README "New in 0.9.4", "What it does", CHANGELOG, TOC checked) |
| AC8 | Every task |

## Gaps
None. G1, G4 passed and G3 was seen on 2026-12-08. G2 passed out of combat; in combat the risk was
accepted by the user on 2026-12-08 (spec "Unproven client behavior"). No task depends on more.

Notes for the test plan (not gaps):
- AC6 in combat is the risk the user accepted. The test plan should still ask for it, with `/reload` first,
  when an on-use trinket is off cooldown.
- G3 in combat (picking an unworn gear slice) is untested, and the addon adds nothing there. Record what
  happens if the user tries it.

## Questions for the user
None.
