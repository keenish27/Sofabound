# 047: LB and RB for the Options window's tabs

Status: Built (2026-12-28; approved by the user 2026-12-28)
Client: WoW Forever, Interface 16001
Version bump: none (0.12.3 → 0.12.3). Joins the unreleased 0.12.3 (user decision, 2026-12-28)
Major UI change: no (one more window in the bumper tab switching of spec 004, with the same icons, and one more checkbox like the two
beside it)

## Goal
In Blizzard's Options window, LB and RB switch between the two tabs at the top, as they do in Blizzard's own tabbed windows.

## User stories
- As a controller player, I press RB in Options to get to the AddOns tab, without moving the cursor up to the tabs first.
- As a mouse player, nothing changes for me.

## Behavior
1. While the Options window has controller focus, an LB icon shows left of the first tab and an RB icon right of the last one. They are the
   same icons, in the same places, as at the Auction House.
2. RB goes from the first tab (Blizzard's own options) to AddOns, and LB goes back. It does exactly what clicking the tab does: the list on
   the left changes, and the page on the right stays until you pick something from the list.
3. It stops at the ends, with no wrap-around. The icon that can't do anything is grey.
4. Sofabound doesn't move the cursor: it stays where Blizzard leaves it. If the final in-game test shows it getting lost, the fix is to move it
   to the first entry of the new list with the wrapped `SmartNavigation:SetTargetButtonForFrame`, already used at the Auction House.
5. The icons hide, and LB and RB go back to normal, when Options closes, loses controller focus (a pop-up or an open dropdown included),
   or combat starts. They come back after combat if Options still has focus.
6. While Options waits for a key to bind, the bumpers don't switch tabs, so LB and RB can still be bound there.
7. When Blizzard hides both tabs, there are no icons and the bumpers do nothing.
8. Sofabound Settings, Windows page: a new checkbox under **Bumper Tab Switching**, after Communities. It's on by default, and greyed when
   Bumper Tab Switching is off.

   | Label | Description |
   |---|---|
   | Options | Switch between the game's options and AddOns. |

9. What's New gets one note, before "Tell Me if It Doesn't Work": **Bumpers in Options**, "With a controller, press LB and RB in Blizzard's
   Options window to switch between the game's options and AddOns." The README and the changelog's 0.12.3 say the same.

## Design
None. The icons and the row reuse the existing styles.

## Data & SavedVariables
`SofaboundDB.tabSwitch.windows.Options`, account-wide, default `true`. The normal defaults merge adds it for existing players. Nothing is migrated.

## Events / APIs involved
- One more `TabSwitch.RegisterWindow` entry in `TabSwitchWindows.lua`: `SettingsPanel`, from `Blizzard_Settings_Shared`, with the tabs `GameTab`
  and `AddOnsTab`. Selection is read with the tab's `IsSelected()`.
- Focus comes from the `FrameControlsManager`, as for the Auction House: `SettingsPanel` has no `FocusGamepad` method.
- Waiting for a key is read from `SettingsPanel.InputBlocker:IsShown()`. Blizzard's keybind code is never called or hooked.

## Combat & taint considerations
- Same rules as spec 004: Blizzard's secure code clicks the tab from the button press. Sofabound never calls a tab, a `SettingsPanel` method that
  changes something, or `tabsGroup`, and writes nothing on Blizzard's frames.
- Bindings and click targets change out of combat only.
- Options already gives "Interface action failed" when Sofabound's page is opened in combat (`docs/client-facts.md`, "Options page and Blizzard
  menus"). This spec doesn't change that, so test out of combat first, after a `/reload`.

## Unproven client behavior
| Behavior the design needs | Why it's uncertain | Smallest in-game test (pass/fail) | Result |
|---|---|---|---|
| O1: a secure click from LB/RB switches the Options tabs, and changing and saving an option afterwards is clean | Not tried in this window, which saves settings and key bindings | Final in-game test, steps 1 and 4 | confident (2026-12-28: `docs/client-facts.md`, "Secure snippets, bindings, clicks and state drivers": the same buttons, bindings and kind of tab, out of combat, at the Auction House and Communities). **Passed in game 2026-12-29**, out of combat |
| O2: the D-pad still works after the switch | Blizzard rebuilds the left list and reuses its buttons while the cursor may be on one. With an A press the cursor is on the tab instead | Final in-game test, steps 2-3 | risk accepted by the user (2026-12-28). **Passed in game 2026-12-29**, with an unrelated Blizzard arrow glitch noted in the test plan's Results (N2) |
| O3: LB and RB can be bound in Options while our bindings are set | Read from the export only: Blizzard's listener takes the button itself. Behavior 6 is a second guard | Final in-game test, step 4 | risk accepted by the user (2026-12-28). **Passed in game 2026-12-29** |

### Final in-game test
Out of combat, with the controller, after a `/reload`.

1. Open Options. Press RB, then LB. **Pass:** the tab and the left list change each time, and the icon at the end is grey.
2. With the cursor on an entry in the left list, press RB, then Down, Up and A. **Pass:** the cursor is on something you can see, moves one entry at
   a time, and A opens that entry. Do the same with LB.
3. Go into a page on the right, press RB, then the D-pad, then B. **Pass:** the cursor never disappears or gets stuck.
4. On Keybindings, pick a binding and press RB. **Pass:** RB is bound and the tab doesn't change. Put the old key back. Then change any option, close
   Options and `/reload`. **Pass:** the change is kept, with no "Interface action failed", blocked-action pop-up or Lua error.

## Addon communication
None.

## Edge cases
- Options opened with the mouse, or controller focus moving to another window: the icons follow controller focus, as in spec 004.
- Options opened straight on an AddOns page: switching starts from the tab that's showing.
- Text in the search box, or changes not applied yet: the same as clicking the tab.
- `SettingsPanel` or a tab missing after a patch: this window is skipped, with no error, and the others still work.

## Out of scope
- Moving between the list on the left and the page on the right, and any other part of Options.
- Options on the login screen: addons don't run there.
- Sofabound's own Settings window, which already uses LB and RB.
- The failed-action message when opening Sofabound's page in combat.
- Wrap-around and choosing other buttons (user decisions, 2026-11-26).

## Acceptance criteria
- [ ] AC1: With Options focused, RB then LB point at and click the AddOns tab, then the first tab. At each end that side has no target and its icon is
  grey. *(unit + manual)*
- [ ] AC2: The icons sit left of the first tab and right of the last one, and don't cover the title, the tabs or the search box. *(manual)*
- [ ] AC3: The icons and bindings go away when Options closes, loses focus or combat starts, and come back after combat if it still has focus. *(unit +
  manual)*
- [ ] AC4: While Options waits for a key, neither side has a target. RB can be bound there. *(unit + manual)*
- [ ] AC5: With both tabs hidden, no icon shows and neither side has a target. *(unit)*
- [ ] AC6: After switching with LB/RB from the left list and from a page on the right, the D-pad, A and B work as Behavior 4 says. *(manual)*
- [ ] AC7: The Options checkbox is after Communities under Bumper Tab Switching, on by default for new and existing saves, greyed with its master, and
  reset by Defaults. Turning it off stops only this window. *(unit)*
- [ ] AC8: If the window or a tab is missing, it's skipped without an error and the other windows still set up. *(unit)*
- [ ] AC9: Sofabound code never clicks a tab or calls a `SettingsPanel` method that changes something. *(static + review)*
- [ ] AC10: After using the bumpers, changing an option and a key binding are both kept after a `/reload`, with no failed-action message, blocked action or
  Lua error. *(manual)*
- [ ] AC11: What's New, the README and the changelog's 0.12.3 mention it. The version stays 0.12.3. *(unit + review)*
- [ ] AC12: `.claude/scripts/check.sh` exits 0 with 0 pending. *(automated)*

## Open questions
None.

## Notes for planning
One task is expected (`Sensitive: yes`, because it clicks Blizzard buttons).
- `tests/static_spec.lua`, "the Options window and UI panel calls appear only in Settings.lua", bans the word `SettingsPanel` in every other file. Allow
  only the entry's `frameName = "SettingsPanel"` string in `TabSwitchWindows.lua`, and keep the rest of the ban. `CommunitiesFrameUse` there is a pattern to
  follow.
- The stub's `SettingsPanel` in `tests/wow_stubs.lua` has no tabs or `InputBlocker`, so this window is skipped in tests until they're added.
- Behavior 6 fits in the entry's `clickTarget`: return nil while the blocker is shown. `TabSwitch`'s 0.2-second poll then greys the icons and clears
  the targets, so nothing needs a hook.
- Exact lists that gain the new window: `tests/tab_switch_spec.lua` and `tests/tab_switch_windows_spec.lua` (saved defaults, `GetWindows`),
  `tests/settings_data_spec.lua` (`WINDOWS`, `CALLS`, the order and missing-module tests), `tests/settings_window_spec.lua` (`CHECKBOXES`, `ChangeAll`) and
  `tests/whats_new_spec.lua` ("are the 0.12.3 ones").
- README: "New in 0.12.3" and "Bumper Tab Switching" under "What it does".
