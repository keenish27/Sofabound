# 026: Use a ring entry by flicking the right stick

Status: Built
Client: 16001
Version bump: none (joins the unreleased 0.9.2; add notes to its CHANGELOG and README entries)

Builds on specs 008, 010, 011, 015, 023 and 025. Build from `main`.

## Goal
A controller player can use a ring or flyout entry by pushing the right stick toward it and letting
go, instead of today's "tap, aim, tap again".

### Why this is possible now
Specs 008 and 023 ruled out stick selection: addon code can't cast from stick movement (no hardware
event), an addon `OnGamePadStick` handler blocks both sticks, and stick events can't be
snippet-wrapped. The right stick's **direction keys** (`PADRSTICKUP/DOWN/LEFT/RIGHT`) get around
this: with the CVar `GamePadStickAxisButtons` = 1 they are ordinary key presses, so they can be
override-bound to a secure button, and a press is a hardware event that can cast, in combat too
(probe, 2026-12-02, see "Unproven client behavior").

## User stories
- As a controller player, I tap a ring's macro, push the right stick toward an entry, and let go to
  use it. No second tap.
- As a controller player, I can see which entry letting go will use before I let go, and press B to
  close the ring without using anything.
- As a controller player, I can still tap a second time to use what the stick points at, as today.
- As a player who doesn't want it, I can turn it off in Options → AddOns → Sofabound, and the game
  setting it needed goes back to what it was.

## Behavior

### 1. Option
- New checkbox on the Sofabound options page, under the rings settings: **"Use ring entries by
  flicking the right stick"**, on by default. Tooltip: "Push the right stick toward an entry in an
  open ring or flyout and let go to use it. You can still tap the ring's button again instead. Turns
  on the game's GamePadStickAxisButtons setting while a ring or flyout is open." (Changed 2026-12-05, F3:
  was "while this is checked".)
- Saved in `SofaboundDB` (account wide). Wording follows Blizzard's style.
- It applies to every ring and flyout, whatever its style.
- Changing it only takes effect out of combat. A change made in combat is applied when combat ends
  (`PLAYER_REGEN_ENABLED`). (The options page in combat already has the known failed-action issue
  from spec 015; nothing here changes that.)

### 2. The game setting (`GamePadStickAxisButtons`)
- The stick direction keys only fire with this CVar = `"1"` (default `"0"`).
- **Active** means: the flick option is on **and** rings are on (`SofaboundDB.rings.enabled`) **and**
  rings are available on this client (`Rings.IsAvailable()`). (User decision 2026-12-02.)
- **Changed by user decision 2026-12-05 (F3; its in-game test passed 2026-12-05,
  `docs/tasks/026-right-stick-flick-to-use/F3.md`):** the setting is on **only while a Sofabound ring or
  flyout is open**, not the whole time flick is active. With it on, a right-stick push counts as a
  gamepad button and closes Blizzard's own gamepad spell flyout (`FlyoutRadial.lua:259`). An addon
  `OnGamePadButtonDown` "shield" is not an option (it blocks jump and abilities, spec 023).
- **Open:** when a ring session opens (the header's `opener-index` is set) with `flick-enabled` set, an
  insecure post-hook on the header's `OnAttributeChanged` reads the CVar. If it isn't `"1"`, it saves the
  current value (`SofaboundDB.flickCVarRestore`, only if nothing is saved yet) and sets `"1"` with
  `C_CVar.SetCVar`. If it's already `"1"`, it sets `"0"` then `"1"`: after a cold start a stored `"1"`
  sends no stick keys until the value changes (F2). In and out of combat.
- **Close:** when the session ends (`_ring-closeall` clears `opener-index`, on every close path), it puts
  back the saved value, if any, and clears it. In and out of combat, whatever `flick-enabled` says now.
- **No ring open** (init, `VARIABLES_LOADED`, `PLAYER_ENTERING_WORLD`, the option or rings changing; out of
  combat): a saved value is put back and cleared, and nothing turns the setting on. This covers a
  `/reload`, logout or crash with a ring open, and upgrading from the build that kept it on.
  If the CVar was already `"1"` before Sofabound touched it, nothing is saved and it stays `"1"`.
- **Known limit (user accepted 2026-12-05, F3 test T5):** a stick already pushed as the ring opens does
  nothing. The setting goes on only at the open, and the client sends no DOWN for a stick that was
  already past the threshold (0 of 3 tries cast). The ring stays open, so the player lets go and pushes
  again.
- With the CVar on and nothing bound, stick pushes only turn the camera, as before. If the player
  uninstalls Sofabound, the setting is already back to their value unless the game closed with a ring open.
- (Replaced 2026-12-05: from 2026-12-02 the setting was kept on the whole time flick was active, set at
  `PLAYER_ENTERING_WORLD` and when the option was turned on, and put back when flick stopped being active.)

### 3. Binding the directions while a ring is open
- When a ring opens (the ring button's open path in `Ring.PRE_CLICK_SNIPPET`), and the header's
  `flick-enabled` attribute is set, the snippet also binds the four keys `PADRSTICKUP`,
  `PADRSTICKDOWN`, `PADRSTICKLEFT` and `PADRSTICKRIGHT` on the header (`owner:SetBindingClick`, like
  `PAD2`) to one shared flick button, each with its own mouse-button name (`KeyUp`, `KeyDown`,
  `KeyLeft`, `KeyRight`: `owner:SetBindingClick(true, key, flick, "KeyUp")`), so the snippet knows
  which key fired. It also resets the flick state (no key marked down, no remembered aim).
- `_ring-closeall` already clears every header binding; it also resets the flick state. So every
  close path (use, B, second tap, watched bar press, spec 025's button presses, the state driver,
  CloseAll, SetSlices, Retire, opening another ring) unbinds the stick.
- `flick-enabled` is set by insecure code out of combat only, from whether flick is active. A ring that's open
  when it changes keeps its bindings until it closes.

### 4. The flick button
- One `SecureActionButtonTemplate` button, named `SofaboundRing_Flick` (bound by name, like the close
  buttons; the `_` keeps it from clashing with a ring button `SofaboundRing<ID>`, since ring IDs
  can't contain `_`; user decision 2026-12-02), `RegisterForClicks("AnyDown", "AnyUp")`, `useOnKeyDown` false, with its `OnClick`
  wrapped by a snippet (`SecureHandlerWrapScript`, header as owner).
- The rules below come from the probe (Part 2, revs 1–5, see "Unproven client behavior"). The client
  doesn't deliver the direction keys' events cleanly: on diagonals a key's release is sometimes
  lost, sometimes it arrives **labeled as a DOWN** for a key that's already down, and the snippet's
  stick reading at a push can lag into the center. So the release is judged by where the stick is,
  not by counting presses.
- Every DOWN and UP it gets (`button` = which key, `down` = the edge), the snippet:
  1. Clears its own action attributes (`type`, `item`, `spell`, `toy`, `macro`, `macrotext`,
     `pet-guid`, `mount-id`), like the second tap does.
  2. Reads the camera stick with `GetGamePadState()` (header `stick-index`, as the second tap does).
     If it's past the dead zone (`RingMath.DEAD_ZONE`, 0.5), it stores the slot it points at (1–8,
     the same slot math, `RingMath.SnippetFragment()`) as the header's `flick-aim`. Inside the dead
     zone it keeps the previous `flick-aim`. (At a straight flick's release the stick already reads
     center, so the aim comes from the earlier events.)
     **At a push** (a DOWN for a key not marked down; added by F1, user's choice 2026-12-02): the
     key firing proves the stick is past about 0.5, but the reading can lag behind it (in game: 0.26–0.30,
     still pointing the right way). So if the reading is under 0.5 but at least `Ring.FLICK_PUSH_DEAD`
     (0.15) from center, it stores the slot that reading points at. Under 0.15 it stores the key's own
     slot (KeyUp 1, KeyRight 3, KeyDown 5, KeyLeft 7), unless another stick key is already marked down
     (the second key of a diagonal): then it keeps the previous `flick-aim`. Every other event keeps
     the 0.5 rule.
  3. A DOWN for a key **not** marked down: mark it down (header `flick-key-<name>`) and cancel the
     click. A real push never uses anything, even if its reading lags into the center.
  4. Otherwise (an UP, which unmarks its key, or a DOWN for a key already marked down, which is a
     mislabeled release): if the stick reads **outside the center box** (either axis beyond ±0.5,
     where the keys let go), cancel: the stick is still pushed (e.g. a rotation changed keys).
  5. In the center box, this is the release:
     - No `flick-aim`: cancel; the ring stays open.
     - `flick-aim` is an empty slot (past the opener ring's `slice-count`): clear `flick-aim`, cancel;
       **the ring stays open**, so the player can flick again.
     - Otherwise: set this button's action for the opener ring's slice exactly as the second tap does
       (item/spell/toy set `type` and the value; pet and mount clear `type` and set `pet-guid` or
       `mount-id`), set `useOnKeyDown` to match this event's edge (true for a DOWN, false for an UP;
       `SecureActionButton_OnClick` only acts on the edge `useOnKeyDown` names, and a mislabeled
       release is a DOWN), close the session (`_ring-close` with the opener's index, which ends in
       `_ring-closeall`), and let the click run. The game then uses the entry.
- Accepted limit (user, 2026-12-02): sometimes the game sends **no event at all** when the stick is
  let go, mostly after rotating it. Then nothing is used and the ring stays open, still highlighting
  the remembered slot. The player flicks again (or taps, or presses B). No extra rule for it.
- The flick button gets the same insecure `PostClick` handling as the ring button for pets and
  mounts (summon out of combat; dismount the active mount, in combat too), on the click that used
  it, which can be a down click (a mislabeled release). It checks that the snippet chose an entry
  this click, not the edge. It never writes attributes and never opens the editor.
- Diagonals fire two keys. Only an event with the stick back in the center uses anything, and using
  closes the ring and clears the bindings, so a diagonal flick uses one entry once.

### 5. What the player sees
- While any key is marked down (`flick-key-*`), the ring's or flyout's highlight (and the
  flyout's tooltip and direction indicator) shows the slot in `flick-aim`, read from the header with
  `GetAttribute` by the insecure display code. That's exactly what letting go will use.
  Otherwise the highlight follows the stick live, as today.
- Known limit, shown honestly: rotating the stick at full tilt without coming back toward center
  (e.g. from up-right round to right) fires no event in between, so `flick-aim` (and the highlight)
  can stay one slot behind. The player sees it and can press B, or go back to center and flick again.
  (In the probe the aim mostly followed rotations, because each key change is an event.)
- After a lost release (above), keys stay marked, so the highlight stays on the remembered slot until
  the next flick moves it. That shows the player the ring is still waiting.
- To cancel while holding the stick: press B (or any other button that closes the ring, spec 025).
  The close clears the bindings, so the release does nothing.

### 6. The second tap still works
Unchanged: tapping the ring's macro again uses what the stick points at right now (or closes with
the stick centered). A tap while a direction is held uses the live stick, then closes as usual.

### 7. Not counted as close buttons
Spec 025's close-on-press list (`RingPress.KEYS`) doesn't get the stick direction keys.

## Data & SavedVariables
- `SofaboundDB.ringFlick` (boolean, default `true`), merged on `ADDON_LOADED` like other defaults.
  Existing saved data: missing key → default on.
- `SofaboundDB.flickCVarRestore` (string or nil, no default): the player's own CVar value, saved when
  Sofabound turns the CVar on at a ring's open (F3: held only while a ring is open, or after a crash with
  one open). Only `"0"`/`"1"`-like strings as read from `C_CVar.GetCVar`;
  anything else read back from SavedVariables (not a string) is ignored and cleared.
- Header attributes (secure, not saved): `flick-enabled`, `flick-aim`, `flick-key-KeyUp`,
  `flick-key-KeyDown`, `flick-key-KeyLeft`, `flick-key-KeyRight`.

## Events / APIs involved
- `C_CVar.GetCVar`, `C_CVar.SetCVar("GamePadStickAxisButtons", …)` (confirmed callable, in and out
  of combat; since F3 Sofabound calls them at a ring's open and close, in combat too).
- Restricted environment: `owner:SetBindingClick(true, "PADRSTICK…", <flick button>)`,
  `ClearBindings`, `GetGamePadState()`, `math.*`.
- `SecureHandlerWrapScript(flickButton, "OnClick", header, …)`, `SecureHandlerSetFrameRef`.
- F3: `header:HookScript("OnAttributeChanged", …)` (insecure post-hook, reads only).
- `PLAYER_ENTERING_WORLD`, `PLAYER_REGEN_ENABLED`, `ADDON_LOADED`.
- Settings API checkbox (`RegisterAddOnSetting` + `CreateCheckbox`, as the existing ones; no dropdown).
- `.luacheckrc`: add `C_CVar` if not already whitelisted.

## Combat & taint considerations
- Must work in and out of combat. Only the restricted environment binds, unbinds and sets actions
  in combat. Insecure code sets `flick-enabled` out of combat only. The CVar is set from the header's
  insecure `OnAttributeChanged` hook at open and close, in combat too (F3; passed in game 2026-12-05).
- Bindings are owned by the header (one owner per session), so `_ring-closeall`'s `ClearBindings`
  covers them. Nothing touches `GamepadMode` binding groups or the binding manager.
- No stick handler on any frame (`OnGamePadStick` blocks both sticks, spec 023). The direction keys
  are key bindings, not stick events.
- Snippet text rules from `Ring.lua` apply (no closure keyword, no table-constructor braces; frame
  handles only as `self`/framerefs).
- The insecure display only reads header attributes (`GetAttribute`), never writes.

## Unproven client behavior
| Behavior the design needs | Why it's uncertain | Smallest in-game test (pass/fail) | Result |
|---|---|---|---|
| Stick direction keys fire as key presses | Never used before | Probe steps 1–4: bind them with `SetOverrideBindingClick`, push each way | **passed** (2026-12-02): fire only with `GamePadStickAxisButtons` = 1; DOWN on push, UP on release; past about 0.5 per axis; diagonals fire both keys; camera still turns, walking and jumping work |
| A bound direction key casts from a secure action button, in combat | Hardware-event and combat rules | Probe steps 5, 7, 8 | **passed** (2026-12-02): casts on push (`useOnKeyDown` true) and on release (false), in and out of combat, no errors or blocked messages |
| F3: switching the CVar on from the header's `OnAttributeChanged` hook at open makes that same opening's flick work (in and out of combat, first ring after a cold start), and back off at close leaves Blizzard's flyout aimable | Hook runs inside secure snippets; CVar timing after a cold start (F2) | F3.md "In-game test" S1, T1–T6 (probe rev 7) | **passed** (2026-12-05): `ok=true` at open and close in and out of combat; the first ring after a cold start flicked; Blizzard's flyout aimed and stayed open with the ring closed; no errors. A stick already pushed as the ring opens does nothing (T5, accepted as a known limit) |
| An open Sofabound ring doesn't swallow the presses | Camera hold frame | Probe steps 6, 9 | **passed** (2026-12-02): presses arrive, camera turns, walking, jumping and Blizzard's flyout work |
| The stick angle can be read at the key event | Timing | Probe steps 2–3 (insecure `C_GamePad.GetDeviceMappedState` in PostClick) | **passed** (2026-12-02) at DOWN (e.g. 0.65,0.85 on a diagonal); at the UP of a straight flick it reads 0,0, so the design remembers the aim from earlier events |
| With the CVar on and nothing bound, pushes do nothing else | Could open menus or move the cursor | Push with world, bags, game menu, gamepad cursor | **passed** (2026-12-02): only the camera turns |
| Addon code can set the CVar | Protected CVar? | `/sbprobe cvar 0/1` | **passed** (2026-12-02): `C_CVar.SetCVar` works out of and in combat (ok=true, value changed) |
| Binding `PADRSTICK*` **from a secure snippet in combat** (header `SetBindingClick`) | Only `PAD2` is confirmed that way | Probe Part 2, steps 10 and 14: macro tap arms from a wrapped OnClick; `OPEN` line shows the four bindings, in combat | out of combat **passed** (2026-12-02, revs 1–5: `OPEN` showed all four, with mouse-button names from rev 2); in combat **passed** (2026-12-02, rev 5: behaved as out of combat; no errors, blocked actions or popups) |
| The click arrives (DOWN and UP, with `down`) through a **snippet-wrapped** button, the snippet reads `GetGamePadState` at each event, and the click it lets run on the last release **casts in combat**; cancelled clicks do nothing | Probe Part 1 used a plain secure button | Probe Part 2, steps 10, 11, 14, 15: one cast per flick on the release, aim matches, no errors in combat | out of combat **passed with rev 5's rules** (2026-12-02; release lost now and then, accepted by the user 2026-12-02); in combat **passed** (2026-12-02, rev 5: behaved as out of combat; no errors, blocked actions or popups) |
| Aim read in the snippet at DOWN (secure `GetGamePadState`) matches the flick direction, including fast and diagonal flicks; rotation behavior | Part 1 read the insecure API after the click | Probe Part 2, steps 11 and 12 | **passed** (2026-12-02): diagonals and straight flicks used the aimed slot; rotations mostly followed, as each key change is an event; readings at a push can lag into the center (handled by rule 3) |
| After a use, bindings are gone (no FLICK lines, camera turns) | ClearBindings from the flick snippet | Probe Part 2, step 13 | **passed** (2026-12-02): each use was followed by a new `OPEN` before more FLICK lines |

Probe Part 2, rev 1 (2026-12-02, out of combat): binding from the snippet worked (`OPEN` showed all
four bindings) and straight flicks cast once on release (DOWN read 0.00,0.96 / 1.00,0.00; UP read
0,0). **Diagonals failed**: two DOWNs but sometimes only one UP, so the held count climbed (1→2→1→2→3)
and never reached 0, and nothing was used. So counting held keys can't detect the release (dropped). Rev 2
of the probe instead takes an UP with the stick back in the center (both axes within 0.5) as the
release; the design will follow whatever rev 2 shows.

Rev 2 (2026-12-02, out of combat): much more reliable. Diagonals used the right slot (up-right,
up-left, down-left), and an UP while the stick was still pushed (0.41,0.83) correctly used nothing.
One up-right flick missed: the last key's release arrived **labeled as a DOWN** for a key that was
already down (`KeyUp DOWN` at 0.21,0.41). Also seen: a first DOWN whose snippet reading lagged inside
the center (-0.22,0.05). Rev 3: any event, DOWN or UP, with the stick in the center and an aim
remembered is the release.

Rev 3 (2026-12-02, out of combat): every flick picked the right slot (up-left, up-right, up), and
releases read in the center (0,0 and 0.28,0.30) used it. One miss: the release came labeled DOWN
(`KeyLeft DOWN` at -0.39,0.16), the snippet chose up-left and let the click run, but nothing cast,
because `SecureActionButton_OnClick` (`Blizzard_FrameXML/SecureTemplates.lua`) only acts on the edge
`useOnKeyDown` names. Rev 4 sets `useOnKeyDown` to match the event before letting the click run.

Rev 4 (2026-12-02, out of combat): "worked much better". Full-tilt rotations fired nothing while the
stick stayed out, the aim followed at each key change (e.g. `KeyUp UP` at 1.00,0.00 aim=right), and
letting go at left used left and cast. One rotation's release never fired (not in the screenshot;
likely a lost release); the ring stayed open and the next flick worked. Risk found: after a lost
release the old aim stays, and a next push whose first reading lags into the center (seen:
0.28,0.00) would use it. Rev 5 tracks each key (bound with mouse-button names `KeyUp` etc.): a DOWN
for a key not already down is a push and never uses anything; a DOWN for a key already down, or an
UP, can.

Rev 5 (2026-12-02, out of combat): "mostly worked", more reliable on rotations, at least one miss.
The miss in the screenshot is a rotation (left → up-left → up-right → right) that ended with only
KeyRight down (`KeyUp UP` at 0.95,0.45); letting go then printed **nothing at all**: the last key's
release event was lost, so no snippet ran. Events can't fix a lost release.

Not needed: toggling the CVar per ring open in combat (the chosen design keeps it on while the
option is on). The highlight reading header attributes insecurely is ordinary `GetAttribute` use.

The probe is `SofaboundProbe` in the sibling folder `../SofaboundProbe/` (outside the repo); its
`TEST.md` has Part 2's steps 10–15, install and removal.

## Addon communication
None.

## Edge cases
- **Login / reload** (F3): with no ring open, a saved value is put back at `PLAYER_ENTERING_WORLD`, out of
  combat (a reload in combat does it when combat ends); the CVar is only turned on when a ring opens.
- **Blizzard flyout and a Sofabound ring open together** (F3): the setting is on, so a stick push closes
  Blizzard's flyout. Accepted.
- **Ring opened while the stick is already pushed**: that key's UP may arrive with no DOWN. It can
  only use something if a reading past the dead zone set `flick-aim` first, which means the stick
  really pointed there; the player saw the highlight.
- **Lost release**: nothing is used, the ring stays open, marked keys and `flick-aim` stay until the
  next events or the session closes (which resets them). A later push of a still-marked key whose
  reading lags into the center can then use the remembered slot (the one the player had aimed at).
  Rare; accepted with the lost-release limit.
- **Weak reading at a push** (F1): the push still stores an aim (rule 4.2), so the release uses it. A
  lagging diagonal reading can aim one slot off; the highlight shows it while the stick is held.
- **Releasing over an empty slot**: ring stays open, nothing used, `flick-aim` cleared.
- **Rotation without recentering**: the remembered aim can lag one slot; the highlight shows it.
- **Option off**: nothing is bound; flicks only turn the camera if the CVar is still on.
- **Two flicks without a tap**: after a use the ring is closed and the bindings are gone, so the
  second flick only turns the camera.
- **Camera stick not the right stick** (swapped in Blizzard's settings): out of scope; flick uses
  `PADRSTICK*` keys and the same `stick-index` reading as the second tap.
- **Dead, vehicle UI, pet battle**: the state driver closes the ring, which unbinds the stick.
- **Ring editor open**: spec 025 closes rings when the editor opens; nothing new.
- **Locales**: the CVar name and key names are not localized.

## Out of scope
- "Use on push" (rejected: an inaccurate push would use the wrong entry).
- Left-stick or swapped-stick flicks, custom bindings for the flick.
- Fixing the lag after full-tilt rotation (no event exists to fix it with).
- Adding the stick directions to spec 025's close-on-press list.
- The known options-page-in-combat failed-action issue.

## Acceptance criteria
- [ ] AC1: The options page has the "Use ring entries by flicking the right stick" checkbox, on by
  default, saved as `SofaboundDB.ringFlick`; missing key → on. (unit)
- [ ] AC2 (changed 2026-12-05, F3): opening a ring with `flick-enabled` set, in or out of combat, saves a
  CVar of `"0"` to `flickCVarRestore` (only if empty) and sets `"1"`; a CVar already `"1"` is set to
  `"0"` then `"1"` and nothing is saved. Without `flick-enabled` nothing is written. Nothing else turns the
  CVar on. (unit)
- [ ] AC3 (changed 2026-12-05, F3): every close path (closeall: use, B, second tap, watched press, state
  driver, `CloseAll`, opening another ring) restores `flickCVarRestore` (if a usable string) and clears
  it, in or out of combat, also when the option was turned off while the ring was open; a junk saved value
  is ignored and cleared. With no ring open, `PLAYER_ENTERING_WORLD` and the option or rings changing
  (out of combat; in combat at `PLAYER_REGEN_ENABLED`) restore and clear a saved value. A failed write
  keeps the saved value (close) or saves nothing (open). (unit)
- [ ] AC4: The header's `flick-enabled` follows whether flick is active, set out of combat only. (unit)
- [ ] AC5: Opening a ring with `flick-enabled` binds the four `PADRSTICK*` keys on the header to
  `SofaboundRing_Flick` with mouse-button names `KeyUp`/`KeyDown`/`KeyLeft`/`KeyRight`, and resets
  `flick-aim` and the `flick-key-*` marks; without it they aren't bound. (unit, stubs)
- [ ] AC6: Every close path clears the four bindings and resets the flick state (closeall). (unit)
- [ ] AC7: Flick snippet: a reading past the dead zone stores the slot, inside it keeps the previous,
  except at a push (F1): a reading from 0.15 stores its slot, and under 0.15 the key's own slot (or the
  previous aim when another stick key is marked down);
  a DOWN for an unmarked key marks it and cancels, even with a center reading; an UP unmarks its key;
  an UP or repeated DOWN with either axis beyond ±0.5 cancels. (unit, stubs)
- [ ] AC8: A release (UP, or DOWN of a marked key, with the stick in the center box) with an aimed
  filled slot sets the same action attributes the second tap would (item, spell, toy; pet/mount via
  `pet-guid`/`mount-id`), clears the others, sets `useOnKeyDown` to the event's edge, closes the
  session and lets the click run; with no aim, or an empty slot, it cancels and the ring stays open
  (empty slot clears `flick-aim`). (unit, stubs)
- [ ] AC9: The flick button's PostClick summons a picked pet or mount out of combat and dismounts
  the active mount in combat, like the ring button, and writes no attributes. (unit)
- [ ] AC10: While any `flick-key-*` is marked the ring and flyout highlight show `flick-aim`; otherwise the live
  aim. (unit)
- [ ] AC11: Snippet text follows Ring.lua's rules; `SofaboundRing_Flick` is the only new global;
  static checks pass; `check.sh` exits 0 with 0 pending. (unit/static)
- [ ] AC12 (in game): tap a ring, push toward a filled entry, let go → it's used once, out of combat
  and in combat, no errors or blocked-action messages. Same for a flyout.
- [ ] AC13 (in game): a diagonal flick uses one entry once, and never one you didn't aim at; the
  highlight while holding shows what's used. A rare flick that doesn't fire leaves the ring open and
  the next flick works.
- [ ] AC14 (in game): letting go over an empty slot leaves the ring open; B while holding closes it
  and the release uses nothing.
- [ ] AC15 (in game): the second tap still uses the aimed entry; a flick after a use only turns the
  camera; walking and jumping work with a ring open.
- [ ] AC16 (in game, changed 2026-12-05, F3): with no ring open,
  `/dump C_CVar.GetCVar("GamePadStickAxisButtons")` shows the player's own value ("0" by default) and
  Blizzard's gamepad spell flyout aims with the right stick and stays open, in and out of combat; with a
  ring open a flick works, including the first ring right after a cold start (no `/reload`); after a
  `/reload` with a ring open the value is back after login; turning the option off means flicks use nothing.
- [ ] AC17: CHANGELOG and README 0.9.2 entries describe flick-to-use and how to turn the CVar off
  after uninstalling.

## Open questions
None. Probe Part 2 passed in and out of combat on 2026-12-02 (rev 5's rules).
