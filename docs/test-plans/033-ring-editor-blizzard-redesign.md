# Test plan 033: Ring editor and pickers in Blizzard's Forever design language

Spec: docs/specs/033-ring-editor-blizzard-redesign.md
Tasks: docs/tasks/033-ring-editor-blizzard-redesign.md
Branch: spec/033-ring-editor-blizzard-redesign
Client: WoW Forever, Interface 16001. Release under test: 0.10.0

Automated checks: luacheck clean, busted 5561 passing with 0 pending (run by the orchestrator on this commit), every
`.lua` is in the TOC, TOC Interface 16001, TOC version 0.10.0 equals the newest CHANGELOG heading and the README's
"New in" heading. The stubs can't show how the art looks, where the client draws things, how placing behaves on the
real bar, or taint. This run checks those. AC1-AC11 and AC17-AC19 are covered by unit tests; AC12-AC16 are in this plan.

## How to use this plan

- Mark each step **P**, **F**, **D** (deferred, say why) or **U** (untested). Never mark P for something you did not
  see. D and U are not passes.
- Steps marked **ESSENTIAL** are the minimum if you are short of time. Steps marked **RECORD** need the exact result
  written down (command output, where something ended up). Steps marked **FACTS** also go into
  `docs/client-facts.md`.
- Keep `/console scriptErrors 1` on. Watch for Lua errors, "Interface action failed" and blocked-action popups.
- "Interface action failed" shows only **once per load**, so **`/reload` before each group marked (reload)**, and
  again before any step marked (reload).
- Known open issue, not counted against this spec: opening Options > AddOns > Sofabound **in combat** can give
  "Interface action failed because of an AddOn". Note it if it appears; don't fail on it.
- If something fails, write down the step ID, the exact message, and whether you did `/reload` since the install.
- Screenshots help for every look step (L). Say which UI scale and screen size you used.

## Install

1. Delete the installed `Sofabound/` folder (and any older copy under a former folder name) from
   `/Applications/World of Warcraft/_forever_/Interface/AddOns/`, then copy the repo's `Sofabound/` folder in.
   Do not copy over it.
2. Make sure no `SofaboundProbe` or `SofaboundMockup` folder is left in AddOns. Log in and `/reload`.
3. The AddOns list shows Sofabound 0.10.0.

## Setup

- Controller, Enable Gamepad UI (Beta) **on** for groups A to F and H. Open the editor with `/sofa rings`.
- Rings for the sizes: one with 0 rings (delete all, or use a fresh set), then 1, 7 and 8 rings. At least one ring with
  a long name (8 characters, such as `WWWWWWWW`) and one ring holding items with long names. One **full** ring (8 slices).
- A spell on your gamepad bar you can spare (call it spell S), plus an item, a macro, a mount and a toy on the bar.
- Pet class available: a pet action on the bar. A flyout (for example a mage Teleport or a hunter Aspects flyout) on
  the bar. An equipment set on the bar. If you lack one, mark that step U.
- A training dummy, a portal or hearthstone, and a bag item to drag.
- Know which keys are your trigger (LT, RT), page key and shoulders (LB/RB). Chat window visible.

## A. Look and layout, no popups (reload) (AC12, AC15)

- **A1 (L, ESSENTIAL, AC12)** `/reload`, open the editor with 3 rings. Expected: a 640x456 window, "Sofabound Rings"
  title, left of centre, with the ring list on the left as Equipment Manager cards (icon in its round frame to the left
  of the card art, name up to 2 lines in Blizzard's gold font, no slot count on the card), **New Ring** (green text, "+"
  icon) under the last card. Right: a header with the ring's icon, its name in large gold text and "N/8 Slots Used"
  under it, a 4x2 slot grid, the Style row, and at the bottom **Delete, Clear** at bottom left and **Change Name** at
  bottom right. No Back button and no Place on Action Bar button. Portrait shows the ring's icon. Judge: does it look
  like the Macro window? Is spacing even, nothing clipped or overlapping?
- **A2 (L, AC3)** Slots: filled ones show icon and name under it (2 lines at most, cut with an ellipsis); empty ones show
  the slot background and grey "Empty", **no "+" and no slot numbers** anywhere.
- **A3 (L, AC4)** The three buttons use Blizzard's red button look and font, 10 px above the bottom edge, Delete 10 px
  from the left border and Change Name 11 px from the right border (more room than the Macro window's 4 px). Text is not
  squeezed.
- **A4 (L, AC2)** Hover each card with the mouse: the card gets a lighter hover art. Click one: it gets the selected art.
  Hover New Ring: hover art, press: pressed art. Hover a slot: the mouse-over frame.
- **A5 (L, AC12)** With a long ring name: the card name wraps to 2 lines and is cut, the header name is one line and
  cut with an ellipsis, icon, name and count look level.
- **A6 (L, AC12, ESSENTIAL)** Counts: with 0 rings (list shows only New Ring, no header, grid, Style row or bottom
  buttons; hint "You have no rings. Choose New Ring to make one." centred; question-mark portrait). With 1 ring. With 7
  rings (New Ring still shown, last card clear of it). With 8 rings (New Ring hidden, all 8 cards visible with no
  scrolling, the last card's art passes the inset's bottom border by about 2 px: look at it normal, hovered and selected).
- **A7 (L)** Hover and select a middle card: no cut edge or seam where its art overlaps the next card by about 5 px.
- **A8 (L, AC15)** Gamepad focus (move with the D-pad): a gold glow around the editor with **no gap** to its border; the
  glow's bottom edge doesn't spoil the footer's top edge or icons (they overlap by about 10 px). The arrow shows on the
  focused card, New Ring, slot, Style, button, and is **whole** over the border and glow. Change the focus colour
  (the game's gamepad focus colour setting: gold, black, blue) and check glow and arrow in each.
- **A9 (L)** The focus arrow lines up between the last card and New Ring; on slots it doesn't cover the name in the
  cell to its left; a 2-line slot name stays inside its cell in both rows.
- **A10 (AC9, ESSENTIAL)** Focus map: Up/Down through the cards then New Ring; Right from a card goes to the remembered
  slot in row 1; Left from column 1 goes to the selected card; Down from row 2 goes to Style, then Change Name; Up from
  row 1 does nothing; Down from the last entry goes to Delete; Delete > Clear > Change Name with no wrap; Left from Delete
  goes to the selected card; Up from Delete or Clear goes to the list's last entry; Up from Change Name to Style. LB/RB
  steps the previous/next ring from every area, New Ring included; LT/RT do nothing.
- **A11 (AC9, AC15, ESSENTIAL)** Footer text on each focus, in order A, X, Y, LB/RB, B (B always last) under the editor:
  card: A Select, Y Place on Action Bar, LB/RB Ring, B Close. New Ring: A New Ring, LB/RB Ring, B Close (no Y). Filled
  slot: A Move, X Remove, Y Place on Action Bar, LB/RB Ring, B Back. Empty slot: A Add (dimmed when the ring is full), Y, LB/RB, B Back.
  Style: A Select, Y, LB/RB, B Back. Delete/Clear/Change Name: A Select (dimmed on Clear for an empty ring), Y, LB/RB, B Back. The longest row
  (filled slot) fits under the editor, and LB/RB shows as one prompt with both icons.
- **A12 (AC8, L)** Move mode: press A on a filled slot. The held slot shows a desaturated icon with the pressed frame
  under the gold target glow; no green tint, no double border (the normal frame stays under the pressed one). Footer:
  A Swap / Move to End / Cancel, B Cancel. Do the same with a **mouse slice drag** (pick up a slice with the mouse): same
  held look. Cancel both.
- **A13 (AC9, AC17, ESSENTIAL)** New Ring: press A on it. A ring is made at once (no name popup), its card is selected
  and focused. Delete a ring (Delete > Yes): focus goes to the next ring's card, else the previous, else New Ring when none
  is left. Clear (Yes): focus stays on Clear, now disabled, with A dimmed in the footer.

- **A14 (AC15)** With the Delete or Clear confirm, Rename, or the Style list open, **no focus arrow shows over it**
  (over the dialog or the list); it returns to the focused control when you cancel.

## B. Centred dialog: Rename, Delete, Clear (reload) (AC5, AC12, AC15, AC17)

- **B1 (L, ESSENTIAL, AC5)** `/reload`. Select a ring and A on **Change Name**. Expected: a dialog in the middle of the
  screen that looks like Blizzard's own popups (diamond metal border, dark background), with the gold glow around it and
  none around the editor. The editor's contents are dimmed and the **selected card is bright**. In order, all centred:
  "Enter Ring Name (Max 8 Letters or Digits):" on one line, the prefilled box, **Accept** and **Cancel**. It covers part of
  the slots. The editor doesn't move or change size.
- **B2 (AC5, AC9)** Footer **under the dialog**, centred: A Accept, B Cancel; no second footer under the editor. Type a new
  name (letters/digits) and press A or Accept: renamed, the dialog closes, focus returns to **Change Name**. Try an invalid
  name and a name whose macro is taken: each red message is centred between the box and the buttons, on two lines at most,
  touching neither, and the dialog doesn't change size. The footer is easy to read over the dimmed editor.
- **B3 (AC5, AC18, ESSENTIAL)** Open Rename again and close it with: B, the dialog's Cancel, a mouse click on the dimmed
  editor, and the close X (closes everything). Then press Escape with the cursor in the box: it should close only Rename.
  **RECORD** if it closes the whole editor instead. With Delete open, Escape closes the **whole editor**. B, Cancel and the dim click return focus
  to where it was opened. A click on the dialog itself does nothing. Sounds: Blizzard's popup open and close sounds, and
  none from the buttons.
- **B4 (L, AC5)** Delete: A on Delete. The same dialog, shorter: the question centred and not cut off with an 8-character
  ring name, then **Yes / No**. Footer under it: A Yes, B No. Yes deletes (focus per A13); No or B closes with focus back.
  Clear: the same, with its one-line question looking centred. Clear on an empty ring is disabled.
- **B5 (L)** The bright selected card has no cut edge against the next card; the bright card takes clicks like the dim ones.
- **B6 (AC5)** With Rename, Delete and Clear each open, drag an item from your bags (or a ring card) with the mouse and
  release over: a slot the dialog doesn't cover (column 1), another card, New Ring, and a gap. Expected: it lands **once** on the slot or card (dialog closes
  first; a card drop selects that ring, then adds), and **not at all** on New Ring or the gap. Repeat with click-drop
  (click to pick up, click to drop). Release over the dialog: nothing lands, the dialog stays open and you still hold the
  item.
- **B7 (AC15)** In the Add slice picker, the focus arrow on a row shows whole over the popup's left border and glow. With
  Rename and Delete open, the dialog's glow has no gap to its border. Check both in gold, black and blue.
- **B8 (AC5, optional)** With Rename open, delete another ring by slash command (if chat can be used): the typed name
  stays and the bright card follows the selected ring.

## C. Add slice picker (reload) (AC6, AC13, AC18)

- **C1 (L, ESSENTIAL, AC13)** `/reload`. A on an empty slot. Expected: the popup opens (about 410 wide with side tabs
  touching its right border, full editor height), the editor dimmed except the **target slot, bright with its gold glow**.
  Header: category name in large gold text, "Add a slice to <ring>" under it, **clear of the top border**. Starts on **Items**
  the first time, with focus on the first row that can be added.
- **C2 (L, ESSENTIAL, AC6)** The 8 side tabs top to bottom: Items, Gear, Spells, Professions, Mounts, Pets, Toys, Emotes,
  each with its own icon, masked cleanly, the selected one with the bronze border on top, **all on screen at your UI
  scale**, touching the popup's border with no gap. Hover each: hover art and a tooltip (Mounts, Pets, Toys read as
  Blizzard's Collections names), the tooltip sitting at the tab's top right. LB key icon centred above the first tab and
  RB below the last, both centred, clearing the tabs, **Gamepad UI only**, dimmed at the ends.
- **C3 (AC6, AC18)** LB/RB step through the categories **without wrapping**; clicking a tab does the same; each change
  plays the Collections tab sound, from LB/RB and from a click alike. The popup's last category is **remembered** when you
  close and reopen it, until the editor is closed.
- **C4 (L, AC6)** Rows look like Mount Journal rows: 38 px icon at left (the arrow may cover about 7 px of it; the icon
  stays recognisable), name up to 2 lines in gold, stack count on the icon's corner above 1, sorted by name. The row
  background and highlight stop at the list's content width, never under the scroll bar, and are not smeared at the ends.
  Highlight is clear from the couch (focus) and with the mouse, on normal and greyed rows.
- **C5 (L, AC6, ESSENTIAL)** Put an item in the ring, then open the picker on that category. Its row is **greyed** with
  "In Ring" at the right end, clearing a long two-line name; a name too long for two lines is cut with an ellipsis; the
  faded stack count looks meant. Press A on it: a **red** duplicate refusal at the top of the screen, the popup **stays**
  and focus **stays on that row**. Footer: A Add stays enabled, LB/RB Category, B Back.
- **C6 (AC6)** A on a normal row: the slice is added, the popup closes, focus goes to the new slot.
- **C7 (L, AC6)** Gear and Toys have a two-line note: both lines show, clear of the subtitle, the
  border line under the header and the list. The rows, scroll
  bar and its arrows clear the inset's border, with the note and without. An empty category (for example Emotes or Toys
  with none) shows its line centred and A dimmed.
- **C8 (L)** Scroll a long list (right stick, and mouse wheel): no grey left behind on rows that scrolled, names stay left
  aligned, half-shown rows are cut cleanly at the inset's edge, with a note and without.
- **C9 (AC5)** B, the popup's **Cancel** (78x22 at the bottom right), a click on the dimmed editor all close the picker with
  focus back on the slot. Escape closes the whole editor.
- **C10 (AC13)** The picker's header and tab look compare well to the Mount Journal and Collections tabs. Judge yes/no.

## D. Place on Action Bar with the real gamepad bar (reload before each D group) (AC7, AC14, AC16)

Gamepad UI on, out of combat. **Spell S** must be a spell you can spare. `/reload` first.

- **D1 (ESSENTIAL, AC14)** With a ring selected, press **Y** on a card. Expected: the editor **hides**, the Place panel
  appears near the middle of the screen (diamond metal border, title box "Bind to Action Bar", the instruction "Press the
  button combination you want to use for:", "Ring <ID>" with the ring's icon), the footer at the panel's bottom left
  with **B Back**. Both backgrounds are textured (not flat black); the title box's glow is over the top border with no
  seam; a long name is cut inside the border. Check the glow in gold, black and blue.
- **D2 (ESSENTIAL, AC14)** Hold LT, then RT, then both. Expected: Blizzard's real bar switches as in play. Do Blizzard's
  page numbers show while a trigger is held? **RECORD.** Let go of the triggers, hold **LB+RB** and press
  **D-pad right**, then **D-pad left**: the bar changes page each time, with no red line and nothing placed.
- **D3 (ESSENTIAL, AC7, AC14)** Press an **empty** slot's button (hold a trigger if needed). Expected: the ring is placed,
  the ability does **not** fire, chat says "Ring <ID> placed on <bar and slot>.", the panel closes, the editor returns,
  and focus returns to where Y was pressed. Close the editor. Cast normally from that bar: works.
- **D4 (ESSENTIAL, AC7, AC14)** Y again. Press the button of a slot holding spell S. Expected: the ring goes there and the
  panel shows **Holding** S (icon, name, "Ring <ID> is placed. Place this action somewhere else or unbind it.", the
  panel grows downwards with its footer, a held spell shows its tooltip at the panel's top right). Footer: X Unbind,
  B Cancel. Place S on an empty slot: it lands there, placing ends with no chat line.
- **D5 (ESSENTIAL, AC7)** Repeat D4 but press **B (Cancel)**. The bar is **exactly as before Y**, ring gone from the slot,
  S back, cursor empty. Repeat with **X (Unbind)**: S is gone from the bar, chat says "Unbound <S>.", editor returns.
- **D6 (AC7)** Y, press a slot already holding **this ring**: the ring is picked up and held ("Place Ring <ID> somewhere
  else or unbind it."). Place it elsewhere (moves), then repeat and press **X**: the ring is removed (chat "removed" line).
- **D7 (AC7)** Chain: Y, press slot of S (holds S), press slot of an item (S placed, item held), then **B**: whole bar is
  back as before Y.
- **D8 (AC7)** Y, press a slot holding a **mount**: red "That action can't be moved. Nothing changed." and the slot is
  unchanged. Same for a **toy** if you have one: **RECORD** whether the toy moves or is refused. **FACTS.**
- **D9 (AC7, RECORD, FACTS)** **Pet action, flyout, equipment set (P14, risk accepted):** for each, press Y, press its
  slot (it is now held, the ring is there), place it on another slot, then do it again and press **B**. Each time: the
  action is where it should be, the cursor is empty, no Lua error, no failed-action or blocked-action message. Afterwards
  press Escape and cast in combat: both work. A red "can't be moved" line with the slot unchanged means the re-pick
  does not work for that type: **RECORD**. Also **dismiss the pet while its pet action is held**: red line, counts as
  unbound. Pet bar showing: press X on a held pet action: red `ERR_GAMEPAD_CANNOT_CLEAR_ACTION` text, it stays held. Same
  for the hunter Aspects flyout (ID 253).
- **D10 (AC7, RECORD, FACTS)** Locked and special slots: press the Top bar's **face buttons** (no trigger) with the ring
  held: red locked refusal, nothing placed; B and X with no trigger still do their footer actions. A Top bar D-pad slot
  with no trigger places. With a possess or vehicle bar showing, all 8 refuse and the bar is unchanged.
- **D11 (RECORD, FACTS)** Run once normally and once in a **stance or form that swaps the bar**, out of combat:
  `/dump C_GamepadUI.GetFirstGamepadActionStorageSlotIndex(), C_GamepadUI.GetFirstGamepadPetActionStorageSlotIndex(), C_GamepadUI.GetFirstGamepadActionBarStorageSlotIndexForActiveStance(), C_GamepadUI.IsValidGamepadActionStorageSlotIndex(C_GamepadUI.GetFirstGamepadPetActionStorageSlotIndex())`.
  Expected: the stance number is above the first, and the 8 pet numbers overlap no gamepad slot. Then place a ring on the
  stance bar. A red "can't be changed" line there means a range assumption is wrong (nothing is lost): record it.
- **D12 (AC7, ESSENTIAL)** While placing, open your **bags**: the panel stays and the 8 keys still place. Open the AH Buy
  dialog and then the quantity picker behind the panel (if you can): only the panel's B and X act.
- **D13 (AC7)** Open the editor with `/sofa rings` (mouse) while placing: placing ends as Cancel, the panel stays closed
  and the editor opens as usual.
- **D14 (AC7)** Delete the ring's macro (`/macro`) while placing, then press a slot: placing ends as Cancel with the red
  "The <macro> macro no longer exists. Place the ring again to make a new one." readable and not cut off. A slot whose macro
  no longer exists: refused (Blizzard clears it and places). Held macro after another macro was made or deleted: it still
  re-picks the right macro.
- **D15 (AC7)** Cancel after moving a spell that is on **two** slots: both slots are as before.
- **D16 (AC7, RECORD, FACTS)** Panel tooltip: hold a spell, then an item: tooltip at the panel's top right. End by B, X,
  Escape, Alt-Z and combat: **no tooltip stays**. Then hover a bag item, a unit and an action button, and use the bar in
  combat: normal tooltips, no Lua error or failed-action message.
- **D17 (AC7, RECORD)** **`/reload`, and separately log out, while holding a replaced action.** RECORD where the action ends
  up (the undo doesn't handle either).
- **D18 (AC16, ESSENTIAL)** After D: `/reload` once, then Escape menu, Blizzard's spellbook place, and a cast in combat all
  work with no "Interface action failed".

- **D19 (AC7)** Open a ring **with the mouse** (click a placed ring macro on an action bar) while placing: the
  ring closes at once and the Place panel stays, still placing.

## E. Ways placing ends: Escape, Alt-Z, loading screen, combat (reload before each) (AC7, P13, P15)

- **E1 (ESSENTIAL, AC7, RECORD, FACTS)** `/reload`. Y, replace spell S (holding). Press **Escape**. Expected: the panel
  closes, the editor **stays closed**, S is back on its slot, the ring gone from it, cursor empty, no error. **RECORD**
  the result. The undo from Escape runs from the panel's hide, which wasn't tried before.
- **E2 (AC7, RECORD, FACTS)** Same with **Alt-Z** (hide UI) while holding.
- **E3 (ESSENTIAL, P15, RECORD, FACTS)** **Loading screen while holding (risk accepted untested):** `/reload`, Y, replace
  spell S (holding), then take a portal, hearthstone or instance entrance. After loading S is on its slot, **is still there
  after a `/reload`**, and there is no failed-action message or Lua error. If it fails, record exactly what happened
  (spell lost? message?) for a design change (undo after `PLAYER_ENTERING_WORLD`).
- **E4 (ESSENTIAL, P13, AC7)** Y, replace spell S (holding), then enter combat (attack the dummy). Expected: the panel
  closes, S is restored to its slot from the combat-start event, **no** failed-action message; if the restore can't run, a
  red line names S. Leave combat: the editor stays closed. **RECORD.**
- **E5 (AC16)** Open the editor in combat (`/sofa rings` while fighting): refused, nothing opens. Open the editor and a
  popup (Rename, Add, Delete), then enter combat: the editor and the popup or dialog close, no Lua error.

## F. Mouse (reload) (AC14, AC16, AC5)

- **F1 (AC14, AC8)** `/reload`. Drag a **ring card** onto a gamepad bar slot and onto a normal action bar slot: its macro is
  placed on each, no failed-action message. Afterwards the bars cast normally.
- **F2 (AC5, AC8)** Drag a slice (mouse) within the grid and out of the window: held look as in A12; drop onto a card adds
  to that ring; release over New Ring does nothing.
- **F3 (AC15)** Mouse-over highlights: card hover, New Ring hover/pressed, slot mouse-over, row highlight, tab hover with
  tooltip; the red buttons their own; every click does what A does.

## G. Gamepad UI off (needs a UI reload; AC15, AC7)

Turn Enable Gamepad UI (Beta) off in the options and let the UI reload, then `/sofa rings`.

- **G1 (ESSENTIAL, AC15)** No footer, no focus glow, no focus arrow, no LB/RB icons anywhere (editor, picker, tabs).
  The keys still work (D-pad, A, B). The target slot's glow and the selected card stay. Mouse-over shows each control's own
  highlight. Everything works with the mouse. Rename and Delete show the centred dialog with no footer or glow, and A, B and
  the mouse work.
- **G2 (ESSENTIAL, AC7)** Press **Y** on a card. Expected: a **red** "Drag the ring onto an action bar to place it." and
  nothing opens. Drag a ring card onto a normal bar: places.
- **G3 (AC6)** The Add picker works by mouse; the right stick doesn't scroll its list (the wheel and the bar do).
- Turn Gamepad UI back on before continuing.

## H. Screen and scale (AC12)

- **H1 (L, ESSENTIAL, AC12)** At your usual UI scale: the editor plus the Add slice popup (about 1050 px) fit on screen.
  Open Rename: the dialog is in the middle of the screen, with it and its footer fully visible.
- **H2 (L, ESSENTIAL, AC12)** Narrow display or large UI scale (UI scale slider up, or a window under about 1050 wide):
  the editor stops at the screen's left edge and the popup **stays on screen over the editor's right side**. All 8 side tabs
  and both key icons stay on screen. B, Cancel / No and Escape work with the close X covered. Rename and
  Delete still open in the middle of the screen, with the footer visible and the selected card not covered. Restore your scale.

## I. Optional classes and leftovers

- **I1 (AC7)** A **stance bar** showing while placing (druid, warrior or rogue stance/form): see D11; presses on it place or
  give a clear refusal, nothing lost.
- **I2 (AC6)** Add a mount, pet, toy and emote to a ring from their tabs; rows and tooltips work.
- **I3 (AC12)** Narrow check of the Place panel on a different UI scale: fully on screen, footer visible.

## Results

(To be filled in by `/fix-results`. Record the step ID, P/F/D/U, and for RECORD and FACTS steps the exact output.)

### 2026-12-14, version 0.10.0, reported by the user (partial: A1 to C4)

No failures reported. Testing stopped after C4. **C5 onward is untested**, to be continued later.

| Step | Result | Seen |
|---|---|---|
| A1 | P | |
| A2 | P | |
| A3 | P | |
| A4 | P | |
| A5 | P | No ellipsis seen on the header name: ring names stop at 8 characters, which is too short to be cut. That part can't be tested. |
| A6 | P | |
| A7 | P | |
| A8 | P | |
| A9 | P | |
| A10 | P | |
| A11 | P | Filled slot: A Move, B Back, X Remove, Y Place on Action Bar, LB/RB Ring. Empty slot: A Add, B Back, Y Place on Action Bar, LB/RB Ring. This is the spec's order. The user asked whether Blizzard would use it: see below. |
| A12 | P | |
| A13 | P | |
| A14 | P | |
| B1 | P | |
| B2 | P | |
| B3 | P | |
| B4 | P | |
| B5 | P | |
| B6 | P | |
| B7 | P | |
| B8 | P | |
| C1 | P | |
| C2 | P | |
| C3 | P | |
| C4 | P | |

**Footer order (A11), open question, not a failure.** Blizzard's shared footer always draws its prompts in one fixed
order: A, X, Y, D-pad, menu buttons, LB, RB, sticks, triggers, then **B last** (`KEYS_IN_SORT_ORDER` in
`Blizzard_GamepadSharedUtility/PromptedBindings/PromptedBindingFooter.lua`, read in the export). The spec's order is A, B,
X, Y, LB/RB. **Decided 2026-12-14: match Blizzard, B last** (issue F1).

**F1 fixed 2026-12-14, not yet confirmed in game. Untested again, after installing the fix and `/reload`:**

| Step | Result | What to check |
|---|---|---|
| A11 | U | The whole step, with the new order |
| A12 | U | Footer only: A, then B |
| B2, B4 | U | Footer only: A, then B, next to each other with no gap |

The new order is also part of C5, D1 and D4, which haven't been tested yet.

### 2026-12-14, version 0.10.0 with F1 (`1307c79`), reported by the user (second part: C5 to I3)

**3 issues:** D2 (F2), C7 (F3), and a requested change to how Delete and Rename look (F4).

| Step | Result | Seen |
|---|---|---|
| A11 | P | Reported later the same day. All of F1 is now confirmed |
| A12 | P | |
| B2 | P | Works, but the Rename card "looks off": see F4 |
| B4 | P | Works, but the user wants a centred confirmation, not a side card: see F4 |
| C5 | P | |
| C6 | P | |
| C7 | F | The Gear note can't be read. In the screenshot, its first line is drawn across the popup's border line under the header. The second line is clear |
| C8, C9, C10 | P | |
| D1 | P | |
| D2 | F | The triggers switch the bar as expected. Pressing LB+RB with D-pad left or right to change action bars gives "Attempted to bind to an invalid gamepad slot" |
| D3, D4, D5, D6, D7 | P | |
| D8 | P | Mounts only. No toy was tried: risk accepted by the user (2026-12-14) |
| D9 | U | No pet with actions. Risk accepted by the user (2026-12-14): fix it if a bug is found |
| D10 | P | B doesn't refuse, because it cancels. The user is fine with that, and it's what the spec says |
| D11 | U | The command didn't run: it was cut off in chat ("')' expected near '<eof>'"), so no numbers were read. No character with a stance or form bar: risk accepted by the user for now (2026-12-14), to be tested when there is one. Use the shorter commands below |
| D12 | P | Quantity picker not tested (a later spec removes it) |
| D13 | P | Confirmed after the step was explained |
| D14, D15, D16 | P | |
| D17 | P | `/reload` while holding: the held action was back on the bar, in the slot it was picked up from. Logging out wasn't mentioned |
| D18, D19 | P | |
| E1 | P | Escape while holding a spell: the dialogs closed and the spell was no longer held |
| E2 | P | Same as E1 |
| E3 | U | Not tested. Risk accepted by the user (2026-12-14), to be tested later |
| E4, E5 | P | |
| F1, F2, F3 | P | |
| G1 | P | D-pad and buttons "kind of work", and it's hard to tell what is selected. The user expects that with the Gamepad UI off |
| G2, G3 | P | |
| H1 | P | |
| H2 | P / U | **On-screen part P:** at 2560x1600 with UI scale 115% (the slider's maximum) and the Add slice picker open, the editor, popup, all 8 tabs, both key icons and the footer are on screen (screenshot). **Overlap part U:** the popup sits beside the editor, so it never had to move over it. That screen is about 1068 UI units wide and the two need about 1050, so this can't be reached on the user's laptop |
| I1 | U | Needs a stance or form bar: same as D11 |
| I2 | P | |
| I3 | U | |

**D11, shorter commands** (chat cuts off the long one). Run each on its own:

1. `/dump C_GamepadUI.GetFirstGamepadActionStorageSlotIndex()`
2. `/dump C_GamepadUI.GetFirstGamepadPetActionStorageSlotIndex()`
3. `/dump C_GamepadUI.GetFirstGamepadActionBarStorageSlotIndexForActiveStance()`
4. `/dump C_GamepadUI.IsValidGamepadActionStorageSlotIndex(N)`, with N the number from 2

**F3 fixed 2026-12-14, not yet confirmed in game. Untested again, after installing the fix and `/reload`:**

| Step | Result | What to check |
|---|---|---|
| C7 | U | Gear: both lines of the note sit under the border line, with a small gap, and don't touch the list. Toys: the same, with a Toy Box filter on (Collections, Toys) so its note shows; it may take one line or two. Say if the grey is still hard to read |
| C1 | U | Header only: unchanged on Items. Go from Gear to Spells and back: the list moves up over the border line, then down again, with no gap and no note left behind |
| C8 | U | On Gear or Toys with the note showing, scroll to the last row and back: the last row shows in full and rows are cut cleanly at the list's edges |

**F4 changed the design (2026-12-14), not yet confirmed in game.** Rename, Delete and Clear now share one dialog centred on
the screen. The steps above describe it. **Untested again, after installing the fix and `/reload`:**

| Step | Result | What to check |
|---|---|---|
| A13 | U | Focus after Delete and Clear |
| A14 | U | No focus arrow over the dialog |
| B1, B2, B3, B4, B5, B6, B7, B8 | U | All of group B, with the new text |
| C1, C9 | U | Quick check: the Add slice picker still opens beside the editor, and closes as before |
| D1 | U | Quick look: the Place panel's border, background, title box and both glows look as before (its art code is now shared) |
| E5 | U | Combat closes the editor with Rename, Delete or Add open |
| G1 | U | Gamepad UI off: the dialog has no footer or glow, and the keys and mouse work |
| H1, H2 | U | The dialog and its footer are on screen, and the selected card isn't covered |

### 2026-12-14, version 0.10.0 with F3 and F4 (`f5dbc07`), reported by the user (retests and the F2 probe)

**1 new issue:** an odd character in the Toys note (F5). Everything else in the F3 and F4 retest lists is still untested.

| Step | Result | Seen |
|---|---|---|
| B2 | P | The Rename dialog looked and worked as expected. Invalid and taken names weren't mentioned |
| B4 | P / U | **Delete P:** the dialog looked and worked as expected. **Clear U:** not mentioned |
| C7 | P / F | **Gear and Toys P:** both notes can be read. **Toys F:** an empty box shows between "Collections" and "Toys" (screenshot), see F5 |
| F2 probe | P | Steps 1 to 5 and 7 passed, over three runs: see `F2.md` |

**F2 fixed 2026-12-14, not yet confirmed in game. Untested again, after installing the fix and `/reload`.** Gamepad UI on,
out of combat, in this order:

| Step | Result | What to check |
|---|---|---|
| D2 | U | The whole step. LB+RB with D-pad left and right changes the page, with no red line and nothing placed |
| D2, held | U | While placing, hold LB+RB, press and **hold** D-pad right, let go of LB+RB, then of D-pad right: one page change, nothing placed, and no bar button looks stuck |
| D2, others | U | While placing, hold LB+RB and press D-pad up, then A: a red line each time (the two texts differ; A's names Jump), and nothing else happens (no quest list, no focus target) |
| D3, new page | U | While placing, page with LB+RB and D-pad right, let go of everything, then press **D-pad left** on an empty slot: the ring goes on the **new page**, and the ability doesn't fire. Y again, page again, and do the same with **D-pad right** |
| D3 | U | The whole step. Afterwards, with the editor closed, LB+RB paging and D-pad abilities work as in play |
| D4 | U | The whole step. Also page with LB+RB while S is held, then place S on an empty slot of the new page |
| D5 | U | Replace S, page with LB+RB, then press B: S is back on the page it came from |
| D10 | U | The whole step: the Top bar's face buttons are still refused, and a Top bar D-pad slot with no trigger places |
| E4, held | U | While placing and holding LB+RB, get into combat: the panel closes, and in combat the D-pad abilities and LB+RB paging work, with no "Interface action failed" or blocked-action message. `/reload` before this one |

**F5 fixed 2026-12-14, not yet confirmed in game. Untested again, after installing the fix and `/reload`:**

| Step | Result | What to check |
|---|---|---|
| C7, Toys | U | With a Toy Box filter on (Collections, Toys), the note reads "Some toys are hidden by your Toy Box filters (Collections > Toys)." with no empty box, isn't cut off and doesn't touch the list |
| F5 extra | U | While there, a quick look at two other special characters: the dot in the Place panel's or chat's "Page 1 · LT · …" and the "±10" in the auction house quantity picker's footer. Neither shows as an empty box |

### 2026-12-14, version 0.10.0 with F2 and F5 (`5fe4344`), reported by the user (final retests)

**No failures.** The user's summary: "all looks good". F1 to F5 are all confirmed.

| Step | Result | Seen |
|---|---|---|
| A13, A14 | P | |
| B1 to B8 | P | Includes Clear (B4), which was still open |
| C1, C9 | P | |
| C7 | P | |
| C8 | U | Not enough gear or toys to scroll the list. It passed before F3 changed the list's top edge |
| D1 | P | |
| D2 | P | All parts: the whole step, "held" and "others" |
| D3 | P | Reported as "D3". The "new page" row wasn't named separately |
| D4, D5, D10 | P | |
| E4 | P | |
| E5 | P | |
| G1 | P | |
| H1, H2 | P | H2's overlap part still can't be reached on the user's screen |

**Still untested:**

- C8 with the note showing: when there's enough gear or toys to scroll.
- D3, new page: placing with D-pad left and right after paging, unless it was part of the D3 retest.
- F5 extra: the middle dot and "±10" weren't mentioned.
- D9, D11, E3 and I1 (risks accepted above), D12's quantity picker, H2's overlap part, and I3.
