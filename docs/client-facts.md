# Confirmed client facts

What the real WoW Forever client was seen to do, with dates, specs and test conditions. `CLAUDE.md`
"Hard client rules" has the short version. **Find your topic below and read that section in full**
before designing, writing or reviewing anything that touches it. Searching for an API name also works
(`grep -n`), but then read the whole entry: the limits and untested cases are part of the fact.

A fact covers only what was tested: the same API, kind of frame and combat state.

**Adding a fact:** put it under its topic with the date, the spec, what was seen and what's still
untested. Update an entry that turns out wrong instead of adding a second one. If breaking it would
cause taint, blocked input or lost work, also add one line to "Hard client rules". Never record
something as confirmed unless the user saw it.

## Topics
- [General: addon loading, errors and taint signals](#general-addon-loading-errors-and-taint-signals)
- [Secure snippets, bindings, clicks and state drivers](#secure-snippets-bindings-clicks-and-state-drivers)
- [Gamepad sticks: reading, camera and walking](#gamepad-sticks-reading-camera-and-walking)
- [Right-stick direction keys (GamePadStickAxisButtons)](#right-stick-direction-keys-gamepadstickaxisbuttons)
- [Gamepad buttons and the gamepad action bar](#gamepad-buttons-and-the-gamepad-action-bar)
- [Options page and Blizzard menus](#options-page-and-blizzard-menus)
- [Window art, focus and visibility](#window-art-focus-and-visibility)
- [Smart navigation: D-pad cursor and scrolling](#smart-navigation-d-pad-cursor-and-scrolling)
- [Auction house](#auction-house)
- [Mounts and emotes](#mounts-and-emotes)
- [Items, gear and keys](#items-gear-and-keys)
- [Spell cooldowns in combat](#spell-cooldowns-in-combat)

## General: addon loading, errors and taint signals
- Font object `GameFontNormalHuge` exists (spec 001).
- `C_AddOns.GetAddOnMetadata(addonName, "Version")` reads the TOC version (spec 003).
- `PLAYER_ENTERING_WORLD(isInitialLogin, isReloadingUi)` args behave as on retail (specs 001, 003).
- `/console taintLog 1` produced **no** `taint.log` in `_forever_/Logs/` in two test sessions
  (specs 004, 005). Don't rely on it. Use "no Interface action failed / ADDON_ACTION_BLOCKED,
  no Lua errors" as the in-game taint signal.
- "Interface action failed because of an AddOn" shows only **once per load** (export,
  `Blizzard_ChatFrameBase/Mainline/ChatFrameUtilOverrides.lua`), so not seeing it again proves
  nothing: `/reload` before each try. `SecureHelper.lua`, `SmartNavigation.lua` and
  `UIParentPanelManager.lua` print it **with no event**, so logging `ADDON_ACTION_BLOCKED` alone
  isn't enough.
- Red error text (2026-12-08, spec 032 R1, `/run`, out of and in combat):
  `UIErrorsFrame:AddExternalErrorMessage(text)` from addon code showed red text in the error area; a
  repeat flashed the same line instead of stacking; no Lua errors, failed-action messages or blocked
  actions, and abilities still cast afterwards.
- Sounds played from a ring display's own scripts (open, slice highlight, close) are heard in combat, with no
  blocked action or error, and the spell still casts (spec 045, 2026-12-27; Ring style, Flick). Untested in combat:
  Press A, and closing with B or a second tap.

## Secure snippets, bindings, clicks and state drivers
- Secure-click buttons + `SetOverrideBindingClick` on gamepad bumpers work for addons (spec 004).
- Restricted snippets: a frame handle passed as any argument other than `self` (e.g. to
  `RunAttribute`, `SecureHandlerExecute`) arrives as **nil**, silently (`scrub`,
  `RestrictedExecution.lua:96`). Pass numbers/strings and look frames up via framerefs (spec 008).
- From a snippet: `GetGamePadState()` stick `x`/`y` are readable for aiming, and
  `SetBindingClick(true, "PAD2", …)` overrides Blizzard's gamepad B while set (spec 008).
- A macro `/click` on Blizzard's gamepad action bar fires once per tap with
  `ActionButtonUseKeyDown` = 1 (spec 008; the CVar off is untested).
- Macro conditions in `RegisterStateDriver` (2026-12-08, fix/ring-dead-target): a bare `[dead]` checks the
  **target**, so the ring block driver fired with a dead mob targeted after a kill. With
  `[@player,dead][vehicleui][petbattle]` rings open with a dead mob or dead friendly player targeted (seen by
  the user, out of combat). Closing on the player's death with that string is untested (risk accepted
  2026-12-08). Always give unit conditions an explicit `@unit` in drivers.
- Running a player's own macro from a secure button (2026-12-25, specs 042 and 043): `type = "macro"` on a button
  clicked by a key binding set from a snippet ran the macro with no errors reported. By `PAD1`: a name (`/cast` plus an emote) in
  and out of combat, and an index (macro named `123`) in combat. By a right-stick key: a name, in combat. Untested: an
  index by stick, a name by stick out of combat, two macros sharing a name, and macros changed in combat.

## Gamepad sticks: reading, camera and walking
- Gamepad sticks (2026-11-30, spec 023; replaces spec 008's AC17 result). Plain frames, out of
  combat unless it says otherwise:
  - `EnableGamePadStick(true)` with no handler blocks neither stick.
  - **Any** `OnGamePadStick` handler set by addon code blocks **both** sticks, whatever it returns
    (`true`, `false` or nothing), so you can't walk. `SetPropagateKeyboardInput(true)` doesn't help.
    Spec 008's test on 2026-11-27 held only the camera. Why that changed isn't known.
  - A frame made from Blizzard's `RadialWheelFrameTemplate`, with its own stick handler, blocks only
    the camera, in and out of combat. These tests ran the template's `OnLoad`, which adds the frame
    to `InputUtil`'s list. The addon skips that `OnLoad` (`CameraHold.xml`), which is untested in
    game. Only use the template through `CameraHold`, and only for spec 023's camera hold.
  - These don't hold the camera: camera speed CVars set to 0, `SetGamePadCursorControl(true)`, and
    override bindings on `PADRSTICKUP/DOWN/LEFT/RIGHT`.

## Right-stick direction keys (GamePadStickAxisButtons)
- Right-stick direction keys (2026-12-02, spec 026 probe): `PADRSTICKUP/DOWN/LEFT/RIGHT` fire
  **only** with CVar `GamePadStickAxisButtons` = 1 (default 0). Then each fires a DOWN on push and an
  UP on release, once that axis is past about 0.5; diagonals fire both keys; rotating without
  recentering fires more DOWN/UP as each key changes. Override-bound (`SetOverrideBindingClick`, set
  out of combat) to a plain `SecureActionButtonTemplate` button, a press **casts a spell in and out of
  combat**, no errors, on push (`useOnKeyDown` true) or release (false). With the CVar on and nothing
  bound, pushes only turn the camera (world, bags, game menu, gamepad cursor); walking and jumping
  work, and an open Sofabound ring doesn't swallow the presses. Insecure
  `C_GamePad.GetDeviceMappedState` at the DOWN reads a usable angle; at the UP of a straight flick it
  already reads 0,0. `GetGamePadState()` returns nothing outside secure code.
  `C_CVar.SetCVar("GamePadStickAxisButtons", …)` from addon code works out of and in combat.
- After a **cold start** (game fully closed, then launched), `GamePadStickAxisButtons` can already read
  "1" (stored) while the client sends **no** `PADRSTICK*` keys: they start only once the value *changes*.
  `C_CVar.SetCVar` to "0" then "1" from `/run` made them fire at once, out of combat (seen by the user
  2026-12-05, spec 026 F2). A `/reload` keeps the working state. Whether the same toggle works when
  addon code runs it at login on a cold start is untested until F2's retest.
- Setting the stick CVar at a ring's open and close (seen by the user 2026-12-05, spec 026 F3 probe, in
  and out of combat): an insecure `HookScript("OnAttributeChanged", …)` on Sofabound's ring header,
  reacting to the open snippet setting and `_ring-closeall` clearing an attribute, ran
  `C_CVar.SetCVar("GamePadStickAxisButtons", …)` with no errors or blocked actions. Turned on ("0" to
  "1") at the open, that **same** opening's flick worked, also on the first ring after a cold start;
  set back to "0" at close, the camera and Blizzard's flyout were normal.
- With `GamePadStickAxisButtons` = 1, a right-stick push **closes Blizzard's gamepad spell flyout**
  (seen 2026-12-05, spec 026 F3; likely `GamepadFlyoutMixin:OnGamePadButtonDown`,
  `Blizzard_GamepadActionBars/FlyoutRadial.lua:259`, closing on any gamepad button). With it "0" the
  stick aims the flyout. So keep the CVar "1" only while it's needed.
- A stick already pushed when the CVar goes to "1" sends **no** DOWN for that push (0 of 3, spec 026 F3
  T5, 2026-12-05): the player has to let go and push again.
- Stick direction keys from snippets (2026-12-02, spec 026 probe Part 2, in and out of combat): a
  header's `SetBindingClick(true, "PADRSTICKUP", <button>, "KeyUp")` from a wrapped OnClick (a macro
  `/click`) binds them, and a 4th argument reaches the clicked button's snippet as `button`. The
  clicks reach a `SecureHandlerWrapScript`-wrapped `SecureActionButtonTemplate` button; its snippet
  reads `GetGamePadState()` and can cancel or let the click cast, with no errors or blocked actions.
  The events aren't clean: a key's release is sometimes **lost** (no event at all, mostly after
  rotating the stick), sometimes **arrives as a DOWN** for a key that's already down, and the
  snippet's reading at a push can lag into the center. A secure action button acts only on the edge
  `useOnKeyDown` names (`SecureActionButton_OnClick`), so set it to the event's edge before letting
  a click run.
- Stick direction keys while rolling (2026-12-05, spec 026 F4/F5 probe, out of combat, 22 ring openings):
  a key goes down once its axis passes about 0.5 to 0.6 and up once it falls under about 0.42 to 0.44, so
  at full tilt the edges fall about 30° either side of each corner, never in a side's middle. The reading
  at a click matched the per-frame reading (no lag in this test). With all four keys bound to **one**
  button, the last key let go after a roll usually sent **no click** (5 of 27 arrived), while releases
  with another key still held always arrived (83 of 83). Key test (spec 026 F5, no ring open, bindings
  from a secure header): one button lost the final release in 8 of 8 rolls; **one button per key lost
  nothing** (8 of 8 clean). So bind each stick key to its own button.
- An open Sofabound ring's stick bindings outrank a test addon's override bindings on the same keys:
  close every ring before testing other bindings on `PADRSTICK*`.

## Gamepad buttons and the gamepad action bar
- Gamepad buttons (2026-11-30, spec 023, out of combat): an addon `OnGamePadButtonDown` handler
  blocked jump and abilities even when it returned `true`, so never use one. Checking
  `IsKeyDown("PAD1")` and so on from `OnUpdate` noticed A, B, X, Y and the D-pad, also with LT held,
  and every button still worked. On 2026-12-02 (spec 025 probe, out of combat) it also read
  `PADLSHOULDER`, `PADRSHOULDER`, `PADLTRIGGER`, `PADRTRIGGER`, `PADLSTICK`, `PADRSTICK`,
  `PADFORWARD` and `PADBACK`: `true` on press, `false` on release, also with LT held.
- Gamepad action bar keys (2026-12-10, spec 033 probe P8-P11, out of combat): `GAMEPADACTIONBUTTON1..8`
  are `PADDLEFT`, `PADDUP`, `PADDRIGHT`, `PADDDOWN`, `PAD3`, `PAD4`, `PAD2`, `PAD1`. Addon
  `SetOverrideBindingClick` on those keys to plain insecure buttons caught every press with no trigger,
  LT, RT and LT+RT held; nothing cast, jumped or targeted. Blizzard's real bar still switched bars with
  the triggers. LB+RB with D-pad left or right gave a red error while those two keys were bound (v0.10.0,
  2026-12-14): from the code, the addon got the press and Blizzard couldn't page. See the next entry. Reading
  `GamepadMainActionBarFrame.PageUnit:GetActiveBar():GetActionButtonByIndex(n):GetID()` and
  `PageUnit:GetCurrentPage()` gave the right storage slot (Top face buttons read 0) with no errors;
  casting in combat was clean afterwards.
- Letting override-bound bar keys go while LB+RB are held (2026-12-14, spec 033 F2 probe, out of combat): with the
  8 keys bound as above, `PADDLEFT` and `PADDRIGHT` were let go once `PageUnit:GetActiveBar()` was
  `PageUnit.ShortcutsActionBar` (what LB+RB shows), checked every frame. Blizzard's own binding then got the
  presses and paged the bar, with LB+RB already held. `PADDUP` and `PAD1`, still bound, were caught (slot 0).
  `PADDLEFT` and `PADDRIGHT` were taken back once that bar wasn't active and `IsKeyDown` was false for both,
  also when LB+RB was let go before D-pad right: one page change, and no stuck button reported. After the
  probe was off, paging worked, and so did D-pad abilities in combat, with no errors. Untested: pressing the
  two keys on a new page after they were taken back, and Blizzard's setting that makes LB/RB toggles.
- Moving bar actions from addon code (2026-12-10, spec 033 P12/P13): `PickupAction`, saving
  `GetCursorInfo()`, `ClearCursor`, then re-picking by type (`C_Spell.PickupSpell(info[4])`,
  `C_Item.PickupItem(info[2])`, `PickupMacro(info[2])`) and `PlaceAction` moved a spell, an item and a
  macro cleanly. A mount on the bar gives cursor type `mount` (mount ID, then a number), which
  Blizzard's edit frame can't re-pick either. In a `PLAYER_REGEN_DISABLED` handler `InCombatLockdown()`
  is still false, and re-pick + `PlaceAction` there worked.
- Ending a placement while a replaced spell is held (2026-12-22, spec 035, v0.10.1, no undo): Escape, combat
  starting, `/reload`, logging out and Alt-Z each left the ring placed and the spell on no slot and not
  held. In v0.10.0, which had an undo, the spell was back in its slot after a `/reload` (2026-12-14,
  spec 033), cause unknown. Untested: a loading screen (risk accepted 2026-12-22). Not confirmed by
  type: pet actions, flyouts and equipment sets.
- Blizzard's own window does the same with B (2026-12-22, spec 035): a spell placed over a ring stayed on the
  bar, and the held ring was dropped when the window closed.
- `/dump` of a long expression typed in chat is cut off and gives a Lua syntax error (2026-12-14, spec
  033): use one short command per value.
- Calling `GamepadActionBarEditFrame:BindMacro` from addon code **taints** Blizzard's gamepad
  action bar edit frame (spec 011, AC15): placing worked, but Escape afterwards gave "blocked
  from an action only available to the Blizzard UI". Never call, hook or name that frame.
- `PAD1` and `PAD2` bound from a ring's open snippet with `SetBindingClick` (2026-12-25, spec 043): A used the lit slice in and
  out of combat, with no jump while standing still. In combat, with a trigger held and abilities on that bar's A and B
  slots, A ran only the slice, and B only closed the ring. With bags open, A used the slice and no item (bag focus not
  noted). With the Auction House's Buy dialog open before the ring, A used the slice and bought nothing. Untested: a Blizzard pop-up
  that comes or goes while the ring is open (risk accepted 2026-12-25), and the held-trigger cases out of combat.

## Options page and Blizzard menus
- Blizzard Settings API (`Settings.RegisterVerticalLayoutCategory` etc.) works for an
  Options → AddOns page (spec 005).
- **Open:** going to Options > AddOns > Sofabound in combat gives "Interface action failed because
  of an AddOn", with or without a ring dismount first. None of the four `ADDON_ACTION_*` and
  `MACRO_ACTION_*` blocked/forbidden events was logged (2026-12-01). Stack traces showed that
  Blizzard's setup for both **checkbox and button** rows calls `SmartNavigation_*` setters, which
  `SecureHelper.lua` refuses in combat. Removing "Edit rings" alone won't stop it. No fix has been
  chosen, and how well the page works with the controller in combat is untested.
- A Settings dropdown (`Settings.CreateDropdown`) on our options page: opening its list with A gave a
  failed-action message, and B then gave the blocked-action popup (2026-11-30, spec 023). Taint is
  likely, but the exact blocked call isn't confirmed. Don't use one there. Its arrows use the same
  dropdown.
- Opening a Blizzard dropdown menu from addon code (`AuctionHouseFrame.SearchBar.FilterButton:OpenMenu()`,
  2026-12-07, spec 028 R3) gave "Interface action failed" and then a `ForceTaint_Strong` blocked-action
  popup while using the menu. Never open Blizzard menus from addon code: move the cursor to the
  button and let the player press A.
- Opening our windows from Blizzard's addon menu on the minimap (2026-12-22, spec 038 probe P3): the function named by an addon's TOC
  `AddonCompartmentFunc` waited one frame (`C_Timer.After(0, ...)`) and then opened or closed the ring editor or Settings, both of
  which join LT/RT focus. The user reported the whole probe as passed, without detail per step. It covered A, left-click and
  right-click, bags open, clicks in combat (opening nothing), and buying at the Auction House if available. It ran through
  BagSmith's entry. Sofabound's own entry then passed too (steps J1-J6, faa827f, same day), also in combat (opening nothing) and with a
  purchase at the Auction House afterwards. Which button name A passes wasn't reported. Opening before the menu closes is untested.
- Changing Options > Gamepad > Enable Gamepad UI (Beta) reloads the whole UI. After the reload, our
  footer (`ControllerUI.IsGamepadStyle()`) is hidden with it off and shown with it on. It's the only way the
  user knows to switch modes, so switching with a window open is untested (2026-12-01, spec 024).

- LB/RB on the Options window's tabs (2026-12-29, spec 047, out of combat, controller): secure clicks on `SettingsPanel.GameTab` and
  `AddOnsTab` from override-bound LB/RB switched the left list with no failed-action message, blocked action or error, and an option and
  key bindings changed afterwards were kept after `/reload`. The D-pad, A and B worked after the switch, from the list and from a page.
  LB and RB could still be bound on Keybindings, even pressed at once. The page on the right stays until an entry is picked.
- Entering an addon's **canvas** page (`Settings.RegisterCanvasLayoutCategory`, seen with BagSmith) from the Options list with the
  controller put the arrow on a hidden control of the page shown before, with its tooltip (2026-12-29, spec 047 N2, video, out of combat).
  The export explains it: `SettingsPanelMixin:FocusContainer` only looks in the standard settings list. A vertical-layout page like
  Sofabound's was fine. Untested: whether A presses the hidden control.

## Window art, focus and visibility
- Focus art (2026-12-01, spec 024, out of combat): `gamepad-largecursor-white` is 42×70, so Blizzard's
  0.8 scale draws it at about 34×56 (the visible part was about 17×40 in a screenshot, with
  transparent edges). A child frame one level above our `ButtonFrameTemplate` window's
  `NineSlice` showed in full over its border and past its edge. `LockHighlight()` gave our
  `UIPanelButtonTemplate` button its normal mouse-over look, and `UnlockHighlight()` removed it.
- `HIGHLIGHT`-layer textures (2026-12-01, spec 024 R7, out of combat, plain `Button`s, mouse): one hidden
  with `Hide()` and then `SetShown(false)`, from its frame's own `OnEnter` and `OnLeave`, stayed hidden
  on mouse-over. One shown with `SetShown(true)` the same way appeared only while the mouse was over its frame.
  No errors.
- Alt-Z (hide UI) with the ring editor open **closes** the editor; it doesn't stay shown while the UI
  is hidden (2026-12-01, spec 024 A5). Don't design anything that expects a window to come back after Alt-Z.
- The Unicode arrow (U+2192, `\226\134\146`) showed as an empty box in `GameFontDisableSmall` text
  (2026-12-14, spec 033 F5, screenshot). Write `>` instead. The middle dot (spec 016) and `±` (specs 020, 027)
  have been on screen with no problem reported. Other characters are untested.
- Minimap button (2026-12-22, spec 037, probe and in-game test A1-D5, mouse): a plain, non-secure addon
  `Button` that's a child of `Minimap` can be clicked and dragged, **in and out of combat**, with no
  failed-action message, blocked action or Lua error reported, and abilities still cast afterwards. A drag
  doesn't also click. It moves, scales and hides with the minimap (Edit Mode, Alt-Z). The art file IDs
  136467 (background), 136430 (gold border) and 136477 (glow) show correctly. Only our `MinimapButton.lua`
  way of moving it was tested. Moving or changing `Minimap` itself from addon code wasn't.
  A probe button with `RegisterForClicks("LeftButtonUp", "RightButtonUp")` got both clicks, in and out of combat
  (2026-12-22, spec 038 S3, screenshots). Dragging it worked too. In the built
  addon (2026-12-22, spec 038 A1-A2, `/reload` before each), dragging and right-clicking it **in combat** gave no
  message, and an ability cast afterwards.
- Blizzard's settings art (2026-12-22, spec 038 S1, `C_Texture.GetAtlasInfo`): `Options_List_Active` and
  `Options_List_Hover` are 187x21, `Options_HorizontalDivider` 630x1, and `checkbox-minimal`, `checkmark-minimal` and
  `checkmark-minimal-disabled` 30x29. All are drawn in
  our Settings window, which passed its look check (spec 038 G1-G3).
- Global strings, English client (2026-12-22, spec 038 S2): `SETTINGS` "Settings", `SETTINGS_DEFAULTS` "Defaults",
  `ALL_SETTINGS` "All Settings", `CURRENT_SETTINGS` "These Settings".
- `SetPortraitToAsset` with our own TGA (`Interface\AddOns\Sofabound\Media\Icon`) draws it round in a
  `ButtonFrameTemplate` portrait, and a wrapped `GameTooltip` anchored outside a centred 740-wide window's right edge
  showed fully beside it (2026-12-22, spec 038 S4-S5, out of combat, screenshot). Narrower screens are untested.

- LT/RT window focus (2026-12-22, spec 038 F1, in-game steps I1-I10): our own non-secure windows can join Blizzard's window
  switching through `HandlePopupShown` / `HandlePopupHide` on `GamepadMode.FrameControlsManager`, called out of combat from
  `WindowFocus.lua`. LT/RT reached our window, the Auction House and the bags. No failed-action message, blocked action or
  error after buying, using a mailbox, or combat starting with our window focused. Untested: calling either in combat.
- Taking Blizzard's windows off that switching (2026-12-22, spec 038 F2, probe P4 from `/run`, out of combat): with the bags open, the wrapped
  `FrameHidden` on every listed window as our placing panel showed, and `FrameShown` (called with the frame only) on those still shown as it hid, let the
  triggers work the action bar while placing. Reported as "worked", with no detail per step. The built version (`WindowFocus.lua`, steps K1-K11, faa827f, same
  day) passed with the Auction House alone and with the bags, with a purchase afterwards, and when combat started while placing (the
  windows are put back after the fight). Untested: calling either in combat, and taking pop-ups off (the addon never does).
- `RunBinding("TOGGLEUIFOCUS")` from addon code (2026-12-22, spec 038 F2, probe P2, `OnUpdate`, out of combat) was blocked: a blocked-action
  popup naming `ForceTaint_Strong`, and focus stayed on the bags. Never call `RunBinding` from addon code.
- Changing a shown window's strata (2026-12-23, spec 039 F2, `/run`, out of combat, two screenshots): `SetFrameStrata("DIALOG")` on
  `SofaboundFlightListPanel` (`DefaultPanelTemplate`, made at MEDIUM) while it was shown put it in front of Blizzard's character window. Its
  children came along: border, title, rows, glow, arrow and footer. Nothing of the character window showed through, and Blizzard's
  tooltip stayed readable. `SetFrameStrata("MEDIUM")` let the character window cover it again. Untested: in combat, the
  scroll bar, and overlapping anything else that's DIALOG (Blizzard's pop-ups and red error text, our own windows).
- Raising it within HIGH (2026-12-23, spec 039 F2, same frame, `/run`, out of combat, reported as a whole): `SetFrameStrata("HIGH")` then
  `SetFrameLevel(2000)` while it was shown put the whole list in front of the character window and the spellbook, including the character
  window's own HIGH parts. Red error text stayed readable, and our Settings window (DIALOG) stayed in front. `SetFrameStrata("MEDIUM")` then
  `SetFrameLevel(1)` let the character window cover it again. So children with set levels (border 500, title 510) seem to move with
  the frame's level; their levels weren't read. Untested: in combat, the scroll bar, over a pop-up, and the ring editor.
- **A Sofabound window can open by itself just after login or `/reload` and take controller focus** (spec 041, 2026-12-23, out of
  combat): it kept focus, one fresh A closed it, then A jumped, LT/RT reached the action bars and abilities worked, with no "Interface
  action failed". It opens about 2 seconds after the loading screen, using `LOADING_SCREEN_DISABLED` with `PLAYER_ENTERING_WORLD` as the
  fallback. Untested: the event's own timing, and zoning (C5, C6). X also works there: it ticked the window's checkbox, the window
  stayed open, and X did nothing else (spec 046, 2026-12-28, out of combat).

## Smart navigation: D-pad cursor and scrolling
- `SmartNavigation:SetScrollFrameForFrame(AuctionHouseFrame, <list>.ScrollBox)` called from addon
  code out of combat (2026-11-29, spec 021 spike) turned on Blizzard's right-stick scrolling for
  the AH. The camera stayed still, the D-pad stayed in step, and buying and Escape were clean, with
  no taint. It is wrapped by `SecureHelper:WrapFunction`
  (`Blizzard_GamepadSmartNavigation/SecureHelper.lua`), which runs an insecure call securely out of
  combat and refuses it in combat ("Interface action failed").
- `SetScrollFrameForFrame(CommunitiesFrame, <chat>.MessageFrame)` (a ScrollingMessageFrame) from
  addon code out of combat scrolled guild chat with the right stick, D-pad in step, no taint
  (spec 022). Registering a plain ScrollFrame (guild info text, MOTD) is still untested in game.
- Scrolling a Blizzard ScrollBox from addon code (`SetScrollPercentage`) leaves smart navigation
  out of step: the D-pad cursor got stuck on a column header (spec 021, rev 1). Let Blizzard scroll.
- `SmartNavigation:HideCursor(true)` and `SmartNavigation:ShowCursor(false)` (both
  `SecureHelper`-wrapped) from insecure `/run` and `C_Timer` callbacks, out of combat, AH open
  (2026-12-06, spec 027 F1 probe): no errors. Hide removed the yellow arrow and it stayed hidden (10 s,
  Buy tab updating) until a D-pad press or a focus change (e.g. opening chat) brought it back on the
  selected button; Show brought it back. With our picker open it stayed hidden through the picker's
  own bindings, but unbound D-pad up/down still moved the AH's cursor and redrew it. Bags and a
  gamepad spell flyout were clean afterwards. In combat: untested.
- Flight map (2026-12-23, spec 039 probe, out of combat): a flight master opened `TaxiFrame`, not `FlightMapFrame`. With the map
  focused, `SetTargetButtonForFrame(TaxiFrame, TaxiButton<n>)` then `(TaxiFrame, nil)`, from a plain button's `OnClick`
  (override-bound D-pad up/down) or from `OnUpdate` as the map opened, put Blizzard's cursor on that point, and Blizzard drew its
  route and tooltip. A took the flight; landing and a mailbox were clean. Blizzard's own D-pad left/right kept working. With the
  cursor off the map, the call didn't move it. `TaxiNodeCost(n)` reads 0 for flights with 2 or more
  hops until `GetNumRoutes(n)` has been called; after it, all 9 prices were right. A on the current point gives only the red "You are
  already there!". Override-bound LB/RB worked with the map focused. Taking or freeing the D-pad only while no direction was held
  (`IsKeyDown`) left nothing moving. In combat: untested.

## Auction house
- Start and Select at the AH (2026-12-07, spec 028 probe, out of combat, Buy tab, controller focus):
  normally Select (`PADBACK`) takes controller focus away from the AH and Start (`PADFORWARD`) opens
  Blizzard's radial game menu. An addon `SetOverrideBindingClick` on either key reaches a plain
  insecure button and replaces that action. From that button's `OnClick`,
  `SmartNavigation:SetTargetButtonForFrame(AuctionHouseFrame, <button>)` then `(AuctionHouseFrame, nil)`
  (SecureHelper-wrapped) moved the D-pad cursor to the search box or Filter button. Then
  `SearchBox:SetFocus()` allowed typing and searching, results loading didn't pull the cursor back,
  and buying stayed clean.
- AH Sell tab placement (2026-12-07, spec 029 probe, out of combat, controller): from an insecure
  `OnClick` (override-bound Start), `AuctionHouseFrame:SetPostItem(C_Cursor.GetCursorItem())` then
  `ClearCursor()` placed a potion (whole stack as quantity) and a piece of gear in the Sell slot, with no
  failed-action or blocked-action messages. Then `SetTargetButtonForFrame(AuctionHouseFrame,
  <panel>.PriceInput.MoneyInputFrame.GoldBox)` and `(…, nil)` moved the D-pad cursor to the unit price
  box. Pressing Post and buying afterwards were **not** tested (the user accepted the risk).
  `C_AuctionHouse.IsSellItemValid(loc)` shows the client's red error ("You cannot sell a soulbound
  item.") by itself: its `displayError` argument defaults to true. Coming back to the AH from the bags
  with a trigger puts the D-pad cursor on the window's close X. Sofabound no longer places the item (spec
  034): `SetPostItem` is a likely second source of the mailbox popup below, so it only moves the cursor to
  the slot and the player presses A.
- Writing the AH quantity box (2026-12-12, spec 034 probe, out of combat, `issecurevariable`): `SetNumber`,
  `SetText` + `Insert`, and `SetQuantity` + the input-changed callback **all** leave addon marks. After
  `SetNumber` the marks appear once Blizzard's code reads the box (e.g. when the price changes), and the total
  stays stale until then. `Insert` does run Blizzard's input-changed callback, but still marked. With spec
  027's picker, a post and then the mailbox gave `ADDON_ACTION_FORBIDDEN`
  (`SetPreferredGamepadInteractTarget()`) blamed on Sofabound. So never write into these boxes: since spec
  034, Sofabound writes nothing into the AH panels.
- Tap and hold X at the AH (2026-12-12, spec 034 probe, out of combat, controller): setting a secure button's
  `type` and `clickbutton` from addon code **during** a press (`useOnKeyDown` false) and letting go pressed
  Blizzard's Buy, Buyout and Post buttons, with no marks and no popup at the mailbox afterwards.
  `SetTargetButtonForFrame` also reaches `ItemDisplay` (A then places the cursor item) and
  `QuantityInput.InputBox`. On gear, holding pressed nothing with no auction selected or on a tap; with an
  auction selected it opened Blizzard's buyout popup, which could be cancelled or accepted, with no marks.
- No mailbox popup without the writes (2026-12-12, spec 034 U5, two runs): after AH use with only the cursor
  jumps and the held X above, the mailbox open 25 s and 21 s, closed, then 4 s and 6 s of walking before
  `/reload`: no popup and no blocked action. Before, the popup came 23 s after opening and 1 s after
  closing. A longer walk is still to be tested (spec 034 AC10).
- Icons on the Buy dialog's buttons (2026-12-22, spec 036 D1, `/reload` first): plain, unprotected, mouse-off addon
  frames, made as children of Blizzard's Buy Now, Cancel and Okay buttons and anchored to their text, left buying
  clean. Buying and cancelling with A, B and the mouse worked, then a mailbox open about 30 seconds and about 10
  seconds of walking brought no failed-action message, blocked action or popup. Nothing was written to the buttons.
  Not tested: combat starting with the dialog open.
- Hold ring art (2026-12-12, spec 034 probe): `SetAtlas("gamepad-press&hold-loadBar")` with
  `SetRotation(math.pi)` and `SetRadialProgressBarPercent(p)` fills from the top on a plain addon texture.

## Mounts and emotes
- Mounts (2026-11-30, v0.9.0): casting a mount from a secure button isn't reliable. Summon Warhorse
  (mount 2923, spell 1279399), collected and usable, didn't summon from a ring with `type = "spell"`
  and either its spell ID or its name; why isn't known. Black Skeletal Horse (3038) did by name (its
  spell ID is untested). `C_MountJournal.SummonByID(2923)` summoned the Warhorse from chat, and from
  an insecure `PostClick` when a macro `/click` pressed the ring (whether there were errors wasn't
  reported). With the fix installed (no cast), `SummonByID` alone also dismounted out of combat;
  calling it in combat is untested. The global `Dismount()`, called in combat from the same
  `PostClick` (only for the mount with `isActive`), dismounted with no errors, first from a
  temporary hook, then with the finished fix (reported 2026-12-01). Jumping and abilities still
  worked in combat, and no blocked-action event was logged. So `isActive` can be read in combat.
- Blizzard's action bar shows the mount being ridden with a glowing icon that isn't greyed, in
  combat too. It matched `Interface\Icons\Spell_Nature_WispSplode` by eye (user's screenshot,
  2026-11-30), and the user says it looks right in the ring (2026-12-01); its ID is unconfirmed. In
  the export, Blizzard's button code gets its icon from `C_ActionBar.GetActionTexture`; what that
  returns for an active mount hasn't been printed.
- Emotes (2026-12-08, spec 030 probe): insecure `C_ChatInfo.PerformEmote(token)` from the `PostClick` of a
  `SecureActionButtonTemplate` button pressed by a macro `/click` played the emote out of **and in combat**
  (DANCE, CHEER, and the voice emote CHARGE), with no failed-action message, blocked-action event or Lua
  error. Blizzard's `EmoteList`, `TextEmoteSpeechList` and `EMOTEn_TOKEN` / `EMOTEn_CMD1` globals are
  readable by addons after login, and `SetTexture(3750314)` draws the radial's emote icon.
- Emotes with no button press (2026-12-27, spec 040, normal play): `C_ChatInfo.PerformEmote("THANK", name, true)` from a
  `UNIT_AURA` handler thanked players who buffed the user, in and out of their group, so `C_UnitAuras.GetAuraCasterGUID` gives
  the caster for both. Not reported: whether the caster was targeted, or what happens with someone else targeted. Untested
  in combat: the add-on skips it there. The same call from a `C_Timer` callback 2 seconds after the buff also thanked the player
  by name, with no error (2026-12-28, spec 046, out of combat). Untested: combat starting during the wait.
- Mounts in combat (2026-12-26, spec 044 F1): a mount reads as not usable in combat. A ring left open as combat ended kept the
  mount grey, so none of the events it redraws on brought the change. Reading `GetMountInfoByID` again every 0.2 s in the open
  ring fixed it, both when combat ends and when it starts, with no errors.

## Items, gear and keys
- Worn gear (2026-12-08, spec 031, out of combat): `GetInventoryItemID("player", 13)` returns the worn
  trinket's ID, `C_Item.GetItemSpell(id)` returns its use spell, and `C_Item.GetItemCount(id)` counts the
  worn item (1 with none in bags). A ring item slice (`type = "item"`, `item = "item:<id>"`) uses the
  **worn** on-use trinket. Picking the slice of a trinket that's in bags **equips** it, even on cooldown.
  In combat (spec 031 in-game test A1/A2), the worn trinket's slice used it by second tap and by flick,
  with no errors or blocked actions. Picking the slice of on-use gear in **bags** in combat gives
  Blizzard's red "You can't do that in combat" (A5; no other messages reported).
  `C_Item.GetItemInfoInstant(id)`'s 4th return is the equip location: `INVTYPE_TRINKET` for a trinket,
  `INVTYPE_NON_EQUIP_IGNORE` (not `""`) for the Hearthstone.
- Item data loading (2026-12-09, 032 F1 probe P1, out of combat, cold start, `/run`): an item not loaded
  yet gives **no name and no spell** (`C_Item.GetItemNameByID` and `C_Item.GetItemSpell` both nil). After
  `C_Item.RequestLoadItemDataByID` (and after a `/reload`), on-use items give both (Major Healing Potion,
  Noggenfogger Elixir) and a no-use item (Linen Cloth) gives a name and no spell. No on-use item ever
  gave a name without a spell. A bag item picked up onto the cursor without hovering it first was
  **already loaded** (`GetCursorInfo` item, name and spell at once). So "name known, no spell" means no
  use; a missing name means not loaded yet.
- Keys (2026-12-09, 032 F2 check C1, out of combat): a key picked up from the **keyring** gives `GetCursorInfo`
  `"item", <itemID>`, is loaded, and `C_Item.GetItemSpell` returns a **hidden** spell ("Opening", 3366) that its
  tooltip doesn't show. `select(6, C_Item.GetItemInfoInstant(id))` gives class 13 (Key). So "has an item spell"
  doesn't mean "has a use" for keys; check the class.

## Spell cooldowns in combat
- Cooldowns on addon frames (2026-12-26, spec 044, in combat, Ring and Flyout): handing the object from
  `C_Spell.GetSpellCooldownDuration(id)` unread to `Cooldown:SetCooldownFromDurationObject` shows the swipe.
  `isActive` and `isOnGCD` from `C_Spell.GetSpellCooldown` told a spell's own cooldown from the global one when the ring
  opened. Asking every 0.2 s in an open ring cleared the swipe and grey when the cooldown ended. No errors.
  It also cleared when the cooldown ended just after another cast (044 C4; ring style not reported).
