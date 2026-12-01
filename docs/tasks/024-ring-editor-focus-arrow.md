# Tasks for 024: Blizzard's focus arrow and mouse-over looks in the ring editor
Spec: docs/specs/024-ring-editor-focus-arrow.md

| Task | Title | Depends on | Sensitive | Status |
|---|---|---|---|---|
| T1 | Hide the Style row and list's controller art with Gamepad UI off, and share the gray band | none | yes | needs-user |
| T2 | Add the focus arrow and gray band to the ring rows and Add slice rows | T1 | yes | todo |
| T3 | Add the slot and red button looks, remove the old focus art, and update the README | T2 | yes | todo |

**T1 is `needs-user` (2026-12-01).** After review round 1, the code reviewer approved it. The security
reviewer passed the addon code, but has one open `risk` (R-1): showing and hiding a `HIGHLIGHT`-layer
texture with `SetShown`, which T1 does on the Style list's rows, hasn't been tested in game. It only
affects looks (AC5, AC17). It needs an in-game test, or the user has to accept the risk. If it passes or
is accepted, with no change under `Sofabound/`, T1 doesn't need another security review. There's no
`wip/` branch: no other task can continue, so T1's reviewed changes are uncommitted on this branch.

All three change frames in a controller window that has to close cleanly for combat, so all are
`Sensitive: yes`, like spec 023 F3. After T1 and after T2, the editor loads and works, with the old
art on the controls that haven't changed yet.

The release step updates the TOC version and `CHANGELOG.md` after all the tasks. No task does.

## Shared decisions
These are design choices within the spec, which always comes first. Names for new functions and
fields are suggestions, unless a task says otherwise.

### One copy of the arrow and the band
- The arrow code **stays in `ChoiceBox.lua`** (`NewPointer` and `ShowPointer`), with no change to its
  art, size, scale, movement or fallbacks. A pointer is only shown, hidden or stopped with `ShowPointer`.
  The static checks (`POINTER_ART_LINES`, `CHOICE_LINES`) list its exact lines, so don't loosen them.
- T1 adds one shared band maker to `ChoiceBox.lua`, for example
  `ChoiceBox.NewBand(parent, layer, sublevel)`. The list rows, ring rows, Add slice rows and flat red
  buttons use it. Normal blend, filling its parent and hidden at first. Art: `BAND_ATLAS` at 0.15.
  Without it, plain white at 0.15 (not 0.15 twice).
- `ChoiceBox.lua` stays general: no ring names, and nothing from `ControllerUI` except `HasAtlas`.

### Which controls have an arrow
- **Window arrow:** one pointer, a child of the editor window, that moves between ring rows (T2), slots
  and red buttons (T3). One function works out its control from the state and places it (next section).
- **Add slice arrow:** one pointer, a child of the **picker panel**, not of the list's clip frame, so it
  isn't cut off.
- **Style row and list:** these keep their own pointers and positions.
- New pointers use `NewPointer(parent, "LEFT")`, with one point: the pointer's `LEFT` on the target's
  `LEFT`, at x = -27 (both kinds of row), -29 (the slot's **icon**, not its box) or -22 (red buttons), and
  y = 0. These are the positions of the art's left edge at rest. The pointer's frame is only 10 wide, so
  don't allow for its size, or for the art's 34×56.
- When moving an arrow, clear its points first. Don't call `ShowPointer(false)` in between, since that
  restarts its movement. With the same focus, a redraw never calls `Play` or `Stop`.

### When focus looks show
- Check `ControllerUI.IsGamepadStyle()` on **every draw**. Don't save the result or add an event for it.
- The window arrow shows only if the window is visible, it's controller mode, the rename box is closed, the
  existing rules give a window control focus, and that control is visible. Those rules are browse mode
  with area `tabs`, `slots` or `buttons`, or move mode (the target slot). Check `renaming` too: renaming
  isn't a state mode.
- Run that function at the end of `Draw`, when all the controls have been shown or hidden, and from the
  window's `OnShow`. Focus bands, glows and button locks follow the same rules.
- The window's `OnHide` clears everything at the end, after its existing cleanup. That covers every
  arrow, band, glow, hover and button lock, and the movement. It mustn't rely on any child's `OnHide` or
  `OnLeave`. Calling `ToBrowse` alone isn't enough: it changes the mode, not the looks.
- **Alt-Z** hides the parent, so `OnHide` can run even though the window's own shown flag stays on. It's
  shown again without a redraw. `OnShow` then brings back the focus look, but only on a visible
  control. Don't add a full `Refresh` there: that would change more than looks.
- Hiding looks never changes which control has focus. With Gamepad UI off, A still acts on it.

### Frame levels
- Only change the arrows' levels. Never change the level of the border, an existing control, a cover, the
  confirm panel or the Style list.
- **On ring rows:** one above `frame.NineSlice`'s current level (500 in the XML, `NineSlicePanelTemplate`). Check for a
  usable `NineSlice` itself, not `frame.templated`: an unusable template still leaves its art, with
  `templated` set to false. With no usable `NineSlice`, use the level for slots and buttons.
- **On slots and red buttons:** window level + 4. That's above the controls (+1) and the Clear ring
  cover (+2), and below the confirm panel's art (+5), the panel (+6) and the Style list (+21).
  Check these against the code.
- **On Add slice rows:** above the rows, which are under the clip frame. The arrow is hidden with its picker.
- Set the level whenever the window arrow is placed, so it never keeps 501 on a slot or button.

### Mouse-over looks on our own controls
- Use **one** texture for both focus and hover: a band on rows and a glow on slots. It shows for
  `focused in controller mode or hovered`, so two can't stack. Remove the old `HIGHLIGHT` hover
  textures from ring rows and Add slice rows.
- T2 makes one small helper in `RingEditor.lua`, shared through `Internal`. `OnEnter` and `OnLeave` only
  set or clear our own hover flag and redraw that control's look. `OnHide` clears the flag. Code that
  hides a control also clears it, as does the window's `OnHide`. T3 reuses the helper for slots.
- A redraw doesn't clear a visible control's hover. `OnLeave` doesn't clear its focus look.
- These controls don't have `OnEnter`, `OnLeave` or `OnHide` scripts yet. Check again before adding
  them, and don't change the click, drag or drop scripts. Never run a control's `OnEnter` from code,
  and don't use a timer, an `OnUpdate` or `IsMouseOver` for hover.
- Arrows have the mouse off. Bands and glows are textures, so they take no input. No new named frames
  or globals.

### Everything that uses `NewFocus` or `NewCell`
| User | What to do | Task |
|---|---|---|
| Ring rows (`NewTab`) | Replace `NewFocus` with the arrow and band. | T2 |
| Add slice rows (`NewPickerRow`) | The same. Then remove `Internal.NewFocus`. | T2 |
| Slots (`NewSlot`) | Keep the glow art, its position and its flat fallback. Show it for hover too. | T3 |
| Clear ring, Delete ring, Rename, Place on action bar | Use the arrow and button lock. The flat version uses the band instead of the lock. Add these only to the four panel buttons, not in `NewRedButton`. | T3 |
| Confirm, Cancel and Back (`NewRedButton`, flat through `NewCell`) | Their focus texture is never shown. Remove it, with no visible change. They never get an arrow, band or lock. | T3 |
| Flat Add slice tabs (`NewCell` in `NewPickerTab`) | The same. Keep `selected`. The template tabs don't change. | T3 |

The Place on action bar picker (`RingBarPicker.lua`) has its own glow and doesn't change.

### Tests
- **The stubs start with Gamepad UI off** (`"Mkb"`). A test that expects a focus look has to call
  `wow.SetInputStyle("Gamepad")` first. That also turns on the footer and the Add slice stick, so
  set it only where it's needed, not in shared setup. Keep tests of focus or actions without looks
  as they are.
- Replace old art checks with checks of the new look. Don't just delete them. "No arrow" means not
  visible **and** not moving.
- Every task covers its own closing paths: B, Escape, the close button, combat, a loading screen and
  Alt-Z, then reopening. Cover `OnLeave` not running for hovers, and `OnHide` not running on children.
- Check new stubs against the export, with a test. The stubs don't check real art size, layering or
  clicks in the client, so those also need the in-game test.

## Acceptance criteria map
Each task adds unit tests for its part. The addon-tester puts the manual parts in the in-game test plan.

| AC | Tasks |
|---|---|
| AC1 | T2 |
| AC2 | T2 |
| AC3 | T3 |
| AC4 | T3 |
| AC5 | T1 (T2 and T3 keep it working) |
| AC6 | T1 (Style row and list), T2 (rows), T3 (slots, red buttons and the whole editor) |
| AC7 | T2 (ring rows and Add slice rows), T3 (slots and red buttons). T1 doesn't move the Style arrows. |
| AC8 | T1 (Style row and list), T2 (rows), T3 (slots, red buttons, and one arrow in the whole editor) |
| AC9 | T2 |
| AC10 | T2 (its arrows never show over these), T3 (no focus art on them, and the whole editor) |
| AC11 | T1, T2, T3 (each its own looks; T3 also checks them all together) |
| AC12 | T1 (Style list clicks, and the drag test fix), T2 (rows), T3 (slots, red buttons and cover) |
| AC13 | T1 (band art and the Style list), T2 (rows, window, inset and tab templates), T3 (glow, red buttons, and all art and templates missing) |
| AC14 | T1 (one band maker), T3 (static checks) |
| AC15 | T1, T2, T3 (each needs `check.sh` to exit 0) |
| AC16 | T3 (README). The release step does the TOC version and changelog. |
| AC17 | T1 |
| AC18 | T3 |
| AC19 | T2 |

## Gaps
None.

## Questions for the user
None.
