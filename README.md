# Sofabound

Sofabound makes World of Warcraft: Forever easier to play from the couch with a controller.

It targets World of Warcraft: Forever (interface 16001).

## What it does

- **Tab cycling with the bumpers.** Press LB and RB to switch tabs in the Auction House and
  Communities windows.
- **Auction House buy confirmation.** When the Auction House Buy dialog is open, press A to buy
  or B to cancel. You can turn this off in the settings.
- **Controller item rings.** A ring is a radial menu, shaped like Blizzard's Start-button menu,
  with 8 slices. Each slice can hold an item, spell, mount, battle pet, toy or profession. Tap a
  ring's action bar button to open it, aim with the right stick, then tap the button again to use
  that slice. B closes the ring, and LB and RB show your other rings while it's open.
- **Ring editor.** Keep up to 8 rings and build them with the controller or the mouse. You can
  also drag items, spells and collections straight onto a slice, and place a ring's macro on an
  action bar from the editor.

## Install

- **CurseForge app:** search for Sofabound and install it.
- **Manually:** copy the `Sofabound` folder into
  `World of Warcraft/_forever_/Interface/AddOns/`, so that
  `Interface/AddOns/Sofabound/Sofabound.toc` exists, then restart the game or reload the UI.

Project page: https://www.curseforge.com/wow/addons/sofabound

## Commands

Type `/sofa` followed by a command. `/sofabound` works too.

- `/sofa help` - Show this list
- `/sofa ring` - Manage your controller item rings (see `/sofa ring help`)
- `/sofa rings` - Open the ring editor
- `/sofa settings` - Open the Sofabound settings page
- `/sofa version` - Show the addon version

The settings are also under Options, AddOns, Sofabound.

## Controller tips

- Open the ring editor with `/sofa rings`. Use LB and RB to page between your rings.
- In the editor, choose "Place on action bar" to put a ring's macro on a slot. A ring's macro is
  named `SB Ring` followed by the ring's ID.
- Rings are per character. Settings are shared by your account.
- You can use rings in combat. The ring editor and ring changes work out of combat only.

## License

MIT, see LICENSE.
