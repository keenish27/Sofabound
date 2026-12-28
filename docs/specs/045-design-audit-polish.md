# 045: Ring sounds and design audit polish

Status: Built (2026-12-27, v0.12.3; approved by the user 2026-12-27)
Client: WoW Forever, Interface 16001
Version bump: patch (0.12.2 → 0.12.3) (user decision, 2026-12-27)
Major UI change: no (sounds, wording and one highlight colour; footers only leave out prompts, which they can already do)

Source: the ui-designer's review of the whole addon (2026-12-08). This spec covers what was still open on 2026-12-27.

## Goal
Rings and Sofabound's windows sound, read and behave more like Blizzard's own controller UI.

## User stories
- As a controller player, I hear a ring open, close and move between slices, as with Blizzard's radial menu.
- As a player in combat, I see in red why tapping an empty ring did nothing.
- As a player in the ring editor, I only see the X, Y, LB and RB prompts that do something.

## Behavior
### Ring sounds
1. A ring in the **Ring** style plays Blizzard's radial menu sounds, in and out of combat:

   | When | Sound |
   |---|---|
   | The ring opens | `GAMEPAD_RADIAL_MENU_OPEN` |
   | The ring closes, for any reason | `GAMEPAD_RADIAL_MENU_CLOSE` |
   | A slice lights up | `GAMEPAD_RADIAL_MENU_HIGHLIGHT` |

2. A slice that stays lit plays nothing more. Moving to an empty slot or back to the center plays nothing. A greyed slice
   that lights up does play the sound, as Blizzard's does.
3. The **Flyout** style stays silent, like Blizzard's flyout.
4. Changing a ring's style, or building rings at login, plays nothing.
5. There's no setting: the game's own sound options apply (user decision, 2026-12-27).

### Greyed slices
6. In the Ring style, the highlight on a greyed slice is grey too. It changes at once if the slice becomes greyed or usable
   while lit.

### Empty rings
7. Tapping an empty ring when the editor can't open, such as in combat, shows red error text instead of a chat line.
8. The message is now "<Ring> is empty. Add slices with /sofa rings.", here and in the `/sofa ring` commands. The commands
   still print it in chat.

### Footers
9. In the ring editor (its Add Slice picker included) and the Settings window, Y and the LB/RB pair are hidden when they
   can't act, instead of greyed. X already is. For example, LB/RB "Ring" doesn't show with a single ring.
10. A and B keep their place. A is still greyed when it can't act, such as on Clear with an empty ring (user decision,
    2026-12-27). What each button does is unchanged.
11. Select, Back, Close and Cancel in those footers use Blizzard's own words, as the Flight List's footer does. Other labels
    keep today's text.

### Wording
12. A locked action bar button's message is "Jump (A) can't be changed." instead of "Blizzard doesn't allow changing Jump (A)."
13. `/sofa help` and `/sofa ring help` show "Sofabound:" only on the first line. Every command line reads
    "/sofa <command> - <Verb> …". `/sofa ring`'s line becomes "Manage your rings from chat (see /sofa ring help)".

## Design
None. It follows the audit and existing patterns: `ControllerUI.SetFooterPrompts` already leaves out a prompt that is nil.

## Data & SavedVariables
None.

## Events / APIs involved
- `PlaySound` with `SOUNDKIT.GAMEPAD_RADIAL_MENU_*` (export: `SoundKitConstants.lua`, played by `GamepadRadialMixin`). A
  missing sound or function plays nothing and raises nothing, as `RingEditorArt.PlaySound` already does.
- `Texture:SetDesaturated` on the highlight art, as `GamepadRadialMixin` does. The flat fallback highlight is left as it is.
- `ns.ShowError` for the empty ring.
- Text with fallbacks: `ACTION_LABEL_SELECT`, `FRAME_ACTION_BACK`, `FRAME_ACTION_CLOSE`, `FRAME_ACTION_CANCEL`.

## Combat & taint considerations
- The sounds and the grey highlight run from the ring display's own insecure code, which already runs in combat, inside
  the secure snippets too. They set no attributes or bindings and touch no protected frames.
- A sound must never stop a ring from opening, closing or being used, so every call is guarded.
- Nothing here changes a secure snippet, a binding or a Blizzard frame.

## Unproven client behavior
| Behavior the design needs | Why it's uncertain | Smallest in-game test (pass/fail) | Result |
|---|---|---|---|
| The three sounds play in combat from the ring display's scripts, with no blocked action | Sounds from our code have only been used in windows, out of combat | In combat: open a Ring-style ring, sweep the stick, use a slice. Pass: sounds, and no error or "Interface action failed" | risk accepted by the user (2026-12-27): checked in the final in-game test, and the sounds are easy to remove; passed in game with Flick (2026-12-27), Press A in combat not reported |
| Quick stick sweeps don't sound too busy | Only listening can tell | Sweep fast round a full ring. Pass: it sounds like Blizzard's Start menu radial | confident (2026-12-27: same sounds and rule as Blizzard's radial); listen in the final test; passed in game (2026-12-27) |
| The four Blizzard labels exist and suit our footers | Their values aren't in the export | `/dump ACTION_LABEL_SELECT`, and the other three | confident (2026-12-27: Blizzard's own footers use all four, and English fallbacks cover a missing one); read them in the final test; passed in game (2026-12-27) |

## Addon communication
None.

## Edge cases
- **Ring used, B, combat rules, a window or a loading screen closes it:** one close sound.
- **Another ring opens as one closes:** each plays its own sound.
- **Press A:** the slice that stays lit plays once. Going back to the center doesn't replay it.
- **Flick:** letting go and pushing toward the same slice again in an open ring plays again, as the slice lights up again.
- **UI hidden (Alt-Z):** any sound follows what the client does with hidden frames. Nothing may error.
- **No rings, or a single one:** no LB/RB prompt. LB and RB still do nothing.
- **Other languages:** the four Blizzard labels follow the client's language. The rest stays English, as today.

## Out of scope
- A sound with red errors. Blizzard's own windows show the same kind of error silently (user decision, 2026-12-27).
- A setting for the "Sofabound vX loaded." line at login.
- The Options > AddOns page's "Interface action failed" in combat.
- Footers in the Auction House, the Flight List and the Place panel, and the ring's Press A hint.
- The confirm button's wording: Yes and No already match Blizzard's (spec 033).

## Acceptance criteria
- [ ] AC1: Opening and closing a Ring-style ring plays the open and close sound once each, in and out of combat (unit
  tests with a `PlaySound` stub).
- [ ] AC2: The highlight sound plays once each time a slice lights up, and never for a slice that stays lit, an empty slot or
  the center (unit tests).
- [ ] AC3: A Flyout-style ring, a style change and building rings play none of these sounds (unit tests).
- [ ] AC4: With `PlaySound`, `SOUNDKIT` or a sound missing, or `PlaySound` raising, rings open, highlight and close without
  an error (unit tests).
- [ ] AC5: The highlight art is desaturated exactly when the lit slice is greyed, also when that changes while it's lit
  (unit tests).
- [ ] AC6: Tapping an empty ring in combat calls `ns.ShowError` with the new text and prints nothing in chat. Out of combat
  it still opens the editor (unit tests).
- [ ] AC7: "Add items with" is gone from the addon, and the `/sofa ring` commands print the new text in chat (unit tests).
- [ ] AC8: In every ring editor and Settings state, an X, Y or LB/RB prompt is either usable or absent. A and B are present
  wherever they are today, and A keeps its greyed look (unit tests on both `Prompts` functions).
- [ ] AC9: Those footers show the four Blizzard texts when the client has them and today's English otherwise (unit tests).
- [ ] AC10: The locked message is "<Action> (<button>) can't be changed.", and no text shown to players says Blizzard
  doesn't allow something (unit tests).
- [ ] AC11: Both help lists have the "Sofabound:" prefix on their first line only, and every command line has the
  "/sofa <command> - <Verb> …" form (unit tests).
- [ ] AC12 (manual): In game, in and out of combat, the sounds match Blizzard's radial, a flyout is silent, a greyed
  slice's highlight is grey, and an empty ring shows red text. No Lua errors, "Interface action failed" or blocked
  actions.
- [ ] AC13: What each button does in the editor and Settings is unchanged (existing tests pass).

## Open questions
None.
