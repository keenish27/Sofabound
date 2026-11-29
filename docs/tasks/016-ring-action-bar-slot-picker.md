# Tasks for 016: Place a ring on the gamepad action bar with a slot picker
Spec: docs/specs/016-ring-action-bar-slot-picker.md

Five tasks. Order: T1 → (T2 ∥ T3) → T4 → T5. (T3 may also run alongside T4.)

- T1: Pure layout module `RingBarLayout.lua`: constants, storage-slot math, placeable rule, slot and
  bar labels, Blizzard-string wording with fallbacks, D-pad navigation, first-page search.
  Sensitive: no.
- T2: Action-bar API module `RingBarActions.lua`: reads slots, spots ring macros, places and removes
  through `PlaceAction`/`PickupAction`, plus the stubs, `.luacheckrc` globals and static checks.
  Sensitive: yes (changes slots of Blizzard's gamepad action bar, combat lockdown, cursor).
- T3: `RingEditorState` "place" mode: keys, page stepping, focus, confirm, prompts. Sensitive: no.
- T4: `RingBarPicker.lua`: the picker's frames and drawing (grid, page tabs, row labels with glyphs,
  locked slots, highlights, info line), the atlas constants table and fallbacks. Sensitive: no.
- T5: Wire it into `RingEditor.lua`: Y / Place opens the picker, the old cursor drop goes, place,
  replace confirm, remove, refresh events, combat close, mouse. Sensitive: yes.

Parallel: T3 (`RingEditorState.lua` and its spec only) shares no file with T2 or T4 and may run
alongside either. T2 and T4 both add a file to `Couchcraft/Couchcraft.toc` and change
`tests/static_spec.lua` (Ring file count, static checks), so **T4 depends on T2** and runs after it;
T4 can then also use T2's stubs without editing `tests/wow_stubs.lua`.

Release: the patch bump (0.7.4 → 0.7.5, AC14) and the CHANGELOG entry are done by `/build-ticket`'s
release step after T5, as for specs 008 to 015. No task for them.

New files (TOC order, all after the files they read at load time):
`RingBarLayout.lua` after `RingMath.lua` (before `RingEditorState.lua`, which uses it),
`RingBarActions.lua` after `Rings.lua`, `RingBarPicker.lua` after `RingPicker.lua` (before
`RingEditor.lua`). The Ring file count in `tests/static_spec.lua` goes 9 → 12, which also puts the new
files under the existing Ring-file static checks (no `GamepadMode`, no wheel/radial wording, no
`gamepad-radial` atlas outside `RingDisplay.lua`). No SavedVariables changes.

## What's there already (specs 009 to 015)

- `Rings.EnsureMacro(ring)` (Rings.lua ~996) creates/updates the character macro and returns
  `index, message, note`, printing nothing. `Rings.lua` `Macro(ring)` (`/cc ring macro`) calls it and
  then `PickupMacro(index)` with "The CC Ring <ID> macro is on your cursor…". **It stays as is**
  (user decision, 2026-11-28: the no-cursor rule covers the ring editor only).
- `RingEditor.lua` (~1650 lines): `PickUp`/`Place` (~852-877) do `EnsureMacro` → `PickupMacro` →
  `PLACE_FALLBACK_TEXT`. `ACTIONS.place` (Y from tabs/slots/buttons) and `ACTIONS.pressButton`
  ("place") call `Place`. Keys are bound with `SetOverrideBindingClick` on
  `CouchcraftRing_Editor_A/B/X/Y/LB/RB/Up/Down/Left/Right` (BINDINGS), cleared in `OnHide`; the
  editor closes at `PLAYER_REGEN_DISABLED`. The "Add slice" picker is a panel over the slot grid
  (`NewPicker`, `DrawPicker`), the confirm panel (`NewConfirmPanel`, `DrawConfirm`) likewise, and
  `RefreshShown`/`FlushQueued` coalesce event redraws. Footer via `ControllerUI.NewFooter` /
  `SetFooterPrompts`, shown only in gamepad style.
- `RingEditorState.lua`: modes `browse|move|picker|confirm`, `Handle(state, key, ctx)` →
  action table, `Prompts(state, ctx)` → six entries (A, B, X, Y, LB, RB). Y in browse returns
  `{ name = "place", ringIndex }`.
- `ControllerUI.LookupAtlas(bindingKey, enabled)`, `HasAtlas(atlas)`, `NewKeyIcon`,
  `SetIconLook`, `IsGamepadStyle`.
- `RingData.Names(id).macro` gives `CC Ring <ID>` (never hard-code ring 1 names; static AC18).
- `tests/ring_editor_spec.lua` "Place on action bar (T10, AC14, AC15, AC21)" (~1451-1640) tests the
  cursor drop and `PLACE_TEXT`; T5 rewrites it. `tests/stubs_spec.lua` ~3029 tests the stubs for that
  path. `wow.cursor` holds what `PickupMacro` put on the cursor.
- `tests/static_spec.lua` already forbids `GamepadActionBarEditFrame` in every file (and the TOC),
  `GamepadMode` in Ring files, and `SetBinding(`/`SetBindingClick(`/`SaveBindings` outside Ring.lua's
  snippets.
- `.luacheckrc` already has `Constants`, `NORMAL_FONT_COLOR`, `PickupMacro`, the macro API.
  `tests/wow_stubs.lua` stubs `Constants` (macro constants) but no action-slot API, `C_GamepadUI`,
  `UIErrorsFrame` or `RED_FONT_COLOR`.

## Export findings (checked while planning; the coder re-checks)

- `Blizzard_APIDocumentationGenerated/GamepadUIDocumentation.lua:142-157`:
  `Constants.GamepadActionBarConstants` has `NUM_SLOTS_PER_GAMEPAD_ACTION_BAR_GROUP` 4,
  `NUM_GROUPS_PER_GAMEPAD_ACTION_BAR` 2, `NUM_SLOTS_PER_GAMEPAD_ACTION_BAR` 8,
  `NUM_PAGEABLE_BARS_IN_GAMEPAD_ACTION_BAR_PAGE_UNIT` 4,
  `NUM_RESERVED_SLOTS_PER_GAMEPAD_ACTION_BAR_PAGE_UNIT` 4, `NUM_PAGES_PER_GAMEPAD_ACTION_BAR_PAGE_UNIT`
  4, `NUM_STANDARD_PAGES_PER_GAMEPAD_ACTION_BAR_PAGE_UNIT` 3,
  `GAMEPAD_ACTION_BAR_PAGE_UNIT_SPECIAL_PAGE_INDEX` 4. The spec's fallbacks match.
- `Blizzard_ActionBar/Shared/ActionButtonUtil.lua:~398-405`: the normal gamepad bars' storage range is
  `[first, first + 32*3 - 4*3)` = `[first, first + 84)` (pageable slots over the standard pages minus
  reserved per page × 3). T1's tests can check the 84 storage slots fill exactly that range.
- The coder still confirms: `GamepadActionBarBindingUtil` formula and `IsBindablePageUnitSlotID`,
  bar → modifier order (`PageUnit.lua`), face/D-pad order and circle vs square slots
  (`ActionBarTemplates.xml`, `ActionBindingUtil.lua`), locked art (`ActionBarEditFrame.lua`
  `SetupNonBindableActionArt`, `ActionBarButton.xml` `SpecialActionIcon`), and every atlas name.

## T1: Add the pure gamepad bar layout module (slots, storage math, labels, navigation)
- Depends on: none
- Files: Couchcraft/RingBarLayout.lua (new), Couchcraft/Couchcraft.toc (edit: after RingMath.lua),
  tests/ring_bar_layout_spec.lua (new), tests/static_spec.lua (edit: Ring file count 9 → 10 and the
  list comment)
- Do: a module with no WoW API calls (`ns.RingBarLayout`). Anything from the client is passed in.
  - Constants with fallbacks: `RingBarLayout.Constants(source)` takes a
    `Constants.GamepadActionBarConstants`-shaped table (or nil) and returns pageable bars 4, slots per
    bar 8, reserved 4, standard pages 3, using a source value only when it is a positive integer.
  - `StorageSlot(page, id, first, consts)`: the spec's formula
    `first + 32*(page-1) + (id-1) - 4*(page-1) - (id >= 5 and 4 or 0)` written from the constants
    (pageable slots per page, reserved count), nil for a reserved ID (5–8), page outside 1..3 (page 4
    included), ID outside 1..32, non-integer input or a non-number `first`.
  - `IsBindableID(id)`: integer 1–32 and not 5–8. `IsPlaceable(page, id, first, isValid, consts)`:
    bindable, storage slot not nil, and `isValid(storageSlot) == true` (callback; a missing callback
    means not placeable).
  - Layout tables: `BARS` in Blizzard's order (Top, LT, RT, LT+RT) with first ID (1, 9, 17, 25), the
    modifier binding keys for glyphs (none, `PADLTRIGGER`, `PADRTRIGGER`, both; coder confirms key
    names in the export), Blizzard bar-name global (`GAMEPAD_ACTION_BAR_TOP_DISPLAY_NAME`, `_LEFT_`,
    `_RIGHT_`, `_BOTTOM_`; coder confirms which global goes with which bar in `PageUnit.lua`) and text
    fallback. Per diamond position (+0 left, +1 up, +2 right, +3 down): the D-pad and face button
    binding keys (`PADDLEFT`… / `PAD3` X, `PAD4` Y, `PAD2` B, `PAD1` A, confirmed against
    `ActionBarTemplates.xml`), text names ("D-pad Left", "X"…), and the slot shape (circle/square) as
    Blizzard draws it.
  - Locked actions for IDs 5–8: Interact (X), Inspect (Y), Back (B), Jump (A), name from a Blizzard
    global where one fits (e.g. `BINDING_NAME_JUMP`), "Locked" for any other locked slot.
  - Wording helper `RingBarLayout.Text(globals, name, fallback)`: `globals[name]` when it is a string,
    else the fallback (the caller passes `_G`). Use it for bar names, `GAMEPAD_BIND_FAILURE_GENERIC_FAIL`,
    `GAMEPAD_BIND_FAILURE_INVALID_STANDARD_SLOT` and locked-action names.
  - Text builders: `SlotLabel(page, id, globals)` → `Page 1 · LT · D-pad Up`; info line
    `Page N · <bar> · <button> — <name or "Empty">`; `LockedText` →
    `Blizzard doesn't allow changing <action> (<button>).`; `ReplaceText(name, ringID)` →
    `Replace <name> with Ring <ID>?`; placed/removed/already/failure lines exactly as the spec. Keep
    every player-facing string here (`RingBarLayout.TEXT` or similar) so T2–T5 share them.
  - Navigation: `Move(id, direction, placeable)` returns the next placeable ID in that direction across
    the whole 4×8 grid (the two diamonds of each row laid out as Blizzard's diagram), or the same ID
    when none. Document the rule in the header (suggested: candidates strictly in that direction,
    nearest by primary-axis distance, then by cross-axis distance, then lowest ID). Locked IDs are
    skipped. `FirstPlaceable(page, placeable)` for entering a page where the kept ID is locked.
  - `FirstPageWith(pages, predicate)`: the first standard page where `predicate(page, id)` holds for
    some bindable ID, else 1 (AC10's rule; T2 provides the predicate).
  - Header comment: where each rule comes from in the export (file names only, no copied code), and
    that Couchcraft never calls `GamepadActionBarBindingUtil`.
- Acceptance:
  - AC4: for `first` = 1 and another value (e.g. 157), `StorageSlot` equals Blizzard's formula for all
    3 pages × 28 bindable IDs, the 84 results are distinct and contiguous from `first`; nil for IDs
    5–8, page 4, page 0, ID 0/33, fractions, strings.
  - AC2a (rule part): `IsPlaceable` is false for 5–8 and for a bindable slot whose storage slot the
    callback rejects; true otherwise.
  - AC2 (data part): four bars in order Top, LT, RT, LT+RT; each with D-pad and face diamonds of 4.
  - AC16 (text part): every Blizzard-string lookup uses the global when it is a string and the
    fallback when it is nil or not a string (unit test both ways).
  - AC5 (nav part): `Move` reaches every placeable slot, never lands on a locked one, returns the same
    ID at an edge; behaviour with a rejected storage slot in the middle of a diamond.
  - AC10 (rule part): `FirstPageWith` returns the first matching page, else 1.
  - Lint clean; busted 0 pending with the export.
- Tests: tests/ring_bar_layout_spec.lua: the cases above, `Constants` fallbacks (missing table, bad
  values), labels and every text builder, `Text` both ways.
- Sensitive: no (pure functions; nothing runs against the client)
- Status: done
- Record:
  - Completed: 2026-11-28
  - Files: Couchcraft/RingBarLayout.lua (new), tests/ring_bar_layout_spec.lua (new), Couchcraft/Couchcraft.toc (edit), tests/static_spec.lua (edit)
  - Review rounds: 1 (approved; navigation rule primary + 2×cross with ties to lowest ID accepted over the suggested rule; extra `Nearest(id, placeable)` helper accepted)
  - Coder model: sonnet
  - Security: n/a (Sensitive: no)
  - Tests: added tests/ring_bar_layout_spec.lua (33), luacheck clean, busted 1619 passing, 0 pending
  - Open nits: tie-break test at tests/ring_bar_layout_spec.lua:340 can't fail (real tie: slot 10 rejected, Up from 12 → 9)
  - Carry to: `FirstPlaceable(placeable)` takes one argument (the callback holds the page), not `(page, placeable)` as written in T1/T3/T5 text. Use `Nearest(id, placeable)` when the kept ID is locked on a new page. Test plan: Right from Top · D-pad Right (ID 3) jumps to LT · Y (ID 14) because Top face slots are locked; check it feels right in game.
  - Unverified: Blizzard strings (`GAMEPAD_ACTION_BAR_*_DISPLAY_NAME`, `GAMEPAD_BIND_FAILURE_*`, `BINDING_NAME_JUMP`) need an in-game `/dump`; atlas names belong to T4

## T2: Read, place and remove gamepad action bar slots through the action API
- Depends on: T1
- Files: Couchcraft/RingBarActions.lua (new), Couchcraft/Couchcraft.toc (edit: after Rings.lua),
  .luacheckrc (edit), tests/wow_stubs.lua (edit), tests/stubs_spec.lua (edit),
  tests/ring_bar_actions_spec.lua (new), tests/static_spec.lua (edit: Ring file count +1, AC11 checks)
- Do: `ns.RingBarActions`; every API looked up at call time, under `pcall` where a raise is possible;
  secret values never compared or concatenated.
  - `Available()`: `C_GamepadUI` with `GetFirstGamepadActionStorageSlotIndex` and
    `IsValidGamepadActionStorageSlotIndex`, plus `PlaceAction`, `PickupAction`, `ClearCursor`,
    `GetActionInfo`. `RingBarActions.UNAVAILABLE_TEXT = "The gamepad action bar isn't available."`
  - `StorageSlot(page, id)` / `IsPlaceable(page, id)`: T1's functions with `first` from the client,
    the constants from `Constants.GamepadActionBarConstants`, and `IsValidGamepadActionStorageSlotIndex`
    as the callback.
  - `SlotInfo(page, id, ringMacroIndex)`: for a placeable slot, from `GetActionInfo(storageSlot)` and
    `GetActionTexture`: `{ empty, actionType, actionID, icon, name, isThisRing, ringID }`. Names by
    type: spell `C_Spell.GetSpellName`, item `C_Item.GetItemNameByID`, macro `GetMacroInfo`; uncached
    or secret → placeholder text. `ringID` set when the slot is a macro whose name is a Couchcraft
    ring macro (`CC Ring <ID>`, matched with the ring-ID rule from RingData, not hard-coded).
    `isThisRing` when that macro index equals `ringMacroIndex`. Locked slots return `{ locked = true,
    lockedName, button }` from T1 and read nothing.
  - `FirstPageWithRing(macroIndex)`: T1's `FirstPageWith` with a `SlotInfo(...).isThisRing` predicate.
  - `Place(macroIndex, page, id)`: refuses (returns false, reason) in combat, when not available,
    when the slot isn't placeable (no API call at all for a locked slot) or `macroIndex` is not a
    number. Else exactly `ClearCursor()` → `PickupMacro(macroIndex)` → `PlaceAction(storageSlot)` →
    `ClearCursor()`; success when `GetActionInfo(storageSlot)` then returns `"macro"` and
    `macroIndex`. On a raise or mismatch: `ClearCursor()` and return false with the failure text.
    No chat output here (T5 prints); returns `ok, text`.
  - `Remove(page, id)`: only when the slot is placeable and holds a ring macro; out of combat
    `ClearCursor()` → `PickupAction(storageSlot)` → `ClearCursor()`. Returns `ok, ringID`.
  - `ShowError(text)`: `UIErrorsFrame:AddMessage(text, RED_FONT_COLOR:GetRGB())` when both exist
    (read-only use of the shared frame, no hooks), else `ns.Print`.
  - Header: the combat/taint rules (no `GamepadActionBarEditFrame`, `GamepadActionBarBindingUtil` or
    `GamepadMode`; Blizzard's bar updates itself from `ACTIONBAR_SLOT_CHANGED`; `ClearCursor` drops
    the cursor, accepted by the spec).
  - `.luacheckrc`: add `PlaceAction`, `PickupAction`, `ClearCursor`, `GetActionInfo`,
    `GetActionTexture`, `GetCursorInfo` (only if used), `C_GamepadUI`, `UIErrorsFrame`,
    `RED_FONT_COLOR`, with a comment naming the export source. Blizzard strings are read through
    `_G[name]`, not whitelisted.
  - `tests/wow_stubs.lua`: an action-slot table (`wow.actions[slot] = { type, id, texture }`),
    `GetActionInfo`, `GetActionTexture`, `PlaceAction` (puts the cursor's macro in the slot and the old
    action on the cursor, like the client), `PickupAction` (moves the slot to the cursor),
    `ClearCursor`, each firing `ACTIONBAR_SLOT_CHANGED` when a slot changes and refusing in
    `InCombatLockdown()` (recorded as blocked); a call log (`wow.actionCalls`) for order assertions;
    `C_GamepadUI.GetFirstGamepadActionStorageSlotIndex` / `IsValidGamepadActionStorageSlotIndex`
    (configurable first index and invalid set); `Constants.GamepadActionBarConstants` with the export
    values; `UIErrorsFrame:AddMessage` recording text and colour; `RED_FONT_COLOR`. All reset by
    `Reset`. Check names and return orders against the export.
  - `tests/static_spec.lua` (AC11): no `Couchcraft/*.lua` file (and not the TOC) contains
    `GamepadActionBarBindingUtil` or `GamepadMode` (all files, not only Ring files);
    `GamepadActionBarEditFrame` stays forbidden. `PlaceAction(` / `PickupAction(` appear only in
    `RingBarActions.lua`. `PickupMacro` appears only in `RingBarActions.lua` (the place sequence) and
    in `Rings.lua` (once, inside `Macro()`: `/cc ring macro`'s cursor drop, kept by user decision); no
    `RingEditor*.lua` or other `RingBar*.lua` file names `PickupMacro`, and `RingBarActions.lua` names
    it only inside `Place` (no cursor-drop path in the editor or picker files).
- Acceptance:
  - AC1 (sequence part): with the call log, every `PickupMacro` is directly preceded by `ClearCursor`
    and followed by `PlaceAction` then `ClearCursor`; the cursor is empty after success and failure.
  - AC2a (call part): `Place`/`Remove` on a locked slot (IDs 5–8, or a stubbed invalid storage slot)
    make no `PlaceAction`/`PickupAction`/`PickupMacro`/`ClearCursor` call.
  - AC3 (data part): `SlotInfo` gives icon/name/empty, marks this ring's macro and other ring macros,
    placeholders for uncached names.
  - AC6/AC7 (data part): `Place` on an empty and an occupied slot puts the macro there; the replaced
    spell/item/macro still exists (stub's spellbook/macro list unchanged) and the cursor is clear.
    Failure (stub `PlaceAction` doing nothing) returns the Blizzard failure text when the global is a
    string, else `Couldn't place Ring <ID> on that slot.`
  - AC8 (data part): `Remove` clears a ring-macro slot, refuses spells, items, other macros and empty
    slots.
  - In combat `Place`/`Remove` change nothing. With `C_GamepadUI` missing `Available()` is false.
  - AC11 static checks pass. AC14 (part): lint clean, busted 0 pending with the export.
- Tests: tests/ring_bar_actions_spec.lua (cases above, `FirstPageWithRing`, `ShowError` colour and
  fallback); tests/stubs_spec.lua for each new stub (swap semantics, events, combat refusal, reset).
- Sensitive: yes (changes slots on Blizzard's gamepad action bar via `PlaceAction`/`PickupAction`;
  combat lockdown; cursor handling; reads a shared Blizzard frame)
- Status: done
- Record:
  - Completed: 2026-11-28
  - Files: Couchcraft/RingBarActions.lua (new), tests/ring_bar_actions_spec.lua (new), Couchcraft/Couchcraft.toc (edit), .luacheckrc (edit), tests/wow_stubs.lua (edit), tests/stubs_spec.lua (edit), tests/static_spec.lua (edit), tests/ring_editor_spec.lua (edit)
  - Review rounds: 2 (round 1: blocker, a macro showing a spell returns the spell ID from GetActionInfo, so a player's /cast macro could be read as a ring and removed; fixed by identifying macros by name via C_ActionBar.GetActionText and trusting the id as an index only when subType is nil/""; should-fix, RingEditor.lua PickupMacro exemption now asserts exactly one call; also frontier-pattern PlaceAction/PickupAction checks and pinned TOC order; round 2: approved)
  - Coder model: opus (sensitive)
  - Security: PASS (low: PlaceAction/PickupAction static check bypassable by alias, fixed; round 2 no findings)
  - Tests: added tests/ring_bar_actions_spec.lua (47), stubs_spec and static_spec checks, luacheck clean, busted 1706 passing, 0 pending
  - Open nits: TabSwitch.lua GamepadMode exemption covers the whole file (user decision; could pin to one read in ManagerFocuses); RingBarLayout.Constants accepts any positive standardPages (could cap below the special page); Remove counts "slot doesn't hold this macro" as success even if the read turns secret; a player-made account macro named `CC Ring <ID>` showing a spell counts as the ring by name
  - Carry to: T4/T5 tests call `wow.InstallActionBar()` (plus `wow.InstallMacros()`); action bar stubs are opt-in. Use `SlotInfo().name` / `ringID` for macros, never `actionID`. T5 must delete the `PLACE_FALLBACK_TEXT` branch in tests/static_spec.lua when it removes spec 011's cursor drop (add static_spec.lua to T5's files). Escape `|` codes in `SlotInfo().name` where shown. `Remove` returns `true, ringID` / `false, ringID, text`. AC11 exempts TabSwitch.lua (user decision, spec amended).
  - Unverified: PlaceAction/PickupAction from addon code without taint (AC12/AC13); `/dump GetActionInfo(slot)` on a ring macro slot gives "macro", <index>, "" or nil; `C_ActionBar.GetActionText(slot)` returns the macro name; `C_ActionBar.GetActionTexture` exists; wording of ERR_NOT_IN_COMBAT, UNKNOWN, GAMEPAD_BIND_FAILURE_*; the 84 valid storage slots match the client
  - In game (2026-11-28): ring slot `/dump GetActionInfo` gave "macro", 121, "" and `C_ActionBar.GetActionText` gave the macro name; placing worked with no errors.
  - Post-build change (2026-11-28, after in-game test): the info line showed "Unknown" for spell flyout slots (e.g. Blessings). `ActionName` now also names flyout (global GetFlyoutInfo, C_Flyout fallback), summonmount, summonpet (custom name first), outfit (ID 0 = clear transmog spell) and equipmentset (the slot ID is the set's name). Review: 2 rounds (round 1 should-fix: equipment set IDs are names, not numbers); security PASS. Open nits: random favorite mount shows Unknown; `CallInfoName` reads table fields outside pcall (theoretical). Unverified: flyout/equipment set/outfit names in game; pet, outfit and equipment set APIs on Forever.

## T3: Add the slot picker mode to the editor focus model
- Depends on: T1
- Files: Couchcraft/RingEditorState.lua (edit), tests/ring_editor_state_spec.lua (edit)
- Do:
  - New mode `"place"` and a confirm step for replace (e.g. mode `"placeConfirm"`, kept separate from
    the existing Clear/Delete `"confirm"` so B returns to the picker, not the editor). New fields:
    `placePage` (1..3), `placeSlot` (page-unit ID), `placeReturn` (area/tab/slot/button where Y was
    pressed). Header comment updated.
  - `RingEditorState.OpenPlace(state, page, slot)`: saves `placeReturn`, sets mode, page and focus (the
    frame passes T1/T2's first page and a placeable slot).
  - Context gains `placeable(page, id)` and `slotState(page, id)` (`"empty"`, `"thisRing"`,
    `"otherRing"`, `"other"`, `"locked"`) callbacks; missing callbacks mean locked / nothing enabled.
  - Keys in `"place"` mode: D-pad → `RingBarLayout.Move` (read through `ns.RingBarLayout` at call time
    or at load: it loads earlier after T1); LB/RB → previous/next page, no wrap, same ID (moved to
    `FirstPlaceable` / nearest if that ID is locked on the new page), returning `{ name = "placePage" }`
    only on change; A → `{ name = "placeSlot", page, slot }` for empty/other (the frame decides
    confirm vs place from `slotState`, or the state returns `"placeAsk"` for `other` and switches to
    `placeConfirm`, coder's choice, documented), `{ name = "placeAlready" }` for thisRing, nothing for
    locked; X → `{ name = "removeSlot", page, slot }` only for thisRing/otherRing; B → back to
    browse with focus restored from `placeReturn`, `{ name = "closePlace" }`.
  - `placeConfirm`: A → `{ name = "placeConfirmed", page, slot }`, B → back to `"place"` with the
    same focus, `{ name = "placeCancel" }`.
  - `SetPlaceSlot(state, page, slot)` for mouse clicks (focus + page) and `SetPlacePage(state, page)`
    for tab clicks.
  - Prompts in `"place"`: A "Place" (disabled on thisRing/locked), X "Remove" (enabled only on a ring
    macro), LB / RB page prompts disabled at page 1 / 3 (label per spec "Page"; e.g. "Previous page" /
    "Next page" like spec 015's tabs), B "Back". In `placeConfirm`: A "Confirm", B "Cancel". Y unbound
    in both.
- Acceptance:
  - AC5: D-pad moves only between placeable slots; LB on page 1 and RB on page 3 do nothing; paging
    keeps the slot ID; B returns to the exact area/tab/slot/button Y was pressed from.
  - AC7 (flow part): A on "other" leads to the confirm; A in confirm gives `placeConfirmed`; B gives
    `placeCancel` and the picker keeps its page and focus; A on thisRing gives `placeAlready` and stays
    in `"place"`.
  - AC8 (flow part): X gives `removeSlot` only on ring macros; prompts disabled otherwise.
  - Existing state tests pass unchanged (Y still returns `{ name = "place", ringIndex }`).
  - Lint clean; busted 0 pending with the export.
- Tests: tests/ring_editor_state_spec.lua: every key per slot state, page ends, kept ID on a locked
  page slot, return focus from tabs/slots/buttons, confirm flow, mouse helpers, prompts and enabled
  flags.
- Sensitive: no (pure state, no frames or API)
- Status: done
- Record:
  - Completed: 2026-11-28
  - Files: Couchcraft/RingEditorState.lua (edit), tests/ring_editor_state_spec.lua (edit)
  - Review rounds: 2 (round 1: should-fix, focus restore lived only in the B branch, so added `RingEditorState.ClosePlace(state)`; round 2: approved)
  - Coder model: sonnet
  - Security: n/a (Sensitive: no)
  - Tests: ~25 cases added in "place mode (spec 016)", luacheck clean, busted 1643 passing, 0 pending (checked on HEAD + T3 files only, T2 in progress)
  - Open nits: `SetPlacePage` without ctx/`placeable` keeps an ID that may be locked (T5 must always pass the full ctx); `Clamp` doesn't clear/clamp `placeReturn` when dropping to browse; loose assertions at tests/ring_editor_state_spec.lua:696 and :725-730 should assert exact IDs
  - Carry to: state returns `placeAsk` and switches to `placeConfirm` itself (T5 only shows `ReplaceText`); `otherRing` asks for confirmation like `other`; `placeAlready` carries page/slot; T5 calls `ClosePlace(state)` after a successful place and passes the same ctx (with `placeable`, `slotState`) to `Handle` and `SetPlacePage`
  - Unverified: none

## T4: Draw the slot picker grid with Blizzard's gamepad bar art
- Depends on: T1, T2 (shared files: `Couchcraft.toc`, `tests/static_spec.lua`)
- Files: Couchcraft/RingBarPicker.lua (new), Couchcraft/Couchcraft.toc (edit: after RingPicker.lua),
  tests/ring_bar_picker_spec.lua (new), tests/static_spec.lua (edit: Ring file count +1, AC15 static)
- Do: `ns.RingBarPicker`, an insecure display component that RingEditor (T5) parents into the window.
  - `RingBarPicker.ART`: the one constants table of every atlas the picker uses (the spec's art table:
    `gamepad-actionbar-bg` and/or `gamepad-actionbar-focus-bg-section`, `-slot-bg-empty`,
    `-circleslot-dropshadow` / `-squareslot-dropshadow`, `CircleMask` / `SquareMask`,
    `-slot-frame-select` / `-focus-bg-circ` / `-square`, `-circleslot-permabound`,
    `crosshair_inspect_32`, `128-redbutton-exit`, `gamepad-ability-icon-jump`, the Interact icon found
    in `ActionBarButton.xml`, `gamepad-actionbar-numericalpage-<n>-normal|selected|disabled`,
    `gamepad-actionbar-fx-circglw` / `-squareglw`), with the export file each came from in a comment.
    Every use is checked with `ControllerUI.HasAtlas`; missing → plain colour/border fallback, no
    error. The `Interact` texture may be a file path rather than an atlas: keep it in the same table.
  - `RingBarPicker.New(parent, callbacks)`: title `Place Ring <ID>` (text set on draw), page tabs 1–3
    (plain buttons with the numerical page atlases), four rows (backing art, modifier glyphs via
    `ControllerUI.LookupAtlas` for the T1 binding keys next to the Blizzard bar name / fallback text in
    `GameFontNormal` gold), each with two diamonds of 4 slot buttons (plain `Button`s, mouse-enabled,
    no Blizzard gamepad action bar template or mixin, no secure template), shapes per T1, and the info
    line under the grid. Callbacks: `onSlotClick(page, id)`, `onTabClick(page)`.
  - `RingBarPicker.Draw(widget, view)`: `view = { ringID, page, focus, slots = { [id] = T2 SlotInfo },
    gamepad = bool }`. Draws the selected page tab (others normal), each slot's icon (masked), empty
    background, this-ring glow (distinct from focus), focus art on the focused slot and section focus
    on its row, locked slots desaturated with the permabound overlay and the locked icon and name, and
    the info line from T1's builder. Glyphs re-read on each draw (controller change).
  - Size: the grid must fit the editor's right panel (the area the Add slice picker uses, about 384 ×
    ~230 px under the title). If it can't at a readable slot size, change the window `WIDTH`/`HEIGHT`
    in T5 instead; note the chosen sizes in a comment and leave the number to T5 if it touches
    RingEditor's layout.
  - Fonts/colours: `GameFontNormal`, `GameFontHighlight`, `GameFontDisable`, `NORMAL_FONT_COLOR`,
    desaturation for locked (spec 013 rules). Wording sentence case.
  - Header comment: no Blizzard frame named, hooked or inherited; atlas names only.
- Acceptance:
  - AC2: built widget has page tabs 1–3, four rows labelled by Blizzard name (or Top/LT/RT/LT+RT
    fallback) with glyphs, each with a D-pad and a face diamond of 4 slots.
  - AC2a (look part): IDs 5–8 drawn desaturated with the lock overlay and Interact/Inspect/Back/Jump;
    any other locked slot shows "Locked".
  - AC3 (look part): icon or empty art per slot, this-ring highlight on matching slots, info line text
    `Page N · <bar> · <button> — <name or Empty>`.
  - AC15: every atlas the file uses is in `RingBarPicker.ART` (static: no other `SetAtlas` string
    literal in the file), each name exists in the export (test greps
    `Blizzard_GamepadActionBars` / the export folder; pending without the export, like other export
    tests), and with `C_Texture.GetAtlasInfo` stubbed to know none of them the picker builds and draws
    with fallbacks and no error. No frame is created with a `Blizzard_GamepadActionBars` template
    (static test over the file plus a stub check of templates passed to `CreateFrame`).
  - Clicks call the callbacks with the right page/ID (locked slots too: T5 decides the refusal).
  - Lint clean; busted 0 pending with the export.
- Tests: tests/ring_bar_picker_spec.lua: structure, draw states (empty, icon, this ring, focus, locked,
  page tab selection), fallbacks, glyph vs text fallback, AC15 export grep and static checks, clicks.
- Sensitive: no (insecure display frames with atlas names; no Blizzard frame hooked, inherited or
  driven)
- Status: done
- Record:
  - Completed: 2026-11-28
  - Files: Couchcraft/RingBarPicker.lua (new), tests/ring_bar_picker_spec.lua (new), Couchcraft/Couchcraft.toc (edit), tests/static_spec.lua (edit), tests/ring_editor_spec.lua (edit), tests/wow_stubs.lua (edit: mask texture stubs, outside the planned file list), tests/stubs_spec.lua (edit)
  - Review rounds: 1 (approved; mask stubs, skipping stretched `gamepad-actionbar-bg`, and inferred page 2/3 tab atlases all accepted)
  - Coder model: sonnet
  - Security: n/a (Sensitive: no)
  - Tests: added tests/ring_bar_picker_spec.lua (45), 2 mask stub tests, AC15 static check, luacheck clean, busted 1754 passing, 0 pending
  - Open nits: RingBarPicker.lua:320 `info.icon or QUESTION_MARK_ICON` truthiness test vs header's "never compared" for secrets; :211 section focus at full alpha (Blizzard uses 0.375) and stretched; :176 circular permabound overlay on rejected square D-pad slots; "ART table lists every atlas" test only checks count/prefix
  - Carry to: T5 passes `SlotInfo` for all 32 IDs (a missing bindable entry draws as empty/placeable); pass `gamepad = ControllerUI.IsGamepadStyle()`; widget is 384×230 and draws its own "Place Ring <ID>" title (check it doesn't clash with the editor title); escape names shown outside the picker with `RingBarPicker.EscapeName`; re-read `GetMacroIndexByName` after creating several macros in tests. Test plan (AC17): judge squashed diamonds (22 px slots), focus art brightness, circular overlay on square slots.
  - Unverified: page 2/3 tab atlases `gamepad-actionbar-numericalpage-2|3-*` in game; overall look vs Blizzard's bar
  - Post-build change (2026-11-28, user decision after in-game test): Blizzard's bar names were cut off in the row label column ("Gamepad Top..."), so rows now show modifier glyphs only (28 px, vertically centred) and no text label; the bar name stays in the info line. Don't re-add a row label. Review: approved (doc touch-ups to AC2 and test plan B2 applied).

## T5: Open the slot picker from the ring editor and place, replace and remove rings
- Depends on: T2, T3, T4
- Files: Couchcraft/RingEditor.lua (edit), tests/ring_editor_spec.lua (edit: rewrite the spec 011 T10
  "Place on action bar" block, add picker tests), tests/stubs_spec.lua (edit: drop/adjust the spec 011
  T10 editor cursor-path stub tests; keep any that `/cc ring macro` still needs). Rings.lua is not
  changed: `/cc ring macro` keeps its cursor drop (user decision). tests/static_spec.lua (edit: delete the `PLACE_FALLBACK_TEXT` branch of the PickupMacro check, per T2 Record).
- Do:
  - Remove `PickUp`, `PLACE_FALLBACK_TEXT` and the `PickupMacro` call from RingEditor.lua; update the
    header's "Place on action bar" bullet (and the "read at call time" list).
  - `Place(ring)` (Y on tabs/slots, the Place button): in combat print `COMBAT_TEXT` (unchanged);
    when `RingBarActions.Available()` is false print `UNAVAILABLE_TEXT`, open nothing; else
    `Rings.EnsureMacro(ring)`; no index → print its message (and note), open nothing; else remember
    the ring (record + key, like `modeRecord`) and macro index, compute
    `RingBarActions.FirstPageWithRing(index)` and a starting focus (first this-ring slot on that page,
    else T1's `FirstPlaceable`), call `RingEditorState.OpenPlace`, and draw.
  - Draw: in `"place"`/`"placeConfirm"` mode hide the slot grid/panel buttons/Add slice picker (as the
    picker does) and draw `RingBarPicker` with T2's `SlotInfo` for the shown page. Footer from
    `RingEditorState.Prompts` with the T3 context callbacks (gamepad style only, existing rule). The
    replace confirm reuses the confirm panel (`ReplaceText`), drawn over the picker.
  - Actions: `placeSlot` / `placeConfirmed` → `RingBarActions.Place`; success prints
    `Ring <ID> placed on <SlotLabel>.` via `ns.Print` and returns to browse with focus restored
    (T3's return); failure → `RingBarActions.ShowError(text)`, picker stays open. `placeAlready` prints
    `Ring <ID> is already on that slot.`. `removeSlot` → `RingBarActions.Remove`, prints
    `Removed Ring <ID> from <SlotLabel>.`, picker stays and redraws. `placePage`, `placeCancel`,
    `closePlace` redraw / return. Every placement action re-checks combat and that the ring still
    exists (same record/key), else closes the picker.
  - Mouse: slot click = A on that slot (through `SetPlaceSlot` then the A path); a locked slot click
    → `ShowError(LockedText)` and nothing else; tab click → `SetPlacePage`. Only while shown, out of
    combat, in place mode (like the Add slice tab clicks).
  - Refresh: register `ACTIONBAR_SLOT_CHANGED` and `UPDATE_MACROS` (under `pcall(ns.RegisterEvent, …)`)
    into the existing coalesced `RefreshShown`; in place mode redraw the shown page keeping focus. If
    the ring's macro is gone (`EnsureMacro` not re-run; check the remembered index still names
    `CC Ring <ID>` via `GetMacroInfo`, or look it up by name), close the picker and print the macro
    error (spec 009 text).
  - Combat: the existing `PLAYER_REGEN_DISABLED` close drops place/placeConfirm state and the override
    bindings; nothing is placed. Login/reload: picker closed (state starts in browse).
  - `/cc ring macro` (`Rings.lua` `Macro`) keeps `PickupMacro` and its cursor line; its existing
    tests stay. T2's static check allows `PickupMacro` there only.
- Acceptance:
  - AC1: Y / Place, out of combat, creates/updates the macro and opens the picker; macro slots full →
    spec 009's message, nothing opens; `C_GamepadUI` missing → `The gamepad action bar isn't
    available.`, nothing opens. The editor never calls `PickupMacro` outside T2's place sequence
    (call-log test over a whole editor session: every `PickupMacro` is followed by `PlaceAction`, the
    cursor is empty afterwards). `/cc ring macro` still puts the macro on the cursor (existing test).
  - AC2/AC3: the opened picker shows title `Place Ring <ID>`, the page, highlights and info line for
    stubbed slots.
  - AC5: B returns focus to where Y was pressed; footer prompts enabled/disabled per slot.
  - AC6: A on an empty slot places (stub slot holds the macro), prints `Ring <ID> placed on …`, closes
    the picker.
  - AC7: A on a spell slot opens `Replace <name> with Ring <ID>?`; A places, B cancels with no change
    and the picker stays; A on a this-ring slot prints `Ring <ID> is already on that slot.`, nothing
    changes.
  - AC8: X on a ring-macro slot removes it, prints `Removed Ring <ID> from …`, the picker redraws; X on
    other slots does nothing.
  - AC9: `ACTIONBAR_SLOT_CHANGED` while open redraws and keeps focus; `PLAYER_REGEN_DISABLED` closes
    editor and picker (and a pending confirm), clears all override bindings, nothing placed.
  - AC10: the picker opens on the first page holding this ring's macro, else page 1.
  - AC2a (click part): clicking a locked slot shows the red `UIErrorsFrame` message and calls no
    action API.
  - AC16 (routing): refusals/failures go to `UIErrorsFrame` in red, successes to chat.
  - Deleted/renamed ring macro while open: picker closes with the error. Existing editor tests pass
    (spec 011 T10 tests replaced, AC21 session test kept: no bindings saved, no edit frame named).
  - AC14 (part): lint clean, busted 0 pending with the export.
  - For the test plan (AC12, AC13, AC17): controller-only placement on page 2 LT D-pad, ring opens from
    that button in and out of combat; replace a spell, remove with X, same ring on two pages; then
    bags, spellbook, macro window, Blizzard's edit mode, Escape: no "Interface action failed" /
    `ADDON_ACTION_BLOCKED` / Lua errors; locked slots match Blizzard's edit mode; stance/possess bar
    may hide a placed macro (accepted); `PlaceAction`/`PickupAction` allowed out of combat on
    Forever; `GetActionInfo` returns the macro index for a macro slot; side-by-side look check.
- Tests: tests/ring_editor_spec.lua: open paths (tabs, slots, button, full macros, unavailable, combat),
  draw, every action, confirm over picker, mouse clicks incl. locked, refresh events and macro gone,
  combat close, start page, the call-log AC1 check.
- Sensitive: yes (drives `PlaceAction`/`PickupAction` on Blizzard's gamepad action bar from the editor;
  override bindings and combat close; replaces the spec 011 path that was tied to the taint finding)
- Status: done
- Record:
  - Completed: 2026-11-28
  - Files: Couchcraft/RingEditor.lua (edit), tests/ring_editor_spec.lua (edit), tests/static_spec.lua (edit: `PLACE_FALLBACK_TEXT` branch removed)
  - Review rounds: 1 (approved; picker wiring in one `Bar` table to stay under Lua's 200-locals limit, InvalidSlotText for client-rejected slots, new MACRO_GONE_TEXT chat line, confirm panel at window+6 all accepted)
  - Coder model: opus (sensitive)
  - Security: PASS (two lows, unfixed: a refresh during placeConfirm can move the target slot to Nearest; the confirm text `Bar.askName` can go stale if the slot changes behind the open confirm — fix both by dropping back to "place" on refresh when the slot changed)
  - Tests: 46 cases added in "Place on action bar: the slot picker (spec 016 T5)", luacheck clean, busted 1789 passing, 0 pending
  - Open nits: RingEditor.lua has ~5 top-level locals of headroom (move the `Bar.*` picker wiring into its own file before the next feature); `Bar.FindPlaceMacro` duplicates Rings.lua's FindCharacterMacro; dead `state.mode = "place"` at RingEditor.lua:1030; tests/ah_buy_confirm_spec.lua:1094 bans `Cancel(` too broadly (forces `ACTIONS["placeCancel"]`); `Bar.macroIndex` can be one frame stale for A/X decisions (writes re-resolve); no direct test that reopening reuses the macro; stubs don't fire UPDATE_MACROS or remap macro slots on re-sort
  - Unverified: PlaceAction/PickupAction taint-free from addon code (AC12/AC13); UPDATE_MACROS and ACTIONBAR_SLOT_CHANGED firing on Forever; client keeps macro slots pointed at the right macro after re-sort; confirm panel layering and size over the picker; wording of MACRO_GONE_TEXT, invalid-slot line and Blizzard globals

## Acceptance criteria map
- AC1: T2 (sequence), T5 · AC2: T1, T4, T5 · AC2a: T1 (rule), T2 (no calls), T4 (look), T5 (click) ·
  AC3: T2, T4, T5 · AC4: T1 · AC5: T1 (nav), T3, T5 · AC6: T2, T5 · AC7: T2, T3, T5 · AC8: T2, T3, T5 ·
  AC9: T5 · AC10: T1, T2, T5 · AC11: T2 (static) · AC12/AC13/AC17 (manual): test-plan notes in T5
  (addon-tester) · AC14: every task (lint, busted 0 pending) + `/build-ticket` release step (0.7.5) ·
  AC15: T4 · AC16: T1 (lookups), T2 (`ShowError`), T5 (routing).

## Gaps
None. Every acceptance criterion maps to a task.

## Questions for the user
Answered by the user (2026-11-28):
1. `/cc ring macro` keeps its cursor drop (option a). The spec's no-cursor rule (Behavior 2, AC1, Out
   of scope) covers the ring editor only. T2's static check allows `PickupMacro` in `Rings.lua`'s
   `Macro()` and forbids it in `RingEditor*`/`RingBar*` files outside `RingBarActions.Place`.
