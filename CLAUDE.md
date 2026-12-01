# Sofabound

A World of Warcraft addon, written in Lua 5.1 (the WoW client's embedded Lua).

## Target client

- Client: **World of Warcraft: Forever** (Blizzard, launched 2026-11-04; original Azeroth, level 60)
- Interface version: **16001** (client 1.60.1). Confirm in game: `/dump select(4, GetBuildInfo())`
- Internal game type "Camelot". TOC suffix `_Camelot.toc` (alias `_Forever.toc`) if we ever ship multi-client.

Forever is built on the **modern Mainline (Midnight 12.x) client**, not Classic Era (11509).
Use modern-client APIs and docs, not Classic/vanilla addon guides.

### Confirmed in game
- AddOns folder (macOS default install): `/Applications/World of Warcraft/_forever_/Interface/AddOns/`
- Font object `GameFontNormalHuge` exists (spec 001).
- `C_AddOns.GetAddOnMetadata(addonName, "Version")` reads the TOC version (spec 003).
- `PLAYER_ENTERING_WORLD(isInitialLogin, isReloadingUi)` args behave as on retail (specs 001, 003).
- Secure-click buttons + `SetOverrideBindingClick` on gamepad bumpers work for addons (spec 004).
- Blizzard Settings API (`Settings.RegisterVerticalLayoutCategory` etc.) works for an
  Options → AddOns page (spec 005).
- `/console taintLog 1` produced **no** `taint.log` in `_forever_/Logs/` in two test sessions
  (specs 004, 005). Don't rely on it. Use "no Interface action failed / ADDON_ACTION_BLOCKED,
  no Lua errors" as the in-game taint signal.
- Restricted snippets: a frame handle passed as any argument other than `self` (e.g. to
  `RunAttribute`, `SecureHandlerExecute`) arrives as **nil**, silently (`scrub`,
  `RestrictedExecution.lua:96`). Pass numbers/strings and look frames up via framerefs (spec 008).
- From a snippet: `GetGamePadState()` stick `x`/`y` are readable for aiming, and
  `SetBindingClick(true, "PAD2", …)` overrides Blizzard's gamepad B while set (spec 008).
- Mounts (2026-11-30, v0.9.0): casting a mount from a secure button isn't reliable. Summon Warhorse
  (mount 2923, spell 1279399), collected and usable, didn't summon from a ring with `type = "spell"`
  and either its spell ID or its name; why isn't known. Black Skeletal Horse (3038) did by name (its
  spell ID is untested). `C_MountJournal.SummonByID(2923)` summoned the Warhorse from chat, and from
  an insecure `PostClick` when a macro `/click` pressed the ring (whether there were errors wasn't
  reported). With the fix installed (no cast), `SummonByID` alone also dismounted out of combat;
  calling it in combat is untested. The global `Dismount()`, called in combat from the same
  `PostClick` (only for the mount with `isActive`), dismounted with no errors, first from a
  temporary hook, then with the finished fix (reported 2026-12-01). Jumping and abilities still
  worked in combat, and no blocked-action event was logged. So `isActive` can be read in combat.
- **Open:** going to Options > AddOns > Sofabound in combat gives "Interface action failed because
  of an AddOn", with or without a ring dismount first. None of the four `ADDON_ACTION_*` and
  `MACRO_ACTION_*` blocked/forbidden events was logged (2026-12-01). Stack traces showed that
  Blizzard's setup for both **checkbox and button** rows calls `SmartNavigation_*` setters, which
  `SecureHelper.lua` refuses in combat. Removing "Edit rings" alone won't stop it. No fix has been
  chosen, and how well the page works with the controller in combat is untested.
- "Interface action failed because of an AddOn" shows only **once per load** (export,
  `Blizzard_ChatFrameBase/Mainline/ChatFrameUtilOverrides.lua`), so not seeing it again proves
  nothing: `/reload` before each try. `SecureHelper.lua`, `SmartNavigation.lua` and
  `UIParentPanelManager.lua` print it **with no event**, so logging `ADDON_ACTION_BLOCKED` alone
  isn't enough.
- Blizzard's action bar shows the mount being ridden with a glowing icon that isn't greyed, in
  combat too. It matched `Interface\Icons\Spell_Nature_WispSplode` by eye (user's screenshot,
  2026-11-30), and the user says it looks right in the ring (2026-12-01); its ID is unconfirmed. In
  the export, Blizzard's button code gets its icon from `C_ActionBar.GetActionTexture`; what that
  returns for an active mount hasn't been printed.
- A macro `/click` on Blizzard's gamepad action bar fires once per tap with
  `ActionButtonUseKeyDown` = 1 (spec 008; the CVar off is untested).
- Gamepad sticks (2026-11-30, spec 023; replaces spec 008's AC17 result). Plain frames, out of
  combat unless it says otherwise:
  - `EnableGamePadStick(true)` with no handler blocks neither stick.
  - **Any** `OnGamePadStick` handler set by addon code blocks **both** sticks, whatever it returns
    (`true`, `false` or nothing), so you can't walk. `SetPropagateKeyboardInput(true)` doesn't help.
    Spec 008's test on 2026-11-27 held only the camera. Why that changed isn't known.
  - A frame made from Blizzard's `RadialWheelFrameTemplate`, with its own stick handler, blocks only
    the camera, in and out of combat. These tests ran the template's `OnLoad`, which adds the frame
    to `InputUtil`'s list. The addon skips that `OnLoad` (`CameraHold.xml`), which is untested in
    game. Only use the template through `CameraHold`, and only for spec 023's camera hold.
  - These don't hold the camera: camera speed CVars set to 0, `SetGamePadCursorControl(true)`, and
    override bindings on `PADRSTICKUP/DOWN/LEFT/RIGHT`.
- Gamepad buttons (2026-11-30, spec 023, out of combat): an addon `OnGamePadButtonDown` handler
  blocked jump and abilities even when it returned `true`, so never use one. Checking
  `IsKeyDown("PAD1")` and so on from `OnUpdate` noticed A, B, X, Y and the D-pad, also with LT held,
  and every button still worked.
- A Settings dropdown (`Settings.CreateDropdown`) on our options page: opening its list with A gave a
  failed-action message, and B then gave the blocked-action popup (2026-11-30, spec 023). Taint is
  likely, but the exact blocked call isn't confirmed. Don't use one there. Its arrows use the same
  dropdown.
- Calling `GamepadActionBarEditFrame:BindMacro` from addon code **taints** Blizzard's gamepad
  action bar edit frame (spec 011, AC15): placing worked, but Escape afterwards gave "blocked
  from an action only available to the Blizzard UI". Never call, hook or name that frame.
- `SmartNavigation:SetScrollFrameForFrame(AuctionHouseFrame, <list>.ScrollBox)` called from addon
  code out of combat (2026-11-29, spec 021 spike) turned on Blizzard's right-stick scrolling for
  the AH. The camera stayed still, the D-pad stayed in step, and buying and Escape were clean, with
  no taint. It is wrapped by `SecureHelper:WrapFunction`
  (`Blizzard_GamepadSmartNavigation/SecureHelper.lua`), which runs an insecure call securely out of
  combat and refuses it in combat ("Interface action failed").
- `SetScrollFrameForFrame(CommunitiesFrame, <chat>.MessageFrame)` (a ScrollingMessageFrame) from
  addon code out of combat scrolled guild chat with the right stick, D-pad in step, no taint
  (spec 022). Registering a plain ScrollFrame (guild info text, MOTD) is still untested in game.
- Scrolling a Blizzard ScrollBox from addon code (`SetScrollPercentage`) leaves smart navigation
  out of step: the D-pad cursor got stuck on a column header (spec 021, rev 1). Let Blizzard scroll.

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

## Layout

```
Sofabound/            addon folder (copied into Interface/AddOns/)
  Sofabound.toc       metadata + file load order + SavedVariables
  *.lua
tests/                 busted unit tests; wow_stubs.lua fakes the WoW API
docs/specs/            NNN-slug.md   requirements (from /spec)
docs/tasks/            NNN-slug.md   task breakdown (from task-planner)
docs/test-plans/       NNN-slug.md   manual in-game checklists (from addon-tester)
```

## Pipeline

The main session orchestrates; subagents can't call each other or talk to the user.
`/spec` covers step 1; `/build-ticket NNN` runs steps 2–4 automatically.

**Cost rules:**
- Start a **new Claude session for each spec**. All state lives in files.
- Use **fresh reviewer agents per task**; reuse a reviewer only for re-review rounds of the
  same task.
- **Security review only on `Sensitive: yes` tasks**. Everything gets a code review.
- Coders check test stubs against the Blizzard export before handing in.

1. **/spec** (skill, main session) — interviews the user, writes `docs/specs/NNN-*.md`.
2. **task-planner** — spec → `docs/tasks/NNN-*.md` with ordered tasks.
3. For each task, in dependency order:
   1. **lua-coder** — implements the task + unit tests.
   2. **code-reviewer** (always) and **security-reviewer** (only for `Sensitive: yes`
      tasks): run in parallel, read-only, fresh agents per task.
   3. If either requests changes → back to **lua-coder** with the findings. Max 3 loops,
      then stop and ask the user.
4. **addon-tester** — verifies the whole spec's acceptance criteria, writes the manual
   in-game test plan.
5. User runs the manual test plan in game and reports back.

## Branches

Never build on `main`. Lowercase, hyphen-separated: `<prefix>/<short-name>`.

| Prefix | Use for | Example |
|---|---|---|
| `spec/` | anything built from a spec — use the spec file's name exactly | `spec/001-bag-sorter` |
| `chore/` | setup, tooling, config, agent/skill changes | `chore/luacheck-rules` |
| `fix/` | a bug fix too small for a spec | `fix/slash-help-sorting` |
| `docs/` | documentation only | `docs/install-guide` |
| `refactor/` | restructuring with no behavior change | `refactor/event-dispatch` |

## Commits

- Commit or push only when the user asks, **except**: `/build-ticket` may commit to its own
  `spec/NNN-*` branch at the points its skill defines (task plan, each task that passes
  review, final verification). Never commit to `main`; never push.
- Spec-branch commit messages start with `[NNN]` or `[NNN Tn]`, e.g.
  `[001 T2] Show welcome text on initial login`. Find a task's commit with
  `git log --grep '\[001 T2\]'`.
- Each completed task gets a **Record** in its tasks file (date, files, review rounds and
  findings, security result, tests, open nits), committed together with the task's code.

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
- Pure logic in modules that don't call WoW APIs, so it's unit-testable.
- Modules hook in via `ns.OnInitialize(fn)`, `ns.RegisterEvent(event, fn)`,
  `ns.RegisterSlashCommand(name, fn, help)` and `ns.Print(msg)` (see `Sofabound/Core.lua`), plus
  `ns.OnBeforeMerge(fn)`, which runs on the raw `SofaboundDB` before defaults are merged, for one-time upgrades.

## Tooling

Installed in `~/.luarocks/bin` (not on PATH — use the full path), running on LuaJIT
(Lua 5.1-compatible; Homebrew no longer ships plain 5.1). Run from the repo root:

- Lint: `~/.luarocks/bin/luacheck Sofabound tests`
- Tests: `~/.luarocks/bin/busted`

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
