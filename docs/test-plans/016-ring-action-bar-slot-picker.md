# Test plan 016: Place a ring on the gamepad action bar with a slot picker

Spec: docs/specs/016-ring-action-bar-slot-picker.md
Tasks: docs/tasks/016-ring-action-bar-slot-picker.md
Branch: spec/016-ring-action-bar-slot-picker
Client: WoW Forever, Interface 16001. Release under test: v0.7.5

Automated checks already passed: luacheck 0 warnings / 0 errors (45 files); busted 1789
successes / 0 failures / 0 errors / 0 pending with the Blizzard export; TOC `## Version: 0.7.5`
equals the newest CHANGELOG heading `## 0.7.5`; every `.lua` file is in the TOC; Interface 16001;
SavedVariables unchanged. Unit tests cover the storage-slot math (3 pages x 28 IDs), the placeable
rule and locked slots, D-pad navigation, wording with and without Blizzard globals, the place and
remove call sequences (never on locked slots, never in combat), every picker draw state, atlas
names against the export, no-atlas fallbacks, the editor flow (open, place, replace confirm,
remove, mouse, refresh events, combat close) and static checks (no `GamepadActionBarEditFrame` /
`GamepadActionBarBindingUtil` anywhere, `GamepadMode` only in TabSwitch.lua, `PlaceAction` /
`PickupAction` only in RingBarActions.lua). This plan covers only what the client can show: whether
`PlaceAction` / `PickupAction` work from addon code without taint, the real API answers, Blizzard
strings, atlases and the look.

Decisions in force: `/cc ring macro` still puts the macro on the cursor (spec 009, unchanged); the
ring editor never does. AC11 exempts TabSwitch.lua's read-only `GamepadMode` check.

## Setup

Install per CLAUDE.md "Installing" (delete the installed `Couchcraft/`, copy the repo's in), then
`/reload`. `/cc` shows v0.7.5. Keep `/console scriptErrors 1` on. You need:
- a controller connected, in gamepad mode, plus the keyboard for slash commands;
- at least two rings (ring `1` and a second), each with a few slices;
- on Blizzard's gamepad bar: a spell on one slot (for the replace step), and an empty LT D-pad slot
  on page 2;
- a training dummy or weak mob for combat;
- Blizzard's gamepad action bar edit mode (for the look and locked-slot comparison).

Signal for taint or errors (taint.log isn't written on Forever): **no Lua error popups, no
"Interface action failed", no ADDON_ACTION_BLOCKED, no "blocked from an action only available to
the Blizzard UI"**. Do not look for taint.log. Any of these in any step is a FAIL: note the step.

Tags: **[E]** essential, **[N]** nice-to-have. **RECORD** steps need an exact answer written down;
they settle the "Unverified" lines in the task Records.

## A. Client facts to record first (open questions, unverified lines)

| # | Pri | Do | Expected | AC |
|---|---|---|---|---|
| A1 | E | `/dump select(4, GetBuildInfo())` | 16001. | AC14 |
| A2 | E | **RECORD** `/dump C_GamepadUI.GetFirstGamepadActionStorageSlotIndex()` and `/dump C_GamepadUI.IsValidGamepadActionStorageSlotIndex(1)`. | Both exist; a number, then true or false. Write down the first index. | AC4 |
| A3 | N | **RECORD** `/dump PlaceAction`, `/dump PickupAction`, `/dump C_ActionBar.GetActionText`, `/dump C_ActionBar.GetActionTexture`. | Each is a function (nil means a fallback path is used; note which). | AC6 |
| A4 | E | **RECORD** `/dump GAMEPAD_ACTION_BAR_TOP_DISPLAY_NAME, GAMEPAD_ACTION_BAR_LEFT_DISPLAY_NAME, GAMEPAD_ACTION_BAR_RIGHT_DISPLAY_NAME, GAMEPAD_ACTION_BAR_BOTTOM_DISPLAY_NAME` | Four strings, or nil for any that don't exist (fallbacks Top, LT, RT, LT+RT then show in the info line). Write them down. | AC16 |
| A5 | E | **RECORD** `/dump GAMEPAD_BIND_FAILURE_GENERIC_FAIL, GAMEPAD_BIND_FAILURE_INVALID_STANDARD_SLOT, BINDING_NAME_JUMP, UNKNOWN, ERR_NOT_IN_COMBAT` | Strings or nil; write down the wording. | AC16 |
| A6 | E | **RECORD** `/dump C_Texture.GetAtlasInfo("gamepad-actionbar-numericalpage-2-normal")`, then the same with `-3-normal`, `-2-selected`, `-3-selected`. | A table each (nil means the page 2 or 3 tab falls back to a plain tab with the number as text; note which). | AC15, AC17 |
| A7 | N | `/dump C_Texture.GetAtlasInfo("gamepad-actionbar-circleslot-permabound")`, then `gamepad-actionbar-focus-bg-section`, `gamepad-actionbar-fx-circglw`, `crosshair_inspect_32`, `128-redbutton-exit`, `gamepad-ability-icon-jump`. | Tables, or note which are nil. | AC15 |

## B. Opening the picker (AC1, AC2, AC10)

| # | Pri | Do | Expected | AC |
|---|---|---|---|---|
| B1 | E | Out of combat `/cc rings`. Focus a ring tab and press Y. | The ring's macro `CC Ring <ID>` is made or updated (check `/macro`, character tab). The slot picker opens inside the editor, titled `Place Ring <ID>`. Nothing is on the mouse cursor. | AC1 |
| B2 | E | Look at the picker: tabs and rows. | Page tabs 1 2 3, page 1 selected. Four rows: top row with no glyph, then LT, RT, LT+RT glyphs (larger, vertically centred, not overlapping the D-pad diamond), each with a D-pad diamond and a face-button diamond of 4 slots. No text label in the rows; Blizzard's bar name (A4) or the fallback shows in the info line when a slot is focused. | AC2 |
| B3 | E | Close the picker (B). Focus a slot in the ring grid and press Y; then focus the **Place on action bar** button and press A. | Both open the picker for the selected ring. | AC1 |
| B4 | E | Press B in the picker. | Picker closes. Focus returns to where Y was pressed (tab, slot or button). The editor stays open. | AC5 |
| B5 | E | Use mouse and keyboard: click **Place on action bar**. | Picker opens; nothing on the cursor. | AC1 |
| B6 | E | Place Ring 1 on a page 2 slot (section D), then close and reopen the picker for Ring 1. | It opens on page 2 (first page holding this ring's macro), focus on that slot. For a ring not on the bar it opens on page 1. | AC10 |
| B7 | E | Press Y on a ring in combat: not possible (editor closed in combat). Out of combat, fill all character macro slots first if you can (nice-to-have). | In combat the editor won't open. With macros full, spec 009's "slots full" message prints and the picker does not open. | AC1 |
| B8 | E | `/cc ring macro` (chat command). | Still puts the macro on the mouse cursor, as spec 009. Drop it somewhere harmless or press Escape. | AC1 |
| B9 | N | Switch Couchcraft to mouse/keyboard style (settings), open the picker. | Picker works; no footer; no controller focus art; the info line still shows. | AC2, AC3 |
| B10 | N | Reload (`/reload`) with the picker open. | After reload the picker is closed. | AC9 |

## C. Locked slots and layout (AC2a, AC3, AC17)

| # | Pri | Do | Expected | AC |
|---|---|---|---|---|
| C1 | E | Look at the Top row face diamond. | Four locked slots: X (left) Interact, Y (top) Inspect, B (right) Back, A (bottom) Jump. Desaturated, lock overlay, no action name tooltip on the slot itself. | AC2a |
| C2 | E | **RECORD** Open Blizzard's gamepad action bar edit mode. Compare locked slots to Couchcraft's picker (Top face buttons, plus any other lock marks, e.g. a slot Blizzard greys on this character). | The same slots are locked in both. Note any slot locked in one but not the other. | AC2a |
| C3 | E | D-pad around the grid, including from the Top D-pad row to the right and down. | Focus never lands on a locked slot. Right from Top D-pad Right (ID 3) jumps to LT Y (ID 14) because the Top face slots are locked. **RECORD** whether that jump feels right. | AC5 |
| C4 | E | Click a locked slot (e.g. Jump) with the mouse. | Red message in the error area: `Blizzard doesn't allow changing Jump (A).` Nothing placed or removed. | AC2a, AC16 |
| C5 | E | Focus slots one by one and read the line under the grid. | `Page N · <bar> · <button> — <action name or Empty>`, e.g. `Page 1 · LT · D-pad Up`. Spells, items and macros show names; uncached names show a placeholder and fill in. | AC3 |
| C6 | E | Look at slots holding spells or items already on your bar. | Each shows its icon; empty slots show an empty frame. | AC3 |
| C7 | E | Place the ring (D1), reopen. | Slots holding this ring's macro have a glow clearly different from the focus art. A different ring's macro on a slot has no glow. | AC3 |
| C8 | E | **RECORD** Compare the picker with the confirm panel and with Blizzard's page badges: look at the page tabs 2 and 3. | Tabs 1, 2, 3 each use Blizzard's numbered badge; selected one is distinct. Report any that is plain (see A6). | AC17 |

## D. Placing, replacing, removing (AC6, AC7, AC8, AC12)

Controller only for D1 and D2: do not touch the mouse or keyboard.

| # | Pri | Do | Expected | AC |
|---|---|---|---|---|
| D1 | E | Open the editor on Ring 1, press Y, press RB once (page 2), D-pad to an **empty LT D-pad** slot, press A. | `Ring 1 placed on Page 2 · LT · D-pad <dir>.` in chat; picker closes back to the editor. No error. | AC6, AC12 |
| D2 | E | Close the editor. Out of combat, hold LT and press that D-pad direction. | The ring opens (the macro runs). A ring slice works as in earlier specs. | AC12 |
| D3 | E | **RECORD** `/dump GetActionInfo(<storage slot>)` for that slot (storage slot for page 2, ID 10 = LT D-pad up: first index from A2 + 33; for other slots use the spec's formula). | `macro`, `<number>`, and a third value (`""` or nil). Write the exact output. | AC6 |
| D4 | E | **RECORD** `/dump C_ActionBar.GetActionText(<same slot>)`. | The macro name, `CC Ring 1`. If nil, note it (the picker then falls back to the macro index). | AC3, AC8 |
| D5 | E | Enter combat (training dummy). Hold LT and press the same direction. | The ring opens in combat too. Leave combat. | AC12 |
| D6 | E | Reopen the editor, Y on Ring 1. | Opens on page 2 with the slot glowing and focused (AC10). Press A on that slot. | AC7, AC10 |
| D7 | E | (continues D6) | `Ring 1 is already on that slot.` in chat, picker stays open, nothing changes. | AC7 |
| D8 | E | Focus a slot holding a **spell**, press A. | Confirm panel: `Replace <spell name> with Ring 1?` Check layering: the panel is drawn above the picker, readable, not cut off, nothing of the picker's slots clickable through it. | AC7 |
| D9 | E | Press B in the confirm. | Confirm closes, picker still open on the same slot, spell still on the bar. | AC7 |
| D10 | E | Press A on the spell slot again, then A (Confirm). | Ring macro replaces the spell on the bar; `Ring 1 placed on ...` printed; picker closes. Open the spellbook: the spell is still known. | AC7 |
| D11 | E | Put the spell back on that slot from the spellbook (outside Couchcraft). Open the picker on Ring 2 (Y on its tab), focus a slot holding **Ring 1's macro**, press A. | Confirm `Replace CC Ring 1 with Ring 2?` (another ring counts as another action). A confirms; Ring 1 leaves that slot only. Cancel with B if you prefer. | AC7 |
| D12 | E | Open the picker, focus a slot holding a ring macro, check the footer. | X Remove is enabled (not drawn disabled). | AC8 |
| D13 | E | Focus a spell slot, an empty slot and another macro slot; check X. | X is drawn disabled, pressing it does nothing. | AC8 |
| D14 | E | Focus a ring macro slot, press X. | `Removed Ring <ID> from Page N · <bar> · <button>.` The slot empties on the bar and in the picker; the picker stays open and keeps focus. The macro itself still exists in `/macro`. | AC8 |
| D15 | E | Place the same ring on page 1 and again on page 3 (two pages). | Both succeed (duplicates allowed). Reopen: opens on page 1 (first holding page); both slots glow when you step pages with LB/RB. | AC10, AC13 |
| D16 | E | Place the ring on a slot of every row (Top D-pad, LT, RT, LT+RT) on page 1. | Each lands where the info line said; confirm on Blizzard's gamepad bar by pressing the button. | AC6 |
| D17 | E | Press LB on page 1 and RB on page 3. | Nothing happens at either end (no wrap). The focused slot ID stays the same across pages. If the kept ID is locked it moves to the nearest placeable one. | AC5 |
| D18 | N | **RECORD** Is there any way to make the confirm panel clash with the footer or the editor title (small UI scale, large UI scale)? | Report overlaps. | AC17 |

## E. Refresh and combat (AC9)

| # | Pri | Do | Expected | AC |
|---|---|---|---|---|
| E1 | E | With the picker open, change the bar from elsewhere: open Blizzard's gamepad bar edit mode is blocked while the editor is open, so instead use a macro or `/run PickupMacro(1) PlaceAction(<some slot>)` on another character slot, or let a slot change by swapping a spell on the bar. | The picker redraws the page, focus stays. **RECORD** which method triggered `ACTIONBAR_SLOT_CHANGED` and whether the picker updated. | AC9 |
| E2 | E | With the picker open, in `/macro` rename or delete the ring macro (`CC Ring <ID>`); leave the macro window and return to the editor. | Picker closes. Chat: `The CC Ring <ID> macro no longer exists. Press Place on action bar to make it again.` **RECORD** the wording as shown and whether it reads right. Press Place again: the macro is recreated. | AC9 |
| E3 | E | Open the picker, then pull a mob or have one attack you. | The editor, picker and any confirm close at once. Nothing was placed. Controller bindings return to normal (D-pad and bumpers behave as in Blizzard's UI; the ring opens). | AC9 |
| E4 | E | Open the picker, press A on a spell slot (confirm open), then enter combat. | Everything closes; the spell is still on the slot. | AC9 |
| E5 | E | Reload or relog. | Picker closed. | AC9 |
| E6 | N | Escape with the picker open. | The editor closes with the picker; reopening starts at the ring grid, not the picker. | AC5 |

## F. Taint and Blizzard UI health (AC13, AC11)

Run after D and E, with the same session.

| # | Pri | Do | Expected | AC |
|---|---|---|---|---|
| F1 | E | After placing, replacing and removing (D1 to D15), press Escape out of the editor, then open the Escape menu. | Both work. No "blocked from an action only available to the Blizzard UI". | AC13 |
| F2 | E | Open bags, move an item. Open the spellbook, drag a spell to a bar. Open the macro window. | All work. No Interface action failed, no ADDON_ACTION_BLOCKED, no Lua errors. | AC13 |
| F3 | E | Open Blizzard's gamepad action bar edit mode. Place and clear a slot with Blizzard's own UI, then leave with Escape. | Works without a block message. This is the known risk area (spec 011 taint): any block message here is a FAIL. | AC13 |
| F4 | E | Use the gamepad bar (including the placed ring macro) in and out of combat. | All buttons fire. No errors. | AC13 |
| F5 | E | Press Escape repeatedly in the world, then open the editor again and run the picker once more. | No block messages at any point. | AC13 |
| F6 | N | Stance or possess bar: if a class bar override is active (shapeshift, vehicle), check the placed ring. | A macro placed on a covered page may be hidden while the override is active (accepted, spec edge case). Note what you see. | AC12 |

## G. Look against Blizzard (AC15, AC17)

Open Blizzard's gamepad action bar edit mode next to Couchcraft's picker (take screenshots).

| # | Pri | Do | Expected | AC |
|---|---|---|---|---|
| G1 | E | Compare slot frames: empty background, shadow, circle vs square shapes. | Same look as Blizzard's, scaled. **RECORD** how the picker reads at 22 px slots: are the diamonds squashed or unreadable? | AC17 |
| G2 | E | Compare the focus art (focused slot) and the focused row (section focus). | Clearly visible, not washed out or too bright. Note if the section focus is too strong (it is drawn at full alpha; Blizzard uses about 0.375) or stretched. | AC17 |
| G3 | E | Look at locked slots. | Lock overlay and Interact / Inspect / Back / Jump icons desaturated like Blizzard's. Note if the circular lock overlay looks wrong on a square slot (rejected D-pad slots). | AC17 |
| G4 | E | Look at page badges 1 2 3 and trigger/D-pad/face glyphs. Switch controller type if you have another (Xbox / PlayStation). | Glyphs match the controller in use; fall back to LT / RT text if glyphs are absent. | AC17 |
| G5 | E | Look at the title `Place Ring <ID>` against the editor's own title. | They don't clash or overlap. Report if two titles stack awkwardly. | AC17 |
| G6 | N | With the missing atlas case: `/dump` from A6/A7 showed any nil atlases. | The corresponding part shows a plain colour or text, no Lua error. | AC15 |

## Items to report back

- A2 to A6: API existence, first storage index, Blizzard strings (bar names, bind failures, `BINDING_NAME_JUMP`, `UNKNOWN`, `ERR_NOT_IN_COMBAT`), page 2 and 3 tab atlases.
- C2: locked slots in Couchcraft vs Blizzard's edit mode.
- C3: the ID 3 to ID 14 D-pad jump.
- D1, D2, D5 (AC12): controller-only placement and use in and out of combat.
- D3, D4: exact `GetActionInfo` and `GetActionText` output on a ring macro slot (and on a `/cast` macro slot if you have one: confirm what each returns).
- D8: confirm panel layering over the picker.
- E1, E2: which events fire and the `MACRO_GONE_TEXT` wording.
- F1 to F5: any blocked or taint message (the `PlaceAction` / `PickupAction` verdict).
- G1 to G5: look notes (squashed diamonds, focus brightness, circular overlay on square slots, title clash).

## Results

In-game run 2026-11-28:

| Item | Result |
|---|---|
| Placing a ring with the picker (page 2 · LT · D-pad Down), replace, remove | PASS (worked as expected, no visible errors) |
| D3 `/dump GetActionInfo(first + 35)` on the ring slot | PASS: `"macro", 121, ""` |
| D4 `/dump C_ActionBar.GetActionText(first + 35)` | PASS: `"CC Ring Food"` |
| Taint (F): no Interface action failed / blocked messages, no Lua errors | PASS (none seen) |
| Row labels (AC17 look) | FAIL: Blizzard's bar names were cut off ("Gamepad Top..."); fixed, rows now show trigger glyphs only (user decision); re-checked: PASS |
| Info line names | FAIL: spell flyouts (e.g. Blessings) showed "Unknown"; fixed, flyout/mount/pet/outfit/equipment set slots now named; re-checked: PASS |

User sign-off 2026-11-28: approved; looks good for now. Not explicitly run: the remaining detail
items (A, C, E, G specifics); issues found in later use go into a new spec.
