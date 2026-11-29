# Tasks for 021: Right-stick scrolling in the Auction House
Spec: docs/specs/021-ah-right-stick-scrolling.md

Four tasks. Order: T1 and T2 (parallel), then T3, then T4.

- T1: Factor the stick driver and the right-stick hint out of `ScrollList`'s `List` into shared
  functions. The Add picker keeps its exact behaviour. Sensitive: yes.
- T2: The window registry with its AH entry, AH list resolution, target picking and the ScrollBox
  step, plus stubs and the narrowed smart-navigation static check. Nothing is wired to the stick
  yet. Sensitive: yes.
- T3: Activation (every condition), the stick on Sofabound's own frame, the camera rule, release
  paths, the hint on Blizzard's thumb, and the remaining AC10 static checks. Sensitive: yes.
- T4: The QoL checkbox "Auction House right-stick scrolling". Sensitive: no.

**Parallel:** T1 (`ScrollList.lua`, `tests/scroll_list_spec.lua`) and T2 (new files, TOC, stubs,
static tests, `.luacheckrc`) share no files and neither needs the other. T3 needs both. T4 needs T3,
because `Settings.lua` checks for the module's `SettingsChanged`, which T3 adds.

Release: the patch bump (0.8.1 → 0.8.2) and the CHANGELOG entry (AC14) are done by `/build-ticket`'s
release step after the last task. No task covers them.

## Design decisions (planner; the coder re-checks against the export)

- **New files**:
  - `Sofabound/StickScroll.lua`, module `ns.StickScroll`. This is the generic engine: the registry
    (`StickScroll.RegisterWindow(entry)`), condition evaluation, target picking, the ScrollBox
    step, the stick driver and the hint. It is also the **only** file that reads Blizzard's
    smart-navigation object.
  - `Sofabound/StickScrollWindows.lua`. Holds the registry entries, for now only the AH entry. It
    has the window key, frame name, TabSwitch focus key, saved-variables key and `IsEnabled`, the
    list resolver (main lists in spec order plus the categories list) and the modal check. This
    mirrors `TabSwitch.lua` / `TabSwitchWindows.lua`. It sets `ns.DB_DEFAULTS.ahStickScroll =
    { enabled = true }`.
  - TOC: both go right after `AHQuantityPicker.lua` (StickScroll first). Keep
    `AHBuyConfirm.lua` + 1 = `AHQuantityPicker.lua` (`tests/ah_quantity_picker_spec.lua:33`). Nothing
    goes between `RingEditorDrag.lua` and `Settings.lua` (`tests/ring_editor_spec.lua:122`). Neither
    is a `Ring*` file, so the Ring file count (`tests/static_spec.lua:138`, 15) stays the same.
- **Blizzard-scrolling signal (AC8)**: `SmartNavigation.rightStickScrolling`
  (`Blizzard_GamepadSmartNavigation/SmartNavigation.lua:126`, set only in
  `SetRightStickScrollingEnabled` :300-315, which `SetActiveFrame` :919/:926 and
  `SetScrollFrameForFrame` :1017-1028 call). It is a plain boolean field, read with no call. Only
  `== true` counts as "Blizzard's is running". A missing object, a missing field or anything else
  counts as not running (spec). This was the narrowest readable signal we found. Walking
  `activeInfo.currentScrollFrame` reads more of Blizzard's state for no gain while the AH has focus.
  T2 confirms the global's name in `SmartNavigation.xml` and records the choice.
- **Cursor read**: `SmartNavigation:GetCurrentButton()` (:1825, returns `self.currentButton`, no side
  effects), under `pcall`. No other method is called and nothing is written.
- **Narrowing the spec 020 AC15 static check** (`tests/static_spec.lua:72-99, 397-429`). Today it bans
  every `SmartNavigation*` identifier in every file, and spec 021 requires the two reads above. T2
  narrows it as follows (see Question 1):
  - Only `StickScroll.lua` may name `SmartNavigation`.
  - There it may appear only as `SmartNavigation:GetCurrentButton(` or as a read of
    `SmartNavigation.rightStickScrolling` (not followed by `=`). A single local alias is allowed if
    the coder prefers one: `local nav = SmartNavigation` read at call time. If so, the same two-use
    rule applies to the alias, and the coder states what the check matches.
  - Every other `SmartNavigation*` identifier stays banned everywhere: `SmartNavigationMixin`,
    `SmartNavigation_*`, `SetScrollFrameForFrame`, `SelectButton` and any assignment. The CVar and
    the ignore template stay allowed. The self-tests at :411-429 gain cases for the allowed reads
    and for the banned writes and calls in `StickScroll.lua` and other files.
- **AH lists** (export, `Blizzard_AuctionHouseUI`). The TOC loads `[Family]\…` XML. Forever should use
  `Mainline/`, where the bar is `MinimalScrollBar`. `Classic/` uses `WowClassicScrollBar`. Both have
  `.ScrollBox` (`WowScrollBoxList`) and `.ScrollBar.Track.Thumb` (MinimalScrollBar.xml:24/51,
  TrimScrollBar.xml:346/352), so one path fits either. Paths:
  - `AuctionHouseFrame.BrowseResultsFrame.ItemList` (Shared/…BrowseResultsFrame.xml:6)
  - `.CommoditiesBuyFrame.ItemList` (Shared/…CommoditiesBuyFrame.xml:98)
  - `.ItemBuyFrame.ItemList` (Shared/…ItemBuyFrame.xml:44)
  - `.CommoditiesSellList`, `.ItemSellList` (Shared/…AuctionHouseFrame.xml:147/126)
  - `.AuctionsFrame.AllAuctionsList`, `.ItemList`, `.CommoditiesList`, `.BidsList`
    (Mainline/…AuctionsFrame.xml:129/155/169/143)
  - `.CategoriesList` (Shared/…AuctionHouseFrame.xml:76): known, never a main list.

  `AuctionsFrame.SummaryList` also has a ScrollBox, but the spec doesn't list it, so it is left out
  (Question 3). A list counts only when the list frame `IsVisible()` and its ScrollBox has all three
  methods. A missing path is skipped quietly.
- **ScrollBox step** (spec; Blizzard's own rule, SmartNavigation.lua:557-563): `range =
  GetDerivedScrollRange()` (ScrollBox.lua:389) and `offset = GetDerivedScrollOffset()` (:395). Only a
  finite number above 0 scrolls; a secret or non-number value means skip. `new =
  ScrollList.StickStep(offset, y, speed, elapsed, range)`, then `SetScrollPercentage(new / range)`
  (:304), called only when `new ~= offset`. The coder checks whether Blizzard passes the second
  `noInterpolation` argument at SmartNavigation.lua:564ff. If it does, do the same and record it.
  Otherwise call it with one argument, as the spec says. No other ScrollBox or ScrollBar method is
  called, and nothing is cached between steps.
- **Cursor → list**: walk `button:GetParent()` up to a fixed depth cap (e.g. 30), comparing each
  frame with each known list frame and its `.ScrollBox`. The first visible known list wins. If none
  matches, or the button is nil or missing → the first visible main list. This runs on every step and
  on every poll.
- **No hooks**: AH show/hide comes from `AUCTION_HOUSE_SHOW` / `AUCTION_HOUSE_CLOSED` (confirm the
  names in the export; register under `pcall`) and a light poll. Focus comes from TabSwitch's
  `EventRegistry` focus callback (as AHBuyConfirm does, on a private owner). Blizzard frames get no
  `HookScript` or `hooksecurefunc`, which keeps AC10 simple.
- **Modal state through Sofabound's modules** (spec): `ns.AHQuantityPicker.IsOpen()` already exists.
  For the Buy dialog, T3 adds a read-only `ns.AHBuyConfirm.IsDialogVisible()`. It returns true when
  that module is set up and the dialog `IsVisible()`, **whatever its own setting** (Question 2). A
  missing module or getter counts as "not shown".
- **The stick's frame**: Sofabound's own unnamed, unprotected frame, parented to `UIParent`, shown
  only while active. Stick input is enabled only while shown (spec 008 AC17 confirmed this on an
  unprotected shown frame). It never has bindings.
- **Hint**: Sofabound's own unnamed, mouse-disabled frame, parented to the stick's frame (not to the
  thumb), with `SetPoint("CENTER", thumb, "CENTER")`. Its strata is read from the thumb (or `HIGH`
  as a fallback) and its level is set above the thumb's. Nothing on the thumb is set. It is re-anchored
  only when the target list changes.
- **Existing assertions that will need changes**: `tests/tab_switch_spec.lua:1116` (the full-DB pin
  gains `ahStickScroll = { enabled = true }`) and `tests/settings_spec.lua` (counts and indices shift
  by one for the new checkbox). The static tests from spec 020 T2/T4/T6 apply to the new files, and
  the AC15 Part B check means no `C_AuctionHouse` in them.

## What's there already (0.8.1)

- `ScrollList.lua`: pure `StickStep`, `ScrollSpeed`, `ReadStickSpeed`, `ResolveHintAtlas`,
  `CONSUMED_STICKS`, `STICK_NAME`, `HINT_SIZE`/`HINT_OUTSET`. The stick driver is private to a `List`:
  `StickHandler(list)`, `SetStickY` (OnUpdate on `list.clip`), `StickUpdate`, `List:AttachStick` /
  `DetachStick`. The hint is built by the private `BuildHint(list)`, parented to our own thumb, and
  shown by `UpdateHint`.
- `TabSwitch.IsControllerFocused("AuctionHouse")`, `ControllerUI.IsGamepadStyle()`,
  `ns.AHQuantityPicker.IsOpen()`. AHBuyConfirm has only a private `IsDialogUp()`, which also requires
  its setting to be on (`AHBuyConfirm.lua:284`).
- Stubs: `wow.MakeAuctionHouse()` (tabs, BuyDialog), `wow.MakeCommoditiesBuyFrame(ah)`,
  `Frame:EnableGamePadStick` and `wow.FireGamePadStick(stick, x, y)` (delivers to visible enabled
  frames). The stubs have no AH lists, no ScrollBox and no `SmartNavigation` object.
- `Settings.lua`: checkboxes are added in this order: bumper master, windows, buy confirmation,
  quantity picker, rings, Edit rings.

## T1: Share ScrollList's stick driver and hint with other callers
- Depends on: none
- Files: Sofabound/ScrollList.lua (edit), tests/scroll_list_spec.lua (edit: new tests only)
- Do:
  1. Factor out a **stick driver** that isn't tied to a `List`, e.g. `ScrollList.NewStickDriver(opts)`
     returning an object with `Attach(frame)`, `Detach()`, `IsAttached()` and `GetY()`. Behaviour:
     - It owns the OnGamePadStick handler (the camera stick's y is stored, `CONSUMED_STICKS` →
       `false`, other sticks → `true`).
     - It owns the OnUpdate, which runs only while y ≠ 0, is set or cleared only on a zero/non-zero
       change, and uses one closure per driver. Each frame it calls `opts.onStep(y, speed, elapsed)`
       unless in combat lockdown.
     - The speed is read on attach through `ReadStickSpeed` (or `opts.maxSpeed`).
     - Detach does `EnableGamePadStick(false)`, clears the handler and the OnUpdate, and sets y to 0.

     Where the OnUpdate lives is up to the coder. The List's clip today. A driver needs a frame of
     its own, or uses the attached frame's OnUpdate if that doesn't clash. Record the choice.
  2. Factor out a **hint factory**, e.g. `ScrollList.NewStickHint(parent)`. It returns the 32 × 32
     unnamed, mouse-disabled frame with the 48 × 48 ARTWORK (sublevel 1) texture, hidden, plus a way
     to apply the atlas from `ResolveHintAtlas()`. Anchoring and level are left to the caller.
  3. `List:AttachStick` / `DetachStick` / the hint now use these. The public API, the `onScroll("stick")`
     reports, the hint rules (attached + atlas + bar shown) and every existing test stay unchanged.
     The spec 020 T4 nit (hint update after the release in `DetachStick`) may be fixed if it falls
     out naturally; record it.
  4. Header: describe the shared pieces and who uses them (the Add picker; spec 021's StickScroll).
     Don't write the bare `SmartNavigation` identifier in comments (the AC15 check). Write "smart
     navigation".
- Acceptance:
  - AC9 (shared part): one handler, speed read and hint builder used by both `List` and outside
    callers. `ScrollList.lua` keeps no second copy (the coder states the static/structural check).
  - AC4 (handler part): the driver's handler returns false for `Camera` and `Right`, true for others,
    and the camera stick's y drives `onStep` (unit).
  - AC6 (factory part): the hint factory's size, outset, mouse off, hidden at start; atlas applied
    or none (unit).
  - Spec 020 behaviour unchanged: all existing `tests/scroll_list_spec.lua` and
    `tests/ring_editor_scroll_spec.lua` assertions pass untouched.
  - AC14 (part): luacheck clean; busted with the export, 0 failures, 0 pending.
- Tests: tests/scroll_list_spec.lua. Cover:
  - the driver on a plain stub frame: attach/detach, onStep calls with y/speed/elapsed, no OnUpdate
    at y = 0, none after detach, no step in lockdown, speed from opts vs the CVar;
  - re-attaching to another frame releases the first;
  - the hint factory.
- Sensitive: yes (stick capture and camera suppression code that spec 020's Add picker relies on;
  release paths must stay exact)
- Status: done
- Record:
  - Completed: 2026-11-29
  - Files: Sofabound/ScrollList.lua (edit), tests/scroll_list_spec.lua (edit)
  - Review rounds: 1 (approved first round; no blockers)
  - Coder model: opus (sensitive)
  - Security: PASS (no findings)
  - Tests: added driver, hint-factory and AC9 structural tests; luacheck clean, busted 2360 passing, 0 pending (T1 alone, with export)
  - Open nits: "survives a driver without onStep" test has no assertion; Driver:Attach accepts any table (guard on EnableGamePadStick would fail quietly); doc should say Detach always clears the update frame's OnUpdate
  - Unverified: Add picker stick scrolling unchanged in game (refactor only)
  - Carry to T3: pass only Sofabound's own unnamed frame to Attach, never a Blizzard frame; don't put an owner poll on the attached/update frame's OnUpdate; guard the ScrollBox step (onStep has no pcall).

## T2: Add the stick-scroll registry, AH list resolution and the ScrollBox step
- Depends on: none (parallel with T1)
- Files: Sofabound/StickScroll.lua (new), Sofabound/StickScrollWindows.lua (new),
  Sofabound/Sofabound.toc (edit: both after `AHQuantityPicker.lua`), tests/stick_scroll_spec.lua (new),
  tests/wow_stubs.lua (edit), tests/stubs_spec.lua (edit), tests/static_spec.lua (edit: narrow the
  smart-navigation check), tests/tab_switch_spec.lua (edit: full-DB pin), .luacheckrc (edit:
  `SmartNavigation`, and `AuctionHouseFrame` only if read directly rather than via `_G`)
- Do:
  1. **Stubs**, each checked against the export with file:line comments:
     - An opt-in `wow.MakeAuctionHouseLists(ah)` gives each path in Design decisions a list frame
       with `.ScrollBox` (`GetDerivedScrollRange`, `GetDerivedScrollOffset`, `SetScrollPercentage`
       that records calls and moves the offset) and `.ScrollBar.Track.Thumb`. It also gives the
       categories list, row buttons parented inside each ScrollBox, and helpers to set range/offset
       and show or hide each list.
     - An opt-in `wow.MakeSmartNavigation()` gives a global `SmartNavigation` with
       `GetCurrentButton()`, a settable current button and `rightStickScrolling`. Every setter or
       other method is a recorder that fails the test if called. Reset it between tests (the globals
       reset list near `wow_stubs.lua:73`).
     - `MakeAuctionHouse()` itself stays unchanged.
  2. **`StickScroll.lua`** (starts `local _, ns = ...`). The header holds the spec 021 rules: read only
     on smart navigation (two reads), only the three ScrollBox methods, no hooks, no bindings, never
     `GamepadScrollBarHint`, out of combat only, and the known taint risk (spec "Combat & taint").
     For now:
     - `RegisterWindow(entry)` / `GetWindows()` (validated, as in TabSwitch).
     - `BlizzardScrolling()`: reads `rightStickScrolling` and returns true only for `== true`.
     - `CurrentButton()`: `GetCurrentButton()` under `pcall`, nil when missing.
     - `PickTarget(entry)`: returns the cursor's known list, else the first visible main list, else
       nil. The parent walk has a depth cap and stops at nil.
     - `StepList(list, y, speed, elapsed)`: the ScrollBox step from Design decisions. It returns
       whether it scrolled. Range 0, non-numbers, secrets or a missing method → no call, no error.

     All Blizzard reads happen at call time and under `pcall` where a call is made.
  3. **`StickScrollWindows.lua`**: the AH entry (`key = "AuctionHouse"`, `frameName =
     "AuctionHouseFrame"`, `focusKey = "AuctionHouse"`, `dbKey = "ahStickScroll"`), `IsEnabled()`
     (read at call time, true when the table is missing, as in AHQuantityPicker), `Lists()`
     returning `{ main = {...in spec order}, extra = { categories } }`, and the defaults. The modal
     check (`IsBlocked`) is added in T3.
  4. **Static check**: narrow `tests/static_spec.lua`'s smart-navigation check as in Design
     decisions, and extend its self-tests. This must be in this task: `StickScroll.lua` would
     otherwise fail the existing check.
- Acceptance:
  - AC1 (step part): stub ScrollBox range 1000 / offset 500, y = 0.5, speed 800, elapsed 0.1 →
    `SetScrollPercentage(0.46)`. y > 0 moves towards 0. The result is clamped at 0 and 1. If the
    offset doesn't change → no call (unit).
  - AC2 (pick part): cursor in the categories list → categories. Cursor in browse results → results.
    Cursor nil, hidden, or in an unknown frame → the first visible main list in spec order (each
    position tested). A hidden known list containing the cursor → fallback (unit).
  - AC3: range 0 → no call. No visible known list → nil target, no error (unit).
  - AC8 (signal part): `rightStickScrolling` true → true. false/nil/non-boolean/no object → false
    (unit).
  - AC9 (registry part): the AH is an entry in a registry; a second fake entry registers without
    changes to StickScroll (unit).
  - AC10 (part): the narrowed static check passes and its self-tests flag `SmartNavigation:SelectButton`,
    `SmartNavigation.x = 1`, `SetScrollFrameForFrame`, `SmartNavigationMixin`, and any smart-navigation
    use outside `StickScroll.lua`.
  - AC12 (part): missing AH frame, list, ScrollBox, method or `SmartNavigation` → quiet skip (unit).
  - AC14 (part): luacheck clean; busted with the export, 0 failures, 0 pending; only the
    `tab_switch_spec.lua:1116` pin and the static check change among existing assertions.
- Tests: tests/stick_scroll_spec.lua (registry, PickTarget table, StepList cases, BlizzardScrolling,
  CurrentButton pcall, defaults merged, IsEnabled); tests/stubs_spec.lua (new stubs: ScrollBox
  percentage maths, the smart-navigation setter recorders); tests/static_spec.lua.
- Sensitive: yes (reads Blizzard's smart-navigation object and scrolls Blizzard's AH ScrollBoxes from
  addon code, the spec's unspiked taint risk)
- Status: done
- Record:
  - Completed: 2026-11-29
  - Files: Sofabound/StickScroll.lua (new), Sofabound/StickScrollWindows.lua (new), tests/stick_scroll_spec.lua (new), Sofabound/Sofabound.toc (edit), .luacheckrc (edit), tests/wow_stubs.lua (edit), tests/stubs_spec.lua (edit), tests/static_spec.lua (edit), tests/tab_switch_spec.lua (edit)
  - Review rounds: 1 (approved first round; nits only)
  - Coder model: opus (sensitive)
  - Security: PASS (two low findings left open, see below)
  - Tests: added stick_scroll_spec (36 tests), stub fidelity checks, narrowed SmartNavigation static check with self-tests; luacheck clean, busted 2408 passing, 0 pending
  - Open nits: StepList uses range <= 0, Blizzard uses 0.01 (sub-pixel range could show a hint on a list that fits); static read check is line-by-line (multi-line write, chained call on next line, CurrentButton() result use, runtime-built name not caught); "only three ScrollBox methods" rule enforced by comment only; `addon` field unused so far; `_G.issecretvalue` vs bare `issecretvalue` elsewhere
  - Unverified: SmartNavigation GetCurrentButton/rightStickScrolling on Forever; taint from SetScrollPercentage on AH lists (AC13, manual)
  - Carry to T3: StepList guards itself (pcall + plain-number checks), so onStep may call it directly; use the entry's `addon` field for the ADDON_LOADED / IsAddOnLoaded gate or drop it; consider a 0.01 threshold for the hint's "can scroll" check; enforce the out-of-combat rule when wiring.

## T3: Drive the AH lists with the right stick, release it on every path, and show the hint
- Depends on: T1, T2
- Files: Sofabound/StickScroll.lua (edit), Sofabound/StickScrollWindows.lua (edit),
  Sofabound/AHBuyConfirm.lua (edit: read-only `IsDialogVisible()` getter only),
  tests/stick_scroll_spec.lua (edit), tests/ah_buy_confirm_spec.lua (edit: getter tests only),
  tests/static_spec.lua (edit: AC10 checks), tests/wow_stubs.lua (edit, only if an event or helper is
  missing), .luacheckrc (edit, only for new globals)
- Do:
  1. **Setup** (as AHBuyConfirm): when `Blizzard_AuctionHouseUI` loads, or at init if it's already
     loaded, run `pcall(SetUp)` out of combat. Create the stick's frame (hidden), a driver from T1
     whose `onStep` re-picks the target and calls `StepList`, and the hint from T1. Missing pieces
     → `status = "skipped"`, quietly.
  2. **One `Evaluate`** (the only function that attaches) for each registered entry. Active when all
     of these hold:
     - the window frame `IsVisible()`;
     - `TabSwitch.IsControllerFocused(entry.focusKey)`;
     - `ControllerUI.IsGamepadStyle()`;
     - `entry.IsEnabled()`;
     - out of combat;
     - not `entry.IsBlocked()`;
     - not `BlizzardScrolling()`.

     The AH entry's `IsBlocked` = `AHBuyConfirm.IsDialogVisible()` or `AHQuantityPicker.IsOpen()`,
     both through the modules and each guarded when missing. Active → show the frame and `Attach`.
     Otherwise → `Detach` at once, hide the frame and hide the hint.
  3. **Triggers**:
     - `AUCTION_HOUSE_SHOW` / `AUCTION_HOUSE_CLOSED` (pcall register);
     - the TabSwitch focus callback (EventRegistry, private owner);
     - `GAME_PAD_ACTIVE_CHANGED`, `INPUT_DEVICE_INTERFACE_TRANSITION` (pcall);
     - `PLAYER_REGEN_DISABLED` (release first, then nothing until `PLAYER_REGEN_ENABLED`
       re-evaluates);
     - `StickScroll.SettingsChanged()`;
     - a throttled poll (about 0.1–0.2 s) that runs only while the window is visible. It catches
       modal open/close, cursor moves and the Blizzard signal.

     Each stick step also re-checks the conditions before it scrolls, so a modal opening
     mid-scroll stops it in the same frame.
  4. **Camera**: while attached, the camera stick is consumed even when no list can scroll (the
     driver's handler does this by itself). Other sticks pass through.
  5. **Hint**: shown while active, with a target whose range > 0, an atlas found, and the thumb found
     and visible. It is centred on the target's `.ScrollBar.Track.Thumb` and re-anchored when the
     target changes (step or poll). It is hidden otherwise. Strata and level follow Design
     decisions. Blizzard's `GamepadScrollBarHint` is never named.
  6. **`AHBuyConfirm.IsDialogVisible()`**: read only (`status == "done"` and `dialog:IsVisible()`), no
     behaviour change to spec 006.
  7. **Static (AC7, AC10)** in tests/static_spec.lua, over `StickScroll.lua` and `StickScrollWindows.lua`:
     - no `SetOverrideBinding*` / `SetBinding*` / `ClearOverrideBindings`;
     - no `hooksecurefunc` / `HookScript`;
     - no `GamepadScrollBarHint`, `GamepadMode`, `C_AuctionHouse`;
     - ScrollBox calls limited to the three methods, and no ScrollBar method calls (only the
       `.Track.Thumb` reads and a `SetPoint` relative to it);
     - no `SelectButton` (cursor never moved).

     The coder states what each check matches.
  8. Headers: final rules for both files, including the taint risk and the AC13 manual checks.
- Acceptance:
  - AC1: with the AH active and stub stick y fired through `wow.FireGamePadStick("Camera", 0, y)` and
    time advanced, the target ScrollBox gets `SetScrollPercentage` per the rule; stick up scrolls
    up (unit; manual in the test plan).
  - AC2: moving the stub cursor between categories and results mid-scroll switches the scrolled list
    on the next step (unit).
  - AC4: while active, the handler returns false for `Camera` and `Right` even with no scrollable
    list, and true for `Left` and others. Inactive → stick input off (unit).
  - AC5: release (`EnableGamePadStick(false)`, no OnUpdate, hint hidden) on each of: AH hides, focus
    lost, mouse mode, `PLAYER_REGEN_DISABLED`, setting off, Buy dialog visible, quantity picker open,
    AH closed while the stick is held. Re-attach once each clears (unit).
  - AC6: hint shown centred on the target thumb (anchor relative to the thumb, not parented). It
    moves to the new target's thumb on a switch, and hides for range 0, no target, no atlas, or
    inactive (unit).
  - AC7: static: no `SelectButton` or cursor setter. Wheel, bar and D-pad are untouched because no
    hooks or bindings exist (static).
  - AC8: `rightStickScrolling = true` → inactive. Back to false → active again (unit).
  - AC10: the static checks pass.
  - AC12: missing AH, lists, ScrollBox methods, `SmartNavigation`, AHBuyConfirm or AHQuantityPicker
    modules → quiet skip; existing spec 004/006/020 tests pass unchanged (unit).
  - AC13 (manual, carried to the addon-tester): after a stick scroll, buy an item auction, buy a
    commodity with spec 006's dialog, post an auction, and cancel an auction. Each must pass with
    no "Interface action failed", no `ADDON_ACTION_BLOCKED` and no Lua error. Also note what
    Blizzard's cursor does when its row scrolls out of view.
  - AC14 (part): luacheck clean; busted with the export, 0 failures, 0 pending.
- Tests: tests/stick_scroll_spec.lua:
  - an Evaluate condition table;
  - every release path and re-attach, including in combat;
  - a held stick while the AH closes;
  - a modal opening mid-scroll;
  - camera return values with and without a target;
  - hint states and re-anchoring;
  - the poll picking up cursor moves;
  - setup skipped when pieces are missing.

  Also tests/ah_buy_confirm_spec.lua (getter true or false whatever the setting, false before
  setup) and tests/static_spec.lua.
- Sensitive: yes (stick capture and camera suppression over Blizzard's AH, combat release, a frame
  anchored to Blizzard's scroll bar thumb, a new getter in spec 006's module)
- Status: done
- Record:
  - Completed: 2026-11-29
  - Files: Sofabound/StickScroll.lua (edit), Sofabound/StickScrollWindows.lua (edit), Sofabound/AHBuyConfirm.lua (edit), tests/stick_scroll_spec.lua (edit), tests/ah_buy_confirm_spec.lua (edit), tests/static_spec.lua (edit)
  - Review rounds: 1 (approved first round; nits only)
  - Coder model: opus (sensitive)
  - Security: PASS (no findings; onStep without pcall noted as informational, poll still releases)
  - Tests: added wiring block (setup, every release path with re-attach, combat, mid-scroll modals, AC1/AC2/AC4 scrolling, hint placement/layer/re-anchor, poll), IsDialogVisible tests, AC7/AC10 static checks; luacheck clean, busted 2467 passing, 0 pending
  - Decisions: MIN_RANGE = 0.01 (Blizzard's threshold) for StepList and the hint; new optional registry fields openEvent/closeEvent; `addon` field drives the load gate; poll on its own frame every 0.15 s
  - Open nits: ~4 small tables per held-stick frame (Lists/ResolveAll/PickTarget), range read twice per step; static checks keyed on variable names box/bar/track/thumb (a renamed local bypasses them); if spec 006 setup is skipped after a patch, IsDialogVisible is false and the Buy dialog no longer blocks the stick (by design)
  - Fix after in-game test (2026-11-29): the hint was covered by AH art at the thumb's strata
    (MEDIUM, level + 1). LayerHint now uses StrataAbove (one strata step above the thumb's, capped
    at TOOLTIP, HIGH fallback); spec hint section updated by user decision. Coder: opus. Code
    review APPROVE (nit: type-check strata before comparing), security PASS (low: TOOLTIP cap
    could draw over GameTooltip if Blizzard ever raised the thumb; DIALOG cap optional). busted 2475,
    0 pending.
  - Unverified: OnGamePadStick reaching our UIParent stick frame in the AH; SmartNavigation reads on Forever; hint drawing above Blizzard's thumb; SetScrollPercentage taint (AC13); cursor behaviour when its row scrolls away; item buyout StaticPopup (BUYOUT_AUCTION) — whether the stick still scrolls behind it (note in AC13 item-buy step)

## T4: Add the "Auction House right-stick scrolling" checkbox
- Depends on: T3
- Files: Sofabound/Settings.lua (edit), tests/settings_spec.lua (edit)
- Do:
  1. Add the checkbox **"Auction House right-stick scrolling"** right after "Auction House quantity
     picker", before the rings checkbox. Variable `SOFABOUND_AHSTICKSCROLL_ENABLED`, bound to
     `SofaboundDB.ahStickScroll` (key `enabled`), default on, no parent initializer. Tooltip:
     "While using a controller in the Auction House, the right stick scrolls the list under the cursor
     (or the main list) instead of turning the camera." The callback only calls
     `ns.StickScroll.SettingsChanged()`.
  2. Follow the existing pattern (`HasStickScroll()` checks the module and its `SettingsChanged`, and
     a table getter). Module missing → the checkbox is left out and the page still registers. A
     saved value that isn't a table → no page, no error, not replaced (same as the others).
  3. Update the Settings.lua header (list of switches and callbacks).
- Acceptance:
  - AC11: the checkbox is registered after the quantity picker one, default on, account-wide, bound
    to the same table. Toggling off releases the stick at once (through `SettingsChanged`, T3
    covers the release), and on re-attaches. It isn't greyed by the bumper master, buy confirmation
    or quantity picker (unit; manual in the test plan).
  - AC12 (part): StickScroll module absent → checkbox absent, page registers (unit).
  - AC14 (part): luacheck clean; busted with the export, 0 failures, 0 pending. The only changes to
    existing `settings_spec.lua` assertions are count and index shifts (listed in the Record).
- Tests: tests/settings_spec.lua (order, variable, default, binding table identity, callback calls
  only `SettingsChanged`, no parent, module absent, broken saved value).
- Sensitive: no (one more checkbox through the existing validated Settings registration, no new
  Blizzard API)
- Status: done
- Record:
  - Completed: 2026-11-29
  - Files: Sofabound/Settings.lua (edit), tests/settings_spec.lua (edit)
  - Review rounds: 1 (approved first round; nits only)
  - Coder model: sonnet
  - Security: not required (Sensitive: no; reviewer found nothing security-relevant)
  - Tests: new checkbox describe block (order, binding, default, callback, module absent, broken saved value); count/index shifts in existing assertions; luacheck clean, busted 2473 passing, 0 pending
  - Open nits: ragged comment wrapping in Settings.lua header (:3-5, :24); local Index helper in the new test block may duplicate an existing one
  - Unverified: toggling in the real Options window and the stick releasing/re-attaching in game

## Acceptance criteria map
- AC1: T2 (step), T3 (stick drives it; manual)
- AC2: T2 (pick), T3 (re-picked per step)
- AC3: T2
- AC4: T1 (shared handler), T3
- AC5: T3, T4 (setting toggle)
- AC6: T1 (hint factory), T3
- AC7: T3 (static; manual)
- AC8: T2 (signal), T3 (stays inactive)
- AC9: T1 (shared code), T2 (registry)
- AC10: T2 (smart-navigation narrowing), T3 (bindings, hooks, hint, ScrollBox calls)
- AC11: T2 (defaults), T4
- AC12: T2, T3, T4
- AC13: T3 (carried to the addon-tester's manual plan)
- AC14: every task (lint, busted 0 pending), plus `/build-ticket`'s release step (0.8.2 and the
  CHANGELOG)

## Gaps
None. Every acceptance criterion maps to a task. AC13 is manual and goes into the test plan, and
AC14's version and CHANGELOG go to the release step.

## Questions for the user
Answered by the user 2026-11-29: 1 yes (narrow it), 2 yes (release whatever the setting), 3 no (leave it out). The plan's defaults stand.

1. **Narrowing the spec 020 smart-navigation static check.** `tests/static_spec.lua` (spec 020 AC15)
   bans every `SmartNavigation` identifier in every file. Spec 021 needs two reads
   (`GetCurrentButton()` and the `rightStickScrolling` field). The plan is for T2 to narrow that
   existing assertion: only `StickScroll.lua` may name it, and only for those two reads. Every call,
   write, mixin or `SmartNavigation_*` use stays banned everywhere. OK to change that assertion?
2. **Buy dialog with spec 006 switched off.** The spec releases the stick while "spec 006's Buy dialog"
   is shown. Blizzard's Buy dialog also opens when the buy confirmation setting is off. The plan
   releases the stick whenever the dialog is visible, whatever that setting says. The new
   `AHBuyConfirm.IsDialogVisible()` ignores the setting. OK, or only when spec 006 is on?
3. **Auctions tab summary list.** The Auctions tab also has a scrollable `SummaryList` (the left-hand
   summary). The spec's known lists don't include it, so the plan leaves it out: the stick scrolls the
   main auctions list even when the cursor is in the summary. Add it as a known (non-main) list like
   the categories?
