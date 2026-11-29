# Tasks for 022: Right-stick scrolling in the Communities window
Spec: docs/specs/022-communities-right-stick-scrolling.md

Three tasks. Order: T1 and T2 can't run in parallel (both edit `tests/stick_scroll_spec.lua` and
`Sofabound/StickScrollWindows.lua`), so the order is T1, then T2, then T3.

- T1: Settings data, the `ahStickScroll` upgrade, the master + per-window gate and the Settings
  group. Sensitive: yes (SavedVariables migration, plus a small Core hook).
- T2: Generalise the engine from "lists" to "scroll targets" of three kinds (ScrollBox, ScrollFrame,
  ScrollingMessageFrame), with the AH unchanged. Add stubs for the two new kinds and tighten the
  static checks. Sensitive: yes.
- T3: The Communities entry, detecting open and close from visibility (no events), the
  `CommunitiesFrame` stub and the Communities tests and static checks. Sensitive: yes.

Release: `/build-ticket`'s release step after the last task does the patch bump (0.8.2 → 0.8.3) and
the CHANGELOG entry (AC14), as for spec 021 revision 1. No task covers them. The README "New in 0.8.3"
note waits for in-game approval.

## Design decisions (planner; the coder re-checks against the export)

- **Spec 021 carry-overs that still apply** (Records of 021 T1/T2/T5/T6):
  - The setter stays alone on its line inside the named `Register` function, run through `pcall`.
    No `pcall(function() ... end)` on one line (the whitelist flags it).
  - Header prose may name the call only in the full form
    `SmartNavigation:SetScrollFrameForFrame(window, box)` with nothing after `)`. Rename the local
    `box` only if the static check is updated to match; see T2.
  - Tests that expect "restriction not active" use nil or false, never a truthy non-true value
    (the stub refuses truthy values).
  - Open 021 T6 nit: the header says a failed pcall isn't retried every poll, but the re-send rule
    retries once per tick. T2 fixes the wording while it rewrites the header.
  - `MIN_RANGE = 0.01` stays for ScrollBox and ScrollFrame. A ScrollingMessageFrame uses `> 0`
    (spec, Blizzard's threshold at `SmartNavigation.lua:502-503`).
- **Blizzard's dispatch** (`Blizzard_GamepadSmartNavigation/SmartNavigation.lua:486-571`). Blizzard
  checks in this order: `IsObjectType("ScrollFrame")`, then the `isScrollingMessageFrame` field,
  and otherwise treats the object as a ScrollBox (`GetDerivedScrollRange` / `GetDerivedScrollOffset`
  / `SetScrollPercentage`). If an object is registered as the wrong kind, Blizzard's own `OnUpdate`
  would raise. So StickScroll **checks the declared kind against that same order** (read only)
  before a target counts as usable:
  - `"ScrollFrame"` needs `IsObjectType("ScrollFrame") == true` and a `GetVerticalScrollRange`
    function.
  - `"ScrollingMessageFrame"` needs `IsObjectType("ScrollFrame")` not true,
    `isScrollingMessageFrame == true` and a `GetMaxScrollRange` function.
  - `"ScrollBox"` needs neither of those, plus a `GetDerivedScrollRange` function, as today.

  A mismatch counts as a missing method: the target is skipped quietly (AC13). This adds no
  behaviour beyond the spec's "missing method skips quietly" (user decision 2026-11-29: skip
  mismatches quietly).
  `isScrollingMessageFrame` is a KeyValue on the intrinsic `ScrollingMessageFrame`
  (`Blizzard_SharedXML/ScrollingMessageFrame.xml:5`), so Communities' `<ScrollingMessageFrame
  parentKey="MessageFrame">` (`Blizzard_Communities/CommunitiesChatFrame.xml:6`) has it.
- **Scroll target shape** (T2). A target is a plain table
  `{ container = <frame>, scroll = <scroll object>, bar = <scroll bar>, kind = "ScrollBox" |
  "ScrollFrame" | "ScrollingMessageFrame" }`. The entry's resolver builds it at call time, and
  `entry.Lists(window)` keeps returning `{ main = {...}, extra = {...} }`, now holding targets.
  - The AH resolver returns `{ container = list, scroll = list.ScrollBox, bar = list.ScrollBar, kind =
    "ScrollBox" }` per list, keeping `list.ScrollBox` / `list.ScrollBar` written exactly like that,
    which the static check requires.
  - Targets are new tables on each call, so StickScroll never compares them by identity. Two targets
    are **the same** when `container` and `scroll` are equal. `rec.sentList` becomes `rec.sentTarget`.
    `Sync`'s "desired differs from last sent" uses that equality, otherwise every poll would re-send.
  - `GetRegisteredList(key)` stays and returns the registered target's **container**, which for the
    AH is the list frame, so spec 021 tests keep working. The coder may add
    `GetRegisteredTarget(key)` for the new tests.
  - Visibility: `container:IsVisible()`. The cursor rule walks parents comparing each frame with each
    target's `container` and `scroll` (spec "Which target", step 1).
  - Hint: the thumb is `target.bar.Track.Thumb`, and "can scroll" uses the kind's range read
    (spec). The scroll bar is still only read.
  - `Send` passes `target.scroll`, read from the target that was just resolved at call time (the
    spec's "a field read at call time"). Never a table of ours.
- **Settings data** (T1). `ns.DB_DEFAULTS.stickScroll = { enabled = true, windows = { AuctionHouse =
  true, Communities = true } }`, set in `StickScrollWindows.lua`. The `ahStickScroll` default goes.
  - Each entry's `IsEnabled` reads `ns.db.stickScroll` at call time and is true only when
    `enabled ~= false` and `windows[key] ~= false`. A missing table or `ns.db` counts as on, as
    today.
  - A shared helper (e.g. a local `WindowEnabled(key)` in StickScrollWindows) serves both entries.
  - Entries gain `displayName` ("Auction House", "Communities") for the Settings children.
    StickScroll's validator doesn't need to change for it (Settings checks the type).
  - `dbKey` stays a required string in the registry. Set it to `"stickScroll"` for both entries and
    say in the comment that the per-window value is `stickScroll.windows[key]`.
  - `schemaVersion` stays 1. The upgrade is keyed on `ahStickScroll` being present, which is
    idempotent.
- **The upgrade needs to run before the defaults merge.** "Only when `stickScroll` didn't exist
  before" can't be seen after `MergeDefaults` (Core.lua:62) has filled it in. Core's `ADDON_LOADED`
  listener is registered first, so a module's own listener runs too late.
  - Plan: Core gains `ns.OnBeforeMerge(fn)`. Its listener calls each `fn(SofaboundDB)` under
    `xpcall(fn, ReportError, db)` **before** the merge, only when `SofaboundDB` is a table.
  - `StickScrollWindows.lua` registers a pure `MigrateStickScroll(db)`, exposed for tests (e.g.
    `ns.StickScrollWindows.MigrateSaved`):
    - if `db.stickScroll == nil` and `type(db.ahStickScroll) == "table"` and
      `db.ahStickScroll.enabled == false`, set `db.stickScroll = { windows = { AuctionHouse = false } }`
      (the merge fills `enabled` and `Communities`);
    - then, always, `db.ahStickScroll = nil`.
  - A non-table `ahStickScroll`, `true`, a missing value or junk leave the default.
  - The merge never replaces a table it is given, so the Settings references stay valid.
  - User decision 2026-11-29: use this Core hook, and list it among CLAUDE.md's module hooks.
- **Settings group** (T1), following the bumper pattern in `Settings.lua:298-310`:
  - The master `SOFABOUND_STICKSCROLL_ENABLED`, "Right-stick scrolling", is bound to
    `db.stickScroll` (key `enabled`), with the spec's tooltip.
  - One child per `ns.StickScroll.GetWindows()` entry, in registration order (AH, then
    Communities). Each is `SOFABOUND_STICKSCROLL_WINDOW_<key>`, named by `displayName`, bound to
    `db.stickScroll.windows` (key = window key), has no tooltip, and uses
    `SetParentInitializer(masterInit, IsStickMasterOn)`.
  - `IsStickMasterOn` only reads: `stickScroll.enabled ~= false`.
  - The group goes where the AH checkbox is today (after the quantity picker, before rings). Every
    callback only calls `ns.StickScroll.SettingsChanged()`.
  - `SOFABOUND_AHSTICKSCROLL_ENABLED` and `STICK_NAME`/`STICK_TOOLTIP` for the AH are removed.
  - Without the module, or when `stickScroll` / `stickScroll.windows` isn't a table, the group is
    left out or the page fails exactly as the others do today. An entry without a string
    `displayName` raises in `Build` (the page stays unregistered, the existing rule).
- **Showing and closing without events** (T3). For an entry with no `openEvent`:
  - **Watching:** the poll keeps running while the entry is set up and
    `ControllerUI.IsGamepadStyle()` is true (user decision 2026-11-29). That is one `IsVisible`
    read every 0.15 s. Style
    changes already call `OnChange` → `UpdatePoll`. The focus callback also syncs at once.
  - **Hidden → visible:** a visit starts. Set `rec.open = true`, reset the guard and drop
    `pendingClear`, as the open event does today.
  - **Visible → hidden:** run the same close path as the AH's close event (`OnClose`): hide the hint,
    send nil out of combat or set `pendingClear` in combat, and forget the target and the guard.
  - The transition is tracked with a `rec.wasVisible` flag, checked at the top of `Sync`/`SyncAll`
    for event-less entries, in combat as well. `OnClose` already defers the call there.
  - AH behaviour (with events) is unchanged.
  - The coder confirms in the export that Blizzard drops `CommunitiesFrame`'s panel on hide
    (`HandlePanelClose` / `RemovePanelInfo`, SmartNavigation.lua:869-898). If it doesn't, note it,
    because the reopen edge in the header then needs rewording.
- **Communities paths** (T3, from the export, `Blizzard_Communities`; the coder adds file:line
  comments):

  | Target | Path | Scroll object | Bar | Source |
  |---|---|---|---|---|
  | Chat messages | `Chat` | `Chat.MessageFrame` | `Chat.ScrollBar` | CommunitiesFrame.xml:501, CommunitiesChatFrame.xml:6/28 |
  | Member list | `MemberList` | `.ScrollBox` | `.ScrollBar` | CommunitiesFrame.xml:467, CommunitiesMemberList.xml:338/344 |
  | Applicants | `ApplicantList` | `.ScrollBox` | `.ScrollBar` | CommunitiesFrame.xml:473, ClubFinderApplicantList.xml:133/139 |
  | Perks | `GuildBenefitsFrame.Perks` | `.ScrollBox` | `.ScrollBar` | CommunitiesFrame.xml:536/6, GuildPerks.xml:132/133 |
  | Rewards | `GuildBenefitsFrame.Rewards` | `.ScrollBox` | `.ScrollBar` | CommunitiesFrame.xml:13, GuildRewards.xml:231/238 |
  | News | `GuildDetailsFrame.News` | `.ScrollBox` | `.ScrollBar` | CommunitiesFrame.xml:542/170, GuildNews.xml:349/355 |
  | Guild info text | `GuildDetailsFrame.Info.DetailsFrame` | itself | `.ScrollBar` | CommunitiesFrame.xml:163, GuildInfo.xml:246 |
  | MOTD | `GuildDetailsFrame.Info.MOTDScrollFrame` | itself | `.ScrollBar` | GuildInfo.xml:162 |
  | Left list | `CommunitiesList` | `.ScrollBox` | `.ScrollBar` | CommunitiesFrame.xml:362, CommunitiesList.xml:162/168 |

  - Main order: messages, members, applicants, perks, news, info text. Extra: rewards, MOTD, left
    list.
  - The two ScrollFrames get `.ScrollBar` from `ScrollFrame_OnLoad`
    (`Blizzard_SharedXML/SecureUIPanelTemplates.lua:1-26`, template `SCROLL_FRAME_SCROLL_BAR_TEMPLATE`).
    The coder confirms that template has `.Track.Thumb` and that the thumb isn't protected.
  - `Chat.ScrollBar` is a MinimalScrollBar at `frameStrata="HIGH"`, so the hint goes one step up
    (DIALOG). Fine.
  - The resolver reads ScrollBox/ScrollBar fields as `list.ScrollBox` / `list.ScrollBar` (the
    static rule), and ScrollFrame bars through a local named `list` too, or the static rule is
    extended with a stated reason.
- **No hooks for Communities.** `CommunitiesFrame` is read only as `_G[entry.frameName]`. There is no
  `openEvent`/`closeEvent`, and `addon = "Blizzard_Communities"` gives the load-on-demand gate.
  `focusKey = "Communities"` is the existing TabSwitch key (`TabSwitchWindows.lua:88`). `IsBlocked`
  is omitted, which the registry already treats as false. TabSwitch's Communities hooks are untouched.
- **Existing assertions that will change:**
  - `tests/tab_switch_spec.lua` full-DB pin (`ahStickScroll` → `stickScroll`), T1;
  - `tests/settings_spec.lua` (the AH checkbox block becomes the group; counts and indices shift by
    two), T1;
  - `tests/stick_scroll_spec.lua` IsEnabled cases (T1) and the `ScrollBoxOf`/`sentList`-based cases
    (T2);
  - `tests/static_spec.lua` stick-file block and its "not vacuous" assertions, T2/T3.

  Each Record lists them.

## T1: Move stick-scroll settings to a master with per-window switches, and upgrade the old setting
- Depends on: none
- Files: Sofabound/Core.lua (edit: `ns.OnBeforeMerge`), Sofabound/StickScrollWindows.lua (edit:
  defaults, the upgrade, `IsEnabled`, `displayName`, `dbKey`), CLAUDE.md (edit: add
  `ns.OnBeforeMerge(fn)` to the Conventions list of module hooks), Sofabound/Settings.lua (edit: the
  group replaces the AH checkbox; header), tests/core_spec.lua (edit: hook tests),
  tests/stick_scroll_settings_spec.lua (new: upgrade and gate tests), tests/stick_scroll_spec.lua
  (edit: only the existing IsEnabled/defaults cases), tests/settings_spec.lua (edit),
  tests/tab_switch_spec.lua (edit: full-DB pin)
- Do:
  1. Core: add `ns.OnBeforeMerge(fn)`. In the `ADDON_LOADED` listener, before `MergeDefaults`, run
     each registered fn as `xpcall(fn, ReportError, SofaboundDB)`, only when `SofaboundDB` is a
     table. A raising hook is reported, and the merge and init still run. Document it in Core's
     header, and add it to CLAUDE.md's Conventions line listing the module hooks
     (`ns.OnInitialize`, `ns.RegisterEvent`, …): one short clause saying it runs on the raw
     `SofaboundDB` before defaults are merged, for one-time upgrades. No other CLAUDE.md change
     (user decision 2026-11-29).
  2. StickScrollWindows: replace the `ahStickScroll` default with `stickScroll` (Design decisions).
     Add the pure upgrade function and register it through `ns.OnBeforeMerge`. Add the shared
     `WindowEnabled(key)` and use it for the AH entry's `IsEnabled`. Add `displayName = "Auction
     House"` and set `dbKey = "stickScroll"`. Update the file's settings comment.
  3. Settings: build the master + children group as in Design decisions, in the AH checkbox's
     place. Update the header (the switch list, the callbacks, the binding tables, the predicate
     that only reads).
  4. No behaviour change in StickScroll.lua: `SettingsChanged` already re-syncs.
- Acceptance:
  - AC8: the master "Right-stick scrolling" and the children "Auction House" and "Communities" are
    registered in that order after the quantity picker. All default on, bound to the
    `stickScroll` / `stickScroll.windows` tables by identity. The children have a parent
    initializer whose predicate follows the master. The AH window's `IsEnabled` is true only when
    master and child are both on. Each callback calls only `StickScroll.SettingsChanged()`. Unit
    test, also on the manual plan.
  - AC5 (setting part): turning the master or the AH child off and on out of combat sends nil, then
    the box (existing wiring, re-checked with the new tables).
  - AC11: in the upgrade table test:
    - `ahStickScroll = { enabled = false }` with no `stickScroll` gives `windows.AuctionHouse ==
      false`, Communities true and enabled true;
    - `{ enabled = true }`, a missing value, `"junk"`, `{ enabled = "no" }` give all true;
    - an existing `stickScroll` is untouched even when `ahStickScroll.enabled == false`;
    - `ahStickScroll` is always gone after load;
    - a second load is a no-op;
    - this is driven through `wow.LoadAddon` with saved variables and `ADDON_LOADED`, and also
      directly on the pure function.
  - AC13 (part): StickScroll module absent → no group, page registers. `stickScroll.windows` not a
    table → no page, no error, nothing replaced. A raising before-merge hook doesn't stop the merge
    or other modules.
  - AC14 (part): luacheck clean. busted with the export: 0 failures, 0 pending. The changes to
    existing assertions are listed in the Record.
- Tests: tests/core_spec.lua (`OnBeforeMerge` order: before the merge, raw table passed, nil or
  non-table SavedVariables skip, a raising hook is reported and the rest runs);
  tests/stick_scroll_settings_spec.lua (upgrade table, `IsEnabled` truth table for master × child,
  defaults merged); tests/settings_spec.lua (group order, variables, defaults, binding identity,
  parent predicate, callbacks, module absent, broken tables); tests/tab_switch_spec.lua pin.
- Sensitive: yes (SavedVariables migration, and a new hook in Core's load path)
- Status: done
- Record:
  - Completed: 2026-11-29
  - Files: Sofabound/Core.lua (edit), Sofabound/StickScrollWindows.lua (edit), Sofabound/Settings.lua (edit), CLAUDE.md (edit), tests/core_spec.lua (edit), tests/stick_scroll_settings_spec.lua (new), tests/settings_spec.lua (edit), tests/stick_scroll_spec.lua (edit), tests/tab_switch_spec.lua (edit)
  - Review rounds: 1 (approved first round; deviations accepted: only the Auction House child exists until T3, so Settings counts moved by one; shared table named `ns.StickSettings` because static_spec's SCROLL_NAMES_ALLOWED rule rejects `StickScrollWindows`)
  - Coder model: opus (sensitive)
  - Security: PASS (no findings above low)
  - Tests: core_spec OnBeforeMerge block, new stick_scroll_settings_spec (upgrade, master × child truth table, AC5 settings path); changed assertions: tab_switch_spec DB pin, settings_spec group/counts, stick_scroll_spec defaults/IsEnabled/SetEnabled helper. luacheck clean, busted 2536 passing, 0 pending
  - Open nits: Settings.lua:49 long header line; Settings.lua:99-103 `IsStickMasterOn` repeats WindowEnabled's master check (kept to avoid a Settings→StickScrollWindows dependency); security low: junk non-table `stickScroll` plus old AH off loses the off setting (hand-edited saves only)
  - Unverified: Settings greying and upgrade of a real 0.8.2 save (in game)
  - Carry to T3: add the Communities child to the settings tests and assert the full AC8 order: master, "Auction House", "Communities"

## T2: Generalise StickScroll from lists to scroll targets of three kinds
- Depends on: T1
- Files: Sofabound/StickScroll.lua (edit), Sofabound/StickScrollWindows.lua (edit: the AH resolver
  returns targets; header), tests/stick_scroll_spec.lua (edit), tests/wow_stubs.lua (edit:
  ScrollFrame and ScrollingMessageFrame scroll objects), tests/stubs_spec.lua (edit),
  tests/static_spec.lua (edit: the `STICK_FILES` block only), .luacheckrc (edit, only if a new
  global is read)
- Do:
  1. Engine, per Design decisions "Scroll target shape" and "Blizzard's dispatch":
     - Targets replace lists in `PickTarget`, `ListContaining` (now container or scroll), `IsUsable`
       (container visible plus the kind check), `CanScroll(target)` (per kind, read only, under
       pcall, plain-number checks), `ThumbOf(target)` (`target.bar.Track.Thumb`), `Send`
       (`target.scroll`), `Sync` (same-target equality) and the status getters.
     - The keep-list and the rules of spec 021 rev 2 stay: combat gate, guard, re-send, close,
       pending clear, poll, hint layering.
     - An unknown `kind` → unusable.
  2. The AH resolver in StickScrollWindows returns ScrollBox targets built from the same paths. AH
     behaviour is identical.
  3. The header gives the three kinds and their one range read each, and the dispatch check. It
     also says Sofabound never calls `SetVerticalScroll`, `ScrollByAmount`, `ScrollUp`, `ScrollDown`,
     `SetScrollOffset` or `SetScrollPercentage`, in prose; comments are stripped for the code bans.
     It fixes the 021 T6 re-send/pcall wording nit.
  4. Stubs, checked against the export with file:line comments:
     - opt-in makers (e.g. `wow.MakeScrollFrameTarget(parent)`, `wow.MakeMessageFrameTarget(parent)`)
       give a `ScrollFrame` object (`IsObjectType("ScrollFrame")` true, `GetVerticalScrollRange`) and
       a ScrollingMessageFrame object (`IsObjectType` false for "ScrollFrame",
       `isScrollingMessageFrame = true`, `GetMaxScrollRange`);
     - each has a `.ScrollBar.Track.Thumb`, range setters for tests, and recorders for
       `SetVerticalScroll`, `GetVerticalScroll`, `ScrollByAmount`, `ScrollUp`, `ScrollDown`,
       `SetScrollOffset`, `GetScrollOffset`, so tests can assert Sofabound called none of them;
     - the coder checks whether stub frames already have `IsObjectType` and keeps it faithful.
  5. Static (`STICK_FILES` block):
     - add to `STICK_CODE_BANNED`: `SetVerticalScroll`, `ScrollByAmount`, `ScrollUp`, `ScrollDown`,
       `SetScrollOffset` (whole identifiers, code only);
     - allow the new reads: add `GetVerticalScrollRange` and `GetMaxScrollRange` to
       `SCROLL_NAMES_ALLOWED`;
     - add the scroll-object variable (e.g. `scroll`) to `SCROLL_PIECE_FIELDS` with exactly
       `GetDerivedScrollRange`, `GetVerticalScrollRange`, `GetMaxScrollRange`, `IsObjectType`,
       `isScrollingMessageFrame`;
     - adjust the `list.ScrollBox`-only rule if the target fields need it (`target.scroll` /
       `target.bar` are not `Scroll*` fields, so it should hold);
     - update the "not vacuous" assertions to the new code;
     - add self-tests: each banned setter flagged, each new read allowed, `scroll:SetVerticalScroll(1)`
       and `scroll:ScrollByAmount(1)` flagged;
     - the coder states what each check matches.
- Acceptance:
  - AC3: unit tests with a fake second entry holding one target of each kind:
    - the registered object is the ScrollBox field, the ScrollFrame itself and the
      ScrollingMessageFrame itself;
    - "can scroll" uses the matching read (range 0.01 vs 0.02 for ScrollBox and ScrollFrame, 0 vs 1
      for SMF);
    - a declared kind that doesn't match Blizzard's dispatch is skipped;
    - no stub setter recorder is ever called;
    - every spec 021 AH test passes (only target-shape adjustments are allowed, listed in the
      Record).
  - AC1 (engine part): repeated polls with fresh but equal targets make no further call. A change of
    container or scroll makes one.
  - AC7 (engine part): the hint is centred on the target's `bar.Track.Thumb` per kind. It is hidden
    for a hidden thumb or a range at or under the threshold.
  - AC12 (part): the new code bans and their self-tests pass. The `SmartNavigation` whitelist block
    is unchanged and passes.
  - AC13 (part): missing `container`, `scroll`, `bar`, method, or a raising read → quiet skip, no
    retry storm.
  - AC14 (part): luacheck clean. busted with the export: 0 failures, 0 pending.
- Tests: tests/stick_scroll_spec.lua (kind table, equality and re-send, hint per kind, AH
  regression), tests/stubs_spec.lua (new stub objects), tests/static_spec.lua.
- Sensitive: yes (changes what is passed to Blizzard's SecureHelper-wrapped
  `SetScrollFrameForFrame`; a wrong kind would make Blizzard's OnUpdate raise)
- Status: done
- Record:
  - Completed: 2026-11-29
  - Files: Sofabound/StickScroll.lua (edit), Sofabound/StickScrollWindows.lua (edit), tests/wow_stubs.lua (edit), tests/stick_scroll_spec.lua (edit), tests/stubs_spec.lua (edit), tests/static_spec.lua (edit)
  - Review rounds: 1 (approved first round; deviations accepted: static ban on field writes to scroll-piece variables; stubs record only each kind's real methods; message-frame bar returned as a sibling per CommunitiesChatFrame.xml; message-frame kind requires `isScrollingMessageFrame == true` exactly)
  - Coder model: opus (sensitive)
  - Security: PASS (no findings above low)
  - Tests: stick_scroll_spec "scroll targets of three kinds" (kind table, mismatches, equality/re-send, hint per kind, no-setter after_each); spec 021 AH assertions changed to target shape only; stubs_spec makers + 3 export-fidelity tests; static_spec setter bans and write ban. luacheck clean, busted 2572 passing, 0 pending
  - Open nits: ban `PageUp`/`PageDown` in STICK_CODE_BANNED (could land in T3); `Register(window, box)` parameter name now covers three kinds (rename together with static check and header form if ever); stub `IsObjectType("Region")` false vs client true; security low: write ban only covers names in SCROLL_PIECE_FIELDS (renamed locals or `rawset` not caught)
  - Unverified: registering a ScrollFrame or ScrollingMessageFrame from addon code (AC9, in game); client `GetObjectType()` of the message-frame intrinsic; secret `IsObjectType` answers
  - Carry to T3: consider adding `PageUp`/`PageDown` (and `rawset`) to STICK_CODE_BANNED with self-tests; targets are `{ container, scroll, bar, kind }` built fresh per call, chat bar is a sibling of MessageFrame

## T3: Add the Communities window, detected by visibility
- Depends on: T2
- Files: Sofabound/StickScrollWindows.lua (edit: the Communities entry), Sofabound/StickScroll.lua
  (edit: watching windows without an open event), tests/stick_scroll_communities_spec.lua (new),
  tests/wow_stubs.lua (edit: opt-in `wow.MakeCommunitiesFrame()`), tests/stubs_spec.lua (edit),
  tests/static_spec.lua (edit: Communities bans in the `STICK_FILES` block), .luacheckrc (edit,
  only if needed; prefer `_G[entry.frameName]`)
- Do:
  1. The Communities entry: key `"Communities"`, `displayName = "Communities"`, `addon =
     "Blizzard_Communities"`, `frameName = "CommunitiesFrame"`, `focusKey = "Communities"`, `dbKey =
     "stickScroll"`, `IsEnabled` through `WindowEnabled("Communities")`, and no events or
     `IsBlocked`. The resolver uses the path table in Design decisions: main order and extras, each
     target with its kind. Missing paths are skipped quietly.
  2. StickScroll: watch the window and handle hidden → visible and visible → hidden for event-less
     entries, as in Design decisions "Showing and closing without events". The focus callback and
     the poll both reach it. AH (event) behaviour is unchanged.
  3. Stub: an opt-in `wow.MakeCommunitiesFrame()` that builds a global `CommunitiesFrame` with
     every path above: ScrollBox lists like the AH stub, the two ScrollFrames, and the
     ScrollingMessageFrame from T2's makers. It also gives row buttons inside the member list,
     rewards, left list and MOTD, and a helper to show a display mode, e.g.
     `wow.SetCommunitiesMode(cf, "CHAT" | "ROSTER" | "APPLICANTS" | "GUILD_BENEFITS" | "GUILD_INFO"
     | "MINIMIZED" | "FINDER")`. The helper shows the children that mode shows, per
     `COMMUNITIES_FRAME_DISPLAY_MODES` in `Blizzard_Communities/CommunitiesFrame.lua`; the coder
     cites the lines. Check whether the existing CommunitiesFrame stub in
     `tests/tab_switch_windows_spec.lua` can be reused or must stay separate, and record it.
  4. Static, over both stick files:
     - no `C_Club`, `C_ClubFinder`, `C_GuildInfo`, `GuildRoster`, `SetDisplayMode`, nor any call or
       field write on `CommunitiesFrame` (the name may appear only as the string
       `"CommunitiesFrame"`);
     - hooks stay banned (existing);
     - the coder states the patterns and adds self-tests.
  5. Headers of both files: Communities rules (no hooks, no Club or guild API, no writes), the
     visibility detection, and the manual checks for AC9/AC10 (each target scrolls; ScrollFrame and
     SMF registration from addon code works; D-pad onto member rows after a scroll; member detail
     popup, Y menu, bumper tab switch, typing in chat, Escape; no "Interface action failed",
     `ADDON_ACTION_BLOCKED` or Lua error).
- Acceptance:
  - AC1: Communities shown in gamepad mode, out of combat, panel present, Roster mode → one call
    `(CommunitiesFrame, MemberList.ScrollBox)`. No further call while nothing changes.
  - AC2, as a table test:
    - Chat → `Chat.MessageFrame`, Roster → member box, applicants → applicant box, Benefits → perks
      box, Info → news box, minimized → messages;
    - cursor in rewards, MOTD, left list, or the member list beside chat → that target;
    - finder mode with only the left list visible → no main target (nil), or the left list when the
      cursor is in it.
  - AC4: shown with no event → registered on the next poll, or at once on the focus callback.
    Hidden → one nil call out of combat, `GetRegisteredList("Communities")` nil and the guard reset.
    Hidden in combat → no call, then one nil after `PLAYER_REGEN_ENABLED`, unless it was shown
    again first.
  - AC5: master off, Communities child off, mouse style, no visible target → nil each. Restored →
    the target again. The AH child off doesn't affect Communities, and the reverse.
  - AC6: combat and the Combat restriction make zero calls, and pending changes apply after. Re-send
    once per poll when Communities is the active frame with the flag off. The guard takes over when
    Blizzard already owns it at the visit's first call.
  - AC7: the hint is on the registered target's thumb with focus key `"Communities"`. Hidden when
    the MOTD thumb is hidden, focus is lost, the range is 0, or the guard is "blizzard".
  - AC12: the static checks above pass, with self-tests.
  - AC13: no `CommunitiesFrame`, `Blizzard_Communities` not loaded, missing paths or methods →
    quiet skip and the AH still works (a test with both windows registered). AH and Communities
    open together keep separate registrations. Spec 004/006/020/021 tests pass unchanged.
  - AC9, AC10: manual only; listed in the header for the addon-tester's plan.
  - AC14 (part): luacheck clean. busted with the export: 0 failures, 0 pending.
- Tests: tests/stick_scroll_communities_spec.lua (as above), tests/stubs_spec.lua (Communities stub
  and mode helper against the export where it's available), tests/static_spec.lua.
- Sensitive: yes (registers Blizzard Communities scroll objects, including two untested kinds,
  through the SecureHelper-wrapped setter, and the combat-time close path)
- Status: done
- Record:
  - Completed: 2026-11-29
  - Files: Sofabound/StickScroll.lua (edit), Sofabound/StickScrollWindows.lua (edit), tests/stick_scroll_communities_spec.lua (new), tests/wow_stubs.lua (edit), tests/stubs_spec.lua (edit), tests/static_spec.lua (edit), tests/settings_spec.lua (edit), tests/stick_scroll_spec.lua (edit)
  - Review rounds: 1 (approved first round; deviations accepted: real Blizzard display-mode keys in `wow.SetCommunitiesMode`; tab_switch_windows_spec's local CommunitiesFrame fake kept separate; static check also bans `["CommunitiesFrame"]` indexing; stub data in one `Communities` local (200-locals limit); `MakeCommunitiesFrame` installs C_Club/C_ClubFinder/C_GuildInfo/GuildRoster watches; redundant StartVisit resets kept for one visit-start path)
  - Coder model: opus (sensitive)
  - Security: PASS (no findings)
  - Tests: new stick_scroll_communities_spec (63 tests: AC1, AC2, AC4–AC7, AC13); stubs_spec Communities stub + 3 export-fidelity tests; static_spec bans PageUp, PageDown, rawset, C_Club, C_ClubFinder, C_GuildInfo, GuildRoster, SetDisplayMode and any CommunitiesFrame use; settings_spec full AC8 order (T1 carry); stick_scroll_spec window counts/indices. luacheck clean, busted 2641 passing, 0 pending
  - Open nits: `HideHint` calls `hint:Hide()` on both hints every tick in gamepad mode (a shown flag would skip it); stub `SetCommunitiesMode` shows all five tabs in every mode
  - Unverified: whether/when Blizzard makes CommunitiesFrame a smart-nav panel; ScrollFrame and ScrollingMessageFrame registration from addon code (AC9); AC10 interaction checks; in-game cost of the gamepad-mode visibility poll
  - Carry to tester: the MOTD scroll child is a SimpleHTML (GuildInfo.xml:175), so the MOTD target can only be picked when the D-pad cursor reaches its scroll bar's stepper buttons; the manual plan should check the D-pad can reach the MOTD stepper at all

## Acceptance criteria map
- AC1: T2 (engine equality), T3 (Communities; manual)
- AC2: T3 (unit; manual)
- AC3: T2
- AC4: T3
- AC5: T1 (setting gate), T3
- AC6: T3 (spec 021 rules re-checked for Communities; the logic is unchanged)
- AC7: T2 (per kind), T3 (Communities focus key, MOTD; manual)
- AC8: T1 (unit; manual)
- AC9: manual only (T3 header → test plan)
- AC10: manual only (T3 header → test plan)
- AC11: T1
- AC12: T2 (scroll setter bans), T3 (Club/guild API, Communities write bans); the whitelist is
  unchanged
- AC13: T1, T2, T3
- AC14: every task (luacheck, busted 0 pending), plus `/build-ticket`'s release step (0.8.3,
  CHANGELOG)

## Gaps
None. AC9 and AC10 are manual-only by the spec and go to the test plan. AC14's version and CHANGELOG
go to the release step.

## Questions for the user
None open. The user answered the planner's three questions on 2026-11-29 (recorded in the spec's
Decisions):
1. The upgrade uses the new `ns.OnBeforeMerge` hook in `Core.lua`, and CLAUDE.md's module-hook list
   mentions it (T1).
2. A target whose declared kind doesn't match Blizzard's dispatch order is skipped quietly (T2).
3. Communities is noticed by a visibility poll (0.15 s) that runs only in controller mode once
   `Blizzard_Communities` has loaded (T3).
