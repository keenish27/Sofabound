# Tasks for 039: Flight list beside the flight map
Spec: docs/specs/039-flight-list.md

| Task | Title | Depends on | Sensitive | UI | Status |
|---|---|---|---|---|---|
| T1 | Read the flight points and add the list's selection model | none | no | no | done |
| T2 | Build the panel, its rows, looks and prompts | T1 | no | yes | done |
| T3 | Connect the list to the flight map: cursor, keys, focus and combat | T2 | yes | no | done |
| T4 | Add the Flight List setting and update the README | T3 | no | yes | todo |

T1 and T2 add code the player can't reach yet. T3 turns the feature on, with its saved setting on by default. **Temporary state
after T3, meant:** the setting has no row in the Settings window until T4.

## Shared decisions
The spec comes first. Names here are fixed.

### For coders
- **Who else uses it:** for every shared function whose behavior you change, search `Sofabound/` for each use and check it still works.
- **Changed tests:** update a pinned count, order or line only for what your task needs. Never loosen a pattern. Name each change in
  the hand-in.
- **Loading:** `tests/wow_stubs.lua`, `tests/static_spec.lua` and `tests/settings_window_spec.lua` are very large. Search for the
  function or the `describe`/`it` name, then read those parts. While working, run only the spec files you change. Run
  `.claude/scripts/check.sh` (exit 0, 0 pending) before handing in.
- `tests/wow_stubs.lua` is at Lua's limit of 200 locals: use `do` blocks or fields of `M`.

### Files
| File | What | From |
|---|---|---|
| `FlightListData.lua` | `ns.FlightListData`: reads Blizzard's flight points. No frames | T1 |
| `FlightListState.lua` | `ns.FlightListState`: pure grouping, selection and areas. No WoW API | T1 |
| `FlightListPanel.lua` | `ns.FlightListPanel`: the frame, rows, looks and footer. No keys, cursor calls or events | T2 |
| `FlightList.lua` | `ns.FlightList`: map lifecycle, focus, keys, cursor, combat, setting | T3 |

- TOC order: these four, in this order, after `RingEditorStyle.lua` and before `MinimapButton.lua`. Each task adds its own files and
  updates the order test in `tests/ring_editor_spec.lua` ("loads after Rings.lua (and RingPicker.lua) and before Settings.lua"), and
  any other order test that fails.
- Global frame names start with `SofaboundFlightList`: the panel is `SofaboundFlightListPanel`, the footer
  `SofaboundFlightListFooter`, the key buttons `SofaboundFlightList_Key<suffix>`.

### The model (T1, used by T2 and T3)
- `FlightListData.Read()` returns a list of points `{ index, name, cost, current }`, or nil when there is nothing to list. `index` is the
  map's own index, the `<n>` of `TaxiButton<n>`.
- A state has `slots` (headings `{ heading = text }` and points `{ point = <point> }`, in drawing order), `selected` (a slot number,
  or nil when the cursor is on something not listed), `last` (the last selected slot) and `area` (`"list"` or `"map"`).
- A zone is what follows the **last** ", " in a name (planner's choice: the spec only has names with one).
- "Still there" after a new read means the same index **and** the same name. If it isn't, the current point is selected, else the first.

### Safety rules (T2, T3)
- Blizzard's flight map is only read and anchored to: no hooks, scripts, writes, clicks or scrolling on it or its points, and no
  `TakeTaxiNode`. Its opening and redraws are noticed by our own `OnUpdate`, never by hooking it.
- The panel's parent is `UIParent`. It never joins `WindowFocus`, `UIPanelWindows` or `UISpecialFrames`, and never uses
  `ScrollList.AttachStick` (it stops the player walking).
- Only `FlightList.lua` binds keys or moves Blizzard's cursor.

### Release
No task changes the TOC version or `CHANGELOG.md`: the release step does both. T4 does all of `README.md`.

## Acceptance criteria map
| AC | Tasks |
|---|---|
| AC1 | T1 (points, prices, starting row), T2 (drawn), T3 (opens with the map) |
| AC2 | T1 |
| AC3 | T1 (moving), T2 (scrolling), T3 (keys, repeat) |
| AC4 | T3 |
| AC5 | T3 |
| AC6 | T1 (model), T3 (keys, following the cursor) |
| AC7 | T3 |
| AC8 | T3 |
| AC9 | T1 (no reachable points), T3 |
| AC10 | T3 (default, works at once), T4 (row, Defaults) |
| AC11 | T3, then the in-game test plan |
| AC12 | T2, T4 (the setting's row), then the in-game test plan |
| AC13 | T2 (drawing each state), T3 (entering each state) |
| AC14 | T3 |

For the test plan: no in-game combat step (P5, AC8). Do cover steps after a flight (AC11), LT/RT to the bags and back with the list open,
and targeting with LB/RB afterwards.

## Gaps
none. P5 (combat starting with the map open) is untested. The user accepted that risk on 2026-12-23.

## Questions for the user
none
