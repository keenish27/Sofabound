# 016: Place a ring on the gamepad action bar with a slot picker

Status: Built
Client: WoW Forever, Interface 16001
Version bump: patch (0.7.4 → 0.7.5)

## Goal
Let a controller player put a ring's macro on a gamepad action bar slot with only the controller,
no mouse: Y / **Place on action bar** in the ring editor opens a Couchcraft slot picker that
mirrors Blizzard's gamepad bar layout, and Couchcraft places the macro in the chosen slot itself.

This replaces spec 011's stopgap (macro put on the mouse cursor). It is the design picked on
2026-11-27 after calling Blizzard's `GamepadActionBarEditFrame:BindMacro` tainted in game
(spec 011, AC15; CLAUDE.md).

## User stories
- As a controller player, I press Y on a ring, pick "Page 1 · LT · D-pad Up" with the D-pad,
  press A, and the ring's macro is on that button.
- As a controller player, I see what each slot holds now, so I don't overwrite something by
  accident, and I'm asked before replacing it.
- As a controller player, I see where this ring already sits on my bar, and can remove a ring
  macro from a slot with X.
- As a mouse player, I can click a slot in the picker to do the same.

## Behavior

### Opening the picker
1. Y on a ring (tab or slot focus), or the **Place on action bar** button, out of combat:
   - create or update the ring's character macro exactly as `/cc ring macro` does (spec 009,
     icon rules and "slots full" message). If the macro can't be made, the picker doesn't open.
   - open the slot picker inside the editor (an overlay/mode of `CouchcraftRingEditor`, like the
     "Add slice" picker of spec 011). The editor stays open underneath.
2. Spec 011's cursor drop is **removed** (user decision): no `PickupMacro`-to-cursor path and no
   "Place the macro on an action bar slot." message. Mouse players use the picker by clicking.
   The chat command `/cc ring macro` (spec 009) is **unchanged** and still puts the macro on the
   cursor (user decision, 2026-11-28); the no-cursor rule covers the ring editor only.
3. In combat the editor isn't open (spec 011), so the picker can't be opened.
4. The picker opens on the **first page that already holds this ring's macro**, else page 1.

### Layout (user decision: mirror Blizzard's layout)
- Title: `Place Ring <ID>`; page tabs **1 2 3** (the 3 standard gamepad pages) with the shown
  page selected.
- Four rows, one per pageable bar, in Blizzard's order, each labelled with its button combo:
  **Top** (no modifier), **LT**, **RT**, **LT+RT**. (Bar → modifier mapping per
  `Blizzard_GamepadActionBars/PageUnit.lua`; the task confirms labels against the export.)
- Each row has two diamonds of 4 slots, **D-pad** (left/up/right/down) and **face buttons**
  (X/Y/B/A positions: left/top/right/bottom), laid out like Blizzard's page-unit diagram in
  `ActionBindingUtil.lua`:
  ```
  page-unit slot IDs (per page)
  Top:    1–4 D-pad, 5–8 face (reserved)
  LT:     9–12 D-pad, 13–16 face
  RT:     17–20 D-pad, 21–24 face
  LT+RT:  25–28 D-pad, 29–32 face
  (within a diamond: +0 left, +1 up, +2 right, +3 down)
  ```
- **Locked slots** (user request): the picker only lets you change a slot that Blizzard's own
  controller UI lets you change. A slot is **placeable** only if both hold:
  1. its page-unit slot ID is bindable, same rule as `GamepadActionBarBindingUtil.IsBindablePageUnitSlotID`
     (1–32 and not reserved IDs 5–8), and
  2. `C_GamepadUI.IsValidGamepadActionStorageSlotIndex(storageSlot)` is true.
  Every other slot is **locked**. Known locked slots are the Top bar face buttons (no trigger held),
  which Blizzard "permabinds" to UI actions and marks with a lock overlay in its edit mode
  (`ActionBarEditFrame.lua`, `SetupNonBindableActionArt`):
  | ID | Button (position) | Blizzard action |
  |---|---|---|
  | 5 | X (left) | Interact |
  | 6 | Y (top) | Inspect |
  | 7 | B (right) | Back |
  | 8 | A (bottom) | Jump |
  Locked slots are drawn desaturated with a lock mark and their action name (Interact / Inspect /
  Back / Jump for the four above, "Locked" for any other), so the grid reads like Blizzard's. They
  never get a storage slot, and the picker never calls `PlaceAction`/`PickupAction` on them.
  (Task confirms the button order against `ActionBarTemplates.xml`; the icons are drawn by
  Couchcraft, using atlas names seen in the export where available, without touching Blizzard frames.)
- Every bindable slot shows its current action's icon (`GetActionTexture`) or an empty frame.
  Slots holding **this ring's macro** get a distinct highlight (user decision: duplicates allowed,
  existing copies marked).
- The focused slot shows a tooltip-style line under the grid: `Page 1 · LT · D-pad Up — <action
  name or "Empty">`.
- Footer (`ControllerUI` footer, controller style only, as spec 011): **A Place**, **X Remove**,
  **LB/RB Page**, **B Back**. Prompts that can't act on the focused slot are drawn disabled.

### Art and UI language (user request)
Everything the picker draws follows Blizzard's look and wording, reusing Blizzard's own art
where it fits. The picker should look like a small copy of Blizzard's gamepad bar edit mode
inside the spec 013 ring editor window.

**Art (atlases seen in `Blizzard_GamepadActionBars`, applied to Couchcraft's own textures):**
| Part | Blizzard art to reuse |
|---|---|
| Window, Confirm / Cancel buttons, confirm panel | spec 013 pieces as they are (`ButtonFrameTemplate` window, `UIPanelButtonTemplate`, inset panel) |
| Bar row backing | `gamepad-actionbar-bg` (or the section focus art below, task's choice) |
| Slot background (empty) | `gamepad-actionbar-slot-bg-empty` |
| Slot shape/shadow | `gamepad-actionbar-circleslot-dropshadow` / `gamepad-actionbar-squareslot-dropshadow`, matching which slots Blizzard draws as circles or squares (`ActionBarTemplates.xml`), with `CircleMask` / `SquareMask` on icons |
| Controller focus | `gamepad-actionbar-slot-frame-select` and/or `gamepad-actionbar-focus-bg-circ` / `-square` |
| Focused bar | `gamepad-actionbar-focus-bg-section` |
| Locked slot overlay | `gamepad-actionbar-circleslot-permabound` |
| Locked slot icons | Interact: Blizzard's default special icon look (desaturated); Inspect `crosshair_inspect_32`; Back `128-redbutton-exit`; Jump `gamepad-ability-icon-jump` (all desaturated, as Blizzard's edit mode does) |
| Page tabs 1–3 | `gamepad-actionbar-numericalpage-<n>-normal` / `-selected` / `-disabled` |
| Button labels (D-pad, face buttons, LT, RT, LB/RB) | the active controller's glyphs via `ControllerUI.LookupAtlas` (Xbox or PlayStation set, whatever the player uses), text fallback |
| "This ring is here" highlight | a Blizzard glow atlas from the same set (e.g. `gamepad-actionbar-fx-circglw` / `-squareglw`), clearly different from focus |

Rules:
- Only atlas **names** are reused, set on plain Couchcraft textures and buttons. The picker never
  inherits Blizzard's gamepad action bar templates or mixins (`ActionBarButton.xml` etc.): they
  are action/secure buttons and talk to `GamepadMode`. Never copy Blizzard code (CLAUDE.md).
- Every atlas is checked with `ControllerUI.HasAtlas`; when one is missing, a plain fallback
  (colour/border) is drawn and nothing errors. Atlas names live in one constants table.
- Fonts and colours are Blizzard's: `GameFontNormal` / `GameFontHighlight` / `GameFontDisable`
  objects, `NORMAL_FONT_COLOR` (gold) for labels, `RED_FONT_COLOR` for errors, desaturation for
  disabled/locked, as spec 013.

**Wording:**
- Use Blizzard's own client strings at runtime when the global exists, with Couchcraft text as
  fallback: bar names (`GAMEPAD_ACTION_BAR_TOP_DISPLAY_NAME`, `_LEFT_`, `_RIGHT_`,
  `_BOTTOM_`), bind failure text (`GAMEPAD_BIND_FAILURE_GENERIC_FAIL`,
  `GAMEPAD_BIND_FAILURE_INVALID_STANDARD_SLOT`) and the locked actions' names where a global fits
  (e.g. `BINDING_NAME_JUMP`). The strings aren't in the export (they come from the client), so
  the task checks each with `type(_G[name]) == "string"` and falls back.
- Bar rows are labelled with their modifier glyphs only (none / LT / RT / LT+RT), like Blizzard's
  gamepad bar on the HUD; no text label in the row (user decision 2026-11-28, after in-game test:
  Blizzard's full names such as "Gamepad Bottom Bar" were cut off in the row's label column).
  Blizzard's bar name (or the "Top/LT/RT/LT+RT" fallback) appears in the info line for the
  focused slot. A glyph that can't be shown falls back to its text ("LT", "RT").
- Refusals and failures (locked slot, couldn't place) appear the way Blizzard's edit mode shows
  them: red text in `UIErrorsFrame` (`UIErrorsFrame:AddMessage(text, RED_FONT_COLOR:GetRGB())`,
  read-only use of a shared frame, no hooks). Success lines ("placed", "removed") stay chat lines
  through `ns.Print`, like the rest of Couchcraft.
- Wording is short and in Blizzard's tone: sentence case, no exclamation marks, game terms
  ("action bar", "slot", "page").

### Controller map (picker open)
Bound with `SetOverrideBindingClick` on Couchcraft-owned buttons, as the rest of the editor
(spec 011). Never through Blizzard's binding manager, `GamepadMode` or Blizzard's edit frame.

| Key | Action |
|---|---|
| D-pad | move focus between **placeable** slots across the whole grid (task picks a predictable rule, e.g. nearest slot in that direction); locked slots are skipped |
| LB / RB | previous / next page, **no wrap** (memory: tab cycling matches Blizzard), focus stays on the same slot ID |
| A | place the ring on the focused slot (see below) |
| X | remove a ring macro from the focused slot (see below) |
| B | close the picker, back to the editor (focus returns to where Y was pressed) |

Mouse: clicking a slot = A on it; clicking a page tab selects it. Right-click is not used.
Clicking a locked slot shows `Blizzard doesn't allow changing <action> (<button>).` (e.g.
`Jump (A)`) as a red `UIErrorsFrame` message and does nothing else.

### Placing (A)
1. Empty slot: place at once.
2. Slot already holding **this** ring's macro: nothing to do; print
   `Ring <ID> is already on that slot.` and stay in the picker.
3. Slot holding anything else (user decision: confirm): Couchcraft confirm (spec 011 style,
   A = confirm, B = cancel) `Replace <action name> with Ring <ID>?`. The old action leaves the
   bar only; spells, items and macros themselves are untouched. B returns to the picker.
4. Placement, out of combat only:
   `ClearCursor()` → `PickupMacro(<ring macro index>)` → `PlaceAction(storageSlot)` →
   `ClearCursor()` (drops the replaced action that `PlaceAction` puts on the cursor).
   - `storageSlot` is computed with Couchcraft's own pure function, same math as
     `GamepadActionBarBindingUtil.GetGamepadStorageSlotIndexFromPageAndPageUnitSlotID`:
     `first + 32*(page-1) + (id-1) - 4*(page-1) - (id >= 5 and 4 or 0)`, where
     `first = C_GamepadUI.GetFirstGamepadActionStorageSlotIndex()`. Constants read from
     `Constants.GamepadActionBarConstants` when present, with the known values (4 pageable
     bars, 8 slots per bar, 4 reserved, 3 standard pages) as fallback. Guarded with
     `C_GamepadUI.IsValidGamepadActionStorageSlotIndex`. Couchcraft does not call
     `GamepadActionBarBindingUtil` (Blizzard code, may be tainted by being called from us; we only
     copy the documented math, not the code).
   - Success = `GetActionInfo(storageSlot)` afterwards returns `"macro"` with this ring's macro
     index. Print `Ring <ID> placed on Page 1 · LT · D-pad Up.` and close the picker (user
     decision: back to the editor).
   - Failure: red `UIErrorsFrame` message (`GAMEPAD_BIND_FAILURE_GENERIC_FAIL` when present, else
     `Couldn't place Ring <ID> on that slot.`), leave the picker open, cursor clear.
5. If combat starts mid-way, nothing is placed (the editor closes at `PLAYER_REGEN_DISABLED`).

### Removing (X)
- Enabled only when the focused slot holds a Couchcraft ring macro (any ring's `CC Ring <ID>`
  character macro; user decision). Disabled for spells, items, other macros and empty slots.
- No confirm (it only removes a ring shortcut, easy to put back). Out of combat:
  `ClearCursor()` → `PickupAction(storageSlot)` → `ClearCursor()`. Print
  `Removed Ring <ID> from Page 1 · LT · D-pad Up.` The picker stays open and refreshes.

### Refresh
- While the picker is open, `ACTIONBAR_SLOT_CHANGED` (and `UPDATE_MACROS` for icons/names)
  redraws the shown page. The focused slot stays focused.

## Data & SavedVariables
None new. Nothing about placement is saved by Couchcraft; the game stores action slots.
Spec 011's data unchanged.

## Events / APIs involved
- Placement: `ClearCursor`, `PickupMacro`, `PlaceAction`, `PickupAction`, `GetCursorInfo`
  (optional check), `GetActionInfo`, `GetActionTexture`, `GetMacroInfo`, `GetMacroIndexByName`.
- Gamepad layout: `C_GamepadUI.GetFirstGamepadActionStorageSlotIndex`,
  `C_GamepadUI.IsValidGamepadActionStorageSlotIndex`, `Constants.GamepadActionBarConstants`
  (all in `Blizzard_APIDocumentationGenerated/GamepadUIDocumentation.lua`).
- Names for actions: `C_Spell.GetSpellName`, `C_Item.GetItemNameByID`, `GetMacroInfo` by
  action type; uncached data shows a placeholder.
- Events: `ACTIONBAR_SLOT_CHANGED`, `UPDATE_MACROS`, `PLAYER_REGEN_DISABLED`.
- New globals for `.luacheckrc`: `PlaceAction`, `PickupAction`, `ClearCursor`, `GetActionInfo`,
  `GetActionTexture`, `C_GamepadUI`, `Constants` (only those not already whitelisted).

## Combat & taint considerations
- All placement/removal out of combat only (`PlaceAction`/`PickupAction` are blocked in combat).
- **No Couchcraft code calls, hooks or names `GamepadActionBarEditFrame`** (spec 011 rule stays),
  and none calls `GamepadActionBarBindingUtil` or touches `GamepadMode`. Blizzard's gamepad bar
  updates itself from `ACTIONBAR_SLOT_CHANGED`, an event fired by the client, not by our code.
- `ClearCursor` before picking up the macro drops whatever the player had on the cursor (accepted:
  controller players don't hold things on the cursor).
- Picker bindings via `SetOverrideBindingClick` on Couchcraft buttons, cleared on close, like
  every other editor mode.

## Addon communication
None.

## Edge cases
- Character macro slots full: spec 009 message on Y; the picker doesn't open.
- The ring's macro is deleted or renamed while the picker is open (another addon / macro window):
  on refresh, if the macro is gone, close the picker and print the macro error.
- Stance or possess bars covering a page's bar in game (`GAMEPAD_STANCE_BAR_OVERRIDE_CHANGED`,
  `GamepadStanceBarOverride`): the picker still shows the stored slots of the standard pages. A
  macro placed there exists but may be hidden while the override is active (accepted; noted in
  the test plan).
- Player not in gamepad mode / no controller: the picker still works with the mouse; footer hidden.
- `C_GamepadUI` missing (unexpected): Y prints `The gamepad action bar isn't available.` and
  nothing opens.
- Uncached spell/item names on slots: placeholder text, fill in on refresh, no errors.
- Confirm open when combat starts: the editor closes; nothing is placed.
- Login/reload: picker closed.

## Out of scope
- Keyboard/mouse action bars 1–8 (classic `ActionButton` slots) (user decision).
- The special page 4 (possess) and stance/possess bar slots.
- Clearing non-ring actions from the bar (user decision).
- Moving a ring so it's on the bar only once (duplicates allowed, user decision).
- Placing anything other than ring macros (spells, items) from the picker.
- A mouse cursor drop from the editor (removed, user decision).
- Changing `/cc ring macro` (spec 009); it keeps its cursor drop (user decision).

## Acceptance criteria
- [ ] AC1: Y / Place on action bar, out of combat, creates or updates the ring macro (spec 009 rules) and opens the slot picker; with the macro slots full it prints spec 009's message and nothing opens. No ring editor code path puts the macro on the cursor any more (`/cc ring macro` keeps its spec 009 cursor drop, user decision) (unit test: `PickupMacro` is only called inside the place sequence followed by `PlaceAction`).
- [ ] AC2: The picker shows page tabs 1–3 and four bars (Top, LT, RT, LT+RT), each row marked by its modifier glyphs only (none / LT / RT / LT+RT, text fallback; no text label, user decision 2026-11-28), each with a D-pad and a face-button diamond of 4 slots. Blizzard's bar name appears in the info line.
- [ ] AC2a: Locked slots follow Blizzard's rule: a slot is placeable only if its ID is bindable (not 5–8) **and** `C_GamepadUI.IsValidGamepadActionStorageSlotIndex` accepts its storage slot (unit test: a stubbed invalid storage slot makes an otherwise bindable slot locked). Top face slots show Interact (X), Inspect (Y), Back (B), Jump (A), desaturated with a lock mark. D-pad focus skips locked slots; clicking one prints `Blizzard doesn't allow changing <action> (<button>).`; `PlaceAction`/`PickupAction` are never called for a locked slot (unit test).
- [ ] AC3: Each bindable slot shows its current action icon or empty; slots holding this ring's macro are highlighted; the focused slot's line shows `Page N · <bar> · <button> — <name or Empty>`.
- [ ] AC4: The storage-slot function returns the same index as Blizzard's formula for all 3 pages × 28 bindable IDs (unit test with `first` = 1 and another value), and nil for reserved IDs, page 4 and out-of-range input.
- [ ] AC5: D-pad moves focus between placeable slots and skips locked ones; LB/RB change page without wrap and keep the slot ID; B closes the picker and returns focus to the editor.
- [ ] AC6: A on an empty slot places the ring's macro (`PickupMacro` + `PlaceAction` on the computed slot, cursor cleared after), prints `Ring <ID> placed on …`, and closes the picker.
- [ ] AC7: A on a slot holding another action asks `Replace <name> with Ring <ID>?`; A places, B cancels with no change. A on a slot already holding this ring prints `Ring <ID> is already on that slot.` and changes nothing.
- [ ] AC8: X is enabled only on slots holding a `CC Ring` macro; it removes it (`PickupAction` + `ClearCursor`), prints `Removed Ring <ID> from …`, and the picker refreshes.
- [ ] AC9: `ACTIONBAR_SLOT_CHANGED` while open redraws the page and keeps focus; entering combat closes the editor and picker and clears all override bindings.
- [ ] AC10: The picker opens on the first page holding this ring's macro, else page 1.
- [ ] AC11: Static test: no Couchcraft file names `GamepadActionBarEditFrame`, `GamepadActionBarBindingUtil` or `GamepadMode` (exception: TabSwitch.lua's existing read-only `GamepadMode.FrameControlsManager` focus check from spec 004, user decision 2026-11-28); picker bindings use only `SetOverrideBindingClick` on Couchcraft buttons.
- [ ] AC12 (manual, controller only, no mouse): open the editor, Y on a ring, pick an empty LT D-pad slot on page 2, A; the macro appears on Blizzard's gamepad bar there and opens the ring when pressed (LT + D-pad), in and out of combat.
- [ ] AC13 (manual): replace a spell slot (confirm), remove a ring with X, place the same ring on two pages; then use bags, spellbook, macro window, Blizzard's action bar edit mode and the bar in and out of combat, press Escape: no "Interface action failed", `ADDON_ACTION_BLOCKED` or Lua errors.
- [ ] AC14: TOC version is 0.7.5; lint and busted pass with 0 pending.
- [ ] AC15 (art): every atlas the picker uses is in one constants table, and each name appears in the Blizzard export (unit test greps the export, needs it: pending without). With `C_Texture.GetAtlasInfo` stubbed to know none of them, the picker still builds with fallbacks and no errors. No picker frame inherits a `Blizzard_GamepadActionBars` template (static test).
- [ ] AC16 (wording): bar names, bind-failure text and locked-action names use the Blizzard global when it is a string and the Couchcraft fallback otherwise (unit test both ways). Refusals/failures go to `UIErrorsFrame` in red; successes go to chat.
- [ ] AC17 (manual, look): side by side with Blizzard's gamepad bar edit mode, the picker's slot frames, focus glow, locked slots (lock overlay and Interact/Inspect/Back/Jump icons), page badges and button glyphs match its look, and the glyphs follow the controller in use.

## Open questions
(To verify in the export or in game during tasks; none block planning.)
- `PlaceAction` / `PickupAction` from addon code out of combat on Forever: expected allowed (no
  combat), confirm in game (AC12). `PickupMacro` already worked (spec 011).
- Are there other slots Blizzard's controller UI refuses on Forever beyond Top face 5–8 (e.g. a
  class or setting that makes more slots permabound)? The placeable rule above uses the
  client's own `IsValidGamepadActionStorageSlotIndex`, so such slots should show as locked
  automatically; the manual test compares the picker's locked slots with Blizzard's edit mode.
- Exact bar → modifier labels (Top/LT/RT/LT+RT) and face-button order in the diamond: confirm
  in `PageUnit.lua` / `ActionBarTemplates.xml` and on screen.
- Face-button labels follow the controller type via `ControllerUI.LookupAtlas` (decided by the
  art section); confirm the binding keys it needs for D-pad, face buttons and triggers resolve.
- Which client strings exist and what they say (`GAMEPAD_ACTION_BAR_*_DISPLAY_NAME`,
  `GAMEPAD_BIND_FAILURE_*`, `BINDING_NAME_JUMP`): check in game with `/dump`; fallbacks cover
  any that are missing.
- Interact's locked icon: Blizzard keeps the default `SpecialActionIcon` texture from the button
  template; the task finds that texture/atlas in `ActionBarButton.xml` or picks the closest atlas.
