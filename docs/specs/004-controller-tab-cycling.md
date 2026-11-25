# 004: Controller bumper tab switching for more windows

Status: Approved
Client: WoW Forever, Interface 16001
Version bump: minor (0.2.0 → 0.3.0)

## Goal
With WoW's built-in controller support, LB/RB switch tabs in the Character and Professions
windows but do nothing in several other tabbed windows. Make the bumpers switch tabs in
those windows too, so the controller behaves the same everywhere.

## User stories
- As a controller player, when the Auction House, Communities, Collections or Group
  Finder window has controller focus, RB moves to the next tab and LB to the previous one,
  just as in the Character window.
- As a controller player, I see the same LB/RB button icons next to the tabs that
  Blizzard shows on the Character window, so I know the bumpers work there.
- As a mouse-and-keyboard player, nothing changes for me.

## Behavior

### Windows in scope

| Window | Blizzard frame (Forever) | Loaded by | Tabs |
|---|---|---|---|
| Auction House | `AuctionHouseFrame` | `Blizzard_AuctionHouseUI` (load-on-demand) | Buy, Sell, Auctions |
| Communities | `CommunitiesFrame` | `Blizzard_Communities` | Chat, Roster, Guild Benefits, Guild Info, Guild Play Settings (`GuildPreferredPlaySettingsTab`) (only the visible ones) |
| Collections | `CollectionsJournal` | `Blizzard_Collections` (load-on-demand) | the visible side tabs (Mounts, Pets, Toys, …) |
| Group Finder | `LFGParentFrame` (Forever's vanilla-style group finder) | `Blizzard_GroupFinder_VanillaStyle` (load-on-demand) | its visible tabs (Listing, Browse, and Who when shown) |

Achievements (Legacy Challenges on Forever) already support the bumpers. The user
confirmed this, so they're out of scope.

### What the player sees and does
1. Open one of the windows in scope while using the controller, so the window has
   controller focus.
2. LB and RB icons appear next to the first and last visible tabs, in the same style as
   the Character window.
3. RB selects the next visible, enabled tab. LB selects the previous one. Selecting a tab
   does exactly what clicking it does.
4. At the last tab, RB does nothing and its icon greys out. LB at the first tab works the
   same way. There's no wrap-around, matching Blizzard's windows.
5. Hidden tabs are skipped, for example guild tabs when you're not in a guild, or
   Collections tabs not available on Forever. Disabled tabs are skipped too.
6. When the window loses controller focus or closes, the icons hide and LB/RB go back to
   their normal controller bindings.
7. With mouse and keyboard, nothing changes: no icons and no new behavior.

### How it should be built (from reading Blizzard's exported UI code)
- **Reuse Blizzard's component.** Blizzard's windows get this behavior from the
  `GamepadTabIndicatorsTemplate` frame template (mixin `GamepadTabIndicatorsMixin`,
  `SetUpTabs(tabs)`). Blizzard's controller system calls the window's optional
  `FocusGamepad` / `UnfocusGamepad` methods when it gains or loses controller focus, and
  the window shows or hides its tab indicators there. Couchcraft should do the same, so
  the icons, the stop-at-the-ends behavior and the skipping of disabled tabs match
  exactly. Our own code is only an adapter where a window's tabs don't fit the component.
- **Hooking focus:**
  - `CommunitiesFrame` already has `FocusGamepad` / `UnfocusGamepad` methods. Run
    Couchcraft's code after them with `hooksecurefunc`. Never replace them.
  - `AuctionHouseFrame`, `CollectionsJournal` and `LFGParentFrame` have no focus methods.
    The task must choose the taint-safest way to learn when they gain or lose controller
    focus, and explain the choice. Assigning methods onto Blizzard frames is the
    last resort. This is the main risk in this spec (see "Combat & taint").
- **Tab fit:**
  - Auction House uses the standard `PanelTemplates` tab system, which the component
    expects.
  - Group Finder on Forever shows side tabs (`ListingTab`, `BrowsingTab`, `WhoListingTab`).
    These are plain frames that don't respond to a click call, and the standard bottom
    tabs are hidden. An adapter selects tabs through Blizzard's own `LFGParentFrameTab<N>_OnClick`
    functions. *(Corrected after planning, confirmed by the user.)*
  - Collections on Forever uses side tabs with a custom mouse-up click handler and keeps
    the selected tab on `CollectionsJournal.TabContainer`. Selecting a tab must go through
    Collections' own tab-selection function so it behaves like a click.
  - Communities uses toggle-button tabs that aren't part of `PanelTemplates`. The
    component can't read which tab is current, so an adapter must tell it before each
    switch, or a small Couchcraft switcher with the same behavior is used instead.
- **Loading:** each window is created when its Blizzard addon loads. Set up on that
  addon's `ADDON_LOADED`, and also at Couchcraft's own initialization if the addon is
  already loaded. Set up each window at most once.
- **Supported-windows list:** one Couchcraft module holds a table describing each
  supported window, so adding a window later is just a new entry plus any adapter.
- **Reference only:** Blizzard's exported UI code is in the standard install's
  `_forever_/BlizzardInterfaceCode/` folder (see CLAUDE.md). Agents may read it to confirm
  names and behavior, but must never copy it into this repo.

## Data & SavedVariables
None.

## Events / APIs involved
- `ADDON_LOADED` for `Blizzard_AuctionHouseUI`, `Blizzard_Communities`,
  `Blizzard_Collections`, `Blizzard_GroupFinder_VanillaStyle`.
- `C_AddOns.IsAddOnLoaded` (or the Forever equivalent) to handle a Blizzard addon that
  loaded before Couchcraft.
- `GamepadTabIndicatorsTemplate` / `GamepadTabIndicatorsMixin` (Blizzard's gamepad shared
  utility), `hooksecurefunc`, `CreateFrame`.
- Window methods named above (`FocusGamepad`, `UnfocusGamepad`), Collections' tab-selection
  function, and `PanelTemplates_GetSelectedTab`.
- Every new global read goes in `.luacheckrc` deliberately. Tests stub what they need.

## Combat & taint considerations
- **Taint is the main risk.** Couchcraft runs as untrusted ("tainted") code. If its code
  ends up in the path of protected actions, the game blocks them with "interface action
  failed" or `ADDON_ACTION_BLOCKED`. The Auction House is the most sensitive window,
  since buying, bidding and posting must keep working. Every task touching focus hooks or
  the Auction House is `Sensitive: yes`.
- Prefer `hooksecurefunc` and Couchcraft-owned child frames. Never overwrite Blizzard
  functions or methods unless the task justifies it and the reviewers accept it.
- **Off during combat** *(corrected after planning, chosen by the user)*. Blizzard's tab
  component binds LB/RB with `SetOverrideBindingClick` when it shows or hides, and addon
  code can't make that call in combat. So the icons and bumper tab switching are turned off
  while the player is in combat:
  - they hide when combat starts (`PLAYER_REGEN_DISABLED`);
  - they come back after combat (`PLAYER_REGEN_ENABLED`) if the window still has
    controller focus;
  - nothing is set up or shown while in combat.
  Switching tabs itself is plain UI.
- **Global frame names (exception):** Blizzard's component looks up its LB/RB buttons by
  global frame name, so each Couchcraft icon frame gets a global name starting with
  `Couchcraft` (e.g. `CouchcraftTabIndicators_AuctionHouse`). This is the only allowed
  exception to the "no globals besides the addon namespace" rule (recorded in CLAUDE.md).

## Addon communication
None.

## Edge cases
- Window opened by mouse, then the controller takes focus, or the reverse: the icons
  follow controller focus, not how the window was opened.
- Switching between controller and mouse mode while a window is open.
- Two windows open at once (e.g. Communities and Collections): only the focused one
  responds to the bumpers.
- Auction House always reopens on Buy: switching starts from whichever tab is showing.
- Communities tabs change visibility as you switch community or guild: only currently
  visible tabs are used.
- A tab that becomes hidden while selected: no error; the next press goes to the
  next visible tab.
- Blizzard addon loaded before Couchcraft, or not loaded until first opened: both work.
- A Blizzard name used here doesn't exist on Forever, e.g. after a game patch: skip that
  window quietly, with no Lua error and no effect on the other windows.

## Out of scope
- Achievements / Legacy Challenges (already work).
- Other windows (Encounter Journal, Spellbook, Talents, Guild, etc.). They can be added
  later through the supported-windows list.
- Wrap-around at the ends, a setting to turn this off, and custom bindings.
- Controller addons such as ConsolePort.
- Changing what the bumpers do outside these windows.

## Acceptance criteria
- [ ] AC1: Auction House: with controller focus, RB/LB move through Buy → Sell → Auctions
  and back. Icons show, and the bumpers stop at the ends. *(manual)*
- [ ] AC2: Communities: RB/LB move through only the visible tabs, both in a guild and in a
  non-guild community, and stop at the ends. *(manual)*
- [ ] AC3: Collections: RB/LB move through the visible side tabs, and each switch shows
  the same content as clicking the tab. *(manual)*
- [ ] AC4: Group Finder: RB/LB move through its visible tabs. *(manual)*
- [ ] AC5: The icons and bumper switching appear only while the window has controller
  focus. Closing or unfocusing the window restores the normal bumper bindings, and
  mouse/keyboard play is unchanged. *(manual)*
- [ ] AC6: No taint: after using the bumpers in the Auction House, buying an item and
  posting an auction both work, with no "interface action failed", no
  `ADDON_ACTION_BLOCKED` and no Lua errors (`/console scriptErrors 1`). The other windows'
  normal actions also still work, e.g. summoning a mount from Collections and sending a
  Communities chat message. *(manual)*
- [ ] AC7: Setup happens once per window, whether the Blizzard addon loads before or after
  Couchcraft, and a repeated `ADDON_LOADED` doesn't set it up twice. *(unit)*
- [ ] AC8: The adapter logic for Communities and Collections picks the next or previous
  visible, enabled tab, skips hidden and disabled tabs, and stops at the ends. *(unit)*
- [ ] AC9: A missing Blizzard frame, method or template is skipped without errors and
  doesn't stop the other windows from being set up. *(unit)*
- [ ] AC10: No Blizzard UI source is copied into the repo, and Blizzard methods are hooked,
  not replaced, unless a task records and justifies an exception. *(review + static)*
- [ ] AC13: In combat, no icons show and the bumpers don't switch tabs in these windows, and
  nothing is blocked. After combat, with the window still focused, the icons return.
  *(manual + unit for the combat guard)*
- [ ] AC11: The release step bumps the TOC to 0.3.0 and adds a CHANGELOG entry. TOC and
  CHANGELOG agree. *(automated)*
- [ ] AC12: luacheck is clean and all busted tests pass. *(automated)*

## Open questions
None.
