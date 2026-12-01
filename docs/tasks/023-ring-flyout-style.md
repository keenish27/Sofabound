# Tasks for 023: Flyout style for rings
Spec: docs/specs/023-ring-flyout-style.md

Six tasks. **T1 and T2 can run in parallel**, because they share no files and neither depends on
the other. After both, run T3 → T4 → T5 → T6 in order. T3 to T5 don't depend on each other's
behaviour, but they share files (table below).

- T1: Style data, effective style, `Rings.SetStyle`, the main-setting switch and the page order.
  Sensitive: yes.
- T2: Find the tapped button and work out the position (pure logic, Blizzard bar reads, static
  checks). Sensitive: yes.
- T3: "Ring style" dropdown on the options page (replaced by a checkbox, see the post-build
  fixes). Sensitive: yes.
- T4: "Style" row in the ring editor (focus and drawing). Sensitive: no.
- T5: Draw the flyout and switch each ring between the two displays. Sensitive: yes.
- T6: Open the flyout at the tapped button and show the tooltip, with combat tests. Sensitive: yes.

| Shared file | Tasks |
|---|---|
| Sofabound/Sofabound.toc | T2, T4, T5, T6 |
| .luacheckrc | T2, T4, T6 |
| tests/wow_stubs.lua, tests/stubs_spec.lua | T2, T3, T4, T5, T6 |
| tests/static_spec.lua | T2, T4, T5, T6 |
| Sofabound/RingFlyout.lua, tests/ring_flyout_spec.lua | T5, T6 |
| Sofabound/Rings.lua, Sofabound/RingData.lua, tests/rings_spec.lua | T1 only |

Release: `/build-ticket`'s release step sets the version (0.8.4 → 0.9.0) and adds the CHANGELOG
entry, including AC18's version check. No task covers them, so the TOC edits below only add file
lines. The README waits for in-game approval.

## Design decisions (planner; the coder re-checks against the export)

### Secure code and the two displays
- **No task edits `Sofabound/Ring.lua`.** `Ring.New` already calls `RingDisplay.Attach`, and
  `SetSlices` calls `Layout` and `Update`, so the flyout plugs in through `RingDisplay`. If a coder
  finds that `Ring.lua` must change, stop and report it.
- T1 adds a test that pins a fingerprint (length plus a simple checksum) of every `Ring.*_SNIPPET`,
  taken from the unchanged code. This covers the "unchanged" part of AC9 for every later task.
- Each ring frame gets **two plain child frames**: today's overlay (`display.overlay`) and the
  flyout root (`display.flyout.root`). Both are made in `Attach`, whatever the ring's style, along
  with every texture, mask, font string and cooldown.
- `RingDisplay.SetStyle(ring, style)` shows one child and hides the other, out of combat only. The
  secure code still shows and hides only the parent, so only the chosen child gets
  `OnShow`/`OnHide`/`OnUpdate`. A hidden child must not read the stick or do any work.
- `ring.style` is the style **in use** (`"ring"` or `"flyout"`). Only Rings.lua sets it.
  `record.style` is the saved choice. The display and the page order use `ring.style`.
- The root's parent is the protected ring frame, but it is anchored to `UIParent`. No frame is
  anchored or parented to the root except its own unprotected children.

### Main setting and page order (T1)
- Rings.lua keeps a file-local `mainStyle`, the main style **in use**. It can differ from the saved
  value only while a change made in combat is waiting. `Rings.MainStyle()` returns it, and the
  editor uses it for the `Default (...)` text.
- `Init` reads the saved value, so a login in combat gets the latest one when `Init` runs.
- `Rings.StyleChanged()` is the Settings callback:
  - Do nothing until rings are ready.
  - In combat, only set `pendingStyle`.
  - Out of combat, clear `pendingStyle`. If the saved value equals `mainStyle`, stop.
  - Otherwise call `CloseAll()`, set `mainStyle`, apply the style to every ring with no
    `record.style`, rewrite the page order once, then call `ns.RingEditor.Refresh()` if it exists
    (looked up at call time).
  - This is not a ring edit, so it doesn't notify `Rings.OnChange`.
- `PLAYER_REGEN_ENABLED` runs this after the pending close and the on/off setting, and before the
  pending rebuilds.
- A local `ApplyStyle(ring)` sets `ring.style`, then calls `RingDisplay.SetStyle` if it exists.
  - **Every path that gives a ring a record calls it before the page order is written:**
    `CreateRing` and `MoveToID` (the new ring and the "put it back" branch).
  - `Ring.New` can return a retired ring whose old display is still set to Flyout, so never rely on
    the previous value. The same goes for a hidden ring that `ShowVisible` creates.
- One local function replaces every `ns.Ring.SetPageOrder(Rings.All())` call. It passes only rings
  whose `ring.style` is `"ring"`, in list order. `Ring.lua` still drops empty and retired rings. It
  also keeps the list it was given and rewrites from it in `SetSlices`, so passing `{}` (all
  flyouts) is correct and must not be skipped.
- `Rings.All()` still returns every ring.

### Finding the button (T2)
- The frames in the export match the spec: `MainActionBarFrame.xml:3,12` (the frame and `PageUnit`),
  `ActionBarTemplates.xml:600-693` (the four anchors, each with a `Bar`) and `:158-298` (`Left` and
  `Right`, each with `ActionButton1` to `4`). `PageUnit.lua:528` sets `activeBar`.
  `MainActionBarFrame.lua:717-718` sets `PUSHED` before the click.
- The reserved face buttons on the top bar have action 0 (`ActionBarButton.lua`, `CalculateAction`).
  Reject any `action` that isn't a plain positive integer before reading it.
- **Only `RingFlyoutButton.lua` names `GamepadMainActionBarFrame`, and it never returns a Blizzard
  frame.** It returns plain values only: `{ x, y, scale, shape }`, or nil. Other files never get a
  Blizzard frame to anchor, move or change.
- Guard the read of every field and method, and call methods under `pcall`. Check each value with
  `issecretvalue` **before** comparing it, testing its truth or using its type. A secret or invalid
  action, or one that can't be read, skips only that button.
  - If `GetButtonState` is secret or invalid, the button counts as not pushed.
  - If `activeBar` is missing, skip that rule.
  - If the chosen button's center or scale can't be used, return nil (screen center). Don't try the
    next button.
- `RingBarActions.HoldsRing(actionSlot, ringID)` is the one set of matching rules. It uses the
  existing `ReadSlot` and `RingIDFromMacroName`, and compares the ring ID exactly. It never treats
  `GetActionInfo`'s ID as a macro index unless `ReadSlot` already trusts it. The name comes first
  from `C_ActionBar.GetActionText`, as today. `RingBarActions.lua` loads after `Ring.lua`, so it is
  looked up at call time.
- Blizzard passes the button's raw `GetCenter()` values to `SetPoint`. We follow the spec and
  convert the scale instead:
  - In the pure module, convert the button's center and `UIParent`'s rectangle to the flyout's
    units, then subtract `UIParent`'s left and bottom.
  - The "screen" is `UIParent`'s rectangle, read with a guarded `UIParent:GetRect()`. Its top can be
    lowered for a notch (`UIParentUtil.lua:17`), so don't assume its height is the screen height.
  - If the rectangle can't be used, open at the screen center. `UIParent` isn't an action bar frame,
    so the spec's list of allowed bar reads doesn't limit this.
  - If the flyout is bigger than the screen on one axis, center it on that axis.
- Position and shape are worked out in the root's `OnShow`, with no state kept between openings.
  Hiding and showing the whole UI while a flyout is open also fires `OnShow`, so it places the
  flyout again. This is accepted, because it avoids reusing an old position if the ring was closed
  and reopened while the UI was hidden.

### Flyout art (T5)
- Blizzard's draw order: background, then empty slots, then the direction indicator (`BACKGROUND`
  sublevels 0, 1 and 2), then the entries and the center icon, with the arrow on top. The indicator
  must sit under the center icon, so the icons are on child frames and the arrow is on its own
  higher frame.
- Blizzard's rotations, with the slot's clockwise angle `a` from the top: `pi/2 - a` for the arrow
  and `pi - a` for the indicator. The indicator is 36 px wide and sits at the flyout's center. Use
  natural atlas sizes for the base, backdrops, frames, highlights and masks. Start the center icon
  at 36 px with the same frame and mask as an entry.
- Every child that needs its own mask gets one at creation: `CreateMaskTexture` plus
  `AddMaskTexture`, centered on the icon. Changing shape only changes existing atlases, swipe
  textures and points. It never creates anything, so it works in combat.
- For circular slots, Blizzard sets the cooldown swipe texture to
  `Interface\CharacterFrame\TempPortraitAlphaMask`. For square slots it passes nil. Do the same when
  the widget has `SetSwipeTexture`, so reopening as square clears the circular swipe.
- A set of art is complete when it has all five of its atlases (`-base`, `-slot-backdrop`,
  `-slot-normal`, `-slot-over-border` and `-slot-mask`) and the two shared ones (direction
  indicator and arrow). This said "six" before T5; the user confirmed the spec's five on
  2026-11-29. Check both sets once in `Attach`. The order is the requested set, then
  circular, then flat.
- The flat version shows a dark base, a faint box for each empty slot, a bright border around the
  selected entry, and a small marker in the aimed direction, gold for an entry and grey for an empty
  slot. It uses color textures only, with no masks (masks left over from the art version are removed
  or never added).
- The file header cites `Blizzard_GamepadActionBars` and "Blizzard's controller flyout". **It can't
  name that source file**: `tests/static_spec.lua` bans "radial" and "wheel" in every `Ring*.lua`
  file, comments included.

### Selection and tooltip (T5, T6)
- The flyout uses the same poll interval, `RingDisplay.ReadStick()` and
  `RingMath.PickSlice(x, y, RingMath.DEAD_ZONE)` as the ring. It keeps the **aimed slot** (1 to 8,
  or nil) separate from the **selected entry** (nil for an empty slot), because the indicator needs
  both. The entries still come from the button attributes that a tap uses (`display.entries`).
- `GameTooltip` belongs to the flyout while `GameTooltip:GetOwner()` is this flyout's root, as
  Blizzard checks it in `ActionButton.lua:655`. Read the owner under `pcall`. If it is secret or
  can't be read, it isn't ours.
- To show the tooltip: call `GameTooltip_SetDefaultAnchor(GameTooltip, root)`, then the entry's
  method. Success means the method returned **true**. `TooltipDataHandler.lua:241-307` returns false
  when there is no data and can return nil on an error. With no data, it also **hides the tooltip,
  which clears its owner**. So the name fallback sets the anchor again before `SetText` and `Show`.
- `SetText` accepts secret values from addon code (`SecretArguments = "AllowedWhenTainted"` in
  `FrameAPITooltipDocumentation.lua:120-127`). Pass a secret name as the only argument, under
  `pcall`. If it fails, hide the tooltip, but only if it's still ours. For a plain name, use
  `displayName` (with the spell's rank) if there is one, otherwise `name`.
- **Don't rebuild the tooltip on every display update**, because cooldown and bag events fire often.
  Keep a key of the selected entry's kind, ID, name, display name, mount spell ID and pet GUID. Turn
  every secret value into one fixed marker before comparing. Rebuild only when the selection or this
  key changes. Rebuild for a key change only if the tooltip is still ours. A new selection may take
  the tooltip again.

### Editor (T4)
- New file `RingEditorStyle.lua` (module `ns.RingEditorStyle`), listed in the TOC right after
  `RingEditorDrag.lua`. It uses `ns.RingEditorInternal` like the other editor files.
  `tests/ring_editor_split_spec.lua` pins the `ns.RingEditor` keys and frame names, so add no
  `ns.RingEditor` fields and no named frames.
- RingEditor.lua must add **no new top-level locals**, if possible. It is close to the spec 017
  chunk guard, which needs 20 spare. Put the headroom in the Record.
- **The window doesn't need to grow.** The eight ring tabs already set the 352 px height, and there
  are 66 px free under the panel buttons. Put a 26 px Style row where the buttons are now (y -260)
  and move the buttons down 36 px, to y -296 through -322. They stay above the bottom of the tab
  inset (-336).
  - The picker, Back button, confirm panel and footer positions, and the 352 and 388 window heights
    pinned in `tests/ring_editor_drag_spec.lua:1150`, stay as they are.
  - The drop area ends at about y -252, so it doesn't overlap the row.
  - The pickers, confirm panel and rename box already call `HideRightPanel`. Hide the row there.
- `RingEditorState` gets the area `"style"` and a field `styleColumn` (1 to 4, starting at 1).
  - Entering from slot `s` sets it to `s - 4`. Entering from button `b` sets it to `b`.
  - From the row, Down focuses button `styleColumn` and Up focuses slot `4 + styleColumn`. Both
    directions then match the spec, and turning back returns to where the player came from.
  - A mouse click on an arrow takes the column from the current focus: the slot's column, the
    button's number, or the stored value for anything else.
- Left and Right always return `{ name = "stepStyle", step = -1 or 1 }`. `ACTIONS.stepStyle` uses
  `RingData.StepStyle`. At an end, nothing is saved and no sound plays.
- The footer shows no A or X on the row (nil entries, as X is already missing from the tabs and the
  panel buttons), B = "Back", and the usual Y, LB and RB. `SetFooterPrompts` already accepts a nil
  first entry.
- Arrow clicks follow the editor's existing mouse rule. In browse mode, the click focuses the row
  and then steps. During a controller move, a click that isn't on a slot cancels the move first.
  They do nothing in other modes, while renaming, while hidden or in combat. The row is never a drop
  target. Clicking it with something on the cursor is a normal click, as on the panel buttons.
- "Default" comes from `ns.RingBarLayout.Text(_G, "DEFAULT", "Default")`. The export uses `DEFAULT`
  as an option label (`Blizzard_SettingsDefinitions_Frame/Mounts.lua:41`).
- Blizzard's `DropdownWithSteppersTemplate` (`SharedUIPanelTemplates.xml:1519-1543`) is the model
  for the look. Copy its look only. Inherit none of its templates, including the stepper button
  template and its parent.

### Notes from earlier tasks that still apply
- `tests/wow_stubs.lua` is close to Lua's 200-local limit (022 T3). Put each group of stub data in
  one local table or on `M`. Every stub cites the export file and line. Stubs for Blizzard frames
  are opt-in, and `wow.Reset()` clears them.
- Use `NewArt`, `SetArt` and `NewFocus` for editor art, and list atlas names with their export
  source in one constants block (013). RingEditor files must not name `HideUIPanel`, `ShowUIPanel`
  or `UIPanelWindows`.
- `EntryInfo.displayName` includes the spell's rank, and `name` doesn't (014). Don't use a macro
  slot's `actionID` to tell which macro it is (016).
- Use a truthiness test only on a value already known not to be secret (016 T4's open nit about
  `info.icon or ...`). `EntryInfo` already handles missing icons.
- 010's nit about duplicated placement code isn't part of this spec. Don't refactor the ring art.
- `gamepad-actionbar...` atlas names may appear only in `RingBarPicker.lua` (static check).
  `gamepad-flyout...` and `gamepad-largecursor` don't match that check.

### Existing assertions that will change
The spec requires these changes. Each Record lists the ones its task made. Change only the parts
listed, and report anything else that breaks.
- T1: the full saved-data check in `tests/tab_switch_spec.lua:1118` (adds `style = "ring"`), any
  check of the exact `rings` defaults in `tests/ring_data_spec.lua`, and any check in
  `tests/rings_spec.lua` that expects `SetPageOrder` to be passed exactly `Rings.All()`.
- T2, T4, T5 and T6: the Ring file count and its comment in `tests/static_spec.lua:228-230`
  (15 → 17 → 18 → 19 → 20).
- T3: positions and counts in `tests/settings_spec.lua` that include the new row.
- T4: the order check at `tests/ring_editor_spec.lua:121-123` (`RingEditorStyle.lua` goes between
  `RingEditorDrag.lua` and `Settings.lua`), and the slots ↔ buttons D-pad steps in
  `tests/ring_editor_state_spec.lua` and `tests/ring_editor_spec.lua` (they now pass through Style).
- T5: no Ring-style assertion in `tests/ring_display_spec.lua` changes. Only helpers that find the
  overlay by child position may change.

## T1: Add ring styles to the saved data, the Rings API and the page order
- Depends on: none (can run in parallel with T2)
- Files: Sofabound/RingData.lua (edit), Sofabound/Rings.lua (edit), tests/ring_data_spec.lua (edit),
  tests/rings_spec.lua (edit), tests/ring_spec.lua (edit: snippet fingerprints and paging cases
  only), tests/tab_switch_spec.lua (edit: the saved-data check)
- Do:
  1. First, add the snippet fingerprint test in `tests/ring_spec.lua` from the unchanged code
     (Design decisions). It covers `HIDE`, `CLOSE_ALL`, `CLOSE`, `STATE`, `PRE_CLICK`, `CLOSE_CLICK`
     and `PAGE`.
  2. RingData, with no WoW API calls:
     - Set the account default to `rings = { enabled = true, style = "ring" }`.
     - Add a cleanup for the account value: anything other than `"ring"` or `"flyout"` becomes
       `"ring"`. It keeps the same table. Run it in RingData's `OnInitialize`, before `Settings.lua`
       registers the page, and on its own, so it doesn't depend on `ns.charDB`.
     - Make `Normalize` remove a bad `style` from usable records only (including `"default"` and
       values of another type). Records with a bad or duplicate ID aren't touched.
     - Add helpers: a style validity check, `EffectiveStyle(own, main)`, and
       `StepStyle(own, step)`. Stepping goes nil (Default), `"ring"`, `"flyout"`. `StepStyle` must
       return whether it moved **separately** from the new value, because nil is a valid value.
       Give T4 a way to tell whether the previous or next step is available. Bad input never
       raises: a bad style counts as Default, and a bad step doesn't move.
     - Update the header.
  3. Rings: add `mainStyle`, `pendingStyle`, `Rings.MainStyle()`, `Rings.StyleChanged()`,
     `ApplyStyle` and the page-order function exactly as in Design decisions. Replace every
     `SetPageOrder(Rings.All())` call. Update `TurnOff` and `OnRegenEnabled`.
  4. Add `Rings.SetStyle(ring, style)` to the edit API. It returns `ok, message` like the others.
     - Use `RingRefusal` first. In combat, return exactly `false, Rings.COMBAT_TEXT`.
     - Reject any value that isn't nil, `"ring"` or `"flyout"`, with a message. Change nothing.
     - If the value is already saved, return true with no save, close or notification.
     - Otherwise, if the **effective** style changes, call `CloseAll()` first, whichever ring is
       open. Then save it (nil clears the field), apply it, rewrite the page order and notify
       `OnChange` once.
     - Don't rebuild the slices or touch the macro.
  5. Update the Rings header: the API list, the page order rule, and the in-combat rule.
- Acceptance:
  - AC1: with no saved styles, the main style is Ring and rings have no `style`. Other saved fields
    don't change. Bad account and character values are cleaned up as above, and a bad account value
    is fixed before `Settings.lua`'s `OnInitialize` runs. Loading twice gives the same result. Unit
    tests.
  - AC2: a test of all six main × ring style mixes. Stepping works both ways and stops at each end,
    and returning to Default saves nil (the field is gone).
  - AC6: valid, invalid, unchanged and combat cases for `SetStyle`, including one notification and a
    retired or unknown ring. Rename, add, remove, move, swap and clear keep the style. A deleted
    `"flyout"` ring whose ID and frames are reused starts on Default with `ring.style` reset. Also
    test a failed rename (the old ring's style comes back) and a hidden ring that appears after a
    delete.
  - AC7: out of combat, a main change closes the ring **before** styles or the page order change,
    then updates only rings on Default. In combat, the saved value changes but nothing in use does
    (styles, page order, open ring). When combat ends, the latest value is applied once, after one
    close. Changing it and changing it back in combat closes nothing. Rings with their own style
    never change. Also test login in combat, rings turned off, and rings unavailable.
  - AC8: the page order has only usable Ring-style rings, in list order, after every edit and style
    change. With Ring/Flyout/Ring rings, the real page buttons in the stub skip the middle ring.
    With an open flyout, LB and RB stay bound to the page buttons and change nothing. When every
    ring is a flyout, `page-count` is 0.
  - AC9 (part): the fingerprints match, and `git diff main -- Sofabound/Ring.lua` is empty.
  - AC18 (part): luacheck is clean. busted with the export has 0 failures and 0 pending.
- Tests: the cases above. Track the order of the close, `ApplyStyle` and page-order calls in the
  combat and main-change tests, rather than checking only the end result.
- Sensitive: yes (SavedVariables cleanup, combat lockdown, and the page order written to secure
  header attributes)
- Status: done
- Record:
  - Completed: 2026-11-29
  - Files: Sofabound/RingData.lua (edit), Sofabound/Rings.lua (edit), tests/ring_data_spec.lua
    (edit), tests/rings_spec.lua (edit), tests/ring_spec.lua (edit), tests/tab_switch_spec.lua (edit)
  - Review rounds: 2
    - Round 1: plain `pcall` hid errors from `RingDisplay.SetStyle` and `RingEditor.Refresh` (now
      `xpcall` with the error handler). The "never in combat" spy's assertions were swallowed, so it
      couldn't fail (it now logs first and is checked in `after_each`). The rename test didn't
      check style before slices (it now does). Long comment lines rewrapped.
    - Round 2: approved, no findings.
  - Coder model: opus (sensitive)
  - Security: PASS in both rounds (round 1 had two low notes, below; round 2 had no new findings)
  - Tests: 51 added (snippet fingerprints, style data and stepping, main-style changes, page order,
    `SetStyle`), 1 planned assertion updated; luacheck clean, busted 2699 passing, 0 pending
    (T1 alone on HEAD; 2772 with T2's uncommitted work)
  - Open nits: low: the fingerprints pin the snippet constants, not the code that is installed. Keep
    checking that `git diff main -- Sofabound/Ring.lua` is empty for T2-T6.
  - Unverified: AC24's paging and in-combat setting change, in game only. The tests use a spy for
    `RingDisplay.SetStyle`, which T5 adds.
  - Carry to T3/T4: `RingData.StepStyle(own, step)` returns `moved, style` (steps of -1 or 1 only).
    `RingData.CanStepStyle`, `IsValidStyle`, `EffectiveStyle`, `DEFAULT_STYLE` and `STYLE_NAMES`
    are available, as are `Rings.MainStyle()`, `Rings.StyleChanged()` and `Rings.SetStyle`.
  - Carry to T5: `ApplyStyle` sets `ring.style`, then calls `RingDisplay.SetStyle(ring, style)`
    under `xpcall`. It can repeat the same style, even while the ring is open, which must not
    disturb the display or selection. `SetStyle` should only switch frames built earlier, so a
    failure can't leave the display half switched. Choosing the saved style again doesn't retry.
    Test it directly.

## T2: Find the tapped action bar button and work out the flyout position
- Depends on: none (can run in parallel with T1)
- Files: Sofabound/RingFlyoutLayout.lua (new), Sofabound/RingFlyoutButton.lua (new),
  Sofabound/RingBarActions.lua (edit: `HoldsRing`, plus the comment in item 4 if needed),
  Sofabound/Sofabound.toc (edit: `RingFlyoutLayout.lua` after `RingBarLayout.lua`, and
  `RingFlyoutButton.lua` after `RingBarActions.lua`), .luacheckrc (edit:
  `GamepadMainActionBarFrame`), tests/wow_stubs.lua (edit), tests/stubs_spec.lua (edit),
  tests/ring_flyout_layout_spec.lua (new), tests/ring_flyout_button_spec.lua (new),
  tests/ring_bar_actions_spec.lua (edit), tests/static_spec.lua (edit)
- Do:
  1. `RingFlyoutLayout.lua` (`ns.RingFlyoutLayout`) is pure, with no WoW API calls or frames:
     - Choose from a list of matches in bar and button order, each with `pushed` and `active`
       flags. Keep the pushed ones if any, then those on the active bar if any, then take the
       first. An earlier rule narrows the list for the next one.
     - Convert the center from the button's scale to the flyout's, relative to `UIParent`'s bottom
       left, and keep the flyout (width and height passed in) inside `UIParent`'s rectangle.
       Scales must be positive, and every number must be real and finite (not NaN or infinity).
       Anything else returns nil. Callers pass only values that aren't secret.
  2. `RingBarActions.HoldsRing(actionSlot, ringID)` as in Design decisions. Share the existing
     helpers rather than copying them. It must not change what `SlotInfo`, `Place` or `Remove` do.
  3. `RingFlyoutButton.lua` (`ns.RingFlyoutButton`): `Find(ringID)` returns
     `{ x, y, scale, shape }` or nil, where `shape` is `"square"` or `"circular"`.
     - It checks the 32 buttons in the order Top, Left, Right, Bottom, then Left 1 to 4, then Right
       1 to 4, and uses the layout module to choose. A missing bar, side or button doesn't stop the
       search.
     - `activeButtonShape == "Square"` (not secret) means square. Anything else is circular.
     - It only reads the fields and calls the four methods the spec allows (`IsVisible`,
       `GetButtonState`, `GetCenter`, `GetEffectiveScale`). It creates no frames, sets no scripts
       and prints nothing. It returns new plain tables and never stores a Blizzard frame.
     - The header lists the rules, the export sources, and the bars it doesn't search.
  4. Static checks, each with tests of allowed and banned code:
     - `GamepadMainActionBarFrame` (whole name, comments included) may appear only in
       `RingFlyoutButton.lua`. Check every TOC file and the TOC itself.
     - In that file's code, ban hooks, script changes, `rawset`, `setmetatable`, frame creation,
       anchoring, parent, alpha, show, hide, attribute and state changes, and binding groups. Allow
       **only** the four methods above on frames. Ban writes to frame fields by any route,
       including aliases and `[...]`. Guard the mixin methods, including `GetActiveBar`. Ban
       returning or storing a frame where a text check can do so, and test the rest at runtime.
     - In every TOC file, ban the whole names `GamepadSpellFlyout` and `SpellFlyout`, and names that
       start with `GamepadFlyout` or `SpellFlyout` or end with `FlyoutMixin` or `FlyoutPopupMixin`.
       Our own `RingFlyout...` names and the existing `GetFlyoutInfo` / `C_Flyout` lookups must
       still pass. `RingBarActions.lua:220` cites `Shared/SpellFlyout.lua` in a comment. Reuse the
       existing `StripCommentPaths` helper for such file paths, or reword that comment. Don't allow
       the name in code.
     - Change the Ring file count from 15 to 17. Say in comments what each check matches.
  5. Stubs, checked against the export:
     - Add `GetCenter` and `GetRect` to frames. Tests set their values, and they return nothing when
       unset. Add `GetButtonState` / `SetButtonState` to buttons, starting at `"NORMAL"`. Check what
       is already there first.
     - Add an opt-in `wow.MakeGamepadActionBar()` with the exact frame paths, `activeBar`,
       `activeButtonShape` and `action`. The four reserved top-bar buttons have action 0. Its frames
       are protected, and it records every write, hook and mixin call, so tests can check there were
       none.
- Acceptance:
  - AC14 (finding part): tests for no match, one match and several. Cover pushed, active and bar
    order, a tie at each step, and pushed on a bar that isn't active. Hidden buttons, hidden bars
    and another ring's macro never match (including ring `1` against ring `10`). Cover a macro whose
    `GetActionInfo` ID is a spell or item ID, action 0, and each field or API missing, invalid,
    secret or raising. The result is nil or the right button, with no error and nothing printed.
  - AC15 (math part): tests at several button scales, flyout scales and `UIParent` scales,
    including a `UIParent` with a lowered top and one that doesn't start at 0, 0. Every edge and
    corner moves only as far as needed, and a point already inside doesn't move. A flyout bigger
    than the screen is centered.
  - AC16 (shape part): `Square` gives square. Circle, missing, invalid or secret gives circular.
  - AC17 (static and read-only parts): the static checks pass, with their tests. In simulated
    combat, `Find` makes no writes, hooks, mixin calls or blocked calls. Its result contains no
    frames.
  - AC18 (part): luacheck is clean. busted with the export has 0 failures and 0 pending. Existing
    `RingBarActions` assertions don't change.
- Tests: the cases above. Wrap only tests that compare stubs with the export in the existing
  export check. Pure logic and stub behaviour must also run without it.
- Sensitive: yes (reads Blizzard's protected action bar frames, including in combat)
- Status: done
- Record:
  - Completed: 2026-11-29
  - Files: Sofabound/RingFlyoutLayout.lua (new), Sofabound/RingFlyoutButton.lua (new),
    Sofabound/RingBarActions.lua (edit), Sofabound/Sofabound.toc (edit), .luacheckrc (edit),
    tests/ring_flyout_layout_spec.lua (new), tests/ring_flyout_button_spec.lua (new),
    tests/ring_bar_actions_spec.lua (edit), tests/static_spec.lua (edit), tests/wow_stubs.lua
    (edit), tests/stubs_spec.lua (edit), tests/ring_editor_spec.lua (edit: the TOC-order assertion
    only, a scope addition the plan missed)
  - Review rounds: 3. The addon code never changed after round 1; all fixes were to tests.
    - Round 1: the static check could be bypassed through `ns` and `RingFlyoutButton` (now exact
      top-level lines, plus a runtime test). Most secret-value tests passed with the guards removed
      (now use values that would otherwise be accepted). A flag test couldn't fail, and some comments
      claimed too much.
    - Round 2: code approved, with nits about carriage returns and joined lines. Security: `matches`
      could point to a Blizzard frame that the pinned line then writes to.
    - Round 3: all the code in the file is compared with an exact copy (`READER_COPY`), `matches` is
      pinned, and control characters are refused. Code approved and security passed.
  - Coder model: opus (sensitive; rounds 1-2), opus (round 3; fable unavailable). The Fable run failed
    at once (usage credits needed) and changed nothing, checked by checksum.
  - Security: PASS in round 3 (two medium static-check gaps fixed; none in the addon code)
  - Tests: layout, button, `HoldsRing`, static check and stub tests added. Changed assertions: the Ring
    file count (planned) and the TOC order (above). luacheck clean, busted 2785 passing, 0 pending
  - Open nits (comments in tests/static_spec.lua, plus one about line endings):
    - low: `:1056` says strings are the only way to name a frame's field, but `BarReaderUse` also
      allows a dot and a listed name (`unit.activeBar`)
    - `:1103-1104` says two writes to existing tables are left, but there are three (`Find`'s
      definition too)
    - `:1272` should mention both checks
    - A checkout with CRLF line endings fails as "control character". Set LF for the file rather
      than relaxing the check.
  - Unverified: in game only (AC19, AC20, AC22, AC25): no taint from the reads, whether values are
    secret in combat, and whether `PUSHED` is still set in the flyout's `OnShow`. The tests mark
    ordinary values as secret, so they can't reproduce client errors.
  - Carry to all later tasks: any code change to `RingFlyoutButton.lua` must also be made in
    `READER_COPY` and reviewed against spec 023. If both are edited, human review is the real
    protection.
  - Carry to T6: `RingFlyoutButton.Find(ringID)` returns `{ x, y, scale, shape }` or nil, and can be
    passed to `RingFlyoutLayout.Position(button, parent, flyout)` as `button`. That returns the
    flyout's center as x, y from `UIParent`'s BOTTOMLEFT, in the flyout's units, or nil. In tests, use
    `wow.MakeGamepadActionBar()` and `wow.GamepadActionBarProblems()`.

## T3: Add the "Ring style" dropdown to the options page
> Replaced on 2026-11-30: see "Post-build fixes" at the end. The rest of T3 is kept as a record
> of what was first built.
- Depends on: T1 (and T2 finished, because both edit the stub files)
- Files: Sofabound/Settings.lua (edit), tests/settings_spec.lua (edit), tests/wow_stubs.lua (edit:
  opt-in dropdown and text container APIs), tests/stubs_spec.lua (edit)
- Do:
  1. Add a "Ring style" string setting with the variable `SOFABOUND_RINGS_STYLE`. It is bound to the
     existing `SofaboundDB.rings` table (key `style`), with the default `"ring"`. Use the spec's
     exact name, options and tooltip.
  2. Put it right after the rings checkbox and before the "Edit rings" button row, with no parent
     control.
     - Keep `RegisterBoolean` as it is. Share its argument and returned-setting checks if that's
       clearer, but keep them as strict. Also check that the saved value is `"ring"` or `"flyout"`
       and that `Settings.VarType.String == "string"`.
     - The options callback builds a new container with `Settings.CreateControlTextContainer()`,
       adds Ring then Flyout, and returns `GetData()`. Never pass a function to
       `RegisterAddOnSetting`.
  3. **Check the dropdown APIs before registering the setting.** `CreateDropdown`,
     `CreateControlTextContainer` and `VarType.String` must exist, and building the options once
     must work. If not, leave out only this row: the checkbox, the "Edit rings" button and the rest
     of the page stay. Also leave it out if `Rings.StyleChanged` is missing.
     - If a check on the registered setting or on the returned dropdown control fails, the page
       isn't registered. That is the file's existing rule.
  4. Set the callback with the others, after everything is registered. It only calls
     `ns.Rings.StyleChanged()`. Keep `RegisterAddOnCategory` last. Update the header.
  5. Stubs, checked against `Blizzard_Settings.lua:174,261,374-414` and
     `SettingsControlTextContainerMixin`: add `CreateDropdown(category, setting, options, tooltip)`
     and `CreateControlTextContainer()` with `Add(value, label)` and `GetData()`. The category's
     layout gets the dropdown. Tests can remove each API.
- Acceptance:
  - AC3: tests check the name, variable, order, option order and values, tooltip, default, string
    type, the same `rings` table, and no parent. Changing the value saves the string and calls only
    `Rings.StyleChanged`. Turning rings off doesn't grey the row. With each API missing or failing
    in turn, only this row is left out.
  - AC1 (Settings part): with a bad saved style (wrong type or unknown string), the value is cleaned
    up first and the whole page registers.
  - AC7 (Settings part): through the real setting, changing it in combat, changing it again and
    ending combat applies only the last value. Changing it back closes nothing.
  - Failed argument or returned-setting checks still leave the page unregistered without an error.
    All existing Settings tests pass with only the listed changes.
  - AC18 (part): luacheck is clean. busted with the export has 0 failures and 0 pending.
  - AC23 (manual): D-pad left and right on the row, opening its list with A, the mouse, `/reload`,
    and closing Options with Escape, with no blocked-action messages.
- Tests: the cases above, plus tests for the new stubs.
- Sensitive: yes (changes Blizzard's Options UI, and the setting is saved and can change in combat)
- Status: done
- Record:
  - Completed: 2026-11-29
  - Files: Sofabound/Settings.lua (edit), tests/settings_spec.lua (edit), tests/wow_stubs.lua (edit),
    tests/stubs_spec.lua (edit)
  - Review rounds: 2
    - Round 1: the addon code was approved. The new row hid a missing returned-setting check on the
      boolean settings, and the missing-callback test couldn't fail for its stated reason. Both
      tests now count calls outside `pcall`.
    - Round 2: approved, no findings. Only tests/settings_spec.lua changed (checked by checksum), so
      the security pass still applies.
  - Coder model: opus (sensitive)
  - Security: PASS in round 1 (one low, unconfirmed in-game risk, below; no code change needed)
  - Tests: 55 added (50 settings, 5 stubs). Settings row, variable and argument assertions updated
    for the new row. luacheck clean, busted 2840 passing, 0 pending
  - Open nits: none
  - Decision: if `CreateDropdown` raises, only the row is left out, and the registered setting keeps
    its callback. If it returns the wrong thing, the page isn't registered. Both reviewers
    accepted this.
  - Unverified: AC23 and AC24, in game. **Release gate (low, unconfirmed):** opening the dropdown list
    in gamepad mode (A, Y or the mouse) may taint Blizzard's frame-focus state
    (`FrameControlsManager.lua` `SuspendFrame` / `UnsuspendFrame`, reached through
    `MenuProxy.OnShow`). D-pad left/right doesn't use that path. Taint comes from reading the
    export only, so the stubs can't show it. An empty or missing taint.log proves nothing.
  - Carry to the test plan (AC23, AC24). Don't release until these pass:
    1. Out of combat in gamepad mode, open the list with A, close it with B, reopen it and pick an
       option. Repeat with Y and with the mouse. Focus returns to the row, and D-pad left/right
       still works.
    2. Without `/reload`, close Options with Escape. Then open a Blizzard confirmation popup (and
       cancel it), the gamepad radial menu, the bags and character window (including a context
       menu), and a Blizzard Options dropdown.
    3. Still without `/reload`, enter combat and use the action bars, bar paging, the radial menu
       and Escape.
    4. If Options opens in combat, test the steppers and the list separately there. Record any
       "Interface action failed" message.
    5. `/reload`, then repeat steps 2 and 3 using only the steppers, to tell whether opening the
       list is the cause.
    If opening the list causes a blocked action or breaks focus, stop and ask the user whether to
    keep this control. Don't work around it in Blizzard's code.

## T4: Add the "Style" row to the ring editor
- Depends on: T1 (and T3 finished, because both edit the stub files)
- Files: Sofabound/RingEditorState.lua (edit), Sofabound/RingEditorStyle.lua (new),
  Sofabound/RingEditor.lua (edit: short calls to the new file, layout, header),
  Sofabound/Sofabound.toc (edit), .luacheckrc (edit: `PlaySound`, `SOUNDKIT`, if missing),
  tests/ring_editor_state_spec.lua (edit), tests/ring_editor_spec.lua (edit: D-pad steps and TOC
  order), tests/ring_editor_style_spec.lua (new), tests/ring_editor_drag_spec.lua (edit: add Style
  row cases only), tests/wow_stubs.lua (edit), tests/stubs_spec.lua (edit),
  tests/static_spec.lua (edit: Ring file count 17 → 18 and the template check)
- Do:
  1. Add the `"style"` area, `styleColumn` and the prompts to RingEditorState, as in Design
     decisions.
     - Left and Right never leave the row. B returns to the selected ring's tab. A and X do nothing.
       Y opens the slot picker and returns to Style afterwards. LB and RB change the ring and keep
       the focus on Style.
     - With no ring selected, focus goes to the tabs, through the existing `Clamp`.
     - Move mode keeps its existing two-row grid and can't reach the row.
     - Add a function for mouse focus that sets `styleColumn`. Update the header.
  2. Build the row in RingEditorStyle: the "Style" label, the back arrow, the value box and the next
     arrow. They are plain, unnamed Sofabound frames made when the window is created.
     - Use the atlases from the spec, with their disabled versions, and `search-highlight` for
       focus, as on the other row-shaped controls. A disabled arrow looks disabled and gets no
       click.
     - The value box is wide enough for `Default (Flyout)` in the font used, so nothing is cut off
       (check the width). It never takes mouse clicks and has no pop-up list.
     - Check each atlas. If one is missing, use the flat version for the whole row: a flat box and
       `<` and `>` arrows, with clear disabled and focused looks. Never raise an error.
     - Use Default / Ring / Flyout for the options and `Default (Ring)` or `Default (Flyout)` for
       the current default value (`Rings.MainStyle()`).
  3. Add `stepStyle` to `Internal.ACTIONS`. It calls `RingData.StepStyle`, then `Rings.SetStyle` for
     the selected ring. A refused change prints its message. After a successful change, it plays
     `SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON` with `PlaySound`. Look up both at call time and guard
     the call.
  4. Wire it into RingEditor: create the row, draw it in the normal ring view, hide it in
     `HideRightPanel`, route mouse clicks, and add it to `GetWidgets()`. Move the panel buttons down
     and leave the other layout values alone. A main-style change already calls
     `RingEditor.Refresh()`. Update the headers of the editor files that list who uses
     `ns.RingEditorInternal`.
  5. Add a static check (with tests) that no editor file names `DropdownWithSteppers`,
     `SteppersIncrement`, `SteppersDecrement`, `WowStyle1Dropdown` or `WowStyle2`. Comments may
     describe the rule without using the names.
  6. Stubs: `PlaySound` and `SOUNDKIT`, recording the sounds played. Check against the export and
     reset them between tests.
- Acceptance:
  - AC4: tests run every bottom-row slot and every panel button, in both directions and turning
    back on the row. Left and Right at both ends never leave the row. A and X return no action.
    Tests also cover B, Y (and back), LB and RB, no rings, a deleted ring, and move mode. The real
    keys in the editor give the same results.
  - AC5: arrow clicks focus the row and step the value. The end arrow looks disabled and does
    nothing. The Default text follows the main setting while the editor is open, including after
    switching rings. The row is hidden and can't be clicked in both pickers, the replace
    confirmation, the Clear and Delete confirmations, and the rename box. It is also hidden with no
    rings, and shown again after each of these closes.
  - AC6 (editor part): each step calls `Rings.SetStyle` once with the right value (nil for Default),
    saves it at once, and plays one sound. A refused step or a step past an end plays none. A
    missing sound API raises nothing. A direct arrow click in combat does nothing.
  - AC16 (editor part): with each atlas missing in turn, and with all of them missing, the flat row
    works, shows its disabled and focused states, and raises nothing.
  - Other: no new bindings, named frames or `ns.RingEditor` keys. A slice dropped on the row changes
    nothing. The row doesn't overlap the drop area. Picker, Back, confirm panel, footer and
    window-size checks pass unchanged, and so does the chunk guard.
  - AC18 (part): luacheck is clean. busted with the export has 0 failures and 0 pending.
  - AC23 (manual): the look of the arrows and box, text that isn't cut off, the D-pad steps, the
    mouse, and `/reload`.
- Tests: the cases above. Put drawing and mouse tests in the new test file.
- Sensitive: no (uses Sofabound's own unprotected frames and existing bindings, and the Rings edit
  API checks for combat)
- Status: done
- Record:
  - Completed: 2026-11-29
  - Files: Sofabound/RingEditorStyle.lua (new), Sofabound/RingEditorState.lua (edit),
    Sofabound/RingEditor.lua (edit), Sofabound/Sofabound.toc (edit), .luacheckrc (edit),
    Sofabound/RingEditorAddPicker.lua and Sofabound/RingEditorPlace.lua (edit: header comments only,
    as Do item 4 asks), tests/ring_editor_style_spec.lua (new), tests/ring_editor_state_spec.lua
    (edit), tests/ring_editor_spec.lua (edit), tests/ring_editor_drag_spec.lua (edit),
    tests/static_spec.lua (edit), tests/wow_stubs.lua (edit), tests/stubs_spec.lua (edit)
  - Review rounds: 2
    - Round 1: the arrows didn't have Blizzard's hover and pressed looks, which the spec's Art table
      asks for. The value box was narrower than Blizzard's, so translated text could be cut off. The
      extra Down meant the full-session binding test no longer opened the Delete confirmation but
      still passed. Four nits. All fixed.
    - Round 2: approved, with three optional nits (below).
  - Coder model: sonnet
  - Security: not needed (`Sensitive: no`; the code reviewer found nothing that needs a review)
  - Tests: style row, state, drag, static check and stub tests added. The planned assertions were
    updated (TOC order, the extra Down, the focus state's shape, the Ring file count).
    The full-session test now checks the Delete confirmation. luacheck clean, busted 2929 passing,
    0 pending
  - Open nits:
    - tests/ring_editor_style_spec.lua, "hiding the row clears the state even if the client never
      runs the arrows' OnHide": only the next arrow is checked. Check the back arrow too.
    - RingEditorStyle.lua:34-36: wrong `ButtonStateBehavior.lua` references. The offset code is at
      59-92 (it also clears offsets on disable, `:110`), and the enabled checks are at 41-92.
    - RingEditorStyle.lua:78-79: the comment says translated text isn't cut off, but that's
      unconfirmed.
    - Existing, not from T4: tests/ring_editor_spec.lua:2823 (2817 before T4; check the current line)
      presses `PADUUP`, which isn't a real key.
  - Unverified: AC23, in game: the arrows' hover and pressed looks (including dragging off while
    pressed, and a click that reaches an end), the text fit (in another language if possible), the
    D-pad steps and `/reload`
  - Carry to T5/T6: tests/wow_stubs.lua has room for only 2 more top-level locals, so put new stub
    data on `M` or in existing tables. The Ring file count is now 18.

## T5: Draw the flyout and switch rings between the two displays
- Depends on: T1 (and T4 finished, because both edit the TOC, stub and static files)
- Files: Sofabound/RingFlyout.lua (new), Sofabound/RingDisplay.lua (edit: shared drawing code and
  the style switch), Sofabound/Sofabound.toc (edit: `RingFlyout.lua` after `RingDisplay.lua`, before
  `Ring.lua`), tests/ring_flyout_spec.lua (new), tests/ring_display_spec.lua (edit: style-switch
  cases), tests/ring_spec.lua (edit: pick cases for both styles), tests/wow_stubs.lua (edit: only
  missing widget methods, such as `Cooldown:SetSwipeTexture`), tests/stubs_spec.lua (edit, only if
  stubs change), tests/static_spec.lua (edit)
- Do:
  1. RingFlyout (`ns.RingFlyout`): build the whole flyout in `Attach`, whatever the style.
     - The root is a plain 200×200 child of the ring frame with the mouse off. Anchor it to the
       center of `UIParent` for now. T6 places it at the button.
     - Add a background, eight empty-slot textures and eight entries (icon, mask, frame, highlight,
       cooldown and count), all at fixed positions. Also add a center icon, the direction indicator
       and the arrow, on top. No labels or title.
     - Use the art, fallback, sizes and layers from Design decisions. Keep all flyout atlas names in
       one `ART` table. `SetShape(ring, shape)` picks the art set and changes the existing widgets
       only, so it is safe in combat.
  2. In RingDisplay, share the data and drawing code for counts, cooldowns, greying and icons, so
     both styles use the same rules. Don't copy the code.
     - `Attach` also builds the flyout. `Layout` updates the entries in both displays, out of combat
       only. `Update` reads the entry data once and draws the display in use, plus the center icon
       for a flyout.
     - The center icon is `Rings.WantedIcon(ring.record)`, looked up at call time. It never reads or
       changes the macro. If it isn't available, show the question mark.
     - A secret count is passed to the font string but never compared, as today. Entry changes,
       ring reuse and renames must also update the flyout, even while it isn't in use.
     - `SetStyle` shows the right child, out of combat only. It clears the old selection, so nothing
       carries over when a retired ring is reused. If the flyout can't be built or its module is
       missing, a Flyout ring uses the Ring display and still opens.
     - Ring style keeps its current frames, art, labels, title and timing. Update its header.
  3. Add the selection. On show, clear it, draw the latest data, and check the stick on the first
     update. Then check at `RingDisplay.HIGHLIGHT_POLL`:
     - entry: its highlight, the arrow (at the spec's offset for its shape and direction) and the
       colored indicator;
     - empty slot: the greyed indicator only;
     - centered or no readable stick: none.

     Clear all of these on hide. Keep a place for T6's tooltip to be told when the selection
     changes, the data updates or the flyout hides. It must do nothing if the tooltip module is
     missing.
  4. Static checks, with tests: `gamepad-flyout` and `gamepad-largecursor` names appear only in
     RingFlyout's `ART` table. `RingFlyout.lua` inherits no action button, flyout or gamepad
     template or mixin (`CooldownFrameTemplate` is the only template it uses). It never sets
     attributes or makes secure-handler or binding calls. Change the Ring file count from 18 to 19.
- Acceptance:
  - AC9: in both styles, each of the eight directions uses the same entry. A centered stick, a
    missing stick and an empty slot use nothing. Each test opens and taps through the real ring
    button in the stub, in and out of combat. Include item, spell, mount, toy and pet entries. The
    snippet fingerprints pass and `git diff main -- Sofabound/Ring.lua` is empty.
  - AC10: the flyout shows the right icons, counts (including secret), cooldowns, greyed entries,
    empty slots (0, 1 and 8 entries) and center icon (by slot 1, and the question mark fallback).
    It has no labels or title. Open flyouts redraw after the existing update events. All Ring-style
    look tests pass unchanged. Switching each way, including through `Rings.SetStyle` and the main
    setting, shows only one display. Only the one in use reads the stick.
  - AC11: every direction, an empty slot, the dead zone, and a controller that disconnects. Each
    direction checks the highlight, arrow position and rotation, and indicator rotation and color,
    for both shapes. For every entry direction, the highlighted entry matches the one the ring
    button uses.
  - AC16 (flyout part): square and circular art, square → circular, and circular → flat, with each
    atlas missing in turn. Switching shapes back and forth leaves no wrong atlas, mask or cooldown
    swipe behind. In flat art, the entries, selection and empty slots look different. The ring
    always opens, with no errors. Test a missing `RingFlyout` module too.
  - AC17 (part): in simulated combat, showing, updating, aiming, changing shape and hiding create no
    frames or textures, set no attributes and cause no blocked calls.
  - AC18 (part): luacheck is clean. busted with the export has 0 failures and 0 pending.
  - AC21 (manual): the art and size beside a real Blizzard flyout, if the character has one.
- Tests: the cases above. Check which frames exist before and after the combat steps, and check the
  blocked-call list.
- Sensitive: yes (adds art to the protected ring frame that changes in combat)
- Status: done
- Record:
  - Completed: 2026-11-30
  - Files: Sofabound/RingFlyout.lua (new), Sofabound/RingDisplay.lua (edit), Sofabound/Sofabound.toc
    (edit), Sofabound/Rings.lua (edit: one line in `EntryIcon`, a scope addition: check `IsSecret`
    before nil), tests/ring_flyout_spec.lua (new), tests/ring_display_spec.lua (edit),
    tests/ring_spec.lua (edit), tests/rings_spec.lua (edit: tests for that line, part of the same
    scope addition), tests/static_spec.lua (edit), tests/stubs_spec.lua (edit), tests/wow_stubs.lua
    (edit; also an approved scope addition: the `SetAtlas` stub records its wrap modes)
  - Review rounds: 2. Before any code, the coder found that the plan and spec disagreed on the size
    of an art set. The user chose the spec's five per shape plus two shared, and the plan was fixed.
    - Round 1: no blockers. Names, mount values, the spell's subtext and the center icon's lookup
      were compared with nil before the secret check (also security L1), and no test caught a
      missing `IsMissing`. Both fixed. The coder also fixed the same order for `IsSpellKnown` and
      `IsSpellUsable`. Rollback order test and comment fixes added (including security L2).
    - Round 2: approved, with optional nits (below).
  - Coder model: opus (sensitive). The usage limit stopped it before any edits, then it continued.
  - Security: PASS in both rounds. Round 1 had three low findings: L1 fixed, L2 now in a comment, L3
    carried to T6. Round 2 had one low finding in older editor code (below).
  - Tests: 144 added (127 in round 1, 17 in round 2). The only existing assertion changed was the
    planned Ring file count (18 to 19). luacheck clean, busted 3073 passing, 0 pending
  - Open nits:
    - Nothing tests that `RingFlyout.UpdateSelection` skips redrawing when nothing has changed.
      Count `arrow.SetPoint` calls over a few polls with the stick held still; expect zero.
    - low, older code, editor only: `RingEditor.lua:466` (`info.displayName or info.name`) and
      `RingEditorDrag.lua:406` (`info and info.icon or nil`) test values that could be secret.
    - low: the `RingFlyout.lua` static check has the gaps its comment lists. The file uses none of
      those forms. Check for them when reviewing any change to it.
    - low: if a `SetStyle` step fails and undoing it fails too, both displays or neither can be left
      shown. Opening the ring again, or choosing the recorded style, doesn't fix it. Only the art is
      affected, never the secure pick. Both reviewers accepted this, with no repair step.
  - Unverified: AC20, AC21 and AC25, in game. The stubs can't show taint or real secret values. Also
    check the mask edges (`CLAMPTOBLACKADDITIVE`), the swipe's shape and color (circular, square and
    circular again), the count's position, the indicator's width, and the flat version's look.
  - Carry to the test plan (security review):
    - AC20, in combat: open flyouts at several buttons and at the screen center, **moving between
      buttons in the same fight**. Check aiming, both shapes, using an item and a spell, closing with
      B and with a centered tap, opening one flyout over another, and Ring and Flyout rings together.
      Cooldowns, counts and greying update while it's open. The camera stays still and doesn't jump.
      Watch for "secret value" errors with spells while cooldowns update. Don't rely on taint.log. If
      the move is blocked, stop and ask the user.
    - AC25: also check Escape, item and spell tooltips, and every way of closing a flyout.
  - Carry to T6:
    - Place the root at the start of `OnShow(ring)` in RingFlyout.lua, before `Clear` and `Update`,
      then call `RingFlyout.SetShape(ring, shape)`. Protect both and report any error, so `Clear` and
      `Update` still run. Move only the root: `ClearAllPoints` and `SetPoint`, anchored to `UIParent`
      by numbers. Don't change its parent, level or strata.
    - `TellTooltip` calls `ns.RingFlyoutTooltip`: `SelectionChanged(root, info)`,
      `DataUpdated(root, info)` and `Hidden(root)`. The file header says when. Treat every
      `SelectionChanged` with info as a new selection, even with the same key. A nil `info` can also
      mean the entry couldn't be read. `DataUpdated` comes after every display update, so T6's key
      is what prevents rebuilds.
    - **L3:** always tell the tooltip when the flyout hides, even if clearing the selection raises,
      and report that error. Test it with a drawing error.
    - `info` is shared with the display, so don't change it. Its name, display name and icon can be
      secret (even a secret nil). Check `issecretvalue` before any nil, true/false or other
      comparison, including when choosing `displayName` or `name`. `RingDisplay.IsSecret` is shared;
      `IsMissing` and `ValueOr` are local.
    - Check in the export that nothing protected is anchored or parented to the tooltip.
    - tests/wow_stubs.lua still has room for only 2 more top-level locals. The Ring file count is
      now 19.

## T6: Open the flyout at the tapped button and show the entry's tooltip
- Depends on: T2, T5
- Files: Sofabound/RingFlyout.lua (edit: placement, tooltip calls and header),
  Sofabound/RingFlyoutTooltip.lua (new), Sofabound/Sofabound.toc (edit: `RingFlyoutTooltip.lua`
  before `RingFlyout.lua`), .luacheckrc (edit: `GameTooltip`, `GameTooltip_SetDefaultAnchor`),
  tests/ring_flyout_spec.lua (edit), tests/ring_flyout_tooltip_spec.lua (new),
  tests/wow_stubs.lua (edit: opt-in `GameTooltip`), tests/stubs_spec.lua (edit),
  tests/static_spec.lua (edit)
- Do:
  1. In the root's `OnShow`, before drawing, call `RingFlyoutButton.Find(ring.id)` (looked up at
     call time, under `pcall`). Use the layout module to convert the result and keep it on screen,
     with guarded readings of the root's scale and size and of `UIParent`'s scale and `GetRect()`.
     - Set the matching shape and anchor **only the root**: its `CENTER` to `UIParent`'s
       `BOTTOMLEFT`. Don't move its children separately.
     - For any failure, use the center of the screen **and the circular shape**, even if the search
       found a square button. Print nothing.
     - Place it once per `OnShow`, never from `OnUpdate`, events or selection changes. Never anchor
       it to a Blizzard frame or move the ring frame.
  2. RingFlyoutTooltip (`ns.RingFlyoutTooltip`) shows, updates and hides the tooltip with the
     ownership, fallback and key rules in Design decisions. Use the spec's calls exactly, including
     `SetSpellByID(id, false, true)`. Don't read or change the `UberTooltips` setting.
     - The mount call uses `info.spellID` (not the mount ID), the pet call `info.guid` and the toy
       call its item ID. If an ID or GUID is missing, skip the call and show the name.
     - Look up `GameTooltip`, the anchor function and every method at call time, and guard them. A
       missing method or API, a raise, or any result other than true uses the fallback. If that
       fails too, no tooltip of ours is left on screen.
     - Use only public tooltip methods. Don't hook it, set scripts on it, replace methods or write
       fields on it.
  3. Connect it: a selected entry shows its tooltip, an empty slot or no selection hides it, and
     display updates check the key. The root's `OnHide` hides it, whatever closed the flyout, and
     only while it's still ours. Clear our record of the tooltip even if it isn't ours. Ring style
     never uses the tooltip.
  4. Add a stub `GameTooltip` that follows the export: `SetOwner`, `GetOwner`, `SetText`, `Show`,
     `Hide` (which clears the owner) and the five entry methods. Each can succeed, return false
     (which hides it, as on the client), return nil, raise or be missing. `SetText` can accept or
     refuse a secret. Add `GameTooltip_SetDefaultAnchor`. Record the calls, and make them watch for
     hooks, script changes and field writes by addon code. Check them against the export.
  5. Static checks, with tests: `GameTooltip` in code appears only in `RingFlyoutTooltip.lua`,
     except for the existing type check in `Rings.lua`. Hooks, `SetScript`, `rawset` and writes to
     tooltip fields are banned in that file. `RingFlyout.lua` anchors the root only to `UIParent`.
     Change the Ring file count from 19 to 20.
  6. In the headers, list the manual checks for AC19 to AC25. If moving the root is blocked in game
     (AC20), stop and ask the user. Don't change the secure code or the position.
- Acceptance:
  - AC12: each entry type makes its exact call with the right ID, whatever `UberTooltips` is set to.
    For each type, the name shows when the method is missing, raises or returns false or nil, and
    when the mount or pet ID isn't known. After a failed call hides the tooltip, the name is shown
    with the anchor set again. Plain and secret names work, with the secret one both accepted and
    refused, and nothing raises. Repeated stick checks and unrelated cooldown or bag events rebuild
    nothing. Loaded item names, spell ranks, mount IDs and pet GUIDs rebuild it once each.
  - AC13: the tooltip hides when aiming at an empty slot or the dead zone, when the stick is lost,
    and for every way of closing: use, B, a window, a cinematic, death or another block, rings
    turned off, a style change, opening another ring, an edit, a rename and a delete. If something
    else takes or hides the tooltip, data updates don't take it back, and closing doesn't hide it.
    A new selection can take it. If the owner is missing, secret or can't be read, the tooltip isn't
    touched. With the tooltip shown, `Rings.IsWindowOpen()` is false, and the flyout stays open
    through a window check. Ring style makes no tooltip calls.
  - AC14: through a real open, each fallback opens the flyout at the screen center with circular
    art, with no error or message. That covers each T2 failure, a raising search, and an unusable
    root or `UIParent` reading. A hidden button or another ring's macro doesn't move the flyout.
  - AC15: through a real open at different button and UI scales, and at every edge and corner. The
    center icon and the slots move together. While the flyout is open, moving, hiding or scaling the
    button, and changing pages or the active bar, doesn't move the flyout. The next opening uses the
    new position.
  - AC16 (shape part): opening at a square button, then a circular one, then the screen center sets
    the right shape each time.
  - AC17: in simulated combat, open at a button, aim, update, close, and open another ring, for
    flyout → flyout and between styles. Count the frames, textures and masks before and after, and
    check the blocked calls, attributes and points. Only unprotected art moves or changes. The
    protected ring frame's point doesn't change, and insecure code creates nothing, writes no
    attributes and makes no protected calls. The action bar stub records no writes, hooks or mixin
    calls. All static checks pass.
  - AC9 and AC11 (regression): the T5 pick and highlight tests also pass with a moved flyout. The
    snippet fingerprints pass and `git diff main -- Sofabound/Ring.lua` is empty.
  - AC18: luacheck is clean. busted with the export has 0 failures and **0 pending**. The release
    step then sets the TOC version to 0.9.0.
  - AC19 to AC22, AC24 and AC25 (manual): for the test plan. They cover every bar position, scale
    and shape, combat, tooltips, duplicate macros, paging, and Blizzard's UI afterwards.
- Tests: the cases above. Put the tooltip rules in the new test file. Put real-open, placement and
  combat tests in `tests/ring_flyout_spec.lua`.
- Sensitive: yes (moves art on a protected frame in combat, uses Blizzard bar data, and drives the
  shared `GameTooltip`)
- Status: done
- Record:
  - Completed: 2026-11-30
  - Files: Sofabound/RingFlyoutTooltip.lua (new), Sofabound/RingFlyout.lua (edit),
    Sofabound/Sofabound.toc (edit), .luacheckrc (edit), tests/ring_flyout_tooltip_spec.lua (new),
    tests/ring_flyout_spec.lua (edit), tests/wow_stubs.lua (edit), tests/stubs_spec.lua (edit),
    tests/static_spec.lua (edit)
  - Review rounds: 3
    - Round 1: code approved, with nits. Security found a medium problem (M1): other code can run
      during a tooltip call, so the flyout could take back another owner's tooltip or leave its own
      up after closing. Now each selection has a token, ownership is rechecked after calls, and calls
      made during a call wait until it ends (at most five rounds). Also fixed: a stale tooltip after
      an unreadable owner, two static-check gaps, and a test comment.
    - Round 2: code approved and security passed. Both found that a selection left waiting could
      later take back the tooltip (AC13), and recommended one line (`handled = selected`). It was
      added, with tests, stricter case counts and corrected comments.
    - Round 3: only those changes were checked. Code approved and security passed. It isn't counted
      as a failed round, because round 2 had no blocking findings. The same Opus coder made the fix.
  - Coder model: opus (sensitive) in every round. Usage limits stopped the round 3 fix twice, and the
    same coder continued each time.
  - Security: FAIL in round 1 (M1), then PASS in rounds 2 and 3. The low findings were fixed or
    accepted (below). No taint, protected-frame or secret-value problem found across T1-T6.
  - Tests: 210 added (160, then 38, then 12). Changed assertions: the planned Ring file count (19 to
    20) and, in ring_flyout_spec.lua, the load order and the T5 combat test (two root moves per
    open). Three groups there now set the shape after opening. luacheck clean, busted 3283 passing,
    0 pending
  - Open nits:
    - RingFlyoutTooltip.lua:43 and :100 (comments): if a selection is made inside a final Hide that
      works, nothing is shown, not old content, and only the next new selection draws. Suggested
      wording: "Otherwise it waits for the next new selection. Until it's drawn, old content can
      stay up, or nothing may be shown."
    - low, accepted: `anchoredRoot` can lose track of the real owner if an owner read fails once and
      the anchor call fails, which can leave a tooltip up (listed in the header). Its other limits
      are accepted too.
    - low: the static checks read text, so they miss some forms (listed in their comments). One isn't
      listed: `FlyoutRootUse` allows `MoveTo(ring.frame, 1, 2)`. The code uses none of them.
    - low, unconfirmed: Blizzard's narration may raise an error on a secret name (check in game).
  - Unverified: AC19-AC25, in game. The stubs can't show taint, real secret values or how the client
    runs tooltip hooks. AC20's move in combat decides whether the design works. **If it's blocked,
    stop and ask the user. Don't change the secure code or the position.**
  - Carry to the test plan (as well as the notes in the T3 and T5 Records and the steps in the file
    headers). Don't rely on taint.log. Watch throughout for Lua errors (including "secret value"),
    "Interface action failed", `ADDON_ACTION_BLOCKED` and leftover tooltips.
    - AC20, in one fight without `/reload`: open flyouts at several buttons of both shapes, near a
      screen edge and at the center, moving between them. Reopen after a button moves. Open one over
      another, and switch both ways between Flyout and Ring style. Aim at every entry type, an empty
      slot and the dead zone, including during cooldown and count updates. Use an item and a spell;
      each tap uses the highlighted entry. Close with B, a centered tap and an empty-slot tap. The
      camera stays still and doesn't jump. Disconnect the controller while a tooltip is up.
    - AC20/AC25, in and out of combat: move quickly between entries, close and reopen, and switch
      quickly between two flyouts. Only the current entry's tooltip shows, and none is left behind.
    - AC21: compare the art, size and tooltip position with Blizzard's flyout, with `UberTooltips` on
      and off, and after moving the HUD tooltip in Edit Mode. Check all five entry types, including
      uncached data, a caged pet if available and a ranked spell. No pet tooltip is left behind.
      Turn on always-compare items. Check mount use, or note it as deferred.
    - Narration: turn it on and check item and spell tooltips, in and out of combat, and a secret
      name if one can be produced (otherwise note it as untested).
    - AC25, after AC20 and AC21 and before `/reload`, in and out of combat: check world, unit, bag,
      item, spell and action button tooltips, and map unit pins while a flyout is open. Let something
      else take the tooltip. Bag and cooldown updates and closing the flyout leave it alone, and a
      new selection may take it. Try a tooltip addon if available. Close the flyout in every way in
      AC13, and hide and show the whole UI. Check Blizzard's flyouts, paging, trigger bars, Edit Mode
      and Escape, then fight again. A tooltip left up in normal play fails the release.

## Acceptance criteria map
- AC1: T1 (data, cleanup), T3 (the page registers after cleanup)
- AC2: T1
- AC3: T3
- AC4: T4
- AC5: T4
- AC6: T1 (API), T4 (editor steps)
- AC7: T1 (behaviour), T3 (through the real setting)
- AC8: T1
- AC9: T1 (snippet fingerprints), T5 (picks in both styles), T6 (regression)
- AC10: T5
- AC11: T5, T6 (regression)
- AC12: T6
- AC13: T6
- AC14: T2 (finding), T6 (opening)
- AC15: T2 (math), T6 (opening)
- AC16: T2 (shape), T4 (editor fallback), T5 (flyout art and fallback), T6 (shape when opening)
- AC17: T2 (reads, static checks), T5 (drawing in combat), T6 (full combat tests)
- AC18: every task (luacheck, and busted with 0 pending), plus `/build-ticket`'s release step
  (0.9.0)
- AC19 to AC25: manual only. They go in the test plan and depend on these tasks: AC19 (T2, T5, T6),
  AC20 (T5, T6), AC21 (T5, T6), AC22 (T2, T6), AC23 (T3, T4), AC24 (T1, T3, T5) and AC25 (T2, T6).

## Gaps
None. Every automated criterion (AC1 to AC18) maps to a task, with AC18's version check in the
release step. AC19 to AC25 can only be tested in game. AC20's check that moving the art in combat
isn't blocked, and AC21's mount, toy and pet tooltip checks, are already noted in the spec.

## Questions for the user
None. No conflict with the code or the export needs a user decision. The planner's choices where
the spec leaves room are listed under Design decisions. The main ones: the editor window doesn't
grow, the "screen" is `UIParent`'s rectangle, and hiding then showing the whole UI while a flyout
is open places the flyout again.

## Post-build fixes (found in the in-game test, 2026-11-30)
### Issue 3: opening the "Ring style" list caused blocked-action messages (Gate B failed)
- Seen: D-pad left/right worked. A opened the list with a failed-action message. B then showed the
  popup offering to disable the addon.
- Likely cause (from the export, exact blocked call not confirmed): our options data taints the
  dropdown's menu data. Opening the list runs `FrameControlsManager.lua`'s `MenuProxy.OnShow`
  handler (`SuspendFrame`) with that taint, and closing it runs `UnsuspendFrame`. The steppers use
  the same dropdown.
- Fix (user decision): a checkbox, "Open rings as flyouts by default". The saved string, the editor's
  Style row and `Rings.StyleChanged` don't change. Needs Gate B again.
- Record:
  - Completed: 2026-11-30 (not committed yet)
  - Files: Sofabound/Settings.lua (edit), Sofabound/Rings.lua (comment only),
    tests/settings_spec.lua (edit), tests/static_spec.lua (edit), tests/stubs_spec.lua (edit),
    tests/wow_stubs.lua (edit), CHANGELOG.md and this spec's docs (edit)
  - Review rounds: 1 (code review APPROVE, with 2 nits)
  - Coder model: opus (sensitive)
  - Security: PASS (1 low finding, below)
  - Tests: luacheck clean, busted 3285 passing, 0 pending. The coder's 35 mutants were all caught.
    The reviewer ran 21: 20 were caught, and the other doesn't change behavior. Two regression
    checks stop the page building a Settings dropdown. The stubs can't show taint.
  - Decision: if a check before registering the checkbox's setting fails, only its row is left out.
    Any later problem means no page, because without its row "Defaults" could still change the
    setting.
  - Open nits: none. Both nits and the low finding (five Gate B gaps) were fixed afterwards at the
    user's request. They only change the tests and the test plan: the stale `RegisterProxySetting`
    test now returns the rings checkbox's row, as the client would, and Gate B was rewritten.
  - Unverified: AC23, AC24 and Gate B, in game. The exact blocked call is still not confirmed.

### Issue 1: the left stick doesn't move the character while a ring or flyout is open (open)
- No code changed yet. Found with plain test frames, out of combat (2026-11-30): listening with
  `EnableGamePadStick(true)` and no handler blocks nothing. Adding an `OnGamePadStick` handler blocks
  both sticks, even when it only returns `true`. `SetPropagateKeyboardInput(true)` doesn't help. This
  differs from spec 008's result on 2026-11-27, and the reason isn't known.
- Tried without a handler: setting `GamePadCameraYawSpeed` and `GamePadCameraPitchSpeed` to 0, and
  `SetGamePadCursorControl(true)`. The camera still moved both times.
- Not tested: whether the "Add slice" picker's stick handler (`ScrollList.lua`) has the same problem.
- Blizzard's own flyout lets you walk while its right stick aims and the camera stays still (seen in
  game). Its handler is Blizzard's code and ours isn't, so the client may treat them differently.
  This isn't confirmed.
- More in-game tests (2026-11-30, out of combat):
  - Addon handlers that return nothing or `false` also block both sticks.
  - Override bindings on the right stick's four directions did nothing: no jump, and the camera moved.
  - **A frame made from Blizzard's `RadialWheelFrameTemplate` (`Blizzard_SharedXML/
    Blizzard_RadialWheel.xml`), with its own stick handler, works:** you can walk and the camera stays
    still. So the client seems to respect the template's handler but not an addon's.
- Fix (user decision, 2026-11-30; not built yet): one shared, unprotected frame from that template would hold the
  camera while a ring is open and just after it closes. The ring's own stick handler would go, and the
  secure code wouldn't change.
  - The handler (`ProcessGamepadStickInput`) lets "Left" and "Movement" through before it reads the
    frame. A `cooldownInfo` that never ends should skip its wedge code.
  - The template's `OnLoad` adds the frame to `InputUtil`'s list for input device changes (it's run
    through `secureexecuterange`). Replacing `OnLoad` in an addon XML template should avoid that. This
    isn't tested.
  - The template's button handler must stay off (`EnableGamePadButton(false)`).
  - Specs 008 and 023 now allow this one use (AC28, AC29). A static check will allow the template in
    only one file.
- Test N (2026-11-30, in combat, with the template's `OnLoad` still running): a frame made out of
  combat was turned on and off twice. You could walk while the camera stayed still, jump and
  abilities worked, the camera moved again after each turn-off, and there were no messages or errors.
- Record:
  - Completed: 2026-11-30 (not committed yet)
  - Files: Sofabound/CameraHold.lua (new), Sofabound/CameraHold.xml (new), Sofabound/Ring.lua (edit, no
    secure code changes), Sofabound/Sofabound.toc (edit), .luacheckrc (edit),
    tests/camera_hold_spec.lua (new), tests/wow_stubs.lua (edit), tests/static_spec.lua (edit),
    tests/ring_spec.lua (edit), tests/scroll_list_spec.lua (edit), and the docs for specs 008 and 023
  - Review rounds: 1 (code review APPROVE, with 2 should-fix items and 3 nits; no code bugs)
  - Coder model: opus (sensitive)
  - Security: PASS (1 low finding)
  - Tests: 136 added in all, luacheck clean, busted 3575 passing, 0 pending. The coder checked 77
    mutants, including the old Ring.lua. After some test improvements, all were caught except one that
    changes nothing. The reviewer's 33 were all caught. The 4 regression tests fail with the old
    Ring.lua. The 12 snippet blocks match HEAD.
  - Should-fix, done: when the camera isn't held in game, the test plan couldn't tell a refused frame
    from a handler that doesn't work. Added checks for this after W7, and a full restart before W1.
  - Should-fix, done (user decision, 2026-11-30: allow both cases, with no code change): AC28 said
    "exactly while a ring is open", but a ring opened while
    the UI is hidden (Alt-Z) usually isn't held until the UI is shown. With a ring open, the camera
    stays held while the UI is hidden. Both are now in the spec. Closing on another button didn't run then,
    but B and a second tap still closed the ring (the watching fix below changes this). Neither effect should leave the camera stuck
    after the ring closes. Changing them would need an always-running check or secure code changes.
  - Low, fixed in the cleanup below: the static checks didn't stop another file using
    `SofaboundCameraHoldTemplate`.
  - Nits fixed in the cleanup below: ScrollList.lua mentioned the removed `Ring.CONSUMED_STICKS`, and
    comments applied the plain-frame results to protected ring frames.
  - Nit, fixed (user approved, 2026-11-30): CHANGELOG.md now mentions this fix.
  - CLAUDE.md: the outdated "Camera stick (AC17, spec 008)" note was replaced with the in-game results.
  - Unverified: AC29, in game. The main risks are whether the client still treats the handler as
    Blizzard's through our template, whether Blizzard's `OnLoad` is really skipped, taint, and whether
    a protected ring frame with no handler lets the left stick through.
  - Extra in-game checks (added to the test plan as W8 to W13): pushing the right stick less than halfway;
    opening a ring with the right stick already pushed; closing one while walking; both triggers
    (Blizzard's zoom) while a ring is open; a Blizzard scroll window, flyout or ping wheel open at the
    same time; hiding the UI while a ring is open, and opening one while it's hidden.

### Issue 2: rings and flyouts stay open when another action is used (in progress)
- Blizzard's flyout closes on the frame after any controller button press, and the press still does
  its normal action. Our rings had no check like this.
- A listener is ruled out (in game, 2026-11-30, out of combat): a plain frame with
  `EnableGamePadButton(true)` and an `OnGamePadButtonDown` handler that returned `true` counted 23
  presses, but jump and abilities didn't work. Never use one for this.
- What works (in game, 2026-11-30, out of combat): checking `IsKeyDown` in `OnUpdate`, with no
  handler. It noticed A, B, X, Y and all four D-pad directions, also with LT held, and every button
  still worked. Blizzard's `ClassActionFlyout.lua` does the same.
- Fix (user decision): see the spec's "Doing something else, out of combat" (AC26, AC27). In combat,
  closing works as before. Closing there would need new secure code, so it isn't part of this fix.
- Decision (user, 2026-11-30): when a ring opens, a button that's up in OnShow but down at the first
  check counts as held. Otherwise, if the opening press can't be read yet in OnShow, releasing it could
  close the ring. If in-game tests show the press can be read in OnShow, this can be removed. A press
  that shows up even later isn't covered (check M4).
- Record:
  - Completed: 2026-11-30 (not committed yet)
  - Files: Sofabound/RingPress.lua (new), Sofabound/Rings.lua (edit), Sofabound/Sofabound.toc (edit),
    .luacheckrc (edit), tests/ring_press_spec.lua (new), tests/wow_stubs.lua (edit),
    tests/stubs_spec.lua (edit), tests/static_spec.lua (edit), CHANGELOG.md and this spec's docs (edit)
  - Review rounds: 1 (code review APPROVE, with 2 nits)
  - Coder model: opus (sensitive)
  - Security: PASS (no findings)
  - Tests: 154 added, luacheck clean, busted 3439 passing, 0 pending. All of the coder's 41 mutants
    were caught (3 of them after adding tests), and so were the reviewer's 23. Ring.lua didn't change.
  - Open nits: none. These three were fixed in the cleanup below:
    - The stub action button's comment in ring_press_spec.lua says it follows
      `ActionButtonUseKeyDown`. Blizzard's standard gamepad buttons set `useOnKeyDown = true`, so
      turning that CVar off doesn't make them click on the release (`ActionBarButton.lua:1059`). M7
      is still worth running, but doesn't test a release click on those buttons.
    - No test for `Ring.CloseAll` raising an error during the press check. The reviewer's own test of
      it passed.
    - The new check in static_spec.lua sits between a "Spec 019" comment and the test it describes.
  - Unverified: AC27, in game, mainly the order of input and OnUpdate. If the click comes more than
    one check after the release is seen, or another button is released just before the second tap,
    the ring can close first and the second tap reopens it. A very short tap between two checks can be
    missed.
  - Extra in-game checks (added to the test plan as M9 to M12): the second tap at low and high frame rates;
    a press close, then combat without `/reload`; presses held as combat starts and ends; letting go
    of A or X to close while LB or RB is held.

### Cleanup after the reviews (user request, 2026-11-30)
- The nits and the low finding marked above as fixed in the cleanup, the extra in-game checks (W8 to
  W13 and M9 to M12), and the CLAUDE.md notes. Only comments changed in the addon code: the `luajit -bsd`
  output of all 35 Lua files matches a copy from before the cleanup, as do the XML and TOC.
- Record:
  - Completed: 2026-11-30 (not committed yet)
  - Files: Sofabound/Ring.lua, CameraHold.lua and ScrollList.lua (comments only), tests/static_spec.lua,
    tests/ring_press_spec.lua, CLAUDE.md and this spec's docs
  - Coder model: opus
  - Code review: 2 rounds. Round 1: APPROVE, with 3 should-fix items and 4 nits. Round 2: APPROVE, with
    nothing new. The should-fix items were fixed: comments
    that said more than the tests showed, the test plan's outdated summary, and what LB/RB do in M12.
  - Security: PASS (2 low findings)
  - Tests: 4 added, luacheck clean, busted 3579 passing, 0 pending
  - Open low (listed only):
    - The template name check can miss a name later on a line with `--` in a string or an inline block
      comment. Counting the name in the raw text would fix it.
    - CLAUDE.md doesn't say never to add another stick handler, never to set, hook, wrap or replace the
      template's, or to keep its button input off.
  - Open nits (listed only):
    - The template name check's comment doesn't mention that same gap.
    - The template name check counts TOC comments (`#`), which isn't noted.
    - Ring C is only on slot #5 (a trigger bar), which makes M4 and W9 awkward. The reviewer suggests
      moving ring A's macro off slot #1 and using that slot for ring C's run.
  - The nit about finished items still listed as open was fixed in these records.

### Second in-game test (2026-11-30, partial)
- Reported working: flyouts in and out of combat. With a flyout open, the left stick moved the
  character and the right stick aimed with the camera locked. The "Open rings as flyouts by default"
  checkbox worked and was respected. All rings and flyouts respected Alt-Z. Gates A to C and the
  full W and M steps haven't been reported.
- **Open: the first press of a skill that isn't in the ring can be lost.** The ring closes, and the skill
  needs a second press. Which buttons do this isn't known yet. No code changed.
  - Likely cause, not confirmed: abilities on B, such as LT+B. While a ring is open, the secure code
    overrides PAD2 with the ring's close button, so the action bar doesn't get that press. From the
    export, the triggers only choose the active bar, so LT+B still sends PAD2
    (`Blizzard_GamepadActionBars/PageUnit.lua:546-548`). M8 covers this.
  - The release check is unlikely to be the cause. It only reads `IsKeyDown`, and Blizzard's standard
    gamepad buttons act on the press (`ActionBarButton.lua:1059`).
  - The client log had no Lua errors so far.
  - Confirmed (2026-11-30, in game): only LT+B needs two presses. LT+A works the first time. So the PAD2
    override is the cause, not the release check.
  - Blizzard's behavior (user, in game): with a flyout opened by RT+LT+D-pad up, pressing LT closes it,
    and pressing B while still holding LT uses the skill. Every press closes it, and each button still
    does its normal job. The user wants rings to match this as closely as possible.
  - Out of combat, proposed and not approved or built: close on the press, and include the triggers.
    Pressing LT would then close the ring and free B before B is pressed, with no secure code change.
    For a ring on a trigger bar, letting go of a trigger and pressing it again before the second tap
    would close the ring. That changes AC26, AC27 and M4, so it needs the user's decision.
  - Test P (2026-11-30, in game): `SecureHandlerWrapScript` watched the LT bar's B button. LT+B worked
    the first time and printed "seen true" then "seen false", in and out of combat. LT+A, jump,
    attacking and using an item also worked. Bar paging, Escape, any messages, and the bars after the
    final `/reload` weren't reported. Only that one button was wrapped, so this doesn't rule out taint.
  - Fix (user decision, 2026-11-30; built, in review; replaces the trigger idea above): wrap the OnClick of
    the 32 buttons on the four gamepad bars.
    - On a press, the pre-body remembers the session's opener. The post-body closes the session only
      if the same opener is still open after the click. A second tap has already closed it by then,
      and opening another ring changes the opener, so neither is affected.
    - PAD2 is no longer overridden, so B does its normal job, in and out of combat. Presses on these
      bars close the ring, including B without a trigger (the Back button). If the buttons can't be
      wrapped, keep the PAD2 override as it is today.
    - Triggers don't close rings, so they can be let go and pressed again before the second tap. LB/RB
      don't change. Override bars (targeting, possess and so on) aren't wrapped. In combat, presses on
      those won't close a ring.
    - Jump, Interact, Inspect and Back get their own clicks after variables load (`MainActionBarFrame.lua:443,
      485, 572`), so wrapping has to come after that or it would be replaced.
    - It needs secure code changes, an exception to the rule against hooking Blizzard's bars, spec
      changes, and code and security reviews.
  - Test Q (2026-11-30, in game): all 32 buttons were wrapped with a snippet that did nothing, and
    the user reported that everything worked as expected. It didn't test closing a ring or B.
  - From the export, `MainActionBarFrame.lua:174` sets up Jump, Back and Inspect once, when variables
    have loaded. Nothing there repeats it when the input device changes.
  - Changed from that plan (user decisions, 2026-11-30):
    - It compares a `session` number, not just the opener. The open snippet adds 1 to it each time a
      ring opens. One macro click can close and reopen the same ring, so the opener alone isn't enough.
    - Four read-only widget methods check that each button can be wrapped and that the wrap worked.
      Errors inside `SecureHandlerWrapScript`'s attribute handler don't reach our `pcall`.
  - Decisions (user, 2026-11-30): the user **accepted the action bar risk** in the spec's watching
    rules. With the UI hidden, A, B and a second tap all close a ring.
  - Security review, round 1: **FAIL**, with no addon code changes needed. Medium, fixed in rounds 2 and 3: M-1
    (tests don't limit where the new snippets, `bars-watched`, `RingBarWatch` and the wrap call can be
    used, and don't notice snippets swapped after loading) and M-2 (the plan didn't check the
    riskiest parts first or say how to recover; now Part 0, M16 and M17). Low (listed only): L-1, an
    insecure click on a watched button can be lost (the accepted risk); L-2, forbidden frames could
    disable watched buttons (no fix needed); L-3, another addon can remove a wrap, so that button no
    longer closes rings in combat. The optional test that clicks a button from insecure code on
    purpose isn't in the plan.
  - M-1, fixed with tests only: static checks allow the new snippets, `bars-watched`, `session`,
    `RingBarWatch`, `WatchBars` and the wrap only on their reviewed lines, and limit aliases and
    disguised names. Tests compare all 32 wraps with a reviewed copy and check every snippet after
    loading, login and wrapping. 13 tests added: luacheck clean, busted 3990 passing, 0 pending. All
    the security reviewer's **round 1** mutants are caught. One extra mutant (an unused function that builds the name with
    `:lower()`) survives, because a text check can't reliably stop that. Optional and not done:
    `Ring.WatchBars` could require `Wrap(...) == true`. `Wrap` only returns true or false today.
    The security reviewer says that isn't worth changing now.
  - Round 2 reviews (no addon code changes needed):
    - **Security: FAIL.** M-2 is fixed apart from R2-2 and R2-3 below, and the accepted-risk text is
      accurate. Medium, fixed with tests only: R2-1, where wrap calls hidden after `--`, the
      file-level `...`, and changes through `GetHeader` or `_ring-closeall` get past the new checks.
    - **Code: REQUEST CHANGES.** All 6 round 1 items are fixed. New should-fix items: Z4 and the stop
      rule could make a normal skill failure look like a lost press (also R2-3); Z5 expected a held
      skill to work once; failures of the new static checks don't name their rule, and the `= ...` rule also
      flagged a function's own arguments (both fixed with R2-1; `VarargUse` replaced that rule). Z4, Z5 and the stop rule are fixed.
    - R2-1, fixed with tests only: the wrap checks read strings and comments correctly and cover every
      addon file. Lua's compiler finds any use of a file's own `...` after its first line. `GetHeader`,
      `_ring-*`, `opener-index` and other ways to reach the header are allowed only on their reviewed
      lines, and a runtime test looks for the header in what other files can reach. Each failure names
      its rule. 7 tests added: luacheck clean, busted 3997 passing, 0 pending. Every R2-1 mutant fails
      its intended check, and no round 1 mutant that was caught before now gets through. Disguised or
      indirect code can still get past, as the comment in static_spec.lua explains, and needs a
      human review.
    - R2-2 (low) is fixed too, because it completes M-2: recovery overrides every no-`/reload` rule.
    - Listed only: R2-4 (low; the spec says the pre-body "always" lets Blizzard's click run, which the
      accepted risk contradicts; also a code review nit); R2-5 (low; before release, make the
      changelog line less absolute, and add the risk and recovery steps to the README and the
      CurseForge text, with the user choosing the wording); and a nit that some of these notes leave
      out Interact or its line numbers (`MainActionBarFrame.lua:520-522`).
  - Round 3 reviews (final): **code APPROVE, security PASS** (ready for the in-game test, Part 0 first,
    but not for release). Nothing new at medium or above, or should-fix. All 32 runs of the security
    reviewer's earlier mutants fail their intended check. Its remaining survivors are hidden or
    indirect code, which the test comments describe, or do nothing on their own. Text checks can't
    stop all of that, so it needs a human review.
  - Record:
    - Completed: 2026-11-30. Not committed. Installed on 2026-11-30 and matches the repo's addon
      folder. Part 0 is recorded below.
    - Files: Sofabound/RingBarWatch.lua (new), Ring.lua, Rings.lua, RingPress.lua,
      RingFlyoutButton.lua (comments) and Sofabound.toc; .luacheckrc (comment);
      tests/ring_bar_watch_spec.lua (new), wow_stubs.lua, and the stubs, static, ring, rings,
      ring_press and camera_hold specs; CHANGELOG.md and the docs for specs 008 and 023
    - Coder model: opus (sensitive). The test fixes used a second opus coder.
    - Review rounds: 3. No addon code changed after round 1.
    - Tests: luacheck clean (78 files), busted 3997 passing, 0 pending (418 more than before this
      fix). Mutants of the addon code: 71 of the coder's 80 were caught, and the coder says the rest
      don't change behavior. The code reviewer's 20 were all caught. The tests can't show taint.
    - Open low: the accepted action bar risk (L-1), L-2 and L-3. R2-4 and R2-5 are
      fixed (see "Release wording" below), except the CurseForge text, which the user updates by hand.
    - Open nits:
      - Spec item 7's "on that same press" doesn't fit Inspect and Interact.
      - "Session" in the once-per-button rule could mean an open ring.
      - ring_bar_watch_spec.lua is slow and long.
      - Some notes leave out Interact or its line numbers (`MainActionBarFrame.lua:520-522`).
      - `VarargUse`'s help text could say that the file must also compile.
    - Unverified: AC30's in-game parts, and AC31 apart from Part 0 (recorded below). Don't release if even one press is
      unexpectedly lost in normal play.
- **Part 0 (2026-11-30): the user counts Z1 to Z5 as passed.** They tested them to the best of their
  abilities and will report any issue they find later. They gave no results for each step and didn't
  list any skipped actions. They said both sticks worked as expected, abilities worked, and
  abilities, jumping, face buttons and the D-pad closed rings and flyouts. They reported no problems.
  This doesn't cover the rest of AC31, or AC29 (W1 to W13). The release rule still applies.
- **Gate A (2026-11-30): reported as passed, but not fully verified.** The user believes A1 to A18
  worked as expected and will report any issue they find later. They gave no results for each step.
  A9 (keyboard bar), A13 (reopening after the button moves) and A18 (controller disconnect) weren't
  confirmed individually, so they count as untested.
- **Release decision (user, 2026-11-30):** the user believes everything works as they expected in their
  tests, accepts the rest of the plan "for now", and is satisfied with 0.9.0. They'll report any issue
  they find later. They reported no problems, but didn't say which of the remaining steps they ran
  (Part 2, Gates B and C, and Parts 5 to 7, including W1 to W13 and M1 to M17). Those are accepted by
  the user, not fully verified. The rule about lost presses still applies.
- **Release wording (user approved, 2026-11-30):** R2-4 (the spec's pre-body rule) and R2-5 (the
  changelog, plus the risk and recovery steps in the README) are fixed. The README has a "New in
  0.9.0" section and an updated rings description, including B. The user also approved adding the
  walking fix to the changelog, although AC29 is accepted by the user, not fully verified. Still to
  do by hand: the user updates the CurseForge description with or before the release.
- **LT and RT (user decision, 2026-11-30):** pressing LT or RT doesn't close rings, and the user chose to
  keep it that way (spec item 7). No code or spec change.
- **For later (user, 2026-11-30):** after combat ends, there's a delay before a flyout can be opened.
  The user saw this with rings in an older version too. Not looked into. It happened during test Q,
  but is probably unrelated to it.
- The ring editor's Style row has no list and A does nothing, as the spec says. The user reported that
  A opens no list there.
