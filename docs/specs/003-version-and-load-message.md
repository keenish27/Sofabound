# 003: Version number and load message

Status: Approved
Client: WoW Forever, Interface 16001
Version bump: minor (0.1.0 → 0.2.0)

## Goal
Give Couchcraft a version number that goes up with every update, and show it in chat at
login so the player can see which version is running.

## User stories
- As a player, when I log in, I see "Couchcraft v0.2.0 loaded." in chat, so I know the
  addon is running and which version.
- As a player, I can type `/couchcraft version` at any time to see the same line, for
  example after a `/reload`.
- As the developer, every built spec bumps the version and adds a changelog entry without
  my having to remember.

## Behavior

### In game
1. The player logs in (a real login, not `/reload` or zoning).
2. When the loading screen ends, one line appears in the default chat frame:
   **Couchcraft v0.2.0 loaded.** The word "Couchcraft" uses the addon's existing colour
   (`|cff33ccff`). There's no extra `Couchcraft:` prefix, so the name isn't printed twice.
3. `/couchcraft version` prints the same line at any time, and `/couchcraft help` lists
   the command with the help text "Show the addon version".
4. Nothing is printed on `/reload` or when zoning.

### Version source
- The single source of truth is `## Version:` in `Couchcraft/Couchcraft.toc`.
- The addon reads it at runtime with `C_AddOns.GetAddOnMetadata(addonName, "Version")`.
  The version is never hard-coded in Lua.
- If the API is missing or returns nil, the message shows `vunknown` instead of erroring.
  `C_AddOns.GetAddOnMetadata` is standard on the modern client but **unverified on
  Forever**; the in-game check confirms it.

### Versioning and changelog process
- Versions are semantic: `MAJOR.MINOR.PATCH`. We stay below 1.0.0 until a first public
  release. The user decides when that happens.
- Each spec states its bump in a `Version bump:` line under its title:
  - `minor` for new or changed player-facing features
  - `patch` for bug fixes
  - `none` for changes that don't touch the shipped addon (docs, tests, agents, tooling)
- `/spec` asks for or proposes the bump, and writes the line.
- After every task is done and before the tester runs, `/build-ticket` bumps the version
  (if the bump isn't `none`):
  1. Update `## Version:` in the TOC.
  2. Add an entry at the top of `CHANGELOG.md`.
  3. Commit both as `[NNN] Release vX.Y.Z`.
- The tester checks the TOC version matches the newest `CHANGELOG.md` entry.
- New file `CHANGELOG.md` at the repo root, newest first:

  ```markdown
  # Changelog

  ## 0.2.0 — 2026-11-24
  - Show "Couchcraft vX.Y.Z loaded." in chat at login.
  - Add `/couchcraft version`.

  ## 0.1.0 — 2026-11-24
  - Initial addon skeleton: event handling, saved settings, `/couchcraft help`.
  ```

  Each entry has one to three player-facing bullets written from the spec, not from
  commit messages. The 0.1.0 entry is backfilled as part of this spec.
- This spec itself ships as **0.2.0**.

## Data & SavedVariables
None. The version comes from the TOC, not saved data.

## Events / APIs involved
- `PLAYER_ENTERING_WORLD(isInitialLogin, isReloadingUi)`: print only when
  `isInitialLogin` is true. Spec 001 confirmed this event and argument work on Forever.
- `C_AddOns.GetAddOnMetadata`: add `C_AddOns` to `.luacheckrc` read_globals, and add a
  stub to `tests/wow_stubs.lua` that reads the field from the real TOC file, so tests
  catch a mismatch.
- `ns.RegisterSlashCommand("version", …)` from `Core.lua`.

## Combat & taint considerations
Chat output only. No frames and no protected calls. Works the same in combat.

## Addon communication
None.

## Edge cases
- `/reload` and zoning: no message (only `isInitialLogin`).
- `PLAYER_ENTERING_WORLD(true, …)` firing twice: print at most once per session.
- The version API is missing or returns nil: print `vunknown`, no Lua error.
- Spec 002 said "shows nothing at login". This spec deliberately changes that, and
  spec 002's documents stay as they are.

## Out of scope
- Checking for newer versions or telling other players' addons your version.
- A setting to turn the message off.
- Packaging and uploading to CurseForge or Wago.
- Retroactively versioning specs 001 and 002, beyond the backfilled 0.1.0 entry.

## Acceptance criteria
- [ ] AC1: The TOC says `## Version: 0.2.0`. *(static check)*
- [ ] AC2: On `PLAYER_ENTERING_WORLD(true, false)`, exactly one chat line is printed,
  equal to `|cff33ccffCouchcraft|r v0.2.0 loaded.`, with the version read from the TOC
  via the stub. *(unit)*
- [ ] AC3: No line is printed on `PLAYER_ENTERING_WORLD(false, true)` or
  `(false, false)`, and only one is printed if `(true, …)` fires twice. *(unit)*
- [ ] AC4: `/couchcraft version` prints the same line, and `/couchcraft help` lists
  `version`. *(unit)*
- [ ] AC5: If `C_AddOns` or `GetAddOnMetadata` is missing or returns nil, the line shows
  `vunknown` and nothing errors. *(unit)*
- [ ] AC6: No Lua file under `Couchcraft/` contains the version string `0.2.0`.
  *(static check: grep)*
- [ ] AC7: `CHANGELOG.md` exists with 0.2.0 and 0.1.0 entries, newest first, and a unit
  test asserts the TOC version equals the newest changelog heading. *(unit + static)*
- [ ] AC8: The `/spec` skill template has a `Version bump:` line. `/build-ticket` has the
  release step (bump the TOC, add a changelog entry, commit `[NNN] Release vX.Y.Z`,
  skipped for `none`) before verification. The addon-tester checks TOC/CHANGELOG
  agreement. *(static check of the skill and agent files)*
- [ ] AC9: In game, logging in shows "Couchcraft v0.2.0 loaded." once, `/reload` shows
  nothing, `/couchcraft version` prints the line, and there are no Lua errors.
  *(manual)*
- [ ] AC10: luacheck is clean and all busted tests pass. *(automated)*

## Open questions
None.
