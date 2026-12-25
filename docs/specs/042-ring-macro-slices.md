# 042: Macro slices in rings

Status: Built
Client: WoW Forever, Interface 16001
Version bump: patch (0.12.0 → 0.12.1) (user decision, 2026-12-24)
Major UI change: yes (a ninth side tab in the Add slice picker, which has no room left for it)

## Goal
A controller player can put their own macros on an item ring and run them with a flick, in and out of
combat. Macros that open a Sofabound ring can't be added, so rings never nest.

## User stories
- As a controller player, I press A on an empty slot, go to the new **Macros** tab, pick my macro, and it
  appears in that slot with its icon and name.
- As a controller player, I open that ring, flick toward the macro, and it runs as it would from my action
  bar, in combat too.
- As a controller player, I don't see my rings' own macros in the list, and a note tells me why.
- As a controller player who taps out of habit, I get a red message telling me to flick instead.

## Behavior
1. **Macros tab.** The Add slice picker gets a ninth tab, **Macros**, last (after Emotes), reached like the
   other tabs: LB/RB without wrapping, or a click.
2. **Rows.** One row per macro, account ("General Macros") and character, with the macro's icon and name,
   sorted by name. A macro already in the ring is disabled like every other kind. When the same name exists in
   both lists, both rows show, told apart as in Design. When one list holds the same name twice, only the
   first that doesn't open a ring is listed: a saved slice couldn't tell them apart.
3. **Ring macros are hidden.** A macro **opens a ring** when its text contains `SofaboundRing`, in any case.
   The check reads the text, never the name, so renamed copies and longer macros that also open a ring are
   caught. It's one pure function, used by every path that adds or runs a macro slice.
4. **Note.** The tab always shows the picker's note line, saying that macros that open a ring aren't listed
   and that macros need a flick. Wording in Design.
5. **Adding.** A adds the macro through `Rings.AddEntry`, which repeats the ring-macro check. Dragging a
   macro from Blizzard's Macro window onto the editor adds it too; today that's refused. A ring macro dropped
   there is refused in red: "Rings can't hold a macro that opens a ring." Dropping a ring's tab back on itself
   still does nothing.
6. **Flick runs it.** Flicking to a macro slice closes the ring and runs the macro through the flick button's
   secure action. The slice follows the macro: a changed text runs the new text.
7. **Second tap doesn't.** The game won't run a macro from inside another, and the ring's own button is always
   pressed by a macro (`docs/client-facts.md`, secure snippets). A second tap on a macro slice closes the ring
   and shows red text:
   - with Use Slices With on Flick or Tap: "Flick the right stick to use a macro."
   - on Tap Only: "To use macros, set Use Slices With to Flick or Tap."
8. **Macro gone or changed.** A slice whose macro was deleted or renamed, or was edited so that it opens a
   ring, stays in its slot, greyed, and does nothing. It works again once a macro with that name that doesn't
   open a ring exists. Changes apply as soon as the game reports them, or when combat ends.
9. **Display.** Ring, flyout and editor show the macro's icon as the game reports it, and its name, with
   General or Character after it when both lists have that name. The tooltip shows only that. No count and no cooldown.
10. **No new setting and no new slash command.**

## Design
(From the ui-designer consult; tab size, tab icon and row labels chosen by the user, 2026-12-24. Export paths are relative to the export's `AddOns/`.)

**Side tabs**
- Macros is the ninth tab. All nine are drawn at scale **0.75** instead of 0.8 (`TAB.scale`): 41.25 px tabs with
  37.5 px icons, where they were 44 and 40. Top 32, gap 2, key icons 26 and inside 5 stay.
- Column height: 32 + 9 x 41.25 + 8 x 2 + 26 = 445.25 of the popup's 456 px. The flat fallback tabs use the same
  size and scale. This replaces spec 033's tab size.
- Label (tab tooltip and header): global `MACROS`, fallback "Macros"
  (`Blizzard_GameMenu/Shared/GameMenuFrame.lua:253`).
- Icon: `Interface/Icons/INV_Misc_Note_02`. The user preferred the Macro window's portrait
  (`Interface/MacroFrame/MacroFrame-Icon`), but only if it was first seen to look right (D1). It can replace this later.

**Rows**
- The picker's existing row: icon, name in `GameFontNormal`, no count, the usual "In Ring" look.
- Only when both lists have a listed macro of the same name, both show where they come from: "Heal (General)", then
  "Heal (Character)", after the Macro window's tab names. Editor slots, ring labels and flyout tooltips show the
  same, so two such slices can be told apart. A missing macro shows its plain name.

**Text**
- Note, on the existing two-line note line, with Flick or Tap: "Macros that open a ring aren't listed. To use a
  macro, flick the right stick toward it."
- Note with Tap Only: "Macros that open a ring aren't listed. To use macros, set Use Slices With to Flick or Tap."
- Empty line: "No macros to show."
- Red texts: as in Behavior 5 and 7, through the existing red error path.

**Missing macro** (deleted, renamed, or now opens a ring): one look for all three, the question-mark icon and the
saved name.
- Ring and flyout: the existing greyed look.
- Editor slot: icon desaturated at 0.5 shade, name in `GameFontDisableSmall`, reset on every draw because slots are
  reused. Editor slots don't grey other unusable slices today, and that stays.
- A working macro whose own icon is the question mark isn't greyed.

**Controller and states:** focus look, footer, sounds and mouse behavior don't change. RB is dimmed on Macros instead
of Emotes. The editor still closes in combat.

## Data & SavedVariables
- Saved slice: `{ kind = "macro", id = "<scope>:<name>" }` in the existing ring records
  (`SofaboundCharDB.rings.list`), where scope is `account` or `character`. The macro's number isn't saved: it
  changes when macros are added or deleted. Its text isn't saved either.
- No upgrade step. Going back to 0.12.0 deletes macro slices, because it drops kinds it doesn't know.

## Events / APIs involved
- `GetNumMacros`, `GetMacroInfo(index)` (name, icon, text), `Constants.MacroConsts` limits (already used).
- Secure action `type = "macro"`, run by Blizzard's `SECURE_ACTIONS.macro`, which passes `macro` to `RunMacro`.
  `macro` is the macro's **name** when only one macro has that name (compared in any case, both lists together,
  ring macros included) and the name doesn't read as a number. Otherwise it's the macro's current index.
- `UPDATE_MACROS`: refresh the macro slices, their icons and an open Macros tab. Sofabound's own ring macro
  edits fire it too, so a refresh with nothing changed must write nothing and leave an open ring open.
- `UIErrorsFrame:AddExternalErrorMessage` for red text (confirmed in and out of combat, spec 032).

## Combat & taint considerations
- Attributes change only out of combat, as for other slices. In combat, only the flick snippet sets the
  action.
- Every tap and flick clears `macro` first (the snippets already do), so one slice's macro can't leak into
  another's.
- Built as if macros can be changed in combat (M4). A name still finds the right macro when others are added or
  deleted, where an index would shift. What's left, until combat ends: a slice that needs an index (shared or
  number-like name) could run a different macro, and a macro edited to open a ring could open one.
- Nothing calls `RunMacro`, `RunMacroText` or `RunBinding` from addon code.

## Unproven client behavior
| Behavior the design needs | Why it's uncertain | Smallest in-game test (pass/fail) | Result |
|---|---|---|---|
| M1: a secure button with `type = "macro"`, clicked by a right-stick key binding, runs a saved macro out of combat, with the Macro window never opened | Only items, spells and toys have been run by flick. Text macros failed when a macro pressed the button (spec 015) | Test step 4 | by flick out of combat untested, risk accepted by the user (2026-12-24, and again 2026-12-25). Passed 2026-12-25 by flick in combat, and by A out of combat (spec 043) |
| M2: the same in combat | A different combat state | Test step 5 | **Passed** in game 2026-12-25, by flick and by A |
| M5: `macro` set to a name instead of an index runs that macro | Same action, different value | As M1, with the name | **Passed** in game 2026-12-25: by name, by flick in combat and by A in and out of combat. By index: by A in combat; by flick untested |
| M3: `GetMacroInfo` gives an addon the name, icon and text of a player's macro, and what icon it gives for a question-mark macro with `#showtooltip` | Only used on Sofabound's own macros so far | Test step 3 | names and icons not reported, risk accepted by the user (2026-12-24, and again 2026-12-25) |
| D1: `Interface/MacroFrame/MacroFrame-Icon` looks right as a side-tab icon | Blizzard only shows it as a round portrait, so its corners may be see-through | Test step 7 | risk accepted by the user (2026-12-24), untested; avoided by using the note icon |
| M4: whether macros can be edited, added or deleted in combat | If they can, a macro's number may shift while the ring can't be updated, so a flick could run the wrong macro | Test step 6 | untested, risk accepted by the user (2026-12-24, and again 2026-12-25); built as if they can (Combat & taint) |

Reference addons (read 2026-12-24, ideas only, no code copied): ControllerForever's comments say this client
won't run a macro from inside another. ControllerCompanion and ControllerPlus run macros from wheels whose use
button is bound straight to a key, as flick is, and they pass the macro's name. This supports M1, M2 and M5 but
doesn't confirm them. The user can't test for a while, so chose to build first and test the finished feature.

### In-game test (chat commands only)
Not needed before the build. Use it to find the cause if macro slices fail in the final in-game test.
Setup: don't open the Macro window after the `/reload`, and don't open a ring during the test.
1. In the Macro window, make a macro named `SBTest` with the question-mark icon and this text, using a spell
   you can cast on yourself at any time:
   ```
   #showtooltip
   /cast Your Spell
   ```
   Close the window and `/reload`.
2. Type these two lines:
   ```
   /run local b=CreateFrame("Button","SBT",UIParent,"SecureActionButtonTemplate") b:RegisterForClicks("AnyUp","AnyDown") b:SetAttribute("useOnKeyDown",false) b:SetAttribute("type","macro") b:SetAttribute("macro",GetMacroIndexByName("SBTest"))
   /run SetOverrideBindingClick(SBT,true,"PADRSTICKUP","SBT") SetCVar("GamePadStickAxisButtons","1")
   ```
3. `/dump GetMacroInfo(GetMacroIndexByName("SBTest"))`. Pass (M3): the name, an icon number and the macro's
   text. Note the number (134400 is the question mark).
4. Out of combat, push the right stick up and let go. Pass (M1): the spell casts, with no "Interface action
   failed", no blocked-action popup and no Lua error.
5. In combat, do the same. Pass (M2): as step 4.
6. Still in combat, open the Macro window and try to change `SBTest`'s text, then to make a new macro. Note
   what the game allows (M4).
7. Out of combat, type the line below. The macro icon is on the left and the note icon on the right. Pass (D1): the
   left one shows and looks right as a square icon.
   ```
   /run for i,p in ipairs{"MacroFrame/MacroFrame-Icon","Icons/INV_Misc_Note_02"} do local t=UIParent:CreateTexture() t:SetSize(50,50) t:SetPoint("CENTER",i*60,0) t:SetTexture("Interface/"..p) end
   ```

Remove: `/run SetCVar("GamePadStickAxisButtons","0")`, then `/reload`, then delete `SBTest`.

## Addon communication
None.

## Edge cases
- No macros, or only ring macros: the tab shows its empty line and the note.
- Macros not loaded yet at login: slices are greyed until `UPDATE_MACROS`.
- A macro that uses `/click` on an action bar button holding a ring macro: allowed. The game won't run that
  second macro, so no ring opens.
- A macro that only mentions `SofaboundRing` in a comment is hidden too. Accepted: the rule stays simple.
- An account macro in a ring works only on characters whose own ring has it: rings are per character.
- The first slice sets the ring's action bar icon, as for every kind.
- Macro names in any language: compared exactly as the game returns them.

## Out of scope
- **Pressing A to use a slice:** open the ring, point the stick, press A. The user wants this next, as its own
  spec after flick-only macros work (2026-12-24). A would go straight to the ring, so it should also run
  macros. It changes spec 025's rule that A does its normal action while a ring is open. The user agreed
  (2026-12-24) that it replaces using a slice by tapping: Use Slices With becomes Flick or Press A, Tap Only
  becomes Press A, and a second tap only closes the ring. Until then, tapping stays as described here.
- Running macros by second tap.
- Writing or editing macros in Sofabound.
- Cooldowns, counts or usability on macro slices.

## Acceptance criteria
- [ ] AC1: The picker's tabs are Items, Gear, Spells, Professions, Mounts, Pets, Toys, Emotes, Macros, by LB/RB
  (no wrap) and mouse, and all nine fit as Design says (unit tests; in-game visual check).
- [ ] AC2: The Macros tab lists account and character macros per Behavior 2, sorted by name, with ones already
  in the ring disabled, and shows its empty line when there are none (unit tests).
- [ ] AC3: The ring-macro check is a pure function: true for `SofaboundRing` in any case anywhere in the text,
  false for other text, empty text and nil (unit tests).
- [ ] AC4: Ring macros aren't listed, whatever their name, and `Rings.AddEntry` refuses one (unit tests).
- [ ] AC5: The Macros tab always shows Design's note for the current Use Slices With setting, the empty tab included
  (unit tests; in game it fits in two lines).
- [ ] AC6: Dropping a macro from the Macro window adds it; a ring macro is refused with Behavior 5's red text;
  a ring tab dropped on itself still does nothing (unit tests; in-game check).
- [ ] AC7: A flick to a macro slice sets `type = "macro"` with the right macro (name or index, per Events / APIs) on the flick button and closes
  the ring; the next flick or tap on another kind leaves no `macro` value behind (unit tests).
- [ ] AC8: A second tap on a macro slice runs nothing, closes the ring and shows Behavior 7's text for the
  current setting; other slices' second taps are unchanged (unit tests; in-game check).
- [ ] AC9: Deleting, renaming, or editing a macro to open a ring greys its slice, which then does nothing; undoing
  it restores the slice; adding or deleting other macros never makes a slice run a different macro, except
  the in-combat case under Combat & taint. In combat the update waits until combat ends (unit tests; in-game check).
- [ ] AC10: `UPDATE_MACROS` with nothing changed writes no attributes and leaves an open ring open (unit test).
- [ ] AC11: Macro slices survive a reload; malformed macro IDs are dropped on load (unit tests).
- [ ] AC12: In game, a flick runs a macro in and out of combat with no "Interface action failed", blocked-action
  popup or Lua error (`/reload` first).
- [ ] AC13: TOC, README, CHANGELOG and the What's New notes cover 0.12.1, and say macros need a flick.
- [ ] AC14: `.claude/scripts/check.sh` passes with 0 pending.

## Open questions
None.
