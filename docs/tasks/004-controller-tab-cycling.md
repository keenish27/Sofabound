# Tasks for 004: Controller bumper tab switching for more windows
Spec: docs/specs/004-controller-tab-cycling.md

Sensitive areas: focus hooks and taint from Couchcraft code running in Blizzard's controller
UI, the Auction House, and override key bindings. Couchcraft binds the bumpers itself with
`SetOverrideBindingClick` / `ClearOverrideBindings`, which addon code can't call in combat.
That's why the spec turns the feature off during combat (AC13). Couchcraft never uses
Blizzard's tab component or `GamepadMode` binding groups (AC14). T2 through T6 are
`Sensitive: yes`.

Design change (during T2 review, chosen by the user): security found that creating
`GamepadTabIndicatorsTemplate` from addon code taints Blizzard's shared controller-binding
state:
- `CreateBindingGroup`'s `nextBindingGroupId` counter in `InputBindingStack/BindingSetFactory.lua`
- `InputBindingManager`'s `bindingSets` / `bindingSetStack`, written on Show/Hide

Couchcraft now uses its own icons and override bindings. T2 is being reworked; T3 to T6
were rewritten so each window supplies "selected" and "select" functions.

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
2. **Couchcraft's own icons and bindings. Never Blizzard's component.**
   - Per window, Couchcraft creates:
     - an icon container frame, `CouchcraftTabIndicators_<Key>`, parented to the window
       (or `getParent(window)`);
     - two `Button`s, `CouchcraftTabIndicators_<Key>Left` and `…Right`. They need global
       names because `SetOverrideBindingClick` targets a button by name. CLAUDE.md and the
       spec allow globals that start with `Couchcraft`. These aren't Lua assignments, so
       luacheck doesn't see them.
   - Icons:
     - Read-only lookup:
       `InputIconTextureSetUtility.GetActiveInputIconButtonTextures("PADLSHOULDER" / "PADRSHOULDER")`
       returns a table keyed by `InputIconTextureState` (`Normal`, `Disabled`, …) of
       **atlas** names (`Blizzard_SharedXML/Shared/InputIcons/InputIconTexture.lua`).
     - Apply them with `texture:SetAtlas(...)` on a Couchcraft-owned texture. Use
       `Disabled` for a greyed end and `Normal` otherwise.
     - Don't inherit `InputIconTextureFrameTemplate`. Its `OnLoad` registers with
       `InputDeviceIconSetManager`, which is another shared-state write.
     - If the lookup is missing, or returns nothing, fall back to text: "LB" / "RB" with a
       grey colour when disabled. Look the atlases up again each time the icons are shown,
       so a controller-type change is picked up.
   - The buttons inherit `SmartNavigationIgnoredTemplate`, so D-pad navigation doesn't land
     on them, as with Blizzard's buttons. It's a key-value-only template
     (`smartNavigationIgnored = true`) on our own frame, with no shared-state write.
     **Don't** call `SmartNavigation_MarkFrameIgnored`, which goes through `SecureHelper`.
   - Bindings:
     - Use **one** private, Couchcraft-owned binding owner frame for all windows.
     - While a window is focused (and out of combat), call
       `SetOverrideBindingClick(owner, true, "PADLSHOULDER", "<Left button name>", "LeftButton")`,
       and the same for `"PADRSHOULDER"` with the Right button.
     - On unfocus, close, a mode switch, or `PLAYER_REGEN_DISABLED`, call
       `ClearOverrideBindings(owner)`.
     - Call these only from the apply function, guarded by `not InCombatLockdown()`.
       **Never** call them from an `OnShow` / `OnHide` script. The parent window can hide in
       combat, and its children's scripts run then.
   - Never call `GamepadMode.CreateBindingGroup` / `ActivateBindingGroup` /
     `DeactivateBindingGroup` / `CacheBindingGroup`. Never create
     `GamepadTabIndicatorsTemplate`. Never use `GamepadTabIndicatorsMixin`. Never write to
     `GamepadMode`. Reading `GamepadMode.FrameControlsManager` for focus is fine (design
     decision 1).
   - Combat (spec "Off during combat", AC13):
     - Never show the icons or bind in combat.
     - On `PLAYER_REGEN_DISABLED`, clear the bindings and hide the icons. Protected calls
       are still allowed in that handler.
     - On `PLAYER_REGEN_ENABLED`, re-evaluate: icons and bindings come back if the window
       still has focus.
     - Set nothing up while in combat.
3. **How each window's tabs fit** (checked against Forever's code). Every window goes
   through `TabCycler`. Each entry supplies `isSelected(window, tab)` and
   `select(window, tab)`.
   - **Auction House**: `AuctionHouseFrame.Tabs` are standard `PanelTemplates` buttons
     (`PanelTemplates_SetNumTabs(self, #self.Tabs)`, `PanelTemplates_SetTab(self, tab)` in
     `SetDisplayMode`).
     - Selected: `tab:GetID() == PanelTemplates_GetSelectedTab(window)`.
     - Select: `tab:Click()`.
     - Parent is `AuctionHouseFrame`, horizontal.
   - **Group Finder**: the spec was corrected to match this after planning, and the user
     confirmed the adapter.
     - Forever loads the Mainline family files, and `LFGVANILLA_SETTING_MODERN_STYLE = true`
       (`Mainline/LFGVanilla_Constants.lua`). `UpdateTabs()` therefore **hides** the bottom
       `Tab1`..`Tab3`, and the visible tabs are the side tabs `ListingTab`, `BrowsingTab`
       and `WhoListingTab`.
     - Those side tabs are `Frame`s (`LargeSideTabButtonTemplate` with a custom mouse-up
       handler), not `Button`s, so `:Click()` doesn't work on them.
     - Selection state is still `PanelTemplates`: `LFGParentFrame.selectedTab`, with tab
       IDs 1 to 3.
     - Selected: `tab:GetID() == PanelTemplates_GetSelectedTab(window)`.
     - Select: the global `LFGParentFrameTab<ID>_OnClick()`, which is what the tabs do.
       The local `LFGParentFrame_SetActiveTab` can't be reached.
   - **Collections**: side tabs in `CollectionsJournal.TabContainer.Tabs`. The custom
     mouse-up handler calls `CollectionsJournal_ClickTab(tab)`, and the selection is in
     `TabContainer.selectedTab` (`Camelot/Blizzard_CollectionsOverrides.lua`).
     - Selected: `tab:GetID() == CollectionsJournal_GetTab(CollectionsJournal)`.
     - Select: `CollectionsJournal_ClickTab(tab)`.
   - **Communities**: `CheckButton` tabs `ChatTab`, `RosterTab`, `GuildBenefitsTab`,
     `GuildInfoTab` and `GuildPreferredPlaySettingsTab`, in that order, vertical. The
     tabs' checked state is set in `CommunitiesFrameMixin:UpdateCommunitiesTabs`.
     - Selected: `tab:GetChecked()`.
     - Select: `tab:Click()`. That does what a click does, including `ChatTab`'s
       conditional `OnClick`.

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
- Files: Couchcraft/TabSwitch.lua (new; currently uncommitted, rework it), Couchcraft/Couchcraft.toc
  (edit: file list), .luacheckrc (edit), tests/tab_switch_spec.lua (new; rework it),
  tests/wow_stubs.lua (edit), tests/stubs_spec.lua (edit)
- Do (reworked for design decision 2; keep what the approved version already does for the
  registry, once-only setup, focus, combat, deferred setup and mode switch):
  - **`Couchcraft/TabSwitch.lua`** (after `TabCycler.lua` in the TOC). The header comment
    states:
    - Blizzard frame names are registry data, resolved through `_G[name]` at setup time.
    - Blizzard code is read for reference only and never copied.
    - The `Couchcraft…` global button names use the CLAUDE.md exception.
    - Couchcraft never touches Blizzard's tab component or `GamepadMode` binding groups,
      and why (one line pointing to the spec).
  - **Registry**: `ns.TabSwitch.RegisterWindow(entry)` appends to a local list. An entry has:
    - `key`: a unique string, used in the frame names.
    - `addon`: the Blizzard addon name.
    - `frameName`: the global window name.
    - `focus`: `"fcm"` or `"methods"`.
    - `getParent(window)`: optional. The default is the window.
    - `getTabs(window)`: an array of tab objects, or nil. It's called fresh on every press
      and refresh.
    - `vertical`: a bool, or `fn(window)`.
    - `isSelected(window, tab)` and `select(window, tab)`: required.
    - `isEnabled(tab)`: optional. The default is `TabCycler.Snapshot`'s.
    - `onSetup(window, refresh)`: optional, for extra hooks, as in T6.

    There are no component adapters (`click` / `ClickCurrentTab`); remove them. T2
    registers **no** real windows. T3 to T6 add them in `TabSwitchWindows.lua`.
  - **Setup at most once per entry** (AC7). Unchanged:
    - init sweep (`C_AddOns.IsAddOnLoaded(entry.addon)` and `_G[entry.frameName]`)
    - `ADDON_LOADED`
    - per-entry state `nil` / `"done"` / `"skipped"`
    - look globals up at call time
  - **Graceful skip** (AC9): `pcall` per entry. Mark it `"skipped"` quietly and continue
    when any of these is true:
    - the frame is missing
    - `getTabs` returns nil or an empty list
    - `isSelected` / `select` isn't a function
    - a `"methods"` entry lacks `FocusGamepad` / `UnfocusGamepad`
    - `SetOverrideBindingClick` / `ClearOverrideBindings` is missing (then skip every entry)
    - `CreateFrame` errors

    A missing icon lookup is **not** a skip; use the text fallback.
  - **Own icons and buttons** (design decision 2). Create them at setup, out of combat,
    hidden. They're Couchcraft-owned, so creating them early has no shared-state effect.
    - The container is `CouchcraftTabIndicators_<Key>`.
    - The buttons are `CreateFrame("Button", "CouchcraftTabIndicators_<Key>Left" / "…Right",
      container, "SmartNavigationIgnoredTemplate")`. Fall back to no template if that
      `CreateFrame` errors. Each button has:
      - a Couchcraft texture, plus a fontstring for the "LB"/"RB" fallback
      - `RegisterForClicks("LeftButtonDown", "LeftButtonUp")`
      - an `OnClick(self, mouseButton, down)` that acts only when `down` is true. That
        matches how Blizzard's indicator buttons respond to the binding click. It calls the
        internal `Step(entry, -1 | 1)`.
    - `Step`:
      1. Builds `TabCycler.Snapshot(getTabs(window), function(tab) return entry.isSelected(window, tab) end, entry.isEnabled)`.
      2. Gets the target from `FindTarget`.
      3. If the target is nil, does nothing and just refreshes.
      4. Otherwise calls `entry.select(window, tabs[target])`.
      5. Then refreshes. Ignore the press if the entry isn't currently applied (not focused,
         or in combat).
    - `refresh()`:
      - Re-anchor the Left icon next to the first visible tab and the Right icon next to
        the last one:
        - horizontal: left of the first tab, right of the last;
        - vertical: above the first, below the last.
      - Hide both icons if no tab is visible.
      - Set each icon's look (`Normal` or `Disabled` atlas, or the grey text) from
        `TabCycler.CanMove`.
      - Re-read the atlases from `InputIconTextureSetUtility.GetActiveInputIconButtonTextures`
        when `InputIconTextureSetUtility` and `InputIconTextureState` exist. Wrap the
        lookup in `pcall`, since it asserts on bad input.
  - **Bindings** (design decision 2):
    - Use one private owner frame, `CreateFrame("Frame")`, unnamed.
    - `Apply(entry, focused)` is the only place that touches bindings, and it's idempotent:
      - focused and out of combat: show the container, `refresh()`,
        `ClearOverrideBindings(owner)`, then
        `SetOverrideBindingClick(owner, true, "PADLSHOULDER", leftName, "LeftButton")` and
        the same for `"PADRSHOULDER"` with `rightName`. Remember which entry is bound.
      - otherwise: if this entry is bound and out of combat, `ClearOverrideBindings(owner)`;
        hide the container.
    - Only one entry is bound at a time. Binding a new entry replaces the old one.
    - No binding calls in any `OnShow` / `OnHide` script.
  - **Focus**. Unchanged from the approved version:
    - `"Gamepad.RefreshFrameFocus"` read-only rule for `"fcm"` entries
    - `hooksecurefunc` on `FocusGamepad` / `UnfocusGamepad` for `"methods"` entries
    - `HookScript("OnHide")` on every window
    - `INPUT_DEVICE_INTERFACE_TRANSITION` with the `C_InputInterfaceStyle` check

    Each signal calls `Apply`.
  - **Combat** (AC13). Unchanged in behaviour:
    - Focus gained in combat only records the desired state.
    - `PLAYER_REGEN_DISABLED`: `ClearOverrideBindings(owner)`, and hide every container.
    - `PLAYER_REGEN_ENABLED`: run the deferred setups (each at most once), then re-`Apply`
      every entry from its current focus. Re-evaluate the `"fcm"` rule rather than trusting
      a stale flag.
    - Never call `SetOverrideBindingClick` / `ClearOverrideBindings` / `Show` while
      `InCombatLockdown()`.
  - **Never** (AC14):
    - reference `GamepadTabIndicatorsTemplate` or `GamepadTabIndicatorsMixin`;
    - call any `GamepadMode.*BindingGroup` function;
    - call `SmartNavigation_MarkFrameIgnored`;
    - inherit `InputIconTextureFrameTemplate`;
    - write any field on `GamepadMode`, its manager, or Blizzard tabs/windows.
  - **`.luacheckrc`** `read_globals`, in alphabetical order:
    - add `C_InputInterfaceStyle`, `ClearOverrideBindings`, `Enum`, `EventRegistry`,
      `GamepadMode`, `InputIconTextureSetUtility`, `InputIconTextureState` and
      `SetOverrideBindingClick`;
    - **remove** `GamepadTabIndicatorsMixin` if the uncommitted version added it.
  - **`tests/wow_stubs.lua`**. This must not depend on Blizzard's export; T2 tests run
    with 0 pending when the export is absent. Keep T1's export-loading `InstallGamepadUI`
    template path, which is used by stubs_spec only. Add:
    - `SetOverrideBindingClick(owner, isPriority, key, buttonName, mouseButton)` and
      `ClearOverrideBindings(owner)`:
      - Keep a table `M.overrideBindings[owner][key] = { button = buttonName, mouse = mouseButton, priority = isPriority }`.
      - Append each call to `M.overrideCalls` as `{ kind, owner, key, button, inCombat = M.inCombat }`.
      - If called while `M.inCombat`, record it in `M.blocked` (as the client's
        `ADDON_ACTION_BLOCKED`) and don't apply it.
      - Install both in `Reset()` and list them in `INSTALLED`.
    - `M.PressBumper(side)`: first look for a `PADLSHOULDER` / `PADRSHOULDER` override in
      `M.overrideBindings` (any owner, priority first). Fire `OnClick(button, "LeftButton", true)`
      and then `OnClick(button, "LeftButton", false)` on `_G[buttonName]`. If there's no
      override, fall back to the existing binding-group lookup, which T1's stub tests use.
      Return whether something was clicked.
    - Templates: `"SmartNavigationIgnoredTemplate"` is accepted and sets
      `smartNavigationIgnored = true`. Unknown templates still error.
    - Button `RegisterForClicks(...)`, which records its args. Texture `SetAtlas(name)` /
      `GetAtlas()`, plus `CreateTexture` on frames if it isn't already there.
    - Optional `M.InstallInputIcons()`: a fake `InputIconTextureState = { Normal = 1, Disabled = 5 }`
      and `InputIconTextureSetUtility.GetActiveInputIconButtonTextures(key)`, returning
      made-up atlas names such as `"test-" .. key .. "-normal"`. Not installed by default,
      so the text fallback is the default path.
    - `M.bindingCalls` / `M.bindingGroupsCreated` stay. AC14 tests assert they stay empty
      or zero.
- Acceptance:
  - AC7 (unit). These three cases each give exactly one setup and one set of
    `Couchcraft…` frames:
    - the window exists before init
    - the window is created later, then `ADDON_LOADED` fires
    - `ADDON_LOADED` fires twice
  - AC9 (unit). Each of these leaves no error, and a healthy second entry still works:
    - missing frame
    - missing `getTabs` result
    - missing `select`
    - missing `FocusGamepad` on a `"methods"` entry
    - `CreateFrame` throwing
    - missing `InputIconTextureSetUtility` (text fallback, still works)
  - AC5, unit part:
    - Focus binds `PADLSHOULDER` / `PADRSHOULDER` to the entry's buttons on the Couchcraft
      owner and shows the icons.
    - Unfocus, window hide, and a style switch to Mkb each clear the bindings
      (`M.overrideBindings[owner]` empty) and hide the icons.
    - With no controller focus ever, there are no override calls at all.
    - With two windows, only the focused one is bound and shown. Moving focus rebinds to
      the other.
  - AC8, wiring part: `wow.PressBumper("RIGHT")` / `"LEFT"` calls `select` with the tab
    `FindTarget` chose; at the ends nothing is selected, and the icon shows disabled. Hidden
    and disabled tabs are skipped.
  - AC10: `FocusGamepad` on a fake window still runs its original body after hooking; no
    Blizzard method is assigned (function identity checks for the other methods).
  - AC13 (unit):
    - focus gained in combat binds nothing and shows nothing, and does both after
      `PLAYER_REGEN_ENABLED`
    - focus lost during combat: nothing after `PLAYER_REGEN_ENABLED`
    - `PLAYER_REGEN_DISABLED` clears the bindings and hides the icons
    - `ADDON_LOADED` in combat defers setup, then sets up once
    - `M.blocked` is empty and no `M.overrideCalls` entry has `inCombat = true`
  - AC14 (unit + static):
    - After full focus, press, unfocus and combat flows, `M.bindingCalls` is empty,
      `M.bindingGroupsCreated == 0`, and no frame in `wow.frames` has
      `template == "GamepadTabIndicatorsTemplate"`.
    - A static test reads every file in `wow.TocFiles()` and asserts none contains
      `GamepadTabIndicators`, `BindingGroup`, `SmartNavigation_MarkFrameIgnored` or
      `InputIconTextureFrameTemplate`.
  - AC12: luacheck clean and busted passes, with and without the Blizzard export present
    (T2 tests have no pending cases).
- Tests:
  - tests/tab_switch_spec.lua: rework it to cover all of the above. Use `wow.InstallGamepadUI()`
    for `GamepadMode.FrameControlsManager`, `EventRegistry` and `C_InputInterfaceStyle`
    only. Its return value (whether the export loaded) must not gate any T2 test.
  - tests/stubs_spec.lua:
    - override binding set and clear
    - in-combat calls recorded as blocked and not applied
    - `PressBumper` uses override bindings (down, then up)
    - `SmartNavigationIgnoredTemplate` accepted
    - `SetAtlas` / `RegisterForClicks` recorded
    - `Reset` clears the new globals
- Sensitive: yes (combat lockdown, override bindings, focus hooks, taint)
- Status: done
- Record:
  - Completed: 2026-11-25
  - Files: Couchcraft/TabSwitch.lua (new), Couchcraft/Couchcraft.toc (edit), .luacheckrc (edit), tests/wow_stubs.lua (edit: override-binding fakes, PressBumper via overrides, SmartNavigationIgnoredTemplate, textures/atlas, InstallInputIcons), tests/stubs_spec.lua (edit), tests/tab_switch_spec.lua (new, 56 tests, none export-gated); also spec 004 + CLAUDE.md updated for the design change
  - **Design change (user decision):** round 1 reused Blizzard's `GamepadTabIndicatorsTemplate`. Security found that its OnLoad/Show/Hide write Blizzard's shared controller-binding state (CreateBindingGroup's id counter, binding manager stacks), tainting it for the session and risking Blizzard's own controller bindings being blocked in combat. Reworked to Couchcraft's own buttons and icons plus `SetOverrideBindingClick`/`ClearOverrideBindings` on a private owner, out of combat only (spec "How it should be built", AC14).
  - Review rounds: 3 (round 1: code APPROVE, security FAIL on shared-state taint, which led to the redesign above. Round 2: security PASS; code requested always clear+rebind on each focused apply, because Blizzard binds the same keys at the same priority on UIParent and can rebind while we stay focused. Round 3: both approved)
  - Coder model: opus (sensitive); round 3 stayed on opus because Fable escalation was unavailable (no usage credits) and the user chose Opus earlier
  - Deviations: `InputIconTextureState` is local in Blizzard's file, so it falls back to Normal=1 / Disabled=5; `RegisterWindow` raises only for a bad key/addon/frameName/focus, and function fields are checked at setup (quiet skip, for AC9); a switch to mouse/keyboard also unbinds "methods" entries (Blizzard's `ResetVars` skips `UnfocusGamepad`); `onSetup(window, refresh)` runs once at setup
  - Security: PASS (low: if `PLAYER_REGEN_DISABLED` fires already in lockdown, bindings stay until combat ends; presses do nothing then, so no protected call)
  - Tests: luacheck clean; busted 168 passing / 0 pending with the export, 153 / 15 pending (T1's) without; mutation check showed every guard is covered
  - Open nits: none
  - Unverified (in game): priority override beats Blizzard's bumper bindings and clearing restores them; the bound key delivers a down click; icon atlas names render on Forever; `GameFontNormal` exists; icon size and placement; `INPUT_DEVICE_INTERFACE_TRANSITION`, `C_InputInterfaceStyle`, `"Gamepad.RefreshFrameFocus"` for these windows; AC14 taint log run; LB/RB still work after a popup opens and closes while the window keeps focus
  - Carry to T3–T6: `entry.select` runs Blizzard tab code from our insecure click handler (out of combat only). Each window task must check that the window's selection state isn't something Blizzard relies on in combat; the Auction House (AC6) matters most.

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
    - `isSelected(window, tab)`: `tab:GetID() == PanelTemplates_GetSelectedTab(window)`.
      Resolve `PanelTemplates_GetSelectedTab` through `_G` at call time; if it's missing,
      return false.
    - `select(window, tab)`: `tab:Click()`, which is the same as clicking the tab.
  - Change nothing else about the Auction House. Don't hook any AH method, don't touch
    `SetDisplayMode`, don't read or write AH state beyond `AuctionHouseFrame.Tabs` and its
    selected tab. The only things Couchcraft adds there are its own container and buttons.
  - Add a comment noting that AH always reopens on Buy. `isSelected` is read fresh on each
    press, so switching starts from whichever tab is showing.
- Acceptance:
  - AC1 is manual (addon-tester's plan). In unit tests, a fake `AuctionHouseFrame` with
    three `Button` tabs whose `OnClick` sets `selectedTab`, plus `wow.InstallGamepadUI()`
    for focus:
    - focus shows the icons and binds the bumpers
    - `wow.PressBumper("RIGHT")` from Buy clicks Sell, then Auctions; RB at Auctions does
      nothing and greys the right icon; LB walks back
  - AC7: `ADDON_LOADED("Blizzard_AuctionHouseUI")` twice gives one set of Couchcraft frames.
  - AC6 is manual. This task must keep AH interaction to Couchcraft's own child frames, a
    read of the selected tab, and `tab:Click()`. The reviewers check that.
  - AC14: the AH flow leaves `wow.bindingCalls` empty.
  - AC12.
- Tests: tests/tab_switch_windows_spec.lua with an AH section covering the above. Also cover
  that no AH method was wrapped: compare function identities before and after setup.
- Sensitive: yes (Auction House; taint)
- Status: done
- Record:
  - Completed: 2026-11-25
  - Files: Couchcraft/TabSwitchWindows.lua (new), Couchcraft/Couchcraft.toc (edit), tests/tab_switch_windows_spec.lua (new, 17 tests)
  - **Deviation:** `isSelected` compares the tab's position in `window.Tabs` with `PanelTemplates_GetSelectedTab(window)`, not `tab:GetID()`. Forever's AH tabs have no `id=` (`GetID()` is 0) and PanelTemplates stores the selection as an index into `Tabs`. Verified against Blizzard's source by both reviewers.
  - Taint analysis (AC6): `tab:Click()` runs `SetDisplayMode` from addon code. It writes `displayMode` / `selectedTab`, toggles subframes, and calls `StaticPopup_Hide` for AH popups (that only writes when a matching popup is open, and an open popup takes controller focus, which unbinds us). Money actions are hardware-event-restricted `C_AuctionHouse` calls, not protected, with non-secret args, so tainted AH state can't block them. Optional hardening if the taint log ever blames Couchcraft: `SecureActionButtonTemplate` type=click.
  - Review rounds: 1 (approved first pass, nits only)
  - Coder model: opus (sensitive)
  - Security: PASS (low: AH subframe OnShow code runs from addon code after a bumper switch; taint-log pass in the manual plan)
  - Tests: luacheck clean; busted 185 passing / 0 pending with the export, 170 / 15 (T1's) without
  - Open nits: if `PanelTemplates_GetSelectedTab` is missing, nothing counts as selected (RB jumps to the first tab); could fall back to `window.selectedTab`
  - Unverified (in game): AC1 walk Buy→Sell→Auctions and stop at the ends; AC6 buy/bid/post/cancel after bumper use with `/console taintLog 1` (incl. after a buyout confirmation popup); bumpers inert while an AH popup is open; icons line up with the bottom tabs; reopen starts on Buy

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
    - `isSelected(window, tab)`: `tab:GetID() == PanelTemplates_GetSelectedTab(window)`,
      resolved through `_G` as in T3.
    - `select(window, tab)`: call `_G["LFGParentFrameTab" .. tab:GetID() .. "_OnClick"]` when
      that's a function. Otherwise call `tab:Click()` if the tab has one. Otherwise do
      nothing.
  - Hidden tabs, such as Who when it isn't shown, are skipped by `TabCycler`, which only
    uses visible tabs.
  - `.luacheckrc`: nothing new if you only use `_G[...]` lookups. Keep it that way.
- Acceptance:
  - AC4 is manual. In unit tests, a fake `LFGParentFrame` with three side-tab `Frame`s
    (no `Click`) and the global `LFGParentFrameTab1_OnClick`..`3`, which set `selectedTab`:
    - `wow.PressBumper` RB/LB call the right global
    - hiding `WhoListingTab` drops it from cycling
    - the bottom-tab fallback works when `ListingTab` is absent
  - AC9: a missing `LFGParentFrameTab2_OnClick` doesn't error.
  - AC12.
- Tests: a Group Finder section in tests/tab_switch_windows_spec.lua covering the above.
- Sensitive: yes (controller focus hooks)
- Status: todo

## T5: Support Collections
- Depends on: T4 (shared files)
- Files: Couchcraft/TabSwitchWindows.lua (edit), .luacheckrc (edit),
  tests/tab_switch_windows_spec.lua (edit)
- Do:
  - Register:
    - `key = "Collections"`, `addon = "Blizzard_Collections"`,
      `frameName = "CollectionsJournal"`, `focus = "fcm"`, `vertical = true`
    - `getParent = window.TabContainer`, so the icons sit beside the side tabs
    - `getTabs = window.TabContainer and window.TabContainer.Tabs`
    - `isSelected(window, tab)`: `tab:GetID() == CollectionsJournal_GetTab(window)`
    - `isEnabled`: the T1 default
    - `select(window, tab)`: `CollectionsJournal_ClickTab(tab)`. That's Collections' own
      tab-selection function, the same thing the custom mouse-up handler calls, so it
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
    - `isSelected(window, tab)`: `tab:GetChecked()`
    - `isEnabled`: the T1 default (`IsEnabled` and not `isDisabled`)
    - `select(window, tab)`: `tab:Click()`
  - `onSetup`: `hooksecurefunc(window, "UpdateCommunitiesTabs", refresh)`, if that method
    exists, so the icon positions follow tab visibility when the community or guild changes.
    Only hook it, never replace it.
  - `Blizzard_Communities` may load before Couchcraft. T2's init sweep covers that.
- Acceptance:
  - AC2 is manual. In unit tests, a fake `CommunitiesFrame` with five `CheckButton` tabs,
    `FocusGamepad`/`UnfocusGamepad` and `UpdateCommunitiesTabs` methods:
    - Guild layout (all five shown) and non-guild layout (only Chat and Roster): RB/LB move
      through visible tabs only and stop at the ends.
    - Calling `window:FocusGamepad()` shows the icons and binds the bumpers.
      `UnfocusGamepad()` hides them and clears the bindings.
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
- AC8 → T1 (pure logic), T2 (wiring), T5 and T6 (window entries)
- AC9 → T2, T4, T5
- AC10 → T2 and T6 (unit), plus review and the static grep by addon-tester
- AC11 → the `/build-ticket` release step (no task, by instruction)
- AC12 → every task
- AC13 → T2 (the combat guard, unit), plus the manual plan
- AC14 → T2 (unit + static check), T3 (AH flow check), plus the manual plan (Blizzard's
  bindings still work in and after combat; `/console taintLog 1` is clean)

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
- A Couchcraft `SetOverrideBindingClick(owner, true, "PADLSHOULDER"/"PADRSHOULDER", …)`
  takes priority over the gamepad UI's own priority overrides on `UIParent` while a window
  is focused. After `ClearOverrideBindings`, LB/RB go back to Blizzard's bindings. Test:
  AC1 to AC5.
- The binding click reaches our buttons as a "down" click (`OnClick` with `down == true`).
  Test: one press moves exactly one tab.
- `InputIconTextureSetUtility.GetActiveInputIconButtonTextures` and
  `InputIconTextureState` are readable by addons, and the atlases look like Blizzard's
  icons. Otherwise the "LB"/"RB" text fallback shows. Test: compare with the Character
  window.
- `SmartNavigationIgnoredTemplate` keeps D-pad navigation off Couchcraft's buttons. Test:
  D-pad around each window; the cursor never lands on the LB/RB icons.
- AC14: `/console taintLog 1`, then use the bumpers in each window, fight, and use the
  Character window's bumpers and the unit right-click menu in and after combat. No taint
  is attributed to Couchcraft.
- The FrameControlsManager fires `"Gamepad.RefreshFrameFocus"` for the Auction House,
  Collections and Group Finder. Test: the icons follow focus, including LT/RT between two
  open windows.
- Combat (AC13 and AC6): enter combat with a supported window focused.
  - No `ADDON_ACTION_BLOCKED`, and the icons hide.
  - The Character-window bumpers still work in and after combat.
  - The icons return after combat if the window is still focused.
