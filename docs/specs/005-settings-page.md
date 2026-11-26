# 005: Couchcraft Settings page

Status: Built
Client: WoW Forever, Interface 16001
Version bump: minor (0.3.0 → 0.4.0)

## Goal
Let the player turn controller bumper tab switching (spec 004) off entirely, or for
individual windows, from a "Couchcraft" settings page they can reach with a controller.

## User stories
- As a player, I open Esc → Options → AddOns → **Couchcraft** and see a **QoL**
  section with checkboxes for bumper tab switching.
- As a player, I untick "Controller bumper tab switching" and LB/RB stop switching tabs in
  every supported window. The per-window boxes grey out.
- As a player, I untick only "Auction House" and bumpers keep working in Communities but
  not in the Auction House.
- As a controller player, I can do all of this with the controller, because Blizzard's
  Options window already supports controller navigation.
- As a player, `/couchcraft settings` opens the page directly.

## Behavior

### Where the page lives (user decision)
- The page is a category in **Blizzard's Options window, AddOns tab**, named
  **Couchcraft** (just the addon name; changed after the in-game test, user decision),
  built with Blizzard's Settings API
  (`Settings.RegisterVerticalLayoutCategory`, `Settings.RegisterAddOnCategory`).
  There's no custom window.
- **No button is added to the Esc game menu.** Reading Blizzard's code showed the menu
  rebuilds its buttons from a shared pool on every show (`GameMenuFrameMixin:InitButtons`
  → `MainMenuFrameMixin:AddButton`). Adding a button from addon code writes into that pool
  and the menu's layout state. That would taint the menu, and Log Out / Exit / panel
  actions could then fail in combat, the same kind of problem designed out in spec 004.
  The Options window is already on the game menu, so the page is reachable with the
  controller without changing the menu.

### Page contents
- A **QoL** section header. Use Blizzard's section-header element for vertical layouts if
  it exists on Forever. If it doesn't, the task picks the closest Blizzard-supported way
  and explains it.
- Checkboxes, in this order:
  1. **Controller bumper tab switching** (master). Default: on. Tooltip: LB/RB switch tabs
     in supported windows while using a controller.
  2. One checkbox per supported window. Default: on. Built from the TabSwitch registry, so
     a window added later gets its checkbox automatically. Labels are the window's display
     name: **Auction House**, **Communities**.
- When the master is off, the per-window checkboxes are **greyed out** (disabled). They keep
  their values and become active again when the master is turned back on.

### Effect
- Changes apply **immediately**. No `/reload` is needed.
- **Window effectively off** (master off, or its own box off):
  - Couchcraft never binds LB/RB for it.
  - It never shows its icons.
  - It never updates its secure click targets.
  - If it's currently focused and bound, it's unbound and its icons hide at once.
  - Setup and hooks may stay installed, since they're harmless while off.
- **Turned back on while the window has controller focus:** it binds and shows its icons as
  if focus had just arrived.
- **Changed during combat:** the setting is saved right away, and the binding change
  follows spec 004's combat rules: nothing binds, unbinds or shows in combat, and the
  state catches up on `PLAYER_REGEN_ENABLED`.

### Slash command
- `/couchcraft settings` opens Options straight to the Couchcraft page, and is
  listed in `/couchcraft help`.
- In combat, the command prints "Settings can be opened after combat." and doesn't open
  anything (user decision). Blizzard's open function is marked restricted with no detail,
  and a block couldn't be caught. Options stays reachable in combat through the Esc menu.

## Data & SavedVariables
- Account-wide, in `CouchcraftDB` (user decision), merged with defaults on `ADDON_LOADED`
  through the existing `Util.MergeDefaults`:
  ```lua
  tabSwitch = {
    enabled = true,
    windows = { AuctionHouse = true, Communities = true },  -- keyed by TabSwitch entry key
  }
  ```
- Upgrade from 0.3.0: the keys don't exist yet, so defaults fill them in and everything
  stays on. No migration is needed, and `schemaVersion` stays 1.
- A window key with no saved value is treated as on, which covers windows added later.
- No per-character settings.

## Events / APIs involved
- Blizzard Settings API (verify each exists on Forever):
  - `Settings.RegisterVerticalLayoutCategory`
  - `Settings.RegisterAddOnCategory`
  - `Settings.RegisterAddOnSetting`
  - `Settings.CreateCheckbox`
  - section header initializer
  - parent/child "modifiable" dependency for greying out (e.g. `SetParentInitializer`)
  - `Settings.OpenToCategory`
- Existing pieces:
  - TabSwitch registry, extended to give each entry a display name and to expose an
    "is enabled" check
  - `ns.RegisterSlashCommand`
  - `ns.OnInitialize`
- Every new global read goes in `.luacheckrc` deliberately. Tests stub the Settings API.

## Combat & taint considerations
- The Settings API is Blizzard's supported way for addons to add Options pages.
  Couchcraft only registers its own category and settings. It doesn't touch the game menu,
  other categories, or Blizzard's own settings.
- Known risk to check in review and in game: addon Options pages have caused taint in
  Blizzard's Options window before. After visiting the Couchcraft page, changing a Blizzard
  setting or a key binding must still work, including during combat.
- Saving a setting in combat is fine, since it's a plain table write. Binding changes keep
  spec 004's out-of-combat rule.

## Addon communication
None.

## Edge cases
- `/reload` and relog: the settings persist and are applied when the windows set up.
- A window's Blizzard addon isn't loaded yet when the setting changes: the setting is just
  stored and takes effect when the window sets up.
- Master turned off then on with per-window boxes changed in between: each window follows
  its own box.
- A supported window that was skipped at setup (spec 004 AC9): its checkbox still exists
  and has no effect.
- SavedVariables corrupted (e.g. `tabSwitch` not a table): `MergeDefaults` replaces it
  with defaults.

## Out of scope
- An Esc game menu button. Rejected because of taint risk; reachable through Options.
- A custom standalone settings window.
- Per-character settings.
- Any settings beyond bumper tab switching.
- Group Finder, Collections and the Auction House Buy popup.

## Acceptance criteria
- [ ] AC1: Esc → Options → AddOns shows **Couchcraft** with a **QoL** section
  containing "Controller bumper tab switching", "Auction House" and "Communities"
  checkboxes, all on by default. *(manual + unit on registration with stubs)*
- [ ] AC2: The page and its checkboxes are reachable and toggleable with the controller
  alone. *(manual)*
- [ ] AC3: Master off: LB/RB no longer switch tabs or show icons in either window. The
  per-window boxes are greyed out and keep their values. Master on again restores each
  window's own setting. *(unit + manual)*
- [ ] AC4: Auction House off with master on: no bumper switching or icons in the AH, while
  Communities still works. The same holds the other way round. *(unit + manual)*
- [ ] AC5: Changes apply immediately without `/reload`. Turning a window off while it's
  focused unbinds it and hides its icons at once. Turning it back on while focused binds
  it. *(unit + manual)*
- [ ] AC6: A change made in combat is saved at once, and its binding effect happens only
  after combat. Nothing is blocked. *(unit + manual)*
- [ ] AC7: Settings persist across `/reload` and relog, and are account-wide. Upgrading from
  0.3.0 starts with everything on. *(unit + manual)*
- [ ] AC8: `/couchcraft settings` opens the Couchcraft settings page, and `/couchcraft help`
  lists it. In combat it prints "Settings can be opened after combat." and doesn't open. *(unit + manual)*
- [ ] AC9: No taint: after visiting the page and toggling settings, changing a Blizzard
  option and a key binding still works. Opening and closing Options in and out of combat
  still works, and the taint log shows nothing naming Couchcraft. *(manual)*
- [ ] AC10: Couchcraft doesn't modify the game menu: no hook on `GameMenuFrame` or
  `MainMenuFrameMixin`, and no `AddButton` call. *(static)*
- [ ] AC11: A missing Settings API on Forever skips the page quietly with no errors, and
  bumper switching keeps following the saved settings. *(unit)*
- [ ] AC12: The release step bumps the TOC to 0.4.0 and adds a CHANGELOG entry. luacheck is
  clean and all busted tests pass with 0 pending (with the Blizzard export).
  *(automated)*

## Open questions
None.
