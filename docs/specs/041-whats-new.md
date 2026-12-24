# 041: What's New window

Status: Built
Client: WoW Forever, Interface 16001
Version bump: none (0.12.0 → 0.12.0). Joins the unreleased 0.12.0 (user decision, 2026-12-23)
Major UI change: yes (a new window, and a new Settings page)

## Goal
After an update, players see once, in a few plain lines, what changed in Sofabound.

## User stories
- As a player who just updated, I see what's new without looking up the changelog.
- As a player who doesn't want this, I turn it off and it never opens by itself again.
- As a player who closed it too fast, I open it again from Settings or with a slash command.

## Behavior
1. **What's New** is one window with the notes for one version: the version number and a few short lines of text. It has no
   older versions, tabs or links. When a big release has more notes than fit, they scroll (user decisions, 2026-12-23).
2. It opens by itself at the first login after updating to a version with new notes, a moment after the loading screen (user
   decision, 2026-12-23).
3. It opens by itself once per account, not once per character. It counts as seen when the player closes it. If the player reloads
   or logs out with it open, or a loading screen closes it, it opens again at the next login or reload.
4. In combat it waits until the fight ends. If combat starts while it's open by itself, it closes and comes back after the fight.
5. It never opens by itself on a first install: there is nothing to compare with, and those notes count as seen.
6. A small release can come without notes. Then nothing opens, unless the player skipped the version the notes are for.
7. The setting **Show What's New** (default on) turns the automatic opening off. Notes that arrive while it's off count as seen, so
   turning it back on doesn't bring up old ones.
8. Two ways to open it at any time out of combat, also with the setting off:
   - `/sofa new` (`/sofabound new`)
   - the **What's New** button on Settings' General page
9. In combat those two don't open it and say "What's New can be opened after combat.": in red from the button, in chat from the
   command, as Settings does.
10. It is never open together with the ring editor or Settings. Opening one closes the other. If Settings' button opened it, closing
    it with A, B or Close goes back to Settings (user decision, 2026-12-23).
11. Settings gets a **General** page, first in the list, and the window opens on it instead of Rings. **Minimap Button** moves there
    from Rings and keeps its saved value (user decision, 2026-12-23).

## Design
From the ui-designer (2026-12-23), approved by the user from a mockup the same day, with scrolling added. It's a smaller Settings window:
same frame, art helpers, keys and focus code. The model is Blizzard's own What's New window (`Blizzard_SplashFrame`): titled
notes and one Close button. Measurements are UI units from the window's top left: x right, y down.

### Layout
| Region | x | y | w | h |
|---|---|---|---|---|
| Window, centred on the screen, strata DIALOG, clamped, not movable | 0 | 0 | 460 | 380 |
| Title "What's New in Sofabound", portrait (Sofabound icon), close X | the template's places | | | |
| Version line, "Version 0.12.0", left aligned | 66 | 34 | 380 | 16 |
| Notes inset | 8 | 60 | 444 | 288 |
| Notes list (clips its text) | 24 | 72 | 420 | 264 |
| Close button, centred | 170 | 353 | 120 | 22 |

- A note is a heading with its text 4 below it. The next heading is 14 below that text. Text wraps at the list's width minus
  `ScrollList.RESERVED`, so it never runs under the scroll bar.
- **Scrolling:** the window never changes size. Notes taller than the list scroll in our own `ScrollList`, and its bar shows only then.
  D-pad Up and Down move it by 60 a press, and the mouse wheel and the bar work too. It always opens at the top. The right
  stick isn't used: `ScrollList.AttachStick` stops the player walking.
- **Checked by a unit test:** at least 1 note; a heading is at most 40 characters and its text at most 170, with no line breaks, color
  codes or characters outside plain ASCII. The number of notes has no limit.

### Art
| Part | Art or font | Fallback |
|---|---|---|
| Window, inset, button, focus glow | `WindowParts`, as Settings | As Settings |
| Portrait | `Interface\AddOns\Sofabound\Media\Icon` | The ring editor's question mark, as Settings |
| Version line | `GameFontHighlight` | none needed |
| Note heading | `GameFontNormalLarge` (gold) | none needed |
| Note text | `GameFontHighlight` (white), left aligned, spacing 2 | none needed |
| A icon on the button | `WindowParts.AddKeyIcon`, `DrawButtonIcon` | The letter "A", as spec 036 |

Sounds are the ones Settings uses for opening and closing. There is no extra sound for opening by itself.

### Text for 0.12.0
| Heading | Text |
|---|---|
| Flight List | With a controller, the flight map has a list of places you can fly to, with prices. Press Up or Down to choose, then A to fly. Needs Enable Gamepad UI (Beta). |
| Thank Players for Buffs | Your character can use the /thank emote when another player gives you a long buff. It's off by default. Turn it on in Sofabound Settings, on the Social page. |
| What's New | This window opens once after an update. Type /sofa new to see it again. To stop it opening, go to the General page in Sofabound Settings. |

### Closing it
- The one button is **Close** (`CLOSE`, English "Close" if it's missing) with the A icon. There is no footer.
- **A, B and the button do the same thing.** Opened from Settings' button, they go back to Settings, on the General page with focus on the
  What's New row. If Settings came from the ring editor, B there still goes back to the editor. Opened by itself or with
  `/sofa new`, they just close it.
- The close X, Escape, Alt-Z and combat always close it without going back. So does a loading screen, as for Settings.

### Avoiding an accidental close
- Each time it opens **by itself**, also after a fight, the Close button is greyed with no icon until A and B have been left alone for
  a second, and they do nothing until then. Each press or release of either starts the second again, and holding one keeps Close grey
  (user decision, 2026-12-23, F1). A button already
  down when the window opens doesn't count as held. The keys are taken from the start, so a press then doesn't jump or cast either.
- A and B act on release, and only for a press that began after that.
- The close X and Escape work at once. Opened by the player, there is no wait.
- It opens 2 seconds after entering the world, or after the login's loading screen ends if that comes later but within those 2 seconds.
  If that end comes when the window is already open by itself, the wait for a quiet second starts again, so it isn't used up behind
  the loading screen (F1).

### Controller, focus and mouse
- It joins LT/RT switching through `WindowFocus.lua` and takes focus when it opens. Without focus it stays open, frees its keys,
  and hides its glow and A icon. View gives the buttons back to the character.
- It takes the same eight keys as Settings. D-pad Left and Right, LB and RB do nothing, so they don't reach the action bar behind it.
- There is only one control, so there is no arrow or focus band.
- **Gamepad UI off:** no glow or icon, and the button's text is centred. A and B still work.
- **Mouse:** Close, the close X, the wheel and the scroll bar. Clicking elsewhere on the window does nothing.

### Settings: the General page
First in the list. Everything not listed is as spec 038 has it.

| # | Label | Control | Default | Saved in `SofaboundDB` |
|---|---|---|---|---|
| 1 | Minimap Button | checkbox | on | `minimapButton.enabled` (moved from Rings, unchanged) |
| 2 | Show What's New | checkbox | on | `whatsNew.enabled` |
| 3 | What's New | button: Open What's New | | |

| Setting | Description |
|---|---|
| Show What's New | Open the What's New window by itself, once after an update. |
| What's New | See what's new in Sofabound. You can also type /sofa new. |

- Row 3 isn't a child of row 2: it works with the setting off, so it's never greyed.
- `/sofa help` line for `new`: "Open the What's New window".

## Data & SavedVariables
In `SofaboundDB` (account):
- `whatsNew.enabled`: true or false, default true.
- `whatsNew.seen`: the version of the last notes that count as seen. Missing in data saved before this version, which means the
  player updated and gets the window. No saved data at all means a first install. An invalid value counts as missing.

Settings' Defaults resets `enabled` only. It never brings the window back.

## Events / APIs involved
- `PLAYER_ENTERING_WORLD`, `ns.OnCombatStart` / `ns.OnCombatEnd`, `ns.OnBeforeMerge` (to tell an update from a first install), `C_Timer.After`.
- The window parts, keys, focus and footer that the ring editor and Settings already use.
- The notes are text in the addon. Nothing is read from the internet.

## Combat & taint considerations
- The window follows the ring editor's and Settings' rules: it doesn't open, or bind or free keys, in lockdown.
- It joins Blizzard's LT/RT window switching only through `WindowFocus.lua`.

## Unproven client behavior
| Behavior the design needs | Why it's uncertain | Smallest in-game test (pass/fail) | Result |
|---|---|---|---|
| W1: a window can open by itself just after login and take controller focus | Ours have only been opened by the player, long after loading. Blizzard's focus code may not be ready, or may take focus back | Log in with an unseen version: the window opens, keeps focus, and one fresh A closes it. Afterwards A jumps and LT/RT reach the action bar, with no "Interface action failed" | passed in game 2026-12-23 (A1, A3, A4, B1) |
| W2: `LOADING_SCREEN_DISABLED` fires at login and `/reload`, after `PLAYER_ENTERING_WORLD`, once the screen is gone | In the export, but never seen on Forever | A1 and B1: Close is grey when the window is first seen | A1 and B1 passed in game 2026-12-23, Close grey when first seen. The event and its timing were not measured themselves |

## Addon communication
None.

## Edge cases
- **Loading screens after login** (zoning, instances) never open it.
- **A cinematic at login** (new character): it waits until the interface is showing.
- **A pop-up is already open at login:** it waits until the pop-up is gone. The same goes for Blizzard's own What's New window
  (`SplashFrame`), if Forever has it.
- **The player opens another Sofabound window first:** it waits until that closes.
- **A ring is open:** it waits until the ring closes. `/sofa new` and the Settings button still close it.
- **Alt-Z and Escape** close it, and count as the player closing it. Combat and loading screens don't.
- **Other languages:** the notes are in English, like the rest of the addon.

## Out of scope
- Older versions' notes, links, pictures.
- Telling players that a newer version is available: addons can't go online.
- Changing the version line in chat at login.

## Acceptance criteria
- [ ] AC1: With saved data from an older version, the first login opens the window once, out of combat. After closing it, the next
      login, `/reload` or another character doesn't.
- [ ] AC2: On a first install it doesn't open by itself, then or at the next login.
- [ ] AC3: When the notes' version is already seen, a newer addon version alone doesn't open it.
- [ ] AC4: Logging in while in combat, or combat starting while it's open by itself: it opens, or comes back, after the fight.
- [ ] AC5: With Show What's New off it never opens by itself, and turning it back on doesn't bring up notes that arrived meanwhile.
- [ ] AC6: `/sofa new` and the button open it whatever the setting. In combat both only show the refusal. `/sofa help` lists it.
- [ ] AC7: Settings opens on General, which has Minimap Button, Show What's New and What's New. A saved Minimap Button value stays.
- [ ] AC8: It's never shown together with the ring editor or Settings.
- [ ] AC9: Missing or invalid `whatsNew` data raises no error.
- [ ] AC10: The window shows the 0.12.0 notes as written in Design. A test fails if the notes are for a version newer than the TOC's, or
      break the limits in "Layout".
- [ ] AC11: README, CHANGELOG and Settings wording cover the window, the setting, the General page and the command.
- [ ] AC12: The edge cases above behave as written.
- [ ] AC13: From Settings' button, A, B and Close go back to Settings' What's New row, and B there still goes back to the ring editor if
      Settings came from it. The close X, Escape and combat don't go back.
- [ ] AC14: When it opens by itself, A and B do nothing until both have been left alone for a second, and a button held since before then
      doesn't close it.
- [ ] AC15: Notes taller than the list scroll with the D-pad, the wheel and the bar, from top to end. Notes that fit show no bar and don't
      move.
- [ ] AC16: With LT/RT focus elsewhere the window frees its keys and hides its glow and icon, and gets them back with focus.

## Open questions
None.
