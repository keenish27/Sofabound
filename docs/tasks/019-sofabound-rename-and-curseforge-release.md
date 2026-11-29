# Tasks for 019: Rename to Sofabound and prepare the CurseForge release
Spec: docs/specs/019-sofabound-rename-and-curseforge-release.md

Five tasks. Order: T1 → T2, then T3, T4, T5 in any order (they can run in parallel with T2 and with
each other).

- T1: Move `Couchcraft/` to `Sofabound/` and rename every live name in the addon, the tests and
  `.luacheckrc` (mechanical, one atomic pass). Sensitive: yes (renames the global names that
  `SetOverrideBindingClick` / `SetBindingClick` and the ring macros' `/click` target, and the
  SavedVariables).
- T2: New rename acceptance tests (AC2 to AC7) and the TOC release metadata (`X-License`,
  `X-Curse-Project-ID`, `Category: Controller`). Sensitive: no.
- T3: Rename the tooling docs: `CLAUDE.md`, `.claude/agents/*.md`, `.claude/skills/*/SKILL.md`.
  Sensitive: no.
- T4: `LICENSE` and `README.md`, plus a small test file for them. Sensitive: no.
- T5: `.pkgmeta` and `.github/workflows/release.yml`, plus a small test file for them. Sensitive: no
  (tooling; see the note in T5 about an optional security look).

Parallel: T2 (tests/static_spec.lua, core/ring/settings specs, the TOC), T3 (CLAUDE.md, .claude/),
T4 (LICENSE, README.md, tests/release_docs_spec.lua) and T5 (.pkgmeta, .github/,
tests/release_build_spec.lua) have no files in common. All of them depend on T1. T1 and T2 share
files and run one after the other.

## Release step (version 0.8.0 and the CHANGELOG entry, AC1 version part and AC13)

Done by `/build-ticket`'s release step after all five tasks, as for earlier specs, but **the
CHANGELOG text is fixed by AC13**, not free-form. The release step:

1. Sets `## Version: 0.8.0` in **`Sofabound/Sofabound.toc`** (not `Couchcraft/Couchcraft.toc`: the
   skill text loaded at session start still names the old path; T3 updates the skill file, but the
   running orchestrator must use the new path for the version guard
   `git log main..HEAD -G'^## Version:' --oneline -- Sofabound/Sofabound.toc` and for the release
   commit).
2. Adds a `## 0.8.0 — <date>` entry at the top of CHANGELOG.md, in this order:
   - First bullet, bold: `**Couchcraft is now Sofabound.** Commands are /sofabound and /sofa
     (/couchcraft and /cc are gone).` (backticks around the commands as in older entries).
   - An "If you used Couchcraft" part (bullets; sub-bullets are fine, but `tests/release_spec.lua`
     counts only lines starting `- `, so keep at least one top-level bullet): delete the old
     `Couchcraft` folder from `Interface/AddOns`; rings and settings start fresh (old ones aren't
     carried over); delete old `CC Ring` macros by hand; ring macros are now called `SB Ring <ID>`.
   - Then: Sofabound is now on CurseForge, under the MIT license.
3. Leaves every older entry untouched (history).

Why not in a task: `tests/release_spec.lua` requires the newest CHANGELOG heading to equal the TOC
version, so the version bump and the entry must land in the same commit. Until the release step,
the TOC stays at 0.7.6 and AC1 is met except for the version.

## Design decisions

- **One atomic rename (T1), larger than the usual 200 lines on purpose.** About 770 matches of
  `couchcraft` across 22 addon files and 25 test files, plus `/cc` and `CC Ring` strings. The names
  cross files (the SavedVariables globals are set in Core.lua and read in almost every spec file;
  ring frame and macro names come from `RingData.Names` and are asserted in ring, rings, editor and
  stub specs), so any split by file or by kind of name leaves the suite red in between. The change
  is a substitution, reviewable by grep, so it stays one task. New tests are kept out of T1 (they go
  to T2) so its diff is substitution only.
- **Substitutions** (case matters; do them in this order to avoid double replacements):
  1. `git mv Couchcraft Sofabound`, then `git mv Sofabound/Couchcraft.toc Sofabound/Sofabound.toc`
     (keeps file history).
  2. `CouchcraftCharDB` → `SofaboundCharDB`, `CouchcraftDB` → `SofaboundDB`.
  3. `COUCHCRAFT` → `SOFABOUND` (slash globals, `SlashCmdList` key, Settings variables and pattern,
     `COUCHCRAFT_BLIZZARD_UI`).
  4. `Couchcraft` → `Sofabound` everywhere else: frame names (`CouchcraftRing…`,
     `CouchcraftTabIndicators_…`, `CouchcraftAHBuyConfirm…`, `CouchcraftRing_Editor…`), the chat
     prefix in `ns.NAME_COLORED` (same color code `|cff33ccff`), `CATEGORY_NAME`,
     `RingEditor.TITLE` ("Sofabound rings"), `RingBarActions.NOT_RING_MACRO_TEXT`, the settings
     slash help text, comments ("Couchcraft never …" → "Sofabound never …"), and the function
     `RingData.IsCouchcraftIcon` → `RingData.IsSofaboundIcon` (definition, callers in Rings.lua,
     tests).
  5. `"CC Ring "` → `"SB Ring "` (RingData.Names `macro`), `CC Ring` in texts and comments → `SB Ring`
     (e.g. the Settings `RINGS_TOOLTIP`, RingBarActions comments).
  6. `/couchcraft` → `/sofabound`, then `/cc` → `/sofa` in help, usage and refusal texts and comments
     (`"  /cc " .. name` in Core.lua's help, RingCommands usage lines, `Rings.*_TEXT`,
     `Ring.EMPTY_TEXT`, the ring slash help). Lowercase `couchcraft` elsewhere (e.g. comments) →
     `sofabound`.
  - Check after: a case-insensitive search for `couchcraft`, and searches for `/cc` and `"CC Ring`,
    in `Sofabound/`, `tests/` and `.luacheckrc` find nothing. Lua identifiers like `cc_guard_` in
    `static_spec.lua` and the color code `33ccff` don't match and stay.
- **Tests that must name the old names build them by concatenation**, so the AC2/AC3 searches stay
  clean: e.g. `local OLD = "Couch" .. "craft"`, `"C" .. "C Ring Food"`, `"/" .. "cc"`. Applies to
  T2's static scan (its needle), AC5's "old DB not touched" check, AC6's old-macro-name check, AC4's
  "`/cc` is gone" check, and T4's README check.
- **No migration code.** Core.lua merges defaults into `SofaboundDB` / `SofaboundCharDB` only;
  nothing reads `CouchcraftDB`. The TOC declares only the new SavedVariables.
- **Global names stay where they are needed.** T1 renames, never adds or drops, global names; the
  rule in CLAUDE.md becomes "frame names start with `Sofabound`". Ring IDs still can't contain `_`,
  so `SofaboundRing<ID>` can't collide with `SofaboundRing_<Name>`.
- **`## Category` is confirmed in the Forever export** (checked while planning):
  `Blizzard_AddOnList/AddonList.lua:455-456` (`C_AddOns.GetAddOnMetadata(i, "Category")`, "an addon
  defined field that allows for tree view organization of similar addons"; no `Camelot/` override
  of that file), and Blizzard's own `Blizzard_AccountSaveUI.toc:6` uses `## Category: Character
  Utils`. It's free text shown as a tree heading in the AddOns list and matched by its search box.
  The user chose `Controller`; T2 adds `## Category: Controller` and its test.

## What's there already (0.7.6, specs 001 to 018)

- `Couchcraft/Couchcraft.toc`: Interface 16001, Title/Notes say Couchcraft, Version 0.7.6,
  SavedVariables `CouchcraftDB` / `CouchcraftCharDB`, 23 Lua files.
- `Core.lua:62-65` merges the DBs; `:76` `ns.NAME_COLORED`; `:89-128` help (`"  /cc " .. name`,
  `"/couchcraft works too."`) and `SLASH_COUCHCRAFT1/2`, `SlashCmdList.COUCHCRAFT`.
- `Settings.lua:45-61`: `CATEGORY_NAME`, `COUCHCRAFT_*` variables, `VARIABLE_PATTERN`.
- `RingData.lua:58-63`: `base = "CouchcraftRing" .. id`, `macro = "CC Ring " .. id`;
  `:216` `RingData.IsCouchcraftIcon`.
- `Ring.lua:99-100` page button names; `RingEditor.lua:108-109, 160` editor names and title;
  `TabSwitch.lua:67` `FRAME_PREFIX`; `AHBuyConfirm.lua:50-51` names.
- Tests: `tests/wow_stubs.lua:51-64` (`ADDON_NAME`, `TOC_PATH`, reset list of globals), `:2777`
  (`COUCHCRAFT_BLIZZARD_UI`), `:3291` (`loadfile("Couchcraft/" ..)`); `io.open("Couchcraft/…")` in
  ah_buy_confirm, core, ring_bar_layout, ring_bar_picker, ring_editor, ring, rings, settings,
  static, stubs, tab_switch and version specs; `"Couchcraft.toc"` in static_spec (`:177`, `:261`).
  Existing assertions already cover most of AC4 (`core_spec.lua:161-170`), AC6
  (`ring_bar_actions_spec.lua:146-157`) and AC7 (`settings_spec.lua:156`); T1 renames them.
- `.luacheckrc:7-13` globals; `.busted` doesn't name the folder (no change).
- No `LICENSE`, `README.md`, `.pkgmeta` or `.github/` yet. `tests/release_spec.lua` checks
  CHANGELOG order and the TOC version.

## T1: Move the addon to Sofabound/ and rename every live Couchcraft name in code and tests
- Depends on: none
- Files: Couchcraft/ → Sofabound/ (git mv; every file), Couchcraft/Couchcraft.toc →
  Sofabound/Sofabound.toc (git mv + edit), Sofabound/*.lua (edit: Core, Settings, Version,
  TabSwitch, TabSwitchWindows, AHBuyConfirm, ControllerUI, Ring, Rings, RingData, RingCommands,
  RingBarActions, RingBarLayout, RingBarPicker, RingPicker, RingEditor, RingEditorPlace,
  RingEditorDrag), tests/*.lua (edit: wow_stubs and every spec file that names the old names or
  paths), .luacheckrc (edit)
- Do:
  1. Move the folder and the TOC with `git mv` (Design decisions, step 1). Nothing stays in
     `Couchcraft/`.
  2. TOC: `## Title: Sofabound`; `## Notes:` describing the addon without the old name, e.g.
     `Controller play for World of Warcraft: Forever: bumper tab cycling, Auction House buy
     confirmation and controller item rings.`; `## SavedVariables: SofaboundDB`,
     `## SavedVariablesPerCharacter: SofaboundCharDB`. **Keep `## Version: 0.7.6`** (the release step
     bumps it with the CHANGELOG, see above). File list unchanged. Metadata lines come in T2.
  3. Apply the substitutions in Design decisions, steps 2 to 6, across `Sofabound/`, `tests/` and
     `.luacheckrc`. That includes the old names and paths in `tests/wow_stubs.lua` (`ADDON_NAME =
     "Sofabound"`, `TOC_PATH = "Sofabound/Sofabound.toc"`, the globals reset list, `BLIZZARD_UI_ENV =
     "SOFABOUND_BLIZZARD_UI"` and its comment, `loadfile("Sofabound/" ..)`, header examples), every
     `io.open`/`io.lines("Couchcraft/…")` in the specs, `"Couchcraft.toc"` entries and messages,
     `ADDON_LOADED` arguments, and the `.luacheckrc` globals (`SofaboundDB`, `SofaboundCharDB`,
     `SLASH_SOFABOUND1/2`, `SlashCmdList.fields = { "SOFABOUND" }`), header comment and `/cc` comments.
  4. Help: `"  /sofa " .. name .. " - " .. help` and the closing line `"/sofabound works too."`;
     `SLASH_SOFABOUND1 = "/sofabound"`, `SLASH_SOFABOUND2 = "/sofa"`,
     `SlashCmdList.SOFABOUND = ns.HandleSlashCommand`. No `/cc` alias kept.
  5. Ring macros: `RingData.Names(id).macro = "SB Ring " .. id`, button `"SofaboundRing" .. id`
     (the macro body follows: `/click SofaboundRing<ID>`). `RingBarActions.RingIDFromMacroName` keeps
     getting its prefix from `RingData.Names` (no literal typed there), so it recognizes only
     `SB Ring <ID>`.
  6. Update existing assertions to the new names only (no new tests here, no assertion logic
     changes): e.g. `core_spec.lua:161-170` to `/sofabound`, `/sofa`, "/sofabound works too.";
     `ring_bar_actions_spec.lua:148` bad-name list to `SB Ring …`; `settings_spec.lua:156` to
     `^SOFABOUND_`; static_spec's `CouchcraftRing1` / `CC Ring 1` bans to `SofaboundRing1` /
     `SB Ring 1`.
  7. Check the result: `~/.luarocks/bin/luacheck Sofabound tests` clean; `~/.luarocks/bin/busted`
     with the export (`SOFABOUND_BLIZZARD_UI` or the default path) passes with 0 pending and the
     same number of tests as before the task (record both counts); the three searches in Design
     decisions find nothing in `Sofabound/`, `tests/`, `.luacheckrc`.
- Acceptance:
  - AC1 (folder, title, SavedVariables part): `Sofabound/Sofabound.toc` exists, no `Couchcraft/`
    folder, Title and SavedVariables lines as above (version and metadata come later).
  - AC2, AC3 (by search; the unit test comes in T2): no `couchcraft` (any case), `/cc` or `"CC Ring`
    in `Sofabound/`, `tests/`, `.luacheckrc`.
  - AC4 to AC7 (renamed existing assertions pass): slash globals, help text and prefix, merged
    `SofaboundDB`/`SofaboundCharDB`, `SB Ring <ID>` / `SofaboundRing<ID>`, `^SOFABOUND_` variables,
    settings category "Sofabound".
  - AC8: lint clean, busted 0 failures, 0 pending with the export.
  - For the test plan (AC15, AC16, manual): install only `Sofabound/` after deleting the old
    `Couchcraft/` folder from AddOns by hand; AddOns list name, login line, `/sofa help`,
    `/sofabound help`, Options → AddOns page, `/sofa rings`, create and place a ring (macro
    `SB Ring <ID>`), open it with a tap and use a slice, bumper tab cycling in the AH and
    Communities, AH buy confirmation with A/B; no Lua errors, no "Interface action failed" /
    ADDON_ACTION_BLOCKED.
- Tests: no new tests (T2 adds them); every existing test renamed and passing.
- Sensitive: yes (renames the global button names that `SetOverrideBindingClick` (tab cycling, AH
  buy confirmation) and the ring snippets' `SetBindingClick` target, and the ring macros' `/click`
  body; a missed rename on one side breaks a binding silently. Also renames the SavedVariables
  globals. No logic change, no new Blizzard frame access.)
- Status: done
- Record:
  - Completed: 2026-11-29
  - Files: Couchcraft/ → Sofabound/ (git mv, all files), Sofabound/Couchcraft.toc → Sofabound/Sofabound.toc (edit), 18 other Sofabound/*.lua (edit), .luacheckrc (edit), tests/wow_stubs.lua and 21 tests/*_spec.lua (edit)
  - Review rounds: 1 (approved first round; reviewer re-applied the substitutions independently and diffed: only intended differences)
  - Coder model: opus (sensitive)
  - Security: PASS (no findings)
  - Tests: existing tests renamed only (ring_bar_actions_spec "cc ring 2" → "sb ring 2"), luacheck clean, busted 1930 passing, 0 pending
  - Open nits: Settings tooltip "Tap a SB Ring macro…" should read "an SB Ring" (Settings.lua:56, settings_spec.lua:15, :808); folded into T2
  - Unverified: in-game behavior (AC15, AC16)

## T2: Add the rename acceptance tests and the TOC release metadata
- Depends on: T1
- Files: tests/static_spec.lua (edit), tests/core_spec.lua (edit), tests/ring_bar_actions_spec.lua
  (edit), tests/ring_data_spec.lua (edit), tests/settings_spec.lua (edit),
  Sofabound/Sofabound.toc (edit)
- Do:
  1. TOC: add `## X-License: MIT`, `## X-Curse-Project-ID: 1838909` and `## Category: Controller`
     (user's answer, Questions 1) after `## Author`. Don't change the version.
  2. `tests/static_spec.lua`, new tests (needles built by concatenation, see Design decisions):
     - AC2: `Sofabound/Sofabound.toc`, every TOC-listed file (core_spec already proves the TOC
       lists every `.lua` file in the folder) and every `tests/*.lua` file have no
       case-insensitive match for the old name. To list `tests/`, use `io.popen` if busted on
       LuaJIT allows it; otherwise a fixed list plus a count check so a new file can't slip by. The
       coder picks one and documents it in the test.
     - AC3: no `/cc` (followed by a non-letter, or end of text) and no `"CC Ring` in the same files.
     - The TOC has `## X-License: MIT`, `## X-Curse-Project-ID: 1838909` and
       `## Category: Controller` (through
       `wow.TocMetadata`), and `## Title: Sofabound`, `## SavedVariables: SofaboundDB`,
       `## SavedVariablesPerCharacter: SofaboundCharDB`. (Version is covered by release_spec.)
  3. `tests/core_spec.lua` (AC4, AC5): `SlashCmdList.SOFABOUND` is the handler and running it with
     `"help"` prints lines starting with the `Sofabound:` prefix (strip color codes) including
     "/sofabound works too."; no `SLASH_<old>` global and no `SlashCmdList.<OLD>` key exist; after
     `ADDON_LOADED` with `savedVariables = { [OLD .. "DB"] = { sentinel }, [OLD .. "CharDB"] = { … } }`
     the old tables are unchanged (same table, same contents, no new keys) and `SofaboundDB` /
     `SofaboundCharDB` hold the merged defaults only (no sentinel).
  4. `tests/ring_data_spec.lua` / `tests/ring_bar_actions_spec.lua` (AC6): `RingData.Names("Food")`
     gives macro `SB Ring Food` and button `SofaboundRingFood`; an 8-character ID gives a
     16-character macro name; the macro body made by `Rings.EnsureMacro` (stub macro list) is
     `/click SofaboundRing<ID>`; `RingIDFromMacroName("SB Ring Food") == "Food"` and the old-prefix
     name returns nil.
  5. `tests/settings_spec.lua` (AC7): the registered category name is exactly "Sofabound" and every
     registered variable matches `^SOFABOUND_[%w_]+$` (tighten the existing `^SOFABOUND_` check).
- Acceptance: AC1 (metadata part, plus `Category: Controller`), AC2 and AC3 (unit test part), AC4,
  AC5, AC6, AC7; AC8 (lint clean, busted 0 failures, 0 pending with the export). Each new test fails
  if the corresponding rename is reverted (check one by hand and say so in the Record).
- Tests: the tests listed in Do 2 to 5.
- Sensitive: no (tests and TOC metadata lines the client ignores; no shipped Lua changes)
- Status: done
- Record:
  - Completed: 2026-11-29
  - Files: Sofabound/Sofabound.toc (edit), Sofabound/Settings.lua (edit; "an SB Ring" tooltip, folded in from T1 review), tests/static_spec.lua, tests/core_spec.lua, tests/ring_data_spec.lua, tests/ring_bar_actions_spec.lua, tests/settings_spec.lua (edit)
  - Review rounds: 1 (approved first round)
  - Coder model: sonnet
  - Security: not required (tests and client-ignored TOC metadata)
  - Tests: AC1–AC7 tests added (static, core, ring_data, ring_bar_actions, settings), luacheck clean, busted 1953 passing, 0 pending
  - Open nits: core_spec AC5 test leaves the old-name DB sentinel globals set for the rest of the file; static_spec AC2 scan lists Sofabound/ from the TOC and filters tests/ to .lua (complete today, not future-proof for unlisted non-Lua files)
  - Unverified: none

## T3: Rename Couchcraft to Sofabound in CLAUDE.md and the agent and skill files
- Depends on: T1
- Files: CLAUDE.md (edit), .claude/agents/addon-tester.md, code-reviewer.md, lua-coder.md,
  security-reviewer.md, task-planner.md (edit), .claude/skills/build-ticket/SKILL.md,
  .claude/skills/spec/SKILL.md (edit)
- Do:
  1. CLAUDE.md: title `# Sofabound`; Installing (delete the installed `Sofabound/` folder, copy the
     repo's `Sofabound/`; add one line saying the old folder must be deleted once by hand, worded
     without the old name because of AC2, e.g. "delete any older copy of this addon under its former
     folder name once by hand"; see Questions 3); Layout
     (`Sofabound/`, `Sofabound.toc`, install path `Interface/AddOns/Sofabound/`); Conventions (frame
     names start with `Sofabound`, example `SofaboundTabIndicators_AuctionHouseLeft`;
     `SofaboundDB` / `SofaboundCharDB`; `Sofabound/Core.lua`); Tooling (`luacheck Sofabound tests`,
     `SOFABOUND_BLIZZARD_UI`). Leave the "Confirmed in game" history wording alone unless it names
     the addon. The local checkout folder name is not mentioned and stays out.
  2. Agents and skills: every `Couchcraft` → `Sofabound`, `Couchcraft/Couchcraft.toc` →
     `Sofabound/Sofabound.toc`, `Couchcraft/` → `Sofabound/` (build-ticket's version guard, release
     commit file list and install step; task-planner's example `Files:` line and folder mentions;
     addon-tester's static checks; lua-coder's TOC rule).
  3. Search afterwards: no case-insensitive `couchcraft` in CLAUDE.md or `.claude/`.
  4. Editing CLAUDE.md and `.claude/` may raise permission prompts; this change is approved by the
     user in spec 019 (AC14), but the coder must not work around a denied prompt.
- Acceptance: AC14 (by reading and search); AC2 for CLAUDE.md and `.claude/`.
- Tests: none (docs). Lint and busted still pass (unchanged code).
- Sensitive: no (docs and tooling text)
- Status: done
- Record:
  - Completed: 2026-11-29
  - Files: CLAUDE.md (edit), .claude/agents/addon-tester.md, code-reviewer.md, lua-coder.md, security-reviewer.md, task-planner.md (edit), .claude/skills/build-ticket/SKILL.md (edit), .claude/skills/spec/SKILL.md (edit)
  - Review rounds: 1 (approved first round)
  - Coder model: sonnet
  - Security: not required (docs)
  - Tests: none (docs only), luacheck clean, busted 1953 passing, 0 pending
  - Open nits: CLAUDE.md:83-84 Layout comment column one space off after the shorter name; CLAUDE.md:54 new line is 103 chars (rest wraps ~95)
  - Unverified: none

## T4: Add the MIT LICENSE and the README
- Depends on: T1 (the command list comes from the renamed help)
- Files: LICENSE (new), README.md (new), tests/release_docs_spec.lua (new)
- Do:
  1. `LICENSE`: the standard MIT License text, copyright line exactly
     `Copyright (c) 2026 KeeganStudios`.
  2. `README.md`, written to double as the CurseForge description (plain Markdown, no HTML, no
     images): what Sofabound does (controller tab cycling with the bumpers, Auction House buy
     confirmation with A/B, controller item rings and the ring editor, mouse drag and drop in the
     editor); install (CurseForge app, or manual copy of the `Sofabound/` folder into
     `World of Warcraft/_forever_/Interface/AddOns/`); the command list (every command the help
     list shows, as `/sofa <command>` with its help text, plus "`/sofabound` works too"); short
     controller tips; that it targets World of Warcraft: Forever (interface 16001); a license line
     ("MIT, see LICENSE"). Links: only the CurseForge project page
     `https://www.curseforge.com/wow/addons/sofabound` (user's answer, Questions 2; the page is
     under review and not live yet, so the link may 404 until approval); no GitHub link. No usernames, email addresses or home-folder paths. Follow the
     Blizzard wording used in the addon (Options → AddOns, ring editor, slices).
  3. Old-name note: none in the README. The CHANGELOG 0.8.0 entry carries it; AC2 stays strict
     (user's answer, Questions 3).
  4. `tests/release_docs_spec.lua` (old name built by concatenation): LICENSE starts with
     `MIT License`, contains the copyright line and the "THE SOFTWARE IS PROVIDED \"AS IS\"" clause;
     README names Sofabound, contains `/sofabound` and, for every command name the help list prints
     (load the addon, run `SlashCmdList.SOFABOUND("help")`, parse `/sofa <name>`), the text
     `/sofa <name>`; README has no `/Users/`, no `@` email pattern (`[%w._-]+@[%w.-]+%.%a+`), no
     old name, no `github.com`, and contains `https://www.curseforge.com/wow/addons/sofabound`.
- Acceptance: AC9, AC10, AC2 for README.md (unit tests plus reading).
- Tests: tests/release_docs_spec.lua as above.
- Sensitive: no (docs)
- Status: done
- Record:
  - Completed: 2026-11-29
  - Files: LICENSE (new), README.md (new), tests/release_docs_spec.lua (new)
  - Review rounds: 2 (round 1: README ring controls wrong (said release-to-use; it's tap again) and vague combat line, plus nits on tab-cycling windows, Buy dialog wording and a prefix-match command check, all fixed; round 2: approved)
  - Coder model: sonnet
  - Security: not required (docs)
  - Tests: release_docs_spec.lua added (7), luacheck clean, busted 1953 passing, 0 pending
  - Open nits: none
  - Unverified: CurseForge link 404s until the project passes review

## T5: Add the packager config and the tag-triggered release workflow
- Depends on: T1 (folder name)
- Files: .pkgmeta (new), .github/workflows/release.yml (new), tests/release_build_spec.lua (new)
- Do:
  1. `.pkgmeta` (YAML):
     - `package-as: Sofabound`
     - `move-folders:` moving the `Sofabound` subfolder to the zip root, i.e.
       `Sofabound/Sofabound: Sofabound` (the packager copies the checkout into the `package-as`
       folder, so the subfolder path is prefixed by it). Check the BigWigs packager README/wiki for
       the pinned version if reachable; if it can't be checked, say so in the Record (AC17 checks
       the real zip).
     - `ignore:` every non-addon path: `tests`, `docs`, `.claude`, `.github`, `CLAUDE.md`,
       `CLAUDE.local.md`, `.luacheckrc`, `.busted`, `README.md`, `.gitignore`, `.DS_Store`,
       `*.DS_Store` patterns if supported, and `.pkgmeta` itself if not ignored by default. Decide
       whether `LICENSE` and `CHANGELOG.md` ship inside the zip (fine either way; say which). The
       result must be exactly one `Sofabound/` folder at the zip root with `Sofabound.toc` inside.
     - `manual-changelog:` with `filename: CHANGELOG.md` and `markup-type: markdown`.
  2. `.github/workflows/release.yml`:
     - `on: push: tags: [ "v*" ]` only (no `branches`, `pull_request`, `pull_request_target`,
       `workflow_dispatch` unless the user asks).
     - `permissions: contents: write` (for the GitHub release), nothing broader.
     - Steps: `actions/checkout` with `fetch-depth: 0` (the packager reads tags/history), then
       `BigWigsMods/packager@<exact tag>` pinned to one release **≥ v2.7.0** (an exact tag like
       `v2.7.0` or newer, or a full commit SHA with the tag in a comment; not `@master`, `@v2`).
       Pick the newest release the coder can confirm; record which and how it was confirmed.
     - `env: CF_API_KEY: ${{ secrets.CF_API_KEY }}` and
       `GITHUB_OAUTH: ${{ secrets.GITHUB_TOKEN }}`. No other secrets, no literal tokens, no project
       ID (the packager reads it from the TOC's `X-Curse-Project-ID`).
     - No `-g`/game-version override (the packager maps interface `16???` to Forever); add a
       comment noting the spec's fallback (`args: -g 1.60.1`) for AC17.
     - Release type follows the tag (`v0.8.0` release, `-beta1` beta, `-alpha1` alpha), the
       packager's default; no extra config.
  3. `tests/release_build_spec.lua` (plain text checks, no YAML parser): `.pkgmeta` has
     `package-as: Sofabound`, the move-folders line, an ignore entry for each of `tests`, `docs`,
     `.claude`, `.github`, `CLAUDE.md`, `.luacheckrc`, `.busted`, `README.md`, and
     `CHANGELOG.md` with `markdown`; the workflow has a `tags:` trigger with `v*`, no
     `pull_request` / `branches:` trigger, `BigWigsMods/packager@` followed by a version ≥ 2.7.0 (parse
     `vX.Y.Z`) or a 40-hex SHA, `secrets.CF_API_KEY`, and no token-like literal (e.g. no 32+
     character hex/base64 run outside a SHA pin, no `ghp_`).
- Acceptance: AC11, AC12 (unit tests plus reading); AC2 for `.pkgmeta` and `.github/`. AC17
  (manual, after merge, author): push `v0.8.0-alpha1`; the zip's root is a single `Sofabound/`
  folder with no tests/docs; with the ID and secret set it uploads to CurseForge as an alpha for
  World of Warcraft: Forever (fallback: `-g 1.60.1`). Without the secret, the packager builds the
  zip and the GitHub release and skips CurseForge.
- Tests: tests/release_build_spec.lua as above.
- Sensitive: no (tooling, per the planner rules). The workflow handles the `CF_API_KEY` secret; the
  orchestrator may choose to add a security review for it (trigger scope, permissions, pinning,
  secret exposure).
- Status: done
- Record:
  - Completed: 2026-11-29
  - Files: .pkgmeta (new), .github/workflows/release.yml (new), tests/release_build_spec.lua (new)
  - Review rounds: 1 (approved first round; reviewer checked move-folders/ignore behavior against packager release.sh v2.7.0, the latest release)
  - Coder model: sonnet
  - Security: PASS (added because the workflow handles CF_API_KEY; lows: packager pinned by tag not SHA, actions/checkout@v4 major pin, no persist-credentials: false)
  - Tests: release_build_spec.lua added (8), luacheck clean, busted 1953 passing, 0 pending
  - Open nits: CF_API_KEY/GITHUB_OAUTH env names are deprecated in packager v2.7.0 (CF_API_TOKEN/GH_API_TOKEN preferred; still work); .pkgmeta LICENSE comment inaccurate (ships because not ignored, not via license-output); dot-prefixed ignore entries are redundant; HasLine in release_build_spec.lua assumes 2-space indent
  - Unverified: real zip layout and CurseForge Forever version mapping (AC17, needs a pushed tag)

## After merge (not tasks)
- AC17: the author pushes a test tag (see T5).
- AC18: the GitHub repository rename (`gh repo rename Sofabound`) runs only on the author's explicit
  go-ahead at that moment; then `git remote set-url origin <new URL>` and `git fetch`. The author
  adds the `CF_API_KEY` secret. The local checkout folder is not renamed.

## Acceptance criteria map
- AC1: T1 (folder, title, SavedVariables), T2 (X-License, X-Curse-Project-ID, Category), release step
  (`## Version: 0.8.0`) · AC2: T1 (Sofabound/, tests/, .luacheckrc), T2 (unit test), T3 (CLAUDE.md,
  .claude/), T4 (README.md), T5 (.pkgmeta, .github/) · AC3: T1, T2 (unit test) · AC4: T1, T2 ·
  AC5: T1, T2 · AC6: T1, T2 · AC7: T1, T2 · AC8: every task · AC9: T4 · AC10: T4 · AC11: T5 ·
  AC12: T5 · AC13: release step (fixed text, see "Release step") · AC14: T3 · AC15, AC16 (manual):
  test-plan notes in T1 (addon-tester) · AC17 (manual): T5 notes, after merge · AC18 (manual):
  after merge, main session on the author's go-ahead.

## Gaps
None. AC13 and the version part of AC1 go to the release step (they must land together for
`tests/release_spec.lua`); AC17 and AC18 are post-merge manual steps by design of the spec.

## Questions for the user (all answered 2026-11-28)
Answers: 1) `## Category: Controller` (T2 adds it and its test). 2) README links only
`https://www.curseforge.com/wow/addons/sofabound` (not live yet, under review); no GitHub link.
3) Old-folder note in the CHANGELOG only; AC2 stays strict; CLAUDE.md uses the wording planned in T3.

1. **`## Category` value.** The field exists on Forever (`Blizzard_AddOnList/AddonList.lua:456`
   groups the AddOns list into a tree by it; Blizzard's own `Blizzard_AccountSaveUI` uses
   `Character Utils`). It's free text. Which value? Suggestions: `Controller`, `Gamepad`,
   `Interface Enhancements`. If there is no answer when T2 starts, T2 leaves the line out.
2. **README links.** Plan: link only the CurseForge project page (no GitHub link, since its URL
   contains the GitHub username). What is the CurseForge page URL (or slug) to use, or should the
   README have no links at all for now?
3. **Old-folder note vs AC2.** The spec's edge case says the README (and CLAUDE.md's installing
   rule) should tell people to delete the old `Couchcraft/` folder, but AC2 forbids the old name in
   `README.md` and `CLAUDE.md`. Plan: the CHANGELOG 0.8.0 entry carries that note (AC13), the README
   says nothing about the old name, and CLAUDE.md says "delete any older copy of this addon under
   its former folder name" without naming it. OK, or should AC2 allow the old name in one sentence of
   the README / CLAUDE.md?


## T6: Add the addon icon (amendment)
- Spec: AC19 (amendment 2026-11-29)
- Depends on: T1, T2
- Files: Sofabound/Sofabound.toc (edit), Sofabound/Media/Icon.tga (new, supplied by the author,
  already decompressed by the orchestrator), tests/static_spec.lua (edit)
- Do: add `## IconTexture: Interface\AddOns\Sofabound\Media\Icon` to the TOC metadata block. Add a
  static test: the TOC's IconTexture is that value, the path (backslashes → `/`, `Interface/AddOns/`
  stripped, `.tga` appended) exists in the repo, and its TGA header says image type 2
  (uncompressed true-color), 64×64, 32 bits per pixel, 8 alpha bits.
- Tests: the static test above.
- Sensitive: no (metadata and a texture; no code)
- Status: done
- Record:
  - Completed: 2026-11-29
  - Files: Sofabound/Sofabound.toc (edit), Sofabound/Media/Icon.tga (new; author's 64×64 icon, RLE decompressed losslessly by the orchestrator), tests/static_spec.lua (edit)
  - Review rounds: 1 (approved first round)
  - Coder model: sonnet
  - Security: not required (metadata and a texture)
  - Tests: 2 static tests (IconTexture value; TGA header type 2, 64×64, 32 bpp, 8 alpha bits), luacheck clean, busted 1955 passing, 0 pending
  - Open nits: static_spec.lua:476 crashes on nil instead of a clear message if IconTexture goes missing; :478 could assert exact file size
  - Unverified: icon renders in the in-game AddOns list (AC19 manual)
