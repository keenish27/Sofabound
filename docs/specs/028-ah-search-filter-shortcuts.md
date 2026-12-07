# 028: Select and Start jump to the AH search box and Filter button

Status: Passed in game (2026-12-07, accepted by the user; built and approved 2026-12-07)
Client: 16001
Version bump: none (folded into the untagged 0.9.3: no TOC change, the 0.9.3 CHANGELOG entry and
README "New in 0.9.3" get a line; user decision 2026-12-07)

## Goal
With a controller on the Auction House Buy tab, the player reaches the search box and the Filter
menu with one button press instead of walking the D-pad cursor there. This works the way Blizzard's
professions window and spellbook already do: **Select** starts a search and **Start** goes to Filter
(Blizzard opens the menu outright; here the cursor lands on the button and A opens it, because opening
it from addon code failed probe R3).

## User stories
- As a controller player browsing the Buy tab, I press Select, the cursor jumps to the search box
  and I can type straight away.
- As a controller player, I press Start, the cursor jumps to the Filter button, and A opens
  Blizzard's Filter menu so I can change the filters and go back to the results.
- As a controller player, I see the Select and Start icons beside the search box and Filter, so I
  know the shortcuts exist.

## Behavior

Blizzard's own version, for reference (read only, never copied): `ProfessionsMixin:
SetUpGamepadCraftingPageFooter` (`Blizzard_Professions/Blizzard_ProfessionsFrame.lua`) binds
`GAMEPAD_MENU_LEFT` (`PADBACK`, Select) to select the search box and `SetFocus()` it, and
`GAMEPAD_MENU_RIGHT` (`PADFORWARD`, Start) to open the filter dropdown. Its icons are
`InputIconTextureFrameTemplate` frames beside each control. Blizzard's AH has no such bindings.

1. **When it's active.** The shortcuts are live only while **all** of these hold:
   - the setting (Behavior 6) is on, and `ControllerUI.IsGamepadStyle()` is true;
   - the AH is open with controller focus (`TabSwitch.IsControllerFocused("AuctionHouse")`);
   - `AuctionHouseFrame.SearchBar` is shown (it's shown only on the Buy tab, for both the browse
     results and an item's buy panel);
   - out of combat;
   - none of these is up: Blizzard's AH Buy dialog or any AH static popup (the same read-only checks
     `AHQuantityPicker.lua` already uses), Sofabound's buy confirmation (spec 006), the quantity
     picker (specs 020/027, `ns.QuantityPicker`, for any caller), or the ring editor.
   When any of these stops holding, the bindings are cleared and the icons hidden. When they all
   hold again, they come back (the same event-and-poll approach as `AHQuantityPicker.lua`).
2. **Select (`PADBACK`) goes to the search box.** The D-pad cursor moves to
   `AuctionHouseFrame.SearchBar.SearchBox`, and the box takes keyboard focus so the player can type
   at once (however the client lets a controller player type into a focused box, the same as
   pressing A on it today). Searching, leaving the box and moving on with the D-pad work exactly as
   they do after pressing A on the box. If the cursor is already on the search box (read with the
   allowed `SmartNavigation:GetCurrentButton()`), Select does nothing and its icon is hidden, as in
   professions.
   - Moving the cursor: `SmartNavigation:SetTargetButtonForFrame(AuctionHouseFrame, SearchBox)`
     (SecureHelper-wrapped, out of combat only), then immediately
     `SetTargetButtonForFrame(AuctionHouseFrame, nil)`, so Blizzard doesn't keep pulling the cursor
     back to the box on later refreshes. The unwrapped `SelectButton` that Blizzard's own code uses
     stays banned. Subject to probe R2.
3. **Start (`PADFORWARD`) moves the cursor to Filter.** The D-pad cursor moves to
   `AuctionHouseFrame.SearchBar.FilterButton` (the same two `SetTargetButtonForFrame` calls as
   Behavior 2, with `FilterButton`), and the player presses A to open the menu with Blizzard's own
   handling. If the cursor is already on the Filter button, Start does nothing and its icon is
   hidden, as with Select. Probe R4 passed.
   - Opening the menu directly (`FilterButton:OpenMenu()` from addon code, the user's first choice)
     **failed** probe R3 (2026-12-07): "Interface action failed because of an AddOn" on the press and
     a `ForceTaint_Strong` blocked-action popup when using the menu. It must never be called. The
     user had agreed to this fallback beforehand (2026-12-07).
4. **What Select and Start normally do.** While the shortcuts are live, they replace what those two
   buttons do with the AH focused (probe R1, 2026-12-07): Select takes controller focus away from the
   AH window, and Start opens Blizzard's radial game menu with the AH staying open. Professions
   replaces them the same way. B still backs out and closes the AH as usual. Once the
   shortcuts are no longer live, Select and Start go back to normal at once.
5. **Icons.** Two plain key icons made with the existing `ControllerUI` key-icon helper (unprotected,
   mouse-disabled, Blizzard's input icon atlases via the read-only lookup, as in specs 004 and 007):
   - the Select icon just right of the search box (its `LEFT` on the box's `RIGHT`, about 4 px gap),
     in the free space between the box and Filter;
   - the Start icon just left of the Filter button (its `RIGHT` on the button's `LEFT`, about 2 px
     gap), where professions puts it.
   They show only while the shortcuts are live, and they never cover the Favorites, search box,
   Filter, its red clear-filters X or Search buttons. If the final in-game test finds them crowded,
   adjusting the offsets is a fix, not a design change. No footer prompt: Blizzard's professions
   doesn't add these to its footer either, and the AH buy prompt footer (spec 007) stays as it is.
6. **Setting.** One new checkbox on Sofabound's Options page in the Auction House group, next to the
   buy-confirmation and quantity checkboxes: **"Search and Filter shortcuts"**, with a tooltip like
   "With a controller on the Auction House Buy tab, Select jumps to the search box and Start goes
   to Filter." Default **on**. It follows the same pattern as the quantity picker's checkbox (spec 020):
   a boolean in `SofaboundDB`, defaults merged on `ADDON_LOADED`, turning it off clears the bindings
   and icons at once.
7. **Bindings.** `SetOverrideBindingClick` on this feature's own private owner frame (separate from
   TabSwitch's, AHBuyConfirm's, AHQuantityPicker's, QuantityPicker's and the ring editor's) for
   `PADBACK` and `PADFORWARD`, each bound to its own plain **insecure** 1×1 button (global names start
   with `Sofabound`, e.g. `SofaboundAHSearch_Select` and `SofaboundAHSearch_Start`) that presses no
   Blizzard button. Each acts on the key's press. Bound and cleared only out of combat;
   `PLAYER_REGEN_DISABLED` clears them before lockdown (as `AHQuantityPicker.lua` does with X).
   Nothing is written into Blizzard's shared controller state (`GamepadMode` binding groups, the
   binding manager, Blizzard's prompted-binding or footer code).

## Data & SavedVariables
- `SofaboundDB`: one new boolean for the setting (name chosen by the planner, following the existing
  AH setting keys), default `true`. Existing saved data needs no upgrade. A missing key gets the
  default from the merge.
- Nothing per character.

## Events / APIs involved
- `SetOverrideBindingClick`, `ClearOverrideBindings`, `CreateFrame`, `InCombatLockdown`,
  `PLAYER_REGEN_DISABLED` / `PLAYER_REGEN_ENABLED` (all already used and whitelisted).
- `SmartNavigation:SetTargetButtonForFrame` (**new**, SecureHelper-wrapped,
  `Blizzard_GamepadSmartNavigation/SmartNavigation.lua:1004-1015`): must be added to
  `tests/static_spec.lua`'s smart-navigation whitelist, as a bare statement with exactly these
  arguments (the AH frame and the search box, the Filter button or nil).
- `SmartNavigation:GetCurrentButton()` (already allowed, read only).
- `EditBox:SetFocus()` on `AuctionHouseFrame.SearchBar.SearchBox`.
- **Not used:** `DropdownButtonMixin:OpenMenu()` on the Filter button. It failed R3 (taint). The menu
  opens on mouse **down** (`OnMouseDown_Intrinsic`, `Blizzard_Menu/DropdownButton.lua:100`), so a
  secure `type = "click"` button can't open it either. The player opens it with A.
- `HookScript("OnShow"/"OnHide")` on `AuctionHouseFrame.SearchBar` to re-evaluate (post-hook only).
- `ControllerUI` key icons, `TabSwitch.IsControllerFocused`, and the AH popup and dialog reads
  `AHQuantityPicker.lua` already does.

## Combat & taint considerations
- Out of combat only. `SetTargetButtonForFrame` is refused in combat by `SecureHelper`, and the
  override bindings must change out of combat. In combat, nothing is bound, the icons are hidden,
  and Select and Start behave normally.
- Taint: the two press handlers run insecure code (`SetTargetButtonForFrame` runs securely inside
  its wrapper out of combat, but `SetFocus` runs insecurely). Searching (`OnEnterPressed` → browse
  query), filters opened with A, and buying afterwards must stay clean. Probes R2 and R4 passed, and
  AC7 checks it again in the final test.
- Never call `Click()` on a Blizzard frame, never call `OpenMenu`, `SetMenuOpen` or any other method
  that opens a Blizzard menu (R3 failed: taint), never call unwrapped `SmartNavigation` methods
  (`SelectButton`), never assign fields on Blizzard frames, and never use `InputIconTextureFrameTemplate`
  or Blizzard's prompted-binding or footer code.

## Unproven client behavior
| Behavior the design needs | Why it's uncertain | Smallest in-game test (pass/fail) | Result |
|---|---|---|---|
| R1: An addon override binding on `PADBACK` / `PADFORWARD` gets the press while the AH has controller focus, and stops Blizzard's normal action for those buttons | Only the bumpers (spec 004) and face/D-pad keys are confirmed. Start/Select may be held by Blizzard's gamepad mode at a higher priority | Probe below: press Select and Start with the AH focused on the Buy tab. **Pass:** chat prints `probe Back` / `probe Forward`, and nothing else happens (e.g. no game menu). **Fail:** no print, or Blizzard's action also happens. Also note what each button does **before** the probe is installed | passed (2026-12-07, user): Select printed `probe Back`, Start printed `probe Forward`, and neither did its normal action. Start's "Interface action failed" came from `OpenMenu` (R3): with R4's handler on the same binding, Start was clean. Before the probe, Select took focus away from the AH window and Start opened Blizzard's radial menu |
| R2: `SetTargetButtonForFrame(AuctionHouseFrame, SearchBox)` then `(…, nil)` from insecure code moves the D-pad cursor to the search box, and `SetFocus()` lets you type and search. Afterwards the D-pad works from there, results loading doesn't pull the cursor back to the box, and buying is clean | `SetTargetButtonForFrame` is untested from addon code. `SetFocus` from insecure code before a browse query is untested | Probe below: press Select, type a search, run it, move the cursor into the results with the D-pad, wait for them to load, buy one cheap item with Blizzard's Buy flow, then press B or Escape to close the AH. **Pass:** each step works, with no "Interface action failed", blocked-action popup or Lua error. **Fail:** any of those, or the cursor doesn't move or jumps back | passed (2026-12-07, user: all steps worked) |
| R3: The Filter menu opened by insecure `FilterButton:OpenMenu()` is navigable with the D-pad. Toggling a filter, closing with B, searching and buying afterwards are clean | A Settings dropdown on our page gave a failed-action message when opened (spec 023), and how smart navigation takes over a menu opened from addon code is untested | Probe below: press Start, move through the menu, toggle a filter on and off, close it with B, run a search and buy one cheap item. **Pass:** all work, with no errors or blocked actions. **Fail:** any error, the cursor not entering the menu, or a filter not toggling | failed (2026-12-07, user): "Interface action failed because of an AddOn" on Start, then a `*** ForceTaint_Strong *** has been blocked from an action only available to the Blizzard UI` popup, so the step couldn't be finished. Design changed to R4's fallback (Behavior 3) |
| R4 (only if R3 fails): `SetTargetButtonForFrame(AuctionHouseFrame, FilterButton)` then `(…, nil)` moves the cursor to Filter, and A then opens it cleanly | Same as R2, for the fallback | Fallback probe line below, then press Start, then A. **Pass:** the cursor lands on Filter, A opens the menu, and there are no errors | passed (2026-12-07, user) |

Probe (chat; nothing installed). `/reload` first, so the once-per-load failure message can show.
Type each line into chat with the keyboard, then focus the AH with the controller:

1. `/run SBP=function(_,k) print("probe",k) local a=AuctionHouseFrame local s,n=a.SearchBar,SmartNavigation if k=="Back" then n:SetTargetButtonForFrame(a,s.SearchBox) n:SetTargetButtonForFrame(a) s.SearchBox:SetFocus() else s.FilterButton:OpenMenu() end end`
2. `/run local b=CreateFrame("Button","SofaboundProbeMenuKey",UIParent) b:RegisterForClicks("AnyDown") b:SetScript("OnClick",SBP) SetOverrideBindingClick(b,true,"PADBACK",b:GetName(),"Back") SetOverrideBindingClick(b,true,"PADFORWARD",b:GetName(),"Forward")`
3. Fallback for R4 only: `/run SofaboundProbeMenuKey:SetScript("OnClick",function() local a=AuctionHouseFrame SmartNavigation:SetTargetButtonForFrame(a,a.SearchBar.FilterButton) SmartNavigation:SetTargetButtonForFrame(a,nil) end)`

Remove: `/reload` (it drops the override bindings, the button's script and the `SBP` global).
These bindings are global, so close the AH and `/reload` before doing anything else with the
controller.

## Addon communication
None.

## Edge cases
- **Login and `/reload` with the AH closed:** nothing is bound until the conditions hold.
- **Switching tabs:** going to Sell or Auctions hides the search bar, which clears the bindings and
  icons. Coming back restores them.
- **Mouse or keyboard use:** with gamepad style off, nothing is bound or shown.
  `TabSwitch.IsControllerFocused` already handles the controller/mouse switch.
- **The cursor already on the search box:** Select does nothing and its icon is hidden (Behavior 2).
- **Typing in the search box:** pressing Select or Start while typing behaves as the client does
  (our binding is still set). The coder must check in the export whether a focused edit box gets
  `PADBACK`/`PADFORWARD` first. If our handler runs, Select does nothing (the cursor is on the box)
  and Start moves the cursor to Filter.
- **The cursor already on the Filter button:** Start does nothing and its icon is hidden (Behavior 3).
- **Filter menu open:** Blizzard's menu takes controller focus from the AH, so the shortcuts are
  not live (Behavior 1) and both icons hide. Select and Start do their normal Blizzard actions: Start
  opens the radial game menu and Select takes focus away, as in Blizzard's professions window. The
  user chose this on 2026-12-07 (F1) over keeping the keys inert. It was seen in game that day with
  no errors.
- **Getting to the bags:** Select no longer takes focus away from the AH, but nothing is lost:
  with the bags open, RT moves the cursor back and forth between the AH and the bags (seen by the
  user, 2026-12-07). Blizzard opens all bags when the AH opens (`OpenAllBags`,
  `Blizzard_AuctionHouseFrame.lua`). Bag addons can stop that: with Baganator, its own "auto open"
  setting for the AH brings it back. Sofabound doesn't open bags itself.
- **Entering combat at the AH:** the bindings are cleared and the icons hidden. They come back after
  combat if the conditions still hold.
- **Ring opened at the AH:** the ring's own bindings don't use `PADBACK`/`PADFORWARD`, so there's no
  conflict.
- **Locales:** no text is matched. The setting label and tooltip are English like the other
  Sofabound settings.
- **The AH addon not loaded yet** (`AuctionHouseFrame` nil until first opened): hook on its load, as
  the other AH modules do.

## Out of scope
- The Sell and Auctions tabs, and any other window (bags, professions, etc.).
- Changing Blizzard's AH footer, or adding Select or Start to Sofabound's buy prompt footer.
- Custom key choices: it's always Select and Start.
- Combat use.
- Opening the Favorites list or pressing Search with a button.

## Acceptance criteria
- [ ] AC1: Unit test. With the setting on, gamepad style, AH controller focus, the search bar shown,
  out of combat and no blocking popup, dialog, picker or editor, `PADBACK` and `PADFORWARD` are
  override-bound on the feature's own owner to its two `Sofabound`-named buttons. Remove any one
  condition and they're cleared (each condition tested).
- [ ] AC2: Unit test. Pressing the Select button calls `SetTargetButtonForFrame(AuctionHouseFrame,
  SearchBox)`, then `SetTargetButtonForFrame(AuctionHouseFrame, nil)`, then `SearchBox:SetFocus()`,
  in that order. With the cursor already on the box, it does none of them.
- [ ] AC3: Unit test. Pressing the Start button calls `SetTargetButtonForFrame(AuctionHouseFrame,
  FilterButton)`, then `SetTargetButtonForFrame(AuctionHouseFrame, nil)`, and never `OpenMenu`,
  `SetMenuOpen` or `Click`. With the cursor already on the Filter button, it does neither call. A
  static test bans `OpenMenu`/`SetMenuOpen` in `Sofabound/`.
- [ ] AC4: Unit test. The two icons are shown exactly while the bindings are live, anchored as
  Behavior 5 describes. The Select icon is also hidden while the cursor is on the search box, and the Start icon while
  it's on the Filter button.
- [ ] AC5: Unit test. The checkbox exists in the AH group, defaults to on, and is saved in
  `SofaboundDB`. Turning it off clears the bindings and hides the icons at once.
- [ ] AC6: Unit and static tests. `PLAYER_REGEN_DISABLED` clears the bindings, and nothing binds in
  combat. `tests/static_spec.lua` allows `SetTargetButtonForFrame` only in the form this spec names,
  and still bans `SelectButton` and every other unwrapped use.
- [ ] AC7: In game. On the Buy tab with a controller, Select puts the cursor in the search box ready
  to type. Typing and searching work. Start puts the cursor on Filter, A opens the menu, which can be
  navigated and toggled, and B closes it. Buying afterwards works, and Escape closes the AH. Throughout there's no "Interface
  action failed", no blocked-action popup and no Lua error (`/reload` before the run).
- [ ] AC8: In game. The icons show beside the search box and Filter, Blizzard-style, without
  covering any control. They disappear on the Sell tab, with the mouse, with the setting off, and
  while the quantity picker or Blizzard's Buy dialog is up. Select and Start behave normally again
  in each of those cases.
- [ ] AC9: In game. Turning the setting off in Options > AddOns > Sofabound stops both shortcuts
  without a reload.
- [ ] AC10: The 0.9.3 CHANGELOG entry and README "New in 0.9.3" get a line for this feature. The TOC
  version stays 0.9.3.

## Open questions
- Whether a focused edit box swallows `PADBACK`/`PADFORWARD` (see Edge cases; check in the export
  during the build).
