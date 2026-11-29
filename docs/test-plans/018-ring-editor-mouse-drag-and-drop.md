# Test plan 018: Mouse drag and drop in the ring editor

Spec: docs/specs/018-ring-editor-mouse-drag-and-drop.md
Tasks: docs/tasks/018-ring-editor-mouse-drag-and-drop.md
Branch: spec/018-ring-editor-mouse-drag-and-drop
Client: WoW Forever, Interface 16001. Release under test: v0.7.6

Automated checks already passed: luacheck 0 warnings / 0 errors (50 files); busted 1908
successes / 0 failures / 0 errors / 0 pending with the Blizzard export; TOC `## Version: 0.7.6`
equals the newest CHANGELOG heading `## 0.7.6`; every `.lua` file is in the TOC (`RingEditorDrag.lua`
sits right after `RingEditorPlace.lua`); Interface 16001; SavedVariables unchanged. Unit tests cover
the cursor-to-slice mapping, drops on slots, the slot area and ring tabs (drag-release and click),
refusals leaving the cursor alone, the once-per-release guard, every non-browse mode and combat,
slice drags (swap, move to end, own slot, non-slot, off the window), the pointer icon, every cancel
path, ring tab drags with `PickupMacro`, and static checks (exactly one `PickupMacro(` call outside
the spec 009/016 files, inside `PickUpRingMacro`). The stubs can't model the real client's order of
`OnClick`, `OnReceiveDrag`, `OnDragStop` and `OnMouseUp` on one release, real hit testing, strata,
or what Blizzard's bars do with a dropped macro. This plan covers those.

Decisions in force: Escape during a slice drag closes the editor (cancelling the drag, no change).
Dragging a slice onto an action bar removes it (it is never on the game cursor). A ring tab drag
brings back the cursor path for mouse drags only; Y and **Place on action bar** still open spec
016's slot picker.

## Setup

Install per CLAUDE.md "Installing" (delete the installed `Couchcraft/`, copy the repo's in), then
`/reload`. `/cc` shows v0.7.6. Keep `/console scriptErrors 1` on. You need:
- mouse and keyboard; a controller connected for steps K and the gamepad bar in step H;
- two rings, `1` with 3 to 4 slices and a second one with 2 slices; one empty ring is handy;
- in bags: a usable potion or food not in any ring, and an item already in ring 1 (for duplicates),
  plus a non-usable item (a quest item or gray);
- a spell in the spellbook, a profession skill (spellbook Professions page), a mount, a battle pet
  and a toy you own;
- a macro, equipment set or the Hearthstone-like "money" (pick up gold from the bags) for the refusal;
- for step I: a character with a free macro slot, and later with all 18 character macro slots full.

Signal for taint or errors (taint.log isn't written on Forever): **no Lua error popups, no
"Interface action failed", no ADDON_ACTION_BLOCKED, no "blocked from an action only available to
the Blizzard UI"**. Any of these in any step is a FAIL: note the step.

Tags: **[E]** essential, **[N]** nice-to-have. **RECORD** steps need an exact answer written down;
they settle the "Unverified" lines in the task Records.

## A. Client facts to record first (unverified lines, AC2, AC15)

For each, pick the thing up with the mouse (it hangs on the cursor), then in chat run
`/dump GetCursorInfo()` (macro it, or open chat with the keyboard; the cursor item stays held while
you type). Press Escape or put it back afterwards.

| # | Pri | Do | Expected | AC |
|---|---|---|---|---|
| A1 | E | `/dump select(4, GetBuildInfo())` | 16001. | AC14 |
| A2 | E | **RECORD** a bag item on the cursor, then `/dump GetCursorInfo()`. | `"item", <itemID>, ...`. | AC2 |
| A3 | E | **RECORD** a **toy** from the toy box (Collections) on the cursor, `/dump GetCursorInfo()`. | Expected `"item", <itemID>` (the ring then stores a `toy`). If it is another type, write it down: toy drops will say "Rings can't hold that." | AC2 |
| A4 | E | **RECORD** a **profession skill** from the spellbook Professions page on the cursor, `/dump GetCursorInfo()`. | Expected `"spell", <slot>, <book>, <spellID>` with the spellID as the **4th** value. Write down all returns. If it is another type or the spellID is elsewhere, profession drops fail: note it. | AC2 |
| A5 | E | **RECORD** an ordinary spellbook spell on the cursor, `/dump GetCursorInfo()`. | `"spell", <slot>, <book>, <spellID>` (4th = spellID). | AC2 |
| A6 | E | **RECORD** a **mount** from the Mount journal on the cursor, `/dump GetCursorInfo()`; confirm the **2nd** return is the mountID: `/dump C_MountJournal.GetMountInfoByID(<2nd return>)`. | `"mount", <id>, ...`; the second `/dump` prints that mount's name (a valid mountID, not a journal list index). If it prints the wrong mount or nil, note it: mount drops add the wrong thing. | AC2 |
| A7 | E | **RECORD** a **battle pet** from the Pet journal on the cursor, `/dump GetCursorInfo()`; then `/dump C_PetJournal.GetPetInfoByPetID(<2nd return>)`. | `"battlepet", "<petGUID>"`; the second `/dump` prints a speciesID first. | AC2 |
| A8 | N | **RECORD** `/dump GetTime()` twice in one macro line: `/run local a,b=GetTime(),GetTime() print(a==b)` | true or false. Write it down (the once-per-release guard keys on GetTime; see D4). | AC4 |

## B. Drag in from the game (AC1, AC2, AC15)

Open `/cc rings`, select ring 1 (the editor must be in browse mode: no picker open).

| # | Pri | Do | Expected | AC |
|---|---|---|---|---|
| B1 | E | Drag the bag potion onto an **empty** slot of ring 1 and release. | Added at the end (next free slot), regardless of which empty slot you released on. The item leaves your cursor. The ring redraws and focus is on the new slice. No chat line. | AC1 |
| B2 | E | Drag another bag item onto a **filled** slot (say slot 1). | Added at the **end**; slot 1 keeps its own slice (not replaced). Cursor cleared. | AC1 |
| B3 | E | Drag a spellbook spell onto the grid. | Added as a spell at the end. | AC2 |
| B4 | E | Drag a **profession skill** onto the grid. | Added as a spell/profession slice at the end (if A4 showed it doesn't map, note the printed message instead). | AC2 |
| B5 | E | Drag a **mount** from the journal onto the grid. | Added as a mount; right name and icon. | AC2 |
| B6 | E | Drag a **battle pet** from the journal onto the grid. | Added as a pet; right name and icon. | AC2 |
| B7 | E | Drag a **toy** from the toy box onto the grid. | Added as a toy; right name and icon. | AC2 |
| B8 | E | **Click-drop**: pick a bag item up with a click (it sticks to the cursor), then click once on an empty slot (no dragging). | Added exactly as in B1. The Add picker does **not** open. Same with a click on a filled slot, and on the ring's tab (step C). | AC6 |
| B9 | E | Pick up an item and release it in the **gap between two slots** (the space between the icons, not on one). | Added at the end, same as on a slot. Repeat once in the gap between rows. | AC1 |
| B10 | E | Pick up an item and release it **just outside the edge of the slot grid** but still inside the slot area of the editor (a few pixels beyond the outermost slots, not on a button or tab). | Added at the end. If nothing happens and the item stays on the cursor, note where you released (the drop area is at the window's own frame level; the task nit says to raise it if gaps fail). | AC1 |
| B11 | E | Release an item over the editor's title bar, a panel button or the tab list background (not a tab). | Nothing added, no message, the item stays on your cursor (put it back in the bag). | AC1 |
| B12 | E | Uncached/unusable: drag the non-usable bag item onto the grid. | Added (the ring's own rules, not the picker's usable list); shown greyed like other unusable entries. | AC1 |
| B13 | N | Check ring 1's macro (`/macro`, character tab) after B1. | The macro icon follows spec 009 (icon of slice 1 or the existing rule). | AC1 |

## C. Drop onto a ring tab (AC5)

| # | Pri | Do | Expected | AC |
|---|---|---|---|---|
| C1 | E | With ring 1 selected, drag a bag item onto the **second ring's tab** and release. | Added at the end of the second ring; that ring is now the selected ring and its slice is shown. | AC5 |
| C2 | E | Drop onto a ring tab with a click (item held by click, click the tab). | Same as C1. | AC6 |
| C3 | E | Drop onto the **Add ring** tab/button. | Nothing happens: no ring created, no message, cursor untouched. | AC5 |
| C4 | E | Drop an item already in the second ring onto its tab. | `<name> is already in Ring <ID>.` once; the selection moves to that ring; the item stays on the cursor. | AC4, AC5 |

## D. Refusals (AC3, AC4)

| # | Pri | Do | Expected | AC |
|---|---|---|---|---|
| D1 | E | Drag an item that is already in ring 1 onto its grid. | Prints exactly `<name> is already in Ring <ID>.` **once** (not twice, not zero). The item stays on the cursor. | AC4 |
| D2 | E | Fill a ring to 8 slices, then drop another item onto it. | Prints `Ring <ID> is full (8 slices). Remove one first.` **once**. Item stays on the cursor. | AC4 |
| D3 | E | Drop an item onto an unrelated ring tab that is full, and one that already has it. | Messages as above, each once; selection still moves to that ring. | AC4, AC5 |
| D4 | E | **Prints once, drag and click**: repeat D1 three times by dragging, and three times by click-drop (pick up with a click, click the slot). | Every attempt prints one line. If a refusal ever prints twice on one release, the release fired two scripts and the GetTime guard failed (compare with A8): FAIL, note drag or click. | AC4, AC6 |
| D5 | E | Put a **macro** (from `/macro`) on the cursor and drop it on the grid. | Prints exactly `Rings can't hold that.` once. The macro stays on the cursor. | AC3 |
| D6 | E | Same with an equipment set, a pet action (pet bar), and gold (shift-click the money button, or drag from the bags' money frame if available). | `Rings can't hold that.` once each; the thing stays on the cursor. | AC3 |
| D7 | N | Drop a merchant item (drag from a vendor window) onto the grid. | `Rings can't hold that.` and the vendor item stays on the cursor. | AC3 |

## E. Browse-only (AC12)

| # | Pri | Do | Expected | AC |
|---|---|---|---|---|
| E1 | E | Open the Add picker (click an empty slot with nothing on the cursor), then drop a bag item onto the picker/slots. | Ignored: nothing added, nothing printed, cursor still holds the item. | AC12 |
| E2 | E | Same while the **Place on action bar** picker is open, while a Clear/Delete confirm is up, while renaming a ring, and in a controller move (controller press A on a slice). | Each ignored the same way; no slice drag starts either (try dragging a slice in each state: nothing follows the pointer). | AC12 |

## F. Rearrange slices (AC7, AC10, AC15)

Use ring 1 with at least 3 slices.

| # | Pri | Do | Expected | AC |
|---|---|---|---|---|
| F1 | E | Left-drag slot 1 and hold it. | The slice's icon follows the pointer; slot 1 draws as held (dimmed like the controller move). **Nothing is on the game cursor** (`/dump GetCursorInfo()` is nothing; cursor shows no picked-up icon besides the Couchcraft pointer icon). | AC10 |
| F2 | E | **Left held for the whole drag**: keep holding the left button and move around the editor for 5+ seconds, over slots, tabs and the edges. | The drag does not cancel by itself; icon follows throughout. | AC7 |
| F3 | E | **Pointer icon strata**: during a drag, move over the editor, then over an open bag window and the spellbook. | The icon draws **above** the editor and bags. If it hides behind either, note which. | AC7 |
| F4 | E | Release on another **filled** slot. | The two slices swap. Focus follows as the controller move does. | AC7 |
| F5 | E | Drag slot 1 onto an **empty** slot. | The slice moves to the end; slots stay packed 1..N. | AC7 |
| F6 | E | **Release a slice on its own slot.** | Nothing changes, no message, editor is still in browse mode (clicks and hover work normally, no stuck held look, icon gone). | AC7 |
| F7 | E | Release on a ring tab, on a panel button, and on the editor background. | Nothing changes, no message, icon gone. (Tab/button must not select or trigger; no accidental click.) | AC7 |
| F8 | E | Drag a slice and release **outside the editor window** (over the world or empty screen). | The slice is removed; later slices shift down; prints `Removed <name> from Ring <ID>.` | AC8 |
| F9 | E | Drag a slice onto an **action bar** slot and release. | The slice is **removed** (by design), nothing lands on the bar, the cursor stays empty. | AC8, AC10 |
| F10 | N | Release over the controller footer (below the window). | Counts as outside: removed. Note if it looks wrong. | AC8 |
| F11 | N | Drag the only slice of a one-slice ring off the window. | Removed; ring is empty. | AC8 |
| F12 | N | After any drag, click a slot normally. | Works as usual (empty slot opens the Add picker). One click may be swallowed right after a cancelled drag; note if more. | AC7 |
| F13 | E | Press and drag an **empty** slot. | Nothing starts. | AC12 |

## G. Cancel mid-drag (AC9)

| # | Pri | Do | Expected | AC |
|---|---|---|---|---|
| G1 | E | Start a slice drag, then **right-click** while still holding left. | The drag cancels: icon hidden, held look gone, no change when you release. If right-click doesn't cancel, note it (`IsMouseButtonDown("RightButton")` is unverified). | AC9 |
| G2 | E | Start a slice drag, press **Escape**. | The editor closes (decision); the icon is hidden; releasing the mouse changes nothing. Reopen: ring unchanged, no held look. | AC9 |
| G3 | N | Start a slice drag, then close the editor another way (the editor's close button is hard to reach mid-drag; use the keybinding or slash command that toggles it, if you have one). | Icon hidden, ring unchanged. Skip if you can't. | AC9 |
| G4 | N | Start a drag and enter combat (let a mob hit you, or `/run` a pull; the editor closes in combat). | Editor closes, icon hidden, no change after combat. | AC9 |
| G5 | N | Start a slice drag and press a controller button. | The drag cancels first, then the press acts as normal. | AC9 |
| G6 | N | Skip if impractical: change the ring from chat mid-drag (needs a macro button or second input). | Release does nothing and no edit is made. | AC9 |

## H. Ring tab onto an action bar (AC11, AC15)

| # | Pri | Do | Expected | AC |
|---|---|---|---|---|
| H1 | E | Left-drag a **ring tab** (not Add ring) and hold. | The ring's macro (`CC Ring <ID>`, check `/macro` afterwards) is on the cursor (`/dump GetCursorInfo()` prints `"macro", <index>`). No chat line. The selected ring did **not** change. | AC11 |
| H2 | E | Drop it on a **standard** action bar slot. | The macro sits on that slot, with the ring's icon. | AC11, AC15 |
| H3 | E | Press that bar slot (key or click) out of combat. | The ring opens as in spec 008/009. | AC15 |
| H4 | E | Drag the tab again (the macro is reused, not duplicated: `/macro` shows one entry) and drop it on a **gamepad action bar** slot (Blizzard's gamepad bar, in gamepad mode or its edit mode, mouse drop). | The macro is placed (if the gamepad bar refuses mouse drops, note it: Blizzard handles the drop). Press the bound button: the ring opens. | AC11, AC15 |
| H5 | E | **Release a ring tab drag on its own tab.** | Silent: no message, no selection change, no "Rings can't hold that.", macro stays on the cursor or is dropped with a click elsewhere. Put it down on a bar slot or press Escape afterward. | AC11 |
| H6 | E | Drag the **Add ring** tab. | Nothing is picked up. | AC12 |
| H7 | E | **Character macro slots full**: fill all character macro slots with other macros (`/macro`), then drag a ring tab whose macro doesn't exist yet. | Prints `All character macro slots are full. Delete one and try again.`; nothing on the cursor. Delete a macro and retry: works. | AC11 |
| H8 | E | Drag a ring tab while the Add picker, the place picker, a confirm panel or a rename is open. | Nothing starts (ignored). | AC12 |
| H9 | E | Click a ring tab normally, press Y, and click **Place on action bar**. | Tab selects; Y and the button open the slot picker (spec 016), nothing on the cursor. `/cc ring macro` still puts the macro on the cursor. | AC11 |
| H10 | N | Drag a ring tab and release over bags or the world. | The macro stays on the cursor like any macro; press Escape or drop it on a bar slot. | AC11 |

## I. Mixed and controller (AC13)

| # | Pri | Do | Expected | AC |
|---|---|---|---|---|
| I1 | E | Using only a controller: move slices (A), remove (X), add (Y/A on an empty slot), place a ring (Y). | Everything behaves as in 0.7.5. | AC13 |
| I2 | N | During a mouse slice drag, press a controller button. | Cancelled first (see G5). | AC13 |

## J. Afterwards: taint and error check (AC15)

| # | Pri | Do | Expected | AC |
|---|---|---|---|---|
| J1 | E | After the steps above, press **Escape** with the editor open, then again with nothing open (game menu), then open bags (B) and the spellbook (P) and the collections journal. | Each opens and closes normally. No Lua error popups. No "Interface action failed". No ADDON_ACTION_BLOCKED. No "blocked from an action only available to the Blizzard UI". | AC15 |
| J2 | E | Open the gamepad action bar edit mode (if you used one in H4), then Escape. | Opens and closes normally; no taint message. | AC15 |
| J3 | E | `/reload`, `/cc rings`. | Rings from the drag tests are intact; `/cc` still shows v0.7.6. | AC14, AC15 |
| J4 | E | `/dump select(4, GetBuildInfo())` and `/cc`. | 16001 and v0.7.6. | AC14 |

## Run 2: Back button in the pickers (AC16, AC17)

Added after in-game run 1 (spec Behavior 4). Release under test is still v0.7.6 (reinstall per
CLAUDE.md "Installing" first, then `/reload`).

Automated for run 2: luacheck 0 warnings / 0 errors (50 files); busted 1930 successes / 0 failures /
0 errors / 0 pending with the Blizzard export; TOC `## Version: 0.7.6` equals the newest CHANGELOG
heading; all 24 `.lua` files in the TOC. Unit tests (AC16) cover: Back shown only in the Add slice
picker and the slot picker; hidden in browse, no rings, controller move, Clear/Delete confirm,
rename and the replace confirm; a click leaves the same state as controller B (focus restored);
ignored in combat and with the editor hidden; Escape path; footer prompts unchanged; label and
`Back` fallback; heights (352 browse, 388 in a picker). The stubs can't judge real layout, the real
window template stretched to 388 px, the tab panel stretch, Back's margin, a real click, or the
localized label. This section covers those.

Setup: ring list with at least 2 rings, ring 1 with 3 slices and an empty slot, one free macro slot
not needed. Controller connected for steps K4, K5 and K12.

| # | Pri | Do | Expected | AC |
|---|---|---|---|---|
| K1 | E | `/cc rings`, select ring 1 (browse). Note the window's top edge and height (e.g. against a screen landmark or by eye). | No Back button visible in browse. Window is its normal height. | AC16 |
| K2 | E | **Add slice picker by mouse**: click an empty slot. | Picker opens. A red **Back** button shows **bottom-left** of the right panel, below the picker, same look and font as Clear / Delete / Rename / Place. | AC16, AC17 |
| K3 | E | While the picker is open, compare the window to K1. | The window is taller by about one button row. The **top edge has not moved** (it grew downward only). The footer moved down with the bottom edge. The tab panel on the left stretched to match (no gap, no overlap at the bottom). | AC17 |
| K4 | E | Click **Back**. | Back at the ring list/editor in browse mode. Ring 1's slices unchanged, nothing added, no chat line. Focus is on the empty slot you clicked (where it was before the picker opened). Window shrinks to its normal height, top edge still in place, Back gone. | AC16, AC17 |
| K5 | E | **Add slice picker by controller**: focus an empty slot, press A. Then click Back with the mouse. | Same result as K4 (focus back on that slot). Repeat but press B instead: identical result. | AC16 |
| K6 | E | **Slot picker by mouse**: select ring 1, click the **Place on action bar** button. | Slot picker opens, Back shows bottom-left, window grown as in K3. | AC16, AC17 |
| K7 | E | Click Back. | Back in browse with focus where it was before the picker (on the Place button). Nothing placed (`/macro` and the action bars unchanged, nothing on the cursor). | AC16, AC17 |
| K8 | E | **Slot picker by controller**: focus a ring tab or slot, press Y. Click Back. Repeat and press B. | Both return to the same focus as before Y. Nothing placed. | AC16, AC17 |
| K9 | E | Open the slot picker, choose a bar slot that already holds something so the **replace confirm** appears. | The confirm panel shows with its own Cancel button. **Back is hidden** (not clickable). The window may stay tall. | AC16 |
| K10 | E | Click the confirm's **Cancel**. | Returns to the slot picker (Back shows again). Click Back: browse, nothing changed. | AC16 |
| K11 | E | Check Back is hidden in: browse (all three focus areas: tabs, slots, buttons), Clear confirm, Delete confirm, renaming a ring, and a controller move (A on a slice). | Back is hidden every time, and the window is its normal height. | AC16 |
| K12 | E | **Label**: read the Back button text. | Reads **Back** (Blizzard's string on an English client). Note the text if the client isn't English. | AC17 |
| K13 | E | **Escape**: open the Add picker, press Escape. Reopen, open the slot picker, press Escape. | Escape closes the whole editor each time (unchanged). Reopen: ring unchanged, browse mode, normal height, no Back. | AC16 |
| K14 | E | **Controller B unchanged**: in each picker press B; check the footer. | B closes the picker as before. Footer prompts still say B Back and are unchanged. D-pad and A never focus or press the Back button. | AC16 |
| K15 | N | Open a picker, add something (Add picker) or place a ring (slot picker) the normal way. | Picker closes, Back hides, window returns to normal height. | AC16 |
| K16 | N | Open a picker, then `/cc rings` edit from chat that ends the picker, or enter combat. | Back hidden again / editor closes, no stuck tall window on reopen. | AC16 |
| K17 | N | Open a picker with the Add ring tab visible, then try dragging a bag item onto the picker. | Still ignored (browse-only drops), Back is not a drop target. | AC12 |

### J (repeat) taint and error check for run 2

Run J1 to J4 above again after steps K1 to K17, plus:

| # | Pri | Do | Expected | AC |
|---|---|---|---|---|
| J5 | E | After K, open the gamepad action bar edit mode if you can, then press Escape; open bags, spellbook and collections. | All open and close normally. No Lua error popups, no "Interface action failed", no ADDON_ACTION_BLOCKED, no "blocked from an action only available to the Blizzard UI". | AC17 |

## Results to report back

Write down: the A2 to A7 returns (especially toy A3, profession A4, mount 2nd return A6), whether D4
printed once everywhere (and A8), whether B9 and B10 added in gaps and just outside the grid, F3
(icon above editor and bags), F2 (left held for the whole drag), G1 (right-click cancel), H2/H4
(standard and gamepad bar drops), H5 (own tab silent), H7 (macros full), and any taint or Lua
error line from J1 and J2 with the step number.

## Results
In-game run 1, 2026-11-28:

| Item | Result |
|---|---|
| Drag in: items, spells, pets, toys, professions added to slices (B, A) | PASS |
| Rearrange slices with the mouse (F) | PASS |
| Ring tab dragged onto an action bar (H) | PASS |
| Gap found: no mouse way back out of the action bar slot picker; Escape closes the whole editor, so only controller B works | Added to the spec as Behavior 4 / AC16–AC17 (Back button in both pickers) |

Not reported one by one: the individual checklist rows (A returns, D4 once-only, B9/B10, F2/F3,
G1, H5, H7, J taint checks). The user reported things "worked as expected". Re-check the Back
button (AC17) and the J taint checks in run 2.

In-game run 2, 2026-11-28:

| Item | Result |
|---|---|
| Back shows bottom-left in the Add slice picker and slot picker, by mouse and controller (K2, K5, K6, K8) | PASS (seen in both pickers) |
| Click returns to the ring list, nothing changed, focus restored (K4, K7, K8) | PASS (worked in both) |
| Back hidden in the replace confirm and all other modes (K9, K10, K11) | PASS (user: "as far as I can tell all tests passed") |
| Window grows only while a picker is open, top edge fixed, tab panel stretches (K3) | PASS (user: "as far as I can tell all tests passed") |
| Label reads Back (K12) | PASS (user: "as far as I can tell all tests passed") |
| Escape closes the editor, controller B unchanged (K13, K14) | PASS (user: "as far as I can tell all tests passed") |
| J taint and error check (J1 to J5): no Lua errors, no Interface action failed, no ADDON_ACTION_BLOCKED |PASS (user: "as far as I can tell all tests passed") |
| Notes | No issues reported. |

User sign-off 2026-11-28: approved ("this is good"). Not reported one by one: the individual
run 1 and run 2 rows beyond the Back button; issues found in later use go into a new spec.
