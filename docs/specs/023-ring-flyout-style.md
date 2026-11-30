# 023: Flyout style for rings

Status: Approved
Client: WoW Forever, Interface 16001
Version bump: minor (0.8.4 → 0.9.0)

## Goal
Let players choose, for all rings or per ring, whether a ring opens as today's big centered ring or
as a compact, icon-only **flyout** around its action bar button, like Blizzard's controller flyout.

## Background
All Blizzard references below are to the UI export. Read them, never copy them.

Blizzard has two flyouts: a straight strip for mouse and keyboard (`SpellFlyout`) and a **circular
controller flyout** (`Blizzard_GamepadActionBars/FlyoutRadial.lua` / `.xml`). The user chose the
controller one. It has 8 fixed positions, slot 1 at the top and the rest clockwise, with a 0.5 dead
zone. That is the same geometry as `RingMath`, so **aiming and the secure pick don't change**.

**One difference from Blizzard:** Blizzard's flyout uses the entry when the stick returns to center.
That runs from Blizzard's own code. An addon can't start a protected action from a stick movement
in combat, so the flyout keeps the ring's **tap, aim, tap**.

"Ring" still means the saved object (ID, entries, macro). "Ring" and "Flyout" are its two **styles**.

## User stories
- As a controller player, I tap a ring's macro and its icons fan out around that button, so I don't
  have to look at the middle of the screen.
- As I aim, I see the selected entry's normal game tooltip.
- I set one default style for all my rings, and override it on any ring in the ring editor.
- As an existing player, nothing changes after the update until I choose Flyout.

## Behavior

### Choosing a style (user decisions)
1. **Main setting:** a Blizzard dropdown with left/right steppers named **"Ring style"** on the
   Sofabound options page, with the options **Ring** and **Flyout**. It starts on **Ring**.
   - It sits after "Controller item rings" and before the "Ring editor" button row. It has no parent
     control, so turning rings off doesn't grey it.
   - Tooltip: "How rings open unless a ring has its own style. Ring: a large ring in the middle of
     the screen. Flyout: icons around the ring's action bar button."
   - Use `Settings.CreateDropdown` and `Settings.CreateControlTextContainer`. Blizzard's control
     already handles D-pad left/right, A to open the list, and the mouse.
2. **Per-ring setting:** a **"Style"** row in the ring editor with three values, in this order:
   **Default**, **Ring**, **Flyout**. New and existing rings start on Default.
   - Default shows the style it currently resolves to: `Default (Ring)` or `Default (Flyout)`.
     This text updates if the main setting changes while the editor is open.
   - Ring or Flyout overrides the main setting for that ring only.
3. **Effective style:** the ring's own style if it has one, else the main setting, else Ring.

### The Style row in the editor
- It sits between the 8-slot grid and the panel buttons, only when a ring is selected. It has a
  "Style" label on the left and, on the right, a back arrow, the value in a box, and a next arrow.
  The window may grow by one row. Text must not be clipped, and the tabs, pickers, Back button,
  confirm panel, rename box, drag-and-drop targets and footer must still line up. The row is hidden
  and can't be clicked while a picker, the confirm panel or the rename box covers that area.
- **D-pad:**
  - Down from the bottom row of slots focuses the Style row. Down again goes to the panel button
    that Down would have reached from that slot before this spec.
  - Up from a panel button focuses the Style row. Up again goes to the bottom-row slot that Up
    would have reached from that button before this spec.
  - **Left/Right change the value**, stepping through the three values with **no wrap**, as
    Blizzard's steppers do. They never move focus from this row, not even at the first or last
    value.
- **Other keys on the row:** A and X do nothing. B returns to the tabs. Y and LB/RB work as they do
  elsewhere in browse mode. Prompts for keys that do nothing here follow the editor's existing
  footer rules. There is no extra left/right prompt (Blizzard's settings steppers don't show one).
- **Moving a slice:** the row isn't a target in move mode, whether with the D-pad or a mouse drag.
- **Mouse:** clicking an arrow steps the value and focuses the row. The arrow that can't go further
  looks disabled and does nothing. The value box has no pop-up list.
- Each change is saved at once and applied to that ring. A successful step plays Blizzard's stepper
  sound (`SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON`), if it exists.
- The editor only works out of combat, so this does too.

### Using a flyout
Except for the differences in this section, a flyout behaves exactly like a ring.

1. **Open:** tap the macro. The flyout appears **centered on the action bar button that was tapped**.
   Its position is read once when it opens and stays there, even if the button moves or shrinks
   (for example, when a trigger is released). Blizzard's flyout does the same.
2. **Aim:** push the camera stick toward an entry. The camera stays still, as with the ring.
3. **Use:** tap again with the stick pointing at an entry to use it and close the flyout. Tapping
   with the stick centered or on an empty slot closes it without using anything.
4. **Close:** B and every existing automatic close (windows, cinematics, death, vehicles, pet
   battles, rings turned off) work the same. So does the camera hold after closing. An empty ring
   still opens the editor, or prints its message in combat.
5. **Opening another ring** closes this one first, whatever the styles.

### Paging with LB/RB (user decision: no paging in flyouts)
- While a flyout is open, LB/RB **do nothing**. Sofabound still holds both keys, so they don't
  trigger their normal game actions.
- Ring-style rings still page between each other in list order with no wrap, **skipping
  flyout-style rings**.
- To do this, leave flyout-style rings out of the page order (`Ring.SetPageOrder`).
  `PAGE_SNIPPET` already does nothing when the shown ring isn't in the order, so it doesn't need to
  change. Rewrite the order whenever an effective style changes.

### What the flyout shows
- **Icons only.** No entry labels, and **no ring name** (user decision).
- Each entry keeps its item count, cooldown swipe and greyed look, using the same data and rules as
  the ring (`RingDisplay.EntryInfo` / `IsGreyed`). Unused slots show Blizzard's empty-slot art.
- **Center:** Sofabound's own copy of the ring's icon (spec 009's rule for choosing it, without
  reading or changing the macro to get it), because the flyout's background covers the real button.
  It is also shown when the flyout opens at the center of the screen. Blizzard moves the real
  button onto its flyout instead; **Sofabound must not**, because the button is protected.
- **Aiming at an entry:** its highlight, the selection arrow and the colored direction indicator
  are shown.
- **Aiming at an empty slot:** only the direction indicator is shown, greyed. There is no
  highlight, arrow or tooltip.
- **Stick centered, or no readable stick:** none of them are shown, and there is no tooltip.
- **Ring style looks exactly as it does today**, including labels, ring name and art, and still
  shows no tooltip.

### Art (follow Blizzard's style)
Use Blizzard's atlases on plain Sofabound textures. Don't inherit any action button, flyout or
gamepad template, and don't use their mixins.

| Part | Atlas (`<shape>` is `circular` or `square`) |
|---|---|
| Background | `gamepad-flyout-<shape>-base` |
| Empty slot | `gamepad-flyout-<shape>-slot-backdrop` |
| Entry frame / highlight | `gamepad-flyout-<shape>-slot-normal` / `-slot-over-border` |
| Icon mask | `gamepad-flyout-<shape>-slot-mask` |
| Direction indicator | `gamepad-flyout-selection-indicator` |
| Selection arrow | `gamepad-largecursor` (21×35) |
| Editor arrows | `common-dropdown-icon-back` / `-next`, plus their `-disabled` versions |
| Editor value box | `common-dropdown-c-button` and its state versions |

- Start from Blizzard's sizes: a 200×200 flyout, 36 px icons, and icon centers 60 px from the
  middle. The arrow offset is 38 px for a circular flyout. For a square one, it is 40 px on the
  straight directions and 36 px on the diagonals. Tune in game if needed.
- **Shape:** match the tapped button by reading its `activeButtonShape` ("Square", otherwise
  circular). Use circular when the flyout opens at the center of the screen.
- Check every atlas with `ControllerUI.HasAtlas`. If one needed for a shape is missing, try the
  circular set. If that is incomplete too, draw a simple flat version in which every entry, the
  selection and the empty slots can still be told apart. The editor row gets a flat version with
  text arrows (`<` and `>`). Missing art never raises an error or stops a ring from opening.
- Use Blizzard's text for "Default" if a suitable global string exists, otherwise "Default".
  "Style", "Ring style", "Ring" and "Flyout" are Sofabound's text.

### Tooltip
- Use `GameTooltip` in its **normal place** (`GameTooltip_SetDefaultAnchor`), as Blizzard's
  controller flyout does. Show the full tooltip whatever the `UberTooltips` setting is.
- Show it only for the selected entry. Update it when the selection changes or that entry's data
  finishes loading, not on every stick check.

| Entry | Call |
|---|---|
| Item | `SetItemByID(itemID)` |
| Spell | `SetSpellByID(spellID, false, true)` |
| Mount | `SetMountBySpellID(spellID)` |
| Toy | `SetToyByItemID(itemID)` |
| Pet | `SetCompanionPet(petGUID)` |

- The item and spell calls are used by Blizzard's UI on this client. The mount, toy and pet calls
  are listed in `Blizzard_SharedXMLGame/Tooltip/TooltipDataHandler.lua`, with matching getters in
  `TooltipInfoDocumentation.lua`, but their exact results on Forever are **unconfirmed**. If a call
  is missing or fails, or its ID or GUID isn't known, show the entry's name on its own instead.
  Nothing may raise an error.
- **Secret values:** never compare, join or do math on them. A secret name may be passed straight
  to a tooltip method that accepts it. If the tooltip refuses it, don't show one.
- Hide the tooltip when the selection clears or the flyout closes, however it closes, but **only
  while it still belongs to the flyout**. Never hide a tooltip something else has taken over. If
  something else takes it, don't take it back until the selection changes.
- Showing the tooltip must not trigger the "a game window is open" check and close the flyout
  (`Rings.IsWindowOpen` already ignores tooltips; add a test).

### Finding the tapped button
The secure click doesn't say which action bar button ran the macro. When the flyout is shown, an
insecure script finds it using reads only:

1. Look at the 8 buttons on each of the four bars:
   `GamepadMainActionBarFrame.PageUnit.<Top|Left|Right|Bottom>CenteredAnchor.Bar.<Left|Right>.ActionButton1..4`.
   These frame keys come from `MainActionBarFrame.xml` and `ActionBarTemplates.xml`.
2. Keep the visible buttons whose current action (the `action` field) holds **this ring's macro**.
   Use the rules in `RingBarActions` for recognizing a ring macro by name, so there is one set of
   rules. `GetActionInfo`'s ID isn't always the macro index. Another ring's macro never counts.
3. If several match, choose in this order:
   1. the one in the `PUSHED` state (`GetButtonState`). Blizzard sets this before it clicks the
      button on a key press (`MainActionBarFrame.lua`, `PressActionButton`);
   2. one on the active bar (`PageUnit.activeBar`);
   3. the first in bar order (Top, Left, Right, Bottom), then button order.

   If several match at one step, use the next steps to choose among them.
4. Read its center and convert it from the button's effective scale to the flyout's. Place the
   flyout at that point relative to `UIParent`. **Never anchor anything to a Blizzard button.**
5. Keep the whole flyout on screen. Near an edge, move it only as far as needed, with the center
   icon and slots moving together.

**If no button is found** (the macro is only on a keyboard bar, its bar is hidden, a frame or field
is missing, or a needed value is secret or invalid), open the flyout at the **center of the
screen** (user decision). This isn't an error and prints nothing. Buttons on override bars (stance,
possess and target bars) aren't searched.

## Data & SavedVariables
- **Account:** `SofaboundDB.rings.style`, `"ring"` or `"flyout"`, default `"ring"`. It sits beside
  `rings.enabled`. Clean up any other value to `"ring"` before the settings page is registered, so a
  bad saved value can't stop the page from loading.
- **Character:** an optional `style` on each saved ring, `"ring"` or `"flyout"`. **No value means
  Default**; `"default"` is never saved. `RingData.Normalize` removes any other value from usable
  records. It still leaves records with a bad or duplicate ID alone.
- **Upgrade:** there's nothing to migrate. Existing rings have no `style`, so they use Default, which
  is Ring.
- Renaming a ring and editing, moving or clearing its entries keep its style. Deleting a ring
  deletes its style. A new ring that reuses a deleted ring's ID, and so its frames, starts on
  Default.

## Events / APIs involved
- **Settings:** `Settings.RegisterAddOnSetting` with `Settings.VarType.String`,
  `Settings.CreateDropdown` and `Settings.CreateControlTextContainer`. Keep the file's checks on
  arguments and returned settings. If only the dropdown APIs are missing, leave out that row and
  keep the rest of the page.
- **Pure logic:** resolving and stepping styles (`RingData`), editor focus (`RingEditorState`), and
  choosing the button, converting its position and keeping the flyout on screen (a module with no
  WoW API calls).
- **Editing:** add one function to the `Rings` edit API, `Rings.SetStyle(ring, style)`, with nil for
  Default. It follows the API's existing rules: in combat it returns `false, Rings.COMBAT_TEXT` and
  changes nothing. It rejects invalid values, and a successful change notifies `Rings.OnChange` once.
- **Flyout:** `GetActionInfo`, `C_ActionBar.GetActionText`, `GetMacroInfo`, `GetButtonState`,
  `IsVisible`, `GetCenter` and `GetEffectiveScale`. `GetCenter` can return nothing or secret values
  (`SecretWhenAnchoringSecret` in `SimpleScriptRegionAPIDocumentation.lua`). Read every API when
  it's needed and protect the call. Check results with `issecretvalue` before using them.
- No new game events are expected. The existing display updates also refresh an open flyout.

## Combat & taint considerations
- **Flyouts must work in combat**: open, aim, use and close.
- **The secure code doesn't change.** Keep the snippets, bindings, protected frames, attributes and
  click handling in `Ring.lua` as they are. The protected ring frame stays at the center of the
  screen, and only the art shown on it differs. Never move that frame to the button. The page order
  is still written only out of combat, through `Ring.SetPageOrder`.
- The flyout's art is on a plain, **unprotected** child of the protected ring frame, like today's
  ring display. Create every frame it needs out of combat, even for Ring-style rings. Insecure code
  may move this child in combat, but never the protected frame. No protected frame may be anchored
  or parented to it, and it has no click handling. **Check in game** that moving it in combat isn't
  blocked (AC20).
- **Blizzard's action bars are read-only.** Only read the fields listed above and call the read-only
  widget methods listed above. Never call their mixin methods (such as `GetActiveBar`), write to
  them, hook them, change their parent, or anchor to them. Never change their alpha, so Blizzard's
  dimming of the other bars isn't copied. Never use `GamepadSpellFlyout`, `SpellFlyout` or their
  mixins, or Blizzard's binding groups. Add a static test that allows the bar frame's name in only
  one Sofabound file and bans writes, hooks and the flyout names.
- `GameTooltip` is shared. Use it only through its normal public methods; don't hook it, replace
  its scripts or write fields on it.
- **Editor:** draw the Style row with Sofabound's own frames. Don't inherit
  `DropdownWithSteppersTemplate`, a dropdown template or a stepper button template: the first one's
  `OnLoad` calls `SmartNavigation_*` setters, which Sofabound's smart-navigation rules don't allow
  here. The row uses the editor's existing D-pad bindings, with no new ones.
- **Changing the main setting:**
  - **Out of combat:** close any open ring or flyout, then update every ring on Default and the
    page order.
  - **In combat:** save the new value but keep every ring's current style and the page order until
    `PLAYER_REGEN_ENABLED`. Then close any open ring or flyout and apply the latest value once.
    If it's back to the style already in use, nothing needs to close. An open ring never changes
    style.
- Changing one ring's style closes the open ring or flyout first if that ring's effective style
  changes.

## Addon communication
None.

## Edge cases
- **Login or reload in combat:** rings are still created when combat ends, with the saved styles.
- **Macro on several visible slots:** the rules above choose one. The fallbacks matter with
  `ActionButtonUseKeyDown` off, because Blizzard clears `PUSHED` before the release click.
- **Page or bar changes, or a trigger is released, while open:** the flyout stays put. The second tap
  still needs the same macro, as with the ring.
- **Compact action bar layout:** the bars share one position and only the active one is visible, so
  hidden buttons never match.
- **Edit Mode, UI scale or a smaller bar scale:** the position is worked out again each time the
  flyout opens. If the UI scale or screen size changes while it's open, it only needs to be right
  the next time it opens.
- **Uncached items, secret cooldowns or counts, and unresolved pets or mounts:** icons follow the
  ring's rules and tooltips follow the fallback above.
- **Controller disconnected while open:** no selection or tooltip, as with the ring.
- **Ring edited, retired or renamed while open:** it closes as it does today, and its tooltip is
  hidden.
- **All rings are flyouts:** the page order is empty, and LB/RB do nothing.
- **Other languages:** finding the button uses the macro name Sofabound creates, not translated text.

## Out of scope
- The straight mouse and keyboard flyout, or aiming along a strip.
- Using an entry by letting go of the stick.
- Paging between flyouts, and ring names or entry labels on flyouts.
- Tooltips in Ring style.
- Mouse clicks on flyout icons, choosing the direction or size, or animations.
- Dimming Blizzard's bars or adding a flyout arrow to the macro's button.
- Finding the macro on keyboard action bars, or on stance, possess and target bars.
- A slash command for the style (so no new reserved ring ID).
- Changing macro names, macro text, ring IDs or the number of slots.

## Acceptance criteria

### Automated tests
- [ ] AC1: With no saved styles, the main setting is Ring and every ring is on Default. Existing
  data loads with its other fields unchanged, and bad style values are cleaned up as described.
- [ ] AC2: The effective style is right for every mix of main setting (Ring, Flyout) and ring style
  (Default, Ring, Flyout). Stepping goes Default → Ring → Flyout and back with no wrap, and Default
  is saved as no value.
- [ ] AC3: The options page has a "Ring style" dropdown with Ring and Flyout, in the stated place,
  saved as a string in `SofaboundDB.rings.style`. If the dropdown APIs are missing, the rest of the
  page still registers.
- [ ] AC4: The editor's D-pad moves slots → Style → panel buttons and back as described. On the
  Style row, Left/Right change only the value (with no wrap), A and X do nothing, and B returns to
  the tabs. Move mode can't reach the row.
- [ ] AC5: Clicking the editor's arrows changes the style. Arrows at the ends are disabled, Default
  shows the main style and updates with it, and the row is hidden and unclickable under the
  pickers, confirm panel and rename box.
- [ ] AC6: `Rings.SetStyle` saves valid values, rejects invalid ones and notifies listeners once. In
  combat it returns the combat message and changes nothing. Rename and entry edits keep the style,
  and a ring that reuses a deleted ID starts on Default.
- [ ] AC7: Changing the main setting out of combat closes any open ring, then updates rings on
  Default and the page order. In combat, neither changes until combat ends, and the latest value is
  then applied once. Changing it back before combat ends closes nothing. Rings with their own style
  don't change style.
- [ ] AC8: The page order contains only usable Ring-style rings, in list order. LB/RB skip flyouts.
  In a flyout they stay bound and change nothing.
- [ ] AC9: In both styles, the same entry is used for each of the 8 directions. The dead zone and
  empty slots use nothing, and the secure snippets and bindings are unchanged.
- [ ] AC10: A flyout shows icons, counts, cooldowns, greyed entries, empty slots and the center
  icon, with no labels or ring name. Ring style keeps its current look and shows no tooltip.
- [ ] AC11: The highlight, arrow and direction indicator match an entry, an empty slot and a
  centered or missing stick as described. The highlighted entry is the one a tap would use.
- [ ] AC12: Each entry type uses its listed tooltip call, and missing or failing calls and unknown
  IDs show the name. Secret values cause no errors. The tooltip isn't rebuilt while the selection
  and its data stay the same.
- [ ] AC13: The tooltip is hidden when the selection clears or the flyout closes, but never while
  something else owns it, and it isn't taken back until the selection changes. Showing it doesn't
  close the flyout.
- [ ] AC14: With one or several visible slots holding the macro, the right button is chosen in the
  stated order. Hidden buttons and other rings' macros are ignored. No match, or missing, invalid
  or secret data, opens the flyout at the center of the screen with no error or message.
- [ ] AC15: The flyout is centered on the button at different button and UI scales. Near each edge
  and corner, it moves only as far as needed to stay on screen. It stays put while open, even if
  the button moves, and is placed again the next time it opens.
- [ ] AC16: The flyout's shape matches the button, and is circular at the center of the screen.
  Missing art falls back as described in both the flyout and the editor, with no errors.
- [ ] AC17: In simulated combat, opening, aiming and closing a flyout only moves or changes
  unprotected frames. Insecure code creates no frames, writes no attributes and makes no protected
  calls. Static tests enforce the Blizzard bar and flyout rules above.
- [ ] AC18: Lint is clean, and busted passes with the Blizzard export and **0 pending**. The TOC
  version is 0.9.0.

### In-game tests
- [ ] AC19: Out of combat, with the macro in turn on a D-pad slot and a face button slot, and on
  each of the four bars, the flyout opens centered on the tapped button with the matching shape.
  It stays there when the trigger is released. Also check another bar page, a changed bar scale or
  UI scale, the compact layout, and a bar near the screen edge.
- [ ] AC20: **In combat**, a flyout opens at the tapped button. Aiming shows the right tooltip, the
  second tap uses the right item or spell, and B closes the flyout. The camera stays still while
  aiming and doesn't jump after closing. There are no Lua errors, "Interface action failed"
  messages or `ADDON_ACTION_BLOCKED`.
- [ ] AC21: Beside a real Blizzard controller flyout, if the character has one, the art, size and
  tooltip position look the same. Item, spell, toy and pet tooltips are correct, or show just the
  name. Check a mount tooltip too, and using the mount if the character can ride (otherwise note
  that as deferred, as in spec 015).
- [ ] AC22: With the macro on two visible slots, the flyout opens at the tapped one
  (`ActionButtonUseKeyDown` = 1). With it only on a keyboard bar or a hidden bar, the flyout opens
  at the center of the screen if the macro can be triggered there.
- [ ] AC23: D-pad left/right changes "Ring style" on the options page and "Style" in the editor.
  Both look like Blizzard's steppers, and both choices survive `/reload`. The default and a
  ring's own style each take effect. After changing them, the options window, Escape and the
  action bars work with no blocked-action messages.
- [ ] AC24: LB/RB do nothing in a flyout, including their normal game actions. They skip flyouts
  when paging between Ring-style rings, which otherwise look and work as before. Changing the main
  setting during combat, if the options page can be opened then, takes effect after combat.
- [ ] AC25: After using a flyout in and out of combat, Blizzard's action bars, flyouts and tooltips
  still work, including paging, the trigger bars and Edit Mode. The flyout's tooltip never stays on
  screen after it closes.

## Open questions
None blocking. Two things need an in-game check: moving the unprotected art in combat (AC20), and
the mount, toy and pet tooltip calls (AC21, which have a fallback). If AC20's move is blocked, stop
and ask the user before changing the secure code or the flyout's position.
