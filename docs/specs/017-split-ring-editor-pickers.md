# 017: Split the ring editor's pickers out of RingEditor.lua

Status: Approved
Client: 16001
Version bump: none (stays 0.7.5)

## Goal
Move the two pickers out of `Couchcraft/RingEditor.lua` into their own files, so the editor has
room to grow again. Players see no difference.

Measured on `main` at 0.7.5 (append `local zzN` lines until `luajit -bl` fails):
RingEditor.lua is 1925 lines and takes only **5 more top-level locals** before the chunk hits
Lua's limit ("main function has more than 200 local variables"). The WoW client's Lua 5.1 has the
same limit (LUAI_MAXVARS 200), so one more small feature in the editor could stop the file from
loading. Spec 016 already worked around this by packing the slot-picker helpers into a `Bar` table.
Every other addon file has 76 or more locals of headroom (Rings.lua 76, the rest 128+).

## User stories
- As a developer, I can add a feature to the ring editor without running into the 200-local limit.
- As a developer, a unit test tells me which file is getting close to the limit before the client
  refuses to load it.
- As a player, the ring editor, its Add slice picker and its Place on action bar picker work
  exactly as in 0.7.5.

## Behavior
No player-facing change. Code moves as follows:

1. **`Couchcraft/RingEditorAddPicker.lua`** (new): the Add slice picker from spec 011 T8 / spec 015.
   It covers the picker panel and its six top tabs, the rows and the outside-filter note line, row
   building from RingPicker, scrolling to the focus, keeping the focused row by kind and id on a
   rebuild, the row and tab mouse clicks, and the state that only the picker uses today
   (`pickerRows`, `pickerRowsTab`, `pickerTop`, `pickerNote`, the `PICKER_*` layout constants, the
   picker-tab art constants).
2. **`Couchcraft/RingEditorPlace.lua`** (new): the Place on action bar slot picker from spec 016.
   It covers everything in today's `Bar` table (`Bar.*`), `Place`, `PlaceTarget`, the RingBarPicker
   widget creation (`Bar.NewBarPicker`), drawing and redrawing the place view, the macro lookup,
   the bar slot and bar tab clicks, and the replace confirm wiring. Inside the new file these become
   plain file locals. The `Bar` table workaround goes away.
3. **`Couchcraft/RingEditor.lua`** keeps the window, ring tabs, slot grid, panel buttons, confirm
   and rename panel, footer, key binding, events and the public `RingEditor` API. It calls into the
   two new files where it called the moved code before.
4. **Shared private state.** The three files share editor internals (the `RingEditorState` object,
   the window frame, the mode target, `Draw`/`Sync`, `Print`, `LiveRings`, the coalesced redraw and
   so on) through one private table on `ns`. Its name and shape are the planner's choice (for
   example `ns.RingEditorInternal`). Only these three files read or write it. It is not part of the
   public `ns.RingEditor` API, and no other module or test uses it, except tests written for this
   spec.
5. **Comments move with their code.** The header sections about the Add slice picker and the
   spec 016 place rules (combat, taint, never touching Blizzard's gamepad action bar edit frame)
   move to the new files' headers. RingEditor.lua's header points to both files in one line each.
   Art constants keep their "found in the Blizzard export at …" notes.
6. **TOC.** Both new files load after `RingBarPicker.lua` and before `Settings.lua`. Their order
   relative to `RingEditor.lua` is the planner's choice. Whatever it is, nothing may need a module
   that hasn't loaded yet when it runs (file-load time vs. the first `RingEditor.Open`).
7. **Guard test.** A new unit test (in `tests/static_spec.lua` or a new spec file) reads every
   `.lua` file listed in `Couchcraft/Couchcraft.toc`, appends 20 extra top-level `local` lines and
   compiles the result with `loadstring`. It fails if any file doesn't compile, and the failure
   message names the file. Without the split, it fails on RingEditor.lua.

## Data & SavedVariables
None. `CouchcraftDB` / `CouchcraftCharDB` are not read or written differently.

## Events / APIs involved
No new WoW API, event or global. The same events (bag, spell, item-data, collection,
`ACTIONBAR_SLOT_CHANGED`, `UPDATE_MACROS`, combat and loading-screen events) keep the same handlers
and the same per-frame coalescing. They just call into the new files. `.luacheckrc` needs no new
WoW globals.

## Combat & taint considerations
Unchanged, and must stay unchanged:
- Global frame names stay exactly as they are (`CouchcraftRing_Editor…`, the key buttons, the
  footer, any picker frame names). Moving code must not rename or add a global.
- All of RingEditor.lua's file rules still apply to the moved code: out of combat only, override
  bindings only on the private owner frame, no secure or action-button templates, never calling,
  hooking or naming Blizzard's gamepad action bar edit frame, binding utility or gamepad mode
  manager. Placing and removing still go only through `RingBarActions.Place` / `Remove`.
- Lua 5.1 also allows at most 60 upvalues per function. Code that reads many shared values should
  go through the private table rather than capturing each one as its own upvalue.

## Addon communication
None.

## Edge cases
- `/reload` and login with the editor never opened: no errors, nothing created early that 0.7.5
  created lazily.
- Opening the editor, then the Add picker or the Place picker, in any order and more than once.
- Combat starting while either picker is open: same close and unbind behavior as 0.7.5.
- Events arriving while a picker is closed or the editor is hidden: no errors, no extra redraws.
- A template missing on the client (the `NewFromTemplate` fallback path) still works for the
  picker tabs and the bar picker.
- Ring renamed or deleted while a picker is open: same behavior as 0.7.5.

## Out of scope
- Any behavior, art, wording, layout or key change in the editor or either picker.
- Changes to `RingEditorState.lua`, `RingPicker.lua`, `RingBarPicker.lua`, `RingBarActions.lua`
  or `Rings.lua` beyond what a moved call site strictly needs (ideally none).
- Splitting other parts of RingEditor.lua (confirm/rename panel, window art, key binding).
- Moving or rewriting existing tests in `tests/ring_editor_spec.lua`.
- A version bump or release.

## Acceptance criteria
- [ ] AC1: `Couchcraft/RingEditorAddPicker.lua` and `Couchcraft/RingEditorPlace.lua` exist, each
      starts with `local addonName, ns = ...` (or `local _, ns = ...`), and both are in the TOC
      after `RingBarPicker.lua` and before `Settings.lua`. The TOC-order test in
      `tests/ring_editor_spec.lua` is updated to check this.
- [ ] AC2: RingEditor.lua contains no `Bar` table, no `function Bar.` and no `PICKER_` constants.
      The Add picker code is in RingEditorAddPicker.lua and the place picker code in
      RingEditorPlace.lua (checked by reading the files).
- [ ] AC3: The guard test exists, covers every Lua file in the TOC with 20 extra locals, names the
      failing file in its message, and passes. Checked once by hand that it fails on the 0.7.5
      RingEditor.lua (record this in the task Record).
- [ ] AC4: RingEditor.lua has at least 30 locals of headroom (same measuring method as in Goal;
      recorded in the task Record).
- [ ] AC5: No new globals. luacheck reports no new warnings, and the set of global frame names
      created while opening the editor and both pickers is the same as on 0.7.5 (a test compares
      the names, or the Record lists the check).
- [ ] AC6: The public `ns.RingEditor` API (every `RingEditor.*` field present in 0.7.5) still
      exists with the same behavior.
- [ ] AC7: Every existing test passes without changes to its assertions, except the TOC-order test
      from AC1 and the Ring file count in `tests/static_spec.lua` (12 → 13 → 14; the new files stay
      under the Ring static checks, user decision 2026-11-28). `~/.luarocks/bin/luacheck Couchcraft tests` is clean and `~/.luarocks/bin/busted`
      with the Blizzard UI export reports 0 failures and **0 pending**.
- [ ] AC8: The TOC `## Version:` is still 0.7.5.
- [ ] AC9 (in game, manual): after `/reload` there are no Lua errors. Open the editor: switch ring
      tabs, open the Add picker, change tabs with LB/RB and with the mouse, add a slice. Open Place
      on action bar: change bar pages, place the ring on an empty slot, place over a used slot and
      confirm the replace, remove it. Enter combat with each picker open. Close with B and with
      Escape. No Lua errors, no "Interface action failed" / ADDON_ACTION_BLOCKED, and the behavior
      matches 0.7.5.

## Open questions
None.
