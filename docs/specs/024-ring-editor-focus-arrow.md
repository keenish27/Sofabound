# 024: Blizzard's focus arrow and mouse-over looks in the ring editor

Status: Built
Client: 16001
Version bump: patch (0.9.0 → 0.9.1)

Depends on spec 023 F1 to F3 (`ChoiceBox.lua` and its arrow), released in v0.9.0. Build from `main`.

## Goal
Controller focus in the ring editor looks like Blizzard's own menus: a large yellow arrow points at the
focused control, instead of a blue highlight. With Gamepad UI off, the editor uses Blizzard's mouse
looks, with no controller art.

## User stories
- As a controller player, I can see which control is focused in the ring editor, in the same way as in
  Blizzard's Options.
- As a controller player, I can tell the focused ring from the selected ring at a glance.
- As a mouse player, I don't see controller focus art, and I can clearly see which slot, row or Style
  list choice I'm pointing at.

## Behavior
Only the focus and mouse-over looks change. Navigation, button actions, clicks, drag-and-drop, layout and the
footer's behavior stay the same.

### What shows on each control

| Control | Focus look in controller mode |
|---|---|
| Ring rows and "Add ring" | Arrow and a faint gray band across the row. The selected ring keeps its gold border, and shows all three if it's also focused. |
| Rows in every Add slice tab | Arrow and the same gray band. Disabled rows stay dimmed and get the same focus look. |
| The 8 slots, filled or empty | Arrow pointing at the icon, plus the icon's current gold glow. |
| Move mode | The same arrow and glow on the target slot. The held slice keeps its green tint, and both show if they're on the same slot. |
| Clear ring, Delete ring, Rename, Place on action bar | Arrow and the red button's normal mouse-over look. If Clear ring is disabled, it shows only the arrow and keeps its disabled look. |
| Style row | Its current arrow, in the same place. No band. |

The blue highlight (`search-highlight`) is removed from all of these. "Mouse-over looks" below covers
the mouse.

These keep their current look: the open Style list in controller mode (its arrow, band and outline), the
Place on action bar picker, the Add slice tab labels, the Back, close, Confirm and Cancel buttons, and
the rename box. Blizzard's action bar edit screen doesn't use its arrow either
(`ActionBarEditFrame.xml:112`).

### When it shows
- In **controller mode only** (`ControllerUI.IsGamepadStyle()`). With Gamepad UI off, no
  arrow shows, **including on the Style row**. Focus doesn't show a band, a glow or a locked button
  highlight either. The band and glow then show only for mouse-over.
- Here, "controller mode" means **Enable Gamepad UI (Beta)** is on in Options. Using the mouse with it
  on doesn't hide the focus look. The user reports that changing it reloads the whole UI
  (2026-12-01), so the editor doesn't need to handle a switch while it's open. It checks the mode each
  time it draws. Its existing redraw events stay, but nothing here depends on them.
- Focus is still tracked while its look is hidden.
- Otherwise, focus shows in the same places and modes as now.
- The Style list works the same in both modes, but looks different with Gamepad UI off (see
  "Mouse-over looks").
- At most **one** arrow shows at a time. That includes the Style list's arrow.
- The arrow goes away as soon as its control is hidden or loses focus, or when a picker, confirm panel,
  rename box or the Style list replaces it. Add slice rows show their own arrow while that picker is open.
- When the editor closes for any reason (B, Escape, close button, combat, loading screen), nothing
  stays visible, locked or animating. Reopening it starts cleanly.

### Mouse-over looks
- **The 8 slots (new, both modes):** mousing over a slot, filled or empty, shows the gold glow around
  its icon, the same one used for focus. A slot never shows two glows, so a focused slot doesn't get
  brighter when hovered. The whole slot is the hover area, as it is for clicks. There's no tooltip.
- **Ring rows, "Add ring" and Add slice rows (both modes):** the mouse-over look changes from
  `auctionhouse-nav-button-highlight` to the gray focus band. A row never shows two bands. In
  controller mode, a hovered row and the focused row can both show one, but only the focused row has
  the arrow.
- **Style list with Gamepad UI off:** matches Blizzard's Settings list with Gamepad UI off.
  - There's **no arrow and no gold outline**. The background art and its position don't change. They
    already match Blizzard's: both are solid black in the screenshots. The outline made ours look
    different, and it also crossed the last row.
  - No row has a band when the list opens, unless the mouse is already over it. The hovered row gets the
    gray band at **0.15** and white text, or stays gold if it's the current value. Moving the mouse
    away removes both. Only one row can have a band. This replaces the current faint look: in the
    screenshots, the hovered row measured 20, and Blizzard's measured 38.
  - Hovering only changes the look. Clicking a row still chooses it, as it does now.
- **Style list in controller mode:** no change from spec 023, including its faint mouse-over look.
- The two gold step arrows beside the Style box aren't focus art. They show in both modes, as Blizzard's do.
- The red buttons, the Style box and its step arrows keep their mouse-over looks.
- Hover looks are cleared when their control, the list or the editor is hidden, even if the client
  doesn't run `OnLeave`.

### Where the arrow sits
The arrow is Blizzard's real size, **34×56**: 42×70 art at 0.8 scale. In the T5 screenshot, its visible
part was only about 17×40. It started about 7.5 from the art's left edge and ended about 24.5 from it. The
new positions are based on that. They also allow for the 4 the arrow moves to the right.

The table gives the left edge of the **art**, including its transparent part, when the arrow isn't moving.
The arrow is centered vertically on its target.

| Control | Position |
|---|---|
| Ring rows and "Add ring" | 27 left of the row, so it doesn't cover the ring's icon even when it moves. Its tip can touch the gold border. It sticks out past the window's left edge and is drawn **above the window's border**. |
| Add slice rows | 27 left of the row, outside the list's clipped area so it isn't cut off. It follows the row when the list scrolls, and doesn't show if that row is hidden. |
| Slots | 29 left of the **icon**, so its left tips don't line up with the edge of the slot's box. It doesn't cover the icon even when it moves, but its tip can slightly touch the icon's frame at its farthest right. It doesn't cover the slot number. Its transparent edge can go past the slot's box. |
| Red buttons | 22 left of the button (Blizzard's default). It overlaps the end of the button before it and is drawn above it, but doesn't cover either button's text. |
| Style row and list | The same positions as in spec 023 F3. |

These rows and slots are 5 and 7 further left than Blizzard's default. The user chose Blizzard's size
but didn't want the arrow to cover the art. No control moves or changes size. If the arrow covers an icon,
slot number or button text in game, stop and ask the user. Don't change the layout to make it fit.

### Art
Match what's already approved in spec 023 F3, and use one shared version of it:
- **Arrow:** `ChoiceBox.NewPointer` and `ChoiceBox.ShowPointer`. This keeps the same art, color, 0.8
  scale and side-to-side movement (4 px right and back, 1 second each way), and the same fallbacks:
  gold art, then ">" text. The task may move this code to a shared file if the Style row and list look
  and work exactly the same. There must be only one copy of it.
- **Position:** see the table above. For reference, Blizzard's default cursor is 32 wide,
  with its right edge 10 inside the control's left edge, so the art starts 22 left of the control (`SmartNavigation.xml:59-71`,
  `SmartNavigation.lua:772-806`).
- **Gray band:** `common-dropdown-customize-mouseover` at 0.15, as in the Style list, under the row's
  icon and text. It's the same for focus and mouse-over (`MenuTemplates.lua:422`, `:489`). If that art is missing, use plain white at 0.15.
- **Slot glow:** `UI-HUD-ActionBar-IconFrame-Mouseover`, with its current flat fallback. It's the same
  for focus and mouse-over.
- **Red buttons:** `LockHighlight()` and `UnlockHighlight()` on our own button, so the normal
  mouse-over art is used. The flat version (no template) uses the plain white band instead.
- **Not added:** Blizzard's short fade and zoom when its cursor first appears. The approved Style row
  arrow doesn't have it.

Missing art never causes an error or stops the editor from opening.

## Data & SavedVariables
None. No new settings, nothing saved, and nothing to upgrade.

## Events / APIs involved
- No new events. `GAME_PAD_ACTIVE_CHANGED` and `INPUT_DEVICE_INTERFACE_TRANSITION` already redraw the
  editor (`RefreshLook`), but no acceptance criterion depends on them.
- `C_InputInterfaceStyle.GetCurrentStyle`, through `ControllerUI.IsGamepadStyle`.
- `C_Texture.GetAtlasInfo`, through `ControllerUI.HasAtlas`.
- Frame, texture and animation calls already used by `ChoiceBox.NewPointer`, plus `SetFrameLevel`.
- New: `LockHighlight` and `UnlockHighlight` on the editor's own red buttons.
- Code involved: `RingEditor.lua`, `RingEditorAddPicker.lua`, `RingEditorStyle.lua` and
  `ChoiceBox.lua`. `NewFocus` and `NewCell` in `RingEditor.lua` are shared, so check everything that
  uses them, including the confirm and Back buttons and the flat Add slice tabs.

## Combat & taint considerations
- The editor still works out of combat only and closes when combat starts. Its frames are made on
  first open, out of combat. All new art is on our own plain, unprotected frames.
- Never use, hook, move, inherit from or write to Blizzard's cursor: `SmartNavigation`, its
  `SmartNavigation_*` setters, `SmartNavigationPointerTemplate` or `FrameGlowTemplate`. The editor
  doesn't need any of the allowed exceptions in CLAUDE.md, so that list doesn't grow.
- Never call `FocusEnter` or `FocusExit` (Blizzard's focus code uses them, and `FocusEnter` is
  protected), or run a control's `OnEnter` script to light it up.
  Our own `OnEnter` and `OnLeave` scripts may only change how our own unprotected frames look.
- The arrow, bands and glows take no mouse input. Clicks, drags, drops and scrolling still work where they
  overlap a control, including the covers over a disabled Clear ring button and disabled Style arrows.
- Change frame levels only for the arrow, never for the template's border or existing controls.
  The arrow never covers an open Style list, confirm panel or rename box.
- No new key bindings, gamepad handlers, secure frames, CVars or timers.

## Unproven client behavior

| Behavior the design needs | Why it's uncertain | Smallest in-game test (pass/fail) | Result |
|---|---|---|---|
| R1: The arrow fits the planned positions. They assume about 17×28 on screen. | `gamepad-largecursor-white`'s size isn't in the export. 21×35 at 0.8 scale is based on the gold version. | T1. Pass: about 21×35. Fail: wider than 25 or taller than 44 (over about 20×35 on screen), or nil. | **failed** (2026-12-01): 42×70 (`rawSize` is also 42×70), so about 34×56 on screen. **Design changed:** the positions now use the real size (34×56, size A), which the user chose after T5. R6 covers the new positions. |
| R2: Our frame can be drawn above the editor's metal border and past the window's edge. | The border (`NineSlice`) is set to frame level 500 in the template. The approved Style row arrow is at a lower level, away from the border. | T2. Pass: the whole arrow shows above the border. Fail: any part is hidden or cut off, or there's an error. | passed (2026-12-01): a 17×28 arrow one level above `NineSlice` showed in full over the border. The user said it looked good and sent a screenshot. This doesn't approve the real size. T5 showed that in full over the border too, and T6 checks its new position. |
| R3: `LockHighlight` gives our red button its normal mouse-over look, and `UnlockHighlight` removes it. | Blizzard uses `LockHighlight`, but the addon doesn't. It hasn't been confirmed with this template. | T3. Pass: a locked button matches a hovered one, and looks normal after it's unlocked and the pointer leaves. Fail: they look different, the highlight stays on, or there's an error. | passed (2026-12-01): the user reported that all three steps passed. |
| R4 (replaced): Switching modes with the editor open redraws it. | The footer uses the same check, but its test had no recorded result. | T4. | couldn't be run (2026-12-01). The only way the user knows to switch is **Enable Gamepad UI (Beta)**, which they report reloads the whole UI. The export only shows the checkbox setting the `InputDeviceInterfaceStyle` CVar (`Gamepad.lua:280-287`), not the reload. The design no longer needs this. |
| R5: After the reload, `IsGamepadStyle()` is false with Gamepad UI off, and true once it's back on. | The footer showed with it on (T2 screenshot). There's no recorded result with it off. | T4b. Pass: the editor has no footer with it off, and has one again with it on. Fail: anything else. | Off: passed (2026-12-01). The user's screenshot with Gamepad UI off has no footer. Back on: passed (2026-12-01). The footer is back in the T6 screenshot, which the user sent after the one with it off. |
| R6: The real-size arrow doesn't cover icons, slot numbers or button text. | T5 (2026-12-01): the user chose size A, but it covered some of the art, so the positions changed. At the red buttons, it was clear of the text in the screenshot, and by calculation it's still clear when it moves. T6 tested new row and slot positions. | T6. Pass: no icon, slot number or text is covered, and no visible part of the arrow is cut off. Fail: anything else. | passed for the rows, with a small change for the slots (2026-12-01). In the T6 screenshot, no icon, slot number or text was covered. The user thought an arrow might be cut off. Zoomed in, all four were complete, and the slot arrows were the same size as in T5 to within a pixel or two. Slot 1's left tips lined up with the edge of its box, and the two ring arrows overlapped only because the test showed both. The user chose to move the slot arrow 2 right, from 31 to 29 left of the icon. That's between the T5 (22) and T6 (31) positions they've seen, and the first in-game test checks it. |
| R7 (found in T1's security review, as finding R-1): A `HIGHLIGHT`-layer texture can be hidden and shown with `SetShown`, also from its frame's own `OnEnter`. Hidden, it stays hidden on mouse-over. Shown again, it only appears on mouse-over. The Style list's rows need this (AC5, AC17). | Until T1, the addon never hid or showed this texture. Blizzard does it with similar ones, but the export isn't proof. If it fails, only the Style list's looks are affected: an extra faint white on the hovered row with Gamepad UI off, or on every row with it on. | T7, below. Pass: the left box is red only while the mouse is over it, the right box is always black, and there are no errors. Fail: anything else. If the left box never turns red, the right box staying black proves nothing. | passed (2026-12-01). The user first accepted the risk, then ran T7. The left box was black, and red only while the mouse was over it. The right box stayed black, with or without the mouse. No errors. |

Already confirmed in game: the arrow's look and movement on our own plain frames, out of combat
(spec 023 F3). The Style list also reuses its arrow, moving it from row to row. The user approved F3
overall, but its step-by-step checks, including the combat ones, weren't reported. Those are covered
by AC11 and AC12.

### In-game tests (before approval)
These are the tests for R1 to R6, from 2026-12-01. Their results are in the table above. They were
temporary chat commands, and `/reload` removed anything they made. Nothing was installed. The user
didn't report any errors or blocked-action messages. T7 came later (below).

### In-game test T7 (for R7): passed 2026-12-01
These test numbers aren't the build's task numbers. R7 was found during the build, after the spec was
approved. The user accepted the risk, then ran the test and reported a pass (result in the table). There's nothing to install. Do it out
of combat, with the mouse:
1. Run these three lines in chat, one at a time. They make two black boxes near the middle of the screen:
   ```
   /run function SBF(f,s)local t=f:CreateTexture(nil,"HIGHLIGHT")t:SetAllPoints()t:SetColorTexture(1,0,0)t:Hide()local function g()t:SetShown(s)end g()f:SetScript("OnEnter",g)f:SetScript("OnLeave",g)end
   /run function SBT(x,s)local f=CreateFrame("Button",nil,UIParent)f:SetSize(150,60)f:SetPoint("CENTER",x,0)f:EnableMouse(true)local b=f:CreateTexture()b:SetAllPoints()b:SetColorTexture(0,0,0)SBF(f,s)end
   /run SBT(-100,true)SBT(100,false)
   ```
2. Before moving the mouse over the boxes, check that both are black. Then move the mouse on and off
   each one several times.
3. `/reload` removes them.

- **Pass:** the left box is red only while the mouse is over it, the right box is always black, and
  there are no errors.
- **Fail:** anything else. If the left box never turns red, the right box staying black proves nothing.

## Addon communication
None.

## Edge cases
- **No rings:** "Add ring" is focused and gets the arrow and band.
- **8 rings:** "Add ring" is hidden. The last ring row works like the others.
- **Focus moved by something else** (a slash command, a deleted ring, a rename, or clicking or
  dropping something): the arrow follows the editor's focus on the next redraw.
- **Clear ring turns on or off while focused:** the button highlight follows, with no stuck highlight.
- **Add slice:** with an empty tab, there's no arrow or band. Changing tabs and using the D-pad, right
  stick, mouse wheel or scroll bar never leaves an arrow behind or cuts it off. The note above some
  lists doesn't put it out of line.
- **Mouse hover over a focused control:** bands and glows don't stack. A red button looks the same
  hovered, focused or both. When the mouse leaves, the focus look stays.
- **Using a controller with Gamepad UI off:** the editor's keys still work as they do now, but no focus
  look or Style list highlight shows. This follows from the user's decision. It's the same as the
  footer, which doesn't show in that mode.
- **The Style list opens under the mouse:** with Gamepad UI off, that row is highlighted right away if
  the client runs `OnEnter`, or else once the mouse moves over a row.
- **The list closes while a row is hovered:** it has no leftover band or white text when it reopens.
- **Dragging with the mouse:** the arrow doesn't block the drag or change where things can be dropped.
- **Redraws from bag, spell or item updates:** the arrow's movement doesn't restart while focus stays
  on the same control.
- **Alt-Z:** hides the arrow with the window. It comes back only if its control still has focus.
  *In game (2026-12-01): Alt-Z closes the editor, so the window doesn't come back; test step A5 is not applicable.*
- **UI scale and window position:** the arrow scales with the window. At the screen's left edge,
  the arrow can be cut off there.
- **Other languages:** positions don't depend on text. There's no new text.
- **Missing template or art:** the flat window has no metal border, so the arrow still needs a safe
  frame level when there's no `NineSlice`. All fallbacks work without errors.

## Out of scope
- The rest of the addon, such as the Auction House prompts and quantity picker, open rings and
  flyouts, and the settings page. The user plans to add this focus look elsewhere **later, in separate
  specs**. Keep the shared arrow general enough to reuse, but don't add anything for those yet.
- The Place on action bar picker (user decision, 2026-12-01).
- Changes to the layout, navigation, gold border, green tint, sounds or other mouse-over looks, or to
  how the Style list looks in controller mode or works in either mode.
- Blizzard's gold outline around a focused window, tooltips for slots or rows, and narration.

## Acceptance criteria
- [ ] AC1: In controller mode, a focused ring row or "Add ring" shows the arrow and gray band, and not
  the blue highlight. The selected ring keeps its gold border, focused or not. *(unit + manual)*
- [ ] AC2: In controller mode, the focused row in every Add slice tab shows the arrow and band,
  including disabled rows. Empty tabs show neither. *(unit + manual)*
- [ ] AC3: In controller mode, a focused slot, filled or empty, shows the arrow and gold glow. In move
  mode, the target slot shows both, and the held slice keeps its green tint. *(unit + manual)*
- [ ] AC4: In controller mode, a focused red button shows the arrow and its normal mouse-over look.
  The highlight unlocks when focus leaves. A focused but disabled Clear ring shows only the arrow.
  *(unit + manual)*
- [ ] AC5: In controller mode, the Style row and its list look and work as they did in spec 023. The row's arrow is hidden while the list is open.
  *(unit + manual)*
- [ ] AC6: With Gamepad UI off, none of the editor's focus looks show after the UI reloads. With
  it back on, they show again after the reload. Each redraw checks the current mode. The Style
  list follows AC17. *(unit + manual)*
- [ ] AC7: The arrows are at the positions in "Where the arrow sits". On ring rows, the arrow is above
  the border. Even when it moves, the arrow doesn't cover a ring, slot or Add slice icon, a slot
  number, or button text, and the Add slice list doesn't cut it off. Nothing else moved or changed size. *(unit for
  positions, parents and levels + manual)*
- [ ] AC8: After every focus change or redraw, at most one arrow is visible. It moves only while it's
  visible, and a redraw with the same focus doesn't restart it. *(unit + manual)*
- [ ] AC9: The Add slice arrow stays with its focused row during D-pad, right-stick, mouse-wheel
  and scroll-bar scrolling, with and without the note above the list. *(unit + manual)*
- [ ] AC10: The Place on action bar picker, confirm panels, rename box, Back button and Add slice
  tab labels keep their current look and behavior. The editor's arrow doesn't show in or over them.
  *(unit + manual)*
- [ ] AC11: Closing the editor with B, Escape, the close button, combat or a loading screen leaves no
  arrow, band, glow, locked highlight, hover look or running animation. Reopening it shows only the
  current focus look, plus a hover look if the mouse is over a control.
  Alt-Z doesn't leave an arrow behind either. *(unit + manual)*
- [ ] AC12: Every control the arrow overlaps can still be clicked, dragged and dropped on with the mouse,
  including the covers over disabled buttons. After `/reload`, opening, using and closing the editor, in
  each focus area and when combat closes it, gives no Lua error, "Interface action failed" or
  blocked-action message. *(unit for mouse settings + manual)*
- [ ] AC13: With the arrow art, band art, glow art or any template missing, each fallback works and
  nothing causes an error. *(unit)*
- [ ] AC14: The editor has one shared version of the arrow code. The editor files and the arrow code
  don't use `SmartNavigation`, its templates or setters, `FocusEnter` or `FocusExit`.
  `search-highlight` is no longer used as editor focus art. *(static test)*
- [ ] AC15: `.claude/scripts/check.sh` exits 0, with 0 pending tests. *(automated)*
- [ ] AC16: The TOC version is 0.9.1, and the changelog and README describe the new focus and
  mouse-over looks. *(automated + review)*
- [ ] AC17: With Gamepad UI off, the Style list opens with no arrow, outline or band, unless the mouse
  is already over a row. The hovered row alone gets the 0.15 band and white text (gold for the current
  value), with no faint overlay added. Both go away when the mouse leaves or the list closes. The
  background doesn't change. It looks like Blizzard's Settings list with Gamepad UI off. *(unit + manual)*
- [ ] AC18: In both modes, mousing over a slot, filled or empty, shows the gold glow, with never more
  than one glow on it. Moving away removes it unless the slot has focus in controller mode. Clicking,
  dragging and dropping still work. *(unit + manual)*
- [ ] AC19: In both modes, mousing over a ring row, "Add ring" or an Add slice row shows the gray band,
  with never more than one band on a row. `auctionhouse-nav-button-highlight` is no longer used in the
  editor. *(unit + static + manual)*

## Open questions
None.

## Decisions
User, 2026-12-01:
- "Yellow error" in the request was taken to mean the **yellow arrow**. The user's answers fit that.
- List rows have the arrow and gray band. Slots have the arrow and gold glow. Red buttons have the
  arrow and their normal mouse-over look.
- The ring list's arrow goes over the window border, and no rows move.
- The focus look shows in controller mode only, including the Style row's arrow. This changes spec 023.
  After T4, that means when Gamepad UI is on. This was in the approved summary.
- The Place on action bar picker doesn't change.
- Patch version: 0.9.1.
- **After T5:** size A (Blizzard's real size), but it shouldn't cover the art. The coordinator
  worked out the new positions from the screenshot. T6 tests them.
- **With Gamepad UI off:** the list's golden arrow shouldn't show. The Style list should have a
  stronger highlight and the same background as Blizzard's "SHIFT key" list. The backgrounds already
  match, so the outline is hidden too. This was in the approved summary.
- Slots get a mouse-over look, using the gold glow. Ring rows and Add slice rows use the gray band for
  mouse-over.
- These decisions replace spec 023's rule that the Style list looks the same whether it's opened with the
  controller or the mouse. The build should note this in spec 023.
- **After T6:** move the slot arrow 2 right, to 29 left of the icon. **Spec approved.**
