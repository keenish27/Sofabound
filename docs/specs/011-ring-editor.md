# 011: Ring editor window and multiple rings

Status: Approved
Client: WoW Forever, Interface 16001
Version bump: minor (0.6.2 → 0.7.0)

## Goal
Let controller players create, fill and manage several rings entirely with the controller: a
ring editor window with one tab per ring on the left and the ring's 8 slots on the right, an
"Add slice" picker for bag items and spells, one button to place a ring's macro on an action
bar slot (like the spellbook does), and LB/RB paging between rings while one is open.

This spec covers **parts 2 and 3** of the ring plan from spec 008 (user decision): controller
editing of entries, plus several rings with their own macros and bumper paging.

## User stories
- As a controller player, I open the ring editor, press **Add ring**, and get a new ring.
- As a controller player, I pick an empty slot, press A, choose a potion from my bags or a spell
  from my spellbook, and it's in the ring.
- As a controller player, I move a slice to another slot, remove one, or clear the whole ring,
  without typing.
- As a controller player, I press Y on a ring and Blizzard's "press a slot button" mode
  appears, so I can put the ring's macro on my action bar with one more press.
- As a controller player with an open ring, I press LB/RB to flip to my other rings and use an
  entry from any of them with the same second tap.
- As a keyboard player, I can rename a ring, and do every editor action with `/cc ring ...`.
- As a player who already has ring 1 from v0.6.x, my ring and its macro keep working.

## Behavior

### Opening the editor (user decision)
1. `/cc rings`, and `/cc ring` with no further arguments, open the editor. (Spec 008's
   "`ring` with no arguments prints the subcommands" changes: `/cc ring help` still prints them;
   unknown subcommands still print usage.)
2. An **"Edit rings"** button on the Couchcraft settings page (spec 005) opens the editor
   (`CreateSettingsButtonInitializer`, present in the export at
   `Blizzard_Settings_Shared/Blizzard_SettingControls.lua:1040`). Opening the editor closes the
   Settings panel first if needed.
3. **Tapping an empty ring's macro** opens the editor on that ring's tab (out of combat), from an
   insecure path such as `PostClick`, instead of printing "Ring X is empty…". In combat it prints
   the old message: "Ring X is empty. Add items with /cc rings." (text updated to point at the
   editor).
4. **Combat:** the editor can't be opened in combat ("Can't change rings in combat.") and closes
   at `PLAYER_REGEN_DISABLED` (its override bindings can't change in combat). Unsaved state
   (e.g. a slice being moved) is dropped; nothing half-done is saved.
5. The editor also closes on B from its top level, on Escape (registered as a special frame or
   equivalent), and when the rings setting is turned off. While the rings setting is off, the
   editor can't be opened and says why.

### Window layout (user decision)
- Couchcraft's own frame, centered, Blizzard-style window look (task's choice of art; must not
  inherit any template that writes into Blizzard controller state).
- **Left column: ring tabs**, one per ring in list order, labelled with the ring's player-facing
  name (`Ring <ID>`) and slot-1 icon (the macro icon logic from spec 009). Below the last tab an
  **"Add ring"** tab/button. With **no rings**, the left column shows only "Add ring" and the
  right side shows a short hint ("Add a ring to get started.").
- **Right panel: the selected ring**:
  - its 8 fixed slots (spec 010 order: slot 1 top, clockwise), drawn as a ring preview or a
    grid (task's choice; the slot numbers must be visible). Filled slots show icon and name;
    empty slots show an "Add slice" plus sign.
  - buttons: **Clear ring**, **Delete ring**, **Rename**, **Place on action bar**.
- **Footer** at the bottom using `ControllerUI.NewFooter` / `SetFooterPrompts` (spec 007), showing
  the prompts for the current focus and mode (see map). Prompts that can't act right now are
  drawn disabled, not removed.

### Controller map (user decision: map A)
Bound with `SetOverrideBindingClick` on Couchcraft-owned buttons only while the editor (or
picker) is shown and out of combat, like specs 004/006. Never through Blizzard's binding
manager or `GamepadMode`.

| Key | Ring tabs focused | Slot focused | Moving a slice | Picker open |
|---|---|---|---|---|
| D-pad | move focus up/down; right → slots | move between slots / panel buttons; left from the left edge → tabs | move the held slice to another slot | move in the list |
| A | select tab (Add ring: create ring) | empty slot: open picker; filled slot: pick up to move; button: press it | drop into the focused slot (swap if filled) | add the chosen entry into the slot, close picker |
| X | — | filled slot: remove slice | — | switch Items / Spells tab |
| Y | place this ring's macro on action bar | same | — | — |
| LB / RB | previous / next ring | previous / next ring | — | Items / Spells tab (task may pick X or bumpers, not both) |
| B | close editor | back to tabs | cancel move (slice returns) | close picker |

- Focus is shown with a clear highlight. LB/RB **don't wrap** (memory: tab cycling matches
  Blizzard, no wrap).
- Mouse also works: clicking tabs, slots and buttons does the same as A on them. The footer
  shows only in controller style (`ControllerUI.IsGamepadStyle`), like spec 007.
- Clear ring and Delete ring ask for confirmation (a Couchcraft confirm with A = confirm,
  B = cancel, footer shown; not Blizzard's `StaticPopup` if it needs other keys).

### Adding a slice: the picker (user decision)
- Opened by A on an empty slot (the "Add slice" plus). Adds into **that** slot's position: since
  slots are filled 1..N in order (spec 010), adding at an empty slot appends to the ring (the
  slice lands in the first empty slot; the editor focuses where it landed).
- Two lists:
  - **Items**: usable items in the player's bags (an item with a use spell,
    `C_Item.GetItemSpell` non-nil, or `C_Item.IsUsableItem`; task decides), one row per item ID,
    with icon, name and count. Read via `C_Container`.
  - **Spells**: the player's known, non-passive spellbook spells (`C_SpellBook` skill lines,
    `C_SpellBook.GetSpellBookItemInfo`), with icon and name.
- Entries already in the ring are shown disabled. A full ring (8) has no empty slot, so the
  picker can't open.
- Adding uses the same rules as `/cc ring add` (spec 008: `RingData` validation, duplicates
  refused, uncached item data handled without errors).
- Mounts, toys, macros, equipment sets: out of scope.

### Moving, removing, clearing
- **Move**: A on a filled slot picks it up; D-pad picks a target; A drops. Dropping on a filled
  slot swaps the two; dropping on an empty slot moves it to the end (slots stay packed 1..N,
  spec 010). B cancels.
- **Remove**: X on a filled slot; later slices shift down one slot (as `/cc ring remove`).
- **Clear ring**: button + confirm; empties the ring (as `/cc ring clear`).
- After every change: save, rebuild that ring's secure attributes (out of combat, as today) and
  update its macro icon (spec 009 rules).

### Rings: create, delete, rename (user decision)
- **Create** ("Add ring" or `/cc ring new`): makes a ring with the **lowest free number** ID
  from 1 to 8 that isn't in use (case-insensitive compare), appends it to the list, selects
  its tab. Refused with "You already have 8 rings." at **8 rings** (user decision: max 8).
  Creating doesn't create a macro; the macro is made on first "Place on action bar" or
  `/cc ring <ID> macro`.
- **Delete** (button + confirm, or `/cc ring <ID> delete`): removes the ring and its contents,
  and **deletes this character's `CC Ring <ID>` character macro** (user decision), which empties
  any action bar slots holding it. Account macros are never touched (spec 009). Confirm text
  names the ring and says its macro will be deleted.
- **Rename** (button, or `/cc ring <ID> rename <NewID>`): the button opens a text box (needs a
  keyboard; controller players can skip renaming). The new ID follows spec 008's ID rules
  (1–8 ASCII letters/digits, no spaces, not a reserved word, unique case-insensitively).
  Renaming:
  - changes the saved `id`;
  - renames this character's macro to `CC Ring <NewID>` and rewrites its body to click the new
    button (`EditMacro` keeps its action bar slots);
  - gives the ring its new global frames (`CouchcraftRing<NewID>` etc., spec 008 naming).
    Frames can't be destroyed: the old ID's frames are unregistered from the header, hidden and
    left idle; a later ring that takes that ID in the same session may reuse them. `Ring.New`'s
    "refuse if the global names exist" rule from spec 008 allows exactly this reuse of
    Couchcraft's own idle ring frames and nothing else.
  - is **refused** (user decision) if this character already has a macro named
    `CC Ring <NewID>` that isn't this ring's own: print a message, keep the old name, change
    nothing. There are never two macros with the same ring name.
- With more than 8 saved rings, deleting one of the 8 shown **creates the first hidden ring at
  once** (user decision), so it takes the freed place without a reload.
- Reserved subcommand names grow to include the new ones (`new`, `delete`, `rename`, `move`).

### Placing a ring on the action bar (user decision: spellbook path)
1. Y (or the **Place on action bar** button): out of combat, create or update the ring's character
   macro exactly as `/cc ring macro` does (spec 009, including icon rules and the "slots full"
   message).
2. Then call **`GamepadActionBarEditFrame:BindMacro(macroIndex)`**, the same call Blizzard's
   macro window makes for its gamepad "bind" action (`Blizzard_MacroUI.lua:44–48`,
   `Blizzard_GamepadActionBars/ActionBarEditFrame.lua:418`). The player presses the action bar
   button to place it, as from the spellbook.
3. **This is a deliberate, user-approved exception** to CLAUDE.md's "never write into Blizzard's
   shared controller state" rule. It must be checked in game for taint: after placing, open the
   spellbook, macro window and Blizzard's own action bar edit mode with the controller, enter
   and leave combat, and use action bar slots in combat: no "Interface action failed",
   `ADDON_ACTION_BLOCKED` or Lua errors.
4. **Fallback** (put the macro on the cursor with `PickupMacro`, as `/cc ring macro` does today,
   and print "Place the macro on an action bar slot."): when `GamepadActionBarEditFrame` or
   `BindMacro` is missing, when not in controller mode, or when the call raises (`pcall`).
   If the in-game check finds taint, the task switches Y to this fallback permanently and the
   spec records it (decision in the tasks file).
5. The editor hides while Blizzard's binding mode is up and reappears when it ends (task picks
   the signal, e.g. `GamepadActionBarEditFrame` `OnHide` via `HookScript`, which is a read-only
   hook).

### Bumper paging in an open ring (user decision)
- While any ring is open, **LB/RB show the previous/next ring** in list order, **without wrap**,
  **skipping empty rings**. At the end, the bumper does nothing.
- Paging works **in combat**: it runs in secure code (the ring snippet binds `PADLSHOULDER` /
  `PADRSHOULDER` with `SetBindingClick` on Couchcraft-owned buttons while open, as B is bound
  today, and clears them on close).
- The **second tap** of whichever ring macro opened the ring uses the slice from the ring
  **currently shown**. Tapping a different ring's macro while one is open closes the open ring
  and opens the tapped one (spec 008 "only one open"). This includes the macro of the ring
  you **paged to** (user decision): tapping it closes the session and opens that ring fresh.
- The shared secure header knows every ring's button (framerefs) and the paging order (an
  attribute, rebuilt out of combat after any create/delete/rename/reorder/fill change).
- The ring's center/title shows which ring is open (e.g. `Ring Food`) so paging is visible.

### Slash commands (user decision)
All under `/cc ring [ID] <sub>`; ID defaults to the first ring in the list when omitted (was:
`1`). With no rings: "You have no rings. Create one with /cc ring new or /cc rings."
- `new` — create a ring (rules above), prints its ID.
- `delete` — deletes the ring and its character macro (no confirm for the slash command; it
  prints what it deleted).
- `rename <NewID>`.
- `move <from> <to>` — moves the slice at slot `from` to slot `to` (others shift), both 1..N.
- Existing `add`, `remove`, `list`, `clear`, `macro`, `help` unchanged, now for any ring ID.
- Spec 008's "Only ring 1 is available for now." refusal is removed; an unknown ID gets
  "No ring named X. /cc ring list shows your rings." (`/cc ring list` with no ID lists all rings
  and their slice counts.)
- All edits refused in combat as today.

## Data & SavedVariables
- `CouchcraftCharDB.rings.list` keeps spec 008's shape; list order = tab order = paging order.
- **Default changes:** `{ list = {} }` — new characters have **no rings** (user decision).
  `Normalize` no longer appends ring `1`.
- **Upgrade:** every valid saved ring is kept and created, in saved order (spec 008 kept non-`1`
  rings untouched but uncreated; they now come alive). A v0.6.x character's ring `1` (empty or
  not) stays, so its macro keeps working. More than 8 valid rings: the first 8 are created, the
  rest kept untouched in saved data and not shown (no data loss).
- spec 009's per-ring "last set icon" moves with a rename and is removed on delete.
- `CouchcraftDB.rings.enabled` unchanged.

## Events / APIs involved
- Editor: `SetOverrideBindingClick`, `ClearOverrideBindings`, `PLAYER_REGEN_DISABLED/ENABLED`,
  `ControllerUI` footer helpers, `UISpecialFrames` (or equivalent) for Escape.
- Picker: `C_Container.GetContainerNumSlots`, `C_Container.GetContainerItemInfo`,
  `C_Item.GetItemSpell`, `C_Item.IsUsableItem`, `C_Item.GetItemIconByID`, `C_Item.GetItemCount`,
  `C_SpellBook.GetNumSpellBookSkillLines`, `C_SpellBook.GetSpellBookSkillLineInfo`,
  `C_SpellBook.GetSpellBookItemInfo`, `C_Spell.GetSpellTexture` (all seen in the export; shapes
  to check there), `BAG_UPDATE_DELAYED`, `SPELLS_CHANGED` to refresh an open picker.
- Macros: `CreateMacro`, `EditMacro`, `DeleteMacro`, `GetMacroInfo`, `PickupMacro`.
- Placing: `GamepadActionBarEditFrame:BindMacro` (Blizzard frame; exception above).
- Settings: `CreateSettingsButtonInitializer`.
- Secure: `SetBindingClick` for LB/RB in the ring snippet; framerefs on the shared header.

## Combat & taint considerations
- Editor, picker, create/delete/rename, macro changes: out of combat only.
- Paging must work in combat and is secure-only (snippet + attributes set out of combat).
  Frame handles can't be passed as snippet arguments (CLAUDE.md, spec 008): use framerefs and
  numbers/strings.
- Calling `BindMacro` is the one allowed exception to the Blizzard controller-state rule and
  must pass the in-game taint check above; otherwise fall back.
- `HookScript` on Blizzard frames is read-only use; no writes into Blizzard tables.
- New global frame names start with `Couchcraft` (e.g. `CouchcraftRingEditor`,
  `CouchcraftRingEditor_A` for binding targets).

## Addon communication
None.

## Edge cases
- No rings: editor shows only Add ring; ring macros of deleted rings no longer exist; `/cc ring`
  commands with an ID say no such ring.
- Deleting the ring that is open (can't happen in combat; out of combat close it first).
- Deleting a ring whose macro is on a bar: the slot empties (accepted, confirm says so).
- Renaming to an ID used earlier this session by a deleted/renamed ring: reuse its idle frames.
- Character macro slots full on Place: spec 009 message, nothing else changes.
- Bags change while the picker is open: list refreshes; the focused row stays if it still exists.
- Uncached item names/icons in the picker: show a placeholder and fill in when loaded, no errors.
- Login/reload: editor closed; rings created from saved data.
- Editor open when a loading screen starts: closes.
- Settings off while a ring is open: as spec 008. Paging bindings are cleared on close.
- Controller disconnected while editor is open: mouse still works; footer may hide.
- "Place on action bar" opened from the Settings panel: Couchcraft **hides the Settings panel**
  (user decision), even though Blizzard's close code (which calls `SaveBindings`) then runs
  inside Couchcraft's call. The in-game test plan checks for taint after this.

## Out of scope
- Mounts, toys, macros, equipment sets or pets as entries.
- More than 8 rings or 8 slices.
- Wrap-around paging; custom key bindings for opening a ring.
- A display name separate from the ring ID.
- Reordering rings (tab order = creation order) — possible later.
- An on-screen keyboard for renaming with only a controller.
- Opening the editor from Blizzard's Start-button wheel.

## Acceptance criteria
- [ ] AC1: `/cc rings`, `/cc ring` (no args), and the settings page "Edit rings" button open the editor; in combat they print "Can't change rings in combat." and nothing opens.
- [ ] AC2: The editor closes on entering combat, on B from the tab column, on Escape, and when the rings setting is turned off; its override bindings are cleared each time.
- [ ] AC3: A new character's saved rings default to an empty list; the editor then shows only "Add ring" and a hint.
- [ ] AC4: Upgrading a v0.6.x character keeps ring 1 and its slices; other valid saved rings are created in saved order, at most 8.
- [ ] AC5: "Add ring" / `/cc ring new` creates the lowest free numeric ID 1–8, appends it, and selects its tab; a 9th is refused with "You already have 8 rings."
- [ ] AC6: Ring tabs show `Ring <ID>` and the slot-1 icon; D-pad, LB/RB (no wrap) and A move between and select tabs.
- [ ] AC7: The right panel shows 8 slots in spec 010 order with visible slot numbers; empty slots show an add marker.
- [ ] AC8: A on an empty slot opens the picker with Items (usable bag items, with counts) and Spells (known, non-passive) lists; entries already in the ring are disabled.
- [ ] AC9: Choosing an entry adds it via the same rules as `/cc ring add`, saves, rebuilds the ring and updates the macro icon per spec 009.
- [ ] AC10: Move: A picks up a filled slot, A on another filled slot swaps, A on an empty slot moves it to the end, B cancels with no change. `/cc ring <ID> move <from> <to>` moves with shifting.
- [ ] AC11: X removes the focused slice (later slices shift down); Clear ring empties the ring after a confirm.
- [ ] AC12: Delete ring (after confirm) and `/cc ring <ID> delete` remove the ring and delete this character's `CC Ring <ID>` macro; account macros are untouched.
- [ ] AC13: Rename (button text box and `/cc ring <ID> rename <NewID>`) validates the ID per spec 008, renames the character macro and its body, keeps action bar placement, and the ring opens and works under the new ID.
- [ ] AC14: Y / Place on action bar creates or updates the macro (spec 009 rules) and calls `GamepadActionBarEditFrame:BindMacro(index)`; when unavailable, not in controller mode, or it raises, the macro goes on the cursor with a message.
- [ ] AC15 (manual): after placing a ring with Y, using Blizzard's spellbook/macro bind, action bar edit mode and action bar slots in and out of combat shows no "Interface action failed", `ADDON_ACTION_BLOCKED` or Lua errors.
- [ ] AC16: The footer shows the prompts for the current focus/mode, with unusable prompts disabled, only in controller style.
- [ ] AC17: Tapping an empty ring's macro out of combat opens the editor on that ring; in combat it prints the empty-ring message.
- [ ] AC18 (manual, in combat too): with a ring open, LB/RB show the previous/next non-empty ring without wrap, the ring's name is visible, and the second tap uses the slot of the shown ring.
- [ ] AC19: Paging and B bindings are cleared whenever the ring closes (use, B, centered tap, auto-close).
- [ ] AC20: Unknown ring IDs in slash commands print "No ring named X. /cc ring list shows your rings."; `/cc ring list` without an ID lists all rings.
- [ ] AC21: The editor's bindings use only `SetOverrideBindingClick` on Couchcraft buttons (unit test: no calls into `GamepadMode`, binding manager or `SaveBindings`); the only Blizzard controller call is `BindMacro`.
- [ ] AC22: TOC version is 0.7.0; lint and busted pass with 0 pending.

## Open questions
(To verify in the export or in game during tasks; none block planning.)
- Does calling `GamepadActionBarEditFrame:BindMacro` from addon code taint Blizzard's controller
  UI on Forever (AC15)? Is `GamepadActionBarEditFrame` loaded on demand (needs
  `C_AddOns.LoadAddOn("Blizzard_GamepadActionBars")`?) or always present in controller mode?
- Can `SetBindingClick` from the ring snippet override `PADLSHOULDER`/`PADRSHOULDER` while
  Blizzard's gamepad bindings are active, as `PAD2` does (spec 008)?
- Does Forever show an OS/Steam on-screen keyboard when an EditBox gets focus in controller mode?
  If so, renaming works with just a controller (nice to have, not required).
- Exact shape of `C_SpellBook.GetSpellBookItemInfo` on Forever (passive flag, spell ID field).
