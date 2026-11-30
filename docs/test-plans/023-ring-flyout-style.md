# Test plan 023: Flyout style for rings

Spec: docs/specs/023-ring-flyout-style.md
Tasks: docs/tasks/023-ring-flyout-style.md
Branch: spec/023-ring-flyout-style
Client: WoW Forever, Interface 16001. Release under test: v0.9.0

Automated checks already passed: luacheck 0 warnings / 0 errors (72 files); busted 3283 successes /
0 failures / 0 errors / 0 pending with the Blizzard export; TOC `## Version: 0.9.0` equals the newest
CHANGELOG heading; Interface 16001; every `.lua` file is in the TOC (20 Ring files); `Ring.lua` is
unchanged from main (the secure code did not change). The stubs can't model the real client. This
run checks what they can't: taint, real secret values, whether moving the flyout in combat is
blocked, the real art, the mount, toy and pet tooltip calls, and how the shared `GameTooltip` behaves.

## How to use this plan

- Mark every step **P** (pass), **F** (fail), **D** (deferred: can't be tested yet, say why) or **U**
  (untested). Never mark P for something you did not see. **D and U are not passes.** Report each
  one to the developer by name. A gate with any D or U among its required steps is "not fully
  verified", and the release decision is the developer's.
- Keep `/console scriptErrors 1` on. Throughout, watch for:
  - Lua errors, including "secret value" errors
  - "Interface action failed"
  - `ADDON_ACTION_BLOCKED` popups
  - **a tooltip left on screen** after a flyout closes
- Do not rely on `taint.log`. It produced nothing in earlier sessions. The signals are the four
  items above.
- If something fails, write down: the step number, the exact message text (and the addon it names),
  the ring style and shape you actually saw, whether you were in combat, which entry type, which bar
  and slot, whether `ActionButtonUseKeyDown` was 1, and whether a `/reload` was done since the last
  install.
- **Any blocked move of the flyout in combat, any "Interface action failed" or
  `ADDON_ACTION_BLOCKED` caused by a step, and any tooltip left on screen in normal play is a FAIL
  of the gate. Stop and tell the developer. Do not work around it.**

### Order, and where `/reload` is allowed
1. Setup (S1-S6). A `/reload` is fine here.
2. **Gate A** (in combat, one fight). **No `/reload`** from A1 until the end of Gate C.
3. **AC21 tooltip checks (Part 2)**. They come before Gate C, so the entry-type, `UberTooltips`,
   comparison-tooltip and moved-HUD-tooltip checks happen before the AC25 checks. No `/reload`.
4. **Gate C** (tooltips never stay). Must run after Gate A and Part 2, **before any `/reload`**.
5. **`/reload` once**, then **Gate B** (the dropdown list). Gate B itself has no `/reload` between
   B1 and B9; B10 is the only one.
6. Parts 5-7 (the rest). `/reload` is allowed from here on.

---

## Setup

### S1. Install (only when you are ready to test)
Follow CLAUDE.md "Installing": delete the installed `Sofabound/` folder (and any older copy under a
former folder name), then copy the repo's `Sofabound/` folder in. Copy nothing else. Log in.
Expected: `/sofa version` shows v0.9.0, no Lua error on login.

### S2. Record the client
- `/dump select(4, GetBuildInfo())` (expect 16001).
- `/dump GetCVar("ActionButtonUseKeyDown")` (expect 1; AC22 needs 1). Confirmed name (CLAUDE.md).
- `/dump GetCVar("UberTooltips")`. The spec names this setting; the CVar name is **unconfirmed** on
  this client. If it prints nil, the `UberTooltips` steps (G8) are **U**.

### S3. Rings, entries and styles
Open the editor with `/sofa rings` (confirmed in `RingEditor.lua`). Add entries with the editor's
Add picker or `/sofa ring help` commands (`/sofa ring <id> add ...`, confirmed in `RingCommands.lua`).
IDs are letters and digits, no spaces. Leave the main "Ring style" option on **Ring** (its default).
Do **not** use the "Ring style" dropdown list to set styles (that is Gate B's risk).

| Ring | Own style (set it now) | Entries |
|---|---|---|
| A | Flyout | all five types: an item (a bag item with a count over 1), a spell (ranked if you have one), a mount, a toy, a pet. Slots 6-8 empty. Also an item that can be put on cooldown. |
| B | Flyout | **all 8 slots filled** (items and spells) |
| C | Ring | a few items and spells |
| D | Ring | a few items and spells (a second Ring-style ring, for paging) |
| E | leave on **Default** | a few items (used in Part 6 and Part 7) |
| F | Flyout | **empty** (no entries) |
| G | Flyout | two or three items. Its macro goes **only on a keyboard bar** (S4). |

Set each own style now, out of combat, in the editor: select the ring, move down to the Style row
and press D-pad left/right (or click the arrows with the mouse). Expected value shown: `Flyout` for
A, B, F and G, `Ring` for C and D, `Default (Ring)` for E. Write down any ring where this did not
work.

Slot 1 with no known icon: a ring whose first entry has no icon yet (uncached) can't be made safely.
Mark that check (the center icon fallback in F7) **U** unless it happens by itself.

### S4. Put the macros on the action bars
Ring macros are named `SB Ring <ID>` (confirmed in `RingData.lua`). Place them with the editor's
**Place on action bar** button (confirmed in `RingEditorPlace.lua`) or by dragging from `/macro`.

**Which slots can hold a macro.** Each bar has a D-pad side (Left group, slots 1-4) and a face-button
side (Right group, slots 5-8). On the **Top bar, the four face-button slots are reserved**. They
have no action and can't hold a macro (`Blizzard_GamepadActionBars/ActionBarButton.lua:871-878`
`CalculateAction`, `ActionBindingUtil.lua:23,46-49`: reserved IDs 5-8, bar 1). So the Top bar's face
side can't be tested. The testable combinations are **7**:

| # | Bar (picker label) | Side | Shape by default |
|---|---|---|---|
| 1 | Top | D-pad | square |
| 2 | LT (Left) | D-pad | square |
| 3 | LT (Left) | face | circular |
| 4 | RT (Right) | D-pad | square |
| 5 | RT (Right) | face | circular |
| 6 | LT+RT (Bottom) | D-pad | square |
| 7 | LT+RT (Bottom) | face | circular |

**Shapes.** In the export the D-pad side (Left group) uses the square style and the face side (Right
group) the circular style (`ActionBarStyles.lua:158-166`, applied at `:220` square and `:233`
circular, also `:291` and `:304`). The Camelot folder has no style override (it holds only flyout
files). So you don't need to make a square button in Edit Mode: D-pad slots give a square flyout and
face slots a circular one. **Your own layout may change this. Always write down the shape you
actually see**, and judge "matching shape" against the button in front of you. The mapping of the
picker's labels (Top, LT, RT, LT+RT) to the bars is from the editor's own labels, not re-checked in
game. If a label seems wrong, say so.

Place the macros like this (one slot each, all different buttons):
- Ring A: on slot #1 (Top D-pad, square), #3 (LT face, circular), #4 (RT D-pad, square), #7 (Bottom
  face, circular). Move it to the other slots for AC19 (Part 5).
- Ring B: on #2 (LT D-pad, square). Later move this bar near a screen edge (Edit Mode, out of combat).
- Ring C (Ring style): on #5 (RT face, circular).
- Ring D (Ring style): on #6 (Bottom D-pad, square).
- Ring E: on any free slot. Ring F: on any free slot.
- Ring G: **on a keyboard bar only**, with a key bound, and **nowhere on the gamepad bars**. This is
  the screen-center case, set up beforehand so nothing needs changing in combat.
- Keep one slot near a screen edge (and a corner if you can).

### S5. A way to fight safely
A target dummy, or a quiet area with weak mobs you can pull on purpose, where you can stay in combat
for several minutes in one fight (a dummy, or a mob that does not die). Know how to leave combat on
purpose.

### S6. Things that may not be available (record, do not guess)
- No Blizzard controller flyout on the character: F1 is **D**.
- Can't ride: the mount-use step (G9) is **D** (deferred, as in spec 015). The mount tooltip is still
  checked.
- No secret name can be produced: the secret-name narration step is **U**.
- No tooltip addon: the tooltip-addon step is **U**.
- No narration (text to speech): the narration steps are **U**.
- No caged pet: the caged-pet step is **U**.
- Options can't be opened in combat on your setup: the in-combat options steps are **U**.

---

## Part 1: Gate A (AC20): moving the flyout in combat

This decides whether the design works. The flyout art is an unprotected child that insecure code moves
in combat. If the move is blocked, **stop and tell the developer.**

Setup: S3 and S4 done. Stand at the dummy. **No `/reload` from A1 until the end of Gate C.** Do A1
to A18 in order, in **one fight**. Changing a ring's own style is out of combat only, so "switching
styles" here means opening a Flyout ring, then a Ring-style ring, then a Flyout ring again.

| Step | Do | Expected | Result |
|---|---|---|---|
| A1 | Enter combat. Tap ring A's macro on slot #1 (Top D-pad, square). | The flyout opens centered on that button, with a square look. No Lua error, no "Interface action failed", no `ADDON_ACTION_BLOCKED`. | |
| A2 | Aim the camera stick at each filled entry of ring A in turn (item, spell, mount, toy, pet). | The camera stays still. Each selected entry shows its highlight, arrow and colored direction indicator, and its normal tooltip in the normal tooltip place. Only the current entry's tooltip shows. | |
| A3 | Aim at an empty slot, then the dead zone, then release the stick. | Empty slot: only a grey direction indicator, no highlight, arrow or tooltip. Dead zone and released stick: nothing shown, no tooltip. | |
| A4 | Aim at the item, note what is highlighted, then tap again. | The **highlighted entry is the one used** (check the count and cooldown), and the flyout closes. The tooltip is gone. The camera does not jump. | |
| A5 | Tap ring A's macro on slot #3 (LT face, **circular**). | Opens centered on **that** button (not the old place), circular look. No error or blocked message. | |
| A6 | Aim at the spell, note what is highlighted, tap again. | The highlighted spell is cast, the flyout closes, no tooltip is left. | |
| A7 | Open ring B's flyout on slot #2 (LT D-pad). Aim at three different entries and tap one. | The tapped entry is the highlighted one. Opens at that button. | |
| A8 | Tap ring A on slot #4 (RT D-pad), then on slot #7 (Bottom face), closing each with B in between. | Each opens at its own button with the right shape. Several different buttons, both shapes, in one fight. | |
| A9 | Trigger ring G with its keyboard bar key (its macro is only on a keyboard bar). Aim at an entry and tap a second time. | The flyout opens at the **center of the screen**, circular, with no message printed and no error. The highlighted entry is used. If ring G can't be triggered in combat, mark **D** and the check moves to E2 (out of combat). | |
| A10 | With a flyout open, open another ring's flyout: ring A open, then tap ring B's macro without closing A. Then ring B open, tap ring A's. | The first closes, the second opens at its own button. Only the second's tooltip can show. No error. | |
| A11 | Move quickly between two flyouts: open A, B, A, B in quick succession, aiming at an entry each time. | Only the current flyout and current entry's tooltip show. Nothing is left behind. No error. | |
| A12 | Open ring A's flyout, then tap ring C's macro (Ring style), then ring A again, then ring D (Ring style). | A Ring-style ring opens as the big ring in the middle with labels, ring name, art and **no tooltip**, as it always did. The flyout opens again at its button. Switching both ways works. | |
| A13 | Hold a trigger so a trigger bar's buttons are expanded, open ring A's flyout from a button on it, close it, release the trigger (the buttons shrink), and open it again. | The new open is centered on the button where it is now. If the macro isn't on a trigger bar, mark **D**: reopening after a button moves can't be done in combat (Edit Mode is blocked), so it is checked out of combat in D5 and D6. | |
| A14 | Open a flyout, then release the trigger it was opened from. | The flyout stays where it opened. | |
| A15 | Close flyouts three ways: B; a tap with the stick centered; a tap on an empty slot. Then open ring F (empty) and tap its macro. | Each closes it with nothing used, no tooltip left, no camera jump. Ring F prints its message in combat instead of opening the editor. | |
| A16 | Open ring A's flyout and use a potion or let a cooldown or count change meanwhile. Watch the icons. | Icons, counts, the cooldown swipe and greying update while it is open. No "secret value" error with spells. | |
| A17 | Open a flyout at a button near a screen edge or corner. | It moves only as far as needed to stay on screen. | |
| A18 | With a flyout open and an entry aimed, disconnect the controller (or turn it off) if safe, then reconnect. | Selection and tooltip clear. No error. If you can't, mark **U**. | |

**Pass rule for Gate A.** A1-A8, A10-A12, A14-A17 must all be **P**. A9 (center), A13 (reopen after
a move) and A18 (disconnect) may be D or U, but then the gate is **not fully verified** and the
developer must be told which. One F, a blocked move, a blocked-action message or a leftover tooltip
fails the gate.

---

## Part 2: AC21 tooltip checks (before Gate C, no `/reload`)

Out of combat. Ring A in a flyout. These come before the AC25 checks (Gate C).

| Step | Do | Expected | Result |
|---|---|---|---|
| G1 | Aim at the **item**. | The item tooltip. | |
| G2 | Aim at the **spell** (also a ranked spell). | The spell tooltip. | |
| G3 | Aim at the **toy**. | The toy tooltip, or just the toy's name if the call fails. Write down which. | |
| G4 | Aim at the **pet**. Then a caged pet if you have one (otherwise U). | The pet tooltip, or just its name. No pet tooltip is left behind when you leave it. | |
| G5 | Aim at the **mount**. | The mount tooltip, or just its name. Write down which. | |
| G6 | Aim at an entry whose data isn't loaded yet (right after logging in or a fresh item). | The name or tooltip appears and updates when the data loads. No error. | |
| G7 | Turn on Blizzard's always-compare-items option and aim at a piece of gear (add one to a ring). | Works. No leftover comparison tooltip. | |
| G8 | `/console UberTooltips 0`, aim at an item. Then `/console UberTooltips 1` and aim again. (U if S2 printed nil.) | The full tooltip either way. | |
| G9 | Use the **mount** from the flyout (second tap). | The mount summons. If the character can't ride yet, mark **D** (deferred, as in spec 015). | |
| G10 | Move the HUD tooltip in Edit Mode, then aim at an entry. | The tooltip appears in its new normal place. | |
| G11 | Beside Blizzard's own controller flyout, if the character has one, compare the tooltip place and look. | Same place and look. Mark **D** if there is none. | |

---

## Part 3: Gate C (AC25, AC13): tooltips never stay on screen

Run after Gate A and Part 2, **before any `/reload`**. A tooltip left on screen in normal play fails
the release. Use ring A in a flyout.

### C1. Moving about
| Step | Do | Expected | Result |
|---|---|---|---|
| C1a | Out of combat: aim quickly between entries, close and reopen, switch quickly between two flyouts (A and B). | Only the current entry's tooltip shows. Nothing is left after a flyout closes. | |
| C1b | Repeat C1a in combat. | Same. | |

### C2. Every way to close a flyout (one row each, tooltip must be gone each time)
Open ring A's flyout and aim at an entry so a tooltip shows, then close it. Rows C2a-C2f can be
done in combat and out of combat (record which). Rows C2g onward are marked.

| Step | Way to close | Expected | Result |
|---|---|---|---|
| C2a | Use an entry (second tap) | Closed, tooltip gone | |
| C2b | B | Closed, tooltip gone | |
| C2c | A tap with the stick centered | Closed, tooltip gone | |
| C2d | A tap on an empty slot | Closed, tooltip gone | |
| C2e | Open another ring (tap another ring's macro) | The first closes, its tooltip is gone | |
| C2f | Open a game window (map, bags, spellbook) | Closed, tooltip gone, and the window's own tooltips work | |
| C2g | Out of combat only: a cinematic starts (U if you can't safely start one) | Closed, tooltip gone | |
| C2h | Die (U unless safe to do) | Closed, tooltip gone | |
| C2i | Get on a vehicle (U if none available) | Closed, tooltip gone | |
| C2j | Start a pet battle (U if none available) | Closed, tooltip gone | |
| C2k | Out of combat: turn "Controller item rings" off from Options (mouse) while a flyout is open. If opening Options closes the flyout first, mark **U** and note "covered by automated tests only" | Closed, tooltip gone. Turn it back on. | |
| C2l | Out of combat: change the main "Ring style" with D-pad left/right on the stepper (not the list) while a flyout is open (a flyout and the Options window can't both be open if opening Options closes it: then mark **U** and note "covered by automated tests only") | Closed, tooltip gone | |
| C2m | Out of combat: change the ring's own style in the editor with a flyout open (same note: if the flyout can't be open with the editor, mark **U**) | Closed, tooltip gone | |
| C2n | Out of combat, open ring B's flyout, then type `/sofa ring B remove 1` in chat (an edit) | Closed, tooltip gone. Put the entry back after. | |
| C2o | Out of combat: make a spare ring (`/sofa ring new`), add an item, set its Style to Flyout in the editor, and put its macro on a free slot. Open **that ring's** flyout and aim at the item, then type `/sofa ring <its ID> rename Spare` | Closed, tooltip gone | |
| C2p | Out of combat: open the spare ring's flyout again (put its macro back on a slot if the rename removed it) and aim at the item, then type `/sofa ring Spare delete` | Closed, tooltip gone | |
| C2q | Hide the whole UI, then show it again, with a flyout open. The key is Alt+Z in standard clients; **unconfirmed here**, check Options > Key Bindings for "Toggle UI" | No error. The flyout is placed again on show. Close it: no tooltip left. | |

Rows C2g-C2j are marked **U** when they can't be done safely. Don't let one row stand for another:
write a result on each row.

### C3. Other tooltips, afterwards, and map pins
Do each check with a flyout open and an entry aimed, then again after it closes, in combat (where
possible) and out of combat. Opening a game window (bags, character, spellbook or map) closes the
flyout. For a tooltip that needs one, do only the "after it closes" check, unless it can be shown
without opening a window. Don't mark the open check P if you couldn't do it. Write on each row which
checks you did. If an open check needs a window, write "open: needs a window". That doesn't stop the
row being P. C3a, C3b, C3f and C3h must also be checked with the flyout open.

| Step | Do | Expected | Result |
|---|---|---|---|
| C3a | World object tooltip (mouse over a mailbox, chest) | Works, stays. The flyout doesn't take it back until you aim at another entry. | |
| C3b | Unit tooltip (a target, a player) | Same. | |
| C3c | Bag item tooltip | Same. | |
| C3d | Inventory or character item tooltip | Same. | |
| C3e | Spell tooltip (spellbook) | Same. | |
| C3f | Action button tooltip | Same. | |
| C3g | A map unit pin tooltip while a flyout is open (open the map via mouse or the pin of a group member) | Same. Mark U if no pin available. | |
| C3h | Bag and cooldown updates, and closing the flyout, while another addon or game tooltip is showing | The other tooltip is left alone. | |
| C3i | With a flyout open, a tap uses the entry that is highlighted (once in combat, once out) | The highlighted entry is used, as in A4. | |

### C4. Other checks
| Step | Do | Expected | Result |
|---|---|---|---|
| C4a | With a tooltip addon installed, repeat C1 and C3a-C3f. (U if none.) | No errors, no leftover tooltip. | |
| C4b | Turn on Blizzard's narration. Aim at an item and a spell in and out of combat. | No "secret value" error. U if narration isn't available. | |
| C4c | Same with an entry that has a secret name, if you can produce one. | No error. Otherwise **U**. | |
| C4d | Blizzard's tooltips (spell, item, unit, action button), a Blizzard flyout, bar paging, trigger bars, Edit Mode, Escape. Then fight again. | All work as before. No blocked message. No leftover tooltip. | |

**Pass rule for Gate C.** Every row must be P except those marked U-allowed (C2g-C2m,
C3g, C4a-C4c). Those may be U/D, but each U is reported by name and the gate is then **not fully
verified**. Any tooltip left on screen in normal play, in any row, fails the gate.

---

## Part 4: Gate B (T3, AC23, AC24): the "Ring style" dropdown list

Do a `/reload` **once, right before B1** (a clean baseline). Then do B1 to B9 **in order, with no
`/reload`**. Risk: opening the dropdown's list (A, Y or the mouse) may taint Blizzard's frame-focus
code (`FrameControlsManager.lua` `SuspendFrame` / `UnsuspendFrame`, reached through
`MenuProxy.OnShow`). D-pad left/right does not use that path. If opening the list causes a blocked
action or breaks focus, **stop and report it.** The developer decides whether to keep the control.
Don't work around it.

| Step | Do | Expected | Result |
|---|---|---|---|
| B1 | Out of combat, controller active, open Options > AddOns > Sofabound (`/sofa settings`, confirmed). Find "Ring style" (after "Controller item rings", before the "Edit rings" row). | A Blizzard dropdown with left/right steppers, showing Ring on a fresh profile. Hover: the tooltip reads "How rings open unless a ring has its own style. Ring: a large ring in the middle of the screen. Flyout: icons around the ring's action bar button." It stays enabled when "Controller item rings" is off. | |
| B2 | Press A to open the list. Close it with B. Reopen with A, pick an option. | Opens and closes. Focus returns to the row. D-pad left/right still changes the value. No error or blocked message. | |
| B3 | Repeat B2 using **Y**. | Same. | |
| B4 | Repeat B2 using the **mouse** (click the box, click away, click again and pick). | Same. | |
| B5 | **Without `/reload`**, close Options with Escape. | Closes. No blocked message. | |
| B6 | Still without `/reload`, open a Blizzard confirmation popup (a delete-item prompt with a junk item, or logout) and cancel it. | Opens, cancels, no blocked message. | |
| B7 | Still without `/reload`, open the gamepad radial menu, then the bags and the character window (including a context menu in the bags), then a dropdown on another Blizzard Options page. | Each works with the controller. Focus is normal. No "Interface action failed". | |
| B8 | Still without `/reload`, enter combat. Use the action bars, bar paging, the radial menu and Escape. | All work. No blocked message. | |
| B9 | If Options can be opened in combat, open it there. Test the **steppers** (D-pad left/right) and then the **list**, separately. Record any "Interface action failed". | No error either way. Otherwise **U**. | |
| B10 | `/reload`. Repeat B5-B8 using only the **steppers** (never open the list). | Compare with B5-B8. If B5-B8 failed and this passes, opening the list is the cause. Write that down. | |

**Pass rule for Gate B.** B1-B8 and B10 must be **P**. B9 may be U (then say so). Any blocked action
or broken focus fails the gate and you stop.

---

## Part 5: Out of combat

Rings as in S3. Main "Ring style" is Ring unless a step says otherwise.

### AC19: Where the flyout opens
Use the 7 testable slots (S4). The Top face side is reserved and can't be tested. The face-button
checks use the LT, RT and Bottom bars.

| Step | Do | Expected | Result |
|---|---|---|---|
| D1 | Move ring A's macro in turn to each D-pad slot: Top, LT, RT, Bottom (#1, #2, #4, #6). Tap each. | Centered on the tapped button, **square** (note the shape you actually see). 4 checks. | |
| D2 | Move it to each face slot: LT, RT, Bottom (#3, #5, #7). Tap each. | Centered on the tapped button, **circular** (note the shape you see). 3 checks. | |
| D3 | For every one of the 7 above, hold and release the trigger if the bar needs one, with the flyout open. | It stays where it opened. | |
| D4 | Change to another bar page and tap the macro there. | Opens at the tapped button on that page. | |
| D5 | Change a bar's scale (Edit Mode) and open again. | Still centered, at the new scale. Reopening after a button changed is placed again. | |
| D6 | Change the UI scale (Options > Video) and open again. | Still centered. If the UI scale changes while it is open, only the next open needs to be right. | |
| D7 | Switch to the compact action bar layout (Edit Mode) and tap the macro on the visible bar. | Opens at the visible button. | |
| D8 | Move a bar next to each screen edge (and a corner) and tap. | The flyout moves only as far as needed to stay on screen. The center icon and slots move together. | |

### AC22: Several slots, keyboard bar, hidden bar
| Step | Do | Expected | Result |
|---|---|---|---|
| E1 | Confirm `ActionButtonUseKeyDown` is 1 (S2). Put ring A's macro on two visible slots. Tap each in turn. | Opens at the **tapped** one each time. | |
| E2 | Trigger ring G (keyboard bar only). | Center of the screen, circular, no message, no error. If it can't be triggered, mark **D** and say why. | |
| E3 | Put a ring's macro on a gamepad bar that is hidden (not the active bar). Trigger it. | Center of the screen, no error. If it can't be triggered, mark **D**. | |
| E4 | Put ring B's macro on the same bar as ring A's. Tap ring A's macro. | Opens at ring A's button, not B's. | |

### Art and look (AC21)
Check both shapes using a D-pad slot (square) and a face slot (circular). Note the shapes you see.

| Step | Do | Expected | Result |
|---|---|---|---|
| F1 | Beside a real Blizzard controller flyout if you have one. | Art and size look the same. **D** if none. | |
| F2 | Look at the icon **mask edges**, in both shapes. | Round or square, no bright or dark fringe. | |
| F3 | Use a potion or spell on cooldown. Look at the **cooldown swipe**. | Fills the icon, right color and shape. | |
| F4 | Open on a circular button, then a square one, then a circular one again. | The swipe's color and shape follow each shape, with no leftovers. | |
| F5 | Look at the **item count** on a stack. | In its corner and readable. | |
| F6 | Aim at an entry. Look at the **direction indicator**. | Width fits the slot and points at the entry. Greyed for an empty slot. | |
| F7 | Look at the center icon. | It is the ring's icon, matching the covered button. A ring with no known icon: **U** (can't be made safely). | |
| F8 | Look at empty slots (ring A slots 6-8). | Blizzard's empty-slot art. | |
| F9 | If a flat fallback shows (missing atlas), look at it. | Entries, selection and empty slots can be told apart. Note if it appeared. | |
| F10 | Look for labels or the ring's name on a flyout. | None. | |
| F11 | Use up an item so an entry has count 0, or an unusable spell. | The entry looks greyed like it does in the ring. | |
| F12 | Ring B with all 8 slots filled. | All eight positions look right. | |

---

## Part 6: Options page and the editor (AC23)

Options page "Ring style" (use the steppers for these, not the list; the list is Gate B). After
each change `/reload` and check it stayed.

| Step | Do | Expected | Result |
|---|---|---|---|
| I1 | On the options page, D-pad left/right on "Ring style". | Steps Ring and Flyout. Looks like Blizzard's steppers. | |
| I2 | Set it to Flyout. Tap ring E (Default). | A flyout. Rings with their own style (A, C) are unchanged. | |
| I3 | Set it back to Ring. Tap ring E. | The big ring. | |
| I4 | `/reload` with it on Flyout, then again with Ring. | The choice survives each `/reload`. | |
| I5 | After changing it, use the options window, Escape and the action bars. | No blocked-action messages. | |
| I6 | Turn "Controller item rings" off. | "Ring style" stays enabled. Turn it on again. | |
| I7 | Open a ring, change the setting some way that leaves it open (if possible). | An open ring or flyout closes. Rings on Default change style. If not possible, **U**. | |

Editor "Style" row (`/sofa rings`).

| Step | Do | Expected | Result |
|---|---|---|---|
| J1 | Select a ring. Look between the 8-slot grid and the panel buttons. | A "Style" label on the left. On the right: a back arrow, the value in a box and a next arrow. The text isn't clipped. The tabs, pickers, Back button, rename box, drag targets and footer still line up. | |
| J2 | Look with no ring selected. | The row is not shown. | |
| J3 | D-pad Down from the bottom-row slots. | Focus goes to the Style row. Down again goes to the panel button Down reached before this spec. | |
| J4 | D-pad Up from a panel button. | Focus goes to the Style row. Up again goes to the bottom-row slot Up reached before this spec. | |
| J5 | On the row, Left and Right across all three values. | Default, Ring, Flyout. No wrap. Focus never leaves the row. The stepper sound plays on a step. | |
| J6 | On the row, press A and X. Press B. Press Y, LB, RB. | A and X do nothing. B returns to the tabs. Y and LB/RB behave as elsewhere in browse mode. Footer prompts follow the editor's rules, with no extra left/right prompt. | |
| J7 | Pick up a slice (move mode) and try to reach the row with the D-pad. Try a mouse drag onto the row. | The row is not a target. | |
| J8 | With the mouse, click the next arrow, then the back arrow, then at the ends. | Each click steps the value and focuses the row. The arrow that can't go further looks disabled and does nothing. No pop-up list. | |
| J9 | Look at the arrows hovered, pressed, pressed and dragged off, and at an end. | Blizzard stepper looks, returning to normal after. | |
| J10 | With the main style Ring, set the ring to Default. Change the main style while the editor is open. | The row shows `Default (Ring)` then `Default (Flyout)`. | |
| J11 | Set Ring or Flyout. | Saves at once, applies to that ring only. | |
| J12 | Open a picker, the confirm panel and the rename box in turn. | The row is hidden and can't be clicked while they cover it. | |
| J13 | `/reload`. | The ring's style and the main setting survive. | |
| J14 | Rename a ring, add and remove an entry, move one. | The ring keeps its style. Delete a ring and make a new one with the same ID: it starts on Default. | |
| J15 | In another language if you can. | The text fits. Otherwise **U**. | |
| J16 | Afterwards, Escape and the action bars. | No blocked-action messages. | |

---

## Part 7: Paging (AC24), then the regression check

Paging. Rings C and D are Ring style, A and B Flyout. This part changes the main style, so do the
regression check (L) last.

| Step | Do | Expected | Result |
|---|---|---|---|
| K1 | Open ring C, press RB. | It pages to ring D (list order), skipping flyouts. LB goes back. No wrap at the ends. | |
| K2 | Open ring A's flyout. Press LB and RB. | **Nothing happens**, and the keys don't trigger their normal game actions (no jump, target change or other action). The flyout stays open. | |
| K3 | In combat, repeat K1 and K2. | Same. | |
| K4 | Set all rings to Flyout in the editor. Open a flyout and press LB/RB. | Nothing happens. Put C and D back on Ring afterwards. | |
| K5 | Set ring E to Default and change the main setting. Open the ring. | Paging follows the new styles. | |

In combat (only if Options can be opened in combat; otherwise mark **U**):

| Step | Do | Expected | Result |
|---|---|---|---|
| K6 | In combat, change the main "Ring style" with the stepper. Open a ring. | Open rings and paging keep their current styles until combat ends. No error. | |
| K7 | End the fight. | Any open ring or flyout closes. Rings on Default now use the new style, and paging reflects it. | |
| K8 | In combat, change the setting and change it back before the fight ends. | Nothing closes and nothing changes afterwards. | |

Regression check. Do this **last**, because L1 changes every ring to Ring style.

| Step | Do | Expected | Result |
|---|---|---|---|
| L1 | Set every ring and the main option to Ring. Open each. | They look and work exactly as in 0.8.4: art, labels, ring name, aiming, tap-aim-tap, B, no tooltip. | |
| L2 | Open the Sofabound options page. | All other options work as before (checkboxes, "Edit rings", stick scrolling group). | |
| L3 | Walk the editor's other features: add, remove, move, swap, clear, rename, the pickers, the slot picker, drag and drop. | All work as before. | |
| L4 | Check tab cycling and the AH buy confirmation. | As before. | |
| L5 | Use Blizzard's flyouts, bar paging, trigger bars, Edit Mode and Escape after using flyouts in and out of combat (earlier). | All work. No blocked-action messages. | |
| L6 | Play for a minute with all flyouts closed. | No tooltip on screen and no Lua error. | |

---

## Results sheet

| Area | AC | Result (P/F/D/U) | Notes |
|---|---|---|---|
| Gate A: combat move (Part 1) | AC20 | | |
| Tooltips by type (Part 2, G1-G11) | AC21 | | |
| Mount use (G9) | AC21 | | |
| Gate C: tooltips stay away (Part 3) | AC25, AC13 | | |
| Gate B: dropdown list (Part 4) | AC23, AC24 | | |
| Position (D1-D8) | AC19 | | |
| Several slots / keyboard bar (E1-E4) | AC22 | | |
| Art (F1-F12) | AC21 | | |
| Options and editor (I, J) | AC23 | | |
| Paging (K) | AC24 | | |
| Regression (L) | AC25 | | |

Record every deferred or untested item by name (for example: "mount use: deferred, can't ride",
"narration: untested, none available").
