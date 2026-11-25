# 004: Controller bumper tab switching for more windows

Status: Approved
Client: WoW Forever, Interface 16001
Version bump: minor (0.2.0 → 0.3.0)

## Goal
With WoW's built-in controller support, LB/RB switch tabs in the Character and Professions
windows but do nothing in several other tabbed windows. Make the bumpers switch tabs in
those windows too, so the controller behaves the same everywhere.

## User stories
- As a controller player, when the Auction House or Communities
  window has controller focus, RB moves to the next tab and LB to the previous one,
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
| ~~Collections~~ | `CollectionsJournal` | — | **Dropped during T4 (user decision):** Forever's Collections tabs are Frames that only select on mouse-up, so no secure click can target them. Revisit later. |
| ~~Group Finder~~ | `LFGParentFrame` | — | **Dropped during T4 (user decision):** its hidden bottom tab Buttons call `LFGParentFrame_SetActiveTab`, which is a file-local in Blizzard's code, so clicking them errors; the side tabs are Frames. No secure click target. Revisit after Blizzard patches. |

Achievements (Legacy Challenges on Forever) already support the bumpers. The user
confirmed this, so they're out of scope.

### What the player sees and does
1. Open one of the windows in scope while using the controller, so the window has
   controller focus.
2. LB and RB icons appear next to the first and last visible tabs, styled to look like the
   Character window's as closely as possible without using Blizzard's component (see
   "How it should be built").
3. RB selects the next visible, enabled tab. LB selects the previous one. Selecting a tab
   does exactly what clicking it does.
4. At the last tab, RB does nothing and its icon greys out. LB at the first tab works the
   same way. There's no wrap-around, matching Blizzard's windows.
5. Hidden tabs are skipped, for example guild tabs when you're not in a guild.
   Disabled tabs are skipped too.
6. When the window loses controller focus or closes, the icons hide and LB/RB go back to
   their normal controller bindings.
7. With mouse and keyboard, nothing changes: no icons and no new behavior.

### How it should be built (from reading Blizzard's exported UI code)
- **Couchcraft's own bindings and icons. Don't reuse Blizzard's component.**
  *(Changed during T2 review, chosen by the user.)*
  - Blizzard's windows get this behavior from `GamepadTabIndicatorsTemplate`
    (`GamepadTabIndicatorsMixin`). Its `OnLoad`, `OnShow` and `OnHide` write into Blizzard's
    shared controller-binding state (`GamepadMode.CreateBindingGroup`'s id counter, and the
    binding manager's `bindingSets` / `bindingSetStack`). From addon code that taints the
    shared state for the rest of the session, which can get Blizzard's own controller
    bindings blocked in combat and blamed on Couchcraft.
  - So Couchcraft must **not** create that template or call `GamepadMode` binding-group
    functions. Instead:
    - Couchcraft creates its own icon frame and two buttons under the window. The buttons
      are Couchcraft-prefixed named globals, per the CLAUDE.md exception.
    - It binds the bumpers with `SetOverrideBindingClick(<Couchcraft-owned frame>, true,
      "PADLSHOULDER"/"PADRSHOULDER", "<button name>")` while the window has controller
      focus, and clears them with `ClearOverrideBindings(<that frame>)` on unfocus, on close
      and before combat.
    - It only ever sets or clears these bindings out of combat.
  - **Secure clicks** *(changed during T4, chosen by the user)*. Selecting a tab from
    Couchcraft's own (insecure) code taints the window's selection state, for example
    `LFGParentFrame.selectedTab`. Blizzard's own open/close code reads that state, so after
    one bumper switch, opening or closing the window in combat can fail with "Interface
    action failed because of an AddOn". To prevent this:
    - Couchcraft's LB/RB buttons are `SecureActionButtonTemplate` buttons with
      `type = "click"`.
    - Out of combat, Couchcraft points each button's `clickbutton` attribute at the Blizzard
      button that selects the previous or next tab.
    - A bumper press then makes Blizzard's secure code click that tab from the hardware
      event, so the tab's own `OnClick` runs untainted.
    - Couchcraft's code only computes targets and updates attributes and icons, out of
      combat, never calling Blizzard tab code itself.
    - For each window the entry names the clickable target button per tab, e.g. the AH tab
      itself, or a Communities tab CheckButton. A window
      whose tabs can't be clicked securely must be called out in its task.
  - Behavior still matches Blizzard's windows: stop at the ends, skip hidden or disabled
    tabs, grey the icon at an end. It's implemented by Couchcraft's `TabCycler` for every
    window.
  - The icons should look as close to Blizzard's as is practical, using the same bumper icon
    art if it's available to addons. Exact look is checked in game.
  - Blizzard's controller system still tells us about focus: it calls the window's optional
    `FocusGamepad` / `UnfocusGamepad` methods, and fires `"Gamepad.RefreshFrameFocus"`.
    Couchcraft listens for these without writing to Blizzard's state.
- **Hooking focus:**
  - `CommunitiesFrame` already has `FocusGamepad` / `UnfocusGamepad` methods. Run
    Couchcraft's code after them with `hooksecurefunc`. Never replace them.
  - `AuctionHouseFrame` has no focus methods.
    The task must choose the taint-safest way to learn when they gain or lose controller
    focus, and explain the choice. Assigning methods onto Blizzard frames is the
    last resort. This is the main risk in this spec (see "Combat & taint").
- **Tab fit:**
  - Auction House uses the standard `PanelTemplates` tab system (`PanelTemplates_GetSelectedTab`
    reads the current tab).
  - Group Finder on Forever shows side tabs (`ListingTab`, `BrowsingTab`, `WhoListingTab`).
    These are plain frames that don't respond to a click call, and the standard bottom
    tabs are hidden. The side tabs decide visibility, selection and icon placement. The
    hidden bottom `LFGParentFrameTab<N>` Buttons call `LFGParentFrame_SetActiveTab`, which
    is a file-local in Blizzard's code, so clicking them errors. With no secure click
    target, the Group Finder was **dropped** from this spec (user decision during T4).
  - Collections on Forever uses side tabs that are Frames with a custom mouse-up handler.
    No secure click can select them, so Collections was **dropped** from this spec (user
    decision during T4).
  - Communities uses toggle-button tabs that aren't part of `PanelTemplates`, so its entry
    reads the current tab from the tabs' checked state.
  - Every window uses Couchcraft's `TabCycler`. Each entry supplies "which tab is selected"
    and "select this tab" for its window.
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
- `ADDON_LOADED` for `Blizzard_AuctionHouseUI`, `Blizzard_Communities`.
- `C_AddOns.IsAddOnLoaded` (or the Forever equivalent) to handle a Blizzard addon that
  loaded before Couchcraft.
- `SetOverrideBindingClick`, `ClearOverrideBindings` (out of combat only), `hooksecurefunc`,
  `CreateFrame`, `EventRegistry` (`"Gamepad.RefreshFrameFocus"`, read-only use). **Not**
  `GamepadTabIndicatorsTemplate` or `GamepadMode` binding groups (see "How it should be
  built").
- Window methods named above (`FocusGamepad`, `UnfocusGamepad`) (Collections dropped)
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
- **No writes to Blizzard's shared controller state.** Don't touch `GamepadMode`
  binding groups, the binding manager, or Blizzard's tab component. They're shared across
  Blizzard's whole controller UI, and taint there spreads beyond our windows (see "How it
  should be built").
- **Off during combat** *(corrected after planning, chosen by the user)*. Binding the
  bumpers uses `SetOverrideBindingClick` / `ClearOverrideBindings`, which addon code can't
  call in combat. So the icons and bumper tab switching are turned off while the player is
  in combat:
  - they hide when combat starts (`PLAYER_REGEN_DISABLED`);
  - they come back after combat (`PLAYER_REGEN_ENABLED`) if the window still has
    controller focus;
  - nothing is set up or shown while in combat.
  Switching tabs itself is plain UI.
- **Global frame names (exception):** `SetOverrideBindingClick` targets a button by its
  global name, so Couchcraft's LB/RB buttons get global names starting with `Couchcraft`
  (e.g. `CouchcraftTabIndicators_AuctionHouseLeft`). This is the only allowed
  exception to the "no globals besides the addon namespace" rule (recorded in CLAUDE.md).

## Addon communication
None.

## Edge cases
- Window opened by mouse, then the controller takes focus, or the reverse: the icons
  follow controller focus, not how the window was opened.
- Switching between controller and mouse mode while a window is open.
- Two windows open at once (e.g. Communities and the Auction House): only the focused one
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
- [ ] ~~AC3~~ (dropped with Collections): Collections: RB/LB move through the visible side tabs, and each switch shows
  the same content as clicking the tab. *(manual)*
- [ ] ~~AC4~~ (dropped with the Group Finder): Group Finder: RB/LB move through its visible tabs. *(manual)*
- [ ] AC5: The icons and bumper switching appear only while the window has controller
  focus. Closing or unfocusing the window restores the normal bumper bindings, and
  mouse/keyboard play is unchanged. *(manual)*
- [ ] AC6: No taint: after using the bumpers in the Auction House, buying an item and
  posting an auction both work, with no "interface action failed", no
  `ADDON_ACTION_BLOCKED` and no Lua errors (`/console scriptErrors 1`). The other windows'
  normal actions also still work, e.g. sending a
  Communities chat message. *(manual)*
- [ ] AC7: Setup happens once per window, whether the Blizzard addon loads before or after
  Couchcraft, and a repeated `ADDON_LOADED` doesn't set it up twice. *(unit)*
- [ ] AC8: The adapter logic for Communities picks the next or previous
  visible, enabled tab, skips hidden and disabled tabs, and stops at the ends. *(unit)*
- [ ] AC9: A missing Blizzard frame, method or template is skipped without errors and
  doesn't stop the other windows from being set up. *(unit)*
- [ ] AC10: No Blizzard UI source is copied into the repo, and Blizzard methods are hooked,
  not replaced, unless a task records and justifies an exception. *(review + static)*
- [ ] AC15: Tab switching never calls a Blizzard tab function from Couchcraft code; it
  happens only through the secure `clickbutton` click. After bumper use in each window,
  opening and closing that window in combat (key binding, minimap/micro button) still
  works, and the taint log shows nothing attributed to Couchcraft. *(unit/static + manual)*
- [ ] AC14: Couchcraft never creates `GamepadTabIndicatorsTemplate` and never calls
  `GamepadMode` binding-group functions. After using the bumpers in a supported window,
  Blizzard's own controller bindings (for example the Character window's bumpers and the
  unit right-click menu) still work in and after combat, and `/console taintLog 1` shows no
  taint attributed to Couchcraft. *(unit/static + manual)*
- [ ] AC13: In combat, no icons show and the bumpers don't switch tabs in these windows, and
  nothing is blocked. After combat, with the window still focused, the icons return.
  *(manual + unit for the combat guard)*
- [ ] AC11: The release step bumps the TOC to 0.3.0 and adds a CHANGELOG entry. TOC and
  CHANGELOG agree. *(automated)*
- [ ] AC12: luacheck is clean and all busted tests pass. *(automated)*

## Open questions
None.
