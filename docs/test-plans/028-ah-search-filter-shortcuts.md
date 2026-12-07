# Test plan 028: Select and Start jump to the AH search box and Filter button

Spec: docs/specs/028-ah-search-filter-shortcuts.md
Tasks: docs/tasks/028-ah-search-filter-shortcuts.md
Branch: spec/028-ah-search-filter-shortcuts
Client: WoW Forever, Interface 16001. Release under test: 0.9.3 (untagged, no version bump)

Automated checks: see the addon-tester report (luacheck 0 warnings, busted 5122 passing with 0 pending,
TOC version 0.9.3 equals the newest CHANGELOG heading, Interface 16001). The stubs can't show taint,
what the client does with Select and Start, or how the icons look. This run checks those.

## How to use this plan

- Mark each step **P**, **F**, **D** (deferred, say why) or **U** (untested). Never mark P for something
  you did not see. D and U are not passes.
- Keep `/console scriptErrors 1` on. Watch throughout for Lua errors, "Interface action failed" and
  blocked-action popups. "Interface action failed" shows once per load, so **`/reload` before each
  step marked (reload)**.
- Change the setting **out of combat** (opening Options > AddOns > Sofabound in combat already gives
  "Interface action failed", an older open issue).
- If something fails, write down the step ID, exact message, which tab, whether the box was focused, and
  whether you did `/reload` since the install.

## Install

1. Delete the installed `Sofabound/` folder (and any older copy under a former folder name) from
   `/Applications/World of Warcraft/_forever_/Interface/AddOns/`, then copy the repo's `Sofabound/`
   folder in. Do not copy over it.
2. Log in and `/reload`. Make sure no probe from the spec (`SofaboundProbeMenuKey`) is left over.

## Setup

- Controller, Gamepad UI on, stand at an Auction House, out of combat unless a step says otherwise.
- Select is the Back/Select button (PADBACK), Start is the Forward/Start button (PADFORWARD).

## A. Riskiest first: the full run, taint (AC7)

- **A1** (AC7, reload) `/reload`. Open the AH on the Buy tab with the controller. Expected: Select and
  Start icons show, one just right of the search box, one just left of Filter. Press **Select**.
  Expected: the cursor jumps to the search box and you can type at once. Type a search and run it.
  Expected: results load, the cursor isn't pulled back to the box. No errors.
- **A2** (AC7) From the results, move the D-pad into the list, wait for it to load, buy one cheap item
  with Blizzard's Buy flow. Expected: buying works, no "Interface action failed", no blocked popup, no
  Lua error.
- **A3** (AC7, reload) `/reload`, Buy tab. Press **Start**. Expected: the cursor lands on the Filter
  button (no menu opens, no game menu). Press **A**. Expected: Blizzard's Filter menu opens. Move through
  it with the D-pad, toggle a filter on and off, close with **B**. Run a search, buy one cheap item,
  then press **Escape** or B to close the AH. Expected: all clean, no failed-action message, no blocked
  popup, no Lua error.
- **A4** (AC7, Select and Start while typing, T1 carry) Press Select to focus the search box, type a few
  letters, then press **Select** again. Note exactly what happens: does the shortcut run, does anything
  else happen (focus lost, Blizzard action), any error? Then type again and press **Start**. Expected
  by design if our handler gets the key: the cursor moves to Filter. Note whether the **search box keeps
  keyboard focus** after Start (can you still type, does the on-screen keyboard stay?). Either result is
  recorded, not a failure, unless there is an error or the controller gets stuck.
- **A5** (AC7, edge) With the cursor already on the search box (press Select, then Select again out of
  typing): the Select icon is hidden and Select does nothing. With the cursor on Filter: the Start icon
  is hidden and Start does nothing. Move off with the D-pad: the icon comes back.
- **A6** (AC7, edge; expected result changed by F1, 2026-12-07) Open the Filter menu with A, then
  press **Start**. Expected: the shortcuts are off while the menu has focus, so Start does Blizzard's
  normal action (the radial game menu opens and the AH loses focus), as in Blizzard's professions
  window. No errors. (Select there takes focus away, also Blizzard's normal action.)
- **A7** (ring, index note) Out of combat at the AH with the shortcuts live, open a Sofabound ring, then
  press Select (and again with Start). Expected: the ring closes (spec 025) and the shortcut runs too,
  with no errors. Note anything odd.

## B. Icons and when they hide (AC8)

- **B1** (AC8) Buy tab, look at the icons. Expected: Blizzard-style Select and Start icons, not covering
  Favorites, the search box, Filter, its red clear-filters X, or Search. Note if they look crowded or
  overlap (adjusting offsets would be a fix). Check both the browse results and an item's buy panel.
- **B2** (AC8) Switch to the **Sell** tab and the Auctions tab. Expected: icons gone, and Select and
  Start do their normal things (Select takes focus from the AH, Start opens the radial game menu). Back
  on Buy: icons and shortcuts return.
- **B3** (AC8) Move the mouse (mouse mode). Expected: icons gone, Select and Start normal. Press a
  controller button to return: they come back.
- **B4** (AC8) Open the Buy dialog (select a result, press Blizzard's Buy). Expected: icons gone while it
  shows, Select and Start normal; back after it closes. Same for the quantity picker (X on the buy
  panel): icons gone while open, back after.
- **B5** (AC8) Open the ring editor (`/sofa` editor) or the bags so the AH loses focus. Expected: icons
  gone, shortcuts off. Back when it ends.
- **B6** (AC8) Turn the setting off (see C1). Expected: icons gone, Select and Start normal.

## C. Setting (AC9)

- **C1** (AC9, reload) `/reload`, Options > AddOns > Sofabound, out of combat. Hover "Search and Filter
  shortcuts": the tooltip says that on the Buy tab Select jumps to the search box and Start goes to
  Filter. It is on by default. Open the AH on the Buy tab (icons show), then without a reload turn the
  setting off. Expected: icons vanish at once, Select and Start do their normal actions. Turn it on:
  icons and both shortcuts come back. No reload needed either way.
- **C2** (AC9) Turn it off, `/reload`, open the AH. Expected: it stays off (no icons). Turn it on again
  and `/reload`: on.

## D. Combat and edge cases

- **D1** (combat, D if you can't) With the AH open and the icons showing, get into combat. Expected:
  icons hide, Select and Start behave normally, no errors. After combat they return. If Start seems dead
  at the start of a fight, that is T1 open nit 1 (bindings stay on inert buttons when lockdown has
  begun): note it. As in earlier specs you may not be able to be in combat with the AH open: mark D.
- **D2** (nit 2) If you run another addon that binds Select or Start, note that ours takes the key back
  while the shortcuts are live (by design). Mark D if you have none.
- **D3** (edge) `/reload` with the AH closed, then open it: no errors, shortcuts come up on Buy.
- **D4** (taint) After A1 to A3, close the AH and open the bags, the game menu and a gamepad spell
  flyout. Expected: normal, no failed or blocked messages, no Lua errors.

## E. Docs check

- **E1** (AC10) The CHANGELOG 0.9.3 entry and README "New in 0.9.3" each have a line for this feature,
  and the TOC still says 0.9.3. (Open nit from T2: README's permanent "What it does" list has no entry
  for this feature yet.)

## Results

### Run 1: 2026-12-07, 0.9.3 (untagged) at d291710, out of combat

- **A1** P. **A2** P. **A3** P.
- **A4** Seen, not a pass or fail by itself (the step only records what happens). Select pressed while
  typing in the search box: nothing happened and typing could go on. Start pressed while typing: the
  cursor moved to Filter and typing **could still go on** (the box kept keyboard focus). Then A opened
  the Filter menu, and Select with the menu open made **the whole AH window lose focus**. The user says
  Blizzard's professions window does the same. The last part is part of **F1**.
- **A5** P (user: icons behave as expected). The Select icon hides whenever the cursor is on the search
  box, whether or not the box takes typing. The Start icon hides with the cursor on Filter **or inside
  the Filter menu**.
- **A6** **F** (F1). Start put the cursor on Filter, A opened the menu, then Start opened **Blizzard's
  radial game menu** and the AH lost focus. Expected: nothing opens or closes by itself. The user says
  Blizzard's professions window does the same. No error was reported.
- **A7** Seen, not marked. A ring could not be opened with the controller at the AH; the user opened one
  by clicking it with the mouse while the AH was open. Then Select or Start closed the ring, and the
  cursor moved where it should. No error was reported.
- **B1** P. **B2** P. **B3** P (moving the mouse changed nothing; clicking elsewhere just moved focus,
  matching the earlier focus steps). **B4** P. **B5** P. **B6** P.
- **C1** Partly seen. The tooltip check wasn't reported. The Options page **couldn't be opened while
  the AH was open**, so turning the setting off and on with the AH open is **D**. The setting did take
  effect without a reload.
- **C2** P.
- **D1** D (couldn't get into combat). **D2**, **D3**, **D4** U (not reported).
- **E1** P.

F1 decided 2026-12-07: the user chose to match Blizzard, and the spec's edge case and A6's expected
result were changed to match. What was seen in A6 and at the end of A4 is the new expected result,
so **A6** counts as P under the changed step. No code changed, so nothing needs retesting.

**Spec 028 marked as passed by the user, 2026-12-07.** The user accepted these as untested risks:
D1 (combat at the AH, couldn't get into combat), D2 to D4 (not reported), and C1's off and on toggle
with the AH open (the Options page couldn't be opened with the AH open).
