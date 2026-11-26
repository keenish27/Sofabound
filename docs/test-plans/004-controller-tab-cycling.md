# Test plan 004: Controller bumper tab switching (Auction House, Communities)

Spec: docs/specs/004-controller-tab-cycling.md
Tasks: docs/tasks/004-controller-tab-cycling.md
Branch: spec/004-controller-tab-cycling
Client: WoW Forever, Interface 16001
Shipped scope: Auction House and Communities. Collections (AC3) and Group Finder (AC4) were dropped.

Automated checks already passed: luacheck 0 warnings / 0 errors; busted 236 passing / 0 pending
with the Blizzard export (221 passing / 15 pending without it); TOC and CHANGELOG both 0.3.0.
This plan covers only what the client can show. You need a controller connected and in gamepad
mode for almost everything.

Priority tags: **[E]** essential, **[N]** nice-to-have. If short on time, do every [E] step;
they cover every acceptance criterion. Groups A to C are setup, then one group per window,
then combat and taint, then odds and ends.

How to report: for any failing step give the step number, what you saw, and the full text of
any Lua error popup. At the end, report the taint log result (Group H).

## A. Install and logging setup

| # | Pri | Do | Expected |
|---|---|---|---|
| A1 | E | Fully exit WoW Forever. In `/Applications/World of Warcraft/_forever_/Interface/AddOns/`, **delete** the whole `Couchcraft` folder, then copy the repo's `Couchcraft/` folder in (not over the old one; copy only that folder). | `AddOns/Couchcraft/` holds `Couchcraft.toc`, `Util.lua`, `Core.lua`, `Version.lua`, `TabCycler.lua`, `TabSwitch.lua`, `TabSwitchWindows.lua`; not nested. |
| A2 | E | Start the client, check the AddOns list at character select. | Couchcraft enabled, not "Out of date", version 0.3.0. |
| A3 | E | In game run `/console scriptErrors 1`. | Lua errors now show as popups. |
| A4 | E | Run `/console taintLog 1`. (Use `/console taintLog 2` if you want more detail; 1 is enough.) Then `/reload`. | The log is written to `/Applications/World of Warcraft/_forever_/Logs/taint.log`. You will read it in Group H. Delete or rename any old `taint.log` first so only this session shows. |
| A5 | E | Run `/dump select(4, GetBuildInfo())`. | `16001`. |
| A6 | N | Run `/dump C_InputInterfaceStyle.GetCurrentStyle()` and `/dump Enum.InputDeviceInterfaceType`. | Both exist. With a controller active the style equals the `Gamepad` value. Report if either is nil. |
| A7 | E | Connect the controller and switch the game to gamepad mode. Open the Character window with the controller and press LB/RB. | Character window tabs change (Blizzard's own behaviour, your baseline). Note what its LB/RB icons look like for step B4. |

## B. Auction House (AC1, AC5, AC6, AC15)

Go to an Auction House NPC and open the AH with the controller so it has focus.

| # | Pri | Do | Expected | Covers |
|---|---|---|---|---|
| B1 | E | Open the AH. | It opens on Buy. LB and RB icons appear next to the first and last tab. LB icon greyed (first tab), RB lit. No Lua error. | AC1, AC5 |
| B2 | E | Press RB once. Pause. Press RB once more. | Exactly one tab per press: Buy to Sell, then Sell to Auctions. Content matches clicking the tab. No double-skip. RB icon greys at Auctions. | AC1 |
| B3 | E | Press RB at Auctions. | Nothing happens, no wrap-around. | AC1 |
| B4 | E | Press LB twice, then LB at Buy. | Auctions to Sell to Buy; LB at Buy does nothing and the LB icon is grey. | AC1 |
| B5 | E | Compare the icons with the Character window's. | Same controller-button art (atlas) or, if not, plain "LB"/"RB" text. Note which. Check they sit beside the tabs and look sensibly sized. | AC1 |
| B6 | N | D-pad around the AH. | The cursor never lands on the LB/RB icons. | Unverified: SmartNavigationIgnoredTemplate |
| B7 | E | Click the Sell tab with the mouse cursor (or press A on it), wait about half a second, press RB. | Goes to Auctions (the tab after the new one), not to Sell. Then, after another mouse tab change to Buy, wait about half a second, RB goes to Sell. | Unverified: poll updates the target within ~0.2 s |
| B8 | E | Use the bumpers to go to Buy. Buy a **commodity** (e.g. a stack of a cheap crafting item): select it, press the buy button, confirm the popup. | The purchase completes. No "Interface action failed", no `ADDON_ACTION_BLOCKED`, no Lua error. | AC6 |
| B9 | E | With the bumpers, go to Buy and buy a non-commodity **item** by buyout (confirm the popup). | Purchase completes, same checks. | AC6 |
| B10 | N | Place a **bid** on an item auction (if one is available; otherwise skip). | Bid accepted, no errors. | AC6 |
| B11 | E | With the bumpers go to Sell, post an auction (item or commodity), confirm. | Auction posts, no errors. | AC6 |
| B12 | E | With the bumpers go to Auctions, cancel one of your auctions. | Cancel works, no errors. | AC6 |
| B13 | E | Open a popup (e.g. the buyout confirmation) while the AH is focused. Watch the icons, press LB/RB while the popup is open, then close the popup (Cancel). | While the popup has focus the icons hide and the bumpers do not change tabs. After closing it, the icons return and LB/RB work again (no need to reopen the AH). | Unverified: popup open/close while focused |
| B14 | E | Close the AH (B button). Open a non-supported window, press LB/RB. Reopen the AH. | LB/RB behave normally outside the AH; the AH reopens on Buy with icons. | AC5 |
| B15 | N | Open the AH with the mouse, then take controller focus (use LT/RT or bumper-less focus change, e.g. open and focus bags and refocus the AH). | Icons follow controller focus, not how it was opened. With another window focused (bags), the AH bumpers do nothing. | AC5, edge cases |

## C. Communities (AC2, AC5, AC6, AC15)

Do C1 to C6 in a guild (Communities guild view, with Chat, Roster, Guild Benefits, Guild Info,
Guild Play Settings as shown), then repeat C1 to C3 on a non-guild community (or a character
without a guild, which shows only Chat and Roster).

| # | Pri | Do | Expected | Covers |
|---|---|---|---|---|
| C1 | E | Open Communities (guild) with the controller. | Icons appear beside the first and last visible tab (vertical: above the first, below the last). Note whether they line up with the tab column and are not hidden behind the tab art. | AC2, AC5 |
| C2 | E | Press RB repeatedly from Chat, one press at a time. | One tab per press through only the visible tabs, in order, ending at the last visible one; RB then does nothing and its icon greys. | AC2 |
| C3 | E | Press LB back to Chat. | Walks back, one per press. Reaching Chat with no modifier held actually shows the Chat tab. LB at the first tab does nothing; LB icon grey. | AC2 |
| C4 | E | Non-guild community: repeat C1 to C3. | Only visible tabs are used (Chat and Roster for a non-guild community). Ends stop. | AC2 |
| C5 | N | Switch between a guild and a non-guild community inside the window (community dropdown or list). | Icons and bumper targets follow which tabs are visible; no error. | Unverified: UpdateCommunitiesTabs hook |
| C6 | N | Hold Shift while pressing LB onto Chat (note only). | Known behaviour: it opens the social settings, like a Shift-click on the tab. Report only if it crashes. | Open nit |
| C7 | E | In Communities, send a chat message in the Chat tab after using the bumpers. | Message sends, no errors, no `ADDON_ACTION_BLOCKED`. | AC6 |
| C8 | N | Use the mouse to change tabs, wait about half a second, press RB. | Moves from the new tab. | Unverified |
| C9 | E | While Communities is focused open and close a popup (e.g. a context menu or invitation dialog) then use LB/RB. | Bumpers work again after the popup closes. | Unverified |
| C10 | N | If chat access is disabled for the community, press LB toward Chat. | Known nit: the LB icon stays lit but nothing happens. Report only a Lua error. | Open nit |

## D. Focus, unfocus, mode switch (AC5)

| # | Pri | Do | Expected | Covers |
|---|---|---|---|---|
| D1 | E | With the AH or Communities focused, press the button that unfocuses it, or focus another window (LT/RT between the AH and bags, or Communities and the Character window). | The unfocused window's icons hide; LB/RB return to their normal controller meaning in the newly focused window. Only the focused window responds to the bumpers. | AC5 |
| D2 | E | Close each window. | Icons hide, normal bumper bindings return (Character window bumpers work). | AC5 |
| D3 | E | With a supported window open and focused, switch input from controller to mouse and keyboard (move the mouse / press a key so the game leaves gamepad mode). | Icons hide. No error. Then switch back to the controller: icons return if the window still has focus. | AC5, unverified: `INPUT_DEVICE_INTERFACE_TRANSITION` |
| D4 | E | Play a short while with mouse and keyboard only; open the AH and Communities. | No icons, no changes in behaviour. | AC5 |
| D5 | N | Open Communities and the AH at the same time (if practical, e.g. open Communities away from the NPC then the AH). Alternate focus. | Only the focused window responds and shows icons. | AC5 |

## E. Combat (AC13)

| # | Pri | Do | Expected | Covers |
|---|---|---|---|---|
| E1 | E | Open Communities (works anywhere), controller focus, icons showing. Pull a training dummy or a nearby mob so you are in combat. | The moment combat starts the icons hide. No `ADDON_ACTION_BLOCKED`, no error. | AC13 |
| E2 | E | In combat, press LB/RB. | The bumpers do not change Communities tabs (they have their normal meaning). | AC13 |
| E3 | E | Leave combat with Communities still focused. | The icons return and RB/LB switch tabs again. | AC13 |
| E4 | E | Start combat first, then open Communities with the controller. | No icons while in combat; bumpers inert. After combat ends, icons appear. | AC13 |
| E5 | N | Repeat E1 to E3 for the AH (e.g. get ganked at the AH, or combat near the NPC). Skip if no safe way. | Same behaviour. | AC13 |

## F. Combat open/close after bumper use (AC15)

| # | Pri | Do | Expected | Covers |
|---|---|---|---|---|
| F1 | E | Use the bumpers in Communities (several switches). Close it. Enter combat. Open Communities with its key binding, then close it; then open and close it with the micro/minimap button (and via the controller menu if offered). | It opens and closes in combat. No "Interface action failed because of an AddOn", no `ADDON_ACTION_BLOCKED`, no error. | AC15 |
| F2 | E | Use the bumpers in the AH, then enter combat (or get into combat while at the AH) and close the AH with its close button or the B button. (The AH can only be opened at an NPC, so close only.) | Closes. Same checks. | AC15 |
| F3 | N | Repeat F1 and F2 after going through a popup while focused. | Same. | AC15 |

## G. Blizzard's own controller bindings (AC14)

| # | Pri | Do | Expected | Covers |
|---|---|---|---|---|
| G1 | E | After using the bumpers in the AH and Communities, open the Character window. Press LB/RB. | Character tabs change as in A7. | AC14 |
| G2 | E | Enter combat. In combat open the Character window with the controller and press LB/RB; open the unit right-click menu on a player/NPC or party frame. | Both work in combat. | AC14 |
| G3 | E | Leave combat and repeat G1 and G2. | Both still work. No `ADDON_ACTION_BLOCKED`. | AC14 |
| G4 | N | While a supported window is focused, check LB/RB in other windows that use them (Professions, Achievements/Legacy Challenges). | Normal behaviour. | AC14 |

## H. Reload and taint log (AC6, AC14, AC15)

| # | Pri | Do | Expected | Covers |
|---|---|---|---|---|
| H1 | E | With Communities already loaded (opened once this session), type `/reload`. Open Communities again with the controller. | No error. Icons and bumpers work. (Covers an already-loaded Blizzard addon at Couchcraft's init.) | AC7, unverified: `C_AddOns.IsAddOnLoaded` |
| H2 | E | Log out (or exit) so `taint.log` is flushed, then open `/Applications/World of Warcraft/_forever_/Logs/taint.log` and search for `Couchcraft`. | **No line** blames Couchcraft (`AddOn 'Couchcraft' tried to call the protected function ...` or `Couchcraft` in an "Interface action failed" entry). Lines about other addons are not our concern. | AC6, AC14, AC15 |
| H3 | E | Check chat and the Lua error log for the session. | No `ADDON_ACTION_BLOCKED` mentioning Couchcraft, no Lua errors. | AC6 |

## What to report

- Any step that does not match, with its number.
- Any line in `taint.log` containing `Couchcraft`, copied in full, plus the step before it.
- Any `ADDON_ACTION_BLOCKED` or "Interface action failed" message and what you were doing.
- Any Lua error popup, full text.
- A press that moved two tabs, no tabs, or the wrong tab; the icons being placed wrongly or a different art than the Character window's (B5, C1).
- Whether the controller's LB/RB reached our buttons at all (if B2 does nothing and no icons appear, say whether icons appeared).

## Unverified-item cross-reference

| Unverified item | Step |
|---|---|
| `INPUT_DEVICE_INTERFACE_TRANSITION`, `C_InputInterfaceStyle`, `Enum.InputDeviceInterfaceType` | A6, D3 |
| `C_AddOns.IsAddOnLoaded` for an already-loaded addon | H1 |
| Priority override beats Blizzard's bumper bindings and clearing restores them | B2, B14, D2, G1 |
| Bound key delivers one secure click; `useOnKeyDown` prevents doubles; unanchored alpha-0 button receives it | B2, C2 |
| `clickbutton` follows mouse/A tab changes within ~0.2 s | B7, C8 |
| Combat open/close after bumper use, taint log clean | F1, F2, H2 |
| Protected buttons on UIParent don't restrict Blizzard windows | F1, F2 |
| Icon atlas readable and matches Character window; icon size, placement, frame level | B5, C1 |
| D-pad skips icons | B6 |
| `"Gamepad.RefreshFrameFocus"` fires for the AH; LT/RT focus moves | B15, D1 |
| Popup opens/closes while focused keep LB/RB working | B13, C9 |
| AH buy (commodity/item), bid, post, cancel; Communities chat send | B8 to B12, C7 |
| Reopen starts on Buy | B1, B14 |
| Communities: tabs follow community/guild switch, LB onto Chat with no modifier, Shift behaviour | C3, C5, C6 |
| AC14 taint log and Blizzard bindings in and after combat | G1 to G3, H2 |
| `/click` on our buttons while unbound is harmless (optional) | Run `/click CouchcraftTabIndicators_AuctionHouseRight` with the AH closed: nothing happens, no error. |

## Results (2026-11-25, macOS, v0.3.0)

Installed by deleting the old folder and copying the repo's `Couchcraft/` in. The installed
copy matched the repo exactly.

The user reported:
- PASS (overall): "working as expected for the most part". Bumper tab switching works in
  the windows tested.
- PASS: no `ADDON_ACTION_BLOCKED` and no Lua errors, with `scriptErrors 1` and `taintLog 1`.
- Inconclusive: no `taint.log` was created in `_forever_/Logs/` after the session. Other logs
  were written at 16:08. Either nothing was logged, or the client didn't write the file. It
  can't be confirmed either way, but it's consistent with no taint.
- PASS (AC13): in combat the bumpers didn't switch tabs. After combat, refocusing the window
  restored switching.
- Observed, expected Blizzard behavior: while Communities had controller focus, the user had
  to press the controller focus button to drop focus before using abilities, then press it
  again after combat. That's Blizzard's gamepad UI focus model, not Couchcraft.
- Observed, not caused by Couchcraft: in the Auction House, the **Buy confirmation popup**
  (shown after the first Buy press) can't be reached with controller navigation and needs a
  mouse click. The user recalls this happening without the addon too. Candidate for a later
  spec.
- PASS (AC15): after bumper use, opening and closing the windows during combat worked, with
  no blocked actions or errors.
- Not reported: whether the icons show Blizzard art or LB/RB text.
