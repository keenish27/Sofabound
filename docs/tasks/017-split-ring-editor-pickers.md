# Tasks for 017: Split the ring editor's pickers out of RingEditor.lua
Spec: docs/specs/017-split-ring-editor-pickers.md

Two tasks. Order: T1 → T2 (both edit `Couchcraft/RingEditor.lua`, the TOC, the TOC-order test and
the Ring file count, so they can't run in parallel).

- T1: Add the shared private table, move the Add slice picker into `RingEditorAddPicker.lua`, add
  the 200-local guard test plus the frame-name and public-API snapshot tests. Sensitive: no.
- T2: Move the Place on action bar slot picker (`Bar.*`, `Place`, `PlaceTarget`) into
  `RingEditorPlace.lua` as plain file locals, finish the header split, measure the headroom.
  Sensitive: yes.

T1 goes first because the Add picker holds most of the file's top-level locals (about 35:
`pickerRows`…`pickerNote`, every `PICKER_*` constant, the tab art constants, `RebuildPickerRows`,
`DrawPicker`, `NewPicker`, …), while the place code is mostly fields of the one `Bar` table. Moving
the Add picker first gives the headroom the guard test needs, so the guard test can land in T1 and
then protects T2.

Release: no version bump and no CHANGELOG entry (spec: stays 0.7.5, AC8). `/build-ticket`'s release
step should be skipped for this spec.

## Design decisions (planner's choice, per spec Behavior 4 and 6)

- **TOC order:** `RingBarPicker.lua`, `RingEditor.lua`, `RingEditorAddPicker.lua`,
  `RingEditorPlace.lua`, `Settings.lua`. `RingEditor.lua` loads first and creates `ns.RingEditor` and
  the private table; the two new files, at load time, only add functions and constants to those two
  tables. Everything RingEditor.lua calls in the new files is called at run time (first
  `RingEditor.Open`, `Draw`, events, actions), never at its own load time, so nothing needs a module
  that hasn't loaded yet. Events stay registered in RingEditor.lua (same handlers, same coalescing).
- **Private table:** `ns.RingEditorInternal` (written `local Internal = ns.RingEditorInternal` or a
  short name of the coder's choice at the top of each of the three files; one local per file).
  Created in RingEditor.lua. Only the three editor files and the spec 017 tests read it.
  - **Mutable editor values must never be copied at load time.** `state` is replaced in
    `RingEditor.Open` (`state = RingEditorState.New()`), `frame`/`confirmPanel` are created on first
    open, and `modeRecord`/`modeKey`/`confirmKind`/`renaming` change all the time. The new files read
    them through accessors or fields on the private table at call time (e.g. `Internal.State()`,
    `Internal.Frame()`, `Internal.ModeTarget()` → record, key), never as their own file locals.
  - Shared helpers go on the table as functions (`LiveRings`, `SelectedRing`, `SliceCount`, `Sync`,
    `ToBrowse`, `SetModeTarget`, `Print`, `Context`, `RunAction`, `HideRightPanel`, `NewArt`,
    `NewFocus`, `NewCell`, `SetColor`, plus the layout and colour values the pickers use: `WIDTH`,
    `GRID_X`, `GRID_Y`, `CELL_COLOR`, `HOVER_COLOR`, `SELECTED_COLOR`). Already-public ones
    (`RingEditor.SetArt`, `RingEditor.NewFromTemplate`, `RingEditor.ROW_HOVER_ATLAS`,
    `RingEditor.FOCUS_ROW_ATLAS`, `RingEditor.Handle`, `RingEditor.Refresh`) are used through
    `ns.RingEditor`, not duplicated.
  - `ACTIONS` is shared (`Internal.ACTIONS`): each new file registers its own action handlers into it
    at load time (`openPicker`, `pickerAdd`, `pickerTab`, `closePicker` in T1; `place`, `placeSlot`,
    `placeConfirmed`, `placeAsk`, `placeCancel`, `placeAlready`, `removeSlot`, `placePage`,
    `closePlace` in T2). Keep the `ACTIONS["placeCancel"] = function` form: tests/ah_buy_confirm_spec.lua
    bans the text `Cancel(` in every TOC file.
  - Upvalues (Lua 5.1 max 60 per function): functions in the new files read shared values as
    `Internal.x` / `ns.RingEditor.x` at call time rather than capturing each as its own local.
- **Public API (AC6):** every `RingEditor.*` field of 0.7.5 stays on `ns.RingEditor` after the whole
  addon has loaded. Fields that belong to a moved picker are assigned in its new file on
  `ns.RingEditor`: `NO_ITEMS_TEXT`, `NO_SPELLS_TEXT`, `EMPTY_TEXTS`, `PICKER_TAB_LABELS`,
  `PICKER_TITLE`, `PICKER_TAB_TEMPLATE`, `SelectPickerTab` (T1); `MACRO_GONE_TEXT` (T2). This keeps
  the literal text `PICKER_` out of RingEditor.lua entirely (strictest reading of AC2).
  Everything else (`Open`, `Close`, `Handle`, `Refresh`, `IsShown`, `IsRenaming`, `GetFrame`,
  `GetOwner`, `GetState`, `GetWidgets`, `ConfirmText`, `SetArt`, `NewFromTemplate`, `BINDINGS`,
  `BUTTON_*`, art/template constants, `NAME`, `TITLE`, `HINT_TEXT`, `ADD_RING_TEXT`,
  `CONFIRM_LABEL`, `CANCEL_LABEL`, `RENAME_LABEL`, `POLL_INTERVAL`, `FALLBACK_PORTRAIT_ICON`, …) stays in
  RingEditor.lua. `GetWidgets()` keeps returning `picker` and `barPicker` (read from the new files
  through the private table).

## What's there already (0.7.5, from specs 011, 013, 015, 016)

- `Couchcraft/RingEditor.lua` (1925 lines; about 5 top-level locals of headroom, spec Goal and spec
  016 T5 Record). Add slice picker code: header lines 20-28; constants 214-225 (`PICKER_TAB_TEMPLATE`,
  `TAB_TEXT_Y_*`, `TAB_FONT_*`) and 264-275 (`PICKER_*`); state 288-291; `PickerRowDisabled` 342;
  `VisibleRows`/`RebuildPickerRows` 413-438; `ScrollToFocus`, `DrawPickerRow`,
  `SetPickerTabSelected`, `DrawPicker` 613-675; picker actions 891-927; `RingEditor.SelectPickerTab`
  1179-1188; `OnPickerRowClick` 1216-1222; `PICKER_NAME_W`, `NewPickerRow`, `AnchorPickerTab`,
  `NewPickerTab`, `NewPicker` 1414-1512; the picker branch of `FlushQueued` 1869-1872.
- Place picker code: header lines 86-100; `Bar` table 302-305; `Bar.IsPlacing`, `Bar.PlaceableSlot`,
  `Bar.PlaceSlotState` 347-364; `Bar.PlaceView`, `Bar.DrawPlace` 692-707; `Bar.MacroNameAt`,
  `Bar.CharacterMacroRange`, `Bar.FindPlaceMacro`, `PlaceTarget`, `Bar.StartSlot`, `Place`, place
  actions 929-1079; `Bar.CanClickPlace`, `Bar.OnBarSlotClick`, `Bar.OnBarTabClick` 1230-1261;
  `Bar.NewBarPicker`, `Bar.CONFIRM_LEVEL_OFFSET` 1569-1579; `Bar.RefreshPlace` 1853-1862.
- Shared call sites that stay in RingEditor.lua and must call into the new files: `Context`
  (row count, `rowDisabled`, `placeable`, `slotState`), `ToBrowse` (resets picker rows and
  `Bar.macroIndex`/`Bar.askName`), `Draw` (hide/draw either picker), `DrawConfirm` (`Bar.IsPlacing`,
  `Bar.askName` for `ReplaceText`), `NewConfirmPanel` (`Bar.CONFIRM_LEVEL_OFFSET`; it is the confirm
  panel's own level, so it may become a RingEditor.lua local), `OnConfirmClick` (`placeConfirm`),
  `ACTIONS.pressButton` ("place"), `CreateWindow` (`NewPicker`, `Bar.NewBarPicker`), `GetWidgets`,
  `FlushQueued`.
- Tests that pin the move: `tests/ring_editor_spec.lua:107-117` (TOC order: asserts
  `RingBarPicker.lua + 1 == RingEditor.lua` and `RingEditor.lua + 1 == Settings.lua`; AC1 updates
  it), `:119-124` (no frames before first open), the Add picker blocks (specs 011 T8, 013 T3, 015 T5)
  and the "Place on action bar: the slot picker (spec 016 T5)" block. `tests/static_spec.lua:77-85`
  counts Ring files (`^Ring`, 12 today; both new files match, see Questions). Static checks that will
  now also scan the new files: no `GamepadActionBarEditFrame`, `GamepadActionBarBindingUtil` or
  `GamepadMode` (not even in comments: write "Blizzard's gamepad action bar edit frame" in words, as
  the current header does), no wheel/radial wording, no `gamepad-radial`/`gamepad-actionbar` atlas
  names, no `PickupMacro`, `PlaceAction`, `PickupAction`, `SetBinding(`, `SaveBindings`, no
  `CC Ring 1`/`CouchcraftRing1`. `tests/core_spec.lua` requires every `.lua` file in `Couchcraft/` to
  be in the TOC.
- Carry-overs from earlier Records that bear on this split:
  - Spec 016 T5 Record: "move the `Bar.*` picker wiring into its own file before the next feature"
    (this spec). Its other nits stay out of scope (no behavior change): `Bar.FindPlaceMacro`
    duplicating Rings.lua's `FindCharacterMacro`, the dead `state.mode = "place"` at
    RingEditor.lua:1030 (keep it: removing it is a behavior question, not a move), stale
    `Bar.askName`/placeConfirm refresh lows, `Bar.macroIndex` one frame stale.
  - Spec 016 T2/T4 Records: tests that open the place picker need `wow.InstallActionBar()` and
    `wow.InstallMacros()`; names shown outside the picker are escaped with
    `RingBarPicker.EscapeName`.
  - Spec 015 T5 Record nit: `VisibleRows` sits between `RebuildPickerRows`'s doc comment and that
    function; fix the comment order while moving (comment-only).
  - Spec 013 T2/T3 Records: use `RingEditor.NewFromTemplate` (sets `.templated`) and `SetArt`; every
    template/atlas keeps its "found in the Blizzard export at …" note (spec Behavior 5); never name
    `HideUIPanel`/`ShowUIPanel`/`UIPanelWindows` in RingEditor.lua.
  - Spec 011 T7 Records: `Open` may run from a ring button's PostClick; the `Rings.OnChange` listener
    must never raise; read `Rings.All()` fresh. These stay in RingEditor.lua unchanged.

## T1: Add the shared private table and move the Add slice picker into RingEditorAddPicker.lua
- Depends on: none
- Files: Couchcraft/RingEditorAddPicker.lua (new), Couchcraft/RingEditor.lua (edit),
  Couchcraft/Couchcraft.toc (edit: `RingEditorAddPicker.lua` right after `RingEditor.lua`),
  tests/ring_editor_spec.lua (edit: the TOC-order test only), tests/static_spec.lua (edit: Ring file
  count 12 → 13 and the list comment; the new guard test), tests/ring_editor_split_spec.lua (new:
  snapshot tests)
- Do:
  1. **Snapshot tests first, on unchanged 0.7.5 code** (tests/ring_editor_split_spec.lua), and run
     them before moving anything; note in the Record that they passed on 0.7.5:
     - AC5: with the action bar and macro stubs installed, open the editor, open the Add picker,
       switch every picker tab, close it, open Place on action bar, change pages, open the replace
       confirm, close; collect the names of every named frame created (`wow.frames` entries with a
       name, plus any new `_G` keys starting with `Couchcraft`) and compare to the fixed 0.7.5 list
       written out in the test (the editor, its template children, the ten key buttons, the footer,
       and whatever else 0.7.5 actually creates). Also assert nothing named is created at load
       (extends the existing "creates no frames until it's first opened" idea to the new files).
     - AC6: the set of `ns.RingEditor` keys after load equals the 0.7.5 set written out in the test,
       with each value's `type`.
  2. **Private table** in RingEditor.lua: `ns.RingEditorInternal` with accessors for the mutable
     values and the shared helpers/constants listed under "Design decisions". Keep its surface to
     what the two new files need (T2 adds the place-side entries it needs).
  3. **Move the Add slice picker** (every item listed under "What's there already") into
     `Couchcraft/RingEditorAddPicker.lua`, starting with `local _, ns = ...` (or
     `local addonName, ns = ...`). Its state (`pickerRows`, `pickerRowsTab`, `pickerTop`,
     `pickerNote`), the `PICKER_*` layout constants, `PICKER_TAB_TEMPLATE`, `TAB_TEXT_Y_*`,
     `TAB_FONT_*` and the picker frame become file locals there. It exports to the private table
     what RingEditor.lua calls: e.g. `NewAddPicker()` (from `CreateWindow`, same position in the
     build order so frame levels and `wow.frames` order don't change), `DrawAddPicker()`,
     `AddPickerFrame()` (for `Draw`'s hide and `GetWidgets().picker`), `ResetAddPicker()` (from
     `ToBrowse`), `AddPickerRowCount()` / `AddPickerRowDisabled(i)` (for `Context`),
     `RebuildAddPickerRows(ring)` (for `FlushQueued`). Exact names are the coder's choice. Registers
     `openPicker`, `pickerAdd`, `pickerTab`, `closePicker` into the shared `ACTIONS`; assigns the
     public fields listed in "Design decisions" on `ns.RingEditor`.
  4. RingEditor.lua then has no `PICKER_` text, no picker row/tab code, and calls the private table
     where it called the moved code. Behaviour, frame creation order, frame levels, anchors and
     texts stay exactly the same.
  5. **Comments move with the code** (spec Behavior 5): the header's Add slice picker paragraph
     (lines 20-28) becomes the new file's header; RingEditor.lua's header keeps one line pointing to
     `RingEditorAddPicker.lua`. Art constants keep their export notes. New file header also restates
     the rules that apply to it (out of combat only, no secure/action-button templates, insecure
     frames only, clicks ignored in combat or outside picker mode).
  6. **Guard test** (AC3) in `tests/static_spec.lua` (or the new spec file): for every `.lua` file
     from `wow.TocFiles()`, read it, append 20 lines `local cc_guard_N` and `loadstring(text, "@" ..
     file)`; assert it compiled with a message naming the file and the compiler error. By hand (not
     committed): run the same check on the 0.7.5 `RingEditor.lua` (`git show main:Couchcraft/RingEditor.lua`
     into the scratchpad) and confirm it fails there; record that in the Record.
  7. Update the TOC-order test in tests/ring_editor_spec.lua (AC1): `RingBarPicker.lua` <
     `RingEditor.lua` < `RingEditorAddPicker.lua` < `Settings.lua` (adjacent as in the TOC), and that
     the new file's first code line is `local _, ns = ...` or `local addonName, ns = ...`.
  8. Measure RingEditor.lua's headroom (append `local zzN` until `loadstring`/`luajit -bl` fails)
     and record it.
- Acceptance:
  - AC1 (part): `RingEditorAddPicker.lua` exists, starts with the namespace line, sits after
    `RingBarPicker.lua` and before `Settings.lua`; the TOC-order test checks it.
  - AC2 (part): RingEditor.lua contains no `PICKER_` text and no picker row/tab/scroll code; the Add
    picker code is in RingEditorAddPicker.lua (reviewer reads both).
  - AC3: guard test exists, covers every TOC Lua file with 20 extra locals, names the failing file,
    passes; Record notes it failed on the 0.7.5 RingEditor.lua.
  - AC5 (part): snapshot of global frame names passes before and after the move; luacheck clean, no
    new globals.
  - AC6 (part): `ns.RingEditor` key snapshot passes before and after; `SelectPickerTab`,
    `EMPTY_TEXTS`, `PICKER_*` fields behave as before (existing tests).
  - AC7 (part): every existing test passes with unchanged assertions (except the TOC-order test and
    the Ring file count, see Questions); edge cases already covered by existing tests keep passing
    (no frames before first open, tab clicks ignored in combat/outside picker mode, template-missing
    fallback for picker tabs, events while closed, ring changed while open). luacheck clean; busted
    with the export 0 failures, 0 pending.
  - AC8: TOC `## Version:` still 0.7.5.
- Tests: tests/ring_editor_split_spec.lua (AC5 frame-name snapshot, AC6 API snapshot, a test that
  the private table exists and the two snapshot lists are complete); guard test; TOC-order test
  update. No other test changes.
- Sensitive: no (moves insecure display code for the Add slice picker; no bindings, combat handlers,
  secure frames or Blizzard frames hooked or driven. If the coder finds it must touch `Bind`,
  `Unbind`, `OnHide`'s order or the combat handlers beyond calling a reset function from
  `ToBrowse`, stop and flag it.)
- Status: done
- Record:
  - Completed: 2026-11-28
  - Files: Couchcraft/RingEditorAddPicker.lua (new), tests/ring_editor_split_spec.lua (new), Couchcraft/RingEditor.lua (edit), Couchcraft/Couchcraft.toc (edit), tests/ring_editor_spec.lua (edit, TOC-order test only), tests/static_spec.lua (edit: Ring count 12 → 13, guard test)
  - Review rounds: 1 (APPROVE first round; reviewer diffed the move line by line, ran both snapshot tests and the guard test against 0.7.5)
  - Coder model: sonnet
  - Security: not run (Sensitive: no; reviewer flagged nothing security-relevant)
  - Tests: added frame-name and `ns.RingEditor` API snapshot tests (pass on 0.7.5 and after the move) and the 20-local guard test; luacheck clean, busted 1804 passing, 0 pending
  - Guard on 0.7.5 (AC3): fails with "RingEditor.lua is too close to the 200-local limit: RingEditor.lua:1933: main function has more than 200 local variables"
  - Headroom: RingEditor.lua 37 locals (0.7.5: 5), RingEditorAddPicker.lua 156
  - Deviations: `Internal.Rings` accessor added (needed by `pickerAdd`); frame snapshot lists 14 frames plus 3 texture/font-string globals
  - Open nits: (1) no explicit "ns.RingEditorInternal exists" test, though the task listed one (every Add picker test covers it); (2) static_spec "names the file" test checks raw `loadstring`, not the guard's own message; (3) headers disagree on who uses the private table (RingEditor.lua:22-23 vs RingEditorAddPicker.lua:14) — Carry to T2: make both name all three files
  - Unverified: in-game load and picker use (AC9, manual)

## T2: Move the Place on action bar slot picker into RingEditorPlace.lua
- Depends on: T1
- Files: Couchcraft/RingEditorPlace.lua (new), Couchcraft/RingEditor.lua (edit),
  Couchcraft/Couchcraft.toc (edit: `RingEditorPlace.lua` right after `RingEditorAddPicker.lua`),
  tests/ring_editor_spec.lua (edit: the TOC-order test only), tests/static_spec.lua (edit: Ring file
  count 13 → 14 and the list comment), tests/ring_editor_split_spec.lua (edit: picker-order test)
- Do:
  1. Move every place-picker item listed under "What's there already" into
     `Couchcraft/RingEditorPlace.lua`, starting with `local _, ns = ...` (or `local addonName, ns =
     ...`). `Bar.*` fields become plain file locals (`widget`, `macroIndex`, `askName`, `IsPlacing`,
     `PlaceableSlot`, `PlaceSlotState`, `PlaceView`, `DrawPlace`, `MacroNameAt`,
     `CharacterMacroRange`, `FindPlaceMacro`, `PlaceTarget`, `StartSlot`, `Place`, `PlaceOn`,
     `CanClickPlace`, `OnBarSlotClick`, `OnBarTabClick`, `NewBarPicker`, `RefreshPlace`). The `Bar`
     table is gone from every file. Logic, call order and guards stay as in 0.7.5, including the
     combat checks in `Place`/`PlaceTarget`/`CanClickPlace`, the "only through
     `RingBarActions.Place` / `Remove`" rule and `RingBarPicker.EscapeName` for `askName`.
  2. Export to the private table what RingEditor.lua calls: e.g. `IsPlacing()`, `PlaceableSlot`,
     `PlaceSlotState` (for `Context`), `NewPlacePicker()` (from `CreateWindow`, same position in the
     build order, i.e. after `NewAddPicker` and before `NewConfirmPanel`), `PlacePickerFrame()` (for
     `Draw` and `GetWidgets().barPicker`), `DrawPlace(ring)`, `PlaceAskName()` (for `DrawConfirm`),
     `ResetPlace()` (from `ToBrowse`), `RefreshPlace(rings)` (for `FlushQueued`), `OpenPlace(ring)`
     (for `ACTIONS.pressButton`'s "place"). Register `place`, `placeSlot`, `placeConfirmed`,
     `placeAsk`, `placeCancel` (keep `ACTIONS["placeCancel"] =`), `placeAlready`, `removeSlot`,
     `placePage`, `closePlace` into the shared `ACTIONS`. Assign `ns.RingEditor.MACRO_GONE_TEXT` here.
     `CONFIRM_LEVEL_OFFSET` (6) becomes a RingEditor.lua local next to the confirm panel (it is the
     confirm panel's level); its comment keeps the reason (above the slot picker's +1..+3).
  3. Comments move with the code (spec Behavior 5): the header's "Place on action bar (spec 016)"
     rule paragraph (lines 86-100: combat, taint, never calling/hooking/naming Blizzard's gamepad
     action bar edit frame, its binding utility or the gamepad mode manager, refusals in red,
     successes in chat) becomes the new file's header, in words only (no forbidden identifiers).
     RingEditor.lua's header keeps one line pointing to `RingEditorPlace.lua` (and T1's line to
     `RingEditorAddPicker.lua`) and lists the private table and who may use it. Update the
     "read at call time" comment (line 107) in both files (`GetMacroInfo`, `Constants`,
     `issecretvalue` move with the macro lookup).
  4. Update the TOC-order test (AC1): `RingBarPicker.lua` < `RingEditor.lua` <
     `RingEditorAddPicker.lua` < `RingEditorPlace.lua` < `Settings.lua`, adjacent; both new files
     start with the namespace line.
  5. Add one test in tests/ring_editor_split_spec.lua for the spec edge case "opening the editor,
     then the Add picker or the Place picker, in any order and more than once": Add → back → Place →
     back → Add → back → Place, twice, ending with a place on an empty slot; no errors, each picker
     shows only while its mode is on, and the AC5 frame-name snapshot still matches.
  6. Measure RingEditor.lua's headroom (same method as the spec's Goal) and record the number in the
     Record; it must be ≥ 30 (AC4). Also record RingEditorAddPicker.lua's and RingEditorPlace.lua's
     headroom.
- Acceptance:
  - AC1: both new files exist with the namespace line, TOC order as above, TOC-order test updated.
  - AC2: RingEditor.lua has no `Bar` table, no `function Bar.`, no `Bar.` use, no `PICKER_` text; the
    place picker code is in RingEditorPlace.lua and the Add picker code in RingEditorAddPicker.lua
    (reviewer reads all three).
  - AC4: RingEditor.lua headroom ≥ 30 locals, recorded.
  - AC5: frame-name snapshot test unchanged and passing; luacheck clean with no new warnings or
    globals.
  - AC6: API snapshot test unchanged and passing; `MACRO_GONE_TEXT` still on `ns.RingEditor`.
  - AC7: every existing test passes with unchanged assertions (except the TOC-order test and the
    Ring file count), including the whole spec 016 T5 block (open paths, combat close and unbind,
    replace confirm, mouse clicks incl. locked slots, refresh events, macro gone, ring renamed or
    deleted while open) and the static checks over the new file (no `PickupMacro`, `PlaceAction`,
    `PickupAction`, edit frame, binding utility or `GamepadMode`). luacheck clean; busted with the
    export 0 failures, 0 pending.
  - AC3: the guard test from T1 still passes for all files, including both new ones.
  - AC8: TOC `## Version:` still 0.7.5.
  - AC9 (manual, for addon-tester's plan): after `/reload` no Lua errors; editor: ring tabs, Add
    picker with LB/RB and mouse tab clicks, add a slice; Place on action bar: change pages, place on
    an empty slot, place over a used slot and confirm, remove; enter combat with each picker open
    (both close, keys unbound, nothing placed); close with B and with Escape; no Lua errors, no
    "Interface action failed" / ADDON_ACTION_BLOCKED; behaviour matches 0.7.5.
- Tests: TOC-order test update, the picker-order edge-case test; no other test changes.
- Sensitive: yes (moves the code that drives Blizzard's gamepad action bar through
  `RingBarActions.Place` / `Remove`, its combat-lockdown guards and the editor's combat close path;
  must keep the no-edit-frame / no-binding-utility / no-gamepad-mode rule and add no global)
- Status: done
- Record:
  - Completed: 2026-11-28
  - Files: Couchcraft/RingEditorPlace.lua (new), Couchcraft/RingEditor.lua (edit), Couchcraft/RingEditorAddPicker.lua (edit, header only), Couchcraft/Couchcraft.toc (edit), tests/ring_editor_spec.lua (edit, TOC-order test only), tests/static_spec.lua (edit: Ring count 13 → 14), tests/ring_editor_split_spec.lua (edit: mixed-order picker test)
  - Review rounds: 1 (code review APPROVE first round; diffed every moved function against 0.7.5, combat checks and call order unchanged)
  - Coder model: opus (sensitive)
  - Security: PASS (no findings; combat guards in Place/PlaceTarget/CanClickPlace unchanged, EscapeName kept, no new globals, no Blizzard edit-frame or controller-state access)
  - Tests: added Add/Place mixed-order test (two rounds, ends with a placement and the 0.7.5 frame/global snapshot); luacheck clean, busted 1805 passing, 0 pending
  - Headroom (AC4): RingEditor.lua 39 locals, RingEditorAddPicker.lua 156, RingEditorPlace.lua 170
  - New private-table entries: `ModeTarget()`, `ClearConfirmKind()`, `Context`; `CONFIRM_LEVEL_OFFSET` now a RingEditor.lua local. T1 nit 3 (header disagreement) fixed.
  - Open nits: mixed-order test always starts each round with Add, never Place first on a fresh editor (spec 016 tests cover that); RingEditor.lua:721 double blank line (pre-existing)
  - Unverified: AC9 in game (load, both pickers, placing) — manual

## Acceptance criteria map
- AC1: T1 (AddPicker file, TOC, test), T2 (Place file, TOC, test) · AC2: T1 (`PICKER_`), T2 (`Bar`) ·
  AC3: T1 (guard test + hand check on 0.7.5), T2 (still passes) · AC4: T2 (measured; T1 also records
  its interim number) · AC5: T1 (snapshot test), T2 (unchanged) · AC6: T1 (snapshot test), T2
  (unchanged) · AC7: T1, T2 · AC8: T1, T2 (no release step) · AC9 (manual): test-plan notes in T2
  (addon-tester).

## Gaps
None. Every acceptance criterion maps to a task.

## Questions for the user
1. **Ring file count in `tests/static_spec.lua`.** AC7 allows only the TOC-order test's assertions
   to change, but `static_spec.lua:84` asserts exactly 12 Ring files (`^Ring*.lua`), and both new
   files match, so it must become 14 (spec 016 changed it the same way, 9 → 12). The plan updates
   that number and its list comment (T1: 13, T2: 14). The alternative, excluding the new files from
   the count, would also take them out of the Ring-file static checks (no `GamepadMode`, no
   wheel/radial wording), which seems worse. OK to treat this count as allowed alongside the
   TOC-order test?
   - **Answered 2026-11-28: yes, update the count** (13 in T1, 14 in T2). AC7 in the spec now says so.
