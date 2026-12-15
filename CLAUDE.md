# Sofabound

A World of Warcraft addon, written in Lua 5.1 (the WoW client's embedded Lua).

## Target client

- Client: **World of Warcraft: Forever** (Blizzard, launched 2026-11-04; original Azeroth, level 60)
- Interface version: **16001** (client 1.60.1). Confirm in game: `/dump select(4, GetBuildInfo())`
- Internal game type "Camelot". TOC suffix `_Camelot.toc` (alias `_Forever.toc`) if we ever ship multi-client.
- AddOns folder (macOS default install): `/Applications/World of Warcraft/_forever_/Interface/AddOns/`

Forever is built on the **modern Mainline (Midnight 12.x) client**, not Classic Era (11509).
Use modern-client APIs and docs, not Classic/vanilla addon guides.

### Hard client rules
Each was learned in game. The evidence, limits and untested cases are in `docs/client-facts.md`, grouped
by topic. **Before designing, writing or reviewing anything that touches one of its topics, read that
section**: these lines are only the traps that cost the most.

Topics: errors and taint signals; secure snippets, bindings and state drivers; gamepad sticks;
right-stick direction keys; gamepad buttons and action bar; options page and Blizzard menus; window art and focus; smart
navigation; auction house; mounts and emotes; items, gear and keys.

- **Sticks:** never set an `OnGamePadStick` handler: any handler stops the player walking. Hold the
  camera only through `CameraHold`.
- **Buttons:** never set an `OnGamePadButtonDown` handler: it blocks jump and abilities.
- **Right-stick keys:** keep `GamePadStickAxisButtons` at "1" only while needed (it closes Blizzard's
  spell flyout), and bind each `PADRSTICK*` key to its own button or releases get lost.
- **Edit frame:** never call, hook or name `GamepadActionBarEditFrame`: it taints.
- **Blizzard menus:** never open one from addon code (e.g. `OpenMenu()`). Move the cursor to the button
  and let the player press A.
- **Options page:** no `Settings.CreateDropdown`: it gives blocked-action messages.
- **Scrolling:** never scroll a Blizzard ScrollBox from addon code: the D-pad cursor gets stuck.
- **State drivers:** give unit conditions an explicit `@unit`: a bare `[dead]` checks the target.
- **Snippets:** pass numbers or strings, never frame handles: they arrive as nil, silently.
- **Auction House:** never write into Blizzard's quantity boxes from addon code, by any method: it taints.
- **Mounts:** don't cast them from a secure button: it isn't reliable.
- **Items:** a missing name means not loaded yet. Keys have a hidden item spell, so check the class.
- **Taint checks:** don't rely on `taintLog`. "Interface action failed" shows once per load and can
  come with no event, so `/reload` before each try.

## Unproven client behavior

The stubs can't show how the real client behaves. In spec 023, two of the problems found in the
in-game test came from client behavior nobody had tested before the build: a Settings dropdown
caused blocked-action messages, and the stick handler stopped the player walking. So
**test risky behavior in game before building anything that depends on it.**

- **What counts:** anything the design needs that isn't in `docs/client-facts.md`, especially taint,
  controller input, secure frames and snippets, combat limits, and using Blizzard templates,
  settings controls or helpers in a new way. Reading the Blizzard export or passing unit tests
  doesn't prove it. Check that the confirmed case really matches: the same API, kind of frame, and
  combat state. Ordinary API use that's already confirmed doesn't need a test.
- **How to test:** make the smallest throwaway test: a chat command, or a small `SofaboundProbe`
  addon outside the repo. Write down the steps, what would count as a pass or fail, and how to remove
  it. Install it only when the user asks. Never commit it or put it in `Sofabound/`. Offer to
  remove it once the result is recorded.
- **Result:** record it in the spec, and add facts other specs will need to
  `docs/client-facts.md` (its top says how). If it fails, change the design. Only the user can accept an untested risk: record it with the date.
- **Found during a build or fix:** stop anything that depends on it and write the test. Other work
  can continue. Don't leave it for the final in-game test.

## Sensitive info

The repo goes to GitHub. Never commit anything that identifies the user or grants access:
usernames or home-folder paths (`/Users/<name>/...`), email addresses, account or character
names, Battle.net details, tokens, keys, or passwords. Standard install paths like the one
above are fine. If something sensitive is needed locally, put it in `CLAUDE.local.md`
(gitignored) and refer to it from committed files.

## Installing

Installing the addon for an in-game test:
- Only when the user asks.
- **Delete** the installed `Sofabound/` folder, then copy the repo's `Sofabound/` in.
  Never copy over it: files removed from the repo would linger and still load.
- Copy only the `Sofabound/` folder, not `tests/`, `docs/` or anything else.
- Also delete any older copy of this addon under its former folder name, so it does not load alongside.

### API notes (from beta-era fan guides, unverified — re-check if something fails)
- Use `C_` namespaces: `C_Spell.GetSpellInfo`, `C_Item.GetItemInfo`, etc. Old globals like
  `GetSpellInfo` / `GetItemInfo` are reported missing.
- `C_` data can return nil until cached: request it and wait for the load event.
- **Secret values**: some unit data (e.g. `UnitHealth`, sometimes names) is returned as a
  "secret" that addons can't do math/comparisons on. Guard with `issecretvalue()`; pass
  secrets straight to widgets (e.g. `StatusBar:SetValue`).
- **Combat log is restricted**: `COMBAT_LOG_EVENT_UNFILTERED` / `CombatLogGetCurrentEventInfo`
  reported unavailable. Don't design features that depend on it.
- Addon messages to other players are blocked inside instances; GUIDs are obfuscated.
- Don't branch on `WOW_PROJECT_ID` alone (value changed between builds).
- Lua 5.1 sandbox: no `require`, `dofile`, `loadfile`, `io`, `os`, `goto`, bitwise operators (use `bit.*`).
- Protected/secure frame changes must wait until out of combat; `pcall` doesn't help.

If an API's existence on Forever is uncertain, say so in the spec/task rather than guessing.

### Blizzard UI source (reference)
Blizzard's own interface code for Forever is exported at
`/Applications/World of Warcraft/_forever_/BlizzardInterfaceCode/Interface/AddOns/`
(via the console command `ExportInterfaceFiles code` at the login screen). Read it to
confirm frame names, mixins and behavior instead of guessing. Forever-specific overrides
live in each addon's `Camelot/` folder. It's reference only: **never copy Blizzard code
into this repo.** Re-export after game patches.

## README

- Each version gets a `## New in X.Y.Z` section near the top of `README.md`, newest first, written
  in the style already there. Specs that share a version each add a line to the same section.
- Also work new features into "What it does" and "Controller tips", so the README still describes
  them once their "New in" section is gone.
- Keep only the **3 most recent** "New in" sections. Adding a 4th removes the oldest. Before
  removing it, move anything still useful into "What it does" or the tips. Old notes stay in
  `CHANGELOG.md`.
- The CurseForge description isn't updated by the release (`.pkgmeta` ignores `README.md`): tell the
  user to paste README changes there by hand.

## Layout

```
Sofabound/            addon folder (copied into Interface/AddOns/)
  Sofabound.toc       metadata + file load order + SavedVariables
  *.lua
tests/                 busted unit tests; wow_stubs.lua fakes the WoW API
docs/specs/            NNN-slug.md   requirements (from /spec)
docs/tasks/            NNN-slug.md   task index and statuses (from task-planner or /spec)
                       NNN-slug/     one file per task or fix, plus its record
                       (specs up to 023 have one file for everything: leave them as they are)
docs/test-plans/       NNN-slug.md   manual in-game checklists and results
docs/client-facts.md   what the client was seen to do in game, by topic
.claude/workflow/      rules shared by the skills: review loop, sessions and handoffs
.claude/scripts/       check.sh (lint + tests), snapshot.sh (ID for the current files)
.run-state/            where the current run is up to (gitignored, stays on this computer)
```

## Pipeline

The main session orchestrates; subagents can't call each other or talk to the user.
`/spec` covers step 1 (and step 2 for small specs), `/build-ticket NNN` runs steps 2–4, and `/fix-results NNN <results>` fixes
what the in-game test finds. The last two run unattended where they can, and start worker sessions for
larger runs (add `attended` to turn that off). The details are in `.claude/workflow/review-rules.md` and
`.claude/workflow/sessions.md`. Read those only when running a skill that uses them.

**Cost rules:**
- **Test risky client behavior first** (see "Unproven client behavior").
- Start a **new Claude session for each spec** and for each set of in-game results. All state lives in files.
  - A spec with **up to 3 tasks**, or **one** in-game issue (or related group), is done by the session that
    runs the skill. Larger specs use worker sessions, and separate issues get one each.
  - During builds, switch sessions between tasks above about 150k tokens, unless only release and verify are left.
- **Don't return to a large session after a long break** (about an hour): its whole context gets
  cached again. Save the next step before a known wait, then continue in a new session.
- Use **new agents for each task**. Within a task, resume one only if it stopped less than 5 minutes
  ago or is known to be under about 80k tokens. Otherwise use a new agent of the same type, on the
  model that round calls for.
- **Limit test-only rounds:** once the addon code is approved, one fix pass and one targeted check.
  Continue only for a realistic bug or a specific safety rule the tests miss. **Any change under
  `Sofabound/` gets a full re-review**, except the release step's version edit.
- **Size tasks by how much agents must load**, aiming for under about 200k tokens each. Start agents
  with the sections they need, but let them read more.
- Run the full checks with `.claude/scripts/check.sh`: a short summary when everything passes, and
  the full log when it doesn't.
- Save cost with less repeated work, **not weaker models or reviews**.
- **Security review on `Sensitive: yes` tasks, and whenever something security-relevant is found.**
  **Design review on `UI: yes` tasks.** Everything gets a code review.
- Coders check test stubs against the Blizzard export before handing in.

1. **/spec** (skill, main session) — interviews the user, writes `docs/specs/NNN-*.md`, and has
   risky client behavior tested before approval. For a **major UI change** (new or reworked window,
   frame, ring art, picker, options control, footer or focus behavior) it first runs
   **ui-designer** (consult) to write the spec's `## Design` section in Blizzard's Forever style,
   so anything the design adds is in the in-game tests.
2. **task-planner** — spec → a task index and one file per task. For 1 or 2 tasks, `/spec` writes
   these itself after approval, by the planner's rules. The planner still does specs with 3 or more tasks, a major
   UI change or a new secure flow, or when the `/spec` session is above about 150k tokens.
3. For each task, one at a time in dependency order:
   1. **lua-coder** — implements the task + unit tests.
   2. **code-reviewer** (always), **security-reviewer** (`Sensitive: yes` tasks, or if
      something security-relevant is found) and **ui-designer** (review, `UI: yes` tasks): run in
      parallel, read-only, new agents per task.
   3. If any reviewer requests changes → back to **lua-coder** with the findings. At most 3 review rounds
      in total, then the task is blocked and needs the user.
4. **addon-tester** — verifies the whole spec's acceptance criteria, writes the manual
   in-game test plan.
5. User runs the manual test plan in game and reports **all the results together** with
   `/fix-results NNN <results>`, in a new session.

## Branches

Never build on `main`. Lowercase, hyphen-separated: `<prefix>/<short-name>`.

| Prefix | Use for | Example |
|---|---|---|
| `spec/` | anything built from a spec — use the spec file's name exactly | `spec/001-bag-sorter` |
| `chore/` | setup, tooling, config, agent/skill changes | `chore/luacheck-rules` |
| `fix/` | a bug fix too small for a spec | `fix/slash-help-sorting` |
| `docs/` | documentation only | `docs/install-guide` |
| `refactor/` | restructuring with no behavior change | `refactor/event-dispatch` |
| `wip/` | unfinished work a run set aside; never merged as is | `wip/024-t3` |

## Commits

- Commit or push only when the user asks, **except** at the points their skills define:
  - `/build-ticket` may commit to its own `spec/NNN-*` branch (task plan, each task that passes
    review, statuses, release, final verification).
  - `/fix-results` may commit in-game results, statuses, and each fix that passes review and all checks,
    to its `spec/NNN-*` or `fix/NNN-*` branch.
  - Either may commit a stopped item's unfinished changes to a new `wip/NNN-*` branch.
  - Neither ever commits to `main`, pushes, merges, or discards or stashes changes. They install the
    addon only when the user asks.
- Commit messages on those branches start with `[NNN]`, `[NNN Tn]` or `[NNN Fn]`, e.g.
  `[001 T2] Show welcome text on initial login`. Find a task's commit with
  `git log --grep '\[001 T2\]'`.
- Each completed task or fix gets a short **record** in its own file, e.g.
  `docs/tasks/024-slug/T2-record.md`, committed together with its code. The format is in
  `.claude/workflow/review-rules.md`.

## Conventions

- One addon namespace: `local addonName, ns = ...` at the top of every file. No other globals,
  except frame names that must be global for a WoW API to work (e.g. `SetOverrideBindingClick`
  targets buttons by name). Those must start with `Sofabound`
  (e.g. `SofaboundTabIndicators_AuctionHouseLeft`, spec 004).
- Never write into Blizzard's shared controller state (`GamepadMode` binding groups, the
  binding manager, Blizzard UI templates that do so). Taint there spreads to Blizzard's own
  controller UI (spec 004).
- Exception: Blizzard's **SecureHelper-wrapped** smart-navigation helpers may be called from
  addon code, **out of combat only**. These are `SmartNavigation` methods wrapped with
  `SecureHelper:WrapFunction` (e.g. `SetScrollFrameForFrame`) and `SmartNavigation_*` setters that
  write through `SecureHelper:SetSecureValue`. Check the wrapper in the export before using one.
  Whitelist each one used in `tests/static_spec.lua`'s smart-navigation check, which bans every
  other use. Still banned: unwrapped `SmartNavigation` methods (e.g. `SelectButton`), direct writes
  to its fields, `GamepadMode` binding groups, the binding manager, and unwrapped shared frames
  such as `GamepadScrollBarHint`.
- SavedVariables: `SofaboundDB` (account) / `SofaboundCharDB` (per character), defaults merged on `ADDON_LOADED`.
- **Comments:** only for what the code can't show: a client quirk, a safety rule, why the obvious way
  fails. 1–3 lines, file headers included. Don't describe what the code does, and leave out history
  ("spec 025 removed…"), test results and dates: point to the spec or `docs/client-facts.md` instead.
  Shorten older long comments only in code you're already changing, and keep any warning they hold.
- Pure logic in modules that don't call WoW APIs, so it's unit-testable.
- Modules hook in via `ns.OnInitialize(fn)`, `ns.RegisterEvent(event, fn)`,
  `ns.RegisterSlashCommand(name, fn, help)` and `ns.Print(msg)` (see `Sofabound/Core.lua`), plus
  `ns.OnBeforeMerge(fn)`, which runs on the raw `SofaboundDB` before defaults are merged, for one-time upgrades.

## Tooling

Installed in `~/.luarocks/bin` (not on PATH — use the full path), running on LuaJIT
(Lua 5.1-compatible; Homebrew no longer ships plain 5.1). Run from the repo root:

- Lint: `~/.luarocks/bin/luacheck Sofabound tests`
- Tests: `~/.luarocks/bin/busted` (add a file, e.g. `tests/ring_spec.lua`, to run only that one)
- **Both, before finishing anything:** `.claude/scripts/check.sh` (about 80 seconds). Exit 0 means
  verified, 1 means something failed, and 2 means everything passed but some tests are pending.

`.luacheckrc` whitelists the WoW globals the addon may read. A new API must be added
there deliberately; an unknown global is a lint error (catches typos and removed APIs).
`tests/wow_stubs.lua` fakes the client; `wow.LoadAddon()` loads files in TOC order and
`wow.FireEvent(...)` drives events. LuaJIT accepts some things the WoW client doesn't
(e.g. `goto`), so passing tests doesn't prove client compatibility.

Tests that need Blizzard's real gamepad components load them at test time from the local
Blizzard UI export (`wow.InstallGamepadUI()`). The folder comes from `SOFABOUND_BLIZZARD_UI`
or defaults to the standard install path above. Without the export those tests show as
**pending**, not failed. A task only counts as verified when busted runs with the
export and reports **0 pending**. Wrap only the tests that truly need the real components,
so pure-logic and "component missing" tests still run without it.
