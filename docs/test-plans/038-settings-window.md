# Test plan 038: Sofabound Settings window

Spec: docs/specs/038-settings-window.md (texts and layout: see its Design)
Tasks: docs/tasks/038-settings-window.md
Branch: spec/038-settings-window
Client: WoW Forever, Interface 16001. Release under test: 0.11.0

Automated: AC1-AC15, AC17 and AC19 are covered (`.claude/scripts/check.sh`). This plan covers AC16, AC18, AC20 and what the tests can't show.

## How to use this plan

- Mark each step **P**, **F**, **D** (deferred, say why) or **U** (untested). Never mark P for something not seen.
- Keep `/console scriptErrors 1` on. Watch for Lua errors, "Interface action failed" and blocked-action popups.
- "Interface action failed" shows once per load: **`/reload` before each step marked (reload)**.
- "Keys come back" means: your jump, D-pad, A, B, X, LB and RB do their normal actions again.
- **Not failures:** "Interface action failed" when you open Options > AddOns > Sofabound **in combat** (known,
  accepted risk); the minimap tooltip's gold title (open question, say if you want it white); A/B icons staying on
  the Buy dialog under a Sofabound window (older).

## Install

Delete the installed `Sofabound/` folder (and any older copy under a former name) from
`/Applications/World of Warcraft/_forever_/Interface/AddOns/`, then copy the repo's `Sofabound/` in. Do not copy over
it. Log in and `/reload`: Sofabound shows 0.11.0.

## Setup

Controller with Enable Gamepad UI (Beta) on, plus mouse and keyboard. Two rings with slices, one of them on your
action bar. An ability to use, and weak enemies you can stay in combat with. Access to the Auction House for B.
Placing a ring with the Buy dialog open should be refused (K3): use a cheap item, in case A still buys.

## A. Combat (do first)

- **A1 (reload)** Get into combat and **drag** the minimap button. It moves and stays, nothing opens. Use an ability:
  it casts, no message.
- **A2 (reload)** In combat, **right-click** the button: red "Settings can be opened after combat.", the icon shifts
  while held and returns, nothing opens. Use an ability: it casts. Then `/sofa settings`: the same text in chat.
- **A3 (reload)** Out of combat open the window, then pull. It closes at once and keys come back. Repeat with a
  select's list open, and with the Defaults dialog open. After the fight it stays closed, keys normal (X too).
- **A4 (reload)** Open the ring editor and pull: it closes, keys come back.

## B. Auction House and other UI (use a cheap item: a wrong A spends gold)

- **B1 (reload)** Open the Buy dialog, then `/sofa settings` and press **A** a few times on the category list and rows:
  while Settings has focus it never buys. Same with the ring editor (`/sofa rings`). Close with B: focus goes back to the
  Auction House, and the dialog's A/B work again.
- **B2 (reload)** Buy dialog open and controller put down: right-click the minimap button, then pick up the controller
  and press A as your first input. It never buys.
- **B3** On the Buy tab and on the Sell tab, open Settings, open Defaults and press **X**: the Rings page resets;
  nothing is bought or posted.
- **B4** After the Defaults dialog closes by X, A, B, Escape and the close X in turn, X does its usual Blizzard action,
  with nothing extra happening as you let go.
- **B5** With the Auction House open and Settings focused, LB and RB change categories, not AH tabs. With LT/RT focus on the
  Auction House, they change AH tabs, not categories.
  (A single AH tab switch right after the AH updates is a known older gap; record it, not a fail.)
- **B6 (reload)** After using the window a while: use abilities, switch AH tabs and search, open Blizzard's Options and
  change something with the controller, then close. No failed-action message, blocked action or error.

## I. Focus with other windows (F1, new; do right after A)

The button icon at a window's bottom edge (LT, RT or View) is Blizzard's: it says which button moves to that window.
- **I1 (reload)** Close every other window, open Settings, then pull an enemy. It closes, and **during the fight, before
  pressing View**, jump, D-pad and face-button abilities work. No "Interface action failed". Repeat (reload) with the ring editor.
- **I2 (reload)** Same with the bags open too, and once while placing a ring. After the fight LT/RT, the bags and both our windows
  work.
- **I3 (reload)** Open the Auction House, the bags and the ring editor. LT/RT reach all three. Only the focused one has the glow
  and reacts to A, B, X, Y, D-pad, LB and RB; without focus the editor hides its arrow and footer. No yellow arrow on it. Repeat
  with Settings.
- **I4** With our window open but the Auction House focused: buy something cheap, and the X, Select and Start shortcuts work.
- **I5 (reload)** Do I3 and I4, then keep a mailbox open 30 seconds, close it, walk 10 seconds and use an ability: no popup,
  blocked action or error.
- **I6** Change focus away and back with each of these open: a select's list, Defaults, a Style list, Add Slice, Delete, a held
  slice. Each is still there and works again.
- **I7** Change Name: type two letters, go to the Auction House search box and type there, and come back. The name is still there and
  typing reaches it. (All of it being selected on return is known.)
- **I8** Press View with our window focused: your normal buttons work and the window stays open. View again: it has focus.
- **I9** The LT, RT and View icons on our windows are whole and cover no button. **RECORD** if our window hides too much of a
  focused window behind it.
- **I10** Open the editor from an empty ring on your action bar: it has focus, and closing it gives your buttons back.

**F1 retest list:** I1-I10, A3, A4, B1-B6, C5, C8-C11, one ring placement (Y) with the Auction House closed and one with it open, and H1.

## J. Blizzard's addon menu (F3, new)

Probe P3 passed through BagSmith's entry. These check Sofabound's own. Gamepad UI on.
- **J1 (reload)** Open the addon menu on the minimap: Sofabound is listed, and its icon is clear and lines up with BagSmith's.
- **J2** Choose it with A: the ring editor opens with focus, with no yellow arrow or menu footer left behind. B closes it, and jump and
  abilities work. Do it again with the bags open: LT/RT switch between the two, and B gives focus back to the bags.
- **J3** With the mouse, left-click it twice, then right-click it twice: the editor opens and closes, then Settings opens and closes.
- **J4 (reload)** In combat, left-click and right-click it: a red refusal each time and nothing opens, or the menu doesn't open. An
  ability casts afterwards.
- **J5** Turn Minimap Button off: the entry is still there and works. Turn it on again.
- **J6 (reload)** Choose it with A at the Auction House, close the editor, then buy something cheap: normal, with no failed-action message.

**F3 retest list:** J1-J6, C2 and A2 (the minimap button uses the same code).

## C. Ways in and out

- **C1** `/sofa settings` and `/sofabound settings` open it on Rings, focus in the category list. Typed again, it
  stays open. After closing on another page it reopens on Rings.
- **C2** Minimap right-click opens it and right-click again closes it. Left-click opens the ring editor and closes
  Settings. Holding either button shifts the icon, which returns on release, also if you let go off the button.
- **C3** Options > AddOns > Sofabound: one row "Sofabound Settings" with **Open Settings**, label and button not cut off.
  The D-pad reaches it and A presses it: Options closes, the window opens, focus in the list, no Blizzard cursor left
  behind. Pointing at the row shows Blizzard's small tooltip with the row's name (fine).
- **C4** Change a Blizzard option that needs Apply, then press Open Settings: red "Apply or cancel your Options changes
  first.", Options stays open.
- **C5** In the ring editor, D-pad Up from a top slot to **Settings**, Down returns; with no rings (another character, if
  handy) Right from New Ring reaches it. A opens Settings. B in the category list (footer **B Back**) returns to the
  same ring. Each switch looks like one switch, nothing extra happens on release, and keys come back after closing.
- **C6** The Settings button is clear of the border and close X, arrow and highlight not cut off, and stays bright above
  the dim while an editor popup is open.
- **C7** From Settings (opened from the editor), turn Controller Item Rings off: the list's footer says **B Close** and
  B closes. Opened the same way, off then on again: **B Back**.
- **C8** Press A on **Edit Rings**: one switch to the editor, nothing extra on release; closing the editor doesn't bring
  Settings back, and keys come back.
- **C9** Start placing a ring (Y), then `/sofa settings`; repeat with minimap right-click. Placing ends with your changes
  kept, the window opens, keys come back after closing. (The window must not open with placing still running.)
- **C10** Close by B, the close X, Escape, Alt-Z and a loading screen (hearth): each closes all of it, also with a list
  or the dialog open. It doesn't return after Alt-Z again. Keys come back, and reopening shows no old highlight or
  tooltip.
- **C11** In the ring editor (its window code is now shared), A, B, X, Y, LB/RB and the D-pad still work as before,
  and keys come back after closing it.

## D. Controller, footers and tooltip

Footers, left to right: category list **A Select, LB/RB Category, B Close** (Back from the editor); a row or Defaults
**A Select, LB/RB Category, B Back**; open list **A Select, B Cancel**; dialog none (icons on buttons, A, X, B).

- **D1** Walk all three pages: Up/Down in the list shows the page; A or Right enters; Left or B goes back; Up from the
  first row reaches Defaults and Down returns; nothing wraps; LB/RB change page and focus its first row. Footers match.
- **D2** Leave the mouse resting on row 3, then use only the D-pad, also right after opening with the controller. The
  description follows the focused row, with no second band. **RECORD** if it stays on row 3.
- **D3** Each tooltip is right of the window, level with its row, about 260 wide, name in white, text gold. Default Ring
  Style and Use Slices With: "Ring:", "Flyout:", "Flick or Tap:", "Tap Only:" are white, line breaks right. Those and
  X Button Shortcuts wrap cleanly, with no lines left over from another tooltip.
- **D4** If you can make the screen narrow (large UI Scale or a narrow window): **RECORD** where the tooltip goes and
  whether it covers the window, Defaults or the close X. Otherwise mark U.

## E. Rows and selects

- **E1** Toggle every checkbox with A and by clicking anywhere on its row, then check the effect: rings tap, bumper tabs
  and right-stick scroll per window, Buy Confirmation, X shortcuts, search shortcuts, Sell Slot Jump, minimap button.
  Changes apply at once, survive closing with B, and survive a `/reload`. Your old choices were kept on install.
- **E2** Default Ring Style and Use Slices With: Left/Right steps, A opens the list, A chooses, B cancels; with the
  mouse use arrows and the list. The change works on a ring (flyout or ring; flick on or off).
- **E3** Step to the last value with the mouse and hold still: the arrow greys, band and description don't flicker or
  stick. Each open list fully covers what's under it, no arrow or row text showing through.
- **E4** Turn Controller Item Rings off: Default Ring Style, Use Slices With, Edit Rings and their labels look
  disabled (also an unticked greyed box on Windows, after turning off a master there), values readable, D-pad skips
  them, clicks do nothing, and hovering any part still shows the description.
- **E5** With rings off, left-click the minimap button: red "Controller Item Rings is turned off. Turn it on in /sofa
  settings."; `/sofa rings` shows it in chat. Turn rings on again.

## F. Defaults dialog

- **F1** Change something on two pages, then: **B** (Cancel) changes nothing; **X** (These Settings) resets the shown page
  only; **A** (All Settings) resets all. Repeat once by mouse. Rings, each ring's Style and the minimap position stay.
  Focus returns to Defaults.
- **F2** Solid background, question readable and clear of the buttons, "These Settings" and its X icon fit, dim meets
  the border cleanly and blocks clicks, title bar, close X and Defaults stay bright, glow only on the dialog.
- **F3** With the mouse resting on a row, open the dialog with the controller: no description, and no band stuck on the
  row after B.

## G. Look (compare with the approved mockup, screenshot each page)

- **G1** Frame, round icon, title, category list, page title, divider (524 wide) and rows look like Blizzard's Options.
- **G2** The gold bar still reads as selected under the hover bar; bar ends are clean against inset and border.
- **G3** The focus arrow covers no text in the list or on Defaults, at both ends of its drift.
- **G4** Moving the mouse between the Edit Rings row and its button doesn't flicker the band or description.
- **G5** Add Slice picker: "Add Slice to Ring ..." on one line under its title, Gamepad UI on and off.
- **G6** The minimap tooltip shows its four lines and stays on screen with the button at several places.

## H. Gamepad UI off (reloads the UI) and mouse

- **H1** With it off: open by minimap, command and Options; no footer, arrow, glow, focus band or dialog button icons.
  Every row, select, Defaults, categories and the close X work by mouse; tooltips show on mouse-over. The keyboard
  Escape closes it. G5 again. Turn it back on.

## After the test

If A1 and A2 pass, `/fix-results` can record in `docs/client-facts.md` that a `Minimap` child button takes right-clicks
and drags in combat without taint.

## K. Placing a ring with other windows open (F2, new; K1-K6 first of all)
"Works" means LT, RT and both light up the action bar, and the ring goes on the slot you pressed.

- **K1 (reload)** Auction House open: `/sofa rings`, Y on a ring, place it with LT held. It works, the Auction House stays open, and the
  editor comes back with focus. Close the editor. Then switch tabs, search, and buy something cheap: all normal.
- **K2 (reload)** Same with the Auction House **and** the bags open, but press B instead of placing. Close the editor: LT/RT reach both windows. Buy
  something cheap again. **RECORD** any flicker, or an LT/RT icon left on a window while placing.
- **K3** With the Buy dialog open on a cheap item, LT/RT to the editor and press Y: a red line ("Finish with the open pop-up or loot
  window first."), the editor stays open and nothing is bought. If you can, try it with a loot window, loot roll or guild invite too.
- **K4 (reload)** Bags open: place a ring, once each with LT, RT and both. Change page with LB+RB while placing.
- **K5 (reload)** Bags open, start placing, then pull an enemy. Placing ends. During the fight abilities, jump and LT/RT work. After it, the
  bags may take focus: press View, and your buttons work.
- **K6** After K1-K5: abilities, a mailbox, and walking all work, with no failed-action message, blocked action or Lua error.
- **K7** While placing, open the bags with the mouse or keyboard: the panel loses its footer and glow, and the bags get the buttons. Close them
  (or press View): the panel gets them back and placing works. Repeat with a spell held: its icon and name stay.
- **K8** While placing with the bags open, close the bags, then press B. The editor comes back and the bags stay closed.
- **K9** Bags open, end placing with Escape, Alt-Z, `/sofa settings` and `/sofa rings`. Each time the bags can be reached with LT/RT afterwards.
- **K10** Use the bag search box, then LT/RT to the editor, Y, close the bags, B, and close the editor: jump and abilities work at once.
- **K11** No other window open: placing works as before. **RECORD** what View does while placing with the bags open (a red Blizzard line is expected).

**F2 retest list:** K1-K11, I1-I3, I8, C9 and H1.

## Results

### 2026-12-22, commit 1cfd37b (0.11.0)
| Step | Result | Seen |
|---|---|---|
| A1-A4 | P | |
| B1-B6 | F | Reported for the whole section, not step by step. Another window (e.g. the Auction House) shows as focused, and LT/RT switch focus between the Auction House and the bags, but the ring editor always controls the buttons. The user expects the focused window to. No purchase, error or blocked action was reported either way. See F1 |
| C1-C3 | P | |
| C4 | U | The user couldn't find an option that needs Apply |
| C5-C11 | P | |
| D1-D3 | P | |
| D4 | U | The user can't make the screen narrow |
| E1-E5 | U | Spot check only: the few things tried worked. The user accepts the risk of issues (2026-12-22) |
| F1-F3 | P | |
| G1-G3, G5, G6 | P | |
| G4 | P | No flicker seen; the user wasn't sure they did the step right |
| H1 | P | |

The user reported these without details per step.

### 2026-12-22, commit 3ed86ef (F1 retest)
| Step | Result | Seen |
|---|---|---|
| I1-I10 | P | I1 and I2 confirmed separately by the user |
| A3, A4, B1-B6, C5, C8-C11, H1 | P | Reported together as "all the retests passed" |
| Ring placement (Y), Auction House closed | P | |
| Ring placement (Y), another window open | F | With the bags or the Auction House open, the triggers change window focus instead of the action bar, so the ring can't be placed where the player wants. See F2 |
| Not in the plan | F | Sofabound isn't listed in the minimap's addon menu, where BagSmith is (screenshot). See F3 |

The user reported these without details per step. Nothing was reported for the RECORD item in I9.

### 2026-12-22, commit 3ed86ef (probe P3 for F3)
| Step | Result | Seen |
|---|---|---|
| P3 (`docs/tasks/038-settings-window/F3.md`) | P | Reported as a whole, without detail per step. It ran through BagSmith's entry, so J1-J6 are untested |

### 2026-12-22, commit 3ed86ef (probes for F2, `docs/tasks/038-settings-window/F2.md`)
| Step | Result | Seen |
|---|---|---|
| P2, step 3 | F | `RunBinding` was blocked, with a blocked-action popup. Focus stayed on the bags |
| P4, bags open | P | Reported as a whole, without detail per step |
| P4, Auction House open | not tested | The user accepted the fix without it. K1-K3 check it |

### 2026-12-22, commit faa827f (F2 and F3 retest)
| Step | Result | Seen |
|---|---|---|
| K1-K8, K10 | P | Nothing was reported for the RECORD item in K2, or on whether K3 was tried with a loot window, loot roll or guild invite |
| K9 | P | Alt-Z closes the bags too, so they have to be reopened. The user calls this working as expected |
| K11 | P | RECORD: a red line saying there's no frame to focus |
| J1-J6 | P | |
| A2, C2, C9, H1, I8 | P | |
| I1-I3 | U | On the F2 retest list but not reported. They passed on 3ed86ef, before F2 |

The user reported these without details per step.
