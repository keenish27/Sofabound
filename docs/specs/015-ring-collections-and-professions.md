# 015: Mounts, pets, toys and professions in rings

Status: Built
Client: 16001
Version bump: patch (0.7.3 → 0.7.4) (user decision)

## Goal
Let players put their collections (mounts, pets, toys) and their profession skills
(Blacksmithing, Find Minerals, Cooking…) in a ring, so a controller player can summon a mount,
call a pet, use a toy or open a profession from a ring instead of digging through menus.

## User stories
- As a controller player, I open the Add slice picker, page with LB/RB to **Mounts**, pick my
  favourite mount, and from then on I summon it from my ring.
- As a controller player, I add a pet from the **Pets** tab and call it out (or dismiss it) from
  my ring.
- As a controller player, I add a toy from the **Toys** tab and use it from my ring.
- As a crafter, I add Blacksmithing and Find Minerals from the **Professions** tab, without
  seeing a list of recipes.
- As a keyboard player, `/cc ring add mount Swift Palomino` (or `pet …`, `toy …`) adds the same
  entries.

## Behavior

### Picker tabs (user decision: six tabs, LB/RB)
1. The Add slice picker (spec 011) gets six top tabs, in this order:
   **Items, Spells, Professions, Mounts, Pets, Toys**.
2. **LB / RB** move to the previous / next tab, **without wrap** (memory: matches Blizzard).
   This replaces spec 011's "LB = Items, RB = Spells". X stays unbound in the picker.
3. Footer (controller style only, spec 007): `LB Previous tab` / `RB Next tab`, each drawn
   disabled at the first / last tab. Exact wording is the task's choice but must be consistent
   with the other footer prompts.
4. The picker opens on **Items** as now. Mouse clicks on a tab select it.
5. Six tabs must fit the picker's width with readable labels (resize tabs or the picker; the
   task decides). Blizzard's `PanelTopTabButtonTemplate` stays the tab look (spec 013).
6. Each tab reuses the existing row look: icon, name, and a disabled look for entries already in
   the ring. An empty tab shows a short line (e.g. "No mounts collected.").

### Rows per tab
All lists are built by `RingPicker` (pure-ish module, every API looked up at call time and
pcall'd, as now). Rows are sorted by name (case-insensitive), then ID.

- **Professions** (user decision: every profession book spell): for each index from
  `GetProfessions()` (primary 1, primary 2, archaeology if present, fishing, cooking, first aid),
  `GetProfessionInfo(index)` gives `numSpells` and `spellOffset`; each spell book item
  `spellOffset + 1 … spellOffset + numSpells` in the player bank that is a non-passive spell is
  a row (e.g. Blacksmithing; Mining's Find Minerals and Smelting; Enchanting's Disenchant;
  Cooking; First Aid; Fishing). Recipes are never listed. Saved as **kind `"spell"`** (no new
  kind): they behave exactly like spells in the ring. Rank text follows spec 014.
  Sorted in profession order (prof 1, prof 2, then secondaries), then book order — not by name —
  so each profession's spells sit together.
- **Mounts**: `C_MountJournal.GetMountIDs()` (unfiltered), keeping mounts with `isCollected`
  and not `shouldHideOnChar` (from `C_MountJournal.GetMountInfoByID`). Saved as
  **kind `"mount"`, id = mountID**.
- **Pets** (user decision: one row per pet kind): `C_PetJournal.GetOwnedPetIDs()` (unfiltered),
  grouped by species (`C_PetJournal.GetPetInfoByPetID`). One row per species, named by the
  species name. Revoked or unsummonable pets (`PetIsRevoked`, `PetIsSummonable` false) don't
  count. Saved as **kind `"pet"`, id = speciesID**.
- **Toys** (user decision: follow the Toy Box's filters): Couchcraft **never calls any
  `C_ToyBox.Set*` function**. Rows come from `C_ToyBox.GetNumFilteredToys()` /
  `C_ToyBox.GetToyFromIndex(i)`, keeping toys with `PlayerHasToy(itemID)` true. When the Toy
  Box's filters are hiding toys, the tab shows the outside-filter note (see "Outside-filter
  note" below). Saved as **kind `"toy"`, id = item ID**.
  If `C_ToyBox` isn't loaded until Blizzard_Collections loads, the task checks the export; the
  list must not force-load Blizzard UI in a way that taints it (`C_AddOns.LoadAddOn` of
  Blizzard_Collections is allowed only if the export shows it's safe; otherwise an empty list
  with a line saying to open Collections once is acceptable and noted).
- **Items / Spells**: unchanged. If profession spells already show in Spells today, they stay
  there too (no de-duplication; out of scope).

Uncached names/icons: placeholder row + fill-in on the load event, as items do today.

### Outside-filter note (user decision: general rule, shown only when relevant)
1. **Rule**: whenever a Couchcraft list depends on a filter set **outside Couchcraft** (in
   Blizzard's UI), and that filter is **currently hiding something** from the list, the view
   shows a short note saying so and where to change it. When nothing is hidden, no note.
2. **Look**: one line of small text (e.g. `GameFontDisableSmall` or similar) directly under the
   picker's tabs, above the rows; the rows move down to make room only while it shows. It is
   text, not a focusable row (D-pad skips it). Wording example: "Some toys are hidden by your
   Toy Box filters (Collections → Toys)."
3. **This spec's only case: Toys tab.** "Hiding something" = the Toy Box isn't on its default
   filters (`C_ToyBoxInfo.IsUsingDefaultFilters()` false, present in the export's
   ToyBoxInfoDocumentation.lua) **or** the filtered list has fewer owned toys than the player
   owns (if a total-owned count is available, e.g. `C_ToyBox.GetNumLearnedDisplayedToys` vs a
   learned total; the coder checks what exists). If neither check is available, the note is not
   shown (never shown "just in case").
4. Mounts and Pets use unfiltered lists, Items/Spells/Professions read no Blizzard filter, so
   they never show the note. The spellbook's "show all ranks" setting is ignored (spec 014), so
   no note there either.
5. The note's state is recomputed whenever the tab's rows are rebuilt (tab change, refresh
   events such as `TOYS_UPDATED`).
6. **Future lists** that read a Blizzard-side filter follow the same rule (reuse the same note
   widget; a spec adding such a list names the filter and its "hiding" check).

### Using entries in a ring
How the ring's secure button acts on the second tap (spec 008/011 snippet; values are set as
attributes out of combat when the ring is rebuilt):

| Kind | Secure action | Value stored in attributes |
|---|---|---|
| `spell` (incl. professions) | `type = "spell"` (unchanged) | spell ID |
| `mount` | no secure action (`type` cleared); the snippet stores the mount ID in `mount-id` and the ring button's insecure `PostClick` calls `C_MountJournal.SummonByID(mountID)` (user decision 2026-11-30, see below) | the saved mount ID |
| `toy` | `type = "toy"` (`SECURE_ACTIONS.toy` exists in the export) | item ID |
| `pet` | no secure action (`type` cleared); the snippet stores the GUID in `pet-guid` and the ring button's insecure `PostClick` calls `C_PetJournal.SummonPetByGUID(guid)` (user decision 2026-11-28, see below) | GUID resolved at rebuild |

- **Pet GUID**: at rebuild (out of combat) the species resolves to the owned pet marked
  favourite, else the first owned one (owned-ID order). Summoning the pet already out
  dismisses it (Blizzard behaviour, accepted). When pets change (journal update event), rings
  holding pets are rebuilt out of combat; in combat the rebuild waits for `PLAYER_REGEN_ENABLED`.
- The snippet's handling of `slice-N-type` grows from item/spell to item/spell/toy/pet/mount; it
  must clear every attribute it may have set before (`item`, `spell`, `toy`, `macro`, `macrotext`,
  `pet-guid`, `mount-id`) so a previous slice's value never leaks.
- **Why pets don't use `/summonpet` macro text** (found in game, 2026-11-28): the ring button is
  only ever pressed by the ring's macro on Blizzard's action bar, and the game doesn't run a
  secure button's `macrotext` when a macro pressed the button (no error, nothing happens). The
  same `macrotext` runs from a plain `/click` in chat, and `/summonpet <GUID>` typed works. So the
  pet is summoned by the API that `/summonpet` itself calls, from the ring button's `PostClick`.
  `C_PetJournal.SummonPetByGUID` is called by Blizzard's own insecure pet journal code and isn't
  marked restricted in the export. It and `C_MountJournal.SummonByID` (below) are the **only**
  collection calls that change state. It's called only from that `PostClick`, only on the up click
  that picked a pet slice, and only out of combat (pets can't be summoned in combat; the click
  does nothing then, with no error).
- **Why mounts don't cast their spell** (found in game, v0.9.0, 2026-11-30): mounts first used
  `type = "spell"` with the mount's spell ID. Summon Warhorse (mount 2923, spell 1279399;
  collected and usable) didn't summon from the ring that way, or with its name as the `spell`
  value. Black Skeletal Horse (mount 3038) did summon by name; its spell ID wasn't tested. Why the
  Warhorse cast fails isn't known. `C_MountJournal.SummonByID(2923)` summoned it from chat, and
  the ring summoned it on a real action bar press when a temporary `PostClick` hook made that
  call. Blizzard's Mount Journal uses the same call to summon, and the export doesn't mark it
  restricted. It's called only from the ring button's `PostClick`, only on the up click that
  picked a mount slice, only out of combat (in combat it can only dismount, see below), and
  only with a positive whole number below 2^31, because `SummonByID(0)` summons a random
  favourite.
- **Mount on the second tap while mounted**: `SummonByID` is called again, which dismounts out of
  combat (checked in game with the fix, with no cast, 2026-11-30). Blizzard's journal calls
  `SummonByID` only to summon, and calls `C_MountJournal.Dismiss` for the active mount. `Dismiss`
  stays banned; using it needs a user decision.
- **Dismounting in combat** (user request, 2026-11-30; the user says a normal mount button can do
  this): when the picked mount is the active one (`isActive` from `GetMountInfoByID` is plain true),
  the ring button's `PostClick` calls the global `Dismount()`, which is what `/dismount` calls and
  isn't marked restricted in the export. It's called only on the up click, only in combat, under
  `pcall`. Another mount, or one whose `isActive` is missing or secret, does nothing, and nothing is
  ever summoned in combat. Checked in game with a temporary hook (2026-11-30) and with the finished
  fix (reported 2026-12-01): it dismounted, with no errors at the time. Later in the same fight,
  opening Sofabound's page in Options showed a failed-action message. A control run without the ring
  showed it too, so it doesn't need `Dismount()`; it's a separate open issue (see test plan 015's
  results). Out of combat `SummonByID` still does both.

### Look in the ring and editor
- Icon and name per kind: mounts from `GetMountInfoByID` (name, icon); pets from
  `C_PetJournal.GetPetInfoBySpeciesID` (name, icon); toys from `C_ToyBox.GetToyInfo` (falling
  back to `C_Item` name/icon); professions as spells (spec 014 display name).
- Ring labels (spec 014), editor slot names and the macro icon (spec 009: slot 1's icon) work for
  every kind.
- **The mount being ridden** shows the client's active icon, like Blizzard's action bar (user
  request, 2026-11-30): `Interface\Icons\Spell_Nature_WispSplode`. Blizzard's Lua gets that icon from
  `C_ActionBar.GetActionTexture`, so it isn't in the export. It was matched by eye to the user's
  screenshot and **still needs its in-game check in the ring**. Only an open ring's entry shows it
  (both styles). The flyout's center icon, the editor, the picker and the macro icon keep the
  mount's own icon (`EntryInfo.icon` doesn't change).
- **Greyed** (`RingData.IsGreyed`, extended with plain values only):
  - `mount`: not collected, or not usable right now (`isUsable` false: e.g. indoors, in combat).
    The mount being ridden (`isActive`) is never greyed, in combat too (user request, 2026-11-30).
  - `pet`: no owned summonable pet of that species, or summon on cooldown.
  - `toy`: not owned (`PlayerHasToy` false), not usable (`C_ToyBox.IsToyUsable` false), or on
    cooldown (item cooldown).
  - `spell` (incl. professions): unchanged.
- A slice whose mount/pet/toy is no longer owned stays in the ring, greyed (like a used-up item);
  nothing is removed automatically.
- Ring state refreshes on the relevant events (task checks names in the export), e.g.
  `NEW_MOUNT_ADDED`, `MOUNT_JOURNAL_USABILITY_CHANGED`, `COMPANION_UPDATE`,
  `PLAYER_MOUNT_DISPLAY_CHANGED`, `PET_JOURNAL_LIST_UPDATE`, `TOYS_UPDATED`, `NEW_TOY_ADDED`,
  `SKILL_LINES_CHANGED`, `SPELLS_CHANGED`. An open picker refreshes its current tab on these too.

### Slash command: `/cc ring [ID] add` (user decision: also accepts the new kinds)
- New forms, keyword first, case-insensitive:
  - `/cc ring add mount <name or mount spell link>`
  - `/cc ring add pet <name or battle pet link>`
  - `/cc ring add toy <name, item link or item ID>`
- Names match a collected mount / owned pet species / owned toy by exact name,
  case-insensitively. No match: "No collected mount named X." / "No pet named X." /
  "No toy named X." (exact wording task's choice, same style as existing add messages).
- Toys by name are looked up in what the Toys tab can see (the Toy Box's filtered list) plus
  any toy given as a link or ID (`PlayerHasToy`); an unmatched toy name, while the Toy Box's
  filters are hiding toys (same check as the note), gets a message that mentions the filters.
- Text without one of these keywords works exactly as today (items and spells, including
  profession spells by name if the existing spell lookup finds them).
- Same rules as now: duplicates refused, full ring refused, combat refused, saves + rebuild +
  macro icon update. `list`, `remove`, `move`, `clear` show and handle the new kinds.
- `help` / usage lines mention the new forms. `mount`, `pet`, `toy` are add keywords, not
  ring-subcommand names; ring IDs named `mount`/`pet`/`toy` stay allowed unless the parser can't
  tell them apart (task decides; if reserved, add them to the reserved list and note it).

## Data & SavedVariables
- `CouchcraftCharDB.rings.list[*].slices[*] = { kind, id }` keeps its shape. `kind` may now
  also be `"mount"`, `"pet"` or `"toy"`; `id` stays a positive integer (mountID, speciesID,
  item ID). Profession entries are plain `"spell"` slices.
- `RingData` validation (`IsValidKind`) accepts the three new kinds. `Normalize` keeps them.
- **Upgrade**: no migration; existing item/spell slices unchanged.
- **Downgrade note** (not a requirement): an older Couchcraft would drop the new kinds as
  invalid on load. Accepted.
- Nothing new in `CouchcraftDB`. Pet GUIDs are never saved (resolved at rebuild).

## Events / APIs involved
All confirmed present in the export's API docs or Blizzard code unless marked:
- Professions: `GetProfessions`, `GetProfessionInfo` (used by
  `Blizzard_ProfessionsBook/Camelot/Blizzard_ProfessionsBook.lua`), `C_SpellBook.GetSpellBookItemInfo`.
- Mounts: `C_MountJournal.GetMountIDs`, `GetMountInfoByID` (MountJournalDocumentation.lua).
  `SummonByID` and the global `Dismount()` (PlayerScriptDocumentation.lua) are used only as
  described under "Using entries in a ring".
- Pets: `C_PetJournal.GetOwnedPetIDs`, `GetPetInfoByPetID`, `GetPetInfoBySpeciesID`,
  `PetIsSummonable`, `PetIsRevoked`, `GetPetCooldownByGUID` (seen in
  `Blizzard_Collections/Classic/Blizzard_PetCollection.lua`, which Forever loads),
  `SummonPetByGUID` (called by `/summonpet` in `Blizzard_ChatFrameBase/Shared/SlashCommands.lua`
  and by the Classic pet journal; used only as described under "Using entries in a ring").
- Toys: `C_ToyBox.GetNumFilteredToys`, `GetToyFromIndex`, `GetToyInfo`, `IsToyUsable`,
  `PlayerHasToy`; secure `type = "toy"` (`Blizzard_FrameXML/SecureTemplates.lua`).
  `C_ToyBox` isn't in the generated API docs (only `C_ToyBoxInfo`); the coder confirms each
  function in Blizzard code before use. **Unverified** on Forever until tested in game.
- New globals go into `.luacheckrc` and `tests/wow_stubs.lua` after checking the export.
- Files (expected): `RingData.lua`, `RingPicker.lua`, `RingEditor.lua`, `RingEditorState.lua`,
  `Ring.lua` (snippet), `Rings.lua` (rebuild, greying, events, add), `RingCommands.lua`,
  `RingDisplay.lua`.

## Combat & taint considerations
- Picker, editor, adding, rebuilding attributes: out of combat only (unchanged).
- Using a slice in combat goes through the secure snippet as now. Mounts and pets can't be
  summoned in combat by game rules; they show greyed, and picking one does nothing, with no error.
  The exception is the mount being ridden: it isn't greyed, and picking it dismounts (`Dismount()`
  from the ring button's `PostClick`, see "Using entries in a ring").
- Never call `C_ToyBox.Set*`, `C_PetJournal.Set*`, `C_MountJournal.Set*` or any other
  Blizzard filter/favourite setter. Read-only use of collections APIs only, with two
  exceptions, both from the ring button's `PostClick` (see "Using entries in a ring"):
  `C_PetJournal.SummonPetByGUID` and `C_MountJournal.SummonByID`. The ring
  button's `PostClick` script is set when the button is created (out of combat).
- Don't load, hook or touch Blizzard_Collections frames (`CollectionsJournal`, `ToyBox`, …).
- Pet GUIDs and names are strings: guard with `issecretvalue` before comparing or
  concatenating; a secret value skips the row / falls back.
- In-game signal: no "Interface action failed", no `ADDON_ACTION_BLOCKED`, no Lua errors.

## Addon communication
None.

## Edge cases
- No collections / no professions: tab shows its empty line; LB/RB still move through all six.
- Toy Box filters hide everything: Toys tab shows the outside-filter note and its empty line.
- Player owns no toys: empty line only, no note (nothing is hidden).
- Pet released / mount or toy lost after adding: slice stays, greyed; pet slice with no owned pet
  of that species has no GUID (click does nothing).
- Favourite pet changes: next rebuild picks the new favourite.
- Profession unlearned: its spell slices go greyed (not known), as any unknown spell.
- Faction-specific mount on the wrong faction: not listed (`shouldHideOnChar`); if already in a
  ring (e.g. shared IDs), greyed.
- Uncached mount/pet/toy data on login: placeholder names, filled in on load events, no errors.
- Login/reload in combat: pet GUID resolution waits for out of combat.
- Ring IDs `mount`, `pet`, `toy` from older saves keep working (see slash command note).

## Out of scope
- Recipes / crafting lists, profession specializations.
- Random mount / random favourite pet entries, Summon Random Favorite Mount.
- Heirlooms, appearances/transmog, equipment sets, macros as entries.
- Removing profession spells from the Spells tab.
- Search or filtering inside the picker.
- Changing or resetting Blizzard's Toy Box filters.
- The Couchcraft action-bar slot picker (separate later spec, memory).

## Acceptance criteria
- [ ] AC1: The picker shows six tabs in order Items, Spells, Professions, Mounts, Pets, Toys; it opens on Items; LB/RB move one tab back/forward without wrap; clicking a tab selects it; footer shows the tab prompts, disabled at the ends, only in controller style.
- [ ] AC2: Professions lists each non-passive spell from every `GetProfessions()` entry's `GetProfessionInfo` spell range (no recipes), grouped by profession, saved as `spell` slices.
- [ ] AC3: Mounts lists collected mounts not hidden for the character, from the unfiltered `GetMountIDs`, saved as `{ kind = "mount", id = mountID }`.
- [ ] AC4: Pets lists one row per owned summonable species, saved as `{ kind = "pet", id = speciesID }`.
- [ ] AC5: Toys lists owned toys from the Toy Box's filtered list; no `C_ToyBox.Set*` (or any collection `Set*`) is ever called (static test).
- [ ] AC5b: The outside-filter note shows on the Toys tab only while the Toy Box filters hide toys (non-default filters or fewer shown than owned), is hidden otherwise and on every other tab, is not focusable, and updates when the tab's rows rebuild. Manual: change a Toy Box filter, reopen the Toys tab, the note appears; reset filters, it's gone.
- [ ] AC6: Entries already in the ring are disabled in every tab; empty tabs show their empty line; uncached data shows a placeholder and fills in without errors.
- [ ] AC7: `RingData` accepts and keeps `mount`, `pet`, `toy` slices with positive integer IDs and still rejects other kinds; existing saves load unchanged.
- [ ] AC8: Rebuild sets the secure attributes per the table (mount → no secure action, `mount-id` set to the saved mount ID and summoned by the ring button's `PostClick` through `C_MountJournal.SummonByID`, out of combat, on the up click only; in combat, picking the active mount calls `Dismount()` instead, and nothing is summoned; toy → `type="toy"`; pet → no secure action, `pet-guid` set to the favourite-else-first owned pet's GUID and summoned by the ring button's `PostClick` through `C_PetJournal.SummonPetByGUID`, out of combat, on the up click only), and the snippet clears `item`, `spell`, `toy`, `macro`, `macrotext`, `pet-guid` and `mount-id` before setting a slice's.
- [ ] AC9: Ring labels, editor slot names and the macro icon show the right name and icon for every kind. In an open ring, the mount being ridden shows the active icon; the macro icon and the editor don't change.
- [ ] AC10: Greying follows the rules above for mount, pet and toy; spell greying is unchanged.
- [ ] AC11: `/cc ring add mount|pet|toy <name/link/ID>` adds the matching entry with the usual rules and messages; unmatched names print a clear message; unprefixed `add` behaves as before; `list`/`remove`/`move` show the new kinds; help lists the new forms.
- [ ] AC12 (manual): in game, from a ring: a mount summons (and dismounts when tapped mounted), a pet is called and dismissed, a toy is used, Blacksmithing opens its window, Find Minerals toggles tracking.
- [ ] AC13 (manual): after adding and using each kind in and out of combat, opening the Collections journal and the Professions book, no "Interface action failed", `ADDON_ACTION_BLOCKED` or Lua errors, and the Toy Box's filters are unchanged.
- [ ] AC14: TOC version is 0.7.4; lint and busted pass with 0 pending.

## Open questions
(To check in the export or in game during tasks; none block planning.)
- Is `C_ToyBox` available before Blizzard_Collections loads? If not, can Couchcraft read the
  toy list without loading it, or must the Toys tab stay empty until the player opens
  Collections once?
- Do profession spells already appear in the Spells tab today (they live outside the spell book's
  skill lines)? Only informational.
- Do Forever's Classic-style pets have battle pet links (`|Hbattlepet:`) for `/cc ring add pet`?
  If not, name-only is fine.

### Answered (2026-11-30, in game, with a user decision)
- `type = "spell"` with a mount's spell ID doesn't summon every mount on Forever, and neither does
  the mount's name. Mounts use `C_MountJournal.SummonByID` (see "Using entries in a ring").
- Picking the active mount in combat dismounts with `Dismount()`.

### Answered (2026-11-28, user decision)
- Couchcraft never calls `C_ToyBox.ForceToyRefilter()`. An empty Toys tab before Collections has
  been opened shows its empty line.
- Secondary professions are listed in `GetProfessions()` return order (on Forever: first aid,
  fishing, cooking).
