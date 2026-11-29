# Test plan 019: Sofabound rename and CurseForge release

Version under test: 0.8.0. Client: Forever (interface 16001).

## Install (before step 1)
1. Quit the game. In `/Applications/World of Warcraft/_forever_/Interface/AddOns/` delete the
   `Couchcraft/` folder AND any existing `Sofabound/` folder. Then copy the repo's `Sofabound/`
   folder in (only that folder). Check that `Sofabound/Sofabound.toc` exists and no `Couchcraft/`
   remains.
2. Start the game and log in.

## In game

| # | Step | Expected | AC |
|---|---|---|---|
| 1 | At the character select screen, open AddOns. | One entry "Sofabound" (version 0.8.0, category Controller), with the orange controller icon left of the name instead of a `?`. No "Couchcraft" entry. Enabled. | AC15, AC19 |
| 2 | Log in. Read the chat. | One line prefixed `Sofabound:` with the version. No Lua error popup. | AC15 |
| 3 | Type `/sofa help`. | Command list: help, ring, rings, settings, version, each shown as `/sofa <name>`; last line "/sofabound works too." | AC15 |
| 4 | Type `/sofabound help`. | Same output as step 3. | AC15 |
| 5 | Type `/cc` and `/couchcraft`. | Neither is a Sofabound command. `/couchcraft` does nothing; `/cc` opens Blizzard's Click Cast Bindings (Blizzard's own command). | AC15 |
| 6 | Type `/sofa version`. | Prints `Sofabound:` and 0.8.0. | AC15 |
| 7 | Type `/sofa settings`. | Options opens on the AddOns page "Sofabound" with the addon's checkboxes. Also reachable via Options, AddOns, Sofabound. | AC15 |
| 8 | `/reload`. | No Lua errors; step 2 line shows again. | AC15 |
| 9 | Type `/sofa rings`. | The ring editor opens. | AC16 |
| 10 | Create a ring (e.g. ID `Food`), add a slice, choose Place on action bar and put it on a slot. | The macro is named `SB Ring Food`. Open `/macro` to confirm. Old `CC Ring` macros, if any exist, are untouched and ordinary. | AC16 |
| 11 | Close the editor. Tap the placed button, aim with the right stick, tap again. | The ring opens on the first tap, and the second tap uses the aimed slice. | AC16 |
| 12 | Use LB / RB to cycle tabs in a window that supports it (Auction House, Communities). | Tabs cycle as in 0.7.6. | AC16 |
| 13 | At the Auction House, start a purchase, then press A on the Buy dialog (and B on another). | A buys, B cancels, as before. | AC16 |
| 14 | Throughout steps 9 to 13, watch for the red "Interface action failed" or an ADDON_ACTION_BLOCKED message. Press Escape with the editor closed. | None appear; Escape works normally. | AC16 |
| 15 | Check Sofabound's SavedVariables after logout: `WTF/Account/<account>/SavedVariables/`. | `Sofabound.lua` exists; any old `Couchcraft.lua` is left untouched. | AC15 |

## After merge (author)

| # | Step | Expected | AC |
|---|---|---|---|
| 16 | Add the `CF_API_KEY` secret to the GitHub repository (Settings, Secrets and variables, Actions). | Secret listed. Never commit it. | AC17 |
| 17 | On the author's explicit go-ahead only: `gh repo rename Sofabound`. | Repository is named Sofabound. | AC18 |
| 18 | `git remote set-url origin <new URL for Sofabound>` then `git remote -v` and `git fetch`. | Origin shows the new name; fetch succeeds. | AC18 |
| 19 | Push a test tag: `git tag v0.8.0-alpha1` then `git push origin v0.8.0-alpha1`. | The Release workflow runs, and only for the tag. | AC17 |
| 20 | Download the zip from the GitHub release the workflow made and list it. | Root is a single `Sofabound/` folder holding `Sofabound.toc` and the Lua files (LICENSE and CHANGELOG.md may be inside). No tests, docs, .claude, .github, CLAUDE.md or README.md. | AC17 |
| 21 | Check the CurseForge project's Files tab. | An alpha file for the tag, listed under World of Warcraft: Forever, with the changelog text. If the game version is wrong, add `with: args: -g 1.60.1` to the packager step. | AC17 |
| 22 | Delete the test tag if unwanted: `git push origin :refs/tags/v0.8.0-alpha1`, `git tag -d v0.8.0-alpha1`. Delete the alpha release on GitHub and CurseForge by hand. | Tag and release gone. | AC17 |

## Results

In-game run 1, 2026-11-29 (user report):

| Item | Result |
|---|---|
| Sofabound name everywhere: AddOns list, login line, Options → AddOns page (steps 1, 2, 7) | PASS ("i saw sofabound everywhere") |
| Addon icon in the AddOns list instead of `?` (step 1, AC19) | PASS ("the icon showed up under addons") |
| `/sofa` and `/sofabound` commands (steps 3, 4, 6) | PASS ("the /commands worked") |
| Ring editor UI (step 9) | PASS ("the ui worked") |
| Ring macro placed and used (steps 10, 11) | PASS ("the ring macro worked") |
| `/couchcraft` does nothing (step 5) | PASS ("/couchcraft did nothing as expected") |
| `/cc` (step 5) | PASS: opens Blizzard's Click Cast Bindings, not Sofabound. It also threw a Blizzard "C stack overflow" Lua warning in `Blizzard_PlayerSpells/Camelot/SpellBook/Blizzard_SpellBookFrame.lua:117` (`RemoveAllTabs`). Reproduced with Sofabound disabled, so it's a Forever client bug, not Sofabound's; no Sofabound frames in the stack. |
| Notes | No Sofabound issues reported. |

Not reported one by one: LB/RB tab cycling and AH buy
confirmation (steps 12, 13), the taint/error watch (step 14), SavedVariables file (step 15), and
the `SB Ring <ID>` macro name. The user reported things "looked good in game"; issues found in
later use go into a new spec.

After-merge steps 16–22 (AC17, AC18): not run yet.
