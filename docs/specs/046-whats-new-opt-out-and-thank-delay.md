# 046: What's New opt-out and thank-you delay

Status: Built (2026-12-27; approved by the user, 2026-12-27)
Client: WoW Forever, Interface 16001
Version bump: none (0.12.3 → 0.12.3). Joins the unreleased 0.12.3 (user decision, 2026-12-27)
Major UI change: yes (a new control in the What's New window that the controller must reach, and a new Settings row)

## Goal
Players can turn off the What's New window from the window itself, and automatic thank-yous feel less like a program sent them.

## User stories
- As a player who doesn't want What's New, I turn it off right where I see it, without looking for the setting.
- As a player who thanks others for buffs, I can have my character wait a moment first, as a person would.

## Behavior
### What's New: don't show it again
1. The What's New window has a small checkbox in its bottom left corner, **Don't Show After Updates** (user decision, 2026-12-27).
2. It's a shortcut to the **Show What's New** setting, the other way round: ticked means the setting is off. It saves at once, and
   the two always agree. There is no second saved value.
3. Ticking it doesn't close the window. Clearing the tick turns the setting back on.
4. It's there however the window was opened, and shows the current setting.
5. Once it's ticked, the window doesn't come back by itself, also when combat or a loading screen closes it.
6. `/sofa new` and Settings' button still open the window.

### Thank-you delay
7. A new setting, **Thank-You Delay**, says how long your character waits after the buff before the `/thank` emote (user decision, 2026-12-27):

   | Choice | Wait |
   |---|---|
   | No Delay | none, as before |
   | 1 Second | 1 second |
   | 2 Seconds (default) | 2 seconds |
   | 3 Seconds | 3 seconds |
   | Random | a new random time from 1 to 3 seconds for each thank-you, not only whole seconds |

8. The default also applies to players who already have thanking turned on (user decision, 2026-12-27).
9. Who is thanked is decided when the buff arrives, as in spec 040. The 5 minutes before the same player is thanked again count
   from then too.
10. Each thank-you waits on its own, so several players who buff you at once are each thanked.
11. A waiting thank-you is dropped, and not sent later, when combat starts (user decision, 2026-12-27), when a loading screen
    comes, or when Thank Players for Buffs is set to Off.
12. Changing the delay applies to the next buff. Thank-yous already waiting keep their time.

## Design
From the ui-designer (2026-12-27). Everything not listed is as specs 038, 040 and 041 have it. Measurements are UI units from the
window's top left: x right, y down.

### What's New: the checkbox
The window, notes list and inset don't change. Close moves from the centre to the bottom right, because a centred Close leaves too
little room beside it.

| Region | x | y | w | h |
|---|---|---|---|---|
| X icon (`ControllerUI.BUTTON_ICON_SIZE`) | 14 | 355.5 | 17 | 17 |
| Checkbox art | 34 | 352.5 | 24 | 23 |
| Label, left aligned, one line | 61 | centred on the box | its text, at most 251 | |
| Mouse area and hover band: box and label | 32 | 352 | to 4 past the text | 24 |
| Close button (was x 170) | 324 | 353 | 120 | 22 |

The box and label never move. The icon's place stays empty while the icon is hidden.

| Part | Art or font | Fallback |
|---|---|---|
| Box, tick, greyed tick | `checkbox-minimal`, `checkmark-minimal`, `checkmark-minimal-disabled`, as Settings | Settings' flat box and "X", scaled to fit |
| Label | `GameFontNormal`, gold; grey when greyed | As Settings' row labels |
| X icon | `ControllerUI.NewKeyIcon` with `PAD3` | The letter "X" |
| Hover | Settings' row band, through `WindowParts.AddHover` and `DrawBand` | none needed |

**Controller**
- **X** ticks and unticks the box (user decision, 2026-12-27). A and B still always close the window. There is no focus movement, arrow or footer.
- Why X: Blizzard's pop-ups give each button its own controller button and icon (A, B, X, Y) instead of a cursor
  (`Blizzard_StaticPopup/StaticPopupGamepad.lua`). Its pages with many controls use the D-pad cursor and A, as our Settings
  does. This window works like a pop-up. No Blizzard checkbox with its own controller button was found in the export.
- X acts on release, and only for a press that began in this window.
- The X icon shows exactly when Close's A icon does. Without LT/RT focus the icon hides and X is freed with the other keys. With
  Gamepad UI off there is no icon, but X still works, as A and B do.
- The X icon left of Close's A icon is on purpose, though footers put A first: this is a checkbox beside a button, not a footer.

**The wait against accidental presses** (changes spec 041's "Avoiding an accidental close" and its AC14)
- When the window opens by itself, the checkbox is greyed together with Close, and X and clicks on it do nothing until **A, B and
  X** have been left alone for a second. A greyed checkbox still shows its saved state.
- Opened by the player, there is no wait.

**Mouse and sounds**
- Clicking the box or its label toggles it. There is no tooltip.
- Ticking plays `IG_MAINMENU_OPTION_CHECKBOX_ON`, unticking `IG_MAINMENU_OPTION_CHECKBOX_OFF`.

**Shared code**
- Settings and What's New use one checkbox drawing helper. Settings must look the same afterwards.
- The checkbox reads and writes through `SettingsData`'s `whatsNew.enabled` row, so there is one way of saving and applying it.
- X isn't added to `WindowKeys.STANDARD_BINDINGS`, which Settings uses too.

### Settings: the Social page
| # | Label | Control | Default | Child of | Saved in `SofaboundDB` |
|---|---|---|---|---|---|
| 1 | Thank Players for Buffs | unchanged | Off | | `buffThanks.who` |
| 2 | Thank-You Delay | select: No Delay, 1 Second, 2 Seconds, 3 Seconds, Random | 2 Seconds | 1 | `buffThanks.delay` |

Tooltip description (" / " is a line break, bold is white, the rest is gold):

> How long your character waits after the buff before using the /thank emote. / **Random:** 1 to 3 seconds, different each time. /
> If combat starts during the wait, the thank-you is skipped.

- The row is greyed and skipped while row 1 is Off, and keeps its value. Any other value of row 1 enables it. `SettingsData` can only
  match one parent value today, so it needs a way to say "any value but this one".

### Release notes
A new note in the 0.12.3 What's New text:

| Heading | Text |
|---|---|
| Thank-You Delay | If your character thanks players for buffs, they now wait 2 seconds first. Pick another delay, or none, on the Social page of Sofabound Settings. |

## Data & SavedVariables
- `SofaboundDB.buffThanks.delay`: `"none"`, `"1"`, `"2"`, `"3"` or `"random"`. Default `"2"`, merged into existing saves. An
  invalid value counts as the default.
- `SofaboundDB.whatsNew.enabled`: unchanged, now also written by the checkbox.

## Events / APIs involved
- `C_Timer.After` for the wait, and `math.random` for Random.
- `C_ChatInfo.PerformEmote`, as spec 040.

## Combat & taint considerations
- No emote is sent in combat. Combat is checked again when the wait ends.
- Only the plain name and GUID already read from the buff are kept while waiting. No secret value is stored.
- The checkbox is our own unprotected control. The window still closes when combat starts.

## Unproven client behavior
| Behavior the design needs | Why it's uncertain | Smallest in-game test (pass/fail) | Result |
|---|---|---|---|
| D1: `PerformEmote` with a name works from a `C_Timer` callback | Only seen from a `UNIT_AURA` handler | Final in-game test: a player buffs you with the delay at 2 Seconds. Pass: the emote names them 2 seconds later, with no blocked-action message | confident (2026-12-27: it already works with no button press, from an insecure handler, in `docs/client-facts.md`, "Mounts and emotes"; a timer callback is the same insecure code). **Passed in game 2026-12-28**, out of combat |

| D2: X in a window that opened by itself after login | Only A and B were seen there | Final in-game test: after an update, wait for the icons, then press X. Pass: the box ticks, and X does nothing else | confident (2026-12-27: `docs/client-facts.md` covers X on our own buttons in our own window (spec 033 P8-P11), and the keys and focus of this window (spec 041)). **Passed in game 2026-12-28**, out of combat |

The final in-game test also checks the look: the label's width, the box at 24x23, and the X icon near the window's left border.

## Addon communication
None.

## Edge cases
- The caster walks away, leaves your group or logs out during the wait: the emote is still sent, and Blizzard decides what it does.
- You log out or reload during the wait: nothing is sent.
- Defaults in Settings turns Show What's New back on. The checkbox is clear the next time the window opens.

## Out of scope
- Other delays, or typing a number.
- Showing that a thank-you is waiting.
- Thanking for buffs received in combat.

## Acceptance criteria
- [ ] AC1: Each time What's New opens, its checkbox is ticked exactly when Show What's New is off.
- [ ] AC2: X, a click on the box and a click on its label each toggle it. It saves at once, plays the right sound and leaves the window
      open. Settings then shows the same choice.
- [ ] AC3: Ticked in a window that opened by itself, the window doesn't come back after combat, a loading screen, `/reload` or the next
      update. `/sofa new` and Settings' button still open it.
- [ ] AC4: When the window opens by itself, the checkbox and Close are greyed until A, B and X have been left alone for a second. X, A, B
      and clicks on either do nothing until then. Opened by the player, there is no wait.
- [ ] AC5: The X icon shows and hides together with Close's A icon, and the box and label don't move. Without LT/RT focus X is freed, and
      it comes back with focus.
- [ ] AC6: Close is at the bottom right. A, B and Close still close the window, and go back to Settings if its button opened it.
- [ ] AC7: Settings' own checkboxes look and act as before.
- [ ] AC8: No Delay thanks at once. 1, 2 and 3 Seconds thank once, after that time. Random waits a new time from 1 to 3 seconds for each.
- [ ] AC9: The delay is 2 Seconds for new and existing saves, and for an invalid saved value, which raises no error.
- [ ] AC10: Combat, a loading screen, or setting Thank Players for Buffs to Off during the wait drops the thank-you for good.
- [ ] AC11: Two players who buff you during the same wait are each thanked. A second buff from the same player during it adds nothing.
- [ ] AC12: Changing the delay doesn't change a wait already running.
- [ ] AC13: The Social page has Thank-You Delay as in Design, greyed and skipped only while Thank Players for Buffs is Off. It keeps its
      value then, and the page's Defaults sets it to 2 Seconds, also while greyed.
- [ ] AC14: README, CHANGELOG and the 0.12.3 What's New notes cover the changes. The new note keeps spec 041's length limits.
- [ ] AC15 (in game): with 2 Seconds, the emote names the player who buffed you, with no blocked-action message or Lua error.

## Open questions
None.
