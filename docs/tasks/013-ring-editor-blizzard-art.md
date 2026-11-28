# Tasks for 013: Ring editor uses Blizzard window art
Spec: docs/specs/013-ring-editor-blizzard-art.md

Three tasks, all in `Couchcraft/RingEditor.lua`, so they run one after another (no parallel
tasks). Each one restyles one group of widgets, adds the matching template fakes to
`tests/wow_stubs.lua` and keeps the addon loadable and every existing test passing.

- T1: the window shell (template, title, portrait, close button, inset, layout, art helpers).
  **Sensitive: yes.** It replaces the template close button's Blizzard `OnClick` (which would go
  through the UI panel manager), runs Blizzard's `PortraitFrameBaseTemplate` / close-button
  `OnLoad` code on our frame, and must keep Escape and panel-manager handling untouched.
- T2: tabs, slots, panel buttons and the controller focus/selected/held art. Sensitive: no
  (addon-owned, unprotected widgets with Blizzard textures and `UIPanelButtonTemplate`; no
  Blizzard frames, bindings or combat code change).
- T3: the Add slice picker (top tabs, rows) and the confirm/rename panel (red buttons, input box,
  inset). Sensitive: no (same reason as T2).

Release: the patch bump (0.7.1 → 0.7.2) and the CHANGELOG entry are done by `/build-ticket`'s
release step after T3, as for specs 008 to 012. No task for them.

No new files, so no TOC change and no change to the `Ring*.lua` count in `tests/static_spec.lua`.
`RingEditorState.lua` doesn't change.

## What's there already (specs 011, 012)

- `RingEditor.lua` builds every widget from `NewCell` (a plain `Button` with a flat `CELL_COLOR`
  background and a flat `FOCUS_COLOR` overlay `.focus`). The window is a plain named frame
  (`CouchcraftRing_Editor`) with `NewWindowArt` (flat bg, gold edge, title font string, text "X"
  close button stored as `frame.closeButton`). Layout constants are at the top (`WIDTH`, `HEIGHT`,
  `TAB_*`, `GRID_*`, `BUTTON_*`, `PICKER_*`, `CONFIRM_*`).
- Widget fields tests read: `tabs[i].label/.icon/.plus/.selected/.focus`,
  `slots[n].icon/.number/.plus/.name/.focus/.held`, `buttons[i].label/.focus/.buttonName`,
  `picker.items/.spells` (`.selected`, `.text`), `picker.rows[i]` (`.icon/.name/.count/.focus`),
  `confirm.text/.message/.editBox/.ok/.cancel` (`ok.label`, `cancel.label`). Keep these fields
  (pointing at the new art where it makes sense) or update the tests that read them. Only the
  assertions about looks may change, never the behavior they check (AC9).
- `ControllerUI.TryCreateFrame(frameType, name, parent, template, fallback)` already does the
  pcall-and-fallback pattern the spec asks for. `ControllerUI` already checks atlases with
  `C_Texture.GetAtlasInfo` before use (footer); `C_Texture` is in `.luacheckrc` and stubbed, and
  `wow.knownAtlases` lets tests add or remove atlas names.
- `tests/wow_stubs.lua`: `KNOWN_TEMPLATES` + `ApplyTemplate` + `NewFrame`. An unknown template
  name raises the client's "Couldn't find inherited node" error, so every new template needs a
  fake there. `Button:Click` ignores a disabled button (like the client). `HideUIPanel` is stubbed
  and records calls in `wow.uiPanelCalls`.
- `tests/static_spec.lua` ("the Options window and UI panel calls appear only in Settings.lua")
  fails if any file other than `Settings.lua` contains the text `HideUIPanel`, `ShowUIPanel` or
  `SettingsPanel`, **including comments**. Don't write those words in `RingEditor.lua`.
- Existing look assertions that will need updating: `tests/ring_editor_spec.lua` around line 285
  (`Editor.GetFrame().closeButton:Click()`, keep `closeButton` as a field or update) and around
  line 1148 (`W().buttons[1].label:GetAlpha() == 0.4` for Clear on an empty ring → becomes
  "button disabled").

## Export findings (checked while planning; the coder re-checks)

All in `Blizzard_SharedXML/Mainline/SharedUIPanelTemplates.xml` / `.lua` unless noted.
- `ButtonFrameTemplate` (line ~711) → `ButtonFrameBaseTemplate` → `PortraitFrameBaseTemplate`
  (mixins `PortraitFrameMixin, FocusFramesInterfaceMixin`). Children: `CloseButton`
  (`$parentCloseButton`, `UIPanelCloseButtonDefaultAnchors`), `Inset` (`$parentInset`,
  `InsetFrameTemplate`, anchored TOPLEFT 4,-60 / BOTTOMRIGHT -6,26), `Bg` (`$parentBg`),
  `TitleContainer.TitleText` (`$parentTitleText`), a portrait container, and hidden `FrameGlow`,
  `LeftJumpHint`, `RightJumpHint`, `FocusJumpHint` frames. `FocusFramesInterfaceMixin`
  (`Blizzard_SharedXMLBase/FocusEffects.lua`) only shows/hides those children; no registration
  with a manager was seen, but the coder must confirm the whole `OnLoad` chain.
- `UIPanelCloseButtonDefaultAnchorsMixin:OnLoad` is overridden in
  `Blizzard_SharedXML/Camelot/SharedUIPanelTemplates.lua` (size 28, TOPRIGHT 0,3).
  `UIPanelCloseButton_OnClick` calls the UI panel manager's hide on the parent: this is what T1
  replaces.
- `PanelTabButtonTemplate` has `parentArray="Tabs"` (adds itself to `parent.Tabs`); its mixin
  `OnLoad` raises its frame level and registers `DISPLAY_SIZE_CHANGED`; `OnShow`/`OnEvent` call
  `PanelTemplates_TabResize(self, parent.tabPadding, nil, parent.minTabWidth, parent.maxTabWidth)`.
  Active/inactive art is `LeftActive/MiddleActive/RightActive` vs `Left/Middle/Right`.
- Template-generated global names (`CouchcraftRing_EditorCloseButton`, `CouchcraftRing_EditorInset`,
  `CouchcraftRing_EditorBg`, `CouchcraftRing_EditorTitleText`) contain "_", so they can't collide
  with a ring button name (`CouchcraftRing<ID>`, IDs are letters and digits only).

## T1: Put the editor window on ButtonFrameTemplate (title, portrait, close button, inset)
- Depends on: none
- Files: Couchcraft/RingEditor.lua (edit), tests/wow_stubs.lua (edit), tests/stubs_spec.lua (edit),
  tests/ring_editor_spec.lua (edit), tests/static_spec.lua (edit), .luacheckrc (edit only if a new
  global read is needed)
- Do:
  - `RingEditor.lua`, new "Blizzard art" constants block near the top: one named constant per
    template, atlas and texture path used (`WINDOW_TEMPLATE = "ButtonFrameTemplate"`,
    `INSET_TEMPLATE = "InsetFrameTemplate"`, `FALLBACK_PORTRAIT_ICON = <texture path or file ID
    confirmed in the export>`, ...). Expose the fallback icon as `RingEditor.FALLBACK_PORTRAIT_ICON`
    for tests. T2 and T3 add their constants to the same block. Each constant gets a short comment
    saying where in the export it was found.
  - Two small helpers that T2/T3 reuse:
    - `NewFromTemplate(frameType, name, parent, template)` → `ControllerUI.TryCreateFrame(...,
      template, nil)` plus a flag on the result saying whether the template applied (so drawing
      code can pick template art or the flat fallback).
    - `SetArt(texture, atlas, color)`: `SetAtlas` when `C_Texture.GetAtlasInfo(atlas)` knows it
      (guarded like `ControllerUI`'s footer check), else `SetColorTexture(color)`.
  - `CreateWindow`: create the frame with `ButtonFrameTemplate` through `NewFromTemplate`. Keep
    the name, parent, centered anchor, `DIALOG` strata, `SetClampedToScreen(true)`,
    `EnableMouse(true)`, no dragging, `OnShow`/`OnHide` and `AddToSpecialFrames` exactly as now.
    - Templated: `frame:SetTitle("Couchcraft rings")`; replace the close button's `OnClick` with
      `function() RingEditor.Close() end` (`SetScript`, not `HookScript`); set
      `frame.closeButton = frame.CloseButton`.
    - Fallback (template missing): today's flat art (`NewWindowArt`: bg, edge, title font string,
      text "X" close button), also stored as `frame.closeButton`.
    - Inset for the ring tabs: re-anchor the template's `Inset` to the left tab column, or create
      an `InsetFrameTemplate` frame for it (coder's choice, documented). Missing template → a plain
      frame with a flat `CELL_COLOR` background. Tabs stay parented so they draw above it.
  - Portrait (`DrawPortrait(rings)`, called from `Draw` so it follows every Refresh: selection
    change, rename, icon change, delete): the selected ring's `Rings().WantedIcon(record)`, or
    `FALLBACK_PORTRAIT_ICON` with no selected ring. Templated: `frame:SetPortraitToAsset(icon)`.
    Fallback: nothing or a plain texture (coder's choice); must not raise.
  - Layout: retune the layout constants for the template (title bar, portrait corner, the
    template's bottom edge) so tabs, grid, panel buttons, picker and confirm panel sit inside the
    frame. Re-anchor the footer under the new frame if needed and re-position the hint inside the
    right area. 8 ring tabs (spec 012) and 0..7 rings + Add ring must fit inside the inset.
  - Don't register the frame in `UIPanelWindows`, don't call the UI panel manager's show/hide and
    don't write those function names anywhere in the file (static test). Never name
    `GamepadActionBarEditFrame`. No secure or action-button template anywhere.
  - Read the full `OnLoad` chain of `ButtonFrameTemplate` (incl. `PortraitFrameMixin`,
    `FocusFramesInterfaceMixin`, `TitledPanelMixin`, the Camelot close-button mixin) and confirm
    none of it registers with Blizzard's gamepad frame manager, binding manager or binding groups,
    or with the UI panel manager. Write the result in the file header comment and the task Record.
  - Update the header comment: the window now inherits `ButtonFrameTemplate` (an insecure display
    template), the template-generated global names (see Export findings) and why they can't
    collide, the close button rule, and the fallback rule.
  - `tests/wow_stubs.lua`: fakes for `ButtonFrameTemplate` (Frame), `InsetFrameTemplate` (Frame)
    and `UIPanelCloseButton` (Button), modeled on the export, not invented:
    - `ButtonFrameTemplate`: `CloseButton` child (Button, named `<name>CloseButton` when the
      frame is named) whose default `OnClick` behaves like `UIPanelCloseButton_OnClick` (calls the
      `HideUIPanel` stub on the parent), `Inset` child (named `<name>Inset`), `Bg` texture,
      `TitleContainer.TitleText` font string, a portrait texture, and methods `SetTitle(text)`
      (sets `TitleText`) and `SetPortraitToAsset(texture)` (sets the portrait texture, recorded
      for tests).
    - A test hook `wow.missingTemplates` (a set, cleared by `Reset`): `CreateFrame` raises the
      same "Couldn't find inherited node" error for any listed name, also inside a comma list.
      This is how AC7 tests make a known template "missing".
  - `.luacheckrc`: only if a new global is read; add it with a comment, stub it, and check it in
    the export first.
- Acceptance:
  - AC1: the editor frame's `template` is `"ButtonFrameTemplate"`; `TitleText` reads
    "Couchcraft rings" (`SetTitle` called).
  - AC2: portrait texture = the selected ring's `WantedIcon`; changes on LB/RB and on a tab
    click; follows a rename and an icon change while open; 0 rings → `FALLBACK_PORTRAIT_ICON`;
    deleting the last ring → fallback.
  - AC3: `frame.CloseButton` is the template's close button; clicking it hides the editor (keys
    unbound, state back to browse) and `wow.uiPanelCalls` stays empty.
  - AC7 (window kinds): with `ButtonFrameTemplate` missing, and separately with
    `InsetFrameTemplate` missing, `Open()` returns true, tabs/slots draw, controller keys work, the
    close button closes, and the flat art is used.
  - AC8 (part): every T1 template/texture is a named constant in `RingEditor.lua`; the Record
    lists each with the export file it was found in.
  - AC9 (part): all existing ring editor tests pass (look assertions may be updated, behavior
    unchanged); `~/.luarocks/bin/luacheck Couchcraft tests` clean; `~/.luarocks/bin/busted` with
    the export: 0 pending.
  - For the test plan (AC10, AC12, AC13): metal border, title bar, ring icon in the portrait,
    Blizzard close button; closing by close button, B and Escape gives no "Interface action
    failed" / `ADDON_ACTION_BLOCKED` / Lua errors; Escape menu and gamepad action bar work after;
    nothing clipped at 0, 1 and 8 rings. Also note the spec's open question: whether Forever's
    gamepad cursor treats the templated close button as a nav target while the editor's keys are
    bound.
- Tests:
  - `tests/stubs_spec.lua`: the three fakes (children, names, `SetTitle`, `SetPortraitToAsset`,
    default close `OnClick` calls `HideUIPanel`), and `wow.missingTemplates` (raises for a listed
    name, alone and in a comma list; cleared by `Reset`).
  - `tests/ring_editor_spec.lua`: AC1, AC2 (cases above), AC3, AC7 window cases; update the
    close-button test (~line 285) to use the template button; "Escape still hides via
    UISpecialFrames" still passes; the editor frame isn't protected and has no secure template.
  - `tests/static_spec.lua`: `RingEditor.lua` doesn't contain `UIPanelWindows`.
- Sensitive: yes (replaces a Blizzard template's close `OnClick` that would drive the UI panel
  manager; runs Blizzard template `OnLoad` code on the editor frame; Escape / panel-manager
  handling must stay untouched)
- Status: done
- Record:
  - Completed: 2026-11-27
  - Files: Couchcraft/RingEditor.lua (edit), Couchcraft/ControllerUI.lua (edit), tests/wow_stubs.lua (edit), tests/stubs_spec.lua (edit), tests/ring_editor_spec.lua (edit), tests/static_spec.lua (edit), tests/controller_ui_spec.lua (edit)
  - Review rounds: 2 (R1: should-fix, template applied but unusable left Blizzard's close OnClick live and the full-size Inset visible; fixed with DisarmTemplate + wow.templateOmits test. Nit taken: TryCreateFrame returns a 2nd "template used" value, NewFromTemplate uses it. R2: approved)
  - Coder model: opus (sensitive)
  - Security: PASS (no findings; OnLoad chain of ButtonFrameTemplate/PortraitFrameBaseTemplate/FocusFramesInterfaceMixin/FrameGlow/NineSlice/InputIconTexture/Camelot close button verified: no gamepad frame manager, binding manager or UI panel manager registration; CVar/InputIcon callbacks are dispatched securely)
  - Tests: template fakes, wow.missingTemplates, wow.templateOmits, export fidelity check, AC1/AC2/AC3/AC7 window cases, layout at 8 rings and 7+Add, no UIPanelWindows static check; luacheck clean, busted 1362 passing, 0 pending
  - Open nits: low (security) on the real client a missing inherited template may warn and still return a frame, so `templated` can be true wrongly; TemplateArtUsable/DisarmTemplate cover the window, the tab inset would just skip its flat background (cosmetic)
  - Unverified: layout/border/clipping at 0, 1, 8 rings and footer position; whether Forever's gamepad cursor treats the template close button as a nav target; no taint after close by button/B/Escape; real-client behavior of a nested missing template
  - Carry to T2/T3: use RingEditor NewFromTemplate (sets .templated) and SetArt(texture, atlas, color); add art names to the AC8 constants block; never name HideUIPanel/ShowUIPanel/UIPanelWindows in RingEditor.lua (static_spec)

## T2: Restyle ring tabs, slots and panel buttons with Blizzard art and focus highlight
- Depends on: T1
- Files: Couchcraft/RingEditor.lua (edit), tests/wow_stubs.lua (edit), tests/stubs_spec.lua (edit),
  tests/ring_editor_spec.lua (edit)
- Do:
  - Pick from the export (and add to the constants block, with where each was found): a list-row
    selected texture/atlas, a list-row highlight (mouse-over) texture/atlas, an item-slot empty
    background and border (bag or action slot style, a texture or atlas, not a template), a
    Blizzard focus highlight/glow, and the held look (Blizzard art or the current green
    `HELD_COLOR`, documented). Every atlas goes through `SetArt` so a missing atlas falls back to
    today's flat color.
  - Ring tabs (`NewTab`): inside the T1 inset; list-row art for `.selected` (selected ring) and a
    mouse-over highlight (`SetHighlightTexture` or a `HIGHLIGHT`-layer texture). Label truncated
    within the row (fixed width, no word wrap). Add ring keeps its "+" icon. Still a plain
    `Button` (no template needed).
  - Slots (`NewSlot`): plain `Button` (never `ActionButtonTemplate` or any secure/action-bar
    template) with the item-slot background and border textures; icon, slot number, "+" and the
    name stay; name truncated within the slot.
  - Panel buttons (`NewPanelButton`): `UIPanelButtonTemplate` via `NewFromTemplate`, text through
    `SetText`. Missing template → today's `NewCell` button. Keep `.label` (e.g. the button's font
    string) and `.buttonName`. Clear on an empty ring: `SetEnabled(false)` the Blizzard way (both
    templated and fallback; the fallback also dims its label) and enabled otherwise, updated in
    `DrawButtons`. A disabled button gets no `OnClick` from the mouse; controller A on it still
    does nothing (`RingEditorState` already ignores it, check with a test). The focus highlight
    must still show on a disabled Clear.
  - Controller focus (`.focus` on tabs, slots, panel buttons): replace the flat `FOCUS_COLOR`
    overlay with the Blizzard highlight/glow art (fallback flat color). It must look different from
    `.selected` (tabs) and from held (move mode), and show together with them when both apply
    (focused + selected tab, focused + held slot).
  - `NewCell` stays only as the fallback builder (or goes if unused; keep lint clean).
  - `tests/wow_stubs.lua`: `UIPanelButtonTemplate` fake (Button), modeled on the export
    (`UIPanelButtonNoTooltipTemplate` + `UIPanelButtonMixin`): `Left/Middle/Right` textures, a
    `Text` font string returned by `GetFontString`, `SetText` sets it.
- Acceptance:
  - AC4 (panel-button part): each panel button's `template` is `"UIPanelButtonTemplate"`; Clear
    on an empty ring is disabled (`IsEnabled() == false`); mouse `Click()` and controller A on it
    change nothing (no `OnChange`, mode stays browse, no confirm panel); Clear on a filled ring is
    enabled and opens the confirm as before.
  - AC7 (button kind): with `UIPanelButtonTemplate` missing the editor opens, the four buttons
    show their labels, act on click and A, and Clear on an empty ring is still disabled. With the
    focus/list-row atlases removed from `wow.knownAtlases`, focus and selected fall back to flat
    colors and still show.
  - AC8 (part): every T2 template/atlas/texture is a named constant; the Record lists each with
    its export file.
  - AC9 (part): existing tests pass (look assertions updated: ~line 1148 now asserts the button
    is disabled); lint clean; busted with the export, 0 pending.
  - For the test plan (AC10, AC11, AC13): inset behind the tabs, slot art on the 8 slots, red
    buttons, Clear greyed out on an empty ring; the focused tab/slot/button is clearly marked and
    distinct from selected and held; long item names and 8 tabs don't overflow.
- Tests:
  - `tests/stubs_spec.lua`: the `UIPanelButtonTemplate` fake.
  - `tests/ring_editor_spec.lua`: AC4 and AC7 cases above; focus shown on exactly the focused
    tab/slot/button and hidden elsewhere (existing tests, kept); focused + selected tab shows both;
    focused + held slot shows both; focus on a disabled Clear shows; tab and slot art set (atlas or
    texture recorded on the stub textures).
- Sensitive: no
- Status: done
- Record:
  - Completed: 2026-11-28
  - Files: Couchcraft/RingEditor.lua (edit), tests/wow_stubs.lua (edit), tests/stubs_spec.lua (edit), tests/ring_editor_spec.lua (edit)
  - Review rounds: 2 (R1: should-fix, templated panel-button label had no width limit so "Place on action bar" could overflow (AC13); fixed with SetWidth(BUTTON_W - 8) + SetMaxLines(2) and a width test. Nits taken: slot.held on BORDER sublevel 1 above artBackground; duplicate templated=false removed. R2: approved)
  - Coder model: sonnet (first run stopped by an API rate limit before any edits; resumed same agent)
  - Security: not required (Sensitive: no); code reviewer found nothing taint-relevant (UIPanelButtonTemplate OnLoad/mixins only swap art and show tooltips)
  - Tests: UIPanelButtonTemplate fake + export check, Button Enable/Disable firing OnEnable/OnDisable, art names vs export, tab/slot/button art, focus with selected/held, AC4 disabled Clear (click, A, ring switch), AC7 button and atlas fallbacks, label width; luacheck clean, busted 1377 passing, 0 pending
  - Open nits: SLOT_ART_PAD 4 frames the icon looser than Blizzard's action button and the Mouseover glow is stretched over the 88px cell; search-highlight (ADD) focus over ADD selected/hover rows (look only)
  - Unverified: atlas look in game (atlas definitions are client data); AC11 focus distinct from selected/held/mouse-over; AC13 "Place on action bar" fits in two lines on 92x26, 8 tabs and long names fit; whether Forever's gamepad cursor treats templated panel buttons as nav targets (AC12)
  - Fix after manual test (2026-11-28): in game, "Place on action bar" wrapped and touched the 92x26 button edges, and the slot focus glow covered the whole cell (slot number and item name). Files: Couchcraft/RingEditor.lua (edit), tests/ring_editor_spec.lua (edit). Panel buttons keep stock height 26 with per-button widths (RingEditor.BUTTON_WIDTHS clear 82, delete 82, rename 72, place 128; 4px gaps; row = 376px grid span) so every label fits on one line (2-line max kept as safety). Slot focus glow anchored to the icon at the same size as the icon frame border (as Blizzard's ActionButtonTemplate does); SLOT_ART_PAD 4 -> 2, so the slot frame hugs the icon tighter. Review rounds: 2 (R1: tried BUTTON_H 40, which stretches the 22px red-button art, and a glow pad of 6, which floated outside the frame; R2: approved). Coder model: sonnet. luacheck clean, busted 1399 passing, 0 pending. Open nits: panelButtonX file-level running x depends on build order; test hard-codes the grid width. Unverified: real font width of "Place on action bar" in 120px.
  - Carry to T3: reuse NewArt/NewFocus/SetArt and FOCUS_ROW_ATLAS / ROW_SELECTED_ATLAS / ROW_HOVER_ATLAS for picker rows; templated buttons via NewPanelButton pattern with label width limit; stub CreateTexture records sublevel; Button Enable/Disable fire OnEnable/OnDisable

## T3: Restyle the Add slice picker and the confirm/rename panel
- Depends on: T2
- Files: Couchcraft/RingEditor.lua (edit), tests/wow_stubs.lua (edit), tests/stubs_spec.lua (edit),
  tests/ring_editor_spec.lua (edit), .luacheckrc (edit only if `PanelTemplates_*` helpers are used)
- Do:
  - Picker tabs (Items / Spells): `PanelTopTabButtonTemplate` via `NewFromTemplate`, text through
    `SetText`. Draw the open tab selected: either Blizzard's `PanelTemplates_SelectTab` /
    `PanelTemplates_DeselectTab` (check them in the export; then add to `.luacheckrc` with a
    comment and stub them) or show/hide the template's `LeftActive/MiddleActive/RightActive` vs
    `Left/Middle/Right` directly (coder's choice, documented). Note the template adds itself to
    `picker.Tabs` and its `OnShow` calls `PanelTemplates_TabResize` with `picker.tabPadding` /
    `minTabWidth` / `maxTabWidth`: set those on the picker if needed so the tabs size correctly.
    Mouse clicks keep doing what LB/RB do. Missing template → today's `NewPickerLabel` with the flat
    `.selected`. Keep a way for tests to tell which tab is drawn selected (e.g. keep `.selected`
    meaning "drawn selected").
  - Picker rows: list-row art from T2 (highlight on mouse-over), Blizzard focus art from T2 on the
    focused row, disabled rows stay dimmed, name truncated within the row; scrolling unchanged.
  - Confirm / rename panel: sits on Blizzard panel art (an `InsetFrameTemplate` frame or the T1
    inset style behind it, missing → flat color). Confirm / Cancel (and the Rename label on the
    same button) become `UIPanelButtonTemplate` buttons via the T2 helper; `DrawConfirm` sets the
    text with `SetText` (keep `.label` or update the tests).
  - Rename box: `InputBoxTemplate` via `NewFromTemplate` (EditBox). Keep `SetMaxLetters(MAX_ID_LENGTH)`,
    `SetAutoFocus(false)`, single line, the prefill, and the editor's own `OnEnterPressed`,
    `OnEscapePressed` and `OnTextChanged` scripts (set with `SetScript`, replacing the template's).
    Templated: drop the flat background and anchor for the template's left-edge art. Fallback:
    today's plain EditBox with font and flat bg. Enter/Escape/A/B behavior unchanged.
  - Finish the constants block: every template, atlas and texture used in the file is a named
    constant (AC8). List them all in the T3 Record with the export file for each so the tester can
    grep.
  - `tests/wow_stubs.lua`: fakes modeled on the export for `PanelTopTabButtonTemplate` (Button:
    `Text`, `Left/Middle/Right`, `LeftActive/MiddleActive/RightActive`, appended to
    `parent.Tabs`) and `InputBoxTemplate` (EditBox: `Left/Middle/Right` textures and the font the
    export's `InputBoxVisualTemplate`/`InputBoxScriptTemplate` set, and its default scripts as in
    `Blizzard_SharedXML/Shared/InputBox/InputBoxTemplates.xml`). Stub any `PanelTemplates_*`
    helper the code calls.
- Acceptance:
  - AC4 (confirm part): Confirm and Cancel are created with `UIPanelButtonTemplate`; click and A/B
    behave as in spec 011.
  - AC5: picker Items/Spells `template` is `"PanelTopTabButtonTemplate"`; on open the Items tab is
    drawn selected and Spells not; after RB (and after a mouse click on Spells) the reverse; LB
    back.
  - AC6: the rename box's `template` is `"InputBoxTemplate"`; max letters, prefill, Enter, Escape,
    A and B behave as before (existing rename tests pass unchanged in behavior).
  - AC7 (remaining kinds): with `PanelTopTabButtonTemplate` missing, and separately with
    `InputBoxTemplate` missing, the picker opens/switches tabs/adds, and rename prefills/renames/
    cancels, with the plain art.
  - AC8: every template, atlas and texture path in `RingEditor.lua` is a named constant; T3's
    Record lists the complete set with the export file for each.
  - AC9: every spec 011 and 012 editor test passes (behavior unchanged); lint clean; busted with
    the export, 0 pending.
  - For the test plan (AC10, AC11, AC13): Blizzard top tabs in the picker with the open one
    selected, list-row art and focus on picker rows, red Confirm/Cancel, Blizzard input box in
    rename; no overflow with long item names; scrolling with many rows.
- Tests:
  - `tests/stubs_spec.lua`: the two fakes (and any `PanelTemplates_*` stubs).
  - `tests/ring_editor_spec.lua`: AC4 confirm-button case, AC5, AC6 template check, AC7 picker
    and rename cases; focused picker row shows the focus art, disabled rows stay dimmed.
- Sensitive: no
- Status: done
- Record:
  - Completed: 2026-11-28
  - Files: Couchcraft/RingEditor.lua (edit), tests/wow_stubs.lua (edit), tests/stubs_spec.lua (edit), tests/ring_editor_spec.lua (edit)
  - Review rounds: 2 (R1: should-fix, open picker tab still showed the closed-tab HIGHLIGHT art on hover (Blizzard suppresses it via Disable()); fixed by hiding Left/Middle/RightHighlight on the open tab, tab stays enabled, test added. Nit accepted: rename box keeps Blizzard's select-all on focus. R2: approved)
  - Coder model: sonnet
  - Security: not required (Sensitive: no); code reviewer found nothing taint-relevant (template scripts are art/level/resize and plain EditBox_* helpers on our own frames)
  - Tests: PanelTopTabButtonTemplate and InputBoxTemplate fakes + export checks; stub fixes (new frame level = parent + 1; SetPoint replaces a same-named point; reviewer confirmed no older test depended on the old behavior); AC4 confirm buttons, AC5 picker tabs/rows incl. highlight suppression, AC6 rename box, AC7 fallbacks; luacheck clean, busted 1398 passing, 0 pending
  - AC8 constants (RingEditor.lua; export paths under Blizzard_*):
    - WINDOW_TEMPLATE ButtonFrameTemplate, INSET_TEMPLATE InsetFrameTemplate, BUTTON_TEMPLATE UIPanelButtonTemplate, PICKER_TAB_TEMPLATE PanelTopTabButtonTemplate: Blizzard_SharedXML/Mainline/SharedUIPanelTemplates.xml (UIPanelButtonNoTooltipTemplate base in SecureUIPanelTemplates.xml)
    - INPUT_TEMPLATE InputBoxTemplate: Blizzard_SharedXML/Shared/InputBox/InputBoxTemplates.xml
    - FALLBACK_PORTRAIT_ICON Interface\\Icons\\INV_Misc_QuestionMark: Blizzard_MailFrame/MailFrame.lua
    - ROW_SELECTED_ATLAS auctionhouse-nav-button-select, ROW_HOVER_ATLAS auctionhouse-nav-button-highlight: Blizzard_ProfessionsCustomerOrders/Blizzard_ProfessionsCustomerOrdersRecipeCategoryList.xml
    - FOCUS_ROW_ATLAS search-highlight: Blizzard_AutoCompletePopupList/Blizzard_AutoCompletePopupList.xml
    - SLOT_BACKGROUND_ATLAS UI-HUD-ActionBar-IconFrame-Background: Blizzard_ActionBar/Mainline/ActionButtonTemplate.xml
    - SLOT_BORDER_ATLAS UI-HUD-ActionBar-IconFrame, FOCUS_SLOT_ATLAS UI-HUD-ActionBar-IconFrame-Mouseover: Blizzard_ProfessionsTemplates/Blizzard_ProfessionsTemplates.xml
    - Fonts GameFontNormalSmall/HighlightSmall/DisableSmall (TAB_FONT_*): Blizzard_Fonts_Shared/Shared/FontStyles.xml; top-tab text offsets -4/-8 from PanelTemplates_SelectTab/DeselectTab
  - Open nits: rename box now selects the prefilled ID on focus (Blizzard behavior), so the first key replaces it instead of appending; stub treats top-tab Left/Right art widths as 0
  - Unverified: picker tab size/position and selected look without Disable(); confirm inset border vs text; 5px edit-box offset; long picker names/many rows (AC13); whether Forever's gamepad cursor treats templated tabs, buttons or the edit box as nav targets (AC12)

## Questions for the user
- Resolved 2026-11-27: picker tabs get the selected look for the open tab plus mouse-over
  highlight, no controller focus. Spec behavior 10 and AC11 updated to match.
