# Changelog

## 0.12.3 — 2026-12-29
- New: rings in the Ring style now play the sounds of Blizzard's radial menu when they open, close and light up a slice. Flyouts stay silent. The highlight on a greyed slice is now grey too.
- Tapping an empty ring when the editor can't open, such as in combat, now shows red error text that says to add slices with `/sofa rings`.
- The ring editor and Settings window footers now hide Y and LB/RB prompts that can't do anything, and Select, Back, Close and Cancel there use Blizzard's own words. Some messages and the `/sofa help` lists are worded more clearly.
- New: Thank-You Delay, on the Social page of the settings, sets how long your character waits before thanking a player for a buff: No Delay, 1 Second, 2 Seconds, 3 Seconds or Random (1 to 3 seconds). It's 2 Seconds by default, also if you already had thanking turned on. If combat starts during the wait, the thank-you is skipped.
- New: the What's New window has a Don't Show After Updates checkbox. Press X or click it to stop the window opening by itself after an update. It's the same choice as "Show What's New" on the General page of the settings. Close is now at the bottom right.
- New: with a controller, press LB and RB in Blizzard's Options window to switch between the game's options and AddOns. It's on by default; turn it off with Options, under Bumper Tab Switching on the Windows page of the settings.

## 0.12.2 — 2026-12-26
- Fixed: spells on rings and flyouts now show their cooldown in combat, and are greyed until it ends, like out of combat.
- Fixed: a mount on an open ring or flyout now lights up when combat ends, and is greyed when combat starts. Before, it stayed greyed until you opened the ring again.
- Fixed: using the slice of Stealth, Prowl, a druid form, Ghost Wolf or Shadowform again should now turn it off, in and out of combat. These slices cast your highest rank.
- Fixed: for druids and shamans in a form, picking a mount out of combat should now leave the form and mount in one go. If you can't mount there, you still leave the form.
- I couldn't test the Stealth, form and mount-from-a-form fixes myself. If one doesn't work for you, please leave a comment on the CurseForge page with your class and what happened.
- Slices already on your rings are updated without adding them again.

## 0.12.1 — 2026-12-25
- New: rings can hold your own macros. Add one from the new Macros tab in the Add Slice picker, or drag it from Blizzard's Macro window. Macros that open a Sofabound ring can't be added.
- New: Use Slices With, on the Rings page of Sofabound Settings, now offers Flick or Press A. With Press A, push the right stick toward a slice and let go: it stays lit. Press A to use it, macros included, in and out of combat. A does nothing when no slice is lit, and B only closes the ring, without doing its usual action.
- Tapping a ring's button again now only closes it. If you had Tap Only, you now have Press A. Flick or Tap is now Flick: let go of the stick to use a slice.
- With Press A, an open ring or flyout shows A Use and B Close. Turn off "Flyout Button Hints" to hide the line on flyouts.

## 0.12.0 — 2026-12-23
- New: with a controller, a Flight List opens beside the flight master's map, listing the places you can fly to by zone, with their prices. It starts on where you are; go up and down with the D-pad, watch the route on the map, and press A to fly. LB goes to the map and RB back to the list.
- The list needs Enable Gamepad UI (Beta) on; with it off, and for mouse players, the flight map is as before. It hides in combat. It's on by default; turn off "Flight List" on the Windows page of Sofabound Settings if you don't want it.
- New: your character can thank players who give you a long buff, with the `/thank` emote. It's off by default; turn it on with "Thank Players for Buffs" on the new Social page of Sofabound Settings. Choose Everyone, My Group (your party or raid) or Not in My Group.
- It counts buffs that last 5 minutes or more, and thanks each player at most once every 5 minutes. Buffs you get in combat are never thanked.
- New: a What's New window tells you what changed. It opens by itself once after an update, for your whole account, and waits until you're out of combat. Turn off "Show What's New" on the new General page of Sofabound Settings if you don't want it to.
- To see What's New again, type `/sofa new` or press Open What's New on the General page. Both work out of combat, also with Show What's New off.
- Sofabound Settings has a new General page, and opens on it. Minimap Button moved there from the Rings page and keeps your choice.

## 0.11.0 — 2026-12-22
- New: a Sofabound Settings window, made for the controller and the mouse, with Rings, Windows and Auction House pages. Changes apply at once. Open it with `/sofa settings`, a right-click on the minimap button, the ring editor's new Settings button, or Open Settings under Options, AddOns, Sofabound, which no longer lists the settings itself. It works out of combat only, and closes when combat starts.
- Settings have shorter, clearer names, and two checkboxes are now choices: Default Ring Style (Ring or Flyout) and Use Slices With (Flick or Tap, or Tap Only). What you had chosen stays.
- The window's Defaults button resets all settings, or only the ones on the page you're on. Your rings, each ring's own Style and the minimap button's position don't change.
- When you place a ring on your action bar, B now works as in Blizzard's own window: it goes back to the editor and everything you've placed stays. An action the ring replaced is left off your bar unless you put it on another slot first, and Escape, combat or a loading screen leave things the same way. Before, B undid all your changes.
- If you press the ring's own slot first to pick it up and move it, the window shows X Unbind and B Cancel. B puts what you're holding back on the ring's old slot, so a ring and the action it replaced swap places. X is no longer offered while placing a ring.
- The line of text under the ring's icon is gone from the placing window, like Blizzard's.
- Confirmations now show the A and B icons on their buttons, like Blizzard's own pop-ups, instead of in a bar below: Change Name, Delete and Clear in the ring editor, and the Auction House Buy dialog. In the Buy dialog, a button that can't be used has no icon.
- New: a Sofabound button on the minimap opens the ring editor with a left-click, and closes it with another. Drag it to move it around the minimap's edge. It's for the mouse; `/sofa rings` still works. It's on by default; turn off "Minimap Button" in the settings if you don't want it.
- New: Sofabound is in Blizzard's addon menu on the minimap. Choose it to open or close the ring editor, or right-click it with the mouse for the settings. It stays there with Minimap Button off.
- LT and RT now switch to the ring editor and the settings window too, as they do between Blizzard's own windows. Only the window with focus reacts to your buttons.
- You can now place a ring on your action bar while other windows, like your bags, are open.

## 0.10.0 — 2026-12-15
- The ring editor has a new look, like Blizzard's Macro window: your rings are cards on the left with New Ring below them, and the selected ring's icon, name and slots are on the right. The Add slice picker now opens beside the editor instead of covering the slots, and Change Name, Delete and Clear ask in a dialog in the middle of the screen, like Blizzard's own.
- Press Y on a ring to place its macro on your real gamepad action bar, like Blizzard's spellbook: hold a trigger and press the button you want. It needs Enable Gamepad UI (Beta) on. If that slot already has an action, you hold it, so you can put it on another slot. To unbind it instead, let go of the trigger and press X, or press B to undo all your changes. The editor hides while you place and comes back when you're done. With a mouse, drag the ring card onto any action bar.
- The Add slice picker's categories are now icon tabs down the popup's edge: LB and RB step through them. Rows look like Mount Journal rows, and one already in the ring is greyed and says "In Ring".
- At the Auction House with a controller, tap X to move the cursor to the quantity box when buying a commodity or selling. Hold X until the ring around its icon fills, then let go to press Blizzard's Buy, Buyout or Create Auction button. A prompt below the window shows what X does, and greys the hold when the button can't be used. Blizzard's own confirmations still show. It's on by default; turn off "Auction House X shortcuts" in the settings if you don't want it.
- Coming to the Sell tab with an item on your cursor now moves the cursor to the Sell slot instead of placing the item: press A to place it, and the cursor moves to its price. The setting "Place cursor item on Sell" is now "Auction House Sell slot jump", and keeps your choice.
- The Auction House quantity picker is gone, with its X prompt and setting. Type the amount in Blizzard's quantity box, or use its Max button.
- Fixed: using the Auction House and then the mailbox could bring up Blizzard's popup asking to disable Sofabound. Sofabound no longer writes into the Auction House's boxes or places items there.

## 0.9.4 — 2026-12-09
- Rings and flyouts now open when you stand near a dead enemy you can loot. Before, they wouldn't open, and an open one closed, while a dead enemy was still your target: you had to loot everything or walk away first. They still close when you die.
- You can now put emotes on a ring: the ring editor's Add slice picker has a new Emotes tab, after Toys, with the emotes from Blizzard's chat menus. Pick the slice by tapping again or flicking, in and out of combat, and the emote plays at your target, like `/dance`. The ring editor is wider while the Add slice picker is open, so all its tabs fit. If you go back to 0.9.3 or older, your rings lose their emote slices.
- The ring editor's Add slice picker has a new Gear tab, second after Items. It lists all your gear that has a "Use:" effect, worn or in your bags, so worn trinkets can go on a ring. Picking a worn item's slice uses it, and picking one you aren't wearing puts it on. The Items tab no longer lists gear.
- The ring editor now shows what it can't do in red at the top of the screen, like Blizzard's own errors, instead of in chat: a full ring, an item a ring can't hold, Place on action bar in combat, and the Edit rings button in the settings. What it did still shows in chat, and `/sofa` command output is unchanged.
- Rings no longer accept items with no use, including keys, whether you drag them onto the ring editor or add them with `/sofa ring add`, like the Add slice picker. Items already on your rings stay.

## 0.9.3 — 2026-12-07
- You can now use a ring or flyout entry by flicking the right stick: push it toward the entry and let go, in and out of combat. Quick flicks work too. Tapping the ring's button again still works. While you hold the stick, the highlight shows the entry that letting go will use, and B closes the ring without using anything. If you roll the stick round the edge, the highlight follows it through sides and corners, and letting go uses the entry it shows. It's on by default; turn off "Use ring entries by flicking the right stick" in the settings if you don't want it.
- To read the stick, Sofabound turns on the game's GamePadStickAxisButtons setting only while a ring or flyout is open, and puts your own value back when it closes. So Blizzard's gamepad spell flyout and the camera work as usual the rest of the time. If the stick is already pushed when a ring opens, let go and push again.
- On the Auction House Sell tab, X now opens the same quantity picker to set how many to post. Change the amount with the D-pad, LB and RB, press A to set it, then post with Blizzard's Post button.
- The Auction House quantity picker now looks like Blizzard's own quantity popup when you split a stack, when buying and selling: it glows while it's open, and Blizzard's yellow arrow is hidden until it closes. The arrow then comes back on the button you were on. D-pad up and down do nothing while the picker is open.
- On the Auction House Buy tab with a controller, Select now jumps to the search box so you can type straight away, and Start moves the cursor to Filter: press A to open it. Small Select and Start icons beside the search box and Filter show when they work. It's on by default; turn off "Search and Filter shortcuts" in the settings if you don't want them.
- On the Auction House Sell tab with a controller, an item you picked up in your bags is now put in the Sell slot when you come back with RT, or when you switch to Sell with LB or RB, and the cursor moves to the price. An item that can't be auctioned stays on your cursor, and the game says why. It's on by default; turn off "Place cursor item on Sell" in the settings if you don't want it.

## 0.9.2 — 2026-12-02
- A ring or flyout now stays open when you open your bags, a window or the map, like Blizzard's own gamepad flyout. It closes when you open the ring editor.
- More controller buttons now close an open ring or flyout when you let go of them: LB, RB, LT, RT, the stick clicks and the menu buttons. Holding a trigger to reach a trigger bar doesn't count. This works out of combat only; in combat, B and a second tap still close it.
- LB and RB no longer page between rings, so they close an open ring instead. They still page between rings in the ring editor. This replaces the 0.9.0 note about paging while a flyout is open.

## 0.9.1 — 2026-12-01
- In the ring editor, the control you've focused with the controller now gets Blizzard's large yellow arrow, like in Blizzard's Options, instead of a blue highlight. Ring rows, "Add ring" and the rows in the Add slice tabs also get a faint gray band, the 8 slots keep their gold glow, and the red buttons show their normal mouse-over look. Your selected ring keeps its gold border, so you can tell it from the focused ring.
- Mousing over a slot now shows its gold glow, and mousing over a row shows the same gray band. With Gamepad UI off, the editor shows no controller arrow, including on the Style row, and the Style list looks like Blizzard's own list: no outline, and a clearer gray band on the row you point at.
- With Gamepad UI on, the open Style list's gold outline is now drawn solid, like Blizzard's own lists, so it no longer looks like a double border. It still uses the focus color you set in Blizzard's Gamepad options, but not the focus opacity.

## 0.9.0 — 2026-12-01
- Rings can now open as a **Flyout**: a small circle of icons around the action bar button you tapped, instead of the big ring in the middle of the screen. Tap the macro to open it, push the camera stick toward an icon to aim, and tap again to use it. Tap with the stick centered, or press B, to close it without using anything. While you aim, you see that entry's normal game tooltip. If the macro isn't on a controller action bar button, the flyout opens in the middle of the screen.
- Choose the style in Options → AddOns → Sofabound with the new "Open rings as flyouts by default" checkbox. In the ring editor, the new "Style" row lets one ring use Default, Ring or Flyout instead. Change it with D-pad Left and Right or the on-screen arrows, or press A or click the box to choose from a list. The list looks like the ones in Blizzard's settings.
- Your rings stay as they are until you choose Flyout. LB and RB don't page while a flyout is open, and paging between rings skips rings set to Flyout.
- Rings and flyouts now close when you press a button on your main controller action bars, such as to jump or use an ability, in and out of combat. The button normally still does its usual action on the first press, including skills on B, which used to need a second press. B on its own normally still closes a ring, and now also does its usual action, such as clearing your target. LT and RT on their own don't close rings.
- You can now walk with the left stick while a ring or flyout is open. The camera stays still while you aim with the right stick.
- Fixed some mounts not being summoned from a ring. Pick the mount you're riding to dismount, even in combat. In an open ring or flyout, it now shows the same glowing icon as on your action bar and isn't grayed out, even in combat.
- Known issue: opening Sofabound's settings page in combat can show "Interface action failed because of an AddOn", even if you haven't used a ring. Change your settings after the fight. See Troubleshooting in the README.
- Known issue: in rare cases, your controller action bar buttons could stop working until you `/reload`, even in combat or with no ring open. See Troubleshooting in the README or on the CurseForge page.

## 0.8.4 — 2026-11-29
- Fixed a case where a ring could close right after you opened it, even with no windows on screen. Opening a game window still closes the ring.

## 0.8.3 — 2026-11-29
- In the Communities window (your guild and communities), the right stick now scrolls the lists and text on a controller, the same way it does at the Auction House.
- Options → AddOns → Sofabound now has a "Right-stick scrolling" switch, with one switch per window (Auction House, Communities), so you can turn it off for one window and keep it on for the other.

## 0.8.2 — 2026-11-29
- At the Auction House, the right stick now scrolls the lists on a controller, the same way it does in Blizzard's own windows like the quest log and mail. It scrolls the list your cursor is in, or the main list otherwise, and the D-pad keeps working afterwards.
- You can turn this off in Options → AddOns → Sofabound.

## 0.8.1 — 2026-11-29
- The Add slice picker in the ring editor now has a scroll bar. Scroll the list with the right stick on a controller, or with the mouse wheel or by dragging the bar.
- At the Auction House, buying a commodity now offers a quantity picker. Press X to open it, change the amount with the D-pad, LB and RB, and press A to set it.
- You can turn the quantity picker off in Options → AddOns → Sofabound.

## 0.8.0 — 2026-11-29
- **Couchcraft is now Sofabound.** The commands are now `/sofabound` and `/sofa`. `/couchcraft` is gone, and `/cc` goes back to opening Blizzard's Click Cast Bindings.
- If you used Couchcraft:
  - Delete the old `Couchcraft` folder from `Interface/AddOns`.
  - Your rings and settings start fresh. The old ones aren't carried over.
  - Delete your old `CC Ring` macros by hand. Ring macros are now called `SB Ring <ID>`.
- Sofabound is now on CurseForge, under the MIT license.

## 0.7.6 — 2026-11-28
- You can now use the mouse in the ring editor. Drag an item, spell, mount, battle pet or toy from your bags, spellbook or collections onto a slice to add it, or onto a ring's tab to put it in that ring.
- Drag a slice onto another to swap them or onto an empty slice to move it. Drag a slice off the window to remove it. Drag a ring's tab onto an action bar to place the ring's macro there.
- The Add slice picker and the Place on action bar slot picker now have a Back button for mouse players, bottom left under the picker. The window grows a little while either picker is open.
- Playing with a controller works the same as before.

## 0.7.5 — 2026-11-28
- "Place on action bar" in the ring editor (Y on a controller) now opens a slot picker that looks like Blizzard's gamepad action bar. Pick a page and a button with the D-pad, press A, and the ring's macro goes straight onto that slot. The macro no longer sticks to your mouse cursor, and `/cc ring macro` still works as before.
- The picker shows what each slot holds and marks where the ring already sits. Replacing another action asks first, and X removes a ring from a slot. Slots Blizzard locks, like Interact, Inspect, Back and Jump, are shown but can't be changed.
## 0.7.4 — 2026-11-28
- Rings can now hold mounts, battle pets, toys and professions. The ring editor's picker has new tabs for each, which you page through with LB and RB. You can also add them with `/cc ring add`.
- Toys only show in the picker if your Toy Box filters allow them. The picker now tells you when a filter outside the addon is hiding some.

## 0.7.3 — 2026-11-28
- Spells now show their rank, like "Fireball (Rank 3)", in the ring editor's spell list, in the editor's slot names and on the ring itself. Ranks of the same spell are listed together in order, so you can pick the one you want.
- The ring now looks like Blizzard's own Start-button radial menu: icons sit in the same spot on each segment, and every filled slice has its name beside it. The name in the center is gone.

## 0.7.2 — 2026-11-28
- The ring editor now looks like a standard Blizzard window, with the same metal border, title bar, portrait and close button as the Friends or Character window.
- Its tabs, slots, buttons and text box use Blizzard art, and the item you have focused with the controller is marked with a Blizzard-style highlight. Everything works the same as before.

## 0.7.1 — 2026-11-27
- When you have 8 rings, the ring editor no longer shows an "Add ring" tab that can't do anything. The tab list ends at your last ring.
- Delete a ring while you're at 8 and "Add ring" comes back.

## 0.7.0 — 2026-11-27
- New ring editor window: type `/cc rings` or `/cc ring` to open it. You can keep up to 8 rings and page between them with LB and RB.
- "Place on action bar" in the editor puts the ring's macro on your cursor, ready to drop on an action bar slot.
- New characters now start with no ring. Rings you already have are kept.

## 0.6.2 — 2026-11-27
- The ring now always has 8 slots that line up with the 8 segments of the ring art. Slot 1 is straight up and slot 3 is to the right, however many entries your ring holds, and adding an entry no longer moves the others.
- Slots your ring doesn't use look dimmed, like Blizzard's own disabled segments. Pointing at one shows no highlight or name, and letting go there closes the ring without using anything.

## 0.6.1 — 2026-11-27
- The "CC Ring 1" macro now shows the icon of the first item or spell in your ring instead of a question mark, and updates when you use `/cc ring add`, `/cc ring remove` or `/cc ring clear`. An icon you pick yourself is left alone; set it back to the question mark to get the automatic icon again.
- `/cc ring macro` now makes a character macro, so each character's macro shows its own ring. If you made the macro in 0.6.0, an older account macro with the same name keeps working and you can delete it in `/macro`.
- Long item and spell names in the center of the ring now wrap onto two lines and are cut off with "..." instead of spilling over the slices.

## 0.6.0 — 2026-11-27
- New controller item ring. Put the "CC Ring 1" macro on an action bar slot (`/cc ring macro` creates it), tap it to open the ring, aim with the right stick, tap again to use the item, or press B to close. It works in combat.
- Fill the ring with `/cc ring add`, `/cc ring remove`, `/cc ring list` and `/cc ring clear`.
- `/cc` now works as a short form of `/couchcraft`. A new checkbox on the "Couchcraft" settings page turns rings off.

## 0.5.1 — 2026-11-26
- The Auction House Buy confirmation now shows its A/B prompts in a footer below the dialog, styled like the footers on the bags and Merchant windows, instead of loose icons beside the buttons.
- Prompts for buttons that can't be used yet (for example while the price loads, or with too little gold) are greyed out.

## 0.5.0 — 2026-11-26
- With a controller, the Auction House Buy confirmation for stackable items (commodities) now responds to A (Buy Now) and B (Cancel), with A/B prompts shown on the dialog.
- LB/RB tab switching pauses while that dialog is open.
- New "Auction House buy confirmation" checkbox in the QoL section of the "Couchcraft" settings page turns it off.

## 0.4.0 — 2026-11-25
- New "Couchcraft" page in Options → AddOns. Its QoL section turns controller bumper tab switching off entirely or per window (Auction House, Communities), and it works with a controller.
- `/couchcraft settings` opens the page.

## 0.3.0 — 2026-11-25
- Controller LB/RB now switch tabs in the Auction House and Communities windows, like the Character window, with LB/RB icons shown on the tab bar.
- Tab switching is turned off during combat.

## 0.2.0 — 2026-11-24
- Show "Couchcraft vX.Y.Z loaded." in chat at login.
- Add `/couchcraft version`.

## 0.1.0 — 2026-11-24
- Initial addon skeleton: event handling, saved settings, `/couchcraft help`.
