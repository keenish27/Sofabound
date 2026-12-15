# Tasks for 034: Auction House X shortcuts and the Sell slot jump
Spec: docs/specs/034-ah-x-shortcuts.md

| Task | Title | Depends on | Sensitive | UI | Status |
|---|---|---|---|---|---|
| T1 | Change the Sell placement into a cursor jump | none | yes | no | done |
| T2 | Remove the quantity picker | T1 | yes | no | done |
| T3 | Add the hold prompt and its ring to ControllerUI | none | no | yes | done |
| T4 | Add the X module: binding, tap and setting | T2 | yes | no | done |
| T5 | Add hold X: arm, re-check and press Blizzard's button | T4 | yes | no | done |
| T6 | Show the X footer and update the docs | T3, T5 | yes | yes | todo |

Why this order: T1 and T2 remove every write into Blizzard's panels, so the cause of the popup is gone first. The picker
goes before the new module because both bind X. The addon loads and works after every task.

Temporary states on this branch, all meant: after T2, X does nothing at the AH. After T4 and T5, X works with no prompt.

No task changes the TOC version: 0.10.0 is unreleased and shared with spec 033.

## Shared decisions

### Files and names (T2, T4-T6)
- New module: `Sofabound/AHXShortcuts.lua`, `ns.AHXShortcuts`, in the TOC where `AHQuantityPicker.lua` was (right after
  `AHBuyConfirm.lua`, before `StickScroll.lua`). Tests: `tests/ah_x_shortcuts_spec.lua`.
- Secure button `SofaboundAHX`, footer `SofaboundAHXFooter`. The binding owner and the update frame are unnamed.
- `AHSellPlace.lua`, `ns.AHSellPlace` and the variable `SOFABOUND_AHSELLPLACE_ENABLED` keep their names.

### When code runs (T1, T4-T6)
- Hooks on Blizzard frames (`HookScript` OnShow/OnHide only) and the focus callback only mark the module dirty. Its own
  `OnUpdate`, which runs only while the AH is shown, does the work on the next frame or at the 0.2 s poll. So no
  addon work happens inside Blizzard's display code or its secure click.
- Exceptions that act at once: the AH hiding, `PLAYER_REGEN_DISABLED` and the module's `SettingsChanged()`.
- `AHSellPlace.lua` already works this way. `AHSearchShortcuts.lua` is the model for binding and combat handling.

### Failing reads (T1, T4, T5)
A read that is missing or raises always gives the safe answer: a popup counts as shown, a button as unusable, a
box as not visible, and focus as lost. Each read of a Blizzard frame runs under `pcall`.

### The cursor call (T1, T4)
`SmartNavigation:SetTargetButtonForFrame(ah, <target>)` then `(ah, nil)`. Each is a bare statement alone on its line in a
small wrapper run under `pcall`, only out of combat and with the Combat addon restriction off (`CombatBlocked` in
`AHSellPlace.lua`). Each file's exact lines are listed in `SMART_NAV_TARGET_CALLS` in `tests/static_spec.lua`.

### Static checks on the AH modules (AC7; T1, T2, T4, T5)
- T1 adds one check for the spec's banned calls ("Combat & taint considerations", first two bullets), covering
  `AHSellPlace.lua`. T2 widens it to **every `AH*.lua` file in the TOC**, so T4's file is covered from the start.
- One exception: `AHSearchShortcuts.lua`'s single `bar.SearchBox:SetFocus()` (spec 028, confirmed in game, unchanged).
- After T2, no addon file names `C_AuctionHouse` at all. `PostButton` is banned everywhere until T4 allows it in
  `AHXShortcuts.lua`, as a plain field read only.

### Tests and stubs (all tasks)
- `tests/wow_stubs.lua`, `tests/static_spec.lua` and `tests/settings_spec.lua` are very large: search for the function or
  `describe`/`it` name, then read that part.
- Stubs are written from the Blizzard export (cite the path), never copied. `wow_stubs.lua` is at Lua's
  200-local limit: use a `do` block or fields on `M`.
- When you remove a test, check whether the addon still does what it covered. If so, keep or replace it. List
  removed tests with the reason in the hand-in.
- Shorten long header comments in the parts you change (CLAUDE.md "Comments"), and keep their warnings.

## Acceptance criteria map

| AC | Tasks |
|---|---|
| AC1, AC2 | T1 |
| AC3 | T4 (tap), T5 (a tap never presses a button) |
| AC4, AC5 | T5 |
| AC6 | T4 |
| AC7 | T1, T2, T4, T5 (see "Static checks on the AH modules") |
| AC8 | T2 (modules, row, references), T4 (the saved key) |
| AC9 | T4 (the new setting), T1 (`ahSellPlace` kept) |
| AC10 | In-game test plan (addon-tester); code in T1, T2, T4, T5 |
| AC11 | T6 (footer), T3 (how a prompt draws) |
| AC12 | T3 |
| AC13 | T6, T3; in-game test plan |
| AC14 | T6 |

## Notes for the test plan
- `/reload` before each taint check, because the failed-action message shows once per load (client-facts, "General").
- Let go of X exactly as a popup opens, as combat starts, and after switching tabs with X held: nothing is pressed.
- Place an item into a slot that already holds one.
- No WoW Token tests: tokens aren't in Forever (user, 2026-12-14).
- Open the ring editor over the AH and close it: X comes back.
- Hold ring (AC13), from the couch: it reads clearly around the X icon and lines up with the key art, the tip follows the
  end of the fill (its turning was never probed), and the glow is visible.

## Gaps
None. U1 to U7 passed in game. U8 (cancelling in `PreClick`) is a risk the user accepted on 2026-12-14.

## Questions for the user
None open. Answered 2026-12-14: T5 goes ahead without another in-game test (U8), and T6 adds the CLAUDE.md line.
