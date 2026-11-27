# 010: Ring fixed 8 slots

Status: Built
Client: 16001
Version bump: patch (0.6.1 → 0.6.2)

## Goal

The controller item ring always has 8 fixed slots that line up with the 8 segments of
Blizzard's ring art, so each entry sits in its own segment and keeps the same stick direction
however many entries the ring has.

## User stories

- As a controller player with 3 things in my ring, each icon sits inside one segment of the
  ring art and the highlight covers the segment I'm pointing at, instead of slices spread at
  120° that don't match the 8-segment art.
- As a player building muscle memory, slot 1 is always straight up and slot 3 is always to the
  right, whether my ring holds 2 entries or 8. Adding an entry doesn't move the others.
- As a player, the slots my ring doesn't use look dimmed (like Blizzard's own disabled
  segments), and pointing at one does nothing.

## Behavior

### Slots (changes spec 008)

1. A ring always has 8 slots, 45° apart. Slot 1 is straight up; slots go clockwise
   (slot 3 right, slot 5 down, slot 7 left). These are the 8 segment centers of Blizzard's
   `gamepad-radial-menu-wheelbg` art.
2. A ring with N entries (1–8) fills slots 1..N in its saved order. Slots N+1..8 are **empty**.
   Entry order, saving and `/cc ring add/remove/clear` are unchanged; removing an entry shifts
   later entries down one slot, as today.
3. Slot positions no longer depend on N: slot i of any ring is at the position slot i of an
   8-entry ring has today (`RingMath.SlicePosition(i, 8, radius)`).

### Selecting (changes spec 008)

4. The stick-to-slot math always splits the circle into 8 (45° each, slot 1 centered on the top),
   in both the secure snippet and the insecure highlight. They keep sharing the one
   `RingMath.PICK_SLICE_SOURCE`, so they can't drift.
5. Dead zone unchanged: `RingMath.DEAD_ZONE` = 0.5.
6. Pointing at a filled slot: highlight and center name as today.
7. Pointing at an empty slot: **no** highlight and the center shows the idle text
   (`RingDisplay.HINT`), exactly as inside the dead zone.
8. Letting go while pointing at an empty slot closes the ring and uses nothing, exactly as
   letting go inside the dead zone does today (the snippet clears `type`, so the click does
   nothing).

### Look with Blizzard's art (`usesArt` true)

9. Each empty slot is covered by Blizzard's `gamepad-radial-menu-disabled` atlas (at its atlas
   size), placed and rotated the way Blizzard places it for a disabled segment
   (`Blizzard_Gamepad/UI/Radials/GamepadRadial.xml:38`, `GamepadRadial.lua:942`): centered
   `RingDisplay.HIGHLIGHT_DISTANCE` from the background's center along the slot's direction,
   with the same rotation the selected-slot highlight uses for that slot. Read in the export,
   not copied.
10. Empty slots show no icon, count, cooldown or grey. Filled slots look as today.
11. The selected-slot highlight (`gamepad-radial-menu-selected`) now always uses the 8 fixed
    slot angles (position and rotation from the slot index with n = 8). The highlight
    formula itself is unchanged; only n is fixed.
12. `usesArt` is true only when all three atlases exist (`ControllerUI.HasAtlas`):
    background, highlight and disabled. If any is missing, the whole ring uses the fallback
    look, so it never mixes art with plain squares. The atlas names stay in the one `ART` table.

### Fallback look (`usesArt` false)

13. Filled slots look as today (icon squares, colour highlight).
14. Each empty slot shows a **dim empty box**: a faint dark square the size of a slot
    (`RingDisplay.SLICE_SIZE`) at the slot's fixed position, so all 8 directions stay visible.
    No icon, no highlight.

### Center name

15. With slots always at the 8-slot positions, the center-name box
    (`RingDisplay`'s CENTER_* constants, spec 009 fix) is already sized for this case; no change.

## Data & SavedVariables

None. Ring records are unchanged; nothing to migrate.

## Events / APIs involved

- Texture `SetAtlas`, `SetRotation`, `SetColorTexture` (already used).
- `C_Texture.GetAtlasInfo` via `ControllerUI.HasAtlas` for the new `gamepad-radial-menu-disabled`
  atlas. Its existence on Forever is confirmed only by the Blizzard export (`GamepadRadial.xml:38`),
  not yet in game; the fallback in rule 12 covers it missing.
- No new globals; `.luacheckrc` needs no change.

## Combat & taint considerations

- Slot layout and the empty-slot overlays are set in `RingDisplay.Layout`, which already runs out
  of combat only (deferred to `PLAYER_REGEN_ENABLED` as today). The overlays are plain unprotected
  textures on the ring's display frame.
- The secure snippet change is limited to the shared pick math using 8 instead of the slice count;
  the snippet still reads only `slice-<k>-type/value` attributes, which are already cleared for
  k > count (`Ring.lua`). No new attributes, frame refs or Blizzard state are touched.
- The highlight update stays read-only and safe in combat.

## Addon communication

None.

## Edge cases

- **Empty ring (N = 0):** the ring still doesn't open (spec 008). No change.
- **Full ring (N = 8):** no empty slots, no overlays; looks as today.
- **Ring changes while open / in combat:** unchanged from spec 008 — the layout (and thus which
  slots show the disabled art) updates when `Layout` next runs out of combat. Selection reads the
  secure button's `slice-count`, so a stale display never makes an empty slot usable or a filled
  one unusable.
- **Stick exactly on a boundary between slots:** same rounding as today, with 45° slots.
- **Disabled atlas missing but the others present:** fallback look for the whole ring (rule 12).
- **Reload / login:** layout built on load as today.

## Out of scope

- Rings bigger or smaller than 8 slots, or player-chosen slot positions (e.g. "put this in slot 5").
- Changing the dead zone, the highlight art, the sound, or the center-name sizing.
- Growing/shrinking wedge art per entry count (rejected: needs custom art and moves directions).
- Keeping the ring open after letting go on an empty slot.

## Acceptance criteria

- [ ] AC1: `RingMath.PickSlice` (and the shared snippet source) splits the circle into 8 slots
  regardless of the ring's entry count: up → 1, right → 3, down → 5, left → 7, up-right → 2;
  inside the 0.5 dead zone → nil. (unit test)
- [ ] AC2: With 3 entries, the display places slots 1–3 at the 8-slot positions
  (`SlicePosition(i, 8, RADIUS)` on the overlay without Blizzard's art; with the art, centered on
  the wheel background at `ICON_DISTANCE` = `HIGHLIGHT_DISTANCE` (150), the segment center — post-build fix):
  slot 1 up, slot 2 up-right, slot 3 right. (unit test)
- [ ] AC3: With 3 entries and the stick pointing at slot 4–8, `UpdateHighlight` shows no
  highlight and the center shows `RingDisplay.HINT`; pointing at slot 2 highlights slot 2 and shows
  its name. (unit test)
- [ ] AC4: With 3 entries, the pre-click snippet run with the stick on slot 5 leaves `type` nil
  and closes the ring; with the stick on slot 2 it sets `type`/item or spell from slice 2. (unit test)
- [ ] AC5: With art available and 3 entries, slots 4–8 each show the `gamepad-radial-menu-disabled`
  texture centered `HIGHLIGHT_DISTANCE` from the background center along the slot's direction with
  the slot's highlight rotation; slots 1–3 show none. With 8 entries, no disabled textures show.
  (unit test)
- [ ] AC6: The selected-slot highlight for slot i uses the 8-slot position and rotation for every
  entry count (e.g. slot 2 of a 3-entry ring matches slot 2 of an 8-entry ring). (unit test)
- [ ] AC7: If any of the three atlases is missing, `usesArt` is false; with 3 entries, slots 4–8
  show a dim box of `SLICE_SIZE` at their fixed positions and no disabled atlas is set. (unit test)
- [ ] AC8: Changing the ring from 3 to 5 entries out of combat moves no existing slot and removes
  the empty-slot look from slots 4–5. (unit test)
- [ ] AC9: TOC `## Version:` is `0.6.2`. (unit test or lint check)
- [ ] AC10: In game, with a 3-entry ring: icons sit inside segments 1–3 of the ring art, segments
  4–8 look dimmed like Blizzard's disabled segments, pointing at a dimmed segment shows no
  highlight or name, and letting go there closes the ring without using anything. (manual)
- [ ] AC11: In game, in combat: the same 3-entry ring selects and uses slots 1–3 normally and
  pointing at slot 5 still does nothing; no "Interface action failed" / ADDON_ACTION_BLOCKED and
  no Lua errors. (manual)

## Open questions

None.
