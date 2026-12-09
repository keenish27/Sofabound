# 032: Ring editor refusals as Blizzard's red error text

Status: Approved
Client: 16001
Version bump: none (joins the unreleased 0.9.4, with specs 030 and 031; user decision 2026-12-08)
Major UI change: no (no new or reworked frame, art, focus or footer: only where existing refusal
strings are shown. Their wording doesn't change.)

## Goal

When the ring editor can't do something, tell the player the way Blizzard's own UI does: red text in
the error area at the top of the screen (`UIErrorsFrame`), not a chat line. Spec 016's action-bar
placement already does this; this spec makes every ring editor refusal match it (raised by the
ui-designer's review of spec 031).

## User stories

- As a controller player adding a slice to a full ring, I see "… is full" in red where Blizzard shows
  "Not enough mana", without looking at chat.
- As a player whose chat is busy, editor refusals don't scroll away or clutter it; successes still
  leave a record in chat.

## Behavior

The rule (as spec 016 AC16): inside the ring editor, a **refusal or failure** goes to
`RingBarActions.ShowError`; a **success or information note** stays in chat (`ns.Print`). Texts are
unchanged.

1. `RingBarActions.ShowError(text)` (shipped in spec 016) changes to:
   - `UIErrorsFrame:AddExternalErrorMessage(text)` when `UIErrorsFrame` is a table and that method a
     function (Blizzard's own path for UI-side errors: red, and a repeat of the same text flashes the
     existing line instead of stacking a copy);
   - else today's `UIErrorsFrame:AddMessage(text, RED_FONT_COLOR:GetRGB())`;
   - else `ns.Print(text)`.
   Each call guarded with `pcall` as today. Non-string `text` does nothing. Placement's existing
   `ShowError` uses get this for free.
2. These editor paths call `ShowError` instead of chat on refusal (failure branch only):
   - **Add picker**: `ACTIONS.pickerAdd` when `Rings.AddEntry` refuses (ring full, duplicate, gear or
     emote refusals from spec 030/031, "Couldn't add …"). The picker stays open on the same tab and
     row, as today.
   - **Drag and drop onto the editor** (spec 018): `RingEditorDrag.CANT_HOLD_TEXT` and
     `AddEntry` refusals in `AddFromCursor`. The cursor keeps the item, as today.
   - **Slice edits**: `swap`, `moveToEnd`, `remove` failures; dragging a slice out of the window when
     `RemoveSlot` refuses. When it succeeds, its "Removed … from …" line stays in chat.
   - **Clear and Delete** confirm: `ClearRing` refusal; `Delete` refusal (its success line stays in
     chat).
   - **New ring**: `Rings.Create` refusal (e.g. `MAX_RINGS_TEXT`).
   - **Ring style**: `Rings.SetStyle` refusal (`RingEditorStyle.lua`).
   - **Place on action bar** (`RingEditorPlace.lua`): `COMBAT_TEXT`, `RingBarActions.UNAVAILABLE_TEXT`,
     `EnsureMacro`'s refusal message (`CHAR_MACROS_FULL_TEXT`, `MACRO_FAILED_TEXT`, …) and
     `MACRO_GONE_TEXT`.
   - **Ring tab drag** (`PickUpRingMacro`): `EnsureMacro`'s refusal message.
3. Stays in chat:
   - Every success line ("Added …", "Removed …", "Moved …", "Deleted …", "Renamed …", style set).
   - `EnsureMacro`'s `note` (`OldAccountMacroText`), on success **and** on refusal: it's information,
     not the refusal. On refusal, the red refusal shows first, then the chat note.
   - All slash command output, including `/sofa rings` when `RingEditor.Open` refuses (combat, rings
     off, unavailable), and the shared `Rings.*` functions when reached from `/sofa ring …`. Only the
     editor's call sites change; `Rings.lua` keeps returning messages and printing nothing new.
   - The rename box's refusal, which already shows in the confirm panel's own message line.
4. **Options "Edit rings" button** (`Settings.lua` `OnEditRings`): its refusals go red: combat
   (`Rings.COMBAT_TEXT`), unapplied Options changes (`UNAPPLIED_TEXT`), and `RingEditor.Open`'s
   off/unavailable refusal when the button opened it. How Open learns its caller (a parameter, or the
   button checking the same refusal first) is the planner's choice; `/sofa rings` must still print to
   chat.

**Order:** build after spec 031 (approved, not yet built), which adds gear refusals through the same
`AddEntry` paths with chat; this spec then moves them too.

## Design

None. Blizzard's existing error area and its red colour; no new art, strings or layout.

## Data & SavedVariables

None.

## Events / APIs involved

- `UIErrorsFrame:AddExternalErrorMessage(message)` (export
  `Blizzard_UIErrorsFrame/Mainline/UIErrorsFrame.lua:166`; used by Blizzard UI e.g.
  `Blizzard_ProfessionsCustomerOrders/Blizzard_ProfessionsCustomerOrdersForm.lua:472`).
- Fallback `UIErrorsFrame:AddMessage`, `RED_FONT_COLOR:GetRGB()` (already in `.luacheckrc` and
  stubs from spec 016). The stub's `UIErrorsFrame` needs `AddExternalErrorMessage`; check it against
  the export.
- Read-only use of the shared frame: no hooks, no writes to its fields, no `SetMessagesSuppressed`.

## Combat & taint considerations

- The editor and its actions run out of combat only (it closes on combat), so nearly every new red
  message is shown out of combat.
- Exception: the Options "Edit rings" button in combat shows `COMBAT_TEXT` red **in combat**. (The
  Options page itself already gives "Interface action failed" in combat; that open issue is separate
  and not changed here.)
- `AddExternalErrorMessage` is a plain mixin method on a shared Blizzard frame called from insecure
  code; it reaches `CheckAddMessage`/`AddMessage` only. No secure state, no protected calls.

## Unproven client behavior

| Behavior the design needs | Why it's uncertain | Smallest in-game test (pass/fail) | Result |
|---|---|---|---|
| R1: `UIErrorsFrame:AddExternalErrorMessage(text)` called from addon code shows red text with no errors or taint, **out of combat** and **in combat**; a repeat flashes rather than stacks. | Spec 016's red `AddMessage` path shipped, but its in-game check (016 test plan C4) wasn't explicitly run; `AddExternalErrorMessage` from addon code has never been tried. Combat is untested for both. | `/reload`, then out of combat: `/run UIErrorsFrame:AddExternalErrorMessage("Sofabound test")` twice in a row. Then attack a training dummy and run it again in combat. **Pass:** red "Sofabound test" in the top-centre error area each time; the second call flashes the existing line (one line, not two); no Lua error, no "Interface action failed", no blocked-action popup; casting an ability afterwards works. **Fail:** any of those missing. Nothing to remove afterwards. | passed (2026-12-08, user: red text out of and in combat, repeat flashed one line, no errors or failed-action messages, abilities cast afterwards) |

## Addon communication

None.

## Edge cases

- `UIErrorsFrame` missing, or both methods missing, or a call erroring: chat fallback (unit tested).
- A refusal with a nil or non-string message: nothing shown (as today's `Print`/`ShowError`).
- The same refusal twice quickly (A held on a full ring): one flashing line, not a stack.
- UI hidden (Alt-Z): the editor closes on Alt-Z anyway; out of scope.
- Error messages suppressed by another addon or Blizzard (`SetMessagesSuppressed`): the player sees
  nothing; accepted, as for Blizzard's own errors.
- Locale: strings unchanged (English), as today.

## Out of scope

- Changing any refusal or success wording.
- Slash command output (stays chat).
- Moving success lines out of chat, or adding sounds to errors.
- The Options page's combat "Interface action failed" issue.
- Refusals outside the ring editor and its Options button (rings themselves, AH features).

## Acceptance criteria

- [ ] AC1: `ShowError` calls `UIErrorsFrame:AddExternalErrorMessage(text)` when available; else
  `AddMessage(text, RED_FONT_COLOR:GetRGB())`; else `ns.Print(text)`; an error in either call falls
  through to the next; a non-string does nothing (unit tests for each branch).
- [ ] AC2: Add picker refusal (full ring, duplicate) goes to `ShowError`, not chat; the picker stays on
  the same tab and row (unit test).
- [ ] AC3: Drag and drop: `CANT_HOLD_TEXT` and `AddEntry` refusals go to `ShowError`; cursor not
  cleared (unit test).
- [ ] AC4: Swap, move-to-end, remove, slice drag-out, clear, delete and new-ring refusals go to
  `ShowError`; their successes (drag-out "Removed …", "Deleted …") go to chat (unit tests).
- [ ] AC5: Style refusal goes to `ShowError` (unit test).
- [ ] AC6: Place on action bar and ring tab drag: combat, unavailable, `EnsureMacro` refusal and
  macro-gone texts go to `ShowError`; the `OldAccountMacroText` note goes to chat, after the red
  refusal when both occur (unit tests).
- [ ] AC7: `/sofa rings` refused (combat, off, unavailable) prints to chat and calls no `ShowError`;
  the Options "Edit rings" button's refusals (combat, unapplied changes, off, unavailable) go to
  `ShowError` and print nothing to chat (unit tests).
- [ ] AC8: No ring editor file calls `ns.Print`/`Internal.Print` with a refusal any more: a static or
  unit test lists each remaining chat call in the editor files and they are all successes, notes or
  slash output (code review checks the list).
- [ ] AC9: `Rings.lua`'s public functions are unchanged; `/sofa ring add` to a full ring still prints
  its refusal in chat (unit test).
- [ ] AC10 (in game): out of combat, drag an item onto a full ring's tab, drag onto a ring an item it
  already holds, and drop an item the ring can't hold: each shows red text at the top of the screen and
  nothing new in chat; adding a slice successfully still prints "Added …" in chat. Dropping onto the
  full ring again at once flashes one line rather than stacking. No Lua errors or failed-action
  messages. (Changed 2026-12-08, user decision: the picker on a full ring, dimmed rows and New ring at
  the ring limit can't be reached in game; their refusals stay covered by unit tests.)
- [ ] AC11 (in game): in combat, `/sofa rings` prints the combat refusal in chat; Options > AddOns >
  Sofabound > Edit rings in combat shows it red (the separate Options-page failed-action message may
  also appear: note it, don't fail this on it).
- [ ] AC12: README "New in 0.9.4" gets a line for this; `CHANGELOG.md` too.

## Open questions

None.

Decided 2026-12-08 (user, during task planning): when rings are off or unavailable, the Options "Edit
rings" button **leaves Options open** and shows the reason in red above it, instead of closing Options
first. AC10's in-game steps use reachable refusals (see AC10).
