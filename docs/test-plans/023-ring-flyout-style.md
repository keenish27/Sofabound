# Test plan 023: Flyout style for rings

Spec: docs/specs/023-ring-flyout-style.md
Tasks: docs/tasks/023-ring-flyout-style.md
Branch: spec/023-ring-flyout-style
Client: WoW Forever, Interface 16001. Release under test: v0.9.0

Automated checks already passed: luacheck 0 warnings / 0 errors (78 files); busted 3997 successes /
0 failures / 0 errors / 0 pending with the Blizzard export; TOC `## Version: 0.9.0` equals the newest
CHANGELOG heading; Interface 16001; every `.lua` file is in the TOC (22 Ring files);
`Ring.lua`'s existing snippets are unchanged from main, except `PRE_CLICK_SNIPPET`, which binds B only
when the action bar buttons aren't watched and numbers each session. Two bar snippets are new. The stubs can't model the real client. This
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
2. **Part 0, action bar safety**, first and before any other combat test. A `/reload` is fine here, but
   do one right before Gate A.
3. **Gate A** (in combat, one fight). **No `/reload`** from A1 until the end of Gate C.
4. **AC21 tooltip checks (Part 2)**. They come before Gate C, so the entry-type, `UberTooltips`,
   comparison-tooltip and moved-HUD-tooltip checks happen before the AC25 checks. No `/reload`.
5. **Gate C** (tooltips never stay). Must run after Gate A and Part 2, **before any `/reload`**.
6. **`/reload` once**, then **Gate B** (the checkbox). Gate B itself has no `/reload` between B1
   and B11; B12 is the only one.
7. Parts 5-7 (the rest). `/reload` is allowed from here on.

**Safety comes first: Part 0's stop and recovery steps apply in every part and override every
no-`/reload` rule.** Get safe and write down what happened, then `/reload` if you need to. Mark that
gate or step as failed and stop. Once there's a fix, repeat Part 0, then start any affected
no-`/reload` sequence again from its beginning. For Gate A, Part 2 and Gate C, that's A1.

---

## Setup

### S1. Install (only when you are ready to test)
Follow CLAUDE.md "Installing": delete the installed `Sofabound/` folder (and any older copy under a
former folder name), then copy the repo's `Sofabound/` folder in. Copy nothing else. **Quit WoW completely and start it again**, because
this build adds new files. Then log in.
Expected: `/sofa version` shows v0.9.0, no Lua error on login.

### S2. Record the client
- `/dump select(4, GetBuildInfo())` (expect 16001).
- `/dump GetCVar("ActionButtonUseKeyDown")` (expect 1; AC22 needs 1). Confirmed name (CLAUDE.md).
- `/dump GetCVar("UberTooltips")`. The spec names this setting; the CVar name is **unconfirmed** on
  this client. If it prints nil, the `UberTooltips` steps (G8) are **U**.

### S3. Rings, entries and styles
Open the editor with `/sofa rings` (confirmed in `RingEditor.lua`). Add entries with the editor's
Add picker or `/sofa ring help` commands (`/sofa ring <id> add ...`, confirmed in `RingCommands.lua`).
IDs are letters and digits, no spaces. Leave "Open rings as flyouts by default" **off** (its default).
Do **not** use that checkbox before Gate B, except where a step says to.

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

## Part 0: Action bar safety (AC31). Do this first

Sofabound now watches the 32 buttons on Blizzard's four gamepad bars. A problem could stop those
buttons from working, **even with no ring open and in combat**. Use a training dummy or an easy enemy,
and know how to move and fight with the keyboard and mouse. Quit WoW completely and start it again
after installing, unless you already have. Then run this so that Lua errors are shown:

```text
/console scriptErrors 1
```

**Before Z1,** put a skill on the LT bar's B button that you can use now, in and out of combat. It
can't be a ring's macro, and ideally it shouldn't need a target. Move any ring macro that's on that
button.

**Stop right away** if a press or release unexpectedly does nothing even once, a button stays stuck, or
you see a blocked-action message, popup or Lua error. A skill can also fail for normal reasons, such as
a cooldown, range, resources or having no target. **If you can't tell why it failed, stop.** **Don't keep testing in combat.** A press can fail with no
message. Then:
1. Get safe. Use the keyboard or mouse if they work. Mouse clicks on these 32 buttons may fail too.
2. Write down what you pressed, the exact message or error (or "none"), whether you were in combat,
   and which addons are on.
3. `/reload` when it's safe.
4. If it happens again, turn "Controller item rings" off **and then `/reload`**. Turning it off without
   a `/reload` isn't enough. You can also disable Sofabound and `/reload`.
5. If it still happens, check your other addons. Report it, and don't release this version.

| Step | Do | Expected | Result |
|---|---|---|---|
| Z1 | Have rings on and at least one ring. Close every ring. **Out of combat,** use skills on all four bars (no trigger, LT, RT, LT+RT). Jump, tap Interact, hold Interact for over 0.5 s, press Inspect, and press B with a target. Change bar pages and use a Blizzard flyout. Hold and release jump, and a press-and-hold or channelled skill if you have one. Click one of these buttons with the mouse. | Everything works on the first press and stops when you let go. B clears your target. Nothing sticks. No message. Mark anything you can't do **U**. | |
| Z2 | Only if Z1 passed: do it again **in a safe fight**, but skip anything you can't do in combat. Then leave combat and use each bar again. | Same as Z1. | |
| Z3 | **Is the watch on?** In a safe fight, open a ring and **press and hold jump**. Don't use a close out of combat as proof: the release check can also close a ring then. | You jump, and the ring closes **while jump is still held**. If it stays open, the Jump button isn't watched. **Stop and report it.** Don't mark any steps that need the watch as **P**. | |
| Z4 | In a safe fight, target something. Make sure you aren't casting or choosing a spell's target. Open a ring, center the stick and press B without a trigger. **Target something again** (an enemy, if the LT+B skill needs one). Check that the LT+B skill is ready, in range and that you have enough resources. Reopen the ring, hold LT and press B. | B closes it **and** clears your target. LT+B uses its skill on the **first** press and closes it. If B only closes it and the first LT+B is lost, the watch is off. **Stop and report it.** Z3 and Z4 don't show that all 32 buttons are watched: M2 checks the others. | |
| Z5 | With a ring open, in combat and out, hold a skill button (press-and-hold if you can), then let go. Compare it with holding and letting go of the same button with no ring open. | The ring closes as you press, and the skill starts on the first press. While held and when you let go, it works the same as with no ring open, including repeated casts if Press and Hold Casting is on. Nothing sticks. | |

**Pass rule for Part 0.** Z1 to Z5 must be **P**, apart from actions marked **U** because you couldn't do
them. If not, **stop**: don't go on to Gate A or the rest of the plan.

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
| A15 | Close flyouts three ways: B (it also does its normal action, such as clearing your target); a tap with the stick centered; a tap on an empty slot. Then open ring F (empty) and tap its macro. | Each closes it with nothing used, no tooltip left, no camera jump. Ring F prints its message in combat instead of opening the editor. | |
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
| C2l | Out of combat: change "Open rings as flyouts by default" with A while a flyout is open (a flyout and the Options window can't both be open if opening Options closes it: then mark **U** and note "covered by automated tests only") | Closed, tooltip gone | |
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

## Part 4: Gate B (AC23, AC24): the "Open rings as flyouts by default" checkbox

**This replaces the first Gate B, which failed on 2026-11-30.** The "Ring style" dropdown gave a
failed-action message when A opened its list, then a blocked-action popup on B. The checkbox has no
list, but it uses a new kind of setting for this page, so it needs its own check. If any step shows
a blocked action or breaks focus, **stop and report it.**

`/reload` **once, right before B1**. Then do B1 to B11 **in order, with no `/reload`**. Don't press
"Edit rings" during Gate B: it closes Options from Sofabound's code, which could cause a problem of
its own. WoW reuses its checkbox frames, so B4 to B6 check Blizzard's own controls after ours.

| Step | Do | Expected | Result |
|---|---|---|---|
| B1 | Out of combat with the controller active, open Options > AddOns > Sofabound (`/sofa settings`). Find "Open rings as flyouts by default". | A checkbox after "Controller item rings" and before the "Edit rings" row. It's off on a fresh profile. There's no dropdown or arrows. Its tooltip says each ring's Style setting can override it. It stays enabled when "Controller item rings" is off (turn that back on afterwards). | |
| B2 | Press A on it several times, leaving it on. Move to another row and back. | It switches each time and no list opens. Focus stays normal. No error or blocked message. | |
| B3 | Press Y, then D-pad left and right on it. Click it with the mouse, twice. | No list opens. The mouse switches it each time. Focus stays normal. No error or blocked message. | |
| B4 | **Without closing Options**, open a Blizzard Options page with several checkboxes and scroll through it. Switch a harmless checkbox with A and back, then with the mouse and back. Return to the Sofabound page and switch ours twice. | All of them work. Focus stays normal. No error or blocked message. | |
| B5 | Still without closing Options, go to a **Blizzard dropdown**. Open it with A and close it with B. Open it again and pick another value, then put the old one back. Close Options with **B**. | It all works and Options closes normally. No failed-action message or popup. | |
| B6 | Reopen Options and switch our checkbox twice. Repeat B4 and B5, but close Options with **Escape**. | Same as B4 and B5. | |
| B7 | Optional: this resets **every** setting on the Sofabound page, so note them first. With our checkbox on, choose "Defaults", then **Current Settings** (never All Settings). Repeat B5 twice, closing Options once with B and once with Escape. Put your settings back. | Our checkbox turns off. The rest works as in B5. If skipped, **U**, and say "Defaults" is unverified. | |
| B8 | Open a Blizzard confirmation popup (deleting a junk item, or logout) and cancel it. | It opens and cancels. No blocked message. | |
| B9 | Open the gamepad radial menu, the bags and the character window (including a context menu in the bags). | Each works with the controller. Focus is normal. No failed-action message or popup. | |
| B10 | Enter combat. Use the action bars, bar paging, the radial menu and Escape. | All work. No blocked message. | |
| B11 | If Options can be opened in combat, note any message after **each** of these: (a) opening the Sofabound page, (b) switching "Controller item rings" off and on, (c) switching our checkbox. Then leave combat. | No message at any point. Rings on Default change style only after combat. Any message fails the gate, but (a) or (b) means the older checkboxes cause it too. If Options can't be opened, **U**. | |
| B12 | `/reload`, then look at our checkbox. Finish with it **off** (Parts 5 to 7 expect that). | Your choice survived the `/reload`. | |

**Pass rule for Gate B.** B1 to B6, B8 to B10 and B12 must be **P**. B7 and B11 may be U (then say so).
Any blocked action or broken focus fails the gate and you stop.

**If a step fails,** write down the step and message, and stop. If the developer asks, `/reload` and
repeat the step using only "Controller item rings" instead of our checkbox. If that fails too, the new
kind of setting isn't the only cause. The gate still fails either way.

---

## Part 5: Out of combat

Rings as in S3. "Open rings as flyouts by default" is off unless a step says otherwise.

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

### Walking while the camera stays still (AC29)
**Before W1, quit WoW completely and start it again.** This build adds new files, and `/reload` may
not load them.

Do W1 to W4, W6 and W8 to W13 with a flyout (ring A), then again with a Ring-style ring (ring C).
W5 is for ring C only. Stop at any blocked
action, popup or Lua error, or if the sticks or buttons stop working. Reload, then report it.

| Step | Do | Expected | Result |
|---|---|---|---|
| W1 | `/reload`. Before opening a ring, try both sticks. Switch to the mouse and keyboard and back to the controller, then try both sticks again. | You can walk and the camera turns normally, before and after switching. No message. | |
| W2 | Out of combat, open it. Push the left stick, then the right stick, then both. | You can walk, the aim follows the right stick, the camera doesn't move, and both work together. | |
| W3 | Open it, hold the right stick, and close it with each of these in turn: the second tap, B and jump. | The camera stays still until you center the stick or about 0.5 s pass, then turns normally. You can walk the whole time. | |
| W4 | In combat, repeat W2 and W3. Then open it and use an ability, with and without a trigger held, reopening it each time. | Same as before. Jump and both abilities work on the first press and close it. | |
| W5 | Ring C only: open it, hold the right stick, page with LB/RB, then close it. Do this in and out of combat. | The camera stays still while paging. After closing, it turns normally as in W3. | |
| W6 | Open it out of combat, enter combat, then close it. Reopen it in combat, let combat end, then close it. | You can walk and the camera stays still each time it's open. After it closes, the camera turns normally. | |
| W7 | Close every ring. Switch between the controller and the mouse and keyboard. Use the ping wheel if you can open it (otherwise **U**), a Blizzard flyout, the action bars in and out of combat, Options and Escape. | All work normally. No message. | |
| W8 | Open it and push the right stick gently in every direction, less than halfway. Walk at the same time. | The camera stays still and you can walk. | |
| W9 | Hold the right stick so the camera turns, then open it while still holding the stick. Then close it while walking. Repeat in combat. | The camera stops turning when it opens, without drifting. You can keep walking. After closing, it turns normally as in W3. | |
| W10 | Open it and hold both triggers (Blizzard's right-stick zoom) while aiming. Then start zooming with both triggers, open it if you can, center the stick, close it and release the triggers. Repeat in combat. | The triggers don't close it. Afterwards, zooming doesn't continue or start again by itself, no camera push is ignored, and both triggers zoom normally. **Record** any zooming while you aim. | |
| W11 | Open a Blizzard scroll window, flyout or ping wheel while it's open, or during the short hold after it closes. Try in combat too. Anything that can't be open at the same time is **U**. | **Record** what the right stick controls. Afterwards the camera, scrolling, Blizzard's flyout and wheel, and Escape all work. | |
| W12 | Open it and hide the UI (Alt-Z). Push both sticks, then press and release A. Wait a second, try both sticks, then show the UI. Reopen it, hide the UI again, push the right stick and press B. Wait a second and try both sticks, then show the UI and try both again. Repeat the B part with a second tap instead of B. Do all of this in and out of combat. | You can walk the whole time. While it's open, the camera stays still. A, B and the second tap each close it. A and B also do their normal action, and the second tap uses its entry if you're aiming at one. After closing, the camera turns normally once the hold ends, with the UI hidden and after it's shown. If A, B or the second tap doesn't close it or work normally, report that, and don't assume which part is wrong. | |
| W13 | Hide the UI, open it and push both sticks. Show the UI and push both again, then close it. Repeat, but close it before showing the UI. Do both in and out of combat. | You can walk the whole time. The camera might move until you show the UI, then stays still while it's open. After it closes, the camera turns normally once the hold ends, also with the UI hidden. | |

**If you can walk in W2 but the camera moves,** AC29 fails. Find out which of these is the cause: our
frame was refused, or it was made but its handler doesn't hold the camera. Both look the same in
game. Stay out of combat with every ring and window closed. Run the commands **in order**, and record
everything they print. None of them have been run in game yet, so if one gives an error, its result is
unknown. It isn't a pass.

1. **Look for our frame.** This only reads frames. Blizzard's exported code doesn't use
   `EnumerateFrames()`, so it may not exist.
```text
/run local f=EnumerateFrames() while f do if not f:IsForbidden()and rawget(f,"ProcessGamepadStickInput")then print(f.cooldownInfo~=nil,f.wedgeAngleOffsetInitial,f:IsShown(),f:IsGamePadStickEnabled(),f:IsGamePadButtonEnabled())end f=EnumerateFrames(f)end
```
   - `true nil false false false`: our frame was made and set up, there's no sign that Blizzard's
     `OnLoad` ran, and the frame is off while rings are closed. This is the expected line.
   - A number as the second value (about 1.57): Blizzard's `OnLoad` ran. **Stop here**, `/reload` and
     report it.
   - `false nil` at the start: a frame was made but its setup didn't finish.
   - No line: our frame probably wasn't made. Several lines: another addon may use this template.
2. **Check that both templates exist.** If either prints nothing or `nil`, our code refuses to make
   the frame.
```text
/dump C_XMLUtil.GetTemplateInfo("SofaboundCameraHoldTemplate")
```
```text
/dump C_XMLUtil.GetTemplateInfo("RadialWheelFrameTemplate")
```
3. **Make a separate test frame.** It should print `nil false function table table`. If the first
   value is a number, **stop**, `/reload` and report it. If another value differs, our code refuses
   the frame, so go to step 6.
```text
/run local f=CreateFrame("Frame",nil,nil,"SofaboundCameraHoldTemplate") f:EnableGamePadButton(false) f:EnableGamePadStick(false) f:Hide() TH=f print(f.wedgeAngleOffsetInitial,(f:IsProtected()),type(f.IsOnCooldown),type(f.CancelButton),type(f.Pointer))
```
4. **Check its parts.** This should print `function`, `function`, `table`, `function`. If not, our code
   refuses the frame, so go to step 6.
```text
/dump type(Square), type(TH.CancelButton.SetSelected), type(TH.CancelButton.SelectedTexture), type(TH.Pointer.Hide)
```
5. **Turn it on,** then try the left stick, the right stick and both. Then turn it off. If it doesn't
   hold the camera, the template doesn't work this way. If it does, the cause is in our other setup
   steps or in when the hold is turned on.
```text
/run TH.cooldownInfo={endTimeMs=math.huge} TH:Show() TH:EnableGamePadStick(true) print("test frame on")
```
```text
/run TH:EnableGamePadStick(false) TH:Hide() print("test frame off")
```
6. `/reload` to remove the test frame.

### Closing when you do something else (AC27, AC31)
**Part 0 must have passed on this build, and its stop and recovery steps apply here too.** Do M1 to M13
with a flyout (ring A), then again with a Ring-style ring (ring C). M14 to M17 only need to be done
once. Out of combat unless a step says otherwise.

| Step | Do | Expected | Result |
|---|---|---|---|
| M1 | Open it, then press jump. | You jump, and it closes as you press. | |
| M2 | Open it, then use an ability on A, B, X, Y and each D-pad direction that has one, reopening it each time. Use buttons that don't open a ring. Do this on all four bars: no trigger, LT, RT and LT+RT. **Include LT+B.** Repeat in combat. | Each ability works on the **first** press, and it closes as you press. | |
| M3 | Open it and hold then release LT, RT, LB, RB and each stick click, one at a time. | None of them close it. LB/RB page between Ring-style rings as before. | |
| M4 | Open it and keep holding its button for 2 seconds, then let go. Aim and tap again. Repeat with its macro on a trigger bar, releasing and pressing the trigger again between taps. | It stays open until the second tap, which uses the entry. | |
| M5 | Open it and open a Blizzard flyout, if the character has one. Reopen it, then tap another ring's macro. | The Blizzard flyout opens and stays open, and ours closes. The other ring opens and stays open. | |
| M6 | Open it in combat and press jump. Reopen it and use an ability. Reopen it and let combat end without pressing anything. Then use an ability. | Each press works the first time and closes it. It stays open as combat ends, and the next ability closes it. If you can get a temporary bar (such as targeting) in combat: presses there work but leave it open (otherwise **U**). | |
| M7 | Run `/console ActionButtonUseKeyDown 0`, then repeat M1, M2, M4 and M5. Put it back with `/console ActionButtonUseKeyDown 1`. | Same results. | |
| M8 | Target something, open it and press B without a trigger. Target something again, reopen it and hold then release LT. Then hold LT and press B. Do all of this in and out of combat. | B closes it **and** does its normal action (such as clearing your target). LT on its own doesn't close it. LT+B uses its skill on the first press and closes it. | |
| M9 | Repeat M4 (including its M7 version) at a low frame rate and then a high one, such as by changing the maximum frame rate in Options. | The second tap uses its entry **once** each time, and it doesn't reopen. Letting go of its opening button doesn't close it. | |
| M10 | Without `/reload`, close it out of combat with another button (M1). Then enter combat, open it and use an entry. Try the action bars, bar paging, a Blizzard flyout and Escape, in and out of combat. | The entry works once. Everything else works normally. No blocked-action message. | |
| M11 | Open it, press and hold an ability button as combat starts, then let go. Reopen it in combat, press and hold an ability button as combat ends, then let go. Then hold an ability button, open it, and let go of that button. Try this in and out of combat. Close it afterwards. | A press made while it's open closes it and works once. If the button was already held when it opened, it stays open, also when you let go. Letting go never closes or opens a ring, then or later. | |
| M12 | Out of combat, open it and hold LB. Press A or X, let go, then let go of LB. Repeat with RB. Repeat in combat. | Ring A: LB/RB do nothing while held. Ring C: LB/RB page once when pressed, if there's another Ring-style ring that way (RB goes to ring D). The ring that's showing closes as you press A or X, and the button does its normal action. Nothing sticks or triggers by itself, and LB and RB both work normally afterwards. | |
| M13 | With the macro on the LT bar, then on LT+RT: open it, let go of the triggers, hold them again, aim and tap. Also do it with the stick centered, and open ring B from ring A. In and out of combat. | The second tap uses its entry **once** and it doesn't reopen. The centered tap only closes it. Opening ring B leaves ring B open. | |
| M14 | With **no ring open**, use all four bars, jump, interact and B. Change bar pages and use a Blizzard flyout. Do this in and out of combat. | Everything works on the first press. No message. | |
| M15 | Out of combat: open and close Edit Mode, move and put back an ability with Blizzard's action bar editing, place and remove a ring's macro with Sofabound's editor, switch between the controller and the mouse and keyboard, and open a Blizzard popup. Then repeat M14. | Everything works. No failed or blocked-action message. | |
| M16 | `/reload` in combat. Once combat ends, repeat Z3, Z4, M2 and M8. Then play normally for at least 15 minutes with your usual addons, in and out of combat, and repeat M14. | Same results, with no lost presses or messages. | |
| M17 | **Last:** turn "Controller item rings" off and use each bar. Then `/reload` and repeat M14. Turn rings back on, then repeat Z3 and Z4. | The bars work with rings off, before and after the `/reload`. The watch is on again afterwards. | |

## Part 6: Options page and the editor (AC23)

Options page checkbox, "Open rings as flyouts by default". After each change, `/reload` and
check it stayed.

| Step | Do | Expected | Result |
|---|---|---|---|
| I1 | On the options page, press A on the checkbox twice. | It turns on, then off. No list opens. It looks like the page's other checkboxes. | |
| I2 | Turn it on. Tap ring E (Default). | A flyout. Rings with their own style (A, C) are unchanged. | |
| I3 | Turn it off. Tap ring E. | The big ring. | |
| I4 | `/reload` with it on, then again with it off. | The choice survives each `/reload`. | |
| I5 | After changing it, use the options window, Escape and the action bars. | No blocked-action messages. | |
| I6 | Turn "Controller item rings" off. | The flyout checkbox stays enabled. Turn "Controller item rings" on again. | |
| I7 | Open a ring, change the setting some way that leaves it open (if possible). | An open ring or flyout closes. Rings on Default change style. If not possible, **U**. | |

Editor "Style" row (`/sofa rings`).

| Step | Do | Expected | Result |
|---|---|---|---|
| J1 | Select a ring. Look between the 8-slot grid and the panel buttons. | A "Style" label on the left. On the right: a back arrow, the value in a box and a next arrow, at their normal size and position. The list isn't open. The text isn't clipped. The row has no blue highlight, with or without focus. The tabs, pickers, Back button, rename box, drag targets and footer still line up. | |
| J2 | Look with no ring selected. | The row is not shown. | |
| J3 | D-pad Down from the bottom-row slots. | Focus goes to the Style row. A large gold arrow just left of the back arrow points at the value box and moves slightly side to side. It doesn't cover the "Style" label or the back arrow, even when it moves. It isn't flat (a plain ">"). Down again goes to the panel button Down reached before this spec. | |
| J4 | D-pad Up from a panel button. | Focus goes to the Style row, with the same arrow. It goes away when focus leaves the row. The slots, tabs and panel buttons keep their own highlight. Up again goes to the bottom-row slot Up reached before this spec. | |
| J5 | With the list closed, press Left and Right on the row across all three values. | Default, Ring, Flyout. No wrap. Focus never leaves the row, and no list opens. The stepper sound plays once per step, and not at the ends. | |
| J6 | On the row with the list closed: press X, Y, LB and RB. Press B. Go back to the row and look at the footer. (A is in J17.) | X does nothing. Y, LB and RB work as elsewhere in browse mode. B returns to the tabs. On the row, the footer includes "A Select" and has no left/right prompt. | |
| J7 | Pick up a slice with A (move mode) and try to reach the row with the D-pad. Try a mouse drag of a slice onto the row. Then pick up a slice with A again and click the value box. | The row is never a target, and the drag changes nothing. Clicking the box cancels the move, then opens the list. The slices don't change. | |
| J8 | With the list closed, click the next arrow, then the back arrow, then a disabled arrow at each end. (Clicks with the list open are in J20 and J21.) | Each click on an arrow that can step changes the value once, plays one sound and focuses the row. A disabled arrow looks disabled and does nothing. No arrow click opens the list. | |
| J9 | Look at the arrows **and the value box** hovered, pressed, and pressed then dragged off. Look at an arrow at its end, and at the box with the list open. Close the editor, or open a picker, while a button is held. | They look like Blizzard's dropdown and stepper controls. The box's text moves slightly while pressed. With the row focused, its gold arrow doesn't cover the back arrow or its hover and press looks. Nothing stays hovered or pressed afterwards, and no gold arrow stays behind. Nothing is missing or flat. | |
| J10 | Set the ring to Default. With the editor open, change the main setting if you can. If you can, do it again with the list open. | The box shows `Default (Ring)` or `Default (Flyout)`, matching the main setting. An open list either updates that text or closes. Otherwise **U**. | |
| J11 | Set Ring or Flyout. | Saves at once, applies to that ring only. | |
| J12 | Open each picker, the confirm panel and the rename box in turn, then close them. | Each one hides the row, and it can't be clicked. The list is never open under them or when they close. | |
| J13 | `/reload`. | The ring's style and the main setting survive. | |
| J14 | Rename a ring, add and remove an entry, move one. | The ring keeps its style. Delete a ring and make a new one with the same ID: it starts on Default. | |
| J15 | In another language if you can. | The text fits. Otherwise **U**. | |
| J16 | `/reload`. Open and close the list, then use Escape and the action bars. | No Lua errors, blocked-action messages or "Interface action failed". | |

Style list (F2). Do these **out of combat**, except J28. **`/reload` right before each of J16, J26, J27
and J28, and before retrying one that showed a message**, because "Interface action failed" only shows
once per load. Any Lua error, "Interface action failed" or blocked-action message in any step is a **FAIL**.
Stop and write down the exact message.

| Step | Do | Expected | Result |
|---|---|---|---|
| J17 | With the D-pad on the row, press A. Try it on a ring set to each of the three values. | The list opens with Default, Ring and Flyout. The current value has gold text, a faint gray band and the large gold arrow. The others are light gray, with no radio buttons. The list has an outline in the color and opacity set in Blizzard's options (normally gold). Default shows `Default (Ring)` or `Default (Flyout)`. The row's own arrow is hidden. Opening the list with a click on the box looks the same. The footer shows only "A Select" and "B Cancel". | |
| J18 | With the list open, press Up and Down past both ends. Press Left, Right, X, Y, LB and RB. Then press B. | Up/Down move the arrow and band together with no wrap. A highlighted row's text is white, but the current value stays gold, highlighted or not. The other keys do nothing, and neither the value nor the ring changes. B closes the list, keeps focus on the row and saves nothing. The list's arrow, band and outline go away, and the row's arrow comes back. Left/Right then change the value again. | |
| J19 | Choose a new value with A, then one by clicking its row. Choose the current value both ways. | A new value is saved, with **one** sound. The current value plays no sound and changes nothing. Each choice closes the list and keeps focus on the row. Other rings don't change. | |
| J20 | Click the value box to open the list, then click it again. Open the list at a middle value and click each arrow in turn. | The first click opens the list and focuses the row. The second only closes it. Each arrow closes the list and steps once, with one sound. | |
| J21 | Open the list at Default and click the back arrow. Open it at Flyout and click the next arrow. | Each disabled arrow only closes the list, with no step or sound. Focus stays on the row. (An invisible cover catches this click, which can only be tested in game.) | |
| J22 | With the list open, click in turn: another ring's tab, "Add ring", a slot it doesn't cover, and each panel button. Open it again each time. Include **Clear ring on an empty ring**. Afterwards, with the list closed, click Clear on that ring. Add a slice, click Clear again, click Cancel, then click Delete and cancel. | With the list open, each click **only** closes it. It doesn't select a ring, make one, open a picker or panel, or delete anything. Focus stays on the row. With the list closed, Clear does nothing on an empty ring. Once it has a slice, Clear and Delete work normally, and you can click their buttons. The outline and arrows never block a click. The row's arrow comes back each time the list closes. | |
| J23 | With the list open, click on empty editor space, in the gaps between slots, and outside the editor. Click and drag on the list, over the slots it covers. | Clicks on empty space or outside leave the list open. What you click outside still works normally. The list blocks clicks and drags to the slots under it. | |
| J24 | With the list open, try to drag a slice and a ring tab. Then, for each of an empty slot, a filled slot, a tab, "Add ring" and a gap between slots, reopen the list and try both: (1) drag an item or spell onto it and release; (2) pick one up with a click, then click there. Click a list row with it on the cursor too. After a click closes the list, drop an item on a slot as a **separate** action. | With the list open, no slice or tab can be dragged. Nothing is added, selected or made, and the item stays on the cursor. A list row does nothing. A click on a tab or slot can close the list, and a click in a gap leaves it open. The separate drop works normally. **If one release closes the list and also adds an item or selects a ring, it's a FAIL.** Say what you released and where. | |
| J25 | Press Down to focus the row. Start dragging a slice with the mouse. Press A while holding the button, then release over the same slot. Try again, releasing over another slot and outside the editor. After each one, click a slot as a separate action. | A cancels the drag and opens the list. The release doesn't change the slices or close the list. The separate click closes it. In rare cases, that can take one extra click; if so, write it down. | |
| J26 | `/reload`. Open the list and press Escape. Reopen the editor. Repeat with the editor's close button. Open the list, hide the UI with Alt-Z, then show it. Also try holding B or Y while the list opens or closes. | Escape closes the **whole editor**. The close button does too. The list is closed whenever the editor opens or the UI is shown again. No keys get stuck, and the action bars and Escape work normally afterwards. | |
| J27 | `/reload`. Open the list, then change its ring another way if you can: edit, rename or delete it with a `/sofa` command. Repeat for each. | The list closes without saving a value. If the ring is gone, nothing invisible blocks clicks where the panel buttons were. The editor's keys still work. **U** if you can't. | |
| J28 | `/reload`. Somewhere safe to fight, open the list with the **controller** and enter combat with a weak enemy. After combat, reopen the editor. `/reload` and repeat, opening the list with the **mouse**. | The editor and list close when combat starts, and no value is saved. Movement, camera, jump, abilities and action bars work during and after combat. Reopened, the list is closed and its keys work. No messages or errors. | |
| J29 | Look at the open list at your usual UI scale and another one. | It opens **above** the box, stays inside the window, and draws over the slots. Beside Blizzard's Settings list, its background, outline, arrow, gray band, text colors and spacing match. There are no radio buttons, and nothing is flat. The arrow overlaps the list's left edge, moves slightly and doesn't cover the text. The mouse-over look is a faint white band that doesn't move the arrow. Its text isn't clipped. **The box's value is still readable** where the list's background and outline overlap it. If you change the focus color in Blizzard's options, the list uses it the next time it opens. The outline stays solid whatever the focus opacity setting. | |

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
| K6 | If Options can be opened in combat, switch "Open rings as flyouts by default". Otherwise **U**. Open a ring. | Open rings and paging keep their current styles until combat ends. No error. | |
| K7 | End the fight. | Any open ring or flyout closes. Rings on Default now use the new style, and paging reflects it. | |
| K8 | In combat, change the setting and change it back before the fight ends. | Nothing closes and nothing changes afterwards. | |

Regression check. Do this **last**, because L1 changes every ring to Ring style.

| Step | Do | Expected | Result |
|---|---|---|---|
| L1 | Set every ring and the main option to Ring. Open each. | They look as in 0.8.4, with the same art, labels, ring name, aiming and tap-aim-tap, and no tooltip. Walking follows AC29, and closing follows AC27 and AC31: B also does its normal action, and other action bar presses close the ring. | |
| L2 | Open the Sofabound options page. | All other options work as before (checkboxes, "Edit rings", stick scrolling group). | |
| L3 | Walk the editor's other features: add, remove, move, swap, clear, rename, the pickers, the slot picker, drag and drop. | All work as before. | |
| L4 | Check tab cycling and the AH buy confirmation. | As before. | |
| L5 | Use Blizzard's flyouts, bar paging, trigger bars, Edit Mode and Escape after using flyouts in and out of combat (earlier). | All work. No blocked-action messages. | |
| L6 | Play for a minute with all flyouts closed. | No tooltip on screen and no Lua error. | |

---

## Results sheet

| Area | AC | Result (P/F/D/U) | Notes |
|---|---|---|---|
| Gate A: combat move (Part 1) | AC20 | P, not fully verified | User's report, 2026-11-30: "i believe these worked as expected too". No results for each step. A9, A13 and A18 weren't confirmed individually, so they count as U. |
| Tooltips by type (Part 2, G1-G11) | AC21 | Accepted by the user | Not fully verified; see the note below. |
| Mount use (G9) | AC21 | Accepted by the user | Not fully verified; see the note below. |
| Gate C: tooltips stay away (Part 3) | AC25, AC13 | Accepted by the user | Not fully verified; see the note below. |
| Walking while the camera stays still (Part 5) | AC29 | Accepted by the user | Not fully verified; see the note below. |
| Action bar safety (Part 0) | AC31 | P | User's decision, 2026-11-30: Z1 to Z5 tested "to the best of my abilities". No results for each step, and no skipped actions listed. Covers Part 0 only, not the rest of AC31. |
| Closing on another button (Part 5) | AC27, AC31 | Accepted by the user | Not fully verified; see the note below. |
| Gate B: checkbox (Part 4) | AC23, AC24 | Accepted by the user | Not fully verified; see the note below. |
| Position (D1-D8) | AC19 | Accepted by the user | Not fully verified; see the note below. |
| Several slots / keyboard bar (E1-E4) | AC22 | Accepted by the user | Not fully verified; see the note below. |
| Art (F1-F12) | AC21 | Accepted by the user | Not fully verified; see the note below. |
| Options and editor (I, J) | AC23 | Accepted by the user | Not fully verified; see the note below. |
| Paging (K) | AC24 | Accepted by the user | Not fully verified; see the note below. |
| Regression (L) | AC25 | Accepted by the user | Not fully verified; see the note below. |

**Release decision (user, 2026-11-30):** the user believes everything works as they expected in their
tests, accepts the remaining areas "for now", and is satisfied with this release. They'll report any
issue they find later. "Accepted by the user" isn't a P: which of those steps were run wasn't
reported, so any step without its own result counts as U.

Record every deferred or untested item by name (for example: "mount use: deferred, can't ride",
"narration: untested, none available").

## Results

### 2026-12-01: Style row in the ring editor
The user didn't report the version. The installed addon matched the repo at `0ab5181` (v0.9.0) when
this was recorded. Combat, `/reload` and error messages weren't reported.

| Step | Seen | Result |
|---|---|---|
| J5 | Left/Right change the value. The order, ends, focus and sound weren't reported. | U (partly reported) |
| J6 | A on the Style control doesn't open a list. The other keys weren't reported. | U (A matches the spec, but the user wants a change: F1) |
| J8 | Clicking the Style control doesn't open a list. The arrow clicks weren't reported. | U (no list matches the spec, but the user wants a change: F1) |

The user chose to add Sofabound's own pop-up list, approved how it works, and asked about reusing it
(2026-12-01). It's planned as F1 (shared control) and F2 (popup) in
`docs/tasks/023-ring-flyout-style/`. The J steps
now describe the popup (F2).

### 2026-12-01: F1 fixed, not yet confirmed in game
F1 moved the Style row's box and arrows into a shared control. The row should look and work exactly as it
did in v0.9.0. F2 then added the list, box clicks and the box's hover and press looks. The steps below haven't been tested since F1. If they passed
before, they need testing again. **F2 is on the same branch, so use the J steps as they are now.** Each step
only needs testing once, for both fixes.

| Step | What to retest | Result |
|---|---|---|
| J1 | Same position and look, and the text isn't clipped. Also check J2 (no ring selected). | U |
| J3, J4 | D-pad movement to and from the row, and its focus glow. | U |
| J5 | Left/Right change the value, stop at both ends, keep focus and play the sound. | U |
| J6 | A, X, B, Y, LB and RB, and the footer prompts. | U |
| J7 | Move mode and a mouse drag can't reach the row. | U |
| J8 | Clicks on the arrows, including disabled ones. Clicking the box now opens the list (F2, J20). | U |
| J9 | Arrow hover, press and drag-off looks. Also close the editor or open a picker while an arrow is held. | U |
| J10, J11 | Default's text follows the main setting, and each change is saved for that ring only. | U |
| J12 | A picker, the confirm panel and the rename box each hide the row. | U |
| J13 | The ring's style survives `/reload`. | U |
| J15 | The text fits in another language, if you can test one. | U |
| J16 | Escape and the action bars work, with no blocked-action messages or Lua errors. `/reload` before this step. | U |

### 2026-12-01: F2 fixed, not yet confirmed in game
F2 opens the Style row's list with A or a click on the box. Nothing has been tested in game since F2. Start
with the safety checks (J28, J26 and J16, with `/reload` before each one), then do the rest in order.

| Step | What to test | Result |
|---|---|---|
| J28, J26, J16 | **Safety, first:** entering combat with the list open, Escape and other ways to close, then the action bars. No errors or blocked-action messages. | U |
| J1 to J4 | The row's position and look, and D-pad movement to and from it. | U |
| J5 to J12 | The row with the list closed, including the box's new hover and press looks, and hiding under the pickers and panels. | U |
| J13 to J15 | The style survives `/reload` and ring edits, and the text fits. | U |
| J17 to J19 | Opening, moving the highlight, choosing and canceling. | U |
| J20 to J23 | Mouse clicks, including the covers over disabled arrows and Clear ring. | U |
| J24, J25 | Drag-and-drop with the list open. Also drop items and drag slices with it closed, because those scripts changed. Spec 018's A8 and D4 check those mouse releases, and neither has its own result. | U |
| J27 | Changing the ring another way while the list is open. | U |
| J29 | The list's look and position. | U |

**Not confirmed in game:** whether one mouse release sends both a click and a drop, in what order, and whether
both have the same `GetTime()`. The code handles either order **only if the times match**, as spec
018's guards assume. If the click comes first and the times differ, the drop could still add a slice to a ring
or select another ring. It's out of combat, and X can remove the slice. J24 checks this. Passing it doesn't
prove that the times match, because one release might send only one of them.

### 2026-12-01: in-game results for F1 and F2
Tested on the installed build, which matched `1e2d11d` (the version still says 0.9.0). The user wrote
"l26", recorded as J26. They reported J5 to J29 as passed as a group, with extra details only where
shown below. Nothing was reported about which optional parts could be tested, or where `/reload` was used.

| Step | Seen | Result |
|---|---|---|
| J28 | The whole editor disappears on entering combat, and all button functions kept working. | Pass |
| J26 | Escape, the close button and Alt-Z closed the whole editor. B closed only the list, without choosing a value. Y did nothing. | Pass |
| J16 | No issues. | Pass |
| J1 to J4 | "Mostly okay". The blue highlight across the Style row isn't aligned properly. The selection arrow doesn't match Blizzard's, and the list has no gold outline (compared with a screenshot of Blizzard's list). No other problem was reported. | Fail, look only (F3) |
| J5 to J15, J17 to J25, J27, J29 | Passed. Drag-and-drop caused no issues. | Pass |

F1 and F2 are confirmed, apart from the look above. J24 and J25 passing doesn't prove the click and drop
timing described above. The user chose to match Blizzard's Settings list fully, including removing the
radio buttons, and to replace the Style row's blue highlight with an arrow pointing at the value box,
hidden while the list is open (2026-12-01). It's planned as F3.

### 2026-12-01: F3 fixed, not yet confirmed in game
F3 changes only the look of the Style row and its list. Both now use Sofabound's own version of Blizzard's
arrow, and the list has the outline, gray band and text colors. How they work shouldn't have changed, but these
steps are **untested again**, even if they passed for F1 and F2. The J steps above have the new looks. Any
Lua error, "Interface action failed" or blocked-action message is a **FAIL**: stop and write it down.

**Safety checks first (J28, J26, J16).** `/reload` right before each one, between J28's controller and mouse
tries, and before retrying anything that showed a message. Do everything except J28 out of combat. Don't
`/reload` during a step to clear a message or a stuck arrow. Write down what happened first.

| Step | What to retest | Result |
|---|---|---|
| J28 | Combat closes the editor and list, opened with the controller and with the mouse. No arrow or outline stays on screen. Everything still works, and the arrow comes back when you reopen the editor and focus the row. | U |
| J26 | Escape, the close button and Alt-Z. No arrow or outline stays on screen. Once the UI is shown or the editor is reopened, the list is closed, and the arrow shows and moves only when the row has focus. | U |
| J16 | After `/reload`, the editor opens without errors (its first opening makes the new art). Then Escape and the action bars. | U |
| J1 | No blue highlight on the row, and nothing has moved. | U |
| J3, J4 | The row's arrow: look, position and movement. It clears the "Style" label and the back arrow, and goes away when focus leaves. The rest of the editor keeps its highlight. | U |
| J7 | The row never shows its arrow while you move a slice. | U |
| J8 | Arrow clicks with the list closed, with the row's arrow showing beside them. | U |
| J9 | Hover and press looks, with the row's arrow showing. | U |
| J10 | If you can change the main setting with the list open, the list updates or closes, and no arrow or outline stays behind. | U |
| J12 | Pickers, the confirm panel and the rename box hide the row's arrow. It comes back only if the row has focus again. | U |
| J17, J18 | The list's look, moving the highlight, and the row's arrow hiding and coming back. | U |
| J19 | Choosing a new value, and the current one, with A and by clicking its row. | U |
| J20, J21 | Clicks on the box, the arrows and the invisible covers over disabled arrows. | U |
| J22 | Clicks elsewhere in the editor, including the cover over Clear ring. | U |
| J23 | Clicks on the list, including where its arrow and outline overlap the edges, and outside it. | U |
| J24, J25 | Drag-and-drop with the list open, including near its edges. | U |
| J27 | Changing the ring another way closes the list, and no arrow or outline stays behind. | U |
| J29 | The list beside Blizzard's Settings list at two UI scales, including the outline, spacing and whether the box's value is readable. | U |

**Only the game can show:** the arrow's real size and color, whether it clears the "Style" label, how the
outline looks at its smaller scale, how smooth the movement is, and whether clicks get through the new art. The
unit tests don't cover these. If the arrow's size or fit is wrong, also report what
`/dump C_Texture.GetAtlasInfo("gamepad-largecursor-white")` prints.

### 2026-12-01: in-game results for F3
The installed build matched `576c564` when it was installed (the version still says 0.9.0). The user said
things looked good in their tests and **approved** F3, so it's confirmed. They saw the arrow, no
radio buttons and no blue highlight. They reported no problems and didn't give results for each step, so the steps in the
F3 table stay U, including the safety checks. J5 to J29 passed as a group before F3, at `1e2d11d`.
