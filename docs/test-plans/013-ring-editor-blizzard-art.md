# Test plan 013: Ring editor uses Blizzard window art

Spec: docs/specs/013-ring-editor-blizzard-art.md
Tasks: docs/tasks/013-ring-editor-blizzard-art.md
Branch: spec/013-ring-editor-blizzard-art
Client: WoW Forever, Interface 16001. Release under test: v0.7.2

Automated checks already passed: luacheck 0 warnings / 0 errors (39 files); busted 1398
successes / 0 failures / 0 errors / 0 pending with the Blizzard export; TOC `## Version: 0.7.2`
equals the newest CHANGELOG heading `## 0.7.2`; every template, atlas and texture constant in
`RingEditor.lua` was found in the Blizzard export. This plan covers only what the client can show:
the look of the art (atlas definitions are client data), controller focus, fit, taint, and gamepad
cursor behavior.

## Setup

Install per CLAUDE.md "Installing" (delete the installed `Couchcraft/`, copy the repo's in), then
`/reload`. Run `/cc` to confirm v0.7.2. Open the editor with `/cc rings`. Use a controller in
gamepad mode for the focus steps and the keyboard for slash commands and rename. Keep `/console
scriptErrors 1` on so Lua errors show. Have an item with a very long name in your bags, and a spell.

Watch for the whole session: any Lua error, "Interface action failed", or ADDON_ACTION_BLOCKED is a
FAIL (note which step).

## A. Window look (AC10)

| # | Do | Expected | AC |
|---|---|---|---|
| A1 | With 0 rings (delete all first), `/cc rings`. | Window has Blizzard metal border, title bar reading "Couchcraft rings", round portrait top left, Blizzard red-X close button top right, inset panel behind the tab column. Still centered, not draggable. | AC10 |
| A2 | Same window: look at the portrait and the hint. | Portrait shows the question-mark fallback icon. Hint "Add a ring to get started." sits inside the right area, not clipped. Only the "Add ring" tab (with "+" icon). | AC10, AC13 |
| A3 | Add a ring and select it. Add a slice so its icon is not the default. | Portrait shows the same icon as the ring's tab. | AC10 |
| A4 | Add ring 2 with a different icon. Press LB/RB and click each tab with the mouse. | Portrait changes to the selected ring's icon each time. | AC10 |
| A5 | Rename a ring (Rename button) or change its icon via `/cc ring <id> ...` while the editor is open. | Tab label/icon and portrait update live. | AC10 |
| A6 | Look at the 8 slots. | Each slot has Blizzard action-slot art (empty background plus frame). Icon, slot number, "+" for empty, and the name still show. Note if the icon looks too loose inside the frame (known nit: SLOT_ART_PAD). | AC10 |
| A7 | Look at Clear ring, Delete ring, Rename, Place on action bar. | Red Blizzard buttons. | AC10 |
| A8 | On an empty ring, look at Clear ring; press A on it and click it. | Clear is greyed out the Blizzard disabled way. Nothing happens (no confirm panel, no chat). On a ring with slices it is enabled and opens the confirm panel. | AC10 |
| A9 | Hover the mouse over a tab. | List-row hover highlight (atlas look: judge it, note if stretched or ugly). Selected ring shows the selected-row texture. | AC10 |

## B. Fit (AC13)

| # | Do | Expected | AC |
|---|---|---|---|
| B1 | With 1 ring, check the whole window and footer. | Nothing clipped or overlapping. Footer sits under the new frame, readable, not covering the border. | AC13 |
| B2 | Make 7 rings, then 8 (spec 012: "Add ring" disappears). | All 8 tabs fit inside the inset with no overflow past its bottom edge. At 7 plus "Add ring" it also fits. Footer position still fine. | AC13 |
| B3 | Rename a ring to the longest allowed ID, and give tabs long labels where possible. | Tab label truncates inside its row, no overflow outside the frame. | AC13 |
| B4 | Read the "Place on action bar" button. | Text fits on two lines inside the 92x26 button, not clipped or spilling past the edges. Other buttons' text fits. | AC13 |
| B5 | Put an item with a very long name in a slot. | Name is truncated inside the slot, not overflowing into neighbors or outside the frame. | AC13 |
| B6 | Press A on an empty slot to open Add slice. In both Items and Spells tabs, find long names and many rows (scroll with the stick/D-pad). | Rows truncate within the row. Scrolling works as before. Nothing clipped at the picker edges. Disabled rows stay dimmed. | AC13 |
| B7 | Open the confirm panel (Clear or Delete) and the rename panel. | Panel sits on Blizzard inset art over the grid. Message text sits inside the border (note if the inset border crosses the text). Confirm/Cancel are red buttons, fully visible. | AC10, AC13 |
| B8 | Change UI scale (Options > Graphics) smaller and larger, reopen the editor. | Frame stays on screen (clamped). | AC13 |

## C. Controller focus (AC11)

| # | Do | Expected | AC |
|---|---|---|---|
| C1 | D-pad over tabs, slots and the four buttons. | The focused item shows Blizzard highlight/glow art (search-highlight on rows, Mouseover glow on slots), clearly visible. Only one item is focused at a time. | AC11 |
| C2 | Focus the selected ring's tab. | Focus art and selected-row art both visible and distinguishable. | AC11 |
| C3 | Focus a different tab, then hover the mouse over another one. | Focus, selected and mouse-over are three distinct looks. | AC11 |
| C4 | Pick up a slice (move mode) and move over slots. | Held slot has its own look (green tint), different from focus. Focused + held shows both. | AC11 |
| C5 | Focus Clear ring on an empty ring (disabled). | Focus highlight still shows on the greyed button. | AC11 |
| C6 | Open the picker, D-pad down the rows. | Focused row shows the focus art, distinct from hover and from the open tab. Picker tabs are never focused. | AC11 |

## D. Picker tabs and rename box

| # | Do | Expected | AC |
|---|---|---|---|
| D1 | Open Add slice. | Items and Spells are Blizzard top tabs; Items drawn selected (raised, active art), Spells normal. Tab size and position look right. | AC10 |
| D2 | Hover the mouse over the open tab, then over the closed tab. | Open tab shows NO hover highlight. Closed tab shows the hover highlight. | AC10 |
| D3 | Press RB, then LB; also click Spells with the mouse, then Items. | The selected look follows the open tab each time and the rows switch. | AC10 |
| D4 | Rename a ring: open the rename panel. | Blizzard input box with the current ID prefilled and selected (highlighted). Typing a character replaces the prefill (new behavior: select-all on focus). Max letters unchanged. Box is positioned correctly (note the 5px left offset). | AC10 |
| D5 | Type a new ID, press Enter; repeat and press Escape / B. | Enter renames, Escape/B cancels, as in spec 011. | AC10 |

## E. Taint, closing, gamepad cursor (AC12)

| # | Do | Expected | AC |
|---|---|---|---|
| E1 | Run through: open, edit, move a slice, add a slice, clear, delete, rename, Place on action bar (drop the macro on a bar slot). | Everything works as in spec 011. No errors of any kind. | AC12 |
| E2 | Close with the close button (mouse). Then open the Escape menu and open Blizzard's gamepad action bar edit. | Editor closes. Escape menu and gamepad action bar work, no "blocked from an action only available to the Blizzard UI". | AC12 |
| E3 | Reopen, close with B. Repeat the E2 checks. | Same. | AC12 |
| E4 | Reopen, close with Escape. Repeat the E2 checks. | Same. | AC12 |
| E5 | Open the editor, enter combat. | Editor closes at once. D-pad, A, B, X, Y, LB, RB behave normally after. | AC12 |
| E6 | With the editor open and the controller in gamepad mode, move the Forever gamepad cursor / stick-pointer around if it appears. | Record: does it land on the templated close button, the red panel buttons, the picker tabs, or the rename edit box as navigation targets? Does it steal D-pad/A from the editor's own keys? If yes, report which widgets (they need `SmartNavigationIgnoredTemplate` like ControllerUI). | AC12 |
| E7 | Use the editor with a mouse only: click tabs, slots, buttons, picker tabs, close. | All work; same results as the controller. | AC12 |
| E8 | Throughout, check chat and screen. | No Lua errors, no "Interface action failed", no ADDON_ACTION_BLOCKED. | AC12 |

## Items to report back

- Atlas look: do the row selected/hover/focus and slot art look right, or stretched (known nits:
  Mouseover glow stretched over the 88px cell, SLOT_ART_PAD loose icon frame, search-highlight over
  selected/hover rows in the picker)?
- Picker tab size/position and selected look (without Disable()).
- Confirm panel inset border vs text; rename box 5px offset.
- E6 result: gamepad cursor nav targets.
- Real-client behavior of a missing template (cannot be tested in game unless a template is absent).

## Results (in game, 2026-11-28): PASS

Run by the user on v0.7.2. A first pass found two look problems: the "Place on action bar"
label didn't fit its button, and the slot focus glow covered the slot number and item name.
Both were fixed (commit `[013 T2] Fit panel button labels and keep slot focus glow on the icon
frame`); after reinstalling, all steps passed.
