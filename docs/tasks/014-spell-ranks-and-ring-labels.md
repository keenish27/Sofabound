# Tasks for 014: Spell ranks in names, Blizzard-style ring labels
Spec: docs/specs/014-spell-ranks-and-ring-labels.md

Two tasks, one per spec part. T2 depends on T1: the ring labels show T1's display name. Both edit
`Couchcraft/RingDisplay.lua` and `tests/wow_stubs.lua`, so they run one after the other (no
parallel tasks).

- T1: Part A, spell rank in names (pure helper, picker rows and sort, editor slot names, the
  ring's entry data, load-on-demand and redraw events). Sensitive: no (plain data and font-string
  text; the new events only trigger the existing redraw paths, which already run in combat for
  cooldown events; no secure frames, attributes, bindings or Blizzard frames).
- T2: Part B, the ring look (icon position and size, per-slice labels, label colour, center name
  removed, title moved up, fallback layout). Sensitive: no (insecure display only, like spec 010
  T2: plain unprotected textures and font strings, created in `Attach` / placed in `Layout` out
  of combat as now; `Update` only sets text and colour; `Ring.lua`, the secure snippet and
  `Layout`'s combat guard don't change).

Release: the patch bump (0.7.2 → 0.7.3) and the CHANGELOG entry are done by `/build-ticket`'s
release step after T2, as for specs 008 to 013. No task for them.

No new files, so no TOC change and no change to the `Ring*.lua` count in `tests/static_spec.lua`.
No SavedVariables change.

## What's there already (specs 008 to 013)

- `RingDisplay.EntryInfo(slice)` builds `{ kind, id, name, icon, ... }` for one slice. It is used
  by the ring (`RingDisplay.Update`), by the editor's slot names (`RingEditor.lua` `DrawSlot`,
  `slot.name:SetText(info.name)`) **and** by `Rings.lua` `SliceName` (chat output of `/cc ring
  list`, `remove`, add messages). The spec lists only three places that show the rank (picker
  rows, editor slot names, ring labels), so `info.name` must stay the plain name; add a separate
  field (e.g. `info.displayName`) for the name with rank and use it in the editor slot and ring
  label only. Chat output stays unchanged.
- `RingPicker.Spells` builds rows from `C_SpellBook.GetSpellBookItemInfo` (`item.name`); `Order`
  sorts by lowercased name, then ID. `RingEditor.lua` `DrawPickerRow` shows `row.name`.
- Redraw paths: `RingEditor.lua` `RefreshShown` (queued, one redraw per frame; rebuilds picker
  rows in picker mode, then `Refresh` → `DrawSlots` → `EntryInfo`), registered for bag/item/spell
  events at the bottom of the file, unknown events wrapped in `pcall(ns.RegisterEvent, ...)`.
  `Rings.lua` `UpdateOpenRings` (calls `RingDisplay.Update` on open rings, safe in combat),
  registered with a plain `ns.RegisterEvent` loop.
- `RingDisplay.lua` today: `SLICE_SIZE` 56, `RADIUS` 104 (fallback), `ICON_DISTANCE` =
  `HIGHLIGHT_DISTANCE` 150, a center font string (`display.center`, `HINT`, `CENTER_PAD`,
  `CENTER_LINES`, `CENTER_LINE_HEIGHT`, `CenterTextWidth`) set by `Update`, `Select` and
  `ResetHighlight`; title anchored `BOTTOM` to `display.background` `TOP` + `TITLE_GAP`.
  `Ring.FRAME_SIZE` is 320 (in `Ring.lua`; don't change it). `RingMath.TextBoxWidth` is used only
  by `CenterTextWidth` and its own tests in `tests/ring_math_spec.lua`; keeping it is fine (spec
  only asks to remove the `RingDisplay` center pieces).
- Tests referencing the center/icon layout: `tests/ring_display_spec.lua` (~28 mentions),
  `tests/ring_spec.lua`, `tests/rings_spec.lua`, `tests/stubs_spec.lua`, `tests/ring_math_spec.lua`.
- Stubs: `NewCSpell()` (no `GetSpellSubtext` / `RequestLoadSpellData` yet), `NewCSpellBook()`
  `GetSpellBookItemInfo` returns `subName = ""` always. `FontString:SetTextColor` records
  `textColor`; `SetMaxLines` records `maxLines`. `issecretvalue` is stubbed (returns false).

## Export findings (checked while planning; the coder re-checks)

- `Blizzard_APIDocumentationGenerated/SpellDocumentation.lua`: `GetSpellSubtext` (line ~578,
  returns `subtext`, "may be empty if spell's data isn't loaded yet"), `RequestLoadSpellData`
  (line ~1012, "listen for SPELL_DATA_LOAD_RESULT"), and **both** events have entries:
  `SPELL_DATA_LOAD_RESULT` (line ~1120) and `SPELL_TEXT_UPDATE` (line ~1144). This answers the
  spec's first open question for the export; register both, each under `pcall`, since in-game
  existence is still unverified.
- `SpellBookDocumentation.lua` line ~393: `SpellBookItemInfo.subName` (not nilable, may be empty).
- Spec behavior 6 ("every rank listed"): the spellbook's low-rank hiding is a UI-side filter in
  `Blizzard_PlayerSpells/SpellBook/Blizzard_SpellBookFrame.lua` (`IsHidingLowRank` →
  `C_SpellBook.IsSpellBookItemLowRank`, CVar `ShowAllSpellRanks`). `GetSpellBookItemInfo` itself
  returns every item, so the picker already lists every rank; it just must not start reading that
  CVar or `IsSpellBookItemLowRank`.
- `Blizzard_Gamepad/UI/Radials/GamepadRadial.lua`: `ICON_DISTANCE = 20` (line 6),
  `textAnchorData` (line ~1138), label anchored `CENTER` to the icon's `CENTER` with that offset
  (line ~141), colour set with `SetTextColor(fontColor:GetRGB())` (lines ~105, ~332).
  `GamepadRadial.xml` line 15: `IconLabel` inherits `GameFontNormal`, centred, word-wrapped. Read
  only; never copy.

## T1: Show spell ranks in picker rows, editor slot names and ring entry names
- Depends on: none
- Files: Couchcraft/RingData.lua (edit), Couchcraft/RingDisplay.lua (edit),
  Couchcraft/RingPicker.lua (edit), Couchcraft/RingEditor.lua (edit), Couchcraft/Rings.lua (edit),
  .luacheckrc (edit only if a new global is read), tests/wow_stubs.lua (edit),
  tests/stubs_spec.lua (edit), tests/ring_data_spec.lua (edit), tests/ring_picker_spec.lua (edit),
  tests/ring_editor_spec.lua (edit), tests/ring_display_spec.lua (edit), tests/rings_spec.lua (edit)
- Do:
  - `RingData.lua` (pure, no WoW API calls):
    - `RingData.SpellDisplayName(name, subtext)`: returns `name .. " (" .. subtext .. ")"` when
      `subtext` is a non-empty string containing a digit; otherwise `name`. If `name` or `subtext`
      is secret (`_G.issecretvalue` read at call time, as `RingPicker.lua` does), return `name`
      unchanged without touching either value (no concatenation, no `find`). Never raises on nil
      or non-strings.
    - `RingData.RankNumber(subtext)` (or a similarly named helper): the first run of digits as a
      number, or nil for no rank / secret / non-string. Used by the picker sort.
  - `RingDisplay.lua`, `SpellInfo`: read `C_Spell.GetSpellSubtext(id)` via `CallAPI`; set
    `info.displayName = RingData.SpellDisplayName(info.name, subtext)` (items, and spells whose
    name fell back to `"spell:<id>"`: `displayName = name`). Keep `info.name` plain (see "What's
    there already"; `Rings.lua` chat output must not change). When the subtext is empty or nil,
    call `C_Spell.RequestLoadSpellData(id)`, **at most once per spell ID per session** (a
    module-level set). Reason: `Update` runs on every cooldown event, and some spells never have
    a subtext; without the guard, a load result that fires for already-loaded data would re-run
    `Update` → request → event in a loop. Expose the helper (e.g. `RingDisplay.RequestSpellData(id)`)
    so the picker shares the same guard. Update the file header's `EntryInfo` field list.
  - `RingEditor.lua` `DrawSlot`: show `info.displayName or info.name`. Items unchanged.
  - `RingPicker.lua` `AddSpell`: row `name` = `RingData.SpellDisplayName(item.name, item.subName)`
    (what `DrawPickerRow` shows; `RingEditor.lua` row drawing needs no change); also keep the plain
    name and the rank number on the row for sorting (e.g. `baseName`, `rank`). Empty `subName` →
    request the load through the shared RingDisplay helper. A secret `subName` with a plain name
    keeps the row with the plain name (only a secret name skips the row, as now). `Order`: plain
    name (lowercased), then rank ascending with unranked first, then ID. Items keep their current
    order. Don't read `ShowAllSpellRanks` or `IsSpellBookItemLowRank` (Export findings). Update the
    file header (row fields, rank rule).
  - Events: register `SPELL_DATA_LOAD_RESULT` and `SPELL_TEXT_UPDATE`, each under
    `pcall(ns.RegisterEvent, ...)` (unverified in game), to `RefreshShown` in `RingEditor.lua` and
    to `UpdateOpenRings` in `Rings.lua` (outside the existing plain loop, so an unknown event can't
    break the file). Both handlers only redraw text/textures; neither does layout.
  - `tests/wow_stubs.lua`: `C_Spell.GetSpellSubtext(id)` returning `M.spells[id].subtext or ""`
    (doc: not nilable); `C_Spell.RequestLoadSpellData(id)` recording calls (e.g.
    `wow.spellLoadRequests`, cleared by `Reset`); `GetSpellBookItemInfo` returns
    `subName = item.subName or ""`. Check signatures against the export docs.
  - `.luacheckrc`: no new global is expected (`C_Spell` and `issecretvalue` are already read). If
    one is added, comment it and stub it.
- Acceptance:
  - AC1: `SpellDisplayName("Fireball", "Rank 3") == "Fireball (Rank 3)"`; `"Fireball"` for `""`,
    `"Racial"`, `"Passive"`, `nil`; a digit in another locale (`"Rang 3"`) counts; a secret name or
    subtext returns the name unchanged (unit test with an `issecretvalue` stub that marks a value).
  - AC2: picker spell rows show `Name (Rank N)`; three ranks of one spell plus an unranked
    same-name spell sort unranked, 1, 2, 3 regardless of spellbook or ID order; rows marked low
    rank in the spellbook stub are still listed.
  - AC3: editor slot names for spell slices show the rank from `C_Spell.GetSpellSubtext`; item slot
    names unchanged; `/cc ring list` output still shows the plain spell name.
  - AC4 (picker and ring data): empty subtext → plain name, `RequestLoadSpellData` called once for
    that ID (not again on the next redraw); set the stub's subtext, fire `SPELL_DATA_LOAD_RESULT`
    (and separately `SPELL_TEXT_UPDATE`) → the picker row / editor slot name / the open ring's
    `display.infos[i].displayName` now includes the rank. The ring label text check is in T2.
  - AC10 (part): existing ring, picker, editor and rings tests pass; lint clean; busted with the
    export: 0 pending.
  - For the test plan (AC11): picker shows `Name (Rank N)`, ranks together in order; editor slot
    names show the rank; check whether the client's locale's rank subtext contains a digit (spec
    open question 2) and whether names fill in after first load (event exists in game).
- Tests:
  - `tests/stubs_spec.lua`: `GetSpellSubtext`, `RequestLoadSpellData` recording and reset,
    `subName` from the spellbook stub.
  - `tests/ring_data_spec.lua`: AC1 cases; `RankNumber` cases (nil, `"Racial"`, `"Rank 12"`,
    secret).
  - `tests/ring_picker_spec.lua`: AC2 rows and sort; secret `subName` keeps a plain-name row; empty
    `subName` requests a load once.
  - `tests/ring_editor_spec.lua`: AC3 slot names; AC4 picker row and slot name redraw after each
    event.
  - `tests/ring_display_spec.lua` / `tests/rings_spec.lua`: `EntryInfo` `name` vs `displayName`;
    request-once guard; AC4 ring data redraw via `UpdateOpenRings`; `/cc ring list` unchanged.
- Sensitive: no
- Status: done
- Record:
  - Completed: 2026-11-28
  - Files: Couchcraft/RingData.lua (edit), Couchcraft/RingDisplay.lua (edit), Couchcraft/RingPicker.lua (edit), Couchcraft/RingEditor.lua (edit), Couchcraft/Rings.lua (edit), tests/wow_stubs.lua (edit), tests/stubs_spec.lua (edit), tests/ring_data_spec.lua (edit), tests/ring_picker_spec.lua (edit), tests/ring_editor_spec.lua (edit), tests/ring_display_spec.lua (edit), tests/rings_spec.lua (edit)
  - Review rounds: 2 (round 1: should-fix, RingDisplay SpellInfo and RingPicker AddSpell compared a possibly-secret subtext with "" (Lua error risk in combat Update); fixed with IsSecret guard + secret-subtext test; nits fixed: low-rank regression test, EntryInfo comment rewrap. Round 2: APPROVE)
  - Coder model: sonnet
  - Security: not required (Sensitive: no); code reviewer checked taint/combat: no secure frames touched, new event handlers only redraw text/textures
  - Tests: added SpellDisplayName/RankNumber, stub, picker sort/secret/low-rank/load-once, editor slot names + event redraws, EntryInfo name vs displayName + request-once + secret subtext, rings event redraw in combat + plain chat list; luacheck clean, busted 1421 passing, 0 pending
  - Open nits: low-rank test sets isLowRank but stub ignores it (guards against a future filter only); picker secret-subName test could also assert no load request
  - Unverified: SPELL_DATA_LOAD_RESULT / SPELL_TEXT_UPDATE fire on Forever (registered under pcall); which one fires after RequestLoadSpellData; locale rank subtext contains a digit; a failed load is not retried until reload (deliberate)
  - Carry to T2: EntryInfo sets info.displayName (with rank) and keeps info.name plain for chat; ring labels should use displayName; Rings.lua redraws via UpdateOpenRings on the two spell events

## T2: Lay the ring out like Blizzard's radial with a label beside each slice
- Depends on: T1
- Files: Couchcraft/RingDisplay.lua (edit), .luacheckrc (edit), tests/wow_stubs.lua (edit),
  tests/stubs_spec.lua (edit), tests/ring_display_spec.lua (edit), tests/ring_spec.lua (edit if it
  asserts the center), tests/rings_spec.lua (edit if it asserts the center)
- Do:
  - Constants (each with a comment naming where in `GamepadRadial.lua` / `.xml` it comes from):
    `SLICE_SIZE` 38; `ICON_DISTANCE` = `HIGHLIGHT_DISTANCE - 20` (130), used **with and without**
    the art (spec Part B 7: the fallback uses the same positions around the overlay's centre, so
    `RADIUS` 104 goes if nothing else uses it); `LABEL_WIDTH` 80, `LABEL_HEIGHT` 40,
    `LABEL_LINES` 2, `LABEL_FONT` `"GameFontNormal"`; `LABEL_OFFSETS` = the spec's 8-row table
    indexed by slot. Replace the outdated comment block that explains why our icons sit at the
    segment centre. Re-check the fallback empty-slot dim boxes and colour highlight against the
    new size (they follow `SLICE_SIZE`; `HIGHLIGHT_PAD` keeps framing the icon).
  - Icon at 38: the icon, cooldown swipe (fills the slice) and bag count follow the slice size;
    check the count font (`NumberFontNormal`) and its corner offset still read well on 38×38
    (adjust the offset if needed; note the choice).
  - Labels: one font string per slot created in `Attach` (`NewSlice`), `LABEL_FONT`, size
    `LABEL_WIDTH`×`LABEL_HEIGHT`, `SetJustifyH("CENTER")`, `SetJustifyV("MIDDLE")`,
    `SetWordWrap(true)`, `SetMaxLines(LABEL_LINES)`, anchored `CENTER` to the slice's `CENTER` at
    `LABEL_OFFSETS[i]` (set once: slots are fixed; offsets come from the slot index, never the
    entry count). Shown/hidden with its slice in `Layout` (out of combat) so empty slots show no
    label. Add `SetWordWrap`/`SetJustifyV` to the stub `FontString` if missing.
  - `Update` (runs in combat): for each filled slot, `label:SetText(info.displayName or info.name)`
    (a secret name goes straight to `SetText`, as T1's helper returns it) and
    `SetTextColor` = `DISABLED_FONT_COLOR` when greyed, else `NORMAL_FONT_COLOR` (read at call time
    with `GetRGB()`; if either global is missing or lacks `GetRGB`, use fixed gold `1, 0.82, 0` /
    grey `0.5, 0.5, 0.5`). No `SetPoint`, `Show`/`Hide` of frames, attributes or layout calls in
    `Update`. The highlight doesn't touch labels.
  - Center removed: delete `display.center` and every `SetText` on it (`Update`, `Select`,
    `ResetHighlight`, `CenterText`), `HINT`, `CENTER_PAD`, `CENTER_LINES`, `CENTER_LINE_HEIGHT` and
    `CenterTextWidth` (grep the repo first; tests that assert them are updated or removed). Update
    the header comments (top of file: no center name; the highlight comment that mentions "the
    center shows HINT").
  - Title: must clear slot 1's label in both layouts. Slot 1's label top sits at
    `ICON_DISTANCE + LABEL_OFFSETS[1].y + LABEL_HEIGHT / 2` = 210 px above the ring centre, while
    today's title sits just above the background's top (fallback: 160 + 6, which overlaps).
    Anchor the title's `BOTTOM` to the overlay/background `CENTER` at that height + `TITLE_GAP`
    (or an equivalent derived value), so it follows the constants. `Ring.FRAME_SIZE` stays 320; the
    labels and title may extend past the frame (spec edge case).
  - `.luacheckrc` + `tests/wow_stubs.lua`: add `NORMAL_FONT_COLOR` and `DISABLED_FONT_COLOR`
    (read-only globals) after checking them in the export (`Blizzard_SharedXMLBase` colour
    constants); stub them as colour objects with `GetRGB()` returning the export's values.
- Acceptance:
  - AC4 (ring label part): after T1's load event, the open ring's label text includes the rank.
  - AC5: with the art, each filled slice is anchored `CENTER` to `display.background` `CENTER` at
    `SlicePosition(i, 8, 130)` and sized 38×38; highlight and disabled art stay at 150.
  - AC6: each filled slot's label uses `GameFontNormal`, is 80×40, max 2 lines, anchored `CENTER`
    to its slice with the table offset for its slot; empty slots' labels hidden; identical
    anchors with 1 and with 8 entries.
  - AC7: label colour is `NORMAL_FONT_COLOR` for a usable slice, `DISABLED_FONT_COLOR` for a
    greyed one (unusable spell, not known, item count 0, on cooldown); flipping state and calling
    `Update` under `InCombatLockdown() == true` recolours with no `SetPoint`/`SetSize`/`Show`/
    `Hide` calls on slices or labels and no attribute writes. Missing colour globals → fallback RGB.
  - AC8: `display.center` is gone (no font string with center text on the overlay); moving the
    stick highlight over slices sets no center text and leaves labels unchanged.
  - AC9: with `HasAtlas` false, slices are anchored to the overlay's `CENTER` at the same 130 px
    offsets, 38×38, with the same labels; empty-slot dim boxes still show.
  - Title: anchored above slot 1's label (its bottom offset ≥ 210 px + gap from the centre) in
    both layouts.
  - AC10: existing ring, picker and editor tests pass (updated only where they asserted the center
    name, `HINT`, `CenterTextWidth` or the old icon positions/size); lint clean; busted with the
    export: 0 pending.
  - For the test plan (AC12, AC13): ring matches Blizzard's Start-button radial (icons, gold labels
    above/beside/below, empty center, title clear of slot 1's label, east/west labels past the art
    edge and on screen at small UI scale); labels turn grey/gold in and out of combat with greyed
    and cooldown slices; count and swipe readable at 38 px; no "Interface action failed", no
    `ADDON_ACTION_BLOCKED`, no Lua errors.
- Tests:
  - `tests/stubs_spec.lua`: colour globals (`GetRGB`), any new `FontString` setters.
  - `tests/ring_display_spec.lua`: AC5, AC6 (1 and 8 entries), AC7 (incl. combat, no layout
    calls, fallback RGB), AC8, AC9, title position, AC4 ring label; remove or rewrite the
    center-name and `CenterTextWidth` tests.
  - `tests/ring_spec.lua`, `tests/rings_spec.lua`: update any center-text assertions to labels.
- Sensitive: no
- Status: done
- Record:
  - Completed: 2026-11-28
  - Files: Couchcraft/RingDisplay.lua (edit), .luacheckrc (edit), tests/wow_stubs.lua (edit), tests/stubs_spec.lua (edit), tests/ring_display_spec.lua (edit)
  - Review rounds: 1 (APPROVE; reviewer verified LABEL_OFFSETS against Blizzard textAnchorData by direction mapping, ICON_DISTANCE 130, 38x38 icons, IconLabel font/size/justify, colour via GetRGB)
  - Coder model: sonnet
  - Security: not required (Sensitive: no); code reviewer checked combat/taint: Update only SetText/SetTextColor on unprotected font strings (test-enforced), labels anchored once in Attach, Layout keeps InCombatLockdown guard
  - Tests: added label offsets/anchors (1 and 8 entries, fallback layout), filled-only labels, AC4 rank label, gold/grey colour + fallback, combat recolour with no layout calls, secret name, no-center-name block, title in both layouts, geometry; rewrote center/HINT/RADIUS tests; luacheck clean, busted 1433 passing, 0 pending
  - Open nits: ColorRGB pcall around GetRGB is redundant (RingDisplay.lua:496); ClearAllPoints on a fresh label does nothing (RingDisplay.lua:313); AC7 grey label tested only for a count-0 item, not an unknown/on-cooldown spell (same IsGreyed path)
  - Unverified: real NORMAL_FONT_COLOR / DISABLED_FONT_COLOR values (not defined in the export); count text and swipe readability at 38 px; slot 3/7 labels (~190 px out) on screen and readable in the fallback layout and at small UI scale; title clears slot 1 label with real font heights; overall look vs Blizzard's Start-button menu
  - Deviation: comments name "Blizzard's Start-button menu" instead of the Blizzard file names, because tests/static_spec.lua forbids "radial" in RingDisplay.lua
  - In-game fix (2026-11-28): the user's first in-game test showed the title on the art's top rim and the east/west labels touching the outer rim. The title now anchors BOTTOM to the background art's TOP + TITLE_GAP (the fallback keeps CENTER + TitleHeight()). LABEL_OFFSETS x: diagonals ±30 → ±25; slots 3/7 ±60 → ±53 with SIDE_LABEL_WIDTH 60, so labels stay ≤ 215 px from centre and never overlap any icon (user requirement). Review rounds: 3 (round 1: side labels at ±45 would hide letters under the icon, and the spec deviation was undocumented → narrower side box, spec note; round 2: no 8×8 label/icon overlap test → added; round 3: APPROVE). Closest label-to-icon gaps: 4 px on the sides, 6 px on the diagonals. Tests: busted 1434 passing, 0 pending. Open nit: the overlap test could also assert each label's CENTER-to-slice anchor. Unverified: the wheelbg atlas size (not in the export), so rim clearance and the title position need the in-game check (test plan B4, B9)
