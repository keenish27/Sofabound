# 002: Remove the welcome message

Status: Approved
Client: WoW Forever, Interface 16001

## Goal
Remove the temporary "Welcome to Couchcraft!" login message from spec 001. It existed only
to prove the pipeline worked, so the addon is a clean base for real features.

## User stories
- As a player, when I log in, Couchcraft shows nothing on screen or in chat.

## Behavior
1. The player logs in, reloads, or zones.
2. Couchcraft shows no message on screen and prints nothing to chat.
3. Everything from the base addon keeps working: SavedVariables load, and
   `/couchcraft help` lists commands.

## Data & SavedVariables
None. Spec 001 never saved anything, so there is nothing to clean up.

## Events / APIs involved
- Delete `Couchcraft/Welcome.lua` and remove it from `Couchcraft/Couchcraft.toc`.
- After the removal, nothing in the addon registers `PLAYER_ENTERING_WORLD`.
- Delete `tests/welcome_spec.lua`.
- **Keep** the general test fakes added for spec 001 (`tests/wow_stubs.lua` text,
  animation and timer support, and `tests/stubs_spec.lua`) for future UI features.

## Combat & taint considerations
None. This only removes code.

## Addon communication
None.

## Edge cases
- Players upgrading from the version with the message: there is no saved data and no
  leftover frame, so nothing needs migrating.
- A remaining reference to `ns.Welcome` anywhere would be a bug. There must be none.

## Out of scope
- Any replacement login message or "loaded" chat line.
- Removing or changing the test fakes.
- Editing spec 001's documents. They stay as the historical record. Spec 001's `Status`
  becomes `Removed (see 002)`.

## Acceptance criteria
- [ ] AC1: `Couchcraft/Welcome.lua` and `tests/welcome_spec.lua` no longer exist, and the TOC
  lists only `Util.lua` and `Core.lua`. *(static check; existing TOC unit test)*
- [ ] AC2: Nothing in `Couchcraft/` references `Welcome`, `ns.Welcome`, or
  `PLAYER_ENTERING_WORLD`. *(static check: grep)*
- [ ] AC3: After `ADDON_LOADED` and `PLAYER_ENTERING_WORLD(true, false)`, no frame shows
  welcome text and nothing is printed to chat. *(unit test)*
- [ ] AC4: In game, logging in shows no welcome text and no chat message from Couchcraft,
  and there are no Lua errors with `/console scriptErrors 1`. *(manual)*
- [ ] AC5: `/couchcraft help` still lists commands in game. *(manual; unit test already
  exists)*
- [ ] AC6: `tests/wow_stubs.lua` and `tests/stubs_spec.lua` keep their text, animation and
  timer support and still pass. *(automated)*
- [ ] AC7: luacheck is clean and all busted tests pass. *(automated)*
- [ ] AC8: Spec 001's `Status` reads `Removed (see 002)`. *(static check)*

## Open questions
None.
