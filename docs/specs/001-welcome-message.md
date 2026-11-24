# 001: Welcome message on login

Status: Removed (see 002)
Client: WoW Forever, Interface 16001

## Goal
Show a "Welcome to Couchcraft!" message on screen at login, proving the addon loads and
the spec → build → test pipeline works end to end.

## User stories
- As a player, when I log in to a character, I see "Welcome to Couchcraft!" so I know the
  addon is installed and running.

## Behavior
1. The player logs in to a character (from character select or a fresh client start).
2. When the loading screen finishes, the text **Welcome to Couchcraft!** appears in large
   text near the top-center of the screen (roughly where zone-change text appears).
3. The text stays fully visible for about **5 seconds**, then fades out over about
   **1 second** and is hidden.
4. The player doesn't need to click anything. The text doesn't block clicks on the game
   world or UI underneath it.

It is not shown again until the next login.

## Data & SavedVariables
None. This feature adds nothing to `CouchcraftDB` or `CouchcraftCharDB`.

## Events / APIs involved
- `PLAYER_ENTERING_WORLD(isInitialLogin, isReloadingUi)`: show only when
  `isInitialLogin` is true. Register through `ns.RegisterEvent` (see `Core.lua`).
- A plain (non-secure) frame parented to `UIParent` with a font string using a large
  standard font object. Fading via an animation group or `C_Timer`; implementer's choice.
- Not using Blizzard frames (`RaidWarningFrame`, `StaticPopup`, `UIErrorsFrame`), to avoid
  taint and dependence on their behavior on Forever.
- Uncertain on Forever: which large font objects exist (e.g. `GameFontNormalHuge`). The
  coder should pick one, add it to `.luacheckrc`, and flag it for the in-game check.

## Combat & taint considerations
Non-secure frame and no protected calls, so it works the same in and out of combat
(e.g. logging in while in combat). It must not modify any Blizzard frame.

## Addon communication
None.

## Edge cases
- `/reload`: `isInitialLogin` is false, so no message.
- Zoning or instance loading screens: `PLAYER_ENTERING_WORLD` fires with
  `isInitialLogin` false, so no message.
- If `PLAYER_ENTERING_WORLD` fires more than once after login, show at most once per session.
- UI hidden with Alt+Z: the message hides with the UI because it's parented to `UIParent`.
  That's acceptable.
- Different UI scales and resolutions: anchored relative to `UIParent`, so it stays top-center.

## Out of scope
- Turning the message off, or any setting.
- Custom text, color, position, or sound.
- Translations other than English.
- Showing it on `/reload` (so the in-game test needs a logout and login).

## Acceptance criteria
- [ ] AC1: On initial login, "Welcome to Couchcraft!" appears in large text near the
  top-center of the screen. *(unit: frame shown with exact text on
  `PLAYER_ENTERING_WORLD(true, false)`; manual: visible after logging in)*
- [ ] AC2: The message stays about 5 s, fades over about 1 s, then is hidden. *(unit: hidden
  after timers and animation complete, using stubbed timers; manual: watch it fade)*
- [ ] AC3: No message after `/reload`. *(unit: `PLAYER_ENTERING_WORLD(false, true)` doesn't
  show it; manual: `/reload`)*
- [ ] AC4: No message when zoning through a loading screen. *(unit:
  `PLAYER_ENTERING_WORLD(false, false)` doesn't show it; manual: take a portal, boat, or
  instance)*
- [ ] AC5: Shown at most once per session even if `PLAYER_ENTERING_WORLD(true, …)` fires
  twice. *(unit)*
- [ ] AC6: The message doesn't intercept mouse clicks. *(unit: frame has mouse disabled;
  manual: click a target through the text while it's showing)*
- [ ] AC7: No Lua errors at login, with `/console scriptErrors 1` enabled. *(manual)*
- [ ] AC8: No new SavedVariables keys. *(unit: `CouchcraftDB` and `CouchcraftCharDB` are
  unchanged by this feature)*
- [ ] AC9: `luacheck` is clean and all `busted` tests pass. *(automated)*

## Open questions
None.
