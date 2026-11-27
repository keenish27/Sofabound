# Tasks for 009: Ring macro icon from slice 1
Spec: docs/specs/009-ring-macro-icon.md

Sensitive areas: T2 changes how the macro that `/click`s Couchcraft's secure ring button from
Blizzard's action bar is created and found (account → character), and it adds macro writes
after ring edits. It's `Sensitive: yes`. T1 is pure rules in `RingData.lua` (a new optional
saved field with load-time cleanup, no migration), so it's `Sensitive: no`.

Execution order: T1 → T2. No new Lua files, so the TOC file list doesn't change. The
`Ring*.lua` file count that `tests/static_spec.lua` asserts (6) stays the same.

Release: the 0.6.1 bump and CHANGELOG entry (AC11) are done by `/build-ticket`'s release step
after T2. There's no task for them.

## Blizzard code on Forever (checked in the export)

Paths are under `/Applications/World of Warcraft/_forever_/BlizzardInterfaceCode/Interface/AddOns/`.
Read them to confirm names. Never copy them into the repo.

| Spec item | What Forever has | File |
|---|---|---|
| `C_Macro.GetSelectedMacroIcon` | In the generated docs: namespace `C_Macro`, `GetSelectedMacroIcon(macroId: luaIndex)` → `textureNum: fileID`, **not nilable**, `SecretArguments = "AllowedWhenUntainted"`. Also `C_Macro.GetMacroName(macroId)` (not needed here) | `Blizzard_APIDocumentationGenerated/UIMacrosDocumentation.lua:5, 26-38` |
| Who reads it | Blizzard's macro icon picker: `C_Macro.GetSelectedMacroIcon(actualIndex)` | `Blizzard_MacroUI/Blizzard_MacroIconSelector.lua:78` |
| Macro limits | `MAX_ACCOUNT_MACROS = 120`, `MAX_CHARACTER_MACROS = 30` | `Blizzard_APIDocumentationGenerated/MacroConstantsDocumentation.lua:10-11` |
| Macro API | `CreateMacro(name, icon, body, perCharacter)`, `EditMacro(index, name, icon, body)`, `GetNumMacros()` → account, character; character macros are indexed after the account range | `Blizzard_MacroUI/Blizzard_MacroUI.lua` (see spec 008 tasks, T8 table row) |

`GetMacroIndexByName` is still not in the export (spec 008 T8's open item).

## What's there already (from spec 008's Records)

- `Couchcraft/Rings.lua` holds the whole `/cc ring` handler, including `Macro(ring)`,
  `HasMacroAPIs`, `MaxAccountMacros`, `FindAccountMacro` and `ReuseMacro`, plus `Add`,
  `Remove`, `Clear` and `Rebuild`. Macro APIs are read at call time; a missing one only makes
  `/cc ring macro` print `Rings.NO_MACROS_TEXT`. Required set: `CreateMacro`, `EditMacro`,
  `GetNumMacros`, `PickupMacro`, plus either `GetMacroIndexByName` or `GetMacroInfo`.
- `Rings.MACRO_ICON = 134400` is the current create icon.
- `tests/wow_stubs.lua`: the macro fakes are opt-in via `wow.InstallMacros()`. They provide
  `wow.macros.account` / `.character` (sorted by name, like the client), `wow.macroCalls`
  (every create/edit), `wow.cursor`, `wow.FillAccountMacros(n)`, combat refusal (recorded in
  `wow.blocked`), and a create that raises when a list is full. Character indices are
  `120 + i`.
- `tests/static_spec.lua` bans the literals `"CouchcraftRing1"` and `"CC Ring 1"` anywhere in
  `Couchcraft/`. Every message that names the macro must build the name from
  `ring.names.macro`.
- `RingDisplay.EntryInfo` falls back to the **path** `RingDisplay.QUESTION_MARK`, not to
  `134400`. So the wanted icon (spec rule 5) can't just reuse `EntryInfo().icon`. See design
  decision 2.

## Design decisions made here

1. **Pure rules go in `RingData`** (no WoW calls), so they're unit-testable:
   - `RingData.QUESTION_MARK_ICON = 134400` and
     `RingData.QUESTION_MARK_PATH = "Interface\\Icons\\INV_Misc_QuestionMark"`.
   - `RingData.IsValidMacroIcon(v)`: a positive integer number (same bound as slice IDs) or a
     non-empty string.
   - `RingData.IsQuestionMark(v)`: `v == 134400`, or a string equal to the path,
     case-insensitive.
   - `RingData.IsCouchcraftIcon(current, saved)`: `IsQuestionMark(current)`, or `current ~= nil`
     and `current == saved` with `saved` a valid macro icon. Anything else, `nil` included,
     is false.
2. **Wanted icon** (in `Rings.lua`, since it calls WoW APIs). For slice 1, call
   `C_Item.GetItemIconByID(id)` or `C_Spell.GetSpellTexture(id)` through the existing
   `CallAPI`. Use the result only if it's not a secret value (`issecretvalue`) and
   `RingData.IsValidMacroIcon` accepts it. Otherwise, or with an empty ring, use `134400`.
3. **Current icon**: `C_Macro.GetSelectedMacroIcon(index)` when `C_Macro` is a table and the
   function exists (pcall). Otherwise `select(2, GetMacroInfo(index))` when `GetMacroInfo`
   exists. A secret result, an error, or no way to read it gives `nil`, and a `nil` current
   icon is **never** Couchcraft's. Unknown means hands off.
4. **A set succeeded** when the `pcall` didn't raise and the call returned a number ≥ 1. That
   matches spec 008's create check, and the stub returns nil when an edit fails. Only then is
   `record.macroIcon` saved. After a successful edit, use the returned index for anything that
   follows (`PickupMacro`).
5. **Finding the character macro** (spec rule 2): `GetMacroIndexByName(name)` is used only when
   it returns an index in `MAX_ACCOUNT_MACROS + 1 .. MAX_ACCOUNT_MACROS + MAX_CHARACTER_MACROS`.
   Otherwise scan `MAX_ACCOUNT_MACROS + 1 .. MAX_ACCOUNT_MACROS + min(numCharacter,
   MAX_CHARACTER_MACROS)` with `GetMacroInfo`. If `GetMacroInfo` is missing and the name lookup
   gave an account index, the character macro is treated as not found. Blizzard's own macro UI
   needs `GetMacroInfo`, so that case is theoretical. Limits come from
   `Constants.MacroConsts`, with fallbacks of 120 and 30.
6. **Detecting the old account macro** reuses the existing account lookup (`FindAccountMacro`).
   It's read-only: no `EditMacro`, `DeleteMacro` or icon work ever targets an account index.
7. **One `EditMacro` per `/cc ring macro` rerun.** When both the body is stale and the icon
   should change, use one call: `EditMacro(index, nil, icon, body)`. When only the body is stale
   and the icon is the player's, use `EditMacro(index, nil, nil, body)`. When nothing differs,
   make no call.
8. **The icon after a ring edit** is one helper, e.g. `SyncMacroIcon(ring)`. `Add`, `Remove` and
   `Clear` call it after a successful edit and `Rebuild`. It prints nothing. When macro APIs are
   missing or no character macro exists, it returns without any macro write call. It works from
   `ring.record`, not from button attributes, so a deferred rebuild doesn't matter.
9. **Order of chat lines** for `/cc ring macro`: the outcome line first (the cursor line, or
   slots full, or failed), then the "older account macro" line when one exists. That line is
   printed once per run in every outcome after the API check.

## T1: Add the macro-icon rules and `macroIcon` cleanup to RingData
- Depends on: none
- Files: Couchcraft/RingData.lua (edit), tests/ring_data_spec.lua (edit)
- Do:
  - Add the constants and functions from design decision 1: `QUESTION_MARK_ICON`,
    `QUESTION_MARK_PATH`, `IsValidMacroIcon`, `IsQuestionMark`, `IsCouchcraftIcon`. All are
    pure, and none raises on any input type.
  - `RingData.Normalize`: for each **usable** record, after `CleanSlices`, set
    `record.macroIcon = nil` when it's present and fails `IsValidMacroIcon`. Leave a valid one
    as it is (same value, same type). Records that are ignored (bad or duplicate ID) stay
    untouched, as now.
  - Update the file's header comment to mention the macro-icon rules (spec 009).
- Acceptance:
  - AC9 (unit): Normalize keeps `macroIcon = 135432` and `macroIcon = "Interface\\Icons\\Foo"`.
    It drops a table, `0`, `-5`, `1.5`, `""`, `true`, and a function, and never raises. Slices
    and other fields of the record are unchanged. An ignored duplicate record's bad
    `macroIcon` is left in place.
  - AC4/AC6 (rule part, unit): `IsCouchcraftIcon` is true for `134400`, for the path in any
    case (`"interface\\icons\\inv_misc_questionmark"`), and for `current == saved`. It's false
    for a different number or string, for `nil` current, for `saved` nil or invalid, and for a
    number vs. a string of the same digits.
  - Loading with a saved record that has no `macroIcon` (upgrade from 0.6.0) leaves it absent.
- Tests: tests/ring_data_spec.lua, new `describe` blocks for the above.
- Sensitive: no (pure rules; a new optional saved field that is cleaned on load, no migration
  of existing data)
- Status: done
- Record:
  - Completed: 2026-11-27
  - Files: Couchcraft/RingData.lua (edit), tests/ring_data_spec.lua (edit)
  - Review rounds: 2 (round 1: upgrade-from-0.6.0 test didn't seed saved data — fixed with
    seeded-load tests for a missing and a valid `macroIcon`; also moved the macro-icon block out
    of the Slices section and noted callers must pass non-secret values; round 2: approved)
  - Coder model: sonnet
  - Security: not required (Sensitive: no)
  - Tests: added IsValidMacroIcon / IsQuestionMark / IsCouchcraftIcon / Normalize cases and
    seeded-load tests, luacheck clean, busted 885 passing, 0 pending
  - Open nits: the plain `--` non-secret comment above `IsCouchcraftIcon` splits its `---` doc
    block; `RingDisplay.QUESTION_MARK` and `Rings.MACRO_ICON` duplicate the RingData constants
    (carry to T2)
  - Unverified: none
  - Carry to T2: use `RingData.QUESTION_MARK_ICON` / `QUESTION_MARK_PATH` instead of
    `Rings.MACRO_ICON`; pass only non-secret values to `IsQuestionMark` / `IsCouchcraftIcon`.

## T2: Make `/cc ring macro` a character macro and keep its icon on slice 1
- Depends on: T1
- Files: Couchcraft/Rings.lua (edit), .luacheckrc (edit: `C_Macro`, with a spec 009 comment;
  update the macro comment block for character macros and `MAX_CHARACTER_MACROS`),
  tests/wow_stubs.lua (edit), tests/stubs_spec.lua (edit), tests/ring_commands_spec.lua (edit)
- Do:
  - **Rings.lua, `/cc ring macro`** (spec rules 1 to 4 and 7, design decisions 2 to 7, 9):
    - Add `Rings.CHAR_MACROS_FULL_TEXT = "All character macro slots are full. Delete one and
      try again."`, `Rings.MACRO_CHAR_FALLBACK_MAX = 30` and an old-account-macro text built
      from the name: `"An older account macro named " .. name .. " also exists. It still
      works, but you can delete it in /macro."` (no `CC Ring 1` literal; it's banned by the
      static check). Replace `Rings.MACRO_ICON` with `RingData.QUESTION_MARK_ICON`, or keep it
      as an alias. Remove `Rings.MACROS_FULL_TEXT` (account) if nothing uses it any more.
    - Find the existing **character** macro (decision 5).
    - Found: work out the body fix and the icon change per decision 7. The icon changes when
      `IsCouchcraftIcon(current, record.macroIcon)` and `current ~= wanted`. Make the single
      `EditMacro` call, saving `macroIcon = wanted` when it succeeded with an icon in it
      (decision 4). A failed or raising edit prints `Rings.MACRO_FAILED_TEXT`, as now.
    - Not found: if `GetNumMacros()`'s second return ≥ the character limit, print the full
      text and stop. Otherwise `pcall(CreateMacro, name, wanted, body, true)`. On success,
      save `macroIcon = wanted`.
    - Then `PickupMacro(index)` and the cursor line, unchanged.
    - Old account macro: print the line when the account lookup finds one (decisions 6, 9).
  - **Rings.lua, after edits**: add `SyncMacroIcon(ring)` (decision 8). It needs the macro
    APIs (`HasMacroAPIs`) and the character macro (decision 5). When the icon is Couchcraft's
    and differs from the wanted one, it calls `pcall(EditMacro, index, nil, wanted)` and saves
    on success. Call it from `Add`, `Remove` and `Clear` only after they succeed. No chat
    output. Refused edits (duplicate, full, bad slice, unknown name) never reach it.
  - Update the Rings.lua header comment: a character macro now; the icon rules; account
    macros are never edited.
  - **Stubs (tests/wow_stubs.lua)**:
    - `InstallMacros()` also installs `C_Macro = { GetSelectedMacroIcon = fn }`, which returns
      the stored `icon` of the macro at that index (nil for an empty index).
    - Add `C_Macro` to `INSTALLED`, so `Reset` removes it.
    - Add `M.FillCharacterMacros(count)`, like `FillAccountMacros`.
    - Add an optional `DeleteMacro` spy that records into `M.macroCalls` with
      `kind = "delete"`, so AC2 can assert it's never called. Keep `GetMacroIndexByName`'s
      "first match, account first" behaviour: it's what makes spec rule 2 matter.
  - **tests/stubs_spec.lua**: stub tests for `GetSelectedMacroIcon`, `FillCharacterMacros` and
    `Reset`. Add export fidelity checks (pending without the export) that
    `UIMacrosDocumentation.lua` contains `Name = "GetSelectedMacroIcon"` and `Namespace =
    "C_Macro"`, and that `Blizzard_MacroIconSelector.lua` contains
    `C_Macro.GetSelectedMacroIcon(`.
  - **tests/ring_commands_spec.lua**: rewrite the spec 008 `macro (AC1)` block for character
    macros. Don't just delete the old assertions: account → character, the account-full case
    → the character-full case, and "ignores a character macro" → "ignores an account macro".
    Keep the missing-API, `Constants` fallback, no-`GetMacroIndexByName`, no-`GetMacroInfo`,
    raising-`CreateMacro` and combat cases, adapted to the character macro.
- Acceptance (all unit, with `wow.InstallMacros()`):
  - AC1: with no character macro, `macro` on an empty ring makes one `CreateMacro("CC Ring 1",
    134400, "/click CouchcraftRing1", true)` call (check `wow.macroCalls` and
    `wow.macros.character`). The record's `macroIcon` is `134400`, and `wow.cursor` is that
    macro at index `121`. With item 111 in slice 1 (`wow.items[111].icon = 5001`), the icon is
    `5001`.
  - AC2: with an account `CC Ring 1` and no character macro, `macro` creates a character
    macro. No `macroCalls` entry is an edit or delete of an account index, and the account
    macro's name, icon and body are unchanged. The output has the "older account macro" line
    exactly once. Without an account macro, that line is absent. Also with
    `GetMacroIndexByName` returning the account index first, the character macro is still
    found by the scan (put both in place, rerun, no second create).
  - AC3: `FillCharacterMacros(30)` with no `CC Ring 1` among them → the full text, no
    `macroCalls`, no cursor. A full character list that already holds `CC Ring 1` is still
    reused. `Constants` missing → the fallback of 30 applies.
  - AC4: rerun on an existing character macro whose icon is `134400`, then one whose icon
    equals the saved `macroIcon`: each gets slice 1's icon and `macroIcon` is updated. An icon
    of `999` (player's): unchanged, `macroIcon` unchanged, and a stale body is still fixed with
    `EditMacro(index, nil, nil, body)`. Body and icon both needing a change → exactly one
    `EditMacro`. Nothing differs → no `macroCalls`.
  - AC5: after `macro` on an empty ring:
    - `add 111` → the icon becomes item 111's icon;
    - `add 222` (slice 1 unchanged) → no new `macroCalls`;
    - `remove 1` → item 222's icon;
    - `clear` → `134400`.

    Each time, `macroIcon` follows, and the chat output equals the spec 008 text (no extra
    line).
  - AC6: with the macro's icon set by hand to `999`, `add`, `remove`, `clear` and `macro`
    never change it. Then set it to `134400` (and, in a second case, to the path string), and
    the next `add` applies slice 1's icon.
  - AC7: slice 1 a known spell (`wow.spells[id].icon`) → `C_Spell.GetSpellTexture`'s value is
    used, at `macro` and after `add`.
  - AC8:
    - no character macro → `add` / `remove` / `clear` leave `macroCalls` empty and print only
      the spec 008 lines;
    - macro APIs not installed → edits work, no error;
    - `C_Macro = nil` (and, separately, `C_Macro = {}`) → `GetMacroInfo`'s icon decides
      ownership;
    - a raising `EditMacro` during `add` → `macroIcon` unchanged, the slice saved, the button
      attributes updated, and "Added …" printed;
    - an `EditMacro` returning nil → `macroIcon` unchanged;
    - an icon lookup returning nil or a secret value → `134400`.
  - Every macro write is refused in combat, as before: `macro` in combat prints
    `Rings.COMBAT_TEXT` with no `wow.blocked`.
  - Static: `tests/static_spec.lua` still passes (no `CC Ring 1` literal, 6 `Ring*.lua`
    files). luacheck clean; busted with the export reports 0 pending.
- Tests: tests/ring_commands_spec.lua (rewritten macro block, new icon blocks),
  tests/stubs_spec.lua (stub + export checks).
- Sensitive: yes (changes the macro that `/click`s the secure ring button from Blizzard's
  action bar: character vs. account, finding it, writes after ring edits; combat refusal)
- Status: done
- Record:
  - Completed: 2026-11-27
  - Files: Couchcraft/Rings.lua (edit), Couchcraft/RingDisplay.lua (edit), .luacheckrc (edit),
    tests/wow_stubs.lua (edit), tests/stubs_spec.lua (edit), tests/ring_commands_spec.lua (edit)
  - Review rounds: 1 (code review approved; accepted the coder's calls: a body-only EditMacro
    returning nil still counts as done, GetSelectedMacroIcon nil/error = unreadable with no
    GetMacroInfo fallback, pcall + type/secret checks on macro reads, GetMacroIndexByName used
    only inside the searched range, Rings.MACRO_ICON / MACROS_FULL_TEXT removed and
    RingDisplay.QUESTION_MARK points at RingData.QUESTION_MARK_PATH)
  - Coder model: opus (sensitive)
  - Security: PASS (no findings above low)
  - Tests: ring_commands_spec macro block rewritten for character macros plus new macro-icon
    block (AC1–AC8, combat); stubs_spec checks for C_Macro.GetSelectedMacroIcon,
    FillCharacterMacros, DeleteMacro spy and export fidelity; luacheck clean, busted 917
    passing, 0 pending
  - Open nits: `MacroCounts` (~Rings.lua:602) and `WrittenIndex` don't guard secret values
    before `tonumber`/`>=` (would only raise a visible error); the "EditMacro returning nil
    leaves macroIcon unchanged" test uses a no-op EditMacro, so it can't prove the icon changed
    but wasn't saved; `FindMacro` could use a comment on the no-GetMacroInfo + account-first
    lookup case (accepted by decision 5)
  - Unverified: C_Macro.GetSelectedMacroIcon on Forever and its question-mark value;
    CreateMacro(..., true) landing at index ≥ 121 and PickupMacro on it; EditMacro(index, nil,
    icon) changing only the icon and returning the index (check the icon updates on a second
    ring edit); GetItemIconByID right after login; GetMacroIndexByName on Forever

## Gaps
None. Mapping:
- AC1 → T2 (unit)
- AC2 → T2 (unit)
- AC3 → T2 (unit)
- AC4 → T1 (ownership rule), T2 (unit)
- AC5 → T2 (unit)
- AC6 → T1 (ownership rule), T2 (unit)
- AC7 → T2 (unit)
- AC8 → T2 (unit)
- AC9 → T1 (unit)
- AC10 → manual only (addon-tester's in-game plan)
- AC11 → `/build-ticket` release step (patch bump 0.6.0 → 0.6.1, no task, as with spec 008's
  AC21). addon-tester checks that the TOC matches CHANGELOG.

## Questions for the user
None block the work. Decisions above that a user might want to overrule:
- **A macro write counts as successful only when it returns an index** (decision 4). If
  Forever's `EditMacro` sets the icon but returns nothing, Couchcraft won't record it. The next
  edit would then see an icon that's neither the question mark nor the saved one and treat it as
  the player's. It stays that way until the player picks the question mark. Check in game
  (AC10): an item icon still updates on the **second** ring edit.
- **An unreadable current icon counts as the player's** (decision 3). That covers a missing
  `C_Macro` plus a missing `GetMacroInfo`, or a secret value. Couchcraft then never changes
  the icon on that macro. The spec doesn't cover this case; this is the cautious reading.
- **Message order** (decision 9): the "older account macro" line comes after the outcome line,
  in every outcome, the "slots full" one included.

## Unverified on Forever (for addon-tester's in-game plan)
- `C_Macro.GetSelectedMacroIcon` exists and returns `134400` (or a path) for a question-mark
  macro and the set file ID for others. Record which form appears.
- `CreateMacro(…, true)` makes a **character** macro (shown on `/macro`'s character tab) and
  returns an index above 120. `PickupMacro` on that index puts it on the cursor.
- `EditMacro(index, nil, icon)` changes only the icon, and its return value is the index
  (decision 4).
- `C_Item.GetItemIconByID` gives an icon for a bag item right after login, before item data
  loads.
- Whether `GetMacroIndexByName` exists, and which lookup path runs (carried over from spec 008).
