# Tasks for 011: Ring editor window and multiple rings
Spec: docs/specs/011-ring-editor.md

Sensitive areas:
- the secure ring snippets: paging, the "shown ring" used by the second tap, and retiring or
  reusing ring frames (T3);
- the registry that creates rings from saved data, including the upgrade path and the
  "no default ring" change (T4);
- deleting and renaming character macros and moving rings to new globals (T5);
- the editor's override bindings and its combat close (T7);
- the two Blizzard UI touchpoints: `GamepadActionBarEditFrame:BindMacro` with a `HookScript`,
  and closing the Settings panel from the "Edit rings" button (T10).

T1, T2, T6, T8 and T9 are pure logic, or insecure UI on top of APIs that already enforce the
combat and macro rules, so they're `Sensitive: no`.

Execution order: T1, T2, T3 (no dependencies between them) → T4 → T5 → T6 → T7 → T8, T9 →
T10.
- T1, T2 and T3 touch different Lua files. T2 adds a TOC line and T1/T3 don't, so they can run
  in parallel, one at a time in a single working tree.
- T8 and T9 both edit `Couchcraft/RingEditor.lua`, so run them one after the other (either
  order).

Release: the 0.7.0 bump and CHANGELOG entry (AC22's version part) are done by
`/build-ticket`'s release step after T10, as for specs 008 to 010. There's no task for them.

**TOC order when all tasks are done** (each task adds its own line in this position):
`… AHBuyConfirm.lua, RingMath.lua, RingData.lua, RingCommands.lua, RingEditorState.lua,
RingDisplay.lua, Ring.lua, Rings.lua, RingPicker.lua, RingEditor.lua, Settings.lua`.

`tests/static_spec.lua` counts the `Ring*.lua` files (6 now). Each task that adds one bumps
that number: T2 adds `RingEditorState.lua` (7), T7 adds `RingEditor.lua` (8) and T8 adds
`RingPicker.lua` (9). Every new `Ring*.lua` file also falls
under the existing bans: no `GamepadMode`, no wheel/radial wording outside RingDisplay's ART
table, and no `CouchcraftRing1` / `CC Ring 1` literals.

## Blizzard code on Forever (checked in the export)

Paths are under `/Applications/World of Warcraft/_forever_/BlizzardInterfaceCode/Interface/AddOns/`.
Read them to confirm. Never copy them into the repo.

| Spec item | What Forever has | File |
|---|---|---|
| `BindMacro` | `GamepadActionBarEditFrameMixin:BindMacro(macroIndex)`: `DisplayMacroAction`, `SetDisplayedActionPickupInfo(PickupMacro, macroIndex)`, `EnterBindingMode()` | `Blizzard_GamepadActionBars/ActionBarEditFrame.lua:418-422` |
| Binding mode | `EnterBindingMode` suspends the gamepad-focused frame (`GamepadMode.FrameControlsManager:SuspendFrame`), shows the frame with `ShowUIPanel(self)` and starts listening for buttons. `ExitBindingMode` hides it with `HideUIPanel(self)`. So the editor can watch `GamepadActionBarEditFrame` `OnHide` to come back | `ActionBarEditFrame.lua:340-381` |
| The frame | `<Frame name="GamepadActionBarEditFrame" parent="UIParent" … hidden="true" frameStrata="HIGH">` | `ActionBarEditFrame.xml:105` |
| Load on demand? | **No.** `Blizzard_GamepadActionBars.toc` has `DefaultState: enabled`, `AllowLoadGameType: camelot` and no `LoadOnDemand`, so the frame exists on Forever from login. This answers half of the spec's first open question. Still check for it at call time | `Blizzard_GamepadActionBars/Blizzard_GamepadActionBars.toc` |
| Blizzard's caller | The macro window calls `GamepadActionBarEditFrame:BindMacro(macroIndex)` from a gamepad context action | `Blizzard_MacroUI/Blizzard_MacroUI.lua:45-49` |
| Settings button | `CreateSettingsButtonInitializer(name, buttonText, buttonClick, tooltip, addSearchTags, …)`. **`addSearchTags` is asserted non-nil**, so pass `true` or `false` explicitly | `Blizzard_Settings_Shared/Blizzard_SettingControls.lua:1040-1052` |
| Closing Settings | `SettingsPanel` (a global, strata HIGH). `SettingsPanelMixin:Close` commits or shows a discard popup. Its `OnHide` runs `Flush`, `UpdateMicroButtons` and **`SaveBindings(...)`**. Any close Couchcraft triggers runs that `OnHide` in Couchcraft's call (see Questions) | `Blizzard_Settings_Shared/Blizzard_SettingsPanel.lua:224-239, 256-293`; `.xml:4` |
| Spellbook | `C_SpellBook.GetSpellBookItemInfo(slotIndex, spellBank)` → `SpellBookItemInfo` `{ actionID, spellID?, itemType, name, subName, iconID, isPassive, isOffSpec, skillLineIndex? }`. `GetSpellBookSkillLineInfo` → `{ name, iconID, itemIndexOffset, numSpellBookItems, isGuild, shouldHide, specID?, offSpecID? }`. Item slot indexes are `itemIndexOffset + 1 .. itemIndexOffset + numSpellBookItems`. `SecretArguments = "AllowedWhenUntainted"`. This answers the spec's last open question | `Blizzard_APIDocumentationGenerated/SpellBookDocumentation.lua:290-305, 1012-1041` |
| Bag slots | `C_Container.GetContainerItemInfo` → `ContainerItemInfo` `{ iconFileID, stackCount, …, itemID, itemName, hyperlink, … }` | `Blizzard_APIDocumentationGenerated/ContainerDocumentation.lua:766-782` |

Also confirm in the export during the tasks: `C_Item.GetItemSpell` and `C_Item.IsUsableItem`
(T8), `Enum.SpellBookSpellBank.Player` and `Enum.SpellBookItemType` (T8), and
`LOADING_SCREEN_ENABLED` (T7).

## What's there already (from the Records of specs 008 to 010)

- **Snippet rules** (008 T1/T5 and post-build): a snippet's text, comments included, must not
  contain the word `function` or any `{`/`}`. Only `self` can be a frame handle. Every other
  argument, `RunAttribute` extras included, is scrubbed to nil, so pass registration indexes
  and look rings up by header frameref `ring-<index>`. The stub scrubs the same way and raises
  on any handle method it doesn't emulate. Its restricted env omits `type`/`pairs`/`ipairs`/
  `newtable`. `SecureHandlerExecute` / `SetFrameRef` / `WrapScript` / `RegisterStateDriver` are
  blocked in combat in the stub.
- **Ring API** (008 T5/T6/T7):
  - `Ring.New(record)` refuses in combat, for an invalid record, or when the button or
    close-button global exists. It doesn't apply slices.
  - Instance: `SetSlices`, `Close`, `IsOpen`. Module: `SetEnabled`, `CloseAll`,
    `RefreshStickIndex`, `GetHeader`, `GetStickIndex`.
  - The ring frame is unnamed and protected. Its `OnShow`/`OnHide` end/start the camera hold
    (paging hides one frame and shows another, so check that the hold sequence still ends
    up released).
  - `RingDisplay` reads slices from the button attributes; `Update` is combat-safe, `Layout`
    refuses in combat.
- **Rings registry** (008 T7/T8, 009 T2):
  - `Rings.CREATABLE = { ["1"] = true }`, `Get`, `All`, `Record`, `CreateRing`, `MarkRebuild`,
    `IsAvailable`, `IsEnabled`, `IsWindowOpen`, `HandleCommand`.
  - Missing macro APIs don't turn rings off.
  - Macro helpers are local to `Rings.lua`: `HasMacroAPIs`, `FindCharacterMacro` (character
    indices `MAX_ACCOUNT_MACROS + 1 ..`), `FindAccountMacro` (read only), `WantedIcon`,
    `SyncMacroIcon`, `UpdateMacro`, `CreateCharacterMacro`, `Macro`.
  - A write counts only when it returns an index. Account macros are never written.
- **Stubs** (009 T2): `wow.InstallMacros()` gives the macro fakes, `wow.macroCalls` (with
  `kind = "delete"` for the `DeleteMacro` spy), `wow.cursor`, `FillCharacterMacros`.
  `C_Container` bag fakes come from `wow.bags`; items and spells from `wow.items` /
  `wow.spells`. `wow.PressKey(key)` follows override bindings. There's **no** EditBox frame
  type, no `CreateSettingsButtonInitializer`, no `SettingsPanel`, no `GamepadActionBarEditFrame`
  and no spellbook skill-line fakes yet.
- **Static checks**: `tests/static_spec.lua` checks the `Ring*.lua` count (a tripwire), the
  GamepadMode / wheel / radial bans, the `CouchcraftRing1` / `CC Ring 1` literal ban, and
  lists `Rings.ONLY_TEXT` among the "says ring" texts (T6 removes that constant). Spec 005's
  test bans the string `GameMenuFrame` (008 T7 deviation), so never write it.
- **Other LB/RB users**: `TabSwitch.lua` binds `PADLSHOULDER`/`PADRSHOULDER` with
  `SetOverrideBindingClick` (priority) while supported Blizzard windows are open. `AHBuyConfirm.lua`
  is the model for a private binding-owner frame with `SetOverrideBindingClick` /
  `ClearOverrideBindings`.
- **Open nits worth fixing while there** (optional): `MacroCounts`/`WrittenIndex` don't guard
  secret values (009); `RingDisplay` wheel placement is duplicated (010).

## Design decisions made here

1. **Global names for the editor use `CouchcraftRing_` + name**, e.g. `CouchcraftRing_Editor`,
   `CouchcraftRing_Editor_A`, `CouchcraftRing_PagePrev`. The spec's example
   `CouchcraftRingEditor` is exactly `RingData.Names("Editor").button`: a player's ring
   called `Editor` would collide with it. Ring IDs can't contain `_`, and 008 T5 already set
   `CouchcraftRing_<Name>` as the pattern for non-ring globals. See Questions.
2. **Paging (T3).**
   - Two shared secure buttons, `CouchcraftRing_PagePrev` and `CouchcraftRing_PageNext`, are
     wrapped by the header.
   - Out of combat, `Ring.SetPageOrder(rings)` writes `page-count` and `page-<i>` (a ring's
     registration index) on the header. The list holds non-empty, non-retired rings in list
     order.
   - The header also tracks:
     - `shown-index`: the ring whose frame is visible;
     - `opener-index`: the ring whose button opened the session.
   - Open (pre-click, closed path):
     - close everything;
     - show this ring's frame;
     - set `opener-index` = `shown-index` = this ring;
     - bind PAD2 to this ring's close button, and LB/RB to the page buttons.
   - Page snippet:
     - find `shown-index` in the order and step −1/+1 with no wrap. At an end, or when the shown
       ring isn't in the order, do nothing;
     - otherwise hide the shown frame (stick input off), show the target frame (stick input
       on), and set `shown-index`.
   - **One binding owner per open session.** PAD2, LB and RB must survive a page flip and be
     cleared by every close path (AC19). Own them on one handle that stays put during the
     session: the opener's frame kept logically open, or the header. Pick one and say which in
     the Record. Don't put them on a frame that paging hides unless the stub and the export
     show that bindings stay active there.
   - Second tap on the opener button: read the slot from the stick as today, but read
     `slice-<n>-type/value` and `slice-count` from the **shown** ring's button (via its header
     frameref), then copy them into the clicked button's own `type`/`item`/`spell`. A tap on any
     other ring's button while a session is open closes it and opens the tapped ring (spec 008
     "only one open"). That includes the ring currently paged to, if it isn't the opener.
3. **Retire and reuse (T3).**
   - `ring:Retire()` (out of combat):
     - closes the ring and clears its slices;
     - sets a `retired` attribute on its button, which the open path refuses;
     - takes it out of the page order;
     - keeps its registration index and header frameref.
   - `Ring.New(record)` may reuse a retired instance whose `names.button` is **exactly**
     `RingData.Names(record.id).button`. Globals are case-sensitive, so `food` and `Food` are
     different frames.
     - On reuse: rebind `record`/`id`/`key`, clear `retired`, update the display title. There's
       no new registration.
     - Any other existing global still makes `New` refuse.
4. **Rings = the first `RingData.MAX_RINGS` (8) usable records, in saved order, always.**
   - Init creates them.
   - "Add ring" is refused when there are 8 or more usable records (hidden ones count).
   - After a delete, the first hidden record (if any) is created at once. That way a later
     reload shows the same set, and a newly made ring never ends up hidden (see Questions).
   - `NextFreeID` looks at every usable record, hidden ones too, so a new ring never duplicates
     a hidden ID.
5. **One edit API for the slash commands and the editor** (in `Rings.lua`, T4/T5). Each call
   works out of combat only, saves into the record in place, rebuilds the ring, syncs the macro
   icon (spec 009), rebuilds the page order, notifies change listeners, and returns
   `ok, message`. The caller prints the message or shows it. The calls:
   - `Rings.Create()`;
   - `Rings.AddEntry(ring, kind, id)`: the same validation as `/cc ring add` after name
     resolution;
   - `Rings.RemoveSlot`, `Rings.MoveSlot(ring, from, to)` (shifting),
     `Rings.SwapSlots(ring, a, b)`, `Rings.ClearRing`;
   - `Rings.Delete(id)` and `Rings.Rename(id, newID)` (T5).
6. **The editor's logic is a pure state model** (`RingEditorState.lua`, T2), and the frame (T7)
   only draws it and runs its actions. The slot panel is a **4×2 grid**: slots 1–4 in the top
   row and 5–8 in the bottom row, each showing its number. Under the grid is one row of panel
   buttons: Clear ring, Delete ring, Rename, Place on action bar.
7. **Picker tabs on LB/RB** (LB = Items, RB = Spells, no wrap); X does nothing in the picker.
   The spec allows X or bumpers, not both (see Questions).
8. **Usable bag items = `C_Item.GetItemSpell(itemID) ~= nil`** (the item has a use effect).
   `IsUsableItem` reflects "usable right now", so it would hide potions on cooldown. An item
   whose data isn't cached gets a request and a placeholder row, and is re-checked on
   `GET_ITEM_INFO_RECEIVED` / `ITEM_DATA_LOAD_RESULT`.
9. **Y on the tab column** places the **focused** tab's ring (and selects it). On a slot or a
   panel button, it places the selected ring.
10. **Rings off:** the editor refuses with `Rings.OFF_TEXT = "Controller item rings are turned
    off. Turn them on in /cc settings."` (wording is the coder's choice; it must say why and
    where).

## T1: Add the multi-ring rules to RingData
- Depends on: none
- Files: Couchcraft/RingData.lua (edit), tests/ring_data_spec.lua (edit)
- Do:
  - `RingData.MAX_RINGS = 8`.
  - `RESERVED` gains `new`, `delete`, `rename`, `move`. (`RingCommands.Parse` reads RESERVED at
    call time, so `ring new` already parses as a subcommand and falls through to usage until
    T6.)
  - `RingData.NextFreeID(usable)`: the lowest `"1"`..`"8"` whose key isn't used by any record in
    `usable`, or nil when `#usable >= MAX_RINGS`.
  - `RingData.IsIDFree(usable, id, except)`: valid ID, and no record other than `except`
    has the same key. Renaming to a different case of the same ID (`food` → `Food`) is
    allowed.
  - `RingData.MoveSlice(record, from, to)`: removes slot `from` and inserts it at `to`; others
    shift. Both must be 1..N. Returns `ok, reason` (`"badslice"`), changing nothing on refusal.
  - `RingData.SwapSlices(record, a, b)`: same checks.
  - `RingData.RemoveRecord(rings, record)`: removes that exact table from `rings.list` (other
    entries, ignored ones included, keep their order). Returns true when it was found.
  - `RingData.Visible(usable)`: the first `MAX_RINGS` records (a new list).
  - Don't change `Normalize` here (T4 does, together with the registry tests that depend on
    it).
  - Update the header comment.
- Acceptance:
  - AC5 (rule part): `NextFreeID` gives `"1"` for none, `"2"` with `{1}`, `"1"` with
    `{2, Food}`, `"3"` with `{1, 2, 4}`, nil with 8 records; it never returns an ID used in any
    case (`{ "A" … }` doesn't matter, numbers only).
  - AC10 (rule part): `MoveSlice` 1→3 on `{a,b,c,d}` gives `{b,c,a,d}`, 4→1 gives `{d,a,b,c}`;
    `SwapSlices(1,3)` gives `{c,b,a}`. Out-of-range, non-integer and empty-ring calls are
    refused with nothing changed.
  - AC13 (rule part): `IsIDFree` refuses reserved words (including the four new ones), bad IDs
    and another record's ID in any case; accepts a case change of `except`'s own ID.
  - `RemoveRecord` keeps an ignored duplicate in place; `Visible` caps at 8.
- Tests: tests/ring_data_spec.lua, new blocks for each function, with garbage input never
  raising.
- Sensitive: no (pure rules; no saved-data behaviour changes until T4)
- Status: done
- Record:
  - Completed: 2026-11-27
  - Files: Couchcraft/RingData.lua (edit), tests/ring_data_spec.lua (edit)
  - Review rounds: 1 (approved first round; nits only)
  - Coder model: sonnet
  - Security: n/a (Sensitive: no)
  - Tests: ring_data_spec multi-ring rules block added, luacheck clean, busted 952 passing, 0 pending
  - Open nits: `tostring` not localized in RingData.lua:93; bad-index tests don't assert the refusal reason for reversed args / `{ slices = "x" }`; no test for a move to the last slot (1→4)
  - Unverified: none

## T2: Add RingEditorState: the editor's focus, modes, actions and footer prompts
- Depends on: none
- Files: Couchcraft/RingEditorState.lua (new), Couchcraft/Couchcraft.toc (edit: add after
  `RingCommands.lua`), tests/ring_editor_state_spec.lua (new), tests/static_spec.lua (edit: Ring
  file count 7)
- Do (pure: no WoW API calls, no frames; `ns.RingEditorState`):
  - `New()` returns a state with these fields:
    - `area`: `"tabs"` | `"slots"` | `"buttons"`;
    - `tab` (focused tab index), `selected` (selected ring index or nil), `slot`, `button`;
    - `mode`: `"browse"` | `"move"` | `"picker"` | `"confirm"`;
    - `held` (slot being moved), `pickerTab` (`"items"` | `"spells"`), `row`.
  - `Handle(state, key, ctx)`:
    - `key` is one of `UP DOWN LEFT RIGHT A B X Y LB RB`.
    - `ctx` = `{ ringCount, filled (slices in the selected ring), maxRings, rowCount,
      rowDisabled(i) }`.
    - It mutates the focus and returns an action table or nil. Actions: `selectTab(i)`,
      `createRing`, `openPicker(slot)`, `pickUp(slot)`, `swap(a, b)`, `moveToEnd(from)`,
      `cancelMove`, `remove(slot)`, `pressButton(name)` (`clear`/`delete`/`rename`/`place`),
      `place(ringIndex)`, `close`, `pickerAdd(row)`, `pickerTab(name)`, `closePicker`,
      `confirm`, `cancelConfirm`.
  - Rules: the spec's controller map table, plus design decisions 6, 7 and 9.
    - Tabs: 1..`ringCount`, then the Add ring tab at `ringCount + 1`. With no rings, only Add
      ring and no RIGHT.
    - Slots: D-pad on the 4×2 grid. DOWN from the bottom row goes to the buttons row, UP from
      the buttons goes back to the grid, and LEFT from column 1 goes to the tabs.
    - A on an empty slot gives `openPicker` with the **first empty slot**, or nothing when the
      ring is full. A on a filled slot gives `pickUp`.
    - Move mode: D-pad moves the target over all 8 slots. A on a filled target gives `swap`,
      on an empty target `moveToEnd`, on the held slot itself `cancelMove`. B gives
      `cancelMove`. Every other key does nothing.
    - LB/RB in browse give `selectTab` for the previous/next ring, with no wrap.
    - Picker: UP/DOWN move the row and skip nothing (disabled rows can be focused). A on a
      disabled row does nothing. LB/RB pick the picker tab, with no wrap. B gives
      `closePicker`.
    - Confirm: A gives `confirm`, B gives `cancelConfirm`, other keys do nothing.
    - Focus helpers the frame calls after a change: `SetSelected(state, i)`,
      `FocusSlot(state, n)`, `Clamp(state, ctx)` (after a delete, or a ring emptied by a
      slash command).
  - `Prompts(state, ctx)` returns footer items for the keys A, B, X, Y, LB, RB in that order:
    `{ label, enabled }` or nil. Unusable prompts are present with `enabled = false`, not
    removed (AC16). Examples:
    - X on an empty slot: "Remove", disabled.
    - LB on the first ring: disabled.
    - Y with no rings: disabled.
    - Labels are the coder's choice. They must be short.
- Acceptance:
  - AC6/AC10/AC11/AC16 (logic part), unit: every cell of the spec's controller map, for each
    mode, including the edges:
    - no wrap at the first/last ring;
    - LEFT from column 1 goes to the tabs;
    - an Add ring tab A gives `createRing`;
    - a full ring has no `openPicker`;
    - moving onto the held slot cancels;
    - B in each mode does the right thing.
  - `Prompts` returns six entries' worth of slots, with the disabled state right for each
    case above.
- Tests: tests/ring_editor_state_spec.lua; static_spec count bumped to 7.
- Sensitive: no (pure logic)
- Status: done
- Record:
  - Completed: 2026-11-27
  - Files: Couchcraft/RingEditorState.lua (new), Couchcraft/Couchcraft.toc (edit), tests/ring_editor_state_spec.lua (new), tests/static_spec.lua (edit: Ring file count 7)
  - Review rounds: 2 (r1: "Add ring" prompt enabled at the 8-ring cap and `maxRings` unused, fixed with a test; r2: approved)
  - Coder model: sonnet
  - Security: n/a (Sensitive: no)
  - Tests: ring_editor_state_spec added, luacheck clean, busted 1009 passing, 0 pending
  - Open nits: buttons row shows "Press" enabled for Clear on an empty ring; test gaps (tabs UP/DOWN keep selection, `FocusSlot` clamping, RIGHT from the Add ring tab)
  - Carry to T7: `Clamp` doesn't leave picker/confirm mode when the ring changes underneath (slash fills the ring while the picker is open; ring deleted/renamed while confirm is open). T7 owns this: store the target ring by ID when Clear/Delete/picker opens and drop to browse if it changed or is full. `Prompts` is a 1..6 array with nil holes (no `#`). A on Add ring at the cap still returns `createRing`; T7 prints "You already have 8 rings."
  - Unverified: none

## T3: Ring paging in secure code, the shown ring's slot on the second tap, retire/reuse
- Depends on: none
- Files: Couchcraft/Ring.lua (edit), Couchcraft/RingDisplay.lua (edit: ring title),
  tests/ring_spec.lua (edit), tests/ring_display_spec.lua (edit), tests/wow_stubs.lua (edit
  only if a handle method the snippets need isn't emulated; add it per the export's
  `RestrictedFrames.lua`, never by copying), tests/stubs_spec.lua (edit if the stub changes)
- Do:
  - **Paging** per design decision 2:
    - the page buttons are created with the header;
    - `Ring.PAGE_SNIPPET` (or two snippets) and the open/close snippet changes;
    - `Ring.SetPageOrder(rings)` (out of combat; false in combat) writes the order attributes.
      Empty and retired rings are left out;
    - every close path clears PAD2, LB and RB: use, B, a centered tap, the state driver,
      `CloseAll`, `SetSlices`, and opening another ring.
  - **Second tap** uses the shown ring's slots (decision 2). The `slice > n` guard (spec 010)
    uses the shown ring's `slice-count`.
  - **Retire / reuse** per design decision 3: `ring:Retire()` and `Ring.New` reuse.
    `Ring.IsRetired(ring)` or an `ring.retired` field, for the registry.
  - **Empty-ring tap** (spec rule "Opening the editor" 3), in `OnPostClick`:
    - not open, enabled, not blocked, not retired, `slice-count` 0;
    - out of combat → call `ns.RingEditor.Open(ring.id)` when `ns.RingEditor` exists (looked up
      at call time). Otherwise print the message;
    - in combat → print `"<display> is empty. Add items with /cc rings."`.

    The PostClick is insecure and runs after the secure click, so nothing protected happens
    there. The editor's own `Open` refuses in combat too.
  - **Title**: `RingDisplay` shows the ring's display name (`ring.names.display`, e.g.
    `Ring Food`) in a title font string on the ring frame's display, set at `Attach` and on
    reuse. Keep the center text as it is (spec 010 hint/entry name). The title is a plain
    unprotected font string.
  - Snippet text rules from "What's there already" apply. Update the Ring.lua header comment
    (paging, shown vs opener, retire/reuse, the page-button globals).
- Acceptance (unit, with the stubs; rings made with `Ring.New` + `SetSlices` +
  `SetPageOrder`):
  - AC18 (unit part):
    - three rings A (2 slices), B (empty), C (3 slices), order A, B, C. Open A, then RB shows C
      (B skipped), and RB again does nothing (no wrap). LB shows A, and LB again does nothing;
    - with C shown and the stick on slot 3, A's second tap records C's slot 3 action and
      closes;
    - the same in combat (`wow.inCombat = true` after setup) with no `wow.blocked`;
    - with C shown and the stick on a slot past C's count, nothing is used.
  - AC19: after each close path (use, B, centered tap, state driver `dead`, `CloseAll`,
    `SetSlices` while open, opening another ring), no PAD2/LB/RB override remains for any
    owner (`wow.overrideBindings`), and no ring frame is shown.
  - AC17 (tap part): an empty ring's tap out of combat calls a fake `ns.RingEditor.Open` with
    its ID, once per tap. In combat it prints the new message once, and `Open` isn't called.
  - Retire: a retired ring's tap opens nothing, prints nothing and doesn't call `Open`. It
    leaves the page order. `Ring.New` with the same exact ID reuses the instance (same button
    table, same `ring-index`, no new `ring-count`). A different-case ID creates new frames. A
    foreign global with a ring's name still makes `New` refuse.
  - Title shows `Ring <ID>`, and it updates on reuse.
  - The existing ring_spec and ring_display_spec tests pass (adapt only those whose bindings
    owner changed, and say so in the Record).
- Tests: tests/ring_spec.lua, tests/ring_display_spec.lua (title), stub tests if the stub
  changes.
- Sensitive: yes (secure frames and restricted snippets; bindings made from secure code in
  combat; a protected frame driven by Blizzard's action bar via `/click`)
- Status: done
- Record:
  - Completed: 2026-11-27
  - Files: Couchcraft/Ring.lua (edit), Couchcraft/RingDisplay.lua (edit), tests/ring_spec.lua (edit), tests/ring_display_spec.lua (edit)
  - Review rounds: 1 (code APPROVE, security PASS; nits only)
  - Coder model: opus (sensitive)
  - Security: PASS (no findings above low)
  - Tests: ring_spec paging/AC18/AC19/retire-reuse/page-order blocks added; existing binding tests moved to the header owner (`HeaderBinding`, `PAD2Bound` any owner), wrap count 4→6, empty text "/cc rings"; ring_display_spec title tests; luacheck clean, busted 1070 passing, 0 pending
  - Beyond the task (accepted in review): the header owns PAD2/LB/RB priority bindings; `SetSlices`/`Retire` rewrite the page order from the last `SetPageOrder` list; `SetSlices` closes the session when the ring is in it (`ring:IsInSession()`); the first `Ring.New` refuses if `CouchcraftRing_PagePrev`/`PageNext` is taken; a flip shows the target before hiding the old frame (no camera hold, `pendingClose` survives)
  - Open nits: `Retire` calls `RunClose` then `SetSlices({})`, a redundant close (Ring.lua:470-473)
  - Carry to T4: call `Ring.SetPageOrder(Rings.All())` after `CreateRing` too, including on reuse (a reused instance keeps its old page place until then); `CreateRing` must create the watcher frame only once per instance (check `ring.watcher`), since `New` may return a reused ring; `Rings.lua` still prints "... Add items with /cc ring add." in `/cc ring list` (T4/T6 should align it with "/cc rings")
  - Carry to T7: `Open` is called from a ring button's PostClick (possibly during a macro `/click` from Blizzard's gamepad bar) — must not call `ShowUIPanel`/`HideUIPanel`, touch `SettingsPanel` or Blizzard binding state on that path; `Open` must run `Ring.CloseAll` first (an empty-ring tap leaves another ring's session open)
  - Unverified: paging in combat with no blocked action and the camera still across a flip; header priority bindings on LB/RB winning over Blizzard's bumpers, TabSwitch and spec 004 tab indicators, and LB/RB normal after close; `while` loops in restricted snippets

## T4: Registry for several rings: no default ring, first 8 created, create and slot edits
- Depends on: T1, T3
- Files: Couchcraft/RingData.lua (edit: Normalize), Couchcraft/Rings.lua (edit),
  tests/rings_spec.lua (edit), tests/ring_data_spec.lua (edit), tests/ring_commands_spec.lua
  (edit: fixtures only, so existing `/cc ring` tests seed a saved ring `1`), tests/ring_spec.lua
  / tests/ring_display_spec.lua (edit: fixtures only, if they relied on the default ring)
- Do:
  - **RingData.Normalize** no longer appends ring `1`. Update the comment at
    `ns.CHAR_DB_DEFAULTS.rings`. The default stays `{ list = {} }`.
  - **Rings init**:
    - drop `CREATABLE`;
    - create `RingData.Visible(usable)` in saved order (design decision 4);
    - then `Ring.SetPageOrder(Rings.All())`.
  - Expose `Rings.WantedIcon(record)` (the spec 009 icon, for the tabs) and
    `Rings.OnChange(fn)` (change listeners, called after every successful edit; the editor
    uses it).
  - **Edit API** (design decision 5), each out of combat only; in combat they return
    `false, Rings.COMBAT_TEXT`:
    - `Rings.Create()`:
      - `NextFreeID`; nil means `false, "You already have 8 rings."`;
      - append `{ id, slices = {} }` to `ns.charDB.rings.list`;
      - `CreateRing`; returns `true, ring`. No macro.
    - `Rings.AddEntry(ring, kind, id)`: item IDs validated with `C_Item.GetItemInfoInstant`,
      spells must be known (the existing `ResolveItem`/`ResolveSpell` checks). Then
      `RingData.AddSlice`, with the existing refusal texts.
    - `Rings.RemoveSlot`, `Rings.MoveSlot`, `Rings.SwapSlots`, `Rings.ClearRing`.
    - After success: `Edited(ring)` (rebuild + `SyncMacroIcon`), `SetPageOrder`, listeners.
  - Make the `/cc ring add|remove|clear` handlers call these. The `/cc ring` parsing, default
    ID and texts stay as they are until T6. `Rings.ONLY_TEXT` stays for now. With the registry
    built from saved data, the "valid ID not in the registry" branch still prints it.
  - Update the Rings.lua header comment.
- Acceptance:
  - AC3 (data part): `LoadAndInit` with no saved data → `CouchcraftCharDB.rings.list` is
    empty and no `CouchcraftRing*` button exists.
  - AC4:
    - saved `{ 1 (3 slices), Food (2), FOOD (dup), Bad! }` → rings `1` and `Food` created in
      that order with their slices; the duplicate and the bad record are untouched in saved
      data;
    - ten valid saved records → the first 8 created, the last 2 untouched and not created;
    - a second `LoadAndInit` gives the same result.
  - AC5 (registry part):
    - `Create()` on `{1, Food}` makes `2`, appended to the saved list, with its button global
      and no `macroCalls`;
    - with 8 usable records → refused with the exact text, nothing saved;
    - in combat → refused, nothing saved.
  - AC9 (registry part): `AddEntry` with a valid item, a known spell, an unknown item, an
    unknown spell, a duplicate, and a 9th entry. Successes rebuild `slice-*` attributes and
    sync the macro icon (spec 009 AC5 behaviour); refusals save nothing.
  - AC10/AC11 (registry part):
    - `MoveSlot` and `SwapSlots` update saved slices and button attributes;
    - `RemoveSlot` shifts;
    - `ClearRing` empties;
    - each one updates the page order (filling an empty ring adds it, clearing removes it) and
      calls listeners once.
  - The existing spec 008/009/010 registry and command tests pass (fixtures seed ring `1`
    where they relied on the default).
- Tests: tests/rings_spec.lua (new blocks above), tests/ring_data_spec.lua (Normalize no longer
  adds ring 1, rewritten rather than deleted), fixture updates listed in Files.
- Sensitive: yes (SavedVariables: the default and load-time behaviour change for existing
  characters; edits rebuild secure attributes and the page order)
- Status: done
- Record:
  - Completed: 2026-11-27
  - Files: Couchcraft/RingData.lua (edit), Couchcraft/Rings.lua (edit), tests/rings_spec.lua (edit), tests/ring_data_spec.lua (edit), tests/ring_commands_spec.lua (edit)
  - Review rounds: 1 (code APPROVE with should-fix items deferred to T5/T6; security PASS)
  - Coder model: opus (sensitive)
  - Security: PASS (2 low: listeners without `pcall`; `Rings.Create` doesn't `pcall` `CreateRing`)
  - Tests: rings_spec "several rings (spec 011 T4)" block (AC3/4/5/9/10/11, reuse, watcher once); spec-008 tests in rings_spec/ring_data_spec rewritten for no default ring; ring_commands_spec "saved Food refused" split into unsaved-refused / saved-created; luacheck clean, busted 1100 passing, 0 pending
  - Beyond the task (accepted): `EmptyText` reuses `Ring.EMPTY_TEXT` ("/cc rings") for list/remove and API refusals
  - Open nits: `CreateAll`'s final `SetPageOrder` is redundant; `Changed` calls `SetPageOrder` after `SetSlices` already did; `ClearRing` on an empty ring succeeds and notifies (T9 may disable/refuse); no test makes a listener raise
  - Carry to T5: wrap `CreateRing` in `pcall` in `Rings.Create` (and for the hidden ring a delete brings in) and treat a raise like nil (`RemoveRecord`, return false) so a refusal saves nothing; reuse `EditRefusal`/`RingRefusal` for delete/rename
  - Carry to T6: `/cc ring <hidden 9th ID> ...` prints `UNAVAILABLE_TEXT` (Rings.lua:1084-1087); print a hidden-ring text instead (e.g. "Ring R9 isn't shown (only the first 8 rings are). Delete a ring to show it."); `ONLY_TEXT` is now wrong for any unsaved ID — remove as planned. Interim: a new character can't make a ring until T6/T7, so don't ship a build before then
  - Carry to T7: listeners run without `pcall` — the editor's `OnChange` listener must not raise (a raise suppresses the slash success message)
  - Unverified: upgrading a real v0.6.x character (ring 1 and its bar macro still work); other saved rings coming alive in game

## T5: Delete and rename rings, with their character macros and frames
- Depends on: T4
- Files: Couchcraft/Rings.lua (edit), tests/rings_spec.lua (edit), tests/ring_commands_spec.lua
  (edit only if shared macro helpers move), tests/wow_stubs.lua (edit only if `DeleteMacro` /
  `EditMacro` rename needs fidelity, e.g. re-sorting character macros by name after a rename
  and returning the new index)
- Do:
  - `Rings.Delete(id)`, out of combat only:
    - close the ring;
    - `ring:Retire()`;
    - `RingData.RemoveRecord`, which takes `macroIcon` with it;
    - remove it from the registry and `ordered`;
    - if macro APIs exist and `DeleteMacro` is a function, `FindCharacterMacro(names.macro)`.
      When found, `pcall(DeleteMacro, index)`, and only for an index in the character range.
      Account macros are never touched (spec 009);
    - create the first hidden record, if any (design decision 4);
    - `SetPageOrder`, then listeners.
    - Returns `true, "Deleted Ring X and its macro CC Ring X."`, or `"…Ring X. It had no
      macro."` (wording the coder's choice, built from `names`, never a `CC Ring 1` literal).
  - `Rings.Rename(id, newID)`, out of combat only:
    - `RingData.IsIDFree(usable, newID, record)`, else `false, RingData.ID_RULES_TEXT` or
      "There's already a ring named X.";
    - the same ID exactly → no-op success;
    - **macro name taken (user decision, spec Q6)**: before changing anything, when macro APIs
      exist, look for a character macro named `CC Ring <NewID>` (`FindCharacterMacro(newNames.macro)`).
      If one exists and its index isn't this ring's own macro (the index found for the old
      name; a case-only rename like `food` → `Food` may find the same macro), refuse with
      `Rings.RENAME_MACRO_TAKEN_TEXT(newID)`, e.g. "You already have a macro named CC Ring
      Food. Delete or rename it in /macro, then try again." (built from `names`, wording the
      coder's choice; it must name the macro). Nothing changes: no retire, no saved edit, no
      macro call. Without macro APIs the check is skipped. Account macros don't count (spec
      009: they're never touched, and the ring's macro is a character macro);
    - close; `ring:Retire()` (old globals idle);
    - set `record.id = newID`. `macroIcon` stays on the record, so it moves;
    - `Ring.New(record)` (may reuse idle frames), `SetSlices`, then swap the new instance into
      the registry at the same position in `ordered`;
    - macro: find the character macro by the **old** name and, if found, call
      `pcall(EditMacro, index, newNames.macro, nil, "/click " .. newNames.button)`. Count it as
      done only when it returns an index (spec 009 decision 4). On failure, report it in the
      message but keep the rename (the ring works; `/cc ring <new> macro` rebuilds the macro);
    - `SetPageOrder`, listeners.
  - Both return `false, Rings.COMBAT_TEXT` in combat with nothing changed.
  - If `Ring.New` fails during a rename (it shouldn't), restore `record.id`, un-retire the old
    ring and return false. Nothing half-done may stay saved.
  - Keep every macro write going through the existing helpers' rules (character range only,
    `WrittenIndex`).
- Acceptance (unit, `wow.InstallMacros()`):
  - AC12:
    - delete `Food` with a character `CC Ring Food` macro → its record is gone from the saved
      list, the registry has no `Food`, there's one `kind = "delete"` call for the character
      index, and no call touches an account index;
    - an account `CC Ring Food` stays unchanged;
    - without a character macro → no delete call;
    - with `DeleteMacro` missing → the ring is still deleted;
    - in combat → refused, nothing changed.
  - AC12 + design decision 4: with 9 saved rings, deleting one creates the 9th.
  - AC13:
    - rename `1` → `Food`: the record id is `Food` and `macroIcon` is kept. The character macro
      is renamed to `CC Ring Food` with body `/click CouchcraftRingFood` through one
      `EditMacro`, and its index changes as the stub re-sorts;
    - `CouchcraftRingFood` opens and uses slices (a `RunClickCommand` round trip);
    - `CouchcraftRing` + old ID is retired (its tap opens nothing);
    - renaming back to the old ID reuses the idle frames;
    - refusals: a reserved word, a bad ID, an existing ID in another case, combat. Each leaves
      the saved data deep-equal to before.
  - AC13 (macro name taken, user decision):
    - ring `1` with its character macro `CC Ring 1`, plus a hand-made character macro
      `CC Ring Food` → rename `1` → `Food` is refused with the taken text naming
      `CC Ring Food`; the record id stays `1`, saved data deep-equal, `CouchcraftRing1` still
      opens, no new `macroCalls`, `CouchcraftRingFood` not created;
    - the same with ring `1` having no macro → still refused;
    - only an **account** macro `CC Ring Food` → the rename goes ahead;
    - case-only rename `food` → `Food` where the found macro is the ring's own → goes ahead
      (one `EditMacro`);
    - macro APIs not installed → the check is skipped and the rename goes ahead.
  - The page order after a delete/rename lists the right registration indexes.
- Tests: tests/rings_spec.lua (delete/rename blocks).
- Sensitive: yes (deletes and edits the character macro that `/click`s a secure button; moves a
  ring to new secure globals; saved-data edits)
- Status: done
- Record:
  - Completed: 2026-11-27
  - Files: Couchcraft/Rings.lua (edit), tests/rings_spec.lua (edit), .luacheckrc (edit: whitelist `DeleteMacro`)
  - Review rounds: 1 (code APPROVE, nits only; security PASS)
  - Coder model: opus (sensitive)
  - Security: PASS (1 low: a failed `EditMacro` after a successful move leaves `CC Ring <Old>` clicking a retired button; player is told)
  - Tests: rings_spec "delete and rename (spec 011 T5)" block, 30 tests (AC12, AC13, 9th ring on delete, macro name taken, create/New raising); fixed a T4 test leak of `_G.CouchcraftRing2`; luacheck clean, busted 1130 passing, 0 pending
  - Beyond the task (accepted): `.luacheckrc` whitelists `DeleteMacro`; `SafeCreateRing` (pcall) used by `Create` and the hidden-ring create; `ShowVisible` also runs after rename (list re-sorted to saved order); a hidden ring that fails to create after a delete stays saved and hidden
  - Open nits: `Delete` removes only the first record when corrupt data holds a same-key duplicate (Rings.lua:1123); the delete message doesn't mention a hidden ring that failed to show (1135-1137); header comment says every edit syncs the macro icon (13-14); `ordered` comment still says "creation order" (81); `MoveToID` leaves a half-built instance if `Ring.New` raises after creating the global (1142, "can't happen"); listeners still run without `pcall`
  - Carry to T7: after a delete, `OnChange` gets only the deleted (retired) ring, not the hidden ring just created — the editor must re-read `Rings.All()` rather than rely on the argument; don't read through retired instances (their `record` may point at the renamed live record)
  - Unverified: `GetMacroIndexByName` case sensitivity on Forever; a macro renamed by `EditMacro` keeping its gamepad action bar slot; `DeleteMacro` on Forever out of combat and whether it empties bar slots; old ring's idle frames doing nothing after delete/rename

## T6: Slash commands for several rings
- Depends on: T5
- Files: Couchcraft/RingCommands.lua (edit), Couchcraft/Rings.lua (edit: `HandleCommand`),
  tests/ring_commands_spec.lua (edit), tests/static_spec.lua (edit: replace `ONLY_TEXT` in the
  "says ring" list), tests/core_spec.lua (edit only if the `ring` help line changes)
- Do:
  - **Parse**:
    - empty args → `{ ok = true, sub = "open" }`;
    - an omitted ID → `id = nil` (not `DEFAULT_ID`). The handler resolves it to the first
      ring in list order;
    - `help` still gives usage;
    - `new` takes no ID (`ring Food new` → usage);
    - `rename` and `move` keep their `rest`.
  - **UsageLines**: add `new`, `delete`, `rename <NewID>`, `move <from> <to>`, and a `/cc rings`
    line. `[id]` now "defaults to your first ring". Mention that `/cc ring` alone opens the
    editor.
  - **HandleCommand**:
    - `open` → `ns.RingEditor.Open()` when `ns.RingEditor` exists (looked up at call time),
      else usage. The editor (T7) does its own combat/off checks;
    - no rings and an ID-less command other than `new`/`open`/`list` → `Rings.NO_RINGS_TEXT =
      "You have no rings. Create one with /cc ring new or /cc rings."`;
    - unknown ID → `"No ring named X. /cc ring list shows your rings."` (typed ID escaped);
    - `list` without an ID → every visible ring with its slice count (no rings → the no-rings
      text). `list` with an ID → as today. Both work in combat;
    - `new` → `Rings.Create()` and print `"Created Ring N."` or the refusal;
    - `delete`, `rename <NewID>` (missing NewID → usage line), `move <from> <to>` (both
      integers 1..N, else a message naming the range) → the T4/T5 API, printing its message;
    - combat → `Rings.COMBAT_TEXT` for every edit, as today;
    - remove `Rings.ONLY_TEXT` and its branch.
  - The `ring` help string for `/cc help` becomes plural ("Manage your controller item
    rings (see /cc ring help)").
- Acceptance (unit):
  - AC20:
    - `ring Food list` and `ring Food add 123` with no `Food` print the unknown-ID text, with
      saved data unchanged;
    - `ring list` lists all rings with counts.
  - AC5: `ring new` twice → `1`, `2`; the 9th → refused.
  - AC10: `ring 1 move 1 3` shifts (check attributes); `move 0 3`, `move 1 9`, `move a b` are
    refused with nothing changed.
  - AC12/AC13: `ring Food delete` and `ring 1 rename Food` drive T5 and print its messages,
    including the macro-name-taken refusal (exact `RENAME_MACRO_TAKEN_TEXT` line, saved data
    unchanged).
  - Defaults: `ring add 123` with rings `{Food, 1}` adds to `Food`. With no rings it prints
    `NO_RINGS_TEXT`.
  - AC1 (slash part): `ring` with no args calls a fake `ns.RingEditor.Open`. `ring help` prints
    the usage, and an unknown subcommand still prints the usage.
  - Every refusal leaves saved data deep-equal; every edit refused in combat.
  - Existing AC23 (spec 008) parse tests are adapted where the default ID changed, not deleted.
- Tests: tests/ring_commands_spec.lua, tests/static_spec.lua.
- Sensitive: no (command parsing and text; every write goes through T4/T5's API, which holds the
  combat and macro rules)
- Status: done
- Record:
  - Completed: 2026-11-27
  - Files: Couchcraft/RingCommands.lua (edit), Couchcraft/Rings.lua (edit), tests/ring_commands_spec.lua (edit), tests/static_spec.lua (edit: ONLY_TEXT → NO_RINGS_TEXT)
  - Review rounds: 1 (APPROVE, nits only)
  - Coder model: sonnet
  - Security: n/a (Sensitive: no; reviewer found typed IDs validated before echo, `EscapeTyped` as defence in depth)
  - Tests: ring_commands_spec Parse tests adapted, "several rings (spec 011 T6)" block added; luacheck clean, busted 1154 passing, 0 pending
  - Open nits: move bad-range hint drops the ring ID (Rings.lua:1310, suggest `/cc ring [id] move <from> <to>`); ID-less `list` silently omits hidden rings (1365); hidden-ring text shown even when rings are unavailable (1454, check `IsAvailable()` first)
  - Carry to T7: register `/cc rings` (`ns.RegisterSlashCommand("rings", …)`) — help, `NO_RINGS_TEXT` and `EMPTY_TEXT` already point at it; `/cc ring` with no args calls `ns.RingEditor.Open()` (looked up at call time)
  - Unverified: none

## T7: The ring editor window: tabs, slots, focus, bindings, footer, open/close
- Depends on: T2, T4, T6
- Files: Couchcraft/RingEditor.lua (new), Couchcraft/Couchcraft.toc (edit: add after
  `Rings.lua`), Couchcraft/Rings.lua (edit: `SettingsChanged` closes the editor via
  `ns.RingEditor` at call time; `Rings.OFF_TEXT`), .luacheckrc (edit: any new read global,
  e.g. `tinsert` if used, each with a spec 011 comment), tests/ring_editor_spec.lua (new),
  tests/wow_stubs.lua (edit: whatever widget methods the window needs that the fake frame
  lacks), tests/stubs_spec.lua (edit), tests/static_spec.lua (edit: Ring file count 8)
- Do:
  - `ns.RingEditor` with `Open(id)`, `Close()`, `IsShown()`, `Refresh()`. Register `/cc rings`
    (`ns.RegisterSlashCommand("rings", …)`), which calls `Open()`.
  - **Window**:
    - an unprotected `CouchcraftRing_Editor` frame (design decision 1), centered, strata
      DIALOG;
    - Blizzard-style look from plain textures or atlases checked with `ControllerUI.HasAtlas`.
      **No Blizzard template** that writes controller state; plain `CreateFrame` with no
      template, or only `BackdropTemplate` if needed;
    - left column: ring tabs (`names.display` and the `Rings.WantedIcon` texture), then Add
      ring;
    - right panel: the 4×2 slot grid with visible numbers, icons and names (from
      `RingDisplay.EntryInfo`), and an "Add slice" plus on empty slots;
    - the four panel buttons;
    - the no-rings hint "Add a ring to get started.";
    - a focus highlight on the focused element (tab, slot, button);
    - a "held" look for the slice being moved.
  - **Footer**: `ControllerUI.NewFooter` with A, B, X, Y, LB, RB. It's drawn from
    `RingEditorState.Prompts` with `SetFooterPrompts` only when `ControllerUI.IsGamepadStyle()`;
    otherwise `HideFooter`.
  - **Bindings**:
    - a private owner frame plus named plain buttons (`CouchcraftRing_Editor_A`, `…_B`, `…_X`,
      `…_Y`, `…_LB`, `…_RB`, `…_Up`, `…_Down`, `…_Left`, `…_Right`);
    - `SetOverrideBindingClick(owner, true, key, name)` for PAD1, PAD2, PAD3, PAD4,
      PADLSHOULDER, PADRSHOULDER, PADDUP, PADDDOWN, PADDLEFT and PADDRIGHT, **only while shown
      and out of combat**. `ClearOverrideBindings(owner)` in the window's `OnHide`. Model it
      on `AHBuyConfirm.lua`.
    - Each button's click calls `Handle(key)` → `RingEditorState.Handle` → runs the action.
    - Nothing touches `GamepadMode`, the binding manager, `SetBinding`, `SetBindingClick` or
      `SaveBindings`.
  - **Mouse**: clicking a tab, slot or panel button moves focus there and acts like A.
  - **Open** (`Open(id)`):
    - in combat → print `Rings.COMBAT_TEXT`, open nothing;
    - rings off → `Rings.OFF_TEXT`;
    - rings unavailable → `Rings.UNAVAILABLE_TEXT`;
    - otherwise close any open ring (`Ring.CloseAll`), select `id`'s tab (or the first ring),
      show, bind.
  - **Close** on:
    - B at the top level;
    - Escape: add `"CouchcraftRing_Editor"` to `UISpecialFrames` once. The editor is
      unprotected, so Blizzard's Escape hiding it is fine. Spec 008 decision 8's "never" was
      about the protected ring frame; update Rings.lua's header comment that says
      Couchcraft never adds frames to it;
    - `PLAYER_REGEN_DISABLED`: hide at once. Hiding an unprotected frame is allowed in combat,
      and `ClearOverrideBindings` on Couchcraft's own owner is not protected. If the stub
      blocks it in combat, record the behaviour checked in the export;
    - `LOADING_SCREEN_ENABLED`;
    - the rings setting turned off (`Rings.SettingsChanged`).

    Every close drops move/picker/confirm state; nothing half-done is saved, because every edit
    only happens in a completed action.
  - **Actions wired here**:
    - `selectTab`, `createRing` (`Rings.Create`; on success select the new tab; on refusal
      show/print the message);
    - `pickUp` / `swap` / `moveToEnd` / `cancelMove` (`Rings.SwapSlots` /
      `Rings.MoveSlot(from, N)`; focus follows the slice);
    - `remove` (`Rings.RemoveSlot`);
    - `close`.

    Leave stubs that print nothing for these, wired by T8/T9/T10:
    - `openPicker`, `pressButton` (clear/delete/rename/place), `place`.
  - **Refresh**: on `Rings.OnChange` (slash edits while open), on `BAG_UPDATE_DELAYED` /
    `GET_ITEM_INFO_RECEIVED` for names and icons, and on `GAME_PAD_ACTIVE_CHANGED` for the
    footer. `RingEditorState.Clamp` keeps focus valid.
  - Header comment: the binding rules, combat, unprotected frame, the names.
- Acceptance (unit):
  - AC1:
    - `/cc rings` and `/cc ring` open the editor;
    - in combat → the combat text, no frame shown, no override set;
    - rings off → `OFF_TEXT`.
  - AC2: for B on the tabs, an Escape (fake: hide via `UISpecialFrames` lookup), entering
    combat, a loading screen and the setting turned off: the editor is hidden and
    `wow.overrideBindings` for its owner is empty.
  - AC3 (editor part): no rings → only the Add ring tab and the hint are shown.
  - AC5 (editor part): A on Add ring creates ring `1`, and its tab is selected and focused.
  - AC6: tabs show `Ring <ID>` and the icon (`wow.items[...]` icon for slot 1; the question
    mark for empty). PADDDOWN/PADDUP/A/PADLSHOULDER/PADRSHOULDER via `wow.PressKey` move and
    select with no wrap.
  - AC7: 8 slot widgets with the numbers 1–8 visible, in spec 010 order (slot 1 first), with
    filled ones showing icon and name and empty ones showing the plus.
  - AC10 (editor part):
    - PAD1 on slot 1, PADDRIGHT ×2, PAD1 → slots 1 and 3 swapped;
    - pick slot 2 and drop on an empty slot → moved to the end;
    - B while moving → saved slices unchanged.
  - AC11 (X part): PAD3 on slot 2 of three → two left, shifted.
  - AC16: with gamepad style the footer is shown with disabled prompts where `Prompts` says
    so; with `Mkb` style it's hidden.
  - AC21 (unit): during a whole session (open, every key, close), no `wow.bindingCalls`
    entry, no `GamepadMode` call, no `SaveBindings`/`SetBinding` call, and every
    `wow.overrideCalls` entry's owner is the editor's owner.
  - Mouse click on slot 3 acts like A.
  - Edge: a slash `clear` while the editor is open refreshes it and clamps focus.
- Tests: tests/ring_editor_spec.lua; stub additions with stub tests.
- Sensitive: yes (override bindings on controller keys, combat lockdown close, Escape via
  `UISpecialFrames`)
- Status: done
- Record:
  - Completed: 2026-11-27
  - Files: Couchcraft/RingEditor.lua (new), Couchcraft/Couchcraft.toc (edit), Couchcraft/Rings.lua (edit: OFF_TEXT, editor close on setting off), Couchcraft/AHBuyConfirm.lua (edit), .luacheckrc (edit: comments only), tests/ring_editor_spec.lua (new), tests/static_spec.lua (edit: Ring file count 8), tests/ring_spec.lua (edit), tests/ring_commands_spec.lua (edit), tests/ah_buy_confirm_spec.lua (edit)
  - Review rounds: 2 (r1: code — editor never re-took its keys (should-fix), tab focus could land on "Add ring" after an outside delete (nit), B close on press (nit); security PASS. r2: 0.2 s ownership poll via GetBindingAction, AHBuyConfirm poll yields while the editor is shown, Sync tab fix, B on AnyUp; code APPROVE, security PASS)
  - Coder model: opus (sensitive)
  - Security: PASS (1 low, pre-existing: Core event dispatch has no `pcall`, so an earlier `PLAYER_REGEN_DISABLED` handler's error could leave the editor open into combat with dead keys until combat ends)
  - Tests: ring_editor_spec (AC1/2/3/5/6/7/10/11/16/17/21, outside changes, key poll, Sync, B AnyUp); ah_buy_confirm_spec yield test; 4 tests in ring_spec/ring_commands_spec set `ns.RingEditor = nil` to keep the no-editor paths covered; luacheck clean, busted 1209 passing, 0 pending
  - Beyond the task (accepted): AHBuyConfirm.lua poll re-take skipped while the editor is shown (+test); ring_spec/ring_commands_spec edits above; `INPUT_DEVICE_INTERFACE_TRANSITION` registered via pcall
  - Open nits: item-info events trigger an uncoalesced full redraw; no tests for `Open` while already shown or a mouse click on a panel button; AHBuyConfirm's event-driven Bind still re-takes PAD1/PAD2 under the editor (editor re-takes within 0.2 s)
  - Carry to T8/T9: picker and confirm actions are silent stubs that keep the mode set (no highlight yet); draw these modes; mode target is tracked by record/key and drops to browse on outside changes
  - Carry to T10: the poll re-takes keys after Blizzard rebinds (e.g. after hiding SettingsPanel); Y/Place may also want AnyUp
  - Unverified: editor priority overrides beating Blizzard gamepad navigation and being re-taken after focus changes; B on release with no stray PAD2 to Blizzard; `UISpecialFrames` write causing no taint with Escape; font objects GameFontNormalLarge/HighlightSmall/NormalSmall/Highlight on Forever; layout sizes

## T8: The Add slice picker
- Depends on: T7
- Files: Couchcraft/RingPicker.lua (new), Couchcraft/Couchcraft.toc (edit: add after
  `Rings.lua`, before `RingEditor.lua`), Couchcraft/RingEditor.lua (edit: `openPicker`, picker
  mode drawing, picker actions), .luacheckrc (edit: `Enum` if not already allowed, any new
  global), tests/wow_stubs.lua (edit: `C_Container.GetContainerItemInfo`,
  `C_Item.GetItemSpell`, `C_Item.IsUsableItem` if used, `C_SpellBook.GetNumSpellBookSkillLines`
  / `GetSpellBookSkillLineInfo` / `GetSpellBookItemInfo` fakes from `wow.spellbook`),
  tests/stubs_spec.lua (edit: stub tests + export fidelity checks for the doc names in the
  table above), tests/ring_picker_spec.lua (new), tests/ring_editor_spec.lua (edit),
  tests/static_spec.lua (edit: Ring file count 9)
- Do:
  - `ns.RingPicker`, list building separated from drawing:
    - `RingPicker.Items()`:
      - scan bags `0..NUM_BAG_SLOTS` (reuse the Rings bag count rule; expose it if needed)
        with `C_Container.GetContainerItemInfo`;
      - one row per item ID with the summed `stackCount`, the icon and the name;
      - keep items with a use spell (design decision 8);
      - uncached → request, placeholder name/icon, re-check later;
      - secret values never compared;
      - sorted by name (placeholders last).
    - `RingPicker.Spells()`:
      - skill lines `1..GetNumSpellBookSkillLines()`, skipping `shouldHide` and off-spec lines;
      - items `itemIndexOffset + 1 .. + numSpellBookItems` in `Enum.SpellBookSpellBank.Player`;
      - keep `itemType` = spell, not `isPassive`, not `isOffSpec`, with a `spellID`;
      - one row per spell ID: `name`, `iconID`.

      Check the `Enum` names in the export, and resolve them at call time with safe fallbacks.
    - Each row is `{ kind, id, name, icon, count?, disabled }`, where `disabled` = already in
      the ring (kind + id).
    - Every API is read at call time; a missing one gives an empty list, with no error.
  - **Editor**:
    - `openPicker(slot)` (only out of combat; the ring must have room) shows the picker panel
      over the right side: the Items tab first, rows with icon/name/count, disabled rows dimmed,
      focus highlight, and simple scrolling to the focused row (row widgets reused; no
      Blizzard scroll templates);
    - `pickerAdd(row)` → `Rings.AddEntry(ring, kind, id)`. On success, close the picker and
      focus the slot it landed in (`#slices`). On refusal, show/print the message and keep the
      picker open;
    - `pickerTab`, `closePicker`.
    - Refresh an open picker on `BAG_UPDATE_DELAYED`, `SPELLS_CHANGED`,
      `GET_ITEM_INFO_RECEIVED` and `ITEM_DATA_LOAD_RESULT`, keeping the focused row by
      kind + id when it still exists.
- Acceptance (unit):
  - AC8:
    - bags with a potion (use spell, 2 stacks of 3 → count 6), a non-usable item, and an
      uncached usable item → two rows (one placeholder), the placeholder filled after
      `GET_ITEM_INFO_RECEIVED`;
    - a spellbook with an active spell, a passive, an off-spec spell, a flyout, and a hidden
      line → one spell row;
    - an entry already in the ring is disabled, and A on it does nothing;
    - a full ring → the picker doesn't open.
  - AC9: choosing a row adds it via `Rings.AddEntry` (saved, attributes rebuilt, macro icon
    synced when the macro exists), closes the picker and focuses the new slot.
  - Bag change while open: the list refreshes and the focus stays on the same item.
  - Missing `C_SpellBook` / `C_Container` → empty lists, no error.
  - LB/RB switch tabs with no wrap; the footer shows the picker prompts.
- Tests: tests/ring_picker_spec.lua (lists), tests/ring_editor_spec.lua (picker flow), stub
  tests.
- Sensitive: no (insecure UI; reads bag and spellbook data; adds go through T4's API)
- Status: done
- Record:
  - Completed: 2026-11-27
  - Files: Couchcraft/RingPicker.lua (new), Couchcraft/Couchcraft.toc (edit), Couchcraft/RingEditor.lua (edit), tests/wow_stubs.lua (edit: GetContainerItemInfo, GetItemSpell, C_SpellBook skill-line/item fakes, Enum SpellBook values), tests/ring_picker_spec.lua (new), tests/ring_editor_spec.lua (edit), tests/stubs_spec.lua (edit), tests/static_spec.lua (edit: Ring file count 9)
  - Review rounds: 1 (APPROVE, nits only)
  - Coder model: sonnet
  - Security: n/a (Sensitive: no; reviewer found nothing security-relevant)
  - Tests: ring_picker_spec (13), 20 picker-flow tests in ring_editor_spec (AC8/9/21, coalescing, mouse), stub + export-fidelity tests in stubs_spec; one T7 test now advances a frame after GET_ITEM_INFO_RECEIVED; luacheck clean, busted 1249 passing, 0 pending
  - Beyond the task (accepted): coalesced redraw via `C_Timer.After(0)` for bag/item/spell events (closes T7's redraw nit); SPELLS_CHANGED and ITEM_DATA_LOAD_RESULT registered via pcall
  - Open nits: placeholder (loading) rows can be picked and a never-loading item is re-requested every frame (RingPicker.lua:126-143; request once, disable loading rows); bag-count rule duplicated instead of exposing `Rings.BagCount` (RingPicker.lua:63-69); header comment on secret handling inaccurate and secret checks after comparisons in UsableLine/AddSpell (18, 113, 136, 167-174), secret test asserts row count only; stub `itemName` nil vs export Nilable=false; picker row name not width-limited (RingEditor.lua:701-705); confusing PADDDOWN step in ring_editor_spec.lua:749; macro icon sync not asserted on the picker path
  - Unverified: picker layout, sizes and fonts; `offSpecID` non-nil for off-spec lines on Forever; GetContainerItemInfo/GetItemSpell for uncached items; SPELLS_CHANGED/ITEM_DATA_LOAD_RESULT registration on Forever; GetItemSpell for bag items right after login

## T9: Clear ring, Delete ring and Rename in the editor
- Depends on: T7
- Files: Couchcraft/RingEditor.lua (edit), tests/ring_editor_spec.lua (edit),
  tests/wow_stubs.lua (edit: an `EditBox` frame type with `SetText`, `GetText`, `SetFocus`,
  `ClearFocus`, `HasFocus`, `SetMaxLetters`, `OnEnterPressed` / `OnEscapePressed` scripts),
  tests/stubs_spec.lua (edit)
- Do:
  - **Confirm**: a Couchcraft confirm panel inside the editor (not `StaticPopup`). It shows
    text, A = confirm, B = cancel, and the footer shows those two. Mouse buttons do the same.
    State mode `confirm` (T2).
    - Clear ring: "Remove every slice from Ring X?" → `Rings.ClearRing`.
    - Delete ring: names the ring and says its macro `CC Ring X` will be deleted, which
      empties any action bar slots holding it → `Rings.Delete`. Afterwards select the next
      ring (or the previous; or the no-rings view), with focus clamped.
  - **Rename**:
    - the button opens a small text box (`EditBox`, max 8 letters) prefilled with the ID;
    - Enter → `Rings.Rename`. On success, the tab updates and stays selected; on refusal the
      message shows and the box stays open;
    - Escape or B closes the box;
    - while the box has focus, the editor's override bindings stay as they are. Keyboard
      typing isn't affected; PAD bindings are controller keys.
  - Clear on an empty ring: the prompt is disabled and does nothing.
- Acceptance (unit):
  - AC11 (clear): Clear → confirm → B leaves the ring unchanged; Clear → confirm → A empties it
    (saved data and attributes).
  - AC12 (editor): Delete → confirm text names the ring and its macro; A deletes (T5
    behaviour, one `DeleteMacro` on the character index); B cancels with no change. Deleting
    the last ring shows the no-rings view.
  - AC13 (editor): Rename → type `Food` → Enter → the tab shows `Ring Food`, and the macro is
    renamed (T5). A bad ID shows `ID_RULES_TEXT` and keeps the box. A taken macro name
    (hand-made character `CC Ring Food`) shows the T5 taken text, keeps the box open and the
    tab still says `Ring 1`.
  - Entering combat with the confirm or the rename box open closes everything with nothing
    saved.
- Tests: tests/ring_editor_spec.lua, EditBox stub tests.
- Sensitive: no (insecure UI; delete/rename/clear go through T4/T5's API)
- Status: done
- Record:
  - Completed: 2026-11-27
  - Files: Couchcraft/RingEditor.lua (edit), Couchcraft/RingEditorState.lua (edit), tests/wow_stubs.lua (edit: EditBox stub), tests/ring_editor_spec.lua (edit), tests/ring_editor_state_spec.lua (edit), tests/stubs_spec.lua (edit)
  - Review rounds: 2 (r1: footer A prompt enabled for Clear on an empty ring (should-fix), refusal text kept while typing and untrimmed names (nits); r2: ButtonsKey/BrowsePrompts handle `filled == 0`, OnTextChanged clears on user input, name trimmed; APPROVE)
  - Coder model: sonnet
  - Security: n/a (Sensitive: no; reviewer confirmed typed rename text is validated before any echo)
  - Tests: ring_editor_spec "Clear, Delete and Rename (T9, AC11, AC12, AC13)" block; RingEditorState empty-Clear test; EditBox stub tests; one T7 confirm test adapted (ring 1 needs a slice); luacheck clean, busted 1274 passing, 0 pending
  - Beyond the task (accepted): RingEditorState.lua edited for the empty-Clear prompt (carried T2 nit, closed); rename is a flag in RingEditor.lua rather than a state mode
  - Open nits: Delete confirm always says the macro will be deleted, even with no macro (RingEditor.lua:411-417); Clear succeeds silently while Delete/Rename print; rename refusal shown in the panel only (no chat print)
  - Unverified: Escape in a focused rename box closes only the box; PAD1/PAD2 overrides reaching the editor while the EditBox has keyboard focus; EditBox engine behaviors (autofocus default, focus lost on hide, SetText needs a font); `SetFontObject("GameFontHighlight")`; confirm panel layout and delete-text wrapping; on-screen keyboard for the rename box

## T10: Place on action bar (BindMacro), the "Edit rings" settings button, AC21 static checks
- Depends on: T7 (T8 and T9 should be done first so the editor file is stable)
- Files: Couchcraft/Rings.lua (edit: split `Macro(ring)` into `Rings.EnsureMacro(ring)`, which
  returns the index or nil plus a message, used by `/cc ring macro` and the editor),
  Couchcraft/RingEditor.lua (edit: `place` and the Place button), Couchcraft/Settings.lua
  (edit: "Edit rings" button), .luacheckrc (edit: `GamepadActionBarEditFrame`,
  `CreateSettingsButtonInitializer`, `SettingsPanel`, `HideUIPanel`, each with a spec 011
  comment), tests/wow_stubs.lua (edit: a fake `GamepadActionBarEditFrame` with `BindMacro`
  recorder, `IsShown`, `HookScript`, and a way to simulate binding mode show/hide;
  `CreateSettingsButtonInitializer` in `InstallSettings`; a fake `SettingsPanel`),
  tests/stubs_spec.lua (edit: stub tests + export fidelity checks: `ActionBarEditFrame.lua`
  contains `function GamepadActionBarEditFrameMixin:BindMacro(macroIndex)`,
  `ActionBarEditFrame.xml` contains `name="GamepadActionBarEditFrame"`,
  `Blizzard_SettingControls.lua` contains `function CreateSettingsButtonInitializer(`),
  tests/ring_editor_spec.lua (edit), tests/ring_commands_spec.lua (edit: `/cc ring macro`
  unchanged output), tests/settings_spec.lua (edit), tests/static_spec.lua (edit)
- Do:
  - **Rings.EnsureMacro(ring)**: the spec 009 create/update logic (icon rules, slots-full and
    failed texts, old-account-macro line). `/cc ring macro` = `EnsureMacro` + `PickupMacro` +
    the cursor line, with the same output as today.
  - **Place** (Y or the button; out of combat only, else `COMBAT_TEXT`), with the selected or
    focused ring per design decision 9:
    1. `EnsureMacro`. With no index, show/print its message and stop (spec 009 messages).
    2. If `ControllerUI.IsGamepadStyle()` and `GamepadActionBarEditFrame` is a table with a
       `BindMacro` function, then:
       - hide the editor first (this clears its bindings, so Blizzard's binding mode gets the
         face buttons);
       - mark "waiting for binding mode";
       - `pcall(GamepadActionBarEditFrame.BindMacro, GamepadActionBarEditFrame, index)`.

       On an error: clear waiting, re-show the editor, and use the fallback.
    3. Fallback (no frame/method, not gamepad style, or it raised): `PickupMacro(index)` and
       print `"Place the macro on an action bar slot."`.
    4. **Coming back**: once, at first use, `GamepadActionBarEditFrame:HookScript("OnHide",
       fn)`. It's a read-only hook: `fn` only re-opens Couchcraft's editor, when waiting and
       out of combat, on the same ring. `PLAYER_REGEN_DISABLED` clears waiting. If the frame
       never showed (`IsShown()` false right after the call, no error), re-show the editor at
       once.
    5. The call is the spec's one approved exception to the "never write into Blizzard's
       controller state" rule. Say so in the RingEditor header comment, and name AC15 as its
       gate. If AC15 fails in game, the follow-up switches Y to the fallback permanently and
       the spec records it. That decision goes into this file's Record.
  - **Settings "Edit rings" button**:
    - `CreateSettingsButtonInitializer("Ring editor", "Edit rings", OnEditRings, tooltip,
      false)`, added with `layout:AddInitializer` after the rings checkbox. Only when
      `HasRings()` and `ns.RingEditor` exist and the function exists; otherwise left out and
      the page still registers (follow the file's argument-check rules: never a function
      value as a setting value; the click callback is a plain function);
    - `OnEditRings`:
      - in combat → `COMBAT_TEXT`;
      - otherwise, if `SettingsPanel` is shown, `HideUIPanel(SettingsPanel)` (see Questions;
        this runs Blizzard's OnHide in Couchcraft's call);
      - then `RingEditor.Open()`.
    - Update Settings.lua's header comment for the new callback.
  - **Static checks (tests/static_spec.lua)**, AC21:
    - across `Couchcraft/`, `GamepadActionBarEditFrame` appears only in `RingEditor.lua`, and
      only as `GamepadActionBarEditFrame.BindMacro`, `:HookScript("OnHide"`, `:IsShown(` or a
      type check. Implement it by stripping those allowed forms and asserting none remain;
    - no file contains `SaveBindings`, `SetBinding(` or `SetBindingClick(` outside `Ring.lua`'s
      snippets, or `GamepadMode`. TabSwitch's existing read-only use stays allowed: keep the
      current rule shape and add the new words;
    - `SettingsPanel` appears only in `Settings.lua`.
- Acceptance (unit):
  - AC14:
    - gamepad style + fake frame: Y → `EnsureMacro` creates `CC Ring 1`, the editor hides with
      its bindings cleared, `BindMacro` is recorded with the character index, and `wow.cursor`
      is nil. The fake frame's OnHide → the editor re-shows on the same ring with its bindings
      back;
    - `Mkb` style → `wow.cursor` is the macro and the chat line;
    - frame missing → fallback;
    - `BindMacro` raising → fallback, editor shown, no Lua error;
    - slots full → the spec 009 text, no `BindMacro`, no cursor;
    - in combat → refused;
    - combat starting while waiting → the editor doesn't come back at the OnHide.
  - AC1 (settings part):
    - the page registers the button after the rings checkbox (`settings_spec`), and clicking it
      opens the editor;
    - with a fake shown `SettingsPanel`, it's hidden first;
    - in combat → the combat text, nothing opened;
    - without `CreateSettingsButtonInitializer` → no button, the page still registers.
  - AC21 (static + unit): the static rules above. Plus a whole editor session with Place, in
    which the only call into a Blizzard controller frame is `BindMacro`.
  - `/cc ring macro` output unchanged (existing spec 009 tests pass untouched).
- Tests: tests/ring_editor_spec.lua, tests/settings_spec.lua, tests/static_spec.lua,
  tests/stubs_spec.lua, tests/ring_commands_spec.lua (no regressions).
- Sensitive: yes (calls into Blizzard's gamepad action bar edit frame, the approved
  controller-state exception; a `HookScript` on a Blizzard frame; hides Blizzard's Settings
  panel; macro creation)
- Status: done
- Record:
  - Completed: 2026-11-27
  - Files: Couchcraft/Rings.lua (edit: `Rings.EnsureMacro`), Couchcraft/RingEditor.lua (edit), Couchcraft/Settings.lua (edit), .luacheckrc (edit: CreateSettingsButtonInitializer, GamepadActionBarEditFrame, HideUIPanel, SettingsPanel), tests/wow_stubs.lua (edit: action bar edit frame, HideUIPanel, SettingsPanel, CreateSettingsButtonInitializer, `wow.ReleaseKey`), tests/stubs_spec.lua (edit), tests/ring_editor_spec.lua (edit), tests/settings_spec.lua (edit), tests/static_spec.lua (edit), tests/ring_commands_spec.lua (edit)
  - Review rounds: 2 (r1: code — BLOCKER: the release of the key that ends binding mode hit the editor's B/Y after it came back (B closed it, Y re-placed); should-fix: hiding SettingsPanel dropped unapplied Options changes; security PASS with lows: static allow-list let an assignment through, partial BindMacro failure could leave two modes active. r2: B/Y act on release only after a seen press (cleared in OnShow/OnHide), "Apply or cancel your Options changes first." refusal, allow-list tightened with assignment/index checks, wait kept when the frame shows after a raise; code APPROVE, security PASS)
  - Coder model: opus (sensitive; round 1 interrupted by a usage limit before any edit and resumed)
  - Security: PASS (the accepted medium — BindMacro taint — was confirmed in game and removed by the fix round below; fix round: PASS, no findings)
  - Tests: 20+ Place tests and release-guard tests in ring_editor_spec; 9+ Edit rings tests in settings_spec (incl. unapplied refusal); AC21 static rules with self-tests; EnsureMacro tests in ring_commands_spec; stub export checks; spec 005 AC10 test now allows `SettingsPanel` in Settings.lua only, registration counts 6→7 / 5→6; luacheck clean, busted 1334 passing, 0 pending
  - Beyond the task (accepted): editor comes back on the next frame (not inside OnHide); binding→edit mode switch keeps waiting; cursor fallback if the OnHide hook can't be set; Y on release
  - Open nits: fake edit frame's recording metatable forwards only `__index`; A on the Place button still acts on press
  - Fix round (2026-11-27, after in-game test): AC15 FAILED in game — placing via `BindMacro` worked, but Escape afterwards gave "Couchcraft has been blocked from an action only available to the Blizzard UI" (Blizzard's binding-mode exit ran tainted). User decision: Place only puts the macro on the cursor (`EnsureMacro` → `PickupMacro` → "Place the macro on an action bar slot.", editor stays open); a Couchcraft slot picker (`PlaceAction`) is deferred to a later spec. Removed BindWithBlizzard, the OnHide hook, placeWaiting/ComeBack/IsPlaceWaiting, the fake edit frame and its stub tests, and the `.luacheckrc` entry; static_spec now bans `GamepadActionBarEditFrame` everywhere. Spec AC14/AC15/AC21, test plan sections C and H, CLAUDE.md and CHANGELOG updated. Coder: opus; code APPROVE (nits: `ReleaseKey` doc comment mentions binding mode, `PLACE_FALLBACK_TEXT` name, Y release comment, optional `BindMacro` literal ban); security PASS. luacheck clean, busted 1316 passing, 0 pending.
  - Unverified: AC15 rerun with the cursor flow (test plan section C: Place, drop on a slot, Escape, then bags/loot/radial/flyout/action bars in and out of combat with no blocked message); Edit rings from Options (no errors, settings and key bindings still save; "Apply or cancel" message with pending Apply changes); the settings button's look

## Gaps
None. Mapping:
- AC1 → T6 (`/cc ring`), T7 (`/cc rings`, combat/off refusals), T10 (settings button)
- AC2 → T7
- AC3 → T4 (default), T7 (editor view)
- AC4 → T4
- AC5 → T1 (`NextFreeID`), T4 (`Create`), T6 (`/cc ring new`), T7 (Add ring tab)
- AC6 → T2 (navigation), T7 (tabs, icons, keys)
- AC7 → T7
- AC8 → T8
- AC9 → T4 (`AddEntry`), T8 (picker add)
- AC10 → T1 (move/swap rules), T2 (move mode), T4 (API), T6 (`move`), T7 (editor move)
- AC11 → T2, T4, T7 (X remove), T9 (Clear + confirm)
- AC12 → T5 (delete + macro), T6 (slash), T9 (button + confirm)
- AC13 → T1 (ID rule), T5 (rename + macro + frames + taken-macro refusal), T6 (slash), T9
  (text box); in-game for "keeps action bar placement"
- AC14 → T10
- AC15 → manual only (addon-tester's plan; T10 records the result and the fallback decision)
- AC16 → T2 (prompts), T7 (footer), T8/T9 (picker and confirm prompts)
- AC17 → T3 (tap → editor / combat message), T7 (`Open(id)` selects that ring)
- AC18 → T3 (unit, in and out of combat), T4/T5 (page order rebuilt), manual in game
- AC19 → T3
- AC20 → T6
- AC21 → T7 (unit: bindings only on Couchcraft's owner), T10 (static + `BindMacro` only)
- AC22 → every task (lint, busted with the export, 0 pending); version 0.7.0 by
  `/build-ticket`'s release step

## Questions for the user
None open. All were answered by the user and are recorded in the spec:
1. **Editor global names** (decision 1): accepted. `CouchcraftRing_Editor…`, because the spec's
   example `CouchcraftRingEditor` equals the button name of a ring with ID `Editor`.
2. **Closing the Settings panel**: accepted. T10 does `HideUIPanel(SettingsPanel)`. Blizzard's
   `SettingsPanel` OnHide (which calls `SaveBindings`) then runs inside Couchcraft's call, so
   AC21's "no SaveBindings" check covers Couchcraft's own code only. The in-game check adds:
   Edit rings from Options, then key bindings and gamepad settings still save without errors.
3. **Picker tabs on LB/RB** (decision 7): accepted.
4. **More than 8 saved rings** (decision 4): accepted. After a delete, the first hidden ring is
   created at once.
5. **Usable items** (decision 8): accepted. `GetItemSpell` only.
6. **Rename onto an existing macro name**: changed by the user. The rename is **refused** when
   this character already has a macro named `CC Ring <NewID>` that isn't this ring's own. A
   message is printed, the old name is kept, and nothing changes (T5, with T6/T9 showing the
   message).
7. **Tapping the paged-to ring's own macro** (decision 2): accepted. The session closes and that
   ring opens fresh.

## Unverified on Forever (for addon-tester's in-game plan)
- AC15: `BindMacro` from addon code causes no taint: spellbook, macro window, action bar edit
  mode, combat, action bar use. Record whether binding mode suspends anything visible.
- `GamepadActionBarEditFrame` hides through `HideUIPanel` when binding ends or is cancelled, so
  the `OnHide` hook brings the editor back in both cases.
- `SetBindingClick` from the snippet takes `PADLSHOULDER`/`PADRSHOULDER` over Blizzard's
  gamepad bumpers and TabSwitch (spec's second open question). LB/RB work normally after a
  close.
- Override bindings on PAD1–4, the D-pad and the bumpers beat Blizzard's gamepad UI navigation
  while the editor is shown, and are gone after it closes (B, Escape, combat).
- Paging hides one protected ring frame and shows another in combat with no blocked action;
  the camera stays still across a flip.
- Hiding the Settings panel from the Edit rings button: no errors, settings and bindings saved
  (Question 2).
- An OS/Steam on-screen keyboard when the rename box takes focus in controller mode (nice to
  have; record it).
- Renamed macros keep their action bar slots (`EditMacro` with a new name), and a deleted ring's
  macro empties its slots.
- Rename refusal (Question 6): with a hand-made character macro `CC Ring Food` in `/macro`,
  renaming ring `1` to `Food` (button and `/cc ring 1 rename Food`) prints the taken message,
  keeps `Ring 1` and its macro on the bar working, and leaves both macros unchanged. An
  account-wide `CC Ring Food` doesn't block it. Also record whether macro-name matching in game
  is case-sensitive (a case-only rename like `food` → `Food` must still work).
- `C_Item.GetItemSpell` for bag consumables right after login (may need the item cached).
