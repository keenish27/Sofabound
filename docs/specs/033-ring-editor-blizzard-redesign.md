# 033: Ring editor and pickers in Blizzard's Forever design language

Status: Built (approved 2026-12-10; look revised and approved by the user from an in-game mockup, 2026-12-12)
Client: 16001
Version bump: minor (0.9.4 → 0.10.0) (user decision, 2026-12-13; was patch to 0.9.5)
Major UI change: yes (reworks the ring editor window, its ring list, slot grid, buttons, the Add slice
picker, the Place on Action Bar flow and its Place panel, the confirm and rename panels, focus looks and footer prompts)

## Goal

The ring editor and its pickers look and behave like Blizzard's own Forever windows (the Macro window,
the Equipment Manager, the Collections and Mount Journal), so Sofabound feels like part of the game.
Raised by the user on 2026-12-09: today's editor doesn't fit Blizzard's look or menus.

## User stories

- As a player, the ring editor reads like the Macro window: my rings on the left as Equipment Manager
  set cards, the selected ring's icon, name and slots on the right, and the buttons where the Macro
  window has them.
- As a controller player, adding a slice works like browsing the Mount Journal: icon side tabs for the
  categories (LB/RB), big rows, and the slot I'm filling still visible beside the list.
- As a controller player, I place a ring the way the spellbook places a spell: press Y, then hold a
  trigger and press the slot's button on my real gamepad action bar. Whatever was there is held, so I
  can put it on another slot, unbind it, or cancel everything.
- As a mouse player, I drag a ring card onto any action bar, as I drag spells from the spellbook.
- As any player, the Add slice picker never covers the slot grid, and renaming, clearing and deleting ask in a
  centred dialog like Blizzard's.

## Behavior

Everything not named here works as today: ring data, every edit through the `Rings` API, red
refusals (spec 032), drag and drop (spec 018), the Style row (spec 023), the focus arrow (spec 024),
the footer component, key bindings and combat rules (spec 011), Escape and Alt-Z. Where this spec
and an earlier one disagree about looks, layout, focus or footer wording, this spec wins.

### Editor window
1. Fixed **640×456** (`ButtonFrameTemplate`, as spec 013). It never grows or widens for any picker
   (removes `PICKER_EXTRA_W` and the extra button row of specs 016, 030, 031).
2. Sits **left of centre** and doesn't move while open: its left edge is (640 + 410) / 2 left of the
   screen's centre, so the 410 px Add slice popup fits beside it. Top edge as today. (Like Blizzard's Macro
   window, which opens on the left with its popup docked right.)
3. Left: ring list as **Equipment Manager set cards**, then **New Ring** at the bottom of the list
   (hidden at 8 rings, spec 012). Right: a **header** (ring icon, name, slot count), the **4×2 slot
   grid**, the **Style row**, and a **bottom strip**: Delete, Clear at bottom left; Change Name
   at bottom right. The red **Back** button and the **Place on Action Bar** button are removed
   (placing starts from Y, like the spellbook's footer prompt; user decision, 2026-12-10).
4. Empty slots show only the slot background and grey "Empty" (`EMPTY`): no "+", and no slot numbers
   on any slot.

### Popups: the docked Add slice picker and the centred dialog
5. The **Add slice picker** opens in a popup **docked to the editor's right edge**, and never covers the slot
   grid. **Rename, Delete and Clear** open in **one matching dialog centred on the screen**, with the look of
   Blizzard's standard popup (user decision, 2026-12-14; they were docked before). The dialog covers part of
   the slot grid while it's open. Only one is open at a time, and the editor never moves or changes size.
   Below, "popup" means either one.
6. While a popup is open the editor's contents are dimmed. The one control it's about stays bright
   with its gold glow: the target slot (Add), the selected ring card (Rename, Delete, Clear). Placing uses
   neither (behavior 17).
7. B (or the popup's Cancel / No) closes the popup and returns focus to where it was opened. A mouse
   click on the dimmed editor closes the popup like B, except: the close X closes everything, and a
   drop (a release or click while carrying something, spec 018) onto a slot or a ring card closes the
   popup first, then lands as in browse. Escape, combat and Alt-Z close the whole editor, popup
   included. The dialog swallows clicks and drops on itself: it stays open and nothing lands on the slots
   behind it. Clicks outside both the editor and the dialog do what they normally do.
   - **Escape closes the whole editor even with a popup open** (`UISpecialFrames`, as today). User
     decision (2026-12-09), keeping Sofabound's way: Blizzard closes dialogs first, but that would mean
     hooking Blizzard's Escape handling. Any change belongs in a separate spec. One exception, as before:
     while the Rename box has the cursor, Escape goes to the box and closes only Rename (behavior 23).
   - **Popup buttons (Yes / No / Accept / Cancel) get no A/B key icons**; the footer shows the keys.
     User decision (2026-12-09), keeping Sofabound's way: Blizzard's `GamepadMode.AddGamepadIconToButton`
     is off limits (CLAUDE.md); icons through `ControllerUI.NewKeyIcon` could come in a later cleanup spec.
8. **Drops on ring cards** carry over spec 018's drop onto a ring tab: a drop on a card selects that
   ring, then adds to it (same refusals, red). New Ring is not a drop target.
9. **Focus after each action:**
   - Rename Accept: focus returns to Change Name.
   - Delete Yes: focus goes to the card now selected (the next ring, else the previous), or to New Ring
     when none are left.
   - Clear Yes: focus stays on Clear, now disabled, with A dimmed in the footer.
   - New Ring: creates the ring at once with an automatic ID and selects and focuses its card, with no
     name popup, as today (`RingEditor.lua:895-906`). User decision (2026-12-09), keeping Sofabound's
     way: Blizzard's New Set opens a name popup first; Sofabound's rings already get a valid ID and can
     be renamed with Change Name.
   - LB/RB in browse keep selecting the previous / next ring (spec 011) in every browse area, New Ring
     included, and LT/RT stay unbound. User decision (2026-12-09), keeping Sofabound's way: Blizzard
     uses LT/RT for switching frames (`Blizzard_GamepadSharedUtility/FrameControlsManager.lua:183-184`).

### Add slice picker (in the docked popup)
10. Opens from A (or a click) on an empty slot, on the last category used since the editor opened (Items the first
    time; user decision, 2026-12-12), focused on the first row that can be added.
11. **Categories** are icon side tabs down the popup's right edge, top to bottom: Items, Gear, Spells,
    Professions, Mounts, Pets, Toys, Emotes. LB/RB step through them **without wrapping**; the mouse
    clicks a tab; each tab's name is its tooltip. The LB key icon sits centred above the first
    tab and RB below the last (Blizzard's vertical tab indicators), Gamepad UI on only, dimmed at
    either end. The header shows the category name and "Add a slice to <ring>". A category change
    plays `SOUNDKIT.UI_TOYBOX_TABS` (Forever's Collections tab sound), from LB/RB or a click alike.
12. **Rows** look like Mount Journal rows: icon, name (up to 2 lines), stack count on the icon when
    above 1, sorted by name. D-pad up/down moves; the right stick scrolls (spec 020, unchanged).
13. Rows **already in the ring** are greyed with "In Ring" at the row's right end, but still take A,
    which gives the red duplicate refusal (spec 032) and keeps the picker on that row.
14. A adds the row: the popup closes and focus goes to the new slot. Any other refusal also stays on
    the row. No search box (user decision, 2026-12-09).

### Place on Action Bar (Blizzard's bind flow on the real bar; replaces spec 016's slot picker)
User decisions (2026-12-10): place the way Blizzard's spellbook and Macro window do on the gamepad
action bar. The player holds a trigger and presses the slot's button on Blizzard's **real** bar. A
replaced action is held, as in Blizzard's flow. Mouse players drag the ring card onto a bar. This
replaces the place-picker mockups A to D and spec 016's on-screen slot grid. Blizzard's own edit frame
stays off limits (calling `GamepadActionBarEditFrame:BindMacro` tainted it, spec 011). Sofabound copies
its flow with its own frames and never draws on, over, or in place of Blizzard's bar.
15. **Start:** Y on a card or slot (footer prompt "Place on Action Bar"), out of combat. There is no
    Place on Action Bar button. The macro is made or updated first (spec 009 rules, refusal red). If
    Blizzard's gamepad action bar isn't in use (Gamepad UI off, so `RingBarActions.Available()` is
    false), Y gives a red refusal that says to drag the ring card onto a bar instead, and nothing opens.
16. **Mouse:** dragging a ring card puts its macro on the cursor and the game takes the drop on any
    action bar (spec 018's ring drag, unchanged). There's no click path to place.
17. **Placing:** the **Place panel** (Design) opens near the screen's centre, like Blizzard's spellbook
    bind dialog, and the **editor is hidden** while it's open (user decision, 2026-12-12: it should look
    like Blizzard's dialog, not a side card). This hide isn't a close: the selected ring, the focus and
    the window's place are kept. The editor comes back when placing ends by a placement, X or B; after
    Escape, Alt-Z or combat it stays closed. Sofabound override-binds
    the 8 keys of `GAMEPADACTIONBUTTON1..8` (looked up with `GetBindingKey`) to its own plain buttons
    while placing, and frees them when placing ends. The triggers and the shoulders stay unbound, so
    holding LT, RT or both switches Blizzard's real bar as in play (probe P10). Blizzard pages the bar
    with LB+RB and D-pad left or right, which are two of the 8 keys. So they're let go while Blizzard's
    Shortcuts bar (LB+RB) is the active bar, and taken back once it isn't and both are up (probe P11,
    F2). The other 6 stay bound. There they count as locked slots, except that B and X keep their footer
    actions (18). Read from the export, not seen in game: while a stance bar replaces the Top bar, it stays the
    active bar with LB+RB held, so D-pad left and right act on its slots and don't page, in play too.
18. **A press** of one of the 8 keys, read at the press:
    - The slot is the button at that index on the bar Blizzard shows as active
      (`GamepadMainActionBarFrame.PageUnit:GetActiveBar()`, read only; its button's `GetID()` is the
      storage slot, probe P9). If that read fails, Sofabound works it out from the held triggers
      (`IsKeyDown`) and the shown page with `RingBarLayout.StorageSlot`.
    - **Locked slot** (storage 0 or rejected by `C_GamepadUI.IsValidGamepadActionStorageSlotIndex`,
      e.g. the Top bar's face buttons, or an override, vehicle or possess bar): with no trigger held,
      B and X do their footer actions (below); any other locked press gives spec 016's locked refusal
      in red. Nothing is placed.
    - **Empty slot:** the held thing (the ring at first) goes there. If that was the ring, placing ends
      as a success: spec 016's "placed" chat line, the panel closes, the editor returns, focus returns to where Y was
      pressed. If it was a held action, Blizzard's flow ends the same way, with no chat line.
    - **Occupied slot:** the held thing goes there and the old action becomes **held**: the panel
      shows it (Holding state). Blizzard's order: pick the old action up, record its cursor info,
      clear the cursor, place, re-pick the old action by type later (spell, item, macro, pet action,
      flyout, equipment set, as Blizzard's table, `ActionBarEditFrame.lua:917-925`). A type Sofabound
      can't re-pick (a mount: cursor type `mount`, P12; any other type outside that list) gives a red
      refusal, and the slot is left as it was.
    - **Slot already holding this ring** while placing the ring: the ring there is picked up and held
      instead. So the player can move it (place it elsewhere) or remove it (X Unbind). This is
      Blizzard's edit-mode pick-up, and it replaces spec 016's X Remove.
19. **Holding** (an action or the ring is held, nothing on the game cursor): trigger + button places it
    as in 18, and an occupied target hands the next action over, chain-style, as Blizzard does.
    **X** (no trigger) = **Unbind**: the held thing is dropped and is now on no slot. Placing ends,
    the panel closes, the editor returns, and the chat line says what was unbound (the ring: spec 016's "removed" line).
    X refuses the two actions Blizzard's flow won't unbind, in red (`ERR_GAMEPAD_CANNOT_CLEAR_ACTION`),
    and they stay held: a pet action while `PetHasActionBar()`, and the hunter aspects flyout (ID 253)
    (`ActionBindingUtil.lua:293-308`; user decision, 2026-12-12).
    **B** (no trigger) = **Cancel**: every change since Y is undone in reverse order, so the bar is as
    it was before Y. Placing ends.
20. **B** with nothing held = **Back**: placing ends with nothing changed.
21. Escape, Alt-Z or the panel closing for any other reason while holding does what
    Cancel does, out of combat. **Combat starting while holding:** the restore runs from the
    `PLAYER_REGEN_DISABLED` handler, before lockdown (probe P13). If it can't run, the held action
    stays off the bar and a red line names it. Blizzard's own flow drops a held action on close too.
22. Sounds and messages: refusals red (spec 032); success and unbind lines in chat (spec 016's
    lines). Sounds are in the Design.

### Rename and confirms (in the centred dialog)
23. Rename: the prompt, the `InputBoxTemplate` box (8 letters or digits, prefilled) and Accept / Cancel, all
    centred, in that order, with room kept for two red refusal lines between the box and the buttons. Rules,
    Enter/Escape and the refusal line in the dialog as today.
24. Delete / Clear: today's question text, centred, then Yes / No. Clear on an empty ring is disabled and
    does nothing, as today.

### Move mode
25. The held slot shows Blizzard's picked-up look: its icon desaturated plus the action button's
    pressed frame (`UI-HUD-ActionBar-IconFrame-Down`). The green `HELD_COLOR` tint is removed (user
    decision, 2026-12-09). The target slot glows gold as today. A mouse slice drag (spec 018) uses
    the same held look.

## Design

From the ui-designer's consult (2026-12-09), the user's local mockups (not in the repo), and the
user's decisions in the interview. The mockups are CSS stand-ins: fonts come from Blizzard font
objects and controller key icons from `ControllerUI.LookupAtlas`, never invented art. Every atlas goes
on a plain Sofabound texture, checked with `ControllerUI.HasAtlas` when made; a missing atlas gives the
listed fallback, never an error. Export paths are under `.../BlizzardInterfaceCode/Interface/AddOns/`.

### Layout (pixels, from the window's top left)

**Editor** `ButtonFrameTemplate`, 640×456, strata DIALOG, title "Sofabound Rings". Portrait: the
selected ring's icon, or the question mark with no ring. Content starts 60 px down.

**Ring list** `InsetFrameTemplate` at (8, -58), 200×358. Cards 194×44, stacked from the inset's top
with no gap, copying `GearSetButtonTemplate` (`Blizzard_UIPanels_Game/Camelot/PaperDollFrame.xml:209-265`):
- 36 px ring icon at x 4 in `UI-Character-Info-OutfitIcon-Frame` (atlas size), **outside** the card
  art; card art `UI-Character-Info-OutfitCard`, 152×49, from x 42.
- Name in `GameFontNormalLeft` at x 55, 98 wide, up to 2 lines. No slot count on the card.
- **New Ring** (copy of New Set, `PaperDollFrame.xml:17-44, 513-524`): 180×34, anchored to the
  inset's bottom, 6 px up; background `common-button-tertiary-*` by state; `UI-Character-Info-Icon-Add`
  13 px from the left; "New Ring" in `GameFontGreen` 35 px from the left. With 7 rings:
  7×44 + 6 + 34 = 348 ≤ 352.

**Header** 44 px ring icon in slot art (`UI-HUD-ActionBar-IconFrame-Background` + `-IconFrame`) at
(216, -64); name in `GameFontNormalLarge`, one line, 340 wide, at (274, -68); slot count under it in
`GameFontHighlightSmall` (the Macro window's fonts, `Blizzard_MacroUI.xml:67, 78`). Takes no focus or
clicks.

**Slot grid** `InsetFrameTemplate` at (216, -120), 416×180. Cells 96×84 at a 102×86 pitch from
(224, -128). 44 px icon with `UI-HUD-ActionBar-IconFrame-Background` behind and `UI-HUD-ActionBar-IconFrame`
over (2 px past the icon). Name under it in `GameFontHighlightSmall`, 92 wide, up to 2 lines, ellipsis.
Empty: background only, plus `EMPTY` in `GameFontDisableSmall`.

**Style row** unchanged control (ChoiceBox), at (216, -312), 416 wide; its list opens below, or above
when it wouldn't fit (ChoiceBox's rule).

**Bottom strip** `UIPanelButtonTemplate`, 22 tall, the template's own GameFontNormal / Highlight /
Disable (`Blizzard_SharedXML/SecureUIPanelTemplates.xml:82-84`). Width: text width + 40, at least 80
(Blizzard's fit rule, computed by us). Order like the Macro window (`Blizzard_MacroUI.xml:213-240`),
with more room to the border than its 4 px (user feedback, 2026-12-12): Delete at BOTTOMLEFT (10, 10),
Clear 2 px right of it; Change Name at BOTTOMRIGHT (-11, 10).

**Focus glow** (user feedback, 2026-12-12), Gamepad UI on only. A plain Sofabound texture that copies
Blizzard's window glow (`Blizzard_SharedXMLBase/FocusEffects.lua:7-23`, `FocusEffectTemplates.xml`); no
`FocusFramesInterfaceTemplate`, and Blizzard's own `FrameGlow` is never used. Coloured by the CVar
`GamepadFocusStateColor` through `ChoiceBox.OutlineColor`, always solid, mouse off. One window has it at a time:

| Window | Atlas | Texture scale | Offsets (TOPLEFT; BOTTOMRIGHT) | Frame level |
|---|---|---|---|---|
| Editor, no popup open | `gamepad-uiframemetal-largeportrait-focus` | 0.5 | (-20, 24); (14, -14) from its `NineSlice` | 505 (the border is 500) |
| Docked popup (Add), while open | `gamepad-uiframemetal-focus` | 0.5 | (-7, 3); (6, -3) | one below the popup, so its border covers the glow's inner edge |
| Centred dialog, while open | `gamepad-uiframediamondmetal-focus-small` | 1 | (-6, 6); (6, -6), as Blizzard's popups (`SharedUIPanelTemplates.xml:510-521`) | one below the dialog |
| Place panel, and its title box | `gamepad-uiframediamondmetal-focus-small` | 1 (Blizzard scales only window glows) | (-6, 6); (6, -6) | one below each |

Blizzard has no glow entry for the docked popup's border; those offsets were measured in game.

**Docked popup** (Add slice picker only) one Sofabound frame, child of the editor, TOPLEFT to the editor's TOPRIGHT (0, 0;
Blizzard's gear popup uses y 5, tune in game). Look: black 0.8 colour texture inset 7 px
(`SharedUIPanelTemplates.xml:1725-1732`) under a border of plain textures with `SelectionFrameTemplate`'s
atlases: corners `macropopup-topleft`, `-topright`, `-bottomleft` (atlas size); edges `_macropopup-top`
and `_macropopup-bottom` tiled across, `!macropopup-left` and `!macropopup-right` tiled down;
bottom-right `macropopup-bottomright` when the popup has buttons, else `macropopup-bottomright-nobuttons`.
**No Blizzard template is inherited** (`SelectionFrameTemplate` is border-only, adds `frameLevel="500"`
and `setAllPoints`, and its buttons call global handlers). Size: 360 wide plus side tabs
overhanging about 50 (about 410 in all), full editor height. Dim (docked popup and centred dialog): black
0.45 plain texture over the editor's contents, under the popup; the control the
popup is about drawn above it.

**Add slice picker**
- Header: category name centred at y -16 in `GameFontNormalLarge`; "Add a slice to <ring>" centred
  at y -40 in `GameFontHighlightSmall`. (Slot numbers no longer show, so the subheading doesn't name
  one.)
- Optional note (`RingPicker.Note`): up to two lines in `GameFontDisableSmall`, in a fixed 26 px from y -70
  (user decision, 2026-12-13: the Gear note needs two). The popup's top border art is 68 px tall and has a
  divider at 59-66 px, so the note starts under that (F3). With a note the list starts at y -96 instead of
  -58; without one the list covers the divider.
- List: `InsetFrameTemplate` from (12, -58) to (-12, 44) from the bottom right, today's ScrollList
  inside, 3 px in on every side so it clears the inset's border, as in the approved mockup (user
  decision, 2026-12-13), bar on the right. Rows copy `MountListButtonTemplate` (`Blizzard_Collections/Mainline/Blizzard_MountCollection.xml:80-128`):
  46 tall; 38 px icon at the left, outside the background; `PetList-ButtonBackground` from 42 px to
  the list's content width (the inset minus those 6 px and `ScrollList.RESERVED`), never under the scroll bar; name in `GameFontNormal` 10 px after the icon, up to 2 lines; stack count on the
  icon's bottom right in `NumberFontNormal`, only above 1.
- Cancel (`CANCEL`) 78×22 at BOTTOMRIGHT (-11, 13).
- Side tabs, copying Forever's Collections tabs: container at the popup's TOPRIGHT
  (`Blizzard_Collections/Camelot/Blizzard_CollectionsTabs.xml:13-19`); first tab at y -32, each next
  2 px below (`Blizzard_Collections/Shared/Blizzard_Collections.lua:128, 134`); size from the atlas,
  width × (height − 5) (`SharedUIPanelTemplates.lua:311-320`). Plain frames: `common-sidetab`
  (BACKGROUND), always shown; on the selected tab `common-sidetab-selected` **over** it and the icon (OVERLAY), never
  swapped for it, or the tab loses its bronze border; mouse-over `common-sidetab-hover` (HIGHLIGHT layer). These and
  the mask are at atlas size, centred on the tab. Tabs start 5 px inside the popup's right edge, so they touch its border. Tabs draw at **scale 0.8** (P3 failed at full size; user decision 2026-12-10): 44×44 each, 2 px gap → about 46 px pitch, so 32 + 8 × 46 + 26 = 426 ≤ 456, LB icon in the 32 px above the first tab. Icon 50×50 (40 at that scale),
  texcoords 0.03125–0.96875, masked by `common-sidetab-mask`, icon centred (-4, 0)
  (`SharedUIPanelTemplates.xml:1008-1053`). Tooltip with `GameTooltip`, ANCHOR_RIGHT (-4, -4).
  Icon moves (+1, -1) while pressed. A category change, from a click or LB/RB, plays
  `SOUNDKIT.UI_TOYBOX_TABS` (`Blizzard_Collections/Shared/Blizzard_Collections.lua:5-7`).
- LB / RB indicators: `ControllerUI.NewKeyIcon`, 26 px, LB centred above the first side tab and RB
  centred below the last, as Blizzard's vertical tab indicators
  (`Blizzard_GamepadSharedUtility/Tab/TabIndicators.lua:80-82`) and Sofabound's `TabSwitch.lua:234-236`.
  Gamepad UI on only; dimmed at either end.

  | Tab | Icon | Blizzard use |
  |---|---|---|
  | Items | `Interface/Icons/Inv_misc_bag_08` | backpack portrait, `Blizzard_UIPanels_Game/Mainline/ContainerFrame.lua:938` |
  | Gear | `Interface/ICONS/UI_Transmog_ShowEquippedGear` | `Blizzard_Collections.lua:80` |
  | Spells | `Interface/Icons/INV_Misc_Book_09` | not in the export: probe P2 |
  | Professions | `Interface/ICONS/INV_SideTab_Professions_c60` | `Blizzard_Professions/Camelot/Blizzard_ProfessionsFrame.xml:17` |
  | Mounts (`MOUNTS`) | `Interface/ICONS/INV_Horse3Saddle008_Chestnut` | `Blizzard_Collections.lua:76` |
  | Pets (`PET_JOURNAL`) | `Interface/ICONS/INV_ArfusPet_Classic` | `Blizzard_Collections.lua:77` |
  | Toys (`TOY_BOX`) | `Interface/ICONS/INV_SideTab_ToyBox_c60` | `Blizzard_Collections.lua:78` |
  | Emotes | file ID 3750314 | confirmed in game (spec 030) |

**Place panel** (user decision, 2026-12-12, replacing the 2026-12-10 side panel). A copy of the look of
Blizzard's spellbook bind dialog (`GamepadActionBarEditBindingsInfoFrameTemplate`,
`Blizzard_GamepadActionBars/ActionBarEditFrame.xml:4-72, 131-136`) made from Sofabound's own frames and
textures: no template is inherited, and nothing is drawn on or over Blizzard's bar.
- Frame: a child of `UIParent`, strata DIALOG, 485×180, its centre 75 px above the screen's centre. While
  holding it is 205 tall and grows downwards (the top edge stays put).
- Border: plain textures `UI-Frame-DiamondMetal-Corner*` (atlas size), `_UI-Frame-DiamondMetal-Edge*` tiled
  across and `!UI-Frame-DiamondMetal-Edge*` tiled down (`NineSliceLayouts.lua:157-167`). Background
  `Interface\DialogFrame\UI-DialogBox-Background`, tiled, inset 7.
- Title box: centred on the panel's TOP (0, -7), same border, background `UI-DialogBox-Background-Dark`.
  `GAMEPAD_EDIT_FRAME_BIND_INFO_FRAME_TITLE` in `GameFontNormalLarge2`, centred; the box is the text's
  size + 60 × + 34. On Forever it reads "Bind to Action Bar" (P7); fallback "Place on Action Bar".
- Instruction: `GAMEPAD_EDIT_FRAME_BIND_INFO_FRAME_BIND_INSTRUCTION` in `GameFontNormalLarge`, white
  (`WHITE_FONT_COLOR`), TOP y -50. It reads "Press the button combination you want to use for:" (P7).
  Fallback "Hold LT, RT or both, then press a button."
- Action: name in `GameFontNormalLarge2`, its centre at y -95, 440 wide, one line, ellipsis; under it,
  10 px down, a bare 40×40 icon. Placing the ring: "Ring <ID>" and the ring's icon. Holding: the held
  action's name and icon (`RingBarActions`' existing lookups); the title and instruction stay.
- Status line (holding only): 10 px under the icon, `GameFontHighlightSmall`, centred, 440 wide:
  "Ring <ID> is placed. Place this action somewhere else or unbind it." When the ring itself was picked
  up: "Place Ring <ID> somewhere else or unbind it."
- Tooltip: a held spell or item shows its `GameTooltip`, TOPLEFT at the panel's TOPRIGHT (5, -15), as in
  Blizzard's dialog (`ActionBarEditFrame.lua:183-187`); it hides with the panel. The ring and other types have none.
- No buttons: Blizzard's has none, and placing only starts with the Gamepad UI on, so the footer's B and X
  are always there.
- Footer: TOPLEFT at the panel's BOTTOMLEFT (0, -2), Blizzard's side, not centred like the editor's.
- No "Page N" line: the real bar shows its own page numbers. (Whether they show while a trigger is held
  goes in the test plan.)
- No sound for placing or unbinding: nothing in `Blizzard_GamepadActionBars` plays one. The editor's own
  show and hide sounds play as it hides and returns.

**Centred dialog** (Rename, Delete, Clear; user decision, 2026-12-14). A copy of the look of Blizzard's
standard popup (`Blizzard_StaticPopup_Game/GameDialog.xml`, `GameDialog.lua`) made from Sofabound's own
frames: no template is inherited, and `StaticPopup_Show` is never called.
- Frame: a child of the editor, strata DIALOG, level 520 (dim 510, raised card 511), CENTER on `UIParent`'s
  CENTER, clamped, mouse on. 320 wide; Delete and Clear 110 tall, Rename 136. The sizes are fixed.
- Border and background: the Place panel's `UI-Frame-DiamondMetal-*` pieces over
  `UI-DialogBox-Background-Dark`, tiled, inset 7.
- Delete / Clear: the question in `GameFontHighlight`, centred both ways in 290×48 at TOP (0, -16).
- Rename: the prompt in `GameFontHighlight`, centred, 290 wide, TOP (0, -16); the box 131×20 at TOPLEFT
  (97, -38) (its art sticks out 5 px on the left, so this centres what is seen); the refusal in
  `GameFontRedSmall`, centred, 290×26 at TOP (0, -64), up to two lines.
- Buttons: `UIPanelButtonTemplate`, 120×22, 10 apart, at BOTTOM (-65, 16) and (65, 16); Accept or Yes on
  the left.
- Footer: its own, TOP to the dialog's BOTTOM (0, -4). The editor's footer is hidden while the dialog is open.
- No focus arrow, close X or warning icon.

### Art table

| Part | Atlas / texture | Fallback |
|---|---|---|
| Card | `UI-Character-Info-OutfitCard` | today's flat cell |
| Card hover / focus | `UI-Character-Info-OutfitCard-Hover` (Blizzard shows it under the gamepad cursor) | ChoiceBox band |
| Card selected | `UI-Character-Info-OutfitCard-Selected` | `SELECTED_COLOR` |
| Card icon frame | `UI-Character-Info-OutfitIcon-Frame` | none |
| New Ring | `common-button-tertiary-normal`, `-hover`, `-pressed`, `-disabled`; `UI-Character-Info-Icon-Add` | flat cell with green text; text only |
| Slots | `UI-HUD-ActionBar-IconFrame`, `-Background`, `-Mouseover` (unchanged) | as today |
| Held slot | icon desaturated + `UI-HUD-ActionBar-IconFrame-Down` | desaturation only |
| Picker row | `PetList-ButtonBackground` | `CELL_COLOR` |
| Row hover / focus | `PetList-ButtonHighlight` (`Blizzard_MountCollection.xml:183`) | ChoiceBox band |
| In-ring row | icon desaturated at alpha 0.25, name `GameFontDisable`, "In Ring" `GameFontDisableSmall` at the row's RIGHT (-10, 0), the name narrowed to clear it (it didn't fit on the icon, 2026-12-12) | — |
| Side tabs | `common-sidetab`, `-selected`, `-hover`, `-mask` | flat 44×44 cells, gold edge when selected, no mask |
| Focus glow | `gamepad-uiframemetal-largeportrait-focus`, `gamepad-uiframemetal-focus`, `gamepad-uiframediamondmetal-focus-small` | none |
| Place panel | `UI-Frame-DiamondMetal-*`, `UI-DialogBox-Background`, `-Dark` | `InsetFrameTemplate` panel over the black background |
| Docked popup | `macropopup-*`, black 0.8 background | `InsetFrameTemplate` panel over the black background |
| Centred dialog | `UI-Frame-DiamondMetal-*`, `UI-DialogBox-Background-Dark` | `InsetFrameTemplate` panel over the black background |
| Focus arrow | `gamepad-largecursor-white` (unchanged) | as today |

**Removed:** `auctionhouse-nav-button-select` on ring rows, the "+" on slots and on Add ring, slot
numbers, `PanelTopTabButtonTemplate` picker tabs, `HELD_COLOR`, the Back button, `PICKER_EXTRA_W`, the
Place on Action Bar button, and all of `RingBarPicker`'s art (`gamepad-actionbar-numericalpage-*`,
`-focus-bg-section`, `-slot-frame-select`, lock and permabound art, `CircleMask` / `SquareMask`, bar
label glyphs).

**Sounds:** a category change (Add picker side tabs, click or LB/RB) `SOUNDKIT.UI_TOYBOX_TABS`; placing and unbinding play none (as Blizzard); the editor shows with
`SOUNDKIT.IG_CHARACTER_INFO_OPEN` and hides with `SOUNDKIT.IG_CHARACTER_INFO_CLOSE`, as the Macro
window (`Blizzard_MacroUI/Blizzard_MacroUI.lua:113, 123`); the docked popup shows with
`SOUNDKIT.IG_CHARACTER_INFO_OPEN` (`Blizzard_MacroUI/Blizzard_MacroIconSelector.lua:11`), and its Cancel plays
`SOUNDKIT.GS_TITLE_OPTION_OK`; the centred dialog shows with `SOUNDKIT.IG_MAINMENU_OPEN` and closes with
`SOUNDKIT.IG_MAINMENU_CLOSE`, and its buttons play nothing, as Blizzard's popups (`GameDialog.lua:758, 769`).
Neither has an extra close sound when the editor's own close hides it. Style stepper unchanged.

### Wording

| String | Source |
|---|---|
| Title "Sofabound Rings" | new, Title Case like Blizzard titles |
| "New Ring" | new, copies New Set (`PAPERDOLL_NEWEQUIPMENTSET`) |
| Slot count | "5/8 Slots Used", the form of `MACROFRAME_CHAR_LIMIT` ("%d/255 Characters Used", P5) |
| "Empty" | `EMPTY` |
| "Delete" | `DELETE` |
| "Clear", "Change Name", "Place on Action Bar" (footer Y label only), "In Ring", "Add a slice to <ring>", "Ring <ID>", the held status lines | new (Change Name copies `CHANGE_MACRO_NAME_ICON`) |
| Place panel title, instruction | `GAMEPAD_EDIT_FRAME_BIND_INFO_FRAME_TITLE`, `GAMEPAD_EDIT_FRAME_BIND_INFO_FRAME_BIND_INSTRUCTION` (probe P7) |
| Placing footer | `FRAME_ACTION_BACK`, `FRAME_ACTION_UNBIND`, `FRAME_ACTION_CANCEL` (Blizzard's `bindingModeFooter`, `ActionBarEditFrame.lua:157-179`, minus its Y "Edit Action Bar"; probe P7) |
| Rename prompt | "Enter Ring Name (Max 8 Letters or Digits):", the form of `MACRO_POPUP_TEXT` ("Enter Macro Name (Max 16 Characters):", P5) |
| Accept / Cancel (Rename), Yes / No (Delete, Clear), Cancel (Add) | `ACCEPT` / `CANCEL`, `YES` / `NO`, `CANCEL`, as Blizzard's `RENAME_PET` and `CONFIRM_DELETE_EQUIPMENT_SET` |
| Side tab tooltips, category titles | `MOUNTS`, `PET_JOURNAL`, `TOY_BOX` for Mounts, Pets, Toys (Forever's Collections tab tooltips, `Blizzard_Collections/Camelot/Blizzard_CollectionsTabs.xml:21-34`); today's `PICKER_TAB_LABELS` for the other five |
| Bar names | `GAMEPAD_ACTION_BAR_*_DISPLAY_NAME` via `RingBarLayout` (today's) |
| No-ring hint "You have no rings. Choose New Ring to make one." | replaces "Add a ring to get started." |
| Delete / Clear questions, empty-category lines, refusals | unchanged |

Every Blizzard global falls back to English through `RingBarLayout.Text`, as today.

### Controller

**Focus map (browse)**
- Ring list: Up/Down through the cards, then New Ring. Right from a card goes to the remembered slot
  in row 1. Down from the last entry goes to Delete.
- Slots: 4×2. Left from column 1 goes to the selected card. Down from row 2 goes to Style (column
  remembered). Up from row 1 does nothing.
- Style: Up back to the slot it came from; Down to Change Name; Left/Right step the style.
- Bottom strip: Delete → Clear → Change Name, no wrap. Left from Delete goes to the
  selected card. Up from Delete or Clear to the list's last entry; Up from Change Name to Style. `RingEditorState`'s button order
  becomes `{ delete, clear, rename }`.

**Focus look (Gamepad UI on):** the window with focus has the focus glow (Layout). Card: arrow + `-OutfitCard-Hover` held; New Ring: arrow + tertiary
`-hover` held; slot: arrow + `-Mouseover` (unchanged); Style: its pointer (unchanged); bottom
button: arrow + `LockHighlight` (unchanged); picker row: arrow + `PetList-ButtonHighlight` held. While placing
nothing in Sofabound takes focus and no arrow shows: Blizzard's real bar is where the player looks.
Side tabs and popup buttons take no focus: LB/RB, A and B do their work.

**Footer** (`ControllerUI.NewFooter`, under the editor as today; under the centred dialog while it's open; at the Place panel's bottom left while placing). "LB/RB" is one combined prompt as
QuantityPicker draws it, enabled when either direction can move. Prompts draw in the footer's fixed
order A, X, Y, LB/RB, B, which is Blizzard's shared footer order with B last (`KEYS_IN_SORT_ORDER`,
`PromptedBindingFooter.lua`; user decision, 2026-12-14). The table only says which ones show.

| State | Footer |
|---|---|
| Browse, on a card | A Select · Y Place on Action Bar · LB/RB Ring · B Close |
| Browse, on New Ring | A New Ring · LB/RB Ring · B Close |
| Browse, on a filled slot | A Move · X Remove · Y Place on Action Bar · LB/RB Ring · B Back |
| Browse, on an empty slot | A Add (dimmed when full) · Y Place on Action Bar · LB/RB Ring · B Back |
| Browse, on Style | A Select · Y Place on Action Bar · LB/RB Ring · B Back |
| Browse, on a button | A Select (dimmed on Clear for an empty ring) · Y Place on Action Bar · LB/RB Ring · B Back |
| Move | A Swap / Move to End / Cancel · B Cancel |
| Style list | A Select · B Cancel (unchanged) |
| Add picker | A Add (enabled on greyed rows too) · LB/RB Category · B Back |
| Placing (nothing held) | B Back (`FRAME_ACTION_BACK`) |
| Holding | X Unbind (`FRAME_ACTION_UNBIND`) · B Cancel (`FRAME_ACTION_CANCEL`) |
| Rename | A Accept · B Cancel |
| Delete / Clear confirm | A Yes · B No |

### States
- **No rings:** list shows only New Ring; no header, grid, Style row or bottom buttons; the hint is
  centred in the right pane; question-mark portrait.
- **8 rings:** New Ring hidden; all 8 cards visible without scrolling.
- **Empty category:** its line centred in the list; A dimmed.
- **Long names:** cards 2 lines in 98 px; slot names 2 lines, cut; rows 2 lines; header 1 line, cut.
- **Gamepad UI off:** no footer, focus glow, focus arrow, held focus looks, or LB/RB icons; keys still work; the
  target slot's glow and the selected card stay (state, not focus). Bar label icons fall back to text,
  as today. The right stick doesn't scroll the Add list (ScrollList attaches it in the gamepad style
  only); the mouse wheel and the bar do.
- **Mouse, both modes:** hover shows card `-Hover`, New Ring `-hover` / `-pressed`, slot `-Mouseover`,
  row `PetList-ButtonHighlight`, side tab `-hover` + tooltip, red buttons their
  own. Clicks do what A does. Dragging a card still puts its macro on the cursor.

## Data & SavedVariables

None new, and no migration. The last-used Add category is kept in memory only, until the editor closes
(user decision, 2026-12-12: today's picker always opens on Items and stores nothing).

## Events / APIs involved

New events: none beyond `PLAYER_REGEN_DISABLED` (already used). Place flow APIs: `GetBindingKey`,
`SetOverrideBindingClick` / `ClearOverrideBindings` (as today), `IsKeyDown`, `GetActionInfo`,
`GetCursorInfo`, `ClearCursor`, `PickupAction`, `PlaceAction`, the type pickups listed under Combat,
`C_GamepadUI.IsValidGamepadActionStorageSlotIndex`, and reads of `GamepadMainActionBarFrame` (P9).
Removed: `RingBarPicker.lua` and the slot grid's view code (spec 016's layout and rules in
`RingBarLayout` / `RingBarActions` stay where still used). New reads: `EMPTY`, `DELETE`, `ACCEPT`, `CANCEL`, `YES`, `NO`, `MACROFRAME_CHAR_LIMIT`,
`MACRO_POPUP_TEXT`, `PAPERDOLL_NEWEQUIPMENTSET`, `SOUNDKIT`, `PlaySound`, `GameTooltip`, the CVar `GamepadFocusStateColor` (as ChoiceBox), font objects
`GameFontGreen`, `GameFontNormalLeft`, `GameFontDisableSmall`, `NumberFontNormal`. Each new global is
added to `.luacheckrc` and stubbed in `tests/wow_stubs.lua` after checking the export. Templates stay
the ones already used: `ButtonFrameTemplate`, `InsetFrameTemplate`, `UIPanelButtonTemplate`,
`InputBoxTemplate`. `PanelTopTabButtonTemplate` is no longer used.

## Combat & taint considerations

Unchanged from specs 011, 013, 016 and 024: the editor works out of combat only and closes on
`PLAYER_REGEN_DISABLED` (popup included, as its child; the Place panel is hidden with it); all frames are plain and unprotected; keys only
through the existing override bindings; no Blizzard gamepad frame manager, binding groups, smart
navigation or `GamepadActionBarEditFrame`; no `UIPanelWindows`, `ShowUIPanel` or `HideUIPanel`.
**Placing (behaviors 15-21) adds one input path:** while placing, out of combat only, Sofabound
override-binds the keys of `GAMEPADACTIONBUTTON1..8` to its own plain insecure buttons (the same
`SetOverrideBindingClick` route as the editor's keys; it must outrank Blizzard's bar bindings, probe P8).
It frees them when placing ends, on every path. Their owner can't be the
editor, which is hidden while placing. It only **reads** Blizzard's main bar:
`GamepadMainActionBarFrame.PageUnit:GetActiveBar()` and that bar's `GetActionButtonByIndex(n):GetID()`
(P9). It never calls a method that writes, never hides, shows, pages, hooks or parents to it, and
never touches `GamepadActionBarEditFrame`, `GamepadMode` binding groups or
`SetOverrideAllowLeftRightModifiers`. Placing uses only `ClearCursor`, `PickupAction`, `PlaceAction`,
`GetCursorInfo` and the type pickups (`C_Spell.PickupSpell`, `C_Item.PickupItem`, `PickupMacro`,
`C_SpellBook.PickupSpellBookItem`, `C_EquipmentSet.PickupEquipmentSet` with its ID from
`C_EquipmentSet.GetEquipmentSetID`), all blocked in combat. So a
combat start ends placing, with the restore tried from `PLAYER_REGEN_DISABLED` (P13). No addon
`OnGamePadButtonDown` handler is used (CLAUDE.md: it blocks play input).
No new template is inherited: the docked popup copies `SelectionFrameTemplate`'s look and the
centred dialog the standard popup's, both with plain textures,
the Place panel copies the bind dialog's the same way,
and the side tabs copy `SidePanelTabButtonTemplate`'s look the same way. In-game signal: no
"Interface action failed", no blocked-action events, no Lua errors, with `/reload` before each try.

## Unproven client behavior

P1-P7 are art, strings and screen fit. P8-P13 cover the new Place flow's input, reads and combat
edge (user decision, 2026-12-10). The rest relies on the confirmed behavior of today's editor (plain
frames, override bindings, atlases on plain textures, `ControllerUI.LookupAtlas`), on `PlaceAction` /
`PickupAction` out of combat (spec 016, shipped), on `IsKeyDown("PADLTRIGGER")` etc. (spec 025), and on
the ring card's cursor drag (spec 018, shipped).

| Behavior the design needs | Why it's uncertain | Smallest in-game test (pass/fail) | Result |
|---|---|---|---|
| P1: every atlas named exists, and its size (side tab height decides P3) | names read from the export; sizes not in it | probe `/sbp033 atlas`: prints each atlas's width×height or MISSING. Pass: none missing | passed (2026-12-10): none missing; `common-sidetab` 55×60, `macropopup-bottomright` 174×39, OutfitCard 162×49, PetList rows 209×46, IconFrame 46×45 |
| P2: the 8 Add tab icon files draw | `INV_Misc_Book_09` isn't in the export | probe `/sbp033 show`: a throwaway frame with the 8 tab icons. Pass: each shows its art (not green or black) | passed (2026-12-10, screenshot): all 8 icons draw, Spells book included |
| P3: 8 side tabs fit the 448 px height | depends on P1's `common-sidetab` height | arithmetic: 60 + 8 × (h − 5 + 2) + 26 (the RB icon below the last tab) ≤ 448, with the LB icon fitting above the first tab. Fail: start the tabs higher or change the height, decided before approval | failed (2026-12-10): 60 + 8 × 57 + 26 = 542 > 448. Design changed: tabs at scale 0.8 from y -32 (426 px), user decision 2026-12-10 |
| P4: editor + popup (about 1050 px) fit at the user's UI scale | screen width in UI units unknown | `/sbp033 width`: prints `UIParent:GetWidth()`. Pass: ≥ 1110 | passed (2026-12-10): UIParent 2867 × 1200, effective scale 0.64 |
| P5: Blizzard strings' exact forms | wording copied from globals | `/sbp033 strings`: prints `EMPTY`, `DELETE`, `OKAY`, `CANCEL`, `YES`, `NO`, `MACROFRAME_CHAR_LIMIT`, `MACRO_POPUP_TEXT`, `PAPERDOLL_NEWEQUIPMENTSET`, `CHANGE_MACRO_NAME_ICON`, `MOUNTS`, `PET_JOURNAL`, `TOY_BOX`. Pass: all non-nil; their forms go in the Wording table | passed (2026-12-10): all non-nil; forms in the Wording table |
| P6: font objects exist | not used by Sofabound before | `/sbp033 strings` also prints whether `GameFontGreen`, `GameFontNormalLeft`, `GameFontDisableSmall`, `NumberFontNormal` exist. Pass: all true | passed (2026-12-10): all true (and `GameFontNormalLarge2`, P7) |
| P7: the Place info panel's strings and font exist, and the instruction suits a ring | read from the export; the instruction may say "ability" | `/sbp033 strings` also prints `GAMEPAD_EDIT_FRAME_BIND_INFO_FRAME_TITLE`, `GAMEPAD_EDIT_FRAME_BIND_INFO_FRAME_BIND_INSTRUCTION`, `FRAME_ACTION_BACK`, `FRAME_ACTION_UNBIND`, `FRAME_ACTION_CANCEL`, and whether `GameFontNormalLarge2` exists. Pass: all non-nil; the user reads the instruction (else the fallback) | passed (2026-12-10): all non-nil; header "Bind to Action Bar", instruction "Press the button combination you want to use for:", Back / Unbind / Cancel |
| P8: override bindings on the 8 `GAMEPADACTIONBUTTON` keys catch presses with no trigger, LT, RT and LT+RT held: the probe button's OnClick runs and the slot's ability does **not** fire | Blizzard's bar keys sit in `GamepadModeInGameCore` binding context; never overridden by an addon before. Spec 004 only covered bumpers | `/sbp033 place`: binds the 8 keys, prints key + held triggers per press; user presses each with each trigger combo. Pass: every press printed, no casts, jumps or errors. Then `/sbp033 place off`, and the Escape menu, the spellbook's own place and a cast in combat all work (no failed-action message, `/reload` first) | passed (2026-12-10): all 8 keys (D-pad 1-4 = `PADDLEFT/UP/RIGHT/DOWN`, 5-8 = `PAD3/PAD4/PAD2/PAD1`) printed once per press with no trigger, LT, RT and LT+RT; nothing cast, no jump or target. After `place off`, combat casting worked with no issues (user) |
| P9: reading `GamepadMainActionBarFrame.PageUnit:GetActiveBar():GetActionButtonByIndex(n):GetID()` from that OnClick gives the right storage slot | read-only use of a Blizzard mixin, new | same run prints the read slot beside `RingBarLayout.StorageSlot(page, id)`'s answer. Pass: they match for all 4 bars on 2 pages, no errors. Fail: use the trigger-and-page fallback only | passed (2026-12-10): reads worked with no errors; Top face = slot 0 (locked), Top D-pad 181-184, LT 185-192, RT 193-200, LT+RT 201-208 on page 1; matched the bar in the user's spot checks. A mount on the bar reads `summonmount` (see P12); flyouts read `flyout` |
| P10: with the probe's bindings on, holding LT / RT / both still switches Blizzard's real bar on screen | the triggers aren't bound, but untested with face/D-pad overrides | same run, user watches the bar. Pass: the bar switches as in play | passed (2026-12-10): the real bar visibly switched with LT, RT and both held while bound |
| P11: Blizzard's page key still pages the real bar with the probe's bindings on, and P9's read follows it | the page key's binding is Blizzard's (`CycleActionBarPageButton`), which key it is isn't known; LB+D-pad paging (Shortcuts bar) uses D-pad keys we override | same run, user pages the bar their usual way, then presses a slot. Pass: page changes and the printed slot is on the new page. Fail: add a Sofabound page key while placing (design change) | **corrected 2026-12-14: failed as tested.** Recorded as passed on 2026-12-10 from the user's "yes the name changed"; how they paged wasn't recorded, and it was probably the Shortcuts bar's name showing. In v0.10.0, LB+RB with D-pad left or right gave a red error while the 8 keys were bound (F2). A second probe (2026-12-14) **passed** with D-pad left and right let go while the Shortcuts bar is active: the bar paged (1 to 2, 2 to 3, 3 to 2), and the two keys were caught again after being taken back (on page 1 only). The design uses that instead of a Sofabound page key |
| P12: hold and re-pick: `PickupAction` on a filled slot, `GetCursorInfo` saved, `ClearCursor`, re-pick by type, `PlaceAction` on another slot | Blizzard does it, but never tested from addon code; mount and toy types on Forever's bar unknown | `/sbp033 hold <slot> <slot>` for a spell, an item, a macro, a mount and a toy on the bar. Pass: each moves, the probe prints each cursor type; types not in Blizzard's list are recorded (they get the refusal) | passed (2026-12-10) for spell (cursor `spell, 43, spell, 5573`), item (`item, 3827`) and macro (`macro, 121`): each moved to an empty slot and back, cursor empty between. A mount reads `mount, 2923, 108`, isn't in Blizzard's list, and was put straight back (so mounts get the red refusal). Toy: not tested (no toy to hand); it either re-picks as `item` or gets the same safe refusal; toy risk accepted by the user (2026-12-10) |
| P13: `PlaceAction` called from a `PLAYER_REGEN_DISABLED` handler (before lockdown) works | the event fires as combat starts; untested for `PlaceAction` | `/sbp033 regen <slot>`: arms a one-shot that places a held spell back on entering combat. Pass: the spell is back on the bar, no failed-action message. Fail: keep the red "held action lost" line, no restore | passed (2026-12-10): in `PLAYER_REGEN_DISABLED`, `InCombatLockdown()` was false and the re-pick + `PlaceAction` put Divine Protection back, no failed-action message |
| P14: re-pick a pet action, a flyout and an equipment set by type, then `PlaceAction` (behavior 18) | P12 only covered spell, item and macro; the calls are read from the export | `/sbp033 hold <slot> <slot>` for each (the probe needs a `petaction` row first). Pass: each moves, the cursor is empty between, no errors or failed-action message | not tested; risk accepted by the user (2026-12-12). Check all three in the final in-game test |
| P15: the undo (`PickupAction`, the re-pick, `PlaceAction`) run from `LOADING_SCREEN_ENABLED` while an action is held | P12 and P13 don't cover the start of a transfer: the client may refuse it, or lose the change with no message seen | hold a spell, then take a portal, hearthstone or instance entrance. Pass: after loading the spell is on its slot, is still there after a `/reload`, and there's no failed-action message or Lua error | not tested; risk accepted by the user (2026-12-12). Check it in the final in-game test |

The look was checked in game on 2026-12-12 with `SofaboundMockup033`, a non-functional preview kept outside
the repo: the user approved it after three rounds of changes (button padding, Place panel, focus glow,
side tab layers, "In Ring" position). It showed that the glow, dialog and side tab atlases draw on plain
textures. How it all behaves is checked in the final in-game test. The probe is a throwaway `SofaboundProbe033` addon kept
outside the repo; install only when the user asks, remove after the results are recorded. The
P8-P13 parts are in the same probe (`/sbp033 place`, `hold`, `regen`, written 2026-12-10).

**Probe steps** (Gamepad UI on, out of combat unless a step says otherwise; close Sofabound's editor
and every ring first; `/reload` before each numbered step, since "Interface action failed" shows
only once per load):
1. P1-P7: `/sbp033 atlas`, `/sbp033 strings`, `/sbp033 width`, `/sbp033 show` (screenshot), `/sbp033 hide`.
2. P8-P11: `/sbp033 place`. Press each of the 8 bar buttons (A, B, X, Y, D-pad) with no trigger,
   then with LT, RT and LT+RT held, watching the bar. Then change the bar's page your usual way and
   press a few again. Then `/sbp033 place off`.
   - P8 passes if every press prints a line and nothing casts, jumps or targets. Fails if a press
     casts, or prints nothing.
   - P9 passes if each printed slot's action matches the icon on that slot of the bar you saw. Fails
     on a read-failed line or a mismatch.
   - P10 passes if the bar switched while the triggers were held.
   - P11 passes if the page changed and the printed page and slot followed it.
   - After `place off`: open the Escape menu, place a spell from the spellbook Blizzard's way, and
     cast in combat. Any failed-action or blocked message fails P8.
3. P12: note slot numbers from step 2. For a spell, an item, a macro, a mount and a toy on the bar:
   `/sbp033 hold <its slot> <an empty slot>`. Each prints its cursor type and pass/fail; a type
   outside Blizzard's list is put straight back and printed (record it). Move each back with the
   printed command.
4. P13: `/sbp033 regen <a slot with a spell>`, then enter combat (attack something). Pass: "P13 pass"
   and the spell is back, with no failed-action message.

Remove afterwards: delete `Interface/AddOns/SofaboundProbe033/` (or turn it off in the AddOns list).

## Addon communication

None.

## Edge cases

- 0, 1, 7 and 8 rings (New Ring shown at 7, hidden at 8).
- Ring renamed, icon changed, or deleted while a popup is open: the popup closes (today's "any change
  to the ring it's for closes it" rule), focus to the ring's card or the list.
- A drop onto a slot while a popup is open: popup closes, drop lands (spec 018).
- A drop onto the centred dialog: nothing lands, the dialog stays open and the cursor keeps what it holds, even
  over a slot it covers.
- Clicking another ring card while a popup is open: the click closes the popup only. A click or
  release on a card while carrying something counts as a drop: the popup closes, then the ring is
  selected and the item added (behavior 8). New Ring takes no drops.
- Placing: the ring already on other slots or pages is fine; pressing one of them picks it up
  (behavior 18). Macro deleted while placing: placing ends as Cancel, with the
  red line "The <macro> macro no longer exists. Place the ring again to make a new one." (reworded from
  spec 016's, which names a removed button; user decision, 2026-12-12).
  Held action's spell unlearned or item gone before it's placed: the re-pick fails, a red line names
  it, and it counts as unbound. Pet dismissed while a pet action is held: as Blizzard, red line, unbound.
- Placing with no trigger held on a Top-bar D-pad slot: places there (that bar has no modifier).
  The Top bar's face buttons are locked, so A and Y give the locked refusal, and B and X are the
  footer keys.
- The main bar's page changes while placing (LB+RB and D-pad left or right): the next press uses the shown
  page. A vehicle, possess or override bar showing: presses are locked (red refusal).
- The player opens another window (bags, game menu) while placing: the panel stays.
  If anything hides the panel, placing ends as Cancel.
- Gamepad UI switched while open: not supported (it reloads the UI, CLAUDE.md).
- Alt-Z closes the editor and popup (CLAUDE.md); nothing expects them back.
- UI scale changes: the editor stays clamped; if the docked popup would go off screen (P4 failing on another
  setup), the editor's left offset shrinks, down to its left edge at the screen's left edge.
  On a screen narrower than the pair (under about 1050), the docked popup stays on screen and
  overlaps the editor's right side (user decision, 2026-12-12). The centred dialog stays in the middle of the
  screen at any size; on a screen narrower than the pair it covers more of the editor.
- Long ring and item names: cut within their card, slot, row or header.
- A missing atlas or font on a future build: fallbacks above; editor still opens and works.

## Out of scope

- A search box in the Add picker (user decision, 2026-12-09; no confirmed controller text entry).
- Restyling the ring itself, the flyout, the AH windows, the Settings page or the footer component.
- Saving the window position, or dragging the window.
- An on-screen slot grid or any drawing on Blizzard's bar while placing (user decision, 2026-12-10).
- A mouse click path to place (mouse players drag), and Blizzard's "Edit Action Bars" mode for
  moving other actions without a ring (Blizzard's spellbook already has it).
- Hiding Blizzard's bar and drawing a copy (considered 2026-12-10; hiding a frame of secure buttons
  from addon code risks taint, and the copy would have to track Blizzard's layout).
- New ring features, slice types or keys; changing what any key does beyond the footer wording above.
- Inheriting `SelectionFrameTemplate`, `SidePanelTabButtonTemplate` or any Blizzard popup template.

## Acceptance criteria

Unit tests (stubs) unless marked in game.

- [ ] AC1: The editor is 640×456 and never changes size when any popup opens or closes; it is placed
  left of centre by (640 + 410) / 2 (unit test of the anchor).
- [ ] AC2: The ring list draws one card per ring (OutfitCard art, icon frame outside the card, name in
  `GameFontNormalLeft`), the selected card in `-Selected`, and New Ring at the inset's bottom; New Ring
  hidden at 8 rings; 8 cards fit with no scrolling.
- [ ] AC3: Empty slots show `EMPTY` and no "+"; no slot shows a number; filled slots show icon and name.
- [ ] AC4: The bottom strip has Delete, Clear at bottom left and Change Name at bottom right, in the
  template's normal fonts, widths by the fit rule, 10 px above the window's bottom edge; no Back or Place on Action Bar button exists.
- [ ] AC5: Add opens in the docked popup (TOPLEFT on the editor's TOPRIGHT) and nothing is shown over the slot
  grid. Rename, Delete and Clear each open in the one centred dialog (CENTER on `UIParent`'s CENTER, 320×136 or
  320×110), with the Design's content, positions and labels. Only one of the two is open at a time; the dim is
  shown with the right control above it; B, Cancel/No, and a click on the dimmed editor close it and restore
  focus; the close X closes everything; a drop onto an uncovered slot or a ring card closes it and lands
  (a card drop selects that ring, then adds; New Ring takes no drop); a click or drop on the dialog does nothing;
  Escape closes the whole editor (while the Rename box has the cursor, only Rename). The Add picker has a Cancel that does what B does. A Rename refusal shows in
  the dialog without changing its size.
- [ ] AC6: Add picker: 8 side tabs in the stated order with the stated icons and tooltips (`MOUNTS`,
  `PET_JOURNAL`, `TOY_BOX` for three of them); LB above the first tab and RB below the last (gamepad
  style only, dimmed at the ends); header "Add a slice to <ring>"; LB/RB step without wrap; row
  backgrounds stop at the list's content width; rows 46 px with the Mount Journal layout; the selected tab keeps `common-sidetab` with `-selected` over it; in-ring rows greyed with "In Ring" at the right end and A on
  them gives the red duplicate refusal and keeps the row; A on another row adds, closes the popup and
  focuses the new slot.
- [ ] AC7: Place flow (unit tests with stubbed bar reads and pickups):
  - a. Y on a card or slot, out of combat, makes or updates the macro and hides the editor, shows the Place panel and starts placing; with the bar
    unavailable it gives the red drag hint and starts nothing; in combat it does nothing.
  - b. While placing, exactly the 8 `GAMEPADACTIONBUTTON` keys are override-bound to Sofabound buttons,
    except that keys 1 and 3 (D-pad left and right) are let go while Blizzard's Shortcuts bar is active and
    taken back once it isn't and both are up (behavior 17). They're freed on every exit (place done, Unbind, Cancel, Back, Escape, combat, panel hide).
  - c. A press resolves the slot from the active bar's button `GetID()`, else from held triggers + page.
    Locked or invalid slots never reach `PickupAction` / `PlaceAction` and give the red refusal, except
    B / X with no trigger, which do their footer actions.
  - d. Empty slot: the ring is placed (`ClearCursor` → `PickupMacro` → `PlaceAction` → `ClearCursor`), the
    "placed" line prints, the panel closes, the editor returns, and focus returns to where Y was pressed.
  - e. Occupied slot: the ring is placed and the old action is held with the cursor empty; the panel shows
    it; placing it on an occupied slot holds the next one; an unsupported type is refused and the slot
    is unchanged.
  - f. A slot already holding this ring: the ring is picked up and held.
  - g. X while holding drops the held thing (the ring: the "removed" line), except a pet action while the
    pet bar is up and flyout 253, which get the red refusal and stay held; B while holding undoes every
    change since Y in reverse; B with nothing held ends with no change.
  - h. Escape while holding = Cancel, and the editor stays closed; `PLAYER_REGEN_DISABLED` while holding tries the restore,
    and on failure shows the red lost line.
  - i. No code path calls, hooks or names `GamepadActionBarEditFrame`, writes to `GamepadMainActionBarFrame`
    or uses an `OnGamePadButtonDown` script (static test).
- [ ] AC8: Move mode: the held slot (and a mouse-dragged slice) shows desaturated with
  `UI-HUD-ActionBar-IconFrame-Down`; no green tint texture exists.
- [ ] AC9: Focus map and footer prompts match the Controller tables for every state (unit tests on
  `RingEditorState` and the footer prompts), including Right from a card to the remembered row-1 slot,
  Left from Delete to the selected card, and LB/RB Ring on New Ring.
- [ ] AC10: Every atlas, texture and font object named is a constant, exists in the export (or, for
  icon files and file IDs, is listed in the spec), and a missing one gives its fallback without error
  (one test per kind).
- [ ] AC11: All existing editor, picker, drag, style and placement behavior tests still pass (updated
  only where this spec changes looks, layout, focus order or wording); lint clean; busted with the
  export reports 0 pending.
- [ ] AC12 (in game): The editor looks like the Macro window with Equipment Manager cards; the dialog looks like
  Blizzard's standard popup; all of the editor, the docked popup and the centred dialog is on screen at the user's UI scale; text is in Blizzard's fonts; nothing is clipped
  at 0, 1, 7 and 8 rings with long names.
- [ ] AC13 (in game): Add picker looks like the Mount Journal with Collections side tabs; the target
  slot glows while the rest is dimmed; tooltips show on tab mouse-over.
- [ ] AC14 (in game): Y hides the editor and opens the Place panel, which looks like the spellbook's bind dialog; holding LT, RT and LT+RT switches Blizzard's real
  bar, and the slot's button places the ring there without using the ability. Replacing a spell holds
  it, and it can be placed elsewhere, unbound (X) or cancelled (B, bar back as before). Pressing a slot
  with the ring picks it up; X removes it. Paging with LB+RB and D-pad left or right works while placing.
  Dragging a ring card with the mouse onto a gamepad bar and a normal bar places it. Afterwards the
  bar casts normally.
- [ ] AC15 (in game): With Gamepad UI on, the window with focus (editor, docked popup, centred dialog or Place panel) has the gold
  glow with no gap to its border, each focused control shows the arrow and its own highlight
  and the footer matches each state; with it off, no footer, glow, arrow or key icons, and mouse-over shows
  each control's own highlight.
- [ ] AC16 (in game): Opening, using and closing every popup with controller and mouse, B, Escape and
  the close X, and entering combat with a popup open: no Lua errors, no "Interface action failed", no
  blocked-action messages (`/reload` before each run); afterwards Blizzard's gamepad action bar and
  Escape menu still work.
- [ ] AC19: The focus glow shows on exactly one of the editor, the docked popup, the centred dialog or the Place panel (with its
  title box), only in the gamepad style, with the atlas, scale and offsets of the Design table (unit test).
- [ ] AC17: Focus after actions matches behavior 9: Rename Accept → Change Name; Delete Yes → the newly
  selected card, or New Ring with none left; Clear Yes → Clear (disabled, A dimmed); New Ring → the
  new card, no popup (unit tests).
- [ ] AC18: Sounds: editor show / hide play `IG_CHARACTER_INFO_OPEN` / `_CLOSE`; the docked popup's show plays
  `IG_CHARACTER_INFO_OPEN`; the centred dialog plays `IG_MAINMENU_OPEN` and `IG_MAINMENU_CLOSE` with no button sound;
  neither adds a close sound when the editor closes it; an Add category change
  plays `UI_TOYBOX_TABS`, from a click or LB/RB alike; Place sounds as the Design
  (unit tests with a `PlaySound` stub).

## Open questions

- Probe results (P1-P13) may change sizes, the Spells tab icon, the slot count, rename wording and
  the Place flow (P8/P10/P11 failing would need a design change with the user); record them here
  and in the Design.
