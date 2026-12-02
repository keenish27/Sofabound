# 023: Flyout style for rings

Status: Built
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
1. **Main setting:** a checkbox named **"Open rings as flyouts by default"** on the Sofabound
   options page. Off is **Ring** and on is **Flyout**. It starts off. It only sets the default:
   each ring can override it (see 2).
   - It sits after "Controller item rings" and before the "Ring editor" button row. It has no parent
     control, so turning rings off doesn't grey it.
   - Tooltip: "Rings whose Style is Default open as flyouts: icons around the ring's action bar
     button. When this is off, they open as a large ring in the middle of the screen. Each ring's
     Style setting in the ring editor can override this."
   - It's a boolean proxy setting (`Settings.RegisterProxySetting`, `Settings.CreateCheckbox`) that
     reads and writes the saved style string.
   - **Changed after the first in-game test (2026-11-30, user decision):** this was a Blizzard
     dropdown with steppers. Opening its list with A gave a failed-action message, and B then gave
     the blocked-action popup. Don't use Blizzard's settings dropdown here. Its steppers use the
     same dropdown, so hiding only the list isn't a proven fix.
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
- **Other keys on the row:** A opens the list (below). X does nothing. B returns to the tabs. Y and LB/RB work as they do
  elsewhere in browse mode. Prompts for keys that do nothing here follow the editor's existing
  footer rules. There is no extra left/right prompt (Blizzard's settings steppers don't show one).
- **Moving a slice:** the row isn't a target in move mode, whether with the D-pad or a mouse drag.
- **Mouse:** clicking an arrow steps the value and focuses the row. The arrow that can't go further
  looks disabled and does nothing. Clicking the value box focuses the row and opens the list.
- Each change is saved at once and applied to that ring. A successful step plays Blizzard's stepper
  sound (`SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON`), if it exists.
- The editor only works out of combat, so this does too.
- **The list (changed after release, 2026-12-01, user decision;** before this, the value box had no
  list and A did nothing**):**
  - **Opening:** it only opens in browse mode. It shows Default, Ring and Flyout, with the current
    value in gold and highlighted. Default shows the style it resolves to, as the box does. If the
    main setting changes while the list is open, the list either updates that text or closes.
  - **D-pad:** Up/Down move the highlight with no wrap. Left/Right do nothing while the list is open,
    as in Blizzard's popup: the value and the highlight don't change.
  - **Choosing:** A or a click picks a value, closes the list and keeps focus on the row. A new value
    is saved once and plays the stepper sound once. Picking the current value only closes the list.
    If the save is refused, its message is printed and no sound plays.
  - **Canceling:** B or a click on the value box closes the list. Clicking another editor tab, slot or
    panel button closes it and does nothing else. Focus stays on the row. Clicks on empty space or
    outside the editor leave it open. Don't add a full-screen frame to catch clicks.
  - **Arrow clicks:** with the list open, clicking an arrow that can step closes the list and steps once,
    with one save and one sound. A disabled arrow only closes it. Both match Blizzard and keep
    focus on the row.
  - **Other keys:** X, Y, LB and RB do nothing. Escape closes the whole editor.
  - **Closing without choosing:** closing the editor, entering combat, changing the selected ring, or
    the ring being edited elsewhere, deleted or retired. The list is never open when the editor opens.
  - Slices can't be dragged while it's open, and nothing can be dropped on the editor. Pickers, the
    confirm panel and the rename box never overlap it.
  - It opens below the box, or above it if it would go past the bottom of the editor window. It draws
    above the controls it covers, and nothing can be clicked through it.
  - **Footer:** "A Select" on the row, and "A Select" and "B Cancel" in the list. Use Blizzard's
    strings where the editor already does. There is still no left/right prompt.

### The shared choice box
The Style row uses a shared control, so other Sofabound windows can use it later (2026-12-01).
- `ChoiceBox.lua` has the box, its two arrows and its pop-up list. Like `ScrollList`, it keeps pure
  logic (the choices, value, highlight, and stepping without wrapping) apart from the frames.
- Each window creates its own. They share no state.
- The window passes in the choices, the current value and a function that's called when the player
  asks for a new value. The window saves the value, then updates the control, so a refused
  save never shows the wrong value. The window also plays the sound.
- The control never saves anything and knows nothing about rings. It has no key bindings and no
  key, gamepad or stick handlers. **The window** handles its own keys, focus, footer, modes and
  combat, and tells the control when to open, close or move the highlight. It also decides what
  happens when its other controls are clicked while the list is open.
- It has only what the Style row needs: a short list of text choices, one value, and no scrolling,
  search, icons or submenus. Add more when another window needs it.
- It isn't for Blizzard's options page or other Blizzard windows. Using it there needs an in-game
  test first. It also isn't for use in combat.

### Using a flyout
Except for the differences in this section, a flyout behaves exactly like a ring.

1. **Open:** tap the macro. The flyout appears **centered on the action bar button that was tapped**.
   Its position is read once when it opens and stays there, even if the button moves or shrinks
   (for example, when a trigger is released). Blizzard's flyout does the same.
2. **Aim:** push the camera stick toward an entry. In both styles, the camera stays still and the left
   stick still moves the character, also together (clarified after the first in-game test,
   2026-11-30: the ring's own stick handler had stopped the character from moving).
3. **Use:** tap again with the stick pointing at an entry to use it and close the flyout. Tapping
   with the stick centered or on an empty slot closes it without using anything.
4. **Close:** B (see 7) and every existing automatic close (windows, cinematics, death, vehicles, pet
   battles, rings turned off) work the same. So does the camera hold after closing. An empty ring
   still opens the editor, or prints its message in combat.
5. **Opening another ring** closes this one first, whatever the styles.
6. **Doing something else, out of combat (both styles; added after the first in-game test,
   2026-11-30, user decision):** pressing and then releasing another controller button closes the
   ring or flyout. The button still does its normal action. Item 7 closes it sooner for presses that
   reach a watched button. This check covers the rest, such as presses on temporary bars.
   - It closes just after the **release** of A, B, X, Y or a D-pad direction, if that press also started
     while this ring was open. Blizzard's flyout closes on the press. Waiting for the release lets
     the second tap use its entry first, whatever `ActionButtonUseKeyDown` is. A button already held
     when the ring opens or pages, such as the one that opened it, doesn't count until it's released
     and pressed again.
   - **Exception when a ring opens (user decision, 2026-11-30):** a button that's up when the ring
     opens but down at the first check (normally about one frame later) also counts as held. It could
     be the press that opened the ring, if that can't be read yet. So a new press in that moment
     doesn't count until it's pressed again. Paging doesn't need this exception, because only LB/RB
     page rings.
   - The triggers, LB/RB, stick clicks and menu buttons never close it.
   - **In combat** this check never closes anything, and nothing is saved up for when combat ends. Addon
     code can't close the protected ring in combat. If any part of a press was in combat, it doesn't
     count.
   - This check ignores the keyboard and mouse.
7. **Pressing an action bar button, in and out of combat (both styles; added after the second in-game
   test, 2026-11-30, user decision):** while a ring is open, a press (not a release) on any of the 32
   buttons on the four gamepad bars (Top, Left, Right and Bottom) closes it. The button still does its
   normal action, on that same press.
   - **Why:** rings overrode B with their close button, so the first press of a skill on B, such as
     LT+B, was lost. Blizzard's flyout closes on any press, and the press still does its job.
   - **B is no longer overridden** when all 32 buttons are watched. A B skill works on the first press.
     B without a trigger (Blizzard's Back button) closes the ring **and** does its normal action.
   - The press closes the ring only if the session that was open before the click is still open after
     it. So a second tap uses its entry first, as before. A press that opens another ring leaves that
     ring open. If the press doesn't change the session (such as the macro of an empty ring), it
     closes.
   - The press that opens a ring, and every release, never close one through this rule.
   - Triggers don't close it, so they can be let go and pressed again before the second tap. This
     differs from Blizzard's flyout. LB/RB don't change.
   - Presses on temporary bars (targeting, possess, stance and so on) aren't watched. In combat, they
     don't close it, and if B is on one of those bars, a second tap with the stick centered does.
   - Mouse clicks on a watched button also count. If that button's action runs on the mouse release,
     clicking a ring's own macro with the mouse can close the ring and then reopen it. This is
     accepted.
   - **If not all 32 buttons can be watched** (a button is missing or a call fails), this rule is off.
     The ring keeps today's B override (B only closes it). Nothing is printed and there's no error.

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
Use Blizzard's atlases on plain Sofabound textures. The art doesn't inherit any action button, flyout
or gamepad template, or use their mixins. (The camera hold has its own rule under "Combat & taint
considerations".)

| Part | Atlas (`<shape>` is `circular` or `square`) |
|---|---|
| Background | `gamepad-flyout-<shape>-base` |
| Empty slot | `gamepad-flyout-<shape>-slot-backdrop` |
| Entry frame / highlight | `gamepad-flyout-<shape>-slot-normal` / `-slot-over-border` |
| Icon mask | `gamepad-flyout-<shape>-slot-mask` |
| Direction indicator | `gamepad-flyout-selection-indicator` |
| Selection arrow | `gamepad-largecursor` (21×35) |
| Editor arrows | `common-dropdown-icon-back` / `-next`, plus their `-disabled` versions |
| Editor value box | `common-dropdown-c-button` and its state versions, including hovered and pressed |
| Editor list (changed 2026-12-01, user decision) | Looks like Blizzard's **Settings** dropdown list in controller mode: `common-dropdown-c-bg`, with no radio buttons. The current value's text is gold. Other text is light gray, or white when highlighted. The highlight is a faint gray band (`common-dropdown-customize-mouseover` at 0.15), with the large gold arrow pointing at that row (`gamepad-largecursor-white` tinted with Blizzard's cursor color, else `gamepad-largecursor`; art name corrected from the export in F3). The open list has the gold outline `gamepad-menuproxy-focus-prototype`. The look is the same with the controller and the mouse. Flat versions are used for missing art, never an error. Text must not be clipped. **Note (2026-12-01):** spec 024 replaces the rule that the look is the same with the controller and the mouse. The controller look now shows only with Gamepad UI on. With it off, the list follows spec 024 (AC17). **Note (2026-12-01, 024 F1):** The outline is always drawn solid; it follows Blizzard's focus color setting but not the opacity setting, matching Blizzard's open list in game. |
| Style row focus (changed 2026-12-01, user decision) | The same arrow, pointing at the value box from just left of the back arrow. It doesn't cover the label or the back arrow. It's hidden while the list is open, and replaces the blue row highlight, **on this row only**. If the arrow art is missing, a flat version is used. **Note (2026-12-01):** with spec 024, this arrow also shows only with Gamepad UI on. |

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
  "Style", "Ring", "Flyout" and the checkbox's name and tooltip are Sofabound's text.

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
- **Settings:** `Settings.RegisterProxySetting` with `Settings.VarType.Boolean`, and
  `Settings.CreateCheckbox`. Keep the file's checks on arguments and returned settings. If only the
  proxy setting API is missing, leave out that row and keep the rest of the page.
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
- **Closing on another button:** `IsKeyDown`, checked each frame while a ring is open. It worked in
  game without blocking input (2026-11-30, out of combat). Never use `EnableGamePadButton` with an
  `OnGamePadButtonDown` handler: in game, it blocked jump and abilities even when it returned `true`.
- No new game events are expected. The existing display updates also refresh an open flyout.

## Combat & taint considerations
- **Flyouts must work in combat**: open, aim, use and close.
- **The secure code only changes for item 7** (see "Watching the action bar buttons" below). Apart
  from that, keep the snippets, bindings, protected frames, attributes and click handling in
  `Ring.lua` as they are. The protected ring frame stays at the center of the
  screen, and only the art shown on it differs. Never move that frame to the button. The page order
  is still written only out of combat, through `Ring.SetPageOrder`.
- Item 6's check only reads button states and uses the existing out-of-combat close
  (`Ring.CloseAll`). It adds no input handlers, bindings, hooks or secure code, and no new frames.
- **Watching the action bar buttons (item 7; user decision, 2026-11-30):** the one exception to the
  rule against hooking Blizzard's bars.
  - **Tested in game:** wrapping one button, and then all 32 with a snippet that did nothing, worked
    in and out of combat with no problems reported. Closing a ring this way, and not overriding B,
    weren't part of those tests.
  - **Accepted risk (user decision, 2026-11-30, after the security review):** if Blizzard's press code
    is running tainted, such as because of another addon, the wrap can stop Blizzard's click before it
    runs. Our snippets can't prevent or catch this.
    - In the rare worst case, all four gamepad bars (Jump, Interact and Back too) do nothing until a
      `/reload`, also in combat, with no ring open and possibly with no visible error. Without the
      wrap, some of those actions might still have worked. A lost release could leave an action
      going or a button looking stuck.
    - The review found no normal Blizzard path that causes it, and no way for other players to. It's
      very unlikely with Blizzard's UI alone, and unlikely with most addons. It's more likely with
      addons that change these bars or click their buttons from code.
    - To recover, use the keyboard or mouse if they work, and `/reload` when it's safe. If it happens
      again, turn rings off **and** `/reload` (turning them off alone keeps the wraps), or disable
      Sofabound and `/reload`. If it still happens, check the other addons.
    - Don't try to work around this with `pcall`, hooks, `SetScript` or unwrapping. If even one press
      is unexpectedly lost in normal play, stop and don't release this.
  - Use only `SecureHandlerWrapScript(button, "OnClick", header, pre, post)` with the existing ring
    header, out of combat and once per button per session. It must run after Blizzard has set up its
    Jump, Interact, Inspect and Back clicks (`MainActionBarFrame.lua`, `PostVariableSetUp` /
    `SetupNonbindableActions`), or they'd replace it. After a login or reload in combat, wait until combat ends.
  - Don't use `HookScript`, `SetScript` or `hooksecurefunc` on these buttons. Don't store them as
    framerefs, write fields or attributes on them, or wrap any other Blizzard frame or script.
  - Finding and checking the buttons only reads them. **Don't call methods on them, except** (user
    decision, 2026-11-30) `HasAccessConstraints`, `HasAnyForbiddenAspects`, `IsProtected` and
    `GetScript(…, "OnClick")`. Call these only out of combat, under `pcall`, through our own header's
    methods, and only to check that a button can be wrapped and that its OnClick changed. Never call
    the function `GetScript` returns, or keep it beyond that check.
  - When the pre-body runs, it never cancels or changes the click, and lets Blizzard's click continue
    with the same button. The accepted risk above can still stop the click before the pre-body runs.
    With no ring open, it only checks that and stops, so nothing else runs.
  - The snippets close the ring only with the existing `_ring-closeall`. They only read the
    watched flag and the session attributes, and they don't read the action, macro, target, stick or page.
  - One header attribute says whether all 32 buttons are watched. Insecure code sets it out of combat,
    only once every button is. Until then, the new snippets do nothing and the open snippet overrides
    B as it does today. The close buttons stay for that.
  - Static checks allow the bar frame's name, `SecureHandlerWrapScript` on these buttons, and each
    snippet only where this rule needs them. The open snippet (`PRE_CLICK_SNIPPET`) changes only
    to make the B override conditional and to add 1 to the header's `session` number each time a ring
    opens (user decision, 2026-11-30). Paging and closing don't change that number. The new snippets
    use it with `opener-index` to check that the same session is still open, because one click can
    close and reopen the same ring. The new snippets get their own fingerprints, and no other
    existing snippet's fingerprint changes.
- **Camera hold (both styles; added after the first in-game test, 2026-11-30, user decision):**
  - **Why:** in game, an addon's `OnGamePadStick` handler blocked both sticks whatever it returned.
    The handler in Blizzard's `RadialWheelFrameTemplate` blocked only the camera, in and out of combat.
    Listening with no handler blocked nothing.
  - One shared, **unprotected** frame, made out of combat, inherits that template and holds the camera
    while a ring or flyout is open and during the hold after closing. The hold keeps its current rules:
    it ends when the stick is centered, after 0.5 seconds or when a ring opens. Paging keeps the camera
    held.
  - **While the UI is hidden (Alt-Z; user decision, 2026-11-30):**
    - If a ring is open when the UI is hidden, the camera stays held until the ring closes, followed by
      the usual hold. A second tap and a press that reaches a watched button (item 7), such as A or B,
      still close it, and A and B still do their normal action. Item 6's release check and the window
      check don't run until the UI is shown. (Updated by the user's decision, 2026-11-30. Whether
      the client lets these presses through while the UI is hidden is checked in game.)
    - A ring opened while the UI is hidden might not hold the camera until the UI is shown. If the
      camera is still held from an earlier ring, the new ring keeps it held.
    - In both cases, the camera must turn normally once the ring has closed and the usual hold is over,
      even if the UI is still hidden.
  - The ring frames and the hold frame have no addon stick handler. The snippets and their
    `EnableGamePadStick` calls don't change.
  - A Sofabound XML template replaces the template's `OnLoad`, so `RegisterForTransitions` doesn't run
    and the frame never joins `InputUtil`'s list. If the export or an in-game test shows this can't be
    done, stop and ask the user. Don't run Blizzard's `OnLoad` instead.
  - Keep `EnableGamePadButton(false)` on it, because the template has a button handler that could block
    buttons. Turn stick input on only while the camera should be held.
  - Never replace, hook or wrap the template's stick handler (`ProcessGamepadStickInput`) or its mixin,
    call its methods, or use its other features. Set only the fields it needs to skip its wheel code
    on our own frame. Nothing from the template is ever drawn, and the mouse ignores it.
  - If the template is missing or can't be made, rings still open without holding the camera, with no
    error. Never fall back to an addon stick handler.
  - A static check allows the template's name in only one Lua or XML file. It also bans
    `OnGamePadStick` handlers in all ring code. The "Add slice" picker's handler (`ScrollList.lua`) is
    out of scope.
- The flyout's art is on a plain, **unprotected** child of the protected ring frame, like today's
  ring display. Create every frame it needs out of combat, even for Ring-style rings. Insecure code
  may move this child in combat, but never the protected frame. No protected frame may be anchored
  or parented to it, and it has no click handling. **Check in game** that moving it in combat isn't
  blocked (AC20).
- **Blizzard's action bars are read-only**, apart from the watching rule above. Only read the fields listed above and call the read-only
  widget methods listed above. Never call their mixin methods (such as `GetActiveBar`), write to
  them, hook them, change their parent, or anchor to them. Never change their alpha, so Blizzard's
  dimming of the other bars isn't copied. Never use `GamepadSpellFlyout`, `SpellFlyout` or their
  mixins, or Blizzard's binding groups. Add a static test that allows the bar frame's name only in
  `RingFlyoutButton.lua` (reads) and `RingBarWatch.lua` (the watching rule), and bans all other
  writes and hooks, and the flyout names.
- `GameTooltip` is shared. Use it only through its normal public methods; don't hook it, replace
  its scripts or write fields on it.
- **Editor:** draw the Style row with Sofabound's own frames. Don't inherit
  `DropdownWithSteppersTemplate`, a dropdown template or a stepper button template: the first one's
  `OnLoad` calls `SmartNavigation_*` setters, which Sofabound's smart-navigation rules don't allow
  here. Don't use `Blizzard_Menu` (`MenuUtil`, `Menu`) either. All of the row's frames, including the
  list, are plain, unnamed and unprotected, and are created once, out of combat, with the window. The
  row and list use the editor's existing key bindings, with no new ones, and no new key, gamepad or
  stick handlers.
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
- [ ] AC3: The options page has an "Open rings as flyouts by default" checkbox, off by default, in
  the stated place. It saves `"ring"` or `"flyout"` (never a boolean) in `SofaboundDB.rings.style`.
  If the proxy setting API is missing, the rest of the page still registers. The page builds no
  dropdown.
- [ ] AC4: The editor's D-pad moves slots → Style → panel buttons and back as described. On the
  Style row, Left/Right change only the value (with no wrap), A opens the list, X does nothing, and
  B returns to the tabs. In the list, Up/Down, Left/Right, A, B and the other keys work as described.
  Move mode can't reach the row.
- [ ] AC5: Clicking the editor's arrows changes the style. Arrows at the ends are disabled, Default
  shows the main style and updates with it, and the row is hidden and unclickable under the
  pickers, confirm panel and rename box. Mouse clicks work as described with the list open. It
  closes in every listed case. A new value saves once and plays one sound. Picking the current value
  does neither.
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
  empty slots use nothing, and the secure snippets and bindings are unchanged, apart from item 7.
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

- [ ] AC28: In both styles, the camera hold frame is on exactly while a ring is open (including while
  paging) and during the hold after closing. It's off otherwise, in and out of combat. The only
  exception is a ring opened while the UI is hidden, as described in the camera hold rules. It's shared,
  unprotected and only made out of combat, with no visible art, button input or mouse input. Its
  stick handler is Blizzard's, and its template's `OnLoad` never runs. If the template is missing or
  fails, rings still open with no error. No ring or hold frame has an addon stick handler. The camera
  hold doesn't change `Ring.lua`'s snippets, bindings, attributes or protected frames. Static tests enforce the rules
  above.
- [ ] AC30: In both styles, in and out of combat, a press on any of the 32 watched buttons closes the
  open session after Blizzard's click has run, exactly once, with the click's arguments unchanged.
  Releases, the opening press and presses with no ring open close nothing. A second tap (aimed,
  centered or on an empty slot) does what it does today, and a press that opens another ring leaves it
  open. Paging doesn't affect this. B isn't overridden while all 32 are watched; LB/RB still are. If
  any button can't be watched, B is overridden and works as it does today, the new snippets do
  nothing, and there's no error. Buttons are wrapped once, out of combat, after Blizzard's setup, also
  after a login or reload in combat. Apart from the reads and four methods allowed above, nothing else on Blizzard's frames is
  read, written, hooked or called.
  Static tests enforce the watching rules.
- [ ] AC26 (item 6's check on its own): Out of combat, in both styles, releasing A, B, X, Y or a D-pad
  direction closes the open ring
  once, if the press started while that ring was open. Buttons held when it opens or pages, buttons
  first seen down at the first check after it opens, other buttons, and presses that were partly in
  combat don't close it. A second tap always uses its entry
  first, and opening another ring leaves the new ring open, with `ActionButtonUseKeyDown` on and off.
  If `IsKeyDown` is missing, raises or returns a secret value, nothing closes and there's no error.
  Static tests ban gamepad button handlers.
- [ ] AC32: `ChoiceBox.lua` works with choices that have nothing to do with rings, and two controls
  share no state. A refused choice leaves the value unchanged. It uses no ring code, key bindings,
  secure code, key, gamepad or stick handlers, smart navigation, or Blizzard menu code or templates.

### In-game tests
- [ ] AC19: Out of combat, with the macro in turn on a D-pad slot and a face button slot, and on
  each of the four bars, the flyout opens centered on the tapped button with the matching shape.
  It stays there when the trigger is released. Also check another bar page, a changed bar scale or
  UI scale, the compact layout, and a bar near the screen edge.
- [ ] AC20: **In combat**, a flyout opens at the tapped button. Aiming shows the right tooltip, the
  second tap uses the right item or spell, and B closes the flyout (it also does its normal action). The camera stays still while
  aiming and doesn't jump after closing. There are no Lua errors, "Interface action failed"
  messages or `ADDON_ACTION_BLOCKED`.
- [ ] AC21: Beside a real Blizzard controller flyout, if the character has one, the art, size and
  tooltip position look the same. Item, spell, toy and pet tooltips are correct, or show just the
  name. Check a mount tooltip too, and using the mount if the character can ride (otherwise note
  that as deferred, as in spec 015).
- [ ] AC22: With the macro on two visible slots, the flyout opens at the tapped one
  (`ActionButtonUseKeyDown` = 1). With it only on a keyboard bar or a hidden bar, the flyout opens
  at the center of the screen if the macro can be triggered there.
- [ ] AC23: A turns "Open rings as flyouts by default" on and off on the options page, with no list
  and no blocked-action messages. D-pad left/right changes "Style" in the editor, which looks like
  Blizzard's steppers. A or a click on the box opens its list. A value can be chosen with the D-pad and
  A or with the mouse, and B cancels. The "no list" above is only about the options page. Both choices
  survive `/reload`. The default and a ring's own style each take effect. After changing them, the options window, Escape and the action bars work with no
  blocked-action messages. The list and the row's arrow match "Art", beside Blizzard's Settings list.
- [ ] AC24: LB/RB do nothing in a flyout, including their normal game actions. They skip flyouts
  when paging between Ring-style rings, which otherwise look and work as before. Changing the main
  setting during combat, if the options page can be opened then, takes effect after combat.
- [ ] AC25: After using a flyout in and out of combat, Blizzard's action bars, flyouts and tooltips
  still work, including paging, the trigger bars and Edit Mode. The flyout's tooltip never stays on
  screen after it closes.

- [ ] AC27: Out of combat, in both styles, jumping, using an ability (also with a trigger held) or
  opening a Blizzard flyout closes the ring, and each still does its normal action. Holding and
  releasing a trigger doesn't close it, and neither does the press that opens it. The second tap
  still uses the entry, also from a trigger bar and with `ActionButtonUseKeyDown` off. In combat, a
  press on a temporary bar leaves it open, and it doesn't close when combat ends. AC31 covers presses
  on the four main bars. No blocked-action messages or Lua errors.

- [ ] AC31: In both styles, in and out of combat, with a ring open: a skill on each of the four bars
  (no trigger, LT, RT and LT+RT) works on the **first** press and closes the ring, including LT+B.
  Jump, interact and B without a trigger do the same. The second tap still uses its entry once and
  doesn't reopen the ring, also from each trigger bar and after letting go of the triggers. Opening
  another ring or a Blizzard flyout works. With no ring open, and after a long session, the action
  bars, page changes, Blizzard's flyouts, Edit Mode, action bar editing, placing a ring's macro,
  switching input devices, Escape and Blizzard's popups all work, with no blocked-action messages or
  Lua errors. This also holds after a `/reload` in combat.
- [ ] AC29: In both styles, in and out of combat, with a ring open: the left stick moves the character,
  the right stick aims with no camera movement, and both work together. Jump and abilities work. After
  closing (second tap, B or another button), the camera stays still until the stick is centered or
  about 0.5 seconds pass, then turns normally. This also works after paging, after `/reload`, and after
  switching between the controller and the mouse and keyboard with a ring closed. Blizzard's ping wheel
  (if it can be opened), controller flyouts, action bars, Options and Escape still work afterwards. No
  blocked-action messages or Lua errors.

## Open questions
None blocking. Two things need an in-game check: moving the unprotected art in combat (AC20), and
the mount, toy and pet tooltip calls (AC21, which have a fallback). If AC20's move is blocked, stop
and ask the user before changing the secure code or the flyout's position.
