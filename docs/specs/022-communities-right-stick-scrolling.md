# 022: Right-stick scrolling in the Communities window

Status: Approved
Client: WoW Forever, Interface 16001
Version bump: patch (0.8.2 → 0.8.3)

## Goal
With a controller, the **right stick scrolls the Communities window's lists and text areas**
(guild roster first of all), using Blizzard's own smart-navigation scrolling exactly as spec 021
does for the Auction House: Sofabound only tells Blizzard which area to scroll, and Blizzard scrolls
it and keeps the D-pad cursor in step.

## Background
Spec 021 (revision 2) built the engine: `StickScroll.lua` keeps a registry of windows
(`StickScrollWindows.lua`), picks a target list, and registers its ScrollBox with
`SmartNavigation:SetScrollFrameForFrame(window, scrollObject)` (SecureHelper-wrapped, out of combat
only). Blizzard's `OnUpdate` then scrolls it and calls `UpdateScrollSelection`, so the cursor moves
with the rows.

`Blizzard_Communities` never calls `SetScrollFrameForFrame` for `CommunitiesFrame` (only its avatar
picker dialog does), so today the right stick does nothing there.

Blizzard's stick scrolling (`Blizzard_GamepadSmartNavigation/SmartNavigation.lua`, the right-stick
block in its `OnUpdate`) handles **three kinds** of scroll object:
- **ScrollBox** (`WowScrollBoxList`): `GetDerivedScrollRange` / `SetScrollPercentage`. What the AH
  uses. Confirmed from addon code by spec 021.
- **ScrollFrame** (`IsObjectType("ScrollFrame")`): `GetVerticalScrollRange` / `SetVerticalScroll`.
  Blizzard registers ScrollFrames itself (mail, quest log, item text).
- **ScrollingMessageFrame** (`isScrollingMessageFrame`): `GetMaxScrollRange` / `ScrollByAmount`.
  Blizzard registers floating chat frames this way (`FloatingChatFrame.lua`).

Registering a ScrollFrame or a ScrollingMessageFrame **from addon code** is untested in game. It
goes through the same wrapper and handler as the AH call, so it is expected to behave the same; the
manual test plan checks it (AC9, AC10).

`CommunitiesFrame` swaps child frames per display mode (`COMMUNITIES_FRAME_DISPLAY_MODES` in
`CommunitiesFrame.lua`): CHAT, ROSTER, GUILD/COMMUNITY_APPLICANT_LIST, GUILD_BENEFITS, GUILD_INFO,
MINIMIZED and others. Visibility of a child frame is therefore enough to know which tab is showing.

## User stories
- As a controller player on the Roster tab, I tilt the right stick to scroll the guild member list
  instead of D-padding one row at a time. The D-pad keeps working afterwards.
- On the Chat tab, the right stick scrolls the chat messages (or the member list beside chat when my
  cursor is in it).
- On Guild Benefits and Guild Info, the right stick scrolls perks, rewards, news and the guild info
  text.
- As a player, I can turn right-stick scrolling off everywhere with one checkbox, or just for the
  Auction House or just for Communities.

## Behavior

### Scroll targets (generalising the engine)
Spec 021's engine only knows "lists" (a frame with `.ScrollBox` and `.ScrollBar`). It is generalised
to **scroll targets**. A target is described in a window entry by:
- a **container** frame (used for "is the cursor inside it" and for visibility),
- the **scroll object** passed to Blizzard (a ScrollBox, a ScrollFrame or a ScrollingMessageFrame),
- the **scroll bar** used for the hint (a MinimalScrollBar-style bar with `.Track.Thumb`).

For the AH nothing changes: each list is its own container, the scroll object is `list.ScrollBox`
and the bar is `list.ScrollBar`. AH behaviour, tests and spec 021's ACs must stay as they are.

"Can scroll" (for the hint only) reads, per kind and read only:
ScrollBox → `GetDerivedScrollRange() > 0.01`; ScrollFrame → `GetVerticalScrollRange() > 0.01`;
ScrollingMessageFrame → `GetMaxScrollRange() > 0`. These match Blizzard's own thresholds. Sofabound
never calls any scroll setter on any of them.

### Communities targets
All paths are from `CommunitiesFrame` (Blizzard_Communities, load-on-demand) and resolved at call
time; a missing path is skipped quietly.

| Target | Container | Scroll object | Scroll bar | Kind |
|---|---|---|---|---|
| Chat messages | `.Chat` | `.Chat.MessageFrame` | `.Chat.ScrollBar` | ScrollingMessageFrame |
| Member list (Roster, and beside Chat) | `.MemberList` | `.MemberList.ScrollBox` | `.MemberList.ScrollBar` | ScrollBox |
| Applicants (officers) | `.ApplicantList` | `.ApplicantList.ScrollBox` | `.ApplicantList.ScrollBar` | ScrollBox |
| Guild perks | `.GuildBenefitsFrame.Perks` | `….Perks.ScrollBox` | `….Perks.ScrollBar` | ScrollBox |
| Guild rewards | `.GuildBenefitsFrame.Rewards` | `….Rewards.ScrollBox` | `….Rewards.ScrollBar` | ScrollBox |
| Guild news | `.GuildDetailsFrame.News` | `….News.ScrollBox` | `….News.ScrollBar` | ScrollBox |
| Guild info text | `.GuildDetailsFrame.Info.DetailsFrame` | same frame | its `.ScrollBar` | ScrollFrame |
| Message of the day | `.GuildDetailsFrame.Info.MOTDScrollFrame` | same frame | its `.ScrollBar` | ScrollFrame |
| Guild/community list (left) | `.CommunitiesList` | `.CommunitiesList.ScrollBox` | `.CommunitiesList.ScrollBar` | ScrollBox |

(ScrollFrameTemplate creates `.ScrollBar` in `ScrollFrame_OnLoad`,
`Blizzard_SharedXML/SecureUIPanelTemplates.lua`.)

### Which target
Same rule as spec 021:
1. **The cursor's target:** `SmartNavigation:GetCurrentButton()` (read only), walk up its parents
   (depth cap). If one of them is a known target's container (or its scroll object) and that target
   is visible, it's the target.
2. **Otherwise, the tab's main target:** the first visible one in this order — chat messages,
   member list, applicants, guild perks, guild news, guild info text. This gives: Chat tab and
   minimized mode → messages; Roster → members; applicant view → applicants; Guild Benefits →
   perks; Guild Info → news.
3. **Known but never main:** guild rewards, message of the day, the guild/community list on the left.
4. Re-picked on the light poll (about 0.15 s) while the window is visible, as in spec 021.

Not covered: Guild Finder / Community Finder cards (paged with arrow buttons, not scrolled), the
invitation and ticket views, Guild Preferred Play Settings (nothing to scroll), and separate popups
(guild member detail, news filters, guild log, text edit, settings dialogs). Popups that are
Blizzard gamepad dialogs become Blizzard's active frame, so Blizzard doesn't scroll Communities
while they're up.

### Showing and closing
`CommunitiesFrame` has no open/close game events. The engine notices it through window visibility
(`IsVisible`), checked on the poll and on the TabSwitch focus callback for `"Communities"` (its entry
in `TabSwitchWindows.lua`). The engine must notice the window becoming visible without an open
event, within one poll or on the focus callback, and treat it becoming hidden like the AH's close
event (clear with nil out of combat, forget the last-sent value, reset the Blizzard guard for the
next visit). No hooks on Communities frames or functions are added by this spec.

Load-on-demand: set up when `Blizzard_Communities` loads, or at init if it already has, like the AH.

### Registration, re-send, Blizzard guard, combat
Unchanged from spec 021, per window: only out of combat; only when the desired target changes or
under the re-send rule; nil when the desired target becomes nil (setting off, mouse mode, no target
visible, window hidden); the Blizzard guard per visit; combat freezes the registration and pending
changes apply on `PLAYER_REGEN_ENABLED`. Communities has no Sofabound modal, so its `IsBlocked` is
always false.

The scroll object passed is always a field read at call time from the `CommunitiesFrame` global.

### Right-stick hint
Spec 021's hint, unchanged, centred on the registered target's scroll bar thumb
(`<bar>.Track.Thumb`). It shows when a target is registered, the guard isn't "blizzard", the window
has controller focus (`TabSwitch.IsControllerFocused("Communities")`), the target can scroll (per
kind, above), an atlas was found and the thumb is visible. The MOTD's thumb is often hidden (its
template hides the track when the thumb doesn't fit); then there is simply no hint.

### Settings page (QoL)
The single AH checkbox becomes a group, following the bumper tab-switching pattern:
- **Master:** "Right-stick scrolling", default on. Tooltip: "While using a controller, the right
  stick scrolls the list under the cursor (or the main list) in supported windows."
- **Children** (greyed out while the master is off, `SetParentInitializer`): "Auction House" and
  "Communities", default on. No tooltips needed beyond the master's.
- The group sits where the AH checkbox is today (after "Auction House quantity picker").
- A window scrolls only when the master **and** its child are on. Changes take effect at once out
  of combat, or after combat.

## Data & SavedVariables
Account-wide in `SofaboundDB`, defaults merged on `ADDON_LOADED`:
```lua
stickScroll = { enabled = true, windows = { AuctionHouse = true, Communities = true } }
```
- **Upgrade:** if `ahStickScroll` exists and `ahStickScroll.enabled == false`, set
  `stickScroll.windows.AuctionHouse = false` once (only when `stickScroll` didn't exist before).
  Then remove `ahStickScroll`. Anything else (missing, true, junk) leaves the default `true`.
- Settings variables: master `SOFABOUND_STICKSCROLL_ENABLED`, children
  `SOFABOUND_STICKSCROLL_WINDOW_AuctionHouse` / `SOFABOUND_STICKSCROLL_WINDOW_Communities`
  (mirroring the tab-switching names). `SOFABOUND_AHSTICKSCROLL_ENABLED` is retired.
- The tables are read at call time and never replaced (the Settings page holds references).
- `schemaVersion` unchanged unless the planner finds the migration needs it.

## Events / APIs involved
- `SmartNavigation:SetScrollFrameForFrame(CommunitiesFrame, scrollObjectOrNil)` — same wrapped
  setter as spec 021, now also with a ScrollFrame or ScrollingMessageFrame (untested from addon
  code; manual check).
- Read only: `GetCurrentButton()`, `GetActiveFrame()`, `rightStickScrolling` (as spec 021).
- Read only on scroll objects: `GetDerivedScrollRange`, `GetVerticalScrollRange`,
  `GetMaxScrollRange`, `IsObjectType`, the `isScrollingMessageFrame` field.
- `ADDON_LOADED` (`Blizzard_Communities`), the TabSwitch focus callback, `GAME_PAD_ACTIVE_CHANGED`,
  `INPUT_DEVICE_INTERFACE_TRANSITION`, `PLAYER_REGEN_DISABLED/ENABLED`.

## Combat & taint considerations
Everything in spec 021's section applies unchanged, including the combat gate
(`InCombatLockdown()` or the Combat addon restriction) and the "never" list. In addition:
- No hooks on `CommunitiesFrame` or its children, no `SetDisplayMode` calls, no Club / guild APIs,
  no writes to any Communities frame. TabSwitch's existing Communities hooks (spec 004) are untouched.
- Sofabound never scrolls a ScrollFrame or ScrollingMessageFrame itself (`SetVerticalScroll`,
  `ScrollByAmount`, `ScrollUp/Down`, `SetScrollOffset` are banned in StickScroll files, as
  `SetScrollPercentage` already is).
- `StickScroll.lua` remains the only file naming `SmartNavigation`; the static whitelist is
  unchanged.
- Taint signal in game: no "Interface action failed", no `ADDON_ACTION_BLOCKED`, no Lua error.

## Addon communication
None.

## Edge cases
- Player not in a guild or community: the window opens on a finder view; no known target is
  visible except possibly the left list → cursor-only target or nil, no errors.
- Minimized Communities window: only chat is shown → chat messages are the main target.
- Switching tabs (bumpers or D-pad): the main target changes on the next poll; the old one is
  replaced by the new call.
- Chat with no scrollback (range 0): registered, no hint; Blizzard does nothing.
- Chat edit box focused: unchanged Blizzard behaviour; Sofabound doesn't look at it.
- Communities and the AH both open: each window has its own registration; Blizzard only scrolls
  its active frame.
- Window closed in combat: pending clear sent after combat, unless it reopened.
- Missing frame, path, method or `SmartNavigation` after a patch: that piece skips quietly; the AH
  and specs 004/006/020 are unaffected.
- Upgrade from 0.8.2 with AH scrolling turned off: stays off (as the AH child), Communities on.

## Out of scope
- Guild/Community Finder cards, invitation/ticket views, popups and dialogs listed above.
- Any window other than the AH and Communities.
- Sofabound's own stick input, scrolling or camera handling.
- A scroll-speed setting, horizontal scrolling.
- Blizzard's `GamepadScrollBarHint`.

## Acceptance criteria
- [ ] AC1: With Communities open in controller mode, out of combat, Sofabound calls
  `SetScrollFrameForFrame(CommunitiesFrame, <scroll object>)` for the picked target, only when the
  desired target changes or under the re-send rule. *(unit + manual: the roster scrolls smoothly
  with the right stick)*
- [ ] AC2: Target picking: the visible known target whose container holds `GetCurrentButton()`,
  else the first visible main target in spec order. Covered per tab: Chat → messages, Roster →
  members, applicant view → applicants, Benefits → perks, Info → news; cursor in rewards, MOTD,
  the left list or the member list beside chat → that target. *(unit + manual)*
- [ ] AC3: The engine supports the three scroll kinds: it passes the right object (ScrollBox field,
  the ScrollFrame, the ScrollingMessageFrame) and reads "can scroll" with the matching read-only
  method. AH targets are unchanged and all spec 021 tests still pass. *(unit)*
- [ ] AC4: Communities becoming visible is detected without an open event (poll or focus callback);
  becoming hidden clears with nil out of combat, forgets the last-sent value and resets the guard.
  *(unit)*
- [ ] AC5: Nil is sent when the master or the Communities child is turned off, mouse mode starts,
  or no target is visible; the target is restored when conditions hold again. *(unit)*
- [ ] AC6: Combat: no smart-navigation call; pending changes apply on `PLAYER_REGEN_ENABLED`.
  Re-send and Blizzard guard work for Communities as for the AH. *(unit)*
- [ ] AC7: The hint shows on the registered target's thumb under spec 021's conditions with
  Communities' focus key, and hides otherwise (incl. a hidden MOTD thumb). *(unit + manual)*
- [ ] AC8: Settings: master "Right-stick scrolling" with "Auction House" and "Communities"
  children, all default on, children greyed while the master is off; a window scrolls only when
  both are on; changes apply at once out of combat. *(unit + manual)*
- [ ] AC9: In game, each target scrolls with the stick: member list (Roster and beside Chat), chat
  messages, perks, rewards, news, guild info text, MOTD (if long enough), the left list, and
  applicants if available. ScrollFrame and ScrollingMessageFrame registration works from addon
  code. *(manual)*
- [ ] AC10: After stick scrolling the roster, the D-pad moves onto member rows normally and the
  cursor stays in step; opening a member's detail popup, the Y "more actions" menu, switching tabs
  with the bumpers, typing in chat and closing with Escape all work with no "Interface action
  failed", `ADDON_ACTION_BLOCKED` or Lua error. *(manual)*
- [ ] AC11: Upgrade: `ahStickScroll.enabled == false` becomes `stickScroll.windows.AuctionHouse =
  false`; `ahStickScroll` is removed; other values give the default. *(unit)*
- [ ] AC12: Static: no hooks, Club/guild APIs or scroll setters (`SetScrollPercentage`,
  `SetVerticalScroll`, `ScrollByAmount`, `ScrollUp`, `ScrollDown`, `SetScrollOffset`) in StickScroll
  files; `SmartNavigation` still only in `StickScroll.lua` with spec 021's allowed uses. *(static)*
- [ ] AC13: Missing Communities frames, paths or methods skip quietly; the AH, specs 004/006/020 and
  mouse/keyboard play are unchanged. *(unit + manual)*
- [ ] AC14: Version 0.8.3 in the TOC, CHANGELOG entry added; luacheck clean; busted passes with
  0 pending (with the Blizzard export). *(automated)*

## Decisions
- 2026-11-29 (user): all scrollable Communities areas are in scope (roster, chat, benefits, info,
  left list, applicants); fallback to each tab's main area; one master checkbox with a child per
  window; patch bump.
- 2026-11-29 (spec writer): the settings layout mirrors bumper tab switching
  (`stickScroll.windows[key]`), with a one-time migration of `ahStickScroll`. Combat, guard and
  re-send rules carried over from spec 021 unchanged.
- 2026-11-29 (user, task planning): the migration runs from a new Core hook `ns.OnBeforeMerge(fn)`
  (before defaults merge, so "`stickScroll` didn't exist before" is visible); CLAUDE.md's module
  hook list mentions it. A scroll area whose declared kind doesn't match how Blizzard would treat
  the object is skipped quietly. The Communities window is detected by polling its visibility every
  0.15 s, in controller mode only and only once `Blizzard_Communities` has loaded, plus a check on
  controller focus change.

## Open questions
- ScrollFrame and ScrollingMessageFrame registration from addon code is untested (AC9). If either
  fails or taints, that kind is dropped from the Communities entry and the spec is revised.
- Whether Blizzard creates Communities' panel info before or after the frame shows; the re-send
  rule covers both.
- Whether the guild news ScrollBox's buttons are D-pad navigable (affects only the cursor rule; the
  main-target fallback covers it).
