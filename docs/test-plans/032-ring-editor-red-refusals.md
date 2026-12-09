# Test plan 032: Ring editor refusals as Blizzard's red error text

Spec: docs/specs/032-ring-editor-red-refusals.md
Tasks: docs/tasks/032-ring-editor-red-refusals.md
Branch: spec/032-ring-editor-red-refusals
Client: WoW Forever, Interface 16001. Release under test: 0.9.4 (in progress, joins specs 030 and 031; no version bump)

Automated checks: luacheck 0 warnings / 0 errors in 92 files, busted 5357 passing with 0 pending, every
`.lua` is in the TOC, TOC Interface 16001, TOC version 0.9.4 equals the newest CHANGELOG heading. The stubs
can't show where the client draws the red line, whether a repeat flashes, or taint. This run checks those.
R1 (`UIErrorsFrame:AddExternalErrorMessage` out of and in combat) already passed in game on 2026-12-08.

## How to use this plan

- Mark each step **P**, **F**, **D** (deferred, say why) or **U** (untested). Never mark P for something you
  did not see. D and U are not passes.
- Keep `/console scriptErrors 1` on. Watch for Lua errors, "Interface action failed" and blocked-action popups.
- "Interface action failed" shows only **once per load**, so **`/reload` before each step marked (reload)**.
  Not seeing it again proves nothing.
- Known open issue, not counted against this spec: opening Options > AddOns > Sofabound **in combat** already
  gives "Interface action failed because of an AddOn" (see CLAUDE.md). Note it if it appears; don't fail on it.
- The ring editor only works out of combat, so nearly every red line here is out of combat.
- If something fails, write down the step ID, the exact message, whether you did `/reload` since the install,
  and whether the text was red at the top of the screen, in chat, or both.

## Install

1. Delete the installed `Sofabound/` folder (and any older copy under a former folder name) from
   `/Applications/World of Warcraft/_forever_/Interface/AddOns/`, then copy the repo's `Sofabound/` folder in.
   Do not copy over it.
2. Make sure no `SofaboundProbe` folder is left in AddOns. Log in and `/reload`.
3. The AddOns list shows Sofabound 0.9.4.

## Setup

- Controller, Gamepad UI on (mouse drag steps also work with it on). Open the editor with `/sofa rings`.
- A **full ring** (8 slices). Make one if you don't have one.
- A second ring with free slots, holding one item you can drag again (a potion from your bags, say).
- Something a ring can't hold to drag: since 032 F1 that includes any bag item with **no use** (a white item
  with no use, a sword with no on-use ability, Linen Cloth, a quest key), as well as non-items (a macro from
  `/macro`, money). Also an **on-use** item (potion, food, bandage) that the second ring doesn't hold yet.
- A training dummy or low-level mob for combat steps.
- Keep the chat window visible so you can see that nothing new appears there.

## A. Riskiest first: red lines in the editor (AC10, AC1)

- **A1** (AC10, AC3, reload) Out of combat, pick an item up from your bags (left-click it so it's on the
  cursor) and click the **full ring's tab** in the editor. Expected: a **red** "... is full (8 slices). Remove
  one first." at the top of the screen, **nothing new in chat**, the item **still on your cursor**, no Lua
  error, no "Interface action failed", no blocked-action popup.
- **A2** (AC10, AC1) Drop onto the full ring's tab **again at once** (within a second or two). Expected: the
  same red line **flashes**: one line, not two stacked.
- **A3** (AC10, AC3) Put the cursor item back. Pick up an item the second ring **already holds** and drop it
  on that ring's tab. Expected: red "... is already in <ring>." at the top, nothing new in chat, cursor keeps
  the item.
- **A4** (AC10, AC3; reworded by F1) Pick up a bag item with **no use** (a white item with no use, a sword
  with no on-use ability) and drop it on the second ring's tab and on its slot area. **Then do the same with a
  key from the keyring** (e.g. the Krol'dok Compound Key; F2). Expected
  each time: red "Rings can't hold that.", nothing in chat, the cursor keeps the item, the ring doesn't change.
- **A5** (AC10) Drop an item the ring **can** hold onto the second ring (with free slots). Expected: the slice
  appears, **nothing red**, and **nothing new in chat**. (No editor path prints "Added ..." in chat; this is by
  design, so the absence is the pass.)
- **A6** (AC4) Drag a slice out of the editor window onto the world. Expected: the slice is removed, "Removed
  ... from ..." appears in **chat**, nothing red.

## B. Other editor refusals and what stays in chat (AC4, AC5, AC6)

Most of these refusals can't be reached in game (the unit tests cover them). Do the ones you can.

- **B1** (AC6) Open the editor, then enter combat. Expected: the editor closes (as before) and nothing red
  shows. (Place on action bar in combat can't be reached; unit tests cover it.)
- **B2** (AC6) Place on action bar normally, out of combat. Expected: it works as before, nothing red. If the
  slot already holds this ring, the line "already on that slot" appears in **chat** by design (spec 016 AC7),
  not red.
- **B3** (AC4) Use Clear on a ring and Delete on a ring you can spare. Expected: success lines ("Deleted ...")
  in **chat**, nothing red.
- **B4** (AC5) Change a ring's style in the editor. Expected: works as before, nothing red.
- **B5** (AC6, optional) Drag a ring tab to the action bar when your character macros are full (if you can
  arrange it). Expected: the refusal is red at the top; a note about an old account macro, if any, follows in
  chat. Mark U if impractical.

## C. Slash commands and the Options button (AC7, AC11)

- **C1** (AC11, reload) Attack the dummy so you are in combat. Type `/sofa rings`. Expected: "Can't change rings
  in combat." in **chat**, nothing red.
- **C2** (AC11, reload) In combat, open Options > AddOns > Sofabound and click **Edit rings**. Expected: "Can't
  change rings in combat." in **red** at the top, drawn **above the Options window** (not hidden behind it),
  nothing new in chat. The known failed-action message from opening Options in combat may also appear: note it,
  don't fail on it.
- **C3** (AC7) Out of combat, in Options change a setting but don't Apply, then click **Edit rings**. Expected:
  red "Apply or cancel your Options changes first." above the Options window, nothing in chat, Options stays open.
- **C4** (AC7) Turn rings **off** in Options and Apply. Click **Edit rings**. Expected: red "Controller item rings
  are turned off. Turn them on in /sofa settings." drawn above the Options window, the **window stays open**
  (it used to close), nothing in chat. Then turn rings on again in the same window.
- **C5** (AC7) With rings off, type `/sofa rings`. Expected: the same text in **chat**, nothing red. Turn rings on
  afterwards.
- **C6** (AC7) With rings on, out of combat, no unapplied changes, click **Edit rings**. Expected: Options closes
  and the editor opens as before.

## D. Regression (AC9)

- **D1** (AC9) `/sofa ring add <name>` to the full ring. Expected: the refusal prints in **chat**, nothing red.
- **D3** (F1) `/sofa ring <second ring> add 2589` (Linen Cloth), then `add` with a no-use bag item's **name**,
  then `add` with that item's link (Shift-click it into the command). Expected each time: one chat line
  "Rings can't hold <item name>.", nothing red, the ring doesn't change.
- **D4** (F1) `/sofa ring <second ring> add` an on-use item **by name** from your bags. Expected: "Added <name> to
  <ring> (slice N)." in chat, and the slice appears. (Remove it afterwards if you like.)
- **D5** (F1, cold start) Quit the game fully, launch it, log in, and don't hover any items. Type
  `/sofa ring <second ring> add 3387` (Limited Invulnerability Potion: an on-use item ID you haven't seen on
  this computer; probe P1 already loaded 13446 and 8529, so they may be cached now). Expected: within a few
  seconds, **exactly one** line "Added Limited Invulnerability Potion to <ring> (slice N)." and the slice appears; no second line afterwards. Note roughly how
  long it took. Optionally, in the same session, `add` the ID of a **no-use** item you've never seen (for
  example `2592`, Wool Cloth, if it's new to you). Expected: one line "Rings can't hold <name>.". Fail: no line
  at all after 15 seconds, or two lines. (If an item never loads, after about 10 seconds it's added as
  "Added item:<id> ...", the old behaviour; note it if you see that.)
- **D7** (F2) `/sofa ring <second ring> add` with the keyring key's **link** (Shift-click it into the command).
  Expected: one chat line "Rings can't hold <key name>.", nothing red, the ring doesn't change. Then open the
  editor's Add picker, Items tab: no key is listed, and on-use items (potions) still are.
- **D6** (F1) Existing slices: a ring that already held a no-use item before this fix still shows it after
  `/reload`, and `/sofa ring list` lists it.
- **D2** Abilities still cast and Escape closes windows normally after the red lines. No Lua errors, no
  "Interface action failed" (except the known combat Options one), no blocked-action popup during the session.

## E. Docs (AC12)

- **E1** README "New in 0.9.4" has the "Ring editor messages" line and CHANGELOG 0.9.4 has the matching line.
  (Checked by QA at 2026-12-09; nothing to do in game.)

## Results


### 2026-12-09, branch spec/032-ring-editor-red-refusals at 4f6c800 (0.9.4 in progress)

| Step | Result | Notes |
|---|---|---|
| A1 | Pass | |
| A2 | Pass | |
| A3 | Pass | |
| A4 | **Fail** (F1) | The editor accepted items that have no use: a sword with no on-use ability, a white (common) item with no use, and a quest key. No "Rings can't hold that." refusal was reported. |
| A5 | Pass | |
| A6 | Pass | |
| B1 | Pass | |
| B2 | Pass | |
| B3 | Pass | |
| B4 | Pass | |
| B5 | Untested | Not enough macros to fill the character macro slots. |
| C1 | Pass | |
| C2 | Pass | |
| C3 | Untested | The tester couldn't find an Options setting that waits for Apply (every one they tried applied before leaving the window). |
| C4 | Pass | |
| C5 | Pass | |
| C6 | Pass | |
| D1 | Pass | |
| D2 | Pass | |
| E1 | Pass | |

### Retest after F1 (fixed 2026-12-09, not yet confirmed in game)

F1 changed which items rings accept (spec 018 Behavior 1.6). These steps are **untested again**: A4 (reworded),
A5 (an on-use drop is still accepted, nothing in chat), A1 and A3 (drop refusals still win, cursor kept), D1, and
the new D3, D4, D5, D6. `/reload` is fine between steps, except D5 needs a full cold start.

### 2026-12-09, retest after F1, branch spec/032-ring-editor-red-refusals at 31f157a (0.9.4 in progress)

| Step | Result | Notes |
|---|---|---|
| A1 | Pass | |
| A3 | Pass | |
| A4 | **Partial** (F2) | Refused as expected for a sword with no on-use ability and a gorilla fang. A quest key (Krol'dok Compound Key) **was accepted** when dropped on the editor. Its tooltip shows no "Use:" line. It is kept in the keyring, not only the bags. |
| A5 | Pass | |
| D1 | Pass | |
| D2 | Pass | |
| D3 | Pass | |
| D4 | Pass | |
| D5 | Pass | Time to load not reported. |
| D6 | Pass | |

Not retested this round (still untested): A2, B5, C3. A6, B1-B4, C1, C2, C4-C6, E1 passed on 4f6c800 and
weren't affected by F1.

### Retest after F2 (fixed 2026-12-09, not yet confirmed in game)

F2 added keys (item class Key) to the items rings refuse. These steps are **untested again**: A4 (now with the
keyring key as well), A5 (an on-use drop is still accepted, nothing in chat), D3, D4 and the new D7. `/reload` is
fine between steps.

### 2026-12-09, retest after F2, branch spec/032-ring-editor-red-refusals at faa6bb6 (0.9.4 in progress)

| Step | Result | Notes |
|---|---|---|
| A4 | Pass | |
| A5 | Pass | |
| D3 | Pass | |
| D4 | Pass | |
| D7 | Pass | |

F1 and F2 confirmed in game. Still untested: A2, B5, C3.
