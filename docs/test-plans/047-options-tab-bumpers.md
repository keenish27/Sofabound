# Test plan 047: LB and RB for the Options window's tabs

Spec: [047](../specs/047-options-tab-bumpers.md). Client: WoW Forever, Interface 16001. Release under test: 0.12.3.

Play with a controller. Mark each step **P**, **F** or **U** (not tried, say why). Never P for something you didn't
see. Nothing in this plan has been seen working in game yet. "Options" is Blizzard's Options window, and "the icons"
are the LB and RB icons beside its two tabs.

**In every step, a Lua error, "Interface action failed" or a blocked-action popup is a fail.** "Interface action
failed" shows only once per load, so `/reload` (out of combat) before each new try. Opening Sofabound's own page under
Options > AddOns **in combat** already gives that message (a known problem, not part of this spec): don't do that.

## Quick test

About 10 minutes.

**Setup.** Install only when you ask for it, with the game closed (see "Install" below). In game: Gamepad UI on,
`/console scriptErrors 1`, then `/reload`. Stay out of combat until step 6.

**Critical**

1. Open Options and press RB, then LB. Each time the tab and the left list change, and the icon at that end is grey. (A1)
2. With the cursor on an entry in the left list, press RB, then Down, Up and A. The cursor stays visible, moves one entry at a time and A opens that entry. Repeat with LB. (A2)
3. Go into a page on the right, press RB, then use the D-pad, then B. The cursor never disappears or gets stuck. (A3)
4. Open and close a dropdown anywhere in Options. Then on Keybindings, pick a binding and press RB. Do it once more, pressing RB as fast as you can after picking the binding. RB is bound both times and that press doesn't change the tab. Put the old keys back. (A4)
5. Change any option, close Options, `/reload`. The change is still there, and so are your key bindings. (A5)
6. Open Options next to an enemy and let it attack you. The icons go away, with no error. After the fight, if Options is still open and focused, they come back. (A6)

**Highly needed**

7. Look at the icons: LB is left of the first tab, RB right of AddOns, neither is cut off by the border or covers the title, a tab or the search box. Close Options: the icons are gone and LB and RB do their usual things. (B1, B2)
8. `/sofa settings`, Windows page: **Options** is under Communities, ticked. Untick it: Options has no icons. Tick it again. `/sofa new` shows a "Bumpers in Options" note. (C1, C4)

## Install

With the game closed, delete `Sofabound/` (and any copy under a former name) from
`/Applications/World of Warcraft/_forever_/Interface/AddOns/`, then copy the repo's `Sofabound/` in. Never copy over it.

## A. Riskiest first (out of combat, after a `/reload`, unless it says otherwise)

A1 to A5 are the spec's "Final in-game test". A secure tab click in this window is new (O1, confident), and the D-pad
and key binding after it are risks you accepted on 2026-12-28 (O2, O3).

| Step | What to do | Pass | AC |
|---|---|---|---|
| **A1** | Open Options. Press RB, RB again, LB, LB again | RB shows AddOns and its list, LB goes back. The second press at each end does nothing and that icon is grey. The page on the right stays until you pick from the list | AC1 |
| **A2** | Cursor on an entry in the left list: RB, then Down, Up, A. Repeat with LB, and once with the cursor far down the list | the cursor is on something you can see, moves one entry at a time, and A opens that entry. If it gets lost, note where it was | AC6 |
| **A3** | Go into a page on the right, press RB, then the D-pad, then B. Repeat with LB | the cursor never disappears or gets stuck, and B works as usual | AC6 |
| **A4** | Open and close a dropdown in Options. Go to Keybindings, pick a binding that has a free slot, wait a second and press RB. Pick another slot and press LB. Then pick one more and press RB as fast as you can | each time the bumper is bound and that press doesn't change the tab, even the fast one. While it waits for a key both icons are grey. Once it's bound, the bumpers switch tabs again, which is right. Afterwards put the old keys back: if RB or LB was taken from another action, give it back | AC4, AC10 |
| **A5** | Change any option after using the bumpers. Close Options, `/reload`, look again | the option and the bindings are as you left them | AC10 |
| **A6** | Open Options next to an enemy and let it attack. Press LB and RB during the fight, then finish it | the icons go away as combat starts, and the bumpers don't switch tabs. If Options is still open and focused afterwards, the icons come back | AC3 |

If A2 or A3 loses the cursor, stop there and report it: the spec's Behavior 4 names the fix.

## B. Look, focus and closing

| Step | What to do | Pass | AC |
|---|---|---|---|
| **B1** | Look at both tabs. The first tab starts close to the window's left edge | LB and RB sit beside the tabs like at the Auction House, not cut off or lost on the border, and not covering the title, tabs or search box | AC2 |
| **B2** | Close Options with B | icons gone, LB and RB act as before | AC3 |
| **B3** | Open a dropdown in Options with A, then close it with B. Do the same with a pop-up, such as the page's Defaults button, and **cancel** it | the icons hide while it's open and LB/RB don't switch tabs; both come back when it closes | AC3 |
| **B4** | With bags open, move focus away from Options and back with LT/RT (skip if you can't) | the icons hide and return with focus | AC3 |
| **B5** | Leave Options on AddOns, close it and open it again | the grey icon matches the tab that's showing, and the bumpers work from there | AC1 |
| **B6** | Click the tabs with the mouse, with Options focused | the icons still show, and the grey side follows within a moment | AC1 |

## C. Setting, note and other windows

| Step | What to do | Pass | AC |
|---|---|---|---|
| **C1** | `/sofa settings`, Windows page. Untick **Options**, open Options | the row is after Communities, was ticked, and its description reads "Switch between the game's options and AddOns.". No icons, bumpers don't switch tabs. Tick it again | AC7 |
| **C2** | Untick Bumper Tab Switching, then tick it | Options is greyed with the other window rows, then usable again | AC7 |
| **C3** | Untick Options, then use the page's Defaults | it's ticked again | AC7 |
| **C4** | `/sofa new` (the window won't open by itself if you've already seen 0.12.3's notes) | "Bumpers in Options" comes before "Tell Me if It Doesn't Work", nothing cut off | AC11 |
| **C5** | If handy, LB/RB at Communities or the Auction House | tabs switch as before | AC8 |

## After the test

Record the results in the spec's "Unproven client behavior" table (O1-O3), and add to `docs/client-facts.md` whether
secure tab clicks in Options are clean, whether the D-pad survives the switch, and whether LB and RB can be bound there.

## Results

### 2026-12-29, 0.12.3 (branch `spec/047-options-tab-bumpers`, build `ff1aaba`)
The user ran the Quick test and reported all of it as passed.

- **A1-A6, B1, B2, C1, C4** **P**.
- **B3-B6, C2, C3, C5** **U**: not reported.

Also seen, reported as an oddity and not as a failure:

- **N1: the page and the arrow stay after RB.** In Options, RB showed the AddOns list, but the page on the right stayed as it was and the
  yellow arrow stayed on Sticky Targeting. This is Behavior 2 and 4: in the export, `SettingsPanelMixin:OnTabSelected` only changes the
  left list, however the tab is clicked.
- **N2: the arrow stays behind after B.** RB to AddOns, Down to Sofabound, A, B, then Up to BagSmith. BagSmith was highlighted and its page
  showed, but the yellow arrow stayed where Sofabound's page had been, and that page's "Sofabound Settings" tooltip was still up
  (screenshot). **Cause not known.** Sofabound's bumper code isn't involved in A, B, Up or the arrow, so Blizzard's navigation is likely, but
  whether the bumper switch before it, or Sofabound's own page, plays a part is untested. To tell: untick **Options** in `/sofa settings`,
  `/reload`, open Options, move up to the AddOns tab and press A, then repeat the same steps. If the arrow still stays behind, the bumpers
  aren't the cause. Tick **Options** again afterwards.
