# 043: Press A to use a slice

Status: Built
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
    open. The Ring display always shows it. The flyout display shows it when the new setting is on. (A Flyout ring that
    had to open in the Ring display counts as Ring.) Flick mode never shows it.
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

### Hint line
- **Built from** `ControllerUI.NewFooter` with keys `PAD1` ("A") and `PAD2` ("B"), drawn with `SetFooterPrompts`: 24 px
  key icons, gold `GameFontNormal` labels 4 px after them, 15 px between the prompts, 10 px padding, 44 px high.
- **Background:** the footer's own dark slot and border (`gamepad-footer-slot-bg`, `gamepad-footer-slot-frameneutral`), so
  it stays readable over the world and action bars. If either is missing: the footer's flat black at 60%.
- **Strings:** A is `CONTEXT_ACTION_LABEL_USE`, else "Use". B is `FRAME_ACTION_CLOSE`, else `CLOSE`, else "Close": the
  labels Blizzard's bag footer uses. Both prompts always look enabled, also when nothing is lit.
- **One per display:** a child of the Ring display's overlay, and a child of the flyout's root. Each is unnamed,
  mouse-free, unprotected, and anchored only to its parent's art, never to the ring's protected frame, an action bar
  button or a Blizzard frame. It takes its parent's strata (DIALOG) and scale, one level above the parent.
- **Drawing:** text and icons are drawn out of combat: when built, and again at each opening out of combat, so a changed
  controller shows. An opening in combat only shows or hides it and, for a flyout, picks its side. A controller changed
  during a fight shows its icons at the next opening after it.
- **Showing:** it appears and goes with the ring, with no fade and no sound. Alt-Z hides it too.
- **Enable Gamepad UI off:** it still shows, because rings work then too. With no icon for a button, it shows a gold "A" or "B".
- If it can't be built, the error is reported and the ring works without it.

### Where it goes
- **Ring style:** centered under the ring, its top 6 px below the wheel art's bottom edge, mirroring the ring's name above.
  Without the art: 216 px below the ring's center. The bottom slice's label is a fixed box of two lines at most, ending
  210 px below the center, so a long name can't reach the hint. Nothing is drawn in the ring's center.
- The ring is always centered on the screen, and the hint ends about 280 px below its center, so it fits. As a safeguard
  it's clamped to the screen: the hint moves up, never the ring.
- **Flyout style:** centered above the flyout, its bottom 4 px above the flyout's 200 px box. If the hint's top would pass
  the top of the screen (the flyout's center is less than 148 px from it), it goes below: its top 4 px under the box.
- The side is chosen once per opening, right after the flyout is placed, and then stays. If the position can't be read, it
  goes above. A flyout always opens as a circle around its button, so there's no other direction to handle. One in the
  middle of the screen has room above.
- The flyout is already kept on screen and is wider than the hint, so the hint can't pass the left or right edge.
- **What it can cover:** part of a neighboring action bar while the ring is open, but not the flyout's icons. Flyouts
  show no slice names. Blizzard's tooltip keeps its normal place and draws in front if they ever meet.
- **Which rings:** the display in use decides. A Flyout ring that had to open in the Ring display counts as Ring style.

### The lit slice
- No new art. A slice that stays lit keeps today's look: the wheel highlight, or the flyout's highlight, arrow and pointer.
- In a flyout, the lit slice's tooltip stays up after the stick is let go, until another slice is lit or the flyout closes.
- Pointing at an empty flyout slot shows the grey pointer only while the stick points there. After that nothing is lit.

### Settings, Rings page
- **Controller Item Rings** (new description): "Tap a ring's macro on an action bar to open it, and again to close it."
- **Use Slices With:** choices **Flick**, then **Press A**. Description (lead-ins in white, as today):
  - "Flick: push the right stick toward a slice and let go to use it."
  - "Press A: push the right stick toward a slice, then press A to use it. B closes the ring."
  - "Both change a game controller setting while a ring is open."
- **Flyout Button Hints:** a checkbox between Use Slices With and Ring Editor, indented like them. Description:
  - "Show what A and B do beside an open flyout. The Ring style always shows it."
  - "Only used when Use Slices With is set to Press A."
- **Greyed:** as today's dependent rows: grey label and grey tick, the tick keeps its value, the controller skips the row,
  and a mouse still shows the description. It updates as soon as Use Slices With changes.

### Other texts
- **Macros tab note,** in both modes: "Macros that open a ring aren't listed."
- **Removed:** "Flick the right stick to use a macro." and "To use macros, set Use Slices With to Flick or Tap."
- **What's New, 0.12.1,** three notes in this order:
  - **Macros in Rings:** "Rings can now hold your macros. In the ring editor, choose one on the new Macros tab, or drag it
    from the Macro window. Macros that open a ring can't be added."
  - **Press A to Use a Slice:** "New choice for Use Slices With, on the Rings page of Sofabound Settings: push the right
    stick toward a slice, let go, then press A to use it or B to close the ring."
  - **Tapping Again Closes the Ring:** "Tapping a ring's button again now only closes it. If you had Tap Only, you now have
    Press A. Flick or Tap is now Flick: let go of the stick to use a slice."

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
  It's anchored to our own unprotected overlay or flyout root, not to the protected ring frame.
- No stick or gamepad button handlers, and no `RunBinding`.

## Unproven client behavior
N1-N4 were accepted untested by the user on 2026-12-25 ("Yes" to building with these checked in the final in-game test).
N5 was found during the build and accepted untested by the user on 2026-12-25.

| Behavior the design needs | Why it's uncertain | Smallest in-game test (pass/fail) | Result |
|---|---|---|---|
| N1: `PAD1` bound from the open snippet clicks our button and uses the lit slice, in and out of combat | Confirmed for `PAD2` and the stick keys (specs 008, 026), not for A. ControllerForever and ControllerCompanion bind A this way | Press A, a spell slice, in and out of combat. Pass: it casts, with no error | **Passed** in game 2026-12-25: a spell slice, in and out of combat |
| N2: A runs a macro slice | Rests on spec 042's M1, M2 and M5, also untested | The same with a macro slice | **Passed** in game 2026-12-25: a macro by name in and out of combat, and by index in combat |
| N3: A doesn't also jump or press its action bar button, on the press or the release | The ring's bindings are gone by the time A is released, so the release may reach what's under it | Use a slice standing still, with an ability on A and with none. Pass: only the slice runs | **Passed** in game 2026-12-25: no jump standing still, in and out of combat; with an ability on A and the trigger held, only the slice ran (in combat only) |
| N4: B only closes, though Blizzard's bar buttons are watched | Spec 023 stopped binding B once they are | Press B with an ability on it. Pass: the ring closes and nothing casts | **Passed** in game 2026-12-25, in combat, with an ability on B and the trigger held. Out of combat not tested |
| N5: a Blizzard pop-up (such as a party invite) that comes or goes while a Press A ring is open doesn't take A from it | Blizzard's pop-ups bind A for themselves, and nothing here has shown which binding wins. Worst case, with the Auction House's Buy dialog up, A buys the item | 1. Ring open, slice lit, a second player sends a party invite, press A. Pass: the slice is used and the invite stays. 2. The same with the Buy dialog up for a very cheap item: let the invite time out, then `/dump GetBindingAction("PAD1", true)`. Pass: it names `SofaboundRing_Use`, and A buys nothing. If it fails: out of combat, close the ring from `Rings.lua`'s watcher when a Press A session no longer owns `PAD1` | untested with a pop-up that comes or goes; **risk accepted by the user (2026-12-25)**. With the Buy dialog already open, A used the slice and bought nothing (passed 2026-12-25) |

## Addon communication
None.

## Edge cases
- An open ring keeps the mode it opened with. The settings window closes rings and doesn't work in combat, but without
  controller focus it doesn't close them, so a mouse click could change the setting with a ring open.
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
- [ ] AC11: The hint shows per Behavior 12 in each mode, display and setting. The flyout's goes below when there's no
  room above, and above when the position can't be read (unit tests; in-game visual check, with a flyout near the top
  edge and one in the middle of the screen).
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

From the design consult:
- **The hint has the footer's dark background.** Plain text would be hard to read over the world or an action bar.
- **The hint shows with Enable Gamepad UI off.** Rings work then too, and Behavior 12 says "the whole time".
- **The hint uses Blizzard's own button-prompt words** ("Use", "Close"), so it's translated where the client is.
- **The hint can cover part of a neighboring action bar.** Further away it would look separate from the ring. It takes no
  clicks and goes when the ring closes.
- **The flyout tooltip stays up while a slice is lit,** because it describes what A will use.
- **Controller Item Rings' description now says a second tap closes the ring,** the button's only other job now.
- **What's New 0.12.1 is rewritten as three notes,** because the current ones describe rules this spec removes.

From planning:
- **An open ring keeps the mode it opened with,** because the setting can be changed by mouse while a ring is open.
- **If another addon owns the A button's name, rings work as Flick,** or slices couldn't be used at all.
- **Once a slice is lit, only a push the game reports as a stick key moves it,** so a weak diagonal push may not. Following
  the live stick instead would light a slice that jumps back when the stick is let go.
- **Letting go of a stick pushed before opening lights nothing,** even on a diagonal, as Behavior 9 says.
- **The hint is also redrawn at openings where it isn't shown,** so its icons are right if the next opening is in combat.
- **The new setting is saved as `SofaboundDB.ringFlyoutHints`,** and `SettingsData` itself refuses changes while it's greyed.
- **README's "New in 0.11.0" loses the old choice names,** and older CHANGELOG entries stay as history. The 0.12.1 entry
  keeps its date.
- **A over an open, focused Blizzard window is treated as part of N1 and N3.** Only B is confirmed there (spec 008). It's
  among the first checks in the test plan.

From the build:
- **An open Press A ring keeps A and B from the Auction House's Buy dialog** (spec 006's buttons take them back when the
  ring closes). Otherwise A would have bought the item instead of using the slice.
- **A rare stick quirk is left as is.** The client sometimes sends a stick key's release as a press. A slice may then stay
  lit after a stick pushed before opening is let go, or not move on one push. A still uses exactly what's lit.
- **A hint that can't be built is left out until the next `/reload`,** with one error for each display. If it only fails at one opening, it's hidden
  for that opening and tried again at the next. The ring works either way.
- **The flyout's hint is kept on screen too,** because Sofabound's footers already are.
- **After Alt-Z, the flyout's hint picks its side again,** because the flyout itself is placed again then.

From the test plan:
- **Only part of the in-game test is marked must-do,** about 25-30 minutes with setup: What's New, N1-N5 and M1, M2, M3 and M5. The rest,
  M4 included, can wait, because time for in-game tests is short.
- **In the Auction House check, `/dump` comes before pressing A.** A is only pressed if it still belongs to the ring, so a
  failed check buys nothing.
- **Using a slice at the open flight map was added as an optional check,** because A there could otherwise buy a flight.

## Open questions
None.
