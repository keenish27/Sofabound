# Tasks for 008: Controller item ring (one ring, tap to open, tap to use)
Spec: docs/specs/008-controller-item-ring.md

Sensitive areas: the ring's secure button, the restricted snippets, the shared secure header,
the state driver, the B binding made from secure code, and the macro whose `/click` connects
Blizzard's action bar to Couchcraft. T5, T6, T7 and T8 are `Sensitive: yes`. T1 to T3 are
pure logic or slash-command text, and T4 is test stubs only, so they're `Sensitive: no`.

Execution order: T1, T2, T3, T4 (no dependencies between them) → T5 → T6 → T7 → T8.
T1 to T4 touch different files, except that T1, T2 and T3 each add one line to
`Couchcraft/Couchcraft.toc`. They can run in any order, but run them one at a time in a
single working tree.

Release: the 0.6.0 bump and CHANGELOG entry (AC21) are done by `/build-ticket`'s release step
after T8. There's no task for them.

**TOC order when all tasks are done** (each task adds its own line in this position):
`… AHBuyConfirm.lua, RingMath.lua, RingData.lua, RingCommands.lua, RingDisplay.lua, Ring.lua,
Rings.lua, Settings.lua`.

## Blizzard code on Forever (checked in the export)

Paths are under `/Applications/World of Warcraft/_forever_/BlizzardInterfaceCode/Interface/AddOns/`.
Read them to confirm names. Never copy them into the repo.

| Spec item | What Forever has | File |
|---|---|---|
| Stick data | `GamePadMappedState` = `{ deviceID?, name?, labelStyle?, stickCount, buttons, axes, sticks }`; `GamePadStick` = `{ x, y, len }`, all non-nil numbers. **`x`/`y` exist**, which answers half of the spec's first Open question | `Blizzard_APIDocumentationGenerated/GamePadDocumentation.lua:387-446` |
| `GetGamePadState()` in restricted code | `ENV.GetGamePadState()` returns `C_GamePad.GetDeviceMappedState()` (raw table). `C_GamePad` itself **isn't** in the restricted env, so `StickIndexToConfigName` **can't** be called from a snippet. The stick index is picked out of combat and stored as an attribute | `Blizzard_RestrictedAddOnEnvironment/RestrictedEnvironment.lua:176-182` |
| Restricted math | `math = math` is in the restricted scope (radians). The bare globals `atan2`, `sin` etc. are there too, but in WoW those use **degrees**. The shared angle source must use `math.*` only | `RestrictedEnvironment.lua:24-60` |
| Handle methods | `SetAttribute` (name can't start with `_`; values string/number/boolean/nil/frame handle), `ClearBindings`, `ClearBinding`, `SetBindingClick(priority, key, name, button)` (name can't contain `:`), `EnableGamePadStick`, `IsGamePadStickEnabled` | `Blizzard_RestrictedAddOnEnvironment/RestrictedFrames.lua:175, 522-560, 643` |
| Secure handlers | `SecureHandlerWrapScript(frame, script, header, preBody, postBody)`, `SecureHandlerExecute(frame, body)`, `SecureHandlerSetFrameRef(frame, label, ref)`; templates `SecureHandlerBaseTemplate`, `SecureHandlerStateTemplate`, `SecureHandlerClickTemplate`; `RegisterStateDriver(frame, state, values)` | `…/SecureHandlers.lua:602, 680, 702`; `…/SecureHandlerTemplates.xml:6-29`; `…/SecureStateDriver.lua:26` |
| `/click` | Parses `name [mouseButton [down]]`; `down` defaults to **false**; it refuses buttons with `HasAccessConstraints()` or the `ScriptedInput` forbidden aspect, then calls `button:Click(mouseButton, down)` | `Blizzard_ChatFrameBase/Shared/SlashCommands.lua:728-740` |
| Key down/up | `SecureActionButton_OnClick` acts when `(down and useOnKeyDown) or (not down and not useOnKeyDown)`; `useOnKeyDown` = the attribute, else the `ActionButtonUseKeyDown` CVar. So with `useOnKeyDown = false` set on the button, a `/click` (down = false) acts under **either** CVar value | `Blizzard_FrameXML/SecureTemplates.lua:792-826` |
| Macro API | `CreateMacro(name, icon, body, perCharacter)`, `EditMacro(index, name, icon, body)`, `GetNumMacros()` → account, character, `PickupMacro(index)` are used by Blizzard's macro UI. `GetMacroIndexByName` isn't used there (still the classic global; unverified). Limits: `Constants.MacroConsts.MAX_ACCOUNT_MACROS = 120`, `MAX_CHARACTER_MACROS = 30`; the macro body box has `letters="255"`. The **name length limit isn't in the export** (the spec's assumed 16 stays unverified) | `Blizzard_MacroUI/Blizzard_MacroIconSelector.lua:52, 109-112`; `Blizzard_MacroUI/Blizzard_MacroUI.lua:166-194`; `Blizzard_APIDocumentationGenerated/MacroConstantsDocumentation.lua:10-11` |
| Item/spell APIs | `C_Item.GetItemCount`, `GetItemIconByID`, `GetItemCooldown`, `GetItemInfoInstant`, `GetItemNameByID`, `RequestLoadItemDataByID`; `C_Spell.GetSpellCooldown`, `GetSpellName`, `GetSpellTexture`, `IsSpellUsable`, `GetSpellLink`, `GetSpellIDForSpellIdentifier`; `C_SpellBook.IsSpellKnown`, `IsSpellInSpellBook`; `C_Container.GetContainerNumSlots`, `GetContainerItemID` | `Blizzard_APIDocumentationGenerated/{Item,Spell,SpellBook,Container}Documentation.lua` |
| Window-open signals | `GetUIPanel(key)` (`UIParentPanelManager.lua:946`), `IsAnyBagOpen()` (`Blizzard_UIPanels_Game/Mainline/ContainerFrame.lua:2235`) | as listed |
| Blizzard wheel art | Atlases in Blizzard's own XML: `gamepad-radial-menu-wheelbg`, `gamepad-radial-menu-selected`, `gamepad-radialgamemenu-cursorbg-neutral`, `gamepad-radial-menu-disabled`. Only the **names** are used, through `ControllerUI.HasAtlas`. Couchcraft never loads or inherits the radial templates | `Blizzard_Gamepad/UI/Radials/GamepadRadial.xml:38, 132, 152, 159` |

## Design decisions made here

1. **The shared angle source.** `RingMath.PICK_SLICE_SOURCE` is one Lua statement block. It
   reads the locals `x, y, n, dead` and assigns `slice` (nil when the stick is inside the dead zone).
   - It uses only `math.atan2`, `math.floor`, `math.sqrt` and `math.pi`, with no `function`
     keyword, no table constructors and no globals. That way it runs unchanged in the
     restricted environment.
   - The insecure side compiles it once with
     `loadstring("local x, y, n, dead = ...; local slice; " .. SRC .. " return slice")`.
     `loadstring` is a Lua 5.1 base function and Blizzard's own code uses it
     (`SlashCommands.lua`, `Dump.lua`).
   - The secure snippet is built by string concatenation around the same `SRC`.
   - The math: angle `a = math.atan2(x, y)`, which is 0 at the top and grows clockwise when
     +x is right and +y is up. Normalize it to `[0, 2π)`. Slice width `w = 2π/n`;
     `slice = math.floor((a + w/2) / w) % n + 1`. Slice 1 is **centered** on the top. On an
     exact boundary the slice clockwise of it wins.
   - The dead zone is `sqrt(x² + y²) < dead`, with `RingMath.DEAD_ZONE = 0.5` (a constant,
     tuned in game).
   - `RingMath.Y_SIGN = 1` is baked into the source string. If the in-game check shows +y is
     down, flipping it fixes both sides at once.
2. **One shared secure header for all rings.** It's an unnamed `SecureHandlerStateTemplate`
   frame created by `Ring.lua` on first use. It holds:
   - `ring-count` and a frameref `ring-<n>` for each registered ring button. Each ring button
     carries framerefs to its own frame and close button.
   - `rings-enabled` (boolean), set out of combat.
   - `stick-index`: the 1-based index into `state.sticks` of the stick whose
     `C_GamePad.StickIndexToConfigName(i - 1)` is `"Camera"`. It's picked out of combat,
     with a fallback of 2.
   - One close snippet, stored as a header attribute and run with `RunAttribute`. It hides
     the frame, calls `EnableGamePadStick(false)`, clears the bindings on the frame handle and
     sets `open` = false. The ring's second tap, its close button, the state driver and
     "close the other rings on open" all call it.
   - A new ring only registers itself: it increments `ring-count` and sets its frameref.
3. **The tap filter.** The ring button has `useOnKeyDown = false`. The pre-click snippet
   **ignores clicks with `down == true`** (it returns `false`), so a tap toggles exactly once:
   - the macro sends a plain `/click CouchcraftRing<ID>`, so `down` is false;
   - with `useOnKeyDown = false`, Blizzard's template also acts on that same up click under
     both CVar values.

   This is AC13's unit-test basis. The in-game check is still needed for the gamepad action
   bar.
4. **Opening returns `false`.** The open path of the pre-click returns `false`, which cancels
   the click, so nothing can be used by the opening tap. The use path copies
   `slice-N-type` / `slice-N-value` into `type` plus `item` or `spell`, or clears `type`, then
   lets the click go through.
5. **The ring frame is protected** (`SecureFrameTemplate`), centered on `UIParent`, hidden at
   creation, and never anchored to a Blizzard frame. Its slices, highlight and text are plain
   unprotected children (`RingDisplay.lua`). An unprotected child's `OnShow` / `OnUpdate`
   refreshes the display (textures and font strings only), so it works when the secure code
   shows the frame in combat.
6. **Closing from insecure code** (window open, cinematic, settings off, an edit) runs the
   same close snippet through `SecureHandlerExecute` on the header, only out of combat. In
   combat it marks the close as pending, and `PLAYER_REGEN_ENABLED` runs it.
7. **The state driver** runs on the header: `RegisterStateDriver(header, "ringblock",
   "[dead][vehicleui][petbattle] block; open")`. `_onstate-ringblock` closes every ring when
   the state becomes `block`, and the open path refuses while `state-ringblock == "block"`.
   This works in and out of combat.
8. **Window-open detection** (out of combat, read-only) is a throttled 0.2 s `OnUpdate` on a
   private Couchcraft frame that runs only while a ring is open. A window counts as open when
   any of these is true, each looked up at call time and skipped when missing:
   - `GetUIPanel("left" | "center" | "right" | "doublewide" | "fullscreen")` returns non-nil;
   - any frame named in `UISpecialFrames` is shown;
   - `IsAnyBagOpen()` is true;
   - `GameMenuFrame:IsShown()`;
   - `WorldMapFrame:IsShown()`.

   Couchcraft never adds its own frames to `UISpecialFrames`. Doing so would let Blizzard's
   Escape handling hide a protected frame from insecure code.
9. **Saved data defaults.** `ns.CHAR_DB_DEFAULTS.rings = { list = {} }` and
   `ns.DB_DEFAULTS.rings = { enabled = true }`. Ring 1 is **not** in the merged default, since
   `MergeDefaults` would merge it into whatever record sits at `list[1]`.
   `RingData.Normalize(rings)` adds ring `1` when it's missing, editing the table in place.
10. **Adding items without the cache.** Item links, `item:ID` and numbers are validated with
    `C_Item.GetItemInfoInstant`, which needs no cache. The name in the confirmation message
    comes from `C_Item.GetItemNameByID`, or `item:<id>` while uncached; the icon fills in on
    `GET_ITEM_INFO_RECEIVED` / `ITEM_DATA_LOAD_RESULT`.
    - Name lookup scans the bag slots. Items whose name isn't cached yet can't match: request
      them, and the "nothing matches" message asks the player to try again in a moment.
    - There's no deferred add.
11. **The global cooldown doesn't grey a slice.** Treat it as "on cooldown" only when the
    cooldown isn't the GCD: the info's `isOnGCD` is true, or the duration is ≤ 1.5 s when that
    field is absent. Cooldown values that are secret (`issecretvalue`) are never compared.
    They go straight to the cooldown widget, and that slice doesn't grey for cooldown.
12. **Missing APIs.** If any API the secure core needs is missing at init, rings turn off with
    one chat message: `SecureHandlerWrapScript`, `SecureHandlerExecute`,
    `SecureHandlerSetFrameRef`, `RegisterStateDriver`, `C_GamePad.GetDeviceMappedState`, or
    `CreateFrame` raising on a template. A missing **macro** API only makes `/cc ring macro`
    print that it's unavailable, so a hand-made macro still works.
13. **The stub fake of the restricted environment (T4)** is written from how the API is
    documented and observed (handle methods, snippet signatures, header environments). It's
    not Blizzard's `SecureHandlers.lua` and it's not a near-copy. Loading the real files isn't
    practical: they depend on client internals such as `GetFrameHandle`, `rtable` and
    `issecure`. The fake **raises on any handle method it doesn't emulate**, so a snippet
    can't quietly depend on something the tests don't cover.

## T1: Add RingMath: the shared angle source and slice layout
- Depends on: none
- Files: Couchcraft/RingMath.lua (new), Couchcraft/Couchcraft.toc (edit: add `RingMath.lua`
  after `AHBuyConfirm.lua`), tests/ring_math_spec.lua (new)
- Do:
  - `local addonName, ns = ...`; `ns.RingMath = {}`. Pure: no WoW API calls.
  - `RingMath.DEAD_ZONE = 0.5`, `RingMath.MAX_SLICES = 8`, `RingMath.Y_SIGN = 1`.
  - `RingMath.PICK_SLICE_SOURCE`: the statement block from design decision 1. Header comment:
    it's shared verbatim with the secure snippet, so use only `math.*` (radians, not WoW's
    degree globals), no `function`, no `{}`, no other globals; changing it changes both sides.
  - `RingMath.PickSlice(x, y, n, dead)`: compiled once at file load from
    `PICK_SLICE_SOURCE` with `loadstring`. Before calling the chunk, guard the inputs: return
    nil for non-number `x` / `y`, `n` not an integer in 1..8, or a non-number `dead`
    (default `DEAD_ZONE`).
  - `RingMath.SnippetFragment()`: returns the exact text the secure snippet embeds (the same
    `PICK_SLICE_SOURCE`), so T5 never retypes the math.
  - `RingMath.SlicePosition(i, n, radius)` returns `x, y` offsets from the center for slice `i`
    at angle `(i - 1) * 2π / n` clockwise from the top: `x = radius * sin`, `y = radius * cos`.
    Invalid input returns nil.
- Acceptance:
  - AC7 (unit): for every N = 1..8, each slice's center angle returns that slice; angles just
    either side of each boundary return the two neighbours; an exact boundary returns the
    clockwise slice; N = 1 returns 1 for any stick outside the dead zone; inside the dead zone
    (including 0, 0 and just under `DEAD_ZONE`) returns nil; top = 1 and clockwise order
    (right of top is slice 2 for N ≥ 2).
  - AC7 (static): `PICK_SLICE_SOURCE` contains no `function`, no `{`, and no bare
    `atan2(` / `sin(` / `cos(` without the `math.` prefix. `SnippetFragment()` equals it.
  - AC2 (layout unit): `SlicePosition` puts slice 1 straight up and the others evenly
    clockwise for N = 1..8.
  - AC22.
- Tests: tests/ring_math_spec.lua covering the above, plus bad inputs (nil, strings,
  N = 0 / 9 / 2.5).
- Sensitive: no
- Status: done
- Record:
  - Completed: 2026-11-26
  - Files: Couchcraft/RingMath.lua (new), tests/ring_math_spec.lua (new), Couchcraft/Couchcraft.toc (edit)
  - Review rounds: 1 (approved first round; three nits only)
  - Coder model: sonnet
  - Security: not required (Sensitive: no)
  - Tests: added tests/ring_math_spec.lua (14 tests), luacheck clean, busted 512 passing, 0 pending
  - Open nits: static test checks only `{` while Blizzard rejects `[{}]` (tests/ring_math_spec.lua:99); `loadstring` result not wrapped in `assert` (RingMath.lua:33)
  - Unverified: +y = up on a real Forever stick (`Y_SIGN` is the single switch)
  - Carry to T5: Blizzard rejects `function` and `{`/`}` anywhere in the whole snippet body, comments included. Declare `local slice` and give `x, y, n, dead` values before `SnippetFragment()`.

## T2: Add RingData: ring IDs, names, saved-data rules and the grey decision
- Depends on: none
- Files: Couchcraft/RingData.lua (new), Couchcraft/Couchcraft.toc (edit: add `RingData.lua`
  after `RingMath.lua`), tests/ring_data_spec.lua (new)
- Do:
  - `ns.RingData = {}`. Pure: no WoW API calls. It adds the saved-data defaults from design
    decision 9 to `ns.DB_DEFAULTS` / `ns.CHAR_DB_DEFAULTS`, which are plain table writes.
  - **IDs**:
    - `RingData.IsValidID(id)`: a string of 1 to 8 characters matching `^[A-Za-z0-9]+$`,
      written out, not `%w`; it isn't a reserved name.
    - `RingData.RESERVED` = `add`, `remove`, `list`, `clear`, `macro`, `help`, compared
      lowercased.
    - `RingData.Key(id)` is `id:lower()`.
    - `RingData.ID_RULES_TEXT`: "Ring IDs are 1-8 letters or digits, with no spaces or symbols."
      (exact wording is the coder's choice; it must mention letters/digits, 1-8 and no spaces).
  - **Names** (`RingData.Names(id)`): returns `{ button = "CouchcraftRing" .. id,
    frame = "CouchcraftRing" .. id .. "_Frame", close = "CouchcraftRing" .. id .. "_Close",
    macro = "CC Ring " .. id, display = "Ring " .. id }`. Raises on an invalid ID, which
    should be unreachable. The only `1` constant is `RingData.DEFAULT_ID = "1"`.
  - **Normalize** (`RingData.Normalize(rings)`, in place, returns `rings`):
    - Make `rings.list` a table.
    - For each record, drop slices whose `kind` isn't `"item"` / `"spell"`, whose `id` isn't a
      positive integer, and anything past slice 8. Compact the list, keeping the order.
    - Ignore records with a missing or invalid `id`, or a case-insensitive duplicate of an
      earlier record. Ignored means not returned as a usable ring. Leave the record in the
      saved list untouched, so no data is lost.
    - Valid records other than `1` keep their slices, after the same cleanup.
    - Append `{ id = "1", slices = {} }` when no ring `1` exists.
    - Return value: `rings`, plus a list of the usable records in order.
    - Never raises on garbage (non-table records, non-table slices, numbers as IDs).
  - **Lookup**: `RingData.Find(rings, id)` returns the usable record matched by `Key`, or nil.
  - **Edits** (each returns `ok, reason` and changes nothing on refusal; reasons are stable
    strings such as `"full"`, `"duplicate"`, `"badslice"`, `"badentry"`):
    - `AddSlice(record, kind, id)`
    - `RemoveSlice(record, index)`: later slices move up
    - `Clear(record)`
  - **Grey decision**: `RingData.IsGreyed(entry)` takes
    `{ kind, count, known, usable, onCooldown }` (plain values only) and returns true when:
    - it's an item with `count` 0 or nil;
    - it's a spell that isn't `known` or not `usable`;
    - or `onCooldown` is true.
- Acceptance:
  - AC10 (unit): Normalize keeps valid slices, drops unknown kinds, non-number IDs and slices
    past 8; ignores records with a missing or invalid `id` and case-insensitive duplicates;
    keeps a valid `Food` record and its slices byte-for-byte; adds ring `1` when it's absent;
    never raises on garbage input.
  - AC23 (unit): `IsValidID` rejects `"Food Yum"`, `" Food"`, `"Food!"`, `"Breakfast"`
    (9 characters), `""`, non-ASCII letters (e.g. `"Café"`), non-strings and every reserved
    name in any case. It accepts `"1"`, `"Food"`, `"Pots2"` and `"ABCDEFGH"`. `Find` is
    case-insensitive.
  - AC18 (unit part): `Names("1")` and `Names("Food")` match the spec's table exactly; macro
    names are ≤ 16 characters for every 8-character ID.
  - AC9 (rules part): duplicate, 9th entry, bad slice number are refused with nothing changed.
  - AC8 (unit, grey decision): each of count 0, unknown spell, unusable spell and on cooldown
    greys; a usable, in-stock entry doesn't.
  - Loading the addon (`wow.LoadAndInit`) gives `CouchcraftDB.rings.enabled == true` and
    `CouchcraftCharDB.rings.list` a table.
  - AC22.
- Tests: tests/ring_data_spec.lua covering the above.
- Sensitive: no (new saved data with load-time cleanup; no existing data is migrated, and
  invalid records are left in place rather than deleted)
- Status: done
- Record:
  - Completed: 2026-11-26
  - Files: Couchcraft/RingData.lua (new), tests/ring_data_spec.lua (new), Couchcraft/Couchcraft.toc (edit), tests/tab_switch_spec.lua (edit: whole-DB expectation adds `rings = { enabled = true }`)
  - Review rounds: 1 (approved first round; two nits only)
  - Coder model: sonnet
  - Security: not required (Sensitive: no)
  - Tests: added tests/ring_data_spec.lua, luacheck clean, busted 536 passing, 0 pending
  - Open nits: no regression test for a saved non-1 ring at `list[1]` surviving the merge (reviewer verified it by hand); `CleanSlices` scans sparse keys up to 1e6 (a lower cap like 1000 would do)
  - Unverified: none
  - Carry to T5/T7: character default is `rings = { list = {} }`; ring 1 is added by `Normalize` in an `ns.OnInitialize` hook (MergeDefaults would otherwise merge a default `list[1]` into any saved record). `Normalize` returns `rings, usable`; edit refusal reasons are `full`, `duplicate`, `badslice`, `badentry`.

## T3: Add `/cc` and the ring command parser
- Depends on: none. It uses `RingData.IsValidID` / `RESERVED` if T2 is already done; otherwise
  the coder reads them from T2's spec and adds a one-line note. T3 and T2 should land in
  either order, so the parser calls `ns.RingData` at call time, not at file load.
- Files: Couchcraft/Core.lua (edit), Couchcraft/RingCommands.lua (new),
  Couchcraft/Couchcraft.toc (edit: add `RingCommands.lua` after `RingData.lua`),
  .luacheckrc (edit: `SLASH_COUCHCRAFT2` in `globals`), tests/wow_stubs.lua (edit: add
  `SLASH_COUCHCRAFT2` to `INSTALLED`), tests/core_spec.lua (edit), tests/settings_spec.lua
  (edit), tests/version_spec.lua (edit), tests/ring_commands_spec.lua (new)
- Do:
  - **Core.lua**:
    - add `SLASH_COUCHCRAFT2 = "/cc"`;
    - help lines read `/cc <name> - <help>`;
    - after the list, one line: "/couchcraft works too.";
    - update the header comment;
    - don't check or fight for `/cc`. If another addon owns it, `/couchcraft` keeps working
      on its own.
  - **RingCommands.lua** (`ns.RingCommands`, pure):
    - `RingCommands.Parse(args)` splits on whitespace and returns a table:
      - `{ ok = true, id = <id as typed or "1">, sub = <lowercased>, rest = <string> }`, or
      - `{ ok = false, reason = "usage" | "badid" | "spaces", id = … }`.
    - Rules:
      - Empty args, or an unknown word followed by nothing, gives `usage`.
      - When the first word is a reserved name (case-insensitive), it's the subcommand and the
        ID is `"1"`.
      - Otherwise the first word is the ID. If it fails `IsValidID`, the result is `badid`.
      - Otherwise the second word must be a reserved name. If it isn't, the result is
        `spaces`: usage plus the note "Ring IDs can't contain spaces". It never joins words.
      - `help` gives `usage`.
    - `RingCommands.ParseEntry(text)` returns:
      - `{ kind = "item", id = n }` for an item link (`|Hitem:(%d+)`), `item:12345`, or a bare
        number;
      - `{ kind = "spell", id = n }` for a spell link (`|Hspell:(%d+)`);
      - `{ kind = "name", name = <trimmed> }` otherwise;
      - nil for empty text.
    - `RingCommands.UsageLines()` returns the subcommand help lines, written with `/cc ring …`.
  - Don't register the `ring` slash command here. T8 does that, so no half-working command
    ships.
- Acceptance:
  - AC19 (unit): `SlashCmdList.COUCHCRAFT` handles input from both names (it's one handler);
    `SLASH_COUCHCRAFT1 == "/couchcraft"` and `SLASH_COUCHCRAFT2 == "/cc"`; `help` lists
    `/cc help`, `/cc settings`, `/cc version` and the "/couchcraft works too." line.
    Rewrite the existing help assertions in core/settings/version specs to the `/cc` form;
    don't just delete them.
  - AC23 (parse part): `add …`, `1 add …` and `1 ADD …` give id `1`, sub `add`;
    `Food list` gives id `Food`, sub `list`; `Food! list` and `Breakfast list` give `badid`;
    `Food Yum add bread` gives `spaces`, never id `"Food Yum"`; a reserved word in the first
    position is never an ID; `ring` alone or `ring help` gives usage.
  - AC9 (parse part): `ParseEntry` handles item links, spell links, `item:123`, `123` and
    names.
  - AC22.
- Tests: tests/ring_commands_spec.lua, and updated tests in tests/core_spec.lua,
  tests/settings_spec.lua and tests/version_spec.lua.
- Sensitive: no
- Status: done
- Record:
  - Completed: 2026-11-26
  - Files: Couchcraft/RingCommands.lua (new), tests/ring_commands_spec.lua (new), Couchcraft/Core.lua (edit), Couchcraft/Couchcraft.toc (edit), .luacheckrc (edit), tests/wow_stubs.lua (edit), tests/core_spec.lua (edit), tests/settings_spec.lua (edit), tests/version_spec.lua (edit)
  - Review rounds: 2 (round 1: `remove` usage line said "<item or spell>" instead of a slice number [should-fix], plus nits on a duplicated ID rule, missing parse tests and a shared no-spaces note. All fixed. Round 2: approved)
  - Coder model: sonnet
  - Security: not required (Sensitive: no)
  - Tests: added tests/ring_commands_spec.lua; rewrote the help assertions in core/settings/version specs to the /cc form; luacheck clean, busted 593 passing, 0 pending
  - Open nits: none
  - Unverified: whether `/cc` is free on Forever (check in game)
  - Carry to T8: `RingCommands.Parse` returns `usage` for a lone non-reserved word; `badid` only when a second word follows; `help` gives `usage` and keeps `id`; `rest` is trimmed with internal spacing kept. `ParseEntry` treats `item:N` / a bare number as items only on an exact match. Use `RingCommands.SPACES_NOTE` for the `spaces` reason. The `ring` slash command is not registered yet.

## T4: Extend the stubs with secure handlers, a restricted-snippet runner and gamepad state
- Depends on: none
- Files: tests/wow_stubs.lua (edit), tests/stubs_spec.lua (edit), .luacheckrc (no change
  expected; test files already allow defined globals)
- Do (written from how the API behaves; read the export files in the table above for exact
  signatures and return conventions, but don't copy them):
  - **Templates**:
    - `SecureFrameTemplate` makes the frame protected.
    - `SecureHandlerBaseTemplate` and `SecureHandlerStateTemplate` make a protected header with
      its own private snippet environment, one persistent table per header.
    - `SecureHandlerClickTemplate` is accepted too.
    - `CooldownFrameTemplate` is accepted for `CreateFrame("Cooldown", …)`. The cooldown
      frame gets `SetCooldown(start, duration)`, `Clear()`, and records them.
  - **Handles**: the snippet sees frame handles, not frames. Emulate:
    - `GetAttribute`, and `SetAttribute` with the RestrictedFrames rules: the name can't start
      with `_`; the value must be string, number, boolean, nil or a handle, and a handle
      stores the frame.
    - `Show`, `Hide`, `IsShown`, `IsVisible`, `GetName`.
    - `GetFrameRef(label)`, which reads attribute `frameref-<label>`.
    - `SetBindingClick(priority, key, name, button)` and `ClearBindings()` / `ClearBinding(key)`,
      written into the existing `M.overrideBindings` with the handle's frame as owner. They're
      not blocked in combat: secure code may bind. `name` can't contain `:`.
    - `EnableGamePadStick(bool)` / `IsGamePadStickEnabled()`.
    - `RunAttribute(name, ...)`, which runs a snippet stored in an attribute.

    Any other handle method raises "handle method not emulated: <name>". Secure-side
    `Show`/`Hide`/`SetAttribute` on protected frames are **allowed in combat** (unlike the
    insecure ones, which stay blocked).
  - **Snippet runner**: compile the snippet with `loadstring`, `setfenv` it to the header's
    environment, and give it a read-through to the restricted globals:
    - `math`, `string`, `select`, `tonumber`, `tostring`, the `str*` functions, `format`;
    - `GetGamePadState` (returns `M.gamepadState`).

    No `_G`, no `CreateFrame`, no `C_GamePad`. Signatures and return conventions:
    - `SecureHandlerWrapScript(frame, "OnClick", header, pre, post)`: `pre(self, button, down)`
      runs with `owner` = the header's handle. Returning `false` cancels the original
      `OnClick`. Returning a string replaces the mouse button. Then the original `OnClick`
      runs, then `post`. Record each wrap in `M.wraps`.
    - `SecureHandlerExecute(header, body)` runs `body(self)` with `self` = the header's
      handle. It's blocked (recorded in `M.blocked`) when called in combat, like the client.
    - `SecureHandlerSetFrameRef(frame, label, ref)` sets `frameref-<label>`. It's blocked in
      combat.
    - Attribute snippets `_onstate-<state>` run as `(self, stateid, newstate)`.
  - **State drivers**: `RegisterStateDriver(frame, state, values)` stores the driver and
    evaluates it at once. Values look like `"[c1][c2,c3] v1; v2"`: brackets are OR, commas
    inside a bracket are AND, and the last clause with no brackets is the default.
    - Conditions come from `M.macroConditions` (a set tests fill, e.g. `{ dead = true }`). An
      unknown condition raises.
    - On a change, set `state-<state>` and run `_onstate-<state>`.
    - `M.SetMacroConditions(tbl)` re-evaluates every driver, the way the client does on events.
    - `UnregisterStateDriver` is also emulated.
  - **Secure actions**: extend the existing `SecureActionOnClick` so that `type = "item"`
    (attribute `item`) and `type = "spell"` (attribute `spell`) append
    `{ type, value, button, inCombat }` to `M.secureActions`. `type` nil does nothing. Keep
    the existing `useOnKeyDown` / CVar gating and the `"click"` type unchanged.
  - **`/click`**: `M.RunClickCommand(text)` emulates the slash command. It parses
    `name [mouseButton [down]]`, with `down` defaulting to false and `"LeftButton"` as the
    default button, and calls `_G[name]:Click(mouseButton, down)` when it's a Button. Make
    sure `Button:Click(mouseButton, down)` passes both arguments to
    `PreClick` / `OnClick` / `PostClick`, in that order.
  - **Gamepad**:
    - `C_GamePad.GetDeviceMappedState()` returns `M.gamepadState` (nil = no controller).
    - `M.SetStick(index, x, y)` builds `{ stickCount, sticks = { [i] = { x, y, len } }, buttons = {}, axes = {} }`.
    - `C_GamePad.StickIndexToConfigName(i)` reads `M.stickConfigNames`, which defaults to
      `{ [0] = "Movement", [1] = "Camera" }`.
  - Add every new global to `INSTALLED`: `C_GamePad`, `SecureHandlerWrapScript`,
    `SecureHandlerExecute`, `SecureHandlerSetFrameRef`, `RegisterStateDriver`,
    `UnregisterStateDriver`. `Reset()` reinstalls them and clears `M.wraps`,
    `M.secureActions`, `M.gamepadState`, `M.macroConditions` and the drivers.
  - Export fidelity check in tests/stubs_spec.lua, pending without the export. It checks that:
    - `RestrictedEnvironment.lua` contains `function ENV.GetGamePadState()` and
      `C_GamePad.GetDeviceMappedState()`;
    - `RestrictedFrames.lua` contains `function HANDLE:SetBindingClick(`,
      `function HANDLE:EnableGamePadStick(` and `function HANDLE:ClearBindings(`;
    - `SecureHandlers.lua` contains `function SecureHandlerWrapScript(`;
    - `SecureStateDriver.lua` contains `function RegisterStateDriver(`;
    - `GamePadDocumentation.lua` contains `Name = "GamePadStick"` with fields `x`, `y`, `len`;
    - `SlashCommands.lua` contains `button:Click(mouseButton, down)`.
- Acceptance:
  - Prepares AC2 to AC7, AC11, AC13, AC16 and AC18, which the later tasks test.
  - Stub tests:
    - a wrapped `OnClick` pre-body cancels with `false` and changes attributes before the
      action runs;
    - handle `Show` / `SetAttribute` work in combat with no `M.blocked`, while insecure ones
      are still blocked;
    - an unemulated handle method raises;
    - `RunAttribute` runs;
    - the state driver flips on `SetMacroConditions({ dead = true })` and back;
    - `RunClickCommand` passes `down = false`;
    - an item action fires only on the press `useOnKeyDown` selects (both CVar values);
    - `SetBindingClick` from a snippet makes `wow.PressKey("PAD2")` click the named button,
      and `ClearBindings` removes it;
    - `GetGamePadState` returns what `SetStick` set;
    - `Reset` clears everything.
  - AC22: busted with the export reports 0 pending.
- Tests: tests/stubs_spec.lua covering the above.
- Sensitive: no (test-only)
- Status: done
- Record:
  - Completed: 2026-11-26
  - Files: tests/wow_stubs.lua (edit), tests/stubs_spec.lua (edit)
  - Review rounds: 2 (round 1: snippet compile accepted `function`/braces/bad signatures [blocker]; double wrap recursed; SetScript after wrap kept the wrapper; WrapScript not blocked in combat; handle GetAttribute returned `_` attrs and GetFrameRef tostring'd labels; header :Execute/:WrapScript/:SetFrameRef missing; env comment wrongly said no type/pairs. All fixed. Round 2: approved)
  - Coder model: sonnet
  - Security: not required (Sensitive: no, test-only)
  - Tests: extended tests/stubs_spec.lua (secure handlers, snippet runner, state drivers, /click, gamepad, export fidelity), luacheck clean, busted 580 passing, 0 pending
  - Open nits: no stub test for the bad-signature check; SecureBind duplicates SetOverrideBindingClick's body
  - Unverified: whether SecureHandlerExecute is blocked in combat in the real client (followed the task text); C_GamePad.StickIndexToConfigName not in the export docs (keep T5's pcall + fallback 2)
  - Carry to T5-T7: the stub snippet env omits the client's restricted type/pairs/ipairs/newtable etc.; math/string are writable here but read-only in the client. RegisterStateDriver, UnregisterStateDriver, SecureHandlerWrapScript, Execute and SetFrameRef are blocked in combat. SetScript after a wrap drops the wrap (like the client). Handle GetAttribute returns nil for `_` names (RunAttribute still runs them). `M.secureActions` records include `down`. Headers have :Execute/:WrapScript(frame, script, pre, post)/:SetFrameRef.

## T5: Add the Ring instance: secure button, snippets, shared header, B binding, state driver
- Depends on: T1, T2, T4
- Files: Couchcraft/Ring.lua (new), Couchcraft/Couchcraft.toc (edit: add `Ring.lua` after
  `RingCommands.lua`), .luacheckrc (edit: `C_GamePad`, `RegisterStateDriver`,
  `SecureHandlerExecute`, `SecureHandlerSetFrameRef`, `SecureHandlerWrapScript`, each with a
  one-line spec 008 comment), tests/ring_spec.lua (new)
- Do:
  - **`ns.Ring.New(record)`** (record = a usable saved ring from `RingData.Normalize`) returns
    an instance. There's no module-level "the ring". The only module-level state is the shared
    header (design decision 2) and a registration counter. The instance holds:
    - `id`, `key`, `names` (from `RingData.Names`), `record` (the saved table, not a copy);
    - `button`: `CreateFrame("Button", names.button, UIParent, "SecureActionButtonTemplate")`.
      It's 1×1, alpha 0, mouse off and never anchored to a Blizzard frame. Set
      `useOnKeyDown = false` and `RegisterForClicks("AnyUp")`.
    - `closeButton`: `names.close`, a `SecureActionButtonTemplate` with no `type`, wrapped
      by the header. Its pre-body runs the close snippet for this ring and returns `false`.
      Set `RegisterForClicks("AnyDown")`.
    - `frame`: `SecureFrameTemplate`, centered on `UIParent`, strata `DIALOG`, hidden. Name it
      `names.frame` only if a WoW API needs it; otherwise leave it unnamed.
  - **Registration**: set framerefs on the button (`ring-frame`, `ring-close`) and on the
    header (`ring-<n>`), and increment `ring-count`. All out of combat. `New` in combat
    returns nil; T7 defers it.
  - **Pre-click snippet** on the ring button (built once from a template string plus
    `RingMath.SnippetFragment()`, design decisions 1, 3 and 4):
    - if `down` → return `false`;
    - if closed:
      - refuse (return `false`) when `rings-enabled` is false, `state-ringblock == "block"`,
        or `slice-count` is 0;
      - otherwise close every other open ring (loop the header's `ring-<n>` refs through the
        close snippet), show the frame, call `EnableGamePadStick(true)`, call
        `SetBindingClick(true, "PAD2", <close name>)` on the frame handle, set `open = true`,
        and return `false`;
    - if open:
      - read `GetGamePadState()` (nil means centered), take
        `sticks[owner:GetAttribute("stick-index")]`, and compute `slice` with the shared
        fragment, using `slice-count` and the dead zone;
      - copy `slice-<s>-type` / `-value` into `type` and `item` / `spell`, or set `type` to
        nil;
      - run the close snippet, and let the click go through.
  - **Close snippet** (on the header, design decision 2), and `_onstate-ringblock` (design
    decision 7). The state driver is registered once, when the header is created.
  - **Insecure API** on the instance, all out of combat only. Each returns false in combat and
    changes nothing:
    - `ring:SetSlices(slices)`: closes the ring if it's open (via `SecureHandlerExecute`),
      writes `slice-count` and each `slice-N-type` (`item` / `spell`) and `slice-N-value`
      (`item:<id>` / spell ID), and clears slices past the count. It also calls a
      `self:OnSlicesChanged()` hook, a no-op here that T6 fills in.
    - `ring:Close()`.
    - `ring:IsOpen()`: `frame:IsShown()`, which is safe any time.

    Module-level, out of combat:
    - `Ring.SetEnabled(bool)`;
    - `Ring.RefreshStickIndex()`: the `StickIndexToConfigName` loop, wrapped in `pcall`, with
      a fallback of 2;
    - `Ring.CloseAll()`.
  - **Empty-ring message**: a `PostClick` script on the ring button, insecure. When the up
    click didn't open the ring, the ring is enabled, and `slice-count` is 0, print
    `"<display> is empty. Add items with /cc ring add."`. That's once per tap, because the
    `PostClick` sees the `down` flag and acts only on `down == false`.
  - Header comment, covering:
    - names follow the spec's patterns (CLAUDE.md global-name exception);
    - only the restricted environment changes `open`, `type`, `item` and `spell` in combat;
    - insecure code never shows the frame, and hides it only through `SecureHandlerExecute`
      out of combat;
    - no `GamepadMode`, no `GamepadRadial`, no Blizzard templates other than the secure ones.

    Don't write the words "wheel" or "radial" anywhere in this file (T8's AC20 static test).
- Acceptance (unit, with T4's stubs; ring records built by hand):
  - AC2 (open): a `RunClickCommand("CouchcraftRing1")` with 3 slices shows the frame; nothing
    is in `M.secureActions`.
  - AC4: with the stick at slice 2 (`SetStick`), the second click records an item/spell
    action with slice 2's value and hides the frame. With the stick centered, it records
    nothing and hides the frame.
  - AC5: the same flow with `wow.inCombat = true` after setup records the action, and
    `wow.blocked` stays empty.
  - AC6: while open, `wow.PressKey("PAD2")` hides the frame, records no action, and leaves no
    `PAD2` override on the frame (cleared), in and out of combat.
  - AC7 (wiring): for a sweep of stick angles and N = 1..8, the slice used by the snippet
    equals `RingMath.PickSlice` for the same stick. Static check: the snippet text contains
    `RingMath.SnippetFragment()` verbatim.
  - AC11 (state driver): `SetMacroConditions({ dead = true })` closes an open ring in combat
    with no `blocked`. While blocked, a tap doesn't open it. Same for `vehicleui` and
    `petbattle`.
  - AC12 (secure part): with `Ring.SetEnabled(false)`, a tap opens nothing and prints nothing.
  - AC13: the open/use flow works with `wow.actionButtonUseKeyDown` true and false. A
    `"CouchcraftRing1 LeftButton true"` click (down = true) neither toggles nor acts.
  - AC16: an empty ring doesn't open, and one tap prints the message exactly once.
  - AC18: create `Food` next to `1` (`Ring.New({ id = "Food", slices = {…} })`):
    - the globals are `CouchcraftRingFood` / `CouchcraftRingFood_Close` and don't collide;
    - each button's slice attributes are its own;
    - opening `Food` while `1` is open closes `1`, and vice versa;
    - B closes only the open one.
  - Edge: `SetSlices` while open closes the ring; `SetSlices` / `Close` / `New` in combat
    return false/nil with no `blocked`; combat starting while open keeps it usable.
  - AC22.
- Tests: tests/ring_spec.lua covering the above.
- Sensitive: yes (secure frames, restricted snippets, combat lockdown, a binding made from
  secure code, a protected frame driven by Blizzard's action bar via `/click`)
- Status: done
- Record:
  - Completed: 2026-11-26
  - Files: Couchcraft/Ring.lua (new), tests/ring_spec.lua (new), Couchcraft/Couchcraft.toc (edit), .luacheckrc (edit), Couchcraft/RingData.lua (edit: `_Frame`/`_Close` names), tests/ring_data_spec.lua (edit), docs/specs/008-controller-item-ring.md (edit: names table, user decisions)
  - Review rounds: 2 (round 1: security medium + code should-fix, same issue: plain-concatenated names let ring ID `1Close` take ring 1's close-button global, so B could click the wrong ring's action button; a second `New` for one ID replaced the global. User chose an underscore separator; fixed with `CouchcraftRing<ID>_Close`/`_Frame` and a taken-name refusal in `Ring.New`. Nits fixed: no empty-ring message while blocked; T7 forward-reference comment. Round 2: both approved)
  - Coder model: opus (sensitive)
  - Security: PASS (round-1 medium name collision fixed)
  - Tests: added tests/ring_spec.lua (AC2, 4, 5, 6, 7, 11, 12, 13, 16, 18, edge cases, name collisions); updated ring_data_spec names; luacheck clean, busted 650 passing, 0 pending
  - Open nits: none
  - Unverified: reading `pad.sticks[i].x` from the restricted-table copy `GetGamePadState()` returns; +y = up; right-stick index lookup (`StickIndexToConfigName` not in export; pcall + fallback 2); whether `[petbattle]`/`[vehicleui]` are accepted by Forever's state driver; whether the snippet's PAD2 `SetBindingClick` beats Blizzard's gamepad B; camera stop with `EnableGamePadStick(true)` (AC17); one toggle per `/click` tap from the gamepad action bar; PostClick on the secure button causes no taint; frame size 320 is a placeholder for T6
  - Carry to T6/T7: `Ring.New(record)` returns nil in combat, for an invalid record, or when its globals are taken; it doesn't apply slices (caller calls `ring:SetSlices`). `ring:OnSlicesChanged` is a no-op hook for T6. Ring API: `SetSlices`, `Close`, `IsOpen`; module: `Ring.SetEnabled`, `Ring.CloseAll`, `Ring.RefreshStickIndex`, `Ring.GetHeader`; all except `IsOpen`/`GetHeader` return false in combat. The ring frame is an unnamed protected `SecureFrameTemplate` frame shown/hidden only by secure code; the header is unnamed (any future name must be `CouchcraftRing_<Name>`). Header comment avoids the literal names GamepadMode/GamepadRadial (T8 static check).

## T6: Add RingDisplay: slices, icons, counts, cooldowns, grey state, live highlight
- Depends on: T5
- Files: Couchcraft/RingDisplay.lua (new), Couchcraft/Ring.lua (edit: call `RingDisplay`
  from `New` and `OnSlicesChanged`), Couchcraft/Couchcraft.toc (edit: add
  `RingDisplay.lua` before `Ring.lua`), .luacheckrc (edit: `C_SpellBook`, `C_Container` if
  used here, `GameFontNormal`-style font objects if new), tests/wow_stubs.lua (edit:
  `C_Item`, `C_Spell` and `C_SpellBook` fakes driven by `M.items` / `M.spells` tables,
  `Cooldown` frame type), tests/stubs_spec.lua (edit), tests/ring_display_spec.lua (new)
- Do:
  - `ns.RingDisplay`, insecure display only.
    - `RingDisplay.Attach(ring)`: creates plain, unprotected children of `ring.frame`:
      - a background;
      - up to 8 slice frames, each with an icon texture, a count font string, a
        `CooldownFrameTemplate` cooldown and a highlight texture;
      - a center font string;
      - an overlay frame with `OnShow` / `OnUpdate`.

      None of them has a click script or mouse enabled.
    - `RingDisplay.Layout(ring)`, out of combat only: positions N slices with
      `RingMath.SlicePosition`, then hides the unused ones.
    - `RingDisplay.Update(ring)`, safe in combat (textures and font strings only): reads
      each entry through `RingDisplay.EntryInfo(slice)`, then sets the icon, count (items
      only), cooldown and greyed look from `RingData.IsGreyed`.
  - **`RingDisplay.EntryInfo(slice)`** returns `{ name, icon, count, start, duration,
    onCooldown, known, usable }`. Every API is resolved at call time, and anything missing or
    nil gives a safe default: name `item:<id>`, a question-mark icon, `known = false`.
    - Items: `C_Item.GetItemNameByID`, `GetItemIconByID`, `GetItemCount`, `GetItemCooldown`.
      Request uncached data with `C_Item.RequestLoadItemDataByID`.
    - Spells: `C_Spell.GetSpellName`, `GetSpellTexture`, `GetSpellCooldown`,
      `IsSpellUsable`, and `C_SpellBook.IsSpellKnown`.
    - The GCD rule and the secret-value rule from design decision 11. A secret value is
      never compared or used for arithmetic.

    T8 reuses this for `list` names.
  - **Live highlight**: the overlay's `OnUpdate` runs only while the frame is shown.
    - It reads `C_GamePad.GetDeviceMappedState()` and the header's `stick-index` (via a small
      read-only getter added to `Ring.lua`), and calls
      `RingMath.PickSlice(x, y, n, RingMath.DEAD_ZONE)`.
    - When the slice changed: move the highlight and set the center text to that entry's
      name. With nothing highlighted, the center is empty or shows a short hint (the coder's
      choice).
    - It never sets attributes. `OnShow` resets the highlight and calls `Update`.
  - **Look**: when `ControllerUI.HasAtlas` is true for `gamepad-radial-menu-wheelbg` and
    `gamepad-radial-menu-selected`, use them for the background and highlight. Otherwise use
    a dark colour texture (`SetColorTexture(0, 0, 0, 0.6)`) and a bright border.
    - Keep these atlas names in one local table with a comment. They're Blizzard art names,
      which T8's AC20 / AC15 static tests allow.
    - Don't write the word "wheel" anywhere else, and never write `GamepadRadial`.
  - `Ring.lua`: `New` calls `RingDisplay.Attach`; `OnSlicesChanged` calls `Layout` and then
    `Update`. Keep `Ring.lua` working if `RingDisplay` is missing: check it at call time.
- Acceptance:
  - AC2 (layout): for N = 1..8, N slice frames are shown at `SlicePosition` offsets, slice 1
    on top, and the rest hidden.
  - AC3 (unit): while open, `SetStick` toward slice 3 followed by `wow.AdvanceTime(0.05)` (or
    `RunOnUpdate`) moves the highlight to slice 3 and sets the center text to its name.
    Centered → no highlight, and the center is empty or the hint. The highlight never changes
    an attribute (compare the attributes before and after).
  - AC8 (unit):
    - icon and count shown for items (count hidden for spells);
    - the cooldown widget gets start/duration;
    - greyed when the count is 0, the spell is unknown or unusable, or the cooldown isn't the
      GCD;
    - not greyed on the GCD alone;
    - a secret cooldown doesn't raise and doesn't grey;
    - uncached item data shows defaults, and fills in after `Update`.
  - Display children aren't protected, have no click scripts, and have mouse off. `Update` in
    combat adds nothing to `wow.blocked`.
  - Missing atlases → colour fallback, with no error.
  - AC22.
- Tests: tests/ring_display_spec.lua, and new stub tests in tests/stubs_spec.lua.
- Sensitive: yes (combat lockdown: children of a protected frame that update in combat; reads
  controller state; must never touch secure attributes)
- Status: done
- Record:
  - Completed: 2026-11-26
  - Files: Couchcraft/RingDisplay.lua (new), tests/ring_display_spec.lua (new), Couchcraft/Ring.lua (edit), Couchcraft/Couchcraft.toc (edit), .luacheckrc (edit: C_SpellBook), tests/wow_stubs.lua (edit), tests/stubs_spec.lua (edit), docs/specs/008-controller-item-ring.md (edit: secret-cooldown decision)
  - Review rounds: 2 (round 1: security PASS; code should-fix: atlas highlight rotated 180° wrong and squeezed to 76x76. Fixed: rotation `pi - (i-1)*2pi/n`, native atlas sizes, placed at HIGHLIGHT_DISTANCE 150, highlight moved to an unprotected overlay texture. Nits fixed: 0.025 s stick-read throttle, file-level PassResults. Round 2: approved)
  - Coder model: opus (sensitive)
  - Security: PASS (no findings; low note: confirm in game that the display OnShow inside the secure pre-click leaves no blocked/taint errors)
  - Tests: added tests/ring_display_spec.lua (AC2, AC3, AC8, unprotected children, no blocked in combat, atlas fallback, highlight = tapped slice sweep, rotations); extended stubs (textures, cooldown frames, item/spell/spellbook fakes) with export checks; luacheck clean, busted 705 passing, 0 pending
  - Open nits: duration-object API (`C_Spell.GetSpellCooldownDuration` + `SetCooldownFromDurationObject`) could keep swipes on secret cooldowns (user deferred); spells could grey on secret cooldowns via the NeverSecret `isActive`/`isOnGCD` fields (current: secret = no grey, per decision)
  - Unverified: deviation from decision 11 (secret cooldowns can't go to SetCooldown from addon code; swipe cleared, user-confirmed) and whether cooldowns are secret in combat at all; `isOnGCD` may be stale outside SPELL_UPDATE_COOLDOWN; icon radius 104 vs highlight distance 150 alignment; 8-segment background/45-degree wedge with fewer slices; background may exceed the 320 px frame; `C_Item.GetItemIconByID` for uncached items; no taint when secure Show fires the display OnShow in combat
  - Carry to T7/T8: `RingDisplay.EntryInfo(entry)` for `list`; `RingDisplay.Update(ring)` is combat-safe (call on BAG_UPDATE/SPELL_UPDATE_COOLDOWN etc.), `Layout` refuses in combat; `Ring.GetStickIndex()` reads the header attribute. Display reads slices from button attributes. "wheel"/"radial" only in RingDisplay's `ART` table.

## T7: Add Rings: registry, saved-data load, settings switch, auto-close and combat catch-up
- Depends on: T2, T5, T6
- Files: Couchcraft/Rings.lua (new), Couchcraft/Settings.lua (edit: rings checkbox),
  Couchcraft/Couchcraft.toc (edit: add `Rings.lua` after `Ring.lua`), .luacheckrc (edit:
  `GetUIPanel`, `UISpecialFrames`, `IsAnyBagOpen`, `GameMenuFrame`, `WorldMapFrame`, each
  with a comment), tests/wow_stubs.lua (edit: fakes for those, default absent or closed),
  tests/rings_spec.lua (new), tests/settings_spec.lua (edit)
- Do:
  - **`ns.Rings`**: a registry keyed by `RingData.Key(id)`. `Rings.CREATABLE = { ["1"] = true }`
    (keys). The registry has:
    - `Rings.Get(id)`;
    - `Rings.All()`, in saved-list order;
    - `Rings.Record(id)`: the usable saved record, which exists even for rings that aren't
      created, such as `Food`;
    - `Rings.CreateRing(record)`: internal and not player-facing. Tests use it for AC18. It
      calls `Ring.New`, then `SetSlices`.
  - **Init** (`ns.OnInitialize`):
    - check the APIs from design decision 12. If one is missing, print once ("Controller item
      rings are unavailable on this client.") and do nothing else;
    - `RingData.Normalize(ns.charDB.rings)`;
    - create every usable record whose key is in `CREATABLE`;
    - `Ring.RefreshStickIndex()`;
    - `Ring.SetEnabled(IsEnabled())`.

    If init happens in combat (a `/reload` in combat), defer all of it to
    `PLAYER_REGEN_ENABLED`.
  - **Settings**: `Rings.IsEnabled()` reads `ns.db.rings.enabled ~= false`.
    `Rings.SettingsChanged()`:
    - out of combat: `Ring.SetEnabled(...)`, and `Ring.CloseAll()` when turned off;
    - in combat: mark it pending.

    Macros and contents are kept.
  - **Settings.lua**:
    - add the checkbox "Controller item rings", tooltip "Tap a CC Ring macro on an action bar
      to open that ring.";
    - variable `COUCHCRAFT_RINGS_ENABLED`, key `"enabled"`, bound to `ns.db.rings`;
    - no parent initializer, and its callback calls only `Rings.SettingsChanged()`;
    - follow the file's top rules: a `HasRings()` guard like `HasBuyConfirm`, which leaves
      the checkbox out when the module or table is missing;
    - update the header comment.
  - **Auto-close** (design decisions 6 and 8):
    - `CINEMATIC_START` / `PLAY_MOVIE` → close all now, or mark pending in combat.
    - The window poll runs only while a ring is open. Out of combat it closes all rings when
      any window signal is on. In combat it marks pending if a signal comes on.
    - `PLAYER_REGEN_ENABLED`:
      - run any deferred init;
      - run the pending close;
      - apply a pending settings change;
      - run pending rebuilds (T8 marks those);
      - `Ring.RefreshStickIndex()`.
    - `GAME_PAD_ACTIVE_CHANGED` / `GAME_PAD_CONNECTED`, only if present in the export's
      `GamePadDocumentation.lua`: refresh the stick index out of combat.
  - **Display updates**: on `BAG_UPDATE_DELAYED`, `SPELL_UPDATE_COOLDOWN`,
    `BAG_UPDATE_COOLDOWN`, `SPELLS_CHANGED`, `GET_ITEM_INFO_RECEIVED` and
    `ITEM_DATA_LOAD_RESULT`, call `RingDisplay.Update(ring)` for each open ring. They're
    cheap, and safe in combat.
  - **Logout/reload**: rings start closed (frames are created hidden). Assert it.
  - Never write `wheel` / `radial` / `GamepadMode` in this file.
- Acceptance:
  - AC10 (unit): a saved `CouchcraftCharDB.rings` with ring `1` (3 slices, plus a bad slice),
    a valid `Food` record and a duplicate `FOOD`, after `LoadAndInit`:
    - ring `1` exists with 3 slices on its button;
    - `Food` isn't created (no `CouchcraftRingFood` global), and its record is untouched;
    - nothing raises.

    Empty saved data → ring `1` is added and created. A second `LoadAndInit` with the same
    saved table gives the same result (`/reload`).
  - AC11 (unit):
    - out of combat, an open ring closes on `CINEMATIC_START`, on `PLAY_MOVIE`, and within
      0.25 s of a fake window opening (each signal: a UI panel, a `UISpecialFrames` frame, a
      bag, the game menu, the world map);
    - in combat it stays open with no `wow.blocked`, then closes on `PLAYER_REGEN_ENABLED`;
    - death/vehicle/pet battle are covered by T5.
  - AC12 (unit):
    - the checkbox registers with the right variable, name, tooltip and default on, and has no
      parent;
    - toggling it off makes a tap open nothing and closes an open ring;
    - toggled off in combat → it closes at `PLAYER_REGEN_ENABLED`;
    - the existing bumper and buy-confirm settings tests still pass;
    - with `ns.Rings` missing, the page still registers without the checkbox.
  - AC18 (unit): `Rings.CreateRing({ id = "Food", slices = {…} })` next to ring `1`:
    - separate registry entries;
    - `Rings.Record("food")` returns the `Food` record;
    - editing one ring's record doesn't change the other's;
    - opening one closes the other.
  - Missing APIs: with `SecureHandlerWrapScript` (or `C_GamePad`) removed, init prints the
    message once, creates no ring frames, and the bumper/AH tests still pass.
  - AC22.
- Tests: tests/rings_spec.lua, and new cases in tests/settings_spec.lua.
- Sensitive: yes (combat lockdown: deferred init and closes, settings writing secure
  attributes; reads Blizzard window state)
- Status: done
- Record:
  - Completed: 2026-11-26
  - Files: Couchcraft/Rings.lua (new), tests/rings_spec.lua (new), Couchcraft/Couchcraft.toc (edit), Couchcraft/Settings.lua (edit), .luacheckrc (edit), tests/wow_stubs.lua (edit), tests/stubs_spec.lua (edit), tests/settings_spec.lua (edit), tests/ring_spec.lua (edit: setup only), tests/ring_display_spec.lua (edit: setup only)
  - Review rounds: 2 (round 1: security PASS; code should-fix: UISpecialFrames on Forever is mostly tooltips, so a pinned ItemRefTooltip closed every ring within 0.2 s. Fixed by skipping `*Tooltip` names and GameTooltip frames. Nits fixed: stale combat pending close cleared on ring hide; .luacheckrc order; CreateFrame-fails-on-SecureFrameTemplate test. Round 2: approved)
  - Coder model: opus (sensitive)
  - Security: PASS (no findings)
  - Tests: added tests/rings_spec.lua (AC10, AC11, AC12, AC18, missing APIs, combat catch-up, static words); settings_spec counts + AC12; stub window-signal fakes with export checks; luacheck clean, busted 782 passing, 0 pending
  - Open nits: Options checkbox still shows when rings are off for a missing API (it does nothing)
  - Unverified: windows (Esc/game menu, bags, map, character, spellbook) close an open ring within ~0.2 s out of combat and after combat if opened during it; pinned chat-link tooltip doesn't close the ring; `/reload` in combat creates the ring at regen; checkbox works on the Options page incl. turning off in combat; no taint from the watcher child on the protected frame; `GAME_PAD_ACTIVE_CHANGED`/`GAME_PAD_CONNECTED` fire on Forever
  - Deviation (reviewer-accepted): no explicit `GameMenuFrame:IsShown()` (decision 8). Spec 005's AC10 test bans that string; `GetUIPanel("center")` catches the game menu (UIPanelWindows.lua:4)
  - Carry to T8: registry `ns.Rings` with `CREATABLE = { ["1"] = true }`, `Get(id)` (case-insensitive), `All()`, `Record(id)` (works for uncreated rings like `Food`), `CreateRing(record)`, `IsAvailable()`, `IsEnabled()`, `MarkRebuild(id)` (use when `SetSlices` returns false in combat), `IsWindowOpen()`. Missing macro APIs don't turn rings off; T8 must check them itself for `/cc ring macro`.

## T8: Wire `/cc ring` commands and the macro; add the static checks
- Depends on: T3, T7
- Files: Couchcraft/Rings.lua (edit: register the `ring` slash command, or put the handler
  in Couchcraft/RingCommands.lua if that keeps Rings.lua shorter; the coder's choice, and the
  pure parser stays pure), .luacheckrc (edit: `CreateMacro`, `EditMacro`,
  `GetMacroIndexByName`, `GetNumMacros`, `PickupMacro`, `Constants`, `C_Container`,
  `NUM_BAG_SLOTS` (if used), each with a comment), tests/wow_stubs.lua (edit: macro fakes
  with `M.macros` and a 120 account limit; `C_Container` bag fakes from `M.bags`;
  `PickupMacro` records `M.cursor`), tests/stubs_spec.lua (edit),
  tests/ring_commands_spec.lua (edit), tests/static_spec.lua (new)
- Do:
  - `ns.RegisterSlashCommand("ring", Handler, "Manage your controller item ring (see /cc ring help)")`.
  - **Handler**:
    - `RingCommands.Parse` gives one of three error replies:
      - `usage` → print the `UsageLines()`;
      - `badid` → `RingData.ID_RULES_TEXT`;
      - `spaces` → usage plus the no-spaces note.
    - A valid ID that isn't in the registry → "Only ring 1 is available for now.", and
      nothing is saved.
    - `list` works in combat. `add`, `remove`, `clear` and `macro` print "Can't change rings
      in combat." in combat.
  - **`add`**: `ParseEntry`, then:
    - Items, by ID or link: valid when `C_Item.GetItemInfoInstant` returns an ID.
    - Spell links: valid when known (`C_SpellBook.IsSpellKnown`, or `IsSpellInSpellBook`
      when that exists).
    - Names, compared case-insensitively against the full name:
      1. scan bags `0 .. NUM_BAG_SLOTS` (or `Enum.BagIndex` / the coder's checked range)
         with `C_Container.GetContainerNumSlots` / `GetContainerItemID` and match
         `C_Item.GetItemNameByID`; uncached names are requested and skipped;
      2. if no bag item matches, try `C_Spell.GetSpellIDForSpellIdentifier(name)` (or the
         `GetSpellInfo(name).spellID` fallback), and accept the spell only if it's known.
    - Refuse with a message when nothing matches (suggest retrying shortly), when it's a
      duplicate, or when the ring is full.
    - On success:
      - `RingData.AddSlice` on the **saved record in place**;
      - `ring:SetSlices(record.slices)`;
      - print "Added <name> to Ring 1 (slice N)."
  - **`remove <n>`**, **`clear`**: the RingData rules, then `SetSlices`.
    - `remove` with a non-number or an out-of-range slice → message, nothing changed.
    - If `SetSlices` returns false (shouldn't happen out of combat), mark a pending rebuild
      for `PLAYER_REGEN_ENABLED` (T7).
  - **`list`**: "Ring 1:" and then "  N. <name> (item|spell)" per slice, with names from
    `RingDisplay.EntryInfo`. An empty ring → "Ring 1 is empty. Add items with /cc ring add."
  - **`macro`**:
    1. If a macro API is missing → "Macros aren't available on this client." and stop.
    2. Body: `"/click " .. names.button`.
    3. `GetMacroIndexByName(names.macro)`. If the index is in the account range
       (1..`MAX_ACCOUNT_MACROS`, from `Constants.MacroConsts` with a fallback of 120),
       `EditMacro` it when the body differs.
    4. Otherwise, if `GetNumMacros()`'s account count is at or above the limit → "All account
       macro slots are full. Delete one and try again." and stop.
    5. Otherwise `CreateMacro(names.macro, <icon>, body, nil)`, where `nil` makes it an
       account macro. For the icon use a question-mark texture or file ID; it's unverified,
       so record the choice.
    6. Then `PickupMacro(index)` and print a short "drop it on an action bar slot" line.
  - **Static checks (tests/static_spec.lua)** read every file in `wow.TocFiles()`:
    - **AC15**: none contains `GamepadRadial`, `CreateBindingGroup`, `AddAxisBinding`,
      `ActivateBindingGroup`, or `GamepadMode.` followed by a write (simplest rule: no
      `GamepadMode` in any `Ring*.lua` file; TabSwitch's read-only use stays allowed).
    - **AC20**: no `[Ww]heel` and no `[Rr]adial` in any `Ring*.lua` file, except inside the
      one atlas-name table in `RingDisplay.lua`. Implement the exception by stripping string
      literals that start with `gamepad-radial` before matching. Player text, frame names
      and saved keys use "ring" (spot-check the strings).
    - **AC7 (static)**: `Ring.lua` builds its snippet from `RingMath.SnippetFragment()`, and
      the math isn't retyped (no `atan2` in `Ring.lua`).
    - **AC18 (static)**: no `"CouchcraftRing1"` / `"CC Ring 1"` literals in `Couchcraft/`.
      The names come from `RingData.Names`.
- Acceptance:
  - AC1 (unit):
    - `/cc ring macro` creates an account macro named `CC Ring 1` with body
      `/click CouchcraftRing1` and puts it on the cursor;
    - a second run reuses it, and rewrites a stale body;
    - with 120 account macros, it prints why and creates nothing;
    - in combat it's refused;
    - with the macro APIs missing, it prints the unavailable message.
  - AC9 (unit):
    - `add` by item link, spell link, `item:ID`, number, bag-item name and known-spell name
      (bag items win over a spell with the same name);
    - each of these refused with a message and nothing saved: duplicate, 9th entry, unknown
      name, unknown spell, combat;
    - `remove 2` moves the later slices up, and `remove x` / `remove 9` are refused;
    - `clear` empties the ring;
    - `list` prints the slices and works in combat;
    - every change updates the button attributes (`slice-count`, `slice-N-*`).
  - AC10 (unit): after the edits, `CouchcraftCharDB.rings.list[1]` holds the slices and is the
    same table that was loaded.
  - AC16 (unit): `list` on an empty ring prints the empty message.
  - AC19 (unit): `SlashCmdList.COUCHCRAFT("ring list")` works, and `/cc help` lists `/cc ring`.
  - AC23 (unit):
    - `ring add …`, `ring 1 add …` and `ring 1 ADD …` all change ring `1`;
    - `ring Food list` / `ring food add 123` print "Only ring 1 is available for now.";
    - `ring Food! list`, `ring Breakfast list` and a non-ASCII ID print the ID rules;
    - `ring Food Yum add bread` prints usage with the no-spaces note;
    - the saved data is unchanged after every refusal (deep-compare).
  - AC15, AC20, AC7 static, AC18 static: tests/static_spec.lua.
  - Edge: editing while the ring is open closes it and rebuilds.
  - AC22: luacheck clean; busted with the export, 0 pending.
- Tests: tests/ring_commands_spec.lua (command half), tests/static_spec.lua,
  tests/stubs_spec.lua (the macro/bag fakes).
- Sensitive: yes (creates a macro that `/click`s a secure button from Blizzard's action bar;
  edits rebuild secure attributes; combat refusal)
- Status: done
- Record:
  - Completed: 2026-11-27
  - Files: Couchcraft/Rings.lua (edit: `Rings.HandleCommand`), .luacheckrc (edit), tests/wow_stubs.lua (edit: bag/lookup/macro fakes, macros opt-in via `wow.InstallMacros()`), tests/stubs_spec.lua (edit), tests/ring_commands_spec.lua (edit), tests/static_spec.lua (new)
  - Review rounds: 2 (round 1: security PASS; code should-fix: `/cc ring macro` required `GetMacroIndexByName`, which nothing in the export confirms. Fixed with a `GetMacroInfo` scan fallback; required set is now CreateMacro/EditMacro/GetNumMacros/PickupMacro plus either lookup. Nits fixed: ResolveName variable split, reagent-bag comment; typed text echoed with `|` escaped. Round 2: approved)
  - Coder model: opus (sensitive)
  - Security: PASS (no findings; optional `|` escaping of echoed typed text done)
  - Tests: ring_commands_spec (AC1, AC9, AC10, AC16, AC19, AC23, macro fallback paths), static_spec (AC7, AC15, AC18, AC20), stub fakes with export checks; luacheck clean, busted 846 passing, 0 pending
  - Open nits: static_spec asserts exactly 6 `Ring*.lua` files (tripwire, intentional)
  - Unverified: whether `GetMacroIndexByName` exists on Forever (record which lookup path runs); `CreateMacro` accepts `CC Ring 1` (16-char limit) and icon 134400; `PickupMacro` leaves the macro on the cursor for a gamepad action bar slot; `CreateMacro` behaviour when the list is full; Forever's `NUM_BAG_SLOTS` and whether a reagent bag needs scanning; `C_Spell.GetSpellIDForSpellIdentifier` name matching (case, own spells only); `/cc` is free

## Gaps
None. Mapping:
- AC1 → T8 (unit), manual
- AC2 → T1 (layout math), T5 (opens), T6 (slices shown), manual
- AC3 → T6 (unit), manual
- AC4 → T5 (unit), manual
- AC5 → T5 (unit in combat, no blocked), manual
- AC6 → T5 (unit), manual
- AC7 → T1 (unit + static), T5 (snippet = `PickSlice`), T8 (static)
- AC8 → T2 (grey decision), T6 (display), manual
- AC9 → T2 (rules), T3 (parsing), T8 (commands)
- AC10 → T2 (normalize), T7 (load), T8 (edits save in place), manual
- AC11 → T5 (state driver), T7 (windows, cinematics, combat catch-up), manual
- AC12 → T5 (secure switch), T7 (settings checkbox), manual
- AC13 → T5 (both CVar values in unit), manual (gamepad action bar)
- AC14 → manual; T5/T6 keep every Blizzard interaction to `/click`
- AC15 → T8 (static), reviewers
- AC16 → T5 (tap), T8 (list), manual
- AC17 → manual only (addon-tester's plan records the camera result; the CLAUDE.md
  "Confirmed in game" line is added after the user's in-game run, not by a coding task)
- AC18 → T2 (names), T5 (two instances), T7 (registry, saved data), T8 (static)
- AC19 → T3, T8
- AC20 → T8 (static), and T5/T6/T7 keep the words out
- AC21 → `/build-ticket` release step (no task, by instruction)
- AC22 → every task
- AC23 → T2 (validator), T3 (parser), T8 (refusals, nothing saved)

## Questions for the user
None block the work. The decisions above that a user might want to overrule:
- The global cooldown doesn't grey a slice; only real cooldowns do (decision 11).
- A missing macro API only disables `/cc ring macro`, not the whole ring, so a hand-made
  `/click CouchcraftRing1` macro still works (decision 12). The spec says "a Blizzard API named
  here missing: rings turn themselves off". Strictly read, that includes the macro APIs.
- Name lookup for `add` doesn't wait for uncached bag items. It asks the player to retry,
  which the spec allows (decision 10).

## Unverified on Forever (for addon-tester's in-game plan)
- Restricted code can index the table `GetGamePadState()` returns (`state.sticks[i].x`).
- `stick-index` picks the right stick (`StickIndexToConfigName(i - 1) == "Camera"`), and +y
  is **up** (otherwise flip `RingMath.Y_SIGN`). Check the dead zone of 0.5 feels right.
- A macro `/click` from Blizzard's **gamepad** action bar toggles exactly once per tap, with
  `ActionButtonUseKeyDown` on and off (AC13). Also check a mouse click on the slot.
- `SetBindingClick(true, "PAD2", …)` from the snippet beats Blizzard's gamepad B, and B works
  normally after closing. Check that B's key-up after a close doesn't reach Blizzard's B.
- `EnableGamePadStick(true)` on the ring frame stops the camera turning (AC17; either result
  passes).
- Macro name limit: `CC Ring 1` is accepted (16-character assumption); the macro icon renders.
- `/cc` is free on Forever with no other addons loaded.
- Atlases `gamepad-radial-menu-wheelbg` / `gamepad-radial-menu-selected` exist; the ring
  looks acceptable.
- `C_Spell.GetSpellCooldown` / `C_Item.GetItemCooldown` return secret values in combat or
  not; the GCD doesn't grey slices.
- Window signals close the ring (bags, map, game menu, character, spellbook). Death,
  vehicle, pet battle and cinematic close it too.
- AC14: after a ring use in combat, other action bar slots, Blizzard's Start-button wheel,
  bag use and LB/RB tab switching still work.
- An action bar page change between taps (spec edge case): B or another slot with the macro
  still closes the ring.

## Post-build fixes (found in the in-game test, 2026-11-27)
- Record:
  - Completed: 2026-11-27
  - Files: Couchcraft/Ring.lua (edit), Couchcraft/RingDisplay.lua (edit), tests/wow_stubs.lua (edit),
    tests/ring_spec.lua (edit), tests/stubs_spec.lua (edit)
  - Fix 1, ring never closed: second tap, B, Escape and the state driver all passed the ring's frame
    handle to `_ring-close` as a snippet argument, which the client scrubs to nil
    (`RestrictedExecution.lua:96`), so the close returned early with no error. Snippets now pass the
    ring's registration index (`ring-index` attribute) and look the ring up by header frameref. The
    stub now scrubs non-`self` snippet arguments and `RunAttribute` returns, so this can't hide again.
  - Fix 2, camera (AC17): the ring frame now has an `OnGamePadStick` handler that consumes the
    `Camera`/`Right` sticks while open and passes movement.
  - Fix 3, camera hold (user request): after a close with the stick still pushed, a shared unprotected
    frame keeps consuming the camera stick until it recenters, `Ring.CAMERA_HOLD_MAX` (0.5 s) passes,
    or a ring opens.
  - Review rounds: 1 per fix (code review APPROVE, security PASS each time)
  - Coder model: opus (sensitive)
  - Security: PASS (no findings)
  - Tests: 29 added, luacheck clean, busted 875 passing, 0 pending
  - In game: all confirmed by the user, in and out of combat, no errors
  - Open nits: `EndCameraHold` could `Hide()` before `EnableGamePadStick(false)` (hardening);
    the ring-switch hold test doesn't assert the hold started; no UIParent-visibility test;
    `CONSUMED_STICKS` is a block-list (Blizzard's wheel uses a pass-list) — switch if a client
    reports another camera stick name.
