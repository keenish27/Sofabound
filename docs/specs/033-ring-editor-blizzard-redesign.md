# 033: Ring editor and pickers in Blizzard's Forever design language

Status: Draft
Client: 16001
Version bump: patch (0.9.4 → 0.9.5) (user decision, 2026-12-09)
Major UI change: yes (reworks the ring editor window, its ring list, slot grid, buttons, the Add slice
picker, the Place on Action Bar picker, the confirm and rename panels, focus looks and footer prompts)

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
- As a controller player, placing a ring on my gamepad action bar shows all four bars beside the
  editor, labelled with my controller's trigger icons, with LB/RB for the three pages and no slots
  overlapping.
- As any player, renaming, clearing and deleting never cover the slot grid.

## Behavior

Everything not named here works as today: ring data, every edit through the `Rings` API, red
refusals (spec 032), drag and drop (spec 018), the Style row (spec 023), the focus arrow (spec 024),
the footer component, key bindings and combat rules (spec 011), Escape and Alt-Z. Where this spec
and an earlier one disagree about looks, layout, focus or footer wording, this spec wins.

### Editor window
1. Fixed **640×448** (`ButtonFrameTemplate`, as spec 013). It never grows or widens for any picker
   (removes `PICKER_EXTRA_W` and the extra button row of specs 016, 030, 031).
2. Sits **left of centre** and doesn't move while open: its left edge is (640 + 410) / 2 left of the
   screen's centre, so the 410 px popup fits beside it. Top edge as today. (Like Blizzard's Macro
   window, which opens on the left with its popup docked right.)
3. Left: ring list as **Equipment Manager set cards**, then **New Ring** at the bottom of the list
   (hidden at 8 rings, spec 012). Right: a **header** (ring icon, name, slot count), the **4×2 slot
   grid**, the **Style row**, and a **bottom strip**: Delete, Clear at bottom left; Change Name,
   Place on Action Bar at bottom right. The red **Back** button is removed.
4. Empty slots show only the slot background and grey "Empty" (`EMPTY`): no "+", and no slot numbers
   on any slot.

### Docked popup
5. Rename, the Delete / Clear confirms, the Add slice picker and the Place on Action Bar picker each
   open in **one popup docked to the editor's right edge**, one at a time. Nothing is drawn over the
   slot grid any more.
6. While a popup is open the editor's contents are dimmed. The one control it's about stays bright
   with its gold glow: the target slot (Add), the selected ring card (Place, Rename, Delete, Clear).
7. B (or the popup's Cancel / No) closes the popup and returns focus to where it was opened. A mouse
   click on the dimmed editor closes the popup like B, except: the close X closes everything, and a
   drop (a release or click while carrying something, spec 018) onto a slot or a ring card closes the
   popup first, then lands as in browse. Escape, combat and Alt-Z close the whole editor, popup
   included.
   - **Escape closes the whole editor even with a popup open** (`UISpecialFrames`, as today). User
     decision (2026-12-09), keeping Sofabound's way: Blizzard closes dialogs first, but that would mean
     hooking Blizzard's Escape handling. Any change belongs in a separate spec.
   - **Popup buttons (Yes / No / Okay / Cancel) get no A/B key icons**; the footer shows the keys.
     User decision (2026-12-09), keeping Sofabound's way: Blizzard's `GamepadMode.AddGamepadIconToButton`
     is off limits (CLAUDE.md); icons through `ControllerUI.NewKeyIcon` could come in a later cleanup spec.
8. **Drops on ring cards** carry over spec 018's drop onto a ring tab: a drop on a card selects that
   ring, then adds to it (same refusals, red). New Ring is not a drop target.
9. **Focus after each action:**
   - Rename Okay: focus returns to Change Name.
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

### Add slice picker (in the popup)
10. Opens from A (or a click) on an empty slot, on the last category used, focused on the first row
    that can be added (as today).
11. **Categories** are icon side tabs down the popup's right edge, top to bottom: Items, Gear, Spells,
    Professions, Mounts, Pets, Toys, Emotes. LB/RB step through them **without wrapping**; the mouse
    clicks a tab; each tab's name is its tooltip. The LB key icon sits centred above the first
    tab and RB below the last (Blizzard's vertical tab indicators), Gamepad UI on only, dimmed at
    either end. The header shows the category name and "Add a slice to <ring>". A category change
    plays `SOUNDKIT.UI_TOYBOX_TABS` (Forever's Collections tab sound), from LB/RB or a click alike.
12. **Rows** look like Mount Journal rows: icon, name (up to 2 lines), stack count on the icon when
    above 1, sorted by name. D-pad up/down moves; the right stick scrolls (spec 020, unchanged).
13. Rows **already in the ring** are greyed with "In Ring" where the count goes, but still take A,
    which gives the red duplicate refusal (spec 032) and keeps the picker on that row.
14. A adds the row: the popup closes and focus goes to the new slot. Any other refusal also stays on
    the row. No search box (user decision, 2026-12-09).

### Place on Action Bar picker (in the popup; spec 016's layout, re-spaced; keeps its rules)
User decision (2026-12-09): the first place-picker mockup ("A"), all four bars at once; not the
one-bar-at-a-time variant.
15. Opens as today (Y on a card or slot, or the button; out of combat; macro made or updated first),
    on the **first page that already holds the ring**, else Page 1 (spec 016).
16. **Pages:** three page tabs across the top, the shown page selected, with the LB and RB key icons
    either side (Gamepad UI on only, dimmed at either end). LB/RB change page only, **without
    wrapping**; the focus keeps its slot ID (today's `SetPlacePage`). The mouse clicks a tab.
17. **Bars:** all four bars in a vertical list, in Blizzard's order Top, LT, RT, LT+RT, each labelled
    at the left with the controller's own key icons (`ControllerUI.LookupAtlas`: LT, RT, LT+RT) and
    "Top" for the bar with no modifier, as spec 016. Each bar has a D-pad diamond (square slots) and a
    face-button diamond (round slots). **No slot overlaps another**, and no bar overlaps the next.
    The focused bar gets Blizzard's row focus art (`gamepad-actionbar-focus-bg-section`, today's).
18. D-pad moves among the slots as today (spec 016's focus model, unchanged). No bar side tabs.
19. Under the bars, the **info line**: "Page 1 · LT · D-pad Up — <action or Empty>" (spec 016's line).
20. Locked slots (spec 016: Top face buttons, and any slot Blizzard won't let you change) are drawn
    as today: desaturated, Blizzard's lock art and action icon. Slots holding this ring keep
    `gamepad-actionbar-slot-frame-select`.
21. A places; X removes this ring from the focused slot; B or the popup's Cancel closes. A page change
    plays `SOUNDKIT.IG_CHARACTER_INFO_TAB`, from LB/RB or a click alike.
22. An occupied slot asks first: the replace question and Yes / No sit **in place of the info line**,
    with the bars still visible; A / Yes replaces, B / No returns to the same slot (spec 016's restore).
    A successful place closes the popup and returns focus to where Y was pressed (spec 016).

### Rename and confirms (in the popup)
23. Rename: header "Enter a name for this ring" style text, the `InputBoxTemplate` box (8 letters or
    digits, prefilled), Okay / Cancel. Rules, Enter/Escape and the in-popup refusal line as today.
24. Delete / Clear: today's question text, Yes / No. Clear on an empty ring is disabled and does
    nothing, as today.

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

**Editor** `ButtonFrameTemplate`, 640×448, strata DIALOG, title "Sofabound Rings". Portrait: the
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
(Blizzard's fit rule, computed by us). Spacing like the Macro window (`Blizzard_MacroUI.xml:213-240`):
Delete at BOTTOMLEFT (4, 4), Clear 2 px right of it; Place on Action Bar at BOTTOMRIGHT (-5, 4),
Change Name 2 px left of it.

**Docked popup** one Sofabound frame, child of the editor, TOPLEFT to the editor's TOPRIGHT (0, 0;
Blizzard's gear popup uses y 5, tune in game). Look: black 0.8 colour texture inset 7 px
(`SharedUIPanelTemplates.xml:1725-1732`) under a border of plain textures with `SelectionFrameTemplate`'s
atlases: corners `macropopup-topleft`, `-topright`, `-bottomleft` (atlas size); edges `_macropopup-top`
and `_macropopup-bottom` tiled across, `!macropopup-left` and `!macropopup-right` tiled down;
bottom-right `macropopup-bottomright` when the popup has buttons, else `macropopup-bottomright-nobuttons`.
**No Blizzard template is inherited** (`SelectionFrameTemplate` is border-only, adds `frameLevel="500"`
and `setAllPoints`, and its buttons call global handlers). Sizes: Add picker 360 wide plus side tabs
overhanging about 50 (about 410 in all), full editor height; Place picker 360 wide, full editor height
(the mockup's 360×420 drawn against the old 420 px editor); Rename 360×~120; Yes/No confirm
360×~110. Dim: black 0.45 plain texture over the editor's contents, under the popup; the control the
popup is about drawn above it.

**Add slice picker**
- Header: category name centred at y -16 in `GameFontNormalLarge`; "Add a slice to <ring>" centred
  at y -40 in `GameFontHighlightSmall`. (Slot numbers no longer show, so the subheading doesn't name
  one.)
- Optional note line (`RingPicker.Note`): one line in `GameFontDisableSmall` under the header; the
  list moves down by its height.
- List: `InsetFrameTemplate` from (12, -58) to (-12, 44) from the bottom right, today's ScrollList
  inside, bar on the right. Rows copy `MountListButtonTemplate` (`Blizzard_Collections/Mainline/Blizzard_MountCollection.xml:80-128`):
  46 tall; 38 px icon at the left, outside the background; `PetList-ButtonBackground` from 42 px to
  the list's content width (the inset minus `ScrollList.RESERVED`), never under the scroll bar; name in `GameFontNormal` 10 px after the icon, up to 2 lines; stack count on the
  icon's bottom right in `NumberFontNormal`, only above 1.
- Cancel (`CANCEL`) 78×22 at BOTTOMRIGHT (-11, 13).
- Side tabs, copying Forever's Collections tabs: container at the popup's TOPRIGHT
  (`Blizzard_Collections/Camelot/Blizzard_CollectionsTabs.xml:13-19`); first tab at y -60, each next
  2 px below (`Blizzard_Collections/Shared/Blizzard_Collections.lua:128, 134`); size from the atlas,
  width × (height − 5) (`SharedUIPanelTemplates.lua:311-320`). Plain frames: `common-sidetab`,
  selected `common-sidetab-selected`, mouse-over `common-sidetab-hover` (HIGHLIGHT layer). Icon 50×50,
  texcoords 0.03125–0.96875, masked by `common-sidetab-mask`, centred (-4, 0)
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

**Place on Action Bar picker** (the user's local mockup "A", `RingBarPicker` re-spaced)
- Header: "Place Ring <ring>" centred at y -16 in `GameFontNormalLarge`; a one-line hint ("Pick a
  button on your gamepad action bar") centred at y -40 in `GameFontHighlightSmall`.
- Page tabs at y -58, centred: three plain buttons with Blizzard's HUD page-tracker art,
  `gamepad-actionbar-numericalpage-N-normal` / `-selected` (`Blizzard_GamepadActionBars/PageUnit.lua:54-60`).
  These are the atlases `RingBarPicker` already uses for its 1-2-3 tabs, so no new art. **Not**
  `PanelTopTabButtonTemplate`, which the mockup's legend named: spec 033 drops that template, and
  Blizzard's own page numbers are the matching art for gamepad pages. LB / RB key icons
  (`ControllerUI.NewKeyIcon`, 26 px) either side of the three.
- `InsetFrameTemplate` panel from (12, -84) to the info line, 336 wide. Four bar rows, 72 px apart,
  starting about 8 px inside the panel. Each row: the label at x 6 (key icons, 26 px glyphs as today's
  `GLYPH_SIZE` allows, or "Top" in `GameFontNormal`), then the D-pad diamond and the face diamond.
- Slots 22 px (today's size), spaced a full slot apart so nothing overlaps: inside a 74×66 diamond,
  left (0, 22), up (26, 0), right (52, 22), down (26, 44). D-pad diamond at x 110, face diamond at
  x 220 within the row. (Today's diamonds are 78×44 with up/down 11 px apart and touching slots; the
  user asked that slots never overlap.) Row height 66 plus a 6 px gap.
- Slot art: today's `RingBarPicker` atlases unchanged (`gamepad-actionbar-*`, `CircleMask` /
  `SquareMask`, lock and permabound art). Focused row `gamepad-actionbar-focus-bg-section`; focused
  slot Blizzard's focus glow plus the arrow.
- Info line centred under the panel at about y -390 in `GameFontHighlight` (today's).
- Replace confirm: the info line's place shows the question ("Replace <action> with <ring>?" or
  spec 016's existing wording) in `GameFontNormal` and the place in `GameFontHighlightSmall`, with Yes /
  No 90×22 under it; the panel and bars stay. If it doesn't fit under the panel, the panel shrinks by
  the confirm's height while it shows (coder's choice, recorded).
- Cancel (`CANCEL`) 78×22 at BOTTOMRIGHT (-11, 13), as in the Add picker; a click does what B does.
  The info line and the replace confirm sit above it.
- A page change, from a click or LB/RB, plays `SOUNDKIT.IG_CHARACTER_INFO_TAB`.

**Rename** header in `GameFontHighlightSmall` at (24, -21) (the icon popup's header position); the
`InputBoxTemplate` box under it; Okay / Cancel 78×22 at `SelectionFrameTemplate`'s positions
(`SecureUIPanelTemplates.xml:106-121`); refusal line in `GameFontRed`-style red under the box as today.

**Confirm** question in `GameFontHighlight`, centred; Yes / No 78×22, centred pair at the bottom.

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
| In-ring row | icon desaturated at alpha 0.25, name `GameFontDisable`, "In Ring" `GameFontDisableSmall` (Blizzard's uncollected mount) | — |
| Side tabs | `common-sidetab`, `-selected`, `-hover`, `-mask` | flat 44×44 cells, gold edge when selected, no mask |
| Page tabs | `gamepad-actionbar-numericalpage-1..3-normal` / `-selected` (already used by `RingBarPicker`) | today's flat tabs with "1" "2" "3" |
| Popup | `macropopup-*`, black 0.8 background | `InsetFrameTemplate` panel over the black background |
| Focus arrow | `gamepad-largecursor-white` (unchanged) | as today |

**Removed:** `auctionhouse-nav-button-select` on ring rows, the "+" on slots and on Add ring, slot
numbers, `PanelTopTabButtonTemplate` picker tabs, `HELD_COLOR`, the Back button, `PICKER_EXTRA_W`.

**Sounds:** a category change (Add picker side tabs, click or LB/RB) `SOUNDKIT.UI_TOYBOX_TABS`; a
page change (Place picker, click or LB/RB) `SOUNDKIT.IG_CHARACTER_INFO_TAB`; the editor shows with
`SOUNDKIT.IG_CHARACTER_INFO_OPEN` and hides with `SOUNDKIT.IG_CHARACTER_INFO_CLOSE`, as the Macro
window (`Blizzard_MacroUI/Blizzard_MacroUI.lua:113, 123`); the popup shows with
`SOUNDKIT.IG_CHARACTER_INFO_OPEN` (`Blizzard_MacroUI/Blizzard_MacroIconSelector.lua:11`), with no
extra close sound when the editor's own close hides it; popup Okay / Cancel / Yes / No
`SOUNDKIT.GS_TITLE_OPTION_OK`; Style stepper unchanged.

### Wording

| String | Source |
|---|---|
| Title "Sofabound Rings" | new, Title Case like Blizzard titles |
| "New Ring" | new, copies New Set (`PAPERDOLL_NEWEQUIPMENTSET`) |
| Slot count | copies the form of `MACROFRAME_CHAR_LIMIT` (probe P5), else "5 of 8 slots" |
| "Empty" | `EMPTY` |
| "Delete" | `DELETE` |
| "Clear", "Change Name", "Place on Action Bar", "In Ring", "Add a slice to <ring>", "Place Ring <ring>" | new (Change Name copies `CHANGE_MACRO_NAME_ICON`) |
| Rename header | copies the form of `MACRO_POPUP_TEXT` (probe P5), e.g. "Enter Ring Name (1-8 Letters or Digits):" |
| Okay / Cancel / Yes / No | `OKAY` / `CANCEL` / `YES` / `NO` |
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
- Bottom strip: Delete → Clear → Change Name → Place on Action Bar, no wrap. Left from Delete goes to the
  selected card. Up from Delete or Clear to the list's last entry; Up from Change Name or Place to Style. `RingEditorState`'s button order
  becomes `{ delete, clear, rename, place }`.

**Focus look (Gamepad UI on):** card: arrow + `-OutfitCard-Hover` held; New Ring: arrow + tertiary
`-hover` held; slot: arrow + `-Mouseover` (unchanged); Style: its pointer (unchanged); bottom
button: arrow + `LockHighlight` (unchanged); picker row: arrow + `PetList-ButtonHighlight` held; Place
slot: arrow + Blizzard's focus glow and row focus art (today's `RingBarPicker`). Side tabs, page tabs and
popup buttons take no focus: LB/RB, A and B do their work.

**Footer** (`ControllerUI.NewFooter`, under the editor as today). "LB/RB" is one combined prompt as
QuantityPicker draws it, enabled when either direction can move. Prompts draw in the footer's fixed
order A, B, X, Y, LB/RB; the table only says which ones show.

| State | Footer |
|---|---|
| Browse, on a card | A Select · Y Place · B Close · LB/RB Ring |
| Browse, on New Ring | A New Ring · B Close · LB/RB Ring |
| Browse, on a filled slot | A Move · X Remove · Y Place · B Back · LB/RB Ring |
| Browse, on an empty slot | A Add (dimmed when full) · Y Place · B Back · LB/RB Ring |
| Browse, on Style | A Select · Y Place · B Back · LB/RB Ring |
| Browse, on a button | A Select (dimmed on Clear for an empty ring) · Y Place · B Back · LB/RB Ring |
| Move | A Swap / Move to End / Cancel · B Cancel |
| Style list | A Select · B Cancel (unchanged) |
| Add picker | A Add (enabled on greyed rows too) · B Back · LB/RB Category |
| Place picker | A Place · X Remove · LB/RB Page · B Back |
| Rename | A Okay · B Cancel |
| Delete / Clear / Replace confirm | A Yes · B No |

### States
- **No rings:** list shows only New Ring; no header, grid, Style row or bottom buttons; the hint is
  centred in the right pane; question-mark portrait.
- **8 rings:** New Ring hidden; all 8 cards visible without scrolling.
- **Empty category:** its line centred in the list; A dimmed.
- **Long names:** cards 2 lines in 98 px; slot names 2 lines, cut; rows 2 lines; header 1 line, cut.
- **Gamepad UI off:** no footer, focus arrow, held focus looks, or LB/RB icons; keys still work; the
  target slot's glow and the selected card stay (state, not focus). Bar label icons fall back to text,
  as today. The right stick doesn't scroll the Add list (ScrollList attaches it in the gamepad style
  only); the mouse wheel and the bar do.
- **Mouse, both modes:** hover shows card `-Hover`, New Ring `-hover` / `-pressed`, slot `-Mouseover`,
  row `PetList-ButtonHighlight`, side tab `-hover` + tooltip, page number highlight, red buttons their
  own. Clicks do what A does. Dragging a card still puts its macro on the cursor.

## Data & SavedVariables

None new. The last-used Add category stays as it is stored today. No migration.

## Events / APIs involved

No new events. New reads: `EMPTY`, `DELETE`, `OKAY`, `CANCEL`, `YES`, `NO`, `MACROFRAME_CHAR_LIMIT`,
`MACRO_POPUP_TEXT`, `PAPERDOLL_NEWEQUIPMENTSET`, `SOUNDKIT`, `PlaySound`, `GameTooltip`, font objects
`GameFontGreen`, `GameFontNormalLeft`, `GameFontDisableSmall`, `NumberFontNormal`. Each new global is
added to `.luacheckrc` and stubbed in `tests/wow_stubs.lua` after checking the export. Templates stay
the ones already used: `ButtonFrameTemplate`, `InsetFrameTemplate`, `UIPanelButtonTemplate`,
`InputBoxTemplate`. `PanelTopTabButtonTemplate` is no longer used.

## Combat & taint considerations

Unchanged from specs 011, 013, 016 and 024: the editor works out of combat only and closes on
`PLAYER_REGEN_DISABLED` (popup included, as its child); all frames are plain and unprotected; keys only
through the existing override bindings; no Blizzard gamepad frame manager, binding groups, smart
navigation or `GamepadActionBarEditFrame`; no `UIPanelWindows`, `ShowUIPanel` or `HideUIPanel`.
No new template is inherited: the popup copies `SelectionFrameTemplate`'s look with plain textures,
and the side tabs copy `SidePanelTabButtonTemplate`'s look the same way. In-game signal: no
"Interface action failed", no blocked-action events, no Lua errors, with `/reload` before each try.

## Unproven client behavior

All rows are art, strings and screen fit: no new taint, input or combat path. The design relies on
the confirmed behavior of today's editor (plain frames, override bindings, atlases on plain textures,
`ControllerUI.LookupAtlas` for PAD keys and the triggers, as `RingBarPicker` already does).

| Behavior the design needs | Why it's uncertain | Smallest in-game test (pass/fail) | Result |
|---|---|---|---|
| P1: every atlas named exists, and its size (side tab height decides P3) | names read from the export; sizes not in it | probe `/sbp033 atlas`: prints each atlas's width×height or MISSING. Pass: none missing | untested |
| P2: the 8 Add tab icon files draw | `INV_Misc_Book_09` isn't in the export | probe `/sbp033 show`: a throwaway frame with the 8 tab icons. Pass: each shows its art (not green or black) | untested |
| P3: 8 side tabs fit the 448 px height | depends on P1's `common-sidetab` height | arithmetic: 60 + 8 × (h − 5 + 2) + 26 (the RB icon below the last tab) ≤ 448, with the LB icon fitting above the first tab. Fail: start the tabs higher or change the height, decided before approval | untested |
| P4: editor + popup (about 1050 px) fit at the user's UI scale | screen width in UI units unknown | `/sbp033 width`: prints `UIParent:GetWidth()`. Pass: ≥ 1110 | untested |
| P5: Blizzard strings' exact forms | wording copied from globals | `/sbp033 strings`: prints `EMPTY`, `DELETE`, `OKAY`, `CANCEL`, `YES`, `NO`, `MACROFRAME_CHAR_LIMIT`, `MACRO_POPUP_TEXT`, `PAPERDOLL_NEWEQUIPMENTSET`, `CHANGE_MACRO_NAME_ICON`, `MOUNTS`, `PET_JOURNAL`, `TOY_BOX`. Pass: all non-nil; their forms go in the Wording table | untested |
| P6: font objects exist | not used by Sofabound before | `/sbp033 strings` also prints whether `GameFontGreen`, `GameFontNormalLeft`, `GameFontDisableSmall`, `NumberFontNormal` exist. Pass: all true | untested |
| P7: the re-spaced Place picker (four bars, 22 px slots a full slot apart, page tabs with LB/RB icons) fits the 360 px popup and reads clearly | new spacing; the user found the first draft crammed | `/sbp033 show` also draws one bar row (label glyph, two diamonds) at real size and the 3 page tabs with LB/RB icons. Pass: user judges it readable (screenshot) | untested |

The look as a whole (edge tiling, focus art on cards and rows, the dim, mouse states) is checked in
the final in-game test, not by a probe. The probe is a throwaway `SofaboundProbe033` addon kept
outside the repo; install only when the user asks, remove after the results are recorded.

## Addon communication

None.

## Edge cases

- 0, 1, 7 and 8 rings (New Ring shown at 7, hidden at 8).
- Ring renamed, icon changed, or deleted while a popup is open: the popup closes (today's "any change
  to the ring it's for closes it" rule), focus to the ring's card or the list.
- A drop onto a slot while a popup is open: popup closes, drop lands (spec 018).
- Clicking another ring card while a popup is open: the click closes the popup only. A click or
  release on a card while carrying something counts as a drop: the popup closes, then the ring is
  selected and the item added (behavior 8). New Ring takes no drops.
- Place picker: ring on several bars or pages (each marked with the select frame); macro deleted
  while open (closes with the red line, spec 016); all slots of a bar locked (Top face): A dimmed there.
- Gamepad UI switched while open: not supported (it reloads the UI, CLAUDE.md).
- Alt-Z closes the editor and popup (CLAUDE.md); nothing expects them back.
- UI scale changes: the editor stays clamped; if the popup would go off screen (P4 failing on another
  setup), the editor's left offset shrinks so the pair stays on screen.
- Long ring and item names: cut within their card, slot, row or header.
- A missing atlas or font on a future build: fallbacks above; editor still opens and works.

## Out of scope

- A search box in the Add picker (user decision, 2026-12-09; no confirmed controller text entry).
- Restyling the ring itself, the flyout, the AH windows, the Settings page or the footer component.
- Saving the window position, or dragging the window.
- New ring features, slice types or keys; changing what any key does beyond the footer wording above.
- Inheriting `SelectionFrameTemplate`, `SidePanelTabButtonTemplate` or any Blizzard popup template.

## Acceptance criteria

Unit tests (stubs) unless marked in game.

- [ ] AC1: The editor is 640×448 and never changes size when any popup opens or closes; it is placed
  left of centre by (640 + 410) / 2 (unit test of the anchor).
- [ ] AC2: The ring list draws one card per ring (OutfitCard art, icon frame outside the card, name in
  `GameFontNormalLeft`), the selected card in `-Selected`, and New Ring at the inset's bottom; New Ring
  hidden at 8 rings; 8 cards fit with no scrolling.
- [ ] AC3: Empty slots show `EMPTY` and no "+"; no slot shows a number; filled slots show icon and name.
- [ ] AC4: The bottom strip has Delete, Clear at bottom left and Change Name, Place on Action Bar at
  bottom right, in the template's normal fonts, widths by the fit rule; no Back button exists.
- [ ] AC5: Rename, Delete, Clear, Add and Place each open in the one docked popup (TOPLEFT on the
  editor's TOPRIGHT), one at a time; nothing is shown over the slot grid; the dim is shown with the
  right control above it; B, Cancel/No, and a click on the dimmed editor close the popup and restore
  focus; the close X closes everything; a drop onto a slot or a ring card closes the popup and lands
  (a card drop selects that ring, then adds; New Ring takes no drop); Escape closes the whole editor.
  The Add and Place pickers each have a Cancel that does what B does.
- [ ] AC6: Add picker: 8 side tabs in the stated order with the stated icons and tooltips (`MOUNTS`,
  `PET_JOURNAL`, `TOY_BOX` for three of them); LB above the first tab and RB below the last (gamepad
  style only, dimmed at the ends); header "Add a slice to <ring>"; LB/RB step without wrap; row
  backgrounds stop at the list's content width; rows 46 px with the Mount Journal layout; in-ring rows greyed with "In Ring" and A on
  them gives the red duplicate refusal and keeps the row; A on another row adds, closes the popup and
  focuses the new slot.
- [ ] AC7: Place picker: opens on the first page holding the ring, else Page 1; shows all four bars
  (Top, LT, RT, LT+RT) with their labels; no two slot rectangles overlap and no row overlaps the next
  (unit test of the rects); LB/RB change page without wrap, keeping the slot ID; no bar side tabs exist;
  locked slots drawn and refused as in spec 016; the replace confirm shows in place of the info line
  with the bars still shown, and No returns to the same slot; place, remove and macro rules unchanged
  (spec 016 tests still pass).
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
- [ ] AC12 (in game): The editor looks like the Macro window with Equipment Manager cards; all of the
  editor and popup is on screen at the user's UI scale; text is in Blizzard's fonts; nothing is clipped
  at 0, 1, 7 and 8 rings with long names.
- [ ] AC13 (in game): Add picker looks like the Mount Journal with Collections side tabs; the target
  slot glows while the rest is dimmed; tooltips show on tab mouse-over.
- [ ] AC14 (in game): Place picker shows Blizzard's page numbers with LB/RB icons, all four bars in a
  list with the controller's own trigger icons as labels, no overlapping slots, and the replace
  question under the bars; placing, replacing and removing work with controller and mouse.
- [ ] AC15 (in game): With Gamepad UI on, each focused control shows the arrow and its own highlight
  and the footer matches each state; with it off, no footer, arrow or key icons, and mouse-over shows
  each control's own highlight.
- [ ] AC16 (in game): Opening, using and closing every popup with controller and mouse, B, Escape and
  the close X, and entering combat with a popup open: no Lua errors, no "Interface action failed", no
  blocked-action messages (`/reload` before each run); afterwards Blizzard's gamepad action bar and
  Escape menu still work.
- [ ] AC17: Focus after actions matches behavior 9: Rename Okay → Change Name; Delete Yes → the newly
  selected card, or New Ring with none left; Clear Yes → Clear (disabled, A dimmed); New Ring → the
  new card, no popup (unit tests).
- [ ] AC18: Sounds: editor show / hide play `IG_CHARACTER_INFO_OPEN` / `_CLOSE`; a popup's show plays
  `IG_CHARACTER_INFO_OPEN` with no extra close sound when the editor closes it; an Add category change
  plays `UI_TOYBOX_TABS` and a Place page change `IG_CHARACTER_INFO_TAB`, from a click or LB/RB alike
  (unit tests with a `PlaySound` stub).

## Open questions

- None open with the user. Probe results (P1–P7) may change sizes, the Spells tab icon, the slot count
  and rename wording; record them here and in the Design.
