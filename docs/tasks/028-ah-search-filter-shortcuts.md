# Tasks for 028: Select and Start jump to the AH search box and Filter button
Spec: docs/specs/028-ah-search-filter-shortcuts.md

| Task | Title | Depends on | Sensitive | Status |
|---|---|---|---|---|
| T1 | Add the AHSearchShortcuts module (conditions, Select/Start bindings, cursor moves, icons, combat) | none | yes | done |
| T2 | Add the "Search and Filter shortcuts" checkbox and the 0.9.3 notes | T1 | yes | todo |

T1 adds `AHSearchShortcuts.lua` to the TOC with its saved setting (default on, merged from
`ns.DB_DEFAULTS`), fully tested. After T1 the feature works with the default; the only way to turn it
off is editing SavedVariables. T2 adds the Options checkbox and the docs lines. The addon loads and
works after each task.

Why T1 isn't split: the bindings, the cursor moves and the icons all follow one "live" state from one
`Evaluate`. Taking out the icons (about 40 lines) would mean reviewing the same state code twice. T1
will be a little over 200 lines of addon code, most of it the header comment the codebase's AH modules
carry. Its reading is about 37k tokens.

The version stays 0.9.3 (spec: "Version bump: none"). No task touches the TOC's version. T2 adds a
line to the existing 0.9.3 entry in `CHANGELOG.md` and to the README's "New in 0.9.3". There is no
release task.

## Shared decisions
These are design choices within the spec, which always comes first. Names are fixed unless a task
says otherwise.

### Where the code lives
- **`Sofabound/AHSearchShortcuts.lua`** (new, T1): `ns.AHSearchShortcuts`. In the TOC right after
  `StickScrollWindows.lua` and before `CameraHold.xml`. Existing TOC tests pin
  `AHQuantityPicker.lua` right before `StickScroll.lua` and `StickScrollWindows.lua` right after
  `StickScroll.lua`, so it can't go between them. It loads after `ControllerUI`, `TabSwitch`,
  `AHBuyConfirm`, `QuantityPicker`, `AHQuantityPicker` and `StickScroll`, and before `RingEditor` and
  `Settings`. Every other module is looked up through `ns` **at call time**.
- Public functions: `IsEnabled()`, `SettingsChanged()`, `GetStatus()` (nil / "done" / "skipped"),
  `IsLive()` (the bindings are meant to be set), and test helpers `GetIcons()` (select, start) and
  `GetOwner()`. T2 uses only `SettingsChanged`.

### Names
- Saved setting: `SofaboundDB.ahSearchShortcuts = { enabled = true }`
  (`ns.DB_DEFAULTS.ahSearchShortcuts`), the same shape as `ahBuyConfirm` and `ahQuantityPicker`. Read
  from `ns.db` at call time, never cached or replaced (the Settings page holds the table). A missing
  table or a non-false value counts as on. No upgrade code.
- Settings variable (T2): `SOFABOUND_AHSEARCHSHORTCUTS_ENABLED`, label "Search and Filter shortcuts".
- Press buttons: `SofaboundAHSearch_Select` (`PADBACK`) and `SofaboundAHSearch_Start`
  (`PADFORWARD`): plain insecure 1×1 `Button`s, alpha 0, mouse disabled,
  `RegisterForClicks("AnyDown")` only (the spec's "acts on the key's press"; the R1 probe used
  `AnyDown`).
- Binding owner: a new private unnamed frame, separate from every other feature's.
- Icons: `SofaboundAHSearch_SelectIcon` and `SofaboundAHSearch_StartIcon`.

### When it's live
Live only when **all** hold (spec Behavior 1), read at call time:
1. `IsEnabled()` and `ns.ControllerUI.IsGamepadStyle()`;
2. `ns.TabSwitch.IsControllerFocused("AuctionHouse")` (under `pcall`; missing counts as false);
3. `AuctionHouseFrame.SearchBar:IsVisible()`;
4. out of combat (a `combat` flag between `PLAYER_REGEN_DISABLED`/`ENABLED`, or `InCombatLockdown()`);
5. nothing blocking: Blizzard's Buy dialog visible (`AuctionHouseFrame.BuyDialog`, read directly or
   through `ns.AHBuyConfirm.IsDialogVisible()`; this also covers Sofabound's buy confirmation, which
   is only a footer on that dialog); any name in `AUCTION_HOUSE_STATIC_POPUPS` shown per
   `StaticPopup_Visible`, or `AuctionHouseMultisellProgressFrame` shown (copy `AHQuantityPicker.lua`'s
   `PopupShown` rules: a missing or failing read counts as shown); `ns.QuantityPicker.IsOpen()` true
   (any caller); `ns.RingEditor.IsShown()` true.
Order the reads cheapest first and stop at the first that fails, so the popup reads only run when
everything else allows the shortcuts.

### Re-evaluating (event and poll, as `AHQuantityPicker.lua`)
- One `Evaluate(fromPoll)` is the only function that binds, unbinds, shows or hides.
- Event-driven: `HookScript("OnShow"/"OnHide")` post-hooks on `AuctionHouseFrame.SearchBar` and on
  `AuctionHouseFrame.BuyDialog` (each only re-evaluates); `EventRegistry` `"Gamepad.RefreshFrameFocus"`
  with a private owner; `GAME_PAD_ACTIVE_CHANGED`; `INPUT_DEVICE_INTERFACE_TRANSITION` under `pcall`;
  `PLAYER_REGEN_ENABLED`.
- Poll (`OnUpdate`, every 0.2 s): runs while the search bar is visible and the setting is on, out of
  combat, whether or not the shortcuts are live, because popups, the quantity picker, the ring editor
  and the controller cursor (for the icons) change without an event. Stopped otherwise.
- From the poll, bindings are re-set only when another owner took the key
  (`GetBindingAction(key, true)` isn't our `CLICK <name>:LeftButton`; without `GetBindingAction`,
  assume we still own it), as `AHQuantityPicker.lua`'s `OwnsX`.

### Bindings and presses
- `SetOverrideBindingClick(owner, true, "PADBACK", "SofaboundAHSearch_Select", "LeftButton")` and the
  same for `PADFORWARD`/`SofaboundAHSearch_Start`; cleared with `ClearOverrideBindings(owner)`. Only out
  of combat. Nothing else is bound by this module.
- Each press handler re-checks: setup done, out of combat, and the live state (read now). If not live:
  nothing.
- **Select:** if the cursor is on `SearchBar.SearchBox`, nothing. Else, in this order:
  `SmartNavigation:SetTargetButtonForFrame(ah, bar.SearchBox)`, then
  `SmartNavigation:SetTargetButtonForFrame(ah, nil)`, then `bar.SearchBox:SetFocus()`.
- **Start:** if the cursor is on `SearchBar.FilterButton`, nothing. Else
  `SmartNavigation:SetTargetButtonForFrame(ah, bar.FilterButton)`, then
  `SmartNavigation:SetTargetButtonForFrame(ah, nil)`. Nothing else: never `OpenMenu`, `SetMenuOpen`,
  `Click`, `MouseDown`/`MouseUp` or any other way of opening the menu (R3 failed: taint).
- Each `SetTargetButtonForFrame` line is a **bare statement alone on its line** with exactly those
  arguments (`ah` is the local holding `AuctionHouseFrame`, `bar` the local holding its `SearchBar`),
  each run under `pcall` through a small local wrapper function (as `StickScroll.lua`'s `Register`), so a
  missing `SmartNavigation` raises nothing. The static check allows exactly these three lines in this
  file (see "Static checks").
- Never call `ClearFocus` or any other method on the search box but `SetFocus`, and nothing on the
  Filter button. Never assign fields on Blizzard frames.

### Reading the cursor
- Use `ns.StickScroll.CurrentButton()` (spec 021's allowed, `pcall`-wrapped
  `SmartNavigation:GetCurrentButton()` read) at call time. This keeps `GetCurrentButton` allowed only
  in `StickScroll.lua`; the new file doesn't name that method. Without `ns.StickScroll` or with a nil
  result, the cursor counts as on neither control (the icons show and the presses act; a repeat
  target is harmless).
- Blizzard's `SelectButton` stores the button it was given as `currentButton`
  (`SmartNavigation.lua:649-693`), and professions compares it with its search box the same way
  (`Blizzard_ProfessionsFrame.lua:993-996`), so a plain `==` with `bar.SearchBox` / `bar.FilterButton`
  is the check.

### Icons
- Made with `ns.ControllerUI.NewKeyIcon(name, bar, key, fallbackText, 28)` (28×28, the size of
  professions' search and filter icons, `Blizzard_ProfessionsTemplates/Blizzard_ProfessionsRecipeList.xml:40-41`),
  children of `AuctionHouseFrame.SearchBar`, `EnableMouse(false)`, hidden at creation. Keys `"PADBACK"`
  (fallback text "Select") and `"PADFORWARD"` (fallback "Start"); their look from
  `ControllerUI.SetIconLook(icon, true)` (event-driven evaluates refresh it, so a controller change
  shows; the poll needn't).
- Select icon: `LEFT` on `SearchBox`'s `RIGHT`, x = 4, y = 0. Start icon: `RIGHT` on `FilterButton`'s
  `LEFT`, x = -2, y = 0. (In `Blizzard_AuctionHouseSearchBar.xml` the 618-wide bar holds Favorites,
  9 px, the 241-wide box, then free space before Filter, which sits 10 px left of the 132-wide Search
  button, so both icons land in that free space.)
- Shown exactly while live, except: the Select icon is hidden while the cursor is on the search box,
  and the Start icon while it's on the Filter button. Hidden whenever not live, including at
  `PLAYER_REGEN_DISABLED` (icons are unprotected, so they can be hidden in combat too).
- No footer prompt, no `InputIconTextureFrameTemplate`, no Blizzard prompted-binding or footer code.

### Combat
- `PLAYER_REGEN_DISABLED`: set `combat`, hide the icons, and unless `InCombatLockdown()` is already
  true, clear the bindings and stop the poll. If lockdown already started, the bindings stay until
  `PLAYER_REGEN_ENABLED` and the press handlers refuse in combat.
- `PLAYER_REGEN_ENABLED`: clear `combat`, run a pending setup, then `Evaluate()`.
- Setup (frames, hooks) only out of combat: asked for in combat, it waits for `PLAYER_REGEN_ENABLED`.
- No secure frames or templates, no hooks other than the `OnShow`/`OnHide` post-hooks above.

### Setup
- On `ns.OnInitialize` when `Blizzard_AuctionHouseUI` is already loaded (`C_AddOns.IsAddOnLoaded`), and
  on `ADDON_LOADED` for it, as `AHQuantityPicker.lua` does.
- Needs, checked before anything is created or hooked: the binding functions, `CreateFrame`,
  `AuctionHouseFrame.SearchBar` (`IsVisible`, `HookScript`), its `SearchBox` (`SetFocus`, a frame to
  anchor to) and `FilterButton` (a frame to anchor to), and `AuctionHouseFrame.BuyDialog` (`IsVisible`,
  `HookScript`). Anything missing: `GetStatus()` "skipped", nothing created, no error.

### Static checks
- `tests/static_spec.lua`'s smart-navigation check gets a third file exception: in
  `AHSearchShortcuts.lua` only, `SmartNavigation` may appear only in exactly these three lines (each
  alone on its line, only spaces before, nothing after but spaces or a comment):
  `SmartNavigation:SetTargetButtonForFrame(ah, bar.SearchBox)`,
  `SmartNavigation:SetTargetButtonForFrame(ah, bar.FilterButton)`,
  `SmartNavigation:SetTargetButtonForFrame(ah, nil)`, each exactly once in the file's code. Every other
  form, argument, method, alias, chain or assignment stays banned there, and
  `SetTargetButtonForFrame` stays banned in every other file (the existing `StickScroll.lua` assertion
  at line 867 stays). `SelectButton` (any identifier ending in it) stays banned everywhere.
- New ban in every file, comments included, whole identifiers: `OpenMenu` and `SetMenuOpen`. Test
  that each catches a use (`x:OpenMenu()`, `bar.FilterButton:SetMenuOpen(true)`, a comment naming one)
  and that longer names (`OpenMenuX`, `IsMenuOpen`) don't trip it. The existing `:Click(` ban stays.
- `.luacheckrc`: update the `SmartNavigation` comment to list the new file and call; add globals only
  if needed, each with a comment. `GLOBAL_LINES` in `static_spec.lua` gets the new file's
  `_G[AH_FRAME_NAME]` line(s), if it uses that form.

### Tests
- Stubs are written from the Blizzard export (paths and line numbers in comments), never copied.
- `tests/wow_stubs.lua` is at Lua's 200-local limit (see the comment in `M.MakeSmartNavigation`):
  nest new helpers instead of adding file-level locals.
- `.claude/scripts/check.sh` must exit 0 with 0 pending after each task.

## Acceptance criteria map
Each task adds unit tests for its part. The addon-tester puts the in-game parts in the test plan.

| AC | Tasks |
|---|---|
| AC1 | T1 |
| AC2 | T1 |
| AC3 | T1 (press behaviour and the static `OpenMenu`/`SetMenuOpen` ban) |
| AC4 | T1 |
| AC5 | T1 (saved default on, `SettingsChanged` clears bindings and icons at once); T2 (the checkbox in the AH group, saved in `SofaboundDB`) |
| AC6 | T1 |
| AC7 | In-game test plan only (T1's feature) |
| AC8 | In-game test plan (T1's icons and conditions; the "setting off" case needs T2) |
| AC9 | In-game test plan (T2's checkbox driving T1's `SettingsChanged`) |
| AC10 | T2 |

## Gaps
None. Every row of the spec's "Unproven client behavior" is settled: R1, R2 and R4 passed in game
and R3 failed, with the design moved to R4's fallback (2026-12-07). The rest uses confirmed cases:
override bindings on `PADBACK`/`PADFORWARD` acting on press (R1), `SetTargetButtonForFrame` + `SetFocus`
from an insecure `OnClick` (R2, R4, "Confirmed in game"), the `GetCurrentButton` read (spec 021),
plain key icons inside an AH frame (specs 004, 020, 027), `HookScript("OnShow"/"OnHide")` post-hooks on
AH frames (specs 020, 027), and a `RegisterAddOnSetting` checkbox on our Options page (specs 005, 020).

Noted for the test plan, not gaps:
- The spec's open question (whether a focused edit box gets `PADBACK`/`PADFORWARD` first) is for T1's
  coder to check in the export and record in T1's record. The design works either way, so nothing
  waits on it. The in-game test should press Select and Start while typing in the search box.
- After Start while typing in the search box, the box may keep keyboard focus (T1 never calls
  `ClearFocus`). The in-game test should note what happens.
- With a Sofabound ring open at the AH, Select or Start also closes the ring (spec 025 reads those
  keys with `IsKeyDown`, no binding), and the shortcut runs too. Worth one step in the test plan.
- Opening Options > AddOns > Sofabound in combat already gives "Interface action failed" (open issue
  in CLAUDE.md, traced to Blizzard's checkbox rows). T2's new checkbox row doesn't change that; the
  test plan should change the setting out of combat.

## Questions for the user
None.
