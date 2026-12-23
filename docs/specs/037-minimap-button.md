# 037: Minimap button that opens the ring editor

Status: Built
Client: WoW Forever, Interface 16001
Version bump: none (joins 0.10.1, which isn't released yet; user decision, 2026-12-22)
Major UI change: no (one small button with the look addons commonly use, and one more checkbox in the existing
settings rows)

## Goal
Players can open the ring editor by clicking a Sofabound button on the minimap, without typing `/sofa rings`.

## User stories
- As a player with a mouse, I click the Sofabound icon on the minimap and the ring editor opens.
- As a player with other minimap buttons, I drag Sofabound's to a free spot, or hide it.

## Behavior
1. A round button with the Sofabound icon sits on the minimap's edge, at the upper left by default.
2. **Left-click** opens the ring editor, as `/sofa rings` does. It never opens the settings page.
3. Left-click while the editor is open closes it. The same goes while placing a ring on the action bar: placing ends as it
   does when the editor closes for any other reason.
4. When the editor can't open (in combat, or rings are off or unavailable), the reason shows in red at the top of the
   screen, as for the settings page's Edit rings button. Nothing goes to chat.
5. **Dragging** with the left button moves it around the minimap's edge, following the mouse's direction from the
   minimap's centre. It stays where it's let go, for all characters and after a reload. A drag doesn't open the editor.
6. Hovering shows a tooltip: "Sofabound", then "Click to open the ring editor." and "Drag to move this button."
7. A new checkbox on the Sofabound settings page, **Minimap button**, is on by default. Turning it off hides the button at
   once, and turning it on brings it back in the same place. Its tooltip: "Show the Sofabound button on the minimap. Click it
   to open the ring editor."
8. The button is for the mouse. Blizzard keeps the D-pad cursor off the minimap (`MinimapContainer` has
   `smartNavigationIgnored`), so controller players still use `/sofa rings` or the settings page.

## Design
Looks and moves like other addons' minimap buttons (user decision, 2026-12-22). The measurements are the defaults of
LibDBIcon-1.0 (minor 57), the library most of them use, on clients that have Blizzard's addon list button, as Forever does.
BagSmith uses the same library:
- Button 31 x 31, strata MEDIUM, frame level 8, both fixed.
- Background: `Interface\Minimap\UI-Minimap-Background` (136467), 24 x 24, centred.
- Icon: `Interface\AddOns\Sofabound\Media\Icon`, 18 x 18, 1 px above the button's centre. Two differences from
  the library: raised (user decision, 2026-12-22; in the user's screenshot it sat about 1 px below the ring's centre), and
  not cropped, because the library's 5% crop would cut the controller's edges. While pressed or dragged it moves 1 px right
  and 1 px down.
- Border: `Interface\Minimap\MiniMap-TrackingBorder` (136430), 50 x 50, its top left on the button's top left, above the icon.
- Mouse-over glow: `Interface\Minimap\UI-Minimap-ZoomButton-Highlight` (136477), kept on while dragging.

Sofabound makes its own button rather than including the library: it has no libraries today, this one needs three more, and
it hooks Blizzard's minimap scripts. No library code is copied.

- The button's centre is on a circle around the minimap's centre, with a radius of half the minimap's width + 5. The default
  angle is 155° (0° is right, counter-clockwise), clear of Blizzard's own buttons and of the library's
  default (225°), where other addons' buttons start.

## Data & SavedVariables
`SofaboundDB.minimapButton = { enabled = true, angle = 155 }`. Existing players get the defaults. An `angle` that isn't a
finite number is treated as 155, and any other is brought into 0–360.

## Events / APIs involved
- `CreateFrame("Button", ..., Minimap)`, `RegisterForDrag`, `GetCursorPosition`, `GameTooltip`.
- `RingEditor.Refusal`, `Open`, `Close`, `IsShown`, and `RingBarActions.ShowError`.
- The checkbox is one more `SIMPLE_ROWS` entry in `Settings.lua`, after "Auction House Sell slot jump".

## Combat & taint considerations
- The button is Sofabound's own plain, unprotected frame. Nothing is written to `Minimap` or any other Blizzard frame, and
  none of their scripts are hooked.
- Moving, hiding and showing it work in combat. Opening the editor doesn't, as today.

## Unproven client behavior
| Behavior the design needs | Why it's uncertain | Smallest in-game test (pass/fail) | Result |
|---|---|---|---|
| M1: a plain addon button that is a child of `Minimap` can be clicked and dragged, a drag doesn't also click, and Blizzard's minimap stays clean | Nothing of ours has been attached to the minimap before | Bare test button made with `/run` | clicking, dragging and using the minimap passed out of combat (user, 2026-12-22); combat is in M2 |
| M2: the Design's art shows correctly, and the button can be clicked and moved in combat | The art files are used by Blizzard in the export, but not seen by us in game; combat wasn't tested in M1 | See "Test M2" | look passed, with the icon raised 1 px (user, 2026-12-22, screenshot); clicking and moving in combat: risk accepted by the user (2026-12-22), then passed in the final in-game test (AC11, user, 2026-12-22) |

### Test M2
`/reload` first, out of combat. Another `/reload` removes the test button. Run each line:
1. `/run local b=CreateFrame("Button","SofaMap",Minimap) b:SetSize(31,31) b:SetPoint("CENTER",-94,44) b:SetFrameLevel(8) b:SetHighlightTexture(136477) function SofaArt(l,f,s,p) local t=b:CreateTexture(nil,l) t:SetTexture(f) t:SetSize(s,s) t:SetPoint(p) end`
2. `/run SofaArt("BACKGROUND",136467,24,"CENTER") SofaArt("ARTWORK","Interface\\AddOns\\Sofabound\\Media\\Icon",18,"CENTER") SofaArt("OVERLAY",136430,50,"TOPLEFT")`
3. `/run SofaMap:SetScript("OnClick",function(b) b:SetPoint("CENTER",-104,0) SlashCmdList.SOFABOUND("rings") end)`

Then:
- a. Look at the button: a round gold ring, dark inside, with the controller icon in the middle. It glows on mouse-over.
- b. Get into combat and click it: it moves down the minimap's edge and chat says "Can't change rings in combat." Use an
  ability.

**Pass:** all of that, with no "Interface action failed", blocked action or Lua error. **Fail:** anything else. If only the look is
wrong, change the Design. If combat fails, the button ignores the mouse in combat.

## Addon communication
None.

## Edge cases
- The minimap is resized or moved in Edit Mode: the button moves and scales with it.
- The minimap is hidden (its key binding, or Alt-Z): the button goes with it.
- `/reload` in combat: the button is there and in place.
- The mouse is released outside the minimap, or the button is hidden mid-drag: the drag ends and the last angle is kept.
- No `Minimap` frame: no button, no error, and the rest of Sofabound works.

## Out of scope
- **Checking for a newer Sofabound version** (user decision, 2026-12-22). Addons can't go online, so it could only compare
  versions with other players nearby or in the guild.
- Right-click actions, and an entry in Blizzard's addon list button beside the minimap (both added by spec 038).
- Reaching the button with the controller.
- Following the edge of square minimaps from other addons.

## Acceptance criteria
- [ ] AC1: With defaults, one button exists as a child of `Minimap`, shown, with the Design's sizes, art and position
  (unit test).
- [ ] AC2: Left-click with the editor closed opens it. Left-click with it open, or while placing a ring, closes it. The settings
  page isn't opened, and other mouse buttons do nothing (unit test).
- [ ] AC3: In combat, with rings off, or with rings unavailable, a click shows the matching reason through
  `RingBarActions.ShowError`, prints nothing and opens nothing (unit test).
- [ ] AC4: Dragging sets the angle from the mouse's direction at any minimap scale, keeps the radius, and saves the angle. After
  a reload the button is at the saved angle. The updates stop when the drag ends or the button hides (unit test).
- [ ] AC5: A saved angle that is missing, not a number, NaN or infinite gives 155°. 515 gives 155 and -10 gives 350
  (unit test).
- [ ] AC6: The tooltip shows the three lines in Behavior 6 on hover and hides on leaving, or when the button hides
  (unit test).
- [ ] AC7: The "Minimap button" checkbox is on by default and bound to `SofaboundDB.minimapButton.enabled`. Changing it hides or
  shows the button at once, in combat too, and the angle is kept (unit test).
- [ ] AC8: Without `Minimap` there's no button and no error (unit test).
- [ ] AC9: Sofabound calls no setter or hook on `Minimap` or other Blizzard minimap frames (unit or static test).
- [ ] AC10: TOC version stays 0.10.1. The 0.10.1 entries in `CHANGELOG.md` and `README.md` each gain a line, and the README's
  "What it does" mentions the button. `check.sh` exits 0.
- [ ] AC11 (in game): The button looks like other addons' minimap buttons, sits on the edge clear of them, and the icon
  is readable and looks centred in the ring. Click, drag, reload, hide and show all work. In combat, a click shows the red
  message, dragging works, and abilities still cast. There's no failed-action message, blocked action or Lua error. If
  combat fails, the button ignores the mouse in combat.

## Open questions
None.
