# 019: Rename to Sofabound and prepare the CurseForge release

Status: Built
Client: 16001
Version bump: minor (0.7.5 → 0.8.0)

## Goal
Publish the addon on CurseForge under its public name, **Sofabound**, with an MIT license and a
tag-triggered release build, so players can install it from the CurseForge app.

## User stories
- As a player, I find "Sofabound" on CurseForge, install it, and it shows up as Sofabound in the
  AddOns list, the Options → AddOns page and chat.
- As a player, I type `/sofabound` or `/sofa` to use every command that `/couchcraft` and `/cc`
  used to run.
- As the author, I push a tag like `v0.8.0` and a GitHub Action builds a clean `Sofabound` zip
  and uploads it to CurseForge with the changelog.

## Behavior

### Rename (clean break)
Every live reference to Couchcraft becomes Sofabound. Nothing is migrated: nobody else has the
addon yet, so the author recreates their rings by hand.

| Today | After |
|---|---|
| Folder `Couchcraft/`, `Couchcraft.toc` | `Sofabound/`, `Sofabound.toc` |
| TOC `## Title: Couchcraft`, `## Notes` | `## Title: Sofabound`, notes describing the addon (no "Couchcraft") |
| `/couchcraft`, `/cc` | `/sofabound`, `/sofa` |
| `SLASH_COUCHCRAFT1/2`, `SlashCmdList.COUCHCRAFT` | `SLASH_SOFABOUND1/2`, `SlashCmdList.SOFABOUND` |
| `CouchcraftDB`, `CouchcraftCharDB` | `SofaboundDB`, `SofaboundCharDB` |
| Chat prefix `Couchcraft:` (`ns.NAME_COLORED`, same color) | `Sofabound:` |
| Options → AddOns page "Couchcraft" | "Sofabound" |
| Settings variables `COUCHCRAFT_*` | `SOFABOUND_*` |
| Global frame names `Couchcraft*` (rings, editor, tab indicators, AH footer, …) | `Sofabound*`, same suffixes |
| Ring macro name `CC Ring <ID>`, body `/click CouchcraftRing<ID>` | `SB Ring <ID>`, `/click SofaboundRing<ID>` |
| Help and usage text `/cc ring …` | `/sofa ring …` |
| Test env var `COUCHCRAFT_BLIZZARD_UI` | `SOFABOUND_BLIZZARD_UI` |

- The help list's "/couchcraft works too." line becomes "/sofabound works too."
- `SB Ring <ID>` is 16 characters at the longest ID (8), within WoW's macro-name limit.
- Code that recognizes ring macros by name (e.g. `RingBarActions.RingIDFromMacroName`) only
  recognizes `SB Ring <ID>`. Old `CC Ring` macros are ordinary macros to the new addon.
- The old SavedVariables are not declared in the TOC, so their data is ignored (it stays in the
  WTF folder untouched).

Also renamed (live tooling and docs):
- `CLAUDE.md` (title, layout, commands, globals convention: frame names start with `Sofabound`,
  env var, install path `Interface/AddOns/Sofabound/`), `.luacheckrc`, `.busted` if it names the
  folder, `tests/` (including `wow_stubs.lua` and `static_spec.lua`), `.claude/agents/*.md`,
  `.claude/skills/*/SKILL.md`.

Left as history (not renamed): `docs/specs/`, `docs/tasks/`, `docs/test-plans/` for specs
001–018, and CHANGELOG entries before 0.8.0.

### Release files
1. **`LICENSE`** at the repo root: standard MIT text, copyright line "Copyright (c) 2026
   KeeganStudios".
2. **`README.md`** at the repo root: what Sofabound does (controller tab cycling with bumpers,
   AH buy confirmation, controller item rings and the ring editor), install (CurseForge app or
   manual copy of `Sofabound/`), the command list, a short controller tips section, the MIT
   license line, and a note that it targets World of Warcraft: Forever. Written to double as the
   CurseForge project description. No personal info (see Open questions on links).
3. **TOC metadata** added to `Sofabound.toc`:
   - `## X-License: MIT`
   - `## X-Curse-Project-ID: 1838909` — public (shown on the project page and in CurseForge's
     API), so it's safe to commit; only the `CF_API_KEY` token is secret.
   - `## Category: Controller` — confirmed on Forever (`Blizzard_AddOnList/AddonList.lua` groups
     the AddOns list by it).
4. **`.pkgmeta`** for the BigWigs packager:
   - `package-as: Sofabound`
   - Moves the `Sofabound/` subfolder to the zip root (`move-folders`) so the zip contains exactly
     one `Sofabound/` folder with the TOC inside.
   - `ignore`s everything that isn't the addon: `tests`, `docs`, `.claude`, `.github`,
     `CLAUDE.md`, `.luacheckrc`, `.busted`, `README.md`, etc.
   - `manual-changelog: CHANGELOG.md` (markdown) so CurseForge shows the changelog.
5. **`.github/workflows/release.yml`**:
   - Runs only on pushed tags matching `v*` (never on branch pushes or PRs).
   - Uses `BigWigsMods/packager` pinned to an exact release, **v2.7.0 or later** (Forever
     support arrived in v2.6.0: `## Interface: 16???` maps to game type `forever`, so no
     game-version override is needed). `CF_API_KEY` comes from repository secrets and
     `GITHUB_OAUTH` from the built-in token (also creates a GitHub release with the zip).
   - Tag naming decides release type the packager's usual way: `v0.8.0` → release,
     `v0.8.0-beta1` → beta, `v0.8.0-alpha1` → alpha.
   - No secrets or IDs written into the repo.
6. **CHANGELOG.md** gets a `0.8.0` entry that leads with the name change, since CurseForge shows
   this text on the release:
   - First bullet, bold: **Couchcraft is now Sofabound.** Commands are `/sofabound` and `/sofa`
     (`/couchcraft` and `/cc` are gone).
   - A short "If you used Couchcraft" list: delete the old `Couchcraft` folder from
     `Interface/AddOns`, rings and settings start fresh (old ones aren't carried over), and delete
     old `CC Ring` macros by hand; ring macros are now called `SB Ring <ID>`.
   - Then: now on CurseForge under the MIT license.

### GitHub repository rename (after merge)
The GitHub repository is renamed from `Couchcraft` to `Sofabound` as part of this release, after
spec 019 is merged and before the first tag is pushed:
- Renamed with `gh repo rename Sofabound` (or the repo's Settings page). Claude runs it only on the
  author's explicit go-ahead at that moment, since it's an outward-facing change.
- The local `origin` remote URL is updated to the new name (`git remote set-url`). GitHub
  redirects the old URL, so nothing breaks in between.
- The `CF_API_KEY` secret is added to the renamed repo by the author (secrets survive a rename).
- The local checkout folder (`KeeganStudios.Couchcraft`) is **not** renamed in this spec: Claude's
  project memory is keyed to that path, so moving it is a separate, deliberate step.

## Data & SavedVariables
- New: `SofaboundDB` (account), `SofaboundCharDB` (per character), same defaults and merge on
  `ADDON_LOADED` as today.
- No migration from `CouchcraftDB` / `CouchcraftCharDB` (author's choice: clean break).

## Events / APIs involved
- No new game APIs. Same events and APIs as today under new names.
- `## X-License`, `## X-Curse-Project-ID` are packager/CurseForge metadata; the client ignores
  unknown `X-` fields.
- `## Category` is read by Forever's AddOns list (`Blizzard_AddOnList/AddonList.lua`), which
  groups addons by it. Free text.

## Combat & taint considerations
Unchanged. Renaming globals must keep every rule in CLAUDE.md: frame names stay global only where
a WoW API needs them, and they all start with `Sofabound`. Nothing new touches Blizzard frames.

## Addon communication
None.

## Edge cases
- **Both addons installed** (old `Couchcraft/` still in AddOns): they'd both load and fight over
  the gamepad. The changelog tells the author to delete the old `Couchcraft/` folder (README and
  CLAUDE.md don't name it, per AC2; CLAUDE.md says to delete any older copy under its former
  folder name).
  The installing rule in CLAUDE.md now deletes/copies `Sofabound/`; the old folder must be deleted
  once by hand.
- **Old ring macros on action bars**: they `/click` a button that no longer exists and do nothing.
  Documented in the changelog; no code handles them.
- **`/cc` typed after the update**: runs Blizzard's own `/cc` (Click Cast Bindings), which the old
  alias had hidden. Not aliased. (Corrected 2026-11-29 after the in-game test; the first draft said
  "unknown command".)
- **`/sofa` taken by another addon**: last one loaded wins, as with any alias; `/sofabound` always
  works.
- **Tag pushed without project ID or secret**: packager builds the zip and the GitHub release,
  skips CurseForge.

## Out of scope
- Migrating old saved data or rewriting old macros.
- Renaming the local checkout folder (the Claude memory folder is keyed to its path).
- Rewriting past specs, tasks, test plans or older changelog entries.
- Localization, screenshots, CurseForge page art. (The addon icon was added by the amendment
  below.)
- Wago / WoWInterface uploads.
- Packager keyword substitution (`@project-version@`); the TOC version stays hand-edited.
- Actually pushing a tag or uploading (author does this after merge).

## Acceptance criteria
- [x] AC1: The repo has `Sofabound/Sofabound.toc` and no `Couchcraft/` folder; the TOC has
  `## Title: Sofabound`, `## Version: 0.8.0`, `## SavedVariables: SofaboundDB`,
  `## SavedVariablesPerCharacter: SofaboundCharDB`, `## X-License: MIT` and an
  `## X-Curse-Project-ID: 1838909`.
- [x] AC2: A case-insensitive search for `couchcraft` finds no match in `Sofabound/`, `tests/`,
  `.luacheckrc`, `.busted`, `.pkgmeta`, `.github/`, `README.md`, `CLAUDE.md` or `.claude/`
  (the 0.8.0 changelog entry and docs for specs 001–018 may mention it). A unit test (in
  `static_spec.lua`) checks this for `Sofabound/` and `tests/`.
- [x] AC3: A search for `/cc` and `"CC Ring` finds no match in `Sofabound/` or `tests/`.
- [x] AC4: Unit test: loading the addon registers `SLASH_SOFABOUND1 = "/sofabound"`,
  `SLASH_SOFABOUND2 = "/sofa"`, and `SlashCmdList.SOFABOUND` runs the command handler; `help` output
  says "/sofabound works too." and uses the `Sofabound:` prefix.
- [x] AC5: Unit test: after `ADDON_LOADED`, `SofaboundDB` and `SofaboundCharDB` hold the merged
  defaults; `CouchcraftDB` is not read or written.
- [x] AC6: Unit test: a new ring's macro is named `SB Ring <ID>` with body `/click SofaboundRing<ID>`;
  an 8-character ID gives a 16-character name; `RingIDFromMacroName("SB Ring Food")` returns the ID
  and `"CC Ring Food"` returns nil.
- [x] AC7: Unit test: the settings category is named "Sofabound" and every registered variable
  matches `^SOFABOUND_[%w_]+$`.
- [x] AC8: Lint (`luacheck Sofabound tests`) is clean, busted passes with the Blizzard export
  (env var `SOFABOUND_BLIZZARD_UI` or the default path) and reports 0 pending.
- [x] AC9: `LICENSE` contains the MIT license with "Copyright (c) 2026 KeeganStudios".
- [x] AC10: `README.md` exists, names Sofabound, lists the `/sofabound`/`/sofa` commands that the
  help list shows, and contains no usernames, email addresses or home-folder paths.
- [x] AC11: `.pkgmeta` has `package-as: Sofabound`, moves `Sofabound/` to the zip root, ignores
  every non-addon path (tests, docs, .claude, .github, CLAUDE.md, lint/test config, README) and
  sets `manual-changelog` to `CHANGELOG.md`.
- [x] AC12: `.github/workflows/release.yml` triggers only on `v*` tags, uses `BigWigsMods/packager`
  pinned to an exact version ≥ v2.7.0, reads `CF_API_KEY` from secrets and contains no literal
  tokens.
- [x] AC13: CHANGELOG.md has a 0.8.0 entry whose first bullet, in bold, says Couchcraft is now
  Sofabound and names the new commands; it also covers the fresh start (old rings not kept, delete
  old `CC Ring` macros and the old `Couchcraft` folder, macros now `SB Ring <ID>`) and the
  CurseForge/MIT release.
- [x] AC14: CLAUDE.md, `.claude/agents/*.md` and `.claude/skills/*/SKILL.md` refer to Sofabound,
  the `Sofabound/` folder, `Sofabound*` frame names and `SOFABOUND_BLIZZARD_UI`.
- [x] AC15 (in game): with only `Sofabound/` installed, the AddOns list shows "Sofabound", login
  prints the `Sofabound:` version line, `/sofa help` and `/sofabound help` list the commands,
  Options → AddOns shows a "Sofabound" page, and no Lua errors appear.
- [x] AC16 (in game): `/sofa rings` opens the editor; create a ring, place it on the action bar,
  open it with a tap and use a slice; the macro is named `SB Ring <ID>`; bumper tab cycling and AH
  buy confirmation still work; no "Interface action failed" / ADDON_ACTION_BLOCKED.
- [ ] AC17 (manual, after merge, author): pushing a test tag (e.g. `v0.8.0-alpha1`) builds a zip
  whose root is a single `Sofabound/` folder with no tests/docs, and (with ID + secret set) uploads
  it to CurseForge as an alpha, listed under World of Warcraft: Forever.
- [ ] AC18 (manual, after merge): the GitHub repository is named `Sofabound`, the local `origin`
  remote points at the new name, and `git fetch` works.
- [x] AC19 (amendment 2026-11-29): the TOC has `## IconTexture: Interface\AddOns\Sofabound\Media\Icon`
  and `Sofabound/Media/Icon.tga` exists as an uncompressed 32-bit 64×64 TGA. Unit test checks both.
  In game, the AddOns list shows the controller icon next to "Sofabound" instead of the `?`.

## Amendment (2026-11-29): addon icon
The AddOns list showed the default `?` because the TOC had no icon. The author supplied a 64×64
icon (orange cushioned controller). It lives in `Sofabound/Media/`, the folder for every asset the
game loads; source art stays outside the repo. It was converted from RLE to uncompressed TGA
(lossless) to avoid relying on RLE support in the client. Blizzard's `AddonList.lua:390-398`
reads `IconTexture` (or `IconAtlas`) and falls back to the question mark.

## Open questions
- ~~CurseForge project ID~~ Resolved: 1838909.
- ~~Packager support for Forever~~ Resolved: CurseForge lists World of Warcraft: Forever, and the
  packager (v2.6.0+) maps interface `16???` to game type `forever`. If AC17 still picks the wrong
  version, the fallback is the packager's `-g 1.60.1` argument in the workflow.
- ~~`## Category`~~ Resolved: field confirmed on Forever; value `Controller`.
- ~~README links~~ Resolved: link only the CurseForge page,
  `https://www.curseforge.com/wow/addons/sofabound` (not live yet; under review). No GitHub link.
- ~~Ordering~~ Resolved: spec 018 is merged into main.
- ~~Old folder name in README/CLAUDE.md~~ Resolved: AC2 stays strict; only the CHANGELOG names
  the old folder.
