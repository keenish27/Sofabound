# Tasks for 005: Couchcraft Settings page
Spec: docs/specs/005-settings-page.md

Sensitive areas: TabSwitch's override bindings and secure buttons (spec 004 combat rules), and
taint in Blizzard's Options window from addon code that runs inside it (value-changed
callbacks, the "modifiable" predicate). T1 and T3 are `Sensitive: yes`.

Execution order: T1 and T2 can run in parallel (no shared files), then T3.

Release: the 0.4.0 bump and CHANGELOG entry (AC12) are done by `/build-ticket`'s release
step after T3. There's no task for them.

## Blizzard Settings API on Forever (checked in the export)

Paths are under `/Applications/World of Warcraft/_forever_/BlizzardInterfaceCode/Interface/AddOns/`.
Read them to confirm names. Never copy them into the repo.

`Blizzard_Settings_Shared` is not load-on-demand (`## AllowLoad: Both`, no `LoadOnDemand`),
so `Settings` exists when Couchcraft's `ADDON_LOADED` / `ns.OnInitialize` runs. Every name the
spec assumes exists:

| Spec item | Real name on Forever | File |
|---|---|---|
| Category | `Settings.RegisterVerticalLayoutCategory(name)` → returns `category, layout` | `Blizzard_Settings_Shared/Blizzard_Settings.lua:154`, `Blizzard_SettingsInbound.lua:176-180` |
| AddOns tab | `Settings.RegisterAddOnCategory(category)` | `Blizzard_Settings.lua:134` |
| Setting | `Settings.RegisterAddOnSetting(categoryTbl, variable, variableKey, variableTbl, variableType, name, defaultValue)` → returns `setting` | `Blizzard_Settings.lua:174` |
| Checkbox | `Settings.CreateCheckbox(category, setting, tooltip)` → returns the initializer; asserts `setting:GetVariableType() == "boolean"` | `Blizzard_Settings.lua:364, 388` |
| Section header | **global** `CreateSettingsListSectionHeaderInitializer(name, tooltip, newTagID)` (not under `Settings.`), added with `layout:AddInitializer(initializer)` | `Blizzard_SettingControls.lua:131`, `Blizzard_SettingsLayouts.lua:33` |
| Greying out | `initializer:SetParentInitializer(parentInitializer, modifyPredicate)`; `modifyPredicate()` returning false disables the control. Children re-evaluate on their own when the parent setting's value changes (`SettingsListElementMixin:Init` subscribes to the parent's variable) and indent under the parent | `Blizzard_SettingControls.lua:139-177, 330-340` |
| Change callback | `setting:SetValueChangedCallback(function(setting, value) … end)` | `Blizzard_Setting.lua:265` |
| Open page | `Settings.OpenToCategory(category:GetID())` → `C_SettingsUtil.OpenSettingsPanel(id)` | `Blizzard_Settings.lua:144`, `Blizzard_APIDocumentationGenerated/SettingsUtilDocumentation.lua` |
| Constants | `Settings.VarType.Boolean == "boolean"`, `Settings.Default.True == true` | `Blizzard_Settings.lua:11-22` |

Facts the tasks rely on:
- `RegisterAddOnSetting` goes through a secure attribute handler. It **errors if any top-level
  argument is a function** (`ErrorIfFunctionArgs` in `Blizzard_SettingsInbound.lua`) and asserts
  `variableTbl` is a table. It writes `defaultValue` into `variableTbl[variableKey]` only when
  that is nil. Reads and writes go straight to `variableTbl[variableKey]`, so the setting holds
  a reference to the table: Couchcraft must never replace `CouchcraftDB.tabSwitch` or its
  `windows` table after registration.
- Checkbox changes apply at once: `SettingMixin:SetValue` writes immediately unless the
  setting has the `Apply` commit flag, which addon settings don't get. Then the value-changed
  callbacks fire. This is a plain table write, so it's fine in combat.
- Opening in combat: Blizzard's Lua has **no** combat check on this path
  (`SettingsPanelMixin:Open` → `ShowUIPanel(SettingsPanel)`; `SettingsPanel` isn't a protected
  frame, and the game menu's Options button opens it in combat). But the C function
  `C_SettingsUtil.OpenSettingsPanel` is documented `HasRestrictions = true`, and what that
  restriction covers isn't documented. Calling a restricted function from addon code can raise
  `ADDON_ACTION_BLOCKED`, which `pcall` can't catch. T3 therefore **prints a message in combat
  instead of opening** (the spec allows either). See "Questions for the user".
- `Blizzard_Settings` (the separate addon) only sets `SettingsAddonLoaded = true`; nothing to use.

## T1: Add tab switching settings data and make TabSwitch follow them
- Depends on: none
- Files: Couchcraft/TabSwitch.lua (edit), Couchcraft/TabSwitchWindows.lua (edit),
  tests/tab_switch_spec.lua (edit), tests/tab_switch_windows_spec.lua (edit),
  tests/core_spec.lua (edit, only if a merge test fits better there)
- Do:
  - **Defaults (`TabSwitch.lua`, at file load):** set
    `ns.DB_DEFAULTS.tabSwitch = { enabled = true, windows = {} }`. `RegisterWindow` adds
    `ns.DB_DEFAULTS.tabSwitch.windows[entry.key] = true`, so a window added later gets its
    default (and, in T3, its checkbox) without editing Core. All registration happens at file
    load, before Core's `ADDON_LOADED` merge, so `Util.MergeDefaults` fills them in. No
    `schemaVersion` change and no migration (spec "Data & SavedVariables"). Don't edit
    `Core.lua`.
  - **Registry:** add a required `displayName` (non-empty string) to entries, validated in
    `ValidateEntry` like `key` (a bad one raises at load). In `TabSwitchWindows.lua`:
    `displayName = "Auction House"` for `AuctionHouse` and `displayName = "Communities"` for
    `Communities`.
  - **Read API (pure reads, no side effects):**
    - `TabSwitch.IsEnabled()`: the master value. True when `ns.db` or `ns.db.tabSwitch` isn't
      a table yet (before init).
    - `TabSwitch.IsWindowEnabled(key)`: `IsEnabled()` and `windows[key] ~= false`. A key with
      no saved value is on.
    - `TabSwitch.GetWindows()`: a new array of `{ key = …, displayName = … }` in registration
      order. This is a copy; callers can't change the registry.
    - Always read `ns.db.tabSwitch` at call time; never cache the table (T3's settings hold a
      reference to it).
  - **Effective focus.** Keep tracking `rec.focused` exactly as now, whether or not the window
    is enabled, so turning it back on while focused works "as if focus had just arrived". In
    `Apply`, bind/show only when `rec.focused and TabSwitch.IsWindowEnabled(rec.entry.key)`;
    otherwise take the existing unfocused branch (unbind if it's `boundRec`, hide the
    container).
  - **Nothing for a disabled window:** `Refresh` returns early when the window isn't enabled
    (no re-anchoring, no icon `Show`, no `UpdateTargets`). `UpdateTargets` and the poll already
    only act on `boundRec`, which can only be an enabled window after this change; keep it that
    way. Setup and hooks stay installed regardless (spec "Effect").
  - **`TabSwitch.SettingsChanged()`** (T3 calls it from the value-changed callbacks):
    - In combat (`InCombat()`): do nothing. The value is already saved; the existing
      `PLAYER_REGEN_ENABLED` handler re-evaluates and runs `ApplyAll`, which now reads the
      settings. In combat nothing is bound anyway (`PLAYER_REGEN_DISABLED` unbound it).
    - Out of combat: `EvaluateManagerEntries()` then `ApplyAll()`. Entries not yet set up are
      skipped by `Apply`'s status check, so a setting changed before the window's addon loads
      just takes effect at setup.
    - Never errors when called before init or with no entries set up.
  - Update the header comment: the settings gate binding/showing/targets; combat rules
    unchanged.
- Acceptance:
  - AC3 (unit): master off → after `SettingsChanged()`, a focused AH and a focused Communities
    are unbound (`wow.overrideBindings[owner]` empty) and their containers hidden; focus
    changes and `wow.PressBumper` do nothing; `windows` values are unchanged. Master on again →
    each window follows its own value.
  - AC4 (unit): `windows.AuctionHouse = false`, master on → AH focus binds nothing and shows
    nothing, Communities focus binds and switches tabs. Then the reverse.
  - AC5 (unit): a focused, bound window turned off → unbound and hidden at once; turned back
    on while still focused → bound, icons shown, click targets set (no new focus event
    needed). Works for both `"fcm"` and `"methods"` entries.
  - AC6 (unit): with `wow.inCombat = true`, changing the DB and calling `SettingsChanged()`
    makes no override call and no `wow.blocked` entry; after `PLAYER_REGEN_ENABLED` the state
    matches the settings.
  - AC7 (unit): a 0.3.0 DB (`{ schemaVersion = 1 }`) after init has
    `tabSwitch = { enabled = true, windows = { AuctionHouse = true, Communities = true } }`;
    saved `false` values survive a reload (`LoadAndInit` with that DB); corrupted
    `tabSwitch = "x"` and `windows = 5` are replaced with defaults; a non-boolean window value
    is replaced with `true`.
  - Edge cases (unit): a window skipped at setup (spec 004 AC9) can be toggled with no error;
    a window whose addon isn't loaded yet when the setting changes sets up later following the
    saved value; `IsWindowEnabled("Unknown")` is true when master is on.
  - Every existing spec 004 test still passes unchanged (defaults are all on).
  - AC12: `~/.luarocks/bin/luacheck Couchcraft tests` clean; `~/.luarocks/bin/busted` passes
    with 0 pending (with the export).
- Tests: tests/tab_switch_spec.lua (fake entries: master, per-window, immediate apply, combat
  deferral, read API, `GetWindows` order and copy, `displayName` validation),
  tests/tab_switch_windows_spec.lua (the real AH and Communities entries: display names,
  AC3/AC4/AC5 flows with `wow.PressBumper`), DB default/merge cases in whichever of
  tab_switch_spec or core_spec fits.
- Sensitive: yes (combat lockdown, override bindings, secure button attributes; new
  SavedVariables keys, no migration)
- Status: done
- Record:
  - Completed: 2026-11-25
  - Files: Couchcraft/TabSwitch.lua (edit), Couchcraft/TabSwitchWindows.lua (edit: `displayName` "Auction House" / "Communities"), tests/tab_switch_spec.lua (edit: +23 tests; `Entry()` helper gains a default `displayName`), tests/tab_switch_windows_spec.lua (edit: +8 tests)
  - Design: defaults `ns.DB_DEFAULTS.tabSwitch = { enabled = true, windows = WINDOW_DEFAULTS }`, with `RegisterWindow` adding each key; saved tables are never replaced (MergeDefaults fills in place, every read is at call time via `SettingsTable()`); active = focused and enabled; `Apply` binds only active entries; `ApplyAll` handles inactive entries first; `Refresh` returns early when off; `SettingsChanged()` does nothing in combat (`PLAYER_REGEN_ENABLED` catches up), otherwise re-evaluates focus and runs `ApplyAll`
  - Deviation: no explicit on/off check in `UpdateTargets`; the `boundRec` guard already covers it (a mutation run showed the extra check couldn't trigger)
  - Review rounds: 1 (approved first pass, nits only)
  - Coder model: opus (sensitive)
  - Security: PASS (no findings)
  - Tests: luacheck clean; busted 276 passing / 0 pending with the export, 260 / 16 (export-gated stub tests) without; mutation checks on each guard
  - Open nits: a saved "off" might not apply to a window bound before Couchcraft's own `ADDON_LOADED` (practically unreachable; fix by calling `SettingsChanged()` at the end of init); stale window keys remain in saved `windows` (harmless; T3 must build checkboxes from `GetWindows()`)
  - Carry to T3: register from `ns.OnInitialize` (after the merge), binding to `CouchcraftDB.tabSwitch` (key `enabled`) and `.windows` (key per window), never replacing those tables
  - Unverified (in game, once T3 exists): toggling while a window is focused unbinds and rebinds at once; a combat change applies after combat; a pre-0.4.0 DB starts all on

## T2: Stub Blizzard's Settings API for tests
- Depends on: none (parallel with T1: no shared files)
- Files: tests/wow_stubs.lua (edit), tests/stubs_spec.lua (edit)
- Do:
  - Add `M.InstallSettings()`. **Not** installed by `Reset()`, so the default state is "the
    Settings API is missing" (AC11). Write it from the table above; don't paste Blizzard code.
    It installs:
    - `Settings.VarType = { Boolean = "boolean", String = "string", Number = "number" }`,
      `Settings.Default = { True = true, False = false }`.
    - `Settings.RegisterVerticalLayoutCategory(name)` → `category, layout`. The category has
      `GetID()` (unique numbers) and `GetName()`; the layout has `AddInitializer(init)` and
      keeps them in order.
    - `Settings.RegisterAddOnCategory(category)`: records it in `M.settingsUI.addOnCategories`.
    - `Settings.RegisterAddOnSetting(category, variable, variableKey, variableTbl, variableType,
      name, defaultValue)`, faithful to the client:
      - errors if any argument is a function, or `variableTbl` isn't a table, or `variable` is
        already registered;
      - writes `defaultValue` into `variableTbl[variableKey]` only when it's nil;
      - returns a setting with `GetValue()` / `SetValue(value)` reading and writing
        `variableTbl[variableKey]` directly (`SetValue` errors on a value of the wrong type,
        then fires the callbacks), `GetVariable()`, `GetVariableType()`, `GetName()`,
        `SetValueChangedCallback(fn)` (calls `fn(setting, value)` after each `SetValue`).
    - `Settings.CreateCheckbox(category, setting, tooltip)`: asserts the setting is boolean,
      adds an initializer to the category's layout and returns it. Initializers have
      `GetSetting()`, `GetName()`, `GetTooltip()`, `SetParentInitializer(parent, predicate)`
      (errors on self or nil parent), `GetParentInitializer()`, `AddModifyPredicate(fn)`,
      `EvaluateModifyPredicates()`.
    - Global `CreateSettingsListSectionHeaderInitializer(name, tooltip, newTagID)` → an
      initializer with `kind = "header"` and `GetName()`.
    - `Settings.GetSetting(variable)`, `Settings.OpenToCategory(id, scrollTo)`: records
      `{ id, scrollTo, inCombat = M.inCombat }` in `M.settingsUI.opened`.
    - `M.settingsUI = { categories, addOnCategories, settings, opened }` for assertions.
  - Add `Settings` and `CreateSettingsListSectionHeaderInitializer` to `INSTALLED`; `Reset()`
    clears `M.settingsUI`.
  - **Signature check against the export** (keeps the stub honest): a stubs_spec test that,
    when `wow.HasBlizzardUI()`, reads `Blizzard_Settings_Shared/Blizzard_Settings.lua`,
    `Blizzard_SettingControls.lua` and `Blizzard_Setting.lua` from `wow.BlizzardUIPath()` and
    asserts the `function …(…)` lines for `Settings.RegisterVerticalLayoutCategory`,
    `Settings.RegisterAddOnCategory`, `Settings.RegisterAddOnSetting`, `Settings.CreateCheckbox`,
    `Settings.OpenToCategory`, `CreateSettingsListSectionHeaderInitializer`,
    `SettingsElementHierarchyMixin:SetParentInitializer` and `SettingMixin:SetValueChangedCallback`
    have the parameter lists in the table above. `pending(wow.BLIZZARD_UI_MISSING)` when the
    export is missing.
- Acceptance:
  - Supports AC1, AC3, AC8, AC11 testing in T3.
  - AC12: luacheck clean; busted passes with 0 pending with the export (the signature test
    runs and passes).
- Tests: tests/stubs_spec.lua: `Reset` leaves `Settings` nil; `InstallSettings` round trip
  (category/layout, default written only when nil, function arg rejected, duplicate variable
  rejected, `SetValue` writes the table and fires the callback, wrong type errors, checkbox
  rejects a non-boolean setting, parent predicate evaluation, header initializer,
  `OpenToCategory` recorded with the combat flag); the export signature check.
- Sensitive: no
- Status: done
- Record:
  - Completed: 2026-11-25
  - Files: tests/wow_stubs.lua (edit: `M.InstallSettings`, `M.settingsUI`, Settings API fake), tests/stubs_spec.lua (edit: +9 tests incl. an export-gated signature check of 8 Blizzard Settings functions)
  - Review rounds: 2 (round 1: code-reviewer found the function-argument check used ipairs and stopped at the first nil, unlike the client's check of all seven args; fixed with a numeric loop and a test, plus a comment on the explicit VarType. Round 2: approved)
  - Coder model: sonnet
  - Security: PASS (no findings; test-only, no Blizzard code copied, file reads limited to fixed names under the export folder)
  - Tests: luacheck clean; busted 276 passing / 0 pending with the export (incl. T1's in-progress tests in the tree), 260 / 16 without
  - Open nits: on a duplicate registration the client writes the default before raising, the stub raises first
  - Carry to T3 (reviewer guidance): in the client, registrations run inside a forbidden frame's attribute handler, and a failed `RegisterAddOnSetting` may return the previous call's result instead of raising. Don't rely on `pcall`: validate arguments first (no functions, table `variableTbl`, unique `Couchcraft_`-prefixed variables) and check `setting:GetVariable()` afterwards. Manual: `/reload` twice and confirm no "previously registered" error.
  - Unverified: none (test-only)

## T3: Register the Couchcraft Settings page and `/couchcraft settings`
- Depends on: T1, T2
- Files: Couchcraft/Settings.lua (new), Couchcraft/Couchcraft.toc (edit: add `Settings.lua`
  after `TabSwitchWindows.lua`), .luacheckrc (edit), tests/settings_spec.lua (new)
- Do:
  - **`Couchcraft/Settings.lua`** (`local addonName, ns = ...`). Header comment: uses only the
    Settings API; registers only Couchcraft's own category and settings; never touches the
    game menu, `SettingsPanel`, other categories or Blizzard settings (spec "Where the page
    lives", AC10).
  - **Registration in `ns.OnInitialize`** (after SavedVariables are merged; Settings_Shared is
    already loaded):
    1. Check that `Settings` is a table and that `RegisterVerticalLayoutCategory`,
       `RegisterAddOnCategory`, `RegisterAddOnSetting`, `CreateCheckbox` are functions, and
       that `CreateSettingsListSectionHeaderInitializer` is a function. If anything is
       missing, return quietly (AC11). Read globals at call time.
    2. Run the rest inside `pcall`; on failure stay quiet and leave the page unregistered.
       `Settings.RegisterAddOnCategory` is called **last**, so a failure part way through never
       shows a half-built page.
    3. `local category, layout = Settings.RegisterVerticalLayoutCategory("Couchcraft Settings")`.
    4. Header: `layout:AddInitializer(CreateSettingsListSectionHeaderInitializer("QoL"))`. This
       is Blizzard's section-header element for vertical layouts, so no fallback is needed.
    5. Master: `Settings.RegisterAddOnSetting(category, "COUCHCRAFT_TABSWITCH_ENABLED",
       "enabled", ns.db.tabSwitch, Settings.VarType.Boolean, "Controller bumper tab switching",
       Settings.Default.True)`. No function arguments (Blizzard errors on them). Then
       `masterInit = Settings.CreateCheckbox(category, masterSetting,
       "LB/RB switch tabs in supported windows while using a controller.")`.
    6. For each `ns.TabSwitch.GetWindows()` entry, in order:
       `Settings.RegisterAddOnSetting(category, "COUCHCRAFT_TABSWITCH_WINDOW_" .. key, key,
       ns.db.tabSwitch.windows, Settings.VarType.Boolean, displayName, Settings.Default.True)`,
       `Settings.CreateCheckbox(category, setting)`, then
       `init:SetParentInitializer(masterInit, IsMasterOn)`, where `IsMasterOn` is one local
       function that only returns `ns.TabSwitch.IsEnabled()`. Blizzard calls this predicate
       from its own Options code, so it must only read: no writes, no frame calls, no prints.
    7. On every setting (master and windows): `setting:SetValueChangedCallback(OnChanged)`,
       where `OnChanged` only calls `ns.TabSwitch.SettingsChanged()` (T1 handles combat).
    8. `Settings.RegisterAddOnCategory(category)`; keep `category` in a file local.
  - **Slash command:** `ns.RegisterSlashCommand("settings", OpenSettings, "Open the Couchcraft
    Settings page")`, registered at file load so `/couchcraft help` always lists it.
    `OpenSettings`:
    - page not registered (API missing or registration failed): `ns.Print("The settings page
      isn't available on this client.")`;
    - `InCombatLockdown()` is true: `ns.Print("Settings can be opened after combat.")` and don't
      call anything (see the combat note above);
    - otherwise `Settings.OpenToCategory(category:GetID())`.
  - **Never** reference `GameMenuFrame`, `MainMenuFrameMixin`, `AddButton`, `SettingsPanel`,
    `C_SettingsUtil`, `Settings.SetValue` / `Settings.RegisterProxySetting`, or Blizzard's own
    categories. Don't write to the setting objects or initializers beyond the calls above.
  - **`.luacheckrc`** `read_globals`, alphabetical: add `CreateSettingsListSectionHeaderInitializer`
    and `Settings`.
- Acceptance:
  - AC1 (unit, with `wow.InstallSettings()`): after `LoadAndInit`, exactly one add-on category
    named "Couchcraft Settings"; its layout holds, in order, a "QoL" header, then checkboxes
    "Controller bumper tab switching" (with the tooltip), "Auction House", "Communities"; all
    read true on a fresh DB. Settings point at `CouchcraftDB.tabSwitch` / `.windows` (the same
    tables, so a `SetValue` shows up in `CouchcraftDB`).
  - AC3 (unit): the per-window initializers' parent is the master initializer; their
    predicates return false after `masterSetting:SetValue(false)` and true again after
    `SetValue(true)`; per-window values are unchanged. Through the stub `SetValue`, master off
    unbinds a focused window and hides its icons.
  - AC4/AC5 (unit): `SetValue(false)` on the Auction House setting while the AH is focused and
    bound unbinds and hides it at once; Communities keeps working; `SetValue(true)` rebinds.
  - AC6 (unit): `SetValue` with `wow.inCombat = true` updates `CouchcraftDB` at once, makes no
    override call and no `wow.blocked` entry; after `PLAYER_REGEN_ENABLED` bindings match.
  - AC7 (unit): with saved `false` values in `CouchcraftDB`, the registered settings read
    false after `LoadAndInit` (Blizzard's default fill doesn't overwrite them).
  - AC8 (unit): `/couchcraft settings` calls `OpenToCategory` with the category's ID;
    `/couchcraft help` lists `settings`; in combat it prints the combat message and records no
    open; with the API missing it prints the "not available" message.
  - AC10 (static): a test reads every file in `wow.TocFiles()` and asserts none contains
    `GameMenuFrame`, `MainMenuFrameMixin`, `AddButton`, `SettingsPanel` or `C_SettingsUtil`.
  - AC11 (unit): without `InstallSettings()`, `LoadAndInit` raises nothing, no category is
    registered, and T1's switching still follows `CouchcraftDB.tabSwitch`. Also: a `Settings`
    table missing one function, and a `CreateCheckbox` that errors, each leave no category
    registered and no error.
  - AC2, AC9: manual (addon-tester's plan). Reviewers check the taint rules above: no function
    arguments to Settings APIs, predicate and callback are read-only / call only
    `SettingsChanged`, nothing touches the game menu or `SettingsPanel`.
  - AC12: luacheck clean; busted passes with 0 pending (with the export).
- Tests: tests/settings_spec.lua covering all of the above, using `wow.InstallSettings()`
  before `wow.LoadAndInit` and `wow.InstallGamepadUI()` plus fake AH/Communities windows (as in
  tab_switch_windows_spec) for the binding flows.
- Sensitive: yes (taint in Blizzard's Options window; combat lockdown via TabSwitch bindings)
- Status: done
- Record:
  - Completed: 2026-11-25
  - Files: Couchcraft/Settings.lua (new), Couchcraft/Couchcraft.toc (edit), .luacheckrc (edit: `Settings`, `CreateSettingsListSectionHeaderInitializer`), tests/settings_spec.lua (new, 40 tests)
  - Design: registration runs once from `ns.OnInitialize` inside `pcall(Build)`. Every `RegisterAddOnSetting` argument is checked first and the result checked after (`setting:GetVariable()` equals the requested variable; category name; layout). Callbacks are attached only after full success, and `RegisterAddOnCategory` runs last. Checkboxes are built from `TabSwitch.GetWindows()` and bound to `CouchcraftDB.tabSwitch` / `.windows`. The predicate only reads and `OnChanged` only calls `TabSwitch.SettingsChanged()`. `SettingsChanged()` runs once at the end of init, which closes T1's nit. `/couchcraft settings` shows a not-available message, a combat message, or opens with `OpenToCategory(category:GetID())`.
  - Deviations: uppercase `COUCHCRAFT_TABSWITCH_ENABLED` / `COUCHCRAFT_TABSWITCH_WINDOW_<key>` variable names (unique and prefixed, as Blizzard recommends); literal `true` default instead of `Settings.Default.True`; test order LoadAddon → InstallGamepadUI → InstallSettings → ADDON_LOADED (Reset clears Settings); own minimal window fakes in settings_spec
  - Review rounds: 1 (approved first pass, nits only)
  - Coder model: opus (sensitive)
  - Security: PASS. Value-changed callbacks run through `CallbackRegistry` → `secureexecuterange`, so our taint stays in our callback. Low: the modify predicate is called directly, so keep it read-only.
  - Tests: luacheck clean; busted 316 passing / 0 pending with the export, 300 / 16 (earlier export-gated stub tests) without
  - Open nits: header and checkbox initializers come back through the same secure-handler result and could be stale; could check `header ~= cat` and `init:GetSetting() == setting` before parenting or adding
  - Unverified (in game): page under Options → AddOns as "Couchcraft Settings" with a QoL header; `/couchcraft settings` lands on it; window boxes indent and grey out with the master; controller reaches and toggles all three; `/reload` twice gives no "previously registered" error; AC9 taint run (toggle boxes, then change a Blizzard keybinding and setting in the same session, open Options in combat from the game menu, check taint.log)

## Gaps
None. Mapping:
- AC1 → T3 (unit), manual
- AC2 → T3 (built only from Blizzard's standard controls), manual
- AC3 → T1 (switching), T3 (greying via `SetParentInitializer`), manual
- AC4 → T1, T3, manual
- AC5 → T1 (`SettingsChanged`), T3 (callback wiring), manual
- AC6 → T1, T3, manual
- AC7 → T1 (defaults, merge, persistence), T3 (settings bound to `CouchcraftDB`), manual
- AC8 → T3, manual
- AC9 → manual (T3 reviewers check the taint rules)
- AC10 → T3 (static test)
- AC11 → T3 (unit), T1 (switching without the page)
- AC12 → every task, plus the `/build-ticket` release step (no task, by instruction)

## Questions for the user
None. Answered: `/couchcraft settings` in combat prints "Settings can be opened after
combat." and doesn't open (option A, user decision). Options stays reachable in combat
through the Esc menu.

## T4: Rename the Options → AddOns category to "Couchcraft"
- Depends on: T3
- Files: Couchcraft/Settings.lua (edit), tests/settings_spec.lua (edit), CHANGELOG.md (edit:
  the unreleased 0.4.0 entry only)
- Do: the user asked, after the in-game test, that the AddOns list entry show just the
  addon name. Change the category name from "Couchcraft Settings" to "Couchcraft" (the
  constant, the `CheckCategory` name check, comments, and the `/couchcraft settings` help
  text, e.g. "Open the Couchcraft settings page"). Update the 0.4.0 CHANGELOG bullet to
  say the page is "Couchcraft" in Options → AddOns. Change nothing else, and don't bump
  the version (0.4.0 isn't released yet).
- Acceptance: AC1 (category name), AC8 (help text); all tests pass with 0 pending.
- Tests: update the name assertions in tests/settings_spec.lua.
- Sensitive: no
- Status: done
- Record:
  - Completed: 2026-11-26
  - Files: Couchcraft/Settings.lua (edit: `CATEGORY_NAME = "Couchcraft"`, header comment, help text), tests/settings_spec.lua (edit: name and help-text assertions), CHANGELOG.md (edit: 0.4.0 first bullet); docs updated (spec 005, this file's in-game list, test plan steps)
  - Review rounds: 1 (approved, one docs nit fixed: the in-game list still said "Couchcraft Settings")
  - Coder model: sonnet
  - Security: PASS (name check runs on our own returned category object, and opening uses its ID, so a name clash is only cosmetic)
  - Tests: luacheck clean; busted 316 passing / 0 pending with the export
  - Open nits: none
  - Unverified (in game): the AddOns list shows "Couchcraft"

## Unverified on Forever (for addon-tester's in-game plan)
- The page shows under Options → AddOns as "Couchcraft" (renamed in T4), and `OpenToCategory` lands on
  it (AC1, AC8).
- The per-window checkboxes grey out and indent under the master, and grey/un-grey at once
  when the master is toggled (AC3).
- Controller navigation reaches and toggles all three checkboxes (AC2).
- What `OpenSettingsPanel`'s restriction covers (question 1).
- AC9 taint run: `/console taintLog 1`, visit the page and toggle settings, then change a
  Blizzard option and a key binding, open/close Options in and out of combat; nothing blames
  Couchcraft.
