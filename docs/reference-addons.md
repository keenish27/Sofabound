# Reference add-ons

Other add-ons we read to learn what works in the WoW: Forever client.

## Rules

- **Ideas only.** Never copy code or art into this repo, whatever the license.
- **A clue, not proof.** Another add-on doing something doesn't confirm it. Follow "Unproven client behavior" in
  `CLAUDE.md` before relying on it.

## Before relying on one

1. Check its latest version on its public page. The local copy's version is in its `.toc` file.
2. If the local copy is older, download the new one from GitHub if there's a public repo. Otherwise give the user the
   CurseForge link and ask for the new version. If they'd rather not update, carry on with the old copy.
   Never change the add-ons installed in the game.
3. Read the local copy, not the website: it can be searched all at once. `CLAUDE.local.md` says where the copies are.
4. Check the license again in the new copy, and update the table if it changed.
5. In the spec, write down the add-on's version and the date it was read.

## The list

Licenses checked 2026-12-26.

| Add-on | Look here for | License | Latest version |
|---|---|---|---|
| ControllerForever (Diail) | cooldowns in combat, forms, button hints, wheels, auction house, flight timer | All rights reserved; reading the code is allowed | [CurseForge](https://www.curseforge.com/wow/addons/controllerforever/files/all) |
| ControllerCompanion (fitzsimmons6) | wheels, button hints, mounting from a form, auction house, bags | MIT | [CurseForge](https://www.curseforge.com/wow/addons/controllercompanion/files/all) |
| ControllerPlus (Yerk88) | rings, back paddles, party targeting | MIT | No public page found: can't be checked |
| BagSmith (Shweepy) | window focus with LT/RT, minimap button and addon menu | All rights reserved | [GitHub](https://github.com/Shweep8/bagsmith/releases) |
| Baganator (plusmouse) | window focus, how a bag add-on affects Blizzard's windows | All rights reserved | [CurseForge](https://www.curseforge.com/wow/addons/baganator/files/all) |

ControllerForever's wheel code and art are based on
[ConsolePort](https://github.com/seblindfors/ConsolePort), which has its own license (Artistic License 2.0).

## Adding another

Read its license file, the `X-License` line in its `.toc`, and its public page. Then add a row above with what it's
useful for. If no license is stated, write "None stated" and treat it as all rights reserved.
