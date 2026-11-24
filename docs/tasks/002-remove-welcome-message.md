# Tasks for 002: Remove the welcome message
Spec: docs/specs/002-remove-welcome-message.md

Sensitive areas: none. No secure frames, protected calls, combat-lockdown handling,
SavedVariables changes or migration, or addon messaging. This task only removes code. Spec
001 never wrote saved data, so upgrading players have nothing to migrate.

Parallelism: one task, so nothing runs in parallel.

## T1: Delete the Welcome module and its tests, add a no-welcome regression test, mark spec 001 removed
- Depends on: none
- Files: Couchcraft/Welcome.lua (delete), Couchcraft/Couchcraft.toc (edit),
  tests/welcome_spec.lua (delete), tests/core_spec.lua (edit),
  docs/specs/001-welcome-message.md (edit: Status line only)
- Do:
  - Delete `Couchcraft/Welcome.lua`.
  - Remove the `Welcome.lua` line from `Couchcraft/Couchcraft.toc`. The file list becomes
    `Util.lua` then `Core.lua`. Leave the metadata and SavedVariables lines as they are.
    Don't bump `## Version` unless the user asks.
  - Delete `tests/welcome_spec.lua`.
  - Do **not** change `tests/wow_stubs.lua` or `tests/stubs_spec.lua`. They keep their text,
    animation and timer support. `stubs_spec.lua` uses the literal strings
    `"GameFontNormalHuge"` and `"Welcome to Couchcraft!"` as sample data for the stubs. That
    is fine: AC2's grep only covers `Couchcraft/`.
  - Add a test in `tests/core_spec.lua` (the `Core` describe block) that runs
    `wow.LoadAndInit()`, clears `wow.chat`, fires `PLAYER_ENTERING_WORLD(true, false)`,
    then asserts:
    - `wow.chat` is empty;
    - no frame in `wow.frames` that is shown has a font string whose text is
      `Welcome to Couchcraft!`. Simplest form: no font string on any frame in `wow.frames`
      has that text;
    - `ns.Welcome` is nil.
  - Add a reverse TOC check to the existing TOC test in `core_spec.lua`, or as a new test
    next to it. Every file in `wow.TocFiles()` exists in `Couchcraft/`, and the list equals
    `{ "Util.lua", "Core.lua" }`. Today's test only checks that every `.lua` file on disk is
    in the TOC, so on its own it wouldn't catch a stale `Welcome.lua` entry.
  - In `docs/specs/001-welcome-message.md`, change only line 3 from `Status: Built` to
    `Status: Removed (see 002)`. Leave the rest of spec 001 and the 001 tasks and test-plan
    docs unchanged.
  - Don't add a replacement login message or a "loaded" chat line (out of scope).
- Acceptance:
  - AC1: `Couchcraft/Welcome.lua` and `tests/welcome_spec.lua` are gone, and the TOC lists only
    `Util.lua` and `Core.lua`. Verify with `ls` and the new or updated TOC test.
  - AC2: `grep -rnE 'Welcome|PLAYER_ENTERING_WORLD' Couchcraft/` returns nothing. This pattern
    also covers `ns.Welcome`.
  - AC3: the new core_spec test passes. It shows no welcome text and no chat output after
    `ADDON_LOADED` + `PLAYER_ENTERING_WORLD(true, false)`.
  - AC4 (manual): no welcome text, no Couchcraft chat line, and no Lua errors at login with
    `/console scriptErrors 1`. The addon-tester's in-game plan covers this.
  - AC5: the existing "routes slash commands and shows help" test still passes. The in-game
    `/couchcraft help` check is in the addon-tester's plan.
  - AC6: `git diff` / `git status` shows no change to `tests/wow_stubs.lua` or
    `tests/stubs_spec.lua`, and the stubs_spec tests still pass.
  - AC7: `~/.luarocks/bin/luacheck Couchcraft tests` is clean and `~/.luarocks/bin/busted`
    passes. The busted count drops by the 10 removed welcome tests and rises by the new ones.
  - AC8: `docs/specs/001-welcome-message.md` line 3 reads `Status: Removed (see 002)`.
- Tests: in tests/core_spec.lua, add (1) the no-welcome-on-initial-login test described
  above, with no chat output, no welcome font string, and `ns.Welcome` nil, and (2) the
  reverse TOC check: every TOC entry exists on disk and the list is exactly Util.lua then
  Core.lua.
- Status: done
- Record:
  - Completed: 2026-11-24
  - Files: Couchcraft/Welcome.lua (deleted), tests/welcome_spec.lua (deleted), Couchcraft/Couchcraft.toc (edit), tests/core_spec.lua (edit), docs/specs/001-welcome-message.md (edit, Status line only)
  - Review rounds: 2 (round 1: code-reviewer flagged the exact `{ "Util.lua", "Core.lua" }` TOC assertion as brittle, since every future feature would break it; replaced with durable checks (no duplicates, every entry exists on disk, Util then Core load first), plus the chat check now also covers ADDON_LOADED. Round 2: approved)
  - Deviation: the TOC test no longer asserts the exact list, unlike the wording above. With the existing on-disk→TOC test, the TOC still must match the .lua files on disk exactly, so a stale `Welcome.lua` entry still fails. AC1's "only Util.lua and Core.lua" was confirmed by `ls`.
  - Security: PASS (no findings)
  - Tests: 2 added in core_spec.lua (TOC integrity, no welcome output at login); 10 welcome tests removed with welcome_spec.lua; luacheck clean, busted 36 passing
  - Open nits: none
  - Unverified: in game (AC4, AC5). The installed AddOns copy still contains Welcome.lua and must be replaced, not copied over, before testing.

## Gaps
None. AC1 through AC8 all map to T1. AC4 and the in-game part of AC5 are manual only. The
addon-tester's in-game plan covers them.

## Questions for the user
None blocking. One note: the spec's Out of scope section says "Editing spec 001's
documents" but also says spec 001's Status becomes `Removed (see 002)`. I read that as
changing only the Status line, and T1 is scoped that way.
