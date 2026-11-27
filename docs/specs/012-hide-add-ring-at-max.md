# 012: Hide "Add ring" at the ring limit

Status: Approved
Client: 16001
Version bump: patch (0.7.0 → 0.7.1)

## Goal
When the player already has the maximum number of rings (`RingData.MAX_RINGS`, 8), the ring
editor stops showing an "Add ring" tab that can't do anything.

## User stories
- As a controller player with 8 rings, I scroll down the tab list and it ends at my 8th ring,
  instead of landing on a greyed-out "Add ring" that does nothing.
- As a player who deletes a ring while at 8, I see "Add ring" come back so I can make a new one.

## Behavior
Today (spec 011) the left column shows one tab per ring, then an "Add ring" tab. At 8 rings the
Add ring tab is still drawn and focusable; its footer prompt "A Add ring" is shown disabled.

New behavior, in the ring editor only:
1. **Fewer than `MAX_RINGS` rings** (including zero): unchanged — "Add ring" is the last tab.
2. **`MAX_RINGS` rings**: no "Add ring" tab is drawn. Nothing replaces it (no note, no
   placeholder). The tab list is the rings only.
3. Focus in the tab column can't move past the last ring: D-pad Down on ring 8 stays on ring 8.
   A on a tab always means Select; the footer never shows "Add ring" at the limit.
4. The editor updates live when the count crosses the limit:
   - Adding the 8th ring (from the editor or `/cc ring new`) hides the tab. If focus was on
     "Add ring", it ends on the new ring's tab (the create already selects it, spec 011 AC5).
   - Deleting a ring when at 8 (editor or slash command) shows "Add ring" again as the last tab.
   - A rebuild/clamp after any outside change never leaves focus on a tab that isn't shown.
5. Mouse: the hidden tab can't be clicked (it isn't shown).

`/cc ring new` at the limit is unchanged: still refused with "You already have 8 rings."
(spec 011 AC5). The `createRing` action stays guarded in `Rings` as a safety net.

## Data & SavedVariables
None. No saved data changes; no migration.

## Events / APIs involved
No new WoW APIs. Changes are in the pure focus model (`RingEditorState.lua`: tab range,
`Clamp`, `TabsKey`, footer prompts) and in `RingEditor.lua`'s `DrawTabs` / `Sync`. The "last tab"
index becomes `ringCount + 1` when `ringCount < maxRings`, else `ringCount`.

## Combat & taint considerations
Unchanged from spec 011: the editor closes / refuses input in combat. Only non-secure addon
frames are shown or hidden; no protected calls, no Blizzard frames touched.

## Addon communication
None.

## Edge cases
- 0 rings: only "Add ring" is shown (unchanged).
- 7 → 8 rings while focus is on "Add ring": focus lands on ring 8, never on a hidden tab.
- 8 → 7 rings via slash command while the editor is open: "Add ring" reappears; focus stays valid.
- Saved data with more than 8 records: the editor shows the first 8 (spec 011), counts as at
  the limit, so no "Add ring".
- Login/reload with 8 rings: editor opens without the tab.

## Out of scope
- Changing `MAX_RINGS` or allowing more rings.
- Any "8/8 rings" counter or explanatory text.
- Changes to `/cc ring new` messages or other slash commands.
- The settings page tooltip text.

## Acceptance criteria
- [ ] AC1: With `MAX_RINGS` rings, the editor draws exactly `MAX_RINGS` tabs and no "Add ring"
      tab (unit test on `RingEditor` with stubs; in-game check).
- [ ] AC2: With fewer than `MAX_RINGS` rings (0, 1, 7), "Add ring" is drawn as the last tab, as
      before (unit test).
- [ ] AC3: In `RingEditorState`, at the limit, Down from the last ring keeps `state.tab` on the
      last ring, and A on any tab returns `selectTab`, never `createRing` (unit test).
- [ ] AC4: At the limit, the footer's A prompt on the tab column is "Select" (enabled); "Add
      ring" never appears in the prompts (unit test on the prompt builder).
- [ ] AC5: `RingEditorState.Clamp` with `ringCount == maxRings` and `tab == maxRings + 1` moves
      the tab to `maxRings` (unit test).
- [ ] AC6: Creating the 8th ring from the editor hides "Add ring" and leaves focus and selection
      on the new ring's tab (unit test + in-game check).
- [ ] AC7: Deleting a ring at 8 (editor Delete, and `/cc ring <id> delete` with the editor open) shows
      "Add ring" again as the last tab (unit test + in-game check).
- [ ] AC8: `/cc ring new` at 8 rings still prints "You already have 8 rings." and creates nothing
      (existing test still passes).
- [ ] AC9: TOC version is 0.7.1; lint and busted pass with the Blizzard export and 0 pending.

## Open questions
None.
