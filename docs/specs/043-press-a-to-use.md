# 043: Press A to use a slice

Status: Approved
Client: WoW Forever, Interface 16001
Version bump: none (joins the unreleased 0.12.1 with spec 042; user decision, 2026-12-25)
Major UI change: yes (a button prompt on rings and flyouts, and a new settings row)

Branch `spec/043-press-a-to-use`, made from `spec/042-ring-macro-slices`, not `main` (user decision). Spec 042 is
built but not tested in game: both are tested together. Approved 2026-12-25 by the user, who is away during the build
and asked for remaining choices to be made without them and listed under "Decisions made for the user".

## Goal
A controller player can use a ring slice by pointing at it and pressing A, macros included. This replaces using a
slice by tapping the ring's button a second time, which can't run macros.

## User stories
- As a controller player on Press A, I push the right stick toward a slice, let go, see it stay lit, and press A.
- As a controller player on Press A, I press B to close the ring without casting what's on my B button.
- As a controller player, I see "A Use" and "B Close" on an open ring, and can hide them on flyouts.
- As a player who used Tap Only, I'm on Press A after updating, and What's New tells me.

## Behavior
1. **Setting.** Use Slices With offers **Flick** (default) and **Press A**, instead of Flick or Tap and Tap Only. Saved
   Flick or Tap becomes Flick, and saved Tap Only becomes Press A.
2. **The ring's button.** In both modes a tap opens the ring, and another tap only closes it, wherever the stick
   points. It never uses a slice. Tapping another ring's button still switches to that ring.
3. **Flick** is otherwise unchanged: pushing and letting go uses the slice, and A and B behave as today.
4. **Aiming in Press A mode.** Pushing the stick past about halfway lights the slice it points at, with the same aiming
   as Flick. The slice stays lit after the stick is let go, until another push moves it or the ring closes. Letting go
   uses nothing. Pointing at an empty slot lights nothing and forgets the last lit slice.
5. **A** (Press A mode) uses the lit slice on the press and closes the ring, in and out of combat, for every kind of
   slice, macros included. It works with the stick held or let go. What's lit is always what A uses.
6. **A with nothing lit** does nothing, and the ring stays open, in and out of combat.
7. **B** (Press A mode) only closes the ring. Its normal action doesn't run.
8. **A never does its normal action** (jump, an ability, a click in a window) while a ring is open in Press A mode.
   Every other button works as today.
9. **A stick already pushed when the ring opens** sends no key (`docs/client-facts.md`). The slice it points at is lit
   while it's held, and A uses it. If the player lets go first, nothing is lit until the next push.
10. **A ring whose own button is A or B.** The press that opens the ring never uses or closes it. After that, A uses
    and B closes, so a ring on A is closed with B.
11. **Macros** (changes spec 042, Behavior 4 and 7). They run by flick or A. The red texts about flicking go, and the
    Macros tab's note is only "Macros that open a ring aren't listed."
12. **Hint.** In Press A mode a line reads "A Use" and "B Close", with button icons, the whole time a ring or flyout is
    open. Rings always show it. Flyouts show it when the new setting is on. Flick mode never shows it.
13. **New setting: Flyout Button Hints,** a checkbox under Use Slices With, on by default. It's greyed, and keeps its
    value, while Use Slices With is Flick or rings are off.

## Design
Decided with the user (2026-12-25), after comparing the reference addons:
- **Pattern:** ControllerCompanion and ControllerForever show one line with both buttons, not an icon beside the slice's
  name. ControllerForever's Totem Bar flyout does the same, on the side of the bar away from its icons.
- **Ring style:** the line is centered under the ring, clear of the bottom slice's label.
- **Flyout style:** the line is centered just above the flyout. If it wouldn't fit on screen there, it goes below.
  The flyout itself doesn't move.
- **Look:** Sofabound's existing key icons and footer text style (`ControllerUI`), so it follows the player's
  controller type. No X on the ring's action bar button.

**Still to add before planning:** run ui-designer (consult) for sizes, offsets, background, strings and the
settings row's wording, and write the result here. Where it offers choices, take its recommendation unless it conflicts
with this spec, and list it under "Decisions made for the user".

## Data & SavedVariables
- `SofaboundDB.ringFlick` keeps its name and values: true is Flick, false is Press A. No upgrade step, and an older
  version reads false as Tap Only.
- New account-wide boolean for Flyout Button Hints, default true. Anything that isn't a boolean becomes the default.
- Rings don't change.

## Events / APIs involved
- `SetBindingClick` from the ring header for `PAD1` and `PAD2`, as B and the stick keys are bound today.
- `GamePadStickAxisButtons` is now turned on while a ring is open in **both** modes, by spec 026's rules. Without it,
  secure code can't know the lit slice in combat once the stick is let go.
- Secure actions `item`, `spell`, `toy` and `macro` on the button A presses. Pets, mounts and emotes run from its
  insecure PostClick, as for the flick buttons.

## Combat & taint considerations
- Only the restricted snippets bind keys, choose the slice and set the action in combat. The header stays the only
  binding owner, and every close path clears A, B and the stick keys.
- The lit slot is stored on the header by the secure aim, and the display reads that, so they can't disagree.
- A must act on the press edge whatever `ActionButtonUseKeyDown` says. Clear every action value first, so nothing leaks
  from an earlier slice.
- The out-of-combat check that closes a ring after a button press (`RingPress`) must not close it for A in Press A mode.
- The hint is plain, unprotected and mouse-free, built out of combat. Only its visibility and side change in combat.
- No stick or gamepad button handlers, and no `RunBinding`.

## Unproven client behavior
All accepted untested by the user on 2026-12-25 ("Yes" to building with these checked in the final in-game test).

| Behavior the design needs | Why it's uncertain | Smallest in-game test (pass/fail) | Result |
|---|---|---|---|
| N1: `PAD1` bound from the open snippet clicks our button and uses the lit slice, in and out of combat | Confirmed for `PAD2` and the stick keys (specs 008, 026), not for A. ControllerForever and ControllerCompanion bind A this way | Press A, a spell slice, in and out of combat. Pass: it casts, with no error | risk accepted by the user (2026-12-25) |
| N2: A runs a macro slice | Rests on spec 042's M1, M2 and M5, also untested | The same with a macro slice | risk accepted by the user (2026-12-25) |
| N3: A doesn't also jump or press its action bar button, on the press or the release | The ring's bindings are gone by the time A is released, so the release may reach what's under it | Use a slice standing still, with an ability on A and with none. Pass: only the slice runs | risk accepted by the user (2026-12-25) |
| N4: B only closes, though Blizzard's bar buttons are watched | Spec 023 stopped binding B once they are | Press B with an ability on it. Pass: the ring closes and nothing casts | follows from the user's B decision (2026-12-25); B bound this way was confirmed in spec 008 |

## Addon communication
None.

## Edge cases
- The mode can only change with no ring open: the settings window closes rings and doesn't work in combat.
- Combat starting or ending with a ring open keeps the ring and the lit slice, unless the ring closes as it does today.
- A slice that can't be used (missing macro, unowned pet) can be lit. A closes the ring and nothing runs, as Flick does.
- If another addon has taken the flick buttons' names, Press A still works while the stick is held.
- With Alt-Z the ring's display is hidden, but its buttons behave as today.
- A flyout that opens in the middle of the screen follows the flyout rules and setting.

## Out of scope
- Choosing a button other than A, or aiming with the D-pad.
- A setting to hide the hint on rings (user decision: rings always show it).
- Keeping the ring open after using a slice.
- Prompts in Flick mode.

## Acceptance criteria
- [ ] AC1: Use Slices With offers Flick and Press A. Saved true reads as Flick, false as Press A, anything else as
  Flick (unit tests).
- [ ] AC2: In both modes a second tap closes the ring and sets no action, for every kind of slice and any stick
  position (unit tests; in-game check).
- [ ] AC3: Flick still uses slices as before, and an open ring in Flick mode never binds A (unit tests).
- [ ] AC4: In Press A mode, letting go of the stick uses nothing and the slice stays lit. A later push moves it, and an
  empty slot clears it (unit tests; in-game check).
- [ ] AC5: A sets the lit slice's action for each kind, on the press only, closes the ring, and leaves no value from an
  earlier slice (unit tests).
- [ ] AC6: The lit slot and the slot A uses are the same in every state, including a stick pushed before opening (unit
  tests).
- [ ] AC7: A with nothing lit runs nothing and leaves the ring open, and `RingPress` doesn't close it (unit tests;
  in-game check).
- [ ] AC8: In Press A mode B closes the ring through the close button, also when Blizzard's bars are watched. In Flick
  mode B is unchanged (unit tests; in-game check).
- [ ] AC9: Every close path clears A, B, the stick keys and the lit slot, and puts `GamePadStickAxisButtons` back (unit
  tests).
- [ ] AC10: The press that opens a ring from A or B never uses or closes it (unit tests; in-game check).
- [ ] AC11: The hint shows per Behavior 12 in each mode, style and setting, and the flyout's goes below when there's no
  room above (unit tests; in-game visual check).
- [ ] AC12: Flyout Button Hints defaults to on, is greyed per Behavior 13, keeps its value, and is reset by Defaults
  (unit tests).
- [ ] AC13: No text in the addon, README, CHANGELOG or What's New still says to tap again to use a slice, names Flick
  or Tap or Tap Only as a current choice, or says macros need a flick (search; unit tests for the addon's own texts).
- [ ] AC14: The 0.12.1 CHANGELOG entry, README and What's New cover specs 042 and 043, and tell Tap Only players they're
  now on Press A. The TOC stays at 0.12.1.
- [ ] AC15: In game, A uses an item, spell, toy, pet, mount, emote and macro slice (pets and mounts out of combat), with
  no "Interface action failed", blocked-action popup or Lua error (`/reload` first).
- [ ] AC16: One in-game test plan covers specs 042 and 043 together, riskiest checks first, and replaces the steps of
  test plan 042 that this spec makes wrong.
- [ ] AC17: `.claude/scripts/check.sh` passes with 0 pending.

## Decisions made for the user
The user asked on 2026-12-25 to have choices made while away, and to review them here. Add each one with its reason.
- **Aiming reuses Flick's halfway push**, not the planned 80% push: the stick keys only report at about halfway, so a
  firmer push couldn't be seen. (The user was told on 2026-12-25.)
- **The hint line stays bright when nothing is lit.** It's a legend, as in the reference addons.
- **A ring placed on A is closed with B**, because A means "use" while it's open.
- **Flyout Button Hints is on by default** and greyed in Flick mode rather than hidden, like the other dependent settings.

## Open questions
None.
