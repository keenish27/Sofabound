# Tasks for 012: Hide "Add ring" at the ring limit
Spec: docs/specs/012-hide-add-ring-at-max.md

One task. The change is small: a "last tab" rule in the pure focus model, and the editor
drawing and mouse handling using that rule. Splitting the model from the editor would mean two
review rounds for about 30 lines of shipped code, so it's one task.

Sensitive: none. The task changes only the editor's own non-secure frames (which tabs it shows)
and the pure `RingEditorState` module. It doesn't touch bindings, secure frames, combat handling,
SavedVariables, macros or Blizzard frames.

Release: the 0.7.1 bump and CHANGELOG entry (AC9's version part) are done by `/build-ticket`'s
release step after T1, as for specs 008 to 011. There's no task for them.

No new files, so no TOC change and no change to the `Ring*.lua` count in `tests/static_spec.lua`.

## What's there already (spec 011)

- `RingEditorState.lua`: `Context(ctx)` already carries `maxRings` (default 8). The last tab is
  hard-coded as `c.ringCount + 1` in `TabsKey` (UP/DOWN) and in `Clamp`
  (`state.tab = Clamp(state.tab, 1, c.ringCount + 1)`). `TabsKey` "A" returns `createRing` for
  any `tab > ringCount`. `BrowsePrompts` shows "Add ring" (disabled at the cap) when
  `tab > ringCount`.
- `RingEditor.lua`: `Context(rings)` passes `ringCount = #rings` (live rings, never more than
  `MAX_RINGS` because `Rings` only creates the first 8 usable records) and
  `maxRings = ns.RingData.MAX_RINGS`. `DrawTabs` draws the Add ring tab at `i == count + 1`.
  `TAB_COUNT = 9` tab frames are built once. Keep 9, because fewer than 8 rings still needs the
  9th position. `Sync` already ends with `RingEditorState.Clamp(state, Context(rings))`.
  `ACTIONS.createRing` already sets `state.area, state.tab = "tabs", i` on the new ring.
  `OnMouseClick("tabs", i)` sets `state.tab = i` and sends "A" without checking the index.
- Existing tests that assume the old behavior and must change:
  - `tests/ring_editor_state_spec.lua`: "tabs on Add ring at the ring cap: disabled, but A still
    creates" (around line 466).
  - `tests/ring_editor_spec.lua`:
    - "Add ring at 8 rings prints the cap text and creates nothing" (around line 327). It
      presses Down 8 times and expects `tab == 9`.
    - "a delete that brings in a hidden 9th ring shows it" (around line 512). It expects
      9 shown tabs after the delete. There are 8 live rings after the delete, so the new rule
      gives 8 tabs with `tabs[8] == "Ring R9"` and no Add ring.
- AC8 is already covered by `tests/ring_commands_spec.lua` (around line 1112, `/cc ring new` at 8)
  and `tests/rings_spec.lua` (`MAX_TEXT`). Leave those tests as they are.

## T1: Hide the Add ring tab when the ring count is at MAX_RINGS
- Depends on: none
- Files: Couchcraft/RingEditorState.lua (edit), Couchcraft/RingEditor.lua (edit),
  tests/ring_editor_state_spec.lua (edit), tests/ring_editor_spec.lua (edit)
- Do:
  - `RingEditorState.lua`:
    - Add a public `RingEditorState.TabCount(ctx)`. It returns the number of tabs shown:
      `ringCount + 1` when `ringCount < maxRings`, else `ringCount`, and at least 1 (with
      0 rings the only tab is Add ring). It goes through `Context(ctx)`, so garbage input is
      safe. Also add a local helper that says whether the tab list has Add ring
      (`ringCount < maxRings`). Use these as the one source of the rule everywhere below.
    - `TabsKey`: UP/DOWN clamp to `TabCount` instead of `ringCount + 1`, so Down on ring 8 at
      the limit stays on ring 8.
    - `TabsKey` "A": return `createRing` only when the focused tab is the Add ring tab (Add
      ring is shown and `tab == ringCount + 1`). Otherwise, first clamp `state.tab` into
      `1..TabCount` (this covers a stale `tab == maxRings + 1`), then select it and return
      `selectTab`. With 0 rings, A still returns `createRing`.
    - `Clamp`: with rings, clamp `state.tab` to `1..TabCount` (so `ringCount == maxRings`,
      `tab == maxRings + 1` → `maxRings`). Leave the 0-ring branch as it is.
    - `BrowsePrompts` (tabs area): "Add ring" appears only when the focused tab is the Add
      ring tab, and is then always enabled (it's only shown below the limit). Otherwise A is
      "Select" (enabled) and Y is "Place" (enabled). If `tab` is out of range at the limit,
      the prompts must still say Select, never Add ring. Update the header comment and the
      `TabsKey` comment if they mention the old rule.
  - `RingEditor.lua`:
    - `DrawTabs`: draw the Add ring tab only when `i == count + 1` and
      `count + 1 <= RingEditorState.TabCount(Context(rings))` (or the equivalent helper). Every
      other position past `count` is hidden, so at 8 rings positions 9+ are hidden. The focus
      highlight must never show on a hidden tab.
    - `OnMouseClick`: for `area == "tabs"`, ignore an index above
      `RingEditorState.TabCount(Context(LiveRings()))`. A hidden tab can't be clicked in game,
      but this keeps a stray click from creating a ring (spec behavior 5).
    - No other changes needed. `Sync` → `Clamp` and `ACTIONS.createRing` already give the
      live-update behavior (spec behavior 4). If a test shows otherwise, fix it in `Sync`. Don't
      add a special case elsewhere. Update the file's header comment ("then 'Add ring'") to
      say it's shown only below the limit. Keep `TAB_COUNT = 9` and fix its comment.
  - Keep `ns.RingData.MAX_RINGS` as the only source of the limit (no literal 8 in shipped
    code).
- Acceptance:
  - AC1: `Init` with 8 rings, `Editor.Open()` → `ShownTabs()` is the 8 ring labels, no
    "Add ring".
  - AC2: 0, 1 and 7 rings → "Add ring" is the last shown tab.
  - AC3: state test at `{ ringCount = 8, maxRings = 8 }`: from `tab = 8`, Down keeps `tab == 8`.
    A on tabs 1..8 returns `selectTab`. A with a stale `tab = 9` returns `selectTab` with
    index 8, never `createRing`.
  - AC4: prompts at the limit on every tab (including a stale `tab = 9`): A is
    `"Select", true`. No entry has the label "Add ring".
  - AC5: `Clamp(st, { ringCount = 8, maxRings = 8 })` with `st.tab = 9` → `st.tab == 8`.
  - AC6: editor test, 7 rings, focus on Add ring (Down 7 times, `tab == 8`), press A →
    8 rings saved. `ShownTabs()` has 8 entries, no "Add ring". `State().selected == 8` and
    `State().tab == 8`, and `tabs[8].focus` is shown. Also: 7 rings open, `/cc ring new` via
    `Run` → Add ring is hidden and focus is on a shown tab.
  - AC7: editor test, 8 rings: (a) editor Delete on a selected ring (buttons → delete →
    confirm A) → 7 tabs plus "Add ring" last; (b) `Run("ring 3 delete")` with the editor open
    → "Add ring" is the last tab and `State().tab` is within the shown tabs.
  - AC8: the existing `/cc ring new` at-8 tests still pass, unchanged.
  - AC9 (non-version part): `~/.luarocks/bin/luacheck Couchcraft tests` is clean.
    `~/.luarocks/bin/busted` passes with the Blizzard export and reports 0 pending.
  - In game (for the test plan): with 8 rings the tab list ends at ring 8 and Down stops
    there. Deleting one brings Add ring back. Creating the 8th from the editor hides it.
- Tests:
  - `tests/ring_editor_state_spec.lua`:
    - Replace "tabs on Add ring at the ring cap" with at-limit tests for AC3, AC4 and AC5.
    - Add `TabCount` cases: 0 → 1, 3 → 4, 7 → 8, 8 → 8, and garbage ctx → 1.
    - Keep the existing below-limit tests (Add ring last, enabled, A creates) passing as they
      are.
    - Add a 7-ring test: Down reaches tab 8 = Add ring, and A returns `createRing`.
  - `tests/ring_editor_spec.lua`:
    - Replace "Add ring at 8 rings prints the cap text…" with AC1 (8 tabs, no Add ring,
      Down 8+ times stays on 8, A selects ring 8 and creates nothing, no cap message).
    - Add a mouse case: with 8 rings, `W().tabs[9]:Click()` creates nothing and prints
      nothing.
    - Add AC2 cases for 1 and 7 rings. 0 rings is already covered by "shows only the Add ring
      tab and the hint".
    - Add AC6 (editor create and `/cc ring new`) and AC7 (editor Delete and slash delete).
    - Add a login case: `Init` with 8 rings, then `Open()` with no Add ring.
    - Update "a delete that brings in a hidden 9th ring shows it" to expect 8 tabs with
      `tabs[8] == "Ring R9"` and no Add ring. This also covers the spec's "more than 8
      records" edge case.
- Sensitive: no
- Status: done
- Record:
  - Completed: 2026-11-27
  - Files: Couchcraft/RingEditorState.lua (edit), Couchcraft/RingEditor.lua (edit), tests/ring_editor_state_spec.lua (edit), tests/ring_editor_spec.lua (edit)
  - Review rounds: 1 (approved first round, no blockers or should-fix)
  - Coder model: sonnet
  - Security: not run (Sensitive: no; reviewer flagged nothing security-relevant)
  - Tests: replaced the at-cap Add ring tests; added TabCount, Down/A/Clamp at the limit, prompts at the limit, hidden tab click, AC2 (1 and 7 rings), AC6, AC7 and login cases; luacheck clean, busted 1332 passing, 0 pending
  - Open nits: Y prompt shows "Place" enabled on a stale tab 9 while the Y handler ignores it (unreachable via the editor; clamp in the Y branch); prompt says "Select" for a hand-made maxRings = 0 context while A creates (unreachable); the `/cc ring new` 8th-ring test starts on tab 1 instead of on Add ring; RingEditor.lua header comment line 3 wraps early
  - Unverified: in game, 8 rings end at ring 8; creating the 8th hides Add ring; deleting at 8 brings it back
