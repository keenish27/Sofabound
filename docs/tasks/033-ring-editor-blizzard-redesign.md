# Tasks for 033: Ring editor and pickers in Blizzard's Forever design language
Spec: docs/specs/033-ring-editor-blizzard-redesign.md

| Task | Title | Depends on | Sensitive | UI | Status |
|---|---|---|---|---|---|
| T1 | Add the bar reader, the hold and re-pick calls and the placing session | none | yes | no | done |
| T2 | Add the shared art and tooltip helpers and build the Place panel | none | yes | yes | done |
| T3 | Switch Place to the new flow and remove the slot picker | T1, T2 | yes | yes | done |
| T4 | Change the focus map and the footer prompts | T3 | no | yes | done |
| T5 | Resize and move the window, add the header, bottom strip, sounds and focus glow | T2, T4 | no | yes | done |
| T6 | Draw the ring cards, New Ring, the slot grid and the held look | T5 | no | yes | done |
| T7 | Add the docked popup and move Rename, Delete and Clear into it | T6 | no | yes | done |
| T8 | Move the Add slice picker into the popup with side tabs | T7 | no | yes | done |
| T9 | Draw the Mount Journal rows and "In Ring", and update the README | T8 | no | yes | done |

Why this order: Place comes first, because the old slot picker uses the confirm panel, the taller window
and the Back button, which later tasks remove. T1 and T2 add code nothing calls yet. T3 switches over and
deletes the old picker in one step. The window changes before the popup, and the popup is made
for the two small dialogs before the Add picker moves in. The addon works after every task.

Temporary states between commits of this branch, all meant:
- T5-T7: the old Add picker (top tabs, drawn over the grid) still widens the window and keeps the Back
  button. T8 removes both, so **AC1's "never changes size" holds only from T8**.
- T5: the old ring rows and slots sit in the new window. T6 redraws them.
- T4-T6: the footer says "New Ring" while the row still says "Add ring". T6 changes the row.

README.md is updated in **T9**. No task changes the TOC version or `CHANGELOG.md`: the release step does.

## Shared decisions
Design choices within the spec, which always comes first. Names are fixed unless a task says otherwise.

### For coders: before handing in (T3 onward; user decision, 2026-12-12)
Both must-fix findings in T3's first review were misses of these two checks:
- **Who else uses it:** for every function, field or event whose behavior you change, including when a value is true or
  nil, search `Sofabound/` for each use and check it still works. `RingEditor.IsShown()` turned false while placing,
  which let other modules take the controller keys. Add a test where another module depends on the change.
- **Removed tests:** for every test you delete or weaken (`git diff HEAD -- tests`), check whether the addon still does
  what it covered. If it does, keep or replace the test.

Report both in your hand-in: the uses you checked, and each test removed with why.

### For coders: what to load (T3 onward; user decision, 2026-12-12)
Aim for under about 200k tokens in total. T3's coder reached 366k, much of it long stretches of test files.
- `tests/wow_stubs.lua`, `tests/static_spec.lua`, `tests/ring_editor_spec.lua` and `tests/ring_editor_style_spec.lua` are
  very large: search them first (`grep -n` for the function or the `describe`/`it` line), then read only those parts.
- While working, run only the spec files you're changing, and run `.claude/scripts/check.sh` before handing in.
- This is about order, not a limit: **read anything you need to be sure**, and never skip a check to save tokens.

### Files
| File | What | From |
|---|---|---|
| `RingBarReader.lua` (new) | the only new reader of Blizzard's main bar | T1 |
| `RingPlaceSession.lua` (new) | pure: what is held, the undo log, what a press does | T1 |
| `RingEditorArt.lua` (new) | pure drawing helpers: borders, focus glow, red button width, sounds | T2 |
| `RingEditorTooltip.lua` (new) | the editor's only use of the shared tooltip | T2 |
| `RingEditorPlacePanel.lua` (new) | the Place panel's frames and footer, no logic | T2 |
| `RingEditorPlace.lua` (rewritten) | keys, starting and ending placing | T3 |
| `RingEditorList.lua` (new) | ring cards and New Ring | T6 |
| `RingEditorPopup.lua` (new) | docked popup, dim, Rename and confirms | T7 |
| `RingBarPicker.lua` (deleted) | the old slot picker | T3 |

TOC order: `RingBarReader` after `RingBarLayout`; `RingPlaceSession` after `RingBarActions`;
`RingEditorArt` and `RingEditorTooltip` just before `RingEditor`; the other `RingEditor*` files after it.
`RingEditor*.lua` file counts in `tests/static_spec.lua` (6, 6 and 7 today) change with each new file.

### Storage slots and bar reads (T1, T3)
- `RingBarReader.ActiveSlot(index)`: index 1-8, from
  `GamepadMainActionBarFrame.PageUnit:GetActiveBar():GetActionButtonByIndex(index):GetID()`. Returns a
  plain number (0 means locked), or nil when anything is missing, raises or is secret.
  `RingBarReader.Page()`: `PageUnit:GetCurrentPage()`, same rules. Reads only, each under `pcall`.
- The read slot is trusted as it is, and checked only with
  `C_GamepadUI.IsValidGamepadActionStorageSlotIndex`. Don't also require it to be on pages 1-3: the
  active bar can be a stance bar, whose slots are outside `RingBarLayout.StorageSlot`'s formula.
- Fallback, only when `ActiveSlot` is nil: `RingBarLayout.IDFromTriggers(index, left, right)` gives the
  page-unit ID (none 1-8, LT 9-16, RT 17-24, both 25-32), then `StorageSlot(page, id)`. With no page
  either, the slot is locked.
- `RingBarLayout.FromStorageSlot(slot, first, consts)` returns `page, id`, or nil for a slot outside the
  standard pages. It's only for the chat labels, which already fall back to "that slot".

### Held things (T1, T3)
- A held thing is a table of plain values: `{ kind, arg, id, name, icon, ringID, body }`. `kind` is the cursor type,
  `arg` what the re-pick needs, `id` what the re-picked cursor is checked against. Never a frame or a function.
- By type, from the saved `info = { GetCursorInfo() }` (Blizzard's table: `ActionBarEditFrame.lua:871-923`):

  | `kind` | `arg` | `id` | Re-pick | Tested |
  |---|---|---|---|---|
  | `spell` | `info[4]` | none | `C_Spell.PickupSpell(arg)` | P12 |
  | `item` | `info[2]` | none | `C_Item.PickupItem(arg)` | P12 |
  | `macro` | `info[2]` | none | `PickupMacro(arg)` | P12 |
  | `petaction` | `info[3]`, its pet spell book slot | `info[2]` | `C_SpellBook.PickupSpellBookItem(arg, Enum.SpellBookSpellBank.Pet)` | no, P14 |
  | `flyout` | `info[4]`, its player spell book slot | `info[2]`, the flyout ID | `C_SpellBook.PickupSpellBookItem(arg, Enum.SpellBookSpellBank.Player)` | no, P14 |
  | `equipmentset` | `info[2]`, the set's **name** | `info[2]` | `C_EquipmentSet.PickupEquipmentSet(C_EquipmentSet.GetEquipmentSetID(arg))`, looked up at each re-pick | no, P14 |

- Anything else is refused: a mount, an outfit (Blizzard can move one, but the spec's list leaves it out), a
  missing, secret or wrongly typed value, and a pet action with slot 0 (the pet doesn't know it;
  Blizzard refuses it too, `:664` and `:792`).
- **Name and icon** are read from the slot before the pick-up, with `RingBarActions`' existing lookups
  (`C_ActionBar.GetActionTexture` for the icon). When that gives nothing, use Blizzard's source (`:219-254`):
  `C_SpellBook.GetSpellBookItemInfo(arg, bank)`'s `name` and `iconID` for a pet action or flyout, and
  `C_EquipmentSet.GetEquipmentSetInfo(setID)`'s first two returns for a set. A pet action tries the spell book
  first for its name: its slot reads as `spell` with subtype `pet` (`:760-763`). All of these can return nothing.
- **The untested types are tried before anything changes.** `TakeOff` puts the action back on its slot, re-picks
  it by type and checks the cursor. Only then does it take the action off for good. If the try fails, the
  slot is unchanged and the player gets the red refusal.
- **A re-pick is checked:** the cursor must have the held thing's `kind`, and its `id` where the table gives one. Spell
  book slots can move when something is learned or the pet changes, so a wrong action is cleared and counts as
  `gone`. Spells have no `id` check: a spell that replaces another might come back with a different ID.
- **No silent loss.** `gone` when placing: the red line names the action and it counts as unbound (spec "Edge
  cases"). On Cancel, Escape or combat: the red line names each action that couldn't be put back.
- Macros are sorted by name, so an index can move. Save the macro's name and body (`body`) too, and before a re-pick find the
  index again by name and body if the macro at the saved index differs (names can repeat).
- `PlaceAction`, `PickupAction` and the type pickups stay in `RingBarActions.lua`.

### The undo log (T1)
Every change to a slot adds `{ slot, before }`, where `before` is the held thing that was there, or nil for
empty. Cancel walks the log backwards: with a `before`, re-pick it and place it on the slot; without one,
empty the slot. It never depends on what is held now, so it also covers long chains.

### When placing can start (T3)
`RingBarActions.Available()` only checks that the API functions exist, and they may exist with Gamepad UI
off. The spec's rule is "Gamepad UI off". So Y starts placing only when
`RingBarActions.Available() and ControllerUI.IsGamepadStyle()`. Otherwise it gives the red drag hint.

### Placing: names, keys and how it ends (T2, T3)
- Panel `SofaboundRing_PlacePanel`, footer `SofaboundRing_PlaceFooter`, key buttons
  `SofaboundRing_Place_1` to `_8`. The panel's name goes in `UISpecialFrames` once, for Escape.
- The binding owner is a plain frame of the Place code, never the editor.
- Keys come from `GetBindingKey("GAMEPADACTIONBUTTON" .. i)`, read at the start of each placing. If one gives
  nothing, use the confirmed key (`docs/client-facts.md`, "Gamepad buttons and the gamepad action bar").
- "B" and "X" mean `PAD2` and `PAD3`, the keys the footer shows, whichever index they're bound to.
- Keys act on the press. The key buttons take no mouse, are 1x1 and transparent, like the editor's.
- The editor's 0.2 s check that it still owns its keys is copied for the 8 keys, out of combat only.
- One function ends placing, with a reason. `placed`, `unbound`, `cancelled` and `back` bring the editor
  back. `closed` (Escape, Alt-Z, anything that hides the panel), `combat` and `loading` don't. Every reason
  but `placed`, `unbound` and `back` runs the undo. It runs once, even if hiding the panel calls it again.
- `/sofa rings` or "Edit rings" while placing: placing ends as Cancel, then the editor opens as usual.

### New wording the spec leaves open (T2, T3; the design review checks it)
| When | Text | Where |
|---|---|---|
| Y with the bar unavailable | "Drag the ring onto an action bar to place it." | red |
| A type that can't be held | "That action can't be moved. Nothing changed." | red |
| An undo or re-pick failed | "Couldn't put <name> back on your action bar." | red |
| X drops another action | "Unbound <name>." | chat |
| X on an action Blizzard won't unbind | `ERR_GAMEPAD_CANNOT_CLEAR_ACTION`, else "That action can't be unbound." | red |
| The ring's macro is gone while placing (user, 2026-12-12) | "The <macro> macro no longer exists. Place the ring again to make a new one." | red |

Every other refusal keeps today's text.

### Window geometry (T5-T8)
- One anchor: the window's TOPLEFT to the parent's CENTER, x = -offset, y = `HEIGHT / 2`. `offset` is
  `(640 + 410) / 2` = 525, or half the parent's width when that is smaller, so the editor stops at the screen's
  left edge. The popup is then kept on screen and overlaps the editor's right side (Decisions).
- `Internal.GRID_X, GRID_Y` = 216, -120 is the grid inset's corner, for panels and the Style row.
  `Internal.CELL_X, CELL_Y` = 224, -128 is the first cell.

### Art and looks
- Every atlas goes through `RingEditor.SetArt` / `NewArt` or `RingEditorArt`, checked with
  `ControllerUI.HasAtlas`, with the Art table's fallback. Atlas and font names are constants.
- `ChoiceBox.FocusColor()` (new, T2) returns `OutlineColor` for the CVar `GamepadFocusStateColor`, so no
  other file reads the CVar.
- `RingEditorArt.NewFocusGlow(parent, anchor, spec)` makes a mouse-off frame with one texture. Show it only
  through `RingEditorArt.ShowGlow(glow, shown)`, which colours it at every show. Callers pass
  `ControllerUI.IsGamepadStyle()`, asked at every draw.
- Don't write `FrameGlow`, `SmartNavigation` or the gamepad edit frame's name in these files.
  `tests/static_spec.lua` bans some of them in comments too.
- Focus and hover keep spec 024's two flags (`focusLook`, `hovered`) and one draw function per control.

### Tests
- Stubs are written from the Blizzard export (cite paths and lines), never copied, and checked against it
  before handing in. `tests/wow_stubs.lua` is at Lua's 200-local limit: put helpers in a `do` block or on `M`.
- Blizzard globals and APIs are added to `.luacheckrc` by the first task that reads them, with a comment
  saying where they come from. Update the existing comments that say "only in <file>".
- Change an existing test only where this spec changes looks, layout, focus order or wording. Delete
  tests of removed code in the same task. List both in the record.
- Line numbers in the task files are from before T1. Later tasks should find sections by function or
  `describe` name.
- `tests/static_spec.lua` pins some lines (`GLOBAL_LINES`, `PINNED`). Update them deliberately.
- `.claude/scripts/check.sh` exits 0 with 0 pending after every task.
- When changing code with a long header comment, shorten the parts you touch (CLAUDE.md "Comments").

## Acceptance criteria map

| AC | Tasks |
|---|---|
| AC1 | T5 (size, anchor); T7 (popup open and close doesn't change the size); T8 (the widening is gone) |
| AC2 | T6 |
| AC3 | T6 |
| AC4 | T4 (Place button gone, order); T5 (strip, fonts, widths); T8 (Back button gone) |
| AC5 | T7 (popup, dim, clicks, drops, Rename, confirms); T8 (Add and its Cancel) |
| AC6 | T8 (tabs, indicators, header, stepping, add and focus); T9 (rows, "In Ring", duplicate refusal) |
| AC7 a, b, d, g, h | T3 (the flow in the editor); T1 (the session and calls under it) |
| AC7 c, e, f | T1 (slot resolving, holding and re-picking all six types, refusals); T3 (through a key press); T2 (the panel shows the held thing) |
| AC7 i | T1 (reader check); T3 (static test over all files) |
| AC8 | T6 |
| AC9 | T4 (focus map and browse, move, list and picker prompts); T2, T3 (placing prompts); T7 (Rename and confirm prompts) |
| AC10 | T2, T5, T6, T7, T8, T9, each for its own art and fonts |
| AC11 | Every task |
| AC12-AC16 | In-game test plan (addon-tester) |
| AC17 | T7 |
| AC18 | T5 (editor); T7 (popup and its buttons); T8 (category); T3 (placing plays none of its own) |
| AC19 | T2 (Place panel and title box); T5 (editor); T7 (popup, and only one at a time) |

## Decisions
From the user, 2026-12-12. All are in the spec.
- **Pet actions, flyouts and equipment sets** are held and re-picked like the other types, in T1. The risk of not
  testing them first is accepted (spec row P14).
- **Screens under about 1050 wide:** the editor stops at the screen's left edge, and the popup stays on screen
  and overlaps the editor's right side (T5, T7, T8).
- **The Add picker's category** is remembered in memory until the editor closes, then starts on Items
  again. Placing hides the editor without closing it, so the category is kept. Nothing is saved (T8).
- **X (Unbind) refuses what Blizzard refuses:** a held pet action while `PetHasActionBar()`, and the flyout with
  ID 253 (hunter aspects). Red text, and the action stays held (T1, T3).

Notes for the test plan:
- A pet action, a flyout and an equipment set: replace each with the ring, place it on another slot, and do it again
  with Cancel. Each time the action is where it should be, the cursor is empty, and there's no Lua error,
  failed-action or blocked-action message. Afterwards Escape and a cast in combat work. A red "can't be moved" line
  with the slot unchanged means the re-pick doesn't work for that type: record it. Also dismiss the pet while
  its action is held. Add the results to `docs/client-facts.md`.
- Loading screen while holding (spec row P15, untested, risk accepted): hold a replaced spell, then take a portal,
  hearthstone or instance entrance. After loading the spell is on its slot, is still there after a `/reload`, and there's no
  failed-action message or Lua error. If it fails, undo after `PLAYER_ENTERING_WORLD` or repeat the red line there.
- Escape, Alt-Z and a loading screen while holding run the undo from the panel's `OnHide` or an event.
  P13 showed `PlaceAction` works from an event with no key press, but these three paths weren't tried.
- A held macro after another macro was made or deleted. A stance bar showing while placing.
- Opening bags while placing: the panel stays and the 8 keys still place.
- Whether Blizzard's page numbers show while a trigger is held (Design "Place panel").
- From T1, out of combat, once normally and once in a stance or form that swaps the bar, RECORD:
  `/dump C_GamepadUI.GetFirstGamepadActionStorageSlotIndex(), C_GamepadUI.GetFirstGamepadPetActionStorageSlotIndex(), C_GamepadUI.GetFirstGamepadActionBarStorageSlotIndexForActiveStance(), C_GamepadUI.IsValidGamepadActionStorageSlotIndex(C_GamepadUI.GetFirstGamepadPetActionStorageSlotIndex())`.
  Expected: the stance number is above the first, and the 8 pet numbers overlap no gamepad slot. Then place a ring on the
  stance bar. A red "can't be changed" line there means a range assumption is wrong; nothing is lost.
- With a possess bar showing, all 8 buttons refuse (B and X with no trigger do their footer actions) and the bar is unchanged.
- A slot whose macro no longer exists is refused (Blizzard clears it and places).
- Cancel after moving a spell that is on two slots.
- From T2, the Place panel: hold a spell, then an item. The tooltip sits at the panel's top right. End by B, X, Escape,
  Alt-Z and combat: no tooltip stays. Then hover a bag item, a unit and an action button, and use the bar in combat:
  normal tooltips, no Lua error or failed-action message. Record it in `docs/client-facts.md`.
- The Place panel's look: both backgrounds textured, not flat black; the title box's glow over the top border with no seam;
  the panel grows downwards with its footer; the glow in gold, black and blue; a long name cut inside the border.
- From T3: `/reload`, and separately log out, while holding a replaced action. RECORD where the action ends up (the undo
  doesn't handle either).
- With the AH Buy dialog, then the quantity picker, open behind the Place panel: only the panel's B and X act.
- Open a ring with the mouse while placing: it closes at once and the panel stays.
- Delete the ring's macro while placing: the long red line is readable and not cut off.
- From T4: the footer on a filled slot, its longest row, fits under the editor. LB / RB shows as one prompt with both icons.
- From T5, with a controller: focus a ring card, then Delete, Clear and Change Name. The whole arrow shows over the border and
  glow, in gold, black and blue. With the confirm, Rename or Style list open, no arrow shows over it, and it returns on cancel.
- The editor glow's bottom edge doesn't spoil the footer's top edge or icons (they overlap by 10 px).
- The header's icon, name and count look level, and a long name is cut with an ellipsis.
- From T6, with 8 rings: the last card's art passes the inset's bottom border by 2 px. Look at it normal, hovered and selected.
- Hover and select a middle card: no cut edge or seam where its art overlaps the next card by 5 px.
- Start a move and stay on the slot, then repeat with a mouse slice drag: the gold glow is clear, the pressed frame is readable
  under it, and there's no double border (the normal frame stays under the pressed one).
- The focus arrow lines up between the last card and New Ring, and on slots doesn't cover the name in the cell to its left.
- A two-line slot name stays inside its cell in both rows.
- From T7: with Rename, Delete and Clear each open, drag-release and click-drop an item over a slot, another card, New Ring and
  a gap. It lands once on the slot or card, and not at all elsewhere. The bright selected card takes clicks like the dim.
- Delete confirm with an 8-character name: the question clears Yes / No. Centred Yes / No looks right over the corner art.
- Rename to a name whose macro is taken: both red lines are readable above the buttons (about a pixel apart).
- The selected card is bright over the dim, with no cut edge against the next card.
- Narrow screen or large UI scale: the popup stays on screen over the editor's right side, and B, Cancel / No and Escape work
  with the close X covered.
- With Rename open, delete another ring by slash command, if chat can be used: the typed name stays and the bright card follows.
- From T8: the Add popup's title clears the top border. The Gear note's two lines aren't cut off and clear the subtitle and the list.
- The rows, the scroll bar and its arrows clear the inset's border, with the note (Gear, Toys) and without.
- Side tabs touch the popup's right border with no gap, and the mask cuts the icons cleanly. The LB and RB icons clear the first and last
  tabs and look centred on them.
- The focus arrow shows whole over the popup's left border and glow, in gold, black and blue.
- Narrow screen or large UI scale: all 8 side tabs and both key icons stay on screen. Opening Rename afterwards puts the popup back
  in its normal place.
- A side tab's tooltip sits at the tab's top right, like Blizzard's Collections tabs.
- From T9: the focus arrow can cover about 7 px of a row's icon. The icon stays recognisable.
- The row background and highlight are wider than in the Mount Journal (275 px against 208): the ends don't look smeared, and the
  highlight is clear from the couch on normal and greyed rows, with focus and with the mouse.
- "In Ring" clears a long two-line name, and a name too long for two lines is cut with an ellipsis. The faded stack count on a
  greyed row looks meant.
- Scroll a list that mixes greyed and normal rows: no grey is left behind and names stay left-aligned. Half-shown rows are cut
  cleanly at the inset's edge, with the note (Gear, Toys) and without.
