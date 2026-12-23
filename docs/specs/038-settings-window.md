# 038: Sofabound Settings window

Status: Built
Client: WoW Forever, Interface 16001
Version bump: minor (0.10.1 → 0.11.0). The unreleased 0.10.1 changes (specs 035-037) move into 0.11.0, and there is no
0.10.1 release (user decision, 2026-12-22)
Major UI change: yes (a new window, new controls and footers, and a new button in the ring editor)

## Goal
Sofabound's settings live in their own window that works like Blizzard's Options window, with a controller or a mouse,
instead of in one long list under Options > AddOns.

## User stories
- As a controller player, I change Sofabound's settings with the D-pad and LB/RB, as in the ring editor.
- As a mouse player, I right-click the minimap button and the settings open.
- As a player who looks in Options > AddOns, I find a button there that opens Sofabound's settings.
- As any player, setting names say what they do, in Blizzard's style, grouped by topic.

## Behavior
1. **Sofabound Settings** is one window: a category list on the left (**Rings**, **Windows**, **Auction House**) and that
   page's settings on the right. No page scrolls.
2. Every change is saved and applied at once. There is no Apply or Okay button, and B never undoes a change.
3. It always opens on Rings, with controller focus in the category list.
4. Ways to open it:

   | From | What happens |
   |---|---|
   | `/sofa settings`, `/sofabound settings` | Opens the window |
   | Minimap button | **Right-click** opens Settings, or closes it if it's open. Left-click still opens and closes the ring editor |
   | Blizzard's addon menu on the minimap | Sofabound is listed with its icon. **Choosing it does the same as the minimap button:** left-click or A opens or closes the ring editor, right-click opens or closes Settings (F3, user decision, 2026-12-22) |
   | Ring editor | A new **Settings** button closes the editor and opens Settings. B from the category list then goes back to the editor |
   | Options > AddOns > Sofabound | The page has one row, "Sofabound Settings", with an **Open Settings** button. It closes Options and opens the window |

5. The ring editor and Settings are never open together. Opening one closes the other, and opening Settings while placing a
   ring ends placing as any other close does. **Edit Rings** closes Settings and opens the editor; closing the editor then
   doesn't come back to Settings. If Settings was opened from the editor and Controller Item Rings is then turned off, B from the
   category list closes Settings and its footer says B Close; turning rings back on makes it B Back again (user decision,
   2026-12-22).
6. It works out of combat only, like the ring editor. In combat it doesn't open and says "Settings can be opened after
   combat.": in red from a button, in chat from the slash command (as spec 032 does for commands). Combat starting closes it.
7. The Open Settings button keeps today's Edit rings rule: with unapplied Options changes it shows "Apply or cancel your
   Options changes first." in red and leaves Options open.
8. While **Controller Item Rings** is off, Default Ring Style, Use Slices With and Ring Editor are greyed and can't be
   changed. They keep their values. The window children of Bumper Tab Switching and Right Stick Scrolling do the same, as
   today.
9. **Defaults** opens a dialog like Blizzard's: All Settings, These Settings (the page shown) or Cancel. It resets settings
   only: rings, each ring's own Style and the minimap button's position stay.
10. Escape, the close X and Alt-Z close the whole window, with any open list or dialog.

### Wording
- Every label, title, button, select value and prompt in the addon is in Title Case, like Blizzard. Descriptions, tooltips,
  errors, chat lines and slash help stay normal sentences (user decision, 2026-12-22).
- What a ring holds is a **slice**. A **slot** is only a position.
- Macro names (`SB Ring …`), slash commands, saved keys and saved values don't change.
- Outside this window, only these change:

  | Where | New text |
  |---|---|
  | Add slice picker's subheading | Add Slice to %s |
  | Error with rings off (`Rings.lua`) | Controller Item Rings is turned off. Turn it on in /sofa settings. |
  | Error with rings unavailable (`Rings.lua`) | Controller Item Rings isn't available on this client. |
  | `/sofa help` and the README's command list | Open the Sofabound settings window (was "page"; user decision, 2026-12-22) |
  | Minimap tooltip | Sofabound / Click to open the ring editor. / Right-click to open settings. / Drag to move this button. |

## Design
From the ui-designer, approved by the user from a mockup (2026-12-22; the user's local mockups, not in the repo).
Blizzard's Options window is the model (category list, page title, Defaults at the top right), in the ring editor's frame.
Measurements are UI units from the window's top left: x right, y down.

### Pages
| Page | # | Label | Control | Default | Child of | Saved in `SofaboundDB` | Name before |
|---|---|---|---|---|---|---|---|
| Rings | 1 | Controller Item Rings | checkbox | on | | `rings.enabled` | Controller item rings |
| | 2 | Default Ring Style | select: Ring, Flyout | Ring | 1 | `rings.style` (`"ring"`, `"flyout"`) | Open rings as flyouts by default |
| | 3 | Use Slices With | select: Flick or Tap, Tap Only | Flick or Tap | 1 | `ringFlick` (true, false) | Use ring entries by flicking the right stick |
| | 4 | Ring Editor | button: Edit Rings | | 1 | | Ring editor [Edit rings] |
| | 5 | Minimap Button | checkbox | on | | `minimapButton.enabled` | Minimap button |
| Windows | 1 | Bumper Tab Switching | checkbox | on | | `tabSwitch.enabled` | Controller bumper tab switching |
| | 2 | Auction House | checkbox | on | 1 | `tabSwitch.windows` | same |
| | 3 | Communities | checkbox | on | 1 | `tabSwitch.windows` | same |
| | 4 | Right Stick Scrolling | checkbox | on | | `stickScroll.enabled` | Right-stick scrolling |
| | 5 | Auction House | checkbox | on | 4 | `stickScroll.windows` | same |
| | 6 | Communities | checkbox | on | 4 | `stickScroll.windows` | same |
| Auction House | 1 | Buy Confirmation | checkbox | on | | `ahBuyConfirm.enabled` | Auction House buy confirmation |
| | 2 | X Button Shortcuts | checkbox | on | | `ahXShortcuts.enabled` | Auction House X shortcuts |
| | 3 | Search Shortcuts | checkbox | on | | `ahSearchShortcuts.enabled` | Search and Filter shortcuts |
| | 4 | Sell Slot Jump | checkbox | on | | `ahSellPlace.enabled` | Auction House Sell slot jump |

The Windows children come from `TabSwitch.GetWindows()` and `StickScroll.GetWindows()`, in registration order.

### Descriptions
| Setting | Description |
|---|---|
| Controller Item Rings | Tap a ring's macro on an action bar to open it. |
| Default Ring Style | How rings open when their Style is Default. / **Ring:** a large ring in the middle of the screen. / **Flyout:** icons around the ring's action bar button. / You can change each ring's Style in the ring editor. |
| Use Slices With | **Flick or Tap:** push the right stick toward a slice and let go to use it, or tap the ring's button again. / **Tap Only:** aim with the right stick, then tap the ring's button again. / Flick or Tap changes a game controller setting while a ring is open. |
| Ring Editor | Add rings, fill them with slices and place them on your action bars. |
| Minimap Button | Show the Sofabound button on the minimap. Click it to open the ring editor, or right-click it to open these settings. |
| Bumper Tab Switching | While using a controller, LB and RB switch tabs in the windows below. |
| Auction House (bumpers) | Switch between Buy, Sell and Auctions. |
| Communities (bumpers) | Switch between Chat, Roster and the guild tabs. |
| Right Stick Scrolling | While using a controller, the right stick scrolls the list your cursor is in, or the main list, in the windows below. |
| Auction House (scrolling) | Scroll search results, sell lists and your auctions. |
| Communities (scrolling) | Scroll chat, the roster and guild pages. |
| Buy Confirmation | While using a controller, A buys and B cancels in the Buy dialog. |
| X Button Shortcuts | While using a controller, tap X to go to the quantity. Hold X until the circle fills, then release it to buy, buy out or post. |
| Search Shortcuts | While using a controller on the Buy tab, Select goes to the search box and Start goes to Filter. |
| Sell Slot Jump | While using a controller, opening the Sell tab with an item on your cursor takes you to the Sell slot. Press A to place the item and go to its price. |

- " / " is a line break. Bold words are white; the rest is gold. The setting's name is the first line, in white.
- Shown in `GameTooltip`, about 260 wide, **outside the window's right edge and level with the row**: its top left at the
  window's top right, x + 16. Blizzard puts it over the control's top right corner, but there it covered Defaults and the
  close X, and with a controller it stays up.
- Shown on mouse-over, and on controller focus with Gamepad UI on. Hidden while a select's list or the Defaults dialog is
  open.

### Layout
| Region | x | y | w | h |
|---|---|---|---|---|
| Window, centred on the screen, strata DIALOG | 0 | 0 | 740 | 424 |
| Title "Sofabound Settings", centred | 58 | 1 | 658 | 20 |
| Portrait (template's place), Sofabound icon | | | | |
| Category list inset | 8 | 60 | 180 | 356 |
| Category *n* | 10 | 72 + (n-1) x 22 | 175 | 20 |
| Page inset | 192 | 60 | 540 | 356 |
| Page title, left aligned | 208 | 78 | 380 | 22 |
| Defaults button | 620 | 76 | 96 | 22 |
| Divider | 200 | 110 | 524 | 1 |
| Row *n* | 200 | 122 + (n-1) x 35 | 524 | 26 |
| Footer, centred under the window | | 428 | fits its text | 44 |

| In a row | x | w |
|---|---|---|
| Label; child label | 237; 252 | 193; 178 |
| Focus arrow, right edge | 230 | as the ring editor |
| Checkbox | 435 | 30 x 29 |
| Select: back arrow / box / next arrow | 435 / 466 / 690 | 26 / 220 / 26 |
| Button | 435 | 200 x 22 |

The ring editor's **Settings** button is 80 x 22, at the editor's TOPRIGHT (-11, -30).

### Art
Atlases go on plain Sofabound textures, checked with `ControllerUI.HasAtlas`.

| Part | Atlas, template or font | Fallback |
|---|---|---|
| Window, insets, red buttons, glow, arrow, footer | As the ring editor | As the ring editor |
| Portrait | `Interface\AddOns\Sofabound\Media\Icon` | the editor's question mark |
| Selected category | `Options_List_Active`, `GameFontHighlight` | white at 0.12 |
| Hovered or focused category | `Options_List_Hover`, `GameFontNormal` | white at 0.08 |
| Page title | `GameFontHighlightHuge` | `GameFontNormalHuge` in white |
| Divider | `Options_HorizontalDivider`, stretched | white at 0.15, 1 px |
| Label; child label | `GameFontNormal`; `GameFontNormalSmall` | none needed |
| Greyed label | `GRAY_FONT_COLOR` | `GameFontDisable` |
| Row hover or focus band | white at 0.1 over the row | none needed |
| Checkbox and tick | `checkbox-minimal`, `checkmark-minimal`, `checkmark-minimal-disabled`, on our own button (not `SettingsCheckboxTemplate`) | dark square with a gold edge, "X" |
| Select | `ChoiceBox`; greyed: `common-dropdown-c-button-disabled`, `common-dropdown-icon-back-disabled`, `-next-disabled` | alpha 0.4 |

Sounds: checkbox `IG_MAINMENU_OPTION_CHECKBOX_ON` / `_OFF`; a select step or choice and a category change use `_ON`; the
window opens and closes with the ring editor's sounds.

### Defaults dialog
Looks like spec 033's centred dialogs, with spec 036's button icons.
- 412 x 110, centred on the screen, solid background. The glow is on the dialog while it's open, not on the window. The dim
  is 0.45 black over the window's contents only, (5, 58) to (735, 419); the title bar, close X and Defaults button stay
  bright.
- Text: "Reset all Sofabound settings, or only the settings on this page?" and, on a second line, "Your rings won't change."
- Buttons, 120 x 22 and 10 apart: [A] **All Settings** (`ALL_SETTINGS`), [X] **These Settings** (`CURRENT_SETTINGS`),
  [B] **Cancel** (`CANCEL`). A missing global uses the English here.

### Controller
| Where | D-pad | A | B | LB/RB |
|---|---|---|---|---|
| Category list | Up/Down selects and shows the page. Right enters it | Enters the page | Closes, or goes back to the editor | Previous / next page |
| Checkbox row | Up/Down moves, skipping greyed rows. Left goes to the list | Toggles | To the list | Previous / next page, focus on its first row |
| Select row | Left/Right steps the value | Opens the list | To the list | Same |
| Button row | Left goes to the list | Presses it | To the list | Same |
| Defaults button | Down to the first row, Left to the list. Up from the first row reaches it | Opens the dialog | To the list | Same |

- Nothing wraps. Entering a page goes to its last focused row, else its first.
- Focus shows as the arrow plus the row's band, the hover bar in the list, or `LockHighlight` on a red button. While focus is
  on a row, the selected category keeps its gold bar.
- Ring editor: Up from the top row of slots goes to its Settings button, and Down returns. With no rings, Right from New
  Ring reaches it.

| State | Footer |
|---|---|
| Category list | A Select · LB/RB Category · B Close (B Back if opened from the ring editor and Controller Item Rings is on) |
| Any row, or Defaults | A Select · LB/RB Category · B Back |
| Select's list open | A Select · B Cancel |
| Defaults dialog | none; its buttons carry the icons, in the order A, X, B |

**Button order:** every footer and every row of dialog buttons follows Blizzard's own order (`KEYS_IN_SORT_ORDER` in
`PromptedBindingFooter.lua`): A, X, Y, then LB/RB, with B always last (user decision, 2026-12-22). The order has been wrong
before because each footer lists its own keys (spec 033 F1). So the order is kept in one shared place, and one test checks
every footer in the addon against it, not only this window's.

### Focus with other windows
Added 2026-12-22 (F1, user decision). Applies to Settings **and the ring editor**.
- Both join Blizzard's LT/RT window switching and take focus when they open. Closing one gives focus back to the window it came
  from.
- **Only the focused window gets the buttons.** Without focus, a Sofabound window stays open but frees all its keys, and
  hides its glow, arrow, focus band, footer and dialog button icons, and the tooltip focus was showing. What was open (a list, a dialog, a
  held slice) stays as it was, and focus coming back restores it all. Mouse-over looks and clicks work either way.
- The View button and clicking the world take focus off all windows, ours included, so the player's own buttons work again.
- Sofabound's Auction House shortcuts work while the Auction House has focus, even with a Sofabound window open.
- Blizzard's yellow arrow doesn't show on a Sofabound window.
- **Placing a ring (F2):** the placing panel doesn't join. While a ring is being placed, the other windows stay open but leave the
  LT/RT switching, so the triggers reach the action bar. Those still open rejoin when placing ends. If the
  editor comes back, it takes focus; otherwise one of them does. If combat ended placing, this waits until after the fight.
- If a window or pop-up takes focus while placing, placing waits: the panel stays with what's held, but frees its keys and hides its
  footer, glows and tooltip. It all comes back when nothing has focus (the window is closed, or View).
- Placing doesn't start while a pop-up, a loot window or the Auction House's Buy dialog is open. A red line says "Finish with the open
  pop-up or loot window first." Otherwise the next A could accept or buy something.
- With Gamepad UI off nothing changes.

### Gamepad UI off, and the mouse
- With Gamepad UI off there's no footer, arrow, glow, focus band or button icons. The keys still work.
- Clicking anywhere on a checkbox row toggles it. A greyed row does nothing, but still shows its description on mouse-over.

## Data & SavedVariables
No change: the same keys, values and defaults, so nobody loses a setting. The window writes the saved value, then calls the same
`SettingsChanged` or `StyleChanged` function as today.

## Events / APIs involved
- `PLAYER_REGEN_DISABLED` / `_ENABLED`, `UISpecialFrames`, and override key bindings, as the ring editor uses them.
- `ButtonFrameTemplate`, `InsetFrameTemplate`, `UIPanelButtonTemplate`, `GameTooltip`.
- Options page: `Settings.RegisterVerticalLayoutCategory`, `CreateSettingsButtonInitializer`,
  `Settings.RegisterAddOnCategory`. Sofabound no longer registers any setting with Blizzard. The code that hides
  `SettingsPanel` stays in `Settings.lua` only.

## Combat & taint considerations
- The window, keys and dialog are Sofabound's own and follow the ring editor's rules: nothing opens, binds or frees keys in
  lockdown, and what combat interrupts is cleaned up at `PLAYER_REGEN_ENABLED`.
- No Blizzard settings templates, dropdowns or menus.
- **Accepted risk (user, 2026-12-22):** joining Blizzard's window switching was built before an in-game probe. Other addons do it
  (`docs/tasks/038-settings-window/F1.md`), and AC18 passed in game with our windows (user, 2026-12-22).
- **Placing with other windows open (F2):** the windows leave and rejoin through the wrapped `FrameHidden` / `FrameShown`, out of combat only. Probe
  P4 worked with the bags open. The built version passed in game, also with the Auction House (K1-K11, user, 2026-12-22).
- **Addon menu entry (F3):** probe P3 passed in game through BagSmith's entry (user, 2026-12-22). AC20 passed with Sofabound's own (J1-J6, same day). The
  menu joins the same window switching as our windows, so they open one frame after the choice, once the menu has closed. Blizzard's menu button is never
  touched from addon code. The TOC names the one global function the menu calls.
- **Still open:** opening Options > AddOns > Sofabound in combat will probably still say "Interface action failed", because
  Blizzard's button rows cause it too (`docs/client-facts.md`, "Options page and Blizzard menus"). The user chose to keep the
  button there, knowing this (2026-12-22).

## Unproven client behavior
| Behavior the design needs | Why it's uncertain | Smallest in-game test (pass/fail) | Result |
|---|---|---|---|
| S1: the six new atlases exist | Names come from the export, which has no atlas data | Test 1. Pass: every line ends in two numbers | passed (user, 2026-12-22, screenshot): list bars 187x21, divider 630x1, checkbox and ticks 30x29 |
| S2: Blizzard's button texts exist and fit | The export has no global strings | Test 2. Pass: no `nil`, and each fits its button | passed (user, 2026-12-22, screenshot): Settings / Defaults / All Settings / These Settings |
| S3: a minimap button can take right-clicks and still be dragged, in and out of combat | Spec 037 only tested left-click and drag | Test 3. Pass: see below | passed (user, 2026-12-22): left and right clicks in and out of combat (screenshots), and dragging. Dragging in combat and an ability afterwards weren't reported separately; AC16 checks them |
| S4: Sofabound's icon draws in the round portrait | Only game icons have been used there | Test 4. Pass: the controller icon shows, round | passed (user, 2026-12-22, screenshot) |
| S5: a wrapped `GameTooltip` fits beside the window on the user's screen | It needs about 1292 UI units of width; what the game does on narrower screens is unknown | Test 4. Pass: it's beside the window and doesn't cover it | passed on the user's screen (2026-12-22, screenshot). Narrower screens are untested |

### In-game tests
`/reload` first, out of combat. Another `/reload` afterwards removes everything.

**Test 1**
```
/run for _,a in ipairs({"Options_List_Active","Options_List_Hover","Options_HorizontalDivider","checkbox-minimal","checkmark-minimal","checkmark-minimal-disabled"}) do local i=C_Texture.GetAtlasInfo(a) print(a,i and i.width,i and i.height) end
```
**Test 2**
```
/run print(tostring(SETTINGS),"/",tostring(SETTINGS_DEFAULTS),"/",tostring(ALL_SETTINGS),"/",tostring(CURRENT_SETTINGS))
```
**Test 3**
```
/run local b=CreateFrame("Button","SofaMap",Minimap) b:SetSize(31,31) b:SetPoint("CENTER",-104,0) b:SetFrameLevel(8) b:SetNormalTexture(136467) b:SetHighlightTexture(136477)
```
```
/run local b=SofaMap b:RegisterForClicks("LeftButtonUp","RightButtonUp") b:RegisterForDrag("LeftButton") b:SetScript("OnClick",function(_,m) print("SofaMap",m) end) b:SetScript("OnDragStart",function() print("SofaMap drag") end)
```
A dark round button appears on the left of the minimap. Left-click, right-click and drag it. Then do the same in combat, and
use an ability.
**Pass:** chat says `LeftButton`, `RightButton` and `drag` each time, a drag doesn't also print a click, the ability casts,
and there's no failed-action message or error. **If it fails:** drop the right-click and reach Settings the other three ways.

**Test 4** (out of combat)
```
/run local f=CreateFrame("Frame","SofaWin",UIParent,"ButtonFrameTemplate") f:SetSize(740,424) f:SetPoint("CENTER") f:SetPortraitToAsset("Interface\\AddOns\\Sofabound\\Media\\Icon") f:SetTitle("Sofabound Settings")
```
```
/run local t=GameTooltip t:SetOwner(SofaWin,"ANCHOR_NONE") t:SetPoint("TOPLEFT",SofaWin,"TOPRIGHT",16,-157) t:SetText("Default Ring Style",1,1,1) t:AddLine("How rings open when their Style is Default.",1,.82,0,true) t:Show()
```
**If it fails:** S4 uses a game icon. S5 puts the tooltip on the window's left when the right side has no room.

## Addon communication
None.

## Edge cases
- A module that isn't loaded: its row is left out. A page with no rows is left out of the list.
- The Options page can't be registered: no page, no error, and every other way to open the window still works.
- Turning off Minimap Button hides the button at once; `/sofa settings` still opens the window.
- A saved value that isn't valid is treated as its default, as today.
- `/sofa settings` while the window is open leaves it open.
- The addon menu entry stays with Minimap Button off, and works without a usable `Minimap`. In combat, or if combat starts as it's
  chosen, it shows the minimap button's red refusal and opens nothing.

## Out of scope
- Search, more pages, and settings per character.
- Making the Options > AddOns page work in combat.
- New settings, or changes to what the existing ones do.
- Reaching the minimap button with a controller.
- Changing the ring editor's footer to Blizzard's global strings.

## Acceptance criteria
- [ ] AC1: The window has the three pages, with the rows, order, controls, defaults and descriptions in the Design. Children
  follow `GetWindows()` (unit test).
- [ ] AC2: Each checkbox and select reads and writes the saved key in the Pages table with today's values, then calls the same
  module function as before (unit test).
- [ ] AC3: With a master off, its children are greyed, keep their values, can't be changed by mouse or controller, and are
  skipped by the D-pad (unit test).
- [ ] AC4: `/sofa settings` and `/sofabound settings`, minimap right-click, the ring editor's Settings button and the Options
  page's Open Settings button each open the window on Rings, with focus in the category list (unit test).
- [ ] AC5: Minimap right-click closes the window if it's open. Left-click and drag work as in spec 037, and the tooltip has the
  four lines in Wording (unit test).
- [ ] AC6: The editor and Settings are never both shown, including when placing. B from the category list returns to the editor
  only if Settings was opened from it and Controller Item Rings is on; otherwise it closes Settings (unit test).
- [ ] AC7: In combat nothing opens and the refusal shows in red from buttons and in chat from the command. Combat starting closes
  the window, its list and its dialog, and its keys are freed (unit test).
- [ ] AC8: The Options page has only the "Sofabound Settings" row and registers no settings. Its button closes Options and opens
  the window, and refuses with unapplied changes (unit test).
- [ ] AC9: D-pad, A, B and LB/RB do what the Controller table says on every kind of row, with no wrapping. The footer matches each
  state (unit test).
- [ ] AC10: All Settings resets every setting, These Settings only the shown page, and Cancel or B nothing. Rings, ring Styles and
  the minimap angle never change. The module functions run for what was reset (unit test).
- [ ] AC11: With Gamepad UI off there's no footer, arrow, glow, focus band or button icons (unit test).
- [ ] AC12: The tooltip has the Design's text and position, and hides when focus or the mouse leaves, a list or the dialog opens,
  or the window closes (unit test).
- [ ] AC13: The strings outside the window read as in Wording, and no macro name, command or saved key changed (unit test).
- [ ] AC14: The TOC version is 0.11.0. `CHANGELOG.md` and `README.md` have one 0.11.0 section with the old 0.10.1 lines and this
  spec's, and the README uses the new setting names. `check.sh` exits 0.
- [ ] AC15: Every footer in the addon, in every state, draws its prompts left to right in Blizzard's order with B last, and the
  Defaults dialog's buttons are A, X, B. The test finds footers by itself, so a new footer with a wrong order fails it (unit
  or static test).
- [ ] AC16 (in game): The window looks like the approved mockup with Blizzard's art. Every way to open it, every row, the selects,
  Defaults, both selects' lists, the footers' button order, mouse and controller, and Gamepad UI on and off all work. In combat,
  the minimap button still drags, a right-click shows the red refusal, and abilities cast afterwards. After using it, abilities, the
  Auction House and Blizzard's Options still work with no failed-action message, blocked action or Lua error.
- [ ] AC17: The editor and Settings join LT/RT switching when shown and leave when hidden (after combat if it's refused). They hold
  their keys and show focus looks only while focused, as in "Focus with other windows" (unit test).
- [x] AC18 (in game): LT/RT move between a Sofabound window and Blizzard's, and only the focused one reacts. No failed-action message,
  blocked action or Lua error after buying, using a mailbox, or combat starting with our window focused.
- [ ] AC19: The TOC lists Sofabound in Blizzard's addon menu. Choosing it does what the minimap button's click does, one frame later:
  right-click toggles Settings, and any other button, or none, toggles the ring editor, with the same red refusals (unit and static test).
- [ ] AC20 (in game): Sofabound is in the addon menu with its icon. A, left-click and right-click work, with and without another window
  open, and the opened window has focus. In combat it shows the red refusal or the menu doesn't open. No failed-action message, blocked action, Lua error or
  stuck buttons afterwards.
- [ ] AC21: Starting to place takes every other window but pop-ups off the LT/RT list. Every way placing ends puts back, once, those still open,
  after combat if it's refused. Placing waits while a window or pop-up has focus, and doesn't start with a pop-up or the Buy dialog
  open (unit test).
- [ ] AC22 (in game): With the bags, the Auction House or both open, a ring can be placed on any bar, and LT/RT, buying and abilities work
  afterwards. No failed-action message, blocked action, Lua error or stuck buttons.

## Open questions
None.
