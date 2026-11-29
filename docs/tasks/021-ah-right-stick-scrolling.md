# Tasks for 021: Right-stick scrolling in the Auction House
Spec: docs/specs/021-ah-right-stick-scrolling.md

**Revision 2 (2026-11-29):** the spec now registers the AH list with Blizzard's own
`SmartNavigation:SetScrollFrameForFrame` instead of driving the stick itself. T1–T4 below are the
revision-1 build (done, Records kept). The rework is T5–T7 in "Revision 2 tasks" at the end:
T5 and T7 in parallel, then T6.

Revision 1: four tasks. Order: T1 and T2 (parallel), then T3, then T4.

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

## Acceptance criteria map (revision 1 ACs; see Revision 2 tasks for the current map)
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

## Gaps (revision 1)
None. Every acceptance criterion maps to a task. AC13 is manual and goes into the test plan, and
AC14's version and CHANGELOG go to the release step.

## Questions for the user (revision 1)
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

## Revision 2 tasks (2026-11-29)

Spec revision 2 replaces Sofabound's own stick driver in the AH with Blizzard's registration,
`SmartNavigation:SetScrollFrameForFrame(AuctionHouseFrame, list.ScrollBox)`. Blizzard then scrolls,
moves the cursor with the rows, and keeps the camera still. Three tasks:

- T5: Stubs and the narrowed smart-navigation static whitelist. Test-only. Sensitive: yes (it is
  the guard on the sensitive call).
- T6: Rework `StickScroll.lua` from stick driver to registration (desired target, send, re-send,
  Blizzard guard, combat freeze, close), re-gate the hint, rewrite `tests/stick_scroll_spec.lua`
  and the stick-file static checks. Sensitive: yes.
- T7: Settings tooltip and CHANGELOG 0.8.2 wording. Sensitive: no.

**Order:** T5 and T7 in parallel, then T6. T6 needs T5's stubs, and both edit `tests/static_spec.lua`
(T5 the spec 020/021 smart-navigation block at :72-125 / :420-501, T6 the stick-file block at
:553-676). T7 touches only `Sofabound/Settings.lua`, `tests/settings_spec.lua` and `CHANGELOG.md`,
so it shares no file with T5 or T6.

**Not changed:** `Sofabound/ScrollList.lua` and `tests/scroll_list_spec.lua` (T1 stays as built, user
decision; the Add picker keeps the driver, the AH keeps using `NewStickHint` /
`ApplyStickHintAtlas`). `Sofabound/AHBuyConfirm.lua` (`IsDialogVisible` stays as T3 built it). The
TOC (same files, same order). `ns.DB_DEFAULTS.ahStickScroll`. Version 0.8.2: the release step skips
the bump (spec AC14), so no task touches the version.

### Design decisions (planner; the coder re-checks against the export)

- **Blizzard's function** (export, `Blizzard_GamepadSmartNavigation/SmartNavigation.lua`):
  - `SetScrollFrameForFrame` :1017-1028, wrapped at :1030. It uses `GetPanelInfo(inFrame, true)`
    (:826-844, never creates). It does nothing when the panel is missing or when `currentScrollFrame`
    already equals the argument. Otherwise it stores the argument, and if that panel is the active
    one, calls `SetRightStickScrollingEnabled(arg ~= nil)` (:300-315: sets `rightStickScrolling`
    and toggles Blizzard's own binding group).
  - `SetActiveFrame` :904-935: on a change it sets the flag false, then true when the new active
    panel has a `currentScrollFrame`.
  - `GetActiveFrame` :1874-1878: returns `activeInfo.frame` or nil, no side effects, not wrapped.
  - `RemovePanelInfo` :873-898 (via `HandlePanelClose` :869): Blizzard drops the AH's panel on close.
  - `SecureHelper.lua:162-191` (`WrapFunction`): an insecure call goes through the `invoke`
    attribute. The default validator (:26-28) is `issecure() or not
    C_RestrictedActions.IsAddOnRestrictionActive(Combat)`. When it is refused, Blizzard shows
    "Interface action failed" and raises **no** Lua error, so `pcall` can't detect a refused call.
    The combat gate before the call is the only protection. Secret arguments assert (:107), but a
    frame and a ScrollBox are never secret.
- **What happens to StickScroll.lua** (T6):
  - **Kept as is:** the registry (`RegisterWindow` / `GetWindows`, same entry fields and
    validation), `CurrentButton`, `PickTarget` with `ListContaining` / `ListsOf` / `ParentOf`,
    `MAX_PARENT_DEPTH`, `MIN_RANGE`, `POLL_INTERVAL`, the poll frame and throttle, the open/close
    event registration, the focus callback, `GAME_PAD_ACTIVE_CHANGED` /
    `INPUT_DEVICE_INTERFACE_TRANSITION`, the setup path (load-on-demand gate, combat-deferred
    setup), `GetStatus`, `IsPolling`, `SettingsChanged`, and the hint pieces (`ThumbOf`,
    `ReadThumb`, `StrataAbove`, `LayerHint`, `HideHint`, the strata rule).
  - **Kept, new role:** `BlizzardScrolling()` (the same read of `rightStickScrolling`) now feeds the
    Blizzard guard and the re-send rule. `IsBlocked` (StickScrollWindows) and `IsEnabled` feed the
    desired target.
  - **Simplified:** `ScrollBoxOf` needs only a table `.ScrollBox` with a `GetDerivedScrollRange`
    function (the hint's one read). The `GetDerivedScrollOffset` / `SetScrollPercentage` checks go.
    `IsUsable` / `CanScroll` follow. `ShouldBeActive` becomes `DesiredTarget(rec)`. It returns the
    picked list or nil, and checks: setup done, window open (not closed since the open event) and
    visible, gamepad style, `IsEnabled`, not `IsBlocked` (an error counts as blocked), and
    `PickTarget`. Focus, combat and the Blizzard signal are **not** in it: focus gates only the
    hint, combat gates only the call, and the guard replaces the old Blizzard check.
  - **Deleted:** `StepList`, `Step`, `Activate`, `Release` as written, the stick frame
    (`rec.frame`), `rec.driver`, the `ScrollList.NewStickDriver` requirement in `CanSetUp`,
    `GetStickFrame`, `IsActive`, and the "release on PLAYER_REGEN_DISABLED" behaviour (combat now
    freezes instead).
  - **New:** `ActiveFrame()` (`SmartNavigation:GetActiveFrame()` under `pcall`; a table or nil),
    `Send(rec, list)` and `Sync(rec, fromPoll)`, all below. New read-only status:
    `StickScroll.GetRegisteredList(key)` (the last-sent list, or nil). Tests use it in place of
    `IsActive`.
- **The call:** `Send(rec, list)` reads the window as `_G[entry.frameName]` and the box as
  `list and list.ScrollBox` at call time. It calls `SmartNavigation:SetScrollFrameForFrame(window,
  box)` inside a function run through `pcall`. Only frame and box are passed, never a function or a
  table of ours. It records `rec.sentList = list` (nil for nil) once the call returns, and also when
  the pcall fails: a missing object or method counts as "sent", so it isn't retried every poll. The
  coder records this choice. `Send` itself returns at once when `CallBlocked()` is true, so no code
  path can call in combat.
- **Combat gate for the call** (user decision 2026-11-29, spec "Combat & taint"): `CallBlocked()` is
  true when `InCombat()` (the `PLAYER_REGEN_DISABLED` flag or `InCombatLockdown()`) **or** Blizzard's
  wrapper validator would refuse the call. That second check is
  `C_RestrictedActions.IsAddOnRestrictionActive(Enum.AddOnRestrictionType.Combat)`
  (SecureHelper.lua:14-15, :26-28), read under `pcall`, at call time, and only when
  `C_RestrictedActions`, its `IsAddOnRestrictionActive` function and `Enum.AddOnRestrictionType.Combat`
  all exist. If any piece is missing, or the pcall fails, that check is ignored and the usual combat
  check alone decides. Only exactly `true` counts as active. The API exists on Forever: it is in the
  export at `Blizzard_APIDocumentationGenerated/RestrictedActionsDocumentation.lua:55-68`, and
  `Combat` = 0 at `RestrictedActionsConstantsDocumentation.lua:19-26`. Its documentation says it
  "will always return false during dispatch of ADDON_RESTRICTION_STATE_CHANGED", so Sofabound
  doesn't register that event or call from it. `Sync` uses `CallBlocked()` wherever it checks
  combat (step 2), and so does the close handler. The hint follows `InCombat()` as before. Catch-up
  when only the restriction was active (no `PLAYER_REGEN_ENABLED` fires) comes from the poll.
- **Sync(rec, fromPoll)** is the only caller of `Send` except the close handler:
  1. `desired = DesiredTarget(rec)`.
  2. If `CallBlocked()`: no call. Update the hint from `rec.sentList` (the frozen registration) and
     return.
  3. If `rec.guard == "blizzard"`: no call, hint hidden, return.
  4. **Guard** (once per visit, before the first non-nil send): if `rec.guard == nil` and desired is
     non-nil: when `ActiveFrame() == window` and `BlizzardScrolling()`, set `rec.guard =
     "blizzard"`, hide the hint and return. Otherwise set `rec.guard = "checked"`. An unreadable
     signal counts as not owned.
  5. If the desired box differs from the last-sent box: `Send(rec, desired)`.
  6. Else, **re-send** only when `fromPoll`, desired is non-nil, `ActiveFrame() == window` and
     `not BlizzardScrolling()`: `Send(rec, desired)`. At most once per poll tick, and never from
     events.
  7. Update the hint.
- **Visits:** `rec.guard` is reset to nil on the open event and at setup, when a visit starts.
  `PLAYER_REGEN_ENABLED` doesn't reset it.
- **Close (`AUCTION_HOUSE_CLOSED`):** `rec.open = false`, hint hidden. If not `CallBlocked()`:
  `Send(rec, nil)`. Otherwise set `rec.pendingClear = true` instead (spec: no call in combat). In
  both cases forget `rec.sentList` (nil) and reset `rec.guard`. On `PLAYER_REGEN_ENABLED` and on
  each poll tick, if `pendingClear` is set, `CallBlocked()` is false and the AH hasn't reopened
  (`rec.open ~= true`), send nil once, then clear the flag. A reopen also clears the flag.
  Accepted edge: if the AH reopens in combat and Blizzard had somehow kept the old panel with our
  box, the guard could take our stale registration for Blizzard's. Blizzard drops the panel on
  close (:869-898), so this shouldn't happen. It is noted in the header.
- **Combat:** `PLAYER_REGEN_DISABLED` only sets the flag. Nothing is released or sent, and the hint
  keeps following `rec.sentList` (focus, range, thumb). `InCombat()` stays `combat or
  InCombatLockdown()`. `PLAYER_REGEN_ENABLED` runs pending setup, the pending clear, then
  `Sync` for every record (catch-up). `SettingsChanged` and the event handlers stay out-of-combat
  only as today. In combat the poll still runs but `Sync` makes no call (step 2).
- **Hint:** parented to `UIParent` (the stick frame is gone). It is still Sofabound's own unnamed,
  mouse-disabled frame, anchored with one `SetPoint` to the thumb and never parented to it. It is
  shown when all of these hold, otherwise hidden: `rec.sentList` is non-nil, the guard isn't
  "blizzard", `TabSwitch.IsControllerFocused(entry.focusKey)` is true,
  `CanScroll(rec.sentList)` (range > `MIN_RANGE`), `rec.hintAtlas`, and the thumb is visible. The
  atlas is re-read on event-driven syncs and when `sentList` goes from nil to a list, not on every
  poll. In combat it only moves or re-layers our own frame, relative to a non-protected thumb
  (MinimalScrollBar). The coder confirms in the export that the thumb isn't protected.
- **Poll:** runs while the window is open or visible, while `rec.sentList` is non-nil, or while
  `rec.pendingClear` is set (so a pending clear can still happen when only the restriction blocked
  it). Each tick calls `Sync(rec, true)`.
- **Static whitelist (T5)**, in `tests/static_spec.lua`'s spec 020/021 block. Only in
  `StickScroll.lua`, and only on the bare object name `SmartNavigation`:
  - `SmartNavigation:GetCurrentButton()` and `SmartNavigation:GetActiveFrame()`: no arguments, not
    chained (`.`, `:`, `[`, `(` after the `)`), no assignment later on the line. Comparisons such as
    `== window` are fine.
  - `SmartNavigation.rightStickScrolling`: read only (unchanged rule).
  - `SmartNavigation:SetScrollFrameForFrame(`: a method call with arguments. The argument text may
    not name `SmartNavigation` again. The call is not chained after its closing `)` and its result
    is not assigned (`x = SmartNavigation:SetScrollFrameForFrame(...)` is flagged). The coder states
    how the closing parenthesis is found (balanced on the line). Multi-line calls aren't supported,
    and the code must keep the call on one line.

  Still banned: `SetScrollFrameForFrame` anywhere else, in other files, as a field read
  (`SmartNavigation.SetScrollFrameForFrame`), or through an alias. Also every `*SelectButton`,
  `SetRightStickScrollingEnabled` (it is wrapped too, but the spec bans it; add it as a whole
  identifier banned in every file), field writes, aliases (`local nav = SmartNavigation`,
  `_G.SmartNavigation`), `SmartNavigationMixin`, and `SmartNavigation_*` (all files). The CVar
  and ignore-template allowances stay.
- **Stick-file static checks (T6)**, the `STICK_FILES` block:
  - **Add, code only (comments stripped, so the header can name the rules):** `EnableGamePadStick`,
    `OnGamePadStick`, `NewStickDriver`, `SetScrollPercentage`, `GetDerivedScrollOffset`,
    `SetRightStickScrollingEnabled` (AC9/AC10).
  - **Keep:** bindings, hooks, `GamepadScrollBarHint`, `GamepadMode`, `C_AuctionHouse`, the cursor
    setters, and the list/bar/track/thumb field rules.
  - **Narrow:** `SCROLL_PIECE_FIELDS.box` to `GetDerivedScrollRange` only. `SCROLL_NAMES_ALLOWED`
    drops `GetDerivedScrollOffset` / `SetScrollPercentage` and adds `SetScrollFrameForFrame`
    (its "Scroll" would otherwise trip the capitalised-Scroll rule) and any new Sofabound names
    containing "Scroll".
  - **Replace** the rev-1 "not vacuous" assertions (`pcall(box.SetScrollPercentage…)`,
    `GetDerivedScrollOffset`) with ones that find the `SmartNavigation:SetScrollFrameForFrame(`
    call, the `GetActiveFrame()` read, `local box = list.ScrollBox`, and still exactly one
    `:SetPoint(` (the hint).
  - **Update** the flags/allows self-tests to match: `box:SetScrollPercentage(…)` now flagged,
    `frame:EnableGamePadStick(true)` flagged, `ScrollList.NewStickDriver(` flagged.

  T6 also adds, in the T5 smart-navigation block, the non-vacuous assertion that `StickScroll.lua`
  contains `SmartNavigation:SetScrollFrameForFrame(` and `SmartNavigation:GetActiveFrame()`. It
  can't go in T5, because the file doesn't have them before T6.
- **Stub** (T5), `wow.MakeSmartNavigation()` extended. Written from the export, not copied:
  - State: `panels` (frame → `{ currentScrollFrame }`), `activeFrame`, `rightStickScrolling`,
    `currentButton`.
  - `GetActiveFrame()`: method-call check, returns `activeFrame`.
  - `SetScrollFrameForFrame(frame, box)`: method-call check. Every call is recorded in
    `wow.smartNavigationScrollCalls` as `{ frame, box, inCombat = wow.inCombat }`. When the wrapper's
    validator would refuse (`wow.inCombat`, or the stub's Combat restriction below is active), it
    models the refusal: recorded with `refused = true`, an entry
    `{ kind = "SetScrollFrameForFrame", inCombat = true }` is added to the existing `wow.blocked`
    list (wow_stubs.lua:135, the stubs' in-combat refusal log), and nothing changes. Existing tests
    that assert `wow.blocked` is empty then also catch a combat call. Out of combat: no panel → no-op. Same value → no-op. Else store it, and if `frame ==
    activeFrame`, set `rightStickScrolling = (box ~= nil)`.
  - Helpers: `wow.SetSmartNavigationPanel(frame, present)` (adding creates an empty panel, removing
    drops it, as RemovePanelInfo does) and `wow.SetSmartNavigationActiveFrame(frame)` (models
    SetActiveFrame: flag false, then true if the new frame's panel has a `currentScrollFrame`; nil
    → no active frame). `wow.SetSmartNavigationScrolling(v)` stays for the guard tests (Blizzard
    owning it).
  - Every other capitalised method (`SelectButton`, `SetRightStickScrollingEnabled`,
    `SetTargetButtonForFrame` …) is still a recorder that raises, and every write still raises.
    Reset between tests as today.
- **Restriction stub** (T5), checked against the export (RestrictedActionsDocumentation.lua:55-68,
  RestrictedActionsConstantsDocumentation.lua:19-31):
  - Opt-in `wow.InstallRestrictedActions()` gives a global `C_RestrictedActions` with
    `IsAddOnRestrictionActive(type)`. It returns a plain boolean per type (all false at start) and
    logs each call in `wow.restrictionReads`.
  - `wow.SetAddOnRestriction(type, active)` sets one type.
  - `Enum.AddOnRestrictionType = { Combat = 0, Encounter = 1, ChallengeMode = 2, PvPMatch = 3,
    Map = 4, Chat = 5 }` is added to the stubs' existing `Enum`, also only on install.
  - Without the install, both are absent, which is the "missing → ignore" case. Add
    `C_RestrictedActions` to the globals reset list (wow_stubs.lua near :73-119).
  - Tests can make it raise (e.g. `wow.SetAddOnRestriction("raise")` or a documented field) to cover
    the pcall path.
- **Tooltip** (T7, spec "Settings page"): "While using a controller in the Auction House, the right
  stick scrolls the list under the cursor (or the main list)."
- **CHANGELOG 0.8.2** (T7, AC14). The current entry says the stick scrolls the list the cursor is in
  or the main list, faster the further you tilt. That is still true, but it doesn't say it is now
  Blizzard's own scrolling, which keeps the D-pad in step. Suggested wording (Blizzard-style, the
  coder may polish): "At the Auction House, the right stick now scrolls the lists on a controller,
  the same way it does in Blizzard's own windows like the quest log and mail. It scrolls the list
  your cursor is in, or the main list otherwise, and the D-pad keeps working afterwards." The
  second bullet ("You can turn this off …") stays. The heading and date stay.

## T5: Model Blizzard's scroll registration in the stubs and whitelist it for StickScroll.lua
- Depends on: none (parallel with T7)
- Files: tests/wow_stubs.lua (edit: `MakeSmartNavigation` and helpers, the new
  `InstallRestrictedActions` / `SetAddOnRestriction`, the globals reset list, header comment at :27-28),
  tests/stubs_spec.lua (edit: the `MakeSmartNavigation` block at :4750ff and the export-fidelity
  test at :4865ff), tests/static_spec.lua (edit: the spec 020/021 smart-navigation block only,
  :72-125 and :420-501)
- Do:
  1. Extend the stub as in Design decisions "Stub". Each modelled behaviour gets a file:line comment
     to the export (SmartNavigation.lua :826-844, :904-935, :1017-1030, :1874-1878; SecureHelper.lua
     :26-28, :162-191). Keep the read log (`smartNavigationReads`), and keep the raising recorders
     for every other method. The existing test that expects `SetScrollFrameForFrame` to raise
     (stubs_spec :4779-4782) changes to expect a recorded call. Also add the restriction stub
     (Design decisions "Restriction stub"). The stub's `SetScrollFrameForFrame` refuses when that
     stub's Combat restriction is active, as well as in combat. `.luacheckrc` is not T5's file; T6
     adds the global there, and the stubs file doesn't need it.
  2. Extend the export-fidelity test (pending without the export). It should check that the export
     still has the `SetScrollFrameForFrame` body (`GetPanelInfo(inFrame, true)`,
     `if panelInfo.currentScrollFrame ~= inScrollFrame then`,
     `self:SetRightStickScrollingEnabled(inScrollFrame ~= nil);`), the
     `SecureHelper:WrapFunction(SmartNavigationMixin.SetScrollFrameForFrame)` line, `GetActiveFrame`
     returning `self.activeInfo.frame`, `SetActiveFrame`'s `if self.activeInfo.currentScrollFrame
     then`, and `SecureHelper.lua`'s default validator (`IsAddOnRestrictionActive(CombatAddOnRestriction)`
     and `local CombatAddOnRestriction = Enum.AddOnRestrictionType.Combat;`). It should also check
     the API documentation (`Name = "IsAddOnRestrictionActive"`, and the `Combat` field with
     `EnumValue = 0` in RestrictedActionsConstantsDocumentation.lua).
     If any of these changed, the test fails, so the stub is re-checked after a patch.
  3. Narrow the smart-navigation check as in Design decisions "Static whitelist". Move
     `SetScrollFrameForFrame` out of the every-file `STACK_SPLIT_NAMES` ban into the
     StickScroll-only rule, and add `SetRightStickScrollingEnabled` as a whole identifier banned
     everywhere. Update the block's comment and the `it(...)` titles ("two reads" → the four
     allowed uses).
  4. Self-tests (in the block at :446-501):
     - **Allowed in StickScroll.lua:** `pcall(Register)` where the line is
       `SmartNavigation:SetScrollFrameForFrame(window, box)`, `if SmartNavigation:GetActiveFrame()
       == window then`, and the existing reads.
     - **Flagged in StickScroll.lua:** `SmartNavigation.SetScrollFrameForFrame(w, b)`,
       `x = SmartNavigation:SetScrollFrameForFrame(w, b)`,
       `SmartNavigation:SetScrollFrameForFrame(w, b):Show()`,
       `SmartNavigation:SetScrollFrameForFrame(SmartNavigation, b)`, `SmartNavigation:GetActiveFrame(1)`,
       `SmartNavigation:GetActiveFrame().x = 1`, `SmartNavigation:GetActiveFrame():Hide()`,
       `SmartNavigation:SetRightStickScrollingEnabled(true)`, `SmartNavigation:SetTargetButtonForFrame(f, b)`,
       `local f = SmartNavigation.SetScrollFrameForFrame`, and a bare `SetScrollFrameForFrame(w, b)`.
     - **Flagged in other files** (`StickScrollWindows.lua`, `Core.lua`, no file): each allowed
       form, plus `SetRightStickScrollingEnabled` in a comment and in code.
  5. Don't touch the `STICK_FILES` block (:553-676); T6 owns it.
- Acceptance:
  - AC10 (whitelist part): the check allows exactly the four uses in `StickScroll.lua` and nothing
    elsewhere, and the self-tests above pass. The current `StickScroll.lua` (rev 1, only the two
    reads) still passes.
  - AC1/AC5/AC12 (stub part): stubs_spec shows that, in the stub, a call with no panel does nothing;
    a call on the active frame's panel turns the flag on and nil turns it off; a call on a
    non-active panel stores but leaves the flag; a later `SetSmartNavigationActiveFrame` to that
    panel turns the flag on; repeating the same value is a no-op; dropping the panel and re-adding
    it gives an empty panel; a call in combat, or while the stub's Combat restriction is active, is
    recorded as refused (in `wow.blocked`) and changes nothing; and the other methods and writes
    still raise. The restriction stub is absent until installed, answers per type, logs reads, and
    resets between tests.
  - AC14 (part): luacheck clean. busted with the export: 0 failures, 0 pending. All other existing
    tests pass untouched, including the rev-1 `stick_scroll_spec.lua`, because nothing in
    `Sofabound/` changes.
- Tests: tests/stubs_spec.lua (stub behaviour table above, export fidelity), tests/static_spec.lua
  (self-tests above).
- Sensitive: yes (test-only, but it defines the static whitelist for Blizzard's SecureHelper-wrapped
  setter and the stub every later safety test relies on; the security reviewer should check the
  whitelist isn't looser than the spec)
- Status: done
- Record:
  - Completed: 2026-11-29
  - Files: tests/wow_stubs.lua (edit), tests/stubs_spec.lua (edit), tests/static_spec.lua (edit: smart-navigation block)
  - Review rounds: 1 (approved first round; nits only)
  - Coder model: opus (sensitive)
  - Security: PASS (three low findings left open, below)
  - Tests: SmartNavigation scroll-registration stub (panels, active frame, combat/restriction refusal) + InstallRestrictedActions stub, 14 stub tests + export fidelity check; narrowed whitelist with self-tests; luacheck clean, busted 2490 passing, 0 pending
  - Decisions: in StickScroll.lua only code (not comments) is checked for SetRightStickScrollingEnabled; the setter call must sit alone on one line with no `=` before it, no `function`/`{`/SmartNavigation in its args, nothing chained after
  - Open nits: setter args not limited to two plain names (`(w, b, x)` / `(UIParent, t)` pass) and a `)` inside a string fools the paren matcher; result may be returned/passed on; restriction-only refusals logged as inCombat = true; `_G["Smart".."Navigation"]` and `--` inside strings not caught (regex limits)
  - Unverified: whether the client raises the Combat restriction exactly during combat lockdown
  - Carry to T6: put the call alone on its line inside a named function wrapped by pcall (`local ok = pcall(function() ... end)` on one line is flagged); header prose may name the call only in the full form `SmartNavigation:SetScrollFrameForFrame(window, box)` with nothing after `)`; tests expecting a non-true restriction value should use nil/false (truthy values are refused by the stub)

## T6: Register the AH list with Blizzard instead of driving the stick
- Depends on: T5
- Files: Sofabound/StickScroll.lua (edit: rework), Sofabound/StickScrollWindows.lua (edit: header
  comment only), tests/stick_scroll_spec.lua (edit: rewrite the wiring block, delete the StepList
  block), tests/static_spec.lua (edit: the `STICK_FILES` block at :553-676, plus the two
  non-vacuous assertions in the smart-navigation block), .luacheckrc (edit: the `SmartNavigation`
  comment at :141-145, and a new read-only `C_RestrictedActions` entry; `Enum` is already there at
  :83)
- Do:
  1. Rework `StickScroll.lua` as in Design decisions ("What happens to StickScroll.lua", "The
     call", "Sync", "Visits", "Close", "Combat", "Hint", "Poll"). Keep the keep-list as it is. Delete
     the delete-list, with no leftover dead code or unused locals (luacheck).
  2. Rewrite the header to the rev-2 rules:
     - the four allowed smart-navigation uses, and that the setter is SecureHelper-wrapped, called
       out of combat only, under pcall, with only the AH frame and a ScrollBox field;
     - a refused call isn't a Lua error, so the combat gate is the protection;
     - only `GetDerivedScrollRange` on a ScrollBox, and only for the hint;
     - no stick input, no ScrollBox scrolling, no camera handling (in prose, without the banned
       identifiers);
     - the hint rules, the Blizzard guard, the re-send rule, the combat freeze and the reopen edge;
     - the AC8 and AC13 manual checks (D-pad after stick scrolling; buy item, buy commodity via spec
       006, post, cancel, Escape; no "Interface action failed", `ADDON_ACTION_BLOCKED` or Lua error;
       note the first-open delay and whether the Buy dialog takes the active frame).
  3. `StickScrollWindows.lua`: fix the header line that says StickScroll scrolls "through the three
     ScrollBox methods". Now StickScroll registers the list with Blizzard and draws the hint. No code
     change.
  4. `.luacheckrc`: update the comment on `SmartNavigation` to name the four uses. Add
     `C_RestrictedActions`, with a comment that it is read only, for `IsAddOnRestrictionActive(Combat)`
     before the call in StickScroll.lua (spec 021), and its export reference. No other new globals
     are expected. If the coder reads `AuctionHouseFrame` directly instead of through `_G`, it needs
     whitelisting (prefer `_G[entry.frameName]`, as today).
  5. Static: as in Design decisions "Stick-file static checks". The coder states what each new check
     matches.
  6. Tests: rewrite `tests/stick_scroll_spec.lua`'s wiring block around
     `wow.smartNavigationScrollCalls`, `GetRegisteredList`, the panel and active-frame helpers.
     Delete the StepList tests and every stick, driver and camera test. Keep the T2 registry,
     defaults, lists, `BlizzardScrolling`, `CurrentButton` and `PickTarget` tests (adjust the
     `ScrollBoxOf` "missing method" cases to the single-method rule).
- Acceptance (each unit unless marked):
  - AC1: AH open in gamepad mode, out of combat, panel present → exactly one call `(ah,
    lists.browse.ScrollBox)`. Further polls with nothing changed → no call. A change in target →
    one call with the new box. Manual: smooth scrolling (test plan).
  - AC2: cursor in categories → the next poll calls with the categories box. Back in results →
    results box. The fallback order is covered by the kept PickTarget tests.
  - AC3: each of setting off (`SettingsChanged`), mouse style (`INPUT_DEVICE_INTERFACE_TRANSITION`),
    Buy dialog visible, quantity picker open, no visible list → one call with nil. Each restore →
    one call with the box again. `AUCTION_HOUSE_CLOSED` → a nil call, `GetRegisteredList` nil, and
    the next `AUCTION_HOUSE_SHOW` registers again.
  - AC4: in combat, after `PLAYER_REGEN_DISABLED` and also with lockdown alone, cursor moves, modal
    opens, setting off, mouse mode and AH close make zero calls (no refused calls recorded in the
    stub). `PLAYER_REGEN_ENABLED` applies the latest desired state in one call. A close in combat
    sends nil after combat only if the AH hasn't reopened. The hint keeps following the frozen
    target in combat.
    - **Restriction gate** (user decision): with `wow.InstallRestrictedActions()` and the Combat
      restriction active but no lockdown and no `PLAYER_REGEN_DISABLED`: target changes, modals,
      setting off and AH close make zero calls and nothing in `wow.blocked`. When the restriction
      clears, the next poll applies the latest state in one call, including a pending clear after
      a close.
    - Other restriction types (e.g. `Encounter`) active alone don't block.
    - With `C_RestrictedActions` or `Enum.AddOnRestrictionType` missing, or
      `IsAddOnRestrictionActive` raising or returning a non-true value, only the usual combat check
      decides, with no error.
    - The restriction is read with the Combat value (`wow.restrictionReads`), and only before a call.
  - AC5: target registered while the AH wasn't active (flag stays false). The AH becomes the active
    frame without a panel, and the panel is re-added with no scroll frame: the next poll re-sends
    once, and the flag turns true. Events never re-send. At most one re-send per poll tick.
  - AC6: AH active and flag already true at the visit's first would-be call → no call for the whole
    visit, even as the target changes, and no hint. Next visit (close + show) with the flag false →
    registers. Unreadable `SmartNavigation` → counts as not owned.
  - AC7: hint centred on `GetRegisteredList()`'s thumb, one strata step above it (existing strata
    tests adapted). Hidden when: not registered, focus lost (registration kept: no nil call), range
    ≤ 0.01, no atlas, thumb hidden or missing, guard "blizzard". Moves when the registered list
    changes. Parented to UIParent, not to the thumb.
  - AC9: static: no `EnableGamePadStick`, `OnGamePadStick`, `NewStickDriver`,
    `SetScrollPercentage` or `GetDerivedScrollOffset` in either StickScroll file. Unit: no ScrollBox
    `percentageCalls` on any AH list after polls, cursor moves and `wow.FireGamePadStick("Camera",
    0, 1)`. That stick event isn't consumed by Sofabound (returns true). `scroll_list_spec.lua` and
    `ring_editor_scroll_spec.lua` pass untouched.
  - AC10: the stick-file checks and the smart-navigation block pass. The stub records no other
    smart-navigation method call and no write.
  - AC11 (behaviour part): toggling the setting off and on out of combat sends nil and then the box
    at once. In combat it waits for `PLAYER_REGEN_ENABLED`.
  - AC12: missing `SmartNavigation`, missing `SetScrollFrameForFrame` / `GetActiveFrame`, a raising
    method, missing AH, missing lists or ScrollBox, missing AHBuyConfirm / AHQuantityPicker →
    no error, no retry storm (at most one attempt per target change), setup still "done" where the
    AH exists. Spec 004/006/020 tests pass unchanged.
  - AC14 (part): luacheck clean. busted with the export: 0 failures, 0 pending.
- Tests: tests/stick_scroll_spec.lua (as above), tests/static_spec.lua (as above).
- Sensitive: yes (calls Blizzard's SecureHelper-wrapped smart-navigation setter from addon code,
  combat gating where a refused call is silent to `pcall`, reads Blizzard's active frame, and
  anchors a frame to Blizzard's thumb in combat)
- Status: done
- Record:
  - Completed: 2026-11-29
  - Files: Sofabound/StickScroll.lua (edit: reworked), Sofabound/StickScrollWindows.lua (edit: header), .luacheckrc (edit), tests/stick_scroll_spec.lua (edit), tests/static_spec.lua (edit: STICK_FILES block + two smart-navigation asserts)
  - Review rounds: 1 (approved first round; nits only)
  - Coder model: opus (sensitive)
  - Security: PASS (no findings)
  - Tests: wiring block rewritten (registration per AC1–AC7, AC9–AC12, combat + Combat-restriction gate, guard, re-send, open/close/reopen, hint gating), StepList/driver/camera tests removed, after_each asserts no blocked calls or smart-navigation writes; STICK_CODE_BANNED static check; luacheck clean, busted 2504 passing, 0 pending
  - Kept/deleted: kept registry, CurrentButton, PickTarget, poll, events, setup, hint (now parented to UIParent); deleted StepList, Step/Activate/Release, stick frame and driver, GetStickFrame, IsActive, release-on-combat; new ActiveFrame, Register, CallBlocked, Send, BlizzardOwns, Sync, FlushPendingClear, OnClose, GetRegisteredList
  - Decisions: restriction read only when a call is due; guard takes over only when nothing of ours is registered; close sends nil only if ours is registered; a failed pcall counts as sent
  - Open nits: header (:56-58) says a failed pcall isn't retried every poll, but the re-send rule retries once per tick while the AH is active and the flag is off; unreachable `rec.open == true` branch in FlushPendingClear (defensive, uncommented); StickScroll.lua:27 over-long header line
  - Unverified: everything in game (AC8 D-pad after scroll, AC13 buy/post/cancel/Escape); whether the Combat restriction tracks lockdown exactly; first-open delay before Blizzard creates the AH panel

## T7: Update the stick-scrolling tooltip and the 0.8.2 changelog entry
- Depends on: none (parallel with T5; T6 doesn't need it)
- Files: Sofabound/Settings.lua (edit: `STICK_TOOLTIP` at :70-71 only), tests/settings_spec.lua
  (edit: the `STICK_TOOLTIP` constant at :19-20 only), CHANGELOG.md (edit: the 0.8.2 entry only)
- Do:
  1. Set the tooltip to the spec's text exactly (Design decisions "Tooltip"), in both the code and
     the test constant.
  2. Rewrite the 0.8.2 entry's first bullet as in Design decisions "CHANGELOG 0.8.2". Keep the
     heading, the date and the second bullet. Don't touch the version anywhere (TOC, Core).
  3. No other Settings.lua change. The header already says the callback only calls
     `StickScroll.SettingsChanged()`, which T6 keeps.
- Acceptance:
  - AC11 (tooltip part): the checkbox's tooltip equals the spec text (existing settings_spec
    assertion, new constant).
  - AC14 (CHANGELOG part): the 0.8.2 entry describes Blizzard-style scrolling with the D-pad in step
    and no longer implies Sofabound's own stick handling. Version still 0.8.2. luacheck clean,
    busted with the export: 0 failures, 0 pending.
- Tests: tests/settings_spec.lua (constant only).
- Sensitive: no (text only)
- Status: done
- Record:
  - Completed: 2026-11-29
  - Files: Sofabound/Settings.lua (edit), tests/settings_spec.lua (edit), CHANGELOG.md (edit)
  - Review rounds: 1 (approved first round; no findings)
  - Coder model: sonnet
  - Security: not required (Sensitive: no)
  - Tests: tooltip constant updated; luacheck clean, busted 2475 passing, 0 pending (with T5 in progress in the tree)
  - Open nits: none
  - Unverified: tooltip text in the real Options window

### Acceptance criteria map (revision 2)
- AC1: T5 (stub), T6 (unit; manual in the test plan)
- AC2: T6 (kept PickTarget tests plus poll switching; manual)
- AC3: T6
- AC4: T6 (combat and the Combat restriction gate), T5 (stub records refused calls; restriction stub)
- AC5: T5 (stub panel and active-frame model), T6
- AC6: T6
- AC7: T6 (unit; manual)
- AC8: manual only. T6's header lists it, and it goes to the addon-tester's plan.
- AC9: T6 (static and unit). ScrollList and the Add picker tests stay untouched.
- AC10: T5 (smart-navigation whitelist), T6 (stick-file checks, non-vacuous assertions)
- AC11: T7 (tooltip), T6 (immediate and after-combat effect), T4 (checkbox, done)
- AC12: T5 (stub no-op without a panel), T6
- AC13: manual only. T6's header lists the steps, and it goes to the addon-tester's plan.
- AC14: T7 (CHANGELOG), every task (luacheck, busted 0 pending). The version stays 0.8.2, and no
  task touches it (the release step skips).

### Gaps (revision 2)
None. AC8 and AC13 are manual-only by the spec and go to the test plan.

### Questions for the user (revision 2)
None open. The user answered the extra combat check on 2026-11-29: check both. Before the call,
"in combat" means `InCombatLockdown()` or the Combat addon restriction, the latter only when the
API exists. This is built into T5 (stub) and T6 (`CallBlocked`, tests, `.luacheckrc`).
