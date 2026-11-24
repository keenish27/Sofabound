# Tasks for 001: Welcome message on login
Spec: docs/specs/001-welcome-message.md

Sensitive areas: none. No secure frames, protected calls, combat-lockdown handling,
SavedVariables changes, or addon messaging. Reviewers should still confirm that no Blizzard
frame is modified or hooked (spec "Combat & taint considerations").

Parallelism: T2 depends on T1, so the two tasks run in order.

## T1: Extend test stubs for font strings, mouse, alpha, animations, and deferred timers
- Depends on: none
- Files: tests/wow_stubs.lua (edit), tests/stubs_spec.lua (new)
- Do: Extend the fake client so the welcome feature can be unit tested. Keep the stubs
  close to how the real client behaves.
  - Frame methods: `SetPoint(...)` (record the anchor args), `SetSize`/`SetWidth`/`SetHeight`,
    `SetFrameStrata`, `EnableMouse(bool)` + `IsMouseEnabled()` (default false, as in the
    client), `SetAlpha(a)` + `GetAlpha()` (default 1), and `GetParent()`.
  - `Frame:CreateFontString(name, layer, template)` returns a font-string object with
    `SetText`/`GetText`, `SetPoint`, `SetFontObject`, `SetJustifyH`, `SetTextColor`,
    `Show`/`Hide`/`IsShown`, `SetAlpha`/`GetAlpha`. Record `template` so tests can assert
    which font was used.
  - `Frame:CreateAnimationGroup()` returns a group with `CreateAnimation(type)` (an Alpha
    animation supports `SetFromAlpha`, `SetToAlpha`, `SetDuration`, `SetStartDelay`,
    `SetOrder`), `Play`, `Stop`, `IsPlaying`, `SetScript`/`GetScript` (`OnPlay`, `OnFinished`),
    and `SetToFinalAlpha`. Add the test helper `wow.FinishAnimations()`. It completes every
    playing group: it applies each Alpha animation's `toAlpha` to the owning frame when
    `SetToFinalAlpha(true)` is set, then calls `OnFinished`.
  - Change `C_Timer.After(seconds, fn)` so it queues the callback instead of running it
    right away. Add `wow.AdvanceTime(seconds)`, which raises `wow.time` and runs every due
    callback in due-time order, including callbacks queued by callbacks that come due in
    the same window. `Reset()` clears the queue. (No addon code calls `C_Timer` yet, so
    nothing depends on the old immediate behavior. Confirm this with a grep.)
  - If you add any global (for example a font object like `GameFontNormalHuge`), add it to
    the `INSTALLED` list so `Reset()` clears it.
- Acceptance: Groundwork for AC1, AC2, AC5, and AC6 unit tests. Also covers AC9:
  `~/.luarocks/bin/luacheck Couchcraft tests` is clean and `~/.luarocks/bin/busted` passes,
  existing core_spec tests included.
- Tests: tests/stubs_spec.lua:
  - A `C_Timer.After(5, fn)` callback doesn't run until `wow.AdvanceTime` reaches 5.
    `AdvanceTime(4.9)` doesn't fire it. A callback chained inside another fires when time
    reaches it.
  - `Reset()` drops pending timers.
  - `CreateFontString` text round-trips, and the template is recorded.
  - `EnableMouse(false)` -> `IsMouseEnabled()` returns false.
  - Playing an animation group and then calling `wow.FinishAnimations()` fires
    `OnFinished` once, and `IsPlaying()` returns false afterward.
- Status: done
- Record:
  - Completed: 2026-11-24
  - Files: tests/wow_stubs.lua (edit), tests/stubs_spec.lua (new)
  - Review rounds: 2 (round 1: code-reviewer flagged that animation groups ignored AdvanceTime, so T2 timing tests couldn't catch a wrong delay; fixed, plus SetPoint defaults, runaway-loop guard, Reset clearing named globals, GetObjectType style. Round 2: approved)
  - Security: PASS (no findings; test-only files)
  - Tests: 24 stub tests added in stubs_spec.lua, luacheck clean, busted 34 passing
  - Open nits: AdvanceTime compares float due times exactly (use whole or exactly representable steps); ApplyFinalAlpha breaks same-order ties by creation order; SetPoint keeps a frame passed by name as a string
  - Unverified: whether Play() on an already-playing group restarts it in the real client; timer-before-animation tie order is a stub choice

## T2: Show "Welcome to Couchcraft!" on initial login, then fade and hide
- Depends on: T1
- Files: Couchcraft/Welcome.lua (new), Couchcraft/Couchcraft.toc (edit: add `Welcome.lua`
  after `Core.lua`), .luacheckrc (edit, only if a new global is read), tests/welcome_spec.lua (new)
- Do:
  - New module `Welcome.lua` that starts with `local addonName, ns = ...` and creates no globals.
  - `ns.RegisterEvent("PLAYER_ENTERING_WORLD", function(isInitialLogin, isReloadingUi) ... end)`
    shows the message only when `isInitialLogin` is true and it hasn't been shown yet this
    session (module-local flag). Do nothing on `/reload` or zoning.
  - Display: a plain `CreateFrame("Frame", nil, UIParent)`. No template and no secure
    template. Anchor it top-center relative to `UIParent` (roughly where zone text
    appears, e.g. `SetPoint("TOP", UIParent, "TOP", 0, -<offset>)`). Call
    `EnableMouse(false)`. Give it a font string that uses a large standard font object
    (e.g. `GameFontNormalHuge`) with the exact text `Welcome to Couchcraft!`. Creating the
    frame lazily on first show is fine. Expose it as `ns.Welcome.frame` so tests can
    inspect it.
  - Timing: fully visible for about 5 s, fade over about 1 s, then `Hide()`. Use either an
    animation group (Alpha 1->0, start delay 5, duration 1, `OnFinished` -> `Hide`) or
    `C_Timer`. Use the T1 stubs for whichever you pick. Reset alpha to 1 before showing.
  - Font object: whether a given font object exists on Forever is unverified. If you pass
    it as a template string to `CreateFontString`, no lint entry is needed. If you
    reference it as a global (e.g. `SetFontObject(GameFontNormalHuge)`), add it to
    `.luacheckrc` `read_globals` and to the stubs. Either way, name the font in the task
    Record so the in-game check covers it.
  - Do not use or modify `RaidWarningFrame`, `StaticPopup`, `UIErrorsFrame`, or any other
    Blizzard frame. Don't touch `CouchcraftDB`/`CouchcraftCharDB`.
- Acceptance:
  - AC1: `PLAYER_ENTERING_WORLD(true, false)` -> frame shown, parented to `UIParent`,
    anchored TOP, font string text is exactly `Welcome to Couchcraft!`, large font used.
  - AC2: after showing, the frame is still shown with alpha 1 at about 4.9 s. After the
    5 s hold and the 1 s fade (via `wow.AdvanceTime` and/or `wow.FinishAnimations`), it's
    hidden.
  - AC3: `PLAYER_ENTERING_WORLD(false, true)` -> not shown (frame absent or hidden).
  - AC4: `PLAYER_ENTERING_WORLD(false, false)` -> not shown.
  - AC5: firing `PLAYER_ENTERING_WORLD(true, false)` twice (including after the first
    message has hidden) shows it only once.
  - AC6: `IsMouseEnabled()` is false on the frame.
  - AC7 (manual): no Lua errors at login with `/console scriptErrors 1`. Verified by the
    addon-tester's in-game plan, which should also confirm the chosen font object exists
    on Forever.
  - AC8: a deep copy of `CouchcraftDB`/`CouchcraftCharDB` taken after `ADDON_LOADED`
    equals both tables after the message shows and hides.
  - AC9: luacheck clean and busted passes. The existing "TOC lists every addon .lua file"
    test covers the TOC edit.
- Tests: tests/welcome_spec.lua, using `wow.LoadAndInit()` + `wow.FireEvent`, with one
  test per AC1–AC6 and AC8 as described above. Also add: zoning after the initial login
  doesn't show it again, and a log-in-while-in-combat case (`wow.inCombat = true`) still
  shows it.
- Status: done
- Record:
  - Completed: 2026-11-24
  - Files: Couchcraft/Welcome.lua (new), Couchcraft/Couchcraft.toc (edit), tests/welcome_spec.lua (new)
  - Review rounds: 1 (approved first pass, nits only)
  - Security: PASS (no findings)
  - Tests: 10 added in welcome_spec.lua (AC1–AC6, AC8, zoning-after-login, login in combat, UIParent untouched); timing test confirmed to fail on wrong hold/fade values; luacheck clean, busted 44 passing
  - Open nits: if the client stops (not finishes) the fade, e.g. Alt+Z mid-hold, OnFinished may not fire and the text could stay visible (fix: OnStop → Hide); uses `local _, ns = ...` instead of `addonName` because the name is unused; redundant `fadeOut:Stop()` before first play kept for safety
  - Unverified: `GameFontNormalHuge` exists on Forever (if missing, SetText errors at login → AC7); -120 px offset is an estimate of zone-text position; Alt+Z-during-hold behavior

## Gaps
None. Every acceptance criterion (AC1–AC9) maps to a task. AC7 is manual only and is
covered by T2 plus the addon-tester's in-game plan.

## Questions for the user
None blocking. One minor note: the spec says to add the chosen font object to
`.luacheckrc`. That's only needed if the code reads it as a global. Passing it as a
template string to `CreateFontString` needs no lint entry. T2 leaves this to the coder,
and either way the font is flagged for the in-game check.
