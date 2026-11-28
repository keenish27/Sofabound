# 013: Ring editor uses Blizzard window art

Status: Approved
Client: 16001
Version bump: patch (0.7.1 → 0.7.2 if spec 012 lands first; otherwise 0.7.0 → 0.7.1)

## Goal
The ring editor (spec 011) looks like a standard Blizzard window instead of a flat dark box, so
it feels like part of the game's own UI.

## User stories
- As a player, when I open the ring editor it has the same metal border, title bar, portrait and
  close button as the Friends or Character window.
- As a player, its buttons, slots, tabs and text box look like the ones I already know from
  Blizzard's windows.
- As a controller player, the item I have focused is marked with Blizzard-style highlight art,
  and everything still works the same way it did before.

## Behavior
Looks only. The layout can be adjusted to fit the new art, but every control, key, prompt, mode
(browse, move, picker, confirm, rename), refusal and chat line from specs 011 and 012 works as
before. The window stays centered, not draggable, same strata (DIALOG), same Escape handling.

What changes, part by part:

1. **Window**: the editor frame inherits Blizzard's `ButtonFrameTemplate` (Forever's metal
   border, title bar, round portrait top left, `Inset` panel). Title text "Couchcraft rings" is
   set with the template's `SetTitle`.
2. **Portrait**: shows the selected ring's icon (the same icon as its tab, `Rings.WantedIcon`).
   With no rings, it shows a fixed fallback icon (chosen by the coder from textures confirmed
   in the export; named as a constant). Updates whenever the selection or that ring's icon changes.
3. **Close button**: the template's standard close button (`UIPanelCloseButton` art). Clicking it
   runs `RingEditor.Close()` (its `OnClick` is replaced; Blizzard's `HideUIPanel` path isn't used).
   The old text "X" button is removed.
4. **Ring tabs** (left column): drawn inside an inset panel (`InsetFrameTemplate` or the
   template's `Inset`), as list rows with Blizzard list-row art: a selected-row texture for the
   selected ring and a highlight texture on mouse-over. "Add ring" keeps its "+" icon.
5. **Slots** (4×2 grid): each slot gets Blizzard item-slot art (empty slot background and border,
   like bag or action slots). Icon, slot number, "+" for empty and the name stay. Slots are
   plain addon buttons with Blizzard textures, **not** `ActionButtonTemplate` or any secure/
   action-bar template.
6. **Panel buttons** (Clear ring, Delete ring, Rename, Place on action bar) and the confirm
   panel's Confirm / Cancel: `UIPanelButtonTemplate` (red Blizzard buttons). Clear on an empty
   ring is shown disabled the Blizzard way (button disabled look) instead of a dimmed label;
   it must still do nothing when pressed by mouse or controller.
7. **Add slice picker**: "Items" / "Spells" use Blizzard top tabs (`PanelTopTabButtonTemplate`),
   the open one drawn selected. Rows use list-row art (as in 4). Disabled rows stay dimmed.
8. **Rename box**: `InputBoxTemplate` (standard Blizzard edit box). Max letters, prefill,
   Enter/Escape behavior unchanged.
9. **Confirm / rename panel**: sits on Blizzard panel art (e.g. an inset) over the grid.
10. **Controller focus**: the flat yellow overlay is replaced by Blizzard highlight/glow art on
    tabs, slots, panel buttons and picker rows. The focused control must be clearly
    visible and distinct from "selected" (tab, picker tab) and from "held" (move mode). Picker tabs
    are never controller-focused (LB/RB switch them directly); they get the Blizzard selected look
    for the open tab plus a mouse-over highlight only (decided with the user, 2026-11-27). Held keeps
    a distinct look (Blizzard art or the current green tint, coder's choice, documented).
11. **Footer** (`ControllerUI.NewFooter`): unchanged; it already uses Blizzard's atlases. It may be
    re-anchored to fit the new frame.
12. **Hint** ("Add a ring to get started.") stays, re-positioned inside the new layout.

### Missing art fallback
Every template, atlas and texture used must be confirmed in the Blizzard export
(`.../BlizzardInterfaceCode/Interface/AddOns/`) and named in the code. Frames that inherit a
template are created with `ControllerUI.TryCreateFrame` (or the same pcall pattern) so a missing
template falls back to a plain frame with the current flat-color art, and the editor still
opens and works. A missing atlas falls back to the current flat color.

Confirmed in the export while writing this spec: `ButtonFrameTemplate`, `PortraitFrameTemplate`,
`UIPanelCloseButton`, `InsetFrameTemplate`, `UIPanelButtonTemplate`, `PanelTopTabButtonTemplate`,
`InputBoxTemplate`, and `PortraitFrameMixin:SetPortraitToAsset` / `TitledPanelMixin:SetTitle`.
Item-slot and list-row textures still need picking from the export.

## Data & SavedVariables
None. No saved data; no migration.

## Events / APIs involved
No new events. Templates above (XML virtuals, no new global API calls beyond `CreateFrame` with
a template). Any new global read (e.g. a Blizzard helper function) must be added to
`.luacheckrc` and stubbed in `tests/wow_stubs.lua` after checking the export. Changes are in
`RingEditor.lua` (drawing and frame creation). `RingEditorState.lua` (pure focus model) should
not need changes.

## Combat & taint considerations
- Unchanged from 011: editor is out of combat only, closes on `PLAYER_REGEN_DISABLED`, all
  frames are unprotected. Templates used must be insecure display templates.
- Don't register the editor in `UIPanelWindows`, don't call `ShowUIPanel` / `HideUIPanel`, and
  don't touch the UI panel manager. Escape stays the `UISpecialFrames` entry.
- The close button's Blizzard `OnClick` (`UIPanelCloseButton_OnClick` → `HideUIPanel`) is replaced.
- No secure or action-button templates (`SecureActionButtonTemplate`, `ActionButtonTemplate`, ...)
  on editor widgets. Never call, hook or name `GamepadActionBarEditFrame` (spec 011, AC15).
- Template `OnLoad` scripts run on our frames; check in the export that none of the chosen
  templates register with Blizzard's gamepad frame manager or binding groups.
- In-game signal: no "Interface action failed", no `ADDON_ACTION_BLOCKED`, no Lua errors.

## Addon communication
None.

## Edge cases
- 0 rings: portrait shows the fallback icon; only "Add ring" tab; hint visible.
- 8 rings (spec 012): no "Add ring" tab; layout still fits 8 tabs inside the inset.
- Ring renamed or icon changed while open: tab label/icon and portrait update.
- Long ring names / item names: truncated within their row or slot, no overflow outside the frame.
- Picker with more rows than fit: scrolling unchanged.
- UI scale changes and small screens: frame stays clamped to screen.
- Template or atlas missing on a future client build: falls back to plain art, editor works.

## Out of scope
- Dragging or saving the window position.
- Registering as a Blizzard UI panel (side-by-side panel layout).
- Changing controls, keys, prompts, modes or ring data.
- Restyling anything outside the editor (the ring itself, AH confirm, settings page, footer art).
- Sound effects on open/close.

## Acceptance criteria
- [ ] AC1: The editor frame is created with `ButtonFrameTemplate`; its title text is
  "Couchcraft rings" (unit test via stubs: template name passed to `CreateFrame`, `SetTitle` called).
- [ ] AC2: The portrait shows the selected ring's icon and follows selection changes; with 0 rings
  it shows the fallback icon constant (unit test).
- [ ] AC3: The close button uses Blizzard close-button art, and clicking it closes the editor via
  `RingEditor.Close()` without calling `HideUIPanel` (unit test: `HideUIPanel` stub not called).
- [ ] AC4: Panel buttons and Confirm/Cancel are created with `UIPanelButtonTemplate`; Clear on an
  empty ring is shown disabled and does nothing on mouse click or controller A (unit test).
- [ ] AC5: Picker Items/Spells tabs use `PanelTopTabButtonTemplate`; the open tab is drawn
  selected (unit test).
- [ ] AC6: The rename box uses `InputBoxTemplate`; max letters, prefill, Enter and Escape behave
  as in spec 011 (existing tests still pass).
- [ ] AC7: With a template missing (stub `CreateFrame` raising for that template), the editor still
  opens, draws and handles input with plain art (unit test, one per template kind).
- [ ] AC8: Every template, atlas and texture path used is listed as a named constant in
  `RingEditor.lua` and exists in the Blizzard export (tester greps the export for each).
- [ ] AC9: All spec 011 and 012 editor tests pass unchanged in behavior; lint clean; busted with the
  export reports 0 pending.
- [ ] AC10 (in game): The editor looks like a Blizzard window: metal border, title bar, portrait with
  the ring icon, Blizzard close button, inset behind the tabs, slot art on the 8 slots, red buttons,
  Blizzard top tabs in the picker, Blizzard input box in rename.
- [ ] AC11 (in game): With a controller, the focused tab/slot/button/picker row is
  clearly marked with Blizzard-style highlight art, distinct from selected and held.
- [ ] AC12 (in game): Open, edit, move, add, clear, delete, rename, place, close by B, by Escape and by
  the close button: no "Interface action failed", no `ADDON_ACTION_BLOCKED`, no Lua errors; after
  closing, Blizzard's gamepad action bar and Escape menu still work.
- [ ] AC13 (in game): Nothing is clipped or overflows at 0, 1 and 8 rings, with a long item name.

## Open questions
- Exact item-slot, list-row, selected and highlight textures/atlases: coder picks from the export
  and records them in the task Record; user judges the look in game (AC10, AC11).
- Fallback portrait icon: coder proposes one from the export.
- Whether Forever's gamepad cursor/smart navigation treats templated buttons as nav targets while
  the editor's own key bindings are active (if so, mark them like `ControllerUI` does with
  `SmartNavigationIgnoredTemplate`). Check in game during AC12.
