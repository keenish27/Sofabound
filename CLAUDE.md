# Sofabound

A World of Warcraft addon, written in Lua 5.1 (the WoW client's embedded Lua).

## Target client

- Client: **World of Warcraft: Forever** (Blizzard, launched 2026-11-04; original Azeroth, level 60)
- Interface version: **16001** (client 1.60.1). Confirm in game: `/dump select(4, GetBuildInfo())`
- Internal game type "Camelot". TOC suffix `_Camelot.toc` (alias `_Forever.toc`) if we ever ship multi-client.

Forever is built on the **modern Mainline (Midnight 12.x) client**, not Classic Era (11509).
Use modern-client APIs and docs, not Classic/vanilla addon guides.

### Confirmed in game
- AddOns folder (macOS default install): `/Applications/World of Warcraft/_forever_/Interface/AddOns/`
- Font object `GameFontNormalHuge` exists (spec 001).
- `C_AddOns.GetAddOnMetadata(addonName, "Version")` reads the TOC version (spec 003).
- `PLAYER_ENTERING_WORLD(isInitialLogin, isReloadingUi)` args behave as on retail (specs 001, 003).
- Secure-click buttons + `SetOverrideBindingClick` on gamepad bumpers work for addons (spec 004).
- Blizzard Settings API (`Settings.RegisterVerticalLayoutCategory` etc.) works for an
  Options → AddOns page (spec 005).
- `/console taintLog 1` produced **no** `taint.log` in `_forever_/Logs/` in two test sessions
  (specs 004, 005). Don't rely on it. Use "no Interface action failed / ADDON_ACTION_BLOCKED,
  no Lua errors" as the in-game taint signal.
- Restricted snippets: a frame handle passed as any argument other than `self` (e.g. to
  `RunAttribute`, `SecureHandlerExecute`) arrives as **nil**, silently (`scrub`,
  `RestrictedExecution.lua:96`). Pass numbers/strings and look frames up via framerefs (spec 008).
- From a snippet: `GetGamePadState()` stick `x`/`y` are readable for aiming, and
  `SetBindingClick(true, "PAD2", …)` overrides Blizzard's gamepad B while set (spec 008).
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
- **Open:** going to Options > AddOns > Sofabound in combat gives "Interface action failed because
  of an AddOn", with or without a ring dismount first. None of the four `ADDON_ACTION_*` and
  `MACRO_ACTION_*` blocked/forbidden events was logged (2026-12-01). Stack traces showed that
  Blizzard's setup for both **checkbox and button** rows calls `SmartNavigation_*` setters, which
  `SecureHelper.lua` refuses in combat. Removing "Edit rings" alone won't stop it. No fix has been
  chosen, and how well the page works with the controller in combat is untested.
- Macro conditions in `RegisterStateDriver` (2026-12-08, fix/ring-dead-target): a bare `[dead]` checks the
  **target**, so the ring block driver fired with a dead mob targeted after a kill. With
  `[@player,dead][vehicleui][petbattle]` rings open with a dead mob or dead friendly player targeted (seen by
  the user, out of combat). Closing on the player's death with that string is untested (risk accepted
  2026-12-08). Always give unit conditions an explicit `@unit` in drivers.
- "Interface action failed because of an AddOn" shows only **once per load** (export,
  `Blizzard_ChatFrameBase/Mainline/ChatFrameUtilOverrides.lua`), so not seeing it again proves
  nothing: `/reload` before each try. `SecureHelper.lua`, `SmartNavigation.lua` and
  `UIParentPanelManager.lua` print it **with no event**, so logging `ADDON_ACTION_BLOCKED` alone
  isn't enough.
- Blizzard's action bar shows the mount being ridden with a glowing icon that isn't greyed, in
  combat too. It matched `Interface\Icons\Spell_Nature_WispSplode` by eye (user's screenshot,
  2026-11-30), and the user says it looks right in the ring (2026-12-01); its ID is unconfirmed. In
  the export, Blizzard's button code gets its icon from `C_ActionBar.GetActionTexture`; what that
  returns for an active mount hasn't been printed.
- A macro `/click` on Blizzard's gamepad action bar fires once per tap with
  `ActionButtonUseKeyDown` = 1 (spec 008; the CVar off is untested).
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
- Gamepad buttons (2026-11-30, spec 023, out of combat): an addon `OnGamePadButtonDown` handler
  blocked jump and abilities even when it returned `true`, so never use one. Checking
  `IsKeyDown("PAD1")` and so on from `OnUpdate` noticed A, B, X, Y and the D-pad, also with LT held,
  and every button still worked. On 2026-12-02 (spec 025 probe, out of combat) it also read
  `PADLSHOULDER`, `PADRSHOULDER`, `PADLTRIGGER`, `PADRTRIGGER`, `PADLSTICK`, `PADRSTICK`,
  `PADFORWARD` and `PADBACK`: `true` on press, `false` on release, also with LT held.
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
- A Settings dropdown (`Settings.CreateDropdown`) on our options page: opening its list with A gave a
  failed-action message, and B then gave the blocked-action popup (2026-11-30, spec 023). Taint is
  likely, but the exact blocked call isn't confirmed. Don't use one there. Its arrows use the same
  dropdown.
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
- Changing Options > Gamepad > Enable Gamepad UI (Beta) reloads the whole UI. After the reload, our
  footer (`ControllerUI.IsGamepadStyle()`) is hidden with it off and shown with it on. It's the only way the
  user knows to switch modes, so switching with a window open is untested (2026-12-01, spec 024).
- Calling `GamepadActionBarEditFrame:BindMacro` from addon code **taints** Blizzard's gamepad
  action bar edit frame (spec 011, AC15): placing worked, but Escape afterwards gave "blocked
  from an action only available to the Blizzard UI". Never call, hook or name that frame.
- `SmartNavigation:SetScrollFrameForFrame(AuctionHouseFrame, <list>.ScrollBox)` called from addon
  code out of combat (2026-11-29, spec 021 spike) turned on Blizzard's right-stick scrolling for
  the AH. The camera stayed still, the D-pad stayed in step, and buying and Escape were clean, with
  no taint. It is wrapped by `SecureHelper:WrapFunction`
  (`Blizzard_GamepadSmartNavigation/SecureHelper.lua`), which runs an insecure call securely out of
  combat and refuses it in combat ("Interface action failed").
- `SetScrollFrameForFrame(CommunitiesFrame, <chat>.MessageFrame)` (a ScrollingMessageFrame) from
  addon code out of combat scrolled guild chat with the right stick, D-pad in step, no taint
  (spec 022). Registering a plain ScrollFrame (guild info text, MOTD) is still untested in game.
- `SmartNavigation:HideCursor(true)` and `SmartNavigation:ShowCursor(false)` (both
  `SecureHelper`-wrapped) from insecure `/run` and `C_Timer` callbacks, out of combat, AH open
  (2026-12-06, spec 027 F1 probe): no errors. Hide removed the yellow arrow and it stayed hidden (10 s,
  Buy tab updating) until a D-pad press or a focus change (e.g. opening chat) brought it back on the
  selected button; Show brought it back. With our picker open it stayed hidden through the picker's
  own bindings, but unbound D-pad up/down still moved the AH's cursor and redrew it. Bags and a
  gamepad spell flyout were clean afterwards. In combat: untested.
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
  with a trigger puts the D-pad cursor on the window's close X.
- Opening a Blizzard dropdown menu from addon code (`AuctionHouseFrame.SearchBar.FilterButton:OpenMenu()`,
  2026-12-07, spec 028 R3) gave "Interface action failed" and then a `ForceTaint_Strong` blocked-action
  popup while using the menu. Never open Blizzard menus from addon code: move the cursor to the
  button and let the player press A.
- Emotes (2026-12-08, spec 030 probe): insecure `C_ChatInfo.PerformEmote(token)` from the `PostClick` of a
  `SecureActionButtonTemplate` button pressed by a macro `/click` played the emote out of **and in combat**
  (DANCE, CHEER, and the voice emote CHARGE), with no failed-action message, blocked-action event or Lua
  error. Blizzard's `EmoteList`, `TextEmoteSpeechList` and `EMOTEn_TOKEN` / `EMOTEn_CMD1` globals are
  readable by addons after login, and `SetTexture(3750314)` draws the radial's emote icon.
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
- Red error text (2026-12-08, spec 032 R1, `/run`, out of and in combat):
  `UIErrorsFrame:AddExternalErrorMessage(text)` from addon code showed red text in the error area; a
  repeat flashed the same line instead of stacking; no Lua errors, failed-action messages or blocked
  actions, and abilities still cast afterwards.
- Gamepad action bar keys (2026-12-10, spec 033 probe P8-P11, out of combat): `GAMEPADACTIONBUTTON1..8`
  are `PADDLEFT`, `PADDUP`, `PADDRIGHT`, `PADDDOWN`, `PAD3`, `PAD4`, `PAD2`, `PAD1`. Addon
  `SetOverrideBindingClick` on those keys to plain insecure buttons caught every press with no trigger,
  LT, RT and LT+RT held; nothing cast, jumped or targeted. Blizzard's real bar still switched bars with
  the triggers, and the player's usual paging still worked. Reading
  `GamepadMainActionBarFrame.PageUnit:GetActiveBar():GetActionButtonByIndex(n):GetID()` and
  `PageUnit:GetCurrentPage()` gave the right storage slot (Top face buttons read 0) with no errors;
  casting in combat was clean afterwards.
- Moving bar actions from addon code (2026-12-10, spec 033 P12/P13): `PickupAction`, saving
  `GetCursorInfo()`, `ClearCursor`, then re-picking by type (`C_Spell.PickupSpell(info[4])`,
  `C_Item.PickupItem(info[2])`, `PickupMacro(info[2])`) and `PlaceAction` moved a spell, an item and a
  macro cleanly. A mount on the bar gives cursor type `mount` (mount ID, then a number), which
  Blizzard's edit frame can't re-pick either. In a `PLAYER_REGEN_DISABLED` handler `InCombatLockdown()`
  is still false, and re-pick + `PlaceAction` there worked.
- Scrolling a Blizzard ScrollBox from addon code (`SetScrollPercentage`) leaves smart navigation
  out of step: the D-pad cursor got stuck on a column header (spec 021, rev 1). Let Blizzard scroll.

## Unproven client behavior

The stubs can't show how the real client behaves. In spec 023, two of the problems found in the
in-game test came from client behavior nobody had tested before the build: a Settings dropdown
caused blocked-action messages, and the stick handler stopped the player walking. So
**test risky behavior in game before building anything that depends on it.**

- **What counts:** anything the design needs that isn't under "Confirmed in game", especially taint,
  controller input, secure frames and snippets, combat limits, and using Blizzard templates,
  settings controls or helpers in a new way. Reading the Blizzard export or passing unit tests
  doesn't prove it. Check that the confirmed case really matches: the same API, kind of frame, and
  combat state. Ordinary API use that's already confirmed doesn't need a test.
- **How to test:** make the smallest throwaway test: a chat command, or a small `SofaboundProbe`
  addon outside the repo. Write down the steps, what would count as a pass or fail, and how to remove
  it. Install it only when the user asks. Never commit it or put it in `Sofabound/`. Offer to
  remove it once the result is recorded.
- **Result:** record it in the spec, and add facts other specs will need to "Confirmed in game".
  If it fails, change the design. Only the user can accept an untested risk: record it with the date.
- **Found during a build or fix:** stop anything that depends on it and write the test. Other work
  can continue. Don't leave it for the final in-game test.

## Sensitive info

The repo goes to GitHub. Never commit anything that identifies the user or grants access:
usernames or home-folder paths (`/Users/<name>/...`), email addresses, account or character
names, Battle.net details, tokens, keys, or passwords. Standard install paths like the one
above are fine. If something sensitive is needed locally, put it in `CLAUDE.local.md`
(gitignored) and refer to it from committed files.

## Installing

Installing the addon for an in-game test:
- Only when the user asks.
- **Delete** the installed `Sofabound/` folder, then copy the repo's `Sofabound/` in.
  Never copy over it: files removed from the repo would linger and still load.
- Copy only the `Sofabound/` folder, not `tests/`, `docs/` or anything else.
- Also delete any older copy of this addon under its former folder name, so it does not load alongside.

### API notes (from beta-era fan guides, unverified — re-check if something fails)
- Use `C_` namespaces: `C_Spell.GetSpellInfo`, `C_Item.GetItemInfo`, etc. Old globals like
  `GetSpellInfo` / `GetItemInfo` are reported missing.
- `C_` data can return nil until cached: request it and wait for the load event.
- **Secret values**: some unit data (e.g. `UnitHealth`, sometimes names) is returned as a
  "secret" that addons can't do math/comparisons on. Guard with `issecretvalue()`; pass
  secrets straight to widgets (e.g. `StatusBar:SetValue`).
- **Combat log is restricted**: `COMBAT_LOG_EVENT_UNFILTERED` / `CombatLogGetCurrentEventInfo`
  reported unavailable. Don't design features that depend on it.
- Addon messages to other players are blocked inside instances; GUIDs are obfuscated.
- Don't branch on `WOW_PROJECT_ID` alone (value changed between builds).
- Lua 5.1 sandbox: no `require`, `dofile`, `loadfile`, `io`, `os`, `goto`, bitwise operators (use `bit.*`).
- Protected/secure frame changes must wait until out of combat; `pcall` doesn't help.

If an API's existence on Forever is uncertain, say so in the spec/task rather than guessing.

### Blizzard UI source (reference)
Blizzard's own interface code for Forever is exported at
`/Applications/World of Warcraft/_forever_/BlizzardInterfaceCode/Interface/AddOns/`
(via the console command `ExportInterfaceFiles code` at the login screen). Read it to
confirm frame names, mixins and behavior instead of guessing. Forever-specific overrides
live in each addon's `Camelot/` folder. It's reference only: **never copy Blizzard code
into this repo.** Re-export after game patches.

## README

- Each version gets a `## New in X.Y.Z` section near the top of `README.md`, newest first, written
  in the style already there. Specs that share a version each add a line to the same section.
- Also work new features into "What it does" and "Controller tips", so the README still describes
  them once their "New in" section is gone.
- Keep only the **3 most recent** "New in" sections. Adding a 4th removes the oldest. Before
  removing it, move anything still useful into "What it does" or the tips. Old notes stay in
  `CHANGELOG.md`.
- The CurseForge description isn't updated by the release (`.pkgmeta` ignores `README.md`): tell the
  user to paste README changes there by hand.

## Layout

```
Sofabound/            addon folder (copied into Interface/AddOns/)
  Sofabound.toc       metadata + file load order + SavedVariables
  *.lua
tests/                 busted unit tests; wow_stubs.lua fakes the WoW API
docs/specs/            NNN-slug.md   requirements (from /spec)
docs/tasks/            NNN-slug.md   task index and statuses (from task-planner)
                       NNN-slug/     one file per task or fix, plus its record
                       (specs up to 023 have one file for everything: leave them as they are)
docs/test-plans/       NNN-slug.md   manual in-game checklists and results
.claude/workflow/      rules shared by the skills: review loop, sessions and handoffs
.claude/scripts/       check.sh (lint + tests), snapshot.sh (ID for the current files)
.run-state/            where the current run is up to (gitignored, stays on this computer)
```

## Pipeline

The main session orchestrates; subagents can't call each other or talk to the user.
`/spec` covers step 1, `/build-ticket NNN` runs steps 2–4, and `/fix-results NNN <results>` fixes
what the in-game test finds. The last two use new sessions automatically and run unattended where they can
(add `attended` to turn that off). The details are in `.claude/workflow/review-rules.md` and
`.claude/workflow/sessions.md`. Read those only when running a skill that uses them.

**Cost rules:**
- **Test risky client behavior first** (see "Unproven client behavior").
- Start a **new Claude session for each spec**, and for each in-game issue or group of closely
  related ones. All state lives in files. During builds, also switch between tasks once a session is
  above about 150k tokens.
- **Don't return to a large session after a long break** (about an hour): its whole context gets
  cached again. Save the next step before a known wait, then continue in a new session.
- Use **new agents for each task**. Within a task, resume one only if it stopped less than 5 minutes
  ago or is known to be under about 80k tokens. Otherwise use a new agent of the same type, on the
  model that round calls for.
- **Limit test-only rounds:** once the addon code is approved, one fix pass and one targeted check.
  Continue only for a realistic bug or a specific safety rule the tests miss. **Any change under
  `Sofabound/` gets a full re-review**, except the release step's version edit.
- **Size tasks by how much agents must load**, aiming for under about 200k tokens each. Start agents
  with the sections they need, but let them read more.
- Run the full checks with `.claude/scripts/check.sh`: a short summary when everything passes, and
  the full log when it doesn't.
- Save cost with less repeated work, **not weaker models or reviews**.
- **Security review on `Sensitive: yes` tasks, and whenever something security-relevant is found.**
  **Design review on `UI: yes` tasks.** Everything gets a code review.
- Coders check test stubs against the Blizzard export before handing in.

1. **/spec** (skill, main session) — interviews the user, writes `docs/specs/NNN-*.md`, and has
   risky client behavior tested before approval. For a **major UI change** (new or reworked window,
   frame, ring art, picker, options control, footer or focus behavior) it first runs
   **ui-designer** (consult) to write the spec's `## Design` section in Blizzard's Forever style,
   so anything the design adds is in the in-game tests.
2. **task-planner** — spec → a task index and one file per task.
3. For each task, one at a time in dependency order:
   1. **lua-coder** — implements the task + unit tests.
   2. **code-reviewer** (always), **security-reviewer** (`Sensitive: yes` tasks, or if
      something security-relevant is found) and **ui-designer** (review, `UI: yes` tasks): run in
      parallel, read-only, new agents per task.
   3. If any reviewer requests changes → back to **lua-coder** with the findings. At most 3 review rounds
      in total, then the task is blocked and needs the user.
4. **addon-tester** — verifies the whole spec's acceptance criteria, writes the manual
   in-game test plan.
5. User runs the manual test plan in game and reports **all the results together** with
   `/fix-results NNN <results>`, in a new session. Each issue or related group gets its own session.

## Branches

Never build on `main`. Lowercase, hyphen-separated: `<prefix>/<short-name>`.

| Prefix | Use for | Example |
|---|---|---|
| `spec/` | anything built from a spec — use the spec file's name exactly | `spec/001-bag-sorter` |
| `chore/` | setup, tooling, config, agent/skill changes | `chore/luacheck-rules` |
| `fix/` | a bug fix too small for a spec | `fix/slash-help-sorting` |
| `docs/` | documentation only | `docs/install-guide` |
| `refactor/` | restructuring with no behavior change | `refactor/event-dispatch` |
| `wip/` | unfinished work a run set aside; never merged as is | `wip/024-t3` |

## Commits

- Commit or push only when the user asks, **except** at the points their skills define:
  - `/build-ticket` may commit to its own `spec/NNN-*` branch (task plan, each task that passes
    review, statuses, release, final verification).
  - `/fix-results` may commit in-game results, statuses, and each fix that passes review and all checks,
    to its `spec/NNN-*` or `fix/NNN-*` branch.
  - Either may commit a stopped item's unfinished changes to a new `wip/NNN-*` branch.
  - Neither ever commits to `main`, pushes, merges, or discards or stashes changes. They install the
    addon only when the user asks.
- Commit messages on those branches start with `[NNN]`, `[NNN Tn]` or `[NNN Fn]`, e.g.
  `[001 T2] Show welcome text on initial login`. Find a task's commit with
  `git log --grep '\[001 T2\]'`.
- Each completed task or fix gets a short **record** in its own file, e.g.
  `docs/tasks/024-slug/T2-record.md`, committed together with its code. The format is in
  `.claude/workflow/review-rules.md`.

## Conventions

- One addon namespace: `local addonName, ns = ...` at the top of every file. No other globals,
  except frame names that must be global for a WoW API to work (e.g. `SetOverrideBindingClick`
  targets buttons by name). Those must start with `Sofabound`
  (e.g. `SofaboundTabIndicators_AuctionHouseLeft`, spec 004).
- Never write into Blizzard's shared controller state (`GamepadMode` binding groups, the
  binding manager, Blizzard UI templates that do so). Taint there spreads to Blizzard's own
  controller UI (spec 004).
- Exception: Blizzard's **SecureHelper-wrapped** smart-navigation helpers may be called from
  addon code, **out of combat only**. These are `SmartNavigation` methods wrapped with
  `SecureHelper:WrapFunction` (e.g. `SetScrollFrameForFrame`) and `SmartNavigation_*` setters that
  write through `SecureHelper:SetSecureValue`. Check the wrapper in the export before using one.
  Whitelist each one used in `tests/static_spec.lua`'s smart-navigation check, which bans every
  other use. Still banned: unwrapped `SmartNavigation` methods (e.g. `SelectButton`), direct writes
  to its fields, `GamepadMode` binding groups, the binding manager, and unwrapped shared frames
  such as `GamepadScrollBarHint`.
- SavedVariables: `SofaboundDB` (account) / `SofaboundCharDB` (per character), defaults merged on `ADDON_LOADED`.
- Pure logic in modules that don't call WoW APIs, so it's unit-testable.
- Modules hook in via `ns.OnInitialize(fn)`, `ns.RegisterEvent(event, fn)`,
  `ns.RegisterSlashCommand(name, fn, help)` and `ns.Print(msg)` (see `Sofabound/Core.lua`), plus
  `ns.OnBeforeMerge(fn)`, which runs on the raw `SofaboundDB` before defaults are merged, for one-time upgrades.

## Tooling

Installed in `~/.luarocks/bin` (not on PATH — use the full path), running on LuaJIT
(Lua 5.1-compatible; Homebrew no longer ships plain 5.1). Run from the repo root:

- Lint: `~/.luarocks/bin/luacheck Sofabound tests`
- Tests: `~/.luarocks/bin/busted` (add a file, e.g. `tests/ring_spec.lua`, to run only that one)
- **Both, before finishing anything:** `.claude/scripts/check.sh` (about 80 seconds). Exit 0 means
  verified, 1 means something failed, and 2 means everything passed but some tests are pending.

`.luacheckrc` whitelists the WoW globals the addon may read. A new API must be added
there deliberately; an unknown global is a lint error (catches typos and removed APIs).
`tests/wow_stubs.lua` fakes the client; `wow.LoadAddon()` loads files in TOC order and
`wow.FireEvent(...)` drives events. LuaJIT accepts some things the WoW client doesn't
(e.g. `goto`), so passing tests doesn't prove client compatibility.

Tests that need Blizzard's real gamepad components load them at test time from the local
Blizzard UI export (`wow.InstallGamepadUI()`). The folder comes from `SOFABOUND_BLIZZARD_UI`
or defaults to the standard install path above. Without the export those tests show as
**pending**, not failed. A task only counts as verified when busted runs with the
export and reports **0 pending**. Wrap only the tests that truly need the real components,
so pure-logic and "component missing" tests still run without it.
