# Test plan 015: Mounts, pets, toys and professions in rings

Spec: docs/specs/015-ring-collections-and-professions.md
Tasks: docs/tasks/015-ring-collections-and-professions.md
Branch: spec/015-ring-collections-and-professions
Client: WoW Forever, Interface 16001. Release under test: v0.7.4 plus fix T6 (pets via `SummonPetByGUID`)

Automated checks already passed: luacheck 0 warnings / 0 errors (39 files); busted 1586
successes / 0 failures / 0 errors / 0 pending with the Blizzard export; TOC `## Version: 0.7.4`
equals the newest CHANGELOG heading `## 0.7.4`; every `.lua` file is in the TOC; Interface 16001;
SavedVariables unchanged. Unit tests cover tab stepping, lists per tab, the filter note logic,
saved-data validation, secure attributes and snippet clearing per kind, greying, `/cc ring add`
forms, pet summon through the ring button's `PostClick` (up click only, never in combat, bad GUID or
missing API ignored), and a static check that no collection setter (`C_ToyBox.Set*`, `ForceToyRefilter`, ...) or
Blizzard_Collections load is in the addon. This plan covers only what the client can show: whether
the collection APIs exist and behave on Forever, whether the secure actions work, taint, and the
look of the six tabs.

## Setup

Install per CLAUDE.md "Installing" (delete the installed `Couchcraft/`, copy the repo's in), then
`/reload`. Run `/cc` to confirm v0.7.4. Keep `/console scriptErrors 1` on. You need:
- at least two collected mounts (one favourite), at least two pets of different kinds (ideally two
  of one kind, one marked favourite), at least two toys, and two professions (one with several book
  spells, for example Mining with Find Minerals and Smelting), plus Cooking, Fishing, First Aid;
- a ring with a few free slots; a second ring if possible;
- the Collections window (Toy Box tab) for the filter steps.

Watch for the whole session: any Lua error, "Interface action failed", or ADDON_ACTION_BLOCKED is
a FAIL (note which step and which kind).

## A. Picker tabs (AC1)

| # | Do | Expected | AC |
|---|---|---|---|
| A1 | `/cc rings`, press A on an empty slot. | Add slice picker opens on Items. Six tabs in order: Items, Spells, Professions, Mounts, Pets, Toys. | AC1 |
| A2 | Look at the tab labels at your normal UI scale. | All six labels are readable, not cut off or overlapping. Tabs do not pass the picker's right edge. Report the look (label size, padding). | AC1 |
| A3 | Look at the narrowest tab (Pets or Toys). | Its left and right edge art looks right (no gaps, no stretched or torn art). | AC1 |
| A4 | Look at the "Add slice" title and the Items tab. | They do not touch. If they do, report how much (plan: move tabs right about 8 px). | AC1 |
| A5 | Press LB on Items. | Nothing happens (no wrap). | AC1 |
| A6 | Press RB five times, watching the tab. | Items, Spells, Professions, Mounts, Pets, Toys, one per press; the open tab looks selected. | AC1 |
| A7 | Press RB on Toys. | Nothing happens (no wrap). | AC1 |
| A8 | Press LB back to Items. | Steps back one tab at a time. | AC1 |
| A9 | Click each tab with the mouse. | That tab opens, selection look follows. | AC1 |
| A10 | With a controller style, read the footer. | `LB Previous tab` and `RB Next tab`; LB drawn disabled on Items, RB drawn disabled on Toys. | AC1 |
| A11 | Switch to mouse/keyboard style (Couchcraft settings). | No footer in the picker. | AC1 |
| A12 | Press X in the picker. | Nothing (X unbound). | AC1 |

## B. Lists per tab (AC2 to AC6)

| # | Do | Expected | AC |
|---|---|---|---|
| B1 | Open Professions. | Each profession's non-passive book spells (for example Mining: Find Minerals, Smelting; Cooking; First Aid; Fishing), no recipes. Order: profession 1, profession 2, then secondaries (first aid, fishing, cooking), book order inside each, not alphabetical. | AC2 |
| B2 | Compare against the Spells tab. | Profession spells may also appear in Spells (accepted, no de-dup). Report if they do. | AC2 |
| B3 | Open Mounts. | Collected mounts you can use on this character, sorted by name. No uncollected or wrong-faction mounts. Open Collections to compare. | AC3 |
| B4 | Open Pets. | One row per pet kind (two pets of one species are one row), named by species. | AC4 |
| B5 | Open Toys before ever opening the Collections window this session (fresh `/reload`). | Report whether toys are listed or the tab is empty ("No toys to show."). Empty is allowed by the spec; note it. | AC5, AC6 |
| B6 | Open Collections, Toy Box tab once, close it, reopen Couchcraft picker, Toys tab. | Owned toys listed, sorted by name. Report whether B5 and B6 differ. | AC5 |
| B7 | Put one entry of each tab into the ring (via A), reopen the picker. | Those rows draw dimmed; A on them does nothing; the row stays in the list. | AC6 |
| B8 | If you can, test a character/tab with nothing (new alt, or a tab with no entries). | The tab shows its own line ("No mounts collected." etc.); LB/RB still page through all six. | AC6 |
| B9 | After `/reload`, open each tab at once. | Names may start as placeholders (`mount:123`) and fill in; no errors. Report which tabs filled late. | AC6 |

## C. Toy Box filter note (AC5b, AC13)

| # | Do | Expected | AC |
|---|---|---|---|
| C1 | Default Toy Box filters, open the Toys tab. | No note; rows start at the usual spot. | AC5b |
| C2 | In Collections, Toy Box, uncheck Collected (leave Not Collected on). Reopen the picker's Toys tab. | The note line appears under the tabs ("Some toys are hidden by your Toy Box filters (Collections -> Toys)."), rows move down by its height, nothing overlaps. Report whether it appears (relies on `GetNumLearnedDisplayedToys` / `IsUsingDefaultFilters`). | AC5b |
| C3 | Type text in the Toy Box search box so toys are hidden, reopen Toys. | Note shows (non-default filters). | AC5b |
| C4 | With the picker open on Toys, change the Toy Box filter back to default. | Note disappears when the tab rebuilds (`TOYS_UPDATED`) or on reopening. Report which. | AC5b |
| C5 | Look at the note when shown: wrapping, height, readability. | One readable line (or clean wrap) above the rows; last visible row still inside the picker; scrolling works. | AC5b |
| C6 | With the note showing, use D-pad up/down. | Focus never lands on the note. | AC5b |
| C7 | Check Items, Spells, Professions, Mounts, Pets with the filter still non-default. | No note on any of them. | AC5b |
| C8 | Use Couchcraft (add a toy, use it) and reopen the Toy Box. | Toy Box filters are exactly as you left them (nothing reset). | AC13 |

## D. Adding (AC3, AC4, AC5, AC11)

| # | Do | Expected | AC |
|---|---|---|---|
| D1 | Pick a profession spell, a mount, a pet and a toy from the picker, one by one. | Each returns to the editor with the new slot focused, right name and icon. | AC3, AC4, AC5 |
| D2 | `/cc ring add mount <exact mount name>` (any case). | Added. | AC11 |
| D3 | Shift-click a mount from the Mount Journal into chat or the chat box, then `/cc ring add mount ` plus the link. Run `/dump` of the link text if needed. | Report the link form that appears (`|Hmount:<spellID>` or `|Hspell:<id>`). The mount is added either way. | AC11 |
| D4 | `/cc ring add mount` with a spell that is not a mount (link or name). | "That isn't a mount." style message, nothing added. | AC11 |
| D5 | `/cc ring add pet <species name>`. | Added. | AC11 |
| D6 | Shift-click a pet from the Pet Journal to chat, add with `/cc ring add pet ` plus the link. | Report whether the link is `|Hbattlepet:<speciesID>`. If it does not produce one, name-only is fine. | AC11 |
| D7 | `/cc ring add toy <name>`, then with a toy item link, then with a plain item ID. | Each adds the toy. | AC11 |
| D8 | `/cc ring add toy Nonexistent`, with default Toy Box filters, then with Collected unchecked. | "No toy named ..." message; the second also mentions the Toy Box filters. | AC11 |
| D9 | `/cc ring add mount Nonexistent` and `pet Nonexistent`. | "No collected mount named ..." / "No pet named ...". | AC11 |
| D10 | Add the same entry twice; fill the ring and add one more; add in combat. | Duplicate refused, full ring refused, combat refused, with messages. | AC11 |
| D11 | `/cc ring add` (no text), `/cc help`. | Usage and help list the mount/pet/toy forms. | AC11 |
| D12 | `/cc ring list`, then `remove` and `move` on the new kinds. | Names and `(mount)`/`(pet)`/`(toy)` shown; remove and move work. | AC11 |
| D13 | Add an item whose name starts with "Mount"/"Pet"/"Toy" (if you have one) by name. | Needs its link or ID (keyword rule); report if confusing. | AC11 |
| D14 | Make slice 1 a mount, then a pet, then a toy; look at the Couchcraft macro icon. | Icon follows slice 1 each time. | AC9 |

## E. Using entries from the ring (AC8, AC12)

Open the ring with its normal binding out of combat.

| # | Do | Expected | AC |
|---|---|---|---|
| E1 | Type `/reload` first, so no `/run` test hook is left. Stand still outdoors, unmounted and out of combat. Choose **Summon Warhorse** (second tap fires). | It's summoned (`C_MountJournal.SummonByID` from the button's `PostClick`). No red error text, "Interface action failed", ADDON_ACTION_BLOCKED or Lua error. | AC12, AC13 |
| E1a | Dismount, then choose **Black Skeletal Horse**. | It's summoned, with no errors. | AC12, AC13 |
| E1b | Dismount. Open a different ring, page to the ring with the mount using LB/RB, and choose the mount. | It's summoned once. | AC8, AC12 |
| E1c | Right after E1, press Escape, then open Blizzard's gamepad action bar. | Both work. No "blocked from an action only available to the Blizzard UI". | AC13 |
| E2 | While on the Warhorse, choose its slice again. Repeat with Black Skeletal Horse. | Dismounts each time. If not, report it: using `C_MountJournal.Dismiss` needs a user decision. | AC12 |
| E2a | While on one mount, choose the other mount's slice. | Write down what happens (switches, dismounts or nothing) and any error. | AC12 |
| E2b | Enter combat unmounted, open the ring and pick a mount slice. Then leave combat and wait a few seconds. | Nothing happens, in combat or after it ends, and there's no error message of any kind. | AC12, AC13 |
| E2c | Pick a mount slice, then pick an item, a spell, a toy and a pet in turn (dismount first where needed). | Each does only its own action. None of them summons the mount through the addon. | AC8 |
| E2d | Mount up, enter combat, and pick the **same** mount from the ring. Then pick it again on foot. Leave combat and wait a few seconds. | Dismounts. The second pick does nothing, then or later. No errors. | AC8, AC12, AC13 |
| E2e | Enter combat mounted and pick your **other** mount. | Nothing happens, with no errors. | AC8, AC12 |
| E2f | In Ring style, open the ring before mounting, while mounted, while mounted in combat, and after dismounting. Compare it with the same mount on the action bar. If you can, also mount or dismount with the action bar while the ring is open. Repeat in Flyout style. | While mounted, that mount shows the same glowing icon as the action bar, in full color, in combat too. It's back to its own icon on foot. Other mounts keep their icons and normal greying. | AC9, AC10 |
| E2g | While mounted, look at the ring's macro icon on the action bar and the flyout's center icon. Out of combat, also open `/sofa rings`. | They all show the mount's own icon (slice 1 for the macro and the center), not the glowing one. | AC9 |
| E2h | After E2d, use a few abilities during and after combat, then press Escape and open the gamepad action bar. If you have a character with a pet bar, also use it, and dismiss and call the pet, after a combat dismount. | Everything works. No blocked-action popup. | AC13 |
| E3 | Choose a pet slice (the ring is fired by its action-bar macro, as always). Out of combat. | The pet is summoned. No "Interface action failed", no ADDON_ACTION_BLOCKED, no Lua error. (T6: the old `/summonpet` macro text did nothing from the macro-pressed ring button; pets now use `C_PetJournal.SummonPetByGUID` from the button's `PostClick`.) | AC12, AC13 |
| E3a | Right after E3, press Escape, then open Blizzard's gamepad action bar. | Escape menu and the gamepad action bar both work. No "blocked from an action only available to the Blizzard UI". | AC13 |
| E3b | With that pet still out, pick the same pet slice again. | The pet is dismissed. | AC12 |
| E3c | Enter combat, open the ring, pick a pet slice. | Nothing happens (no summon) and no error message of any kind. | AC12, AC13 |
| E3d | Pick a pet slice, then in the same ring pick a non-pet slice (toy or spell). | The second slice does its own action only; no pet is summoned or dismissed by it. | AC8 |
| E5 | Choose a toy slice. | The toy is used (effect or cooldown shows). | AC12 |
| E6 | Choose a Blacksmithing (or other crafting) profession slice. | Its window opens. | AC12 |
| E7 | Choose Find Minerals (or other tracking spell). | Tracking toggles. | AC12 |
| E8 | After E1 to E7 in sequence from one ring with all kinds, check each slot fired its own entry. | No slice repeats a previous slice's action (snippet clears between kinds). | AC8 |
| E9 | Two pets of one species, one set as favourite: add that species; fire it. | The favourite is called. Now mark the other favourite in the Pet Journal (out of combat) and reopen the ring, fire it. | AC8 |
| E10 | Report on E9: does the ring follow the new favourite without `/reload`? | Expected: yes (rebuilds on the pet list event). If the ring was open at that moment it may close. | AC8 |
| E11 | A pet slice with a dead pet: let the pet die (or use one that is injured/dead), check the slice, then heal it. | Slice greys while no summonable pet of that species, and returns to normal after healing (it may need `PET_JOURNAL_LIST_UPDATE`). Report if it stays grey until `/reload`. | AC10 |

## F. Greying and labels (AC9, AC10)

| # | Do | Expected | AC |
|---|---|---|---|
| F1 | Look at ring labels and the editor slot names for each kind. | Right names and icons for mount, pet, toy, profession spells. | AC9 |
| F2 | While unmounted, open the ring indoors (or where mounts can't be used) with a mount slice. | Mount slice greyed; back to normal outside. | AC10 |
| F3 | Use a toy with a cooldown. | Toy slice greys while on cooldown, normal when ready. | AC10 |
| F4 | Release or lose an entry if safe (or check a toy you don't own via a shared ID). | Slice stays, greyed, not removed. | AC10 |
| F5 | Summon a pet with a summon cooldown. | Pet slice greys during the cooldown. | AC10 |
| F6 | Report whether toys show greyed when `C_ToyBox.IsToyUsable` is missing: `/dump C_ToyBox.IsToyUsable`. | Report the output (nil means the usable check is skipped, accepted). | AC10 |
| F7 | `/reload`, open the ring right away with all kinds in it. | Names may start as placeholders and fill in; no errors. | AC9 |
| F8 | Learn a new mount or pet (or buy a toy) with the ring/picker open if possible. | The open ring/picker updates without errors (new-entry events). Report which events seem to fire. | AC9 |

## G. Taint and combat (AC13)

| # | Do | Expected | AC |
|---|---|---|---|
| G1 | For each kind (mount, pet, toy, profession spell), fire its slice out of combat. | No "Interface action failed", no ADDON_ACTION_BLOCKED, no Lua error. | AC13 |
| G2 | Enter combat, open the ring, fire a mount slice, a pet slice, a toy slice, a spell slice. | Mounts and pets aren't summoned in combat (greyed, and picking one does nothing), but picking the mount being ridden dismounts; toy and spell behave by game rules. No "Interface action failed", ADDON_ACTION_BLOCKED or Lua error attributable to Couchcraft. | AC13 |
| G3 | In combat, change your favourite pet (not possible) or trigger a pet list event (summon/dismiss), then leave combat. | Ring state is correct afterwards; if a rebuild was pending it runs at combat end (an open ring may close). No errors. | AC8 |
| G4 | Log in or `/reload` out of combat with pet and mount slices in a ring; fire them. | They work (data arriving after load fills in). | AC8 |
| G5 | Open the Collections window (all tabs), then the Professions book, after all the above. | Both open and work normally; no "blocked from an action only available to the Blizzard UI". | AC13 |
| G6 | Open the Escape menu and Blizzard's gamepad action bar edit. | Both work, no block message. | AC13 |
| G7 | Check the Toy Box and Pet/Mount journal filters and favourites. | Unchanged from before the session. | AC13 |

## H. Upgrade and version (AC7, AC14)

| # | Do | Expected | AC |
|---|---|---|---|
| H1 | Install over a character with item/spell rings from v0.7.3. | All rings and slices load unchanged. | AC7 |
| H2 | `/cc`, `/cc version`. | v0.7.4. | AC14 |
| H3 | `/reload` and relog with the new kinds in rings. | Slices persist with the same kinds and IDs. | AC7 |

## Known limitation: ground-placed toys

Some toys (for example the Shen'dorei-style toy) show a green placement circle after use that the
controller cannot confirm. The same happens from Blizzard's own gamepad action bar and from a
`/use` macro, so it is a game limitation, not a Couchcraft bug; do not fail any step for it. An
ordinary placeable item (for example the Cozy Sleeping Bag) can be placed by pressing its slice
again, from the ring too.

## Items to report back

- A2, A3, A4: tab label readability, narrow-tab edge art, whether the "Add slice" title touches the Items tab.
- B5/B6: is the Toys tab empty before Collections has been opened once?
- C2, C4, C5: does the filter note appear for unchecked Collected, and does it clear on `TOYS_UPDATED`? Note height/wrap.
- D3, D6: Mount Journal link form (`mount:` vs `spell:`) and whether pets give `battlepet:` links.
- E1 to E2h: do both mounts summon and dismount with no errors? Does picking one in combat while unmounted do nothing? Does picking the mount being ridden in combat dismount? Is the icon right, and did you run E2f's open-ring part (mounting or dismounting another way while the ring stays open)? E3 to E3d: does the pet summon from the ring with no taint, dismiss on re-pick, do nothing in combat; E5 to E7: toy use, profession window and tracking.
- E10, E11: do favourite changes and dead-then-healed pets update the ring without `/reload`?
- F6: does `C_ToyBox.IsToyUsable` exist?
- F8: which collection events fire.
- G: any "Interface action failed" per kind, in and out of combat.

## Results

In-game run 2026-11-28 (partial):

| Items | Result |
|---|---|
| LB/RB tab navigation (A5 to A8, A10) | PASS |
| Picking entries from every tab and placing them on a slice (D1) | PASS |
| E5 toy use from the ring | PASS (Shen'dorei-style toy activated) |
| E1, E2 mount use | DEFERRED: no character that could ride yet (tested 2026-11-30, see below) |
| Old E3/E4 pet use via `/summonpet` macro text | FAIL (did nothing); fixed by T6, replaced by E3 to E3d |
| Ground-placed toy confirmation | Known limitation (see above), not a failure |
| E3 pet summons from the ring after T6 | PASS (no Interface action failed, no Lua error) |
| E3a no "blocked from an action" message afterwards | PASS |
| E3b re-pick dismisses the pet | PASS |
| E3c pet pick in combat does nothing, no error | PASS |
| Toy Box filter note (C) | PASS (seen) |
| Tab labels readable (A2) | PASS |
| Taint (G): no blocked-action or taint messages during play | PASS (none seen) |
| Greying (F) | PASS (looked right) |

User sign-off 2026-11-28: accepted as good. E1/E2 (mounts) were still open then; see the next section.
Not explicitly run: E3d and the remaining detail items; to be revisited if an issue shows up.

### Mounts (2026-11-30)

Found on v0.9.0 with Summon Warhorse (mount 2923, spell 1279399) and Black Skeletal Horse (mount 3038,
spell 1298496). Both are collected and usable.

| Check | Result |
|---|---|
| E1 as it was then: Warhorse from the ring, by spell ID | FAIL (not summoned; its name and tooltip were right) |
| Warhorse from the ring, with its name as the spell value | FAIL (not summoned) |
| Black Skeletal Horse from the ring, with its name as the spell value | Summoned; by spell ID wasn't tested |
| `/run C_MountJournal.SummonByID(2923)` from chat | Summoned the Warhorse |
| Warhorse from the ring, with a temporary `PostClick` hook that calls `SummonByID` | Mounted, and dismounted when picked again. The old spell cast still ran first. Whether there were errors wasn't reported. |
| E1 to E2c with the fix (branch `fix/ring-mount-summon`), plus G1, G2, G4, G5 and G6 with mounts | The user was sent E1 to E2c and G5, plus the E1c checks, and replied "all of those tests passed". There are no results for each step, and no note on what E2a (switching mounts) did. G1, G2, G4 and G6 weren't reported separately. |
| In combat while mounted, pick the mount from the ring | **Doesn't dismount** (the ring did nothing in combat). The user says a normal mount button does. Fixed with `Dismount()`; see the next rows. |
| In combat while mounted, with a temporary `PostClick` hook that calls `Dismount()` for the active mount | The user was sent steps for the same mount, a second pick on foot, the other mount, and abilities and Escape afterwards. The reply: "it worked with no errors". There are no results for each step. |
| Action bar icon for the mount being ridden | The user says it changes to a "glowy ball" and isn't greyed, in combat too. Their screenshot matched `Spell_Nature_WispSplode` by eye. Its texture ID wasn't printed. |
| Finished fix, reported 2026-12-01: mount and dismount | Worked, and the icon swapped correctly each time. Which mounts were used wasn't reported. |
| Finished fix, reported 2026-12-01: dismount in combat (E2d) | Worked. The second pick on foot and the wait after combat weren't reported. |
| Finished fix, reported 2026-12-01: glowing icon (E2f) | Looks right, and only the mount being ridden changes. In combat it was the right icon in color, and the other mounts were greyed. Which ring styles were checked, and mounting or dismounting another way while the ring stays open weren't reported. |
| Finished fix, reported 2026-12-01: after the combat dismount (E2h) | Jumping and abilities worked in combat. No errors or blocked-action messages. Abilities after combat, the gamepad action bar and a pet bar weren't reported. For Escape, see the next row. |
| Finished fix, reported 2026-12-01: after a combat dismount and still in combat, Escape > Options > AddOns > Sofabound | **FAIL, but it doesn't need a dismount (see the next rows).** Escape and Options opened, but selecting Sofabound showed an "action was blocked" chat message. Plan 023's B11 (this page in combat) has no recorded result. |
| Control, reported 2026-12-01, after `/reload`: sent as no ring or mount, then in combat Escape > Options > AddOns > Sofabound, with the four `ADDON_ACTION_*` and `MACRO_ACTION_*` blocked/forbidden events logged | **Same message** ("Interface action failed because of an AddOn"). No event was logged. The step it appeared after wasn't reported. |
| The same after `/reload`, but with a ring dismount in combat first | Same message, and no event was logged. The step wasn't reported. So `Dismount()` isn't needed for the message, and no blocked-action event was logged for it either. |
| Stack trace of the first message, reported 2026-12-01 (hook on `DisplayInterfaceActionBlockedMessage`; sent as no ring use) | **Source confirmed:** a button row's setup (`Blizzard_SettingControls.lua:969`, then `:376`) calls `SmartNavigation_SetButtonFrame`, and `SecureHelper.lua:77` refuses it and prints the message itself, with no event. There are no ring or mount calls in the trace. The trace doesn't name the row or the step. "Edit rings" is the only button row on our page, so it's the likely one. |
| Do the checkbox rows cause it too? Row log reported 2026-12-01 | **Yes, both kinds do.** Nothing was logged until the user "opened the addon options". Then both checkbox (`:523`, `:625`) and button (`:969`) rows were logged. Every other number was also a `SmartNavigation_*` call in this row setup, or a step leading to one. Removing "Edit rings" alone won't stop the message. No fix has been chosen. How well the page works with the controller in combat wasn't tested. |
| Finished fix, reported 2026-12-01: pick another mount in combat (E2e) | Nothing happened |
| Finished fix, reported 2026-12-01: switch mounts out of combat (E2a) | "works fine". What happened step by step wasn't reported. |
| Finished fix: E2g (macro, flyout center and editor icons) | Not reported |
