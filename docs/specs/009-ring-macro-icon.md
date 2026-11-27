# 009: Ring macro icon from slice 1

Status: Approved
Client: 16001
Version bump: patch (0.6.0 → 0.6.1)

## Goal

The ring macro shows what's in the ring: its icon is slice 1's icon instead of a question
mark, kept up to date as the ring changes, without ever overriding an icon the player picked.

## User stories

- As a controller player, my `CC Ring 1` button on the action bar shows the icon of the first
  thing in my ring, so I can tell my rings apart at a glance.
- As a player with alts, each character's ring macro shows that character's own slice 1,
  because the macro is now per character.
- As a player who picked my own icon for the macro, Couchcraft leaves it alone. If I want the
  automatic icon back, I set the macro's icon to the question mark (or delete the macro and run
  `/cc ring macro` again).

## Behavior

### Character macro (changes spec 008)

1. `/cc ring macro` now creates, or reuses, a **character macro** named `CC Ring <ID>`
   (`CreateMacro(name, icon, body, true)`), not an account macro. Body, name and the
   "put it on the cursor" step are unchanged from spec 008.
2. Finding the existing macro looks only at this character's macros (indices
   `MAX_ACCOUNT_MACROS + 1` to `MAX_ACCOUNT_MACROS + MAX_CHARACTER_MACROS`). An account macro
   with the same name is not this ring's macro. (`GetMacroIndexByName` returns the first match,
   which may be the account one; use it only when it returns an index in the character range,
   otherwise scan the character range with `GetMacroInfo`.)
3. All character macro slots full → print `All character macro slots are full. Delete one and
   try again.` and stop.
4. **Old account macro:** when `/cc ring macro` runs and an account macro with the ring's macro
   name exists (left over from v0.6.0), print once per run:
   `An older account macro named CC Ring 1 also exists. It still works, but you can delete it in /macro.`
   Couchcraft never edits, deletes or manages the icon of an account macro.

### The icon

5. **Wanted icon** for a ring: slice 1's icon, using the same lookups the ring display uses —
   item: `C_Item.GetItemIconByID`; spell: `C_Spell.GetSpellTexture`. When the ring is empty or the
   lookup returns nothing usable, the wanted icon is the question mark (`134400`,
   `INV_Misc_QuestionMark`).
6. **Who owns the icon.** Read the macro's chosen icon with `C_Macro.GetSelectedMacroIcon(index)`
   (this is what Blizzard's macro icon picker reads; it's the stored icon, not the dynamic one an
   action button shows). Fall back to `select(2, GetMacroInfo(index))` when `C_Macro` or the
   function is missing. The icon is **Couchcraft's** when it is:
   - the question mark (file ID `134400` or the path `Interface\Icons\INV_Misc_QuestionMark`,
     case-insensitive), or
   - equal to the icon Couchcraft last set on this ring's macro (saved, see Data).

   Anything else is **the player's icon** and is never changed.
7. **When the icon is updated** (only these points, all out of combat):
   - `/cc ring macro`: a new macro is created with the wanted icon. An existing character macro
     gets the wanted icon if the icon is Couchcraft's; otherwise only its body is fixed (if stale)
     and its icon is left as is (`EditMacro(index, nil, nil, body)`).
   - After a successful `/cc ring add`, `remove` or `clear`: if this character has the ring's
     macro and its icon is Couchcraft's and differs from the wanted icon, set it with
     `EditMacro(index, nil, wantedIcon)`. No message is printed for the icon change.
   - Nothing happens on login, reload, zoning or when item data finishes loading.
8. Whenever Couchcraft sets an icon (create or edit) and the call succeeds, it saves that icon as
   the ring's "last set" icon. A failed or raising `EditMacro` / `CreateMacro` is caught (`pcall`)
   and leaves the saved value unchanged; a failed icon update after an edit prints nothing (the
   ring edit itself still succeeded).
9. **Handing control back:** the player sets the macro's icon to the question mark in `/macro`.
   It switches to slice 1's icon at the next `/cc ring add/remove/clear` or `/cc ring macro`
   (not immediately). Or the player deletes the macro and runs `/cc ring macro` again.
10. No macro on this character (never created, or deleted) → ring edits don't create one and
    print nothing extra.

## Data & SavedVariables

- Per character (`CouchcraftCharDB.rings.list[i]`, the ring record): new optional field
  `macroIcon` — the icon (number file ID or string path) Couchcraft last set on this ring's
  character macro. Default: absent.
- `RingData.Normalize` drops a `macroIcon` that isn't a positive integer number or a non-empty
  string; it never raises on garbage.
- Upgrade from 0.6.0: no record has `macroIcon`. Existing account macros are left alone (see 4).
  A character macro named `CC Ring 1` the player may have made by hand counts as this ring's
  macro; its icon is Couchcraft's only if it is the question mark.
- Macros themselves live in the game's character macros, not in SavedVariables.

## Events / APIs involved

- `CreateMacro(name, icon, body, perCharacter)`, `EditMacro(index, name, icon, body)`,
  `GetMacroInfo`, `GetMacroIndexByName`, `GetNumMacros` (second return = character macro count),
  `PickupMacro` — as in spec 008, now for character macros.
- `C_Macro.GetSelectedMacroIcon(index)` — used by Blizzard_MacroUI in the export
  (`Blizzard_MacroIconSelector.lua`); unverified on Forever beyond that. Optional: fall back to
  `GetMacroInfo`'s icon.
- `Constants.MacroConsts.MAX_CHARACTER_MACROS` (30 in the export's generated docs) with a
  fallback of 30, like the existing `MAX_ACCOUNT_MACROS` fallback of 120.
- `C_Item.GetItemIconByID`, `C_Spell.GetSpellTexture` (already used by RingDisplay).
- New APIs read must be added to `.luacheckrc` deliberately.

## Combat & taint considerations

- All icon work happens inside `/cc ring add/remove/clear/macro`, which are already refused in
  combat. No icon work is deferred to `PLAYER_REGEN_ENABLED`; a ring rebuild deferred by combat
  doesn't affect the icon (the icon is set from the saved record right after the edit).
- Macros aren't secure frames; editing one doesn't touch Couchcraft's secure ring buttons or
  Blizzard's controller state. Couchcraft doesn't hook or write to Blizzard's macro UI.

## Addon communication

None.

## Edge cases

- Ring empty at `/cc ring macro` → macro created with the question mark.
- Slice 1 removed → icon becomes the new slice 1's icon; last slice removed or `clear` → question
  mark.
- Adding to a non-empty ring (slice 1 unchanged) → no `EditMacro` call (wanted icon equals current).
- Slice 1 is an item whose data isn't cached: `GetItemIconByID` normally works from instant data;
  if it returns nil, the question mark is used and stays Couchcraft's, so the next edit retries.
- Player picks, by hand, the exact icon Couchcraft last set → indistinguishable; treated as
  Couchcraft's. Accepted.
- Player picks the question mark → Couchcraft's again (by design, story 3).
- `EditMacro` returns a new index (macros re-sort by name); use the returned index when it's a
  number, as spec 008's code does.
- Macro APIs missing → `/cc ring macro` prints spec 008's "Macros aren't available" message; ring
  edits skip the icon silently.
- Several rings (future spec): every rule above is per ring ID; nothing assumes ring 1.
- Old account macro and new character macro both on bars → both open the same ring (same
  `/click` body). Only the character one gets the icon.

## Out of scope

- Updating the icon on login, reload, or when item data arrives later.
- Watching the macro window (`UPDATE_MACROS`) to react to the player's icon change immediately.
- Migrating, deleting or editing the old account macro.
- A command to reset the icon (delete + recreate, or the question mark, covers it).
- Icons from any slice other than slice 1; dynamic icons via `#showtooltip`.

## Acceptance criteria

- [ ] AC1: `/cc ring macro` on a character with no `CC Ring 1` character macro calls
  `CreateMacro("CC Ring 1", icon, "/click CouchcraftRing1", true)` where icon is slice 1's icon,
  or `134400` when the ring is empty, saves that icon in the ring record's `macroIcon`, and puts
  the macro on the cursor. (unit test)
- [ ] AC2: With an account macro named `CC Ring 1` and no character macro, `/cc ring macro` creates
  a character macro, never calls `EditMacro`/`DeleteMacro` on the account macro, and prints the
  "older account macro" line. Without an account macro, that line isn't printed. (unit test)
- [ ] AC3: With all character macro slots full and no existing character macro, `/cc ring macro`
  prints the "character macro slots are full" message and creates nothing. (unit test)
- [ ] AC4: Rerunning `/cc ring macro` on an existing character macro whose icon is Couchcraft's
  (question mark or the saved `macroIcon`) sets it to slice 1's icon; whose icon is anything else
  leaves the icon unchanged (body still fixed if stale). (unit test)
- [ ] AC5: After `add` to an empty ring, `remove 1`, and `clear`, the character macro's icon
  becomes the new slice 1's icon / the question mark, when the icon was Couchcraft's. `add` to a
  non-empty ring doesn't call `EditMacro`. (unit test)
- [ ] AC6: When the macro's icon is the player's (not the question mark, not the saved
  `macroIcon`), no ring edit or `/cc ring macro` changes it. Setting it to the question mark makes
  the next edit apply slice 1's icon. (unit test)
- [ ] AC7: Slice 1 a spell → the spell's texture is used. (unit test)
- [ ] AC8: No character macro → ring edits make no macro API write calls and print nothing extra.
  Missing `C_Macro.GetSelectedMacroIcon` → `GetMacroInfo`'s icon is used. A raising `EditMacro`
  during an edit leaves `macroIcon` unchanged and the edit still succeeds. (unit test)
- [ ] AC9: `RingData.Normalize` keeps a valid `macroIcon` and drops invalid ones (table, 0,
  negative, non-integer, empty string) without raising. (unit test)
- [ ] AC10: In game: `/cc ring macro` with an item in slice 1 gives a character macro (in `/macro`'s
  character tab) showing that item's icon on the action bar; `/cc ring remove 1` and `clear` change
  it; a hand-picked icon survives a ring edit; picking the question mark and then a ring edit
  restores slice 1's icon. Another character's ring macro shows its own slice 1. No Lua errors,
  no "Interface action failed". (manual)
- [ ] AC11: TOC version is `0.6.1`. (unit test / static check)

## Open questions

- `C_Macro.GetSelectedMacroIcon` exists in the export's macro UI but is unverified on Forever;
  confirm in game (AC10). If it's missing, the `GetMacroInfo` fallback may return the dynamic
  icon for question-mark macros — fine here, since a `/click` body has no spell to resolve.
- Whether `GetMacroInfo`/`GetSelectedMacroIcon` returns `134400` or a path for the question mark
  on Forever; the rule accepts both.

## Decisions (build, 2026-11-27)

Confirmed by the user during task planning:
- A macro write counts as successful only when it returns an index ≥ 1; only then is the icon
  remembered as Couchcraft's.
- If the macro's current icon can't be read (no `C_Macro` and no `GetMacroInfo`, or a secret
  value), it counts as the player's and is never changed.
- The "older account macro" line prints after the outcome line, including when slots are full.
