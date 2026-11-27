# Test plan 011: Ring editor window and multiple rings

Spec: docs/specs/011-ring-editor.md
Tasks: docs/tasks/011-ring-editor.md
Branch: spec/011-ring-editor
Client: WoW Forever, Interface 16001. Release under test: v0.7.0

Automated checks already passed: luacheck 0 warnings / 0 errors (39 files); busted 1316
passing / 0 failures / 0 pending (after the Place fix) with the Blizzard export; TOC `## Version: 0.7.0` equals the
newest CHANGELOG heading `## 0.7.0`. This plan covers only what the client can show.

## Results (in game, 2026-11-27): PASS

Run by the user on v0.7.0 after the Place fix (`[011 T10] Place puts the ring macro on the cursor`).
The first run of section C found taint from `BindMacro`; that build was replaced, and the rerun is
recorded here.

| Area | Result |
|---|---|
| AC15 taint (section C) | Pass. No "blocked", "Interface action failed" or Lua errors after Place and Escape. |
| Combat (AC1, AC2) | Pass. The editor closes when combat starts and can't be opened in combat. |
| Create rings, 8-ring cap (AC5) | Pass. A 9th ring can't be added. |
| Add, remove and move items and spells (AC8–AC11) | Pass. Switching between the Items and Spells tabs works. |
| Place on action bar (AC14) | Pass via the cursor. Awkward with a controller; a Couchcraft slot picker is planned as its own spec. |
| LB/RB paging (AC18) | Pass. |
| Rename in the editor and via `/cc ring` (AC13) | Pass. The macro is updated. |

Not reported: the v0.6.x upgrade (B), delete emptying bar slots (G1–G3), the hidden 9th ring,
the rename refusal for a taken macro name, Escape in a focused rename box, and Edit rings from
Options (D2–D4).

Signal for taint or errors (taint.log isn't written on Forever): **no Lua error popups, no
"Interface action failed", no ADDON_ACTION_BLOCKED message**. Do not look for taint.log.

Tags: **[E]** essential, **[N]** nice-to-have. Steps marked **RECORD** need an exact answer
written down; they settle the "Unverified" lines in the task Records.

What you need:
- A controller connected and in gamepad mode, plus the keyboard for slash commands and rename.
- A character that already has ring 1 with a macro on an action bar from v0.6.x (see section B).
  Keep a copy of its SavedVariables file before installing if you want a way back.
- Bag items with different icons (potions, food) and a few spells.
- A training dummy or weak mob for combat.

## A. Install and setup

| # | Pri | Do | Expected | AC |
|---|---|---|---|---|
| A1 | E | Exit WoW. In `/Applications/World of Warcraft/_forever_/Interface/AddOns/` **delete** the `Couchcraft` folder, then copy the repo's `Couchcraft/` folder in (only that folder). | `AddOns/Couchcraft/` has the `.toc` and 19 `.lua` files, including `RingEditor.lua`, `RingEditorState.lua`, `RingPicker.lua`. | AC22 |
| A2 | E | Log in on the **v0.6.x character** (ring 1 with its bar macro). | Login line shows v0.7.0. Addon enabled, not "Out of date". No Lua popup. | AC22 |
| A3 | E | `/console scriptErrors 1`, then `/reload`. | No Lua popup in any later step. | all |

## B. Upgrade from v0.6.x (before touching anything)

| # | Pri | Do | Expected | AC |
|---|---|---|---|---|
| B1 | E | `/cc ring list`. | Ring `1` is listed with its old slice count and entries intact. | AC4 |
| B2 | E | Tap the existing ring 1 action bar macro (do not open the editor first). Use a slice. | Ring opens, the slice is used as before. Macro on the bar still works. | AC4 |
| B3 | N | If you had extra saved rings (more than ring 1) in saved data, `/cc ring list`. | They are now listed, in saved order, at most 8 shown. | AC4 |
| B4 | N | **RECORD** On a fresh character (or after clearing `CouchcraftCharDB` for a test character), `/cc ring list`, `/cc rings`. | No rings by default; the editor shows only "Add ring" and the hint "Add a ring to get started.". | AC3 |

## C. AC15 taint check (do this first in a session, exactly as written)

Revised after the first in-game run: Place no longer opens Blizzard's action bar binding mode
(that tainted it; Escape afterwards was blocked). Place now puts the macro on the cursor.
Do not `/reload` between C1 and C6.

| # | Pri | Do | Expected | AC |
|---|---|---|---|---|
| C1 | E | `/reload`. | Clean reload. | AC15 |
| C2 | E | `/cc rings`, select a ring with at least one slice (create one and add an item if needed), focus its tab, press **Y** (or the Place on action bar button). | The macro is on the cursor, chat says "Place the macro on an action bar slot.", the editor stays open. | AC14, AC15 |
| C3 | E | Drop the macro on an action bar slot (mouse). Then close the editor with **Escape**. | Macro lands on that slot. Escape closes the editor. **No** "Couchcraft has been blocked from an action only available to the Blizzard UI", no "Interface action failed", no Lua error. | AC14, AC15 |
| C4 | E | **No second /reload.** Out of combat, open: bags, the spellbook, the macro window, Blizzard's gamepad radial menu, an action flyout, and loot something. Press Escape after each. | All open, work and close with no error or blocked message. | AC15 |
| C5 | E | Enter combat (dummy). Use bags, loot, the gamepad radial menu, an action flyout, and action bar slots (including the placed ring macro). | Everything works in combat. No "Interface action failed", no ADDON_ACTION_BLOCKED, no Lua error. | AC15 |
| C6 | E | Leave combat. Open Blizzard's own action bar edit mode with the controller, move or place an unrelated spell, then leave it with B/Escape. | Works, no errors. | AC15 |
| C7 | E | **RECORD**: anything blocked or errored in C2-C6, and which step. | "taint seen: yes/no". | AC15 |

## D. Opening and closing the editor

| # | Pri | Do | Expected | AC |
|---|---|---|---|---|
| D1 | E | `/cc rings`, then close, then `/cc ring` with no args. | Editor opens each time, centered. `/cc ring help` still prints the subcommands. | AC1 |
| D2 | E | Open the game Options, then Couchcraft page, press **Edit rings**. | Settings panel closes, then the editor opens. No Lua error. | AC1 |
| D3 | E | After D2: open Options again, change a setting, open Key Bindings and gamepad settings, change and apply something, close. `/reload` and verify the changes persisted. | Settings and bindings save normally; no errors, no "Interface action failed". | AC1, AC15 |
| D4 | E | In Options, change a Couchcraft or other setting but **do not press Apply**, then press Edit rings. | Message telling you to apply or cancel first ("Apply or cancel"); editor does not open; Settings panel stays. After Apply, Edit rings works. | AC1 |
| D5 | E | Enter combat, then `/cc rings` and `/cc ring`. | "Can't change rings in combat." and nothing opens. Edit rings button in Options in combat (if reachable) does the same. | AC1 |
| D6 | E | Open the editor, then enter combat. | Editor closes at once. Afterwards D-pad, A, B, X, Y, LB, RB behave normally (not eaten). | AC2 |
| D7 | E | Open the editor focused on tabs, press **B**. | Editor closes; keys back to normal. | AC2 |
| D8 | E | Open the editor, press **Escape** (keyboard). | Editor closes; keys back to normal. | AC2 |
| D9 | E | Open the editor. In Options turn "rings" off (Apply). | Editor closes; `/cc rings` now says why it can't open. Turn the setting back on. | AC2 |
| D10 | N | Open the editor, then zone or use a loading screen (hearthstone/instance portal). | Editor closed after loading. | edge |
| D11 | N | `/cc rings` with rings setting off. | Message says the setting is off, no window. | AC1 |

## E. Tabs, slots, layout and fonts

| # | Pri | Do | Expected | AC |
|---|---|---|---|---|
| E1 | E | `/cc ring new` three times (or Add ring tab). | IDs 1, 2, 3 (lowest free number), each appended, new tab selected. A 9th (after 8) prints "You already have 8 rings.". | AC5 |
| E2 | E | Look at the left column. | One tab per ring labelled `Ring <ID>` with slot-1 icon (empty ring: spec 009 default icon). "Add ring" tab below the last tab. | AC6 |
| E3 | E | Look at the right panel. | 8 slots with numbers 1-8 visible, slot 1 top, clockwise. Filled slots show icon and name; empty slots show a plus. Buttons: Clear ring, Delete ring, Rename, Place on action bar. | AC7 |
| E4 | E | **RECORD** Fonts and layout: text readable, no clipped or overlapping text, no missing-font errors (fonts: GameFontNormalLarge, GameFontHighlightSmall, GameFontNormalSmall, GameFontHighlight). Note the window size and anything cramped, including the confirm panel and long delete text wrapping. | Written note. | AC7, AC16 |
| E5 | E | D-pad up/down on tabs; right to slots; left from the left edge back to tabs; A on a tab. | Focus highlight is clear; A selects the tab; focus moves as in the spec map. | AC6 |
| E6 | E | With tabs focused press **LB/RB**. | Previous/next ring; no wrap at either end. | AC6 |
| E7 | E | Mouse-click tabs, slots and buttons. | Same result as A on them. | AC6 |

## F. Picker and slice editing

| # | Pri | Do | Expected | AC |
|---|---|---|---|---|
| F1 | E | Focus an empty slot, press A. | Picker opens with Items (usable bag items, icon, name, count) and Spells (known, non-passive). LB/RB or X switches lists as the footer says. | AC8 |
| F2 | E | Pick an item. | Added into the first empty slot, picker closes, editor focuses where it landed. Tab icon updates. `/cc ring list` shows it. | AC8, AC9 |
| F3 | E | Open the picker again. | The item already in the ring is shown disabled and can't be chosen. | AC8 |
| F4 | E | Add a spell. Open the ring macro on the action bar (after Place) and check the macro icon. | Icon follows spec 009 rules; ring entries usable. | AC9 |
| F5 | E | Fill the ring to 8. Try A on a slot. | No empty slot, picker can't open. | AC8 |
| F6 | N | **RECORD** Right after login (before bags are cached), open the picker. Are item names/usable items missing at first and do they fill in? | No Lua error; rows fill in. | AC8 |
| F7 | N | With the picker open, pick up or move a bag item. | List refreshes; focused row stays if it still exists. | AC8 |
| F8 | E | Press A on a filled slot (pick up), D-pad to another filled slot, A. | The two swap. | AC10 |
| F9 | E | Pick up a slice, A on an empty slot. | It moves to the end; slots stay packed. | AC10 |
| F10 | E | Pick up a slice, press B. | Cancelled, no change. Enter combat or close mid-move: nothing half-saved. | AC10 |
| F11 | E | `/cc ring 1 move 1 3`. | Slice moves to 3, others shift. | AC10 |
| F12 | E | **X** on a filled slot. | Slice removed, later slices shift down. | AC11 |
| F13 | E | Press Clear ring, then B at the confirm; then again with A. | B cancels, A empties the ring after confirm. Footer shows A confirm / B cancel. | AC11 |

## G. Delete, rename and macros

| # | Pri | Do | Expected | AC |
|---|---|---|---|---|
| G1 | E | Create a macro for ring 2 (`/cc ring 2 macro`), drop it on an action bar slot. Delete ring 2 (button, confirm). | Confirm names the ring and says the macro will be deleted. After confirm: ring and tab gone, `/macro` no longer has `CC Ring 2`, the **bar slot is empty**. A same-named account macro (make one first) is untouched. | AC12 |
| G2 | E | **RECORD** Did `DeleteMacro` empty the bar slot as expected, and was there any error? | Written note. | AC12 |
| G3 | E | `/cc ring <ID> delete` on another ring with a macro. | Prints what it deleted; macro gone. | AC12 |
| G4 | E | Put ring 1's macro on a bar. Rename with the Rename button: type `Food`, Enter. | Tab says `Ring Food`; macro renamed to `CC Ring Food` with a new body; **the bar slot still holds it** and tapping it opens `Ring Food` and works. | AC13 |
| G5 | E | `/cc ring Food rename food` (case-only change), then back. | Works; macro renamed; case matching is not a blocker. **RECORD** if refused. | AC13 |
| G6 | E | **RECORD** `GetMacroIndexByName` case sensitivity: make a hand-made macro `cc ring Zed`, then try to rename a ring to `Zed`. | Record whether it counts as taken (lowercase vs `CC Ring Zed`) and whether any error appears. | AC13 |
| G7 | E | Make a hand-made **character** macro named `CC Ring Food` in `/macro`. Rename ring 1 to `Food` (button, then `/cc ring 1 rename Food`). | Message that the macro name is taken; ring stays `Ring 1`; its macro still on the bar and working; both macros unchanged. | AC13 |
| G8 | E | Same with an **account-wide** macro `CC Ring Food`. | Does not block the rename. | AC13 |
| G9 | E | Rename to an invalid ID (`bad name`, 9+ chars, `delete`, a duplicate of another ring, different case). | Each refused with a message; nothing changes. | AC13 |
| G10 | E | Rename ring 1 to `Food`, then create new rings until `1` is free again (`/cc ring new`). Tap the old `Ring 1` macro (if still on a bar) and the new ring 1 macro. | No error; the old ID's idle frame does nothing; a new ring 1 works. **RECORD** old frames doing nothing after delete/rename. | AC13 |
| G11 | N | Rename box with keyboard focus: press **Escape**. | Only the box closes (the editor stays open). A second Escape closes the editor. | AC2 |
| G12 | N | **RECORD** With the rename box focused, do PAD1/PAD2 reach the editor? Does an on-screen keyboard appear in controller mode? | Written note. | AC13 |
| G13 | N | If you have more than 8 saved rings in saved data, delete one of the shown ones. | The first hidden ring appears at once without reload. | AC4 |

## H. Place on action bar

| # | Pri | Do | Expected | AC |
|---|---|---|---|---|
| H1 | E | Press **Y** on a ring tab, then on a slot. | Creates or updates the macro (spec 009), puts it on the cursor with "Place the macro on an action bar slot.", editor stays open. "Slots full" message if character macros are full, nothing else changes. | AC14 |
| H2 | E | Press **A** on the Place on action bar button. | Same as H1. | AC14 |
| H3 | E | Press Y twice on the same ring. | The same macro is reused (no second macro in `/macro`). | AC14 |
| H4 | E | After a Place, check that D-pad, A, B, LB/RB still drive the editor. | Editor still has its keys. | AC2 |
| H5 | E | Open the editor from the Settings panel (D2), then Place. | No error; settings and bindings still save. | AC15 |
| H6 | N | Switch to keyboard and mouse style and press the Place button. | Same as H1. | AC14 |

## I. Priority bindings

| # | Pri | Do | Expected | AC |
|---|---|---|---|---|
| I1 | E | With the editor open, press D-pad, A, B, X, Y, LB, RB repeatedly. | Only the editor reacts. Blizzard's own gamepad navigation (cursor, menus, spec 004 tab indicators, TabSwitch) does not respond. | AC2, AC6 |
| I2 | E | Click a button with the mouse so focus changes, open the picker and close it, open a confirm and cancel it. Then press the controller keys again. | Editor re-takes its keys each time. | AC2 |
| I3 | E | Close the editor by B, Escape and via combat. Then use gamepad normally (bumpers on a Blizzard tabbed window, B closes a Blizzard window). | Keys back to normal each time. | AC2, AC19 |
| I4 | E | **RECORD** Press and release B in the editor to close it: does Blizzard see a stray B (a Blizzard window closes underneath)? | Expected: no stray close. | AC2 |
| I5 | E | Open the ring macro, release stick, etc. normal ring use after closing the editor. | Ring behaves like v0.6.x. | AC19 |

## J. Ring paging (including combat)

Use at least 3 rings: A (filled), B (empty), C (filled), each with a macro on a bar (`/cc ring <ID> macro`).

| # | Pri | Do | Expected | AC |
|---|---|---|---|---|
| J1 | E | Tap ring A's macro (opens ring), press **RB**. | Ring C shows (empty ring B skipped); the center/title shows `Ring C`. | AC18 |
| J2 | E | Press **RB** at the last ring, **LB** at the first. | Nothing happens (no wrap). | AC18 |
| J3 | E | Page with LB, then use the **second tap** of ring A's macro. | The slice used is from the ring currently shown. | AC18 |
| J4 | E | Tap the macro of the ring you paged **to**. | The session closes and that ring opens fresh. | AC18 |
| J5 | E | Tap another ring's macro with one open. | Open ring closes and the tapped one opens. | AC18 |
| J6 | E | Repeat J1-J3 **in combat** (dummy). | Paging works, no "Interface action failed", no ADDON_ACTION_BLOCKED; the camera does **not** move or spin across a flip. | AC18 |
| J7 | E | Close the ring each way: use a slice, B, tap the center, leave the ring with auto-close (zone/combat end). Then press LB/RB. | LB/RB (and B) are back to normal each time, on a Blizzard tabbed window (e.g. the AH) too. | AC19 |
| J8 | E | **RECORD** With the ring open, do LB/RB beat Blizzard's gamepad bumpers, TabSwitch and the spec 004 tab indicators? | Ring wins while open. | AC18 |
| J9 | N | Tap an **empty** ring's macro out of combat. | The editor opens on that ring's tab. In combat it prints "Ring X is empty. Add items with /cc rings." | AC17 |

## K. Footer and slash commands

| # | Pri | Do | Expected | AC |
|---|---|---|---|---|
| K1 | E | Look at the footer on tabs, on a filled slot, on an empty slot, while moving, in the picker and at a confirm. | Prompts match the focus/mode; prompts that can't act now are drawn disabled, not removed. | AC16 |
| K2 | E | Switch to keyboard and mouse style. | No footer. | AC16 |
| K3 | E | `/cc ring Nope list` or `/cc ring Nope add ...`. | "No ring named Nope. /cc ring list shows your rings." | AC20 |
| K4 | E | `/cc ring list`. | Lists all rings with slice counts. With no rings: "You have no rings. Create one with /cc ring new or /cc rings." | AC20 |
| K5 | N | In combat: `/cc ring new`, `/cc ring 1 add`, `/cc ring 1 delete`. | All refused in combat. | AC1 |
