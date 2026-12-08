# 030: Emote slices in rings

Status: Approved (2026-12-08)
Client: 16001
Version bump: patch (0.9.3 → 0.9.4) (user decision 2026-12-08)

## Goal
A controller player can put emotes (Dance, Wave, Cheer…) on an item ring and play them with a ring
pick or a flick, in and out of combat, instead of typing `/dance` or opening Blizzard's radial.

## User stories
- As a controller player, I open the ring editor, press A on an empty slot, press RB to the new
  **Emotes** tab, pick "Dance", and Dance appears in that slot with Blizzard's emote icon.
- As a controller player, I open that ring, pick the Dance slice (second tap or flick), and my
  character dances, as `/dance` would (at my target, if I have one).
- As a controller player in combat, I pick an emote slice (e.g. "Charge") and it plays.

## Behavior

Today (export): Blizzard's gamepad radial has an Emotes page with 8 emotes (Dance, Point, Wave, Kneel,
Train, Chicken, Angry, Cheer), all drawn with icon **file ID 3750314**, each calling
`C_ChatInfo.PerformEmote("<Token>")` (`Blizzard_Gamepad/UI/Radials/GamepadRadial.lua:423-472`). The
chat menu's Emote and Voice Emote submenus list Blizzard's globals `EmoteList` (22 tokens with
animations) and `TextEmoteSpeechList` (about 30 tokens with sounds, plus the player's faction cheer,
`FORTHEALLIANCE` or `FORTHEHORDE`), from `Blizzard_ChatFrameBase/Mainline/ChatEmoteConstants.lua`.

1. **Emotes tab.** The ring editor's Add slice picker (spec 011/015/017) gets a seventh tab,
   **Emotes**, after Toys, reached with LB/RB (no wrap) or a mouse click, like the other tabs. All
   seven tabs fit on one row in the picker, with the tab art not overlapping and not past the
   picker's edge.
2. **Rows.** One row per emote token in Blizzard's `EmoteList` and `TextEmoteSpeechList`, read from
   those globals at run time (never copied into the repo), duplicates dropped, sorted by display name.
   Each row shows icon 3750314 and the display name. A token already in the ring is disabled (dim),
   like every other kind. If neither global is a table, the tab shows its empty line
   "No emotes to show." and has no rows.
3. **Display name** (matches Blizzard's radial, user screenshot 2026-12-08: "Wave", "Dance"): find the
   `i` with `_G["EMOTE"..i.."_TOKEN"] == token` (1 ≤ i < `MAXEMOTEINDEX`), take
   `_G["EMOTE"..i.."_CMD1"]` (e.g. "/dance"), drop the leading "/", and upper-case the first letter
   ("Dance"). When there's no such global, use the token with only its first letter capitalized
   ("Dance" from "DANCE"). Built once per session and cached (the lookup walks ~600 globals).
4. **Adding.** A on a row adds `{ kind = "emote", id = <token> }` through `Rings.AddEntry`, like every
   other kind; the slot shows icon 3750314 and the display name.
5. **Using.** Picking an emote slice (second tap or flick, in or out of combat) plays the emote:
   the slice has no secure action. The snippet clears `type` and puts the token in a new attribute,
   `emote-token`, and the ring button's and flick buttons' existing insecure PostClick calls
   `C_ChatInfo.PerformEmote(token)` (same edges as pets and mounts). The snippet clears
   `emote-token` on every event, as it does `pet-guid` and `mount-id`. A secure `/emote` macro text
   can't be used: the game doesn't run macro text on a button a macro pressed (spec 015, Ring.lua).
   Faction cheer: if the token is `FORTHEALLIANCE` or `FORTHEHORDE`, the player's own faction's token
   is used, as Blizzard's chat menu does. The return value of `PerformEmote` (restricted) is ignored:
   nothing is printed.
6. **Display everywhere else.** The ring flyout, its tooltip (name only), the editor's slots and the
   ring's action-bar icon (spec 009) treat an emote slice like any other: icon 3750314, the display
   name. An emote slice is never greyed (no cooldown, always usable).
7. **No new setting, no new slash command.**

## Design
(From the ui-designer review, 2026-12-08; accepted by the user.)

**Layout**
- **Emotes tab:** the seventh top tab, after Toys, anchored off Toys' right edge like the others. Tab
  art, padding (-6), minimum width (40), maximum width (96), the x = 64 start and the "Add slice" title
  (`GameFontNormal`) don't change.
- **Wider window:** while the Add slice picker is open, the editor is 664 px wide and its picker panel
  448 px. It stays anchored `"TOP"` to `UIParent`'s centre, with x offset +32 while wide, so the left
  edge, ring list, grid and Back button stay put and only the right edge moves out. The template's
  title, close X and the centred footer shift 32 px right with it (Blizzard's Group Finder changes width
  per tab the same way, `Blizzard_GroupFinder/Mainline/PVEFrame.lua:125-128`). The slot picker, browse
  mode and the confirm panel stay 600 px. Closing and reopening the editor always gives 600 px.
- **Rows:** the same 28 px rows; the name column gains 64 px. The scroll bar stays at the list's right
  edge; the empty line is centred in the wider list.

**Art**
- **Emote icon:** file ID 3750314 (`SetTexture` with a number) on every emote row, editor slot, ring
  slice, flyout button and the ring's action-bar icon. Blizzard's gamepad radial uses it for its emotes
  (`Blizzard_Gamepad/UI/Radials/GamepadRadial.lua:430-468`); P3 confirmed it draws. It's a file ID, not
  an atlas, so no `HasAtlas` fallback.
- **Tabs:** `PanelTopTabButtonTemplate` as for the other six, flat-label fallback unchanged except its
  cell width (below). `GameFontNormalSmall` closed, `GameFontHighlightSmall` open.
- **Rows:** name in `GameFontHighlightSmall`, no count text. A token already in the ring is shown at
  alpha 0.4 like other kinds. The empty line is `GameFontHighlight`.
- **Never greyed:** emote slices are never desaturated or dimmed for cooldown or usability, in or out
  of combat.

**Wording**
- Tab label **"Emotes"** (other tabs use literal English labels). Empty line **"No emotes to show."**
- Display names follow Behavior 3 ("Dance", "Wave"), the radial's look.
- Tooltip: the name only, through the existing `ShowName` path. No new errors: duplicate and full-ring
  refusals keep their existing text.

**Controller**
- Same order as other tabs. LB/RB change tabs without wrapping: RB stops on Emotes, LB from Emotes goes
  to Toys. D-pad moves through rows with the picker's existing focus band and arrow.
- A adds the focused emote and returns to browse with the new slot focused. B goes back and narrows the
  window to 600.
- Footer on Emotes: A "Add" (unavailable on a dim row or an empty tab), B "Back", LB "Previous tab",
  RB "Next tab" (unavailable).

**States**
- **Empty:** neither Blizzard list is a table → "No emotes to show.", no rows, A unavailable.
- **Disabled:** a token already in the ring is dim; A unavailable on it.
- **Combat:** the editor stays out-of-combat only. Rings play emotes in combat; never greyed there.
- **Gamepad UI off:** no footer or focus arrow, as today. The mouse clicks tabs and rows, with the same
  mouse-over band as other tabs.

**Ring and flyout**
- Ring style: icon plus label (`RingDisplay`, `GameFontNormal`, 2 lines), so same-icon emotes are told
  apart.
- Flyout style: icons only; the aimed slice's tooltip names it (as Blizzard's gamepad flyout does).
- Editor slots: icon plus a one-line name (`GameFontHighlightSmall`), cut off like long item names.

**Stays the same:** tab template and sizes, row height and count, disabled alpha, focus look, footer
keys, Back button, confirm panel, slot picker, Style, and the window's height change.

## Data & SavedVariables
- Saved slice: `{ kind = "emote", id = "<TOKEN>" }` in the existing ring records (`SofaboundCharDB.rings.list`,
  per character, no new keys). For kind `"emote"` only, `id` is a string: 1–32 characters, `A–Z` and `0–9` only. Every
  other kind keeps its positive whole number ID. `RingData.KINDS` gets `"emote"`.
- A saved token that's no longer in Blizzard's lists stays in the ring and is still used (Behavior 5);
  its name comes from Behavior 3's fallback.
- No upgrade step: existing rings have no emote slices. A downgrade to 0.9.3 sees kind "emote" as
  invalid and skips it at use; the planner checks whether 0.9.3 would delete such entries from saved
  data and notes it in the README if so.

## Events / APIs involved
- `C_ChatInfo.PerformEmote(emoteName [, targetName, suppressMoveError])` (doc: `HasRestrictions = true`).
- Blizzard globals read only: `EmoteList`, `TextEmoteSpeechList`, `MAXEMOTEINDEX`,
  `EMOTEn_TOKEN`, `EMOTEn_CMD1`. Each new one is added to `.luacheckrc` (the `EMOTEn_*` names are read
  through `_G` with a built key) and to `tests/wow_stubs.lua`, checked against the export.
- `UnitFactionGroup("player")` for the faction cheer.
- Texture file ID 3750314 (`SetTexture` with a number).
- No new events: the list is static for the session (the faction token is added by Blizzard at load).

## Combat & taint considerations
- The picker and editor stay out of combat only (spec 011 rules unchanged).
- In combat only the snippet writes attributes (`type` cleared, `emote-token` set); the insecure
  PostClick only calls `PerformEmote`, never writes attributes. Insecure `PerformEmote` in combat is
  probe P1.
- Reading Blizzard's emote globals never writes to them (`TextEmoteSpeechList` is copied, not sorted
  in place).
- Nothing touches Blizzard's gamepad radial, its frames or its handlers.

## Unproven client behavior
| Behavior the design needs | Why it's uncertain | Smallest in-game test (pass/fail) | Result |
|---|---|---|---|
| P1: Insecure `C_ChatInfo.PerformEmote(token)` from the PostClick of a `SecureActionButtonTemplate` button pressed by a macro `/click` plays the emote **out of and in combat**, with no "Interface action failed", blocked-action event or Lua error | The API is marked `HasRestrictions`; addon calls to it, especially in combat, are untested | Probe steps 3–6 | passed (2026-12-08, user): Dance and Cheer played out of combat, Dance and Charge (voice line) in combat; chat showed `combat true`/`false` to match; no failed-action message, blocked-action event or Lua error |
| P2: `EmoteList`, `TextEmoteSpeechList`, `MAXEMOTEINDEX` and `EMOTEn_TOKEN` / `EMOTEn_CMD1` exist for addon code after login, and Behavior 3's rule gives "Dance", "Wave" | `Blizzard_ChatFrameBase` globals and GlobalStrings aren't confirmed for addons on Forever | Probe step 2 | passed (2026-12-08, user): `/sbp list` printed both lists and the commands |
| P3: `SetTexture(3750314)` draws the radial's emote face | File-ID textures from addon code untested here | Probe step 2 | passed (2026-12-08, user: all steps passed) |

Fallback if P1 fails in combat only: emote slices work out of combat only (the PostClick skips the call
in combat, like pet summons). If it fails out of combat too: stop and redesign with the user.

### Probe (SofaboundProbe, outside the repo)
Files: `/private/tmp/claude-501/s/494978221124/scratchpad/SofaboundProbe/` (`.toc` + `.lua`). Install
only when the user asks (copy the folder into `_forever_/Interface/AddOns/`); remove it after by
deleting that folder.
1. Install, log in. Make a character macro `/click SofaboundProbeEmote` and put it on an action bar slot.
2. `/sbp list`. Pass: both lists are `table` with counts (about 22 and 30+), `DANCE CMD1 = /dance`,
   `WAVE CMD1 = /wave` (also note ATTACKMYTARGET, HEALME), and the emote face icon shows near the top
   of the screen.
3. `/reload`. Out of combat, press the macro. Pass: you dance; chat shows `ok true`; no failed-action
   message, no `SBProbe EVENT …` line, no Lua error.
4. `/sbp cheer`, press the macro. Pass: the cheer plays.
5. `/reload`. Attack a training dummy or low mob; in combat press the macro (`/sbp dance` first if
   needed). Pass: same as step 3 with `combat true`.
6. Still in combat, `/sbp charge` and press. Pass: the voice line plays, nothing blocked.
Report each step's chat lines and what you saw.

## Addon communication
None. (The emote itself is Blizzard's normal emote, seen by nearby players.)

## Edge cases
- No target: the emote plays untargeted, as `/dance` does. Dead target or far target: Blizzard's
  normal emote text; the addon does nothing extra.
- Emote while moving, mounted, swimming or dead: whatever Blizzard does for `/dance` (may print its own
  error); the addon prints nothing.
- Restricted (e.g. an encounter that blocks chat): `PerformEmote` returns restricted; nothing happens,
  nothing printed.
- Faction cheer token from another character's faction in an account-wide ring: Behavior 5 swaps it.
- `/reload` and login: the name cache rebuilds; saved emote slices keep working.
- Other locales: names come from Blizzard's localized `EMOTEn_CMD1`; tokens are locale-independent.
  Sorting uses the display name.
- A ring full (8 slices): adding is refused as today.

## Out of scope
- The other ~550 slash emotes not in Blizzard's two menu lists.
- Custom `/e` text emotes, emotes at a named player, per-emote icons.
- Changing Blizzard's gamepad radial.

## Acceptance criteria
- [ ] AC1: The Add slice picker has a seventh tab, "Emotes", after Toys, reached with LB/RB (no wrap) and the mouse; all seven tabs sit on one row inside the picker (unit test for order/labels; in-game check for fit).
- [ ] AC2: The Emotes tab lists one row per token in `EmoteList` ∪ `TextEmoteSpeechList` (deduplicated, Blizzard's tables not changed), sorted by display name, each with icon 3750314. With neither global a table it shows "No emotes to show." (unit tests).
- [ ] AC3: Display names follow Behavior 3, including the fallback ("Dance" from `/dance`, and from `DANCE` with no CMD1) (unit tests; in game "Dance", "Wave" match Blizzard's radial).
- [ ] AC4: A on an emote row saves `{ kind = "emote", id = "<TOKEN>" }` and the slot shows the icon and name; a token already in the ring is disabled (unit tests).
- [ ] AC5: `RingData` accepts kind "emote" only with a 1–32 character `A–Z0–9` string ID, and still rejects string IDs for every other kind and junk emote IDs (unit tests).
- [ ] AC6: For an emote slice the snippet clears `type`, sets `emote-token`, and clears `emote-token` on every event; PostClick (ring and flick buttons) calls `C_ChatInfo.PerformEmote` with the token, swapping faction cheers per Behavior 5, and writes no attributes (unit tests).
- [ ] AC7: In game, picking an emote slice plays it by second tap and by flick, out of combat and in combat, with no "Interface action failed", blocked-action popup or Lua error (`/reload` first).
- [ ] AC8: The flyout, tooltip, editor slots and the ring's action-bar icon show emote slices with icon 3750314 and the display name, never greyed (unit tests + in game).
- [ ] AC9: TOC version 0.9.4; README "New in 0.9.4" and "What it does" mention emote slices; CHANGELOG entry.
- [ ] AC10: `.claude/scripts/check.sh` passes with 0 pending.

## Decisions (2026-12-08, user, from planning)
- **Seven tabs:** make the Add slice picker window **wider** so seven tabs fit at today's tab sizes
  (keep `tabPadding`, `minTabWidth`, the "Add slice" title and the tabs' x = 64 start). The planner
  found seven tabs need about 354 px against 320 px free at today's 384 px width.
- **How it widens:** the ring editor is 664 px (picker panel 448 px) **only while the Add slice picker
  is open**, growing to the right so the left edge and ring list stay put; Back/B returns it to 600 px.
- **README "New in 0.9.4":** a line for emote slices **and** a line for the ring dead-target fix (rings
  open near a lootable corpse), which is already in `CHANGELOG.md`.
- **UI review choices (ui-designer, 2026-12-08):** keep Behavior 3's names ("Dance"; voice emotes may
  read "Healme", "Forthealliance"), not "/healme". Accept identical emote icons in flyout style: the
  tooltip names the aimed slice. The flat fallback tabs shrink to 52 px cells so seven fit the 448 px
  picker (64 + 364 = 428).
- Rings are per character (`SofaboundCharDB.rings.list`), so the account-wide faction-cheer case can't
  happen; the swap is still built.

## Open questions
None.
