# Tasks for 003: Version number and load message
Spec: docs/specs/003-version-and-load-message.md

Sensitive areas: none. Chat output only. No secure frames, protected calls, combat-lockdown
handling, SavedVariables changes or migration, addon messaging, or import/export strings.

Parallelism: T1 and T3 touch disjoint files and can run in parallel. T2 depends on T1
(both edit `Couchcraft/Couchcraft.toc`) and runs after it.

Version note: this spec ships as 0.2.0. The `/build-ticket` run building this spec predates
the release step that T3 adds, so the 0.2.0 bump and the new `CHANGELOG.md` are done
explicitly by T2. The release step added in T3 must not also be run for this spec.

## T1: Add the Version module, login line and `/couchcraft version`
- Depends on: none
- Files: Couchcraft/Version.lua (new), Couchcraft/Couchcraft.toc (edit: file list only),
  Couchcraft/Core.lua (edit, only if needed for unprefixed output), .luacheckrc (edit),
  tests/wow_stubs.lua (edit), tests/stubs_spec.lua (edit), tests/version_spec.lua (new),
  tests/core_spec.lua (edit)
- Do:
  - **Stub** (`tests/wow_stubs.lua`):
    - Add `M.TocMetadata(field)`. It reads `Couchcraft/Couchcraft.toc` and returns the value
      of the `## <field>: <value>` line (trimmed), or nil if there isn't one.
    - In `M.Reset`, install `_G.C_AddOns = { GetAddOnMetadata = function(name, field) ... end }`.
      It returns `M.TocMetadata(field)` when `name` is `ADDON_NAME`, and nil otherwise. That
      way the tests read the real TOC and catch a mismatch. Add `"C_AddOns"` to `INSTALLED`.
  - **Lint** (`.luacheckrc`): add `"C_AddOns"` to `read_globals`, in alphabetical order.
  - **Module** (`Couchcraft/Version.lua`, new, starts with `local addonName, ns = ...`):
    - `ns.GetVersion()` returns the TOC version via `C_AddOns.GetAddOnMetadata(addonName,
      "Version")`. Look up `C_AddOns` at call time. Don't cache it as a file-load upvalue, so
      tests can remove it after load. If `C_AddOns` or `C_AddOns.GetAddOnMetadata` is missing
      or isn't a function, or the result isn't a non-empty string, return `"unknown"`. Never
      error.
    - `ns.VersionLine()` returns exactly `|cff33ccffCouchcraft|r v<version> loaded.`
    - The line goes to `DEFAULT_CHAT_FRAME` **without** the `Couchcraft: ` prefix that
      `ns.Print` adds. Pick one and keep it minimal: add a small unprefixed print helper to
      Core.lua next to `ns.Print`, such as `ns.PrintRaw(message)`, sharing the colour
      constant; or call `DEFAULT_CHAT_FRAME:AddMessage` from Version.lua. Don't change
      `ns.Print`'s output.
    - `ns.RegisterEvent("PLAYER_ENTERING_WORLD", function(isInitialLogin) ... end)` prints
      the line only when `isInitialLogin` is true, and at most once per session (a local
      flag).
    - `ns.RegisterSlashCommand("version", <print the line>, "Show the addon version")`.
      It prints on every call and doesn't touch the once-per-session flag.
    - The version string must not appear anywhere in Lua (AC6).
  - **TOC**: add `Version.lua` after `Core.lua`. Don't change `## Version:` (T2 does that).
  - **Existing test** (`tests/core_spec.lua`): "shows no welcome text and prints nothing on
    initial login" now conflicts with this spec. Spec 003 deliberately changes 002's
    behavior. Rewrite it to keep the no-welcome-font-string and `ns.Welcome == nil` checks,
    and to assert that chat holds exactly the one version line. Alternatively, drop the chat
    assertion there and leave it to version_spec. Keep the TOC integrity tests passing
    (Util, Core first).
- Acceptance:
  - AC2: with `PLAYER_ENTERING_WORLD(true, false)`, `wow.chat` holds exactly one entry,
    equal to `"|cff33ccffCouchcraft|r v" .. wow.TocMetadata("Version") .. " loaded."`. Build
    the expected value from the TOC rather than hard-coding `0.2.0`, so the test survives
    future releases. The literal `v0.2.0` is checked after T2.
  - AC3: nothing is printed for `(false, true)` or `(false, false)`, and only one line for
    `(true, false)` fired twice.
  - AC4: `/couchcraft version`, via `_G.SlashCmdList.COUCHCRAFT("version")`, prints the same
    line, including after a login line was already printed. `/couchcraft help` output
    contains `/couchcraft version - Show the addon version`.
  - AC5: the line shows `vunknown` and nothing errors when `_G.C_AddOns = nil`, when
    `C_AddOns.GetAddOnMetadata = nil`, and when it returns nil.
  - AC6: `grep -rn '0\.2\.0' Couchcraft/*.lua` returns nothing.
  - AC10: `~/.luarocks/bin/luacheck Couchcraft tests` is clean and `~/.luarocks/bin/busted`
    passes.
- Tests:
  - tests/version_spec.lua (new):
    - login prints the exact line once;
    - reload and zoning (`(false, true)`, `(false, false)`) print nothing;
    - a double initial-login event prints once;
    - the `version` slash command prints the line, and does so again after the login line;
    - help lists `version` with its help text;
    - `vunknown` for each of the three failure modes (C_AddOns nil, function nil, returns
      nil), with no error (`assert.has_no.errors`);
    - static check: no file under `Couchcraft/` with a `.lua` extension contains `0.2.0`.
      Read each file listed in `wow.TocFiles()`.
  - tests/stubs_spec.lua:
    - `wow.TocMetadata("Version")` equals the TOC's `## Version:` value, and is a non-nil
      string;
    - `C_AddOns.GetAddOnMetadata("Couchcraft", "Version")` returns the same value;
    - it returns nil for another addon name or an unknown field;
    - `C_AddOns` is reset by `wow.Reset()`.
  - tests/core_spec.lua: update the initial-login test as described above.
- Sensitive: no
- Status: done
- Record:
  - Completed: 2026-11-24
  - Files: Couchcraft/Version.lua (new), Couchcraft/Core.lua (edit: ns.NAME_COLORED, ns.PrintRaw), Couchcraft/Couchcraft.toc (edit: file list), .luacheckrc (edit: C_AddOns), tests/wow_stubs.lua (edit: TocMetadata, C_AddOns stub), tests/version_spec.lua (new), tests/stubs_spec.lua (edit), tests/core_spec.lua (edit)
  - Review rounds: 1 (approved first pass, nits only)
  - Coder model: sonnet
  - Security: PASS (no findings; future note: ns.PrintRaw is for trusted, addon-authored text only. Escape `|` in any remote text before printing)
  - Tests: version_spec.lua added (AC2–AC6), stub tests added, core_spec login test updated; luacheck clean, busted 48 passing
  - Open nits: the "no 0.2.0 in Lua" test only scans TOC-listed files (the grep covers the rest); pcall around GetAddOnMetadata goes beyond the spec but is kept
  - Unverified: `C_AddOns.GetAddOnMetadata` exists on Forever (AC9, in game); literal `v0.2.0` only after T2

## T2: Release 0.2.0 and add CHANGELOG.md with a TOC/changelog agreement test
- Depends on: T1 (both edit Couchcraft/Couchcraft.toc)
- Files: Couchcraft/Couchcraft.toc (edit: `## Version:` line only), CHANGELOG.md (new),
  tests/release_spec.lua (new)
- Do:
  - Change `## Version: 0.1.0` to `## Version: 0.2.0` in `Couchcraft/Couchcraft.toc`.
    Change nothing else in the TOC.
  - Create `CHANGELOG.md` at the repo root with exactly the structure in the spec,
    newest first:
    - `# Changelog`
    - `## 0.2.0 — 2026-11-24`, with the two bullets from the spec. The first bullet reads
      `Show "Couchcraft vX.Y.Z loaded." in chat at login.` as written in the spec.
    - `## 0.1.0 — 2026-11-24`, with the backfilled bullet.

    Use an em dash between the version and the date, as the spec does. The file is
    repo-root only and is never copied into the addon folder.
  - Don't touch any `.lua` file under `Couchcraft/`.
- Acceptance:
  - AC1: the TOC contains `## Version: 0.2.0` (static: `grep '^## Version: 0.2.0$'
    Couchcraft/Couchcraft.toc`).
  - AC7: `CHANGELOG.md` exists with a 0.2.0 entry above a 0.1.0 entry, and the new unit test
    asserts the TOC version equals the newest changelog heading.
  - AC2 and AC6 hold with the real version: T1's version_spec now produces
    `|cff33ccffCouchcraft|r v0.2.0 loaded.` from the TOC, and no Lua file contains `0.2.0`.
  - AC10: luacheck is clean and busted passes.
- Tests: tests/release_spec.lua (new):
  - the first `^## (%d+%.%d+%.%d+)` heading in `CHANGELOG.md` equals
    `wow.TocMetadata("Version")`;
  - the version headings are strictly descending in semantic-version order (newest first),
    compared numerically per component, not as strings;
  - every version heading has at least one `- ` bullet under it.

  Don't hard-code `0.2.0` in the test, so future releases don't break it.
- Sensitive: no
- Status: done
- Record:
  - Completed: 2026-11-24
  - Files: Couchcraft/Couchcraft.toc (edit: `## Version:` 0.1.0 → 0.2.0), CHANGELOG.md (new), tests/release_spec.lua (new)
  - Review rounds: 1 (approved first pass, nits only)
  - Coder model: sonnet
  - Security: PASS (no findings; CHANGELOG checked against "Sensitive info")
  - Tests: release_spec.lua added (heading exists, newest heading = TOC version, strictly descending, every entry has a bullet); luacheck clean, busted 52 passing
  - Open nits: with no headings, release_spec indexes `entries[1]` before asserting (crashes instead of a clear failure); heading pattern isn't anchored after the patch number
  - Unverified: none beyond T1's in-game item

## T3: Add the versioning process to the /spec skill, /build-ticket skill and addon-tester
- Depends on: none (parallel with T1; files are disjoint)
- Files: .claude/skills/spec/SKILL.md (edit), .claude/skills/build-ticket/SKILL.md (edit),
  .claude/agents/addon-tester.md (edit)
- Do:
  - **/spec skill**:
    - In the template, add `Version bump: minor | patch | none` on the line after
      `Client: <Interface version>`. Spec 003 shows the filled form:
      `Version bump: minor (0.1.0 → 0.2.0)`.
    - Add a checklist item to the interview. `/spec` proposes the bump and asks the user to
      confirm it. The rules are `minor` for new or changed player-facing features, `patch`
      for bug fixes, and `none` for docs, tests, agents and tooling. Versions are semantic
      and stay below 1.0.0 until the user decides on a first public release.
  - **/build-ticket skill**: add a release step between "2. Build loop" and "3. Verify",
    for example "## 3. Release", renumbering the later sections. It runs when every task is
    `done`, before addon-tester:
    - Read the spec's `Version bump:` line. If it's `none`, skip the step and say so in the
      progress update.
    - Otherwise:
      1. Compute the next version from the TOC's current `## Version:`.
      2. Update `## Version:` in `Couchcraft/Couchcraft.toc`.
      3. Add an entry at the top of `CHANGELOG.md`: `## X.Y.Z — YYYY-MM-DD` with one to
         three player-facing bullets written from the spec, not from commit messages.
      4. Commit only those two files as `[NNN] Release vX.Y.Z`.
    - Keep the orchestrator rule "you don't write addon code yourself". Either the
      orchestrator does this small metadata edit itself, or it delegates it to lua-coder.
      Say which in the skill. The current skill doesn't cover this, so pick the simpler
      option and note it in the Record.
    - On resume, skip the step if the TOC already matches the newest changelog entry and a
      `[NNN] Release` commit exists. That avoids a double bump.
    - Add the release commit to the list of allowed commit points at the end of the skill.
  - **addon-tester**: in "Static checks", add a check that the TOC `## Version:` equals the
    newest `## X.Y.Z` heading in `CHANGELOG.md`. A mismatch is a FAIL.
  - Don't edit CLAUDE.md. Its Commits section already allows commits "at the points its
    skill defines".
- Acceptance:
  - AC8 (static check of the three files):
    - the spec template has a `Version bump:` line;
    - build-ticket has the release step (bump the TOC, add a changelog entry, commit
      `[NNN] Release vX.Y.Z`, skip for `none`) placed before verification;
    - addon-tester checks TOC/CHANGELOG agreement.

  Verify by reading the files, for example
  `grep -n 'Version bump' .claude/skills/spec/SKILL.md .claude/skills/build-ticket/SKILL.md`
  and `grep -n 'CHANGELOG' .claude/skills/build-ticket/SKILL.md .claude/agents/addon-tester.md`.
- Tests: none (markdown only). luacheck and busted are unaffected but must still pass.
- Sensitive: no
- Status: done
- Record:
  - Completed: 2026-11-24
  - Files: .claude/skills/spec/SKILL.md (edit), .claude/skills/build-ticket/SKILL.md (edit: new "3. Release", Verify/Report renumbered), .claude/agents/addon-tester.md (edit)
  - Review rounds: 2 (round 1: code-reviewer found the resume guard would re-bump spec 003 to 0.3.0 because `--grep '\[003\] Release'` misses `[003 T2] Release…`, no handling for a crash between edit and commit, and no rule for blocked tasks; fixed with a branch-based `git log main..HEAD -G'^## Version:'` guard (reviewer verified it in a scratch repo), a crash-recovery path, and skip-on-blocked, plus 5 wording nits. Round 2: approved)
  - Decision: the release step delegates the TOC bump and CHANGELOG entry to lua-coder; no separate review round, the addon-tester's TOC/CHANGELOG check covers it
  - Coder model: sonnet
  - Security: PASS (low, optional: show the user the diff before committing on the crash-recovery path; changelog bullets aren't separately reviewed for sensitive info)
  - Tests: none (markdown); luacheck clean, busted 52 passing
  - Open nits: "commit as in step 4" (build-ticket SKILL.md:92) could be misread as section "4. Verify"
  - Unverified: the new Release step hasn't run in a real /build-ticket yet (first use: spec 004)

## Gaps
None. Mapping:
- AC1 → T2
- AC2 → T1, with the literal `v0.2.0` holding after T2
- AC3, AC4, AC5 → T1
- AC6 → T1, with T2 touching no Lua
- AC7 → T2
- AC8 → T3
- AC9 is manual only; the addon-tester's in-game plan covers it
- AC10 → every task

## Questions for the user
None blocking. Notes:
- The spec doesn't say what `/build-ticket` does when a spec has no `Version bump:` line,
  which is true of specs 001 and 002. T3 should have it stop and ask the user rather than
  guess, consistent with the skill's existing "ask, don't decide" rule.
- Unit tests build the expected line from the TOC instead of hard-coding `0.2.0`. AC2's
  literal `v0.2.0` is therefore true only once T2 lands, and the addon-tester confirms it.
