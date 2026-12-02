# Tasks for 026: Use a ring entry by flicking the right stick
Spec: docs/specs/026-right-stick-flick-to-use.md

| Task | Title | Depends on | Sensitive | Status |
|---|---|---|---|---|
| T1 | Add the flick option, keep GamePadStickAxisButtons on while flick is active, and set `flick-enabled` | none | yes | todo |
| T2 | Bind the stick directions while a ring is open, and use the aimed entry on release | T1 | yes | todo |
| T3 | Show the remembered aim while a direction is held, and add the 0.9.2 notes | T2 | yes | todo |

T1 adds the option, the "active" rule, the CVar handling and the header's `flick-enabled` attribute,
which nothing reads yet. With the CVar on and nothing bound, stick pushes only turn the camera
(probe), so the addon works as before. T2 adds the flick button and the snippets that read
`flick-enabled`, so flicking works after T2, with the highlight still following the live stick. T3
makes the highlight show what a release will use and writes the player-facing notes. The addon loads
and works after each task.

The version stays 0.9.2 (spec: "Version bump: none"). T3 edits the existing 0.9.2 entries in
`CHANGELOG.md` and the README's "New in 0.9.2". No task touches the TOC's version.

## Shared decisions
These are design choices within the spec, which always comes first. Names for new functions and
fields are suggestions, unless a task says otherwise.

### Where the code lives
- **`Sofabound/RingFlick.lua`** (new, T1): the option, the "active" rule and the CVar. It loads right
  after `Rings.lua` in the TOC (before `Settings.lua`). It sets `ns.DB_DEFAULTS.ringFlick = true`,
  keeps the CVar rules, and tells `Ring.lua` whether flick is active. Keep the decisions (what to save,
  set or restore, given whether flick is active, the current CVar value and the saved value) in pure
  functions with no WoW calls, so they can be unit-tested. `C_CVar` is looked up at call time; a
  missing `C_CVar`, `GetCVar` or `SetCVar`, or one that raises (`pcall`), changes nothing and saves
  nothing.
- **`Sofabound/Ring.lua`** owns every header attribute and the flick button. T1 adds
  `Ring.SetFlickEnabled(enabled)` (out of combat only, like `Ring.SetEnabled`: false in combat and
  nothing changed; it keeps the wanted value and `EnsureHeader` sets it on a header made later). T2
  adds the flick button, the snippets, and a read-only `Ring.GetFlickAim()` for the display.
- **`Sofabound/RingDisplay.lua`** (T3) reads the remembered aim only through `Ring.GetFlickAim()`, at
  call time. It never writes an attribute.

### Active (spec section 2, user decision 2026-12-02)
- Flick is **active** when the option is on (`SofaboundDB.ringFlick ~= false`) **and** rings are on
  (`Rings.IsEnabled()`, which reads `SofaboundDB.rings.enabled`) **and** rings are available
  (`Rings.IsAvailable()`). `Rings` is looked up at call time; a missing module or function means not
  active.
- One entry point, e.g. `RingFlick.Refresh()`, re-evaluates it out of combat: active, Ensure the CVar
  and `Ring.SetFlickEnabled(true)`; not active, Restore the CVar and `Ring.SetFlickEnabled(false)`. In
  combat it only marks itself pending for `PLAYER_REGEN_ENABLED`. It's idempotent, so calling it more
  often than needed is harmless.
- It runs on: the option's callback, `PLAYER_ENTERING_WORLD`, `PLAYER_REGEN_ENABLED` (when pending),
  and whenever rings' on/off state or availability changes. For the last, `Rings.lua` calls
  `ns.RingFlick.Refresh` (looked up at call time, under `xpcall` with its `ReportError` so a failure
  can't stop Rings' own work) at the end of the applied (out of combat) path of
  `Rings.SettingsChanged`, at the end of `Init` once rings are ready, and in `TurnOff`. Rings'
  combat-pending on/off change reaches it through `Rings.SettingsChanged` at `PLAYER_REGEN_ENABLED`.
- Order at `PLAYER_REGEN_ENABLED` after a login or reload in combat: `Rings.lua`'s listener runs its
  deferred `Init` first (it registers first, and `Init` then calls `Refresh`), so `IsAvailable` is
  already settled when RingFlick decides. Don't rely on listener order alone: the call from `Init` is
  what guarantees it.

### Names
- Header attributes, exactly as the spec says: `flick-enabled`, `flick-aim`, `flick-key-KeyUp`,
  `flick-key-KeyDown`, `flick-key-KeyLeft`, `flick-key-KeyRight`.
- The flick button's global name is **`SofaboundRing_Flick`** (user decision 2026-12-02; ring IDs
  can't contain `_`, so no ring button can take it). Keep it in one constant (e.g. `Ring.FLICK_NAME`)
  so it's written once. The header holds it as a frameref (e.g. `ring-flick`).
- Saved keys: `SofaboundDB.ringFlick` (boolean, default true) and `SofaboundDB.flickCVarRestore`
  (string or nil, no default).
- Settings variable: `SOFABOUND_RINGS_FLICK` (matches the page's `^SOFABOUND_[%w_]+$` rule).

### The CVar
- Only `RingFlick.lua` calls `C_CVar.GetCVar` and `C_CVar.SetCVar`, only for
  `"GamePadStickAxisButtons"`, and only out of combat. Nothing in Blizzard's UI export reads that CVar
  (grep found no use), so setting it from addon code can't spread taint into Blizzard's code.
- Saved data is untrusted. A `ringFlick` that isn't a boolean, or a `flickCVarRestore` that isn't a
  string, is removed in an `ns.OnBeforeMerge` hook, so the default applies (a non-boolean `ringFlick`
  would otherwise stop the whole options page: `RegisterBoolean` refuses it).

### Snippets
- Ring.lua's snippet text rules apply to every new or changed snippet: no closure keyword and no
  table-constructor braces anywhere in the text (comments included), only `math.*`, `tonumber`, frame
  handles and `GetGamePadState`, and only `self` (or a frameref) as a frame handle. Pass ring indexes
  as numbers.
- The slot math is `RingMath.SnippetFragment()`, never retyped. The dead zone is `RingMath.DEAD_ZONE`.
  The center box (each axis within ±0.5) is its own named constant in `Ring.lua`, built into the
  snippet text like the dead zone.

### Tests
- Static checks stay as strict as now. When a pinned line changes, update its list; when a check
  allows something new (a new wrap, a new caller of the summon functions), allow exactly that line or
  function and keep the check failing for everything else. Test that the check still catches a bad use.
- `.claude/scripts/check.sh` must exit 0 with 0 pending after each task.

## Acceptance criteria map
Each task adds unit tests for its part. The addon-tester puts the in-game parts in the test plan.

| AC | Tasks |
|---|---|
| AC1 | T1 |
| AC2 | T1 |
| AC3 | T1 (including rings off or unavailable, and the restore at `PLAYER_ENTERING_WORLD`) |
| AC4 | T1 |
| AC5 | T2 |
| AC6 | T2 |
| AC7 | T2 |
| AC8 | T2 |
| AC9 | T2 |
| AC10 | T3 |
| AC11 | T2 (snippet rules, `SofaboundRing_Flick` as the one new global, static checks); T1 and T3 keep `check.sh` at exit 0, 0 pending |
| AC12 | In-game test plan (T2; T3 for what the highlight shows). Include an item, a pet and a mount entry, out of combat and in combat, and dismounting in combat |
| AC13 | In-game test plan (T2, T3) |
| AC14 | In-game test plan (T2) |
| AC15 | In-game test plan (T2) |
| AC16 | In-game test plan (T1, T2). Also worth a line: turning "Controller item rings" off restores the CVar too |
| AC17 | T3 |

## Gaps
None. Every row of the spec's "Unproven client behavior" table passed in game (2026-12-02), in and
out of combat.

Noted for the test plan, not a gap: the probe cast spells from the flick button. Items, toys, and the
insecure pet and mount summon and dismount (from the flick button's `PostClick`, possibly on a down
click) use the same APIs that are already confirmed from the ring button and from chat, so they count
as ordinary confirmed use. AC12's in-game check should still include them.

## Questions for the user
None. The three questions from planning were answered on 2026-12-02 and are in the spec: the flick
button is `SofaboundRing_Flick`; flick is active only with the option on and rings on and available;
`PLAYER_ENTERING_WORLD` restores a saved value when flick isn't active.
