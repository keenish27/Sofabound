# Tasks for 038: Sofabound Settings window
Spec: docs/specs/038-settings-window.md

| Task | Title | Depends on | Sensitive | UI | Status |
|---|---|---|---|---|---|
| T1 | Share the ring editor's window parts and controller keys | none | yes | no | done |
| T2 | Add the shared footer order, the settings data and the focus model | none | no | yes | done |
| T3 | Build the Settings window with its checkbox and button rows | T1, T2 | yes | yes | todo |
| T4 | Add the select rows and the Defaults dialog | T3 | yes | yes | todo |
| T5 | Connect Settings with the ring editor | T4 | yes | yes | todo |
| T6 | Switch every entry point to the window and remove the old Options page | T5 | yes | yes | todo |
| T7 | Update the wording outside the window and the README | T6 | no | yes | todo |

T1-T4 add code the player can't reach yet. T5 adds the first way in, the editor's Settings button. **Temporary state after
T5, meant:** `/sofa settings` and Options > AddOns still show the old page. Both write the same saved values. T6 removes it.

## Shared decisions
The spec comes first. Names here are fixed.

### For coders
- **Who else uses it:** for every function, field or event whose behavior you change, search `Sofabound/` for each use and
  check it still works. Add a test where another module depends on the change.
- **Removed tests:** for every test you delete or weaken, check whether the addon still does what it covered. If it does, move
  or replace the test. Report both checks in your hand-in.
- **Loading:** `tests/wow_stubs.lua`, `tests/static_spec.lua`, `tests/settings_spec.lua` and `tests/ring_editor_spec.lua` are
  very large. Search for the function or the `describe`/`it` name, then read those parts. While working, run only the spec files
  you change; run `.claude/scripts/check.sh` (exit 0, 0 pending) before handing in. Read anything you need to be sure.

### Files
| File | What | From |
|---|---|---|
| `WindowParts.lua` (new) | the editor's reusable frames and art, no state | T1 |
| `WindowKeys.lua` (new) | override key buttons, press/release pairing, the poll, freeing the keys | T1 |
| `SettingsData.lua` (new) | pages, rows, texts, reading, writing, resetting. No frames | T2 |
| `SettingsState.lua` (new) | pure focus model and footer prompts | T2 |
| `SettingsWindow.lua` (new) | `ns.SettingsWindow`: frame, categories, rows, mouse, keys, footer | T3 |
| `SettingsSelect.lua` (new) | select rows, on `ChoiceBox` | T4 |
| `SettingsDefaults.lua` (new) | the Defaults dialog | T4 |
| `Settings.lua` (cut down) | the slash command, the one-row Options page, `SettingsPanel` code | T6 |

- TOC order: the `Window*` files just before `RingEditor.lua`; the new `Settings*` files after `MinimapButton.lua` and before
  `Settings.lua`. No new file name starts with `Ring` (`tests/static_spec.lua` counts those).
- `ns.SettingsWindow` has `Open(fromEditor)`, `Close()`, `Toggle()`, `IsShown()` and `Refusal()` (the text, or nil), like
  `ns.RingEditor`. Callers show the refusal: red through `RingBarActions.ShowError` (chat if that module is missing) from buttons,
  `ns.Print` from the slash command.
- Global frame names start with `SofaboundSettings`: the window is `SofaboundSettingsWindow`, the footer
  `SofaboundSettingsFooter`, the key buttons `SofaboundSettings_Key<suffix>`.

### Static checks to change on purpose
`tests/static_spec.lua` pins `_G` uses per file (`GLOBAL_LINES`), chat lines, shared tooltip calls, focus-art lines and where
`SettingsPanel` and `HideUIPanel` may appear. Update a pin only for the line your task needs, never loosen a pattern, and name
each change in the hand-in. `RingEditor.lua` is close to the local limit of "chunk size guard (spec 017)", and
`tests/wow_stubs.lua` is at Lua's own limit of 200: use `do` blocks or fields of `M`.

### Safety rules for the window
As the ring editor does today:
- Never open, bind or free keys in lockdown. Close at `PLAYER_REGEN_DISABLED` (before lockdown) and at a loading screen. If
  lockdown has already started, hide now and free the keys at `PLAYER_REGEN_ENABLED`.
- Override bindings only, on Sofabound's own owner frame. B and Y act on release, and only if the window got the press.
- No Blizzard settings templates, dropdowns, menus or smart-navigation calls, and no gamepad button or stick handlers.
- Opening calls `ns.Ring.CloseAll()` first, as the editor does.
- Never replace a saved table: modules hold references to them. Write only the key.

### Settings and the ring editor (T2, T3, T5)
**Can go back** is worked out each time it's needed, never stored: Settings was opened from the editor, and `rings.enabled` reads
as on. It decides both the footer (B Back or B Close) and what B does. Only closing the window clears "opened from the
editor"; turning rings off doesn't, so turning them on again brings B Back. The footer is redrawn after every value change, Defaults
included.

Whatever asks "is the ring editor shown" to keep off the controller keys must ask the same of Settings (T5 lists them). Coming
back with B reopens the editor on the ring that was selected (planner's choice: the spec names no ring).

### Resetting (T2, T4)
A reset covers the rows of the pages in scope, greyed ones included. It writes each value that differs from its default,
then calls each affected module function once. It never touches `rings.list`, a ring's own style, or `minimapButton.angle`.

### Release decision (AC14)
- **T7 does all of `README.md`.** No task changes the TOC version or `CHANGELOG.md`: `tests/release_spec.lua` fails when the
  newest changelog heading differs from the TOC version, so those two change together in the release step.
- **The release step differs from its default here.** It must:
  1. Set `## Version: 0.11.0` in `Sofabound/Sofabound.toc`.
  2. In `CHANGELOG.md`, **rename** the heading `## 0.10.1 — 2026-12-22` to `## 0.11.0 — <release date>`. Don't add a second section.
  3. Keep that section's five bullets, with setting names as in the spec's Pages table ("Minimap Button"), and add one to three
     bullets for this spec. No 0.10.1 heading or mention stays.
  4. Leave `README.md` alone, and commit only the TOC and the changelog.
- The user pastes the README changes into the CurseForge description by hand.

## Acceptance criteria map
| AC | Tasks |
|---|---|
| AC1 | T2 (data), T3, T4 (drawn) |
| AC2 | T2, T3 (checkboxes), T4 (selects) |
| AC3 | T2 (model), T3, T4 (mouse and controller) |
| AC4 | T3 (opens on Rings), T5 (editor), T6 (slash, minimap, Options) |
| AC5 | T6 |
| AC6 | T5 |
| AC7 | T3 (window), T4 (list, dialog), T5, T6 (refusals per entry point) |
| AC8 | T6 |
| AC9 | T2 (model, prompts), T3, T4; T5 (B Back, the editor's focus map) |
| AC10 | T2 (reset), T4 (dialog) |
| AC11 | T3, T4 |
| AC12 | T3, T4 (hidden for list and dialog) |
| AC13 | T6 (minimap tooltip, help text), T7 (the rest) |
| AC14 | T7 (README), release step (TOC, changelog) |
| AC15 | T2 (order and test), T3 (the new footer), T4 (dialog buttons) |
| AC16 | the in-game test plan (addon-tester) |

For the test plan: also cover S3's open part (dragging the minimap button in combat, then an ability), the tooltip on a narrow
screen if one is available, and that "Interface action failed" on the Options page in combat is a known, accepted risk.

## Gaps
none

## Questions for the user
none
