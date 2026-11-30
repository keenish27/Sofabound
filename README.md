# Sofabound

Sofabound makes World of Warcraft: Forever easier to play from the couch with a controller.

It targets World of Warcraft: Forever (interface 16001).

## New in 0.8.4

- **Ring fix.** Fixed a case where a ring could close right after you opened it, even with no
  windows on screen.
- **Right-stick scrolling in the Communities window** (0.8.3). In your guild and communities
  window, the right stick now scrolls guild chat, the member list and the other lists and text,
  and the D-pad keeps working afterwards.
- **One switch per window** (0.8.3). The settings page has a "Right-stick scrolling" switch with
  one switch under it for each window (Auction House, Communities).
- **Right-stick scrolling in the Auction House** (0.8.2). The right stick scrolls the Auction
  House lists, the same way it does in Blizzard's own windows like the quest log and mail. It
  scrolls the list your cursor is in, or the main list otherwise.
- **Auction House quantity picker** (0.8.1). When buying a commodity, press X to pick the amount
  with the D-pad, LB and RB, then press A to set it.
- **Scroll bar in the ring editor's Add slice picker** (0.8.1). Scroll with the right stick, the
  mouse wheel or the bar.

## What it does

- **Tab cycling with the bumpers.** Press LB and RB to switch tabs in the Auction House and
  Communities windows.
- **Auction House buy confirmation.** When the Auction House Buy dialog is open, press A to buy
  or B to cancel. You can turn this off in the settings.
- **Auction House quantity picker.** When buying a commodity, press X to open a picker, change
  the amount with the D-pad, LB and RB, and press A to set it. You can turn this off in the
  settings.
- **Right-stick scrolling.** In the Auction House and Communities windows, the right stick scrolls
  the list or text your cursor is in, or the main one otherwise. You can turn it off for all
  windows or for each window in the settings.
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

- Open the ring editor with `/sofa rings`. Use LB and RB to page between your rings. In the Add
  slice picker, scroll the list with the right stick.
- In the editor, choose "Place on action bar" to put a ring's macro on a slot. A ring's macro is
  named `SB Ring` followed by the ring's ID.
- Rings are per character. Settings are shared by your account.
- You can use rings in combat. The ring editor and ring changes work out of combat only.

## License

MIT, see LICENSE.
