# Tasks for 010: Ring fixed 8 slots
Spec: docs/specs/010-ring-fixed-slots.md

Sensitive areas: T1 changes the slice math embedded in the secure pre-click snippet
(`Ring.PRE_CLICK_SNIPPET`), which decides what a tap uses, in combat too. It's `Sensitive: yes`.
T2 only changes the insecure display layout (plain unprotected textures, placed in `Layout`,
which already refuses in combat) and reads one more Blizzard atlas by name. It doesn't hook,
bind to or drive any Blizzard frame, so it's `Sensitive: no`.

Execution order: T1 → T2 (both edit `Couchcraft/RingDisplay.lua`, so they can't run in
parallel). No new Lua files, so the TOC file list doesn't change. The `Ring*.lua` file count
that `tests/static_spec.lua` asserts (6) stays the same.

Release: the 0.6.2 bump and CHANGELOG entry (AC9) are done by `/build-ticket`'s release step
after T2, as for specs 008 and 009. There's no task for them.

## Blizzard code on Forever (checked in the export)

Paths are under `/Applications/World of Warcraft/_forever_/BlizzardInterfaceCode/Interface/AddOns/`.
Read them to confirm. Never copy them into the repo.

| Spec item | What Forever has | File |
|---|---|---|
| Disabled segment art | `<Texture parentKey="SegmentDisabled" atlas="gamepad-radial-menu-disabled" useAtlasSize="true">`, OVERLAY layer, textureSubLevel -1 | `Blizzard_Gamepad/UI/Radials/GamepadRadial.xml:38` |
| How it's placed | `PositionDisabledHighlight(segment)`: `GetSegmentRotationAndOffset()`, then `SetPoint("CENTER", self.Background, xPos, yPos)` and `SetRotation(highlightRadians)`, the same offset/rotation as the selected highlight | `Blizzard_Gamepad/UI/Radials/GamepadRadial.lua:942-947` |

## Design decisions made here

1. **`RingMath.PickSlice(x, y, dead)`** (signature change; `n` is dropped). It always returns a
   slot 1..8 (`RingMath.MAX_SLICES`) or nil inside the dead zone or on bad input. `dead`
   stays optional (defaults to `DEAD_ZONE`). Deciding whether that slot is filled is the
   caller's job (the snippet and `UpdateHighlight`). All callers and tests change in T1, so no
   stale 4-argument call can pass `n` as `dead` by accident.
2. **`PICK_SLICE_SOURCE`** inputs become locals `x, y, dead`. The slot count is embedded as a
   number literal built from `RingMath.MAX_SLICES` (as `Y_SIGN` already is), not read from `n`.
   The source must still be restricted-safe (no `function` keyword, no braces, only `math.*`).
3. **The snippet's empty-slot guard.** After the shared fragment, `Ring.PRE_CLICK_SNIPPET` adds
   `if slice and slice > n then slice = nil end` (`n` is still the button's `slice-count`), so
   an empty slot takes exactly the dead-zone path: `type` cleared, ring closed. This is
   defence in depth: `slice-k-type` is already nil for k > count.
4. **The display's slot positions** come from `RingMath.SlicePosition(i, RingMath.MAX_SLICES, …)`
   for every entry count. The art angle is `(i - 1) * 2 * pi / MAX_SLICES`. Both are written
   once in a small local helper used for slices, highlights and empty-slot textures.
5. **Empty-slot textures**: one per slot, made in `Attach` on the overlay, e.g.
   `display.empties[i]`, as plain textures (no frames). With art, each one is
   `SetAtlas(ART.disabled, true)` and is placed and rotated by `Layout` like the highlight. In
   the fallback, each one is a `SLICE_SIZE` square with a faint dark `SetColorTexture` at the
   slot's `RADIUS` position. `Layout` shows `empties[i]` for i > N and hides it for i ≤ N. Use
   a draw layer that sits over the wheel background, as Blizzard's does (OVERLAY in the export).
   The tests should check the shown/hidden state and placement, not a layer name.

## T1: Split the stick into 8 fixed slots in the shared pick math and the snippet
- Depends on: none
- Files: Couchcraft/RingMath.lua (edit), Couchcraft/Ring.lua (edit), Couchcraft/RingDisplay.lua
  (edit: `UpdateHighlight` and the header comment only), tests/ring_math_spec.lua (edit),
  tests/ring_spec.lua (edit), tests/ring_display_spec.lua (edit: live highlight block)
- Do:
  - **RingMath.lua**: rewrite `PICK_SLICE_SOURCE` per design decision 2 (circle split into
    `MAX_SLICES` slots of 45°, slot 1 centered on the top, same rounding/`% count + 1` form as
    today). Rebuild the loaded `chunk` for inputs `x, y, dead`. Change `PickSlice` to
    `(x, y, dead)` per decision 1, keeping the input checks for x, y and dead. Update the file
    header and the doc comments. `SlicePosition` is unchanged.
  - **Ring.lua**: in `PRE_CLICK_SNIPPET`, keep embedding `RingMath.SnippetFragment()` verbatim
    inside `if n >= 1 then … end`, and add the guard from decision 3 right after it. The
    `local n` from `slice-count` stays. No other snippet, attribute, frame ref or handler
    changes. Update the header comment line about the slice math if it mentions the slice count.
  - **RingDisplay.lua `UpdateHighlight`**: `index = RingMath.PickSlice(x, y, RingMath.DEAD_ZONE)`,
    then `nil` when `index > display.count`, so an empty slot shows no highlight and the center
    shows `HINT` via the existing `Select` (spec rules 6 and 7). Keep the `display.count >= 1`
    check. Update the header bullet about the highlight.
  - Note: the highlight's *placement* still uses `n = count` until T2. That's fine for an
    8-entry ring and doesn't affect what a tap uses; T2 fixes the look.
- Acceptance:
  - AC1 (unit): `PickSlice` with stick up → 1, up-right → 2, right → 3, down → 5, left → 7, and
    each slot center 1..8 → its slot; inside the 0.5 dead zone → nil. There's no count argument,
    so the result can't depend on the entry count.
  - AC3 (unit): 3 entries, ring open, stick at the center of each slot 4..8 → no highlight shown
    and the center text equals `RingDisplay.HINT`; stick on slot 2 → slot 2's highlight shown
    and its name in the center.
  - AC4 (unit): 3 entries, stick on slot 5, tap → no `wow.secureActions` entry, `type` nil and
    the ring closed; stick on slot 2 → slice 2's item/spell used.
  - Snippet still restricted-safe and still embeds the fragment verbatim (existing AC7 tests).
- Tests:
  - tests/ring_math_spec.lua: rewrite the `PickSlice` block for the new signature: each of the
    8 slot centers, both sides of every 45° boundary, exact-boundary rounding (e.g. `(1, 1)` →
    2, `(1, -1)` → 4, `(-1, -1)` → 6, `(-1, 1)` → 8), the dead zone, a custom dead zone, and bad
    input (non-number x/y/dead). Update the `SlicePosition` round-trip at line ~128 (call with
    `MAX_SLICES` positions). Add a check that the source no longer references `n`
    (e.g. loads and runs with only `x, y, dead` defined).
  - tests/ring_spec.lua: change the "angle wiring" sweep (line ~349) so `expected` is
    `PickSlice(x, y, DEAD_ZONE)` filtered to nil when > n, for N = 1..8. Add an AC4 case
    (3 entries: slot 5 uses nothing and closes; slot 2 uses slice 2), plus one in combat
    (`wow.inCombat = true`) with no `wow.blocked`.
  - tests/ring_display_spec.lua: AC3 cases in the "live highlight" block.
  - luacheck clean; busted with the export reports 0 pending.
- Sensitive: yes (secure frames / combat: changes the math inside the secure pre-click snippet
  that decides what a tap on the ring button uses)
- Status: done
- Record:
  - Completed: 2026-11-27
  - Files: Couchcraft/RingMath.lua (edit), Couchcraft/Ring.lua (edit), Couchcraft/RingDisplay.lua (edit), tests/ring_math_spec.lua (edit), tests/ring_spec.lua (edit), tests/ring_display_spec.lua (edit)
  - Review rounds: 1 (approved first round, no blockers)
  - Coder model: opus (sensitive)
  - Security: PASS (no findings)
  - Tests: PickSlice 8-slot centers/boundaries/diagonals/sweep/dead zone, strict-env source check; AC3/AC4 empty-slot tests in and out of combat, stale slice-5 attrs ignored; luacheck clean, busted 928 passing, 0 pending
  - Open nits: tests/ring_math_spec.lua:57 test named "ignores any extra argument" passes none (rename or add a 4-arg case); Couchcraft/RingMath.lua:33 relies on Lua skipping the newline after `[[` — consider `.. "\n" .. [[` as in Ring.lua:120-121
  - Unverified: none (no new WoW APIs)
  - Carry to T2: PickSlice(x, y, dead) returns 1..8 or nil; UpdateHighlight nils index > display.count. Highlight placement still uses n = count until T2 lays out on 8 fixed slots.

## T2: Lay the ring out on 8 fixed slots with dimmed empty slots
- Depends on: T1
- Files: Couchcraft/RingDisplay.lua (edit), tests/ring_display_spec.lua (edit),
  tests/stubs_spec.lua (edit: export fidelity check), tests/wow_stubs.lua (edit only if a
  texture method used is missing, e.g. `SetRotation`/`GetRotation` on textures without an
  atlas, or a `SetColorTexture` record)
- Do:
  - Add `disabled = "gamepad-radial-menu-disabled"` to the `ART` table (spec rule 12; still the
    one place atlas names appear). `UsesArt()` requires all three via `ControllerUI.HasAtlas`.
  - Add the empty-slot textures from design decision 5 in `Attach` (art or fallback look,
    decided once by `usesArt`, like the highlight).
  - `Layout`: place slice i (i ≤ N) and its art highlight with the fixed 8-slot position and
    rotation (decision 4; spec rules 3 and 11). For i > N: hide the slice frame (no icon,
    count, cooldown or grey: rule 10) and show `empties[i]` at the slot. With art, center it
    `HIGHLIGHT_DISTANCE` from `display.background`'s center along the slot direction, with
    rotation `pi - angle` (rule 9). Without art, center it at `SlicePosition(i, 8, RADIUS)` on
    the overlay, size `SLICE_SIZE` (rule 14). For i ≤ N, hide `empties[i]`. Placement of empties
    can be done once in `Attach` since slots are fixed. If so, `Layout` only toggles visibility.
    Either is fine; keep it in out-of-combat code.
  - `Update` is unchanged in behaviour (loops `1..count` only).
  - Comments: the header, the `HIGHLIGHT_DISTANCE` note, and the CENTER_* block. It says it
    "was checked … for 1-8 slices"; now the slices are always at the 8-slot positions, so say
    that (rule 15: no constant changes).
- Acceptance:
  - AC2 (unit): 3 entries → slices 1–3 at `SlicePosition(i, 8, RADIUS)` (no art; with art at
    `ICON_DISTANCE` on the background, see post-build fix): slot 1 up, slot 2
    up-right, slot 3 right; slices 4–8 hidden.
  - AC5 (unit): all three atlases known, 3 entries → `empties[4..8]` shown, each with atlas
    `gamepad-radial-menu-disabled`, `useAtlasSize` true, one `CENTER` point on
    `display.background` at `SlicePosition(i, 8, HIGHLIGHT_DISTANCE)`, rotation
    `pi - (i - 1) * pi / 4`; `empties[1..3]` hidden. 8 entries → none shown.
  - AC6 (unit): slot 2's highlight of a 3-entry ring has the same point and rotation as slot 2's
    highlight of an 8-entry ring (and equals the 8-slot formula), for every N and every i ≤ N.
  - AC7 (unit): with each one of the three atlases missing in turn (and `C_Texture` missing),
    `usesArt` is false and no texture in the display tree has the disabled atlas; with 3
    entries, `empties[4..8]` are shown with a colour texture, size `SLICE_SIZE`, at
    `SlicePosition(i, 8, RADIUS)` on the overlay.
  - AC8 (unit): set 3 entries, record slices 1–3's points, set 5 entries out of combat →
    slices 1–3 points unchanged, slices 4–5 shown, `empties[4..5]` hidden, `empties[6..8]`
    shown. In combat the change is deferred (Layout refuses) and applies on
    `PLAYER_REGEN_ENABLED`, as today.
  - Full ring and empty ring edge cases: 8 entries → no empties shown; 0 entries → no slices
    shown (the ring doesn't open, as spec 008).
- Tests:
  - tests/ring_display_spec.lua: update the "uses Blizzard's atlases when both exist" and
    "keeps the atlas art … placed and rotated like Blizzard's" tests to the three atlases and
    the 8-slot angles. Update "Layout (AC2)" so positions use n = 8 for every N. Add AC5–AC8
    blocks. Keep the "no display child is protected / takes the mouse" test passing with the
    new textures.
  - tests/stubs_spec.lua: export fidelity check (pending without the export) that
    `Blizzard_Gamepad/UI/Radials/GamepadRadial.xml` contains
    `atlas="gamepad-radial-menu-disabled"`.
  - luacheck clean; busted with the export reports 0 pending.
- Sensitive: no (insecure display only: plain unprotected textures placed out of combat; reads
  a Blizzard atlas by name, doesn't hook or drive Blizzard frames)
- Status: done
- Record:
  - Completed: 2026-11-27
  - Files: Couchcraft/RingDisplay.lua (edit), tests/ring_display_spec.lua (edit), tests/stubs_spec.lua (edit)
  - Review rounds: 1 (approved first round, no blockers; AC8 combat deferral judged covered by existing rings_spec/ring_commands_spec PLAYER_REGEN_ENABLED tests plus the new refuse-in-combat test)
  - Coder model: sonnet
  - Security: not required (Sensitive: no)
  - Tests: AC2/AC5-AC8 layout, empty-slot atlas/fallback, highlight parity with 8-entry ring, atlas-missing fallback, 3→5 growth; export-fidelity check for gamepad-radial-menu-disabled; luacheck clean, busted 939 passing, 0 pending
  - Open nits: tests/ring_display_spec.lua:738 test name says "applies once out of combat" but re-calls SetSlices by hand (rename, or assert display in rings_spec.lua:468); RingDisplay.lua:213-215 and :371-374 duplicate the wheel placement (a PlaceOnWheel helper; highlights could be placed once like empties); RingDisplay.lua:210 redundant ClearAllPoints after CreateTexture
  - Unverified: that the gamepad-radial-menu-disabled atlas exists on Forever and the dimmed art lines up with segments 4-8 (in game)

## Gaps
None. Mapping:
- AC1 → T1 (unit)
- AC2 → T2 (unit)
- AC3 → T1 (unit)
- AC4 → T1 (unit)
- AC5 → T2 (unit)
- AC6 → T2 (unit)
- AC7 → T2 (unit)
- AC8 → T2 (unit)
- AC9 → `/build-ticket` release step (patch bump 0.6.1 → 0.6.2, no task, as in specs 008 and
  009). The existing release/version tests check the TOC matches CHANGELOG.
- AC10, AC11 → manual only (addon-tester's in-game plan)

## Questions for the user
None block the work. Decisions above that a user might want to overrule:
- **`PickSlice` loses its count argument** (decision 1). It returns the raw slot 1..8, and each
  caller drops slots past the entry count. The alternative, keeping `n` and ignoring it, would
  leave a misleading signature.
- **The snippet gets an explicit `slice > n` guard** (decision 3) even though cleared
  attributes already make an empty slot do nothing. It's one line in the secure snippet; the
  security reviewer should confirm it's restricted-safe.
- **The dim fallback box's colour/alpha** isn't specified ("a faint dark square"). The coder
  picks something like `SetColorTexture(0, 0, 0, 0.35)`; adjust after the in-game test if
  needed.

## Unverified on Forever (for addon-tester's in-game plan)
- `gamepad-radial-menu-disabled` exists as an atlas in game (only confirmed by the export).
  If it's missing, the whole ring falls back to plain squares, and that is the expected
  result rather than a bug. Note which look appeared.
- The disabled art lines up with segments 4–8 of the wheel at `HIGHLIGHT_DISTANCE` with the
  highlight's rotation (AC10).

## Post-build fix: icons centered in each slice

- Record:
  - Completed: 2026-11-27
  - Cause: in-game test showed icons bunched near the ring's center. Slices sat at `RADIUS` (104)
    on the overlay, while Blizzard's segments sit 150 from the wheel background and pull their
    icon 20 px inward (`GamepadRadial.xml:198-237`, `GamepadRadial.lua:4-6,1127-1136`).
  - Files: Couchcraft/RingDisplay.lua (edit), tests/ring_display_spec.lua (edit),
    docs/specs/010-ring-fixed-slots.md (edit, AC2), docs/test-plans/010-ring-fixed-slots.md (edit, step C1b)
  - Change: (round 1) new `RingDisplay.ICON_DISTANCE = 130`; with art, slices are anchored CENTER on
    `display.background` at `SlotOffset(i, ICON_DISTANCE)`. No-art look unchanged.
  - Round 2 (second in-game report: still a little close to center): `ICON_DISTANCE` set to
    `HIGHLIGHT_DISTANCE` (150), the segment center. Blizzard's 20 px pull makes room for a text
    label beside the icon; our slices have none. Gap ≈ 59 px, outer edge 178 (inside Blizzard's
    60 px segment at 150). Also applied nits: merged the `if display.usesArt` blocks in Layout,
    re-flowed the center-name comment.
  - Review rounds: 2 (both APPROVE; should-fix each round was docs only, done here)
  - Coder model: sonnet
  - Security: not required (display-only, unprotected textures)
  - Tests: art slice anchoring for N = 1..8, derivation/gap guard; luacheck clean, busted 941 passing, 0 pending
  - Open nits: constant test could assert the outer-edge bound
  - Unverified: in-game look at 150; Blizzard's diagonal segments sit at ~158 (112,112), so
    diagonal icons may read a few px further in than the straight ones
