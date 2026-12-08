# Tasks for 030: Emote slices in rings
Spec: docs/specs/030-ring-emote-slices.md

| Task | Title | Depends on | Sensitive | Status |
|---|---|---|---|---|
| T1 | Add the emote slice kind: saved data, names, display and adding | none | no | done |
| T2 | Play a picked emote from the ring and flick buttons | T1 | yes | done |
| T3 | Add the Emotes tab to the Add slice picker, and the 0.9.4 notes | T2 | no | done |

T1 makes kind `"emote"` a valid saved slice with a string token ID, adds `RingEmotes.lua` (names, the
token list, the faction swap), and teaches every display path (flyout, tooltip, editor slots, the
ring's macro icon, `/sofa ring list`) and `Rings.AddEntry` about it. After T1 nothing in the UI can add
an emote yet, and `Ring.lua` still skips emote slices when it writes the secure attributes, so the
addon loads and behaves as before. T2 makes `Ring.lua` write emote slices to the button and play them
from the PostClicks. T3 adds the picker tab (the only way a player adds one) and the docs. Each task
leaves the addon loadable and `check.sh` green.

The user's planning answers (spec "Decisions (2026-12-08, user, from planning)") are built into T3: the
Add slice picker gets wider so seven tabs fit at today's tab sizes, and the README's "New in 0.9.4" gets
a line for emote slices and one for the ring dead-target fix.

The TOC is already 0.9.4 (set by the dead-target fix, `CHANGELOG.md` has an undated `## 0.9.4`). No
task changes the TOC version; T3 checks it, adds the CHANGELOG line and the README section. There is
no separate release task.

UI review: T1 and T3 are `UI: yes` (ui-designer reviews them against the spec's `## Design`); T2 is
`UI: no`.

T1 is `Sensitive: no`: it changes saved-slice validation and display code only (no secure frames,
snippets, combat-locked calls, migrations or Blizzard frames). T2 changes the secure snippets and the
insecure PostClicks of the secure ring and flick buttons. T3 is insecure editor UI (including the
editor window's width while the Add slice picker is open) and docs.

## Shared decisions
These are design choices within the spec, which always comes first. Names are fixed unless a task
says otherwise.

### Where the saved slices live
Ring records are per character: `SofaboundCharDB.rings.list` (`RingData.lua`:
`ns.CHAR_DB_DEFAULTS.rings`; the spec says so too). Nothing changes there: an emote slice is one more
`{ kind, id }` entry in the existing records. No new keys, no upgrade code. The account-wide
faction-cheer case can't happen, but the faction swap at use time is still built (spec Decisions): it
costs nothing and covers a faction change.

### Tokens (`RingData`, T1)
- `RingData.KINDS = { "item", "spell", "mount", "pet", "toy", "emote" }`.
- `RingData.MAX_EMOTE_TOKEN_LENGTH = 32`; `RingData.IsValidEmoteToken(v)`: a string, 1 to 32 bytes,
  matching `^[A-Z0-9]+$` (upper case only; never raises, any type).
- `RingData.IsValidSliceID(kind, id)`: for `"emote"` `IsValidEmoteToken(id)`; for every other valid kind
  the existing positive-whole-number rule; for an invalid kind false. `IsValidSlice` (load cleanup),
  `AddSlice` and T2's `Ring.SliceAction` all use it, so the two rules are written once.
- `RingData.IsGreyed({ kind = "emote", ... })` is false whatever the other fields say (spec Behavior 6:
  never greyed; there's no cooldown to read).

### `Sofabound/RingEmotes.lua` (new, T1)
`ns.RingEmotes`. In the TOC right after `RingData.lua` (before `RingCommands.lua`). Reads Blizzard's
globals through `_G` **at call time**, never writes them, never sorts or changes their tables. No
frames, no events.
- `RingEmotes.ICON = 3750314` (the radial's emote face; spec P3 passed).
- `RingEmotes.DisplayName(token)`: spec Behavior 3. The first call with `MAXEMOTEINDEX` a number walks
  `i = 1 .. MAXEMOTEINDEX - 1` once (capped at a sanity limit, e.g. 2000), building a private
  token → name map from `_G["EMOTE" .. i .. "_TOKEN"]` / `_G["EMOTE" .. i .. "_CMD1"]` (plain, non-empty,
  non-secret strings only; first match per token wins). Name = CMD1 without a leading "/", first
  character upper-cased (`string.upper` of the first byte; a non-ASCII first byte is left as is). The map
  is then kept for the session. If `MAXEMOTEINDEX` isn't a number at that call, nothing is cached and the
  next call tries again. A token not in the map (or a CMD1 that is empty after the "/") uses the
  fallback: first letter upper, the rest lower ("DANCE" → "Dance"). A non-token argument returns
  `tostring(v)` and never raises.
- `RingEmotes.Tokens()`: a **new** array of the valid tokens (`RingData.IsValidEmoteToken`) in
  `EmoteList` then `TextEmoteSpeechList` (each read with `ipairs`, capped at e.g. 200 entries each),
  duplicates dropped, in list order. A global that isn't a table is skipped; neither a table → `{}`.
- `RingEmotes.PlayerToken(token)`: spec Behavior 5's faction swap. If `token` is `"FORTHEALLIANCE"` or
  `"FORTHEHORDE"`, `UnitFactionGroup("player")` (looked up at call time, under `pcall`, secret or
  non-string results ignored) `"Alliance"` gives `"FORTHEALLIANCE"`, `"Horde"` gives `"FORTHEHORDE"`;
  anything else (Neutral, nil, a failure) returns the token unchanged. Every other token is returned
  unchanged.
- `RingEmotes.ResetCache()` (for tests only): drops the name map.

### Display (`RingDisplay`, T1)
- `EntryInfo({ kind = "emote", id = token })` with a valid token: `{ kind = "emote", id = token, name =
  RingEmotes.DisplayName(token), displayName = <same>, icon = RingEmotes.ICON, known = true, usable =
  true, onCooldown = false, cooldownSecret = false }`. An invalid token: nil (as today for a bad ID). No
  API calls. The numeric-ID check stays for every other kind.
- `ButtonEntries` keeps `slice-N-id` as the string for kind `"emote"` (today it `tonumber`s every ID).
- The tooltip (`RingFlyoutTooltip.lua`) has no per-kind call for emotes, so it already falls back to
  `ShowName` (name only, spec Behavior 6). No change there beyond a test.
- `Rings.WantedIcon` (the ring macro's icon, spec 009) gets 3750314 for an emote slice 1 through the
  existing `EntryIcon` path. No change beyond a test.

### Adding (`Rings.AddEntry`, T1)
- `Rings.AddEntry(ring, "emote", token)` accepts a string ID for kind `"emote"` only (every other kind
  still needs a number). `ResolveEntry` gives `{ kind = "emote", id = token, name =
  RingEmotes.DisplayName(token) }` for a valid token, else the existing "Couldn't add that." refusal.
  It doesn't check that the token is in Blizzard's lists (spec: a saved token no longer listed still
  works). Duplicate and full refusals are unchanged ("Dance is already in Ring 1.").
- No slash command adds emotes (spec Behavior 7). `/sofa ring list` prints "N. Dance (emote)" through
  the existing `SliceName`.

### Using (`Ring.lua`, T2)
- New attribute `emote-token` on the ring buttons and flick buttons.
- `ACTION_BUILDERS.emote = function(id) return "emote", id end` (no secure action); `SliceAction`
  validates with `RingData.IsValidSliceID(slice.kind, slice.id)`.
- Snippets: `CLEAR_TEXT` also clears `emote-token`; the pre-click's open path clears it with `type`,
  `pet-guid` and `mount-id`; `ACTION_TEXT` gets `elseif kind == "emote" then` clear `type`, set
  `emote-token` to `value`. So the second tap and every flick event clear it before anything can set it.
- `Ring.PerformPickedEmote(button, down)`: nothing on a down click; reads `emote-token`, re-checks it
  with `RingData.IsValidEmoteToken`; swaps it through `ns.RingEmotes.PlayerToken` (looked up at call
  time, under `pcall`; a missing module, a failure or an invalid result keeps the read token); looks up
  `_G.C_ChatInfo` and its `PerformEmote` at call time; calls `pcall(perform, token)` with **exactly one
  argument**; ignores the result; prints nothing; writes no attribute. **In and out of combat** (spec
  P1 passed in combat; unlike pets and mounts there is no combat check). Returns whether it called the
  API (for tests).
- Called once from `OnPostClick` as `Ring.PerformPickedEmote(button, down)` and once from
  `OnFlickPostClick` as `Ring.PerformPickedEmote(flick, false)`, in the same `or` chains as the
  summons, so a click that performed an emote returns early.

### Picker (T3)
- `RingPicker.TABS` and `RingEditorState.PICKER_TABS` get `"emotes"` last (after `"toys"`).
- `RingPicker.Emotes(slices)`: one row per `RingEmotes.Tokens()` entry: `{ kind = "emote", id = token,
  name = RingEmotes.DisplayName(token), icon = RingEmotes.ICON }`, `disabled` when already in the ring,
  sorted by the existing `Order` (lower-cased name, then ID). Added to `LISTS`.
- `RingEditor.PICKER_TAB_LABELS.emotes = "Emotes"`, `RingEditor.EMPTY_TEXTS.emotes = "No emotes to
  show."`.
- Tab sizes stay as today (user decision): `PICKER_TAB_X = 64` after the "Add slice" title,
  `tabPadding` -6, `minTabWidth` 40, `maxTabWidth` 96. See "Wider picker (T3)".

### Wider picker (T3)
- **Need:** each tab is its text + 20 px of art + `tabPadding` (-6), at least 40. At the stub's 6 px per
  character: Items 44, Spells 50, Professions 80, Mounts 50, Pets 40, Toys 40, Emotes 50 = 354 px, so
  the row ends at 64 + 354 = 418. Today's picker is 384 wide (`WIDTH` 600 - `GRID_X` 200 - 16). Real
  fonts were noted at about the stub's size (six tabs about 300 px).
- **Width:** the picker becomes **448 px** (+64), leaving 30 px after the stub row (about 8% headroom for
  real fonts or a wider client font). The editor window is **664 px wide only while the Add slice picker
  is open** (`ring ~= nil and mode == "picker"`), in the same `DrawWindowSize` step that already makes
  it one button row taller; 600 otherwise, the slot picker ("place") included. The window is anchored
  by `"TOP"` to `UIParent`'s centre; while wide its x offset is +32, so the left edge, ring list, grid
  position and Back button stay still and only the right edge moves out. Browse mode, the confirm panel
  (`CONFIRM_W` stays 384), the Style row and the slot picker don't change.
- **What follows from it** (checked in the code): the list and row widths (`PICKER_ROW_W`, from the new
  `Internal.PICKER_WIDTH`), the name width (+64, more room for long names), the note width, the scroll
  bar (at the list's right edge, still 16 px inside the window's right edge) and the centred empty line.
  Unaffected: the focus arrow (anchored to the row's left edge), the rows' height and count, the Back
  button (bottom-left at x 200), the footer (centred under the window, it moves with the window's
  centre), the template's title and close button (follow the window).
- Not chosen: widening the editor always (it leaves 64 px empty beside the grid in browse mode and
  widens the confirm panel), or growing the window on both sides (the ring list would jump 32 px left).
- In-game check (test plan): the seven tabs fit with real fonts and look like Blizzard's; the window
  widening and narrowing as the picker opens and closes looks right; nothing overlaps the window's border.

### Tests
- Stubs are written from the Blizzard export (paths and line numbers in comments), **never copied**:
  the fake emote lists are a short made-up subset of real tokens (e.g. `EmoteList = { "WAVE", "DANCE",
  "BOW" }`, `TextEmoteSpeechList = { "CHEER", "CHARGE", "DANCE", "FORTHEALLIANCE" }`), with a few
  `EMOTEn_TOKEN` / `EMOTEn_CMD1` pairs at the export's indices and a `MAXEMOTEINDEX` above them.
- T1 adds them **opt-in** (e.g. `wow.InstallEmotes(opts)`; `Reset` removes every emote global), so no
  other suite changes. Also `UnitFactionGroup` (returns a test-set `wow.playerFaction`, default
  `"Alliance"`, for `"player"`). T2 adds `C_ChatInfo.PerformEmote`, recording each call's arguments with
  `select("#", ...)` in a list reset by `Reset`, and returning a test-set value.
- `tests/wow_stubs.lua` is at Lua's 200-local limit: nest new helpers in a `do` block or on `M`, never
  as file-level locals.
- `.claude/scripts/check.sh` exits 0 with 0 pending after every task.

## Acceptance criteria map
Each task adds unit tests for its part. The addon-tester puts the in-game parts in the test plan.

| AC | Tasks |
|---|---|
| AC1 | T3 (order, labels, LB/RB, mouse, the stub fit test, the wider picker); in-game fit and the wider window's look in the test plan |
| AC2 | T1 (`RingEmotes.Tokens`: union, dedup, Blizzard tables unchanged); T3 (rows, sort, icon, empty line) |
| AC3 | T1 (`RingEmotes.DisplayName`, both paths, cache); in-game "Dance", "Wave" in the test plan |
| AC4 | T1 (`AddEntry` saves `{ kind = "emote", id }`, duplicate refusal); T3 (A on a row, the slot's icon and name, disabled row) |
| AC5 | T1 |
| AC6 | T2 (faction swap logic itself: T1's `PlayerToken` tests) |
| AC7 | In-game test plan only (T2's feature, added through T3's tab) |
| AC8 | T1 (EntryInfo, tooltip, macro icon, never greyed, `ButtonEntries`); T2 (the flyout/ring display reading the button's emote slices); in game in the test plan |
| AC9 | T3 (TOC already 0.9.4, checked; README "New in 0.9.4" with the emote and dead-target lines, "What it does", "New in 0.9.1" removed; CHANGELOG line) |
| AC10 | Every task |

## Gaps
None. P1, P2 and P3 passed in game on 2026-12-08 (spec "Unproven client behavior").

Noted for the test plan, not gaps:
- P1 pressed the button with a macro `/click`. The flick buttons are pressed by stick-key bindings the
  open snippet makes. Both are plain `SecureActionButtonTemplate` buttons running an insecure
  `PostClick` after a hardware press, and the flick `PostClick` already calls the global `Dismount()` in
  combat (spec 026 test plan A8, passed). Treated as the same case; AC7 checks emotes by flick in combat
  (with `/reload` first).
- Downgrade (spec "Data & SavedVariables"): 0.9.3's `RingData.Normalize` (`CleanSlices`) runs at login
  and drops every saved slice whose kind isn't item/spell/mount/pet/toy or whose ID isn't a positive
  whole number, rewriting the list in place. So going back to 0.9.3 **deletes** emote slices from saved
  data, and the later slices move up. T3 confirms this against the 0.9.3 code and adds the README note.

## Questions for the user
None. The two planning questions (seven-tab fit, the README lines) were answered on 2026-12-08: see the
spec's "Decisions (2026-12-08, user, from planning)" and "Wider picker (T3)" above.
