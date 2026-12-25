# Sofabound

Sofabound makes World of Warcraft: Forever easier to play from the couch with a controller.

It targets World of Warcraft: Forever (interface 16001).

## New in 0.12.1

- **Macros in rings.** A ring can now hold your macros. Add one from the Add Slice picker's new
  Macros tab, the last one, or drag it from Blizzard's Macro window onto a slice. Macros that open a
  Sofabound ring can't be added.
- **Press A to use a slice.** Use Slices With now offers Flick or Press A. With Press A, push the
  right stick toward a slice and let go: it stays lit. Then press A to use it, or B to only close
  the ring. Macros work with either choice.
- **A second tap only closes.** Tapping a ring's button again no longer uses a slice. If you had Tap
  Only, you now have Press A. Flick or Tap is now Flick: let go of the stick to use a slice.
- **Button hints.** With Press A, an open ring or flyout shows A Use and B Close. To hide the line
  on flyouts, turn off "Flyout Button Hints".
- **Greyed macros.** If you delete or rename a macro, or edit it to open a ring, its slice stays,
  greyed with a question mark, and does nothing. It works again once you have a macro of that name
  that doesn't open a ring.

## New in 0.12.0

- **A list beside the flight map.** With a controller, the flight map now has a list of every
  flight you can take from here, grouped by zone, with prices. Go up and down it instead of
  steering between points, and the map shows each flight's route before you press A. LB goes to the
  map and RB goes back to the list. It's on by default: turn off "Flight List" in the settings if
  you don't want it.
- **Thank players for buffs.** Your character can use the `/thank` emote when another player gives
  you a buff that lasts 5 minutes or more. It's off by default: choose who to thank with "Thank
  Players for Buffs" on the settings window's new Social page.
- **What's New.** After an update, a window tells you once what changed. To see it again, type
  `/sofa new` or press Open What's New in the settings. If you don't want it to open by itself,
  turn off "Show What's New".
- **A General page in the settings.** It's the first page, with Minimap Button, which moved there
  from Rings, and the What's New settings. Your Minimap Button choice stays.

## New in 0.11.0

- **A Sofabound Settings window.** The settings now have their own window, made for the
  controller, with Rings, Windows and Auction House pages. Changes apply at once. Open it with
  `/sofa settings`, a right-click on the minimap button, the ring editor's new Settings button, or
  Open Settings under Options, AddOns, Sofabound. It works out of combat only, and closes when
  combat starts.
- **Two new choices.** Default Ring Style (Ring or Flyout) and Use Slices With replace two
  checkboxes. What you had chosen stays.
- **Defaults.** The window's Defaults button resets all settings, or only the page you're on. Your
  rings don't change.
- **B keeps what you've placed.** When you place a ring on your action bar, B now works as in
  Blizzard's own window: it goes back to the editor and everything you've placed stays. An action
  the ring replaced is left off your bar unless you put it on another slot first. Before, B undid
  all your changes.
- **Moving a ring that's already on your bar.** Press the ring's own slot first to pick it up, then
  press where you want it. Only then does the window show X Unbind and B Cancel. B puts what you're
  holding back on the ring's old slot, so a ring and the action it replaced swap places.
- **Simpler window.** The line of text under the icon is gone, and the window stays one size, like
  Blizzard's.
- **A and B on the buttons.** Confirmations now show the A and B icons on their buttons, like
  Blizzard's own pop-ups, instead of in a bar below. That's Change Name, Delete and Clear in the
  ring editor, and the Auction House Buy dialog.
- **Minimap button.** Click the Sofabound button on the minimap with the mouse to open the ring
  editor, and drag it to move it around the edge. `/sofa rings` still works. It's on by default:
  turn off "Minimap Button" in the settings if you don't want it.
- **In the addon menu too.** Sofabound is now listed in Blizzard's addon menu on the minimap. Choose
  it to open the ring editor, or right-click it with the mouse to open the settings.
- **LT and RT reach Sofabound's windows.** They now switch to the ring editor and the settings
  window too, as they do between Blizzard's own windows. Only the window with focus reacts to your
  buttons.
- **Place a ring with other windows open.** You can now put a ring on your action bar while other
  windows, like your bags, are open.

## What it does

- **Bumper Tab Switching.** Press LB and RB to switch tabs in the Auction House and Communities
  windows.
- **Buy Confirmation.** When the Auction House Buy dialog is open, press A to buy or B to cancel.
  The icons on its buttons show when they work.
- **X Button Shortcuts.** When buying or selling at the Auction House, hold X until the ring fills
  and let go to press Buy, Buyout or Create Auction. Tap X to move to the quantity box, if there
  is one.
- **Sell Slot Jump.** Come to the Auction House's Sell tab with an item on your cursor, and the
  cursor moves to the Sell slot. Press A to place the item and go to its price.
- **Search Shortcuts.** On the Auction House's Buy tab, press Select to jump to the search box and
  type, or Start to move the cursor to Filter, then A to open it.
- **Right Stick Scrolling.** In the Auction House and Communities windows, the right stick scrolls
  the list or text your cursor is in, or the main one otherwise.
- **Flight List.** When you open the flight map with a controller, a list beside it shows every
  flight point you can fly to from here, plus the one you're at, grouped by zone, with prices. It
  starts on where you are. As you go through it, the map shows the route. With a mouse, the flight
  map is unchanged.
- **Thank Players for Buffs.** When another player gives you a buff that lasts 5 minutes or more,
  your character thanks them with the `/thank` emote, whoever you have targeted. It's off until you
  choose Everyone, My Group (your party or raid) or Not in My Group on the settings window's Social
  page. Each player is thanked at most once every 5 minutes, and buffs you get in combat are
  skipped.
- **Controller Item Rings.** A ring has 8 slices. Each can hold an item, spell, mount, battle pet,
  toy, profession, emote, macro or on-use gear. Emotes play at your target, as `/dance` would. Open
  it as a radial menu shaped like Blizzard's Start-button menu, or as a flyout around the button you
  tapped. Default Ring Style picks one for every ring whose own Style is Default. If the ring's
  macro isn't on a controller action bar button, the flyout opens in the middle of the screen. Tap
  the ring's action bar button to open it, and aim with the right stick. Use Slices With sets how
  you use a slice. With Flick (the default), let go of the stick to use it. With Press A, let go and
  the slice stays lit, then press A to use it. While a Press A ring is open, it shows A Use and B
  Close, A does nothing when no slice is lit, and A never does its usual action. In both modes,
  tapping the ring's button again only closes it. With Flick, B normally closes the ring and also
  does its usual action. With Press A, B only closes it. Opening your bags, a window or the map
  doesn't close a ring or flyout, but opening the ring editor does. Out of combat, letting go of LB,
  RB, LT, RT, a stick click or a menu button also closes it. A trigger you were already holding when
  the ring opened doesn't count. In combat, B and a second tap still close it. LB and RB don't page
  between rings while one is open. Rings and flyouts also open when you're near a dead enemy you can
  loot, and close when you die.
- **Ring editor.** Keep up to 8 rings and build them with the controller or the mouse. It looks
  like Blizzard's Macro window, with your rings as cards on the left and the selected ring's slots
  on the right. You can also drag items, spells, collections and macros straight onto a slice. To put a ring's macro on an
  action bar, press Y on the ring (Enable Gamepad UI (Beta) on) and press the slot's button on your
  real bar while holding a trigger, as Blizzard's spellbook does. Mouse players drag the ring card
  onto a bar. Rings only hold items with a use, and items already on your rings stay. On-use gear,
  worn or in your bags, is on the Add Slice picker's Gear tab, not on Items. Picking a worn item's
  slice uses it, and picking one you aren't wearing puts it on. When the editor can't do something,
  it says so in red at the top of the screen. What it did shows in chat.
  Its Settings button opens the settings window.
- **Settings window.** Every setting is on its General, Rings, Windows, Auction House or Social
  page, and you can turn each feature above on or off there. It opens on General, which has Minimap
  Button and What's New. Changes apply at once, and Defaults puts settings back without changing
  your rings.
- **What's New.** The first time you log in after an update with something new, a window tells you
  what changed. It opens once for your whole account, and waits until you're out of combat. Turn
  off Show What's New on the settings window's General page to stop it. You can still open it there
  with Open What's New, or with `/sofa new`, out of combat.
- **Minimap button.** Left-click it with the mouse to open or close the ring editor, right-click it
  to open or close the settings window, or drag it around the minimap's edge. The controller's
  cursor can't reach the minimap, so use `/sofa settings` instead, and `/sofa rings` or Edit Rings
  in the settings for the editor. You can turn the button off with Minimap Button. Sofabound's entry
  in Blizzard's addon menu, also on the minimap, takes the same clicks and stays when the button is
  off. With that menu open, A on the entry opens or closes the ring editor, and the editor's
  Settings button leads to the settings.

## Install

- **CurseForge app:** search for Sofabound and install it.
- **Manually:** copy the `Sofabound` folder into
  `World of Warcraft/_forever_/Interface/AddOns/`, so that
  `Interface/AddOns/Sofabound/Sofabound.toc` exists, then restart the game or reload the UI.

Project page: https://www.curseforge.com/wow/addons/sofabound

## Commands

Type `/sofa` followed by a command. `/sofabound` works too.

- `/sofa help` - Show this list
- `/sofa new` - Open the What's New window
- `/sofa ring` - Manage your controller item rings (see `/sofa ring help`)
- `/sofa rings` - Open the ring editor
- `/sofa settings` - Open the Sofabound settings window
- `/sofa version` - Show the addon version

Options, AddOns, Sofabound has an Open Settings button for the same window.

## Controller tips

- Open the ring editor with `/sofa rings`. In the editor, use LB and RB to page between your
  rings. In the Add Slice picker, scroll the list with the right stick.
- In the settings window, press Up or Down to pick a page and Right or A to enter it. LB and RB
  change page too. On a choice row, press Left or Right to change it, or A to choose from a list.
  B goes back to the page list, then closes the window, or returns to the ring editor if you
  opened it from there.
- In the What's New window, press Up or Down to scroll if there's more to read, and A or B to close
  it. If it opened by itself, A and B start working once you've left them alone for a second, so you
  don't close it by accident. If you opened it from the settings, they take you back there. To see it again, type
  `/sofa new` or press Open What's New on the settings window's General page.
- In the Flight List, press Up or Down to choose a flight (hold to keep moving), then A to fly
  there. LB goes to the map, where the D-pad moves between points as usual, and RB goes back to the
  list. B closes the map. The list is hidden in combat and comes back afterwards if the map is
  still open.
- With several windows open, LT and RT switch between them, including the ring editor and the
  settings window. Press View to give your buttons back to your character while the windows stay
  open, and View again to return to them.
- To open every ring as a flyout unless you choose otherwise, set "Default Ring Style" to Flyout
  on the settings window's Rings page.
- While a ring or flyout is open, the left stick still moves your character. Pressing a button on
  your main controller action bars closes the ring and normally still does its usual action. With
  Press A, A and B don't: A uses the lit slice and B only closes. In combat, LT and RT on their own
  don't close rings.
- If the right stick is already pushed when a ring opens: with Flick, let go and push again. With
  Press A, the slice you're pointing at is lit while you hold the stick, and A uses it. If you let
  go first, nothing is lit until you push again.
- With Press A, a ring whose button is on A still opens with A. Close it with B, since A uses a
  slice while it's open.
- "Flyout Button Hints" is under Use Slices With on the settings window's Rings page. It only
  affects flyouts, as the Ring style always shows the A Use and B Close line with Press A. It's
  greyed while Use Slices With is Flick or Controller Item Rings is off.
- In the ring editor with Enable Gamepad UI (Beta) on (Options, Gamepad), Blizzard's yellow arrow
  points at the control you're on. With it off, the editor shows no controller focus art.
- In the Add Slice picker, the tabs are the icons down its side. Press LB and RB to switch tabs,
  or click one. Rows already in the ring say "In Ring".
- The Macros tab lists your general and character macros. A macro opens a ring if its text contains
  `SofaboundRing`, so those aren't listed, and dropping one on the editor is refused. If a list has
  two macros with the same name, only the first that doesn't open a ring is listed. If both lists
  have the name, the slices say General or Character.
- A macro on a ring is used like any other slice, by flick or with A. A greyed macro with a
  question mark is one Sofabound can't find any more, or one that now opens a ring.
- Going back to Sofabound 0.9.3 or older removes the emote slices from your rings.
- Going back to Sofabound 0.12.0 or older removes the macro slices from your rings.
- To dismount, pick the mount you're riding in a ring, even in combat. It shows the same glowing
  icon as on your action bar.
- On the editor's "Style" row, press Left or Right to change the ring's style, or A to choose it
  from a list. B closes the list without changing the style.
- In the editor, press Y on a ring to place its macro. Hold a trigger and press a button on your
  action bar. If the slot already has an action, you hold it: place it on another slot, or let go of
  the trigger and press B to go back and leave it off your bar. Everything you've placed stays.
  The editor hides while you place, and comes back when
  you're done. Placing needs Enable Gamepad UI (Beta) on. A ring's macro is named `SB Ring` followed by the
  ring's ID.
- Other windows, like your bags, can stay open while you place a ring. If a pop-up or loot window is
  open, finish with it first.
- To move a ring that's already on your action bar, press Y on it in the editor, then press its slot
  to pick it up, then the new slot. While you're moving it, let go of the trigger and press X to
  unbind what you're holding, or B to put that on the ring's old slot.
- At the Auction House, the prompt below the window shows what X does. Tap X for the quantity box,
  then press A on it to type the amount. Hold X until the ring fills and let go to buy, buy out or
  post: nothing is pressed before the ring is full. Blizzard's own confirmations still show, but
  posting has none, so the hold is the check.
- Rings are per character. Settings are shared by your account.
- You can use rings in combat. The ring editor, the settings window and ring changes work out of
  combat only.

## Troubleshooting

**Controller action bar buttons stop working (rare).** To close rings when you press another
button, Sofabound watches the 32 buttons on Blizzard's four controller action bars. In rare cases,
this could stop those buttons from working, including Jump, Interact and Back, until you
`/reload`. This can happen in combat or with no ring open, and you might not see an error. An
action could also keep going, or a button could look stuck. It's very unlikely with Blizzard's UI
alone. It's more likely with addons that change these bars or click their buttons from code.

1. Get somewhere safe. Use the keyboard or mouse if they work, but clicking these buttons with the
   mouse may not work either.
2. Type `/reload` when it's safe.
3. If it happens again, turn off "Controller Item Rings" in the settings **and then `/reload`**.
   Turning it off without a `/reload` isn't enough. You can also disable Sofabound and `/reload`.
4. If it still happens, check your other addons.

**"Interface action failed because of an AddOn" in combat.** You may see this message when you open
Sofabound's settings page in combat. It comes from Blizzard's code that sets up controller
navigation for the page, and it can appear even if you haven't used a ring. Moving around the page
with the controller might not work properly in combat, so change your settings after the fight.

**Removing Sofabound.** Sofabound turns on the game's GamePadStickAxisButtons setting while a ring
or flyout is open, with Flick and with Press A, and puts your own value back when it closes. If the
game closed with a ring open, Sofabound puts it back at your next login. If you've removed Sofabound
since then and Blizzard's gamepad spell flyout closes when you push the right stick, type
`/run C_CVar.SetCVar("GamePadStickAxisButtons", "0")`.

## License

MIT, see LICENSE.
