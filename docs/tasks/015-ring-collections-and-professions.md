# Tasks for 015: Mounts, pets, toys and professions in rings
Spec: docs/specs/015-ring-collections-and-professions.md

Five tasks. Order: T1 → (T2 ∥ T4) → T3 → T5.

- T1: Saved data, entry info, greying and macro icon for the three new kinds, plus every new stub and
  `.luacheckrc` global for the whole spec. Sensitive: yes (SavedVariables: saved slice validation
  changes; first use of the collections APIs, with the static "never call a setter / never load
  Blizzard_Collections" test).
- T2: The secure side: slice attributes per kind, snippet clears and sets item/spell/toy/macrotext,
  pet GUID and mount spell resolved at rebuild, rebuild when they change, ring refresh events.
  Sensitive: yes (secure frames, restricted snippet, attributes, combat lockdown).
- T3: `/cc ring add mount|pet|toy …`, `Rings.AddEntry` for the new kinds, list/help text.
  Sensitive: no.
- T4: `RingPicker` lists for Professions, Mounts, Pets and Toys, and the Toy Box filter check.
  Sensitive: no.
- T5: The picker UI: six tabs, LB/RB without wrap, footer, mouse select, empty lines, the
  outside-filter note, refresh events. Sensitive: no.

Parallel: T2 and T4 touch different `Couchcraft/` files (T2: `Ring.lua`, `RingDisplay.lua`,
`Rings.lua`; T4: `RingPicker.lua`) and both depend only on T1. T1 adds every stub the spec needs, so
neither should have to edit `tests/wow_stubs.lua`. If one does, run them one after the other.

Release: the patch bump (0.7.3 → 0.7.4, AC14) and the CHANGELOG entry are done by `/build-ticket`'s
release step after T5, as for specs 008 to 014. No task for them.

No new files, so the TOC and the `Ring*.lua` file count in `tests/static_spec.lua` stay the same. No
SavedVariables migration (the saved shape `{ kind, id }` doesn't change).

## What's there already (specs 008 to 014)

- `RingData.lua`: `IsValidKind` (local) accepts only `"item"`/`"spell"`. It's used by
  `IsValidSlice` (load-time `Normalize` → `CleanSlices` drops other kinds) and by `AddSlice`.
  `IsGreyed(entry)` takes `{ kind, count, known, usable, onCooldown }`, and any unknown kind is
  greyed.
- `RingDisplay.EntryInfo(slice)` returns nil for anything but item/spell. It's used by the ring
  (`Update`), the editor slot names (`RingEditor.lua` `DrawSlot`, `info.displayName or info.name`)
  and the chat names (`Rings.lua` `SliceName`). `RingDisplay.IsGreyed(info)` maps an info table
  to `RingData.IsGreyed`. `ReadCooldown` already handles secret/GCD rules.
- `RingDisplay.Layout` reads the slice list from the **button's attributes** (`ButtonEntries`:
  `slice-N-type` / `slice-N-value`, parsing `item:<id>` or a spell ID). A mount (`type` spell with
  the mount's spell ID) or a pet (`type` macro) could not be read back from those, so T2 adds
  separate kind/id attributes.
- `Ring.lua` `SliceAction(slice)` maps a slice to `type`/value and **skips** slices it can't map,
  which would shift every later slice to the wrong slot. With the new kinds, every valid saved slice
  must take its slot even when its value can't be resolved (pet with no owned pet: no `macrotext`).
  `PRE_CLICK_SNIPPET` clears `item`/`spell` and handles only those two kinds.
- `Rings.lua`: `AddEntry` refuses kinds other than item/spell. `ResolveEntry` / `ResolveName` /
  `Add` handle chat text. `ICON_LOOKUPS` (macro icon) covers item/spell only.
  `UpdateOpenRings` is registered for bag/spell/item events, plus the spec 014 spell events under
  `pcall`. `pendingRebuild` + `RunPendingRebuilds` at `PLAYER_REGEN_ENABLED` exist.
- `RingCommands.ParseEntry` classifies add text into item/spell/name. `Parse` treats only words in
  `RingData.RESERVED` as subcommands, so `mount`/`pet`/`toy` after `add` are inside `rest` and a
  ring with ID `mount` still parses (`/cc ring mount add …`). **Decision: don't reserve them.**
- `RingPicker`: `TABS = { "items", "spells" }`, `Rows(tab, slices)`, `Finish` / `Order` (name, rank,
  ID; placeholders last), `TakenSet` (`kind:id`).
- `RingEditorState.PickerKey`: LB → `"items"`, RB → `"spells"`. `PickerPrompts`: LB "Items" /
  RB "Spells". `RingEditor.lua`: `NewPicker` makes two `PanelTopTabButtonTemplate` tabs at x 120 and
  200 (`picker.items`/`picker.spells`, clicks mapped to LB/RB). The picker is
  `WIDTH - GRID_X - 16` = 384 px wide, with `minTabWidth` 70 and `maxTabWidth` 120. `DrawPicker`
  picks one of two empty texts. `FlushQueued` / `RefreshShown` rebuild picker rows on events.

## Export findings (checked while planning; the coder re-checks)

- **Toys / Blizzard_Collections**: `Blizzard_Collections.toc` is `LoadOnDemand: 1`. `C_ToyBox` is
  an engine namespace: always-loaded `Blizzard_FrameXML/Mainline/AlertFrameSystems.lua:1283` calls
  `C_ToyBox.GetToyInfo`, so Couchcraft can read it **without loading Blizzard_Collections**. It must
  never load that addon (T1's static test). Whether the filtered list is filled before Collections
  first opens is **unverified in game**. Blizzard's Toy Box calls `C_ToyBox.ForceToyRefilter()` in
  `ToyBox_OnShow`. Couchcraft does not call it (see Questions).
- Functions confirmed in Blizzard code (`Blizzard_Collections/Classic/Blizzard_ToyBox.lua`):
  `GetNumFilteredToys`, `GetToyFromIndex`, `GetToyInfo` (returns `itemID, toyName, icon,
  isFavorite, hasFanfare`), `GetNumLearnedDisplayedToys` and `GetNumTotalDisplayedToys` (progress
  bar: learned / total), and global `PlayerHasToy(itemID)`. **`C_ToyBox.IsToyUsable` appears nowhere
  in the export.** It is optional: when missing, it doesn't grey.
- `C_ToyBoxInfo` (`ToyBoxInfoDocumentation.lua`): `IsUsingDefaultFilters()` → bool. It also has
  **`SetDefaultFilters`**, which must never be called. Events `NEW_TOY_ADDED` and `TOYS_UPDATED` are
  documented there.
- Forever's Toy Box filter menu (Classic file) has only Collected / Not Collected plus the search box
  (`C_ToyBox.SetFilterString`).
- **Secure `toy`**: `Blizzard_FrameXML/SecureTemplates.lua:407` `SECURE_ACTIONS.toy` → `UseToy(tonumber(toy))`.
  **`SECURE_ACTIONS.macro` (line 450) runs the `macro` attribute first and only falls back to
  `macrotext` when `macro` is unset.** Couchcraft never sets `macro`, but T2's snippet clears it too
  so that can never happen.
- **Mounts** (`MountJournalDocumentation.lua`): `GetMountIDs()`, and `GetMountInfoByID(id)` →
  `name, spellID, icon, isActive, isUsable, sourceType, isFavorite, isFactionSpecific, faction,
  shouldHideOnChar, isCollected, mountID, isSteadyFlight` (may return nothing).
  **`GetMountFromSpell(spellID)` → mountID** (for `/cc ring add mount <spell link>`). Events
  `NEW_MOUNT_ADDED`, `MOUNT_JOURNAL_USABILITY_CHANGED`.
- **Pets**: `PetJournalInfoDocumentation.lua` has `GetOwnedPetIDs`, plus events `COMPANION_LEARNED`,
  `COMPANION_UNLEARNED`, `COMPANION_UPDATE`, `NEW_PET_ADDED`, `PET_JOURNAL_LIST_UPDATE` and
  `PET_JOURNAL_PET_DELETED`. `Blizzard_Collections/Classic/Blizzard_PetCollection.lua` (loaded on
  camelot per the TOC) uses `GetPetInfoByPetID(guid)` → `speciesID, customName, level, xp, maxXp,
  displayID, isFavorite, name, icon, …`, `GetPetInfoBySpeciesID(id)` → `name, icon, …`,
  `PetIsSummonable`, `PetIsRevoked`, `PetIsFavorite`, `GetPetCooldownByGUID(guid)` → `start,
  duration, enable`, and `GetSummonedPetGUID`.
- `/summonpet` (`Blizzard_ChatFrameBase/Shared/SlashCommands.lua:1674`) tries
  `FindPetIDByName`, then `C_PetJournal.SummonPetByGUID(arg)`, so a GUID argument works.
- Battle pet links: `battlepet:` link handling exists in shared chat/AH code (e.g.
  `Blizzard_ChatFrameBase/Mainline/ChatFrameUtilOverrides.lua:64`). Whether Forever's pets produce
  them is unverified. Parse `|Hbattlepet:(%d+)` (the species ID is the first field) and fall back to
  names.
- **Professions**: `Blizzard_ProfessionsBook/Camelot/Blizzard_ProfessionsBook.lua:21`. On Forever,
  **`GetProfessions()` returns `prof1, prof2, firstAid, fishing, cooking`**. There's no
  archaeology: the third value is first aid. `GetProfessionInfo(index)` → `name, texture, rank,
  maxRank, numSpells, spellOffset, skillLine, …`. Rule used here: walk the returned indexes in
  return order, skipping nils. That gives "prof 1, prof 2, then secondaries" (secondaries in return
  order: first aid, fishing, cooking).
- `SKILL_LINES_CHANGED` is in `SkillInfoDocumentation.lua`. `SPELLS_CHANGED` is already registered.

## T1: Accept mount, pet and toy slices and show their name, icon and greyed state
- Depends on: none
- Files: Couchcraft/RingData.lua (edit), Couchcraft/RingDisplay.lua (edit), Couchcraft/Rings.lua
  (edit: macro icon only), .luacheckrc (edit), tests/wow_stubs.lua (edit), tests/stubs_spec.lua
  (edit), tests/ring_data_spec.lua (edit), tests/ring_display_spec.lua (edit), tests/rings_spec.lua
  (edit), tests/ring_editor_spec.lua (edit), tests/static_spec.lua (edit)
- Do:
  - `RingData.lua`: `IsValidKind` accepts `"mount"`, `"pet"`, `"toy"` as well (so `Normalize`
    keeps and `AddSlice` takes them; IDs stay positive integers). Expose the kind list (e.g.
    `RingData.KINDS`) for other files. `IsGreyed`: `mount`, `pet` and `toy` are greyed when
    `not known or not usable` (plus the existing `onCooldown` rule). Callers fill `known`/`usable`
    per the spec's rules (below). Spell/item rules unchanged. Update the header comment.
  - `RingDisplay.lua` (every API looked up at call time, under `pcall`, secret values never compared
    or concatenated):
    - `RingDisplay.MountInfo(mountID)`: plain `name, spellID, icon, isUsable, isCollected,
      shouldHideOnChar` from `C_MountJournal.GetMountInfoByID`, or nil.
    - `RingDisplay.PetForSpecies(speciesID)`: the GUID of the owned pet of that species that is not
      revoked and is summonable, the favourite one first, else the first in `GetOwnedPetIDs` order.
      Returns nil when there's none or the GUID is secret/not a string. `EntryInfo` runs on every
      cooldown event (in combat too), so build a species → GUID map lazily and clear it on
      `PET_JOURNAL_LIST_UPDATE`, `COMPANION_LEARNED`, `COMPANION_UNLEARNED` and
      `PET_JOURNAL_PET_DELETED` (each registered under `pcall(ns.RegisterEvent, …)`). Don't walk
      every owned pet per call. Clearing a Lua table is safe in combat.
    - `EntryInfo` for the new kinds (header field list updated):
      - mount: name and icon from `MountInfo`; `known = isCollected and not shouldHideOnChar`
        (spec edge case: a wrong-faction mount already in a ring is greyed); `usable = isUsable`;
        `info.spellID` kept for T2.
      - pet: name and icon from `C_PetJournal.GetPetInfoBySpeciesID`; `info.guid =
        PetForSpecies(id)`; `known = usable = guid ~= nil`; cooldown from
        `GetPetCooldownByGUID(guid)` through `ReadCooldown`.
      - toy: name and icon from `C_ToyBox.GetToyInfo` (2nd/3rd returns), falling back to
        `C_Item.GetItemNameByID` / `GetItemIconByID` with `RequestLoadItemDataByID` when uncached;
        `known = PlayerHasToy(id) == true`; `usable = C_ToyBox.IsToyUsable(id) ~= false` when that
        function exists, else true (not in the export); cooldown from `C_Item.GetItemCooldown`. No
        count.
      - Defaults as now: name `"<kind>:<id>"`, question-mark icon, `displayName = name`.
    - `RingDisplay.IsGreyed` passes the new kinds through unchanged (no count rule).
  - `Rings.lua` macro icon (`WantedIcon`, spec 009): slice 1's icon for every kind. Either extend
    `ICON_LOOKUPS` or use `EntryInfo(slice).icon`. Keep the rule that a missing/secret/invalid icon
    gives `RingData.QUESTION_MARK_ICON` (`EntryInfo`'s fallback is the path string; don't let that
    replace the file ID). `SliceName` already goes through `EntryInfo`.
  - `.luacheckrc`: add `C_MountJournal`, `C_PetJournal`, `C_ToyBox`, `C_ToyBoxInfo`,
    `PlayerHasToy`, `GetProfessions`, `GetProfessionInfo` (read-only, with a comment naming the
    export source). All later tasks need them; adding them here avoids stub conflicts.
  - `tests/wow_stubs.lua`: fake collections driven by test data, cleared by `Reset`:
    `C_MountJournal.GetMountIDs/GetMountInfoByID/GetMountFromSpell`;
    `C_PetJournal.GetOwnedPetIDs/GetPetInfoByPetID/GetPetInfoBySpeciesID/PetIsSummonable/
    PetIsRevoked/PetIsFavorite/GetPetCooldownByGUID`; `C_ToyBox.GetNumFilteredToys/GetToyFromIndex/
    GetToyInfo/GetNumLearnedDisplayedToys/IsToyUsable` (optional: a test can remove it);
    `C_ToyBoxInfo.IsUsingDefaultFilters`; `PlayerHasToy`; `GetProfessions` (five returns as on
    Camelot) and `GetProfessionInfo`. Add **no** `Set*` functions. Make every setter on these tables
    raise if called (e.g. via a metatable `__index` that errors on names starting `Set`, or explicit
    raising stubs for `C_ToyBox.SetFilterString`, `SetCollectedShown`, `SetUncollectedShown`,
    `C_ToyBoxInfo.SetDefaultFilters`, `C_PetJournal.SetFavorite`, `C_MountJournal.SetIsFavorite`), so
    a hidden call fails a test. Return orders follow the export findings above.
  - `tests/static_spec.lua` (AC5 static): no `Couchcraft/*.lua` file contains `C_ToyBox%.Set`,
    `C_ToyBoxInfo%.Set`, `C_PetJournal%.Set`, `C_MountJournal%.Set`, `ForceToyRefilter`,
    `SummonByID`, or `LoadAddOn` together with `Blizzard_Collections`. No file names
    `CollectionsJournal`, `ToyBox` frames (`ToyBox%f[^_%w]`, careful not to match `C_ToyBox`),
    `PetJournal` frames or `MountJournal` frames (match frame globals, not the `C_` namespaces).
- Acceptance:
  - AC7: `Normalize` keeps `{ kind = "mount"|"pet"|"toy", id = <positive integer> }`, drops bad IDs
    (0, negative, fraction, string) and still drops other kinds (`"macro"`, `"equipset"`). An
    existing item/spell save loads unchanged. `AddSlice` accepts the new kinds, refuses duplicates by
    kind+id, and a mount and a toy with the same number are not duplicates.
  - AC9 (data part): `EntryInfo` gives the right name and icon per kind from the stubs, falls back
    for uncached data (placeholder name, question mark, load requested for toys), and never raises
    with the APIs missing. Editor slot names show mount/pet/toy names. `WantedIcon` returns slice 1's
    icon for each kind and the question-mark file ID when it's unknown.
  - AC10: greyed cases are mount not collected / hidden on char / `isUsable` false; pet with no
    owned summonable pet / revoked only / pet cooldown; toy not owned / `IsToyUsable` false / item
    cooldown. Not greyed are a usable mount, a summonable pet off cooldown, an owned usable toy, and
    a toy when `IsToyUsable` is missing. Spell/item greying unchanged (existing tests pass).
  - AC5 (static part): the static test above passes, and the raising stubs make any setter call fail.
  - AC6 (part): uncached mount/pet/toy data gives a placeholder and no error.
  - Pet favourite-else-first resolution and the cache reset on a pet journal event are unit-tested.
  - AC14 (part): lint clean; busted with the export reports 0 pending.
- Tests:
  - `tests/stubs_spec.lua`: each new stub, return orders, `Reset`, setters raising.
  - `tests/ring_data_spec.lua`: AC7 and `IsGreyed` for the new kinds.
  - `tests/ring_display_spec.lua`: `EntryInfo` per kind (names, icons, known/usable, cooldowns,
    secrets skipped, APIs missing), `PetForSpecies` (favourite, first owned, revoked/unsummonable
    skipped, secret GUID → nil, cache cleared by `PET_JOURNAL_LIST_UPDATE`).
  - `tests/rings_spec.lua`: macro icon for a mount/pet/toy in slice 1. `/cc ring list` shows the
    new kinds' names (slices put into saved data directly; adding comes in T3).
  - `tests/ring_editor_spec.lua`: slot names for the new kinds.
  - `tests/static_spec.lua`: AC5 static checks.
- Sensitive: yes (SavedVariables: saved slice validation now keeps three new kinds; first read-only
  use of the collections APIs, guarded by the static no-setter / no-load test)
- Status: done
- Record:
  - Completed: 2026-11-28
  - Files: Couchcraft/RingData.lua (edit), Couchcraft/RingDisplay.lua (edit), Couchcraft/Rings.lua (edit),
    .luacheckrc (edit), tests/wow_stubs.lua (edit), tests/stubs_spec.lua (edit),
    tests/ring_data_spec.lua (edit), tests/ring_display_spec.lua (edit), tests/rings_spec.lua (edit),
    tests/ring_editor_spec.lua (edit), tests/static_spec.lua (edit)
  - Review rounds: 1 (approved first round; nits only)
  - Coder model: opus (sensitive)
  - Security: PASS (no findings above low)
  - Tests: added stub, data, display, rings, editor and static (AC5) tests; luacheck clean, busted 1474 passing, 0 pending
  - Open nits:
    - Security low: static_spec's read-only guard misses `ToggleCollectionsJournal` / `CollectionsJournal_LoadUI`
      (both load Blizzard_Collections); add them to `COLLECTION_WRITES`.
    - No tests for secret-value choices on pets/toys (secret revoked/summonable/PlayerHasToy/IsToyUsable).
    - Pet/toy names and icons not passed through `Plain()` like mount ones; a secret toy name skips the C_Item fallback.
  - Unverified: `C_ToyBox.IsToyUsable` existence on Forever (absent from export, treated as optional);
    pet map relies on `PET_JOURNAL_LIST_UPDATE` firing once the journal loads; pet "summonable" read only
    when the cache is built (test plan: dead pet then heal, or learn first summonable pet).
  - Carry to: T2 must update `tests/ring_spec.lua` and the display `Layout` test, which still use `"mount"`
    as a skipped kind with `SetSlices`. `EntryInfo` keeps `info.spellID` (mount) and `info.guid` (pet) for T2.
    `wow.collectionWrites` must stay empty in new tests.

## T2: Make ring slices summon mounts, call pets and use toys through the secure button
- Depends on: T1
- Files: Couchcraft/Ring.lua (edit), Couchcraft/RingDisplay.lua (edit), Couchcraft/Rings.lua (edit),
  tests/ring_spec.lua (edit), tests/ring_display_spec.lua (edit), tests/rings_spec.lua (edit)
- Do:
  - `Ring.lua` `SliceAction(slice)` returns `type, value` per the spec table. Mount and pet values
    come from T1's helpers through `ns.RingDisplay`, looked up at call time (`Ring.lua` stays free
    of `C_` calls):
    - `item` → `"item", "item:<id>"`; `spell` → `"spell", id` (unchanged).
    - `mount` → `"spell", RingDisplay.MountInfo(id).spellID`, or `"spell", nil` when unknown.
    - `toy` → `"toy", id`.
    - `pet` → `"macro", "/summonpet " .. guid`, or `"macro", nil` when there's no GUID (spec edge
      case: the click does nothing).
    - **Every valid saved slice takes its slot**, even with a nil value, so slot N always matches
      saved slice N (spec 010 fixed slots). Only invalid slices are skipped, as now (they can't
      exist after `Normalize`).
  - `SetSlices` also writes `slice-N-kind` and `slice-N-id` (the saved kind and ID) and clears them
    for unused slots. `RingDisplay.lua` `ButtonEntries` reads those two attributes instead of
    parsing `slice-N-type`/`value`, so `display.entries` holds the saved kind/id for every kind (a
    mount shows as a mount, not as its spell).
  - `PRE_CLICK_SNIPPET`: before choosing, clear `item`, `spell`, `toy`, `macrotext` **and `macro`**
    (Export findings: `SECURE_ACTIONS.macro` prefers `macro`). Then `item`/`spell`/`toy` →
    `type = kind` and `SetAttribute(kind, value)`; `macro` → `type = "macro"` and
    `SetAttribute("macrotext", value)`; anything else → `type` nil. Keep the snippet text rules
    (no closure keyword, no table braces; see the file header) and update the header's list of
    attributes the snippets set.
  - `Rings.lua`:
    - `Rings.RefreshActions()` (or similar): out of combat, for each created ring, compare each
      slot's `SliceAction` with the button's current `slice-N-type`/`value`. Call `SetSlices`
      **only** for rings where something changed (`SetSlices` closes an open ring, so an unchanged
      ring must not be rebuilt). In combat, mark those rings with `Rings.MarkRebuild`;
      `RunPendingRebuilds` at `PLAYER_REGEN_ENABLED` already handles them. Run it on
      `PET_JOURNAL_LIST_UPDATE`, `COMPANION_LEARNED`, `COMPANION_UNLEARNED`,
      `PET_JOURNAL_PET_DELETED`, `NEW_MOUNT_ADDED` and `MOUNT_JOURNAL_USABILITY_CHANGED`, each under
      `pcall(ns.RegisterEvent, …)`. Make sure T1's pet cache is cleared before the GUIDs are read
      for the same event (same handler, or clear first). This covers login: pet data that isn't
      loaded at `Init` arrives with `PET_JOURNAL_LIST_UPDATE` and fills in `macrotext`.
    - `UpdateOpenRings` (display only, safe in combat) is also registered for `NEW_MOUNT_ADDED`,
      `MOUNT_JOURNAL_USABILITY_CHANGED`, `COMPANION_UPDATE`, `PET_JOURNAL_LIST_UPDATE`,
      `TOYS_UPDATED`, `NEW_TOY_ADDED` and `SKILL_LINES_CHANGED`, each under `pcall` and outside the
      existing plain loop.
  - Update the comments in `Ring.lua` and `Rings.lua` that list what the snippet sets or what kinds
    exist.
- Acceptance:
  - AC8: after `SetSlices`, a mount slice has `slice-N-type` = `"spell"` with the mount's spell ID,
    a toy has `"toy"` with the item ID, and a pet has `"macro"` with `"/summonpet <GUID>"` for the
    favourite (else first) owned pet. A pet with no owned pet keeps its slot with type `"macro"` and
    no value. A ring of item, pet (unowned), spell keeps the spell in slot 3. Running the snippet
    (existing snippet test harness) for each kind sets `type` and the matching attribute, and leaves
    `item`, `spell`, `toy`, `macrotext`, `macro` cleared from a previous slice (set them all first,
    then pick a slice of another kind).
  - AC9 (ring part): `display.entries` / `display.infos` show the saved kind/id and the T1 name for
    mount, pet and toy slices. Labels show those names.
  - Pet change: a favourite change followed by `PET_JOURNAL_LIST_UPDATE` out of combat rewrites the
    `macrotext`. With nothing changed, the event calls no `SetSlices` (an open ring stays open). In
    combat it writes no attribute and the rebuild runs at `PLAYER_REGEN_ENABLED`.
  - AC10 (ring part): greyed labels/icons update on the new events under `InCombatLockdown()`, with
    no attribute writes.
  - Existing ring, paging and snippet tests pass. Lint clean. Busted with the export: 0 pending.
  - For the test plan (AC12, AC13): mount summons via `type = "spell"` (spec open question: fallback
    `/cast <name>` if not), tapping while mounted dismounts, the pet is called/dismissed, the toy is
    used, profession spells cast. Also check no taint after use in and out of combat.
- Tests:
  - `tests/ring_spec.lua`: AC8 attributes per kind, slot keeping, kind/id attributes, snippet clears
    and sets for each kind.
  - `tests/ring_display_spec.lua`: `ButtonEntries` from kind/id attributes, labels for new kinds.
  - `tests/rings_spec.lua`: `RefreshActions` changed/unchanged/combat, events registered, open ring
    not closed by an unchanged refresh.
- Sensitive: yes (secure button attributes and the restricted pre-click snippet; rebuilds and
  combat deferral; a `macrotext` built from collection data)
- Status: done
- Record:
  - Completed: 2026-11-28
  - Files: Couchcraft/Ring.lua (edit), Couchcraft/RingDisplay.lua (edit), Couchcraft/Rings.lua (edit),
    tests/ring_spec.lua (edit), tests/ring_display_spec.lua (edit), tests/rings_spec.lua (edit)
  - Review rounds: 1 (approved first round; nits only)
  - Coder model: opus (sensitive)
  - Security: PASS (no findings above low; added a pet-GUID check — at most 64 letters/digits/hyphens —
    so `/summonpet <guid>` can only ever be one command)
  - Tests: SliceAction per kind, AC8 attributes, fixed slots, unsafe GUIDs, snippet clearing all five
    attributes, ActionsDiffer, RefreshActions (changed/unchanged/combat deferral/late pet data),
    display events, AC10 in combat; luacheck clean, busted 1534 passing, 0 pending
  - Open nits:
    - `EachAction` comment (Ring.lua ~405) says it returns one value; it returns `(stoppedEarly, count)`.
    - `Ring.MAX_GUID_LENGTH` is a public writable field read by the GUID check; make it file-local.
    - `ActionsDiffer` allocates a closure per ring on each `MOUNT_JOURNAL_USABILITY_CHANGED` (cheap).
    - Security low: a changed `GetOwnedPetIDs` order (no favourite) can change the picked GUID and
      close an open ring on rebuild.
  - Unverified: whether `/summonpet` is registered on Forever (PET_BATTLE slash category, game mode);
    `type="spell"` with a mount spell ID summons/dismounts (AC12); toy use via `type="toy"`; no
    "Interface action failed" for each kind in and out of combat; mount data arriving after Init
    fills in on mount events; a pending rebuild at PLAYER_REGEN_ENABLED closes an open ring.
  - Carry to: `Ring.SliceAction` and `RingMeta:ActionsDiffer` are public; `Rings.RefreshActions()`
    rebuilds only changed rings. Stub secure-action emulation records only item/spell actions, so
    toy/macro tests check attributes after the tap.

## T3: Add mounts, pets and toys with /cc ring add and Rings.AddEntry
- Depends on: T2, T4
- Files: Couchcraft/RingCommands.lua (edit), Couchcraft/Rings.lua (edit),
  tests/ring_commands_spec.lua (edit), tests/rings_spec.lua (edit)
- Do:
  - `RingCommands.ParseEntry`: when the first word (case-insensitive) is `mount`, `pet` or `toy`
    followed by text, classify the rest:
    - `mount`: `|Hspell:(%d+)` → `{ kind = "mount", spellID = n }`, else `{ kind = "mount", name }`.
    - `pet`: `|Hbattlepet:(%d+)` → `{ kind = "pet", id = speciesID }`, else `{ kind = "pet", name }`.
    - `toy`: `|Hitem:(%d+)`, `item:N` or `N` → `{ kind = "toy", id }`, else `{ kind = "toy", name }`.
    - The keyword alone (no text) → a distinct result the handler answers with a usage line.
    - Text without a keyword is classified exactly as today.
    Note in the header: a bag item whose name starts with "Mount "/"Pet "/"Toy " now needs its link
    or ID (keyword first, per the spec). `UsageLines` lists the three forms. `mount`/`pet`/`toy`
    are **not** added to `RingData.RESERVED` (see "What's there already").
  - `Rings.lua`:
    - `Rings.AddEntry(ring, kind, id)` accepts `"mount"`, `"pet"`, `"toy"`. `ResolveEntry` checks
      by ID: the mount is collected and not `shouldHideOnChar`; the pet species has an owned
      summonable pet (`PetForSpecies`); the toy passes `PlayerHasToy`. A failure gives a clear
      message ("You haven't collected that mount." / "You don't have that pet." / "You don't own
      that toy.", wording the coder's choice).
    - Name lookups reuse T4's lists (exact name, case-insensitive): mounts in
      `RingPicker.Mounts()`, pet species in `RingPicker.Pets()`, toys in `RingPicker.Toys()` (the
      Toy Box's filtered list). A mount spell link → `C_MountJournal.GetMountFromSpell`, then the
      ID check. No match: "No collected mount named X." / "No pet named X." / "No toy named X." (typed
      text escaped with `EscapeTyped`). For an unmatched toy name while
      `RingPicker.ToyFilterHiding()` is true, the message adds that the Toy Box filters hide some
      toys (Collections → Toys). Never compare a secret name.
    - `Add` routes the new results through `RingRefusal` → `AddResolved`, so duplicates, a full
      ring and combat are refused and a success saves, rebuilds and syncs the macro icon. Update the
      "Add what?" line to mention the new forms.
    - `List` already prints `(<kind>)`. Check `remove`/`move` messages name the new kinds (via
      `SliceName`).
- Acceptance:
  - AC11: `/cc ring add mount Swift Palomino` (any case) adds `{ kind = "mount", id = mountID }`.
    `add mount <spell link>` works. `add pet <name>` / `<battlepet link>` adds the species. `add
    toy <name|link|ID>` adds the item ID. An uncollected/hidden mount, unowned pet or unowned toy is
    refused with a message. An unknown name prints the "No … named" message, plus the filter note for
    toys while the filters hide toys. Duplicate, full and combat are refused as for items.
    Unprefixed `add <item or spell>` behaves exactly as before (existing tests unchanged). `list`,
    `remove`, `move` show the new names and kinds. `help` lists the new forms.
  - `/cc ring mount add …` still targets a ring with ID `mount`.
  - Lint clean. Busted with the export: 0 pending.
  - For the test plan: whether pet chat links are `battlepet:` links on Forever (spec open
    question 4).
- Tests:
  - `tests/ring_commands_spec.lua`: keyword parsing (case, links, IDs, empty), unprefixed unchanged,
    `mount`/`pet`/`toy` as ring IDs, usage lines.
  - `tests/rings_spec.lua`: each add form, refusals, filter message, list/remove/move output,
    secret names skipped.
- Sensitive: no (command parsing and text; every save goes through the existing edit API and T2's
  rebuild; collection reads are read-only)
- Status: done
- Record:
  - Completed: 2026-11-28
  - Files: Couchcraft/RingCommands.lua (edit), Couchcraft/Rings.lua (edit),
    tests/ring_commands_spec.lua (edit), tests/rings_spec.lua (edit)
  - Review rounds: 2 (round 1: should-fix — Mount Journal chat links are `|Hmount:<spellID>` and
    weren't parsed; now `|Hmount:` then `|Hspell:`. Nits fixed: "That isn't a mount." for non-mount
    spell links, secret-name toy test, ring-ID `mount` test now targets that ring. Round 2: approved)
  - Coder model: sonnet
  - Security: n/a (Sensitive: no; reviewer checked typed/linked input — echoed text goes through
    `EscapeTyped`, only `%d+` IDs are saved; no issues)
  - Tests: ParseEntry keyword block (links, IDs, names, keyword alone, "Mountain Dew"/"Petal",
    ring IDs mount/pet/toy, usage lines); Rings add/refuse/filter-note/list/move/remove for the new
    kinds; luacheck clean, busted 1557 passing, 0 pending
  - Open nits: `add mount <item link>` doesn't use `C_MountJournal.GetMountFromItem` (outside spec).
  - Unverified: Mount Journal link form on Forever (`mount:` vs `spell:`); pet links are
    `battlepet:<speciesID>`; `GetMountFromSpell` behaves as documented; toy filter note inherits T4's
    `GetNumLearnedDisplayedToys` risk.
  - Carry to: a bare keyword (`add mount`) always prints its usage line, so a bag item named exactly
    "Mount"/"Pet"/"Toy" can only be added by link or ID.

## T4: List professions, mounts, pets and toys for the picker, with the Toy Box filter check
- Depends on: T1
- Files: Couchcraft/RingPicker.lua (edit), tests/ring_picker_spec.lua (edit)
- Do:
  - `RingPicker.TABS = { "items", "spells", "professions", "mounts", "pets", "toys" }`.
    `Rows(tab, slices)` dispatches to each list (unknown tab → Items, as now). Rows keep the current
    shape (`kind`, `id`, `name`, `icon`, `loading`, `disabled`). `disabled` uses `TakenSet` with the
    row's saved kind.
  - `Professions(slices)`: indexes from `GetProfessions()` in return order (skip nils; Export
    findings). For each, `GetProfessionInfo(index)` gives `numSpells`, `spellOffset`. For book items
    `spellOffset + 1 … spellOffset + numSpells` in the player bank: Spell type, not passive → a
    `kind = "spell"` row named with `RingData.SpellDisplayName` (spec 014, load request as in
    `AddSpell`). Cap `numSpells` like `MAX_LINE_ITEMS`. **Order: profession order, then book
    order** (not by name). One spell ID once.
  - `Mounts(slices)`: `C_MountJournal.GetMountIDs()`, kept when `isCollected` and not
    `shouldHideOnChar` (`RingDisplay.MountInfo`). `kind = "mount"`, `id = mountID`. A missing name →
    placeholder row (`loading`, `"mount:<id>"`).
  - `Pets(slices)`: `GetOwnedPetIDs()` → `GetPetInfoByPetID`, skipping revoked or unsummonable pets
    and secret GUIDs/species. One row per species named by species name (8th return, not the custom
    name), `kind = "pet"`, `id = speciesID`.
  - `Toys(slices)`: `i = 1 … GetNumFilteredToys()` → `GetToyFromIndex(i)`, kept when
    `PlayerHasToy`. Name/icon from `GetToyInfo`, else a placeholder plus
    `C_Item.RequestLoadItemDataByID`. `kind = "toy"`, `id = itemID`. Never calls a `Set*`,
    `ForceToyRefilter` or `LoadAddOn`.
  - `RingPicker.ToyFilterHiding()`: true when `C_ToyBoxInfo.IsUsingDefaultFilters()` returns
    exactly false, **or** the number of owned toys in the filtered list is less than
    `C_ToyBox.GetNumLearnedDisplayedToys()` (plain numbers only). False when neither check can be
    made (spec: never "just in case") and when the player owns no toys.
  - `RingPicker.Note(tab)`: the note text for the Toys tab while `ToyFilterHiding()` is true (e.g.
    "Some toys are hidden by your Toy Box filters (Collections → Toys)."), nil for every other tab
    and otherwise. Keep it generic (a per-tab check table) so later lists reuse it (spec rule 6).
  - Sort: mounts, pets and toys by name (case-insensitive) then ID, placeholders last (existing
    `Order`). Items/Spells unchanged (no de-duplication with Professions).
  - Header comment: the new lists, rules and the read-only guarantee.
- Acceptance:
  - AC2: with stub professions (e.g. Mining with Find Minerals, Smelting and a passive; Cooking;
    First Aid), the rows are the non-passive spells only, grouped in profession order then book
    order, saved kind `spell`, with rank names. Recipes aren't touched (only `numSpells` book items
    are read).
  - AC3: collected, not-hidden mounts only. Uncollected and `shouldHideOnChar` are excluded. Rows
    have `kind = "mount"`, `id = mountID`.
  - AC4: two pets of one species → one row. Revoked/unsummonable-only species → no row.
    `kind = "pet"`, `id = speciesID`, species name.
  - AC5: only owned toys from the filtered list. With the raising stubs, no setter is called.
  - AC5b (data part): `Note("toys")` is non-nil for non-default filters, and for fewer owned shown
    than learned. It's nil with default filters and all shown, with no toys owned, with both APIs
    missing, and for every other tab.
  - AC6 (data part): rows already in the ring are `disabled` in every list (a profession spell in the
    ring is disabled in Professions and Spells). Placeholders for uncached mount/toy data, no errors.
  - Every list is empty, not an error, when its APIs are missing. Lint clean. Busted with the export:
    0 pending.
- Tests:
  - `tests/ring_picker_spec.lua`: AC2 to AC6 cases above, sorting, secrets skipped, missing APIs,
    `Rows` dispatch for all six tabs.
- Sensitive: no (read-only collection and spellbook reads; no frames, attributes or saves)
- Status: done
- Record:
  - Completed: 2026-11-28
  - Files: Couchcraft/RingPicker.lua (edit), tests/ring_picker_spec.lua (edit)
  - Review rounds: 2 (round 1: should-fix — Mounts added pickable placeholder rows for uncollected
    mounts and for mounts with no data; fixed by listing only collected, not-hidden mounts and
    skipping nil MountInfo. Also added ToyFilterHiding comment and a learned-count Note test.
    Round 2: approved)
  - Coder model: sonnet
  - Security: n/a (Sensitive: no; reviewer flagged nothing security-relevant)
  - Tests: ~27 cases added for Professions, Mounts, Pets, Toys, Note/ToyFilterHiding, TABS/Rows;
    luacheck clean on T4 files (2 line-length warnings in T2's in-progress tests/ring_spec.lua),
    busted 1513 passing, 0 pending
  - Open nits: `Note("toys")` walks the filtered toy list a second time on each rebuild (could take a
    shown count from `Toys()`).
  - Unverified: whether `GetNumLearnedDisplayedToys` follows the Collected filter (test plan: uncheck
    Collected in the Toy Box, confirm the note appears); profession `spellOffset` matches Blizzard's
    profession book but is untested on Forever; whether `GetMountInfoByID` returns nothing for
    not-in-game mounts.
  - Carry to: T5 shows `RingPicker.Note(tab)` under the tabs; `RingPicker.TOY_FILTER_NOTE` holds the
    text. Per the spec rule ("currently hiding something"), a non-default filter with no owned toys shows no note.

## T5: Show six picker tabs with LB/RB paging and the outside-filter note
- Depends on: T3, T4
- Files: Couchcraft/RingEditorState.lua (edit), Couchcraft/RingEditor.lua (edit),
  tests/ring_editor_state_spec.lua (edit), tests/ring_editor_spec.lua (edit)
- Do:
  - `RingEditorState.lua`: `pickerTab` takes the six `RingPicker.TABS` names (keep a local copy of
    the order, or read `ns.RingPicker.TABS` at call time: the state file loads before RingPicker).
    `SetMode("picker")` still starts on `"items"`. LB/RB step one tab back/forward **without wrap**
    (no action at an end, or return nil). `pickerTab` actions are returned only when the tab
    changes. Add a way to select a tab directly for mouse clicks (e.g.
    `RingEditorState.SetPickerTab(state, name)` returning the `pickerTab` action, row reset to 1).
    `PickerPrompts`: LB "Previous tab" / RB "Next tab", disabled at the first/last tab (wording
    consistent with the browse footer's "Previous"/"Next"). X stays unbound.
  - `RingEditor.lua`:
    - Six `PanelTopTabButtonTemplate` tabs in TABS order (labels Items, Spells, Professions, Mounts,
      Pets, Toys), kept in a list (`picker.tabs`). `DrawPicker` selects the open one with
      `SetPickerTabSelected`. A click selects that tab directly through the state helper (still
      only while shown, out of combat, in picker mode). Keep the flat fallback. They must fit the
      picker's width with readable labels: adjust `minTabWidth`/`maxTabWidth`/`tabPadding`, the tab
      x positions, the tab font, and/or `WIDTH` (the task decides; note the choice in a comment and
      keep the grid and buttons laid out). The tabs must not overlap each other or pass the
      picker's right edge.
    - Empty line per tab (e.g. "No usable items in your bags.", "No spells.", "No professions
      learned.", "No mounts collected.", "No pets collected.", "No toys to show."), replacing the
      two-way choice.
    - Outside-filter note: one font string (`GameFontDisableSmall` or similar) directly under the
      tabs, above the rows. Its text is `RingPicker.Note(state.pickerTab)`, recomputed in
      `RebuildPickerRows` (every tab change and every refresh). While it shows, the rows (and the
      empty line) move down by its height and the visible row count/scroll (`ScrollToFocus`,
      `PICKER_ROWS`) stay inside the picker. Hidden otherwise. It's never a row: D-pad and A skip it.
      Comment that future Blizzard-filter lists reuse it (spec rule 6).
    - Events: `RefreshShown` also on `NEW_MOUNT_ADDED`, `MOUNT_JOURNAL_USABILITY_CHANGED`,
      `COMPANION_UPDATE`, `PET_JOURNAL_LIST_UPDATE`, `TOYS_UPDATED`, `NEW_TOY_ADDED`,
      `SKILL_LINES_CHANGED`, each under `pcall(ns.RegisterEvent, …)` (`SPELLS_CHANGED` is already
      there). The queue already gives one redraw per frame.
    - `pickerAdd` already calls `Rings.AddEntry(ring, row.kind, row.id)`, which takes the new kinds
      after T3.
  - Update the header comments (tabs, LB/RB, note).
- Acceptance:
  - AC1: the picker opens on Items. LB at Items and RB at Toys do nothing. RB steps Items → Spells →
    Professions → Mounts → Pets → Toys, and LB steps back. Clicking a tab opens it. Six tabs in that
    order with those labels. In controller style the footer shows LB "Previous tab" (disabled on
    Items) and RB "Next tab" (disabled on Toys); with mouse/keyboard style there's no footer (spec
    007 rule, existing check).
  - AC5b: the note shows on Toys only while `RingPicker.Note` returns text, and the first row sits
    lower by the note's height. It hides on every other tab, and on Toys once the filters are
    default (refresh via `TOYS_UPDATED`). D-pad focus never lands on it.
  - AC6: disabled rows draw dimmed and A on them does nothing (existing rule) on every tab. Each
    empty tab shows its own line.
  - Picking a mount/pet/toy/profession row adds it (through T3's `AddEntry`) and returns to browse
    with the new slot focused. A refused add stays on the same tab and row.
  - Six tabs fit: each tab's left edge is past the previous tab's right edge, and the last ends
    inside the picker (from the stub sizes).
  - Existing editor tests pass (updated where they asserted the two tabs or "Items"/"Spells"
    footer labels). Lint clean. Busted with the export: 0 pending.
  - For the test plan (AC5b manual, AC13): change a Toy Box filter, reopen Toys, the note appears;
    reset, it's gone; the Toy Box filters are unchanged after using Couchcraft; the labels are
    readable at default UI scale.
- Tests:
  - `tests/ring_editor_state_spec.lua`: LB/RB stepping and ends, direct select, prompts and
    enabled state per tab, opens on items.
  - `tests/ring_editor_spec.lua`: six tabs (order, labels, click select, fit), empty lines per tab,
    note show/hide/offset/not focusable, refresh events rebuild the current tab, adding from each
    new tab.
- Sensitive: no (insecure editor UI; the editor's existing LB/RB bindings and Blizzard tab template
  use are unchanged in kind; adds go through the existing edit API)
- Status: done
- Record:
  - Completed: 2026-11-28
  - Files: Couchcraft/RingEditorState.lua (edit), Couchcraft/RingEditor.lua (edit),
    tests/ring_editor_state_spec.lua (edit), tests/ring_editor_spec.lua (edit)
  - Review rounds: 1 (approved first round; nits only)
  - Coder model: sonnet
  - Security: n/a (Sensitive: no; reviewer flagged nothing security-relevant)
  - Tests: tab stepping/no wrap, SetPickerTab, prompts per tab, six-tab fit, clicks (combat/mode
    guards), empty lines, adding from each new tab, dimmed duplicates, note show/hide/shift/no focus/
    scroll, seven refresh events; existing two-tab tests updated; luacheck clean, busted 1574 passing,
    0 pending
  - Open nits: `VisibleRows` sits between `RebuildPickerRows`'s doc comment and that function
    (RingEditor.lua ~371-377).
  - Unverified: real tab widths and label readability at -6 padding; narrow tabs' edge art at the 40 px
    minimum width; "Add slice" title vs the Items tab at `PICKER_TAB_X = 64` (move right ~8 px if they
    touch); note height/wrap; whether the seven collection events fire on Forever.
  - Carry to: none (last task).

## Acceptance criteria map
- AC1: T5 · AC2: T4 · AC3: T4 · AC4: T4 · AC5: T1 (static, raising stubs), T4 · AC5b: T4 (data),
  T5 (UI) · AC6: T1, T4, T5 · AC7: T1 · AC8: T2 · AC9: T1, T2 · AC10: T1, T2 · AC11: T3 ·
  AC12/AC13 (manual): test-plan notes in T2, T3, T5 (addon-tester) · AC14: every task (lint, busted 0
  pending) + `/build-ticket` release step (version 0.7.4).

## Gaps
None. Every acceptance criterion maps to a task.

## Questions for the user
Answered by the user (2026-11-28):
1. Never call `C_ToyBox.ForceToyRefilter()`. If the Toys tab is empty until Collections has been
   opened once, it shows its empty line (allowed by the spec). Revisit after the in-game test.
2. Secondary professions stay in `GetProfessions()` return order on Forever: first aid, fishing,
   cooking.

## T6: Summon pets from the ring through SummonPetByGUID instead of /summonpet macro text
Fix found in the in-game test (2026-11-28). Spec updated by user decision (see "Using entries in a
ring" → "Why pets don't use `/summonpet` macro text").
- Depends on: T1–T5
- Problem: a pet slice's button gets `type="macro"`, `macrotext="/summonpet <GUID>"` correctly
  (checked in game: slot 8 held `macro /summonpet BattlePet-0-0000000BACC1`), but nothing happens
  when the ring is used, with no error. The same text runs from a test button pressed with `/click`
  in chat, and typed `/summonpet <GUID>` works. The ring button is pressed by the ring's macro on
  Blizzard's gamepad action bar; the game doesn't run `macrotext` from a button a macro pressed.
- Files: Couchcraft/Ring.lua (edit), tests/ring_spec.lua (edit), tests/wow_stubs.lua (edit: let
  `C_PetJournal.SummonPetByGUID` be called and recorded instead of raising), tests/static_spec.lua
  (edit: allow `SummonPetByGUID` only in Ring.lua; every other collection write stays forbidden),
  tests/stubs_spec.lua (edit if the stub change needs it), plus any other test that asserted the
  pet macro attributes (e.g. tests/rings_spec.lua, tests/ring_display_spec.lua).
- Do:
  - `ACTION_BUILDERS.pet` returns `"pet"`, guid (same GUID check as now: string, at most 64 letters,
    digits or hyphens). Keep fixed slots: an unresolved pet keeps its slot with a nil value.
  - `PRE_CLICK_SNIPPET`: clear `pet-guid` together with the other action attributes, on both the
    open path and the pick path (after the `down` check). For `kind == "pet"`: clear `type` (no
    secure action) and set `pet-guid` to the value. Item/spell/toy unchanged; the macro branch can
    go if nothing else uses it.
  - Ring button `PostClick` (insecure, set once when the button is created, out of combat):
    `function(self, button, down)` — do nothing on a down click or in combat (`InCombatLockdown()`);
    otherwise read `pet-guid`, re-check it with the same GUID rule, and call
    `C_PetJournal.SummonPetByGUID(guid)` under `pcall`, looked up at call time. Never write
    attributes from `PostClick`.
  - Keep `ActionsDiffer`, `RefreshActions`, `slice-N-kind/id` and display behaviour working with the
    new `"pet"` type.
  - Update Ring.lua's header and snippet comments.
- Tests: pet slice attributes (`slice-N-type = "pet"`, value = GUID); snippet sets `pet-guid` and
  clears `type` for a pet, and clears `pet-guid` for every other kind, the dead zone and the open
  tap; PostClick summons once on the up click, never on the down click, never in combat, never with
  a bad or missing GUID, and survives a missing or raising API; a non-pet slice after a pet slice
  doesn't summon; static test still forbids every other collection write and allows
  `SummonPetByGUID` only in Ring.lua.
- Sensitive: yes (secure button scripts, restricted snippet, first state-changing collection call)
- Status: done
- Record:
  - Completed: 2026-11-28
  - Files: Couchcraft/Ring.lua (edit), Couchcraft/RingDisplay.lua (edit, comment), tests/wow_stubs.lua (edit),
    tests/ring_spec.lua (edit), tests/rings_spec.lua (edit), tests/stubs_spec.lua (edit), tests/static_spec.lua (edit)
  - Review rounds: 1 (approved first round; nits only)
  - Coder model: opus (sensitive)
  - Security: PASS (two lows: SummonPetByGUID protection on Forever needs the in-game check; no test
    enforces that PostClick never writes attributes)
  - Tests: 10 new ring_spec T6 tests (pet-guid set/cleared on every path, up click only, never in combat,
    bad GUIDs, missing/raising API, paged ring); pet expectations updated in ring_spec/rings_spec; stub
    allows and records SummonPetByGUID; static test allows it only in Ring.lua and forbids the other
    collection writers; luacheck clean, busted 1586 passing, 0 pending
  - Open nits: `SummonPickedPet` returns true even when the pcall fails (comment wording);
    `Ring.MAX_GUID_LENGTH` now informational only; redundant `count >= 1` assert in static_spec; no
    stub/static check that PostClick never calls SetAttribute.
  - Unverified: pet summons from the ring through its action-bar macro with no "Interface action
    failed"/ADDON_ACTION_BLOCKED; then Escape and Blizzard's gamepad bar still work (no "blocked from an
    action only available to the Blizzard UI"); tapping the pet already out dismisses it; picking a
    pet in combat does nothing, no error.
  - Carry to: T2's macro-text pet path and its GUID-injection concern are gone; T2's
    `Ring.MAX_GUID_LENGTH` nit is closed.
