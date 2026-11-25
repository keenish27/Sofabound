# Tasks for 004: Controller bumper tab switching for more windows
Spec: docs/specs/004-controller-tab-cycling.md

Sensitive areas: focus hooks and taint from Couchcraft code running in Blizzard's controller
UI, the Auction House, and override key bindings. Blizzard's tab component binds the
bumpers through `SetOverrideBindingClick`, which is protected in combat. That's why the
spec turns the feature off during combat (AC13). T2 through T6 are `Sensitive: yes`.

Parallelism: none in practice. T1 must come first. T2 depends on T1. T3 to T6 each add a
new file but also edit the shared `Couchcraft/Couchcraft.toc`, `.luacheckrc` and
`tests/wow_stubs.lua`, so they run one after another in the order listed. The order puts
the riskiest window, the Auction House, first, so its taint result shows up early.

Release: the 0.3.0 bump and CHANGELOG entry (AC11) are done by `/build-ticket`'s release
step after T6. There's no task for them.

## Design decisions made here (from Blizzard's exported UI code)

Reference paths are under `/Applications/World of Warcraft/_forever_/BlizzardInterfaceCode/Interface/AddOns/`.
Read them to confirm names. Never copy them into the repo.

1. **How we detect controller focus for windows without `FocusGamepad`** (Auction House,
   Collections, Group Finder). This is the decision the spec left to a task.
   - The approach: register an `EventRegistry` callback for `"Gamepad.RefreshFrameFocus"`.
     `GamepadFrameControlsManagerMixin:RefreshFocus()` fires it after every focus change:
     after `FocusFrame`, `FrameShown`, `FrameHidden` and `SetUIFocusState(true/false)`
     (`Blizzard_GamepadSharedUtility/FrameControlsManager.lua`). In the callback, a window
     has controller focus when all of these hold:
     - `GamepadMode.FrameControlsManager:GetActiveFrame() == window`
     - `GamepadMode.FrameControlsManager.isUIFocused` is true. There's no getter, so this is
       a read-only field read.
     - `window:IsShown()`
     All three windows are opened through `ShowUIPanel`. The manager subscribes to that
     through `UIParentPanelManager.ShowUIPanel` / `HideUIPanel` / `ForcePanelHide`, so they
     already go through this path. Blizzard's own `PromptedBindingFooter` and
     `CompactRaidFrameManager` listen to the same event.
   - Why it's the taint-safest option:
     - `CallbackRegistryMixin:TriggerEvent` runs callbacks through `secureexecuterange` /
       `securecallfunction` (`Blizzard_SharedXMLBase/CallbackRegistry.lua`). Couchcraft's
       taint stays inside its own callback and doesn't flow back into the manager.
     - We write nothing to Blizzard frames or to the manager. We don't replace or assign
       any method.
   - Options we rejected:
     - Assigning `FocusGamepad` / `UnfocusGamepad` onto the three frames. The spec calls this
       the last resort. The manager calls these inside `securecallfunction`, but the methods
       themselves would be tainted.
     - `hooksecurefunc` on `GamepadFrameControlsManagerMixin`'s `FrameShown` / `FrameHidden`.
       Those are wrapped by `SecureHelper:WrapFunction` precisely to keep taint away, so
       hooking them is riskier than an event callback.
     - `HookScript("OnShow")` on the windows. That only tracks showing, not controller focus.
   - Mode switch (controller to mouse while a window is open): when the gamepad UI shuts
     down, the manager runs `ResetVars()` without firing the event. So we also listen to
     the game event `INPUT_DEVICE_INTERFACE_TRANSITION` and re-evaluate. During that check,
     a window only counts as focused if `C_InputInterfaceStyle.GetCurrentStyle() ==
     Enum.InputDeviceInterfaceType.Gamepad`. Blizzard's `InputUtil.IsGamepadUIEnabled()`
     checks the same thing; call the C_ API directly rather than InputUtil. Whether addons
     can register this event on Forever is **unverified** (see "Unverified on Forever"
     below). The test plan must cover a mode switch.
   - Communities: per the spec, use `hooksecurefunc(CommunitiesFrame, "FocusGamepad", …)`
     and `"UnfocusGamepad"`, not the event. The manager calls `UnfocusGamepad` while
     `focusedFrame` still points at the window, so mixing the two sources would get it
     wrong. Each registry entry declares exactly one focus source.
2. **Reusing Blizzard's component.** For each window, Couchcraft creates its own child frame
   with `CreateFrame("Frame", <name>, <parent>, "GamepadTabIndicatorsTemplate")` and calls
   `:SetUpTabs(tabs)`. It shows the frame on focus and hides it on unfocus, as
   `CharacterFrameMixin:FocusGamepad` / `UnfocusGamepad` do with `self.TabIndicators`
   (`Blizzard_UIPanels_Game/Camelot/CharacterFrame.lua`).
   - The frame **must have a global name**. The template's `OnLoad` binds the bumpers with
     `AddButtonBinding(GAMEPAD_SHOULDER_LEFT, self.LeftTabButton:GetName())`, and the child
     names come from `$parentLeftTabButton`. Use `CouchcraftTabIndicators_<Key>`, for
     example `CouchcraftTabIndicators_AuctionHouse`. CLAUDE.md Conventions and the spec
     allow global frame names that start with `Couchcraft`. It isn't a Lua assignment, so
     luacheck doesn't see it.
   - The component's `OnShow` / `OnHide` call `GamepadMode.ActivateBindingGroup` /
     `DeactivateBindingGroup`. That ends in `SetOverrideBindingClick` /
     `SetOverrideBinding(UIParent, …)` (`InputBindingStack/InputButtonBinding.lua`,
     `InputBindingManager.lua`), which is **protected in combat**. Couchcraft runs tainted,
     so showing or hiding our frame in combat would raise `ADDON_ACTION_BLOCKED`. Hiding
     the parent window in combat would hide our child too. Per the spec ("Off during
     combat", AC13), T2:
     - never shows the indicators in combat;
     - hides them on `PLAYER_REGEN_DISABLED` (protected calls are still allowed in that
       handler);
     - re-evaluates on `PLAYER_REGEN_ENABLED`, showing them again if the window still has
       focus;
     - sets nothing up while in combat.
3. **How each window's tabs fit** (checked against Forever's code):
   - **Auction House**: `AuctionHouseFrame.Tabs` are standard `PanelTemplates` buttons
     (`PanelTemplates_SetNumTabs(self, #self.Tabs)`, `PanelTemplates_SetTab(self, tab)` in
     `SetDisplayMode`). The component works unchanged: parent is `AuctionHouseFrame`,
     horizontal.
   - **Group Finder**: the spec was corrected to match this after planning, and the user
     confirmed the adapter.
     - Forever loads the Mainline family files, and `LFGVANILLA_SETTING_MODERN_STYLE = true`
       (`Mainline/LFGVanilla_Constants.lua`). `UpdateTabs()` therefore **hides** the bottom
       `Tab1`..`Tab3`, and the visible tabs are the side tabs `ListingTab`, `BrowsingTab`
       and `WhoListingTab`.
     - Those side tabs are `Frame`s (`LargeSideTabButtonTemplate` with a custom mouse-up
       handler), not `Button`s. The component's `ClickCurrentTab` therefore can't use
       `:Click()`.
     - Selection state is still `PanelTemplates`: `LFGParentFrame.selectedTab`, with tab
       IDs 1 to 3. So the component's current-tab tracking works. Only the click needs an
       adapter: call the global `LFGParentFrameTab<ID>_OnClick()`, which is what the tabs
       do. The local `LFGParentFrame_SetActiveTab` can't be reached.
   - **Collections**: side tabs in `CollectionsJournal.TabContainer.Tabs`. The custom
     mouse-up handler calls `CollectionsJournal_ClickTab(tab)`, and the selection is in
     `TabContainer.selectedTab` (`Camelot/Blizzard_CollectionsOverrides.lua`). Per the
     spec, this goes through the Couchcraft adapter. Read the current tab with
     `CollectionsJournal_GetTab(CollectionsJournal)` and select with
     `CollectionsJournal_ClickTab(tab)`.
   - **Communities**: `CheckButton` tabs `ChatTab`, `RosterTab`, `GuildBenefitsTab`,
     `GuildInfoTab` and `GuildPreferredPlaySettingsTab`, in that order, vertical. The
     current tab is `tab:GetChecked()` (set in `CommunitiesFrameMixin:UpdateCommunitiesTabs`).
     `tab:Click()` does what a click does, including `ChatTab`'s conditional `OnClick`.
     This goes through the Couchcraft adapter.

## T1: Add the pure tab-cycling logic and the controller UI test stubs
- Depends on: none
- Files: Couchcraft/TabCycler.lua (new), Couchcraft/Couchcraft.toc (edit: file list),
  tests/tab_cycler_spec.lua (new), tests/wow_stubs.lua (edit), tests/stubs_spec.lua (edit)
- Do:
  - **`Couchcraft/TabCycler.lua`** (new, `local addonName, ns = ...`). Pure: no WoW API calls.
    - `ns.TabCycler.FindTarget(states, offset)`:
      - `states` is an array of `{ visible = bool, enabled = bool, selected = bool }` in tab
        order. `offset` is `1` (RB) or `-1` (LB).
      - The pivot is the index of the selected entry, even if that entry is hidden. That
        covers the edge case "a tab that becomes hidden while selected; the next press goes
        to the next visible tab". With nothing selected, the pivot is `0` for `+1` and
        `#states + 1` for `-1`.
      - Return the index of the nearest entry beyond the pivot in that direction that is
        both visible and enabled, or `nil` if there isn't one. Returning `nil` means stop
        at the end, with no wrap-around.
      - Any other `offset` returns `nil`.
    - `ns.TabCycler.CanMove(states)` returns `canPrev, canNext`, which is
      `FindTarget(states, -1) ~= nil, FindTarget(states, 1) ~= nil`. It's used to grey the
      icons.
    - `ns.TabCycler.Snapshot(tabs, isSelected, isEnabled)` builds `states` from a list of
      tab objects:
      - `visible = tab:IsVisible()`
      - `selected = isSelected(tab) and true or false`
      - `enabled = isEnabled(tab)`. When `isEnabled` is nil, the default is
        `not tab.isDisabled` and, if `tab.IsEnabled` exists, `tab:IsEnabled()`.
      - It calls only methods on the passed objects, so it stays testable.
    - Never error on an empty list or on nil callbacks. Treat them as "no tabs" or "not
      selected".
  - **TOC**: add `TabCycler.lua` after `Version.lua`.
  - **`tests/wow_stubs.lua`**: extend the stubs for T2 to T6. Keep them faithful and add
    every new global to `INSTALLED`.
    - Region:
      - `IsVisible()`: shown, and every parent shown.
      - `GetID()` / `SetID()`
      - `HookScript(name, fn)`: chains after any existing script.
      - `GetName()`
    - Frame types: `CreateFrame("Button" | "CheckButton", …)` gets:
      - `Click()`: runs `OnClick` with `"LeftButton", false`.
      - `Enable()` / `Disable()` / `IsEnabled()`
      - `SetChecked()` / `GetChecked()` for CheckButton.
    - Templates: `CreateFrame(type, name, parent, template)` records `template`.
      - When the template is `"GamepadTabIndicatorsTemplate"` **and**
        `_G.GamepadTabIndicatorsMixin` is installed, build the template the way the client
        does:
        - Copy the mixin's methods onto the frame.
        - Create the `LeftTabButton` / `RightTabButton` children, named `<name>LeftTabButton`
          and `<name>RightTabButton`, with `SetDisabled()` / `SetPressable()` that record a
          `pressable` flag.
        - Run `OnLoad`, and wire `OnShow` / `OnHide` so `Show()` / `Hide()` fire them on a
          state change.
      - An unknown template **errors** like the client ("Couldn't find inherited node").
    - `M.InstallGamepadUI()` test helper. It installs a small fake of Blizzard's controller
      UI, not a copy of it:
      - `GamepadTabIndicatorsMixin`, with `SetUpTabs`, `UpdateTabVisibility`, `Tab`,
        `SetCurrentIndex`, `ClickCurrentTab` and `UpdateTabIndicators` behaving as the
        reference describes: visible tabs only, stop at the ends, skip `isDisabled`. Write
        it from the description; don't paste Blizzard code.
      - `GamepadMode = { FrameControlsManager = { focusedFrame, isUIFocused, GetActiveFrame },
        ActivateBindingGroup, DeactivateBindingGroup, CreateBindingGroup }`, recording
        activations so tests can see binding changes. Record whether `InCombatLockdown()`
        was true at each call, so tests can assert "no binding change in combat".
      - `EventRegistry` with `RegisterCallback(event, fn, owner)` and `TriggerEvent(event, ...)`.
      - `M.SetGamepadFocus(frame | nil, isUIFocused)`: sets the manager state and triggers
        `"Gamepad.RefreshFrameFocus"`.
      - `C_InputInterfaceStyle.GetCurrentStyle` and `Enum.InputDeviceInterfaceType = { Mkb, Gamepad }`,
        with `M.SetInputStyle("Gamepad" | "Mkb")`.
      - `PanelTemplates_GetSelectedTab(frame)`, which returns `frame.selectedTab`.

      `Reset()` must **not** install these by default, so the default state is "the
      component is missing" (AC9).
    - `C_AddOns.IsAddOnLoaded(name)`: true for names in `M.loadedAddOns`, which a test sets.
      Return `loadedOrLoading, loaded` as the modern client does.
- Acceptance:
  - AC8, the pure part: `FindTarget` picks the next or previous visible, enabled tab, skips
    hidden and disabled tabs, stops at the ends, and handles a selected tab that is now
    hidden.
  - AC12: `~/.luarocks/bin/luacheck Couchcraft tests` is clean and `~/.luarocks/bin/busted`
    passes.
- Tests:
  - tests/tab_cycler_spec.lua, covering `FindTarget`:
    - middle tab, both directions
    - first tab with LB, and last tab with RB, return nil
    - hidden tabs skipped
    - disabled tabs skipped
    - all others hidden or disabled returns nil both ways
    - selected tab hidden: RB goes to the next visible tab after it, LB to the previous one
    - nothing selected
    - empty list
    - an invalid offset

    Also cover:
    - `CanMove` at the first tab, the last tab, and the only tab.
    - `Snapshot` with plain-table fake tabs, with default and custom `isEnabled`.
  - tests/stubs_spec.lua:
    - `IsVisible` follows the parent.
    - `HookScript` chains.
    - `Click` fires `OnClick`.
    - An unknown template errors.
    - The template builds named Left/Right buttons only after `InstallGamepadUI()`.
    - `SetGamepadFocus` triggers registered callbacks.
    - `Reset` clears every new global.
- Sensitive: no
- Status: done
- Record:
  - Completed: 2026-11-25
  - Files: Couchcraft/TabCycler.lua (new), Couchcraft/Couchcraft.toc (edit), tests/wow_stubs.lua (edit), tests/stubs_spec.lua (edit), tests/tab_cycler_spec.lua (new), .luacheckrc (edit: tests-only `table.wipe`), CLAUDE.md (edit: Tooling note on the Blizzard UI export and 0 pending)
  - **Deviation from "Do" above (user decision):** the fake `GamepadTabIndicatorsMixin` "from the description" was replaced. Tests now load Blizzard's **real** `TabIndicators.lua` from the local export at test time (`wow.InstallGamepadUI()`, `COUCHCRAFT_BLIZZARD_UI` or the standard path), and those tests are pending when it's missing. Don't reintroduce a reimplementation: the round-2 version was a near-copy of Blizzard's code.
  - Review rounds: 3 (round 1: code-reviewer found the fakes diverged from Blizzard's real tab component and from client OnShow/OnHide semantics (blockers), plus bindings, focus ordering, smartNavigationIgnored, disabled Click; fixed. Round 2: code APPROVE, security FAIL because the faithful fake was a near line-by-line rewrite of Blizzard's code; the user chose loading the real file. Round 3: both approved)
  - Coder model: sonnet (rounds 1–2); opus for round 3 (Fable escalation unavailable: the account had no usage credits for Fable; the user chose Opus)
  - Security: PASS (low notes: loadfile trusts the developer-controlled `COUCHCRAFT_BLIZZARD_UI`; not reachable by players)
  - Tests: tab_cycler_spec.lua + many stub tests; luacheck clean; busted 105 passing / 0 pending with the export, 90 passing / 15 pending without
  - Open nits: duplicated assignment line in `wow.Reset` (`M.loadedAddOns, M.bindingCalls, …`); `GetFocusFrameGlow` branch of real `SetUpTabs` not exercised
  - Unverified: everything in "Unverified on Forever" (in game)

## T2: Add the TabSwitch module: supported-windows registry, once-only setup, focus tracking
- Depends on: T1
- Files: Couchcraft/TabSwitch.lua (new), Couchcraft/Couchcraft.toc (edit: file list),
  .luacheckrc (edit), tests/tab_switch_spec.lua (new)
- Do:
  - **`Couchcraft/TabSwitch.lua`** (new, after `TabCycler.lua` in the TOC). The header
    comment states:
    - Blizzard frame names are registry data, resolved through `_G[name]` at setup time.
    - Blizzard code is read for reference only and never copied.
    - The indicator frames' global names use CLAUDE.md's allowed exception for frame names
      that start with `Couchcraft` (see design decision 2).
  - **Registry**: `ns.TabSwitch.RegisterWindow(entry)` appends to a local list. An entry has:
    - `key`: a unique string, used in the indicator frame name.
    - `addon`: the Blizzard addon name.
    - `frameName`: the global window name.
    - `focus`: `"fcm"` or `"methods"`.
    - `getParent(window)`: optional. The default is the window.
    - `getTabs(window)`: returns an array of tab objects, or nil.
    - `vertical`: bool.
    - `adapter`: optional table, with either:
      - `{ click = function(tab) }`, which only overrides the component's `ClickCurrentTab`
        on **our** instance; or
      - `{ isSelected = fn(window, tab), isEnabled = fn(tab) | nil, select = fn(window, tab) }`,
        a full Couchcraft switcher (see "Adapters" below).
    - `onSetup(window, indicators, refresh)`: optional, for extra hooks, as in T6.

    T2 registers **no** real windows. T3 to T6 add them from their own files, and those
    files load after `TabSwitch.lua`.
  - **Setup at most once per entry** (AC7):
    - `ns.OnInitialize` sweeps every entry. Set up when `C_AddOns.IsAddOnLoaded(entry.addon)`
      is truthy **and** `_G[entry.frameName]` exists.
    - `ns.RegisterEvent("ADDON_LOADED", fn(name))` sets up matching entries.
    - Keep a per-entry state: `nil` (not tried), `"done"` or `"skipped"`.
      - "done": setup succeeded. Never repeat it.
      - "skipped": the addon is loaded but something is missing.
    - A repeated `ADDON_LOADED`, or one that arrives after the init sweep, doesn't set up
      twice.
    - Look up `C_AddOns`, `GamepadTabIndicatorsMixin`, `EventRegistry`, `GamepadMode` and so
      on at call time, not as file-load upvalues, so tests can remove them.
  - **Graceful skip** (AC9): run each entry's setup in `pcall`. Mark the entry `"skipped"`
    with no chat output and no error, and continue with the next entry, when any of these
    is true:
    - the frame is missing
    - `getTabs` returns nil or an empty list
    - `GamepadTabIndicatorsMixin` is missing
    - `CreateFrame` with the template errors
    - an adapter function named by the entry is missing
  - **Indicator creation**:
    - `CreateFrame("Frame", "CouchcraftTabIndicators_" .. key, parent, "GamepadTabIndicatorsTemplate")`
    - Set `indicators.isVertical = entry.vertical`.
    - `indicators:Hide()` before calling `SetUpTabs(tabs)`. `SetUpTabs` doesn't show the
      frame.
    - Create the frame lazily, on the **first focus**, out of combat. Don't create it at
      `ADDON_LOADED`. The template's `OnLoad` creates a `GamepadMode` binding group, which
      writes Blizzard's shared state, so we only do that for players who actually use a
      controller on that window. (Setup itself, resolving the frame and checking the tabs,
      still happens on load, out of combat. See "Combat".)
  - **Adapters** (instance methods on our own indicator frame only, never on Blizzard
    objects):
    - `click` adapter: replace `indicators.ClickCurrentTab` with one that calls
      `adapter.click(indicators.visibleTabs[indicators.currentIndex])`.
    - Full switcher: replace `indicators.Tab(self, offset)` with one that:
      1. Builds a fresh `TabCycler.Snapshot(entry.getTabs(window), …)`.
      2. Gets the target from `FindTarget`.
      3. Does nothing if the target is nil, but still refreshes the icons.
      4. Otherwise calls `adapter.select(window, tab)`.
      5. Then refreshes.

      Also replace `indicators.UpdateTabIndicators` with one that uses `TabCycler.CanMove`
      to call `LeftTabButton:SetDisabled()` / `SetPressable()` (and the same for
      `RightTabButton`).
    - Expose `refresh()`: `UpdateTabVisibility()` for the icon positions, then
      `UpdateTabIndicators()`.
  - **Focus**:
    - `"fcm"` entries: register **one** `EventRegistry:RegisterCallback("Gamepad.RefreshFrameFocus",
      fn, ownerTable)` the first time an `"fcm"` entry is set up. The owner is a private
      Couchcraft table. In the callback, evaluate every `"done"` `"fcm"` entry with the
      rule in design decision 1. Also re-evaluate on `INPUT_DEVICE_INTERFACE_TRANSITION`.
    - `"methods"` entries: `hooksecurefunc(window, "FocusGamepad", …)` sets focused to true,
      and `hooksecurefunc(window, "UnfocusGamepad", …)` sets it to false. Skip the entry if
      either method is missing. **Never** assign or replace the methods.
    - For every entry, `window:HookScript("OnHide", …)` sets focused to false. That's a
      safety net for the mode-switch case.
    - Apply the desired state idempotently. Show the indicators (creating them if needed)
      when focused; hide them when not.
  - **Combat** (spec "Off during combat", AC13):
    - When focus is gained while `InCombatLockdown()`, don't show or create anything.
      Remember the desired state.
    - On `PLAYER_REGEN_DISABLED`, hide every shown indicator.
    - On `PLAYER_REGEN_ENABLED`, re-apply the desired states. Show the indicators only if
      the window still has controller focus.
    - Never call `Show` / `Hide` on an indicator while `InCombatLockdown()` is true.
    - Nothing is set up in combat. If an entry's setup would run while `InCombatLockdown()`
      is true (an `ADDON_LOADED` or the init sweep), defer it. Run it on
      `PLAYER_REGEN_ENABLED`, still at most once. Setup here means hooks, the
      `EventRegistry` callback, and frame creation.
  - **`.luacheckrc`**: add these `read_globals`, in alphabetical order:
    - `C_InputInterfaceStyle`
    - `Enum`
    - `EventRegistry`
    - `GamepadMode`
    - `GamepadTabIndicatorsMixin`

    Note: `C_InputInterfaceStyle` and `INPUT_DEVICE_INTERFACE_TRANSITION` existing for
    addons on Forever is unverified, so guard the C_ API with a nil check.
- Acceptance:
  - AC7 (unit), with a fake entry backed by a stub window, in three cases:
    - the window exists before init (loaded before Couchcraft)
    - it's created later, then `ADDON_LOADED` fires
    - `ADDON_LOADED` fires twice

    In each case there's exactly one setup and at most one indicator frame.
  - AC9 (unit). Each of these leaves no error, and a second, healthy fake entry still sets
    up and works:
    - missing frame
    - missing `GamepadTabIndicatorsMixin`
    - missing `getTabs` result
    - missing `FocusGamepad` on a `"methods"` entry
    - a template `CreateFrame` that throws
  - AC5, unit part:
    - icons show only while the fake manager reports the window as the focused frame with
      `isUIFocused`
    - they hide on unfocus, on window hide, and on a style switch to Mkb
    - with no controller focus ever, no indicator frame is created and no binding group is
      activated (mouse/keyboard unchanged)
    - two windows set up: only the focused one shows
  - AC8, wiring part: the full-switcher adapter calls `select` with the tab `FindTarget`
    chose, and does nothing at the ends.
  - AC10: no Blizzard method is assigned. Tests assert that the fake window's
    `FocusGamepad` is still callable and runs its original body after hooking.
  - AC13, the unit part (the combat guard). The manual part is in addon-tester's plan.
  - AC12.
- Tests: tests/tab_switch_spec.lua, using `wow.InstallGamepadUI()` and fake entries
  registered through `ns.TabSwitch.RegisterWindow` before `ADDON_LOADED`. Cover everything
  above, plus combat (AC13):
  - focus gained in combat shows nothing, and it shows after `PLAYER_REGEN_ENABLED`
  - focus lost during combat: nothing shows after `PLAYER_REGEN_ENABLED`
  - `PLAYER_REGEN_DISABLED` hides a shown indicator
  - `ADDON_LOADED` in combat sets nothing up until `PLAYER_REGEN_ENABLED`, and then sets up
    exactly once
  - the recorded binding activations never happen while `wow.inCombat` is true
- Sensitive: yes (combat lockdown, plus taint from focus hooks and override bindings)
- Status: todo

## T3: Support the Auction House
- Depends on: T2
- Files: Couchcraft/TabSwitchWindows.lua (new), Couchcraft/Couchcraft.toc (edit: file list),
  tests/tab_switch_windows_spec.lua (new), tests/wow_stubs.lua (edit, only if a helper for
  fake Blizzard windows is needed)
- Do:
  - Create `Couchcraft/TabSwitchWindows.lua` (after `TabSwitch.lua` in the TOC). It holds
    the supported-windows entries. T4 to T6 append to it.
  - Register:
    - `key = "AuctionHouse"`, `addon = "Blizzard_AuctionHouseUI"`,
      `frameName = "AuctionHouseFrame"`, `focus = "fcm"`, `vertical = false`
    - `getTabs = window.Tabs`
    - no adapter, since it's standard `PanelTemplates`
  - Change nothing else about the Auction House. Don't hook any AH method, don't touch
    `SetDisplayMode`, don't read or write AH state beyond `AuctionHouseFrame.Tabs`. The
    only thing Couchcraft does there is parent its own indicator frame to it.
  - Add a comment noting that AH always reopens on Buy. The component reads
    `PanelTemplates_GetSelectedTab` on each show, so switching starts from whichever tab is
    showing.
- Acceptance:
  - AC1 is manual (addon-tester's plan). In unit tests, a fake `AuctionHouseFrame` with
    three `Button` tabs plus `wow.InstallGamepadUI()`:
    - focus shows the icons
    - RB from Buy clicks Sell, then Auctions; RB at Auctions does nothing and greys the
      right icon; LB walks back
  - AC7: `ADDON_LOADED("Blizzard_AuctionHouseUI")` twice gives one indicator.
  - AC6 is manual. This task must keep AH interaction to the single indicator child frame,
    and the reviewers check that.
  - AC12.
- Tests: tests/tab_switch_windows_spec.lua with an AH section covering the above. Also cover
  that no AH method was wrapped: compare function identities before and after setup.
- Sensitive: yes (Auction House; taint)
- Status: todo

## T4: Support the Group Finder
- Depends on: T3 (shared TOC and TabSwitchWindows.lua)
- Files: Couchcraft/TabSwitchWindows.lua (edit), .luacheckrc (edit),
  tests/tab_switch_windows_spec.lua (edit)
- Do:
  - Register:
    - `key = "GroupFinder"`, `addon = "Blizzard_GroupFinder_VanillaStyle"`,
      `frameName = "LFGParentFrame"`, `focus = "fcm"`.
    - `getTabs`: if `window.ListingTab` exists (Forever's modern style), return
      `{ ListingTab, BrowsingTab, WhoListingTab }` (skipping nils) and set `vertical = true`.
      Otherwise return `{ Tab1, Tab2, Tab3 }`, horizontal. Make `vertical` a function of the
      window, or decide it in `getParent`/setup; extend T2's entry shape minimally if
      needed.
    - `adapter = { click = fn(tab) }`. It calls
      `_G["LFGParentFrameTab" .. tab:GetID() .. "_OnClick"]` when that's a function.
      Otherwise it calls `tab:Click()` if the tab has one. Otherwise it does nothing.
      Current-tab tracking stays the component's (`PanelTemplates_GetSelectedTab(LFGParentFrame)`).
  - Hidden tabs, such as Who when it isn't shown, are skipped by the component because it
    only uses visible tabs.
  - `.luacheckrc`: nothing new if you only use `_G[...]` lookups. Keep it that way.
- Acceptance:
  - AC4 is manual. In unit tests, a fake `LFGParentFrame` with three side-tab `Frame`s
    (no `Click`) and the global `LFGParentFrameTab1_OnClick`..`3`, which set `selectedTab`:
    - RB/LB call the right global
    - hiding `WhoListingTab` drops it from cycling
    - the bottom-tab fallback works when `ListingTab` is absent
  - AC9: a missing `LFGParentFrameTab2_OnClick` doesn't error.
  - AC12.
- Tests: a Group Finder section in tests/tab_switch_windows_spec.lua covering the above.
- Sensitive: yes (controller focus hooks)
- Status: todo

## T5: Support Collections with the Couchcraft switcher
- Depends on: T4 (shared files)
- Files: Couchcraft/TabSwitchWindows.lua (edit), .luacheckrc (edit),
  tests/tab_switch_windows_spec.lua (edit)
- Do:
  - Register:
    - `key = "Collections"`, `addon = "Blizzard_Collections"`,
      `frameName = "CollectionsJournal"`, `focus = "fcm"`, `vertical = true`
    - `getParent = window.TabContainer`, so the icons sit beside the side tabs
    - `getTabs = window.TabContainer and window.TabContainer.Tabs`
    - full-switcher adapter:
      - `isSelected(window, tab)` is `tab:GetID() == CollectionsJournal_GetTab(window)`
      - `isEnabled` uses the T1 default
      - `select(window, tab)` calls `CollectionsJournal_ClickTab(tab)`. That's Collections'
        own tab-selection function, the same thing the custom mouse-up handler calls, so it
        validates the tab, sets the CVar, shows the right journal and plays the sound.
  - If `CollectionsJournal_ClickTab` or `CollectionsJournal_GetTab` isn't a function at
    setup, skip the entry (AC9).
  - `.luacheckrc`: add `CollectionsJournal_ClickTab` and `CollectionsJournal_GetTab` to
    `read_globals` only if you call them directly. Otherwise resolve them through `_G` at
    call time, which is preferred so a patch that removes them skips quietly.
- Acceptance:
  - AC3 is manual. In unit tests, a fake `CollectionsJournal.TabContainer` with six tabs,
    two of them hidden (as on Forever), and a fake `CollectionsJournal_ClickTab` that
    records the tab and sets `TabContainer.selectedTab`:
    - RB/LB select only visible tabs through `CollectionsJournal_ClickTab`
    - they stop at the ends, with the icons greyed
    - a disabled tab is skipped
  - AC8 for Collections.
  - AC9: missing functions skip the entry, and other entries still work.
  - AC12.
- Tests: a Collections section in tests/tab_switch_windows_spec.lua covering the above.
- Sensitive: yes (controller focus hooks)
- Status: todo

## T6: Support Communities with secure hooks on FocusGamepad/UnfocusGamepad
- Depends on: T5 (shared files)
- Files: Couchcraft/TabSwitchWindows.lua (edit), tests/tab_switch_windows_spec.lua (edit)
- Do:
  - Register:
    - `key = "Communities"`, `addon = "Blizzard_Communities"`,
      `frameName = "CommunitiesFrame"`, `focus = "methods"`, `vertical = true`
    - `getTabs`: `{ ChatTab, RosterTab, GuildBenefitsTab, GuildInfoTab, GuildPreferredPlaySettingsTab }`,
      skipping nils
    - full-switcher adapter:
      - `isSelected(window, tab)` is `tab:GetChecked()`
      - `isEnabled` uses the T1 default (`IsEnabled` and not `isDisabled`)
      - `select(window, tab)` calls `tab:Click()`
  - `onSetup`: `hooksecurefunc(window, "UpdateCommunitiesTabs", refresh)`, if that method
    exists, so the icon positions follow tab visibility when the community or guild changes.
    Only hook it, never replace it.
  - `Blizzard_Communities` may load before Couchcraft. T2's init sweep covers that.
- Acceptance:
  - AC2 is manual. In unit tests, a fake `CommunitiesFrame` with five `CheckButton` tabs,
    `FocusGamepad`/`UnfocusGamepad` and `UpdateCommunitiesTabs` methods:
    - Guild layout (all five shown) and non-guild layout (only Chat and Roster): RB/LB move
      through visible tabs only and stop at the ends.
    - Calling `window:FocusGamepad()` shows the icons and `UnfocusGamepad()` hides them.
    - The original method bodies still run.
    - Switching layout and calling `UpdateCommunitiesTabs` refreshes without error.
    - A selected tab that becomes hidden: the next RB goes to the next visible tab.
  - AC7: loaded before Couchcraft (frame exists at init, `IsAddOnLoaded` true) gives one
    setup.
  - AC8 for Communities.
  - AC10: `FocusGamepad`/`UnfocusGamepad` are hooked via `hooksecurefunc`, not assigned.
  - AC12.
- Tests: a Communities section in tests/tab_switch_windows_spec.lua covering the above.
- Sensitive: yes (secure hooks on Blizzard focus methods)
- Status: todo

## Gaps
None. Mapping:
- AC1 → T3 (manual)
- AC2 → T6 (manual)
- AC3 → T5 (manual)
- AC4 → T4 (manual)
- AC5 → T2, with unit coverage in T3 to T6 and the manual plan
- AC6 → T2 to T6 (manual; reviewers check the taint rules)
- AC7 → T2, T3, T6
- AC8 → T1 (pure logic), T2 (wiring), T5 and T6 (window adapters)
- AC9 → T2, T4, T5
- AC10 → T2 and T6 (unit), plus review and the static grep by addon-tester
- AC11 → the `/build-ticket` release step (no task, by instruction)
- AC12 → every task
- AC13 → T2 (the combat guard, unit), plus the manual plan

## Questions for the user
None. The user answered on planning: combat is option A (the spec's "Off during combat",
AC13), and the Group Finder adapter is confirmed. Both are now in the spec, and the
`Couchcraft`-prefixed global frame names are allowed in CLAUDE.md.

## Unverified on Forever (for addon-tester's in-game plan)
Check these in game rather than guess. Each one gets a step in
`docs/test-plans/004-controller-tab-cycling.md`:
- Addons receive `INPUT_DEVICE_INTERFACE_TRANSITION`. Test: switch controller to mouse
  while a supported window is open; the icons hide and LB/RB return to normal.
- `C_InputInterfaceStyle.GetCurrentStyle` and `Enum.InputDeviceInterfaceType` exist.
  Test: `/dump C_InputInterfaceStyle.GetCurrentStyle()`.
- `C_AddOns.IsAddOnLoaded` exists and returns truthy for an already loaded Blizzard addon.
  Test: `/reload` with Communities already loaded; its bumpers still work.
- Addon code can create a named frame from `GamepadTabIndicatorsTemplate`, and its LB/RB
  bindings work. Test: AC1 to AC4 in general.
- The FrameControlsManager fires `"Gamepad.RefreshFrameFocus"` for the Auction House,
  Collections and Group Finder. Test: the icons follow focus, including LT/RT between two
  open windows.
- Combat (AC13 and AC6): enter combat with a supported window focused.
  - No `ADDON_ACTION_BLOCKED`, and the icons hide.
  - The Character-window bumpers still work in and after combat.
  - The icons return after combat if the window is still focused.
